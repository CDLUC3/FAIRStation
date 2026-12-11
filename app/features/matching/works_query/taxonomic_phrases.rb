module Matching::WorksQuery
  # Match each distinct multiword taxonomic keyword as a phrase in title or abstract_text.
  module TaxonomicPhrases
    def self.clauses(keywords)
      # Commas, semicolons, pipes, and newlines separate entries. Spaces stay within a phrase.
      phrases = keywords.to_s.split(/[,;|\n]/).map(&:squish).uniq
      # At least two whitespace-separated words must contain a letter. Digits or punctuation alone do not count.
      multiword = phrases.select { |phrase| phrase.split.count { |word| word.match?(/[[:alpha:]]/) } >= 2 }
      multiword.map.with_index { |phrase, index| Matching::WorksQuery.text_phrase("taxon_#{index}", phrase) }
    end
  end
end
