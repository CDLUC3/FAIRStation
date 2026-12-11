module RamsClientStubs
  private

  def client_for(responses, resource: "projects")
    @requests = []
    @stubs = Faraday::Adapter::Test::Stubs.new
    responses.each do |response|
      stub_response(resource, response, responses.size)
    end
    Rams::Client.new(token: "test-secret", base_url: "https://rams.example/api/v1/", adapter: [ :test, @stubs ])
  end

  def stub_response(resource, response, limit)
    @stubs.get("/api/v1/#{resource}") do |env|
      @requests << env
      raise "Unexpected HTTP request" if @requests.size > limit
      response.respond_to?(:call) ? response.call : response
    end
  end
end
