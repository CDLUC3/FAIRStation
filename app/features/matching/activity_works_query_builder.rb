module Matching
  class ActivityWorksQueryBuilder
    class InsufficientEvidence < StandardError; end

    def initialize(station:, activity_id:)
      @station = station
      @activity = station.research_activities.find(activity_id)
    end

    def build
      {
        _source: %w[doi title publication_date work_type authors.full authors.orcid],
        query: { bool: criteria },
        highlight: { fields: { title: {}, abstract_text: {} } }
      }
    end

    private

    def criteria
      { must: [ qualifying_evidence ], should: ranking_clauses, filter: publication_filters }.compact
    end

    def qualifying_evidence
      pis = @activity.people.where(activity_people: { is_principal_investigator: true }).order(:id).to_a
      orcids = pis.filter_map { |person| WorksQuery::AuthorOrcid.clause(person) }
      names = pis.map { |person| WorksQuery::AuthorName.clause(person) }
      taxa = WorksQuery::TaxonomicPhrases.clauses(@activity.taxonomic_keywords)

      evidence = any_of([ *orcids, all_of(any_of(names), any_of(taxa)) ].compact)
      return evidence if evidence

      raise InsufficientEvidence, "Matching requires an explicit PI with an ORCID or a PI name and a multiword taxonomic phrase."
    end

    def ranking_clauses
      [
        station_name_match,
        activity_title_match,
        WorksQuery::TeamAuthors.clause(@activity),
        *WorksQuery::ActivityTopic.clauses(@activity)
      ].compact
    end

    def station_name_match
      WorksQuery.text_phrase("station_name", @station.name)
    end

    def activity_title_match
      WorksQuery.text_phrase("activity_title", @activity.title) if @activity.title.present?
    end

    def publication_filters
      return unless @activity.start_date

      [ { range: { publication_date: { gte: @activity.start_date.iso8601, _name: "activity_start" } } } ]
    end

    def all_of(*clauses)
      { bool: { must: clauses } } if clauses.all?
    end

    def any_of(clauses)
      { bool: { should: clauses, minimum_should_match: 1 } } if clauses.any?
    end
  end
end
