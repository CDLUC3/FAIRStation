namespace :matching do
  desc "Print a works-index query for one station's research activity"
  task :works_query, [ :station_id, :activity_id ] => :environment do |_, args|
    unless [ args[:station_id], args[:activity_id] ].all? { |id| id.to_s.match?(/\A[1-9]\d*\z/) }
      abort "Usage: bin/rails 'matching:works_query[station_id,activity_id]'"
    end

    station = Station.find(args[:station_id])
    document = Matching::ActivityWorksQueryBuilder.new(station:, activity_id: args[:activity_id]).build
    puts JSON.pretty_generate(document)
  rescue ActiveRecord::RecordNotFound, Matching::ActivityWorksQueryBuilder::InsufficientEvidence => error
    abort error.message
  end
end

namespace :matching do
  desc "Search the DMP works index for one station's research activity"
  task :preview_activity, [ :station_id, :activity_id ] => :environment do |_, args|
    unless [ args[:station_id], args[:activity_id] ].all? { |id| id.to_s.match?(/\A[1-9]\d*\z/) }
      abort "Usage: bin/rails 'matching:preview_activity[station_id,activity_id]'"
    end

    station = Station.find(args[:station_id])
    document = Matching::ActivityWorksQueryBuilder.new(station:, activity_id: args[:activity_id]).build
    hits = DmpWorks::Client.new.search(document)
    puts JSON.pretty_generate(hits)
  rescue ActiveRecord::RecordNotFound, Matching::ActivityWorksQueryBuilder::InsufficientEvidence, DmpWorks::Client::Error => error
    abort error.message
  end
end
