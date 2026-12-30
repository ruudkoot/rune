(* Typed Magma V2.30 algebraic curve facade (`H124`: `Crv`), wrapping
   `ALG_CURVE` genera, places, divisors, Riemann-Roch, canonical maps, and more.

   Area: Mathematics

   Equivalents: Magma V2.30 Handbook Chapter H124 (`Crv`). *)
signature MAGMA_CRV =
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

  (* Ambient space handle (`SCHEME.ambient`, refined via `where type`). *)
  type 'a amb

  (* Algebraic curve handle (`ALG_CURVE.curve`, refined via `where type`). *)
  type 'a crv

  (* Scheme map handle (`SCHEME_MAP.scheme_map`, refined via `where type`). *)
  type 'a map_sch

  (* Singular point summary matching `ALG_CURVE.singular_point`. *)
  type 'a sing_pt = {
    point : 'a vector,
    multiplicity : int,
    isNode : bool,
    isCusp : bool,
    deltaInvariant : int
  }

  (* Weierstrass place summary matching `ALG_CURVE.weierstrass_point`. *)
  type 'a weierstrass_pt = {
    place : 'a Places.place,
    weight : int,
    gaps : int list
  }

  (* ---- Construction and invariants ---- *)

  (* `Curve (amb, f)` builds the plane algebraic curve `{f = 0}` in 2-dimensional ambient `amb`.

     Equivalents: Magma V2.30 H124 `Curve`. *)
  val Curve : 'a amb * 'a MPoly.mpoly -> 'a crv

  (* `FunctionField (bdg, c)` returns the algebraic function field `K(c)` of curve `c`.

     Equivalents: Magma V2.30 H124 `FunctionField`. *)
  val FunctionField :
      budget * 'a crv -> ('a AlgFunField.field, 'a GroebnerCtx.poly list) MathError.decision

  (* `Degree (bdg, c)` returns the projective degree of curve `c`.

     Equivalents: Magma V2.30 H124 `Degree`. *)
  val Degree : budget * 'a crv -> (IntInf.int, 'a GroebnerCtx.poly list) MathError.decision

  (* `Genus (bdg, c)` returns the exact geometric genus `g(c)`.

     Equivalents: Magma V2.30 H124 `Genus`. *)
  val Genus : budget * 'a crv -> (int, 'a GroebnerCtx.poly list) MathError.decision

  (* `ArithmeticGenus (bdg, c)` returns the arithmetic genus `p_a(c)`.

     Equivalents: Magma V2.30 H124 `ArithmeticGenus`. *)
  val ArithmeticGenus : budget * 'a crv -> (int, 'a GroebnerCtx.poly list) MathError.decision

  (* `SingularPoints (bdg, factorUni, c)` returns all `K`-rational singular points of `c`.

     Equivalents: Magma V2.30 H124 `SingularPoints`. *)
  val SingularPoints :
      budget * ('a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list) * 'a crv
      -> ('a sing_pt list, 'a GroebnerCtx.poly list) MathError.decision

  (* `Places (bdg, c, d)` returns all places of degree `d` on `c` over a finite field.

     Equivalents: Magma V2.30 H124 `Places`. *)
  val Places :
      budget * 'a crv * int -> ('a Places.place list, 'a GroebnerCtx.poly list) MathError.decision

  (* `RiemannRochSpace (bdg, c, d)` returns `(dim, basis, map)` for `L(d)` on curve `c`.

     Equivalents: Magma V2.30 H124 `RiemannRochSpace`. *)
  val RiemannRochSpace :
      budget * 'a crv * 'a Divisor.divisor
      -> (int * 'a AlgFunField.elt vector * ('a vector, 'a AlgFunField.elt) MathMap.hom,
          'a GroebnerCtx.poly list) MathError.decision

  (* `CanonicalMap (bdg, c)` computes the canonical map `c -> P^{g-1}`.

     Equivalents: Magma V2.30 H124 `CanonicalMap`. *)
  val CanonicalMap : budget * 'a crv -> ('a map_sch, 'a GroebnerCtx.poly list) MathError.decision

  (* `CanonicalImage (bdg, c)` computes the canonical image curve and map of `c`.

     Equivalents: Magma V2.30 H124 `CanonicalImage`. *)
  val CanonicalImage :
      budget * 'a crv -> ('a crv * 'a map_sch, 'a GroebnerCtx.poly list) MathError.decision

  (* `IsHyperelliptic (bdg, c)` tests whether `c` is hyperelliptic and returns an optional Weierstrass model and map.

     Equivalents: Magma V2.30 H124 `IsHyperelliptic`. *)
  val IsHyperelliptic :
      budget * 'a crv -> (bool * ('a crv * 'a map_sch) option, 'a GroebnerCtx.poly list) MathError.decision

  (* `WeierstrassPoints (bdg, c)` computes all Weierstrass places of curve `c` (`g >= 2`).

     Equivalents: Magma V2.30 H124 `WeierstrassPoints`. *)
  val WeierstrassPoints :
      budget * 'a crv -> ('a weierstrass_pt list, 'a GroebnerCtx.poly list) MathError.decision

  (* `AutomorphismGroup (bdg, c)` returns `(order, permGens, mapGens)` for `Aut_K(c)`.

     Equivalents: Magma V2.30 H124 `AutomorphismGroup`. *)
  val AutomorphismGroup :
      budget * 'a crv
      -> (IntInf.int * Perm.t list * 'a map_sch list, 'a GroebnerCtx.poly list) MathError.decision

  (* `IsIsomorphic (bdg, c1, c2)` tests whether `c1` and `c2` are `K`-isomorphic.

     Equivalents: Magma V2.30 H124 `IsIsomorphic`. *)
  val IsIsomorphic :
      budget * 'a crv * 'a crv -> (bool * 'a map_sch option, 'a GroebnerCtx.poly list) MathError.decision

  (* `Parametrization (bdg, c, basePtOpt)` parametrizes genus-0 curve `c` by `P^1`.

     Equivalents: Magma V2.30 H124 `Parametrization`. *)
  val Parametrization :
      budget * 'a crv * 'a vector option
      -> ('a map_sch option, 'a GroebnerCtx.poly list) MathError.decision

  (* `RationalPoints (bdg, ffCtx, c)` enumerates `F_q`-rational points on `c`.

     Equivalents: Magma V2.30 H124 `RationalPoints`. *)
  val RationalPoints :
      budget * 'a RingCtx.finite_field_ctx * 'a crv
      -> ('a vector list, 'a vector list) MathError.decision

  (* `LPolynomial (bdg, ffCtx, c)` computes the zeta-function L-polynomial of `c / F_q`.

     Equivalents: Magma V2.30 H124 `LPolynomial`. *)
  val LPolynomial :
      budget * 'a RingCtx.finite_field_ctx * 'a crv -> (IntPoly.t, 'a vector list) MathError.decision
end
