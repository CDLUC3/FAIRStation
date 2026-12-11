module Matching::WorksQuery
  # Boost a work when at least two distinct activity team names appear among its authors.
  module TeamAuthors
    def self.clause(activity)
      people = activity.people.order(:id).uniq { |person| ActiveSupport::Inflector.transliterate(person.name).squish.downcase }
      return if people.size < 2

      authors = people.map { |person| AuthorName.clause(person, label: "team_name") }
      { constant_score: { _name: "two_team_authors", filter: { bool: { should: authors, minimum_should_match: 2 } } } }
    end
  end
end
