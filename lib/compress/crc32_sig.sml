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

  (* `finish crc` finalises running CRC-32 state `crc` by XOR with 0xFFFFFFFF.

     Example: `finish (update (init, Byte.stringToBytes "123456789")) = 0wxCBF43926` *)
  val finish : Word32.word -> Word32.word

  (* `compute v` is the IEEE 802.3 CRC-32 checksum of byte vector `v`.

     Example: `compute (Byte.stringToBytes "") = 0wx00000000` *)
  val compute : Word8Vector.vector -> Word32.word

  (* `computeString s` is the IEEE 802.3 CRC-32 checksum of raw bytes of `s`.

     Example: `computeString "123456789" = 0wxCBF43926` *)
  val computeString : string -> Word32.word
end
