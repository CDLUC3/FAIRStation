class LeadEvidenceSerializer
  TOPIC = /\A(?:activity_topic|topic_title_phrase|taxon_\d+|project_keyword_\d+)\z/

  def initialize(row, station, project)
    @station = station
    @project = project
    @source = row.source_system == "dmp_works" ? "FAIR Station Matching" : row.source_system
    @signals = row.signals.is_a?(Hash) ? row.signals : {}
    @queries = Array(@signals["matched_queries"]).grep(String)
    @members = project ? project.activity_people.group_by(&:person_id) : {}
  end

  def as_json
    @queries.filter_map { |query| signal_for(query) }.uniq
  end

  private

  def signal_for(query)
    case query
    when "station_name" then station_match(query)
    when "activity_title" then topic_match(query, "activity_title")
    when TOPIC then topic_match(query, "topic") if query == topics.first
    when "two_team_authors" then team_match(query)
    when /\Api_(orcid|name|name_with_institution)_(\d+)\z/ then investigator(query, $1, $2.to_i)
    end
  end

  def item(signal, group, query, details)
    rules = Matching::ScoreMatch::POINTS.fetch(group)
    points = rules.find { |pattern, _| pattern === query }.last
    { signal:, points:, rams_project_id: @project&.rams_id&.to_i, source: @source, details: }
  end

  def station_match(query)
    details = { station_name: @signals["station_name"] || @station.name }
    details[:highlights] = highlights if highlights.present?
    item("station_name", :station, query, details)
  end

  def highlights
    value = @signals["highlight"]
    value.is_a?(Hash) ? value.slice("title", "abstract_text") : {}
  end

  def topics
    @topics ||= @queries.grep(TOPIC)
  end

  def topic_match(query, signal)
    matches = signal == "activity_title" ? [ query ] : topics
    item(signal, :topic, query, matched_on: matches, highlights:)
  end

  def team_match(query)
    people = @queries.filter_map do |name|
      id = name[/\Ateam_name_(\d+)\z/, 1]
      person(@members[id.to_i].first) if id && @members.key?(id.to_i)
    end
    item("team_authors", :team, query, people:) if people.size >= 2
  end

  def person(role)
    { name: role.person.name, orcid: role.person.orcid }
  end

  def investigator(query, kind, id)
    roles = @members.fetch(id, []).select(&:is_principal_investigator?)
    return if roles.empty?

    details = { person: person(roles.first) }
    return item("pi_#{kind}", :investigator, query, details) unless kind == "name_with_institution"

    item("pi_institution", :institution, query, details.merge(institution: institution(roles)))
  end

  def institution(roles)
    institutions = Array(@signals["institutions"]).grep(Hash)
    match = institutions.find { |entry| roles.any? { |role| matches_institution?(role, entry) } }
    return unless match

    ror = ror_id(match["ror"])
    { name: match["name"], ror: ror.present? ? "https://ror.org/#{ror}" : nil }
  end

  def matches_institution?(role, entry)
    ror = ror_id(role.affiliation_ror_id)
    return ror == ror_id(entry["ror"]) if ror.present?

    role.affiliation_name.present? && entry["name"] == role.affiliation_name.squish
  end

  def ror_id(value)
    value.to_s.strip.downcase.delete_prefix("https://ror.org/").delete_suffix("/")
  end
end
