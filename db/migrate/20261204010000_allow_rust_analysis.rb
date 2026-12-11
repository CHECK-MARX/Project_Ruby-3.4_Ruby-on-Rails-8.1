class AllowRustAnalysis < ActiveRecord::Migration[8.1]
  ORIGINAL = "'ruby','java','c','cpp','csharp','python','javascript','typescript'".freeze

  def up
    set_allowed_languages("#{ORIGINAL},'rust'")
  end

  def down
    set_allowed_languages(ORIGINAL)
  end

  private

  def set_allowed_languages(languages)
    %i[source_files code_nodes].each do |table|
      name = "#{table}_language_allowed"
      remove_check_constraint table, name: name
      add_check_constraint table, "language IN (#{languages})", name: name
    end
  end
end
