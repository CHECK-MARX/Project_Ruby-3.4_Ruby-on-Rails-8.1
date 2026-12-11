import { Controller } from "@hotwired/stimulus";
import { visit } from "@hotwired/turbo";
import { GraphRenderer } from "../universe/graph_renderer";
import { action, EDGE_LABELS, element, KIND_LABELS, renderInspector, renderSource } from "../universe/inspector";

import { relatedView } from "../universe/graph_state.mjs";

const NODE_ID = /^n[0-9]+$/;

export default class extends Controller {
  static values = { graphUrl: String, nodesUrl: String, sourceUrl: String, snapshotId: Number };
  static targets = [
    "canvas", "fallback", "feedback", "inspector", "tree", "links", "source", "search",
    "language", "kind", "edge", "level", "viewSwitch", "retry", "motion",
    "mode", "severity", "severityField", "from", "compareField",
  ];

  connect() {
    this.requests = {};
    this.payload = { nodes: [], links: [] };
    this.motionReduced = matchMedia("(prefers-reduced-motion: reduce)").matches;
    this.useList = false;
    this.renderMotionState();
    try {
      this.renderer = new GraphRenderer(this.canvasTarget, id => this.select(id));
    } catch {
      this.useList = true;
    }
    this.renderView();
    this.restore();
  }

  disconnect() {
    clearTimeout(this.searchTimer);
    Object.values(this.requests).forEach(request => request.abort());
    this.renderer?.destroy();
    this.renderer = null;
  }

  restore() {
    const params = new URLSearchParams(location.search);
    this.languageTarget.value = params.get("languages") || "";
    this.kindTarget.value = params.get("node_kinds") || "";
    this.edgeTarget.value = params.get("edge_kinds") || "";
    this.levelTarget.value = ["file", "directory", "symbol"].includes(params.get("level"))
      ? params.get("level") : "file";
    this.searchTarget.value = params.get("q") || "";
    this.modeTarget.value = ["warnings", "diff"].includes(params.get("mode")) ? params.get("mode") : "structure";
    this.severityTarget.value = params.get("severity") || "";
    this.fromTarget.value = params.get("from") || "";
    this.findingLine = Number(params.get("line")) || null;
    this.syncMode();
    this.focus = NODE_ID.test(params.get("focus")) ? params.get("focus") : null;
    this.selected = NODE_ID.test(params.get("node")) ? params.get("node") : null;
    this.loadGraph();
    if (this.selected) this.select(this.selected, false);
    else this.clearInspector();
  }

  remember(replace = false) {
    const url = new URL(location.href);
    const values = {
      languages: this.languageTarget.value, node_kinds: this.kindTarget.value,
      edge_kinds: this.edgeTarget.value, level: this.levelTarget.value === "file" ? "" : this.levelTarget.value,
      q: this.searchTarget.value.trim(), focus: this.focus, node: this.selected,
      mode: this.modeTarget.value === "structure" ? "" : this.modeTarget.value,
      severity: this.modeTarget.value === "warnings" ? this.severityTarget.value : "",
      from: this.modeTarget.value === "diff" ? this.fromTarget.value : "",
      line: this.findingLine,
    };
    for (const [key, value] of Object.entries(values)) {
      if (value) url.searchParams.set(key, value);
      else url.searchParams.delete(key);
    }
    if (url.href !== location.href) {
      if (replace) history.replaceState(history.state, "", url);
      else history.pushState(history.state, "", url);
    }
  }

  async request(channel, url) {
    this.requests[channel]?.abort();
    const controller = new AbortController();
    this.requests[channel] = controller;
    const response = await fetch(url, {
      headers: { Accept: "application/json" },
      signal: controller.signal,
    });
    if (!response.ok) throw new Error("API request failed");
    return response.json();
  }

  graphParams() {
    const params = new URLSearchParams({ level: this.levelTarget.value });
    if (this.languageTarget.value) params.set("languages", this.languageTarget.value);
    if (this.kindTarget.value) params.set("node_kinds", this.kindTarget.value);
    if (this.edgeTarget.value) params.set("edge_kinds", this.edgeTarget.value);
    if (this.focus) params.set("focus", this.focus);
    params.set("mode", this.modeTarget.value);
    if (this.modeTarget.value === "warnings" && this.severityTarget.value) params.set("severity", this.severityTarget.value);
    if (this.modeTarget.value === "diff" && this.fromTarget.value) params.set("from", this.fromTarget.value);
    return params;
  }

  async loadGraph() {
    this.retryTarget.hidden = true;
    try {
      const params = this.graphParams();
      const { data, meta } = await this.request("graph", `${this.graphUrlValue}?${params}`);
      this.payload = data;
      this.meta = meta;
      this.applyPayload();
      if (data.level !== this.levelTarget.value) {
        this.levelTarget.value = data.level;
        this.focus = null;
        this.remember(true);
      }
      if (this.searchTarget.value.trim()) await this.loadSearch();
    } catch (error) {
      if (error.name === "AbortError") return;
      this.feedbackTarget.textContent = "グラフを取得できませんでした。";
      this.retryTarget.hidden = false;
      this.useList = true;
      this.renderView();
      await this.loadSearch();
    }
  }

