(* 64-bit cyclic redundancy check: ECMA-182 CRC-64-XZ.

   Reflected polynomial `0xC96C5795D7870F42`, init/xorout `0xFFFFFFFFFFFFFFFF`,
   Check(`"123456789"`) = `0x995DC9BBDF1939FA`, the default XZ integrity check.

   Area: Compression *)
signature CRC64 =
sig
  (* Initial running CRC-64-XZ state (`0wxFFFFFFFFFFFFFFFF`). *)
  val xzInit : Word64.word

  (* `xzUpdateByte (crc, b)` advances running CRC-64-XZ state `crc` by byte `b`. *)
  val xzUpdateByte : Word64.word * Word8.word -> Word64.word

  (* `xzUpdateSlice (crc, sl)` advances running CRC-64-XZ state `crc` over slice `sl`. *)
  val xzUpdateSlice : Word64.word * Word8VectorSlice.slice -> Word64.word

  (* `xzUpdate (crc, v)` advances running CRC-64-XZ state `crc` over vector `v`. *)
  val xzUpdate : Word64.word * Word8Vector.vector -> Word64.word

  (* `xzUpdateArraySlice (crc, sl)` advances running CRC-64-XZ state `crc` over mutable slice `sl`. *)
  val xzUpdateArraySlice : Word64.word * Word8ArraySlice.slice -> Word64.word

  (* `xzFinalize crc` completes running CRC-64-XZ state `crc` by XORing with `0xFFFFFFFFFFFFFFFF`.

     Example: `xzFinalize (xzUpdate (xzInit, Byte.stringToBytes "123456789")) = 0wx995DC9BBDF1939FA` *)
  val xzFinalize : Word64.word -> Word64.word

  (* `xzCompute v` computes the CRC-64-XZ checksum of `v`.

     Example: `xzCompute (Byte.stringToBytes "123456789") = 0wx995DC9BBDF1939FA` *)
  val xzCompute : Word8Vector.vector -> Word64.word

  (* `xzComputeSlice sl` computes the CRC-64-XZ checksum of slice `sl` without copying. *)
  val xzComputeSlice : Word8VectorSlice.slice -> Word64.word

  (* `xzComputeString s` computes the CRC-64-XZ checksum of raw bytes of `s`.

     Example: `xzComputeString "123456789" = 0wx995DC9BBDF1939FA` *)
  val xzComputeString : string -> Word64.word
end
