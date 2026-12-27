(* Plain MSB-first and LSB-first bit-level writer backed by an internal byte
   buffer (`lib/binary`).

   Area: Data structures, binary, and I/O *)
signature BIT_WRITER =
sig
  (* Mutable bit writer accumulating bits into a byte buffer. *)
  type t

  (* `new (ord, initialBytes)` allocates a bit writer in bit order `ord`.

     Example: `let val w = BitWriter.new (BitReader.MsbFirst, 8) in BitWriter.writeBits (w, 4, 0wxA); BitWriter.writeBits (w, 4, 0wx5); Word8Vector.sub (BitWriter.finish w, 0) = 0wxA5 end` *)
  val new : BitReader.bit_order * int -> t

  (* `bitLength w` returns the total number of bits written so far. *)
  val bitLength : t -> int

  (* `writeBit (w, b)` appends 1 bit (`0` or `1`). *)
  val writeBit : t * int -> unit

  (* `writeBits (w, n, v)` appends the low `n` bits (`0 <= n <= 32`) of `v`.

     Raises: `Domain` if `n < 0 orelse n > 32`. *)
  val writeBits : t * int * Word32.word -> unit

  (* `writeBits64 (w, n, v)` appends the low `n` bits (`0 <= n <= 64`) of `v`.

     Raises: `Domain` if `n < 0 orelse n > 64`. *)
  val writeBits64 : t * int * Word64.word -> unit

  (* `alignToByte w` pads `0..7` zero bits to complete the current byte. *)
  val alignToByte : t -> unit

  (* `finish w` pads any partial final byte with zeros and returns the written bytes. *)
  val finish : t -> Word8Vector.vector
end
