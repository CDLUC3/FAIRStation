require "test_helper"

class Matching::SaveStationLeadsTest < ActiveSupport::TestCase
  setup do
    @station = Station.create!(name: "Quail Ridge Reserve", short_name: "Quail")
    @stubs = Faraday::Adapter::Test::Stubs.new
    @client = OpenAlex::Client.new(adapter: [ :test, @stubs ])
  end

  test "saves only strong leads and refreshes the pending evidence on a second run after the seed" do
    seeded = known_match(@station, "10.1234/seeded", status: "confirmed")
    other = known_match(Station.create!(name: "Other Reserve"), "10.1234/shared", status: "confirmed")
    pending_import = known_match(@station, "10.1234/imported", status: "pending")
    before = [ seeded.attributes, other.attributes, pending_import.attributes ]
    stub_search(pilot_hits)
    stub_search(pilot_hits(title: "Quail Ridge survey in Napa (revised)"))

    first = assert_difference({ "Output.count" => 1, "CandidateMatch.count" => 2 }) { save_leads }
    assert_equal [ 2, 0, 6, 8, 8 ], first.deconstruct
    assert_equal "pending", @station.candidate_matches.find_by!(output: other.output).review_status
    lead = @station.candidate_matches.find_by!(output: Output.find_by!(doi: "10.1234/new"))

    second = assert_no_difference([ "Output.count", "CandidateMatch.count", "SourceIdentifier.count" ]) { travel_to(Time.utc(2026, 11, 30, 12)) { save_leads } }
    assert_equal [ 0, 2, 6, 8, 8 ], second.deconstruct
    assert_evidence(lead.reload)
    assert_equal before, [ seeded.reload.attributes, other.reload.attributes, pending_import.reload.attributes ]
  end

  test "reuses a DOI-less work by OpenAlex identity, including when a DOI appears later" do
    stub_search([ work("https://openalex.org/W1") ])
    stub_search([ work("W1", doi: "https://doi.org/10.1234/LATER") ])
    stub_search([ work("W1") ])

    assert_equal 1, save_leads.created
    output = @station.candidate_matches.sole.output
    assert_nil output.doi
    assert_equal [ "openalex", "api.openalex.org", "W1" ],
      output.source_identifiers.sole.values_at(:source_system, :source_instance, :external_id)
    2.times { assert_equal 1, save_leads.refreshed }
    assert_equal output, @station.candidate_matches.sole.output
    assert_equal "10.1234/later", output.reload.doi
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
    assert_equal [ "pending", 5 ], [ lead.review_status, lead.score ]
    assert_equal [ "openalex", "api.openalex.org", "W4", "Quail Ridge", 2024 ],
      lead.evidence.values_at("source_system", "source_instance", "source_id", "search_name", "publication_year")
    assert_equal "2026-11-30T12:00:00Z", lead.evidence.fetch("retrieved_at")
    assert_equal [
      { "signal" => "station_name", "field" => "title", "term" => "Quail Ridge", "excerpt" => "Quail Ridge survey in Napa (revised)", "weight" => 3 },
      { "signal" => "context", "field" => "title", "term" => "Napa", "excerpt" => "Quail Ridge survey in Napa (revised)", "weight" => 2 }
    ], lead.evidence.fetch("signals")
  end

  def pilot_hits(title: "Quail Ridge survey in Napa")
    [
      work("W1", doi: "https://doi.org/10.1234/SEEDED"), work("W2", doi: "10.1234/shared"),
      work("W3", doi: "10.1234/imported"), work("W4", doi: "  HTTPS://DX.DOI.ORG/10.1234/NEW  ", title:),
      work("W5", doi: "10.1234/new", title: "Zoology at Quail Ridge in Napa"),
      work("W6", title: "Quail Ridge study"), work("W7", title: "Quail Ridge golf in Napa"),
      work("W8", title: "Vegetation study in Napa")
    ]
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
