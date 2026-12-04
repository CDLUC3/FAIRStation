require "test_helper"

class Matching::LiteralPhraseMatcherTest < ActiveSupport::TestCase
  test "matches a literal phrase ignoring case and returns its position" do
    matcher = Matching::LiteralPhraseMatcher.new
    match = matcher.match("At (MT. SHASTA), California", "Mt. Shasta")

    assert_equal "MT. SHASTA", match[0]
    assert_equal [ 4, 14 ], match.offset(0)
    assert_nil matcher.match("At MtX Shasta", "Mt. Shasta")
    assert_nil matcher.match("Quail Ridgeview", "Quail Ridge")
  end
end
