class Project < ApplicationRecord
  enum :source_kind, { archive: "archive", mounted: "mounted" }, validate: true
  belongs_to :created_by, class_name: "User"
  has_many :snapshots, dependent: :destroy
  has_one :latest_snapshot, -> { order(created_at: :desc, id: :desc) }, class_name: "Snapshot"

  normalizes :name, with: ->(value) { value.strip }
  validates :name, presence: true, length: { maximum: 120 }
  validates :slug, presence: true, uniqueness: true, length: { maximum: 80 },
    format: { with: /\A[a-z0-9]+(?:-[a-z0-9]+)*\z/ }
  validates :source_locator, presence: true
  validate :valid_language_overrides

  def valid_language_overrides
    valid = language_overrides.is_a?(Hash) && language_overrides.size <= 32 &&
      language_overrides.all? do |extension, language|
        extension.match?(/\A\.[a-z0-9]{1,12}\z/) && SourceFile::LANGUAGES.include?(language)
      end
    errors.add(:language_overrides, :invalid) unless valid
  end

  def mounted_source
    MountedSource.find_by(id: source_locator) if mounted?
  end
end
