module Matching
  # Each search has its own failure boundary. Always try the station name last.
  class Discover
    def initialize(activity_search: SearchByActivity.new, station_search: SearchByStation.new)
      @activity_search = activity_search
      @station_search = station_search
    end

    def call(station:)
      summary = { station_id: station.id, hits: 0, saved: 0, station_hits: nil,
        skipped_activity_ids: [], empty_activity_ids: [], full_page_activity_ids: [], failures: [] }
      station.research_activities.order(:id).ids.each do |activity_id|
        result = RunSearch.new.call(search: @activity_search, station:, activity_id:)
        record(summary, result, pathway: "activity", activity_id:)
      end
      record(summary, RunSearch.new.call(search: @station_search, station:), pathway: "station")
      summary
    end

    private

    def record(summary, result, **scope)
      page = result.value_or do |reason, detail|
        return report_failure(summary, scope, reason, detail) unless reason == :partial_save
        detail
      end
      record_hits(summary, scope[:activity_id], page[:hits])
      summary[:saved] += page[:saved]
      page[:failures].each { |failure| summary[:failures] << scope.merge(failure) }
    end

    def record_hits(summary, activity_id, hits)
      summary[:hits] += hits
      if activity_id
        summary[:empty_activity_ids] << activity_id if hits.zero?
        summary[:full_page_activity_ids] << activity_id if hits == ActivityWorksQueryBuilder::PAGE_SIZE
      else
        summary[:station_hits] = hits
      end
    end

    def report_failure(summary, scope, reason, message)
      if scope[:activity_id] && reason == :insufficient_evidence
        summary[:skipped_activity_ids] << scope[:activity_id]
      else
        summary[:failures] << scope.merge(reason:, message:)
      end
    end
  end
end
