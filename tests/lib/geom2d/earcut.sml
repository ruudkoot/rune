(* libraries: test/unit test/property random *)
(* Black-box unit and QuickCheck property tests for M1 Geom2dMesh.triangulatePolygon:
   - degenerate < 3 vertices & collinear polygons -> empty triangles
   - CW / CCW input normalization for both exterior and holes
   - convex, concave, comb, star polygons
   - collinear boundary edges
   - single & multiple holes (disjoint, diagonal, vertex-touching, adjacent, Eberly reflex-bridge)
   - QuickCheck verifying orient2d > 0 on every triangle and exact area conservation < 1e-11 *)
structure Geom2dEarcutTests =
struct
  val check = Expect.that
  structure G = Geom2d
  structure M = Geom2dMesh

  fun approx (eps : real) (a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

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

  fun polyWithHolesArea (poly : M.polygon_with_holes) : real =
    let
      val extA = Real.abs (ringSignedArea (#exterior poly))
      val holeA = Vector.foldl (fn (h, acc) => acc + Real.abs (ringSignedArea h)) 0.0 (#holes poly)
    in
      extA - holeA
    end

  fun verifyTriangulation (label : string, poly : M.polygon_with_holes,
                           checkInside : bool, expCountOpt : int option) : unit =
    let
      val {points, triangles} = M.triangulatePolygon poly
      val nv = Vector.length points
      val nt = Vector.length triangles
      val expArea = polyWithHolesArea poly
      val sumArea = ref 0.0
      val allValid =
        Vector.foldl (fn ((i0, i1, i2), ok) =>
          if i0 < 0 orelse i0 >= nv orelse i1 < 0 orelse i1 >= nv orelse i2 < 0 orelse i2 >= nv then
            false
          else if i0 = i1 orelse i1 = i2 orelse i2 = i0 then
            false
          else
            let
              val a = Vector.sub (points, i0)
              val b = Vector.sub (points, i1)
              val c = Vector.sub (points, i2)
              val o2 = M.orient2d (a, b, c)
              val () = sumArea := !sumArea + 0.5 * o2
              val cent = G.pt ((#x a + #x b + #x c) / 3.0, (#y a + #y b + #y c) / 3.0)
              val inOk =
                if not checkInside then true
                else
                  case M.pointInPolygonWithHoles (poly, cent) of
                    M.Inside => true
                  | _ => false
            in
              ok andalso o2 > 0.0 andalso inOk
            end) true triangles
      val countOk =
        case expCountOpt of
          NONE => nt > 0
        | SOME c => nt = c
    in
      check (label ^ " all triangles CCW & valid indices", allValid);
      check (label ^ " triangle count", countOk);
      check (label ^ " area conservation < 1e-11", approx 1.0e~11 (!sumArea, expArea))
    end

  fun degenerateTests () =
    let
      val emptyPoly : M.polygon_with_holes = {
        exterior = Vector.fromList [],
        holes = Vector.fromList []
      }
      val onePoly : M.polygon_with_holes = {
        exterior = Vector.fromList [G.pt (1.0, 2.0)],
        holes = Vector.fromList []
      }
      val twoPoly : M.polygon_with_holes = {
        exterior = Vector.fromList [G.pt (0.0, 0.0), G.pt (3.0, 4.0)],
        holes = Vector.fromList []
      }
      val colPoly : M.polygon_with_holes = {
        exterior = Vector.fromList [
          G.pt (0.0, 0.0), G.pt (1.0, 1.0), G.pt (2.0, 2.0), G.pt (3.0, 3.0)
        ],
        holes = Vector.fromList []
      }
      val dupPoly : M.polygon_with_holes = {
        exterior = Vector.fromList [G.pt (1.0, 1.0), G.pt (1.0, 1.0), G.pt (1.0, 1.0)],
        holes = Vector.fromList []
      }
    in
      check ("empty polygon -> 0 triangles",
        Vector.length (#triangles (M.triangulatePolygon emptyPoly)) = 0);
      check ("1-vertex polygon -> 0 triangles",
        Vector.length (#triangles (M.triangulatePolygon onePoly)) = 0);
      check ("2-vertex polygon -> 0 triangles",
        Vector.length (#triangles (M.triangulatePolygon twoPoly)) = 0);
      check ("collinear polygon -> 0 triangles",
        Vector.length (#triangles (M.triangulatePolygon colPoly)) = 0);
      check ("duplicate-vertex degenerate -> 0 triangles",
        Vector.length (#triangles (M.triangulatePolygon dupPoly)) = 0)
    end

  fun simpleShapesAndNormalizationTests () =
    let
      val sqCcw = Vector.fromList [
        G.pt (0.0, 0.0), G.pt (4.0, 0.0), G.pt (4.0, 4.0), G.pt (0.0, 4.0)
      ]
      val sqCw = Vector.fromList (List.rev (Vector.foldr op:: [] sqCcw))

      (* Regular 12-gon *)
      val dodecagon = Vector.tabulate (12, fn i =>
        let val ang = 2.0 * Math.pi * Real.fromInt i / 12.0
        in G.pt (5.0 * Math.cos ang, 5.0 * Math.sin ang) end)

      (* Concave L-shape and U-shape *)
      val lShape = Vector.fromList [
        G.pt (0.0, 0.0), G.pt (6.0, 0.0), G.pt (6.0, 2.0),
        G.pt (2.0, 2.0), G.pt (2.0, 6.0), G.pt (0.0, 6.0)
      ]
      val uShape = Vector.fromList [
        G.pt (0.0, 0.0), G.pt (8.0, 0.0), G.pt (8.0, 6.0), G.pt (6.0, 6.0),
        G.pt (6.0, 2.0), G.pt (2.0, 2.0), G.pt (2.0, 6.0), G.pt (0.0, 6.0)
      ]

      (* 5-tooth comb polygon *)
      val comb = Vector.fromList [
        G.pt (0.0, 0.0), G.pt (10.0, 0.0), G.pt (10.0, 5.0), G.pt (9.0, 5.0),
        G.pt (9.0, 1.0), G.pt (8.0, 1.0), G.pt (8.0, 5.0), G.pt (7.0, 5.0),
        G.pt (7.0, 1.0), G.pt (6.0, 1.0), G.pt (6.0, 5.0), G.pt (5.0, 5.0),
        G.pt (5.0, 1.0), G.pt (4.0, 1.0), G.pt (4.0, 5.0), G.pt (3.0, 5.0),
        G.pt (3.0, 1.0), G.pt (2.0, 1.0), G.pt (2.0, 5.0), G.pt (0.0, 5.0)
      ]

      (* 6-pointed star polygon *)
      val star12 = Vector.tabulate (12, fn i =>
        let
          val ang = 2.0 * Math.pi * Real.fromInt i / 12.0
          val r = if i mod 2 = 0 then 6.0 else 2.2
        in
          G.pt (r * Math.cos ang, r * Math.sin ang)
        end)

      (* Square with collinear boundary vertices on all 4 edges *)
      val collinearSq = Vector.fromList [
        G.pt (0.0, 0.0), G.pt (1.0, 0.0), G.pt (2.5, 0.0), G.pt (4.0, 0.0),
        G.pt (4.0, 1.5), G.pt (4.0, 4.0),
        G.pt (3.0, 4.0), G.pt (1.0, 4.0), G.pt (0.0, 4.0),
        G.pt (0.0, 2.0)
      ]
    in
      verifyTriangulation ("square CCW", {exterior = sqCcw, holes = Vector.fromList []}, true, SOME 2);
      verifyTriangulation ("square CW normalized", {exterior = sqCw, holes = Vector.fromList []}, true, SOME 2);
      verifyTriangulation ("regular 12-gon", {exterior = dodecagon, holes = Vector.fromList []}, true, SOME 10);
      verifyTriangulation ("concave L-shape", {exterior = lShape, holes = Vector.fromList []}, true, SOME 4);
      verifyTriangulation ("concave U-shape", {exterior = uShape, holes = Vector.fromList []}, true, SOME 6);
      verifyTriangulation ("5-tooth comb", {exterior = comb, holes = Vector.fromList []}, true, SOME 18);
      verifyTriangulation ("6-point star", {exterior = star12, holes = Vector.fromList []}, true, SOME 10);
      verifyTriangulation ("collinear boundary square", {exterior = collinearSq, holes = Vector.fromList []}, true, NONE)
    end

  fun holesAndEberlyBridgeTests () =
    let
      val outer10 = Vector.fromList [
        G.pt (0.0, 0.0), G.pt (10.0, 0.0), G.pt (10.0, 10.0), G.pt (0.0, 10.0)
      ]
      val outer10Cw = Vector.fromList (List.rev (Vector.foldr op:: [] outer10))

      (* Single hole in both CW and CCW input orders *)
      val holeCw = Vector.fromList [
        G.pt (3.0, 3.0), G.pt (3.0, 7.0), G.pt (7.0, 7.0), G.pt (7.0, 3.0)
      ]
      val holeCcw = Vector.fromList [
        G.pt (3.0, 3.0), G.pt (7.0, 3.0), G.pt (7.0, 7.0), G.pt (3.0, 7.0)
      ]

      (* Multiple disjoint diagonal holes *)
      val diagHoles = Vector.fromList [
        Vector.fromList [G.pt (1.0, 1.0), G.pt (1.0, 3.0), G.pt (3.0, 3.0), G.pt (3.0, 1.0)],
        Vector.fromList [G.pt (2.5, 4.0), G.pt (2.5, 6.5), G.pt (5.5, 6.5), G.pt (5.5, 4.0)],
        Vector.fromList [G.pt (6.0, 7.0), G.pt (6.0, 9.0), G.pt (9.0, 9.0), G.pt (9.0, 7.0)],
        Vector.fromList [G.pt (7.0, 1.0), G.pt (7.0, 3.5), G.pt (9.0, 3.5), G.pt (9.0, 1.0)]
      ]

      (* Hole with collinear vertices *)
      val collinearHole = Vector.fromList [
        G.pt (2.0, 2.0), G.pt (2.0, 5.0), G.pt (2.0, 8.0),
        G.pt (5.0, 8.0), G.pt (8.0, 8.0), G.pt (8.0, 2.0)
      ]

      (* Hole touching exterior at a single vertex (5, 0) *)
      val vertexTouchHole = Vector.fromList [
        G.pt (5.0, 0.0), G.pt (3.0, 4.0), G.pt (7.0, 4.0)
      ]

      (* Two adjacent holes sharing a vertex (5, 5) *)
      val adjacentCornerHoles = Vector.fromList [
        Vector.fromList [G.pt (2.0, 2.0), G.pt (2.0, 5.0), G.pt (5.0, 5.0), G.pt (5.0, 2.0)],
        Vector.fromList [G.pt (5.0, 5.0), G.pt (5.0, 8.0), G.pt (8.0, 8.0), G.pt (8.0, 5.0)]
      ]

      (* Nested frame-inside-hole: outer frame [0,12]^2 \ [2,10]^2 and inner island [4,8]^2 \ [5,7]^2 *)
      val outerRing = Vector.fromList [
        G.pt (0.0, 0.0), G.pt (12.0, 0.0), G.pt (12.0, 12.0), G.pt (0.0, 12.0)
      ]
      val outerRingHole = Vector.fromList [
        G.pt (2.0, 2.0), G.pt (2.0, 10.0), G.pt (10.0, 10.0), G.pt (10.0, 2.0)
      ]
      val innerRing = Vector.fromList [
        G.pt (4.0, 4.0), G.pt (8.0, 4.0), G.pt (8.0, 8.0), G.pt (4.0, 8.0)
      ]
      val innerRingHole = Vector.fromList [
        G.pt (5.0, 5.0), G.pt (5.0, 7.0), G.pt (7.0, 7.0), G.pt (7.0, 5.0)
      ]

      (* Eberly reflex-bridge Case 1:
         Rightmost hole vertex M=(4,3); +x ray hits edge (12,0)->(8,6) at I=(10,3) with P=(12,0).
         Exterior reflex vertex R=(8,2.5) lies inside triangle (M, I, P) and blocks segment M->P. *)
      val eberly1 : M.polygon_with_holes = {
        exterior = Vector.fromList [
          G.pt (0.0, 0.0), G.pt (7.0, 0.0), G.pt (8.0, 2.5), G.pt (12.0, 0.0),
          G.pt (8.0, 6.0), G.pt (12.0, 12.0), G.pt (0.0, 12.0)
        ],
        holes = Vector.fromList [
          Vector.fromList [G.pt (2.0, 1.0), G.pt (2.0, 3.0), G.pt (4.0, 3.0), G.pt (4.0, 1.0)]
        ]
      }

      (* Eberly reflex-bridge Case 2:
         Two reflex spikes (6.5, 2.6) and (9.5, 1.8) inside triangle (M=(4,3), I=(10,3), P=(12,0));
         (6.5, 2.6) has smaller angle to +x ray and must be selected instead of (9.5, 1.8) or P. *)
      val eberly2 : M.polygon_with_holes = {
        exterior = Vector.fromList [
          G.pt (0.0, 0.0),
          G.pt (5.5, 0.0), G.pt (6.5, 2.6), G.pt (7.5, 0.0),
          G.pt (8.5, 0.0), G.pt (9.5, 1.8), G.pt (10.5, 0.0),
          G.pt (12.0, 0.0), G.pt (8.0, 6.0), G.pt (12.0, 12.0), G.pt (0.0, 12.0)
        ],
        holes = Vector.fromList [
          Vector.fromList [G.pt (2.0, 1.0), G.pt (2.0, 3.0), G.pt (4.0, 3.0), G.pt (4.0, 1.0)]
        ]
      }
    in
      verifyTriangulation ("single hole CCW/CW", {exterior = outer10, holes = Vector.fromList [holeCw]}, true, SOME 8);
      verifyTriangulation ("CW exterior + CCW hole normalized", {exterior = outer10Cw, holes = Vector.fromList [holeCcw]}, true, SOME 8);
      verifyTriangulation ("4 diagonal holes", {exterior = outer10, holes = diagHoles}, true, SOME 26);
      verifyTriangulation ("collinear hole edges", {exterior = outer10, holes = Vector.fromList [collinearHole]}, true, NONE);
      verifyTriangulation ("hole touching exterior vertex", {exterior = outer10, holes = Vector.fromList [vertexTouchHole]}, false, NONE);
      verifyTriangulation ("adjacent corner-sharing holes", {exterior = outer10, holes = adjacentCornerHoles}, false, NONE);
      verifyTriangulation ("nested frame outer", {exterior = outerRing, holes = Vector.fromList [outerRingHole]}, true, SOME 8);
      verifyTriangulation ("nested frame inner", {exterior = innerRing, holes = Vector.fromList [innerRingHole]}, true, SOME 8);
      verifyTriangulation ("Eberly reflex-bridge single spike", eberly1, true, SOME 11);
      verifyTriangulation ("Eberly reflex-bridge double spike", eberly2, true, SOME 15)
    end

  fun runProp (name, seedW, testsN, prop) =
    let
      val cfg : Check.config = {
        seed = SOME seedW, tests = testsN, maxSize = 20,
        maxDiscards = 300, maxShrinks = 200, exhaustiveBelow = 0, smallScope = 10
      }
      val res = Check.check cfg name prop
    in
      if Check.passed res then check (name, true)
      else Expect.fail (Check.report name res)
    end

  fun genReal (lo, hi) : real Gen.gen =
    Gen.map (fn k => lo + (hi - lo) * (Real.fromInt k / 10000.0)) (Gen.intRange (0, 10000))

  fun makeStarRing (cx : real, cy : real, radii : real list, revOrder : bool) : G.point vector =
    let
      val n = List.length radii
      val pts = ListPair.map (fn (i, r) =>
        let val ang = 2.0 * Math.pi * Real.fromInt i / Real.fromInt n
        in G.pt (cx + r * Math.cos ang, cy + r * Math.sin ang) end)
        (List.tabulate (n, fn i => i), radii)
    in
      Vector.fromList (if revOrder then List.rev pts else pts)
    end

  fun lawStarAndHolesEarcut () =
    let
      val genExtRadii = Gen.listOf (Gen.intRange (5, 16)) (genReal (4.5, 9.0))
      val genHole1Radii = Gen.listOf (Gen.intRange (3, 7)) (genReal (0.6, 1.3))
      val genHole2Radii = Gen.listOf (Gen.intRange (3, 7)) (genReal (0.6, 1.3))
      val gen = Gen.pair (
        Gen.pair (genExtRadii, Gen.intRange (0, 2)),
        Gen.pair (Gen.pair (genHole1Radii, genHole2Radii),
                  Gen.triple (Gen.bool, Gen.bool, Gen.bool)))
      fun show ((ext, nh), ((h1, h2), _)) =
        "nExt=" ^ Int.toString (List.length ext) ^ " nHoles=" ^ Int.toString nh
        ^ " nH1=" ^ Int.toString (List.length h1) ^ " nH2=" ^ Int.toString (List.length h2)
    in
      runProp ("earcut-ccw-and-area-conservation", 0w2101, 200,
        Prop.forAllGen (gen, show) (fn ((extR, nHoles), ((h1R, h2R), (revExt, revH1, revH2))) =>
          let
            val extRing = makeStarRing (0.0, 0.0, extR, revExt)
            val holes =
              if nHoles = 0 then Vector.fromList []
              else if nHoles = 1 then
                Vector.fromList [makeStarRing (0.0, 0.0, h1R, revH1)]
              else
                Vector.fromList [
                  makeStarRing (~1.8, ~0.2, h1R, revH1),
                  makeStarRing (1.8, 0.3, h2R, revH2)
                ]
            val poly : M.polygon_with_holes = {exterior = extRing, holes = holes}
            val {points, triangles} = M.triangulatePolygon poly
            val nv = Vector.length points
            val nt = Vector.length triangles
            val expArea = polyWithHolesArea poly
            val sumArea = ref 0.0
            val trisOk =
              Vector.foldl (fn ((i0, i1, i2), ok) =>
                if i0 < 0 orelse i0 >= nv orelse i1 < 0 orelse i1 >= nv orelse i2 < 0 orelse i2 >= nv then
                  false
                else if i0 = i1 orelse i1 = i2 orelse i2 = i0 then
                  false
                else
                  let
                    val a = Vector.sub (points, i0)
                    val b = Vector.sub (points, i1)
                    val c = Vector.sub (points, i2)
                    val o2 = M.orient2d (a, b, c)
                    val () = sumArea := !sumArea + 0.5 * o2
                    val cent = G.pt ((#x a + #x b + #x c) / 3.0, (#y a + #y b + #y c) / 3.0)
                    val insideOk =
                      case M.pointInPolygonWithHoles (poly, cent) of
                        M.Inside => true
                      | _ => false
                  in
                    ok andalso o2 > 0.0 andalso insideOk
                  end) true triangles
            val expTris = Vector.length extRing
                        + Vector.foldl (fn (h, acc) => acc + Vector.length h) 0 holes
                        + 2 * Vector.length holes - 2
          in
            Prop.holds (
              trisOk
              andalso nt = expTris
              andalso approx 1.0e~11 (!sumArea, expArea))
          end))
    end

  fun robustnessRegressions () =
    let
      (* Asymmetric self-intersecting bowtie exercises cureLocalIntersections fallback. *)
      val bowtie : M.polygon_with_holes = {
        exterior = Vector.fromList [
          G.pt (0.0, 0.0), G.pt (6.0, 4.0), G.pt (6.0, 0.0), G.pt (0.0, 2.0)
        ],
        holes = Vector.fromList []
      }
      val {points = bPts, triangles = bTris} = M.triangulatePolygon bowtie
      val bNv = Vector.length bPts
      val bowtieValid =
        Vector.foldl (fn ((i0, i1, i2), ok) =>
          ok andalso i0 >= 0 andalso i0 < bNv
          andalso i1 >= 0 andalso i1 < bNv
          andalso i2 >= 0 andalso i2 < bNv
          andalso M.orient2d (Vector.sub (bPts, i0), Vector.sub (bPts, i1), Vector.sub (bPts, i2)) > 0.0)
          true bTris

      (* Hole whose rightmost vertex coincides with an exterior vertex while its
         outgoing edge lies collinear with an exterior edge (exercises disambiguateNode prevOf fallback). *)
      val touchCollinear : M.polygon_with_holes = {
        exterior = Vector.fromList [
          G.pt (0.0, 0.0), G.pt (10.0, 0.0), G.pt (10.0, 10.0), G.pt (0.0, 10.0)
        ],
        holes = Vector.fromList [
          Vector.fromList [G.pt (10.0, 0.0), G.pt (6.0, 0.0), G.pt (6.0, 4.0)]
        ]
      }
    in
      check ("self-intersecting bowtie terminates with valid CCW triangles",
             bowtieValid andalso Vector.length bTris >= 1);
      verifyTriangulation ("touching hole with collinear edge", touchCollinear, false, NONE)
    end

  val tests =
    Test.describe "geom2d/earcut"
      [Test.it "degenerate-polygons" degenerateTests,
       Test.it "simple-shapes-and-normalization" simpleShapesAndNormalizationTests,
       Test.it "holes-and-eberly-reflex-bridges" holesAndEberlyBridgeTests,
       Test.it "law-star-and-holes-earcut" lawStarAndHolesEarcut,
       Test.it "robustness-regressions" robustnessRegressions]
end

structure Geom2dEarcutTestsMain =
  Main (struct val name = "geom2d/earcut" val tests = Geom2dEarcutTests.tests end)
val () = Geom2dEarcutTestsMain.main ()
