require "test_helper"

class Matching::WorksQuery::ActivityTopicTest < ActiveSupport::TestCase
  test "blank activity text adds no topic clauses" do
    assert_empty Matching::WorksQuery::ActivityTopic.clauses(ResearchActivity.new(title: " ", keywords: "\n"))
  end

  test "a title alone supplies topic terms and shared two-word phrases" do
    activity = ResearchActivity.new(title: "Survey of peat moss", keywords: " ")
    terms, phrases = Matching::WorksQuery::ActivityTopic.clauses(activity)
    assert_equal activity.title, terms.dig(:more_like_this, :like)
    assert_equal "peat moss", phrases.dig(:dis_max, :queries).sole.dig(:match_phrase, :title)
  end

  test "selects distinctive terms and matches distinct adjacent title phrases" do
    activity = ResearchActivity.new(title: "Survey", keywords: "peat moss", description: "Peat moss; fire on seed banks.")
    terms, phrases = Matching::WorksQuery::ActivityTopic.clauses(activity)
    assert_includes terms.dig(:more_like_this, :like), "Peat moss; fire on seed banks."
    assert_equal %w[title abstract_text], terms.dig(:more_like_this, :fields)
    titles = phrases.dig(:dis_max, :queries).map { |q| q.dig(:match_phrase, :title) }
    assert_equal 1, titles.count("peat moss")
    assert_includes titles, "seed banks"
    assert_not_includes titles, "fire seed"
    assert_not_includes titles, "survey peat"
  end

  test "bounds the number of title clauses in a long narrative" do
    text = ("aaaa".."aadz").to_a.join(" ")
    _, phrases = Matching::WorksQuery::ActivityTopic.clauses(ResearchActivity.new(description: text))
    assert_equal Matching::WorksQuery::ActivityTopic::MAX_TITLE_PHRASES, phrases.dig(:dis_max, :queries).size
  end
end
