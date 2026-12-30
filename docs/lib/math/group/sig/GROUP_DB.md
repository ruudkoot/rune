# signature GROUP_DB

[Group Theory](../README.md) &rsaquo; Mathematics &rsaquo; **GROUP_DB**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 24 of 24 entries documented |
| Tests | not listed |
| Source | [lib/math/group/group\_db\_sig.sml](../../../../../lib/math/group/group_db_sig.sml) |

## Synopsis

```sml
signature GROUP_DB
structure GroupDb :> GROUP_DB where type perm_group = PermGroup.t and type pc_group = PcGroup.t
```

| Implementation |  | Source |
| --- | --- | --- |
| [`GroupDb`](../str/GroupDb.md) | Built-in group databases and pure external-table hooks (`H73`) for Small, Transitive, Primitive, Perfect, and Atlas Simple groups with zero file I/O. | [lib/math/group/group\_db.sml](../../../../../lib/math/group/group_db.sml) |

Built-in group databases and pure external-table hooks (`H73`) for Small,
Transitive, Primitive, Perfect, and Atlas Simple groups with zero file I/O.

Ships built-in algorithmic tables offline (SmallGroups of order `<= 64`,
TransitiveGroups of degree `<= 12`, PrimitiveGroups of degree `<= 20`, and
small Atlas simple groups) and accepts pure lookup hooks supplied by
`lib/compat/magma/group` via `MathTables` for external GAP datasets.

**Equivalents** Magma V2.30 `H73` (`Databases of Groups`), `SmallGroup`,
`NumberOfSmallGroups`, `IdentifyGroup`, `TransitiveGroup`,
`NumberOfTransitiveGroups`, `TransitiveGroupIdentification`,
`PrimitiveGroup`, `NumberOfPrimitiveGroups`, `PerfectGroup`; GAP 4.12.1
`SmallGroup`, `IdGroup`, `TransitiveGroup`, `PrimitiveGroup`.

## Contents

