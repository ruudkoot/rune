(* Standalone Rune-only example: Elliptic Curves, Tate Reduction, SEA, BSD,
   Heegner Points, 2-Descent, & Pollack-Stevens p-adic BSD:
     - Tate's local/global reduction & root numbers on 11a1, 11a1^8, 37a1, 389a1, 571a1
     - Schoof-Elkies-Atkin (SEA) point counting over a 41-bit prime field & Ell.ap
     - BSD analytic rank & L^(r)(E, 1) / (r! * Omega * prod c_p / |Tors|^2) = |Sha| * R
     - Heegner point construction on rank-1 curves (37a1, 43a1)
     - Mordell-Weil 2-descent (Ell.rank / Ell.generators / Ell.saturation)
     - Pollack-Stevens p-adic BSD rank & leading term (ModSym.ellPadicBsd)
     - 2-panel real-locus + Sato-Tate semicircle distribution plot
       -> validated PNG / SVG 2 / PDF 2.0.
   Supports optional --out DIR (or --out=DIR) and -h/--help. *)
structure EllipticCurvesBsdAndHeegnerExample =
struct
  structure R = Rational
  structure Z = IntInf
  structure RB = RealBall
  structure BL = BallLinAlg
  structure FF = FiniteField
  structure AG = AbelianGroup
  structure P = Prime
  structure MS = ModSym

  fun z (n : int) : Z.int = Z.fromInt n

  fun zs (s : string) : Z.int =
    case Z.fromString s of
      SOME v => v
    | NONE => raise Fail ("bad IntInf literal: " ^ s)

  fun q (n : int, d : int) : R.t = R.make (z n, z d)

  fun modelQInts (a1 : int, a2 : int, a3 : int, a4 : int, a6 : int) : R.t Ell.weierstrass =
    {a1 = R.fromInt a1, a2 = R.fromInt a2, a3 = R.fromInt a3,
     a4 = R.fromInt a4, a6 = R.fromInt a6}

  fun modelFfInts (f : FF.field, a1 : int, a2 : int, a3 : int, a4 : int, a6 : int) : FF.elt Ell.weierstrass =
    {a1 = FF.ofInt (f, z a1), a2 = FF.ofInt (f, z a2), a3 = FF.ofInt (f, z a3),
     a4 = FF.ofInt (f, z a4), a6 = FF.ofInt (f, z a6)}

  fun ptQ (x : int, y : int) : R.t Ell.point =
    Ell.Affine (R.fromInt x, R.fromInt y)

  val ratCtx : R.t RingCtx.field_ctx = RingCtx.ratFieldCtx

  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("elliptic_curves_bsd_and_heegner failed: " ^ msg)

  fun rbClose (prec : int, tolExp : int, actual : RB.t, expected : RB.t) : bool =
    let
      val diff = RB.abs (RB.sub prec (actual, expected))
      val tol = RB.mul2Exp (RB.one, z tolExp)
    in
      RB.isFinite actual andalso RB.provablyLe (diff, tol)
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

  fun fmtPt (pt : R.t Ell.point) : string =
    case pt of
      Ell.Inf => "Inf"
    | Ell.Affine (x, y) => "(" ^ R.toString x ^ ", " ^ R.toString y ^ ")"

  fun runExample (outOpt : string option) : unit =
    let
      val prec = 96
      val fallbackCfg : MathData.config =
        {dataDir = SOME "/nonexistent_pari_data_dir", budget = MathBudget.default}

      val e11 = Ell.initQ {model = modelQInts (0, ~1, 1, ~10, ~20), prec = prec}
      val e37 = Ell.initQ {model = modelQInts (0, 0, 1, ~1, 0), prec = prec}
      val e43 = Ell.initQ {model = modelQInts (0, 1, 1, 0, 0), prec = prec}
      val e389 = Ell.initQ {model = modelQInts (0, 1, 1, ~2, 0), prec = prec}
      val e571a = Ell.initQ {model = modelQInts (0, ~1, 1, ~929, ~10595), prec = prec}

      (* ================================================================== *)
      (* 1. Tate's Algorithm (globalRed, localRed, twists, root numbers)    *)
      (* ================================================================== *)
      val gr11 = Ell.globalRed e11
      val lr11_11 = Ell.localRed (e11, z 11)
      val () = need (#conductor gr11 = z 11 andalso #tamagawaProd gr11 = z 5
                     andalso #kodairaCode lr11_11 = "I5",
                     "11a1 Tate reduction mismatch")

      val e11t8 = Ell.twist (e11, z 8)
      val gr11t8 = Ell.globalRed e11t8
      val () = need (#conductor gr11t8 = z 704 andalso #tamagawaProd gr11t8 = z 1,
                     "11a1^8 twist reduction mismatch")

      val gr37 = Ell.globalRed e37
      val gr389 = Ell.globalRed e389
      val () = need (#conductor gr37 = z 37 andalso Ell.rootNo (e37, NONE) = ~1,
                     "37a1 reduction/rootNo mismatch")
      val () = need (#conductor gr389 = z 389 andalso Ell.rootNo (e389, NONE) = 1,
                     "389a1 reduction/rootNo mismatch")

      (* ================================================================== *)
      (* 2. SEA over 41-bit Prime Field & Hasse-Weil Bound on Ell.ap        *)
      (* ================================================================== *)
      val p41 = zs "1099511627891"
      val f41 = FF.init (p41, 1)
      val e41 = Ell.initFf (f41, modelFfInts (f41, 1, 2, 3, 4, 5))
      val card41 = Ell.cardFf (fallbackCfg, e41)
      val tr41 = Ell.traceFf (fallbackCfg, e41)
      val () = need (card41 = zs "1099512963537"
                     andalso Z.+ (card41, tr41) = Z.+ (p41, z 1),
                     "SEA 41-bit cardFf/traceFf mismatch")

      val primes = P.primesInRange (z 2, z 1500)
      val satPoints =
        Vector.fromList (List.map (fn p =>
          let
            val apVal = Ell.ap (e37, p)
            val pReal = Real.fromInt (Z.toInt p)
            val normAp = Real.fromInt (Z.toInt apVal) / (2.0 * Math.sqrt pReal)
            val () = need (Real.abs normAp <= 1.0 + 1.0e~9 orelse p = z 37,
                           "Hasse-Weil bound violated on 37a1")
          in
            normAp
          end) (List.filter (fn p => p <> z 37)
                  (List.tabulate (Vector.length primes, fn i => Vector.sub (primes, i)))))

      (* ================================================================== *)
      (* 3. BSD Analytic Rank & L^(r)(E, 1) Ratios (Ranks 0, 1, 2 & Sha=4)  *)
      (* ================================================================== *)
      val ar11 = Ell.analyticRank prec (e11, NONE)
      val l1_11 = Ell.l1 prec (e11, 0)
      val bsd11 = Ell.bsd prec e11
      val sha11 = RB.divide prec (#value l1_11, bsd11)
      val () = need (#rank (#value ar11) = 0 andalso rbClose (prec, ~48, sha11, RB.one),
                     "11a1 BSD failed")

      val p37 = ptQ (0, 0)
      val hP37 = Ell.height prec (e37, p37)
      val ar37 = Ell.analyticRank prec (e37, NONE)
      val l1_37_1 = Ell.l1 prec (e37, 1)
      val bsd37 = Ell.bsd prec e37
      val sha37 = RB.divide prec (#value l1_37_1, RB.mul prec (bsd37, hP37))
      val () = need (#rank (#value ar37) = 1 andalso rbClose (prec, ~48, sha37, RB.one),
                     "37a1 BSD failed")

      val p389_1 = ptQ (0, 0)
      val p389_2 = ptQ (~1, 1)
      val hm389 = Ell.heightMatrix prec (e389, [p389_1, p389_2])
      val reg389 = BL.realDet prec hm389
      val ar389 = Ell.analyticRank prec (e389, NONE)
      val bsd389 = Ell.bsd prec e389
      val sha389 = RB.divide prec (RB.mul2Exp (#leadingDeriv (#value ar389), z ~1),
                                   RB.mul prec (bsd389, reg389))
      val () = need (#rank (#value ar389) = 2 andalso rbClose (prec, ~45, sha389, RB.one),
                     "389a1 BSD failed")

      val l1_571 = Ell.l1 prec (e571a, 0)
      val bsd571 = Ell.bsd prec e571a
      val sha571 = RB.divide prec (#value l1_571, bsd571)
      val () = need (rbClose (prec, ~45, sha571, RB.fromInt 4),
                     "571a1 |Sha|=4 BSD failed")

      (* ================================================================== *)
      (* 4. Heegner Point Construction & Mordell-Weil 2-Descent             *)
      (* ================================================================== *)
      val dHeeg37 = Ell.heegnerTwist (e37, NONE)
      val () = need (dHeeg37 < z 0 andalso ArithFn.isFundamental dHeeg37
                     andalso ArithFn.kronecker (dHeeg37, z 37) = 1,
                     "37a1 heegnerTwist invalid")
      val ptHeeg37 = Ell.heegner 80 e37
      val () = need (ptHeeg37 <> Ell.Inf
                     andalso Ell.isOnCurveCtx ratCtx (Ell.modelQ e37, ptHeeg37)
                     andalso Ell.orderQ (e37, ptHeeg37) = NONE,
                     "37a1 Heegner point invalid")
      val ptHeeg43 = Ell.heegner 80 e43
      val () = need (ptHeeg43 <> Ell.Inf
                     andalso Ell.isOnCurveCtx ratCtx (Ell.modelQ e43, ptHeeg43)
                     andalso Ell.orderQ (e43, ptHeeg43) = NONE,
                     "43a1 Heegner point invalid")

      val rres11 = Ell.rank (Ell.rankInit e11, 2, [])
      val rres37 = Ell.rank (Ell.rankInit e37, 2, [])
      val rres389 = Ell.rank (Ell.rankInit e389, 2, [])
      val rres571 = Ell.rank (Ell.rankInit e571a, 2, [])
      val () = need (#proven rres11 andalso #lower rres11 = 0, "11a1 2-descent failed")
      val () = need (#proven rres37 andalso #lower rres37 = 1, "37a1 2-descent failed")
      val () = need (#proven rres389 andalso #lower rres389 = 2, "389a1 2-descent failed")
      val () = need (#lower rres571 = 0 andalso #upper rres571 = 2 andalso #sha2Rank rres571 = 2,
                     "571a1 2-descent Sha rank failed")
      val (gens389, _) = Ell.generators (fallbackCfg, e389)
      val () = need (List.length gens389 = 2, "389a1 generators count <> 2")

      (* ================================================================== *)
      (* 5. Pollack-Stevens p-adic BSD (ModSym.ellPadicBsd)                 *)
      (* ================================================================== *)
      val (lam11_5, mu11_5) = MS.ellPadicLambdaMu (e11, z 5, NONE)
      val pbsd11_5 = MS.ellPadicBsd (e11, z 5, 5, NONE)
      val (lam11_11, mu11_11) = MS.ellPadicLambdaMu (e11, z 11, NONE)
      val pbsd11_11 = MS.ellPadicBsd (e11, z 11, 5, NONE)
      val pbsd37_5 = MS.ellPadicBsd (e37, z 5, 4, NONE)
      val () = need (lam11_5 = 0 andalso mu11_5 = 1 andalso #rank pbsd11_5 = 0,
                     "11a1 p=5 p-adic BSD failed")
      val () = need (lam11_11 = 1 andalso mu11_11 = 0 andalso #rank pbsd11_11 = 1,
                     "11a1 p=11 p-adic BSD failed")
      val () = need (#rank pbsd37_5 = 1, "37a1 p=5 p-adic BSD failed")

      (* ================================================================== *)
      (* 6. 2-Panel Real-Locus & Sato-Tate Plot -> Validated PNG/SVG2/PDF2  *)
      (* ================================================================== *)
      val w37 = Ell.modelQ e37
      val mwMultiples =
        let
          fun ptToReal (Ell.Affine (rx, ry)) = SOME (R.toReal rx, R.toReal ry)
            | ptToReal Ell.Inf = NONE
          val ks = [~4, ~3, ~2, ~1, 1, 2, 3, 4]
        in
          Vector.fromList (List.mapPartial (fn k =>
            ptToReal (Ell.mulCtx ratCtx (w37, p37, z k))) ks)
        end

      val (book, hasLm) = loadPublicationBook ()
      val cBlue = Vector.sub (ColorPalette.okabeIto, 4)
      val cOrange = Vector.sub (ColorPalette.okabeIto, 0)
      val cGreen = Vector.sub (ColorPalette.okabeIto, 2)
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
              Plot.withTitle "37a1 Locus & [k]P" (
                Plot.withXLabel "$x$" (
                  Plot.withYLabel "$y$" (
                    Plot.withXLim (~1.8, 4.2) (
                      Plot.withYLim (~5.5, 4.5) (
                        Plot.withLegend Plot.LegendTopLeft (
                          Plot.plot2d [
                            Plot.withLabel "Real locus" (
                              Plot.withColor cBlue (
                                Plot.implicit2d ({xRange = (~1.8, 4.2), yRange = (~5.5, 4.5), grid = (64, 64)},
                                  fn (x, y) => y * y + y - (x * x * x - x)))),
                            Plot.withLabel "$[k](0,0)$" (
                              Plot.withColor cOrange (
                                Plot.withMarker (Plot.MarkerCircle, 3.2) (Plot.scatter mwMultiples)))
                          ])))))))))

      fun satoTateDensity (x : real) : real =
        if x <= ~1.0 orelse x >= 1.0 then 0.0
        else (2.0 / Math.pi) * Math.sqrt (1.0 - x * x)

      val panel2 =
        Plot.single (
          Plot.withTheme theme (
            Plot.withSizePt (310.0, 215.0) (
              Plot.withTitle "Sato-Tate" (
                Plot.withXLabel "$a_p / (2\\sqrt{p})$" (
                  Plot.withYLabel "Density" (
                    Plot.withXLim (~1.1, 1.1) (
                      Plot.withYLim (0.0, 0.85) (
                        Plot.withLegend Plot.LegendOutsideRight (
                          Plot.plot2d [
                            Plot.withLabel "$a_p / (2\\sqrt{p})$" (
                              Plot.withOpacity 0.45 (
                                Plot.withFillColor cGreen (
                                  Plot.histogram {bins = Stats.FreedmanDiaconis, density = true} satPoints))),
                            Plot.withLabel "$\\frac{2}{\\pi}\\sqrt{1-x^2}$" (
                              Plot.withColor cBlue (
                                Plot.fun2dRange ((~0.999, 0.999), satoTateDensity)))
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
        title = SOME "Rune Math: Elliptic Curves, BSD, Heegner & Sato-Tate",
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
            val pPng = OS.Path.concat (dir, "elliptic_curves_bsd_and_heegner.png")
            val pSvg = OS.Path.concat (dir, "elliptic_curves_bsd_and_heegner.svg")
            val pPdf = OS.Path.concat (dir, "elliptic_curves_bsd_and_heegner.pdf")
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
      print "=== Elliptic Curves: Tate, SEA, BSD, Heegner Points, 2-Descent & p-adic BSD ===\n";
      print ("  Tate reduction: 11a1(N=" ^ Z.toString (#conductor gr11) ^ ",kodaira=" ^ #kodairaCode lr11_11
             ^ "), 11a1^8(N=" ^ Z.toString (#conductor gr11t8) ^ ")\n");
      print ("  SEA F_p (p=" ^ Z.toString p41 ^ "): #E(F_p)=" ^ Z.toString card41
             ^ ", trace=" ^ Z.toString tr41 ^ "\n");
      print ("  BSD: 11a1(r=0,Sha=" ^ RB.toString {digits = 6, mode = RB.FmtMidpoint} sha11
             ^ ") 37a1(r=1,Sha=" ^ RB.toString {digits = 6, mode = RB.FmtMidpoint} sha37
             ^ ") 389a1(r=2,Sha=" ^ RB.toString {digits = 6, mode = RB.FmtMidpoint} sha389
             ^ ") 571a1(r=0,Sha=" ^ RB.toString {digits = 6, mode = RB.FmtMidpoint} sha571 ^ ")\n");
      print ("  Heegner: 37a1(D=" ^ Z.toString dHeeg37 ^ ",P=" ^ fmtPt ptHeeg37
             ^ ") 43a1(P=" ^ fmtPt ptHeeg43 ^ ")\n");
      print ("  2-descent 389a1: rank=" ^ Int.toString (#lower rres389)
             ^ " gens=[" ^ String.concatWith "; " (List.map fmtPt gens389) ^ "]\n");
      print ("  Pollack-Stevens p-adic BSD: 11a1(p=5: r=" ^ Int.toString (#rank pbsd11_5)
             ^ ",lam=" ^ Int.toString lam11_5 ^ ",mu=" ^ Int.toString mu11_5
             ^ "; p=11: r=" ^ Int.toString (#rank pbsd11_11)
             ^ ",lam=" ^ Int.toString lam11_11 ^ ") 37a1(p=5: r=" ^ Int.toString (#rank pbsd37_5) ^ ")\n");
      print ("  artifacts: latinModern=" ^ Bool.toString hasLm
             ^ " png=" ^ Int.toString imgW ^ "x" ^ Int.toString imgH ^ "(" ^ Int.toString pngSz ^ "B,var=" ^ fmt2 lumaVar ^ ")"
             ^ " svg2=" ^ Int.toString svgSz ^ "B(diags=0)"
             ^ " pdf2=" ^ Int.toString pdfSz ^ "B(diags=0)\n");
      case outOpt of
        NONE => ()
      | SOME dir =>
          print ("  saved: " ^ dir ^ " (elliptic_curves_bsd_and_heegner.{png,svg,pdf})\n")
    end

  fun main () : unit =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: elliptic_curves_bsd_and_heegner [--out DIR]\n"
    | Run outOpt => runExample outOpt
end

val () = EllipticCurvesBsdAndHeegnerExample.main ()
