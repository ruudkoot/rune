(* RFC 4648 Base64 and Base64url encoding and decoding with configurable strictness.

   Area: Data structures, binary, and I/O *)
signature BASE64 =
sig
  (* RFC 4648 section 4 (`Standard`: `+/`) or section 5 (`UrlSafe`: `-_`) alphabet. *)
  datatype alphabet = Standard | UrlSafe

  (* Decoding options controlling alphabet, whitespace, padding, and canonical pad bits. *)
  type decode_opts = {
    alphabet : alphabet,
    acceptBothAlphabets : bool,
    ignoreWhitespace : bool,
    requirePadding : bool,
    strictPadBits : bool
  }

  (* Strict RFC 4648 / XSD 1.1 `xs:base64Binary` decoding (ignores ASCII whitespace, requires padding and zero pad bits). *)
  val standardStrict : decode_opts

  (* Lenient web/data-URI decoding (accepts standard or URL-safe alphabets, ignores whitespace, optional padding). *)
  val standardLenient : decode_opts

  (* Strict RFC 4648 section 5 URL-safe decoding without padding. *)
  val urlSafe : decode_opts

  (* `encode v` encodes `v` with the standard Base64 alphabet and `=` padding.

     Raises: `Size` if the encoded output would exceed `CharArray.maxLen`.

     Example: `Base64.encode (Byte.stringToBytes "Man") = "TWFu"` *)
  val encode : Word8Vector.vector -> string

  (* `encodeWith {alphabet, pad} v` encodes `v` under the selected alphabet and padding flag.

     Raises: `Size` if the encoded output would exceed `CharArray.maxLen`. *)
  val encodeWith : {alphabet : alphabet, pad : bool} -> Word8Vector.vector -> string

  (* `decode s` decodes `s` using `standardStrict`, returning `NONE` on malformed input.

     Example: `case Base64.decode "TWFu" of SOME v => Byte.bytesToString v = "Man" | NONE => false` *)
  val decode : string -> Word8Vector.vector option

  (* `decodeWith opts s` decodes `s` according to `opts`, returning `NONE` on malformed input. *)
  val decodeWith : decode_opts -> string -> Word8Vector.vector option

  (* `encodeString s` encodes the raw bytes of `s` using standard padded Base64.

     Raises: `Size` if the encoded output would exceed `CharArray.maxLen`. *)
  val encodeString : string -> string

  (* `decodeString s` decodes `s` under `standardStrict` into a raw byte string, or `NONE`. *)
  val decodeString : string -> string option
end
