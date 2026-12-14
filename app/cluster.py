import http.client
import json
import os
import ssl
from datetime import datetime, timezone
from pathlib import Path
from threading import Lock


class ClusterReadError(Exception):
    """A Kubernetes resource list could not be read."""


class Kubernetes:
    def __init__(self):
        credentials = Path("/var/run/secrets/kubernetes.io/serviceaccount")
        self.token_file = credentials / "token"
        self.tls = ssl.create_default_context(cafile=str(credentials / "ca.crt"))
        self.host = os.environ["KUBERNETES_SERVICE_HOST"]
        self.port = int(os.environ["KUBERNETES_SERVICE_PORT_HTTPS"])

    def list(self, path):
        connection = http.client.HTTPSConnection(
            self.host, self.port, context=self.tls, timeout=2
        )
        try:
            token = self.token_file.read_text(encoding="utf-8").strip()
            connection.request("GET", path, headers={"Authorization": f"Bearer {token}"})
            response = connection.getresponse()
            if response.status != 200:
                raise ClusterReadError(f"{path} returned HTTP {response.status}")
            payload = json.loads(response.read())
            if not isinstance(payload, dict) or not isinstance(payload.get("items"), list):
                raise ClusterReadError(f"{path} did not return a resource list")
            return payload["items"]
        except (OSError, ValueError, http.client.HTTPException) as error:
            raise ClusterReadError(f"Could not read {path}: {type(error).__name__}") from error
        finally:
            connection.close()


def condition(status, kind):
    return next(
        (entry["status"] for entry in status.get("conditions", []) if entry["type"] == kind),
        "Unknown",
    )


def node_info(item):
    return {
        "name": item["metadata"]["name"],
        "ready": condition(item.get("status", {}), "Ready"),
    }


def replica_info(item):
    status = item.get("status", {})
    return {
        "name": item["metadata"]["name"],
        "desired": item["spec"].get("replicas", 1),
        "ready": status.get("readyReplicas", 0),
    }


def deployment_info(item):
    status = item.get("status", {})
    return {
        **replica_info(item),
        "updated": status.get("updatedReplicas", 0),
        "available": status.get("availableReplicas", 0),
        "conditions": [
            {"type": entry["type"], "status": entry["status"], "reason": entry.get("reason", "")}
            for entry in status.get("conditions", [])
        ],
    }


def pod_info(item):
    status = item.get("status", {})
    return {
        "name": item["metadata"]["name"],
        "uid": item["metadata"]["uid"],
        "node": item["spec"].get("nodeName"),
        "phase": status.get("phase", "Unknown"),
        "ready": condition(status, "Ready"),
        "restarts": sum(entry.get("restartCount", 0) for entry in status.get("containerStatuses", [])),
        "images": [entry["image"] for entry in item["spec"]["containers"]],
    }


def service_info(item):
    spec = item["spec"]
    return {
        "name": item["metadata"]["name"],
        "type": spec.get("type", "ClusterIP"),
        "ports": [
            {"port": entry["port"], "protocol": entry.get("protocol", "TCP")}
            for entry in spec.get("ports", [])
        ],
    }


class SnapshotReader:
    def __init__(self, client, namespace):
        self.client = client
        self.namespace = namespace
        self.sources = (
            ("nodes", "/api/v1/nodes", node_info),
            ("deployments", f"/apis/apps/v1/namespaces/{namespace}/deployments", deployment_info),
            ("replicaSets", f"/apis/apps/v1/namespaces/{namespace}/replicasets", replica_info),
            ("pods", f"/api/v1/namespaces/{namespace}/pods", pod_info),
            ("services", f"/api/v1/namespaces/{namespace}/services", service_info),
        )
        self.lock = Lock()
        self.last_good = None

    def refresh(self):
        with self.lock:
            try:
                resources = {
                    kind: sorted(
                        (normalize(item) for item in self.client.list(path)),
                        key=lambda item: item["name"],
                    )
                    for kind, path, normalize in self.sources
                }
            except ClusterReadError as error:
                print(f"Snapshot refresh failed: {error}", flush=True)
                state = "stale" if self.last_good is not None else "unavailable"
                return {"state": state, "snapshot": self.last_good}

            self.last_good = {
                "observedAt": datetime.now(timezone.utc).isoformat(),
                "namespace": self.namespace,
                **resources,
            }
            return {"state": "current", "snapshot": self.last_good}
