class MatchEvidence < ApplicationRecord
  belongs_to :candidate_match
  belongs_to :research_activity, optional: true

  validates :pathway, inclusion: { in: %w[station activity publication_list] }
  validates :source_system, :source_instance, length: { maximum: 128 }
  validates :source_system, :source_instance, :external_id, :retrieved_at, presence: true
  validates :research_activity, absence: true, unless: -> { pathway == "activity" }
  validate :activity_belongs_to_station, if: -> { pathway == "activity" }
  validate :structured_signals

  def publication_list?
    pathway == "publication_list"
  end

  private

  def activity_belongs_to_station
    return if pathway_in_database == "activity" && research_activity_id_in_database.nil? && research_activity_id.nil?
    return if research_activity && research_activity.stations.exists?(id: candidate_match&.station_id)

    errors.add(:research_activity, "must belong to the candidate's station")
  end

  def structured_signals
    return if (signals.is_a?(Hash) || signals.is_a?(Array)) && signals.present?

    errors.add(:signals, "must be a nonempty object or array")
  end
end
