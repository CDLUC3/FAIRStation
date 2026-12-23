require "dry/operation/extensions/active_record"

module Matching
  class ReviewCandidate < Dry::Operation
    include Dry::Operation::Extensions::ActiveRecord

    STATUSES = { "confirmed" => "confirmed", "dismissed" => "rejected", "pending" => "pending", "deferred" => "deferred" }.freeze

    def initialize(queue:, api_client:, source:)
      @queue = queue
      @api_client = api_client
      @source = source
    end

    def call(candidate_id:, attributes:)
      read_decision(attributes)
      transaction(requires_new: true) do
        candidate = @queue.station.candidate_matches.lock.find(candidate_id)
        raise ActiveRecord::RecordNotFound if candidate.match_evidence.any?(&:publication_list?)
        transition(candidate)
        candidate
      end
    end

    private

    def read_decision(attributes)
      @status = STATUSES[attributes["status"]] || step(Failure("Invalid status"))
      @reserve_id = attributes["rams_reserve_id"]
      @reviewer = attributes["decided_by"]
      step Failure("Invalid reviewer") unless valid_reviewer?
      @project_id = attributes["rams_project_id"]
      @reason = attributes["dismiss_reason"]
      @note = attributes["note"]
      validate_fields
    end

    def actor
      { api_client: @api_client, rams_reserve_id: @reserve_id,
        rams_user_id: @reviewer["rams_user_id"], reviewer_name: @reviewer["name"] }
    end

    def valid_reviewer?
      return false unless @reviewer.is_a?(Hash) && valid_id?(@reviewer["rams_user_id"])

      name = @reviewer["name"]
      name.is_a?(String) && name.present? && name.length <= 255
    end

    def valid_id?(value)
      value.is_a?(Integer) && value.between?(1, 2**63 - 1)
    end

    def validate_fields
      step Failure("Invalid project") unless @project_id.nil? || (@status == "confirmed" && valid_id?(@project_id))
      step Failure("Invalid dismissal reason") unless @reason.nil? || CandidateMatch::DISMISS_REASONS.include?(@reason)
      step Failure("Invalid note") unless @note.nil? || (@note.is_a?(String) && @note.bytesize <= 65_535)
      step Failure("Unexpected dismissal reason") unless @reason.nil? || @status == "rejected"
      step Failure("Unexpected note") unless @note.nil? || %w[rejected deferred].include?(@status)
    end

    def transition(candidate)
      return update_dismissal(candidate) if candidate.review_status == "rejected" && candidate.decided_by_rams_user_id?
      step Failure(candidate) unless candidate.review_status == "pending"
      return return_to_queue(candidate) if @status == "pending"

      step Failure("Lead is not eligible") unless eligible?(candidate)
      return defer(candidate) if @status == "deferred"

      decide(candidate)
    end

    def decide(candidate)
      deferred_at = candidate.deferred_at
      position = @queue.position(candidate) unless deferred_at
      review(candidate)
      candidate.match_reviews.create!(actor.merge(snapshot(candidate, position, deferred_at)))
    end

    def eligible?(candidate)
      return candidate.output.title.present? if candidate.deferred_at?

      ReviewQueue.for(candidate.station).titled.exists?(candidate.id)
    end

    def defer(candidate)
      candidate.update!(deferred_at: Time.current, deferred_by_rams_user_id: @reviewer["rams_user_id"],
        deferred_by_name: @reviewer["name"], deferral_note: @note)
    end

    def return_to_queue(candidate)
      step Failure(candidate) unless candidate.deferred_at?
      candidate.clear_deferral
      candidate.save!
    end

    def review(candidate)
      evidence = candidate.match_evidence.map do |row|
        row.slice(:pathway, :research_activity_id, :source_system, :source_instance, :external_id, :retrieved_at, :signals)
      end
      step Failure("Missing evidence") if evidence.empty?
      candidate.assign_attributes(decided_by_rams_user_id: @reviewer["rams_user_id"], decided_by_name: @reviewer["name"],
        rams_project_id: @project_id, dismiss_reason: @reason)
      candidate.record_review!(status: @status, score: candidate.score, evidence:, note: @note)
    end

    def snapshot(candidate, position, deferred_at)
      projects = LeadProjects.for([ candidate ], station: @queue.station, source: @source)
      { event: @status == "confirmed" ? "confirmed" : "dismissed", created_at: candidate.reviewed_at,
        rams_project_id: @project_id, dismiss_reason: @reason, note: @note,
        score: candidate.reviewed_score, scoring_version: candidate.scoring_version, evidence: candidate.reviewed_evidence,
        suggested_projects: LeadProjects.suggestions(projects), queue_position: position, deferred_at:, excluded_kinds: @queue.exclude_kinds }
    end

    # RAMS asks for a reason after dismissal. Editing it keeps the original
    # reviewer, decision time and evidence, even if the lead has been rescored.
    def update_dismissal(candidate)
      case @status
      when "rejected" then candidate.update!(dismiss_reason: @reason, review_note: @note)
      when "pending" then candidate.restore_dismissal!
      else step Failure(candidate)
      end
      candidate.match_reviews.create!(**actor, event: @status == "pending" ? "restored" : "dismissal_updated",
        dismiss_reason: @reason, note: @note, original_review: candidate.match_reviews.where(event: "dismissed").last!)
    end
  end
end
