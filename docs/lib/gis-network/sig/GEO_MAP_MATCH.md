# signature GEO_MAP_MATCH

[Geospatial Network Routing and Map-Matching](../README.md) &rsaquo; Geospatial and GIS &rsaquo; **GEO_MAP_MATCH**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 9 of 9 entries documented |
| Tests | not listed |
| Source | [lib/gis/network/geo\_map\_match\_sig.sml](../../../../lib/gis/network/geo_map_match_sig.sml) |

## Synopsis

```sml
signature GEO_MAP_MATCH
structure GeoMapMatch :> GEO_MAP_MATCH
```

| Implementation |  | Source |
| --- | --- | --- |
| [`GeoMapMatch`](../str/GeoMapMatch.md) | Newson &amp; Krumm (2009) Hidden Markov Model (HMM) Viterbi GPS map-matching for noisy GPX traces and coordinate sequences over [`GeoNetwork`](../str/GeoNetwork.md) (docs/plans/lib/gis.md, M16). | [lib/gis/network/geo\_map\_match.sml](../../../../lib/gis/network/geo_map_match.sml) |

Newson &amp; Krumm (2009) Hidden Markov Model (HMM) Viterbi GPS map-matching
for noisy GPX traces and coordinate sequences over [`GeoNetwork`](../str/GeoNetwork.md) for
`lib/gis/network`.

## Interface

<pre>
signature GEO_MAP_MATCH =
sig
  type <a href="#type-match_options">match_options</a> = {
    <a href="#fld-match_options.sigmazmeters">sigmaZMeters</a> : real,
    <a href="#fld-match_options.betameters">betaMeters</a> : real,
    <a href="#fld-match_options.candidateradiusmeters">candidateRadiusMeters</a> : real,
    <a href="#fld-match_options.maxcandidates">maxCandidates</a> : int,
    <a href="#fld-match_options.breakonunreachable">breakOnUnreachable</a> : bool,
    <a href="#fld-match_options.respectturnrestrictions">respectTurnRestrictions</a> : bool
  }
  type <a href="#type-matched_point">matched_point</a> = {
    <a href="#fld-matched_point.obsindex">obsIndex</a> : int,
    <a href="#fld-matched_point.rawcoord">rawCoord</a> : GeoGeom.coord,
    <a href="#fld-matched_point.snappedcoord">snappedCoord</a> : GeoGeom.coord,
    <a href="#fld-matched_point.edge">edge</a> : GeoNetwork.edge_id,
    <a href="#fld-matched_point.fraction">fraction</a> : real,
    <a href="#fld-matched_point.distmeters">distMeters</a> : real
  }
  type <a href="#type-matched_segment">matched_segment</a> = {
    <a href="#fld-matched_segment.startindex">startIndex</a> : int,
    <a href="#fld-matched_segment.endindex">endIndex</a> : int,
    <a href="#fld-matched_segment.points">points</a> : matched_point list,
    <a href="#fld-matched_segment.edges">edges</a> : GeoNetwork.edge_id list,
    <a href="#fld-matched_segment.nodes">nodes</a> : GeoNetwork.node_id list,
    <a href="#fld-matched_segment.geom">geom</a> : GeoGeom.t,
    <a href="#fld-matched_segment.distancemeters">distanceMeters</a> : real,
    <a href="#fld-matched_segment.logprobability">logProbability</a> : real
  }
  type <a href="#type-match_result">match_result</a> = {
    <a href="#fld-match_result.segments">segments</a> : matched_segment list,
    <a href="#fld-match_result.unmatchedindices">unmatchedIndices</a> : int list,
    <a href="#fld-match_result.totaldistancemeters">totalDistanceMeters</a> : real,
    <a href="#fld-match_result.logprobability">logProbability</a> : real
  }
  val <a href="#val-defaultoptions">defaultOptions</a> : match_options
  val <a href="#val-matchcoords">matchCoords</a> : GeoNetwork.t -&gt; match_options -&gt; GeoGeom.coord vector -&gt; match_result
  val <a href="#val-matchgpxtrack">matchGpxTrack</a> : GeoNetwork.t -&gt; match_options -&gt; Gpx.track -&gt; match_result
  val <a href="#val-matchgpxroute">matchGpxRoute</a> : GeoNetwork.t -&gt; match_options -&gt; Gpx.route -&gt; match_result
  val <a href="#val-matchgpx">matchGpx</a> : GeoNetwork.t -&gt; match_options -&gt; Gpx.t -&gt; match_result list
end
</pre>

### <a name="type-match_options"></a>`match_options`

```sml
type match_options = {
  sigmaZMeters : real,
  betaMeters : real,
  candidateRadiusMeters : real,
  maxCandidates : int,
  breakOnUnreachable : bool,
  respectTurnRestrictions : bool
}
```

Configuration for HMM Viterbi map-matching.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-match_options.sigmazmeters"></a>`sigmaZMeters` | `real` |  |
| <a name="fld-match_options.betameters"></a>`betaMeters` | `real` |  |
| <a name="fld-match_options.candidateradiusmeters"></a>`candidateRadiusMeters` | `real` |  |
| <a name="fld-match_options.maxcandidates"></a>`maxCandidates` | `int` |  |
| <a name="fld-match_options.breakonunreachable"></a>`breakOnUnreachable` | `bool` |  |
| <a name="fld-match_options.respectturnrestrictions"></a>`respectTurnRestrictions` | `bool` |  |

