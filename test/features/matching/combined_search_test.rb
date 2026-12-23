require "test_helper"

class Matching::CombinedSearchTest < ActiveSupport::TestCase
  class StationClient
    def source_instance = "api.openalex.org"

    def search_station_name(_name)
      [ { id: "W123", kind: "article", title: "Moss", doi: "10.1234/moss" } ]
    end
  end

  class ActivityClient
    def source_instance = "works-index"

    def search(_query)
      { hits: [ { id: "456", title: "Moss", doi: "https://doi.org/10.1234/MOSS", matched_queries: [ "pi_orcid_42" ] } ] }
    end
  end

  setup do
    station = Station.create!(name: "Glass Fen")
    activity = ResearchActivity.create!(stations: [ station ])
    activity.activity_people.create!(person: Person.create!(name: "Robin Fen"), role: "faculty", is_principal_investigator: true)
    @activity_hit = Matching::SearchByActivity.new(client: ActivityClient.new).call(station:, activity_id: activity.id).value!.sole
    @station_hit = Matching::SearchByStation.new(client: StationClient.new).call(station:).value!.sole
    @save = Matching::SaveMatch.new
  end

  test "the first insert carries the score and an identical hit writes nothing" do
    candidate = assert_no_queries_match(/UPDATE .*candidate_matches/) { @save.call(@activity_hit).value! }
    assert_in_delta 0.30, candidate.reload.score
    assert_equal Matching::ScoreMatch::VERSION, candidate.scoring_version
    assert_no_queries_match(/^(INSERT|UPDATE|DELETE)/) { @save.call(@activity_hit).value! }
  end

  test "a new scoring version is recorded even if the numeric score stays the same" do
    candidate = @save.call(@activity_hit).value!
    stub_const(Matching::ScoreMatch, :VERSION, "v2") { @save.call(@activity_hit).value! }
    assert_in_delta 0.30, candidate.reload.score
    assert_equal "v2", candidate.scoring_version
  end

  test "refreshing one project keeps the other project, station hit and peer reserve independent" do
    candidate, snapshot = save_reviewed_work
    peer = @save.call(@station_hit.with(station: Station.create!(name: "Lassen"))).value!
    refreshed = @activity_hit.with(retrieved_at: @activity_hit.retrieved_at + 1.day, signals: { matched_queries: [ "activity_topic" ] })
    assert_equal candidate, @save.call(refreshed).value!
    assert_in_delta 0.80, candidate.reload.score
    assert_equal [ "confirmed", 0.70 ], candidate.values_at(:review_status, :reviewed_score)
    assert_equal snapshot, candidate.reviewed_evidence
    assert_equal candidate.output, peer.output
    assert_equal "pending", peer.reload.review_status
    assert_equal @station_hit.signals.stringify_keys, peer.match_evidence.sole.signals
  end

  test "a cached lookup cannot hide a newer refresh committed before the lock" do
    candidate = @save.call(@activity_hit).value!
    newer = @activity_hit.with(retrieved_at: @activity_hit.retrieved_at + 2.days, signals: { matched_queries: [ "station_name" ] })
    ApplicationRecord.cache do
      cached = candidate.match_evidence.find_by!(@activity_hit.evidence_key)
      # Simulate another connection changing the evidence without clearing this connection's cache.
      ApplicationRecord.uncached(dirties: false) { cached.update!(retrieved_at: newer.retrieved_at, signals: newer.signals) }
      late = @activity_hit.with(retrieved_at: @activity_hit.retrieved_at + 1.day, signals: { matched_queries: [ "two_team_authors" ] })
      assert_in_delta 0.40, @save.call(late).value!.score
    end
    assert_equal newer.signals.stringify_keys, candidate.match_evidence.sole.signals
  end

  test "a repeat hit repairs an outdated score from all current evidence" do
    candidate = @save.call(@station_hit).value!
    @save.call(@activity_hit).value!
    candidate.update!(score: 0)
    assert_in_delta 0.70, @save.call(@station_hit).value!.score
  end

  test "a station hit adds to the activity score once" do
    candidate = @save.call(@activity_hit).value!
    assert_in_delta 0.30, candidate.score
    assert_empty Matching::ReviewQueue.for(candidate.station)
    2.times { assert_equal candidate, @save.call(@station_hit).value! }
    assert_in_delta 0.70, candidate.reload.score
    assert_equal [ candidate ], Matching::ReviewQueue.for(candidate.station).to_a
    assert_equal 2, candidate.match_evidence.count
    assert_equal 2, candidate.output.source_identifiers.count
  end

  test "an activity adds to the station score and a refresh can lower it without changing a confirmation" do
    candidate = @save.call(@station_hit).value!
    candidate.record_review!(status: "confirmed", score: candidate.score, evidence: @station_hit.signals)
    assert_in_delta 0.70, @save.call(@activity_hit).value!.score
    refresh = @activity_hit.with(retrieved_at: @activity_hit.retrieved_at + 1.day, signals: { matched_queries: [ "pi_name_with_context" ] })
    assert_in_delta 0.50, @save.call(refresh).value!.score
    assert_in_delta 0.50, @save.call(@activity_hit).value!.score
    assert_in_delta 0.40, candidate.reload.reviewed_score
    assert_equal "confirmed", candidate.review_status
    assert_equal @station_hit.signals.stringify_keys, candidate.reviewed_evidence
  end

  private

  def save_reviewed_work
    candidate = @save.call(@activity_hit).value!
    @save.call(@station_hit).value!
    other = ResearchActivity.create!(stations: [ candidate.station ])
    @save.call(@activity_hit.with(research_activity: other)).value!
    snapshot = candidate.match_evidence.order(:id).pluck(:signals)
    candidate.record_review!(status: "confirmed", score: candidate.reload.score, evidence: snapshot)
    [ candidate, snapshot ]
  end
end
