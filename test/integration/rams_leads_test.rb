require "test_helper"
require_relative "../support/rams_leads"

class RamsLeadsTest < ActionDispatch::IntegrationTest
  include RamsLeads

  test "missing, malformed and unknown credentials cannot read or write" do
    match = candidate
    [ nil, "Basic #{@token}", "Bearer #{ApiClient.generate_token}" ].each do |authorization|
      @headers = { "Authorization" => authorization }
      list
      assert_response :unauthorized
      review(match, "confirmed")
      assert_response :unauthorized
    end
    assert_equal "pending", match.reload.review_status
  end

  test "a valid token cannot find or review another reserve's lead" do
    other = candidate(station: station(40))
    assert_empty list["data"]
    show_lead(other)
    assert_response :not_found
    review(other, "dismissed")
    assert_response :not_found
    assert_equal "pending", other.reload.review_status
  end

  test "a query parameter cannot override the reserve on a decision" do
    match = candidate
    post "/api/v1/leads/#{match.id}/decision?rams_reserve_id=27", headers: @headers,
      params: { rams_reserve_id: 40, status: "confirmed", decided_by: REVIEWER }, as: :json
    assert_response :not_found
    assert_equal "pending", match.reload.review_status
  end

  test "the full example page and single lead use RAMS project ids and FAIR Station match ids" do
    travel_to Time.utc(2026, 12, 21, 15) do
      match = oak_candidate
      expected = example("pending")
      expected["data"].first["match_id"] = match.id
      assert_equal expected, list(status: "pending")
      assert_equal expected["data"].sole, show_lead(match)
    end
  end

  test "empty page includes tab counts" do
    travel_to(Time.utc(2026, 12, 21, 15)) { assert_equal example("empty"), list }
  end

  test "applies exclusions and minimum score before the ranked cap and counts" do
    weak = candidate
    candidate(score: 0.35)
    candidate(score: 1, title: nil)
    candidate(score: 1, kind: "software")
    kept = Array.new(30) { candidate(score: 0.7) }
    page = list(exclude_kinds: %w[software unknown])
    assert_equal kept.map(&:id), page["data"].pluck("match_id")
    assert_equal [ "software" ], page.dig("meta", "exclude_kinds")
    assert_equal 30, page.dig("meta", "counts", "pending")
    assert_equal weak.id, show_lead(weak)["match_id"]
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

  test "untitled works are not reviewable even by direct link" do
    match = candidate(title: " ")
    show_lead(match)
    assert_response :not_found
    review(match, "confirmed")
    assert_response :unprocessable_content
  end

  test "a spacing variant of a listed work remains reviewable at a different reserve" do
    output = Output.create!(title: "TinyCO2 enrichment", doi: "10.1234/co2", kind: "article")
    publications = Imports::PublicationList.new(station: station(40), source_system: "zotero", source_instance: "123", label: "Papers")
    publications.record!(output:, external_id: "A", retrieved_at: Time.current)
    hit = Matching::Hit.new(station: @station, pathway: "station", research_activity: nil, source_system: "openalex",
      source_instance: "test", external_id: "W1", work: { title: "TinyCO 2 enrichment", doi: output.doi, kind: "article" },
      retrieved_at: Time.current, signals: { matched_queries: [ "station_name" ] })
    match = Matching::SaveMatch.new.call(hit).value!
    assert_equal [ output, match.id ], [ match.output, list["data"].sole["match_id"] ]
    review(match, "confirmed")
    assert_response :success
  end

  test "station publication lists cannot be listed, read or reviewed as leads" do
    match = candidate
    match.match_evidence.sole.update!(source_system: "endnote", pathway: "publication_list")
    assert_empty list["data"]
    show_lead(match)
    assert_response :not_found
    review(match, "confirmed")
    assert_response :not_found
    match.update!(review_status: "confirmed", reviewed_score: 1, reviewed_evidence: [ "seed" ])
    review(match, "pending")
    assert_response :not_found
  end
end
