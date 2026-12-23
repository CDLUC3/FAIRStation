require "dry/operation/extensions/active_record"

module Matching
  class SaveMatch < Dry::Operation
    include Dry::Operation::Extensions::ActiveRecord

    def call(hit)
      step Failure(:missing_activity) if hit.pathway == "activity" && !hit.research_activity&.persisted?

      result = transaction(requires_new: true) do
        station = Station.lock.find(hit.station.id)
        output = resolve_output(hit)
        output.is_a?(MatchConflict) ? output : save_match(station, output, hit)
      end
      # Commit the competing claim before reporting a failed discovery.
      step Failure(result.reason.to_sym) if result.is_a?(MatchConflict)
      result
    end

    private

    def save_match(station, output, hit)
      candidate = station.candidate_matches.lock.find_or_initialize_by(output:)
      # A cached read can predate the candidate lock and hide a newer refresh.
      step MatchEvidence.uncached { save_candidate(candidate, hit) }
      resolve_conflict(station, hit)
      candidate
    end

    def resolve_output(hit)
      doi = Output.normalize_value_for(:doi, hit.work[:doi])
      output = Output.joins(:source_identifiers).lock.find_by(source_identifiers: hit.source)
      return reconcile_doi(output, doi, hit) if output

      owner = Output.lock.find_by(doi:) if doi
      return conflict(hit, owner, "title_conflict") if conflicting_title?(owner, hit.work[:title])

      identify_output(owner, hit, doi)
    end

    def reconcile_doi(output, doi, hit)
      return output if doi.nil? || output.doi == doi
      return conflict(hit, output, "identity_conflict") if output.doi || Output.lock.exists?(doi:)

      output.doi = doi
      step persist(output)
    end

    # A proceedings DOI can cover multiple papers.
    def conflicting_title?(owner, title)
      owner && owner.title.present? && title.present? && !owner.same_title?(title)
    end

    def identify_output(owner, hit, doi)
      fields = hit.work.slice(:kind, :title, :url, :published_on, :published_year)
      output = owner || step(persist(Output.new(**fields, doi:, retrieved_at: hit.retrieved_at)))
      step persist(output.source_identifiers.build(hit.source))
      output
    end

    def conflict(hit, output, reason)
      claim = hit.station.match_conflicts.lock.find_or_initialize_by(hit.evidence_key)
      claim.record_claim(reason:, output:, work: hit.work, signals: hit.signals, retrieved_at: hit.retrieved_at)
      step persist(claim)
    end

    def resolve_conflict(station, hit)
      return if hit.work[:doi].blank?

      conflicts = station.match_conflicts.unresolved.where(hit.evidence_key).where(retrieved_at: ..hit.retrieved_at)
      conflicts = conflicts.where(reason: "identity_conflict") if hit.work[:title].blank?
      conflicts.lock.take&.update!(resolved_at: hit.retrieved_at)
    end

    def save_candidate(candidate, hit)
      return create_candidate(candidate, hit) if candidate.new_record?

      evidence = candidate.match_evidence.find_or_initialize_by(hit.evidence_key)
      step refresh(evidence, hit)
      assign_score(candidate, candidate.match_evidence.reload)
      candidate.has_changes_to_save? ? persist(candidate) : Success(candidate)
    end

    def create_candidate(candidate, hit)
      evidence = MatchEvidence.new(**hit.evidence_key, signals: hit.signals, retrieved_at: hit.retrieved_at)
      assign_score(candidate, [ evidence ])
      step persist(candidate)
      evidence.candidate_match = candidate
      persist(evidence)
    end

    def assign_score(candidate, evidence)
      candidate.score = ScoreMatch.calculate(evidence)
      candidate.scoring_version = ScoreMatch::VERSION if evidence.none?(&:publication_list?)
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
