require "test_helper"
require "aws-sdk-core"

class DmpWorks::ClientCredentialsTest < ActiveSupport::TestCase
  def client(credentials: nil)
    DmpWorks::Client.new(endpoint: "https://example.invalid", region: "us-west-2", credentials:,
                         adapter: [ :test, Faraday::Adapter::Test::Stubs.new ])
  end

  test "credential discovery preserves the original AWS error" do
    failure = Aws::Errors::InvalidSSOCredentials.new("SSO session expired")
    sdk = Class.new
    sdk.define_singleton_method(:new) { |region:| raise failure }

    stub_const(Aws::STS, :Client, sdk) do
      assert_same failure, assert_raises(Aws::Errors::InvalidSSOCredentials) { client }
    end
  end

  test "an empty provider chain gives profile or role guidance" do
    sdk = Class.new do
      def self.new(region:)
        Struct.new(:config).new(Struct.new(:credentials).new(nil))
      end
    end
    stub_const(Aws::STS, :Client, sdk) do
      error = assert_raises(DmpWorks::Client::Error) { client }
      assert_includes error.message, "profile or role"
    end
  end

  test "signing preserves the original credential refresh error" do
    failure = Aws::Errors::InvalidSSOToken.new("Token refresh failed")
    provider = Object.new
    provider.define_singleton_method(:credentials) { raise failure }

    error = assert_raises(Aws::Errors::InvalidSSOToken) { client(credentials: provider).search({}) }
    assert_same failure, error
  end

  test "unusable signing credentials propagate the SigV4 error" do
    assert_raises(Aws::Sigv4::Errors::MissingCredentialsError) do
      client(credentials: Aws::Credentials.new(nil, nil)).search({})
    end
  end
end