  applyPayload(data = this.payload) {
    this.visible = data;
    const cacheKey = `code-universe:${this.snapshotIdValue}:${this.graphParams()}`;
    this.renderer?.render(data, cacheKey, this.motionReduced);
    if (this.selected) this.highlightSelection(this.selected, this.node?.file_id);
    this.renderTree(data.nodes);
    this.renderLinks(data);
    this.setFeedback();
  }

  setFeedback() {
    const data = this.visible || this.payload;
    const warnings = [];
    if (!this.renderer) warnings.push("WebGL を利用できないため、一覧を表示しています。");
    if (data.scan_status === "not_imported") warnings.push("診断未取込");
    if (data.scan_status === "imported_empty") warnings.push("このSARIFには検出なし");
    if (this.modeTarget.value === "diff" && !this.fromTarget.value) warnings.push("比較元を選択してください。");
    if (this.payload.truncated) warnings.push("上限を超えたため、グラフを一部表示しています。");
    if (data.nodes.length === 0) warnings.push("表示条件に一致するノードがありません。");
    else warnings.push(`${data.nodes.length} ノード · ${data.links.length} エッジ`);
    this.feedbackTarget.textContent = warnings.join(" ");
  }

  renderTree(nodes) {
    const byParent = new Map();
    const ids = new Set(nodes.map(node => node.id));
    for (const node of [...nodes].sort((a, b) => a.path.localeCompare(b.path) || a.label.localeCompare(b.label))) {
      const parent = ids.has(node.parent_id) ? node.parent_id : null;
      const list = byParent.get(parent) || [];
      list.push(node);
      byParent.set(parent, list);
    }
    const build = (parent, remainingDepth) => {
      const list = element("ul", null, "tree-list");
      for (const node of byParent.get(parent) || []) {
        const item = element("li");
        const button = action(node.label, "choose", { nodeId: node.id }, "tree-node");
        button.disabled = node.change === "deleted";
        if (node.change) button.classList.add(node.change);
        button.title = `${KIND_LABELS[node.kind] || node.kind} · ${node.path}`;
        button.setAttribute("aria-pressed", String(this.selected === node.id));
        const dot = element("i", null, `language-dot ${node.language || "folder"}`);
        dot.setAttribute("aria-hidden", "true");
        button.prepend(dot);
        item.append(button);
        if (byParent.has(node.id) && remainingDepth > 0) item.append(build(node.id, remainingDepth - 1));
        list.append(item);
      }
      return list;
    };
    if (nodes.length) this.treeTarget.replaceChildren(build(null, 512));
    else this.treeTarget.replaceChildren(element("p", "一致するノードがありません。", "muted"));
  }

  renderLinks(data) {
    const nodes = new Map(data.nodes.map(node => [node.id, node]));
    const items = data.links.slice(0, 300).map(link => {
      const item = element("li");
      item.append(action(nodes.get(link.source).label, "choose", { nodeId: link.source }, "text-button"),
        element("span", EDGE_LABELS[link.kind], "edge-label"),
        action(nodes.get(link.target).label, "choose", { nodeId: link.target }, "text-button"));
      return item;
    });
    if (!items.length) items.push(element("li", "表示中のノード間に関係はありません。", "muted"));
    if (data.links.length > items.length) items.push(element("li", "先頭300件を表示しています。", "muted"));
    this.linksTarget.replaceChildren(...items);
  }

  filter() {
    this.remember();
    this.loadGraph();
  }

  changeMode() {
    this.syncMode();
    this.filter();
  }

  syncMode() {
    this.severityFieldTarget.hidden = this.modeTarget.value !== "warnings";
    this.compareFieldTarget.hidden = this.modeTarget.value !== "diff";
  }

  changeLevel() {
    this.focus = null;
    this.filter();
  }

  resetFilters() {
    for (const control of [this.languageTarget, this.kindTarget, this.edgeTarget, this.searchTarget, this.severityTarget]) control.value = "";
    this.levelTarget.value = "file";
    this.focus = null;
    this.filter();
  }

  search() {
    clearTimeout(this.searchTimer);
    this.searchTimer = setTimeout(() => {
      this.remember(true);
      this.loadSearch();
    }, 100);
  }

  async loadSearch() {
    const query = this.searchTarget.value.trim();
    if (!query && this.payload.nodes.length && this.retryTarget.hidden) {
      this.requests.search?.abort();
      this.renderTree(this.visible?.nodes || this.payload.nodes);
      this.renderer?.highlight(this.selected ? [this.selected] : [], true);
      return;
    }
    const params = this.graphParams();
    params.set("q", query);
    params.set("per_page", "100");
    try {
      const { data, meta } = await this.request("search", `${this.nodesUrlValue}?${params}`);
      this.renderTree(data);
      const matches = new Set(data.map(node => node.id));
      const paths = new Set(data.map(node => node.path));
      this.renderer?.highlight(this.payload.nodes.filter(node => matches.has(node.id) || paths.has(node.path)).map(node => node.id));
      if (this.retryTarget.hidden && query) this.feedbackTarget.textContent = `検索結果 ${meta.total} 件`;
    } catch (error) {
      if (error.name !== "AbortError") this.treeTarget.textContent = "ノードを取得できませんでした。";
    }
  }

