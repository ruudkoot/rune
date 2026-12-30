(* Congruence and finite-index subgroups of `PSL_2(Z)` via Kulkarni Farey
   symbols: `Gamma_0(N)`, `Gamma_1(N)`, `Gamma(N)`, cusps, widths, elliptic
   points, genus, independent generators, fundamental domains, and word
   decomposition.

   Area: Mathematics

   Equivalents: Magma V2.30 H142 `PSL2`, `CongruenceSubgroup`, `Gamma0`,
   `Gamma1`, `Gamma`, `Index`, `Level`, `Genus`, `Cusps`, `CuspWidth`,
   `EllipticPoints`, `FareySymbol`, `Generators`, `FundamentalDomain`,
   `FindWord`; PARI/GP `msfarey`, `mspolygon`, `mspathlog`. *)
signature CONG_SUBGRP =
sig
  (* ---- Types ---- *)

  (* Finite-index subgroup of `PSL_2(Z)` represented by its Kulkarni Farey symbol and coset automaton. *)
  type t

  (* Unimodular `2`-by-`2` integer matrix in `SL_2(Z)` representing an element of `PSL_2(Z)`. *)
  type mat = Qfb.sl2

  (* Side-pairing label on a Farey interval in a Kulkarni Farey symbol. *)
  datatype edge_label =
      Even         (* Self-paired order-2 elliptic interval (`g^2 = -I`). *)
    | Odd          (* Self-paired order-3 elliptic interval (`g^3 = +/- I`). *)
    | Free of int  (* Freely paired interval sharing positive label `k` with its partner. *)

  (* Generalized Kulkarni Farey symbol: cusps `[-oo, x_0, ..., x_m, +oo]`, side labels, and edge matrices. *)
  type farey_symbol = {
    cusps : Rational.t option vector,  (* Boundary cusps `[-oo, x_0, ..., x_m, +oo]` (`NONE` denotes `oo`). *)
    labels : edge_label vector,        (* Pairing label for each Farey interval `(cusps[i], cusps[i+1])`. *)
    generators : mat vector            (* Side-pairing matrix attached to each Farey interval. *)
  }

  (* Exact algebraic vertex of a hyperbolic fundamental domain in `H union P^1(Q)`. *)
  datatype domain_vertex =
      VertexCusp of Rational.t option  (* Ideal cusp vertex in `P^1(Q)` (`NONE` = `oo`). *)
    | VertexElliptic of {
        re : Rational.t,               (* Real part of the elliptic fixed point. *)
        imFactor : Rational.t,         (* Positive rational factor multiplying `sqrt(rad)` in the imaginary part. *)
        rad : int                      (* Squarefree radicand (`1` for order-2 points, `3` for order-3 points). *)
      }

  (* Inequivalent cusp representative paired with its exact cusp width. *)
  type cusp_info = {
    cusp : Rational.t option,          (* Cusp representative in `P^1(Q)` (`NONE` = `oo`). *)
    width : int                        (* Exact cusp width `w >= 1` in `PSL_2(Z)`. *)
  }

  (* Compressed word `[(genIdx, exp), ...]` in the independent Farey generators (`0 <= genIdx`, `exp <> 0`). *)
  type word = (int * int) list

  (* ---- Subgroup constructors ---- *)

  (* `psl2z ()` constructs the full modular group `PSL_2(Z) = Gamma(1)`.

     Equivalents: Magma V2.30 H142 `PSL2(Integers())`. *)
  val psl2z : unit -> t

  (* `gamma0 level` constructs the congruence subgroup `Gamma_0(level)` in `PSL_2(Z)`.

     Raises: `MathError.Error` with `Domain` if `level < 1` or `Budget` if index exceeds limit.

     Equivalents: Magma V2.30 H142 `Gamma0`. *)
  val gamma0 : int -> t

  (* `gamma1 level` constructs the image of `Gamma_1(level)` in `PSL_2(Z)`.

     Raises: `MathError.Error` with `Domain` if `level < 1` or `Budget` if index exceeds limit.

     Equivalents: Magma V2.30 H142 `Gamma1`. *)
  val gamma1 : int -> t

  (* `gamma level` constructs the image of the principal congruence subgroup `Gamma(level)` in `PSL_2(Z)`.

     Raises: `MathError.Error` with `Domain` if `level < 1` or `Budget` if index exceeds limit.

     Equivalents: Magma V2.30 H142 `Gamma`. *)
  val gamma : int -> t

  (* `fromPredicate {name, level, member}` builds a finite-index subgroup of `PSL_2(Z)` via Kulkarni's algorithm.

     The predicate `member` must define a finite-index subgroup invariant under negation `m |-> -m`.

     Raises: `MathError.Error` with `Domain` if `level < 1` or `member I` is false, or `Budget` if index exceeds limit.

     Equivalents: Magma V2.30 H142 `CongruenceSubgroup`. *)
  val fromPredicate : {name : string, level : int, member : mat -> bool} -> t

  (* `fromFareySymbol {cusps, labels}` reconstructs the unique finite-index subgroup defined by a valid Farey symbol.

     Raises: `MathError.Error` with `Domain` if the sequence or pairing labels are invalid.

     Equivalents: Magma V2.30 H142 `FareySymbol`. *)
  val fromFareySymbol : {cusps : Rational.t option vector, labels : edge_label vector} -> t

  (* `intersect (g1, g2)` computes the intersection `g1 cap g2` as a finite-index subgroup of `PSL_2(Z)`.

     Raises: `MathError.Error` with `Budget` if the intersection index exceeds limit.

     Equivalents: Magma V2.30 H142 `meet`. *)
  val intersect : t * t -> t

  (* ---- Invariants, cusps, elliptic points, and geometry ---- *)

  (* `name g` returns the descriptive name of subgroup `g`. *)
  val name : t -> string

  (* `level g` returns the exact Wohlfahrt level (LCM of all cusp widths) of `g`.

     Equivalents: Magma V2.30 H142 `Level`. *)
  val level : t -> int

  (* `index g` returns the exact index `[PSL_2(Z) : g]`.

     Equivalents: Magma V2.30 H142 `Index`. *)
  val index : t -> int

  (* `cusps g` returns all inequivalent cusps of `g` together with their exact cusp widths.

     Equivalents: Magma V2.30 H142 `Cusps`. *)
  val cusps : t -> cusp_info list

  (* `numCusps g` returns the exact number of inequivalent cusps of `g`.

     Equivalents: Magma V2.30 H142 `Cusps`. *)
  val numCusps : t -> int

  (* `cuspWidth (g, c)` returns the exact width of cusp `c` for subgroup `g`.

     Equivalents: Magma V2.30 H142 `CuspWidth`. *)
  val cuspWidth : t * Rational.t option -> int

  (* `cuspEquivalent (g, c1, c2)` returns `SOME m` with `m in g` mapping `c1 |-> c2`, or `NONE` if inequivalent.

     Equivalents: Magma V2.30 H142 `EquivalentCusps`. *)
  val cuspEquivalent : t * Rational.t option * Rational.t option -> mat option

  (* `ellipticPoints g` returns the counts `{nu2, nu3}` of inequivalent elliptic points of orders `2` and `3`.

     Equivalents: Magma V2.30 H142 `EllipticPoints`. *)
  val ellipticPoints : t -> {nu2 : int, nu3 : int}

  (* `ellipticReps g` returns exact algebraic representatives of order-2 and order-3 elliptic points in `H`.

     Equivalents: Magma V2.30 H142 `EllipticPoints`. *)
  val ellipticReps : t -> {order2 : domain_vertex list, order3 : domain_vertex list}

  (* `genus g` returns the exact genus of the compactified modular curve `X(g)`.

     Equivalents: Magma V2.30 H142 `Genus`. *)
  val genus : t -> int

  (* `fareySymbol g` returns the generalized Kulkarni Farey symbol of `g`.

     Equivalents: Magma V2.30 H142 `FareySymbol`; PARI/GP `msfarey`. *)
  val fareySymbol : t -> farey_symbol

  (* `generators g` returns independent side-pairing generators of `g` in `SL_2(Z)`.

     Equivalents: Magma V2.30 H142 `Generators`. *)
  val generators : t -> mat list

  (* `fundamentalDomain g` returns certified boundary vertices of the Farey fundamental domain in `H union P^1(Q)`.

     Equivalents: Magma V2.30 H142 `FundamentalDomain`; PARI/GP `mspolygon`. *)
  val fundamentalDomain : t -> domain_vertex list

  (* `cosetReps g` returns a complete set of right coset representatives of `g` in `PSL_2(Z)`.

     Equivalents: Magma V2.30 H142 `CosetRepresentatives`. *)
  val cosetReps : t -> mat vector

  (* ---- Membership, word problem, and subgroup relations ---- *)

  (* `member (g, m)` returns `true` iff `det(m) = 1` and `m` belongs to `g` modulo `+/- I`.

     Equivalents: Magma V2.30 H142 `in`. *)
  val member : t * mat -> bool

  (* `wordDecomposition (g, m)` expresses `m in g` as a compressed word in `generators g` modulo `+/- I`.

     Raises: `MathError.Error` with `Domain` if `m` is not in `g`.

     Equivalents: Magma V2.30 H142 `FindWord`; PARI/GP `mspathlog`. *)
  val wordDecomposition : t * mat -> word

  (* `evalWord (g, w)` evaluates compressed word `w` in `generators g` to a matrix in `SL_2(Z)`.

     Raises: `MathError.Error` with `Domain` if any generator index is out of range. *)
  val evalWord : t * word -> mat

  (* `isSubgroup (g1, g2)` returns `true` iff `g1` is contained in `g2` in `PSL_2(Z)`.

     Equivalents: Magma V2.30 H142 `subset`. *)
  val isSubgroup : t * t -> bool

  (* `equal (g1, g2)` returns `true` iff `g1` and `g2` define the same subgroup of `PSL_2(Z)`. *)
  val equal : t * t -> bool
end
