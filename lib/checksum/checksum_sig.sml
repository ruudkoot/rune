(* Uniform incremental and one-shot byte checksum interface.

   Implemented by `Crc8`, `Crc16Ibm`, `Crc16Ccitt`, `Crc16Buypass`, `Crc32`,
   `Crc32Ogg`, `Crc32Bzip2`, `Crc64Xz`, `Adler32`, `Fnv1a32`, and `Fnv1a64`.

   Area: Data structures, binary, and I/O *)
signature CHECKSUM =
sig
  (* Checksum state and output word type (`Word8.word`, `Word32.word`, or `Word64.word`). *)
  eqtype value

  (* Initial running checksum state before any bytes are incorporated. *)
  val init : value

  (* `updateByte (st, b)` advances running checksum state `st` by byte `b`. *)
  val updateByte : value * Word8.word -> value

  (* `updateSlice (st, sl)` advances running checksum state `st` over immutable slice `sl`. *)
  val updateSlice : value * Word8VectorSlice.slice -> value

  (* `update (st, v)` advances running checksum state `st` over byte vector `v`. *)
  val update : value * Word8Vector.vector -> value

  (* `updateArraySlice (st, sl)` advances running checksum state `st` over mutable slice `sl`. *)
  val updateArraySlice : value * Word8ArraySlice.slice -> value

  (* `finish st` finalizes running checksum state `st` (identity when no final XOR applies).

     Example: `Crc32.finish (Crc32.update (Crc32.init, Byte.stringToBytes "123456789")) = 0wxCBF43926` *)
  val finish : value -> value

  (* `compute v` computes the checksum of byte vector `v`.

     Example: `Crc8.compute (Byte.stringToBytes "123456789") = 0wxF4` *)
  val compute : Word8Vector.vector -> value

  (* `computeSlice sl` computes the checksum of slice `sl` without copying. *)
  val computeSlice : Word8VectorSlice.slice -> value

  (* `computeString s` computes the checksum of the raw bytes of string `s`.

     Example: `Adler32.computeString "Wikipedia" = 0wx11E60398` *)
  val computeString : string -> value
end
