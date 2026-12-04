require "test_helper"

class Rams::ClientRateLimitTest < ActiveSupport::TestCase
  class TimedClient < Rams::Client
    attr_reader :monotonic_time

    def initialize(**)
      @monotonic_time = 0.0
      super
    end

    def sleep(seconds)
      @monotonic_time += seconds
    end
  end

  PROJECT = [ 200, {}, '{"data":{"id":27}}' ]

  test "paces fast requests and sends immediately after a slow one" do
    client = client_for(PROJECT, PROJECT, PROJECT)
    [ 0.0, 0.125, 0.5 ].each do |elapsed|
      client.sleep(elapsed)
      client.record("projects", 27)
    end
    assert_equal [ 0.0, 0.25, 0.75 ], @request_times
  end

  test "retries the same project after the requested wait" do
    client = client_for(throttled("Retry-After" => "60"), PROJECT)
    assert_equal({ "id" => 27 }, client.record("projects", 27))
    assert_equal [ 0, 60 ], @request_times
  end

  test "honors an HTTP date and stops after two retries" do
    freeze_time do
      client = client_for(throttled("Retry-After" => 1.minute.from_now.httpdate),
        throttled("Retry-After" => "1"), throttled("Retry-After" => "60"))
      error = assert_raises(Rams::Error) { client.record("projects", 27) }
      assert_match(/HTTP 429.*Retry-After: 60/, error.message)
      assert_equal [ 0, 60, 61 ], @request_times
    end
  end

  test "stops on missing, invalid or excessive delays" do
    [ {}, { "Retry-After" => "-1" }, { "Retry-After" => "121" },
      { "Retry-After" => "0", "RateLimit-Reset" => "121" } ].each do |headers|
      client = client_for(throttled(headers))
      assert_match(/HTTP 429/, assert_raises(Rams::Error) { client.record("projects", 27) }.message)
    end
  end

  private

  def throttled(headers)
    [ 429, headers, "" ]
  end

  def client_for(*responses)
    @request_times = []
    stubs = Faraday::Adapter::Test::Stubs.new
    client = TimedClient.new(token: "test", base_url: "https://rams.example/", adapter: [ :test, stubs ])
    stubs.get("/projects/27") do
      @request_times << client.monotonic_time
      responses.shift || flunk("Unexpected request")
    end
    client
  end
end
