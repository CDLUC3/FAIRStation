namespace :api do
  namespace :clients do
    find_client = lambda do
      id = ENV["CLIENT_ID"].to_s
      abort "Set CLIENT_ID to a positive integer" unless id.match?(/\A[1-9]\d*\z/)

      ApiClient.find(id)
    end

    # Operators use UC Nature RAMS IDs, never local FAIR Station primary keys.
    assigned_stations = lambda do
      ids = ENV["RESERVE_IDS"].to_s.split(",", -1).map(&:strip).uniq
      abort "Set RESERVE_IDS to comma-separated RAMS IDs" if ids.empty? || ids.any? { |id| !id.match?(/\A[1-9]\d{0,18}\z/) }

      source = Imports::SourceConnection.load(:ucnature).source
      stations = Station.joins(:source_identifiers).where(source_identifiers: source.merge(external_id: ids)).distinct.to_a
      abort "Every reserve must map to a distinct UC Nature station" unless stations.size == ids.size
      stations
    end

    desc "Issue a token for NAME and RESERVE_IDS and print it once"
    task create: :environment do
      name = ENV["NAME"].to_s.strip
      abort "Set NAME to the calling application" if name.empty?
      client, token = ApiClient.issue!(name:, stations: assigned_stations.call)
      puts "Created API client #{client.id} (#{client.name})"
      puts "Token: #{token}"
    end

    desc "Replace all grants for CLIENT_ID with RESERVE_IDS without changing the token"
    task assign: :environment do
      client = find_client.call
      client.with_lock { client.stations = assigned_stations.call }
      puts "Updated grants for API client #{client.id}"
    end

    desc "Invalidate the old token for CLIENT_ID and print its replacement once"
    task rotate: :environment do
      client = find_client.call
      puts "Token: #{client.rotate_token!}"
    end

    desc "Disable CLIENT_ID immediately"
    task deactivate: :environment do
      client = find_client.call
      client.update!(active: false)
      puts "Deactivated API client #{client.id}"
    end
  end
end
