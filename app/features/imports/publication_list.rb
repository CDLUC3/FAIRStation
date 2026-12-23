module Imports
  # A station asserts that these works belong to it, regardless of where it keeps the list.
  PublicationList = Data.define(:station, :source_system, :source_instance, :label) do
    def record!(output:, external_id:, retrieved_at:)
      CandidateMatch.transaction do
        match = confirm(output)
        evidence = match.match_evidence.find_or_initialize_by(pathway: "publication_list", source_system:, source_instance:, external_id:)
        evidence.update!(signals:, retrieved_at:)
      end
    end

    private

    def confirm(output)
      match = station.candidate_matches.lock.find_or_initialize_by(output:)
      match.assign_attributes(score: 1.0, scoring_version: nil)
      if match.review_status == "pending" && match.reviewed_at.nil?
        match.clear_deferral
        match.assign_attributes(review_status: "confirmed", reviewed_score: 1.0, reviewed_evidence: signals)
      end
      match.save!
      match
    end

    def signals
      [ { "signal" => "publication_list", "label" => label, "strength" => 1.0 } ]
    end
  end
end
