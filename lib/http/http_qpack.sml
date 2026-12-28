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

  val i0 = IntInf.fromInt 0
  val i1 = IntInf.fromInt 1
  val i128 = IntInf.fromInt 128
  val maxStreamIdInf = IntInf.- (IntInf.<< (i1, 0w62), i1)

  fun pushPrefixIntInf (buf : ByteBuf.t, prefixBits : int, firstByteMask : Word8.word, value : IntInf.int) : unit =
    let
      val maxPrefix = IntInf.fromInt (Word.toInt (Word.- (Word.<< (0w1, Word.fromInt prefixBits), 0w1)))
    in
      if IntInf.< (value, i0) then
        HttpError.fail (HttpError.QpackError, "QPACK-INT-NEG", "negative QPACK prefix integer")
      else if IntInf.< (value, maxPrefix) then
        ByteBuf.pushByte (buf, Word8.orb (firstByteMask, Word8.fromInt (IntInf.toInt value)))
      else
        let
          val () = ByteBuf.pushByte (buf, Word8.orb (firstByteMask, Word8.fromInt (IntInf.toInt maxPrefix)))
          fun lp v =
            if IntInf.>= (v, i128) then
              (ByteBuf.pushByte (buf, Word8.fromInt (128 + IntInf.toInt (IntInf.mod (v, i128))));
               lp (IntInf.div (v, i128)))
            else
              ByteBuf.pushByte (buf, Word8.fromInt (IntInf.toInt v))
        in lp (IntInf.- (value, maxPrefix)) end
    end

  fun decodePrefixIntInf (v : Word8Vector.vector, off : int, prefixBits : int) : IntInf.int * int =
    let val total = Word8Vector.length v
    in
      if off < 0 orelse off >= total then
        HttpError.fail (HttpError.QpackError, "QPACK-INT-EOF", "truncated QPACK integer")
      else
        let
          val maxPrefix = Word.toInt (Word.- (Word.<< (0w1, Word.fromInt prefixBits), 0w1))
          val first = Word8.toInt (Word8Vector.sub (v, off)) mod (maxPrefix + 1)
        in
          if first < maxPrefix then (IntInf.fromInt first, off + 1)
          else
            let
              fun lp (pos, acc : IntInf.int, mult : IntInf.int, steps : int) =
                if pos >= total then
                  HttpError.fail (HttpError.QpackError, "QPACK-INT-EOF", "truncated multi-byte QPACK integer")
                else if steps > 9 then
                  HttpError.fail (HttpError.QpackError, "QPACK-INT-OVERFLOW", "QPACK integer overflow")
                else
                  let
                    val b = Word8.toInt (Word8Vector.sub (v, pos))
                    val nextAcc = IntInf.+ (acc, IntInf.* (IntInf.fromInt (b mod 128), mult))
                  in
                    if IntInf.> (nextAcc, maxStreamIdInf) then
                      HttpError.fail (HttpError.QpackError, "QPACK-INT-OVERFLOW", "QPACK integer exceeds 62-bit bound")
                    else if b >= 128 then lp (pos + 1, nextAcc, IntInf.* (mult, i128), steps + 1)
                    else (nextAcc, pos + 1)
                  end
            in lp (off + 1, IntInf.fromInt first, i1, 0) end
        end
    end

  fun decodePrefixIntQ (v : Word8Vector.vector, off : int, prefixBits : int) : int * int =
    HttpHpack.decodePrefixInt (v, off, prefixBits)
    handle HttpError.Error {code = "HPACK-INT-EOF", message, ...} =>
      HttpError.fail (HttpError.QpackError, "QPACK-INT-EOF", message)
    | HttpError.Error {message, ...} =>
      HttpError.fail (HttpError.QpackError, "QPACK-INT", message)

  fun evictToFit (dt : qdyn, target : int) =
    let
      fun trimRev ([], sz, dropped) = ([], sz, dropped)
        | trimRev (e :: rest, sz, dropped) =
            if sz <= target then (List.rev (e :: rest), sz, dropped)
            else trimRev (rest, sz - eSize (#name e, #value e), dropped + 1)
    in
      if !(#size dt) <= target then ()
      else
        let val (kept, newSz, drp) = trimRev (List.rev (!(#entries dt)), !(#size dt), 0)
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
    if maxOut < 0 then HttpError.fail (HttpError.LimitExceeded, "QPACK-STR-LIMIT", "QPACK string exceeds cap")
    else if off >= Word8Vector.length v then HttpError.fail (HttpError.QpackError, "QPACK-STR-EOF", "truncated QPACK string")
    else
      let
        val b = Word8.toInt (Word8Vector.sub (v, off))
        val isHuff = (b div huffBitMask) mod 2 = 1
        val (len, p1) = decodePrefixIntQ (v, off, prefixBits)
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
    unacked : (IntInf.int * int) list ref,
    decStreamBuf : ByteBuf.t,
    encStreamOut : ByteBuf.t
  }

  fun newEncoder {maxTableCapacity, maxBlockedStreams, useHuffman} : encoder = {
    dyn = newQdyn (Int.max (0, maxTableCapacity)),
    useHuffman = useHuffman,
    maxBlockedStreams = Int.max (0, maxBlockedStreams),
    knownReceivedCount = ref 0,
    unacked = ref [],
    decStreamBuf = ByteBuf.new 64,
    encStreamOut = ByteBuf.new 128
  }

  fun setEncoderCapacity (enc : encoder, cap : int) =
    let val c = Int.min (Int.max (0, cap), #maxCapacity (#dyn enc))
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

  fun isSensitiveName (k : string) : bool =
    k = "authorization" orelse k = "proxy-authorization" orelse k = "cookie" orelse k = "set-cookie"

  fun encodeFieldSection (enc : encoder, {streamId, fields}) : Word8Vector.vector =
    let
      val body = ByteBuf.new 256
      val reqInsertCount = ref 0
      val base = !(#insertCount (#dyn enc))
      val () = List.app (fn {name, value, sensitive} =>
        let
          val sens = sensitive orelse isSensitiveName name
          (* RFC 9204 s.4.5.4: 01 N T idx(4) => N is bit 5 (0x20), T=1 is bit 4 (0x10) *)
          val nBitNameRef : Word8.word = if sens then 0wx20 else 0wx00
          (* RFC 9204 s.4.5.6: 001 N H name(3) => N is bit 4 (0x10), H is bit 3 (0x08) *)
          val nBitLit : Word8.word = if sens then 0wx10 else 0wx00
        in
          case findStaticMatch (name, value) of
            SOME (idx, true) =>
              if sens then
                (* Literal With Static Name Reference, Never Indexed: 01 N=1 T=1 idx(4) = 0x70 *)
                (HttpHpack.pushPrefixInt (body, 4, Word8.orb (0wx50, nBitNameRef), idx);
                 pushPrefStr (body, 7, 0wx80, 0wx00, #useHuffman enc, value))
              else
                (* Indexed Static: 1 T=1 idx(6) = 0xC0 *)
                HttpHpack.pushPrefixInt (body, 6, 0wxC0, idx)
          | staticOpt =>
              (* Check dynamic table only if capacity > 0 and already known-received (non-blocking) or allowed *)
              let
                val dynHit =
                  if !(#capacity (#dyn enc)) > 0 andalso not sens then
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
                         (HttpHpack.pushPrefixInt (body, 4, Word8.orb (0wx50, nBitNameRef), idx);
                          pushPrefStr (body, 7, 0wx80, 0wx00, #useHuffman enc, value))
                     | _ =>
                         (* Literal With Literal Name: 001 N H name(3) *)
                         (pushPrefStr (body, 3, Word8.orb (0wx28, nBitLit), Word8.orb (0wx20, nBitLit), #useHuffman enc, name);
                          pushPrefStr (body, 7, 0wx80, 0wx00, #useHuffman enc, value)))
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
            (* RFC 9204 s.4.5.1.1: MaxEntries = floor(MaxTableCapacity / 32) *)
            val maxEntries = Int.max (1, #maxCapacity (#dyn enc) div 32)
            val encRic = (ric mod (2 * maxEntries)) + 1
            val () = HttpHpack.pushPrefixInt (hdr, 8, 0w0, encRic)
            val () = #unacked enc := !(#unacked enc) @ [(streamId, ric)]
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

  fun popUnacked (sid : IntInf.int, xs : (IntInf.int * int) list) : (int * (IntInf.int * int) list) option =
    case xs of
      [] => NONE
    | (s, r) :: rest =>
        if s = sid then SOME (r, rest)
        else
          case popUnacked (sid, rest) of
            NONE => NONE
          | SOME (r2, rest2) => SOME (r2, (s, r) :: rest2)

  fun feedDecoderStream (enc : encoder, bytes : Word8Vector.vector) : unit =
    let
      val maxDecBuf = 65536
      val () =
        if ByteBuf.length (#decStreamBuf enc) + Word8Vector.length bytes > maxDecBuf then
          HttpError.fail (HttpError.LimitExceeded, "QPACK-DEC-BUF", "QPACK decoder stream buffer limit exceeded")
        else if Word8Vector.length bytes > 0 then ByteBuf.pushBytes (#decStreamBuf enc, bytes)
        else ()
      val v = ByteBuf.toVector (#decStreamBuf enc)
      val total = Word8Vector.length v
      fun lp off =
        if off >= total then total
        else
          let
            val b = Word8.toInt (Word8Vector.sub (v, off))
            fun tryOne () =
              if b >= 128 then
                (* 1xxxxxxx: Section Acknowledgment (stream ID) *)
                let val (sid, p1) = decodePrefixIntInf (v, off, 7)
                in
                  case popUnacked (sid, !(#unacked enc)) of
                    NONE => HttpError.fail (HttpError.QpackError, "QPACK-DEC-ACK", "Section Acknowledgment for stream with no unacked section")
                  | SOME (ric, rest) =>
                      (#unacked enc := rest;
                       if ric > !(#knownReceivedCount enc) then #knownReceivedCount enc := ric else ();
                       SOME p1)
                end
              else if b >= 64 then
                (* 01xxxxxx: Stream Cancellation *)
                let val (sid, p1) = decodePrefixIntInf (v, off, 6)
                in
                  #unacked enc := List.filter (fn (s, _) => s <> sid) (!(#unacked enc));
                  SOME p1
                end
              else
                (* 00xxxxxx: Insert Count Increment *)
                let val (inc, p1) = decodePrefixIntQ (v, off, 6)
                in
                  if inc = 0 then HttpError.fail (HttpError.QpackError, "QPACK-DEC-INC0", "zero Insert Count Increment")
                  else if IntInf.> (IntInf.+ (IntInf.fromInt (!(#knownReceivedCount enc)), IntInf.fromInt inc),
                                    IntInf.fromInt (!(#insertCount (#dyn enc)))) then
                    HttpError.fail (HttpError.QpackError, "QPACK-DEC-INC-OVF", "Insert Count Increment exceeds encoder insert count")
                  else (#knownReceivedCount enc := !(#knownReceivedCount enc) + inc; SOME p1)
                end
          in
            case (tryOne ()
                  handle HttpError.Error {code = "QPACK-INT-EOF", ...} => NONE) of
              SOME nxt => lp nxt
            | NONE => off
          end
      val consumed = lp 0
    in
      if consumed >= total then ByteBuf.clear (#decStreamBuf enc)
      else if consumed > 0 then
        let val rem = Word8VectorSlice.slice (v, consumed, NONE)
        in ByteBuf.clear (#decStreamBuf enc); ByteBuf.pushSlice (#decStreamBuf enc, rem) end
      else ()
    end

  (* ---- Decoder ---- *)

  type decoder = {
    dyn : qdyn,
    limits : HttpLimits.limits,
    encStreamBuf : ByteBuf.t,
    decStreamOut : ByteBuf.t
  }

  fun newDecoder (limits : HttpLimits.limits) : decoder = {
    dyn = newQdyn (#maxQpackTableSize limits),
    limits = limits,
    encStreamBuf = ByteBuf.new 256,
    decStreamOut = ByteBuf.new 64
  }

  fun feedEncoderStream (dec : decoder, bytes : Word8Vector.vector) : unit =
    let
      val maxEncBuf = Int.max (65536, #maxHeaderBytes (#limits dec) * 2)
      val () =
        if ByteBuf.length (#encStreamBuf dec) + Word8Vector.length bytes > maxEncBuf then
          HttpError.fail (HttpError.LimitExceeded, "QPACK-ENC-BUF", "QPACK encoder stream buffer limit exceeded")
        else if Word8Vector.length bytes > 0 then ByteBuf.pushBytes (#encStreamBuf dec, bytes)
        else ()
      val v = ByteBuf.toVector (#encStreamBuf dec)
      val total = Word8Vector.length v
      val inserted = ref 0
      fun lp off =
        if off >= total then total
        else
          let
            val b = Word8.toInt (Word8Vector.sub (v, off))
            fun tryStep () =
              if b >= 128 then
                (* 1Txxxxxx: Insert With Name Reference *)
                let
                  val isStatic = (b div 64) mod 2 = 1
                  val (idx, p1) = decodePrefixIntQ (v, off, 6)
                  val (valStr, p2) = decodePrefStr (v, p1, 7, 128, #maxHeaderBytes (#limits dec))
                  val name =
                    if isStatic then #1 (lookupStatic idx)
                    else
                      let val curIc = !(#insertCount (#dyn dec))
                      in
                        if idx >= curIc then
                          HttpError.fail (HttpError.QpackError, "QPACK-ABS-OOB", "QPACK dynamic name reference out of range")
                        else #1 (lookupAbs (#dyn dec, curIc - 1 - idx))
                      end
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
                let val (cap, p1) = decodePrefixIntQ (v, off, 5)
                in
                  if cap > #maxCapacity (#dyn dec) then
                    HttpError.fail (HttpError.QpackError, "QPACK-CAP-LIMIT", "QPACK encoder capacity exceeds SETTINGS_QPACK_MAX_TABLE_CAPACITY")
                  else (#capacity (#dyn dec) := cap; evictToFit (#dyn dec, cap); SOME p1)
                end
              else
                (* 000xxxxx: Duplicate *)
                let
                  val (rel, p1) = decodePrefixIntQ (v, off, 5)
                  val curIc = !(#insertCount (#dyn dec))
                  val (k, valStr) =
                    if rel >= curIc then
                      HttpError.fail (HttpError.QpackError, "QPACK-DUP-OOB", "QPACK Duplicate index out of range")
                    else lookupAbs (#dyn dec, curIc - 1 - rel)
                  val _ = insertQdyn (#dyn dec, k, valStr)
                in inserted := !inserted + 1; SOME p1 end
          in
            case (tryStep ()
                  handle HttpError.Error {code = "QPACK-INT-EOF", ...} => NONE
                       | HttpError.Error {code = "QPACK-STR-EOF", ...} => NONE) of
              SOME nxt => lp nxt
            | NONE => off
          end
      val consumed = lp 0
      val () =
        if consumed >= total then ByteBuf.clear (#encStreamBuf dec)
        else if consumed > 0 then
          let val rem = Word8VectorSlice.slice (v, consumed, NONE)
          in ByteBuf.clear (#encStreamBuf dec); ByteBuf.pushSlice (#encStreamBuf dec, rem) end
        else ()
      val () =
        if !inserted > 0 then
          HttpHpack.pushPrefixInt (#decStreamOut dec, 6, 0wx00, !inserted)
        else ()
    in () end

  (* RFC 9204 s.4.5.1.1 Decoding Required Insert Count (overflow-safe IntInf arithmetic) *)
  fun decodeRequiredInsertCount (encRic : int, maxTableCap : int, totalInserted : int) : int =
    if encRic = 0 then 0
    else
      let
        val maxEntries = IntInf.fromInt (maxTableCap div 32)
        val () = if maxEntries = i0 then HttpError.fail (HttpError.QpackError, "QPACK-RIC-CAP0", "non-zero RIC with 0 table capacity") else ()
        val fullRange = IntInf.* (IntInf.fromInt 2, maxEntries)
        val encRicInf = IntInf.fromInt encRic
        val () = if IntInf.> (encRicInf, fullRange) then HttpError.fail (HttpError.QpackError, "QPACK-RIC-RANGE", "encoded RIC exceeds 2*MaxEntries") else ()
        val maxValue = IntInf.+ (IntInf.fromInt totalInserted, maxEntries)
        val maxWrapped = IntInf.* (IntInf.div (maxValue, fullRange), fullRange)
        val ric0 = IntInf.- (IntInf.+ (maxWrapped, encRicInf), i1)
        val ric =
          if IntInf.> (ric0, maxValue) then
            if IntInf.<= (ric0, fullRange) then HttpError.fail (HttpError.QpackError, "QPACK-RIC-WRAP", "invalid RIC wrap")
            else IntInf.- (ric0, fullRange)
          else ric0
      in
        if IntInf.<= (ric, i0) orelse IntInf.> (ric, IntInf.fromInt 536870911) then
          HttpError.fail (HttpError.QpackError, "QPACK-RIC-ZERO", "decoded RIC out of range")
        else IntInf.toInt ric
      end

  fun decodeFieldSection (dec : decoder, {streamId, block}) : decode_result =
    let
      val total = Word8Vector.length block
      val (encRic, p1) = decodePrefixIntQ (block, 0, 8)
      val ric = decodeRequiredInsertCount (encRic, #maxCapacity (#dyn dec), !(#insertCount (#dyn dec)))
      val () = if p1 >= total then HttpError.fail (HttpError.QpackError, "QPACK-PREFIX-EOF", "truncated QPACK delta base") else ()
      val sign = Word8.toInt (Word8Vector.sub (block, p1)) >= 128
      val (deltaBase, p2) = decodePrefixIntQ (block, p1, 7)
      val ricInf = IntInf.fromInt ric
      val baseInf =
        if not sign then IntInf.+ (ricInf, IntInf.fromInt deltaBase)
        else IntInf.- (IntInf.- (ricInf, IntInf.fromInt deltaBase), i1)
      val () =
        if IntInf.< (baseInf, i0) orelse IntInf.> (baseInf, IntInf.fromInt 536870911) then
          HttpError.fail (HttpError.QpackError, "QPACK-NEG-BASE", "QPACK base out of range")
        else ()
    in
      if ric > !(#insertCount (#dyn dec)) then
        Blocked {requiredInsertCount = ric}
      else
        let
          val maxCnt = #maxHeaderCount (#limits dec)
          val maxBytes = #maxHeaderBytes (#limits dec)
          fun resolveRel (idx : int) : int =
            let val absInf = IntInf.- (IntInf.- (baseInf, IntInf.fromInt idx), i1)
            in
              if IntInf.< (absInf, i0) orelse IntInf.>= (absInf, ricInf) then
                HttpError.fail (HttpError.QpackError, "QPACK-RIC-VIOL", "dynamic ref out of [0, RIC)")
              else IntInf.toInt absInf
            end
          fun resolvePostBase (idx : int) : int =
            let val absInf = IntInf.+ (baseInf, IntInf.fromInt idx)
            in
              if IntInf.< (absInf, i0) orelse IntInf.>= (absInf, ricInf) then
                HttpError.fail (HttpError.QpackError, "QPACK-PB-RIC", "post-base ref >= RIC")
              else IntInf.toInt absInf
            end
          fun lp (off, cnt, bytesAcc, acc) =
            if off >= total then List.rev acc
            else
              let
                val b = Word8.toInt (Word8Vector.sub (block, off))
                val remForPair = maxBytes - bytesAcc - 32
                val () =
                  if cnt + 1 > maxCnt orelse remForPair < 0 then
                    HttpError.fail (HttpError.LimitExceeded, "QPACK-HDR-LIMIT", "decoded QPACK headers exceed limit")
                  else ()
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
                    val (idx, nxt) = decodePrefixIntQ (block, off, 6)
                    val (k, v) =
                      if isStatic then lookupStatic idx
                      else lookupAbs (#dyn dec, resolveRel idx)
                  in emit (k, v, nxt) end
                else if b >= 64 then
                  (* 01NTxxxx: Literal Field Line With Name Reference *)
                  let
                    val isStatic = (b div 16) mod 2 = 1
                    val (idx, pa) = decodePrefixIntQ (block, off, 4)
                    val name =
                      if isStatic then #1 (lookupStatic idx)
                      else #1 (lookupAbs (#dyn dec, resolveRel idx))
                    val () =
                      if String.size name > remForPair then
                        HttpError.fail (HttpError.LimitExceeded, "QPACK-HDR-LIMIT", "decoded QPACK header exceeds limit")
                      else ()
                    val (valStr, pb) = decodePrefStr (block, pa, 7, 128, remForPair - String.size name)
                  in emit (name, valStr, pb) end
                else if b >= 32 then
                  (* 001NHxxx: Literal Field Line With Literal Name *)
                  let
                    val (name, pa) = decodePrefStr (block, off, 3, 8, remForPair)
                    val (valStr, pb) = decodePrefStr (block, pa, 7, 128, remForPair - String.size name)
                  in emit (name, valStr, pb) end
                else if b >= 16 then
                  (* 0001xxxx: Indexed Field Line With Post-Base Index *)
                  let
                    val (idx, nxt) = decodePrefixIntQ (block, off, 4)
                    val (k, v) = lookupAbs (#dyn dec, resolvePostBase idx)
                  in emit (k, v, nxt) end
                else
                  (* 0000Nxxx: Literal Field Line With Post-Base Name Reference *)
                  let
                    val (idx, pa) = decodePrefixIntQ (block, off, 3)
                    val name = #1 (lookupAbs (#dyn dec, resolvePostBase idx))
                    val () =
                      if String.size name > remForPair then
                        HttpError.fail (HttpError.LimitExceeded, "QPACK-HDR-LIMIT", "decoded QPACK header exceeds limit")
                      else ()
                    val (valStr, pb) = decodePrefStr (block, pa, 7, 128, remForPair - String.size name)
                  in emit (name, valStr, pb) end
              end
          val pairs = lp (p2, 0, 0, [])
          val () =
            if ric > 0 then
              pushPrefixIntInf (#decStreamOut dec, 7, 0wx80, streamId)
            else ()
        in Decoded pairs end
    end

  fun takeDecoderStream (dec : decoder) : Word8Vector.vector =
    let val v = ByteBuf.toVector (#decStreamOut dec)
    in ByteBuf.clear (#decStreamOut dec); v end

  fun decoderInsertCount (dec : decoder) : int = !(#insertCount (#dyn dec))
end
