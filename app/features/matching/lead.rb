module Matching
  Lead = Data.define(:id, :doi, :title, :year, :evidence, :score) do
    def strong_lead?
      signals = evidence.map(&:signal)
      signals.include?(:station_name) && signals.include?(:context) && !signals.include?(:exclusion)
    end
  end
end
