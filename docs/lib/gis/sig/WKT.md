# signature WKT

[Geospatial and GIS](../README.md) &rsaquo; Geospatial and GIS &rsaquo; **WKT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 10 of 10 entries documented |
| Tests | not listed |
| Source | [lib/gis/wkt\_sig.sml](../../../../lib/gis/wkt_sig.sml) |

## Synopsis

```sml
signature WKT
structure Wkt :> WKT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Wkt`](../str/Wkt.md) | OGC WKT 1.2, ISO 13249-3, and PostGIS EWKT parser and pretty-printer (docs/plans/lib/gis.md, M3). | [lib/gis/wkt.sml](../../../../lib/gis/wkt.sml) |

OGC WKT 1.2, ISO 13249-3, and PostGIS EWKT parser and pretty-printer for `lib/gis`.

## Interface

<pre>
signature WKT =
sig
  type <a href="#type-parse_options">parse_options</a> = {
    <a href="#fld-parse_options.limits">limits</a> : GisLimits.limits,
    <a href="#fld-parse_options.arcsegments">arcSegments</a> : int,
    <a href="#fld-parse_options.arctolerance">arcTolerance</a> : real option
  }
  type <a href="#type-write_options">write_options</a> = {
    <a href="#fld-write_options.precision">precision</a> : int,
    <a href="#fld-write_options.ewkt">ewkt</a> : bool,
    <a href="#fld-write_options.prettywidth">prettyWidth</a> : int option
  }
  val <a href="#val-defaultparseoptions">defaultParseOptions</a> : parse_options
  val <a href="#val-defaultwriteoptions">defaultWriteOptions</a> : write_options
  val <a href="#val-fromstring">fromString</a> : string -&gt; GeoGeom.t
  val <a href="#val-fromstringwith">fromStringWith</a> : parse_options -&gt; string -&gt; GeoGeom.t
  val <a href="#val-tostring">toString</a> : GeoGeom.t -&gt; string
  val <a href="#val-tostringwith">toStringWith</a> : write_options -&gt; GeoGeom.t -&gt; string
  val <a href="#val-todoc">toDoc</a> : write_options -&gt; GeoGeom.t -&gt; unit Pretty.doc
  val <a href="#val-topretty">toPretty</a> : int -&gt; GeoGeom.t -&gt; string
end
</pre>

### <a name="type-parse_options"></a>`parse_options`

```sml
type parse_options = {
  limits : GisLimits.limits,
  arcSegments : int,
  arcTolerance : real option
}
```

Configuration options for WKT/EWKT parsing and ISO curve linearization.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-parse_options.limits"></a>`limits` | `GisLimits.limits` |  |
| <a name="fld-parse_options.arcsegments"></a>`arcSegments` | `int` |  |
| <a name="fld-parse_options.arctolerance"></a>`arcTolerance` | `real option` |  |

### <a name="type-write_options"></a>`write_options`

```sml
type write_options = {
  precision : int,
  ewkt : bool,
  prettyWidth : int option
}
```

Configuration options for WKT/EWKT formatting.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-write_options.precision"></a>`precision` | `int` |  |
| <a name="fld-write_options.ewkt"></a>`ewkt` | `bool` |  |
| <a name="fld-write_options.prettywidth"></a>`prettyWidth` | `int option` |  |

### <a name="val-defaultparseoptions"></a>`defaultParseOptions`

```sml
val defaultParseOptions : parse_options
```

Default parser options using [`GisLimits.defaults`](../sig/GIS_LIMITS.md#val-defaults) and `16` arc segments per quadrant.

**Example** `#arcSegments Wkt.defaultParseOptions = 16`

### <a name="val-defaultwriteoptions"></a>`defaultWriteOptions`

```sml
val defaultWriteOptions : write_options
```

Default writer options with 15 significant digits, EWKT SRID prefix enabled, and compact single-line output.

**Example** `#precision Wkt.defaultWriteOptions = 15 andalso #ewkt Wkt.defaultWriteOptions`

### <a name="val-fromstring"></a>`fromString`

```sml
val fromString : string -> GeoGeom.t
```

`fromString s` parses WKT/EWKT text `s` using [`defaultParseOptions`](#val-defaultparseoptions).

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) on syntax errors, non-finite numbers, or limit violations.

**Example** `GeoGeom.geomTypeName (Wkt.fromString "POINT (1 2)") = "Point"`

### <a name="val-fromstringwith"></a>`fromStringWith`

```sml
val fromStringWith : parse_options -> string -> GeoGeom.t
```

`fromStringWith opts s` parses WKT/EWKT text `s` under explicit `opts`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) on invalid WKT, non-finite numeric literals, or exceeded limits.

**Example** `#srid (Wkt.fromStringWith Wkt.defaultParseOptions "SRID=4326;POINT (10 20)") = SOME 4326`

### <a name="val-tostring"></a>`toString`

```sml
val toString : GeoGeom.t -> string
```

`toString g` formats geometry `g` as compact WKT (or EWKT when `srid` is `SOME _`).

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) if `g` contains non-finite coordinates.

**Example** `Wkt.toString (GeoGeom.point (GeoGeom.xy (1.0, 2.0))) = "POINT (1 2)"`

### <a name="val-tostringwith"></a>`toStringWith`

```sml
val toStringWith : write_options -> GeoGeom.t -> string
```

`toStringWith opts g` formats `g` according to `opts`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) if `g` contains non-finite coordinates or invalid precision.

### <a name="val-todoc"></a>`toDoc`

```sml
val toDoc : write_options -> GeoGeom.t -> unit Pretty.doc
```

`toDoc opts g` builds a [`Pretty.doc`](../../pretty/sig/PRETTY.md#type-doc) representation of `g` for width-aware layout.

### <a name="val-topretty"></a>`toPretty`

```sml
val toPretty : int -> GeoGeom.t -> string
```

`toPretty width g` formats `g` laid out to target column `width`.

**Example** `String.isPrefix "POLYGON" (Wkt.toPretty 24 (Wkt.fromString "POLYGON ((0 0, 10 0, 10 10, 0 10, 0 0))"))`

## See also

[`GEO_GEOM`](../sig/GEO_GEOM.md), [`GIS_LIMITS`](../sig/GIS_LIMITS.md), [`WKB`](../sig/WKB.md)

---

<sub>Generated by runedoc from lib/gis/wkt\_sig.sml; do not edit.</sub>
