require "test_helper"

class Matching::SaveMatchTest < ActiveSupport::TestCase
  COUNTS = %w[Output.count SourceIdentifier.count CandidateMatch.count MatchEvidence.count].freeze

  setup do
    @station = Station.create!(name: "Quail Ridge")
    @activity = ResearchActivity.create!(stations: [ @station ])
    @save = Matching::SaveMatch.new
    @work = { kind: "article", title: "Oak regeneration", doi: "https://doi.org/10.1234/OAK" }
    @hit = Matching::Hit.new(station: @station, research_activity: nil, pathway: "station",
      source_system: "openalex", source_instance: "api.openalex.org", external_id: "W123",
      retrieved_at: Time.utc(2026, 12, 10), work: @work, signals: { "matched_queries" => [ "station_name" ] })
  end

  test "saves one pending candidate, including the work's source identity and search evidence" do
    candidate = @save.call(@hit).value!
    assert_equal [ @station, "pending" ], candidate.values_at(:station, :review_status)
    assert_in_delta 0.40, candidate.reload.score
    output = candidate.output
    assert_equal [ "article", "Oak regeneration", "10.1234/oak", @hit.retrieved_at ], output.values_at(:kind, :title, :doi, :retrieved_at)
    assert_equal [ "openalex", "api.openalex.org", "W123" ], output.source_identifiers.sole.values_at(:source_system, :source_instance, :external_id)
    assert_equal [ "station", nil, @hit.retrieved_at, @hit.signals ],
      candidate.match_evidence.sole.values_at(:pathway, :research_activity_id, :retrieved_at, :signals)
  end

  test "station and activity searches converge without losing distinct activities" do
    candidate = @save.call(activity_hit).value!
    assert_equal candidate, @save.call(@hit).value!
    other = ResearchActivity.create!(stations: [ @station ])
    assert_equal candidate, @save.call(activity_hit.with(research_activity: other)).value!
    assert_equal [ @activity, other ], candidate.research_activities.order(:id).to_a
    assert_equal 2, candidate.output.source_identifiers.count
    assert_equal 3, candidate.match_evidence.count
    assert_in_delta 0.70, candidate.reload.score
  end

  test "late responses cannot replace newer evidence" do
    candidate = @save.call(@hit).value!
    stale = @hit.with(retrieved_at: @hit.retrieved_at - 1.day, signals: [ "Stale" ])
    assert_equal candidate, @save.call(stale).value!
    assert_equal @hit.signals, candidate.match_evidence.sole.signals
  end

  test "rejects an activity hit without an activity even when a deleted activity left evidence" do
    candidate = @save.call(activity_hit).value!
    @activity.destroy!
    result = @save.call(activity_hit.with(research_activity: nil, signals: [ "Unrelated" ]))
    assert_equal :missing_activity, result.failure
    assert_equal activity_hit.signals, candidate.match_evidence.sole.signals
  end

  test "refreshes only the matching signals and keeps the decision and snapshot" do
    candidate = @save.call(@hit).value!
    candidate.record_review!(status: "rejected", score: 1, evidence: candidate.match_evidence.sole.signals, note: "Wrong site")
    @save.call(activity_hit).value!
    refresh = @hit.with(retrieved_at: @hit.retrieved_at + 1.day, signals: [ "Updated" ])
    assert_no_difference(COUNTS) { 2.times { assert_equal candidate, @save.call(refresh).value! } }
    assert_equal [ "rejected", 1, @hit.signals, "Wrong site" ], candidate.reload.values_at(:review_status, :reviewed_score, :reviewed_evidence, :review_note)
    assert_equal [ refresh.signals, activity_hit.signals ], candidate.match_evidence.order(:id).pluck(:signals)
    assert_equal refresh.retrieved_at, candidate.match_evidence.find_by!(pathway: "station").retrieved_at
  end

  test "reuses an identity without a DOI, fills a missing DOI and refuses changes to it" do
    hit = @hit.with(work: @work.except(:doi))
    candidate = @save.call(hit).value!
    assert_equal :invalid_record, @save.call(@hit.with(signals: [])).failure.first
    assert_nil candidate.output.reload.doi
    assert_equal candidate, @save.call(@hit).value!
    assert_equal candidate, @save.call(hit).value!
    conflict = @hit.with(work: @work.merge(doi: "10.1234/other"))
    assert_equal :identity_conflict, @save.call(conflict).failure
    assert_equal "10.1234/oak", candidate.output.reload.doi
  end

  test "refuses to merge two outputs when the provider identity and DOI disagree" do
    original = @save.call(@hit.with(work: @work.except(:doi))).value!
    Output.create!(kind: "article", doi: @work[:doi])
    assert_no_difference(COUNTS) { assert_equal :identity_conflict, @save.call(@hit).failure }
    assert_nil original.output.reload.doi
  end

  test "does not join different works sharing a proceedings DOI" do
    Output.create!(kind: "conference_paper", doi: @work[:doi], title: "Coastal restoration")
    assert_no_difference(COUNTS) { assert_equal :identity_conflict, @save.call(@hit).failure }
  end

  test "preserves existing library assertions and scopes review to one station" do
    output = Output.create!(kind: "article", doi: "10.1234/oak", title: "  OAK   regeneration ")
    existing = @station.candidate_matches.create!(output:, score: 1)
    seed = existing.match_evidence.create!(pathway: "station", source_system: "zotero", source_instance: "123",
      external_id: "ITEM", retrieved_at: Time.current, signals: [ { "signal" => "zotero_seed" } ])
    before = existing.attributes
    assert_equal existing, @save.call(@hit).value!
    assert_equal before, existing.reload.attributes
    other = @save.call(@hit.with(station: Station.create!(name: "Lassen"))).value!
    assert_equal output, other.output
    refute_equal existing, other
    assert_equal [ seed.signals, @hit.signals ], existing.match_evidence.order(:id).pluck(:signals)
  end

  test "a mismatched activity rolls back even the new work and source identifier" do
    hit = activity_hit.with(station: Station.create!(name: "Lassen"))
    assert_no_difference(COUNTS) do
      failure = @save.call(hit).failure
      assert_equal :invalid_record, failure.first
      assert_includes failure.last, :research_activity
    end
  end

  private

  def activity_hit
    @hit.with(pathway: "activity", research_activity: @activity, source_system: "dmp_works",
      source_instance: "works-index", external_id: "123", work: @work.merge(doi: "10.1234/oak"), signals: { "matched_queries" => %w[pi_orcid_42 station_name] })
  end
end
