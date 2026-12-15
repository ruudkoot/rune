# structure CubeDim

[Cube](../README.md) &rsaquo; Databases &rsaquo; [Structures](../structures.md) &rsaquo; **CubeDim**

|  |  |
| --- | --- |
| Signature | [`CUBE_DIM`](../sig/CUBE_DIM.md) |
| Status | required |
| Members | 43 |
| Tests | not listed |
| Source | [lib/cube/cube\_dim.sml](../../../../lib/cube/cube_dim.sml) |

## Synopsis

```sml
structure CubeDim :> CUBE_DIM
```

Multidimensional dimensions, balanced, ragged, and parent-child
hierarchies with unary rollup operators, surrogate member indexing,
intra-dimension auto-exists pruning, role-playing clones, and lib/calendar
temporal dimension builders.

## Members

What each means is on [`CUBE_DIM`](../sig/CUBE_DIM.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`dimension`](../sig/CUBE_DIM.md#type-dimension) | *a type of its own* |
| type | [`hierarchy`](../sig/CUBE_DIM.md#type-hierarchy) | *a type of its own* |
| datatype | [`hierarchy_kind`](../sig/CUBE_DIM.md#type-hierarchy_kind) | `Balanced` &#124; `Ragged` &#124; `ParentChild` |
| type | [`level_info`](../sig/CUBE_DIM.md#type-level_info) | `{depth : int, keyCol : string, memberCount : int, name : string, nameCol : string, timeRole : time_level_role, uniqueName : string}` |
| type | [`level_spec`](../sig/CUBE_DIM.md#type-level_spec) | `{hideEmpty : bool, keyCol : RelCol.any_col, name : string, nameCol : RelCol.any_col option, orderByCol : RelCol.any_col option, propCols : RelCol.any_col list, timeRole : time_level_role}` |
| type | [`member_id`](../sig/CUBE_DIM.md#type-member_id) | `int` |
| type | [`member_info`](../sig/CUBE_DIM.md#type-member_info) | `{dimName : string, hierName : string, id : int, isAll : bool, isLeaf : bool, key : member_key, levelDepth : int, levelName : string, name : string, parent : int option, properties : (string * CubeVal.cell_val) list, unaryOp : unary_op, uniqueName : string}` |
| datatype | [`member_key`](../sig/CUBE_DIM.md#type-member_key) | `KInt` &#124; `KInt64` &#124; `KReal` &#124; `KString` &#124; `KDate` &#124; `KBool` |
| datatype | [`time_level_role`](../sig/CUBE_DIM.md#type-time_level_role) | `TimeNone` &#124; `TimeYears` &#124; `TimeHalfYears` &#124; `TimeQuarters` &#124; `TimeMonths` &#124; `TimeWeeks` &#124; `TimeDays` |
| datatype | [`unary_op`](../sig/CUBE_DIM.md#type-unary_op) | `OpPlus` &#124; `OpMinus` &#124; `OpMul` &#124; `OpDiv` &#124; `OpIgnore` &#124; `OpWeight` |
| exception | [`DimError`](../sig/CUBE_DIM.md#exn-dimerror) | `of string` |
| val | [`allMember`](../sig/CUBE_DIM.md#val-allmember) | `hierarchy -> member_info option` |
| val | [`allMembers`](../sig/CUBE_DIM.md#val-allmembers) | `hierarchy -> member_info vector` |
| val | [`ancestors`](../sig/CUBE_DIM.md#val-ancestors) | `hierarchy * int -> int list` |
| val | [`asRole`](../sig/CUBE_DIM.md#val-asrole) | `string * dimension -> dimension` |
| val | [`autoExistsValid`](../sig/CUBE_DIM.md#val-autoexistsvalid) | `dimension * (string * int) list -> bool` |
| val | [`buildBalanced`](../sig/CUBE_DIM.md#val-buildbalanced) | `{allCaption : string, dimName : string, hasAll : bool, hierName : string, levels : level_spec list, table : Rel.t} -> hierarchy` |
| val | [`buildParentChild`](../sig/CUBE_DIM.md#val-buildparentchild) | `{allCaption : string, dimName : string, hasAll : bool, hierName : string, keyCol : RelCol.any_col, maxDepth : int, nameCol : RelCol.any_col option, parentCol : RelCol.any_col, propCols : RelCol.any_col list, table : Rel.t, unaryOpCol : string RelCol.col option, weightCol : Rational.t RelCol.col option} -> hierarchy` |
| val | [`buildRagged`](../sig/CUBE_DIM.md#val-buildragged) | `{allCaption : string, dimName : string, hasAll : bool, hierName : string, levels : level_spec list, table : Rel.t} -> hierarchy` |
| val | [`buildTimeDimension`](../sig/CUBE_DIM.md#val-buildtimedimension) | `{dimName : string, grains : CalendarSystem.grain list, hasAll : bool, hierName : string, locale : {amPm : string * string, eraName : CalendarSystem.system * int -> string, leapMonthPrefix : string, monthsAbbr : CalendarSystem.system -> string vector, monthsWide : CalendarSystem.system -> string vector, quartersAbbr : string vector, quartersWide : string vector, tag : string, weekdaysAbbr : string vector, weekdaysNarrow : string vector, weekdaysWide : string vector} option, range : DateRange.t, system : CalendarSystem.system} -> dimension * Rel.t` |
| val | [`children`](../sig/CUBE_DIM.md#val-children) | `hierarchy * int -> int vector` |
| val | [`defaultHierarchy`](../sig/CUBE_DIM.md#val-defaulthierarchy) | `dimension -> hierarchy` |
| val | [`defaultMember`](../sig/CUBE_DIM.md#val-defaultmember) | `hierarchy -> member_info` |
| val | [`descendants`](../sig/CUBE_DIM.md#val-descendants) | `hierarchy * int * int option -> int vector` |
| val | [`dimName`](../sig/CUBE_DIM.md#val-dimname) | `dimension -> string` |
| val | [`findHierarchy`](../sig/CUBE_DIM.md#val-findhierarchy) | `dimension * string -> hierarchy option` |
| val | [`hierKind`](../sig/CUBE_DIM.md#val-hierkind) | `hierarchy -> hierarchy_kind` |
| val | [`hierName`](../sig/CUBE_DIM.md#val-hiername) | `hierarchy -> string` |
| val | [`hierarchies`](../sig/CUBE_DIM.md#val-hierarchies) | `dimension -> hierarchy list` |
| val | [`lag`](../sig/CUBE_DIM.md#val-lag) | `hierarchy * int * int -> int option` |
| val | [`leaves`](../sig/CUBE_DIM.md#val-leaves) | `hierarchy * int -> (int * Rational.t) vector` |
| val | [`levelMembers`](../sig/CUBE_DIM.md#val-levelmembers) | `hierarchy * int -> member_info vector` |
| val | [`levels`](../sig/CUBE_DIM.md#val-levels) | `hierarchy -> level_info list` |
| val | [`makeDimension`](../sig/CUBE_DIM.md#val-makedimension) | `{hierarchies : hierarchy list, keyCol : RelCol.any_col, name : string, sourceTable : Rel.t option} -> dimension` |
| val | [`memberById`](../sig/CUBE_DIM.md#val-memberbyid) | `hierarchy * int -> member_info` |
| val | [`memberByKey`](../sig/CUBE_DIM.md#val-memberbykey) | `hierarchy * int option * member_key -> member_info option` |
| val | [`memberByUniqueName`](../sig/CUBE_DIM.md#val-memberbyuniquename) | `hierarchy * string -> member_info option` |
| val | [`memberCount`](../sig/CUBE_DIM.md#val-membercount) | `hierarchy -> int` |
| val | [`memberKeyToString`](../sig/CUBE_DIM.md#val-memberkeytostring) | `member_key -> string` |
| val | [`parallelPeriod`](../sig/CUBE_DIM.md#val-parallelperiod) | `hierarchy * int * int * int -> int option` |
| val | [`parent`](../sig/CUBE_DIM.md#val-parent) | `hierarchy * int -> int option` |
| val | [`periodsToDate`](../sig/CUBE_DIM.md#val-periodstodate) | `hierarchy * int * int -> int vector` |
| val | [`siblings`](../sig/CUBE_DIM.md#val-siblings) | `hierarchy * int -> int vector` |

---

<sub>Generated by runedoc from lib/cube/cube\_dim.sml; do not edit.</sub>
