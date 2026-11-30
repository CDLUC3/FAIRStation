require "test_helper"

class Zotero::ClientTest < ActiveSupport::TestCase
  setup do
    @stubs = Faraday::Adapter::Test::Stubs.new
    @client = Zotero::Client.new(adapter: [ :test, @stubs ])
  end

  test "reads public top-level items in pages of 100 and retains retrieval metadata" do
    items = (0..100).map { |id| { "key" => "K#{id}" } }
    items.each_slice(100).with_index do |page, index|
      stub_page(index * 100) do |env|
        assert_equal "https://api.zotero.org", env.url.origin
        assert_nil env.request_headers["Zotero-API-Key"]
        [ 200, { "Total-Results" => "101", "Last-Modified-Version" => "2" }, page.to_json ]
      end
    end
    snapshot = @client.top_items(group_id: "123")
    assert_equal items.each_slice(100).to_a, snapshot.collections[:pages]
    assert_equal [ "123", 101, "2" ], snapshot.metadata.values_at(:group, :total, :version)
    @stubs.verify_stubbed_calls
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
end
