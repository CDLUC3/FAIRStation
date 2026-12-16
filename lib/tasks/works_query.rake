namespace :matching do
  build_query = lambda do |task, args|
    station_id, activity_id = args.values_at(:station_id, :activity_id)
    unless [ station_id, activity_id ].all? { |id| id.to_s.match?(/\A[1-9]\d*\z/) }
      abort "Usage: bin/rails '#{task.name_with_args}'"
    end

    station = Station.find(station_id)
    Matching::ActivityWorksQueryBuilder.new(station:, activity_id:).build
  rescue ActiveRecord::RecordNotFound, Matching::ActivityWorksQueryBuilder::InsufficientEvidence => error
    abort error.message
  end

  desc "Print a works-index query for one station's research activity"
  task :works_query, [ :station_id, :activity_id ] => :environment do |task, args|
    puts JSON.pretty_generate(build_query.call(task, args))
  end

  desc "Search the DMP works index for one station's research activity"
  task :preview_activity, [ :station_id, :activity_id ] => :environment do |task, args|
    document = build_query.call(task, args)
    preview = DmpWorks::Client.new.search(document)
    puts JSON.pretty_generate(preview)
  rescue DmpWorks::Client::Error => error
    abort error.message
  end
end
