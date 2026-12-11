require "test_helper"
require_relative "../../../support/rams_import"

class Imports::Rams::ProjectAssignmentTest < ActiveSupport::TestCase
  include RamsImport

  test "a rerun adds owner and applicant links for a user without a team membership" do
    @rows.fetch("projects").each { |project| project["owner"] = nil }
    sync
    membership = team_membership

    user = { "id" => 28, "full_name" => "Researcher", "orcid" => nil }
    project_row(27).merge!("owner" => user, "applicant" => user)
    result = assert_difference("ActivityPerson.count", 2) { sync }

    assert_new_assignment_links(membership, result)
  end

  test "a rerun with the same owner and applicant preserves their links" do
    project = project_row(27)
    project["applicant"] = project.fetch("owner")
    sync
    links = team_membership.research_activity.activity_people.order(:id)
    original_links = links.pluck(:id, :person_id, :role)

    assert_no_difference [ "ActivityPerson.count", "Person.count", "SourceIdentifier.count" ] do
      sync
    end

    assert_equal original_links, links.pluck(:id, :person_id, :role)
  end

  test "reassigning a project owner updates the same link and preserves the applicant" do
    project = project_row(27)
    project["applicant"] = project.fetch("owner")
    sync
    links = team_membership.research_activity.activity_people
    owner_link = links.find_by!(role: "owner")
    applicant_link = links.find_by!(role: "applicant")

    project["owner"] = { "id" => 28, "full_name" => "New owner", "orcid" => nil }
    assert_no_difference("ActivityPerson.count") { sync }

    assert_equal source_identifier("Person", "28").record, owner_link.reload.person
    assert_equal team_membership.person, applicant_link.reload.person
  end

  test "the owner assignment splits from its shared membership and rejoins when the owner returns" do
    project = project_row(27)
    original_owner = project.fetch("owner")
    membership = sync_shared_owner

    original_person = membership.person
    assign_new_owner(project)

    assert_original_membership(membership, original_person)

    assert_separate_owner_link

    project["owner"] = original_owner
    restored_run = assert_difference("ActivityPerson.count", -1) { sync }

    assert_restored_assignment(membership, restored_run)
  end

  private

  def assert_new_assignment_links(membership, result)
    person = source_identifier("Person", "28").record
    links = membership.research_activity.activity_people.where(person: person)
    assert_equal %w[applicant owner], links.order(:role).pluck(:role)
    assert_equal 3, result.fetch(:imported).fetch("ActivityPerson")
    assert_equal membership, team_membership
    assert_not_equal membership.person, person
  end

  def sync_shared_owner
    @rows.fetch("team_memberships").sole["user_role"] = "owner"
    assert_equal 8, sync.fetch(:imported).fetch("ActivityPerson")
    membership = team_membership
    assert_equal membership, source_identifier("ActivityPerson", "project/27/owner").record
    membership
  end

  def assign_new_owner(project)
    project["owner"] = { "id" => 28, "full_name" => "New owner", "orcid" => nil }
    assert_difference("ActivityPerson.count", 1) { sync }
  end

  def assert_original_membership(membership, original_person)
    assert_equal membership, team_membership
    assert_equal original_person, membership.reload.person
    assert_equal "owner", membership.role
    assert_equal "University", membership.affiliation_name
  end

  def assert_separate_owner_link
    owner_link = source_identifier("ActivityPerson", "project/27/owner").record
    assert_equal "New owner", owner_link.person.name
    assert_equal "owner", owner_link.role
    assert_nil owner_link.affiliation_name
  end

  def assert_restored_assignment(membership, restored_run)
    assignment = source_identifier("ActivityPerson", "project/27/owner")
    assert_equal restored_run.fetch(:import_run_id), assignment.import_run_id
    assert_equal membership, assignment.record
  end
end
