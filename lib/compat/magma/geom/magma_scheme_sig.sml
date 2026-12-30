(* Typed Magma V2.30 schemes, scheme maps, and linear systems facade (`H122`),
   wrapping `SCHEME`, `SCHEME_MAP`, and `LINEAR_SYSTEM`.

   Area: Mathematics

   Equivalents: Magma V2.30 Handbook Chapter H122 (`Schemes`). *)
signature MAGMA_SCHEME =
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

  (* Algebraic scheme handle (`SCHEME.scheme`, refined via `where type`). *)
  type 'a sch

  (* Scheme morphism or rational map (`SCHEME_MAP.scheme_map`, refined via `where type`). *)
  type 'a map_sch

  (* Linear system handle (`LINEAR_SYSTEM.linear_system`, refined via `where type`). *)
  type 'a lin_sys

  (* Blowup result pairing blown-up scheme and exceptional divisor. *)
  type 'a blowup_data = {
    blownUp : 'a sch,
    exceptionalDivisor : 'a sch,
    center : 'a sch,
    ambient : 'a amb
  }

  (* ---- Ambient spaces and schemes ---- *)

  (* `AffineSpace (fctx, vars)` constructs affine space `A^n` over `fctx`.

     Equivalents: Magma V2.30 H122 `AffineSpace`. *)
  val AffineSpace : 'a RingCtx.field_ctx * string vector -> 'a amb

  (* `ProjectiveSpace (fctx, vars)` constructs ordinary projective space `P^n`.

     Equivalents: Magma V2.30 H122 `ProjectiveSpace`. *)
  val ProjectiveSpace : 'a RingCtx.field_ctx * string vector -> 'a amb

  (* `WeightedProjectiveSpace (fctx, vars, weights)` constructs `P(w_0, ..., w_n)`.

     Equivalents: Magma V2.30 H122 `ProjectiveSpace(K, weights)`. *)
  val WeightedProjectiveSpace : 'a RingCtx.field_ctx * string vector * int vector -> 'a amb

  (* `ProductProjectiveSpace (fctx, vars, dims)` constructs `P^{d_1} x ... x P^{d_r}`.

     Equivalents: Magma V2.30 H122 `ProductProjectiveSpace`. *)
  val ProductProjectiveSpace : 'a RingCtx.field_ctx * string vector * int vector -> 'a amb

  (* `Scheme (amb, eqs)` builds the closed subscheme of `amb` defined by `eqs`.

     Equivalents: Magma V2.30 H122 `Scheme`. *)
  val Scheme : 'a amb * 'a MPoly.mpoly list -> 'a sch

  (* `AmbientSpace x` returns the ambient space of scheme `x`.

     Equivalents: Magma V2.30 H122 `AmbientSpace`. *)
  val AmbientSpace : 'a sch -> 'a amb

  (* `DefiningEquations x` returns the defining polynomials of `x`.

     Equivalents: Magma V2.30 H122 `DefiningEquations`. *)
  val DefiningEquations : 'a sch -> 'a MPoly.mpoly list

  (* `Dimension (bdg, x)` computes the exact dimension of scheme `x`.

     Equivalents: Magma V2.30 H122 `Dimension`. *)
  val Dimension : budget * 'a sch -> (int, 'a GroebnerCtx.poly list) MathError.decision

  (* `Degree (bdg, x)` computes the degree of scheme `x`.

     Equivalents: Magma V2.30 H122 `Degree`. *)
  val Degree : budget * 'a sch -> (IntInf.int, 'a GroebnerCtx.poly list) MathError.decision

  (* `ArithmeticGenus (bdg, x)` computes the arithmetic genus of projective scheme `x`.

     Equivalents: Magma V2.30 H122 `ArithmeticGenus`. *)
  val ArithmeticGenus : budget * 'a sch -> (int, 'a GroebnerCtx.poly list) MathError.decision

  (* `IsReduced (bdg, factorUni, x)` tests whether `x` is reduced.

     Equivalents: Magma V2.30 H122 `IsReduced`. *)
  val IsReduced :
      budget * ('a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list) * 'a sch -> bool

  (* `IsIrreducible (bdg, factorUni, x)` tests whether `x` is irreducible.

     Equivalents: Magma V2.30 H122 `IsIrreducible`. *)
  val IsIrreducible :
      budget * ('a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list) * 'a sch -> bool

  (* `IrreducibleComponents (bdg, factorUni, x)` returns the irreducible components of `x`.

     Equivalents: Magma V2.30 H122 `IrreducibleComponents`. *)
  val IrreducibleComponents :
      budget * ('a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list) * 'a sch
      -> ('a sch list, 'a GroebnerCtx.poly list) MathError.decision

  (* `SingularSubscheme (bdg, x)` computes the singular subscheme of `x`.

     Equivalents: Magma V2.30 H122 `SingularSubscheme`. *)
  val SingularSubscheme : budget * 'a sch -> ('a sch, 'a GroebnerCtx.poly list) MathError.decision

  (* `IsNonsingular (bdg, x)` tests whether `x` is nonsingular everywhere.

     Equivalents: Magma V2.30 H122 `IsNonsingular`. *)
  val IsNonsingular : budget * 'a sch -> bool

  (* `Meet (bdg, x, y)` computes the scheme-theoretic intersection `x cap y`.

     Equivalents: Magma V2.30 H122 `meet`. *)
  val Meet : budget * 'a sch * 'a sch -> ('a sch, 'a GroebnerCtx.poly list) MathError.decision

  (* `Join (bdg, x, y)` computes the scheme-theoretic union `x cup y`.

     Equivalents: Magma V2.30 H122 `join`. *)
  val Join : budget * 'a sch * 'a sch -> ('a sch, 'a GroebnerCtx.poly list) MathError.decision

  (* `Difference (bdg, x, y)` computes the Zariski closure of `x \ y`.

     Equivalents: Magma V2.30 H122 `Difference`. *)
  val Difference : budget * 'a sch * 'a sch -> ('a sch, 'a GroebnerCtx.poly list) MathError.decision

  (* `Blowup (bdg, x, center)` blows up `x` along closed subscheme `center`.

     Equivalents: Magma V2.30 H122 `Blowup`. *)
  val Blowup :
      budget * 'a sch * 'a sch -> ('a blowup_data, 'a GroebnerCtx.poly list) MathError.decision

  (* `RationalPoints (bdg, ffCtx, x)` enumerates `F_q`-rational points of `x`.

     Equivalents: Magma V2.30 H122 `RationalPoints`. *)
  val RationalPoints :
      budget * 'a RingCtx.finite_field_ctx * 'a sch
      -> ('a vector list, 'a vector list) MathError.decision

  (* `PointSearch (bdg, heightBound, x)` searches for `Q`-rational points on `x` up to `heightBound`.

     Equivalents: Magma V2.30 H122 `PointSearch`. *)
  val PointSearch :
      budget * IntInf.int * Rational.t sch
      -> (Rational.t vector list, Rational.t vector list) MathError.decision

  (* `PointsOverAlgebraicClosure (bdg, ac, x)` returns geometric points of 0-dimensional `x` over `AlgClosure`.

     Equivalents: Magma V2.30 H122 `PointsOverSplittingField`. *)
  val PointsOverAlgebraicClosure :
      budget * 'a AlgClosure.closure * 'a sch
      -> ('a AlgClosure.closure * 'a AlgClosure.elt vector list, 'a GroebnerCtx.poly list) MathError.decision

  (* ---- Scheme maps and linear systems ---- *)

  (* `Map (src, dst, eqs)` builds a scheme map `src -> dst` defined by `eqs`.

     Equivalents: Magma V2.30 H122 `map`. *)
  val Map : 'a sch * 'a sch * 'a MPoly.mpoly vector -> 'a map_sch

  (* `Evaluate (phi, pt)` evaluates `phi` at rational point `pt`.

     Equivalents: Magma V2.30 H122 `phi(pt)`. *)
  val Evaluate : 'a map_sch * 'a vector -> 'a vector option

  (* `Compose (phi, psi)` computes diagrammatic composition `phi * psi`.

     Equivalents: Magma V2.30 H122 `*`. *)
  val Compose : 'a map_sch * 'a map_sch -> 'a map_sch

  (* `Image (bdg, phi)` computes the Zariski closure of the image of `phi`.

     Equivalents: Magma V2.30 H122 `Image`. *)
  val Image : budget * 'a map_sch -> ('a sch, 'a GroebnerCtx.poly list) MathError.decision

  (* `Pullback (bdg, phi, sub)` computes the inverse image `phi^{-1}(sub)`.

     Equivalents: Magma V2.30 H122 `Pullback`. *)
  val Pullback : budget * 'a map_sch * 'a sch -> ('a sch, 'a GroebnerCtx.poly list) MathError.decision

  (* `IsInvertible (bdg, phi)` tests invertibility and returns `(flag, invOpt)`.

     Equivalents: Magma V2.30 H122 `IsInvertible`, `Inverse`. *)
  val IsInvertible :
      budget * 'a map_sch -> (bool * 'a map_sch option, 'a GroebnerCtx.poly list) MathError.decision

  (* `Graph (bdg, phi)` computes the graph closure of `phi`.

     Equivalents: Magma V2.30 H122 `Graph`. *)
  val Graph : budget * 'a map_sch -> ('a sch, 'a GroebnerCtx.poly list) MathError.decision

  (* `BaseScheme (bdg, phi)` computes the base locus of rational map `phi`.

     Equivalents: Magma V2.30 H122 `BaseScheme`. *)
  val BaseScheme : budget * 'a map_sch -> ('a sch, 'a GroebnerCtx.poly list) MathError.decision

  (* `LinearSystem (amb, deg)` builds the complete linear system `|O(deg)|` on `amb`.

     Equivalents: Magma V2.30 H122 `LinearSystem`. *)
  val LinearSystem : 'a amb * int -> 'a lin_sys

  (* `Sections ls` returns a basis of defining forms of linear system `ls`.

     Equivalents: Magma V2.30 H122 `Sections`. *)
  val Sections : 'a lin_sys -> 'a MPoly.mpoly vector

  (* `LinearSystemThroughPoints (ls, ptMults)` restricts `ls` to hypersurfaces with point multiplicities `ptMults`.

     Equivalents: Magma V2.30 H122 `LinearSystem(L, pts, mults)`. *)
  val LinearSystemThroughPoints : 'a lin_sys * ('a vector * int) list -> 'a lin_sys

  (* `LinearSystemMap (ls, x)` constructs the rational map on `x` defined by `Sections ls`.

     Equivalents: Magma V2.30 H122 `map` from linear system. *)
  val LinearSystemMap : 'a lin_sys * 'a sch -> 'a map_sch
end
