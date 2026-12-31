(* Shallow vendor-isolated Google OR-Tools v10.0 utility compatibility facade
   delegating strictly to `FdDomain`, `PiecewiseLinear`, and `AffineRelation`.

   Implements: ORTOOLS_UTIL *)
structure OrToolsUtil :> ORTOOLS_UTIL =
struct
  type domain = FdDomain.t
  type pwl = PiecewiseLinear.t
  type affine_relation = AffineRelation.t

  val domainFromValues = FdDomain.fromList
  val domainFromFlatIntervals = FdDomain.fromFlatIntervals
  val domainFlattenedIntervals = FdDomain.toFlatIntervals
  val domainUnion = FdDomain.union
  val domainIntersection = FdDomain.inter
  val domainComplement = FdDomain.complement
  val domainInverseMul = FdDomain.inverseMul

  val pwlFromPoints = PiecewiseLinear.fromPoints
  val pwlValue = PiecewiseLinear.eval
  val pwlAdd = PiecewiseLinear.add

  val affineEmpty = AffineRelation.empty
  val affineTryAdd = AffineRelation.tryAdd
  val affineGet = AffineRelation.get
end
