(* Finite abelian groups (elementary divisors, subgroup lattice enumeration,
   and character duality).

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `subgrouplist`, `charconj`, `chardiv`, `chareval`,
   `chargalois`, `charker`, `charmul`, `charorder`, `charpow`; SageMath
   `AdditiveAbelianGroup`. *)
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
