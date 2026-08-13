require "http/headers"
require "json"
require "uri"
require "./curl_cffi/lib_curl"
require "./curl_cffi/errors"
require "./curl_cffi/browser"
require "./curl_cffi/response"
require "./curl_cffi/session"

module CurlCffi
  VERSION = "0.1.0"

  {% for name in %w[get post put patch delete head options] %}
    def self.{{name.id}}(url : String, **options) : Response
      request({{name.upcase}}, url, **options)
    end
  {% end %}

  def self.request(method : String, url : String, **options) : Response
    session = Session.new
    begin
      session.request(method, url, **options)
    ensure
      session.close
    end
  end
end
