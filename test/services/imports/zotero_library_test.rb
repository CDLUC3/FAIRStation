require "test_helper"

class ZoteroLibraryTest < ActiveSupport::TestCase
  setup do
    @items = JSON.parse(file_fixture("zotero_items.json").read)
    @station = Station.create!(name: "First reserve")
    @config = { group_id: "123", evidence_label: "In the first library", trusted: true }
    @directory = Dir.mktmpdir
  end

  teardown { FileUtils.remove_entry(@directory) }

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

  test "maps bibliography and records the confirmed station evidence for every output" do
    seed
    records = outputs
    assert_equal %w[article preprint dissertation report book other], @items.map { |item| records.fetch(item.fetch("key")).kind }
    article = records.fetch("ARTICLE01")
    assert_equal [ "Oak habitat", "10.1234/oak", "https://example.org/oak" ], [ article.title, article.doi, article.url ]
    assert_equal [ Date.new(2022, 5, 9), nil, nil, nil, Date.new(2024, 2, 29), nil ],
      @items.map { |item| records.fetch(item.fetch("key")).published_on }
    evidence = [ { "signal" => "zotero_seed", "label" => "In the first library", "strength" => 1.0 } ]
    records.each_value do |output|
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
    assert_difference({ "Output.count" => 0, "SourceIdentifier.count" => 1, "CandidateMatch.count" => 1 }) { seed }
    assert_equal %w[confirmed pending], output.candidate_matches.order(:id).pluck(:review_status)
    assert_nil @station.candidate_matches.sole.reviewed_evidence
    assert_equal "SECOND01", output.source_identifiers.find_by!(source_instance: "999").external_id
    @items.first["data"]["url"] = "https://example.org/another-version"
    assert_raises(Imports::Error) { seed }
    assert_equal "https://example.org/oak", output.reload.url
  end

  test "an unfamiliar duplicate DOI within a library requires review" do
    @items = [ @items.first, @items.first.merge("key" => "UNREVIEWED") ]
    assert_no_difference([ "Output.count", "SourceIdentifier.count", "CandidateMatch.count" ]) do
      assert_raises(Imports::Error) { seed }
    end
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
