(* 16-bit cyclic redundancy checks: CRC-16-IBM / ARC (reflected polynomial
   0xA001, init 0x0000, used by LHA / LHarc / LArc / PMarc) and CRC-16-CCITT
   (MSB-first polynomial 0x1021, XMODEM).

   Area: Compression *)
signature CRC16 =
sig
  (* ---- CRC-16-IBM / ARC (poly 0xA001 reflected, init 0x0000, Check = 0xBB3D) ---- *)

  (* Initial running CRC-16-IBM state (`0wx0000`). *)
  val ibmInit : Word32.word

  (* `ibmUpdateByte (crc, b)` advances running CRC-16-IBM state `crc` by byte `b`. *)
  val ibmUpdateByte : Word32.word * Word8.word -> Word32.word

  (* `ibmUpdateSlice (crc, sl)` advances running CRC-16-IBM state `crc` over `sl`. *)
  val ibmUpdateSlice : Word32.word * Word8VectorSlice.slice -> Word32.word

  (* `ibmUpdate (crc, v)` advances running CRC-16-IBM state `crc` over `v`. *)
  val ibmUpdate : Word32.word * Word8Vector.vector -> Word32.word

  (* `ibmUpdateArraySlice (crc, sl)` advances running CRC-16-IBM state `crc` over mutable slice `sl`. *)
  val ibmUpdateArraySlice : Word32.word * Word8ArraySlice.slice -> Word32.word

  (* `ibmCompute v` computes the 16-bit CRC-16-IBM checksum of `v` (`0x0000..0xFFFF`).

     Example: `ibmCompute (Byte.stringToBytes "123456789") = 0wxBB3D` *)
  val ibmCompute : Word8Vector.vector -> Word32.word

  (* `ibmComputeSlice sl` computes the 16-bit CRC-16-IBM checksum of slice `sl`. *)
  val ibmComputeSlice : Word8VectorSlice.slice -> Word32.word

  (* `ibmComputeString s` computes the 16-bit CRC-16-IBM checksum of raw bytes of `s`.

     Example: `ibmComputeString "123456789" = 0wxBB3D` *)
  val ibmComputeString : string -> Word32.word

  (* ---- CRC-16-CCITT (poly 0x1021 MSB-first, XMODEM Check = 0x31C3) ---- *)

  (* Initial running CRC-16-CCITT/XMODEM state (`0wx0000`). *)
  val ccittInit : Word32.word

  (* `ccittUpdateByte (crc, b)` advances running CRC-16-CCITT state `crc` by byte `b`. *)
  val ccittUpdateByte : Word32.word * Word8.word -> Word32.word

  (* `ccittUpdateSlice (crc, sl)` advances running CRC-16-CCITT state `crc` over `sl`. *)
  val ccittUpdateSlice : Word32.word * Word8VectorSlice.slice -> Word32.word

  (* `ccittUpdateArraySlice (crc, sl)` advances running CRC-16-CCITT state `crc` over mutable slice `sl`. *)
  val ccittUpdateArraySlice : Word32.word * Word8ArraySlice.slice -> Word32.word

  (* `ccittCompute v` computes the 16-bit CRC-16-CCITT/XMODEM checksum of `v`.

     Example: `ccittCompute (Byte.stringToBytes "123456789") = 0wx31C3` *)
  val ccittCompute : Word8Vector.vector -> Word32.word

  (* ---- CRC-16-BUYPASS / UMTS / FLAC (poly 0x8005 MSB-first, init 0x0000, Check = 0xFEE8) ---- *)

  (* Initial running CRC-16-BUYPASS/FLAC state (`0wx0000`). *)
  val buypassInit : Word32.word

  (* `buypassUpdateByte (crc, b)` advances running CRC-16-BUYPASS/FLAC state `crc` by byte `b`. *)
  val buypassUpdateByte : Word32.word * Word8.word -> Word32.word

  (* `buypassUpdateSlice (crc, sl)` advances running CRC-16-BUYPASS/FLAC state `crc` over `sl`. *)
  val buypassUpdateSlice : Word32.word * Word8VectorSlice.slice -> Word32.word

  (* `buypassUpdate (crc, v)` advances running CRC-16-BUYPASS/FLAC state `crc` over `v`. *)
  val buypassUpdate : Word32.word * Word8Vector.vector -> Word32.word

  (* `buypassCompute v` computes the 16-bit CRC-16-BUYPASS/FLAC checksum of `v`.

     Example: `buypassCompute (Byte.stringToBytes "123456789") = 0wxFEE8` *)
  val buypassCompute : Word8Vector.vector -> Word32.word

  (* `buypassComputeSlice sl` computes the 16-bit CRC-16-BUYPASS/FLAC checksum of slice `sl`. *)
  val buypassComputeSlice : Word8VectorSlice.slice -> Word32.word
end
