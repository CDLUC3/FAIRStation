require "test_helper"

class DataCite::OutputsTest < ActiveSupport::TestCase
  test "creates one output and records one DataCite identity across DOI variants" do
    retrieved_at = Time.current
    lead = Matching::Lead.new(id: "10.1234/birds", doi: "https://doi.org/10.1234/BIRDS",
      title: "Bird survey", year: nil, evidence: [], score: 0)
    output = DataCite::Outputs.new(lead).find_or_create!(retrieved_at:)

    assert_equal [ "10.1234/birds", "Bird survey", "https://doi.org/10.1234/birds" ], output.values_at(:doi, :title, :url)
    assert_equal output, DataCite::Outputs.new(lead.with(doi: output.doi)).find_or_create!(retrieved_at:)
    assert_equal [ "datacite", "api.datacite.org", output.doi ],
      output.source_identifiers.sole.values_at(:source_system, :source_instance, :external_id)
  end
end
