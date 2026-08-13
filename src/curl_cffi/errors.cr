module CurlCffi
  class Error < Exception
    CONNECTION_CODES = {5, 6, 7}
    TIMEOUT_CODES    = {28}
    SSL_CODES        = {35, 51, 53, 54, 58, 59, 60, 77, 80, 82, 83, 90, 91}
    REDIRECT_CODES   = {47}

    getter code : Int32?

    def initialize(message : String? = nil, @code : Int32? = nil)
      super(message)
    end

    def self.from_code(code : Int32, detail : String? = nil) : Error
      message = message_for(code, detail)
      error_class_for(code).new(message, code)
    end

    private def self.message_for(code : Int32, detail : String?) : String
      return detail if detail && !detail.empty?
      String.new(LibCurl.curl_easy_strerror(code))
    end

    private def self.error_class_for(code : Int32) : Error.class
      case code
      when .in?(CONNECTION_CODES) then ConnectionError
      when .in?(TIMEOUT_CODES)    then Timeout
      when .in?(SSL_CODES)        then SSLError
      when .in?(REDIRECT_CODES)   then TooManyRedirects
      else                             Error
      end
    end
  end

  class ConnectionError < Error; end

  class Timeout < Error; end

  class SSLError < Error; end

  class TooManyRedirects < Error; end

  class InvalidTarget < Error; end
end
