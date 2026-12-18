(* Stable natural bottom-up mergesort and sorted-list utilities for `'a list`.

   Area: Data structures, binary, and I/O *)
signature LIST_SORT =
sig
  (* `sort cmp xs` sorts `xs` stably in ascending order under `cmp`.

     Example: `ListSort.sort Int.compare [3, 1, 2, 1] = [1, 1, 2, 3]` *)
  val sort : ('a * 'a -> order) -> 'a list -> 'a list

  (* `sortUnique cmp xs` sorts `xs` stably and keeps only the first of equal elements.

     Example: `ListSort.sortUnique Int.compare [3, 1, 2, 1] = [1, 2, 3]` *)
  val sortUnique : ('a * 'a -> order) -> 'a list -> 'a list

  (* `isSorted cmp xs` is `true` iff `xs` is non-decreasing under `cmp`. *)
  val isSorted : ('a * 'a -> order) -> 'a list -> bool

  (* `merge cmp (xs, ys)` stably merges two already-sorted lists `xs` and `ys`. *)
  val merge : ('a * 'a -> order) -> 'a list * 'a list -> 'a list

  (* `mergeUnique cmp (xs, ys)` merges two sorted lists, deduplicating equal elements. *)
  val mergeUnique : ('a * 'a -> order) -> 'a list * 'a list -> 'a list

  (* `dedupSorted cmp xs` removes adjacent equal elements from sorted list `xs`. *)
  val dedupSorted : ('a * 'a -> order) -> 'a list -> 'a list
end
