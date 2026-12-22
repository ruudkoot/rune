(* Standalone Rune-only example: lib/math/realinf as the numerical backbone of a
   computer algebra system:
     - Isolates and lifts real & complex algebraic roots of Wilkinson W_15
       and Mignotte polynomials into RealInf.t / ComplexInf.t
     - Runs arbitrary-precision BallLinAlg on ill-conditioned 20x20 Hilbert
       matrices (solve + verified inverse) and PSLQ to discover minimal
       polynomials and Machin-like pi relations
     - Computes certified tanh-sinh singular integrals
       (int_0^1 ln(x)/(1-x) dx = -pi^2/6) and RealInf.fromIntegral lifts
     - Renders a 2-panel precision-convergence & singular-quadrature figure
       via lib/plot -> validated PNG / SVG 2 / PDF 2.0.
   Supports optional --out DIR (or --out=DIR) and -h/--help. *)
structure CasNumericalEngineExample =
struct
  structure BF = BigFloat
  structure RB = RealBall
  structure CB = ComplexBall
  structure RC = RealConst
  structure RE = RealElem
  structure BL = BallLinAlg
  structure BC = BallCalc
  structure RI = RealInf
  structure CI = ComplexInf
  structure R = Rational

  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("cas_numerical_engine failed: " ^ msg)

  fun z (n : int) : IntInf.int = IntInf.fromInt n
  fun q (p : int, d : int) : R.t = R.make (z p, z d)

  fun fmt2 (x : real) : string =
    if not (Real.isFinite x) then
      if x > 0.0 then "inf" else if x < 0.0 then "-inf" else "nan"
    else if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME 2)) (~x)
    else Real.fmt (StringCvt.FIX (SOME 2)) x

  fun hasBytesPrefix (v : Word8Vector.vector, expected : Word8.word list) : bool =
    let
      fun lp (_, []) = true
        | lp (i, w :: rest) =
            i < Word8Vector.length v
            andalso Word8Vector.sub (v, i) = w
            andalso lp (i + 1, rest)
    in
      lp (0, expected)
    end

  fun hasAsciiPrefix (v : Word8Vector.vector, s : string) : bool =
    let
      val n = String.size s
      fun lp i =
        if i >= n then true
        else Word8.toInt (Word8Vector.sub (v, i)) = Char.ord (String.sub (s, i))
             andalso lp (i + 1)
    in
      Word8Vector.length v >= n andalso lp 0
    end

  fun imageLumaVariance (img : Image.t) : real =
    let
      val w = Image.width img
      val h = Image.height img
      val stepX = Int.max (1, w div 80)
      val stepY = Int.max (1, h div 60)
      fun scanY (y, n, s1, s2) =
        if y >= h then (n, s1, s2)
        else
          let
            fun scanX (x, cn, cs1, cs2) =
              if x >= w then (cn, cs1, cs2)
              else
                let
                  val (r, g, b, _) = Image.getRgba8 (img, x, y)
                  val luma =
                    0.299 * Real.fromInt (Word8.toInt r)
                    + 0.587 * Real.fromInt (Word8.toInt g)
                    + 0.114 * Real.fromInt (Word8.toInt b)
                in
                  scanX (x + stepX, cn + 1, cs1 + luma, cs2 + luma * luma)
                end
            val (n1, s1', s2') = scanX (0, n, s1, s2)
          in
            scanY (y + stepY, n1, s1', s2')
          end
      val (cnt, sum1, sum2) = scanY (0, 0, 0.0, 0.0)
    in
      if cnt < 2 then 0.0
      else
        let val mu = sum1 / Real.fromInt cnt
        in Real.max (0.0, sum2 / Real.fromInt cnt - mu * mu) end
    end

  fun readAllBytes (path : string) : Word8Vector.vector option =
    let
      val ins = BinIO.openIn path
      fun lp acc =
        let val chunk = BinIO.inputN (ins, 65536)
        in
          if Word8Vector.length chunk = 0 then Word8Vector.concat (List.rev acc)
          else lp (chunk :: acc)
        end
      val bytes = lp [] handle ex => (BinIO.closeIn ins; raise ex)
      val () = BinIO.closeIn ins
    in
      SOME bytes
    end
    handle IO.Io _ => NONE

  fun writeBytes (path : string, bytes : Word8Vector.vector) : unit =
    let
      val outs = BinIO.openOut path
      val () = (BinIO.output (outs, bytes); BinIO.closeOut outs)
               handle ex => (BinIO.closeOut outs; raise ex)
    in () end

  fun writeText (path : string, text : string) : unit =
    let
      val outs = TextIO.openOut path
      val () = (TextIO.output (outs, text); TextIO.closeOut outs)
               handle ex => (TextIO.closeOut outs; raise ex)
    in () end

  fun withTempDir (f : string -> 'a) : 'a =
    let
      val base = OS.FileSys.tmpName ()
      val () = (OS.FileSys.remove base handle OS.SysErr _ => ())
      val () = OS.FileSys.mkDir base
      fun cleanup () =
        (let
           val ds = OS.FileSys.openDir base
           fun lp () =
             case OS.FileSys.readDir ds of
               NONE => ()
             | SOME nm =>
                 (if nm <> "." andalso nm <> ".." then
                    (OS.FileSys.remove (OS.Path.concat (base, nm))
                     handle OS.SysErr _ => ())
                  else ();
                  lp ())
           val () = (lp () handle ex => (OS.FileSys.closeDir ds; raise ex))
           val () = OS.FileSys.closeDir ds
         in
           OS.FileSys.rmDir base
         end)
        handle OS.SysErr _ => ()
    in
      (let val r = f base val () = cleanup () in r end)
      handle ex => (cleanup (); raise ex)
    end

  datatype cli_mode = Help | Run of string option

  fun parseArgs (args : string list) : cli_mode =
    let
      fun loop ([], outOpt) = Run outOpt
        | loop ("-h" :: _, _) = Help
        | loop ("--help" :: _, _) = Help
        | loop ("--out" :: dir :: rest, _) =
            if String.size dir = 0 then raise Fail "empty --out directory"
            else loop (rest, SOME dir)
        | loop (["--out"], _) = raise Fail "missing directory after --out"
        | loop (arg :: rest, outOpt) =
            if String.isPrefix "--out=" arg then
              let val dir = String.extract (arg, 6, NONE)
              in
                if String.size dir = 0 then raise Fail "empty --out directory"
                else loop (rest, SOME dir)
              end
            else raise Fail ("unknown argument: " ^ arg ^ " (use --out DIR or --help)")
    in
      loop (args, NONE)
    end

  fun ensureDir (dir : string) : unit =
    let
      val exists = (OS.FileSys.isDir dir handle OS.SysErr _ => false)
    in
      if exists then ()
      else
        let
          val parent = OS.Path.dir dir
          val () =
            if String.size parent > 0 andalso parent <> dir andalso parent <> "." andalso parent <> "/" then
              ensureDir parent
            else ()
        in
          OS.FileSys.mkDir dir
        end
    end

  fun withOutputDir (outOpt : string option, f : string -> 'a) : 'a =
    case outOpt of
      NONE => withTempDir f
    | SOME dir => (ensureDir dir; f dir)

  fun loadPublicationBook () : FontBook.t * bool =
    let
      val paths = [
        "/usr/share/texmf/fonts/opentype/public/lm/lmroman10-regular.otf",
        "/usr/share/texmf/fonts/opentype/public/lm-math/latinmodern-math.otf"
      ]
      fun addIf (p, b) =
        case readAllBytes p of
          NONE => b
        | SOME bytes =>
            (FontBook.addFontBytes (b, bytes)
             handle OpenType.OpenTypeError _ => b)
      val book = List.foldl addIf (FontBook.default ()) paths
      val hasLm =
        List.exists (fn fi => #family fi = "Latin Modern Math") (FontBook.faces book)
    in
      (book, hasLm)
    end

  fun memberInt (x : int, xs : int list) : bool =
    List.exists (fn y => y = x) xs

  fun uniqueSvgTagIds (sc : Draw.scene) : Draw.scene =
    let
      val seen : int list ref = ref []
      val nextFrag = ref 100000
      fun freshId (orig : int) : int =
        if not (memberInt (orig, !seen)) then
          (seen := orig :: !seen; orig)
        else
          let val k = !nextFrag in nextFrag := k + 1; k end
      fun walk (n : Draw.node) : Draw.node =
        case n of
          Draw.Tagged {id, role, child} =>
            Draw.Tagged {id = freshId id, role = role, child = walk child}
        | Draw.Group ns => Draw.Group (List.map walk ns)
        | Draw.Transform (m, c) => Draw.Transform (m, walk c)
        | Draw.Clip {contours, rule, child} =>
            Draw.Clip {contours = contours, rule = rule, child = walk child}
        | Draw.Mask {mode, mask, child} =>
            Draw.Mask {mode = mode, mask = walk mask, child = walk child}
        | Draw.Opacity (a, c) => Draw.Opacity (a, walk c)
        | Draw.Blend (bm, c) => Draw.Blend (bm, walk c)
        | Draw.DropShadow {dxPt, dyPt, blurRadiusPt, color, child} =>
            Draw.DropShadow {
              dxPt = dxPt, dyPt = dyPt, blurRadiusPt = blurRadiusPt,
              color = color, child = walk child
            }
        | leaf => leaf
    in
      {
        widthPt = #widthPt sc,
        heightPt = #heightPt sc,
        background = #background sc,
        root = walk (#root sc)
      }
    end

  fun wilkinsonCoeffs (n : int) : R.t list =
    let
      fun mulLinear (coeffs : R.t list, k : int) : R.t list =
        let
          val c = R.fromInt (~k)
          val shifted = R.zero :: coeffs
          val scaled = List.map (fn a => R.* (c, a)) coeffs @ [R.zero]
        in
          ListPair.map R.+ (shifted, scaled)
        end
      fun loop (k, acc) =
        if k > n then acc
        else loop (k + 1, mulLinear (acc, k))
    in
      loop (1, [R.one])
    end

  fun minAccMatrix (m : BL.real_mat) : int =
    List.foldl (fn (row, acc) =>
      List.foldl (fn (entry, acc2) => Int.min (acc2, RB.relAccuracyBits entry)) acc row)
      1000000 (BL.realToLists m)

  fun runExample (outOpt : string option) : unit =
    let
      (* ================================================================== *)
      (* 1. Wilkinson W_15 & Mignotte Root Isolation + RealInf/ComplexInf   *)
      (* ================================================================== *)
      val w8Coeffs = wilkinsonCoeffs 8
      val w8Roots = BC.isolateRealPolyRoots 128 w8Coeffs
      val () = need (List.length w8Roots = 8, "W_8 must isolate 8 distinct real roots")
      val () =
        List.app (fn (k, r) =>
          need (RB.containsInt (r, z (k + 1)),
                "W_8 root #" ^ Int.toString (k + 1) ^ " failed containment"))
          (List.tabulate (8, fn k => (k, List.nth (w8Roots, k))))

      val w15Coeffs = wilkinsonCoeffs 15
      val w15Roots =
        List.tabulate (15, fn k =>
          case BC.refinePolyRootReal {prec = 256, tolBits = 200, maxIters = 24}
                 (w15Coeffs, RB.addError2Exp (RB.fromInt (k + 1), z ~60)) of
            BC.UniqueRoot r =>
              (need (RB.containsInt (r, z (k + 1)),
                     "W_15 root #" ^ Int.toString (k + 1) ^ " failed containment");
               r)
          | _ => raise Fail ("W_15 root #" ^ Int.toString (k + 1) ^ " failed certification"))

      val w15LastInf = RI.fromPolyRoot (w15Coeffs, RB.addError2Exp (RB.fromInt 15, z ~60))
      val () = need (RB.containsInt (RI.approxBall 256 w15LastInf, z 15),
                     "W_15 lifted root 15 mismatch at 256b")

      (* Mignotte polynomial: x^5 - (50x - 1)^2 = -1 + 100x - 2500x^2 + x^5 *)
      val migCoeffs = [
        R.fromInt ~1, R.fromInt 100, R.fromInt ~2500, R.zero, R.zero, R.one
      ]
      val migRoots = BC.isolateRealPolyRoots 160 migCoeffs
      val () = need (List.length migRoots = 3, "Mignotte polynomial must have 3 real roots")
      val migR0 = RI.fromPolyRoot (migCoeffs, List.nth (migRoots, 0))
      val migR1 = RI.fromPolyRoot (migCoeffs, List.nth (migRoots, 1))
      val migR2 = RI.fromPolyRoot (migCoeffs, List.nth (migRoots, 2))
      val () = need (RI.apartAt {maxBits = 256} (migR0, migR1),
                     "clustered Mignotte roots not separated")

      (* Complex conjugate root of Mignotte polynomial near -6.8 + 11.8i *)
      val migCBox = CB.addError2Exp (CB.fromRationalPair 128 (q (~68, 10), q (118, 10)), z 0)
      val migCRef =
        case BC.refinePolyRootComplex {prec = 192, tolBits = 150, maxIters = 64} (migCoeffs, migCBox) of
          BC.UniqueRoot cr => cr
        | _ => raise Fail "failed to certify complex Mignotte root"
      val migCInf = CI.fromPolyRoot (migCoeffs, migCRef)
      val migCEval =
        let
          val z5 = CI.powInt (migCInf, z 5)
          val z2 = CI.sqr migCInf
        in
          CI.+ (CI.- (CI.- (z5, CI.scale (RI.fromInt 2500, z2)), CI.one),
                CI.scale (RI.fromInt 100, migCInf))
        end
      val () = need (CB.containsZero (CI.approxBall 256 migCEval),
                     "lifted complex Mignotte root residual does not contain zero")

      (* ================================================================== *)
      (* 2. 20x20 Hilbert Matrix (BallLinAlg) & PSLQ Relation Discovery     *)
      (* ================================================================== *)
      fun makeHilbert (p : int, n : int) : BL.real_mat * BL.real_mat * BL.real_mat =
        let
          val h = BL.realMat (List.tabulate (n, fn i =>
            List.tabulate (n, fn j => RB.fromRational p (q (1, i + j + 1)))))
          val xTrue = BL.realMat (List.tabulate (n, fn i => [RB.fromInt (i + 1)]))
          val b = BL.realMul p (h, xTrue)
        in
          (h, b, xTrue)
        end

      val hilbPrecs = [160, 224, 288, 384]
      fun solveHilbAt p =
        let
          val (h, b, xTrue) = makeHilbert (p, 20)
        in
          case BL.realSolve p (h, b) of
            NONE => (p, 0)
          | SOME sol =>
              let
                val ok =
                  ListPair.all (fn (r1, r2) => ListPair.all RB.overlaps (r1, r2))
                    (BL.realToLists sol, BL.realToLists xTrue)
                val () = need (ok, "Hilbert 20x20 solution failed containment at " ^ Int.toString p)
              in
                (p, minAccMatrix sol)
              end
        end
      val hilbConv = List.map solveHilbAt hilbPrecs
      val () = need (#2 (List.last hilbConv) >= 240,
                     "Hilbert 20x20 accuracy at 384b < 240 bits")

      val (h20, _, _) = makeHilbert (384, 20)
      val h20InvOk =
        case BL.realInv 384 h20 of
          NONE => false
        | SOME hInv =>
            let val prod = BL.realMul 384 (h20, hInv)
            in
              ListPair.all (fn (r1, r2) => ListPair.all RB.overlaps (r1, r2))
                (BL.realToLists prod, BL.realToLists (BL.realIdentity 20))
            end
      val () = need (h20InvOk, "Hilbert 20x20 verified inverse failed H*H^-1 = I")

      (* PSLQ 1: Minimal polynomial of alpha = sqrt(2) + sqrt(3) -> x^4 - 10 x^2 + 1 = 0 *)
      val pPslq = 256
      val alpha = RB.add pPslq (RB.sqrt pPslq (RB.fromInt 2), RB.sqrt pPslq (RB.fromInt 3))
      val alpha2 = RB.sqr pPslq alpha
      val alpha3 = RB.mul pPslq (alpha2, alpha)
      val alpha4 = RB.sqr pPslq alpha2
      val minPolyRel =
        case BL.pslq {prec = pPslq, maxSteps = 200, maxCoeffBits = 32}
               [RB.one, alpha, alpha2, alpha3, alpha4] of
          SOME rel => rel
        | NONE => raise Fail "PSLQ failed to find minimal polynomial of sqrt(2)+sqrt(3)"
      val () = need (
        minPolyRel = [z 1, z 0, z ~10, z 0, z 1]
        orelse minPolyRel = [z ~1, z 0, z 10, z 0, z ~1],
        "unexpected minimal polynomial relation for sqrt(2)+sqrt(3)")

      (* PSLQ 2: Machin's pi relation: pi/4 - 4*atan(1/5) + atan(1/239) = 0 *)
      val pi4 = RB.mul2Exp (RC.pi pPslq, z ~2)
      val a5 = RE.atan pPslq (RB.fromRational pPslq (q (1, 5)))
      val a239 = RE.atan pPslq (RB.fromRational pPslq (q (1, 239)))
      val machinRel =
        case BL.pslq {prec = pPslq, maxSteps = 200, maxCoeffBits = 32} [pi4, a5, a239] of
          SOME rel => rel
        | NONE => raise Fail "PSLQ failed to find Machin pi relation"
      val () = need (
        machinRel = [z 1, z ~4, z 1] orelse machinRel = [z ~1, z 4, z ~1],
        "unexpected Machin relation")

      (* ================================================================== *)
      (* 3. Certified Tanh-Sinh Singular Integrals & RealInf.fromIntegral   *)
      (* ================================================================== *)
      fun singIntegrand p' x' =
        let
          val oneMinusX = RB.sub p' (RB.one, x')
        in
          if RB.containsZero oneMinusX then
            (* Removable singularity lim_{x->1} ln(x)/(1-x) = -1 *)
            let val u = RB.sub p' (x', RB.one)
            in RB.neg (RB.divide p' (RE.log1p p' u, u)) end
          else
            RB.divide p' (RE.ln p' x', oneMinusX)
        end

      val tsConfigs = [(160, 48), (224, 88), (288, 128), (384, 160)]
      val refPiSq6 = RB.neg (RB.divide 384 (RB.sqr 384 (RC.pi 384), RB.fromInt 6))
      fun runTsAt (p, tol) =
        let
          val res = BC.integrateRealTanhSinh
            {prec = p, relTolBits = tol, absTolBits = tol, maxEvals = 16384, maxDepth = 12}
            (singIntegrand, RB.zero, RB.one)
          val () = need (RB.isFinite res andalso RB.overlaps (res, refPiSq6),
                         "tanh-sinh int_0^1 ln(x)/(1-x) failed at prec " ^ Int.toString p)
        in
          (p, RB.relAccuracyBits res, res)
        end
      val tsConv = List.map runTsAt tsConfigs
      val (_, tsBestAcc, tsBestVal) = List.last tsConv
      val () = need (tsBestAcc >= 145, "tanh-sinh final accuracy < 145 bits")

      (* Mignotte root polishing convergence curve (irrational algebraic root) *)
      val migBracket = List.nth (migRoots, 2)
      fun runRootAt (p, tol) =
        case BC.refinePolyRootReal {prec = p, tolBits = tol, maxIters = 24} (migCoeffs, migBracket) of
          BC.UniqueRoot r => (p, Int.min (p, RB.relAccuracyBits r))
        | _ => (p, 0)
      val rootConv = List.map runRootAt [(160, 128), (224, 192), (288, 256), (384, 340)]

      (* RealInf.fromIntegral: int_0^1 4/(1+x^2) dx = pi *)
      val piFromInt = RI.fromIntegral
        (fn p' => fn w' => CB.divide p' (CB.fromInt 4, CB.add p' (CB.one, CB.sqr p' w')),
         RI.zero, RI.one)
      val () = need (RB.overlaps (RI.approxBall 200 piFromInt, RC.pi 200),
                     "RealInf.fromIntegral pi mismatch")

      (* ================================================================== *)
      (* 4. 2-Panel Precision-Convergence & Singular-Integrand Plot         *)
      (* ================================================================== *)
      val (book, hasLm) = loadPublicationBook ()
      val cBlue = Vector.sub (ColorPalette.okabeIto, 4)
      val cOrange = Vector.sub (ColorPalette.okabeIto, 0)
      val cGreen = Vector.sub (ColorPalette.okabeIto, 2)
      val cSlate = Color.fromRgb8 (100, 116, 139)
      val baseTheme = PlotTheme.publication
      val base0 = #base baseTheme
      val customBase : VizTheme.t = {
        name = #name base0,
        background = #background base0,
        surface = #surface base0,
        foreground = #foreground base0,
        mutedForeground = #mutedForeground base0,
        borderColor = #borderColor base0,
        typeface = #typeface base0,
        titleSizePt = 9.6,
        subtitleSizePt = #subtitleSizePt base0,
        labelSizePt = #labelSizePt base0,
        smallSizePt = #smallSizePt base0,
        palette = #palette base0,
        colormap = #colormap base0,
        divergingColormap = #divergingColormap base0
      }
      val theme : PlotTheme.t = {
        base = customBase,
        widthPt = 310.0,
        heightPt = 215.0,
        panelBackground = #panelBackground baseTheme,
        gridColor = #gridColor baseTheme,
        minorGridColor = #minorGridColor baseTheme,
        showMajorGrid = true,
        showMinorGrid = false,
        showTopRightSpines = false,
        axisLabelSizePt = 8.4,
        tickLabelSizePt = 7.4,
        legendSizePt = 7.2,
        lineWidthPt = 1.6
      }

      fun toPts xs = Vector.fromList (List.map (fn (p, a) => (Real.fromInt p, Real.fromInt a)) xs)
      val idealPts = Vector.fromList [(160.0, 160.0), (384.0, 384.0)]
      val hilbPts = toPts hilbConv
      val tsPts = toPts (List.map (fn (p, a, _) => (p, a)) tsConv)
      val rootPts = toPts rootConv

      val panel1 =
        Plot.single (
          Plot.withTheme theme (
            Plot.withSizePt (310.0, 215.0) (
              Plot.withTitle "Accuracy vs. Working Precision" (
                Plot.withXLabel "Working Precision (bits)" (
                  Plot.withYLabel "Certified Accuracy (bits)" (
                    Plot.withXLim (140.0, 410.0) (
                      Plot.withYLim (0.0, 460.0) (
                        Plot.withLegend Plot.LegendOutsideRight (
                          Plot.plot2d [
                            Plot.withLabel "1:1 Ideal" (
                              Plot.withColor cSlate (Plot.withDash [3.5, 2.5] (Plot.line idealPts))),
                            Plot.withLabel "Mignotte Root" (
                              Plot.withColor cGreen (
                                Plot.withMarker (Plot.MarkerCircle, 3.0) (Plot.line rootPts))),
                            Plot.withLabel "$H_{20}$ Solve" (
                              Plot.withColor cOrange (
                                Plot.withMarker (Plot.MarkerTriangle, 3.0) (Plot.line hilbPts))),
                            Plot.withLabel "Tanh-Sinh" (
                              Plot.withColor cBlue (
                                Plot.withMarker (Plot.MarkerSquare, 2.8) (Plot.line tsPts)))
                          ])))))))))

      fun integrandPlot (x : real) : real =
        if x <= 1.0e~6 then 0.0 / 0.0
        else if Real.abs (1.0 - x) < 1.0e~7 then 1.0
        else (~(Math.ln x)) / (1.0 - x)

      val panel2 =
        Plot.single (
          Plot.withTheme theme (
            Plot.withSizePt (310.0, 215.0) (
              Plot.withTitle "Tanh-Sinh: $\\int_0^1 \\frac{-\\ln x}{1-x}\\,dx$" (
                Plot.withXLabel "$x$" (
                  Plot.withYLabel "$-\\ln(x)/(1-x)$" (
                    Plot.withXLim (0.0, 1.0) (
                      Plot.withYLim (0.0, 8.0) (
                        Plot.withLegend Plot.LegendOutsideRight (
                          Plot.plot2d [
                            Plot.withLabel "Area = $\\pi^2/6$" (
                              Plot.withFillColor (Color.fromRgba8 (59, 130, 246, 0.22)) (
                                Plot.withOpacity 0.30 (
                                  Plot.funBand2d ((0.0005, 1.0), fn _ => 0.0, integrandPlot)))),
                            Plot.withLabel "$-\\ln(x)/(1-x)$" (
                              Plot.withColor cBlue (
                                Plot.fun2dRange ((0.0005, 1.0), integrandPlot)))
                          ])))))))))

      val figure = Plot.grid {rows = 1, cols = 2, gapPt = 16.0} [panel1, panel2]
      val cf = Plot.compile book figure
      val () = need (Vector.length (#panels2d cf) = 2, "expected 2 2D panels in figure")

      val drawScene = #scene cf
      val rasterOpts : DrawRaster.options = {
        dpi = 84.0,
        tolerancePx = 0.20,
        hintText = FontRaster.HintNone,
        lcdText = false,
        clipRectPx = NONE,
        limits = DrawRaster.defaultLimits
      }
      val rasterImg = DrawRaster.rasterize rasterOpts drawScene
      val pngBytes = Png.encode rasterImg
      val () = need (hasBytesPrefix (pngBytes, [0w137, 0w80, 0w78, 0w71, 0w13, 0w10, 0w26, 0w10]),
                     "invalid PNG magic signature")
      val decodedImg = Png.decode pngBytes
      val imgW = Image.width decodedImg
      val imgH = Image.height decodedImg
      val lumaVar = imageLumaVariance decodedImg
      val () = need (imgW > 400 andalso imgH > 200 andalso lumaVar > 50.0,
                     "PNG dimensions or luma variance check failed")

      val svgDoc = SvgDraw.fromDraw (uniqueSvgTagIds drawScene)
      val svgDiags = SvgValidate.validate Svg.Svg2 svgDoc
      val () = need (SvgValidate.isValid Svg.Svg2 svgDoc andalso List.null svgDiags,
                     "SVG 2 validation failed")
      val svgText = Svg.toString svgDoc

      val pdfOpts : PdfDraw.options = {
        version = Pdf.Pdf2_0,
        title = SOME "Rune RealInf: CAS Numerical Engine",
        author = SOME "Rune RealInf Example",
        embedOutlineFallback = false
      }
      val pdfBytes = PdfDraw.fromDrawBytes (book, pdfOpts) drawScene
      val () = need (hasAsciiPrefix (pdfBytes, "%PDF-2.0"), "missing %PDF-2.0 header")
      val pdfDoc = Pdf.parse pdfBytes
      val pdfDiags = PdfValidate.validate PdfValidate.ProfilePdf2_0 pdfDoc
      val () = need (Pdf.version pdfDoc = Pdf.Pdf2_0
                     andalso Pdf.pageCount pdfDoc = 1
                     andalso PdfValidate.isValid PdfValidate.ProfilePdf2_0 pdfDoc
                     andalso List.null pdfDiags,
                     "PDF 2.0 validation failed")

      val (pngSz, svgSz, pdfSz) =
        withOutputDir (outOpt, fn dir =>
          let
            val pPng = OS.Path.concat (dir, "cas_numerical_engine.png")
            val pSvg = OS.Path.concat (dir, "cas_numerical_engine.svg")
            val pPdf = OS.Path.concat (dir, "cas_numerical_engine.pdf")
            val () = writeBytes (pPng, pngBytes)
            val () = writeText (pSvg, svgText)
            val () = writeBytes (pPdf, pdfBytes)
            val s1 = Position.toInt (OS.FileSys.fileSize pPng)
            val s2 = Position.toInt (OS.FileSys.fileSize pSvg)
            val s3 = Position.toInt (OS.FileSys.fileSize pPdf)
            val () = need (s1 = Word8Vector.length pngBytes
                           andalso s2 = String.size svgText
                           andalso s3 = Word8Vector.length pdfBytes,
                           "output artifact size mismatch")
          in (s1, s2, s3) end)
    in
      print "=== CAS Numerical Engine (Roots, Hilbert 20x20, PSLQ, Tanh-Sinh) ===\n";
      print ("  Wilkinson W_8/W_15: isolated=" ^ Int.toString (List.length w8Roots)
             ^ " certified15=" ^ Int.toString (List.length w15Roots)
             ^ " liftedRoot15=" ^ RI.toStringAt (12, w15LastInf) ^ "\n");
      print ("  Mignotte x^5-(50x-1)^2: realRoots=" ^ Int.toString (List.length migRoots)
             ^ " clustered=[" ^ RI.toStringAt (12, migR0) ^ ", " ^ RI.toStringAt (12, migR1) ^ "]"
             ^ " large=" ^ RI.toStringAt (10, migR2)
             ^ " complex=" ^ CI.toStringAt (10, migCInf) ^ "\n");
      print ("  Hilbert 20x20 solve (384b): minAcc=" ^ Int.toString (#2 (List.last hilbConv))
             ^ "b invVerified=" ^ Bool.toString h20InvOk ^ "\n");
      print ("  PSLQ minPoly(sqrt2+sqrt3) = ["
             ^ String.concatWith "," (List.map IntInf.toString minPolyRel) ^ "]\n");
      print ("  PSLQ Machin(pi/4, atan(1/5), atan(1/239)) = ["
             ^ String.concatWith "," (List.map IntInf.toString machinRel) ^ "]\n");
      print ("  Tanh-Sinh int_0^1 ln(x)/(1-x) dx = "
             ^ RB.toBallString (18, tsBestVal) ^ " (acc=" ^ Int.toString tsBestAcc ^ "b)\n");
      print ("  artifacts: latinModern=" ^ Bool.toString hasLm
             ^ " png=" ^ Int.toString imgW ^ "x" ^ Int.toString imgH ^ "(" ^ Int.toString pngSz ^ "B,var=" ^ fmt2 lumaVar ^ ")"
             ^ " svg2=" ^ Int.toString svgSz ^ "B(diags=0)"
             ^ " pdf2=" ^ Int.toString pdfSz ^ "B(diags=0)\n");
      case outOpt of
        NONE => ()
      | SOME dir =>
          print ("  saved: " ^ dir ^ " (cas_numerical_engine.{png,svg,pdf})\n")
    end

  fun main () : unit =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: cas_numerical_engine [--out DIR]\n"
    | Run outOpt => runExample outOpt
end

val () = CasNumericalEngineExample.main ()
