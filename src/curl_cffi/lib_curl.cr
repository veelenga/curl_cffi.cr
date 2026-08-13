@[Link("curl-impersonate")]
lib LibCurl
  alias Handle = Void*
  alias Multi = Void*
  alias Mime = Void*
  alias MimePart = Void*
  alias SList = Void*

  OK             =     0
  MULTI_OK       =     0
  MSG_DONE       =     1
  GLOBAL_DEFAULT = 3_i64

  struct Msg
    msg : Int32
    easy_handle : Handle
    result : Void*
  end

  OPT_URL               = 10002
  OPT_WRITEFUNCTION     = 20011
  OPT_WRITEDATA         = 10001
  OPT_HEADERFUNCTION    = 20079
  OPT_HEADERDATA        = 10029
  OPT_CUSTOMREQUEST     = 10036
  OPT_POSTFIELDSIZE     =    60
  OPT_COPYPOSTFIELDS    = 10165
  OPT_HTTPHEADER        = 10023
  OPT_FOLLOWLOCATION    =    52
  OPT_MAXREDIRS         =    68
  OPT_TIMEOUT_MS        =   155
  OPT_CONNECTTIMEOUT_MS =   156
  OPT_NOBODY            =    44
  OPT_HTTPGET           =    80
  OPT_SSL_VERIFYPEER    =    64
  OPT_SSL_VERIFYHOST    =    81
  OPT_PROXY             = 10004
  OPT_COOKIEFILE        = 10031
  OPT_COOKIELIST        = 10135
  OPT_ACCEPT_ENCODING   = 10102
  OPT_USERAGENT         = 10018
  OPT_NOSIGNAL          =    99
  OPT_ERRORBUFFER       = 10010
  OPT_MIMEPOST          = 10269
  OPT_USERPWD           = 10005
  OPT_NOPROGRESS        =    43

  INFO_EFFECTIVE_URL = 0x100001
  INFO_RESPONSE_CODE = 0x200002
  INFO_TOTAL_TIME    = 0x300003
  INFO_COOKIELIST    = 0x40001C

  ERROR_SIZE = 256

  fun curl_global_init(flags : LibC::Long) : Int32
  fun curl_easy_init : Handle
  fun curl_easy_cleanup(handle : Handle)
  fun curl_easy_reset(handle : Handle)
  fun curl_easy_setopt(handle : Handle, option : Int32, ...) : Int32
  fun curl_easy_perform(handle : Handle) : Int32
  fun curl_multi_init : Multi
  fun curl_multi_cleanup(multi : Multi) : Int32
  fun curl_multi_add_handle(multi : Multi, handle : Handle) : Int32
  fun curl_multi_remove_handle(multi : Multi, handle : Handle) : Int32
  fun curl_multi_perform(multi : Multi, running_handles : Int32*) : Int32
  fun curl_multi_info_read(multi : Multi, msgs_in_queue : Int32*) : Msg*
  fun curl_easy_getinfo(handle : Handle, info : Int32, ...) : Int32
  fun curl_easy_strerror(code : Int32) : LibC::Char*
  fun curl_easy_impersonate(handle : Handle, target : LibC::Char*, default_headers : LibC::Int) : Int32
  fun curl_slist_append(list : SList, string : LibC::Char*) : SList
  fun curl_slist_free_all(list : SList)
  fun curl_mime_init(handle : Handle) : Mime
  fun curl_mime_free(mime : Mime)
  fun curl_mime_addpart(mime : Mime) : MimePart
  fun curl_mime_name(part : MimePart, name : LibC::Char*) : Int32
  fun curl_mime_data(part : MimePart, data : LibC::Char*, size : LibC::SizeT) : Int32
  fun curl_mime_filedata(part : MimePart, path : LibC::Char*) : Int32
  fun curl_mime_type(part : MimePart, mime_type : LibC::Char*) : Int32
end
