module SourceImport
  module Path
    SOURCE_EXTENSIONS = %w[.rb .java .c .h .cpp .cc .cxx .hpp .hh .hxx .cs .py .js .jsx .mjs .cjs .ts .tsx .rs].freeze
    EXCLUDED_DIRECTORIES = %w[.git node_modules vendor dist build __pycache__ .venv].freeze
    SECRET_SUFFIXES = %w[.pem .p12 .pfx .key .jks .keystore].freeze
    SECRET_NAMES = %w[id_rsa id_ed25519 credentials.yml .netrc].freeze

    module_function

    def valid?(value)
      return false unless value.is_a?(String) && value.valid_encoding? && value.bytesize.in?(1..1024)
      return false if value.match?(/[\x00-\x1f\x7f\\:]/)

      value.split("/", -1).all? { |segment| segment.present? && !segment.in?([ ".", ".." ]) }
    end

    def source_extension?(value)
      SOURCE_EXTENSIONS.include?(File.extname(value).downcase)
    end

    def excluded?(value)
      parts = value.downcase.split("/")
      name = parts.pop
      (parts & EXCLUDED_DIRECTORIES).any? || name.start_with?(".env") ||
        name.in?(SECRET_NAMES) || File.extname(name).in?(SECRET_SUFFIXES)
    end
  end
end
