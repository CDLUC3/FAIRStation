module Matching
  # RAMS shows one capped list to review and pages through deferrals and past decisions.
  class LeadQueue
    LIMIT = 30
    STATUSES = %w[pending confirmed dismissed deferred].freeze

    attr_reader :exclude_kinds

    def initialize(station, exclude_kinds)
      @station = station
      @exclude_kinds = exclude_kinds & Output::KINDS
    end

    def counts
      @counts ||= begin
        totals = decided.group(:review_status).count
        { pending: pending.limit(LIMIT).count, confirmed: totals.fetch("confirmed", 0),
          dismissed: totals.fetch("rejected", 0), deferred: deferred.count }
      end
    end

    def page(status, page, per_page)
      return pending.limit(LIMIT) if status == "pending"
      leads = status == "deferred" ? deferred.order(deferred_at: :desc, id: :desc) : decisions(status)
      leads.limit(per_page).offset((page - 1) * per_page)
    end

    private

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
