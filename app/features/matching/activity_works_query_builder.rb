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
      raise InsufficientEvidence, "Matching requires an explicit PI." if pis.empty?

      orcids = pis.filter_map { |person| WorksQuery::AuthorOrcid.clause(person) }
      names = pis.map { |person| WorksQuery::AuthorName.clause(person) }
      taxa = WorksQuery::TaxonomicPhrases.clauses(@activity.taxonomic_keywords)

      any_of([ *orcids, name_with_context(names, taxa) ])
    end

    def name_with_context(names, taxa)
      context = any_of([ station_filter, *taxa ])
      { bool: { _name: "pi_name_with_context", must: [ any_of(names), context ] } }
    end

    def station_filter
      # Score and label the station only once, in ranking_clauses, including for ORCID-only matches.
      { bool: { filter: [ WorksQuery.text_phrase(nil, @station.name) ] } }
    end

    def ranking_clauses
      [
        station_name_match,
        activity_title_match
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

    def any_of(clauses)
      { bool: { should: clauses, minimum_should_match: 1 } }
    end
  end
end
