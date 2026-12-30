(* Algebraic surfaces: invariants `(p_g, q, K^2, chi)`, Beck-Schicho formal
   desingularization, Kodaira-Enriques classification, Del Pezzo 1-9, and K3.

   Provides formal desingularization of singular surfaces, adjoint linear
   systems, canonical and pluricanonical maps, contraction of `(-1)`-curves to
   minimal models, Del Pezzo anticanonical analysis/lines/parametrization,
   rational surface parametrization, and K3 surface recognition.

   Area: Mathematics

   Equivalents: Magma V2.30 H126 `Surface`, `ResolveSingFormal`,
   `GeometricGenusOfDesingularization`, `Irregularity`, `ArithmeticGenus`,
   `ChernNumber`, `KodairaEnriquesType`, `MinimalModelRationalSurface`,
   `DelPezzoSurface`, `ParametrizeDelPezzo`, `ParametrizeProjectiveHypersurface`,
   `IsRational`, `K3Surface`. *)
signature ALG_SURFACE =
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

  (* Immutable algebraic surface handle wrapping a 2-dimensional projective scheme. *)
  type 'a surface

  (* Kodaira-Enriques birational classification of an algebraic surface. *)
  datatype kodaira_class =
      Rational                        (* Kodaira dimension `~1`, `p_g = q = 0`. *)
    | Ruled of {baseGenus : int}      (* Kodaira dimension `~1`, `q = baseGenus >= 1`. *)
    | K3                              (* Kodaira dimension `0`, `p_g = 1, q = 0`. *)
    | Enriques                        (* Kodaira dimension `0`, `p_g = 0, q = 0, P_2 = 1`. *)
    | Abelian                         (* Kodaira dimension `0`, `p_g = 1, q = 2`. *)
    | Bielliptic                      (* Kodaira dimension `0`, `p_g = 0, q = 1`. *)
    | ProperlyElliptic                (* Kodaira dimension `1`. *)
    | GeneralType                     (* Kodaira dimension `2`. *)

  (* Birational and numerical invariants `(p_g, q, chi, K^2, kappa)` of a surface. *)
  type surface_invariants = {
    geometricGenus : int,          (* Geometric genus `p_g = h^0(S, K_S)`. *)
    irregularity : int,            (* Irregularity `q = h^1(S, O_S)`. *)
    eulerChar : int,               (* Holomorphic Euler characteristic `chi(O_S) = 1 - q + p_g`. *)
    canonicalSelfInt : int,        (* Canonical self-intersection `K_S^2` (on minimal model). *)
    kodairaDimension : int,        (* Kodaira dimension `kappa in {~1, 0, 1, 2}`. *)
    isMinimal : bool,              (* `true` iff no `(-1)`-curves remain to contract. *)
    classification : kodaira_class (* Kodaira-Enriques class of the surface. *)
  }

  (* Single prime-divisor component of a Beck-Schicho formal desingularization. *)
  type 'a formal_component = {
    centerIdeal : 'a MPoly.mpoly list,        (* Ideal of the center on the surface. *)
    paramSeries : 'a PowerSeries.ser vector,  (* Formal parametrization series along the prime divisor. *)
    canonicalOrder : int                      (* Order of vanishing of the pullback of a canonical form. *)
  }

  (* Output of Beck-Schicho formal desingularization (`ResolveSingFormal`). *)
  type 'a formal_desing = {
    surface : 'a surface,                    (* Input algebraic surface. *)
    components : 'a formal_component list,   (* Formal prime divisors resolving the singular locus. *)
    isOnlySimpleSing : bool                  (* `true` iff all singularities are rational double points (ADE). *)
  }

  (* Anticanonical model and exceptional lines of a Del Pezzo surface of degree `1..9`. *)
  type 'a del_pezzo_info = {
    degree : int,                   (* Del Pezzo degree `d = K_S^2` in `1..9`. *)
    anticanonicalModel : 'a surface, (* Anticanonical model in `P^d` (`d >= 3`) or weighted projective space. *)
    anticanonicalMap : 'a scheme_map, (* Anticanonical morphism `S -> anticanonicalModel`. *)
    lines : 'a scheme list,         (* `K`-rational `(-1)`-lines found on `anticanonicalModel`. *)
    isSmooth : bool                 (* `true` iff `S` is nonsingular (not weak Del Pezzo). *)
  }

  (* Result of contracting `(-1)`-curves toward a minimal model. *)
  type 'a minimal_model_result = {
    minimalSurface : 'a surface,     (* Contracted surface model. *)
    contractionMap : 'a scheme_map,  (* Birational contraction morphism `S -> minimalSurface`. *)
    contractedCurves : 'a scheme list (* Exceptional `(-1)`-curves contracted. *)
  }

  (* Rational surface parametrization witness: `P^2` map, conic bundle, or Del Pezzo reduction. *)
  datatype 'a rational_param =
      P2Param of 'a scheme_map                                          (* Birational map `P^2 -> S`. *)
    | ConicBundle of {baseMap : 'a scheme_map, fiberConic : 'a MPoly.mpoly} (* Conic bundle `S -> P^1`. *)
    | DelPezzoReduction of {degree : int, map : 'a scheme_map}          (* Reduction to Del Pezzo of degree `degree`. *)

  (* ---- Construction and basic inspection ---- *)

  (* `fromScheme bdg x` validates that `x` is a 2-dimensional projective scheme and wraps it as a surface.

     Raises: `MathError.Error` with `Domain` if `x` is not a 2-dimensional projective scheme.

     Equivalents: Magma V2.30 H126 `Surface`. *)
  val fromScheme : budget -> 'a scheme -> ('a surface, 'a GroebnerCtx.poly list) MathError.decision

  (* `hypersurfaceP3 (fctx, vars, f)` constructs a projective surface `{f = 0}` in `P^3` over `fctx`.

     Raises: `MathError.Error` with `Domain` or `DimensionMismatch` if `Vector.length vars <> 4` or `f` is non-homogeneous.

     Equivalents: Magma V2.30 H126 `Surface(P3, f)`. *)
  val hypersurfaceP3 : 'a RingCtx.field_ctx * string vector * 'a MPoly.mpoly -> 'a surface

  (* `toScheme s` returns the underlying `SCHEME.scheme` handle of surface `s`. *)
  val toScheme : 'a surface -> 'a scheme

  (* `ambientOf s` returns the ambient projective space of surface `s`. *)
  val ambientOf : 'a surface -> 'a ambient

  (* `degree bdg s` computes the projective degree of surface `s`.

     Equivalents: Magma V2.30 H126 `Degree`. *)
  val degree : budget -> 'a surface -> (IntInf.int, 'a GroebnerCtx.poly list) MathError.decision

  (* `isNonsingular bdg s` tests whether surface `s` is smooth everywhere.

     Equivalents: Magma V2.30 H126 `IsNonsingular`. *)
  val isNonsingular : budget -> 'a surface -> bool

  (* `isOnlySimpleSingularities bdg s` tests whether `s` has only ADE Du Val singularities, returning their types.

     Equivalents: Magma V2.30 H126 `HasOnlySimpleSingularities`. *)
  val isOnlySimpleSingularities :
      budget -> 'a surface -> (bool * string list, 'a GroebnerCtx.poly list) MathError.decision

  (* ---- Formal desingularization, invariants, adjoint systems, and Kodaira-Enriques ---- *)

  (* `resolveSing bdg s` computes a Beck-Schicho formal desingularization of projective surface `s`.

     Equivalents: Magma V2.30 H126 `ResolveSingFormal`. *)
  val resolveSing : budget -> 'a surface -> ('a formal_desing, 'a GroebnerCtx.poly list) MathError.decision

  (* `geometricGenus bdg s` computes the geometric genus `p_g(S)` of a desingularization of `s`.

     Equivalents: Magma V2.30 H126 `GeometricGenusOfDesingularization`. *)
  val geometricGenus : budget -> 'a surface -> (int, 'a GroebnerCtx.poly list) MathError.decision

  (* `irregularity bdg s` computes the irregularity `q(S) = h^1(S, O_S)` of a desingularization of `s`.

     Equivalents: Magma V2.30 H126 `Irregularity`. *)
  val irregularity : budget -> 'a surface -> (int, 'a GroebnerCtx.poly list) MathError.decision

  (* `holomorphicEulerChar bdg s` computes `chi(O_S) = 1 - q(S) + p_g(S)`.

     Equivalents: Magma V2.30 H126 `ArithmeticGenus` (plus 1). *)
  val holomorphicEulerChar : budget -> 'a surface -> (int, 'a GroebnerCtx.poly list) MathError.decision

  (* `canonicalSelfIntersection bdg s` computes `K_S^2` on a smooth model of `s`.

     Equivalents: Magma V2.30 H126 `ChernNumber(S, 1)`. *)
  val canonicalSelfIntersection : budget -> 'a surface -> (int, 'a GroebnerCtx.poly list) MathError.decision

  (* `plurigenus bdg (s, m)` computes the `m`-th plurigenus `P_m(S) = h^0(S, m * K_S)` for `m >= 1`.

     Raises: `MathError.Error` with `Domain` if `m < 1`.

     Equivalents: Magma V2.30 H126 `PlurigenusOfDesingularization`. *)
  val plurigenus : budget -> 'a surface * int -> (int, 'a GroebnerCtx.poly list) MathError.decision

  (* `invariants bdg s` computes the full invariant summary `(p_g, q, chi, K^2, kappa, class)` of `s`.

     Equivalents: Magma V2.30 H126 `KodairaEnriquesType`. *)
  val invariants : budget -> 'a surface -> (surface_invariants, 'a GroebnerCtx.poly list) MathError.decision

  (* `kodairaEnriquesType bdg s` determines the Kodaira-Enriques class and Kodaira dimension of `s`.

     Equivalents: Magma V2.30 H126 `KodairaEnriquesType`. *)
  val kodairaEnriquesType :
      budget -> 'a surface -> (kodaira_class * int, 'a GroebnerCtx.poly list) MathError.decision

  (* `adjointLinearSystem bdg (s, m, n)` computes the adjoint linear system `|m * K_S + n * H|` on `s`.

     Equivalents: Magma V2.30 H126 `HomAdjoints`. *)
  val adjointLinearSystem :
      budget -> 'a surface * int * int -> ('a linear_system, 'a GroebnerCtx.poly list) MathError.decision

  (* `canonicalMap bdg s` computes the canonical rational map `S -> P^{p_g - 1}` of `s`.

     Raises: `MathError.Error` with `Domain` if `p_g(S) = 0`.

     Equivalents: Magma V2.30 H126 `CanonicalMap`. *)
  val canonicalMap : budget -> 'a surface -> ('a scheme_map, 'a GroebnerCtx.poly list) MathError.decision

  (* `pluricanonicalMap bdg (s, m)` computes the `m`-canonical rational map `|m * K_S|` for `m >= 1`.

     Raises: `MathError.Error` with `Domain` if `m < 1` or `P_m(S) = 0`.

     Equivalents: Magma V2.30 H126 `PluricanonicalMap`. *)
  val pluricanonicalMap :
      budget -> 'a surface * int -> ('a scheme_map, 'a GroebnerCtx.poly list) MathError.decision

  (* `contractMinusOneCurves bdg s` iteratively contracts `(-1)`-curves on `s` toward a minimal model.

     Equivalents: Magma V2.30 H126 `MinimalModelRationalSurface`, `MinimalModelGeneralType`. *)
  val contractMinusOneCurves :
      budget -> 'a surface -> ('a minimal_model_result, 'a GroebnerCtx.poly list) MathError.decision

  (* ---- Del Pezzo surfaces (degrees 1-9), rational parametrization, and K3 models ---- *)

  (* `delPezzo bdg (fctx, deg, eqs)` validates and constructs a Del Pezzo surface of degree `deg` in `1..9`.

     Raises: `MathError.Error` with `Domain` if `deg < 1` or `deg > 9` or `eqs` do not define a Del Pezzo model.

     Equivalents: Magma V2.30 H126 `DelPezzoSurface`. *)
  val delPezzo :
      budget -> 'a RingCtx.field_ctx * int * 'a MPoly.mpoly list
      -> ('a surface, 'a GroebnerCtx.poly list) MathError.decision

  (* `isDelPezzo bdg s` tests whether `s` is a Del Pezzo surface, returning `SOME d` (`1 <= d <= 9`) if so.

     Equivalents: Magma V2.30 H126 `IsDelPezzo`. *)
  val isDelPezzo :
      budget -> 'a surface -> (bool * int option, 'a GroebnerCtx.poly list) MathError.decision

  (* `delPezzoAnalysis bdg s` computes the degree, anticanonical model, map, and rational `(-1)`-lines of Del Pezzo `s`.

     Raises: `MathError.Error` with `Domain` if `s` is not a Del Pezzo surface. *)
  val delPezzoAnalysis :
      budget -> 'a surface -> ('a del_pezzo_info, 'a GroebnerCtx.poly list) MathError.decision

  (* `delPezzoLines bdg (ac, s)` finds all geometric `(-1)`-lines on Del Pezzo surface `s` over `AlgClosure`.

     Equivalents: Magma V2.30 H126 `Lines` on Del Pezzo surfaces. *)
  val delPezzoLines :
      budget -> 'a AlgClosure.closure * 'a surface
      -> ('a AlgClosure.closure * 'a AlgClosure.elt MPoly.mpoly list list, 'a GroebnerCtx.poly list) MathError.decision

  (* `parametrizeDelPezzo bdg s` computes a birational parametrization `P^2 -> s` for Del Pezzo surface `s` if rational.

     Equivalents: Magma V2.30 H126 `ParametrizeDelPezzo`, `ParametrizeDegree3DelPezzo`, `ParametrizeDegree4DelPezzo`. *)
  val parametrizeDelPezzo :
      budget -> 'a surface -> ('a scheme_map option, 'a GroebnerCtx.poly list) MathError.decision

  (* `parametrizeRational bdg s` attempts full rational parametrization of surface `s` via adjoint reduction and Del Pezzo/conic models.

     Equivalents: Magma V2.30 H126 `ParametrizeProjectiveHypersurface`, `ParametrizePencil`. *)
  val parametrizeRational :
      budget -> 'a surface -> ('a rational_param option, 'a GroebnerCtx.poly list) MathError.decision

  (* `isRational bdg s` tests Castelnuovo's rationality criterion (`q = P_2 = 0`) for surface `s`.

     Equivalents: Magma V2.30 H126 `IsRational`. *)
  val isRational : budget -> 'a surface -> (bool, 'a GroebnerCtx.poly list) MathError.decision

  (* `k3Surface bdg (fctx, eqs)` validates and constructs a K3 surface model (quartic in `P^3`, complete intersection, etc.).

     Raises: `MathError.Error` with `Domain` if `eqs` do not define a K3 surface.

     Equivalents: Magma V2.30 H126 `K3Surface`. *)
  val k3Surface :
      budget -> 'a RingCtx.field_ctx * 'a MPoly.mpoly list
      -> ('a surface, 'a GroebnerCtx.poly list) MathError.decision

  (* `isK3Surface bdg s` tests whether smooth/ADE surface `s` is a K3 surface (`kappa = 0, p_g = 1, q = 0`). *)
  val isK3Surface : budget -> 'a surface -> (bool, 'a GroebnerCtx.poly list) MathError.decision
end
