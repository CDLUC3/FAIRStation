require "test_helper"
require_relative "../support/rams_leads"

class RamsFeedbackTest < ActionDispatch::IntegrationTest
  include RamsLeads

  OTHER = { rams_user_id: 77, name: "Second reviewer" }.freeze

  test "confirmation records scoring context and suggested projects separately from the chosen project" do
    match = oak_candidate
    match.update!(scoring_version: "earlier")
    candidate(score: 0.8)
    candidate(kind: "software", score: 0.9)
    result = review(match, "confirmed", rams_project_id: 901, exclude_kinds: %w[software unknown],
      score: 1, scoring_version: "fake", queue_position: 17, suggested_projects: [], evidence: [ "fake" ])
    assert_response :success
    event = match.match_reviews.sole
    assert_context(event, match.reload, result.fetch("data"))
    assert_equal [ 2, [ "software" ] ], [ event.queue_position, event.excluded_kinds ]
  end

  test "editing and restoring preserve the original dismissal and identify each actor" do
    match = candidate
    review(match, "dismissed", dismiss_reason: "duplicate", note: "First note")
    original = match.match_reviews.sole
    match.update!(score: 0.9)
    match.match_evidence.sole.update!(signals: { matched_queries: [ "changed" ] })
    review(match, "dismissed", dismiss_reason: "other", note: "Revised", decided_by: OTHER)
    review(match, "pending", decided_by: OTHER)
    assert_restored_history(match, original)
    assert_empty match.match_reviews.standing_decisions
    assert_nil match.reload.reviewed_evidence
  end

  test "a second dismissal after restoration starts a new decision with its own snapshot" do
    match = candidate
    review(match, "dismissed")
    review(match, "pending")
    match.update!(score: 0.8)
    review(match, "dismissed")
    review(match, "dismissed", dismiss_reason: "not_this_reserve")
    decisions = match.match_reviews.decisions.order(:id)
    assert_equal [ 0.4, 0.8 ], decisions.map { |row| row.score.round(2) }
    assert_equal decisions.last, match.match_reviews.last.original_review
    assert_equal decisions.last, match.match_reviews.standing_decisions.sole
  end

  test "a restored lead can later be confirmed without deleting the withdrawn feedback" do
    match = candidate
    %w[dismissed pending confirmed].each { |status| review(match, status) }
    assert_equal %w[dismissed restored confirmed], match.match_reviews.order(:id).pluck(:event)
    assert_equal "confirmed", match.reload.review_status
  end

  test "an edit changes the effective reason without creating another judgment" do
    match = candidate
    review(match, "dismissed")
    review(match, "dismissed", dismiss_reason: "duplicate")
    counts = MatchReview.standing_decisions.joins(:candidate_match).group(:event, "candidate_matches.dismiss_reason").count
    assert_equal({ [ "dismissed", "duplicate" ] => 1 }, counts)
  end

  test "the recorded position is unknown outside the filtered queue" do
    match = candidate
    review(match, "confirmed", exclude_kinds: [ "article" ])
    assert_response :success
    assert_nil match.match_reviews.sole.queue_position
    assert_nil match.match_reviews.sole.scoring_version
  end

  test "invalid, out of scope and conflicting requests do not produce feedback" do
    match = candidate
    review(match, "confirmed")
    assert_no_difference("MatchReview.count") do
      review(match, "dismissed")
      assert_response :conflict
      review(match, "confirmed", decided_by: nil)
      assert_response :unprocessable_content
      review(match, "dismissed", rams_reserve_id: 40)
      assert_response :not_found
    end
  end

  test "failure to append feedback rolls back the active decision" do
    match = candidate
    operation = Matching::ReviewCandidate.new(queue: Matching::LeadQueue.new(@station, []), api_client: nil,
      source: @client.source)
    attributes = { rams_reserve_id: 27, status: "confirmed", decided_by: REVIEWER }.deep_stringify_keys
    assert_raises(ActiveRecord::RecordInvalid) { operation.call(candidate_id: match.id, attributes:) }
    assert_equal "pending", match.reload.review_status
    assert_empty match.match_reviews
  end

  private

  def assert_context(event, match, card)
    assert_equal [ "confirmed", 27, 901, 12, "Pat Manager", @client.id ],
      event.values_at(:event, :rams_reserve_id, :rams_project_id, :rams_user_id, :reviewer_name, :api_client_id)
    assert_equal "earlier", event.scoring_version
    assert_in_delta 0.7, event.score
    assert_equal match.reviewed_at, event.created_at
    assert_equal match.reviewed_evidence, event.evidence
    assert_equal card["projects"], event.suggested_projects
    assert_equal [ 4201 ], event.suggested_projects.pluck("rams_project_id")
  end

  def assert_restored_history(match, original)
    dismissed, edit, restore = match.match_reviews.order(:id).to_a
    assert_equal [ "dismissed", "duplicate", "First note", 12 ], dismissed.values_at(:event, :dismiss_reason, :note, :rams_user_id)
    assert_equal [ "dismissal_updated", "other", "Revised", 77 ], edit.values_at(:event, :dismiss_reason, :note, :rams_user_id)
    assert_equal [ "restored", 77 ], restore.values_at(:event, :rams_user_id)
    assert_equal [ original, original ], [ edit.original_review, restore.original_review ]
    assert_equal [ "station_name" ], dismissed.evidence.sole.dig("signals", "matched_queries")
    assert_in_delta 0.4, dismissed.score
  end
end
