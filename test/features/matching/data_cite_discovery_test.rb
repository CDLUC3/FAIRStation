require "test_helper"

class Matching::DataCiteDiscoveryTest < ActiveSupport::TestCase
  test "combines a DataCite description and existing OpenAlex evidence and rejects a truncated response" do
    station = Station.create!(name: "Quail Ridge")
    output = Output.create!(kind: "dataset", doi: "10.1234/birds")
    previous = { "source_system" => "openalex", "signals" => [ { "weight" => 5 } ] }
    match = station.candidate_matches.create!(output:, score: 5, evidence: previous)
    row = { id: output.doi, attributes: { doi: output.doi, state: "findable", titles: [ { title: "Birds" } ],
      descriptions: [ { description: "Napa survey at Quail Ridge" } ] } }
    stubs = Faraday::Adapter::Test::Stubs.new
    [ 1, 1, 2 ].each do |total|
      stubs.get("/dois") do |request|
        assert_equal '"Quail Ridge"', request.params["query"]
        [ 200, {}, { meta: { total: }, data: [ row ] }.to_json ]
      end
    end
    save = Matching::SaveStationLeads.new(station:, client: DataCite::Client.new(adapter: [ :test, stubs ]),
      resolver: Matching::DataCiteOutputResolver, context: [ "Napa" ])
    2.times { assert_equal 1, save.call.refreshed }
    sources = match.reload.evidence.fetch("sources")
    assert_equal previous, sources.fetch("openalex")
    assert_equal [ "description" ], sources.fetch("datacite").fetch("signals").pluck("field").uniq
    assert_equal output.doi, output.source_identifiers.sole.external_id
    assert_equal match, station.candidate_matches.sole
    before = match.attributes
    assert_raises(DataCite::Client::Error) { save.call }
    assert_equal before, match.reload.attributes
  end
end
