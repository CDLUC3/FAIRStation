module Imports
  # Source IDs establish identity. An asserted ORCID can flag a conflict,
  # but cannot authorize linking another source identity to an existing person.
  class PersonIdentity
    def initialize(identities:, people:)
      @identities = identities
      @people_by_orcid = Person.where(orcid: people.filter_map { |row| normalized_orcid(row) }).index_by(&:orcid)
    end

    def resolve(row)
      sourced = @identities.find(Person, row.external_id)
      orcid = available_orcid(row, sourced)
      if sourced&.orcid && orcid && sourced.orcid != orcid
        raise Error, "ORCID identity conflict for source person #{row.external_id}"
      end
      [ sourced, orcid || sourced&.orcid ]
    end

    def remember(person)
      @people_by_orcid[person.orcid] = person if person.orcid
    end

    private

    def available_orcid(row, sourced)
      orcid = normalized_orcid(row)
      holder = @people_by_orcid[orcid]
      return orcid unless holder && holder != sourced

      warn "Skipping duplicate ORCID for source person #{row.external_id}. Already assigned to FAIR Station person #{holder.id}."
      nil
    end

    def normalized_orcid(row) = Person.normalize_value_for(:orcid, row.attributes.fetch(:orcid))
  end
end
