module Imports
  class ZoteroOutputs
    KINDS = { "journalArticle" => "article", "preprint" => "preprint", "thesis" => "dissertation",
              "report" => "report", "book" => "book", "bookSection" => "book_chapter", "dataset" => "dataset" }.freeze

    def initialize(group_id)
      @group_id = group_id
    end

    def import(item, retrieved_at:)
      identity = identity_for(item.fetch("key"))
      fields = attributes(item, retrieved_at: retrieved_at)
      doi_owner = Output.find_by(doi: fields[:doi]) if fields[:doi]
      output = identity.record || shared_output(doi_owner, fields) || Output.new
      refresh(output, fields, doi_owner)
      identity.update!(record: output) if identity.new_record?
      output
    end

    private

    def refresh(output, fields, doi_owner)
      return if output.persisted? && output.source_identifiers.where.not(source_system: "zotero", source_instance: @group_id).exists?

      # Preserve each Zotero identity and leave competing DOI claims in the archived snapshot.
      fields = fields.merge(doi: nil) if doi_owner && doi_owner != output
      output.update!(fields)
    end

    def identity_for(key)
      SourceIdentifier.find_or_initialize_by(source_system: "zotero", source_instance: @group_id,
        record_type: "Output", external_id: key)
    end

    def shared_output(output, fields)
      return unless output && output.doi == fields[:doi]
      zotero_identities = output.source_identifiers.where(source_system: "zotero")
      return unless zotero_identities.exists?
      return if zotero_identities.exists?(source_instance: @group_id)
      return unless fields[:title].present? && fields[:url].present?
      return unless %i[kind title url published_on].all? { |field| output[field] == fields[field] }
      return unless (output.published_year || output.published_on&.year) == fields[:published_year]

      output
    end

    def attributes(item, retrieved_at:)
      data = item.fetch("data")
      parsed_date = item.dig("meta", "parsedDate")
      published_on = full_date(parsed_date) || full_date(data["date"])
      published_year = published_on&.year || publication_year(parsed_date) || publication_year(data["date"])
      { kind: KINDS.fetch(data.fetch("itemType"), "other"), title: data["title"], doi: extract_doi(data["DOI"]),
        url: data["url"].presence, published_on: published_on, published_year: published_year, retrieved_at: retrieved_at }
    end

    def extract_doi(value)
      value.to_s[/\b10\.\d+(?:\.\d+)*\/\S+/]&.downcase&.unicode_normalize
    end

    def publication_year(value)
      value.to_s[/\b[1-9]\d{3}\b/]&.to_i
    end

    def full_date(value)
      Date.iso8601(value) if value.to_s.match?(/\A[1-9]\d{3}-\d{2}-\d{2}\z/)
    rescue Date::Error
      nil
    end
  end
end
