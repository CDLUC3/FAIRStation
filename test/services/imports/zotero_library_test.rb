require "test_helper"

class ZoteroLibraryTestCase < ActiveSupport::TestCase
  setup do
    @items = JSON.parse(file_fixture("zotero_items.json").read)
    @station = Station.create!(name: "Quail Ridge Reserve")
    @station.source_identifiers.create!(**SourceConnection.load(:ucnature).source, external_id: "27")
    @config = Rails.application.config_for(:zotero_libraries).fetch(:quail_ridge).except(:station)
    @directory = Dir.mktmpdir
  end

  teardown { FileUtils.remove_entry(@directory) }

  private

  def outputs
    SourceIdentifier.where(source_system: "zotero", source_instance: "323576", record_type: "Output")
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

class ZoteroLibraryTest < ZoteroLibraryTestCase
  test "seeds each item once and archives its complete source page" do
    counts = [ "Output.count", "SourceIdentifier.count", "CandidateMatch.count" ]
    retrieved_at = Time.utc(2026, 11, 30, 10)
    travel_to retrieved_at do
      assert_difference(counts, @items.size) do
        result = seed
        assert_equal @items.size, result[:processed]
        assert_equal [ @items ], JSON.parse(File.read(result[:archive])).fetch("pages")
      end
    end
    assert_equal [ retrieved_at ], outputs.values.map(&:retrieved_at).uniq

    original = outputs.transform_values(&:id)
    @items.first.fetch("data")["title"] = "Revised habitat survey"
    refreshed_at = retrieved_at + 1.hour
    travel_to(refreshed_at) { assert_no_difference(counts) { seed } }
    assert_equal original, outputs.transform_values(&:id)
    assert_equal "Revised habitat survey", outputs.fetch("ARTICLE01").title
    assert_equal [ refreshed_at ], outputs.values.map(&:retrieved_at).uniq
  end

  test "trusted reimports preserve human decisions and their project associations" do
    @items = @items.first(2)
    seed
    activity = ResearchActivity.create!(stations: [ @station ])
    reviewed_at = Time.utc(2026, 11, 30, 11)
    reviewed_evidence = [ "Checked station records" ]
    matches = @station.candidate_matches.order(:id).to_a

    matches.zip(%w[rejected confirmed]).each do |match, status|
      match.update!(research_activity: activity)
      travel_to reviewed_at do
        match.record_review!(status: status, score: 0.5, evidence: reviewed_evidence, note: "Reviewed by station staff")
      end
    end

    travel_to(reviewed_at + 1.hour) { seed }
    matches.zip(%w[rejected confirmed]).each do |match, status|
      match.reload
      assert_equal [ status, activity, 0.5, reviewed_evidence, "Reviewed by station staff", reviewed_at ],
        [ match.review_status, match.research_activity, match.reviewed_score, match.reviewed_evidence, match.review_note, match.reviewed_at ]
    end
  end

  test "records the confirmed station evidence for every output" do
    seed
    evidence = [ { "signal" => "zotero_seed", "label" => "In Quail Ridge Zotero library", "strength" => 1.0 } ]
    outputs.each_value do |output|
      match = output.candidate_matches.sole
      assert_equal [ @station, nil, "confirmed", 1.0, evidence, 1.0, evidence ],
        [ match.station, match.research_activity, match.review_status, match.score, match.evidence, match.reviewed_score, match.reviewed_evidence ]
    end
  end

  test "another library can independently track the same work pending review" do
    @items = [ @items.first ]
    seed
    output = outputs.fetch("ARTICLE01")
    @config = { group_id: "999", evidence_label: "In the second library" }
    @station = Station.create!(name: "Second reserve")
    @items.first["key"] = "SECOND01"
    @items.first["data"]["url"] = "https://example.org/another-version"
    assert_difference({ "Output.count" => 0, "SourceIdentifier.count" => 1, "CandidateMatch.count" => 1 }) { seed }
    assert_equal %w[confirmed pending], output.candidate_matches.order(:id).pluck(:review_status)
    assert_nil @station.candidate_matches.sole.reviewed_evidence
    assert_equal "SECOND01", output.source_identifiers.find_by!(source_instance: "999").external_id
    assert_no_difference([ "Output.count", "SourceIdentifier.count", "CandidateMatch.count" ]) { seed }
    assert_equal "https://example.org/oak", output.reload.url
  end

  test "duplicate entries and competing DOI claims preserve all Zotero keys and allow later items to import" do
    other_paper = @items.first.deep_dup
    other_paper["key"] = "OTHERPAPER"
    other_paper["data"]["title"] = "A different proceedings paper"
    @items.insert(1, @items.first.merge("key" => "DUPLICATE"), other_paper)
    counts = [ "Output.count", "SourceIdentifier.count", "CandidateMatch.count" ]

    assert_difference(counts, @items.size) { seed }
    records = outputs
    assert_equal "10.1234/oak", records.fetch("ARTICLE01").doi
    assert_nil records.fetch("DUPLICATE").doi
    assert_nil records.fetch("OTHERPAPER").doi
    assert_equal "A different proceedings paper", records.fetch("OTHERPAPER").title
    assert_no_difference(counts) { seed }
    assert_equal records.transform_values(&:id), outputs.transform_values(&:id)
  end
end

class ZoteroLibraryCuratedDuplicatesTest < ZoteroLibraryTestCase
  test "the curated pair shares a preprint and confirmed match in either source order" do
    @items = duplicate_pair
    retrieved_at = Time.utc(2026, 11, 30, 10)
    travel_to retrieved_at do
      assert_difference({ "Output.count" => 1, "CandidateMatch.count" => 1, "SourceIdentifier.count" => 2 }) { seed }
    end
    output = outputs.fetch("2JU2KX23")
    assert_equal output, outputs.fetch("2LIN27AR")
    assert_equal [ "preprint", "10.1101/2022.06.15.496337", "confirmed" ], [ output.kind, output.doi, output.candidate_matches.sole.review_status ]
    assert_equal retrieved_at, output.retrieved_at
    @items.reverse!
    refreshed_at = retrieved_at + 1.hour
    travel_to(refreshed_at) { assert_no_difference([ "Output.count", "CandidateMatch.count", "SourceIdentifier.count" ]) { seed } }
    assert_equal [ output.id ], outputs.values.map(&:id).uniq
    assert_equal refreshed_at, output.reload.retrieved_at
  end

  test "consolidates previously imported separate outputs and preserves both identifiers" do
    @items = duplicate_pair
    @items.first.fetch("data")["DOI"] = "DOI: https://doi.org/10.1101/2022.06.15.496337"
    previous = @items.map do |item|
      output = Output.create!(kind: "other")
      output.source_identifiers.create!(source_system: "zotero", source_instance: "323576", external_id: item.fetch("key"))
    end
    previous.first.record.update!(doi: "10.1101/2022.06.15.496337")
    assert_difference({ "Output.count" => -1, "CandidateMatch.count" => 1, "SourceIdentifier.count" => 0 }) { seed }
    assert_equal [ previous.last.record_id ], previous.map { |identity| identity.reload.record_id }.uniq
    assert_equal "10.1101/2022.06.15.496337", previous.last.record.doi
  end

  private

  def duplicate_pair
    [ [ "2LIN27AR", "report" ], [ "2JU2KX23", "preprint" ] ].map do |key, type|
      { "key" => key, "data" => { "itemType" => type, "DOI" => "10.1101/2022.06.15.496337" } }
    end
  end
end
