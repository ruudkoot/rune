(* libraries: test/unit rational math/algebra math/realinf geom2d draw compat/pari compat/pari/plot *)
(* M31 Part B black-box acceptance tests for lib/compat/pari/plot:
   PariPlot (all 33 PARI/GP 2.19.1 graphic functions, emptyCanvas,
   and SVG/PS/PNG/PDF export formats). *)

structure PariPlotSuite =
struct
  structure PG = PariGen
  structure PP = PariPlot
  structure RB = RealBall
  structure D = Draw
  structure G2 = Geom2d
  structure ME = MathError

  val ctx0 : PG.ctx = PG.defaultCtx

  fun z (n : int) : IntInf.int = IntInf.fromInt n
  fun gi (n : int) : PG.gen = PG.GInt (z n)
  fun gr (x : real) : PG.gen = PG.GReal (RB.fromRealExact x)
  fun gv (xs : PG.gen list) : PG.gen = PG.GVec (Vector.fromList xs)
  fun gc (xs : PG.gen list) : PG.gen = PG.GCol (Vector.fromList xs)
  fun rv (xs : real list) : real vector = Vector.fromList xs

  fun realArg (g : PG.gen) : real =
    RB.toReal (PG.toRealBall (ctx0, g))

  fun sinFn (g : PG.gen) : PG.gen =
    gr (Math.sin (realArg g))

  fun sqFn (g : PG.gen) : PG.gen =
    let val x = realArg g
    in gr (x * x) end

  fun oscFn (g : PG.gen) : PG.gen =
    let val x = realArg g
    in gr (Math.sin (4.0 * x) + 0.25 * x) end

  fun circleParamFn (g : PG.gen) : PG.gen =
    let val t = realArg g
    in gv [gr (Math.cos t), gr (Math.sin t)] end

  fun isAsciiOnly (s : string) : bool =
    CharVector.all (fn c => Char.ord c >= 0 andalso Char.ord c < 128) s

  fun hasSub (needle : string, hay : string) : bool =
    String.isSubstring needle hay

  fun expectNonEmptyScene (label : string, sc : D.scene) : unit =
    let
      val () = Expect.that (label ^ "-width", Real.isFinite (#widthPt sc) andalso #widthPt sc > 0.0)
      val () = Expect.that (label ^ "-height", Real.isFinite (#heightPt sc) andalso #heightPt sc > 0.0)
      val bb = D.bounds (#root sc)
    in
      case bb of
          G2.EmptyBox => Expect.fail (label ^ ": scene root has EmptyBox bounds")
        | G2.Box b =>
            Expect.that (label ^ "-finite-box",
              Real.isFinite (#minX b) andalso Real.isFinite (#maxX b) andalso
              Real.isFinite (#minY b) andalso Real.isFinite (#maxY b) andalso
              #maxX b >= #minX b andalso #maxY b >= #minY b)
    end

  fun expectPostScriptText (label : string, s : string) : unit =
    (Expect.that (label ^ "-nonempty", String.size s > 32);
     Expect.that (label ^ "-ascii", isAsciiOnly s);
     Expect.that (label ^ "-header", String.isPrefix "%!PS" s);
     Expect.that (label ^ "-bbox", hasSub ("%%BoundingBox", s));
     Expect.that (label ^ "-end", hasSub ("%%EOF", s) orelse hasSub ("showpage", s)))

  fun expectExportPayload (label : string, fmt : PP.format, bytes : Word8Vector.vector) : unit =
    let
      val n = Word8Vector.length bytes
      fun byteAt i = Word8.toInt (Word8Vector.sub (bytes, i))
    in
      case fmt of
          PP.FmtSvg =>
            let val s = Byte.bytesToString bytes
            in
              Expect.that (label ^ "-svg-nonempty", n > 32);
              Expect.that (label ^ "-svg-open", hasSub ("<svg", s));
              Expect.that (label ^ "-svg-close", hasSub ("</svg>", s))
            end
        | PP.FmtPs =>
            expectPostScriptText (label ^ "-ps", Byte.bytesToString bytes)
        | PP.FmtPng =>
            let
              val s = Byte.bytesToString bytes
              val sigOk =
                n > 24 andalso
                byteAt 0 = 137 andalso byteAt 1 = 80 andalso
                byteAt 2 = 78  andalso byteAt 3 = 71 andalso
                byteAt 4 = 13  andalso byteAt 5 = 10 andalso
                byteAt 6 = 26  andalso byteAt 7 = 10
            in
              Expect.that (label ^ "-png-magic", sigOk);
              Expect.that (label ^ "-png-ihdr", hasSub ("IHDR", s));
              Expect.that (label ^ "-png-iend", hasSub ("IEND", s))
            end
        | PP.FmtPdf =>
            let val s = Byte.bytesToString bytes
            in
              Expect.that (label ^ "-pdf-nonempty", n > 32);
              Expect.that (label ^ "-pdf-magic", String.isPrefix "%PDF-" s);
              Expect.that (label ^ "-pdf-eof", hasSub ("%%EOF", s))
            end
    end

  fun expectMathErr (label : string, pred : ME.kind -> bool, f : unit -> 'a) : unit =
    Expect.raises
      (label,
       fn ME.Error {kind, ...} => pred kind | _ => false,
       f)

  fun isDomainOrDim (k : ME.kind) : bool =
    k = ME.Domain orelse k = ME.DimensionMismatch

  fun near (a : real, b : real, tol : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= tol

  (* ---- 1. High-level ASCII and Draw.scene plotting ---- *)

  fun testPlotAscii () =
    let
      val sSin =
        PP.plot ctx0 (sinFn, gr 0.0, gr (2.0 * Math.pi),
          {ymin = NONE, ymax = NONE, width = 60, height = 20})
      val linesSin = String.fields (fn c => c = #"\n") sSin
      val nonBlankSin =
        List.length (List.filter (fn ln => String.size ln > 0) linesSin)

      val sSq =
        PP.plot ctx0 (sqFn, gr ~2.0, gr 2.0,
          {ymin = SOME (RB.fromInt 0), ymax = SOME (RB.fromInt 4), width = 50, height = 16})
      val linesSq = String.fields (fn c => c = #"\n") sSq
      val nonBlankSq =
        List.length (List.filter (fn ln => String.size ln > 0) linesSq)
    in
      Expect.that ("plot-sin-nonempty", String.size sSin > 40);
      Expect.that ("plot-sin-ascii", isAsciiOnly sSin);
      Expect.that ("plot-sin-multiline", nonBlankSin >= 5);
      Expect.that ("plot-sin-has-ink",
        CharVector.exists (fn c => c <> #" " andalso c <> #"\n" andalso c <> #"\r") sSin);
      Expect.that ("plot-sq-nonempty", String.size sSq > 40);
      Expect.that ("plot-sq-ascii", isAsciiOnly sSq);
      Expect.that ("plot-sq-multiline", nonBlankSq >= 5)
    end

  fun testPlothModes () =
    let
      val (scStd, bbStd) = PP.ploth ctx0 (sinFn, gr 0.0, gr (2.0 * Math.pi), 0, 64)
      val (scPar, bbPar) = PP.ploth ctx0 (circleParamFn, gr 0.0, gr (2.0 * Math.pi), 1, 64)
      val (scRec, bbRec) = PP.ploth ctx0 (oscFn, gr ~2.0, gr 2.0, 2, 24)
    in
      expectNonEmptyScene ("ploth-std", scStd);
      Expect.that ("ploth-std-xrange", #xmin bbStd < #xmax bbStd andalso #xmax bbStd > 5.5);
      Expect.that ("ploth-std-yrange", #ymin bbStd <= ~0.8 andalso #ymax bbStd >= 0.8);

      expectNonEmptyScene ("ploth-param", scPar);
      Expect.that ("ploth-param-xrange", #xmin bbPar <= ~0.8 andalso #xmax bbPar >= 0.8);
      Expect.that ("ploth-param-yrange", #ymin bbPar <= ~0.8 andalso #ymax bbPar >= 0.8);

      expectNonEmptyScene ("ploth-recursive", scRec);
      Expect.that ("ploth-recursive-xrange", #xmin bbRec <= ~1.9 andalso #xmax bbRec >= 1.9);
      Expect.that ("ploth-recursive-yrange", #ymin bbRec < #ymax bbRec)
    end

  fun testPlothExportAndPs () =
    let
      val formats =
        [("svg", PP.FmtSvg),
         ("ps", PP.FmtPs),
         ("png", PP.FmtPng),
         ("pdf", PP.FmtPdf)]
      val () =
        List.app (fn (tag, fmt) =>
          expectExportPayload ("plothexport-" ^ tag, fmt,
            PP.plothexport ctx0 (fmt, sinFn, gr ~3.14159, gr 3.14159, 0, 48)))
          formats
      val psTxt = PP.psploth ctx0 (sqFn, gr ~2.0, gr 2.0, 0, 40)
    in
      expectPostScriptText ("psploth-sq", psTxt)
    end

  fun testPlothRawAndPs () =
    let
      val xs = gv [gi 0, gi 1, gi 2, gi 3, gi 4]
      val ys = gv [gi 0, gi 1, gi 4, gi 9, gi 16]
      val xsCol = gc [gr 0.0, gr 0.5, gr 1.0, gr 1.5]
      val ysCol = gc [gr 1.0, gr 1.25, gr 2.0, gr 3.25]

      val scPts = PP.plothraw ctx0 (xs, ys, 0)
      val scLines = PP.plothraw ctx0 (xs, ys, 1)
      val scCols = PP.plothraw ctx0 (xsCol, ysCol, 1)

      val formats =
        [("svg", PP.FmtSvg),
         ("ps", PP.FmtPs),
         ("png", PP.FmtPng),
         ("pdf", PP.FmtPdf)]
      val () =
        List.app (fn (tag, fmt) =>
          expectExportPayload ("plothrawexport-" ^ tag, fmt,
            PP.plothrawexport ctx0 (fmt, xs, ys, 1)))
          formats
      val psRaw = PP.psplothraw ctx0 (xs, ys, 1)
    in
      expectNonEmptyScene ("plothraw-points", scPts);
      expectNonEmptyScene ("plothraw-lines", scLines);
      expectNonEmptyScene ("plothraw-col", scCols);
      expectPostScriptText ("psplothraw", psRaw)
    end

  fun testPlothSizes () =
    let
      val sz = PP.plothsizes ()
    in
      Expect.that ("plothsizes-width", #width sz > 0);
      Expect.that ("plothsizes-height", #height sz > 0);
      Expect.that ("plothsizes-hunit", #hunit sz > 0);
      Expect.that ("plothsizes-vunit", #vunit sz > 0);
      Expect.that ("plothsizes-fwidth", #fwidth sz > 0);
      Expect.that ("plothsizes-fheight", #fheight sz > 0);
      Expect.that ("plothsizes-dpi", #dpi sz > 0)
    end

  (* ---- 2. Low-level rectwindow primitives & compositing ---- *)

  fun testRectwindowLifecycleAndCursor () =
    let
      val cv0 = PP.emptyCanvas
      val cv1 = PP.plotinit (cv0, 0, SOME 400, SOME 300, 0)
      val cv2 = PP.plotinit (cv1, 1, NONE, NONE, 0)
      val (ix, iy) = PP.plotcursor (cv2, 0)
      val cv3 = PP.plotscale (cv2, 0, ~10.0, 10.0, ~5.0, 5.0)
      val cv4 = PP.plotmove (cv3, 0, 1.5, ~2.5)
      val (mx, my) = PP.plotcursor (cv4, 0)
      val cv5 = PP.plotrmove (cv4, 0, 2.0, 4.5)
      val (rx, ry) = PP.plotcursor (cv5, 0)
      val cv6 = PP.plotkill (cv5, 1)
      (* Re-initialize window 0 cleanly *)
      val cv7 = PP.plotinit (cv6, 0, SOME 320, SOME 240, 0)
      val cv8 = PP.plotmove (cv7, 0, 10.0, 20.0)
      val (nx, ny) = PP.plotcursor (cv8, 0)
    in
      Expect.that ("cursor-init-finite", Real.isFinite ix andalso Real.isFinite iy);
      Expect.that ("cursor-after-plotmove", near (mx, 1.5, 1.0e~9) andalso near (my, ~2.5, 1.0e~9));
      Expect.that ("cursor-after-plotrmove", near (rx, 3.5, 1.0e~9) andalso near (ry, 2.0, 1.0e~9));
      expectMathErr ("cursor-after-plotkill", fn k => k = ME.Domain,
        fn () => PP.plotcursor (cv6, 1));
      Expect.that ("cursor-after-reinit", near (nx, 10.0, 1.0e~9) andalso near (ny, 20.0, 1.0e~9))
    end

  fun testRectwindowDrawingPrimitives () =
    let
      val cv = PP.emptyCanvas
      val cv = PP.plotinit (cv, 0, SOME 360, SOME 260, 0)
      val cv = PP.plotscale (cv, 0, 0.0, 100.0, 0.0, 100.0)

      (* Styling attributes *)
      val cv = PP.plotcolor (cv, 0, 2)
      val cv = PP.plotlinetype (cv, 0, 1)
      val cv = PP.plotpointsize (cv, 0, 2.5)
      val cv = PP.plotpointtype (cv, 0, 1)

      (* Polyline (open) and polygon (closed) *)
      val cv = PP.plotlines (cv, 0, rv [10.0, 30.0, 50.0], rv [10.0, 40.0, 20.0], false)
      val cv = PP.plotlines (cv, 0, rv [15.0, 35.0, 25.0], rv [55.0, 55.0, 80.0], true)

      (* Relative line and relative point *)
      val cv = PP.plotmove (cv, 0, 10.0, 10.0)
      val cv = PP.plotrline (cv, 0, 25.0, 15.0)
      val cv = PP.plotrpoint (cv, 0, 5.0, 5.0)

      (* Scatter points *)
      val cv = PP.plotcolor (cv, 0, 3)
      val cv = PP.plotpoints (cv, 0, rv [60.0, 70.0, 80.0], rv [20.0, 35.0, 25.0])

      (* Boxes (stroked and filled, absolute and relative) *)
      val cv = PP.plotmove (cv, 0, 55.0, 50.0)
      val cv = PP.plotbox (cv, 0, 75.0, 70.0, false)
      val cv = PP.plotmove (cv, 0, 78.0, 50.0)
      val cv = PP.plotbox (cv, 0, 92.0, 68.0, true)
      val cv = PP.plotmove (cv, 0, 55.0, 72.0)
      val cv = PP.plotrbox (cv, 0, 15.0, 12.0, false)
      val cv = PP.plotmove (cv, 0, 75.0, 72.0)
      val cv = PP.plotrbox (cv, 0, 15.0, 12.0, true)

      (* Elliptic arcs (stroked and filled) *)
      val cv = PP.plotcolor (cv, 0, 4)
      val cv = PP.plotmove (cv, 0, 25.0, 25.0)
      val cv = PP.plotarc (cv, 0, 12.0, 8.0, 0.0, Math.pi, false)
      val cv = PP.plotmove (cv, 0, 50.0, 25.0)
      val cv = PP.plotarc (cv, 0, 10.0, 10.0, 0.0, 1.5 * Math.pi, true)

      (* Text string *)
      val cv = PP.plotcolor (cv, 0, 1)
      val cv = PP.plotmove (cv, 0, 50.0, 90.0)
      val cv = PP.plotstring (cv, 0, "PARI/GP", 0)

      val sc0 = PP.plotdraw (cv, [(0, 0.0, 0.0)], 0)
    in
      expectNonEmptyScene ("rectwindow-all-prims", sc0)
    end

  fun testClipCopyRecthAndMultiWindowExport () =
    let
      (* Window 0: oversized line clipped by plotclip *)
      val cv = PP.plotinit (PP.emptyCanvas, 0, SOME 200, SOME 150, 0)
      val cv = PP.plotlines (cv, 0, rv [~5000.0, 5000.0], rv [~5000.0, 5000.0], false)
      val cv = PP.plotclip (cv, 0)
      val scClip = PP.plotdraw (cv, [(0, 0.0, 0.0)], 0)

      (* Window 1: copy from window 0, then kill window 0 *)
      val cv = PP.plotinit (cv, 1, SOME 240, SOME 180, 0)
      val cv = PP.plotcopy (cv, 0, 1, 15.0, 10.0, 0)
      val cv = PP.plotkill (cv, 0)
      val scCopy = PP.plotdraw (cv, [(1, 0.0, 0.0)], 0)

      (* Window 2: plotrecth *)
      val cv = PP.plotinit (cv, 2, SOME 260, SOME 180, 0)
      val (cv, bbRect) = PP.plotrecth ctx0 (cv, 2, sqFn, gr ~2.0, gr 2.0, 0, 32)

      (* Window 3: plotrecthraw *)
      val cv = PP.plotinit (cv, 3, SOME 260, SOME 180, 0)
      val rawData = gv [gv [gi 0, gi 1, gi 2, gi 3], gv [gi 1, gi 3, gi 2, gi 5]]
      val cv = PP.plotrecthraw ctx0 (cv, 3, rawData, 1)

      val placements = [(1, 0.0, 0.0), (2, 260.0, 0.0), (3, 0.0, 200.0)]
      val scMulti = PP.plotdraw (cv, placements, 0)
      val psMulti = PP.psdraw (cv, placements, 0)
      val formats =
        [("svg", PP.FmtSvg),
         ("ps", PP.FmtPs),
         ("png", PP.FmtPng),
         ("pdf", PP.FmtPdf)]
    in
      expectNonEmptyScene ("plotclip-scene", scClip);
      (case D.bounds (#root scClip) of
          G2.EmptyBox => Expect.fail "plotclip: empty bounds"
        | G2.Box b =>
            Expect.that ("plotclip-bounded",
              (#maxX b - #minX b) <= 300.0 andalso (#maxY b - #minY b) <= 250.0));

      expectNonEmptyScene ("plotcopy-after-kill", scCopy);
      Expect.that ("plotrecth-xrange", #xmin bbRect < #xmax bbRect);
      Expect.that ("plotrecth-yrange", #ymin bbRect < #ymax bbRect);

      expectNonEmptyScene ("plotdraw-multi", scMulti);
      expectPostScriptText ("psdraw-multi", psMulti);
      List.app (fn (tag, fmt) =>
        expectExportPayload ("plotexport-" ^ tag, fmt,
          PP.plotexport (fmt, cv, placements, 0)))
        formats
    end

  (* ---- 3. Individual primitive isolation checks (string/color/linetype/points) ---- *)

  fun testEachPrimitiveIsolated () =
    let
      fun sceneFor (setup : PP.canvas * int -> PP.canvas) : D.scene =
        let
          val cv0 = PP.plotinit (PP.emptyCanvas, 0, SOME 160, SOME 120, 0)
          val cv1 = setup (cv0, 0)
        in
          PP.plotdraw (cv1, [(0, 0.0, 0.0)], 0)
        end

      val scString = sceneFor (fn (cv, w) =>
        PP.plotstring (PP.plotmove (cv, w, 20.0, 60.0), w, "Test label", 2))
      val scRline = sceneFor (fn (cv, w) =>
        PP.plotrline (PP.plotmove (cv, w, 10.0, 10.0), w, 80.0, 50.0))
      val scRpoint = sceneFor (fn (cv, w) =>
        PP.plotrpoint (PP.plotpointsize (PP.plotpointtype (PP.plotmove (cv, w, 40.0, 40.0), w, 0), w, 3.0), w, 10.0, 10.0))
      val scRbox = sceneFor (fn (cv, w) =>
        PP.plotrbox (PP.plotmove (cv, w, 20.0, 20.0), w, 40.0, 30.0, true))
      val scArc = sceneFor (fn (cv, w) =>
        PP.plotarc (PP.plotmove (cv, w, 80.0, 60.0), w, 30.0, 20.0, 0.0, 2.0 * Math.pi, false))
      val scStyled = sceneFor (fn (cv, w) =>
        let
          val c1 = PP.plotcolor (cv, w, 1)
          val c2 = PP.plotlinetype (c1, w, 2)
        in
          PP.plotlines (c2, w, rv [10.0, 140.0], rv [20.0, 100.0], false)
        end)
    in
      expectNonEmptyScene ("iso-plotstring", scString);
      expectNonEmptyScene ("iso-plotrline", scRline);
      expectNonEmptyScene ("iso-plotrpoint", scRpoint);
      expectNonEmptyScene ("iso-plotrbox", scRbox);
      expectNonEmptyScene ("iso-plotarc", scArc);
      expectNonEmptyScene ("iso-styled-line", scStyled)
    end

  (* ---- 4. Error handling & domain validation ---- *)

  fun testErrors () =
    let
      val cv0 = PP.emptyCanvas
      val cv1 = PP.plotinit (cv0, 0, SOME 200, SOME 150, 0)
      val cvKilled = PP.plotkill (cv1, 0)
    in
      (* Invalid window IDs and dimensions *)
      expectMathErr ("err-plotinit-neg-id", fn k => k = ME.Domain,
        fn () => PP.plotinit (cv0, ~1, SOME 100, SOME 100, 0));
      expectMathErr ("err-plotinit-zero-w", fn k => k = ME.Domain,
        fn () => PP.plotinit (cv0, 0, SOME 0, SOME 100, 0));
      expectMathErr ("err-plotinit-neg-h", fn k => k = ME.Domain,
        fn () => PP.plotinit (cv0, 0, SOME 100, SOME ~10, 0));

      (* Uninitialized / already-killed rectwindow operations *)
      expectMathErr ("err-plotkill-empty", fn k => k = ME.Domain,
        fn () => PP.plotkill (cv0, 0));
      expectMathErr ("err-plotkill-twice", fn k => k = ME.Domain,
        fn () => PP.plotkill (cvKilled, 0));
      expectMathErr ("err-plotcursor-uninit", fn k => k = ME.Domain,
        fn () => PP.plotcursor (cv0, 5));
      expectMathErr ("err-plotmove-uninit", fn k => k = ME.Domain,
        fn () => PP.plotmove (cv0, 5, 1.0, 2.0));
      expectMathErr ("err-plotscale-uninit", fn k => k = ME.Domain,
        fn () => PP.plotscale (cv0, 5, 0.0, 1.0, 0.0, 1.0));
      expectMathErr ("err-plotcopy-uninit-src", fn k => k = ME.Domain,
        fn () => PP.plotcopy (cv1, 9, 0, 0.0, 0.0, 0));
      expectMathErr ("err-plotcopy-uninit-dst", fn k => k = ME.Domain,
        fn () => PP.plotcopy (cv1, 0, 9, 0.0, 0.0, 0));
      expectMathErr ("err-plotdraw-uninit", fn k => k = ME.Domain,
        fn () => PP.plotdraw (cv0, [(0, 0.0, 0.0)], 0));
      expectMathErr ("err-plotexport-uninit", fn k => k = ME.Domain,
        fn () => PP.plotexport (PP.FmtSvg, cv0, [(0, 0.0, 0.0)], 0));
      expectMathErr ("err-psdraw-uninit", fn k => k = ME.Domain,
        fn () => PP.psdraw (cv0, [(0, 0.0, 0.0)], 0));

      (* Mismatched vector lengths *)
      expectMathErr ("err-plothraw-len-mismatch", isDomainOrDim,
        fn () => PP.plothraw ctx0 (gv [gi 1, gi 2, gi 3], gv [gi 1, gi 2], 0));
      expectMathErr ("err-plothrawexport-len-mismatch", isDomainOrDim,
        fn () => PP.plothrawexport ctx0 (PP.FmtSvg, gv [gi 1, gi 2], gv [gi 1], 0));
      expectMathErr ("err-psplothraw-len-mismatch", isDomainOrDim,
        fn () => PP.psplothraw ctx0 (gv [gi 1], gv [gi 1, gi 2], 0));
      expectMathErr ("err-plotlines-len-mismatch", isDomainOrDim,
        fn () => PP.plotlines (cv1, 0, rv [0.0, 1.0], rv [0.0], false));
      expectMathErr ("err-plotpoints-len-mismatch", isDomainOrDim,
        fn () => PP.plotpoints (cv1, 0, rv [0.0, 1.0, 2.0], rv [0.0, 1.0]));
      expectMathErr ("err-plotrecthraw-len-mismatch", isDomainOrDim,
        fn () => PP.plotrecthraw ctx0 (cv1, 0, gv [gv [gi 1, gi 2], gv [gi 1]], 0));

      (* Invalid plot bounds / dimensions *)
      expectMathErr ("err-plot-zero-width", fn k => k = ME.Domain,
        fn () => PP.plot ctx0 (sinFn, gr 0.0, gr 1.0,
          {ymin = NONE, ymax = NONE, width = 0, height = 10}));
      expectMathErr ("err-plot-zero-height", fn k => k = ME.Domain,
        fn () => PP.plot ctx0 (sinFn, gr 0.0, gr 1.0,
          {ymin = NONE, ymax = NONE, width = 20, height = 0}));
      expectMathErr ("err-ploth-inverted-range", fn k => k = ME.Domain,
        fn () => PP.ploth ctx0 (sinFn, gr 5.0, gr 1.0, 0, 16))
    end

  val tests =
    Test.describe "compat/pari/pari_plot_suite"
      [Test.it "plot-ascii" testPlotAscii,
       Test.it "ploth-modes" testPlothModes,
       Test.it "plothexport-and-psploth" testPlothExportAndPs,
       Test.it "plothraw-and-export" testPlothRawAndPs,
       Test.it "plothsizes" testPlothSizes,
       Test.it "rectwindow-lifecycle-cursor" testRectwindowLifecycleAndCursor,
       Test.it "rectwindow-drawing-primitives" testRectwindowDrawingPrimitives,
       Test.it "clip-copy-recth-multiwindow-export" testClipCopyRecthAndMultiWindowExport,
       Test.it "isolated-primitives" testEachPrimitiveIsolated,
       Test.it "error-handling" testErrors]
end

structure PariPlotSuiteMain =
  Main (struct val name = "compat/pari/pari_plot_suite" val tests = PariPlotSuite.tests end)
val () = PariPlotSuiteMain.main ()
