(* Pure-value role-based dimension security (allowed/denied member sets with
   VisualTotals vs. non-visual totals), cell read/write masks, and Perspective
   filtering.

   Area: Databases *)
signature CUBE_SECURITY =
sig
  (* ---- Types ---- *)

  (* Access control rule for one dimension hierarchy. *)
  type hierarchy_grant = {
    dimName : string,                   (* Dimension role name. *)
    hierName : string,                  (* Hierarchy name (empty matches default hierarchy). *)
    allowedMembers : string list option, (* `SOME muns` restricts visibility to `muns` and ancestors/descendants; `NONE` allows all. *)
    deniedMembers : string list,        (* Explicitly denied member unique names. *)
    visualTotals : bool,                (* `true`: parent rollups sum only allowed children; `false`: show unrestricted database totals. *)
    defaultMember : string option       (* Optional override for the hierarchy's default member under this role. *)
  }

  (* Cell-level MDX predicate guard for reading or writing specific coordinates. *)
  type cell_grant = {
    readExpr : MdxAst.expr option,      (* MDX boolean predicate authorizing cell reads (`NONE` = allow all). *)
    writeExpr : MdxAst.expr option      (* MDX boolean predicate authorizing `UPDATE CUBE` writes (`NONE` = deny all unless `writebackAllowed`). *)
  }

  (* Immutable role specification passed to `Cube.withRole` or `CubeXmla.handle`. *)
  type role = {
    name : string,                      (* Role name. *)
    allowedCubes : string list option,  (* `NONE` allows all cubes; `SOME names` restricts visible cubes. *)
    allowedMeasures : string list option, (* `NONE` allows all visible measures; `SOME names` restricts measures. *)
    deniedMeasures : string list,       (* Explicitly denied measure names. *)
    hierarchyGrants : hierarchy_grant list, (* Per-hierarchy member grants and `VisualTotals` settings. *)
    cellGrant : cell_grant,             (* Cell-level read/write predicates. *)
    drillthroughAllowed : bool,         (* Whether `DRILLTHROUGH` is permitted for this role. *)
    writebackAllowed : bool             (* Whether `UPDATE CUBE` writeback is permitted for this role. *)
  }

  (* ---- Constructors & Enforcement Helpers ---- *)

  (* Unrestricted administrative role allowing all cubes, measures, members, drill-through, and writeback. *)
  val allowAll : role

  (* Read-only unrestricted role permitting queries and drill-through but denying `UPDATE CUBE` writeback. *)
  val readOnlyAll : role

  (* `canAccessCube (r, cubeName)` is `true` iff `r` permits reading `cubeName`. *)
  val canAccessCube : role * string -> bool

  (* `canAccessMeasure (r, measureName)` is `true` iff `r` permits accessing `measureName`. *)
  val canAccessMeasure : role * string -> bool

  (* `grantForHierarchy (r, dimName, hierName)` returns the matching `hierarchy_grant`, if any. *)
  val grantForHierarchy : role * string * string -> hierarchy_grant option

  (* `isMemberAllowed (r, h, id)` checks whether surrogate member `id` in `h` is visible under role `r`. *)
  val isMemberAllowed : role * CubeDim.hierarchy * CubeDim.member_id -> bool

  (* `visibleMembers (r, h, ids)` filters surrogate member ids `ids` to those authorized by role `r`. *)
  val visibleMembers : role * CubeDim.hierarchy * CubeDim.member_id vector -> CubeDim.member_id vector

  (* `applyPerspective (persp, schema)` projects `schema` onto named perspective `persp`. *)
  val applyPerspective : CubeSchema.perspective_def * CubeSchema.cube_def -> CubeSchema.cube_def
end
