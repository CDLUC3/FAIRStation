require "test_helper"
require_relative "../support/rams_leads"

class RamsAuthenticationTest < ActionDispatch::IntegrationTest
  include RamsLeads

  test "one token lists, reads and decides for a newly imported reserve" do
    match = candidate(station: station(40))
    assert_visible(match)
    assert_equal "confirmed", match.reload.review_status
    assert_empty list["data"]
  end

  test "a reserve belonging only to another installation is inaccessible" do
    match = candidate(station: station(40, instance: "other"))
    assert_hidden(match)
    assert_equal "pending", match.reload.review_status
  end

  test "request parameters cannot switch installations when reserve IDs overlap" do
    match = candidate(station: station(40, instance: "other"))
    local = candidate(station: station(40))
    get "/api/v1/reserves/40/leads", headers: @headers, params: { source_instance: "other" }
    assert_equal local.id, response.parsed_body["data"].sole["match_id"]
    review(match, "confirmed", rams_reserve_id: 40, source_instance: "other")
    assert_response :not_found
    assert_equal "pending", match.reload.review_status
  end

  test "a second installation uses its own reserve and project IDs" do
    candidate
    @station = station(27, instance: "other")
    match = oak_candidate
    _, token = ApiClient.issue!(name: "Other RAMS", source_instance: "other")
    @headers = { "Authorization" => "Bearer #{token}" }

    assert_equal match.id, list["data"].sole["match_id"]
    assert_equal [ 987 ], show_lead(match)["projects"].pluck("rams_project_id")
  end

  test "review history uses the authenticated installation for client and project attribution" do
    @station = station(27, instance: "other")
    match = oak_candidate
    client, token = ApiClient.issue!(name: "Other RAMS", source_instance: "other")
    @headers = { "Authorization" => "Bearer #{token}" }
    review(match, "confirmed", source_instance: "ucnature")
    assert_response :success
    event = match.match_reviews.sole
    assert_equal client, event.api_client
    assert_equal [ 987 ], event.suggested_projects.pluck("rams_project_id")
  end

  test "rotation and deactivation take effect on the next request" do
    token = @client.rotate_token!
    list
    assert_response :unauthorized
    assert_equal 'Bearer realm="fair-station-api"', response.headers["WWW-Authenticate"]
    @headers = { "Authorization" => "Bearer #{token}" }
    list
    assert_response :success
    @client.update!(active: false)
    review(candidate, "confirmed")
    assert_response :unauthorized
  end

  private

  def assert_hidden(match)
    get "/api/v1/reserves/40/leads", headers: @headers
    assert_response :not_found
    get "/api/v1/leads/#{match.id}", headers: @headers, params: { rams_reserve_id: 40 }
    assert_response :not_found
    review(match, "dismissed", rams_reserve_id: 40)
    assert_response :not_found
  end

  def assert_visible(match)
    get "/api/v1/reserves/40/leads", headers: @headers
    assert_equal match.id, response.parsed_body["data"].sole["match_id"]
    get "/api/v1/leads/#{match.id}", headers: @headers, params: { rams_reserve_id: 40 }
    assert_equal match.id, response.parsed_body["match_id"]
    review(match, "confirmed", rams_reserve_id: 40)
    assert_response :success
  end
end
