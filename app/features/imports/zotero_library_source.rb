module Imports
  ZoteroLibrarySource = Data.define(:station, :group_id, :evidence_label) do
    def initialize(station:, group_id:, evidence_label:)
      super(station:, group_id: group_id.to_s, evidence_label:)
    end

    def publication_list
      PublicationList.new(station:, source_system: "zotero", source_instance: group_id, label: evidence_label)
    end
  end
end
