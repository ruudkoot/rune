# signature ASTRO_ERROR

[Astronomy and astrophysics](../README.md) &rsaquo; Science and engineering &rsaquo; **ASTRO_ERROR**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 8 of 8 entries documented |
| Tests | not listed |
| Source | [lib/astro/astro\_error\_sig.sml](../../../../lib/astro/astro_error_sig.sml) |

## Synopsis

```sml
signature ASTRO_ERROR
structure AstroError :> ASTRO_ERROR
```

| Implementation |  | Source |
| --- | --- | --- |
| [`AstroError`](../str/AstroError.md) | Structured error diagnostics and unified pre-allocation DoS resource limits. | [lib/astro/astro\_error.sml](../../../../lib/astro/astro_error.sml) |

Structured error diagnostics and unified pre-allocation DoS resource limits
shared across `lib/astro`, `lib/astro/plot`, and `lib/astro/relation`.

## Contents

[Error Categories](#error-categories) &middot;
[Pre-Allocation &amp; Parsing Resource Limits](#pre-allocation--parsing-resource-limits)

## Interface

<pre>
signature ASTRO_ERROR =
sig
  datatype <a href="#type-code">code</a> =
      <a href="#con-invalidargument">InvalidArgument</a>
    | <a href="#con-outofrange">OutOfRange</a>
    | <a href="#con-singulartransform">SingularTransform</a>
    | <a href="#con-convergencefailure">ConvergenceFailure</a>
    | <a href="#con-formaterror">FormatError</a>
    | <a href="#con-checksummismatch">ChecksumMismatch</a>
    | <a href="#con-limitexceeded">LimitExceeded</a>
    | <a href="#con-unsupportedfeature">UnsupportedFeature</a>
    | <a href="#con-missingdata">MissingData</a>
    | <a href="#con-ioerror">IoError</a>
    | <a href="#con-solvefailure">SolveFailure</a>
  exception <a href="#exn-astroerror">AstroError</a> of {
    <a href="#fld-astroerror.code">code</a> : code,
    <a href="#fld-astroerror.context">context</a> : string,
    <a href="#fld-astroerror.message">message</a> : string
  }
  type <a href="#type-limits">limits</a> = {
    <a href="#fld-limits.maxfilebytes">maxFileBytes</a> : IntInf.int,
    <a href="#fld-limits.maxheadercards">maxHeaderCards</a> : int,
    <a href="#fld-limits.maxhdus">maxHdus</a> : int,
    <a href="#fld-limits.maxaxes">maxAxes</a> : int,
    <a href="#fld-limits.maxelements">maxElements</a> : IntInf.int,
    <a href="#fld-limits.maxheapbytes">maxHeapBytes</a> : IntInf.int,
    <a href="#fld-limits.maxtilebytes">maxTileBytes</a> : int,
    <a href="#fld-limits.maxtablerows">maxTableRows</a> : int,
    <a href="#fld-limits.maxtablecols">maxTableCols</a> : int,
    <a href="#fld-limits.maxspksegments">maxSpkSegments</a> : int,
    <a href="#fld-limits.maxmocranges">maxMocRanges</a> : int,
    <a href="#fld-limits.maxsources">maxSources</a> : int,
    <a href="#fld-limits.maxxmldepth">maxXmlDepth</a> : int
  }
  val <a href="#val-defaultlimits">defaultLimits</a> : limits
  val <a href="#val-strictlimits">strictLimits</a> : limits
  val <a href="#val-codetostring">codeToString</a> : code -&gt; string
  val <a href="#val-format">format</a> : {<a href="#fld-format.code">code</a> : code, <a href="#fld-format.context">context</a> : string, <a href="#fld-format.message">message</a> : string} -&gt; string
  val <a href="#val-validatelimits">validateLimits</a> : limits -&gt; unit
end
</pre>

## Error Categories

### <a name="type-code"></a>`code`

```sml
datatype code =
    InvalidArgument
  | OutOfRange
  | SingularTransform
  | ConvergenceFailure
  | FormatError
  | ChecksumMismatch
  | LimitExceeded
  | UnsupportedFeature
  | MissingData
  | IoError
  | SolveFailure
```

Structured failure classification carried by [`AstroError`](#exn-astroerror).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-invalidargument"></a>`InvalidArgument` |  | Non-finite, out-of-domain, or inconsistent caller input. |
| <a name="con-outofrange"></a>`OutOfRange` |  | Coordinate, pixel index, HDU index, epoch, or table row out of bounds. |
| <a name="con-singulartransform"></a>`SingularTransform` |  | Non-invertible WCS projection, Jacobian, or coordinate matrix. |
| <a name="con-convergencefailure"></a>`ConvergenceFailure` |  | Iterative solver (Kepler, Lambert, WCS inverse, PSF fit, or zAtValue) did not converge. |
| <a name="con-formaterror"></a>`FormatError` |  | Malformed FITS, SPK/DAF, JPL DE, IERS EOP, TLE/OMM, VOTable, MOC, or region syntax. |
| <a name="con-checksummismatch"></a>`ChecksumMismatch` |  | Invalid FITS CHECKSUM/DATASUM or TLE modulo-10 checksum. |
| <a name="con-limitexceeded"></a>`LimitExceeded` |  | Input exceeded a configured [`limits`](#type-limits) memory, dimension, or iteration cap. |
| <a name="con-unsupportedfeature"></a>`UnsupportedFeature` |  | Unrecognized FITS extension, SPK data type, WCS projection, or schema version. |
| <a name="con-missingdata"></a>`MissingData` |  | Required EOP epoch, SPK body segment, header keyword, or column is absent. |
| <a name="con-ioerror"></a>`IoError` |  | Underlying `ByteSource` / `ByteSink` or file-system read/write failure. |
| <a name="con-solvefailure"></a>`SolveFailure` |  | Blind plate solver could not find a verified astrometric match. |

### <a name="exn-astroerror"></a>`AstroError`

```sml
exception AstroError of {
  code : code,
  context : string,
  message : string
}
```

Raised on invalid astronomical inputs, malformed files, convergence failures, or limit breaches.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-astroerror.code"></a>`code` | `code` |  |
| <a name="fld-astroerror.context"></a>`context` | `string` |  |
| <a name="fld-astroerror.message"></a>`message` | `string` |  |

## Pre-Allocation &amp; Parsing Resource Limits

### <a name="type-limits"></a>`limits`

```sml
type limits = {
  maxFileBytes : IntInf.int,
  maxHeaderCards : int,
  maxHdus : int,
  maxAxes : int,
  maxElements : IntInf.int,
  maxHeapBytes : IntInf.int,
  maxTileBytes : int,
  maxTableRows : int,
  maxTableCols : int,
  maxSpkSegments : int,
  maxMocRanges : int,
  maxSources : int,
  maxXmlDepth : int
}
```

Bounded DoS limits enforced before bulk allocation across all parsers and solvers.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-limits.maxfilebytes"></a>`maxFileBytes` | `IntInf.int` | Maximum total byte length read into memory (`default: 512 MiB`). |
| <a name="fld-limits.maxheadercards"></a>`maxHeaderCards` | `int` | Maximum 80-byte FITS header cards per HDU (`default: 65536`). |
| <a name="fld-limits.maxhdus"></a>`maxHdus` | `int` | Maximum HDUs inspected or loaded per FITS file (`default: 4096`). |
| <a name="fld-limits.maxaxes"></a>`maxAxes` | `int` | Maximum FITS array rank `NAXIS` (`default: 16`). |
| <a name="fld-limits.maxelements"></a>`maxElements` | `IntInf.int` | Maximum array elements materialized in one [`FitsArray.t`](../sig/FITS_ARRAY.md#type-t) (`default: 67108864`). |
| <a name="fld-limits.maxheapbytes"></a>`maxHeapBytes` | `IntInf.int` | Maximum FITS `BINTABLE` VLA heap bytes (`default: 128 MiB`). |
| <a name="fld-limits.maxtilebytes"></a>`maxTileBytes` | `int` | Maximum uncompressed single FITS tile byte size (`default: 32 MiB`). |
| <a name="fld-limits.maxtablerows"></a>`maxTableRows` | `int` | Maximum rows materialized in one [`FitsTable.t`](../sig/FITS_TABLE.md#type-t) or VOTable (`default: 2000000`). |
| <a name="fld-limits.maxtablecols"></a>`maxTableCols` | `int` | Maximum columns in one FITS or VOTable (`default: 2048`). |
| <a name="fld-limits.maxspksegments"></a>`maxSpkSegments` | `int` | Maximum SPK/DAF segments indexed per kernel (`default: 16384`). |
| <a name="fld-limits.maxmocranges"></a>`maxMocRanges` | `int` | Maximum disjoint intervals in one [`AstroMoc`](../str/AstroMoc.md) (`default: 2000000`). |
| <a name="fld-limits.maxsources"></a>`maxSources` | `int` | Maximum detected sources or plate-solve catalog stars (`default: 500000`). |
| <a name="fld-limits.maxxmldepth"></a>`maxXmlDepth` | `int` | Maximum nesting depth for VOTable / OMM XML parsing (`default: 128`). |

### <a name="val-defaultlimits"></a>`defaultLimits`

```sml
val defaultLimits : limits
```

Production default limits suitable for observatory images, catalogs, and JPL kernels.

### <a name="val-strictlimits"></a>`strictLimits`

```sml
val strictLimits : limits
```

Tight limits suitable for untrusted network or multi-tenant file inspection (`16 MiB` caps).

### <a name="val-codetostring"></a>`codeToString`

```sml
val codeToString : code -> string
```

`codeToString c` formats error code `c` as an uppercase ASCII identifier.

### <a name="val-format"></a>`format`

```sml
val format : {code : code, context : string, message : string} -> string
```

`format {code, context, message}` renders a concise diagnostic line for logs and errors.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-format.code"></a>`code` | `code` |  |
| <a name="fld-format.context"></a>`context` | `string` |  |
| <a name="fld-format.message"></a>`message` | `string` |  |

### <a name="val-validatelimits"></a>`validateLimits`

```sml
val validateLimits : limits -> unit
```

`validateLimits lim` raises [`AstroError`](#exn-astroerror) ([`InvalidArgument`](#con-invalidargument)) if any bound in `lim` is non-positive.

---

<sub>Generated by runedoc from lib/astro/astro\_error\_sig.sml; do not edit.</sub>
