require "test_helper"

class Matching::WorksQuery::TaxonomicPhrasesTest < ActiveSupport::TestCase
  test "splits on all four delimiters and emits distinct phrases in input order" do
    keywords = " Quercus   alba, Acer rubrum;Quercus alba|Pinus ponderosa\nSalix alba "
    clauses = Matching::WorksQuery::TaxonomicPhrases.clauses(keywords)
    expected = [ "Quercus alba", "Acer rubrum", "Pinus ponderosa", "Salix alba" ].map.with_index do |phrase, index|
      { multi_match: { query: phrase, fields: %w[title abstract_text], type: "phrase", _name: "taxon_#{index}" } }
    end

    assert_equal expected, clauses
  end

  test "requires two words containing letters and recognizes accented letters" do
    clauses = Matching::WorksQuery::TaxonomicPhrases.clauses("moss; moss 123; fern --; É Û")
    assert_equal "É Û", clauses.sole.fetch(:multi_match).fetch(:query)
  end

  test "returns no clauses for missing or blank keywords" do
    assert_empty Matching::WorksQuery::TaxonomicPhrases.clauses(nil)
    assert_empty Matching::WorksQuery::TaxonomicPhrases.clauses("  ")
  end
end
