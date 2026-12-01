module Imports
  ZoteroLibrarySource = Data.define(:station, :group_id, :evidence_label, :trusted) do
    def initialize(station:, group_id:, evidence_label:, trusted: false)
      super(station: station, group_id: group_id.to_s, evidence_label: evidence_label, trusted: trusted)
    end

    alias_method :trusted?, :trusted

    def evidence
      [ { "signal" => "zotero_seed", "label" => evidence_label, "strength" => 1.0 } ]
    end
  end
end
