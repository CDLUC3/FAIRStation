require "test_helper"

class DiscoveryTest < ActiveSupport::TestCase
  setup do
    @station = Station.create!(name: "Quail Ridge")
    @activity = ResearchActivity.create!(stations: [ @station ])
    @output = Output.create!(kind: "dataset", title: "Oak regeneration")
    @match = @station.candidate_matches.create!(output: @output, score: 1, evidence: [ "Matching title" ])
    @attributes = { candidate_match_id: @match.id, pathway: "station", source_system: "openalex",
      source_instance: "api.openalex.org", external_id: "W123", retrieved_at: Time.current, evidence: { "station_name" => "Quail Ridge" } }
  end

  test "one candidate can have station and multiple activity discoveries without repeating associations" do
    other = ResearchActivity.create!(stations: [ @station ])
    Discovery.create!(@attributes)
    Discovery.create!(activity_attributes)
    Discovery.create!(activity_attributes.merge(source_system: "dmp_works"))
    Discovery.create!(activity_attributes.merge(research_activity: other))

    assert_equal 4, @match.discoveries.count
    assert_equal [ @activity, other ], @match.research_activities.order(:id).to_a
    assert_equal [ @activity, other ], @output.research_activities.order(:id).to_a
    assert_equal [ @match ], @activity.candidate_matches.to_a
    assert_equal [ @output ], @activity.outputs.to_a
  end

  test "each source record is unique within its candidate and discovery context" do
    [ @attributes, activity_attributes ].each do |attributes|
      Discovery.create!(attributes)
      assert_not Discovery.new(attributes).valid?
      assert_raises(ActiveRecord::RecordNotUnique) { Discovery.insert_all!([ attributes ]) }
      assert Discovery.create!(attributes.merge(source_instance: "another-index"))
    end
  end

  test "changing a candidate's station cannot move an activity to another reserve" do
    Discovery.create!(activity_attributes)
    assert_not @match.update(station: Station.create!(name: "Lassen"))
  end

  test "changing a station discovery to activity discovery requires an activity" do
    discovery = Discovery.create!(@attributes)
    assert_not discovery.update(pathway: "activity")
  end

  test "requires the source, retrieval time, and a recognized pathway" do
    %i[source_system source_instance external_id retrieved_at pathway].each do |field|
      discovery = Discovery.new(@attributes.merge(field => nil))
      assert_not discovery.valid?
      assert discovery.errors[field].any?
    end
    assert_not Discovery.new(@attributes.merge(pathway: "unknown")).valid?
  end

  test "both model and database require structured evidence" do
    [ nil, {}, [], "oak", false, 1 ].each do |evidence|
      attributes = @attributes.merge(evidence: evidence)
      assert_not Discovery.new(attributes).valid?
      assert_raises(ActiveRecord::StatementInvalid) { Discovery.insert_all!([ attributes ]) }
    end
  end

  test "only activity discoveries can link an activity and it must belong to the station" do
    other = ResearchActivity.create!(stations: [ Station.create!(name: "Lassen") ])
    assert_not Discovery.new(@attributes.merge(research_activity: @activity)).valid?
    assert_not Discovery.new(@attributes.merge(pathway: "activity")).valid?
    discovery = Discovery.new(activity_attributes.merge(research_activity: other))
    assert_not discovery.valid?
    assert discovery.errors[:research_activity].any?
  end

  test "deleting activities preserves the discoveries, candidate and review" do
    other = ResearchActivity.create!(stations: [ @station ])
    Discovery.create!(activity_attributes)
    Discovery.create!(activity_attributes.merge(research_activity: other))
    @match.record_review!(status: "confirmed", score: @match.score, evidence: @match.evidence)
    [ @activity, other ].each(&:destroy!)

    assert_empty @match.research_activities
    assert_equal [ nil, nil ], @match.discoveries.where(pathway: "activity").pluck(:research_activity_id)
    assert @match.discoveries.all?(&:valid?)
    assert_equal "confirmed", @match.reload.review_status
    assert_equal [ "Matching title" ], @match.reviewed_evidence
  end

  test "destroying a candidate removes its discoveries but preserves its activity and output" do
    discovery = Discovery.create!(activity_attributes)
    @match.destroy!
    assert_not Discovery.exists?(discovery.id)
    assert ResearchActivity.exists?(@activity.id)
    assert Output.exists?(@output.id)
  end

  private

  def activity_attributes
    @attributes.merge(pathway: "activity", research_activity_id: @activity.id, evidence: [ "Matching PI" ])
  end
end
