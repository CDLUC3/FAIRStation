namespace :matching do
  find_station = lambda do |task, args|
    unless args.extras.empty? && args.values_at(*task.arg_names).all? { |id| id.to_s.match?(/\A[1-9]\d*\z/) }
      abort "Usage: bin/rails '#{task.name_with_args}'"
    end

    Station.find(args[:station_id])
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

  station_search = lambda do |task, args|
    result = Matching::SearchByStation.new.call(station: find_station.call(task, args))
    result.value_or { |_, message| abort message }
  end

  desc "Preview OpenAlex works found by station name"
  task :preview_station, [ :station_id ] => :environment do |task, args|
    hits = station_search.call(task, args)
    puts JSON.pretty_generate(hits.map { |hit| hit.source.merge(work: hit.work, signals: hit.signals) })
  end

  save_hits = lambda do |hits|
    save = Matching::SaveMatch.new
    failures = hits.filter_map do |hit|
      saved = save.call(hit)
      { id: hit.external_id, reason: saved.failure } if saved.failure?
    end
    puts JSON.pretty_generate({ hits: hits.size, saved: hits.size - failures.size, failures: })
    abort "Some hits could not be saved." if failures.any?
  end

  desc "Save OpenAlex works found by station name"
  task :save_station, [ :station_id ] => :environment do |task, args|
    save_hits.call(station_search.call(task, args))
  end

  desc "Search the DMP works index and save candidate matches for one station's research activity"
  task :save_activity, [ :station_id, :activity_id ] => :environment do |task, args|
    station = find_station.call(task, args)
    result = Matching::SearchByActivity.new.call(station:, activity_id: args[:activity_id])
    save_hits.call(result.value_or { |_, message| abort message })
  end

  desc "Recalculate candidate scores for one station using saved evidence"
  task :rescore, [ :station_id ] => :environment do |task, args|
    station = find_station.call(task, args)
    score = Matching::ScoreMatch.new
    count = 0
    station.candidate_matches.preload(:match_evidence).find_each(batch_size: 100) do |candidate|
      count += 1
      next if candidate.score == Matching::ScoreMatch.calculate(candidate.match_evidence)

      # Recheck changed scores under lock in case a search saved new evidence during the scan.
      result = score.call(candidate)
      abort "Could not score candidate #{candidate.id}: #{result.failure.last}" if result.failure?
    end
    puts JSON.generate(rescored: count)
  end
end
