require "test_helper"

class Zotero::ClientTest < ActiveSupport::TestCase
  setup do
    @stubs = Faraday::Adapter::Test::Stubs.new
    @client = Zotero::Client.new(adapter: [ :test, @stubs ])
  end

  test "reads public top-level items in pages of 100 and retains retrieval metadata" do
    items = (0..100).map { |id| { "key" => "K#{id}" } }
    stub_public_pages(items)
    snapshot = @client.top_items(group_id: "123", since_version: "1")
    assert_equal items.each_slice(100).to_a, snapshot.collections[:pages]
    assert_equal [ "123", 101, "2" ], snapshot.metadata.values_at(:group, :total, :version)
    @stubs.verify_stubbed_calls
  end

  test "an unchanged library returns nil after one conditional request" do
    requests = 0
    stub_page(0) do |env|
      requests += 1
      assert_equal "2", env.request_headers["If-Modified-Since-Version"]
      [ 304, {}, "" ]
    end
    assert_nil @client.top_items(group_id: "123", since_version: 2)
    assert_equal 1, requests
  end

  test "an unconditional request rejects an unexpected 304" do
    stub_page(0) do |env|
      assert_nil env.request_headers["If-Modified-Since-Version"]
      [ 304, {}, "" ]
    end
    assert_raises(Zotero::Client::Error) { @client.top_items(group_id: "123") }
  end

  test "stops when the server rate limits the request" do
    stub_page(0) { [ 429, {}, "" ] }
    assert_match(/HTTP 429/, assert_raises(Zotero::Client::Error) { @client.top_items(group_id: "123") }.message)
  end

  test "rejects a library version change between pages" do
    items = (1..100).map { |id| { "key" => id.to_s } }
    stub_page(0) { [ 200, { "Total-Results" => "101", "Last-Modified-Version" => "2" }, items.to_json ] }
    stub_page(100) { [ 200, { "Total-Results" => "101", "Last-Modified-Version" => "3" }, [ { key: "101" } ].to_json ] }
    assert_raises(Zotero::Client::Error) { @client.top_items(group_id: "123") }
  end

  private

  def stub_page(offset, &block)
    @stubs.get("/groups/123/items/top?limit=100&format=json&include=data&start=#{offset}", &block)
  end

  def assert_public_page_headers(env, index)
    assert_equal "https://api.zotero.org", env.url.origin
    assert_nil env.request_headers["Zotero-API-Key"]
    if index.zero?
      assert_equal "1", env.request_headers["If-Modified-Since-Version"]
    else
      assert_nil env.request_headers["If-Modified-Since-Version"]
    end
  end

  def stub_public_pages(items)
    items.each_slice(100).with_index do |page, index|
      stub_page(index * 100) do |env|
        assert_public_page_headers(env, index)
        [ 200, { "Total-Results" => "101", "Last-Modified-Version" => "2" }, page.to_json ]
      end
    end
  end
end
