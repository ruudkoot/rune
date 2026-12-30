(* General finite extensions `L / Q_p` defined by arbitrary irreducible
   polynomials, decomposed into maximal unramified plus totally ramified
   Eisenstein towers via Round-2 `p`-maximal orders and Hensel lifting, with
   ramification filtrations (lower/upper numbering, Herbrand `phi`/`psi`),
   automorphism groups, subfields, Krasner isomorphism testing, and number
   field completions.

   Area: Mathematics

   Equivalents: Magma V2.30 H50 `LocalField`, `RamificationDegree`,
   `InertiaDegree`, `Discriminant`, `Different`, `UniformizingElement`,
   `ResidueClassField`, `IntegralBasis`, `AutomorphismGroup`,
   `RamificationFiltration`, `InertiaGroup`, `Subfields`, `IsIsomorphic`,
   `Completion`. *)
signature LOCAL_FIELD =
sig
  (* ---- Types ---- *)

  (* Handle for a general finite extension `L = Q_p[x]/(f(x))` with canonical two-step tower `Q_p <= K_ur <= L`. *)
  type field

  (* Element of `L`, represented directly in its canonical `PadicExt` tower. *)
  type elt = PadicExt.elt

  (* A `Q_p`-automorphism `sigma in Aut(L / Q_p)`. *)
  type auto

  (* Full automorphism group `Aut(L / Q_p)` with composition table and right-action `Perm.t` representation. *)
  type auto_group = {
    order : int,                      (* Group order `|Aut(L / Q_p)|`. *)
    isGalois : bool,                  (* `true` iff `|Aut(L / Q_p)| = [L : Q_p]`. *)
    elements : auto vector,           (* All automorphisms `[sigma_0, ..., sigma_{m-1}]` with `sigma_0 = id`. *)
    mulTable : int vector vector,     (* Right-action composition table `mulTable[i][j] = index(sigma_j o sigma_i)`. *)
    permGens : Perm.t list,           (* Right-action permutation generators of `Aut(L / Q_p)` on `{1, ..., m}`. *)
    permElements : Perm.t vector      (* Regular right-action permutation for each automorphism in `elements`. *)
  }

  (* One step of the lower and upper ramification filtration of `Aut(L / Q_p)`. *)
  type ram_step = {
    lowerIndex : int,                 (* Lower numbering index `i >= ~1`. *)
    upperIndex : Rational.t,          (* Corresponding Herbrand upper index `v = phi(i)`. *)
    subgroupIndices : int list,       (* Sorted 0-based indices into `#elements (automorphismGroup L)` forming `G_i`. *)
    order : int                       (* Subgroup order `|G_i|`. *)
  }

  (* Complete lower and upper ramification filtration of `Aut(L / Q_p)`. *)
  type ram_filtration = {
    isGalois : bool,                  (* `true` iff `L / Q_p` is Galois. *)
    ramIndex : int,                   (* Ramification index `e`. *)
    inertiaDeg : int,                 (* Inertia degree `f`. *)
    inertiaIndices : int list,        (* 0-based indices of inertia subgroup `G_0`. *)
    wildInertiaIndices : int list,    (* 0-based indices of wild inertia subgroup `G_1`. *)
    lowerJumps : int list,            (* Strictly ascending lower ramification jumps `i >= 0` where `G_i > G_{i+1}`. *)
    upperJumps : Rational.t list,     (* Corresponding Herbrand upper ramification jumps `phi(i)`. *)
    steps : ram_step list,            (* Filtration steps from `i = ~1` through the first trivial step. *)
    conductorExpOpt : int option      (* `SOME c` for abelian extensions (`p^c` is the conductor), else `NONE`. *)
  }

  (* Descriptor for an intermediate subfield `Q_p <= M <= L`. *)
  type subfield_info = {
    subfield : field,                 (* Local field handle for intermediate subfield `M`. *)
    degree : int,                     (* Absolute degree `[M : Q_p]`. *)
    definingPoly : RatPoly.t,         (* Monic defining polynomial of `M` over `Q_p`. *)
    primitiveElt : elt,               (* Image in `L` of the canonical generator of `M`. *)
    embedding : (elt, elt) MathMap.hom (* Field embedding `M -> L`. *)
  }

  (* Descriptor for one local completion `K_P` of a number field `Q[x]/(F(x))` at prime `p`. *)
  type completion_info = {
    localField : field,               (* Local completion `K_P` as a `LocalField.field`. *)
    factor : Padic.t PolyCtx.poly,    (* Corresponding monic irreducible factor of `F` over `Q_p[x]`. *)
    ramIndex : int,                   (* Local ramification index `e_P`. *)
    inertiaDeg : int,                 (* Local inertia degree `f_P`. *)
    embed : RatPoly.t -> elt          (* Embedding sending `g(theta) in Q[x]/(F)` into `K_P`. *)
  }

  (* ---- Construction and inspection ---- *)

  (* `fromIntPoly (p, poly, mode)` constructs `L = Q_p[x]/(poly)` from an integer polynomial irreducible over `Q_p`.

     Raises: `MathError.Error` with `NotPrime`, `NotIrreducible`, `Domain`, or `Precision`.

     Equivalents: Magma V2.30 H50 `LocalField`. *)
  val fromIntPoly : IntInf.int * IntPoly.t * PadicExt.prec_mode -> field

  (* `fromRatPoly (p, poly, mode)` constructs `L = Q_p[x]/(poly)` from a rational polynomial irreducible over `Q_p`.

     Raises: `MathError.Error` with `NotPrime`, `NotIrreducible`, `Domain`, or `Precision`.

     Equivalents: Magma V2.30 H50 `LocalField`. *)
  val fromRatPoly : IntInf.int * RatPoly.t * PadicExt.prec_mode -> field

  (* `fromPadicPoly (qp, poly, mode)` constructs `L = Q_p[x]/(poly)` from a `Q_p`-polynomial irreducible over `Q_p`.

     Raises: `MathError.Error` with `NotIrreducible`, `Domain`, or `Precision`.

     Equivalents: Magma V2.30 H50 `LocalField`. *)
  val fromPadicPoly : Padic.field * Padic.t PolyCtx.poly * PadicExt.prec_mode -> field

  (* `fromTower ext` wraps an existing two-step `PadicExt.ext` tower as a `LocalField.field`. *)
  val fromTower : PadicExt.ext -> field

  (* `prime k` returns the prime `p` of `k`. *)
  val prime : field -> IntInf.int

  (* `degree k` returns the absolute degree `[k : Q_p] = e * f`. *)
  val degree : field -> int

  (* `ramIndex k` returns the ramification index `e = [k : K_ur]`.

     Equivalents: Magma V2.30 H50 `RamificationDegree`. *)
  val ramIndex : field -> int

  (* `inertiaDeg k` returns the inertia degree `f = [K_ur : Q_p]`.

     Equivalents: Magma V2.30 H50 `InertiaDegree`. *)
  val inertiaDeg : field -> int

  (* `discVal k` returns the exact `p`-adic valuation `v_p(Disc(k / Q_p))` of the field discriminant.

     Equivalents: Magma V2.30 H50 `Discriminant`. *)
  val discVal : field -> int

  (* `differentVal k` returns the exact uniformizer valuation `v_k(D_{k / Q_p})` of the different ideal.

     Equivalents: Magma V2.30 H50 `Different`. *)
  val differentVal : field -> int

  (* `definingPoly k` returns the monic rational defining polynomial of `k` over `Q_p`. *)
  val definingPoly : field -> RatPoly.t

  (* `tower k` returns the canonical two-step `PadicExt.ext` decomposition `Q_p <= K_ur <= k`. *)
  val tower : field -> PadicExt.ext

  (* `residueField k` returns the residue finite field `F_{p^f}` of `k`.

     Equivalents: Magma V2.30 H50 `ResidueClassField`. *)
  val residueField : field -> FiniteField.field

  (* `uniformizer k` returns the canonical uniformizer `pi` of `k`.

     Equivalents: Magma V2.30 H50 `UniformizingElement`. *)
  val uniformizer : field -> elt

  (* `gen k` returns the image in `k` of the root `alpha` of `definingPoly k`. *)
  val gen : field -> elt

  (* `integralBasis k` returns a `Z_p`-basis of `O_k` expressed as polynomials in `gen k` over `Q`.

     Equivalents: Magma V2.30 H50 `IntegralBasis`. *)
  val integralBasis : field -> RatPoly.t vector

  (* `integralBasisElts k` returns the `Z_p`-basis of `O_k` as elements of `k`. *)
  val integralBasisElts : field -> elt vector

  (* ---- Element conversions and arithmetic ---- *)

  (* `fromRatPolyElt (k, poly)` evaluates `poly(gen k)` in `k`. *)
  val fromRatPolyElt : field * RatPoly.t -> elt

  (* `fromPadic (k, x)` embeds `x in Q_p` into `k`. *)
  val fromPadic : field * Padic.t -> elt

  (* `valuation x` returns the uniformizer valuation `v_k(x)`. *)
  val valuation : elt -> int

  (* `add (k, a, b)` computes `a + b` in `k`. *)
  val add : field * elt * elt -> elt

  (* `sub (k, a, b)` computes `a - b` in `k`. *)
  val sub : field * elt * elt -> elt

  (* `mul (k, a, b)` computes `a * b` in `k`. *)
  val mul : field * elt * elt -> elt

  (* `inv (k, a)` computes `a^-1` in `k`.

     Raises: `MathError.Error` with `DivByZero` if `PadicExt.isZero a`. *)
  val inv : field * elt -> elt

  (* `norm (k, x)` returns `N_{k / Q_p}(x)` in `Q_p`. *)
  val norm : field * elt -> Padic.t

  (* `trace (k, x)` returns `Tr_{k / Q_p}(x)` in `Q_p`. *)
  val trace : field * elt -> Padic.t

  (* `minPoly (k, x)` returns the monic minimal polynomial of `x` over `Q_p`. *)
  val minPoly : field * elt -> Padic.t PolyCtx.poly

  (* `fieldCtx k` exposes `k` as a first-class `RingCtx.field_ctx`. *)
  val fieldCtx : field -> elt RingCtx.field_ctx

  (* `valuedFieldCtx k` exposes `k` as a first-class `RingCtx.valued_field_ctx`. *)
  val valuedFieldCtx : field -> elt RingCtx.valued_field_ctx

  (* ---- Automorphisms, ramification filtration, subfields, isomorphism, and completions ---- *)

  (* `autoApply (sigma, x)` evaluates `Q_p`-automorphism `sigma` at `x`. *)
  val autoApply : auto * elt -> elt

  (* `autoGenImage sigma` returns `sigma(gen k)`. *)
  val autoGenImage : auto -> elt

  (* `autoToHom (k, sigma)` exposes `sigma` as a first-class `MathMap.hom`. *)
  val autoToHom : field * auto -> (elt, elt) MathMap.hom

  (* `automorphismGroup k` computes all `Q_p`-automorphisms of `k` via Hensel root finding with composition table and `Perm.t` generators.

     Equivalents: Magma V2.30 H50 `AutomorphismGroup`. *)
  val automorphismGroup : field -> auto_group

  (* `ramificationIndexOf (k, sigma)` returns `SOME (i_G(sigma))` for non-identity `sigma`, or `NONE` for identity (`+oo`). *)
  val ramificationIndexOf : field * auto -> int option

  (* `ramificationFiltration k` computes the lower and upper ramification filtrations, inertia/wild inertia subgroups, jumps, and abelian conductor.

     Equivalents: Magma V2.30 H50 `RamificationFiltration`, `InertiaGroup`. *)
  val ramificationFiltration : field -> ram_filtration

  (* `herbrandPhi (k, u)` evaluates the Herbrand function `phi_{k/Q_p}(u)` at rational `u >= ~1`.

     Raises: `MathError.Error` with `Domain` if `u < ~1`. *)
  val herbrandPhi : field * Rational.t -> Rational.t

  (* `herbrandPsi (k, v)` evaluates the inverse Herbrand function `psi_{k/Q_p}(v)` at rational `v >= ~1`.

     Raises: `MathError.Error` with `Domain` if `v < ~1`. *)
  val herbrandPsi : field * Rational.t -> Rational.t

  (* `upperSubgroup (k, v)` returns the sorted 0-based indices of the upper ramification subgroup `G^v = G_{psi(v)}`.

     Raises: `MathError.Error` with `Domain` if `v < ~1`. *)
  val upperSubgroup : field * Rational.t -> int list

  (* `subfields k` computes all intermediate subfields `Q_p <= M <= k` with defining polynomials and embeddings.

     Equivalents: Magma V2.30 H50 `Subfields`. *)
  val subfields : field -> subfield_info list

  (* `isIsomorphic (k1, k2)` tests whether `k1` and `k2` are `Q_p`-isomorphic using Krasner's lemma and Panayi root finding.

     Equivalents: Magma V2.30 H50 `IsIsomorphic`. *)
  val isIsomorphic : field * field -> bool

  (* `isomorphismOpt (k1, k2)` returns `SOME iso` if `k1` and `k2` are `Q_p`-isomorphic, or `NONE`.

     Equivalents: Magma V2.30 H50 `IsIsomorphic`. *)
  val isomorphismOpt : field * field -> (elt, elt) MathMap.iso option

  (* `completionsAtPrime (poly, p, mode)` computes all local completions `K_P` of number field `Q[x]/(poly)` at prime `p`.

     Raises: `MathError.Error` with `NotPrime`, `Domain`, or `Precision`.

     Equivalents: Magma V2.30 H50 `Completion`. *)
  val completionsAtPrime : IntPoly.t * IntInf.int * PadicExt.prec_mode -> completion_info list
end
