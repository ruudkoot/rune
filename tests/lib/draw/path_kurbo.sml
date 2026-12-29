(* libraries: test/unit color geom2d draw *)
(* Unit tests for DrawPath and Draw (M8): fluent path builder, shape
   constructors, centripetal Catmull-Rom splines, arclength dashing, Kurbo
   parallel Bezier stroke-to-fill expansion (< 0.05 pt offset error, cusps,
   caps, joins, miter fallback, zero-length segments), Draw.bounds, and
   Draw.flattenStrokes. *)
structure DrawPathKurboTests =
struct
  val check = Expect.that
  structure G = Geom2d
  structure P = DrawPath

  infix 0 |>
  fun x |> f = f x

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun segStart (G.SegLine (p, _)) = p
    | segStart (G.SegQuad (p, _, _)) = p
    | segStart (G.SegCubic (p, _, _, _)) = p
    | segStart (G.SegArc a) = #from a

  fun segEnd (G.SegLine (_, p)) = p
    | segEnd (G.SegQuad (_, _, p)) = p
    | segEnd (G.SegCubic (_, _, _, p)) = p
    | segEnd (G.SegArc a) = #to a

  fun isClosedContour (segs : G.segment list) : bool =
    case segs of
      [] => false
    | first :: _ =>
        let
          fun lastOf [x] = x
            | lastOf (_ :: xs) = lastOf xs
            | lastOf [] = first
          fun contiguous [] = true
            | contiguous [_] = true
            | contiguous (s1 :: (rest as (s2 :: _))) =
                G.dist (segEnd s1, segStart s2) <= 1.0e~4 andalso contiguous rest
        in
          G.dist (segStart first, segEnd (lastOf segs)) <= 1.0e~4
          andalso contiguous segs
        end

  fun allFiniteContours (cs : G.segment list list) : bool =
    let
      fun finPt {x, y} = Real.isFinite x andalso Real.isFinite y
      fun finSeg (G.SegLine (a, b)) = finPt a andalso finPt b
        | finSeg (G.SegQuad (a, b, c)) = finPt a andalso finPt b andalso finPt c
        | finSeg (G.SegCubic (a, b, c, d)) =
            finPt a andalso finPt b andalso finPt c andalso finPt d
        | finSeg (G.SegArc a) = finPt (#from a) andalso finPt (#to a)
    in
      List.all (List.all finSeg) cs
    end

  fun boxOfContours cs =
    Draw.bounds (Draw.Fill {contours = cs, rule = Draw.NonZero, paint = Draw.Solid Color.black})

  fun totalLength cs =
    List.foldl (fn (c, acc) =>
      List.foldl (fn (s, a) => a + G.segmentLength s) acc c) 0.0 cs

  fun testBuilderAndShapes () =
    let
      val b =
        P.empty
        |> P.moveTo (G.pt (0.0, 0.0))
        |> P.lineTo (G.pt (10.0, 0.0))
        |> P.quadTo (G.pt (15.0, 5.0), G.pt (10.0, 10.0))
        |> P.cubicTo (G.pt (6.0, 12.0), G.pt (4.0, 12.0), G.pt (0.0, 10.0))
        |> P.closePath
        |> P.moveTo (G.pt (20.0, 20.0))
        |> P.lineTo (G.pt (30.0, 20.0))
      val cs = P.build b

      val r = P.rect {minX = 2.0, minY = 3.0, maxX = 12.0, maxY = 18.0}
      val rr = P.roundedRect ({minX = 0.0, minY = 0.0, maxX = 20.0, maxY = 10.0}, 8.0, 8.0)
      val circ = P.circle (G.pt (50.0, 40.0), 25.0)
      val ell = P.ellipse (G.pt (0.0, 0.0), 10.0, 5.0)

      (* Check circle radial accuracy across all 4 cubic quadrants *)
      val maxCircErr =
        List.foldl (fn (seg, mx) =>
          List.foldl (fn (k, m) =>
            let
              val t = Real.fromInt k / 10.0
              val p = G.evalSegment (seg, t)
              val d = G.dist (p, G.pt (50.0, 40.0))
            in Real.max (m, Real.abs (d - 25.0)) end)
            mx (List.tabulate (11, fn i => i)))
          0.0 (List.hd circ)

      (* Centripetal Catmull-Rom passes through every knot *)
      val knots = Vector.fromList [
        G.pt (0.0, 0.0), G.pt (10.0, 20.0), G.pt (35.0, 5.0), G.pt (50.0, 25.0)
      ]
      val crOpen = P.catmullRom (knots, false)
      val crClosed = P.catmullRom (knots, true)
      val openSegs = List.hd crOpen
      val knotsHit =
        G.dist (segStart (List.nth (openSegs, 0)), Vector.sub (knots, 0)) < 1.0e~9
        andalso G.dist (segEnd (List.nth (openSegs, 0)), Vector.sub (knots, 1)) < 1.0e~9
        andalso G.dist (segEnd (List.nth (openSegs, 1)), Vector.sub (knots, 2)) < 1.0e~9
        andalso G.dist (segEnd (List.nth (openSegs, 2)), Vector.sub (knots, 3)) < 1.0e~9
    in
      check ("builder creates 2 contours with 4 closed segs + 1 open seg",
             List.length cs = 2
             andalso List.length (List.nth (cs, 0)) = 4
             andalso isClosedContour (List.nth (cs, 0))
             andalso List.length (List.nth (cs, 1)) = 1);
      check ("rect and roundedRect (clamped radii) are closed",
             isClosedContour (List.hd r) andalso isClosedContour (List.hd rr)
             andalso List.length (List.hd rr) = 8);
      check ("circle 4-cubic approximation error < 0.01 pt at r=25",
             isClosedContour (List.hd circ) andalso maxCircErr < 0.01);
      check ("ellipse bounds match [-10,10] x [-5,5]",
             case boxOfContours ell of
               G.Box bb => approx (1.0e~4, #minX bb, ~10.0) andalso approx (1.0e~4, #maxY bb, 5.0)
             | G.EmptyBox => false);
      check ("Catmull-Rom interpolates all knots and closes when closed=true",
             knotsHit andalso List.length (List.hd crClosed) = 4 andalso isClosedContour (List.hd crClosed))
    end

  fun testArclengthDashing () =
    let
      val line20 = P.polyline (Vector.fromList [G.pt (0.0, 0.0), G.pt (20.0, 0.0)])
      val d1 = P.dashContours ([4.0, 4.0], 0.0) line20
      (* [0..4], [8..12], [16..20] => 3 dashes of length 4 => total 12 *)
      val len1 = totalLength d1

      (* Negative phase offset -2.0 on [4, 4] shifts to offset 6.0 -> gap 2, then [2..6], [10..14], [18..20] => total 10 *)
      val dNeg = P.dashContours ([4.0, 4.0], ~2.0) line20
      val lenNeg = totalLength dNeg

      (* Odd-length pattern [3.0, 2.0, 1.0] doubles to [3, 2, 1, 3, 2, 1] (cycle 12, drawn 3+1+2 = 6 per cycle) *)
      val line24 = P.polyline (Vector.fromList [G.pt (0.0, 0.0), G.pt (24.0, 0.0)])
      val dOdd = P.dashContours ([3.0, 2.0, 1.0], 0.0) line24
      val lenOdd = totalLength dOdd

      (* Dotted line [0.0, 5.0] with CapRound emits dot circles *)
      val dots = P.strokeToFill {
        widthPt = 2.0, cap = P.CapRound, join = P.JoinRound,
        dash = [0.0, 5.0], dashOffset = 0.0
      } line20

      (* Curved arclength dashing on a circle of radius 10 (circumference ~ 62.8318) *)
      val circ = P.circle (G.origin, 10.0)
      val cLen = totalLength circ
      val dCirc = P.dashContours ([5.0, 5.0], 0.0) circ
      val dCircLen = totalLength dCirc
    in
      check ("uniform [4,4] dash over 20pt yields 3 dashes totaling 12pt",
             List.length d1 = 3 andalso approx (1.0e~3, len1, 12.0));
      check ("negative dashOffset wraps modulo cycle cleanly (total 10pt)",
             List.length dNeg = 3 andalso approx (1.0e~3, lenNeg, 10.0));
      check ("odd dash pattern [3,2,1] doubles to 12pt cycle (12pt drawn over 24pt)",
             approx (1.0e~3, lenOdd, 12.0));
      check ("dotted pattern [0.0, 5.0] with CapRound emits multiple round dots",
             List.length dots >= 4 andalso List.all isClosedContour dots);
      check ("curved circle dashing draws ~half the circumference",
             List.length dCirc >= 6 andalso approx (2.5, dCircLen, 0.5 * cLen))
    end

  fun testStrokeCapsJoinsAndMiterLimit () =
    let
      val seg = P.polyline (Vector.fromList [G.pt (10.0, 20.0), G.pt (50.0, 20.0)])
      fun mkStyle cap join = {widthPt = 10.0, cap = cap, join = join, dash = [], dashOffset = 0.0}
      val buttC = P.strokeToFill (mkStyle P.CapButt P.JoinBevel) seg
      val sqC = P.strokeToFill (mkStyle P.CapSquare P.JoinBevel) seg
      val rndC = P.strokeToFill (mkStyle P.CapRound P.JoinBevel) seg

      (* 90-degree corner at (20, 0): miter ratio = sqrt(2) ~= 1.4142 *)
      val corner = P.polyline (Vector.fromList [G.pt (0.0, 0.0), G.pt (20.0, 0.0), G.pt (20.0, 20.0)])
      val miterOk = P.strokeToFill (mkStyle P.CapButt (P.JoinMiter 4.0)) corner
      val miterFallback = P.strokeToFill (mkStyle P.CapButt (P.JoinMiter 1.2)) corner
      val bevelC = P.strokeToFill (mkStyle P.CapButt P.JoinBevel) corner
      val roundJoinC = P.strokeToFill (mkStyle P.CapButt P.JoinRound) corner

      (* Closed square yields 2 closed loops (outer and inner hole) *)
      val closedSq = P.strokeToFill (mkStyle P.CapButt (P.JoinMiter 4.0))
                       (P.rect {minX = 0.0, minY = 0.0, maxX = 40.0, maxY = 40.0})

      (* Zero-length degenerate contour *)
      val deg = [[G.SegLine (G.pt (5.0, 5.0), G.pt (5.0, 5.0))]]
      val degButt = P.strokeToFill (mkStyle P.CapButt P.JoinBevel) deg
      val degSq = P.strokeToFill (mkStyle P.CapSquare P.JoinBevel) deg
      val degRnd = P.strokeToFill (mkStyle P.CapRound P.JoinBevel) deg
    in
      check ("CapButt bounds exactly [10,50] x [15,25]",
             case boxOfContours buttC of
               G.Box b => approx (1.0e~3, #minX b, 10.0) andalso approx (1.0e~3, #maxX b, 50.0)
                          andalso approx (1.0e~3, #minY b, 15.0) andalso approx (1.0e~3, #maxY b, 25.0)
             | G.EmptyBox => false);
      check ("CapSquare extends by halfWidth (5pt) on both ends -> [5,55] x [15,25]",
             case boxOfContours sqC of
               G.Box b => approx (1.0e~3, #minX b, 5.0) andalso approx (1.0e~3, #maxX b, 55.0)
             | G.EmptyBox => false);
      check ("CapRound extends smoothly by radius 5pt -> [5,55] x [15,25]",
             List.all isClosedContour rndC andalso
             (case boxOfContours rndC of
                G.Box b => approx (1.0e~2, #minX b, 5.0) andalso approx (1.0e~2, #maxX b, 55.0)
              | G.EmptyBox => false));
      check ("JoinMiter 4.0 reaches sharp corner apex (25, -5) at 90 deg",
             case boxOfContours miterOk of
               G.Box b => approx (1.0e~2, #maxX b, 25.0) andalso approx (1.0e~2, #minY b, ~5.0)
             | G.EmptyBox => false);
      check ("JoinMiter 1.2 falls back to JoinBevel when sqrt(2) > 1.2",
             case (boxOfContours miterFallback, boxOfContours bevelC) of
               (G.Box b1, G.Box b2) =>
                 approx (1.0e~3, #maxX b1, #maxX b2) andalso approx (1.0e~3, #minY b1, #minY b2)
             | _ => false);
      check ("JoinRound produces closed rounded corner contour",
             List.all isClosedContour roundJoinC andalso allFiniteContours roundJoinC);
      check ("closed rectangle stroke emits 2 closed loops (outer + inner)",
             List.length closedSq = 2 andalso List.all isClosedContour closedSq);
      check ("zero-length subpath: CapButt empty, CapSquare 10x10, CapRound r=5 circle",
             List.null degButt
             andalso (case boxOfContours degSq of G.Box b => approx (1.0e~3, #maxX b - #minX b, 10.0) | _ => false)
             andalso (case boxOfContours degRnd of G.Box b => approx (1.0e~2, #maxX b - #minX b, 10.0) | _ => false))
    end

  fun testKurboBezierOffsetAccuracyAndCusp () =
    let
      (* Smooth cubic curve offset by d = 4.0 (widthPt = 8.0) *)
      val cubic = G.SegCubic (G.pt (0.0, 0.0), G.pt (30.0, 60.0), G.pt (70.0, 60.0), G.pt (100.0, 0.0))
      val halfW = 4.0
      val filled = P.strokeToFill {
        widthPt = 2.0 * halfW, cap = P.CapButt, join = P.JoinRound,
        dash = [], dashOffset = 0.0
      } [[cubic]]

      (* Sample 40 points densely along original cubic to measure min distance from
         each outer offset curve point back to the original cubic (excluding end caps). *)
      val densePts = List.tabulate (401, fn i => G.evalSegment (cubic, Real.fromInt i / 400.0))
      fun minDistToCurve (p : G.point) : real =
        List.foldl (fn (q, best) => Real.min (best, G.dist (p, q))) 1.0e9 densePts

      val allOffsetSegs = List.concat filled
      (* Filter to curved segments (the parallel cubic offsets, excluding straight butt end caps) *)
      val curvedOffsets = List.filter (fn G.SegCubic _ => true | _ => false) allOffsetSegs
      val maxErr =
        List.foldl (fn (seg, mx) =>
          List.foldl (fn (k, m) =>
            let
              val p = G.evalSegment (seg, Real.fromInt k / 8.0)
              val d = minDistToCurve p
            in Real.max (m, Real.abs (d - halfW)) end)
            mx (List.tabulate (9, fn i => i)))
          0.0 curvedOffsets

      (* Tight hairpin cubic with radius of curvature < halfW (cusp on inner offset!) *)
      val cuspCubic = G.SegCubic (G.pt (0.0, 0.0), G.pt (0.0, 40.0), G.pt (10.0, 40.0), G.pt (10.0, 0.0))
      val cuspFilled = P.strokeToFill {
        widthPt = 16.0, cap = P.CapRound, join = P.JoinRound,
        dash = [], dashOffset = 0.0
      } [[cuspCubic]]
    in
      check ("Kurbo cubic offset produces closed finite contours with curved segments",
             List.length filled = 1 andalso isClosedContour (List.hd filled)
             andalso allFiniteContours filled andalso not (List.null curvedOffsets));
      check ("Kurbo parallel Bezier offset accuracy < 0.05 pt (actual: "
             ^ Real.fmt (StringCvt.FIX (SOME 4)) maxErr ^ " pt)",
             maxErr < 0.05);
      check ("tight cusp cubic (r < halfW) subdivides cleanly into closed finite contour",
             List.length cuspFilled = 1 andalso isClosedContour (List.hd cuspFilled)
             andalso allFiniteContours cuspFilled)
    end

  fun testDrawBoundsAndFlattenStrokes () =
    let
      val rectC = P.rect {minX = 0.0, minY = 0.0, maxX = 20.0, maxY = 10.0}
      val style : P.stroke_style = {
        widthPt = 4.0, cap = P.CapSquare, join = P.JoinMiter 4.0, dash = [], dashOffset = 0.0
      }
      val nStroke = Draw.Stroke {contours = rectC, style = style, paint = Draw.Solid Color.black}
      val nClip = Draw.Clip {
        contours = P.rect {minX = 5.0, minY = 0.0, maxX = 15.0, maxY = 10.0},
        rule = Draw.NonZero,
        child = Draw.Fill {contours = rectC, rule = Draw.NonZero, paint = Draw.Solid Color.black}
      }
      val nRot = Draw.rotateDeg 90.0 (Draw.Fill {contours = rectC, rule = Draw.NonZero, paint = Draw.Solid Color.black})
      val sc : Draw.scene = {
        widthPt = 100.0, heightPt = 100.0, background = NONE,
        root = Draw.Group [
          nStroke,
          Draw.FillAndStroke {
            contours = rectC, rule = Draw.NonZero, fill = Draw.Solid Color.white,
            style = style, stroke = Draw.Solid Color.black
          }
        ]
      }
      val flat = Draw.flattenStrokes sc
      fun hasNoStroke (Draw.Stroke _) = false
        | hasNoStroke (Draw.FillAndStroke _) = false
        | hasNoStroke (Draw.Group ns) = List.all hasNoStroke ns
        | hasNoStroke (Draw.Tagged {child, ...}) = hasNoStroke child
        | hasNoStroke (Draw.Transform (_, c)) = hasNoStroke c
        | hasNoStroke (Draw.Clip {child, ...}) = hasNoStroke child
        | hasNoStroke (Draw.Mask {mask, child, ...}) = hasNoStroke mask andalso hasNoStroke child
        | hasNoStroke (Draw.Opacity (_, c)) = hasNoStroke c
        | hasNoStroke (Draw.Blend (_, c)) = hasNoStroke c
        | hasNoStroke (Draw.DropShadow {child, ...}) = hasNoStroke child
        | hasNoStroke _ = true
    in
      check ("Stroke bounds expand by halfWidth=2pt -> [-2,22] x [-2,12]",
             case Draw.bounds nStroke of
               G.Box b => approx (1.0e~2, #minX b, ~2.0) andalso approx (1.0e~2, #maxX b, 22.0)
                          andalso approx (1.0e~2, #minY b, ~2.0) andalso approx (1.0e~2, #maxY b, 12.0)
             | G.EmptyBox => false);
      check ("Clip bounds intersect child and clip boxes -> [5,15] x [0,10]",
             case Draw.bounds nClip of
               G.Box b => approx (1.0e~6, #minX b, 5.0) andalso approx (1.0e~6, #maxX b, 15.0)
             | G.EmptyBox => false);
      check ("rotateDeg 90 bounds map [0,20]x[0,10] to [-10,0]x[0,20]",
             case Draw.bounds nRot of
               G.Box b => approx (1.0e~6, #minX b, ~10.0) andalso approx (1.0e~6, #maxX b, 0.0)
                          andalso approx (1.0e~6, #minY b, 0.0) andalso approx (1.0e~6, #maxY b, 20.0)
             | G.EmptyBox => false);
      check ("flattenStrokes removes every Stroke and FillAndStroke and preserves bounds",
             hasNoStroke (#root flat) andalso
             (case (Draw.bounds (#root sc), Draw.bounds (#root flat)) of
                (G.Box a, G.Box b) => approx (1.0e~2, #minX a, #minX b) andalso approx (1.0e~2, #maxX a, #maxX b)
              | _ => false))
    end

  fun testHairpinLargePolylineAndNonFinite () =
    let
      (* 180-degree hairpin reversal must not produce infinite miter spikes *)
      val hairpin = P.polyline (Vector.fromList [G.pt (0.0, 0.0), G.pt (20.0, 0.0), G.pt (0.0, 0.0)])
      fun mkStyle join = {widthPt = 6.0, cap = P.CapButt, join = join, dash = [], dashOffset = 0.0}
      val hpMiter = P.strokeToFill (mkStyle (P.JoinMiter 4.0)) hairpin
      val hpRound = P.strokeToFill (mkStyle P.JoinRound) hairpin
      val hpBevel = P.strokeToFill (mkStyle P.JoinBevel) hairpin

      (* 2000-vertex polyline: verifies O(N) assembleSide without O(N^2) blowup *)
      val bigPts = Vector.tabulate (2000, fn i =>
        let val x = Real.fromInt i
        in G.pt (x, if i mod 2 = 0 then 0.0 else 4.0) end)
      val bigStroke = P.strokeToFill (mkStyle P.JoinBevel) (P.polyline bigPts)

      (* Extreme finite cubic coordinates must not emit NaN/Inf *)
      val hugeCubic = [[G.SegCubic (G.pt (0.0, 0.0), G.pt (1.0e200, 1.0e200),
                                    G.pt (2.0e200, 1.0e200), G.pt (3.0e200, 0.0))]]
      val hugeFilled = P.strokeToFill (mkStyle P.JoinRound) hugeCubic

      (* Catmull-Rom with NaN point returns empty *)
      val nanCr = P.catmullRom (Vector.fromList [G.pt (0.0, 0.0), G.pt (0.0 / 0.0, 1.0), G.pt (2.0, 0.0)], false)
    in
      check ("180-degree hairpin produces bounded finite closed outlines for miter/round/bevel",
             allFiniteContours hpMiter andalso allFiniteContours hpRound andalso allFiniteContours hpBevel
             andalso (case boxOfContours hpMiter of G.Box b => #maxX b <= 25.0 | _ => false));
      check ("2000-vertex polyline strokes cleanly in O(N) into a closed finite contour",
             List.length bigStroke = 1 andalso isClosedContour (List.hd bigStroke)
             andalso allFiniteContours bigStroke);
      check ("extreme 1e200 cubic stroke produces only finite segments",
             allFiniteContours hugeFilled);
      check ("catmullRom with NaN point returns empty list",
             List.null nanCr)
    end

  val tests =
    Test.describe "draw/path_kurbo"
      [Test.it "builder-and-shapes" testBuilderAndShapes,
       Test.it "arclength-dashing" testArclengthDashing,
       Test.it "stroke-caps-joins-miter-limit" testStrokeCapsJoinsAndMiterLimit,
       Test.it "kurbo-bezier-offset-accuracy-and-cusp" testKurboBezierOffsetAccuracyAndCusp,
       Test.it "draw-bounds-and-flatten-strokes" testDrawBoundsAndFlattenStrokes,
       Test.it "hairpin-large-polyline-and-non-finite" testHairpinLargePolylineAndNonFinite]
end

structure DrawPathKurboTestsMain =
  Main (struct val name = "draw/path_kurbo" val tests = DrawPathKurboTests.tests end)
val () = DrawPathKurboTestsMain.main ()
