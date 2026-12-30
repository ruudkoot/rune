(* Algebraic curves bridging `SCHEME` and `AlgFunField`: genera, singularities,
   places, divisors, Riemann-Roch spaces, canonical maps, and parametrization.

   Supports geometric and arithmetic genus, singular point analysis, curve
   places and divisors, Hess Riemann-Roch spaces, canonical embeddings,
   hyperelliptic detection, Weierstrass points, automorphisms, isomorphism
   testing, and rational parametrization.

   Area: Mathematics

   Equivalents: Magma V2.30 H124 `Curve`, `FunctionField`, `Genus`,
   `ArithmeticGenus`, `SingularPoints`, `Places`, `DivisorGroup`,
   `RiemannRochSpace`, `CanonicalMap`, `CanonicalImage`, `IsHyperelliptic`,
   `WeierstrassPoints`, `AutomorphismGroup`, `IsIsomorphic`,
   `Parametrization`. *)
signature ALG_CURVE =
sig
  (* ---- Types ---- *)

  (* Algebraic geometry resource budget matching `SCHEME_BUDGET.t`. *)
  type budget = {
    math : MathBudget.t,
    maxAmbientDim : int,
    maxDegree : int,
    maxBasisSize : int,
    maxBlowupSteps : int,
    maxTwistRange : int,
    maxPoints : int,
    maxPrecisionBits : int,
    maxQuadratureNodes : int,
    maxFanCones : int
  }

  (* Ambient space handle matching `SCHEME.ambient` (refined via `where type`). *)
  type 'a ambient

  (* Algebraic scheme handle matching `SCHEME.scheme` (refined via `where type`). *)
  type 'a scheme

  (* Scheme map handle matching `SCHEME_MAP.scheme_map` (refined via `where type`). *)
  type 'a scheme_map

  (* Linear system handle matching `LINEAR_SYSTEM.linear_system` (refined via `where type`). *)
  type 'a linear_system

  (* Immutable algebraic curve handle bridging 1-dimensional `scheme` and `AlgFunField.field`. *)
  type 'a curve

  (* Coordinate vector representing a `K`-rational point on a curve. *)
  type 'a point = 'a vector

  (* Local singularity classification of a curve at a rational point. *)
  type 'a singular_point = {
    point : 'a point,       (* Coordinates of the singular point. *)
    multiplicity : int,     (* Point multiplicity `m_P(C) >= 2`. *)
    isNode : bool,          (* `true` iff ordinary double point with distinct tangents. *)
    isCusp : bool,          (* `true` iff unibranch multiplicity-2 ordinary cusp. *)
    deltaInvariant : int    (* Local delta-invariant contribution to `p_a - g`. *)
  }

  (* Divisor group handle attaching a curve to its function field and canonical divisor. *)
  type 'a divisor_group = {
    curve : 'a curve,                         (* Underlying algebraic curve. *)
    funField : 'a AlgFunField.field,          (* Function field `K(C)` of `curve`. *)
    canonicalDivisor : 'a Divisor.divisor     (* Canonical divisor `K_C` of degree `2*g - 2`. *)
  }

  (* Computed Riemann-Roch space `L(D)` matching `RIEMANN_ROCH.rr_space`. *)
  type 'a rr_space = {
    divisor : 'a Divisor.divisor,                       (* Input divisor `D`. *)
    dim : int,                                          (* Exact dimension `l(D) = dim_K L(D)`. *)
    basis : 'a AlgFunField.elt vector,                  (* `K`-basis of `L(D)` inside `K(C)`. *)
    map : ('a vector, 'a AlgFunField.elt) MathMap.hom   (* Linear isomorphism `K^l(D) -> L(D)`. *)
  }

  (* Weierstrass place of a curve of genus `>= 2` with weight and gap sequence. *)
  type 'a weierstrass_point = {
    place : 'a Places.place,  (* Curve place supporting the Weierstrass point. *)
    weight : int,             (* Positive Weierstrass weight `sum (n_i - i)`. *)
    gaps : int list           (* Weierstrass gap sequence `1 <= n_1 < ... < n_g <= 2*g - 1`. *)
  }

  (* Automorphism of an algebraic curve paired with its optional finite order. *)
  type 'a curve_aut = {
    schemeMap : 'a scheme_map,  (* Birational / regular self-map of the curve. *)
    orderOpt : int option       (* Exact multiplicative order if finite and known. *)
  }

  (* Finite curve automorphism group summary with permutation representation on places. *)
  type 'a aut_group_info = {
    generators : 'a curve_aut list,  (* Generating curve automorphisms. *)
    order : IntInf.int,              (* Exact group order `|Aut_K(C)|`. *)
    permAction : Perm.t list         (* Faithful right-action `Perm.t` generators on distinguished places. *)
  }

  (* Hyperelliptic classification witness for a curve of genus `>= 2`. *)
  type 'a hyperelliptic_info = {
    isHyperelliptic : bool,            (* `true` iff the canonical map is 2-to-1 onto a rational normal curve. *)
    weierstrassModel : 'a curve option, (* Hyperelliptic Weierstrass model `y^2 + h(x)*y = f(x)` when hyperelliptic. *)
    isomorphism : 'a scheme_map option (* Birational map to `weierstrassModel` when hyperelliptic. *)
  }

  (* ---- Construction and `AlgFunField` bridge ---- *)

  (* `fromScheme bdg x` validates that `x` is a 1-dimensional scheme and wraps it as an algebraic curve.

     Raises: `MathError.Error` with `Domain` if `x` does not have pure dimension 1.

     Equivalents: Magma V2.30 H124 `Curve`. *)
  val fromScheme : budget -> 'a scheme -> ('a curve, 'a GroebnerCtx.poly list) MathError.decision

  (* `planeCurve (amb, f)` builds the plane curve `{f = 0}` inside 2-dimensional ambient `amb`.

     Raises: `MathError.Error` with `Domain` or `RingMismatch` if `amb` is not 2-dimensional or `f` is invalid.

     Equivalents: Magma V2.30 H124 `Curve(A, f)`. *)
  val planeCurve : 'a ambient * 'a MPoly.mpoly -> 'a curve

  (* `projectivePlaneCurve (fctx, vars, f)` builds a projective plane curve `{f = 0}` in `P^2` over `fctx`.

     Raises: `MathError.Error` with `Domain` or `DimensionMismatch` if `Vector.length vars <> 3` or `f` is non-homogeneous.

     Equivalents: Magma V2.30 H124 `Curve(P2, f)`. *)
  val projectivePlaneCurve : 'a RingCtx.field_ctx * string vector * 'a MPoly.mpoly -> 'a curve

  (* `affinePlaneCurve (fctx, vars, f)` builds an affine plane curve `{f = 0}` in `A^2` over `fctx`.

     Raises: `MathError.Error` with `Domain` or `DimensionMismatch` if `Vector.length vars <> 2`.

     Equivalents: Magma V2.30 H124 `Curve(A2, f)`. *)
  val affinePlaneCurve : 'a RingCtx.field_ctx * string vector * 'a MPoly.mpoly -> 'a curve

  (* `toScheme c` returns the underlying `SCHEME.scheme` handle of curve `c`. *)
  val toScheme : 'a curve -> 'a scheme

  (* `ambientOf c` returns the ambient space containing curve `c`. *)
  val ambientOf : 'a curve -> 'a ambient

  (* `definingPolyOpt c` returns `SOME f` when `c` is a plane curve `{f = 0}`, else `NONE`.

     Equivalents: Magma V2.30 H124 `DefiningPolynomial`. *)
  val definingPolyOpt : 'a curve -> 'a MPoly.mpoly option

  (* `functionField bdg c` constructs the algebraic function field `K(c)` of irreducible curve `c`.

     Raises: `MathError.Error` with `Domain` if `c` is reducible or inseparable over its projection variable.

     Equivalents: Magma V2.30 H124 `FunctionField`. *)
  val functionField : budget -> 'a curve -> ('a AlgFunField.field, 'a GroebnerCtx.poly list) MathError.decision

  (* `fromFunctionField bdg f` builds a plane projective curve model whose function field is `f`.

     Equivalents: Magma V2.30 H124 `Curve(F)`. *)
  val fromFunctionField :
      budget -> 'a AlgFunField.field -> ('a curve, 'a GroebnerCtx.poly list) MathError.decision

  (* ---- Genera, singularities, places, divisors, and Riemann-Roch ---- *)

  (* `degree bdg c` computes the projective degree of curve `c`.

     Equivalents: Magma V2.30 H124 `Degree`. *)
  val degree : budget -> 'a curve -> (IntInf.int, 'a GroebnerCtx.poly list) MathError.decision

  (* `arithmeticGenus bdg c` computes the arithmetic genus `p_a(c)` from the Hilbert polynomial.

     Equivalents: Magma V2.30 H124 `ArithmeticGenus`. *)
  val arithmeticGenus : budget -> 'a curve -> (int, 'a GroebnerCtx.poly list) MathError.decision

  (* `geometricGenus bdg c` computes the exact geometric genus `g(c) = AlgFunField.genus K(c)`.

     Equivalents: Magma V2.30 H124 `Genus`, `GeometricGenus`. *)
  val geometricGenus : budget -> 'a curve -> (int, 'a GroebnerCtx.poly list) MathError.decision

  (* `isPlaneCurve c` returns `true` iff `c` is embedded in a 2-dimensional ambient space.

     Equivalents: Magma V2.30 H124 `IsPlaneCurve`. *)
  val isPlaneCurve : 'a curve -> bool

  (* `isNonsingular bdg c` tests whether curve `c` has no singular points over the algebraic closure.

     Equivalents: Magma V2.30 H124 `IsNonsingular`. *)
  val isNonsingular : budget -> 'a curve -> bool

  (* `isGeometricallyIrreducible bdg factorUni c` tests absolute irreducibility of `c`.

     Equivalents: Magma V2.30 H124 `IsGeometricallyIrreducible`. *)
  val isGeometricallyIrreducible :
      budget -> ('a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list) -> 'a curve -> bool

  (* `singularPoints bdg factorUni c` computes all `K`-rational singular points of `c` with local invariants.

     Equivalents: Magma V2.30 H124 `SingularPoints`. *)
  val singularPoints :
      budget -> ('a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list) -> 'a curve
      -> ('a singular_point list, 'a GroebnerCtx.poly list) MathError.decision

  (* `multiplicityAt (c, pt)` returns the multiplicity `m_pt(c)` of plane curve `c` at `pt` (`0` if `pt` not on `c`).

     Raises: `MathError.Error` with `Domain` if `c` is not a plane curve or `pt` has wrong length.

     Equivalents: Magma V2.30 H124 `Multiplicity`. *)
  val multiplicityAt : 'a curve * 'a point -> int

  (* `tangentCone (c, pt)` returns the leading homogeneous tangent-cone polynomial of plane curve `c` at `pt`.

     Raises: `MathError.Error` with `Domain` if `c` is not a plane curve or `pt` does not lie on `c`.

     Equivalents: Magma V2.30 H124 `TangentCone`. *)
  val tangentCone : 'a curve * 'a point -> 'a MPoly.mpoly

  (* `intersectionNumber bdg (c1, c2, pt)` computes the local intersection multiplicity `I(pt; c1 cap c2)`.

     Raises: `MathError.Error` with `Domain` if `c1` and `c2` share a component through `pt`.

     Equivalents: Magma V2.30 H124 `IntersectionNumber`. *)
  val intersectionNumber :
      budget -> 'a curve * 'a curve * 'a point -> (int, 'a GroebnerCtx.poly list) MathError.decision

  (* `places bdg (c, deg)` enumerates all curve places of degree `deg >= 1` on curve `c` over a finite field.

     Raises: `MathError.Error` with `Domain` if `deg < 1` or `Unsupported` if base field is infinite.

     Equivalents: Magma V2.30 H124 `Places(C, d)`. *)
  val places :
      budget -> 'a curve * int -> ('a Places.place list, 'a GroebnerCtx.poly list) MathError.decision

  (* `placesAtPoint bdg (c, pt)` returns all places of `K(c)` centered at rational point `pt` of `c`.

     Equivalents: Magma V2.30 H124 `Places(P)`. *)
  val placesAtPoint :
      budget -> 'a curve * 'a point -> ('a Places.place list, 'a GroebnerCtx.poly list) MathError.decision

  (* `divisorGroup bdg c` constructs the curve divisor group context bridging `c` and `Divisor`.

     Equivalents: Magma V2.30 H124 `DivisorGroup`. *)
  val divisorGroup :
      budget -> 'a curve -> ('a divisor_group, 'a GroebnerCtx.poly list) MathError.decision

  (* `divisorFromPlaces (dg, terms)` builds a curve divisor `sum n_P * P` inside `dg`.

     Equivalents: Magma V2.30 H124 `Divisor`. *)
  val divisorFromPlaces : 'a divisor_group * ('a Places.place * int) list -> 'a Divisor.divisor

  (* `principalDivisor (dg, f)` computes `div(f)` for nonzero `f` in `#funField dg`.

     Raises: `MathError.Error` with `DivByZero` if `f = 0`. *)
  val principalDivisor : 'a divisor_group * 'a AlgFunField.elt -> 'a Divisor.divisor

  (* `riemannRochSpace bdg (c, d)` computes `L(d)` on curve `c` via Hess's Riemann-Roch algorithm.

     Equivalents: Magma V2.30 H124 `RiemannRochSpace`. *)
  val riemannRochSpace :
      budget -> 'a curve * 'a Divisor.divisor -> ('a rr_space, 'a GroebnerCtx.poly list) MathError.decision

  (* `adjointLinearSystem bdg (c, deg)` computes the linear system of degree-`deg` adjoint curves to plane curve `c`.

     Equivalents: Magma V2.30 H124 `AdjointLinearSystem`. *)
  val adjointLinearSystem :
      budget -> 'a curve * int -> ('a linear_system, 'a GroebnerCtx.poly list) MathError.decision

  (* ---- Canonical maps, hyperelliptic, Weierstrass, automorphisms, and parametrization ---- *)

  (* `canonicalMap bdg c` constructs the canonical map `c -> P^{g-1}` given by a basis of holomorphic differentials.

     Raises: `MathError.Error` with `Domain` if `geometricGenus bdg c < 1`.

     Equivalents: Magma V2.30 H124 `CanonicalMap`. *)
  val canonicalMap : budget -> 'a curve -> ('a scheme_map, 'a GroebnerCtx.poly list) MathError.decision

  (* `canonicalImage bdg c` computes the canonical image curve and map of `c` in `P^{g-1}`.

     Raises: `MathError.Error` with `Domain` if `geometricGenus bdg c < 2`.

     Equivalents: Magma V2.30 H124 `CanonicalImage`. *)
  val canonicalImage :
      budget -> 'a curve -> ('a curve * 'a scheme_map, 'a GroebnerCtx.poly list) MathError.decision

  (* `isHyperelliptic bdg c` tests whether curve `c` of genus `>= 2` is hyperelliptic and builds a Weierstrass model if so.

     Equivalents: Magma V2.30 H124 `IsHyperelliptic`. *)
  val isHyperelliptic :
      budget -> 'a curve -> ('a hyperelliptic_info, 'a GroebnerCtx.poly list) MathError.decision

  (* `weierstrassPoints bdg c` computes all Weierstrass places of curve `c` (`g >= 2`) with weights and gap sequences.

     Equivalents: Magma V2.30 H124 `WeierstrassPoints`, `WeierstrassPlaces`. *)
  val weierstrassPoints :
      budget -> 'a curve -> ('a weierstrass_point list, 'a GroebnerCtx.poly list) MathError.decision

  (* `automorphismGroup bdg c` computes the finite `K`-automorphism group of curve `c` (`g >= 2`).

     Raises: `MathError.Error` with `Domain` if `g < 2` (infinite automorphism group).

     Equivalents: Magma V2.30 H124 `AutomorphismGroup`. *)
  val automorphismGroup :
      budget -> 'a curve -> ('a aut_group_info, 'a GroebnerCtx.poly list) MathError.decision

  (* `isIsomorphic bdg (c1, c2)` tests whether curves `c1` and `c2` are `K`-isomorphic, returning an explicit isomorphism if so.

     Equivalents: Magma V2.30 H124 `IsIsomorphic`. *)
  val isIsomorphic :
      budget -> 'a curve * 'a curve
      -> (bool * 'a scheme_map option, 'a GroebnerCtx.poly list) MathError.decision

  (* `parametrizeRational bdg (c, basePtOpt)` parametrizes genus-0 curve `c` by `P^1` using adjoint systems and conic solving.

     Returns `NONE` if `c` has genus `> 0` or has no `K`-rational point.

     Equivalents: Magma V2.30 H124 `Parametrization`. *)
  val parametrizeRational :
      budget -> 'a curve * 'a point option
      -> ('a scheme_map option, 'a GroebnerCtx.poly list) MathError.decision

  (* `rationalPoints bdg ffCtx c` enumerates `F_q`-rational points of curve `c`.

     Equivalents: Magma V2.30 H124 `RationalPoints`. *)
  val rationalPoints :
      budget -> 'a RingCtx.finite_field_ctx -> 'a curve -> ('a point list, 'a point list) MathError.decision

  (* `zetaNumerator bdg ffCtx c` computes the exact L-polynomial `L_c(T) = Z_c(T) * (1 - T) * (1 - q*T)` of `c / F_q`.

     Equivalents: Magma V2.30 H124 `LPolynomial`, `ZetaFunction`. *)
  val zetaNumerator :
      budget -> 'a RingCtx.finite_field_ctx -> 'a curve -> (IntPoly.t, 'a point list) MathError.decision
end
