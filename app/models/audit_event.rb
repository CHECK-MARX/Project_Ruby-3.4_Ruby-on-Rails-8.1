class AuditEvent < ApplicationRecord
  belongs_to :actor, class_name: "User", optional: true

  def self.record!(action, target, actor: nil, payload: {})
    create!(actor:, action:, target_type: target.class.name, target_id: target.id, payload:)
  end
end
