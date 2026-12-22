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
      list = @source.publication_list
      items.each do |item|
        output = @outputs.import(item, retrieved_at:)
        list.record!(output:, external_id: item.fetch("key"), retrieved_at:)
      end
    end
  end
end
