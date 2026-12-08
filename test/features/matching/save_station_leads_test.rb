require "test_helper"

class Matching::SaveStationLeadsTest < ActiveSupport::TestCase
  setup do
    @station = Station.create!(name: "Quail Ridge Reserve", short_name: "Quail")
    @stubs = Faraday::Adapter::Test::Stubs.new
    @client = OpenAlex::Client.new(adapter: [ :test, @stubs ])
  end

  test "skips hits without independent context or with an exclusion" do
    stub_search([ work("W1", title: "Quail Ridge study"), work("W2", title: "Quail Ridge golf in Napa"),
      work("W3", title: "Vegetation study in Napa") ])

    result = assert_no_difference([ "Output.count", "CandidateMatch.count" ]) { save_leads }
    assert_equal [ 0, 0, 3, 3, 3 ], result.deconstruct
  end

  test "saves one pending match for hits with the same normalized DOI" do
    stub_search([ work("W1", doi: "  HTTPS://DX.DOI.ORG/10.1234/NEW  "), work("W2", doi: "10.1234/new") ])

    result = assert_difference([ "Output.count", "CandidateMatch.count" ], 1) { save_leads }
    assert_equal [ 1, 0, 1, 2, 2 ], result.deconstruct
    assert_equal "pending", @station.candidate_matches.sole.review_status
  end

  test "refreshes evidence on a pending OpenAlex match" do
    stub_search([ work("W4") ])
    save_leads
    stub_search([ work("W4", title: "Quail Ridge survey in Napa (revised)") ])

    travel_to(Time.utc(2026, 11, 30, 12)) do
      assert_no_difference([ "Output.count", "CandidateMatch.count", "SourceIdentifier.count" ]) do
        assert_equal 1, save_leads.refreshed
      end
    end
    assert_evidence(@station.candidate_matches.sole)
  end

  test "opens a local match for an output already reviewed at another reserve" do
    other = known_match(Station.create!(name: "Other Reserve"), "10.1234/shared", status: "confirmed")
    before = other.attributes
    stub_search([ work("W1", doi: "10.1234/shared") ])

    assert_no_difference("Output.count") { assert_equal 1, save_leads.created }
    assert_equal "pending", @station.candidate_matches.find_by!(output: other.output).review_status
    assert_equal before, other.reload.attributes
  end

  test "preserves existing Zotero matches at the station" do
    matches = %w[confirmed pending].map { |status| known_match(@station, "10.1234/#{status}", status:) }
    before = matches.map(&:attributes)
    stub_search([ work("W1", doi: "10.1234/confirmed"), work("W2", doi: "10.1234/pending") ])

    assert_equal 2, save_leads.skipped
    assert_equal before, matches.map { |match| match.reload.attributes }
  end

  test "preserves confirmed and rejected leads and their snapshots on rerun" do
    hits = [ work("W1"), work("W2") ]
    stub_search(hits)
    stub_search(hits.map { |hit| hit.merge(display_name: "Quail Ridge follow-up in Napa") })
    save_leads
    matches = @station.candidate_matches.order(:id).to_a
    matches.zip(%w[confirmed rejected]).each do |match, status|
      match.record_review!(status:, score: 0.5, evidence: { "signal" => "Checked notes" }, note: "Station review")
    end

    before = matches.map(&:attributes)
    assert_equal [ 0, 0, 2, 2, 2 ], save_leads.deconstruct
    assert_equal before, matches.map { |match| match.reload.attributes }
  end

  test "skips an OpenAlex identity whose DOI is owned by a different output" do
    Output.create!(kind: "article", doi: "10.1234/conflict")
    stub_search([ work("W1") ])
    stub_search([ work("W1", doi: "10.1234/conflict") ])

    assert_equal 1, save_leads.created
    assert_equal [ 0, 0, 1, 1, 1 ], save_leads.deconstruct
    assert_nil @station.candidate_matches.sole.output.doi
  end

  test "writes nothing on an incomplete OpenAlex response" do
    stub_search([ work("W1") ], meta: { count: 2 })

    assert_no_difference([ "Output.count", "CandidateMatch.count", "SourceIdentifier.count" ]) do
      assert_raises(OpenAlex::Client::Error) { save_leads }
    end
  end

  private

  def assert_evidence(lead)
    assert_equal [ "pending", 4 ], [ lead.review_status, lead.score ]
    assert_equal [ "openalex", "api.openalex.org", "W4", "Quail Ridge", 2024 ],
      lead.evidence.values_at("source_system", "source_instance", "source_id", "search_name", "publication_year")
    assert_equal "2026-11-30T12:00:00Z", lead.evidence.fetch("retrieved_at")
    assert_equal [
      { "signal" => "station_name", "field" => "title", "term" => "Quail Ridge", "excerpt" => "Quail Ridge survey in Napa (revised)" },
      { "signal" => "context", "field" => "title", "term" => "Napa", "excerpt" => "Quail Ridge survey in Napa (revised)" }
    ], lead.evidence.fetch("signals")
  end

  def known_match(station, doi, status:)
    output = Output.create!(kind: "article", doi:)
    evidence = [ { signal: "zotero_seed" } ]
    match = station.candidate_matches.create!(output:, score: 1, evidence:)
    match.record_review!(status:, score: 1, evidence:) if status == "confirmed"
    match
  end

  def save_leads
    Matching::SaveStationLeads.new(station: @station, client: @client, context: [ "Napa" ],
      exclusions: [ "golf" ], search_name: "Quail Ridge").call
  end

  def work(id, doi: nil, title: "Quail Ridge in Napa")
    { id:, doi:, display_name: title, publication_year: 2024 }
  end

  def stub_search(works, meta: { count: works.size })
    @stubs.get("/works?search.title_and_abstract=%22Quail+Ridge%22") do
      [ 200, {}, { meta:, results: works }.to_json ]
    end
  end
end
