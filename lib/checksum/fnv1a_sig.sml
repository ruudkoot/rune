(* Portable 32-bit and 64-bit FNV-1a non-cryptographic hashes (relocated from `lib/digest`).

   Area: Data structures, binary, and I/O *)
signature FNV1A =
sig
  (* Initial 32-bit FNV-1a offset basis (`0wx811C9DC5`). *)
  val init32 : Word32.word

  (* `updateByte32 (h, b)` updates 32-bit FNV-1a state `h` with byte `b`. *)
  val updateByte32 : Word32.word * Word8.word -> Word32.word

  (* `updateSlice32 (h, sl)` updates 32-bit FNV-1a state `h` over `sl`. *)
  val updateSlice32 : Word32.word * Word8VectorSlice.slice -> Word32.word

  (* `hash32 s` computes the 32-bit FNV-1a hash of string `s`.

     Example: `Fnv1a.hash32 "" = Fnv1a.init32` *)
  val hash32 : string -> Word32.word

  (* `hashBytes32 v` computes the 32-bit FNV-1a hash of `v`. *)
  val hashBytes32 : Word8Vector.vector -> Word32.word

  (* Initial 64-bit FNV-1a offset basis (`0wxCBF29CE484222325`). *)
  val init64 : Word64.word

  (* `updateByte64 (h, b)` updates 64-bit FNV-1a state `h` with byte `b`. *)
  val updateByte64 : Word64.word * Word8.word -> Word64.word

  (* `updateSlice64 (h, sl)` updates 64-bit FNV-1a state `h` over `sl`. *)
  val updateSlice64 : Word64.word * Word8VectorSlice.slice -> Word64.word

  (* `hash64 s` computes the 64-bit FNV-1a hash of string `s`.

     Example: `Fnv1a.hash64 "" = Fnv1a.init64` *)
  val hash64 : string -> Word64.word

  (* `hashBytes64 v` computes the 64-bit FNV-1a hash of `v`. *)
  val hashBytes64 : Word8Vector.vector -> Word64.word
end
