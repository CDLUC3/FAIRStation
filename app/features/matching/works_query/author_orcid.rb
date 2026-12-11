module Matching::WorksQuery
  # Match a person's ORCID against authors.orcid in bare or URL form.
  module AuthorOrcid
    def self.clause(person)
      return if person.orcid.blank?

      identifiers = [ person.orcid, "https://orcid.org/#{person.orcid}" ]
      Matching::WorksQuery.author("pi_orcid_#{person.id}", terms: { "authors.orcid" => identifiers })
    end
  end
end
