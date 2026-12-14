import unittest
from unittest.mock import Mock

from app.cluster import ClusterReadError, SnapshotReader, deployment_info, pod_info


class SnapshotTests(unittest.TestCase):
    def setUp(self):
        self.client = Mock()
        self.client.list.return_value = []
        self.reader = SnapshotReader(self.client, "observatory-demo")

    def test_failed_first_read_has_no_snapshot(self):
        self.client.list.side_effect = ClusterReadError("API unreachable")
        self.assertEqual(self.reader.refresh(), {"state": "unavailable", "snapshot": None})

    def test_partial_refresh_preserves_entire_last_snapshot_and_recovers(self):
        first = self.reader.refresh()
        self.assertEqual(first["state"], "current")
        self.assertTrue(first["snapshot"]["observedAt"])
        self.assertEqual(first["snapshot"]["namespace"], "observatory-demo")

        node = {"metadata": {"name": "new-node"}}
        self.client.list.side_effect = [[node], ClusterReadError("deployments unavailable")]
        self.assertEqual(
            self.reader.refresh(), {"state": "stale", "snapshot": first["snapshot"]}
        )

        self.client.list.side_effect = [[node], [], [], [], []]
        recovered = self.reader.refresh()
        self.assertEqual(recovered["state"], "current")
        self.assertEqual(recovered["snapshot"]["nodes"], [{"name": "new-node", "ready": "Unknown"}])

    def test_deployment_defaults_unreported_replicas_to_zero(self):
        result = deployment_info({"metadata": {"name": "sample"}, "spec": {"replicas": 3}})
        self.assertEqual(
            result,
            {"name": "sample", "desired": 3, "ready": 0, "updated": 0, "available": 0, "conditions": []},
        )

    def test_running_pod_can_be_unready(self):
        result = pod_info({
            "metadata": {"name": "sample", "uid": "pod-uid"},
            "spec": {"containers": [{"image": "sample:v1"}]},
            "status": {
                "phase": "Running",
                "conditions": [{"type": "Ready", "status": "False"}],
                "containerStatuses": [{"restartCount": 2}, {"restartCount": 1}],
            },
        })
        self.assertEqual((result["phase"], result["ready"], result["restarts"]), ("Running", "False", 3))
