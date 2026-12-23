module Matching
  class ScoreMatch
    # Bump when scoring rules change. Save this alongside the score at discovery.
    VERSION = "v1".freeze

    # Provisional review priorities. Take the strongest match in each group
    # across all activities and providers so repeated hits add no points.
    POINTS = {
      # The station name ties the work to a place more directly than an author
      # match. A search hit alone cannot tell us how the station was used.
      station: { "station_name" => 40 },

      # ORCID identifies a PI more reliably than a name, which may be shared.
      # Either identifies a researcher who may also work at other sites.
      investigator: {
        /\Api_orcid_\d+\z/ => 30,
        /\Api_name_(?:\d+|with_context|with_institution_\d+)\z/ => 10
      },

      # Two team names are more distinctive than one, but the same people
      # may collaborate on other projects.
      team: { "two_team_authors" => 15 },

      # One phrase may match several clauses. Similar research can take
      # place at many stations, so give the overlap one modest boost.
      topic: { /\A(?:activity_title|activity_topic|topic_title_phrase|taxon_\d+|project_keyword_\d+)\z/ => 10 },

      # The institution appears on the work and could belong to a coauthor.
      # This small bonus still applies when an ORCID wins the identity group.
      institution: { /\Api_name_with_institution_\d+\z/ => 5 }
    }.freeze

    def self.calculate(evidence)
      return 1.0 if evidence.any?(&:publication_list?)

      queries = evidence.map(&:signals).grep(Hash).flat_map { |signals| Array(signals["matched_queries"]) }
      POINTS.each_value.sum do |group|
        group.filter_map { |pattern, points| points if queries.any?(pattern) }.max.to_i
      end / 100.0
    end
  end
end
