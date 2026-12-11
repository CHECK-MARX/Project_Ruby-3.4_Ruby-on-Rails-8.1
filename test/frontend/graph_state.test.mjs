import { strict as assert } from "node:assert";
import { test } from "node:test";
import { relatedView, simulationGraph } from "../../app/javascript/universe/graph_state.mjs";

const payload = {
  nodes: [{ id: "n1", stable_key: "first", x: 1, y: 2, z: 3 }, { id: "n2" }, { id: "n3" }],
  links: [{ source: "n1", target: "n2", kind: "contains" }, { source: "n2", target: "n3", kind: "imports" }],
  scan_status: "not_imported",
};

test("D3 receives copies and only accepts finite cached coordinates", () => {
  const graph = simulationGraph(payload, { first: [4, 5, 6], undefined: [0, 0, NaN] });
  assert.equal(graph.nodes[0].fx, 4);
  assert.equal(graph.nodes[1].fx, undefined);
  graph.nodes[0].x = 99;
  graph.links[0].source = graph.nodes[0];
  assert.equal(payload.nodes[0].x, 1);
  assert.equal(payload.links[0].source, "n1");
});

test("related view preserves only edges with both endpoints in the view", () => {
  const graph = relatedView(payload, ["n2", "n3"]);
  assert.deepEqual(graph.nodes.map(node => node.id), ["n2", "n3"]);
  assert.deepEqual(graph.links.map(edge => edge.kind), ["imports"]);
  assert.equal(graph.scan_status, "not_imported");
});
