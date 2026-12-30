(* libraries: test/unit rational random math/algebra math/realinf math/ncalg geom2d draw compat/pari compat/pari/plot *)
(* M31 Part B black-box acceptance tests for lib/compat/pari/plot:
   PariPlot (all 33 PARI/GP 2.19.1 graphic functions, emptyCanvas,
   and SVG/PS/PNG/PDF export formats). *)

structure PariPlotSuite =
struct
  structure PG = PariGen
  structure PP = PariPlot
  structure RB = RealBall
  structure CB = ComplexBall
  structure D = Draw
  structure G2 = Geom2d
  structure ME = MathError

  val ctx0 : PG.ctx = PG.defaultCtx

  fun z (n : int) : IntInf.int = IntInf.fromInt n
  fun gi (n : int) : PG.gen = PG.GInt (z n)
  fun gr (x : real) : PG.gen = PG.GReal (RB.fromRealExact x)
  fun gcx (x : real, y : real) : PG.gen =
    PG.GComplex (CB.rect (RB.fromRealExact x, RB.fromRealExact y))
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

  (* ---- 5. Bitmask flags, complex curves, multi-curve & splines ---- *)

  fun testFlagsComplexAndMultiCurve () =
    let
      fun unitCircleCplx (g : PG.gen) : PG.gen =
        let val t = realArg g
        in gcx (Math.cos t, Math.sin t) end

      fun multiCplx (g : PG.gen) : PG.gen =
        let val t = realArg g
        in gv [gcx (Math.cos t, Math.sin t), gcx (t, t)] end

      fun multiReal (g : PG.gen) : PG.gen =
        let val x = realArg g
        in gv [gr (Math.sin x), gr (Math.cos x), gr (0.5 * x)] end

      fun bigSin (g : PG.gen) : PG.gen =
        gr (1.0e6 * Math.sin (realArg g))

      fun tinySin (g : PG.gen) : PG.gen =
        gr (1.0e~6 * Math.sin (realArg g))

      (* Complex flag 4096: scalar and multi-curve in ploth *)
      val (scCplx, bbCplx) = PP.ploth ctx0 (unitCircleCplx, gr 0.0, gr (2.0 * Math.pi), 4096, 64)
      val (scCplxMulti, bbCplxMulti) = PP.ploth ctx0 (multiCplx, gr 0.0, gr (2.0 * Math.pi), 4096, 48)
      val (scMultiReal, bbMultiReal) = PP.ploth ctx0 (multiReal, gr 0.0, gr (2.0 * Math.pi), 0, 48)

      (* Splines at extreme data scales (1e6 and 1e-6) + Points_too + No_MinMax + Same_ticks *)
      val (scBigSp, _) = PP.ploth ctx0 (bigSin, gr 0.0, gr (2.0 * Math.pi), 256 + 128, 32)
      val (scTinySp, _) = PP.ploth ctx0 (tinySin, gr 0.0, gr (2.0 * Math.pi), 256, 32)
      val (scNoChrome, _) = PP.ploth ctx0 (sinFn, gr 0.0, gr (2.0 * Math.pi),
        8 + 16 + 32 + 512 + 1024 + 2048 + 8192, 40)
      val (scPtsOnly, _) = PP.ploth ctx0 (sinFn, gr 0.0, gr (2.0 * Math.pi), 64, 32)
      val (scBothBits, _) = PP.ploth ctx0 (sinFn, gr 0.0, gr (2.0 * Math.pi), 64 + 128, 32)

      (* plotrecth with flagNoLines (64) + noFrame/noAxes: MUST draw points (not empty!) *)
      val cv0 = PP.plotinit (PP.emptyCanvas, 0, SOME 240, SOME 160, 0)
      val (cvPts, bbPts) = PP.plotrecth ctx0 (cv0, 0, sqFn, gr ~2.0, gr 2.0, 64 + 32 + 8 + 16, 24)
      val scRectPts = PP.plotdraw (cvPts, [(0, 0.0, 0.0)], 0)

      (* plotrecth with flagComplex (4096) *)
      val cvC0 = PP.plotinit (PP.emptyCanvas, 0, SOME 240, SOME 240, 0)
      val (cvC1, bbRectCplx) = PP.plotrecth ctx0 (cvC0, 0, unitCircleCplx, gr 0.0, gr (2.0 * Math.pi), 4096, 48)
      val scRectCplx = PP.plotdraw (cvC1, [(0, 0.0, 0.0)], 0)

      (* plothraw flag combinations: 64 (no_Lines), 128 (Points_too), 256 (Splines), 32 (no_Frame) *)
      val xs = gv [gi 0, gi 1, gi 2, gi 3, gi 4]
      val ys = gv [gi 0, gi 2, gi 1, gi 4, gi 3]
      val scRawNoLines = PP.plothraw ctx0 (xs, ys, 64)
      val scRawBoth = PP.plothraw ctx0 (xs, ys, 128)
      val scRawSplines = PP.plothraw ctx0 (xs, ys, 256 + 128)
      val scRawNoFrame = PP.plothraw ctx0 (xs, ys, 32)

      (* plotrecthraw: non-parametric [X, Y1, Y2] (3 vectors!), parametric 4 vectors, complex [Z] *)
      val ys2 = gv [gi 4, gi 3, gi 2, gi 1, gi 0]
      val cvR0 = PP.plotinit (PP.emptyCanvas, 0, SOME 240, SOME 180, 0)
      val cvRNonParam = PP.plotrecthraw ctx0 (cvR0, 0, gv [xs, ys, ys2], 0)
      val scRNonParam = PP.plotdraw (cvRNonParam, [(0, 0.0, 0.0)], 0)

      val cvRParam = PP.plotrecthraw ctx0 (cvR0, 0, gv [xs, ys, xs, ys2], 1)
      val scRParam = PP.plotdraw (cvRParam, [(0, 0.0, 0.0)], 0)

      val zs = gv [gcx (0.0, 0.0), gcx (1.0, 2.0), gcx (2.0, 1.0), gcx (3.0, 3.0)]
      val cvRCplx = PP.plotrecthraw ctx0 (cvR0, 0, gv [zs], 4096)
      val scRCplx = PP.plotdraw (cvRCplx, [(0, 0.0, 0.0)], 0)

      val cvRPts = PP.plotrecthraw ctx0 (cvR0, 0, gv [xs, ys], 64 + 32 + 8 + 16)
      val scRPts = PP.plotdraw (cvRPts, [(0, 0.0, 0.0)], 0)
    in
      expectNonEmptyScene ("ploth-complex-circle", scCplx);
      Expect.that ("ploth-complex-xrange", #xmin bbCplx <= ~0.8 andalso #xmax bbCplx >= 0.8);
      Expect.that ("ploth-complex-yrange", #ymin bbCplx <= ~0.8 andalso #ymax bbCplx >= 0.8);

      expectNonEmptyScene ("ploth-complex-multi", scCplxMulti);
      Expect.that ("ploth-complex-multi-xmax", #xmax bbCplxMulti >= 5.0);

      expectNonEmptyScene ("ploth-multi-real", scMultiReal);
      Expect.that ("ploth-multi-real-ymax", #ymax bbMultiReal >= 2.5);

      expectNonEmptyScene ("ploth-big-splines", scBigSp);
      expectNonEmptyScene ("ploth-tiny-splines", scTinySp);
      expectNonEmptyScene ("ploth-no-chrome", scNoChrome);
      expectNonEmptyScene ("ploth-points-only", scPtsOnly);
      expectNonEmptyScene ("ploth-nolines-and-points", scBothBits);

      expectNonEmptyScene ("plotrecth-points-only-nochrome", scRectPts);
      Expect.that ("plotrecth-points-yrange", #ymax bbPts >= 3.5);

      expectNonEmptyScene ("plotrecth-complex", scRectCplx);
      Expect.that ("plotrecth-complex-bounds", #xmin bbRectCplx <= ~0.8 andalso #xmax bbRectCplx >= 0.8);

      expectNonEmptyScene ("plothraw-nolines", scRawNoLines);
      expectNonEmptyScene ("plothraw-points-too", scRawBoth);
      expectNonEmptyScene ("plothraw-splines", scRawSplines);
      expectNonEmptyScene ("plothraw-noframe", scRawNoFrame);

      expectNonEmptyScene ("plotrecthraw-nonparam-3vec", scRNonParam);
      expectNonEmptyScene ("plotrecthraw-param-4vec", scRParam);
      expectNonEmptyScene ("plotrecthraw-complex-1vec", scRCplx);
      expectNonEmptyScene ("plotrecthraw-points-only-nochrome", scRPts)
    end

  (* ---- 6. Poles, singularities, constants, and extreme IEEE-754 ranges ---- *)

  fun testPolesConstantsAndExtremeRanges () =
    let
      fun poleOffGrid (g : PG.gen) : PG.gen =
        let val x = realArg g
        in gr (1.0 / (x - 0.00123)) end

      fun poleNearZero (g : PG.gen) : PG.gen =
        let val x = realArg g
        in gr (1.0 / (x - 1.0e~12)) end

      fun doublePole (g : PG.gen) : PG.gen =
        let val x = realArg g
        in gr (1.0 / (x * x)) end

      fun tanFn (g : PG.gen) : PG.gen =
        gr (Math.tan (realArg g))

      fun raisingPole (g : PG.gen) : PG.gen =
        let val x = realArg g
        in
          if Real.abs x < 0.05 then
            ME.raiseError (ME.DivByZero, "test", "pole")
          else gr (1.0 / x)
        end

      fun const5 (_ : PG.gen) : PG.gen = gr 5.0
      fun constHuge (_ : PG.gen) : PG.gen = gr 1.0e16
      fun constNegHuge (_ : PG.gen) : PG.gen = gr ~1.0e16
      fun idFn (g : PG.gen) : PG.gen = g

      (* Poles in ploth (uniform and adaptive) and plotrecth *)
      val (scPole1, bbPole1) = PP.ploth ctx0 (poleOffGrid, gr ~1.0, gr 1.0, 0, 64)
      val (scPole2, bbPole2) = PP.ploth ctx0 (poleNearZero, gr ~1.0, gr 1.0, 0, 65)
      val (scDblPole, bbDblPole) = PP.ploth ctx0 (doublePole, gr ~1.0, gr 1.0, 0, 64)
      val (scTan, bbTan) = PP.ploth ctx0 (tanFn, gr ~4.0, gr 4.0, 0, 64)
      val (scRaise, bbRaise) = PP.ploth ctx0 (raisingPole, gr ~1.0, gr 1.0, 0, 48)

      val cvP0 = PP.plotinit (PP.emptyCanvas, 0, SOME 240, SOME 180, 0)
      val (cvP1, bbRectPole) = PP.plotrecth ctx0 (cvP0, 0, poleNearZero, gr ~1.0, gr 1.0, 0, 65)
      val scRectPole = PP.plotdraw (cvP1, [(0, 0.0, 0.0)], 0)

      (* Constant functions including 1e16 (where 1e16 + 1.0 == 1e16 in binary64!) *)
      val ascConst5 = PP.plot ctx0 (const5, gr 0.0, gr 1.0, {ymin = NONE, ymax = NONE, width = 20, height = 8})
      val ascConstHuge = PP.plot ctx0 (constHuge, gr 0.0, gr 1.0, {ymin = NONE, ymax = NONE, width = 20, height = 8})
      val ascConstNegHuge = PP.plot ctx0 (constNegHuge, gr 0.0, gr 1.0,
        {ymin = SOME (RB.fromRealExact ~1.0e16), ymax = NONE, width = 20, height = 8})
      val (scConstHuge, bbConstHuge) = PP.ploth ctx0 (constHuge, gr 0.0, gr 1.0, 0, 16)
      val (cvCH, bbRectCH) = PP.plotrecth ctx0 (cvP0, 0, constHuge, gr 0.0, gr 1.0, 0, 16)
      val scRectCH = PP.plotdraw (cvCH, [(0, 0.0, 0.0)], 0)

      (* Huge domain [-1e308, 1e308] where b - a overflows to +Inf *)
      val ascHugeDom = PP.plot ctx0 (const5, gr ~1.0e308, gr 1.0e308,
        {ymin = NONE, ymax = NONE, width = 21, height = 9})
      val ascHugeY = PP.plot ctx0 (idFn, gr ~1.0e308, gr 1.0e308,
        {ymin = NONE, ymax = NONE, width = 21, height = 9})
      val (scHugeDom, bbHugeDom) = PP.ploth ctx0 (const5, gr ~1.0e308, gr 1.0e308, 0, 16)
      val (cvHD, bbRectHD) = PP.plotrecth ctx0 (cvP0, 0, const5, gr ~1.0e308, gr 1.0e308, 0, 16)
      val scRectHD = PP.plotdraw (cvHD, [(0, 0.0, 0.0)], 0)

      (* 1x1 and 2x1 ASCII edge cases *)
      val asc1x1 = PP.plot ctx0 (sinFn, gr 0.0, gr 1.0, {ymin = NONE, ymax = NONE, width = 1, height = 1})
      val asc2x1 = PP.plot ctx0 (poleNearZero, gr ~1.0, gr 1.0,
        {ymin = SOME (RB.fromInt ~10), ymax = SOME (RB.fromInt 10), width = 15, height = 5})
    in
      expectNonEmptyScene ("pole-offgrid-ploth", scPole1);
      Expect.that ("pole-offgrid-finite", Real.isFinite (#ymin bbPole1) andalso Real.isFinite (#ymax bbPole1));

      expectNonEmptyScene ("pole-nearzero-ploth", scPole2);
      (* Robust Y clamping must prevent single 1e12 sample from blowing up y bounds *)
      Expect.that ("pole-nearzero-clamped", Real.abs (#ymin bbPole2) < 1.0e6 andalso Real.abs (#ymax bbPole2) < 1.0e6);

      expectNonEmptyScene ("double-pole-ploth", scDblPole);
      Expect.that ("double-pole-finite", Real.isFinite (#ymin bbDblPole) andalso Real.isFinite (#ymax bbDblPole));

      expectNonEmptyScene ("tan-ploth", scTan);
      Expect.that ("tan-clamped", Real.abs (#ymin bbTan) < 100.0 andalso Real.abs (#ymax bbTan) < 100.0);

      expectNonEmptyScene ("raising-pole-ploth", scRaise);
      Expect.that ("raising-pole-finite", Real.isFinite (#ymin bbRaise) andalso Real.isFinite (#ymax bbRaise));

      expectNonEmptyScene ("pole-nearzero-plotrecth", scRectPole);
      Expect.that ("pole-nearzero-rect-clamped",
        Real.abs (#ymin bbRectPole) < 1.0e6 andalso Real.abs (#ymax bbRectPole) < 1.0e6);

      Expect.that ("ascii-const5-ink", hasSub ("*", ascConst5) andalso isAsciiOnly ascConst5);
      Expect.that ("ascii-const1e16-ink", hasSub ("*", ascConstHuge) andalso isAsciiOnly ascConstHuge);
      Expect.that ("ascii-const-neg1e16-ink", hasSub ("*", ascConstNegHuge) andalso isAsciiOnly ascConstNegHuge);
      expectNonEmptyScene ("ploth-const1e16", scConstHuge);
      Expect.that ("ploth-const1e16-finite", Real.isFinite (#ymin bbConstHuge) andalso #ymin bbConstHuge < #ymax bbConstHuge);
      expectNonEmptyScene ("plotrecth-const1e16", scRectCH);
      Expect.that ("plotrecth-const1e16-span", #ymin bbRectCH < #ymax bbRectCH);

      Expect.that ("ascii-huge-dom", hasSub ("*", ascHugeDom) andalso hasSub ("|", ascHugeDom));
      Expect.that ("ascii-huge-y",
        hasSub ("*", ascHugeY) andalso hasSub ("-", ascHugeY) andalso hasSub ("|", ascHugeY));
      expectNonEmptyScene ("ploth-huge-dom", scHugeDom);
      Expect.that ("ploth-huge-dom-finite", Real.isFinite (#xmin bbHugeDom) andalso Real.isFinite (#xmax bbHugeDom));
      expectNonEmptyScene ("plotrecth-huge-dom", scRectHD);
      Expect.that ("plotrecth-huge-dom-finite", Real.isFinite (#xmin bbRectHD) andalso Real.isFinite (#xmax bbRectHD));

      Expect.that ("ascii-1x1-len", String.size asc1x1 = 2);
      Expect.that ("ascii-pole-bounded", isAsciiOnly asc2x1 andalso String.size asc2x1 > 20)
    end

  (* ---- 7. Rectwindow semantics: cursor, reversed scale, clip, copy corners, plotstring ---- *)

  fun testRectwindowEdgeSemantics () =
    let
      (* Vector plotlines/plotpoints MUST NOT move cursor; plotrline/plotrpoint MUST move it *)
      val cv0 = PP.plotinit (PP.emptyCanvas, 0, SOME 200, SOME 200, 0)
      val cv1 = PP.plotmove (cv0, 0, 12.0, 34.0)
      val cv2 = PP.plotlines (cv1, 0, rv [0.0, 50.0, 100.0], rv [0.0, 60.0, 90.0], false)
      val (cx1, cy1) = PP.plotcursor (cv2, 0)
      val cv3 = PP.plotpoints (cv2, 0, rv [70.0, 80.0], rv [20.0, 30.0])
      val (cx2, cy2) = PP.plotcursor (cv3, 0)
      val cv4 = PP.plotrline (cv3, 0, 10.0, ~4.0)
      val (cx3, cy3) = PP.plotcursor (cv4, 0)
      val cv5 = PP.plotrpoint (cv4, 0, ~2.0, 5.0)
      val (cx4, cy4) = PP.plotcursor (cv5, 0)

      (* Reversed plotscale + huge plotscale [-1e308, 1e308] *)
      val cvRev = PP.plotscale (cv0, 0, 10.0, ~10.0, 5.0, ~5.0)
      val cvRev1 = PP.plotmove (cvRev, 0, 2.5, ~1.5)
      val (rx, ry) = PP.plotcursor (cvRev1, 0)
      val (cvRev2, _) = PP.plotrecth ctx0 (cvRev1, 0, sinFn, gr ~3.0, gr 3.0, 4 (* no_Rescale *), 24)
      val scRev = PP.plotdraw (cvRev2, [(0, 0.0, 0.0)], 0)

      val cvMax = PP.plotscale (cv0, 0, ~1.0e308, 1.0e308, ~1.0e308, 1.0e308)
      val (mx0, my0) = PP.plotcursor (cvMax, 0)
      val cvMax1 = PP.plotmove (cvMax, 0, 0.0, 0.0)
      val cvMax2 = PP.plotarc (cvMax1, 0, 5.0e307, 5.0e307, ~1.0e308, 1.0e308, false)
      val cvMax3 = PP.plotarc (cvMax2, 0, 2.0e307, 1.0e307, Math.pi, 0.0, true)
      val scMax = PP.plotdraw (cvMax3, [(0, 0.0, 0.0)], 0)

      (* Repeated plotclip (80x) must remain depth <= 1 and export PNG without RasterLimitError,
         and must NOT clip strings! *)
      val cvClip0 = PP.plotinit (PP.emptyCanvas, 0, SOME 120, SOME 90, 0)
      val cvClip1 = PP.plotlines (cvClip0, 0, rv [~500.0, 500.0], rv [~500.0, 500.0], false)
      val cvClip2 = PP.plotstring (PP.plotmove (cvClip1, 0, 10.0, 45.0), 0, "Unclipped", 0)
      fun clipN (0, c) = c | clipN (k, c) = clipN (k - 1, PP.plotclip (c, 0))
      val cvClip80 = clipN (80, cvClip2)
      val pngClip80 = PP.plotexport (PP.FmtPng, cvClip80, [(0, 0.0, 0.0)], 0)
      val psClip80 = PP.psdraw (cvClip80, [(0, 0.0, 0.0)], 0)

      (* plotcopy corner flags: 0=NW, 2=SW, 4=SE, 6=NE + self-copy *)
      val cvCp = PP.plotinit (PP.emptyCanvas, 0, SOME 40, SOME 20, 0)
      val cvCp = PP.plotbox (PP.plotmove (cvCp, 0, 0.0, 0.0), 0, 40.0, 20.0, true)
      val cvCp = PP.plotinit (cvCp, 1, SOME 200, SOME 100, 0)
      fun copiedBox (flag : int) : G2.box =
        let
          val c = PP.plotcopy (cvCp, 0, 1, 10.0, 5.0, flag)
          val sc = PP.plotdraw (c, [(1, 0.0, 0.0)], 0)
        in
          case D.bounds (#root sc) of
            G2.Box b => b
          | G2.EmptyBox => (Expect.fail "plotcopy corner: empty box"; {minX = 0.0, minY = 0.0, maxX = 0.0, maxY = 0.0})
        end
      val bNW = copiedBox 0
      val bSW = copiedBox 2
      val bSE = copiedBox 4
      val bNE = copiedBox 6
      val cvSelf = PP.plotcopy (cvCp, 0, 0, 50.0, 0.0, 0)
      val scSelf = PP.plotdraw (cvSelf, [(0, 0.0, 0.0)], 0)

      (* plotstring flags 0..63 (alignment + HGAP=16 + VGAP=32), ASCII '-' (never '~') in PS *)
      val cvStr = PP.plotinit (PP.emptyCanvas, 0, SOME 200, SOME 120, 0)
      val cvStr = PP.plotmove (cvStr, 0, 100.0, 60.0)
      fun strBox (fl : int) : G2.box =
        let
          val c = PP.plotstring (cvStr, 0, "Label", fl)
          val sc = PP.plotdraw (c, [(0, 0.0, 0.0)], 0)
        in
          case D.bounds (#root sc) of
            G2.Box b => b
          | G2.EmptyBox => (Expect.fail "plotstring: empty box"; {minX = 0.0, minY = 0.0, maxX = 0.0, maxY = 0.0})
        end
      val sbLeft = strBox 0
      val sbRight = strBox 2
      val sbLeftGap = strBox 16
      val sbRightTopGap = strBox (2 + 8 + 16 + 32)
      val psStrAll = PP.psdraw (PP.plotstring (cvStr, 0, "Val -123 (ok)", 2 + 8 + 16 + 32), [(0, 0.0, 0.0)], 0)

      (* Huge placement offset in psdraw must NOT crash Real.ceil with Overflow *)
      val psHugeOff = PP.psdraw (cvCp, [(0, 1.0e15, 0.0)], 0)
    in
      Expect.that ("cursor-unchanged-plotlines", near (cx1, 12.0, 1.0e~9) andalso near (cy1, 34.0, 1.0e~9));
      Expect.that ("cursor-unchanged-plotpoints", near (cx2, 12.0, 1.0e~9) andalso near (cy2, 34.0, 1.0e~9));
      Expect.that ("cursor-moved-plotrline", near (cx3, 22.0, 1.0e~9) andalso near (cy3, 30.0, 1.0e~9));
      Expect.that ("cursor-moved-plotrpoint", near (cx4, 20.0, 1.0e~9) andalso near (cy4, 35.0, 1.0e~9));

      Expect.that ("reversed-scale-cursor", near (rx, 2.5, 1.0e~9) andalso near (ry, ~1.5, 1.0e~9));
      expectNonEmptyScene ("reversed-scale-plotrecth", scRev);
      Expect.that ("huge-scale-cursor-finite", Real.isFinite mx0 andalso Real.isFinite my0);
      expectNonEmptyScene ("huge-scale-arc", scMax);

      expectExportPayload ("plotclip-80x-png", PP.FmtPng, pngClip80);
      Expect.that ("plotclip-keeps-string", hasSub ("(Unclipped)", psClip80));

      (* Corner offsets: NW=(10,5), SW=(10,75), SE=(150,75), NE=(150,5) *)
      Expect.that ("plotcopy-NW", near (#minX bNW, 10.0, 1.0e~6) andalso near (#minY bNW, 5.0, 1.0e~6));
      Expect.that ("plotcopy-SW", near (#minX bSW, 10.0, 1.0e~6) andalso near (#minY bSW, 75.0, 1.0e~6));
      Expect.that ("plotcopy-SE", near (#minX bSE, 150.0, 1.0e~6) andalso near (#minY bSE, 75.0, 1.0e~6));
      Expect.that ("plotcopy-NE", near (#minX bNE, 150.0, 1.0e~6) andalso near (#minY bNE, 5.0, 1.0e~6));
      expectNonEmptyScene ("plotcopy-self", scSelf);

      Expect.that ("plotstring-right-left-of-left", #minX sbRight < #minX sbLeft);
      Expect.that ("plotstring-hgap-shifts-right", #minX sbLeftGap > #minX sbLeft + 2.0);
      Expect.that ("plotstring-top-vgap-below-bottom", #minY sbRightTopGap > #minY sbLeft);
      expectPostScriptText ("plotstring-ps-flags", psStrAll);
      Expect.that ("plotstring-ps-no-tilde", not (hasSub ("~", psStrAll)));

      expectPostScriptText ("psdraw-huge-offset", psHugeOff);
      Expect.that ("psdraw-huge-offset-no-tilde", not (hasSub ("~", psHugeOff)))
    end

  (* ---- 8. Security / DoS / resource budget caps ---- *)

  fun testSecurityAndResourceCaps () =
    let
      val cv0 = PP.plotinit (PP.emptyCanvas, 0, SOME 120, SOME 90, 0)
      val pts1000 = Vector.tabulate (1000, fn i => Real.fromInt i * 0.1)
      val cvBigLine = PP.plotlines (cv0, 0, pts1000, pts1000, false)
      fun addLines (0, c) = c
        | addLines (k, c) = addLines (k - 1, PP.plotrline (c, 0, 1.0, 0.5))
      val cv64Prims = addLines (64, cv0)

      fun selfCopyLoop (0, c) = c
        | selfCopyLoop (k, c) = selfCopyLoop (k - 1, PP.plotcopy (c, 0, 0, 1.0, 1.0, 0))

      fun initManyWindows (n : int) : PP.canvas =
        let
          fun loop (i, c) = if i >= n then c else loop (i + 1, PP.plotinit (c, i, SOME 16, SOME 16, 0))
        in loop (0, PP.emptyCanvas) end

      val bigStr = CharVector.tabulate (70000, fn _ => #"a")
      val cv5000 = PP.plotinit (PP.emptyCanvas, 0, SOME 5000, SOME 5000, 0)
      val cvMaxCur = PP.plotmove (cv0, 0, 1.0e308, 0.0)
      fun garbageVecFn (_ : PG.gen) : PG.gen = gv [PG.GStr "bad", PG.GStr "bad"]
    in
      expectMathErr ("cap-ascii-huge-width", fn k => k = ME.Budget,
        fn () => PP.plot ctx0 (sinFn, gr 0.0, gr 1.0, {ymin = NONE, ymax = NONE, width = 100000, height = 10}));
      expectMathErr ("cap-ascii-huge-height", fn k => k = ME.Budget,
        fn () => PP.plot ctx0 (sinFn, gr 0.0, gr 1.0, {ymin = NONE, ymax = NONE, width = 10, height = 100000}));
      expectMathErr ("cap-ploth-huge-npts", fn k => k = ME.Budget,
        fn () => PP.ploth ctx0 (sinFn, gr 0.0, gr 1.0, 0, 1000000));
      expectMathErr ("cap-plotrecth-huge-npts", fn k => k = ME.Budget,
        fn () => PP.plotrecth ctx0 (cv0, 0, sinFn, gr 0.0, gr 1.0, 0, 1000000));
      expectMathErr ("cap-plotinit-huge-dim", fn k => k = ME.Budget,
        fn () => PP.plotinit (PP.emptyCanvas, 0, SOME 100000000, SOME 100, 0));
      expectMathErr ("cap-max-windows", fn k => k = ME.Budget,
        fn () => initManyWindows 1025);
      expectMathErr ("cap-plotcopy-point-bomb", fn k => k = ME.Budget,
        fn () => selfCopyLoop (10, cvBigLine));
      expectMathErr ("cap-plotcopy-prim-bomb", fn k => k = ME.Budget,
        fn () => selfCopyLoop (14, cv64Prims));
      expectMathErr ("cap-plotstring-huge", fn k => k = ME.Budget,
        fn () => PP.plotstring (cv0, 0, bigStr, 0));
      Expect.raises ("cap-png-5000x5000",
        fn DrawRaster.RasterLimitError _ => true | _ => false,
        fn () => PP.plotexport (PP.FmtPng, cv5000, [(0, 0.0, 0.0)], 0));
      expectMathErr ("err-plotrline-overflow", fn k => k = ME.Domain,
        fn () => PP.plotrline (cvMaxCur, 0, 1.0e308, 0.0));
      expectMathErr ("err-plotrpoint-overflow", fn k => k = ME.Domain,
        fn () => PP.plotrpoint (cvMaxCur, 0, 1.0e308, 0.0));
      expectMathErr ("err-plotarc-neg-radius", fn k => k = ME.Domain,
        fn () => PP.plotarc (cv0, 0, ~1.0, 5.0, 0.0, 1.0, false));
      expectMathErr ("err-plotpointsize-neg", fn k => k = ME.Domain,
        fn () => PP.plotpointsize (cv0, 0, ~0.5));
      expectMathErr ("err-plotcolor-neg", fn k => k = ME.Domain,
        fn () => PP.plotcolor (cv0, 0, ~1));
      expectMathErr ("err-ploth-garbage-vec", fn k => k = ME.Domain,
        fn () => PP.ploth ctx0 (garbageVecFn, gr 0.0, gr 1.0, 1, 16));
      expectMathErr ("err-plotrecthraw-1vec-nonparam", fn k => k = ME.Domain,
        fn () => PP.plotrecthraw ctx0 (cv0, 0, gv [gv [gi 1, gi 2]], 0))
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
       Test.it "error-handling" testErrors,
       Test.it "flags-complex-and-multicurve" testFlagsComplexAndMultiCurve,
       Test.it "poles-constants-and-extreme-ranges" testPolesConstantsAndExtremeRanges,
       Test.it "rectwindow-edge-semantics" testRectwindowEdgeSemantics,
       Test.it "security-and-resource-caps" testSecurityAndResourceCaps]
end

structure PariPlotSuiteMain =
  Main (struct val name = "compat/pari/pari_plot_suite" val tests = PariPlotSuite.tests end)
val () = PariPlotSuiteMain.main ()
