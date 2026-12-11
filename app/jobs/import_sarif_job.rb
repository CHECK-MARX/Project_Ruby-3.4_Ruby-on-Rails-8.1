class ImportSarifJob < ApplicationJob
  queue_as :analysis

  def perform(import_id)
    scan = ScanImport.find_by(id: import_id)
    return unless scan && ScanImport.where(id: import_id, status: "queued")
      .update_all(status: "importing", updated_at: Time.current) == 1

    Sarif::Importer.new(scan.reload).call
  end
end
