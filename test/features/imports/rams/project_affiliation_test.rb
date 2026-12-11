require "test_helper"
require_relative "../../../support/rams_import"

class Imports::Rams::ProjectAffiliationTest < ActiveSupport::TestCase
  include RamsImport

  test "a rerun stores the reported affiliation on each project membership" do
    first = @rows.fetch("team_memberships").sole
    institution = first["institution"]
    existing = sync_without_institution(first)

    first["institution"] = institution
    @rows.fetch("team_memberships") << first.merge(
      "id" => 28, "project" => { "id" => 34 }, "institution" => { "id" => 3, "name" => "Another University" }
    )
    result = sync

    assert_updated_affiliation(existing, result)

    assert_other_affiliation
  end

  test "conflicting affiliations for one membership leave the previous import intact" do
    result = sync
    original = @rows.fetch("team_memberships").sole
    @rows.fetch("team_memberships") << original.merge(
      "id" => 28, "institution" => { "id" => 3, "name" => "Another University" }
    )

    error = assert_raises(Imports::Error) { sync }
    assert_match(/Conflicting incoming memberships/, error.message)
    membership = team_membership
    assert_equal "2", membership.affiliation_source_id
    assert_equal result.fetch(:import_run_id), membership.source_identifiers.sole.import_run_id
    assert_equal result.fetch(:import_run_id), ImportRun.sole.id
  end

  private

  def sync_without_institution(first)
    first["institution"] = nil
    sync
    existing = team_membership
    assert_nil existing.affiliation_source_id
    assert_nil existing.affiliation_name
    assert_nil existing.affiliation_ror_id
    existing
  end

  def assert_updated_affiliation(existing, result)
    assert_equal 1, Person.count
    assert_equal 10, existing.person.activity_people.count
    assert_equal "2", existing.reload.affiliation_source_id
    assert_equal "University", existing.affiliation_name
    assert_equal "https://ror.org/example", existing.affiliation_ror_id
    assert_equal result.fetch(:import_run_id), existing.source_identifiers.sole.import_run_id
  end

  def assert_other_affiliation
    other = SourceIdentifier.find_by!(record_type: "ActivityPerson", external_id: "28").record
    assert_equal "3", other.affiliation_source_id
    assert_equal "Another University", other.affiliation_name
    assert_nil other.affiliation_ror_id
  end
end
