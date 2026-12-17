require "test_helper"
require Rails.root.join("db/migrate/20261217221632_backfill_discoveries")

class BackfillDiscoveriesTest < ActiveSupport::TestCase
  setup do
    station = Station.create!(name: "Quail Ridge")
    @activity = ResearchActivity.create!(stations: [ station ])
    @match = station.candidate_matches.create!(output: Output.create!(kind: "article"), score: 1, evidence: [ "PI" ])
    @legacy = BackfillDiscoveries::Candidate.find(@match.id)
  end

  test "preserves old activity associations and review snapshots on repeat runs" do
    @legacy.update!(research_activity_id: @activity.id)
    @match.record_review!(status: "rejected", score: 2, evidence: [ "Original" ], note: "Wrong site")
    before = @legacy.reload.attributes
    2.times { BackfillDiscoveries.new.up }
    discovery = @match.discoveries.sole
    assert_equal [ "activity", @activity, "fair_station", @match.id.to_s, [ "PI" ] ],
      [ discovery.pathway, discovery.research_activity, discovery.source_system, discovery.external_id, discovery.evidence ]
    assert_equal before, @legacy.reload.attributes
  end

  test "retains the OpenAlex station source even when the candidate also has a suggested activity" do
    evidence = { "source_system" => "openalex", "source_instance" => "api.openalex.org", "source_id" => "W123",
      "retrieved_at" => "2026-10-12T12:34:56-04:00", "signals" => [ "Station name" ] }
    @legacy.update!(research_activity_id: @activity.id, evidence: evidence)
    2.times { BackfillDiscoveries.new.up }
    assert_equal [ @activity ], @match.research_activities.to_a
    station = @match.discoveries.where(pathway: "station").sole
    assert_equal [ nil, "openalex", "api.openalex.org", "W123", Time.utc(2026, 10, 12, 16, 34, 56), evidence ],
      [ station.research_activity, station.source_system, station.source_instance, station.external_id, station.retrieved_at, station.evidence ]
  end

  test "a library assertion alone does not imply a search discovery" do
    @legacy.update!(evidence: [ { "signal" => "zotero_seed" } ])
    assert_no_difference("Discovery.count") { BackfillDiscoveries.new.up }
  end
end
