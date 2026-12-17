require "test_helper"

class Matching::ScoreMatchTest < ActiveSupport::TestCase
  setup do
    @station = Station.create!(name: "Glass Fen")
    @candidate = candidate
    @score = Matching::ScoreMatch.new
  end

  test "counts each signal group once across people, phrases and activities" do
    add_activity(%w[station_name pi_name_with_context pi_name_1 pi_name_with_institution_1 taxon_0 project_keyword_1])
    assert_in_delta 0.65, score
    add_activity(%w[pi_orcid_1 pi_orcid_2 station_name two_team_authors activity_title activity_topic topic_title_phrase])
    assert_in_delta 1.0, score
    assert_in_delta 1.0, score
  end

  test "a PI's ORCID supersedes name matches" do
    add_activity(%w[pi_name_42 pi_name_with_context])
    assert_in_delta 0.10, score
    add_activity(%w[pi_orcid_42])
    assert_in_delta 0.30, score
  end

  test "standalone team names, publication filters, unknown labels and provider scores contribute nothing" do
    assert_equal 0, score
    add_activity(%w[team_name_1 activity_start pi_orcid_unknown station_name_extra])
    assert_equal 0, score
  end

  test "a rescore rechecks evidence under lock before updating a stale candidate" do
    add_activity(%w[pi_orcid_1])
    stale = CandidateMatch.preload(:match_evidence).find(@candidate.id)
    add_activity(%w[station_name])
    assert_in_delta 0.70, @score.call(stale).value!.score
  end

  test "ranking uses descending score and stable IDs for ties" do
    second = candidate
    third = candidate
    add_activity(%w[two_team_authors])
    assert_in_delta 0.15, score
    assert_equal [ second, third, @candidate ], @station.candidate_matches.ranked.to_a
  end

  private

  def candidate
    @station.candidate_matches.create!(output: Output.create!(kind: "article"), score: 0.9)
  end

  def add_activity(queries)
    activity = ResearchActivity.create!(stations: [ @station ])
    @candidate.match_evidence.create!(research_activity: activity, pathway: "activity", source_system: "dmp_works",
      source_instance: "works", external_id: "123", retrieved_at: Time.current, signals: { matched_queries: queries, score: 99 })
  end

  def score
    @score.call(@candidate).value!.reload.score
  end
end
