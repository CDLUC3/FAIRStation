require "test_helper"
require "rake"

class WorksQueryTest < ActiveSupport::TestCase
  class EchoClient
    def search(document)
      { total: 1, total_relation: "eq", took_ms: 4, hits: [ document ] }
    end
  end

  test "each command reports its own usage for missing or invalid IDs" do
    %w[works_query preview_activity].each do |name|
      [ [ "1" ], [ "0", "2" ], [ "1", "2x" ] ].each do |args|
        output, error = capture_io do
          failure = assert_raises(SystemExit) { run_task(name, *args) }
          refute failure.success?
        end
        assert_empty output
        assert_equal "Usage: bin/rails 'matching:#{name}[station_id,activity_id]'\n", error
      end
    end
  end

  test "preview submits the document printed by works_query and prints the complete preview" do
    station = Station.create!(name: "Glass Fen")
    activity = ResearchActivity.create!(stations: [ station ])
    activity.activity_people.create!(person: Person.create!(name: "Robin Fen"), role: "faculty", is_principal_investigator: true)
    ids = [ station.id.to_s, activity.id.to_s ]

    stub_const(DmpWorks, :Client, EchoClient) do
      query, = capture_io { run_task("works_query", *ids) }
      preview, = capture_io { run_task("preview_activity", *ids) }
      assert_equal({ "total" => 1, "total_relation" => "eq", "took_ms" => 4, "hits" => [ JSON.parse(query) ] }, JSON.parse(preview))
    end
  end

  private

  def run_task(name, *args)
    Rake.with_application do |rake|
      rake.define_task(Rake::Task, :environment)
      load Rails.root.join("lib/tasks/works_query.rake")
      rake["matching:#{name}"].invoke(*args)
    end
  end
end
