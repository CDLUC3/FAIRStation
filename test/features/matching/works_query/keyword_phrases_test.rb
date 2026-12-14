require "test_helper"

class Matching::WorksQuery::KeywordPhrasesTest < ActiveSupport::TestCase
  test "splits on all four delimiters and emits distinct phrases in input order" do
    keywords = " Quercus   alba, Acer rubrum;Quercus alba|Pinus ponderosa\nSalix alba "
    clauses = Matching::WorksQuery::KeywordPhrases.taxa(keywords)
    expected = [ "Quercus alba", "Acer rubrum", "Pinus ponderosa", "Salix alba" ].map.with_index do |phrase, index|
      { multi_match: { query: phrase, fields: %w[title abstract_text], type: "phrase", _name: "taxon_#{index}" } }
    end

    assert_equal expected, clauses
  end

  test "requires two words containing letters and recognizes accented letters" do
    clauses = Matching::WorksQuery::KeywordPhrases.taxa("moss; moss 123; fern --; É Û")
    assert_equal "É Û", clauses.sole.fetch(:multi_match).fetch(:query)
  end

  test "returns no clauses for missing or blank keywords" do
    assert_empty Matching::WorksQuery::KeywordPhrases.taxa(nil)
    assert_empty Matching::WorksQuery::KeywordPhrases.taxa("  ")
  end

  test "project context skips short fragments, contact details and pasted narratives" do
    keywords = "in the, field team@example.org, one two three four five six seven; drone imaging"
    clause = Matching::WorksQuery::KeywordPhrases.project(keywords).sole
    assert_equal "drone imaging", clause.dig(:bool, :filter).sole.dig(:multi_match, :query)
  end

  test "limits project phrases after deduplication" do
    keywords = [ "flight paths", "Flight Paths", *(1..20).map { |i| "drone survey #{i}" } ]
    clauses = Matching::WorksQuery::KeywordPhrases.project(keywords.join(","))
    assert_equal 12, clauses.size
    assert_equal "drone survey 11", clauses.last.dig(:bool, :filter).sole.dig(:multi_match, :query)
  end
end
