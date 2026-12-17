namespace :matching do
  find_station = lambda do |task, args|
    station_id, activity_id = args.values_at(:station_id, :activity_id)
    unless [ station_id, activity_id ].all? { |id| id.to_s.match?(/\A[1-9]\d*\z/) }
      abort "Usage: bin/rails '#{task.name_with_args}'"
    end

    Station.find(station_id)
  rescue ActiveRecord::RecordNotFound => error
    abort error.message
  end

  build_query = lambda do |task, args|
    station = find_station.call(task, args)
    Matching::ActivityWorksQueryBuilder.new(station:, activity_id: args[:activity_id]).build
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

  desc "Search the DMP works index and save candidate matches for one station's research activity"
  task :save_activity, [ :station_id, :activity_id ] => :environment do |task, args|
    station = find_station.call(task, args)
    result = Matching::SearchByActivity.new.call(station:, activity_id: args[:activity_id])
    abort result.failure.last if result.failure?

    hits = result.value!
    save = Matching::SaveMatch.new
    failures = hits.filter_map do |hit|
      saved = save.call(hit)
      { id: hit.external_id, reason: saved.failure } if saved.failure?
    end
    puts JSON.pretty_generate({ hits: hits.size, saved: hits.size - failures.size, failures: })
    abort "Some activity hits could not be saved." if failures.any?
  end
end
