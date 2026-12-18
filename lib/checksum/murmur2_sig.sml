(* 32-bit MurmurHash2 non-cryptographic hash (relocated from `lib/digest`).

   Area: Data structures, binary, and I/O *)
signature MURMUR2 =
sig
  (* `hash {seed, data}` computes the 32-bit MurmurHash2 of byte vector `data` with `seed`.

     Example: `Murmur2.hash {seed = 0w0, data = Byte.stringToBytes ""} = 0w0` *)
  val hash : {seed : Word32.word, data : Word8Vector.vector} -> Word32.word

  (* `hashSlice {seed, slice}` computes the 32-bit MurmurHash2 of slice `slice` with `seed`. *)
  val hashSlice : {seed : Word32.word, slice : Word8VectorSlice.slice} -> Word32.word

  (* `hashString {seed, data}` computes the 32-bit MurmurHash2 of string `data` with `seed`. *)
  val hashString : {seed : Word32.word, data : string} -> Word32.word
end
