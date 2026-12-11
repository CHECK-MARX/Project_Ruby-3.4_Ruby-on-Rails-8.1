class CodeEdge < ApplicationRecord
  KINDS = %w[contains imports inherits].freeze

  belongs_to :snapshot
  belongs_to :from_node, class_name: "CodeNode", inverse_of: :outgoing_edges
  belongs_to :to_node, class_name: "CodeNode", inverse_of: :incoming_edges
  enum :kind, KINDS.index_with(&:itself), validate: true, prefix: true
end
