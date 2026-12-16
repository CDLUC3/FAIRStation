require "test_helper"

class Matching::WorksQuery::AuthorNameTest < ActiveSupport::TestCase
  test "matches the full display name as one exact term on a nested author" do
    person = Person.new(id: 17, name: "María del Río")
    full = { term: { "authors.full.keyword" => "María del Río" } }
    expected = { path: "authors", query: { constant_score: { filter: full, boost: 1 } }, _name: "pi_name_17" }

    assert_equal({ nested: expected }, Matching::WorksQuery::AuthorName.clause(person))
  end

  test "the full name and matching parts on one nested author share a single point" do
    person = Person.new(id: 2, name: "Élodie-Anne O’Neil")
    author = Matching::WorksQuery::AuthorName.clause(person).fetch(:nested)
    assert_equal "authors", author[:path]
    score = author.fetch(:query).fetch(:constant_score)
    assert_equal 1, score[:boost]
    alternatives = score.dig(:filter, :bool)
    assert_equal 1, alternatives[:minimum_should_match]
    full, parts = alternatives[:should]
    assert_equal({ term: { "authors.full.keyword" => person.name } }, full)
    assert_equal [ { term: { "authors.given_name.keyword" => "Élodie-Anne" } }, { term: { "authors.surname.keyword" => "O’Neil" } } ],
      parts.dig(:bool, :filter)
  end

  test "incomplete or malformed names only match the full display name" do
    [ "Robin", "Robin -", "' Fen", "R. Fen", "Fen, Robin", "Robin 2" ].each do |name|
      author = Matching::WorksQuery::AuthorName.clause(Person.new(name: name), label: nil)
      assert_equal({ term: { "authors.full.keyword" => name } }, author.dig(:nested, :query, :constant_score, :filter))
    end
  end
end
