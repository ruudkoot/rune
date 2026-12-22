# signature GEO_ISOCHRONE

[Geospatial Network Routing and Map-Matching](../README.md) &rsaquo; Geospatial and GIS &rsaquo; **GEO_ISOCHRONE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 5 of 5 entries documented |
| Tests | not listed |
| Source | [lib/gis/network/geo\_isochrone\_sig.sml](../../../../lib/gis/network/geo_isochrone_sig.sml) |

## Synopsis

```sml
signature GEO_ISOCHRONE
structure GeoIsochrone :> GEO_ISOCHRONE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`GeoIsochrone`](../str/GeoIsochrone.md) | Travel-time and travel-distance reachability isochrone polygon extraction via bounded Dijkstra, edge interpolation, and concave-hull buffering (docs/plans/lib/gis.md, M16). | [lib/gis/network/geo\_isochrone.sml](../../../../lib/gis/network/geo_isochrone.sml) |

Travel-time and travel-distance reachability isochrone polygon extraction
via bounded Dijkstra, edge interpolation, and concave-hull buffering for
`lib/gis/network`.

## Interface

<pre>
signature GEO_ISOCHRONE =
sig
  type <a href="#type-options">options</a> = {
    <a href="#fld-options.costmode">costMode</a> : GeoRoute.cost_mode,
    <a href="#fld-options.respectturnrestrictions">respectTurnRestrictions</a> : bool,
    <a href="#fld-options.concavity">concavity</a> : real,
    <a href="#fld-options.buffermeters">bufferMeters</a> : real,
    <a href="#fld-options.maxsnapdistmeters">maxSnapDistMeters</a> : real
  }
  val <a href="#val-defaultoptions">defaultOptions</a> : options
  val <a href="#val-isochrone">isochrone</a> : GeoNetwork.t -&gt; options -&gt; GeoGeom.coord -&gt; real list -&gt; (real * GeoGeom.t) list
  val <a href="#val-isochronenodes">isochroneNodes</a> : GeoNetwork.t -&gt; options -&gt; GeoNetwork.node_id -&gt; real list -&gt; (real * GeoGeom.t) list
  val <a href="#val-reachablenodes">reachableNodes</a> : GeoNetwork.t -&gt; options -&gt; GeoGeom.coord -&gt; real -&gt; (GeoNetwork.node_id * real) list
end
</pre>

### <a name="type-options"></a>`options`

```sml
type options = {
  costMode : GeoRoute.cost_mode,
  respectTurnRestrictions : bool,
  concavity : real,
  bufferMeters : real,
  maxSnapDistMeters : real
}
```

Configuration for bounded-Dijkstra reachability and polygon extraction.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-options.costmode"></a>`costMode` | `GeoRoute.cost_mode` |  |
| <a name="fld-options.respectturnrestrictions"></a>`respectTurnRestrictions` | `bool` |  |
| <a name="fld-options.concavity"></a>`concavity` | `real` |  |
| <a name="fld-options.buffermeters"></a>`bufferMeters` | `real` |  |
| <a name="fld-options.maxsnapdistmeters"></a>`maxSnapDistMeters` | `real` |  |

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : options
```

Default options (`TravelTime`, `respectTurnRestrictions = true`, `concavity = 0.35`, `bufferMeters = 25.0`).

**Example** `Real.== (#bufferMeters defaultOptions, 25.0)`

### <a name="val-isochrone"></a>`isochrone`

```sml
val isochrone : GeoNetwork.t -> options -> GeoGeom.coord -> real list -> (real * GeoGeom.t) list
```

`isochrone net opts origin cutoffs` builds nested valid [`GeoGeom.Polygon`](../../gis/sig/GEO_GEOM.md#con-polygon) reachability bands.

Cutoffs are sorted ascending; each `(cutoff, polygon)` strictly encloses all reachable
network nodes and interpolated edge frontiers within `cutoff`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `InvalidGeometry` on non-finite or non-positive cutoffs or options.

**Example** `let val l = GeoGeom.lineString (Vector.fromList [GeoGeom.xy (0.0, 0.0), GeoGeom.xy (0.01, 0.0), GeoGeom.xy (0.01, 0.01)]) val net = GeoNetwork.fromGeoms [(l, GeoNetwork.defaultEdgeAttrs)] val bands = isochrone net defaultOptions (GeoGeom.xy (0.0, 0.0)) [30.0, 120.0] in length bands = 2 andalso GeoValid.isValid (#2 (hd bands)) end`

### <a name="val-isochronenodes"></a>`isochroneNodes`

```sml
val isochroneNodes : GeoNetwork.t -> options -> GeoNetwork.node_id -> real list -> (real * GeoGeom.t) list
```

`isochroneNodes net opts originNode cutoffs` builds nested valid [`GeoGeom.Polygon`](../../gis/sig/GEO_GEOM.md#con-polygon) bands from `originNode`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `InvalidGeometry` on invalid node ID, cutoffs, or options.

### <a name="val-reachablenodes"></a>`reachableNodes`

```sml
val reachableNodes : GeoNetwork.t -> options -> GeoGeom.coord -> real -> (GeoNetwork.node_id * real) list
```

`reachableNodes net opts origin cutoff` returns all `(node, cost)` pairs reachable within `cutoff`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `InvalidGeometry` on invalid coordinate, cutoff, or options.

**Example** `let val l = GeoGeom.lineString (Vector.fromList [GeoGeom.xy (0.0, 0.0), GeoGeom.xy (0.005, 0.0)]) val net = GeoNetwork.fromGeoms [(l, GeoNetwork.defaultEdgeAttrs)] in length (reachableNodes net defaultOptions (GeoGeom.xy (0.0, 0.0)) 120.0) = 2 end`

## See also

[`GEO_NETWORK`](../sig/GEO_NETWORK.md), [`GEO_ROUTE`](../sig/GEO_ROUTE.md), `GEO_TOPO`, `GEO_BUFFER`

---

<sub>Generated by runedoc from lib/gis/network/geo\_isochrone\_sig.sml; do not edit.</sub>
