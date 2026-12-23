module Matching
  class ReviewQueue
    # A station mention qualifies alone. A PI may work at several sites,
    # so an ORCID match needs additional evidence.
    MINIMUM_SCORE = 0.40

    # A station mention plus PI ORCID reaches this threshold. With the
    # current weights, even all non-station groups together reach only 0.60.
    HIGH_CONFIDENCE = 0.70

    def self.for(station)
      listed = MatchEvidence.where(pathway: "publication_list").select(:candidate_match_id)
      station.candidate_matches.where(review_status: "pending", score: MINIMUM_SCORE..)
        .where.not(id: listed)
        .order(score: :desc, id: :asc).preload(:output)
    end

    def self.confidence(candidate)
      candidate.score.round(2) >= HIGH_CONFIDENCE ? "high" : "review"
    end
  end
end
