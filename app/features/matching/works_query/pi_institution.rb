module Matching::WorksQuery
  # Institutions belong to the work. Only pair each PI's name with their own RAMS memberships.
  module PiInstitution
    PLACEHOLDERS = [ "no institution selected", "unaffiliated with any institution" ].freeze

    def self.clause(person, memberships)
      terms = memberships.filter_map { |membership| institution(membership) }.uniq
      return if terms.empty?

      query = terms.one? ? terms.first : { bool: { should: terms, minimum_should_match: 1 } }
      institution = { nested: { path: "institutions", query: } }
      author = AuthorName.clause(person, label: nil)
      { bool: { _name: "pi_name_with_institution_#{person.id}", filter: [ author, institution ] } }
    end

    def self.institution(membership)
      ror = membership.affiliation_ror_id.to_s.strip.downcase.delete_prefix("https://ror.org/").delete_suffix("/")
      return { terms: { "institutions.ror" => [ ror, "https://ror.org/#{ror}" ] } } if ror.present?

      name = membership.affiliation_name.to_s.squish
      return if name.empty? || PLACEHOLDERS.include?(name.downcase)

      { terms: { "institutions.name.keyword" => [ name ] } }
    end
    private_class_method :institution
  end
end