[Types](#types) &middot;
[Empty hooks (built-in tables only)](#empty-hooks-built-in-tables-only) &middot;
[SmallGroups (\`order \<= 64\` built-in + \`small\_hook\`)](#smallgroups-order--64-built-in--smallhook) &middot;
[TransitiveGroups (\`degree \<= 12\` built-in + \`perm\_hook\`)](#transitivegroups-degree--12-built-in--permhook) &middot;
[PrimitiveGroups (\`degree \<= 20\` built-in + \`perm\_hook\`), Perfect &amp; Atlas](#primitivegroups-degree--20-built-in--permhook-perfect--atlas)

## Interface

<pre>
signature GROUP_DB =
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
  type <a href="#type-perm_group">perm_group</a>
  type <a href="#type-pc_group">pc_group</a>
  datatype <a href="#type-db_group">db_group</a> =
      <a href="#con-dbperm">DbPerm</a> of perm_group
    | <a href="#con-dbpc">DbPc</a> of pc_group
  type <a href="#type-small_group_entry">small_group_entry</a> = {
    <a href="#fld-small_group_entry.order">order</a> : int,
    <a href="#fld-small_group_entry.id">id</a> : int,
    <a href="#fld-small_group_entry.name">name</a> : string,
    <a href="#fld-small_group_entry.group">group</a> : db_group
  }
  type <a href="#type-perm_db_entry">perm_db_entry</a> = {
    <a href="#fld-perm_db_entry.degree">degree</a> : int,
    <a href="#fld-perm_db_entry.id">id</a> : int,
    <a href="#fld-perm_db_entry.name">name</a> : string,
    <a href="#fld-perm_db_entry.order">order</a> : IntInf.int,
    <a href="#fld-perm_db_entry.group">group</a> : perm_group
  }
  type <a href="#type-small_hook">small_hook</a> = {
    <a href="#fld-small_hook.countoforder">countOfOrder</a> : int -&gt; int option,
    <a href="#fld-small_hook.loadpermgens">loadPermGens</a> : int * int -&gt; {name : string, degree : int, gens : int vector list} option,
    <a href="#fld-small_hook.loadpcspec">loadPcSpec</a> : int * int -&gt; {
      name : string,
      relOrders : int vector,
      powers : (int * int) list vector,
      conjugates : (int * int * (int * int) list) list
    } option
  }
  type <a href="#type-perm_hook">perm_hook</a> = {
    <a href="#fld-perm_hook.countofdegree">countOfDegree</a> : int -&gt; int option,
    <a href="#fld-perm_hook.loadgens">loadGens</a> : int * int -&gt; {name : string, order : IntInf.int, gens : int vector list} option
  }
  val <a href="#val-emptysmallhook">emptySmallHook</a> : small_hook
  val <a href="#val-emptypermhook">emptyPermHook</a> : perm_hook
  val <a href="#val-numberofsmallgroups">numberOfSmallGroups</a> : small_hook -&gt; int -&gt; int option
  val <a href="#val-smallgroup">smallGroup</a> : budget -&gt; small_hook -&gt; int * int -&gt; small_group_entry
  val <a href="#val-smallgroupsoforder">smallGroupsOfOrder</a> : budget -&gt; small_hook -&gt; int -&gt; small_group_entry list
  val <a href="#val-identifysmallgroup">identifySmallGroup</a> : budget -&gt; small_hook -&gt; perm_group -&gt; (int * int) option
  val <a href="#val-identifysmallpcgroup">identifySmallPcGroup</a> : budget -&gt; small_hook -&gt; pc_group -&gt; (int * int) option
  val <a href="#val-numberoftransitivegroups">numberOfTransitiveGroups</a> : perm_hook -&gt; int -&gt; int option
  val <a href="#val-transitivegroup">transitiveGroup</a> : budget -&gt; perm_hook -&gt; int * int -&gt; perm_db_entry
  val <a href="#val-transitivegroupsofdegree">transitiveGroupsOfDegree</a> : budget -&gt; perm_hook -&gt; int -&gt; perm_db_entry list
  val <a href="#val-identifytransitivegroup">identifyTransitiveGroup</a> : budget -&gt; perm_hook -&gt; perm_group -&gt; (int * int) option
  val <a href="#val-numberofprimitivegroups">numberOfPrimitiveGroups</a> : perm_hook -&gt; int -&gt; int option
  val <a href="#val-primitivegroup">primitiveGroup</a> : budget -&gt; perm_hook -&gt; int * int -&gt; perm_db_entry
  val <a href="#val-primitivegroupsofdegree">primitiveGroupsOfDegree</a> : budget -&gt; perm_hook -&gt; int -&gt; perm_db_entry list
  val <a href="#val-perfectgroup">perfectGroup</a> : budget -&gt; perm_hook -&gt; int * int -&gt; perm_db_entry option
  val <a href="#val-atlassimplegroup">atlasSimpleGroup</a> : budget -&gt; string -&gt; perm_group option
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

Explicit group-theory resource budget matching [`GROUP_BUDGET.t`](../sig/GROUP_BUDGET.md#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-budget.math"></a>`math` | `MathBudget.t` |  |
| <a name="fld-budget.maxcosets"></a>`maxCosets` | `int` |  |
| <a name="fld-budget.maxbacktracknodes"></a>`maxBacktrackNodes` | `int` |  |
| <a name="fld-budget.maxrewriterules"></a>`maxRewriteRules` | `int` |  |
| <a name="fld-budget.maxfsastates"></a>`maxFsaStates` | `int` |  |
| <a name="fld-budget.maxsubgroups"></a>`maxSubgroups` | `int` |  |
| <a name="fld-budget.maxcomptreedepth"></a>`maxCompTreeDepth` | `int` |  |

### <a name="type-perm_group"></a>`perm_group`

```sml
type perm_group
```

Permutation group handle ([`PERM_GROUP.t`](../sig/PERM_GROUP.md#type-t), refined via `where type`).

### <a name="type-pc_group"></a>`pc_group`

```sml
type pc_group
```

Finite soluble PC group handle ([`PC_GROUP.t`](../sig/PC_GROUP.md#type-t), refined via `where type`).

### <a name="type-db_group"></a>`db_group`

```sml
datatype db_group =
    DbPerm of perm_group
  | DbPc of pc_group
```

Concrete group representation returned from a database lookup.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-dbperm"></a>`DbPerm` | `perm_group` | Finite permutation group representation. |
| <a name="con-dbpc"></a>`DbPc` | `pc_group` | Finite soluble power-conjugate representation. |

### <a name="type-small_group_entry"></a>`small_group_entry`

```sml
type small_group_entry = {
  order : int,
  id : int,
  name : string,
  group : db_group
}
```

Entry from the SmallGroups library indexed by `(order, id)` (1-based `id`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-small_group_entry.order"></a>`order` | `int` |  |
| <a name="fld-small_group_entry.id"></a>`id` | `int` |  |
| <a name="fld-small_group_entry.name"></a>`name` | `string` |  |
| <a name="fld-small_group_entry.group"></a>`group` | `db_group` |  |

### <a name="type-perm_db_entry"></a>`perm_db_entry`

```sml
type perm_db_entry = {
  degree : int,
  id : int,
  name : string,
  order : IntInf.int,
  group : perm_group
}
```

Entry from the Transitive, Primitive, or Perfect permutation group libraries.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-perm_db_entry.degree"></a>`degree` | `int` |  |
| <a name="fld-perm_db_entry.id"></a>`id` | `int` |  |
| <a name="fld-perm_db_entry.name"></a>`name` | `string` |  |
| <a name="fld-perm_db_entry.order"></a>`order` | `IntInf.int` |  |
| <a name="fld-perm_db_entry.group"></a>`group` | `perm_group` |  |

### <a name="type-small_hook"></a>`small_hook`

```sml
type small_hook = {
  countOfOrder : int -> int option,
  loadPermGens : int * int -> {name : string, degree : int, gens : int vector list} option,
  loadPcSpec : int * int -> {
    name : string,
    relOrders : int vector,
    powers : (int * int) list vector,
    conjugates : (int * int * (int * int) list) list
  } option
}
```

Pure I/O-free lookup hook supplying external SmallGroups data beyond built-in tables.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-small_hook.countoforder"></a>`countOfOrder` | `int -> int option` |  |
| <a name="fld-small_hook.loadpermgens"></a>`loadPermGens` | `int * int -> {name : string, degree : int, gens : int vector list} option` |  |
| <a name="fld-small_hook.loadpcspec"></a>`loadPcSpec` | `int * int -> { name : string, relOrders : int vector, powers : (int * int) list vector, conjugates : (int * int * (int * int) list) list } option` |  |

### <a name="type-perm_hook"></a>`perm_hook`

```sml
type perm_hook = {
  countOfDegree : int -> int option,
  loadGens : int * int -> {name : string, order : IntInf.int, gens : int vector list} option
}
```

Pure I/O-free lookup hook supplying external Transitive/Primitive/Perfect permutation generators.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-perm_hook.countofdegree"></a>`countOfDegree` | `int -> int option` |  |
| <a name="fld-perm_hook.loadgens"></a>`loadGens` | `int * int -> {name : string, order : IntInf.int, gens : int vector list} option` |  |

## Empty hooks (built-in tables only)

### <a name="val-emptysmallhook"></a>`emptySmallHook`

```sml
val emptySmallHook : small_hook
```

Empty [`small_hook`](#type-small_hook) consulting only built-in offline SmallGroups tables.

### <a name="val-emptypermhook"></a>`emptyPermHook`

```sml
val emptyPermHook : perm_hook
```

Empty [`perm_hook`](#type-perm_hook) consulting only built-in offline permutation group tables.

## SmallGroups (\`order \<= 64\` built-in + \`small\_hook\`)

### <a name="val-numberofsmallgroups"></a>`numberOfSmallGroups`

```sml
val numberOfSmallGroups : small_hook -> int -> int option
```

`numberOfSmallGroups hook n` returns `SOME k` giving the number of groups of order `n`, or `NONE` if unavailable.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 1`.

**Equivalents** Magma V2.30 `NumberOfSmallGroups`.

### <a name="val-smallgroup"></a>`smallGroup`

```sml
val smallGroup : budget -> small_hook -> int * int -> small_group_entry
```

`smallGroup bdg hook (n, id)` retrieves the `id`\-th group of order `n` (1-based).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `(n, id)` is out of range or `DataMissing` if absent.

**Equivalents** Magma V2.30 `SmallGroup`.

### <a name="val-smallgroupsoforder"></a>`smallGroupsOfOrder`

```sml
val smallGroupsOfOrder : budget -> small_hook -> int -> small_group_entry list
```

`smallGroupsOfOrder bdg hook n` returns all isomorphism classes of groups of order `n`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `DataMissing`, or `Budget`.

**Equivalents** Magma V2.30 `SmallGroups`.

### <a name="val-identifysmallgroup"></a>`identifySmallGroup`

```sml
val identifySmallGroup : budget -> small_hook -> perm_group -> (int * int) option
```

`identifySmallGroup bdg hook g` computes the SmallGroups ID `(order, id)` of `g`, or `NONE` if outside database range.

**Equivalents** Magma V2.30 `IdentifyGroup`.

### <a name="val-identifysmallpcgroup"></a>`identifySmallPcGroup`

```sml
val identifySmallPcGroup : budget -> small_hook -> pc_group -> (int * int) option
```

`identifySmallPcGroup bdg hook g` computes the SmallGroups ID `(order, id)` of PC group `g`, or `NONE`.

**Equivalents** Magma V2.30 `IdentifyGroup` on `GrpPC`.

## TransitiveGroups (\`degree \<= 12\` built-in + \`perm\_hook\`)

### <a name="val-numberoftransitivegroups"></a>`numberOfTransitiveGroups`

```sml
val numberOfTransitiveGroups : perm_hook -> int -> int option
```

`numberOfTransitiveGroups hook d` returns the count of transitive groups of degree `d`, or `NONE`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `d < 1`.

**Equivalents** Magma V2.30 `NumberOfTransitiveGroups`.

### <a name="val-transitivegroup"></a>`transitiveGroup`

```sml
val transitiveGroup : budget -> perm_hook -> int * int -> perm_db_entry
```

`transitiveGroup bdg hook (d, id)` retrieves the `id`\-th transitive group of degree `d` (1-based).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `DataMissing`.

**Equivalents** Magma V2.30 `TransitiveGroup`.

### <a name="val-transitivegroupsofdegree"></a>`transitiveGroupsOfDegree`

```sml
val transitiveGroupsOfDegree : budget -> perm_hook -> int -> perm_db_entry list
```

`transitiveGroupsOfDegree bdg hook d` returns all transitive groups of degree `d`.

**Equivalents** Magma V2.30 `TransitiveGroups`.

### <a name="val-identifytransitivegroup"></a>`identifyTransitiveGroup`

```sml
val identifyTransitiveGroup : budget -> perm_hook -> perm_group -> (int * int) option
```

`identifyTransitiveGroup bdg hook g` identifies transitive `g` as `(degree, id)`, or `NONE`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `g` is not transitive.

**Equivalents** Magma V2.30 `TransitiveGroupIdentification`.

## PrimitiveGroups (\`degree \<= 20\` built-in + \`perm\_hook\`), Perfect &amp; Atlas

### <a name="val-numberofprimitivegroups"></a>`numberOfPrimitiveGroups`

```sml
val numberOfPrimitiveGroups : perm_hook -> int -> int option
```

`numberOfPrimitiveGroups hook d` returns the count of primitive groups of degree `d`, or `NONE`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `d < 1`.

**Equivalents** Magma V2.30 `NumberOfPrimitiveGroups`.

### <a name="val-primitivegroup"></a>`primitiveGroup`

```sml
val primitiveGroup : budget -> perm_hook -> int * int -> perm_db_entry
```

`primitiveGroup bdg hook (d, id)` retrieves the `id`\-th primitive group of degree `d` (1-based).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `DataMissing`.

**Equivalents** Magma V2.30 `PrimitiveGroup`.

### <a name="val-primitivegroupsofdegree"></a>`primitiveGroupsOfDegree`

```sml
val primitiveGroupsOfDegree : budget -> perm_hook -> int -> perm_db_entry list
```

`primitiveGroupsOfDegree bdg hook d` returns all primitive groups of degree `d`.

**Equivalents** Magma V2.30 `PrimitiveGroups`.

### <a name="val-perfectgroup"></a>`perfectGroup`

```sml
val perfectGroup : budget -> perm_hook -> int * int -> perm_db_entry option
```

`perfectGroup bdg hook (order, id)` retrieves the `id`\-th perfect group of given order, or `NONE`.

**Equivalents** Magma V2.30 `PerfectGroup`.

### <a name="val-atlassimplegroup"></a>`atlasSimpleGroup`

```sml
val atlasSimpleGroup : budget -> string -> perm_group option
```

`atlasSimpleGroup bdg name` constructs a built-in small Atlas simple group by name (e.g. `"A5"`, `"M11"`, `"M12"`, `"J1"`).

**Equivalents** Magma V2.30 `ATLASGroup`.

---

<sub>Generated by runedoc from lib/math/group/group\_db\_sig.sml; do not edit.</sub>
