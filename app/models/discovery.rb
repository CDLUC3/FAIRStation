class Discovery < ApplicationRecord
  belongs_to :candidate_match
  belongs_to :research_activity, optional: true

  validates :pathway, inclusion: { in: %w[station activity] }
  validates :source_system, :source_instance, :external_id, :retrieved_at, presence: true
  validates :source_system, :source_instance, length: { maximum: 128 }
  validates :external_id, uniqueness: { scope: %i[candidate_match_id source_system source_instance pathway research_activity_id] },
    unless: :deleted_activity?
  validates :research_activity, absence: true, if: -> { pathway == "station" }
  validates :research_activity, presence: true, if: -> { pathway == "activity" && !deleted_activity? }
  validate :activity_belongs_to_station, if: :research_activity
  validate :validate_evidence

  private

  def deleted_activity?
    pathway_in_database == "activity" && research_activity_id_in_database.nil? && research_activity_id.nil?
  end

  def activity_belongs_to_station
    return if research_activity.stations.exists?(id: candidate_match&.station_id)

    errors.add(:research_activity, "must belong to the candidate's station")
  end

  def validate_evidence
    return if (evidence.is_a?(Hash) || evidence.is_a?(Array)) && evidence.present?

    errors.add(:evidence, "must be a nonempty object or array")
  end
end
