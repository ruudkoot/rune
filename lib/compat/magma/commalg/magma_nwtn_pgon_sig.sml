(* Typed Magma V2.30 Newton polygon facade (`H56`: `NwtnPgon`), wrapping
   `NewtonPoly` lower convex hulls, faces, slopes, face functions, `p`-adic
   Newton polygons, and plane-curve Puiseux expansions.

   Area: Mathematics

   Equivalents: Magma V2.30 Handbook Chapter H56 (`NwtnPgon`). *)
signature MAGMA_NWTN_PGON =
sig
  (* `NewtonPolygonPoints pts` constructs the Newton polygon of rational points `pts`.

     Equivalents: Magma V2.30 `NewtonPolygon(pts)`. *)
  val NewtonPolygonPoints : NewtonPoly.point list -> NewtonPoly.polygon

  (* `NewtonPolygonPrime (f, p)` constructs the `p`-adic Newton polygon of `f in Z[x]`.

     Equivalents: Magma V2.30 `NewtonPolygon(f, p)`. *)
  val NewtonPolygonPrime : IntPoly.t * IntInf.int -> NewtonPoly.polygon

  (* `NewtonPolygonBivariate (ctx, {poly, xVar, yVar})` constructs the Newton polygon of plane curve `poly(x, y)`.

     Equivalents: Magma V2.30 `NewtonPolygon(f)`. *)
  val NewtonPolygonBivariate :
      'a RingCtx.ring_ctx * {poly : 'a MPoly.mpoly, xVar : int, yVar : int} -> NewtonPoly.polygon

  (* `Vertices N` returns the strict lower-hull vertices of `N`.

     Equivalents: Magma V2.30 `Vertices`. *)
  val Vertices : NewtonPoly.polygon -> NewtonPoly.point list

  (* `Faces N` returns the faces of `N` ordered by ascending slope.

     Equivalents: Magma V2.30 `Faces`. *)
  val Faces : NewtonPoly.polygon -> NewtonPoly.face list

  (* `LowerFaces N` returns all negative-slope faces of `N`.

     Equivalents: Magma V2.30 `LowerFaces`. *)
  val LowerFaces : NewtonPoly.polygon -> NewtonPoly.face list

  (* `Slopes N` returns the ascending list of face slopes of `N`.

     Equivalents: Magma V2.30 `Slopes`. *)
  val Slopes : NewtonPoly.polygon -> Rational.t list

  (* `FaceFunction (ctx, {poly, xVar, yVar, face})` computes the univariate face polynomial along `face`.

     Equivalents: Magma V2.30 `FaceFunction`. *)
  val FaceFunction :
      'a RingCtx.ring_ctx * {poly : 'a MPoly.mpoly, xVar : int, yVar : int, face : NewtonPoly.face}
      -> 'a PolyCtx.poly

  (* `PuiseuxExpansion (ac, {poly, xVar, yVar, precTerms, onlyOrigin})` computes all Puiseux branches of `poly(x, y) = 0`.

     Equivalents: Magma V2.30 `PuiseuxExpansion`. *)
  val PuiseuxExpansion :
      'k AlgClosure.closure
      * {poly : 'k MPoly.mpoly, xVar : int, yVar : int, precTerms : int, onlyOrigin : bool}
      -> 'k AlgClosure.closure * 'k NewtonPoly.puiseux_branch list

  (* `PuiseuxPlaces (ac, {poly, xVar, yVar, precTerms, onlyOrigin})` returns one representative branch per geometric place of `poly(x, y) = 0`.

     Equivalents: Magma V2.30 `PuiseuxExpansion` (conjugacy representatives). *)
  val PuiseuxPlaces :
      'k AlgClosure.closure
      * {poly : 'k MPoly.mpoly, xVar : int, yVar : int, precTerms : int, onlyOrigin : bool}
      -> 'k AlgClosure.closure * 'k NewtonPoly.puiseux_branch list
end
