(* WHATWG Encoding Standard implementation.
   Area: Text and terminals *)

(* Implements: WHATWG_ENCODING *)
structure WhatwgEncoding :> WHATWG_ENCODING =
struct
  datatype encoding =
      Utf8
    | Ibm866
    | Iso8859_2 | Iso8859_3 | Iso8859_4 | Iso8859_5 | Iso8859_6
    | Iso8859_7 | Iso8859_8 | Iso8859_8I | Iso8859_10 | Iso8859_13
    | Iso8859_14 | Iso8859_15 | Iso8859_16
    | Koi8R | Koi8U | Macintosh
    | Windows874
    | Windows1250 | Windows1251 | Windows1252 | Windows1253 | Windows1254
    | Windows1255 | Windows1256 | Windows1257 | Windows1258
    | XMacCyrillic
    | Gbk | Gb18030 | Big5
    | EucJp | Iso2022Jp | ShiftJis
    | EucKr
    | Replacement | Utf16BE | Utf16LE | XUserDefined

  datatype error_mode = Replace | Fatal
  datatype encode_error_mode = EncodeFatal | EncodeHtmlNumeric

  exception WhatwgEncodingError of {
    offset : int,
    encoding : encoding,
    message : string
  }

  val fffd = Utf8.encode Utf8.replacement

  fun name Utf8 = "UTF-8"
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
    | name Iso8859_15 = "ISO-8859-15"
    | name Iso8859_16 = "ISO-8859-16"
    | name Koi8R = "KOI8-R"
    | name Koi8U = "KOI8-U"
    | name Macintosh = "macintosh"
    | name Windows874 = "windows-874"
    | name Windows1250 = "windows-1250"
    | name Windows1251 = "windows-1251"
    | name Windows1252 = "windows-1252"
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
    | name ShiftJis = "Shift_JIS"
    | name EucKr = "EUC-KR"
    | name Replacement = "replacement"
    | name Utf16BE = "UTF-16BE"
    | name Utf16LE = "UTF-16LE"
    | name XUserDefined = "x-user-defined"

  fun isAsciiCompatible Utf16BE = false
    | isAsciiCompatible Utf16LE = false
    | isAsciiCompatible Iso2022Jp = false
    | isAsciiCompatible Replacement = false
    | isAsciiCompatible _ = true

  fun sniffBom slice =
    let
      val n = Word8VectorSlice.length slice
    in
      if n >= 3
         andalso Word8VectorSlice.sub (slice, 0) = 0wxEF
         andalso Word8VectorSlice.sub (slice, 1) = 0wxBB
         andalso Word8VectorSlice.sub (slice, 2) = 0wxBF
      then SOME (Utf8, 3)
      else if n >= 2
         andalso Word8VectorSlice.sub (slice, 0) = 0wxFE
         andalso Word8VectorSlice.sub (slice, 1) = 0wxFF
      then SOME (Utf16BE, 2)
      else if n >= 2
         andalso Word8VectorSlice.sub (slice, 0) = 0wxFF
         andalso Word8VectorSlice.sub (slice, 1) = 0wxFE
      then SOME (Utf16LE, 2)
      else NONE
    end

  fun isAsciiWs (c : char) = let val ord = Char.ord c in ord = 9 orelse ord = 10 orelse ord = 12 orelse ord = 13 orelse ord = 32 end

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
      else
        let
          val len = endIdx - startIdx
          val sub = String.substring (s, startIdx, len)
        in
          CharVector.map Char.toLower sub
        end
    end

  fun fromLabel (rawLabel : string) : encoding option =
    let
      val s = trimAndLower rawLabel
    in
      case s of
                "866" => SOME Ibm866
      |         "ansi_x3.4-1968" => SOME Windows1252
      |         "arabic" => SOME Iso8859_6
      |         "ascii" => SOME Windows1252
      |         "asmo-708" => SOME Iso8859_6
      |         "big5" => SOME Big5
      |         "big5-hkscs" => SOME Big5
      |         "chinese" => SOME Gbk
      |         "cn-big5" => SOME Big5
      |         "cp1250" => SOME Windows1250
      |         "cp1251" => SOME Windows1251
      |         "cp1252" => SOME Windows1252
      |         "cp1253" => SOME Windows1253
      |         "cp1254" => SOME Windows1254
      |         "cp1255" => SOME Windows1255
      |         "cp1256" => SOME Windows1256
      |         "cp1257" => SOME Windows1257
      |         "cp1258" => SOME Windows1258
      |         "cp819" => SOME Windows1252
      |         "cp866" => SOME Ibm866
      |         "csbig5" => SOME Big5
      |         "cseuckr" => SOME EucKr
      |         "cseucpkdfmtjapanese" => SOME EucJp
      |         "csgb2312" => SOME Gbk
      |         "csibm866" => SOME Ibm866
      |         "csiso2022jp" => SOME Iso2022Jp
      |         "csiso2022kr" => SOME Replacement
      |         "csiso58gb231280" => SOME Gbk
      |         "csiso88596e" => SOME Iso8859_6
      |         "csiso88596i" => SOME Iso8859_6
      |         "csiso88598e" => SOME Iso8859_8
      |         "csiso88598i" => SOME Iso8859_8I
      |         "csisolatin1" => SOME Windows1252
      |         "csisolatin2" => SOME Iso8859_2
      |         "csisolatin3" => SOME Iso8859_3
      |         "csisolatin4" => SOME Iso8859_4
      |         "csisolatin5" => SOME Windows1254
      |         "csisolatin6" => SOME Iso8859_10
      |         "csisolatin9" => SOME Iso8859_15
      |         "csisolatinarabic" => SOME Iso8859_6
      |         "csisolatincyrillic" => SOME Iso8859_5
      |         "csisolatingreek" => SOME Iso8859_7
      |         "csisolatinhebrew" => SOME Iso8859_8
      |         "cskoi8r" => SOME Koi8R
      |         "csksc56011987" => SOME EucKr
      |         "csmacintosh" => SOME Macintosh
      |         "csshiftjis" => SOME ShiftJis
      |         "cyrillic" => SOME Iso8859_5
      |         "dos-874" => SOME Windows874
      |         "ecma-114" => SOME Iso8859_6
      |         "ecma-118" => SOME Iso8859_7
      |         "elot_928" => SOME Iso8859_7
      |         "euc-jp" => SOME EucJp
      |         "euc-kr" => SOME EucKr
      |         "gb18030" => SOME Gb18030
      |         "gb2312" => SOME Gbk
      |         "gb_2312" => SOME Gbk
      |         "gb_2312-80" => SOME Gbk
      |         "gbk" => SOME Gbk
      |         "greek" => SOME Iso8859_7
      |         "greek8" => SOME Iso8859_7
      |         "hebrew" => SOME Iso8859_8
      |         "hz-gb-2312" => SOME Replacement
      |         "ibm819" => SOME Windows1252
      |         "ibm866" => SOME Ibm866
      |         "iso-2022-cn" => SOME Replacement
      |         "iso-2022-cn-ext" => SOME Replacement
      |         "iso-2022-jp" => SOME Iso2022Jp
      |         "iso-2022-kr" => SOME Replacement
      |         "iso-8859-1" => SOME Windows1252
      |         "iso-8859-10" => SOME Iso8859_10
      |         "iso-8859-11" => SOME Windows874
      |         "iso-8859-13" => SOME Iso8859_13
      |         "iso-8859-14" => SOME Iso8859_14
      |         "iso-8859-15" => SOME Iso8859_15
      |         "iso-8859-16" => SOME Iso8859_16
      |         "iso-8859-2" => SOME Iso8859_2
      |         "iso-8859-3" => SOME Iso8859_3
      |         "iso-8859-4" => SOME Iso8859_4
      |         "iso-8859-5" => SOME Iso8859_5
      |         "iso-8859-6" => SOME Iso8859_6
      |         "iso-8859-6-e" => SOME Iso8859_6
      |         "iso-8859-6-i" => SOME Iso8859_6
      |         "iso-8859-7" => SOME Iso8859_7
      |         "iso-8859-8" => SOME Iso8859_8
      |         "iso-8859-8-e" => SOME Iso8859_8
      |         "iso-8859-8-i" => SOME Iso8859_8I
      |         "iso-8859-9" => SOME Windows1254
      |         "iso-ir-100" => SOME Windows1252
      |         "iso-ir-101" => SOME Iso8859_2
      |         "iso-ir-109" => SOME Iso8859_3
      |         "iso-ir-110" => SOME Iso8859_4
      |         "iso-ir-126" => SOME Iso8859_7
      |         "iso-ir-127" => SOME Iso8859_6
      |         "iso-ir-138" => SOME Iso8859_8
      |         "iso-ir-144" => SOME Iso8859_5
      |         "iso-ir-148" => SOME Windows1254
      |         "iso-ir-149" => SOME EucKr
      |         "iso-ir-157" => SOME Iso8859_10
      |         "iso-ir-58" => SOME Gbk
      |         "iso8859-1" => SOME Windows1252
      |         "iso8859-10" => SOME Iso8859_10
      |         "iso8859-11" => SOME Windows874
      |         "iso8859-13" => SOME Iso8859_13
      |         "iso8859-14" => SOME Iso8859_14
      |         "iso8859-15" => SOME Iso8859_15
      |         "iso8859-2" => SOME Iso8859_2
      |         "iso8859-3" => SOME Iso8859_3
      |         "iso8859-4" => SOME Iso8859_4
      |         "iso8859-5" => SOME Iso8859_5
      |         "iso8859-6" => SOME Iso8859_6
      |         "iso8859-7" => SOME Iso8859_7
      |         "iso8859-8" => SOME Iso8859_8
      |         "iso8859-9" => SOME Windows1254
      |         "iso88591" => SOME Windows1252
      |         "iso885910" => SOME Iso8859_10
      |         "iso885911" => SOME Windows874
      |         "iso885913" => SOME Iso8859_13
      |         "iso885914" => SOME Iso8859_14
      |         "iso885915" => SOME Iso8859_15
      |         "iso88592" => SOME Iso8859_2
      |         "iso88593" => SOME Iso8859_3
      |         "iso88594" => SOME Iso8859_4
      |         "iso88595" => SOME Iso8859_5
      |         "iso88596" => SOME Iso8859_6
      |         "iso88597" => SOME Iso8859_7
      |         "iso88598" => SOME Iso8859_8
      |         "iso88599" => SOME Windows1254
      |         "iso_8859-1" => SOME Windows1252
      |         "iso_8859-15" => SOME Iso8859_15
      |         "iso_8859-1:1987" => SOME Windows1252
      |         "iso_8859-2" => SOME Iso8859_2
      |         "iso_8859-2:1987" => SOME Iso8859_2
      |         "iso_8859-3" => SOME Iso8859_3
      |         "iso_8859-3:1988" => SOME Iso8859_3
      |         "iso_8859-4" => SOME Iso8859_4
      |         "iso_8859-4:1988" => SOME Iso8859_4
      |         "iso_8859-5" => SOME Iso8859_5
      |         "iso_8859-5:1988" => SOME Iso8859_5
      |         "iso_8859-6" => SOME Iso8859_6
      |         "iso_8859-6:1987" => SOME Iso8859_6
      |         "iso_8859-7" => SOME Iso8859_7
      |         "iso_8859-7:1987" => SOME Iso8859_7
      |         "iso_8859-8" => SOME Iso8859_8
      |         "iso_8859-8:1988" => SOME Iso8859_8
      |         "iso_8859-9" => SOME Windows1254
      |         "iso_8859-9:1989" => SOME Windows1254
      |         "koi" => SOME Koi8R
      |         "koi8" => SOME Koi8R
      |         "koi8-r" => SOME Koi8R
      |         "koi8-u" => SOME Koi8U
      |         "koi8_r" => SOME Koi8R
      |         "korean" => SOME EucKr
      |         "ks_c_5601-1987" => SOME EucKr
      |         "ks_c_5601-1989" => SOME EucKr
      |         "ksc5601" => SOME EucKr
      |         "ksc_5601" => SOME EucKr
      |         "l1" => SOME Windows1252
      |         "l2" => SOME Iso8859_2
      |         "l3" => SOME Iso8859_3
      |         "l4" => SOME Iso8859_4
      |         "l5" => SOME Windows1254
      |         "l6" => SOME Iso8859_10
      |         "l9" => SOME Iso8859_15
      |         "latin1" => SOME Windows1252
      |         "latin2" => SOME Iso8859_2
      |         "latin3" => SOME Iso8859_3
      |         "latin4" => SOME Iso8859_4
      |         "latin5" => SOME Windows1254
      |         "latin6" => SOME Iso8859_10
      |         "logical" => SOME Iso8859_8I
      |         "mac" => SOME Macintosh
      |         "macintosh" => SOME Macintosh
      |         "ms_kanji" => SOME ShiftJis
      |         "replacement" => SOME Replacement
      |         "shift-jis" => SOME ShiftJis
      |         "shift_jis" => SOME ShiftJis
      |         "sjis" => SOME ShiftJis
      |         "sun_eu_greek" => SOME Iso8859_7
      |         "tis-620" => SOME Windows874
      |         "unicode-1-1-utf-8" => SOME Utf8
      |         "us-ascii" => SOME Windows1252
      |         "utf-16" => SOME Utf16LE
      |         "utf-16be" => SOME Utf16BE
      |         "utf-16le" => SOME Utf16LE
      |         "utf-8" => SOME Utf8
      |         "utf8" => SOME Utf8
      |         "visual" => SOME Iso8859_8
      |         "windows-1250" => SOME Windows1250
      |         "windows-1251" => SOME Windows1251
      |         "windows-1252" => SOME Windows1252
      |         "windows-1253" => SOME Windows1253
      |         "windows-1254" => SOME Windows1254
      |         "windows-1255" => SOME Windows1255
      |         "windows-1256" => SOME Windows1256
      |         "windows-1257" => SOME Windows1257
      |         "windows-1258" => SOME Windows1258
      |         "windows-31j" => SOME ShiftJis
      |         "windows-874" => SOME Windows874
      |         "windows-949" => SOME EucKr
      |         "x-cp1250" => SOME Windows1250
      |         "x-cp1251" => SOME Windows1251
      |         "x-cp1252" => SOME Windows1252
      |         "x-cp1253" => SOME Windows1253
      |         "x-cp1254" => SOME Windows1254
      |         "x-cp1255" => SOME Windows1255
      |         "x-cp1256" => SOME Windows1256
      |         "x-cp1257" => SOME Windows1257
      |         "x-cp1258" => SOME Windows1258
      |         "x-euc-jp" => SOME EucJp
      |         "x-gbk" => SOME Gbk
      |         "x-mac-cyrillic" => SOME XMacCyrillic
      |         "x-mac-roman" => SOME Macintosh
      |         "x-mac-ukrainian" => SOME XMacCyrillic
      |         "x-sjis" => SOME ShiftJis
      |         "x-user-defined" => SOME XUserDefined
      |         "x-x-big5" => SOME Big5
      | _ => NONE
    end

  (* Internal decoder representations *)
  datatype utf8_state =
      U8_INIT
    | U8_MORE of int * int * int * int (* needed, lower, upper, codePoint *)

  datatype utf16_state =
      U16_STATE of Word8.word option * int option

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

  datatype iso_mode =
      ISO_MODE_ASCII
    | ISO_MODE_ROMAN
    | ISO_MODE_KATAKANA
    | ISO_MODE_JIS0208

  datatype iso_state =
      ISO_STATE of iso_mode * int option * int option (* mode, leadByteOpt, escStateOpt *)
      (* escStateOpt: NONE, SOME 1 for ESC, SOME 2 for ESC $, SOME 3 for ESC ( *)

  datatype codec_state =
      STATE_UTF8 of utf8_state
    | STATE_SINGLE of string
    | STATE_XUSER
    | STATE_REPLACE of bool (* hasSeenError *)
    | STATE_UTF16 of utf16_state
    | STATE_GB of gb_state
    | STATE_BIG5 of int option
    | STATE_SJIS of int option
    | STATE_EUCJP of eucjp_state
    | STATE_EUCKR of int option
    | STATE_ISO2022JP of iso_state

  type decoder = {
    enc : encoding,
    mode : error_mode,
    offset : int,
    st : codec_state
  }

  fun singleTable Utf8 = ""
    | singleTable Ibm866 = WhatwgSingleByteData.ibm866
    | singleTable Iso8859_2 = WhatwgSingleByteData.iso8859_2
    | singleTable Iso8859_3 = WhatwgSingleByteData.iso8859_3
    | singleTable Iso8859_4 = WhatwgSingleByteData.iso8859_4
    | singleTable Iso8859_5 = WhatwgSingleByteData.iso8859_5
    | singleTable Iso8859_6 = WhatwgSingleByteData.iso8859_6
    | singleTable Iso8859_7 = WhatwgSingleByteData.iso8859_7
    | singleTable Iso8859_8 = WhatwgSingleByteData.iso8859_8
    | singleTable Iso8859_8I = WhatwgSingleByteData.iso8859_8
    | singleTable Iso8859_10 = WhatwgSingleByteData.iso8859_10
    | singleTable Iso8859_13 = WhatwgSingleByteData.iso8859_13
    | singleTable Iso8859_14 = WhatwgSingleByteData.iso8859_14
    | singleTable Iso8859_15 = WhatwgSingleByteData.iso8859_15
    | singleTable Iso8859_16 = WhatwgSingleByteData.iso8859_16
    | singleTable Koi8R = WhatwgSingleByteData.koi8_r
    | singleTable Koi8U = WhatwgSingleByteData.koi8_u
    | singleTable Macintosh = WhatwgSingleByteData.macintosh
    | singleTable Windows874 = WhatwgSingleByteData.windows874
    | singleTable Windows1250 = WhatwgSingleByteData.windows1250
    | singleTable Windows1251 = WhatwgSingleByteData.windows1251
    | singleTable Windows1252 = WhatwgSingleByteData.windows1252
    | singleTable Windows1253 = WhatwgSingleByteData.windows1253
    | singleTable Windows1254 = WhatwgSingleByteData.windows1254
    | singleTable Windows1255 = WhatwgSingleByteData.windows1255
    | singleTable Windows1256 = WhatwgSingleByteData.windows1256
    | singleTable Windows1257 = WhatwgSingleByteData.windows1257
    | singleTable Windows1258 = WhatwgSingleByteData.windows1258
    | singleTable XMacCyrillic = WhatwgSingleByteData.x_mac_cyrillic
    | singleTable _ = ""

  fun isSingleByte Utf8 = false
    | isSingleByte Gbk = false
    | isSingleByte Gb18030 = false
    | isSingleByte Big5 = false
    | isSingleByte EucJp = false
    | isSingleByte Iso2022Jp = false
    | isSingleByte ShiftJis = false
    | isSingleByte EucKr = false
    | isSingleByte Replacement = false
    | isSingleByte Utf16BE = false
    | isSingleByte Utf16LE = false
    | isSingleByte XUserDefined = false
    | isSingleByte _ = true

  fun initialState Utf8 = STATE_UTF8 U8_INIT
    | initialState XUserDefined = STATE_XUSER
    | initialState Replacement = STATE_REPLACE false
    | initialState Utf16BE = STATE_UTF16 (U16_STATE (NONE, NONE))
    | initialState Utf16LE = STATE_UTF16 (U16_STATE (NONE, NONE))
    | initialState Gbk = STATE_GB GB_INIT
    | initialState Gb18030 = STATE_GB GB_INIT
    | initialState Big5 = STATE_BIG5 NONE
    | initialState ShiftJis = STATE_SJIS NONE
    | initialState EucJp = STATE_EUCJP EUCJP_INIT
    | initialState EucKr = STATE_EUCKR NONE
    | initialState Iso2022Jp = STATE_ISO2022JP (ISO_STATE (ISO_MODE_ASCII, NONE, NONE))
    | initialState enc =
        if isSingleByte enc then STATE_SINGLE (singleTable enc)
        else STATE_UTF8 U8_INIT

  fun decoderWith (enc, mode) = {
    enc = enc,
    mode = mode,
    offset = 0,
    st = initialState enc
  }

  fun decoder enc = decoderWith (enc, Replace)

  fun fail (offset, enc, msg) =
    raise WhatwgEncodingError {offset = offset, encoding = enc, message = msg}

  fun emitOrError (mode, offset, enc, msg, acc) =
    case mode of
      Fatal => fail (offset, enc, msg)
    | Replace => fffd :: acc

  fun decodeChunk (dec : decoder, slice : Word8VectorSlice.slice) : string * decoder =
    let
      val enc = #enc dec
      val mode = #mode dec
      val curOffset = ref (#offset dec)

      fun stepByte (b : int, st : codec_state, acc : string list) : codec_state * string list =
        case st of
          STATE_UTF8 u8st =>
            (case u8st of
               U8_INIT =>
                 if b <= 0x7F then
                   (STATE_UTF8 U8_INIT, String.str (Char.chr b) :: acc)
                 else if b >= 0xC2 andalso b <= 0xDF then
                   (STATE_UTF8 (U8_MORE (1, 0x80, 0xBF, b mod 0x20)), acc)
                 else if b >= 0xE0 andalso b <= 0xEF then
                   let
                     val lo = if b = 0xE0 then 0xA0 else 0x80
                     val hi = if b = 0xED then 0x9F else 0xBF
                   in
                     (STATE_UTF8 (U8_MORE (2, lo, hi, b mod 0x10)), acc)
                   end
                 else if b >= 0xF0 andalso b <= 0xF4 then
                   let
                     val lo = if b = 0xF0 then 0x90 else 0x80
                     val hi = if b = 0xF4 then 0x8F else 0xBF
                   in
                     (STATE_UTF8 (U8_MORE (3, lo, hi, b mod 0x08)), acc)
                   end
                 else
                   let val acc' = emitOrError (mode, !curOffset, enc, "invalid UTF-8 lead byte", acc)
                   in (STATE_UTF8 U8_INIT, acc') end
             | U8_MORE (needed, lo, hi, cp) =>
                 if b >= lo andalso b <= hi then
                   let
                     val cp' = cp * 64 + (b mod 64)
                   in
                     if needed = 1 then
                       (STATE_UTF8 U8_INIT, Utf8.encode cp' :: acc)
                     else
                       (STATE_UTF8 (U8_MORE (needed - 1, 0x80, 0xBF, cp')), acc)
                   end
                 else
                   (* Continuation mismatch: error on lead subpart, prepend b *)
                   let
                     val acc' = emitOrError (mode, !curOffset, enc, "invalid UTF-8 continuation byte", acc)
                   in
                     stepByte (b, STATE_UTF8 U8_INIT, acc')
                   end)

        | STATE_SINGLE table =>
            if b <= 0x7F then
              (st, String.str (Char.chr b) :: acc)
            else
              (case WhatwgSingleByteData.lookup (table, b) of
                 SOME cp => (st, Utf8.encode cp :: acc)
              | NONE =>
                   let val acc' = emitOrError (mode, !curOffset, enc, "unmapped byte in single-byte encoding", acc)
                   in (st, acc') end)

        | STATE_XUSER =>
            if b <= 0x7F then
              (st, String.str (Char.chr b) :: acc)
            else
              (st, Utf8.encode (0xF700 + b) :: acc)

        | STATE_REPLACE hasSeen =>
            if not hasSeen then
              let val acc' = emitOrError (mode, !curOffset, enc, "replacement encoding", acc)
              in (STATE_REPLACE true, acc') end
            else
              (st, acc)

        | STATE_UTF16 (U16_STATE (pendingByteOpt, pendingSurrOpt)) =>
            (case pendingByteOpt of
               NONE =>
                 (STATE_UTF16 (U16_STATE (SOME (Word8.fromInt b), pendingSurrOpt)), acc)
             | SOME b1 =>
                 let
                   val (lo, hi) =
                     case enc of
                       Utf16LE => (Word8.toInt b1, b)
                     | _ => (b, Word8.toInt b1)
                   val w = lo + hi * 256
                 in
                   case pendingSurrOpt of
                     NONE =>
                       if w >= 0xD800 andalso w <= 0xDBFF then
                         (STATE_UTF16 (U16_STATE (NONE, SOME w)), acc)
                       else if w >= 0xDC00 andalso w <= 0xDFFF then
                         let val acc' = emitOrError (mode, !curOffset, enc, "lone low surrogate in UTF-16", acc)
                         in (STATE_UTF16 (U16_STATE (NONE, NONE)), acc') end
                       else
                         (STATE_UTF16 (U16_STATE (NONE, NONE)), Utf8.encode w :: acc)
                   | SOME high =>
                       if w >= 0xDC00 andalso w <= 0xDFFF then
                         let
                           val cp = 0x10000 + (high - 0xD800) * 0x400 + (w - 0xDC00)
                         in
                           (STATE_UTF16 (U16_STATE (NONE, NONE)), Utf8.encode cp :: acc)
                         end
                       else
                         let
                           val acc' = emitOrError (mode, !curOffset, enc, "unpaired high surrogate in UTF-16", acc)
                         in
                           if w >= 0xD800 andalso w <= 0xDBFF then
                             (STATE_UTF16 (U16_STATE (NONE, SOME w)), acc')
                           else if w >= 0xDC00 andalso w <= 0xDFFF then
                             let val acc'' = emitOrError (mode, !curOffset, enc, "lone low surrogate in UTF-16", acc')
                             in (STATE_UTF16 (U16_STATE (NONE, NONE)), acc'') end
                           else
                             (STATE_UTF16 (U16_STATE (NONE, NONE)), Utf8.encode w :: acc')
                         end
                 end)

        | STATE_GB gbst =>
            (case gbst of
               GB_INIT =>
                 if b <= 0x7F then
                   (STATE_GB GB_INIT, String.str (Char.chr b) :: acc)
                 else if b = 0x80 then
                   (STATE_GB GB_INIT, Utf8.encode 0x20AC :: acc)
                 else if b >= 0x81 andalso b <= 0xFE then
                   (STATE_GB (GB_LEAD b), acc)
                 else
                   let val acc' = emitOrError (mode, !curOffset, enc, "invalid GB lead byte", acc)
                   in (STATE_GB GB_INIT, acc') end
             | GB_LEAD b1 =>
                 if b >= 0x30 andalso b <= 0x39 then
                   (STATE_GB (GB_4BYTE_2 (b1, b)), acc)
                 else if (b >= 0x40 andalso b <= 0x7E) orelse (b >= 0x80 andalso b <= 0xFE) then
                   let
                     val trailOffset = if b < 0x7F then 0x40 else 0x41
                     val ptr = (b1 - 0x81) * 190 + (b - trailOffset)
                     val cp = WhatwgCjkData.gb18030_2byteLookup ptr
                   in
                     if cp <> 0 then
                       (STATE_GB GB_INIT, Utf8.encode cp :: acc)
                     else
                       let val acc' = emitOrError (mode, !curOffset, enc, "unassigned GB pointer", acc)
                       in stepByte (b, STATE_GB GB_INIT, acc') end
                   end
                 else
                   let val acc' = emitOrError (mode, !curOffset, enc, "invalid GB trail byte", acc)
                   in stepByte (b, STATE_GB GB_INIT, acc') end
             | GB_4BYTE_2 (b1, b2) =>
                 if b >= 0x81 andalso b <= 0xFE then
                   (STATE_GB (GB_4BYTE_3 (b1, b2, b)), acc)
                 else
                   let
                     val acc' = emitOrError (mode, !curOffset, enc, "invalid GB 4-byte 3rd byte", acc)
                     val (st1, acc1) = stepByte (b2, STATE_GB GB_INIT, acc')
                   in
                     stepByte (b, st1, acc1)
                   end
             | GB_4BYTE_3 (b1, b2, b3) =>
                 if b >= 0x30 andalso b <= 0x39 then
                   let
                     val ptr = (((b1 - 0x81) * 10 + (b2 - 0x30)) * 126 + (b3 - 0x81)) * 10 + (b - 0x30)
                   in
                     case WhatwgCjkData.gb18030_4byte_lookup ptr of
                       SOME cp => (STATE_GB GB_INIT, Utf8.encode cp :: acc)
                     | NONE =>
                         let
                           val acc' = emitOrError (mode, !curOffset, enc, "invalid GB 4-byte pointer", acc)
                           val (st1, acc1) = stepByte (b2, STATE_GB GB_INIT, acc')
                           val (st2, acc2) = stepByte (b3, st1, acc1)
                         in
                           stepByte (b, st2, acc2)
                         end
                   end
                 else
                   let
                     val acc' = emitOrError (mode, !curOffset, enc, "invalid GB 4-byte 4th byte", acc)
                     val (st1, acc1) = stepByte (b2, STATE_GB GB_INIT, acc')
                     val (st2, acc2) = stepByte (b3, st1, acc1)
                   in
                     stepByte (b, st2, acc2)
                   end)

        | STATE_BIG5 leadOpt =>
            (case leadOpt of
               NONE =>
                 if b <= 0x7F then
                   (STATE_BIG5 NONE, String.str (Char.chr b) :: acc)
                 else if b >= 0x81 andalso b <= 0xFE then
                   (STATE_BIG5 (SOME b), acc)
                 else
                   let val acc' = emitOrError (mode, !curOffset, enc, "invalid Big5 lead byte", acc)
                   in (STATE_BIG5 NONE, acc') end
             | SOME b1 =>
                 if (b >= 0x40 andalso b <= 0x7E) orelse (b >= 0xA1 andalso b <= 0xFE) then
                   let
                     val trailOffset = if b < 0x7F then 0x40 else 0x62
                     val ptr = (b1 - 0x81) * 157 + (b - trailOffset)
                   in
                     if ptr = 1133 then
                       (STATE_BIG5 NONE, Utf8.encode 0x00CA ^ Utf8.encode 0x0304 :: acc)
                     else if ptr = 1135 then
                       (STATE_BIG5 NONE, Utf8.encode 0x00CA ^ Utf8.encode 0x030C :: acc)
                     else if ptr = 1164 then
                       (STATE_BIG5 NONE, Utf8.encode 0x00EA ^ Utf8.encode 0x0304 :: acc)
                     else if ptr = 1166 then
                       (STATE_BIG5 NONE, Utf8.encode 0x00EA ^ Utf8.encode 0x030C :: acc)
                     else
                       let val cp = WhatwgCjkData.big5Lookup ptr in
                         if cp <> 0 then
                           (STATE_BIG5 NONE, Utf8.encode cp :: acc)
                         else
                           let val acc' = emitOrError (mode, !curOffset, enc, "unassigned Big5 pointer", acc)
                           in stepByte (b, STATE_BIG5 NONE, acc') end
                       end
                   end
                 else
                   let val acc' = emitOrError (mode, !curOffset, enc, "invalid Big5 trail byte", acc)
                   in stepByte (b, STATE_BIG5 NONE, acc') end)

        | STATE_SJIS leadOpt =>
            (case leadOpt of
               NONE =>
                 if b <= 0x7F then
                   (STATE_SJIS NONE, String.str (Char.chr b) :: acc)
                 else if b >= 0xA1 andalso b <= 0xDF then
                   (STATE_SJIS NONE, Utf8.encode (0xFF61 + b - 0xA1) :: acc)
                 else if (b >= 0x81 andalso b <= 0x9F) orelse (b >= 0xE0 andalso b <= 0xFC) then
                   (STATE_SJIS (SOME b), acc)
                 else
                   let val acc' = emitOrError (mode, !curOffset, enc, "invalid Shift_JIS lead byte", acc)
                   in (STATE_SJIS NONE, acc') end
             | SOME b1 =>
                 if (b >= 0x40 andalso b <= 0x7E) orelse (b >= 0x80 andalso b <= 0xFC) then
                   let
                     val leadOffset = if b1 < 0xA0 then 0x81 else 0xC1
                     val trailOffset = if b < 0x7F then 0x40 else 0x41
                     val ptr = (b1 - leadOffset) * 188 + (b - trailOffset)
                   in
                     if ptr >= 8272 andalso ptr <= 8835 then
                       (STATE_SJIS NONE, Utf8.encode (0xE000 + ptr - 8272) :: acc)
                     else
                       let val cp = WhatwgCjkData.jis0208Lookup ptr in
                         if cp <> 0 then
                           (STATE_SJIS NONE, Utf8.encode cp :: acc)
                         else
                           let val acc' = emitOrError (mode, !curOffset, enc, "unassigned Shift_JIS pointer", acc)
                           in stepByte (b, STATE_SJIS NONE, acc') end
                       end
                   end
                 else
                   let val acc' = emitOrError (mode, !curOffset, enc, "invalid Shift_JIS trail byte", acc)
                   in stepByte (b, STATE_SJIS NONE, acc') end)

        | STATE_EUCJP eucst =>
            (case eucst of
               EUCJP_INIT =>
                 if b <= 0x7F then
                   (STATE_EUCJP EUCJP_INIT, String.str (Char.chr b) :: acc)
                 else if b = 0x8E then
                   (STATE_EUCJP EUCJP_KANA, acc)
                 else if b = 0x8F then
                   (STATE_EUCJP EUCJP_0212_1, acc)
                 else if b >= 0xA1 andalso b <= 0xFE then
                   (STATE_EUCJP (EUCJP_LEAD b), acc)
                 else
                   let val acc' = emitOrError (mode, !curOffset, enc, "invalid EUC-JP lead byte", acc)
                   in (STATE_EUCJP EUCJP_INIT, acc') end
             | EUCJP_KANA =>
                 if b >= 0xA1 andalso b <= 0xDF then
                   (STATE_EUCJP EUCJP_INIT, Utf8.encode (0xFF61 + b - 0xA1) :: acc)
                 else
                   let val acc' = emitOrError (mode, !curOffset, enc, "invalid EUC-JP kana byte", acc)
                   in stepByte (b, STATE_EUCJP EUCJP_INIT, acc') end
             | EUCJP_LEAD b1 =>
                 if b >= 0xA1 andalso b <= 0xFE then
                   let
                     val ptr = (b1 - 0xA1) * 94 + (b - 0xA1)
                     val cp = WhatwgCjkData.jis0208Lookup ptr
                   in
                     if cp <> 0 then
                       (STATE_EUCJP EUCJP_INIT, Utf8.encode cp :: acc)
                     else
                       let val acc' = emitOrError (mode, !curOffset, enc, "unassigned EUC-JP jis0208 pointer", acc)
                       in stepByte (b, STATE_EUCJP EUCJP_INIT, acc') end
                   end
                 else
                   let val acc' = emitOrError (mode, !curOffset, enc, "invalid EUC-JP jis0208 trail byte", acc)
                   in stepByte (b, STATE_EUCJP EUCJP_INIT, acc') end
             | EUCJP_0212_1 =>
                 if b >= 0xA1 andalso b <= 0xFE then
                   (STATE_EUCJP (EUCJP_0212_2 b), acc)
                 else
                   let val acc' = emitOrError (mode, !curOffset, enc, "invalid EUC-JP jis0212 lead byte", acc)
                   in stepByte (b, STATE_EUCJP EUCJP_INIT, acc') end
             | EUCJP_0212_2 b2 =>
                 if b >= 0xA1 andalso b <= 0xFE then
                   let
                     val ptr = (b2 - 0xA1) * 94 + (b - 0xA1)
                     val cp = WhatwgCjkData.jis0212Lookup ptr
                   in
                     if cp <> 0 then
                       (STATE_EUCJP EUCJP_INIT, Utf8.encode cp :: acc)
                     else
                       let
                         val acc' = emitOrError (mode, !curOffset, enc, "unassigned EUC-JP jis0212 pointer", acc)
                         val (st1, acc1) = stepByte (b2, STATE_EUCJP EUCJP_INIT, acc')
                       in
                         stepByte (b, st1, acc1)
                       end
                   end
                 else
                   let
                     val acc' = emitOrError (mode, !curOffset, enc, "invalid EUC-JP jis0212 trail byte", acc)
                     val (st1, acc1) = stepByte (b2, STATE_EUCJP EUCJP_INIT, acc')
                   in
                     stepByte (b, st1, acc1)
                   end)

        | STATE_EUCKR leadOpt =>
            (case leadOpt of
               NONE =>
                 if b <= 0x7F then
                   (STATE_EUCKR NONE, String.str (Char.chr b) :: acc)
                 else if b >= 0x81 andalso b <= 0xFE then
                   (STATE_EUCKR (SOME b), acc)
                 else
                   let val acc' = emitOrError (mode, !curOffset, enc, "invalid EUC-KR lead byte", acc)
                   in (STATE_EUCKR NONE, acc') end
             | SOME b1 =>
                 if b >= 0x41 andalso b <= 0xFE then
                   let
                     val ptr = (b1 - 0x81) * 190 + (b - 0x41)
                     val cp = WhatwgCjkData.euckrLookup ptr
                   in
                     if cp <> 0 then
                       (STATE_EUCKR NONE, Utf8.encode cp :: acc)
                     else
                       let val acc' = emitOrError (mode, !curOffset, enc, "unassigned EUC-KR pointer", acc)
                       in stepByte (b, STATE_EUCKR NONE, acc') end
                   end
                 else
                   let val acc' = emitOrError (mode, !curOffset, enc, "invalid EUC-KR trail byte", acc)
                   in stepByte (b, STATE_EUCKR NONE, acc') end)

        | STATE_ISO2022JP (ISO_STATE (imode, leadOpt, escOpt)) =>
            (case escOpt of
               SOME 1 => (* ESC seen *)
                 if b = 0x24 then (* ESC $ *)
                   (STATE_ISO2022JP (ISO_STATE (imode, leadOpt, SOME 2)), acc)
                 else if b = 0x28 then (* ESC ( *)
                   (STATE_ISO2022JP (ISO_STATE (imode, leadOpt, SOME 3)), acc)
                 else
                   let val acc' = emitOrError (mode, !curOffset, enc, "invalid ISO-2022-JP escape sequence", acc)
                   in stepByte (b, STATE_ISO2022JP (ISO_STATE (imode, leadOpt, NONE)), acc') end
             | SOME 2 => (* ESC $ seen *)
                 if b = 0x40 orelse b = 0x42 then (* ESC $ @ or ESC $ B *)
                   (STATE_ISO2022JP (ISO_STATE (ISO_MODE_JIS0208, NONE, NONE)), acc)
                 else
                   let val acc' = emitOrError (mode, !curOffset, enc, "invalid ISO-2022-JP escape sequence", acc)
                   in stepByte (b, STATE_ISO2022JP (ISO_STATE (imode, leadOpt, NONE)), acc') end
             | SOME 3 => (* ESC ( seen *)
                 if b = 0x42 then (* ESC ( B: ASCII *)
                   (STATE_ISO2022JP (ISO_STATE (ISO_MODE_ASCII, NONE, NONE)), acc)
                 else if b = 0x4A then (* ESC ( J: Roman *)
                   (STATE_ISO2022JP (ISO_STATE (ISO_MODE_ROMAN, NONE, NONE)), acc)
                 else if b = 0x49 then (* ESC ( I: Katakana *)
                   (STATE_ISO2022JP (ISO_STATE (ISO_MODE_KATAKANA, NONE, NONE)), acc)
                 else
                   let val acc' = emitOrError (mode, !curOffset, enc, "invalid ISO-2022-JP escape sequence", acc)
                   in stepByte (b, STATE_ISO2022JP (ISO_STATE (imode, leadOpt, NONE)), acc') end
             | SOME _ =>
                 let val acc' = emitOrError (mode, !curOffset, enc, "invalid ISO-2022-JP escape sequence", acc)
                 in stepByte (b, STATE_ISO2022JP (ISO_STATE (imode, leadOpt, NONE)), acc') end
             | NONE =>
                 if b = 0x1B then
                   (STATE_ISO2022JP (ISO_STATE (imode, leadOpt, SOME 1)), acc)
                 else
                   (case imode of
                      ISO_MODE_ASCII =>
                        if b <= 0x7F then
                          (st, String.str (Char.chr b) :: acc)
                        else
                          let val acc' = emitOrError (mode, !curOffset, enc, "non-ASCII in ISO-2022-JP ASCII mode", acc)
                          in (st, acc') end
                    | ISO_MODE_ROMAN =>
                        if b = 0x5C then
                          (st, Utf8.encode 0x00A5 :: acc) (* U+00A5 Yen *)
                        else if b = 0x7E then
                          (st, Utf8.encode 0x203E :: acc) (* U+203E Overline *)
                        else if b <= 0x7F then
                          (st, String.str (Char.chr b) :: acc)
                        else
                          let val acc' = emitOrError (mode, !curOffset, enc, "non-ASCII in ISO-2022-JP Roman mode", acc)
                          in (st, acc') end
                    | ISO_MODE_KATAKANA =>
                        if b >= 0x21 andalso b <= 0x5F then
                          (st, Utf8.encode (0xFF61 + b - 0x21) :: acc)
                        else
                          let val acc' = emitOrError (mode, !curOffset, enc, "invalid katakana byte in ISO-2022-JP", acc)
                          in (st, acc') end
                    | ISO_MODE_JIS0208 =>
                        (case leadOpt of
                           NONE =>
                             if b = 0x0A then
                               (* Line feed in JIS0208 mode switches to ASCII mode per WHATWG *)
                               (STATE_ISO2022JP (ISO_STATE (ISO_MODE_ASCII, NONE, NONE)), String.str #"\n" :: acc)
                             else if b >= 0x21 andalso b <= 0x7E then
                               (STATE_ISO2022JP (ISO_STATE (ISO_MODE_JIS0208, SOME b, NONE)), acc)
                             else
                               let val acc' = emitOrError (mode, !curOffset, enc, "invalid JIS0208 lead byte in ISO-2022-JP", acc)
                               in (st, acc') end
                         | SOME b1 =>
                             if b >= 0x21 andalso b <= 0x7E then
                               let
                                 val ptr = (b1 - 0x21) * 94 + (b - 0x21)
                                 val cp = WhatwgCjkData.jis0208Lookup ptr
                               in
                                 if cp <> 0 then
                                   (STATE_ISO2022JP (ISO_STATE (ISO_MODE_JIS0208, NONE, NONE)), Utf8.encode cp :: acc)
                                 else
                                   let val acc' = emitOrError (mode, !curOffset, enc, "unassigned JIS0208 pointer in ISO-2022-JP", acc)
                                   in (STATE_ISO2022JP (ISO_STATE (ISO_MODE_JIS0208, NONE, NONE)), acc') end
                               end
                             else
                               let val acc' = emitOrError (mode, !curOffset, enc, "invalid JIS0208 trail byte in ISO-2022-JP", acc)
                               in stepByte (b, STATE_ISO2022JP (ISO_STATE (ISO_MODE_JIS0208, NONE, NONE)), acc') end)))

      val len = Word8VectorSlice.length slice
      fun loop (i, st, acc) =
        if i >= len then (st, acc)
        else
          let
            val w = Word8VectorSlice.sub (slice, i)
            val b = Word8.toInt w
            val _ = curOffset := #offset dec + i
            val (st', acc') = stepByte (b, st, acc)
          in
            loop (i + 1, st', acc')
          end

      val (finalSt, accList) = loop (0, #st dec, [])
      val chunkStr = String.concat (rev accList)
      val newDec = {
        enc = enc,
        mode = mode,
        offset = #offset dec + len,
        st = finalSt
      }
    in
      (chunkStr, newDec)
    end

  fun finishDecode (dec : decoder) : string =
    let
      val enc = #enc dec
      val mode = #mode dec
      val off = #offset dec
      fun err msg =
        case mode of
          Fatal => fail (off, enc, msg)
        | Replace => fffd
    in
      case #st dec of
        STATE_UTF8 u8st =>
          (case u8st of
             U8_INIT => ""
           | U8_MORE _ => err "truncated UTF-8 sequence")
      | STATE_SINGLE _ => ""
      | STATE_XUSER => ""
      | STATE_REPLACE _ => ""
      | STATE_UTF16 (U16_STATE (bOpt, surrOpt)) =>
          if bOpt <> NONE orelse surrOpt <> NONE then err "truncated UTF-16 stream"
          else ""
      | STATE_GB gbst =>
          (case gbst of
             GB_INIT => ""
           | GB_LEAD _ => err "truncated GB multi-byte sequence"
           | GB_4BYTE_2 (b1, b2) =>
               (case mode of
                  Fatal => fail (off, enc, "truncated GB 4-byte sequence")
                | Replace => fffd ^ String.str (Char.chr b2))
           | GB_4BYTE_3 (b1, b2, b3) =>
               (case mode of
                  Fatal => fail (off, enc, "truncated GB 4-byte sequence")
                | Replace => fffd ^ String.str (Char.chr b2) ^ fffd))
      | STATE_BIG5 leadOpt =>
          (case leadOpt of
             NONE => ""
           | SOME _ => err "truncated Big5 sequence")
      | STATE_SJIS leadOpt =>
          (case leadOpt of
             NONE => ""
           | SOME _ => err "truncated Shift_JIS sequence")
      | STATE_EUCJP eucst =>
          (case eucst of
             EUCJP_INIT => ""
           | _ => err "truncated EUC-JP sequence")
      | STATE_EUCKR leadOpt =>
          (case leadOpt of
             NONE => ""
           | SOME _ => err "truncated EUC-KR sequence")
      | STATE_ISO2022JP (ISO_STATE (_, leadOpt, escOpt)) =>
          if leadOpt <> NONE orelse escOpt <> NONE then err "truncated ISO-2022-JP sequence"
          else ""
    end

  fun decodeBytes (enc, bytes) =
    let
      val dec = decoder enc
      val (s, dec') = decodeChunk (dec, Word8VectorSlice.full bytes)
    in
      s ^ finishDecode dec'
    end

  fun decodeBytesWith (enc, mode, bytes) =
    let
      val dec = decoderWith (enc, mode)
      val (s, dec') = decodeChunk (dec, Word8VectorSlice.full bytes)
    in
      s ^ finishDecode dec'
    end

  fun decodeWithBom (enc, bytes) =
    let
      val slice = Word8VectorSlice.full bytes
    in
      case sniffBom slice of
        SOME (bomEnc, skip) =>
          let
            val rest = Word8VectorSlice.subslice (slice, skip, NONE)
            val dec = decoder bomEnc
            val (s, dec') = decodeChunk (dec, rest)
          in
            (bomEnc, s ^ finishDecode dec')
          end
      | NONE =>
          let
            val dec = decoder enc
            val (s, dec') = decodeChunk (dec, slice)
          in
            (enc, s ^ finishDecode dec')
          end
    end

  (* Reverse lookup caches for encoders *)
  fun makeSingleRev table =
    let
      val memo = ref NONE
    in
      fn () =>
        case !memo of
          SOME v => v
        | NONE =>
            let val v = WhatwgSingleByteData.makeReverseTable table
            in memo := SOME v; v end
    end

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

  fun makeCjkRev (maxPtr : int, lookup : int -> int) =
    let
      val memo = ref NONE
    in
      fn () =>
        case !memo of
          SOME v => v
        | NONE =>
            let
              fun collect (p, acc) =
                if p >= maxPtr then acc
                else
                  let val cp = lookup p in
                    if cp <> 0 then collect (p + 1, (cp, p) :: acc)
                    else collect (p + 1, acc)
                  end
              val pairs = WhatwgSingleByteData.sortPairs (collect (0, []))
            in
              let val v = Vector.fromList pairs in memo := SOME v; v end
            end
    end

  val revJis0208 = makeCjkRev (8836, WhatwgCjkData.jis0208Lookup)
  val revJis0212 = makeCjkRev (8836, WhatwgCjkData.jis0212Lookup)
  val revEuckr = makeCjkRev (23940, WhatwgCjkData.euckrLookup)
  val revGb18030 = makeCjkRev (23940, WhatwgCjkData.gb18030_2byteLookup)
  val revBig5 = makeCjkRev (19782, WhatwgCjkData.big5Lookup)

  fun bsearchRev (vec : (int * int) vector, target : int) : int option =
    let
      fun search (lo, hi) =
        if lo > hi then NONE
        else
          let
            val mid = lo + (hi - lo) div 2
            val (cp, ptr) = Vector.sub (vec, mid)
          in
            if cp = target then SOME ptr
            else if target < cp then search (lo, mid - 1)
            else search (mid + 1, hi)
          end
    in
      search (0, Vector.length vec - 1)
    end

  fun encodeString (enc : encoding, mode : encode_error_mode, s : string) : Word8Vector.vector =
    let
      val n = size s
      val outBytes = ref ([] : Word8.word list)
      fun emitByte w = outBytes := w :: (!outBytes)
      fun emitWord8 i = emitByte (Word8.fromInt i)
      fun emitBytes (b1, b2) = (emitWord8 b1; emitWord8 b2)
      fun emit4Bytes (b1, b2, b3, b4) = (emitWord8 b1; emitWord8 b2; emitWord8 b3; emitWord8 b4)

      fun handleError (off, cp) =
        case mode of
          EncodeFatal => fail (off, enc, "character cannot be encoded in target encoding")
        | EncodeHtmlNumeric =>
            let
              val ent = "&#" ^ Int.toString cp ^ ";"
              fun emitChars i =
                if i >= size ent then ()
                else (emitWord8 (Char.ord (String.sub (ent, i))); emitChars (i + 1))
            in
              emitChars 0
            end

      fun encodeOne (off, cp) =
        case enc of
          Utf8 =>
            let val chunk = Utf8.encode cp in
              let fun loop i =
                if i >= size chunk then ()
                else (emitWord8 (Char.ord (String.sub (chunk, i))); loop (i + 1))
              in loop 0 end
            end

        | Utf16BE =>
            if cp <= 0xFFFF then
              emitBytes (cp div 256, cp mod 256)
            else
              let
                val cp' = cp - 0x10000
                val high = 0xD800 + (cp' div 0x400)
                val low = 0xDC00 + (cp' mod 0x400)
              in
                emitBytes (high div 256, high mod 256);
                emitBytes (low div 256, low mod 256)
              end

        | Utf16LE =>
            if cp <= 0xFFFF then
              emitBytes (cp mod 256, cp div 256)
            else
              let
                val cp' = cp - 0x10000
                val high = 0xD800 + (cp' div 0x400)
                val low = 0xDC00 + (cp' mod 0x400)
              in
                emitBytes (high mod 256, high div 256);
                emitBytes (low mod 256, low div 256)
              end

        | XUserDefined =>
            if cp <= 0x7F then emitWord8 cp
            else if cp >= 0xF780 andalso cp <= 0xF7FF then emitWord8 (cp - 0xF700)
            else handleError (off, cp)

        | Replacement =>
            handleError (off, cp)

        | Gbk =>
            if cp <= 0x7F then emitWord8 cp
            else if cp = 0xE5E5 then handleError (off, cp)
            else
              (case bsearchRev (revGb18030 (), cp) of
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
            else if cp = 0x20AC then emitWord8 0x80
            else
              (case bsearchRev (revGb18030 (), cp) of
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
              (case bsearchRev (revBig5 (), cp) of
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
            if cp <= 0x7F then emitWord8 cp
            else if cp = 0x00A5 then emitWord8 0x5C
            else if cp = 0x203E then emitWord8 0x7E
            else if cp >= 0xFF61 andalso cp <= 0xFF9F then emitWord8 (0xA1 + cp - 0xFF61)
            else if cp >= 0xE000 andalso cp <= 0xE22B then
              let
                val ptr = cp - 0xE000 + 8272
                val lead = ptr div 188
                val leadByte = if lead < 0x1F then lead + 0x81 else lead + 0xC1
                val trail = ptr mod 188
                val trailByte = if trail < 0x3F then trail + 0x40 else trail + 0x41
              in
                emitBytes (leadByte, trailByte)
              end
            else
              (case bsearchRev (revJis0208 (), cp) of
                 SOME ptr =>
                   if ptr < 8272 then
                     let
                       val lead = ptr div 188
                       val leadByte = if lead < 0x1F then lead + 0x81 else lead + 0xC1
                       val trail = ptr mod 188
                       val trailByte = if trail < 0x3F then trail + 0x40 else trail + 0x41
                     in
                       emitBytes (leadByte, trailByte)
                     end
                   else handleError (off, cp)
              | NONE => handleError (off, cp))

        | EucJp =>
            if cp <= 0x7F then emitWord8 cp
            else if cp = 0x00A5 then emitWord8 0x5C
            else if cp = 0x203E then emitWord8 0x7E
            else if cp >= 0xFF61 andalso cp <= 0xFF9F then
              emitBytes (0x8E, 0xA1 + cp - 0xFF61)
            else
              (case bsearchRev (revJis0208 (), cp) of
                 SOME ptr =>
                   let
                     val lead = ptr div 94 + 0xA1
                     val trail = ptr mod 94 + 0xA1
                   in
                     emitBytes (lead, trail)
                   end
              | NONE =>
                   (case bsearchRev (revJis0212 (), cp) of
                      SOME ptr =>
                        let
                          val lead = ptr div 94 + 0xA1
                          val trail = ptr mod 94 + 0xA1
                        in
                          emitWord8 0x8F;
                          emitBytes (lead, trail)
                        end
              | NONE => handleError (off, cp)))

        | EucKr =>
            if cp <= 0x7F then emitWord8 cp
            else
              (case bsearchRev (revEuckr (), cp) of
                 SOME ptr =>
                   let
                     val lead = ptr div 190 + 0x81
                     val trail = ptr mod 190 + 0x41
                   in
                     emitBytes (lead, trail)
                   end
              | NONE => handleError (off, cp))

        | Iso2022Jp =>
            (* Simplified pure ISO-2022-JP encoder: ASCII or JIS0208 with escapes *)
            if cp <= 0x7F then emitWord8 cp
            else if cp = 0x00A5 then (emitBytes (0x1B, 0x28); emitBytes (0x4A, 0x5C); emitBytes (0x1B, 0x28); emitWord8 0x42)
            else if cp = 0x203E then (emitBytes (0x1B, 0x28); emitBytes (0x4A, 0x7E); emitBytes (0x1B, 0x28); emitWord8 0x42)
            else
              (case bsearchRev (revJis0208 (), cp) of
                 SOME ptr =>
                   let
                     val lead = ptr div 94 + 0x21
                     val trail = ptr mod 94 + 0x21
                   in
                     emitBytes (0x1B, 0x24); emitWord8 0x42; (* ESC $ B *)
                     emitBytes (lead, trail);
                     emitBytes (0x1B, 0x28); emitWord8 0x42  (* ESC ( B *)
                   end
              | NONE => handleError (off, cp))

        | singleEnc =>
            if cp <= 0x7F then emitWord8 cp
            else
              (case WhatwgSingleByteData.reverseLookup (getSingleRev singleEnc, cp) of
                 SOME b => emitWord8 b
              | NONE => handleError (off, cp))

      (* Big5 check for 2-codepoint sequences *)
      fun scan (i, curOff) =
        if i >= n then ()
        else
          case Utf8.decode (s, i) of
            SOME (cp, len) =>
              if enc = Big5 andalso (cp = 0x00CA orelse cp = 0x00EA) andalso (i + len < n) then
                case Utf8.decode (s, i + len) of
                  SOME (cp2, len2) =>
                    let
                      val optPtr =
                        if cp = 0x00CA andalso cp2 = 0x0304 then SOME 1133
                        else if cp = 0x00CA andalso cp2 = 0x030C then SOME 1135
                        else if cp = 0x00EA andalso cp2 = 0x0304 then SOME 1164
                        else if cp = 0x00EA andalso cp2 = 0x030C then SOME 1166
                        else NONE
                    in
                      case optPtr of
                        SOME ptr =>
                          let
                            val lead = ptr div 157 + 0x81
                            val trail = ptr mod 157
                            val trailByte = if trail < 63 then trail + 0x40 else trail + 0x62
                          in
                            emitBytes (lead, trailByte);
                            scan (i + len + len2, curOff + len + len2)
                          end
              | NONE =>
                          (encodeOne (curOff, cp); scan (i + len, curOff + len))
                    end
              | NONE =>
                    (encodeOne (curOff, cp); scan (i + len, curOff + len))
              else
                (encodeOne (curOff, cp); scan (i + len, curOff + len))
          | NONE =>
              (* Invalid UTF-8 in input string *)
              (handleError (curOff, 0xFFFD); scan (i + 1, curOff + 1))
    in
      scan (0, 0);
      Word8Vector.fromList (rev (!outBytes))
    end
end
