class Finding < ApplicationRecord
  SEVERITIES = %w[critical high medium low info unknown].freeze

  belongs_to :snapshot
  belongs_to :scan_import
  belongs_to :source_file, optional: true
  belongs_to :code_node, optional: true
  enum :severity, SEVERITIES.index_with(&:itself), validate: true
end
