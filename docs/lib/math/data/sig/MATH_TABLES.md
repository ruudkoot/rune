# signature MATH_TABLES

[Math Data](../README.md) &rsaquo; Mathematics &rsaquo; **MATH_TABLES**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 22 of 22 entries documented |
| Tests | not listed |
| Source | [lib/math/data/math\_tables\_sig.sml](../../../../../lib/math/data/math_tables_sig.sml) |

## Synopsis

```sml
signature MATH_TABLES
structure MathTables :> MATH_TABLES
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MathTables`](../str/MathTables.md) |  | [lib/math/data/math\_tables.sml](../../../../../lib/math/data/math_tables.sml) |

Consolidated pure-lookup hooks for external mathematical data packages
(PARI/GP `seadata`, `elldata`, `galdata`, `galpol`, `nflistdata`, `nftables`
plus Magma-domain open datasets for Conway polynomials, GAP group libraries,
BKLC code tables, PALP reflexive polytopes, and LMFDB records).

Bridges [`MathData`](../str/MathData.md) (`lib/math/data`) to pure `lib/math/*` libraries so every
Layer 1 mathematical library remains 100% free of `lib/io` and `lib/compress`.

**Equivalents** Magma `ConwayPolynomial`, `SmallGroupDatabase`,
`TransitiveGroupDatabase`, `PrimitiveGroupDatabase`, `BKLC`,
`ReflexivePolytopes`; PARI/GP `seadata`, `elldata`, `galdata`, `galpol`,
`nflistdata`, `nftables`.

## Contents

