(* Bounds-checked sequential cursor over `Word8VectorSlice.slice` (`lib/binary`).

   Area: Data structures, binary, and I/O *)
signature BYTE_READER =
sig
  (* Immutable cursor over a slice of bytes. *)
  type t

  (* Raised when a read would advance past the end of the slice. *)
  exception Truncated of {offset : int, wanted : int, remaining : int}

  (* `fromSlice sl` creates a cursor at byte `0` of `sl`. *)
  val fromSlice : Word8VectorSlice.slice -> t

  (* `fromVector v` creates a cursor over all of `v`.

     Example: `let val (w, r) = ByteReader.readU16BE (ByteReader.fromVector (Word8Vector.fromList [0wx12, 0wx34])) in w = 0x1234 andalso ByteReader.isEmpty r end` *)
  val fromVector : Word8Vector.vector -> t

  (* `offset r` returns the bytes consumed so far. *)
  val offset : t -> int

  (* `remaining r` returns the unread bytes left in `r`. *)
  val remaining : t -> int

  (* `isEmpty r` is `true` iff `remaining r = 0`. *)
  val isEmpty : t -> bool

  (* `skip (r, n)` advances `r` by `n` bytes.

     Raises: `Truncated` if `n > remaining r`.

     Raises: `Domain` if `n < 0`. *)
  val skip : t * int -> t

  (* `readSlice (r, n)` returns the next `n` bytes as a zero-copy slice and advanced cursor.

     Raises: `Truncated` if `n > remaining r`.

     Raises: `Domain` if `n < 0`. *)
  val readSlice : t * int -> Word8VectorSlice.slice * t

  (* `readBytes (r, n)` returns the next `n` bytes as a vector and advanced cursor.

     Raises: `Truncated` if `n > remaining r`.

     Raises: `Domain` if `n < 0`. *)
  val readBytes : t * int -> Word8Vector.vector * t

  (* `readU8 r` reads an unsigned 8-bit integer (`0..255`). *)
  val readU8 : t -> int * t

  (* `readU16BE r` reads an unsigned 16-bit big-endian integer. *)
  val readU16BE : t -> int * t

  (* `readU16LE r` reads an unsigned 16-bit little-endian integer. *)
  val readU16LE : t -> int * t

  (* `readU32BE r` reads an unsigned 32-bit big-endian word. *)
  val readU32BE : t -> Word32.word * t

  (* `readU32LE r` reads an unsigned 32-bit little-endian word. *)
  val readU32LE : t -> Word32.word * t

  (* `readU64BE r` reads an unsigned 64-bit big-endian word. *)
  val readU64BE : t -> Word64.word * t

  (* `readU64LE r` reads an unsigned 64-bit little-endian word. *)
  val readU64LE : t -> Word64.word * t

  (* `readF32BE r` reads an IEEE-754 big-endian binary32 float. *)
  val readF32BE : t -> real * t

  (* `readF32LE r` reads an IEEE-754 little-endian binary32 float. *)
  val readF32LE : t -> real * t

  (* `readF64BE r` reads an IEEE-754 big-endian binary64 float. *)
  val readF64BE : t -> real * t

  (* `readF64LE r` reads an IEEE-754 little-endian binary64 float. *)
  val readF64LE : t -> real * t
end
