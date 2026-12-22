(* Standalone Rune-only example: Number Fields, Class Groups, Thue, Galois, & GChar:
     - Round-4 maximal orders (Dedekind non-monogenic cubic) & polRedAbs
     - Unconditional Bnf.certify on cubic, quartic, and sextic fields
     - Unconditional Thue Diophantine equation solving via Baker-Bilu-Hanrot
     - Relative number field extensions Rnf (Hilbert class field & Steinitz class)
     - Galois group identification & character tables (S_3, D_4, A_5, L(3,2))
     - Hecke Grossencharacters (GChar) & Minkowski embedding / S^1 equidistribution
       2-panel publication plot -> validated PNG / SVG 2 / PDF 2.0.
   Supports optional --out DIR (or --out=DIR) and -h/--help. *)
structure NumberFieldsAndClassGroupsExample =
struct
  structure R = Rational
  structure Z = IntInf
  structure IP = IntPoly
  structure RP = RatPoly
  structure RB = RealBall
  structure CB = ComplexBall
  structure BL = BallLinAlg
  structure AG = AbelianGroup
  structure P = Prime

  fun z (n : int) : Z.int = Z.fromInt n

  fun intPoly (cs : int list) : IP.t =
    IP.fromCoeffs (Vector.fromList (List.map z cs))

  fun intPolyDesc (cs : int list) : IP.t =
    IP.fromDescCoeffs (List.map z cs)

  fun ratPolyInts (cs : int list) : RP.t =
    RP.fromCoeffs (Vector.fromList (List.map R.fromInt cs))

  fun relPolyInts (k : Nf.t, cs : int list) : Nf.elt PolyCtx.poly =
    Vector.fromList (List.map (fn c => Nf.algToBasis (k, ratPolyInts [c])) cs)

  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("number_fields_and_class_groups failed: " ^ msg)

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

  fun evalHomog (poly : IP.t, x : Z.int, y : Z.int) : Z.int =
    let
      val d = IP.degree poly
      fun go (i, yPow, xPow, acc) =
        if i < 0 then acc
        else
          let
            val ci = IP.coeff (poly, i)
            val term = Z.* (ci, Z.* (Vector.sub (xPow, i), yPow))
          in
            go (i - 1, Z.* (yPow, y), xPow, Z.+ (acc, term))
          end
      val xPows =
        let
          val arr = Array.array (d + 1, z 1)
          fun fill i =
            if i > d then Array.vector arr
            else (Array.update (arr, i, Z.* (Array.sub (arr, i - 1), x)); fill (i + 1))
        in
          fill 1
        end
    in
      go (d, z 1, xPows, z 0)
    end

  fun runExample (outOpt : string option) : unit =
    let
      val prec = 128

      (* ================================================================== *)
      (* 1. Round-4 Maximal Orders (Dedekind Non-Monogenic Cubic)           *)
      (* ================================================================== *)
      val pDedekind = intPoly [~8, ~2, ~1, 1] (* x^3 - x^2 - 2x - 8, index 2 *)
      val kDedekind = Nf.init {poly = pDedekind, prec = prec, partialMaxOrder = false}
      val () = need (List.null (Nf.certify kDedekind), "Nf.certify failed on Dedekind cubic")
      val dedIdx = Nf.index kDedekind
      val dedDisc = Nf.fieldDisc kDedekind
      val () = need (dedIdx = z 2, "expected index 2 for Dedekind cubic")
      val () = need (Z.* (dedDisc, Z.* (dedIdx, dedIdx)) = IP.disc pDedekind,
                     "disc(T) <> d_K * index^2")
      val (pDedRed, _) = Nf.polRedAbs pDedekind
      val () = need (IP.degree pDedRed = 3, "polRedAbs degree mismatch")

      (* ================================================================== *)
      (* 2. Unconditional Bnf.certify on Cubic, Quartic & Sextic Fields     *)
      (* ================================================================== *)
      val pCub = intPoly [11, 0, 0, 1]           (* x^3 + 11, d = -3267, h = 2 *)
      val pQuart = intPoly [23, 0, 0, 0, 1]      (* x^4 + 23, d = 48668, h = 3 *)
      val pSext = intPoly [1, 0, 0, ~1, 0, 0, 1] (* x^6 - x^3 + 1, d = -19683, h = 1 *)

      fun certifyField (tag : string, pol : IP.t, expDisc : Z.int, expClOrd : Z.int) : Bnf.t * RB.t =
        let
          val b = Bnf.certify (Bnf.init {poly = pol, prec = prec, tech = NONE})
          val k = Bnf.nf b
          val {group = clGrp, ...} = Bnf.classGroup b
          val reg = Bnf.regulator b
          val fus = Bnf.fundUnits b
          val (r1, r2) = Nf.sign k
        in
          need (Bnf.status b = MathError.Unconditional, tag ^ " not Unconditional");
          need (Nf.fieldDisc k = expDisc, tag ^ " disc mismatch");
          need (AG.order clGrp = expClOrd, tag ^ " class number mismatch");
          need (List.length fus = r1 + r2 - 1, tag ^ " unit rank mismatch");
          need (List.all (fn u =>
            let val nm = Nf.eltNorm (k, u)
            in nm = R.one orelse nm = R.fromInt ~1 end) fus,
            tag ^ " unit norm <> +/-1");
          need (RB.isPositive reg, tag ^ " regulator not positive");
          (b, reg)
        end

      val (bCub, regCub) = certifyField ("cubic", pCub, z ~3267, z 2)
      val (bQuart, regQuart) = certifyField ("quartic", pQuart, z 48668, z 3)
      val (bSext, regSext) = certifyField ("sextic", pSext, z ~19683, z 1)

      (* ================================================================== *)
      (* 3. Unconditional Thue Equation Solving                             *)
      (* ================================================================== *)
      val pThue3 = intPoly [~1, ~3, 0, 1]       (* x^3 - 3*x*y^2 - y^3 = 1 *)
      val pThue4 = intPoly [1, 0, ~4, 0, 1]     (* x^4 - 4*x^2*y^2 + y^4 = 1 *)
      val th3 = Thue.init {poly = pThue3, unconditional = true}
      val th4 = Thue.init {poly = pThue4, unconditional = true}
      val sols3 = Thue.solve (th3, z 1, NONE)
      val sols4 = Thue.solve (th4, z 1, NONE)
      val () = need (Thue.status th3 = MathError.Unconditional
                     andalso Thue.status th4 = MathError.Unconditional,
                     "Thue status not Unconditional")
      val () = need (List.length sols3 = 6
                     andalso List.all (fn (x, y) => evalHomog (pThue3, x, y) = z 1) sols3,
                     "Thue cubic solutions check failed")
      val () = need (List.length sols4 = 12
                     andalso List.all (fn (x, y) => evalHomog (pThue4, x, y) = z 1) sols4,
                     "Thue quartic solutions check failed")

      (* ================================================================== *)
      (* 4. Relative Number Fields (Rnf): Hilbert Class Field & Steinitz    *)
      (* ================================================================== *)
      val bnfQ5m = Bnf.certify (Bnf.init {poly = intPoly [5, 0, 1], prec = prec, tech = NONE})
      val kQ5m = Bnf.nf bnfQ5m
      val pRelHcf = relPolyInts (kQ5m, [1, 0, 1])      (* y^2 + 1 over Q(sqrt(-5)) *)
      val pRelNonFree = relPolyInts (kQ5m, [~2, 0, 1]) (* y^2 - 2 over Q(sqrt(-5)) *)

      val rHcf = Rnf.init (kQ5m, pRelHcf)
      val (relDiscHcf, _) = Rnf.disc (kQ5m, pRelHcf)
      val () = need (Ideal.norm (kQ5m, relDiscHcf) = R.one,
                     "Hilbert class field relDisc <> 1")
      val () = need (Rnf.isFree (bnfQ5m, pRelHcf),
                     "Hilbert class field should be free over O_K")

      val rNonFree = Rnf.init (kQ5m, pRelNonFree)
      val (relDiscNF, _) = Rnf.disc (kQ5m, pRelNonFree)
      val (_, steinitzIdl) = Rnf.steinitz (bnfQ5m, pRelNonFree)
      val () = need (not (Rnf.isFree (bnfQ5m, pRelNonFree)),
                     "Q(sqrt(-5), sqrt(2)) / Q(sqrt(-5)) should be non-free")
      val () = need (#generator (Bnf.isPrincipal (bnfQ5m, steinitzIdl)) = NONE,
                     "Steinitz class of non-free extension must be non-principal")
      val absL = Rnf.absNf rNonFree
      val dK5 = Z.abs (Nf.fieldDisc kQ5m)
      val dL5 = Z.abs (Nf.fieldDisc absL)
      val () = need (dL5 = Z.* (R.num (Ideal.norm (kQ5m, relDiscNF)), Z.* (dK5, dK5)),
                     "Rnf tower discriminant formula mismatch")

      (* ================================================================== *)
      (* 5. Galois Group Identification & Character Table                   *)
      (* ================================================================== *)
      val fallbackCfg : MathData.config =
        {dataDir = SOME "/nonexistent_pari_data_dir", budget = MathBudget.default}
      val pS3 = intPolyDesc [1, 0, 0, 0, 0, 0, 108]
      val gS3 = Option.valOf (Galois.init (pS3, NONE))
      val () = need (Galois.order gS3 = 6 andalso Galois.identify gS3 = (6, 1)
                     andalso not (Galois.isAbelian gS3), "S3 galois check failed")
      val ctS3 = Galois.charTable prec gS3
      val () = need (Vector.length (#table ctS3) = 3, "S3 charTable rows <> 3")

      val gD4 = Galois.splittingInit (intPolyDesc [1, 0, 0, 0, ~2], NONE)
      val () = need (Galois.order gD4 = 8 andalso Galois.identify gD4 = (8, 3),
                     "D4 splittingInit failed")

      val gidA5 = Galois.polGalois (fallbackCfg, intPolyDesc [1, 0, 0, 0, 20, 16])
      val gidL32 = Galois.polGalois (fallbackCfg, intPolyDesc [1, 0, 0, 0, 0, 0, ~7, 3])
      val () = need (#order gidA5 = 60 andalso #order gidL32 = 168,
                     "polGalois A5/L32 failed")

      (* ================================================================== *)
      (* 6. Hecke Grossencharacter (GChar) & Minkowski Embedding Plot       *)
      (* ================================================================== *)
      val bnfQi = Bnf.certify (Bnf.init {poly = intPoly [1, 0, 1], prec = prec, tech = NONE})
      val nfQi = Bnf.nf bnfQi
      val modQi1 : Ideal.modulus = (Ideal.fromInt (nfQi, z 1), Vector.fromList [])
      val gcQi = GChar.init prec (bnfQi, modQi1)
      val chiW4 = GChar.algebraic (gcQi, Vector.fromList [4, 0], [])
      val () = need (GChar.isAlgebraic (gcQi, chiW4) = SOME (Vector.fromList [4, 0]),
                     "GChar isAlgebraic mismatch")
      val () = need (Ideal.norm (nfQi, GChar.conductor (gcQi, chiW4)) = R.one,
                     "GChar conductor mismatch")

      val splitPrimes =
        List.filter (fn p => Z.mod (p, z 4) = z 1)
          (List.tabulate (Vector.length (P.primesInRange (z 5, z 250)),
            fn i => Vector.sub (P.primesInRange (z 5, z 250), i)))
      val tol = RB.mul2Exp (RB.one, z ~48)
      val gcharAnglePts =
        Vector.fromList (List.concat (List.map (fn p =>
          let
            val prs = Ideal.primeDec (nfQi, p, NONE)
          in
            List.map (fn pr =>
              let
                val idl = Ideal.fromPrime (nfQi, pr)
                val v = GChar.eval prec (gcQi, chiW4, idl)
                val nSq = RB.fromIntInf (Z.* (p, p))
                val normV = CB.abs prec v
                val () = need (RB.provablyLt (RB.abs (RB.sub prec (normV, nSq)), tol),
                               "GChar |chi(pr)| <> N(pr)^2")
                val unitV = CB.scale prec (RB.inv prec nSq, v)
              in
                (RB.toReal (CB.re unitV), RB.toReal (CB.im unitV))
              end) prs
          end) splitPrimes))

      (* Real quadratic field Q(sqrt(5)): Minkowski embedding of O_K & units *)
      val bnfQ5 = Bnf.certify (Bnf.init {poly = intPoly [~1, ~1, 1], prec = prec, tech = NONE})
      val nfQ5 = Bnf.nf bnfQ5
      val fuQ5 = List.hd (Bnf.fundUnits bnfQ5)
      val latticePts =
        let
          val rng = [~2, ~1, 0, 1, 2]
          val pairs =
            List.concat (List.map (fn a =>
              List.map (fn b =>
                let
                  val elt = Nf.algToBasis (nfQ5, ratPolyInts [a, b])
                  val embs = Nf.eltEmbed 64 (nfQ5, elt)
                in
                  (RB.toReal (CB.re (Vector.sub (embs, 0))),
                   RB.toReal (CB.re (Vector.sub (embs, 1))))
                end) rng) rng)
        in
          Vector.fromList pairs
        end
      val unitPts =
        Vector.fromList (List.concat (List.map (fn e =>
          let
            val uPow = Nf.eltPow (nfQ5, fuQ5, z e)
            val embs = Nf.eltEmbed 64 (nfQ5, uPow)
            val x = RB.toReal (CB.re (Vector.sub (embs, 0)))
            val y = RB.toReal (CB.re (Vector.sub (embs, 1)))
          in
            [(x, y), (~x, ~y)]
          end) [~3, ~2, ~1, 0, 1, 2, 3]))

      (* ================================================================== *)
      (* 7. 2-Panel Publication Plot -> Validated PNG / SVG 2 / PDF 2.0     *)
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
        lineWidthPt = 1.4
      }

      val panel1 =
        Plot.single (
          Plot.withTheme theme (
            Plot.withSizePt (310.0, 215.0) (
              Plot.withAspectEqual true (
                Plot.withTitle "GChar chi(4,0) on S1" (
                  Plot.withXLabel "Re" (
                    Plot.withYLabel "Im" (
                      Plot.withXLim (~1.35, 1.35) (
                        Plot.withYLim (~1.35, 1.35) (
                          Plot.withLegend Plot.LegendTopRight (
                            Plot.plot2d [
                              Plot.withLabel "|z| = 1" (
                                Plot.withColor cSlate (Plot.withDash [3.0, 2.0] (
                                  Plot.parametric2d ((0.0, 6.2831853), fn t => (Math.cos t, Math.sin t))))),
                              Plot.withLabel "Split prime p" (
                                Plot.withColor cBlue (
                                  Plot.withMarker (Plot.MarkerCircle, 2.4) (Plot.scatter gcharAnglePts)))
                            ]))))))))))

      val panel2 =
        Plot.single (
          Plot.withTheme theme (
            Plot.withSizePt (310.0, 215.0) (
              Plot.withTitle "Minkowski" (
                Plot.withXLabel "$\\sigma_1(x)$" (
                  Plot.withYLabel "$\\sigma_2(x)$" (
                    Plot.withXLim (~4.5, 4.5) (
                      Plot.withYLim (~4.5, 4.5) (
                        Plot.withLegend Plot.LegendOutsideRight (
                          Plot.plot2d [
                            Plot.withLabel "|s1*s2| = 1" (
                              Plot.withColor cOrange (Plot.withDash [3.0, 2.0] (
                                Plot.implicit2d ({xRange = (~4.5, 4.5), yRange = (~4.5, 4.5), grid = (48, 48)},
                                  fn (x, y) => Real.abs (x * y) - 1.0)))),
                            Plot.withLabel "O_K lattice" (
                              Plot.withColor cSlate (
                                Plot.withMarker (Plot.MarkerCircle, 2.2) (Plot.scatter latticePts))),
                            Plot.withLabel "Units +-u^k" (
                              Plot.withColor cGreen (
                                Plot.withMarker (Plot.MarkerDiamond, 3.6) (Plot.scatter unitPts)))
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
        title = SOME "Rune Math: Number Fields, Class Groups, Galois & Grossencharacters",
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
            val pPng = OS.Path.concat (dir, "number_fields_and_class_groups.png")
            val pSvg = OS.Path.concat (dir, "number_fields_and_class_groups.svg")
            val pPdf = OS.Path.concat (dir, "number_fields_and_class_groups.pdf")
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
      print "=== Number Fields: Round-4, Bnf.certify, Thue, Rnf, Galois & Grossencharacters ===\n";
      print ("  Round-4 Dedekind cubic: d_K=" ^ Z.toString dedDisc
             ^ " index=" ^ Z.toString dedIdx
             ^ " polRedAbs=" ^ IP.toString ("x", pDedRed) ^ "\n");
      print ("  Bnf.certify (Unconditional): cubic(h=2,R="
             ^ RB.toString {digits = 8, mode = RB.FmtMidpoint} regCub
             ^ ") quartic(h=3,R=" ^ RB.toString {digits = 8, mode = RB.FmtMidpoint} regQuart
             ^ ") sextic(h=1,R=" ^ RB.toString {digits = 8, mode = RB.FmtMidpoint} regSext ^ ")\n");
      print ("  Thue (Unconditional): cubic=" ^ Int.toString (List.length sols3)
             ^ " sols, quartic=" ^ Int.toString (List.length sols4) ^ " sols\n");
      print ("  Rnf over Q(sqrt(-5)): HCF free=" ^ Bool.toString (Rnf.isFree (bnfQ5m, pRelHcf))
             ^ ", non-free |d_L|=" ^ Z.toString dL5 ^ "\n");
      print ("  Galois: S3(ord=" ^ Int.toString (Galois.order gS3)
             ^ "), D4(ord=" ^ Int.toString (Galois.order gD4)
             ^ "), polGalois(A5=" ^ Int.toString (#order gidA5)
             ^ ", L32=" ^ Int.toString (#order gidL32) ^ ")\n");
      print ("  GChar Z[i] wt=(4,0): verified " ^ Int.toString (Vector.length gcharAnglePts)
             ^ " prime ideals, Q(sqrt(5)) Minkowski unit pts=" ^ Int.toString (Vector.length unitPts) ^ "\n");
      print ("  artifacts: latinModern=" ^ Bool.toString hasLm
             ^ " png=" ^ Int.toString imgW ^ "x" ^ Int.toString imgH ^ "(" ^ Int.toString pngSz ^ "B,var=" ^ fmt2 lumaVar ^ ")"
             ^ " svg2=" ^ Int.toString svgSz ^ "B(diags=0)"
             ^ " pdf2=" ^ Int.toString pdfSz ^ "B(diags=0)\n");
      case outOpt of
        NONE => ()
      | SOME dir =>
          print ("  saved: " ^ dir ^ " (number_fields_and_class_groups.{png,svg,pdf})\n")
    end

  fun main () : unit =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: number_fields_and_class_groups [--out DIR]\n"
    | Run outOpt => runExample outOpt
end

val () = NumberFieldsAndClassGroupsExample.main ()