[PARI table hook types (preserved intact)](#pari-table-hook-types-preserved-intact) &middot;
[Magma open-dataset pure hook types](#magma-open-dataset-pure-hook-types) &middot;
[Hook constructors](#hook-constructors)

## Interface

<pre>
signature MATH_TABLES =
sig
  type <a href="#type-sea_hook">sea_hook</a> = int -&gt; IntInf.int vector vector option
  type <a href="#type-ell_entry_raw">ell_entry_raw</a> = {
    <a href="#fld-ell_entry_raw.name">name</a> : string,
    <a href="#fld-ell_entry_raw.model">model</a> : Rational.t list,
    <a href="#fld-ell_entry_raw.generators">generators</a> : (Rational.t * Rational.t) list
  }
  type <a href="#type-ell_hook">ell_hook</a> = int -&gt; ell_entry_raw list option
  type <a href="#type-gal_hook">gal_hook</a> = {
    <a href="#fld-gal_hook.readbytes">readBytes</a> : string -&gt; Word8Vector.vector option,
    <a href="#fld-gal_hook.readnames">readNames</a> : int -&gt; string vector option,
    <a href="#fld-gal_hook.readpoltext">readPolText</a> : int * int * string -&gt; string option
  }
  type <a href="#type-nf_hook">nf_hook</a> = {
    <a href="#fld-nf_hook.reada5bucket">readA5Bucket</a> : int * int -&gt; (IntInf.int * IntInf.int vector) list option,
    <a href="#fld-nf_hook.readqtexprs">readQtExprs</a> : int * int * IntInf.int -&gt; IntInf.int vector list option,
    <a href="#fld-nf_hook.readnftable">readNfTable</a> : string -&gt; (IntInf.int vector * IntInf.int) list option
  }
  type <a href="#type-conway_hook">conway_hook</a> = IntInf.int * int -&gt; IntInf.int vector option
  type <a href="#type-small_group_hook">small_group_hook</a> = {
    <a href="#fld-small_group_hook.countoforder">countOfOrder</a> : int -&gt; int option,
    <a href="#fld-small_group_hook.loadspec">loadSpec</a> : int * int -&gt; MathData.datum option
  }
  type <a href="#type-perm_db_hook">perm_db_hook</a> = {
    <a href="#fld-perm_db_hook.countofdegree">countOfDegree</a> : int -&gt; int option,
    <a href="#fld-perm_db_hook.loadgens">loadGens</a> : int * int -&gt; {name : string, order : IntInf.int, gens : int vector list} option
  }
  type <a href="#type-bklc_hook">bklc_hook</a> = IntInf.int * int * int -&gt; {
    <a href="#fld-bklc_hook.lowerbound">lowerBound</a> : int,
    <a href="#fld-bklc_hook.upperbound">upperBound</a> : int,
    <a href="#fld-bklc_hook.genrowsopt">genRowsOpt</a> : IntInf.int vector vector option
  } option
  type <a href="#type-polytope_hook">polytope_hook</a> = int * int -&gt; IntInf.int vector vector option
  type <a href="#type-lmfdb_hook">lmfdb_hook</a> = string * string -&gt; (string * string) list option
  val <a href="#val-seahook">seaHook</a> : MathData.config -&gt; sea_hook
  val <a href="#val-ellhook">ellHook</a> : MathData.config -&gt; ell_hook
  val <a href="#val-galhook">galHook</a> : MathData.config -&gt; gal_hook
  val <a href="#val-nfhook">nfHook</a> : MathData.config -&gt; nf_hook
  val <a href="#val-conwayhook">conwayHook</a> : MathData.config -&gt; conway_hook
  val <a href="#val-smallgrouphook">smallGroupHook</a> : MathData.config -&gt; small_group_hook
  val <a href="#val-transgrouphook">transGroupHook</a> : MathData.config -&gt; perm_db_hook
  val <a href="#val-primgrouphook">primGroupHook</a> : MathData.config -&gt; perm_db_hook
  val <a href="#val-bklchook">bklcHook</a> : MathData.config -&gt; bklc_hook
  val <a href="#val-polytopehook">polytopeHook</a> : MathData.config -&gt; polytope_hook
  val <a href="#val-lmfdbhook">lmfdbHook</a> : MathData.config -&gt; lmfdb_hook
end
</pre>

## PARI table hook types (preserved intact)

### <a name="type-sea_hook"></a>`sea_hook`

```sml
type sea_hook = int -> IntInf.int vector vector option
```

Pure `seadata` lookup hook mapping prime level `ell` to coefficient rows of `Phi_ell(X, Y)`.

### <a name="type-ell_entry_raw"></a>`ell_entry_raw`

```sml
type ell_entry_raw = {
  name : string,
  model : Rational.t list,
  generators : (Rational.t * Rational.t) list
}
```

Decoded `elldata` curve record `(name, [a1, a2, a3, a4, a6], [(x, y), ...])`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ell_entry_raw.name"></a>`name` | `string` |  |
| <a name="fld-ell_entry_raw.model"></a>`model` | `Rational.t list` |  |
| <a name="fld-ell_entry_raw.generators"></a>`generators` | `(Rational.t * Rational.t) list` |  |

### <a name="type-ell_hook"></a>`ell_hook`

```sml
type ell_hook = int -> ell_entry_raw list option
```

Pure `elldata` lookup hook mapping conductor `N` to Cremona curve records.

### <a name="type-gal_hook"></a>`gal_hook`

```sml
type gal_hook = {
  readBytes : string -> Word8Vector.vector option,
  readNames : int -> string vector option,
  readPolText : int * int * string -> string option
}
```

Pure `galdata` / `galpol` lookup hook for `Galois`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gal_hook.readbytes"></a>`readBytes` | `string -> Word8Vector.vector option` |  |
| <a name="fld-gal_hook.readnames"></a>`readNames` | `int -> string vector option` |  |
| <a name="fld-gal_hook.readpoltext"></a>`readPolText` | `int * int * string -> string option` |  |

### <a name="type-nf_hook"></a>`nf_hook`

```sml
type nf_hook = {
  readA5Bucket : int * int -> (IntInf.int * IntInf.int vector) list option,
  readQtExprs : int * int * IntInf.int -> IntInf.int vector list option,
  readNfTable : string -> (IntInf.int vector * IntInf.int) list option
}
```

Pure `nflistdata` / `nftables` lookup hook for `NfTables`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nf_hook.reada5bucket"></a>`readA5Bucket` | `int * int -> (IntInf.int * IntInf.int vector) list option` |  |
| <a name="fld-nf_hook.readqtexprs"></a>`readQtExprs` | `int * int * IntInf.int -> IntInf.int vector list option` |  |
| <a name="fld-nf_hook.readnftable"></a>`readNfTable` | `string -> (IntInf.int vector * IntInf.int) list option` |  |

## Magma open-dataset pure hook types

### <a name="type-conway_hook"></a>`conway_hook`

```sml
type conway_hook = IntInf.int * int -> IntInf.int vector option
```

Pure Conway polynomial lookup hook mapping `(p, n)` to ascending `F_p` coefficients of `C_{p,n}(t)`.

### <a name="type-small_group_hook"></a>`small_group_hook`

```sml
type small_group_hook = {
  countOfOrder : int -> int option,
  loadSpec : int * int -> MathData.datum option
}
```

Pure SmallGroups lookup hook mapping `(order, id)` to a PC/permutation group presentation payload.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-small_group_hook.countoforder"></a>`countOfOrder` | `int -> int option` |  |
| <a name="fld-small_group_hook.loadspec"></a>`loadSpec` | `int * int -> MathData.datum option` |  |

### <a name="type-perm_db_hook"></a>`perm_db_hook`

```sml
type perm_db_hook = {
  countOfDegree : int -> int option,
  loadGens : int * int -> {name : string, order : IntInf.int, gens : int vector list} option
}
```

Pure TransitiveGroups / PrimitiveGroups lookup hook mapping `(degree, id)` to permutation generator images.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-perm_db_hook.countofdegree"></a>`countOfDegree` | `int -> int option` |  |
| <a name="fld-perm_db_hook.loadgens"></a>`loadGens` | `int * int -> {name : string, order : IntInf.int, gens : int vector list} option` |  |

### <a name="type-bklc_hook"></a>`bklc_hook`

```sml
type bklc_hook = IntInf.int * int * int -> {
  lowerBound : int,
  upperBound : int,
  genRowsOpt : IntInf.int vector vector option
} option
```

Pure BKLC linear-code table hook mapping `(q, n, k)` to `(lowerDist, upperDist, generatorRowsOpt)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bklc_hook.lowerbound"></a>`lowerBound` | `int` |  |
| <a name="fld-bklc_hook.upperbound"></a>`upperBound` | `int` |  |
| <a name="fld-bklc_hook.genrowsopt"></a>`genRowsOpt` | `IntInf.int vector vector option` |  |

### <a name="type-polytope_hook"></a>`polytope_hook`

```sml
type polytope_hook = int * int -> IntInf.int vector vector option
```

Pure PALP / Kreuzer-Skarke reflexive polytope lookup hook mapping `(dim, id)` to integer vertex rows.

### <a name="type-lmfdb_hook"></a>`lmfdb_hook`

```sml
type lmfdb_hook = string * string -> (string * string) list option
```

Pure LMFDB record lookup hook mapping `(collection, label)` to parsed TSV/key-value fields.

## Hook constructors

### <a name="val-seahook"></a>`seaHook`

```sml
val seaHook : MathData.config -> sea_hook
```

`seaHook cfg` returns a bounded `seadata` lookup hook backed by `cfg`.

### <a name="val-ellhook"></a>`ellHook`

```sml
val ellHook : MathData.config -> ell_hook
```

`ellHook cfg` returns a bounded `elldata` lookup hook backed by `cfg`.

### <a name="val-galhook"></a>`galHook`

```sml
val galHook : MathData.config -> gal_hook
```

`galHook cfg` returns a bounded `galdata`/`galpol` lookup hook backed by `cfg`.

### <a name="val-nfhook"></a>`nfHook`

```sml
val nfHook : MathData.config -> nf_hook
```

`nfHook cfg` returns a bounded `nflistdata`/`nftables` lookup hook backed by `cfg`.

### <a name="val-conwayhook"></a>`conwayHook`

```sml
val conwayHook : MathData.config -> conway_hook
```

`conwayHook cfg` returns a bounded Conway-polynomial lookup hook backed by `cfg`.

### <a name="val-smallgrouphook"></a>`smallGroupHook`

```sml
val smallGroupHook : MathData.config -> small_group_hook
```

`smallGroupHook cfg` returns a bounded GAP-format `smallgrp` lookup hook backed by `cfg`.

### <a name="val-transgrouphook"></a>`transGroupHook`

```sml
val transGroupHook : MathData.config -> perm_db_hook
```

`transGroupHook cfg` returns a bounded GAP-format `transgrp` lookup hook backed by `cfg`.

### <a name="val-primgrouphook"></a>`primGroupHook`

```sml
val primGroupHook : MathData.config -> perm_db_hook
```

`primGroupHook cfg` returns a bounded GAP-format `primgrp` lookup hook backed by `cfg`.

### <a name="val-bklchook"></a>`bklcHook`

```sml
val bklcHook : MathData.config -> bklc_hook
```

`bklcHook cfg` returns a bounded BKLC code-table lookup hook backed by `cfg`.

### <a name="val-polytopehook"></a>`polytopeHook`

```sml
val polytopeHook : MathData.config -> polytope_hook
```

`polytopeHook cfg` returns a bounded PALP reflexive-polytope lookup hook backed by `cfg`.

### <a name="val-lmfdbhook"></a>`lmfdbHook`

```sml
val lmfdbHook : MathData.config -> lmfdb_hook
```

`lmfdbHook cfg` returns a bounded LMFDB table lookup hook backed by `cfg`.

---

<sub>Generated by runedoc from lib/math/data/math\_tables\_sig.sml; do not edit.</sub>
