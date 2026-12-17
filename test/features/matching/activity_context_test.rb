require "test_helper"

class Matching::ActivityContextTest < ActiveSupport::TestCase
  setup do
    @station = Station.create!(name: "Glass Fen")
    @activity = ResearchActivity.create!(stations: [ @station ])
    @pi = @activity.activity_people.create!(person: Person.create!(name: "Robin Fen"), role: "faculty",
      is_principal_investigator: true)
  end

  test "project phrases support a PI name without scoring generic terms" do
    @activity.update!(keywords: "fire, drone surveys; Drone surveys | 123 cameras")
    station, phrase = context
    assert_equal @station.name, station.dig(:bool, :filter).sole.dig(:multi_match, :query)
    assert_equal "project_keyword_0", phrase.dig(:bool, :_name)
    assert_equal Matching::WorksQuery.text_phrase(nil, "drone surveys"), phrase.dig(:bool, :filter).sole
    assert_equal 2, context.size
  end

  test "the PI name and that PI's ROR must both match even when another PI is present" do
    @pi.update!(affiliation_name: "Fen College", affiliation_ror_id: "https://ror.org/05rrcem69")
    @activity.activity_people.create!(person: Person.create!(name: "Kit Moss"), role: "lead", is_principal_investigator: true)
    match = context.last.fetch(:bool)
    assert_equal "pi_name_with_institution_#{@pi.person_id}", match[:_name]
    author, institution = match.fetch(:filter)
    assert_equal Matching::WorksQuery::AuthorName.clause(@pi.person, label: nil), author
    assert_equal "institutions", institution.dig(:nested, :path)
    assert_equal [ "05rrcem69", "https://ror.org/05rrcem69" ], institution.dig(:nested, :query, :terms, "institutions.ror")
  end

  test "uses exact institution names when ROR is missing and deduplicates PI roles" do
    @pi.update!(affiliation_name: "Fen College")
    @activity.activity_people.create!(person: @pi.person, role: "lead", is_principal_investigator: true, affiliation_name: "Fen College")
    assert_equal 2, context.size
    institution = context.last.dig(:bool, :filter).last
    assert_equal [ "Fen College" ], institution.dig(:nested, :query, :terms, "institutions.name.keyword")
  end

  test "ignores missing affiliations, RAMS placeholders and non-PI institutions" do
    @activity.activity_people.create!(person: @pi.person, role: "owner", affiliation_name: "Other University")
    [ nil, "No Institution Selected", "Unaffiliated with any institution" ].each do |name|
      @pi.update!(affiliation_name: name)
      assert_equal 1, context.size
    end
  end

  test "either of the same PI's distinct institutions can support their name" do
    @pi.update!(affiliation_ror_id: "05rrcem69")
    @activity.activity_people.create!(person: @pi.person, role: "lead", is_principal_investigator: true, affiliation_name: "Fen College")
    choices = context.last.dig(:bool, :filter).last.dig(:nested, :query, :bool)
    assert_equal 1, choices[:minimum_should_match]
    assert_equal [ "institutions.ror", "institutions.name.keyword" ], choices[:should].map { |term| term.fetch(:terms).keys.sole }
  end

  test "a non-PI can boost the team match but cannot qualify as a PI" do
    teammate = Person.create!(name: "Kit Moss")
    @activity.activity_people.create!(person: teammate, role: "applicant", affiliation_name: "Other university")
    query = Matching::ActivityWorksQueryBuilder.new(station: @station, activity_id: @activity.id).build
    criteria = query.dig(:query, :bool)
    assert_includes criteria[:should].to_json, "team_name_#{teammate.id}"
    refute_includes criteria[:must].to_json, "Kit Moss"
    refute_includes criteria[:must].to_json, "Other university"
  end

  private

  def context
    query = Matching::ActivityWorksQueryBuilder.new(station: @station, activity_id: @activity.id).build
    pair = query.dig(:query, :bool, :must).sole.dig(:bool, :should).sole
    names, evidence = pair.dig(:bool, :must)
    assert_equal 1, names.dig(:bool, :minimum_should_match)
    assert_equal 1, evidence.dig(:bool, :minimum_should_match)
    evidence.dig(:bool, :should)
  end
end
