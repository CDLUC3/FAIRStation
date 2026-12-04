module Matching
  Lead = Data.define(:id, :doi, :title, :year, :evidence) do
    def score = evidence.sum(&:weight)

    def strong_lead?
      signals = evidence.map(&:signal)
      signals.include?(:station_name) && signals.include?(:context) && !signals.include?(:exclusion)
    end
  end
end
