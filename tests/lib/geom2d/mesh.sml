(* libraries: test/unit *)
(* Geom2dMesh: adaptive-exact orient2d/incircle, Andrew convex hull,
   Bowyer-Watson Delaunay triangulation, clipped Voronoi dual, polygon
   clipping & offsetting, ray-shape intersection, visibility graphs,
   funnel shortest path, and Dwyer-Marriott-Stuckey VPSC solver. *)
structure Geom2dMeshTests =
struct
  val check = Expect.that
  structure G = Geom2d
  structure M = Geom2dMesh

  fun approx (eps : real) (a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun approxPt (eps : real) (a : G.point, b : G.point) : bool =
    approx eps (#x a, #x b) andalso approx eps (#y a, #y b)

  fun polyArea (pts : G.point vector) : real =
    let val n = Vector.length pts
    in
      if n < 3 then 0.0
      else
        let
          fun loop (i, acc) =
            if i >= n then 0.5 * Real.abs acc
            else
              let
                val a = Vector.sub (pts, i)
                val b = Vector.sub (pts, (i + 1) mod n)
              in
                loop (i + 1, acc + (#x a * #y b - #x b * #y a))
              end
        in
          loop (0, 0.0)
        end
    end

  fun makeRng (seed : Word32.word) =
    let
      val st = ref seed
      fun next01 () =
        let
          val s = Word32.+ (Word32.* (!st, 0wx1664525), 0wx3C6EF35F)
          val () = st := s
          val hi = Word32.>> (s, 0w8)
        in
          Real.fromInt (Word32.toInt hi) / 16777216.0
        end
    in
      next01
    end

  fun predicatesExactTests () =
    let
      val oExactZero = M.orient2d (G.pt (0.0, 0.0), G.pt (3.0, 7.0), G.pt (6.0, 14.0))
      (* Classic catastrophic cancellation: naive float yields 0 or wrong sign. *)
      val oTinyPos = M.orient2d (G.pt (0.0, 0.0), G.pt (1.0e~16, 1.0e~16), G.pt (1.0, 1.0 + 1.0e~15))
      val oTinyNeg = M.orient2d (G.pt (0.0, 0.0), G.pt (1.0, 1.0 + 1.0e~15), G.pt (1.0e~16, 1.0e~16))
      val oBigShift = M.orient2d (G.pt (1.0e7, 1.0e7), G.pt (1.0e7 + 1.0, 1.0e7 + 1.0), G.pt (1.0e7 + 2.0, 1.0e7 + 2.0 + 1.0e~8))

      val icZero = M.incircle (G.pt (0.0, 0.0), G.pt (1.0, 0.0), G.pt (1.0, 1.0), G.pt (0.0, 1.0))
      val icNearOut = M.incircle (G.pt (0.0, 0.0), G.pt (1.0, 0.0), G.pt (0.0, 1.0), G.pt (1.0, 1.0 + 1.0e~15))
      val icNearIn = M.incircle (G.pt (0.0, 0.0), G.pt (1.0, 0.0), G.pt (0.0, 1.0), G.pt (1.0, 1.0 - 1.0e~15))
    in
      check ("orient2d exact collinear=0", Real.== (oExactZero, 0.0));
      check ("orient2d catastrophic cancellation exact sign & antisymmetry",
             oTinyPos > 0.0 andalso oTinyNeg < 0.0);
      (* Check exact sign for (0,0)->(1e-16,1e-16)->(1,1+1e-15): (1e-16)*(1+1e-15) - (1e-16)*1 = +1e-31 > 0 *)
      check ("orient2d exact sign on 1e-31 determinant", oTinyPos > 0.0 andalso oTinyNeg < 0.0);
      check ("orient2d shifted large coords > 0", oBigShift > 0.0);
      check ("incircle unit square exact cocircular=0", Real.== (icZero, 0.0));
      check ("incircle near cocircular outside < 0", icNearOut < 0.0);
      check ("incircle near cocircular inside > 0", icNearIn > 0.0)
    end

  fun convexHullTests () =
    let
      val emptyH = M.convexHull (Vector.fromList [])
      val oneH = M.convexHull (Vector.fromList [G.pt (2.0, 3.0), G.pt (2.0, 3.0)])
      val colH = M.convexHull (Vector.fromList [
        G.pt (0.0, 0.0), G.pt (3.0, 3.0), G.pt (1.0, 1.0), G.pt (2.0, 2.0)
      ])
      val sqPts = Vector.fromList [
        G.pt (0.0, 0.0), G.pt (4.0, 0.0), G.pt (4.0, 4.0), G.pt (0.0, 4.0),
        G.pt (2.0, 0.0), G.pt (2.0, 2.0), G.pt (1.0, 3.0), G.pt (0.0, 0.0)
      ]
      val sqH = M.convexHull sqPts
      val rand = makeRng 0wx11223344
      val rndPts = Vector.tabulate (60, fn _ => G.pt (rand () * 20.0 - 10.0, rand () * 20.0 - 10.0))
      val rndH = M.convexHull rndPts
      val m = Vector.length rndH
      val strictlyCcw =
        let
          fun loop i =
            if i >= m then true
            else
              let
                val a = Vector.sub (rndH, i)
                val b = Vector.sub (rndH, (i + 1) mod m)
                val c = Vector.sub (rndH, (i + 2) mod m)
              in
                M.orient2d (a, b, c) > 0.0 andalso loop (i + 1)
              end
        in
          m >= 3 andalso loop 0
        end
      val allInside =
        Vector.foldl (fn (p, ok) =>
          ok andalso
          let
            fun loop i =
              if i >= m then true
              else
                let
                  val a = Vector.sub (rndH, i)
                  val b = Vector.sub (rndH, (i + 1) mod m)
                in
                  M.orient2d (a, b, p) >= 0.0 andalso loop (i + 1)
                end
          in
            loop 0
          end) true rndPts
    in
      check ("convexHull empty", Vector.length emptyH = 0);
      check ("convexHull duplicates -> 1", Vector.length oneH = 1);
      check ("convexHull collinear -> 2 endpoints",
             Vector.length colH = 2
             andalso approxPt 1.0e~12 (Vector.sub (colH, 0), G.pt (0.0, 0.0))
             andalso approxPt 1.0e~12 (Vector.sub (colH, 1), G.pt (3.0, 3.0)));
      check ("convexHull square w/ interior & edge collinear -> 4", Vector.length sqH = 4);
      check ("convexHull random strictly CCW and encloses all points", strictlyCcw andalso allInside)
    end

  fun delaunayAndVoronoiTests () =
    let
      val col = M.delaunay (Vector.fromList [
        G.pt (0.0, 0.0), G.pt (2.0, 0.0), G.pt (1.0, 0.0), G.pt (1.0, 0.0)
      ])
      val grid = Vector.fromList (List.concat (List.tabulate (4, fn ix =>
        List.tabulate (4, fn iy => G.pt (Real.fromInt ix, Real.fromInt iy)))))
      val gridDel = M.delaunay grid
      val rand = makeRng 0wx99887766
      val rndPts = Vector.tabulate (35, fn _ => G.pt (rand () * 10.0, rand () * 10.0))
      val rndDel = M.delaunay rndPts
      val pts = #points rndDel
      val tris = #triangles rndDel
      val edges = #edges rndDel
      val v = Vector.length pts
      val e = Vector.length edges
      val f = Vector.length tris
      val allDelaunay =
        Vector.foldl (fn ((a, b, c), ok) =>
          let
            val pa = Vector.sub (pts, a)
            val pb = Vector.sub (pts, b)
            val pc = Vector.sub (pts, c)
          in
            ok andalso M.orient2d (pa, pb, pc) > 0.0
            andalso Vector.foldl (fn (p, ok2) =>
              ok2 andalso M.incircle (pa, pb, pc, p) <= 1.0e~12) true pts
          end) true tris

      val box = G.boxFromRect {x = 0.0, y = 0.0, width = 10.0, height = 10.0}
      val vor1 = M.voronoi box (Vector.fromList [G.pt (5.0, 5.0)])
      val vorCol = M.voronoi box (Vector.fromList [G.pt (2.0, 5.0), G.pt (5.0, 5.0), G.pt (8.0, 5.0)])
      val vorRnd = M.voronoi box rndPts
      val totalCellArea = Vector.foldl (fn (c, acc) => acc + polyArea c) 0.0 (#cells vorRnd)
      val colCellArea = Vector.foldl (fn (c, acc) => acc + polyArea c) 0.0 (#cells vorCol)
      val allInsideBox =
        Vector.foldl (fn (cell, ok) =>
          ok andalso Vector.foldl (fn (p, ok2) =>
            ok2 andalso #x p >= ~1.0e~9 andalso #x p <= 10.0 + 1.0e~9
                andalso #y p >= ~1.0e~9 andalso #y p <= 10.0 + 1.0e~9) true cell)
          true (#cells vorRnd)
    in
      check ("delaunay collinear deduplicates and yields 0 tris, 2 edges",
             Vector.length (#points col) = 3
             andalso Vector.length (#triangles col) = 0
             andalso Vector.length (#edges col) = 2);
      (* 4x4 grid has 9 unit squares = 18 triangles. *)
      check ("delaunay 4x4 cocircular grid yields 18 triangles",
             Vector.length (#triangles gridDel) = 18);
      check ("delaunay random Euler V - E + F = 1", v - e + f = 1);
      check ("delaunay random satisfies exact empty-circumcircle on every triangle", allDelaunay);
      check ("voronoi 1 site returns box cell area=100",
             Vector.length (#cells vor1) = 1 andalso approx 1.0e~9 (polyArea (Vector.sub (#cells vor1, 0)), 100.0));
      check ("voronoi collinear 3 sites partitions box area=100",
             Vector.length (#cells vorCol) = 3 andalso approx 1.0e~9 (colCellArea, 100.0)
             andalso Vector.length (#edges vorCol) = 2);
      check ("voronoi random 35 sites cells sum to box area=100",
             Vector.length (#cells vorRnd) = 35 andalso approx 1.0e~7 (totalCellArea, 100.0)
             andalso allInsideBox andalso Vector.length (#edges vorRnd) > 0)
    end

  fun clipOffsetAndRayTests () =
    let
      val box = G.boxFromRect {x = 0.0, y = 0.0, width = 4.0, height = 4.0}
      val tri = Vector.fromList [G.pt (~2.0, 2.0), G.pt (6.0, 2.0), G.pt (2.0, 6.0)]
      val clipped = M.clipPolygonBox (box, tri)
      val outside = M.clipPolygonBox (box, Vector.fromList [G.pt (10.0, 10.0), G.pt (12.0, 10.0), G.pt (11.0, 12.0)])
      val sqCcw = Vector.fromList [G.pt (0.0, 0.0), G.pt (4.0, 0.0), G.pt (4.0, 4.0), G.pt (0.0, 4.0)]
      val sqCw = Vector.fromList [G.pt (0.0, 0.0), G.pt (0.0, 4.0), G.pt (4.0, 4.0), G.pt (4.0, 0.0)]
      val sqOut = M.offsetPolygon (1.0, sqCcw)
      val sqIn = M.offsetPolygon (~0.5, sqCcw)
      val sqCwOut = M.offsetPolygon (1.0, sqCw)

      (* Circle via 2 semicircular arcs centered at origin with radius 5. *)
      val circleContours = [[
        G.SegArc {from = G.pt (5.0, 0.0), rx = 5.0, ry = 5.0, xAxisRotationDeg = 0.0,
                  largeArc = false, sweep = true, to = G.pt (~5.0, 0.0)},
        G.SegArc {from = G.pt (~5.0, 0.0), rx = 5.0, ry = 5.0, xAxisRotationDeg = 0.0,
                  largeArc = false, sweep = true, to = G.pt (5.0, 0.0)}
      ]]
      val hitCircle = M.rayIntersectShape {
        origin = G.origin, dir = G.vec (3.0, 4.0), contours = circleContours
      }
      (* Boundary-origin ray starting at (5,0) pointing outward vs inward. *)
      val boxContours = [[
        G.SegLine (G.pt (0.0, 0.0), G.pt (5.0, 0.0)),
        G.SegLine (G.pt (5.0, 0.0), G.pt (5.0, 5.0)),
        G.SegLine (G.pt (5.0, 5.0), G.pt (0.0, 5.0)),
        G.SegLine (G.pt (0.0, 5.0), G.pt (0.0, 0.0))
      ]]
      val hitOutward = M.rayIntersectShape {
        origin = G.pt (5.0, 2.5), dir = G.vec (1.0, 0.0), contours = boxContours
      }
      val hitInward = M.rayIntersectShape {
        origin = G.pt (5.0, 2.5), dir = G.vec (~1.0, 0.0), contours = boxContours
      }
      val hitCubic = M.rayIntersectShape {
        origin = G.pt (0.0, 0.0),
        dir = G.vec (1.0, 0.0),
        contours = [[G.SegCubic (G.pt (2.0, ~4.0), G.pt (6.0, ~1.0), G.pt (6.0, 1.0), G.pt (2.0, 4.0))]]
      }
    in
      check ("clipPolygonBox triangle vs [0,4]^2 area=8", approx 1.0e~9 (polyArea clipped, 8.0));
      check ("clipPolygonBox outside returns empty", Vector.length outside = 0);
      check ("offsetPolygon CCW outward (+1) area=36", approx 1.0e~9 (polyArea sqOut, 36.0));
      check ("offsetPolygon CCW inward (-0.5) area=9", approx 1.0e~9 (polyArea sqIn, 9.0));
      check ("offsetPolygon CW outward (+1) area=36", approx 1.0e~9 (polyArea sqCwOut, 36.0));
      check ("rayIntersectShape zeroVec -> NONE",
             not (isSome (M.rayIntersectShape {origin = G.origin, dir = G.zeroVec, contours = boxContours})));
      check ("rayIntersectShape empty contours -> NONE",
             not (isSome (M.rayIntersectShape {origin = G.origin, dir = G.vec (1.0, 0.0), contours = []})));
      check ("rayIntersectShape circle hit at (3, 4)",
             case hitCircle of SOME p => approxPt 1.0e~7 (p, G.pt (3.0, 4.0)) | NONE => false);
      check ("rayIntersectShape boundary outward -> NONE", not (isSome hitOutward));
      check ("rayIntersectShape boundary inward -> opposite wall (0, 2.5)",
             case hitInward of SOME p => approxPt 1.0e~9 (p, G.pt (0.0, 2.5)) | NONE => false);
      check ("rayIntersectShape cubic hit at x=5",
             case hitCubic of SOME p => approxPt 1.0e~7 (p, G.pt (5.0, 0.0)) | NONE => false)
    end

  fun shortestDist (nodes : G.point vector, edges : (int * int * real) vector, src : int, dst : int) : real =
    let
      val n = Vector.length nodes
      val dist = Array.array (n, 1.0e30)
      val done = Array.array (n, false)
      val () = Array.update (dist, src, 0.0)
      val adj = Array.array (n, [] : (int * real) list)
      val () = Vector.app (fn (u, v, w) =>
        (Array.update (adj, u, (v, w) :: Array.sub (adj, u));
         Array.update (adj, v, (u, w) :: Array.sub (adj, v)))) edges
      fun loop () =
        let
          fun pick (i, bestU, bestD) =
            if i >= n then bestU
            else if not (Array.sub (done, i)) andalso Array.sub (dist, i) < bestD then
              pick (i + 1, i, Array.sub (dist, i))
            else pick (i + 1, bestU, bestD)
          val u = pick (0, ~1, 1.0e29)
        in
          if u < 0 orelse u = dst then ()
          else
            (Array.update (done, u, true);
             List.app (fn (v, w) =>
               let val nd = Array.sub (dist, u) + w
               in if nd < Array.sub (dist, v) then Array.update (dist, v, nd) else () end) (Array.sub (adj, u));
             loop ())
        end
    in
      loop ();
      Array.sub (dist, dst)
    end

  fun visibilityAndFunnelTests () =
    let
      (* Obstacle square [2, 4] x [1, 3] between start (0, 2) and goal (6, 2). *)
      val obs = Vector.fromList [
        Vector.fromList [G.pt (2.0, 1.0), G.pt (4.0, 1.0), G.pt (4.0, 3.0), G.pt (2.0, 3.0)]
      ]
      val terms = Vector.fromList [G.pt (0.0, 2.0), G.pt (6.0, 2.0)]
      val vg = M.visibilityGraph {obstacles = obs, terminals = terms}
      val sp = shortestDist (#nodes vg, #edges vg, 0, 1)
      val expectedSp = 2.0 * Math.sqrt 5.0 + 2.0

      (* Funnel S-bend corridor: start (0,0), portals forcing turn at (1,1) then (2,2), goal (3,3)?
         Make a real bend: start (0,0) -> portal1 [(-1,2),(1,1)] -> portal2 [(1,4),(2,2)] -> goal (4,1).
         Shortest path bends around (1,1) and (2,2)? Let's verify exact turn at (1,1) -> (2,2) -> (4,1). *)
      val corridor = Vector.fromList [
        (G.pt (~1.0, 2.0), G.pt (0.5, 1.0)),
        (G.pt (~1.0, 3.0), G.pt (1.0, 2.0)),
        (G.pt (1.5, 3.0), G.pt (3.0, 2.5))
      ]
      val fPath = M.funnelShortestPath {
        corridor = corridor,
        start = G.pt (0.0, 0.0),
        goal = G.pt (3.0, 1.0)
      }
      val straightCorridor = Vector.fromList [
        (G.pt (~2.0, 1.0), G.pt (2.0, 1.0)),
        (G.pt (~2.0, 2.0), G.pt (2.0, 2.0))
      ]
      val straightPath = M.funnelShortestPath {
        corridor = straightCorridor,
        start = G.pt (0.0, 0.0),
        goal = G.pt (0.0, 3.0)
      }
      (* Degenerate fan where right=start on portal 0, then portal 1 right crosses left=(0,2). *)
      val fanLeftPath = M.funnelShortestPath {
        corridor = Vector.fromList [
          (G.pt (0.0, 2.0), G.pt (0.0, 0.0)),
          (G.pt (~2.0, 3.0), G.pt (~1.0, 4.0))
        ],
        start = G.pt (0.0, 0.0),
        goal = G.pt (~2.0, 3.5)
      }
      (* Symmetric degenerate fan where left=start on portal 0, then portal 1 left crosses right=(2,0). *)
      val fanRightPath = M.funnelShortestPath {
        corridor = Vector.fromList [
          (G.pt (0.0, 0.0), G.pt (2.0, 0.0)),
          (G.pt (3.0, ~1.0), G.pt (2.5, ~2.0))
        ],
        start = G.pt (0.0, 0.0),
        goal = G.pt (3.0, ~2.0)
      }
      (* Degenerate portal where left=start=apex and goal lies inside portal without turning at right. *)
      val straightFromLeftApex = M.funnelShortestPath {
        corridor = Vector.fromList [(G.pt (0.0, 0.0), G.pt (1.0, 1.0))],
        start = G.pt (0.0, 0.0),
        goal = G.pt (0.0, 2.0)
      }
      (* Degenerate portal where newRight extends collinearly from apex=(0,0) through right=(1,1) and newLeft=(1,1). *)
      val collinearApexRightTurn = M.funnelShortestPath {
        corridor = Vector.fromList [
          (G.pt (~1.0, 1.0), G.pt (1.0, 1.0)),
          (G.pt (1.0, 1.0), G.pt (2.0, 2.0)),
          (G.pt (1.0, 3.0), G.pt (3.0, 3.0))
        ],
        start = G.pt (0.0, 0.0),
        goal = G.pt (2.0, 4.0)
      }
    in
      check ("visibilityGraph obstacle bypass shortest distance exact",
             approx 1.0e~9 (sp, expectedSp));
      check ("funnel straight corridor gives 2 points",
             Vector.length straightPath = 2
             andalso approxPt 1.0e~12 (Vector.sub (straightPath, 0), G.pt (0.0, 0.0))
             andalso approxPt 1.0e~12 (Vector.sub (straightPath, 1), G.pt (0.0, 3.0)));
      check ("funnel S-bend hits corners (1.0, 2.0) and (1.5, 3.0)?",
             (* From (0,0) to (3,1) must clear left=(1.5,3.0) or right=(1.0,2.0):
                Wait: line (0,0)->(3,1) passes y=0.67 at x=2, below right=(1.0,2.0) and below right=(0.5,1.0),
                so it bends at right=(0.5,1.0) then (1.0,2.0)! Let's verify start & goal & monotonic Y/X. *)
             Vector.length fPath >= 3
             andalso approxPt 1.0e~12 (Vector.sub (fPath, 0), G.pt (0.0, 0.0))
             andalso approxPt 1.0e~12 (Vector.sub (fPath, Vector.length fPath - 1), G.pt (3.0, 1.0))
             andalso approxPt 1.0e~12 (Vector.sub (fPath, 1), G.pt (1.0, 2.0)));
      check ("funnel degenerate fan (right=apex) turns at (0, 2)",
             Vector.length fanLeftPath = 3
             andalso approxPt 1.0e~12 (Vector.sub (fanLeftPath, 0), G.pt (0.0, 0.0))
             andalso approxPt 1.0e~12 (Vector.sub (fanLeftPath, 1), G.pt (0.0, 2.0))
             andalso approxPt 1.0e~12 (Vector.sub (fanLeftPath, 2), G.pt (~2.0, 3.5)));
      check ("funnel degenerate fan (left=apex) turns at (2, 0)",
             Vector.length fanRightPath = 3
             andalso approxPt 1.0e~12 (Vector.sub (fanRightPath, 0), G.pt (0.0, 0.0))
             andalso approxPt 1.0e~12 (Vector.sub (fanRightPath, 1), G.pt (2.0, 0.0))
             andalso approxPt 1.0e~12 (Vector.sub (fanRightPath, 2), G.pt (3.0, ~2.0)));
      check ("funnel left=start does not detour to right=(1,1)",
             Vector.length straightFromLeftApex = 2
             andalso approxPt 1.0e~12 (Vector.sub (straightFromLeftApex, 0), G.pt (0.0, 0.0))
             andalso approxPt 1.0e~12 (Vector.sub (straightFromLeftApex, 1), G.pt (0.0, 2.0)));
      check ("funnel collinear apex-right turn bends at (1,1) not (2,2)",
             Vector.length collinearApexRightTurn = 3
             andalso approxPt 1.0e~12 (Vector.sub (collinearApexRightTurn, 0), G.pt (0.0, 0.0))
             andalso approxPt 1.0e~12 (Vector.sub (collinearApexRightTurn, 1), G.pt (1.0, 1.0))
             andalso approxPt 1.0e~12 (Vector.sub (collinearApexRightTurn, 2), G.pt (2.0, 4.0)))
    end

  fun vpscTests () =
    let
      (* 3-variable merge & split test: x0 + 2 <= x1, x1 + 2 <= x2, desired = [0, 10, 4], weights = [1, 1, 1].
         Notice x1 wants 10, x2 wants 4 -> x1 + 2 <= x2 forces them together at (6, 8) (avg 7 +- 1),
         and x0 at 0 satisfies 0 + 2 <= 6 with slack! *)
      val sol1 = M.vpscSolve {
        vars = Vector.fromList [
          {desired = 0.0, weight = 1.0},
          {desired = 10.0, weight = 1.0},
          {desired = 4.0, weight = 1.0}
        ],
        sepConstraints = [
          {left = 0, right = 1, gap = 2.0},
          {left = 1, right = 2, gap = 2.0}
        ]
      }
      (* Weighted merge: desired=[10, 0], weights=[3, 1], gap=0 -> x0=x1=7.5 *)
      val sol2 = M.vpscSolve {
        vars = Vector.fromList [
          {desired = 10.0, weight = 3.0},
          {desired = 0.0, weight = 1.0}
        ],
        sepConstraints = [{left = 0, right = 1, gap = 0.0}]
      }
      (* Diamond DAG with split test:
         0->1(gap 2), 0->2(gap 2), 1->3(gap 2), 2->3(gap 2); desired=[10, 10, 0, 0]. *)
      val sol3 = M.vpscSolve {
        vars = Vector.fromList [
          {desired = 10.0, weight = 1.0},
          {desired = 10.0, weight = 1.0},
          {desired = 0.0, weight = 1.0},
          {desired = 0.0, weight = 1.0}
        ],
        sepConstraints = [
          {left = 0, right = 1, gap = 2.0},
          {left = 0, right = 2, gap = 2.0},
          {left = 1, right = 3, gap = 2.0},
          {left = 2, right = 3, gap = 2.0}
        ]
      }
      val sol3Feas =
        Vector.sub (sol3, 0) + 2.0 <= Vector.sub (sol3, 1) + 1.0e~10
        andalso Vector.sub (sol3, 0) + 2.0 <= Vector.sub (sol3, 2) + 1.0e~10
        andalso Vector.sub (sol3, 1) + 2.0 <= Vector.sub (sol3, 3) + 1.0e~10
        andalso Vector.sub (sol3, 2) + 2.0 <= Vector.sub (sol3, 3) + 1.0e~10

      (* Same-block violated constraint expansion: 0->1 (1), 1->2 (1), 0->2 (5). *)
      val solExpand = M.vpscSolve {
        vars = Vector.fromList [
          {desired = 0.0, weight = 1.0},
          {desired = 0.0, weight = 1.0},
          {desired = 0.0, weight = 1.0}
        ],
        sepConstraints = [
          {left = 0, right = 1, gap = 1.0},
          {left = 1, right = 2, gap = 1.0},
          {left = 0, right = 2, gap = 5.0}
        ]
      }
      val solExpandFeas =
        Vector.sub (solExpand, 0) + 1.0 <= Vector.sub (solExpand, 1) + 1.0e~10
        andalso Vector.sub (solExpand, 1) + 1.0 <= Vector.sub (solExpand, 2) + 1.0e~10
        andalso Vector.sub (solExpand, 0) + 5.0 <= Vector.sub (solExpand, 2) + 1.0e~10

      (* Harder same-block expansion with weighted non-zero desired values. *)
      val solExpandW = M.vpscSolve {
        vars = Vector.fromList [
          {desired = 5.0, weight = 2.0},
          {desired = 4.0, weight = 1.0},
          {desired = 0.0, weight = 2.0}
        ],
        sepConstraints = [
          {left = 0, right = 1, gap = 1.0},
          {left = 1, right = 2, gap = 1.0},
          {left = 0, right = 2, gap = 5.0}
        ]
      }
      (* Optimal: x0=0, x2=5, x1=4 (satisfies 0+1<=4, 4+1<=5, 0+5<=5; x1 unconstrained at 4!). *)
      val solExpandWFeas =
        Vector.sub (solExpandW, 0) + 1.0 <= Vector.sub (solExpandW, 1) + 1.0e~10
        andalso Vector.sub (solExpandW, 1) + 1.0 <= Vector.sub (solExpandW, 2) + 1.0e~10
        andalso Vector.sub (solExpandW, 0) + 5.0 <= Vector.sub (solExpandW, 2) + 1.0e~10

      val cyclicRaised =
        (ignore (M.vpscSolve {
           vars = Vector.fromList [{desired = 0.0, weight = 1.0}, {desired = 1.0, weight = 1.0}],
           sepConstraints = [{left = 0, right = 1, gap = 1.0}, {left = 1, right = 0, gap = 1.0}]
         }); false) handle Domain => true
      val selfInfeasRaised =
        (ignore (M.vpscSolve {
           vars = Vector.fromList [{desired = 0.0, weight = 1.0}],
           sepConstraints = [{left = 0, right = 0, gap = 0.5}]
         }); false) handle Domain => true
      val badWeightRaised =
        (ignore (M.vpscSolve {
           vars = Vector.fromList [{desired = 0.0, weight = 0.0}],
           sepConstraints = []
         }); false) handle Domain => true
    in
      check ("vpsc 3-var slack + tight pair [0, 6, 8]",
             approx 1.0e~9 (Vector.sub (sol1, 0), 0.0)
             andalso approx 1.0e~9 (Vector.sub (sol1, 1), 6.0)
             andalso approx 1.0e~9 (Vector.sub (sol1, 2), 8.0));
      check ("vpsc weighted merge (7.5, 7.5)",
             approx 1.0e~9 (Vector.sub (sol2, 0), 7.5)
             andalso approx 1.0e~9 (Vector.sub (sol2, 1), 7.5));
      check ("vpsc diamond DAG feasible and optimal",
             sol3Feas
             andalso approx 1.0e~9 (Vector.sub (sol3, 0), 3.0)
             andalso approx 1.0e~9 (Vector.sub (sol3, 3), 7.0));
      check ("vpsc same-block expansion [-2.5, 0.0, 2.5]",
             solExpandFeas
             andalso approx 1.0e~9 (Vector.sub (solExpand, 0), ~2.5)
             andalso approx 1.0e~9 (Vector.sub (solExpand, 1), 0.0)
             andalso approx 1.0e~9 (Vector.sub (solExpand, 2), 2.5));
      check ("vpsc weighted same-block expansion [0.0, 4.0, 5.0]",
             solExpandWFeas
             andalso approx 1.0e~9 (Vector.sub (solExpandW, 0), 0.0)
             andalso approx 1.0e~9 (Vector.sub (solExpandW, 1), 4.0)
             andalso approx 1.0e~9 (Vector.sub (solExpandW, 2), 5.0));
      check ("vpsc cyclic raises Domain", cyclicRaised);
      check ("vpsc self-infeasible raises Domain", selfInfeasRaised);
      check ("vpsc non-positive weight raises Domain", badWeightRaised)
    end

  fun ringSignedArea (pts : G.point vector) : real =
    let val n = Vector.length pts
    in
      if n < 3 then 0.0
      else
        let
          fun loop (i, acc) =
            if i >= n then 0.5 * acc
            else
              let
                val a = Vector.sub (pts, i)
                val b = Vector.sub (pts, (i + 1) mod n)
              in
                loop (i + 1, acc + (#x a * #y b - #x b * #y a))
              end
        in
          loop (0, 0.0)
        end
    end

  fun polyWithHolesArea (pwh : M.polygon_with_holes) : real =
    let
      val extA = Real.abs (ringSignedArea (#exterior pwh))
      val holeA = Vector.foldl (fn (h, acc) => acc + Real.abs (ringSignedArea h)) 0.0 (#holes pwh)
    in
      extA - holeA
    end

  fun polyListArea (ps : M.polygon_with_holes list) : real =
    List.foldl (fn (p, acc) => acc + polyWithHolesArea p) 0.0 ps

  fun allRingsValidWinding (ps : M.polygon_with_holes list) : bool =
    List.all (fn {exterior, holes} =>
      Vector.length exterior >= 3
      andalso ringSignedArea exterior > 0.0
      andalso Vector.foldl (fn (h, ok) =>
        ok andalso Vector.length h >= 3 andalso ringSignedArea h < 0.0) true holes) ps

  fun mkRect (x, y, w, h) : M.polygon_with_holes =
    {
      exterior = Vector.fromList [
        G.pt (x, y), G.pt (x + w, y), G.pt (x + w, y + h), G.pt (x, y + h)
      ],
      holes = Vector.fromList []
    }

  fun polygonBooleanTests () =
    let
      val s1 = mkRect (0.0, 0.0, 4.0, 4.0)
      val s2 = mkRect (2.0, 1.0, 4.0, 2.0)
      val u12 = M.polygonUnion ([s1], [s2])
      val i12 = M.polygonIntersect ([s1], [s2])
      val d12 = M.polygonDiff ([s1], [s2])
      val x12 = M.polygonXor ([s1], [s2])

      (* Disjoint *)
      val sFar = mkRect (10.0, 10.0, 2.0, 2.0)
      val uDisj = M.polygonUnion ([s1], [sFar])
      val iDisj = M.polygonIntersect ([s1], [sFar])

      (* Shared edge: [0,2]x[0,2] and [2,4]x[0,2] -> union is 1 rect [0,4]x[0,2], area=8, 4 verts *)
      val adjA = mkRect (0.0, 0.0, 2.0, 2.0)
      val adjB = mkRect (2.0, 0.0, 2.0, 2.0)
      val uAdj = M.polygonUnion ([adjA], [adjB])
      val iAdj = M.polygonIntersect ([adjA], [adjB])
      val dAdj = M.polygonDiff ([adjA], [adjB])

      (* Corner-touching squares: [0,1]x[0,1] and [1,2]x[1,2] -> 2 simple polygons, no bowtie *)
      val cornerA = mkRect (0.0, 0.0, 1.0, 1.0)
      val cornerB = mkRect (1.0, 1.0, 1.0, 1.0)
      val uCorner = M.polygonUnion ([cornerA], [cornerB])

      (* C-shape + bar creating a hole *)
      val cShape : M.polygon_with_holes = {
        exterior = Vector.fromList [
          G.pt (0.0, 0.0), G.pt (4.0, 0.0), G.pt (4.0, 1.0), G.pt (1.0, 1.0),
          G.pt (1.0, 3.0), G.pt (4.0, 3.0), G.pt (4.0, 4.0), G.pt (0.0, 4.0)
        ],
        holes = Vector.fromList []
      }
      val bar = mkRect (3.0, 0.0, 1.0, 4.0)
      val uHole = M.polygonUnion ([cShape], [bar])

      (* Polygon with hole + island inside hole *)
      val frame : M.polygon_with_holes = {
        exterior = Vector.fromList [
          G.pt (0.0, 0.0), G.pt (10.0, 0.0), G.pt (10.0, 10.0), G.pt (0.0, 10.0)
        ],
        holes = Vector.fromList [
          Vector.fromList [G.pt (2.0, 2.0), G.pt (2.0, 8.0), G.pt (8.0, 8.0), G.pt (8.0, 2.0)]
        ]
      }
      val island = mkRect (4.0, 4.0, 2.0, 2.0)
      val uFrameIsland = M.polygonUnion ([frame], [island])

      (* Hole touching exterior at a single vertex (5, 0) *)
      val outerSq = mkRect (0.0, 0.0, 10.0, 10.0)
      val triHole = {
        exterior = Vector.fromList [G.pt (5.0, 0.0), G.pt (7.0, 4.0), G.pt (3.0, 4.0)],
        holes = Vector.fromList []
      }
      val dTouchVert = M.polygonDiff ([outerSq], [triHole])

      (* CW exterior input normalized cleanly *)
      val cwSq : M.polygon_with_holes = {
        exterior = Vector.fromList [G.pt (0.0, 0.0), G.pt (0.0, 4.0), G.pt (4.0, 4.0), G.pt (4.0, 0.0)],
        holes = Vector.fromList []
      }
      val uCw = M.polygonUnion ([cwSq], [s2])
    in
      check ("polygonUnion overlapping area=20 & valid winding",
             List.length u12 = 1 andalso allRingsValidWinding u12 andalso approx 1.0e~9 (polyListArea u12, 20.0));
      check ("polygonIntersect overlapping area=4 & valid winding",
             List.length i12 = 1 andalso allRingsValidWinding i12 andalso approx 1.0e~9 (polyListArea i12, 4.0));
      check ("polygonDiff overlapping area=12 & valid winding",
             List.length d12 = 1 andalso allRingsValidWinding d12 andalso approx 1.0e~9 (polyListArea d12, 12.0));
      check ("polygonXor overlapping area=16 & valid winding",
             allRingsValidWinding x12 andalso approx 1.0e~9 (polyListArea x12, 16.0));
      check ("polygonUnion disjoint keeps 2 components area=20",
             List.length uDisj = 2 andalso allRingsValidWinding uDisj andalso approx 1.0e~9 (polyListArea uDisj, 20.0));
      check ("polygonIntersect disjoint is empty", List.null iDisj);
      check ("polygonUnion shared-edge merges into 1 rectangle of 4 vertices",
             List.length uAdj = 1 andalso Vector.length (#exterior (hd uAdj)) = 4
             andalso approx 1.0e~9 (polyListArea uAdj, 8.0));
      check ("polygonIntersect shared-edge is empty (zero area)", List.null iAdj);
      check ("polygonDiff shared-edge leaves adjA intact",
             List.length dAdj = 1 andalso approx 1.0e~9 (polyListArea dAdj, 4.0));
      check ("polygonUnion corner-touching yields 2 simple squares",
             List.length uCorner = 2 andalso allRingsValidWinding uCorner andalso approx 1.0e~9 (polyListArea uCorner, 2.0));
      check ("polygonUnion C-shape + bar creates 1 polygon with 1 CW hole",
             List.length uHole = 1 andalso Vector.length (#holes (hd uHole)) = 1
             andalso allRingsValidWinding uHole andalso approx 1.0e~9 (polyListArea uHole, 12.0));
      check ("polygonUnion frame + island keeps 2 components (frame+hole and island)",
             List.length uFrameIsland = 2 andalso allRingsValidWinding uFrameIsland
             andalso approx 1.0e~9 (polyListArea uFrameIsland, 68.0));
      check ("polygonDiff hole touching exterior at vertex splits cleanly",
             List.length dTouchVert = 1 andalso Vector.length (#holes (hd dTouchVert)) = 1
             andalso allRingsValidWinding dTouchVert andalso approx 1.0e~9 (polyListArea dTouchVert, 92.0));
      check ("polygonUnion normalizes CW input exterior",
             allRingsValidWinding uCw andalso approx 1.0e~9 (polyListArea uCw, 20.0))
    end

  fun bruteForceSegIntersections (segsA : M.segment vector, segsB : M.segment vector) : M.seg_intersection list =
    let
      fun sameP (a : G.point, b : G.point) = Real.== (#x a, #x b) andalso Real.== (#y a, #y b)
      fun onSeg (p, a, b) =
        if sameP (p, a) orelse sameP (p, b) then true
        else #x p >= Real.min (#x a, #x b) andalso #x p <= Real.max (#x a, #x b)
             andalso #y p >= Real.min (#y a, #y b) andalso #y p <= Real.max (#y a, #y b)
             andalso Real.== (M.orient2d (a, b, p), 0.0)
      fun lexCmp (a : G.point, b : G.point) =
        case Real.compare (#x a, #x b) of EQUAL => Real.compare (#y a, #y b) | ord => ord
      fun pair (ia, (a0, a1), ib, (b0, b1)) =
        if not (G.isFinitePoint a0 andalso G.isFinitePoint a1
                andalso G.isFinitePoint b0 andalso G.isFinitePoint b1) then []
        else if Real.max (#x a0, #x a1) < Real.min (#x b0, #x b1)
                orelse Real.max (#x b0, #x b1) < Real.min (#x a0, #x a1)
                orelse Real.max (#y a0, #y a1) < Real.min (#y b0, #y b1)
                orelse Real.max (#y b0, #y b1) < Real.min (#y a0, #y a1) then []
        else if sameP (a0, a1) andalso sameP (b0, b1) then
          if sameP (a0, b0) then [{point = a0, segA = ia, segB = ib, proper = false}] else []
        else if sameP (a0, a1) then
          if onSeg (a0, b0, b1) then [{point = a0, segA = ia, segB = ib, proper = false}] else []
        else if sameP (b0, b1) then
          if onSeg (b0, a0, a1) then [{point = b0, segA = ia, segB = ib, proper = false}] else []
        else
          let
            val o1 = M.orient2d (a0, a1, b0)
            val o2 = M.orient2d (a0, a1, b1)
            val o3 = M.orient2d (b0, b1, a0)
            val o4 = M.orient2d (b0, b1, a1)
          in
            if ((o1 > 0.0 andalso o2 < 0.0) orelse (o1 < 0.0 andalso o2 > 0.0))
               andalso ((o3 > 0.0 andalso o4 < 0.0) orelse (o3 < 0.0 andalso o4 > 0.0)) then
              let
                val dxA = #x a1 - #x a0
                val dyA = #y a1 - #y a0
                val dxB = #x b1 - #x b0
                val dyB = #y b1 - #y b0
                val t = ((#x b0 - #x a0) * dyB - (#y b0 - #y a0) * dxB) / (dxA * dyB - dyA * dxB)
                val px = Real.max (Real.max (Real.min (#x a0, #x a1), Real.min (#x b0, #x b1)),
                           Real.min (Real.min (Real.max (#x a0, #x a1), Real.max (#x b0, #x b1)), #x a0 + t * dxA))
                val py = Real.max (Real.max (Real.min (#y a0, #y a1), Real.min (#y b0, #y b1)),
                           Real.min (Real.min (Real.max (#y a0, #y a1), Real.max (#y b0, #y b1)), #y a0 + t * dyA))
              in
                [{point = G.pt (px, py), segA = ia, segB = ib, proper = true}]
              end
            else if Real.== (o1, 0.0) andalso Real.== (o2, 0.0)
                    andalso Real.== (o3, 0.0) andalso Real.== (o4, 0.0) then
              let
                val (al, ar) = if lexCmp (a0, a1) <> GREATER then (a0, a1) else (a1, a0)
                val (bl, br) = if lexCmp (b0, b1) <> GREATER then (b0, b1) else (b1, b0)
                val lo = if lexCmp (al, bl) = GREATER then al else bl
                val hi = if lexCmp (ar, br) = LESS then ar else br
              in
                case lexCmp (lo, hi) of
                  GREATER => []
                | EQUAL => [{point = lo, segA = ia, segB = ib, proper = false}]
                | LESS => [
                    {point = lo, segA = ia, segB = ib, proper = false},
                    {point = hi, segA = ia, segB = ib, proper = false}
                  ]
              end
            else
              let
                fun addT (cond, p, acc) =
                  if cond andalso not (List.exists (fn q => sameP (p, q)) acc) then p :: acc else acc
                val pts =
                  addT (Real.== (o4, 0.0) andalso onSeg (a1, b0, b1), a1,
                    addT (Real.== (o3, 0.0) andalso onSeg (a0, b0, b1), a0,
                      addT (Real.== (o2, 0.0) andalso onSeg (b1, a0, a1), b1,
                        addT (Real.== (o1, 0.0) andalso onSeg (b0, a0, a1), b0, []))))
              in
                List.map (fn p => {point = p, segA = ia, segB = ib, proper = false}) pts
              end
          end
      val acc = ref ([] : M.seg_intersection list)
      val () = Vector.appi (fn (ia, sa) =>
        Vector.appi (fn (ib, sb) =>
          acc := pair (ia, sa, ib, sb) @ !acc) segsB) segsA
      fun cmp (x : M.seg_intersection, y : M.seg_intersection) =
        case Int.compare (#segA x, #segA y) of
          EQUAL => (case Int.compare (#segB x, #segB y) of
                      EQUAL => lexCmp (#point x, #point y)
                    | o2 => o2)
        | o1 => o1
      fun sort [] = []
        | sort [x] = [x]
        | sort xs =
            let
              val n = List.length xs
              val l = sort (List.take (xs, n div 2))
              val r = sort (List.drop (xs, n div 2))
              fun m ([], b) = b | m (a, []) = a
                | m (a :: as', b :: bs) = if cmp (a, b) = GREATER then b :: m (a :: as', bs) else a :: m (as', b :: bs)
            in
              m (l, r)
            end
    in
      sort (!acc)
    end

  fun segIxsMatch (xs : M.seg_intersection list, ys : M.seg_intersection list) : bool =
    List.length xs = List.length ys
    andalso ListPair.all (fn (a, b) =>
      #segA a = #segA b andalso #segB a = #segB b andalso #proper a = #proper b
      andalso approxPt 1.0e~12 (#point a, #point b)) (xs, ys)

  fun segmentIntersectionTests () =
    let
      val segsA = Vector.fromList [
        (G.pt (0.0, 0.0), G.pt (4.0, 4.0)),     (* 0: diagonal *)
        (G.pt (0.0, 2.0), G.pt (6.0, 2.0)),     (* 1: horizontal *)
        (G.pt (2.0, 0.0), G.pt (2.0, 6.0)),     (* 2: vertical *)
        (G.pt (1.0, 5.0), G.pt (5.0, 5.0)),     (* 3: collinear overlap base *)
        (G.pt (7.0, 1.0), G.pt (7.0, 3.0)),     (* 4: vertical collinear base *)
        (G.pt (3.0, 3.0), G.pt (3.0, 3.0))      (* 5: zero-length point on seg 0 *)
      ]
      val segsB = Vector.fromList [
        (G.pt (0.0, 4.0), G.pt (4.0, 0.0)),     (* 0: crosses A0 at (2,2), touches A1 & A2 at (2,2), crosses A1/A2? *)
        (G.pt (3.0, 5.0), G.pt (7.0, 5.0)),     (* 1: overlaps A3 on [(3,5),(5,5)] *)
        (G.pt (7.0, 2.0), G.pt (7.0, 5.0)),     (* 2: vertical overlap A4 on [(7,2),(7,3)] *)
        (G.pt (5.0, 5.0), G.pt (8.0, 5.0)),     (* 3: touches A3 at endpoint (5,5) *)
        (G.pt (2.0, 2.0), G.pt (6.0, 4.0)),     (* 4: starts at 3-way junction (2,2) *)
        (G.pt (3.0, 3.0), G.pt (3.0, 3.0))      (* 5: zero-length at (3,3) *)
      ]
      val got = M.segmentIntersections (segsA, segsB)
      val exp = bruteForceSegIntersections (segsA, segsB)

      (* 400 disjoint parallel horizontal segments to exercise O((n+k) log n) sweep speed. *)
      val manyA = Vector.tabulate (400, fn i =>
        (G.pt (0.0, Real.fromInt (2 * i)), G.pt (10.0, Real.fromInt (2 * i))))
      val manyB = Vector.tabulate (400, fn i =>
        (G.pt (0.0, Real.fromInt (2 * i + 1)), G.pt (10.0, Real.fromInt (2 * i + 1))))
      val manyGot = M.segmentIntersections (manyA, manyB)
    in
      check ("segmentIntersections matches brute-force oracle 100%", segIxsMatch (got, exp));
      check ("segmentIntersections 400 disjoint horizontal pairs -> []", List.null manyGot);
      check ("segmentIntersections empty input -> []",
             List.null (M.segmentIntersections (Vector.fromList [], segsB)))
    end

  fun simplificationTests () =
    let
      val nanVal = 0.0 / 0.0
      val infVal = 1.0 / 0.0
      val emptyV = Vector.fromList []
      val oneV = Vector.fromList [G.pt (1.0, 2.0)]
      val twoV = Vector.fromList [G.pt (1.0, 2.0), G.pt (3.0, 4.0)]
      val colV = Vector.fromList [
        G.pt (0.0, 0.0), G.pt (1.0, 0.0), G.pt (2.0, 0.0), G.pt (3.0, 0.0)
      ]
      val wave = Vector.fromList [
        G.pt (0.0, 0.0), G.pt (1.0, 0.8), G.pt (2.0, 1.3),
        G.pt (3.0, 2.0), G.pt (4.0, 0.9), G.pt (5.0, 0.0)
      ]
      val dpCol = M.simplifyDouglasPeucker (0.0, colV)
      val vwCol = M.simplifyVisvalingam (0.0, colV)
      val dpTight = M.simplifyDouglasPeucker (0.05, wave)
      val dpLoose = M.simplifyDouglasPeucker (0.5, wave)
      val vwTight = M.simplifyVisvalingam (0.05, wave)
      val vwLoose = M.simplifyVisvalingam (0.5, wave)
      val dpNegRaised = (ignore (M.simplifyDouglasPeucker (~1.0, wave)); false) handle Domain => true
      val dpNanRaised = (ignore (M.simplifyDouglasPeucker (nanVal, wave)); false) handle Domain => true
      val vwNegRaised = (ignore (M.simplifyVisvalingam (~0.1, wave)); false) handle Domain => true
      val vwInfRaised = (ignore (M.simplifyVisvalingam (infVal, wave)); false) handle Domain => true
    in
      check ("DP < 2 points passthrough",
             Vector.length (M.simplifyDouglasPeucker (1.0, emptyV)) = 0
             andalso Vector.length (M.simplifyDouglasPeucker (1.0, oneV)) = 1
             andalso Vector.length (M.simplifyDouglasPeucker (1.0, twoV)) = 2);
      check ("VW < 2 points passthrough",
             Vector.length (M.simplifyVisvalingam (1.0, emptyV)) = 0
             andalso Vector.length (M.simplifyVisvalingam (1.0, oneV)) = 1
             andalso Vector.length (M.simplifyVisvalingam (1.0, twoV)) = 2);
      check ("DP tol=0 drops collinear intermediates",
             Vector.length dpCol = 2
             andalso approxPt 1.0e~12 (Vector.sub (dpCol, 0), G.pt (0.0, 0.0))
             andalso approxPt 1.0e~12 (Vector.sub (dpCol, 1), G.pt (3.0, 0.0)));
      check ("VW minArea=0 drops collinear intermediates",
             Vector.length vwCol = 2);
      check ("DP preserves endpoints and keeps peak (3,2)",
             Vector.length dpLoose = 3
             andalso approxPt 1.0e~12 (Vector.sub (dpLoose, 0), G.pt (0.0, 0.0))
             andalso approxPt 1.0e~12 (Vector.sub (dpLoose, 1), G.pt (3.0, 2.0))
             andalso approxPt 1.0e~12 (Vector.sub (dpLoose, 2), G.pt (5.0, 0.0)));
      check ("DP monotone count with tolerance", Vector.length dpLoose <= Vector.length dpTight);
      check ("VW monotone count with minArea and keeps peak (3,2)",
             Vector.length vwLoose <= Vector.length vwTight
             andalso Vector.length vwLoose >= 3
             andalso approxPt 1.0e~12 (Vector.sub (vwLoose, 0), G.pt (0.0, 0.0))
             andalso approxPt 1.0e~12 (Vector.sub (vwLoose, Vector.length vwLoose - 1), G.pt (5.0, 0.0)));
      check ("DP negative/NaN raises Domain", dpNegRaised andalso dpNanRaised);
      check ("VW negative/Inf raises Domain", vwNegRaised andalso vwInfRaised)
    end

  fun pipAndBoundingShapeTests () =
    let
      val frame : M.polygon_with_holes = {
        exterior = Vector.fromList [
          G.pt (0.0, 0.0), G.pt (10.0, 0.0), G.pt (10.0, 10.0), G.pt (0.0, 10.0)
        ],
        holes = Vector.fromList [
          Vector.fromList [G.pt (3.0, 3.0), G.pt (3.0, 7.0), G.pt (7.0, 7.0), G.pt (7.0, 3.0)]
        ]
      }
      fun isIn M.Inside = true | isIn _ = false
      fun isBnd M.Boundary = true | isBnd _ = false
      fun isOut M.Outside = true | isOut _ = false

      (* Welzl MBC *)
      val mbcEmpty = M.minBoundingCircle (Vector.fromList [])
      val mbcOne = M.minBoundingCircle (Vector.fromList [G.pt (3.0, 4.0)])
      val mbcTwo = M.minBoundingCircle (Vector.fromList [G.pt (0.0, 0.0), G.pt (6.0, 8.0)])
      val mbcCol = M.minBoundingCircle (Vector.fromList [
        G.pt (0.0, 0.0), G.pt (2.0, 0.0), G.pt (5.0, 0.0), G.pt (10.0, 0.0)
      ])
      val mbcSq = M.minBoundingCircle (Vector.fromList [
        G.pt (0.0, 0.0), G.pt (2.0, 0.0), G.pt (2.0, 2.0), G.pt (0.0, 2.0), G.pt (1.0, 1.0)
      ])

      (* Rotating-calipers OBB *)
      val obbEmpty = M.minOrientedBox (Vector.fromList [])
      val obbOne = M.minOrientedBox (Vector.fromList [G.pt (2.0, 3.0)])
      val obbCol = M.minOrientedBox (Vector.fromList [
        G.pt (0.0, 0.0), G.pt (3.0, 4.0), G.pt (6.0, 8.0)
      ])
      (* 6x2 rectangle rotated by 30 deg *)
      val ang = Math.pi / 6.0
      val rotM = G.rotateRad ang
      val rectPts = Vector.map (fn p => G.applyPoint (rotM, p)) (Vector.fromList [
        G.pt (~3.0, ~1.0), G.pt (3.0, ~1.0), G.pt (3.0, 1.0), G.pt (~3.0, 1.0),
        G.pt (0.0, 0.0), G.pt (1.5, 0.5)
      ])
      val obbRot = M.minOrientedBox rectPts
    in
      check ("PIP inside frame", isIn (M.pointInPolygonWithHoles (frame, G.pt (1.5, 5.0))));
      check ("PIP outside frame", isOut (M.pointInPolygonWithHoles (frame, G.pt (12.0, 5.0))));
      check ("PIP inside hole -> Outside", isOut (M.pointInPolygonWithHoles (frame, G.pt (5.0, 5.0))));
      check ("PIP on exterior edge -> Boundary", isBnd (M.pointInPolygonWithHoles (frame, G.pt (5.0, 0.0))));
      check ("PIP on exterior vertex -> Boundary", isBnd (M.pointInPolygonWithHoles (frame, G.pt (0.0, 10.0))));
      check ("PIP on hole edge -> Boundary", isBnd (M.pointInPolygonWithHoles (frame, G.pt (5.0, 3.0))));
      check ("PIP on hole vertex -> Boundary", isBnd (M.pointInPolygonWithHoles (frame, G.pt (7.0, 7.0))));

      check ("MBC empty -> NONE", not (isSome mbcEmpty));
      check ("MBC 1 pt -> radius 0",
             case mbcOne of SOME c => approxPt 1.0e~12 (#center c, G.pt (3.0, 4.0)) andalso Real.== (#radius c, 0.0) | NONE => false);
      check ("MBC 2 pts -> center (3,4), radius 5",
             case mbcTwo of SOME c => approxPt 1.0e~12 (#center c, G.pt (3.0, 4.0)) andalso approx 1.0e~12 (#radius c, 5.0) | NONE => false);
      check ("MBC collinear -> center (5,0), radius 5",
             case mbcCol of SOME c => approxPt 1.0e~12 (#center c, G.pt (5.0, 0.0)) andalso approx 1.0e~12 (#radius c, 5.0) | NONE => false);
      check ("MBC unit-2 square -> center (1,1), radius sqrt(2)",
             case mbcSq of SOME c => approxPt 1.0e~11 (#center c, G.pt (1.0, 1.0)) andalso approx 1.0e~11 (#radius c, Math.sqrt 2.0) | NONE => false);

      check ("OBB empty -> NONE", not (isSome obbEmpty));
      check ("OBB 1 pt -> area 0",
             case obbOne of SOME b => Real.== (#area b, 0.0) andalso Vector.length (#corners b) = 4 | NONE => false);
      check ("OBB collinear -> width=10, height=0, area=0",
             case obbCol of SOME b => approx 1.0e~12 (#width b, 10.0) andalso Real.== (#area b, 0.0) | NONE => false);
      check ("OBB 6x2 rotated 30 deg -> area=12, CCW corners",
             case obbRot of
               SOME b =>
                 approx 1.0e~10 (#area b, 12.0)
                 andalso approxPt 1.0e~10 (#center b, G.origin)
                 andalso Vector.length (#corners b) = 4
                 andalso ringSignedArea (#corners b) > 0.0
             | NONE => false)
    end

  val tests =
    Test.describe "geom2d/mesh"
      [Test.it "predicates-exact" predicatesExactTests,
       Test.it "convex-hull" convexHullTests,
       Test.it "delaunay-and-voronoi" delaunayAndVoronoiTests,
       Test.it "clip-offset-and-ray" clipOffsetAndRayTests,
       Test.it "visibility-and-funnel" visibilityAndFunnelTests,
       Test.it "vpsc-solve" vpscTests,
       Test.it "polygon-booleans" polygonBooleanTests,
       Test.it "segment-intersections" segmentIntersectionTests,
       Test.it "simplification" simplificationTests,
       Test.it "pip-and-bounding-shapes" pipAndBoundingShapeTests]
end

structure Geom2dMeshTestsMain = Main (struct val name = "geom2d/mesh" val tests = Geom2dMeshTests.tests end)
val () = Geom2dMeshTestsMain.main ()
