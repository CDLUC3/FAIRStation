require "test_helper"

class DmpWorks::SearchResponseTest < ActiveSupport::TestCase
  COMPLETE = { took: 12, timed_out: false, _shards: { total: 2, successful: 2, failed: 0 },
               hits: { total: { value: 0, relation: "eq" }, hits: [] } }
  EMPTY_RESPONSE = { total: 0, total_relation: "eq", took_ms: 12, hits: [] }

  test "returns ranked works with author evidence and the exact total across pages" do
    work = { doi: "10.1234/test", title: "Fen", publication_date: "2020-01-01", work_type: "article" }
    author = { full: "Robin Fen", orcid: "0000-0000-0000-001X" }
    evidence = { matched_queries: [ "pi_name_with_context", "project_keyword_0" ], highlight: { title: [ "<em>Fen</em>" ] } }
    hit = { _id: "W1", _score: 18.72, _source: work.merge(authors: [ author.merge(extra: "omit") ], extra: "omit"), **evidence }
    payload = page([ hit, { _id: "W2", _score: nil, _source: { title: "Moss" } } ], total: 42)
    first = { id: "W1", score: 18.72, **work, authors: [ author ], **evidence }
    second = { id: "W2", score: nil, title: "Moss", matched_queries: [], highlight: {} }
    response = DmpWorks::SearchResponse.new(payload)
    assert_equal({ total: 42, total_relation: "eq", took_ms: 12, hits: [ first, second ] }, response.to_h)
  end

  test "keeps only names and ROR IDs for institutions listed on the work" do
    institutions = [ { name: "Fen University", ror: "https://ror.org/012345678" }, { name: "Moss Institute" } ]
    hit = { _id: "W1", _score: 1, _source: { institutions: institutions.map { |entry| entry.merge(extra: "omit") } },
            matched_queries: [ "pi_name_with_institution_42" ] }
    work = DmpWorks::SearchResponse.new(page([ hit ], total: 1)).to_h.fetch(:hits).sole
    assert_equal institutions, work.fetch(:institutions)
    assert_equal hit[:matched_queries], work.fetch(:matched_queries)
  end

  test "a page with no results can still report a lower bound on the number of matches" do
    payload = page([], total: 10_000, relation: "gte")
    response = DmpWorks::SearchResponse.new(payload)
    assert_equal EMPTY_RESPONSE.merge(total: 10_000, total_relation: "gte"), response.to_h
  end

  test "an untracked count is distinct from a zero count" do
    payload = COMPLETE.merge(hits: { hits: [] })
    response = DmpWorks::SearchResponse.new(payload, track_total: false)
    assert_equal EMPTY_RESPONSE.merge(total: nil, total_relation: nil), response.to_h
  end

  test "rejects invalid counts, missing timing and incomplete shard results" do
    [ COMPLETE.merge(took: nil), COMPLETE.merge(_shards: { total: 2, successful: 1, failed: 0 }),
      COMPLETE.merge(hits: { hits: [] }), COMPLETE.merge(hits: { hits: [], total: { value: -1, relation: "eq" } }),
      COMPLETE.merge(hits: { hits: [], total: { value: 2, relation: "unknown" } }) ].each do |payload|
      response = DmpWorks::SearchResponse.new(payload)
      assert_raises(DmpWorks::Client::Error) { response.to_h }
    end
  end

  test "rejects malformed works and evidence" do
    hit = { _id: "W1", _score: 1, _source: {} }
    [ hit.except(:_source), hit.except(:_id), hit.merge(_score: "bad"), hit.merge(_source: { authors: [ nil ] }),
      hit.merge(_source: { institutions: [ nil ] }), hit.merge(matched_queries: "bad"),
      hit.merge(highlight: { title: "bad" }) ].each do |invalid|
      payload = page([ invalid ], total: 1)
      response = DmpWorks::SearchResponse.new(payload)
      assert_raises(DmpWorks::Client::Error) { response.to_h }
    end
  end

  private

  def page(hits, total:, relation: "eq")
    COMPLETE.merge(hits: { total: { value: total, relation: }, hits: })
  end
end
