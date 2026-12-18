(* Complete RFC 9204 QPACK header compression for HTTP/3: 99-entry Appendix A
   static table, dynamic FIFO table with Required Insert Count / Delta Base,
   encoder and decoder stream instructions, RFC 7541 Huffman coding, and
   bounded blocked-stream support.

   Area: Networking and protocols

   See also: `HTTP3`, `HTTP_HPACK`, `HTTP_LIMITS` *)
signature HTTP_QPACK =
sig
  (* Outcome of decoding a QPACK-encoded field section (RFC 9204 section 4.5). *)
  datatype decode_result =
      Decoded of (string * string) list
    | Blocked of {requiredInsertCount : int}

  (* Mutable RFC 9204 QPACK encoder state. *)
  type encoder

  (* Mutable RFC 9204 QPACK decoder state. *)
  type decoder

  (* `newEncoder {maxTableCapacity, maxBlockedStreams, useHuffman}` creates a QPACK encoder. *)
  val newEncoder : {maxTableCapacity : int, maxBlockedStreams : int, useHuffman : bool} -> encoder

  (* `setEncoderCapacity (enc, cap)` updates the encoder dynamic table capacity and queues a `Set Dynamic Table Capacity` encoder-stream instruction. *)
  val setEncoderCapacity : encoder * int -> unit

  (* `encodeFieldSection (enc, {streamId, fields})` encodes `fields` into a QPACK field section, queuing any dynamic table instructions. *)
  val encodeFieldSection : encoder * {streamId : IntInf.int, fields : HttpHpack.header_field list} -> Word8Vector.vector

  (* `takeEncoderStream enc` drains queued QPACK encoder-stream instruction bytes (stream type `0x02`). *)
  val takeEncoderStream : encoder -> Word8Vector.vector

  (* `feedDecoderStream (enc, bytes)` processes incoming QPACK decoder-stream acknowledgments and cancellations (stream type `0x03`). *)
  val feedDecoderStream : encoder * Word8Vector.vector -> unit

  (* `newDecoder limits` creates a QPACK decoder enforcing `maxQpackTableSize`, `maxQpackBlockedStreams`, `maxHeaderCount`, and `maxHeaderBytes`. *)
  val newDecoder : HttpLimits.limits -> decoder

  (* `feedEncoderStream (dec, bytes)` processes incoming QPACK encoder-stream instructions (stream type `0x02`), updating the dynamic table and insert count. *)
  val feedEncoderStream : decoder * Word8Vector.vector -> unit

  (* `decodeFieldSection (dec, {streamId, block})` decodes a QPACK field section into `Decoded pairs` or `Blocked {requiredInsertCount}`. *)
  val decodeFieldSection : decoder * {streamId : IntInf.int, block : Word8Vector.vector} -> decode_result

  (* `takeDecoderStream dec` drains queued QPACK decoder-stream instruction bytes (stream type `0x03`). *)
  val takeDecoderStream : decoder -> Word8Vector.vector

  (* `decoderInsertCount dec` returns the total number of dynamic table insertions processed by `dec`. *)
  val decoderInsertCount : decoder -> int
end
