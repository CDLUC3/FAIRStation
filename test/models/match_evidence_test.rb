require "test_helper"

class MatchEvidenceTest < ActiveSupport::TestCase
  setup do
    @station = Station.create!(name: "Quail Ridge")
    @activity = ResearchActivity.create!(stations: [ @station ])
    @output = Output.create!(kind: "dataset", title: "Oak regeneration")
    @match = @station.candidate_matches.create!(output: @output, score: 1)
    @attributes = { candidate_match_id: @match.id, pathway: "station", source_system: "openalex",
      source_instance: "api.openalex.org", external_id: "W123", retrieved_at: Time.current, signals: { "station_name" => "Quail Ridge" } }
  end

  test "one candidate can have evidence from station and activity searches without repeating associations" do
    other = ResearchActivity.create!(stations: [ @station ])
    MatchEvidence.create!(@attributes)
    MatchEvidence.create!(activity_attributes)
    MatchEvidence.create!(activity_attributes.merge(source_system: "dmp_works"))
    MatchEvidence.create!(activity_attributes.merge(research_activity: other))

    assert_equal 4, @match.match_evidence.count
    assert_equal [ @activity, other ], @match.research_activities.order(:id).to_a
    assert_equal [ @activity, other ], @output.research_activities.order(:id).to_a
    assert_equal [ @match ], @activity.candidate_matches.to_a
    assert_equal [ @output ], @activity.outputs.to_a
  end

  test "each source record is unique within its candidate and search context" do
    [ @attributes, activity_attributes ].each do |attributes|
      MatchEvidence.create!(attributes)
      assert_not MatchEvidence.new(attributes).valid?
      assert_raises(ActiveRecord::RecordNotUnique) { MatchEvidence.insert_all!([ attributes ]) }
      assert MatchEvidence.create!(attributes.merge(source_instance: "another-index"))
    end
  end

  test "refreshing signals still checks station membership and changing the source rechecks uniqueness" do
    record = MatchEvidence.create!(activity_attributes)
    MatchEvidence.create!(activity_attributes.merge(external_id: "W2"))
    assert_not record.update(external_id: "W2")
    assert record.errors[:external_id].any?
    @activity.stations.delete(@station)
    assert_not record.reload.update(signals: [ "New match" ])
    assert record.errors[:research_activity].any?
  end

  test "changing a candidate's station cannot move an activity to another reserve" do
    MatchEvidence.create!(activity_attributes)
    assert_not @match.update(station: Station.create!(name: "Lassen"))
  end

  test "switching evidence from the station to the activity pathway requires an activity" do
    record = MatchEvidence.create!(@attributes)
    assert_not record.update(pathway: "activity")
  end

  test "requires the source, retrieval time, and a recognized pathway" do
    %i[source_system source_instance external_id retrieved_at pathway].each do |field|
      record = MatchEvidence.new(@attributes.merge(field => nil))
      assert_not record.valid?
      assert record.errors[field].any?
    end
    assert_not MatchEvidence.new(@attributes.merge(pathway: "unknown")).valid?
  end

  test "both model and database require structured signals" do
    [ nil, {}, [], "oak", false, 1 ].each do |signals|
      attributes = @attributes.merge(signals: signals)
      assert_not MatchEvidence.new(attributes).valid?
      assert_raises(ActiveRecord::StatementInvalid) { MatchEvidence.insert_all!([ attributes ]) }
    end
  end

  test "only the activity pathway can link an activity and it must belong to the station" do
    other = ResearchActivity.create!(stations: [ Station.create!(name: "Lassen") ])
    assert_not MatchEvidence.new(@attributes.merge(research_activity: @activity)).valid?
    assert_not MatchEvidence.new(@attributes.merge(pathway: "activity")).valid?
    record = MatchEvidence.new(activity_attributes.merge(research_activity: other))
    assert_not record.valid?
    assert record.errors[:research_activity].any?
  end

  test "deleting activities preserves the evidence, candidate and review" do
    other = ResearchActivity.create!(stations: [ @station ])
    MatchEvidence.create!(activity_attributes)
    MatchEvidence.create!(activity_attributes.merge(research_activity: other))
    @match.record_review!(status: "confirmed", score: @match.score, evidence: @match.match_evidence.first.signals)
    [ @activity, other ].each(&:destroy!)

    assert_empty @match.research_activities
    assert_equal [ nil, nil ], @match.match_evidence.where(pathway: "activity").pluck(:research_activity_id)
    assert @match.match_evidence.all?(&:valid?)
    assert_equal "confirmed", @match.reload.review_status
    assert_equal [ "Matching PI" ], @match.reviewed_evidence
  end

  test "destroying a candidate removes its evidence but preserves its activity and output" do
    record = MatchEvidence.create!(activity_attributes)
    @match.destroy!
    assert_not MatchEvidence.exists?(record.id)
    assert ResearchActivity.exists?(@activity.id)
    assert Output.exists?(@output.id)
  end

  private

  def activity_attributes
    @attributes.merge(pathway: "activity", research_activity_id: @activity.id, signals: [ "Matching PI" ])
  end
end
