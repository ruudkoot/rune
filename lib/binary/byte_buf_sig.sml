(* Growable mutable `Word8Array` byte buffer with bomb-resistance cap and backpatching.

   Area: Data structures, binary, and I/O *)
signature BYTE_BUF =
sig
  (* A mutable growable byte buffer. *)
  type t

  (* Raised when a write would exceed `maxBytes` or `Word8Array.maxLen`. *)
  exception CapacityExceeded

  (* `new initialCap` allocates an unbounded byte buffer with initial capacity `initialCap`.

     Raises: `CapacityExceeded` if `initialCap > Word8Array.maxLen`.

     Example: `let val b = ByteBuf.new 8 in ByteBuf.pushU16BE (b, 0x1234); Word8Vector.length (ByteBuf.toVector b) = 2 end` *)
  val new : int -> t

  (* `newBounded {initial, maxBytes}` allocates a byte buffer capped at `maxBytes` bytes.

     Raises: `Domain` if `maxBytes < 0`. *)
  val newBounded : {initial : int, maxBytes : int} -> t

  (* `length b` returns the number of bytes currently written to `b`. *)
  val length : t -> int

  (* `isEmpty b` is `true` iff `length b = 0`. *)
  val isEmpty : t -> bool

  (* `ensure (b, extra)` ensures space for at least `extra` additional bytes.

     Raises: `CapacityExceeded` if `length b + extra` exceeds the cap. *)
  val ensure : t * int -> unit

  (* `reserve (b, extra)` ensures space for at least `extra` additional bytes.

     Raises: `CapacityExceeded` if `length b + extra` exceeds the cap. *)
  val reserve : t * int -> unit

  (* `sub (b, i)` reads the byte at offset `i`.

     Raises: `Subscript` if `i < 0` or `i >= length b`. *)
  val sub : t * int -> Word8.word

  (* `update (b, i, w)` overwrites the byte at offset `i` with `w`.

     Raises: `Subscript` if `i < 0` or `i >= length b`. *)
  val update : t * int * Word8.word -> unit

  (* `pushByte (b, w)` appends byte `w` to `b`. *)
  val pushByte : t * Word8.word -> unit

  (* `pushIntByte (b, n)` appends the low 8 bits of `n` to `b`. *)
  val pushIntByte : t * int -> unit

  (* `pushU16BE (b, n)` appends low 16 bits of `n` in big-endian order. *)
  val pushU16BE : t * int -> unit

  (* `pushU16LE (b, n)` appends low 16 bits of `n` in little-endian order. *)
  val pushU16LE : t * int -> unit

  (* `pushU24BE (b, n)` appends low 24 bits of `n` in big-endian order. *)
  val pushU24BE : t * int -> unit

  (* `pushU24LE (b, n)` appends low 24 bits of `n` in little-endian order. *)
  val pushU24LE : t * int -> unit

  (* `pushVlqBE (b, n)` appends non-negative `n` in canonical big-endian base-128 VLQ (`0x80` continuation bit).

     Raises: `Domain` if `n < 0`.

     Raises: `CapacityExceeded` on cap overflow (leaving `b` unchanged).

     Example: `let val b = ByteBuf.new 4 in ByteBuf.pushVlqBE (b, IntInf.fromInt 16384); Word8Vector.length (ByteBuf.toVector b) = 3 end` *)
  val pushVlqBE : t * IntInf.int -> unit

  (* `pushU32BE (b, w)` appends 32-bit word `w` in big-endian order. *)
  val pushU32BE : t * Word32.word -> unit

  (* `pushU32LE (b, w)` appends 32-bit word `w` in little-endian order. *)
  val pushU32LE : t * Word32.word -> unit

  (* `pushU64BE (b, n)` appends low 64 bits of `n` in big-endian order. *)
  val pushU64BE : t * IntInf.int -> unit

  (* `pushU64LE (b, n)` appends low 64 bits of `n` in little-endian order. *)
  val pushU64LE : t * IntInf.int -> unit

  (* `pushU64BEW (b, w)` appends 64-bit `Word64.word` `w` in big-endian order. *)
  val pushU64BEW : t * Word64.word -> unit

  (* `pushU64LEW (b, w)` appends 64-bit `Word64.word` `w` in little-endian order. *)
  val pushU64LEW : t * Word64.word -> unit

  (* `pushU16 ord (b, n)` appends 16-bit integer in byte order `ord`. *)
  val pushU16 : Binary.order -> t * int -> unit

  (* `pushU24 ord (b, n)` appends 24-bit integer in byte order `ord`. *)
  val pushU24 : Binary.order -> t * int -> unit

  (* `pushU32 ord (b, w)` appends 32-bit word in byte order `ord`. *)
  val pushU32 : Binary.order -> t * Word32.word -> unit

  (* `pushU64 ord (b, n)` appends 64-bit integer in byte order `ord`. *)
  val pushU64 : Binary.order -> t * IntInf.int -> unit

  (* `pushU64W ord (b, w)` appends 64-bit `Word64.word` in byte order `ord`. *)
  val pushU64W : Binary.order -> t * Word64.word -> unit

  (* `pushF32BE (b, x)` appends 4-byte IEEE-754 big-endian float `x`. *)
  val pushF32BE : t * real -> unit

  (* `pushF32LE (b, x)` appends 4-byte IEEE-754 little-endian float `x`.

     Example: `let val b = ByteBuf.new 4 in ByteBuf.pushF32LE (b, 1.5); Real.== (BinaryFloat.getF32LE (ByteBuf.toVector b, 0), 1.5) end` *)
  val pushF32LE : t * real -> unit

  (* `pushF64BE (b, x)` appends 8-byte IEEE-754 big-endian double `x`. *)
  val pushF64BE : t * real -> unit

  (* `pushF64LE (b, x)` appends 8-byte IEEE-754 little-endian double `x`.

     Example: `let val b = ByteBuf.new 8 in ByteBuf.pushF64LE (b, ~0.25); Real.== (BinaryFloat.getF64LE (ByteBuf.toVector b, 0), ~0.25) end` *)
  val pushF64LE : t * real -> unit

  (* `pushF32 ord (b, x)` appends 4-byte IEEE-754 float `x` in byte order `ord`. *)
  val pushF32 : Binary.order -> t * real -> unit

  (* `pushF64 ord (b, x)` appends 8-byte IEEE-754 double `x` in byte order `ord`. *)
  val pushF64 : Binary.order -> t * real -> unit

  (* `pushBytes (b, v)` appends all bytes of `v` to `b`. *)
  val pushBytes : t * Word8Vector.vector -> unit

  (* `pushSlice (b, sl)` appends all bytes of slice `sl` to `b`. *)
  val pushSlice : t * Word8VectorSlice.slice -> unit

  (* `pushArraySlice (b, sl)` appends all bytes of array slice `sl` to `b`. *)
  val pushArraySlice : t * Word8ArraySlice.slice -> unit

  (* `pushString (b, s)` appends the raw bytes of string `s` to `b`. *)
  val pushString : t * string -> unit

  (* `pushFourcc (b, tag)` appends a 4-byte FourCC ASCII tag `tag` to `b`.

     Raises: `Domain` if `String.size tag <> 4`. *)
  val pushFourcc : t * string -> unit

  (* `pushZeros (b, n)` appends `n` zero bytes (`0wx00`) to `b`.

     Raises: `Domain` if `n < 0`.

     Raises: `CapacityExceeded` on cap overflow. *)
  val pushZeros : t * int -> unit

  (* `padAlign (b, align)` appends zero bytes until `length b mod align = 0`.

     Raises: `Domain` if `align <= 0`. *)
  val padAlign : t * int -> unit

  (* `setU16BE (b, i, n)` patches 2 bytes at offset `i` in big-endian order. *)
  val setU16BE : t * int * int -> unit

  (* `setU16LE (b, i, n)` patches 2 bytes at offset `i` in little-endian order. *)
  val setU16LE : t * int * int -> unit

  (* `setU32BE (b, i, w)` patches 4 bytes at offset `i` in big-endian order. *)
  val setU32BE : t * int * Word32.word -> unit

  (* `setU32LE (b, i, w)` patches 4 bytes at offset `i` in little-endian order. *)
  val setU32LE : t * int * Word32.word -> unit

  (* `setU64BE (b, i, n)` patches 8 bytes at offset `i` in big-endian order. *)
  val setU64BE : t * int * IntInf.int -> unit

  (* `setU64LE (b, i, n)` patches 8 bytes at offset `i` in little-endian order.

     Example: `let val b = ByteBuf.new 8 in ByteBuf.pushZeros (b, 8); ByteBuf.setU64LE (b, 0, IntInf.fromInt 123456); Binary.getU64LE (ByteBuf.toVector b, 0) = IntInf.fromInt 123456 end` *)
  val setU64LE : t * int * IntInf.int -> unit

  (* `copySelf (b, dist, len)` appends `len` bytes copied from `length b - dist` (supporting overlap for LZ77).

     Raises: `Domain` if `dist <= 0`, `dist > length b`, or `len < 0`.

     Raises: `CapacityExceeded` on cap overflow. *)
  val copySelf : t * int * int -> unit

  (* `truncate (b, n)` shrinks `length b` to `n` (clamped to `[0, length b]`). *)
  val truncate : t * int -> unit

  (* `clear b` resets `length b` to `0` while keeping backing capacity. *)
  val clear : t -> unit

  (* `toVector b` snapshots bytes `0 .. length b - 1` into an immutable `Word8Vector.vector`. *)
  val toVector : t -> Word8Vector.vector

  (* `toSlice b` snapshots bytes `0 .. length b - 1` as a `Word8VectorSlice.slice`. *)
  val toSlice : t -> Word8VectorSlice.slice

  (* `toString b` snapshots bytes `0 .. length b - 1` as a raw `string`. *)
  val toString : t -> string
end
