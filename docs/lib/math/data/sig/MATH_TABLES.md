# signature MATH_TABLES

[Math Data](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **MATH_TABLES**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 9 of 9 entries documented |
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

Consolidated pure-lookup hooks for optional external PARI/GP mathematical
data packages (`seadata`, `elldata`, `galdata`, `galpol`, `nflistdata`,
`nftables`), bridging [`MathData`](../str/MathData.md) (`lib/math/data`) to pure
`lib/math/{poly,nf,curve}`.

**Equivalents** PARI/GP `datadir`, `seadata`, `elldata`, `galdata`, `galpol`,
`nflistdata`, `nftables`.

## Contents

[Hook types (structurally identical to pure hooks in \`SpecialPoly\`, \`Galois\`, \`NfTables\`, \`Ell\`, \`EllDb\`)](#hook-types-structurally-identical-to-pure-hooks-in-specialpoly-galois-nftables-ell-elldb) &middot;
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
  val <a href="#val-seahook">seaHook</a> : MathData.config -&gt; sea_hook
  val <a href="#val-ellhook">ellHook</a> : MathData.config -&gt; ell_hook
  val <a href="#val-galhook">galHook</a> : MathData.config -&gt; gal_hook
  val <a href="#val-nfhook">nfHook</a> : MathData.config -&gt; nf_hook
end
</pre>

## Hook types (structurally identical to pure hooks in \`SpecialPoly\`, \`Galois\`, \`NfTables\`, \`Ell\`, \`EllDb\`)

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

---

<sub>Generated by runedoc from lib/math/data/math\_tables\_sig.sml; do not edit.</sub>
