require "test_helper"

class OpenAlex::OutputsTest < ActiveSupport::TestCase
  test "records the OpenAlex identity for a work without a DOI" do
    output = find_output("https://openalex.org/W1")

    assert_nil output.doi
    assert_equal [ "openalex", "api.openalex.org", "W1" ],
      output.source_identifiers.sole.values_at(:source_system, :source_instance, :external_id)
  end

  test "fills in a later DOI on the same output and retains it on subsequent hits" do
    output = find_output("https://openalex.org/W1")

    assert_equal output, find_output("W1", doi: "https://doi.org/10.1234/LATER")
    assert_equal output, find_output("W1")
    assert_equal "10.1234/later", output.reload.doi
  end

  test "reuses a DOI owner when a later OpenAlex hit omits the DOI" do
    existing = Output.create!(kind: "article", doi: "10.1234/seeded")

    assert_equal existing, find_output("W1", doi: existing.doi)
    assert_equal existing, find_output("W1")
  end

  private

  def find_output(id, doi: nil)
    lead = Matching::Lead.new(id:, doi:, title: "Quail Ridge in Napa", year: 2024, evidence: [], score: 0)
    OpenAlex::Outputs.new(lead).find_or_create!(retrieved_at: Time.current)
  end
end
