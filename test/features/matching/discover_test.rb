require "test_helper"

class Matching::DiscoverTest < ActiveSupport::TestCase
  setup do
    @station = Station.create!(name: "Glass Fen")
    @stubs = Faraday::Adapter::Test::Stubs.new
    @requests = []
    dmp = DmpWorks::Client.new(endpoint: "https://example.invalid/", region: "us-west-2", index: "works-dev",
      credentials: Aws::Credentials.new("example", "secret"), adapter: [ :test, @stubs ])
    alex = OpenAlex::Client.new(api_key: nil, adapter: [ :test, @stubs ])
    @discover = Matching::Discover.new(activity_search: Matching::SearchByActivity.new(client: dmp),
      station_search: Matching::SearchByStation.new(client: alex))
  end

  test "searches only this station's eligible activities before OpenAlex and combines their evidence" do
    first, second = activity, activity
    skipped = ResearchActivity.create!(stations: [ @station ])
    stub_activity([ work ])
    stub_station
    summary = @discover.call(station: @station)
    assert_equal [ :activity, :activity, :station ], @requests
    assert_equal [ 3, 3, [ skipped.id ], [] ], summary.values_at(:hits, :saved, :skipped_activity_ids, :failures)
    candidate = @station.candidate_matches.sole
    assert_equal [ first.id, second.id ], candidate.research_activity_ids.sort
    assert_in_delta 0.70, candidate.score
  end

  test "reports a full activity page separately from skipped activities and an empty station search" do
    project = activity
    skipped = ResearchActivity.create!(stations: [ @station ])
    stub_activity(Array.new(100) { |i| work.merge(_id: "A#{i}") })
    stub_station(works: [])
    summary = @discover.call(station: @station)
    assert_equal [ project.id ], summary[:full_page_activity_ids]
    assert_equal [ skipped.id ], summary[:skipped_activity_ids]
    assert_empty summary[:empty_activity_ids]
    assert_equal 0, summary[:station_hits]
  end

  test "continues after a provider error and identifies the affected activity" do
    failed = activity
    empty = activity
    stub_activity([], status: 503)
    stub_activity([])
    stub_station
    summary = @discover.call(station: @station)
    assert_equal [ :activity, :activity, :station ], @requests
    assert_equal [ failed.id, :provider_error ], summary[:failures].sole.values_at(:activity_id, :reason)
    assert_equal [ 1, 1, [ empty.id ] ], summary.values_at(:saved, :station_hits, :empty_activity_ids)
    assert_equal "station", @station.candidate_matches.sole.match_evidence.sole.pathway
  end

  test "counts partial saves, continues after a conflict and reports the station failure separately" do
    project = activity
    Output.create!(kind: "article", title: "Different work", doi: "10.1234/conflict")
    stub_activity([ work.merge(_id: "bad", _source: { title: "Moss", doi: "https://doi.org/10.1234/CONFLICT" }), work ])
    stub_station(status: 429)
    summary = @discover.call(station: @station)
    assert_equal [ 2, 1, nil ], summary.values_at(:hits, :saved, :station_hits)
    assert_equal({ pathway: "activity", activity_id: project.id, id: "bad", doi: "10.1234/conflict", reason: :title_conflict },
      summary[:failures].first)
    assert_equal [ project.id, "bad", "title_conflict" ], @station.match_conflicts.unresolved.sole.values_at(:research_activity_id, :external_id, :reason)
    assert_equal [ "station", :provider_error ], summary[:failures].last.values_at(:pathway, :reason)
    assert_equal "A1", @station.candidate_matches.sole.match_evidence.sole.external_id
  end

  test "a station without activities ignores other stations' projects and can complete an empty search" do
    activity(Station.create!(name: "Other"))
    stub_station(works: [])
    summary = @discover.call(station: @station)
    assert_equal [ :station ], @requests
    assert_equal [ 0, 0, [], [] ], summary.values_at(:hits, :saved, :skipped_activity_ids, :failures)
  end

  test "rerunning discovery refreshes both sources without duplicating or reopening a reviewed candidate" do
    activity
    stub_activity([ work ])
    stub_station
    @discover.call(station: @station)
    candidate = @station.candidate_matches.sole
    candidate.record_review!(status: "rejected", score: candidate.score, evidence: { reason: "Wrong project" })
    summary = @discover.call(station: @station)
    assert_equal [ 2, [] ], summary.values_at(:saved, :failures)
    assert_equal [ candidate.id, "rejected", 0.70 ], @station.candidate_matches.sole.values_at(:id, :review_status, :reviewed_score)
    assert_equal 2, candidate.match_evidence.count
  end

  private

  def activity(station = @station)
    project = ResearchActivity.create!(stations: [ station ])
    project.activity_people.create!(person: Person.create!(name: "Robin Fen"), role: "faculty", is_principal_investigator: true)
    project
  end

  def work
    { _id: "A1", _score: 2, matched_queries: [ "pi_orcid_42" ], _source: { title: "Moss", doi: "10.1234/moss" } }
  end

  def stub_activity(works, status: 200)
    @stubs.post("/works-dev/_search") do
      @requests << :activity
      payload = { took: 2, timed_out: false, _shards: { total: 1, successful: 1, failed: 0 },
        hits: { total: { value: works.size, relation: "eq" }, hits: works } }
      [ status, {}, payload.to_json ]
    end
  end

  def stub_station(status: 200, works: [ { id: "https://openalex.org/W1", display_name: "Moss", doi: "10.1234/moss" } ])
    @stubs.get("/works") do
      @requests << :station
      [ status, {}, { meta: { count: works.size }, results: works }.to_json ]
    end
  end
end
