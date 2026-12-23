namespace :api do
  namespace :clients do
    find_client = lambda do
      id = ENV["CLIENT_ID"].to_s
      abort "Set CLIENT_ID to a positive integer" unless id.match?(/\A[1-9]\d*\z/)

      ApiClient.find(id)
    end

    rams_instance = lambda do
      connection = Imports::SourceConnection.load(ENV["CONNECTION"].to_s.strip)
      abort "Expected a RAMS connection" unless connection.adapter == "rams" && connection.source[:source_system] == "rams"

      connection.source.fetch(:source_instance)
    rescue KeyError
      abort "Set CONNECTION to a RAMS connection from config/sources.yml"
    end

    desc "Issue a token for NAME and its RAMS CONNECTION and print it once"
    task create: :environment do
      name = ENV["NAME"].to_s.strip
      abort "Set NAME to the calling application" if name.empty?
      client, token = ApiClient.issue!(name:, source_instance: rams_instance.call)
      puts "Created API client #{client.id} (#{client.name}) for RAMS installation #{client.source_instance}"
      puts "Token: #{token}"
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
