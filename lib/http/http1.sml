(* Http1: Pure sans-I/O RFC 9112 HTTP/1.1 incremental parser and wire serializer
   with strict request-smuggling defenses and 1-byte chunk invariance
   (docs/plans/lib/http.md, M5).

   Implements: HTTP1 *)
structure Http1 :> HTTP1 =
struct
  type request_head = {
    method : HttpTypes.method,
    target : string,
    version : HttpTypes.version,
    headers : HttpTypes.headers,
    keepAlive : bool
  }

  type response_head = {
    version : HttpTypes.version,
    status : HttpTypes.status,
    reason : string,
    headers : HttpTypes.headers,
    keepAlive : bool
  }

  datatype 'h event =
      Head of 'h
    | BodyChunk of Word8Vector.vector
    | Trailers of HttpTypes.headers
    | MessageDone

  datatype body_mode =
      NoBody
    | FixedLen of IntInf.int
    | ChunkedSize
    | ChunkedData of int
    | ChunkedCrlf
    | ChunkedTrailers
    | UntilEof

  datatype stage =
      StartLine
    | Headers
    | Body of body_mode

  type 'h parser_core = {
    isRequest : bool,
    reqMethod : HttpTypes.method,
    limits : HttpLimits.limits,
    stage : stage ref,
    buf : ByteBuf.t,
    pos : int ref,
    startLine : string ref,
    hdrAcc : (string * string) list ref,
    hdrBytes : int ref,
    hdrCount : int ref,
    bodyBytes : IntInf.int ref,
    trailers : (string * string) list ref,
    trailerBytes : int ref,
    trailerCount : int ref
  }

  type request_parser = request_head parser_core
  type response_parser = response_head parser_core

  val i0 = IntInf.fromInt 0
  val toLower = Ascii.toLower
  fun isOws (c : char) : bool = c = #" " orelse c = #"\t"
  val trimOws = Ascii.trimWith isOws
  val trimRightOws = Ascii.trimRightWith isOws

  fun isValidTargetStr (s : string) : bool =
    String.size s > 0
    andalso CharVector.all (fn c => let val o0 = Char.ord c in o0 >= 0x21 andalso o0 <= 0x7E end) s

  fun isValidHostValue (h : string) : bool =
    String.size h > 0
    andalso not (CharVector.exists (fn c =>
      Char.ord c <= 0x20 orelse Char.ord c >= 0x7F
      orelse c = #"@" orelse c = #"/" orelse c = #"\\" orelse c = #"?" orelse c = #"#") h)
    andalso isSome (HostPort.fromString h)

  fun bufSubVector (buf : ByteBuf.t, off : int, len : int) : Word8Vector.vector =
    Word8Vector.tabulate (len, fn i => ByteBuf.sub (buf, off + i))

  fun bufSubString (buf : ByteBuf.t, off : int, len : int) : string =
    CharVector.tabulate (len, fn i => Char.chr (Word8.toInt (ByteBuf.sub (buf, off + i))))

  fun newCore (isReq, reqM, limits) : 'h parser_core = {
    isRequest = isReq,
    reqMethod = reqM,
    limits = limits,
    stage = ref StartLine,
    buf = ByteBuf.new 1024,
    pos = ref 0,
    startLine = ref "",
    hdrAcc = ref [],
    hdrBytes = ref 0,
    hdrCount = ref 0,
    bodyBytes = ref i0,
    trailers = ref [],
    trailerBytes = ref 0,
    trailerCount = ref 0
  }

  fun newRequestParser limits : request_parser = newCore (true, HttpTypes.Get, limits)
  fun newResponseParser (limits, {requestMethod}) : response_parser = newCore (false, requestMethod, limits)

  fun resetForNext (p : 'h parser_core) =
    (#stage p := StartLine;
     #startLine p := "";
     #hdrAcc p := [];
     #hdrBytes p := 0;
     #hdrCount p := 0;
     #bodyBytes p := i0;
     #trailers p := [];
     #trailerBytes p := 0;
     #trailerCount p := 0)

  fun compactBuf (p : 'h parser_core) =
    let
      val total = ByteBuf.length (#buf p)
      val off = !(#pos p)
    in
      if off = 0 then ()
      else if off >= total then (ByteBuf.clear (#buf p); #pos p := 0)
      else if off >= 4096 then
        let val rem = bufSubVector (#buf p, off, total - off)
        in ByteBuf.clear (#buf p); ByteBuf.pushBytes (#buf p, rem); #pos p := 0 end
      else ()
    end

  (* Read one strict CRLF-terminated line; rejects bare LF or bare CR (RFC 9112 smuggling defense!) *)
  fun readStrictLine (p : 'h parser_core, maxLen : int) : string option =
    let
      val total = ByteBuf.length (#buf p)
      val start = !(#pos p)
      fun scan (i : int) : string option =
        if i >= total then
          if total - start > maxLen then
            HttpError.fail (HttpError.LimitExceeded, "HTTP1-LINE-LIMIT", "HTTP/1.1 line exceeds max length")
          else NONE
        else
          let val b = ByteBuf.sub (#buf p, i)
          in
            if b = 0wx0A then
              (* Bare LF without preceding CR -> strict smuggling rejection! *)
              HttpError.fail (HttpError.RequestSmuggling, "HTTP1-BARE-LF", "bare LF in HTTP/1.1 header/start line")
            else if b = 0wx0D then
              if i + 1 >= total then
                if i - start > maxLen then
                  HttpError.fail (HttpError.LimitExceeded, "HTTP1-LINE-LIMIT", "HTTP/1.1 line exceeds max length")
                else NONE
              else if ByteBuf.sub (#buf p, i + 1) <> 0wx0A then
                HttpError.fail (HttpError.RequestSmuggling, "HTTP1-BARE-CR", "bare CR in HTTP/1.1 header/start line")
              else if i - start > maxLen then
                HttpError.fail (HttpError.LimitExceeded, "HTTP1-LINE-LIMIT", "HTTP/1.1 line exceeds max length")
              else
                let
                  val line = bufSubString (#buf p, start, i - start)
                  val () = #pos p := i + 2
                in SOME line end
            else if i - start >= maxLen then
              HttpError.fail (HttpError.LimitExceeded, "HTTP1-LINE-LIMIT", "HTTP/1.1 line exceeds max length")
            else scan (i + 1)
          end
    in scan start end

  fun parseHeaderLine (line : string) : string * string =
    let
      val n = String.size line
      val () =
        if n > 0 andalso (String.sub (line, 0) = #" " orelse String.sub (line, 0) = #"\t") then
          HttpError.fail (HttpError.RequestSmuggling, "HTTP1-OBSFOLD", "obs-fold continuation header rejected")
        else ()
      fun findColon i =
        if i >= n then HttpError.fail (HttpError.InvalidHeader, "HTTP1-HDR-COLON", "header missing ':'")
        else if String.sub (line, i) = #":" then i
        else findColon (i + 1)
      val cp = findColon 0
      val name = String.substring (line, 0, cp)
      val () =
        if not (HttpTypes.isValidFieldName name) then
          (* Also catches any space/tab before ':'! *)
          HttpError.fail (HttpError.RequestSmuggling, "HTTP1-HDR-NAME", "invalid header field name (or whitespace before ':')")
        else ()
      val value = trimOws (String.extract (line, cp + 1, NONE))
      val () =
        if not (HttpTypes.isValidFieldValue value) then
          HttpError.fail (HttpError.InvalidHeader, "HTTP1-HDR-VAL", "invalid header field value")
        else ()
    in (name, value) end

  fun parseStrictNonNegIntInf (s : string) : IntInf.int =
    let val n = String.size s
    in
      if n = 0 orelse n > 20 orelse not (CharVector.all Char.isDigit s) then
        HttpError.fail (HttpError.InvalidFraming, "HTTP1-CL", "invalid Content-Length: " ^ s)
      else
        case IntInf.fromString s of
          SOME v => v
        | NONE => HttpError.fail (HttpError.InvalidFraming, "HTTP1-CL", "unparseable Content-Length")
    end

  fun parseHexChunkSize (line : string, maxRem : IntInf.int) : int =
    let
      val n = String.size line
      fun findSemi i = if i >= n then n else if String.sub (line, i) = #";" then i else findSemi (i + 1)
      val semiPos = findSemi 0
      val rawSize = String.substring (line, 0, semiPos)
      val () =
        if String.size rawSize > 0 andalso isOws (String.sub (rawSize, 0)) then
          HttpError.fail (HttpError.RequestSmuggling, "HTTP1-CHUNK-WS", "leading whitespace in chunk size")
        else ()
      val sizePart =
        if semiPos < n then
          let
            val ext = String.extract (line, semiPos, NONE)
            val () =
              if not (HttpTypes.isValidFieldValue ext) then
                HttpError.fail (HttpError.InvalidFraming, "HTTP1-CHUNK-EXT", "invalid characters in chunk extension")
              else ()
          in trimRightOws rawSize end
        else rawSize
      val sn = String.size sizePart
      val () =
        if sn = 0 orelse sn > 16 then
          HttpError.fail (HttpError.InvalidFraming, "HTTP1-CHUNK-SIZE", "invalid chunk size")
        else ()
      val maxChunkCap = IntInf.min (IntInf.fromInt 1073741824, IntInf.max (i0, maxRem))
      fun acc (i, v) =
        if i >= sn then v
        else
          let
            val c = String.sub (sizePart, i)
            val d =
              if c >= #"0" andalso c <= #"9" then Char.ord c - Char.ord #"0"
              else if c >= #"a" andalso c <= #"f" then 10 + Char.ord c - Char.ord #"a"
              else if c >= #"A" andalso c <= #"F" then 10 + Char.ord c - Char.ord #"A"
              else HttpError.fail (HttpError.InvalidFraming, "HTTP1-CHUNK-HEX", "non-hex chunk size digit")
            val next = IntInf.+ (IntInf.* (v, IntInf.fromInt 16), IntInf.fromInt d)
          in
            if IntInf.> (next, maxChunkCap) then
              HttpError.fail (HttpError.LimitExceeded, "HTTP1-BODY-LIMIT", "chunk size exceeds maxBodyBytes")
            else acc (i + 1, next)
          end
    in IntInf.toInt (acc (0, i0)) end

  fun determineFraming (isReq : bool, reqMethod : HttpTypes.method, status : int, ver : HttpTypes.version,
                        hdrs : HttpTypes.headers, maxBodyBytes : int) : body_mode * bool =
    let
      val connVals = List.concat (List.map (fn v => List.map (fn t => toLower (trimOws t)) (String.fields (fn c => c = #",") v))
                                    (HttpTypes.getAllHeaders (hdrs, "connection")))
      val hasClose = List.exists (fn t => t = "close") connVals
      val hasKeepAlive = List.exists (fn t => t = "keep-alive") connVals
      val keepAlive =
        case ver of
          HttpTypes.Http11 => not hasClose
        | _ => hasKeepAlive andalso not hasClose

      val teRaw = HttpTypes.getAllHeaders (hdrs, "transfer-encoding")
      val clRaw = HttpTypes.getAllHeaders (hdrs, "content-length")
      (* RFC 9112 section 6.3 smuggling defense: NEVER allow both CL and TE! *)
      val () =
        if not (null teRaw) andalso not (null clRaw) then
          HttpError.fail (HttpError.RequestSmuggling, "HTTP1-CL-TE", "both Content-Length and Transfer-Encoding present")
        else ()
      val () =
        if isReq andalso ver = HttpTypes.Http10 andalso not (null teRaw) then
          HttpError.fail (HttpError.RequestSmuggling, "HTTP1-TE-10", "Transfer-Encoding not allowed in HTTP/1.0 request")
        else ()
      (* Parse and validate Content-Length (splitting comma-separated lists and rejecting conflicts!) *)
      val clOpt =
        if null clRaw then NONE
        else
          let
            val tokens = List.concat (List.map (fn v => List.map trimOws (String.fields (fn c => c = #",") v)) clRaw)
            val nums = List.map parseStrictNonNegIntInf tokens
          in
            case nums of
              [] => NONE
            | x :: xs =>
                if List.all (fn y => y = x) xs then SOME x
                else HttpError.fail (HttpError.RequestSmuggling, "HTTP1-CL-CONFLICT", "conflicting duplicate Content-Length headers")
          end
      val isChunked =
        if null teRaw then false
        else
          let
            val () =
              if not isReq andalso ((status >= 100 andalso status < 200) orelse status = 204) then
                HttpError.fail (HttpError.InvalidFraming, "HTTP1-TE-NOBODY", "Transfer-Encoding forbidden on 1xx/204 response")
              else ()
            val codings =
              List.concat (List.map (fn v => List.map (fn t => toLower (trimOws t)) (String.fields (fn c => c = #",") v)) teRaw)
            val () =
              if null codings orelse List.exists (fn c => c = "") codings then
                HttpError.fail (HttpError.RequestSmuggling, "HTTP1-TE-EMPTY", "empty coding in Transfer-Encoding")
              else ()
          in
            case List.rev codings of
              ["chunked"] => true
            | "chunked" :: rest =>
                if List.exists (fn c => c = "chunked") rest then
                  HttpError.fail (HttpError.RequestSmuggling, "HTTP1-TE-DUP-CHUNKED", "duplicate chunked Transfer-Encoding")
                else
                  HttpError.fail (HttpError.InvalidFraming, "HTTP1-TE-UNSUP", "unsupported non-chunked Transfer-Encoding")
            | _ =>
                if isReq orelse List.exists (fn c => c = "chunked") codings then
                  HttpError.fail (HttpError.RequestSmuggling, "HTTP1-TE-NONCHUNKED", "Transfer-Encoding must end with chunked")
                else
                  HttpError.fail (HttpError.InvalidFraming, "HTTP1-TE", "Transfer-Encoding must end with chunked")
          end
      val noRespBody =
        not isReq
        andalso (reqMethod = HttpTypes.Head
                 orelse (reqMethod = HttpTypes.Connect andalso status >= 200 andalso status < 300)
                 orelse (status >= 100 andalso status < 200)
                 orelse status = 204
                 orelse status = 304)
    in
      if noRespBody then (NoBody, keepAlive)
      else if isChunked then (ChunkedSize, keepAlive)
      else
        case clOpt of
          SOME n =>
            if IntInf.> (n, IntInf.fromInt maxBodyBytes) then
              HttpError.fail (HttpError.LimitExceeded, "HTTP1-BODY-LIMIT", "Content-Length exceeds maxBodyBytes")
            else if n = i0 then (NoBody, keepAlive)
            else (FixedLen n, keepAlive)
        | NONE =>
            if isReq then (NoBody, keepAlive)
            else (UntilEof, false)
    end

  fun parseVersionToken s =
    if s = "HTTP/1.1" then HttpTypes.Http11
    else if s = "HTTP/1.0" then HttpTypes.Http10
    else HttpError.fail (HttpError.ProtocolError, "HTTP1-VERSION", "unsupported HTTP version: " ^ s)

  fun feedCore (p : 'h parser_core,
                parseHead : string * HttpTypes.headers -> (bool -> 'h) * int * HttpTypes.version,
                sl : Word8VectorSlice.slice) : 'h event list =
    let
      val () = if Word8VectorSlice.length sl > 0 then ByteBuf.pushSlice (#buf p, sl) else ()
      val evsRev = ref ([] : 'h event list)
      fun emit (e : 'h event) : unit = evsRev := e :: !evsRev
      val lim = #limits p

      fun step () : unit =
        case !(#stage p) of
          StartLine =>
            (case readStrictLine (p, #maxRequestLineBytes lim) of
               NONE => ()
             | SOME line =>
                 if line = "" andalso #isRequest p then
                   HttpError.fail (HttpError.InvalidFraming, "HTTP1-EMPTY-START", "empty HTTP/1.1 start line")
                 else
                   (#startLine p := line; #stage p := Headers; step ()))
        | Headers =>
            (case readStrictLine (p, #maxHeaderBytes lim) of
               NONE => ()
             | SOME "" =>
                 let
                   val hdrs = HttpTypes.headersFromList (List.rev (!(#hdrAcc p)))
                   val (mkHead, statusCode, ver) = parseHead (!(#startLine p), hdrs)
                   val (bmode, keepAlive) = determineFraming (#isRequest p, #reqMethod p, statusCode, ver, hdrs, #maxBodyBytes lim)
                   val headFinal = mkHead keepAlive
                 in
                   emit (Head headFinal);
                   case bmode of
                     NoBody => (emit MessageDone; resetForNext p; step ())
                   | _ => (#stage p := Body bmode; step ())
                 end
             | SOME line =>
                 let
                   val () = #hdrCount p := !(#hdrCount p) + 1
                   val () = #hdrBytes p := !(#hdrBytes p) + String.size line + 2
                   val () =
                     if !(#hdrCount p) > #maxHeaderCount lim orelse !(#hdrBytes p) > #maxHeaderBytes lim then
                       HttpError.fail (HttpError.LimitExceeded, "HTTP1-HDR-LIMIT", "HTTP/1.1 headers exceed limit")
                     else ()
                   val kv = parseHeaderLine line
                 in #hdrAcc p := kv :: !(#hdrAcc p); step () end)
        | Body bmode =>
            let
              val total = ByteBuf.length (#buf p)
              val off = !(#pos p)
              val avail = total - off
            in
              case bmode of
                NoBody => (emit MessageDone; resetForNext p; step ())
              | FixedLen rem =>
                  if avail <= 0 then ()
                  else
                    let
                      val take = if IntInf.> (rem, IntInf.fromInt avail) then avail else IntInf.toInt rem
                      val newBodyBytes = IntInf.+ (!(#bodyBytes p), IntInf.fromInt take)
                      val () =
                        if IntInf.> (newBodyBytes, IntInf.fromInt (#maxBodyBytes lim)) then
                          HttpError.fail (HttpError.LimitExceeded, "HTTP1-BODY-LIMIT", "HTTP/1.1 body exceeds maxBodyBytes")
                        else #bodyBytes p := newBodyBytes
                      val chunk = bufSubVector (#buf p, off, take)
                      val () = #pos p := off + take
                      val () = emit (BodyChunk chunk)
                      val newRem = IntInf.- (rem, IntInf.fromInt take)
                    in
                      if newRem = i0 then (emit MessageDone; resetForNext p; step ())
                      else (#stage p := Body (FixedLen newRem); ())
                    end
              | UntilEof =>
                  if avail <= 0 then ()
                  else
                    let
                      val newBodyBytes = IntInf.+ (!(#bodyBytes p), IntInf.fromInt avail)
                      val () =
                        if IntInf.> (newBodyBytes, IntInf.fromInt (#maxBodyBytes lim)) then
                          HttpError.fail (HttpError.LimitExceeded, "HTTP1-BODY-LIMIT", "HTTP/1.1 close-delimited body exceeds maxBodyBytes")
                        else #bodyBytes p := newBodyBytes
                      val chunk = bufSubVector (#buf p, off, avail)
                      val () = #pos p := off + avail
                    in emit (BodyChunk chunk) end
              | ChunkedSize =>
                  (case readStrictLine (p, #maxChunkLineBytes lim) of
                     NONE => ()
                   | SOME line =>
                       let
                         val maxRem = IntInf.- (IntInf.fromInt (#maxBodyBytes lim), !(#bodyBytes p))
                         val sz = parseHexChunkSize (line, maxRem)
                       in
                         if sz = 0 then (#stage p := Body ChunkedTrailers; step ())
                         else (#stage p := Body (ChunkedData sz); step ())
                       end)
              | ChunkedData rem =>
                  if avail <= 0 then ()
                  else
                    let
                      val take = Int.min (rem, avail)
                      val newBodyBytes = IntInf.+ (!(#bodyBytes p), IntInf.fromInt take)
                      val () =
                        if IntInf.> (newBodyBytes, IntInf.fromInt (#maxBodyBytes lim)) then
                          HttpError.fail (HttpError.LimitExceeded, "HTTP1-BODY-LIMIT", "chunked HTTP/1.1 body exceeds maxBodyBytes")
                        else #bodyBytes p := newBodyBytes
                      val chunk = bufSubVector (#buf p, off, take)
                      val () = #pos p := off + take
                      val () = emit (BodyChunk chunk)
                      val newRem = rem - take
                    in
                      if newRem = 0 then (#stage p := Body ChunkedCrlf; step ())
                      else #stage p := Body (ChunkedData newRem)
                    end
              | ChunkedCrlf =>
                  if avail < 2 then ()
                  else if ByteBuf.sub (#buf p, off) = 0wx0D andalso ByteBuf.sub (#buf p, off + 1) = 0wx0A then
                    (#pos p := off + 2; #stage p := Body ChunkedSize; step ())
                  else HttpError.fail (HttpError.InvalidFraming, "HTTP1-CHUNK-CRLF", "expected CRLF after chunk payload")
              | ChunkedTrailers =>
                  (case readStrictLine (p, #maxHeaderBytes lim) of
                     NONE => ()
                   | SOME "" =>
                       (if not (null (!(#trailers p))) then
                          emit (Trailers (HttpTypes.headersFromList (List.rev (!(#trailers p)))))
                        else ();
                        emit MessageDone;
                        resetForNext p;
                        step ())
                   | SOME line =>
                       let
                         val () = #trailerCount p := !(#trailerCount p) + 1
                         val () = #trailerBytes p := !(#trailerBytes p) + String.size line + 2
                         val () =
                           if !(#trailerCount p) > #maxHeaderCount lim orelse !(#trailerBytes p) > #maxHeaderBytes lim then
                             HttpError.fail (HttpError.LimitExceeded, "HTTP1-TRAILER-LIMIT", "chunked trailers exceed limit")
                           else ()
                         val (tk, tv) = parseHeaderLine line
                         val ltk = toLower tk
                         val () =
                           if ltk = "transfer-encoding" orelse ltk = "content-length" orelse ltk = "host" then
                             HttpError.fail (HttpError.RequestSmuggling, "HTTP1-TRAILER-FORBIDDEN", "forbidden framing header in chunked trailers: " ^ tk)
                           else ()
                       in #trailers p := (tk, tv) :: !(#trailers p); step () end)
            end
      val () = step ()
      val () = compactBuf p
    in List.rev (!evsRev) end

  fun hostPortNorm (scheme : string, hpStr : string) : (string * int) option =
    let val defPort = if scheme = "https" then 443 else 80
    in
      case HostPort.fromString hpStr of
        NONE => NONE
      | SOME hp =>
          let
            val {host, port} = HostPort.withDefaultPort (hp, defPort)
            val hStr =
              case host of
                HostPort.Name s => toLower s
              | HostPort.Addr (ip, NONE) => toLower (IpAddr.toString ip)
              | HostPort.Addr (ip, SOME z) => toLower (IpAddr.toString ip ^ "%" ^ z)
          in SOME (hStr, port) end
    end

  fun parseReqHead (line : string, hdrs : HttpTypes.headers) : (bool -> request_head) * int * HttpTypes.version =
    case String.fields (fn c => c = #" ") line of
      [mStr, target, vStr] =>
        let
          val m = HttpTypes.methodFromString mStr
          val ver = parseVersionToken vStr
          val () =
            if not (isValidTargetStr target) then
              HttpError.fail (HttpError.InvalidFraming, "HTTP1-TARGET", "empty or invalid HTTP/1.1 request target")
            else ()
          val hosts = HttpTypes.getAllHeaders (hdrs, "host")
          val () =
            case hosts of
              [] =>
                if ver = HttpTypes.Http11 then
                  HttpError.fail (HttpError.InvalidHeader, "HTTP1-HOST", "HTTP/1.1 request missing Host header")
                else ()
            | [h] =>
                if not (isValidHostValue h) then
                  HttpError.fail (HttpError.InvalidHeader, "HTTP1-HOST-VAL", "invalid Host header value: " ^ h)
                else
                  let val lt = toLower target
                  in
                    if String.isPrefix "http://" lt orelse String.isPrefix "https://" lt then
                      (let
                         val u = Uri.parse (Uri.Rfc3986, target)
                         val sch = Option.getOpt (Option.map toLower (#scheme (Uri.components u)), "http")
                       in
                         case Uri.authority u of
                           SOME {host = uh, port = up, ...} =>
                             let
                               val uHostStr =
                                 case uh of
                                   Uri.RegName s => s
                                 | Uri.IPv4 s => s
                                 | Uri.IPv6 s => "[" ^ s ^ "]"
                                 | Uri.IPvFuture s => "[" ^ s ^ "]"
                               val uAuth = case up of SOME p => uHostStr ^ ":" ^ Int.toString p | NONE => uHostStr
                             in
                               if hostPortNorm (sch, uAuth) <> hostPortNorm (sch, h) then
                                 HttpError.fail (HttpError.RequestSmuggling, "HTTP1-HOST-MISMATCH", "absolute-form target host disagrees with Host header")
                               else ()
                             end
                         | NONE => HttpError.fail (HttpError.InvalidFraming, "HTTP1-TARGET-AUTH", "absolute-form target missing authority")
                       end handle HttpError.Error e => raise HttpError.Error e
                                | _ => HttpError.fail (HttpError.InvalidFraming, "HTTP1-TARGET-URI", "malformed absolute-form target"))
                    else ()
                  end
            | _ => HttpError.fail (HttpError.RequestSmuggling, "HTTP1-DUP-HOST", "multiple Host headers")
        in
          (fn keepAlive => {method = m, target = target, version = ver, headers = hdrs, keepAlive = keepAlive}, 0, ver)
        end
    | _ => HttpError.fail (HttpError.InvalidFraming, "HTTP1-REQLINE", "malformed HTTP/1.1 request-line")

  fun parseRespHead (line : string, hdrs : HttpTypes.headers) : (bool -> response_head) * int * HttpTypes.version =
    let
      val n = String.size line
      fun findSp i = if i >= n then NONE else if String.sub (line, i) = #" " then SOME i else findSp (i + 1)
    in
      case findSp 0 of
        NONE => HttpError.fail (HttpError.InvalidFraming, "HTTP1-STATUSLINE", "malformed HTTP/1.1 status-line")
      | SOME sp1 =>
          let
            val ver = parseVersionToken (String.substring (line, 0, sp1))
            val rest = String.extract (line, sp1 + 1, NONE)
            val rn = String.size rest
            val (codeStr, reason) =
              if rn = 3 then (rest, "")
              else if rn >= 4 andalso String.sub (rest, 3) = #" " then
                (String.substring (rest, 0, 3), String.extract (rest, 4, NONE))
              else HttpError.fail (HttpError.InvalidFraming, "HTTP1-STATUS", "malformed HTTP/1.1 status code")
            val code =
              if CharVector.all Char.isDigit codeStr then Option.valOf (Int.fromString codeStr)
              else HttpError.fail (HttpError.InvalidFraming, "HTTP1-STATUS", "non-numeric status code")
            val () =
              if code < 100 orelse code > 599 then
                HttpError.fail (HttpError.InvalidFraming, "HTTP1-STATUS", "status code out of 100..599")
              else if not (HttpTypes.isValidFieldValue reason) then
                HttpError.fail (HttpError.InvalidHeader, "HTTP1-REASON", "invalid characters in HTTP/1.1 reason phrase")
              else ()
          in
            (fn keepAlive => {version = ver, status = code, reason = reason, headers = hdrs, keepAlive = keepAlive}, code, ver)
          end
    end

  fun feedRequest (p, sl) = feedCore (p, parseReqHead, sl)
  fun feedResponse (p, sl) = feedCore (p, parseRespHead, sl)

  fun eofResponse (p : response_parser) : response_head event list =
    case !(#stage p) of
      Body UntilEof => (resetForNext p; [MessageDone])
    | StartLine =>
        if ByteBuf.length (#buf p) - !(#pos p) = 0 then []
        else HttpError.fail (HttpError.UnexpectedEof, "HTTP1-EOF", "truncated HTTP/1.1 status line")
    | _ => HttpError.fail (HttpError.UnexpectedEof, "HTTP1-EOF", "unexpected EOF mid-HTTP/1.1 response")

  (* ---- Wire Serializers ---- *)

  fun serializeRequestHead (req : HttpTypes.request) : Word8Vector.vector =
    let
      val mStr = HttpTypes.methodToString (#method req)
      val () =
        if not (HttpTypes.isValidFieldName mStr) then
          HttpError.fail (HttpError.InvalidHeader, "HTTP1-METHOD", "invalid HTTP method token")
        else if not (isValidTargetStr (#target req)) then
          HttpError.fail (HttpError.InvalidHeader, "HTTP1-STARTLINE-TARGET", "request target is empty or contains whitespace/CTL")
        else if #authority req <> "" andalso not (isValidHostValue (#authority req)) then
          HttpError.fail (HttpError.InvalidHeader, "HTTP1-AUTH", "invalid request authority/Host")
        else ()
      val hdrs0 = #headers req
      val () =
        if HttpTypes.hasHeader (hdrs0, "content-length") andalso HttpTypes.hasHeader (hdrs0, "transfer-encoding") then
          HttpError.fail (HttpError.RequestSmuggling, "HTTP1-CL-TE", "refusing to serialize both Content-Length and Transfer-Encoding")
        else ()
      val buf = ByteBuf.new 256
      val verStr = case #version req of HttpTypes.Http10 => "HTTP/1.0" | _ => "HTTP/1.1"
      val () = ByteBuf.pushString (buf, mStr ^ " " ^ #target req ^ " " ^ verStr ^ "\r\n")
      val hdrs1 =
        if HttpTypes.hasHeader (hdrs0, "host") orelse #authority req = "" then hdrs0
        else HttpTypes.addHeader (HttpTypes.emptyHeaders, "Host", #authority req)
      val hdrs2 = if HttpTypes.hasHeader (hdrs0, "host") orelse #authority req = "" then hdrs0 else HttpTypes.mergeHeaders (hdrs1, hdrs0)
      val hdrs3 =
        if HttpTypes.hasHeader (hdrs2, "content-length") orelse HttpTypes.hasHeader (hdrs2, "transfer-encoding") then hdrs2
        else
          case HttpTypes.bodyLength (#body req) of
            SOME n =>
              if n = i0 andalso (#method req = HttpTypes.Get orelse #method req = HttpTypes.Head orelse #method req = HttpTypes.Delete orelse #method req = HttpTypes.Options) then hdrs2
              else HttpTypes.addHeader (hdrs2, "Content-Length", IntInf.toString n)
          | NONE => HttpTypes.addHeader (hdrs2, "Transfer-Encoding", "chunked")
      val () = List.app (fn (k, v) => ByteBuf.pushString (buf, k ^ ": " ^ v ^ "\r\n")) (HttpTypes.headersToList hdrs3)
      val () = ByteBuf.pushString (buf, "\r\n")
    in ByteBuf.toVector buf end

  fun serializeResponseHead (resp : HttpTypes.response) : Word8Vector.vector =
    let
      val st = #status resp
      val () =
        if st < 100 orelse st > 599 then
          HttpError.fail (HttpError.InvalidHeader, "HTTP1-STATUS", "HTTP response status out of 100..599")
        else ()
      val rsn = if #reason resp = "" then HttpTypes.reasonPhrase st else #reason resp
      val () =
        if not (HttpTypes.isValidFieldValue rsn) then
          HttpError.fail (HttpError.InvalidHeader, "HTTP1-STARTLINE-CRLF", "response reason phrase contains invalid characters")
        else ()
      val hdrs0 = #headers resp
      val () =
        if HttpTypes.hasHeader (hdrs0, "content-length") andalso HttpTypes.hasHeader (hdrs0, "transfer-encoding") then
          HttpError.fail (HttpError.RequestSmuggling, "HTTP1-CL-TE", "refusing to serialize both Content-Length and Transfer-Encoding")
        else ()
      val is1xxOr204 = (st >= 100 andalso st < 200) orelse st = 204
      val noBodyStatus = is1xxOr204 orelse st = 304
      val hdrsClean =
        if is1xxOr204 then
          HttpTypes.removeHeader (HttpTypes.removeHeader (hdrs0, "content-length"), "transfer-encoding")
        else if st = 304 then
          HttpTypes.removeHeader (hdrs0, "transfer-encoding")
        else hdrs0
      val buf = ByteBuf.new 256
      val verStr = case #version resp of HttpTypes.Http10 => "HTTP/1.0" | _ => "HTTP/1.1"
      val () = ByteBuf.pushString (buf, verStr ^ " " ^ Int.toString st ^ " " ^ rsn ^ "\r\n")
      val hdrs1 =
        if noBodyStatus orelse HttpTypes.hasHeader (hdrsClean, "content-length") orelse HttpTypes.hasHeader (hdrsClean, "transfer-encoding") then hdrsClean
        else
          case HttpTypes.bodyLength (#body resp) of
            SOME n => HttpTypes.addHeader (hdrsClean, "Content-Length", IntInf.toString n)
          | NONE => HttpTypes.addHeader (hdrsClean, "Transfer-Encoding", "chunked")
      val () = List.app (fn (k, v) => ByteBuf.pushString (buf, k ^ ": " ^ v ^ "\r\n")) (HttpTypes.headersToList hdrs1)
      val () = ByteBuf.pushString (buf, "\r\n")
    in ByteBuf.toVector buf end

  fun toHexLower (n : int) : string = Ascii.toLower (Int.fmt StringCvt.HEX n)

  fun encodeChunk (data : Word8Vector.vector) : Word8Vector.vector =
    let
      val n = Word8Vector.length data
    in
      if n = 0 then Word8Vector.fromList []
      else
        let val buf = ByteBuf.new (n + 16)
        in
          ByteBuf.pushString (buf, toHexLower n ^ "\r\n");
          ByteBuf.pushBytes (buf, data);
          ByteBuf.pushString (buf, "\r\n");
          ByteBuf.toVector buf
        end
    end

  fun finalChunk (trailersOpt : HttpTypes.headers option) : Word8Vector.vector =
    let val buf = ByteBuf.new 32
    in
      ByteBuf.pushString (buf, "0\r\n");
      (case trailersOpt of
         NONE => ()
       | SOME tr => List.app (fn (k, v) => ByteBuf.pushString (buf, k ^ ": " ^ v ^ "\r\n")) (HttpTypes.headersToList tr));
      ByteBuf.pushString (buf, "\r\n");
      ByteBuf.toVector buf
    end
end
