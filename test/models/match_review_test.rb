require "test_helper"

class MatchReviewTest < ActiveSupport::TestCase
  setup do
    @station = Station.create!(name: "Quail Ridge")
    client, = ApiClient.issue!(name: "RAMS", source_instance: "ucnature")
    @actor = { api_client: client, rams_reserve_id: 27, reviewer_name: "Pat Manager", rams_user_id: 12 }
    @match = candidate
    @review = @match.match_reviews.create!(**@actor, event: "dismissed", score: 0.4, evidence: [ "station_name" ])
  end

  test "feedback cannot be edited, destroyed or cascaded away with its match" do
    assert_raises(ActiveRecord::ReadOnlyRecord) { @review.update!(score: 0.99) }
    assert_raises(ActiveRecord::ReadOnlyRecord) { @review.destroy! }
    refute @match.destroy
    assert_raises(ActiveRecord::InvalidForeignKey) { CandidateMatch.where(id: @match.id).delete_all }
    assert_equal @review, @match.match_reviews.reload.sole
  end

  test "a follow-up requires the original dismissal for this match" do
    follow_up = candidate.match_reviews.build(**@actor, event: "restored")
    refute follow_up.valid?
    follow_up.original_review = @review
    refute follow_up.valid?
    follow_up.candidate_match = @match
    assert follow_up.valid?
  end

  private

  def candidate
    @station.candidate_matches.create!(output: Output.create!(kind: "article", title: "Oaks"), score: 0.4)
  end
end
