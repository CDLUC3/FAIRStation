module Matching
  class ReviewQueue
    # A station mention qualifies alone. A PI may work at several sites,
    # so an ORCID match needs additional evidence.
    MINIMUM_SCORE = 0.40

    # A station mention plus PI ORCID reaches this threshold. With the
    # current weights, even all non-station groups together reach only 0.60.
    HIGH_CONFIDENCE = 0.70

    def self.for(station)
      station.candidate_matches.outside_publication_list.where(review_status: "pending", deferred_at: nil, score: MINIMUM_SCORE..)
        .order(score: :desc, id: :asc).preload(:output)
    end

    def self.confidence(candidate)
      candidate.score.round(2) >= HIGH_CONFIDENCE ? "high" : "review"
    end
  end
end
