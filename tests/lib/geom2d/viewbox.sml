(* libraries: test/unit *)
(* Geom2d: W3C SVG 1.1 section 7.8 / SVG 2 section 8.4 viewBoxMatrix tests
   across all 10 align modes x Meet/Slice, both wide and tall aspect ratios,
   and non-zero viewBox / viewport origins. *)
structure Geom2dViewBoxTests =
struct
  val check = Expect.that

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun approxBox (eps, b1 : Geom2d.box, b2 : Geom2d.box) =
    approx (eps, #minX b1, #minX b2) andalso approx (eps, #minY b1, #minY b2)
    andalso approx (eps, #maxX b1, #maxX b2) andalso approx (eps, #maxY b1, #maxY b2)

  val allAligns = [
    ("none",     Geom2d.AlignNone, 0.0, 0.0),
    ("xMinYMin", Geom2d.XMinYMin,  0.0, 0.0),
    ("xMidYMin", Geom2d.XMidYMin,  0.5, 0.0),
    ("xMaxYMin", Geom2d.XMaxYMin,  1.0, 0.0),
    ("xMinYMid", Geom2d.XMinYMid,  0.0, 0.5),
    ("xMidYMid", Geom2d.XMidYMid,  0.5, 0.5),
    ("xMaxYMid", Geom2d.XMaxYMid,  1.0, 0.5),
    ("xMinYMax", Geom2d.XMinYMax,  0.0, 1.0),
    ("xMidYMax", Geom2d.XMidYMax,  0.5, 1.0),
    ("xMaxYMax", Geom2d.XMaxYMax,  1.0, 1.0)
  ]

  fun checkCase (caseName, vb : Geom2d.box, vp : Geom2d.box) =
    let
      val vw = #maxX vb - #minX vb
      val vh = #maxY vb - #minY vb
      val ew = #maxX vp - #minX vp
      val eh = #maxY vp - #minY vp
      val sx0 = ew / vw
      val sy0 = eh / vh
      fun runMode (modeName, mode) =
        List.app (fn (alignName, al, ax, ay) =>
          let
            val label = caseName ^ "/" ^ alignName ^ "/" ^ modeName
            val m = Geom2d.viewBoxMatrix {
              viewBox = vb, viewport = vp, align = al, meetOrSlice = mode
            }
            val mapped = Geom2d.applyBox (m, vb)
            val mappedSize = Geom2d.boxSize mapped
          in
            case al of
              Geom2d.AlignNone =>
                check (label ^ " stretches exact", approxBox (1.0e~11, mapped, vp))
            | _ =>
                let
                  val s = case mode of Geom2d.Meet => Real.min (sx0, sy0) | Geom2d.Slice => Real.max (sx0, sy0)
                  val expectedW = vw * s
                  val expectedH = vh * s
                  val expectedMinX = #minX vp + ax * (ew - expectedW)
                  val expectedMinY = #minY vp + ay * (eh - expectedH)
                  val expectedBox : Geom2d.box = {
                    minX = expectedMinX,
                    minY = expectedMinY,
                    maxX = expectedMinX + expectedW,
                    maxY = expectedMinY + expectedH
                  }
                  val containsCheck =
                    case mode of
                      Geom2d.Meet =>
                        #minX mapped >= #minX vp - 1.0e~11
                        andalso #minY mapped >= #minY vp - 1.0e~11
                        andalso #maxX mapped <= #maxX vp + 1.0e~11
                        andalso #maxY mapped <= #maxY vp + 1.0e~11
                    | Geom2d.Slice =>
                        #minX mapped <= #minX vp + 1.0e~11
                        andalso #minY mapped <= #minY vp + 1.0e~11
                        andalso #maxX mapped >= #maxX vp - 1.0e~11
                        andalso #maxY mapped >= #maxY vp - 1.0e~11
                in
                  check (label ^ " uniform scale", approx (1.0e~12, #a m, #d m));
                  check (label ^ " no rotation/skew", approx (1.0e~12, #b m, 0.0) andalso approx (1.0e~12, #c m, 0.0));
                  check (label ^ " aspect ratio preserved",
                         approx (1.0e~11, #width mappedSize / #height mappedSize, vw / vh));
                  check (label ^ " exact mapped box", approxBox (1.0e~11, mapped, expectedBox));
                  check (label ^ " meet-in / slice-covers viewport", containsCheck)
                end
          end) allAligns
    in
      runMode ("meet", Geom2d.Meet);
      runMode ("slice", Geom2d.Slice)
    end

  fun allModesWideAndTall () =
    let
      (* Wide viewBox (2:1) into square viewport (1:1) with non-zero origins *)
      val vbWide = Geom2d.boxFromRect {x = 50.0, y = ~25.0, width = 100.0, height = 50.0}
      val vpSquare = Geom2d.boxFromRect {x = 10.0, y = 20.0, width = 200.0, height = 200.0}
      (* Tall viewBox (1:4) into wide viewport (3:1) *)
      val vbTall = Geom2d.boxFromRect {x = ~10.0, y = 30.0, width = 25.0, height = 100.0}
      val vpWide = Geom2d.boxFromRect {x = 5.0, y = ~15.0, width = 300.0, height = 100.0}
    in
      checkCase ("wide-in-square", vbWide, vpSquare);
      checkCase ("tall-in-wide", vbTall, vpWide)
    end

  fun exactReferenceVectors () =
    let
      val vb = Geom2d.boxFromRect {x = 0.0, y = 0.0, width = 100.0, height = 50.0}
      val vp = Geom2d.boxFromRect {x = 10.0, y = 20.0, width = 200.0, height = 200.0}
      val mMeetMid = Geom2d.viewBoxMatrix {
        viewBox = vb, viewport = vp, align = Geom2d.XMidYMid, meetOrSlice = Geom2d.Meet
      }
      val mSliceMaxMin = Geom2d.viewBoxMatrix {
        viewBox = vb, viewport = vp, align = Geom2d.XMaxYMin, meetOrSlice = Geom2d.Slice
      }
      val p00 = Geom2d.applyPoint (mMeetMid, Geom2d.pt (0.0, 0.0))
      val p100 = Geom2d.applyPoint (mMeetMid, Geom2d.pt (100.0, 50.0))
      val s00 = Geom2d.applyPoint (mSliceMaxMin, Geom2d.pt (0.0, 0.0))
      val s100 = Geom2d.applyPoint (mSliceMaxMin, Geom2d.pt (100.0, 50.0))
      val degVb = Geom2d.boxFromRect {x = 0.0, y = 0.0, width = 0.0, height = 50.0}
      val mDeg = Geom2d.viewBoxMatrix {
        viewBox = degVb, viewport = vp, align = Geom2d.XMidYMid, meetOrSlice = Geom2d.Meet
      }
    in
      check ("meet XMidYMid origin -> (10, 70)",
             approx (1.0e~12, #x p00, 10.0) andalso approx (1.0e~12, #y p00, 70.0));
      check ("meet XMidYMid corner -> (210, 170)",
             approx (1.0e~12, #x p100, 210.0) andalso approx (1.0e~12, #y p100, 170.0));
      check ("slice XMaxYMin origin -> (-190, 20)",
             approx (1.0e~12, #x s00, ~190.0) andalso approx (1.0e~12, #y s00, 20.0));
      check ("slice XMaxYMin corner -> (210, 220)",
             approx (1.0e~12, #x s100, 210.0) andalso approx (1.0e~12, #y s100, 220.0));
      check ("zero-width viewBox returns identity",
             approx (1.0e~12, #a mDeg, 1.0) andalso approx (1.0e~12, #d mDeg, 1.0)
             andalso approx (1.0e~12, #e mDeg, 0.0) andalso approx (1.0e~12, #f mDeg, 0.0))
    end

  fun nonFiniteRegressions () =
    let
      val nan = 0.0 / 0.0
      val ok = Geom2d.boxFromRect {x = 0.0, y = 0.0, width = 100.0, height = 50.0}
      val nanVb : Geom2d.box = {minX = nan, minY = 0.0, maxX = 100.0, maxY = 50.0}
      val infVp : Geom2d.box = {minX = 0.0, minY = 0.0, maxX = Real.posInf, maxY = 50.0}
      val tinyVb : Geom2d.box = {minX = 0.0, minY = 0.0, maxX = 1.0e~200, maxY = 1.0e~200}
      val hugeVp : Geom2d.box = {minX = 0.0, minY = 0.0, maxX = 1.0e200, maxY = 1.0e200}
      val m1 = Geom2d.viewBoxMatrix {viewBox = nanVb, viewport = ok, align = Geom2d.XMidYMid, meetOrSlice = Geom2d.Meet}
      val m2 = Geom2d.viewBoxMatrix {viewBox = ok, viewport = infVp, align = Geom2d.XMidYMid, meetOrSlice = Geom2d.Meet}
      val m3 = Geom2d.viewBoxMatrix {viewBox = tinyVb, viewport = hugeVp, align = Geom2d.AlignNone, meetOrSlice = Geom2d.Meet}
    in
      check ("NaN viewBox returns identity", Geom2d.isIdentityMatrix m1);
      check ("Inf viewport returns identity", Geom2d.isIdentityMatrix m2);
      check ("overflowing scale returns identity", Geom2d.isIdentityMatrix m3)
    end

  val tests =
    Test.describe "geom2d/viewbox"
      [Test.it "all-10-aligns-x-meet-slice" allModesWideAndTall,
       Test.it "reference-vectors-and-degenerate" exactReferenceVectors,
       Test.it "non-finite-regressions" nonFiniteRegressions]
end

structure Geom2dViewBoxTestsMain = Main (struct val name = "geom2d/viewbox" val tests = Geom2dViewBoxTests.tests end)
val () = Geom2dViewBoxTestsMain.main ()
