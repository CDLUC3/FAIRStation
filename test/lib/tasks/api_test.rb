require "test_helper"
require "rake"

class ApiTasksTest < ActiveSupport::TestCase
  setup do
    @original = ENV.to_h.slice("NAME", "RESERVE_IDS", "CLIENT_ID")
    ENV["NAME"] = "UC Nature RAMS"
    @first = station(27)
    @second = station(40)
  end

  teardown do
    %w[NAME RESERVE_IDS CLIENT_ID].each { |key| ENV[key] = @original[key] }
  end

  test "issue once, change grants, rotate and deactivate" do
    token = issue("27, 40")
    client = ApiClient.authenticate(token)
    assert_equal [ @first, @second ], client.stations.order(:id).to_a
    ENV["CLIENT_ID"] = client.id.to_s
    ENV["RESERVE_IDS"] = "40"
    run_task("assign")
    assert_equal [ @second ], ApiClient.authenticate(token).stations.to_a
    verify_rotation_and_revocation(token)
  end

  test "empty, malformed and unmapped grants cannot create a client" do
    station(75, instance: "other")
    assert_no_difference("ApiClient.count") do
      [ nil, "", "27,", "27x", "27,75" ].each do |ids|
        assert_raises(SystemExit) { issue(ids) }
      end
    end
  end

  test "an invalid replacement leaves every previous grant intact" do
    client = ApiClient.authenticate(issue("27"))
    ENV["CLIENT_ID"] = client.id.to_s
    ENV["RESERVE_IDS"] = "40,999"
    assert_raises(SystemExit) { run_task("assign") }
    assert_equal [ @first ], client.reload.stations.to_a
  end

  private

  def station(id, instance: "ucnature")
    station = Station.create!(name: "Station #{id}")
    station.source_identifiers.create!(source_system: "rams", source_instance: instance, external_id: id.to_s)
    station
  end

  def verify_rotation_and_revocation(old_token)
    new_token = run_task("rotate").split.last
    assert_nil ApiClient.authenticate(old_token)
    assert_equal [ @second ], ApiClient.authenticate(new_token).stations.to_a
    run_task("deactivate")
    assert_nil ApiClient.authenticate(new_token)
  end

  def issue(ids)
    ENV["RESERVE_IDS"] = ids
    output = run_task("create")
    output.scan(/fs_[A-Za-z0-9_-]{43}/).sole
  end

  def run_task(name)
    capture_io do
      Rake.with_application do |rake|
        rake.define_task(Rake::Task, :environment)
        load Rails.root.join("lib/tasks/api.rake")
        rake["api:clients:#{name}"].invoke
      end
    end.first
  end
end
