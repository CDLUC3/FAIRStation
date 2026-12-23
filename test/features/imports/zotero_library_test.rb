require "test_helper"

class ZoteroLibraryTest < ActiveSupport::TestCase
  IMPORT_COUNTS = %w[Output.count SourceIdentifier.count CandidateMatch.count MatchEvidence.count].freeze

  setup do
    @items = JSON.parse(file_fixture("zotero_items.json").read)
    @station = Station.create!(name: "First reserve")
    @config = { group_id: "123", evidence_label: "In the first library" }
    @directory = Dir.mktmpdir
  end

  teardown { FileUtils.remove_entry(@directory) }

  test "seeds each item once and archives its complete source page" do
    retrieved_at = Time.utc(2026, 11, 30, 10)
    travel_to retrieved_at do
      assert_difference(IMPORT_COUNTS, @items.size) do
        result = seed
        assert_equal @items.size, result[:processed]
        assert_equal [ @items ], JSON.parse(File.read(result[:archive])).fetch("pages")
      end
    end
    assert_equal [ retrieved_at ], outputs.values.map(&:retrieved_at).uniq

    original = outputs.transform_values(&:id)
    @items.first.fetch("data")["title"] = "Revised habitat survey"
    refreshed_at = retrieved_at + 1.hour
    travel_to(refreshed_at) { assert_no_difference(IMPORT_COUNTS) { seed } }
    assert_equal original, outputs.transform_values(&:id)
    assert_equal "Revised habitat survey", outputs.fetch("ARTICLE01").title
    assert_equal [ refreshed_at ], outputs.values.map(&:retrieved_at).uniq
    assert_equal [ refreshed_at ], MatchEvidence.distinct.pluck(:retrieved_at)
  end

  test "reimports preserve human decisions and their project associations" do
    @items = @items.first(2)
    seed
    activity = ResearchActivity.create!(stations: [ @station ])
    reviewed_at = Time.utc(2026, 11, 30, 11)
    reviewed_evidence = [ "Checked station records" ]
    matches = @station.candidate_matches.order(:id).to_a

    matches.zip(%w[rejected confirmed]).each do |match, status|
      match.match_evidence.create!(research_activity: activity, pathway: "activity", source_system: "dmp_works",
        source_instance: "works-index", external_id: match.id.to_s, signals: [ "Matching PI" ], retrieved_at: Time.current)
      travel_to reviewed_at do
        match.record_review!(status: status, score: 0.5, evidence: reviewed_evidence, note: "Reviewed by station staff")
      end
    end

    travel_to(reviewed_at + 1.hour) { seed }
    matches.zip(%w[rejected confirmed]).each do |match, status|
      match.reload
      assert_equal [ status, [ activity ], 0.5, reviewed_evidence, "Reviewed by station staff", reviewed_at ],
        [ match.review_status, match.research_activities.to_a, match.reviewed_score, match.reviewed_evidence, match.review_note, match.reviewed_at ]
    end
  end

  test "records the confirmed station evidence for every output" do
    assert_no_difference("MatchReview.count") { seed }
    evidence = [ { "signal" => "publication_list", "label" => "In the first library", "strength" => 1.0 } ]
    outputs.each do |key, output|
      match = output.candidate_matches.sole
      row = match.match_evidence.sole
      assert_equal [ "publication_list", "zotero", "123", key, evidence ], row.values_at(:pathway, :source_system, :source_instance, :external_id, :signals)
      assert_equal [ @station.id, "confirmed", 1.0, 1.0, evidence ], match.values_at(:station_id, :review_status, :score, :reviewed_score, :reviewed_evidence)
    end
  end

  test "another station can independently confirm the same work" do
    @items = [ @items.first ]
    seed
    output = outputs.fetch("ARTICLE01")
    @config = { group_id: "999", evidence_label: "In the second library" }
    @station = Station.create!(name: "Second reserve")
    @items.first["key"] = "SECOND01"
    @items.first["data"]["url"] = "https://example.org/another-version"
    assert_difference({ "Output.count" => 0, "SourceIdentifier.count" => 1, "CandidateMatch.count" => 1 }) { seed }
    assert_equal %w[confirmed confirmed], output.candidate_matches.order(:id).pluck(:review_status)
    assert_equal "In the second library", @station.candidate_matches.sole.reviewed_evidence.sole["label"]
    assert_equal "SECOND01", output.source_identifiers.find_by!(source_instance: "999").external_id
    assert_no_difference(IMPORT_COUNTS) { seed }
    assert_equal "https://example.org/oak", output.reload.url
  end

  test "duplicate entries and competing DOI claims preserve all Zotero keys and allow later items to import" do
    other_paper = @items.first.deep_dup
    other_paper["key"] = "OTHERPAPER"
    other_paper["data"]["title"] = "A different proceedings paper"
    @items.insert(1, @items.first.merge("key" => "DUPLICATE"), other_paper)

    assert_difference(IMPORT_COUNTS, @items.size) { seed }
    records = outputs
    assert_equal "10.1234/oak", records.fetch("ARTICLE01").doi
    assert_nil records.fetch("DUPLICATE").doi
    assert_nil records.fetch("OTHERPAPER").doi
    assert_equal "A different proceedings paper", records.fetch("OTHERPAPER").title
    assert_no_difference(IMPORT_COUNTS) { seed }
    assert_equal records.transform_values(&:id), outputs.transform_values(&:id)
  end

  private

  def outputs
    SourceIdentifier.where(source_system: "zotero", source_instance: "123", record_type: "Output")
      .to_h { |identity| [ identity.external_id, identity.record ] }
  end

  def seed
    stubs = Faraday::Adapter::Test::Stubs.new do |stub|
      stub.get("/groups/#{@config.fetch(:group_id)}/items/top") { [ 200, { "Total-Results" => @items.size.to_s, "Last-Modified-Version" => "1" }, @items.to_json ] }
    end
    client = Zotero::Client.new(adapter: [ :test, stubs ])
    source = Imports::ZoteroLibrarySource.new(station: @station, **@config)
    Imports::ZoteroLibrary.new(source: source, client: client, archive: Imports::SourceArchive.new(directory: @directory)).call
  end
end
