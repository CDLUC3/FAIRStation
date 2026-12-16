require "test_helper"
require "aws-sdk-core"

class DmpWorks::ClientCredentialsTest < ActiveSupport::TestCase
  def client(credentials: nil)
    DmpWorks::Client.new(endpoint: "https://example.invalid", region: "us-west-2", credentials:,
                         adapter: [ :test, Faraday::Adapter::Test::Stubs.new ])
  end

  test "an invalid SSO session during credential discovery gives login guidance" do
    sdk = Class.new do
      def self.new(region:)
        raise Aws::Errors::InvalidSSOCredentials
      end
    end
    stub_const(Aws::STS, :Client, sdk) do
      error = assert_raises(DmpWorks::Client::Error) { client }
      assert_includes error.message, "aws sso login"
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

  test "an expired SSO token during signing gives an actionable error" do
    provider = Object.new
    def provider.credentials
      raise Aws::Errors::InvalidSSOToken, "sensitive provider details"
    end
    error = assert_raises(DmpWorks::Client::Error) { client(credentials: provider).search({}) }
    assert_includes error.message, "aws sso login"
    refute_includes error.message, "sensitive provider details"
  end

  test "unusable signing credentials produce a client error" do
    error = assert_raises(DmpWorks::Client::Error) { client(credentials: Aws::Credentials.new(nil, nil)).search({}) }
    assert_includes error.message, "profile or role"
  end
end
