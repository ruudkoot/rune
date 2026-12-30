(* libraries: test/unit graph geom2d gis gis/network *)
(* Unit tests for GeoMapMatch (Newson & Krumm 2009 HMM Viterbi GPS map-matching
   over coordinate vectors under 15 m Gaussian jitter, parallel roads, bridges,
   and connectivity breaks) (docs/plans/lib/gis.md, M16). *)
structure GisMapMatchTests =
struct
  val check = Expect.that
  val raises = Expect.raises
  structure E = GisError
  structure G = GeoGeom
  structure GN = GeoNetwork
  structure GM = GeoMapMatch

  fun isCode code (E.GisError {code = c, ...}) = c = code
    | isCode _ _ = false

  (* Deterministic Box-Muller Gaussian generator for 15 m synthetic GPS noise. *)
  fun gaussianNoisePairs (seed0 : int, count : int, sigmaMeters : real) : (real * real) list =
    let
      val m = 2147483647
      val a = 48271
      val q = m div a
      val r = m mod a
      fun nextU s =
        let
          val hi = s div q
          val lo = s mod q
          val t = a * lo - r * hi
          val ns = if t > 0 then t else t + m
        in
          (Real.fromInt ns / Real.fromInt m, ns)
        end
      fun loop (i, s, acc) =
        if i >= count then List.rev acc
        else
          let
            val (u1raw, s1) = nextU s
            val (u2, s2) = nextU s1
            val u1 = Real.max (1.0e~9, u1raw)
            val mag = sigmaMeters * Math.sqrt (~2.0 * Math.ln u1)
            val th = 2.0 * Math.pi * u2
            val dxMeters = mag * Math.cos th
            val dyMeters = mag * Math.sin th
            (* Clamp extreme 3-sigma tails to 25 m so test observations remain within road corridor *)
            val dLon = Real.max (~25.0, Real.min (25.0, dxMeters)) / 111320.0
            val dLat = Real.max (~25.0, Real.min (25.0, dyMeters)) / 110574.0
          in
            loop (i + 1, s2, (dLon, dLat) :: acc)
          end
    in
      loop (0, seed0, [])
    end

  fun testNoisyGpxTraceRecovery () =
    let
      (* Z-shaped multi-road network:
         West-to-East (0.000, 0.000) -> (0.004, 0.000)
         South-to-North (0.004, 0.000) -> (0.004, 0.004)
         West-to-East (0.004, 0.004) -> (0.008, 0.004)
         Plus distractor cross-streets at (0.004, 0.000) -> (0.008, 0.000) and (0.000, 0.004) -> (0.004, 0.004). *)
      val lMain1 = G.lineString (Vector.fromList [G.xy (0.000, 0.000), G.xy (0.008, 0.000)])
      val lMain2 = G.lineString (Vector.fromList [G.xy (0.004, 0.000), G.xy (0.004, 0.004)])
      val lMain3 = G.lineString (Vector.fromList [G.xy (0.000, 0.004), G.xy (0.008, 0.004)])
      fun attrsNamed nm : GN.edge_attrs = {
        name = SOME nm, roadClass = SOME "residential", oneway = false,
        maxSpeedKmh = SOME 40.0, access = true, tags = []
      }
      val net = GN.fromGeoms [
        (lMain1, attrsNamed "South St"),
        (lMain2, attrsNamed "Mid Ave"),
        (lMain3, attrsNamed "North St")
      ]

      (* Ground-truth trajectory samples along South St -> Mid Ave -> North St *)
      val truth = [
        (0.0005, 0.0000), (0.0015, 0.0000), (0.0025, 0.0000), (0.0035, 0.0000),
        (0.0040, 0.0008), (0.0040, 0.0018), (0.0040, 0.0028), (0.0040, 0.0036),
        (0.0046, 0.0040), (0.0056, 0.0040), (0.0066, 0.0040), (0.0076, 0.0040)
      ]
      val noise = gaussianNoisePairs (12345, length truth, 15.0)
      val coords = Vector.fromList (ListPair.map (fn ((lon, lat), (dl, dlat)) =>
        G.xy (lon + dl, lat + dlat)) (truth, noise))
      val opts : GM.match_options = {
        sigmaZMeters = 15.0,
        betaMeters = 10.0,
        candidateRadiusMeters = 60.0,
        maxCandidates = 16,
        breakOnUnreachable = true,
        respectTurnRestrictions = true
      }
      val res = GM.matchCoords net opts coords
    in
      check ("no unmatched points under 15 m jitter", List.null (#unmatchedIndices res));
      check ("single continuous matched segment", length (#segments res) = 1);
      case #segments res of
        [seg] =>
          let
            val roadNames = List.mapPartial (fn eid => #name (GN.edgeInfo (net, eid))) (#edges seg)
          in
            check ("all 12 GPS points snapped", length (#points seg) = 12);
            check ("recovered South St -> Mid Ave -> North St sequence",
              roadNames = ["South St", "Mid Ave", "North St"]);
            check ("matched distance realistic (~1200 m)",
              #distanceMeters seg > 1000.0 andalso #distanceMeters seg < 1400.0)
          end
      | _ => Expect.fail "expected 1 matched segment"
    end

  fun testParallelRoadsAmbiguity () =
    let
      (* Road A (South, continuous): (0.0, 0.0) -> (0.01, 0.0)
         Road B (North, 15 m parallel, broken into two disconnected dead-ends):
           (0.0, 0.000135) -> (0.004, 0.000135) and (0.006, 0.000135) -> (0.01, 0.000135)
         Even when middle points are jittered closer to Road B (~10 m north), HMM stays on Road A! *)
      val roadA = G.lineString (Vector.fromList [G.xy (0.0, 0.0), G.xy (0.01, 0.0)])
      val roadB1 = G.lineString (Vector.fromList [G.xy (0.0, 0.000135), G.xy (0.004, 0.000135)])
      val roadB2 = G.lineString (Vector.fromList [G.xy (0.006, 0.000135), G.xy (0.01, 0.000135)])
      val attrsA : GN.edge_attrs = {
        name = SOME "Throughway A", roadClass = SOME "primary", oneway = false,
        maxSpeedKmh = SOME 60.0, access = true, tags = []
      }
      val attrsB : GN.edge_attrs = {
        name = SOME "Frontage B", roadClass = SOME "service", oneway = false,
        maxSpeedKmh = SOME 20.0, access = true, tags = []
      }
      val net = GN.fromGeoms [(roadA, attrsA), (roadB1, attrsB), (roadB2, attrsB)]
      val trace = Vector.fromList [
        G.xy (0.001, 0.00001),
        G.xy (0.003, 0.00010),  (* closer to Road B1! *)
        G.xy (0.005, 0.00002),  (* in the gap of Road B *)
        G.xy (0.007, 0.00010),  (* closer to Road B2! *)
        G.xy (0.009, 0.00001)
      ]
      val res = GM.matchCoords net GM.defaultOptions trace
    in
      check ("parallel ambiguity produces 1 continuous segment", length (#segments res) = 1);
      case #segments res of
        [seg] =>
          check ("HMM locks onto continuous Throughway A across all points",
            List.all (fn eid => #name (GN.edgeInfo (net, eid)) = SOME "Throughway A") (#edges seg))
      | _ => Expect.fail "expected 1 segment"
    end

  fun testBridgeOverpassAmbiguity () =
    let
      (* Underpass N-S at layer=0, Overpass Bridge E-W at layer=1 crossing at (0.005, 0.005).
         Because layers differ, there is NO graph edge connecting bridge and underpass! *)
      val underpass = G.lineString (Vector.fromList [G.xy (0.005, 0.000), G.xy (0.005, 0.010)])
      val bridge = G.lineString (Vector.fromList [G.xy (0.000, 0.005), G.xy (0.010, 0.005)])
      val attrsUnder : GN.edge_attrs = {
        name = SOME "Underpass Rd", roadClass = SOME "secondary", oneway = false,
        maxSpeedKmh = SOME 50.0, access = true, tags = [("layer", "0")]
      }
      val attrsBridge : GN.edge_attrs = {
        name = SOME "Overpass Bridge", roadClass = SOME "primary", oneway = false,
        maxSpeedKmh = SOME 80.0, access = true, tags = [("bridge", "yes"), ("layer", "1")]
      }
      val net = GN.fromGeoms [(underpass, attrsUnder), (bridge, attrsBridge)]
      (* Trace moving E-W along bridge; point at crossing slightly closer to N-S line *)
      val trace = Vector.fromList [
        G.xy (0.002, 0.00501),
        G.xy (0.00501, 0.00505),  (* 1 m from underpass, 5 m from bridge! *)
        G.xy (0.008, 0.00501)
      ]
      val res = GM.matchCoords net GM.defaultOptions trace
    in
      check ("bridge crossing produces 1 continuous segment", length (#segments res) = 1);
      case #segments res of
        [seg] =>
          check ("HMM stays on Overpass Bridge and does not jump to Underpass",
            List.all (fn eid => #name (GN.edgeInfo (net, eid)) = SOME "Overpass Bridge") (#edges seg))
      | _ => Expect.fail "expected 1 segment"
    end

  fun testBreakOnUnreachableAndErrors () =
    let
      val r1 = G.lineString (Vector.fromList [G.xy (0.0, 0.0), G.xy (0.01, 0.0)])
      val net = GN.fromGeoms [(r1, GN.defaultEdgeAttrs)]
      (* Middle point 1 km off road (> 50m radius) splits into 2 matched segments *)
      val trace = Vector.fromList [
        G.xy (0.001, 0.00002),
        G.xy (0.003, 0.00002),
        G.xy (0.005, 0.01000),  (* unreachable outlier *)
        G.xy (0.007, 0.00002),
        G.xy (0.009, 0.00002)
      ]
      val res = GM.matchCoords net GM.defaultOptions trace
    in
      check ("outlier index 2 recorded as unmatched", #unmatchedIndices res = [2]);
      check ("breakOnUnreachable splits trace into 2 segments", length (#segments res) = 2);
      raises ("non-positive sigmaZ raises InvalidGeometry", isCode E.InvalidGeometry, fn () =>
        ignore (GM.matchCoords net {
          sigmaZMeters = 0.0, betaMeters = 6.0, candidateRadiusMeters = 50.0,
          maxCandidates = 8, breakOnUnreachable = true, respectTurnRestrictions = true
        } trace));
      raises ("non-finite trace coord raises InvalidGeometry", isCode E.InvalidGeometry, fn () =>
        ignore (GM.matchCoords net GM.defaultOptions (Vector.fromList [G.xy (0.0 / 0.0, 0.0)])));
      raises ("non-positive betaMeters raises InvalidGeometry", isCode E.InvalidGeometry, fn () =>
        ignore (GM.matchCoords net {
          sigmaZMeters = 4.07, betaMeters = 0.0, candidateRadiusMeters = 50.0,
          maxCandidates = 8, breakOnUnreachable = true, respectTurnRestrictions = true
        } trace));
      raises ("NaN sigmaZMeters raises InvalidGeometry", isCode E.InvalidGeometry, fn () =>
        ignore (GM.matchCoords net {
          sigmaZMeters = 0.0 / 0.0, betaMeters = 6.0, candidateRadiusMeters = 50.0,
          maxCandidates = 8, breakOnUnreachable = true, respectTurnRestrictions = true
        } trace))
    end

  fun testLongTraceLogSpaceNoUnderflowAndBridge () =
    let
      (* 250-point GPS trace verifies log-space Viterbi avoids floating-point underflow to 0.0/-inf *)
      val r1 = G.lineString (Vector.fromList [G.xy (0.0, 0.0), G.xy (0.10, 0.0)])
      val r2 = G.lineString (Vector.fromList [G.xy (0.0, 0.05), G.xy (0.01, 0.05)]) (* disconnected *)
      val net = GN.fromGeoms [(r1, GN.defaultEdgeAttrs), (r2, GN.defaultEdgeAttrs)]
      val longTrace = Vector.tabulate (250, fn i =>
        G.xy (0.0002 + Real.fromInt i * 0.00039, 0.00002))
      val resLong = GM.matchCoords net GM.defaultOptions longTrace

      (* Bridge disconnected components when breakOnUnreachable = false *)
      val bridgeOpts : GM.match_options = {
        sigmaZMeters = 5.0, betaMeters = 6.0, candidateRadiusMeters = 50.0,
        maxCandidates = 8, breakOnUnreachable = false, respectTurnRestrictions = true
      }
      val bridgeTrace = Vector.fromList [G.xy (0.002, 0.0), G.xy (0.002, 0.05)]
      val resBridge = GM.matchCoords net bridgeOpts bridgeTrace
    in
      check ("250-point trace has 1 segment, 0 unmatched, finite negative logProbability",
        List.null (#unmatchedIndices resLong)
        andalso length (#segments resLong) = 1
        andalso Real.isFinite (#logProbability resLong)
        andalso #logProbability resLong < 0.0);
      check ("breakOnUnreachable=false bridges disconnected roads into 1 segment with both endpoints",
        case #segments resBridge of
          [seg] => length (#points seg) = 2 andalso length (#edges seg) = 2 andalso length (#nodes seg) = 4
        | _ => false)
    end

  val tests =
    Test.describe "gis/network/map_match"
      [Test.it "noisy-gpx-trace-recovery" testNoisyGpxTraceRecovery,
       Test.it "parallel-roads-ambiguity" testParallelRoadsAmbiguity,
       Test.it "bridge-overpass-ambiguity" testBridgeOverpassAmbiguity,
       Test.it "break-on-unreachable-and-errors" testBreakOnUnreachableAndErrors,
       Test.it "long-trace-log-space-and-bridge" testLongTraceLogSpaceNoUnderflowAndBridge]
end

structure GisMapMatchMain = Main (struct val name = "gis/network/map_match" val tests = GisMapMatchTests.tests end)
val () = GisMapMatchMain.main ()
