(* Typed Magma V2.30 algebraic curve facade (`H124`: `Crv`), dispatching
   directly to `AlgCurve`.

   Implements: MAGMA_CRV where type 'a amb = 'a Scheme.ambient and type 'a crv = 'a AlgCurve.curve and type 'a map_sch = 'a SchemeMap.scheme_map *)
structure MagmaCrv :>
  MAGMA_CRV
    where type 'a amb = 'a Scheme.ambient
    and type 'a crv = 'a AlgCurve.curve
    and type 'a map_sch = 'a SchemeMap.scheme_map =
struct
  type budget = SchemeBudget.t
  type 'a amb = 'a Scheme.ambient
  type 'a crv = 'a AlgCurve.curve
  type 'a map_sch = 'a SchemeMap.scheme_map
  type 'a sing_pt = 'a AlgCurve.singular_point
  type 'a weierstrass_pt = 'a AlgCurve.weierstrass_point

  fun mapDec (f : 'b -> 'c) (d : ('b, 'p) MathError.decision) : ('c, 'p) MathError.decision =
    case d of
      MathError.Decided v => MathError.Decided (f v)
    | MathError.Undetermined u => MathError.Undetermined u

  val Curve = AlgCurve.planeCurve

  fun FunctionField (bdg : budget, c : 'a crv) = AlgCurve.functionField bdg c
  fun Degree (bdg : budget, c : 'a crv) = AlgCurve.degree bdg c
  fun Genus (bdg : budget, c : 'a crv) = AlgCurve.geometricGenus bdg c
  fun ArithmeticGenus (bdg : budget, c : 'a crv) = AlgCurve.arithmeticGenus bdg c

  fun SingularPoints (bdg : budget, factorUni, c : 'a crv) =
    AlgCurve.singularPoints bdg factorUni c

  fun Places (bdg : budget, c : 'a crv, d : int) = AlgCurve.places bdg (c, d)

  fun RiemannRochSpace (bdg : budget, c : 'a crv, d : 'a Divisor.divisor) =
    mapDec (fn rr => (#dim rr, #basis rr, #map rr))
      (AlgCurve.riemannRochSpace bdg (c, d))

  fun CanonicalMap (bdg : budget, c : 'a crv) = AlgCurve.canonicalMap bdg c
  fun CanonicalImage (bdg : budget, c : 'a crv) = AlgCurve.canonicalImage bdg c

  fun IsHyperelliptic (bdg : budget, c : 'a crv) =
    mapDec
      (fn info =>
        (#isHyperelliptic info,
         case (#weierstrassModel info, #isomorphism info) of
           (SOME w, SOME iso) => SOME (w, iso)
         | _ => NONE))
      (AlgCurve.isHyperelliptic bdg c)

  fun WeierstrassPoints (bdg : budget, c : 'a crv) = AlgCurve.weierstrassPoints bdg c

  fun AutomorphismGroup (bdg : budget, c : 'a crv) =
    mapDec
      (fn info => (#order info, #permAction info, List.map #schemeMap (#generators info)))
      (AlgCurve.automorphismGroup bdg c)

  fun IsIsomorphic (bdg : budget, c1 : 'a crv, c2 : 'a crv) =
    AlgCurve.isIsomorphic bdg (c1, c2)

  fun Parametrization (bdg : budget, c : 'a crv, basePtOpt : 'a vector option) =
    AlgCurve.parametrizeRational bdg (c, basePtOpt)

  fun RationalPoints (bdg : budget, ffCtx : 'a RingCtx.finite_field_ctx, c : 'a crv) =
    AlgCurve.rationalPoints bdg ffCtx c

  fun LPolynomial (bdg : budget, ffCtx : 'a RingCtx.finite_field_ctx, c : 'a crv) =
    AlgCurve.zetaNumerator bdg ffCtx c
end
