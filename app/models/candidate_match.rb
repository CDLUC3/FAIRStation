class CandidateMatch < ApplicationRecord
  self.ignored_columns += %w[research_activity_id]

  belongs_to :station
  belongs_to :output
  has_many :match_evidence, dependent: :delete_all
  has_many :research_activities, -> { distinct }, through: :match_evidence

  validates :output_id, uniqueness: { scope: :station_id }
  validates_associated :match_evidence, on: :update, if: :will_save_change_to_station_id?
  validates :score, numericality: true
  validates :review_status, inclusion: { in: %w[pending confirmed rejected] }
  validates :reviewed_score, numericality: true, unless: -> { review_status == "pending" }
  validate :validate_evidence
  validate :validate_review_snapshot

  def record_review!(status:, score:, evidence:, note: nil)
    update!(review_status: status, review_note: note, reviewed_score: score, reviewed_evidence: evidence, reviewed_at: Time.current)
  end

  private

  def validate_evidence
    errors.add(:evidence, "must be a nonempty object or array") unless structured_evidence?(evidence)
  end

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
