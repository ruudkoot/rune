# signature GEO_NETWORK_IO

[Geospatial Network I/O](../README.md) &rsaquo; Geospatial and GIS &rsaquo; **GEO_NETWORK_IO**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 11 of 11 entries documented |
| Tests | not listed |
| Source | [lib/gis/network/io/geo\_network\_io\_sig.sml](../../../../lib/gis/network/io/geo_network_io_sig.sml) |

## Synopsis

```sml
signature GEO_NETWORK_IO
structure GeoNetworkIo :> GEO_NETWORK_IO
```

| Implementation |  | Source |
| --- | --- | --- |
| [`GeoNetworkIo`](../str/GeoNetworkIo.md) | OpenStreetMap and GeoJSON network adapters for `GeoNetwork` and `GeoRoute`. | [lib/gis/network/io/geo\_network\_io.sml](../../../../lib/gis/network/io/geo_network_io.sml) |

OpenStreetMap and GeoJSON network adapters for [`GeoNetwork`](../../gis-network/str/GeoNetwork.md) and [`GeoRoute`](../../gis-network/str/GeoRoute.md)
in `lib/gis/network/io`.

**Equivalents** `osmnx.graph_from_xml`; `osrm-extract`; `geojson-path-finder`.

## Interface

<pre>
signature GEO_NETWORK_IO =
sig
  val <a href="#val-fromosm">fromOsm</a> : Osm.document -&gt; GeoNetwork.t
  val <a href="#val-fromosmwith">fromOsmWith</a> : GeoNetwork.build_options -&gt; Osm.document -&gt; GeoNetwork.t
  val <a href="#val-fromosmpbf">fromOsmPbf</a> : Word8Vector.vector -&gt; GeoNetwork.t
  val <a href="#val-fromosmpbfwith">fromOsmPbfWith</a> : GeoNetwork.build_options -&gt; Word8Vector.vector -&gt; GeoNetwork.t
  val <a href="#val-fromosmxml">fromOsmXml</a> : string -&gt; GeoNetwork.t
  val <a href="#val-fromosmxmlwith">fromOsmXmlWith</a> : GeoNetwork.build_options -&gt; string -&gt; GeoNetwork.t
  val <a href="#val-fromosmfile">fromOsmFile</a> : Osm.format * string -&gt; GeoNetwork.t
  val <a href="#val-fromosmfilewith">fromOsmFileWith</a> : GeoNetwork.build_options -&gt; Osm.format * string -&gt; GeoNetwork.t
  val <a href="#val-fromgeojson">fromGeoJson</a> : GeoJson.object -&gt; GeoNetwork.t
  val <a href="#val-fromgeojsonwith">fromGeoJsonWith</a> : GeoNetwork.build_options -&gt; GeoJson.object -&gt; GeoNetwork.t
  val <a href="#val-routetogeojson">routeToGeoJson</a> : GeoRoute.route_result -&gt; GeoJson.object
end
</pre>

### <a name="val-fromosm"></a>`fromOsm`

```sml
val fromOsm : Osm.document -> GeoNetwork.t
```

`fromOsm doc` builds a driving network from an [`Osm.document`](../../gis-io/sig/OSM.md#type-document) using [`GeoNetwork.defaultBuildOptions`](../../gis-network/sig/GEO_NETWORK.md#val-defaultbuildoptions).

**Example** `GeoNetwork.nodeCount (fromOsm Osm.empty) = 0`

### <a name="val-fromosmwith"></a>`fromOsmWith`

```sml
val fromOsmWith : GeoNetwork.build_options -> Osm.document -> GeoNetwork.t
```

`fromOsmWith opts doc` builds a network from `doc` using explicit `opts`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) on invalid coordinates or build options.

### <a name="val-fromosmpbf"></a>`fromOsmPbf`

```sml
val fromOsmPbf : Word8Vector.vector -> GeoNetwork.t
```

