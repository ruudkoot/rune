# signature WKB

[Geospatial and GIS](../README.md) &rsaquo; Geospatial and GIS &rsaquo; **WKB**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 12 of 12 entries documented |
| Tests | not listed |
| Source | [lib/gis/wkb\_sig.sml](../../../../lib/gis/wkb_sig.sml) |

## Synopsis

```sml
signature WKB
structure Wkb :> WKB
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Wkb`](../str/Wkb.md) | ISO WKB, PostGIS EWKB, and OGC GeoPackage StandardBinary WKB codec (docs/plans/lib/gis.md, M3). | [lib/gis/wkb.sml](../../../../lib/gis/wkb.sml) |

ISO WKB, PostGIS EWKB, and OGC GeoPackage StandardBinary WKB codec for `lib/gis`.

## Interface

<pre>
signature WKB =
sig
  datatype <a href="#type-byte_order">byte_order</a> = datatype Binary.order
  type <a href="#type-decode_options">decode_options</a> = {
    <a href="#fld-decode_options.limits">limits</a> : GisLimits.limits,
    <a href="#fld-decode_options.arcsegments">arcSegments</a> : int,
    <a href="#fld-decode_options.arctolerance">arcTolerance</a> : real option
  }
  type <a href="#type-gpkg_decoded">gpkg_decoded</a> = {
    <a href="#fld-gpkg_decoded.srid">srid</a> : int,
    <a href="#fld-gpkg_decoded.envelope">envelope</a> : GeoGeom.bbox option,
    <a href="#fld-gpkg_decoded.zrange">zRange</a> : (real * real) option,
    <a href="#fld-gpkg_decoded.mrange">mRange</a> : (real * real) option,
    <a href="#fld-gpkg_decoded.empty">empty</a> : bool,
    <a href="#fld-gpkg_decoded.geom">geom</a> : GeoGeom.t
  }
  val <a href="#val-defaultdecodeoptions">defaultDecodeOptions</a> : decode_options
  val <a href="#val-decode">decode</a> : Word8Vector.vector -&gt; GeoGeom.t
  val <a href="#val-decodewith">decodeWith</a> : decode_options -&gt; Word8Vector.vector -&gt; GeoGeom.t
  val <a href="#val-encode">encode</a> : GeoGeom.t -&gt; Word8Vector.vector
  val <a href="#val-encodeiso">encodeIso</a> : byte_order -&gt; GeoGeom.t -&gt; Word8Vector.vector
  val <a href="#val-encodeewkb">encodeEwkb</a> : byte_order -&gt; GeoGeom.t -&gt; Word8Vector.vector
  val <a href="#val-decodegeopackage">decodeGeoPackage</a> : Word8Vector.vector -&gt; gpkg_decoded
  val <a href="#val-decodegeopackagewith">decodeGeoPackageWith</a> : decode_options -&gt; Word8Vector.vector -&gt; gpkg_decoded
  val <a href="#val-encodegeopackage">encodeGeoPackage</a> : {<a href="#fld-encodegeopackage.order">order</a> : byte_order, <a href="#fld-encodegeopackage.includeenvelope">includeEnvelope</a> : bool} -&gt; GeoGeom.t -&gt; Word8Vector.vector
end
</pre>

### <a name="type-byte_order"></a>`byte_order`

```sml
datatype byte_order = datatype Binary.order
```

