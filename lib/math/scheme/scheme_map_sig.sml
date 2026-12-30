(* Polynomial morphisms and rational maps between algebraic schemes:
   evaluation, composition, base loci, graphs, images, pullbacks, and inverses.

   Supports multi-chart alternative defining equations for rational maps on
   projective, weighted projective, and product-projective schemes.

   Area: Mathematics

   Equivalents: Magma V2.30 H122 `map`, `Extend`, `Evaluate`, `Image`,
   `Pullback`, `Inverse`, `IsInvertible`, `Graph`, `BaseScheme`,
   `Restriction`. *)
signature SCHEME_MAP =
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

  (* Algebraic scheme handle matching `SCHEME.scheme` (refined via `where type`). *)
  type 'a scheme

  (* Coordinate vector representing a `K`-rational point. *)
  type 'a point = 'a vector

  (* Classification of a map between schemes. *)
  datatype map_kind =
      Morphism      (* Regular morphism defined everywhere on its domain. *)
    | RationalMap   (* Rational map possibly possessing a nonempty base locus. *)
    | Isomorphism   (* Invertible regular isomorphism with attached inverse. *)
    | Automorphism  (* Invertible regular self-map of a scheme. *)

  (* Immutable polynomial or rational map `phi : domain -> codomain`. *)
  type 'a scheme_map

  (* ---- Construction and inspection ---- *)

  (* `create (src, dst, eqs)` builds a scheme map `src -> dst` defined by coordinate polynomials `eqs`.

     Raises: `MathError.Error` with `DimensionMismatch`, `RingMismatch`, or `Domain` on incompatible defining polynomials.

     Equivalents: Magma V2.30 H122 `map<X -> Y | eqs>`. *)
  val create : 'a scheme * 'a scheme * 'a MPoly.mpoly vector -> 'a scheme_map

  (* `createWithInverse (src, dst, fwd, bwd)` builds a scheme map paired with explicit inverse defining equations `bwd`.

     Raises: `MathError.Error` with `DimensionMismatch`, `RingMismatch`, or `Domain` on invalid equations.

     Equivalents: Magma V2.30 H122 `iso<X -> Y | fwd, bwd>`. *)
  val createWithInverse :
      'a scheme * 'a scheme * 'a MPoly.mpoly vector * 'a MPoly.mpoly vector -> 'a scheme_map

  (* `createWithCharts (src, dst, charts)` builds a rational map with multiple equivalent defining equation charts.

     Raises: `MathError.Error` with `Domain` if `charts` is empty or any chart has invalid shape. *)
  val createWithCharts : 'a scheme * 'a scheme * 'a MPoly.mpoly vector list -> 'a scheme_map

  (* `identity x` returns the identity isomorphism `id_x : x -> x`. *)
  val identity : 'a scheme -> 'a scheme_map

  (* `inclusion (sub, sup)` builds the closed-immersion morphism from subscheme `sub` into `sup`.

     Raises: `MathError.Error` with `RingMismatch` if `sub` and `sup` live in different ambient spaces. *)
  val inclusion : 'a scheme * 'a scheme -> 'a scheme_map

  (* `projection (src, dst, coords)` builds the coordinate projection keeping 0-based coordinate indices `coords`.

     Raises: `MathError.Error` with `Domain` or `DimensionMismatch` on out-of-range coordinates.

     Equivalents: Magma V2.30 H122 `Projection`. *)
  val projection : 'a scheme * 'a scheme * int vector -> 'a scheme_map

  (* `domain phi` returns the domain scheme of `phi`.

     Equivalents: Magma V2.30 H122 `Domain`. *)
  val domain : 'a scheme_map -> 'a scheme

  (* `codomain phi` returns the codomain scheme of `phi`.

     Equivalents: Magma V2.30 H122 `Codomain`. *)
  val codomain : 'a scheme_map -> 'a scheme

  (* `definingEquations phi` returns the primary defining coordinate polynomials of `phi`.

     Equivalents: Magma V2.30 H122 `DefiningEquations`. *)
  val definingEquations : 'a scheme_map -> 'a MPoly.mpoly vector

  (* `allCharts phi` returns all equivalent defining equation charts attached to `phi`.

     Equivalents: Magma V2.30 H122 `AllDefiningPolynomials`. *)
  val allCharts : 'a scheme_map -> 'a MPoly.mpoly vector list

  (* `mapKind phi` returns the structural `map_kind` recorded on `phi`. *)
  val mapKind : 'a scheme_map -> map_kind

  (* `isRegular bdg phi` tests whether `phi` has empty base locus on `domain phi`.

     Equivalents: Magma V2.30 H122 `IsRegular`. *)
  val isRegular : budget -> 'a scheme_map -> bool

  (* `equal bdg (phi, psi)` tests equality of rational maps `phi` and `psi` on `domain phi`.

     Equivalents: Magma V2.30 H122 `eq`. *)
  val equal : budget -> 'a scheme_map * 'a scheme_map -> bool

  (* ---- Evaluation, composition, image, pullback, graph, and inverses ---- *)

  (* `evaluate (phi, pt)` evaluates `phi` at rational point `pt`, returning `NONE` if `pt` lies in the base locus.

     Raises: `MathError.Error` with `DimensionMismatch` if `pt` has wrong length.

     Equivalents: Magma V2.30 H122 `phi(pt)`. *)
  val evaluate : 'a scheme_map * 'a point -> 'a point option

  (* `evaluateExn (phi, pt)` evaluates `phi` at `pt`, raising if `pt` is in the base locus.

     Raises: `MathError.Error` with `Domain` if `pt` lies in the base locus or `DimensionMismatch`. *)
  val evaluateExn : 'a scheme_map * 'a point -> 'a point

  (* `compose (phi, psi)` forms the diagrammatic composition `x |-> psi(phi(x))` matching Magma `phi * psi`.

     Raises: `MathError.Error` with `RingMismatch` if `codomain phi` and `domain psi` have incompatible ambients.

     Equivalents: Magma V2.30 H122 `*` on scheme maps. *)
  val compose : 'a scheme_map * 'a scheme_map -> 'a scheme_map

  (* `baseLocus bdg phi` computes the base subscheme of `phi` inside `domain phi`.

     Equivalents: Magma V2.30 H122 `BaseScheme`. *)
  val baseLocus : budget -> 'a scheme_map -> ('a scheme, 'a GroebnerCtx.poly list) MathError.decision

  (* `graph bdg phi` computes the Zariski closure of the graph `Gamma_phi` inside `domain phi x codomain phi`.

     Equivalents: Magma V2.30 H122 `Graph`. *)
  val graph : budget -> 'a scheme_map -> ('a scheme, 'a GroebnerCtx.poly list) MathError.decision

  (* `image bdg phi` computes the Zariski closure of `phi(domain phi)` inside `codomain phi`.

     Equivalents: Magma V2.30 H122 `Image`. *)
  val image : budget -> 'a scheme_map -> ('a scheme, 'a GroebnerCtx.poly list) MathError.decision

  (* `imageOfSubscheme bdg (phi, sub)` computes the Zariski closure of `phi(sub)` inside `codomain phi`.

     Equivalents: Magma V2.30 H122 `phi(sub)`. *)
  val imageOfSubscheme :
      budget -> 'a scheme_map * 'a scheme -> ('a scheme, 'a GroebnerCtx.poly list) MathError.decision

  (* `pullback bdg (phi, sub)` computes the scheme-theoretic inverse image `phi^{-1}(sub)` inside `domain phi`.

     Equivalents: Magma V2.30 H122 `Pullback`, `@@`. *)
  val pullback :
      budget -> 'a scheme_map * 'a scheme -> ('a scheme, 'a GroebnerCtx.poly list) MathError.decision

  (* `pullbackPoly (phi, f)` substitutes the defining equations of `phi` into codomain polynomial `f`.

     Raises: `MathError.Error` with `RingMismatch` if `f` does not belong to `codomain phi`.

     Equivalents: Magma V2.30 H122 `Pullback`. *)
  val pullbackPoly : 'a scheme_map * 'a MPoly.mpoly -> 'a MPoly.mpoly

  (* `restriction (phi, newSrc, newDst)` restricts `phi` to domain `newSrc` and codomain `newDst`.

     Equivalents: Magma V2.30 H122 `Restriction`. *)
  val restriction : 'a scheme_map * 'a scheme * 'a scheme -> 'a scheme_map

  (* `extendCharts bdg phi` computes additional equivalent defining equation charts reducing the apparent base locus.

     Equivalents: Magma V2.30 H122 `Extend`. *)
  val extendCharts : budget -> 'a scheme_map -> ('a scheme_map, 'a GroebnerCtx.poly list) MathError.decision

  (* `inverseOpt bdg phi` computes the rational inverse `phi^{-1}` if `phi` is birational/invertible, else `NONE`.

     Equivalents: Magma V2.30 H122 `Inverse`. *)
  val inverseOpt : budget -> 'a scheme_map -> ('a scheme_map option, 'a GroebnerCtx.poly list) MathError.decision

  (* `isInvertible bdg phi` tests invertibility of `phi` and returns `(true, SOME inv)` or `(false, NONE)`.

     Equivalents: Magma V2.30 H122 `IsInvertible`. *)
  val isInvertible :
      budget -> 'a scheme_map
      -> (bool * 'a scheme_map option, 'a GroebnerCtx.poly list) MathError.decision

  (* `toMathMap phi` exposes `phi` as a first-class `MathMap.hom` of category `MathMap.SchemeMap`. *)
  val toMathMap : 'a scheme_map -> ('a point, 'a point) MathMap.hom
end
