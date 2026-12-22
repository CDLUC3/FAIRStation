require "test_helper"

class Matching::MatchConflictsTest < ActiveSupport::TestCase
  COUNTS = %w[Output.count SourceIdentifier.count CandidateMatch.count MatchEvidence.count].freeze

  setup do
    @station = Station.create!(name: "Quail Ridge")
    @activity = ResearchActivity.create!(stations: [ @station ])
    @save = Matching::SaveMatch.new
    @work = { kind: "article", title: "Oak regeneration", doi: "https://doi.org/10.1234/OAK" }
    @hit = Matching::Hit.new(station: @station, research_activity: nil, pathway: "station",
      source_system: "openalex", source_instance: "api.openalex.org", external_id: "W123",
      retrieved_at: Time.utc(2026, 12, 10), work: @work, signals: [ "Station name" ])
  end

  test "refuses to merge two outputs when the provider identity and DOI disagree" do
    original = @save.call(@hit.with(work: @work.except(:doi))).value!
    Output.create!(kind: "article", doi: @work[:doi])
    assert_no_difference(COUNTS) { assert_equal :identity_conflict, @save.call(@hit).failure }
    assert_nil original.output.reload.doi
    conflict = @station.match_conflicts.sole
    assert_equal "identity_conflict", conflict.reason
    assert_equal original.output.id, conflict.existing_output["id"]
    assert_equal @hit.work[:doi], conflict.work["doi"]
  end

  test "does not join different works sharing a proceedings DOI" do
    Output.create!(kind: "conference_paper", doi: @work[:doi], title: "Coastal restoration")
    assert_no_difference(COUNTS) { assert_equal :title_conflict, @save.call(@hit).failure }
  end

  test "keeps the latest conflicting claim per station without changing the DOI owner" do
    owner = Output.create!(kind: "article", title: "Different paper", doi: @work[:doi])
    newer = @hit.with(retrieved_at: @hit.retrieved_at + 1.day, signals: [ "Updated" ])
    [ @hit, newer, @hit ].each { |hit| assert_equal :title_conflict, @save.call(hit).failure }
    conflict = @station.match_conflicts.unresolved.sole
    assert_equal [ "title_conflict", newer.signals, newer.retrieved_at ], conflict.values_at(:reason, :signals, :retrieved_at)
    assert_equal owner.slice(:id, :doi, :title), conflict.existing_output
    assert_equal @hit.work.stringify_keys, conflict.work
    other = Station.create!(name: "Other")
    assert_equal :title_conflict, @save.call(@hit.with(station: other)).failure
    refute_equal conflict, other.match_conflicts.sole
  end

  test "a corrected hit resolves only its own conflict" do
    owner = Output.create!(kind: "article", title: "Different paper", doi: @work[:doi])
    assert_equal :title_conflict, @save.call(@hit).failure
    assert_equal :title_conflict, @save.call(activity_hit).failure
    corrected = @hit.with(work: @work.merge(title: owner.title), retrieved_at: @hit.retrieved_at + 1.day)
    assert_equal owner, @save.call(corrected).value!.output
    assert_equal @activity, @station.match_conflicts.unresolved.sole.research_activity
    assert_equal corrected.retrieved_at, @station.match_conflicts.find_by!(pathway: "station").resolved_at
  end

  test "a conflict cannot associate evidence with another reserve's project" do
    Output.create!(kind: "article", title: "Different paper", doi: @work[:doi])
    hit = activity_hit.with(station: Station.create!(name: "Other"))
    assert_no_difference("MatchConflict.count") { assert_equal :invalid_record, @save.call(hit).failure.first }
  end

  test "only newer identity conflicts reopen a resolved claim" do
    @save.call(@hit).value!
    conflict = @hit.with(work: @work.merge(doi: "10.1234/other"))
    assert_equal :identity_conflict, @save.call(conflict).failure
    @save.call(@hit.with(retrieved_at: @hit.retrieved_at + 1.day)).value!
    assert_equal :identity_conflict, @save.call(conflict).failure
    assert_empty @station.match_conflicts.unresolved
    assert_equal :identity_conflict, @save.call(conflict.with(retrieved_at: @hit.retrieved_at + 2.days)).failure
    assert_nil @station.match_conflicts.sole.resolved_at
  end

  private

  def activity_hit
    @hit.with(pathway: "activity", research_activity: @activity, source_system: "dmp_works",
      source_instance: "works-index", external_id: "123", work: @work.merge(doi: "10.1234/oak"), signals: [ "PI ORCID" ])
  end
end
