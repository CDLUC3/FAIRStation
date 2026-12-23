require "test_helper"

class Matching::ReviewQueueTest < ActiveSupport::TestCase
  setup { @station = Station.create!(name: "Glass Fen") }

  test "shows only pending candidates above or at the cutoff in a stable order" do
    candidate(0.39)
    first = candidate(0.40)
    second = candidate(0.40)
    strong = candidate(0.70)
    %w[confirmed rejected].each do |status|
      candidate(0.90).record_review!(status:, score: 0.90, evidence: [ "Reviewed" ])
    end
    queue = Matching::ReviewQueue.for(@station)
    assert_equal [ strong, first, second ], queue.to_a
    assert_equal %w[high review review], queue.map { |match| Matching::ReviewQueue.confidence(match) }
  end

  test "one reserve's library does not hide the same output at another reserve" do
    local = candidate(0.40)
    local.output.update!(title: "Oak habitat", doi: "10.1234/oak")
    station = Station.create!(name: "Lassen")
    import_library(station)
    other = station.candidate_matches.sole
    assert_equal local.output, other.output
    assert_equal "confirmed", other.review_status
    assert_empty Matching::ReviewQueue.for(station)
    assert_equal [ local ], Matching::ReviewQueue.for(@station).to_a
    assert_equal 1.0, Matching::ScoreMatch.calculate(other.match_evidence)
  end

  test "list membership is independent of the provider" do
    work = candidate(0.40)
    work.match_evidence.create!(pathway: "station", source_system: "zotero", source_instance: "123",
      external_id: "A", retrieved_at: Time.current, signals: { matched_queries: [ "station_name" ] })
    assert_equal [ work ], Matching::ReviewQueue.for(@station).to_a
    assert_equal 0.40, Matching::ScoreMatch.calculate(work.match_evidence.reload)

    list = Imports::PublicationList.new(station: @station, source_system: "wordpress", source_instance: "example.org", label: "Publications")
    list.record!(output: work.output, external_id: "42", retrieved_at: Time.current)
    assert_equal "confirmed", work.reload.review_status
    assert_equal 1.0, Matching::ScoreMatch.calculate(work.match_evidence.reload)
    assert_empty Matching::ReviewQueue.for(@station)
  end

  private

  def import_library(station)
    source = Imports::ZoteroLibrarySource.new(station:, group_id: "123", evidence_label: "In the Lassen library")
    item = { "key" => "OAK", "data" => { "itemType" => "journalArticle", "title" => "<i>Oak</i> habitat", "DOI" => "10.1234/oak" } }
    stubs = Faraday::Adapter::Test::Stubs.new do |stub|
      stub.get("/groups/123/items/top") { [ 200, { "Total-Results" => "1", "Last-Modified-Version" => "1" }, [ item ].to_json ] }
    end
    client = Zotero::Client.new(adapter: [ :test, stubs ])
    Dir.mktmpdir { |dir| Imports::ZoteroLibrary.new(source:, client:, archive: Imports::SourceArchive.new(directory: dir)).call }
  end

  def candidate(score)
    @station.candidate_matches.create!(output: Output.create!(kind: "article"), score:)
  end
end
