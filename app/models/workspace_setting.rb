class WorkspaceSetting < ApplicationRecord
  validates :retention_days, numericality: { only_integer: true, in: 1..365 }

  def self.retention_days
    find_by(id: 1)&.retention_days || 30
  end
end
