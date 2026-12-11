module Matching::WorksQuery
  # Keep the full display name and allow the indexed author to have middle names.
  module AuthorName
    def self.clause(person, label: "pi_name")
      full = { term: { "authors.full.keyword" => person.name } }
      parts = exact_parts(person.name)
      query = parts ? { dis_max: { queries: [ full, parts ] } } : full
      Matching::WorksQuery.author(label && "#{label}_#{person.id}", query)
    end

    def self.exact_parts(name)
      parts = name.squish.split
      return unless parts.size == 2 && parts.all? { |part| part.match?(/\A[[:alpha:]’'-]+\z/) }

      given, surname = parts
      fields = [ { term: { "authors.given_name.keyword" => given } }, { term: { "authors.surname.keyword" => surname } } ]
      { constant_score: { filter: { bool: { filter: fields } } } }
    end
    private_class_method :exact_parts
  end
end
