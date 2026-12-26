# signature GIS_ERROR

[Geospatial and GIS](../README.md) &rsaquo; Geospatial and GIS &rsaquo; **GIS_ERROR**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 8 of 8 entries documented |
| Tests | not listed |
| Source | [lib/gis/gis\_error\_sig.sml](../../../../lib/gis/gis_error_sig.sml) |

## Synopsis

```sml
signature GIS_ERROR
structure GisError :> GIS_ERROR
```

| Implementation |  | Source |
| --- | --- | --- |
| [`GisError`](../str/GisError.md) | Structured error codes and exceptions for lib/gis (docs/plans/lib/gis.md, M3). | [lib/gis/gis\_error.sml](../../../../lib/gis/gis_error.sml) |

Structured error codes and exceptions for `lib/gis`.

## Interface

<pre>
signature GIS_ERROR =
sig
  datatype <a href="#type-error_code">error_code</a> =
      <a href="#con-invalidgeometry">InvalidGeometry</a>
    | <a href="#con-invalidwkt">InvalidWkt</a>
    | <a href="#con-invalidwkb">InvalidWkb</a>
    | <a href="#con-invalidcrs">InvalidCrs</a>
    | <a href="#con-projectiondomain">ProjectionDomain</a>
    | <a href="#con-datumunsupported">DatumUnsupported</a>
    | <a href="#con-invalidgridcell">InvalidGridCell</a>
    | <a href="#con-topologyerror">TopologyError</a>
    | <a href="#con-limitexceeded">LimitExceeded</a>
    | <a href="#con-formaterror">FormatError</a>
    | <a href="#con-invalidconfig">InvalidConfig</a>
    | <a href="#con-invalidinput">InvalidInput</a>
  type <a href="#type-error">error</a> = {
    <a href="#fld-error.code">code</a> : error_code,
    <a href="#fld-error.message">message</a> : string,
    <a href="#fld-error.detail">detail</a> : string option
  }
  exception <a href="#exn-giserror">GisError</a> of error
  val <a href="#val-codename">codeName</a> : error_code -&gt; string
  val <a href="#val-tostring">toString</a> : error -&gt; string
  val <a href="#val-exntostring">exnToString</a> : exn -&gt; string
  val <a href="#val-fail">fail</a> : error_code * string -&gt; 'a
  val <a href="#val-faildetail">failDetail</a> : error_code * string * string -&gt; 'a
end
</pre>

### <a name="type-error_code"></a>`error_code`

```sml
datatype error_code =
    InvalidGeometry
  | InvalidWkt
  | InvalidWkb
  | InvalidCrs
  | ProjectionDomain
  | DatumUnsupported
  | InvalidGridCell
  | TopologyError
  | LimitExceeded
  | FormatError
  | InvalidConfig
  | InvalidInput
```

Machine-readable classification of geospatial errors across `lib/gis`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-invalidgeometry"></a>`InvalidGeometry` |  | Malformed, empty where disallowed, or topologically invalid geometry. |
| <a name="con-invalidwkt"></a>`InvalidWkt` |  | Syntax, token, or numeric error in WKT/EWKT text. |
| <a name="con-invalidwkb"></a>`InvalidWkb` |  | Truncated, malformed, or unsupported WKB/EWKB/GPKG binary payload. |
| <a name="con-invalidcrs"></a>`InvalidCrs` |  | Unknown, malformed, or mismatched coordinate reference system. |
| <a name="con-projectiondomain"></a>`ProjectionDomain` |  | Coordinate outside the valid mathematical domain of a projection. |
| <a name="con-datumunsupported"></a>`DatumUnsupported` |  | Unsupported datum transformation or shift grid. |
| <a name="con-invalidgridcell"></a>`InvalidGridCell` |  | Malformed or out-of-range DGGS cell identifier or coordinate. |
| <a name="con-topologyerror"></a>`TopologyError` |  | Planar or spherical topological operation failure. |
| <a name="con-limitexceeded"></a>`LimitExceeded` |  | Input or intermediate allocation exceeded [`GisLimits.limits`](../sig/GIS_LIMITS.md#type-limits). |
| <a name="con-formaterror"></a>`FormatError` |  | Malformed external format or polyline encoding. |
| <a name="con-invalidconfig"></a>`InvalidConfig` |  | Invalid limits or configuration parameter. |
| <a name="con-invalidinput"></a>`InvalidInput` |  | Negative count or invalid scalar input argument. |

### <a name="type-error"></a>`error`

```sml
type error = {
  code : error_code,
  message : string,
  detail : string option
}
```

Structured diagnostic payload carried by [`GisError`](#exn-giserror).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-error.code"></a>`code` | `error_code` |  |
| <a name="fld-error.message"></a>`message` | `string` |  |
| <a name="fld-error.detail"></a>`detail` | `string option` |  |

### <a name="exn-giserror"></a>`GisError`

```sml
exception GisError of error
```

Raised on geospatial parse, validation, projection, topology, or limit failures.

### <a name="val-codename"></a>`codeName`

```sml
val codeName : error_code -> string
```

`codeName c` returns the canonical constructor name for `c`.

**Example** `GisError.codeName GisError.InvalidWkt = "InvalidWkt"`

### <a name="val-tostring"></a>`toString`

```sml
val toString : error -> string
```

`toString err` formats an error record `{code, message, detail}` as a single-line diagnostic.

**Example** `GisError.toString {code = GisError.InvalidWkb, message = "truncated", detail = NONE} = "InvalidWkb: truncated"`

### <a name="val-exntostring"></a>`exnToString`

```sml
val exnToString : exn -> string
```

`exnToString ex` formats `ex` using [`toString`](#val-tostring) for [`GisError`](#exn-giserror) and [`General.exnMessage`](../../basis/sig/GENERAL.md#val-exnmessage) otherwise.

**Example** `GisError.exnToString (GisError.GisError {code = GisError.FormatError, message = "bad", detail = SOME "offset 2"}) = "FormatError: bad (offset 2)"`

### <a name="val-fail"></a>`fail`

```sml
val fail : error_code * string -> 'a
```

`fail (c, msg)` raises `GisError {code = c, message = msg, detail = NONE}`.

**Raises** [`GisError`](#exn-giserror) always.

### <a name="val-faildetail"></a>`failDetail`

```sml
val failDetail : error_code * string * string -> 'a
```

`failDetail (c, msg, det)` raises `GisError {code = c, message = msg, detail = SOME det}`.

**Raises** [`GisError`](#exn-giserror) always.

## See also

[`GIS_LIMITS`](../sig/GIS_LIMITS.md), [`GEO_GEOM`](../sig/GEO_GEOM.md)

---

<sub>Generated by runedoc from lib/gis/gis\_error\_sig.sml; do not edit.</sub>
