# Signals supporting one candidate from one source record and station or activity.
class MatchEvidence < ApplicationRecord
  SOURCE_SCOPE = %i[candidate_match_id source_system source_instance pathway research_activity_id].freeze

  belongs_to :candidate_match
  belongs_to :research_activity, optional: true

  validates :pathway, inclusion: { in: %w[station activity] }
  validates :source_system, :source_instance, :external_id, :retrieved_at, presence: true
  validates :source_system, :source_instance, length: { maximum: 128 }
  validates :external_id, uniqueness: { scope: SOURCE_SCOPE }, if: :identity_changed?, unless: :deleted_activity?
  validates :research_activity, absence: true, if: -> { pathway == "station" }
  validate :activity_belongs_to_station, if: -> { pathway == "activity" && !deleted_activity? }
  validate :validate_signals

  private

  def identity_changed?
    new_record? || will_save_change_to_external_id? || SOURCE_SCOPE.any? { |field| will_save_change_to_attribute?(field) }
  end

  def deleted_activity?
    pathway_in_database == "activity" && research_activity_id_in_database.nil? && research_activity_id.nil?
  end

  def activity_belongs_to_station
    return if research_activity_id && ActivityStation.exists?(research_activity_id:, station_id: candidate_match&.station_id)

    errors.add(:research_activity, "must belong to the candidate's station")
  end

  def validate_signals
    return if (signals.is_a?(Hash) || signals.is_a?(Array)) && signals.present?

    errors.add(:signals, "must be a nonempty object or array")
  end
end
