class Snapshot < ApplicationRecord
  READY_STATES = %w[completed partial].freeze
  ACTIVE_STATES = %w[queued preparing analyzing importing].freeze
  STATES = (ACTIVE_STATES + READY_STATES + %w[failed]).freeze
  UUID = /\A[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}\z/i
  COMMIT = /\A(?:[0-9a-f]{40}|[0-9a-f]{64})\z/

  belongs_to :project
  has_many :source_files
  has_many :code_nodes
  has_many :code_edges
  has_many :unresolved_references
  has_many :parse_diagnostics
  has_many :scan_imports
  has_many :findings
  belongs_to :duplicate_of, class_name: "Snapshot", optional: true
  enum :status, STATES.index_with(&:itself), validate: true

  validates :request_key, presence: true, format: { with: UUID }
  validates :revision, format: { with: COMMIT }, allow_nil: true
  validates :progress, numericality: { only_integer: true, in: 0..100 }

  scope :ready, -> { where(status: READY_STATES) }
  scope :canonical_only, -> { where(duplicate_of_id: nil) }
  scope :active, -> { where(status: ACTIVE_STATES) }

  def canonical
    duplicate_of || self
  end

  def ready?
    status.in?(READY_STATES)
  end

  def ensure_ready!
    return if ready?

    raise ApplicationError.new("SNAPSHOT_NOT_READY", "スナップショットの解析完了をお待ちください。")
  end

  def active?
    status.in?(ACTIVE_STATES)
  end
end
