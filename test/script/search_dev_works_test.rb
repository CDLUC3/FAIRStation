require "test_helper"
require "open3"
require "tmpdir"

class SearchDevWorksTest < ActiveSupport::TestCase
  setup do
    @dir = Dir.mktmpdir
    FileUtils.copy_file(Rails.root.join("test/support/dev_works_aws.rb"), "#{@dir}/aws")
    File.chmod(0o700, "#{@dir}/aws")
    File.symlink(RbConfig.ruby, "#{@dir}/ruby")
    key = OpenSSL::PKey::EC.generate("prime256v1")
    File.write("#{@dir}/cert.pem", certificate(key).to_pem)
    File.write("#{@dir}/key.pem", key.to_pem)
  end

  teardown do
    FileUtils.remove_entry(@dir)
  end

  test "the script sends the query over TLS and prints only the structured preview" do
    output, error, status = run_script
    assert_predicate status, :success?, error
    assert_empty error
    assert_equal({ "total" => 1, "total_relation" => "eq", "took_ms" => 12,
                   "hits" => [ { "id" => "W1", "score" => 2.5, "title" => "Fen", "matched_queries" => [], "highlight" => {} } ] },
                 JSON.parse(output))
    assert_equal %w[start-session terminate-session], sessions
  end

  test "a rejected search reports the HTTP status and closes the session" do
    assert_failure("denied", /HTTP 403/)
    assert_equal %w[start-session terminate-session], sessions
  end

  test "a certificate for another hostname is rejected and the session closes" do
    assert_failure("wrong-host", /SSLError/)
    assert_equal %w[start-session terminate-session], sessions
  end

  test "a non-development domain cannot start a session" do
    assert_failure("staging", /private dev/)
    assert_empty sessions
  end

  test "an expired CLI login gives actionable guidance before connecting" do
    assert_failure("expired", /aws sso login/)
    assert_empty sessions
  end

  private

  def run_script(scenario = "success")
    # Only the test doubles and Ruby are on PATH. The real AWS CLI is unreachable.
    env = { "PATH" => @dir, "HOME" => @dir, "SSL_CERT_FILE" => "#{@dir}/cert.pem",
            "AWS_ACCESS_KEY_ID" => "example", "AWS_SECRET_ACCESS_KEY" => "example", "AWS_SESSION_TOKEN" => "example",
            "AWS_EC2_METADATA_DISABLED" => "true", "SCENARIO" => scenario }
    Open3.capture3(env, Rails.root.join("script/search-dev-works").to_s, stdin_data: '{"query":{"match_all":{}}}')
  end

  def assert_failure(scenario, message)
    output, error, status = run_script(scenario)
    refute_predicate status, :success?
    assert_empty output
    assert_match message, error
  end

  def sessions
    File.exist?("#{@dir}/sessions") ? File.readlines("#{@dir}/sessions", chomp: true) : []
  end

  def certificate(key)
    cert = OpenSSL::X509::Certificate.new
    cert.version, cert.serial, cert.public_key = 2, 1, key
    cert.subject = cert.issuer = OpenSSL::X509::Name.parse("/CN=vpc-example.invalid")
    cert.not_before, cert.not_after = Time.now - 60, Time.now + 600
    cert.add_extension(OpenSSL::X509::ExtensionFactory.new.create_extension("subjectAltName", "DNS:vpc-example.invalid"))
    cert.sign(key, OpenSSL::Digest.new("SHA256"))
    cert
  end
end
