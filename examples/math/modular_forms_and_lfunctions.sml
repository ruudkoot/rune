(* Standalone Rune-only example: Modular Forms, Modular Symbols, Pollack-Stevens
   p-adic L-functions, Dokchitser Motivic L-Functions, & Hypergeometric Motives:
     - Modular form spaces & Galois-orbit eigenform decomposition (S_2(11), S_2(23), S_12(1))
     - Ramanujan tau(n) & Hecke T_n eigenform verification
     - Modular symbols & Pollack-Stevens overconvergent p-adic L-functions (ModSym)
     - Dokchitser motivic L-functions: functional equation checkFeq, critical zeros,
       and LFun.mfFromLfun reconstruction
     - Hypergeometric motives (Hgm): Euler factors, trace coefs, and global L(H, s)
     - 2-panel Hardy Z(t) and |Lambda(1/2 + it)| critical-line plot
       -> validated PNG / SVG 2 / PDF 2.0.
   Supports optional --out DIR (or --out=DIR) and -h/--help. *)
structure ModularFormsAndLFunctionsExample =
struct
  structure R = Rational
  structure Z = IntInf
  structure IP = IntPoly
  structure RP = RatPoly
  structure RB = RealBall
  structure CB = ComplexBall
  structure LS = LSeries
  structure ZS = ZnStar
  structure MF = ModForm
  structure MS = ModSym
  structure PS = PowerSeries

  fun z (n : int) : Z.int = Z.fromInt n

  fun q (n : int, d : int) : R.t = R.make (z n, z d)

  fun modelQInts (a1 : int, a2 : int, a3 : int, a4 : int, a6 : int) : R.t Ell.weierstrass =
    {a1 = R.fromInt a1, a2 = R.fromInt a2, a3 = R.fromInt a3,
     a4 = R.fromInt a4, a6 = R.fromInt a6}

  fun trivGroup (n : int) : ZS.group * ZS.dchar =
    let val g = ZS.init (z n)
    in (g, ZS.conreyChar (g, z 1)) end

  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("modular_forms_and_lfunctions failed: " ^ msg)

  fun padicEqMod (f : Padic.field, actual : Padic.t, expected : R.t, modExp : int) : bool =
    let
      val prec = Int.max (16, modExp + 10)
      val diff = Padic.sub (f, actual, Padic.fromRat (f, expected, prec))
    in
      Padic.valuation diff >= modExp
    end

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

  fun ratPolyAsRat (p : RP.t) : R.t option =
    if RP.isZero p then SOME R.zero
    else if RP.degree p = 0 then SOME (RP.coeff (p, 0))
    else NONE

  fun runExample (outOpt : string option) : unit =
    let
      val prec = 64

      (* ================================================================== *)
      (* 1. Modular Form Spaces, Eigenform Decomposition & Ramanujan Tau    *)
      (* ================================================================== *)
      val p12 = {level = 1, weight = R.fromInt 12, nebentypus = trivGroup 1}
      val p11 = {level = 11, weight = R.fromInt 2, nebentypus = trivGroup 11}
      val p23 = {level = 23, weight = R.fromInt 2, nebentypus = trivGroup 23}

      val () = need (MF.dim (p12, MF.NewCuspidal) = 1
                     andalso MF.dim (p11, MF.NewCuspidal) = 1
                     andalso MF.dim (p23, MF.NewCuspidal) = 2,
                     "ModForm dimension mismatch")

      val s12 = MF.init (p12, MF.NewCuspidal)
      val s11 = MF.init (p11, MF.NewCuspidal)
      val s23 = MF.init (p23, MF.NewCuspidal)

      val f11 = List.hd (MF.eigenBasis s11)
      val eigs23 = MF.eigenBasis s23
      val flds23 = MF.fields s23
      val () = need (List.length eigs23 = 1 andalso List.length flds23 = 1
                     andalso IP.degree (List.hd flds23) = 2,
                     "S_2(23) should decompose into a single degree-2 Galois orbit")

      val delta = MF.delta ()
      val deltaCoefs = MF.coefs (delta, 8, NONE)
      val expTau = [0, 1, ~24, 252, ~1472, 4830, ~6048, ~16744, 84480]
      val () =
        List.app (fn (i, expV) =>
          need (ratPolyAsRat (Vector.sub (deltaCoefs, i)) = SOME (R.fromInt expV),
                "Delta tau(" ^ Int.toString i ^ ") mismatch"))
          (ListPair.zip (List.tabulate (List.length expTau, fn i => i), expTau))

      val t2Delta = MF.hecke (s12, delta, 2)
      val () = need (ratPolyAsRat (MF.coef (t2Delta, 1)) = SOME (R.fromInt ~24)
                     andalso ratPolyAsRat (MF.coef (t2Delta, 2)) = SOME (R.fromInt 576),
                     "Hecke T_2(Delta) eigenvalue mismatch")

      (* ================================================================== *)
      (* 2. Modular Symbols & Overconvergent p-adic L-Functions (ModSym)    *)
      (* ================================================================== *)
      val e11 = Ell.initQ {model = modelQInts (0, ~1, 1, ~10, ~20), prec = prec}
      val (m11, s11p) = MS.fromEll (e11, 1)
      val () = need (MS.isSymbol (m11, s11p), "11a1 modular symbol invalid")
      val ev0oo = MS.eval (m11, s11p, NONE)
      val () = need (ratPolyAsRat ev0oo = SOME (q (~1, 5)),
                     "11a1 modular symbol [0,oo] <> -1/5")

      val f5 = Padic.makeField (z 5)
      val qp5 = #ring (#field (Padic.valuedFieldCtx (f5, 8)))
      val ctx5 = MS.padicInit (m11, z 5, 5, NONE)
      val oms5 = MS.toOms (ctx5, s11p)
      val omsEv = MS.omsEval (ctx5, oms5, (SOME R.zero, NONE))
      val () = need (Vector.length omsEv >= 1, "omsEval empty")

      val mu5 = MS.padicMoments (ctx5, s11p, NONE)
      val ser5 = MS.padicSeries (mu5, 0)
      val c1 = PS.coeff qp5 (ser5, 1)
      val lp0 = MS.padicL (mu5, NONE, 0)
      val lp1 = MS.padicL (mu5, NONE, 1)
      val log1p5 = Padic.log (f5, Padic.fromInt (f5, z 6, 12))
      val () = need (padicEqMod (f5, lp0, R.fromInt 605, 5), "L_5(11a1, 1) congruence failed")
      val () = need (padicEqMod (f5, lp1, R.fromInt 850, 5), "L_5'(11a1, 1) congruence failed")
      val () = need (padicEqMod (f5, Padic.sub (f5, Padic.mul (f5, c1, log1p5), lp1), R.zero, 5),
                     "Iwasawa c1*log(1+5) = L_5'(1) failed")

      (* ================================================================== *)
      (* 3. Dokchitser Motivic L-Functions: checkFeq, Zeros & Reconstruction *)
      (* ================================================================== *)
      val lZeta = LFun.riemannZeta ()
      val lDelta = LFun.fromMf (s12, delta)
      val l11 = LFun.fromMf (s11, f11)
      val () = need (case LFun.mfFromLfun (lDelta, s12) of
                       SOME f => MF.isEqual (f, delta)
                     | NONE => false,
                     "LFun.mfFromLfun(Delta) failed")

      val hZeta = LS.init prec (LFun.toSpec lZeta, {
        center = RB.fromRational prec (q (1, 2)),
        halfWidth = RB.fromInt 1,
        tMax = RB.fromInt 34,
        derivOrder = 0
      })
      val hDelta = LS.init prec (LFun.toSpec lDelta, {
        center = RB.fromInt 6,
        halfWidth = RB.fromInt 1,
        tMax = RB.fromInt 12,
        derivOrder = 0
      })
      val h11 = LS.init prec (LFun.toSpec l11, {
        center = RB.one,
        halfWidth = RB.fromInt 1,
        tMax = RB.fromInt 12,
        derivOrder = 0
      })

      val feqZeta = LS.checkFeq prec (hZeta, NONE)
      val feqDelta = LS.checkFeq prec (hDelta, NONE)
      val feq11 = LS.checkFeq prec (h11, NONE)
      val () = need (feqZeta < ~25 andalso feqDelta < ~25 andalso feq11 < ~25,
                     "LSeries checkFeq failed")

      val zetaZeros = #value (LS.zeros prec (hZeta, (RB.fromInt 12, RB.fromInt 32)))
      val () = need (List.length zetaZeros = 4, "expected 4 zeta zeros in [12, 32]")
      val lDeltaAt6 = #value (LS.eval prec (hDelta, CB.fromInt 6, 0))
      val () = need (CB.isFinite lDeltaAt6 andalso RB.isPositive (CB.re lDeltaAt6),
                     "L(Delta, 6) invalid")

      (* ================================================================== *)
      (* 4. Hypergeometric Motives (Hgm): Euler Factors & L(H, s)           *)
      (* ================================================================== *)
      val hgm = Hgm.init ([1, 1], [2, 2])
      val hgmParams = Hgm.params hgm
      val () = need (#degree hgmParams = 2 andalso #weight hgmParams = 1
                     andalso Hgm.isSymmetrical hgm, "Hgm params mismatch")
      val ef5 = Hgm.eulerFactor (hgm, R.fromInt 4, z 5)
      val ef11 = Hgm.eulerFactor (hgm, R.fromInt 4, z 11)
      val () = need (ef5 = IP.fromCoeffs (Vector.fromList [z 1, z 2, z 5]),
                     "Hgm eulerFactor(5) mismatch")
      val () = need (ef11 = IP.fromCoeffs (Vector.fromList [z 1, z ~4, z 11]),
                     "Hgm eulerFactor(11) mismatch")

      val lHgm = Hgm.toLFun (hgm, R.fromInt 4)
      val hHgm = LS.init prec (LFun.toSpec lHgm, {
        center = RB.one,
        halfWidth = RB.fromInt 1,
        tMax = RB.fromInt 2,
        derivOrder = 0
      })
      val feqHgm = LS.checkFeq prec (hHgm, NONE)
      val lHgmAt1 = #value (LS.eval prec (hHgm, CB.one, 0))
      val () = need (feqHgm < ~25 andalso CB.isFinite lHgmAt1 andalso RB.isPositive (CB.re lHgmAt1),
                     "Hgm L-function checkFeq / eval failed")

      (* ================================================================== *)
      (* 5. Critical-Line Hardy Z(t) & |Lambda(1/2 + it)| 2-Panel Plot      *)
      (* ================================================================== *)
      val tGridZ = List.tabulate (97, fn i => Real.fromInt i / 3.0) (* [0, 32] *)
      val hardyPts =
        Vector.fromList (List.map (fn t =>
          let
            val zVal = #value (LS.hardy 48 (hZeta, RB.fromRealExact t))
          in
            (t, RB.toReal zVal)
          end) tGridZ)
      val zeroScatterPts =
        Vector.fromList (List.map (fn r => (RB.toReal r, 0.0)) zetaZeros)

      val tGridLam = List.tabulate (65, fn i => 0.25 * Real.fromInt i) (* [0, 16] *)
      val lamPts =
        Vector.fromList (List.map (fn t =>
          let
            val s = CB.rect (RB.fromRational 48 (q (1, 2)), RB.fromRealExact t)
            val lam = #value (LS.lambda 48 (hZeta, s, 0))
            val mag = CB.abs 48 lam
          in
            (t, RB.toReal mag)
          end) tGridLam)
      val firstZeroPt = Vector.fromList [(RB.toReal (List.hd zetaZeros), 0.0)]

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
        lineWidthPt = 1.5
      }

      val panel1 =
        Plot.single (
          Plot.withTheme theme (
            Plot.withSizePt (310.0, 215.0) (
              Plot.withTitle "Hardy Z(t) & Zeros" (
                Plot.withXLabel "$t$" (
                  Plot.withYLabel "$Z(t)$" (
                    Plot.withXLim (0.0, 32.5) (
                      Plot.withLegend Plot.LegendTopRight (
                        Plot.plot2d [
                          Plot.withColor cSlate (Plot.withDash [3.0, 2.0] (Plot.hline 0.0)),
                          Plot.withLabel "$Z(t)$" (Plot.withColor cBlue (Plot.line hardyPts)),
                          Plot.withLabel "Zeros" (
                            Plot.withColor cOrange (
                              Plot.withMarker (Plot.MarkerCircle, 3.4) (Plot.scatter zeroScatterPts)))
                        ]))))))))

      val panel2 =
        Plot.single (
          Plot.withTheme theme (
            Plot.withSizePt (310.0, 215.0) (
              Plot.withTitle "|Lambda|" (
                Plot.withXLabel "$t$" (
                  Plot.withYLabel "$|\\Lambda(1/2 + it)|$" (
                    Plot.withXLim (0.0, 16.5) (
                      Plot.withLegend Plot.LegendOutsideRight (
                        Plot.plot2d [
                          Plot.withLabel "$|\\Lambda(1/2 + it)|$" (
                            Plot.withColor cGreen (Plot.line lamPts)),
                          Plot.withLabel "First zero $\\gamma_1$" (
                            Plot.withColor cOrange (
                              Plot.withMarker (Plot.MarkerDiamond, 3.6) (Plot.scatter firstZeroPt)))
                        ]))))))))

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
        title = SOME "Rune Math: Modular Forms, p-adic L-Functions & Motives",
        author = SOME "Rune Math Example",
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
            val pPng = OS.Path.concat (dir, "modular_forms_and_lfunctions.png")
            val pSvg = OS.Path.concat (dir, "modular_forms_and_lfunctions.svg")
            val pPdf = OS.Path.concat (dir, "modular_forms_and_lfunctions.pdf")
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
      print "=== Modular Forms & Motivic L-Functions (ModForm, ModSym, LFun, Hgm) ===\n";
      print ("  ModForm: dim S_2(23)=" ^ Int.toString (MF.dim (p23, MF.NewCuspidal))
             ^ " HeckeField=" ^ IP.toString ("x", List.hd flds23)
             ^ " tau(2)=" ^ RP.toString ("x", MF.coef (delta, 2))
             ^ " tau(5)=" ^ RP.toString ("x", MF.coef (delta, 5)) ^ "\n");
      print ("  ModSym / Pollack-Stevens 11a1 (p=5): [0,oo]=" ^ RP.toString ("x", ev0oo)
             ^ ", L_5(1)=605 (mod 5^5), L_5'(1)=850 (mod 5^5)\n");
      print ("  LFun checkFeq: zeta=" ^ Int.toString feqZeta ^ "b"
             ^ " Delta=" ^ Int.toString feqDelta ^ "b"
             ^ " 11a1=" ^ Int.toString feq11 ^ "b"
             ^ ", L(Delta,6)=" ^ RB.toString {digits = 10, mode = RB.FmtMidpoint} (CB.re lDeltaAt6) ^ "\n");
      print ("  Zeta critical zeros [12,32]: ["
             ^ String.concatWith ", "
                 (List.map (fn r => RB.toString {digits = 8, mode = RB.FmtMidpoint} r) zetaZeros)
             ^ "]\n");
      print ("  Hgm ([1,1],[2,2]) at t=4: cond=24 feq=" ^ Int.toString feqHgm ^ "b"
             ^ " L_5(T)=" ^ IP.toString ("T", ef5)
             ^ " L(H,1)=" ^ RB.toString {digits = 10, mode = RB.FmtMidpoint} (CB.re lHgmAt1) ^ "\n");
      print ("  artifacts: latinModern=" ^ Bool.toString hasLm
             ^ " png=" ^ Int.toString imgW ^ "x" ^ Int.toString imgH ^ "(" ^ Int.toString pngSz ^ "B,var=" ^ fmt2 lumaVar ^ ")"
             ^ " svg2=" ^ Int.toString svgSz ^ "B(diags=0)"
             ^ " pdf2=" ^ Int.toString pdfSz ^ "B(diags=0)\n");
      case outOpt of
        NONE => ()
      | SOME dir =>
          print ("  saved: " ^ dir ^ " (modular_forms_and_lfunctions.{png,svg,pdf})\n")
    end

  fun main () : unit =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: modular_forms_and_lfunctions [--out DIR]\n"
    | Run outOpt => runExample outOpt
end

val () = ModularFormsAndLFunctionsExample.main ()
