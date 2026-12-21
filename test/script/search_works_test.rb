require "test_helper"
require "open3"
require "tmpdir"

class SearchWorksTest < ActiveSupport::TestCase
  setup do
    @dir = Dir.mktmpdir
    FileUtils.copy_file(Rails.root.join("test/support/works_aws.rb"), "#{@dir}/aws")
    File.chmod(0o700, "#{@dir}/aws")
    File.symlink(RbConfig.ruby, "#{@dir}/ruby")
    File.write("#{@dir}/credentials", %w[uc3-dev-ops cdl-uc3-prd-ops custom].map do |profile|
      "[#{profile}]\naws_access_key_id = #{profile}\naws_secret_access_key = example\n"
    end.join)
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

  test "staging uses the staging service and signs with the staging profile" do
    output, error, status = run_script("staging", "staging")
    assert_predicate status, :success?, error
    assert_equal 1, JSON.parse(output).fetch("total")
    assert_equal %w[start-session terminate-session], sessions
  end

  test "an explicit profile applies to both the CLI and the signed search" do
    _, error, status = run_script("custom", "dev", "--profile", "custom")
    assert_predicate status, :success?, error
    assert_equal %w[start-session terminate-session], sessions
  end

  test "a denied session termination warns and stops the local forward" do
    output, error, status = run_script("cleanup-denied")
    assert_predicate status, :success?, error
    assert_match(/test-session/, error)
    assert_path_exists "#{@dir}/stopped"
    assert_equal 1, JSON.parse(output).fetch("total")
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

  test "dev rejects a staging domain before starting a session" do
    assert_failure("staging", /private dev/)
    assert_empty sessions
  end

  test "staging rejects a dev domain before starting a session" do
    assert_failure("dev", /private staging/, "staging")
    assert_empty sessions
  end

  test "an unknown target or invalid query fails before calling AWS" do
    assert_failure("invalid", /Usage/, "production")
    assert_failure("invalid", /JSON query object/, "dev", input: "[]")
    refute_path_exists "#{@dir}/aws-called"
  end

  test "an expired CLI login gives actionable guidance before connecting" do
    assert_failure("expired", /aws sso login/)
    assert_empty sessions
  end

  private

  def run_script(scenario = "success", *args, input: '{"query":{"match_all":{}}}')
    # Only the test doubles and Ruby are on PATH. The real AWS CLI is unreachable.
    env = { "PATH" => @dir, "HOME" => @dir, "SSL_CERT_FILE" => "#{@dir}/cert.pem",
            "AWS_SHARED_CREDENTIALS_FILE" => "#{@dir}/credentials", "AWS_CONFIG_FILE" => "#{@dir}/config",
            "AWS_EC2_METADATA_DISABLED" => "true", "SCENARIO" => scenario }
    args = [ "dev" ] if args.empty?
    Open3.capture3(env, Rails.root.join("script/search-works").to_s, *args, stdin_data: input)
  end

  def assert_failure(scenario, message, *args, **options)
    output, error, status = run_script(scenario, *args, **options)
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
