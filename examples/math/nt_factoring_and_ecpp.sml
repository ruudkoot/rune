(* Standalone Rune-only example: Number Theory, Factoring, ECPP, & Conrey Characters:
     - Multi-stage integer factorization (SQUFOF, ECM, MPQS) with proof provenance
     - Independent ECPP primality certificate generation & deterministic verification
       for 64-bit, 128-bit, and 200-bit primes (with Primo & JSON export)
     - Conrey Dirichlet characters over (Z/NZ)^*, primitive conductors,
       discrete logarithms, and complex Gauss sums tau_a(chi)
     - Prime-counting pi(x) vs logarithmic integral li(x) and Chebyshev psi(x)
       2-panel publication plot -> validated PNG / SVG 2 / PDF 2.0.
   Supports optional --out DIR (or --out=DIR) and -h/--help. *)
structure NtFactoringAndEcppExample =
struct
  structure R = Rational
  structure Z = IntInf
  structure RB = RealBall
  structure CB = ComplexBall
  structure SB = SpecialBall
  structure FI = FactorInt
  structure P = Prime
  structure ZS = ZnStar
  structure AG = AbelianGroup

  fun z (n : int) : Z.int = Z.fromInt n

  fun zs (s : string) : Z.int =
    case Z.fromString s of
      SOME v => v
    | NONE => raise Fail ("bad IntInf literal: " ^ s)

  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("nt_factoring_and_ecpp failed: " ^ msg)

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

  fun checkFactorization (label : string, n : Z.int, f : FI.factorization) : unit =
    (need (#sign f = 1, label ^ " sign <> 1");
     need (FI.factorBack f = n, label ^ " factorBack mismatch");
     need (List.length (#factors f) >= 2, label ^ " expected composite");
     need (List.all (fn (p, e) => e >= 1 andalso P.isPrime p) (#factors f),
           label ^ " non-prime factor"))

  fun fmtFactors (pairs : (Z.int * int) list) : string =
    String.concatWith " * "
      (List.map (fn (p, e) =>
        if e = 1 then Z.toString p else Z.toString p ^ "^" ^ Int.toString e) pairs)

  fun runExample (outOpt : string option) : unit =
    let
      val prec = 96

      (* ================================================================== *)
      (* 1. Multi-Stage Integer Factoring (SQUFOF, ECM, MPQS) & Provenance  *)
      (* ================================================================== *)
      val squfofN = zs "3141592653723522113490439"              (* 25d *)
      val ecmN    = zs "314159265359076713234561283590397313"   (* 36d unbalanced *)
      val mpqsN   = zs "31415926535897932398352211349000193630579" (* 41d balanced *)

      val fSqufof = FI.factorIntProven squfofN
      val () = checkFactorization ("squfof-25d", squfofN, fSqufof)
      val () = need (#provenance fSqufof = MathError.Proven, "expected Proven SQUFOF")

      val fEcm = FI.factorInt ecmN
      val () = checkFactorization ("ecm-36d", ecmN, fEcm)

      val fMpqs = FI.factorInt mpqsN
      val () = checkFactorization ("mpqs-41d", mpqsN, fMpqs)

      val {g = xg, u = xu, v = xv} = FI.gcdExt (ecmN, mpqsN)
      val () = need (xg = z 1 andalso Z.+ (Z.* (xu, ecmN), Z.* (xv, mpqsN)) = xg,
                     "Bezout gcdExt identity failed")

      (* ================================================================== *)
      (* 2. Independent ECPP Primality Certificate Generation & Verification *)
      (* ================================================================== *)
      val p64  = zs "18446744073709551557"
      val p128 = zs "340282366920938463463374607431768211507"
      val p200 = zs "1606938044258990275541962092341162602522202993782792835301611"

      fun proveAndVerify (tag : string, p : Z.int) : int * int =
        case P.provePrime p of
          NONE => raise Fail ("provePrime failed for " ^ tag)
        | SOME cert =>
            let
              val () = need (P.verifyCert cert, "verifyCert failed for " ^ tag)
              val () = need (P.certifiedPrime cert = p, "certifiedPrime mismatch for " ^ tag)
              val primo = P.exportCert (P.CertPrimo, cert)
              val json = P.exportCert (P.CertJson, cert)
              val () = need (String.size primo > 0 andalso String.size json > 0,
                             "empty certificate export for " ^ tag)
            in
              (String.size primo, String.size json)
            end

      val (primo64, _) = proveAndVerify ("p64", p64)
      val (primo128, _) = proveAndVerify ("p128", p128)
      val (primo200, json200) = proveAndVerify ("p200", p200)
      val () = need (not (Option.isSome (P.provePrime (z 561))),
                     "Carmichael 561 must not produce a prime cert")

      (* ================================================================== *)
      (* 3. Conrey Dirichlet Characters & Gauss Sums over (Z/NZ)^*          *)
      (* ================================================================== *)
      val g105 = ZS.init (z 105)
      val ab105 = ZS.abelianGroup g105
      val () = need (AG.order ab105 = z 48, "(Z/105Z)^* order <> 48")
      val chi105 = ZS.conreyChar (g105, z 2)
      val cond105 = ZS.charConductor (g105, chi105)
      val ord105 = ZS.charOrder (g105, chi105)

      val g23 = ZS.init (z 23)
      val chi23 = ZS.conreyChar (g23, z 5) (* primitive character mod 23 *)
      val cond23 = ZS.charConductor (g23, chi23)
      val () = need (cond23 = z 23, "expected primitive conductor 23")
      val tau1 = ZS.charGauss prec (g23, chi23, z 1)
      val tau1Sq = CB.absSq prec tau1
      val tol = RB.mul2Exp (RB.one, z ~48)
      val () = need (RB.provablyLt (RB.abs (RB.sub prec (tau1Sq, RB.fromInt 23)), tol),
                     "|tau_1(chi23)|^2 <> 23")

      val tau5 = ZS.charGauss prec (g23, chi23, z 5)
      val chi5 = ZS.charEval prec (g23, chi23, z 5)
      val tau5Expected = CB.mul prec (CB.conj chi5, tau1)
      val () = need (RB.provablyLt (CB.abs prec (CB.sub prec (tau5, tau5Expected)), tol),
                     "Gauss sum separability failed")

      val chi23Quad = ZS.conreyChar (g23, z 22)
      val () = need (ZS.charToKronecker (g23, chi23Quad) = SOME (z ~23),
                     "expected Kronecker discriminant -23")
      val () = need (ZS.charIsOdd (g23, chi23Quad), "expected odd quadratic char mod 23")

      val primRoot23 = Option.valOf (ZS.primRoot (z 23))
      val dlogRes = Option.valOf (ZS.dlog (z 13, primRoot23, z 23, NONE))
      val () = need (Z.mod (Z.pow (primRoot23, Z.toInt dlogRes), z 23) = z 13,
                     "dlog mod 23 verification failed")

      (* ================================================================== *)
      (* 4. Prime Counting pi(x) vs li(x) & Chebyshev psi(x)                *)
      (* ================================================================== *)
      val pi1e6 = P.primePi (z 1000000)
      val () = need (pi1e6 = z 78498, "pi(10^6) <> 78498")

      val sampleXs = List.tabulate (36, fn i => 250 + i * 275)
      val piPts =
        Vector.fromList (List.map (fn x =>
          (Real.fromInt x, Real.fromInt (Z.toInt (P.primePi (z x))))) sampleXs)
      val liPts =
        Vector.fromList (List.map (fn x =>
          let
            val liX = SB.logIntLi 64 (RB.fromInt x)
            val () = need (RB.isFinite liX, "li(x) not finite")
          in
            (Real.fromInt x, RB.toReal liX)
          end) sampleXs)

      (* Chebyshev psi(x) = sum_{p^k <= x} ln(p) on [2, 600] *)
      val psiMax = 600
      val smallPrimes = P.primesInRange (z 2, z psiMax)
      val jumpArr = Array.array (psiMax + 1, 0.0)
      val () =
        Vector.app (fn p =>
          let
            val pInt = Z.toInt p
            val lp = Math.ln (Real.fromInt pInt)
            fun addPows pk =
              if pk > psiMax then ()
              else (Array.update (jumpArr, pk, Array.sub (jumpArr, pk) + lp);
                    if pk <= psiMax div pInt then addPows (pk * pInt) else ())
          in
            addPows pInt
          end) smallPrimes
      val psiPts =
        let
          fun lp (x, acc, res) =
            if x > psiMax then Vector.fromList (List.rev res)
            else
              let val acc' = acc + Array.sub (jumpArr, x)
              in lp (x + 1, acc', (Real.fromInt x, acc') :: res) end
        in
          lp (2, 0.0, [])
        end
      val asymPts = Vector.fromList [(2.0, 2.0), (Real.fromInt psiMax, Real.fromInt psiMax)]

      (* ================================================================== *)
      (* 5. 2-Panel Publication Plot -> Validated PNG / SVG 2 / PDF 2.0     *)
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
        legendSizePt = 7.4,
        lineWidthPt = 1.5
      }

      val panel1 =
        Plot.single (
          Plot.withTheme theme (
            Plot.withSizePt (310.0, 215.0) (
              Plot.withTitle "pi(x) vs li(x)" (
                Plot.withXLabel "$x$" (
                  Plot.withYLabel "Count" (
                    Plot.withLegend Plot.LegendTopLeft (
                      Plot.plot2d [
                        Plot.withLabel "li(x)" (
                          Plot.withColor cOrange (Plot.withDash [4.0, 2.5] (Plot.line liPts))),
                        Plot.withLabel "$\\pi(x)$" (
                          Plot.withColor cBlue (
                            Plot.withMarker (Plot.MarkerCircle, 2.2) (Plot.line piPts)))
                      ])))))))

      val panel2 =
        Plot.single (
          Plot.withTheme theme (
            Plot.withSizePt (310.0, 215.0) (
              Plot.withTitle "psi(x)" (
                Plot.withXLabel "$x$" (
                  Plot.withYLabel "$\\psi(x)$" (
                    Plot.withLegend Plot.LegendOutsideRight (
                      Plot.plot2d [
                        Plot.withLabel "$y = x$" (
                          Plot.withColor cSlate (Plot.withDash [3.5, 2.5] (Plot.line asymPts))),
                        Plot.withLabel "$\\psi(x)$" (
                          Plot.withColor cGreen (Plot.step psiPts))
                      ])))))))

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
        title = SOME "Rune Math: Factoring, ECPP & Conrey Characters",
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
            val pPng = OS.Path.concat (dir, "nt_factoring_and_ecpp.png")
            val pSvg = OS.Path.concat (dir, "nt_factoring_and_ecpp.svg")
            val pPdf = OS.Path.concat (dir, "nt_factoring_and_ecpp.pdf")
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
      print "=== Number Theory: Multi-Stage Factoring, ECPP Certificates & Conrey Characters ===\n";
      print ("  SQUFOF (25d, Proven): " ^ Z.toString squfofN ^ " = " ^ fmtFactors (#factors fSqufof) ^ "\n");
      print ("  ECM (36d unbalanced): " ^ Z.toString ecmN ^ " = " ^ fmtFactors (#factors fEcm) ^ "\n");
      print ("  MPQS (41d balanced):  " ^ Z.toString mpqsN ^ " = " ^ fmtFactors (#factors fMpqs) ^ "\n");
      print ("  ECPP verified: p64(primo=" ^ Int.toString primo64 ^ "B)"
             ^ " p128(primo=" ^ Int.toString primo128 ^ "B)"
             ^ " p200(primo=" ^ Int.toString primo200 ^ "B,json=" ^ Int.toString json200 ^ "B)\n");
      print ("  Conrey (Z/105Z)^*: inv=["
             ^ String.concatWith "," (List.map Z.toString (AG.invariants ab105))
             ^ "] cond(chi_2)=" ^ Z.toString cond105
             ^ " ord=" ^ Z.toString ord105 ^ "\n");
      print ("  Gauss sum mod 23: |tau_1(chi_5)|^2 = "
             ^ RB.toString {digits = 12, mode = RB.FmtMidpoint} tau1Sq
             ^ ", primRoot=" ^ Z.toString primRoot23
             ^ ", dlog(13)=" ^ Z.toString dlogRes ^ "\n");
      print ("  Prime counting: pi(10^6)=" ^ Z.toString pi1e6
             ^ ", li(10000)=" ^ RB.toString {digits = 10, mode = RB.FmtMidpoint} (SB.logIntLi 64 (RB.fromInt 10000))
             ^ ", pi(10000)=" ^ Z.toString (P.primePi (z 10000)) ^ "\n");
      print ("  artifacts: latinModern=" ^ Bool.toString hasLm
             ^ " png=" ^ Int.toString imgW ^ "x" ^ Int.toString imgH ^ "(" ^ Int.toString pngSz ^ "B,var=" ^ fmt2 lumaVar ^ ")"
             ^ " svg2=" ^ Int.toString svgSz ^ "B(diags=0)"
             ^ " pdf2=" ^ Int.toString pdfSz ^ "B(diags=0)\n");
      case outOpt of
        NONE => ()
      | SOME dir =>
          print ("  saved: " ^ dir ^ " (nt_factoring_and_ecpp.{png,svg,pdf})\n")
    end

  fun main () : unit =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: nt_factoring_and_ecpp [--out DIR]\n"
    | Run outOpt => runExample outOpt
end

val () = NtFactoringAndEcppExample.main ()
