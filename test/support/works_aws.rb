#!/usr/bin/env ruby
# Stand-in AWS CLI for the local development script. Runs in a private temporary directory.
Dir.chdir(__dir__)
$stdout.sync = true
File.write("aws-called", "")
abort unless ARGV.shift == "--profile"
PROFILE = ARGV.shift
TAG = ENV["SCENARIO"] == "staging" ? "stg" : "dev"
CONTAINER = TAG == "stg" ? "apollo" : "opensearch-proxy"
CLUSTER = "dmp-tool-#{TAG}-ecs-cluster-Fargate"

def serve(port)
  context = OpenSSL::SSL::SSLContext.new
  context.cert = OpenSSL::X509::Certificate.new(File.read("cert.pem"))
  context.key = OpenSSL::PKey.read(File.read("key.pem"))
  listener = OpenSSL::SSL::SSLServer.new(TCPServer.new("127.0.0.1", port), context)
  puts "Port #{port} opened for sessionId test-session."
  respond(listener.accept)
rescue OpenSSL::SSL::SSLError
  raise unless ENV["SCENARIO"] == "wrong-host"
end

def respond(socket)
  verify_request(socket)
  status = ENV["SCENARIO"] == "denied" ? "403 Forbidden" : "200 OK"
  hit = { _id: "W1", _score: 2.5, _source: { title: "Fen" } }
  body = JSON.generate(took: 12, timed_out: false, _shards: { total: 1, successful: 1, failed: 0 },
                       hits: { total: { value: 1, relation: "eq" }, hits: [ hit ] })
  socket.write("HTTP/1.1 #{status}\r\nContent-Length: #{body.bytesize}\r\nConnection: close\r\n\r\n#{body}")
  socket.close
end

def verify_request(socket)
  abort unless socket.gets.strip == "POST /works-index/_search HTTP/1.1"
  headers = read_headers(socket)
  abort unless headers["host"] == "vpc-example.invalid"
  abort unless headers.fetch("authorization").include?("Credential=#{PROFILE}/")
  abort unless socket.read(Integer(headers.fetch("content-length"))) == '{"query":{"match_all":{}}}'
end

def read_headers(socket)
  headers = {}
  while (line = socket.gets) && line != "\r\n"
    name, value = line.strip.split(": ", 2)
    headers[name.downcase] = value
  end
  headers
end

case ARGV[1]
when "describe-domain"
  exit 1 if ENV["SCENARIO"] == "expired"
  puts ENV["SCENARIO"] == "wrong-host" ? "arn vpc-other.invalid" : "arn vpc-example.invalid"
when "list-tags" then puts TAG
when "list-tasks"
  expected = { "dev" => "uc3-dev-ops", "stg" => "cdl-uc3-prd-ops" }.fetch(TAG)
  abort unless PROFILE == (ENV["SCENARIO"] == "custom" ? "custom" : expected)
  abort unless ARGV[2..5] == [ "--cluster", CLUSTER, "--service-name", "dmp-tool-#{TAG}-ecs-#{CONTAINER}" ]
  puts "cluster/task"
when "describe-tasks"
  abort unless ARGV.fetch(ARGV.index("--query") + 1).include?("name=='#{CONTAINER}'")
  puts "runtime"
when "start-session"
  abort unless ARGV[2..3] == [ "--target", "ecs:#{CLUSTER}_task_runtime" ]
  require "json"
  require "openssl"
  require "socket"
  require "timeout"
  File.open("sessions", "a") { |file| file.puts "start-session" }
  Timeout.timeout(10) { serve(Integer(ARGV.last[/localPortNumber=(\d+)/, 1])) }
  if ENV["SCENARIO"] == "cleanup-denied"
    trap("TERM") { File.write("stopped", "yes"); exit }
    puts "Connection closed."
    sleep 10
  end
when "terminate-session"
  abort unless ARGV.last == "test-session"
  File.open("sessions", "a") { |file| file.puts "terminate-session" }
  exit 1 if ENV["SCENARIO"] == "cleanup-denied"
else abort "Unexpected AWS call"
end
