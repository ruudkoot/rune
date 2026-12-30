(* Finite permutations on `{1, ..., n}` following Rune's global Magma/GAP
   right-action convention: `compose (p, q)` satisfies `i^(p * q) = (i^p)^q = q(p(i))`.

   Includes disjoint cycle decomposition, cycle constructors, conjugation,
   commutators, support, parity, Lehmer coding, and `RingCtx.group_ctx`
   adapters.

   Area: Mathematics

   Equivalents: Magma `GrpPermElt`, `CycleDecomposition`, `Order`, `Sign`,
   `Support`; GAP `PermList`, `CycleStructurePerm`; PARI/GP `numtoperm`,
   `permtonum`, `permcycles`, `permorder`, `permsign`; SymPy `Permutation`. *)
signature PERM =
sig
  (* Permutation of `{1, ..., n}` stored as a validated 1-based image vector. *)
  eqtype t

  (* ---- Construction and inspection ---- *)

  (* `identity n` returns the identity permutation on `{1, ..., n}` (`n >= 0`). *)
  val identity : int -> t

  (* `fromImages v` validates a 1-based permutation image vector of `{1, ..., n}`.

     Raises: `MathError.Error` with `Domain` if `v` is not a bijection of `{1, ..., n}`. *)
  val fromImages : int vector -> t

  (* `fromCycles (n, cycs)` constructs the permutation on `{1, ..., n}` given by the right-action product of cycle lists `cycs`.

     Raises: `MathError.Error` with `Domain` if any entry lies outside `1..n` or a cycle repeats a point. *)
  val fromCycles : int * int list list -> t

  (* `toImages p` returns the 1-based image vector `[1^p, ..., n^p]`. *)
  val toImages : t -> int vector

  (* `degree p` returns `n`. *)
  val degree : t -> int

  (* `isIdentity p` returns `true` iff `i^p = i` for all `1 <= i <= degree p`. *)
  val isIdentity : t -> bool

  (* ---- Action and right-action group arithmetic ---- *)

  (* `apply (p, i)` returns `i^p` for `1 <= i <= degree p`.

     Raises: `MathError.Error` with `Domain` if `i` is out of range. *)
  val apply : t * int -> int

  (* `compose (p, q)` returns the Magma/GAP right-action product `p * q` with `i^(p * q) = (i^p)^q = q(p(i))`.

     Raises: `MathError.Error` with `DimensionMismatch` if degrees differ. *)
  val compose : t * t -> t

  (* `composeLeft (p, q)` returns the left-composition `(p o q)(i) = p(q(i))` (retained explicitly for PARI compatibility).

     Raises: `MathError.Error` with `DimensionMismatch` if degrees differ. *)
  val composeLeft : t * t -> t

  (* `inv p` returns the inverse permutation `p^-1`. *)
  val inv : t -> t

  (* `pow (p, k)` computes `p^k` for any signed integer `k` via cycle powers. *)
  val pow : t * IntInf.int -> t

  (* `conjugate (p, g)` computes `g^-1 * p * g` under right-action multiplication.

     Raises: `MathError.Error` with `DimensionMismatch` if degrees differ. *)
  val conjugate : t * t -> t

  (* `commutator (p, q)` computes `[p, q] = p^-1 * q^-1 * p * q` under right-action multiplication.

     Raises: `MathError.Error` with `DimensionMismatch` if degrees differ. *)
  val commutator : t * t -> t

  (* ---- Cycle structure, support, order, sign, and Lehmer rank ---- *)

  (* `cycles p` decomposes `p` into canonical disjoint cycles (including 1-cycles).

     Equivalents: Magma `CycleDecomposition`; PARI/GP `permcycles`; SymPy `Permutation.full_cyclic_form`. *)
  val cycles : t -> int list list

  (* `support p` returns the sorted list of points `i in 1..n` with `i^p <> i`.

     Equivalents: Magma `Support`. *)
  val support : t -> int list

  (* `order p` computes the multiplicative order of `p` as the LCM of cycle lengths.

     Equivalents: Magma `Order`; PARI/GP `permorder`; SymPy `Permutation.order`. *)
  val order : t -> IntInf.int

  (* `sign p` returns `1` for even permutations and `~1` for odd permutations.

     Equivalents: Magma `Sign`; PARI/GP `permsign`; SymPy `Permutation.signature`. *)
  val sign : t -> int

  (* `numToPerm (n, k)` returns the `k`-th permutation of `S_n` (`0 <= k < n!`) in PARI's Lehmer order.

     Raises: `MathError.Error` with `Domain` if `n < 0` or `k` is out of range.

     Equivalents: PARI/GP `numtoperm`. *)
  val numToPerm : int * IntInf.int -> t

  (* `permToNum p` returns the PARI Lehmer rank `k in [0, n!)` of `p`.

     Equivalents: PARI/GP `permtonum`. *)
  val permToNum : t -> IntInf.int

  (* `groupCtx n` exposes the symmetric group `S_n` as a first-class `RingCtx.group_ctx`. *)
  val groupCtx : int -> t RingCtx.group_ctx
end
