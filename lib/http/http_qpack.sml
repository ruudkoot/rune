(* HttpQpack: Complete RFC 9204 QPACK encoder/decoder with 99-entry Appendix A
   static table, dynamic table, encoder/decoder stream codecs, and Huffman
   coding (docs/plans/lib/http.md, M7).

   Implements: HTTP_QPACK *)
structure HttpQpack :> HTTP_QPACK =
struct
  datatype decode_result =
      Decoded of (string * string) list
    | Blocked of {requiredInsertCount : int}

  (* Complete 99-entry RFC 9204 Appendix A QPACK Static Table (indices 0..98) *)
  val staticTable : (string * string) vector = Vector.fromList [
    (":authority", ""),
    (":path", "/"),
    ("age", "0"),
    ("content-disposition", ""),
    ("content-length", "0"),
    ("cookie", ""),
    ("date", ""),
    ("etag", ""),
    ("if-modified-since", ""),
    ("if-none-match", ""),
    ("last-modified", ""),
    ("link", ""),
    ("location", ""),
    ("referer", ""),
    ("set-cookie", ""),
    (":method", "CONNECT"),
    (":method", "DELETE"),
    (":method", "GET"),
    (":method", "HEAD"),
    (":method", "OPTIONS"),
    (":method", "POST"),
    (":method", "PUT"),
    (":scheme", "http"),
    (":scheme", "https"),
    (":status", "103"),
    (":status", "200"),
    (":status", "304"),
    (":status", "404"),
    (":status", "503"),
    ("accept", "*/*"),
    ("accept", "application/dns-message"),
    ("accept-encoding", "gzip, deflate, br"),
    ("accept-ranges", "bytes"),
    ("access-control-allow-headers", "cache-control"),
    ("access-control-allow-headers", "content-type"),
    ("access-control-allow-origin", "*"),
    ("cache-control", "max-age=0"),
    ("cache-control", "max-age=2592000"),
    ("cache-control", "max-age=604800"),
    ("cache-control", "no-cache"),
    ("cache-control", "no-store"),
    ("cache-control", "public, max-age=31536000"),
    ("content-encoding", "br"),
    ("content-encoding", "gzip"),
    ("content-type", "application/dns-message"),
    ("content-type", "application/javascript"),
    ("content-type", "application/json"),
    ("content-type", "application/x-www-form-urlencoded"),
    ("content-type", "image/gif"),
    ("content-type", "image/jpeg"),
    ("content-type", "image/png"),
    ("content-type", "text/css"),
    ("content-type", "text/html; charset=utf-8"),
    ("content-type", "text/plain"),
    ("content-type", "text/plain;charset=utf-8"),
    ("range", "bytes=0-"),
    ("strict-transport-security", "max-age=31536000"),
    ("strict-transport-security", "max-age=31536000; includesubdomains"),
    ("strict-transport-security", "max-age=31536000; includesubdomains; preload"),
    ("vary", "accept-encoding"),
    ("vary", "origin"),
    ("x-content-type-options", "nosniff"),
    ("x-xss-protection", "1; mode=block"),
    (":status", "100"),
    (":status", "204"),
    (":status", "206"),
    (":status", "302"),
    (":status", "400"),
    (":status", "403"),
    (":status", "421"),
    (":status", "425"),
    (":status", "500"),
    ("accept-language", ""),
    ("access-control-allow-credentials", "FALSE"),
    ("access-control-allow-credentials", "TRUE"),
    ("access-control-allow-headers", "*"),
    ("access-control-allow-methods", "get"),
    ("access-control-allow-methods", "get, post, options"),
    ("access-control-allow-methods", "options"),
    ("access-control-expose-headers", "content-length"),
    ("access-control-request-headers", "content-type"),
    ("access-control-request-method", "get"),
    ("access-control-request-method", "post"),
    ("alt-svc", "clear"),
    ("authorization", ""),
    ("content-security-policy", "script-src 'none'; object-src 'none'; base-uri 'none'"),
    ("early-data", "1"),
    ("expect-ct", ""),
    ("forwarded", ""),
    ("if-range", ""),
    ("origin", ""),
    ("purpose", "prefetch"),
    ("server", ""),
    ("timing-allow-origin", "*"),
    ("upgrade-insecure-requests", "1"),
    ("user-agent", ""),
    ("x-forwarded-for", ""),
    ("x-frame-options", "deny"),
    ("x-frame-options", "sameorigin")
  ]

  type dyn_entry = {absIdx : int, name : string, value : string}

  type qdyn = {
    entries : dyn_entry list ref, (* newest at head! *)
    size : int ref,
    capacity : int ref,
    maxCapacity : int,
    insertCount : int ref,
    droppedCount : int ref
  }

  fun newQdyn maxCap : qdyn = {
    entries = ref [], size = ref 0, capacity = ref 0,
    maxCapacity = maxCap, insertCount = ref 0, droppedCount = ref 0
  }

  fun eSize (k, v) = String.size k + String.size v + 32

  fun evictToFit (dt : qdyn, target : int) =
    let
      fun trimRev ([], sz, dropped, acc) = (acc, sz, dropped)
        | trimRev (e :: rest, sz, dropped, acc) =
            if sz <= target then (List.rev (e :: rest) @ acc, sz, dropped)
            else trimRev (rest, sz - eSize (#name e, #value e), dropped + 1, acc)
    in
      if !(#size dt) <= target then ()
      else
        let val (kept, newSz, drp) = trimRev (List.rev (!(#entries dt)), !(#size dt), 0, [])
        in
          #entries dt := kept;
          #size dt := newSz;
          #droppedCount dt := !(#droppedCount dt) + drp
        end
    end

  fun insertQdyn (dt : qdyn, k : string, v : string) : int =
    let
      val esz = eSize (k, v)
      val cap = !(#capacity dt)
    in
      if esz > cap then
        HttpError.fail (HttpError.QpackError, "QPACK-TABLE-FULL", "QPACK entry exceeds dynamic table capacity")
      else
        let
          val () = evictToFit (dt, cap - esz)
          val idx = !(#insertCount dt)
          val () = #insertCount dt := idx + 1
          val () = #entries dt := {absIdx = idx, name = k, value = v} :: !(#entries dt)
          val () = #size dt := !(#size dt) + esz
        in idx end
    end

  fun lookupAbs (dt : qdyn, absIdx : int) : string * string =
    if absIdx < !(#droppedCount dt) orelse absIdx >= !(#insertCount dt) then
      HttpError.fail (HttpError.QpackError, "QPACK-ABS-OOB", "QPACK dynamic index out of range")
    else
      case List.find (fn e => #absIdx e = absIdx) (!(#entries dt)) of
        SOME e => (#name e, #value e)
      | NONE => HttpError.fail (HttpError.QpackError, "QPACK-ABS-MISS", "evicted QPACK dynamic index")

  fun lookupStatic (idx : int) : string * string =
    if idx < 0 orelse idx >= 99 then
      HttpError.fail (HttpError.QpackError, "QPACK-STATIC-OOB", "QPACK static index out of range")
    else Vector.sub (staticTable, idx)

  fun pushPrefStr (buf : ByteBuf.t, prefixBits : int, huffMask : Word8.word, plainMask : Word8.word, useHuff : bool, s : string) =
    let
      val raw = Byte.stringToBytes s
      val rawLen = Word8Vector.length raw
    in
      if useHuff andalso rawLen > 0 then
        let val enc = HttpHpack.huffmanEncode raw
        in
          if Word8Vector.length enc < rawLen then
            (HttpHpack.pushPrefixInt (buf, prefixBits, huffMask, Word8Vector.length enc); ByteBuf.pushBytes (buf, enc))
          else
            (HttpHpack.pushPrefixInt (buf, prefixBits, plainMask, rawLen); ByteBuf.pushBytes (buf, raw))
        end
      else
        (HttpHpack.pushPrefixInt (buf, prefixBits, plainMask, rawLen); ByteBuf.pushBytes (buf, raw))
    end

  fun decodePrefStr (v : Word8Vector.vector, off : int, prefixBits : int, huffBitMask : int, maxOut : int) : string * int =
    if off >= Word8Vector.length v then HttpError.fail (HttpError.QpackError, "QPACK-STR-EOF", "truncated QPACK string")
    else
      let
        val b = Word8.toInt (Word8Vector.sub (v, off))
        val isHuff = (b div huffBitMask) mod 2 = 1
        val (len, p1) = HttpHpack.decodePrefixInt (v, off, prefixBits)
          handle HttpError.Error {message, ...} => HttpError.fail (HttpError.QpackError, "QPACK-INT", message)
      in
        if p1 + len > Word8Vector.length v then
          HttpError.fail (HttpError.QpackError, "QPACK-STR-EOF", "QPACK string exceeds buffer")
        else if not isHuff andalso len > maxOut then
          HttpError.fail (HttpError.LimitExceeded, "QPACK-STR-LIMIT", "QPACK string exceeds cap")
        else
          let
            val raw = Word8VectorSlice.vector (Word8VectorSlice.slice (v, p1, SOME len))
            val dec =
              if isHuff then
                (HttpHpack.huffmanDecode {maxOut = maxOut} raw
                 handle HttpError.Error {kind = HttpError.LimitExceeded, code, message} => HttpError.fail (HttpError.LimitExceeded, code, message)
                 | HttpError.Error {message, ...} => HttpError.fail (HttpError.QpackError, "QPACK-HUFF", message))
              else raw
          in (Byte.bytesToString dec, p1 + len) end
      end

  (* ---- Encoder ---- *)

  type encoder = {
    dyn : qdyn,
    useHuffman : bool,
    maxBlockedStreams : int,
    knownReceivedCount : int ref,
    encStreamOut : ByteBuf.t
  }

  fun newEncoder {maxTableCapacity, maxBlockedStreams, useHuffman} : encoder = {
    dyn = newQdyn maxTableCapacity,
    useHuffman = useHuffman,
    maxBlockedStreams = maxBlockedStreams,
    knownReceivedCount = ref 0,
    encStreamOut = ByteBuf.new 128
  }

  fun setEncoderCapacity (enc : encoder, cap : int) =
    let val c = Int.min (cap, #maxCapacity (#dyn enc))
    in
      #capacity (#dyn enc) := c;
      evictToFit (#dyn enc, c);
      HttpHpack.pushPrefixInt (#encStreamOut enc, 5, 0wx20, c)
    end

  fun findStaticMatch (k : string, v : string) : (int * bool) option =
    let
      val nameOnly = ref (NONE : int option)
      fun scan i =
        if i = 99 then Option.map (fn x => (x, false)) (!nameOnly)
        else
          let val (sk, sv) = Vector.sub (staticTable, i)
          in
            if sk = k andalso sv = v then SOME (i, true)
            else (if sk = k andalso not (isSome (!nameOnly)) then nameOnly := SOME i else (); scan (i + 1))
          end
    in scan 0 end

  fun findDynMatch (dt : qdyn, k : string, v : string) : (int * bool) option =
    let
      val nameOnly = ref (NONE : int option)
      fun scan [] = Option.map (fn x => (x, false)) (!nameOnly)
        | scan (e :: rest) =
            if #name e = k andalso #value e = v then SOME (#absIdx e, true)
            else (if #name e = k andalso not (isSome (!nameOnly)) then nameOnly := SOME (#absIdx e) else (); scan rest)
    in scan (!(#entries dt)) end

  fun encodeFieldSection (enc : encoder, {streamId = _, fields}) : Word8Vector.vector =
    let
      val body = ByteBuf.new 256
      val reqInsertCount = ref 0
      val base = !(#insertCount (#dyn enc))
      val () = List.app (fn {name, value, sensitive} =>
        let
          val nBit : Word8.word = if sensitive orelse name = "authorization" orelse name = "set-cookie" then 0wx10 else 0wx00
        in
          case findStaticMatch (name, value) of
            SOME (idx, true) =>
              if nBit <> 0w0 then
                (* Literal With Static Name Reference, Never Indexed: 01 N T=1 idx(4) *)
                (HttpHpack.pushPrefixInt (body, 4, Word8.orb (0wx50, nBit), idx);
                 pushPrefStr (body, 7, 0wx80, 0wx00, #useHuffman enc, value))
              else
                (* Indexed Static: 1 T=1 idx(6) *)
                HttpHpack.pushPrefixInt (body, 6, 0wxC0, idx)
          | staticOpt =>
              (* Check dynamic table only if capacity > 0 and already known-received (non-blocking) or allowed *)
              let
                val dynHit =
                  if !(#capacity (#dyn enc)) > 0 andalso nBit = 0w0 then
                    case findDynMatch (#dyn enc, name, value) of
                      SOME (absIdx, true) =>
                        if absIdx < !(#knownReceivedCount enc) orelse #maxBlockedStreams enc > 0 then SOME absIdx else NONE
                    | _ => NONE
                  else NONE
              in
                case dynHit of
                  SOME absIdx =>
                    let
                      val () = if absIdx + 1 > !reqInsertCount then reqInsertCount := absIdx + 1 else ()
                    in
                      if absIdx < base then
                        (* Indexed Dynamic relative: 1 T=0 (base - absIdx - 1)(6) *)
                        HttpHpack.pushPrefixInt (body, 6, 0wx80, base - absIdx - 1)
                      else
                        (* Indexed Post-Base: 0001 (absIdx - base)(4) *)
                        HttpHpack.pushPrefixInt (body, 4, 0wx10, absIdx - base)
                    end
                | NONE =>
                    (case staticOpt of
                       SOME (idx, false) =>
                         (* Literal With Static Name Reference: 01 N T=1 idx(4) *)
                         (HttpHpack.pushPrefixInt (body, 4, Word8.orb (0wx50, nBit), idx);
                          pushPrefStr (body, 7, 0wx80, 0wx00, #useHuffman enc, value))
                     | _ =>
                         (* Literal With Literal Name: 001 N H name(3) *)
                         let val nBitLit : Word8.word = if nBit <> 0w0 then 0wx10 else 0wx00
                         in
                           pushPrefStr (body, 3, Word8.orb (0wx28, nBitLit), Word8.orb (0wx20, nBitLit), #useHuffman enc, name);
                           pushPrefStr (body, 7, 0wx80, 0wx00, #useHuffman enc, value)
                         end)
              end
        end) fields

      (* RFC 9204 s.4.5.1 Field Section Prefix: Encoded Insert Count + S/Delta Base *)
      val hdr = ByteBuf.new (ByteBuf.length body + 8)
      val ric = !reqInsertCount
      val () =
        if ric = 0 then
          (ByteBuf.pushByte (hdr, 0w0); ByteBuf.pushByte (hdr, 0w0))
        else
          let
            val maxEntries = Int.max (1, !(#capacity (#dyn enc)) div 32)
            val encRic = (ric mod (2 * maxEntries)) + 1
            val () = HttpHpack.pushPrefixInt (hdr, 8, 0w0, encRic)
          in
            if base >= ric then
              HttpHpack.pushPrefixInt (hdr, 7, 0wx00, base - ric)
            else
              HttpHpack.pushPrefixInt (hdr, 7, 0wx80, ric - base - 1)
          end
      val () = ByteBuf.pushBytes (hdr, ByteBuf.toVector body)
    in ByteBuf.toVector hdr end

  fun takeEncoderStream (enc : encoder) : Word8Vector.vector =
    let val v = ByteBuf.toVector (#encStreamOut enc)
    in ByteBuf.clear (#encStreamOut enc); v end

  fun feedDecoderStream (enc : encoder, bytes : Word8Vector.vector) : unit =
    let
      val total = Word8Vector.length bytes
      fun lp off =
        if off >= total then ()
        else
          let val b = Word8.toInt (Word8Vector.sub (bytes, off))
          in
            if b >= 128 then
              (* 1xxxxxxx: Section Acknowledgment (stream ID) *)
              let val (_, p1) = HttpHpack.decodePrefixInt (bytes, off, 7)
              in lp p1 end
            else if b >= 64 then
              (* 01xxxxxx: Stream Cancellation *)
              let val (_, p1) = HttpHpack.decodePrefixInt (bytes, off, 6)
              in lp p1 end
            else
              (* 00xxxxxx: Insert Count Increment *)
              let val (inc, p1) = HttpHpack.decodePrefixInt (bytes, off, 6)
              in
                if inc = 0 then HttpError.fail (HttpError.QpackError, "QPACK-DEC-INC0", "zero Insert Count Increment")
                else (#knownReceivedCount enc := !(#knownReceivedCount enc) + inc; lp p1)
              end
          end
    in lp 0 end

  (* ---- Decoder ---- *)

  type decoder = {
    dyn : qdyn,
    limits : HttpLimits.limits,
    encStreamBuf : ByteBuf.t,
    encStreamPos : int ref,
    decStreamOut : ByteBuf.t
  }

  fun newDecoder (limits : HttpLimits.limits) : decoder = {
    dyn = newQdyn (#maxQpackTableSize limits),
    limits = limits,
    encStreamBuf = ByteBuf.new 256,
    encStreamPos = ref 0,
    decStreamOut = ByteBuf.new 64
  }

  fun feedEncoderStream (dec : decoder, bytes : Word8Vector.vector) : unit =
    let
      val () = if Word8Vector.length bytes > 0 then ByteBuf.pushBytes (#encStreamBuf dec, bytes) else ()
      val v = ByteBuf.toVector (#encStreamBuf dec)
      val total = Word8Vector.length v
      val inserted = ref 0
      fun lp off =
        if off >= total then #encStreamPos dec := off
        else
          let
            val saved = off
            val b = Word8.toInt (Word8Vector.sub (v, off))
            fun tryStep () =
              if b >= 128 then
                (* 1Txxxxxx: Insert With Name Reference *)
                let
                  val isStatic = (b div 64) mod 2 = 1
                  val (idx, p1) = HttpHpack.decodePrefixInt (v, off, 6)
                  val (valStr, p2) = decodePrefStr (v, p1, 7, 128, #maxHeaderBytes (#limits dec))
                  val name =
                    if isStatic then #1 (lookupStatic idx)
                    else #1 (lookupAbs (#dyn dec, !(#insertCount (#dyn dec)) - 1 - idx))
                  val _ = insertQdyn (#dyn dec, name, valStr)
                in inserted := !inserted + 1; SOME p2 end
              else if b >= 64 then
                (* 01Hxxxxx: Insert With Literal Name *)
                let
                  val (name, p1) = decodePrefStr (v, off, 5, 32, #maxHeaderBytes (#limits dec))
                  val (valStr, p2) = decodePrefStr (v, p1, 7, 128, #maxHeaderBytes (#limits dec))
                  val _ = insertQdyn (#dyn dec, name, valStr)
                in inserted := !inserted + 1; SOME p2 end
              else if b >= 32 then
                (* 001xxxxx: Set Dynamic Table Capacity *)
                let val (cap, p1) = HttpHpack.decodePrefixInt (v, off, 5)
                in
                  if cap > #maxCapacity (#dyn dec) then
                    HttpError.fail (HttpError.QpackError, "QPACK-CAP-LIMIT", "QPACK encoder capacity exceeds SETTINGS_QPACK_MAX_TABLE_CAPACITY")
                  else (#capacity (#dyn dec) := cap; evictToFit (#dyn dec, cap); SOME p1)
                end
              else
                (* 000xxxxx: Duplicate *)
                let
                  val (rel, p1) = HttpHpack.decodePrefixInt (v, off, 5)
                  val (k, valStr) = lookupAbs (#dyn dec, !(#insertCount (#dyn dec)) - 1 - rel)
                  val _ = insertQdyn (#dyn dec, k, valStr)
                in inserted := !inserted + 1; SOME p1 end
          in
            case (tryStep ()
                  handle HttpError.Error {code = "HPACK-INT-EOF", ...} => NONE
                       | HttpError.Error {code = "QPACK-STR-EOF", ...} => NONE) of
              SOME nxt => lp nxt
            | NONE => #encStreamPos dec := saved
          end
      val () = lp (!(#encStreamPos dec))
      val () =
        if !(#encStreamPos dec) >= total then (ByteBuf.clear (#encStreamBuf dec); #encStreamPos dec := 0)
        else ()
      val () =
        if !inserted > 0 then
          HttpHpack.pushPrefixInt (#decStreamOut dec, 6, 0wx00, !inserted)
        else ()
    in () end

  (* RFC 9204 s.4.5.1.1 Decoding Required Insert Count *)
  fun decodeRequiredInsertCount (encRic : int, maxTableCap : int, totalInserted : int) : int =
    if encRic = 0 then 0
    else
      let
        val maxEntries = maxTableCap div 32
        val () = if maxEntries = 0 then HttpError.fail (HttpError.QpackError, "QPACK-RIC-CAP0", "non-zero RIC with 0 table capacity") else ()
        val fullRange = 2 * maxEntries
        val () = if encRic > fullRange then HttpError.fail (HttpError.QpackError, "QPACK-RIC-RANGE", "encoded RIC exceeds 2*MaxEntries") else ()
        val maxValue = totalInserted + maxEntries
        val maxWrapped = (maxValue div fullRange) * fullRange
        val ric0 = maxWrapped + encRic - 1
        val ric =
          if ric0 > maxValue then
            if ric0 <= fullRange then HttpError.fail (HttpError.QpackError, "QPACK-RIC-WRAP", "invalid RIC wrap")
            else ric0 - fullRange
          else ric0
      in
        if ric = 0 then HttpError.fail (HttpError.QpackError, "QPACK-RIC-ZERO", "decoded RIC is 0")
        else ric
      end

  fun decodeFieldSection (dec : decoder, {streamId, block}) : decode_result =
    let
      val total = Word8Vector.length block
      val (encRic, p1) = HttpHpack.decodePrefixInt (block, 0, 8)
        handle HttpError.Error {message, ...} => HttpError.fail (HttpError.QpackError, "QPACK-PREFIX", message)
      val ric = decodeRequiredInsertCount (encRic, #maxCapacity (#dyn dec), !(#insertCount (#dyn dec)))
      val () = if p1 >= total then HttpError.fail (HttpError.QpackError, "QPACK-PREFIX-EOF", "truncated QPACK delta base") else ()
      val sign = Word8.toInt (Word8Vector.sub (block, p1)) >= 128
      val (deltaBase, p2) = HttpHpack.decodePrefixInt (block, p1, 7)
        handle HttpError.Error {message, ...} => HttpError.fail (HttpError.QpackError, "QPACK-BASE", message)
      val base = if not sign then ric + deltaBase else ric - deltaBase - 1
      val () = if base < 0 then HttpError.fail (HttpError.QpackError, "QPACK-NEG-BASE", "negative QPACK base") else ()
    in
      if ric > !(#insertCount (#dyn dec)) then
        Blocked {requiredInsertCount = ric}
      else
        let
          val maxCnt = #maxHeaderCount (#limits dec)
          val maxBytes = #maxHeaderBytes (#limits dec)
          fun lp (off, cnt, bytesAcc, acc) =
            if off >= total then List.rev acc
            else
              let
                val b = Word8.toInt (Word8Vector.sub (block, off))
                val remB = Int.max (1, maxBytes - bytesAcc)
                fun emit (k, v, nxt) =
                  let val nc = cnt + 1 val nb = bytesAcc + String.size k + String.size v + 32
                  in
                    if nc > maxCnt orelse nb > maxBytes then
                      HttpError.fail (HttpError.LimitExceeded, "QPACK-HDR-LIMIT", "decoded QPACK headers exceed limit")
                    else lp (nxt, nc, nb, (k, v) :: acc)
                  end
              in
                if b >= 128 then
                  (* 1Txxxxxx: Indexed Field Line *)
                  let
                    val isStatic = (b div 64) mod 2 = 1
                    val (idx, nxt) = HttpHpack.decodePrefixInt (block, off, 6)
                    val (k, v) =
                      if isStatic then lookupStatic idx
                      else
                        let val abs = base - idx - 1
                        in if abs >= ric then HttpError.fail (HttpError.QpackError, "QPACK-RIC-VIOL", "dynamic ref >= RIC")
                           else lookupAbs (#dyn dec, abs) end
                  in emit (k, v, nxt) end
                else if b >= 64 then
                  (* 01NTxxxx: Literal Field Line With Name Reference *)
                  let
                    val isStatic = (b div 16) mod 2 = 1
                    val (idx, pa) = HttpHpack.decodePrefixInt (block, off, 4)
                    val (valStr, pb) = decodePrefStr (block, pa, 7, 128, remB)
                    val name =
                      if isStatic then #1 (lookupStatic idx)
                      else
                        let val abs = base - idx - 1
                        in if abs >= ric then HttpError.fail (HttpError.QpackError, "QPACK-RIC-VIOL", "dynamic name ref >= RIC")
                           else #1 (lookupAbs (#dyn dec, abs)) end
                  in emit (name, valStr, pb) end
                else if b >= 32 then
                  (* 001NHxxx: Literal Field Line With Literal Name *)
                  let
                    val (name, pa) = decodePrefStr (block, off, 3, 8, remB)
                    val (valStr, pb) = decodePrefStr (block, pa, 7, 128, remB)
                  in emit (name, valStr, pb) end
                else if b >= 16 then
                  (* 0001xxxx: Indexed Field Line With Post-Base Index *)
                  let
                    val (idx, nxt) = HttpHpack.decodePrefixInt (block, off, 4)
                    val abs = base + idx
                    val (k, v) =
                      if abs >= ric then HttpError.fail (HttpError.QpackError, "QPACK-PB-RIC", "post-base ref >= RIC")
                      else lookupAbs (#dyn dec, abs)
                  in emit (k, v, nxt) end
                else
                  (* 0000Nxxx: Literal Field Line With Post-Base Name Reference *)
                  let
                    val (idx, pa) = HttpHpack.decodePrefixInt (block, off, 3)
                    val (valStr, pb) = decodePrefStr (block, pa, 7, 128, remB)
                    val abs = base + idx
                    val name =
                      if abs >= ric then HttpError.fail (HttpError.QpackError, "QPACK-PB-RIC", "post-base name ref >= RIC")
                      else #1 (lookupAbs (#dyn dec, abs))
                  in emit (name, valStr, pb) end
              end
          val pairs = lp (p2, 0, 0, [])
          val () =
            if ric > 0 then
              HttpHpack.pushPrefixInt (#decStreamOut dec, 7, 0wx80, IntInf.toInt streamId)
            else ()
        in Decoded pairs end
    end

  fun takeDecoderStream (dec : decoder) : Word8Vector.vector =
    let val v = ByteBuf.toVector (#decStreamOut dec)
    in ByteBuf.clear (#decStreamOut dec); v end

  fun decoderInsertCount (dec : decoder) : int = !(#insertCount (#dyn dec))
end
