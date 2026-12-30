(* HttpTypes: Unified HTTP/1.1, HTTP/2, and HTTP/3 request, response, validated
   headers, streaming bodies, and RFC 9110 structured header helpers
   (docs/plans/lib/http.md, M4).

   Implements: HTTP_TYPES *)
structure HttpTypes :> HTTP_TYPES =
struct
  datatype version = Http10 | Http11 | Http2 | Http3

  datatype method =
      Get | Head | Post | Put | Delete | Connect | Options | Trace | Patch
    | CustomMethod of string

  type status = int
  type headers = (string * string) list

  datatype body =
      Empty
    | Bytes of Word8Vector.vector
    | Stream of {
        length : IntInf.int option,
        read : int -> Word8Vector.vector,
        close : unit -> unit
      }

  type request = {
    version : version,
    method : method,
    scheme : string,
    authority : string,
    target : string,
    headers : headers,
    body : body,
    trailers : headers option ref,
    remoteAddr : SockAddr.t option,
    tlsInfo : TlsTypes.connection_info option
  }

  type response = {
    version : version,
    status : status,
    reason : string,
    headers : headers,
    body : body,
    trailers : headers option ref
  }

  type alt_svc = {
    protocol : string,
    host : string option,
    port : int,
    maxAgeSec : int
  }

  datatype byte_range =
      RangeSpan of IntInf.int * IntInf.int
    | RangeFrom of IntInf.int
    | RangeSuffix of IntInf.int

  val toLowerAscii = Ascii.toLower
  fun isOws (c : char) : bool = c = #" " orelse c = #"\t"
  val trimOws = Ascii.trimWith isOws

  fun parseStrictNonNegIntInfCap (s : string, maxDigits : int) : IntInf.int option =
    let val n = String.size s
    in
      if n = 0 orelse n > maxDigits orelse not (CharVector.all Char.isDigit s) then NONE
      else IntInf.fromString s
    end

  fun parseStrictIntRange (s : string, lo : int, hi : int) : int option =
    case parseStrictNonNegIntInfCap (s, 18) of
      NONE => NONE
    | SOME n =>
        if IntInf.< (n, IntInf.fromInt lo) orelse IntInf.> (n, IntInf.fromInt hi) then NONE
        else SOME (IntInf.toInt n)

  (* RFC 9110 section 5.6.2 tchar *)
  fun isTchar (c : char) : bool =
    let val o0 = Char.ord c
    in
      (o0 >= 0x30 andalso o0 <= 0x39)
      orelse (o0 >= 0x41 andalso o0 <= 0x5A)
      orelse (o0 >= 0x61 andalso o0 <= 0x7A)
      orelse c = #"!" orelse c = #"#" orelse c = #"$" orelse c = #"%" orelse c = #"&"
      orelse c = #"'" orelse c = #"*" orelse c = #"+" orelse c = #"-" orelse c = #"."
      orelse c = #"^" orelse c = #"_" orelse c = #"`" orelse c = #"|" orelse c = #"~"
    end

  fun isValidFieldName (s : string) : bool =
    String.size s > 0 andalso CharVector.all isTchar s

  fun isValidFieldValue (s : string) : bool =
    CharVector.all (fn c =>
      let val o0 = Char.ord c
      in o0 = 9 orelse (o0 >= 32 andalso o0 <> 127) end) s

  fun versionToString v =
    case v of
      Http10 => "HTTP/1.0"
    | Http11 => "HTTP/1.1"
    | Http2 => "HTTP/2"
    | Http3 => "HTTP/3"

  fun methodToString m =
    case m of
      Get => "GET" | Head => "HEAD" | Post => "POST" | Put => "PUT"
    | Delete => "DELETE" | Connect => "CONNECT" | Options => "OPTIONS"
    | Trace => "TRACE" | Patch => "PATCH" | CustomMethod s => s

  fun methodFromString s =
    if not (isValidFieldName s) then
      HttpError.fail (HttpError.InvalidHeader, "HTTP-METHOD", "invalid HTTP method token: " ^ s)
    else
      case s of
        "GET" => Get | "HEAD" => Head | "POST" => Post | "PUT" => Put
      | "DELETE" => Delete | "CONNECT" => Connect | "OPTIONS" => Options
      | "TRACE" => Trace | "PATCH" => Patch | _ => CustomMethod s

  fun isSafeMethod m =
    case m of Get => true | Head => true | Options => true | Trace => true | _ => false

  fun isIdempotentMethod m =
    case m of Get => true | Head => true | Options => true | Trace => true | Put => true | Delete => true | _ => false

  val statusSwitchingProtocols = 101
  val statusOk = 200
  val statusCreated = 201
  val statusNoContent = 204
  val statusPartialContent = 206
  val statusMovedPermanently = 301
  val statusFound = 302
  val statusSeeOther = 303
  val statusNotModified = 304
  val statusTemporaryRedirect = 307
  val statusPermanentRedirect = 308
  val statusBadRequest = 400
  val statusUnauthorized = 401
  val statusForbidden = 403
  val statusNotFound = 404
  val statusMethodNotAllowed = 405
  val statusRequestTimeout = 408
  val statusConflict = 409
  val statusGone = 410
  val statusLengthRequired = 411
  val statusPreconditionFailed = 412
  val statusPayloadTooLarge = 413
  val statusUriTooLong = 414
  val statusUnsupportedMediaType = 415
  val statusRangeNotSatisfiable = 416
  val statusTooManyRequests = 429
  val statusRequestHeaderFieldsTooLarge = 431
  val statusInternalServerError = 500
  val statusNotImplemented = 501
  val statusBadGateway = 502
  val statusServiceUnavailable = 503
  val statusGatewayTimeout = 504
  val statusHttpVersionNotSupported = 505

  fun reasonPhrase code =
    case code of
      100 => "Continue" | 101 => "Switching Protocols" | 103 => "Early Hints"
    | 200 => "OK" | 201 => "Created" | 202 => "Accepted" | 204 => "No Content"
    | 206 => "Partial Content"
    | 301 => "Moved Permanently" | 302 => "Found" | 303 => "See Other"
    | 304 => "Not Modified" | 307 => "Temporary Redirect" | 308 => "Permanent Redirect"
    | 400 => "Bad Request" | 401 => "Unauthorized" | 403 => "Forbidden"
    | 404 => "Not Found" | 405 => "Method Not Allowed" | 406 => "Not Acceptable"
    | 407 => "Proxy Authentication Required" | 408 => "Request Timeout"
    | 409 => "Conflict" | 410 => "Gone" | 411 => "Length Required"
    | 412 => "Precondition Failed" | 413 => "Content Too Large"
    | 414 => "URI Too Long" | 415 => "Unsupported Media Type"
    | 416 => "Range Not Satisfiable" | 417 => "Expectation Failed"
    | 421 => "Misdirected Request" | 426 => "Upgrade Required"
    | 428 => "Precondition Required" | 429 => "Too Many Requests"
    | 431 => "Request Header Fields Too Large"
    | 500 => "Internal Server Error" | 501 => "Not Implemented"
    | 502 => "Bad Gateway" | 503 => "Service Unavailable"
    | 504 => "Gateway Timeout" | 505 => "HTTP Version Not Supported"
    | _ => ""

  fun validatePair (k, v) =
    if not (isValidFieldName k) then
      HttpError.fail (HttpError.InvalidHeader, "HTTP-HDR-NAME", "invalid HTTP header name: " ^ k)
    else if not (isValidFieldValue v) then
      HttpError.fail (HttpError.InvalidHeader, "HTTP-HDR-VAL", "invalid HTTP header value for " ^ k)
    else ()

  val emptyHeaders : headers = []

  fun headersFromList pairs =
    (List.app validatePair pairs; pairs)

  fun headersToList h = h

  fun getHeader (h, name) =
    let val ln = toLowerAscii name
    in Option.map #2 (List.find (fn (k, _) => toLowerAscii k = ln) h) end

  fun getAllHeaders (h, name) =
    let val ln = toLowerAscii name
    in List.map #2 (List.filter (fn (k, _) => toLowerAscii k = ln) h) end

  fun hasHeader (h, name) = isSome (getHeader (h, name))

  fun removeHeader (h, name) =
    let val ln = toLowerAscii name
    in List.filter (fn (k, _) => toLowerAscii k <> ln) h end

  fun addHeader (h, name, value) =
    (validatePair (name, value); h @ [(name, value)])

  fun setHeader (h, name, value) =
    (validatePair (name, value); removeHeader (h, name) @ [(name, value)])

  fun mergeHeaders (a, b) = a @ b

  (* ---- Structured Headers ---- *)

  fun parseQMillis (s : string) : int =
    let val t = trimOws s
    in
      if t = "1" orelse t = "1." orelse t = "1.0" orelse t = "1.00" orelse t = "1.000" then 1000
      else if t = "0" orelse t = "0." then 0
      else if String.isPrefix "0." t then
        let
          val frac = String.extract (t, 2, NONE)
          val fnLen = String.size frac
        in
          if fnLen >= 1 andalso fnLen <= 3 andalso CharVector.all Char.isDigit frac then
            let
              val padded =
                if fnLen = 3 then frac
                else if fnLen = 2 then frac ^ "0"
                else frac ^ "00"
            in Option.getOpt (parseStrictIntRange (padded, 0, 999), 0) end
          else 0
        end
      else 0
    end

  fun parseAccept (hdr : string) : (string * int) list =
    let
      val parts = String.fields (fn c => c = #",") hdr
      fun parseOne raw =
        let val trimmed = trimOws raw
        in
          if trimmed = "" then NONE
          else if CharVector.exists (fn c => c = #"/") trimmed then
            case MediaType.parseAccept trimmed of
              {mediaType, q} :: _ => SOME (MediaType.essence mediaType, Real.round (q * 1000.0))
            | [] => NONE
          else
            case String.fields (fn c => c = #";") trimmed of
              [] => NONE
            | tok0 :: params =>
                let
                  val tok = toLowerAscii (trimOws tok0)
                  fun findQ [] = 1000
                    | findQ (p :: ps) =
                        let val tp = trimOws p
                        in
                          if String.isPrefix "q=" tp orelse String.isPrefix "Q=" tp then
                            parseQMillis (String.extract (tp, 2, NONE))
                          else findQ ps
                        end
                in if tok = "" then NONE else SOME (tok, findQ params) end
        end
      val parsed = List.mapPartial parseOne parts
      fun ins (x as (_, q), []) = [x]
        | ins (x as (_, q), (y as (_, qy)) :: rest) =
            if q > qy then x :: y :: rest else y :: ins (x, rest)
    in List.foldl ins [] parsed end

  fun parseByteRange (hdr : string) : byte_range list option =
    let val t = trimOws hdr
    in
      if not (String.isPrefix "bytes=" (toLowerAscii t)) then NONE
      else
        let
          val spec = String.extract (t, 6, NONE)
          val parts = String.fields (fn c => c = #",") spec
          fun parsePart p =
            case String.fields (fn c => c = #"-") (trimOws p) of
              [a, b] =>
                let val ta = trimOws a val tb = trimOws b
                in
                  if ta = "" andalso tb <> "" then
                    (case parseStrictNonNegIntInfCap (tb, 20) of SOME n => if IntInf.> (n, IntInf.fromInt 0) then SOME (RangeSuffix n) else NONE | NONE => NONE)
                  else if ta <> "" andalso tb = "" then
                    (case parseStrictNonNegIntInfCap (ta, 20) of SOME n => if IntInf.>= (n, IntInf.fromInt 0) then SOME (RangeFrom n) else NONE | NONE => NONE)
                  else
                    (case (parseStrictNonNegIntInfCap (ta, 20), parseStrictNonNegIntInfCap (tb, 20)) of
                       (SOME lo, SOME hi) => if IntInf.>= (lo, IntInf.fromInt 0) andalso IntInf.<= (lo, hi) then SOME (RangeSpan (lo, hi)) else NONE
                     | _ => NONE)
                end
            | _ => NONE
          fun collect ([], acc) = if null acc then NONE else SOME (List.rev acc)
            | collect (p :: ps, acc) =
                case parsePart p of
                  SOME r => collect (ps, r :: acc)
                | NONE => NONE
        in collect (parts, []) end
    end

  fun parseAltSvc (hdr : string) : alt_svc list =
    let
      val t = trimOws hdr
    in
      if toLowerAscii t = "clear" orelse t = "" then []
      else
        let
          fun parseOne raw =
            case String.fields (fn c => c = #";") raw of
              [] => NONE
            | head :: params =>
                let
                  val h = trimOws head
                  val n = String.size h
                  fun findEq i = if i >= n then NONE else if String.sub (h, i) = #"=" then SOME i else findEq (i + 1)
                in
                  case findEq 0 of
                    NONE => NONE
                  | SOME eqPos =>
                      let
                        val proto = trimOws (String.substring (h, 0, eqPos))
                        val authRaw = trimOws (String.extract (h, eqPos + 1, NONE))
                        val auth =
                          if String.size authRaw >= 2 andalso String.sub (authRaw, 0) = #"\""
                             andalso String.sub (authRaw, String.size authRaw - 1) = #"\"" then
                            String.substring (authRaw, 1, String.size authRaw - 2)
                          else authRaw
                        val maOpt =
                          List.foldl (fn (p, acc) =>
                            let val tp = trimOws p
                            in
                              if String.isPrefix "ma=" (toLowerAscii tp) then
                                let val rawMa = trimOws (String.extract (tp, 3, NONE))
                                in
                                  case parseStrictNonNegIntInfCap (rawMa, 20) of
                                    SOME n =>
                                      let val maxMa = IntInf.fromInt 31536000
                                      in SOME (IntInf.toInt (IntInf.min (n, maxMa))) end
                                  | NONE => NONE
                                end
                              else acc
                            end) (SOME 86400) params
                      in
                        if not (isValidFieldName proto) then NONE
                        else
                          case maOpt of
                            NONE => NONE
                          | SOME ma =>
                              if String.isPrefix ":" auth then
                                (case parseStrictIntRange (String.extract (auth, 1, NONE), 1, 65535) of
                                   SOME port => SOME {protocol = proto, host = NONE, port = port, maxAgeSec = ma}
                                 | NONE => NONE)
                              else
                                case HostPort.fromString auth of
                                  SOME {host = h, port = SOME port} =>
                                    if port > 0 andalso port <= 65535 then
                                      let
                                        val hStr =
                                          case h of
                                            HostPort.Name s => s
                                          | HostPort.Addr (ip, NONE) => IpAddr.toString ip
                                          | HostPort.Addr (ip, SOME z) => IpAddr.toString ip ^ "%" ^ z
                                      in
                                        SOME {protocol = proto, host = SOME hStr, port = port, maxAgeSec = ma}
                                      end
                                    else NONE
                                | _ => NONE
                      end
                end
        in List.mapPartial parseOne (String.fields (fn c => c = #",") t) end
    end

  fun formatAltSvc ({protocol, host, port, maxAgeSec} : alt_svc) : string =
    let
      val () =
        if not (isValidFieldName protocol) then
          HttpError.fail (HttpError.InvalidHeader, "HTTP-ALTSVC", "invalid Alt-Svc protocol token")
        else if port <= 0 orelse port > 65535 then
          HttpError.fail (HttpError.InvalidHeader, "HTTP-ALTSVC", "Alt-Svc port out of range")
        else if maxAgeSec < 0 then
          HttpError.fail (HttpError.InvalidHeader, "HTTP-ALTSVC", "negative Alt-Svc max-age")
        else
          case host of
            NONE => ()
          | SOME h =>
              if h = "" orelse CharVector.exists (fn c => Char.ord c <= 0x20 orelse Char.ord c >= 0x7F orelse c = #"\"" orelse c = #"\\") h then
                HttpError.fail (HttpError.InvalidHeader, "HTTP-ALTSVC", "invalid Alt-Svc host")
              else ()
      val hp = Option.getOpt (host, "") ^ ":" ^ Int.toString port
    in protocol ^ "=\"" ^ hp ^ "\"; ma=" ^ Int.toString maxAgeSec end

  fun parseCacheControl (hdr : string) : (string * string option) list =
    let
      fun parseOne raw =
        let val s = trimOws raw
        in
          if s = "" then NONE
          else
            let
              val n = String.size s
              fun findEq i = if i >= n then NONE else if String.sub (s, i) = #"=" then SOME i else findEq (i + 1)
            in
              case findEq 0 of
                NONE => SOME (toLowerAscii s, NONE)
              | SOME pos =>
                  let
                    val k = toLowerAscii (trimOws (String.substring (s, 0, pos)))
                    val v0 = trimOws (String.extract (s, pos + 1, NONE))
                    val v =
                      if String.size v0 >= 2 andalso String.sub (v0, 0) = #"\""
                         andalso String.sub (v0, String.size v0 - 1) = #"\"" then
                        String.substring (v0, 1, String.size v0 - 2)
                      else v0
                  in SOME (k, SOME v) end
            end
        end
    in List.mapPartial parseOne (String.fields (fn c => c = #",") hdr) end

  fun etagMatches {strong : bool, a : string, b : string} : bool =
    let
      val ta = trimOws a
      val tb = trimOws b
      val aWeak = String.isPrefix "W/" ta
      val bWeak = String.isPrefix "W/" tb
      val oa = if aWeak then String.extract (ta, 2, NONE) else ta
      val ob = if bWeak then String.extract (tb, 2, NONE) else tb
    in
      if strong then (not aWeak) andalso (not bWeak) andalso oa = ob
      else oa = ob
    end

  (* ---- Request, Response, and Body Helpers ---- *)

  fun formatUriAuthority ({host, port, ...} : Uri.authority_parts) : string =
    let
      val hStr =
        case host of
          Uri.RegName s => s
        | Uri.IPv4 s => s
        | Uri.IPv6 s => "[" ^ s ^ "]"
        | Uri.IPvFuture s => "[" ^ s ^ "]"
    in
      case port of
        SOME p => hStr ^ ":" ^ Int.toString p
      | NONE => hStr
    end

  fun makeRequest {method, url, headers, body} : request =
    let
      val () =
        if not (isValidFieldName (methodToString method)) then
          HttpError.fail (HttpError.InvalidHeader, "HTTP-METHOD", "invalid HTTP method token")
        else ()
      val u =
        Uri.parse (Uri.Rfc3986, url)
        handle _ => HttpError.fail (HttpError.InvalidUri, "HTTP-URI", "malformed URL: " ^ url)
      val c = Uri.components u
      val scheme =
        case #scheme c of
          SOME s => toLowerAscii s
        | NONE => HttpError.fail (HttpError.InvalidUri, "HTTP-URI-SCHEME", "URL missing scheme: " ^ url)
      val () =
        if scheme <> "http" andalso scheme <> "https" andalso scheme <> "ws" andalso scheme <> "wss" then
          HttpError.fail (HttpError.InvalidUri, "HTTP-URI-SCHEME", "unsupported URL scheme: " ^ scheme)
        else ()
      val auth =
        (case Uri.authority u of
           SOME ap =>
             let
               val () =
                 case #port ap of
                   SOME p =>
                     if p <= 0 orelse p > 65535 then
                       HttpError.fail (HttpError.InvalidUri, "HTTP-URI-PORT", "URL port out of range: " ^ url)
                     else ()
                 | NONE => ()
               val hp = formatUriAuthority ap
             in
               if hp = "" orelse hp = ":" orelse CharVector.exists (fn ch => Char.ord ch <= 0x20 orelse Char.ord ch >= 0x7F orelse ch = #"@") hp then
                 HttpError.fail (HttpError.InvalidUri, "HTTP-URI-HOST", "URL missing or invalid host: " ^ url)
               else hp
             end
         | NONE => HttpError.fail (HttpError.InvalidUri, "HTTP-URI-HOST", "URL missing host: " ^ url))
        handle Uri.InvalidUri (_, m) => HttpError.fail (HttpError.InvalidUri, "HTTP-URI-AUTH", m)
      val path0 = #path c
      val path = if path0 = "" then "/" else path0
      val target =
        case #query c of
          SOME q => path ^ "?" ^ q
        | NONE => path
      val () =
        if CharVector.exists (fn ch => Char.ord ch <= 0x20 orelse Char.ord ch >= 0x7F) target then
          HttpError.fail (HttpError.InvalidUri, "HTTP-URI-TARGET", "URL target contains invalid whitespace or control character")
        else ()
    in
      {
        version = Http11,
        method = method,
        scheme = scheme,
        authority = auth,
        target = target,
        headers = headers,
        body = body,
        trailers = ref NONE,
        remoteAddr = NONE,
        tlsInfo = NONE
      }
    end

  fun makeResponse {status, headers, body} : response = {
    version = Http11,
    status = status,
    reason = reasonPhrase status,
    headers = headers,
    body = body,
    trailers = ref NONE
  }

  fun textBody s = Bytes (Byte.stringToBytes s)
  fun jsonBody v = Bytes (Byte.stringToBytes (Json.encode v))

  fun bytesResponse (status, contentType, data) =
    let
      val h0 = setHeader (emptyHeaders, "content-type", contentType)
      val h1 = setHeader (h0, "content-length", Int.toString (Word8Vector.length data))
    in makeResponse {status = status, headers = h1, body = Bytes data} end

  fun textResponse (status, s) =
    bytesResponse (status, "text/plain; charset=utf-8", Byte.stringToBytes s)

  fun jsonResponse (status, v) =
    bytesResponse (status, "application/json; charset=utf-8", Byte.stringToBytes (Json.encode v))

  fun bodyLength b =
    case b of
      Empty => SOME (IntInf.fromInt 0)
    | Bytes v => SOME (IntInf.fromInt (Word8Vector.length v))
    | Stream {length, ...} => length

  fun closeBody b =
    case b of
      Stream {close, ...} => (close () handle _ => ())
    | _ => ()

  fun readBodyBytes {maxBytes} b =
    if maxBytes < 0 then
      (closeBody b; HttpError.fail (HttpError.LimitExceeded, "HTTP-BODY-LIMIT", "negative maxBytes"))
    else
    case b of
      Empty => Word8Vector.fromList []
    | Bytes v =>
        if Word8Vector.length v > maxBytes then
          HttpError.fail (HttpError.LimitExceeded, "HTTP-BODY-LIMIT", "HTTP body exceeds maxBytes")
        else v
    | Stream {length, read, close} =>
        let
          val () =
            case length of
              SOME n =>
                if IntInf.> (n, IntInf.fromInt maxBytes) then
                  (close () handle _ => ();
                   HttpError.fail (HttpError.LimitExceeded, "HTTP-BODY-LIMIT", "HTTP body Content-Length exceeds maxBytes"))
                else ()
            | NONE => ()
          val buf = ByteBuf.new 1024
          fun lp () =
            let
              val rem = maxBytes - ByteBuf.length buf
              val chunk = read (Int.min (16384, rem + 1))
              val cl = Word8Vector.length chunk
            in
              if cl = 0 then ByteBuf.toVector buf
              else if ByteBuf.length buf + cl > maxBytes then
                HttpError.fail (HttpError.LimitExceeded, "HTTP-BODY-LIMIT", "streaming HTTP body exceeds maxBytes")
              else (ByteBuf.pushBytes (buf, chunk); lp ())
            end
          val res = (lp () handle ex => (close () handle _ => (); raise ex))
          val () = (close () handle _ => ())
        in res end

  fun readBodyText opts b = Byte.bytesToString (readBodyBytes opts b)

  fun readBodyJson opts b =
    let val txt = readBodyText opts b
    in
      Json.parse txt
      handle _ => HttpError.fail (HttpError.InvalidFraming, "HTTP-JSON", "invalid JSON HTTP body")
    end
end
