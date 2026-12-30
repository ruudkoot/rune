(* Algebraic schemes over arbitrary exact fields: affine, projective,
   weighted projective, and product-projective ambients and subschemes.

   Supports saturated defining ideals, dimension, degree, arithmetic genus,
   primary and irreducible decomposition, Jacobian smoothness, scheme-theoretic
   set operations, blowups, finite-field rational points, height-bounded
   rational point search, and geometric points over `AlgClosure`.

   Area: Mathematics

   Equivalents: Magma V2.30 H122 `AffineSpace`, `ProjectiveSpace`, `Scheme`,
   `Dimension`, `Degree`, `ArithmeticGenus`, `IsReduced`, `IsIrreducible`,
   `IrreducibleComponents`, `SingularSubscheme`, `IsNonsingular`, `meet`,
   `join`, `Difference`, `Blowup`, `RationalPoints`, `PointSearch`,
   `PointsOverSplittingField`. *)
signature SCHEME =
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

  (* Polynomial ideal handle matching `POLY_IDEAL.ideal` (refined via `where type`). *)
  type 'a ideal

  (* Kind of ambient space carrying coordinate ring structure and gradings. *)
  datatype ambient_kind =
      Affine of int                     (* Affine space `A^n` (`n` coordinates). *)
    | Projective of int                 (* Ordinary projective space `P^n` (`n + 1` coordinates). *)
    | WeightedProjective of int vector  (* Weighted projective space `P(w_0, ..., w_n)` with positive weights. *)
    | ProductProjective of int vector   (* Product `P^{n_1} x ... x P^{n_r}` of projective spaces. *)

  (* Immutable ambient space handle over an exact `RingCtx.field_ctx`. *)
  type 'a ambient

  (* Immutable algebraic scheme or closed subscheme inside an `'a ambient`. *)
  type 'a scheme

  (* Coordinate vector representing a `K`-rational point in an ambient space. *)
  type 'a point = 'a vector

  (* Geometric point with coordinates in an `AlgClosure.closure`. *)
  type 'a alg_point = 'a AlgClosure.elt vector

  (* Affine chart patch extracted from a projective or product-projective scheme. *)
  type 'a affine_patch_info = {
    patchIndex : int,            (* 0-based affine patch index. *)
    affineAmbient : 'a ambient,  (* Resulting affine ambient space. *)
    patchScheme : 'a scheme      (* Dehomogenized subscheme on this affine patch. *)
  }

  (* Output of blowing up a scheme along a closed center subscheme. *)
  type 'a blowup_result = {
    blownUp : 'a scheme,             (* Strict transform / blown-up scheme `Bl_Z(X)`. *)
    exceptionalDivisor : 'a scheme,  (* Exceptional divisor `E` over center `Z`. *)
    center : 'a scheme,              (* Center subscheme `Z` blown up. *)
    ambient : 'a ambient             (* Product-projective ambient containing `Bl_Z(X)`. *)
  }

  (* ---- Ambient spaces ---- *)

  (* `affineSpace (fctx, vars)` constructs affine space `A^n` over `fctx` with coordinate names `vars`.

     Raises: `MathError.Error` with `Domain` if `vars` has duplicate or invalid names.

     Equivalents: Magma V2.30 H122 `AffineSpace`. *)
  val affineSpace : 'a RingCtx.field_ctx * string vector -> 'a ambient

  (* `projectiveSpace (fctx, vars)` constructs ordinary projective space `P^{n-1}` with `n >= 1` homogeneous coordinates `vars`.

     Raises: `MathError.Error` with `Domain` if `Vector.length vars < 1`.

     Equivalents: Magma V2.30 H122 `ProjectiveSpace`. *)
  val projectiveSpace : 'a RingCtx.field_ctx * string vector -> 'a ambient

  (* `weightedProjectiveSpace (fctx, vars, weights)` constructs `P(w_0, ..., w_n)` with strictly positive integer weights.

     Raises: `MathError.Error` with `Domain` or `DimensionMismatch` if weights are non-positive or length disagrees with `vars`.

     Equivalents: Magma V2.30 H122 `ProjectiveSpace(K, weights)`. *)
  val weightedProjectiveSpace : 'a RingCtx.field_ctx * string vector * int vector -> 'a ambient

  (* `productProjectiveSpace (fctx, vars, dims)` constructs `P^{d_1} x ... x P^{d_r}` with `sum (d_i + 1) = length vars`.

     Raises: `MathError.Error` with `Domain` or `DimensionMismatch` if any `d_i < 0` or coordinate count disagrees.

     Equivalents: Magma V2.30 H122 `ProductProjectiveSpace`. *)
  val productProjectiveSpace : 'a RingCtx.field_ctx * string vector * int vector -> 'a ambient

  (* `ambientKind amb` returns the structural `ambient_kind` of `amb`. *)
  val ambientKind : 'a ambient -> ambient_kind

  (* `ambientDim amb` returns the geometric dimension of ambient space `amb`.

     Equivalents: Magma V2.30 H122 `Dimension`. *)
  val ambientDim : 'a ambient -> int

  (* `ambientField amb` returns the base `RingCtx.field_ctx` of `amb`. *)
  val ambientField : 'a ambient -> 'a RingCtx.field_ctx

  (* `ambientRingSpec amb` returns the coordinate polynomial `MPoly.ring_spec` of `amb`. *)
  val ambientRingSpec : 'a ambient -> MPoly.ring_spec

  (* `ambientGradings amb` returns the integer multi-grading weight vectors of `amb` (`[]` for affine spaces).

     Equivalents: Magma V2.30 H122 `Gradings`. *)
  val ambientGradings : 'a ambient -> int vector list

  (* `ambientAsScheme amb` views the entire ambient space `amb` as a scheme defined by the zero ideal. *)
  val ambientAsScheme : 'a ambient -> 'a scheme

  (* `isAffineAmbient amb` returns `true` iff `amb` is an affine space `A^n`. *)
  val isAffineAmbient : 'a ambient -> bool

  (* `isProjectiveAmbient amb` returns `true` iff `amb` is projective, weighted projective, or product-projective. *)
  val isProjectiveAmbient : 'a ambient -> bool

  (* `isWeightedProjective amb` returns `true` iff `amb` is a weighted projective space. *)
  val isWeightedProjective : 'a ambient -> bool

  (* `isProductProjective amb` returns `true` iff `amb` is a product-projective space. *)
  val isProductProjective : 'a ambient -> bool

  (* ---- Subscheme construction and inspection ---- *)

  (* `fromPolys (amb, polys)` constructs the closed subscheme of `amb` cut out by `polys`.

     Raises: `MathError.Error` with `RingMismatch` or `Domain` if any polynomial fails homogeneity or coordinate spec checks.

     Equivalents: Magma V2.30 H122 `Scheme`. *)
  val fromPolys : 'a ambient * 'a MPoly.mpoly list -> 'a scheme

  (* `fromIdeal (amb, idl)` constructs the closed subscheme of `amb` defined by ideal `idl`.

     Raises: `MathError.Error` with `RingMismatch` or `Domain` if `idl` is incompatible with `amb`.

     Equivalents: Magma V2.30 H122 `Scheme`. *)
  val fromIdeal : 'a ambient * 'a ideal -> 'a scheme

  (* `emptyScheme amb` returns the empty closed subscheme of `amb`.

     Equivalents: Magma V2.30 H122 `EmptySubscheme`. *)
  val emptyScheme : 'a ambient -> 'a scheme

  (* `hypersurface (amb, f)` constructs the hypersurface `{f = 0}` inside `amb`.

     Raises: `MathError.Error` with `RingMismatch` or `Domain` if `f` is zero or fails ambient grading checks.

     Equivalents: Magma V2.30 H122 `Scheme(amb, f)`. *)
  val hypersurface : 'a ambient * 'a MPoly.mpoly -> 'a scheme

  (* `cluster (amb, pts)` constructs the reduced 0-dimensional cluster subscheme supported on `pts`.

     Raises: `MathError.Error` with `DimensionMismatch` or `Domain` on invalid point coordinates.

     Equivalents: Magma V2.30 H122 `Cluster`. *)
  val cluster : 'a ambient * 'a point list -> 'a scheme

  (* `ambientOf x` returns the ambient space containing scheme `x`.

     Equivalents: Magma V2.30 H122 `AmbientSpace`. *)
  val ambientOf : 'a scheme -> 'a ambient

  (* `definingPolys x` returns the defining polynomials of scheme `x`.

     Equivalents: Magma V2.30 H122 `DefiningEquations`. *)
  val definingPolys : 'a scheme -> 'a MPoly.mpoly list

  (* `definingIdeal x` returns the defining polynomial ideal of scheme `x`.

     Equivalents: Magma V2.30 H122 `DefiningIdeal`. *)
  val definingIdeal : 'a scheme -> 'a ideal

  (* `saturatedIdeal bdg x` returns the defining ideal of `x` saturated with respect to the irrelevant ideal of `ambientOf x`.

     Equivalents: Magma V2.30 H122 `SaturatedIdeal`. *)
  val saturatedIdeal : budget -> 'a scheme -> ('a ideal, 'a GroebnerCtx.poly list) MathError.decision

  (* `isAffine x` returns `true` iff `ambientOf x` is affine. *)
  val isAffine : 'a scheme -> bool

  (* `isProjective x` returns `true` iff `ambientOf x` is projective, weighted projective, or product-projective. *)
  val isProjective : 'a scheme -> bool

  (* `isEmpty bdg x` tests whether `x` is the empty scheme.

     Equivalents: Magma V2.30 H122 `IsEmpty`. *)
  val isEmpty : budget -> 'a scheme -> bool

  (* `isSubscheme bdg (x, y)` tests whether `x` is a closed subscheme of `y` in the same ambient space.

     Raises: `MathError.Error` with `RingMismatch` if ambient spaces differ.

     Equivalents: Magma V2.30 H122 `subset`. *)
  val isSubscheme : budget -> 'a scheme * 'a scheme -> bool

  (* `equal bdg (x, y)` tests scheme-theoretic equality `x = y` in the same ambient space.

     Equivalents: Magma V2.30 H122 `eq`. *)
  val equal : budget -> 'a scheme * 'a scheme -> bool

  (* `isHypersurface bdg x` tests whether `x` has pure codimension 1 defined by a single equation.

     Equivalents: Magma V2.30 H122 `IsHypersurface`. *)
  val isHypersurface : budget -> 'a scheme -> bool

  (* `isCurve bdg x` tests whether `x` has dimension 1.

     Equivalents: Magma V2.30 H122 `IsCurve`. *)
  val isCurve : budget -> 'a scheme -> bool

  (* `isSurface bdg x` tests whether `x` has dimension 2. *)
  val isSurface : budget -> 'a scheme -> bool

  (* ---- Dimension, degree, genus, and decomposition ---- *)

  (* `dimension bdg x` computes the exact dimension of `x` (`~1` for the empty scheme).

     Equivalents: Magma V2.30 H122 `Dimension`. *)
  val dimension : budget -> 'a scheme -> (int, 'a GroebnerCtx.poly list) MathError.decision

  (* `codimension bdg x` computes `ambientDim (ambientOf x) - dimension x`.

     Equivalents: Magma V2.30 H122 `Codimension`. *)
  val codimension : budget -> 'a scheme -> (int, 'a GroebnerCtx.poly list) MathError.decision

  (* `degree bdg x` computes the projective or affine degree of `x` from its Hilbert polynomial.

     Equivalents: Magma V2.30 H122 `Degree`. *)
  val degree : budget -> 'a scheme -> (IntInf.int, 'a GroebnerCtx.poly list) MathError.decision

  (* `arithmeticGenus bdg x` computes `(-1)^(dim x) * (P_x(0) - 1)` from the Hilbert polynomial of projective scheme `x`.

     Raises: `MathError.Error` with `Domain` if `x` is not projective.

     Equivalents: Magma V2.30 H122 `ArithmeticGenus`. *)
  val arithmeticGenus : budget -> 'a scheme -> (int, 'a GroebnerCtx.poly list) MathError.decision

  (* `hilbertPolynomial bdg x` computes the Hilbert polynomial of projective scheme `x`.

     Raises: `MathError.Error` with `Domain` if `x` is affine.

     Equivalents: Magma V2.30 H122 `HilbertPolynomial`. *)
  val hilbertPolynomial : budget -> 'a scheme -> (RatPoly.t, 'a GroebnerCtx.poly list) MathError.decision

  (* `hilbertSeries bdg x` computes the graded Hilbert series `(numerator, denominatorExp)` of projective scheme `x`.

     Raises: `MathError.Error` with `Domain` if `x` is affine.

     Equivalents: Magma V2.30 H122 `HilbertSeries`. *)
  val hilbertSeries :
      budget -> 'a scheme
      -> ({numerator : IntPoly.t, denominatorExp : int}, 'a GroebnerCtx.poly list) MathError.decision

  (* `isReduced bdg factorUni x` tests whether the saturated defining ideal of `x` is radical.

     Equivalents: Magma V2.30 H122 `IsReduced`. *)
  val isReduced :
      budget -> ('a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list) -> 'a scheme -> bool

  (* `reducedSubscheme bdg factorUni x` computes the reduced subscheme `x_red` defined by `sqrt(I_x)`.

     Equivalents: Magma V2.30 H122 `ReducedSubscheme`. *)
  val reducedSubscheme :
      budget -> ('a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list) -> 'a scheme
      -> ('a scheme, 'a GroebnerCtx.poly list) MathError.decision

  (* `isIrreducible bdg factorUni x` tests whether `x` has a single irreducible component.

     Equivalents: Magma V2.30 H122 `IsIrreducible`. *)
  val isIrreducible :
      budget -> ('a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list) -> 'a scheme -> bool

  (* `isIntegral bdg factorUni x` tests whether `x` is both reduced and irreducible.

     Equivalents: Magma V2.30 H122 `IsIntegral`. *)
  val isIntegral :
      budget -> ('a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list) -> 'a scheme -> bool

  (* `irreducibleComponents bdg factorUni x` returns the reduced irreducible components of `x`.

     Equivalents: Magma V2.30 H122 `IrreducibleComponents`. *)
  val irreducibleComponents :
      budget -> ('a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list) -> 'a scheme
      -> ('a scheme list, 'a GroebnerCtx.poly list) MathError.decision

  (* `primaryComponents bdg factorUni x` returns the primary (possibly non-reduced) components of `x`.

     Equivalents: Magma V2.30 H122 `PrimaryComponents`. *)
  val primaryComponents :
      budget -> ('a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list) -> 'a scheme
      -> ('a scheme list, 'a GroebnerCtx.poly list) MathError.decision

  (* ---- Singularities, tangent spaces, and affine/projective transitions ---- *)

  (* `jacobianMatrix x` computes the formal Jacobian matrix `(df_i / dx_j)` of `definingPolys x`.

     Equivalents: Magma V2.30 H122 `JacobianMatrix`. *)
  val jacobianMatrix : 'a scheme -> 'a MPoly.mpoly MatCtx.mat

  (* `singularSubscheme bdg x` computes the singular locus of `x` via Jacobian minors.

     Equivalents: Magma V2.30 H122 `SingularSubscheme`. *)
  val singularSubscheme : budget -> 'a scheme -> ('a scheme, 'a GroebnerCtx.poly list) MathError.decision

  (* `isNonsingular bdg x` tests whether `x` is smooth everywhere via the Jacobian criterion.

     Equivalents: Magma V2.30 H122 `IsNonsingular`. *)
  val isNonsingular : budget -> 'a scheme -> bool

  (* `isSingularAt bdg (x, pt)` tests whether rational point `pt` is a singular point of `x`.

     Raises: `MathError.Error` with `Domain` if `pt` does not lie on `x`.

     Equivalents: Magma V2.30 H122 `IsSingular`. *)
  val isSingularAt : budget -> 'a scheme * 'a point -> bool

  (* `tangentSpace bdg (x, pt)` computes the Zariski tangent space of `x` at rational point `pt`.

     Raises: `MathError.Error` with `Domain` if `pt` does not lie on `x`.

     Equivalents: Magma V2.30 H122 `TangentSpace`. *)
  val tangentSpace : budget -> 'a scheme * 'a point -> ('a scheme, 'a GroebnerCtx.poly list) MathError.decision

  (* `affinePatch (x, idx)` dehomogenizes projective scheme `x` on the `idx`-th standard affine coordinate patch.

     Raises: `MathError.Error` with `Domain` if `x` is affine or `idx` is out of range.

     Equivalents: Magma V2.30 H122 `AffinePatch`. *)
  val affinePatch : 'a scheme * int -> 'a affine_patch_info

  (* `projectiveClosure bdg x` computes the projective closure of affine scheme `x` inside `P^n`.

     Raises: `MathError.Error` with `Domain` if `x` is already projective.

     Equivalents: Magma V2.30 H122 `ProjectiveClosure`. *)
  val projectiveClosure : budget -> 'a scheme -> ('a scheme, 'a GroebnerCtx.poly list) MathError.decision

  (* ---- Set operations and blowups ---- *)

  (* `intersection bdg (x, y)` computes the scheme-theoretic intersection `x cap y` via ideal sum.

     Raises: `MathError.Error` with `RingMismatch` if ambient spaces differ.

     Equivalents: Magma V2.30 H122 `meet`, `Intersection`. *)
  val intersection : budget -> 'a scheme * 'a scheme -> ('a scheme, 'a GroebnerCtx.poly list) MathError.decision

  (* `union bdg (x, y)` computes the scheme-theoretic union `x cup y` via ideal intersection.

     Raises: `MathError.Error` with `RingMismatch` if ambient spaces differ.

     Equivalents: Magma V2.30 H122 `join`, `Union`. *)
  val union : budget -> 'a scheme * 'a scheme -> ('a scheme, 'a GroebnerCtx.poly list) MathError.decision

  (* `difference bdg (x, y)` computes the Zariski closure of `x \ y` via ideal saturation `(I_x : I_y^oo)`.

     Raises: `MathError.Error` with `RingMismatch` if ambient spaces differ.

     Equivalents: Magma V2.30 H122 `Difference`. *)
  val difference : budget -> 'a scheme * 'a scheme -> ('a scheme, 'a GroebnerCtx.poly list) MathError.decision

  (* `blowup bdg (x, center)` blows up scheme `x` along closed subscheme `center` via Rees-algebra elimination.

     Raises: `MathError.Error` with `RingMismatch` or `Domain` if `center` is incompatible with `x`.

     Equivalents: Magma V2.30 H122 `Blowup`. *)
  val blowup : budget -> 'a scheme * 'a scheme -> ('a blowup_result, 'a GroebnerCtx.poly list) MathError.decision

  (* ---- Rational and geometric points ---- *)

  (* `isPointOn (x, pt)` tests whether coordinate vector `pt` satisfies all defining equations of `x`.

     Raises: `MathError.Error` with `DimensionMismatch` if `pt` has wrong length. *)
  val isPointOn : 'a scheme * 'a point -> bool

  (* `rationalPoints bdg ffCtx x` enumerates `F_q`-rational points of `x` up to `#maxPoints bdg`.

     Equivalents: Magma V2.30 H122 `RationalPoints`. *)
  val rationalPoints :
      budget -> 'a RingCtx.finite_field_ctx -> 'a scheme
      -> ('a point list, 'a point list) MathError.decision

  (* `pointSearch bdg {heightBound} x` searches for `Q`-rational points on `x` of naive height `<= heightBound`.

     Raises: `MathError.Error` with `Domain` if `heightBound < 1`.

     Equivalents: Magma V2.30 H122 `PointSearch`. *)
  val pointSearch :
      budget -> {heightBound : IntInf.int} -> Rational.t scheme
      -> (Rational.t point list, Rational.t point list) MathError.decision

  (* `pointsOverAlgebraicClosure bdg (ac, x)` finds all geometric points of 0-dimensional `x` over `AlgClosure`.

     Equivalents: Magma V2.30 H122 `PointsOverSplittingField`, `RationalPoints` over `FldAC`. *)
  val pointsOverAlgebraicClosure :
      budget -> 'a AlgClosure.closure * 'a scheme
      -> ('a AlgClosure.closure * 'a alg_point list, 'a GroebnerCtx.poly list) MathError.decision

  (* `rationalPointsZeroDim bdg factorUni x` computes all `K`-rational points of 0-dimensional scheme `x`.

     Equivalents: Magma V2.30 H122 `RationalPoints` (zero-dimensional). *)
  val rationalPointsZeroDim :
      budget -> ('a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list) -> 'a scheme
      -> ('a point list, 'a GroebnerCtx.poly list) MathError.decision
end
