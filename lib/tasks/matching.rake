namespace :matching do
  find_station = lambda do |task, args|
    unless args.extras.empty? && args[:station_id].to_s.match?(/\A[1-9]\d*\z/)
      abort "Usage: bin/rails '#{task.name_with_args}'"
    end

    Station.find(args[:station_id])
  rescue ActiveRecord::RecordNotFound => error
    abort error.message
  end

  desc "Print unresolved discovery conflicts for one station as JSON Lines"
  task :conflicts, [ :station_id ] => :environment do |task, args|
    station = find_station.call(task, args)
    station.match_conflicts.unresolved.find_each { |conflict| puts conflict.to_json }
  end

  desc "Find and save works for a station's research activities and name"
  task :discover, [ :station_id ] => :environment do |task, args|
    station = find_station.call(task, args)
    summary = Matching::Discover.new.call(station:)
    puts JSON.pretty_generate(summary)
    abort "Some searches or saves failed." if summary[:failures].any?
  end
end
