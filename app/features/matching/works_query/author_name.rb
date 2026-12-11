module Matching::WorksQuery
  # Match the complete display name against a single author's normalized keyword field.
  module AuthorName
    def self.clause(person)
      Matching::WorksQuery.author("pi_name_#{person.id}", term: { "authors.full.keyword" => person.name })
    end
  end
end
