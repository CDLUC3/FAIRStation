require "test_helper"

class ConfirmedExportTest < ActionDispatch::IntegrationTest
  setup do
    @station = Station.create!(name: "Quail Ridge")
    @station.source_identifiers.create!(source_system: "rams", source_instance: "ucnature", external_id: "27")
    @grants = Rails.configuration.x.pilot_reviewers
    @credentials = Rails.configuration.x.zotero_exports
    @adapter = Faraday.default_adapter
    @stubs = Faraday::Adapter::Test::Stubs.new
    Faraday.default_adapter = [ :test, @stubs ]
    Rails.configuration.x.pilot_reviewers = { manager: { password_sha256: Digest::SHA256.hexdigest("secret"), station_ids: [ @station.id ] } }
    Rails.configuration.x.zotero_exports = { quail_ridge: { group_id: "323576", api_key: "test-key" } }
  end

  teardown do
    Faraday.default_adapter = @adapter
    Rails.configuration.x.pilot_reviewers = @grants
    Rails.configuration.x.zotero_exports = @credentials
  end

  test "discovery through manager confirmation recovers a lost Zotero response with one write" do
    match = discover
    library([])
    created = nil
    writes = 0
    @stubs.post("/groups/323576/items") do |request|
      assert_equal "7", request.request_headers["If-Unmodified-Since-Version"]
      assert_equal "test-key", request.request_headers["Zotero-API-Key"]
      writes += 1
      item = JSON.parse(request.body).sole
      created = { key: item.fetch("key"), data: item }
      raise Faraday::TimeoutError
    end
    confirm(match)
    export = match.reload.zotero_export
    assert_equal [ "confirmed", "failed" ], [ match.review_status, export.status ]
    assert_includes created.fetch(:data).fetch("extra"), export.token
    library([ created ])
    2.times { Exports::DeliverZotero.new(export).call }
    assert_equal "delivered", export.reload.status
    assert_equal 1, writes
    assert_equal export.item_key, match.output.source_identifiers.find_by!(source_system: "zotero").external_id
  end

  test "records a successful Zotero create response and its group identity" do
    match = discover
    library([])
    @stubs.post("/groups/323576/items") do |request|
      key = JSON.parse(request.body).sole.fetch("key")
      [ 200, {}, { successful: { "0" => { key: } } }.to_json ]
    end
    confirm(match)
    export = match.reload.zotero_export
    assert_equal "delivered", export.status
    assert_equal export.item_key, match.output.source_identifiers.find_by!(source_instance: "323576").external_id
  end

  test "matching first then importing the same DOI and title links the seeded item without a write" do
    match = discover
    data = { "itemType" => "dataset", "title" => match.output.title, "DOI" => match.output.doi }
    assert_no_difference("Output.count") do
      assert_equal match.output, Imports::ZoteroOutputs.new("323576").import({ "key" => "SEED2345", "data" => data }, retrieved_at: Time.current)
    end
    confirm(match)
    assert_equal "delivered", match.reload.zotero_export.status
  end

  test "conflicting DOI claims leave the review confirmed and export failed" do
    match = discover
    library([ { key: "ABCD2345", data: { title: "Distinct title", DOI: match.output.doi } } ])
    confirm(match)
    assert_match(/Conflicting/, match.reload.zotero_export.last_error)
    assert_equal "confirmed", match.review_status
  end

  private

  def discover
    doi = "10.1234/quail"
    fields = { state: "findable", doi:, titles: [ { title: "Quail Ridge vegetation in Napa" } ], descriptions: [] }
    @stubs.get("/dois") { [ 200, {}, { meta: { total: 1 }, data: [ { id: doi, attributes: fields } ] }.to_json ] }
    Matching::SaveStationLeads.new(station: @station, client: DataCite::Client.new, context: [ "Napa" ],
      resolver: Matching::DataCiteOutputResolver).call
    @station.candidate_matches.sole
  end

  def confirm(match)
    headers = { "Authorization" => ActionController::HttpAuthentication::Basic.encode_credentials("manager", "secret") }
    get station_candidate_reviews_path(@station), headers: headers
    assert_response :success
    token = css_select("input[name=snapshot]").sole["value"]
    patch station_candidate_review_path(@station, match), headers:, params: { decision: "confirm", snapshot: token }
    assert_response :see_other
  end

  def library(items)
    @stubs.get("/groups/323576/items/top") { [ 200, { "Total-Results" => items.size.to_s, "Last-Modified-Version" => "7" }, items.to_json ] }
  end
end
