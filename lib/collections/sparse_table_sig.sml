(* Tier-A portable immutable Sparse Table for O(1) idempotent range queries.

   Preprocesses a static vector in O(n log n) time to answer minimum, maximum,
   GCD, or any associative idempotent range query in O(1).

   Area: Data structures, binary, and I/O

   Equivalents: Google OR-Tools v10.0 `ortools/util/range_minimum_query.h`
   (`RangeMinimumQuery`, `RangeMinimumIndexQuery`).

   See also: `SEGMENT_TREE`, `FENWICK_TREE` *)
signature SPARSE_TABLE =
sig
  (* Immutable sparse table for O(1) idempotent range queries over `'a`. *)
  type 'a t

  (* `build combine v` preprocesses vector `v` using associative idempotent `combine` in O(n log n). *)
  val build : ('a * 'a -> 'a) -> 'a vector -> 'a t

  (* `length tbl` returns the number of elements covered by `tbl`. *)
  val length : 'a t -> int

  (* `query (tbl, lo, hi)` evaluates `combine` over `[lo, hi]` inclusive in O(1) time.

     Raises: `Subscript` if `lo < 0`, `hi >= length tbl`, or `lo > hi`. *)
  val query : 'a t * int * int -> 'a

  (* `buildArgMin cmp v` builds a sparse table returning the leftmost index minimizing `v` under `cmp`. *)
  val buildArgMin : ('a * 'a -> order) -> 'a vector -> int t

  (* `buildArgMax cmp v` builds a sparse table returning the leftmost index maximizing `v` under `cmp`. *)
  val buildArgMax : ('a * 'a -> order) -> 'a vector -> int t
end
