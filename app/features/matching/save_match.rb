require "dry/operation/extensions/active_record"

module Matching
  class SaveMatch < Dry::Operation
    include Dry::Operation::Extensions::ActiveRecord

    def call(hit)
      transaction(requires_new: true) do
        station = Station.lock.find(hit.station.id)
        output = step resolve_output(hit)
        candidate = step resolve_candidate(station, output)
        step record_evidence(candidate, hit)
        candidate
      end
    end

    private

    def resolve_output(hit)
      identity = SourceIdentifier.lock.find_by(**hit.source, record_type: "Output")
      doi = Output.normalize_value_for(:doi, hit.work[:doi])
      owner = Output.lock.find_by(doi:) if doi
      known = Output.lock.find(identity.record_id) if identity
      return Failure(:identity_conflict) if conflict?(known, owner, doi, hit.work[:title])

      output = step save_output(known || owner, hit, doi)
      step persist(output.source_identifiers.build(hit.source)) unless identity
      Success(output)
    end

    def conflict?(known, owner, doi, title)
      return true if known && owner && known != owner
      return true if known&.doi && doi && known.doi != doi
      return false if known || owner&.title.blank? || title.blank?

      # A proceedings DOI can cover multiple papers. Check titles before linking a new source.
      owner.title.squish.downcase.unicode_normalize != title.squish.downcase.unicode_normalize
    end

    def save_output(output, hit, doi)
      return Success(output) if output && (output.doi || doi.nil?)

      fields = hit.work.slice(:kind, :title, :url, :published_on, :published_year)
      output ||= Output.new(**fields, retrieved_at: hit.retrieved_at)
      output.doi ||= doi
      persist(output)
    end

    def resolve_candidate(station, output)
      candidate = station.candidate_matches.lock.find_or_initialize_by(output:)
      return Success(candidate) if candidate.persisted?

      candidate.score = 0
      persist(candidate)
    end

    def record_evidence(candidate, hit)
      return Failure(:missing_activity) if hit.pathway == "activity" && !hit.research_activity&.persisted?

      evidence = candidate.match_evidence.find_or_initialize_by(hit.evidence_key)
      return Success(evidence) if evidence.retrieved_at && hit.retrieved_at && evidence.retrieved_at > hit.retrieved_at

      evidence.assign_attributes(signals: hit.signals, retrieved_at: hit.retrieved_at)
      persist(evidence)
    end

    def persist(record)
      record.save ? Success(record) : Failure([ :invalid_record, record.errors.to_hash ])
    end
  end
end
