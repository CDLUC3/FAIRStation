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
      by_key = items.index_by { |item| item.fetch("key") }
      @source.duplicates.each { |rule| seed_duplicate(by_key, rule, retrieved_at: retrieved_at) }
      by_key.each_value { |item| seed_match(@outputs.import(item, retrieved_at: retrieved_at)) }
    end

    def seed_duplicate(by_key, rule, retrieved_at:)
      duplicate = by_key.delete(rule.fetch(:alias))
      return unless duplicate
      primary = by_key.delete(rule.fetch(:canonical))
      raise Error, "Missing canonical Zotero item #{rule[:canonical]}" unless primary
      seed_match(@outputs.import_duplicate(primary, duplicate, rule.fetch(:doi), retrieved_at: retrieved_at))
    end

    def seed_match(output)
      match = @source.station.candidate_matches.lock.find_or_initialize_by(output: output)
      return if !@source.trusted? && match.persisted? && match.review_status != "pending"
      match.assign_attributes(score: 1.0, evidence: @source.evidence)
      if @source.trusted? && match.review_status == "pending" && match.reviewed_at.nil?
        match.assign_attributes(review_status: "confirmed", reviewed_score: 1.0, reviewed_evidence: @source.evidence)
      end
      match.save!
    end
  end
end
