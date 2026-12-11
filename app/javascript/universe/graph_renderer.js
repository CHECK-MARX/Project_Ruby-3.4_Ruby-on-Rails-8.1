import ForceGraph3D from "3d-force-graph";
import { Mesh, MeshBasicMaterial, SphereGeometry } from "three";
import { simulationGraph } from "./graph_state.mjs";
import { InstancedGraphLayer } from "./instanced_graph_layer";

const COLORS = {
  ruby: "#f38998", java: "#ffc273", c: "#70dcdd", cpp: "#78d4a9", csharp: "#c1a0ff",
  python: "#ffe083", javascript: "#c4e987", typescript: "#91baff", rust: "#ee9572",
};
const LINKS = { contains: "#466486", imports: "#93d3ff", inherits: "#c3a5ff" };
const MARKS = { critical: "#ff6987", high: "#ff6987", medium: "#ffd174", low: "#b1bfd1", info: "#b1bfd1",
  unknown: "#b1bfd1", added: "#77b5ff", modified: "#f9ac61", deleted: "#9eacbf" };
const ORIGIN = { x: 0, y: 0, z: 0 };
const OVERVIEW = { x: 0, y: 0, z: 490 };
const BATCH_THRESHOLD = 750;

const STYLE = {
  radius: node => Math.min(28, 4 + 3 * Math.log2(1 + node.size)),
  node: node => COLORS[node.language] || "#a3b7d2",
  mark: node => MARKS[node.change || node.severity],
  link: link => LINKS[link.kind],
};

export class GraphRenderer {
  constructor(container, onSelect) {
    this.container = container;
    this.onSelect = onSelect;
    this.geometry = new SphereGeometry(1, 10, 8);
    this.materials = new Map();
    this.graph = new ForceGraph3D(container, { controlType: "orbit" })
      .backgroundColor("#0b1426")
      .showNavInfo(false)
      .enableNodeDrag(false)
      .nodeRelSize(1)
      .nodeResolution(10)
      .nodeVal(node => STYLE.radius(node) ** 3)
      .nodeThreeObject(node => this.marker(node))
      .nodeThreeObjectExtend(node => node.change !== "deleted")
      .nodeLabel(node => {
        const label = document.createElement("span");
        label.textContent = node.label;
        return label;
      })
      .linkWidth(link => link.kind === "inherits" ? 1.3 : 0.45)
      .linkOpacity(0.65)
      .linkColor(STYLE.link)
      .onNodeClick(node => this.pick(node.id))
      .onEngineStop(() => this.savePositions());
    this.observer = new ResizeObserver(() => this.resize());
    this.observer.observe(container);
    this.resize();
  }

  pick(id) {
    const now = performance.now();
    if (this.lastPick === id && now - this.pickAt < 350) this.zoom(id);
    this.lastPick = id;
    this.pickAt = now;
    this.onSelect(id);
  }

  marker(node) {
    const kind = node.change || node.severity;
    const color = STYLE.mark(node);
    if (!color) return null;
    const deleted = kind === "deleted";
    if (!this.materials.has(kind)) {
      this.materials.set(kind, new MeshBasicMaterial({ color, wireframe: !deleted, transparent: true,
        opacity: deleted ? 0.26 : 0.8 }));
    }
    const mesh = new Mesh(this.geometry, this.materials.get(kind));
    mesh.scale.setScalar(STYLE.radius(node) * (deleted ? 1 : 1.13));
    return mesh;
  }

  resize() {
    this.graph.width(Math.max(1, this.container.clientWidth));
    this.graph.height(Math.max(1, this.container.clientHeight));
  }

  render(payload, cacheKey, reduced) {
    this.cacheKey = cacheKey;
    this.links = payload.links;
    this.layer?.destroy();
    this.layer = null;
    const batch = payload.nodes.length >= BATCH_THRESHOLD;
    this.reduced = reduced || batch;
    const graphData = simulationGraph(payload, this.cachedPositions());
    this.graph.cooldownTicks(this.reduced ? 0 : 100);
    this.graph.controls().enableDamping = !this.reduced;
    this.graph.enablePointerInteraction(!batch);
    if (batch) {
      this.graph.graphData({ nodes: [], links: [] });
      this.layer = new InstancedGraphLayer(this.container, this.graph.camera(), this.graph.scene(),
        graphData.nodes, graphData.links, STYLE, id => this.pick(id));
    } else {
      this.graph.graphData(graphData);
    }
    this.highlight([]);
    this.graph.cameraPosition(OVERVIEW, ORIGIN, 0);
  }

  highlight(ids, includeNeighbors = false) {
    const highlighted = new Set(ids);
    if (includeNeighbors) {
      for (const link of this.links || []) {
        if (ids.includes(link.source) || ids.includes(link.target)) {
          highlighted.add(link.source);
          highlighted.add(link.target);
        }
      }
    }
    if (this.layer) {
      this.layer.highlight(highlighted);
      return;
    }
    this.graph.nodeColor(node => highlighted.size && !highlighted.has(node.id) ? "#324461" : STYLE.node(node));
    this.graph.linkColor(link => {
      const source = link.source?.id || link.source;
      const target = link.target?.id || link.target;
      if (highlighted.size && !(highlighted.has(source) && highlighted.has(target))) return "#293b55";
      return STYLE.link(link);
    });
  }

  reset() {
    if (this.layer) this.graph.cameraPosition(OVERVIEW, ORIGIN, 0);
    else this.graph.zoomToFit(this.reduced ? 0 : 350, 70);
  }

  zoom(id) {
    const node = this.layer?.byId.get(id) || this.graph.graphData().nodes.find(entry => entry.id === id);
    if (!node || !Number.isFinite(node.z)) return;
    this.graph.cameraPosition({ x: node.x, y: node.y, z: node.z + 105 }, node, this.reduced ? 0 : 450);
  }

  cachedPositions() {
    try {
      return JSON.parse(sessionStorage.getItem(this.cacheKey));
    } catch {
      return null;
    }
  }

  savePositions() {
    if (!this.cacheKey || this.reduced) return;
    const nodes = this.graph.graphData().nodes;
    const coordinates = Object.fromEntries(nodes.map(node => [node.stable_key, [node.x, node.y, node.z]]));
    try {
      sessionStorage.setItem(this.cacheKey, JSON.stringify(coordinates));
    } catch {
      // View remains available with browser storage disabled or full.
    }
  }

  destroy() {
    this.layer?.destroy();
    this.observer.disconnect();
    this.graph.pauseAnimation();
    this.graph._destructor?.();
    this.geometry.dispose();
    for (const material of this.materials.values()) material.dispose();
  }
}
