require "test_helper"

class Matching::StationPreviewTest < ActiveSupport::TestCase
  setup do
    @stubs = Faraday::Adapter::Test::Stubs.new
    @client = OpenAlex::Client.new(adapter: [ :test, @stubs ])
  end

  test "ranks a reserve mention above a namesake and skips hits without visible evidence" do
    stub_search({ count: 3 }, [
      { id: "W2", display_name: "Quail Ridge Golf Course", abstract_inverted_index: nil },
      { id: "W3", display_name: "Quail Ridgeview" },
      { id: "W1", display_name: "Wildfire and ticks", doi: "https://doi.org/10.123/example",
        abstract_inverted_index: { "Napa" => [ 4 ], "Ridge" => [ 2 ], "at" => [ 0 ], "Reserve," => [ 3 ], "Quail" => [ 1 ] } }
    ])

    result = preview.call

    assert_equal [ 3, 3 ], [ result.examined, result.total ]
    assert_equal [ [ "W1", 4 ], [ "W2", 0 ] ], result.candidates.map { |candidate| [ candidate.id, candidate.score ] }
    evidence = result.candidates.first.evidence.first
    assert_equal [ :station_name, :abstract, "at Quail Ridge Reserve, Napa" ], [ evidence.signal, evidence.field, evidence.excerpt ]
    assert_equal :title, result.candidates.last.evidence.last.field
    @stubs.verify_stubbed_calls
  end

  test "searches aliases, merges repeated works and counts independent place evidence" do
    responses = alias_responses
    queries = stub_alias_queries(responses)

    result = preview(aliases: [ "Quail Ridge Reserve", "QuRiNet", " qurinet " ],
      context: [ "Quail Ridge Reserve", "Napa" ]).call

    assert_equal responses.keys, queries
    assert_equal [ 3, 3 ], [ result.examined, result.total ]
    assert_equal [ [ "W2", 4 ], [ "W1", 3 ] ], result.candidates.map { |work| [ work.id, work.score ] }
    assert_equal [ "QuRiNet", "Napa" ], result.candidates.first.evidence.map(&:term)
    assert_equal [ "Quail Ridge Reserve" ], result.candidates.last.evidence.map(&:term)
  end

  test "ranks the same evidence differently with a custom scorer" do
    stub_search({ count: 2 }, [
      { id: "W1", display_name: "Quail Ridge" },
      { id: "W2", display_name: "Quail Ridge golf course in Napa" }
    ])
    scorer = Matching::StationScorer.new(context: 2, exclusion: -1)

    assert_equal %w[W1 W2], preview.call.candidates.map(&:id)
    assert_equal %w[W2 W1], preview(scorer:).call.candidates.map(&:id)
  end

  test "reports a result set larger than the first page" do
    works = (1..100).map { |id| { id: "W#{id}", display_name: "Quail Ridge study #{id}" } }
    stub_search({ count: 101 }, works)

    result = preview.call

    assert_equal [ 100, 101 ], [ result.examined, result.total ]
  end

  test "rejects incomplete search results" do
    stub_search({ count: 1, timed_out: true }, [])

    assert_match(/partial results/, assert_raises(OpenAlex::Client::Error) { preview.call }.message)
  end

  test "reports a rate limit without exposing the API key" do
    @client = OpenAlex::Client.new(api_key: "example-key", adapter: [ :test, @stubs ])
    @stubs.get("/works") do |env|
      assert_equal "example-key", env.params["api_key"]
      [ 429, {}, "" ]
    end

    message = assert_raises(OpenAlex::Client::Error) { preview.call }.message
    assert_match(/HTTP 429/, message)
    refute_includes message, "example-key"
  end

  private

  def preview(**options)
    Matching::StationPreview.new(client: @client, name: "Quail Ridge", context: [ "Napa" ], exclusions: [ "golf course" ], **options)
  end

  def stub_search(meta, works)
    @stubs.get("/works") do |env|
      assert_equal '"Quail Ridge"', env.params["search.title_and_abstract"]
      assert_equal "100", env.params["per_page"]
      assert_nil env.params["api_key"]
      [ 200, {}, { meta:, results: works }.to_json ]
    end
  end

  def alias_responses
    shared = { id: "W1", display_name: "Quail Ridge Reserve" }
    {
      '"Quail Ridge"' => [ shared ],
      '"Quail Ridge Reserve"' => [ shared ],
      '"QuRiNet"' => [ { id: "W2", display_name: "QuRiNet in Napa" } ]
    }
  end

  def stub_alias_queries(responses)
    queries = []
    @stubs.get("/works") do |env|
      query = env.params.fetch("search.title_and_abstract")
      queries << query
      works = responses.fetch(query)
      [ 200, {}, { meta: { count: works.size }, results: works }.to_json ]
    end
    queries
  end
end
