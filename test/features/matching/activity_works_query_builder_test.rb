require "test_helper"

class Matching::ActivityWorksQueryBuilderTest < ActiveSupport::TestCase
  setup do
    @station = Station.create!(name: "Glass Fen")
    @activity = ResearchActivity.create!(stations: [ @station ])
    @pi = Person.create!(name: "Robin Fen")
    @activity.activity_people.create!(person: @pi, role: "faculty", is_principal_investigator: true)
  end

  test "exact ORCID qualifies without a text match and keeps the station boost" do
    @pi.update!(orcid: "0000-0000-0000-001X")
    @activity.activity_people.create!(person: @pi, role: "survey lead", is_principal_investigator: true)
    criteria = build.fetch(:query).fetch(:bool)
    group = criteria.fetch(:must).sole.fetch(:bool)
    assert_equal 1, group.fetch(:minimum_should_match)
    assert_equal 2, group.fetch(:should).size
    author = group.fetch(:should).first.fetch(:nested)
    assert_equal "authors", author[:path]
    assert_equal [ @pi.orcid, "https://orcid.org/#{@pi.orcid}" ], author.dig(:query, :terms, "authors.orcid")
    assert_equal [ "station_name" ], criteria[:should].map { |q| q.dig(:multi_match, :_name) }
    assert_not criteria.key?(:filter)
  end

  test "the preview can distinguish ORCID evidence from a PI name supported by context" do
    @pi.update!(orcid: "0000-0000-0000-001X")
    alternatives = build.dig(:query, :bool, :must).sole.dig(:bool, :should)
    orcid, contextual = alternatives
    assert_equal "pi_orcid_#{@pi.id}", orcid.dig(:nested, :_name)
    assert_equal "pi_name_with_context", contextual.dig(:bool, :_name)
    assert_equal 2, contextual.dig(:bool, :must).size
  end

  test "PI name and station qualify without an ORCID or taxonomic phrase" do
    @activity.update!(title: "Fen survey", taxonomic_keywords: "moss, fern", start_date: "2022-04-01")
    criteria = build.fetch(:query).fetch(:bool)
    pair = criteria[:must].sole.dig(:bool, :should).sole
    names, context = pair.dig(:bool, :must)
    assert_equal Matching::WorksQuery::AuthorName.clause(@pi), names.dig(:bool, :should).sole
    station = context.dig(:bool, :should).sole.dig(:bool, :filter).sole.fetch(:multi_match)
    assert_equal [ "Glass Fen", "phrase", %w[title abstract_text] ], station.values_at(:query, :type, :fields)
    assert_not station.key?(:_name)
    assert_equal %w[station_name activity_title], criteria[:should].map { |q| q.dig(:multi_match, :_name) }
    assert_equal "2022-04-01", criteria[:filter].sole.dig(:range, :publication_date, :gte)
  end

  test "either the station or a taxonomic phrase can support an exact PI name" do
    @activity.update!(title: "Fen survey", taxonomic_keywords: " moss ; Vitreum fictum ", start_date: "2022-04-01")
    criteria = build.fetch(:query).fetch(:bool)
    pair = criteria[:must].sole.dig(:bool, :should).sole
    names, context = pair.dig(:bool, :must)
    assert_equal Matching::WorksQuery::AuthorName.clause(@pi), names.dig(:bool, :should).sole
    assert_equal 1, context.dig(:bool, :minimum_should_match)
    station, taxon = context.dig(:bool, :should)
    assert_equal @station.name, station.dig(:bool, :filter).sole.dig(:multi_match, :query)
    phrase = taxon.fetch(:multi_match)
    assert_equal "taxon_0", phrase[:_name]
    assert_equal [ "Vitreum fictum", "phrase", %w[title abstract_text] ], phrase.values_at(:query, :type, :fields)
    assert_equal [ @station.name, @activity.title ], criteria[:should].map { |q| q.dig(:multi_match, :query) }
    assert_equal "2022-04-01", criteria[:filter].sole.dig(:range, :publication_date, :gte)
  end

  test "generic text and a non-PI ORCID cannot qualify" do
    @activity.activity_people.sole.update!(is_principal_investigator: false)
    @activity.update!(title: "Fen survey", taxonomic_keywords: "moss, fern")
    person = Person.create!(name: "Kit Fen", orcid: "0000-0000-0000-002X")
    @activity.activity_people.create!(person:, role: "PI", is_principal_investigator: false)
    assert_raises(Matching::ActivityWorksQueryBuilder::InsufficientEvidence) { build }
  end

  test "a taxonomic phrase alone cannot qualify when the activity has no explicit PI" do
    @activity.activity_people.sole.update!(is_principal_investigator: false)
    @activity.update!(taxonomic_keywords: "Vitreum fictum")
    assert_raises(Matching::ActivityWorksQueryBuilder::InsufficientEvidence) { build }
  end

  test "activity must belong to the selected station" do
    assert_raises(ActiveRecord::RecordNotFound) { build(Station.create!(name: "Amber Fen")) }
  end

  private

  def build(station = @station)
    Matching::ActivityWorksQueryBuilder.new(station:, activity_id: @activity.id).build
  end
end
