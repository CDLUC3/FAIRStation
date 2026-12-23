require "test_helper"
require_relative "../support/rams_leads"

class RamsDeferredFeedbackTest < ActionDispatch::IntegrationTest
  include RamsLeads

  test "setting aside, editing and returning a lead create no judgments" do
    match = candidate
    assert_no_difference("MatchReview.count") do
      review(match, "deferred")
      review(match, "deferred", note: "Check")
      review(match, "pending")
    end
    review(match, "confirmed")
    decision = match.match_reviews.sole
    assert_nil decision.deferred_at
    assert_equal 1, decision.queue_position
  end

  test "failed history writes preserve the deferral and handoff note" do
    match = candidate
    review(match, "deferred", note: "Check with Jo")
    operation = Matching::ReviewCandidate.new(queue: Matching::LeadQueue.new(@station, []), api_client: nil,
      source: @client.source)
    attributes = { rams_reserve_id: 27, status: "confirmed", decided_by: REVIEWER }.deep_stringify_keys
    assert_raises(ActiveRecord::RecordInvalid) { operation.call(candidate_id: match.id, attributes:) }
    assert_equal "Check with Jo", match.reload.deferral_note
    assert_equal "deferred", show_lead(match)["status"]
    assert_empty match.match_reviews
  end

  test "a decision from deferred captures the latest deferral time and current score without the handoff note" do
    match = candidate
    review(match, "deferred")
    travel 1.hour
    review(match, "deferred", note: "Ask Jo")
    match.update!(score: 0.25)
    review(match, "dismissed", decided_by: { rams_user_id: 3, name: "Jo" }, dismiss_reason: "duplicate")
    decision = match.match_reviews.sole
    assert_equal [ "dismissed", 3, "duplicate", nil, nil, Time.current ],
      decision.values_at(:event, :rams_user_id, :dismiss_reason, :note, :queue_position, :deferred_at)
    assert_in_delta 0.25, decision.score
  end
end
