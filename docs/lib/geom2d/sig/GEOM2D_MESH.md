# signature GEOM2D_MESH

[2D geometry](../README.md) &rsaquo; Graphics &rsaquo; **GEOM2D_MESH**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 11 of 11 entries documented |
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
[Visibility, funnel shortest paths, and VPSC](#visibility-funnel-shortest-paths-and-vpsc)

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

`delaunay pts` computes the Bowyer-Watson Delaunay triangulation of `pts`.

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

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if any weight is non-positive, inputs are non-finite, indices are out of range, or constraints form a cycle or infeasible self-constraint.

**Example** `let val xs = vpscSolve {vars = Vector.fromList [{desired = 10.0, weight = 1.0}, {desired = 0.0, weight = 1.0}], sepConstraints = [{left = 0, right = 1, gap = 2.0}]} in Real.abs (Vector.sub (xs, 0) - 4.0) < 1.0e~10 andalso Real.abs (Vector.sub (xs, 1) - 6.0) < 1.0e~10 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-vpscsolve.vars"></a>`vars` | `{desired : real, weight : real} vector` |  |
| <a name="fld-vpscsolve.sepconstraints"></a>`sepConstraints` | `{left : int, right : int, gap : real} list` |  |

---

<sub>Generated by runedoc from lib/geom2d/geom2d\_mesh\_sig.sml; do not edit.</sub>
