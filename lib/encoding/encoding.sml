(* Character encodings (docs/plans/lib/xml.md, M1; docs/plans/lib/lib-refactor1.md,
   D5 / C.3): streaming and whole-buffer byte codecs over lib/unicode. *)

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
    | MacRoman
    | Cp437
    | ShiftJis

  datatype error_mode = Strict | Replace

  datatype bom =
      BomUtf8
    | BomUtf16BE
    | BomUtf16LE
    | BomUtf32BE
    | BomUtf32LE

  exception EncodingError of {
    offset : int,
    scheme : scheme,
    message : string
  }

  val fffd = Utf8.encode Utf8.replacement

  fun fail (offset, scheme, message) =
    raise EncodingError {offset = offset, scheme = scheme, message = message}

  fun fromName s =
    case Ascii.toLower s of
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
    | "macintosh" => SOME MacRoman
    | "mac" => SOME MacRoman
    | "csmacintosh" => SOME MacRoman
    | "x-mac-roman" => SOME MacRoman
    | "macroman" => SOME MacRoman
    | "mac-roman" => SOME MacRoman
    | "ibm437" => SOME Cp437
    | "cp437" => SOME Cp437
    | "437" => SOME Cp437
    | "cspc8codepage437" => SOME Cp437
    | "dos-437" => SOME Cp437
    | "shift_jis" => SOME ShiftJis
    | "shift-jis" => SOME ShiftJis
    | "sjis" => SOME ShiftJis
    | "x-sjis" => SOME ShiftJis
    | "csshiftjis" => SOME ShiftJis
    | "ms_kanji" => SOME ShiftJis
    | "ms932" => SOME ShiftJis
    | "cp932" => SOME ShiftJis
    | "windows-31j" => SOME ShiftJis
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
    | MacRoman => "macintosh"
    | Cp437 => "IBM437"
    | ShiftJis => "Shift_JIS"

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

  (* Official Apple Mac OS Roman mapping for bytes 0x80..0xFF. *)
  val macRomanTable : int vector = Vector.fromList [
    0x00C4, 0x00C5, 0x00C7, 0x00C9, 0x00D1, 0x00D6, 0x00DC, 0x00E1,
    0x00E0, 0x00E2, 0x00E4, 0x00E3, 0x00E5, 0x00E7, 0x00E9, 0x00E8,
    0x00EA, 0x00EB, 0x00ED, 0x00EC, 0x00EE, 0x00EF, 0x00F1, 0x00F3,
    0x00F2, 0x00F4, 0x00F6, 0x00F5, 0x00FA, 0x00F9, 0x00FB, 0x00FC,
    0x2020, 0x00B0, 0x00A2, 0x00A3, 0x00A7, 0x2022, 0x00B6, 0x00DF,
    0x00AE, 0x00A9, 0x2122, 0x00B4, 0x00A8, 0x2260, 0x00C6, 0x00D8,
    0x221E, 0x00B1, 0x2264, 0x2265, 0x00A5, 0x00B5, 0x2202, 0x2211,
    0x220F, 0x03C0, 0x222B, 0x00AA, 0x00BA, 0x03A9, 0x00E6, 0x00F8,
    0x00BF, 0x00A1, 0x00AC, 0x221A, 0x0192, 0x2248, 0x2206, 0x00AB,
    0x00BB, 0x2026, 0x00A0, 0x00C0, 0x00C3, 0x00D5, 0x0152, 0x0153,
    0x2013, 0x2014, 0x201C, 0x201D, 0x2018, 0x2019, 0x00F7, 0x25CA,
    0x00FF, 0x0178, 0x2044, 0x20AC, 0x2039, 0x203A, 0xFB01, 0xFB02,
    0x2021, 0x00B7, 0x201A, 0x201E, 0x2030, 0x00C2, 0x00CA, 0x00C1,
    0x00CB, 0x00C8, 0x00CD, 0x00CE, 0x00CF, 0x00CC, 0x00D3, 0x00D4,
    0xF8FF, 0x00D2, 0x00DA, 0x00DB, 0x00D9, 0x0131, 0x02C6, 0x02DC,
    0x00AF, 0x02D8, 0x02D9, 0x02DA, 0x00B8, 0x02DD, 0x02DB, 0x02C7
  ]

  (* Official Unicode Consortium IBM PC Code Page 437 (CP437.TXT) mapping for 0x80..0xFF. *)
  val cp437Table : int vector = Vector.fromList [
    0x00C7, 0x00FC, 0x00E9, 0x00E2, 0x00E4, 0x00E0, 0x00E5, 0x00E7,
    0x00EA, 0x00EB, 0x00E8, 0x00EF, 0x00EE, 0x00EC, 0x00C4, 0x00C5,
    0x00C9, 0x00E6, 0x00C6, 0x00F4, 0x00F6, 0x00F2, 0x00FB, 0x00F9,
    0x00FF, 0x00D6, 0x00DC, 0x00A2, 0x00A3, 0x00A5, 0x20A7, 0x0192,
    0x00E1, 0x00ED, 0x00F3, 0x00FA, 0x00F1, 0x00D1, 0x00AA, 0x00BA,
    0x00BF, 0x2310, 0x00AC, 0x00BD, 0x00BC, 0x00A1, 0x00AB, 0x00BB,
    0x2591, 0x2592, 0x2593, 0x2502, 0x2524, 0x2561, 0x2562, 0x2556,
    0x2555, 0x2563, 0x2551, 0x2557, 0x255D, 0x255C, 0x255B, 0x2510,
    0x2514, 0x2534, 0x252C, 0x251C, 0x2500, 0x253C, 0x255E, 0x255F,
    0x255A, 0x2554, 0x2569, 0x2566, 0x2560, 0x2550, 0x256C, 0x2567,
    0x2568, 0x2564, 0x2565, 0x2559, 0x2558, 0x2552, 0x2553, 0x256B,
    0x256A, 0x2518, 0x250C, 0x2588, 0x2584, 0x258C, 0x2590, 0x2580,
    0x03B1, 0x00DF, 0x0393, 0x03C0, 0x03A3, 0x03C3, 0x00B5, 0x03C4,
    0x03A6, 0x0398, 0x03A9, 0x03B4, 0x221E, 0x03C6, 0x03B5, 0x2229,
    0x2261, 0x00B1, 0x2265, 0x2264, 0x2320, 0x2321, 0x00F7, 0x2248,
    0x00B0, 0x2219, 0x00B7, 0x221A, 0x207F, 0x00B2, 0x25A0, 0x00A0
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

  fun encodeMacRomanCp cp =
    if cp >= 0 andalso cp <= 0x7F then SOME cp
    else
      let
        fun scan i =
          if i >= 128 then NONE
          else if Vector.sub (macRomanTable, i) = cp then SOME (0x80 + i)
          else scan (i + 1)
      in
        scan 0
      end

  fun encodeCp437Cp cp =
    if cp >= 0 andalso cp <= 0x7F then SOME cp
    else
      let
        fun scan i =
          if i >= 128 then NONE
          else if Vector.sub (cp437Table, i) = cp then SOME (0x80 + i)
          else scan (i + 1)
      in
        scan 0
      end

  datatype state =
      StUtf8 of int list
    | StUtf16 of {be : bool option, pending : int list, high : int option}
    | StUtf32 of {be : bool option, pending : int list}
    | StSingle
    | StShiftJis of int option

  type decoder = {scheme : scheme, mode : error_mode, offset : int, state : state}

  fun decoderWith (s, mode) =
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
        | MacRoman => StSingle
        | Cp437 => StSingle
        | ShiftJis => StShiftJis NONE
    in
      {scheme = s, mode = mode, offset = 0, state = st}
    end

  fun decoder s = decoderWith (s, Strict)

  fun isCont b = b >= 0x80 andalso b <= 0xBF

  fun validSecondByte (b0, b1) =
    if b0 >= 0xC2 andalso b0 <= 0xDF then isCont b1
    else if b0 = 0xE0 then b1 >= 0xA0 andalso b1 <= 0xBF
    else if b0 = 0xED then b1 >= 0x80 andalso b1 <= 0x9F
    else if b0 >= 0xE1 andalso b0 <= 0xEF then isCont b1
    else if b0 = 0xF0 then b1 >= 0x90 andalso b1 <= 0xBF
    else if b0 = 0xF4 then b1 >= 0x80 andalso b1 <= 0x8F
    else if b0 >= 0xF1 andalso b0 <= 0xF3 then isCont b1
    else false

  fun validUtf8Prefix bytes =
    case bytes of
      [] => true
    | [b0] => Option.isSome (Utf8.leadWidth b0)
    | [b0, b1] => validSecondByte (b0, b1)
    | [b0, b1, b2] => validSecondByte (b0, b1) andalso isCont b2
    | [b0, b1, b2, b3] => validSecondByte (b0, b1) andalso isCont b2 andalso isCont b3
    | _ => false

  fun bytesToStr bs =
    String.implode (List.map Char.chr bs)

  fun decodeUtf8Chunk (mode, offset, pending, sl) =
    let
      val n = Word8VectorSlice.length sl

      fun feedPending (i, pend, acc) =
        case pend of
          [] => (i, acc, [])
        | b0 :: _ =>
            if i >= n then (i, acc, pend)
            else
              let
                val b = byteAt (sl, i)
                val next = pend @ [b]
                val need = case Utf8.leadWidth b0 of SOME k => k | NONE => 0
              in
                if validUtf8Prefix next then
                  if List.length next = need then
                    (i + 1, bytesToStr next :: acc, [])
                  else
                    feedPending (i + 1, next, acc)
                else
                  case mode of
                    Strict => fail (offset + i, Utf8, "ill-formed UTF-8 byte sequence")
                  | Replace => (i, fffd :: acc, [])
              end

      val (startIdx, initAcc, pendingOut) = feedPending (0, pending, [])

      fun sliceStr (a, b) =
        if b <= a then ""
        else Byte.unpackStringVec (Word8VectorSlice.subslice (sl, a, SOME (b - a)))

      fun flush (runStart, i, acc) =
        if i > runStart then sliceStr (runStart, i) :: acc else acc

      fun replaceAt (runStart, i, stepLen, acc) =
        let val acc' = fffd :: flush (runStart, i, acc)
        in scan (i + stepLen, i + stepLen, acc') end

      and scan (i, runStart, acc) =
        if i >= n then
          (String.concat (List.rev (flush (runStart, i, acc))), [])
        else
          let val b0 = byteAt (sl, i)
          in
            if b0 < 0x80 then
              scan (i + 1, runStart, acc)
            else
              case Utf8.leadWidth b0 of
                NONE =>
                  (case mode of
                     Strict => fail (offset + i, Utf8, "ill-formed UTF-8 lead byte")
                   | Replace => replaceAt (runStart, i, 1, acc))
              | SOME need =>
                  if i + 1 >= n then
                    (String.concat (List.rev (flush (runStart, i, acc))), [b0])
                  else
                    let val b1 = byteAt (sl, i + 1)
                    in
                      if not (validSecondByte (b0, b1)) then
                        case mode of
                          Strict => fail (offset + i, Utf8, "ill-formed UTF-8 byte sequence")
                        | Replace => replaceAt (runStart, i, 1, acc)
                      else if need = 2 then
                        scan (i + 2, runStart, acc)
                      else if i + 2 >= n then
                        (String.concat (List.rev (flush (runStart, i, acc))), [b0, b1])
                      else
                        let val b2 = byteAt (sl, i + 2)
                        in
                          if not (isCont b2) then
                            case mode of
                              Strict => fail (offset + i, Utf8, "ill-formed UTF-8 byte sequence")
                            | Replace => replaceAt (runStart, i, 2, acc)
                          else if need = 3 then
                            scan (i + 3, runStart, acc)
                          else if i + 3 >= n then
                            (String.concat (List.rev (flush (runStart, i, acc))), [b0, b1, b2])
                          else
                            let val b3 = byteAt (sl, i + 3)
                            in
                              if not (isCont b3) then
                                case mode of
                                  Strict => fail (offset + i, Utf8, "ill-formed UTF-8 byte sequence")
                                | Replace => replaceAt (runStart, i, 3, acc)
                              else
                                scan (i + 4, runStart, acc)
                            end
                        end
                    end
          end

      val (text, nextPending) =
        if startIdx >= n then (String.concat (List.rev initAcc), pendingOut)
        else scan (startIdx, startIdx, initAcc)
    in
      (text, {scheme = Utf8, mode = mode, offset = offset + n, state = StUtf8 nextPending})
    end

  fun decodeSingleChunk (scheme, mode, offset, sl) =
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
                    Ascii =>
                      (case mode of
                         Strict => fail (offset + i, Ascii, "non-ASCII byte in US-ASCII stream")
                       | Replace => Utf8.replacement)
                  | Iso8859_1 => b
                  | Iso8859_15 => decodeIso8859_15Byte b
                  | Windows1252 =>
                      if b >= 0x80 andalso b <= 0x9F then
                        let val mapped = Vector.sub (cp1252Table, b - 0x80)
                        in
                          if mapped < 0 then
                            case mode of
                              Strict => fail (offset + i, Windows1252, "undefined byte in Windows-1252")
                            | Replace => Utf8.replacement
                          else mapped
                        end
                      else b
                  | MacRoman => Vector.sub (macRomanTable, b - 0x80)
                  | Cp437 => Vector.sub (cp437Table, b - 0x80)
                  | _ => b
                val acc = if i > runStart then sliceStr (runStart, i) :: acc else acc
              in
                loop (i + 1, i + 1, Utf8.encode cp :: acc)
              end
          end
    in
      (loop (0, 0, []), {scheme = scheme, mode = mode, offset = offset + n, state = StSingle})
    end

  fun decodeUtf16Unit (scheme, mode, errOffset, u, high, acc) =
    if u >= 0xD800 andalso u <= 0xDBFF then
      case high of
        NONE => (SOME u, acc)
      | SOME _ =>
          (case mode of
             Strict => fail (errOffset, scheme, "unpaired UTF-16 high surrogate")
           | Replace => (SOME u, fffd :: acc))
    else if u >= 0xDC00 andalso u <= 0xDFFF then
      case high of
        SOME hi =>
          let val cp = 0x10000 + (hi - 0xD800) * 0x400 + (u - 0xDC00)
          in (NONE, Utf8.encode cp :: acc) end
      | NONE =>
          (case mode of
             Strict => fail (errOffset, scheme, "unpaired UTF-16 low surrogate")
           | Replace => (NONE, fffd :: acc))
    else
      case high of
        SOME _ =>
          (case mode of
             Strict => fail (errOffset, scheme, "unpaired UTF-16 high surrogate")
           | Replace => (NONE, Utf8.encode u :: fffd :: acc))
      | NONE => (NONE, Utf8.encode u :: acc)

  fun decodeUtf16Chunk (scheme, mode, offset, beOpt, pending, highOpt, sl) =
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
            val errOff = offset + (k - plen)
            val (high', acc') = decodeUtf16Unit (scheme, mode, errOff, u, high, acc)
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
      (text, {scheme = scheme, mode = mode, offset = offset + n,
              state = StUtf16 {be = nextBe, pending = nextPending, high = nextHigh}})
    end

  fun decodeUtf32Chunk (scheme, mode, offset, beOpt, pending, sl) =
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
            val errOff = offset + (k - plen)
          in
            if hi0 <> 0 orelse hi1 > 0x10 then
              case mode of
                Strict => fail (errOff, scheme, "UTF-32 code point above 0x10FFFF")
              | Replace => step (k + 4, be, fffd :: acc)
            else
              let val cp = hi1 * 65536 + lo2 * 256 + lo3
              in
                if not (Utf8.isScalar cp) then
                  case mode of
                    Strict => fail (errOff, scheme, "UTF-32 surrogate code point")
                  | Replace => step (k + 4, be, fffd :: acc)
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
      (text, {scheme = scheme, mode = mode, offset = offset + n,
              state = StUtf32 {be = nextBe, pending = nextPending}})
    end

  fun decodeShiftJisChunk (mode, offset, leadOpt0, sl) =
    let
      val n = Word8VectorSlice.length sl
      fun loop (i, leadOpt, acc) =
        if i >= n then
          (String.concat (List.rev acc),
           {scheme = ShiftJis, mode = mode, offset = offset + n, state = StShiftJis leadOpt})
        else
          let val b = byteAt (sl, i)
          in
            case leadOpt of
              SOME lead =>
                let
                  val validTrail = (b >= 0x40 andalso b <= 0x7E) orelse (b >= 0x80 andalso b <= 0xFC)
                in
                  if validTrail then
                    let
                      val trailOff = if b < 0x7F then 0x40 else 0x41
                      val leadOff = if lead < 0xA0 then 0x81 else 0xC1
                      val ptr = (lead - leadOff) * 188 + (b - trailOff)
                    in
                      case ShiftJisData.decodePointer ptr of
                        SOME cp => loop (i + 1, NONE, Utf8.encode cp :: acc)
                      | NONE =>
                          (case mode of
                             Strict => fail (offset + i - 1, ShiftJis, "unmapped Shift_JIS 2-byte sequence")
                           | Replace =>
                               if b <= 0x7F then loop (i, NONE, fffd :: acc)
                               else loop (i + 1, NONE, fffd :: acc))
                    end
                  else
                    case mode of
                      Strict => fail (offset + i - 1, ShiftJis, "invalid Shift_JIS trail byte")
                    | Replace =>
                        if b <= 0x7F then loop (i, NONE, fffd :: acc)
                        else loop (i + 1, NONE, fffd :: acc)
                end
            | NONE =>
                if b <= 0x7F then
                  loop (i + 1, NONE, String.str (Char.chr b) :: acc)
                else if b >= 0xA1 andalso b <= 0xDF then
                  loop (i + 1, NONE, Utf8.encode (0xFF61 - 0xA1 + b) :: acc)
                else if (b >= 0x81 andalso b <= 0x9F) orelse (b >= 0xE0 andalso b <= 0xFC) then
                  loop (i + 1, SOME b, acc)
                else
                  case mode of
                    Strict => fail (offset + i, ShiftJis, "invalid Shift_JIS lead byte")
                  | Replace => loop (i + 1, NONE, fffd :: acc)
          end
    in
      loop (0, leadOpt0, [])
    end

  fun decodeChunk ({scheme, mode, offset, state}, sl) =
    if Word8VectorSlice.length sl = 0 then
      ("", {scheme = scheme, mode = mode, offset = offset, state = state})
    else
      case state of
        StUtf8 pending => decodeUtf8Chunk (mode, offset, pending, sl)
      | StUtf16 {be, pending, high} => decodeUtf16Chunk (scheme, mode, offset, be, pending, high, sl)
      | StUtf32 {be, pending} => decodeUtf32Chunk (scheme, mode, offset, be, pending, sl)
      | StSingle => decodeSingleChunk (scheme, mode, offset, sl)
      | StShiftJis leadOpt => decodeShiftJisChunk (mode, offset, leadOpt, sl)

  fun finishDecode ({scheme, mode, offset, state} : decoder) =
    case state of
      StUtf8 [] => ""
    | StUtf8 _ =>
        (case mode of
           Strict => fail (offset, scheme, "truncated UTF-8 sequence at end of stream")
         | Replace => fffd)
    | StUtf16 {pending = [], high = NONE, ...} => ""
    | StUtf16 {pending, high, ...} =>
        (case mode of
           Strict =>
             (case pending of
                _ :: _ => fail (offset, scheme, "truncated UTF-16 code unit at end of stream")
              | [] => fail (offset, scheme, "unpaired UTF-16 high surrogate at end of stream"))
         | Replace =>
             (case (high, pending) of
                (SOME _, _ :: _) => fffd ^ fffd
              | (SOME _, []) => fffd
              | (NONE, _ :: _) => fffd
              | (NONE, []) => ""))
    | StUtf32 {pending = [], ...} => ""
    | StUtf32 {pending = _ :: _, ...} =>
        (case mode of
           Strict => fail (offset, scheme, "truncated UTF-32 code unit at end of stream")
         | Replace => fffd)
    | StSingle => ""
    | StShiftJis NONE => ""
    | StShiftJis (SOME _) =>
        (case mode of
           Strict => fail (offset, scheme, "truncated Shift_JIS 2-byte sequence at end of stream")
         | Replace => fffd)

  fun decodeBytesWith (s, mode, bytes) =
    let
      val (chunk, d) = decodeChunk (decoderWith (s, mode), Word8VectorSlice.full bytes)
      val tail = finishDecode d
    in
      if tail = "" then chunk else chunk ^ tail
    end

  fun decodeBytes (s, bytes) = decodeBytesWith (s, Strict, bytes)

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
                | NONE => fail (i, Utf8, "ill-formed UTF-8 string")
          in
            check 0
          end
      | _ =>
          let
            fun loop (i, acc) =
              if i >= n then Word8Vector.fromList (List.rev acc)
              else
                case Utf8.decode (text, i) of
                  NONE => fail (i, s, "ill-formed UTF-8 input string")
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
                            else fail (i, Ascii, "code point cannot be encoded in US-ASCII")
                        | Iso8859_1 =>
                            if cp <= 0xFF then w cp :: acc
                            else fail (i, Iso8859_1, "code point cannot be encoded in ISO-8859-1")
                        | Iso8859_15 =>
                            (case encodeIso8859_15Cp cp of
                               SOME b => w b :: acc
                             | NONE => fail (i, Iso8859_15, "code point cannot be encoded in ISO-8859-15"))
                        | Windows1252 =>
                            (case encodeCp1252Cp cp of
                               SOME b => w b :: acc
                             | NONE => fail (i, Windows1252, "code point cannot be encoded in Windows-1252"))
                        | MacRoman =>
                            (case encodeMacRomanCp cp of
                               SOME b => w b :: acc
                             | NONE => fail (i, MacRoman, "code point cannot be encoded in MacRoman"))
                        | Cp437 =>
                            (case encodeCp437Cp cp of
                               SOME b => w b :: acc
                             | NONE => fail (i, Cp437, "code point cannot be encoded in CP437"))
                        | ShiftJis =>
                            if cp <= 0x7F then w cp :: acc
                            else if cp >= 0xFF61 andalso cp <= 0xFF9F then w (cp - 0xFF61 + 0xA1) :: acc
                            else
                              (case ShiftJisData.encodeCp cp of
                                 SOME (b0, b1) => w b1 :: w b0 :: acc
                               | NONE => fail (i, ShiftJis, "code point cannot be encoded in Shift_JIS"))
                        | Utf8 => acc
                    in
                      loop (i + len, acc')
                    end
          in
            loop (0, initAcc ())
          end
    end
end
