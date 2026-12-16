require "test_helper"

class Matching::WorksQuery::AuthorNameTest < ActiveSupport::TestCase
  test "matches the full display name as one exact term on a nested author" do
    person = Person.new(id: 17, name: "María del Río")
    expected = { path: "authors", query: { term: { "authors.full.keyword" => "María del Río" } }, _name: "pi_name_17" }

    assert_equal({ nested: expected }, Matching::WorksQuery::AuthorName.clause(person))
  end

  test "both name parts must agree on the same nested author" do
    person = Person.new(id: 2, name: "Élodie-Anne O’Neil")
    author = Matching::WorksQuery::AuthorName.clause(person).fetch(:nested)
    assert_equal "authors", author[:path]
    assert_equal "pi_name_2", author[:_name]
    full, parts = author.dig(:query, :dis_max, :queries)
    assert_equal({ term: { "authors.full.keyword" => person.name } }, full)
    assert_equal [ { term: { "authors.given_name.keyword" => "Élodie-Anne" } }, { term: { "authors.surname.keyword" => "O’Neil" } } ],
      parts.dig(:constant_score, :filter, :bool, :filter)
  end

  test "incomplete or malformed names only match the full display name" do
    [ "Robin", "Robin -", "' Fen", "R. Fen", "Fen, Robin", "Robin 2" ].each do |name|
      author = Matching::WorksQuery::AuthorName.clause(Person.new(name: name), label: nil)
      assert_equal({ term: { "authors.full.keyword" => name } }, author.dig(:nested, :query))
    end
  end
end
