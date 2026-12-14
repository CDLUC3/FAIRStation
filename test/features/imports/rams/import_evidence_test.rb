require "test_helper"
require_relative "../../../support/rams_import"

class Imports::Rams::ImportEvidenceTest < ActiveSupport::TestCase
  include RamsImport

  test "archives the original visits and identifies missing project details" do
    @rows["projects"].shift
    receipt = ImportRun.find(sync.fetch(:import_run_id))

    metadata = JSON.parse(File.read(receipt.metadata_path))
    snapshot = JSON.parse(File.read(receipt.snapshot_path))
    assert_equal [ 27 ], metadata.fetch("project_detail_http_404_ids")
    assert_equal @rows["visits"], snapshot.fetch("visits").fetch("data")
  end

  test "repeat archives identify both RAMS accounts involved in a skipped ORCID" do
    owner = @rows["projects"].first.fetch("owner")
    @rows["projects"].last["applicant"] = owner.merge("id" => 700, "orcid" => "https://orcid.org/#{owner.fetch('orcid')}")
    2.times do
      result = sync
      assert_equal 1, result.fetch(:skipped_orcid_count)
      receipt = ImportRun.find(result.fetch(:import_run_id))
      assert_equal Digest::SHA256.file(receipt.metadata_path).hexdigest, receipt.metadata_sha256
      claim = JSON.parse(File.read(receipt.metadata_path)).fetch("skipped_orcids").sole
      assert_equal owner.fetch("orcid"), claim.fetch("orcid")
      assert_equal "700", claim.fetch("skipped_source_id")
      assert_equal [ owner.fetch("id").to_s ], claim.fetch("holder_source_ids")
      assert_equal team_membership.person.id, claim.fetch("holder_person_id")
    end
  end

  test "snapshot write failure prevents import" do
    file = File.join(@evidence_directory, "not-a-directory")
    File.write(file, "occupied")
    assert_raises(Errno::EEXIST) { sync(archive: Imports::SourceArchive.new(directory: file)) }
    assert_empty ResearchActivity.all
    assert_empty Person.all
  end

  test "evidence records retrieval time and typed source IDs in restricted local files" do
    result = sync
    paths = result.fetch(:evidence)
    paths.each_value { |path| assert_equal 0o600, File.stat(path).mode & 0o777 }
    assert_equal 0o700, File.stat(File.dirname(paths.fetch(:metadata))).mode & 0o777
    saved = JSON.parse(File.read(paths.fetch(:metadata)))
    assert_equal result.fetch(:retrieved_at), saved.fetch("retrieved_at")
    assert_equal @rows.fetch("projects"), JSON.parse(File.read(paths.fetch(:snapshot))).fetch("projects").fetch("data")
    assert_equal @adapter.source.stringify_keys, saved.fetch("source_identity")
  end

  test "all HTTP reads finish before entering the import transaction" do
    depth = ApplicationRecord.connection.open_transactions
    sync
    assert_equal [ depth ], @client.transaction_depths.uniq
  end

  test "new stations and archives retain the supplied coordinates" do
    @station.destroy!
    result = sync
    assert_equal "122.149444", Station.sole.longitude.to_s("F")
    saved = JSON.parse(File.read(result.fetch(:evidence).fetch(:snapshot)))
    assert_equal 122.149444, saved.fetch("reserves").fetch("data").sole.fetch("longitude")
  end

  test "successful sync receipts link records to verifiable evidence and advance freshness" do
    travel_to Time.utc(2026, 11, 18, 12) do
      first = sync
      receipt = ImportRun.find(first.fetch(:import_run_id))
      assert_equal Time.current, receipt.successful_at
      assert_equal Time.current, receipt.retrieved_at
      assert_equal Digest::SHA256.file(receipt.snapshot_path).hexdigest, receipt.snapshot_sha256
      assert_equal Digest::SHA256.file(receipt.metadata_path).hexdigest, receipt.metadata_sha256
      assert_equal [ receipt.id ], SourceIdentifier.distinct.pluck(:import_run_id)
      travel 1.hour
      second = sync
      assert_equal Time.current, ImportRun.last_successful_sync(source: @adapter.source, station_external_id: 27)
      assert_equal [ second.fetch(:import_run_id) ], SourceIdentifier.distinct.pluck(:import_run_id)
      assert_equal 2, ImportRun.count
      assert File.exist?(receipt.snapshot_path)
      assert_nil ImportRun.last_successful_sync(source: @adapter.source, station_external_id: 3)
    end
  end

  test "failed repeat sync preserves last successful receipt and archive" do
    first = sync
    receipt = ImportRun.find(first.fetch(:import_run_id))
    @rows["team_memberships"].first["active"] = nil
    assert_raises(ActiveRecord::RecordInvalid) { sync }
    assert_equal [ receipt.id ], ImportRun.pluck(:id)
    assert_equal [ receipt.id ], SourceIdentifier.distinct.pluck(:import_run_id)
    assert_equal receipt.successful_at, ImportRun.last_successful_sync(source: @adapter.source, station_external_id: 27)
    assert_equal 1, Dir.children(@evidence_directory).size
    assert File.exist?(receipt.snapshot_path)
  end

  test "a late failure rolls back all imported records" do
    @rows["team_memberships"].first["active"] = nil
    assert_raises(ActiveRecord::RecordInvalid) { sync }
    assert_empty ResearchActivity.all
    assert_empty Person.all
    assert_empty ActivityPerson.all
    assert_empty ImportRun.all
    assert_empty Dir.children(@evidence_directory)
  end
end
