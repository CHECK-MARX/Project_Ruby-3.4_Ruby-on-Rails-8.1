class CodeNode < ApplicationRecord
  KINDS = %w[directory file class module namespace interface enum struct type function method].freeze

  belongs_to :snapshot
  belongs_to :source_file, optional: true
  has_many :outgoing_edges, class_name: "CodeEdge", foreign_key: :from_node_id, inverse_of: :from_node
  has_many :incoming_edges, class_name: "CodeEdge", foreign_key: :to_node_id, inverse_of: :to_node
  enum :kind, KINDS.index_with(&:itself), validate: true, prefix: true
end
