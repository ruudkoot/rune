(* WHATWG Encoding Standard (https://encoding.spec.whatwg.org/): all 40
   standard encodings, canonical label resolution (~215 aliases), BOM sniffing,
   and streaming decoders/encoders with ASCII-prepend error recovery.

   Area: Text and terminals *)
signature WHATWG_ENCODING =
sig
  (* All 40 canonical encodings defined by the WHATWG Encoding Standard. *)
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

  (* Error handling mode for byte decoding: `Replace` emits U+FFFD, `Fatal` raises. *)
  datatype error_mode = Replace | Fatal

  (* Error handling mode for string encoding: `EncodeFatal` raises, `EncodeHtmlNumeric` emits `&#D;`. *)
  datatype encode_error_mode = EncodeFatal | EncodeHtmlNumeric

  (* Raised on ill-formed input bytes or unencodable characters. *)
  exception WhatwgEncodingError of {
    offset : int,
    encoding : encoding,
    message : string
  }

  (* `fromLabel label` resolves `label` per WHATWG Encoding s.4.2 by trimming
     leading/trailing ASCII whitespace and ASCII lowercasing across all ~215
     official labels.

     Example: `fromLabel "  latin1\n" = SOME Windows1252 andalso fromLabel "gb2312" = SOME Gbk` *)
  val fromLabel : string -> encoding option

  (* `name enc` is the canonical WHATWG name string of `enc`.

     Example: `name Windows1252 = "windows-1252" andalso name Utf8 = "UTF-8"` *)
  val name : encoding -> string

  (* `isAsciiCompatible enc` is false only for Utf16BE, Utf16LE, Iso2022Jp, and Replacement.

     Example: `isAsciiCompatible Utf8 = true andalso isAsciiCompatible Utf16LE = false` *)
  val isAsciiCompatible : encoding -> bool

  (* `sniffBom slice` inspects `slice` for a UTF-8 or UTF-16 BOM.

     Follows WHATWG Encoding s.6; returns the detected encoding and the byte
     count to skip (3 for UTF-8, 2 for UTF-16).

     Example: `sniffBom (Word8VectorSlice.full (Word8Vector.fromList [0wxEF, 0wxBB, 0wxBF, 0wx61])) = SOME (Utf8, 3)` *)
  val sniffBom : Word8VectorSlice.slice -> (encoding * int) option

  (* Pure immutable streaming decoder state. *)
  type decoder

  (* `decoder enc` is a decoder in Replace mode. *)
  val decoder : encoding -> decoder

  (* `decoderWith (enc, mode)` is a decoder in the given error handling mode. *)
  val decoderWith : encoding * error_mode -> decoder

  (* `decodeChunk (dec, slice)` decodes the bytes in `slice`, returning the
     decoded UTF-8 string chunk and the next decoder state. *)
  val decodeChunk : decoder * Word8VectorSlice.slice -> string * decoder

  (* `finishDecode dec` flushes any buffered state at end of stream, emitting
     replacement characters or raising per error mode if incomplete. *)
  val finishDecode : decoder -> string

  (* `decodeBytes (enc, bytes)` decodes `bytes` in Replace mode. *)
  val decodeBytes : encoding * Word8Vector.vector -> string

  (* `decodeBytesWith (enc, mode, bytes)` decodes `bytes` in `mode`. *)
  val decodeBytesWith : encoding * error_mode * Word8Vector.vector -> string

  (* `decodeWithBom (enc, bytes)` implements WHATWG s.6 `decode`: checks for BOM,
     overrides `enc` if found, strips BOM, and decodes the remainder. *)
  val decodeWithBom : encoding * Word8Vector.vector -> encoding * string

  (* `encodeString (enc, mode, s)` encodes UTF-8 string `s` into `enc`. *)
  val encodeString : encoding * encode_error_mode * string -> Word8Vector.vector
end
