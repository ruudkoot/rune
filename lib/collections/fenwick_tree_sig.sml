(* Tier-A portable 0-based Fenwick Tree (Binary Indexed Tree) supporting
   O(log n) point updates and prefix-sum queries over arbitrary commutative
   groups.

   Area: Data structures, binary, and I/O

   Equivalents: Google OR-Tools v10.0 `ortools/algorithms/binary_indexed_tree.h`
   (`BinaryIndexedTree`).

   See also: `SEGMENT_TREE`, `SPARSE_TABLE` *)
signature FENWICK_TREE =
sig
  (* Mutable 0-based Binary Indexed Tree storing elements of type `'a`. *)
  type 'a t

  (* `create {size, zero, add}` allocates a zero-initialized Fenwick tree of length `size`.

     Raises: `Size` if `size < 0`. *)
  val create : {size : int, zero : 'a, add : 'a * 'a -> 'a} -> 'a t

  (* `fromVector {zero, add} v` constructs a Fenwick tree initialized from `v` in O(n) time. *)
  val fromVector : {zero : 'a, add : 'a * 'a -> 'a} -> 'a vector -> 'a t

  (* `length tree` returns the number of elements in `tree`. *)
  val length : 'a t -> int

  (* `addAt (tree, idx, delta)` adds `delta` to index `idx` in O(log n) time.

     Raises: `Subscript` if `idx < 0` or `idx >= length tree`. *)
  val addAt : 'a t * int * 'a -> unit

  (* `prefixSum (tree, idx)` returns the sum of entries `0 .. idx` inclusive (or `zero` if `idx < 0`).

     Raises: `Subscript` if `idx >= length tree`. *)
  val prefixSum : 'a t * int -> 'a

  (* `rangeSum sub (tree, lo, hi)` returns the sum of entries `lo .. hi` inclusive using group subtraction `sub`.

     Returns `zero` when `lo > hi`.

     Raises: `Subscript` if `lo < 0` or `hi >= length tree` when `lo <= hi`. *)
  val rangeSum : ('a * 'a -> 'a) -> 'a t * int * int -> 'a
end
