require "test_helper"
require_relative "../support/rams_leads"

class RamsDeferralsTest < ActionDispatch::IntegrationTest
  include RamsLeads

  test "deferring sets a lead aside without deciding it" do
    travel_to Time.utc(2026, 12, 21, 15) do
      match = candidate
      result = review(match, "deferred", note: "Check the field site")
      expected = example("deferred")
      expected["data"]["match_id"] = match.id
      assert_equal expected, result
      assert_equal result["data"], show_lead(match)
      assert_empty list["data"]
      assert_nil match.reload.reviewed_at
    end
  end

  test "editing replaces the note and moves the editor's lead to the front" do
    first, second = candidate, candidate
    review(first, "deferred", note: "Check")
    review(second, "deferred")
    travel 1.hour
    review(first, "deferred", decided_by: { name: "Jo", rams_user_id: 3 })
    page = list(status: "deferred", per_page: 1)
    assert_equal 2, page.dig("meta", "total_pages")
    assert_equal first.id, page["data"].sole["match_id"]
    assert_equal({ "note" => nil, "deferred_at" => Time.current.iso8601(3),
      "deferred_by" => { "name" => "Jo", "rams_user_id" => 3 } }, page["data"].sole["deferral"])
    assert_equal second.id, list(status: "deferred", page: 2, per_page: 1)["data"].sole["match_id"]
  end

  test "deferred leads are filtered by kind and reserve and do not consume pending slots" do
    match = candidate(score: 1, kind: "software")
    review(match, "deferred")
    30.times { candidate }
    assert_equal 30, list["data"].size
    page = list(status: "deferred", exclude_kinds: %w[software])
    assert_empty page["data"]
    assert_equal 0, page.dig("meta", "counts", "deferred")
    review(candidate(station: station(40)), "deferred")
    assert_response :not_found
    assert_equal [ match.id ], list(status: "deferred")["data"].pluck("match_id")
  end

  test "deferred leads remain decidable below the current threshold" do
    %w[confirmed dismissed].each do |status|
      match = candidate
      review(match, "deferred", note: "Maybe")
      match.update!(score: 0.2)
      result = review(match, status)
      assert_equal status, result.dig("data", "decision", "status")
      assert_nil result.dig("data", "deferral")
      assert_nil result.dig("data", "decision", "note")
      assert_equal 0, result.dig("meta", "counts", "deferred")
    end
  end

  test "returning a deferred lead to review clears the note and reapplies eligibility" do
    match = candidate
    review(match, "deferred", note: "Unsure")
    match.update!(score: 0.2)
    assert_equal match.id, list(status: "deferred")["data"].sole["match_id"]
    result = review(match, "pending")
    assert_equal "pending", result.dig("data", "status")
    assert_nil result.dig("data", "deferral")
    assert_nil match.reload.deferral_note
    assert_empty list["data"]
  end

  test "an ineligible lead cannot enter the deferred list" do
    review(candidate(score: 0.2), "deferred")
    assert_response :unprocessable_content
    assert_empty list(status: "deferred")["data"]
  end

  test "deferrals are paginated beyond the pending cap" do
    31.times { review(candidate, "deferred") }
    page = list(status: "deferred", page: 2)
    assert_equal 31, page.dig("meta", "counts", "deferred")
    assert_equal 1, page["data"].size
    assert_equal 2, page.dig("meta", "total_pages")
  end

  test "invalid deferrals and stale requests cannot change a decision" do
    match = candidate
    [ { rams_project_id: 3 }, { dismiss_reason: "other" }, { note: [] } ].each do |params|
      review(match, "deferred", **params)
      assert_response :unprocessable_content
    end
    review(match, "dismissed")
    review(match, "deferred")
    assert_response :conflict
    assert_nil match.reload.deferred_at
  end

  test "publication list imports supersede a deferral" do
    match = candidate
    review(match, "deferred", note: "Check")
    publications = Imports::PublicationList.new(station: @station, source_system: "zotero", source_instance: "123", label: "Papers")
    publications.record!(output: match.output, external_id: "A", retrieved_at: Time.current)
    assert_equal "confirmed", match.reload.review_status
    assert_nil match.deferred_at
    assert_empty list(status: "deferred")["data"]
    review(match, "deferred")
    assert_response :not_found
  end
end