### <a name="type-matched_point"></a>`matched_point`

```sml
type matched_point = {
  obsIndex : int,
  rawCoord : GeoGeom.coord,
  snappedCoord : GeoGeom.coord,
  edge : GeoNetwork.edge_id,
  fraction : real,
  distMeters : real
}
```

Single snapped GPS observation produced by map-matching.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-matched_point.obsindex"></a>`obsIndex` | `int` |  |
| <a name="fld-matched_point.rawcoord"></a>`rawCoord` | `GeoGeom.coord` |  |
| <a name="fld-matched_point.snappedcoord"></a>`snappedCoord` | `GeoGeom.coord` |  |
| <a name="fld-matched_point.edge"></a>`edge` | `GeoNetwork.edge_id` |  |
| <a name="fld-matched_point.fraction"></a>`fraction` | `real` |  |
| <a name="fld-matched_point.distmeters"></a>`distMeters` | `real` |  |

### <a name="type-matched_segment"></a>`matched_segment`

```sml
type matched_segment = {
  startIndex : int,
  endIndex : int,
  points : matched_point list,
  edges : GeoNetwork.edge_id list,
  nodes : GeoNetwork.node_id list,
  geom : GeoGeom.t,
  distanceMeters : real,
  logProbability : real
}
```

Continuous matched road-network sub-trace between connectivity breaks.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-matched_segment.startindex"></a>`startIndex` | `int` |  |
| <a name="fld-matched_segment.endindex"></a>`endIndex` | `int` |  |
| <a name="fld-matched_segment.points"></a>`points` | `matched_point list` |  |
| <a name="fld-matched_segment.edges"></a>`edges` | `GeoNetwork.edge_id list` |  |
| <a name="fld-matched_segment.nodes"></a>`nodes` | `GeoNetwork.node_id list` |  |
| <a name="fld-matched_segment.geom"></a>`geom` | `GeoGeom.t` |  |
| <a name="fld-matched_segment.distancemeters"></a>`distanceMeters` | `real` |  |
| <a name="fld-matched_segment.logprobability"></a>`logProbability` | `real` |  |

### <a name="type-match_result"></a>`match_result`

```sml
type match_result = {
  segments : matched_segment list,
  unmatchedIndices : int list,
  totalDistanceMeters : real,
  logProbability : real
}
```

Complete HMM map-matching result across all continuous matched segments.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-match_result.segments"></a>`segments` | `matched_segment list` |  |
| <a name="fld-match_result.unmatchedindices"></a>`unmatchedIndices` | `int list` |  |
| <a name="fld-match_result.totaldistancemeters"></a>`totalDistanceMeters` | `real` |  |
| <a name="fld-match_result.logprobability"></a>`logProbability` | `real` |  |

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : match_options
```

Default Newson &amp; Krumm (2009) parameters (`sigmaZ = 4.07` m, `beta = 6.0` m, radius `50.0` m).

**Example** `Real.== (#sigmaZMeters defaultOptions, 4.07)`

### <a name="val-matchcoords"></a>`matchCoords`

```sml
val matchCoords : GeoNetwork.t -> match_options -> GeoGeom.coord vector -> match_result
```

`matchCoords net opts coords` snaps noisy WGS 84 GPS coordinates onto `net` via HMM Viterbi.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `InvalidGeometry` on non-finite coordinates or invalid `opts`.

**Example** `let val l = GeoGeom.lineString (Vector.fromList [GeoGeom.xy (0.0, 0.0), GeoGeom.xy (0.01, 0.0)]) val net = GeoNetwork.fromGeoms [(l, GeoNetwork.defaultEdgeAttrs)] val res = matchCoords net defaultOptions (Vector.fromList [GeoGeom.xy (0.002, 0.00005), GeoGeom.xy (0.008, 0.00005)]) in length (#segments res) = 1 end`

### <a name="val-matchgpxtrack"></a>`matchGpxTrack`

```sml
val matchGpxTrack : GeoNetwork.t -> match_options -> Gpx.track -> match_result
```

`matchGpxTrack net opts track` map-matches all track points across segments of `track`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `InvalidGeometry` on invalid coordinates or options.

### <a name="val-matchgpxroute"></a>`matchGpxRoute`

```sml
val matchGpxRoute : GeoNetwork.t -> match_options -> Gpx.route -> match_result
```

`matchGpxRoute net opts rte` map-matches the ordered waypoints of `rte`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `InvalidGeometry` on invalid coordinates or options.

### <a name="val-matchgpx"></a>`matchGpx`

```sml
val matchGpx : GeoNetwork.t -> match_options -> Gpx.t -> match_result list
```

`matchGpx net opts gpx` map-matches every track and route in `gpx`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `InvalidGeometry` on invalid coordinates or options.

**Example** `List.null (matchGpx (GeoNetwork.fromOsm Osm.empty) defaultOptions (Gpx.empty "test"))`

## See also

[`GEO_NETWORK`](../sig/GEO_NETWORK.md), [`GEO_ROUTE`](../sig/GEO_ROUTE.md), `GPX`

---

<sub>Generated by runedoc from lib/gis/network/geo\_map\_match\_sig.sml; do not edit.</sub>
