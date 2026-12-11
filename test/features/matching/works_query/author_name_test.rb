require "test_helper"

class Matching::WorksQuery::AuthorNameTest < ActiveSupport::TestCase
  test "matches the full display name as one exact term on a nested author" do
    person = Person.new(id: 17, name: "María del Río")
    expected = { path: "authors", query: { term: { "authors.full.keyword" => "María del Río" } }, _name: "pi_name_17" }

    assert_equal({ nested: expected }, Matching::WorksQuery::AuthorName.clause(person))
  end

  test "both name parts must agree on the same nested author" do
    author = Matching::WorksQuery::AuthorName.clause(Person.new(id: 2, name: "Robin Fen")).fetch(:nested)
    assert_equal "authors", author[:path]
    full, parts = author.dig(:query, :dis_max, :queries)
    assert_equal({ term: { "authors.full.keyword" => "Robin Fen" } }, full)
    assert_equal [ { term: { "authors.given_name.keyword" => "Robin" } }, { term: { "authors.surname.keyword" => "Fen" } } ],
      parts.dig(:constant_score, :filter, :bool, :filter)
  end
end
