require "test_helper"

class MatchEvidenceTest < ActiveSupport::TestCase
  setup do
    @station = Station.create!(name: "Quail Ridge")
    @activity = ResearchActivity.create!(stations: [ @station ])
    @output = Output.create!(kind: "article")
    @match = @station.candidate_matches.create!(output: @output, score: 0.4)
    @source = { source_system: "openalex", source_instance: "api.openalex.org", external_id: "W123",
      retrieved_at: Time.current, signals: { "station_name" => @station.name }, pathway: "station" }
  end

  test "one review covers a station discovery and several project discoveries" do
    @match.match_evidence.create!(@source)
    @match.record_review!(status: "rejected", score: @match.score, evidence: [ "Station name" ])
    other = ResearchActivity.create!(stations: [ @station ])
    [ @activity, other ].each { |activity| @match.match_evidence.create!(project(activity)) }
    @match.match_evidence.create!(project(@activity).merge(source_instance: "another-index"))

    assert_equal [ @activity, other ], @match.research_activities.order(:id).to_a
    assert_equal [ @activity, other ], @output.research_activities.order(:id).to_a
    assert_equal [ @match ], @activity.candidate_matches.to_a
    assert_equal [ @output ], @activity.outputs.to_a
    assert_equal [ "rejected", 0.4, [ "Station name" ] ], @match.reload.values_at(:review_status, :reviewed_score, :reviewed_evidence)
  end

  test "shared projects keep evidence and review snapshots separate for each reserve" do
    other = Station.create!(name: "Lassen")
    @activity.stations << other
    peer = other.candidate_matches.create!(output: @output, score: 0.4)
    original = @match.match_evidence.create!(project(@activity))
    peer.match_evidence.create!(project(@activity))
    @match.record_review!(status: "confirmed", score: @match.score, evidence: [ original.signals ])
    original.update!(signals: { "pi_name" => "Updated" })

    assert_equal [ peer.match_evidence.sole.signals ], @match.reload.reviewed_evidence
    assert_equal "pending", peer.reload.review_status
  end

  test "the database prevents duplicate evidence from the same source in each context" do
    [ @source, @source.merge(pathway: "publication_list"), project(@activity) ].each do |attributes|
      row = @match.match_evidence.create!(attributes)
      duplicate = row.attributes.except("id")
      assert_raises(ActiveRecord::RecordNotUnique) { MatchEvidence.insert_all!([ duplicate ]) }
    end
  end

  test "a candidate with a project cannot move to another reserve" do
    @match.match_evidence.create!(project(@activity))
    assert_not @match.update(station: Station.create!(name: "Lassen"))
  end

  test "activity evidence must refer to a project at this reserve" do
    other = ResearchActivity.create!(stations: [ Station.create!(name: "Lassen") ])
    assert_not @match.match_evidence.build(project(other)).valid?
    assert_not @match.match_evidence.build(project(nil)).valid?
    assert_not @match.match_evidence.build(@source.merge(research_activity: @activity)).valid?
  end

  test "deleting projects retains their evidence without turning them into station hits" do
    other = ResearchActivity.create!(stations: [ @station ])
    [ @activity, other ].each do |activity|
      @match.match_evidence.create!(project(activity))
      activity.destroy!
    end
    assert_empty @match.research_activities
    assert @match.match_evidence.reload.all?(&:valid?)
    assert_equal [ "activity", "activity" ], @match.match_evidence.pluck(:pathway)
  end

  test "all evidence requires a source and retrieval time, even on updates and bulk writes" do
    record = @match.match_evidence.create!(@source)
    %i[source_system source_instance external_id retrieved_at].each do |field|
      assert_not record.reload.update(field => nil)
      assert_raises(ActiveRecord::NotNullViolation) { MatchEvidence.where(id: record.id).update_all(field => nil) }
    end
  end

  test "new evidence requires provenance and structured signals" do
    @source.each_key { |key| assert_not @match.match_evidence.build(@source.except(key)).valid?, key.to_s }
    [ [], {}, "oak" ].each do |signals|
      attributes = @source.merge(signals:, candidate_match_id: @match.id)
      assert_not MatchEvidence.new(attributes).valid?
      assert_raises(ActiveRecord::StatementInvalid) { MatchEvidence.insert_all!([ attributes ]) }
    end
  end

  private

  def project(activity)
    @source.merge(pathway: "activity", research_activity: activity, source_system: "dmp_works",
      source_instance: "works-index", external_id: "456", signals: { "pi_name" => "Robin Fen" })
  end
end
