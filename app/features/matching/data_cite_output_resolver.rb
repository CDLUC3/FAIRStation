module Matching
  class DataCiteOutputResolver
    SOURCE_SYSTEM = "datacite"
    SOURCE_INSTANCE = "api.datacite.org"

    def initialize(candidate)
      @candidate = candidate
    end

    def find_or_create!(retrieved_at:)
      doi = @candidate.doi
      output = Output.lock.find_or_create_by!(doi:) do |record|
        record.assign_attributes(kind: "other", title: @candidate.title, url: "https://doi.org/#{doi}", retrieved_at:)
      end
      output.source_identifiers.find_or_create_by!(source_system: SOURCE_SYSTEM, source_instance: SOURCE_INSTANCE, external_id: doi)
      output
    end
  end
end
