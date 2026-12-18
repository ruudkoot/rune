(* WHATWG Encoding Standard compatibility facade over EncodingCore. *)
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
    | Windows874 | Windows1250 | Windows1251 | Windows1252 | Windows1253
    | Windows1254 | Windows1255 | Windows1256 | Windows1257 | Windows1258
    | XMacCyrillic
    | Gbk | Gb18030 | Big5 | EucJp | Iso2022Jp | ShiftJis | EucKr
    | Replacement | Utf16BE | Utf16LE | XUserDefined

  datatype error_mode = Replace | Fatal
  datatype encode_error_mode = EncodeFatal | EncodeHtmlNumeric

  exception WhatwgEncodingError of {
    offset : int,
    encoding : encoding,
    message : string
  }

  fun toCore Utf8 = EncodingCore.Utf8
    | toCore Ibm866 = EncodingCore.Ibm866
    | toCore Iso8859_2 = EncodingCore.Iso8859_2
    | toCore Iso8859_3 = EncodingCore.Iso8859_3
    | toCore Iso8859_4 = EncodingCore.Iso8859_4
    | toCore Iso8859_5 = EncodingCore.Iso8859_5
    | toCore Iso8859_6 = EncodingCore.Iso8859_6
    | toCore Iso8859_7 = EncodingCore.Iso8859_7
    | toCore Iso8859_8 = EncodingCore.Iso8859_8
    | toCore Iso8859_8I = EncodingCore.Iso8859_8I
    | toCore Iso8859_10 = EncodingCore.Iso8859_10
    | toCore Iso8859_13 = EncodingCore.Iso8859_13
    | toCore Iso8859_14 = EncodingCore.Iso8859_14
    | toCore Iso8859_15 = EncodingCore.Iso8859_15
    | toCore Iso8859_16 = EncodingCore.Iso8859_16
    | toCore Koi8R = EncodingCore.Koi8R
    | toCore Koi8U = EncodingCore.Koi8U
    | toCore Macintosh = EncodingCore.Macintosh
    | toCore Windows874 = EncodingCore.Windows874
    | toCore Windows1250 = EncodingCore.Windows1250
    | toCore Windows1251 = EncodingCore.Windows1251
    | toCore Windows1252 = EncodingCore.Windows1252
    | toCore Windows1253 = EncodingCore.Windows1253
    | toCore Windows1254 = EncodingCore.Windows1254
    | toCore Windows1255 = EncodingCore.Windows1255
    | toCore Windows1256 = EncodingCore.Windows1256
    | toCore Windows1257 = EncodingCore.Windows1257
    | toCore Windows1258 = EncodingCore.Windows1258
    | toCore XMacCyrillic = EncodingCore.XMacCyrillic
    | toCore Gbk = EncodingCore.Gbk
    | toCore Gb18030 = EncodingCore.Gb18030
    | toCore Big5 = EncodingCore.Big5
    | toCore EucJp = EncodingCore.EucJp
    | toCore Iso2022Jp = EncodingCore.Iso2022Jp
    | toCore ShiftJis = EncodingCore.ShiftJis
    | toCore EucKr = EncodingCore.EucKr
    | toCore Replacement = EncodingCore.Replacement
    | toCore Utf16BE = EncodingCore.Utf16BE
    | toCore Utf16LE = EncodingCore.Utf16LE
    | toCore XUserDefined = EncodingCore.XUserDefined

  fun fromCore EncodingCore.Utf8 = Utf8
    | fromCore EncodingCore.Ibm866 = Ibm866
    | fromCore EncodingCore.Iso8859_2 = Iso8859_2
    | fromCore EncodingCore.Iso8859_3 = Iso8859_3
    | fromCore EncodingCore.Iso8859_4 = Iso8859_4
    | fromCore EncodingCore.Iso8859_5 = Iso8859_5
    | fromCore EncodingCore.Iso8859_6 = Iso8859_6
    | fromCore EncodingCore.Iso8859_7 = Iso8859_7
    | fromCore EncodingCore.Iso8859_8 = Iso8859_8
    | fromCore EncodingCore.Iso8859_8I = Iso8859_8I
    | fromCore EncodingCore.Iso8859_10 = Iso8859_10
    | fromCore EncodingCore.Iso8859_13 = Iso8859_13
    | fromCore EncodingCore.Iso8859_14 = Iso8859_14
    | fromCore EncodingCore.Iso8859_15 = Iso8859_15
    | fromCore EncodingCore.Iso8859_16 = Iso8859_16
    | fromCore EncodingCore.Koi8R = Koi8R
    | fromCore EncodingCore.Koi8U = Koi8U
    | fromCore EncodingCore.Macintosh = Macintosh
    | fromCore EncodingCore.Windows874 = Windows874
    | fromCore EncodingCore.Windows1250 = Windows1250
    | fromCore EncodingCore.Windows1251 = Windows1251
    | fromCore EncodingCore.Windows1252 = Windows1252
    | fromCore EncodingCore.Windows1253 = Windows1253
    | fromCore EncodingCore.Windows1254 = Windows1254
    | fromCore EncodingCore.Windows1255 = Windows1255
    | fromCore EncodingCore.Windows1256 = Windows1256
    | fromCore EncodingCore.Windows1257 = Windows1257
    | fromCore EncodingCore.Windows1258 = Windows1258
    | fromCore EncodingCore.XMacCyrillic = XMacCyrillic
    | fromCore EncodingCore.Gbk = Gbk
    | fromCore EncodingCore.Gb18030 = Gb18030
    | fromCore EncodingCore.Big5 = Big5
    | fromCore EncodingCore.EucJp = EucJp
    | fromCore EncodingCore.Iso2022Jp = Iso2022Jp
    | fromCore EncodingCore.ShiftJis = ShiftJis
    | fromCore EncodingCore.EucKr = EucKr
    | fromCore EncodingCore.Replacement = Replacement
    | fromCore EncodingCore.Utf16BE = Utf16BE
    | fromCore EncodingCore.Utf16LE = Utf16LE
    | fromCore EncodingCore.XUserDefined = XUserDefined
    | fromCore EncodingCore.MacRoman = Macintosh
    | fromCore _ = Windows1252

  fun toCoreErr Replace = EncodingCore.Replace
    | toCoreErr Fatal = EncodingCore.Strict

  fun toCoreEncErr EncodeFatal = EncodingCore.EncodeFatal
    | toCoreEncErr EncodeHtmlNumeric = EncodingCore.EncodeHtmlNumeric

  fun wrap f x =
    f x handle EncodingCore.CoreError {offset, scheme, message} =>
      raise WhatwgEncodingError {offset = offset, encoding = fromCore scheme, message = message}

  fun fromLabel s = Option.map fromCore (EncodingCore.fromWhatwgLabel s)
  fun name e = EncodingCore.name (toCore e)
  fun isAsciiCompatible e = EncodingCore.isAsciiCompatible (toCore e)

  fun sniffBom slice =
    case EncodingCore.sniffWhatwgBom slice of
      SOME (s, n) => SOME (fromCore s, n)
    | NONE => NONE

  type decoder = EncodingCore.decoder

  fun decoderWith (e, m) = EncodingCore.decoderWith (toCore e, toCoreErr m)
  fun decoder e = EncodingCore.decoderWith (toCore e, EncodingCore.Replace)
  fun decodeChunk arg = wrap EncodingCore.decodeChunk arg
  fun finishDecode d = wrap EncodingCore.finishDecode d
  fun decodeBytes (e, bytes) = wrap EncodingCore.decodeBytesWith (toCore e, EncodingCore.Replace, bytes)
  fun decodeBytesWith (e, m, bytes) = wrap EncodingCore.decodeBytesWith (toCore e, toCoreErr m, bytes)

  fun decodeWithBom (e, bytes) =
    let val (det, text) = wrap EncodingCore.decodeWhatwgWithBom (toCore e, bytes)
    in (fromCore det, text) end

  fun encodeString (e, m, s) =
    wrap EncodingCore.encodeStringWith (toCore e, toCoreEncErr m, s)
end
