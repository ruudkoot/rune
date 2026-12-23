# signature MATH_DATA

[Core Algebra and Algebraic Domains](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **MATH_DATA**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 10 of 10 entries documented |
| Tests | not listed |
| Source | [lib/math/algebra/math\_data\_sig.sml](../../../../../lib/math/algebra/math_data_sig.sml) |

## Synopsis

```sml
signature MATH_DATA
structure MathData :> MATH_DATA
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MathData`](../str/MathData.md) |  | [lib/math/algebra/math\_data.sml](../../../../../lib/math/algebra/math_data.sml) |

Bounded pure-SML reader for PARI/GP external mathematical data packages
(`elldata`, `seadata`, `galdata`, `galpol`, `nflistdata`, `nftables`).

**Equivalents** PARI/GP `datadir`, `read`, `readvec`.

## Contents

[Parsed GP data literals](#parsed-gp-data-literals)

## Interface

<pre>
signature MATH_DATA =
sig
  datatype <a href="#type-datum">datum</a> =
      <a href="#con-dint">DInt</a> of IntInf.int
    | <a href="#con-drat">DRat</a> of Rational.t
    | <a href="#con-dstr">DStr</a> of string
    | <a href="#con-dvec">DVec</a> of datum vector
    | <a href="#con-dvecsmall">DVecSmall</a> of int vector
    | <a href="#con-dvar">DVar</a> of string
    | <a href="#con-dadd">DAdd</a> of datum * datum
    | <a href="#con-dsub">DSub</a> of datum * datum
    | <a href="#con-dmul">DMul</a> of datum * datum
    | <a href="#con-dpow">DPow</a> of datum * int
    | <a href="#con-dneg">DNeg</a> of datum
  datatype <a href="#type-package">package</a> =
      <a href="#con-elldata">EllData</a>
    | <a href="#con-seadata">SeaData</a>
    | <a href="#con-galdata">GalData</a>
    | <a href="#con-galpol">GalPol</a>
    | <a href="#con-nflistdata">NfListData</a>
    | <a href="#con-nftables">NfTables</a>
  type <a href="#type-config">config</a> = {
    <a href="#fld-config.datadir">dataDir</a> : string option,
    <a href="#fld-config.budget">budget</a> : MathBudget.t
  }
  val <a href="#val-defaultconfig">defaultConfig</a> : config
  val <a href="#val-resolvedatadir">resolveDataDir</a> : config -&gt; string option
  val <a href="#val-packagename">packageName</a> : package -&gt; string
  val <a href="#val-haspackage">hasPackage</a> : config * package -&gt; bool
  val <a href="#val-parsedatum">parseDatum</a> : MathBudget.t * string -&gt; datum
  val <a href="#val-loadpackagefile">loadPackageFile</a> : config * package * string -&gt; datum
  val <a href="#val-loadpackagelines">loadPackageLines</a> : config * package * string -&gt; datum list
end
</pre>

## Parsed GP data literals

### <a name="type-datum"></a>`datum`

```sml
datatype datum =
    DInt of IntInf.int
  | DRat of Rational.t
  | DStr of string
  | DVec of datum vector
  | DVecSmall of int vector
  | DVar of string
  | DAdd of datum * datum
  | DSub of datum * datum
  | DMul of datum * datum
  | DPow of datum * int
  | DNeg of datum
```

Minimal AST for plain-text GP literal expressions used across PARI's data packages.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-dint"></a>`DInt` | `IntInf.int` |  |
| <a name="con-drat"></a>`DRat` | `Rational.t` |  |
| <a name="con-dstr"></a>`DStr` | `string` |  |
| <a name="con-dvec"></a>`DVec` | `datum vector` |  |
| <a name="con-dvecsmall"></a>`DVecSmall` | `int vector` |  |
| <a name="con-dvar"></a>`DVar` | `string` |  |
| <a name="con-dadd"></a>`DAdd` | `datum * datum` |  |
| <a name="con-dsub"></a>`DSub` | `datum * datum` |  |
| <a name="con-dmul"></a>`DMul` | `datum * datum` |  |
| <a name="con-dpow"></a>`DPow` | `datum * int` |  |
| <a name="con-dneg"></a>`DNeg` | `datum` |  |

### <a name="type-package"></a>`package`

```sml
datatype package =
    EllData
  | SeaData
  | GalData
  | GalPol
  | NfListData
  | NfTables
```

Named PARI external dataset packages.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-elldata"></a>`EllData` |  |  |
| <a name="con-seadata"></a>`SeaData` |  |  |
| <a name="con-galdata"></a>`GalData` |  |  |
| <a name="con-galpol"></a>`GalPol` |  |  |
| <a name="con-nflistdata"></a>`NfListData` |  |  |
| <a name="con-nftables"></a>`NfTables` |  |  |

### <a name="type-config"></a>`config`

```sml
type config = {
  dataDir : string option,
  budget : MathBudget.t
}
```

Data-directory configuration passed explicitly to database-backed queries.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-config.datadir"></a>`dataDir` | `string option` | Explicit root containing `elldata/`, `seadata/`, etc. |
| <a name="fld-config.budget"></a>`budget` | `MathBudget.t` | Maximum file byte size and parse depth. |

### <a name="val-defaultconfig"></a>`defaultConfig`

```sml
val defaultConfig : config
```

Default configuration checking `RUNE_MATH_DATA` and `PARI_DATADIR` when `dataDir = NONE`.

### <a name="val-resolvedatadir"></a>`resolveDataDir`

```sml
val resolveDataDir : config -> string option
```

`resolveDataDir cfg` resolves the active data root directory, or `NONE` if unavailable.

### <a name="val-packagename"></a>`packageName`

```sml
val packageName : package -> string
```

`packageName pkg` returns the PARI subdirectory name (`"elldata"`, `"seadata"`, etc.).

### <a name="val-haspackage"></a>`hasPackage`

```sml
val hasPackage : config * package -> bool
```

`hasPackage (cfg, pkg)` returns `true` iff the package directory is present and readable.

### <a name="val-parsedatum"></a>`parseDatum`

```sml
val parseDatum : MathBudget.t * string -> datum
```

`parseDatum (bdg, text)` parses a single GP literal expression under `bdg`.

**Raises** [`MathError.Error`](../sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget` on syntax or size violation.

### <a name="val-loadpackagefile"></a>`loadPackageFile`

```sml
val loadPackageFile : config * package * string -> datum
```

`loadPackageFile (cfg, pkg, relPath)` reads and parses `<dataDir>/<pkg>/<relPath>`.

**Raises** [`MathError.Error`](../sig/MATH_ERROR.md#exn-error) with `DataMissing` if absent or `Budget` if oversized.

### <a name="val-loadpackagelines"></a>`loadPackageLines`

```sml
val loadPackageLines : config * package * string -> datum list
```

`loadPackageLines (cfg, pkg, relPath)` reads non-empty lines from `<dataDir>/<pkg>/<relPath>` as data literals.

**Raises** [`MathError.Error`](../sig/MATH_ERROR.md#exn-error) with `DataMissing` or `Budget`.

---

<sub>Generated by runedoc from lib/math/algebra/math\_data\_sig.sml; do not edit.</sub>
