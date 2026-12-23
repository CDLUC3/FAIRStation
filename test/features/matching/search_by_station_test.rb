require "test_helper"

class Matching::SearchByStationTest < ActiveSupport::TestCase
  setup do
    @station = Station.create!(name: "Glass Fen")
    @stubs = Faraday::Adapter::Test::Stubs.new
    client = OpenAlex::Client.new(api_key: "secret", adapter: [ :test, @stubs ])
    @search = Matching::SearchByStation.new(client:)
  end

  test "queries the full index for a phrase without sending credentials in the URL" do
    @station.name = '  Glass   "Fen" '
    @stubs.get("/works") do |env|
      assert_equal "Bearer secret", env.request_headers["Authorization"]
      assert_equal({ "cursor" => "*", "sort" => "publication_date:desc" }, env.params.extract!("cursor", "sort"))
      assert_equal({ "search" => '"Glass Fen"', "per_page" => "100",
        "select" => "id,doi,display_name,publication_year,publication_date,type,authorships,primary_location" }, env.params)
      [ 200, {}, { meta: { count: 0 }, results: [] }.to_json ]
    end
    assert_empty search.value!
  end

  test "retains venue and authors in station evidence" do
    author = { display_name: "Maya Chen", orcid: "https://orcid.org/0000-0000-0000-0001" }
    stub_page([ work.merge(authorships: [ { author: } ], primary_location: { source: { display_name: "Field Studies" } }) ])
    signals = search.value!.sole.signals
    assert_equal "Field Studies", signals[:venue]
    assert_equal [ { full: "Maya Chen", orcid: author[:orcid] } ], signals[:authors]
  end

  test "returns normalized hits without research activities or writes" do
    @station.name = ' Glass "Fen" '
    stub_page([ work ])
    travel_to Time.utc(2026, 12, 17) do
      hit = assert_no_difference(%w[Output.count CandidateMatch.count MatchEvidence.count]) { search.value!.sole }
      assert_equal [ @station, nil, "station", Time.current ], [ hit.station, hit.research_activity, hit.pathway, hit.retrieved_at ]
      assert_equal({ source_system: "openalex", source_instance: "api.openalex.org", external_id: "W123" }, hit.source)
      assert_equal({ kind: "book_chapter", title: "Moss", doi: "10.1234/moss", url: work[:id],
        published_on: Date.new(2024, 5, 7), published_year: 2024 }, hit.work)
      assert_equal({ matched_queries: [ "station_name" ], station_name: "Glass Fen" }, hit.signals)
    end
  end

  test "saves the same work once even with only an OpenAlex ID and publication year" do
    stub_page([ { id: work[:id], publication_year: 2024 } ])
    save = Matching::SaveMatch.new
    candidate = save.call(search.value!.sole).value!
    assert_no_difference(%w[Output.count SourceIdentifier.count CandidateMatch.count MatchEvidence.count]) do
      assert_equal candidate, save.call(search.value!.sole).value!
    end
    assert_equal [ "other", nil, nil, 2024 ], candidate.output.values_at(:kind, :doi, :published_on, :published_year)
    assert_equal "Glass Fen", candidate.match_evidence.sole.signals.fetch("station_name")
  end

  test "prefers a full publication date and falls back to a separate year on invalid dates" do
    stub_page([ work.merge(publication_year: 2020), work.merge(id: "https://openalex.org/W2", publication_date: "2024-02-31", publication_year: 2021) ])
    first, second = search.value!
    assert_equal [ Date.new(2024, 5, 7), 2024 ], first.work.values_at(:published_on, :published_year)
    assert_equal [ nil, 2021 ], second.work.values_at(:published_on, :published_year)
  end

  test "rejects a missing phrase before making a request" do
    [ nil, ' "" ' ].each do |name|
      @station.name = name
      assert_equal :insufficient_evidence, search.failure.first
    end
  end

  test "fails the whole page on timeouts, missing results or malformed works" do
    stub_page([ work ], timed_out: true)
    stub_page([ work ], count: 2)
    stub_page([ work, { id: "W" } ])
    stub_page([ work.merge(display_name: []) ])
    stub_page([ work.merge(doi: "10.1234/#{'x' * 255}") ])
    5.times { assert_equal :provider_error, search.failure.first }
  end

  test "reports network, quota and parsing failures without exposing credentials" do
    @stubs.get("/works") { raise Faraday::TimeoutError, "secret" }
    @stubs.get("/works") { [ 429, {}, "secret" ] }
    @stubs.get("/works") { [ 200, {}, "secret" ] }
    3.times do
      code, message = search.failure
      assert_equal :provider_error, code
      refute_includes message, "secret"
    end
  end

  private

  def search
    @search.call(station: @station)
  end

  def work
    { id: "https://openalex.org/W123", doi: "https://doi.org/10.1234/MOSS", display_name: "Moss",
      type: "book-chapter", publication_date: "2024-05-07", publication_year: 2024 }
  end

  def stub_page(works, count: works.size, timed_out: false)
    @stubs.get("/works") { [ 200, {}, { meta: { count:, timed_out: }, results: works }.to_json ] }
  end
end
