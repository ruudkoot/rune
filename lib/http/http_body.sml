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
    curDataBytes : int ref,
    curId : string option ref,
    curRetry : int option ref
  }

  datatype precondition_result =
      Proceed
    | NotModified304
    | PreconditionFailed412

  val toLower = Ascii.toLower
  fun isOws (c : char) : bool = c = #" " orelse c = #"\t"
  val trim = Ascii.trimWith isOws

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
    | mapCompressErr (ex as HttpError.Error _) = raise ex
    | mapCompressErr ex = raise ex

  fun safeWindowBytes (maxBytes : int, capMax : int) : int =
    let
      val doubled = IntInf.* (IntInf.fromInt maxBytes, IntInf.fromInt 2)
      val lo = IntInf.fromInt 65536
      val hi = IntInf.fromInt capMax
    in IntInf.toInt (IntInf.min (hi, IntInf.max (lo, doubled))) end

  fun decompressBytes {encoding, maxBytes} data =
    if maxBytes < 0 then
      HttpError.fail (HttpError.LimitExceeded, "HTTP-DECOMPRESS-LIMIT", "negative maxBytes")
    else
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
           maxWindowBytes = SOME (safeWindowBytes (maxBytes, Brotli.defaultMaxWindowBytes))
         } data
     | Zstd =>
         Zstd.decompressWith {
           maxOutput = SOME (IntInf.fromInt maxBytes),
           maxWindowBytes = SOME (IntInf.fromInt (safeWindowBytes (maxBytes, 8388608))),
           multiFrame = true
         } data)
    handle ex => mapCompressErr ex

  fun looksLikeZlibHeader (v : Word8Vector.vector) : bool =
    if Word8Vector.length v < 2 then false
    else
      let
        val cmf = Word8.toInt (Word8Vector.sub (v, 0))
        val flg = Word8.toInt (Word8Vector.sub (v, 1))
      in
        cmf mod 16 = 8
        andalso cmf div 16 <= 7
        andalso (cmf * 256 + flg) mod 31 = 0
      end

  fun decodeBodyStream {encoding, maxBytes} body =
    if maxBytes < 0 then
      (HttpTypes.closeBody body; HttpError.fail (HttpError.LimitExceeded, "HTTP-DECOMPRESS-LIMIT", "negative maxBytes"))
    else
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
               val outTail = ref (Queue.empty : Word8Vector.vector Queue.t)
               fun pushOut v =
                 if Word8Vector.length v = 0 then ()
                 else if !outPos >= Word8Vector.length (!outCur) then (outCur := v; outPos := 0)
                 else outTail := Queue.enqueue (!outTail, v)
               val finished = ref false
               datatype dec_state =
                   DGzip of Gzip.inflater
                 | DDeflatePending of Word8Vector.vector
                 | DZlib of Zlib.inflater
                 | DRawDeflate of DeflateStream.inflater
                 | DBr of Brotli.inflater
                 | DZstd of Zstd.inflater
               val stRef = ref (
                 case encoding of
                   Gzip => DGzip (Gzip.newInflater {maxOutput = capInf})
                 | Deflate => DDeflatePending emptyVec
                 | Br => DBr (Brotli.newInflater {
                     maxOutput = capInf,
                     maxWindowBytes = SOME (safeWindowBytes (maxBytes, Brotli.defaultMaxWindowBytes))
                   })
                 | _ => DZstd (Zstd.newInflater {
                     maxOutput = capInf,
                     maxWindowBytes = SOME (IntInf.fromInt (safeWindowBytes (maxBytes, 8388608))),
                     multiFrame = true
                   }))
               fun feedSlice (sl : Word8VectorSlice.slice) =
                 let
                   val out =
                     (case !stRef of
                        DGzip g => #out (Gzip.inflateChunk (g, sl))
                      | DZlib z => #out (Zlib.inflateChunk (z, sl))
                      | DRawDeflate d => #out (DeflateStream.inflateChunk (d, sl))
                      | DBr b => #out (Brotli.inflateChunk (b, sl))
                      | DZstd zs => #out (Zstd.inflateChunk (zs, sl))
                      | DDeflatePending prev =>
                          let val comb = Word8Vector.concat [prev, Word8VectorSlice.vector sl]
                          in
                            if Word8Vector.length comb < 2 then (stRef := DDeflatePending comb; emptyVec)
                            else if looksLikeZlibHeader comb then
                              let val z = Zlib.newInflater {maxOutput = capInf}
                              in stRef := DZlib z; #out (Zlib.inflateChunk (z, Word8VectorSlice.full comb)) end
                            else
                              let val d = DeflateStream.newInflater {maxOutput = capInf, deflate64 = false}
                              in stRef := DRawDeflate d; #out (DeflateStream.inflateChunk (d, Word8VectorSlice.full comb)) end
                          end)
                     handle ex => mapCompressErr ex
                 in pushOut out end
               fun pullMore () =
                 if !finished then ()
                 else
                   let val raw = read 8192
                   in
                     if Word8Vector.length raw = 0 then
                       (finished := true;
                        (case !stRef of
                           DGzip g => Gzip.finishInflate g
                         | DZlib z => Zlib.finishInflate z
                         | DRawDeflate d => DeflateStream.finishInflate d
                         | DDeflatePending prev =>
                             if Word8Vector.length prev = 0 then ()
                             else
                               let
                                 val d = DeflateStream.newInflater {maxOutput = capInf, deflate64 = false}
                                 val {out, ...} = DeflateStream.inflateChunk (d, Word8VectorSlice.full prev)
                               in pushOut out; DeflateStream.finishInflate d end
                         | DBr b => pushOut (Brotli.finishInflate b)
                         | DZstd zs => Zstd.finishInflate zs)
                        handle ex => mapCompressErr ex)
                     else feedSlice (Word8VectorSlice.full raw)
                   end
               fun advanceQueue () =
                 if !outPos < Word8Vector.length (!outCur) then true
                 else
                   case Queue.dequeue (!outTail) of
                     SOME (c, rest) => (outCur := c; outPos := 0; outTail := rest; true)
                   | NONE => false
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

  fun pctDecodeForm (s : string) : string =
    let
      val mapped = String.translate (fn #"+" => " " | c => String.str c) s
    in
      case Uri.percentDecode mapped of
        SOME d => d
      | NONE =>
          let
            val n = String.size mapped
            val buf = ByteBuf.new n
            fun lp i =
              if i >= n then Byte.bytesToString (ByteBuf.toVector buf)
              else if String.sub (mapped, i) = #"%" andalso i + 2 < n then
                (case Uri.percentDecode (String.substring (mapped, i, 3)) of
                   SOME ch => (ByteBuf.pushString (buf, ch); lp (i + 3))
                 | NONE => (ByteBuf.pushByte (buf, 0wx25); lp (i + 1)))
              else (ByteBuf.pushByte (buf, Word8.fromInt (Char.ord (String.sub (mapped, i)))); lp (i + 1))
          in lp 0 end
    end

  fun pctEncode (s : string) : string = Uri.percentEncode Uri.isUnreserved s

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

  (* ---- Multipart/form-data (RFC 7578 / RFC 2046) ---- *)

  fun isBcharNoSpace (c : char) : bool =
    Ascii.isAlphaNum c
    orelse c = #"'" orelse c = #"(" orelse c = #")" orelse c = #"+" orelse c = #"_"
    orelse c = #"," orelse c = #"-" orelse c = #"." orelse c = #"/" orelse c = #":"
    orelse c = #"=" orelse c = #"?"

  fun isValidBoundary (b : string) : bool =
    let val n = String.size b
    in
      n >= 1 andalso n <= 70
      andalso String.sub (b, n - 1) <> #" "
      andalso CharVector.all (fn c => isBcharNoSpace c orelse c = #" ") b
    end

  fun isValidDispositionToken (s : string) : bool =
    not (CharVector.exists (fn c =>
      let val o0 = Char.ord c
      in o0 < 32 orelse o0 = 127 orelse c = #"\"" orelse c = #"\\" end) s)

  fun extractBoundary (ct : string) : string option =
    case MediaType.parse ct of
      SOME mt =>
        if #type_ mt <> "multipart" then NONE
        else
          (case MediaType.param (mt, "boundary") of
             SOME b => if isValidBoundary b then SOME b else NONE
           | NONE => NONE)
    | NONE => NONE

  fun encodeMultipart {boundary, parts} : Word8Vector.vector =
    let
      val () =
        if not (isValidBoundary boundary) then
          HttpError.fail (HttpError.InvalidHeader, "HTTP-MP-BOUNDARY", "invalid multipart boundary")
        else ()
      val buf = ByteBuf.new 512
      val () = List.app (fn p : multipart_part =>
        let
          val () =
            if not (isValidDispositionToken (#name p)) then
              HttpError.fail (HttpError.InvalidHeader, "HTTP-MP-NAME", "invalid multipart part name")
            else ()
          val () =
            case #filename p of
              SOME f =>
                if not (isValidDispositionToken f) then
                  HttpError.fail (HttpError.InvalidHeader, "HTTP-MP-FILENAME", "invalid multipart filename")
                else ()
            | NONE => ()
          val () =
            case #contentType p of
              SOME ct =>
                if not (HttpTypes.isValidFieldValue ct) then
                  HttpError.fail (HttpError.InvalidHeader, "HTTP-MP-CT", "invalid multipart Content-Type")
                else ()
            | NONE => ()
          val fnAttr = case #filename p of SOME f => "; filename=\"" ^ f ^ "\"" | NONE => ""
          val cd = "form-data; name=\"" ^ #name p ^ "\"" ^ fnAttr
        in
          ByteBuf.pushString (buf, "--" ^ boundary ^ "\r\n");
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
        end) parts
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

  fun unquoteParam (v : string) : string =
    let val n = String.size v
    in
      if n >= 2 andalso String.sub (v, 0) = #"\"" andalso String.sub (v, n - 1) = #"\"" then
        String.substring (v, 1, n - 2)
      else v
    end

  fun parseContentDisposition (cd : string) : string * string option =
    let
      val name = ref ""
      val fname = ref (NONE : string option)
      val () = List.app (fn part =>
        let val tp = trim part
        in
          if String.isPrefix "name=" (toLower tp) then
            name := unquoteParam (trim (String.extract (tp, 5, NONE)))
          else if String.isPrefix "filename=" (toLower tp) then
            fname := SOME (unquoteParam (trim (String.extract (tp, 9, NONE))))
          else ()
        end) (String.fields (fn c => c = #";") cd)
    in (!name, !fname) end

  val maxMultipartPartHeaders = 64
  val maxMultipartPartHeaderBytes = 16384
  val maxMultipartTotalHeaderBytes = 65536

  fun parseMultipart {boundary, body, maxParts} : multipart_part list =
    let
      val () =
        if not (isValidBoundary boundary) then
          HttpError.fail (HttpError.InvalidFraming, "HTTP-MP-BOUNDARY", "invalid multipart boundary")
        else ()
      val delim = Byte.stringToBytes ("--" ^ boundary)
      val crlfDelim = Byte.stringToBytes ("\r\n--" ^ boundary)
      val crlf2 = Byte.stringToBytes "\r\n\r\n"
      val dLen = Word8Vector.length delim
      val bLen = Word8Vector.length body
      val totalHdrBytes = ref 0

      fun sliceStr (a, b) = Byte.bytesToString (Word8VectorSlice.vector (Word8VectorSlice.slice (body, a, SOME (b - a))))

      (* Verify delimiter at idx is followed by "--" (returns SOME (~1)) or OWS + CRLF (returns SOME nextPos) *)
      fun boundarySuffix (idx : int) : int option =
        let val after = idx + dLen
        in
          if after + 2 <= bLen andalso Word8Vector.sub (body, after) = 0wx2D andalso Word8Vector.sub (body, after + 1) = 0wx2D then
            SOME (~1)
          else
            let
              fun skipOws j =
                if j < bLen andalso (Word8Vector.sub (body, j) = 0wx20 orelse Word8Vector.sub (body, j) = 0wx09) then
                  skipOws (j + 1)
                else j
              val j = skipOws after
            in
              if j + 2 <= bLen andalso Word8Vector.sub (body, j) = 0wx0D andalso Word8Vector.sub (body, j + 1) = 0wx0A then
                SOME (j + 2)
              else NONE
            end
        end

      fun eqAt0 () =
        if dLen > bLen then false
        else
          let fun chk i = if i = dLen then true else Word8Vector.sub (body, i) = Word8Vector.sub (delim, i) andalso chk (i + 1)
          in chk 0 end

      fun findNextBoundary (startPos : int) : (int * int) option =
        case findBytes (body, crlfDelim, startPos) of
          NONE => NONE
        | SOME h =>
            case boundarySuffix (h + 2) of
              SOME suf => SOME (h, suf)
            | NONE => findNextBoundary (h + 1)

      fun parseHeadersBlock (a : int, b : int) : HttpTypes.headers =
        let
          val blockLen = b - a
          val () = totalHdrBytes := !totalHdrBytes + blockLen
          val () =
            if blockLen > maxMultipartPartHeaderBytes orelse !totalHdrBytes > maxMultipartTotalHeaderBytes then
              HttpError.fail (HttpError.LimitExceeded, "HTTP-MP-HDR-LIMIT", "multipart headers exceed limit")
            else ()
          fun parseLines (pos, cnt, acc) =
            if pos >= b then HttpTypes.headersFromList (List.rev acc)
            else
              let
                fun scanCr i =
                  if i >= b then b
                  else
                    let val w = Word8Vector.sub (body, i)
                    in
                      if w = 0wx0A then
                        HttpError.fail (HttpError.InvalidFraming, "HTTP-MP-BARELF", "bare LF in multipart header")
                      else if w = 0wx0D then
                        if i + 1 < b andalso Word8Vector.sub (body, i + 1) = 0wx0A then i
                        else HttpError.fail (HttpError.InvalidFraming, "HTTP-MP-BARECR", "bare CR in multipart header")
                      else scanCr (i + 1)
                    end
                val lineEnd = scanCr pos
                val line = sliceStr (pos, lineEnd)
                val nextPos = if lineEnd < b then lineEnd + 2 else b
                val ln = String.size line
                val () =
                  if ln > 0 andalso (String.sub (line, 0) = #" " orelse String.sub (line, 0) = #"\t") then
                    HttpError.fail (HttpError.InvalidFraming, "HTTP-MP-OBSFOLD", "obs-fold in multipart header")
                  else ()
                fun findColon i =
                  if i >= ln then HttpError.fail (HttpError.InvalidFraming, "HTTP-MP-HDR", "malformed multipart header")
                  else if String.sub (line, i) = #":" then i
                  else findColon (i + 1)
              in
                if ln = 0 then parseLines (nextPos, cnt, acc)
                else if cnt >= maxMultipartPartHeaders then
                  HttpError.fail (HttpError.LimitExceeded, "HTTP-MP-HDR-LIMIT", "multipart part header count exceeded")
                else
                  let
                    val cp = findColon 0
                    val k = String.substring (line, 0, cp)
                    val v = trim (String.extract (line, cp + 1, NONE))
                  in parseLines (nextPos, cnt + 1, (k, v) :: acc) end
              end
        in parseLines (a, 0, []) end

      val initSuf =
        if eqAt0 () then
          case boundarySuffix 0 of
            SOME s => s
          | NONE => HttpError.fail (HttpError.InvalidFraming, "HTTP-MP-CRLF", "expected CRLF after initial multipart boundary")
        else
          case findNextBoundary 0 of
            SOME (_, s) => s
          | NONE => HttpError.fail (HttpError.InvalidFraming, "HTTP-MP-EOF", "missing initial multipart boundary")

      fun loop (hdrStart : int, count : int, acc : multipart_part list) =
        if hdrStart < 0 then List.rev acc
        else if maxParts < 0 orelse count >= maxParts then
          HttpError.fail (HttpError.LimitExceeded, "HTTP-MP-LIMIT", "multipart part count exceeds maxParts")
        else
          let
            val (hdrs, dataStart) =
              if hdrStart + 2 <= bLen andalso Word8Vector.sub (body, hdrStart) = 0wx0D andalso Word8Vector.sub (body, hdrStart + 1) = 0wx0A then
                (HttpTypes.emptyHeaders, hdrStart + 2)
              else
                case findBytes (body, crlf2, hdrStart) of
                  NONE => HttpError.fail (HttpError.InvalidFraming, "HTTP-MP-HDREND", "missing CRLFCRLF in multipart part")
                | SOME hdrEnd => (parseHeadersBlock (hdrStart, hdrEnd), hdrEnd + 4)
          in
            case findNextBoundary dataStart of
              NONE => HttpError.fail (HttpError.InvalidFraming, "HTTP-MP-NEXT", "unterminated multipart part")
            | SOME (dataEnd, nextSuf) =>
                let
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
                in loop (nextSuf, count + 1, part :: acc) end
          end
    in loop (initSuf, 0, []) end

  (* ---- Server-Sent Events (text/event-stream) ---- *)

  fun hasSseLineBreakOrNul (s : string) : bool =
    CharVector.exists (fn c => c = #"\r" orelse c = #"\n" orelse c = #"\000") s

  fun normalizeSseLines (data : string) : string list =
    let
      val n = String.size data
      fun lp (start, i, acc) =
        if i >= n then List.rev (String.extract (data, start, NONE) :: acc)
        else
          let val c = String.sub (data, i)
          in
            if c = #"\r" then
              let val nextI = if i + 1 < n andalso String.sub (data, i + 1) = #"\n" then i + 2 else i + 1
              in lp (nextI, nextI, String.substring (data, start, i - start) :: acc) end
            else if c = #"\n" then
              lp (i + 1, i + 1, String.substring (data, start, i - start) :: acc)
            else lp (start, i + 1, acc)
          end
    in lp (0, 0, []) end

  fun formatSseEvent ({eventType, data, id, retryMs} : sse_event) : string =
    let
      val () =
        case eventType of
          SOME e =>
            if hasSseLineBreakOrNul e then
              HttpError.fail (HttpError.InvalidHeader, "HTTP-SSE-EVENT", "SSE event type contains CR, LF, or NUL")
            else ()
        | NONE => ()
      val () =
        case id of
          SOME i =>
            if hasSseLineBreakOrNul i then
              HttpError.fail (HttpError.InvalidHeader, "HTTP-SSE-ID", "SSE id contains CR, LF, or NUL")
            else ()
        | NONE => ()
      val () =
        case retryMs of
          SOME r =>
            if r < 0 then
              HttpError.fail (HttpError.InvalidHeader, "HTTP-SSE-RETRY", "negative SSE retryMs")
            else ()
        | NONE => ()
      val parts = ref ([] : string list)
      val () = case eventType of SOME e => parts := ("event: " ^ e ^ "\n") :: !parts | NONE => ()
      val () = case id of SOME i => parts := ("id: " ^ i ^ "\n") :: !parts | NONE => ()
      val () = case retryMs of SOME r => parts := ("retry: " ^ Int.toString r ^ "\n") :: !parts | NONE => ()
      val () = List.app (fn line => parts := ("data: " ^ line ^ "\n") :: !parts) (normalizeSseLines data)
      val () = parts := "\n" :: !parts
    in String.concat (List.rev (!parts)) end

  fun newSseReader () : sse_reader = {
    lineBuf = ref "",
    curEvent = ref NONE,
    curData = ref [],
    curDataBytes = ref 0,
    curId = ref NONE,
    curRetry = ref NONE
  }

  val maxSseLineBytes = 1048576

  fun parseStrictNonNegInt (s : string) : int option =
    let val n = String.size s
    in
      if n = 0 orelse n > 10 orelse not (CharVector.all Char.isDigit s) then NONE
      else
        case IntInf.fromString s of
          NONE => NONE
        | SOME v =>
            if IntInf.> (v, IntInf.fromInt 1073741823) then NONE
            else SOME (IntInf.toInt v)
    end

  fun feedSse (r : sse_reader, chunk : string) : sse_event list =
    let
      val () =
        if String.size (!(#lineBuf r)) + String.size chunk > maxSseLineBytes then
          HttpError.fail (HttpError.LimitExceeded, "HTTP-SSE-LIMIT", "SSE line buffer exceeded maxSseLineBytes")
        else ()
      val s = !(#lineBuf r) ^ chunk
      val n = String.size s
      val evsRev = ref ([] : sse_event list)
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
              #curDataBytes r := 0;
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
              let val nextLen = !(#curDataBytes r) + String.size value + 1
              in
                if nextLen > maxSseLineBytes then
                  HttpError.fail (HttpError.LimitExceeded, "HTTP-SSE-LIMIT", "SSE event data exceeded limit")
                else (#curDataBytes r := nextLen; #curData r := value :: !(#curData r))
              end
            else if field = "event" then #curEvent r := SOME value
            else if field = "id" then
              if CharVector.exists (fn c => c = #"\000") value then ()
              else #curId r := SOME value
            else if field = "retry" then
              (case parseStrictNonNegInt value of SOME ms => #curRetry r := SOME ms | NONE => ())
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
    if CharVector.exists (fn c => c = #":" orelse c = #"\r" orelse c = #"\n" orelse c = #"\000") user then
      HttpError.fail (HttpError.InvalidHeader, "HTTP-AUTH-USER", "Basic auth user contains ':' or CR/LF/NUL")
    else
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

  fun isValidBearerToken (tok : string) : bool =
    String.size tok > 0
    andalso CharVector.all (fn c => let val o0 = Char.ord c in o0 > 0x20 andalso o0 < 0x7F end) tok

  fun bearerAuthHeader tok =
    if not (isValidBearerToken tok) then
      HttpError.fail (HttpError.InvalidHeader, "HTTP-AUTH-BEARER", "invalid Bearer token")
    else "Bearer " ^ tok

  fun parseBearerAuth hdr =
    let val t = trim hdr
    in
      if String.isPrefix "bearer " (toLower t) then
        let val tok = trim (String.extract (t, 7, NONE))
        in if isValidBearerToken tok then SOME tok else NONE end
      else NONE
    end

  (* ---- RFC 9110 Preconditions & Byte-Range Slicing ---- *)

  fun splitCommaRespectingQuotes (s : string) : string list =
    let
      val n = String.size s
      fun lp (start, i, inQ, esc, acc) =
        if i >= n then List.rev (String.extract (s, start, NONE) :: acc)
        else
          let val c = String.sub (s, i)
          in
            if esc then lp (start, i + 1, inQ, false, acc)
            else if c = #"\\" andalso inQ then lp (start, i + 1, inQ, true, acc)
            else if c = #"\"" then lp (start, i + 1, not inQ, false, acc)
            else if c = #"," andalso not inQ then
              lp (i + 1, i + 1, false, false, String.substring (s, start, i - start) :: acc)
            else lp (start, i + 1, inQ, false, acc)
          end
    in lp (0, 0, false, false, []) end

  fun etagListMatches {strong, listHdr, etag} =
    let val t = trim listHdr
    in
      if t = "*" then isSome etag
      else
        case etag of
          NONE => false
        | SOME cur =>
            List.exists (fn item => HttpTypes.etagMatches {strong = strong, a = item, b = cur})
              (splitCommaRespectingQuotes t)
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
                 SOME t =>
                   let
                     val (lmSec, _) = DateTime.instantToEpochSeconds lm
                     val (tSec, _) = DateTime.instantToEpochSeconds t
                   in IntInf.> (lmSec, tSec) end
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
