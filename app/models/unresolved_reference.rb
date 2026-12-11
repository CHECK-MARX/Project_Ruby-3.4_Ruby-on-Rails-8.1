class UnresolvedReference < ApplicationRecord
  belongs_to :snapshot
  belongs_to :source_node, class_name: "CodeNode"
end
