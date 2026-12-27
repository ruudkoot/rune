# signature ASTRO_ERROR

[Astronomy and astrophysics (core)](../README.md) &rsaquo; Science and engineering &rsaquo; **ASTRO_ERROR**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 7 of 7 entries documented |
| Tests | not listed |
| Source | [lib/astro/astro\_error\_sig.sml](../../../../lib/astro/astro_error_sig.sml) |

## Synopsis

```sml
signature ASTRO_ERROR
structure AstroError :> ASTRO_ERROR
```

| Implementation |  | Source |
| --- | --- | --- |
| [`AstroError`](../str/AstroError.md) | Structured error diagnostics for `lib/astro*`. | [lib/astro/astro\_error.sml](../../../../lib/astro/astro_error.sml) |

Structured error diagnostics shared across `lib/astro`, `lib/astro/io`,
`lib/astro/ephem`, `lib/astro/healpix`, `lib/astro/plot`, and
`lib/astro/relation`.

**Equivalents** Astropy `astropy.utils.exceptions.AstropyError`; ERFA/SOFA status codes.

## Contents

[Error Categories](#error-categories)

## Interface

<pre>
signature ASTRO_ERROR =
sig
  datatype <a href="#type-error_code">error_code</a> =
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
  type <a href="#type-code">code</a> = error_code
  type <a href="#type-info">info</a> = {
    <a href="#fld-info.code">code</a> : error_code,
    <a href="#fld-info.context">context</a> : string,
    <a href="#fld-info.message">message</a> : string
  }
  exception <a href="#exn-error">Error</a> of info
  val <a href="#val-codetostring">codeToString</a> : error_code -&gt; string
  val <a href="#val-format">format</a> : info -&gt; string
  val <a href="#val-fail">fail</a> : error_code * string -&gt; 'a
end
</pre>

## Error Categories

### <a name="type-error_code"></a>`error_code`

```sml
datatype error_code =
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

Structured failure classification carried by [`Error`](#exn-error).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-invalidargument"></a>`InvalidArgument` |  | Non-finite, out-of-domain, or inconsistent caller input. |
| <a name="con-outofrange"></a>`OutOfRange` |  | Coordinate, pixel index, HDU index, epoch, or table row out of bounds. |
| <a name="con-singulartransform"></a>`SingularTransform` |  | Non-invertible WCS projection, Jacobian, or coordinate matrix. |
| <a name="con-convergencefailure"></a>`ConvergenceFailure` |  | Iterative solver (Kepler, Lambert, WCS inverse, PSF fit, or zAtValue) did not converge. |
| <a name="con-formaterror"></a>`FormatError` |  | Malformed FITS, SPK/DAF, JPL DE, IERS EOP, TLE/OMM, VOTable, MOC, or region syntax. |
| <a name="con-checksummismatch"></a>`ChecksumMismatch` |  | Invalid FITS CHECKSUM/DATASUM or TLE modulo-10 checksum. |
| <a name="con-limitexceeded"></a>`LimitExceeded` |  | Input exceeded a configured [`AstroLimits.t`](../sig/ASTRO_LIMITS.md#type-t) memory, dimension, or iteration cap. |
| <a name="con-unsupportedfeature"></a>`UnsupportedFeature` |  | Unrecognized FITS extension, SPK data type, WCS projection, or schema version. |
| <a name="con-missingdata"></a>`MissingData` |  | Required EOP epoch, SPK body segment, header keyword, or column is absent. |
| <a name="con-ioerror"></a>`IoError` |  | Underlying `ByteSource` / `ByteSink` or file-system read/write failure. |
| <a name="con-solvefailure"></a>`SolveFailure` |  | Blind plate solver could not find a verified astrometric match. |

### <a name="type-code"></a>`code`

```sml
type code = error_code
```

Backwards-compatible alias for [`error_code`](#type-error_code).

### <a name="type-info"></a>`info`

```sml
type info = {
  code : error_code,
  context : string,
  message : string
}
```

Structured diagnostic payload carried by [`Error`](#exn-error).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-info.code"></a>`code` | `error_code` |  |
| <a name="fld-info.context"></a>`context` | `string` |  |
| <a name="fld-info.message"></a>`message` | `string` |  |

### <a name="exn-error"></a>`Error`

```sml
exception Error of info
```

Raised on invalid astronomical inputs, malformed files, convergence failures, or limit breaches.

### <a name="val-codetostring"></a>`codeToString`

```sml
val codeToString : error_code -> string
```

`codeToString c` formats error code `c` as an uppercase ASCII identifier.

### <a name="val-format"></a>`format`

```sml
val format : info -> string
```

`format info` renders a concise diagnostic line for logs and errors.

### <a name="val-fail"></a>`fail`

```sml
val fail : error_code * string -> 'a
```

`fail (c, msg)` raises `Error {code = c, context = "", message = msg}`.

**Raises** [`Error`](#exn-error) unconditionally.

## See also

[`ASTRO_LIMITS`](../sig/ASTRO_LIMITS.md)

---

<sub>Generated by runedoc from lib/astro/astro\_error\_sig.sml; do not edit.</sub>
