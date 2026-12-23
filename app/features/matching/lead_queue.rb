module Matching
  class LeadQueue
    STATUSES = %w[pending confirmed dismissed deferred].freeze

    attr_reader :station, :exclude_kinds

    def initialize(station, exclude_kinds)
      @station = station
      @exclude_kinds = exclude_kinds & Output::KINDS
    end

    # Rank the filtered queue before selecting this lead, so its position
    # spans pages and remains nil when the reserve excludes its kind.
    def position(candidate)
      ranked = pending.unscope(:order).select(:id, "ROW_NUMBER() OVER (ORDER BY #{ReviewQueue::RANK_ORDER}) AS queue_position")
      CandidateMatch.from(ranked, :candidate_matches).where(id: candidate.id).pick(:queue_position)
    end

    def counts
      @counts ||= begin
        totals = decided.group(:review_status).count
        { pending: pending.count, confirmed: totals.fetch("confirmed", 0),
          dismissed: totals.fetch("rejected", 0), deferred: deferred.count }
      end
    end

    def page(status, page, per_page)
      leads_for(status).limit(per_page).offset((page - 1) * per_page)
    end

    private

    def leads_for(status)
      case status
      when "pending" then pending
      when "deferred" then deferred.order(deferred_at: :desc, id: :desc)
      else decisions(status)
      end
    end

    def pending
      ReviewQueue.for(@station).titled.where.not(outputs: { kind: exclude_kinds })
    end

    def deferred
      @station.candidate_matches.outside_publication_list.titled.where.not(deferred_at: nil)
        .where.not(outputs: { kind: exclude_kinds })
    end

    def decisions(status)
      decided.where(review_status: status == "dismissed" ? "rejected" : "confirmed")
        .order(reviewed_at: :desc, id: :desc)
    end

    def decided
      @station.candidate_matches.outside_publication_list.titled.where.not(decided_by_rams_user_id: nil)
    end
  end
end
