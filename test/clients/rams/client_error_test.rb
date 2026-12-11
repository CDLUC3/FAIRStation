require "test_helper"
require_relative "../../support/rams_client_stubs"

class Rams::ClientErrorTest < ActiveSupport::TestCase
  include RamsClientStubs

  test "does not retry redirects, auth failures or server errors" do
    [ 302, 401, 500 ].each do |status|
      client = client_for([ [ status, { "Retry-After" => "60", "Location" => "https://elsewhere.example/" }, "private response" ] ], resource: "reserves")
      error = assert_raises(Rams::Error) { client.collection("reserves") }
      assert_includes error.message, "HTTP #{status}"
      assert_includes error.message, "Retry-After: 60"
      assert_not_includes error.message, "test-secret"
      assert_not_includes error.message, "private response"
      assert_equal 1, @requests.size
    end
  end

  test "fails on invalid JSON without exposing response content" do
    error = assert_raises(Rams::Error) do
      client_for([ [ 200, {}, "invalid secret body" ] ], resource: "reserves").collection("reserves")
    end
    assert_not_includes error.message, "secret"
  end

  test "connection, timeout and TLS failures stop without retrying or exposing transport details" do
    [ Faraday::ConnectionFailed, Faraday::TimeoutError, Faraday::SSLError ].each do |type|
      failure = -> { raise type, "private transport details test-secret" }
      client = client_for([ failure ], resource: "reserves")
      error = assert_raises(Rams::Error) { client.collection("reserves") }
      assert_includes error.message, "connection failed"
      assert_not_includes error.message, "private transport details"
      assert_not_includes error.message, "test-secret"
      assert_equal 1, @requests.size
    end
  end

  test "identifies a project detail HTTP 404 without exposing its body" do
    client = client_for([ [ 404, {}, "private response" ] ], resource: "projects/900")
    error = assert_raises(Rams::NotFound) { client.record("projects", 900) }
    assert_not_includes error.message, "private response"
  end
end
