require "test_helper"
require_relative "../../../support/rams_import"

class Imports::Rams::PersonIdentityTest < ActiveSupport::TestCase
  include RamsImport

  test "rejects conflicting ORCIDs in RAMS rows for the same user" do
    project = project_row(27)
    project["owner"] = project.fetch("owner").merge("orcid" => "0000-0001-2345-6789")

    assert_raises(Rams::Error) { sync }

    assert_empty Person.all
    assert_empty ResearchActivity.all
  end

  test "rejects an ORCID already held by another person and removes the archive" do
    existing = Person.create!(name: "Earlier name", orcid: "0000-0002-1825-0097")

    assert_raises(Imports::Error) { sync }

    assert_equal [ existing ], Person.all.to_a
    assert_equal "Earlier name", existing.reload.name
    assert_empty existing.source_identifiers
    assert_empty ResearchActivity.all
    assert_empty Dir.children(@evidence_directory)
  end

  test "rolls back the import when a known user's ORCID changes" do
    existing = Person.create!(name: "Earlier", orcid: "0000-0001-2345-6789")
    existing.source_identifiers.create!(**@adapter.source, external_id: "27")

    assert_raises(Imports::Error) { sync }

    assert_empty ResearchActivity.all
    assert_equal "Earlier", existing.reload.name
  end

  test "keeps two RAMS users with the same name separate" do
    project_row(34)["applicant"] = { "id" => 28, "full_name" => "Researcher", "orcid" => nil }

    sync

    assert_equal 2, Person.count
    assert_equal [ "Researcher" ], Person.distinct.pluck(:name)
    assert_not_equal source_identifier("Person", "27").record, source_identifier("Person", "28").record
  end
end