`fromOsmPbf bytes` decodes `.osm.pbf` bytes and builds a network using [`GeoNetwork.defaultBuildOptions`](../../gis-network/sig/GEO_NETWORK.md#val-defaultbuildoptions).

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` or `LimitExceeded`.

### <a name="val-fromosmpbfwith"></a>`fromOsmPbfWith`

```sml
val fromOsmPbfWith : GeoNetwork.build_options -> Word8Vector.vector -> GeoNetwork.t
```

`fromOsmPbfWith opts bytes` decodes `.osm.pbf` bytes and builds a network under `opts`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` or `LimitExceeded`.

### <a name="val-fromosmxml"></a>`fromOsmXml`

```sml
val fromOsmXml : string -> GeoNetwork.t
```

`fromOsmXml xml` parses `.osm` XML text and builds a network using [`GeoNetwork.defaultBuildOptions`](../../gis-network/sig/GEO_NETWORK.md#val-defaultbuildoptions).

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` or `LimitExceeded`.

**Example** `GeoNetwork.edgeCount (fromOsmXml "<osm version=\"0.6\"><node id=\"1\" lat=\"0.0\" lon=\"0.0\"/><node id=\"2\" lat=\"0.0\" lon=\"0.001\"/><way id=\"10\"><nd ref=\"1\"/><nd ref=\"2\"/><tag k=\"highway\" v=\"residential\"/></way></osm>") = 2`

### <a name="val-fromosmxmlwith"></a>`fromOsmXmlWith`

```sml
val fromOsmXmlWith : GeoNetwork.build_options -> string -> GeoNetwork.t
```

`fromOsmXmlWith opts xml` parses `.osm` XML text and builds a network under `opts`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` or `LimitExceeded`.

### <a name="val-fromosmfile"></a>`fromOsmFile`

```sml
val fromOsmFile : Osm.format * string -> GeoNetwork.t
```

`fromOsmFile (fmt, path)` reads an `.osm.pbf` or `.osm` file and builds a network.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) or [`IO.Io`](../../basis/sig/IO.md#exn-io) on read or format failure.

### <a name="val-fromosmfilewith"></a>`fromOsmFileWith`

```sml
val fromOsmFileWith : GeoNetwork.build_options -> Osm.format * string -> GeoNetwork.t
```

`fromOsmFileWith opts (fmt, path)` reads an `.osm.pbf` or `.osm` file under `opts`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) or [`IO.Io`](../../basis/sig/IO.md#exn-io) on read or format failure.

### <a name="val-fromgeojson"></a>`fromGeoJson`

```sml
val fromGeoJson : GeoJson.object -> GeoNetwork.t
```

`fromGeoJson obj` builds a network from a [`GeoJson.object`](../../gis-io/sig/GEO_JSON.md#type-object) using [`GeoNetwork.defaultBuildOptions`](../../gis-network/sig/GEO_NETWORK.md#val-defaultbuildoptions).

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `InvalidGeometry` on non-finite coordinates.

**Example** `GeoNetwork.nodeCount (fromGeoJson (GeoJson.FeatureCollectionObject (GeoJson.makeFeatureCollection []))) = 0`

### <a name="val-fromgeojsonwith"></a>`fromGeoJsonWith`

```sml
val fromGeoJsonWith : GeoNetwork.build_options -> GeoJson.object -> GeoNetwork.t
```

`fromGeoJsonWith opts obj` builds a network from `obj` using explicit `opts`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `InvalidGeometry` on invalid coordinates or options.

### <a name="val-routetogeojson"></a>`routeToGeoJson`

```sml
val routeToGeoJson : GeoRoute.route_result -> GeoJson.object
```

`routeToGeoJson res` converts a [`GeoRoute.route_result`](../../gis-network/sig/GEO_ROUTE.md#type-route_result) into a [`GeoJson.FeatureObject`](../../gis-io/sig/GEO_JSON.md#con-featureobject).

## See also

`GEO_NETWORK`, `GEO_ROUTE`, `OSM`, `GEO_JSON`

---

<sub>Generated by runedoc from lib/gis/network/io/geo\_network\_io\_sig.sml; do not edit.</sub>
