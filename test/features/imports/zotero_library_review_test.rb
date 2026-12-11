require "test_helper"
require_relative "../../support/zotero_library_fixtures"

class ZoteroLibraryReviewTest < ActiveSupport::TestCase
  include ZoteroLibraryFixtures

  test "trusted reimports preserve human decisions and their project associations" do
    @items = @items.first(2)
    seed
    activity = ResearchActivity.create!(stations: [ @station ])
    reviewed_at = Time.utc(2026, 11, 30, 11)
    reviewed_evidence = [ "Checked station records" ]
    matches = @station.candidate_matches.order(:id).to_a

    review_matches(matches, activity, reviewed_at, reviewed_evidence)

    travel_to(reviewed_at + 1.hour) { seed }
    assert_preserved_reviews(matches, activity, reviewed_at, reviewed_evidence)
  end

  test "records the confirmed station evidence for every output" do
    seed
    evidence = [ { "signal" => "zotero_seed", "label" => "In the first library", "strength" => 1.0 } ]
    outputs.each_value do |output|
      match = output.candidate_matches.sole
      assert_equal [ @station, nil, "confirmed", 1.0, evidence, 1.0, evidence ],
        [ match.station, match.research_activity, match.review_status, match.score, match.evidence, match.reviewed_score, match.reviewed_evidence ]
    end
  end

  test "another library can independently track the same work pending review" do
    @items = [ @items.first ]
    seed
    output = outputs.fetch("ARTICLE01")
    switch_to_second_library
    assert_difference({ "Output.count" => 0, "SourceIdentifier.count" => 1, "CandidateMatch.count" => 1 }) { seed }
    assert_equal %w[confirmed pending], output.candidate_matches.order(:id).pluck(:review_status)
    assert_nil @station.candidate_matches.sole.reviewed_evidence
    assert_equal "SECOND01", output.source_identifiers.find_by!(source_instance: "999").external_id
    assert_no_difference([ "Output.count", "SourceIdentifier.count", "CandidateMatch.count" ]) { seed }
    assert_equal "https://example.org/oak", output.reload.url
  end

  private

  def review_matches(matches, activity, reviewed_at, reviewed_evidence)
    matches.zip(%w[rejected confirmed]).each do |match, status|
      match.update!(research_activity: activity)
      travel_to reviewed_at do
        match.record_review!(status: status, score: 0.5, evidence: reviewed_evidence, note: "Reviewed by station staff")
      end
    end
  end

  def assert_preserved_reviews(matches, activity, reviewed_at, reviewed_evidence)
    matches.zip(%w[rejected confirmed]).each do |match, status|
      match.reload
      assert_equal [ status, activity, 0.5, reviewed_evidence, "Reviewed by station staff", reviewed_at ],
        [ match.review_status, match.research_activity, match.reviewed_score, match.reviewed_evidence, match.review_note, match.reviewed_at ]
    end
  end

  def switch_to_second_library
    @config = { group_id: "999", evidence_label: "In the second library" }
    @station = Station.create!(name: "Second reserve")
    @items.first["key"] = "SECOND01"
    @items.first["data"]["url"] = "https://example.org/another-version"
  end
end
