module Matching
  class ScoreMatch < Dry::Operation
    # Only the strongest signal in each group counts across all sources and activities.
    POINTS = [
      { "station_name" => 40 },
      { /\Api_orcid_\d+\z/ => 30, /\Api_name_(?:\d+|with_context|with_institution_\d+)\z/ => 10 },
      { "two_team_authors" => 15 },
      { /\A(?:activity_title|activity_topic|topic_title_phrase|taxon_\d+|project_keyword_\d+)\z/ => 10 },
      { /\Api_name_with_institution_\d+\z/ => 5 }
    ].freeze

    def call(candidate)
      candidate.with_lock do
        candidate.score = self.class.calculate(candidate.match_evidence)
        step Failure([ :invalid_record, candidate.errors.to_hash ]) unless candidate.save
      end
      candidate
    end

    def self.calculate(evidence)
      rows = evidence.pluck(:source_system, :signals)
      return 1.0 if rows.any? { |source, signals| library_seed?(source, signals) }

      queries = rows.flat_map { |_, signals| signals.is_a?(Hash) ? Array(signals["matched_queries"]) : [] }
      POINTS.sum do |group|
        group.filter_map { |pattern, points| points if queries.any?(pattern) }.max.to_i
      end / 100.0
    end

    def self.library_seed?(source, signals)
      source == "zotero" && signals.is_a?(Array) &&
        signals.any? { |entry| entry.is_a?(Hash) && entry["signal"] == "zotero_seed" }
    end
    private_class_method :library_seed?
  end
end
