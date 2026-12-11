class MountedSource < ApplicationRecord
  validates :name, presence: true, length: { maximum: 120 }
  validates :relative_path, presence: true, uniqueness: true, length: { maximum: 1024 }
  validate :relative_path_is_safe

  private

  def relative_path_is_safe
    unless SourceImport::Path.valid?(relative_path)
      errors.add(:relative_path, :invalid)
    end
  end
end
