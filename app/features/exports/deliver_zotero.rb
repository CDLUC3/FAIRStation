module Exports
  class DeliverZotero
    class Error < StandardError; end

    def initialize(export, adapter: Faraday.default_adapter, credentials: Rails.configuration.x.zotero_exports)
      @export = export
      @match = export.candidate_match
      @output = @match.output
      @credentials = credentials
      @adapter = adapter
    end

    def call
      return if @export.reload.status == "delivered"
      name, config = destination
      group = config.fetch(:group_id).to_s
      pin_destination!(group)
      @export.with_lock { deliver!(name, group) unless @export.status == "delivered" }
    rescue Error, Zotero::Client::Error => error
      @export.with_lock { @export.update!(status: "failed", last_error: error.message) unless @export.status == "delivered" }
    end

    private

    def pin_destination!(group)
      @export.with_lock do
        raise Error, "Configured destination changed" if @export.group_id && @export.group_id != group
        @export.update!(group_id: group) unless @export.group_id
      end
    end

    def deliver!(name, group)
      identities = @output.source_identifiers.where(source_system: "zotero", source_instance: group)
      deliver_item!(name, group, identities) unless identities.exists?
      @export.update!(status: "delivered", last_error: nil)
    end

    def destination
      libraries = Rails.application.config_for(:zotero_libraries).select do |_, library|
        @match.station.source_identifiers.exists?(library.fetch(:station))
      end
      raise Error, "Configure one Zotero destination for this reserve" unless libraries.one?
      libraries.first
    end

    def deliver_item!(name, group, identities)
      credential = @credentials[name]
      raise Error, "Configure the reserve write key and group" unless credential && credential[:group_id].to_s == group && credential[:api_key].present?
      writer = Zotero::Writer.new(api_key: credential[:api_key], adapter: @adapter)
      snapshot = writer.top_items(group_id: group)
      key = existing_key(snapshot.collections.fetch(:pages).flatten(1))
      key ||= writer.create!(group:, version: snapshot.metadata.fetch(:version), item: payload)
      attach_identity!(identities, key)
    end

    def attach_identity!(identities, key)
      owner = SourceIdentifier.find_by(source_system: "zotero", source_instance: @export.group_id, record_type: "Output", external_id: key)
      raise Error, "Library identity belongs to another output" if owner && owner.record_id != @output.id
      identities.find_or_create_by!(external_id: key)
    end

    def existing_key(items)
      marked = items.select { |item| item.dig("data", "extra").to_s.lines.map(&:chomp).include?(marker) }
      raise Error, "Several items carry this export identifier" if marked.many?
      return marked.first.fetch("key") if marked.one?
      raise Error, "Export key exists without its identifier" if items.any? { |item| item["key"] == @export.item_key }
      matching_doi_key(items)
    end

    def matching_doi_key(items)
      claims = items.select { |item| @output.doi && item_doi(item) == @output.doi }
      return if claims.empty?
      raise Error, "Conflicting library DOI claims require review" unless claims.one? && same_title?(claims.first)
      claims.first.fetch("key")
    end

    def item_doi(item)
      data = item.fetch("data")
      Imports::DoiExtractor.extract(data["DOI"]) || Imports::DoiExtractor.extract(data["extra"].to_s[/^DOI: (.+)$/i, 1])
    end

    def same_title?(item)
      title = @output.title.to_s.squish.downcase.unicode_normalize
      title.present? && title == item.dig("data", "title").to_s.squish.downcase.unicode_normalize
    end

    def marker = "FAIR Station export: #{@export.token}"

    def payload
      { key: @export.item_key, version: 0, itemType: Imports::ZoteroOutputs::KINDS.key(@output.kind) || "document", title: @output.title.to_s,
        date: (@output.published_on || @output.published_year).to_s, url: @output.url.to_s,
        extra: [ marker, ("DOI: #{@output.doi}" if @output.doi) ].compact.join("\n") }
    end
  end
end
