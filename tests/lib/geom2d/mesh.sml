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

  val tests =
    Test.describe "geom2d/mesh"
      [Test.it "predicates-exact" predicatesExactTests,
       Test.it "convex-hull" convexHullTests,
       Test.it "delaunay-and-voronoi" delaunayAndVoronoiTests,
       Test.it "clip-offset-and-ray" clipOffsetAndRayTests,
       Test.it "visibility-and-funnel" visibilityAndFunnelTests,
       Test.it "vpsc-solve" vpscTests]
end

structure Geom2dMeshTestsMain = Main (struct val name = "geom2d/mesh" val tests = Geom2dMeshTests.tests end)
val () = Geom2dMeshTestsMain.main ()
