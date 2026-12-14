module Imports
  # Source IDs establish identity. An asserted ORCID can flag a conflict,
  # but cannot authorize linking another source identity to an existing person.
  class PersonIdentity
    attr_reader :skipped_orcids

    def initialize(identities:, people:)
      @skipped_orcids = []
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

      skipped_orcids << { orcid: orcid, skipped_source_id: row.external_id.to_s, holder_person_id: holder.id,
        holder_source_ids: @identities.source_ids(holder) }
      nil
    end

    def normalized_orcid(row) = Person.normalize_value_for(:orcid, row.attributes.fetch(:orcid))
  end
end
