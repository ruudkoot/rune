(* Character encodings: streaming and whole-buffer byte codecs over `lib/unicode`,
   BOM detection, and IANA charset alias lookup.

   Decoders are immutable values: `decodeChunk` reads a slice of bytes and
   returns the UTF-8 decoded so far together with the updated decoder holding
   any incomplete trailing bytes or pending UTF-16 high surrogate. In `Strict`
   mode (the default), all malformed byte sequences, overlong UTF-8 forms, lone
   surrogates, code points above 0x10FFFF, non-ASCII bytes in `Ascii`, undefined
   Windows-1252 bytes and truncated trailing sequences raise `EncodingError`. In
   `Replace` mode (`decoderWith`, `decodeBytesWith`), each ill-formed maximal
   subpart or unpaired code unit is replaced with U+FFFD.

   Area: Text and terminals *)
signature ENCODING =
sig
  (* A character encoding scheme.

     `Utf16` and `Utf32` strip a leading BOM if present and default to
     big-endian otherwise (RFC 2781); the explicit `BE` and `LE` variants
     never strip a BOM. *)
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

  (* Error handling policy for byte decoding. *)
  datatype error_mode = Strict | Replace

  (* A detected Unicode Byte Order Mark. *)
  datatype bom =
      BomUtf8
    | BomUtf16BE
    | BomUtf16LE
    | BomUtf32BE
    | BomUtf32LE

  (* Raised on ill-formed input bytes or unrepresentable code points.
     `offset` is the byte offset from the start of the stream or string. *)
  exception EncodingError of {
    offset : int,
    scheme : scheme,
    message : string
  }

  (* `fromName s` is the encoding scheme named by IANA charset name `s`
     (ASCII case-insensitive), or `NONE` if unrecognised.

     Example: `fromName "utf-8" = SOME Utf8 andalso fromName "latin1" = SOME Iso8859_1 andalso fromName "unknown" = NONE` *)
  val fromName : string -> scheme option

  (* `name s` is the canonical IANA charset name of `s`.

     Example: `name Utf8 = "UTF-8" andalso name Iso8859_1 = "ISO-8859-1"` *)
  val name : scheme -> string

  (* `sniffBom slice` is `SOME (b, n)` if `slice` begins with the `n`-byte
     Unicode Byte Order Mark `b`, or `NONE` otherwise.

     Four-byte UTF-32 BOMs are checked before two-byte UTF-16 BOMs.

     Example: `sniffBom (Word8VectorSlice.full (Word8Vector.fromList [0wxEF, 0wxBB, 0wxBF, 0wx41])) = SOME (BomUtf8, 3)`

     Example: `sniffBom (Word8VectorSlice.full (Word8Vector.fromList [0wxFF, 0wxFE, 0wx00, 0wx00])) = SOME (BomUtf32LE, 4)` *)
  val sniffBom : Word8VectorSlice.slice -> (bom * int) option

  (* Immutable streaming decoder state. *)
  type decoder

  (* `decoder s` is a fresh strict streaming decoder for `s` at byte offset 0. *)
  val decoder : scheme -> decoder

  (* `decoderWith (s, mode)` creates a streaming decoder under `s` and error policy `mode`. *)
  val decoderWith : scheme * error_mode -> decoder

  (* `decodeChunk (d, slice)` decodes complete characters from `d` and `slice`,
     returning UTF-8 text and the updated decoder.

     Any incomplete trailing bytes or pending UTF-16 high surrogate remain in
     the returned decoder.

     Raises: `EncodingError` if `slice` contains an ill-formed sequence under `Strict` mode. *)
  val decodeChunk : decoder * Word8VectorSlice.slice -> string * decoder

  (* `finishDecode d` completes decoding at end-of-stream and returns any
     remaining buffered text.

     Raises: `EncodingError` if `d` ends mid-character or with an unpaired
     UTF-16 high surrogate under `Strict` mode. *)
  val finishDecode : decoder -> string

  (* `decodeBytes (s, bytes)` decodes all of `bytes` under `s` into a UTF-8
     string.

     Raises: `EncodingError` if `bytes` is not well-formed under `s`.

     Example: `decodeBytes (Iso8859_1, Word8Vector.fromList [0wx63, 0wx61, 0wx66, 0wxE9]) = "caf\195\169"` *)
  val decodeBytes : scheme * Word8Vector.vector -> string

  (* `decodeBytesWith (s, mode, bytes)` decodes `bytes` under `s` and `mode` (emitting U+FFFD on invalid bytes when `mode = Replace`).

     Raises: `EncodingError` if `mode = Strict` and `bytes` is not well-formed under `s`.

     Example: `decodeBytesWith (Utf16BE, Replace, Word8Vector.fromList [0wxDC, 0wx00, 0wx00, 0wx41]) = "\239\191\189A"` *)
  val decodeBytesWith : scheme * error_mode * Word8Vector.vector -> string

  (* `encodeString (s, text)` encodes the strict UTF-8 string `text` as bytes
     under `s`.

     `Utf16` emits a big-endian BOM (`FE FF`) and `Utf32` emits a big-endian
     BOM (`00 00 FE FF`).

     Raises: `EncodingError` if `text` is ill-formed UTF-8 or contains a
     scalar value that `s` cannot represent.

     Example: `decodeBytes (Utf16, encodeString (Utf16, "caf\195\169")) = "caf\195\169"` *)
  val encodeString : scheme * string -> Word8Vector.vector
end
