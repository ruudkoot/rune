(* Finite permutations on `{1, ..., n}` with Lehmer coding, disjoint cycle
   decomposition, order, and parity.

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `numtoperm`, `permtonum`, `permcycles`, `permorder`,
   `permsign`; SymPy `Permutation`; SageMath `Permutation`. *)
signature PERM =
sig
  (* Permutation of `{1, ..., n}` stored as a validated 1-based image vector. *)
  eqtype t

  (* `identity n` returns the identity permutation on `{1, ..., n}` (`n >= 0`). *)
  val identity : int -> t

  (* `fromImages v` validates a 1-based permutation image vector of `{1, ..., n}`.

     Raises: `MathError.Error` with `Domain` if `v` is not a bijection of `{1, ..., n}`. *)
  val fromImages : int vector -> t

  (* `toImages p` returns the 1-based image vector `[p(1), ..., p(n)]`. *)
  val toImages : t -> int vector

  (* `degree p` returns `n`. *)
  val degree : t -> int

  (* `apply (p, i)` returns `p(i)` for `1 <= i <= degree p`.

     Raises: `MathError.Error` with `Domain` if `i` is out of range. *)
  val apply : t * int -> int

  (* `compose (p, q)` returns `(p o q)(i) = p(q(i))`.

     Raises: `MathError.Error` with `DimensionMismatch` if degrees differ. *)
  val compose : t * t -> t

  (* `inv p` returns the inverse permutation `p^-1`. *)
  val inv : t -> t

  (* `cycles p` decomposes `p` into canonical disjoint cycles (including 1-cycles).

     Equivalents: PARI/GP `permcycles`; SymPy `Permutation.full_cyclic_form`. *)
  val cycles : t -> int list list

  (* `order p` computes the multiplicative order of `p` as the LCM of cycle lengths.

     Equivalents: PARI/GP `permorder`; SymPy `Permutation.order`. *)
  val order : t -> IntInf.int

  (* `sign p` returns `1` for even permutations and `~1` for odd permutations.

     Equivalents: PARI/GP `permsign`; SymPy `Permutation.signature`. *)
  val sign : t -> int

  (* `numToPerm (n, k)` returns the `k`-th permutation of `S_n` (`0 <= k < n!`) in PARI's Lehmer order.

     Raises: `MathError.Error` with `Domain` if `n < 0` or `k` is out of range.

     Equivalents: PARI/GP `numtoperm`. *)
  val numToPerm : int * IntInf.int -> t

  (* `permToNum p` returns the PARI Lehmer rank `k in [0, n!)` of `p`.

     Equivalents: PARI/GP `permtonum`. *)
  val permToNum : t -> IntInf.int
end
