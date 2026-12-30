(* Magma V2.30 parity extensions for number fields, quadratic fields, S-unit
   groups, class field theory abelian extensions, and Dirichlet/Hecke character
   groups (`H36`-`H37`, `H39`, `H41`, `H43`).

   Provides first-class `MathMap.hom` field embeddings, subfield/isomorphism
   tests, composita, relative towers, periodic quadratic continued fractions,
   quadratic norm equation solving, `AbelianGroup`-backed S-unit groups,
   `FldAb`-style abelian extensions with Artin reciprocity maps over `Bnr`, and
   unified Dirichlet and finite-order Hecke character wrappers.

   Area: Mathematics

   Equivalents: Magma V2.30 H36 `Compositum`, `Embeddings`, `IsSubfield`,
   `RelativeField`; H37 `ContinuedFraction`, `FundamentalUnit`, `NormEquation`;
   H39 `SUnitGroup`; H41 `AbelianExtension`, `ArtinMap`, `NormGroup`,
   `DefiningEquations`; H43 `DirichletGroup`, `HeckeCharacterGroup`,
   `Conductor`. *)
signature NF_EXT =
sig
  (* ---- Types ---- *)

  (* Irreducible compositum `L = K_1 * K_2` with explicit field embeddings. *)
  type compositum_entry = {
    poly : IntPoly.t,                      (* Monic irreducible defining polynomial of `L`. *)
    field : Nf.t,                          (* Initialized compositum number field `L`. *)
    emb1 : (Nf.elt, Nf.elt) MathMap.hom,   (* Field embedding `K_1 -> L`. *)
    emb2 : (Nf.elt, Nf.elt) MathMap.hom    (* Field embedding `K_2 -> L`. *)
  }

  (* Relative number field tower `L / K` bridging `Nf` and `Rnf`. *)
  type relative_tower = {
    rnf : Rnf.t,                           (* Underlying `Rnf.t` relative extension. *)
    base : Nf.t,                           (* Base field `K`. *)
    absolute : Nf.t,                       (* Absolute field `L / Q`. *)
    relDegree : int,                       (* Relative degree `[L : K]`. *)
    absDegree : int,                       (* Absolute degree `[L : Q]`. *)
    baseEmbed : (Nf.elt, Nf.elt) MathMap.hom, (* Canonical inclusion `K -> L`. *)
    absToRel : Nf.elt -> Rnf.rel_elt,      (* Converts absolute element of `L` to relative form over `K`. *)
    relToAbs : Rnf.rel_elt -> Nf.elt       (* Converts relative element to absolute `L`. *)
  }

  (* Periodic simple continued fraction of quadratic irrational `(b + sqrt(d)) / 2`. *)
  type quad_cf = {
    disc : IntInf.int,                     (* Positive non-square quadratic discriminant `d`. *)
    preperiod : IntInf.int list,           (* Initial non-periodic partial quotients. *)
    period : IntInf.int list,              (* Minimal repeating periodic block. *)
    periodLength : int                     (* Length of `period`. *)
  }

  (* Fundamental unit of a real quadratic field `Q(sqrt(d))` with exact coordinates. *)
  type quad_fund_unit = {
    disc : IntInf.int,                     (* Fundamental positive discriminant `d`. *)
    a : IntInf.int,                        (* Constant coordinate in `a + b * w_d`. *)
    b : IntInf.int,                        (* Generator coordinate in `a + b * w_d`. *)
    norm : int,                            (* Unit norm `N(epsilon) in {~1, 1}`. *)
    nfElt : Nf.elt,                        (* Fundamental unit as an element of `Nf.t`. *)
    quadElt : QuadField.quad_elt           (* Fundamental unit as a `QuadField.quad_elt`. *)
  }

  (* Finitely generated S-unit group `U_{K,S} = mu(K) x Z^(r1 + r2 - 1 + |S|)`. *)
  type sunit_group = {
    bnf : Bnf.t,                                (* Underlying `Bnf.t`. *)
    primes : Nf.prime_ideal list,               (* Finite prime set `S`. *)
    group : AbelianGroup.t,                     (* Abstract finitely generated abelian group `U_{K,S}`. *)
    torsionOrder : int,                         (* Order `w = |mu(K)|`. *)
    torsionGen : Nf.elt,                        (* Generator `zeta_w` of `mu(K)`. *)
    freeGens : Nf.elt list,                     (* Multiplicative free generators `[u_1, ..., u_r, s_1, ..., s_k]`. *)
    toCoords : Nf.elt -> IntInf.int vector option, (* Exact decomposition into `[e_free..., e_tors]` coordinates. *)
    fromCoords : IntInf.int vector -> Nf.elt,   (* Reconstructs S-unit from `[e_free..., e_tors]` coordinates. *)
    hom : (AbelianGroup.elt, Nf.elt) MathMap.hom (* Group homomorphism `U_{K,S} -> K^*`. *)
  }

  (* Class-field-theoretic abelian extension `L / K` defined by a congruence subgroup of `Cl_m(K)`. *)
  type abelian_ext = {
    bnr : Bnr.t,                                (* Ambient ray class group `Cl_m(K)`. *)
    subgroup : AbelianGroup.subgroup,           (* Norm subgroup `H <= Cl_m(K)`. *)
    galoisGroup : AbelianGroup.t,               (* Galois group `Gal(L/K) = Cl_m(K) / H`. *)
    conductor : Ideal.modulus,                  (* Exact Artin conductor modulus of `L / K`. *)
    degree : IntInf.int,                        (* Relative degree `[L : K] = [Cl_m(K) : H]`. *)
    disc : {degree : IntInf.int, r1 : int, absDisc : IntInf.int}, (* Relative discriminant invariants. *)
    artinMap : Ideal.t -> AbelianGroup.elt      (* Artin reciprocity map `I |-> (I, L/K) in Gal(L/K)`. *)
  }

  (* Dirichlet character group modulo `N` over `Q`. *)
  type dirichlet_group = ZnStar.group

  (* Dirichlet character modulo `N`. *)
  type dirichlet_char = ZnStar.dchar

  (* Finite-order Hecke (ray class) character group over number field `K`. *)
  type hecke_group = {
    bnr : Bnr.t,                                (* Underlying ray class group `Cl_m(K)`. *)
    group : AbelianGroup.t                      (* Abstract dual group `Cl_m(K)^`. *)
  }

  (* Finite-order Hecke (ray class) character on `Cl_m(K)`. *)
  type hecke_char = Bnr.ray_char

  (* ---- Field embeddings, subfields, composita, and relative towers (`H36`) ---- *)

  (* `embeddings (k1, k2)` returns all field embeddings `K_1 -> K_2` as first-class `FieldHom` `MathMap.hom` values.

     Equivalents: Magma V2.30 H36 `Embeddings`. *)
  val embeddings : Nf.t * Nf.t -> (Nf.elt, Nf.elt) MathMap.hom list

  (* `automorphisms k` returns all Q-automorphisms of `k` as first-class `MathMap.iso` bijections.

     Equivalents: Magma V2.30 H36 `Automorphisms`. *)
  val automorphisms : Nf.t -> (Nf.elt, Nf.elt) MathMap.iso list

  (* `isSubfield (k1, k2)` returns `SOME emb` if `K_1` embeds into `K_2`, else `NONE`.

     Equivalents: Magma V2.30 H36 `IsSubfield`. *)
  val isSubfield : Nf.t * Nf.t -> (Nf.elt, Nf.elt) MathMap.hom option

  (* `isIsomorphic (k1, k2)` returns `SOME iso` if `K_1` and `K_2` are Q-isomorphic, else `NONE`.

     Equivalents: Magma V2.30 H36 `IsIsomorphic`. *)
  val isIsomorphic : Nf.t * Nf.t -> (Nf.elt, Nf.elt) MathMap.iso option

  (* `compositum (k1, k2, prec)` computes all irreducible composita of `K_1` and `K_2` with verified embeddings.

     Equivalents: Magma V2.30 H36 `Compositum`. *)
  val compositum : Nf.t * Nf.t * int -> compositum_entry list

  (* `relativeTower (base, relPoly)` constructs a relative number field tower `L = base[y]/(relPoly)` with inclusion and conversion maps.

     Equivalents: Magma V2.30 H36 `RelativeField`. *)
  val relativeTower : Nf.t * Nf.elt PolyCtx.poly -> relative_tower

  (* ---- Quadratic continued fractions, fundamental units, and norm equations (`H37`) ---- *)

  (* `quadContinuedFraction d` computes the exact periodic simple continued fraction of `w_d = ((d mod 2) + sqrt(d)) / 2`.

     Raises: `MathError.Error` with `Domain` if `d <= 0`, `d` is square, or `d mod 4` is not `0` or `1`.

     Equivalents: Magma V2.30 H37 `ContinuedFraction`. *)
  val quadContinuedFraction : IntInf.int -> quad_cf

  (* `quadFundamentalUnit (d, prec)` computes the fundamental unit `epsilon > 1` of real quadratic discriminant `d > 0` via continued fractions.

     Raises: `MathError.Error` with `Domain` if `d <= 0`, `d` is square, or `d mod 4` is not `0` or `1`.

     Equivalents: Magma V2.30 H37 `FundamentalUnit`. *)
  val quadFundamentalUnit : IntInf.int * int -> quad_fund_unit

  (* `quadNormEquation (d, m, prec)` finds all integral solutions `alpha in O_K` (up to units) with `N_{K/Q}(alpha) = m` for fundamental discriminant `d`.

     Raises: `MathError.Error` with `Domain` if `d` is not a fundamental quadratic discriminant.

     Equivalents: Magma V2.30 H37 `NormEquation`. *)
  val quadNormEquation : IntInf.int * IntInf.int * int -> {field : Nf.t, solutions : Nf.elt list}

  (* ---- S-unit groups (`H39` ext) ---- *)

  (* `sUnitGroup (bnf, primes)` computes the full S-unit group `U_{K,S}` with abelian group structure and `MathMap.hom`.

     Equivalents: Magma V2.30 H39 `SUnitGroup`. *)
  val sUnitGroup : Bnf.t * Nf.prime_ideal list -> sunit_group

  (* ---- Class field theory abelian extensions (`H41`) ---- *)

  (* `abelianExtension (bnr, subOpt)` constructs the abelian extension `L / K` corresponding to `subOpt` (trivial subgroup when `NONE`).

     Equivalents: Magma V2.30 H41 `AbelianExtension`, `ArtinMap`, `NormGroup`. *)
  val abelianExtension : Bnr.t * AbelianGroup.subgroup option -> abelian_ext

  (* `abelianDefiningPolys ext` computes defining relative polynomials for `ext` via `Bnr.classField`.

     Equivalents: Magma V2.30 H41 `DefiningEquations`. *)
  val abelianDefiningPolys : abelian_ext -> Nf.elt PolyCtx.poly list

  (* ---- Dirichlet and finite-order Hecke characters (`H43`) ---- *)

  (* `dirichletGroup n` initializes the Dirichlet character group modulo `n >= 1`.

     Raises: `MathError.Error` with `Domain` if `n < 1`.

     Equivalents: Magma V2.30 H43 `DirichletGroup`. *)
  val dirichletGroup : IntInf.int -> dirichlet_group

  (* `dirichletFromConrey (g, m)` returns the Conrey Dirichlet character `chi_m` modulo `N`.

     Raises: `MathError.Error` with `Domain` if `gcd (m, N) <> 1`. *)
  val dirichletFromConrey : dirichlet_group * IntInf.int -> dirichlet_char

  (* `dirichletElements g` lists all `phi(N)` Dirichlet characters in `g`. *)
  val dirichletElements : dirichlet_group -> dirichlet_char list

  (* `dirichletConductor (g, chi)` returns the exact conductor `f | N` of `chi`.

     Equivalents: Magma V2.30 H43 `Conductor`. *)
  val dirichletConductor : dirichlet_group * dirichlet_char -> IntInf.int

  (* `dirichletOrder (g, chi)` returns the exact multiplicative order of `chi`. *)
  val dirichletOrder : dirichlet_group * dirichlet_char -> IntInf.int

  (* `dirichletIsPrimitive (g, chi)` returns `true` iff `dirichletConductor (g, chi) = ZnStar.modulus g`. *)
  val dirichletIsPrimitive : dirichlet_group * dirichlet_char -> bool

  (* `dirichletEval prec (g, chi, a)` evaluates `chi(a)` as a certified `ComplexBall.t`. *)
  val dirichletEval : int -> dirichlet_group * dirichlet_char * IntInf.int -> ComplexBall.t

  (* `dirichletEvalRat (g, chi, a)` returns `SOME r` (`chi(a) = exp(2*pi*i*r)`) if `gcd (a, N) = 1`, else `NONE`. *)
  val dirichletEvalRat : dirichlet_group * dirichlet_char * IntInf.int -> Rational.t option

  (* `heckeGroup (bnf, modl)` initializes the finite-order Hecke character group of modulus `modl`.

     Equivalents: Magma V2.30 H43 `HeckeCharacterGroup`. *)
  val heckeGroup : Bnf.t * Ideal.modulus -> hecke_group

  (* `heckeElements hg` returns all finite-order Hecke characters in `hg`. *)
  val heckeElements : hecke_group -> hecke_char list

  (* `heckeConductor (hg, chi)` returns the exact conductor modulus of Hecke character `chi`.

     Equivalents: Magma V2.30 H43 `Conductor`. *)
  val heckeConductor : hecke_group * hecke_char -> Ideal.modulus

  (* `heckeOrder (hg, chi)` returns the exact multiplicative order of `chi`. *)
  val heckeOrder : hecke_group * hecke_char -> IntInf.int

  (* `heckeMul (hg, c1, c2)` multiplies two Hecke characters in `hg`. *)
  val heckeMul : hecke_group * hecke_char * hecke_char -> hecke_char

  (* `heckeConj (hg, c)` returns the complex-conjugate (inverse) Hecke character `c^-1`. *)
  val heckeConj : hecke_group * hecke_char -> hecke_char

  (* `heckeEvalRat (hg, chi, idl)` returns `SOME r` (`chi(idl) = exp(2*pi*i*r)`) when `idl` is coprime to the modulus, else `NONE`. *)
  val heckeEvalRat : hecke_group * hecke_char * Ideal.t -> Rational.t option

  (* `heckeEval prec (hg, chi, idl)` evaluates `chi(idl)` as a certified `ComplexBall.t` (`0` if not coprime to the modulus). *)
  val heckeEval : int -> hecke_group * hecke_char * Ideal.t -> ComplexBall.t

  (* `heckeRootNumber prec (hg, chi)` returns the Artin root number `W(chi)` via `Bnr.rootNumber`. *)
  val heckeRootNumber : int -> hecke_group * hecke_char -> ComplexBall.t
end
