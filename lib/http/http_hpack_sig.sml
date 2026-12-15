(* Complete RFC 7541 HPACK header compression (61-entry static table, dynamic
   FIFO table with size updates, 257-symbol Huffman codec, never-indexed
   sensitive fields, and header-bomb caps).

   Area: Protocols

   See also: `HTTP2`, `HTTP_QPACK`, `HTTP_LIMITS` *)
signature HTTP_HPACK =
sig
  (* A single HTTP/2 or HTTP/3 header field pair (including pseudo-headers). *)
  type header_field = {name : string, value : string, sensitive : bool}

  (* Mutable RFC 7541 HPACK encoder with dynamic table state. *)
  type encoder

  (* Mutable RFC 7541 HPACK decoder with dynamic table state and bomb caps. *)
  type decoder

  (* ---- Shared RFC 7541 Section 5.1 & 5.2 Primitives (also reused by QPACK) ---- *)

  (* `pushPrefixInt (buf, prefixBits, firstByteMask, value)` encodes non-negative integer `value` with `prefixBits` in `1..8` per RFC 7541 section 5.1. *)
  val pushPrefixInt : ByteBuf.t * int * Word8.word * int -> unit

  (* `decodePrefixInt (v, off, prefixBits)` decodes an RFC 7541 prefix integer at `off`, returning `(value, nextOffset)`.

     Raises: `HttpError.Error` (`HpackError`) on truncation or overflow. *)
  val decodePrefixInt : Word8Vector.vector * int * int -> int * int

  (* `huffmanEncode bytes` encodes `bytes` with the RFC 7541 Appendix B 257-symbol canonical Huffman table.

     Example: `Hex.fromBytes (Byte.bytesToString (HttpHpack.huffmanEncode (Byte.stringToBytes "www.example.com"))) = "f1e3c2e5f23a6ba0ab90f4ff"` *)
  val huffmanEncode : Word8Vector.vector -> Word8Vector.vector

  (* `huffmanDecode {maxOut} bytes` decodes RFC 7541 Appendix B Huffman-coded bytes enforcing strict EOS/padding rules and `maxOut` cap.

     Raises: `HttpError.Error` (`HpackError` or `LimitExceeded`) on invalid padding, EOS symbol, or cap breach. *)
  val huffmanDecode : {maxOut : int} -> Word8Vector.vector -> Word8Vector.vector

  (* ---- HPACK Encoder & Decoder ---- *)

  (* `newEncoder {maxTableSize, useHuffman}` creates a stateful HPACK encoder bounded by `maxTableSize`. *)
  val newEncoder : {maxTableSize : int, useHuffman : bool} -> encoder

  (* `setEncoderMaxTableSize (enc, newMax)` updates the peer-advertised dynamic table cap (emitting a size-update instruction on the next `encode`). *)
  val setEncoderMaxTableSize : encoder * int -> unit

  (* `encode (enc, fields)` encodes `fields` into an HPACK header block fragment. *)
  val encode : encoder * header_field list -> Word8Vector.vector

  (* `newDecoder limits` creates a stateful HPACK decoder enforcing `maxHpackTableSize`, `maxHeaderCount`, and `maxHeaderBytes`. *)
  val newDecoder : HttpLimits.limits -> decoder

  (* `setDecoderMaxTableSize (dec, newMax)` updates the upper bound allowed for peer dynamic table size updates. *)
  val setDecoderMaxTableSize : decoder * int -> unit

  (* `decode (dec, block)` decodes an HPACK header block fragment into `(name, value)` pairs.

     Raises: `HttpError.Error` (`HpackError` or `LimitExceeded`) on invalid indices, illegal size updates, or header-bomb breaches. *)
  val decode : decoder * Word8Vector.vector -> (string * string) list
end
