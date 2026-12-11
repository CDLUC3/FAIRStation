require "test_helper"
require_relative "../../support/rams_client_stubs"

class Rams::ClientTest < ActiveSupport::TestCase
  include RamsClientStubs

  def page(number, ids, total: 2)
    payload = { data: ids.map { |id| { id: id } }, meta: { page: number, per_page: 1, total_pages: 2, total_count: total } }
    [ 200, {}, payload.to_json ]
  end

  test "paginates using metadata and authenticates read-only HTTPS requests" do
    client = client_for([ page(1, [ 27 ]), page(2, [ 28 ]) ])
    rows = client.collection("projects", reserve_id: 27)
    assert_equal [ 27, 28 ], rows.fetch("data").map { |row| row.fetch("id") }
    assert_equal 2, rows.fetch("total_count")
    assert_equal 2, @requests.size
    @requests.each_with_index do |request, i|
      assert_authenticated_get(request)
      assert_page_options(request, i)
    end
    @stubs.verify_stubbed_calls
  end

  test "rejects duplicate IDs, incomplete pages and counts changing mid-pull" do
    [ [ page(1, [ 27 ]), page(2, [ 27 ]) ],
      [ page(1, [ 27 ]), page(2, []) ],
      [ page(1, [ 27 ]), page(2, [ 28 ], total: 3) ] ].each do |responses|
      assert_raises(Rams::Error) { client_for(responses).collection("projects") }
    end
  end

  test "empty collections stop after the first page" do
    payload = { data: [], meta: { page: 1, per_page: 100, total_pages: 0, total_count: 0 } }
    client = client_for([ [ 200, {}, payload.to_json ] ], resource: "institutions")
    assert_equal({ "data" => [], "total_count" => 0 }, client.collection("institutions"))
    assert_equal 1, @requests.size
  end

  test "rejects malformed records and pagination metadata" do
    [ { data: nil, meta: {} },
      { data: [ nil ], meta: { page: 1, per_page: 100, total_pages: 1, total_count: 1 } },
      { data: [], meta: { page: 1, per_page: 0, total_pages: 0, total_count: 0 } } ].each do |payload|
      assert_raises(Rams::Error) { client_for([ [ 200, {}, payload.to_json ] ]).collection("projects") }
    end
  end

  test "fetches individual records through the same authenticated connection" do
    client = client_for([ [ 200, {}, { data: { id: 27, title: "Project" } }.to_json ] ], resource: "projects/27")
    assert_equal({ "id" => 27, "title" => "Project" }, client.record("projects", 27))
    assert_equal "Bearer test-secret", @requests.sole.request_headers["Authorization"]
    @stubs.verify_stubbed_calls
  end

  private

  def assert_authenticated_get(request)
    assert_equal :get, request.method
    assert_equal "https", request.url.scheme
    assert_equal "rams.example", request.url.host
    assert_equal "/api/v1/projects", request.url.path
    assert_equal "Bearer test-secret", request.request_headers["Authorization"]
    assert_equal "application/json", request.request_headers["Accept"]
    assert_equal "FAIRStation/1.0", request.request_headers["User-Agent"]
  end

  def assert_page_options(request, i)
    assert_equal "27", request.params.fetch("reserve_id")
    assert_equal (i + 1).to_s, request.params.fetch("page")
    assert_equal "100", request.params.fetch("per_page")
    assert_not_includes request.params, "updated_since"
    assert_equal 10, request.request.open_timeout
    assert_equal 60, request.request.read_timeout
    assert request.ssl.verify
  end
end
