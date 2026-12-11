require "test_helper"
require_relative "../../../support/rams_import"

class Imports::Rams::ImportScopeTest < ActiveSupport::TestCase
  include RamsImport

  test "empty projects and missing selected reserves stop before any writes" do
    @rows["projects"] = []
    assert_raises(Rams::Error) { sync }
    assert_empty ResearchActivity.all
    @rows["reserves"] = [ { "id" => 3, "name" => "Other reserve" } ]
    assert_raises(Rams::Error) { sync }
    assert_equal 1, @client.requests.count { |resource, _| resource == "projects/27" }
  end

  test "discovers metadata and excludes other reserves and their memberships" do
    @rows["reserves"].first["name"] = "Updated source name"
    @rows["reserves"] << { "id" => 3, "name" => "Other reserve" }
    foreign = @rows["team_memberships"].first.deep_dup
    foreign["id"] = 900
    foreign["project"]["id"] = 900
    foreign["user"] = { "id" => 900, "full_name" => "Outside selection", "orcid" => nil }
    @rows["team_memberships"] << foreign
    sync
    assert_equal 1, Station.count
    assert_equal 1, Person.count
    assert_equal 9, ActivityPerson.count
    assert_equal "Quail Ridge Reserve", @station.reload.name
  end

  test "imports another reserve using the same adapter and discovered station metadata" do
    @adapter = Imports::Rams::Adapter.new(connection: @connection, reserve_id: 3)
    @rows["reserves"].first.merge!("id" => 3, "name" => "Another reserve", "short_name" => "Another")
    @rows["projects"].each { |row| row["reserve"] = { "id" => 3, "name" => "Another reserve" } }
    %w[visits fundings].each { |resource| @rows[resource].each { |row| row["reserve"]["id"] = 3 } }
    sync
    station = SourceIdentifier.find_by!(**@connection.source, record_type: "Station", external_id: "3").record
    assert_equal "Another reserve", station.name
    assert_equal "Another", station.short_name
    assert_equal [ station ], ResearchActivity.first.stations.to_a
    assert_equal 2, Station.count
  end

  test "visit-linked projects can have no assigned reserve or belong elsewhere" do
    @rows["projects"][0]["reserve"] = nil
    @rows["projects"][1]["reserve"] = { "id" => 900 }
    @rows["projects"] << @rows["projects"].last.merge("id" => 999)
    sync
    assert_equal 8, ResearchActivity.count
    assert_equal [ @station.id ], ActivityStation.distinct.pluck(:station_id)
    assert_not SourceIdentifier.exists?(record_type: "ResearchActivity", external_id: "999")
  end

  test "a project detail 404 preserves earlier records and reports the partial pull" do
    previous = sync
    @rows["projects"].shift
    @rows["projects"].first["title"] = "Updated accessible project"
    @rows["visits"] << @rows["visits"].first.merge("id" => 900)
    result = sync

    assert_equal({ pulled: 7, total: 8, http_404_ids: [ 27 ] }, result.fetch(:counts).fetch("projects"))
    assert_equal 7, result.fetch(:imported).fetch("ResearchActivity")
    assert_equal 8, ResearchActivity.count
    assert ResearchActivity.exists?(title: "Updated accessible project")
    omitted = SourceIdentifier.find_by!(record_type: "ResearchActivity", external_id: "27")
    assert_equal previous.fetch(:import_run_id), omitted.import_run_id
    assert_equal [ @station ], omitted.record.stations.to_a
    assert_equal previous.fetch(:import_run_id), team_membership.source_identifiers.sole.import_run_id
    receipt = ImportRun.find(result.fetch(:import_run_id))
    metadata = JSON.parse(File.read(receipt.metadata_path))
    assert_equal [ 27 ], metadata.fetch("project_detail_http_404_ids")
    assert_equal @rows["visits"], JSON.parse(File.read(receipt.snapshot_path)).fetch("visits").fetch("data")
  end

  test "out of scope visits stop before fetching projects" do
    @rows["visits"].first["reserve"]["id"] = 3
    assert_raises(Rams::Error) { sync }
    assert_not @client.requests.any? { |resource, _| resource.start_with?("projects/") }
    assert_empty ResearchActivity.all
  end

  test "a shared project keeps both station links across repeated syncs" do
    sync
    @adapter = Imports::Rams::Adapter.new(connection: @connection, reserve_id: 3)
    @rows["reserves"] << @rows["reserves"].first.merge("id" => 3, "name" => "Second station")
    @rows["visits"].each { |row| row["reserve"]["id"] = 3 }
    @rows["fundings"] = []
    2.times { sync }
    assert_equal 8, ResearchActivity.count
    assert_equal 2, Station.count
    assert_equal 16, ActivityStation.count
    assert_equal 1, Person.count
    assert_equal 9, ActivityPerson.count
  end

  test "a station with no visits completes an empty sync" do
    @rows["visits"] = []
    result = sync
    assert_empty ResearchActivity.all
    assert_equal 0, result.fetch(:imported).fetch("ResearchActivity")
    assert_equal 1, ImportRun.count
  end
end
