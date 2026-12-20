(* Finite abelian groups (elementary divisors, subgroup lattice enumeration,
   character duality) and finite permutations (`Perm`).

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `subgrouplist`, `charconj`, `chardiv`, `chareval`,
   `chargalois`, `charker`, `charmul`, `charorder`, `charpow`, `numtoperm`,
   `permtonum`, `permcycles`, `permorder`, `permsign`; SageMath
   `AdditiveAbelianGroup`, `Permutation`. *)
signature ABELIAN_GROUP =
sig
  (* ---- Types ---- *)

  (* Finite abelian group given by elementary divisors `d_1 | ... | d_r` (`cyc` in descending divisibility order matching PARI: `d_k | d_{k-1}`). *)
  type t = {
    order : IntInf.int,
    cyc : IntInf.int list
  }

  (* Finite abelian group character represented by exponents modulo `cyc`. *)
  type char_elem = IntInf.int list

  (* HNF subgroup descriptor (columns generating a subgroup of `Z^r / diag(cyc)`). *)
  type subgroup = {
    index : IntInf.int,
    hnfCols : IntInf.int vector vector
  }

  (* ---- Group structure and subgroup enumeration ---- *)

  (* `fromCyc cyc` normalizes positive cyclic invariants into descending divisibility chain `d_r | ... | d_1`.

     Raises: `MathError.Error` with `Domain` if any entry is `<= 0`. *)
  val fromCyc : IntInf.int list -> t

  (* `order g` returns the cardinality `|g|`. *)
  val order : t -> IntInf.int

  (* `cyc g` returns the elementary divisors `[d_1, ..., d_r]` with `d_{i+1} | d_i`. *)
  val cyc : t -> IntInf.int list

  (* `subgroupList {bound, exactIndex} g` enumerates all subgroups of `g` of index `<= bound` (or exact index when `exactIndex = true`).

     Equivalents: PARI/GP `subgrouplist`. *)
  val subgroupList : {bound : IntInf.int option, exactIndex : bool} -> t -> subgroup list

  (* ---- Character group operations ---- *)

  (* `charMul (g, c1, c2)` multiplies characters `c1` and `c2` in the dual group `g^`.

     Equivalents: PARI/GP `charmul`. *)
  val charMul : t * char_elem * char_elem -> char_elem

  (* `charDiv (g, c1, c2)` computes `c1 * c2^-1` in `g^`.

     Equivalents: PARI/GP `chardiv`. *)
  val charDiv : t * char_elem * char_elem -> char_elem

  (* `charConj (g, c)` returns the complex-conjugate (inverse) character `c^-1`.

     Equivalents: PARI/GP `charconj`. *)
  val charConj : t * char_elem -> char_elem

  (* `charPow (g, c, k)` raises character `c` to signed integer power `k`.

     Equivalents: PARI/GP `charpow`. *)
  val charPow : t * char_elem * IntInf.int -> char_elem

  (* `charOrder (g, c)` returns the exact multiplicative order of character `c`.

     Equivalents: PARI/GP `charorder`. *)
  val charOrder : t * char_elem -> IntInf.int

  (* `charKer (g, c)` returns the HNF subgroup `ker(c) <= g`.

     Equivalents: PARI/GP `charker`. *)
  val charKer : t * char_elem -> subgroup

  (* `charEvalRational (g, c, x)` returns `r in Q/Z` such that `c(x) = exp(2*pi*i*r)`.

     Equivalents: PARI/GP `chareval`. *)
  val charEvalRational : t * char_elem * IntInf.int list -> Rational.t

  (* `charGalois (g, c)` returns the Galois-conjugacy orbit of character `c`.

     Equivalents: PARI/GP `chargalois`. *)
  val charGalois : t * char_elem -> char_elem list
end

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
