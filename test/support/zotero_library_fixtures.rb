module ZoteroLibraryFixtures
  extend ActiveSupport::Concern

  included do
    setup do
      @items = JSON.parse(file_fixture("zotero_items.json").read)
      @station = Station.create!(name: "First reserve")
      @config = { group_id: "123", evidence_label: "In the first library", trusted: true }
      @directory = Dir.mktmpdir
    end

    teardown { FileUtils.remove_entry(@directory) }
  end

  private

  def outputs
    SourceIdentifier.where(source_system: "zotero", source_instance: "123", record_type: "Output")
      .to_h { |identity| [ identity.external_id, identity.record ] }
  end

  def seed
    stubs = Faraday::Adapter::Test::Stubs.new do |stub|
      stub.get("/groups/#{@config.fetch(:group_id)}/items/top") { [ 200, { "Total-Results" => @items.size.to_s, "Last-Modified-Version" => "1" }, @items.to_json ] }
    end
    client = Zotero::Client.new(adapter: [ :test, stubs ])
    source = Imports::ZoteroLibrarySource.new(station: @station, **@config)
    Imports::ZoteroLibrary.new(source: source, client: client, archive: Imports::SourceArchive.new(directory: @directory)).call
  end
end
