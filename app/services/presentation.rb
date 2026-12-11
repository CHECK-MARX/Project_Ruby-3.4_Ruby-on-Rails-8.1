module Presentation
  module_function

  def project(project)
    {
      id: project.id,
      name: project.name,
      slug: project.slug,
      source_kind: project.source_kind,
      created_at: project.created_at.utc.iso8601
    }
  end

  def finding(finding)
    {
      id: finding.id, scan_import_id: finding.scan_import_id, provider: finding.provider,
      rule_id: finding.rule_id, severity: finding.severity, original_severity: finding.original_severity,
      message: finding.message, path: finding.path, line: finding.line, source_file_id: finding.source_file_id,
      node_id: finding.code_node_id && Graph::Serializer.graph_id(finding.code_node_id),
      mapped: finding.source_file_id.present?, imported_at: finding.created_at.utc.iso8601
    }
  end

  def snapshot(snapshot)
    {
      id: snapshot.id,
      project_id: snapshot.project_id,
      status: snapshot.status,
      progress: snapshot.progress,
      files_scanned: snapshot.stats.fetch("files_scanned", 0),
      files_total: snapshot.stats.fetch("files_total", 0),
      current_file: snapshot.stats["current_file"],
      unsupported_count: snapshot.stats.fetch("unsupported_count", 0),
      unresolved_reference_count: snapshot.stats.fetch("unresolved_reference_count", 0),
      elapsed_seconds: snapshot.started_at && ((snapshot.finished_at || Time.current) - snapshot.started_at).round,
      diagnostic_count: snapshot.stats.fetch("diagnostic_count", 0),
      error_code: snapshot.error_code,
      revision: snapshot.revision,
      created_at: snapshot.created_at.utc.iso8601
    }
  end
end
