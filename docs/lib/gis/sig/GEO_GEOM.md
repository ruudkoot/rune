# signature GEO_GEOM

[Geospatial and GIS](../README.md) &rsaquo; Geospatial and GIS &rsaquo; **GEO_GEOM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 54 of 54 entries documented |
| Tests | not listed |
| Source | [lib/gis/geo\_geom\_sig.sml](../../../../lib/gis/geo_geom_sig.sml) |

## Synopsis

```sml
signature GEO_GEOM
structure GeoGeom :> GEO_GEOM
```

| Implementation |  | Source |
| --- | --- | --- |
| [`GeoGeom`](../str/GeoGeom.md) | Immutable OGC Simple Features 1.2.1 geometry model (docs/plans/lib/gis.md, M3). | [lib/gis/geo\_geom.sml](../../../../lib/gis/geo_geom.sml) |

Immutable OGC Simple Features 1.2.1 geometry model, bounding boxes, and
curve linearization helpers for `lib/gis`.

## Contents

[Coordinate constructors and inspection](#coordinate-constructors-and-inspection) &middot;
[Geometry constructors and queries](#geometry-constructors-and-queries) &middot;
[Bounding boxes](#bounding-boxes) &middot;
[Transformations and normalization](#transformations-and-normalization) &middot;
[ISO curve linearization](#iso-curve-linearization)

## Interface

<pre>
signature GEO_GEOM =
sig
  datatype <a href="#type-dim">dim</a> =
      <a href="#con-xy">XY</a>
    | <a href="#con-xyz">XYZ</a>
    | <a href="#con-xym">XYM</a>
    | <a href="#con-xyzm">XYZM</a>
  type <a href="#type-coord">coord</a> = {
    <a href="#fld-coord.x">x</a> : real,
    <a href="#fld-coord.y">y</a> : real,
    <a href="#fld-coord.z">z</a> : real option,
    <a href="#fld-coord.m">m</a> : real option
  }
  type <a href="#type-bbox">bbox</a> = {
    <a href="#fld-bbox.minx">minX</a> : real,
    <a href="#fld-bbox.miny">minY</a> : real,
    <a href="#fld-bbox.maxx">maxX</a> : real,
    <a href="#fld-bbox.maxy">maxY</a> : real
  }
  datatype <a href="#type-geom">geom</a> =
      <a href="#con-point">Point</a> of coord option
    | <a href="#con-linestring">LineString</a> of coord vector
    | <a href="#con-polygon">Polygon</a> of {exterior : coord vector, holes : coord vector vector} option
    | <a href="#con-multipoint">MultiPoint</a> of coord vector
    | <a href="#con-multilinestring">MultiLineString</a> of coord vector vector
    | <a href="#con-multipolygon">MultiPolygon</a> of {exterior : coord vector, holes : coord vector vector} vector
    | <a href="#con-geometrycollection">GeometryCollection</a> of geom vector
  type <a href="#type-t">t</a> = {
    <a href="#fld-t.srid">srid</a> : int option,
    <a href="#fld-t.dim">dim</a> : dim,
    <a href="#fld-t.geom">geom</a> : geom
  }
  type <a href="#type-feature">feature</a> = {
    <a href="#fld-feature.id">id</a> : string option,
    <a href="#fld-feature.geometry">geometry</a> : t option,
    <a href="#fld-feature.props">props</a> : (string * string) list
  }
  val <a href="#val-xy">xy</a> : real * real -&gt; coord
  val <a href="#val-xyz">xyz</a> : real * real * real -&gt; coord
  val <a href="#val-xym">xym</a> : real * real * real -&gt; coord
  val <a href="#val-xyzm">xyzm</a> : real * real * real * real -&gt; coord
  val <a href="#val-coorddim">coordDim</a> : coord -&gt; dim
  val <a href="#val-hasz">hasZ</a> : dim -&gt; bool
  val <a href="#val-hasm">hasM</a> : dim -&gt; bool
  val <a href="#val-dimcomponents">dimComponents</a> : dim -&gt; int
  val <a href="#val-isfinitecoord">isFiniteCoord</a> : coord -&gt; bool
  val <a href="#val-coordequal">coordEqual</a> : coord * coord -&gt; bool
  val <a href="#val-coordapproxequal">coordApproxEqual</a> : real -&gt; coord * coord -&gt; bool
  val <a href="#val-togeom2dpoint">toGeom2dPoint</a> : coord -&gt; Geom2d.point
  val <a href="#val-fromgeom2dpoint">fromGeom2dPoint</a> : Geom2d.point -&gt; coord
  val <a href="#val-empty">empty</a> : dim -&gt; geom -&gt; t
  val <a href="#val-make">make</a> : int option -&gt; dim -&gt; geom -&gt; t
  val <a href="#val-point">point</a> : coord -&gt; t
  val <a href="#val-linestring">lineString</a> : coord vector -&gt; t
  val <a href="#val-polygon">polygon</a> : {<a href="#fld-polygon.exterior">exterior</a> : coord vector, <a href="#fld-polygon.holes">holes</a> : coord vector vector} -&gt; t
  val <a href="#val-multipoint">multiPoint</a> : coord vector -&gt; t
  val <a href="#val-multilinestring">multiLineString</a> : coord vector vector -&gt; t
  val <a href="#val-multipolygon">multiPolygon</a> : {<a href="#fld-multipolygon.exterior">exterior</a> : coord vector, <a href="#fld-multipolygon.holes">holes</a> : coord vector vector} vector -&gt; t
  val <a href="#val-geometrycollection">geometryCollection</a> : t vector -&gt; t
  val <a href="#val-geomisempty">geomIsEmpty</a> : geom -&gt; bool
  val <a href="#val-isempty">isEmpty</a> : t -&gt; bool
  val <a href="#val-geomtypename">geomTypeName</a> : t -&gt; string
  val <a href="#val-coordcount">coordCount</a> : t -&gt; int
  val <a href="#val-ringcount">ringCount</a> : t -&gt; int
  val <a href="#val-partcount">partCount</a> : t -&gt; int
  val <a href="#val-topoints">toPoints</a> : t -&gt; coord vector
  val <a href="#val-envelope">envelope</a> : t -&gt; bbox option
  val <a href="#val-bboxfromcoords">bboxFromCoords</a> : coord vector -&gt; bbox option
  val <a href="#val-bboxintersects">bboxIntersects</a> : bbox * bbox -&gt; bool
  val <a href="#val-bboxcontains">bboxContains</a> : bbox * bbox -&gt; bool
  val <a href="#val-bboxcontainscoord">bboxContainsCoord</a> : bbox * coord -&gt; bool
  val <a href="#val-bboxexpand">bboxExpand</a> : bbox * coord -&gt; bbox
  val <a href="#val-bboxunion">bboxUnion</a> : bbox * bbox -&gt; bbox
  val <a href="#val-bboxtogeom2d">bboxToGeom2d</a> : bbox -&gt; Geom2d.box
  val <a href="#val-bboxfromgeom2d">bboxFromGeom2d</a> : Geom2d.box -&gt; bbox
  val <a href="#val-withsrid">withSrid</a> : int option -&gt; t -&gt; t
  val <a href="#val-transformcoords">transformCoords</a> : (coord -&gt; coord) -&gt; t -&gt; t
  val <a href="#val-force2d">force2d</a> : t -&gt; t
  val <a href="#val-force3d">force3d</a> : real -&gt; t -&gt; t
  val <a href="#val-forcedim">forceDim</a> : dim -&gt; t -&gt; t
  val <a href="#val-reverse">reverse</a> : t -&gt; t
  val <a href="#val-normalize">normalize</a> : t -&gt; t
  val <a href="#val-equalsexact">equalsExact</a> : real -&gt; t * t -&gt; bool
  val <a href="#val-linearizearc">linearizeArc</a> : {
    <a href="#fld-linearizearc.p0">p0</a> : coord,
    <a href="#fld-linearizearc.p1">p1</a> : coord,
    <a href="#fld-linearizearc.p2">p2</a> : coord,
    <a href="#fld-linearizearc.segmentsperquadrant">segmentsPerQuadrant</a> : int,
    <a href="#fld-linearizearc.tolerance">tolerance</a> : real option
  } -&gt; coord vector
  val <a href="#val-linearizecircle">linearizeCircle</a> : {
    <a href="#fld-linearizecircle.center">center</a> : coord,
    <a href="#fld-linearizecircle.radius">radius</a> : real,
    <a href="#fld-linearizecircle.segments">segments</a> : int
  } -&gt; coord vector
end
</pre>

### <a name="type-dim"></a>`dim`

```sml
datatype dim =
    XY
  | XYZ
  | XYM
  | XYZM
```

Coordinate dimensionality tag across 2D, 3D, measured, and 4D coordinates.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-xy"></a>`XY` |  | Planar or geographic 2D `(x, y)`. |
| <a name="con-xyz"></a>`XYZ` |  | 3D `(x, y, z)` with elevation. |
| <a name="con-xym"></a>`XYM` |  | Measured 2D `(x, y, m)`. |
| <a name="con-xyzm"></a>`XYZM` |  | 3D measured `(x, y, z, m)`. |

### <a name="type-coord"></a>`coord`

```sml
type coord = {
  x : real,
  y : real,
  z : real option,
  m : real option
}
```

A coordinate tuple supporting optional elevation `z` and linear measure `m`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-coord.x"></a>`x` | `real` |  |
| <a name="fld-coord.y"></a>`y` | `real` |  |
| <a name="fld-coord.z"></a>`z` | `real option` |  |
| <a name="fld-coord.m"></a>`m` | `real option` |  |

### <a name="type-bbox"></a>`bbox`

```sml
type bbox = {
  minX : real,
  minY : real,
  maxX : real,
  maxY : real
}
```

An axis-aligned 2D bounding box `[minX, maxX] x [minY, maxY]`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bbox.minx"></a>`minX` | `real` |  |
| <a name="fld-bbox.miny"></a>`minY` | `real` |  |
| <a name="fld-bbox.maxx"></a>`maxX` | `real` |  |
| <a name="fld-bbox.maxy"></a>`maxY` | `real` |  |

### <a name="type-geom"></a>`geom`

```sml
datatype geom =
    Point of coord option
  | LineString of coord vector
  | Polygon of {exterior : coord vector, holes : coord vector vector} option
  | MultiPoint of coord vector
  | MultiLineString of coord vector vector
  | MultiPolygon of {exterior : coord vector, holes : coord vector vector} vector
  | GeometryCollection of geom vector
```

OGC Simple Features 1.2.1 linear geometry payload (with `EMPTY` variants).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-point"></a>`Point` | `coord option` |  |
| <a name="con-linestring"></a>`LineString` | `coord vector` |  |
| <a name="con-polygon"></a>`Polygon` | `{exterior : coord vector, holes : coord vector vector} option` |  |
| <a name="con-multipoint"></a>`MultiPoint` | `coord vector` |  |
| <a name="con-multilinestring"></a>`MultiLineString` | `coord vector vector` |  |
| <a name="con-multipolygon"></a>`MultiPolygon` | `{exterior : coord vector, holes : coord vector vector} vector` |  |
| <a name="con-geometrycollection"></a>`GeometryCollection` | `geom vector` |  |

### <a name="type-t"></a>`t`

```sml
type t = {
  srid : int option,
  dim : dim,
  geom : geom
}
```

A top-level geospatial geometry with optional SRID, declared dimension, and payload.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-t.srid"></a>`srid` | `int option` |  |
| <a name="fld-t.dim"></a>`dim` | `dim` |  |
| <a name="fld-t.geom"></a>`geom` | `geom` |  |

### <a name="type-feature"></a>`feature`

```sml
type feature = {
  id : string option,
  geometry : t option,
  props : (string * string) list
}
```

A geospatial feature pairing an optional identifier and geometry with string properties.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-feature.id"></a>`id` | `string option` |  |
| <a name="fld-feature.geometry"></a>`geometry` | `t option` |  |
| <a name="fld-feature.props"></a>`props` | `(string * string) list` |  |

## Coordinate constructors and inspection

### <a name="val-xy"></a>`xy`

```sml
val xy : real * real -> coord
```

`xy (x, y)` constructs a 2D coordinate `{x, y, z = NONE, m = NONE}`.

**Example** `Real.== (#x (GeoGeom.xy (1.0, 2.0)), 1.0)`

### <a name="val-xyz"></a>`xyz`

```sml
val xyz : real * real * real -> coord
```

`xyz (x, y, z)` constructs a 3D coordinate `{x, y, z = SOME z, m = NONE}`.

**Example** `isSome (#z (GeoGeom.xyz (1.0, 2.0, 3.0)))`

### <a name="val-xym"></a>`xym`

```sml
val xym : real * real * real -> coord
```

`xym (x, y, m)` constructs a measured 2D coordinate `{x, y, z = NONE, m = SOME m}`.

**Example** `isSome (#m (GeoGeom.xym (1.0, 2.0, 4.0)))`

### <a name="val-xyzm"></a>`xyzm`

```sml
val xyzm : real * real * real * real -> coord
```

`xyzm (x, y, z, m)` constructs a 4D coordinate `{x, y, z = SOME z, m = SOME m}`.

**Example** `GeoGeom.coordDim (GeoGeom.xyzm (1.0, 2.0, 3.0, 4.0)) = GeoGeom.XYZM`

### <a name="val-coorddim"></a>`coordDim`

```sml
val coordDim : coord -> dim
```

`coordDim c` returns the coordinate dimensionality inferred from `z` and `m` presence.

**Example** `GeoGeom.coordDim (GeoGeom.xy (0.0, 0.0)) = GeoGeom.XY`

### <a name="val-hasz"></a>`hasZ`

```sml
val hasZ : dim -> bool
```

`hasZ d` returns `true` when dimension `d` includes elevation `z`.

**Example** `GeoGeom.hasZ GeoGeom.XYZ andalso not (GeoGeom.hasZ GeoGeom.XYM)`

### <a name="val-hasm"></a>`hasM`

```sml
val hasM : dim -> bool
```

`hasM d` returns `true` when dimension `d` includes measure `m`.

**Example** `GeoGeom.hasM GeoGeom.XYM andalso not (GeoGeom.hasM GeoGeom.XYZ)`

### <a name="val-dimcomponents"></a>`dimComponents`

```sml
val dimComponents : dim -> int
```

`dimComponents d` returns the scalar count (`2`, `3`, or `4`) for `d`.

**Example** `GeoGeom.dimComponents GeoGeom.XYZM = 4`

### <a name="val-isfinitecoord"></a>`isFiniteCoord`

```sml
val isFiniteCoord : coord -> bool
```

`isFiniteCoord c` returns `true` iff `x`, `y`, and any present `z`/`m` are finite reals.

**Example** `GeoGeom.isFiniteCoord (GeoGeom.xy (10.0, ~20.0))`

### <a name="val-coordequal"></a>`coordEqual`

```sml
val coordEqual : coord * coord -> bool
```

`coordEqual (a, b)` tests exact [`Real.==`](../../basis/sig/REAL.md#val-op-eq-eq) equality across all fields of `a` and `b`.

### <a name="val-coordapproxequal"></a>`coordApproxEqual`

```sml
val coordApproxEqual : real -> coord * coord -> bool
```

`coordApproxEqual eps (a, b)` returns `true` when all components of `a` and `b` match within `eps`.

### <a name="val-togeom2dpoint"></a>`toGeom2dPoint`

```sml
val toGeom2dPoint : coord -> Geom2d.point
```

`toGeom2dPoint c` converts `c` to a 2D [`Geom2d.point`](../../geom2d/sig/GEOM2D.md#type-point).

**Example** `Real.== (#x (GeoGeom.toGeom2dPoint (GeoGeom.xy (3.0, 4.0))), 3.0)`

### <a name="val-fromgeom2dpoint"></a>`fromGeom2dPoint`

```sml
val fromGeom2dPoint : Geom2d.point -> coord
```

`fromGeom2dPoint p` converts a [`Geom2d.point`](../../geom2d/sig/GEOM2D.md#type-point) to a 2D [`GeoGeom.coord`](#type-coord).

**Example** `Real.== (#y (GeoGeom.fromGeom2dPoint {x = 3.0, y = 4.0}), 4.0)`

## Geometry constructors and queries

### <a name="val-empty"></a>`empty`

```sml
val empty : dim -> geom -> t
```

`empty d g` wraps geometry payload `g` with `srid = NONE` and dimension `d`.

**Example** `GeoGeom.isEmpty (GeoGeom.empty GeoGeom.XY (GeoGeom.Point NONE))`

### <a name="val-make"></a>`make`

```sml
val make : int option -> dim -> geom -> t
```

`make srid d g` constructs a geometry value `{srid = srid, dim = d, geom = g}`.

### <a name="val-point"></a>`point`

```sml
val point : coord -> t
```

`point c` constructs a `Point (SOME c)` geometry inferring [`dim`](#type-dim) from `c`.

**Example** `GeoGeom.geomTypeName (GeoGeom.point (GeoGeom.xy (1.0, 2.0))) = "Point"`

### <a name="val-linestring"></a>`lineString`

```sml
val lineString : coord vector -> t
```

`lineString cs` constructs a `LineString cs` geometry inferring [`dim`](#type-dim) from `cs`.

### <a name="val-polygon"></a>`polygon`

```sml
val polygon : {exterior : coord vector, holes : coord vector vector} -> t
```

`polygon r` constructs a non-empty [`Polygon`](#con-polygon) from exterior and hole rings.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-polygon.exterior"></a>`exterior` | `coord vector` |  |
| <a name="fld-polygon.holes"></a>`holes` | `coord vector vector` |  |

### <a name="val-multipoint"></a>`multiPoint`

```sml
val multiPoint : coord vector -> t
```

`multiPoint cs` constructs a `MultiPoint cs` geometry.

### <a name="val-multilinestring"></a>`multiLineString`

```sml
val multiLineString : coord vector vector -> t
```

`multiLineString ls` constructs a `MultiLineString ls` geometry.

### <a name="val-multipolygon"></a>`multiPolygon`

```sml
val multiPolygon : {exterior : coord vector, holes : coord vector vector} vector -> t
```

`multiPolygon ps` constructs a `MultiPolygon ps` geometry.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-multipolygon.exterior"></a>`exterior` | `coord vector` |  |
| <a name="fld-multipolygon.holes"></a>`holes` | `coord vector vector` |  |

### <a name="val-geometrycollection"></a>`geometryCollection`

```sml
val geometryCollection : t vector -> t
```

`geometryCollection gs` builds a [`GeometryCollection`](#con-geometrycollection) from geometries `gs`.

### <a name="val-geomisempty"></a>`geomIsEmpty`

```sml
val geomIsEmpty : geom -> bool
```

`geomIsEmpty g` returns `true` iff payload `g` contains no coordinates.

### <a name="val-isempty"></a>`isEmpty`

```sml
val isEmpty : t -> bool
```

`isEmpty g` returns `true` iff `g` is empty (including empty collections).

**Example** `GeoGeom.isEmpty (GeoGeom.lineString (Vector.fromList []))`

### <a name="val-geomtypename"></a>`geomTypeName`

```sml
val geomTypeName : t -> string
```

`geomTypeName g` returns the OGC type name (`"Point"`, `"LineString"`, etc.) of `g`.

**Example** `GeoGeom.geomTypeName (GeoGeom.multiPoint (Vector.fromList [])) = "MultiPoint"`

### <a name="val-coordcount"></a>`coordCount`

```sml
val coordCount : t -> int
```

`coordCount g` counts the total number of coordinates stored in `g`.

### <a name="val-ringcount"></a>`ringCount`

```sml
val ringCount : t -> int
```

`ringCount g` counts the total number of polygon rings in `g`.

### <a name="val-partcount"></a>`partCount`

```sml
val partCount : t -> int
```

`partCount g` counts the top-level sub-parts (1 for non-empty atomic types, collection size for multi/collection).

### <a name="val-topoints"></a>`toPoints`

```sml
val toPoints : t -> coord vector
```

`toPoints g` flattens all coordinates in `g` in traversal order.

## Bounding boxes

### <a name="val-envelope"></a>`envelope`

```sml
val envelope : t -> bbox option
```

`envelope g` computes the tight 2D bounding box of finite coordinates in `g`, or `NONE` if empty.

**Example** `case GeoGeom.envelope (GeoGeom.lineString (Vector.fromList [GeoGeom.xy (1.0, 4.0), GeoGeom.xy (3.0, 2.0)])) of SOME b => Real.== (#minX b, 1.0) andalso Real.== (#maxY b, 4.0) | NONE => false`

### <a name="val-bboxfromcoords"></a>`bboxFromCoords`

```sml
val bboxFromCoords : coord vector -> bbox option
```

`bboxFromCoords cs` computes the tight bounding box of finite coordinates in `cs`.

### <a name="val-bboxintersects"></a>`bboxIntersects`

```sml
val bboxIntersects : bbox * bbox -> bool
```

`bboxIntersects (a, b)` returns `true` iff bounding boxes `a` and `b` overlap or touch.

**Example** `GeoGeom.bboxIntersects ({minX = 0.0, minY = 0.0, maxX = 2.0, maxY = 2.0}, {minX = 2.0, minY = 1.0, maxX = 4.0, maxY = 3.0})`

### <a name="val-bboxcontains"></a>`bboxContains`

```sml
val bboxContains : bbox * bbox -> bool
```

`bboxContains (a, b)` returns `true` iff bounding box `a` completely encloses `b`.

### <a name="val-bboxcontainscoord"></a>`bboxContainsCoord`

```sml
val bboxContainsCoord : bbox * coord -> bool
```

`bboxContainsCoord (b, c)` returns `true` iff coordinate `c` lies inside or on `b`.

### <a name="val-bboxexpand"></a>`bboxExpand`

```sml
val bboxExpand : bbox * coord -> bbox
```

`bboxExpand (b, c)` expands `b` to include coordinate `c`.

### <a name="val-bboxunion"></a>`bboxUnion`

```sml
val bboxUnion : bbox * bbox -> bbox
```

`bboxUnion (a, b)` returns the smallest bounding box containing both `a` and `b`.

### <a name="val-bboxtogeom2d"></a>`bboxToGeom2d`

```sml
val bboxToGeom2d : bbox -> Geom2d.box
```

`bboxToGeom2d b` converts `b` to a [`Geom2d.box`](../../geom2d/sig/GEOM2D.md#type-box).

### <a name="val-bboxfromgeom2d"></a>`bboxFromGeom2d`

```sml
val bboxFromGeom2d : Geom2d.box -> bbox
```

`bboxFromGeom2d b` converts a [`Geom2d.box`](../../geom2d/sig/GEOM2D.md#type-box) to [`GeoGeom.bbox`](#type-bbox).

## Transformations and normalization

### <a name="val-withsrid"></a>`withSrid`

```sml
val withSrid : int option -> t -> t
```

`withSrid srid g` replaces the SRID metadata of `g`.

**Example** `#srid (GeoGeom.withSrid (SOME 4326) (GeoGeom.point (GeoGeom.xy (0.0, 0.0)))) = SOME 4326`

### <a name="val-transformcoords"></a>`transformCoords`

```sml
val transformCoords : (coord -> coord) -> t -> t
```

`transformCoords f g` applies `f` to every coordinate in `g`.

### <a name="val-force2d"></a>`force2d`

```sml
val force2d : t -> t
```

`force2d g` strips `z` and `m` coordinates from `g` and sets `dim = XY`.

### <a name="val-force3d"></a>`force3d`

```sml
val force3d : real -> t -> t
```

`force3d defaultZ g` ensures every coordinate has `z`, setting missing `z` to `defaultZ`.

### <a name="val-forcedim"></a>`forceDim`

```sml
val forceDim : dim -> t -> t
```

`forceDim d g` coerces all coordinates in `g` to match dimension `d` (filling `0.0` where needed).

### <a name="val-reverse"></a>`reverse`

```sml
val reverse : t -> t
```

`reverse g` reverses vertex order of lines and polygon rings in `g`.

### <a name="val-normalize"></a>`normalize`

```sml
val normalize : t -> t
```

`normalize g` canonicalizes ring orientations (CCW exterior, CW holes), start vertices, line direction, and part order.

### <a name="val-equalsexact"></a>`equalsExact`

```sml
val equalsExact : real -> t * t -> bool
```

`equalsExact eps (a, b)` tests structural, SRID, dim, and coordinate equality within tolerance `eps`.

## ISO curve linearization

### <a name="val-linearizearc"></a>`linearizeArc`

```sml
val linearizeArc : {
  p0 : coord,
  p1 : coord,
  p2 : coord,
  segmentsPerQuadrant : int,
  tolerance : real option
} -> coord vector
```

`linearizeArc {p0, p1, p2, segmentsPerQuadrant, tolerance}` tessellates a 3-point circular arc into a polyline.

Handles full circles when `p0 = p2` and degenerates cleanly on collinear points.

**Example** `Vector.length (GeoGeom.linearizeArc {p0 = GeoGeom.xy (1.0, 0.0), p1 = GeoGeom.xy (0.0, 1.0), p2 = GeoGeom.xy (~1.0, 0.0), segmentsPerQuadrant = 8, tolerance = NONE}) >= 9`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-linearizearc.p0"></a>`p0` | `coord` |  |
| <a name="fld-linearizearc.p1"></a>`p1` | `coord` |  |
| <a name="fld-linearizearc.p2"></a>`p2` | `coord` |  |
| <a name="fld-linearizearc.segmentsperquadrant"></a>`segmentsPerQuadrant` | `int` |  |
| <a name="fld-linearizearc.tolerance"></a>`tolerance` | `real option` |  |

### <a name="val-linearizecircle"></a>`linearizeCircle`

```sml
val linearizeCircle : {
  center : coord,
  radius : real,
  segments : int
} -> coord vector
```

`linearizeCircle {center, radius, segments}` generates a closed CCW polygon ring approximating a circle.

**Example** `Vector.length (GeoGeom.linearizeCircle {center = GeoGeom.xy (0.0, 0.0), radius = 1.0, segments = 16}) = 17`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-linearizecircle.center"></a>`center` | `coord` |  |
| <a name="fld-linearizecircle.radius"></a>`radius` | `real` |  |
| <a name="fld-linearizecircle.segments"></a>`segments` | `int` |  |

## See also

[`GIS_ERROR`](../sig/GIS_ERROR.md), [`WKT`](../sig/WKT.md), [`WKB`](../sig/WKB.md)

---

<sub>Generated by runedoc from lib/gis/geo\_geom\_sig.sml; do not edit.</sub>
