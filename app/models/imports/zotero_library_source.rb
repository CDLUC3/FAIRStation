module Imports
  ZoteroLibrarySource = Data.define(:station, :group_id, :evidence_label, :trusted?, :duplicates) do
    def initialize(station:, group_id:, evidence_label:, trusted: false, duplicates: [])
      super(station: station, group_id: group_id.to_s, evidence_label: evidence_label, trusted?: trusted, duplicates: duplicates)
    end

    def evidence
      [ { "signal" => "zotero_seed", "label" => evidence_label, "strength" => 1.0 } ]
    end
  end
end
