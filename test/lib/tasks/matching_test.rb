require "test_helper"
require "rake"

class MatchingTasksTest < ActiveSupport::TestCase
  class StationClient < OpenAlex::Client
    def search_station_name(name)
      [ { id: "W1", title: "Moss at #{name}", kind: "article" } ]
    end
  end

  setup do
    @station = Station.create!(name: "Glass Fen")
    @id = @station.id.to_s
  end

  test "discovery rejects missing, invalid or extra arguments" do
    [ [], [ "0" ], [ "2x" ], [ @id, "2" ] ].each do |args|
      _, error = capture_io { assert_raises(SystemExit) { run_task("discover", *args) } }
      assert_equal "Usage: bin/rails 'matching:discover[station_id]'\n", error
    end
  end

  test "discovery prints the summary and saves a station with no activity data" do
    output, error = discover
    assert_empty error
    assert_equal [ @station.id, 1, 1, [] ], JSON.parse(output).values_at("station_id", "hits", "saved", "failures")
    assert_equal "Moss at Glass Fen", @station.candidate_matches.sole.output.title
  end

  test "discovery prints the summary before exiting nonzero on failure" do
    client = Class.new(StationClient) do
      def search_station_name(_name) = raise(OpenAlex::Client::Error, "OpenAlex unavailable")
    end
    output, error = stub_const(OpenAlex, :Client, client) do
      capture_io { refute assert_raises(SystemExit) { run_task("discover", @id) }.success? }
    end
    assert_equal "provider_error", JSON.parse(output).fetch("failures").sole.fetch("reason")
    assert_match(/failed/, error)
  end

  test "conflicts lists only unresolved claims at the selected station" do
    claim = { pathway: "station", source_system: "openalex", source_instance: "api.openalex.org",
      external_id: "W1", work: { title: "Moss" }, existing_output: { title: "Oak" },
      reason: "title_conflict", signals: [ "Station name" ], retrieved_at: Time.current }
    @station.match_conflicts.create!(claim)
    @station.match_conflicts.create!(claim.merge(external_id: "W2", resolved_at: Time.current))
    Station.create!(name: "Other").match_conflicts.create!(claim)
    output, = capture_io { run_task("conflicts", @id) }
    row = JSON.parse(output.lines.sole)
    assert_equal [ @station.id, "W1", "Moss", "Oak" ], [ row["station_id"], row["external_id"], row.dig("work", "title"), row.dig("existing_output", "title") ]
  end

  private

  def discover
    stub_const(OpenAlex, :Client, StationClient) { capture_io { run_task("discover", @id) } }
  end

  def run_task(name, *args)
    Rake.with_application do |rake|
      rake.define_task(Rake::Task, :environment)
      load Rails.root.join("lib/tasks/matching.rake")
      rake["matching:#{name}"].invoke(*args)
    end
  end
end
