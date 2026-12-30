(* Lower convex hull Newton polygons of valuation and degree points, vertices,
   faces, edge slopes, primitive inner normals, face polynomials, `p`-adic
   Newton polygons, and full Newton-Puiseux branch and place expansions for
   plane algebraic curves `f(x, y) = 0`.

   Area: Mathematics

   Equivalents: Magma `NewtonPolygon`, `Vertices`, `Faces`, `Slopes`,
   `FaceFunction`, `PuiseuxExpansion`; PARI/GP `newtonpoly`; Singular
   `hnexpansion`, `puiseux`. *)
signature NEWTON_POLY =
sig
  (* ---- Types ---- *)

  (* Exact 2D rational point `(x, y)` in the Newton diagram. *)
  type point = Rational.t * Rational.t

  (* Lower-hull edge from `left` to `right` with exact slope, primitive inner normal `(a, b)`, offset `a*x + b*y`, and collinear edge points. *)
  type face = {
    left : point,
    right : point,
    slope : Rational.t,
    normal : IntInf.int * IntInf.int,
    offset : Rational.t,
    points : point list
  }

  (* Immutable Newton polygon storing all input points, lower-hull vertices, and faces. *)
  type polygon

  (* Plane-curve Puiseux branch `y(x) = sum c_k x^(k/e)` over `AlgClosure`. *)
  type 'k puiseux_branch = {
    series : 'k AlgClosure.elt PuiseuxSeries.pser,
    ramification : int,
    multiplicity : int,
    characteristicExps : Rational.t list
  }

  (* ---- Construction ---- *)

  (* `fromPoints pts` constructs the lower convex hull Newton polygon of `pts`. *)
  val fromPoints : point list -> polygon

  (* `fromIntPoints pts` constructs the Newton polygon of integer lattice points `(i, j)`. *)
  val fromIntPoints : (int * int) list -> polygon

  (* `fromUnivarValuations pairs` constructs the Newton polygon of `(degree, valuation)` pairs. *)
  val fromUnivarValuations : (int * Rational.t) list -> polygon

  (* `fromIntPolyAtPrime (poly, p)` constructs the `p`-adic Newton polygon `{(i, v_p(a_i))}` of `poly`.

     Raises: `MathError.Error` with `NotPrime` if `p` is not prime.

     Equivalents: Magma `NewtonPolygon(f, p)`; PARI/GP `newtonpoly`. *)
  val fromIntPolyAtPrime : IntPoly.t * IntInf.int -> polygon

  (* `fromBivariate ctx {poly, xVar, yVar}` constructs the Newton polygon plotting `(deg_y, deg_x)` of nonzero terms of `poly`.

     Raises: `MathError.Error` with `Domain` if `xVar` or `yVar` is out of bounds or equal. *)
  val fromBivariate :
      'a RingCtx.ring_ctx -> {poly : 'a MPoly.mpoly, xVar : int, yVar : int} -> polygon

  (* `fromPuiseuxPoly ctx poly` constructs the Newton polygon plotting `(i, valuation(a_i))` of Puiseux-coefficient polynomial `poly`. *)
  val fromPuiseuxPoly :
      'a RingCtx.ring_ctx -> 'a PuiseuxSeries.pser PolyCtx.poly -> polygon

  (* ---- Geometry inspection and face polynomials ---- *)

  (* `allPoints poly` returns all distinct input points sorted lexicographically. *)
  val allPoints : polygon -> point list

  (* `vertices poly` returns the strict lower-hull vertices ordered left-to-right.

     Equivalents: Magma `Vertices`. *)
  val vertices : polygon -> point list

  (* `faces poly` returns the lower-hull edges ordered left-to-right by strictly increasing slope.

     Equivalents: Magma `Faces`. *)
  val faces : polygon -> face list

  (* `lowerFaces poly` returns all faces of `poly` having strictly negative slope. *)
  val lowerFaces : polygon -> face list

  (* `slopes poly` returns the ascending list of face slopes of `poly`.

     Equivalents: Magma `Slopes`. *)
  val slopes : polygon -> Rational.t list

  (* `facePoly ctx {poly, xVar, yVar, face}` extracts the univariate face polynomial `Phi_E(t)` along `face`.

     Raises: `MathError.Error` with `Domain` on invalid variable indices or non-integral lattice spacing.

     Equivalents: Magma `FaceFunction`. *)
  val facePoly :
      'a RingCtx.ring_ctx
      -> {poly : 'a MPoly.mpoly, xVar : int, yVar : int, face : face}
      -> 'a PolyCtx.poly

  (* `facePolyPuiseux ctx (poly, face)` extracts the leading-coefficient face polynomial `Phi_E(t)` of a Puiseux-series polynomial along `face`. *)
  val facePolyPuiseux :
      'a RingCtx.ring_ctx
      -> 'a PuiseuxSeries.pser PolyCtx.poly * face
      -> 'a PolyCtx.poly

  (* ---- Plane-curve Newton-Puiseux branch and place expansions ---- *)

  (* `characteristicExponents ctx s` computes the Puiseux characteristic exponents `[b_1/e, ..., b_g/e]` of `s`. *)
  val characteristicExponents : 'a RingCtx.ring_ctx -> 'a PuiseuxSeries.pser -> Rational.t list

  (* `puiseuxExpansions (ac, {poly, xVar, yVar, precTerms, onlyOrigin})` computes all Puiseux series expansions `y(x)` of `poly(x, y) = 0` over `AlgClosure`.

     Raises: `MathError.Error` with `Domain` or `Unsupported` on invalid inputs or positive characteristic.

     Equivalents: Magma `PuiseuxExpansion`. *)
  val puiseuxExpansions :
      'k AlgClosure.closure
      * {poly : 'k MPoly.mpoly, xVar : int, yVar : int, precTerms : int, onlyOrigin : bool}
      -> 'k AlgClosure.closure * 'k puiseux_branch list

  (* `puiseuxPlaces (ac, {poly, xVar, yVar, precTerms, onlyOrigin})` returns one representative Puiseux branch per geometric place of `poly(x, y) = 0`.

     Groups Galois-conjugate Puiseux branches into distinct curve places.

     Raises: `MathError.Error` with `Domain` or `Unsupported` on invalid inputs or positive characteristic. *)
  val puiseuxPlaces :
      'k AlgClosure.closure
      * {poly : 'k MPoly.mpoly, xVar : int, yVar : int, precTerms : int, onlyOrigin : bool}
      -> 'k AlgClosure.closure * 'k puiseux_branch list
end
