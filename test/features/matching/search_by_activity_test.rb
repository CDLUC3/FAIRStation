require "test_helper"
require "aws-sdk-core"

class Matching::SearchByActivityTest < ActiveSupport::TestCase
  setup do
    @station = Station.create!(name: "Glass Fen")
    @activity = ResearchActivity.create!(stations: [ @station ])
    @activity.activity_people.create!(person: Person.create!(name: "Robin Fen"), role: "faculty", is_principal_investigator: true)
    @stubs = Faraday::Adapter::Test::Stubs.new
    client = DmpWorks::Client.new(endpoint: "https://example.invalid", region: "us-west-2", index: "works-dev",
      credentials: Aws::Credentials.new("example", "secret"), adapter: [ :test, @stubs ])
    @search = Matching::SearchByActivity.new(client:)
  end

  test "returns a normalized hit without writing candidates or outputs" do
    stub_search([ work ])
    travel_to Time.utc(2026, 12, 17) do
      hit = assert_no_difference(%w[Output.count CandidateMatch.count MatchEvidence.count]) { search.value!.sole }
      assert_equal [ @station, @activity, "activity", Time.current ], [ hit.station, hit.research_activity, hit.pathway, hit.retrieved_at ]
      assert_equal({ source_system: "dmp_works", source_instance: "https://example.invalid/works-dev", external_id: "W1" }, hit.source)
      assert_equal({ kind: "article", title: "Moss", doi: "10.1234/moss", published_on: Date.new(2024, 5, 7), published_year: 2024 }, hit.work)
      assert_equal work[:matched_queries], hit.signals[:matched_queries]
      assert_equal work[:highlight], hit.signals[:highlight]
    end
  end

  test "saves the same page twice with one candidate and evidence scoped to the activity" do
    stub_search([ work ])
    save = Matching::SaveMatch.new
    candidate = save.call(search.value!.sole).value!
    assert_no_difference(%w[Output.count SourceIdentifier.count CandidateMatch.count MatchEvidence.count]) do
      assert_equal candidate, save.call(search.value!.sole).value!
    end
    assert_equal [ @activity ], candidate.research_activities.to_a
    assert_equal work[:matched_queries], candidate.match_evidence.sole.signals.fetch("matched_queries")
    assert_in_delta 0.50, candidate.score
  end

  test "preserves missing metadata, year precision and unknown work types" do
    stub_search([ work.merge(_source: { publication_date: "2022", work_type: "unknown" }), work.merge(_id: "W2", _source: {}) ])
    first, second = search.value!
    assert_equal [ "other", nil, 2022, nil ], first.work.values_at(:kind, :published_on, :published_year, :doi)
    assert_equal [ "other", nil, nil ], second.work.values_at(:kind, :published_on, :published_year)
  end

  test "rejects a malformed page before saving any work" do
    [ work.merge(_id: ""), work.merge(_source: { title: [ "Moss" ] }),
      work.merge(_source: { doi: "10.1234/#{'x' * 255}" }) ].each do |invalid|
      stub_search([ work, invalid ])
      assert_equal :provider_error, search.failure.first
    end
  end

  test "rejects an unrelated activity or missing PI before contacting the provider" do
    other = ResearchActivity.create!(stations: [ Station.create!(name: "Lassen") ])
    assert_equal :activity_not_found, search(other).failure.first
    assert_equal :insufficient_evidence, search(ResearchActivity.create!(stations: [ @station ])).failure.first
  end

  test "distinguishes a completed empty page from a partial response or provider failure" do
    stub_search([])
    stub_search([ work ], timed_out: true)
    @stubs.post("/works-dev/_search") { [ 503, {}, "" ] }
    assert_equal [], search.value!
    assert_equal :provider_error, search.failure.first
    assert_equal :provider_error, search.failure.first
  end

  test "credential discovery failures become safe provider errors" do
    client = Class.new(DmpWorks::Client)
    client.define_singleton_method(:new) { raise Aws::Errors::InvalidSSOCredentials, "private details" }
    stub_const(DmpWorks, :Client, client) do
      result = Matching::SearchByActivity.new.call(station: @station, activity_id: @activity.id)
      assert_equal :provider_error, result.failure.first
      assert_includes result.failure.last, "AWS"
      refute_includes result.failure.last, "private details"
    end
  end

  test "discovery reports signing failures per activity and still searches the station" do
    other = ResearchActivity.create!(stations: [ @station ])
    other.activity_people.create!(person: @activity.activity_people.sole.person, role: "faculty", is_principal_investigator: true)
    @stubs.post("/works-dev/_search") { raise Aws::Errors::InvalidSSOToken }
    @stubs.post("/works-dev/_search") { raise Aws::Sigv4::Errors::MissingCredentialsError }
    station_search = ->(station:) { Dry::Monads::Success([]) }
    summary = Matching::Discover.new(activity_search: @search, station_search:).call(station: @station)
    assert_equal [ @activity.id, other.id ], summary[:failures].pluck(:activity_id)
    assert_equal [ :provider_error, :provider_error ], summary[:failures].pluck(:reason)
    assert_equal 0, summary[:station_hits]
  end

  private

  def search(activity = @activity)
    @search.call(station: @station, activity_id: activity.id)
  end

  def work
    { _id: "W1", _score: 4.5, matched_queries: %w[pi_name_with_context station_name],
      highlight: { abstract_text: [ "Fieldwork at <em>Glass Fen</em>" ] },
      _source: { doi: "https://doi.org/10.1234/MOSS", title: "Moss", work_type: "article", publication_date: "2024-05-07" } }
  end

  def stub_search(works, timed_out: false)
    query = Matching::ActivityWorksQueryBuilder.new(station: @station, activity_id: @activity.id).build
    @stubs.post("/works-dev/_search") do |env|
      assert_equal JSON.generate(query), env.body
      payload = { took: 2, timed_out:, _shards: { total: 1, successful: 1, failed: 0 },
        hits: { total: { value: works.size, relation: "eq" }, hits: works } }
      [ 200, {}, payload.to_json ]
    end
  end
end
