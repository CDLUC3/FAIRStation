module RamsLeads
  extend ActiveSupport::Concern

  REVIEWER = { rams_user_id: 12, name: "Pat Manager" }.freeze

  included do
    setup do
      @station = station(27)
      @client, @token = ApiClient.issue!(name: "RAMS", source_instance: "ucnature")
      @headers = { "Authorization" => "Bearer #{@token}" }
      @path = "/api/v1/reserves/27/leads"
    end
  end

  def list(**params)
    get(@path, headers: @headers, params:)
    response.parsed_body
  end

  def show_lead(match)
    get "/api/v1/leads/#{match.id}", headers: @headers, params: { rams_reserve_id: 27 }
    response.parsed_body
  end

  def review(match, status, **options)
    params = { rams_reserve_id: 27, status:, decided_by: REVIEWER }.merge(options)
    post "/api/v1/leads/#{match.id}/decision", headers: @headers, params:, as: :json
    response.parsed_body
  end

  def example(name)
    JSON.parse(file_fixture("rams/#{name}.json").read)
  end

  def station(id, instance: "ucnature")
    Station.create!(name: "Quail Ridge Reserve").tap { |station| identify(station, id, instance:) }
  end

  def identify(record, id, instance: "ucnature")
    record.source_identifiers.create!(source_system: "rams", source_instance: instance, external_id: id.to_s)
  end

  def candidate(station: @station, score: 0.4, kind: "article", title: "Oaks")
    output = Output.create!(kind:, title:, published_year: 2026)
    match = station.candidate_matches.create!(output:, score:)
    match.match_evidence.create!(pathway: "station", source_system: "openalex", source_instance: "test",
      external_id: "W1", retrieved_at: Time.current, signals: { matched_queries: [ "station_name" ] })
    match
  end

  def activity_evidence(match, project, **signals)
    match.match_evidence.create!(research_activity: project, pathway: "activity", source_system: "dmp_works",
      source_instance: "test", external_id: "1", retrieved_at: Time.current, signals:)
  end

  def project_with_pi
    @project = ResearchActivity.create!(title: "Oak recovery after fire", stations: [ @station ])
    identify(@project, 4201)
    identify(@project, 987, instance: "other")
    @pi = Person.create!(name: "Maya Chen", orcid: "0000-0000-0000-0001")
    @project.activity_people.create!(person: @pi, is_principal_investigator: true,
      affiliation_name: "UC Davis", affiliation_ror_id: "https://ror.org/abc")
  end

  def oak_candidate
    project_with_pi
    match = candidate(score: 0.7)
    match.output.update!(doi: "10.5555/example.quail.101", published_on: "2026-06-03")
    activity_evidence(match, @project, matched_queries: [ "pi_orcid_#{@pi.id}" ],
      authors: [ { full: @pi.name, orcid: @pi.orcid }, { full: "Sam Rivera" } ])
    match
  end
end
