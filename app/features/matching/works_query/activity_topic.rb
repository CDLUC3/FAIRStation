module Matching::WorksQuery
  # Rank eligible works by distinctive activity terms and the strongest shared title phrase.
  module ActivityTopic
    MAX_QUERY_TERMS = 12
    MAX_TITLE_PHRASES = 64

    def self.clauses(activity)
      return [] if activity.description.blank? && activity.keywords.blank?

      text = [ activity.title, activity.keywords, activity.description ].compact.join("\n")
      phrases = title_phrases(text)
      clauses = [ { more_like_this: { fields: %w[title abstract_text], like: text, min_term_freq: 1, min_doc_freq: 2,
        max_query_terms: MAX_QUERY_TERMS, minimum_should_match: "1", _name: "activity_topic" } } ]
      clauses << { dis_max: { queries: phrases, boost: 4, _name: "topic_title_phrase" } } if phrases.any?
      clauses
    end

    def self.title_phrases(text)
      # Pair adjacent words within a phrase. Short words and punctuation break the sequence.
      runs = text.downcase.scan(/[[:alpha:]]+(?:[ -][[:alpha:]]+)*/)
      pairs = runs.flat_map { |run| run.split(/[ -]/).each_cons(2).select { |words| words.all? { |word| word.size >= 4 } } }
      pairs.uniq.first(MAX_TITLE_PHRASES).map { |words| { match_phrase: { title: words.join(" ") } } }
    end
    private_class_method :title_phrases
  end
end
