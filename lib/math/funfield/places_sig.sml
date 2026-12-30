(* Finite and infinite places of algebraic function fields `F = K(x)[y]/(f)`,
   ramification and inertia invariants, exact valuations, uniformizers, residue
   class fields `kappa(P)`, evaluation, exact Hensel-lifted local power and
   Puiseux series embeddings `F -> kappa(P)((t))`, zeros, poles, and degree-`d`
   place enumeration over finite fields.

   Area: Mathematics

   Equivalents: Magma V2.30 H46 `Places`, `InfinitePlaces`, `Decomposition`,
   `Degree`, `RamificationIndex`, `InertiaDegree`, `IsInfinite`, `Valuation`,
   `UniformizingElement`, `ResidueClassField`, `Evaluate`, `Expand`, `Zeros`,
   `Poles`. *)
signature PLACES =
sig
  (* ---- Types ---- *)

  (* Finite or infinite place `P` of an algebraic function field `F`. *)
  type 'a place

  (* Element of the residue class field `kappa(P) = O_P / m_P`. *)
  type 'a res_elt

  (* ---- Place construction, decomposition, and enumeration ---- *)

  (* `infinitePlaces f` returns all infinite places of `f` lying above `1/x = 0`.

     Equivalents: Magma V2.30 H46 `InfinitePlaces`. *)
  val infinitePlaces : 'a AlgFunField.field -> 'a place list

  (* `placesAbove (f, p)` returns all finite places of `f` lying above monic irreducible `p(x) in K[x]`.

     Raises: `MathError.Error` with `Domain` or `NotIrreducible` if `p` is constant or reducible.

     Equivalents: Magma V2.30 H46 `Decomposition`. *)
  val placesAbove : 'a AlgFunField.field * 'a PolyCtx.poly -> 'a place list

  (* `placesAboveLinear (f, c)` returns all finite places of `f` lying above `x - c`. *)
  val placesAboveLinear : 'a AlgFunField.field * 'a -> 'a place list

  (* `decomposition (f, polyOpt)` decomposes the base place (`NONE` for infinity, `SOME p` for finite `p(x)`) into `[(P, e_P)]`.

     Equivalents: Magma V2.30 H46 `Decomposition`. *)
  val decomposition : 'a AlgFunField.field * 'a PolyCtx.poly option -> ('a place * int) list

  (* `placesOfDegree (f, d)` returns all places of degree `d >= 1` over the exact constant field of global function field `f / F_q`.

     Raises: `MathError.Error` with `Domain`, `Unsupported`, or `Budget` on non-positive `d`, non-global `f`, or budget overflow.

     Equivalents: Magma V2.30 H46 `Places(F, d)`. *)
  val placesOfDegree : 'a AlgFunField.field * int -> 'a place list

  (* `rationalPlaces f` returns all places of degree `1` over the exact constant field of global function field `f / F_q`. *)
  val rationalPlaces : 'a AlgFunField.field -> 'a place list

  (* `zeros (f, a)` returns all places `P` with `v_P(a) > 0` paired with `v_P(a)` for nonzero `a in F`.

     Raises: `MathError.Error` with `DivByZero` if `a = 0`.

     Equivalents: Magma V2.30 H46 `Zeros`. *)
  val zeros : 'a AlgFunField.field * 'a AlgFunField.elt -> ('a place * int) list

  (* `poles (f, a)` returns all places `P` with `v_P(a) < 0` paired with `-v_P(a)` for nonzero `a in F`.

     Raises: `MathError.Error` with `DivByZero` if `a = 0`.

     Equivalents: Magma V2.30 H46 `Poles`. *)
  val poles : 'a AlgFunField.field * 'a AlgFunField.elt -> ('a place * int) list

  (* `supportOfElement (f, a)` returns all places `P` with `v_P(a) <> 0` paired with `v_P(a)` for nonzero `a in F`.

     Raises: `MathError.Error` with `DivByZero` if `a = 0`. *)
  val supportOfElement : 'a AlgFunField.field * 'a AlgFunField.elt -> ('a place * int) list

  (* ---- Place invariants and ordering ---- *)

  (* `field p` returns the parent algebraic function field of `p`. *)
  val field : 'a place -> 'a AlgFunField.field

  (* `order p` returns the finite or infinite maximal order containing `primeIdeal p`. *)
  val order : 'a place -> 'a FunOrder.order

  (* `primeIdeal p` returns the prime ideal of `order p` corresponding to `p`. *)
  val primeIdeal : 'a place -> 'a FunOrder.ideal

  (* `isInfinite p` returns `true` iff `p` lies over `x = oo`.

     Equivalents: Magma V2.30 H46 `IsInfinite`. *)
  val isInfinite : 'a place -> bool

  (* `isFinite p` returns `true` iff `p` lies over a finite irreducible `p(x) in K[x]`.

     Equivalents: Magma V2.30 H46 `IsFinite`. *)
  val isFinite : 'a place -> bool

  (* `basePoly p` returns the monic irreducible `p(x) in K[x]` below `p` (or `u` when infinite). *)
  val basePoly : 'a place -> 'a PolyCtx.poly

  (* `degree p` returns the place degree `[kappa(P) : K_tilde]` over the exact constant field.

     Equivalents: Magma V2.30 H46 `Degree`. *)
  val degree : 'a place -> int

  (* `degreeOverBase p` returns the residue degree `[kappa(P) : K]` over the defining base field `K`. *)
  val degreeOverBase : 'a place -> int

  (* `ramificationIndex p` returns `e(P | p_base)`.

     Equivalents: Magma V2.30 H46 `RamificationIndex`. *)
  val ramificationIndex : 'a place -> int

  (* `inertiaDegree p` returns `f(P | p_base)`.

     Equivalents: Magma V2.30 H46 `InertiaDegree`. *)
  val inertiaDegree : 'a place -> int

  (* `uniformizer p` returns a local uniformizing element `pi in F` with `v_P(pi) = 1`.

     Equivalents: Magma V2.30 H46 `UniformizingElement`. *)
  val uniformizer : 'a place -> 'a AlgFunField.elt

  (* `equal (p1, p2)` tests exact equality of places `p1` and `p2`. *)
  val equal : 'a place * 'a place -> bool

  (* `compare (p1, p2)` returns a canonical total ordering on places of the same field. *)
  val compare : 'a place * 'a place -> order

  (* `toString p` formats `p` in concise ASCII notation. *)
  val toString : 'a place -> string

  (* ---- Valuations, residue class fields, evaluation, and local series ---- *)

  (* `valuation (p, a)` returns the exact discrete valuation `v_P(a)` for nonzero `a in F`.

     Raises: `MathError.Error` with `DivByZero` if `a = 0`.

     Equivalents: Magma V2.30 H46 `Valuation`. *)
  val valuation : 'a place * 'a AlgFunField.elt -> int

  (* `valuationOpt (p, a)` returns `SOME (v_P(a))` for nonzero `a` and `NONE` for `a = 0`. *)
  val valuationOpt : 'a place * 'a AlgFunField.elt -> int option

  (* `residueFieldCtx p` exposes the residue class field `kappa(P)` as a first-class `RingCtx.field_ctx`.

     Equivalents: Magma V2.30 H46 `ResidueClassField`. *)
  val residueFieldCtx : 'a place -> 'a res_elt RingCtx.field_ctx

  (* `residueDegree p` returns `[kappa(P) : K]`. *)
  val residueDegree : 'a place -> int

  (* `residueFromBase (p, c)` embeds base field scalar `c in K` into `kappa(P)`. *)
  val residueFromBase : 'a place * 'a -> 'a res_elt

  (* `residueToBaseOpt (p, r)` returns `SOME c` if `r` lies in the image of `K` inside `kappa(P)`, else `NONE`. *)
  val residueToBaseOpt : 'a place * 'a res_elt -> 'a option

  (* `residueToCoords (p, r)` returns the canonical `K`-basis coordinate vector of `r` in `kappa(P)`. *)
  val residueToCoords : 'a place * 'a res_elt -> 'a vector

  (* `residueFromCoords (p, cs)` builds a residue element from `K`-basis coordinates `cs`.

     Raises: `MathError.Error` with `DimensionMismatch` if length of `cs` differs from `residueDegree p`. *)
  val residueFromCoords : 'a place * 'a vector -> 'a res_elt

  (* `residueTrace (p, r)` computes the exact residue trace `Tr_{kappa(P)/K}(r)` in `K`. *)
  val residueTrace : 'a place * 'a res_elt -> 'a

  (* `residueNorm (p, r)` computes the exact residue norm `N_{kappa(P)/K}(r)` in `K`. *)
  val residueNorm : 'a place * 'a res_elt -> 'a

  (* `residueLift (p, r)` lifts `r in kappa(P)` to a representative element in `order p`. *)
  val residueLift : 'a place * 'a res_elt -> 'a AlgFunField.elt

  (* `residueMinPoly (p, r)` computes the monic minimal polynomial of `r` over `K`. *)
  val residueMinPoly : 'a place * 'a res_elt -> 'a PolyCtx.poly

  (* `evaluateOpt (p, a)` reduces `a` modulo `p`, returning `NONE` if `v_P(a) < 0`. *)
  val evaluateOpt : 'a place * 'a AlgFunField.elt -> 'a res_elt option

  (* `evaluate (p, a)` computes `a mod P` in `kappa(P)`.

     Raises: `MathError.Error` with `DivByZero` if `v_P(a) < 0`.

     Equivalents: Magma V2.30 H46 `Evaluate`. *)
  val evaluate : 'a place * 'a AlgFunField.elt -> 'a res_elt

  (* `expandAtPlace (p, a, prec)` computes the exact local Laurent series embedding `a in kappa(P)((t))` with respect to `uniformizer p` to relative precision `prec`.

     Uses Hensel lifting of the coefficient field embedding `kappa(P) -> F_P` so the map is an exact field homomorphism for places of arbitrary degree.

     Raises: `MathError.Error` with `Domain` or `Budget` if `prec < 0` or exceeds budget.

     Equivalents: Magma V2.30 H46 `Expand`. *)
  val expandAtPlace : 'a place * 'a AlgFunField.elt * int -> 'a res_elt PowerSeries.ser

  (* `expandAtPlacePuiseux (p, a, prec)` embeds `a` at `p` as a `PuiseuxSeries.pser` in `kappa(P){{t_base}}` with exponent denominator `ramificationIndex p`.

     Raises: `MathError.Error` with `Domain` or `Budget` if `prec < 0` or exceeds budget. *)
  val expandAtPlacePuiseux : 'a place * 'a AlgFunField.elt * int -> 'a res_elt PuiseuxSeries.pser
end
