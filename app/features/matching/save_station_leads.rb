module Matching
  class SaveStationLeads
    Result = Data.define(:created, :refreshed, :skipped, :examined, :total)

    def initialize(station:, client:, context:, exclusions: [], search_name: station.name, outputs: OpenAlex::Outputs)
      @outputs = outputs
      @station = station
      @search_name = search_name.squish
      @preview = StationPreview.new(client:, name: @search_name, context:, exclusions:)
    end

    def call
      preview = @preview.call
      retrieved_at = Time.current
      save_leads!(preview, retrieved_at)
    end

    private

    def save_leads!(preview, retrieved_at)
      attempts = (attempts || 0) + 1
      @station.with_lock { save_strong_leads!(preview, retrieved_at) }
    rescue ActiveRecord::Deadlocked, ActiveRecord::RecordNotUnique
      retry if attempts < 3
      raise
    end

    def save_strong_leads!(preview, retrieved_at)
      seen = Set.new
      counts = preview.candidates.select(&:strong_lead?).filter_map do |candidate|
        save_candidate!(candidate, retrieved_at, seen)
      end.tally
      created, refreshed = counts.fetch(:created, 0), counts.fetch(:refreshed, 0)
      Result.new(created:, refreshed:, skipped: preview.examined - created - refreshed, examined: preview.examined, total: preview.total)
    end

    def save_candidate!(candidate, retrieved_at, seen)
      output = @outputs.new(candidate).find_or_create!(retrieved_at:)
      return unless output && seen.add?(output.id)

      match = @station.candidate_matches.lock.find_or_initialize_by(output:)
      return if match.persisted? && !refreshable?(match)

      outcome = match.new_record? ? :created : :refreshed
      match.update!(score: candidate.score, evidence: combined_evidence(match, candidate, retrieved_at))
      outcome
    end

    def combined_evidence(match, candidate, retrieved_at)
      sources = match.evidence.to_h.fetch("sources") { match.persisted? ? { match.evidence.fetch("source_system") => match.evidence } : {} }
      latest = evidence_for(candidate, retrieved_at).deep_stringify_keys
      sources[@outputs::SOURCE_SYSTEM] = latest
      latest.merge("sources" => sources)
    end

    def refreshable?(match)
      match.review_status == "pending" && match.evidence.is_a?(Hash) &&
        [ OpenAlex::Outputs::SOURCE_SYSTEM, DataCite::Outputs::SOURCE_SYSTEM ].include?(match.evidence["source_system"])
    end

    def evidence_for(candidate, retrieved_at)
      { source_system: @outputs::SOURCE_SYSTEM, source_instance: @outputs::SOURCE_INSTANCE,
        source_id: candidate.id, retrieved_at: retrieved_at.iso8601, search_name: @search_name,
        publication_year: candidate.year, signals: candidate.evidence.map(&:to_h) }
    end
  end
end
