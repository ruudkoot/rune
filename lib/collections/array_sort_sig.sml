(* Stable mergesort and zero-extra-allocation in-place heapsort for `'a array`.

   Area: Data structures, binary, and I/O *)
signature ARRAY_SORT =
sig
  (* `sort cmp arr` sorts `arr` stably in O(n log n) time using one auxiliary array.

     Example: `let val a = Array.fromList [3, 1, 2] in ArraySort.sort Int.compare a; Array.sub (a, 0) = 1 end` *)
  val sort : ('a * 'a -> order) -> 'a array -> unit

  (* `sortInPlace cmp arr` sorts `arr` in O(n log n) worst-case time with O(1) extra heap space (introsort). *)
  val sortInPlace : ('a * 'a -> order) -> 'a array -> unit

  (* `sortSlice cmp (arr, lo, len)` stably sorts the subarray `arr[lo .. lo + len - 1]`.

     Raises: `Subscript` if `lo < 0`, `len < 0`, or `lo + len > Array.length arr`. *)
  val sortSlice : ('a * 'a -> order) -> 'a array * int * int -> unit

  (* `sortSliceInPlace cmp (arr, lo, len)` sorts `arr[lo .. lo + len - 1]` in place with O(1) extra space.

     Raises: `Subscript` if `lo < 0`, `len < 0`, or `lo + len > Array.length arr`. *)
  val sortSliceInPlace : ('a * 'a -> order) -> 'a array * int * int -> unit

  (* `isSorted cmp arr` is `true` iff `arr` is non-decreasing under `cmp`. *)
  val isSorted : ('a * 'a -> order) -> 'a array -> bool
end
