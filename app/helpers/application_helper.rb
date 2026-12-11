module ApplicationHelper
  STATUS_LABELS = {
    "queued" => "キュー待ち",
    "preparing" => "取り込み準備中",
    "analyzing" => "解析中",
    "importing" => "結果を保存中",
    "completed" => "完了",
    "partial" => "部分成功",
    "failed" => "失敗"
  }.freeze

  def language_labels
    { "ruby" => "Ruby", "java" => "Java", "c" => "C", "cpp" => "C++", "csharp" => "C#",
      "python" => "Python", "javascript" => "JavaScript", "typescript" => "TypeScript", "rust" => "Rust" }
  end

  def node_kind_labels
    { "directory" => "ディレクトリ", "file" => "ファイル", "class" => "クラス", "module" => "モジュール",
      "namespace" => "名前空間", "interface" => "インターフェース", "enum" => "列挙型", "struct" => "構造体",
      "type" => "型", "function" => "関数", "method" => "メソッド" }
  end

  def status_label(snapshot)
    tag.span(STATUS_LABELS.fetch(snapshot.status), class: "status #{snapshot.status}")
  end

  def severity_label(severity)
    { "critical" => "緊急", "high" => "高", "medium" => "中", "low" => "低",
      "info" => "情報", "unknown" => "不明" }.fetch(severity, severity)
  end

  def source_label(project)
    project.archive? ? "ZIP ファイル" : "登録済みディレクトリ"
  end

  def display_time(time)
    time&.in_time_zone&.strftime("%Y/%m/%d %H:%M") || "—"
  end
end
