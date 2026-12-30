(* Typed Magma V2.30 algebraic surface facade (`H126`: `Srfc`), wrapping
   `ALG_SURFACE` desingularization, Kodaira-Enriques, Del Pezzo 1-9, and K3.

   Area: Mathematics

   Equivalents: Magma V2.30 Handbook Chapter H126 (`Srfc`). *)
signature MAGMA_ALG_SRF =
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

  (* Algebraic scheme handle (`SCHEME.scheme`, refined via `where type`). *)
  type 'a sch

  (* Scheme map handle (`SCHEME_MAP.scheme_map`, refined via `where type`). *)
  type 'a map_sch

  (* Linear system handle (`LINEAR_SYSTEM.linear_system`, refined via `where type`). *)
  type 'a lin_sys

  (* Algebraic surface handle (`ALG_SURFACE.surface`, refined via `where type`). *)
  type 'a srf

  (* Formal desingularization handle (`ALG_SURFACE.formal_desing`, refined via `where type`). *)
  type 'a formal_desing

  (* Kodaira-Enriques surface class matching `ALG_SURFACE.kodaira_class`. *)
  datatype kodaira_class =
      Rational                        (* Kodaira dimension `~1`, `p_g = q = 0`. *)
    | Ruled of {baseGenus : int}      (* Kodaira dimension `~1`, `q = baseGenus >= 1`. *)
    | K3                              (* Kodaira dimension `0`, `p_g = 1, q = 0`. *)
    | Enriques                        (* Kodaira dimension `0`, `p_g = 0, q = 0, P_2 = 1`. *)
    | Abelian                         (* Kodaira dimension `0`, `p_g = 1, q = 2`. *)
    | Bielliptic                      (* Kodaira dimension `0`, `p_g = 0, q = 1`. *)
    | ProperlyElliptic                (* Kodaira dimension `1`. *)
    | GeneralType                     (* Kodaira dimension `2`. *)

  (* Surface invariant summary `(p_g, q, chi, K^2, kappa, class)`. *)
  type srf_invariants = {
    geometricGenus : int,
    irregularity : int,
    eulerChar : int,
    canonicalSelfInt : int,
    kodairaDimension : int,
    isMinimal : bool,
    classification : kodaira_class
  }

  (* ---- Construction, formal desingularization, and classification ---- *)

  (* `Surface (bdg, x)` validates 2-dimensional projective scheme `x` as an algebraic surface.

     Equivalents: Magma V2.30 H126 `Surface`. *)
  val Surface : budget * 'a sch -> ('a srf, 'a GroebnerCtx.poly list) MathError.decision

  (* `HypersurfaceP3 (fctx, vars, f)` builds surface `{f = 0}` in `P^3`.

     Equivalents: Magma V2.30 H126 `Surface(P3, f)`. *)
  val HypersurfaceP3 : 'a RingCtx.field_ctx * string vector * 'a MPoly.mpoly -> 'a srf

  (* `ResolveSingFormal (bdg, s)` computes a Beck-Schicho formal desingularization of `s`.

     Equivalents: Magma V2.30 H126 `ResolveSingFormal`. *)
  val ResolveSingFormal :
      budget * 'a srf -> ('a formal_desing, 'a GroebnerCtx.poly list) MathError.decision

  (* `GeometricGenus (bdg, s)` computes `p_g(s)`.

     Equivalents: Magma V2.30 H126 `GeometricGenusOfDesingularization`. *)
  val GeometricGenus : budget * 'a srf -> (int, 'a GroebnerCtx.poly list) MathError.decision

  (* `Irregularity (bdg, s)` computes `q(s)`.

     Equivalents: Magma V2.30 H126 `Irregularity`. *)
  val Irregularity : budget * 'a srf -> (int, 'a GroebnerCtx.poly list) MathError.decision

  (* `CanonicalSelfIntersection (bdg, s)` computes `K_s^2`.

     Equivalents: Magma V2.30 H126 `ChernNumber(S, 1)`. *)
  val CanonicalSelfIntersection : budget * 'a srf -> (int, 'a GroebnerCtx.poly list) MathError.decision

  (* `Plurigenus (bdg, s, m)` computes `P_m(s)`.

     Equivalents: Magma V2.30 H126 `PlurigenusOfDesingularization`. *)
  val Plurigenus : budget * 'a srf * int -> (int, 'a GroebnerCtx.poly list) MathError.decision

  (* `KodairaEnriquesType (bdg, s)` returns the full invariant and Kodaira-Enriques summary of `s`.

     Equivalents: Magma V2.30 H126 `KodairaEnriquesType`. *)
  val KodairaEnriquesType :
      budget * 'a srf -> (srf_invariants, 'a GroebnerCtx.poly list) MathError.decision

  (* `HomAdjoints (bdg, s, m, n)` computes the adjoint linear system `|m * K_s + n * H|`.

     Equivalents: Magma V2.30 H126 `HomAdjoints`. *)
  val HomAdjoints :
      budget * 'a srf * int * int -> ('a lin_sys, 'a GroebnerCtx.poly list) MathError.decision

  (* `CanonicalMap (bdg, s)` computes the canonical rational map of `s`.

     Equivalents: Magma V2.30 H126 `CanonicalMap`. *)
  val CanonicalMap : budget * 'a srf -> ('a map_sch, 'a GroebnerCtx.poly list) MathError.decision

  (* `MinimalModel (bdg, s)` contracts `(-1)`-curves on `s` returning `(minimal, map)`.

     Equivalents: Magma V2.30 H126 `MinimalModelRationalSurface`, `MinimalModelGeneralType`. *)
  val MinimalModel :
      budget * 'a srf -> ('a srf * 'a map_sch, 'a GroebnerCtx.poly list) MathError.decision

  (* ---- Del Pezzo (degrees 1-9), rational parametrization, and K3 models ---- *)

  (* `DelPezzoSurface (bdg, fctx, deg, eqs)` builds a Del Pezzo surface of degree `deg` in `1..9`.

     Equivalents: Magma V2.30 H126 `DelPezzoSurface`. *)
  val DelPezzoSurface :
      budget * 'a RingCtx.field_ctx * int * 'a MPoly.mpoly list
      -> ('a srf, 'a GroebnerCtx.poly list) MathError.decision

  (* `IsDelPezzo (bdg, s)` returns `(flag, degOpt)` classifying whether `s` is Del Pezzo.

     Equivalents: Magma V2.30 H126 `IsDelPezzo`. *)
  val IsDelPezzo :
      budget * 'a srf -> (bool * int option, 'a GroebnerCtx.poly list) MathError.decision

  (* `DelPezzoLines (bdg, ac, s)` computes all geometric `(-1)`-lines on Del Pezzo `s` over `ac`.

     Equivalents: Magma V2.30 H126 `Lines`. *)
  val DelPezzoLines :
      budget * 'a AlgClosure.closure * 'a srf
      -> ('a AlgClosure.closure * 'a AlgClosure.elt MPoly.mpoly list list, 'a GroebnerCtx.poly list) MathError.decision

  (* `ParametrizeDelPezzo (bdg, s)` parametrizes rational Del Pezzo surface `s` from `P^2`.

     Equivalents: Magma V2.30 H126 `ParametrizeDelPezzo`. *)
  val ParametrizeDelPezzo :
      budget * 'a srf -> ('a map_sch option, 'a GroebnerCtx.poly list) MathError.decision

  (* `IsRational (bdg, s)` tests Castelnuovo's rationality criterion on `s`.

     Equivalents: Magma V2.30 H126 `IsRational`. *)
  val IsRational : budget * 'a srf -> (bool, 'a GroebnerCtx.poly list) MathError.decision

  (* `K3Surface (bdg, fctx, eqs)` validates and constructs a K3 surface model.

     Equivalents: Magma V2.30 H126 `K3Surface`. *)
  val K3Surface :
      budget * 'a RingCtx.field_ctx * 'a MPoly.mpoly list
      -> ('a srf, 'a GroebnerCtx.poly list) MathError.decision

  (* `IsK3Surface (bdg, s)` tests whether `s` is a K3 surface. *)
  val IsK3Surface : budget * 'a srf -> (bool, 'a GroebnerCtx.poly list) MathError.decision
end
