class LeadSerializer
  def self.collection(candidates, station:, source:)
    ids = candidates.flat_map(&:match_evidence).filter_map(&:research_activity_id)
    projects = station.research_activities.where(id: ids).joins(:source_identifiers)
      .where(source_identifiers: source).select("research_activities.*, source_identifiers.external_id AS rams_id")
      .preload(activity_people: :person).index_by(&:id)
    candidates.map { |candidate| new(candidate, station, projects).as_json }
  end

  def initialize(candidate, station, projects)
    @candidate = candidate
    @station = station
    @rows = candidate.match_evidence.sort_by { |row| [ row.retrieved_at, row.id ] }.reverse
    @projects = projects.slice(*@rows.filter_map(&:research_activity_id).uniq.sort)
  end

  def as_json
    { match_id: @candidate.id, status:, score: @candidate.score, confidence: Matching::ReviewQueue.confidence(@candidate),
      first_found_at: @candidate.created_at, last_seen_at: @rows.first&.retrieved_at,
      output: citation, projects: @projects.values.map { |project| { rams_project_id: project.rams_id.to_i, title: project.title } },
      evidence:, deferral:, decision: }
  end

  private

  def status
    return "deferred" if @candidate.deferred_at?

    @candidate.review_status == "rejected" ? "dismissed" : @candidate.review_status
  end

  def deferral
    return unless @candidate.deferred_at?

    { note: @candidate.deferral_note, deferred_at: @candidate.deferred_at,
      deferred_by: { rams_user_id: @candidate.deferred_by_rams_user_id, name: @candidate.deferred_by_name } }
  end

  def decision
    return unless @candidate.decided_by_rams_user_id?

    { status:, rams_project_id: @candidate.rams_project_id, dismiss_reason: @candidate.dismiss_reason,
      note: @candidate.review_note, decided_at: @candidate.reviewed_at, zotero_status: nil,
      decided_by: { rams_user_id: @candidate.decided_by_rams_user_id, name: @candidate.decided_by_name } }
  end

  def citation
    output = @candidate.output
    { title: output.title, kind: output.kind, venue: latest("venue"), published_year: output.published_year,
      published_on: output.published_on, authors:, doi: output.doi,
      url: output.doi ? "https://doi.org/#{output.doi}" : output.url }
  end

  def latest(key)
    @rows.each do |row|
      return row.signals[key] if row.signals.is_a?(Hash) && row.signals[key].present?
    end
    nil
  end

  def authors
    Array(latest("authors")).filter_map do |author|
      next unless author.is_a?(Hash) && author["full"].is_a?(String) && author["full"].present?

      { name: author["full"], orcid: author["orcid"].to_s.delete_prefix("https://orcid.org/").presence }
    end
  end

  def evidence
    @rows.flat_map do |row|
      project = @projects[row.research_activity_id]
      LeadEvidenceSerializer.new(row, @station, project).as_json
    end.uniq
  end
end
