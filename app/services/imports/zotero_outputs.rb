module Imports
  class ZoteroOutputs
    KINDS = { "journalArticle" => "article", "preprint" => "preprint", "thesis" => "dissertation",
              "report" => "report", "book" => "book" }.freeze

    def initialize(group_id)
      @group_id = group_id
    end

    def import(item, retrieved_at:)
      identity = identity_for(item.fetch("key"))
      fields = attributes(item, retrieved_at: retrieved_at)
      output = identity.record || shared_output(fields, identity) || Output.new
      refresh(output, fields, identity)
      identity.update!(record: output) if identity.new_record?
      output
    end

    private

    def refresh(output, fields, identity)
      if output.persisted? && output.source_identifiers.where.not(source_system: "zotero", source_instance: @group_id).exists?
        verify_shared_output!(output, fields, identity)
      else
        output.update!(fields)
      end
    end

    def identity_for(key)
      SourceIdentifier.find_or_initialize_by(source_system: "zotero", source_instance: @group_id,
        record_type: "Output", external_id: key)
    end

    def shared_output(fields, identity)
      return if fields[:doi].blank?
      output = Output.find_by(doi: fields[:doi])
      return unless output
      if output.source_identifiers.where(source_system: "zotero", source_instance: @group_id).exists?
        raise Error, "Unreviewed Zotero DOI collision for #{@group_id}/#{identity.external_id}"
      end
      raise Error, "DOI already belongs to an unlinked output" unless output.source_identifiers.where(source_system: "zotero").exists?
      output
    end

    def verify_shared_output!(output, fields, identity)
      agrees = fields[:doi].present? && fields[:title].present? && fields[:url].present? &&
        Output.normalize_value_for(:doi, fields[:doi]) == output.doi &&
        %i[kind title url published_on].all? { |field| output[field] == fields[field] }
      raise Error, "Zotero item #{@group_id}/#{identity.external_id} requires identity review" unless agrees
    end

    def attributes(item, retrieved_at:)
      data = item.fetch("data")
      { kind: KINDS.fetch(data.fetch("itemType"), "other"), title: data["title"], doi: data["DOI"],
        url: data["url"].presence, published_on: full_date(item.dig("meta", "parsedDate") || data["date"]),
        retrieved_at: retrieved_at }
    end

    def full_date(value)
      Date.iso8601(value) if value.to_s.match?(/\A\d{4}-\d{2}-\d{2}\z/)
    rescue Date::Error
      nil
    end
  end
end
