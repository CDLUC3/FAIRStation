namespace :rams do
  desc "Import a RAMS connection and selected reserve into development, with a local source archive"
  task :sync, [ :connection, :reserve_id ] => :environment do |_, args|
    abort "RAMS test sync runs only in FAIR Station development" unless Rails.env.development?
    abort "Usage: bin/rails 'rams:sync[connection,reserve_id]'" if args[:connection].blank? || args[:reserve_id].blank?

    connection = Imports::SourceConnection.load(args[:connection])
    adapter = Imports::Rams::Adapter.new(connection: connection, reserve_id: args[:reserve_id])
    client = Rams::Client.new(token: connection.credential, base_url: connection.base_url)
    result = Imports::Sync.new(adapter: adapter, client: client).call
    result.fetch(:counts).each do |resource, counts|
      total_label = resource == "projects" ? "visit-linked" : "source"
      puts "#{resource}: pulled #{counts.fetch(:pulled)} / #{total_label} #{counts.fetch(:total)}"

      skipped_ids = counts[:http_404_ids]
      puts "Skipped projects (detail HTTP 404): #{skipped_ids.join(', ')}" if skipped_ids.present?
    end
    if result.fetch(:skipped_orcid_count).positive?
      puts "Skipped ORCID assignments: #{result.fetch(:skipped_orcid_count)} (import receipt #{result.fetch(:import_run_id)})"
    end
    puts "Imported records: #{result.fetch(:imported)}"
    puts "Local source archive: #{result.fetch(:evidence)}"
  end

  desc "List distinct skipped ORCID assignments observed for a RAMS connection"
  task :duplicate_orcids, [ :connection ] => :environment do |_, args|
    abort "Usage: bin/rails 'rams:duplicate_orcids[connection]'" if args[:connection].blank?
    source = Imports::SourceConnection.load(args[:connection]).source
    seen = Set.new
    ImportRun.where(source).find_each do |run|
      JSON.parse(File.read(run.metadata_path)).fetch("skipped_orcids", []).each do |claim|
        puts JSON.generate(claim) if seen.add?(claim)
      end
    rescue Errno::ENOENT
      warn "Missing archive metadata for import receipt #{run.id}: #{run.metadata_path}"
    end
  end
end
