module Matching
  class OpenAlexOutputResolver
    SOURCE_SYSTEM = "openalex"
    SOURCE_INSTANCE = "api.openalex.org"

    def initialize(candidate)
      @id = candidate.id.to_s[%r{\A(?:https://openalex\.org/)?(W\d+)\z}i, 1]&.upcase
      @doi = Output.normalize_value_for(:doi, candidate.doi)
      @title = candidate.title
    end

    def resolve!(retrieved_at:)
      return unless @id

      identity = find_identity
      doi_owner = Output.lock.find_by(doi: @doi) if @doi
      return resolve_identified!(identity, doi_owner) if identity

      doi_owner || create_output!(retrieved_at)
    end

    private

    def find_identity
      SourceIdentifier.lock.find_by(source_system: SOURCE_SYSTEM, source_instance: SOURCE_INSTANCE,
        record_type: "Output", external_id: @id)
    end

    def resolve_identified!(identity, doi_owner)
      output = Output.lock.find(identity.record_id)
      return if doi_owner && doi_owner != output
      return if @doi && output.doi && @doi != output.doi

      output.update!(doi: @doi) if @doi && output.doi.nil?
      output
    end

    def create_output!(retrieved_at)
      output = Output.create!(kind: "other", title: @title, doi: @doi, url: "https://openalex.org/#{@id}", retrieved_at:)
      output.source_identifiers.create!(source_system: SOURCE_SYSTEM, source_instance: SOURCE_INSTANCE, external_id: @id)
      output
    end
  end
end
