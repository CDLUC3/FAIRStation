require "test_helper"

class CandidateMatchTest < ActiveSupport::TestCase
  setup do
    @station = Station.create!(name: "Quail Ridge")
    @output = Output.create!(kind: "dataset", title: "Oak regeneration")
  end

  test "rescoring preserves the decision and the evidence shown to the reviewer" do
    shown_evidence = [ "Matching title" ]
    match = @station.candidate_matches.create!(output: @output, score: 2)
    assert_equal "pending", match.review_status
    assert_nil match.reviewed_at

    match.update!(score: 3)
    reviewed_at = 1.minute.from_now.change(usec: 0)
    travel_to reviewed_at do
      match.record_review!(status: "rejected", score: 2, evidence: shown_evidence, note: "Different site")
    end
    travel_to reviewed_at + 1.hour do
      CandidateMatch.find(match.id).update!(score: 4)
    end

    assert_equal "rejected", match.reload.review_status
    assert_equal "Different site", match.review_note
    assert_equal 2, match.reviewed_score
    assert_equal shown_evidence, match.reviewed_evidence
    assert_equal reviewed_at, match.reviewed_at
    assert_operator match.updated_at, :>, match.reviewed_at
    assert_equal 4, match.score
  end

  test "a station gets one lead for an output across projects or public discovery" do
    attributes = { station_id: @station.id, output_id: @output.id, score: 1 }
    CandidateMatch.create!(attributes)
    duplicate = CandidateMatch.new(attributes)
    assert_not duplicate.valid?
    assert duplicate.errors[:output_id].any?
    assert_raises ActiveRecord::RecordNotUnique do
      CandidateMatch.insert_all!([ attributes ])
    end
  end

  test "two stations review the same output independently" do
    other_station = Station.create!(name: "Lassen")
    attributes = { output: @output, score: 1 }
    match = @station.candidate_matches.create!(attributes)
    other_match = other_station.candidate_matches.create!(attributes)

    match.record_review!(status: "confirmed", score: match.score, evidence: [ "Matching title" ])
    assert_equal "pending", other_match.reload.review_status
  end

  test "both model saves and bulk writes require a snapshot for a decision" do
    attributes = { station_id: @station.id, output_id: @output.id, score: 1, review_status: "confirmed" }
    match = CandidateMatch.new(attributes)

    assert_not match.valid?
    assert match.errors[:reviewed_evidence].any?
    assert_raises ActiveRecord::StatementInvalid do
      CandidateMatch.insert_all!([ attributes ])
    end
  end

  test "a pending match cannot carry decision metadata even on bulk writes" do
    attributes = { station_id: @station.id, output_id: @output.id, score: 0.4, decided_by_rams_user_id: 12,
      decided_by_name: "Pat Manager", reviewed_at: Time.current, rams_project_id: 42 }
    assert_not CandidateMatch.new(attributes).valid?
    assert_raises(ActiveRecord::StatementInvalid) { CandidateMatch.insert_all!([ attributes ]) }
  end

  test "deferrals require an actor and cannot coexist with a decision" do
    match = @station.candidate_matches.create!(output: @output, score: 0.6)
    refute match.update(deferred_at: Time.current)
    assert_raises(ActiveRecord::StatementInvalid) { match.update_columns(deferral_note: "Unattributed") }
    match.reload.record_review!(status: "confirmed", score: 0.6, evidence: [ "Station" ])
    attrs = { deferred_at: Time.current, deferred_by_name: "Pat", deferred_by_rams_user_id: 12 }
    refute match.update(attrs)
    assert_raises(ActiveRecord::StatementInvalid) { match.update_columns(attrs) }
  end

  test "candidate requires a numeric score and a recognized review status" do
    match = @station.candidate_matches.build(output: @output, score: "unknown", review_status: "unknown")
    assert_not match.valid?
    assert match.errors[:score].any?
    assert match.errors[:review_status].any?
  end
end
