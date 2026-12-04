namespace :zotero do
  desc "Seed a configured public Zotero library in development (defaults to Quail Ridge)"
  task :seed, [ :library ] => :environment do |_, args|
    abort "Zotero seed runs only in FAIR Station development" unless Rails.env.development?

    config = Rails.application.config_for(:zotero_libraries).fetch((args[:library] || "quail_ridge").to_sym)
    station = SourceIdentifier.find_by!(record_type: "Station", **config.fetch(:station)).record
    source = Imports::ZoteroLibrarySource.new(station: station, **config.except(:station))
    result = Imports::ZoteroLibrary.new(source: source).call
    puts "Processed #{result.fetch(:processed)} Zotero items. Source archive: #{result.fetch(:archive)}"
  end
end

namespace :zotero do
  desc "Retry one pending or failed manager-confirmed export by its local export ID"
  task :deliver, [ :export_id ] => :environment do |_, args|
    export = ZoteroExport.find(args.fetch(:export_id))
    Exports::DeliverZotero.new(export).call
    abort export.last_error unless export.status == "delivered"
    puts "Delivered export #{export.id} to group #{export.group_id}"
  end
end
