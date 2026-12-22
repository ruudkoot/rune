# signature S2_CELL

[Geospatial and GIS](../README.md) &rsaquo; Geospatial and GIS &rsaquo; **S2_CELL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 42 of 42 entries documented |
| Tests | not listed |
| Source | [lib/gis/s2\_cell\_sig.sml](../../../../lib/gis/s2_cell_sig.sml) |

## Synopsis

```sml
signature S2_CELL
structure S2Cell :> S2_CELL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`S2Cell`](../str/S2Cell.md) | Bit-exact Google S2 64-bit Hilbert cell hierarchy and S2RegionCoverer for `lib/gis` (docs/plans/lib/gis.md, M8). | [lib/gis/s2\_cell.sml](../../../../lib/gis/s2_cell.sml) |

Bit-exact Google S2 64-bit Hilbert cell hierarchy and S2RegionCoverer
for `lib/gis`.

## Contents

[Construction and conversions](#construction-and-conversions) &middot;
[Projection helpers](#projection-helpers) &middot;
[Inspection and hierarchy](#inspection-and-hierarchy) &middot;
[Neighbors and geometry](#neighbors-and-geometry) &middot;
[S2RegionCoverer](#s2regioncoverer)

## Interface

<pre>
signature S2_CELL =
sig
  eqtype <a href="#type-t">t</a>
  type <a href="#type-coverer_options">coverer_options</a> = {
    <a href="#fld-coverer_options.minlevel">minLevel</a> : int,
    <a href="#fld-coverer_options.maxlevel">maxLevel</a> : int,
    <a href="#fld-coverer_options.levelmod">levelMod</a> : int,
    <a href="#fld-coverer_options.maxcells">maxCells</a> : int
  }
  val <a href="#val-defaultcovereroptions">defaultCovererOptions</a> : coverer_options
  val <a href="#val-fromid">fromId</a> : Word64.word -&gt; t
  val <a href="#val-id">id</a> : t -&gt; Word64.word
  val <a href="#val-isvalidid">isValidId</a> : Word64.word -&gt; bool
  val <a href="#val-isvalid">isValid</a> : t -&gt; bool
  val <a href="#val-totoken">toToken</a> : t -&gt; string
  val <a href="#val-fromtoken">fromToken</a> : string -&gt; t
  val <a href="#val-frompoint">fromPoint</a> : GeoSphere.s2_point -&gt; t
  val <a href="#val-fromlonlatdeg">fromLonLatDeg</a> : real * real -&gt; t
  val <a href="#val-topoint">toPoint</a> : t -&gt; GeoSphere.s2_point
  val <a href="#val-tolonlatdeg">toLonLatDeg</a> : t -&gt; real * real
  val <a href="#val-fromfaceij">fromFaceIJ</a> : int * int * int -&gt; t
  val <a href="#val-tofaceij">toFaceIJ</a> : t -&gt; {<a href="#fld-tofaceij.face">face</a> : int, <a href="#fld-tofaceij.i">i</a> : int, <a href="#fld-tofaceij.j">j</a> : int, <a href="#fld-tofaceij.orientation">orientation</a> : int}
  val <a href="#val-sttouv">stToUV</a> : real -&gt; real
  val <a href="#val-uvtost">uvToST</a> : real -&gt; real
  val <a href="#val-face">face</a> : t -&gt; int
  val <a href="#val-level">level</a> : t -&gt; int
  val <a href="#val-isleaf">isLeaf</a> : t -&gt; bool
  val <a href="#val-isface">isFace</a> : t -&gt; bool
  val <a href="#val-parent">parent</a> : t -&gt; t
  val <a href="#val-parentat">parentAt</a> : int * t -&gt; t
  val <a href="#val-children">children</a> : t -&gt; t vector
  val <a href="#val-childbegin">childBegin</a> : t -&gt; t
  val <a href="#val-childbeginat">childBeginAt</a> : int * t -&gt; t
  val <a href="#val-childend">childEnd</a> : t -&gt; t
  val <a href="#val-childendat">childEndAt</a> : int * t -&gt; t
  val <a href="#val-next">next</a> : t -&gt; t
  val <a href="#val-prev">prev</a> : t -&gt; t
  val <a href="#val-contains">contains</a> : t * t -&gt; bool
  val <a href="#val-intersects">intersects</a> : t * t -&gt; bool
  val <a href="#val-edgeneighbors">edgeNeighbors</a> : t -&gt; t vector
  val <a href="#val-allneighbors">allNeighbors</a> : int * t -&gt; t vector
  val <a href="#val-cellvertices">cellVertices</a> : t -&gt; GeoSphere.s2_point vector
  val <a href="#val-cellbound">cellBound</a> : t -&gt; GeoSphere.s2_lat_lng_rect
  val <a href="#val-cellpolygon">cellPolygon</a> : t -&gt; GeoSphere.s2_polygon
  val <a href="#val-exactareasteradians">exactAreaSteradians</a> : t -&gt; real
  val <a href="#val-covercap">coverCap</a> : coverer_options -&gt; GeoSphere.s2_cap -&gt; t vector
  val <a href="#val-coverrect">coverRect</a> : coverer_options -&gt; GeoSphere.s2_lat_lng_rect -&gt; t vector
  val <a href="#val-coverpolygon">coverPolygon</a> : coverer_options -&gt; GeoSphere.s2_polygon -&gt; t vector
  val <a href="#val-coverpolygonwith">coverPolygonWith</a> : GisLimits.limits -&gt; coverer_options -&gt; GeoSphere.s2_polygon -&gt; t vector
end
</pre>

### <a name="type-t"></a>`t`

```sml
eqtype t
```

Opaque 64-bit Google S2 cell identifier ([`Word64.word`](../../basis/sig/WORD.md#type-word) wrapper).

### <a name="type-coverer_options"></a>`coverer_options`

```sml
type coverer_options = {
  minLevel : int,
  maxLevel : int,
  levelMod : int,
  maxCells : int
}
```

Region-covering parameters matching Google S2 `S2RegionCoverer`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-coverer_options.minlevel"></a>`minLevel` | `int` |  |
| <a name="fld-coverer_options.maxlevel"></a>`maxLevel` | `int` |  |
| <a name="fld-coverer_options.levelmod"></a>`levelMod` | `int` |  |
| <a name="fld-coverer_options.maxcells"></a>`maxCells` | `int` |  |

### <a name="val-defaultcovereroptions"></a>`defaultCovererOptions`

```sml
val defaultCovererOptions : coverer_options
```

Default coverer options (`minLevel = 0`, `maxLevel = 30`, `levelMod = 1`, `maxCells = 8`).

**Example** `#maxCells S2Cell.defaultCovererOptions = 8`

