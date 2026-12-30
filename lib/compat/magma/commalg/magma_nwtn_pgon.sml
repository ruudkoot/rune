(* Typed Magma V2.30 Newton polygon facade (`H56`: `NwtnPgon`), dispatching
   directly to `NewtonPoly`.

   Implements: MAGMA_NWTN_PGON *)
structure MagmaNwtnPgon :> MAGMA_NWTN_PGON =
struct
  fun NewtonPolygonPoints (pts : NewtonPoly.point list) : NewtonPoly.polygon =
    NewtonPoly.fromPoints pts

  fun NewtonPolygonPrime (f : IntPoly.t, p : IntInf.int) : NewtonPoly.polygon =
    NewtonPoly.fromIntPolyAtPrime (f, p)

  fun NewtonPolygonBivariate
        (ctx : 'a RingCtx.ring_ctx,
         args : {poly : 'a MPoly.mpoly, xVar : int, yVar : int})
        : NewtonPoly.polygon =
    NewtonPoly.fromBivariate ctx args

  fun Vertices (n : NewtonPoly.polygon) : NewtonPoly.point list =
    NewtonPoly.vertices n

  fun Faces (n : NewtonPoly.polygon) : NewtonPoly.face list =
    NewtonPoly.faces n

  fun LowerFaces (n : NewtonPoly.polygon) : NewtonPoly.face list =
    NewtonPoly.lowerFaces n

  fun Slopes (n : NewtonPoly.polygon) : Rational.t list =
    NewtonPoly.slopes n

  fun FaceFunction
        (ctx : 'a RingCtx.ring_ctx,
         args : {poly : 'a MPoly.mpoly, xVar : int, yVar : int, face : NewtonPoly.face})
        : 'a PolyCtx.poly =
    NewtonPoly.facePoly ctx args

  fun PuiseuxExpansion
        (ac : 'k AlgClosure.closure,
         args : {poly : 'k MPoly.mpoly, xVar : int, yVar : int, precTerms : int, onlyOrigin : bool})
        : 'k AlgClosure.closure * 'k NewtonPoly.puiseux_branch list =
    NewtonPoly.puiseuxExpansions (ac, args)

  fun PuiseuxPlaces
        (ac : 'k AlgClosure.closure,
         args : {poly : 'k MPoly.mpoly, xVar : int, yVar : int, precTerms : int, onlyOrigin : bool})
        : 'k AlgClosure.closure * 'k NewtonPoly.puiseux_branch list =
    NewtonPoly.puiseuxPlaces (ac, args)
end
