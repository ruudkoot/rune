(* Ranking with tie-breaking, sort-order index vectors, and permutation utilities.

   Portable Tier-A SML '97 module (zero Rune-only Basis extensions) serving
   `lib/stats`, `lib/math/*`, and NAG `M01` compatibility.

   Area: Data structures, binary, and I/O

   Equivalents: NAG Mark 31.1 `M01` (`m01da`, `m01db`, `m01dc`, `m01ea`,
   `m01eb`, `m01za`, `m01zb`); R `rank`, `order`; SciPy `scipy.stats.rankdata`. *)
signature RANK =
sig
  (* Tie-breaking policy for equal elements during ranking. *)
  datatype tie_method =
      Average (* Assign the arithmetic mean of 1-based ordinal positions to tied elements (midranks). *)
    | Min     (* Assign the minimum 1-based position to all tied elements (competition ranking). *)
    | Max     (* Assign the maximum 1-based position to all tied elements. *)
    | Dense   (* Assign consecutive 1-based ranks with no gaps after ties. *)
    | Ordinal (* Assign distinct 1-based ranks in stable input order. *)

  (* `orderBy cmp v` returns a 0-based index permutation `p` such that `v[p[0]] <= v[p[1]] <= ...` stably.

     Equivalents: NAG `m01da`; R `order`; NumPy `argsort(kind="stable")`. *)
  val orderBy : ('a * 'a -> order) -> 'a vector -> int vector

  (* `orderReal v` returns a 0-based index permutation sorting finite `real` values ascending stably.

     Raises: `Domain` if any element of `v` is `NaN`. *)
  val orderReal : real vector -> int vector

  (* `rankBy tie cmp v` assigns 1-based `real` ranks to each element of `v` under comparator `cmp` and tie rule `tie`.

     Equivalents: R `rank(ties.method=...)`; SciPy `scipy.stats.rankdata`. *)
  val rankBy : tie_method -> ('a * 'a -> order) -> 'a vector -> real vector

  (* `rankReal tie v` assigns 1-based `real` ranks to finite elements of `v` under tie rule `tie`.

     Raises: `Domain` if any element of `v` is `NaN`. *)
  val rankReal : tie_method -> real vector -> real vector

  (* `isValidPerm p` returns `true` when `p` is a bijection on `{0, ..., length p - 1}`.

     Equivalents: NAG `m01zb` (`nag_check_perm`). *)
  val isValidPerm : int vector -> bool

  (* `invertPerm p` returns the inverse 0-based permutation `q` satisfying `q[p[i]] = i`.

     Raises: `Domain` if `p` is not a valid 0-based permutation.

     Equivalents: NAG `m01za` (`nag_invert_perm`). *)
  val invertPerm : int vector -> int vector

  (* `applyPerm (p, v)` returns the reordered vector `w` with `w[i] = v[p[i]]`.

     Raises: `Domain` if `p` is not a valid permutation of length `Vector.length v`.

     Equivalents: NAG `m01ea` (`nag_reorder_vector`). *)
  val applyPerm : int vector * 'a vector -> 'a vector

  (* `applyPermInPlace (p, a)` reorders array `a` in-place via cycle decomposition so `a'[i] = a[p[i]]`.

     Raises: `Domain` if `p` is not a valid permutation of length `Array.length a`. *)
  val applyPermInPlace : int vector * 'a array -> unit
end
