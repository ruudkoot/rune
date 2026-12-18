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
    trailerBytes : int ref
  }

  type request_parser = request_head parser_core
  type response_parser = response_head parser_core

  val i0 = IntInf.fromInt 0
  fun toLower s = String.map Char.toLower s

  fun trimOws (s : string) : string =
    let
      val n = String.size s
      fun isW c = c = #" " orelse c = #"\t"
      fun lo i = if i < n andalso isW (String.sub (s, i)) then lo (i + 1) else i
      fun hi i = if i > 0 andalso isW (String.sub (s, i - 1)) then hi (i - 1) else i
      val a = lo 0 val b = hi n
    in if a >= b then "" else String.substring (s, a, b - a) end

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
    trailerBytes = ref 0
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
     #trailerBytes p := 0)

  fun compactBuf (p : 'h parser_core) =
    let
      val total = ByteBuf.length (#buf p)
      val off = !(#pos p)
    in
      if off = 0 then ()
      else if off >= total then (ByteBuf.clear (#buf p); #pos p := 0)
      else if off >= 4096 then
        let
          val v = ByteBuf.toVector (#buf p)
          val rem = Word8VectorSlice.slice (v, off, NONE)
        in ByteBuf.clear (#buf p); ByteBuf.pushSlice (#buf p, rem); #pos p := 0 end
      else ()
    end

  (* Read one strict CRLF-terminated line; rejects bare LF or bare CR (RFC 9112 smuggling defense!) *)
  fun readStrictLine (p : 'h parser_core, maxLen : int) : string option =
    let
      val total = ByteBuf.length (#buf p)
      val start = !(#pos p)
      fun scan i =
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
                  val v = ByteBuf.toVector (#buf p)
                  val line = Byte.bytesToString (Word8VectorSlice.vector (Word8VectorSlice.slice (v, start, SOME (i - start))))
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
    if String.size s = 0 orelse not (CharVector.all Char.isDigit s) then
      HttpError.fail (HttpError.InvalidFraming, "HTTP1-CL", "invalid Content-Length: " ^ s)
    else
      case IntInf.fromString s of
        SOME n => n
      | NONE => HttpError.fail (HttpError.InvalidFraming, "HTTP1-CL", "unparseable Content-Length")

  fun parseHexChunkSize (line : string) : int =
    let
      (* Ignore optional ;chunk-ext *)
      val n = String.size line
      fun findSemi i = if i >= n then n else if String.sub (line, i) = #";" then i else findSemi (i + 1)
      val sizePart = trimOws (String.substring (line, 0, findSemi 0))
      val sn = String.size sizePart
      val () = if sn = 0 orelse sn > 12 then
                 HttpError.fail (HttpError.InvalidFraming, "HTTP1-CHUNK-SIZE", "invalid chunk size")
               else ()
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
            if IntInf.> (next, IntInf.fromInt 1073741824) then
              HttpError.fail (HttpError.LimitExceeded, "HTTP1-CHUNK-OVERFLOW", "chunk size exceeds limit")
            else acc (i + 1, next)
          end
    in IntInf.toInt (acc (0, i0)) end

  fun determineFraming (isReq : bool, reqMethod : HttpTypes.method, status : int, ver : HttpTypes.version, hdrs : HttpTypes.headers)
      : body_mode * bool =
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
            val codings = List.filter (fn s => s <> "")
              (List.concat (List.map (fn v => List.map (fn t => toLower (trimOws t)) (String.fields (fn c => c = #",") v)) teRaw))
          in
            case List.rev codings of
              "chunked" :: rest =>
                if List.exists (fn c => c = "chunked") rest then
                  HttpError.fail (HttpError.RequestSmuggling, "HTTP1-TE-DUP-CHUNKED", "duplicate chunked Transfer-Encoding")
                else true
            | _ =>
                HttpError.fail (HttpError.InvalidFraming, "HTTP1-TE", "Transfer-Encoding must end with chunked")
          end
    in
      if not isReq andalso (reqMethod = HttpTypes.Head orelse (status >= 100 andalso status < 200) orelse status = 204 orelse status = 304) then
        (NoBody, keepAlive)
      else if isChunked then (ChunkedSize, keepAlive)
      else
        case clOpt of
          SOME n => if n = i0 then (NoBody, keepAlive) else (FixedLen n, keepAlive)
        | NONE =>
            if isReq then (NoBody, keepAlive)
            else (UntilEof, false)
    end

  fun parseVersionToken s =
    if s = "HTTP/1.1" then HttpTypes.Http11
    else if s = "HTTP/1.0" then HttpTypes.Http10
    else HttpError.fail (HttpError.ProtocolError, "HTTP1-VERSION", "unsupported HTTP version: " ^ s)

  fun feedCore (p : 'h parser_core, makeHead : string * HttpTypes.headers * bool -> 'h * int * HttpTypes.version,
                sl : Word8VectorSlice.slice) : 'h event list =
    let
      val () = if Word8VectorSlice.length sl > 0 then ByteBuf.pushSlice (#buf p, sl) else ()
      val evsRev = ref ([] : 'h event list)
      fun emit e = evsRev := e :: !evsRev
      val lim = #limits p

      fun step () =
        case !(#stage p) of
          StartLine =>
            (case readStrictLine (p, #maxRequestLineBytes lim) of
               NONE => ()
             | SOME line =>
                 if line = "" andalso #isRequest p then
                   (* RFC 9112 section 2.2: ignore single leading empty line if any? Keep strict! *)
                   HttpError.fail (HttpError.InvalidFraming, "HTTP1-EMPTY-START", "empty HTTP/1.1 start line")
                 else
                   (#startLine p := line; #stage p := Headers; step ()))
        | Headers =>
            (case readStrictLine (p, #maxHeaderBytes lim) of
               NONE => ()
             | SOME "" =>
                 let
                   val hdrs = HttpTypes.headersFromList (List.rev (!(#hdrAcc p)))
                   val (headVal, statusCode, ver) = makeHead (!(#startLine p), hdrs, false)
                   val (bmode, keepAlive) = determineFraming (#isRequest p, #reqMethod p, statusCode, ver, hdrs)
                   val (headFinal, _, _) = makeHead (!(#startLine p), hdrs, keepAlive)
                   val _ = headVal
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
                      val v = ByteBuf.toVector (#buf p)
                      val chunk = Word8VectorSlice.vector (Word8VectorSlice.slice (v, off, SOME take))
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
                      val v = ByteBuf.toVector (#buf p)
                      val chunk = Word8VectorSlice.vector (Word8VectorSlice.slice (v, off, SOME avail))
                      val () = #pos p := off + avail
                    in emit (BodyChunk chunk) end
              | ChunkedSize =>
                  (case readStrictLine (p, #maxChunkLineBytes lim) of
                     NONE => ()
                   | SOME line =>
                       let val sz = parseHexChunkSize line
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
                      val v = ByteBuf.toVector (#buf p)
                      val chunk = Word8VectorSlice.vector (Word8VectorSlice.slice (v, off, SOME take))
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
                         val () = #trailerBytes p := !(#trailerBytes p) + String.size line + 2
                         val () =
                           if !(#trailerBytes p) > #maxHeaderBytes lim then
                             HttpError.fail (HttpError.LimitExceeded, "HTTP1-TRAILER-LIMIT", "chunked trailers exceed limit")
                           else ()
                         val kv = parseHeaderLine line
                       in #trailers p := kv :: !(#trailers p); step () end)
            end
      val () = step ()
      val () = compactBuf p
    in List.rev (!evsRev) end

  fun buildReqHead (line : string, hdrs : HttpTypes.headers, keepAlive : bool) : request_head * int * HttpTypes.version =
    case String.fields (fn c => c = #" ") line of
      [mStr, target, vStr] =>
        let
          val m = HttpTypes.methodFromString mStr
          val ver = parseVersionToken vStr
          val () =
            if target = "" then HttpError.fail (HttpError.InvalidFraming, "HTTP1-TARGET", "empty request target")
            else if ver = HttpTypes.Http11 andalso not (HttpTypes.hasHeader (hdrs, "host")) then
              HttpError.fail (HttpError.InvalidHeader, "HTTP1-HOST", "HTTP/1.1 request missing Host header")
            else if length (HttpTypes.getAllHeaders (hdrs, "host")) > 1 then
              HttpError.fail (HttpError.RequestSmuggling, "HTTP1-DUP-HOST", "multiple Host headers")
            else ()
        in ({method = m, target = target, version = ver, headers = hdrs, keepAlive = keepAlive}, 0, ver) end
    | _ => HttpError.fail (HttpError.InvalidFraming, "HTTP1-REQLINE", "malformed HTTP/1.1 request-line")

  fun buildRespHead (line : string, hdrs : HttpTypes.headers, keepAlive : bool) : response_head * int * HttpTypes.version =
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
            val () = if code < 100 orelse code > 599 then
                       HttpError.fail (HttpError.InvalidFraming, "HTTP1-STATUS", "status code out of 100..599")
                     else ()
          in ({version = ver, status = code, reason = reason, headers = hdrs, keepAlive = keepAlive}, code, ver) end
    end

  fun feedRequest (p, sl) = feedCore (p, buildReqHead, sl)
  fun feedResponse (p, sl) = feedCore (p, buildRespHead, sl)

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
      val buf = ByteBuf.new 256
      val verStr = case #version req of HttpTypes.Http10 => "HTTP/1.0" | _ => "HTTP/1.1"
      val () = ByteBuf.pushString (buf, HttpTypes.methodToString (#method req) ^ " " ^ #target req ^ " " ^ verStr ^ "\r\n")
      val hdrs0 = #headers req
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
      val buf = ByteBuf.new 256
      val verStr = case #version resp of HttpTypes.Http10 => "HTTP/1.0" | _ => "HTTP/1.1"
      val rsn = if #reason resp = "" then HttpTypes.reasonPhrase (#status resp) else #reason resp
      val () = ByteBuf.pushString (buf, verStr ^ " " ^ Int.toString (#status resp) ^ " " ^ rsn ^ "\r\n")
      val hdrs0 = #headers resp
      val noBodyStatus = (#status resp >= 100 andalso #status resp < 200) orelse #status resp = 204 orelse #status resp = 304
      val hdrs1 =
        if noBodyStatus orelse HttpTypes.hasHeader (hdrs0, "content-length") orelse HttpTypes.hasHeader (hdrs0, "transfer-encoding") then hdrs0
        else
          case HttpTypes.bodyLength (#body resp) of
            SOME n => HttpTypes.addHeader (hdrs0, "Content-Length", IntInf.toString n)
          | NONE => HttpTypes.addHeader (hdrs0, "Transfer-Encoding", "chunked")
      val () = List.app (fn (k, v) => ByteBuf.pushString (buf, k ^ ": " ^ v ^ "\r\n")) (HttpTypes.headersToList hdrs1)
      val () = ByteBuf.pushString (buf, "\r\n")
    in ByteBuf.toVector buf end

  fun toHexLower (n : int) : string =
    let
      val digits = "0123456789abcdef"
      fun lp (0, acc) = if null acc then "0" else String.implode acc
        | lp (k, acc) = lp (k div 16, String.sub (digits, k mod 16) :: acc)
    in lp (n, []) end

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
