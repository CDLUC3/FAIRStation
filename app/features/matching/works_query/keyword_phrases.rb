module Matching::WorksQuery
  # Keep whole keyword phrases, including accented words.
  module KeywordPhrases
    MAX_PROJECT_PHRASES = 12

    def self.multiword(keywords)
      # Commas, semicolons, pipes, and newlines separate entries. Spaces stay within a phrase.
      phrases = keywords.to_s.split(/[,;|\n]/).map(&:squish).uniq
      # At least two whitespace-separated words must contain a letter. Digits or punctuation alone do not count.
      phrases.select { |phrase| phrase.split.count { |word| word.match?(/[[:alpha:]]/) } >= 2 }
    end

    def self.taxa(keywords)
      multiword(keywords).map.with_index { |phrase, index| Matching::WorksQuery.text_phrase("taxon_#{index}", phrase) }
    end

    def self.project(keywords)
      phrases = multiword(keywords).select { |phrase| project_phrase?(phrase) }.uniq(&:downcase)
      phrases.first(MAX_PROJECT_PHRASES).map.with_index do |phrase, index|
        { bool: { _name: "project_keyword_#{index}", filter: [ Matching::WorksQuery.text_phrase(nil, phrase) ] } }
      end
    end

    # Some RAMS keyword fields contain pasted descriptions and contact details.
    def self.project_phrase?(phrase)
      words = phrase.split
      words.size <= 6 && !phrase.include?("@") && words.count { |word| word.match?(/[[:alpha:]]{3}/) } >= 2
    end
    private_class_method :project_phrase?
  end
end
