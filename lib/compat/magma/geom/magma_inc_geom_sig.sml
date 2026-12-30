(* Typed Magma V2.30 Buekenhout-Tits incidence and coset geometry facade
   (`H155`: `IncGeom`, `CosetGeom`), wrapping `IncidenceGeom`.

   Area: Mathematics

   Equivalents: Magma V2.30 Handbook Chapter H155 (`Incidence Geometry`). *)
signature MAGMA_INC_GEOM =
sig
  (* ---- Construction ---- *)

  (* `IncidenceGeometry args` builds an incidence geometry from types and symmetric incidence pairs.

     Equivalents: Magma V2.30 H155 `IncidenceGeometry`. *)
  val IncidenceGeometry :
      {numTypes : int, typeOf : IncidenceGeom.elem_type vector,
       incidences : (IncidenceGeom.element * IncidenceGeom.element) list}
      -> IncidenceGeom.t

  (* `CosetGeometry args` builds the Tits coset geometry `Gamma(G; (G_i))` from permutation generators.

     Equivalents: Magma V2.30 H155 `CosetGeometry`. *)
  val CosetGeometry : {groupGens : Perm.t list, parabolicGens : Perm.t list list} -> IncidenceGeom.t

  (* `PointLineGeometry (numPts, blocks)` builds a rank-2 point-line incidence geometry.

     Equivalents: Magma V2.30 H155 `IncidenceGeometry`. *)
  val PointLineGeometry : int * int list list -> IncidenceGeom.t

  (* `Residue (g, fl)` computes the residue geometry `Gamma_fl`.

     Equivalents: Magma V2.30 H155 `Residue`. *)
  val Residue : IncidenceGeom.t * IncidenceGeom.flag -> IncidenceGeom.t

  (* `Truncation (g, keepTypes)` restricts `g` to elements of types `keepTypes`.

     Equivalents: Magma V2.30 H155 `Truncation`. *)
  val Truncation : IncidenceGeom.t * IncidenceGeom.elem_type list -> IncidenceGeom.t

  (* ---- Inspection, flags, diagrams, and automorphisms ---- *)

  (* `Rank g` returns the rank `|I|` of `g`.

     Equivalents: Magma V2.30 H155 `Rank`. *)
  val Rank : IncidenceGeom.t -> int

  (* `NumberOfElements g` returns the total element count of `g`.

     Equivalents: Magma V2.30 H155 `NumberOfElements`. *)
  val NumberOfElements : IncidenceGeom.t -> int

  (* `Type (g, e)` returns the 1-based type of element `e`.

     Equivalents: Magma V2.30 H155 `Type`. *)
  val Type : IncidenceGeom.t * IncidenceGeom.element -> IncidenceGeom.elem_type

  (* `Elements (g, ty)` returns all elements of type `ty`.

     Equivalents: Magma V2.30 H155 `Elements`. *)
  val Elements : IncidenceGeom.t * IncidenceGeom.elem_type -> IncidenceGeom.element list

  (* `IsIncident (g, e1, e2)` tests incidence between `e1` and `e2`.

     Equivalents: Magma V2.30 H155 `IsIncident`. *)
  val IsIncident : IncidenceGeom.t * IncidenceGeom.element * IncidenceGeom.element -> bool

  (* `IncidenceMatrix (g, ty1, ty2)` returns the 0-1 incidence matrix between types `ty1` and `ty2`.

     Equivalents: Magma V2.30 H155 `IncidenceMatrix`. *)
  val IncidenceMatrix :
      IncidenceGeom.t * IncidenceGeom.elem_type * IncidenceGeom.elem_type -> IntMat.t

  (* `IsFlag (g, elems)` tests whether `elems` is a valid flag of `g`.

     Equivalents: Magma V2.30 H155 `IsFlag`. *)
  val IsFlag : IncidenceGeom.t * IncidenceGeom.element list -> bool

  (* `IsChamber (g, elems)` tests whether `elems` is a chamber (maximal flag) of `g`.

     Equivalents: Magma V2.30 H155 `IsChamber`. *)
  val IsChamber : IncidenceGeom.t * IncidenceGeom.element list -> bool

  (* `Chambers g` enumerates all chambers of `g`.

     Equivalents: Magma V2.30 H155 `Chambers`. *)
  val Chambers : IncidenceGeom.t -> IncidenceGeom.flag list

  (* `IsThin g` tests thinness of `g`.

     Equivalents: Magma V2.30 H155 `IsThin`. *)
  val IsThin : IncidenceGeom.t -> bool

  (* `IsFirm g` tests firmness of `g`.

     Equivalents: Magma V2.30 H155 `IsFirm`. *)
  val IsFirm : IncidenceGeom.t -> bool

  (* `IsThick g` tests thickness of `g`.

     Equivalents: Magma V2.30 H155 `IsThick`. *)
  val IsThick : IncidenceGeom.t -> bool

  (* `IsConnected g` tests connectivity of `g`.

     Equivalents: Magma V2.30 H155 `IsConnected`. *)
  val IsConnected : IncidenceGeom.t -> bool

  (* `IsResiduallyConnected g` tests residual connectivity of `g`.

     Equivalents: Magma V2.30 H155 `IsResiduallyConnected`. *)
  val IsResiduallyConnected : IncidenceGeom.t -> bool

  (* `IsFlagTransitive g` tests flag transitivity of `g`.

     Equivalents: Magma V2.30 H155 `IsFlagTransitive`. *)
  val IsFlagTransitive : IncidenceGeom.t -> bool

  (* `Diagram g` computes the Buekenhout diagram of `g`.

     Equivalents: Magma V2.30 H155 `Diagram`. *)
  val Diagram : IncidenceGeom.t -> IncidenceGeom.diagram

  (* `AutomorphismGroup g` computes the type-preserving automorphism group of `g`.

     Equivalents: Magma V2.30 H155 `AutomorphismGroup`. *)
  val AutomorphismGroup : IncidenceGeom.t -> IncidenceGeom.aut_group

  (* `CorrelationGroup g` computes the full correlation group of `g`.

     Equivalents: Magma V2.30 H155 `CorrelationGroup`. *)
  val CorrelationGroup : IncidenceGeom.t -> IncidenceGeom.aut_group

  (* `IsIsomorphic (g1, g2)` returns `(true, SOME perm)` if `g1` and `g2` are isomorphic, else `(false, NONE)`.

     Equivalents: Magma V2.30 H155 `IsIsomorphic`. *)
  val IsIsomorphic : IncidenceGeom.t * IncidenceGeom.t -> bool * Perm.t option
end
