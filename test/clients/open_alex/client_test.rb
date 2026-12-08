require "test_helper"

class OpenAlex::ClientTest < ActiveSupport::TestCase
  test "recovers when a rate-limited search succeeds on retry" do
    calls = 0
    stubs = Faraday::Adapter::Test::Stubs.new
    stubs.get("/works") do
      calls += 1
      if calls == 1
        [ 429, { "Retry-After" => "0" }, "" ]
      else
        [ 200, {}, { meta: { count: 1 }, results: [ { id: "W1" } ] }.to_json ]
      end
    end

    result = OpenAlex::Client.new(adapter: [ :test, stubs ]).search_station_name("Quail Ridge")
    assert_equal [ "W1" ], result.works.pluck(:id)
    assert_equal 2, calls
  end

  test "stops after two retries and explains how to configure anonymous access" do
    calls = 0
    stubs = Faraday::Adapter::Test::Stubs.new
    stubs.get("/works") do
      calls += 1
      [ 429, { "Retry-After" => "0" }, "" ]
    end

    error = assert_raises(OpenAlex::Client::Error) do
      OpenAlex::Client.new(adapter: [ :test, stubs ]).search_station_name("Quail Ridge")
    end
    assert_match(/openalex.api_key/, error.message)
    assert_equal 3, calls
  end
end
