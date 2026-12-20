(* 2D computational geometry meshes, predicates, clipping, visibility, and VPSC.

   Provides adaptive-exact `orient2d` and `incircle` predicates, convex hull,
   Delaunay triangulation, clipped Voronoi cells, polygon clipping and
   offsetting, ray-shape intersection, visibility graphs, funnel shortest
   paths, and active-set VPSC separation-constraint solving.

   Area: Graphics *)
signature GEOM2D_MESH =
sig
  (* ---- Robust geometric predicates ---- *)

  (* `orient2d (a, b, c)` returns the signed twice-area of triangle `(a, b, c)`.

     Positive when `(a, b, c)` is counter-clockwise, negative when clockwise, and
     `0.0` when collinear, using an adaptive fast filter with exact integer fallback.

     Example: `orient2d (Geom2d.pt (0.0, 0.0), Geom2d.pt (1.0, 0.0), Geom2d.pt (0.0, 1.0)) > 0.0` *)
  val orient2d : Geom2d.point * Geom2d.point * Geom2d.point -> real

  (* `incircle (a, b, c, d)` tests whether `d` lies inside the circumcircle of `(a, b, c)`.

     For counter-clockwise `(a, b, c)`, positive means strictly inside, negative
     outside, and `0.0` cocircular, with exact integer fallback on near-zero cases.

     Example: `incircle (Geom2d.pt (0.0, 0.0), Geom2d.pt (2.0, 0.0), Geom2d.pt (0.0, 2.0), Geom2d.pt (0.5, 0.5)) > 0.0` *)
  val incircle : Geom2d.point * Geom2d.point * Geom2d.point * Geom2d.point -> real

  (* ---- Hulls, Delaunay triangulation, and Voronoi dual ---- *)

  (* `convexHull pts` computes the counter-clockwise convex hull vertices of `pts`.

     Handles empty, single, duplicate, and collinear point sets via Andrew's monotone chain.

     Example: `Vector.length (convexHull (Vector.fromList [Geom2d.pt (0.0, 0.0), Geom2d.pt (2.0, 0.0), Geom2d.pt (1.0, 0.0), Geom2d.pt (1.0, 2.0)])) = 3` *)
  val convexHull : Geom2d.point vector -> Geom2d.point vector

  (* `delaunay pts` computes the Bowyer-Watson Delaunay triangulation of `pts`.

     Deduplicates coincident points into `points` and returns empty `triangles` when
     fewer than three non-collinear points exist.

     Example: `Vector.length (#triangles (delaunay (Vector.fromList [Geom2d.pt (0.0, 0.0), Geom2d.pt (1.0, 0.0), Geom2d.pt (1.0, 1.0), Geom2d.pt (0.0, 1.0)]))) = 2` *)
  val delaunay : Geom2d.point vector -> {
    points : Geom2d.point vector,
    triangles : (int * int * int) vector,
    edges : (int * int) vector
  }

  (* `voronoi bounds pts` computes clipped Voronoi dual cells over `bounds`.

     Returns one cell polygon per input site in `pts` and the clipped Voronoi edges.

     Example: `Vector.length (#cells (voronoi (Geom2d.boxFromRect {x = 0.0, y = 0.0, width = 10.0, height = 10.0}) (Vector.fromList [Geom2d.pt (2.0, 5.0), Geom2d.pt (8.0, 5.0)]))) = 2` *)
  val voronoi : Geom2d.box -> Geom2d.point vector -> {
    cells : Geom2d.point vector vector,
    edges : (Geom2d.point * Geom2d.point) vector
  }

  (* ---- Polygon operations and ray-shape intersection ---- *)

  (* `clipPolygonBox (box, poly)` clips polygon `poly` against axis-aligned `box`.

     Uses Sutherland-Hodgman clipping and returns an empty vector if completely outside.

     Example: `Vector.length (clipPolygonBox (Geom2d.boxFromRect {x = 0.0, y = 0.0, width = 2.0, height = 2.0}, Vector.fromList [Geom2d.pt (~1.0, ~1.0), Geom2d.pt (3.0, ~1.0), Geom2d.pt (3.0, 3.0), Geom2d.pt (~1.0, 3.0)])) = 4` *)
  val clipPolygonBox : Geom2d.box * Geom2d.point vector -> Geom2d.point vector

  (* `offsetPolygon (dist, poly)` offsets a simple polygon outward (`dist > 0`) or inward (`dist < 0`).

     Preserves vertex winding and bevel-clamps sharp miter spikes.

     Example: `Vector.length (offsetPolygon (1.0, Vector.fromList [Geom2d.pt (0.0, 0.0), Geom2d.pt (2.0, 0.0), Geom2d.pt (2.0, 2.0), Geom2d.pt (0.0, 2.0)])) >= 4` *)
  val offsetPolygon : real * Geom2d.point vector -> Geom2d.point vector

  (* `rayIntersectShape {origin, dir, contours}` finds the nearest forward ray hit on `contours`.

     Returns `NONE` on `Geom2d.zeroVec`, non-finite inputs, or empty contours, and
     deterministically skips zero-distance boundary grazes.

     Example: `case rayIntersectShape {origin = Geom2d.origin, dir = Geom2d.vec (1.0, 0.0), contours = [[Geom2d.SegLine (Geom2d.pt (5.0, ~2.0), Geom2d.pt (5.0, 2.0))]]} of SOME p => Real.abs (#x p - 5.0) < 1.0e~12 | NONE => false` *)
  val rayIntersectShape : {
    origin : Geom2d.point,
    dir : Geom2d.vec,
    contours : Geom2d.segment list list
  } -> Geom2d.point option

  (* ---- Visibility, funnel shortest paths, and VPSC ---- *)

  (* `visibilityGraph {obstacles, terminals}` builds the 2D obstacle-avoiding visibility graph.

     Node indices `0 .. length terminals - 1` correspond to `terminals`, followed by
     obstacle polygon vertices.

     Example: `Vector.length (#edges (visibilityGraph {obstacles = Vector.fromList [], terminals = Vector.fromList [Geom2d.pt (0.0, 0.0), Geom2d.pt (3.0, 4.0)]})) = 1` *)
  val visibilityGraph : {
    obstacles : Geom2d.point vector vector,
    terminals : Geom2d.point vector
  } -> {
    nodes : Geom2d.point vector,
    edges : (int * int * real) vector
  }

  (* `funnelShortestPath {corridor, start, goal}` finds the shortest path through `corridor`.

     Each portal `(left, right)` in `corridor` places `left` on the left and `right`
     on the right when walking from `start` to `goal`.

     Example: `Vector.length (funnelShortestPath {corridor = Vector.fromList [(Geom2d.pt (~1.0, 1.0), Geom2d.pt (1.0, 1.0))], start = Geom2d.pt (0.0, 0.0), goal = Geom2d.pt (0.0, 2.0)}) = 2` *)
  val funnelShortestPath : {
    corridor : (Geom2d.point * Geom2d.point) vector,
    start : Geom2d.point,
    goal : Geom2d.point
  } -> Geom2d.point vector

  (* `vpscSolve {vars, sepConstraints}` solves 1D quadratic placement with separation constraints.

     Minimizes `sum_i weight_i * (x_i - desired_i)^2` subject to `x_left + gap <= x_right`
     using the Dwyer-Marriott-Stuckey active-set method.

     Raises: `Domain` if any weight is non-positive, inputs are non-finite, indices are out of range, or constraints form a cycle or infeasible self-constraint.

     Example: `let val xs = vpscSolve {vars = Vector.fromList [{desired = 10.0, weight = 1.0}, {desired = 0.0, weight = 1.0}], sepConstraints = [{left = 0, right = 1, gap = 2.0}]} in Real.abs (Vector.sub (xs, 0) - 4.0) < 1.0e~10 andalso Real.abs (Vector.sub (xs, 1) - 6.0) < 1.0e~10 end` *)
  val vpscSolve : {
    vars : {desired : real, weight : real} vector,
    sepConstraints : {left : int, right : int, gap : real} list
  } -> real vector
end
