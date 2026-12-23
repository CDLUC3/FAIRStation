class MatchReview < ApplicationRecord
  DECISIONS = %w[confirmed dismissed].freeze
  FOLLOW_UPS = %w[dismissal_updated restored].freeze

  belongs_to :candidate_match
  belongs_to :api_client, optional: true
  belongs_to :original_review, class_name: "MatchReview", optional: true

  scope :decisions, -> { where(event: DECISIONS) }
  # A restored dismissal was withdrawn. A later review starts a new decision.
  scope :standing_decisions, -> {
    restored = MatchReview.unscoped.where(event: "restored").select(:original_review_id)
    decisions.where.not(id: restored)
  }

  validates :event, inclusion: { in: DECISIONS + FOLLOW_UPS }
  validates :reviewer_name, presence: true
  validates :rams_user_id, numericality: { only_integer: true, greater_than: 0 }
  # Backfilled decisions have no recorded calling client or external reserve ID.
  validates :rams_reserve_id, numericality: { only_integer: true, greater_than: 0 }, on: :create
  validates :api_client, presence: true, on: :create
  validates :rams_project_id, absence: true, unless: -> { event == "confirmed" }
  validates :dismiss_reason, :note, absence: true, if: -> { %w[confirmed restored].include?(event) }
  validates :dismiss_reason, inclusion: { in: CandidateMatch::DISMISS_REASONS }, allow_nil: true
  validates :queue_position, numericality: { only_integer: true, greater_than: 0 }, allow_nil: true
  validates :deferred_at, absence: true, unless: -> { DECISIONS.include?(event) && queue_position.nil? }
  validates :score, :evidence, presence: true, if: -> { DECISIONS.include?(event) }
  validate :check_original_review

  def readonly?
    persisted? || super
  end

  private

  def check_original_review
    if FOLLOW_UPS.include?(event)
      return if original_review&.event == "dismissed" && original_review.candidate_match_id == candidate_match_id

      errors.add(:original_review, "must be a dismissal of this match")
    elsif original_review
      errors.add(:original_review, "must be absent on a new decision")
    end
  end
end
