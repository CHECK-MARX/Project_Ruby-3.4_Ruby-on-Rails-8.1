export const KIND_LABELS = {
  directory: "ディレクトリ", file: "ファイル", class: "クラス", module: "モジュール",
  namespace: "名前空間", interface: "インターフェース", enum: "列挙型", struct: "構造体",
  type: "型", function: "関数", method: "メソッド",
};
export const EDGE_LABELS = { contains: "包含", imports: "参照", inherits: "継承" };
const LANGUAGES = { ruby: "Ruby", java: "Java", c: "C", cpp: "C++", csharp: "C#",
  python: "Python", javascript: "JavaScript", typescript: "TypeScript", rust: "Rust" };

export function element(tag, text, className) {
  const item = document.createElement(tag);
  if (text != null) item.textContent = text;
  if (className) item.className = className;
  return item;
}

export function action(label, handler, values = {}, className = "button subtle") {
  const button = element("button", label, className);
  button.type = "button";
  button.dataset.action = `universe#${handler}`;
  Object.assign(button.dataset, values);
  return button;
}

export function renderInspector(container, data) {
  const heading = element("h3", data.qualified_name);
  const metadata = element("dl", null, "node-metadata");
  const fields = [
    ["種別", KIND_LABELS[data.kind]], ["言語", LANGUAGES[data.language]], ["パス", data.path],
    ["行範囲", data.start_line ? `${data.start_line}–${data.end_line}` : null],
    ["行数", data.size], ["関連", data.related_count],
  ];
  for (const [term, value] of fields) {
    if (value != null) metadata.append(element("dt", term), element("dd", value));
  }

  const commands = element("div", null, "inspector-commands");
  if (data.kind === "directory" || data.file_id) {
    commands.append(action("展開", "expand", { nodeId: data.id, kind: data.kind }));
  }
  if (data.parent_id) commands.append(action("親へ移動", "choose", { nodeId: data.parent_id }));
  commands.append(action("関連のみ表示", "onlyRelated", { nodeId: data.id }));

  const source = element("section", null, "source-code");
  source.setAttribute("aria-label", "ソースコード");
  source.dataset.universeTarget = "source";
  if (data.file_id) source.append(element("p", "ソースを取得しています…", "muted"));

  const relations = element("section", null, "inspector-relations");
  relations.append(element("h3", "関連ノード"));
  if (data.relations.length) {
    const list = element("ul", null, "plain-list");
    for (const relation of data.relations) {
      const item = element("li");
      item.append(action(relation.label, "choose", { nodeId: relation.id }, "text-button"),
        element("span", EDGE_LABELS[relation.kind], "muted relation-kind"));
      list.append(item);
    }
    relations.append(list);
  } else {
    relations.append(element("p", "関連ノードはありません。", "muted"));
  }
  const findings = element("section", null, "inspector-relations");
  findings.append(element("h3", "SARIF 警告"));
  if (data.scan_status === "not_imported") {
    findings.append(element("p", "診断未取込", "muted"));
  } else if (data.scan_status === "imported_empty") {
    findings.append(element("p", "このSARIFには検出なし", "muted"));
  } else if (!data.findings.length) {
    findings.append(element("p", "このノードに紐付く検出はありません。", "muted"));
  } else {
    for (const finding of data.findings) {
      const item = element("div", null, "finding-detail");
      item.append(element("span", finding.severity, `severity ${finding.severity}`), element("strong", finding.rule_id),
        element("p", finding.message), element("small", finding.provider, "muted"));
      if (finding.line && data.file_id) {
        item.append(action(`${finding.line} 行`, "showFinding", { fileId: data.file_id, line: finding.line }));
      }
      findings.append(item);
    }
  }
  container.replaceChildren(heading, metadata, commands, source, relations, findings);
}

export function renderSource(container, data, fileId, highlightedLine) {
  const code = element("div", null, "code-lines");
  for (const row of data.lines) {
    const line = element("div", null, row.number === highlightedLine ? "code-line marked" : "code-line");
    line.append(element("span", row.number, "line-number"), element("code", row.text));
    code.append(line);
  }

  const navigation = element("div", null, "source-navigation");
  if (data.start_line > 1) {
    navigation.append(action("前の行", "sourcePage", { fileId, start: Math.max(1, data.start_line - 40) }));
  }
  if (data.end_line < data.line_count) {
    navigation.append(action("次の行", "sourcePage", { fileId, start: data.end_line + 1 }));
  }
  const status = data.lines.length ? `${data.start_line}–${data.end_line} 行` : "表示できる行がありません。";
  container.replaceChildren(element("h3", "ソースコード"), element("p", status, "muted"), code, navigation);
  code.querySelector(".marked")?.scrollIntoView({ block: "nearest" });
}
