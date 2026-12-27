# signature GIS_LIMITS

[Geospatial and GIS](../README.md) &rsaquo; Geospatial and GIS &rsaquo; **GIS_LIMITS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 10 of 10 entries documented |
| Tests | not listed |
| Source | [lib/gis/gis\_limits\_sig.sml](../../../../lib/gis/gis_limits_sig.sml) |

## Synopsis

```sml
signature GIS_LIMITS
structure GisLimits :> GIS_LIMITS
```

| Implementation |  | Source |
| --- | --- | --- |
| [`GisLimits`](../str/GisLimits.md) | Resource limits and adversarial DoS bounds for lib/gis (docs/plans/lib/gis.md, M3). | [lib/gis/gis\_limits.sml](../../../../lib/gis/gis_limits.sml) |

Resource limits and adversarial DoS bounds for `lib/gis`.

## Interface

<pre>
signature GIS_LIMITS =
sig
  type <a href="#type-limits">limits</a> = {
    <a href="#fld-limits.maxcoords">maxCoords</a> : int,
    <a href="#fld-limits.maxrings">maxRings</a> : int,
    <a href="#fld-limits.maxparts">maxParts</a> : int,
    <a href="#fld-limits.maxnestingdepth">maxNestingDepth</a> : int,
    <a href="#fld-limits.maxinputbytes">maxInputBytes</a> : IntInf.int,
    <a href="#fld-limits.maxgridcells">maxGridCells</a> : int,
    <a href="#fld-limits.maxbuffersegments">maxBufferSegments</a> : int,
    <a href="#fld-limits.maxoverlaynodes">maxOverlayNodes</a> : int
  }
  val <a href="#val-defaults">defaults</a> : limits
  val <a href="#val-strict">strict</a> : limits
  val <a href="#val-unlimited">unlimited</a> : limits
  val <a href="#val-validate">validate</a> : limits -&gt; unit
  val <a href="#val-checkinputbytes">checkInputBytes</a> : limits * IntInf.int -&gt; unit
  val <a href="#val-checkdepth">checkDepth</a> : limits * int -&gt; unit
  val <a href="#val-checkcoords">checkCoords</a> : limits * int -&gt; unit
  val <a href="#val-checkrings">checkRings</a> : limits * int -&gt; unit
  val <a href="#val-checkparts">checkParts</a> : limits * int -&gt; unit
end
</pre>

### <a name="type-limits"></a>`limits`

```sml
type limits = {
  maxCoords : int,
  maxRings : int,
  maxParts : int,
  maxNestingDepth : int,
  maxInputBytes : IntInf.int,
  maxGridCells : int,
  maxBufferSegments : int,
  maxOverlayNodes : int
}
```

Resource caps enforced across geometry codecs, overlays, buffers, and DGGS coverings.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-limits.maxcoords"></a>`maxCoords` | `int` |  |
| <a name="fld-limits.maxrings"></a>`maxRings` | `int` |  |
| <a name="fld-limits.maxparts"></a>`maxParts` | `int` |  |
| <a name="fld-limits.maxnestingdepth"></a>`maxNestingDepth` | `int` |  |
| <a name="fld-limits.maxinputbytes"></a>`maxInputBytes` | `IntInf.int` |  |
| <a name="fld-limits.maxgridcells"></a>`maxGridCells` | `int` |  |
| <a name="fld-limits.maxbuffersegments"></a>`maxBufferSegments` | `int` |  |
| <a name="fld-limits.maxoverlaynodes"></a>`maxOverlayNodes` | `int` |  |

### <a name="val-defaults"></a>`defaults`

```sml
val defaults : limits
```

Production defaults safe inside a 16 MiB fixed-heap VM while supporting large datasets.

**Example** `#maxNestingDepth GisLimits.defaults = 64 andalso #maxInputBytes GisLimits.defaults = IntInf.fromInt 4194304`

### <a name="val-strict"></a>`strict`

```sml
val strict : limits
```

Tighter limits intended for untrusted network endpoints and bomb tests.

**Example** `#maxCoords GisLimits.strict < #maxCoords GisLimits.defaults`

### <a name="val-unlimited"></a>`unlimited`

```sml
val unlimited : limits
```

High-ceiling limits for trusted batch pipelines with 64-bit/arbitrary-precision byte cap.

### <a name="val-validate"></a>`validate`

```sml
val validate : limits -> unit
```

`validate lim` verifies that every cap in `lim` is positive.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidConfig` if any cap is negative or zero.

### <a name="val-checkinputbytes"></a>`checkInputBytes`

```sml
val checkInputBytes : limits * IntInf.int -> unit
```

`checkInputBytes (lim, n)` checks `0 <= n <= #maxInputBytes lim`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidConfig` if `#maxInputBytes lim <= 0`,
`InvalidInput` if `n < 0`, or `LimitExceeded` when `n` exceeds the cap.

### <a name="val-checkdepth"></a>`checkDepth`

```sml
val checkDepth : limits * int -> unit
```

`checkDepth (lim, d)` checks `0 <= d <= #maxNestingDepth lim`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidConfig`, `InvalidInput`, or `LimitExceeded`.

### <a name="val-checkcoords"></a>`checkCoords`

```sml
val checkCoords : limits * int -> unit
```

`checkCoords (lim, n)` checks `0 <= n <= #maxCoords lim`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidConfig`, `InvalidInput`, or `LimitExceeded`.

### <a name="val-checkrings"></a>`checkRings`

```sml
val checkRings : limits * int -> unit
```

`checkRings (lim, n)` checks `0 <= n <= #maxRings lim`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidConfig`, `InvalidInput`, or `LimitExceeded`.

### <a name="val-checkparts"></a>`checkParts`

```sml
val checkParts : limits * int -> unit
```

`checkParts (lim, n)` checks `0 <= n <= #maxParts lim`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidConfig`, `InvalidInput`, or `LimitExceeded`.

## See also

[`GIS_ERROR`](../sig/GIS_ERROR.md)

---

<sub>Generated by runedoc from lib/gis/gis\_limits\_sig.sml; do not edit.</sub>
