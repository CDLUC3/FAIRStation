require "test_helper"
require_relative "../support/rams_leads"

class RamsDecisionsTest < ActionDispatch::IntegrationTest
  include RamsLeads

  test "confirm accepts a RAMS project outside the imported set and returns updated filtered counts" do
    match = candidate
    candidate(kind: "software")
    result = review(match, "confirmed", rams_project_id: 901, exclude_kinds: [ "software" ])
    assert_response :success
    assert_equal 901, result.dig("data", "decision", "rams_project_id")
    assert_equal REVIEWER.stringify_keys, result.dig("data", "decision", "decided_by")
    assert_equal 0, result.dig("meta", "counts", "pending")
    assert_equal 1, result.dig("meta", "counts", "confirmed")
    assert_equal result["data"], show_lead(match)
  end

  test "a confirmation is final and a conflict identifies the original reviewer" do
    match = candidate
    confirmed = review(match, "confirmed")["data"]
    %w[pending dismissed confirmed deferred].each do |status|
      result = review(match, status, decided_by: { name: "Jo", rams_user_id: 3 })
      assert_response :conflict
      assert_equal "already_decided", result["error"]
      assert_equal confirmed, result["lead"]
    end
  end

  test "dismiss then add a reason without changing who decided or when" do
    travel_to Time.utc(2026, 12, 21, 15) do
      match = candidate
      review(match, "dismissed")
      expected = example("dismissed")
      expected["data"]["match_id"] = match.id
      travel 1.hour
      result = review(match, "dismissed", dismiss_reason: "other", note: "Different site", decided_by: { name: "Jo", rams_user_id: 3 })
      assert_equal expected, result
      assert_equal result["data"], list(status: "dismissed")["data"].sole
    end
  end

  test "dismissal edits and stale confirmations preserve the original evidence snapshot" do
    match = candidate
    review(match, "dismissed", score: 1, evidence: [ "forged" ])
    match.update!(score: 0.8)
    match.match_evidence.first.update!(signals: { matched_queries: [ "new" ] })
    review(match, "dismissed", dismiss_reason: "duplicate")
    review(match, "confirmed")
    assert_response :conflict
    assert_in_delta 0.4, match.reload.reviewed_score
    assert_equal [ "station_name" ], match.reviewed_evidence.sole.dig("signals", "matched_queries")
  end

  test "restore clears the dismissal and returns the same eligible card" do
    match = candidate
    review(match, "dismissed", dismiss_reason: "duplicate", note: "Other copy")
    result = review(match, "pending")
    assert_nil result.dig("data", "decision")
    assert_equal 1, result.dig("meta", "counts", "pending")
    assert_equal match.id, list["data"].sole["match_id"]
    assert_empty match.reload.attributes.slice("review_note", "reviewed_score", "reviewed_at", "reviewed_evidence",
      "decided_by_rams_user_id", "decided_by_name", "dismiss_reason").compact
  end

  test "after restore the current eligibility rules still govern reads and writes" do
    match = candidate
    review(match, "dismissed")
    match.update!(score: 0.30)
    review(match, "pending")
    assert_response :success
    assert_equal "pending", match.reload.review_status
    assert_empty list["data"]
    review(match, "confirmed")
    assert_response :unprocessable_content
  end

  test "rejects invalid decisions before changing the lead" do
    match = candidate
    [ { status: "approve" }, { decided_by: nil }, { decided_by: { name: " ", rams_user_id: 2 } },
      { decided_by: { name: "Jo", rams_user_id: -1 } }, { note: [] }, { rams_project_id: 2 },
      { dismiss_reason: "unknown" }, { status: "confirmed", note: "unexpected" },
      { status: "confirmed", rams_project_id: 0 } ].each do |params|
      review(match, "dismissed", **params)
      assert_response :unprocessable_content
    end
    assert_equal "pending", match.reload.review_status
  end
end
