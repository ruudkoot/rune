# signature GEO_TOPO

[Geospatial and GIS](../README.md) &rsaquo; Geospatial and GIS &rsaquo; **GEO_TOPO**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 38 of 38 entries documented |
| Tests | not listed |
| Source | [lib/gis/geo\_topo\_sig.sml](../../../../lib/gis/geo_topo_sig.sml) |

## Synopsis

```sml
signature GEO_TOPO
structure GeoTopo :> GEO_TOPO
```

| Implementation |  | Source |
| --- | --- | --- |
| [`GeoTopo`](../str/GeoTopo.md) | Planar GEOS/JTS DE-9IM topological predicates, spatial metrics, linear referencing, hulls, Delaunay, Voronoi, and bounding shapes (docs/plans/lib/gis.md, M4). | [lib/gis/geo\_topo.sml](../../../../lib/gis/geo_topo.sml) |

Planar GEOS/JTS DE-9IM topological predicates, spatial metrics,
linear referencing, hulls, Delaunay, Voronoi, and bounding shapes for `lib/gis`.

## Contents

[DE-9IM and OGC named predicates](#de-9im-and-ogc-named-predicates) &middot;
[Planar metrics and centers](#planar-metrics-and-centers) &middot;
[Linear referencing](#linear-referencing) &middot;
[Hulls, triangulations, and bounding shapes](#hulls-triangulations-and-bounding-shapes)

## Interface

<pre>
signature GEO_TOPO =
sig
  datatype <a href="#type-dim_entry">dim_entry</a> =
      <a href="#con-dimf">DimF</a>
    | <a href="#con-dim0">Dim0</a>
    | <a href="#con-dim1">Dim1</a>
    | <a href="#con-dim2">Dim2</a>
  type <a href="#type-de9im">de9im</a> = {
    <a href="#fld-de9im.ii">ii</a> : dim_entry, <a href="#fld-de9im.ib">ib</a> : dim_entry, <a href="#fld-de9im.ie">ie</a> : dim_entry,
    <a href="#fld-de9im.bi">bi</a> : dim_entry, <a href="#fld-de9im.bb">bb</a> : dim_entry, <a href="#fld-de9im.be">be</a> : dim_entry,
    <a href="#fld-de9im.ei">ei</a> : dim_entry, <a href="#fld-de9im.eb">eb</a> : dim_entry, <a href="#fld-de9im.ee">ee</a> : dim_entry
  }
  val <a href="#val-dimentrytochar">dimEntryToChar</a> : dim_entry -&gt; char
  val <a href="#val-relatetostring">relateToString</a> : de9im -&gt; string
  val <a href="#val-relatematch">relateMatch</a> : de9im * string -&gt; bool
  val <a href="#val-relate">relate</a> : GeoGeom.t * GeoGeom.t -&gt; de9im
  val <a href="#val-equals">equals</a> : GeoGeom.t * GeoGeom.t -&gt; bool
  val <a href="#val-disjoint">disjoint</a> : GeoGeom.t * GeoGeom.t -&gt; bool
  val <a href="#val-intersects">intersects</a> : GeoGeom.t * GeoGeom.t -&gt; bool
  val <a href="#val-touches">touches</a> : GeoGeom.t * GeoGeom.t -&gt; bool
  val <a href="#val-crosses">crosses</a> : GeoGeom.t * GeoGeom.t -&gt; bool
  val <a href="#val-within">within</a> : GeoGeom.t * GeoGeom.t -&gt; bool
  val <a href="#val-contains">contains</a> : GeoGeom.t * GeoGeom.t -&gt; bool
  val <a href="#val-overlaps">overlaps</a> : GeoGeom.t * GeoGeom.t -&gt; bool
  val <a href="#val-covers">covers</a> : GeoGeom.t * GeoGeom.t -&gt; bool
  val <a href="#val-coveredby">coveredBy</a> : GeoGeom.t * GeoGeom.t -&gt; bool
  val <a href="#val-equalsexact">equalsExact</a> : real -&gt; GeoGeom.t * GeoGeom.t -&gt; bool
  val <a href="#val-area">area</a> : GeoGeom.t -&gt; real
  val <a href="#val-length">length</a> : GeoGeom.t -&gt; real
  val <a href="#val-perimeter">perimeter</a> : GeoGeom.t -&gt; real
  val <a href="#val-distance">distance</a> : GeoGeom.t * GeoGeom.t -&gt; real
  val <a href="#val-nearestpoints">nearestPoints</a> : GeoGeom.t * GeoGeom.t -&gt; (GeoGeom.coord * GeoGeom.coord) option
  val <a href="#val-hausdorffdistance">hausdorffDistance</a> : GeoGeom.t * GeoGeom.t -&gt; real
  val <a href="#val-hausdorffdistancedensify">hausdorffDistanceDensify</a> : GeoGeom.t * GeoGeom.t * real -&gt; real
  val <a href="#val-frechetdistance">frechetDistance</a> : GeoGeom.t * GeoGeom.t -&gt; real
  val <a href="#val-centroid">centroid</a> : GeoGeom.t -&gt; GeoGeom.coord option
  val <a href="#val-pointonsurface">pointOnSurface</a> : GeoGeom.t -&gt; GeoGeom.coord option
  val <a href="#val-polylabel">polylabel</a> : real * GeoGeom.t -&gt; GeoGeom.coord option
  val <a href="#val-lineinterpolatepoint">lineInterpolatePoint</a> : GeoGeom.t * real -&gt; GeoGeom.t
  val <a href="#val-linelocatepoint">lineLocatePoint</a> : GeoGeom.t * GeoGeom.t -&gt; real
  val <a href="#val-linesubstring">lineSubstring</a> : GeoGeom.t * real * real -&gt; GeoGeom.t
  val <a href="#val-convexhull">convexHull</a> : GeoGeom.t -&gt; GeoGeom.t
  val <a href="#val-concavehull">concaveHull</a> : real * GeoGeom.t -&gt; GeoGeom.t
  val <a href="#val-delaunay">delaunay</a> : GeoGeom.t -&gt; GeoGeom.t
  val <a href="#val-voronoi">voronoi</a> : GeoGeom.bbox option * GeoGeom.t -&gt; GeoGeom.t
  val <a href="#val-minimumrotatedrectangle">minimumRotatedRectangle</a> : GeoGeom.t -&gt; GeoGeom.t
  val <a href="#val-minimumboundingcircle">minimumBoundingCircle</a> : GeoGeom.t -&gt; GeoGeom.t
  val <a href="#val-minimumboundingradius">minimumBoundingRadius</a> : GeoGeom.t -&gt; {<a href="#fld-minimumboundingradius.center">center</a> : GeoGeom.coord, <a href="#fld-minimumboundingradius.radius">radius</a> : real} option
end
</pre>

### <a name="type-dim_entry"></a>`dim_entry`

```sml
datatype dim_entry =
    DimF
  | Dim0
  | Dim1
  | Dim2
```

Dimension entry in a DE-9IM 3x3 intersection matrix.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-dimf"></a>`DimF` |  | Empty intersection (`F`). |
| <a name="con-dim0"></a>`Dim0` |  | 0-dimensional point intersection (`0`). |
| <a name="con-dim1"></a>`Dim1` |  | 1-dimensional curve intersection (`1`). |
| <a name="con-dim2"></a>`Dim2` |  | 2-dimensional area intersection (`2`). |

### <a name="type-de9im"></a>`de9im`

```sml
type de9im = {
  ii : dim_entry, ib : dim_entry, ie : dim_entry,
  bi : dim_entry, bb : dim_entry, be : dim_entry,
  ei : dim_entry, eb : dim_entry, ee : dim_entry
}
```

3x3 DE-9IM intersection matrix over Interior (`i`), Boundary (`b`), and Exterior (`e`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-de9im.ii"></a>`ii` | `dim_entry` |  |
| <a name="fld-de9im.ib"></a>`ib` | `dim_entry` |  |
| <a name="fld-de9im.ie"></a>`ie` | `dim_entry` |  |
| <a name="fld-de9im.bi"></a>`bi` | `dim_entry` |  |
| <a name="fld-de9im.bb"></a>`bb` | `dim_entry` |  |
| <a name="fld-de9im.be"></a>`be` | `dim_entry` |  |
| <a name="fld-de9im.ei"></a>`ei` | `dim_entry` |  |
| <a name="fld-de9im.eb"></a>`eb` | `dim_entry` |  |
| <a name="fld-de9im.ee"></a>`ee` | `dim_entry` |  |

## DE-9IM and OGC named predicates

### <a name="val-dimentrytochar"></a>`dimEntryToChar`

```sml
val dimEntryToChar : dim_entry -> char
```

`dimEntryToChar d` converts a DE-9IM entry to `'F'`, `'0'`, `'1'`, or `'2'`.

**Example** `dimEntryToChar Dim2 = #"2"`

### <a name="val-relatetostring"></a>`relateToString`

```sml
val relateToString : de9im -> string
```

`relateToString m` formats a DE-9IM matrix as a 9-character row-major string.

**Example** `String.size (relateToString (relate (GeoGeom.point (GeoGeom.xy (0.0, 0.0)), GeoGeom.point (GeoGeom.xy (0.0, 0.0))))) = 9`

### <a name="val-relatematch"></a>`relateMatch`

```sml
val relateMatch : de9im * string -> bool
```

`relateMatch (m, pattern)` tests whether matrix `m` matches the 9-character pattern `pattern`.

Accepts `'F'`, `'T'`, `'*'`, `'0'`, `'1'`, and `'2'`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `TopologyError` if `pattern` is not a valid 9-character DE-9IM mask.

**Example** `relateMatch (relate (GeoGeom.point (GeoGeom.xy (1.0, 2.0)), GeoGeom.point (GeoGeom.xy (1.0, 2.0))), "0FFFFFFF2")`

### <a name="val-relate"></a>`relate`

```sml
val relate : GeoGeom.t * GeoGeom.t -> de9im
```

`relate (a, b)` computes the planar DE-9IM intersection matrix of `a` and `b`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidCrs` on mismatched non-`NONE` SRIDs.

**Example** `relateToString (relate (GeoGeom.point (GeoGeom.xy (0.0, 0.0)), GeoGeom.point (GeoGeom.xy (1.0, 1.0)))) = "FF0FFF0F2"`

### <a name="val-equals"></a>`equals`

```sml
val equals : GeoGeom.t * GeoGeom.t -> bool
```

`equals (a, b)` returns `true` iff `a` and `b` are topologically equal.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidCrs` on mismatched non-`NONE` SRIDs.

**Example** `equals (GeoGeom.lineString (Vector.fromList [GeoGeom.xy (0.0, 0.0), GeoGeom.xy (2.0, 0.0)]), GeoGeom.lineString (Vector.fromList [GeoGeom.xy (2.0, 0.0), GeoGeom.xy (0.0, 0.0)]))`

### <a name="val-disjoint"></a>`disjoint`

```sml
val disjoint : GeoGeom.t * GeoGeom.t -> bool
```

`disjoint (a, b)` returns `true` iff `a` and `b` have no points in common.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidCrs` on mismatched non-`NONE` SRIDs.

**Example** `disjoint (GeoGeom.point (GeoGeom.xy (0.0, 0.0)), GeoGeom.point (GeoGeom.xy (1.0, 0.0)))`

### <a name="val-intersects"></a>`intersects`

```sml
val intersects : GeoGeom.t * GeoGeom.t -> bool
```

`intersects (a, b)` returns `true` iff `a` and `b` share at least one point.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidCrs` on mismatched non-`NONE` SRIDs.

**Example** `intersects (GeoGeom.lineString (Vector.fromList [GeoGeom.xy (0.0, 0.0), GeoGeom.xy (2.0, 2.0)]), GeoGeom.lineString (Vector.fromList [GeoGeom.xy (0.0, 2.0), GeoGeom.xy (2.0, 0.0)]))`

### <a name="val-touches"></a>`touches`

```sml
val touches : GeoGeom.t * GeoGeom.t -> bool
```

`touches (a, b)` returns `true` iff `a` and `b` meet only at boundaries with disjoint interiors.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidCrs` on mismatched non-`NONE` SRIDs.

**Example** `touches (GeoGeom.point (GeoGeom.xy (0.0, 0.0)), GeoGeom.lineString (Vector.fromList [GeoGeom.xy (0.0, 0.0), GeoGeom.xy (2.0, 0.0)]))`

### <a name="val-crosses"></a>`crosses`

```sml
val crosses : GeoGeom.t * GeoGeom.t -> bool
```

`crosses (a, b)` returns `true` iff interiors cross in lower dimension and each extends outside.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidCrs` on mismatched non-`NONE` SRIDs.

**Example** `crosses (GeoGeom.lineString (Vector.fromList [GeoGeom.xy (0.0, 0.0), GeoGeom.xy (2.0, 2.0)]), GeoGeom.lineString (Vector.fromList [GeoGeom.xy (0.0, 2.0), GeoGeom.xy (2.0, 0.0)]))`

### <a name="val-within"></a>`within`

```sml
val within : GeoGeom.t * GeoGeom.t -> bool
```

`within (a, b)` returns `true` iff `a` lies inside `b` with non-empty interior intersection.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidCrs` on mismatched non-`NONE` SRIDs.

**Example** `within (GeoGeom.point (GeoGeom.xy (1.0, 1.0)), GeoGeom.polygon {exterior = Vector.fromList [GeoGeom.xy (0.0, 0.0), GeoGeom.xy (2.0, 0.0), GeoGeom.xy (2.0, 2.0), GeoGeom.xy (0.0, 2.0), GeoGeom.xy (0.0, 0.0)], holes = Vector.fromList []})`

### <a name="val-contains"></a>`contains`

```sml
val contains : GeoGeom.t * GeoGeom.t -> bool
```

`contains (a, b)` returns `true` iff `b` lies within `a`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidCrs` on mismatched non-`NONE` SRIDs.

**Example** `contains (GeoGeom.polygon {exterior = Vector.fromList [GeoGeom.xy (0.0, 0.0), GeoGeom.xy (2.0, 0.0), GeoGeom.xy (2.0, 2.0), GeoGeom.xy (0.0, 2.0), GeoGeom.xy (0.0, 0.0)], holes = Vector.fromList []}, GeoGeom.point (GeoGeom.xy (1.0, 1.0)))`

### <a name="val-overlaps"></a>`overlaps`

```sml
val overlaps : GeoGeom.t * GeoGeom.t -> bool
```

`overlaps (a, b)` returns `true` iff `a` and `b` share same-dimension interior without containment.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidCrs` on mismatched non-`NONE` SRIDs.

**Example** `overlaps (GeoGeom.lineString (Vector.fromList [GeoGeom.xy (0.0, 0.0), GeoGeom.xy (2.0, 0.0)]), GeoGeom.lineString (Vector.fromList [GeoGeom.xy (1.0, 0.0), GeoGeom.xy (3.0, 0.0)]))`

### <a name="val-covers"></a>`covers`

```sml
val covers : GeoGeom.t * GeoGeom.t -> bool
```

`covers (a, b)` returns `true` iff every point of `b` lies in the interior or boundary of `a`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidCrs` on mismatched non-`NONE` SRIDs.

**Example** `covers (GeoGeom.lineString (Vector.fromList [GeoGeom.xy (0.0, 0.0), GeoGeom.xy (2.0, 0.0)]), GeoGeom.point (GeoGeom.xy (0.0, 0.0)))`

### <a name="val-coveredby"></a>`coveredBy`

```sml
val coveredBy : GeoGeom.t * GeoGeom.t -> bool
```

`coveredBy (a, b)` returns `true` iff every point of `a` lies in `b`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidCrs` on mismatched non-`NONE` SRIDs.

**Example** `coveredBy (GeoGeom.point (GeoGeom.xy (0.0, 0.0)), GeoGeom.lineString (Vector.fromList [GeoGeom.xy (0.0, 0.0), GeoGeom.xy (2.0, 0.0)]))`

### <a name="val-equalsexact"></a>`equalsExact`

```sml
val equalsExact : real -> GeoGeom.t * GeoGeom.t -> bool
```

`equalsExact eps (a, b)` tests structural and coordinate equality within `eps` with SRID check.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidCrs` on mismatched non-`NONE` SRIDs.

**Example** `equalsExact 1.0e~9 (GeoGeom.point (GeoGeom.xy (1.0, 2.0)), GeoGeom.withSrid (SOME 4326) (GeoGeom.point (GeoGeom.xy (1.0, 2.0))))`

## Planar metrics and centers

### <a name="val-area"></a>`area`

```sml
val area : GeoGeom.t -> real
```

`area g` computes the total planar 2D area of all polygons in `g`.

**Example** `Real.abs (area (GeoGeom.polygon {exterior = Vector.fromList [GeoGeom.xy (0.0, 0.0), GeoGeom.xy (3.0, 0.0), GeoGeom.xy (3.0, 4.0), GeoGeom.xy (0.0, 4.0), GeoGeom.xy (0.0, 0.0)], holes = Vector.fromList []}) - 12.0) < 1.0e~12`

### <a name="val-length"></a>`length`

```sml
val length : GeoGeom.t -> real
```

`length g` computes the total planar length of lines and polygon ring perimeters in `g`.

**Example** `Real.abs (length (GeoGeom.lineString (Vector.fromList [GeoGeom.xy (0.0, 0.0), GeoGeom.xy (3.0, 4.0)])) - 5.0) < 1.0e~12`

### <a name="val-perimeter"></a>`perimeter`

```sml
val perimeter : GeoGeom.t -> real
```

`perimeter g` computes the total planar perimeter of all polygon rings in `g`.

**Example** `Real.abs (perimeter (GeoGeom.polygon {exterior = Vector.fromList [GeoGeom.xy (0.0, 0.0), GeoGeom.xy (2.0, 0.0), GeoGeom.xy (2.0, 3.0), GeoGeom.xy (0.0, 3.0), GeoGeom.xy (0.0, 0.0)], holes = Vector.fromList []}) - 10.0) < 1.0e~12`

### <a name="val-distance"></a>`distance`

```sml
val distance : GeoGeom.t * GeoGeom.t -> real
```

`distance (a, b)` computes the minimum planar Euclidean distance between `a` and `b`.

Returns [`Real.posInf`](../../basis/sig/REAL.md#val-posinf) when either geometry is empty.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidCrs` on mismatched non-`NONE` SRIDs.

**Example** `Real.abs (distance (GeoGeom.point (GeoGeom.xy (0.0, 0.0)), GeoGeom.point (GeoGeom.xy (3.0, 4.0))) - 5.0) < 1.0e~12`

### <a name="val-nearestpoints"></a>`nearestPoints`

```sml
val nearestPoints : GeoGeom.t * GeoGeom.t -> (GeoGeom.coord * GeoGeom.coord) option
```

`nearestPoints (a, b)` returns a pair `(pa, pb)` of closest points on `a` and `b`, or `NONE` if empty.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidCrs` on mismatched non-`NONE` SRIDs.

**Example** `case nearestPoints (GeoGeom.point (GeoGeom.xy (1.0, 3.0)), GeoGeom.lineString (Vector.fromList [GeoGeom.xy (0.0, 0.0), GeoGeom.xy (4.0, 0.0)])) of SOME (_, pb) => Real.abs (#x pb - 1.0) < 1.0e~12 andalso Real.abs (#y pb) < 1.0e~12 | NONE => false`

### <a name="val-hausdorffdistance"></a>`hausdorffDistance`

```sml
val hausdorffDistance : GeoGeom.t * GeoGeom.t -> real
```

`hausdorffDistance (a, b)` computes the discrete planar Hausdorff distance between `a` and `b`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidCrs` on SRID mismatch or `InvalidGeometry` if empty.

**Example** `Real.abs (hausdorffDistance (GeoGeom.lineString (Vector.fromList [GeoGeom.xy (0.0, 0.0), GeoGeom.xy (4.0, 0.0)]), GeoGeom.lineString (Vector.fromList [GeoGeom.xy (0.0, 2.0), GeoGeom.xy (4.0, 2.0)])) - 2.0) < 1.0e~12`

### <a name="val-hausdorffdistancedensify"></a>`hausdorffDistanceDensify`

```sml
val hausdorffDistanceDensify : GeoGeom.t * GeoGeom.t * real -> real
```

`hausdorffDistanceDensify (a, b, densifyFrac)` computes densified Hausdorff distance with fraction `densifyFrac` in `(0, 1]`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidCrs` or `InvalidGeometry` on invalid inputs.

### <a name="val-frechetdistance"></a>`frechetDistance`

```sml
val frechetDistance : GeoGeom.t * GeoGeom.t -> real
```

`frechetDistance (a, b)` computes the discrete Fr\\'echet distance between vertex sequences of `a` and `b`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidCrs` on SRID mismatch or `InvalidGeometry` if empty.

**Example** `Real.abs (frechetDistance (GeoGeom.lineString (Vector.fromList [GeoGeom.xy (0.0, 0.0), GeoGeom.xy (3.0, 0.0)]), GeoGeom.lineString (Vector.fromList [GeoGeom.xy (0.0, 1.0), GeoGeom.xy (3.0, 1.0)])) - 1.0) < 1.0e~12`

### <a name="val-centroid"></a>`centroid`

```sml
val centroid : GeoGeom.t -> GeoGeom.coord option
```

`centroid g` computes the dimension-weighted planar centroid of `g`, or `NONE` if empty.

**Example** `case centroid (GeoGeom.polygon {exterior = Vector.fromList [GeoGeom.xy (0.0, 0.0), GeoGeom.xy (4.0, 0.0), GeoGeom.xy (4.0, 2.0), GeoGeom.xy (0.0, 2.0), GeoGeom.xy (0.0, 0.0)], holes = Vector.fromList []}) of SOME c => Real.abs (#x c - 2.0) < 1.0e~12 andalso Real.abs (#y c - 1.0) < 1.0e~12 | NONE => false`

### <a name="val-pointonsurface"></a>`pointOnSurface`

```sml
val pointOnSurface : GeoGeom.t -> GeoGeom.coord option
```

`pointOnSurface g` returns a coordinate guaranteed to lie on or strictly inside `g`, or `NONE` if empty.

**Example** `case pointOnSurface (GeoGeom.point (GeoGeom.xy (5.0, 6.0))) of SOME c => Real.== (#x c, 5.0) | NONE => false`

### <a name="val-polylabel"></a>`polylabel`

```sml
val polylabel : real * GeoGeom.t -> GeoGeom.coord option
```

`polylabel (tol, g)` finds the pole of inaccessibility of `g` within tolerance `tol`.

Uses the Garcia-Castellanos / Mapbox grid-refinement algorithm; returns `NONE` on empty or non-polygonal inputs.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidGeometry` if `tol <= 0.0` or non-finite.

**Example** `case polylabel (0.01, GeoGeom.polygon {exterior = Vector.fromList [GeoGeom.xy (0.0, 0.0), GeoGeom.xy (4.0, 0.0), GeoGeom.xy (4.0, 4.0), GeoGeom.xy (0.0, 4.0), GeoGeom.xy (0.0, 0.0)], holes = Vector.fromList []}) of SOME c => Real.abs (#x c - 2.0) < 0.02 andalso Real.abs (#y c - 2.0) < 0.02 | NONE => false`

## Linear referencing

### <a name="val-lineinterpolatepoint"></a>`lineInterpolatePoint`

```sml
val lineInterpolatePoint : GeoGeom.t * real -> GeoGeom.t
```

`lineInterpolatePoint (line, frac)` returns the point at normalized fraction `frac` along `line`.

Clamps `frac` to `[0.0, 1.0]` and interpolates `z` and `m` when present.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidGeometry` if `line` is not a line geometry.

**Example** `case #geom (lineInterpolatePoint (GeoGeom.lineString (Vector.fromList [GeoGeom.xy (0.0, 0.0), GeoGeom.xy (10.0, 0.0)]), 0.3)) of GeoGeom.Point (SOME c) => Real.abs (#x c - 3.0) < 1.0e~12 | _ => false`

### <a name="val-linelocatepoint"></a>`lineLocatePoint`

```sml
val lineLocatePoint : GeoGeom.t * GeoGeom.t -> real
```

`lineLocatePoint (line, pt)` returns the normalized fraction in `[0.0, 1.0]` closest to `pt` on `line`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidCrs` on SRID mismatch or `InvalidGeometry` on non-line/non-point.

**Example** `Real.abs (lineLocatePoint (GeoGeom.lineString (Vector.fromList [GeoGeom.xy (0.0, 0.0), GeoGeom.xy (10.0, 0.0)]), GeoGeom.point (GeoGeom.xy (2.5, 5.0))) - 0.25) < 1.0e~12`

### <a name="val-linesubstring"></a>`lineSubstring`

```sml
val lineSubstring : GeoGeom.t * real * real -> GeoGeom.t
```

`lineSubstring (line, startFrac, endFrac)` extracts the sub-line between fractions `[startFrac, endFrac]`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidGeometry` if `line` is not a line geometry.

**Example** `Real.abs (length (lineSubstring (GeoGeom.lineString (Vector.fromList [GeoGeom.xy (0.0, 0.0), GeoGeom.xy (10.0, 0.0)]), 0.2, 0.7)) - 5.0) < 1.0e~12`

## Hulls, triangulations, and bounding shapes

### <a name="val-convexhull"></a>`convexHull`

```sml
val convexHull : GeoGeom.t -> GeoGeom.t
```

`convexHull g` returns the minimal convex geometry enclosing `g`.

**Example** `Real.abs (area (convexHull (GeoGeom.multiPoint (Vector.fromList [GeoGeom.xy (0.0, 0.0), GeoGeom.xy (2.0, 0.0), GeoGeom.xy (2.0, 2.0), GeoGeom.xy (0.0, 2.0), GeoGeom.xy (1.0, 1.0)]))) - 4.0) < 1.0e~12`

### <a name="val-concavehull"></a>`concaveHull`

```sml
val concaveHull : real * GeoGeom.t -> GeoGeom.t
```

`concaveHull (ratio, g)` computes a concave hull polygon with edge-length ratio `ratio` in `[0.0, 1.0]`.

**Example** `not (GeoGeom.isEmpty (concaveHull (0.5, GeoGeom.multiPoint (Vector.fromList [GeoGeom.xy (0.0, 0.0), GeoGeom.xy (4.0, 0.0), GeoGeom.xy (2.0, 1.0), GeoGeom.xy (4.0, 4.0), GeoGeom.xy (0.0, 4.0)]))))`

### <a name="val-delaunay"></a>`delaunay`

```sml
val delaunay : GeoGeom.t -> GeoGeom.t
```

`delaunay g` computes the Delaunay triangulation of the vertices in `g`.

**Example** `GeoGeom.partCount (delaunay (GeoGeom.multiPoint (Vector.fromList [GeoGeom.xy (0.0, 0.0), GeoGeom.xy (2.0, 0.0), GeoGeom.xy (2.0, 2.0), GeoGeom.xy (0.0, 2.0)]))) = 2`

### <a name="val-voronoi"></a>`voronoi`

```sml
val voronoi : GeoGeom.bbox option * GeoGeom.t -> GeoGeom.t
```

`voronoi (boundsOpt, g)` computes clipped Voronoi cells for the vertices of `g`.

**Example** `GeoGeom.partCount (voronoi (SOME {minX = 0.0, minY = 0.0, maxX = 10.0, maxY = 10.0}, GeoGeom.multiPoint (Vector.fromList [GeoGeom.xy (2.0, 5.0), GeoGeom.xy (8.0, 5.0)]))) = 2`

### <a name="val-minimumrotatedrectangle"></a>`minimumRotatedRectangle`

```sml
val minimumRotatedRectangle : GeoGeom.t -> GeoGeom.t
```

`minimumRotatedRectangle g` computes the minimum-area oriented bounding rectangle of `g`.

**Example** `Real.abs (area (minimumRotatedRectangle (GeoGeom.lineString (Vector.fromList [GeoGeom.xy (0.0, 0.0), GeoGeom.xy (3.0, 0.0), GeoGeom.xy (3.0, 2.0), GeoGeom.xy (0.0, 2.0)]))) - 6.0) < 1.0e~12`

### <a name="val-minimumboundingcircle"></a>`minimumBoundingCircle`

```sml
val minimumBoundingCircle : GeoGeom.t -> GeoGeom.t
```

`minimumBoundingCircle g` computes the minimum enclosing circle of `g` as a 64-gon polygon.

**Example** `GeoGeom.geomTypeName (minimumBoundingCircle (GeoGeom.multiPoint (Vector.fromList [GeoGeom.xy (0.0, 0.0), GeoGeom.xy (2.0, 0.0)]))) = "Polygon"`

### <a name="val-minimumboundingradius"></a>`minimumBoundingRadius`

```sml
val minimumBoundingRadius : GeoGeom.t -> {center : GeoGeom.coord, radius : real} option
```

`minimumBoundingRadius g` returns the exact minimum enclosing circle `{center, radius}`, or `NONE` if empty.

**Example** `case minimumBoundingRadius (GeoGeom.multiPoint (Vector.fromList [GeoGeom.xy (0.0, 0.0), GeoGeom.xy (2.0, 0.0)])) of SOME r => Real.abs (#radius r - 1.0) < 1.0e~12 | NONE => false`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-minimumboundingradius.center"></a>`center` | `GeoGeom.coord` |  |
| <a name="fld-minimumboundingradius.radius"></a>`radius` | `real` |  |

## See also

[`GEO_GEOM`](../sig/GEO_GEOM.md), [`GEO_PREPARED`](../sig/GEO_PREPARED.md), `GEOM2D_MESH`

---

<sub>Generated by runedoc from lib/gis/geo\_topo\_sig.sml; do not edit.</sub>
