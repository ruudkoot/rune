(* Unified internal encoding tables, alias lookup, and streaming byte codecs.
   Not exported in library.build.
   Area: Text and terminals *)
structure EncodingCore =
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
    | Ibm866
    | Iso8859_2
    | Iso8859_3
    | Iso8859_4
    | Iso8859_5
    | Iso8859_6
    | Iso8859_7
    | Iso8859_8
    | Iso8859_8I
    | Iso8859_10
    | Iso8859_13
    | Iso8859_14
    | Iso8859_16
    | Koi8R
    | Koi8U
    | Macintosh
    | Windows874
    | Windows1250
    | Windows1251
    | Windows1253
    | Windows1254
    | Windows1255
    | Windows1256
    | Windows1257
    | Windows1258
    | XMacCyrillic
    | Gbk
    | Gb18030
    | Big5
    | EucJp
    | Iso2022Jp
    | EucKr
    | Replacement
    | XUserDefined

  datatype error_mode = Strict | Replace
  datatype encode_error_mode = EncodeFatal | EncodeHtmlNumeric

  datatype bom =
      BomUtf8
    | BomUtf16BE
    | BomUtf16LE
    | BomUtf32BE
    | BomUtf32LE

  exception CoreError of {
    offset : int,
    scheme : scheme,
    message : string
  }

  fun fail (offset, s, message) =
    raise CoreError {offset = offset, scheme = s, message = message}

  fun name Utf8 = "UTF-8"
    | name Utf16 = "UTF-16"
    | name Utf16BE = "UTF-16BE"
    | name Utf16LE = "UTF-16LE"
    | name Utf32 = "UTF-32"
    | name Utf32BE = "UTF-32BE"
    | name Utf32LE = "UTF-32LE"
    | name Ascii = "US-ASCII"
    | name Iso8859_1 = "ISO-8859-1"
    | name Iso8859_15 = "ISO-8859-15"
    | name Windows1252 = "windows-1252"
    | name MacRoman = "macintosh"
    | name Cp437 = "IBM437"
    | name ShiftJis = "Shift_JIS"
    | name Ibm866 = "IBM866"
    | name Iso8859_2 = "ISO-8859-2"
    | name Iso8859_3 = "ISO-8859-3"
    | name Iso8859_4 = "ISO-8859-4"
    | name Iso8859_5 = "ISO-8859-5"
    | name Iso8859_6 = "ISO-8859-6"
    | name Iso8859_7 = "ISO-8859-7"
    | name Iso8859_8 = "ISO-8859-8"
    | name Iso8859_8I = "ISO-8859-8-I"
    | name Iso8859_10 = "ISO-8859-10"
    | name Iso8859_13 = "ISO-8859-13"
    | name Iso8859_14 = "ISO-8859-14"
    | name Iso8859_16 = "ISO-8859-16"
    | name Koi8R = "KOI8-R"
    | name Koi8U = "KOI8-U"
    | name Macintosh = "macintosh"
    | name Windows874 = "windows-874"
    | name Windows1250 = "windows-1250"
    | name Windows1251 = "windows-1251"
    | name Windows1253 = "windows-1253"
    | name Windows1254 = "windows-1254"
    | name Windows1255 = "windows-1255"
    | name Windows1256 = "windows-1256"
    | name Windows1257 = "windows-1257"
    | name Windows1258 = "windows-1258"
    | name XMacCyrillic = "x-mac-cyrillic"
    | name Gbk = "GBK"
    | name Gb18030 = "gb18030"
    | name Big5 = "Big5"
    | name EucJp = "EUC-JP"
    | name Iso2022Jp = "ISO-2022-JP"
    | name EucKr = "EUC-KR"
    | name Replacement = "replacement"
    | name XUserDefined = "x-user-defined"

  fun isAsciiCompatible Utf16 = false
    | isAsciiCompatible Utf16BE = false
    | isAsciiCompatible Utf16LE = false
    | isAsciiCompatible Utf32 = false
    | isAsciiCompatible Utf32BE = false
    | isAsciiCompatible Utf32LE = false
    | isAsciiCompatible Iso2022Jp = false
    | isAsciiCompatible Replacement = false
    | isAsciiCompatible _ = true

  fun isAsciiWs (c : char) =
    let val ord = Char.ord c
    in ord = 9 orelse ord = 10 orelse ord = 12 orelse ord = 13 orelse ord = 32 end

  fun trimAndLower (s : string) =
    let
      val n = size s
      fun findStart i =
        if i >= n then n
        else if isAsciiWs (String.sub (s, i)) then findStart (i + 1)
        else i
      fun findEnd i =
        if i < 0 then 0
        else if isAsciiWs (String.sub (s, i)) then findEnd (i - 1)
        else i + 1
      val startIdx = findStart 0
      val endIdx = findEnd (n - 1)
    in
      if startIdx >= endIdx then ""
      else Ascii.toLower (String.substring (s, startIdx, endIdx - startIdx))
    end

  fun lookupWhatwgLabel (label : string) : scheme option =
    case label of
      "866" => SOME Ibm866
    | "ansi_x3.4-1968" => SOME Windows1252
    | "arabic" => SOME Iso8859_6
    | "ascii" => SOME Windows1252
    | "asmo-708" => SOME Iso8859_6
    | "big5" => SOME Big5
    | "big5-hkscs" => SOME Big5
    | "chinese" => SOME Gbk
    | "cn-big5" => SOME Big5
    | "cp1250" => SOME Windows1250
    | "cp1251" => SOME Windows1251
    | "cp1252" => SOME Windows1252
    | "cp1253" => SOME Windows1253
    | "cp1254" => SOME Windows1254
    | "cp1255" => SOME Windows1255
    | "cp1256" => SOME Windows1256
    | "cp1257" => SOME Windows1257
    | "cp1258" => SOME Windows1258
    | "cp819" => SOME Windows1252
    | "cp866" => SOME Ibm866
    | "csbig5" => SOME Big5
    | "cseuckr" => SOME EucKr
    | "cseucpkdfmtjapanese" => SOME EucJp
    | "csgb2312" => SOME Gbk
    | "csibm866" => SOME Ibm866
    | "csiso2022jp" => SOME Iso2022Jp
    | "csiso2022kr" => SOME Replacement
    | "csiso58gb231280" => SOME Gbk
    | "csiso88596e" => SOME Iso8859_6
    | "csiso88596i" => SOME Iso8859_6
    | "csiso88598e" => SOME Iso8859_8
    | "csiso88598i" => SOME Iso8859_8I
    | "csisolatin1" => SOME Windows1252
    | "csisolatin2" => SOME Iso8859_2
    | "csisolatin3" => SOME Iso8859_3
    | "csisolatin4" => SOME Iso8859_4
    | "csisolatin5" => SOME Windows1254
    | "csisolatin6" => SOME Iso8859_10
    | "csisolatin9" => SOME Iso8859_15
    | "csisolatinarabic" => SOME Iso8859_6
    | "csisolatincyrillic" => SOME Iso8859_5
    | "csisolatingreek" => SOME Iso8859_7
    | "csisolatinhebrew" => SOME Iso8859_8
    | "cskoi8r" => SOME Koi8R
    | "csksc56011987" => SOME EucKr
    | "csmacintosh" => SOME Macintosh
    | "csshiftjis" => SOME ShiftJis
    | "csunicode" => SOME Utf16LE
    | "cyrillic" => SOME Iso8859_5
    | "dos-874" => SOME Windows874
    | "ecma-114" => SOME Iso8859_6
    | "ecma-118" => SOME Iso8859_7
    | "elot_928" => SOME Iso8859_7
    | "euc-jp" => SOME EucJp
    | "euc-kr" => SOME EucKr
    | "gb18030" => SOME Gb18030
    | "gb2312" => SOME Gbk
    | "gb_2312" => SOME Gbk
    | "gb_2312-80" => SOME Gbk
    | "gbk" => SOME Gbk
    | "greek" => SOME Iso8859_7
    | "greek8" => SOME Iso8859_7
    | "hebrew" => SOME Iso8859_8
    | "hz-gb-2312" => SOME Replacement
    | "ibm819" => SOME Windows1252
    | "ibm866" => SOME Ibm866
    | "iso-10646-ucs-2" => SOME Utf16LE
    | "iso-2022-cn" => SOME Replacement
    | "iso-2022-cn-ext" => SOME Replacement
    | "iso-2022-jp" => SOME Iso2022Jp
    | "iso-2022-kr" => SOME Replacement
    | "iso-8859-1" => SOME Windows1252
    | "iso-8859-10" => SOME Iso8859_10
    | "iso-8859-11" => SOME Windows874
    | "iso-8859-13" => SOME Iso8859_13
    | "iso-8859-14" => SOME Iso8859_14
    | "iso-8859-15" => SOME Iso8859_15
    | "iso-8859-16" => SOME Iso8859_16
    | "iso-8859-2" => SOME Iso8859_2
    | "iso-8859-3" => SOME Iso8859_3
    | "iso-8859-4" => SOME Iso8859_4
    | "iso-8859-5" => SOME Iso8859_5
    | "iso-8859-6" => SOME Iso8859_6
    | "iso-8859-6-e" => SOME Iso8859_6
    | "iso-8859-6-i" => SOME Iso8859_6
    | "iso-8859-7" => SOME Iso8859_7
    | "iso-8859-8" => SOME Iso8859_8
    | "iso-8859-8-e" => SOME Iso8859_8
    | "iso-8859-8-i" => SOME Iso8859_8I
    | "iso-8859-9" => SOME Windows1254
    | "iso-ir-100" => SOME Windows1252
    | "iso-ir-101" => SOME Iso8859_2
    | "iso-ir-109" => SOME Iso8859_3
    | "iso-ir-110" => SOME Iso8859_4
    | "iso-ir-126" => SOME Iso8859_7
    | "iso-ir-127" => SOME Iso8859_6
    | "iso-ir-138" => SOME Iso8859_8
    | "iso-ir-144" => SOME Iso8859_5
    | "iso-ir-148" => SOME Windows1254
    | "iso-ir-149" => SOME EucKr
    | "iso-ir-157" => SOME Iso8859_10
    | "iso-ir-58" => SOME Gbk
    | "iso8859-1" => SOME Windows1252
    | "iso8859-10" => SOME Iso8859_10
    | "iso8859-11" => SOME Windows874
    | "iso8859-13" => SOME Iso8859_13
    | "iso8859-14" => SOME Iso8859_14
    | "iso8859-15" => SOME Iso8859_15
    | "iso8859-2" => SOME Iso8859_2
    | "iso8859-3" => SOME Iso8859_3
    | "iso8859-4" => SOME Iso8859_4
    | "iso8859-5" => SOME Iso8859_5
    | "iso8859-6" => SOME Iso8859_6
    | "iso8859-7" => SOME Iso8859_7
    | "iso8859-8" => SOME Iso8859_8
    | "iso8859-9" => SOME Windows1254
    | "iso88591" => SOME Windows1252
    | "iso885910" => SOME Iso8859_10
    | "iso885911" => SOME Windows874
    | "iso885913" => SOME Iso8859_13
    | "iso885914" => SOME Iso8859_14
    | "iso885915" => SOME Iso8859_15
    | "iso88592" => SOME Iso8859_2
    | "iso88593" => SOME Iso8859_3
    | "iso88594" => SOME Iso8859_4
    | "iso88595" => SOME Iso8859_5
    | "iso88596" => SOME Iso8859_6
    | "iso88597" => SOME Iso8859_7
    | "iso88598" => SOME Iso8859_8
    | "iso88599" => SOME Windows1254
    | "iso_8859-1" => SOME Windows1252
    | "iso_8859-15" => SOME Iso8859_15
    | "iso_8859-1:1987" => SOME Windows1252
    | "iso_8859-2" => SOME Iso8859_2
    | "iso_8859-2:1987" => SOME Iso8859_2
    | "iso_8859-3" => SOME Iso8859_3
    | "iso_8859-3:1988" => SOME Iso8859_3
    | "iso_8859-4" => SOME Iso8859_4
    | "iso_8859-4:1988" => SOME Iso8859_4
    | "iso_8859-5" => SOME Iso8859_5
    | "iso_8859-5:1988" => SOME Iso8859_5
    | "iso_8859-6" => SOME Iso8859_6
    | "iso_8859-6:1987" => SOME Iso8859_6
    | "iso_8859-7" => SOME Iso8859_7
    | "iso_8859-7:1987" => SOME Iso8859_7
    | "iso_8859-8" => SOME Iso8859_8
    | "iso_8859-8:1988" => SOME Iso8859_8
    | "iso_8859-9" => SOME Windows1254
    | "iso_8859-9:1989" => SOME Windows1254
    | "koi" => SOME Koi8R
    | "koi8" => SOME Koi8R
    | "koi8-r" => SOME Koi8R
    | "koi8-ru" => SOME Koi8U
    | "koi8-u" => SOME Koi8U
    | "koi8_r" => SOME Koi8R
    | "korean" => SOME EucKr
    | "ks_c_5601-1987" => SOME EucKr
    | "ks_c_5601-1989" => SOME EucKr
    | "ksc5601" => SOME EucKr
    | "ksc_5601" => SOME EucKr
    | "l1" => SOME Windows1252
    | "l2" => SOME Iso8859_2
    | "l3" => SOME Iso8859_3
    | "l4" => SOME Iso8859_4
    | "l5" => SOME Windows1254
    | "l6" => SOME Iso8859_10
    | "l9" => SOME Iso8859_15
    | "latin1" => SOME Windows1252
    | "latin2" => SOME Iso8859_2
    | "latin3" => SOME Iso8859_3
    | "latin4" => SOME Iso8859_4
    | "latin5" => SOME Windows1254
    | "latin6" => SOME Iso8859_10
    | "logical" => SOME Iso8859_8I
    | "mac" => SOME Macintosh
    | "macintosh" => SOME Macintosh
    | "ms932" => SOME ShiftJis
    | "ms_kanji" => SOME ShiftJis
    | "replacement" => SOME Replacement
    | "shift-jis" => SOME ShiftJis
    | "shift_jis" => SOME ShiftJis
    | "sjis" => SOME ShiftJis
    | "sun_eu_greek" => SOME Iso8859_7
    | "tis-620" => SOME Windows874
    | "ucs-2" => SOME Utf16LE
    | "unicode" => SOME Utf16LE
    | "unicode-1-1-utf-8" => SOME Utf8
    | "unicode11utf8" => SOME Utf8
    | "unicode20utf8" => SOME Utf8
    | "unicodefeff" => SOME Utf16LE
    | "unicodefffe" => SOME Utf16BE
    | "us-ascii" => SOME Windows1252
    | "utf-16" => SOME Utf16LE
    | "utf-16be" => SOME Utf16BE
    | "utf-16le" => SOME Utf16LE
    | "utf-8" => SOME Utf8
    | "utf8" => SOME Utf8
    | "visual" => SOME Iso8859_8
    | "windows-1250" => SOME Windows1250
    | "windows-1251" => SOME Windows1251
    | "windows-1252" => SOME Windows1252
    | "windows-1253" => SOME Windows1253
    | "windows-1254" => SOME Windows1254
    | "windows-1255" => SOME Windows1255
    | "windows-1256" => SOME Windows1256
    | "windows-1257" => SOME Windows1257
    | "windows-1258" => SOME Windows1258
    | "windows-31j" => SOME ShiftJis
    | "windows-874" => SOME Windows874
    | "windows-949" => SOME EucKr
    | "x-cp1250" => SOME Windows1250
    | "x-cp1251" => SOME Windows1251
    | "x-cp1252" => SOME Windows1252
    | "x-cp1253" => SOME Windows1253
    | "x-cp1254" => SOME Windows1254
    | "x-cp1255" => SOME Windows1255
    | "x-cp1256" => SOME Windows1256
    | "x-cp1257" => SOME Windows1257
    | "x-cp1258" => SOME Windows1258
    | "x-euc-jp" => SOME EucJp
    | "x-gbk" => SOME Gbk
    | "x-mac-cyrillic" => SOME XMacCyrillic
    | "x-mac-roman" => SOME Macintosh
    | "x-mac-ukrainian" => SOME XMacCyrillic
    | "x-sjis" => SOME ShiftJis
    | "x-unicode20utf8" => SOME Utf8
    | "x-user-defined" => SOME XUserDefined
    | "x-x-big5" => SOME Big5
    | _ => NONE

  fun fromWhatwgLabel (rawLabel : string) : scheme option =
    lookupWhatwgLabel (trimAndLower rawLabel)

  fun fromName (s : string) : scheme option =
    let val lower = Ascii.toLower s
    in
      case lower of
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
      | _ =>
          (case lookupWhatwgLabel lower of
             SOME Windows1252 => NONE
           | SOME Utf16LE => NONE
           | SOME Macintosh => NONE
           | other => other)
    end

  fun byteAt (sl, i) = Word8.toInt (Word8VectorSlice.sub (sl, i))

  fun sniffBom (sl : Word8VectorSlice.slice) : (bom * int) option =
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

  fun bomBytes BomUtf8 = Word8Vector.fromList [0wxEF, 0wxBB, 0wxBF]
    | bomBytes BomUtf16BE = Word8Vector.fromList [0wxFE, 0wxFF]
    | bomBytes BomUtf16LE = Word8Vector.fromList [0wxFF, 0wxFE]
    | bomBytes BomUtf32BE = Word8Vector.fromList [0wx00, 0wx00, 0wxFE, 0wxFF]
    | bomBytes BomUtf32LE = Word8Vector.fromList [0wxFF, 0wxFE, 0wx00, 0wx00]

  fun bomToScheme BomUtf8 = Utf8
    | bomToScheme BomUtf16BE = Utf16BE
    | bomToScheme BomUtf16LE = Utf16LE
    | bomToScheme BomUtf32BE = Utf32BE
    | bomToScheme BomUtf32LE = Utf32LE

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

  (* Single-byte table lookup for the 28 WHATWG single-byte schemes *)
  fun singleTableOpt Ibm866 = SOME WhatwgSingleByteData.ibm866
    | singleTableOpt Iso8859_2 = SOME WhatwgSingleByteData.iso8859_2
    | singleTableOpt Iso8859_3 = SOME WhatwgSingleByteData.iso8859_3
    | singleTableOpt Iso8859_4 = SOME WhatwgSingleByteData.iso8859_4
    | singleTableOpt Iso8859_5 = SOME WhatwgSingleByteData.iso8859_5
    | singleTableOpt Iso8859_6 = SOME WhatwgSingleByteData.iso8859_6
    | singleTableOpt Iso8859_7 = SOME WhatwgSingleByteData.iso8859_7
    | singleTableOpt Iso8859_8 = SOME WhatwgSingleByteData.iso8859_8
    | singleTableOpt Iso8859_8I = SOME WhatwgSingleByteData.iso8859_8
    | singleTableOpt Iso8859_10 = SOME WhatwgSingleByteData.iso8859_10
    | singleTableOpt Iso8859_13 = SOME WhatwgSingleByteData.iso8859_13
    | singleTableOpt Iso8859_14 = SOME WhatwgSingleByteData.iso8859_14
    | singleTableOpt Iso8859_15 = SOME WhatwgSingleByteData.iso8859_15
    | singleTableOpt Iso8859_16 = SOME WhatwgSingleByteData.iso8859_16
    | singleTableOpt Koi8R = SOME WhatwgSingleByteData.koi8_r
    | singleTableOpt Koi8U = SOME WhatwgSingleByteData.koi8_u
    | singleTableOpt Macintosh = SOME WhatwgSingleByteData.macintosh
    | singleTableOpt Windows874 = SOME WhatwgSingleByteData.windows874
    | singleTableOpt Windows1250 = SOME WhatwgSingleByteData.windows1250
    | singleTableOpt Windows1251 = SOME WhatwgSingleByteData.windows1251
    | singleTableOpt Windows1252 = SOME WhatwgSingleByteData.windows1252
    | singleTableOpt Windows1253 = SOME WhatwgSingleByteData.windows1253
    | singleTableOpt Windows1254 = SOME WhatwgSingleByteData.windows1254
    | singleTableOpt Windows1255 = SOME WhatwgSingleByteData.windows1255
    | singleTableOpt Windows1256 = SOME WhatwgSingleByteData.windows1256
    | singleTableOpt Windows1257 = SOME WhatwgSingleByteData.windows1257
    | singleTableOpt Windows1258 = SOME WhatwgSingleByteData.windows1258
    | singleTableOpt XMacCyrillic = SOME WhatwgSingleByteData.x_mac_cyrillic
    | singleTableOpt _ = NONE

  (* Internal decoder state *)
  datatype utf8_state =
      U8_INIT
    | U8_MORE of int * int * int * int

  datatype utf16_state =
      U16_STATE of Word8.word option * int option

  datatype utf32_state =
      U32_0
    | U32_1 of int
    | U32_2 of int * int
    | U32_3 of int * int * int

  datatype gb_state =
      GB_INIT
    | GB_LEAD of int
    | GB_4BYTE_2 of int * int
    | GB_4BYTE_3 of int * int * int

  datatype eucjp_state =
      EUCJP_INIT
    | EUCJP_KANA
    | EUCJP_LEAD of int
    | EUCJP_0212_1
    | EUCJP_0212_2 of int

  datatype iso_out_state =
      ISO_OUT_ASCII
    | ISO_OUT_ROMAN
    | ISO_OUT_KATAKANA
    | ISO_OUT_LEAD

  datatype iso_dec_state =
      ISO_DEC_ASCII
    | ISO_DEC_ROMAN
    | ISO_DEC_KATAKANA
    | ISO_DEC_LEAD
    | ISO_DEC_TRAIL of int
    | ISO_DEC_ESC_START
    | ISO_DEC_ESC of int

  datatype iso_state =
      ISO_STATE of iso_dec_state * iso_out_state * bool

  datatype iso_enc_state =
      ISO_ENC_ASCII
    | ISO_ENC_ROMAN
    | ISO_ENC_JIS0208

  fun isoOutToDec ISO_OUT_ASCII = ISO_DEC_ASCII
    | isoOutToDec ISO_OUT_ROMAN = ISO_DEC_ROMAN
    | isoOutToDec ISO_OUT_KATAKANA = ISO_DEC_KATAKANA
    | isoOutToDec ISO_OUT_LEAD = ISO_DEC_LEAD

  datatype codec_state =
      STATE_UTF8 of utf8_state
    | STATE_UTF16_BOM of int option
    | STATE_UTF16 of bool * utf16_state
    | STATE_UTF32_BOM of int list
    | STATE_UTF32 of bool * utf32_state
    | STATE_ASCII
    | STATE_LATIN1
    | STATE_MAC_ROMAN
    | STATE_CP437
    | STATE_SINGLE of string
    | STATE_XUSER
    | STATE_REPLACE of bool
    | STATE_GB of gb_state
    | STATE_BIG5 of int option
    | STATE_SJIS of int option
    | STATE_EUCJP of eucjp_state
    | STATE_EUCKR of int option
    | STATE_ISO2022JP of iso_state

  type decoder = {
    enc : scheme,
    mode : error_mode,
    offset : int,
    st : codec_state
  }

  val fffd = "\239\191\189"

  fun initialState Utf8 = STATE_UTF8 U8_INIT
    | initialState Utf16 = STATE_UTF16_BOM NONE
    | initialState Utf16BE = STATE_UTF16 (true, U16_STATE (NONE, NONE))
    | initialState Utf16LE = STATE_UTF16 (false, U16_STATE (NONE, NONE))
    | initialState Utf32 = STATE_UTF32_BOM []
    | initialState Utf32BE = STATE_UTF32 (true, U32_0)
    | initialState Utf32LE = STATE_UTF32 (false, U32_0)
    | initialState Ascii = STATE_ASCII
    | initialState Iso8859_1 = STATE_LATIN1
    | initialState MacRoman = STATE_MAC_ROMAN
    | initialState Cp437 = STATE_CP437
    | initialState XUserDefined = STATE_XUSER
    | initialState Replacement = STATE_REPLACE false
    | initialState Gbk = STATE_GB GB_INIT
    | initialState Gb18030 = STATE_GB GB_INIT
    | initialState Big5 = STATE_BIG5 NONE
    | initialState ShiftJis = STATE_SJIS NONE
    | initialState EucJp = STATE_EUCJP EUCJP_INIT
    | initialState EucKr = STATE_EUCKR NONE
    | initialState Iso2022Jp = STATE_ISO2022JP (ISO_STATE (ISO_DEC_ASCII, ISO_OUT_ASCII, false))
    | initialState enc =
        (case singleTableOpt enc of
           SOME tbl => STATE_SINGLE tbl
         | NONE => STATE_ASCII)

  fun decoderWith (enc : scheme, mode : error_mode) : decoder = {
    enc = enc,
    mode = mode,
    offset = 0,
    st = initialState enc
  }

  fun decoder enc = decoderWith (enc, Strict)

  fun decodeChunk (dec : decoder, slice : Word8VectorSlice.slice) : string * decoder =
    let
      val enc = #enc dec
      val mode = #mode dec
      val len = Word8VectorSlice.length slice
    in
      if len = 0 then ("", dec)
      else
        case #st dec of
          STATE_REPLACE true =>
            ("", {enc = enc, mode = mode, offset = #offset dec + len, st = STATE_REPLACE true})
        | STATE_REPLACE false =>
            (case mode of
               Strict => fail (#offset dec, enc, "replacement encoding")
             | Replace =>
                 (fffd, {enc = enc, mode = mode, offset = #offset dec + len, st = STATE_REPLACE true}))
        | _ =>
        let
          val curOffset = ref (#offset dec)
          val bufArr = ref (CharArray.array (len, #"\000"))
          val bufLen = ref 0

          fun growTo (need : int) : unit =
            let
              val cur = !bufArr
              val curCap = CharArray.length cur
              val maxCap = CharArray.maxLen
              val doubled = if curCap >= maxCap div 2 then maxCap else curCap * 2
              val newCap = Int.max (need, doubled)
              val next = CharArray.array (newCap, #"\000")
              val () = CharArraySlice.copy {
                src = CharArraySlice.slice (cur, 0, SOME (!bufLen)),
                dst = next,
                di = 0
              }
            in
              bufArr := next
            end

          fun pushChar (ch : char) : unit =
            let
              val pos = !bufLen
              val arr0 = !bufArr
            in
              if pos < CharArray.length arr0 then
                (CharArray.update (arr0, pos, ch); bufLen := pos + 1)
              else
                let val () = growTo (pos + 1)
                in CharArray.update (!bufArr, pos, ch); bufLen := pos + 1 end
            end

          fun pushCodePoint (cp : int) : unit =
            if cp <= 0x7F then
              pushChar (Char.chr cp)
            else if cp <= 0x7FF then
              let
                val pos = !bufLen
                val need = pos + 2
                val () = if need > CharArray.length (!bufArr) then growTo need else ()
                val arr = !bufArr
              in
                CharArray.update (arr, pos, Char.chr (0xC0 + cp div 64));
                CharArray.update (arr, pos + 1, Char.chr (0x80 + cp mod 64));
                bufLen := need
              end
            else if cp <= 0xFFFF then
              let
                val pos = !bufLen
                val need = pos + 3
                val () = if need > CharArray.length (!bufArr) then growTo need else ()
                val arr = !bufArr
              in
                CharArray.update (arr, pos, Char.chr (0xE0 + cp div 4096));
                CharArray.update (arr, pos + 1, Char.chr (0x80 + (cp div 64) mod 64));
                CharArray.update (arr, pos + 2, Char.chr (0x80 + cp mod 64));
                bufLen := need
              end
            else
              let
                val pos = !bufLen
                val need = pos + 4
                val () = if need > CharArray.length (!bufArr) then growTo need else ()
                val arr = !bufArr
              in
                CharArray.update (arr, pos, Char.chr (0xF0 + cp div 262144));
                CharArray.update (arr, pos + 1, Char.chr (0x80 + (cp div 4096) mod 64));
                CharArray.update (arr, pos + 2, Char.chr (0x80 + (cp div 64) mod 64));
                CharArray.update (arr, pos + 3, Char.chr (0x80 + cp mod 64));
                bufLen := need
              end

          fun emitErr (msg : string) : unit =
            case mode of
              Strict => fail (!curOffset, enc, msg)
            | Replace => pushCodePoint 0xFFFD

          fun stepByte (b : int, st : codec_state) : codec_state =
            case st of
              STATE_UTF8 u8st =>
                (case u8st of
                   U8_INIT =>
                     if b <= 0x7F then
                       (pushChar (Char.chr b); STATE_UTF8 U8_INIT)
                     else if b >= 0xC2 andalso b <= 0xDF then
                       STATE_UTF8 (U8_MORE (1, 0x80, 0xBF, b mod 0x20))
                     else if b >= 0xE0 andalso b <= 0xEF then
                       let
                         val lo = if b = 0xE0 then 0xA0 else 0x80
                         val hi = if b = 0xED then 0x9F else 0xBF
                       in
                         STATE_UTF8 (U8_MORE (2, lo, hi, b mod 0x10))
                       end
                     else if b >= 0xF0 andalso b <= 0xF4 then
                       let
                         val lo = if b = 0xF0 then 0x90 else 0x80
                         val hi = if b = 0xF4 then 0x8F else 0xBF
                       in
                         STATE_UTF8 (U8_MORE (3, lo, hi, b mod 0x08))
                       end
                     else
                       (emitErr "invalid UTF-8 lead byte"; STATE_UTF8 U8_INIT)
                 | U8_MORE (needed, lo, hi, cp) =>
                     if b >= lo andalso b <= hi then
                       let
                         val cp' = cp * 64 + (b mod 64)
                       in
                         if needed = 1 then
                           (pushCodePoint cp'; STATE_UTF8 U8_INIT)
                         else
                           STATE_UTF8 (U8_MORE (needed - 1, 0x80, 0xBF, cp'))
                       end
                     else
                       (emitErr "invalid UTF-8 continuation byte";
                        stepByte (b, STATE_UTF8 U8_INIT)))

            | STATE_ASCII =>
                if b <= 0x7F then (pushChar (Char.chr b); st)
                else (emitErr "non-ASCII byte in US-ASCII"; st)

            | STATE_LATIN1 =>
                if b <= 0x7F then (pushChar (Char.chr b); st)
                else (pushCodePoint b; st)

            | STATE_MAC_ROMAN =>
                if b <= 0x7F then
                  (pushChar (Char.chr b); st)
                else
                  let
                    val cp =
                      if b = 0xBD then 0x03A9
                      else if b = 0xDB then 0x20AC
                      else if b = 0xF0 then 0xF8FF
                      else
                        (case WhatwgSingleByteData.lookup (WhatwgSingleByteData.macintosh, b) of
                           SOME c => c
                         | NONE => 0xFFFD)
                  in
                    pushCodePoint cp; st
                  end

            | STATE_CP437 =>
                if b <= 0x7F then
                  (pushChar (Char.chr b); st)
                else
                  (pushCodePoint (Vector.sub (cp437Table, b - 0x80)); st)

            | STATE_SINGLE table =>
                if b <= 0x7F then
                  (pushChar (Char.chr b); st)
                else
                  (case WhatwgSingleByteData.lookup (table, b) of
                     SOME cp => (pushCodePoint cp; st)
                   | NONE => (emitErr "unmapped byte in single-byte encoding"; st))

            | STATE_XUSER =>
                if b <= 0x7F then
                  (pushChar (Char.chr b); st)
                else
                  (pushCodePoint (0xF700 + b); st)

            | STATE_REPLACE hasSeen =>
                if not hasSeen then
                  (emitErr "replacement encoding"; STATE_REPLACE true)
                else
                  st

            | STATE_UTF16_BOM bOpt =>
                (case bOpt of
                   NONE => STATE_UTF16_BOM (SOME b)
                 | SOME b0 =>
                     if b0 = 0xFE andalso b = 0xFF then
                       STATE_UTF16 (true, U16_STATE (NONE, NONE))
                     else if b0 = 0xFF andalso b = 0xFE then
                       STATE_UTF16 (false, U16_STATE (NONE, NONE))
                     else
                       stepByte (b, STATE_UTF16 (true, U16_STATE (SOME (Word8.fromInt b0), NONE))))

            | STATE_UTF16 (isBE, U16_STATE (pendingByteOpt, pendingSurrOpt)) =>
                (case pendingByteOpt of
                   NONE =>
                     STATE_UTF16 (isBE, U16_STATE (SOME (Word8.fromInt b), pendingSurrOpt))
                 | SOME b1 =>
                     let
                       val (lo, hi) =
                         if isBE then (b, Word8.toInt b1)
                         else (Word8.toInt b1, b)
                       val w = lo + hi * 256
                     in
                       case pendingSurrOpt of
                         NONE =>
                           if w >= 0xD800 andalso w <= 0xDBFF then
                             STATE_UTF16 (isBE, U16_STATE (NONE, SOME w))
                           else if w >= 0xDC00 andalso w <= 0xDFFF then
                             (emitErr "lone low surrogate in UTF-16";
                              STATE_UTF16 (isBE, U16_STATE (NONE, NONE)))
                           else
                             (pushCodePoint w; STATE_UTF16 (isBE, U16_STATE (NONE, NONE)))
                       | SOME high =>
                           if w >= 0xDC00 andalso w <= 0xDFFF then
                             let
                               val cp = 0x10000 + (high - 0xD800) * 0x400 + (w - 0xDC00)
                             in
                               pushCodePoint cp;
                               STATE_UTF16 (isBE, U16_STATE (NONE, NONE))
                             end
                           else
                             let
                               val () = emitErr "unpaired high surrogate in UTF-16"
                             in
                               if w >= 0xD800 andalso w <= 0xDBFF then
                                 STATE_UTF16 (isBE, U16_STATE (NONE, SOME w))
                               else
                                 (pushCodePoint w; STATE_UTF16 (isBE, U16_STATE (NONE, NONE)))
                             end
                     end)

            | STATE_UTF32_BOM buf =>
                (case buf of
                   [b2, b1, b0] =>
                     if b0 = 0x00 andalso b1 = 0x00 andalso b2 = 0xFE andalso b = 0xFF then
                       STATE_UTF32 (true, U32_0)
                     else if b0 = 0xFF andalso b1 = 0xFE andalso b2 = 0x00 andalso b = 0x00 then
                       STATE_UTF32 (false, U32_0)
                     else
                       stepByte (b, STATE_UTF32 (true, U32_3 (b0, b1, b2)))
                 | _ => STATE_UTF32_BOM (b :: buf))

            | STATE_UTF32 (isBE, u32st) =>
                (case u32st of
                   U32_0 => STATE_UTF32 (isBE, U32_1 b)
                 | U32_1 b0 => STATE_UTF32 (isBE, U32_2 (b0, b))
                 | U32_2 (b0, b1) => STATE_UTF32 (isBE, U32_3 (b0, b1, b))
                 | U32_3 (b0, b1, b2) =>
                     let
                       val (hi0, hi1, lo1, lo0) =
                         if isBE then (b0, b1, b2, b) else (b, b2, b1, b0)
                     in
                       if hi0 <> 0 then
                         (emitErr "UTF-32 code point above 0x10FFFF"; STATE_UTF32 (isBE, U32_0))
                       else
                         let
                           val cp = hi1 * 65536 + lo1 * 256 + lo0
                         in
                           if cp > 0x10FFFF then
                             (emitErr "UTF-32 code point above 0x10FFFF"; STATE_UTF32 (isBE, U32_0))
                           else if cp >= 0xD800 andalso cp <= 0xDFFF then
                             (emitErr "surrogate code point in UTF-32"; STATE_UTF32 (isBE, U32_0))
                           else
                             (pushCodePoint cp; STATE_UTF32 (isBE, U32_0))
                         end
                     end)

            | STATE_GB gbst =>
                (case gbst of
                   GB_INIT =>
                     if b <= 0x7F then
                       (pushChar (Char.chr b); STATE_GB GB_INIT)
                     else if b = 0x80 then
                       (pushCodePoint 0x20AC; STATE_GB GB_INIT)
                     else if b >= 0x81 andalso b <= 0xFE then
                       STATE_GB (GB_LEAD b)
                     else
                       (emitErr "invalid GB lead byte"; STATE_GB GB_INIT)
                 | GB_LEAD b1 =>
                     if b >= 0x30 andalso b <= 0x39 then
                       STATE_GB (GB_4BYTE_2 (b1, b))
                     else if (b >= 0x40 andalso b <= 0x7E) orelse (b >= 0x80 andalso b <= 0xFE) then
                       let
                         val trailOffset = if b < 0x7F then 0x40 else 0x41
                         val ptr = (b1 - 0x81) * 190 + (b - trailOffset)
                         val cp = WhatwgCjkData.gb18030_2byteLookup ptr
                       in
                         if cp <> 0 then
                           (pushCodePoint cp; STATE_GB GB_INIT)
                         else
                           (emitErr "unassigned GB pointer";
                            if b <= 0x7F then stepByte (b, STATE_GB GB_INIT)
                            else STATE_GB GB_INIT)
                       end
                     else
                       (emitErr "invalid GB trail byte";
                        if b <= 0x7F then stepByte (b, STATE_GB GB_INIT)
                        else STATE_GB GB_INIT)
                 | GB_4BYTE_2 (b1, b2) =>
                     if b >= 0x81 andalso b <= 0xFE then
                       STATE_GB (GB_4BYTE_3 (b1, b2, b))
                     else
                       let
                         val () = emitErr "invalid GB 4-byte 3rd byte"
                         val st1 = stepByte (b2, STATE_GB GB_INIT)
                       in
                         stepByte (b, st1)
                       end
                 | GB_4BYTE_3 (b1, b2, b3) =>
                     if b >= 0x30 andalso b <= 0x39 then
                       let
                         val ptr = (((b1 - 0x81) * 10 + (b2 - 0x30)) * 126 + (b3 - 0x81)) * 10 + (b - 0x30)
                       in
                         case WhatwgCjkData.gb18030_4byte_lookup ptr of
                           SOME cp => (pushCodePoint cp; STATE_GB GB_INIT)
                         | NONE =>
                             (emitErr "invalid GB 4-byte pointer";
                              STATE_GB GB_INIT)
                       end
                     else
                       let
                         val () = emitErr "invalid GB 4-byte 4th byte"
                         val st1 = stepByte (b2, STATE_GB GB_INIT)
                         val st2 = stepByte (b3, st1)
                       in
                         stepByte (b, st2)
                       end)

            | STATE_BIG5 leadOpt =>
                (case leadOpt of
                   NONE =>
                     if b <= 0x7F then
                       (pushChar (Char.chr b); STATE_BIG5 NONE)
                     else if b >= 0x81 andalso b <= 0xFE then
                       STATE_BIG5 (SOME b)
                     else
                       (emitErr "invalid Big5 lead byte"; STATE_BIG5 NONE)
                 | SOME b1 =>
                     if (b >= 0x40 andalso b <= 0x7E) orelse (b >= 0xA1 andalso b <= 0xFE) then
                       let
                         val trailOffset = if b < 0x7F then 0x40 else 0x62
                         val ptr = (b1 - 0x81) * 157 + (b - trailOffset)
                       in
                         if ptr = 1133 then
                           (pushCodePoint 0x00CA; pushCodePoint 0x0304; STATE_BIG5 NONE)
                         else if ptr = 1135 then
                           (pushCodePoint 0x00CA; pushCodePoint 0x030C; STATE_BIG5 NONE)
                         else if ptr = 1164 then
                           (pushCodePoint 0x00EA; pushCodePoint 0x0304; STATE_BIG5 NONE)
                         else if ptr = 1166 then
                           (pushCodePoint 0x00EA; pushCodePoint 0x030C; STATE_BIG5 NONE)
                         else
                           let val cp = WhatwgCjkData.big5Lookup ptr in
                             if cp <> 0 then
                               (pushCodePoint cp; STATE_BIG5 NONE)
                             else
                               (emitErr "unassigned Big5 pointer";
                                if b <= 0x7F then stepByte (b, STATE_BIG5 NONE)
                                else STATE_BIG5 NONE)
                           end
                       end
                     else
                       (emitErr "invalid Big5 trail byte";
                        if b <= 0x7F then stepByte (b, STATE_BIG5 NONE)
                        else STATE_BIG5 NONE))

            | STATE_SJIS leadOpt =>
                (case leadOpt of
                   NONE =>
                     if b <= 0x7F then
                       (pushChar (Char.chr b); STATE_SJIS NONE)
                     else if b = 0x80 then
                       (pushCodePoint 0x0080; STATE_SJIS NONE)
                     else if b >= 0xA1 andalso b <= 0xDF then
                       (pushCodePoint (0xFF61 + b - 0xA1); STATE_SJIS NONE)
                     else if (b >= 0x81 andalso b <= 0x9F) orelse (b >= 0xE0 andalso b <= 0xFC) then
                       STATE_SJIS (SOME b)
                     else
                       (emitErr "invalid Shift_JIS lead byte"; STATE_SJIS NONE)
                 | SOME b1 =>
                     if (b >= 0x40 andalso b <= 0x7E) orelse (b >= 0x80 andalso b <= 0xFC) then
                       let
                         val leadOffset = if b1 < 0xA0 then 0x81 else 0xC1
                         val trailOffset = if b < 0x7F then 0x40 else 0x41
                         val ptr = (b1 - leadOffset) * 188 + (b - trailOffset)
                       in
                         if ptr >= 8836 andalso ptr <= 10715 then
                           (pushCodePoint (0xE000 + ptr - 8836); STATE_SJIS NONE)
                         else
                           let val cp = WhatwgCjkData.jis0208Lookup ptr in
                             if cp <> 0 then
                               (pushCodePoint cp; STATE_SJIS NONE)
                             else
                               (emitErr "unassigned Shift_JIS pointer";
                                if b <= 0x7F then stepByte (b, STATE_SJIS NONE)
                                else STATE_SJIS NONE)
                           end
                       end
                     else
                       (emitErr "invalid Shift_JIS trail byte";
                        if b <= 0x7F then stepByte (b, STATE_SJIS NONE)
                        else STATE_SJIS NONE))

            | STATE_EUCJP eucst =>
                (case eucst of
                   EUCJP_INIT =>
                     if b <= 0x7F then
                       (pushChar (Char.chr b); STATE_EUCJP EUCJP_INIT)
                     else if b = 0x8E then
                       STATE_EUCJP EUCJP_KANA
                     else if b = 0x8F then
                       STATE_EUCJP EUCJP_0212_1
                     else if b >= 0xA1 andalso b <= 0xFE then
                       STATE_EUCJP (EUCJP_LEAD b)
                     else
                       (emitErr "invalid EUC-JP lead byte"; STATE_EUCJP EUCJP_INIT)
                 | EUCJP_KANA =>
                     if b >= 0xA1 andalso b <= 0xDF then
                       (pushCodePoint (0xFF61 + b - 0xA1); STATE_EUCJP EUCJP_INIT)
                     else
                       (emitErr "invalid EUC-JP kana byte";
                        if b <= 0x7F then stepByte (b, STATE_EUCJP EUCJP_INIT)
                        else STATE_EUCJP EUCJP_INIT)
                 | EUCJP_LEAD b1 =>
                     if b >= 0xA1 andalso b <= 0xFE then
                       let
                         val ptr = (b1 - 0xA1) * 94 + (b - 0xA1)
                         val cp = WhatwgCjkData.jis0208Lookup ptr
                       in
                         if cp <> 0 then
                           (pushCodePoint cp; STATE_EUCJP EUCJP_INIT)
                         else
                           (emitErr "unassigned EUC-JP jis0208 pointer";
                            STATE_EUCJP EUCJP_INIT)
                       end
                     else
                       (emitErr "invalid EUC-JP jis0208 trail byte";
                        if b <= 0x7F then stepByte (b, STATE_EUCJP EUCJP_INIT)
                        else STATE_EUCJP EUCJP_INIT)
                 | EUCJP_0212_1 =>
                     if b >= 0xA1 andalso b <= 0xFE then
                       STATE_EUCJP (EUCJP_0212_2 b)
                     else
                       (emitErr "invalid EUC-JP jis0212 lead byte";
                        if b <= 0x7F then stepByte (b, STATE_EUCJP EUCJP_INIT)
                        else STATE_EUCJP EUCJP_INIT)
                 | EUCJP_0212_2 b2 =>
                     if b >= 0xA1 andalso b <= 0xFE then
                       let
                         val ptr = (b2 - 0xA1) * 94 + (b - 0xA1)
                         val cp = WhatwgCjkData.jis0212Lookup ptr
                       in
                         if cp <> 0 then
                           (pushCodePoint cp; STATE_EUCJP EUCJP_INIT)
                         else
                           (emitErr "unassigned EUC-JP jis0212 pointer";
                            STATE_EUCJP EUCJP_INIT)
                       end
                     else
                       (emitErr "invalid EUC-JP jis0212 trail byte";
                        if b <= 0x7F then stepByte (b, STATE_EUCJP EUCJP_INIT)
                        else STATE_EUCJP EUCJP_INIT))

            | STATE_EUCKR leadOpt =>
                (case leadOpt of
                   NONE =>
                     if b <= 0x7F then
                       (pushChar (Char.chr b); STATE_EUCKR NONE)
                     else if b >= 0x81 andalso b <= 0xFE then
                       STATE_EUCKR (SOME b)
                     else
                       (emitErr "invalid EUC-KR lead byte"; STATE_EUCKR NONE)
                 | SOME b1 =>
                     if b >= 0x41 andalso b <= 0xFE then
                       let
                         val ptr = (b1 - 0x81) * 190 + (b - 0x41)
                         val cp = WhatwgCjkData.euckrLookup ptr
                       in
                         if cp <> 0 then
                           (pushCodePoint cp; STATE_EUCKR NONE)
                         else
                           (emitErr "unassigned EUC-KR pointer";
                            if b <= 0x7F then stepByte (b, STATE_EUCKR NONE)
                            else STATE_EUCKR NONE)
                       end
                     else
                       (emitErr "invalid EUC-KR trail byte";
                        if b <= 0x7F then stepByte (b, STATE_EUCKR NONE)
                        else STATE_EUCKR NONE))

            | STATE_ISO2022JP (ISO_STATE (decSt, outSt, outFlag)) =>
                (case decSt of
                   ISO_DEC_ASCII =>
                     if b = 0x1B then
                       STATE_ISO2022JP (ISO_STATE (ISO_DEC_ESC_START, outSt, outFlag))
                     else if b <= 0x7F andalso b <> 0x0E andalso b <> 0x0F then
                       (pushChar (Char.chr b);
                        STATE_ISO2022JP (ISO_STATE (ISO_DEC_ASCII, outSt, false)))
                     else
                       (emitErr "invalid byte in ISO-2022-JP ASCII state";
                        STATE_ISO2022JP (ISO_STATE (ISO_DEC_ASCII, outSt, false)))
                 | ISO_DEC_ROMAN =>
                     if b = 0x1B then
                       STATE_ISO2022JP (ISO_STATE (ISO_DEC_ESC_START, outSt, outFlag))
                     else if b = 0x5C then
                       (pushCodePoint 0x00A5;
                        STATE_ISO2022JP (ISO_STATE (ISO_DEC_ROMAN, outSt, false)))
                     else if b = 0x7E then
                       (pushCodePoint 0x203E;
                        STATE_ISO2022JP (ISO_STATE (ISO_DEC_ROMAN, outSt, false)))
                     else if b <= 0x7F andalso b <> 0x0E andalso b <> 0x0F then
                       (pushChar (Char.chr b);
                        STATE_ISO2022JP (ISO_STATE (ISO_DEC_ROMAN, outSt, false)))
                     else
                       (emitErr "invalid byte in ISO-2022-JP Roman state";
                        STATE_ISO2022JP (ISO_STATE (ISO_DEC_ROMAN, outSt, false)))
                 | ISO_DEC_KATAKANA =>
                     if b = 0x1B then
                       STATE_ISO2022JP (ISO_STATE (ISO_DEC_ESC_START, outSt, outFlag))
                     else if b >= 0x21 andalso b <= 0x5F then
                       (pushCodePoint (0xFF61 + b - 0x21);
                        STATE_ISO2022JP (ISO_STATE (ISO_DEC_KATAKANA, outSt, false)))
                     else
                       (emitErr "invalid katakana byte in ISO-2022-JP";
                        STATE_ISO2022JP (ISO_STATE (ISO_DEC_KATAKANA, outSt, false)))
                 | ISO_DEC_LEAD =>
                     if b = 0x1B then
                       STATE_ISO2022JP (ISO_STATE (ISO_DEC_ESC_START, outSt, outFlag))
                     else if b >= 0x21 andalso b <= 0x7E then
                       STATE_ISO2022JP (ISO_STATE (ISO_DEC_TRAIL b, outSt, false))
                     else
                       (emitErr "invalid JIS0208 lead byte in ISO-2022-JP";
                        STATE_ISO2022JP (ISO_STATE (ISO_DEC_LEAD, outSt, false)))
                 | ISO_DEC_TRAIL b1 =>
                     if b = 0x1B then
                       (emitErr "unexpected ESC in ISO-2022-JP trail byte";
                        STATE_ISO2022JP (ISO_STATE (ISO_DEC_ESC_START, outSt, outFlag)))
                     else if b >= 0x21 andalso b <= 0x7E then
                       let
                         val ptr = (b1 - 0x21) * 94 + (b - 0x21)
                         val cp = WhatwgCjkData.jis0208Lookup ptr
                       in
                         if cp <> 0 then pushCodePoint cp
                         else emitErr "unassigned JIS0208 pointer in ISO-2022-JP";
                         STATE_ISO2022JP (ISO_STATE (ISO_DEC_LEAD, outSt, false))
                       end
                     else
                       (emitErr "invalid JIS0208 trail byte in ISO-2022-JP";
                        STATE_ISO2022JP (ISO_STATE (ISO_DEC_LEAD, outSt, false)))
                 | ISO_DEC_ESC_START =>
                     if b = 0x24 orelse b = 0x28 then
                       STATE_ISO2022JP (ISO_STATE (ISO_DEC_ESC b, outSt, outFlag))
                     else
                       let
                         val () = emitErr "invalid ISO-2022-JP escape start"
                       in
                         stepByte (b, STATE_ISO2022JP (ISO_STATE (isoOutToDec outSt, outSt, false)))
                       end
                 | ISO_DEC_ESC lead =>
                     let
                       val targetOpt =
                         if lead = 0x28 andalso b = 0x42 then SOME ISO_OUT_ASCII
                         else if lead = 0x28 andalso b = 0x4A then SOME ISO_OUT_ROMAN
                         else if lead = 0x28 andalso b = 0x49 then SOME ISO_OUT_KATAKANA
                         else if lead = 0x24 andalso (b = 0x40 orelse b = 0x42) then SOME ISO_OUT_LEAD
                         else NONE
                     in
                       case targetOpt of
                         SOME newOut =>
                           let
                             val () = if outFlag then emitErr "empty ISO-2022-JP escape sequence" else ()
                           in
                             STATE_ISO2022JP (ISO_STATE (isoOutToDec newOut, newOut, true))
                           end
                       | NONE =>
                           let
                             val () = emitErr "invalid ISO-2022-JP escape sequence"
                             val st0 = STATE_ISO2022JP (ISO_STATE (isoOutToDec outSt, outSt, false))
                             val st1 = stepByte (lead, st0)
                           in
                             stepByte (b, st1)
                           end
                     end)

          fun loop (i, st) =
            if i >= len then st
            else
              let
                val w = Word8VectorSlice.sub (slice, i)
                val b = Word8.toInt w
                val () = curOffset := #offset dec + i
                val st' = stepByte (b, st)
              in
                loop (i + 1, st')
              end

          val finalSt = loop (0, #st dec)
          val chunkStr = CharArraySlice.vector (CharArraySlice.slice (!bufArr, 0, SOME (!bufLen)))
          val newDec = {
            enc = enc,
            mode = mode,
            offset = #offset dec + len,
            st = finalSt
          }
        in
          (chunkStr, newDec)
        end
    end

  fun finishDecode (dec : decoder) : string =
    let
      val enc = #enc dec
      val mode = #mode dec
      val off = #offset dec
      fun err msg =
        case mode of
          Strict => fail (off, enc, msg)
        | Replace => fffd
    in
      case #st dec of
        STATE_UTF8 u8st =>
          (case u8st of
             U8_INIT => ""
           | U8_MORE _ => err "truncated UTF-8 sequence")
      | STATE_ASCII => ""
      | STATE_LATIN1 => ""
      | STATE_MAC_ROMAN => ""
      | STATE_CP437 => ""
      | STATE_SINGLE _ => ""
      | STATE_XUSER => ""
      | STATE_REPLACE _ => ""
      | STATE_UTF16_BOM NONE => ""
      | STATE_UTF16_BOM (SOME _) => err "truncated UTF-16 stream"
      | STATE_UTF16 (_, U16_STATE (bOpt, surrOpt)) =>
          (case (surrOpt, bOpt) of
             (NONE, NONE) => ""
           | (SOME _, SOME _) => err "truncated UTF-16 stream" ^ err "truncated UTF-16 stream"
           | _ => err "truncated UTF-16 stream")
      | STATE_UTF32_BOM [] => ""
      | STATE_UTF32_BOM _ => err "truncated UTF-32 stream"
      | STATE_UTF32 (_, U32_0) => ""
      | STATE_UTF32 _ => err "truncated UTF-32 stream"
      | STATE_GB gbst =>
          (case gbst of
             GB_INIT => ""
           | _ => err "truncated GB multi-byte sequence")
      | STATE_BIG5 NONE => ""
      | STATE_BIG5 (SOME _) => err "truncated Big5 sequence"
      | STATE_SJIS NONE => ""
      | STATE_SJIS (SOME _) => err "truncated Shift_JIS sequence"
      | STATE_EUCJP EUCJP_INIT => ""
      | STATE_EUCJP _ => err "truncated EUC-JP sequence"
      | STATE_EUCKR NONE => ""
      | STATE_EUCKR (SOME _) => err "truncated EUC-KR sequence"
      | STATE_ISO2022JP (ISO_STATE (decSt, outSt, _)) =>
          (case decSt of
             ISO_DEC_ASCII => ""
           | ISO_DEC_ROMAN => ""
           | ISO_DEC_KATAKANA => ""
           | ISO_DEC_LEAD => ""
           | ISO_DEC_TRAIL _ => err "truncated ISO-2022-JP sequence"
           | ISO_DEC_ESC_START => err "truncated ISO-2022-JP escape sequence"
           | ISO_DEC_ESC lead =>
               (case mode of
                  Strict => fail (off, enc, "truncated ISO-2022-JP escape sequence")
                | Replace =>
                    (case outSt of
                       ISO_OUT_ASCII => fffd ^ String.str (Char.chr lead)
                     | ISO_OUT_ROMAN => fffd ^ String.str (Char.chr lead)
                     | ISO_OUT_KATAKANA => fffd ^ Utf8.encode (0xFF61 + lead - 0x21)
                     | ISO_OUT_LEAD => fffd ^ fffd)))
    end

  fun decodeBytesWith (enc, mode, bytes) =
    let
      val dec = decoderWith (enc, mode)
      val (s, dec') = decodeChunk (dec, Word8VectorSlice.full bytes)
    in
      case finishDecode dec' of
        "" => s
      | tail => s ^ tail
    end

  fun decodeBytes (enc, bytes) = decodeBytesWith (enc, Strict, bytes)

  fun decodeWithBom (fallback : scheme, bytes : Word8Vector.vector) : scheme * string =
    let
      val slice = Word8VectorSlice.full bytes
    in
      case sniffBom slice of
        SOME (b, skip) =>
          let
            val detected = bomToScheme b
            val rest = Word8VectorSlice.subslice (slice, skip, NONE)
            val dec = {
              enc = detected,
              mode = Strict,
              offset = skip,
              st = initialState detected
            }
            val (s, dec') = decodeChunk (dec, rest)
            val text =
              case finishDecode dec' of
                "" => s
              | tail => s ^ tail
          in
            (detected, text)
          end
      | NONE =>
          (fallback, decodeBytesWith (fallback, Strict, bytes))
    end

  (* Reverse lookup caches for encoders *)
  fun once (build : unit -> 'a) : unit -> 'a =
    let
      val memo = ref NONE
    in
      fn () =>
        case !memo of
          SOME v => v
        | NONE =>
            let val v = build ()
            in memo := SOME v; v end
    end

  fun makeSingleRev table =
    once (fn () => WhatwgSingleByteData.makeReverseTable table)

  val revIbm866 = makeSingleRev WhatwgSingleByteData.ibm866
  val revIso8859_2 = makeSingleRev WhatwgSingleByteData.iso8859_2
  val revIso8859_3 = makeSingleRev WhatwgSingleByteData.iso8859_3
  val revIso8859_4 = makeSingleRev WhatwgSingleByteData.iso8859_4
  val revIso8859_5 = makeSingleRev WhatwgSingleByteData.iso8859_5
  val revIso8859_6 = makeSingleRev WhatwgSingleByteData.iso8859_6
  val revIso8859_7 = makeSingleRev WhatwgSingleByteData.iso8859_7
  val revIso8859_8 = makeSingleRev WhatwgSingleByteData.iso8859_8
  val revIso8859_10 = makeSingleRev WhatwgSingleByteData.iso8859_10
  val revIso8859_13 = makeSingleRev WhatwgSingleByteData.iso8859_13
  val revIso8859_14 = makeSingleRev WhatwgSingleByteData.iso8859_14
  val revIso8859_15 = makeSingleRev WhatwgSingleByteData.iso8859_15
  val revIso8859_16 = makeSingleRev WhatwgSingleByteData.iso8859_16
  val revKoi8R = makeSingleRev WhatwgSingleByteData.koi8_r
  val revKoi8U = makeSingleRev WhatwgSingleByteData.koi8_u
  val revMacintosh = makeSingleRev WhatwgSingleByteData.macintosh
  val revWindows874 = makeSingleRev WhatwgSingleByteData.windows874
  val revWindows1250 = makeSingleRev WhatwgSingleByteData.windows1250
  val revWindows1251 = makeSingleRev WhatwgSingleByteData.windows1251
  val revWindows1252 = makeSingleRev WhatwgSingleByteData.windows1252
  val revWindows1253 = makeSingleRev WhatwgSingleByteData.windows1253
  val revWindows1254 = makeSingleRev WhatwgSingleByteData.windows1254
  val revWindows1255 = makeSingleRev WhatwgSingleByteData.windows1255
  val revWindows1256 = makeSingleRev WhatwgSingleByteData.windows1256
  val revWindows1257 = makeSingleRev WhatwgSingleByteData.windows1257
  val revWindows1258 = makeSingleRev WhatwgSingleByteData.windows1258
  val revXMacCyrillic = makeSingleRev WhatwgSingleByteData.x_mac_cyrillic

  val revCp437 =
    once (fn () =>
      let
        val pairs = List.tabulate (128, fn i => (Vector.sub (cp437Table, i), 0x80 + i))
      in
        Vector.fromList (WhatwgSingleByteData.dedupPairs (fn _ => false) (WhatwgSingleByteData.sortPairs pairs))
      end)

  fun getSingleRev Ibm866 = revIbm866 ()
    | getSingleRev Iso8859_2 = revIso8859_2 ()
    | getSingleRev Iso8859_3 = revIso8859_3 ()
    | getSingleRev Iso8859_4 = revIso8859_4 ()
    | getSingleRev Iso8859_5 = revIso8859_5 ()
    | getSingleRev Iso8859_6 = revIso8859_6 ()
    | getSingleRev Iso8859_7 = revIso8859_7 ()
    | getSingleRev Iso8859_8 = revIso8859_8 ()
    | getSingleRev Iso8859_8I = revIso8859_8 ()
    | getSingleRev Iso8859_10 = revIso8859_10 ()
    | getSingleRev Iso8859_13 = revIso8859_13 ()
    | getSingleRev Iso8859_14 = revIso8859_14 ()
    | getSingleRev Iso8859_15 = revIso8859_15 ()
    | getSingleRev Iso8859_16 = revIso8859_16 ()
    | getSingleRev Koi8R = revKoi8R ()
    | getSingleRev Koi8U = revKoi8U ()
    | getSingleRev Macintosh = revMacintosh ()
    | getSingleRev Windows874 = revWindows874 ()
    | getSingleRev Windows1250 = revWindows1250 ()
    | getSingleRev Windows1251 = revWindows1251 ()
    | getSingleRev Windows1252 = revWindows1252 ()
    | getSingleRev Windows1253 = revWindows1253 ()
    | getSingleRev Windows1254 = revWindows1254 ()
    | getSingleRev Windows1255 = revWindows1255 ()
    | getSingleRev Windows1256 = revWindows1256 ()
    | getSingleRev Windows1257 = revWindows1257 ()
    | getSingleRev Windows1258 = revWindows1258 ()
    | getSingleRev XMacCyrillic = revXMacCyrillic ()
    | getSingleRev _ = revWindows1252 ()

  fun makeCjkRev (startPtr : int, maxPtr : int, lookup : int -> int, keepLast : int -> bool) =
    once (fn () =>
      let
        fun collect (p, acc) =
          if p >= maxPtr then acc
          else
            let val cp = lookup p in
              if cp <> 0 then collect (p + 1, (cp, p) :: acc)
              else collect (p + 1, acc)
            end
      in
        Vector.fromList (WhatwgSingleByteData.dedupPairs keepLast (WhatwgSingleByteData.sortPairs (collect (startPtr, []))))
      end)

  val revJis0208 = makeCjkRev (0, 8836, WhatwgCjkData.jis0208Lookup, fn _ => false)

  val revShiftJis =
    once (fn () =>
      let
        fun collectRange (p, hi, acc) =
          if p >= hi then acc
          else
            let val cp = WhatwgCjkData.jis0208Lookup p in
              if cp <> 0 then collectRange (p + 1, hi, (cp, p) :: acc)
              else collectRange (p + 1, hi, acc)
            end
        val pairs = collectRange (10716, 11104, collectRange (0, 8272, []))
      in
        Vector.fromList (WhatwgSingleByteData.dedupPairs (fn _ => false) (WhatwgSingleByteData.sortPairs pairs))
      end)

  val revEuckr = makeCjkRev (0, 23940, WhatwgCjkData.euckrLookup, fn _ => false)
  val revGb18030 = makeCjkRev (0, 23940, WhatwgCjkData.gb18030_2byteLookup, fn _ => false)

  fun isBig5KeepLast cp =
    cp = 0x2550 orelse cp = 0x255E orelse cp = 0x2561 orelse
    cp = 0x256A orelse cp = 0x5341 orelse cp = 0x5345

  val revBig5 = makeCjkRev (5024, 19782, WhatwgCjkData.big5Lookup, isBig5KeepLast)

  fun encodeStringWith (enc : scheme, mode : encode_error_mode, s : string) : Word8Vector.vector =
    let
      val n = size s
    in
      if enc = Utf8 then
        let
          fun validate i =
            if i >= n then Byte.stringToBytes s
            else
              case Utf8.decode (s, i) of
                SOME (_, len) => validate (i + len)
              | NONE => fail (i, Utf8, "ill-formed UTF-8 in input string")
        in
          validate 0
        end
      else
        let
          val initCap = Int.max (16, n)
          val outArr = ref (Word8Array.array (initCap, 0wx0))
          val outLen = ref 0
          val isoState = ref ISO_ENC_ASCII

          fun growOut (need : int) : unit =
            let
              val cur = !outArr
              val curCap = Word8Array.length cur
              val maxCap = Word8Array.maxLen
              val doubled = if curCap >= maxCap div 2 then maxCap else curCap * 2
              val newCap = Int.max (need, doubled)
              val next = Word8Array.array (newCap, 0wx0)
              val () = Word8ArraySlice.copy {
                src = Word8ArraySlice.slice (cur, 0, SOME (!outLen)),
                dst = next,
                di = 0
              }
            in
              outArr := next
            end

          fun emitByte (w : Word8.word) : unit =
            let
              val pos = !outLen
              val arr0 = !outArr
            in
              if pos < Word8Array.length arr0 then
                (Word8Array.update (arr0, pos, w); outLen := pos + 1)
              else
                let val () = growOut (pos + 1)
                in Word8Array.update (!outArr, pos, w); outLen := pos + 1 end
            end

          fun emitWord8 i = emitByte (Word8.fromInt i)
          fun emitBytes (b1, b2) = (emitWord8 b1; emitWord8 b2)
          fun emit3Bytes (b1, b2, b3) = (emitWord8 b1; emitWord8 b2; emitWord8 b3)
          fun emit4Bytes (b1, b2, b3, b4) = (emitWord8 b1; emitWord8 b2; emitWord8 b3; emitWord8 b4)

          val () =
            case enc of
              Utf16 => emitBytes (0xFE, 0xFF)
            | Utf32 => emit4Bytes (0x00, 0x00, 0xFE, 0xFF)
            | _ => ()

          fun handleError (off, cp) =
            case mode of
              EncodeFatal => fail (off, enc, "character cannot be encoded in target encoding")
            | EncodeHtmlNumeric =>
                let
                  val ent = "&#" ^ Int.toString cp ^ ";"
                  val entLen = size ent
                  fun emitChars i =
                    if i >= entLen then ()
                    else (emitWord8 (Char.ord (String.sub (ent, i))); emitChars (i + 1))
                in
                  emitChars 0
                end

          fun emitUtf16Unit (isBE, u) =
            if isBE then emitBytes (u div 256, u mod 256)
            else emitBytes (u mod 256, u div 256)

          fun emitUtf16 (isBE, cp) =
            if cp <= 0xFFFF then
              emitUtf16Unit (isBE, cp)
            else
              let
                val cp' = cp - 0x10000
                val high = 0xD800 + (cp' div 0x400)
                val low = 0xDC00 + (cp' mod 0x400)
              in
                emitUtf16Unit (isBE, high);
                emitUtf16Unit (isBE, low)
              end

          fun emitUtf32 (isBE, cp) =
            let
              val b1 = cp div 65536
              val b2 = (cp div 256) mod 256
              val b3 = cp mod 256
            in
              if isBE then emit4Bytes (0, b1, b2, b3)
              else emit4Bytes (b3, b2, b1, 0)
            end

          fun encodeIso2022Jp (off, cp) =
            case (!isoState, cp) of
              (ISO_ENC_ASCII, 0x0E) => handleError (off, 0xFFFD)
            | (ISO_ENC_ASCII, 0x0F) => handleError (off, 0xFFFD)
            | (ISO_ENC_ASCII, 0x1B) => handleError (off, 0xFFFD)
            | (ISO_ENC_ROMAN, 0x0E) => handleError (off, 0xFFFD)
            | (ISO_ENC_ROMAN, 0x0F) => handleError (off, 0xFFFD)
            | (ISO_ENC_ROMAN, 0x1B) => handleError (off, 0xFFFD)
            | _ =>
                if !isoState = ISO_ENC_ASCII andalso cp <= 0x7F then
                  emitWord8 cp
                else if !isoState = ISO_ENC_ROMAN andalso cp <= 0x7F
                        andalso cp <> 0x5C andalso cp <> 0x7E then
                  emitWord8 cp
                else if cp <= 0x7F then
                  (isoState := ISO_ENC_ASCII;
                   emit3Bytes (0x1B, 0x28, 0x42);
                   if cp = 0x0E orelse cp = 0x0F orelse cp = 0x1B then
                     handleError (off, 0xFFFD)
                   else
                     emitWord8 cp)
                else if cp = 0x00A5 orelse cp = 0x203E then
                  let
                    val () =
                      if !isoState <> ISO_ENC_ROMAN then
                        (isoState := ISO_ENC_ROMAN; emit3Bytes (0x1B, 0x28, 0x4A))
                      else ()
                  in
                    emitWord8 (if cp = 0x00A5 then 0x5C else 0x7E)
                  end
                else
                  let
                    val mapped =
                      if cp = 0x2212 then 0xFF0D
                      else if cp >= 0xFF61 andalso cp <= 0xFF9F then
                        WhatwgCjkData.iso2022jpKatakanaLookup cp
                      else cp
                  in
                    case WhatwgSingleByteData.reverseLookup (revJis0208 (), mapped) of
                      SOME ptr =>
                        let
                          val () =
                            if !isoState <> ISO_ENC_JIS0208 then
                              (isoState := ISO_ENC_JIS0208; emit3Bytes (0x1B, 0x24, 0x42))
                            else ()
                          val lead = ptr div 94 + 0x21
                          val trail = ptr mod 94 + 0x21
                        in
                          emitBytes (lead, trail)
                        end
                    | NONE =>
                        let
                          val () =
                            if !isoState <> ISO_ENC_ASCII then
                              (isoState := ISO_ENC_ASCII; emit3Bytes (0x1B, 0x28, 0x42))
                            else ()
                        in
                          handleError (off, cp)
                        end
                  end

          fun encodeOne (off, cp) =
            case enc of
              Utf8 => ()
            | Utf16 => emitUtf16 (true, cp)
            | Utf16BE => emitUtf16 (true, cp)
            | Utf16LE => emitUtf16 (false, cp)
            | Utf32 => emitUtf32 (true, cp)
            | Utf32BE => emitUtf32 (true, cp)
            | Utf32LE => emitUtf32 (false, cp)

            | Ascii =>
                if cp <= 0x7F then emitWord8 cp
                else handleError (off, cp)

            | Iso8859_1 =>
                if cp <= 0xFF then emitWord8 cp
                else handleError (off, cp)

            | MacRoman =>
                if cp <= 0x7F then emitWord8 cp
                else if cp = 0x03A9 then emitWord8 0xBD
                else if cp = 0x20AC then emitWord8 0xDB
                else if cp = 0xF8FF then emitWord8 0xF0
                else if cp = 0x2126 orelse cp = 0x00A4 then handleError (off, cp)
                else
                  (case WhatwgSingleByteData.reverseLookup (revMacintosh (), cp) of
                     SOME b => emitWord8 b
                   | NONE => handleError (off, cp))

            | Cp437 =>
                if cp <= 0x7F then emitWord8 cp
                else
                  (case WhatwgSingleByteData.reverseLookup (revCp437 (), cp) of
                     SOME b => emitWord8 b
                   | NONE => handleError (off, cp))

            | XUserDefined =>
                if cp <= 0x7F then emitWord8 cp
                else if cp >= 0xF780 andalso cp <= 0xF7FF then emitWord8 (cp - 0xF700)
                else handleError (off, cp)

            | Replacement =>
                handleError (off, cp)

            | Gbk =>
                if cp <= 0x7F then emitWord8 cp
                else if cp = 0xE5E5 then handleError (off, cp)
                else if cp = 0x20AC then emitWord8 0x80
                else
                  (case WhatwgSingleByteData.reverseLookup (revGb18030 (), cp) of
                     SOME ptr =>
                       let
                         val lead = ptr div 190 + 0x81
                         val trail = ptr mod 190
                         val trailByte = if trail < 63 then trail + 0x40 else trail + 0x41
                       in
                         emitBytes (lead, trailByte)
                       end
                   | NONE => handleError (off, cp))

            | Gb18030 =>
                if cp <= 0x7F then emitWord8 cp
                else if cp = 0xE5E5 then handleError (off, cp)
                else
                  (case WhatwgSingleByteData.reverseLookup (revGb18030 (), cp) of
                     SOME ptr =>
                       let
                         val lead = ptr div 190 + 0x81
                         val trail = ptr mod 190
                         val trailByte = if trail < 63 then trail + 0x40 else trail + 0x41
                       in
                         emitBytes (lead, trailByte)
                       end
                   | NONE =>
                       (case WhatwgCjkData.gb18030_4byte_reverse cp of
                          SOME ptr =>
                            let
                              val b4 = ptr mod 10 + 0x30
                              val p3 = ptr div 10
                              val b3 = p3 mod 126 + 0x81
                              val p2 = p3 div 126
                              val b2 = p2 mod 10 + 0x30
                              val b1 = p2 div 10 + 0x81
                            in
                              emit4Bytes (b1, b2, b3, b4)
                            end
                        | NONE => handleError (off, cp)))

            | Big5 =>
                if cp <= 0x7F then emitWord8 cp
                else
                  (case WhatwgSingleByteData.reverseLookup (revBig5 (), cp) of
                     SOME ptr =>
                       let
                         val lead = ptr div 157 + 0x81
                         val trail = ptr mod 157
                         val trailByte = if trail < 63 then trail + 0x40 else trail + 0x62
                       in
                         emitBytes (lead, trailByte)
                       end
                   | NONE => handleError (off, cp))

            | ShiftJis =>
                if cp <= 0x7F orelse cp = 0x0080 then emitWord8 cp
                else if cp = 0x00A5 then emitWord8 0x5C
                else if cp = 0x203E then emitWord8 0x7E
                else if cp >= 0xFF61 andalso cp <= 0xFF9F then emitWord8 (0xA1 + cp - 0xFF61)
                else
                  let
                    val mapped = if cp = 0x2212 then 0xFF0D else cp
                  in
                    case WhatwgSingleByteData.reverseLookup (revShiftJis (), mapped) of
                      SOME ptr =>
                        let
                          val lead = ptr div 188
                          val leadByte = if lead < 0x1F then lead + 0x81 else lead + 0xC1
                          val trail = ptr mod 188
                          val trailByte = if trail < 0x3F then trail + 0x40 else trail + 0x41
                        in
                          emitBytes (leadByte, trailByte)
                        end
                    | NONE => handleError (off, cp)
                  end

            | EucJp =>
                if cp <= 0x7F then emitWord8 cp
                else if cp = 0x00A5 then emitWord8 0x5C
                else if cp = 0x203E then emitWord8 0x7E
                else if cp >= 0xFF61 andalso cp <= 0xFF9F then
                  emitBytes (0x8E, 0xA1 + cp - 0xFF61)
                else
                  let
                    val mapped = if cp = 0x2212 then 0xFF0D else cp
                  in
                    case WhatwgSingleByteData.reverseLookup (revJis0208 (), mapped) of
                      SOME ptr =>
                        let
                          val lead = ptr div 94 + 0xA1
                          val trail = ptr mod 94 + 0xA1
                        in
                          emitBytes (lead, trail)
                        end
                    | NONE => handleError (off, cp)
                  end

            | EucKr =>
                if cp <= 0x7F then emitWord8 cp
                else
                  (case WhatwgSingleByteData.reverseLookup (revEuckr (), cp) of
                     SOME ptr =>
                       let
                         val lead = ptr div 190 + 0x81
                         val trail = ptr mod 190 + 0x41
                       in
                         emitBytes (lead, trail)
                       end
                   | NONE => handleError (off, cp))

            | Iso2022Jp => encodeIso2022Jp (off, cp)

            | singleEnc =>
                if cp <= 0x7F then emitWord8 cp
                else
                  (case WhatwgSingleByteData.reverseLookup (getSingleRev singleEnc, cp) of
                     SOME b => emitWord8 b
                   | NONE => handleError (off, cp))

          fun scan i =
            if i >= n then ()
            else
              case Utf8.decode (s, i) of
                SOME (cp, len) => (encodeOne (i, cp); scan (i + len))
              | NONE => fail (i, enc, "ill-formed UTF-8 in input string")

          val () = scan 0
          val () =
            if enc = Iso2022Jp andalso !isoState <> ISO_ENC_ASCII then
              (isoState := ISO_ENC_ASCII; emit3Bytes (0x1B, 0x28, 0x42))
            else ()
        in
          Word8ArraySlice.vector (Word8ArraySlice.slice (!outArr, 0, SOME (!outLen)))
        end
    end
end
