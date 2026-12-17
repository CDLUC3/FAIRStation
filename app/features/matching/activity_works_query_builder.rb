module Matching
  class ActivityWorksQueryBuilder
    class InsufficientEvidence < StandardError; end

    attr_reader :activity

    def initialize(station:, activity_id:)
      @station = station
      @activity = station.research_activities.find(activity_id)
    end

    def build
      {
        size: 100,
        _source: %w[doi title publication_date work_type authors.full authors.orcid institutions.name institutions.ror],
        query: { bool: criteria },
        highlight: { fields: { title: {}, abstract_text: {} } }
      }
    end

    private

    def criteria
      roles = @activity.activity_people.eager_load(:person).order(:person_id, :id)
      { must: [ qualifying_evidence(roles) ], should: ranking_clauses(roles.map(&:person)), filter: publication_filters }.compact
    end

    def qualifying_evidence(roles)
      memberships = roles.select(&:is_principal_investigator?).group_by(&:person)
      pis = memberships.keys
      raise InsufficientEvidence, "Matching requires an explicit PI." if pis.empty?

      orcids = pis.filter_map { |person| WorksQuery::AuthorOrcid.clause(person) }
      names = pis.map { |person| WorksQuery::AuthorName.clause(person) }
      institutions = memberships.filter_map { |person, roles| WorksQuery::PiInstitution.clause(person, roles) }

      any_of([ *orcids, name_with_context(names, institutions) ])
    end

    def name_with_context(names, institutions)
      taxa = WorksQuery::KeywordPhrases.taxa(@activity.taxonomic_keywords)
      keywords = WorksQuery::KeywordPhrases.project(@activity.keywords)
      context = any_of([ station_filter, *taxa, *keywords, *institutions ])
      { bool: { _name: "pi_name_with_context", must: [ any_of(names), context ] } }
    end

    def station_filter
      # Score and label the station only once, in ranking_clauses, including for ORCID-only matches.
      { bool: { filter: [ WorksQuery.text_phrase(nil, @station.name) ] } }
    end

    def ranking_clauses(team)
      [
        station_name_match,
        activity_title_match,
        WorksQuery::TeamAuthors.clause(team),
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

    def any_of(clauses)
      { bool: { should: clauses, minimum_should_match: 1 } }
    end
  end
end
