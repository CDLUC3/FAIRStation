require "test_helper"

class Matching::StationNamesTest < ActiveSupport::TestCase
  setup do
    @station = Station.create!(name: "Glass Fen Reserve", short_name: ' Glass   "Fen" ')
    @stubs = Faraday::Adapter::Test::Stubs.new
    client = OpenAlex::Client.new(api_key: nil, adapter: [ :test, @stubs ])
    @discover = Matching::Discover.new(station_search: Matching::SearchByStation.new(client:))
  end

  test "saves each work once with the names that found it" do
    page("Glass Fen Reserve", [ 1, 2 ])
    page("Glass Fen", [ 2, 3 ])
    summary = @discover.call(station: @station)
    assert_equal [ 3, 3, [] ], summary.values_at(:station_hits, :saved, :failures)
    evidence = @station.candidate_matches.flat_map(&:match_evidence).index_by(&:external_id)
    assert_equal "Glass Fen Reserve", evidence.fetch("W1").signals.fetch("station_name")
    assert_equal [ "Glass Fen Reserve", "Glass Fen" ], evidence.fetch("W2").signals.fetch("station_names")
    assert_equal "Glass Fen", evidence.fetch("W3").signals.fetch("station_name")
  end

  test "ignores blank and equivalent short names" do
    [ ' "" ', " glass FEN reserve " ].each do |name|
      @station.short_name = name
      page("Glass Fen Reserve", [ 1 ])
      assert_equal 1, @discover.call(station: @station)[:saved]
    end
    assert_equal 1, @station.candidate_matches.count
  end

  test "a later page failure prevents a partial refresh of station evidence" do
    page("Glass Fen Reserve", [ 1 ])
    page("Glass Fen", 1..100, count: 101, next_cursor: "more")
    @stubs.get("/works") { [ 429, {}, "Too many requests" ] }
    summary = @discover.call(station: @station)
    assert_nil summary[:station_hits]
    assert_equal :provider_error, summary[:failures].sole[:reason]
    assert_empty @station.candidate_matches
  end

  private

  def page(name, ids, count: ids.size, next_cursor: nil)
    @stubs.get("/works") do |env|
      assert_equal %("#{name}"), env.params["search"]
      results = ids.map { |id| { id: "https://openalex.org/W#{id}", display_name: "Work #{id}" } }
      [ 200, {}, { meta: { count:, next_cursor: }, results: }.to_json ]
    end
  end
end
