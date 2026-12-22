(* Standalone Rune-only example: Certifies the first 10 nontrivial zeros of
   zeta(1/2 + i*t) to 50+ decimal digits via Hardy Z(t) + interval Newton,
   evaluates complex Gamma(z), Bessel J/Y/K, 2F1, Weierstrass wp(z; tau)
   (verifying (wp')^2 = 4 wp^3 - g2 wp - g3 to 80 digits), and Lambert W_k,
   and renders a 3-panel publication figure (Hardy Z(t) with certified zeros,
   complex domain coloring of zeta(s), and complex domain coloring of wp(z; i))
   -> validated PNG / SVG 2 / PDF 2.0.
   Supports optional --out DIR (or --out=DIR) and -h/--help. *)
structure SpecialFunctionsAndComplexPlaneExample =
struct
  structure BF = BigFloat
  structure RB = RealBall
  structure CB = ComplexBall
  structure RC = RealConst
  structure RE = RealElem
  structure CE = ComplexElem
  structure SB = SpecialBall
  structure BC = BallCalc
  structure R = Rational

  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("special_functions_and_complex_plane failed: " ^ msg)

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

  (* ---- Hardy Z(t) and Analytic Extension for Rigorous Derivative Bounds ---- *)

  fun hardyTheta (p : int, t : RB.t) : RB.t =
    let
      val half = RB.fromRational p (q (1, 2))
      val quarter = RB.fromRational p (q (1, 4))
      val arg = CB.rect (quarter, RB.mul p (half, t))
      val lg = SB.lgammaComplex p arg
      val lnPi = RE.ln p (RC.pi p)
    in
      RB.sub p (CB.im lg, RB.mul p (RB.mul p (half, t), lnPi))
    end

  fun hardyZ (p : int, t : RB.t) : RB.t =
    let
      val th = hardyTheta (p, t)
      val s = CB.rect (RB.fromRational p (q (1, 2)), t)
      val zv = SB.zetaComplex p s
      val rot = CB.rect (RE.cos p th, RE.sin p th)
    in
      CB.re (CB.mul p (rot, zv))
    end

  (* Complex analytic continuation of Hardy Z(w) on |Im(w)| < 1/2, Re(w) >= 10:
     theta~(w) = (1 / (2i)) * (lgamma(1/4 + i*w/2) - lgamma(1/4 - i*w/2)) - (w/2)*ln(pi) *)
  fun hardyZComplex (p : int, w : CB.t) : CB.t =
    let
      val half = CB.fromRealBall (RB.fromRational p (q (1, 2)))
      val quarter = CB.fromRealBall (RB.fromRational p (q (1, 4)))
      val iw2 = CB.mulI (CB.mul p (half, w))
      val lgP = SB.lgammaComplex p (CB.add p (quarter, iw2))
      val lgM = SB.lgammaComplex p (CB.sub p (quarter, iw2))
      val th = CB.sub p (CB.mul2Exp (CB.divI (CB.sub p (lgP, lgM)), z ~1),
                         CB.mul p (CB.mul p (half, w), CB.fromRealBall (RE.ln p (RC.pi p))))
      val s = CB.add p (half, CB.mulI w)
      val zv = SB.zetaComplex p s
      val rot = CE.exp p (CB.mulI th)
    in
      CB.mul p (rot, zv)
    end

  (* Build a fast cached (Z(x), Z'(x)) jet anchored at midpoint mRef for interval Newton *)
  fun makeHardyZJet (mRef : RB.t, mRef2 : RB.t) : int -> RB.t -> RB.t * RB.t =
    let
      val boxW = CB.rect (RB.addError (mRef2, Mag.fromReal 0.25),
                          RB.fromMidRad (BF.zero, Mag.fromReal 0.25))
      val hz = hardyZComplex (24, boxW)
      val reUp = Mag.add (BF.magUpper (RB.mid (CB.re hz)), RB.rad (CB.re hz))
      val imUp = Mag.add (BF.magUpper (RB.mid (CB.im hz)), RB.rad (CB.im hz))
      val mUpper = Mag.mul (Mag.fromReal 1.5, Mag.max (reUp, imUp))
      (* Compute Z'(mRef) once at 104 bits using h = 2^-38 *)
      val hShift = ~38
      val hBall = RB.fromBigFloat (BF.from2Exp (z hShift))
      val pDeriv = 104
      val zPlus = hardyZ (pDeriv, RB.add pDeriv (mRef, hBall))
      val zMinus = hardyZ (pDeriv, RB.sub pDeriv (mRef, hBall))
      val slopeRef = RB.mul2Exp (RB.sub pDeriv (zPlus, zMinus), z (~1 - hShift))
      val truncMag = Mag.mul (Mag.fromInt 64, Mag.mul (Mag.from2Exp (z (2 * hShift)), mUpper))
      val dRef = RB.addError (slopeRef, truncMag)
    in
      fn p => fn x =>
        let
          val r = RB.rad x
        in
          if Mag.isZero r then
            (hardyZ (p, RB.fromBigFloat (RB.mid x)), RB.zero)
          else
            let
              val fx = hardyZ (Int.min (p, 128), x)
              val dist =
                let val diff = RB.sub 64 (x, mRef)
                in Mag.add (BF.magUpper (RB.mid diff), RB.rad diff) end
              val varMag = Mag.mul (dist, Mag.mul (Mag.fromInt 32, mUpper))
            in
              (fx, RB.addError (dRef, varMag))
            end
        end
    end

  fun runExample (outOpt : string option) : unit =
    let
      (* ================================================================== *)
      (* 1. First 10 Nontrivial Zeros of zeta(1/2 + i*t) to 50+ Digits      *)
      (* ================================================================== *)
      val approxZeroStrs : string list = [
        "14.1347251417346938",
        "21.0220396387715550",
        "25.0108575801456888",
        "30.4248761258595132",
        "32.9350615877391897",
        "37.5861781588256713",
        "40.9187190121474952",
        "43.3270732809149995",
        "48.0051508811671597",
        "49.7738324776723022"
      ]
      val zeroOpts : BC.root_opts = {prec = 176, tolBits = 168, maxIters = 4}

      fun certifyZero (idx : int, seedStr : string) : RB.t * real =
        let
          val m0 = RB.fromBigFloat (RB.mid (Option.valOf (RB.fromString 64 seedStr)))
          (* 1. One midpoint Newton step at 112 bits using dRef at m0 -> ~104-bit center m1 *)
          val hBall = RB.fromBigFloat (BF.from2Exp (z ~24))
          val d0 = RB.mul2Exp (RB.sub 64 (hardyZ (64, RB.add 64 (m0, hBall)),
                                          hardyZ (64, RB.sub 64 (m0, hBall))), z 23)
          val f0 = hardyZ (64, m0)
          val m1 = RB.fromBigFloat (RB.mid (RB.sub 112 (m0, RB.divide 64 (f0, d0))))
          val f1 = hardyZ (112, m1)
          val m2 = RB.fromBigFloat (RB.mid (RB.sub 112 (m1, RB.divide 112 (f1, d0))))
          val b2 = RB.addError (m2, Mag.from2Exp (z ~96))
          val jet = makeHardyZJet (m2, b2)
        in
          case BC.findRootReal zeroOpts (jet, b2) of
            BC.UniqueRoot r =>
              let
                val acc = RB.relAccuracyBits r
              in
                need (acc >= 167, "zeta zero #" ^ Int.toString idx ^ " acc < 167 bits");
                (r, RB.toReal r)
              end
          | _ => raise Fail ("failed to certify zeta zero #" ^ Int.toString idx)
        end

      val certifiedZeros =
        List.tabulate (List.length approxZeroStrs, fn i =>
          certifyZero (i + 1, List.nth (approxZeroStrs, i)))

      (* ================================================================== *)
      (* 2. Complex Special Functions & 80-Digit Weierstrass ODE Check      *)
      (* ================================================================== *)
      val p80 = 320
      val zTest = CB.fromRationalPair p80 (q (7, 5), q (3, 5))
      val gVal = SB.gammaComplex p80 zTest
      val gRec = SB.gammaComplex p80 (CB.add p80 (zTest, CB.one))
      val gRatio = CB.sub p80 (gRec, CB.mul p80 (zTest, gVal))
      val () = need (CB.containsZero gRatio, "Gamma(z+1) - z*Gamma(z) failed")

      val nu = CB.fromRationalPair p80 (q (5, 4), q (3, 10))
      val jVal = SB.besselJComplex p80 (nu, zTest)
      val yVal = SB.besselYComplex p80 (nu, zTest)
      val kVal = SB.besselKComplex p80 (nu, zTest)
      val () = need (CB.isFinite jVal andalso CB.isFinite yVal andalso CB.isFinite kVal,
                     "Bessel complex evaluation failed")

      val h2f1 = SB.hypergeom2F1 p80
        (CB.fromRational p80 (q (1, 2)), CB.fromRational p80 (q (1, 3)),
         CB.fromRational p80 (q (3, 2)), CB.fromRationalPair p80 (q (2, 5), q (1, 5)))
      val () = need (CB.isFinite h2f1 andalso CB.relAccuracyBits h2f1 >= 260,
                     "2F1 evaluation accuracy < 260 bits")

      (* Weierstrass wp(z; tau) ODE: (wp')^2 = 4 wp^3 - g2 wp - g3 to 80+ digits *)
      val tau = CB.fromRationalPair p80 (q (1, 4), q (6, 5))
      val zw = CB.fromRationalPair p80 (q (3, 10), q (1, 5))
      val invs = SB.weierstrassInvariants p80 tau
      val g2 = #g2 invs
      val g3 = #g3 invs
      val wp = SB.weierstrassP p80 (zw, tau)
      val wpp = SB.weierstrassPPrime p80 (zw, tau)
      val odeRes =
        CB.sub p80 (CB.sqr p80 wpp,
                    CB.sub p80 (CB.sub p80 (CB.scale p80 (RB.fromInt 4, CB.powInt p80 (wp, z 3)),
                                            CB.mul p80 (g2, wp)),
                                g3))
      val () = need (CB.containsZero odeRes, "Weierstrass ODE does not contain zero")
      val odeErrBits =
        Int.min (Option.getOpt (RB.absAccuracyBits (CB.re odeRes), p80),
                 Option.getOpt (RB.absAccuracyBits (CB.im odeRes), p80))
      val () = need (odeErrBits >= 270, "Weierstrass ODE accuracy < 80 digits")

      (* Lambert W_k: W_k(z) * exp(W_k(z)) = z *)
      val w0 = SB.lambertWComplex p80 (0, zTest)
      val wM1 = SB.lambertWComplex p80 (~1, zTest)
      val wP1 = SB.lambertWComplex p80 (1, zTest)
      val () = need (CB.containsZero (CB.sub p80 (CB.mul p80 (w0, CE.exp p80 w0), zTest))
                     andalso CB.containsZero (CB.sub p80 (CB.mul p80 (wM1, CE.exp p80 wM1), zTest))
                     andalso CB.containsZero (CB.sub p80 (CB.mul p80 (wP1, CE.exp p80 wP1), zTest)),
                     "Lambert W_k identity failed")

      (* ================================================================== *)
      (* 3. Publication 3-Panel Figure via lib/plot (PNG / SVG 2 / PDF 2.0) *)
      (* ================================================================== *)
      val (book, hasLm) = loadPublicationBook ()
      val cBlue = Vector.sub (ColorPalette.okabeIto, 4)
      val cVerm = Vector.sub (ColorPalette.okabeIto, 5)
      val cSlate = Color.fromRgb8 (71, 85, 105)
      val baseTheme = PlotTheme.publication
      val base0 = #base baseTheme
      fun mkCustomBase (tSz : real) : VizTheme.t = {
        name = #name base0,
        background = #background base0,
        surface = #surface base0,
        foreground = #foreground base0,
        mutedForeground = #mutedForeground base0,
        borderColor = #borderColor base0,
        typeface = #typeface base0,
        titleSizePt = tSz,
        subtitleSizePt = #subtitleSizePt base0,
        labelSizePt = #labelSizePt base0,
        smallSizePt = #smallSizePt base0,
        palette = #palette base0,
        colormap = #colormap base0,
        divergingColormap = #divergingColormap base0
      }
      val topTheme : PlotTheme.t = {
        base = mkCustomBase 10.0,
        widthPt = 500.0,
        heightPt = 210.0,
        panelBackground = #panelBackground baseTheme,
        gridColor = #gridColor baseTheme,
        minorGridColor = #minorGridColor baseTheme,
        showMajorGrid = true,
        showMinorGrid = false,
        showTopRightSpines = false,
        axisLabelSizePt = 8.4,
        tickLabelSizePt = 7.4,
        legendSizePt = 7.4,
        lineWidthPt = 1.4
      }
      val subTheme : PlotTheme.t = {
        base = mkCustomBase 9.8,
        widthPt = 232.0,
        heightPt = 220.0,
        panelBackground = #panelBackground baseTheme,
        gridColor = #gridColor baseTheme,
        minorGridColor = #minorGridColor baseTheme,
        showMajorGrid = true,
        showMinorGrid = false,
        showTopRightSpines = false,
        axisLabelSizePt = 8.4,
        tickLabelSizePt = 7.4,
        legendSizePt = 7.4,
        lineWidthPt = 1.4
      }

      (* Precompute Hardy Z(t) curve cleanly across [10, 52] *)
      val nSamples = 121
      val zSamples = Vector.tabulate (nSamples, fn k =>
        let
          val tR = 10.0 + 42.0 * Real.fromInt k / Real.fromInt (nSamples - 1)
          val zBall = hardyZ (16, RB.fromRealExact tR)
        in
          (tR, RB.toReal zBall)
        end)
      val zeroPts = Vector.fromList (List.map (fn (_, tR) => (tR, 0.0)) certifiedZeros)

      val panel1 =
        Plot.single (
          Plot.withTheme topTheme (
            Plot.withSizePt (500.0, 210.0) (
              Plot.withTitle "Hardy $Z(t)$ & Certified $\\zeta(1/2 + it)$ Zeros" (
                Plot.withXLabel "$t$" (
                  Plot.withYLabel "$Z(t)$" (
                    Plot.withXLim (10.0, 52.0) (
                      Plot.withYLim (~4.5, 6.0) (
                        Plot.withLegend Plot.LegendOutsideRight (
                          Plot.plot2d [
                            Plot.withColor cSlate (Plot.withDash [3.0, 2.5] (Plot.hline 0.0)),
                            Plot.withLabel "$Z(t)$" (
                              Plot.withColor cBlue (Plot.withLineWidth 1.5 (Plot.line zSamples))),
                            Plot.withLabel "Zeros" (
                              Plot.withColor cVerm (
                                Plot.withMarker (Plot.MarkerCircle, 3.4) (Plot.scatter zeroPts)))
                          ])))))))))

      fun zetaPlotMap ({re = x, im = y} : {re : real, im : real}) : {re : real, im : real} =
        if not (Real.isFinite x andalso Real.isFinite y) then {re = 0.0 / 0.0, im = 0.0 / 0.0}
        else
          let
            val s = CB.rect (RB.fromRealExact x, RB.fromRealExact y)
            val v = SB.zetaComplex 16 s
            val rv = RB.toReal (CB.re v)
            val iv = RB.toReal (CB.im v)
          in
            {re = rv, im = iv}
          end

      fun wpPlotMap ({re = x, im = y} : {re : real, im : real}) : {re : real, im : real} =
        if not (Real.isFinite x andalso Real.isFinite y) then {re = 0.0 / 0.0, im = 0.0 / 0.0}
        else
          let
            val zPt = CB.rect (RB.fromRealExact x, RB.fromRealExact y)
            val v = SB.weierstrassP 16 (zPt, CB.i)
            val rv = RB.toReal (CB.re v)
            val iv = RB.toReal (CB.im v)
          in
            {re = rv, im = iv}
          end

      val panel2 =
        Plot.single (
          Plot.withTheme subTheme (
            Plot.withSizePt (232.0, 220.0) (
              Plot.withTitle "$\\zeta(s)$ Critical Strip" (
                Plot.withXLabel "$\\mathrm{Re}(s)$" (
                  Plot.withYLabel "$\\mathrm{Im}(s)$" (
                    Plot.plot2d [
                      Plot.complexDomain ({
                        reRange = (~2.2, 3.8),
                        imRange = (0.5, 17.5),
                        grid = (13, 13),
                        phaseContours = true,
                        modContours = true
                      }, zetaPlotMap)
                    ]))))))

      val panel3 =
        Plot.single (
          Plot.withTheme subTheme (
            Plot.withSizePt (232.0, 220.0) (
              Plot.withTitle "Weierstrass $\\wp(z; i)$" (
                Plot.withXLabel "$\\mathrm{Re}(z)$" (
                  Plot.withYLabel "$\\mathrm{Im}(z)$" (
                    Plot.plot2d [
                      Plot.complexDomain ({
                        reRange = (~1.15, 1.15),
                        imRange = (~1.15, 1.15),
                        grid = (22, 22),
                        phaseContours = true,
                        modContours = true
                      }, wpPlotMap)
                    ]))))))

      val bottomRow = Plot.grid {rows = 1, cols = 2, gapPt = 16.0} [panel2, panel3]
      val figure = Plot.grid {rows = 2, cols = 1, gapPt = 14.0} [panel1, bottomRow]
      val cf = Plot.compile book figure
      val () = need (Vector.length (#panels2d cf) = 3, "expected 3 2D panels in figure")

      val drawScene = #scene cf
      val rasterOpts : DrawRaster.options = {
        dpi = 84.0,
        tolerancePx = 0.25,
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
      val () = need (imgW > 400 andalso imgH > 350 andalso lumaVar > 50.0,
                     "PNG dimensions or luma variance check failed")

      val svgDoc = SvgDraw.fromDraw (uniqueSvgTagIds drawScene)
      val svgDiags = SvgValidate.validate Svg.Svg2 svgDoc
      val () = need (SvgValidate.isValid Svg.Svg2 svgDoc andalso List.null svgDiags,
                     "SVG 2 validation failed")
      val svgText = Svg.toString svgDoc

      val pdfOpts : PdfDraw.options = {
        version = Pdf.Pdf2_0,
        title = SOME "Rune RealInf: Special Functions & Complex Plane",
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
            val pPng = OS.Path.concat (dir, "special_functions_and_complex_plane.png")
            val pSvg = OS.Path.concat (dir, "special_functions_and_complex_plane.svg")
            val pPdf = OS.Path.concat (dir, "special_functions_and_complex_plane.pdf")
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
      print "=== Special Functions & Complex Plane (50+ digit zeta zeros, 80-digit Weierstrass ODE) ===\n";
      List.app (fn (i, (r, _)) =>
        print ("  zeta zero #" ^ Int.toString (i + 1) ^ ": "
               ^ RB.toString {digits = 50, mode = RB.FmtMidpoint} r ^ "\n"))
        (List.tabulate (List.length certifiedZeros, fn i => (i, List.nth (certifiedZeros, i))));
      print ("  Gamma(1.4+0.6i) = " ^ CB.toString {digits = 24, mode = RB.FmtMidpoint} gVal ^ "\n");
      print ("  Bessel J_{1.25+0.3i}(1.4+0.6i) = " ^ CB.toString {digits = 20, mode = RB.FmtMidpoint} jVal ^ "\n");
      print ("  2F1(1/2, 1/3; 3/2; 0.4+0.2i) = " ^ CB.toString {digits = 20, mode = RB.FmtMidpoint} h2f1 ^ "\n");
      print ("  Weierstrass wp(0.3+0.2i; 0.25+1.2i) ODE residual acc >= " ^ Int.toString odeErrBits ^ " bits\n");
      print ("  Lambert W_0(1.4+0.6i) = " ^ CB.toString {digits = 20, mode = RB.FmtMidpoint} w0 ^ "\n");
      print ("  artifacts: latinModern=" ^ Bool.toString hasLm
             ^ " png=" ^ Int.toString imgW ^ "x" ^ Int.toString imgH ^ "(" ^ Int.toString pngSz ^ "B,var=" ^ fmt2 lumaVar ^ ")"
             ^ " svg2=" ^ Int.toString svgSz ^ "B(diags=0)"
             ^ " pdf2=" ^ Int.toString pdfSz ^ "B(diags=0)\n");
      case outOpt of
        NONE => ()
      | SOME dir =>
          print ("  saved: " ^ dir ^ " (special_functions_and_complex_plane.{png,svg,pdf})\n")
    end

  fun main () : unit =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: special_functions_and_complex_plane [--out DIR]\n"
    | Run outOpt => runExample outOpt
end

val () = SpecialFunctionsAndComplexPlaneExample.main ()
