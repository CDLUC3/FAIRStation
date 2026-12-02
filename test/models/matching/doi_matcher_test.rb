require "test_helper"

class Matching::DoiMatcherTest < ActiveSupport::TestCase
  test "extracts the first DOI at a word boundary" do
    text = "X10.1234/embedded DOI: 10.1234.5/A-B 10.5678/second"

    assert_equal "10.1234.5/a-b", Matching::DoiMatcher.extract(text)
    assert_nil Matching::DoiMatcher.extract("DOI: 10.1234/")
  end
end
