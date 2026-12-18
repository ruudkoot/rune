# signature CUBE_STORE

[Cube](../README.md) &rsaquo; Databases &rsaquo; **CUBE_STORE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 24 of 24 entries documented |
| Tests | not listed |
| Source | [lib/cube/cube\_store\_sig.sml](../../../../lib/cube/cube_store_sig.sml) |

## Synopsis

```sml
signature CUBE_STORE
structure CubeStore :> CUBE_STORE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`CubeStore`](../str/CubeStore.md) | Unified MOLAP/HOLAP surrogate-encoded cuboid storage, Harinarayan-Rajaraman- Ullman (1996) greedy cuboid lattice advisor, RelPlan.backend\_source cuboid export, and O(\|delta\|) RelIvm incremental refresh. | [lib/cube/cube\_store.sml](../../../../lib/cube/cube_store.sml) |

Unified MOLAP/HOLAP surrogate-encoded cuboid storage (dense [`RealVector`](../../basis/str/RealVector.md) /
[`Rational.t`](../../rational/sig/RATIONAL.md#type-t) tiles and compressed sparse CSR blocks), Harinarayan-Rajaraman-
Ullman (1996) greedy cuboid lattice advisor, bidirectional [`RelPlan.backend_source`](../../relation/sig/REL_PLAN.md#type-backend_source)
cuboid export, and O(\|delta\|) [`RelIvm`](../../relation/str/RelIvm.md) incremental refresh.

## Contents

[Types &amp; Exceptions](#types--exceptions) &middot;
[Store Lifecycle &amp; HRU Greedy Lattice Advisor](#store-lifecycle--hru-greedy-lattice-advisor) &middot;
[Probing, \`RelIvm\` Incremental Refresh &amp; \`RelPlan.backend\_source\` Bridge](#probing-relivm-incremental-refresh--relplanbackendsource-bridge)

## Interface

<pre>
signature CUBE_STORE =
sig
  datatype <a href="#type-storage_mode">storage_mode</a> =
      <a href="#con-moderolap">ModeRolap</a>
    | <a href="#con-modemolap">ModeMolap</a>
    | <a href="#con-modeholap">ModeHolap</a>
  datatype <a href="#type-cuboid_layout">cuboid_layout</a> =
      <a href="#con-densetile">DenseTile</a>
    | <a href="#con-sparsecsr">SparseCsr</a>
  type <a href="#type-cuboid_id">cuboid_id</a> = (string * int) list
  type <a href="#type-cuboid_stats">cuboid_stats</a> = {
    <a href="#fld-cuboid_stats.id">id</a> : cuboid_id,
    <a href="#fld-cuboid_stats.measuregroup">measureGroup</a> : string,
    <a href="#fld-cuboid_stats.rowcount">rowCount</a> : int,
    <a href="#fld-cuboid_stats.memorybytes">memoryBytes</a> : int,
    <a href="#fld-cuboid_stats.layout">layout</a> : cuboid_layout,
    <a href="#fld-cuboid_stats.hits">hits</a> : int,
    <a href="#fld-cuboid_stats.refreshes">refreshes</a> : int
  }
  type <a href="#type-hru_plan">hru_plan</a> = {
    <a href="#fld-hru_plan.selected">selected</a> : cuboid_id list,
    <a href="#fld-hru_plan.estimatedbytes">estimatedBytes</a> : int,
    <a href="#fld-hru_plan.estimatedspeedup">estimatedSpeedup</a> : real,
    <a href="#fld-hru_plan.latticenodes">latticeNodes</a> : int
  }
  type <a href="#type-cuboid">cuboid</a>
  type <a href="#type-store">store</a>
  exception <a href="#exn-storeerror">StoreError</a> of string
  val <a href="#val-empty">empty</a> : int -&gt; store
  val <a href="#val-budgetbytes">budgetBytes</a> : store -&gt; int
  val <a href="#val-totalbytes">totalBytes</a> : store -&gt; int
  val <a href="#val-cuboidcount">cuboidCount</a> : store -&gt; int
  val <a href="#val-liststats">listStats</a> : store -&gt; cuboid_stats list
  val <a href="#val-advisehru">adviseHru</a> : {
    <a href="#fld-advisehru.dims">dims</a> : (string * int list) list,
    <a href="#fld-advisehru.basefactrows">baseFactRows</a> : int,
    <a href="#fld-advisehru.bytespercell">bytesPerCell</a> : int,
    <a href="#fld-advisehru.budgetbytes">budgetBytes</a> : int,
    <a href="#fld-advisehru.maxcuboids">maxCuboids</a> : int,
    <a href="#fld-advisehru.workload">workload</a> : cuboid_id list option
  } -&gt; hru_plan
  val <a href="#val-covers">covers</a> : cuboid_id * cuboid_id -&gt; bool
  val <a href="#val-findbestcovering">findBestCovering</a> : store * string * cuboid_id -&gt; cuboid option
  val <a href="#val-findexact">findExact</a> : store * string * cuboid_id -&gt; cuboid option
  val <a href="#val-materializecuboid">materializeCuboid</a> : {
    <a href="#fld-materializecuboid.measuregroup">measureGroup</a> : string,
    <a href="#fld-materializecuboid.id">id</a> : cuboid_id,
    <a href="#fld-materializecuboid.dimkeycols">dimKeyCols</a> : (string * int RelCol.col) list,
    <a href="#fld-materializecuboid.measures">measures</a> : CubeSchema.measure_def list,
    <a href="#fld-materializecuboid.source">source</a> : Rel.t,
    <a href="#fld-materializecuboid.densethreshold">denseThreshold</a> : real
  } -&gt; store -&gt; store
  val <a href="#val-dropcuboid">dropCuboid</a> : string * cuboid_id -&gt; store -&gt; store
  val <a href="#val-probe">probe</a> : cuboid * int list * string -&gt; CubeVal.cell_val
  val <a href="#val-rollupfrom">rollupFrom</a> : cuboid * (int * int list) list * string -&gt; CubeVal.cell_val
  val <a href="#val-applydelta">applyDelta</a> : {
    <a href="#fld-applydelta.measuregroup">measureGroup</a> : string,
    <a href="#fld-applydelta.dimkeycols">dimKeyCols</a> : (string * int RelCol.col) list,
    <a href="#fld-applydelta.measures">measures</a> : CubeSchema.measure_def list,
    <a href="#fld-applydelta.insertions">insertions</a> : Rel.t,
    <a href="#fld-applydelta.deletions">deletions</a> : Rel.t
  } -&gt; store -&gt; store
  val <a href="#val-tobackendsource">toBackendSource</a> : cuboid * (string * RelCol.any_col) list * (string * RelCol.any_col) list -&gt; RelPlan.backend_source
  val <a href="#val-cuboididtostring">cuboidIdToString</a> : cuboid_id -&gt; string
end
</pre>

## Types &amp; Exceptions

### <a name="type-storage_mode"></a>`storage_mode`

```sml
datatype storage_mode =
    ModeRolap
  | ModeMolap
  | ModeHolap
