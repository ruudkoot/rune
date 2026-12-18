(* Stable sorting and deduplication for immutable `'a vector`.

   Area: Data structures, binary, and I/O *)
signature VECTOR_SORT =
sig
  (* `sort cmp v` returns a stably sorted copy of `v` in O(n log n) time.

     Example: `Vector.sub (VectorSort.sort Int.compare (Vector.fromList [3, 1, 2]), 0) = 1` *)
  val sort : ('a * 'a -> order) -> 'a vector -> 'a vector

  (* `sortUnique cmp v` returns a stably sorted copy of `v` keeping the first of equal elements. *)
  val sortUnique : ('a * 'a -> order) -> 'a vector -> 'a vector

  (* `isSorted cmp v` is `true` iff `v` is non-decreasing under `cmp`. *)
  val isSorted : ('a * 'a -> order) -> 'a vector -> bool
end
