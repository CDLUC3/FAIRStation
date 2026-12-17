require "test_helper"
require "rake"

class WorksQueryTest < ActiveSupport::TestCase
  class EchoClient
    def search(document)
      { total: 1, total_relation: "eq", took_ms: 4, hits: [ document ] }
    end
  end

  class StationClient
    def source_instance = "api.openalex.org"

    def search_station_name(name)
      [ { id: "W1", title: "Moss at #{name}", kind: "article" } ]
    end
  end

  setup do
    @station = Station.create!(name: "Glass Fen")
    @activity = ResearchActivity.create!(stations: [ @station ])
    @activity.activity_people.create!(person: Person.create!(name: "Robin Fen"), role: "faculty", is_principal_investigator: true)
    @ids = [ @station.id.to_s, @activity.id.to_s ]
  end

  test "each command reports its own usage for missing or invalid IDs" do
    %w[works_query preview_activity save_activity].each do |name|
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
    stub_const(DmpWorks, :Client, EchoClient) do
      query, = capture_io { run_task("works_query", *@ids) }
      preview, = assert_no_difference(%w[Output.count CandidateMatch.count MatchEvidence.count]) do
        capture_io { run_task("preview_activity", *@ids) }
      end
      assert_equal({ "total" => 1, "total_relation" => "eq", "took_ms" => 4, "hits" => [ JSON.parse(query) ] }, JSON.parse(preview))
    end
  end

  test "save reports failures, saves later hits and exits nonzero" do
    Output.create!(kind: "article", title: "Other paper", doi: "10.1234/conflict")
    hits = [ { id: "W1", doi: "10.1234/conflict", title: "Fen" }, { id: "W2", title: "Moss" } ]
    output, error = save_with(hits) { refute assert_raises(SystemExit) { run_task("save_activity", *@ids) }.success? }

    assert_equal({ "hits" => 2, "saved" => 1, "failures" => [ { "id" => "W1", "reason" => "identity_conflict" } ] }, JSON.parse(output))
    assert_match(/could not be saved/, error)
    assert_equal "W2", @station.candidate_matches.sole.match_evidence.sole.external_id
  end

  test "an empty search completes with zero saves" do
    output, error = save_with([]) { run_task("save_activity", *@ids) }
    assert_empty error
    assert_equal({ "hits" => 0, "saved" => 0, "failures" => [] }, JSON.parse(output))
  end

  test "an activity without a PI exits before searching or saving" do
    activity = ResearchActivity.create!(stations: [ @station ])
    output, error = capture_io do
      assert_raises(SystemExit) { run_task("save_activity", @station.id.to_s, activity.id.to_s) }
    end
    assert_empty output
    assert_match(/explicit PI/, error)
    assert_empty @station.candidate_matches
  end

  test "station preview and save need only a station ID" do
    stub_const(OpenAlex, :Client, StationClient) do
      preview, = assert_no_difference(%w[Output.count CandidateMatch.count MatchEvidence.count]) do
        capture_io { run_task("preview_station", @ids.first) }
      end
      assert_equal "Moss at Glass Fen", JSON.parse(preview).sole.dig("work", "title")
      summary, = capture_io { run_task("save_station", @ids.first) }
      assert_equal 1, JSON.parse(summary)["saved"]
      assert_equal "W1", @station.candidate_matches.sole.match_evidence.sole.external_id
    end
  end

  test "station tasks reject missing, invalid or extra arguments" do
    %w[preview_station save_station].each do |name|
      [ [], [ "0" ], @ids ].each do |args|
        _, error = capture_io { assert_raises(SystemExit) { run_task(name, *args) } }
        assert_equal "Usage: bin/rails 'matching:#{name}[station_id]'\n", error
      end
    end
  end

  test "rescore uses local evidence only for the requested station" do
    candidate = @station.candidate_matches.create!(output: Output.create!(kind: "article"), score: 0)
    candidate.match_evidence.create!(pathway: "station", source_system: "openalex", source_instance: "api.openalex.org",
      external_id: "W1", retrieved_at: Time.current, signals: { matched_queries: [ "station_name" ] })
    other = Station.create!(name: "Lassen").candidate_matches.create!(output: candidate.output, score: 1)
    summary, = capture_io { run_task("rescore", @ids.first) }
    assert_equal({ "rescored" => 1 }, JSON.parse(summary))
    assert_in_delta 0.40, candidate.reload.score
    assert_equal 1, other.reload.score
  end

  test "rescore checks unchanged candidates in one batch without locking or writing" do
    3.times { @station.candidate_matches.create!(output: Output.create!(kind: "article"), score: 0) }
    summary, = assert_no_queries_match(/FOR UPDATE|^UPDATE/) { capture_io { run_task("rescore", @ids.first) } }
    assert_equal({ "rescored" => 3 }, JSON.parse(summary))
  end

  private

  def save_with(hits, &block)
    client = Class.new do
      define_method(:source_instance) { "https://example.invalid/works" }
      define_method(:search) { |_| { hits: hits.map { |hit| hit.merge(matched_queries: [ "pi_name_with_context" ]) } } }
    end
    stub_const(DmpWorks, :Client, client) { capture_io(&block) }
  end

  def run_task(name, *args)
    Rake.with_application do |rake|
      rake.define_task(Rake::Task, :environment)
      load Rails.root.join("lib/tasks/works_query.rake")
      rake["matching:#{name}"].invoke(*args)
    end
  end
end
