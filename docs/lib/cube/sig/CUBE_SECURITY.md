# signature CUBE_SECURITY

[Cube](../README.md) &rsaquo; Databases &rsaquo; **CUBE_SECURITY**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 11 of 11 entries documented |
| Tests | not listed |
| Source | [lib/cube/cube\_security\_sig.sml](../../../../lib/cube/cube_security_sig.sml) |

## Synopsis

```sml
signature CUBE_SECURITY
structure CubeSecurity :> CUBE_SECURITY
```

| Implementation |  | Source |
| --- | --- | --- |
| [`CubeSecurity`](../str/CubeSecurity.md) | Pure-value role-based dimension security, cell read/write masks, and Perspective schema projection. | [lib/cube/cube\_security.sml](../../../../lib/cube/cube_security.sml) |

Pure-value role-based dimension security (allowed/denied member sets with
VisualTotals vs. non-visual totals), cell read/write masks, and Perspective
filtering.

## Contents

[Types](#types) &middot;
[Constructors &amp; Enforcement Helpers](#constructors--enforcement-helpers)

## Interface

<pre>
signature CUBE_SECURITY =
sig
  type <a href="#type-hierarchy_grant">hierarchy_grant</a> = {
    <a href="#fld-hierarchy_grant.dimname">dimName</a> : string,
    <a href="#fld-hierarchy_grant.hiername">hierName</a> : string,
    <a href="#fld-hierarchy_grant.allowedmembers">allowedMembers</a> : string list option,
    <a href="#fld-hierarchy_grant.deniedmembers">deniedMembers</a> : string list,
    <a href="#fld-hierarchy_grant.visualtotals">visualTotals</a> : bool,
    <a href="#fld-hierarchy_grant.defaultmember">defaultMember</a> : string option
  }
  type <a href="#type-cell_grant">cell_grant</a> = {
    <a href="#fld-cell_grant.readexpr">readExpr</a> : MdxAst.expr option,
    <a href="#fld-cell_grant.writeexpr">writeExpr</a> : MdxAst.expr option
  }
  type <a href="#type-role">role</a> = {
    <a href="#fld-role.name">name</a> : string,
    <a href="#fld-role.allowedcubes">allowedCubes</a> : string list option,
    <a href="#fld-role.allowedmeasures">allowedMeasures</a> : string list option,
    <a href="#fld-role.deniedmeasures">deniedMeasures</a> : string list,
    <a href="#fld-role.hierarchygrants">hierarchyGrants</a> : hierarchy_grant list,
    <a href="#fld-role.cellgrant">cellGrant</a> : cell_grant,
    <a href="#fld-role.drillthroughallowed">drillthroughAllowed</a> : bool,
    <a href="#fld-role.writebackallowed">writebackAllowed</a> : bool
  }
  val <a href="#val-allowall">allowAll</a> : role
  val <a href="#val-readonlyall">readOnlyAll</a> : role
  val <a href="#val-canaccesscube">canAccessCube</a> : role * string -&gt; bool
  val <a href="#val-canaccessmeasure">canAccessMeasure</a> : role * string -&gt; bool
  val <a href="#val-grantforhierarchy">grantForHierarchy</a> : role * string * string -&gt; hierarchy_grant option
  val <a href="#val-ismemberallowed">isMemberAllowed</a> : role * CubeDim.hierarchy * CubeDim.member_id -&gt; bool
  val <a href="#val-visiblemembers">visibleMembers</a> : role * CubeDim.hierarchy * CubeDim.member_id vector -&gt; CubeDim.member_id vector
  val <a href="#val-applyperspective">applyPerspective</a> : CubeSchema.perspective_def * CubeSchema.cube_def -&gt; CubeSchema.cube_def
end
</pre>

## Types

### <a name="type-hierarchy_grant"></a>`hierarchy_grant`

```sml
type hierarchy_grant = {
  dimName : string,
  hierName : string,
  allowedMembers : string list option,
  deniedMembers : string list,
  visualTotals : bool,
  defaultMember : string option
}
```

Access control rule for one dimension hierarchy.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hierarchy_grant.dimname"></a>`dimName` | `string` | Dimension role name. |
| <a name="fld-hierarchy_grant.hiername"></a>`hierName` | `string` | Hierarchy name (empty matches default hierarchy). |
| <a name="fld-hierarchy_grant.allowedmembers"></a>`allowedMembers` | `string list option` | `SOME muns` restricts visibility to `muns` and ancestors/descendants; `NONE` allows all. |
| <a name="fld-hierarchy_grant.deniedmembers"></a>`deniedMembers` | `string list` | Explicitly denied member unique names. |
| <a name="fld-hierarchy_grant.visualtotals"></a>`visualTotals` | `bool` | `true`: parent rollups sum only allowed children; `false`: show unrestricted database totals. |
| <a name="fld-hierarchy_grant.defaultmember"></a>`defaultMember` | `string option` | Optional override for the hierarchy's default member under this role. |

### <a name="type-cell_grant"></a>`cell_grant`

```sml
type cell_grant = {
  readExpr : MdxAst.expr option,
  writeExpr : MdxAst.expr option
}
```

Cell-level MDX predicate guard for reading or writing specific coordinates.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cell_grant.readexpr"></a>`readExpr` | `MdxAst.expr option` | MDX boolean predicate authorizing cell reads (`NONE` \= allow all). |
| <a name="fld-cell_grant.writeexpr"></a>`writeExpr` | `MdxAst.expr option` | MDX boolean predicate authorizing `UPDATE CUBE` writes (`NONE` \= deny all unless `writebackAllowed`). |

### <a name="type-role"></a>`role`

```sml
type role = {
  name : string,
  allowedCubes : string list option,
  allowedMeasures : string list option,
  deniedMeasures : string list,
  hierarchyGrants : hierarchy_grant list,
  cellGrant : cell_grant,
  drillthroughAllowed : bool,
  writebackAllowed : bool
}
```

Immutable role specification passed to [`Cube.withRole`](../sig/CUBE.md#val-withrole) or `CubeXmla.handle`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-role.name"></a>`name` | `string` | Role name. |
| <a name="fld-role.allowedcubes"></a>`allowedCubes` | `string list option` | `NONE` allows all cubes; `SOME names` restricts visible cubes. |
| <a name="fld-role.allowedmeasures"></a>`allowedMeasures` | `string list option` | `NONE` allows all visible measures; `SOME names` restricts measures. |
| <a name="fld-role.deniedmeasures"></a>`deniedMeasures` | `string list` | Explicitly denied measure names. |
| <a name="fld-role.hierarchygrants"></a>`hierarchyGrants` | `hierarchy_grant list` | Per-hierarchy member grants and `VisualTotals` settings. |
| <a name="fld-role.cellgrant"></a>`cellGrant` | `cell_grant` | Cell-level read/write predicates. |
| <a name="fld-role.drillthroughallowed"></a>`drillthroughAllowed` | `bool` | Whether `DRILLTHROUGH` is permitted for this role. |
| <a name="fld-role.writebackallowed"></a>`writebackAllowed` | `bool` | Whether `UPDATE CUBE` writeback is permitted for this role. |

## Constructors &amp; Enforcement Helpers

### <a name="val-allowall"></a>`allowAll`

```sml
val allowAll : role
```

Unrestricted administrative role allowing all cubes, measures, members, drill-through, and writeback.

### <a name="val-readonlyall"></a>`readOnlyAll`

```sml
val readOnlyAll : role
```

Read-only unrestricted role permitting queries and drill-through but denying `UPDATE CUBE` writeback.

### <a name="val-canaccesscube"></a>`canAccessCube`

```sml
val canAccessCube : role * string -> bool
```

`canAccessCube (r, cubeName)` is `true` iff `r` permits reading `cubeName`.

### <a name="val-canaccessmeasure"></a>`canAccessMeasure`

```sml
val canAccessMeasure : role * string -> bool
```

`canAccessMeasure (r, measureName)` is `true` iff `r` permits accessing `measureName`.

### <a name="val-grantforhierarchy"></a>`grantForHierarchy`

```sml
val grantForHierarchy : role * string * string -> hierarchy_grant option
```

`grantForHierarchy (r, dimName, hierName)` returns the matching [`hierarchy_grant`](#type-hierarchy_grant), if any.

### <a name="val-ismemberallowed"></a>`isMemberAllowed`

```sml
val isMemberAllowed : role * CubeDim.hierarchy * CubeDim.member_id -> bool
```

`isMemberAllowed (r, h, id)` checks whether surrogate member `id` in `h` is visible under role `r`.

### <a name="val-visiblemembers"></a>`visibleMembers`

```sml
val visibleMembers : role * CubeDim.hierarchy * CubeDim.member_id vector -> CubeDim.member_id vector
```

`visibleMembers (r, h, ids)` filters surrogate member ids `ids` to those authorized by role `r`.

### <a name="val-applyperspective"></a>`applyPerspective`

```sml
val applyPerspective : CubeSchema.perspective_def * CubeSchema.cube_def -> CubeSchema.cube_def
```

`applyPerspective (persp, schema)` projects `schema` onto named perspective `persp`.

---

<sub>Generated by runedoc from lib/cube/cube\_security\_sig.sml; do not edit.</sub>
