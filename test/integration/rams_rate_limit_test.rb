require "test_helper"
require_relative "../support/rams_leads"

class RamsRateLimitTest < ActionDispatch::IntegrationTest
  include RamsLeads

  # Rails captures its cache when the rate_limit callback is defined. Supply
  # real counters for the test environment's NullStore during each test.
  setup do
    @store = Api::V1::BaseController.cache_store
    counters = ActiveSupport::Cache::MemoryStore.new
    @store.define_singleton_method(:increment, counters.method(:increment).to_proc)
  end

  teardown { @store.singleton_class.remove_method(:increment) }

  test "the same quota applies across reserves, routes and rotations" do
    station(40)
    match = candidate
    exhaust_quota(@headers)
    @headers = { "Authorization" => "Bearer #{@client.rotate_token!}" }
    review(match, "confirmed")
    assert_throttled
    assert_equal "pending", match.reload.review_status
    get "/api/v1/reserves/40/leads", headers: @headers
    assert_throttled
  end

  test "invalid tokens share an IP quota without consuming the valid client's quota" do
    exhaust_quota({})
    get @path, headers: { "Authorization" => "Bearer #{ApiClient.generate_token}" }
    assert_throttled
    list
    assert_response :success
    travel 61.seconds
    get @path
    assert_response :unauthorized
  end

  private

  def exhaust_quota(headers)
    Api::V1::BaseController::RATE_LIMIT.times { get("/api/v1/reserves/999/leads", headers:) }
    assert_response(headers.empty? ? :unauthorized : :not_found)
  end

  def assert_throttled
    assert_response :too_many_requests
    assert_equal "rate_limit_exceeded", response.parsed_body["error"]
    assert_equal "60", response.headers["Retry-After"]
  end
end
