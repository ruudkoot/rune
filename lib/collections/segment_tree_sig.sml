(* Tier-A portable generic associative-monoid Segment Tree supporting O(log n)
   point updates and arbitrary `[lo, hi]` range fold queries.

   Area: Data structures, binary, and I/O

   Equivalents: Google OR-Tools v10.0 `ortools/util/monoid_operation_tree.h`
   (`MonoidOperationTree`).

   See also: `FENWICK_TREE`, `SPARSE_TABLE` *)
signature SEGMENT_TREE =
sig
  (* Mutable 0-based segment tree maintaining monoid products over `'a`. *)
  type 'a t

  (* `create {size, identity, combine}` allocates a segment tree of length `size` filled with `identity`.

     Raises: `Size` if `size < 0`. *)
  val create : {size : int, identity : 'a, combine : 'a * 'a -> 'a} -> 'a t

  (* `fromVector {identity, combine} v` builds a segment tree from `v` in O(n) time. *)
  val fromVector : {identity : 'a, combine : 'a * 'a -> 'a} -> 'a vector -> 'a t

  (* `length tree` returns the number of leaf elements in `tree`. *)
  val length : 'a t -> int

  (* `sub (tree, idx)` returns the leaf value at index `idx` in O(1) time.

     Raises: `Subscript` if `idx < 0` or `idx >= length tree`. *)
  val sub : 'a t * int -> 'a

  (* `update (tree, idx, value)` sets index `idx` to `value` and recomputes ancestors in O(log n) time.

     Raises: `Subscript` if `idx < 0` or `idx >= length tree`. *)
  val update : 'a t * int * 'a -> unit

  (* `query (tree, lo, hi)` folds `combine` over `[lo, hi]` inclusive in O(log n) time (`identity` if `lo > hi`).

     Raises: `Subscript` if `lo < 0` or `hi >= length tree` when `lo <= hi`. *)
  val query : 'a t * int * int -> 'a

  (* `result tree` returns the root monoid fold over all elements in O(1) time. *)
  val result : 'a t -> 'a
end
