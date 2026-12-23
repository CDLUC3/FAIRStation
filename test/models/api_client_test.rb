require "test_helper"

class ApiClientTest < ActiveSupport::TestCase
  setup do
    @client, @token = ApiClient.issue!(name: "RAMS", source_instance: "ucnature")
  end

  test "only the token digest is persisted and it cannot authenticate as the token" do
    assert_match(/\Afs_[A-Za-z0-9_-]{43}\z/, @token)
    assert_equal Digest::SHA256.hexdigest(@token), @client.reload.token_digest
    refute_includes @client.attributes.values, @token
    assert_equal @client, ApiClient.authenticate(@token)
    assert_nil ApiClient.authenticate(@client.token_digest)
    assert_nil ApiClient.authenticate(nil)
  end

  test "rotation preserves the installation and deactivated clients stay disabled" do
    replacement = @client.rotate_token!
    assert_nil ApiClient.authenticate(@token)
    assert_equal "ucnature", ApiClient.authenticate(replacement).source_instance
    @client.update!(active: false)
    assert_nil ApiClient.authenticate(replacement)
    assert_nil ApiClient.authenticate(@client.rotate_token!)
  end

  test "clients require a name and installation" do
    assert_raises(ActiveRecord::RecordInvalid) { ApiClient.issue!(name: " ", source_instance: "ucnature") }
    assert_raises(ActiveRecord::RecordInvalid) { ApiClient.issue!(name: "RAMS", source_instance: " ") }
  end

  test "an issued token cannot be reassigned to another installation" do
    assert_raises(ActiveRecord::ReadonlyAttributeError) { @client.update!(source_instance: "other") }
    assert_equal "ucnature", ApiClient.authenticate(@token).source_instance
  end

  test "one token resolves each reserve as it is imported" do
    client = ApiClient.authenticate(@token)
    first = station("27")
    assert_equal first, client.station_for!("27")
    assert_raises(ActiveRecord::RecordNotFound) { client.station_for!("40") }
    second = station("40")
    assert_equal second, client.station_for!("40")
    assert_equal first, client.station_for!("27")
  end

  test "identical reserve IDs resolve independently across RAMS installations" do
    other, = ApiClient.issue!(name: "Other RAMS", source_instance: "other")
    foreign = station("27", instance: "other")
    assert_raises(ActiveRecord::RecordNotFound) { @client.station_for!("27") }
    local = station("27")
    assert_equal local, @client.station_for!("27")
    assert_equal foreign, other.station_for!("27")
  end

  test "a non-RAMS identifier cannot authorize a station" do
    station("27", system: "other")
    assert_raises(ActiveRecord::RecordNotFound) { @client.station_for!("27") }
  end

  private

  def station(id, instance: "ucnature", system: "rams")
    station = Station.create!(name: "Station #{id}")
    station.source_identifiers.create!(source_system: system, source_instance: instance, external_id: id)
    station
  end
end
