(* Adler-32 checksum (RFC 1950) used in ZLIB streams.

   Adler-32 combines two 16-bit sums modulo 65521 (`s1` starting at 1, `s2`
   starting at 0) packed as `(s2 << 16) | s1`. No finalisation step is needed.

   Area: Compression *)
signature ADLER32 =
sig
  (* Initial Adler-32 value (`0wx00000001`, representing `s1 = 1, s2 = 0`). *)
  val init : Word32.word

  (* `updateSlice (adler, sl)` updates Adler-32 state `adler` over slice `sl`. *)
  val updateSlice : Word32.word * Word8VectorSlice.slice -> Word32.word

  (* `update (adler, v)` updates Adler-32 state `adler` over byte vector `v`.

     Example: `update (update (init, Byte.stringToBytes "Wiki"), Byte.stringToBytes "pedia") = 0wx11E60398` *)
  val update : Word32.word * Word8Vector.vector -> Word32.word

  (* `compute v` is the RFC 1950 Adler-32 checksum of byte vector `v`.

     Example: `compute (Byte.stringToBytes "") = 0wx00000001` *)
  val compute : Word8Vector.vector -> Word32.word

  (* `computeString s` is the RFC 1950 Adler-32 checksum of raw bytes of `s`.

     Example: `computeString "Wikipedia" = 0wx11E60398` *)
  val computeString : string -> Word32.word
end
