require "test_helper"

class Matching::WorksQuery::AuthorNameTest < ActiveSupport::TestCase
  test "matches the full display name as one exact term on a nested author" do
    person = Person.new(id: 17, name: "María del Río")
    expected = { path: "authors", query: { term: { "authors.full.keyword" => "María del Río" } }, _name: "pi_name_17" }

    assert_equal({ nested: expected }, Matching::WorksQuery::AuthorName.clause(person))
  end
end
