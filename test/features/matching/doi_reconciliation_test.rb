require "test_helper"

class Matching::DoiReconciliationTest < ActiveSupport::TestCase
  # Staging title fragments and the corresponding library text.
  SPACING = [
    [ "10.1111/2041-210x.70068", "TinyCO 2: CO 2 enrichment", "TinyCO2: CO2 enrichment" ],
    [ "10.1111/een.12175", "Aquatic insect (O donata)", "Aquatic insect (Odonata)" ]
  ].freeze
  SHORT_TITLES = [
    [ "10.1145/1860039.1860057", "QuRiNet", "QuRiNet: A Wireless Testbed for Network and Ecological Research" ],
    [ "10.1145/1160987.1161015", "QuRiNet", "QuRiNet: Quail Ridge Natural Reserve Wireless Mesh Network" ]
  ].freeze

  setup do
    @station = Station.create!(name: "Quail Ridge")
    @activity = ResearchActivity.create!(stations: [ @station ])
    @library = Imports::ZoteroOutputs.new("123")
  end

  test "spacing differences allow a second reserve to discover the same work" do
    other = Station.create!(name: "Lassen")
    list = Imports::PublicationList.new(station: other, source_system: "zotero", source_instance: "123", label: "Lassen")
    SPACING.each do |doi, indexed, title|
      output = import(doi, title)
      list.record!(output:, external_id: doi, retrieved_at: Time.current)
      candidate = discover(doi, indexed).value!
      assert_equal [ @station, output, "pending" ], candidate.values_at(:station, :output, :review_status)
      assert_equal "confirmed", other.candidate_matches.find_by!(output:).review_status
      assert_equal title, output.reload.title
    end
  end

  test "spacing differences also match when the library is imported last" do
    SPACING.each do |doi, indexed, title|
      output = discover(doi, indexed).value!.output
      assert_equal output, import(doi, title)
      assert_equal indexed, output.reload.title
    end
  end

  test "a discovery with a conflicting title leaves the library output untouched" do
    SHORT_TITLES.each do |doi, indexed, title|
      output = import(doi, title)
      assert_equal :title_conflict, discover(doi, indexed).failure
      assert_equal [ title, doi ], output.reload.values_at(:title, :doi)
      assert_equal "zotero", output.source_identifiers.sole.source_system
    end
    assert_empty @station.candidate_matches
  end

  test "a later library claim cannot take the DOI from a discovery with a conflicting title" do
    SHORT_TITLES.each do |doi, indexed, title|
      output = discover(doi, indexed).value!.output
      item = import(doi, title)
      assert_equal [ title, nil ], item.values_at(:title, :doi)
      assert_equal [ indexed, doi ], output.reload.values_at(:title, :doi)
    end
  end

  test "subscript digits match in either order without rewriting the first title" do
    doi = "10.1111/2041-210x.70068"
    library = import(doi, "TinyCO2")
    assert_equal library, discover(doi, "TinyCO₂").value!.output
    assert_equal "TinyCO2", library.reload.title

    discovered = discover("10.1234/co2", "CO₂ enrichment").value!.output
    assert_equal discovered, import("10.1234/co2", "CO2 enrichment")
    assert_equal "CO₂ enrichment", discovered.reload.title
  end

  private

  def import(doi, title)
    item = { "key" => doi, "data" => { "itemType" => "journalArticle", "DOI" => doi, "title" => title } }
    @library.import(item, retrieved_at: Time.current)
  end

  def discover(doi, title)
    hit = Matching::Hit.new(station: @station, research_activity: @activity, pathway: "activity",
      source_system: "dmp_works", source_instance: "works-index", external_id: doi,
      retrieved_at: Time.current, work: { kind: "article", doi:, title: }, signals: { matched_queries: [ "pi_orcid_42" ] })
    Matching::SaveMatch.new.call(hit)
  end
end
