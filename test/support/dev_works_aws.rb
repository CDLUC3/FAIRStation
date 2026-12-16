#!/usr/bin/env ruby
# Stand-in AWS CLI for the local development script. Runs in a private temporary directory.
Dir.chdir(__dir__)
$stdout.sync = true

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
  headers = {}
  while (line = socket.gets) && line != "\r\n"
    name, value = line.strip.split(": ", 2)
    headers[name.downcase] = value
  end
  abort unless headers["host"] == "vpc-example.invalid"
  abort unless socket.read(Integer(headers.fetch("content-length"))) == '{"query":{"match_all":{}}}'
end

case ARGV[1]
when "describe-domain"
  exit 1 if ENV["SCENARIO"] == "expired"
  puts ENV["SCENARIO"] == "wrong-host" ? "arn vpc-other.invalid" : "arn vpc-example.invalid"
when "list-tags" then puts ENV["SCENARIO"] == "staging" ? "stg" : "dev"
when "list-tasks" then puts "cluster/task"
when "describe-tasks" then puts "runtime"
when "start-session"
  require "json"
  require "openssl"
  require "socket"
  require "timeout"
  File.open("sessions", "a") { |file| file.puts "start-session" }
  Timeout.timeout(10) { serve(Integer(ARGV.last[/localPortNumber=(\d+)/, 1])) }
when "terminate-session"
  abort unless ARGV.last == "test-session"
  File.open("sessions", "a") { |file| file.puts "terminate-session" }
else abort "Unexpected AWS call"
end
