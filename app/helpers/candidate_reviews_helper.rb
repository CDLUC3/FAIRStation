module CandidateReviewsHelper
  def review_source_url(match)
    evidence = match.review_evidence
    if evidence.is_a?(Hash) && evidence["source_system"] == "openalex"
      id = evidence["source_id"].to_s[%r{\A(?:https://openalex\.org/)?(W\d+)\z}i, 1]
      return "https://openalex.org/#{id}" if id
    end
    return "https://doi.org/#{match.output.doi}" if match.output.doi.present?
    match.output.url if match.output.url.to_s.match?(%r{\Ahttps?://}i)
  end
end
