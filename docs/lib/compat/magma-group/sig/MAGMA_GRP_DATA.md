# signature MAGMA_GRP_DATA

[Magma V2.30 Group Theory Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_GRP_DATA**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 23 of 23 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/group/magma\_grp\_data\_sig.sml](../../../../../lib/compat/magma/group/magma_grp_data_sig.sml) |

## Synopsis

```sml
signature MAGMA_GRP_DATA
structure MagmaGrpData :> MAGMA_GRP_DATA where type perm_grp = PermGroup.t and type pc_grp = PcGroup.t and type db_group = GroupDb.db_group
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaGrpData`](../str/MagmaGrpData.md) | Magma V2.30 group database compatibility facade (`H73`) wiring `MathData.config` and `MathTables` GAP hooks into pure `GroupDb`. | [lib/compat/magma/group/magma\_grp\_data.sml](../../../../../lib/compat/magma/group/magma_grp_data.sml) |

Magma V2.30 group database compatibility facade (`H73`) wiring
[`MathData.config`](../../../math/data/sig/MATH_DATA.md#type-config) and [`MathTables`](../../../math/data/str/MathTables.md) GAP hooks into pure [`GROUP_DB`](../../../math/group/sig/GROUP_DB.md).

**Equivalents** Magma V2.30 `H73` (`Databases of Groups`), [`SmallGroup`](#val-smallgroup),
[`NumberOfSmallGroups`](#val-numberofsmallgroups), `IdentifyGroup`, [`TransitiveGroup`](#val-transitivegroup),
[`NumberOfTransitiveGroups`](#val-numberoftransitivegroups), [`TransitiveGroupIdentification`](#val-transitivegroupidentification),
[`PrimitiveGroup`](#val-primitivegroup), [`NumberOfPrimitiveGroups`](#val-numberofprimitivegroups), [`PerfectGroup`](#val-perfectgroup), [`ATLASGroup`](#val-atlasgroup).

## Contents

[Types](#types) &middot;
[Environment setup](#environment-setup) &middot;
[SmallGroups](#smallgroups) &middot;
[Transitive, Primitive, Perfect, and Atlas groups](#transitive-primitive-perfect-and-atlas-groups)

## Interface

<pre>
signature MAGMA_GRP_DATA =
sig
  type <a href="#type-budget">budget</a> = {
    <a href="#fld-budget.math">math</a> : MathBudget.t,
    <a href="#fld-budget.maxcosets">maxCosets</a> : int,
    <a href="#fld-budget.maxbacktracknodes">maxBacktrackNodes</a> : int,
    <a href="#fld-budget.maxrewriterules">maxRewriteRules</a> : int,
    <a href="#fld-budget.maxfsastates">maxFsaStates</a> : int,
    <a href="#fld-budget.maxsubgroups">maxSubgroups</a> : int,
    <a href="#fld-budget.maxcomptreedepth">maxCompTreeDepth</a> : int
  }
  type <a href="#type-perm_grp">perm_grp</a>
  type <a href="#type-pc_grp">pc_grp</a>
  type <a href="#type-db_group">db_group</a>
  type <a href="#type-small_entry">small_entry</a> = {
    <a href="#fld-small_entry.order">order</a> : int,
    <a href="#fld-small_entry.id">id</a> : int,
    <a href="#fld-small_entry.name">name</a> : string,
    <a href="#fld-small_entry.group">group</a> : db_group
  }
  type <a href="#type-perm_entry">perm_entry</a> = {
    <a href="#fld-perm_entry.degree">degree</a> : int,
    <a href="#fld-perm_entry.id">id</a> : int,
    <a href="#fld-perm_entry.name">name</a> : string,
    <a href="#fld-perm_entry.order">order</a> : IntInf.int,
    <a href="#fld-perm_entry.group">group</a> : perm_grp
  }
  type <a href="#type-db_env">db_env</a>
  val <a href="#val-opendatabase">OpenDatabase</a> : MathData.config -&gt; db_env
  val <a href="#val-builtindatabase">BuiltInDatabase</a> : unit -&gt; db_env
  val <a href="#val-numberofsmallgroups">NumberOfSmallGroups</a> : db_env -&gt; int -&gt; int option
  val <a href="#val-smallgroup">SmallGroup</a> : budget -&gt; db_env -&gt; int * int -&gt; small_entry
  val <a href="#val-smallgroups">SmallGroups</a> : budget -&gt; db_env -&gt; int -&gt; small_entry list
  val <a href="#val-identifygroupperm">IdentifyGroupPerm</a> : budget -&gt; db_env -&gt; perm_grp -&gt; (int * int) option
  val <a href="#val-identifygrouppc">IdentifyGroupPC</a> : budget -&gt; db_env -&gt; pc_grp -&gt; (int * int) option
  val <a href="#val-numberoftransitivegroups">NumberOfTransitiveGroups</a> : db_env -&gt; int -&gt; int option
  val <a href="#val-transitivegroup">TransitiveGroup</a> : budget -&gt; db_env -&gt; int * int -&gt; perm_entry
  val <a href="#val-transitivegroups">TransitiveGroups</a> : budget -&gt; db_env -&gt; int -&gt; perm_entry list
  val <a href="#val-transitivegroupidentification">TransitiveGroupIdentification</a> : budget -&gt; db_env -&gt; perm_grp -&gt; (int * int) option
  val <a href="#val-numberofprimitivegroups">NumberOfPrimitiveGroups</a> : db_env -&gt; int -&gt; int option
  val <a href="#val-primitivegroup">PrimitiveGroup</a> : budget -&gt; db_env -&gt; int * int -&gt; perm_entry
  val <a href="#val-primitivegroups">PrimitiveGroups</a> : budget -&gt; db_env -&gt; int -&gt; perm_entry list
  val <a href="#val-perfectgroup">PerfectGroup</a> : budget -&gt; db_env -&gt; int * int -&gt; perm_entry option
  val <a href="#val-atlasgroup">ATLASGroup</a> : budget -&gt; string -&gt; perm_grp option
end
</pre>

## Types

### <a name="type-budget"></a>`budget`

```sml
type budget = {
  math : MathBudget.t,
  maxCosets : int,
  maxBacktrackNodes : int,
  maxRewriteRules : int,
  maxFsaStates : int,
  maxSubgroups : int,
  maxCompTreeDepth : int
}
```

Explicit group-theory resource budget matching [`GROUP_BUDGET.t`](../../../math/group/sig/GROUP_BUDGET.md#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-budget.math"></a>`math` | `MathBudget.t` |  |
| <a name="fld-budget.maxcosets"></a>`maxCosets` | `int` |  |
| <a name="fld-budget.maxbacktracknodes"></a>`maxBacktrackNodes` | `int` |  |
| <a name="fld-budget.maxrewriterules"></a>`maxRewriteRules` | `int` |  |
| <a name="fld-budget.maxfsastates"></a>`maxFsaStates` | `int` |  |
| <a name="fld-budget.maxsubgroups"></a>`maxSubgroups` | `int` |  |
| <a name="fld-budget.maxcomptreedepth"></a>`maxCompTreeDepth` | `int` |  |

### <a name="type-perm_grp"></a>`perm_grp`

```sml
type perm_grp
```

Permutation group handle ([`PERM_GROUP.t`](../../../math/group/sig/PERM_GROUP.md#type-t), refined via `where type`).

### <a name="type-pc_grp"></a>`pc_grp`

```sml
type pc_grp
```

Finite soluble PC group handle ([`PC_GROUP.t`](../../../math/group/sig/PC_GROUP.md#type-t), refined via `where type`).

### <a name="type-db_group"></a>`db_group`

```sml
type db_group
```

Concrete group handle returned from database lookup ([`GROUP_DB.db_group`](../../../math/group/sig/GROUP_DB.md#type-db_group), refined via `where type`).

### <a name="type-small_entry"></a>`small_entry`

```sml
type small_entry = {
  order : int,
  id : int,
  name : string,
  group : db_group
}
```

SmallGroups lookup entry matching [`GROUP_DB.small_group_entry`](../../../math/group/sig/GROUP_DB.md#type-small_group_entry).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-small_entry.order"></a>`order` | `int` |  |
| <a name="fld-small_entry.id"></a>`id` | `int` |  |
| <a name="fld-small_entry.name"></a>`name` | `string` |  |
| <a name="fld-small_entry.group"></a>`group` | `db_group` |  |

### <a name="type-perm_entry"></a>`perm_entry`

```sml
type perm_entry = {
  degree : int,
  id : int,
  name : string,
  order : IntInf.int,
  group : perm_grp
}
```

Permutation database lookup entry matching [`GROUP_DB.perm_db_entry`](../../../math/group/sig/GROUP_DB.md#type-perm_db_entry).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-perm_entry.degree"></a>`degree` | `int` |  |
| <a name="fld-perm_entry.id"></a>`id` | `int` |  |
| <a name="fld-perm_entry.name"></a>`name` | `string` |  |
| <a name="fld-perm_entry.order"></a>`order` | `IntInf.int` |  |
| <a name="fld-perm_entry.group"></a>`group` | `perm_grp` |  |

### <a name="type-db_env"></a>`db_env`

```sml
type db_env
```

Database session handle binding [`MathData.config`](../../../math/data/sig/MATH_DATA.md#type-config) to [`MathTables`](../../../math/data/str/MathTables.md) GAP hooks.

## Environment setup

### <a name="val-opendatabase"></a>`OpenDatabase`

```sml
val OpenDatabase : MathData.config -> db_env
```

`OpenDatabase cfg` prepares a database session backed by built-in tables plus [`MathTables`](../../../math/data/str/MathTables.md) hooks from `cfg`.

### <a name="val-builtindatabase"></a>`BuiltInDatabase`

```sml
val BuiltInDatabase : unit -> db_env
```

`BuiltInDatabase ()` returns a database session using built-in offline tables only (zero filesystem I/O).

## SmallGroups

### <a name="val-numberofsmallgroups"></a>`NumberOfSmallGroups`

```sml
val NumberOfSmallGroups : db_env -> int -> int option
```

`NumberOfSmallGroups env n` returns the count of groups of order `n`, or `NONE` if outside database range.

### <a name="val-smallgroup"></a>`SmallGroup`

```sml
val SmallGroup : budget -> db_env -> int * int -> small_entry
```

`SmallGroup bdg env (n, id)` retrieves the `id`\-th group of order `n`.

### <a name="val-smallgroups"></a>`SmallGroups`

```sml
val SmallGroups : budget -> db_env -> int -> small_entry list
```

`SmallGroups bdg env n` returns all groups of order `n`.

### <a name="val-identifygroupperm"></a>`IdentifyGroupPerm`

```sml
val IdentifyGroupPerm : budget -> db_env -> perm_grp -> (int * int) option
```

`IdentifyGroupPerm bdg env g` computes the SmallGroups ID `(order, id)` of `g`, or `NONE`.

### <a name="val-identifygrouppc"></a>`IdentifyGroupPC`

```sml
val IdentifyGroupPC : budget -> db_env -> pc_grp -> (int * int) option
```

`IdentifyGroupPC bdg env g` computes the SmallGroups ID `(order, id)` of PC group `g`, or `NONE`.

## Transitive, Primitive, Perfect, and Atlas groups

### <a name="val-numberoftransitivegroups"></a>`NumberOfTransitiveGroups`

```sml
val NumberOfTransitiveGroups : db_env -> int -> int option
```

`NumberOfTransitiveGroups env d` returns the count of transitive groups of degree `d`, or `NONE`.

### <a name="val-transitivegroup"></a>`TransitiveGroup`

```sml
val TransitiveGroup : budget -> db_env -> int * int -> perm_entry
```

`TransitiveGroup bdg env (d, id)` retrieves the `id`\-th transitive group of degree `d`.

### <a name="val-transitivegroups"></a>`TransitiveGroups`

```sml
val TransitiveGroups : budget -> db_env -> int -> perm_entry list
```

`TransitiveGroups bdg env d` returns all transitive groups of degree `d`.

### <a name="val-transitivegroupidentification"></a>`TransitiveGroupIdentification`

```sml
val TransitiveGroupIdentification : budget -> db_env -> perm_grp -> (int * int) option
```

`TransitiveGroupIdentification bdg env g` returns `(degree, id)` of transitive `g`, or `NONE`.

### <a name="val-numberofprimitivegroups"></a>`NumberOfPrimitiveGroups`

```sml
val NumberOfPrimitiveGroups : db_env -> int -> int option
```

`NumberOfPrimitiveGroups env d` returns the count of primitive groups of degree `d`, or `NONE`.

### <a name="val-primitivegroup"></a>`PrimitiveGroup`

```sml
val PrimitiveGroup : budget -> db_env -> int * int -> perm_entry
```

`PrimitiveGroup bdg env (d, id)` retrieves the `id`\-th primitive group of degree `d`.

### <a name="val-primitivegroups"></a>`PrimitiveGroups`

```sml
val PrimitiveGroups : budget -> db_env -> int -> perm_entry list
```

`PrimitiveGroups bdg env d` returns all primitive groups of degree `d`.

### <a name="val-perfectgroup"></a>`PerfectGroup`

```sml
val PerfectGroup : budget -> db_env -> int * int -> perm_entry option
```

`PerfectGroup bdg env (order, id)` retrieves the `id`\-th perfect group of given order, or `NONE`.

### <a name="val-atlasgroup"></a>`ATLASGroup`

```sml
val ATLASGroup : budget -> string -> perm_grp option
```

`ATLASGroup bdg name` constructs a built-in small Atlas simple group by name, or `NONE`.

---

<sub>Generated by runedoc from lib/compat/magma/group/magma\_grp\_data\_sig.sml; do not edit.</sub>
