require "test_helper"

class Matching::StationScorerTest < ActiveSupport::TestCase
  test "adds each distinct signal once" do
    scorer = Matching::StationScorer.new

    assert_equal 0, scorer.score([])
    assert_equal 3, scorer.score([ :station_name ])
    assert_equal 5, scorer.score([ :station_name, :context, :context ])
    assert_equal(-1, scorer.score([ :station_name, :exclusion ]))
    assert_equal 1, scorer.score([ :station_name, :context, :exclusion ])
  end

  test "uses the weights supplied to this scorer" do
    scorer = Matching::StationScorer.new(station_name: 1, context: 4, exclusion: -2)

    assert_equal 3, scorer.score([ :station_name, :context, :exclusion ])
  end
end
