module Matching::WorksQuery
  # Match the complete display name against a single author's normalized keyword field.
  module AuthorName
    def self.clause(person, label: "pi_name")
      Matching::WorksQuery.author(label && "#{label}_#{person.id}", term: { "authors.full.keyword" => person.name })
    end
  end
end
