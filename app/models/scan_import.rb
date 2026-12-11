class ScanImport < ApplicationRecord
  belongs_to :snapshot
  belongs_to :imported_by, class_name: "User"
  has_many :findings
  enum :status, %w[queued importing completed failed].index_with(&:itself), validate: true
end
