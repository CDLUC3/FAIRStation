require "test_helper"
require_relative "../../../support/rams_import"

class Imports::Rams::ProjectMembershipTest < ActiveSupport::TestCase
  include RamsImport

  test "shared identity memberships can change roles together on a later run" do
    other = @rows.fetch("team_memberships").first.deep_dup
    other["id"] = 28
    @rows.fetch("team_memberships") << other
    result = sync
    assert_equal 9, ActivityPerson.count
    assert_equal 9, result.fetch(:imported).fetch("ActivityPerson")
    @rows.fetch("team_memberships").each { |row| row["user_role"] = "postdoc" }
    sync
    assert_equal "postdoc", team_membership.role
    assert_equal 2, team_membership.source_identifiers.count
  end

  test "a shared membership can change roles without changing the project assignment" do
    input = @rows["team_memberships"].sole
    input["user_role"] = "owner"
    sync
    assignment_link = team_membership

    input["user_role"] = "postdoc"
    @rows["projects"].first["owner"] = nil
    assert_difference "ActivityPerson.count", 1 do
      sync
    end

    assert_split_membership(assignment_link)
  end

  test "an assignment keeps its membership details while another membership still identifies it" do
    input = @rows["team_memberships"].sole
    input["user_role"] = "owner"
    other = input.merge("id" => 28)
    @rows["team_memberships"] << other
    sync
    shared_link = team_membership

    @rows["team_memberships"] = [ input.merge("user_role" => "postdoc") ]
    sync

    assert_equal [ false, true, "2", "University", "https://ror.org/example" ], membership_details(shared_link.reload)
  end

  test "conflicting incoming memberships roll back without changing the existing role" do
    sync
    other = @rows.fetch("team_memberships").first.deep_dup
    other["id"] = 28
    other["user_role"] = "postdoc"
    @rows.fetch("team_memberships") << other
    assert_raises(Imports::Error) { sync }
    assert_equal "graduate_student", team_membership.role
    assert_equal 1, team_membership.source_identifiers.count
  end

  private

  def membership_details(link)
    [ link.active, link.is_principal_investigator, link.affiliation_source_id, link.affiliation_name, link.affiliation_ror_id ]
  end

  def assert_split_membership(assignment_link)
    assignment = SourceIdentifier.find_by!(**@connection.source, record_type: "ActivityPerson", external_id: "project/27/owner")
    assert_equal assignment_link, assignment.record
    assert_equal "owner", assignment_link.reload.role
    assert_equal "postdoc", team_membership.role
    assert_equal assignment_link.person, team_membership.person
    assert_equal [ true, false, nil, nil, nil ], membership_details(assignment_link)
    assert_equal [ false, true, "2", "University", "https://ror.org/example" ], membership_details(team_membership)
  end
end
