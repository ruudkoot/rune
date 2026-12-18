(* HttpBody: Content-Encoding (gzip/deflate/br/zstd), URL form/query, multipart,
   Server-Sent Events, Basic/Bearer Auth, RFC 9110 preconditions, and Range
   slicing (docs/plans/lib/http.md, M4).

   Implements: HTTP_BODY *)
structure HttpBody :> HTTP_BODY =
struct
  datatype content_encoding = Identity | Gzip | Deflate | Br | Zstd

  type multipart_part = {
    name : string,
    filename : string option,
    contentType : string option,
    headers : HttpTypes.headers,
    data : Word8Vector.vector
  }

  type sse_event = {
    eventType : string option,
    data : string,
    id : string option,
    retryMs : int option
  }

  type sse_reader = {
    lineBuf : string ref,
    curEvent : string option ref,
    curData : string list ref,
    curId : string option ref,
    curRetry : int option ref
  }

  datatype precondition_result =
      Proceed
    | NotModified304
    | PreconditionFailed412

  fun toLower s = String.map Char.toLower s

  fun trim s =
    let
      val n = String.size s
      fun isW c = c = #" " orelse c = #"\t"
      fun lo i = if i < n andalso isW (String.sub (s, i)) then lo (i + 1) else i
      fun hi i = if i > 0 andalso isW (String.sub (s, i - 1)) then hi (i - 1) else i
      val a = lo 0 val b = hi n
    in if a >= b then "" else String.substring (s, a, b - a) end

  (* ---- Content-Encoding ---- *)

  fun encodingToString e =
    case e of
      Identity => "identity"
    | Gzip => "gzip"
    | Deflate => "deflate"
    | Br => "br"
    | Zstd => "zstd"

  fun encodingFromString s =
    case toLower (trim s) of
      "" => SOME Identity
    | "identity" => SOME Identity
    | "gzip" => SOME Gzip
    | "x-gzip" => SOME Gzip
    | "deflate" => SOME Deflate
    | "br" => SOME Br
    | "zstd" => SOME Zstd
    | _ => NONE

  fun negotiateEncoding (acceptHdr : string) : content_encoding =
    let
      val items = HttpTypes.parseAccept acceptHdr
      fun pick [] = Identity
        | pick ((tok, q) :: rest) =
            if q <= 0 then pick rest
            else if tok = "*" then Gzip
            else
              case encodingFromString tok of
                SOME e => e
              | NONE => pick rest
    in pick items end

  fun compressBytes (enc, data) =
    case enc of
      Identity => data
    | Gzip => Gzip.compress Deflate.Default data
    | Deflate => Zlib.compress Deflate.Default data
    | Br => Brotli.compress Deflate.Default data
    | Zstd => Zstd.compress Deflate.Default data

  fun mapCompressErr (Deflate.CompressError {code, message, ...}) =
        if code = "OUTPUT-LIMIT" orelse code = "ZSTD-WINDOW-LIMIT" orelse code = "BROTLI-WINDOW-LIMIT" then
          HttpError.fail (HttpError.LimitExceeded, "HTTP-DECOMPRESS-LIMIT", message)
        else
          HttpError.fail (HttpError.DecompressionError, "HTTP-DECOMPRESS-" ^ code, message)
    | mapCompressErr ex = raise ex

  fun decompressBytes {encoding, maxBytes} data =
    (case encoding of
       Identity =>
         if Word8Vector.length data > maxBytes then
           HttpError.fail (HttpError.LimitExceeded, "HTTP-BODY-LIMIT", "identity body exceeds maxBytes")
         else data
     | Gzip => Gzip.decompressWithLimit (SOME maxBytes) data
     | Deflate =>
         (Zlib.decompressWithLimit (SOME maxBytes) data
          handle Deflate.CompressError {code, ...} =>
            if code = "OUTPUT-LIMIT" then
              HttpError.fail (HttpError.LimitExceeded, "HTTP-DECOMPRESS-LIMIT", "deflate output exceeds maxBytes")
            else
              (* Fallback to raw RFC 1951 DEFLATE for servers sending raw deflate *)
              Deflate.decompressWithLimit (SOME maxBytes) data)
     | Br =>
         Brotli.decompressWith {
           maxOutput = SOME (IntInf.fromInt maxBytes),
           maxWindowBytes = SOME (Int.min (Brotli.defaultMaxWindowBytes, Int.max (65536, maxBytes * 2)))
         } data
     | Zstd =>
         Zstd.decompressWith {
           maxOutput = SOME (IntInf.fromInt maxBytes),
           maxWindowBytes = SOME (IntInf.fromInt (Int.max (65536, maxBytes * 2))),
           multiFrame = true
         } data)
    handle ex => mapCompressErr ex

  fun decodeBodyStream {encoding, maxBytes} body =
    case encoding of
      Identity => body
    | _ =>
        (case body of
           HttpTypes.Empty => HttpTypes.Empty
         | HttpTypes.Bytes v => HttpTypes.Bytes (decompressBytes {encoding = encoding, maxBytes = maxBytes} v)
         | HttpTypes.Stream {read, close, ...} =>
             let
               val capInf = SOME (IntInf.fromInt maxBytes)
               val emptyVec = Word8Vector.fromList []
               val outCur = ref emptyVec
               val outPos = ref 0
               val outTail = ref ([] : Word8Vector.vector list)
               fun pushOut v =
                 if Word8Vector.length v = 0 then ()
                 else if !outPos >= Word8Vector.length (!outCur) then (outCur := v; outPos := 0)
                 else outTail := !outTail @ [v]
               val finished = ref false
               datatype dec_state =
                   DGzip of Gzip.inflater
                 | DZlib of Zlib.inflater
                 | DBr of Brotli.inflater
                 | DZstd of Zstd.inflater
               val st =
                 case encoding of
                   Gzip => DGzip (Gzip.newInflater {maxOutput = capInf})
                 | Deflate => DZlib (Zlib.newInflater {maxOutput = capInf})
                 | Br => DBr (Brotli.newInflater {
                     maxOutput = capInf,
                     maxWindowBytes = SOME (Int.min (Brotli.defaultMaxWindowBytes, Int.max (65536, maxBytes * 2)))
                   })
                 | _ => DZstd (Zstd.newInflater {
                     maxOutput = capInf,
                     maxWindowBytes = SOME (IntInf.fromInt (Int.max (65536, maxBytes * 2))),
                     multiFrame = true
                   })
               fun pullMore () =
                 if !finished then ()
                 else
                   let val raw = read 8192
                   in
                     if Word8Vector.length raw = 0 then
                       (finished := true;
                        (case st of
                           DGzip g => Gzip.finishInflate g
                         | DZlib z => Zlib.finishInflate z
                         | DBr b => pushOut (Brotli.finishInflate b)
                         | DZstd zs => Zstd.finishInflate zs)
                        handle ex => mapCompressErr ex)
                     else
                       let
                         val sl = Word8VectorSlice.full raw
                         val out =
                           (case st of
                              DGzip g => #out (Gzip.inflateChunk (g, sl))
                            | DZlib z => #out (Zlib.inflateChunk (z, sl))
                            | DBr b => #out (Brotli.inflateChunk (b, sl))
                            | DZstd zs => #out (Zstd.inflateChunk (zs, sl)))
                           handle ex => mapCompressErr ex
                       in pushOut out end
                   end
               fun advanceQueue () =
                 if !outPos < Word8Vector.length (!outCur) then true
                 else
                   case !outTail of
                     c :: rest => (outCur := c; outPos := 0; outTail := rest; true)
                   | [] => false
               fun readDecoded n =
                 if n <= 0 then emptyVec
                 else
                   let
                     fun ensure () =
                       if advanceQueue () orelse !finished then ()
                       else (pullMore (); ensure ())
                     val () = ensure ()
                   in
                     if not (advanceQueue ()) then emptyVec
                     else
                       let
                         val cur = !outCur
                         val p = !outPos
                         val avail = Word8Vector.length cur - p
                         val take = Int.min (n, avail)
                         val chunk = Word8VectorSlice.vector (Word8VectorSlice.slice (cur, p, SOME take))
                         val np = p + take
                         val () =
                           if np >= Word8Vector.length cur then (outCur := emptyVec; outPos := 0; ignore (advanceQueue ()))
                           else outPos := np
                       in chunk end
                   end
             in HttpTypes.Stream {length = NONE, read = readDecoded, close = close} end)

  (* ---- URL Query / Form ---- *)

  fun hexVal c =
    if c >= #"0" andalso c <= #"9" then SOME (Char.ord c - Char.ord #"0")
    else if c >= #"a" andalso c <= #"f" then SOME (10 + Char.ord c - Char.ord #"a")
    else if c >= #"A" andalso c <= #"F" then SOME (10 + Char.ord c - Char.ord #"A")
    else NONE

  fun pctDecodeForm (s : string) : string =
    let
      val n = String.size s
      val buf = ByteBuf.new n
      fun lp i =
        if i >= n then Byte.bytesToString (ByteBuf.toVector buf)
        else
          let val c = String.sub (s, i)
          in
            if c = #"+" then (ByteBuf.pushByte (buf, 0wx20); lp (i + 1))
            else if c = #"%" andalso i + 2 < n then
              (case (hexVal (String.sub (s, i + 1)), hexVal (String.sub (s, i + 2))) of
                 (SOME h1, SOME h2) => (ByteBuf.pushByte (buf, Word8.fromInt (h1 * 16 + h2)); lp (i + 3))
               | _ => (ByteBuf.pushByte (buf, Word8.fromInt (Char.ord c)); lp (i + 1)))
            else (ByteBuf.pushByte (buf, Word8.fromInt (Char.ord c)); lp (i + 1))
          end
    in lp 0 end

  fun isUnreserved c =
    Char.isAlphaNum c orelse c = #"-" orelse c = #"." orelse c = #"_" orelse c = #"~"

  val hexChars = "0123456789ABCDEF"
  fun pctEncode (s : string) : string =
    let
      val n = String.size s
      val buf = ByteBuf.new (n * 2)
      fun lp i =
        if i >= n then Byte.bytesToString (ByteBuf.toVector buf)
        else
          let val c = String.sub (s, i)
          in
            if isUnreserved c then ByteBuf.pushByte (buf, Word8.fromInt (Char.ord c))
            else
              let val o0 = Char.ord c
              in
                ByteBuf.pushByte (buf, 0wx25);
                ByteBuf.pushByte (buf, Word8.fromInt (Char.ord (String.sub (hexChars, o0 div 16))));
                ByteBuf.pushByte (buf, Word8.fromInt (Char.ord (String.sub (hexChars, o0 mod 16))))
              end;
            lp (i + 1)
          end
    in lp 0 end

  fun parseQuery (s : string) : (string * string) list =
    if s = "" then []
    else
      List.mapPartial (fn part =>
        if part = "" then NONE
        else
          let
            val n = String.size part
            fun findEq i = if i >= n then NONE else if String.sub (part, i) = #"=" then SOME i else findEq (i + 1)
          in
            case findEq 0 of
              NONE => SOME (pctDecodeForm part, "")
            | SOME p => SOME (pctDecodeForm (String.substring (part, 0, p)),
                              pctDecodeForm (String.extract (part, p + 1, NONE)))
          end) (String.fields (fn c => c = #"&") s)

  fun encodeQuery pairs =
    String.concatWith "&" (List.map (fn (k, v) => pctEncode k ^ "=" ^ pctEncode v) pairs)

  (* ---- Multipart/form-data (RFC 7578) ---- *)

  fun extractBoundary (ct : string) : string option =
    case MediaType.parse ct of
      SOME mt =>
        (case MediaType.param (mt, "boundary") of
           SOME b => if b = "" then NONE else SOME b
         | NONE => NONE)
    | NONE => NONE

  fun encodeMultipart {boundary, parts} : Word8Vector.vector =
    let
      val buf = ByteBuf.new 512
      val () = List.app (fn p : multipart_part =>
        (ByteBuf.pushString (buf, "--" ^ boundary ^ "\r\n");
         let
           val fnAttr = case #filename p of SOME f => "; filename=\"" ^ f ^ "\"" | NONE => ""
           val cd = "form-data; name=\"" ^ #name p ^ "\"" ^ fnAttr
         in
           ByteBuf.pushString (buf, "Content-Disposition: " ^ cd ^ "\r\n");
           (case #contentType p of
              SOME ct => ByteBuf.pushString (buf, "Content-Type: " ^ ct ^ "\r\n")
            | NONE => ());
           List.app (fn (k, v) =>
             let val lk = toLower k
             in
               if lk = "content-disposition" orelse lk = "content-type" then ()
               else ByteBuf.pushString (buf, k ^ ": " ^ v ^ "\r\n")
             end) (HttpTypes.headersToList (#headers p));
           ByteBuf.pushString (buf, "\r\n");
           ByteBuf.pushBytes (buf, #data p);
           ByteBuf.pushString (buf, "\r\n")
         end)) parts
      val () = ByteBuf.pushString (buf, "--" ^ boundary ^ "--\r\n")
    in ByteBuf.toVector buf end

  fun findBytes (hay : Word8Vector.vector, needle : Word8Vector.vector, start : int) : int option =
    let
      val hLen = Word8Vector.length hay
      val nLen = Word8Vector.length needle
      fun eqAt (i, j) =
        if j = nLen then true
        else if Word8Vector.sub (hay, i + j) = Word8Vector.sub (needle, j) then eqAt (i, j + 1)
        else false
      fun scan i =
        if i + nLen > hLen then NONE
        else if eqAt (i, 0) then SOME i
        else scan (i + 1)
    in if nLen = 0 then SOME start else scan start end

  fun parseContentDisposition (cd : string) : string * string option =
    let
      val name = ref ""
      val fname = ref (NONE : string option)
      val () = List.app (fn part =>
        let val tp = trim part
        in
          if String.isPrefix "name=" (toLower tp) then
            let val v = trim (String.extract (tp, 5, NONE))
            in name := (if String.size v >= 2 andalso String.sub (v, 0) = #"\"" then String.substring (v, 1, String.size v - 2) else v) end
          else if String.isPrefix "filename=" (toLower tp) then
            let val v = trim (String.extract (tp, 9, NONE))
            in fname := SOME (if String.size v >= 2 andalso String.sub (v, 0) = #"\"" then String.substring (v, 1, String.size v - 2) else v) end
          else ()
        end) (String.fields (fn c => c = #";") cd)
    in (!name, !fname) end

  fun parseMultipart {boundary, body, maxParts} : multipart_part list =
    let
      val delim = Byte.stringToBytes ("--" ^ boundary)
      val crlf2 = Byte.stringToBytes "\r\n\r\n"
      val dLen = Word8Vector.length delim
      val bLen = Word8Vector.length body
      fun sliceStr (a, b) = Byte.bytesToString (Word8VectorSlice.vector (Word8VectorSlice.slice (body, a, SOME (b - a))))
      fun parseHeadersBlock s =
        let
          val lines = String.fields (fn c => c = #"\n") s
          val hdrs = ref HttpTypes.emptyHeaders
          val () = List.app (fn lRaw =>
            let
              val l = if String.size lRaw > 0 andalso String.sub (lRaw, String.size lRaw - 1) = #"\r"
                      then String.substring (lRaw, 0, String.size lRaw - 1) else lRaw
              val ln = String.size l
              fun findColon i = if i >= ln then NONE else if String.sub (l, i) = #":" then SOME i else findColon (i + 1)
            in
              if l = "" then ()
              else
                case findColon 0 of
                  NONE => HttpError.fail (HttpError.InvalidFraming, "HTTP-MP-HDR", "malformed multipart header")
                | SOME cp =>
                    hdrs := HttpTypes.addHeader (!hdrs, String.substring (l, 0, cp), trim (String.extract (l, cp + 1, NONE)))
            end) lines
        in !hdrs end

      fun loop (pos, count, acc) =
        case findBytes (body, delim, pos) of
          NONE => HttpError.fail (HttpError.InvalidFraming, "HTTP-MP-EOF", "missing closing multipart boundary")
        | SOME idx =>
            let val after = idx + dLen
            in
              if after + 2 <= bLen andalso Word8Vector.sub (body, after) = 0wx2D andalso Word8Vector.sub (body, after + 1) = 0wx2D then
                List.rev acc
              else if after + 2 > bLen orelse Word8Vector.sub (body, after) <> 0wx0D orelse Word8Vector.sub (body, after + 1) <> 0wx0A then
                HttpError.fail (HttpError.InvalidFraming, "HTTP-MP-CRLF", "expected CRLF after multipart boundary")
              else if count >= maxParts then
                HttpError.fail (HttpError.LimitExceeded, "HTTP-MP-LIMIT", "multipart part count exceeds maxParts")
              else
                let val hdrStart = after + 2
                in
                  case findBytes (body, crlf2, hdrStart) of
                    NONE => HttpError.fail (HttpError.InvalidFraming, "HTTP-MP-HDREND", "missing CRLFCRLF in multipart part")
                  | SOME hdrEnd =>
                      let
                        val hdrs = parseHeadersBlock (sliceStr (hdrStart, hdrEnd))
                        val dataStart = hdrEnd + 4
                      in
                        case findBytes (body, delim, dataStart) of
                          NONE => HttpError.fail (HttpError.InvalidFraming, "HTTP-MP-NEXT", "unterminated multipart part")
                        | SOME nextDelim =>
                            let
                              val dataEnd =
                                if nextDelim >= dataStart + 2
                                   andalso Word8Vector.sub (body, nextDelim - 2) = 0wx0D
                                   andalso Word8Vector.sub (body, nextDelim - 1) = 0wx0A then nextDelim - 2
                                else nextDelim
                              val payload = Word8VectorSlice.vector (Word8VectorSlice.slice (body, dataStart, SOME (dataEnd - dataStart)))
                              val (nm, fnOpt) =
                                case HttpTypes.getHeader (hdrs, "content-disposition") of
                                  SOME cd => parseContentDisposition cd
                                | NONE => ("", NONE)
                              val ct = HttpTypes.getHeader (hdrs, "content-type")
                              val part : multipart_part = {
                                name = nm, filename = fnOpt, contentType = ct,
                                headers = hdrs, data = payload
                              }
                            in loop (nextDelim, count + 1, part :: acc) end
                      end
                end
            end
    in loop (0, 0, []) end

  (* ---- Server-Sent Events (text/event-stream) ---- *)

  fun formatSseEvent ({eventType, data, id, retryMs} : sse_event) : string =
    let
      val parts = ref ([] : string list)
      val () = case eventType of SOME e => parts := ("event: " ^ e ^ "\n") :: !parts | NONE => ()
      val () = case id of SOME i => parts := ("id: " ^ i ^ "\n") :: !parts | NONE => ()
      val () = case retryMs of SOME r => parts := ("retry: " ^ Int.toString r ^ "\n") :: !parts | NONE => ()
      val () = List.app (fn line => parts := ("data: " ^ line ^ "\n") :: !parts) (String.fields (fn c => c = #"\n") data)
      val () = parts := "\n" :: !parts
    in String.concat (List.rev (!parts)) end

  fun newSseReader () : sse_reader = {
    lineBuf = ref "",
    curEvent = ref NONE,
    curData = ref [],
    curId = ref NONE,
    curRetry = ref NONE
  }

  val maxSseLineBytes = 1048576

  fun feedSse (r : sse_reader, chunk : string) : sse_event list =
    let
      val () =
        if String.size (!(#lineBuf r)) + String.size chunk > maxSseLineBytes then
          HttpError.fail (HttpError.LimitExceeded, "HTTP-SSE-LIMIT", "SSE line buffer exceeded maxSseLineBytes")
        else ()
      val s = !(#lineBuf r) ^ chunk
      val n = String.size s
      val evsRev = ref ([] : sse_event list)
      fun curDataLen () = List.foldl (fn (d, a) => a + String.size d + 1) 0 (!(#curData r))
      fun processLine (line : string) =
        if line = "" then
          if null (!(#curData r)) then
            (#curEvent r := NONE; #curRetry r := NONE)
          else
            let
              val ev : sse_event = {
                eventType = !(#curEvent r),
                data = String.concatWith "\n" (List.rev (!(#curData r))),
                id = !(#curId r),
                retryMs = !(#curRetry r)
              }
            in
              evsRev := ev :: !evsRev;
              #curEvent r := NONE;
              #curData r := [];
              #curRetry r := NONE
            end
        else if String.sub (line, 0) = #":" then () (* comment *)
        else
          let
            val ln = String.size line
            fun findC i = if i >= ln then NONE else if String.sub (line, i) = #":" then SOME i else findC (i + 1)
            val (field, value) =
              case findC 0 of
                NONE => (line, "")
              | SOME cp =>
                  let
                    val v0 = String.extract (line, cp + 1, NONE)
                    val v1 = if String.size v0 > 0 andalso String.sub (v0, 0) = #" " then String.extract (v0, 1, NONE) else v0
                  in (String.substring (line, 0, cp), v1) end
          in
            if field = "data" then
              (if curDataLen () + String.size value > maxSseLineBytes then
                 HttpError.fail (HttpError.LimitExceeded, "HTTP-SSE-LIMIT", "SSE event data exceeded limit")
               else #curData r := value :: !(#curData r))
            else if field = "event" then #curEvent r := SOME value
            else if field = "id" then #curId r := SOME value
            else if field = "retry" then
              (case Int.fromString value of SOME ms => if ms >= 0 then #curRetry r := SOME ms else () | NONE => ())
            else ()
          end

      fun scan (start, i) =
        if i >= n then #lineBuf r := String.extract (s, start, NONE)
        else
          let val c = String.sub (s, i)
          in
            if c = #"\n" then
              (processLine (String.substring (s, start, i - start)); scan (i + 1, i + 1))
            else if c = #"\r" then
              if i + 1 < n andalso String.sub (s, i + 1) = #"\n" then
                (processLine (String.substring (s, start, i - start)); scan (i + 2, i + 2))
              else if i + 1 = n then
                (* Wait for possible trailing \n on next chunk *)
                #lineBuf r := String.extract (s, start, NONE)
              else
                (processLine (String.substring (s, start, i - start)); scan (i + 1, i + 1))
            else scan (start, i + 1)
          end
      val () = scan (0, 0)
    in List.rev (!evsRev) end

  (* ---- Auth Helpers ---- *)

  fun basicAuthHeader {user, password} =
    "Basic " ^ Base64.encode (Byte.stringToBytes (user ^ ":" ^ password))

  fun parseBasicAuth hdr =
    let val t = trim hdr
    in
      if not (String.isPrefix "basic " (toLower t)) then NONE
      else
        case Base64.decode (trim (String.extract (t, 6, NONE))) of
          NONE => NONE
        | SOME raw =>
            let
              val s = Byte.bytesToString raw
              val n = String.size s
              fun findC i = if i >= n then NONE else if String.sub (s, i) = #":" then SOME i else findC (i + 1)
            in
              case findC 0 of
                NONE => NONE
              | SOME cp => SOME {user = String.substring (s, 0, cp), password = String.extract (s, cp + 1, NONE)}
            end
    end

  fun bearerAuthHeader tok = "Bearer " ^ tok

  fun parseBearerAuth hdr =
    let val t = trim hdr
    in
      if String.isPrefix "bearer " (toLower t) then
        let val tok = trim (String.extract (t, 7, NONE))
        in if tok = "" then NONE else SOME tok end
      else NONE
    end

  (* ---- RFC 9110 Preconditions & Byte-Range Slicing ---- *)

  fun etagListMatches {strong, listHdr, etag} =
    let val t = trim listHdr
    in
      if t = "*" then isSome etag
      else
        case etag of
          NONE => false
        | SOME cur =>
            List.exists (fn item => HttpTypes.etagMatches {strong = strong, a = item, b = cur})
              (String.fields (fn c => c = #",") t)
    end

  fun checkPreconditions {method, headers, etag, lastModified} : precondition_result =
    let
      val isGetHead = (method = HttpTypes.Get orelse method = HttpTypes.Head)
      (* Step 1: If-Match *)
      val step1Fail =
        case HttpTypes.getHeader (headers, "if-match") of
          NONE => false
        | SOME im => not (etagListMatches {strong = true, listHdr = im, etag = etag})
      (* Step 2: If-Unmodified-Since (only if If-Match absent) *)
      val step2Fail =
        if isSome (HttpTypes.getHeader (headers, "if-match")) then false
        else
          case (HttpTypes.getHeader (headers, "if-unmodified-since"), lastModified) of
            (SOME ius, SOME lm) =>
              (case CalendarFormat.fromHttpDate ius of
                 SOME t => DateTime.compareInstant (lm, t) = GREATER
               | NONE => false)
          | _ => false
      (* Step 3: If-None-Match *)
      val step3Match =
        case HttpTypes.getHeader (headers, "if-none-match") of
          NONE => false
        | SOME inm => etagListMatches {strong = false, listHdr = inm, etag = etag}
      (* Step 4: If-Modified-Since (only on GET/HEAD when If-None-Match absent) *)
      val step4NotMod =
        if not isGetHead orelse isSome (HttpTypes.getHeader (headers, "if-none-match")) then false
        else
          case (HttpTypes.getHeader (headers, "if-modified-since"), lastModified) of
            (SOME ims, SOME lm) =>
              (case CalendarFormat.fromHttpDate ims of
                 SOME t =>
                   (* Truncate sub-second precision to whole seconds *)
                   let
                     val (lmSec, _) = DateTime.instantToEpochSeconds lm
                     val (tSec, _) = DateTime.instantToEpochSeconds t
                   in IntInf.<= (lmSec, tSec) end
               | NONE => false)
          | _ => false
    in
      if step1Fail orelse step2Fail then PreconditionFailed412
      else if step3Match then (if isGetHead then NotModified304 else PreconditionFailed412)
      else if step4NotMod then NotModified304
      else Proceed
    end

  fun applyByteRange {rangeHeader, totalLength} =
    if IntInf.<= (totalLength, IntInf.fromInt 0) then NONE
    else
      case HttpTypes.parseByteRange rangeHeader of
        SOME (r :: _) =>
          let
            val i0 = IntInf.fromInt 0
            val lastByte = IntInf.- (totalLength, IntInf.fromInt 1)
          in
            case r of
              HttpTypes.RangeSpan (lo, hi) =>
                if IntInf.> (lo, lastByte) then NONE
                else SOME (lo, IntInf.min (hi, lastByte))
            | HttpTypes.RangeFrom lo =>
                if IntInf.> (lo, lastByte) then NONE
                else SOME (lo, lastByte)
            | HttpTypes.RangeSuffix suf =>
                let val lo = IntInf.max (i0, IntInf.- (totalLength, suf))
                in SOME (lo, lastByte) end
          end
      | _ => NONE
end
