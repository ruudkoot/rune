(* libraries: test/unit color geom2d image font draw *)
(* Unit tests for DrawArrow (M9): Graphviz arrowhead spec parsing (all 11
   primitives, l/r/o modifiers, empty/invempty aliases, compound 4-head stacks),
   TikZ, UML, and ER primitives, exact trimDistPt, half-plane side clipping,
   and rasterization. *)
structure DrawArrowTests =
struct
  val check = Expect.that
  structure G = Geom2d
  structure A = DrawArrow

  val opts72 : DrawRaster.options = {
    dpi = 72.0,
    tolerancePx = 0.05,
    hintText = FontRaster.HintNone,
    lcdText = false,
    clipRectPx = NONE,
    limits = DrawRaster.defaultLimits
  }

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun testParseGraphvizSpec () =
    let
      val s1 = A.parseGraphvizSpec "odiamondnormal"
      val s2 = A.parseGraphvizSpec "lvee"
      val s3 = A.parseGraphvizSpec "olboxdotinv"
      val s4 = A.parseGraphvizSpec "empty"
      val s5 = A.parseGraphvizSpec "invempty"
      val s6 = A.parseGraphvizSpec "none"
      val s7 = A.parseGraphvizSpec "normaldiamondboxdotvee" (* 5 parts -> capped at 4 *)
      val s8 = A.parseGraphvizSpec "  rCrow  "
      val s9 = A.parseGraphvizSpec "open"
      val s10 = A.parseGraphvizSpec "lopen"
    in
      check ("odiamondnormal parses to [Open Diamond, Filled Normal]",
             s1 = [{prim = A.ArrowDiamond, side = A.SideBoth, fill = A.Open},
                   {prim = A.ArrowNormal, side = A.SideBoth, fill = A.Filled}]);
      check ("lvee parses to [SideLeft Filled Vee]",
             s2 = [{prim = A.ArrowVee, side = A.SideLeft, fill = A.Filled}]);
      check ("olboxdotinv parses 3 stacked parts with modifiers",
             s3 = [{prim = A.ArrowBox, side = A.SideLeft, fill = A.Open},
                   {prim = A.ArrowDot, side = A.SideBoth, fill = A.Filled},
                   {prim = A.ArrowInv, side = A.SideBoth, fill = A.Filled}]);
      check ("empty and invempty map to Open Normal and Open Inv",
             s4 = [{prim = A.ArrowNormal, side = A.SideBoth, fill = A.Open}]
             andalso s5 = [{prim = A.ArrowInv, side = A.SideBoth, fill = A.Open}]);
      check ("open and lopen map to Open ArrowVee",
             s9 = [{prim = A.ArrowVee, side = A.SideBoth, fill = A.Open}]
             andalso s10 = [{prim = A.ArrowVee, side = A.SideLeft, fill = A.Open}]);
      check ("none parses to [ArrowNone] and compound stacks cap at 4",
             s6 = [{prim = A.ArrowNone, side = A.SideBoth, fill = A.Filled}]
             andalso List.length s7 = 4);
      check ("rCrow trims whitespace and ignores case",
             s8 = [{prim = A.ArrowCrow, side = A.SideRight, fill = A.Filled}])
    end

  fun testAllPrimitivesAndPlacement () =
    let
      val allPrims = [
        A.ArrowNormal, A.ArrowInv, A.ArrowDot, A.ArrowBox, A.ArrowCrow,
        A.ArrowDiamond, A.ArrowTee, A.ArrowVee, A.ArrowCurve, A.ArrowIcurve,
        A.ArrowNone, A.TikzStealth, A.TikzLatex, A.TikzBarbed, A.TikzTo,
        A.UmlGeneralization, A.UmlComposition, A.UmlAggregation,
        A.ErOne, A.ErMany, A.ErZeroOrOne, A.ErZeroOrMany
      ]
      fun placeOne (prim, side, fill) =
        A.placeArrow {
          spec = [{prim = prim, side = side, fill = fill}],
          tip = G.pt (50.0, 30.0),
          tangentAngleRad = 0.0,
          sizePt = 12.0,
          strokeWidthPt = 1.5,
          color = Color.black
        }

      val allValid =
        List.all (fn p =>
          let
            val rBoth = placeOne (p, A.SideBoth, A.Filled)
            val rLeft = placeOne (p, A.SideLeft, A.Open)
            val rRight = placeOne (p, A.SideRight, A.Filled)
            val sc : Draw.scene = {
              widthPt = 80.0, heightPt = 60.0, background = SOME Color.white,
              root = #node rBoth
            }
            val img = DrawRaster.rasterize opts72 sc
          in
            Real.isFinite (#trimDistPt rBoth)
            andalso Real.isFinite (#trimDistPt rLeft)
            andalso Real.isFinite (#trimDistPt rRight)
            andalso Image.width img = 80
            andalso (case p of
                       A.ArrowNone => approx (1.0e~9, #trimDistPt rBoth, 0.0)
                     | _ => #trimDistPt rBoth > 0.0)
          end) allPrims

      (* Compound 2-part stack trimDistPt equals sum of individual trim distances *)
      val rNorm = A.placeArrow {
        spec = A.parseGraphvizSpec "normal",
        tip = G.pt (60.0, 30.0), tangentAngleRad = 0.0,
        sizePt = 10.0, strokeWidthPt = 1.5, color = Color.black
      }
      val rDiam = A.placeArrow {
        spec = A.parseGraphvizSpec "odiamond",
        tip = G.pt (60.0, 30.0), tangentAngleRad = 0.0,
        sizePt = 10.0, strokeWidthPt = 1.5, color = Color.black
      }
      val rStack = A.placeArrow {
        spec = A.parseGraphvizSpec "odiamondnormal",
        tip = G.pt (60.0, 30.0), tangentAngleRad = 0.0,
        sizePt = 10.0, strokeWidthPt = 1.5, color = Color.black
      }

      (* Left-side only arrowhead must stay above y=30 (y <= 30.1) *)
      val rLeftOnly = A.placeArrow {
        spec = A.parseGraphvizSpec "lnormal",
        tip = G.pt (50.0, 30.0), tangentAngleRad = 0.0,
        sizePt = 14.0, strokeWidthPt = 1.5, color = Color.black
      }
      val leftBoundsOk =
        case Draw.bounds (#node rLeftOnly) of
          G.Box b => #minY b < 29.0 andalso #maxY b <= 30.01
        | G.EmptyBox => false

      (* Rotated 90 deg pointing downward (+y): tip at (30, 50), bounds stay above y=50 *)
      val rDown = A.placeArrow {
        spec = [{prim = A.TikzStealth, side = A.SideBoth, fill = A.Filled}],
        tip = G.pt (30.0, 50.0), tangentAngleRad = Math.pi * 0.5,
        sizePt = 12.0, strokeWidthPt = 1.5, color = Color.black
      }
      val rotOk =
        case Draw.bounds (#node rDown) of
          G.Box b => #minY b < 45.0 andalso #maxY b <= 50.01
        | G.EmptyBox => false

      (* Degenerate NaN tip returns Empty safely *)
      val rNan = A.placeArrow {
        spec = A.parseGraphvizSpec "normal",
        tip = G.pt (0.0 / 0.0, 10.0), tangentAngleRad = 0.0,
        sizePt = 10.0, strokeWidthPt = 1.5, color = Color.black
      }

      (* SideLeft / SideRight Open TikzStealth must emit exactly 3 non-degenerate edges (no tail spike) *)
      val rStealthLeft = A.placeArrow {
        spec = [{prim = A.TikzStealth, side = A.SideLeft, fill = A.Open}],
        tip = G.pt (50.0, 30.0), tangentAngleRad = 0.0,
        sizePt = 10.0, strokeWidthPt = 1.5, color = Color.black
      }
      val rStealthRight = A.placeArrow {
        spec = [{prim = A.TikzStealth, side = A.SideRight, fill = A.Open}],
        tip = G.pt (50.0, 30.0), tangentAngleRad = 0.0,
        sizePt = 10.0, strokeWidthPt = 1.5, color = Color.black
      }
      fun stealthSideClean (Draw.Stroke {contours = [segs], ...}, checkY) =
            List.length segs = 3 andalso
            List.all (fn G.SegLine (a, b) => G.dist (a, b) > 1.0 andalso checkY a andalso checkY b
                       | _ => false) segs
        | stealthSideClean _ = false
    in
      check ("all 22 primitive arrowheads place, bound, and rasterize cleanly", allValid);
      check ("compound odiamondnormal trimDistPt sums both stacked heads",
             approx (1.0e~9, #trimDistPt rStack, #trimDistPt rNorm + #trimDistPt rDiam));
      check ("SideLeft clips arrowhead to upper half-plane (y <= tip.y)", leftBoundsOk);
      check ("90-deg downward rotation places arrowhead above tip.y", rotOk);
      check ("SideLeft and SideRight Open TikzStealth emit 3-edge half-dart without zero-height tail spike",
             stealthSideClean (#node rStealthLeft, fn p => #y p <= 30.01)
             andalso stealthSideClean (#node rStealthRight, fn p => #y p >= 29.99));
      check ("non-finite tip yields Empty node and 0.0 trimDistPt",
             approx (1.0e~9, #trimDistPt rNan, 0.0)
             andalso (case #node rNan of Draw.Empty => true | _ => false))
    end

  val tests =
    Test.describe "draw/arrow"
      [Test.it "parse-graphviz-spec" testParseGraphvizSpec,
       Test.it "all-primitives-and-placement" testAllPrimitivesAndPlacement]
end

structure DrawArrowTestsMain =
  Main (struct val name = "draw/arrow" val tests = DrawArrowTests.tests end)
val () = DrawArrowTestsMain.main ()
