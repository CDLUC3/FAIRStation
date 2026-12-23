module Matching
  # The same reserve and source boundary applies to RAMS cards and review snapshots.
  class LeadProjects
    def self.for(candidates, station:, source:, preload_people: false)
      ids = candidates.flat_map(&:match_evidence).filter_map(&:research_activity_id)
      projects = station.research_activities.where(id: ids).joins(:source_identifiers)
        .where(source_identifiers: source).select("research_activities.*, source_identifiers.external_id AS rams_id")
      projects = projects.preload(activity_people: :person) if preload_people
      projects.order(:id).index_by(&:id)
    end

    def self.suggestions(projects)
      projects.values.map { |project| { rams_project_id: project.rams_id.to_i, title: project.title } }
    end
  end
end
