(* Typed Magma V2.30 algebraic surface facade (`H126`: `Srfc`), dispatching
   directly to `AlgSurface`.

   Implements: MAGMA_ALG_SRF where type 'a sch = 'a Scheme.scheme and type 'a map_sch = 'a SchemeMap.scheme_map and type 'a lin_sys = 'a LinearSystem.linear_system and type 'a srf = 'a AlgSurface.surface and type 'a formal_desing = 'a AlgSurface.formal_desing *)
structure MagmaAlgSrf :>
  MAGMA_ALG_SRF
    where type 'a sch = 'a Scheme.scheme
    and type 'a map_sch = 'a SchemeMap.scheme_map
    and type 'a lin_sys = 'a LinearSystem.linear_system
    and type 'a srf = 'a AlgSurface.surface
    and type 'a formal_desing = 'a AlgSurface.formal_desing =
struct
  type budget = SchemeBudget.t
  type 'a sch = 'a Scheme.scheme
  type 'a map_sch = 'a SchemeMap.scheme_map
  type 'a lin_sys = 'a LinearSystem.linear_system
  type 'a srf = 'a AlgSurface.surface
  type 'a formal_desing = 'a AlgSurface.formal_desing

  datatype kodaira_class = datatype AlgSurface.kodaira_class

  type srf_invariants = AlgSurface.surface_invariants

  fun mapDec (f : 'b -> 'c) (d : ('b, 'p) MathError.decision) : ('c, 'p) MathError.decision =
    case d of
      MathError.Decided v => MathError.Decided (f v)
    | MathError.Undetermined u => MathError.Undetermined u

  fun Surface (bdg : budget, x : 'a sch) = AlgSurface.fromScheme bdg x
  val HypersurfaceP3 = AlgSurface.hypersurfaceP3
  fun ResolveSingFormal (bdg : budget, s : 'a srf) = AlgSurface.resolveSing bdg s
  fun GeometricGenus (bdg : budget, s : 'a srf) = AlgSurface.geometricGenus bdg s
  fun Irregularity (bdg : budget, s : 'a srf) = AlgSurface.irregularity bdg s
  fun CanonicalSelfIntersection (bdg : budget, s : 'a srf) =
    AlgSurface.canonicalSelfIntersection bdg s
  fun Plurigenus (bdg : budget, s : 'a srf, m : int) = AlgSurface.plurigenus bdg (s, m)
  fun KodairaEnriquesType (bdg : budget, s : 'a srf) = AlgSurface.invariants bdg s
  fun HomAdjoints (bdg : budget, s : 'a srf, m : int, n : int) =
    AlgSurface.adjointLinearSystem bdg (s, m, n)
  fun CanonicalMap (bdg : budget, s : 'a srf) = AlgSurface.canonicalMap bdg s

  fun MinimalModel (bdg : budget, s : 'a srf) =
    mapDec (fn r => (#minimalSurface r, #contractionMap r))
      (AlgSurface.contractMinusOneCurves bdg s)

  fun DelPezzoSurface (bdg : budget, fctx : 'a RingCtx.field_ctx, deg : int,
                       eqs : 'a MPoly.mpoly list) =
    AlgSurface.delPezzo bdg (fctx, deg, eqs)

  fun IsDelPezzo (bdg : budget, s : 'a srf) = AlgSurface.isDelPezzo bdg s

  fun DelPezzoLines (bdg : budget, ac : 'a AlgClosure.closure, s : 'a srf) =
    AlgSurface.delPezzoLines bdg (ac, s)

  fun ParametrizeDelPezzo (bdg : budget, s : 'a srf) = AlgSurface.parametrizeDelPezzo bdg s
  fun IsRational (bdg : budget, s : 'a srf) = AlgSurface.isRational bdg s

  fun K3Surface (bdg : budget, fctx : 'a RingCtx.field_ctx, eqs : 'a MPoly.mpoly list) =
    AlgSurface.k3Surface bdg (fctx, eqs)

  fun IsK3Surface (bdg : budget, s : 'a srf) = AlgSurface.isK3Surface bdg s
end