  choose(event) {
    this.select(event.currentTarget.dataset.nodeId);
  }

  async select(id, remember = true) {
    if (!NODE_ID.test(id)) return;
    this.selected = id;
    this.requests.source?.abort();
    this.highlightSelection(id);
    if (remember) {
      this.findingLine = null;
      this.remember();
    }
    for (const button of this.treeTarget.querySelectorAll("button[data-node-id]")) {
      button.setAttribute("aria-pressed", String(button.dataset.nodeId === id));
    }
    this.inspectorTarget.textContent = "詳細を読み込んでいます…";
    try {
      const { data } = await this.request("detail", `${this.nodesUrlValue}/${id}`);
      if (this.selected !== id) return;
      this.node = data;
      this.highlightSelection(id, data.file_id);
      renderInspector(this.inspectorTarget, data);
      if (data.file_id) {
        const line = this.findingLine || data.start_line || 1;
        await this.loadSource(data.file_id, Math.max(1, line - 5), line);
      }
    } catch (error) {
      if (error.name !== "AbortError") this.inspectorTarget.textContent = "詳細を取得できませんでした。";
    }
  }

  highlightSelection(id, fileId) {
    const nodes = this.visible?.nodes || this.payload.nodes;
    const target = nodes.find(node => node.id === id) ||
      (fileId && nodes.find(node => node.file_id === fileId && node.kind === "file"));
    this.renderer?.highlight(target ? [target.id] : [], true);
  }

  async loadSource(fileId, first, highlightedLine) {
    const url = this.sourceUrlValue.replace("FILE_ID", fileId);
    try {
      const { data } = await this.request("source", `${url}?start_line=${first}&end_line=${Number(first) + 39}`);
      if (this.hasSourceTarget) renderSource(this.sourceTarget, data, fileId, highlightedLine);
    } catch (error) {
      if (error.name !== "AbortError" && this.hasSourceTarget) this.sourceTarget.textContent = "ソースを取得できませんでした。";
    }
  }

  showFinding(event) {
    const { fileId, line } = event.currentTarget.dataset;
    this.findingLine = Number(line);
    this.remember();
    this.loadSource(fileId, Math.max(1, this.findingLine - 5), this.findingLine);
  }

  sourcePage(event) {
    const { fileId, start } = event.currentTarget.dataset;
    this.loadSource(fileId, Number(start));
  }

  expand(event) {
    const { nodeId, kind } = event.currentTarget.dataset;
    this.focus = nodeId;
    this.levelTarget.value = kind === "directory" ? "directory" : "symbol";
    this.filter();
  }

  onlyRelated() {
    if (!this.node) return;
    const ids = [this.node.id, ...this.node.relations.map(relation => relation.id)];
    const related = relatedView(this.payload, ids);
    if (related.nodes.length) {
      this.applyPayload(related);
    } else {
      this.focus = this.node.id;
      this.levelTarget.value = this.node.kind === "directory" ? "directory" : "symbol";
      this.filter();
    }
  }

  clearInspector() {
    this.requests.detail?.abort();
    this.requests.source?.abort();
    this.selected = null;
    this.findingLine = null;
    this.node = null;
    this.inspectorTarget.replaceChildren(element("p", "ノードを選択してください。", "muted"));
    this.renderer?.highlight([]);
  }

  keyboard(event) {
    if (event.key === "/" && !event.target.matches?.("input, textarea, select, [contenteditable]")) {
      event.preventDefault();
      this.searchTarget.focus();
    } else if (event.key === "Escape" && this.selected) {
      this.clearInspector();
      this.remember();
    }
  }

  renderView() {
    this.canvasTarget.hidden = this.useList;
    this.fallbackTarget.hidden = !this.useList;
    this.viewSwitchTarget.hidden = !this.renderer;
    this.viewSwitchTarget.textContent = this.useList ? "3D表示" : "一覧表示";
  }

  switchView() {
    if (!this.renderer) return;
    this.useList = !this.useList;
    this.renderView();
  }

  changeSnapshot(event) { visit(event.currentTarget.value); }
  resetCamera() { this.renderer?.reset(); }

  toggleMotion() {
    this.motionReduced = !this.motionReduced;
    this.renderMotionState();
    this.applyPayload(this.visible);
  }

  renderMotionState() {
    this.motionTarget.setAttribute("aria-pressed", String(this.motionReduced));
    this.motionTarget.textContent = this.motionReduced ? "アニメーションを再開" : "アニメーションを停止";
  }
}
