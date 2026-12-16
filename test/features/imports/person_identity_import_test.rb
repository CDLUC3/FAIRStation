require "test_helper"
require_relative "../../support/import_batches"

class Imports::PersonIdentityImportTest < ActiveSupport::TestCase
  include ImportBatches

  test "an asserted ORCID cannot link a new source identity to an existing person" do
    existing = Person.create!(name: "Earlier name", orcid: "0000-0002-1825-0097")
    input = batch.people.sole.with(attributes: { name: "Current source name", orcid: "https://orcid.org/0000-0002-1825-0097" })
    assert_output(nil, /Skipping duplicate ORCID for source person person-a/) do
      import(batch.with(people: [ input ]))
    end
    assert_equal 2, Person.count
    assert_nil Person.find_by!(name: "Current source name").orcid
    assert_equal "Earlier name", existing.reload.name
    assert_equal "0000-0002-1825-0097", existing.orcid
  end

  test "the first of two new accounts keeps the ORCID on repeat imports" do
    first = batch.people.sole.with(attributes: { name: "Same person", orcid: "0000-0002-1825-0097" })
    second = first.with(external_id: "person-b")
    [ [ first, second ], [ second, first ] ].each do |people|
      assert_output(nil, /Skipping duplicate ORCID for source person person-b/) do
        import(batch.with(people: people))
      end
    end
    assert_equal 2, Person.count
    assert_equal first.attributes[:orcid], imported_person(first).orcid
    assert_nil imported_person(second).orcid
  end

  test "a known source identity can refresh attributes without an ORCID merge" do
    input = batch.people.sole.with(attributes: { name: "Earlier name", orcid: "0000-0002-1825-0097" })
    import(batch.with(people: [ input ]))
    person = Person.sole
    refreshed = input.with(attributes: { name: "Current source name", orcid: "https://orcid.org/0000-0002-1825-0097" })
    import(batch.with(people: [ refreshed ]))
    assert_equal person, Person.sole
    assert_equal "Current source name", person.reload.name
    assert_equal 1, person.source_identifiers.count
  end

  test "contradictory ORCID and source identities fail atomically" do
    input = batch.people.sole.with(attributes: { name: "Person", orcid: "0000-0002-1825-0097" })
    import(batch.with(people: [ input ]))
    conflicting = input.with(attributes: { name: "Changed", orcid: "0000-0001-2345-6789" })
    assert_raises(Imports::Error) { import(batch.with(people: [ conflicting ])) }
    assert_equal "Person", Person.sole.name
    assert_equal "0000-0002-1825-0097", Person.sole.orcid
  end

  private

  def imported_person(input)
    SourceIdentifier.find_by!(record_type: "Person", external_id: input.external_id).record
  end
end
