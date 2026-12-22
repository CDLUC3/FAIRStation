require "test_helper"

class ZoteroOutputsTest < ActiveSupport::TestCase
  setup { @outputs = Imports::ZoteroOutputs.new("123") }

  test "maps bibliography fields and preserves complete dates" do
    records = JSON.parse(file_fixture("zotero_items.json").read).map { |item| import(item) }

    assert_equal %w[article preprint dissertation report book other], records.map(&:kind)
    assert_equal [ "Oak habitat", "10.1234/oak", "https://example.org/oak" ], records.first.values_at(:title, :doi, :url)
    assert_equal [ Date.new(2022, 5, 9), nil, nil, nil, Date.new(2024, 2, 29), nil ], records.map(&:published_on)
    assert_equal [ 2022, 2022, 2020, nil, 2024, nil ], records.map(&:published_year)
  end

  test "keeps a competing claim separate from an existing unlinked output" do
    existing = Output.create!(kind: "article", doi: "10.1234/oak", title: "Existing work")
    item = { "key" => "ARTICLE", "data" => { "itemType" => "journalArticle", "title" => "New work", "DOI" => "10.1234/oak" } }

    output = import(item)

    assert_equal "Existing work", existing.reload.title
    assert_equal [ "New work", nil ], output.values_at(:title, :doi)
    assert_equal "ARTICLE", output.source_identifiers.sole.external_id
  end

  test "a later Zotero import links a discovered work without changing its metadata" do
    output = Output.create!(kind: "article", doi: "10.1234/oak", title: "Oak habitat")
    output.source_identifiers.create!(source_system: "openalex", source_instance: "api.openalex.org", external_id: "W1")
    item = { "key" => "OAK", "data" => { "itemType" => "journalArticle", "title" => " <i>OAK</i> habitat ", "DOI" => output.doi } }

    assert_equal output, import(item)
    assert_equal "Oak habitat", output.reload.title
    assert_equal %w[openalex zotero], output.source_identifiers.order(:id).pluck(:source_system)
  end

  test "shares one output across four libraries when DOI and normalized title agree" do
    work = { "itemType" => "journalArticle", "title" => "Oak habitat", "DOI" => "10.1234/oak" }
    original = import("key" => "BOYD", "data" => work.merge("url" => "https://example.org/oak", "date" => "2021-05-01"))
    variants = {
      "SANTA_CRUZ" => { "url" => "https://example.org/catalog/oak", "date" => "2021" },
      "QUAIL_RIDGE" => { "title" => " OAK   HABITAT ", "DOI" => "doi: https://doi.org/10.1234/OAK" },
      "MCLAUGHLIN" => { "date" => "May 2021" }
    }

    assert_no_difference("Output.count") do
      variants.each_with_index do |(key, fields), index|
        output = Imports::ZoteroOutputs.new((124 + index).to_s).import({ "key" => key, "data" => work.merge(fields) }, retrieved_at: Time.current)
        assert_equal original, output
      end
    end
    assert_equal %w[BOYD MCLAUGHLIN QUAIL_RIDGE SANTA_CRUZ], original.source_identifiers.order(:external_id).pluck(:external_id)
    assert_equal [ "Oak habitat", "10.1234/oak", "https://example.org/oak" ], original.reload.values_at(:title, :doi, :url)
  end

  test "does not share a proceedings DOI across libraries when the titles differ" do
    paper = { "itemType" => "conferencePaper", "title" => "Oak habitat", "DOI" => "10.1234/proceedings" }
    original = import("key" => "FIRST", "data" => paper)
    item = { "key" => "SECOND", "data" => paper.merge("title" => "Coastal restoration") }
    other = Imports::ZoteroOutputs.new("124").import(item, retrieved_at: Time.current)

    refute_equal original, other
    assert_equal "10.1234/proceedings", original.reload.doi
    assert_equal [ "Coastal restoration", nil ], other.values_at(:title, :doi)
    assert_equal "SECOND", other.source_identifiers.sole.external_id
  end

  test "extracts prefixed DOI tokens and maps supported item types" do
    chapter = import("key" => "CHAPTER", "data" => { "itemType" => "bookSection", "DOI" => "DOI: 10.1002/WSB108" })
    dataset = import("key" => "DATASET", "data" => { "itemType" => "dataset", "DOI" => "doi: http://dx.doi.org/10.7589/0090-3558-13.4.448" })

    assert_equal [ "book_chapter", "10.1002/wsb108" ], chapter.values_at(:kind, :doi)
    assert_equal [ "dataset", "10.7589/0090-3558-13.4.448" ], dataset.values_at(:kind, :doi)
  end

  test "imports conference papers as a distinct output kind" do
    paper = import("key" => "PAPER", "data" => { "itemType" => "conferencePaper", "title" => "Island restoration" })

    assert_equal "conference_paper", paper.reload.kind
  end

  test "retains a year for undated issues with the same title and ignores a URL without a DOI" do
    issue = { "itemType" => "journalArticle", "title" => "Regional highlights" }
    first = import("key" => "ISSUE1", "meta" => { "parsedDate" => "1998-00-00" },
      "data" => issue.merge("DOI" => "https://www.sciencedirect.com/science/article/pii/example"))
    second = import("key" => "ISSUE2", "data" => issue.merge("date" => "Spring 1999"))

    assert_equal [ nil, nil, 1998 ], first.values_at(:doi, :published_on, :published_year)
    assert_equal [ nil, nil, 1999 ], second.values_at(:doi, :published_on, :published_year)
  end

  test "a preprint and a published article with the same title and distinct DOIs remain separate" do
    preprint = import("key" => "PREPRINT", "data" => { "itemType" => "preprint", "title" => "Oak growth", "DOI" => "10.1234/preprint" })
    published = import("key" => "PUBLISHED", "data" => { "itemType" => "journalArticle", "title" => "Oak growth", "DOI" => "10.1234/published" })

    assert_equal [ "preprint", "10.1234/preprint" ], preprint.values_at(:kind, :doi)
    assert_equal [ "article", "10.1234/published" ], published.values_at(:kind, :doi)
    refute_equal preprint.id, published.id
  end

  private

  def import(item)
    @outputs.import(item, retrieved_at: Time.current)
  end
end
