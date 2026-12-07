(* Character encodings (docs/plans/lib/xml.md, M1): streaming and whole-buffer
   byte codecs over lib/unicode. *)

(* Implements: ENCODING *)
structure Encoding :> ENCODING =
struct
  datatype scheme =
      Utf8
    | Utf16
    | Utf16BE
    | Utf16LE
    | Utf32
    | Utf32BE
    | Utf32LE
    | Ascii
    | Iso8859_1
    | Iso8859_15
    | Windows1252

  datatype bom =
      BomUtf8
    | BomUtf16BE
    | BomUtf16LE
    | BomUtf32BE
    | BomUtf32LE

  exception EncodingError of {
    offset : IntInf.int,
    scheme : scheme,
    message : string
  }

  val zeroInf = IntInf.fromInt 0
  fun addInf (a, n) = IntInf.+ (a, IntInf.fromInt n)

  fun fail (offset, scheme, message) =
    raise EncodingError {offset = offset, scheme = scheme, message = message}

  fun lowerAscii s =
    CharVector.map (fn c => if c >= #"A" andalso c <= #"Z" then Char.chr (Char.ord c + 32) else c) s

  fun fromName s =
    case lowerAscii s of
      "utf-8" => SOME Utf8
    | "utf8" => SOME Utf8
    | "unicode-1-1-utf-8" => SOME Utf8
    | "utf-16" => SOME Utf16
    | "utf16" => SOME Utf16
    | "utf-16be" => SOME Utf16BE
    | "unicodefffe" => SOME Utf16BE
    | "utf-16le" => SOME Utf16LE
    | "unicodelittle" => SOME Utf16LE
    | "utf-32" => SOME Utf32
    | "utf32" => SOME Utf32
    | "ucs-4" => SOME Utf32
    | "iso-10646-ucs-4" => SOME Utf32
    | "utf-32be" => SOME Utf32BE
    | "utf-32le" => SOME Utf32LE
    | "us-ascii" => SOME Ascii
    | "ascii" => SOME Ascii
    | "us" => SOME Ascii
    | "ansi_x3.4-1968" => SOME Ascii
    | "iso-ir-6" => SOME Ascii
    | "iso646-us" => SOME Ascii
    | "cp367" => SOME Ascii
    | "ibm367" => SOME Ascii
    | "iso-8859-1" => SOME Iso8859_1
    | "iso_8859-1" => SOME Iso8859_1
    | "iso_8859-1:1987" => SOME Iso8859_1
    | "iso-ir-100" => SOME Iso8859_1
    | "latin1" => SOME Iso8859_1
    | "l1" => SOME Iso8859_1
    | "ibm819" => SOME Iso8859_1
    | "cp819" => SOME Iso8859_1
    | "csisolatin1" => SOME Iso8859_1
    | "iso-8859-15" => SOME Iso8859_15
    | "iso_8859-15" => SOME Iso8859_15
    | "latin9" => SOME Iso8859_15
    | "latin-9" => SOME Iso8859_15
    | "l9" => SOME Iso8859_15
    | "windows-1252" => SOME Windows1252
    | "cp1252" => SOME Windows1252
    | _ => NONE

  fun name s =
    case s of
      Utf8 => "UTF-8"
    | Utf16 => "UTF-16"
    | Utf16BE => "UTF-16BE"
    | Utf16LE => "UTF-16LE"
    | Utf32 => "UTF-32"
    | Utf32BE => "UTF-32BE"
    | Utf32LE => "UTF-32LE"
    | Ascii => "US-ASCII"
    | Iso8859_1 => "ISO-8859-1"
    | Iso8859_15 => "ISO-8859-15"
    | Windows1252 => "windows-1252"

  fun byteAt (sl, i) = Word8.toInt (Word8VectorSlice.sub (sl, i))

  fun sniffBom sl =
    let
      val n = Word8VectorSlice.length sl
    in
      if n >= 4 andalso byteAt (sl, 0) = 0x00 andalso byteAt (sl, 1) = 0x00
         andalso byteAt (sl, 2) = 0xFE andalso byteAt (sl, 3) = 0xFF
      then SOME (BomUtf32BE, 4)
      else if n >= 4 andalso byteAt (sl, 0) = 0xFF andalso byteAt (sl, 1) = 0xFE
              andalso byteAt (sl, 2) = 0x00 andalso byteAt (sl, 3) = 0x00
      then SOME (BomUtf32LE, 4)
      else if n >= 3 andalso byteAt (sl, 0) = 0xEF andalso byteAt (sl, 1) = 0xBB
              andalso byteAt (sl, 2) = 0xBF
      then SOME (BomUtf8, 3)
      else if n >= 2 andalso byteAt (sl, 0) = 0xFE andalso byteAt (sl, 1) = 0xFF
      then SOME (BomUtf16BE, 2)
      else if n >= 2 andalso byteAt (sl, 0) = 0xFF andalso byteAt (sl, 1) = 0xFE
      then SOME (BomUtf16LE, 2)
      else NONE
    end

  (* Windows-1252 mapping for bytes 0x80..0x9F; ~1 means undefined. *)
  val cp1252Table : int vector = Vector.fromList [
    0x20AC, ~1,     0x201A, 0x0192, 0x201E, 0x2026, 0x2020, 0x2021,
    0x02C6, 0x2030, 0x0160, 0x2039, 0x0152, ~1,     0x017D, ~1,
    ~1,     0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2013, 0x2014,
    0x02DC, 0x2122, 0x0161, 0x203A, 0x0153, ~1,     0x017E, 0x0178
  ]

  fun decodeIso8859_15Byte b =
    case b of
      0xA4 => 0x20AC
    | 0xA6 => 0x0160
    | 0xA8 => 0x0161
    | 0xB4 => 0x017D
    | 0xB8 => 0x017E
    | 0xBC => 0x0152
    | 0xBD => 0x0153
    | 0xBE => 0x0178
    | _ => b

  fun encodeIso8859_15Cp cp =
    case cp of
      0x20AC => SOME 0xA4
    | 0x0160 => SOME 0xA6
    | 0x0161 => SOME 0xA8
    | 0x017D => SOME 0xB4
    | 0x017E => SOME 0xB8
    | 0x0152 => SOME 0xBC
    | 0x0153 => SOME 0xBD
    | 0x0178 => SOME 0xBE
    | _ =>
        if cp >= 0 andalso cp <= 0xFF
           andalso cp <> 0xA4 andalso cp <> 0xA6 andalso cp <> 0xA8
           andalso cp <> 0xB4 andalso cp <> 0xB8 andalso cp <> 0xBC
           andalso cp <> 0xBD andalso cp <> 0xBE
        then SOME cp
        else NONE

  fun encodeCp1252Cp cp =
    if cp >= 0 andalso cp <= 0x7F then SOME cp
    else if cp >= 0xA0 andalso cp <= 0xFF then SOME cp
    else
      let
        fun scan i =
          if i >= 32 then NONE
          else if Vector.sub (cp1252Table, i) = cp then SOME (0x80 + i)
          else scan (i + 1)
      in
        scan 0
      end

  datatype state =
      StUtf8 of int list
    | StUtf16 of {be : bool option, pending : int list, high : int option}
    | StUtf32 of {be : bool option, pending : int list}
    | StSingle

  type decoder = {scheme : scheme, offset : IntInf.int, state : state}

  fun decoder s =
    let
      val st =
        case s of
          Utf8 => StUtf8 []
        | Utf16 => StUtf16 {be = NONE, pending = [], high = NONE}
        | Utf16BE => StUtf16 {be = SOME true, pending = [], high = NONE}
        | Utf16LE => StUtf16 {be = SOME false, pending = [], high = NONE}
        | Utf32 => StUtf32 {be = NONE, pending = []}
        | Utf32BE => StUtf32 {be = SOME true, pending = []}
        | Utf32LE => StUtf32 {be = SOME false, pending = []}
        | Ascii => StSingle
        | Iso8859_1 => StSingle
        | Iso8859_15 => StSingle
        | Windows1252 => StSingle
    in
      {scheme = s, offset = zeroInf, state = st}
    end

  fun utf8LeadLen b =
    if b < 0x80 then 1
    else if b >= 0xC2 andalso b <= 0xDF then 2
    else if b >= 0xE0 andalso b <= 0xEF then 3
    else if b >= 0xF0 andalso b <= 0xF4 then 4
    else 0

  fun isCont b = b >= 0x80 andalso b <= 0xBF

  fun validUtf8Prefix bytes =
    case bytes of
      [] => true
    | [b0] => utf8LeadLen b0 > 0
    | [b0, b1] =>
        if b0 >= 0xC2 andalso b0 <= 0xDF then isCont b1
        else if b0 = 0xE0 then b1 >= 0xA0 andalso b1 <= 0xBF
        else if b0 = 0xED then b1 >= 0x80 andalso b1 <= 0x9F
        else if b0 >= 0xE1 andalso b0 <= 0xEF then isCont b1
        else if b0 = 0xF0 then b1 >= 0x90 andalso b1 <= 0xBF
        else if b0 = 0xF4 then b1 >= 0x80 andalso b1 <= 0x8F
        else if b0 >= 0xF1 andalso b0 <= 0xF3 then isCont b1
        else false
    | [b0, b1, b2] =>
        validUtf8Prefix [b0, b1] andalso isCont b2
    | [b0, b1, b2, b3] =>
        validUtf8Prefix [b0, b1, b2] andalso isCont b3
    | _ => false

  fun bytesToStr bs =
    String.implode (List.map Char.chr bs)

  fun decodeUtf8Chunk (offset, pending, sl) =
    let
      val n = Word8VectorSlice.length sl
      val (startIdx, initAcc, pendingOut) =
        case pending of
          [] => (0, [], [])
        | b0 :: _ =>
            let
              val need = utf8LeadLen b0
              val have = List.length pending
              val take = Int.min (need - have, n)
              fun grab (k, acc) =
                if k >= take then List.rev acc
                else grab (k + 1, byteAt (sl, k) :: acc)
              val combined = pending @ grab (0, [])
            in
              if not (validUtf8Prefix combined) then
                fail (offset, Utf8, "ill-formed UTF-8 byte sequence")
              else if List.length combined < need then
                (n, [], combined)
              else
                (take, [bytesToStr combined], [])
            end

      fun sliceStr (a, b) =
        if b <= a then ""
        else Byte.unpackStringVec (Word8VectorSlice.subslice (sl, a, SOME (b - a)))

      fun scan (i, runStart, acc) =
        if i >= n then
          let val acc = if i > runStart then sliceStr (runStart, i) :: acc else acc
          in (String.concat (List.rev acc), []) end
        else
          let val b0 = byteAt (sl, i)
          in
            if b0 < 0x80 then
              scan (i + 1, runStart, acc)
            else
              let val need = utf8LeadLen b0
              in
                if need = 0 then
                  fail (addInf (offset, i), Utf8, "ill-formed UTF-8 lead byte")
                else if i + need <= n then
                  let
                    val bs =
                      case need of
                        2 => [b0, byteAt (sl, i + 1)]
                      | 3 => [b0, byteAt (sl, i + 1), byteAt (sl, i + 2)]
                      | _ => [b0, byteAt (sl, i + 1), byteAt (sl, i + 2), byteAt (sl, i + 3)]
                  in
                    if validUtf8Prefix bs then
                      scan (i + need, runStart, acc)
                    else
                      fail (addInf (offset, i), Utf8, "ill-formed UTF-8 byte sequence")
                  end
                else
                  let
                    fun grab (k, bs) =
                      if k >= n then List.rev bs
                      else grab (k + 1, byteAt (sl, k) :: bs)
                    val rem = grab (i, [])
                  in
                    if validUtf8Prefix rem then
                      let val acc = if i > runStart then sliceStr (runStart, i) :: acc else acc
                      in (String.concat (List.rev acc), rem) end
                    else
                      fail (addInf (offset, i), Utf8, "ill-formed UTF-8 byte sequence")
                  end
              end
          end

      val (text, nextPending) =
        if startIdx >= n then (String.concat (List.rev initAcc), pendingOut)
        else
          let val (restText, rem) = scan (startIdx, startIdx, initAcc)
          in (restText, rem) end
    in
      (text, {scheme = Utf8, offset = addInf (offset, n), state = StUtf8 nextPending})
    end

  fun decodeSingleChunk (scheme, offset, sl) =
    let
      val n = Word8VectorSlice.length sl
      fun sliceStr (a, b) =
        if b <= a then ""
        else Byte.unpackStringVec (Word8VectorSlice.subslice (sl, a, SOME (b - a)))

      fun loop (i, runStart, acc) =
        if i >= n then
          let val acc = if i > runStart then sliceStr (runStart, i) :: acc else acc
          in String.concat (List.rev acc) end
        else
          let val b = byteAt (sl, i)
          in
            if b < 0x80 then
              loop (i + 1, runStart, acc)
            else
              let
                val cp =
                  case scheme of
                    Ascii => fail (addInf (offset, i), Ascii, "non-ASCII byte in US-ASCII stream")
                  | Iso8859_1 => b
                  | Iso8859_15 => decodeIso8859_15Byte b
                  | Windows1252 =>
                      if b >= 0x80 andalso b <= 0x9F then
                        let val mapped = Vector.sub (cp1252Table, b - 0x80)
                        in
                          if mapped < 0 then
                            fail (addInf (offset, i), Windows1252, "undefined byte in Windows-1252")
                          else mapped
                        end
                      else b
                  | _ => b
                val acc = if i > runStart then sliceStr (runStart, i) :: acc else acc
              in
                loop (i + 1, i + 1, Utf8.encode cp :: acc)
              end
          end
    in
      (loop (0, 0, []), {scheme = scheme, offset = addInf (offset, n), state = StSingle})
    end

  fun decodeUtf16Unit (scheme, errOffset, u, high, acc) =
    if u >= 0xD800 andalso u <= 0xDBFF then
      case high of
        NONE => (SOME u, acc)
      | SOME _ => fail (errOffset, scheme, "unpaired UTF-16 high surrogate")
    else if u >= 0xDC00 andalso u <= 0xDFFF then
      case high of
        SOME hi =>
          let val cp = 0x10000 + (hi - 0xD800) * 0x400 + (u - 0xDC00)
          in (NONE, Utf8.encode cp :: acc) end
      | NONE => fail (errOffset, scheme, "unpaired UTF-16 low surrogate")
    else
      case high of
        SOME _ => fail (errOffset, scheme, "unpaired UTF-16 high surrogate")
      | NONE => (NONE, Utf8.encode u :: acc)

  fun decodeUtf16Chunk (scheme, offset, beOpt, pending, highOpt, sl) =
    let
      val n = Word8VectorSlice.length sl
      val total = List.length pending + n
      fun getByte k =
        let val plen = List.length pending
        in if k < plen then List.nth (pending, k) else byteAt (sl, k - plen) end
      val plen = List.length pending

      val (beOpt, startK) =
        case beOpt of
          SOME b => (SOME b, 0)
        | NONE =>
            if total < 2 then (NONE, 0)
            else
              let val b0 = getByte 0 val b1 = getByte 1
              in
                if b0 = 0xFE andalso b1 = 0xFF then (SOME true, 2)
                else if b0 = 0xFF andalso b1 = 0xFE then (SOME false, 2)
                else (SOME true, 0)
              end

      fun step (k, be, high, acc) =
        if k + 2 > total then
          let
            val rem = if k < total then [getByte k] else []
          in
            (String.concat (List.rev acc), SOME be, rem, high)
          end
        else
          let
            val b0 = getByte k
            val b1 = getByte (k + 1)
            val u = if be then b0 * 256 + b1 else b1 * 256 + b0
            val errOff = IntInf.+ (offset, IntInf.fromInt (k - plen))
            val (high', acc') = decodeUtf16Unit (scheme, errOff, u, high, acc)
          in
            step (k + 2, be, high', acc')
          end

      val (text, nextBe, nextPending, nextHigh) =
        case beOpt of
          NONE =>
            let
              fun grab (k, acc) = if k >= total then List.rev acc else grab (k + 1, getByte k :: acc)
            in
              ("", NONE, grab (0, []), highOpt)
            end
        | SOME be => step (startK, be, highOpt, [])
    in
      (text, {scheme = scheme, offset = addInf (offset, n),
              state = StUtf16 {be = nextBe, pending = nextPending, high = nextHigh}})
    end

  fun decodeUtf32Chunk (scheme, offset, beOpt, pending, sl) =
    let
      val n = Word8VectorSlice.length sl
      val plen = List.length pending
      val total = plen + n
      fun getByte k =
        if k < plen then List.nth (pending, k) else byteAt (sl, k - plen)

      val (beOpt, startK) =
        case beOpt of
          SOME b => (SOME b, 0)
        | NONE =>
            if total < 4 then (NONE, 0)
            else
              let val b0 = getByte 0 val b1 = getByte 1 val b2 = getByte 2 val b3 = getByte 3
              in
                if b0 = 0x00 andalso b1 = 0x00 andalso b2 = 0xFE andalso b3 = 0xFF then (SOME true, 4)
                else if b0 = 0xFF andalso b1 = 0xFE andalso b2 = 0x00 andalso b3 = 0x00 then (SOME false, 4)
                else (SOME true, 0)
              end

      fun step (k, be, acc) =
        if k + 4 > total then
          let
            fun grab (j, bs) = if j >= total then List.rev bs else grab (j + 1, getByte j :: bs)
          in
            (String.concat (List.rev acc), SOME be, grab (k, []))
          end
        else
          let
            val b0 = getByte k
            val b1 = getByte (k + 1)
            val b2 = getByte (k + 2)
            val b3 = getByte (k + 3)
            val (hi0, hi1, lo2, lo3) = if be then (b0, b1, b2, b3) else (b3, b2, b1, b0)
            val errOff = IntInf.+ (offset, IntInf.fromInt (k - plen))
          in
            if hi0 <> 0 orelse hi1 > 0x10 then
              fail (errOff, scheme, "UTF-32 code point above 0x10FFFF")
            else
              let val cp = hi1 * 65536 + lo2 * 256 + lo3
              in
                if not (Utf8.isScalar cp) then
                  fail (errOff, scheme, "UTF-32 surrogate code point")
                else
                  step (k + 4, be, Utf8.encode cp :: acc)
              end
          end

      val (text, nextBe, nextPending) =
        case beOpt of
          NONE =>
            let
              fun grab (k, acc) = if k >= total then List.rev acc else grab (k + 1, getByte k :: acc)
            in
              ("", NONE, grab (0, []))
            end
        | SOME be => step (startK, be, [])
    in
      (text, {scheme = scheme, offset = addInf (offset, n),
              state = StUtf32 {be = nextBe, pending = nextPending}})
    end

  fun decodeChunk ({scheme, offset, state}, sl) =
    if Word8VectorSlice.length sl = 0 then
      ("", {scheme = scheme, offset = offset, state = state})
    else
      case state of
        StUtf8 pending => decodeUtf8Chunk (offset, pending, sl)
      | StUtf16 {be, pending, high} => decodeUtf16Chunk (scheme, offset, be, pending, high, sl)
      | StUtf32 {be, pending} => decodeUtf32Chunk (scheme, offset, be, pending, sl)
      | StSingle => decodeSingleChunk (scheme, offset, sl)

  fun finishDecode ({scheme, offset, state} : decoder) =
    case state of
      StUtf8 [] => ""
    | StUtf8 _ => fail (offset, scheme, "truncated UTF-8 sequence at end of stream")
    | StUtf16 {pending = [], high = NONE, ...} => ""
    | StUtf16 {pending = _ :: _, ...} => fail (offset, scheme, "truncated UTF-16 code unit at end of stream")
    | StUtf16 {high = SOME _, ...} => fail (offset, scheme, "unpaired UTF-16 high surrogate at end of stream")
    | StUtf32 {pending = [], ...} => ""
    | StUtf32 {pending = _ :: _, ...} => fail (offset, scheme, "truncated UTF-32 code unit at end of stream")
    | StSingle => ""

  fun decodeBytes (s, bytes) =
    let
      val (chunk, d) = decodeChunk (decoder s, Word8VectorSlice.full bytes)
      val tail = finishDecode d
    in
      if tail = "" then chunk else chunk ^ tail
    end

  fun encodeString (s, text) =
    let
      val n = size text
      fun w b = Word8.fromInt b
      fun emitUtf16 (be, cp, acc) =
        let
          fun push16 (u, acc) =
            let val hi = w (u div 256) val lo = w (u mod 256)
            in if be then lo :: hi :: acc else hi :: lo :: acc end
        in
          if cp <= 0xFFFF then push16 (cp, acc)
          else
            let
              val v = cp - 0x10000
              val hi = 0xD800 + (v div 0x400)
              val lo = 0xDC00 + (v mod 0x400)
            in
              push16 (lo, push16 (hi, acc))
            end
        end

      fun emitUtf32 (be, cp, acc) =
        let
          val b0 = w 0
          val b1 = w (cp div 65536)
          val b2 = w ((cp div 256) mod 256)
          val b3 = w (cp mod 256)
        in
          if be then b3 :: b2 :: b1 :: b0 :: acc
          else b0 :: b1 :: b2 :: b3 :: acc
        end

      fun initAcc () =
        case s of
          Utf16 => [w 0xFF, w 0xFE]
        | Utf32 => [w 0xFF, w 0xFE, w 0x00, w 0x00]
        | _ => []
    in
      case s of
        Utf8 =>
          let
            fun check i =
              if i >= n then Byte.stringToBytes text
              else
                case Utf8.decode (text, i) of
                  SOME (_, len) => check (i + len)
                | NONE => fail (IntInf.fromInt i, Utf8, "ill-formed UTF-8 string")
          in
            check 0
          end
      | _ =>
          let
            fun loop (i, acc) =
              if i >= n then Word8Vector.fromList (List.rev acc)
              else
                case Utf8.decode (text, i) of
                  NONE => fail (IntInf.fromInt i, s, "ill-formed UTF-8 input string")
                | SOME (cp, len) =>
                    let
                      val acc' =
                        case s of
                          Utf16 => emitUtf16 (true, cp, acc)
                        | Utf16BE => emitUtf16 (true, cp, acc)
                        | Utf16LE => emitUtf16 (false, cp, acc)
                        | Utf32 => emitUtf32 (true, cp, acc)
                        | Utf32BE => emitUtf32 (true, cp, acc)
                        | Utf32LE => emitUtf32 (false, cp, acc)
                        | Ascii =>
                            if cp <= 0x7F then w cp :: acc
                            else fail (IntInf.fromInt i, Ascii, "code point cannot be encoded in US-ASCII")
                        | Iso8859_1 =>
                            if cp <= 0xFF then w cp :: acc
                            else fail (IntInf.fromInt i, Iso8859_1, "code point cannot be encoded in ISO-8859-1")
                        | Iso8859_15 =>
                            (case encodeIso8859_15Cp cp of
                               SOME b => w b :: acc
                             | NONE => fail (IntInf.fromInt i, Iso8859_15, "code point cannot be encoded in ISO-8859-15"))
                        | Windows1252 =>
                            (case encodeCp1252Cp cp of
                               SOME b => w b :: acc
                             | NONE => fail (IntInf.fromInt i, Windows1252, "code point cannot be encoded in Windows-1252"))
                        | Utf8 => acc
                    in
                      loop (i + len, acc')
                    end
          in
            loop (0, initAcc ())
          end
    end
end
