module Zotero
  class Writer < Client
    def create!(group:, version:, item:)
      response = @connection.post("/groups/#{Integer(group)}/items", [ item ].to_json,
        "Content-Type" => "application/json", "If-Unmodified-Since-Version" => Integer(version).to_s)
      raise Error, "Zotero write returned HTTP #{response.status}" unless response.status == 200
      key = JSON.parse(response.body).dig("successful", "0", "key")
      raise Error, "Zotero did not confirm item creation" unless key == item.fetch(:key)
      key
    rescue Faraday::Error, JSON::ParserError, TypeError, ArgumentError
      raise Error, "Zotero write response unavailable"
    end
  end
end
