(* Plain MSB-first and LSB-first bit-level reader for byte slices (`lib/binary`).

   Serves general bit-packed codecs (`lib/flac`, `lib/asn1` PER, plain
   `lib/compress` codecs); format-specific hot bit-pumps (DEFLATE, JPEG
   `0xFF00` stuffing, CCITT, Zstd reverse FSE) stay local for speed.

   Area: Data structures, binary, and I/O *)
signature BIT_READER =
sig
  (* Bit packing order within each byte. *)
  datatype bit_order = MsbFirst | LsbFirst

  (* Mutable bit reader over a byte slice. *)
  type t

  (* Raised when a bit read exceeds the end of the underlying slice. *)
  exception BitEof

  (* `fromSlice (ord, sl)` creates a bit reader over `sl` using `ord`. *)
  val fromSlice : bit_order * Word8VectorSlice.slice -> t

  (* `fromVector (ord, v)` creates a bit reader over `v` using `ord`.

     Example: `BitReader.readBits (BitReader.fromVector (BitReader.MsbFirst, Word8Vector.fromList [0wxA5]), 4) = 0wxA` *)
  val fromVector : bit_order * Word8Vector.vector -> t

  (* `bitPosition r` returns total bits consumed so far. *)
  val bitPosition : t -> int

  (* `remainingBits r` returns unread bits remaining in `r`. *)
  val remainingBits : t -> int

  (* `readBit r` reads 1 bit (`0` or `1`).

     Raises: `BitEof` on truncation. *)
  val readBit : t -> int

  (* `readBits (r, n)` reads `n` bits (`0 <= n <= 32`) as an unsigned `Word32.word`.

     Raises: `Domain` if `n < 0 orelse n > 32`.

     Raises: `BitEof` on truncation (leaving `r` unchanged). *)
  val readBits : t * int -> Word32.word

  (* `readBits64 (r, n)` reads `n` bits (`0 <= n <= 64`) as `Word64.word`.

     Raises: `Domain` if `n < 0 orelse n > 64`.

     Raises: `BitEof` on truncation (leaving `r` unchanged). *)
  val readBits64 : t * int -> Word64.word

  (* `readSigned (r, n)` reads an `n`-bit two's-complement signed integer (`1 <= n <= 64`) as `IntInf.int`.

     Raises: `Domain` if `n < 1 orelse n > 64`.

     Raises: `BitEof` on truncation (leaving `r` unchanged). *)
  val readSigned : t * int -> IntInf.int

  (* `alignToByte r` discards `0..7` padding bits to reach the next byte boundary. *)
  val alignToByte : t -> unit
end
