(* Hashable equality keys for mutable hash tables and interning tables.

   Area: Data structures, binary, and I/O *)
signature HASH_KEY =
sig
  (* The key type stored in a hash or interning table. *)
  type hash_key

  (* `hash k` computes a deterministic 32-bit hash consistent with `same`. *)
  val hash : hash_key -> Word32.word

  (* `same (a, b)` tests key equality (`same (a, b)` implies `hash a = hash b`). *)
  val same : hash_key * hash_key -> bool
end
