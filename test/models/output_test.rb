require "test_helper"

class OutputTest < ActiveSupport::TestCase
  test "an article without a DOI can be identified by its provider" do
    output = Output.create!(kind: "article")
    identifier = output.source_identifiers.create!(source_system: "catalog", source_instance: "public", external_id: "42")
    assert_equal output, identifier.reload.record
  end

  test "normalizes DOIs and rejects duplicate works with the same DOI" do
    output = Output.create!(kind: "article", doi: " HTTPS://DOI.ORG/10.1234/OAK ")
    assert_equal "10.1234/oak", output.doi

    duplicate = Output.new(kind: "dataset", doi: "10.1234/oak")
    assert_not duplicate.valid?
    assert duplicate.errors[:doi].any?
    assert_raises ActiveRecord::RecordNotUnique do
      Output.insert_all!([ { kind: "dataset", doi: "10.1234/oak" } ])
    end
  end

  test "compares typographic variants without rewriting titles or dropping meaningful punctuation" do
    title = "Café’s oak‐forest ( <I>Quercus</I> ) : Sites , 1‑2 ."
    work = Output.new(title:)
    assert work.same_title?("Cafe\u0301's oak-forest (Quercus): Sites, 1-2.")
    assert_equal title, work.title
    refute work.same_title?("Café's oak-forest (Quercus): Sites, 12.")
    refute Output.new(title: "<i></i>").same_title?(nil)
  end

  test "compares subscript digits without dropping formula numbers or joining words" do
    assert Output.new(title: "₀₁₂₃₄₅₆₇₈₉").same_title?("0123456789")
    work = Output.new(title: "CO₂ enrichment")
    refute work.same_title?("CO enrichment")
    refute work.same_title?("CO3 enrichment")
    assert work.same_title?("CO 2 enrichment")
    refute Output.new(title: "Part 2").same_title?("Part2")
    refute Output.new(title: "A thing").same_title?("Athing")
  end

  test "allows multiple outputs without DOIs" do
    Output.create!(kind: "article")
    output = Output.create!(kind: "dataset", doi: " ")

    assert_nil output.doi
  end

  test "accepts and normalizes DMP Tool work types" do
    %w[DISSERTATION REPORT BOOK_CHAPTER SOFTWARE PHYSICAL_OBJECT OTHER].each do |kind|
      assert_equal kind.downcase, Output.create!(kind: kind).reload.kind
    end
  end

  test "both model saves and bulk writes reject an unknown kind" do
    assert_not Output.new(kind: "station").valid?
    assert_raises ActiveRecord::StatementInvalid do
      Output.insert_all!([ { kind: "station" } ])
    end
  end
end
