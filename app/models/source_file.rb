class SourceFile < ApplicationRecord
  LANGUAGES = %w[ruby java c cpp csharp python javascript typescript rust].freeze

  belongs_to :snapshot
  has_many :code_nodes
  enum :language, LANGUAGES.index_with(&:itself), validate: true
  enum :parse_status, { parsed: "parsed", parse_error: "parse_error" }, validate: true
end
