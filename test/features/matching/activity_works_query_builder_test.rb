require "test_helper"

class Matching::ActivityWorksQueryBuilderTest < ActiveSupport::TestCase
  setup do
    @station = Station.create!(name: "Glass Fen")
    @activity = ResearchActivity.create!(stations: [ @station ])
    @pi = Person.create!(name: "Robin Fen")
    @activity.activity_people.create!(person: @pi, role: "faculty", is_principal_investigator: true)
  end

  test "exact ORCID qualifies independently of text and dates" do
    @pi.update!(orcid: "0000-0000-0000-001X")
    @activity.activity_people.create!(person: @pi, role: "survey lead", is_principal_investigator: true)
    criteria = build.fetch(:query).fetch(:bool)
    group = criteria.fetch(:must).sole.fetch(:bool)
    assert_equal 1, group.fetch(:minimum_should_match)
    author = group.fetch(:should).sole.fetch(:nested)
    assert_equal "authors", author[:path]
    assert_equal [ @pi.orcid, "https://orcid.org/#{@pi.orcid}" ], author.dig(:query, :terms, "authors.orcid")
    assert_equal [ "station_name" ], criteria[:should].map { |q| q.dig(:multi_match, :_name) }
    assert_not criteria.key?(:filter)
  end

  test "name and taxon are both required while station and title only score" do
    @activity.update!(title: "Fen survey", taxonomic_keywords: " moss ; Vitreum fictum ", start_date: "2022-04-01")
    criteria = build.fetch(:query).fetch(:bool)
    pair = criteria[:must].sole.dig(:bool, :should).sole
    names, taxa = pair.dig(:bool, :must)
    author = names.dig(:bool, :should).sole.fetch(:nested)
    assert_equal @pi.name, author.dig(:query, :dis_max, :queries).first.dig(:term, "authors.full.keyword")
    assert_equal "authors", author[:path]
    phrase = taxa.dig(:bool, :should).sole.fetch(:multi_match)
    assert_equal [ "Vitreum fictum", "phrase", %w[title abstract_text] ], phrase.values_at(:query, :type, :fields)
    assert_equal [ @station.name, @activity.title ], criteria[:should].map { |q| q.dig(:multi_match, :query) }
    assert_equal "2022-04-01", criteria[:filter].sole.dig(:range, :publication_date, :gte)
  end

  test "generic text and a non-PI ORCID cannot qualify" do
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

  test "team boost requires two distinct names, including when two PIs hold multiple roles" do
    @pi.update!(orcid: "0000-0000-0000-001X")
    @activity.activity_people.create!(person: @pi, role: "owner")
    @activity.activity_people.create!(person: Person.create!(name: "Robin  Fen"), role: "applicant")
    assert_equal 1, build.dig(:query, :bool, :should).size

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

  def build(station = @station)
    Matching::ActivityWorksQueryBuilder.new(station:, activity_id: @activity.id).build
  end
end
