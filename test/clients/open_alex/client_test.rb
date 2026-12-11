require "test_helper"

class OpenAlex::ClientTest < ActiveSupport::TestCase
  test "recovers when a rate-limited search succeeds on retry" do
    client = stub_search do |attempt|
      if attempt == 1
        [ 429, { "Retry-After" => "0" }, "" ]
      else
        [ 200, {}, { meta: { count: 1 }, results: [ { id: "W1" } ] }.to_json ]
      end
    end

    result = client.search_station_name("Quail Ridge")
    assert_equal [ "W1" ], result.works.pluck(:id)
    assert_equal 2, @calls
  end

  test "stops after two retries and explains how to configure anonymous access" do
    client = stub_search { [ 429, { "Retry-After" => "0" }, "" ] }

    error = assert_raises(OpenAlex::Client::Error) do
      client.search_station_name("Quail Ridge")
    end
    assert_match(/openalex.api_key/, error.message)
    assert_equal 3, @calls
  end

  private

  def stub_search
    @calls = 0
    stubs = Faraday::Adapter::Test::Stubs.new
    stubs.get("/works") do
      @calls += 1
      yield @calls
    end
    OpenAlex::Client.new(adapter: [ :test, stubs ])
  end
end
