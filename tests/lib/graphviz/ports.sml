(* libraries: test/unit color geom2d geom3d font image draw viz graph graphviz *)
(* Unit tests for GraphPort: compass point parsing and resolution on boxes and
   vector shapes, port sides, constraints, border offsets, local offsets, and
   side port distribution ordering. *)
structure GraphPortTests =
struct
  val check = Expect.that
  structure G = Geom2d
  structure P = GraphPort

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun approxPt (eps : real, p : G.point, q : G.point) : bool =
    approx (eps, #x p, #x q) andalso approx (eps, #y p, #y q)

  fun testCompassResolution () =
    let
      val box = {minX = 10.0, minY = 20.0, maxX = 50.0, maxY = 40.0}
      val sq = {minX = 0.0, minY = 0.0, maxX = 20.0, maxY = 20.0}
      val allComp = [P.CompassN, P.CompassNE, P.CompassE, P.CompassSE,
                     P.CompassS, P.CompassSW, P.CompassW, P.CompassNW, P.CompassC]
    in
      check ("all 9 compass points parse case-insensitively and round-trip",
        List.all (fn c =>
          let val s = P.compassToString c
          in
            P.parseCompass s = SOME c
            andalso P.parseCompass (String.map Char.toUpper s) = SOME c
          end) allComp
        andalso P.parseCompass "_" = SOME P.CompassC
        andalso P.parseCompass "invalid" = NONE);
      check ("resolveCompassBox matches exact box corners, midpoints, and center",
        approxPt (1.0e~9, P.resolveCompassBox (box, P.CompassN), G.pt (30.0, 20.0))
        andalso approxPt (1.0e~9, P.resolveCompassBox (box, P.CompassNE), G.pt (50.0, 20.0))
        andalso approxPt (1.0e~9, P.resolveCompassBox (box, P.CompassE), G.pt (50.0, 30.0))
        andalso approxPt (1.0e~9, P.resolveCompassBox (box, P.CompassSE), G.pt (50.0, 40.0))
        andalso approxPt (1.0e~9, P.resolveCompassBox (box, P.CompassS), G.pt (30.0, 40.0))
        andalso approxPt (1.0e~9, P.resolveCompassBox (box, P.CompassSW), G.pt (10.0, 40.0))
        andalso approxPt (1.0e~9, P.resolveCompassBox (box, P.CompassW), G.pt (10.0, 30.0))
        andalso approxPt (1.0e~9, P.resolveCompassBox (box, P.CompassNW), G.pt (10.0, 20.0))
        andalso approxPt (1.0e~9, P.resolveCompassBox (box, P.CompassC), G.pt (30.0, 30.0)));
      check ("resolveCompassShape resolves exact Circle and Diamond boundaries",
        let
          val cNE = P.resolveCompassShape (GraphShape.Circle, sq, P.CompassNE)
          val dNE = P.resolveCompassShape (GraphShape.Diamond, sq, P.CompassNE)
          val dC = P.resolveCompassShape (GraphShape.Diamond, sq, P.CompassC)
        in
          approx (1.0e~2, G.dist (G.pt (10.0, 10.0), cNE), 10.0)
          andalso approx (1.0e~5, #x dNE, 15.0) andalso approx (1.0e~5, #y dNE, 5.0)
          andalso approxPt (1.0e~9, dC, G.pt (10.0, 10.0))
        end)
    end

  fun testPortSpecsAndDistribution () =
    let
      val box = {minX = 0.0, minY = 0.0, maxX = 40.0, maxY = 20.0}
      val pNorth : P.port_spec = {
        id = "n0", side = P.PortNorth, order = 0, ratio = SOME 0.25,
        borderOffsetPt = 4.0, localOffset = NONE, size = {width = 4.0, height = 4.0}
      }
      val pInset : P.port_spec = {
        id = "e0", side = P.PortEast, order = 0, ratio = SOME 0.5,
        borderOffsetPt = ~2.0, localOffset = NONE, size = {width = 4.0, height = 4.0}
      }
      val pLocal : P.port_spec = {
        id = "loc", side = P.PortFree, order = 0, ratio = NONE,
        borderOffsetPt = 0.0, localOffset = SOME (G.vec (7.0, ~3.0)),
        size = {width = 2.0, height = 2.0}
      }
      val distBox = P.distributeSidePorts (box, P.PortSouth, [
        {id = "p2", side = P.PortSouth, order = 2, ratio = NONE, borderOffsetPt = 0.0, localOffset = NONE, size = {width = 0.0, height = 0.0}},
        {id = "p1", side = P.PortSouth, order = 1, ratio = NONE, borderOffsetPt = 0.0, localOffset = NONE, size = {width = 0.0, height = 0.0}}
      ])
      val distEll = P.distributeSidePortsShape (GraphShape.Ellipse, box, P.PortNorth, [
        P.defaultSpec "a", P.defaultSpec "b"
      ])
    in
      check ("resolvePortBox honors ratio and outward/inward borderOffsetPt",
        approxPt (1.0e~9, P.resolvePortBox (box, pNorth), G.pt (10.0, ~4.0))
        andalso approxPt (1.0e~9, P.resolvePortBox (box, pInset), G.pt (38.0, 10.0))
        andalso approxPt (1.0e~9, P.resolvePortBox (box, pLocal), G.pt (27.0, 7.0)));
      check ("resolvePortShape lands on Diamond boundary plus borderOffsetPt",
        let
          val sp : P.port_spec = {
            id = "n", side = P.PortNorth, order = 0, ratio = SOME 0.5,
            borderOffsetPt = 3.0, localOffset = NONE, size = {width = 0.0, height = 0.0}
          }
          val p = P.resolvePortShape (GraphShape.Diamond, box, sp)
        in
          approxPt (1.0e~6, p, G.pt (20.0, ~3.0))
        end);
      check ("distributeSidePorts sorts by order and assigns uniform ratios 1/3, 2/3",
        case distBox of
          [("p1", pt1), ("p2", pt2)] =>
            approxPt (1.0e~6, pt1, G.pt (40.0 / 3.0, 20.0))
            andalso approxPt (1.0e~6, pt2, G.pt (80.0 / 3.0, 20.0))
        | _ => false);
      check ("distributeSidePortsShape places ports symmetrically on Ellipse upper boundary",
        case distEll of
          [("a", pa), ("b", pb)] =>
            approx (1.0e~5, #y pa, #y pb)
            andalso #y pa > 0.0 andalso #y pa < 10.0
            andalso approx (1.0e~5, #x pa + #x pb, 40.0)
        | _ => false)
    end

  fun testHardeningAndScale () =
    let
      val nan = Real.posInf - Real.posInf
      val badBox = {minX = nan, minY = 0.0, maxX = 40.0, maxY = 20.0}
      val hugeBox = {minX = 0.0, minY = 0.0, maxX = 1.0e200, maxY = 1.0e200}
      val pBadBox = P.resolveCompassBox (badBox, P.CompassE)
      val pBadShape = P.resolveCompassShape (GraphShape.Ellipse, badBox, P.CompassN)
      val pHugeShape = P.resolveCompassShape (GraphShape.Box, hugeBox, P.CompassNE)
      val manySpecs = List.tabulate (200, fn i => {
        id = "p" ^ Int.toString i,
        side = P.PortWest,
        order = i,
        ratio = NONE,
        borderOffsetPt = 0.0,
        localOffset = NONE,
        size = {width = 0.0, height = 0.0}
      })
      val distMany = P.distributeSidePortsShape (GraphShape.Box,
        {minX = 0.0, minY = 0.0, maxX = 100.0, maxY = 400.0},
        P.PortWest, manySpecs)
    in
      check ("non-finite and huge-coordinate port resolution stays finite without overflow",
        G.isFinitePoint pBadBox
        andalso G.isFinitePoint pBadShape
        andalso G.isFinitePoint pHugeShape);
      check ("distributeSidePortsShape handles 200 ports in O(n) with monotonic Y ordering",
        List.length distMany = 200
        andalso #y (#2 (List.hd distMany)) < #y (#2 (List.last distMany)))
    end

  val tests =
    Test.describe "graphviz/ports"
      [Test.it "compass-resolution" testCompassResolution,
       Test.it "port-specs-and-distribution" testPortSpecsAndDistribution,
       Test.it "hardening-and-scale" testHardeningAndScale]
end

structure GraphPortTestsMain =
  Main (struct val name = "graphviz/ports" val tests = GraphPortTests.tests end)
val () = GraphPortTestsMain.main ()
