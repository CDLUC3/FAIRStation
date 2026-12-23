require "test_helper"

class ApiClientTest < ActiveSupport::TestCase
  setup do
    @station = Station.create!(name: "Quail Ridge")
    @client, @token = ApiClient.issue!(name: "RAMS", stations: [ @station ])
  end

  test "only the token digest is persisted and it cannot authenticate as the token" do
    assert_match(/\Afs_[A-Za-z0-9_-]{43}\z/, @token)
    assert_equal Digest::SHA256.hexdigest(@token), @client.reload.token_digest
    refute_includes @client.attributes.values, @token
    assert_equal @client, ApiClient.authenticate(@token)
    assert_nil ApiClient.authenticate(@client.token_digest)
    assert_nil ApiClient.authenticate(nil)
  end

  test "rotation preserves grants and deactivated clients stay disabled" do
    replacement = @client.rotate_token!
    assert_nil ApiClient.authenticate(@token)
    assert_equal [ @station ], ApiClient.authenticate(replacement).stations.to_a
    @client.update!(active: false)
    assert_nil ApiClient.authenticate(replacement)
    assert_nil ApiClient.authenticate(@client.rotate_token!)
  end

  test "clients require a name and explicit grants at creation" do
    assert_raises(ActiveRecord::RecordInvalid) { ApiClient.issue!(name: " ", stations: [ @station ]) }
    assert_raises(ActiveRecord::RecordInvalid) { ApiClient.issue!(name: "RAMS", stations: []) }
  end

  test "the reserve ID must match both the installation and a current grant" do
    source = Imports::SourceConnection.load(:ucnature).source
    @station.source_identifiers.create!(**source, external_id: "27")
    assert_equal @station, @client.station_for!(source, "27")
    assert_raises(ActiveRecord::RecordNotFound) { @client.station_for!(source.merge(source_instance: "other"), "27") }
    @client.stations.clear
    assert_raises(ActiveRecord::RecordNotFound) { @client.station_for!(source, "27") }
  end

  test "station grants are unique even for bulk writes" do
    grant = { api_client_id: @client.id, station_id: @station.id }
    refute ApiClientStation.new(grant).valid?
    assert_raises(ActiveRecord::RecordNotUnique) { ApiClientStation.insert_all!([ grant ]) }
  end
end
