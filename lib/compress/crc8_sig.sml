(* 8-bit cyclic redundancy check: CRC-8/SMBUS/FLAC (MSB-first polynomial
   0x07, init 0x00, Check = 0xF4, used by RFC 9639 FLAC frame headers).

   Area: Compression *)
signature CRC8 =
sig
  (* Initial running CRC-8 state (`0wx00`). *)
  val init : Word8.word

  (* `updateByte (crc, b)` advances running CRC-8 state `crc` by byte `b`. *)
  val updateByte : Word8.word * Word8.word -> Word8.word

  (* `updateSlice (crc, sl)` advances running CRC-8 state `crc` over `sl`. *)
  val updateSlice : Word8.word * Word8VectorSlice.slice -> Word8.word

  (* `update (crc, v)` advances running CRC-8 state `crc` over `v`. *)
  val update : Word8.word * Word8Vector.vector -> Word8.word

  (* `compute v` computes the 8-bit CRC-8/FLAC checksum of `v`.

     Example: `Crc8.compute (Byte.stringToBytes "123456789") = 0wxF4` *)
  val compute : Word8Vector.vector -> Word8.word

  (* `computeSlice sl` computes the 8-bit CRC-8/FLAC checksum of slice `sl`. *)
  val computeSlice : Word8VectorSlice.slice -> Word8.word
end
