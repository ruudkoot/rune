(* IEEE 802.3 CRC-32 checksum (RFC 1952, reflected polynomial 0xEDB88320).

   Incremental state starts at `init`, incorporates bytes via `updateByte`,
   `updateSlice`, or `update`, and is finalised by `finish`. Whole-buffer
   convenience functions `compute` and `computeString` run the full sequence.

   Area: Compression *)
signature CRC32 =
sig
  (* Initial running CRC-32 state (`0wxFFFFFFFF`) before any bytes are read. *)
  val init : Word32.word

  (* `updateByte (crc, b)` advances running CRC-32 state `crc` by byte `b`. *)
  val updateByte : Word32.word * Word8.word -> Word32.word

  (* `updateSlice (crc, sl)` advances running CRC-32 state `crc` over `sl`. *)
  val updateSlice : Word32.word * Word8VectorSlice.slice -> Word32.word

  (* `update (crc, v)` advances running CRC-32 state `crc` over vector `v`. *)
  val update : Word32.word * Word8Vector.vector -> Word32.word

  (* `updateArraySlice (crc, sl)` advances running CRC-32 state `crc` over mutable slice `sl`. *)
  val updateArraySlice : Word32.word * Word8ArraySlice.slice -> Word32.word

  (* `finish crc` finalises running CRC-32 state `crc` by XOR with 0xFFFFFFFF.

     Example: `finish (update (init, Byte.stringToBytes "123456789")) = 0wxCBF43926` *)
  val finish : Word32.word -> Word32.word

  (* `compute v` is the IEEE 802.3 CRC-32 checksum of byte vector `v`.

     Example: `compute (Byte.stringToBytes "") = 0wx00000000` *)
  val compute : Word8Vector.vector -> Word32.word

  (* `computeSlice sl` is the IEEE 802.3 CRC-32 checksum of slice `sl` without copying.

     Example: `computeSlice (Word8VectorSlice.full (Byte.stringToBytes "123456789")) = 0wxCBF43926` *)
  val computeSlice : Word8VectorSlice.slice -> Word32.word

  (* `computeString s` is the IEEE 802.3 CRC-32 checksum of raw bytes of `s`.

     Example: `computeString "123456789" = 0wxCBF43926` *)
  val computeString : string -> Word32.word

  (* `combine (crc1, crc2, len2)` is the CRC-32 of `v1 ^ v2` given `crc1 = compute v1`, `crc2 = compute v2`, and `len2 = length v2`.

     Runs in O(log len2) using GF(2) operator matrix squaring over arbitrary
     non-negative `IntInf.int` lengths (supporting ZIP64 streams > 4 GiB).

     Raises: `Domain` if `len2 < 0`.

     Example: `combine (computeString "1234", computeString "56789", IntInf.fromInt 5) = computeString "123456789"` *)
  val combine : Word32.word * Word32.word * IntInf.int -> Word32.word

  (* ---- RFC 3533 Ogg CRC-32 (poly 0x04C11DB7 MSB-first, init 0x00000000, no final XOR) ---- *)

  (* Initial running Ogg CRC-32 state (`0wx00000000`). *)
  val oggInit : Word32.word

  (* `oggUpdateByte (crc, b)` advances running Ogg CRC-32 state `crc` by byte `b`. *)
  val oggUpdateByte : Word32.word * Word8.word -> Word32.word

  (* `oggUpdateSlice (crc, sl)` advances running Ogg CRC-32 state `crc` over `sl`. *)
  val oggUpdateSlice : Word32.word * Word8VectorSlice.slice -> Word32.word

  (* `oggUpdate (crc, v)` advances running Ogg CRC-32 state `crc` over `v`. *)
  val oggUpdate : Word32.word * Word8Vector.vector -> Word32.word

  (* `oggCompute v` computes the RFC 3533 Ogg CRC-32 checksum of `v`.

     Example: `oggCompute (Byte.stringToBytes "123456789") = 0wx89A1897F` *)
  val oggCompute : Word8Vector.vector -> Word32.word

  (* `oggComputeSlice sl` computes the RFC 3533 Ogg CRC-32 checksum of slice `sl`. *)
  val oggComputeSlice : Word8VectorSlice.slice -> Word32.word
end
