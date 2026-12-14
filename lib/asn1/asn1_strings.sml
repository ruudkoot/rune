(* Internal ITU-T X.680 restricted character-string validators and codecs
   reusing lib/unicode (Utf8) and lib/encoding (Utf16BE, Utf32BE, Ascii). *)
structure Asn1Strings =
struct
  fun fail (code, msg, span) =
    raise Asn1Pos.Asn1Error {
      category = Asn1Pos.Content,
      code = code,
      message = msg,
      span = span,
      context = NONE
    }

  fun isNumericChar c = Ascii.isDigit c orelse c = #" "

  fun isPrintableChar c =
    Ascii.isAlphaNum c
    orelse c = #" " orelse c = #"'" orelse c = #"(" orelse c = #")"
    orelse c = #"+" orelse c = #"," orelse c = #"-" orelse c = #"."
    orelse c = #"/" orelse c = #":" orelse c = #"=" orelse c = #"?"

  fun isIA5Char c = ord c <= 127
  fun isVisibleChar c = let val k = ord c in k >= 32 andalso k <= 126 end

  fun checkAll pred code label s span =
    let
      val n = size s
      fun loop i =
        if i >= n then s
        else if pred (String.sub (s, i)) then loop (i + 1)
        else fail (code, "illegal character in " ^ label ^ " at index " ^ Int.toString i, span)
    in
      loop 0
    end

  fun validateUtf8 (s, span) =
    if Utf8.isValid s then s
    else fail ("E_UTF8", "invalid UTF-8 byte sequence in UTF8String", span)

  fun validateNumeric (s, span) = checkAll isNumericChar "E_NUMERIC_STR" "NumericString" s span
  fun validatePrintable (s, span) = checkAll isPrintableChar "E_PRINTABLE_STR" "PrintableString" s span
  fun validateIA5 (s, span) = checkAll isIA5Char "E_IA5_STR" "IA5String" s span
  fun validateVisible (s, span) = checkAll isVisibleChar "E_VISIBLE_STR" "VisibleString" s span

  (* BMPString = UCS-2 big-endian (every 2 bytes is a non-surrogate BMP scalar U+0000..U+FFFF). *)
  fun decodeBmp (bytes, span) =
    let
      val n = Word8Vector.length bytes
      val () =
        if n mod 2 <> 0 then
          fail ("E_BMP_ODD", "BMPString byte length must be even", span)
        else ()
      fun checkNoSurrogates i =
        if i >= n then ()
        else
          let
            val hi = Word8.toInt (Word8Vector.sub (bytes, i))
            val lo = Word8.toInt (Word8Vector.sub (bytes, i + 1))
            val cp = hi * 256 + lo
          in
            if cp >= 0xD800 andalso cp <= 0xDFFF then
              fail ("E_BMP_SURROGATE", "BMPString (UCS-2) forbids UTF-16 surrogates", span)
            else checkNoSurrogates (i + 2)
          end
      val () = checkNoSurrogates 0
    in
      (Encoding.decodeBytes (Encoding.Utf16BE, bytes))
      handle Encoding.EncodingError {message, ...} => fail ("E_BMP", message, span)
    end

  fun encodeBmp (s, span) =
    let
      val _ = validateUtf8 (s, span)
      val cps = Utf8.explode s
      val () =
        List.app (fn cp =>
          if cp > 0xFFFF orelse (cp >= 0xD800 andalso cp <= 0xDFFF) then
            fail ("E_BMP_RANGE", "code point out of BMPString (UCS-2) range", span)
          else ()) cps
    in
      (Encoding.encodeString (Encoding.Utf16BE, s))
      handle Encoding.EncodingError {message, ...} => fail ("E_BMP", message, span)
    end

  (* UniversalString = UCS-4 / UTF-32 big-endian. *)
  fun decodeUniversal (bytes, span) =
    let
      val n = Word8Vector.length bytes
      val () =
        if n mod 4 <> 0 then
          fail ("E_UNIV_LEN", "UniversalString byte length must be a multiple of 4", span)
        else ()
    in
      (Encoding.decodeBytes (Encoding.Utf32BE, bytes))
      handle Encoding.EncodingError {message, ...} => fail ("E_UNIVERSAL_STR", message, span)
    end

  fun encodeUniversal (s, span) =
    let
      val _ = validateUtf8 (s, span)
    in
      (Encoding.encodeString (Encoding.Utf32BE, s))
      handle Encoding.EncodingError {message, ...} => fail ("E_UNIVERSAL_STR", message, span)
    end
end
