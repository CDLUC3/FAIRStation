namespace :matching do
  desc "Preview OpenAlex matches for one station without saving records"
  task :preview, [ :station_name, :context, :exclusions, :aliases ] => :environment do |_, args|
    abort "Usage: bin/rails 'matching:preview[station name,context|context,exclusion|exclusion,alias|alias]'" if args[:station_name].blank?

    client = OpenAlex::Client.new(api_key: Rails.application.credentials.dig(:openalex, :api_key))
    scorer = Matching::StationScorer.new
    preview = Matching::StationPreview.new(client:, scorer:, name: args[:station_name],
      aliases: args[:aliases].to_s.split("|"), context: args[:context].to_s.split("|"), exclusions: args[:exclusions].to_s.split("|"))
    result = preview.call

    puts "OpenAlex dry run for #{args[:station_name]}"
    puts "Examined #{result.examined} of #{result.total} search hits across queries (including repeats). #{result.candidates.size} had a verifiable station-name match."
    result.candidates.each do |candidate|
      puts "\n[#{candidate.score}] #{candidate.title}#{" (#{candidate.year})" if candidate.year}"
      puts "  #{[ candidate.id, candidate.doi ].compact.join(' | ')}"
      candidate.evidence.each do |evidence|
        puts "  #{evidence.signal.to_s.humanize} in #{evidence.field} (#{format('%+d', scorer.weight_for(evidence.signal))}) — #{evidence.excerpt}"
      end
    end
  rescue OpenAlex::Client::Error, ArgumentError => error
    abort error.message
  end
end
