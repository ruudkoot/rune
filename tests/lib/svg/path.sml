(* libraries: test/unit test/property random unicode encoding uri pretty compress xml xlink color geom2d css *)
(* SvgPath: state-machine parser for all 20 commands, packed signs/decimals and
   single-bit arc-flag torture tests, error diagnostics, compact formatter,
   coordinate/shorthand/arc algebra, shape constructors, Catmull-Rom splines,
   and QuickCheck round-trip & invariance laws. *)
structure SvgPathTests =
struct
  val check = Expect.that

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun approxPt (eps, p1 : Geom2d.point, p2 : Geom2d.point) =
    approx (eps, #x p1, #x p2) andalso approx (eps, #y p1, #y p2)

  fun approxBox (eps, b1 : Geom2d.box, b2 : Geom2d.box) =
    approx (eps, #minX b1, #minX b2) andalso approx (eps, #minY b1, #minY b2)
    andalso approx (eps, #maxX b1, #maxX b2) andalso approx (eps, #maxY b1, #maxY b2)

  fun approxBBox (eps, Geom2d.EmptyBox, Geom2d.EmptyBox) = true
    | approxBBox (eps, Geom2d.Box b1, Geom2d.Box b2) = approxBox (eps, b1, b2)
    | approxBBox _ = false

  fun approxSeg (eps, Geom2d.SegLine (a0, a1), Geom2d.SegLine (b0, b1)) =
        approxPt (eps, a0, b0) andalso approxPt (eps, a1, b1)
    | approxSeg (eps, Geom2d.SegQuad (a0, a1, a2), Geom2d.SegQuad (b0, b1, b2)) =
        approxPt (eps, a0, b0) andalso approxPt (eps, a1, b1) andalso approxPt (eps, a2, b2)
    | approxSeg (eps, Geom2d.SegCubic (a0, a1, a2, a3), Geom2d.SegCubic (b0, b1, b2, b3)) =
        approxPt (eps, a0, b0) andalso approxPt (eps, a1, b1)
        andalso approxPt (eps, a2, b2) andalso approxPt (eps, a3, b3)
    | approxSeg (eps, Geom2d.SegArc a, Geom2d.SegArc b) =
        approxPt (eps, #from a, #from b) andalso approxPt (eps, #to a, #to b)
        andalso approx (eps, #rx a, #rx b) andalso approx (eps, #ry a, #ry b)
        andalso approx (eps, #xAxisRotationDeg a, #xAxisRotationDeg b)
        andalso #largeArc a = #largeArc b andalso #sweep a = #sweep b
    | approxSeg _ = false

  fun approxSubpaths (eps, sp1 : Geom2d.segment list list, sp2 : Geom2d.segment list list) =
    List.length sp1 = List.length sp2
    andalso ListPair.all
      (fn (s1, s2) =>
        List.length s1 = List.length s2
        andalso ListPair.all (fn (a, b) => approxSeg (eps, a, b)) (s1, s2))
      (sp1, sp2)

  fun raisesPathErr (s : string) : int option =
    (ignore (SvgPath.parse s); NONE)
    handle SvgPath.PathError {offset, ...} => SOME offset

  (* ---- 1. All 20 commands and packed torture strings ---- *)

  fun parseAllCommandsAndTorture () =
    let
      val all20 =
        SvgPath.parse
          "M 1 2 m 3 4 L 5 6 l 7 8 H 9 h 10 V 11 v 12 C 1 2 3 4 5 6 c 1 2 3 4 5 6 S 7 8 9 10 s 7 8 9 10 Q 1 2 3 4 q 1 2 3 4 T 5 6 t 5 6 A 10 20 30 0 1 40 50 a 10 20 30 1 0 40 50 Z M 0 0 z"
      val arcTorture = SvgPath.parse "M0,0 a25,25-30 0150,-25"
      val packedLine = SvgPath.parse "M10-20l.5.3"
      val packedChain = SvgPath.parse "M10-20.5.3.4"
      val implicitM = SvgPath.parse "M 0 0 10 20 30 0"
      val implicitm = SvgPath.parse "m 10 20 5 -5 10 0"
      val multiArcPacked = SvgPath.parse "M0 0 A25 25 0 00-10-20 30 30 45 11.5.5 10 10-15 1050 60"
      val commaBeforeFlag = SvgPath.parse "M0 0 a25,25-30,0150,-25"
      val afterClose = SvgPath.parse "M 10 10 L 20 10 Z L 10 20 Z"
    in
      check ("empty string", List.null (SvgPath.parse ""));
      check ("whitespace only", List.null (SvgPath.parse " \t\n\r\f "));
      check ("all 20 commands parsed", List.length all20 = 21);
      check ("packed arc flag torture 'M0,0 a25,25-30 0150,-25'",
             case arcTorture of
               [SvgPath.MoveTo {rel = false, pt = p0},
                SvgPath.ArcTo {rel = true, rx, ry, xAxisRotation, largeArc, sweep, pt}] =>
                 approxPt (1.0e~12, p0, Geom2d.pt (0.0, 0.0))
                 andalso approx (1.0e~12, rx, 25.0)
                 andalso approx (1.0e~12, ry, 25.0)
                 andalso approx (1.0e~12, xAxisRotation, ~30.0)
                 andalso not largeArc andalso sweep
                 andalso approxPt (1.0e~12, pt, Geom2d.pt (50.0, ~25.0))
             | _ => false);
      check ("packed sign + chained decimals 'M10-20l.5.3'",
             case packedLine of
               [SvgPath.MoveTo {rel = false, pt = p0}, SvgPath.LineTo {rel = true, pt = p1}] =>
                 approxPt (1.0e~12, p0, Geom2d.pt (10.0, ~20.0))
                 andalso approxPt (1.0e~12, p1, Geom2d.pt (0.5, 0.3))
             | _ => false);
      check ("packed implicit L 'M10-20.5.3.4'",
             case packedChain of
               [SvgPath.MoveTo {rel = false, pt = p0}, SvgPath.LineTo {rel = false, pt = p1}] =>
                 approxPt (1.0e~12, p0, Geom2d.pt (10.0, ~20.5))
                 andalso approxPt (1.0e~12, p1, Geom2d.pt (0.3, 0.4))
             | _ => false);
      check ("'M10-20.5.3' has 3 numbers -> truncated implicit L PathError",
             isSome (raisesPathErr "M10-20.5.3"));
      check ("implicit L after M",
             case implicitM of
               [SvgPath.MoveTo {rel = false, ...},
                SvgPath.LineTo {rel = false, pt = p1},
                SvgPath.LineTo {rel = false, pt = p2}] =>
                 approxPt (1.0e~12, p1, Geom2d.pt (10.0, 20.0))
                 andalso approxPt (1.0e~12, p2, Geom2d.pt (30.0, 0.0))
             | _ => false);
      check ("implicit l after m",
             case implicitm of
               [SvgPath.MoveTo {rel = true, pt = p0},
                SvgPath.LineTo {rel = true, pt = p1},
                SvgPath.LineTo {rel = true, pt = p2}] =>
                 approxPt (1.0e~12, p0, Geom2d.pt (10.0, 20.0))
                 andalso approxPt (1.0e~12, p1, Geom2d.pt (5.0, ~5.0))
                 andalso approxPt (1.0e~12, p2, Geom2d.pt (10.0, 0.0))
             | _ => false);
      check ("multi-arc packed flags 00 / 11 / 10",
             case multiArcPacked of
               [SvgPath.MoveTo _,
                SvgPath.ArcTo {largeArc = false, sweep = false, pt = p1, ...},
                SvgPath.ArcTo {largeArc = true, sweep = true, pt = p2, ...},
                SvgPath.ArcTo {xAxisRotation = rot3, largeArc = true, sweep = false, pt = p3, ...}] =>
                 approxPt (1.0e~12, p1, Geom2d.pt (~10.0, ~20.0))
                 andalso approxPt (1.0e~12, p2, Geom2d.pt (0.5, 0.5))
                 andalso approx (1.0e~12, rot3, ~15.0)
                 andalso approxPt (1.0e~12, p3, Geom2d.pt (50.0, 60.0))
             | _ => false);
      check ("comma before packed flags",
             case commaBeforeFlag of
               [SvgPath.MoveTo _, SvgPath.ArcTo {largeArc = false, sweep = true, pt, ...}] =>
                 approxPt (1.0e~12, pt, Geom2d.pt (50.0, ~25.0))
             | _ => false);
      check ("command after Z starts subpath at previous start",
             List.length (SvgPath.toSubpaths afterClose) = 2)
    end

  (* ---- 2. Malformed syntax rejection ---- *)

  fun parseErrors () =
    let
      fun expectErr (label, s) =
        check ("rejects " ^ label, isSome (raisesPathErr s))
    in
      check ("non-M first command offset 0", raisesPathErr "L 10 20" = SOME 0);
      check ("non-M first command offset after wsp", raisesPathErr "  Z" = SOME 2);
      expectErr ("bare arc without M", "a25,25-30 0150,-25");
      expectErr ("truncated M", "M 10");
      expectErr ("empty H", "M 0 0 H");
      expectErr ("truncated C", "M 0 0 C 1 2 3 4 5");
      expectErr ("truncated S", "M 0 0 S 1 2 3");
      expectErr ("truncated Q", "M 0 0 Q 1 2 3");
      expectErr ("truncated T", "M 0 0 T 1");
      expectErr ("truncated A missing sweep", "M 0 0 A 10 10 0 0");
      expectErr ("truncated A missing y", "M 0 0 A 10 10 0 0 1 20");
      expectErr ("invalid large-arc flag '2'", "M 0 0 A 10 10 0 2 1 20 0");
      expectErr ("invalid sweep flag '2'", "M 0 0 A 10 10 0 0 2 20 0");
      expectErr ("invalid flag letter", "M 0 0 A 10 10 0 x 1 20 0");
      expectErr ("unexpected command X", "M 0 0 X 10");
      expectErr ("numbers after Z", "M 0 0 Z 10 20");
      expectErr ("SML tilde sign", "M ~10 20");
      expectErr ("comma directly after M", "M, 10 20");
      expectErr ("double comma", "M 10,,20");
      expectErr ("trailing comma at EOF", "M 10 20,");
      expectErr ("trailing comma before L", "M 10 20, L 30 40");
      expectErr ("comma after Z", "M 0 0 Z,");
      expectErr ("overflow number 1e309", "M 0 0 L 1e309 0")
    end

  (* ---- 3. Formatting, shorthands, reflection resets, arcsToCubics ---- *)

  fun formattingAndAlgebra () =
    let
      val p = SvgPath.parse "M 0 0 L 10 20 L 30 -5 M 5 5 L -2 -3 Z"
      val compact = SvgPath.toCompactString {precision = 2} p
      (* S reflection after C vs reset after L, H, A, Q, Z *)
      val sAfterC = SvgPath.expandShorthands (SvgPath.parse "M 0 0 C 0 10 10 10 20 0 S 40 -10 40 0")
      val sAfterL = SvgPath.expandShorthands (SvgPath.parse "M 0 0 L 20 0 S 40 -10 40 0")
      val sAfterClose = SvgPath.expandShorthands (SvgPath.parse "M 0 0 C 0 10 10 10 20 0 Z S 10 5 20 0")
      (* T reflection chained Q -> T -> T and reset after C and Z *)
      val tChain = SvgPath.expandShorthands (SvgPath.parse "M 0 0 Q 10 20 20 0 T 40 0 T 60 0")
      val tAfterClose = SvgPath.expandShorthands (SvgPath.parse "M 0 0 Q 10 20 20 0 Z T 10 10")
      val tAfterC = SvgPath.expandShorthands (SvgPath.parse "M 0 0 C 0 10 10 10 20 0 T 40 0")
      (* Relative shorthand commutation *)
      val relMixed = SvgPath.parse "m 5 5 h 10 v -5 c 2 5 8 5 10 0 s 8 -5 10 0 q 5 10 10 0 t 10 0 z"
      (* Arc followed immediately by SmoothCubicTo must not reflect generated cubic *)
      val arcThenS = SvgPath.parse "M 0 0 A 10 10 0 0 1 20 0 S 30 10 40 0"
      val arcThenSCubic = SvgPath.arcsToCubics arcThenS
      val spsBefore = SvgPath.toSubpaths arcThenS
      val spsAfter = SvgPath.toSubpaths arcThenSCubic
      val lastBefore = List.last (List.hd spsBefore)
      val lastAfter = List.last (List.hd spsAfter)
      val nanPath = [SvgPath.MoveTo {rel = false, pt = Geom2d.pt (0.0 / 0.0, 0.0)}]
      val nanRejected =
        (ignore (SvgPath.toString nanPath); false)
        handle SvgNum.SvgNumberError _ => true
    in
      check ("compact string elides L and spaces before '-'", compact = "M0 0 10 20 30-5M5 5-2-3Z");
      check ("compact string round-trips",
             approxSubpaths (1.0e~9, SvgPath.toSubpaths (SvgPath.parse compact), SvgPath.toSubpaths p));
      check ("toString rejects NaN", nanRejected);
      check ("S after C reflects c2 (10,10) across (20,0) -> (30,-10)",
             SvgPath.toString sAfterC = "M 0 0 C 0 10 10 10 20 0 C 30 -10 40 -10 40 0");
      check ("S after L resets reflection -> c1 = cur (20,0)",
             SvgPath.toString sAfterL = "M 0 0 L 20 0 C 20 0 40 -10 40 0");
      check ("S after ClosePath resets reflection -> c1 = start (0,0)",
             SvgPath.toString sAfterClose = "M 0 0 C 0 10 10 10 20 0 Z C 0 0 10 5 20 0");
      check ("chained Q -> T -> T reflects (10,20) -> (30,-20) -> (50,20)",
             SvgPath.toString tChain = "M 0 0 Q 10 20 20 0 Q 30 -20 40 0 Q 50 20 60 0");
      check ("T after ClosePath resets reflection -> c = start (0,0)",
             SvgPath.toString tAfterClose = "M 0 0 Q 10 20 20 0 Z Q 0 0 10 10");
      check ("T after C resets reflection -> c = cur (20,0)",
             SvgPath.toString tAfterC = "M 0 0 C 0 10 10 10 20 0 Q 20 0 40 0");
      check ("toAbsolute commutes with expandShorthands",
             SvgPath.toString (SvgPath.toAbsolute (SvgPath.expandShorthands relMixed))
             = SvgPath.toString (SvgPath.expandShorthands (SvgPath.toAbsolute relMixed)));
      check ("arcsToCubics eliminates all ArcTo",
             List.all (fn SvgPath.ArcTo _ => false | _ => true) arcThenSCubic);
      check ("S immediately after A keeps c1 = cur after arcsToCubics",
             approxSeg (1.0e~12, lastBefore, lastAfter))
    end

  (* ---- 4. Transform, reverse, bounds, totalLength ---- *)

  fun transformReverseAndQueries () =
    let
      val tri = SvgPath.parse "M 0 0 L 10 0 L 10 10 Z"
      val triRev = SvgPath.reverse tri
      val triRev2 = SvgPath.reverse triRev
      val circ = SvgPath.ofCircle {cx = 10.0, cy = 20.0, r = 5.0}
      val circRev = SvgPath.reverse circ
      val mReflect = Geom2d.scale (~1.0, 1.0)
      val circReflected = SvgPath.transform mReflect circ
      val mRot = Geom2d.mul (Geom2d.translate (10.0, 5.0), Geom2d.rotateDeg 90.0)
      val rect = SvgPath.ofRect {x = 0.0, y = 0.0, width = 10.0, height = 4.0, rx = 0.0, ry = 0.0}
      val rectRot = SvgPath.transform mRot rect
      val quad = SvgPath.parse "M 0 0 Q 5 10 10 0"
      val loneM = SvgPath.parse "M 7 9"
    in
      check ("reverse open path",
             SvgPath.toString (SvgPath.reverse (SvgPath.parse "M 0 0 L 10 0 L 10 10"))
             = "M 10 10 L 10 0 L 0 0");
      check ("reverse closed triangle flips winding",
             SvgPath.toString triRev = "M 0 0 L 10 10 L 10 0 Z");
      check ("reverse is involution on triangle",
             approxSubpaths (1.0e~12, SvgPath.toSubpaths triRev2, SvgPath.toSubpaths tri));
      check ("reverse circle preserves bounds and circumference",
             approxBBox (1.0e~9, SvgPath.bounds circRev, SvgPath.bounds circ)
             andalso approx (1.0e~9, SvgPath.totalLength circRev, SvgPath.totalLength circ));
      check ("reverse(reverse(circle)) matches circle subpaths",
             approxSubpaths (1.0e~12, SvgPath.toSubpaths (SvgPath.reverse circRev), SvgPath.toSubpaths circ));
      check ("reflection flips arc sweep flag",
             case circReflected of
               [SvgPath.MoveTo _, SvgPath.ArcTo {sweep = false, ...}, SvgPath.ArcTo {sweep = false, ...}, SvgPath.ClosePath] => true
             | _ => false);
      check ("reflected circle bounds centered at (-10, 20)",
             approxBBox (1.0e~9, SvgPath.bounds circReflected,
                         Geom2d.Box {minX = ~15.0, minY = 15.0, maxX = ~5.0, maxY = 25.0}));
      check ("rotated rect bounds [6, 10] x [5, 15]",
             approxBBox (1.0e~9, SvgPath.bounds rectRot,
                         Geom2d.Box {minX = 6.0, minY = 5.0, maxX = 10.0, maxY = 15.0}));
      check ("analytical quadratic bounds maxY = 5.0 (not control point 10.0)",
             approxBBox (1.0e~12, SvgPath.bounds quad,
                         Geom2d.Box {minX = 0.0, minY = 0.0, maxX = 10.0, maxY = 5.0}));
      check ("empty path bounds EmptyBox and length 0",
             approxBBox (0.0, SvgPath.bounds [], Geom2d.EmptyBox)
             andalso approx (0.0, SvgPath.totalLength [], 0.0));
      check ("isolated MoveTo bounds point box and length 0",
             approxBBox (1.0e~12, SvgPath.bounds loneM,
                         Geom2d.Box {minX = 7.0, minY = 9.0, maxX = 7.0, maxY = 9.0})
             andalso approx (0.0, SvgPath.totalLength loneM, 0.0))
    end

  (* ---- 5. Shape constructors and Catmull-Rom splines ---- *)

  fun shapesAndSplines () =
    let
      val rSharp = SvgPath.ofRect {x = 10.0, y = 20.0, width = 30.0, height = 40.0, rx = 0.0, ry = 5.0}
      val rRound = SvgPath.ofRect {x = 0.0, y = 0.0, width = 100.0, height = 50.0, rx = 10.0, ry = 10.0}
      val rClamp = SvgPath.ofRect {x = 0.0, y = 0.0, width = 40.0, height = 20.0, rx = 99.0, ry = 99.0}
      val ell = SvgPath.ofEllipse {cx = 5.0, cy = ~3.0, rx = 8.0, ry = 4.0}
      val pts = [Geom2d.pt (0.0, 0.0), Geom2d.pt (10.0, 10.0), Geom2d.pt (20.0, 0.0), Geom2d.pt (30.0, 10.0)]
      val openSpline = SvgPath.catmullRom {tension = 0.0, closed = false} pts
      val closedSpline = SvgPath.catmullRom {tension = 0.0, closed = true} pts
      val tautSpline = SvgPath.catmullRom {tension = 1.0, closed = false} pts
      val openSegs = List.hd (SvgPath.toSubpaths openSpline)
      val closedSegs = List.hd (SvgPath.toSubpaths closedSpline)
      fun checkC1Join (s1, s2) =
        let
          val tEnd = Geom2d.tangentAt (s1, 1.0)
          val tStart = Geom2d.tangentAt (s2, 0.0)
          val pEnd = Geom2d.evalSegment (s1, 1.0)
          val pStart = Geom2d.evalSegment (s2, 0.0)
        in
          approxPt (1.0e~9, pEnd, pStart)
          andalso approx (1.0e~9, #dx tEnd, #dx tStart)
          andalso approx (1.0e~9, #dy tEnd, #dy tStart)
        end
    in
      check ("ofRect zero width -> []", List.null (SvgPath.ofRect {x = 0.0, y = 0.0, width = 0.0, height = 10.0, rx = 0.0, ry = 0.0}));
      check ("ofRect sharp (rx=0, ry=5) has no arcs",
             List.all (fn SvgPath.ArcTo _ => false | _ => true) rSharp
             andalso approx (1.0e~12, SvgPath.totalLength rSharp, 140.0));
      check ("ofRect rounded has 4 arcs and exact perimeter 220 + 20*pi",
             List.length (List.filter (fn SvgPath.ArcTo _ => true | _ => false) rRound) = 4
             andalso approx (1.0e~6, SvgPath.totalLength rRound, 220.0 + 20.0 * Math.pi));
      check ("ofRect clamps rx/ry to w/2 and h/2",
             approxBBox (1.0e~9, SvgPath.bounds rClamp,
                         Geom2d.Box {minX = 0.0, minY = 0.0, maxX = 40.0, maxY = 20.0})
             andalso List.all
               (fn SvgPath.ArcTo {rx, ry, ...} => approx (1.0e~12, rx, 20.0) andalso approx (1.0e~12, ry, 10.0)
                 | _ => true) rClamp);
      check ("ofCircle non-positive r -> []", List.null (SvgPath.ofCircle {cx = 0.0, cy = 0.0, r = 0.0}));
      check ("ofEllipse bounds",
             approxBBox (1.0e~9, SvgPath.bounds ell,
                         Geom2d.Box {minX = ~3.0, minY = ~7.0, maxX = 13.0, maxY = 1.0}));
      check ("ofLine length", approx (1.0e~12, SvgPath.totalLength (SvgPath.ofLine {x1 = 1.0, y1 = 2.0, x2 = 4.0, y2 = 6.0}), 5.0));
      check ("ofPolyline empty", List.null (SvgPath.ofPolyline []));
      check ("ofPolygon empty", List.null (SvgPath.ofPolygon []));
      check ("ofPolygon closes back to start",
             approx (1.0e~12, SvgPath.totalLength (SvgPath.ofPolygon [Geom2d.pt (0.0, 0.0), Geom2d.pt (3.0, 0.0), Geom2d.pt (3.0, 4.0)]), 12.0));
      check ("catmullRom empty -> []", List.null (SvgPath.catmullRom {tension = 0.0, closed = false} []));
      check ("catmullRom 1 point", List.length (SvgPath.catmullRom {tension = 0.0, closed = false} [Geom2d.pt (1.0, 2.0)]) = 1);
      check ("catmullRom open interpolates all knots and is C1 at interior joins",
             List.length openSegs = 3
             andalso approxPt (1.0e~12, Geom2d.evalSegment (List.nth (openSegs, 0), 0.0), List.nth (pts, 0))
             andalso approxPt (1.0e~12, Geom2d.evalSegment (List.nth (openSegs, 0), 1.0), List.nth (pts, 1))
             andalso approxPt (1.0e~12, Geom2d.evalSegment (List.nth (openSegs, 1), 1.0), List.nth (pts, 2))
             andalso approxPt (1.0e~12, Geom2d.evalSegment (List.nth (openSegs, 2), 1.0), List.nth (pts, 3))
             andalso checkC1Join (List.nth (openSegs, 0), List.nth (openSegs, 1))
             andalso checkC1Join (List.nth (openSegs, 1), List.nth (openSegs, 2)));
      check ("catmullRom closed is C1 around all 4 joins including seam",
             List.length closedSegs = 4
             andalso checkC1Join (List.nth (closedSegs, 0), List.nth (closedSegs, 1))
             andalso checkC1Join (List.nth (closedSegs, 1), List.nth (closedSegs, 2))
             andalso checkC1Join (List.nth (closedSegs, 2), List.nth (closedSegs, 3))
             andalso checkC1Join (List.nth (closedSegs, 3), List.nth (closedSegs, 0)));
      check ("catmullRom tension=1 matches polyline length",
             approx (1.0e~6, SvgPath.totalLength tautSpline, SvgPath.totalLength (SvgPath.ofPolyline pts)))
    end

  (* ---- 6. QuickCheck property laws ---- *)

  fun genCoord (lo, hi) : real Gen.gen =
    Gen.map (fn k => Real.fromInt k / 100.0) (Gen.intRange (lo * 100, hi * 100))

  fun genPoint (lo, hi) : Geom2d.point Gen.gen =
    Gen.map2 (fn (x, y) => Geom2d.pt (x, y)) (genCoord (lo, hi), genCoord (lo, hi))

  val genDrawCmd : SvgPath.cmd Gen.gen =
    Gen.oneOf [
      Gen.map2 (fn (rel, pt) => SvgPath.LineTo {rel = rel, pt = pt}) (Gen.bool, genPoint (~20, 20)),
      Gen.map2 (fn (rel, x) => SvgPath.HorizTo {rel = rel, x = x}) (Gen.bool, genCoord (~20, 20)),
      Gen.map2 (fn (rel, y) => SvgPath.VertTo {rel = rel, y = y}) (Gen.bool, genCoord (~20, 20)),
      Gen.bind Gen.bool (fn rel =>
      Gen.bind (genPoint (~20, 20)) (fn c1 =>
      Gen.map2 (fn (c2, pt) => SvgPath.CubicTo {rel = rel, c1 = c1, c2 = c2, pt = pt})
        (genPoint (~20, 20), genPoint (~20, 20)))),
      Gen.bind Gen.bool (fn rel =>
      Gen.map2 (fn (c2, pt) => SvgPath.SmoothCubicTo {rel = rel, c2 = c2, pt = pt})
        (genPoint (~20, 20), genPoint (~20, 20))),
      Gen.bind Gen.bool (fn rel =>
      Gen.map2 (fn (c, pt) => SvgPath.QuadTo {rel = rel, c = c, pt = pt})
        (genPoint (~20, 20), genPoint (~20, 20))),
      Gen.map2 (fn (rel, pt) => SvgPath.SmoothQuadTo {rel = rel, pt = pt}) (Gen.bool, genPoint (~20, 20)),
      Gen.bind Gen.bool (fn rel =>
      Gen.bind (genCoord (1, 15)) (fn rx =>
      Gen.bind (genCoord (1, 15)) (fn ry =>
      Gen.bind (genCoord (~180, 180)) (fn rot =>
      Gen.bind Gen.bool (fn la =>
      Gen.bind Gen.bool (fn sw =>
      Gen.map (fn pt =>
        SvgPath.ArcTo {
          rel = rel, rx = rx, ry = ry, xAxisRotation = rot,
          largeArc = la, sweep = sw, pt = pt
        }) (genPoint (~20, 20))))))))
    ]

  val genSubpathCmds : SvgPath.cmd list Gen.gen =
    Gen.bind Gen.bool (fn relM =>
    Gen.bind (genPoint (~20, 20)) (fn startPt =>
    Gen.bind (Gen.listOf (Gen.intRange (1, 6)) genDrawCmd) (fn body =>
    Gen.map (fn close =>
      let val m = SvgPath.MoveTo {rel = relM, pt = startPt}
      in if close then (m :: body) @ [SvgPath.ClosePath] else m :: body end)
      Gen.bool)))

  val genPath : SvgPath.t Gen.gen =
    Gen.map List.concat (Gen.listOf (Gen.intRange (1, 3)) genSubpathCmds)

  val genInvertibleMatrix : Geom2d.matrix Gen.gen =
    let
      val genScale =
        Gen.map2 (fn (neg, mag) => if neg then ~mag else mag) (Gen.bool, genCoord (1, 3))
    in
      Gen.bind (genCoord (~10, 10)) (fn tx =>
      Gen.bind (genCoord (~10, 10)) (fn ty =>
      Gen.bind (genCoord (~180, 180)) (fn deg =>
      Gen.bind (genCoord (~40, 40)) (fn skew =>
      Gen.bind genScale (fn sx =>
      Gen.map (fn sy =>
        Geom2d.mul (Geom2d.translate (tx, ty),
          Geom2d.mul (Geom2d.rotateDeg deg,
            Geom2d.mul (Geom2d.skewXDeg skew, Geom2d.scale (sx, sy)))))
        genScale)))))
    end

  fun runProp (name, seedW, testsN, prop) =
    let
      val cfg : Check.config = {
        seed = SOME seedW, tests = testsN, maxSize = 20,
        maxDiscards = 200, maxShrinks = 100, exhaustiveBelow = 0, smallScope = 10
      }
      val res = Check.check cfg name prop
    in
      if Check.passed res then check (name, true)
      else Expect.fail (Check.report name res)
    end

  fun lawRoundTripStrings () =
    runProp ("parse-toString-and-toCompactString-roundtrip", 0w1101, 200,
      Prop.forAllGen (genPath, SvgPath.toString) (fn p =>
        let
          val s1 = SvgPath.toString p
          val s2 = SvgPath.toCompactString {precision = 6} p
          val p1 = SvgPath.parse s1
          val p2 = SvgPath.parse s2
          val sp0 = SvgPath.toSubpaths p
        in
          Prop.holds (approxSubpaths (1.0e~5, SvgPath.toSubpaths p1, sp0)
                      andalso approxSubpaths (1.0e~5, SvgPath.toSubpaths p2, sp0))
        end))

  fun lawAbsRelIdempotence () =
    runProp ("toAbsolute-toRelative-invariance", 0w1102, 200,
      Prop.forAllGen (genPath, SvgPath.toString) (fn p =>
        let
          val pAbs = SvgPath.toAbsolute p
          val pAbs2 = SvgPath.toAbsolute pAbs
          val pRelAbs = SvgPath.toAbsolute (SvgPath.toRelative p)
          val sp0 = SvgPath.toSubpaths p
        in
          Prop.holds (approxSubpaths (1.0e~9, SvgPath.toSubpaths pAbs, sp0)
                      andalso approxSubpaths (1.0e~9, SvgPath.toSubpaths pAbs2, sp0)
                      andalso approxSubpaths (1.0e~9, SvgPath.toSubpaths pRelAbs, sp0))
        end))

  fun lawExpandShorthandsAndReverse () =
    runProp ("expandShorthands-and-reverse-invariants", 0w1103, 200,
      Prop.forAllGen (genPath, SvgPath.toString) (fn p =>
        let
          val exp = SvgPath.expandShorthands p
          val noShort = List.all
            (fn SvgPath.HorizTo _ => false
              | SvgPath.VertTo _ => false
              | SvgPath.SmoothCubicTo _ => false
              | SvgPath.SmoothQuadTo _ => false
              | _ => true) exp
          val rev1 = SvgPath.reverse p
          val rev2 = SvgPath.reverse rev1
          val len0 = SvgPath.totalLength p
          val lenRev = SvgPath.totalLength rev1
        in
          Prop.holds (noShort
                      andalso approxSubpaths (1.0e~9, SvgPath.toSubpaths exp, SvgPath.toSubpaths p)
                      andalso approxSubpaths (1.0e~9, SvgPath.toSubpaths rev2, SvgPath.toSubpaths p)
                      andalso approxBBox (1.0e~7, SvgPath.bounds rev1, SvgPath.bounds p)
                      andalso approx (1.0e~6 * Real.max (1.0, len0), lenRev, len0))
        end))

  fun lawArcsToCubicsEquiv () =
    runProp ("arcsToCubics-preserves-length-and-bounds", 0w1104, 150,
      Prop.forAllGen (genPath, SvgPath.toString) (fn p =>
        let
          val pc = SvgPath.arcsToCubics p
          val noArcs = List.all (fn SvgPath.ArcTo _ => false | _ => true) pc
          val len0 = SvgPath.totalLength p
          val lenC = SvgPath.totalLength pc
          val tolLen = 1.0e~2 * Real.max (1.0, len0)
          val tolBox = 5.0e~2
        in
          Prop.holds (noArcs
                      andalso approx (tolLen, lenC, len0)
                      andalso approxBBox (tolBox, SvgPath.bounds pc, SvgPath.bounds p))
        end))

  fun lawTransformPointwise () =
    runProp ("transform-matches-applyPoint-pointwise", 0w1105, 150,
      Prop.forAllGen (Gen.pair (genInvertibleMatrix, genPath), fn (_, p) => SvgPath.toString p)
        (fn (m, p) =>
          let
            val p' = SvgPath.transform m p
            val sp0 = SvgPath.toSubpaths p
            val sp1 = SvgPath.toSubpaths p'
            val scaleEst = Real.max (1.0, Real.abs (#a m) + Real.abs (#b m) + Real.abs (#c m) + Real.abs (#d m))
            val eps = 1.0e~6 * scaleEst
            fun segMatches (s0, s1) =
              List.all (fn i =>
                let
                  val t = Real.fromInt i / 8.0
                  val a = Geom2d.applyPoint (m, Geom2d.evalSegment (s0, t))
                  val b = Geom2d.evalSegment (s1, t)
                in
                  approxPt (eps, a, b)
                end) (List.tabulate (9, fn i => i))
            val ok =
              List.length sp0 = List.length sp1
              andalso ListPair.all
                (fn (l0, l1) =>
                  List.length l0 = List.length l1
                  andalso ListPair.all segMatches (l0, l1))
                (sp0, sp1)
          in
            Prop.holds ok
          end))

  val tests =
    Test.describe "svg/path"
      [Test.it "parse-all-commands-and-torture" parseAllCommandsAndTorture,
       Test.it "parse-errors" parseErrors,
       Test.it "formatting-and-algebra" formattingAndAlgebra,
       Test.it "transform-reverse-and-queries" transformReverseAndQueries,
       Test.it "shapes-and-splines" shapesAndSplines,
       Test.it "law-roundtrip-strings" lawRoundTripStrings,
       Test.it "law-abs-rel-idempotence" lawAbsRelIdempotence,
       Test.it "law-expand-and-reverse" lawExpandShorthandsAndReverse,
       Test.it "law-arcs-to-cubics-equiv" lawArcsToCubicsEquiv,
       Test.it "law-transform-pointwise" lawTransformPointwise]
end

structure SvgPathTestsMain = Main (struct val name = "svg/path" val tests = SvgPathTests.tests end)
val () = SvgPathTestsMain.main ()