```

Cube query execution and storage routing mode.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-moderolap"></a>`ModeRolap` |  | Always compile subcube batches directly to `Rel` / `RelSqlite` without cuboid lookup. |
| <a name="con-modemolap"></a>`ModeMolap` |  | Serve queries from materialized surrogate-encoded MOLAP cuboids (materializing base cuboid on build). |
| <a name="con-modeholap"></a>`ModeHolap` |  | Route queries to cheapest covering materialized cuboid and fall back to ROLAP / `RelSqlite` when uncovered. |

### <a name="type-cuboid_layout"></a>`cuboid_layout`

```sml
datatype cuboid_layout =
    DenseTile
  | SparseCsr
```

Physical storage layout selected automatically per cuboid based on fill density.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-densetile"></a>`DenseTile` |  | Flat dense unboxed `RealVector` (or `Rational.t vector`) tile indexed by dense stride. |
| <a name="con-sparsecsr"></a>`SparseCsr` |  | Compressed sparse surrogate-tuple CSR/hash block for high-cardinality sparse cuboids. |

### <a name="type-cuboid_id"></a>`cuboid_id`

```sml
type cuboid_id = (string * int) list
```

Canonical identifier of one aggregation cuboid in the multidimensional product lattice: sorted `(dimRoleName, levelDepth)` pairs (`[]` is the apex `[All]` cuboid).

### <a name="type-cuboid_stats"></a>`cuboid_stats`

```sml
type cuboid_stats = {
  id : cuboid_id,
  measureGroup : string,
  rowCount : int,
  memoryBytes : int,
  layout : cuboid_layout,
  hits : int,
  refreshes : int
}
```

Runtime statistics for a single materialized cuboid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cuboid_stats.id"></a>`id` | `cuboid_id` | Lattice coordinate of this cuboid. |
| <a name="fld-cuboid_stats.measuregroup"></a>`measureGroup` | `string` | Owning measure group name. |
| <a name="fld-cuboid_stats.rowcount"></a>`rowCount` | `int` | Number of stored non-empty cells / entries. |
| <a name="fld-cuboid_stats.memorybytes"></a>`memoryBytes` | `int` | Estimated resident heap bytes. |
| <a name="fld-cuboid_stats.layout"></a>`layout` | `cuboid_layout` | [`DenseTile`](#con-densetile) or [`SparseCsr`](#con-sparsecsr). |
| <a name="fld-cuboid_stats.hits"></a>`hits` | `int` | Number of subcube queries routed to this cuboid. |
| <a name="fld-cuboid_stats.refreshes"></a>`refreshes` | `int` | Number of incremental `RelIvm` delta refreshes applied. |

### <a name="type-hru_plan"></a>`hru_plan`

```sml
type hru_plan = {
  selected : cuboid_id list,
  estimatedBytes : int,
  estimatedSpeedup : real,
  latticeNodes : int
}
```

Output of the Harinarayan-Rajaraman-Ullman (1996) greedy cuboid lattice advisor.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hru_plan.selected"></a>`selected` | `cuboid_id list` | Ordered list of recommended cuboids selected under budget. |
| <a name="fld-hru_plan.estimatedbytes"></a>`estimatedBytes` | `int` | Total estimated memory footprint of `selected`. |
| <a name="fld-hru_plan.estimatedspeedup"></a>`estimatedSpeedup` | `real` | Estimated workload scan-cost reduction factor (`>= 1.0`). |
| <a name="fld-hru_plan.latticenodes"></a>`latticeNodes` | `int` | Total candidate nodes evaluated in the dimension-level lattice. |

### <a name="type-cuboid"></a>`cuboid`

```sml
type cuboid
```

Single materialized MOLAP/HOLAP cuboid.

### <a name="type-store"></a>`store`

```sml
type store
```

Immutable collection of materialized cuboids for a cube, with budget enforcement.

### <a name="exn-storeerror"></a>`StoreError`

```sml
exception StoreError of string
```

Raised on cuboid memory-budget exceedance or schema/coordinate mismatch.

## Store Lifecycle &amp; HRU Greedy Lattice Advisor

### <a name="val-empty"></a>`empty`

```sml
val empty : int -> store
```

`empty budgetBytes` creates an empty cuboid store bounded by `budgetBytes`.

### <a name="val-budgetbytes"></a>`budgetBytes`

```sml
val budgetBytes : store -> int
```

`budgetBytes st` returns the maximum resident byte budget configured on `st`.

### <a name="val-totalbytes"></a>`totalBytes`

```sml
val totalBytes : store -> int
```

`totalBytes st` returns the sum of estimated resident bytes across all materialized cuboids in `st`.

### <a name="val-cuboidcount"></a>`cuboidCount`

```sml
val cuboidCount : store -> int
```

`cuboidCount st` returns the number of materialized cuboids in `st`.

### <a name="val-liststats"></a>`listStats`

```sml
val listStats : store -> cuboid_stats list
```

`listStats st` returns [`cuboid_stats`](#type-cuboid_stats) for every materialized cuboid in `st`.

### <a name="val-advisehru"></a>`adviseHru`

```sml
val adviseHru : {
  dims : (string * int list) list,
  baseFactRows : int,
  bytesPerCell : int,
  budgetBytes : int,
  maxCuboids : int,
  workload : cuboid_id list option
} -> hru_plan
```

`adviseHru spec` runs Harinarayan-Rajaraman-Ullman greedy benefit-per-byte selection over the dimension-level lattice under [`budgetBytes`](#val-budgetbytes) and `maxCuboids`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-advisehru.dims"></a>`dims` | `(string * int list) list` | `(dimRoleName, levelCardinalitiesTopDown)` per dimension. |
| <a name="fld-advisehru.basefactrows"></a>`baseFactRows` | `int` | Cardinality of the base fact table. |
| <a name="fld-advisehru.bytespercell"></a>`bytesPerCell` | `int` | Estimated bytes per stored cuboid cell. |
| <a name="fld-advisehru.budgetbytes"></a>`budgetBytes` | `int` | Strict memory cap for selected cuboids. |
| <a name="fld-advisehru.maxcuboids"></a>`maxCuboids` | `int` | Maximum number of cuboids to select. |
| <a name="fld-advisehru.workload"></a>`workload` | `cuboid_id list option` | Optional weighted query workload; `NONE` weights all lattice nodes uniformly. |

### <a name="val-covers"></a>`covers`

```sml
val covers : cuboid_id * cuboid_id -> bool
```

`covers (cuboidId, requestedId)` is `true` iff `cuboidId` is at least as fine-grained as `requestedId` on every dimension and can roll up to answer `requestedId`.

### <a name="val-findbestcovering"></a>`findBestCovering`

```sml
val findBestCovering : store * string * cuboid_id -> cuboid option
```

`findBestCovering (st, mgName, requestedId)` finds the smallest materialized cuboid in `st` covering `(mgName, requestedId)`.

### <a name="val-findexact"></a>`findExact`

```sml
val findExact : store * string * cuboid_id -> cuboid option
```

`findExact (st, mgName, id)` looks up the exact cuboid `(mgName, id)` in `st`.

### <a name="val-materializecuboid"></a>`materializeCuboid`

```sml
val materializeCuboid : {
  measureGroup : string,
  id : cuboid_id,
  dimKeyCols : (string * int RelCol.col) list,
  measures : CubeSchema.measure_def list,
  source : Rel.t,
  denseThreshold : real
} -> store -> store
```

`materializeCuboid spec st` builds and inserts cuboid `id` from fact/joined [`Rel.t`](../../relation/sig/REL.md#type-t) `source`, automatically choosing [`DenseTile`](#con-densetile) vs. [`SparseCsr`](#con-sparsecsr) and enforcing [`budgetBytes`](#val-budgetbytes).

**Raises** [`StoreError`](#exn-storeerror) if adding the cuboid would exceed [`budgetBytes`](#val-budgetbytes).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-materializecuboid.measuregroup"></a>`measureGroup` | `string` |  |
| <a name="fld-materializecuboid.id"></a>`id` | `cuboid_id` |  |
| <a name="fld-materializecuboid.dimkeycols"></a>`dimKeyCols` | `(string * int RelCol.col) list` |  |
| <a name="fld-materializecuboid.measures"></a>`measures` | `CubeSchema.measure_def list` |  |
| <a name="fld-materializecuboid.source"></a>`source` | `Rel.t` |  |
| <a name="fld-materializecuboid.densethreshold"></a>`denseThreshold` | `real` |  |

### <a name="val-dropcuboid"></a>`dropCuboid`

```sml
val dropCuboid : string * cuboid_id -> store -> store
```

`dropCuboid (mgName, id) st` removes cuboid `(mgName, id)` from `st`.

## Probing, \`RelIvm\` Incremental Refresh &amp; \`RelPlan.backend\_source\` Bridge

### <a name="val-probe"></a>`probe`

```sml
val probe : cuboid * int list * string -> CubeVal.cell_val
```

`probe (c, coords, measureName)` looks up the cell at surrogate `coords` for `measureName` in cuboid `c`.

### <a name="val-rollupfrom"></a>`rollupFrom`

```sml
val rollupFrom : cuboid * (int * int list) list * string -> CubeVal.cell_val
```

`rollupFrom (c, targetCoords, measureName)` aggregates matching entries of covering cuboid `c` into `targetCoords`.

### <a name="val-applydelta"></a>`applyDelta`

```sml
val applyDelta : {
  measureGroup : string,
  dimKeyCols : (string * int RelCol.col) list,
  measures : CubeSchema.measure_def list,
  insertions : Rel.t,
  deletions : Rel.t
} -> store -> store
```

`applyDelta spec st` updates additive cuboids of a measure group with signed fact deltas in O(\|delta\|) via [`RelIvm`](../../relation/str/RelIvm.md).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-applydelta.measuregroup"></a>`measureGroup` | `string` |  |
| <a name="fld-applydelta.dimkeycols"></a>`dimKeyCols` | `(string * int RelCol.col) list` |  |
| <a name="fld-applydelta.measures"></a>`measures` | `CubeSchema.measure_def list` |  |
| <a name="fld-applydelta.insertions"></a>`insertions` | `Rel.t` |  |
| <a name="fld-applydelta.deletions"></a>`deletions` | `Rel.t` |  |

### <a name="val-tobackendsource"></a>`toBackendSource`

```sml
val toBackendSource : cuboid * (string * RelCol.any_col) list * (string * RelCol.any_col) list -> RelPlan.backend_source
```

`toBackendSource (c, dimCols, measureCols)` exports cuboid `c` as a pushdown [`RelPlan.backend_source`](../../relation/sig/REL_PLAN.md#type-backend_source) for [`Rel.fromBackend`](../../relation/sig/REL.md#val-frombackend).

### <a name="val-cuboididtostring"></a>`cuboidIdToString`

```sml
val cuboidIdToString : cuboid_id -> string
```

`cuboidIdToString id` formats `id` canonically for `explain` plans and stats.

---

<sub>Generated by runedoc from lib/cube/cube\_store\_sig.sml; do not edit.</sub>
