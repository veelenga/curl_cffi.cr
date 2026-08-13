require "spec"
require "json"
require "http/server"
require "../src/curl_cffi"

SLOW_RESPONSE_DELAY = 1.5.seconds

module TestServer
  @@address : Socket::IPAddress?

  def self.url(path : String) : String
    "http://#{address}#{path}"
  end

  private def self.address : Socket::IPAddress
    @@address ||= start
  end

  private def self.start : Socket::IPAddress
    server = HTTP::Server.new { |context| handle(context) }
    address = server.bind_tcp("127.0.0.1", 0)
    spawn { server.listen }
    until server.listening?
      Fiber.yield
    end
    address
  end

  private def self.handle(context : HTTP::Server::Context)
    request = context.request
    response = context.response
    path = request.path

    case
    when path == "/echo"
      echo(context)
    when path.starts_with?("/status/")
      code = path.rpartition('/').last.to_i
      response.status_code = code
      response.print "status #{code}"
    when path.starts_with?("/redirect/")
      remaining = path.rpartition('/').last.to_i
      location = remaining <= 0 ? "/echo" : "/redirect/#{remaining - 1}"
      response.status_code = 302
      response.headers["Location"] = location
    when path == "/set-cookie"
      params = request.query_params
      response.headers["Set-Cookie"] = "#{params["name"]}=#{params["value"]}; Path=/"
      response.print "ok"
    when path == "/slow"
      sleep SLOW_RESPONSE_DELAY
      response.print "done"
    else
      response.status_code = 404
      response.print "not found"
    end
  end

  private def self.echo(context : HTTP::Server::Context)
    request = context.request
    context.response.content_type = "application/json"
    JSON.build(context.response.output) do |json|
      json.object do
        json.field "method", request.method
        json.field "path", request.path
        json.field "query", request.query || ""
        json.field "headers" do
          json.object do
            request.headers.each do |key, values|
              json.field key, values.first
            end
          end
        end
        unless request.method == "GET"
          json.field "body", request.body.try(&.gets_to_end) || ""
          json.field "content_type", request.headers["Content-Type"]? || ""
        end
      end
    end
  end
end
