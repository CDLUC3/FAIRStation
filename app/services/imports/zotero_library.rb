module Imports
  class ZoteroLibrary
    def initialize(station:, group_id:, evidence_label:, trusted: false, client: Zotero::Client.new, archive: SourceArchive.new)
      @station = station
      @group_id = group_id.to_s
      @outputs = ZoteroOutputs.new(@group_id)
      @evidence = [ { "signal" => "zotero_seed", "label" => evidence_label, "strength" => 1.0 } ]
      @trusted = trusted
      @client = client
      @archive = archive
    end

    def call
      snapshot = @client.top_items(group_id: @group_id)
      items = snapshot.collections.fetch(:pages).flatten
      retrieved_at = snapshot.metadata.fetch(:retrieved_at)
      @archive.capture(snapshot) do |paths|
        @station.with_lock { seed_items(items, retrieved_at: retrieved_at) }
        { processed: items.size, archive: paths.fetch(:snapshot) }
      end
    end

    private

    def seed_items(items, retrieved_at:)
      items.each { |item| seed_match(@outputs.import(item, retrieved_at: retrieved_at)) }
    end

    def seed_match(output)
      match = @station.candidate_matches.lock.find_or_initialize_by(output: output)
      return if !@trusted && match.persisted? && match.review_status != "pending"
      match.assign_attributes(score: 1.0, evidence: @evidence)
      if @trusted && match.review_status == "pending" && match.reviewed_at.nil?
        match.assign_attributes(review_status: "confirmed", reviewed_score: 1.0, reviewed_evidence: @evidence)
      end
      match.save!
    end
  end
end
