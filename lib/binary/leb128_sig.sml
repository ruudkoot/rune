(* Unsigned and signed LEB128 variable-length integer codecs (`lib/binary`).

   Area: Data structures, binary, and I/O *)
signature LEB128 =
sig
  (* `unsignedLength n` returns the canonical byte length of non-negative `n` in unsigned LEB128.

     Raises: `Domain` if `n < 0`.

     Example: `Leb128.unsignedLength (IntInf.fromInt 0) = 1 andalso Leb128.unsignedLength (IntInf.fromInt 624485) = 3` *)
  val unsignedLength : IntInf.int -> int

  (* `signedLength n` returns the canonical byte length of `n` in two's-complement signed LEB128.

     Example: `Leb128.signedLength (IntInf.fromInt ~64) = 1 andalso Leb128.signedLength (IntInf.fromInt ~65) = 2` *)
  val signedLength : IntInf.int -> int

  (* `encodeUnsigned n` encodes non-negative `IntInf.int` `n` as unsigned LEB128 bytes.

     Raises: `Domain` if `n < 0`.

     Example: `Leb128.decodeUnsigned (Leb128.encodeUnsigned (IntInf.fromInt 624485), 0) = SOME (IntInf.fromInt 624485, 3)` *)
  val encodeUnsigned : IntInf.int -> Word8Vector.vector

  (* `decodeUnsigned (v, offset)` decodes an unsigned LEB128 integer at `offset`, returning `(value, nextOffset)`. *)
  val decodeUnsigned : Word8Vector.vector * int -> (IntInf.int * int) option

  (* `decodeUnsignedBounded {maxBytes, allowNonMinimal} (v, offset)` decodes an unsigned LEB128 integer at `offset` bounded to at most `maxBytes` bytes.

     Returns `NONE` on out-of-bounds offset, `maxBytes <= 0`, truncation, exceeding `maxBytes`, or trailing zero continuation bytes when `allowNonMinimal` is `false`.

     Example: `Leb128.decodeUnsignedBounded {maxBytes = 5, allowNonMinimal = false} (Word8Vector.fromList [0wx80, 0wx00], 0) = NONE` *)
  val decodeUnsignedBounded : {maxBytes : int, allowNonMinimal : bool} -> Word8Vector.vector * int -> (IntInf.int * int) option

  (* `encodeSigned n` encodes signed `IntInf.int` `n` as two's-complement signed LEB128 bytes. *)
  val encodeSigned : IntInf.int -> Word8Vector.vector

  (* `decodeSigned (v, offset)` decodes a signed LEB128 integer at `offset`, returning `(value, nextOffset)`. *)
  val decodeSigned : Word8Vector.vector * int -> (IntInf.int * int) option

  (* `decodeSignedBounded {maxBytes, allowNonMinimal} (v, offset)` decodes a signed LEB128 integer at `offset` bounded to at most `maxBytes` bytes.

     Returns `NONE` on out-of-bounds offset, `maxBytes <= 0`, truncation, exceeding `maxBytes`, or non-minimal sign extension when `allowNonMinimal` is `false`.

     Example: `Leb128.decodeSignedBounded {maxBytes = 5, allowNonMinimal = false} (Word8Vector.fromList [0wxFF, 0wx7F], 0) = NONE` *)
  val decodeSignedBounded : {maxBytes : int, allowNonMinimal : bool} -> Word8Vector.vector * int -> (IntInf.int * int) option

  (* `pushUnsigned (buf, n)` appends unsigned LEB128 `n` directly to byte buffer `buf`.

     Raises: `Domain` if `n < 0`.

     Raises: `ByteBuf.CapacityExceeded` on cap overflow (leaving `buf` unchanged). *)
  val pushUnsigned : ByteBuf.t * IntInf.int -> unit

  (* `pushSigned (buf, n)` appends signed LEB128 `n` directly to byte buffer `buf`.

     Raises: `ByteBuf.CapacityExceeded` on cap overflow (leaving `buf` unchanged). *)
  val pushSigned : ByteBuf.t * IntInf.int -> unit
end
