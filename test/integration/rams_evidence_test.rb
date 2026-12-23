require "test_helper"
require_relative "../support/rams_leads"

class RamsEvidenceTest < ActionDispatch::IntegrationTest
  include RamsLeads

  test "maps PI and team clauses only to people on the matched project" do
    evidence = project_evidence
    assert_equal %w[pi_name pi_institution team_authors], evidence.pluck("signal")
    assert_equal [ 10, 5, 15 ], evidence.pluck("points")
    assert_equal [ 4201 ], evidence.pluck("rams_project_id").uniq
    assert_equal @pi.name, evidence.first.dig("details", "person", "name")
    assert_equal "https://ror.org/abc", evidence.second.dig("details", "institution", "ror")
    assert_equal [ @pi.name, "Sam Rivera" ], evidence.last.dig("details", "people").pluck("name")
  end

  test "preserves title and topic highlights and ignores date filters and unknown signals" do
    project_with_pi
    match = candidate
    activity_evidence(match, @project, matched_queries: %w[activity_start activity_title activity_topic taxon_1 unknown],
      highlight: { title: [ "<em>Oaks</em>" ], abstract_text: [ "after fire" ] })
    evidence = show_lead(match)["evidence"].select { |item| item["rams_project_id"] }
    assert_equal %w[activity_title topic], evidence.pluck("signal")
    assert_equal [ 10, 10 ], evidence.pluck("points")
    assert_equal %w[activity_topic taxon_1], evidence.last.dig("details", "matched_on")
    assert_equal [ "<em>Oaks</em>" ], evidence.last.dig("details", "highlights", "title")
  end

  test "uses the newest author list even when it is shorter" do
    match = oak_candidate
    station_row = match.match_evidence.find_by!(pathway: "station")
    station_row.update!(retrieved_at: 1.hour.from_now, signals: { venue: "Field Studies",
      authors: [ { full: "New Author", orcid: "https://orcid.org/0000-0000-0000-0002" } ] })
    lead = show_lead(match)
    assert_equal "Field Studies", lead.dig("output", "venue")
    assert_equal [ "New Author" ], lead.dig("output", "authors").pluck("name")
    assert_equal "0000-0000-0000-0002", lead.dig("output", "authors", 0, "orcid")
    assert_equal station_row.retrieved_at.as_json, lead["last_seen_at"]
  end

  test "a project removed from the station cannot expose its people" do
    match = oak_candidate
    @project.stations.delete(@station)
    lead = show_lead(match)
    assert_empty lead["projects"]
    assert_equal [ "station_name" ], lead["evidence"].pluck("signal")
  end

  private

  def project_evidence
    project_with_pi
    teammate = @project.people.create!(name: "Sam Rivera")
    stranger = Person.create!(name: "Other")
    match = candidate
    queries = %W[pi_name_#{@pi.id} pi_name_with_context pi_name_with_institution_#{@pi.id}
      two_team_authors team_name_#{@pi.id} team_name_#{teammate.id} team_name_#{stranger.id}]
    activity_evidence(match, @project, matched_queries: queries, institutions: [ { name: "UC Davis", ror: "abc" } ])
    show_lead(match)["evidence"].select { |item| item["rams_project_id"] }
  end
end
