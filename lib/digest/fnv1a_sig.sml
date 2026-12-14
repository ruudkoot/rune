(* Portable 32-bit and 64-bit FNV-1a non-cryptographic hash functions.

   Uses explicit `Word32.word` and `Word64.word` arithmetic so 31-bit and
   63-bit Standard ML hosts produce identical hash values.

   Area: Digests *)
signature FNV1A =
sig
  (* Standard 32-bit FNV-1a offset basis (`0wx811C9DC5`). *)
  val init32 : Word32.word

  (* `updateByte32 (h, b)` folds one byte `b` into 32-bit FNV-1a state `h`. *)
  val updateByte32 : Word32.word * Word8.word -> Word32.word

  (* `updateString32 (h, s)` folds all bytes of `s` into 32-bit FNV-1a state `h`. *)
  val updateString32 : Word32.word * string -> Word32.word

  (* `updateBytes32 (h, v)` folds all bytes of `v` into 32-bit FNV-1a state `h`. *)
  val updateBytes32 : Word32.word * Word8Vector.vector -> Word32.word

  (* `updateInt32 (h, n)` folds integer `n` into 32-bit FNV-1a state `h`. *)
  val updateInt32 : Word32.word * int -> Word32.word

  (* `hash32 s` computes the 32-bit FNV-1a hash of string `s`.

     Example: `Fnv1a.hash32 "" = Fnv1a.init32` *)
  val hash32 : string -> Word32.word

  (* `hashBytes32 v` computes the 32-bit FNV-1a hash of `v`. *)
  val hashBytes32 : Word8Vector.vector -> Word32.word

  (* Standard 64-bit FNV-1a offset basis (`0wxCBF29CE484222325`). *)
  val init64 : Word64.word

  (* `updateByte64 (h, b)` folds one byte `b` into 64-bit FNV-1a state `h`. *)
  val updateByte64 : Word64.word * Word8.word -> Word64.word

  (* `updateString64 (h, s)` folds all bytes of `s` into 64-bit FNV-1a state `h`. *)
  val updateString64 : Word64.word * string -> Word64.word

  (* `updateBytes64 (h, v)` folds all bytes of `v` into 64-bit FNV-1a state `h`. *)
  val updateBytes64 : Word64.word * Word8Vector.vector -> Word64.word

  (* `hash64 s` computes the 64-bit FNV-1a hash of string `s`.

     Example: `Fnv1a.hash64 "" = Fnv1a.init64` *)
  val hash64 : string -> Word64.word

  (* `hashBytes64 v` computes the 64-bit FNV-1a hash of `v`. *)
  val hashBytes64 : Word8Vector.vector -> Word64.word
end
