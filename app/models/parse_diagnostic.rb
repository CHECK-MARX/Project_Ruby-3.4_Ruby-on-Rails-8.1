class ParseDiagnostic < ApplicationRecord
  belongs_to :snapshot
  belongs_to :source_file, optional: true
end
