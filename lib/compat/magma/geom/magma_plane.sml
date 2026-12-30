(* Typed Magma V2.30 finite projective and affine plane facade (`H154`:
   `PlaneProj`, `PlaneAff`), dispatching directly to `FinitePlane`.

   Implements: MAGMA_PLANE *)
structure MagmaPlane :> MAGMA_PLANE =
struct
  val FiniteProjectivePlane = FinitePlane.projective
  val FiniteAffinePlane = FinitePlane.affine
  val ProjectivePlaneOverField = FinitePlane.projectiveOverField
  val AffinePlaneOverField = FinitePlane.affineOverField
  val TranslationPlane = FinitePlane.translationPlane
  val HughesPlane = FinitePlane.hughesPlane
  val HallPlane = FinitePlane.hallPlane
  val ProjectiveEmbedding = FinitePlane.projectiveClosure
  val AffineRestriction = FinitePlane.affineRestriction
  val Dual = FinitePlane.dual

  val Order = FinitePlane.order
  val NumberOfPoints = FinitePlane.numPoints
  val NumberOfLines = FinitePlane.numLines
  val Support = FinitePlane.linePoints
  val Pencil = FinitePlane.pointLines
  val Line = FinitePlane.lineThrough
  val Meet = FinitePlane.intersectionPoint
  val IsParallel = FinitePlane.areParallel
  val IncidenceMatrix = FinitePlane.incidenceMatrix
  val IsDesarguesian = FinitePlane.isDesarguesian
  val BaerSubplane = FinitePlane.baerSubplane
  val IsArc = FinitePlane.isArc
  val IsOval = FinitePlane.isOval
  val IsHyperoval = FinitePlane.isHyperoval
  val IsUnital = FinitePlane.isUnital
  val CentralCollineations = FinitePlane.centralCollineations
  val CollineationGroup = FinitePlane.collineationGroup

  fun IsIsomorphic (p1 : FinitePlane.t, p2 : FinitePlane.t) : bool * Perm.t option =
    case FinitePlane.isIsomorphic (p1, p2) of
      SOME perm => (true, SOME perm)
    | NONE => (false, NONE)
end
