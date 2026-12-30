(* Typed Magma V2.30 Buekenhout-Tits incidence and coset geometry facade
   (`H155`: `IncGeom`, `CosetGeom`), dispatching directly to `IncidenceGeom`.

   Implements: MAGMA_INC_GEOM *)
structure MagmaIncGeom :> MAGMA_INC_GEOM =
struct
  val IncidenceGeometry = IncidenceGeom.fromIncidence
  val CosetGeometry = IncidenceGeom.fromCosets
  val PointLineGeometry = IncidenceGeom.fromPointLineBlocks
  val Residue = IncidenceGeom.residue
  val Truncation = IncidenceGeom.truncation

  val Rank = IncidenceGeom.rank
  val NumberOfElements = IncidenceGeom.numElements
  val Type = IncidenceGeom.typeOf
  val Elements = IncidenceGeom.elementsOfType
  val IsIncident = IncidenceGeom.isIncident
  val IncidenceMatrix = IncidenceGeom.incidenceMatrix
  val IsFlag = IncidenceGeom.isFlag
  val IsChamber = IncidenceGeom.isChamber
  val Chambers = IncidenceGeom.chambers
  val IsThin = IncidenceGeom.isThin
  val IsFirm = IncidenceGeom.isFirm
  val IsThick = IncidenceGeom.isThick
  val IsConnected = IncidenceGeom.isConnected
  val IsResiduallyConnected = IncidenceGeom.isResiduallyConnected
  val IsFlagTransitive = IncidenceGeom.isFlagTransitive
  val Diagram = IncidenceGeom.diagram
  val AutomorphismGroup = IncidenceGeom.automorphismGroup
  val CorrelationGroup = IncidenceGeom.correlationGroup

  fun IsIsomorphic (g1 : IncidenceGeom.t, g2 : IncidenceGeom.t) : bool * Perm.t option =
    case IncidenceGeom.isIsomorphic (g1, g2) of
      SOME perm => (true, SOME perm)
    | NONE => (false, NONE)
end
