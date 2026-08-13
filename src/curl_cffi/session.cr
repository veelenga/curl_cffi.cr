lib LibCurlSList
  struct Node
    data : LibC::Char*
    next_node : Node*
  end
end

LibCurl.curl_global_init(LibCurl::GLOBAL_DEFAULT)

class CurlCffi::Session
  DEFAULT_TIMEOUT       = 30.seconds
  DEFAULT_MAX_REDIRECTS = 30

  ENABLED  = 1_i64
  DISABLED = 0_i64

  IMPERSONATE_HEADERS_ON  = 1
  IMPERSONATE_HEADERS_OFF = 0

  EMPTY_COOKIE_FILE       = ""
  ALL_SUPPORTED_ENCODINGS = ""

  GET_METHOD  = "GET"
  HEAD_METHOD = "HEAD"

  STATUS_LINE_PREFIX    = "HTTP/"
  HEADER_NAME_SEPARATOR = ':'
  EMPTY_HEADER_SUFFIX   = ';'
  HEADER_VALUE_PREFIX   = ": "

  COOKIE_HEADER           = "Cookie"
  CONTENT_TYPE_HEADER     = "Content-Type"
  FORM_CONTENT_TYPE       = "application/x-www-form-urlencoded"
  JSON_CONTENT_TYPE       = "application/json"
  COOKIE_VALUE_SEPARATOR  = "; "
  COOKIE_PAIR_SEPARATOR   = '='
  COOKIE_FIELD_SEPARATOR  = '\t'
  NETSCAPE_FIELD_COUNT    = 7
  CREDENTIALS_SEPARATOR   = ':'
  QUERY_START             = '?'
  QUERY_PARAMS_SEPARATOR  = '&'
  INIT_FAILURE_MESSAGE    = "curl_easy_init failed"
  INVALID_TARGET_MESSAGE  = "unsupported impersonation target"
  NULL_BYTE               = 0_u8
  MILLISECONDS_PER_SECOND = 1000
  POLL_INTERVAL           = 1.millisecond
  RESULT_MASK             = 0xffffffff_u64

  WRITE_CALLBACK = ->(ptr : UInt8*, size : LibC::SizeT, nmemb : LibC::SizeT, userdata : Void*) : LibC::SizeT do
    chunk_size = size * nmemb
    Box(IO::Memory).unbox(userdata).write(Slice.new(ptr, chunk_size))
    chunk_size
  end

  HEADER_CALLBACK = ->(ptr : UInt8*, size : LibC::SizeT, nmemb : LibC::SizeT, userdata : Void*) : LibC::SizeT do
    chunk_size = size * nmemb
    lines = Box(Array(String)).unbox(userdata)
    line = String.new(Slice.new(ptr, chunk_size))
    lines.clear if line.starts_with?(STATUS_LINE_PREFIX)
    lines << line
    chunk_size
  end

  private record Payload, bytes : Bytes, content_type : String? = nil

  private record RequestOptions,
    params : Hash(String, String)?,
    headers : Hash(String, String)?,
    cookies : Hash(String, String)?,
    payload : Payload?,
    multipart : Hash(String, String | Path)?,
    auth : Tuple(String, String)?,
    timeout : Time::Span?,
    impersonate : String?,
    verify : Bool?,
    follow_redirects : Bool?

  def initialize(*, @impersonate : String? = Browser::DEFAULT_TARGET, @default_headers : Bool = true,
                 @headers : Hash(String, String)? = nil, @timeout : Time::Span? = DEFAULT_TIMEOUT,
                 @connect_timeout : Time::Span? = nil, @verify : Bool = true, @proxy : String? = nil,
                 @follow_redirects : Bool = true, @max_redirects : Int32 = DEFAULT_MAX_REDIRECTS,
                 @user_agent : String? = nil)
    @handle = LibCurl.curl_easy_init
    raise Error.new(INIT_FAILURE_MESSAGE) if @handle.null?
    @multi = LibCurl.curl_multi_init
    raise Error.new(INIT_FAILURE_MESSAGE) if @multi.null?
    @mutex = Mutex.new
    @closed = false
    enable_cookie_engine
  end

  {% for name in %w[get post put patch delete head options] %}
    def {{name.id}}(url : String, **options) : Response
      request({{name.upcase}}, url, **options)
    end
  {% end %}

  def request(method : String, url : String, *,
              params : Hash(String, String)? = nil,
              headers : Hash(String, String)? = nil,
              cookies : Hash(String, String)? = nil,
              body : String | Bytes | Nil = nil,
              form : Hash(String, String)? = nil,
              json = nil,
              multipart : Hash(String, String | Path)? = nil,
              auth : Tuple(String, String)? = nil,
              timeout : Time::Span? = nil,
              impersonate : String? = nil,
              verify : Bool? = nil,
              follow_redirects : Bool? = nil) : Response
    options = RequestOptions.new(
      params: params,
      headers: headers,
      cookies: cookies,
      payload: resolve_payload(body, form, json),
      multipart: multipart,
      auth: auth,
      timeout: timeout,
      impersonate: impersonate,
      verify: verify,
      follow_redirects: follow_redirects
    )
    @mutex.synchronize { execute(method, url, options) }
  end

  def cookies : Hash(String, String)
    @mutex.synchronize { read_cookie_store }
  end

  def close : Nil
    return if @closed
    @closed = true
    LibCurl.curl_multi_remove_handle(@multi, @handle)
    LibCurl.curl_easy_cleanup(@handle)
    LibCurl.curl_multi_cleanup(@multi)
  end

  def finalize
    close
  end

  private def execute(method : String, url : String, options : RequestOptions) : Response
    LibCurl.curl_easy_reset(@handle)
    enable_cookie_engine
    body_io = IO::Memory.new
    header_lines = [] of String
    error_buffer = Bytes.new(LibCurl::ERROR_SIZE)
    body_box = Box.box(body_io)
    header_box = Box.box(header_lines)
    header_list = LibCurl::SList.null
    mime = LibCurl::Mime.null
    begin
      apply_base_options(error_buffer)
      apply_callbacks(body_box, header_box)
      set_string(LibCurl::OPT_URL, target_url(url, options.params))
      apply_method(method)
      apply_impersonation(options.impersonate)
      apply_timeouts(options.timeout)
      apply_redirects(options.follow_redirects)
      apply_verification(options.verify)
      apply_session_options
      apply_auth(options.auth)
      header_list = apply_headers(options)
      options.payload.try { |payload| apply_payload(payload) }
      options.multipart.try { |parts| mime = apply_multipart(parts) }
      perform(error_buffer)
      build_response(body_io, header_lines, url)
    ensure
      LibCurl.curl_slist_free_all(header_list) unless header_list.null?
      LibCurl.curl_mime_free(mime) unless mime.null?
    end
  end

  private def enable_cookie_engine : Nil
    set_string(LibCurl::OPT_COOKIEFILE, EMPTY_COOKIE_FILE)
  end

  private def apply_base_options(error_buffer : Bytes) : Nil
    set_long(LibCurl::OPT_NOSIGNAL, ENABLED)
    set_long(LibCurl::OPT_NOPROGRESS, ENABLED)
    set_string(LibCurl::OPT_ACCEPT_ENCODING, ALL_SUPPORTED_ENCODINGS)
    LibCurl.curl_easy_setopt(@handle, LibCurl::OPT_ERRORBUFFER, error_buffer.to_unsafe)
  end

  private def apply_callbacks(body_box : Void*, header_box : Void*) : Nil
    LibCurl.curl_easy_setopt(@handle, LibCurl::OPT_WRITEFUNCTION, WRITE_CALLBACK.pointer)
    LibCurl.curl_easy_setopt(@handle, LibCurl::OPT_WRITEDATA, body_box)
    LibCurl.curl_easy_setopt(@handle, LibCurl::OPT_HEADERFUNCTION, HEADER_CALLBACK.pointer)
    LibCurl.curl_easy_setopt(@handle, LibCurl::OPT_HEADERDATA, header_box)
  end

  private def target_url(url : String, params : Hash(String, String)?) : String
    return url unless params
    separator = url.includes?(QUERY_START) ? QUERY_PARAMS_SEPARATOR : QUERY_START
    "#{url}#{separator}#{URI::Params.encode(params)}"
  end

  private def apply_method(method : String) : Nil
    normalized = method.upcase
    return set_long(LibCurl::OPT_HTTPGET, ENABLED) if normalized == GET_METHOD
    return set_long(LibCurl::OPT_NOBODY, ENABLED) if normalized == HEAD_METHOD
    set_string(LibCurl::OPT_CUSTOMREQUEST, normalized)
  end

  private def apply_impersonation(target : String?) : Nil
    effective = target || @impersonate
    return unless effective
    headers_flag = @default_headers ? IMPERSONATE_HEADERS_ON : IMPERSONATE_HEADERS_OFF
    result = LibCurl.curl_easy_impersonate(@handle, effective.to_unsafe, headers_flag)
    return if result == LibCurl::OK
    raise InvalidTarget.new("#{INVALID_TARGET_MESSAGE}: #{effective}", result)
  end

  private def apply_timeouts(timeout : Time::Span?) : Nil
    effective = timeout || @timeout
    effective.try { |span| set_long(LibCurl::OPT_TIMEOUT_MS, to_milliseconds(span)) }
    @connect_timeout.try { |span| set_long(LibCurl::OPT_CONNECTTIMEOUT_MS, to_milliseconds(span)) }
  end

  private def to_milliseconds(span : Time::Span) : Int64
    span.total_milliseconds.to_i64
  end

  private def apply_redirects(follow : Bool?) : Nil
    effective = follow.nil? ? @follow_redirects : follow
    set_long(LibCurl::OPT_FOLLOWLOCATION, effective ? ENABLED : DISABLED)
    set_long(LibCurl::OPT_MAXREDIRS, @max_redirects.to_i64)
  end

  private def apply_verification(verify : Bool?) : Nil
    effective = verify.nil? ? @verify : verify
    return if effective
    set_long(LibCurl::OPT_SSL_VERIFYPEER, DISABLED)
    set_long(LibCurl::OPT_SSL_VERIFYHOST, DISABLED)
  end

  private def apply_session_options : Nil
    @proxy.try { |proxy| set_string(LibCurl::OPT_PROXY, proxy) }
    @user_agent.try { |agent| set_string(LibCurl::OPT_USERAGENT, agent) }
  end

  private def apply_auth(auth : Tuple(String, String)?) : Nil
    return unless auth
    set_string(LibCurl::OPT_USERPWD, "#{auth[0]}#{CREDENTIALS_SEPARATOR}#{auth[1]}")
  end

  private def apply_headers(options : RequestOptions) : LibCurl::SList
    merged = merged_headers(options)
    return LibCurl::SList.null if merged.empty?
    list = build_header_list(merged)
    LibCurl.curl_easy_setopt(@handle, LibCurl::OPT_HTTPHEADER, list)
    list
  end

  private def merged_headers(options : RequestOptions) : Hash(String, String)
    merged = {} of String => String
    @headers.try { |session_headers| merged.merge!(session_headers) }
    options.headers.try { |request_headers| merged.merge!(request_headers) }
    options.cookies.try { |cookies| merged[COOKIE_HEADER] = cookie_header_value(cookies) }
    add_content_type(merged, options.payload.try(&.content_type))
    merged
  end

  private def cookie_header_value(cookies : Hash(String, String)) : String
    cookies.map { |name, value| "#{name}#{COOKIE_PAIR_SEPARATOR}#{value}" }.join(COOKIE_VALUE_SEPARATOR)
  end

  private def add_content_type(headers : Hash(String, String), content_type : String?) : Nil
    return unless content_type
    return if content_type_present?(headers)
    headers[CONTENT_TYPE_HEADER] = content_type
  end

  private def content_type_present?(headers : Hash(String, String)) : Bool
    headers.each_key.any? { |name| name.compare(CONTENT_TYPE_HEADER, case_insensitive: true).zero? }
  end

  private def build_header_list(headers : Hash(String, String)) : LibCurl::SList
    headers.reduce(LibCurl::SList.null) do |list, (name, value)|
      LibCurl.curl_slist_append(list, header_line(name, value).to_unsafe)
    end
  end

  private def header_line(name : String, value : String) : String
    return "#{name}#{EMPTY_HEADER_SUFFIX}" if value.empty?
    "#{name}#{HEADER_VALUE_PREFIX}#{value}"
  end

  private def resolve_payload(body : String | Bytes | Nil, form : Hash(String, String)?, json) : Payload?
    return Payload.new(body.to_slice) if body.is_a?(String)
    return Payload.new(body) if body
    return Payload.new(URI::Params.encode(form).to_slice, FORM_CONTENT_TYPE) if form
    return Payload.new(json.to_json.to_slice, JSON_CONTENT_TYPE) unless json.nil?
    nil
  end

  private def apply_payload(payload : Payload) : Nil
    set_long(LibCurl::OPT_POSTFIELDSIZE, payload.bytes.size.to_i64)
    LibCurl.curl_easy_setopt(@handle, LibCurl::OPT_COPYPOSTFIELDS, payload.bytes.to_unsafe)
  end

  private def apply_multipart(parts : Hash(String, String | Path)) : LibCurl::Mime
    mime = LibCurl.curl_mime_init(@handle)
    parts.each { |name, value| add_mime_part(mime, name, value) }
    LibCurl.curl_easy_setopt(@handle, LibCurl::OPT_MIMEPOST, mime)
    mime
  end

  private def add_mime_part(mime : LibCurl::Mime, name : String, value : String | Path) : Nil
    part = LibCurl.curl_mime_addpart(mime)
    LibCurl.curl_mime_name(part, name.to_unsafe)
    case value
    in String
      LibCurl.curl_mime_data(part, value.to_unsafe, LibC::SizeT.new(value.bytesize))
    in Path
      LibCurl.curl_mime_filedata(part, value.to_s.to_unsafe)
    end
  end

  private def perform(error_buffer : Bytes) : Nil
    LibCurl.curl_multi_add_handle(@multi, @handle)
    begin
      code = drive_transfer
    ensure
      LibCurl.curl_multi_remove_handle(@multi, @handle)
    end
    return if code == LibCurl::OK
    raise Error.from_code(code, error_message(error_buffer))
  end

  private def drive_transfer : Int32
    running = 1
    while running > 0
      status = LibCurl.curl_multi_perform(@multi, pointerof(running))
      return status if status != LibCurl::MULTI_OK
      sleep POLL_INTERVAL if running > 0
    end
    transfer_result
  end

  private def transfer_result : Int32
    result = LibCurl::OK
    queued = 0
    while (message = LibCurl.curl_multi_info_read(@multi, pointerof(queued)))
      next unless message.value.msg == LibCurl::MSG_DONE
      result = (message.value.result.address & RESULT_MASK).to_i32
    end
    result
  end

  private def error_message(buffer : Bytes) : String?
    terminator = buffer.index(NULL_BYTE)
    return nil if terminator.nil? || terminator.zero?
    String.new(buffer[0, terminator])
  end

  private def build_response(body_io : IO::Memory, header_lines : Array(String), requested_url : String) : Response
    Response.new(
      status_code: response_code,
      headers: parse_headers(header_lines),
      body: body_io.to_s,
      url: effective_url(requested_url),
      elapsed: total_time
    )
  end

  private def response_code : Int32
    value = 0_i64
    LibCurl.curl_easy_getinfo(@handle, LibCurl::INFO_RESPONSE_CODE, pointerof(value))
    value.to_i32
  end

  private def effective_url(fallback : String) : String
    ptr = Pointer(LibC::Char).null
    LibCurl.curl_easy_getinfo(@handle, LibCurl::INFO_EFFECTIVE_URL, pointerof(ptr))
    ptr.null? ? fallback : String.new(ptr)
  end

  private def total_time : Time::Span
    seconds = 0.0
    LibCurl.curl_easy_getinfo(@handle, LibCurl::INFO_TOTAL_TIME, pointerof(seconds))
    seconds.seconds
  end

  private def parse_headers(lines : Array(String)) : HTTP::Headers
    headers = HTTP::Headers.new
    lines.each { |line| add_header_line(headers, line) }
    headers
  end

  private def add_header_line(headers : HTTP::Headers, line : String) : Nil
    return if line.starts_with?(STATUS_LINE_PREFIX)
    name, separator, value = line.partition(HEADER_NAME_SEPARATOR)
    return if separator.empty? || name.strip.empty?
    headers.add(name.strip, value.strip)
  end

  private def read_cookie_store : Hash(String, String)
    list = cookie_list
    return {} of String => String if list.null?
    begin
      parse_cookie_list(list)
    ensure
      LibCurl.curl_slist_free_all(list)
    end
  end

  private def cookie_list : LibCurl::SList
    list = LibCurl::SList.null
    LibCurl.curl_easy_getinfo(@handle, LibCurl::INFO_COOKIELIST, pointerof(list))
    list
  end

  private def parse_cookie_list(list : LibCurl::SList) : Hash(String, String)
    cookies = {} of String => String
    node = list.as(LibCurlSList::Node*)
    until node.null?
      add_cookie(cookies, String.new(node.value.data))
      node = node.value.next_node
    end
    cookies
  end

  private def add_cookie(cookies : Hash(String, String), line : String) : Nil
    fields = line.split(COOKIE_FIELD_SEPARATOR)
    return if fields.size < NETSCAPE_FIELD_COUNT
    cookies[fields[-2]] = fields[-1]
  end

  private def set_long(option : Int32, value : Int64) : Nil
    LibCurl.curl_easy_setopt(@handle, option, value)
  end

  private def set_string(option : Int32, value : String) : Nil
    LibCurl.curl_easy_setopt(@handle, option, value.to_unsafe)
  end
end
