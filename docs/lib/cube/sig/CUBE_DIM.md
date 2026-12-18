# signature CUBE_DIM

[Cube](../README.md) &rsaquo; Databases &rsaquo; **CUBE_DIM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 43 of 43 entries documented |
| Tests | not listed |
| Source | [lib/cube/cube\_dim\_sig.sml](../../../../lib/cube/cube_dim_sig.sml) |

## Synopsis

```sml
signature CUBE_DIM
structure CubeDim :> CUBE_DIM
```

| Implementation |  | Source |
| --- | --- | --- |
| [`CubeDim`](../str/CubeDim.md) | Multidimensional dimensions, balanced, ragged, and parent-child hierarchies with unary rollup operators, surrogate member indexing, intra-dimension auto-exists pruning, role-playing clones, and lib/calendar temporal dimension builders. | [lib/cube/cube\_dim.sml](../../../../lib/cube/cube_dim.sml) |

Multidimensional dimensions, balanced/ragged/parent-child hierarchies with
unary rollup operators, surrogate member indexing, intra-dimension
auto-exists pruning, role-playing clones, and `lib/calendar` temporal
dimension builders (Gregorian, ISO-week, corporate fiscal, and retail 4-4-5).

## Contents

[Types &amp; Exceptions](#types--exceptions) &middot;
[Hierarchy &amp; Dimension Construction](#hierarchy--dimension-construction) &middot;
[Hierarchy &amp; Member Navigation](#hierarchy--member-navigation)

## Interface

<pre>
signature CUBE_DIM =
sig
  type <a href="#type-member_id">member_id</a> = int
  datatype <a href="#type-member_key">member_key</a> =
      <a href="#con-kint">KInt</a> of int
    | <a href="#con-kint64">KInt64</a> of Int64.int
    | <a href="#con-kreal">KReal</a> of real
    | <a href="#con-kstring">KString</a> of string
    | <a href="#con-kdate">KDate</a> of CivilDate.t
    | <a href="#con-kbool">KBool</a> of bool
  datatype <a href="#type-unary_op">unary_op</a> =
      <a href="#con-opplus">OpPlus</a>
    | <a href="#con-opminus">OpMinus</a>
    | <a href="#con-opmul">OpMul</a>
    | <a href="#con-opdiv">OpDiv</a>
    | <a href="#con-opignore">OpIgnore</a>
    | <a href="#con-opweight">OpWeight</a> of Rational.t
  datatype <a href="#type-hierarchy_kind">hierarchy_kind</a> =
      <a href="#con-balanced">Balanced</a>
    | <a href="#con-ragged">Ragged</a>
    | <a href="#con-parentchild">ParentChild</a>
  datatype <a href="#type-time_level_role">time_level_role</a> =
      <a href="#con-timenone">TimeNone</a>
    | <a href="#con-timeyears">TimeYears</a>
    | <a href="#con-timehalfyears">TimeHalfYears</a>
    | <a href="#con-timequarters">TimeQuarters</a>
    | <a href="#con-timemonths">TimeMonths</a>
    | <a href="#con-timeweeks">TimeWeeks</a>
    | <a href="#con-timedays">TimeDays</a>
  type <a href="#type-member_info">member_info</a> = {
    <a href="#fld-member_info.id">id</a> : member_id,
    <a href="#fld-member_info.dimname">dimName</a> : string,
    <a href="#fld-member_info.hiername">hierName</a> : string,
    <a href="#fld-member_info.levelname">levelName</a> : string,
    <a href="#fld-member_info.leveldepth">levelDepth</a> : int,
    <a href="#fld-member_info.name">name</a> : string,
    <a href="#fld-member_info.uniquename">uniqueName</a> : string,
    <a href="#fld-member_info.key">key</a> : member_key,
    <a href="#fld-member_info.parent">parent</a> : member_id option,
    <a href="#fld-member_info.unaryop">unaryOp</a> : unary_op,
    <a href="#fld-member_info.isall">isAll</a> : bool,
    <a href="#fld-member_info.isleaf">isLeaf</a> : bool,
    <a href="#fld-member_info.properties">properties</a> : (string * CubeVal.cell_val) list
  }
  type <a href="#type-level_info">level_info</a> = {
    <a href="#fld-level_info.name">name</a> : string,
    <a href="#fld-level_info.uniquename">uniqueName</a> : string,
    <a href="#fld-level_info.depth">depth</a> : int,
    <a href="#fld-level_info.timerole">timeRole</a> : time_level_role,
    <a href="#fld-level_info.keycol">keyCol</a> : string,
    <a href="#fld-level_info.namecol">nameCol</a> : string,
    <a href="#fld-level_info.membercount">memberCount</a> : int
  }
  type <a href="#type-hierarchy">hierarchy</a>
  type <a href="#type-dimension">dimension</a>
  type <a href="#type-level_spec">level_spec</a> = {
    <a href="#fld-level_spec.name">name</a> : string,
    <a href="#fld-level_spec.keycol">keyCol</a> : RelCol.any_col,
    <a href="#fld-level_spec.namecol">nameCol</a> : RelCol.any_col option,
    <a href="#fld-level_spec.orderbycol">orderByCol</a> : RelCol.any_col option,
    <a href="#fld-level_spec.propcols">propCols</a> : RelCol.any_col list,
    <a href="#fld-level_spec.timerole">timeRole</a> : time_level_role,
    <a href="#fld-level_spec.hideempty">hideEmpty</a> : bool
  }
  exception <a href="#exn-dimerror">DimError</a> of string
  val <a href="#val-buildbalanced">buildBalanced</a> : {
    <a href="#fld-buildbalanced.dimname">dimName</a> : string,
    <a href="#fld-buildbalanced.hiername">hierName</a> : string,
    <a href="#fld-buildbalanced.hasall">hasAll</a> : bool,
    <a href="#fld-buildbalanced.allcaption">allCaption</a> : string,
    <a href="#fld-buildbalanced.levels">levels</a> : level_spec list,
    <a href="#fld-buildbalanced.table">table</a> : Rel.t
  } -&gt; hierarchy
  val <a href="#val-buildragged">buildRagged</a> : {
    <a href="#fld-buildragged.dimname">dimName</a> : string,
    <a href="#fld-buildragged.hiername">hierName</a> : string,
    <a href="#fld-buildragged.hasall">hasAll</a> : bool,
    <a href="#fld-buildragged.allcaption">allCaption</a> : string,
    <a href="#fld-buildragged.levels">levels</a> : level_spec list,
    <a href="#fld-buildragged.table">table</a> : Rel.t
  } -&gt; hierarchy
  val <a href="#val-buildparentchild">buildParentChild</a> : {
    <a href="#fld-buildparentchild.dimname">dimName</a> : string,
    <a href="#fld-buildparentchild.hiername">hierName</a> : string,
    <a href="#fld-buildparentchild.hasall">hasAll</a> : bool,
    <a href="#fld-buildparentchild.allcaption">allCaption</a> : string,
    <a href="#fld-buildparentchild.keycol">keyCol</a> : RelCol.any_col,
    <a href="#fld-buildparentchild.parentcol">parentCol</a> : RelCol.any_col,
    <a href="#fld-buildparentchild.namecol">nameCol</a> : RelCol.any_col option,
    <a href="#fld-buildparentchild.unaryopcol">unaryOpCol</a> : string RelCol.col option,
    <a href="#fld-buildparentchild.weightcol">weightCol</a> : Rational.t RelCol.col option,
    <a href="#fld-buildparentchild.propcols">propCols</a> : RelCol.any_col list,
    <a href="#fld-buildparentchild.maxdepth">maxDepth</a> : int,
    <a href="#fld-buildparentchild.table">table</a> : Rel.t
  } -&gt; hierarchy
  val <a href="#val-buildtimedimension">buildTimeDimension</a> : {
    <a href="#fld-buildtimedimension.dimname">dimName</a> : string,
    <a href="#fld-buildtimedimension.hiername">hierName</a> : string,
    <a href="#fld-buildtimedimension.system">system</a> : CalendarSystem.system,
    <a href="#fld-buildtimedimension.grains">grains</a> : CalendarSystem.grain list,
    <a href="#fld-buildtimedimension.range">range</a> : DateRange.t,
    <a href="#fld-buildtimedimension.locale">locale</a> : CalendarFormat.locale option,
    <a href="#fld-buildtimedimension.hasall">hasAll</a> : bool
  } -&gt; dimension * Rel.t
  val <a href="#val-makedimension">makeDimension</a> : {
    <a href="#fld-makedimension.name">name</a> : string,
    <a href="#fld-makedimension.keycol">keyCol</a> : RelCol.any_col,
    <a href="#fld-makedimension.hierarchies">hierarchies</a> : hierarchy list,
    <a href="#fld-makedimension.sourcetable">sourceTable</a> : Rel.t option
  } -&gt; dimension
  val <a href="#val-asrole">asRole</a> : string * dimension -&gt; dimension
  val <a href="#val-dimname">dimName</a> : dimension -&gt; string
  val <a href="#val-hierarchies">hierarchies</a> : dimension -&gt; hierarchy list
  val <a href="#val-defaulthierarchy">defaultHierarchy</a> : dimension -&gt; hierarchy
  val <a href="#val-findhierarchy">findHierarchy</a> : dimension * string -&gt; hierarchy option
  val <a href="#val-hiername">hierName</a> : hierarchy -&gt; string
  val <a href="#val-hierkind">hierKind</a> : hierarchy -&gt; hierarchy_kind
  val <a href="#val-levels">levels</a> : hierarchy -&gt; level_info list
  val <a href="#val-membercount">memberCount</a> : hierarchy -&gt; int
  val <a href="#val-defaultmember">defaultMember</a> : hierarchy -&gt; member_info
  val <a href="#val-allmember">allMember</a> : hierarchy -&gt; member_info option
  val <a href="#val-memberbyid">memberById</a> : hierarchy * member_id -&gt; member_info
  val <a href="#val-memberbyuniquename">memberByUniqueName</a> : hierarchy * string -&gt; member_info option
  val <a href="#val-memberbykey">memberByKey</a> : hierarchy * int option * member_key -&gt; member_info option
  val <a href="#val-levelmembers">levelMembers</a> : hierarchy * int -&gt; member_info vector
  val <a href="#val-allmembers">allMembers</a> : hierarchy -&gt; member_info vector
  val <a href="#val-children">children</a> : hierarchy * member_id -&gt; member_id vector
  val <a href="#val-parent">parent</a> : hierarchy * member_id -&gt; member_id option
  val <a href="#val-ancestors">ancestors</a> : hierarchy * member_id -&gt; member_id list
  val <a href="#val-descendants">descendants</a> : hierarchy * member_id * int option -&gt; member_id vector
  val <a href="#val-leaves">leaves</a> : hierarchy * member_id -&gt; (member_id * Rational.t) vector
  val <a href="#val-siblings">siblings</a> : hierarchy * member_id -&gt; member_id vector
  val <a href="#val-lag">lag</a> : hierarchy * member_id * int -&gt; member_id option
  val <a href="#val-parallelperiod">parallelPeriod</a> : hierarchy * int * int * member_id -&gt; member_id option
  val <a href="#val-periodstodate">periodsToDate</a> : hierarchy * int * member_id -&gt; member_id vector
  val <a href="#val-autoexistsvalid">autoExistsValid</a> : dimension * (string * member_id) list -&gt; bool
  val <a href="#val-memberkeytostring">memberKeyToString</a> : member_key -&gt; string
end
</pre>

## Types &amp; Exceptions

### <a name="type-member_id"></a>`member_id`

```sml
type member_id = int
```

Dense surrogate integer identifier for a member within one hierarchy.

### <a name="type-member_key"></a>`member_key`

```sml
datatype member_key =
    KInt of int
  | KInt64 of Int64.int
  | KReal of real
  | KString of string
  | KDate of CivilDate.t
  | KBool of bool
```

Typed natural business key attached to a dimension member (`&[key]` lookup).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-kint"></a>`KInt` | `int` | Integer key. |
| <a name="con-kint64"></a>`KInt64` | `Int64.int` | 64-bit integer key. |
| <a name="con-kreal"></a>`KReal` | `real` | Floating-point key (ordered via `OrdHash.realTotal`). |
| <a name="con-kstring"></a>`KString` | `string` | Text key. |
| <a name="con-kdate"></a>`KDate` | `CivilDate.t` | Civil date key. |
| <a name="con-kbool"></a>`KBool` | `bool` | Boolean key. |

### <a name="type-unary_op"></a>`unary_op`

```sml
datatype unary_op =
    OpPlus
  | OpMinus
  | OpMul
  | OpDiv
  | OpIgnore
  | OpWeight of Rational.t
```

Unary rollup operator for parent-child financial/accounting hierarchies (Chart of Accounts P&amp;L).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-opplus"></a>`OpPlus` |  | `+`: add child value into parent total. |
| <a name="con-opminus"></a>`OpMinus` |  | `-`: subtract child value from parent total. |
| <a name="con-opmul"></a>`OpMul` |  | `*`: multiply into parent rollup (custom rollup). |
| <a name="con-opdiv"></a>`OpDiv` |  | `/`: divide into parent rollup (custom rollup). |
| <a name="con-opignore"></a>`OpIgnore` |  | `~`: exclude child from parent rollup. |
| <a name="con-opweight"></a>`OpWeight` | `Rational.t` | Exact custom rational rollup weight. |

### <a name="type-hierarchy_kind"></a>`hierarchy_kind`

```sml
datatype hierarchy_kind =
    Balanced
  | Ragged
  | ParentChild
```

Structural shape of a hierarchy.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-balanced"></a>`Balanced` |  | Every leaf sits at the bottom level with identical depth. |
| <a name="con-ragged"></a>`Ragged` |  | Skip-level or variable-depth leaves (`hideMemberIf` empty/parent-name). |
| <a name="con-parentchild"></a>`ParentChild` |  | Self-referencing `(memberKey, parentKey, unaryOp)` closure. |

### <a name="type-time_level_role"></a>`time_level_role`

```sml
datatype time_level_role =
    TimeNone
  | TimeYears
  | TimeHalfYears
  | TimeQuarters
  | TimeMonths
  | TimeWeeks
  | TimeDays
```

Semantic temporal role attached to levels generated by [`buildTimeDimension`](#val-buildtimedimension).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-timenone"></a>`TimeNone` |  | Non-temporal level. |
| <a name="con-timeyears"></a>`TimeYears` |  | Calendar or fiscal year level (powers `YTD`). |
| <a name="con-timehalfyears"></a>`TimeHalfYears` |  | Half-year level. |
| <a name="con-timequarters"></a>`TimeQuarters` |  | Quarter level (powers `QTD`). |
| <a name="con-timemonths"></a>`TimeMonths` |  | Month / accounting period level (powers `MTD`). |
| <a name="con-timeweeks"></a>`TimeWeeks` |  | ISO or retail week level (powers `WTD`). |
| <a name="con-timedays"></a>`TimeDays` |  | Leaf civil day level. |

### <a name="type-member_info"></a>`member_info`

```sml
type member_info = {
  id : member_id,
  dimName : string,
  hierName : string,
  levelName : string,
  levelDepth : int,
  name : string,
  uniqueName : string,
  key : member_key,
  parent : member_id option,
  unaryOp : unary_op,
  isAll : bool,
  isLeaf : bool,
  properties : (string * CubeVal.cell_val) list
}
```

Metadata for a single member inside a compiled hierarchy.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-member_info.id"></a>`id` | `member_id` | Dense surrogate id (`0` is `[All]` when `hasAll = true`). |
| <a name="fld-member_info.dimname"></a>`dimName` | `string` | Owning dimension (or role-playing) name. |
| <a name="fld-member_info.hiername"></a>`hierName` | `string` | Owning hierarchy name. |
| <a name="fld-member_info.levelname"></a>`levelName` | `string` | Owning level name. |
| <a name="fld-member_info.leveldepth"></a>`levelDepth` | `int` | Depth from root (`0` for `[All]` or top level). |
| <a name="fld-member_info.name"></a>`name` | `string` | Member caption/name. |
| <a name="fld-member_info.uniquename"></a>`uniqueName` | `string` | Canonical bracketed MDX unique name `[Dim].[Hier].[Member]`. |
| <a name="fld-member_info.key"></a>`key` | `member_key` | Natural key value for `&[key]` resolution. |
| <a name="fld-member_info.parent"></a>`parent` | `member_id option` | Direct parent surrogate id (`NONE` at root). |
| <a name="fld-member_info.unaryop"></a>`unaryOp` | `unary_op` | Rollup operator toward [`parent`](#val-parent). |
| <a name="fld-member_info.isall"></a>`isAll` | `bool` | `true` for the synthetic `[All]` root member. |
| <a name="fld-member_info.isleaf"></a>`isLeaf` | `bool` | `true` iff this member has no child members. |
| <a name="fld-member_info.properties"></a>`properties` | `(string * CubeVal.cell_val) list` | Custom member properties (`Properties("...")`). |

### <a name="type-level_info"></a>`level_info`

```sml
type level_info = {
  name : string,
  uniqueName : string,
  depth : int,
  timeRole : time_level_role,
  keyCol : string,
  nameCol : string,
  memberCount : int
}
```

Metadata for one hierarchy level.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-level_info.name"></a>`name` | `string` | Level name. |
| <a name="fld-level_info.uniquename"></a>`uniqueName` | `string` | Canonical `[Dim].[Hier].[Level]`. |
| <a name="fld-level_info.depth"></a>`depth` | `int` | 0-based level depth. |
| <a name="fld-level_info.timerole"></a>`timeRole` | `time_level_role` | Temporal role for MDX time intelligence. |
| <a name="fld-level_info.keycol"></a>`keyCol` | `string` | Source dimension table key column name. |
| <a name="fld-level_info.namecol"></a>`nameCol` | `string` | Source dimension table caption column name. |
| <a name="fld-level_info.membercount"></a>`memberCount` | `int` | Cardinality of members at this level. |

### <a name="type-hierarchy"></a>`hierarchy`

```sml
type hierarchy
```

Compiled immutable hierarchy with O(1) surrogate parent/child/descendant navigation.

### <a name="type-dimension"></a>`dimension`

```sml
type dimension
```

Compiled immutable dimension holding one or more hierarchies plus intra-dimension auto-exists index.

### <a name="type-level_spec"></a>`level_spec`

```sml
type level_spec = {
  name : string,
  keyCol : RelCol.any_col,
  nameCol : RelCol.any_col option,
  orderByCol : RelCol.any_col option,
  propCols : RelCol.any_col list,
  timeRole : time_level_role,
  hideEmpty : bool
}
```

Specification for a single level in a balanced or ragged hierarchy built from a [`Rel.t`](../../relation/sig/REL.md#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-level_spec.name"></a>`name` | `string` | Level name. |
| <a name="fld-level_spec.keycol"></a>`keyCol` | `RelCol.any_col` | Key column in dimension relation. |
| <a name="fld-level_spec.namecol"></a>`nameCol` | `RelCol.any_col option` | Optional caption column (defaults to `keyCol`). |
| <a name="fld-level_spec.orderbycol"></a>`orderByCol` | `RelCol.any_col option` | Optional chronological/custom sort column. |
| <a name="fld-level_spec.propcols"></a>`propCols` | `RelCol.any_col list` | Additional member property columns. |
| <a name="fld-level_spec.timerole"></a>`timeRole` | `time_level_role` | Temporal role tag. |
| <a name="fld-level_spec.hideempty"></a>`hideEmpty` | `bool` | For ragged hierarchies: skip null/empty intermediate levels. |

### <a name="exn-dimerror"></a>`DimError`

```sml
exception DimError of string
```

Raised on cyclic parent-child definitions, missing keys, or malformed hierarchy metadata.

## Hierarchy &amp; Dimension Construction

### <a name="val-buildbalanced"></a>`buildBalanced`

```sml
val buildBalanced : {
  dimName : string,
  hierName : string,
  hasAll : bool,
  allCaption : string,
  levels : level_spec list,
  table : Rel.t
} -> hierarchy
```

`buildBalanced {dimName, hierName, hasAll, allCaption, levels, table}` compiles a balanced hierarchy from `table`.

**Raises** [`DimError`](#exn-dimerror) if `levels` is empty or columns are missing.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-buildbalanced.dimname"></a>`dimName` | `string` |  |
| <a name="fld-buildbalanced.hiername"></a>`hierName` | `string` |  |
| <a name="fld-buildbalanced.hasall"></a>`hasAll` | `bool` |  |
| <a name="fld-buildbalanced.allcaption"></a>`allCaption` | `string` |  |
| <a name="fld-buildbalanced.levels"></a>`levels` | `level_spec list` |  |
| <a name="fld-buildbalanced.table"></a>`table` | `Rel.t` |  |

### <a name="val-buildragged"></a>`buildRagged`

```sml
val buildRagged : {
  dimName : string,
  hierName : string,
  hasAll : bool,
  allCaption : string,
  levels : level_spec list,
  table : Rel.t
} -> hierarchy
```

`buildRagged {dimName, hierName, hasAll, allCaption, levels, table}` compiles a ragged/skip-level hierarchy from `table`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-buildragged.dimname"></a>`dimName` | `string` |  |
| <a name="fld-buildragged.hiername"></a>`hierName` | `string` |  |
| <a name="fld-buildragged.hasall"></a>`hasAll` | `bool` |  |
| <a name="fld-buildragged.allcaption"></a>`allCaption` | `string` |  |
| <a name="fld-buildragged.levels"></a>`levels` | `level_spec list` |  |
| <a name="fld-buildragged.table"></a>`table` | `Rel.t` |  |

### <a name="val-buildparentchild"></a>`buildParentChild`

```sml
val buildParentChild : {
  dimName : string,
  hierName : string,
  hasAll : bool,
  allCaption : string,
  keyCol : RelCol.any_col,
  parentCol : RelCol.any_col,
  nameCol : RelCol.any_col option,
  unaryOpCol : string RelCol.col option,
  weightCol : Rational.t RelCol.col option,
  propCols : RelCol.any_col list,
  maxDepth : int,
  table : Rel.t
} -> hierarchy
```

`buildParentChild spec` compiles a parent-child hierarchy with cycle detection and optional unary operators/weights.

**Raises** [`DimError`](#exn-dimerror) if the parent graph contains a cycle or exceeds `maxDepth`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-buildparentchild.dimname"></a>`dimName` | `string` |  |
| <a name="fld-buildparentchild.hiername"></a>`hierName` | `string` |  |
| <a name="fld-buildparentchild.hasall"></a>`hasAll` | `bool` |  |
| <a name="fld-buildparentchild.allcaption"></a>`allCaption` | `string` |  |
| <a name="fld-buildparentchild.keycol"></a>`keyCol` | `RelCol.any_col` |  |
| <a name="fld-buildparentchild.parentcol"></a>`parentCol` | `RelCol.any_col` |  |
| <a name="fld-buildparentchild.namecol"></a>`nameCol` | `RelCol.any_col option` |  |
| <a name="fld-buildparentchild.unaryopcol"></a>`unaryOpCol` | `string RelCol.col option` |  |
| <a name="fld-buildparentchild.weightcol"></a>`weightCol` | `Rational.t RelCol.col option` |  |
| <a name="fld-buildparentchild.propcols"></a>`propCols` | `RelCol.any_col list` |  |
| <a name="fld-buildparentchild.maxdepth"></a>`maxDepth` | `int` |  |
| <a name="fld-buildparentchild.table"></a>`table` | `Rel.t` |  |

### <a name="val-buildtimedimension"></a>`buildTimeDimension`

```sml
val buildTimeDimension : {
  dimName : string,
  hierName : string,
  system : CalendarSystem.system,
  grains : CalendarSystem.grain list,
  range : DateRange.t,
  locale : CalendarFormat.locale option,
  hasAll : bool
} -> dimension * Rel.t
```

`buildTimeDimension spec` generates a complete `lib/calendar`\-backed Time dimension (Gregorian, ISO-week, corporate fiscal, or retail 4-4-5) covering `range`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-buildtimedimension.dimname"></a>`dimName` | `string` |  |
| <a name="fld-buildtimedimension.hiername"></a>`hierName` | `string` |  |
| <a name="fld-buildtimedimension.system"></a>`system` | `CalendarSystem.system` |  |
| <a name="fld-buildtimedimension.grains"></a>`grains` | `CalendarSystem.grain list` |  |
| <a name="fld-buildtimedimension.range"></a>`range` | `DateRange.t` |  |
| <a name="fld-buildtimedimension.locale"></a>`locale` | `CalendarFormat.locale option` |  |
| <a name="fld-buildtimedimension.hasall"></a>`hasAll` | `bool` |  |

### <a name="val-makedimension"></a>`makeDimension`

```sml
val makeDimension : {
  name : string,
  keyCol : RelCol.any_col,
  hierarchies : hierarchy list,
  sourceTable : Rel.t option
} -> dimension
```

`makeDimension spec` bundles hierarchies over a shared dimension table and builds the intra-dimension auto-exists index.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-makedimension.name"></a>`name` | `string` |  |
| <a name="fld-makedimension.keycol"></a>`keyCol` | `RelCol.any_col` |  |
| <a name="fld-makedimension.hierarchies"></a>`hierarchies` | `hierarchy list` |  |
| <a name="fld-makedimension.sourcetable"></a>`sourceTable` | `Rel.t option` |  |

### <a name="val-asrole"></a>`asRole`

```sml
val asRole : string * dimension -> dimension
```

`asRole (newName, dim)` creates a zero-copy role-playing clone of `dim` under role name `newName` (e.g., `OrderDate`, `ShipDate`).

## Hierarchy &amp; Member Navigation

### <a name="val-dimname"></a>`dimName`

```sml
val dimName : dimension -> string
```

`dimName d` returns the name of dimension `d`.

### <a name="val-hierarchies"></a>`hierarchies`

```sml
val hierarchies : dimension -> hierarchy list
```

`hierarchies d` returns all hierarchies belonging to dimension `d`.

### <a name="val-defaulthierarchy"></a>`defaultHierarchy`

```sml
val defaultHierarchy : dimension -> hierarchy
```

`defaultHierarchy d` returns the primary hierarchy of dimension `d`.

### <a name="val-findhierarchy"></a>`findHierarchy`

```sml
val findHierarchy : dimension * string -> hierarchy option
```

`findHierarchy (d, name)` looks up hierarchy `name` in `d` (case-insensitively).

### <a name="val-hiername"></a>`hierName`

```sml
val hierName : hierarchy -> string
```

`hierName h` returns the name of hierarchy `h`.

### <a name="val-hierkind"></a>`hierKind`

```sml
val hierKind : hierarchy -> hierarchy_kind
```

`hierKind h` returns [`Balanced`](#con-balanced), [`Ragged`](#con-ragged), or [`ParentChild`](#con-parentchild).

### <a name="val-levels"></a>`levels`

```sml
val levels : hierarchy -> level_info list
```

`levels h` returns all [`level_info`](#type-level_info) records of `h` in top-down order.

### <a name="val-membercount"></a>`memberCount`

```sml
val memberCount : hierarchy -> int
```

`memberCount h` returns the total number of members in `h`.

### <a name="val-defaultmember"></a>`defaultMember`

```sml
val defaultMember : hierarchy -> member_info
```

`defaultMember h` returns the default member of `h` (`[All]` if present, else first top-level member).

### <a name="val-allmember"></a>`allMember`

```sml
val allMember : hierarchy -> member_info option
```

`allMember h` returns `SOME all` iff `h` has a synthetic `[All]` root.

### <a name="val-memberbyid"></a>`memberById`

```sml
val memberById : hierarchy * member_id -> member_info
```

`memberById (h, id)` returns metadata for surrogate `id` in O(1).

### <a name="val-memberbyuniquename"></a>`memberByUniqueName`

```sml
val memberByUniqueName : hierarchy * string -> member_info option
```

`memberByUniqueName (h, mun)` resolves bracketed unique name `mun` (case-insensitively).

### <a name="val-memberbykey"></a>`memberByKey`

```sml
val memberByKey : hierarchy * int option * member_key -> member_info option
```

`memberByKey (h, levelDepthOpt, k)` resolves `&[key]` lookup on natural key `k`.

### <a name="val-levelmembers"></a>`levelMembers`

```sml
val levelMembers : hierarchy * int -> member_info vector
```

`levelMembers (h, depth)` returns all members at `depth` in hierarchy order.

### <a name="val-allmembers"></a>`allMembers`

```sml
val allMembers : hierarchy -> member_info vector
```

`allMembers h` returns all members of `h` in hierarchical pre-order.

### <a name="val-children"></a>`children`

```sml
val children : hierarchy * member_id -> member_id vector
```

`children (h, id)` returns direct child member ids of `id`.

### <a name="val-parent"></a>`parent`

```sml
val parent : hierarchy * member_id -> member_id option
```

`parent (h, id)` returns the direct parent id of `id`, if any.

### <a name="val-ancestors"></a>`ancestors`

```sml
val ancestors : hierarchy * member_id -> member_id list
```

`ancestors (h, id)` returns `[id, parent, ..., root]` bottom-up.

### <a name="val-descendants"></a>`descendants`

```sml
val descendants : hierarchy * member_id * int option -> member_id vector
```

`descendants (h, id, targetDepthOpt)` returns all descendants of `id` (or those at `targetDepthOpt`).

### <a name="val-leaves"></a>`leaves`

```sml
val leaves : hierarchy * member_id -> (member_id * Rational.t) vector
```

`leaves (h, id)` returns all leaf descendant member ids under `id` together with their effective signed rollup multiplier (respecting parent-child unary operators).

### <a name="val-siblings"></a>`siblings`

```sml
val siblings : hierarchy * member_id -> member_id vector
```

`siblings (h, id)` returns sibling member ids sharing `id`'s parent.

### <a name="val-lag"></a>`lag`

```sml
val lag : hierarchy * member_id * int -> member_id option
```

`lag (h, id, offset)` moves `offset` steps backward (`< 0` forward) among same-level members.

### <a name="val-parallelperiod"></a>`parallelPeriod`

```sml
val parallelPeriod : hierarchy * int * int * member_id -> member_id option
```

`parallelPeriod (h, ancestorDepth, lagOffset, id)` implements MDX `ParallelPeriod` across sibling subtrees.

### <a name="val-periodstodate"></a>`periodsToDate`

```sml
val periodsToDate : hierarchy * int * member_id -> member_id vector
```

`periodsToDate (h, ancestorDepth, id)` implements MDX `PeriodsToDate` / `YTD` / `QTD` / `MTD` / `WTD`.

### <a name="val-autoexistsvalid"></a>`autoExistsValid`

```sml
val autoExistsValid : dimension * (string * member_id) list -> bool
```

`autoExistsValid (d, hierMemberPairs)` tests whether member ids across hierarchies of `d` co-occur in at least one dimension row.

### <a name="val-memberkeytostring"></a>`memberKeyToString`

```sml
val memberKeyToString : member_key -> string
```

`memberKeyToString k` formats `k` for `&[key]` display.

---

<sub>Generated by runedoc from lib/cube/cube\_dim\_sig.sml; do not edit.</sub>
