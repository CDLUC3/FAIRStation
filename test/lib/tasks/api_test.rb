require "test_helper"
require "rake"

class ApiTasksTest < ActiveSupport::TestCase
  setup do
    @original = ENV.to_h.slice("NAME", "CONNECTION", "CLIENT_ID")
    ENV["NAME"] = "UC Nature RAMS"
    ENV["CONNECTION"] = "ucnature"
  end

  teardown do
    %w[NAME CONNECTION CLIENT_ID].each { |key| ENV[key] = @original[key] }
  end

  test "issue once for a configured installation, rotate and deactivate" do
    token = run_task("create").scan(/fs_[A-Za-z0-9_-]{43}/).sole
    client = ApiClient.authenticate(token)
    assert_equal Imports::SourceConnection.load(:ucnature).source, client.source
    ENV["CLIENT_ID"] = client.id.to_s
    replacement = run_task("rotate").split.last
    assert_nil ApiClient.authenticate(token)
    assert_equal client.source, ApiClient.authenticate(replacement).source
    run_task("deactivate")
    assert_nil ApiClient.authenticate(replacement)
  end

  test "missing and unknown connections cannot create a client" do
    assert_no_difference("ApiClient.count") do
      [ nil, "", "unknown" ].each do |connection|
        ENV["CONNECTION"] = connection
        assert_raises(SystemExit) { run_task("create") }
      end
    end
  end

  private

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
