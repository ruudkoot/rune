(* Unsigned and signed LEB128 variable-length integer codecs (`lib/binary`).

   Area: Data structures, binary, and I/O *)
signature LEB128 =
sig
  (* `encodeUnsigned n` encodes non-negative `IntInf.int` `n` as unsigned LEB128 bytes.

     Raises: `Domain` if `n < 0`.

     Example: `Leb128.decodeUnsigned (Leb128.encodeUnsigned (IntInf.fromInt 624485), 0) = SOME (IntInf.fromInt 624485, 3)` *)
  val encodeUnsigned : IntInf.int -> Word8Vector.vector

  (* `decodeUnsigned (v, offset)` decodes an unsigned LEB128 integer at `offset`, returning `(value, nextOffset)`. *)
  val decodeUnsigned : Word8Vector.vector * int -> (IntInf.int * int) option

  (* `encodeSigned n` encodes signed `IntInf.int` `n` as two's-complement signed LEB128 bytes. *)
  val encodeSigned : IntInf.int -> Word8Vector.vector

  (* `decodeSigned (v, offset)` decodes a signed LEB128 integer at `offset`, returning `(value, nextOffset)`. *)
  val decodeSigned : Word8Vector.vector * int -> (IntInf.int * int) option

  (* `pushUnsigned (buf, n)` appends unsigned LEB128 `n` directly to byte buffer `buf`. *)
  val pushUnsigned : ByteBuf.t * IntInf.int -> unit

  (* `pushSigned (buf, n)` appends signed LEB128 `n` directly to byte buffer `buf`. *)
  val pushSigned : ByteBuf.t * IntInf.int -> unit
end
