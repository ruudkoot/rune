# signature GEOM2D_MESH

[2D geometry](../README.md) &rsaquo; Graphics &rsaquo; **GEOM2D_MESH**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 26 of 26 entries documented |
| Tests | not listed |
| Source | [lib/geom2d/geom2d\_mesh\_sig.sml](../../../../lib/geom2d/geom2d_mesh_sig.sml) |

## Synopsis

```sml
signature GEOM2D_MESH
structure Geom2dMesh :> GEOM2D_MESH
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Geom2dMesh`](../str/Geom2dMesh.md) |  | [lib/geom2d/geom2d\_mesh.sml](../../../../lib/geom2d/geom2d_mesh.sml) |

2D computational geometry meshes, predicates, clipping, visibility, and VPSC.

Provides adaptive-exact [`orient2d`](#val-orient2d) and [`incircle`](#val-incircle) predicates, convex hull,
Delaunay triangulation, clipped Voronoi cells, polygon clipping and
offsetting, ray-shape intersection, visibility graphs, funnel shortest
paths, and active-set VPSC separation-constraint solving.

## Contents

[Robust geometric predicates](#robust-geometric-predicates) &middot;
[Hulls, Delaunay triangulation, and Voronoi dual](#hulls-delaunay-triangulation-and-voronoi-dual) &middot;
[Polygon operations and ray-shape intersection](#polygon-operations-and-ray-shape-intersection) &middot;
[Visibility, funnel shortest paths, and VPSC](#visibility-funnel-shortest-paths-and-vpsc) &middot;
[Planar polygon booleans, sweep intersections, simplification, and bounding shapes](#planar-polygon-booleans-sweep-intersections-simplification-and-bounding-shapes)

## Interface

<pre>
signature GEOM2D_MESH =
sig
  val <a href="#val-orient2d">orient2d</a> : Geom2d.point * Geom2d.point * Geom2d.point -&gt; real
  val <a href="#val-incircle">incircle</a> : Geom2d.point * Geom2d.point * Geom2d.point * Geom2d.point -&gt; real
  val <a href="#val-convexhull">convexHull</a> : Geom2d.point vector -&gt; Geom2d.point vector
  val <a href="#val-delaunay">delaunay</a> : Geom2d.point vector -&gt; {
    <a href="#fld-delaunay.points">points</a> : Geom2d.point vector,
    <a href="#fld-delaunay.triangles">triangles</a> : (int * int * int) vector,
    <a href="#fld-delaunay.edges">edges</a> : (int * int) vector
  }
  val <a href="#val-voronoi">voronoi</a> : Geom2d.box -&gt; Geom2d.point vector -&gt; {
    <a href="#fld-voronoi.cells">cells</a> : Geom2d.point vector vector,
    <a href="#fld-voronoi.edges">edges</a> : (Geom2d.point * Geom2d.point) vector
  }
  val <a href="#val-clippolygonbox">clipPolygonBox</a> : Geom2d.box * Geom2d.point vector -&gt; Geom2d.point vector
  val <a href="#val-offsetpolygon">offsetPolygon</a> : real * Geom2d.point vector -&gt; Geom2d.point vector
  val <a href="#val-rayintersectshape">rayIntersectShape</a> : {
    <a href="#fld-rayintersectshape.origin">origin</a> : Geom2d.point,
    <a href="#fld-rayintersectshape.dir">dir</a> : Geom2d.vec,
    <a href="#fld-rayintersectshape.contours">contours</a> : Geom2d.segment list list
  } -&gt; Geom2d.point option
  val <a href="#val-visibilitygraph">visibilityGraph</a> : {
    <a href="#fld-visibilitygraph.obstacles">obstacles</a> : Geom2d.point vector vector,
    <a href="#fld-visibilitygraph.terminals">terminals</a> : Geom2d.point vector
  } -&gt; {
    nodes : Geom2d.point vector,
    edges : (int * int * real) vector
  }
  val <a href="#val-funnelshortestpath">funnelShortestPath</a> : {
    <a href="#fld-funnelshortestpath.corridor">corridor</a> : (Geom2d.point * Geom2d.point) vector,
    <a href="#fld-funnelshortestpath.start">start</a> : Geom2d.point,
    <a href="#fld-funnelshortestpath.goal">goal</a> : Geom2d.point
  } -&gt; Geom2d.point vector
  val <a href="#val-vpscsolve">vpscSolve</a> : {
    <a href="#fld-vpscsolve.vars">vars</a> : {desired : real, weight : real} vector,
    <a href="#fld-vpscsolve.sepconstraints">sepConstraints</a> : {left : int, right : int, gap : real} list
  } -&gt; real vector
  type <a href="#type-polygon_with_holes">polygon_with_holes</a> = {
    <a href="#fld-polygon_with_holes.exterior">exterior</a> : Geom2d.point vector,
    <a href="#fld-polygon_with_holes.holes">holes</a> : Geom2d.point vector vector
  }
  datatype <a href="#type-pip_result">pip_result</a> =
      <a href="#con-inside">Inside</a>
    | <a href="#con-boundary">Boundary</a>
    | <a href="#con-outside">Outside</a>
  type <a href="#type-segment">segment</a> = Geom2d.point * Geom2d.point
  type <a href="#type-seg_intersection">seg_intersection</a> = {
    <a href="#fld-seg_intersection.point">point</a> : Geom2d.point,
    <a href="#fld-seg_intersection.sega">segA</a> : int,
    <a href="#fld-seg_intersection.segb">segB</a> : int,
    <a href="#fld-seg_intersection.proper">proper</a> : bool
  }
  val <a href="#val-polygonunion">polygonUnion</a> : polygon_with_holes list * polygon_with_holes list -&gt; polygon_with_holes list
  val <a href="#val-polygonintersect">polygonIntersect</a> : polygon_with_holes list * polygon_with_holes list -&gt; polygon_with_holes list
  val <a href="#val-polygondiff">polygonDiff</a> : polygon_with_holes list * polygon_with_holes list -&gt; polygon_with_holes list
  val <a href="#val-polygonxor">polygonXor</a> : polygon_with_holes list * polygon_with_holes list -&gt; polygon_with_holes list
  val <a href="#val-segmentintersections">segmentIntersections</a> : segment vector * segment vector -&gt; seg_intersection list
  val <a href="#val-simplifydouglaspeucker">simplifyDouglasPeucker</a> : real * Geom2d.point vector -&gt; Geom2d.point vector
  val <a href="#val-simplifyvisvalingam">simplifyVisvalingam</a> : real * Geom2d.point vector -&gt; Geom2d.point vector
  val <a href="#val-pointinpolygonwithholes">pointInPolygonWithHoles</a> : polygon_with_holes * Geom2d.point -&gt; pip_result
  val <a href="#val-minboundingcircle">minBoundingCircle</a> : Geom2d.point vector -&gt; {<a href="#fld-minboundingcircle.center">center</a> : Geom2d.point, <a href="#fld-minboundingcircle.radius">radius</a> : real} option
  val <a href="#val-minorientedbox">minOrientedBox</a> : Geom2d.point vector -&gt; {
    <a href="#fld-minorientedbox.corners">corners</a> : Geom2d.point vector,
    <a href="#fld-minorientedbox.center">center</a> : Geom2d.point,
    <a href="#fld-minorientedbox.width">width</a> : real,
    <a href="#fld-minorientedbox.height">height</a> : real,
    <a href="#fld-minorientedbox.anglerad">angleRad</a> : real,
    <a href="#fld-minorientedbox.area">area</a> : real
  } option
  val <a href="#val-triangulatepolygon">triangulatePolygon</a> : polygon_with_holes -&gt; {
    <a href="#fld-triangulatepolygon.points">points</a> : Geom2d.point vector,
    <a href="#fld-triangulatepolygon.triangles">triangles</a> : (int * int * int) vector
  }
end
</pre>

## Robust geometric predicates

### <a name="val-orient2d"></a>`orient2d`

```sml
val orient2d : Geom2d.point * Geom2d.point * Geom2d.point -> real
```

`orient2d (a, b, c)` returns the signed twice-area of triangle `(a, b, c)`.

Positive when `(a, b, c)` is counter-clockwise, negative when clockwise, and
`0.0` when collinear, using an adaptive fast filter with exact integer fallback.

**Example** `orient2d (Geom2d.pt (0.0, 0.0), Geom2d.pt (1.0, 0.0), Geom2d.pt (0.0, 1.0)) > 0.0`

### <a name="val-incircle"></a>`incircle`

```sml
val incircle : Geom2d.point * Geom2d.point * Geom2d.point * Geom2d.point -> real
```

`incircle (a, b, c, d)` tests whether `d` lies inside the circumcircle of `(a, b, c)`.

For counter-clockwise `(a, b, c)`, positive means strictly inside, negative
outside, and `0.0` cocircular, with exact integer fallback on near-zero cases.

**Example** `incircle (Geom2d.pt (0.0, 0.0), Geom2d.pt (2.0, 0.0), Geom2d.pt (0.0, 2.0), Geom2d.pt (0.5, 0.5)) > 0.0`

## Hulls, Delaunay triangulation, and Voronoi dual

### <a name="val-convexhull"></a>`convexHull`

```sml
val convexHull : Geom2d.point vector -> Geom2d.point vector
```

`convexHull pts` computes the counter-clockwise convex hull vertices of `pts`.

Handles empty, single, duplicate, and collinear point sets via Andrew's monotone chain.

**Example** `Vector.length (convexHull (Vector.fromList [Geom2d.pt (0.0, 0.0), Geom2d.pt (2.0, 0.0), Geom2d.pt (1.0, 0.0), Geom2d.pt (1.0, 2.0)])) = 3`

### <a name="val-delaunay"></a>`delaunay`

```sml
val delaunay : Geom2d.point vector -> {
  points : Geom2d.point vector,
  triangles : (int * int * int) vector,
  edges : (int * int) vector
}
```

`delaunay pts` computes the exact sweep-hull Delaunay triangulation of `pts`.

Deduplicates coincident points into `points` and returns empty `triangles` when
fewer than three non-collinear points exist.

**Example** `Vector.length (#triangles (delaunay (Vector.fromList [Geom2d.pt (0.0, 0.0), Geom2d.pt (1.0, 0.0), Geom2d.pt (1.0, 1.0), Geom2d.pt (0.0, 1.0)]))) = 2`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-delaunay.points"></a>`points` | `Geom2d.point vector` |  |
| <a name="fld-delaunay.triangles"></a>`triangles` | `(int * int * int) vector` |  |
| <a name="fld-delaunay.edges"></a>`edges` | `(int * int) vector` |  |

### <a name="val-voronoi"></a>`voronoi`

```sml
val voronoi : Geom2d.box -> Geom2d.point vector -> {
  cells : Geom2d.point vector vector,
  edges : (Geom2d.point * Geom2d.point) vector
}
```

`voronoi bounds pts` computes clipped Voronoi dual cells over `bounds`.

Returns one cell polygon per input site in `pts` and the clipped Voronoi edges.

**Example** `Vector.length (#cells (voronoi (Geom2d.boxFromRect {x = 0.0, y = 0.0, width = 10.0, height = 10.0}) (Vector.fromList [Geom2d.pt (2.0, 5.0), Geom2d.pt (8.0, 5.0)]))) = 2`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-voronoi.cells"></a>`cells` | `Geom2d.point vector vector` |  |
| <a name="fld-voronoi.edges"></a>`edges` | `(Geom2d.point * Geom2d.point) vector` |  |

## Polygon operations and ray-shape intersection

### <a name="val-clippolygonbox"></a>`clipPolygonBox`

```sml
val clipPolygonBox : Geom2d.box * Geom2d.point vector -> Geom2d.point vector
```

`clipPolygonBox (box, poly)` clips polygon `poly` against axis-aligned `box`.

Uses Sutherland-Hodgman clipping and returns an empty vector if completely outside.

**Example** `Vector.length (clipPolygonBox (Geom2d.boxFromRect {x = 0.0, y = 0.0, width = 2.0, height = 2.0}, Vector.fromList [Geom2d.pt (~1.0, ~1.0), Geom2d.pt (3.0, ~1.0), Geom2d.pt (3.0, 3.0), Geom2d.pt (~1.0, 3.0)])) = 4`

### <a name="val-offsetpolygon"></a>`offsetPolygon`

```sml
val offsetPolygon : real * Geom2d.point vector -> Geom2d.point vector
```

`offsetPolygon (dist, poly)` offsets a simple polygon outward (`dist > 0`) or inward (`dist < 0`).

Preserves vertex winding and bevel-clamps sharp miter spikes.

**Example** `Vector.length (offsetPolygon (1.0, Vector.fromList [Geom2d.pt (0.0, 0.0), Geom2d.pt (2.0, 0.0), Geom2d.pt (2.0, 2.0), Geom2d.pt (0.0, 2.0)])) >= 4`

### <a name="val-rayintersectshape"></a>`rayIntersectShape`

```sml
val rayIntersectShape : {
  origin : Geom2d.point,
  dir : Geom2d.vec,
  contours : Geom2d.segment list list
} -> Geom2d.point option
```

`rayIntersectShape {origin, dir, contours}` finds the nearest forward ray hit on `contours`.

Returns `NONE` on [`Geom2d.zeroVec`](../sig/GEOM2D.md#val-zerovec), non-finite inputs, or empty contours, and
deterministically skips zero-distance boundary grazes.

**Example** `case rayIntersectShape {origin = Geom2d.origin, dir = Geom2d.vec (1.0, 0.0), contours = [[Geom2d.SegLine (Geom2d.pt (5.0, ~2.0), Geom2d.pt (5.0, 2.0))]]} of SOME p => Real.abs (#x p - 5.0) < 1.0e~12 | NONE => false`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rayintersectshape.origin"></a>`origin` | `Geom2d.point` |  |
| <a name="fld-rayintersectshape.dir"></a>`dir` | `Geom2d.vec` |  |
| <a name="fld-rayintersectshape.contours"></a>`contours` | `Geom2d.segment list list` |  |

## Visibility, funnel shortest paths, and VPSC

### <a name="val-visibilitygraph"></a>`visibilityGraph`

```sml
val visibilityGraph : {
  obstacles : Geom2d.point vector vector,
  terminals : Geom2d.point vector
} -> {
  nodes : Geom2d.point vector,
  edges : (int * int * real) vector
}
```

`visibilityGraph {obstacles, terminals}` builds the 2D obstacle-avoiding visibility graph.

Node indices `0 .. length terminals - 1` correspond to `terminals`, followed by
obstacle polygon vertices.

**Example** `Vector.length (#edges (visibilityGraph {obstacles = Vector.fromList [], terminals = Vector.fromList [Geom2d.pt (0.0, 0.0), Geom2d.pt (3.0, 4.0)]})) = 1`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-visibilitygraph.obstacles"></a>`obstacles` | `Geom2d.point vector vector` |  |
| <a name="fld-visibilitygraph.terminals"></a>`terminals` | `Geom2d.point vector` |  |

### <a name="val-funnelshortestpath"></a>`funnelShortestPath`

```sml
val funnelShortestPath : {
  corridor : (Geom2d.point * Geom2d.point) vector,
  start : Geom2d.point,
  goal : Geom2d.point
} -> Geom2d.point vector
```

`funnelShortestPath {corridor, start, goal}` finds the shortest path through `corridor`.

Each portal `(left, right)` in `corridor` places `left` on the left and `right`
on the right when walking from `start` to `goal`.

**Example** `Vector.length (funnelShortestPath {corridor = Vector.fromList [(Geom2d.pt (~1.0, 1.0), Geom2d.pt (1.0, 1.0))], start = Geom2d.pt (0.0, 0.0), goal = Geom2d.pt (0.0, 2.0)}) = 2`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-funnelshortestpath.corridor"></a>`corridor` | `(Geom2d.point * Geom2d.point) vector` |  |
| <a name="fld-funnelshortestpath.start"></a>`start` | `Geom2d.point` |  |
| <a name="fld-funnelshortestpath.goal"></a>`goal` | `Geom2d.point` |  |

### <a name="val-vpscsolve"></a>`vpscSolve`

```sml
val vpscSolve : {
  vars : {desired : real, weight : real} vector,
  sepConstraints : {left : int, right : int, gap : real} list
} -> real vector
```

`vpscSolve {vars, sepConstraints}` solves 1D quadratic placement with separation constraints.

Minimizes `sum_i weight_i * (x_i - desired_i)^2` subject to `x_left + gap <= x_right`
using the Dwyer-Marriott-Stuckey active-set method.

**Raises** [`Geom2dError.Error`](../sig/GEOM2D_ERROR.md#exn-error) with [`Geom2dError.NonFiniteInput`](../sig/GEOM2D_ERROR.md#con-nonfiniteinput) if any variable or gap is non-finite, or [`Geom2dError.InvalidInput`](../sig/GEOM2D_ERROR.md#con-invalidinput) if any weight is non-positive, indices are out of range, or constraints form a cycle or infeasible self-constraint.

**Example** `let val xs = vpscSolve {vars = Vector.fromList [{desired = 10.0, weight = 1.0}, {desired = 0.0, weight = 1.0}], sepConstraints = [{left = 0, right = 1, gap = 2.0}]} in Real.abs (Vector.sub (xs, 0) - 4.0) < 1.0e~10 andalso Real.abs (Vector.sub (xs, 1) - 6.0) < 1.0e~10 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-vpscsolve.vars"></a>`vars` | `{desired : real, weight : real} vector` |  |
| <a name="fld-vpscsolve.sepconstraints"></a>`sepConstraints` | `{left : int, right : int, gap : real} list` |  |

## Planar polygon booleans, sweep intersections, simplification, and bounding shapes

### <a name="type-polygon_with_holes"></a>`polygon_with_holes`

```sml
type polygon_with_holes = {
  exterior : Geom2d.point vector,
  holes : Geom2d.point vector vector
}
```

A planar polygon represented by an exterior ring and zero or more hole rings.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-polygon_with_holes.exterior"></a>`exterior` | `Geom2d.point vector` |  |
| <a name="fld-polygon_with_holes.holes"></a>`holes` | `Geom2d.point vector vector` |  |

### <a name="type-pip_result"></a>`pip_result`

```sml
datatype pip_result =
    Inside
  | Boundary
  | Outside
```

Classification of a query point relative to a polygon with holes.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-inside"></a>`Inside` |  | Strictly inside the polygon exterior and outside all holes. |
| <a name="con-boundary"></a>`Boundary` |  | On an edge or vertex of the exterior ring or any hole ring. |
| <a name="con-outside"></a>`Outside` |  | Outside the exterior ring or strictly inside a hole. |

### <a name="type-segment"></a>`segment`

```sml
type segment = Geom2d.point * Geom2d.point
```

A straight 2D line segment `(p, q)` between two endpoints.

### <a name="type-seg_intersection"></a>`seg_intersection`

```sml
type seg_intersection = {
  point : Geom2d.point,
  segA : int,
  segB : int,
  proper : bool
}
```

A reported intersection between segment `segA` and segment `segB`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-seg_intersection.point"></a>`point` | `Geom2d.point` |  |
| <a name="fld-seg_intersection.sega"></a>`segA` | `int` |  |
| <a name="fld-seg_intersection.segb"></a>`segB` | `int` |  |
| <a name="fld-seg_intersection.proper"></a>`proper` | `bool` |  |

### <a name="val-polygonunion"></a>`polygonUnion`

```sml
val polygonUnion : polygon_with_holes list * polygon_with_holes list -> polygon_with_holes list
```

`polygonUnion (a, b)` computes the planar boolean union of polygon sets `a` and `b`.

Returns normalized non-empty polygons with counter-clockwise exteriors and clockwise holes.

**Example** `let val sq1 = {exterior = Vector.fromList [Geom2d.pt (0.0, 0.0), Geom2d.pt (2.0, 0.0), Geom2d.pt (2.0, 2.0), Geom2d.pt (0.0, 2.0)], holes = Vector.fromList []} val sq2 = {exterior = Vector.fromList [Geom2d.pt (1.0, 0.0), Geom2d.pt (3.0, 0.0), Geom2d.pt (3.0, 2.0), Geom2d.pt (1.0, 2.0)], holes = Vector.fromList []} in List.length (polygonUnion ([sq1], [sq2])) = 1 end`

### <a name="val-polygonintersect"></a>`polygonIntersect`

```sml
val polygonIntersect : polygon_with_holes list * polygon_with_holes list -> polygon_with_holes list
```

`polygonIntersect (a, b)` computes the planar boolean intersection of `a` and `b`.

Returns normalized non-empty polygons with counter-clockwise exteriors and clockwise holes.

**Example** `let val sq1 = {exterior = Vector.fromList [Geom2d.pt (0.0, 0.0), Geom2d.pt (2.0, 0.0), Geom2d.pt (2.0, 2.0), Geom2d.pt (0.0, 2.0)], holes = Vector.fromList []} val sq2 = {exterior = Vector.fromList [Geom2d.pt (1.0, 0.0), Geom2d.pt (3.0, 0.0), Geom2d.pt (3.0, 2.0), Geom2d.pt (1.0, 2.0)], holes = Vector.fromList []} in List.length (polygonIntersect ([sq1], [sq2])) = 1 end`

### <a name="val-polygondiff"></a>`polygonDiff`

```sml
val polygonDiff : polygon_with_holes list * polygon_with_holes list -> polygon_with_holes list
```

`polygonDiff (a, b)` computes the planar boolean difference `a \ b`.

Returns normalized non-empty polygons with counter-clockwise exteriors and clockwise holes.

**Example** `let val sq1 = {exterior = Vector.fromList [Geom2d.pt (0.0, 0.0), Geom2d.pt (2.0, 0.0), Geom2d.pt (2.0, 2.0), Geom2d.pt (0.0, 2.0)], holes = Vector.fromList []} in List.null (polygonDiff ([sq1], [sq1])) end`

### <a name="val-polygonxor"></a>`polygonXor`

```sml
val polygonXor : polygon_with_holes list * polygon_with_holes list -> polygon_with_holes list
```

`polygonXor (a, b)` computes the planar boolean symmetric difference of `a` and `b`.

Returns normalized non-empty polygons with counter-clockwise exteriors and clockwise holes.

**Example** `let val sq1 = {exterior = Vector.fromList [Geom2d.pt (0.0, 0.0), Geom2d.pt (2.0, 0.0), Geom2d.pt (2.0, 2.0), Geom2d.pt (0.0, 2.0)], holes = Vector.fromList []} in List.null (polygonXor ([sq1], [sq1])) end`

### <a name="val-segmentintersections"></a>`segmentIntersections`

```sml
val segmentIntersections : segment vector * segment vector -> seg_intersection list
```

`segmentIntersections (segsA, segsB)` finds all intersections between `segsA` and `segsB`.

Uses a Bentley-Ottmann sweep emitting proper crossings (`proper = true`) and
touches or collinear overlap endpoints (`proper = false`), sorted by
`(segA, segB, x, y)`.

**Example** `case segmentIntersections (Vector.fromList [(Geom2d.pt (0.0, 0.0), Geom2d.pt (2.0, 2.0))], Vector.fromList [(Geom2d.pt (0.0, 2.0), Geom2d.pt (2.0, 0.0))]) of [r] => #proper r andalso Real.abs (#x (#point r) - 1.0) < 1.0e~12 | _ => false`

### <a name="val-simplifydouglaspeucker"></a>`simplifyDouglasPeucker`

```sml
val simplifyDouglasPeucker : real * Geom2d.point vector -> Geom2d.point vector
```

`simplifyDouglasPeucker (tol, pts)` simplifies polyline `pts` within distance `tol`.

Preserves start and end points and passes through vectors with fewer than 2 points.

**Raises** [`Geom2dError.Error`](../sig/GEOM2D_ERROR.md#exn-error) with [`Geom2dError.NonFiniteInput`](../sig/GEOM2D_ERROR.md#con-nonfiniteinput) if `tol` is non-finite, or [`Geom2dError.InvalidInput`](../sig/GEOM2D_ERROR.md#con-invalidinput) if `tol` is negative.

**Example** `Vector.length (simplifyDouglasPeucker (0.5, Vector.fromList [Geom2d.pt (0.0, 0.0), Geom2d.pt (1.0, 0.1), Geom2d.pt (2.0, 0.0)])) = 2`

### <a name="val-simplifyvisvalingam"></a>`simplifyVisvalingam`

```sml
val simplifyVisvalingam : real * Geom2d.point vector -> Geom2d.point vector
```

`simplifyVisvalingam (minArea, pts)` simplifies polyline `pts` by triangle area threshold `minArea`.

Preserves start and end points and passes through vectors with fewer than 2 points.

**Raises** [`Geom2dError.Error`](../sig/GEOM2D_ERROR.md#exn-error) with [`Geom2dError.NonFiniteInput`](../sig/GEOM2D_ERROR.md#con-nonfiniteinput) if `minArea` is non-finite, or [`Geom2dError.InvalidInput`](../sig/GEOM2D_ERROR.md#con-invalidinput) if `minArea` is negative.

**Example** `Vector.length (simplifyVisvalingam (0.5, Vector.fromList [Geom2d.pt (0.0, 0.0), Geom2d.pt (1.0, 0.2), Geom2d.pt (2.0, 0.0)])) = 2`

### <a name="val-pointinpolygonwithholes"></a>`pointInPolygonWithHoles`

```sml
val pointInPolygonWithHoles : polygon_with_holes * Geom2d.point -> pip_result
```

`pointInPolygonWithHoles (poly, p)` classifies `p` against `poly` using exact [`orient2d`](#val-orient2d).

**Example** `case pointInPolygonWithHoles ({exterior = Vector.fromList [Geom2d.pt (0.0, 0.0), Geom2d.pt (4.0, 0.0), Geom2d.pt (4.0, 4.0), Geom2d.pt (0.0, 4.0)], holes = Vector.fromList []}, Geom2d.pt (2.0, 2.0)) of Inside => true | _ => false`

### <a name="val-minboundingcircle"></a>`minBoundingCircle`

```sml
val minBoundingCircle : Geom2d.point vector -> {center : Geom2d.point, radius : real} option
```

`minBoundingCircle pts` computes the minimum enclosing circle of `pts` via Welzl's algorithm.

Returns `NONE` if `pts` contains no finite points.

**Example** `case minBoundingCircle (Vector.fromList [Geom2d.pt (0.0, 0.0), Geom2d.pt (2.0, 0.0)]) of SOME c => Real.abs (#radius c - 1.0) < 1.0e~12 | NONE => false`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-minboundingcircle.center"></a>`center` | `Geom2d.point` |  |
| <a name="fld-minboundingcircle.radius"></a>`radius` | `real` |  |

### <a name="val-minorientedbox"></a>`minOrientedBox`

```sml
val minOrientedBox : Geom2d.point vector -> {
  corners : Geom2d.point vector,
  center : Geom2d.point,
  width : real,
  height : real,
  angleRad : real,
  area : real
} option
```

`minOrientedBox pts` computes the minimum-area oriented bounding box over `convexHull pts`.

Returns `NONE` if `pts` contains no finite points.

**Example** `case minOrientedBox (Vector.fromList [Geom2d.pt (0.0, 0.0), Geom2d.pt (3.0, 0.0), Geom2d.pt (3.0, 2.0), Geom2d.pt (0.0, 2.0)]) of SOME b => Real.abs (#area b - 6.0) < 1.0e~12 | NONE => false`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-minorientedbox.corners"></a>`corners` | `Geom2d.point vector` |  |
| <a name="fld-minorientedbox.center"></a>`center` | `Geom2d.point` |  |
| <a name="fld-minorientedbox.width"></a>`width` | `real` |  |
| <a name="fld-minorientedbox.height"></a>`height` | `real` |  |
| <a name="fld-minorientedbox.anglerad"></a>`angleRad` | `real` |  |
| <a name="fld-minorientedbox.area"></a>`area` | `real` |  |

### <a name="val-triangulatepolygon"></a>`triangulatePolygon`

```sml
val triangulatePolygon : polygon_with_holes -> {
  points : Geom2d.point vector,
  triangles : (int * int * int) vector
}
```

`triangulatePolygon poly` triangulates a simple polygon with zero or more holes via constrained earcut using exact [`orient2d`](#val-orient2d).

Returns vertex positions `points` and counter-clockwise triangle index triples `triangles`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-triangulatepolygon.points"></a>`points` | `Geom2d.point vector` |  |
| <a name="fld-triangulatepolygon.triangles"></a>`triangles` | `(int * int * int) vector` |  |

---

<sub>Generated by runedoc from lib/geom2d/geom2d\_mesh\_sig.sml; do not edit.</sub>
