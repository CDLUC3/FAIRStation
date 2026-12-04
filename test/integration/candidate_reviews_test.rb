require "test_helper"

class CandidateReviewsTest < ActionDispatch::IntegrationTest
  setup do
    @station = Station.create!(name: "Pilot")
    @other = Station.create!(name: "Other")
    @evidence = { "source_system" => "datacite", "signals" => [ { "excerpt" => "Pilot habitat survey" } ] }
    @match = lead(@station)
    @grants = Rails.configuration.x.pilot_reviewers
    Rails.configuration.x.pilot_reviewers = { pilot: { password_sha256: Digest::SHA256.hexdigest("secret"), station_ids: [ @station.id ] } }
    @headers = { "Authorization" => ActionController::HttpAuthentication::Basic.encode_credentials("pilot", "secret") }
  end

  teardown { Rails.configuration.x.pilot_reviewers = @grants }

  test "requires a provisioned account and checks both station and match scope" do
    get station_candidate_reviews_path(@station)
    assert_response :unauthorized
    get station_candidate_reviews_path(@other), headers: @headers
    assert_response :not_found
    patch station_candidate_review_path(@station, lead(@other)), headers: @headers, params: { decision: "confirm" }
    assert_response :not_found
  end

  test "rejects stale evidence and double decisions and records the displayed evidence" do
    old = snapshot
    @match.update!(score: 3)
    decide("confirm", old)
    assert_response :conflict
    current = snapshot
    decide("dismiss", current)
    assert_response :see_other
    assert_equal [ "rejected", 3, @evidence ], @match.reload.values_at(:review_status, :reviewed_score, :reviewed_evidence)
    decide("confirm", current)
    assert_response :conflict
  end

  private

  def lead(station)
    station.candidate_matches.create!(score: 5, evidence: @evidence, output: Output.create!(kind: "dataset", title: "Survey"))
  end

  def snapshot
    get station_candidate_reviews_path(@station), headers: @headers
    assert_response :success
    assert_select "li", /Pilot habitat survey/
    css_select("input[name=snapshot]").sole["value"]
  end

  def decide(decision, snapshot)
    patch station_candidate_review_path(@station, @match), headers: @headers, params: { decision:, snapshot: }
  end
end
