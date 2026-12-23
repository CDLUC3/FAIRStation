require "test_helper"
require_relative "../support/rams_leads"

class RamsPaginationTest < ActionDispatch::IntegrationTest
  include RamsLeads

  test "pending totals and pages include every eligible lead after filtering" do
    weak = candidate
    candidate(score: 0.35)
    candidate(score: 1, title: nil)
    candidate(score: 1, kind: "software")
    kept = Array.new(30) { candidate(score: 0.7) }
    first = list(exclude_kinds: %w[software unknown])
    assert_equal kept.map(&:id), first["data"].pluck("match_id")
    assert_equal [ "software" ], first.dig("meta", "exclude_kinds")
    assert_equal 31, first.dig("meta", "counts", "pending")
    assert_equal weak.id, list(page: 2, exclude_kinds: %w[software])["data"].sole["match_id"]
  end

  test "pending pages respect the requested size and break score ties by match ID" do
    matches = Array.new(5) { candidate }
    page = list(status: "pending", page: 2, per_page: 2)
    assert_equal matches[2, 2].map(&:id), page["data"].pluck("match_id")
    assert_equal [ 2, 2, 3 ], page["meta"].values_at("page", "per_page", "total_pages")
    assert_empty list(page: 4, per_page: 2)["data"]
  end

  test "a decision reduces the full pending count even when the first page stays full" do
    match = candidate
    30.times { candidate }
    last = candidate
    result = review(match, "confirmed")
    assert_equal 31, result.dig("meta", "counts", "pending")
    assert_equal 30, list["data"].size
    second = list(page: 2)
    assert_equal 2, second.dig("meta", "total_pages")
    assert_equal show_lead(last), second["data"].sole
  end

  test "a review on page two records the position across all filtered pages" do
    candidate(score: 1, kind: "software")
    29.times { candidate(score: 0.7) }
    match = candidate(score: 0.7)
    candidate(score: 0.9)
    candidate(score: 0.7)
    page = list(page: 2, exclude_kinds: %w[software])
    assert_equal match.id, page["data"].first["match_id"]
    review(match, "confirmed", exclude_kinds: %w[software])
    assert_response :success
    assert_equal 31, match.match_reviews.sole.queue_position
  end

  test "rejects invalid tab or paging input" do
    [ { page: 0 }, { per_page: 31 }, { status: "rejected" } ].each do |params|
      list(**params)
      assert_response :bad_request
    end
  end

  test "paginates only attributed reviews, newest first, ignoring kind filters" do
    candidate.record_review!(status: "confirmed", score: 0.4, evidence: [ "earlier" ])
    first = candidate
    second = candidate
    [ first, second ].each { |match| review(match, "confirmed") }
    page = list(status: "confirmed", exclude_kinds: [ "article" ], per_page: 1)
    assert_equal second.id, page["data"].sole["match_id"]
    assert_equal 2, page.dig("meta", "total_pages")
    assert_equal 2, page.dig("meta", "counts", "confirmed")
    assert_equal first.id, list(status: "confirmed", per_page: 1, page: 2)["data"].sole["match_id"]
  end
end
