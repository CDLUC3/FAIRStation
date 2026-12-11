require "test_helper"

class Matching::WorksQuery::AuthorOrcidTest < ActiveSupport::TestCase
  test "matches either the bare ORCID or its URL on a nested author" do
    person = Person.new(id: 17, orcid: "0000-0000-0000-001X")
    identifiers = %w[0000-0000-0000-001X https://orcid.org/0000-0000-0000-001X]
    expected = { path: "authors", query: { terms: { "authors.orcid" => identifiers } }, _name: "pi_orcid_17" }

    assert_equal({ nested: expected }, Matching::WorksQuery::AuthorOrcid.clause(person))
  end

  test "omits the clause when the person has no ORCID" do
    assert_nil Matching::WorksQuery::AuthorOrcid.clause(Person.new)
  end
end