Byte order of serialized multi-byte numbers (aliased to [`Binary.order`](../../binary/sig/BINARY.md#type-order)).

### <a name="type-decode_options"></a>`decode_options`

```sml
type decode_options = {
  limits : GisLimits.limits,
  arcSegments : int,
  arcTolerance : real option
}
```

Configuration options for WKB decoding and ISO curve linearization.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decode_options.limits"></a>`limits` | `GisLimits.limits` |  |
| <a name="fld-decode_options.arcsegments"></a>`arcSegments` | `int` |  |
| <a name="fld-decode_options.arctolerance"></a>`arcTolerance` | `real option` |  |

### <a name="type-gpkg_decoded"></a>`gpkg_decoded`

```sml
type gpkg_decoded = {
  srid : int,
  envelope : GeoGeom.bbox option,
  zRange : (real * real) option,
  mRange : (real * real) option,
  empty : bool,
  geom : GeoGeom.t
}
```

Decoded OGC GeoPackage StandardBinary WKB container with header metadata.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gpkg_decoded.srid"></a>`srid` | `int` |  |
| <a name="fld-gpkg_decoded.envelope"></a>`envelope` | `GeoGeom.bbox option` |  |
| <a name="fld-gpkg_decoded.zrange"></a>`zRange` | `(real * real) option` |  |
| <a name="fld-gpkg_decoded.mrange"></a>`mRange` | `(real * real) option` |  |
| <a name="fld-gpkg_decoded.empty"></a>`empty` | `bool` |  |
| <a name="fld-gpkg_decoded.geom"></a>`geom` | `GeoGeom.t` |  |

### <a name="val-defaultdecodeoptions"></a>`defaultDecodeOptions`

```sml
val defaultDecodeOptions : decode_options
```

Default decoder options using [`GisLimits.defaults`](../sig/GIS_LIMITS.md#val-defaults) and `16` arc segments per quadrant.

**Example** `#arcSegments Wkb.defaultDecodeOptions = 16`

### <a name="val-decode"></a>`decode`

```sml
val decode : Word8Vector.vector -> GeoGeom.t
```

`decode bytes` decodes ISO WKB, PostGIS EWKB, or GeoPackage binary WKB using [`defaultDecodeOptions`](#val-defaultdecodeoptions).

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) on malformed headers, truncated payloads, or exceeded limits.

**Example** `GeoGeom.geomTypeName (Wkb.decode (Wkb.encode (GeoGeom.point (GeoGeom.xy (1.0, 2.0))))) = "Point"`

### <a name="val-decodewith"></a>`decodeWith`

```sml
val decodeWith : decode_options -> Word8Vector.vector -> GeoGeom.t
```

`decodeWith opts bytes` decodes ISO WKB, PostGIS EWKB, or GeoPackage WKB under explicit `opts`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) on invalid WKB or pre-allocation limit/bounds violations.

### <a name="val-encode"></a>`encode`

```sml
val encode : GeoGeom.t -> Word8Vector.vector
```

`encode g` encodes `g` as little-endian EWKB if `srid` is `SOME _`, or ISO WKB otherwise.

**Example** `Word8Vector.length (Wkb.encode (GeoGeom.point (GeoGeom.xy (0.0, 0.0)))) = 21`

### <a name="val-encodeiso"></a>`encodeIso`

```sml
val encodeIso : byte_order -> GeoGeom.t -> Word8Vector.vector
```

`encodeIso order g` encodes `g` as strict OGC/ISO 13249-3 WKB in byte order `order`.

**Example** `Word8Vector.sub (Wkb.encodeIso Wkb.BigEndian (GeoGeom.point (GeoGeom.xy (0.0, 0.0))), 0) = 0wx00`

### <a name="val-encodeewkb"></a>`encodeEwkb`

```sml
val encodeEwkb : byte_order -> GeoGeom.t -> Word8Vector.vector
```

`encodeEwkb order g` encodes `g` as PostGIS Extended WKB in byte order `order`.

**Example** `#srid (Wkb.decode (Wkb.encodeEwkb Wkb.LittleEndian (GeoGeom.withSrid (SOME 4326) (GeoGeom.point (GeoGeom.xy (1.0, 2.0)))))) = SOME 4326`

### <a name="val-decodegeopackage"></a>`decodeGeoPackage`

```sml
val decodeGeoPackage : Word8Vector.vector -> gpkg_decoded
```

`decodeGeoPackage bytes` decodes an OGC GeoPackage StandardBinary WKB blob (`"GP"` header + ISO WKB).

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) on missing `"GP"` magic, invalid flags, truncation, or exceeded limits.

**Example** `#srid (Wkb.decodeGeoPackage (Wkb.encodeGeoPackage {order = Wkb.LittleEndian, includeEnvelope = true} (GeoGeom.withSrid (SOME 4326) (GeoGeom.point (GeoGeom.xy (1.0, 2.0)))))) = 4326`

### <a name="val-decodegeopackagewith"></a>`decodeGeoPackageWith`

```sml
val decodeGeoPackageWith : decode_options -> Word8Vector.vector -> gpkg_decoded
```

`decodeGeoPackageWith opts bytes` decodes a GeoPackage binary geometry blob under explicit `opts`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) on invalid header/WKB or exceeded limits.

### <a name="val-encodegeopackage"></a>`encodeGeoPackage`

```sml
val encodeGeoPackage : {order : byte_order, includeEnvelope : bool} -> GeoGeom.t -> Word8Vector.vector
```

`encodeGeoPackage {order, includeEnvelope} g` encodes `g` as an OGC GeoPackage StandardBinary blob.

**Example** `Word8Vector.sub (Wkb.encodeGeoPackage {order = Wkb.LittleEndian, includeEnvelope = false} (GeoGeom.point (GeoGeom.xy (1.0, 2.0))), 0) = 0wx47`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encodegeopackage.order"></a>`order` | `byte_order` |  |
| <a name="fld-encodegeopackage.includeenvelope"></a>`includeEnvelope` | `bool` |  |

## See also

[`GEO_GEOM`](../sig/GEO_GEOM.md), [`GIS_LIMITS`](../sig/GIS_LIMITS.md), [`WKT`](../sig/WKT.md)

---

<sub>Generated by runedoc from lib/gis/wkb\_sig.sml; do not edit.</sub>
