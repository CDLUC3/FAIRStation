require "dry/operation/extensions/active_record"

module Matching
  class SaveMatch < Dry::Operation
    include Dry::Operation::Extensions::ActiveRecord

    def call(hit)
      step Failure(:missing_activity) if hit.pathway == "activity" && !hit.research_activity&.persisted?

      transaction(requires_new: true) do
        station = Station.lock.find(hit.station.id)
        output = step resolve_output(hit)
        candidate = station.candidate_matches.lock.find_or_initialize_by(output:)
        # A cached read can predate the candidate lock and hide a newer refresh.
        step MatchEvidence.uncached { save_candidate(candidate, hit) }
        candidate
      end
    end

    private

    def resolve_output(hit)
      doi = Output.normalize_value_for(:doi, hit.work[:doi])
      output = Output.joins(:source_identifiers).lock.find_by(source_identifiers: hit.source)
      return reconcile_doi(output, doi) if output

      output = step output_for_new_source(hit, doi)
      step persist(output.source_identifiers.build(hit.source))
      Success(output)
    end

    def reconcile_doi(output, doi)
      return Success(output) if doi.nil? || output.doi == doi
      return Failure(:identity_conflict) if output.doi || Output.lock.exists?(doi:)

      output.doi = doi
      persist(output)
    end

    def output_for_new_source(hit, doi)
      owner = Output.lock.find_by(doi:) if doi
      if owner
        # A proceedings DOI can cover multiple papers.
        title = hit.work[:title]
        return Failure(:identity_conflict) if owner.title.present? && title.present? && !owner.same_title?(title)
        return Success(owner)
      end

      fields = hit.work.slice(:kind, :title, :url, :published_on, :published_year)
      persist(Output.new(**fields, doi:, retrieved_at: hit.retrieved_at))
    end

    def save_candidate(candidate, hit)
      return create_candidate(candidate, hit) if candidate.new_record?

      evidence = candidate.match_evidence.find_or_initialize_by(hit.evidence_key)
      step refresh(evidence, hit)
      candidate.score = ScoreMatch.calculate(candidate.match_evidence)
      candidate.will_save_change_to_score? ? persist(candidate) : Success(candidate)
    end

    def create_candidate(candidate, hit)
      evidence = MatchEvidence.new(**hit.evidence_key, signals: hit.signals, retrieved_at: hit.retrieved_at)
      candidate.score = ScoreMatch.calculate([ evidence ])
      step persist(candidate)
      evidence.candidate_match = candidate
      persist(evidence)
    end

    def refresh(evidence, hit)
      return Success(evidence) if evidence.retrieved_at && hit.retrieved_at && evidence.retrieved_at > hit.retrieved_at

      evidence.assign_attributes(signals: hit.signals, retrieved_at: hit.retrieved_at)
      persist(evidence)
    end

    def persist(record)
      record.save ? Success(record) : Failure([ :invalid_record, record.errors.to_hash ])
    end
  end
end
