(* HttpHpack: Complete RFC 7541 HPACK encoder/decoder with 61-entry static
   table, bounded dynamic table, and verified 257-symbol Appendix B Huffman
   codec (docs/plans/lib/http.md, M6).

   Implements: HTTP_HPACK *)
structure HttpHpack :> HTTP_HPACK =
struct
  type header_field = {name : string, value : string, sensitive : bool}

  (* Verified RFC 7541 Appendix B 256-symbol Huffman codes (EOS 256 is 30 ones) *)
  val huffCodes : Word32.word vector = Vector.fromList [
    0wx1ff8, 0wx7fffd8, 0wxfffffe2, 0wxfffffe3, 0wxfffffe4, 0wxfffffe5, 0wxfffffe6, 0wxfffffe7,
    0wxfffffe8, 0wxffffea, 0wx3ffffffc, 0wxfffffe9, 0wxfffffea, 0wx3ffffffd, 0wxfffffeb, 0wxfffffec,
    0wxfffffed, 0wxfffffee, 0wxfffffef, 0wxffffff0, 0wxffffff1, 0wxffffff2, 0wx3ffffffe, 0wxffffff3,
    0wxffffff4, 0wxffffff5, 0wxffffff6, 0wxffffff7, 0wxffffff8, 0wxffffff9, 0wxffffffa, 0wxffffffb,
    0wx14, 0wx3f8, 0wx3f9, 0wxffa, 0wx1ff9, 0wx15, 0wxf8, 0wx7fa,
    0wx3fa, 0wx3fb, 0wxf9, 0wx7fb, 0wxfa, 0wx16, 0wx17, 0wx18,
    0wx0, 0wx1, 0wx2, 0wx19, 0wx1a, 0wx1b, 0wx1c, 0wx1d,
    0wx1e, 0wx1f, 0wx5c, 0wxfb, 0wx7ffc, 0wx20, 0wxffb, 0wx3fc,
    0wx1ffa, 0wx21, 0wx5d, 0wx5e, 0wx5f, 0wx60, 0wx61, 0wx62,
    0wx63, 0wx64, 0wx65, 0wx66, 0wx67, 0wx68, 0wx69, 0wx6a,
    0wx6b, 0wx6c, 0wx6d, 0wx6e, 0wx6f, 0wx70, 0wx71, 0wx72,
    0wxfc, 0wx73, 0wxfd, 0wx1ffb, 0wx7fff0, 0wx1ffc, 0wx3ffc, 0wx22,
    0wx7ffd, 0wx3, 0wx23, 0wx4, 0wx24, 0wx5, 0wx25, 0wx26,
    0wx27, 0wx6, 0wx74, 0wx75, 0wx28, 0wx29, 0wx2a, 0wx7,
    0wx2b, 0wx76, 0wx2c, 0wx8, 0wx9, 0wx2d, 0wx77, 0wx78,
    0wx79, 0wx7a, 0wx7b, 0wx7ffe, 0wx7fc, 0wx3ffd, 0wx1ffd, 0wxffffffc,
    0wxfffe6, 0wx3fffd2, 0wxfffe7, 0wxfffe8, 0wx3fffd3, 0wx3fffd4, 0wx3fffd5, 0wx7fffd9,
    0wx3fffd6, 0wx7fffda, 0wx7fffdb, 0wx7fffdc, 0wx7fffdd, 0wx7fffde, 0wxffffeb, 0wx7fffdf,
    0wxffffec, 0wxffffed, 0wx3fffd7, 0wx7fffe0, 0wxffffee, 0wx7fffe1, 0wx7fffe2, 0wx7fffe3,
    0wx7fffe4, 0wx1fffdc, 0wx3fffd8, 0wx7fffe5, 0wx3fffd9, 0wx7fffe6, 0wx7fffe7, 0wxffffef,
    0wx3fffda, 0wx1fffdd, 0wxfffe9, 0wx3fffdb, 0wx3fffdc, 0wx7fffe8, 0wx7fffe9, 0wx1fffde,
    0wx7fffea, 0wx3fffdd, 0wx3fffde, 0wxfffff0, 0wx1fffdf, 0wx3fffdf, 0wx7fffeb, 0wx7fffec,
    0wx1fffe0, 0wx1fffe1, 0wx3fffe0, 0wx1fffe2, 0wx7fffed, 0wx3fffe1, 0wx7fffee, 0wx7fffef,
    0wxfffea, 0wx3fffe2, 0wx3fffe3, 0wx3fffe4, 0wx7ffff0, 0wx3fffe5, 0wx3fffe6, 0wx7ffff1,
    0wx3ffffe0, 0wx3ffffe1, 0wxfffeb, 0wx7fff1, 0wx3fffe7, 0wx7ffff2, 0wx3fffe8, 0wx1ffffec,
    0wx3ffffe2, 0wx3ffffe3, 0wx3ffffe4, 0wx7ffffde, 0wx7ffffdf, 0wx3ffffe5, 0wxfffff1, 0wx1ffffed,
    0wx7fff2, 0wx1fffe3, 0wx3ffffe6, 0wx7ffffe0, 0wx7ffffe1, 0wx3ffffe7, 0wx7ffffe2, 0wxfffff2,
    0wx1fffe4, 0wx1fffe5, 0wx3ffffe8, 0wx3ffffe9, 0wxffffffd, 0wx7ffffe3, 0wx7ffffe4, 0wx7ffffe5,
    0wxfffec, 0wxfffff3, 0wxfffed, 0wx1fffe6, 0wx3fffe9, 0wx1fffe7, 0wx1fffe8, 0wx7ffff3,
    0wx3fffea, 0wx3fffeb, 0wx1ffffee, 0wx1ffffef, 0wxfffff4, 0wxfffff5, 0wx3ffffea, 0wx7ffff4,
    0wx3ffffeb, 0wx7ffffe6, 0wx3ffffec, 0wx3ffffed, 0wx7ffffe7, 0wx7ffffe8, 0wx7ffffe9, 0wx7ffffea,
    0wx7ffffeb, 0wxffffffe, 0wx7ffffec, 0wx7ffffed, 0wx7ffffee, 0wx7ffffef, 0wx7fffff0, 0wx3ffffee
  ]

  val huffLens : int vector = Vector.fromList [
    13, 23, 28, 28, 28, 28, 28, 28, 28, 24, 30, 28, 28, 30, 28, 28,
    28, 28, 28, 28, 28, 28, 30, 28, 28, 28, 28, 28, 28, 28, 28, 28,
    6, 10, 10, 12, 13, 6, 8, 11, 10, 10, 8, 11, 8, 6, 6, 6,
    5, 5, 5, 6, 6, 6, 6, 6, 6, 6, 7, 8, 15, 6, 12, 10,
    13, 6, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7,
    7, 7, 7, 7, 7, 7, 7, 7, 8, 7, 8, 13, 19, 13, 14, 6,
    15, 5, 6, 5, 6, 5, 6, 6, 6, 5, 7, 7, 6, 6, 6, 5,
    6, 7, 6, 5, 5, 6, 7, 7, 7, 7, 7, 15, 11, 14, 13, 28,
    20, 22, 20, 20, 22, 22, 22, 23, 22, 23, 23, 23, 23, 23, 24, 23,
    24, 24, 22, 23, 24, 23, 23, 23, 23, 21, 22, 23, 22, 23, 23, 24,
    22, 21, 20, 22, 22, 23, 23, 21, 23, 22, 22, 24, 21, 22, 23, 23,
    21, 21, 22, 21, 23, 22, 23, 23, 20, 22, 22, 22, 23, 22, 22, 23,
    26, 26, 20, 19, 22, 23, 22, 25, 26, 26, 26, 27, 27, 26, 24, 25,
    19, 21, 26, 27, 27, 26, 27, 24, 21, 21, 26, 26, 28, 27, 27, 27,
    20, 24, 20, 21, 22, 21, 21, 23, 22, 22, 25, 25, 24, 24, 26, 23,
    26, 27, 26, 26, 27, 27, 27, 27, 27, 28, 27, 27, 27, 27, 27, 26
  ]

  (* Binary Huffman decoding trie built once at module load (513 nodes max, O(1) bit step!) *)
  datatype hnode = HLeaf of int | HBranch of hnode * hnode | HEmpty

  val huffRoot : hnode =
    let
      fun insert (node, code : Word32.word, bitPos : int, sym : int) : hnode =
        if bitPos < 0 then HLeaf sym
        else
          let
            val bit = Word32.andb (Word32.>> (code, Word.fromInt bitPos), 0w1)
            val (l, r) = case node of HBranch (a, b) => (a, b) | _ => (HEmpty, HEmpty)
          in
            if bit = 0w0 then HBranch (insert (l, code, bitPos - 1, sym), r)
            else HBranch (l, insert (r, code, bitPos - 1, sym))
          end
      fun build (i, tree) =
        if i = 256 then insert (tree, 0wx3fffffff, 29, 256)
        else build (i + 1, insert (tree, Vector.sub (huffCodes, i), Vector.sub (huffLens, i) - 1, i))
    in build (0, HEmpty) end

  fun huffmanEncode (src : Word8Vector.vector) : Word8Vector.vector =
    let
      val n = Word8Vector.length src
      val buf = ByteBuf.new (n + 4)
      val acc = ref (0w0 : Word64.word)
      val bits = ref 0
      fun flush () =
        while !bits >= 8 do
          let
            val shift = Word.fromInt (!bits - 8)
            val b = Word8.fromInt (Word64.toInt (Word64.andb (Word64.>> (!acc, shift), 0wxFF)))
          in
            ByteBuf.pushByte (buf, b);
            bits := !bits - 8
          end
      fun lp i =
        if i = n then ()
        else
          let
            val c = Word8.toInt (Word8Vector.sub (src, i))
            val code = Word64.fromLargeInt (Word32.toLargeInt (Vector.sub (huffCodes, c)))
            val clen = Vector.sub (huffLens, c)
          in
            acc := Word64.orb (Word64.<< (!acc, Word.fromInt clen), code);
            bits := !bits + clen;
            flush ();
            lp (i + 1)
          end
      val () = lp 0
      val () =
        if !bits > 0 then
          let
            val pad = 8 - !bits
            val mask = Word64.- (Word64.<< (0w1, Word.fromInt pad), 0w1)
            val last = Word8.fromInt (Word64.toInt (Word64.andb (Word64.orb (Word64.<< (!acc, Word.fromInt pad), mask), 0wxFF)))
          in ByteBuf.pushByte (buf, last) end
        else ()
    in ByteBuf.toVector buf end

  fun huffmanDecode {maxOut : int} (src : Word8Vector.vector) : Word8Vector.vector =
    if maxOut < 0 then
      HttpError.fail (HttpError.LimitExceeded, "HPACK-HUFF-LIMIT", "negative maxOut")
    else
    let
      val n = Word8Vector.length src
      val out = ByteBuf.new (Int.max (0, Int.min (maxOut, n * 2)))
      fun walk (byteIdx, bitIdx, node, depth, allOnes) =
        if byteIdx >= n then
          (* RFC 7541 s.5.2: trailing padding must be <= 7 bits and all 1s *)
          if depth = 0 then ByteBuf.toVector out
          else if depth <= 7 andalso allOnes then ByteBuf.toVector out
          else HttpError.fail (HttpError.HpackError, "HPACK-HUFF-PAD", "invalid HPACK Huffman padding")
        else
          let
            val b = Word8.toInt (Word8Vector.sub (src, byteIdx))
            val bit = (b div Word.toInt (Word.<< (0w1, Word.fromInt bitIdx))) mod 2
            val (nextByte, nextBit) = if bitIdx = 0 then (byteIdx + 1, 7) else (byteIdx, bitIdx - 1)
            val nextNode =
              case node of
                HBranch (l, r) => if bit = 0 then l else r
              | _ => HttpError.fail (HttpError.HpackError, "HPACK-HUFF", "invalid Huffman state")
          in
            case nextNode of
              HLeaf 256 => HttpError.fail (HttpError.HpackError, "HPACK-HUFF-EOS", "EOS symbol decoded in HPACK Huffman string")
            | HLeaf sym =>
                (if ByteBuf.length out >= maxOut then
                   HttpError.fail (HttpError.LimitExceeded, "HPACK-HUFF-LIMIT", "HPACK Huffman output exceeds maxOut")
                 else ByteBuf.pushByte (out, Word8.fromInt sym);
                 walk (nextByte, nextBit, huffRoot, 0, true))
            | HEmpty => HttpError.fail (HttpError.HpackError, "HPACK-HUFF", "invalid Huffman code")
            | HBranch _ => walk (nextByte, nextBit, nextNode, depth + 1, allOnes andalso bit = 1)
          end
    in walk (0, 7, huffRoot, 0, true) end

  (* ---- RFC 7541 Section 5.1 Prefix Integers ---- *)

  fun pushPrefixInt (buf : ByteBuf.t, prefixBits : int, firstByteMask : Word8.word, value : int) : unit =
    let
      val () =
        if prefixBits < 1 orelse prefixBits > 8 orelse value < 0 then
          HttpError.fail (HttpError.HpackError, "HPACK-INT-ARG", "invalid HPACK prefix integer arguments")
        else ()
      val maxPrefix = Word.toInt (Word.- (Word.<< (0w1, Word.fromInt prefixBits), 0w1))
    in
      if value < maxPrefix then
        ByteBuf.pushByte (buf, Word8.orb (firstByteMask, Word8.fromInt value))
      else
        let
          val () = ByteBuf.pushByte (buf, Word8.orb (firstByteMask, Word8.fromInt maxPrefix))
          fun lp v =
            if v >= 128 then
              (ByteBuf.pushByte (buf, Word8.fromInt (128 + (v mod 128))); lp (v div 128))
            else
              ByteBuf.pushByte (buf, Word8.fromInt v)
        in lp (value - maxPrefix) end
    end

  fun decodePrefixInt (v : Word8Vector.vector, off : int, prefixBits : int) : int * int =
    let
      val () =
        if prefixBits < 1 orelse prefixBits > 8 then
          HttpError.fail (HttpError.HpackError, "HPACK-INT-PREFIX", "invalid HPACK prefix bit width")
        else ()
      val total = Word8Vector.length v
      val maxIntBound = IntInf.fromInt 536870911
      val i128 = IntInf.fromInt 128
    in
      if off < 0 orelse off >= total then HttpError.fail (HttpError.HpackError, "HPACK-INT-EOF", "truncated HPACK integer")
      else
        let
          val maxPrefix = Word.toInt (Word.- (Word.<< (0w1, Word.fromInt prefixBits), 0w1))
          val first = Word8.toInt (Word8Vector.sub (v, off)) mod (maxPrefix + 1)
        in
          if first < maxPrefix then (first, off + 1)
          else
            let
              fun lp (pos, acc : IntInf.int, mult : IntInf.int, steps : int) =
                if pos >= total then HttpError.fail (HttpError.HpackError, "HPACK-INT-EOF", "truncated multi-byte HPACK integer")
                else if steps > 5 then HttpError.fail (HttpError.HpackError, "HPACK-INT-OVERFLOW", "HPACK integer overflow")
                else
                  let
                    val b = Word8.toInt (Word8Vector.sub (v, pos))
                    val add = IntInf.* (IntInf.fromInt (b mod 128), mult)
                    val nextAcc = IntInf.+ (acc, add)
                  in
                    if IntInf.> (nextAcc, maxIntBound) then
                      HttpError.fail (HttpError.HpackError, "HPACK-INT-OVERFLOW", "HPACK integer exceeds bound")
                    else if b >= 128 then lp (pos + 1, nextAcc, IntInf.* (mult, i128), steps + 1)
                    else (IntInf.toInt nextAcc, pos + 1)
                  end
            in lp (off + 1, IntInf.fromInt first, IntInf.fromInt 1, 0) end
        end
    end

  (* ---- RFC 7541 Appendix A 61-Entry Static Table ---- *)

  val staticTable : (string * string) vector = Vector.fromList [
    (":authority", ""),
    (":method", "GET"),
    (":method", "POST"),
    (":path", "/"),
    (":path", "/index.html"),
    (":scheme", "http"),
    (":scheme", "https"),
    (":status", "200"),
    (":status", "204"),
    (":status", "206"),
    (":status", "304"),
    (":status", "400"),
    (":status", "404"),
    (":status", "500"),
    ("accept-charset", ""),
    ("accept-encoding", "gzip, deflate"),
    ("accept-language", ""),
    ("accept-ranges", ""),
    ("accept", ""),
    ("access-control-allow-origin", ""),
    ("age", ""),
    ("allow", ""),
    ("authorization", ""),
    ("cache-control", ""),
    ("content-disposition", ""),
    ("content-encoding", ""),
    ("content-language", ""),
    ("content-length", ""),
    ("content-location", ""),
    ("content-range", ""),
    ("content-type", ""),
    ("cookie", ""),
    ("date", ""),
    ("etag", ""),
    ("expect", ""),
    ("expires", ""),
    ("from", ""),
    ("host", ""),
    ("if-match", ""),
    ("if-modified-since", ""),
    ("if-none-match", ""),
    ("if-range", ""),
    ("if-unmodified-since", ""),
    ("last-modified", ""),
    ("link", ""),
    ("location", ""),
    ("max-forwards", ""),
    ("proxy-authenticate", ""),
    ("proxy-authorization", ""),
    ("range", ""),
    ("referer", ""),
    ("refresh", ""),
    ("retry-after", ""),
    ("server", ""),
    ("set-cookie", ""),
    ("strict-transport-security", ""),
    ("transfer-encoding", ""),
    ("user-agent", ""),
    ("vary", ""),
    ("via", ""),
    ("www-authenticate", "")
  ]

  (* ---- Dynamic Table Helpers ---- *)

  type dyn_table = {
    entries : (string * string) list ref, (* newest at head -> index 62! *)
    size : int ref,
    maxSize : int ref
  }

  fun newDyn maxSize : dyn_table = {entries = ref [], size = ref 0, maxSize = ref maxSize}

  fun entrySize (k, v) = String.size k + String.size v + 32

  fun evictToFit (dt : dyn_table, target : int) =
    let
      fun trimRev ([], sz) = ([], sz)
        | trimRev ((e :: rest), sz) =
            if sz <= target then (List.rev (e :: rest), sz)
            else trimRev (rest, sz - entrySize e)
    in
      if !(#size dt) <= target then ()
      else
        let val (kept, newSz) = trimRev (List.rev (!(#entries dt)), !(#size dt))
        in #entries dt := kept; #size dt := newSz end
    end

  fun insertDyn (dt : dyn_table, k : string, v : string) =
    let val esz = entrySize (k, v)
    in
      if esz > !(#maxSize dt) then (#entries dt := []; #size dt := 0)
      else (evictToFit (dt, !(#maxSize dt) - esz); #entries dt := (k, v) :: !(#entries dt); #size dt := !(#size dt) + esz)
    end

  fun lookupIndex (dt : dyn_table, idx : int) : string * string =
    if idx <= 0 then HttpError.fail (HttpError.HpackError, "HPACK-IDX0", "HPACK index 0 is illegal")
    else if idx <= 61 then Vector.sub (staticTable, idx - 1)
    else
      let
        val dynIdx = idx - 62
        fun nth (0, x :: _) = x
          | nth (k, _ :: xs) = nth (k - 1, xs)
          | nth (_, []) = HttpError.fail (HttpError.HpackError, "HPACK-IDX-OOB", "HPACK dynamic index out of range")
      in nth (dynIdx, !(#entries dt)) end

  (* ---- Encoder ---- *)

  type encoder = {
    dyn : dyn_table,
    useHuffman : bool,
    pendingMinSize : int option ref,
    pendingFinalSize : int option ref
  }

  fun newEncoder {maxTableSize, useHuffman} : encoder = {
    dyn = newDyn (Int.max (0, maxTableSize)),
    useHuffman = useHuffman,
    pendingMinSize = ref NONE,
    pendingFinalSize = ref NONE
  }

  fun setEncoderMaxTableSize (enc : encoder, newMax : int) =
    let val sz = Int.max (0, newMax)
    in
      #maxSize (#dyn enc) := sz;
      evictToFit (#dyn enc, sz);
      #pendingMinSize enc :=
        (case !(#pendingMinSize enc) of
           NONE => SOME sz
         | SOME m => SOME (Int.min (m, sz)));
      #pendingFinalSize enc := SOME sz
    end

  fun pushString (buf : ByteBuf.t, useHuff : bool, s : string) =
    let
      val raw = Byte.stringToBytes s
      val rawLen = Word8Vector.length raw
    in
      if useHuff andalso rawLen > 0 then
        let val enc = huffmanEncode raw
        in
          if Word8Vector.length enc < rawLen then
            (pushPrefixInt (buf, 7, 0wx80, Word8Vector.length enc); ByteBuf.pushBytes (buf, enc))
          else
            (pushPrefixInt (buf, 7, 0wx00, rawLen); ByteBuf.pushBytes (buf, raw))
        end
      else
        (pushPrefixInt (buf, 7, 0wx00, rawLen); ByteBuf.pushBytes (buf, raw))
    end

  fun isSensitiveName (k : string) =
    k = "authorization" orelse k = "proxy-authorization" orelse k = "cookie" orelse k = "set-cookie"

  fun findMatch (dt : dyn_table, name : string, value : string) : (int * bool) option =
    let
      val nameOnly = ref (NONE : int option)
      fun scanStatic i =
        if i = 61 then NONE
        else
          let val (sk, sv) = Vector.sub (staticTable, i)
          in
            if sk = name andalso sv = value then SOME (i + 1, true)
            else (if sk = name andalso not (isSome (!nameOnly)) then nameOnly := SOME (i + 1) else (); scanStatic (i + 1))
          end
      fun scanDyn (_, []) = NONE
        | scanDyn (idx, (dk, dv) :: rest) =
            if dk = name andalso dv = value then SOME (idx, true)
            else (if dk = name andalso not (isSome (!nameOnly)) then nameOnly := SOME idx else (); scanDyn (idx + 1, rest))
    in
      case scanStatic 0 of
        SOME m => SOME m
      | NONE =>
          (case scanDyn (62, !(#entries dt)) of
             SOME m => SOME m
           | NONE => Option.map (fn i => (i, false)) (!nameOnly))
    end

  fun encode (enc : encoder, fields : header_field list) : Word8Vector.vector =
    let
      val buf = ByteBuf.new 256
      val () =
        case (!(#pendingMinSize enc), !(#pendingFinalSize enc)) of
          (SOME minSz, SOME finSz) =>
            (#pendingMinSize enc := NONE;
             #pendingFinalSize enc := NONE;
             if minSz < finSz then pushPrefixInt (buf, 5, 0wx20, minSz) else ();
             pushPrefixInt (buf, 5, 0wx20, finSz))
        | (_, SOME finSz) =>
            (#pendingMinSize enc := NONE;
             #pendingFinalSize enc := NONE;
             pushPrefixInt (buf, 5, 0wx20, finSz))
        | _ => ()
      val () = List.app (fn {name, value, sensitive} =>
        let val sens = sensitive orelse isSensitiveName name
        in
          case findMatch (#dyn enc, name, value) of
            SOME (idx, true) =>
              if sens then
                (pushPrefixInt (buf, 4, 0wx10, idx); pushString (buf, #useHuffman enc, value))
              else
                pushPrefixInt (buf, 7, 0wx80, idx)
          | SOME (idx, false) =>
              if sens then
                (pushPrefixInt (buf, 4, 0wx10, idx); pushString (buf, #useHuffman enc, value))
              else if entrySize (name, value) <= !(#maxSize (#dyn enc)) then
                (pushPrefixInt (buf, 6, 0wx40, idx);
                 pushString (buf, #useHuffman enc, value);
                 insertDyn (#dyn enc, name, value))
              else
                (pushPrefixInt (buf, 4, 0wx00, idx); pushString (buf, #useHuffman enc, value))
          | NONE =>
              if sens then
                (ByteBuf.pushByte (buf, 0wx10);
                 pushString (buf, #useHuffman enc, name);
                 pushString (buf, #useHuffman enc, value))
              else if entrySize (name, value) <= !(#maxSize (#dyn enc)) then
                (ByteBuf.pushByte (buf, 0wx40);
                 pushString (buf, #useHuffman enc, name);
                 pushString (buf, #useHuffman enc, value);
                 insertDyn (#dyn enc, name, value))
              else
                (ByteBuf.pushByte (buf, 0wx00);
                 pushString (buf, #useHuffman enc, name);
                 pushString (buf, #useHuffman enc, value))
        end) fields
    in ByteBuf.toVector buf end

  (* ---- Decoder ---- *)

  type decoder = {
    dyn : dyn_table,
    maxAllowedTableSize : int ref,
    limits : HttpLimits.limits
  }

  fun newDecoder (limits : HttpLimits.limits) : decoder = {
    dyn = newDyn (#maxHpackTableSize limits),
    maxAllowedTableSize = ref (#maxHpackTableSize limits),
    limits = limits
  }

  fun setDecoderMaxTableSize (dec : decoder, newMax : int) =
    let val cap = Int.min (Int.max (0, newMax), #maxHpackTableSize (#limits dec))
    in
      #maxAllowedTableSize dec := cap;
      if !(#maxSize (#dyn dec)) > cap then
        (#maxSize (#dyn dec) := cap; evictToFit (#dyn dec, cap))
      else ()
    end

  fun decodeString (v : Word8Vector.vector, off : int, maxOut : int) : string * int =
    if maxOut < 0 then
      HttpError.fail (HttpError.LimitExceeded, "HPACK-STR-LIMIT", "HPACK header byte cap exceeded")
    else if off >= Word8Vector.length v then
      HttpError.fail (HttpError.HpackError, "HPACK-STR-EOF", "truncated HPACK string")
    else
      let
        val isHuff = Word8.toInt (Word8Vector.sub (v, off)) >= 128
        val (len, p1) = decodePrefixInt (v, off, 7)
      in
        if p1 + len > Word8Vector.length v then
          HttpError.fail (HttpError.HpackError, "HPACK-STR-EOF", "HPACK string exceeds block")
        else if not isHuff andalso len > maxOut then
          HttpError.fail (HttpError.LimitExceeded, "HPACK-STR-LIMIT", "HPACK string exceeds header byte cap")
        else
          let
            val raw = Word8VectorSlice.vector (Word8VectorSlice.slice (v, p1, SOME len))
            val decoded = if isHuff then huffmanDecode {maxOut = maxOut} raw else raw
          in (Byte.bytesToString decoded, p1 + len) end
      end

  val maxSizeUpdatesPerBlock = 8

  fun decode (dec : decoder, block : Word8Vector.vector) : (string * string) list =
    let
      val total = Word8Vector.length block
      val maxCnt = #maxHeaderCount (#limits dec)
      val maxBytes = #maxHeaderBytes (#limits dec)
      fun lp (off, allowSizeUpd, sizeUpds, cnt, bytesAcc, acc) =
        if off >= total then List.rev acc
        else
          let
            val b = Word8.toInt (Word8Vector.sub (block, off))
            fun emitPair (k, v, nextOff) =
              let
                val nc = cnt + 1
                val nb = bytesAcc + String.size k + String.size v + 32
              in
                if nc > maxCnt orelse nb > maxBytes then
                  HttpError.fail (HttpError.LimitExceeded, "HPACK-HDR-LIMIT", "decoded HPACK headers exceed limit")
                else lp (nextOff, false, sizeUpds, nc, nb, (k, v) :: acc)
              end
            fun decodeLiteral (idx, p1, doInsert) =
              let
                val remForPair = maxBytes - bytesAcc - 32
                val () =
                  if cnt + 1 > maxCnt orelse remForPair < 0 then
                    HttpError.fail (HttpError.LimitExceeded, "HPACK-HDR-LIMIT", "decoded HPACK headers exceed limit")
                  else ()
                val (k, p2) =
                  if idx = 0 then decodeString (block, p1, remForPair)
                  else
                    let val kn = #1 (lookupIndex (#dyn dec, idx))
                    in
                      if String.size kn > remForPair then
                        HttpError.fail (HttpError.LimitExceeded, "HPACK-HDR-LIMIT", "decoded HPACK header name exceeds limit")
                      else (kn, p1)
                    end
                val (v, p3) = decodeString (block, p2, remForPair - String.size k)
                val () = if doInsert then insertDyn (#dyn dec, k, v) else ()
              in emitPair (k, v, p3) end
          in
            if b >= 128 then
              (* 1xxxxxxx: Indexed Header Field *)
              let
                val (idx, p1) = decodePrefixInt (block, off, 7)
                val (k, v) = lookupIndex (#dyn dec, idx)
              in emitPair (k, v, p1) end
            else if b >= 64 then
              (* 01xxxxxx: Literal Header Field with Incremental Indexing *)
              let val (idx, p1) = decodePrefixInt (block, off, 6)
              in decodeLiteral (idx, p1, true) end
            else if b >= 32 then
              (* 001xxxxx: Dynamic Table Size Update (ONLY allowed at start of header block!) *)
              if not allowSizeUpd then
                HttpError.fail (HttpError.HpackError, "HPACK-SIZE-POS", "HPACK dynamic table size update after header field")
              else if sizeUpds >= maxSizeUpdatesPerBlock then
                HttpError.fail (HttpError.HpackError, "HPACK-SIZE-FLOOD", "too many consecutive HPACK dynamic table size updates")
              else
                let val (newSz, p1) = decodePrefixInt (block, off, 5)
                in
                  if newSz > !(#maxAllowedTableSize dec) then
                    HttpError.fail (HttpError.HpackError, "HPACK-SIZE-MAX", "HPACK dynamic table size update exceeds SETTINGS_HEADER_TABLE_SIZE")
                  else
                    (#maxSize (#dyn dec) := newSz;
                     evictToFit (#dyn dec, newSz);
                     lp (p1, true, sizeUpds + 1, cnt, bytesAcc, acc))
                end
            else
              (* 0000xxxx (Without Indexing) or 0001xxxx (Never Indexed) *)
              let val (idx, p1) = decodePrefixInt (block, off, 4)
              in decodeLiteral (idx, p1, false) end
          end
    in lp (0, true, 0, 0, 0, []) end
end
