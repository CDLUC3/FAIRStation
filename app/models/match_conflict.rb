class MatchConflict < ApplicationRecord
  belongs_to :station
  belongs_to :research_activity, optional: true

  scope :unresolved, -> { where(resolved_at: nil) }

  validates :reason, inclusion: { in: %w[title_conflict identity_conflict] }
  validates :pathway, inclusion: { in: %w[station activity] }
  validates :source_system, :source_instance, :external_id, :work, :existing_output, :retrieved_at, presence: true
  validates :research_activity, absence: true, if: -> { pathway == "station" }
  validate :activity_belongs_to_station, if: -> { pathway == "activity" }

  def record_claim(reason:, work:, signals:, output:, retrieved_at:)
    return if [ self.retrieved_at, resolved_at ].compact.any? { |time| time > retrieved_at }

    assign_attributes(reason:, work:, signals:, retrieved_at:, resolved_at: nil, existing_output: output.slice(:id, :doi, :title))
  end

  private

  def activity_belongs_to_station
    return if research_activity && research_activity.stations.exists?(id: station_id)

    errors.add(:research_activity, "must belong to the conflict's station")
  end
end
