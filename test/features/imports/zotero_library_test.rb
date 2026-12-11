require "test_helper"
require_relative "../../support/zotero_library_fixtures"

class ZoteroLibraryTest < ActiveSupport::TestCase
  include ZoteroLibraryFixtures

  test "seeds each item once and archives its complete source page" do
    counts = [ "Output.count", "SourceIdentifier.count", "CandidateMatch.count" ]
    retrieved_at = Time.utc(2026, 11, 30, 10)
    assert_initial_seed(counts, retrieved_at)

    original = outputs.transform_values(&:id)
    @items.first.fetch("data")["title"] = "Revised habitat survey"
    refreshed_at = retrieved_at + 1.hour
    travel_to(refreshed_at) { assert_no_difference(counts) { seed } }
    assert_equal original, outputs.transform_values(&:id)
    assert_equal "Revised habitat survey", outputs.fetch("ARTICLE01").title
    assert_equal [ refreshed_at ], outputs.values.map(&:retrieved_at).uniq
  end

  test "duplicate entries and competing DOI claims preserve all Zotero keys and allow later items to import" do
    add_competing_items
    counts = [ "Output.count", "SourceIdentifier.count", "CandidateMatch.count" ]

    assert_difference(counts, @items.size) { seed }
    records = outputs
    assert_equal "10.1234/oak", records.fetch("ARTICLE01").doi
    assert_nil records.fetch("DUPLICATE").doi
    assert_nil records.fetch("OTHERPAPER").doi
    assert_equal "A different proceedings paper", records.fetch("OTHERPAPER").title
    assert_no_difference(counts) { seed }
    assert_equal records.transform_values(&:id), outputs.transform_values(&:id)
  end

  private

  def assert_initial_seed(counts, retrieved_at)
    travel_to retrieved_at do
      assert_difference(counts, @items.size) do
        result = seed
        assert_equal @items.size, result[:processed]
        assert_equal [ @items ], JSON.parse(File.read(result[:archive])).fetch("pages")
      end
    end
    assert_equal [ retrieved_at ], outputs.values.map(&:retrieved_at).uniq
  end

  def add_competing_items
    other_paper = @items.first.deep_dup
    other_paper["key"] = "OTHERPAPER"
    other_paper["data"]["title"] = "A different proceedings paper"
    @items.insert(1, @items.first.merge("key" => "DUPLICATE"), other_paper)
  end
end
