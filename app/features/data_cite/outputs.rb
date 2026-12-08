module DataCite
  class Outputs
    SOURCE_SYSTEM = "datacite"
    SOURCE_INSTANCE = "api.datacite.org"

    def initialize(candidate)
      @doi = Output.normalize_value_for(:doi, candidate.doi)
      @title = candidate.title
    end

    def find_or_create!(retrieved_at:)
      output = Output.lock.find_or_create_by!(doi: @doi) do |record|
        record.assign_attributes(kind: "other", title: @title, url: "https://doi.org/#{@doi}", retrieved_at:)
      end
      output.source_identifiers.find_or_create_by!(source_system: SOURCE_SYSTEM, source_instance: SOURCE_INSTANCE, external_id: @doi)
      output
    end
  end
end
