class SnapshotRequestKey < ApplicationRecord
  self.table_name = "snapshot_requests"
  belongs_to :snapshot
end
