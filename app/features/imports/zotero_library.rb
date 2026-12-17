module Imports
  class ZoteroLibrary
    def initialize(source:, client: Zotero::Client.new, archive: SourceArchive.new)
      @source = source
      @outputs = ZoteroOutputs.new(source.group_id)
      @client = client
      @archive = archive
    end

    def call
      snapshot = @client.top_items(group_id: @source.group_id)
      items = snapshot.collections.fetch(:pages).flatten
      retrieved_at = snapshot.metadata.fetch(:retrieved_at)
      @archive.capture(snapshot) do |paths|
        @source.station.with_lock { seed_items(items, retrieved_at: retrieved_at) }
        { processed: items.size, archive: paths.fetch(:snapshot) }
      end
    end

    private

    def seed_items(items, retrieved_at:)
      items.each do |item|
        output = @outputs.import(item, retrieved_at:)
        match = seed_match(output)
        evidence = match.match_evidence.find_or_initialize_by(pathway: "station", source_system: "zotero",
          source_instance: @source.group_id, external_id: item.fetch("key"))
        evidence.update!(retrieved_at:, signals: @source.signals)
      end
    end

    def seed_match(output)
      match = @source.station.candidate_matches.lock.find_or_initialize_by(output:)
      return match if !@source.trusted? && match.review_status != "pending"

      match.score = 1.0
      if @source.trusted? && match.review_status == "pending" && match.reviewed_at.nil?
        match.assign_attributes(review_status: "confirmed", reviewed_score: 1.0, reviewed_evidence: @source.signals)
      end
      match.save! if match.has_changes_to_save?
      match
    end
  end
end
