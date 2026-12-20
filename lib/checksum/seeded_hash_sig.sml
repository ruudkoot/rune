(* Harmonized seeded non-cryptographic hash interface (`Xxh32`, `Xxh64`, `Murmur2`),
   uniformly `Word8Vector.vector`-primary with `(seed, data)` tuple arguments.

   Area: Data structures, binary, and I/O *)
signature SEEDED_HASH =
sig
  (* Streaming accumulator state (for streaming algorithms) or buffered byte state. *)
  type state

  (* Output hash word (`Word32.word` or `Word64.word`). *)
  eqtype value

  (* `init seed` initializes a streaming hash state with `seed`. *)
  val init : value -> state

  (* `updateByte (st, b)` absorbs byte `b` into `st`. *)
  val updateByte : state * Word8.word -> state

  (* `updateSlice (st, sl)` absorbs slice `sl` into `st`. *)
  val updateSlice : state * Word8VectorSlice.slice -> state

  (* `update (st, v)` absorbs vector `v` into `st`. *)
  val update : state * Word8Vector.vector -> state

  (* `updateArraySlice (st, sl)` absorbs mutable slice `sl` into `st`. *)
  val updateArraySlice : state * Word8ArraySlice.slice -> state

  (* `finish st` returns the finalized hash word without mutating earlier snapshots. *)
  val finish : state -> value

  (* `hash (seed, v)` computes the one-shot seeded hash of byte vector `v`.

     Example: `Murmur2.hash (0w0, Byte.stringToBytes "") = 0w0` *)
  val hash : value * Word8Vector.vector -> value

  (* `hashSlice (seed, sl)` computes the one-shot seeded hash of slice `sl`. *)
  val hashSlice : value * Word8VectorSlice.slice -> value

  (* `hashString (seed, s)` computes the one-shot seeded hash of raw bytes of `s`. *)
  val hashString : value * string -> value
end
