(* Seeded streaming and one-shot xxHash (`Xxh32` for LZ4, `Xxh64` for Zstandard).

   Area: Data structures, binary, and I/O *)
signature XXHASH =
sig
  (* Mutable or persistent streaming xxHash accumulator. *)
  type state

  (* Output hash word (`Word32.word` for `Xxh32`, `Word64.word` for `Xxh64`). *)
  eqtype digest

  (* `init seed` initializes a streaming xxHash state with `seed`. *)
  val init : digest -> state

  (* `updateSlice (st, sl)` absorbs slice `sl` into `st`. *)
  val updateSlice : state * Word8VectorSlice.slice -> state

  (* `update (st, v)` absorbs vector `v` into `st`. *)
  val update : state * Word8Vector.vector -> state

  (* `updateArraySlice (st, sl)` absorbs mutable slice `sl` into `st`. *)
  val updateArraySlice : state * Word8ArraySlice.slice -> state

  (* `finish st` returns the finalized xxHash digest without mutating earlier snapshots. *)
  val finish : state -> digest

  (* `hash (seed, v)` computes the one-shot xxHash of `v` with `seed`.

     Example: `Xxh32.hash (0w0, Byte.stringToBytes "") = 0wx02CC5D05` *)
  val hash : digest * Word8Vector.vector -> digest

  (* `hashSlice (seed, sl)` computes the one-shot xxHash of `sl` with `seed`. *)
  val hashSlice : digest * Word8VectorSlice.slice -> digest

  (* `hashString (seed, s)` computes the one-shot xxHash of raw bytes of `s` with `seed`. *)
  val hashString : digest * string -> digest
end
