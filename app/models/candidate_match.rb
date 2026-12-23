class CandidateMatch < ApplicationRecord
  belongs_to :station
  belongs_to :output
  has_many :match_reviews, dependent: :restrict_with_error
  has_many :match_evidence, dependent: :delete_all
  has_many :research_activities, -> { distinct }, through: :match_evidence

  DISMISS_REASONS = %w[not_this_reserve duplicate not_research_output other].freeze

  scope :titled, -> { joins(:output).where("TRIM(outputs.title) <> ''") }
  scope :outside_publication_list, -> { where.not(id: MatchEvidence.where(pathway: "publication_list").select(:candidate_match_id)) }

  # Deferral sets an undecided match aside without taking a review snapshot.
  with_options if: :deferred_at? do
    validates :review_status, inclusion: { in: [ "pending" ] }
    validates :deferred_by_rams_user_id, numericality: { only_integer: true, greater_than: 0 }
    validates :deferred_by_name, presence: true, length: { maximum: 255 }
  end
  validates :deferred_by_rams_user_id, :deferred_by_name, :deferral_note, absence: true, unless: :deferred_at?

  validates :decided_by_rams_user_id, :rams_project_id, numericality: { only_integer: true, greater_than: 0 }, allow_nil: true
  with_options if: :decided_by_rams_user_id? do
    validates :decided_by_name, presence: true, length: { maximum: 255 }
    validates :reviewed_at, presence: true
    validates :review_status, inclusion: { in: %w[confirmed rejected] }
  end
  validates :decided_by_name, :rams_project_id, :dismiss_reason, absence: true, unless: :decided_by_rams_user_id?
  validates :rams_project_id, absence: true, unless: -> { review_status == "confirmed" }
  validates :dismiss_reason, absence: true, unless: -> { review_status == "rejected" }
  validates :review_note, absence: true, if: -> { decided_by_rams_user_id? && review_status == "confirmed" }
  validates :dismiss_reason, inclusion: { in: DISMISS_REASONS }, allow_nil: true
  validates :output_id, uniqueness: { scope: :station_id }
  validates :score, numericality: true
  validates :review_status, inclusion: { in: %w[pending confirmed rejected] }
  validates :reviewed_score, numericality: true, unless: -> { review_status == "pending" }
  validates_associated :match_evidence, on: :update, if: :will_save_change_to_station_id?
  validate :validate_review_snapshot

  def restore_dismissal!
    update!(review_status: "pending", review_note: nil, reviewed_at: nil, reviewed_score: nil,
      reviewed_evidence: nil, decided_by_rams_user_id: nil, decided_by_name: nil, dismiss_reason: nil)
  end

  def clear_deferral
    assign_attributes(deferred_at: nil, deferred_by_rams_user_id: nil, deferred_by_name: nil, deferral_note: nil)
  end

  def record_review!(status:, score:, evidence:, note: nil)
    clear_deferral
    update!(review_status: status, review_note: note, reviewed_score: score, reviewed_evidence: evidence, reviewed_at: Time.current)
  end

  private

  def validate_review_snapshot
    if review_status == "pending"
      errors.add(:reviewed_evidence, "and score must be empty until reviewed") unless reviewed_evidence.nil? && reviewed_score.nil?
    else
      errors.add(:reviewed_evidence, "must be a nonempty object or array") unless structured_evidence?(reviewed_evidence)
    end
  end

  def structured_evidence?(value)
    (value.is_a?(Hash) || value.is_a?(Array)) && value.present?
  end
end
