require "test_helper"

class OpenAlex::ClientTest < ActiveSupport::TestCase
  setup do
    @stubs = Faraday::Adapter::Test::Stubs.new
    @client = OpenAlex::Client.new(api_key: "secret", adapter: [ :test, @stubs ])
  end

  test "follows opaque cursors through a partial final page" do
    page("*", 1..100, count: 211, next_cursor: "a+b/c==")
    page("a+b/c==", 101..200, count: 211, next_cursor: "more")
    page("more", 201..211, count: 211)
    assert_equal (1..211).map { |id| "W#{id}" }, @client.search_station_name("Glass Fen").pluck(:id)
    @stubs.verify_stubbed_calls
  end

  test "rejects a missing continuation instead of returning just the first page" do
    page("*", 1..100, count: 101)
    assert_raises(OpenAlex::Client::Error) { @client.search_station_name("Glass Fen") }
  end

  test "rejects a cursor cycle before requesting the same page again" do
    page("*", 1..100, count: 301, next_cursor: "second")
    page("second", 101..200, count: 301, next_cursor: "second")
    assert_raises(OpenAlex::Client::Error) { @client.search_station_name("Glass Fen") }
  end

  test "uses numbered pages without a key and stops at an exact page boundary" do
    client = OpenAlex::Client.new(api_key: nil, adapter: [ :test, @stubs ])
    page(1, 1..100, count: 200)
    page(2, 101..200, count: 200)
    assert_equal (1..200).map { |id| "W#{id}" }, client.search_station_name("Glass Fen").pluck(:id)
  end

  test "reports the key requirement instead of truncating a large anonymous search" do
    client = OpenAlex::Client.new(api_key: nil, adapter: [ :test, @stubs ])
    page(1, 1..100, count: 10_001)
    error = assert_raises(OpenAlex::Client::Error) { client.search_station_name("Glass Fen") }
    assert_includes error.message, "openalex.api_key"
  end

  private

  def page(position, ids, count:, next_cursor: nil)
    @stubs.get("/works") do |env|
      expected = position.is_a?(Integer) ? { "page" => position.to_s } : { "cursor" => position }
      assert_equal expected, env.params.slice("page", "cursor")
      assert_equal '"Glass Fen"', env.params["search"]
      results = ids.map { |id| { id: "https://openalex.org/W#{id}" } }
      [ 200, {}, { meta: { count:, next_cursor: }, results: }.to_json ]
    end
  end
end
