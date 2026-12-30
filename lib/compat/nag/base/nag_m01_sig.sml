(* NAG Mark 31.1 Chapter `M01` sorting, ranking, reordering, and searching
   compatibility facade.

   Shallow delegation over `Rank`, `VectorSort`, and `BinarySearch` using
   0-based indexing and canonical NAG `M01` short and long names.

   Area: Mathematics

   Equivalents: NAG Mark 31.1 `M01` (`m01ca`, `m01cb`, `m01da`, `m01db`,
   `m01dc`, `m01ea`, `m01eb`, `m01nb`, `m01nc`, `m01za`, `m01zb`); R `rank`,
   `order`; SciPy `scipy.stats.rankdata`. *)
signature NAG_M01 =
sig
  (* Sort and rank ordering direction. *)
  datatype sort_order =
      Ascending  (* Non-decreasing order from smallest to largest. *)
    | Descending (* Non-increasing order from largest to smallest. *)

  (* Tie-breaking rule for fractional or competition ranking (`Rank.tie_method`). *)
  type tie_method = Rank.tie_method

  (* ---- Sorting (`m01ca`, `m01cb`) ---- *)

  (* `m01ca ord v` returns a stably sorted copy of finite `real` vector `v` in direction `ord`.

     Raises: `Domain` if any element of `v` is `NaN`.

     Equivalents: NAG `m01ca` (`nag_real_sort`); `VectorSort.sort`. *)
  val m01ca : sort_order -> real vector -> real vector

  (* `nag_real_sort ord v` returns a stably sorted copy of finite `real` vector `v` (`m01ca`).

     Raises: `Domain` if any element of `v` is `NaN`.

     Equivalents: NAG `m01ca` (`nag_real_sort`). *)
  val nag_real_sort : sort_order -> real vector -> real vector

  (* `m01cb ord v` returns a stably sorted copy of `int` vector `v` in direction `ord`.

     Equivalents: NAG `m01cb` (`nag_int_sort`); `VectorSort.sort`. *)
  val m01cb : sort_order -> int vector -> int vector

  (* `nag_int_sort ord v` returns a stably sorted copy of `int` vector `v` (`m01cb`).

     Equivalents: NAG `m01cb` (`nag_int_sort`). *)
  val nag_int_sort : sort_order -> int vector -> int vector

  (* ---- Ranking and sort-order index permutations (`m01da`, `m01db`, `m01dc`) ---- *)

  (* `m01da ord v` returns the 0-based stable sort-order permutation of `real` vector `v` under `ord`.

     Raises: `Domain` if any element of `v` is `NaN`.

     Equivalents: NAG `m01da` (`nag_real_rank`); `Rank.orderReal`. *)
  val m01da : sort_order -> real vector -> int vector

  (* `nag_real_rank ord v` returns the 0-based stable sort-order permutation of `real` vector `v` (`m01da`).

     Raises: `Domain` if any element of `v` is `NaN`.

     Equivalents: NAG `m01da` (`nag_real_rank`). *)
  val nag_real_rank : sort_order -> real vector -> int vector

  (* `m01db ord v` returns the 0-based stable sort-order permutation of `int` vector `v` under `ord`.

     Equivalents: NAG `m01db` (`nag_int_rank`); `Rank.orderBy`. *)
  val m01db : sort_order -> int vector -> int vector

  (* `nag_int_rank ord v` returns the 0-based stable sort-order permutation of `int` vector `v` (`m01db`).

     Equivalents: NAG `m01db` (`nag_int_rank`). *)
  val nag_int_rank : sort_order -> int vector -> int vector

  (* `m01dc ord v` returns the 0-based stable sort-order permutation of `string` vector `v` under `ord`.

     Equivalents: NAG `m01dc` (`nag_string_rank`); `Rank.orderBy`. *)
  val m01dc : sort_order -> string vector -> int vector

  (* `nag_string_rank ord v` returns the 0-based stable sort-order permutation of `string` vector `v` (`m01dc`).

     Equivalents: NAG `m01dc` (`nag_string_rank`). *)
  val nag_string_rank : sort_order -> string vector -> int vector

  (* `nag_real_ranks tie v` assigns 1-based `real` ranks to finite elements of `v` under tie policy `tie`.

     Raises: `Domain` if any element of `v` is `NaN`.

     Equivalents: `Rank.rankReal`; R `rank(ties.method=...)`. *)
  val nag_real_ranks : tie_method -> real vector -> real vector

  (* `nag_rank_by tie cmp v` assigns 1-based `real` ranks to elements of `v` under comparator `cmp` and tie rule `tie`.

     Equivalents: `Rank.rankBy`; R `rank(ties.method=...)`. *)
  val nag_rank_by : tie_method -> ('a * 'a -> order) -> 'a vector -> real vector

  (* ---- Reordering (`m01ea`, `m01eb`) ---- *)

  (* `m01ea (p, v)` reorders vector `v` according to 0-based permutation `p` so `out[i] = v[p[i]]`.

     Raises: `Domain` if `p` is not a valid permutation of length `Vector.length v`.

     Equivalents: NAG `m01ea` (`nag_reorder_vector`); `Rank.applyPerm`. *)
  val m01ea : int vector * 'a vector -> 'a vector

  (* `nag_reorder_vector (p, v)` reorders vector `v` according to 0-based permutation `p` (`m01ea`).

     Raises: `Domain` if `p` is not a valid permutation of length `Vector.length v`.

     Equivalents: NAG `m01ea` (`nag_reorder_vector`). *)
  val nag_reorder_vector : int vector * 'a vector -> 'a vector

  (* `m01eb (p, v)` reorders `int` vector `v` according to 0-based permutation `p`.

     Raises: `Domain` if `p` is not a valid permutation of length `Vector.length v`.

     Equivalents: NAG `m01eb` (`nag_reorder_int_vector`); `Rank.applyPerm`. *)
  val m01eb : int vector * int vector -> int vector

  (* `nag_reorder_int_vector (p, v)` reorders `int` vector `v` according to 0-based permutation `p` (`m01eb`).

     Raises: `Domain` if `p` is not a valid permutation of length `Vector.length v`.

     Equivalents: NAG `m01eb` (`nag_reorder_int_vector`). *)
  val nag_reorder_int_vector : int vector * int vector -> int vector

  (* ---- Binary search (`m01nb`, `m01nc`) ---- *)

  (* `m01nb (v, key)` binary-searches ascending finite `real` vector `v` for exact match `key`.

     Raises: `Domain` if `key` or any compared element is `NaN`.

     Equivalents: NAG `m01nb` (`nag_real_bsearch`); `BinarySearch.find`. *)
  val m01nb : real vector * real -> int option

  (* `nag_real_bsearch (v, key)` binary-searches ascending `real` vector `v` for exact match `key` (`m01nb`).

     Raises: `Domain` if `key` or any compared element is `NaN`.

     Equivalents: NAG `m01nb` (`nag_real_bsearch`). *)
  val nag_real_bsearch : real vector * real -> int option

  (* `nag_real_lower_bound (v, key)` returns the least index `i` in ascending `v` with `v[i] >= key`.

     Raises: `Domain` if `key` or any compared element is `NaN`.

     Equivalents: `BinarySearch.lowerBound`. *)
  val nag_real_lower_bound : real vector * real -> int

  (* `m01nc (v, key)` binary-searches ascending `string` vector `v` for exact match `key`.

     Equivalents: NAG `m01nc` (`nag_string_bsearch`); `BinarySearch.find`. *)
  val m01nc : string vector * string -> int option

  (* `nag_string_bsearch (v, key)` binary-searches ascending `string` vector `v` for exact match `key` (`m01nc`).

     Equivalents: NAG `m01nc` (`nag_string_bsearch`). *)
  val nag_string_bsearch : string vector * string -> int option

  (* ---- Permutation utilities (`m01za`, `m01zb`) ---- *)

  (* `m01za p` returns the inverse 0-based permutation `q` satisfying `q[p[i]] = i`.

     Raises: `Domain` if `p` is not a valid 0-based permutation.

     Equivalents: NAG `m01za` (`nag_invert_perm`); `Rank.invertPerm`. *)
  val m01za : int vector -> int vector

  (* `nag_invert_perm p` returns the inverse of 0-based permutation `p` (`m01za`).

     Raises: `Domain` if `p` is not a valid 0-based permutation.

     Equivalents: NAG `m01za` (`nag_invert_perm`). *)
  val nag_invert_perm : int vector -> int vector

  (* `m01zb p` returns `true` when `p` is a valid 0-based permutation of `{0, ..., length p - 1}`.

     Equivalents: NAG `m01zb` (`nag_check_perm`); `Rank.isValidPerm`. *)
  val m01zb : int vector -> bool

  (* `nag_check_perm p` returns `true` when `p` is a valid 0-based permutation (`m01zb`).

     Equivalents: NAG `m01zb` (`nag_check_perm`). *)
  val nag_check_perm : int vector -> bool
end
