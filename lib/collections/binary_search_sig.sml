(* Index-based and sequence binary search over sorted ranges, vectors, and arrays.

   Area: Data structures, binary, and I/O *)
signature BINARY_SEARCH =
sig
  (* `partitionPoint pred (lo, hi)` finds the least `i` in `[lo, hi]` where `pred i` is `false`.

     Assumes `pred` is true on `[lo, k)` and false on `[k, hi)`. Allocation-free for
     packed stride tables.

     Example: `BinarySearch.partitionPoint (fn i => i < 7) (0, 10) = 7` *)
  val partitionPoint : (int -> bool) -> int * int -> int

  (* `lowerBound cmp (v, key)` returns the least index `i` where `cmp (v[i], key) <> LESS`.

     Example: `BinarySearch.lowerBound Int.compare (Vector.fromList [1, 3, 3, 5], 3) = 1` *)
  val lowerBound : ('a * 'b -> order) -> 'a vector * 'b -> int

  (* `upperBound cmp (v, key)` returns the least index `i` where `cmp (v[i], key) = GREATER`. *)
  val upperBound : ('a * 'b -> order) -> 'a vector * 'b -> int

  (* `find cmp (v, key)` returns `SOME i` for an index where `cmp (v[i], key) = EQUAL`, or `NONE`. *)
  val find : ('a * 'b -> order) -> 'a vector * 'b -> int option

  (* `lowerBoundArray cmp (a, key)` returns the least index `i` where `cmp (a[i], key) <> LESS`. *)
  val lowerBoundArray : ('a * 'b -> order) -> 'a array * 'b -> int

  (* `upperBoundArray cmp (a, key)` returns the least index `i` where `cmp (a[i], key) = GREATER`. *)
  val upperBoundArray : ('a * 'b -> order) -> 'a array * 'b -> int

  (* `findArray cmp (a, key)` returns `SOME i` for an index where `cmp (a[i], key) = EQUAL`, or `NONE`. *)
  val findArray : ('a * 'b -> order) -> 'a array * 'b -> int option
end
