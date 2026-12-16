require "test_helper"

class Matching::ActivityWorksQueryBuilderTest < ActiveSupport::TestCase
  setup do
    @station = Station.create!(name: "Glass Fen")
    @activity = ResearchActivity.create!(stations: [ @station ])
    @pi = Person.create!(name: "Robin Fen")
    @activity.activity_people.create!(person: @pi, role: "faculty", is_principal_investigator: true)
  end

  test "requests up to 100 works for review" do
    assert_equal 100, build.fetch(:size)
  end

  test "requests institution names and ROR IDs for each work" do
    fields = build.fetch(:_source)
    assert_includes fields, "institutions.name"
    assert_includes fields, "institutions.ror"
  end

  test "a PI with multiple roles gives one ORCID alternative to the name and context match" do
    @pi.update!(orcid: "0000-0000-0000-001X")
    @activity.activity_people.create!(person: @pi, role: "survey lead", is_principal_investigator: true)
    group = build.dig(:query, :bool, :must).sole.fetch(:bool)
    assert_equal 1, group.fetch(:minimum_should_match)
    assert_equal 2, group.fetch(:should).size
    orcid, contextual = group.fetch(:should)
    assert_equal Matching::WorksQuery::AuthorOrcid.clause(@pi), orcid
    assert_equal "pi_orcid_#{@pi.id}", orcid.dig(:nested, :_name)
    assert_equal "pi_name_with_context", contextual.dig(:bool, :_name)
    assert_equal 2, contextual.dig(:bool, :must).size
  end

  test "PI name and station qualify without an ORCID or taxonomic phrase" do
    @activity.update!(taxonomic_keywords: "moss, fern")
    names, context = name_and_context
    assert_equal Matching::WorksQuery::AuthorName.clause(@pi), names.dig(:bool, :should).sole
    station = context.dig(:bool, :should).sole.dig(:bool, :filter).sole
    assert_equal({ multi_match: { query: "Glass Fen", type: "phrase", fields: %w[title abstract_text] } }, station)
  end

  test "either the station or a taxonomic phrase can support an exact PI name" do
    @activity.update!(taxonomic_keywords: " moss ; Vitreum fictum ")
    names, context = name_and_context
    assert_equal Matching::WorksQuery::AuthorName.clause(@pi), names.dig(:bool, :should).sole
    assert_equal 1, context.dig(:bool, :minimum_should_match)
    station, taxon = context.dig(:bool, :should)
    assert_equal @station.name, station.dig(:bool, :filter).sole.dig(:multi_match, :query)
    assert_equal Matching::WorksQuery::KeywordPhrases.taxa("Vitreum fictum").sole, taxon
  end

  test "an undated activity without a title keeps only the station boost" do
    criteria = build.dig(:query, :bool)
    assert_equal "station_name", criteria[:should].sole.dig(:multi_match, :_name)
    assert_not criteria.key?(:filter)
  end

  test "station and activity title boost ranking with an inclusive start date filter" do
    @activity.update!(title: "Fen survey", start_date: "2022-04-01")
    criteria = build.dig(:query, :bool)
    assert_includes criteria[:should], Matching::WorksQuery.text_phrase("station_name", @station.name)
    assert_includes criteria[:should], Matching::WorksQuery.text_phrase("activity_title", @activity.title)
    assert_equal @activity.title, criteria[:should].pluck(:more_like_this).compact.sole.fetch(:like)
    assert_equal "2022-04-01", criteria[:filter].sole.dig(:range, :publication_date, :gte)
  end

  test "project phrases filter eligibility while topic clauses score eligible works" do
    @activity.update!(keywords: "drone survey")
    _, context = name_and_context
    filter = context.dig(:bool, :should).last.dig(:bool, :filter).sole
    assert_equal Matching::WorksQuery.text_phrase(nil, "drone survey"), filter
    boosts = build.dig(:query, :bool, :should)
    assert_equal Matching::WorksQuery::ActivityTopic.clauses(@activity), boosts.drop(1)
  end

  test "generic text and a non-PI ORCID cannot qualify" do
    @activity.activity_people.sole.update!(is_principal_investigator: false)
    @activity.update!(title: "Fen survey", description: "Peat moss habitats", taxonomic_keywords: "moss, fern")
    person = Person.create!(name: "Kit Fen", orcid: "0000-0000-0000-002X")
    @activity.activity_people.create!(person:, role: "PI", is_principal_investigator: false)
    assert_raises(Matching::ActivityWorksQueryBuilder::InsufficientEvidence) { build }
  end

  test "a taxonomic phrase alone cannot qualify when the activity has no explicit PI" do
    @activity.activity_people.sole.update!(is_principal_investigator: false)
    @activity.update!(taxonomic_keywords: "Vitreum fictum")
    assert_raises(Matching::ActivityWorksQueryBuilder::InsufficientEvidence) { build }
  end

  test "multiple roles and duplicate names cannot trigger the team boost" do
    @activity.activity_people.create!(person: @pi, role: "owner")
    @activity.activity_people.create!(person: Person.create!(name: "Robin  Fen"), role: "applicant")
    assert_equal 1, build.dig(:query, :bool, :should).size
  end

  test "two distinct PI names trigger the team boost" do
    second = Person.create!(name: "Kit Moss")
    @activity.activity_people.create!(person: second, role: "faculty", is_principal_investigator: true)
    boost = build.dig(:query, :bool, :should).last.fetch(:constant_score)
    assert_equal "two_team_authors", boost[:_name]
    group = boost.dig(:filter, :bool)
    assert_equal 2, group[:minimum_should_match]
    assert_equal [ "team_name_#{@pi.id}", "team_name_#{second.id}" ], group[:should].map { |q| q.dig(:nested, :_name) }
  end

  test "activity must belong to the selected station" do
    assert_raises(ActiveRecord::RecordNotFound) { build(Station.create!(name: "Amber Fen")) }
  end

  private

  def name_and_context
    pair = build.dig(:query, :bool, :must).sole.dig(:bool, :should).sole
    pair.dig(:bool, :must)
  end

  def build(station = @station)
    Matching::ActivityWorksQueryBuilder.new(station:, activity_id: @activity.id).build
  end
end
