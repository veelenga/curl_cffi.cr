class CurlCffi::Response
  SUCCESS_STATUSES       = 200..299
  REDIRECT_STATUSES      = 300..399
  CLIENT_ERROR_STATUSES  = 400..499
  SERVER_ERROR_STATUSES  = 500..599
  ERROR_STATUS_THRESHOLD = 400

  CONTENT_TYPE_HEADER        = "Content-Type"
  SET_COOKIE_HEADER          = "Set-Cookie"
  COOKIE_ATTRIBUTE_SEPARATOR = ';'
  COOKIE_PAIR_SEPARATOR      = '='

  getter status_code : Int32
  getter headers : HTTP::Headers
  getter body : String
  getter url : String
  getter elapsed : Time::Span

  def initialize(*, @status_code : Int32, @headers : HTTP::Headers, @body : String,
                 @url : String, @elapsed : Time::Span)
  end

  def success? : Bool
    SUCCESS_STATUSES.includes?(status_code)
  end

  def redirect? : Bool
    REDIRECT_STATUSES.includes?(status_code)
  end

  def client_error? : Bool
    CLIENT_ERROR_STATUSES.includes?(status_code)
  end

  def server_error? : Bool
    SERVER_ERROR_STATUSES.includes?(status_code)
  end

  def ok? : Bool
    status_code < ERROR_STATUS_THRESHOLD
  end

  def json : JSON::Any
    JSON.parse(body)
  end

  def content_type : String?
    headers[CONTENT_TYPE_HEADER]?
  end

  def cookies : Hash(String, String)
    set_cookie_values.each_with_object({} of String => String) do |value, result|
      add_cookie(result, value)
    end
  end

  private def set_cookie_values : Array(String)
    headers.get?(SET_COOKIE_HEADER) || [] of String
  end

  private def add_cookie(result : Hash(String, String), value : String) : Nil
    pair = value.split(COOKIE_ATTRIBUTE_SEPARATOR, 2).first
    name, separator, cookie_value = pair.partition(COOKIE_PAIR_SEPARATOR)
    return if separator.empty? || name.strip.empty?
    result[name.strip] = cookie_value.strip
  end
end
