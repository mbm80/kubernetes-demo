const statusLine = document.querySelector("#status");
const observed = document.querySelector("#observed");
const namespace = document.querySelector("#namespace");
const resources = document.querySelector("#resources");

const tables = [
  ["Nodes", "nodes", [["Name", "name"], ["Ready", "ready"]]],
  ["Deployments", "deployments", [
    ["Name", "name"], ["Desired", "desired"], ["Updated", "updated"],
    ["Ready", "ready"], ["Available", "available"],
    ["Conditions", item => item.conditions.map(
      entry => `${entry.type}: ${entry.status}${entry.reason ? ` (${entry.reason})` : ""}`
    ).join("; ")],
  ]],
  ["ReplicaSets", "replicaSets", [["Name", "name"], ["Desired", "desired"], ["Ready", "ready"]]],
  ["Pods", "pods", [
    ["Name", "name"], ["Node", "node"], ["Phase", "phase"], ["Ready", "ready"],
    ["Restarts", "restarts"], ["Images", item => item.images.join(", ")],
  ]],
  ["Services", "services", [
    ["Name", "name"], ["Type", "type"],
    ["Ports", item => item.ports.map(entry => `${entry.port}/${entry.protocol}`).join(", ")],
  ]],
];

function element(tag, text) {
  const node = document.createElement(tag);
  node.textContent = text;
  return node;
}

function resourceTable(title, items, columns) {
  const section = document.createElement("section");
  section.append(element("h2", title));
  if (!items.length) {
    section.append(element("p", "No resources."));
    return section;
  }
  const wrapper = document.createElement("div");
  wrapper.className = "table-scroll";
  const table = document.createElement("table");
  table.setAttribute("aria-label", title);
  const header = table.createTHead().insertRow();
  for (const [label] of columns) {
    const cell = element("th", label);
    cell.scope = "col";
    header.append(cell);
  }
  const body = table.createTBody();
  for (const item of items) {
    const row = body.insertRow();
    for (const [, value] of columns) {
      const text = typeof value === "function" ? value(item) : item[value];
      row.insertCell().textContent = text ?? "—";
    }
  }
  wrapper.append(table);
  section.append(wrapper);
  return section;
}

function render(snapshot) {
  const sections = tables.map(([title, kind, columns]) =>
    resourceTable(title, snapshot[kind], columns)
  );
  resources.replaceChildren(...sections);
  namespace.textContent = snapshot.namespace;
  observed.dateTime = snapshot.observedAt;
  observed.textContent = new Date(snapshot.observedAt).toLocaleString();
}

async function refresh() {
  let state = "unavailable";
  try {
    const response = await fetch("/api/snapshot", { signal: AbortSignal.timeout(15000) });
    const result = await response.json();
    if (result.snapshot) {
      render(result.snapshot);
    }
    state = result.state;
  } catch {
    // Keep an already rendered snapshot if the request itself failed.
  }

  if (state !== "current" && observed.dateTime) {
    state = "stale";
  }
  const messages = {
    current: "Current snapshot",
    stale: "Refresh failed — showing the last successful snapshot.",
    unavailable: "Cluster data is unavailable. The dashboard will retry.",
  };
  if (statusLine.dataset.state !== state) {
    statusLine.dataset.state = state;
    statusLine.textContent = messages[state];
  }
  setTimeout(refresh, 5000);
}

refresh();