## Construction and conversions

### <a name="val-fromid"></a>`fromId`

```sml
val fromId : Word64.word -> t
```

`fromId w` wraps a raw 64-bit [`Word64.word`](../../basis/sig/WORD.md#type-word) as an [`S2Cell.t`](#type-t) after validating it.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidGridCell` if `w` is not a valid S2 cell ID.

**Example** `S2Cell.id (S2Cell.fromId 0wx1000000000000000) = 0wx1000000000000000`

### <a name="val-id"></a>`id`

```sml
val id : t -> Word64.word
```

`id cell` returns the underlying 64-bit [`Word64.word`](../../basis/sig/WORD.md#type-word) S2 cell ID.

**Example** `S2Cell.id (S2Cell.fromToken "1") = 0wx1000000000000000`

### <a name="val-isvalidid"></a>`isValidId`

```sml
val isValidId : Word64.word -> bool
```

`isValidId w` returns `true` iff `w` encodes a valid S2 face `0..5` and level `0..30` sentinel.

**Example** `S2Cell.isValidId 0wx1000000000000000 andalso not (S2Cell.isValidId 0w0)`

### <a name="val-isvalid"></a>`isValid`

```sml
val isValid : t -> bool
```

`isValid cell` returns `true` iff `cell` is a valid S2 cell ID.

**Example** `S2Cell.isValid (S2Cell.fromLonLatDeg (0.0, 0.0))`

### <a name="val-totoken"></a>`toToken`

```sml
val toToken : t -> string
```

`toToken cell` encodes `cell` as a canonical lowercase hex token with trailing zeros stripped.

**Example** `S2Cell.toToken (S2Cell.fromFaceIJ (0, 0, 0)) = "0000000000000001"`

### <a name="val-fromtoken"></a>`fromToken`

```sml
val fromToken : string -> t
```

`fromToken tok` decodes a hex S2 cell token into an [`S2Cell.t`](#type-t).

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidGridCell` if `tok` is empty, invalid hex, or not a valid S2 cell ID.

**Example** `S2Cell.face (S2Cell.fromToken "5") = 2`

### <a name="val-frompoint"></a>`fromPoint`

```sml
val fromPoint : GeoSphere.s2_point -> t
```

`fromPoint p` maps unit-sphere point `p` to the containing level-30 leaf [`S2Cell.t`](#type-t).

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidGridCell` on non-finite or zero coordinates.

**Example** `S2Cell.level (S2Cell.fromPoint (GeoSphere.fromLonLatDeg (0.0, 0.0))) = 30`

### <a name="val-fromlonlatdeg"></a>`fromLonLatDeg`

```sml
val fromLonLatDeg : real * real -> t
```

`fromLonLatDeg (lonDeg, latDeg)` maps WGS84 degrees to the containing level-30 leaf [`S2Cell.t`](#type-t).

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidGridCell` on non-finite coordinates or `|latDeg| > 90`.

**Example** `S2Cell.toToken (S2Cell.parentAt (1, S2Cell.fromLonLatDeg (0.0, 0.0))) = "14"`

### <a name="val-topoint"></a>`toPoint`

```sml
val toPoint : t -> GeoSphere.s2_point
```

`toPoint cell` returns the unit-sphere center point of `cell`.

**Example** `Real.abs (#x (S2Cell.toPoint (S2Cell.fromToken "1")) - 1.0) < 1.0e~12`

### <a name="val-tolonlatdeg"></a>`toLonLatDeg`

```sml
val toLonLatDeg : t -> real * real
```

`toLonLatDeg cell` returns the center `(lonDeg, latDeg)` of `cell`.

**Example** `let val (lon, lat) = S2Cell.toLonLatDeg (S2Cell.fromToken "1") in Real.abs lon < 1.0e~12 andalso Real.abs lat < 1.0e~12 end`

### <a name="val-fromfaceij"></a>`fromFaceIJ`

```sml
val fromFaceIJ : int * int * int -> t
```

`fromFaceIJ (face, i, j)` constructs the level-30 leaf cell on `face` (`0..5`) at `(i, j)` in `[0, 2^30 - 1]`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidGridCell` if `face`, `i`, or `j` is out of bounds.

**Example** `S2Cell.face (S2Cell.fromFaceIJ (3, 0, 0)) = 3`

### <a name="val-tofaceij"></a>`toFaceIJ`

```sml
val toFaceIJ : t -> {face : int, i : int, j : int, orientation : int}
```

`toFaceIJ cell` returns `{face, i, j, orientation}` for the low corner of `cell`.

**Example** `let val r = S2Cell.toFaceIJ (S2Cell.fromFaceIJ (2, 123, 456)) in #face r = 2 andalso #i r = 123 andalso #j r = 456 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tofaceij.face"></a>`face` | `int` |  |
| <a name="fld-tofaceij.i"></a>`i` | `int` |  |
| <a name="fld-tofaceij.j"></a>`j` | `int` |  |
| <a name="fld-tofaceij.orientation"></a>`orientation` | `int` |  |

## Projection helpers

### <a name="val-sttouv"></a>`stToUV`

```sml
val stToUV : real -> real
```

`stToUV s` applies Google S2's exact quadratic ST-to-UV projection for `s` in `[0, 1]`.

**Example** `Real.== (S2Cell.stToUV 0.5, 0.0)`

### <a name="val-uvtost"></a>`uvToST`

```sml
val uvToST : real -> real
```

`uvToST u` applies Google S2's exact square-root UV-to-ST inverse projection for `u` in `[-1, 1]`.

**Example** `Real.== (S2Cell.uvToST 0.0, 0.5)`

## Inspection and hierarchy

### <a name="val-face"></a>`face`

```sml
val face : t -> int
```

`face cell` returns the cube face index `0..5` of `cell`.

**Example** `S2Cell.face (S2Cell.fromLonLatDeg (0.0, 90.0)) = 2`

### <a name="val-level"></a>`level`

```sml
val level : t -> int
```

`level cell` returns the hierarchy level `0..30` of `cell`.

**Example** `S2Cell.level (S2Cell.fromToken "1") = 0`

### <a name="val-isleaf"></a>`isLeaf`

```sml
val isLeaf : t -> bool
```

`isLeaf cell` returns `true` iff `level cell = 30`.

**Example** `S2Cell.isLeaf (S2Cell.fromLonLatDeg (10.0, 20.0))`

### <a name="val-isface"></a>`isFace`

```sml
val isFace : t -> bool
```

`isFace cell` returns `true` iff `level cell = 0`.

**Example** `S2Cell.isFace (S2Cell.fromToken "3")`

### <a name="val-parent"></a>`parent`

```sml
val parent : t -> t
```

`parent cell` returns the immediate parent cell at `level cell - 1`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidGridCell` if `level cell = 0`.

**Example** `S2Cell.toToken (S2Cell.parent (S2Cell.fromToken "14")) = "1"`

### <a name="val-parentat"></a>`parentAt`

```sml
val parentAt : int * t -> t
```

`parentAt (lvl, cell)` returns the ancestor of `cell` at level `lvl` (`0 <= lvl <= level cell`).

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidGridCell` if `lvl < 0` or `lvl > level cell`.

**Example** `S2Cell.toToken (S2Cell.parentAt (0, S2Cell.fromToken "14")) = "1"`

### <a name="val-children"></a>`children`

```sml
val children : t -> t vector
```

`children cell` returns the 4 child cells of `cell` in Hilbert curve order.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidGridCell` if `level cell = 30`.

**Example** `Vector.length (S2Cell.children (S2Cell.fromToken "1")) = 4`

### <a name="val-childbegin"></a>`childBegin`

```sml
val childBegin : t -> t
```

`childBegin cell` returns the first leaf descendant of `cell` along the Hilbert curve.

**Example** `S2Cell.isLeaf (S2Cell.childBegin (S2Cell.fromToken "1"))`

### <a name="val-childbeginat"></a>`childBeginAt`

```sml
val childBeginAt : int * t -> t
```

`childBeginAt (lvl, cell)` returns the first descendant of `cell` at level `lvl >= level cell`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidGridCell` if `lvl < level cell` or `lvl > 30`.

### <a name="val-childend"></a>`childEnd`

```sml
val childEnd : t -> t
```

`childEnd cell` returns the sentinel leaf cell immediately past the last descendant of `cell`.

### <a name="val-childendat"></a>`childEndAt`

```sml
val childEndAt : int * t -> t
```

`childEndAt (lvl, cell)` returns the sentinel cell at level `lvl` past the last descendant of `cell`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidGridCell` if `lvl < level cell` or `lvl > 30`.

### <a name="val-next"></a>`next`

```sml
val next : t -> t
```

`next cell` advances to the next cell at the same level along the 6-face Hilbert curve, wrapping at face 5.

**Example** `S2Cell.toToken (S2Cell.next (S2Cell.fromToken "1")) = "3"`

### <a name="val-prev"></a>`prev`

```sml
val prev : t -> t
```

`prev cell` steps to the previous cell at the same level along the 6-face Hilbert curve, wrapping at face 0.

**Example** `S2Cell.toToken (S2Cell.prev (S2Cell.fromToken "3")) = "1"`

### <a name="val-contains"></a>`contains`

```sml
val contains : t * t -> bool
```

`contains (a, b)` returns `true` iff cell `a` contains or equals cell `b`.

**Example** `S2Cell.contains (S2Cell.fromToken "1", S2Cell.fromToken "14")`

### <a name="val-intersects"></a>`intersects`

```sml
val intersects : t * t -> bool
```

`intersects (a, b)` returns `true` iff cells `a` and `b` overlap (one contains the other).

## Neighbors and geometry

### <a name="val-edgeneighbors"></a>`edgeNeighbors`

```sml
val edgeNeighbors : t -> t vector
```

`edgeNeighbors cell` returns the 4 edge-adjacent cells at `level cell`.

**Example** `Vector.length (S2Cell.edgeNeighbors (S2Cell.fromToken "14")) = 4`

### <a name="val-allneighbors"></a>`allNeighbors`

```sml
val allNeighbors : int * t -> t vector
```

`allNeighbors (lvl, cell)` returns all vertex-adjacent neighbors at level `lvl >= level cell`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidGridCell` if `lvl < level cell` or `lvl > 30`.

**Example** `Vector.length (S2Cell.allNeighbors (1, S2Cell.fromToken "14")) >= 7`

### <a name="val-cellvertices"></a>`cellVertices`

```sml
val cellVertices : t -> GeoSphere.s2_point vector
```

`cellVertices cell` returns the 4 CCW unit-sphere corner vertices of `cell`.

**Example** `Vector.length (S2Cell.cellVertices (S2Cell.fromToken "1")) = 4`

### <a name="val-cellbound"></a>`cellBound`

```sml
val cellBound : t -> GeoSphere.s2_lat_lng_rect
```

`cellBound cell` returns the tight [`GeoSphere.s2_lat_lng_rect`](../sig/GEO_SPHERE.md#type-s2_lat_lng_rect) enclosing `cell`.

**Example** `not (GeoSphere.rectIsEmpty (S2Cell.cellBound (S2Cell.fromToken "14")))`

### <a name="val-cellpolygon"></a>`cellPolygon`

```sml
val cellPolygon : t -> GeoSphere.s2_polygon
```

`cellPolygon cell` returns `cell` as a single-loop [`GeoSphere.s2_polygon`](../sig/GEO_SPHERE.md#type-s2_polygon).

**Example** `GeoSphere.containsPoint (S2Cell.cellPolygon (S2Cell.fromToken "1"), S2Cell.toPoint (S2Cell.fromToken "1"))`

### <a name="val-exactareasteradians"></a>`exactAreaSteradians`

```sml
val exactAreaSteradians : t -> real
```

`exactAreaSteradians cell` computes the exact spherical solid-angle area of `cell` in steradians.

**Example** `Real.abs (S2Cell.exactAreaSteradians (S2Cell.fromToken "1") - (4.0 * Math.pi) / 6.0) < 1.0e~12`

## S2RegionCoverer

### <a name="val-covercap"></a>`coverCap`

```sml
val coverCap : coverer_options -> GeoSphere.s2_cap -> t vector
```

`coverCap opts cap` covers spherical cap `cap` with S2 cells satisfying `opts`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidGridCell` or `LimitExceeded`.

**Example** `Vector.length (coverCap defaultCovererOptions (GeoSphere.capFromAxisAngle (GeoSphere.fromLonLatDeg (0.0, 0.0), 0.1))) >= 1`

### <a name="val-coverrect"></a>`coverRect`

```sml
val coverRect : coverer_options -> GeoSphere.s2_lat_lng_rect -> t vector
```

`coverRect opts rect` covers lat-lng rectangle `rect` with S2 cells satisfying `opts`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidGridCell` or `LimitExceeded`.

**Example** `Vector.length (coverRect defaultCovererOptions (GeoSphere.rectFromDeg {loLon = ~1.0, loLat = ~1.0, hiLon = 1.0, hiLat = 1.0})) >= 1`

### <a name="val-coverpolygon"></a>`coverPolygon`

```sml
val coverPolygon : coverer_options -> GeoSphere.s2_polygon -> t vector
```

`coverPolygon opts poly` covers spherical polygon `poly` with S2 cells satisfying `opts`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidGridCell` or `LimitExceeded`.

**Example** `Vector.length (coverPolygon defaultCovererOptions (S2Cell.cellPolygon (S2Cell.fromToken "14"))) >= 1`

### <a name="val-coverpolygonwith"></a>`coverPolygonWith`

```sml
val coverPolygonWith : GisLimits.limits -> coverer_options -> GeoSphere.s2_polygon -> t vector
```

`coverPolygonWith lim opts poly` covers `poly` while enforcing explicit limits `lim`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidGridCell` or `LimitExceeded`.

## See also

[`GEO_SPHERE`](../sig/GEO_SPHERE.md), [`H3`](../sig/H3.md), [`GEOHASH`](../sig/GEOHASH.md), [`TILE_GRID`](../sig/TILE_GRID.md), [`GEO_INDEX`](../sig/GEO_INDEX.md)

---

<sub>Generated by runedoc from lib/gis/s2\_cell\_sig.sml; do not edit.</sub>
