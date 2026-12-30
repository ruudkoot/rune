(* libraries: test/unit *)
(* Unit and invariant tests for Geom2dFemMesh (NAG Mark 31.1 D06):
   discretizeBoundary (d06ba), constrainedDelaunay (d06aa/ab),
   refineRuppert (d06ab), advancingFront (d06ac), smoothMesh (d06ca),
   adaptMetric, femSparsityPattern (d06cb), joinMeshes/transformMesh (d06db),
   meshQuality, error diagnostics, and 16 MiB fixed-heap bomb bounds. *)
structure Geom2dFemMeshTests =
struct
  val check = Expect.that
  structure G = Geom2d
  structure M = Geom2dMesh
  structure F = Geom2dFemMesh
  structure E = Geom2dError

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun distSq (a : G.point, b : G.point) : real =
    let val dx = #x b - #x a val dy = #y b - #y a
    in dx * dx + dy * dy end

  (* Check that every segment (u, v) of `pslg` is represented as an edge (or
     collinear chain of boundary edges) in `mesh`. *)
  fun allSegmentsRecoveredExact (pslg : F.pslg, mesh : F.fem_mesh) : bool =
    let
      val pPts = #points pslg
      val pSegs = #segments pslg
      val mPts = #points mesh
      val mTris = #triangles mesh
      val nt = Vector.length mTris
      fun same (a, b) = Real.abs (#x a - #x b) <= 1.0e~11 andalso Real.abs (#y a - #y b) <= 1.0e~11
      fun hasEdge (pa, pb) =
        let
          fun scan t =
            if t >= nt then false
            else
              let
                val (i, j, k) = Vector.sub (mTris, t)
                val pi = Vector.sub (mPts, i)
                val pj = Vector.sub (mPts, j)
                val pk = Vector.sub (mPts, k)
                fun eqE (x, y) = (same (x, pa) andalso same (y, pb)) orelse (same (x, pb) andalso same (y, pa))
              in
                eqE (pi, pj) orelse eqE (pj, pk) orelse eqE (pk, pi) orelse scan (t + 1)
              end
        in scan 0 end
    in
      Vector.all (fn (u, v) => hasEdge (Vector.sub (pPts, u), Vector.sub (pPts, v))) pSegs
    end

  (* Check that every original PSLG segment is completely covered by collinear sub-edges in mesh.boundaryEdges. *)
  fun allSegmentsCoveredBySubsegs (pslg : F.pslg, mesh : F.fem_mesh) : bool =
    let
      val pPts = #points pslg
      val pSegs = #segments pslg
      val mPts = #points mesh
      val mBnds = #boundaryEdges mesh
      fun segCovered (a : G.point, b : G.point) : bool =
        let
          val len = G.dist (a, b)
          val totalSub =
            Vector.foldl (fn ((u, v, _), acc) =>
              let
                val pu = Vector.sub (mPts, u)
                val pv = Vector.sub (mPts, v)
                val d1 = Math.sqrt (G.pointToSegDistSq (pu, a, b))
                val d2 = Math.sqrt (G.pointToSegDistSq (pv, a, b))
              in
                if d1 <= 1.0e~9 andalso d2 <= 1.0e~9 then acc + G.dist (pu, pv)
                else acc
              end) 0.0 mBnds
        in
          Real.abs (totalSub - len) <= 1.0e~6 * Real.max (1.0, len)
        end
    in
      Vector.all (fn (u, v) => segCovered (Vector.sub (pPts, u), Vector.sub (pPts, v))) pSegs
    end

  fun makeUnitSquarePoly () : G.point vector =
    Vector.fromList [G.pt (0.0, 0.0), G.pt (1.0, 0.0), G.pt (1.0, 1.0), G.pt (0.0, 1.0)]

  fun makeLShapePoly () : G.point vector =
    Vector.fromList [
      G.pt (0.0, 0.0), G.pt (2.0, 0.0), G.pt (2.0, 1.0),
      G.pt (1.0, 1.0), G.pt (1.0, 2.0), G.pt (0.0, 2.0)
    ]

  fun makeCirclePts (cx : real, cy : real, r : real, n : int, ccw : bool) : G.point vector =
    Vector.tabulate (n, fn i =>
      let
        val idx = if ccw then i else (n - i) mod n
        val ang = 2.0 * Math.pi * Real.fromInt idx / Real.fromInt n
      in
        G.pt (cx + r * Math.cos ang, cy + r * Math.sin ang)
      end)

  fun testDiscretizeBoundary () =
    let
      (* Graded sizing on unit square: h(x, y) = 0.1 + 0.4 * x *)
      val graded = F.discretizeBoundary {
        exterior = F.PolyLoop (makeUnitSquarePoly ()),
        holes = [],
        sizing = fn p => 0.1 + 0.4 * #x p,
        minEdgeLength = NONE,
        maxEdgeLength = NONE,
        exteriorMarker = 10,
        holeMarkers = [],
        maxVertices = 1000
      }
      val leftCount =
        Vector.foldl (fn (p, acc) => if Real.abs (#x p) < 1.0e~9 then acc + 1 else acc) 0 (#points graded)
      val rightCount =
        Vector.foldl (fn (p, acc) => if Real.abs (#x p - 1.0) < 1.0e~9 then acc + 1 else acc) 0 (#points graded)

      (* Parametric multi-hole annulus: outer radius 2.0, two holes of radius 0.4 *)
      val twoHolePslg = F.discretizeBoundary {
        exterior = F.ParametricLoop {
          eval = fn t => G.pt (2.0 * Math.cos t, 2.0 * Math.sin t),
          t0 = 0.0,
          t1 = 2.0 * Math.pi
        },
        holes = [
          F.ParametricLoop {
            eval = fn t => G.pt (~0.8 + 0.4 * Math.cos t, 0.4 * Math.sin t),
            t0 = 0.0,
            t1 = 2.0 * Math.pi
          },
          F.ParametricLoop {
            eval = fn t => G.pt (0.8 + 0.4 * Math.cos t, 0.4 * Math.sin t),
            t0 = 0.0,
            t1 = 2.0 * Math.pi
          }
        ],
        sizing = fn _ => 0.35,
        minEdgeLength = SOME 0.15,
        maxEdgeLength = SOME 0.5,
        exteriorMarker = 1,
        holeMarkers = [2, 3],
        maxVertices = 2000
      }

      (* SegmentLoop using quadratic Bezier + line segments *)
      val curvedSegs = F.discretizeBoundary {
        exterior = F.SegmentLoop (Vector.fromList [
          G.SegLine (G.pt (0.0, 0.0), G.pt (2.0, 0.0)),
          G.SegQuad (G.pt (2.0, 0.0), G.pt (2.5, 1.0), G.pt (2.0, 2.0)),
          G.SegLine (G.pt (2.0, 2.0), G.pt (0.0, 2.0)),
          G.SegLine (G.pt (0.0, 2.0), G.pt (0.0, 0.0))
        ]),
        holes = [],
        sizing = fn _ => 0.4,
        minEdgeLength = NONE,
        maxEdgeLength = NONE,
        exteriorMarker = 5,
        holeMarkers = [],
        maxVertices = 1000
      }

      (* Curved SegmentLoop using elliptical arc (D-shaped semicircle + chord) *)
      val arcSegs = F.discretizeBoundary {
        exterior = F.SegmentLoop (Vector.fromList [
          G.SegLine (G.pt (0.0, 1.0), G.pt (0.0, ~1.0)),
          G.SegArc {
            from = G.pt (0.0, ~1.0),
            rx = 1.0, ry = 1.0,
            xAxisRotationDeg = 0.0,
            largeArc = false, sweep = true,
            to = G.pt (0.0, 1.0)
          }
        ]),
        holes = [],
        sizing = fn _ => 0.25,
        minEdgeLength = NONE,
        maxEdgeLength = NONE,
        exteriorMarker = 7,
        holeMarkers = [],
        maxVertices = 1000
      }
      val arcMesh = F.refineRuppert {
        minAngleDeg = 27.0, maxArea = SOME 0.04, sizing = NONE,
        maxVertices = 3000, maxTriangles = 6000, allowBoundarySplit = true
      } arcSegs
      val arcQ = F.meshQuality arcMesh

      val bombLimit =
        (ignore (F.discretizeBoundary {
          exterior = F.PolyLoop (makeUnitSquarePoly ()),
          holes = [],
          sizing = fn _ => 1.0e~5,
          minEdgeLength = NONE,
          maxEdgeLength = NONE,
          exteriorMarker = 1,
          holeMarkers = [],
          maxVertices = 200
        }); false)
        handle E.Error {code = E.LimitExceeded, ...} => true

      val badSizing =
        (ignore (F.discretizeBoundary {
          exterior = F.PolyLoop (makeUnitSquarePoly ()),
          holes = [],
          sizing = fn _ => ~0.1,
          minEdgeLength = NONE,
          maxEdgeLength = NONE,
          exteriorMarker = 1,
          holeMarkers = [],
          maxVertices = 200
        }); false)
        handle E.Error {code = E.InvalidInput, ...} => true
    in
      check ("discretizeBoundary graded sizing places more vertices near x=0 than x=1",
             leftCount > rightCount
             andalso Vector.length (#points graded) = Vector.length (#segments graded)
             andalso Vector.all (fn mk => mk = 10) (#segmentMarkers graded));
      check ("discretizeBoundary parametric 2-hole annulus yields 2 hole seeds and valid markers",
             Vector.length (#holes twoHolePslg) = 2
             andalso Vector.length (#points twoHolePslg) >= 24
             andalso Vector.exists (fn mk => mk = 1) (#segmentMarkers twoHolePslg)
             andalso Vector.exists (fn mk => mk = 2) (#segmentMarkers twoHolePslg)
             andalso Vector.exists (fn mk => mk = 3) (#segmentMarkers twoHolePslg));
      check ("discretizeBoundary SegmentLoop samples curved Bezier domain cleanly",
             Vector.length (#points curvedSegs) >= 16);
      check ("discretizeBoundary SegArc semicircle -> refineRuppert: area~pi/2, minAngle>=27, CDT=true",
             approx (0.03, #totalArea arcQ, 0.5 * Math.pi)
             andalso #eulerCharacteristic arcQ = 1
             andalso #minAngleDeg arcQ >= 26.99
             andalso #invertedTriangles arcQ = 0
             andalso #isConstrainedDelaunay arcQ);
      check ("discretizeBoundary caps tiny sizing with LimitExceeded", bombLimit);
      check ("discretizeBoundary rejects negative sizing with InvalidInput", badSizing)
    end

  fun testConstrainedDelaunay () =
    let
      (* 1. Unit square *)
      val sqPslg = F.pslgFromPolygon {exterior = makeUnitSquarePoly (), holes = Vector.fromList []}
      val sqMesh = F.constrainedDelaunay sqPslg
      val sqQ = F.meshQuality sqMesh

      (* 2. Concave L-shape *)
      val lPslg = F.pslgFromPolygon {exterior = makeLShapePoly (), holes = Vector.fromList []}
      val lMesh = F.constrainedDelaunay lPslg
      val lQ = F.meshQuality lMesh

      (* 3. Square frame with 1 hole (explicit hole seed) *)
      val frameOuter = Vector.fromList [G.pt (0.0, 0.0), G.pt (4.0, 0.0), G.pt (4.0, 4.0), G.pt (0.0, 4.0)]
      val frameHole = Vector.fromList [G.pt (1.0, 1.0), G.pt (1.0, 3.0), G.pt (3.0, 3.0), G.pt (3.0, 1.0)]
      val framePslg = F.pslgFromPolygon {exterior = frameOuter, holes = Vector.fromList [frameHole]}
      val frameMesh = F.constrainedDelaunay framePslg
      val frameQ = F.meshQuality frameMesh

      (* 3b. Same 1-hole frame WITHOUT explicit hole seed -> automatic even-odd parity *)
      val frameNoSeed : F.pslg = {
        points = #points framePslg,
        segments = #segments framePslg,
        segmentMarkers = #segmentMarkers framePslg,
        pointMarkers = #pointMarkers framePslg,
        holes = Vector.fromList []
      }
      val frameAutoMesh = F.constrainedDelaunay frameNoSeed
      val frameAutoQ = F.meshQuality frameAutoMesh

      (* 4. Two-hole annulus: Euler V - E + F = 1 - 2 = ~1 *)
      val outerOct = makeCirclePts (0.0, 0.0, 3.0, 16, true)
      val hole1 = makeCirclePts (~1.2, 0.0, 0.6, 8, false)
      val hole2 = makeCirclePts (1.2, 0.0, 0.6, 8, false)
      val twoHolePslg = F.pslgFromPolygon {exterior = outerOct, holes = Vector.fromList [hole1, hole2]}
      val twoHoleMesh = F.constrainedDelaunay twoHolePslg
      val twoHoleQ = F.meshQuality twoHoleMesh

      (* 5. Square with internal constrained diagonal / interface segment *)
      val internalPslg : F.pslg = {
        points = Vector.fromList [
          G.pt (0.0, 0.0), G.pt (2.0, 0.0), G.pt (2.0, 2.0), G.pt (0.0, 2.0),
          G.pt (0.3, 1.0), G.pt (1.7, 1.0), G.pt (1.0, 0.2), G.pt (1.0, 1.8)
        ],
        segments = Vector.fromList [
          (0, 1), (1, 2), (2, 3), (3, 0), (4, 5)
        ],
        segmentMarkers = Vector.fromList [1, 1, 1, 1, 9],
        pointMarkers = Vector.fromList [1, 1, 1, 1, 9, 9, 0, 0],
        holes = Vector.fromList []
      }
      val intMesh = F.constrainedDelaunay internalPslg
      val intQ = F.meshQuality intMesh

      (* 5b. Long constrained diagonal crossing a 5x5 grid of interior points (deep cavity test) *)
      val gridPtsList =
        [G.pt (0.0, 0.0), G.pt (6.0, 0.0), G.pt (6.0, 6.0), G.pt (0.0, 6.0),
         G.pt (0.4, 0.6), G.pt (5.6, 5.4)]
        @ List.concat (List.tabulate (5, fn ix =>
            List.tabulate (5, fn iy =>
              G.pt (1.0 + Real.fromInt ix, 1.0 + Real.fromInt iy + 0.07 * Real.fromInt ((ix + iy) mod 3)))))
      val deepCavityPslg : F.pslg = {
        points = Vector.fromList gridPtsList,
        segments = Vector.fromList [(0, 1), (1, 2), (2, 3), (3, 0), (4, 5)],
        segmentMarkers = Vector.fromList [1, 1, 1, 1, 11],
        pointMarkers = Vector.tabulate (List.length gridPtsList, fn i => if i < 4 then 1 else if i < 6 then 11 else 0),
        holes = Vector.fromList []
      }
      val deepMesh = F.constrainedDelaunay deepCavityPslg
      val deepQ = F.meshQuality deepMesh

      (* 7b. Vertex touching non-incident constrained segment MUST raise NonSimplePolygon *)
      val touchReject =
        (ignore (F.constrainedDelaunay {
          points = Vector.fromList [G.pt (0.0, 0.0), G.pt (2.0, 0.0), G.pt (2.0, 2.0), G.pt (0.0, 2.0), G.pt (1.0, 0.0)],
          segments = Vector.fromList [(0, 1), (1, 2), (2, 3), (3, 0)],
          segmentMarkers = Vector.fromList [1, 1, 1, 1],
          pointMarkers = Vector.fromList [1, 1, 1, 1, 0],
          holes = Vector.fromList []
        }); false)
        handle E.Error {code = E.NonSimplePolygon, ...} => true

      (* 6. Self-intersecting bowtie polygon MUST raise Geom2dError.NonSimplePolygon *)
      val bowtieReject =
        (ignore (F.constrainedDelaunay {
          points = Vector.fromList [G.pt (0.0, 0.0), G.pt (2.0, 2.0), G.pt (2.0, 0.0), G.pt (0.0, 2.0)],
          segments = Vector.fromList [(0, 1), (1, 2), (2, 3), (3, 0)],
          segmentMarkers = Vector.fromList [1, 1, 1, 1],
          pointMarkers = Vector.fromList [1, 1, 1, 1],
          holes = Vector.fromList []
        }); false)
        handle E.Error {code = E.NonSimplePolygon, ...} => true

      (* 7. Overlapping adjacent segments MUST raise NonSimplePolygon *)
      val overlapReject =
        (ignore (F.constrainedDelaunay {
          points = Vector.fromList [G.pt (0.0, 0.0), G.pt (2.0, 0.0), G.pt (1.0, 0.0), G.pt (0.0, 2.0)],
          segments = Vector.fromList [(0, 1), (0, 2), (2, 3), (3, 0)],
          segmentMarkers = Vector.fromList [1, 1, 1, 1],
          pointMarkers = Vector.fromList [1, 1, 1, 1],
          holes = Vector.fromList []
        }); false)
        handle E.Error {code = E.NonSimplePolygon, ...} => true
    in
      check ("CDT unit square: area=1, Euler=1, CDT=true, segments recovered",
             approx (1.0e~12, #totalArea sqQ, 1.0)
             andalso #eulerCharacteristic sqQ = 1
             andalso #invertedTriangles sqQ = 0
             andalso #isConstrainedDelaunay sqQ
             andalso allSegmentsRecoveredExact (sqPslg, sqMesh));
      check ("CDT L-shape: area=3, Euler=1, CDT=true, notch carved, segments recovered",
             approx (1.0e~12, #totalArea lQ, 3.0)
             andalso #eulerCharacteristic lQ = 1
             andalso #invertedTriangles lQ = 0
             andalso #isConstrainedDelaunay lQ
             andalso allSegmentsRecoveredExact (lPslg, lMesh));
      check ("CDT 1-hole square frame: area=12, Euler=0, CDT=true, segments recovered",
             approx (1.0e~12, #totalArea frameQ, 12.0)
             andalso #eulerCharacteristic frameQ = 0
             andalso #invertedTriangles frameQ = 0
             andalso #isConstrainedDelaunay frameQ
             andalso allSegmentsRecoveredExact (framePslg, frameMesh));
      check ("CDT 1-hole without explicit seed auto-carves hole via exact even-odd parity",
             approx (1.0e~12, #totalArea frameAutoQ, 12.0)
             andalso #eulerCharacteristic frameAutoQ = 0
             andalso #isConstrainedDelaunay frameAutoQ);
      check ("CDT 2-hole annulus: Euler=-1 (1-2 holes), CDT=true, segments recovered",
             #eulerCharacteristic twoHoleQ = ~1
             andalso #invertedTriangles twoHoleQ = 0
             andalso #isConstrainedDelaunay twoHoleQ
             andalso allSegmentsRecoveredExact (twoHolePslg, twoHoleMesh));
      check ("CDT recovers internal constrained segment (4,5) with marker 9",
             approx (1.0e~12, #totalArea intQ, 4.0)
             andalso #eulerCharacteristic intQ = 1
             andalso #isConstrainedDelaunay intQ
             andalso allSegmentsRecoveredExact (internalPslg, intMesh));
      check ("CDT deep multi-triangle cavity recovery over 5x5 grid: area=36, Euler=1, CDT=true",
             approx (1.0e~10, #totalArea deepQ, 36.0)
             andalso #eulerCharacteristic deepQ = 1
             andalso #invertedTriangles deepQ = 0
             andalso #isConstrainedDelaunay deepQ
             andalso allSegmentsRecoveredExact (deepCavityPslg, deepMesh));
      check ("CDT rejects self-intersecting bowtie with NonSimplePolygon", bowtieReject);
      check ("CDT rejects overlapping segments with NonSimplePolygon", overlapReject);
      check ("CDT rejects vertex touching non-incident constrained segment with NonSimplePolygon", touchReject)
    end

  fun testRuppertRefinement () =
    let
      (* 1. Unit square with minAngleDeg = 28, maxArea = 0.02 *)
      val sqPslg = F.pslgFromPolygon {exterior = makeUnitSquarePoly (), holes = Vector.fromList []}
      val sqRef = F.refineRuppert {
        minAngleDeg = 28.0,
        maxArea = SOME 0.02,
        sizing = NONE,
        maxVertices = 5000,
        maxTriangles = 10000,
        allowBoundarySplit = true
      } sqPslg
      val sqQ = F.meshQuality sqRef

      (* 2. L-shape with graded sizing h(x, y) refined near re-entrant corner (1, 1) *)
      val lPslg = F.pslgFromPolygon {exterior = makeLShapePoly (), holes = Vector.fromList []}
      val lRef = F.refineRuppert {
        minAngleDeg = 27.0,
        maxArea = NONE,
        sizing = SOME (fn p =>
          let
            val dx = #x p - 1.0
            val dy = #y p - 1.0
          in 0.12 + 0.30 * Math.sqrt (dx * dx + dy * dy) end),
        maxVertices = 6000,
        maxTriangles = 12000,
        allowBoundarySplit = true
      } lPslg
      val lQ = F.meshQuality lRef

      (* Measure average triangle area near (1,1) vs near (0,0) *)
      fun avgAreaNear (mesh : F.fem_mesh, cx : real, cy : real, rad : real) : real =
        let
          val pts = #points mesh
          val r2 = rad * rad
          val (sumA, cnt) =
            Vector.foldl (fn ((a, b, c), (sa, k)) =>
              let
                val pa = Vector.sub (pts, a)
                val pb = Vector.sub (pts, b)
                val pc = Vector.sub (pts, c)
                val mx = (#x pa + #x pb + #x pc) / 3.0
                val my = (#y pa + #y pb + #y pc) / 3.0
              in
                if (mx - cx) * (mx - cx) + (my - cy) * (my - cy) <= r2 then
                  (sa + 0.5 * M.orient2d (pa, pb, pc), k + 1)
                else (sa, k)
              end) (0.0, 0) (#triangles mesh)
        in
          if cnt = 0 then 0.0 else sumA / Real.fromInt cnt
        end
      val areaCorner = avgAreaNear (lRef, 1.0, 1.0, 0.35)
      val areaFar = avgAreaNear (lRef, 0.25, 0.25, 0.45)

      (* 3. Curved 2-hole annulus: discretizeBoundary -> refineRuppert *)
      val annPslg = F.discretizeBoundary {
        exterior = F.ParametricLoop {
          eval = fn t => G.pt (2.0 * Math.cos t, 2.0 * Math.sin t),
          t0 = 0.0,
          t1 = 2.0 * Math.pi
        },
        holes = [
          F.ParametricLoop {
            eval = fn t => G.pt (~0.8 + 0.4 * Math.cos t, 0.4 * Math.sin t),
            t0 = 0.0,
            t1 = 2.0 * Math.pi
          },
          F.ParametricLoop {
            eval = fn t => G.pt (0.8 + 0.4 * Math.cos t, 0.4 * Math.sin t),
            t0 = 0.0,
            t1 = 2.0 * Math.pi
          }
        ],
        sizing = fn _ => 0.35,
        minEdgeLength = NONE,
        maxEdgeLength = NONE,
        exteriorMarker = 1,
        holeMarkers = [2, 3],
        maxVertices = 2000
      }
      val annRef = F.refineRuppert {
        minAngleDeg = 26.0,
        maxArea = SOME 0.08,
        sizing = NONE,
        maxVertices = 6000,
        maxTriangles = 12000,
        allowBoundarySplit = true
      } annPslg
      val annQ = F.meshQuality annRef

      (* 4. refineExistingRuppert further refines an existing fem_mesh *)
      val sqCoarse = F.constrainedDelaunay sqPslg
      val sqFine = F.refineExistingRuppert {
        minAngleDeg = 26.0,
        maxArea = SOME 0.015,
        sizing = NONE,
        maxVertices = 5000,
        maxTriangles = 10000,
        allowBoundarySplit = true
      } sqCoarse
      val sqFineQ = F.meshQuality sqFine

      (* 5. Sharp 15-degree wedge terminates cleanly without infinite splitting *)
      val wedgePslg = F.pslgFromPolygon {
        exterior = Vector.fromList [G.pt (0.0, 0.0), G.pt (4.0, 0.0), G.pt (4.0, 1.07179677)],
        holes = Vector.fromList []
      }
      val wedgeRef = F.refineRuppert {
        minAngleDeg = 25.0,
        maxArea = SOME 0.2,
        sizing = NONE,
        maxVertices = 2000,
        maxTriangles = 4000,
        allowBoundarySplit = true
      } wedgePslg
      val wedgeQ = F.meshQuality wedgeRef

      (* 6. Safe 33.5 deg cap works; > 34 deg raises InvalidInput *)
      val cap335 = F.refineRuppert {
        minAngleDeg = 33.5,
        maxArea = SOME 0.08,
        sizing = NONE,
        maxVertices = 4000,
        maxTriangles = 8000,
        allowBoundarySplit = true
      } sqPslg
      val cap335Q = F.meshQuality cap335

      val reject35 =
        (ignore (F.refineRuppert {
          minAngleDeg = 35.0,
          maxArea = SOME 0.1,
          sizing = NONE,
          maxVertices = 1000,
          maxTriangles = 2000,
          allowBoundarySplit = true
        } sqPslg); false)
        handle E.Error {code = E.InvalidInput, ...} => true
    in
      check ("refineRuppert square: minAngle>=28, maxArea<=0.02, Euler=1, CDT=true, boundaries covered",
             approx (1.0e~10, #totalArea sqQ, 1.0)
             andalso #eulerCharacteristic sqQ = 1
             andalso #minAngleDeg sqQ >= 27.99
             andalso #maxArea sqQ <= 0.020001
             andalso #invertedTriangles sqQ = 0
             andalso #isConstrainedDelaunay sqQ
             andalso allSegmentsCoveredBySubsegs (sqPslg, sqRef));
      check ("refineRuppert L-shape graded sizing: minAngle>=27, area=3, Euler=1, finer near corner",
             approx (1.0e~10, #totalArea lQ, 3.0)
             andalso #eulerCharacteristic lQ = 1
             andalso #minAngleDeg lQ >= 26.99
             andalso #invertedTriangles lQ = 0
             andalso #isConstrainedDelaunay lQ
             andalso areaCorner > 0.0 andalso areaFar > areaCorner * 2.0);
      check ("refineRuppert 2-hole curved annulus: minAngle>=26, Euler=-1, CDT=true",
             #eulerCharacteristic annQ = ~1
             andalso #minAngleDeg annQ >= 25.99
             andalso #maxArea annQ <= 0.080001
             andalso #invertedTriangles annQ = 0
             andalso #isConstrainedDelaunay annQ
             andalso allSegmentsCoveredBySubsegs (annPslg, annRef));
      check ("refineExistingRuppert refines existing fem_mesh to minAngle>=26, maxArea<=0.015",
             approx (1.0e~10, #totalArea sqFineQ, 1.0)
             andalso #minAngleDeg sqFineQ >= 25.99
             andalso #maxArea sqFineQ <= 0.015001
             andalso #isConstrainedDelaunay sqFineQ);
      check ("refineRuppert handles sharp 15-degree corner without spinning",
             #eulerCharacteristic wedgeQ = 1
             andalso #invertedTriangles wedgeQ = 0
             andalso #isConstrainedDelaunay wedgeQ);
      check ("refineRuppert caps 33.5 deg safely and rejects >34 deg with InvalidInput",
             #minAngleDeg cap335Q >= 30.0
             andalso #isConstrainedDelaunay cap335Q
             andalso reject35)
    end

  fun testAdvancingFront () =
    let
      (* 1. Unit square *)
      val sqBnd = F.discretizeBoundary {
        exterior = F.PolyLoop (makeUnitSquarePoly ()),
        holes = [],
        sizing = fn _ => 0.2,
        minEdgeLength = NONE,
        maxEdgeLength = NONE,
        exteriorMarker = 1,
        holeMarkers = [],
        maxVertices = 1000
      }
      val sqAfRaw = F.advancingFront {
        sizing = fn _ => 0.2,
        maxVertices = 4000,
        maxTriangles = 8000,
        smoothIterations = 0,
        minQualityRatio = 0.25
      } sqBnd
      val sqAfSmooth = F.advancingFront (F.defaultAdvancingFrontOptions (fn _ => 0.2)) sqBnd
      val sqRawQ = F.meshQuality sqAfRaw
      val sqSmoothQ = F.meshQuality sqAfSmooth

      (* 2. Concave L-shape *)
      val lBnd = F.discretizeBoundary {
        exterior = F.PolyLoop (makeLShapePoly ()),
        holes = [],
        sizing = fn _ => 0.25,
        minEdgeLength = NONE,
        maxEdgeLength = NONE,
        exteriorMarker = 1,
        holeMarkers = [],
        maxVertices = 1000
      }
      val lAf = F.advancingFront (F.defaultAdvancingFrontOptions (fn _ => 0.25)) lBnd
      val lAfQ = F.meshQuality lAf

      (* 3. Single-hole frame (tests front merging between exterior and hole!) *)
      val frameOuter = Vector.fromList [G.pt (0.0, 0.0), G.pt (4.0, 0.0), G.pt (4.0, 4.0), G.pt (0.0, 4.0)]
      val frameHole = Vector.fromList [G.pt (1.5, 1.5), G.pt (1.5, 2.5), G.pt (2.5, 2.5), G.pt (2.5, 1.5)]
      val frameBnd = F.discretizeBoundary {
        exterior = F.PolyLoop frameOuter,
        holes = [F.PolyLoop frameHole],
        sizing = fn _ => 0.5,
        minEdgeLength = NONE,
        maxEdgeLength = NONE,
        exteriorMarker = 1,
        holeMarkers = [2],
        maxVertices = 1000
      }
      val frameAf = F.advancingFront (F.defaultAdvancingFrontOptions (fn _ => 0.5)) frameBnd
      val frameAfQ = F.meshQuality frameAf

      (* 4. Two-hole rectangle: Euler V - E + F = -1 *)
      val rectOuter = Vector.fromList [G.pt (0.0, 0.0), G.pt (6.0, 0.0), G.pt (6.0, 3.0), G.pt (0.0, 3.0)]
      val hA = Vector.fromList [G.pt (1.0, 1.0), G.pt (1.0, 2.0), G.pt (2.0, 2.0), G.pt (2.0, 1.0)]
      val hB = Vector.fromList [G.pt (4.0, 1.0), G.pt (4.0, 2.0), G.pt (5.0, 2.0), G.pt (5.0, 1.0)]
      val twoHoleBnd = F.discretizeBoundary {
        exterior = F.PolyLoop rectOuter,
        holes = [F.PolyLoop hA, F.PolyLoop hB],
        sizing = fn _ => 0.5,
        minEdgeLength = NONE,
        maxEdgeLength = NONE,
        exteriorMarker = 1,
        holeMarkers = [2, 3],
        maxVertices = 2000
      }
      val twoHoleAf = F.advancingFront (F.defaultAdvancingFrontOptions (fn _ => 0.5)) twoHoleBnd
      val twoHoleAfQ = F.meshQuality twoHoleAf
      (* 5. Curved circular annulus in advancingFront *)
      val circAnnBnd = F.discretizeBoundary {
        exterior = F.ParametricLoop {
          eval = fn t => G.pt (2.0 * Math.cos t, 2.0 * Math.sin t),
          t0 = 0.0, t1 = 2.0 * Math.pi
        },
        holes = [
          F.ParametricLoop {
            eval = fn t => G.pt (0.6 * Math.cos t, 0.6 * Math.sin t),
            t0 = 0.0, t1 = 2.0 * Math.pi
          }
        ],
        sizing = fn _ => 0.4,
        minEdgeLength = NONE, maxEdgeLength = NONE,
        exteriorMarker = 1, holeMarkers = [2], maxVertices = 1000
      }
      val circAnnAf = F.advancingFront (F.defaultAdvancingFrontOptions (fn _ => 0.4)) circAnnBnd
      val circAnnQ = F.meshQuality circAnnAf
    in
      check ("advancingFront raw square: area=1, Euler=1, 0 inverted, boundary recovered",
             approx (1.0e~10, #totalArea sqRawQ, 1.0)
             andalso #eulerCharacteristic sqRawQ = 1
             andalso #invertedTriangles sqRawQ = 0
             andalso #numTriangles sqRawQ >= 20
             andalso allSegmentsRecoveredExact (sqBnd, sqAfRaw));
      check ("advancingFront smoothed square: minAngle>=25, area=1, Euler=1, 0 inverted",
             approx (1.0e~10, #totalArea sqSmoothQ, 1.0)
             andalso #eulerCharacteristic sqSmoothQ = 1
             andalso #invertedTriangles sqSmoothQ = 0
             andalso #minAngleDeg sqSmoothQ >= 25.0);
      check ("advancingFront L-shape: area=3, Euler=1, 0 inverted, minAngle>=25",
             approx (1.0e~10, #totalArea lAfQ, 3.0)
             andalso #eulerCharacteristic lAfQ = 1
             andalso #invertedTriangles lAfQ = 0
             andalso #minAngleDeg lAfQ >= 25.0);
      check ("advancingFront 1-hole frame merges fronts: area=15, Euler=0, 0 inverted",
             approx (1.0e~10, #totalArea frameAfQ, 15.0)
             andalso #eulerCharacteristic frameAfQ = 0
             andalso #invertedTriangles frameAfQ = 0
             andalso allSegmentsRecoveredExact (frameBnd, frameAf));
      check ("advancingFront 2-hole rectangle: area=16, Euler=-1, 0 inverted",
             approx (1.0e~10, #totalArea twoHoleAfQ, 16.0)
             andalso #eulerCharacteristic twoHoleAfQ = ~1
             andalso #invertedTriangles twoHoleAfQ = 0);
      check ("advancingFront curved circular annulus: Euler=0, 0 inverted, minAngle>=25",
             #eulerCharacteristic circAnnQ = 0
             andalso #invertedTriangles circAnnQ = 0
             andalso #minAngleDeg circAnnQ >= 25.0
             andalso approx (0.25, #totalArea circAnnQ, Math.pi * (4.0 - 0.36)))
    end

  fun testSmoothing () =
    let
      (* Build a square mesh with a strongly perturbed interior vertex creating a sharp angle *)
      val sqPslg : F.pslg = {
        points = Vector.fromList [
          G.pt (0.0, 0.0), G.pt (1.0, 0.0), G.pt (1.0, 1.0), G.pt (0.0, 1.0),
          G.pt (0.5, 0.0), G.pt (1.0, 0.5), G.pt (0.5, 1.0), G.pt (0.0, 0.5),
          G.pt (0.08, 0.07) (* badly skewed interior vertex *)
        ],
        segments = Vector.fromList [(0, 4), (4, 1), (1, 5), (5, 2), (2, 6), (6, 3), (3, 7), (7, 0)],
        segmentMarkers = Vector.fromList [1, 1, 1, 1, 1, 1, 1, 1],
        pointMarkers = Vector.fromList [1, 1, 1, 1, 1, 1, 1, 1, 0],
        holes = Vector.fromList []
      }
      val skewed = F.constrainedDelaunay sqPslg
      val q0 = F.meshQuality skewed

      val smBary = F.smoothMesh {method = F.Barycentric, iterations = 10, relaxation = 0.8, freezeBoundary = true} skewed
      val smSmart = F.smoothMesh {method = F.SmartLaplacian, iterations = 10, relaxation = 0.8, freezeBoundary = true} skewed
      val smOpt = F.smoothMesh {method = F.AngleOpt, iterations = 10, relaxation = 0.8, freezeBoundary = true} skewed

      val qBary = F.meshQuality smBary
      val qSmart = F.meshQuality smSmart
      val qOpt = F.meshQuality smOpt

      (* Non-convex L-shape smoothing must maintain zero inverted triangles *)
      val lMesh = F.refineRuppert {
        minAngleDeg = 25.0, maxArea = SOME 0.08, sizing = NONE,
        maxVertices = 2000, maxTriangles = 4000, allowBoundarySplit = true
      } (F.pslgFromPolygon {exterior = makeLShapePoly (), holes = Vector.fromList []})
      val lBary = F.smoothMesh {method = F.Barycentric, iterations = 8, relaxation = 1.0, freezeBoundary = true} lMesh
      val lOpt = F.smoothMesh {method = F.AngleOpt, iterations = 5, relaxation = 0.8, freezeBoundary = true} lMesh
      val qLBary = F.meshQuality lBary
      val qLOpt = F.meshQuality lOpt
    in
      check ("smoothMesh Barycentric/SmartLaplacian/AngleOpt all keep 0 inverted and area=1",
             #invertedTriangles qBary = 0 andalso approx (1.0e~12, #totalArea qBary, 1.0)
             andalso #invertedTriangles qSmart = 0 andalso approx (1.0e~12, #totalArea qSmart, 1.0)
             andalso #invertedTriangles qOpt = 0 andalso approx (1.0e~12, #totalArea qOpt, 1.0));
      check ("smoothMesh strictly improves minAngle on skewed mesh",
             #minAngleDeg qSmart > #minAngleDeg q0 + 10.0
             andalso #minAngleDeg qOpt > #minAngleDeg q0 + 12.0);
      check ("smoothMesh on concave L-shape preserves zero inversions and area=3",
             #invertedTriangles qLBary = 0 andalso approx (1.0e~10, #totalArea qLBary, 3.0)
             andalso #invertedTriangles qLOpt = 0 andalso approx (1.0e~10, #totalArea qLOpt, 3.0)
             andalso #minAngleDeg qLOpt >= #minAngleDeg (F.meshQuality lMesh) - 1.0e~9)
    end

  fun testAnisotropicAdaptation () =
    let
      val sqPslg = F.pslgFromPolygon {exterior = makeUnitSquarePoly (), holes = Vector.fromList []}
      val baseMesh = F.refineRuppert {
        minAngleDeg = 28.0,
        maxArea = SOME 0.04,
        sizing = NONE,
        maxVertices = 2000,
        maxTriangles = 4000,
        allowBoundarySplit = true
      } sqPslg

      (* Strongly anisotropic metric: hx = 0.4, hy = 0.1 (4:1 stretch along X) *)
      val hx = 0.4
      val hy = 0.1
      val anisoMetric : F.metric_fn = fn _ =>
        {m11 = 1.0 / (hx * hx), m12 = 0.0, m22 = 1.0 / (hy * hy)}

      fun meanMetricQ (mFn : F.metric_fn, mesh : F.fem_mesh) : real * real =
        let
          val pts = #points mesh
          val tris = #triangles mesh
          val nt = Vector.length tris
          fun mLen (a, b) =
            let
              val mt = mFn (G.pt (0.5 * (#x a + #x b), 0.5 * (#y a + #y b)))
              val dx = #x b - #x a
              val dy = #y b - #y a
            in Math.sqrt (#m11 mt * dx * dx + 2.0 * #m12 mt * dx * dy + #m22 mt * dy * dy) end
          val (sumQ, sumLenErr) =
            Vector.foldl (fn ((a, b, c), (sq, se)) =>
              let
                val pa = Vector.sub (pts, a)
                val pb = Vector.sub (pts, b)
                val pc = Vector.sub (pts, c)
                val mt = mFn (G.pt ((#x pa + #x pb + #x pc) / 3.0, (#y pa + #y pb + #y pc) / 3.0))
                val detM = #m11 mt * #m22 mt - #m12 mt * #m12 mt
                val areaM = Math.sqrt detM * 0.5 * M.orient2d (pa, pb, pc)
                val l0 = mLen (pa, pb)
                val l1 = mLen (pb, pc)
                val l2 = mLen (pc, pa)
                val q = 4.0 * Math.sqrt 3.0 * areaM / (l0 * l0 + l1 * l1 + l2 * l2)
                val err = (Real.abs (l0 - 1.0) + Real.abs (l1 - 1.0) + Real.abs (l2 - 1.0)) / 3.0
              in
                (sq + q, se + err)
              end) (0.0, 0.0) tris
        in
          (sumQ / Real.fromInt nt, sumLenErr / Real.fromInt nt)
        end

      val (qBefore, errBefore) = meanMetricQ (anisoMetric, baseMesh)
      val adapted = F.adaptMetric {
        metric = anisoMetric,
        iterations = 6,
        minEdgeMetricLen = 0.70,
        maxEdgeMetricLen = 1.42,
        maxVertices = 3000,
        maxTriangles = 6000,
        allowBoundarySplit = true
      } baseMesh
      val adQ = F.meshQuality adapted
      val (qAfter, errAfter) = meanMetricQ (anisoMetric, adapted)

      (* Rotated 45-degree anisotropic metric (non-zero m12!) *)
      val l1 = 1.0 / (0.4 * 0.4)
      val l2 = 1.0 / (0.12 * 0.12)
      val rotMetric : F.metric_fn = fn _ =>
        {m11 = 0.5 * (l1 + l2), m12 = 0.5 * (l1 - l2), m22 = 0.5 * (l1 + l2)}
      val (qRotBefore, _) = meanMetricQ (rotMetric, baseMesh)
      val adaptedRot = F.adaptMetric {
        metric = rotMetric,
        iterations = 6,
        minEdgeMetricLen = 0.70,
        maxEdgeMetricLen = 1.42,
        maxVertices = 3000,
        maxTriangles = 6000,
        allowBoundarySplit = true
      } baseMesh
      val adRotQ = F.meshQuality adaptedRot
      val (qRotAfter, _) = meanMetricQ (rotMetric, adaptedRot)

      (* Non-SPD metric must raise InvalidInput *)
      val nonSpdErr =
        (ignore (F.adaptMetric (F.defaultAdaptOptions (fn _ => {m11 = 1.0, m12 = 2.0, m22 = 1.0})) baseMesh);
         false)
        handle E.Error {code = E.InvalidInput, ...} => true
    in
      check ("adaptMetric preserves area=1, Euler=1, zero inverted triangles",
             approx (1.0e~10, #totalArea adQ, 1.0)
             andalso #eulerCharacteristic adQ = 1
             andalso #invertedTriangles adQ = 0);
      check ("adaptMetric improves Riemannian quality Q_M and edge-length conformity toward 1.0",
             qAfter > qBefore + 0.15
             andalso qAfter >= 0.75
             andalso errAfter < errBefore);
      check ("adaptMetric rotated 45-deg metric (m12<>0) preserves area=1, Euler=1, improves Q_M",
             approx (1.0e~10, #totalArea adRotQ, 1.0)
             andalso #eulerCharacteristic adRotQ = 1
             andalso #invertedTriangles adRotQ = 0
             andalso qRotAfter > qRotBefore + 0.10
             andalso qRotAfter >= 0.72);
      check ("adaptMetric rejects non-SPD metric tensor with InvalidInput", nonSpdErr)
    end

  fun testFemSparsityPattern () =
    let
      val frameOuter = Vector.fromList [G.pt (0.0, 0.0), G.pt (4.0, 0.0), G.pt (4.0, 4.0), G.pt (0.0, 4.0)]
      val frameHole = Vector.fromList [G.pt (1.5, 1.5), G.pt (1.5, 2.5), G.pt (2.5, 2.5), G.pt (2.5, 1.5)]
      val mesh = F.refineRuppert {
        minAngleDeg = 26.0, maxArea = SOME 0.4, sizing = NONE,
        maxVertices = 2000, maxTriangles = 4000, allowBoundarySplit = true
      } (F.pslgFromPolygon {exterior = frameOuter, holes = Vector.fromList [frameHole]})
      val q = F.meshQuality mesh

      val sp1 = F.femSparsityPattern F.P1 mesh
      val sp2 = F.femSparsityPattern F.P2 mesh

      fun checkCsrValid (sp : F.sparsity_pattern) : bool =
        let
          val n = #numNodes sp
          val rp = #rowPtr sp
          val ci = #colInd sp
          val nnz = #nnz sp
          fun rowHas (r, target) =
            let
              val s = Vector.sub (rp, r)
              val e = Vector.sub (rp, r + 1)
              fun bsearch (lo, hi) =
                if lo >= hi then false
                else
                  let
                    val mid = lo + (hi - lo) div 2
                    val v = Vector.sub (ci, mid)
                  in
                    if v = target then true
                    else if v < target then bsearch (mid + 1, hi)
                    else bsearch (lo, mid)
                  end
            in bsearch (s, e) end

          fun checkRow r =
            if r >= n then true
            else
              let
                val s = Vector.sub (rp, r)
                val e = Vector.sub (rp, r + 1)
                fun scan (p, prev, sawDiag) =
                  if p >= e then sawDiag
                  else
                    let val c = Vector.sub (ci, p)
                    in
                      c >= 0 andalso c < n
                      andalso c > prev
                      andalso rowHas (c, r)
                      andalso scan (p + 1, c, sawDiag orelse c = r)
                    end
              in
                s <= e andalso scan (s, ~1, false) andalso checkRow (r + 1)
              end
        in
          Vector.length rp = n + 1
          andalso Vector.sub (rp, 0) = 0
          andalso Vector.sub (rp, n) = nnz
          andalso Vector.length ci = nnz
          andalso checkRow 0
        end
    in
      check ("femSparsityPattern P1 exact node count V, nnz = V + 2*E, sorted & symmetric",
             #numNodes sp1 = #numVertices q
             andalso #nnz sp1 = #numVertices q + 2 * #numEdges q
             andalso checkCsrValid sp1);
      check ("femSparsityPattern P2 exact node count V + E, sorted & symmetric, nnz > P1 nnz",
             #numNodes sp2 = #numVertices q + #numEdges q
             andalso #nnz sp2 > #nnz sp1
             andalso checkCsrValid sp2)
    end

  fun testJoinAndTransform () =
    let
      val sqPslg = F.pslgFromPolygon {exterior = makeUnitSquarePoly (), holes = Vector.fromList []}
      val m1 = F.refineRuppert {
        minAngleDeg = 28.0, maxArea = SOME 0.05, sizing = NONE,
        maxVertices = 1000, maxTriangles = 2000, allowBoundarySplit = true
      } sqPslg
      val q1 = F.meshQuality m1

      (* Reflect m1 across x = 1.0: x' = 2 - x, y' = y (det = -1 < 0!) *)
      val mirrorMat = G.mul (G.translate (2.0, 0.0), G.scale (~1.0, 1.0))
      val m2 = F.transformMesh mirrorMat m1
      val q2 = F.meshQuality m2

      (* Also test rotation + uniform scale *)
      val rotScale = G.mul (G.rotateDeg 37.0, G.scale (2.0, 3.0))
      val mScaled = F.transformMesh rotScale m1
      val qScaled = F.meshQuality mScaled

      (* Singular matrix rejected *)
      val singularErr =
        (ignore (F.transformMesh (G.scale (1.0, 0.0)) m1); false)
        handle E.Error {code = E.DegenerateGeometry, ...} => true

      (* Conformal join along x = 1.0 *)
      val joined = F.joinMeshes {tolerance = 1.0e~9} (m1, m2)
      val qJ = F.meshQuality joined

      (* Verify zero surviving boundary edges lie on the interior weld line x = 1.0 *)
      val noSeamBnd =
        Vector.all (fn (u, v, _) =>
          let
            val pu = Vector.sub (#points joined, u)
            val pv = Vector.sub (#points joined, v)
          in
            not (Real.abs (#x pu - 1.0) < 1.0e~9 andalso Real.abs (#x pv - 1.0) < 1.0e~9)
          end) (#boundaryEdges joined)
      (* Overlapping identical meshes rejected as non-manifold *)
      val overlapJoinErr =
        (ignore (F.joinMeshes {tolerance = 1.0e~9} (m1, m1)); false)
        handle E.Error {code = E.NonSimplePolygon, ...} => true
    in
      check ("transformMesh reflection (det < 0) flips orientations keeping 0 inverted & area=1",
             #invertedTriangles q2 = 0
             andalso approx (1.0e~10, #totalArea q2, 1.0)
             andalso #isConstrainedDelaunay q2);
      check ("transformMesh rotation+scale multiplies area by |det| = 6",
             #invertedTriangles qScaled = 0
             andalso approx (1.0e~10, #totalArea qScaled, 6.0));
      check ("transformMesh rejects singular matrix with DegenerateGeometry", singularErr);
      check ("joinMeshes conformally welds x=1 interface: area=2, Euler=1, 0 inverted, seam cancelled",
             approx (1.0e~10, #totalArea qJ, 2.0)
             andalso #eulerCharacteristic qJ = 1
             andalso #invertedTriangles qJ = 0
             andalso #numTriangles qJ = 2 * #numTriangles q1
             andalso #numVertices qJ < 2 * #numVertices q1
             andalso noSeamBnd);
      check ("joinMeshes rejects overlapping identical meshes with NonSimplePolygon", overlapJoinErr)
    end

  fun testFixedHeapBombs () =
    let
      val sqPslg = F.pslgFromPolygon {exterior = makeUnitSquarePoly (), holes = Vector.fromList []}
      val ruppertBomb =
        (ignore (F.refineRuppert {
          minAngleDeg = 30.0,
          maxArea = SOME 1.0e~9,
          sizing = NONE,
          maxVertices = 500,
          maxTriangles = 1000,
          allowBoundarySplit = true
        } sqPslg); false)
        handle E.Error {code = E.LimitExceeded, ...} => true

      val sqBnd = F.discretizeBoundary {
        exterior = F.PolyLoop (makeUnitSquarePoly ()),
        holes = [],
        sizing = fn _ => 0.25,
        minEdgeLength = NONE,
        maxEdgeLength = NONE,
        exteriorMarker = 1,
        holeMarkers = [],
        maxVertices = 500
      }
      val afBomb =
        (ignore (F.advancingFront {
          sizing = fn _ => 1.0e~4,
          maxVertices = 250,
          maxTriangles = 500,
          smoothIterations = 0,
          minQualityRatio = 0.25
        } sqBnd); false)
        handle E.Error {code = E.LimitExceeded, ...} => true

      val baseSq = F.constrainedDelaunay sqPslg
      val adaptBomb =
        (ignore (F.adaptMetric {
          metric = fn _ => {m11 = 1.0e10, m12 = 0.0, m22 = 1.0e10},
          iterations = 10,
          minEdgeMetricLen = 0.7,
          maxEdgeMetricLen = 1.4,
          maxVertices = 250,
          maxTriangles = 500,
          allowBoundarySplit = true
        } baseSq); false)
        handle E.Error {code = E.LimitExceeded, ...} => true
    in
      check ("16 MiB bomb: refineRuppert over-refinement capped cleanly by LimitExceeded", ruppertBomb);
      check ("16 MiB bomb: advancingFront tiny sizing capped cleanly by LimitExceeded", afBomb);
      check ("16 MiB bomb: adaptMetric extreme metric capped cleanly by LimitExceeded", adaptBomb)
    end

  val tests =
    Test.describe "geom2d/fem_mesh"
      [Test.it "discretize-boundary" testDiscretizeBoundary,
       Test.it "constrained-delaunay" testConstrainedDelaunay,
       Test.it "ruppert-refinement" testRuppertRefinement,
       Test.it "advancing-front" testAdvancingFront,
       Test.it "smoothing" testSmoothing,
       Test.it "anisotropic-adaptation" testAnisotropicAdaptation,
       Test.it "fem-sparsity-pattern" testFemSparsityPattern,
       Test.it "join-and-transform" testJoinAndTransform,
       Test.it "fixed-heap-bombs" testFixedHeapBombs]
end

structure Geom2dFemMeshTestsMain =
  Main (struct val name = "geom2d/fem_mesh" val tests = Geom2dFemMeshTests.tests end)
val () = Geom2dFemMeshTestsMain.main ()
