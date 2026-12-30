(* Standalone Rune-only example: Hermitian Algebraic Function Fields,
   Riemann-Roch Spaces, AG Goppa Codes, MacWilliams Duality & Decoding:
     - Direct construction of Hermitian algebraic function fields
       y^q + y = x^(q+1) over F_(q^2) in lib/math/funfield (AlgFunField,
       Places, Divisor, RiemannRoch) for q = 2 (F_4, g = 1, 8 affine + 1 inf
       rational places) and q = 3 (F_9, g = 3, 27 affine + 1 inf places),
       attaining the Hasse-Weil maximal curve bound q^3 + 1
     - Weierstrass gap numbers at P_oo and exact Hess Riemann-Roch spaces
       L(m * P_oo)
     - Construction of evaluation AG Goppa codes C_L(D, m * P_oo) and
       differential residue codes C_Omega(D, m * P_oo) in lib/math/code
       (AgCode, LinCode), certifying Residue Theorem duality C_L^perp = C_Omega
       and the Hermitian duality identity C_Omega(m) = C_L(q^3 + 2g - 2 - m)
     - Exact minimum weight, Goppa designed distance d* & Singleton bound,
       exact weight enumerators, and Krawtchouk MacWilliams identity
     - Skorobogatov-Vladut algebraic error-locator decoding recovering exact
       codewords, error positions, and vanishing error-locator functions
     - Validated SVG 2 2-panel rate-distance & weight-spectrum figure + JSON +
       Markdown report export.
   Supports optional --out DIR (or --out=DIR) and -h/--help. *)
structure AgGoppaCodeExample =
struct
  structure R = Rational
  structure Z = IntInf
  structure FF = FiniteField
  structure PC = PolyCtx
  structure IP = IntPoly
  structure FFB = FunFieldBudget
  structure AFF = AlgFunField
  structure PL = Places
  structure DV = Divisor
  structure RR = RiemannRoch
  structure CB = CodeBudget
  structure LC = LinCode
  structure AC = AgCode

  fun z (n : int) : Z.int = Z.fromInt n

  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("ag_goppa_code failed: " ^ msg)

  fun fmtIntList (xs : int list) : string =
    "[" ^ String.concatWith ", " (List.map Int.toString xs) ^ "]"

  fun fmtWeightDist (wd : LC.weight_dist) : string =
    String.concatWith " + "
      (List.map (fn (w, c) =>
        if w = 0 then Z.toString c
        else if c = z 1 then "x^" ^ Int.toString w
        else Z.toString c ^ "*x^" ^ Int.toString w) wd)

  fun weightDistJson (wd : LC.weight_dist) : Json.value =
    Json.Array (List.map (fn (w, c) =>
      Json.Object [("weight", Json.int w), ("count", Json.intInf c)]) wd)

  (* Build the Hermitian defining polynomial y^q + y - x^(q+1) in F_(q^2)[x][y]. *)
  fun buildHermitianFunField (p : int, q : int) : FF.field * FF.elt AFF.field =
    let
      val ff = FF.init (z p, 2)
      val ffCtx = FF.finiteFieldCtx ff
      val rCtx = #ring (#field ffCtx)
      val zeroE = FF.zero ff
      val oneE = FF.one ff
      val negOneE = FF.neg (ff, oneE)
      fun polyX (cs : FF.elt list) : FF.elt PC.poly =
        PC.normalize rCtx (Vector.fromList cs)
      val negXq1 =
        polyX (List.tabulate (q + 2, fn i => if i = q + 1 then negOneE else zeroE))
      val onePoly = polyX [oneE]
      val zeroPoly = polyX []
      val defPoly =
        Vector.tabulate (q + 1, fn j =>
          if j = 0 then negXq1
          else if j = 1 then onePoly
          else if j = q then onePoly
          else zeroPoly)
      val fld = AFF.createFiniteFieldPoly (FFB.strict16MiB, ffCtx, defPoly, {xName = "x", yName = "y"})
    in
      (ff, fld)
    end

  fun allFieldElems (ff : FF.field) : FF.elt vector =
    let
      val p = FF.prime ff
      val deg = FF.degree ff
      val qOrd = Z.toInt (FF.order ff)
      fun decode idx =
        let
          fun loop (i, rem, acc) =
            if i >= deg then Vector.fromList (List.rev acc)
            else
              let val (qn, d) = Z.quotRem (rem, p) in
                loop (i + 1, qn, d :: acc)
              end
        in
          FF.fromCoeffs (ff, loop (0, z idx, []))
        end
    in
      Vector.tabulate (qOrd, decode)
    end

  fun nonzeroFieldElems (ff : FF.field) : FF.elt vector =
    let
      val all = allFieldElems ff
      val lst = List.filter (fn e => not (FF.isZero e)) (Vector.foldr (op ::) [] all)
    in
      Vector.fromList lst
    end

  fun randCodeword (c : AC.t, g : Random.gen) : AC.codeword * Random.gen =
    let
      val ff = AC.field c
      val all = allFieldElems ff
      val qOrd = Vector.length all
      val k = AC.dimension c
      fun build (i, acc, gen) =
        if i >= k then (Vector.fromList (List.rev acc), gen)
        else
          let val (idx, gen') = Random.int (0, qOrd - 1) gen in
            build (i + 1, Vector.sub (all, idx) :: acc, gen')
          end
      val (msg, g') = build (0, [], g)
    in
      (AC.encode (c, msg), g')
    end

  fun injectErrors (c : AC.t, cw : AC.codeword, w : int, g : Random.gen)
      : AC.codeword * int list * Random.gen =
    let
      val ff = AC.field c
      val n = AC.length c
      val nz = nonzeroFieldElems ff
      val nzLen = Vector.length nz
      fun pickPos (cnt, chosen, gen) =
        if cnt >= w then (chosen, gen)
        else
          let val (pos, gen') = Random.int (0, n - 1) gen in
            if List.exists (fn p => p = pos) chosen then pickPos (cnt, chosen, gen')
            else pickPos (cnt + 1, pos :: chosen, gen')
          end
      fun insSort (x, []) = [x]
        | insSort (x, y :: ys) = if x < y then x :: y :: ys else y :: insSort (x, ys)
      val (rawPos, g1) = pickPos (0, [], g)
      val positions = List.foldl insSort [] rawPos
      fun pickVals ([], acc, gen) = (List.rev acc, gen)
        | pickVals (p :: ps, acc, gen) =
            let val (idx, gen') = Random.int (0, nzLen - 1) gen in
              pickVals (ps, (p, Vector.sub (nz, idx)) :: acc, gen')
            end
      val (pairs, g2) = pickVals (positions, [], g1)
      fun errAt i =
        case List.find (fn (p, _) => p = i) pairs of
          SOME (_, ev) => ev
        | NONE => FF.zero ff
      val recv = Vector.tabulate (n, fn i => FF.add (ff, Vector.sub (cw, i), errAt i))
    in
      (recv, positions, g2)
    end

  fun verifyDecode (label : string, c : AC.t, cw : AC.codeword,
                    recv : AC.codeword, expectedPos : int list) : unit =
    case AC.decodeWithInfo (c, recv) of
      NONE => raise Fail ("ag_goppa_code decode returned NONE for " ^ label)
    | SOME res =>
        let
          val ff = AC.field c
          val () = need (#codeword res = cw, label ^ ": recovered codeword mismatch")
          val () = need (AC.member (c, #codeword res), label ^ ": recovered word not in code")
          val () = need (#errorPositions res = expectedPos, label ^ ": error positions mismatch")
          val sumRecv =
            Vector.tabulate (AC.length c, fn i =>
              FF.add (ff, Vector.sub (#codeword res, i), Vector.sub (#error res, i)))
          val () = need (sumRecv = recv, label ^ ": c + e <> received")
          val () =
            if List.null expectedPos then
              need (not (Option.isSome (#locator res)), label ^ ": expected NONE locator for 0 errors")
            else
              case #locator res of
                NONE => raise Fail (label ^ ": missing error locator function")
              | SOME locF =>
                  let val pls = AC.places c in
                    need (not (AFF.isZero (AC.funField c, locF)), label ^ ": zero locator");
                    need (List.all (fn idx =>
                      case PL.evaluateOpt (Vector.sub (pls, idx), locF) of
                        SOME r =>
                          (case PL.residueToBaseOpt (Vector.sub (pls, idx), r) of
                             SOME v => FF.isZero v
                           | NONE => false)
                      | NONE => false) expectedPos,
                      label ^ ": locator does not vanish at all error places")
                  end
        in
          ()
        end

  fun exactMinDist (label : string, c : AC.t) : int =
    case LC.minimumWeight CB.strict16MiB (AC.toLinCode c) of
      MathError.Decided {distance, ...} => distance
    | MathError.Undetermined _ => raise Fail ("ag_goppa_code minimumWeight undetermined: " ^ label)

  fun writeText (path : string, text : string) : unit =
    let
      val outs = TextIO.openOut path
      val () = (TextIO.output (outs, text); TextIO.closeOut outs)
               handle ex => (TextIO.closeOut outs; raise ex)
    in () end

  fun ensureDir (dir : string) : unit =
    let
      val exists = (OS.FileSys.isDir dir handle OS.SysErr _ => false)
    in
      if exists then ()
      else
        let
          val parent = OS.Path.dir dir
          val () =
            if String.size parent > 0 andalso parent <> dir
               andalso parent <> "." andalso parent <> "/" then
              ensureDir parent
            else ()
        in
          OS.FileSys.mkDir dir
        end
    end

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

  fun withOutputDir (outOpt : string option, f : string -> 'a) : 'a =
    case outOpt of
      NONE => withTempDir f
    | SOME dir => (ensureDir dir; f dir)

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
              let val dir = String.extract (arg, 6, NONE) in
                if String.size dir = 0 then raise Fail "empty --out directory"
                else loop (rest, SOME dir)
              end
            else raise Fail ("unknown argument: " ^ arg ^ " (use --out DIR or --help)")
    in
      loop (args, NONE)
    end

  (* Build validated 2-panel SVG 2 visualization:
       Left panel:  Rate R = k/n vs relative designed distance delta = d*/n for
                    Hermitian H_2 (n=8, g=1) and H_3 (n=27, g=3) vs Singleton & Goppa bounds
       Right panel: Log10 weight enumerator spectrum of Hermitian [27, 4, 21] over F_9 *)
  fun buildSvgFigure (h2Tradeoff : (int * int * int) list,
                      h3Tradeoff : (int * int * int) list,
                      wdH3m6 : LC.weight_dist) : Svg.document =
    let
      val canvasW = 860.0
      val canvasH = 400.0
      val colBg = Color.fromRgb8 (250, 251, 253)
      val colCard = Color.white
      val colBorder = Color.fromRgb8 (203, 213, 225)
      val colAxis = Color.fromRgb8 (30, 41, 59)
      val colGrid = Color.fromRgb8 (226, 232, 240)
      val colText = Color.fromRgb8 (15, 23, 42)
      val colMuted = Color.fromRgb8 (71, 85, 105)
      val colBlue = Vector.sub (ColorPalette.okabeIto, 4)
      val colOrange = Vector.sub (ColorPalette.okabeIto, 0)
      val colGreen = Vector.sub (ColorPalette.okabeIto, 2)
      val colSlate = Color.fromRgb8 (100, 116, 139)

      (* Left panel: (R, delta) in [0, 1] x [0, 1] *)
      val p1X = 66.0
      val p1Y = 76.0
      val p1W = 336.0
      val p1H = 248.0
      fun mapRD (rVal : real, dVal : real) : Geom2d.point =
        Geom2d.pt (p1X + rVal * p1W, p1Y + p1H - dVal * p1H)

      val ticks = [0.0, 0.25, 0.50, 0.75, 1.0]
      val gridL =
        List.map (fn v =>
          let
            val py = p1Y + p1H - v * p1H
            val px = p1X + v * p1W
          in
            SvgBuild.g [] [
              SvgBuild.line [SvgBuild.strokeColor colGrid, SvgBuild.strokeWidth 1.0,
                             SvgBuild.dash [3.0, 3.0]]
                {x1 = p1X, y1 = py, x2 = p1X + p1W, y2 = py},
              SvgBuild.text [SvgBuild.fillColor colMuted, SvgBuild.fontFamily "sans-serif",
                             SvgBuild.fontSize 9.5, SvgBuild.anchorEnd, SvgBuild.baselineMiddle]
                {x = p1X - 8.0, y = py} (SvgNum.formatWith 2 v),
              SvgBuild.line [SvgBuild.strokeColor colAxis, SvgBuild.strokeWidth 1.0]
                {x1 = px, y1 = p1Y + p1H, x2 = px, y2 = p1Y + p1H + 4.0},
              SvgBuild.text [SvgBuild.fillColor colMuted, SvgBuild.fontFamily "sans-serif",
                             SvgBuild.fontSize 9.5, SvgBuild.anchorMiddle]
                {x = px, y = p1Y + p1H + 16.0} (SvgNum.formatWith 2 v)
            ]
          end) ticks

      (* Asymptotic Singleton R + delta = 1 and H_3 Goppa line R + delta = 1 - (g-1)/n = 25/27 *)
      val singletonLine =
        SvgBuild.polyline [SvgBuild.noFill, SvgBuild.strokeColor colSlate,
                           SvgBuild.strokeWidth 1.6, SvgBuild.dash [5.0, 3.0]]
          [mapRD (0.0, 1.0), mapRD (1.0, 0.0)]
      val goppaFloor = 1.0 - 2.0 / 27.0
      val goppaLine =
        SvgBuild.polyline [SvgBuild.noFill, SvgBuild.strokeColor colGreen,
                           SvgBuild.strokeWidth 1.5, SvgBuild.dash [2.5, 2.5]]
          [mapRD (0.0, goppaFloor), mapRD (goppaFloor, 0.0)]

      fun mkTradeSeries (sid : string, col : Color.t, n : int, pts : (int * int * int) list) =
        let
          val gpts =
            List.map (fn (_, k, dStar) =>
              mapRD (Real.fromInt k / Real.fromInt n,
                     Real.fromInt dStar / Real.fromInt n)) pts
          val dots =
            List.map (fn pt =>
              SvgBuild.circle [SvgBuild.fillColor col, SvgBuild.strokeColor Color.white,
                               SvgBuild.strokeWidth 1.2]
                {cx = #x pt, cy = #y pt, r = 3.8}) gpts
        in
          SvgBuild.g [SvgBuild.id sid]
            (SvgBuild.polyline [SvgBuild.noFill, SvgBuild.strokeColor col, SvgBuild.strokeWidth 2.0] gpts
             :: dots)
        end

      (* Right panel: Weight spectrum of [27, 4, 21] over F_9 (log10(count + 1)) *)
      val p2X = 486.0
      val p2Y = 76.0
      val p2W = 336.0
      val p2H = 248.0
      val maxLog = 4.0 (* 9^4 = 6561 -> log10 ~ 3.82 *)
      val barW = p2W / 28.0
      val log10 = fn x => Math.ln x / Math.ln 10.0

      val yTicksR = [0, 1, 2, 3, 4]
      val gridR =
        List.map (fn lv =>
          let val py = p2Y + p2H - (Real.fromInt lv / maxLog) * p2H in
            SvgBuild.g [] [
              SvgBuild.line [SvgBuild.strokeColor colGrid, SvgBuild.strokeWidth 1.0,
                             SvgBuild.dash [3.0, 3.0]]
                {x1 = p2X, y1 = py, x2 = p2X + p2W, y2 = py},
              SvgBuild.text [SvgBuild.fillColor colMuted, SvgBuild.fontFamily "sans-serif",
                             SvgBuild.fontSize 9.5, SvgBuild.anchorEnd, SvgBuild.baselineMiddle]
                {x = p2X - 8.0, y = py} ("10^" ^ Int.toString lv)
            ]
          end) yTicksR

      val xTicksR = [0, 5, 10, 15, 21, 27]
      val xTickNodesR =
        List.map (fn w =>
          let val px = p2X + (Real.fromInt w + 0.5) * barW in
            SvgBuild.g [] [
              SvgBuild.line [SvgBuild.strokeColor colAxis, SvgBuild.strokeWidth 1.0]
                {x1 = px, y1 = p2Y + p2H, x2 = px, y2 = p2Y + p2H + 4.0},
              SvgBuild.text [SvgBuild.fillColor colMuted, SvgBuild.fontFamily "sans-serif",
                             SvgBuild.fontSize 9.5, SvgBuild.anchorMiddle]
                {x = px, y = p2Y + p2H + 16.0} (Int.toString w)
            ]
          end) xTicksR

      val gapHighlight =
        SvgBuild.rect [SvgBuild.fillColor (Color.fromRgb8 (254, 243, 199)), SvgBuild.fillOpacity 0.55]
          {x = p2X + barW, y = p2Y, width = 20.0 * barW, height = p2H}

      val barsR =
        List.map (fn (w, cnt) =>
          let
            val lv = log10 (Real.fromLargeInt cnt + 1.0)
            val bh = (lv / maxLog) * p2H
            val bx = p2X + Real.fromInt w * barW + 1.2
            val col = if w = 0 then colSlate else if w = 21 then colOrange else colBlue
          in
            SvgBuild.rect [SvgBuild.fillColor col]
              {x = bx, y = p2Y + p2H - bh, width = barW - 2.4, height = bh}
          end) wdH3m6

      val body = [
        SvgBuild.title "Hermitian Algebraic-Geometric Goppa Codes: Rate-Distance & Weight Spectrum",
        SvgBuild.desc "AG code rate-distance tradeoff for H_2/F_4 and H_3/F_9 plus [27,4,21] weight spectrum.",
        SvgBuild.rect [SvgBuild.fillColor colBg] {x = 0.0, y = 0.0, width = canvasW, height = canvasH},
        SvgBuild.text [SvgBuild.fillColor colText, SvgBuild.fontFamily "sans-serif",
                       SvgBuild.fontSize 15.0, SvgBuild.fontWeight "bold", SvgBuild.anchorMiddle]
          {x = canvasW * 0.5, y = 26.0}
          "Hermitian AG Goppa Codes: Function Fields, Riemann-Roch & Decoding",
        (* Left card *)
        SvgBuild.roundedRect [SvgBuild.fillColor colCard, SvgBuild.strokeColor colBorder,
                              SvgBuild.strokeWidth 1.0]
          {x = 18.0, y = 44.0, width = 406.0, height = 336.0, rx = 8.0, ry = 8.0},
        SvgBuild.text [SvgBuild.fillColor colText, SvgBuild.fontFamily "sans-serif",
                       SvgBuild.fontSize 12.0, SvgBuild.fontWeight "bold", SvgBuild.anchorMiddle]
          {x = 221.0, y = 63.0}
          "Rate (k/n) vs Relative Distance (d*/n)",
        SvgBuild.g [SvgBuild.id "rd-grid"] gridL,
        singletonLine,
        goppaLine,
        mkTradeSeries ("series-h2", colOrange, 8, h2Tradeoff),
        mkTradeSeries ("series-h3", colBlue, 27, h3Tradeoff),
        SvgBuild.line [SvgBuild.strokeColor colAxis, SvgBuild.strokeWidth 1.4]
          {x1 = p1X, y1 = p1Y + p1H, x2 = p1X + p1W, y2 = p1Y + p1H},
        SvgBuild.line [SvgBuild.strokeColor colAxis, SvgBuild.strokeWidth 1.4]
          {x1 = p1X, y1 = p1Y + p1H, x2 = p1X, y2 = p1Y},
        SvgBuild.text [SvgBuild.fillColor colBlue, SvgBuild.fontFamily "sans-serif",
                       SvgBuild.fontSize 9.5, SvgBuild.fontWeight "bold"]
          {x = p1X + 168.0, y = p1Y + 18.0} "H_3 / F_9 (n=27, g=3)",
        SvgBuild.text [SvgBuild.fillColor colOrange, SvgBuild.fontFamily "sans-serif",
                       SvgBuild.fontSize 9.5, SvgBuild.fontWeight "bold"]
          {x = p1X + 168.0, y = p1Y + 34.0} "H_2 / F_4 (n=8, g=1)",
        SvgBuild.text [SvgBuild.fillColor colSlate, SvgBuild.fontFamily "sans-serif",
                       SvgBuild.fontSize 9.5]
          {x = p1X + 168.0, y = p1Y + 50.0} "Singleton R + delta = 1",
        SvgBuild.text [SvgBuild.fillColor colGreen, SvgBuild.fontFamily "sans-serif",
                       SvgBuild.fontSize 9.5]
          {x = p1X + 168.0, y = p1Y + 66.0} "Goppa floor (1 - 2/27)",
        SvgBuild.text [SvgBuild.fillColor colText, SvgBuild.fontFamily "sans-serif",
                       SvgBuild.fontSize 11.0, SvgBuild.anchorMiddle]
          {x = p1X + p1W * 0.5, y = 362.0} "Code Rate R = k / n",
        SvgBuild.text [SvgBuild.fillColor colText, SvgBuild.fontFamily "sans-serif",
                       SvgBuild.fontSize 11.0, SvgBuild.anchorMiddle,
                       SvgBuild.rotateAround (~90.0, 32.0, p1Y + p1H * 0.5)]
          {x = 32.0, y = p1Y + p1H * 0.5} "Relative Distance d* / n",
        (* Right card *)
        SvgBuild.roundedRect [SvgBuild.fillColor colCard, SvgBuild.strokeColor colBorder,
                              SvgBuild.strokeWidth 1.0]
          {x = 438.0, y = 44.0, width = 404.0, height = 336.0, rx = 8.0, ry = 8.0},
        SvgBuild.text [SvgBuild.fillColor colText, SvgBuild.fontFamily "sans-serif",
                       SvgBuild.fontSize 12.0, SvgBuild.fontWeight "bold", SvgBuild.anchorMiddle]
          {x = 640.0, y = 63.0}
          "Weight Spectrum of Hermitian [27, 4, 21] over F_9",
        gapHighlight,
        SvgBuild.g [SvgBuild.id "ws-grid"] gridR,
        SvgBuild.g [SvgBuild.id "ws-xticks"] xTickNodesR,
        SvgBuild.g [SvgBuild.id "ws-bars"] barsR,
        SvgBuild.line [SvgBuild.strokeColor colAxis, SvgBuild.strokeWidth 1.4]
          {x1 = p2X, y1 = p2Y + p2H, x2 = p2X + p2W, y2 = p2Y + p2H},
        SvgBuild.line [SvgBuild.strokeColor colAxis, SvgBuild.strokeWidth 1.4]
          {x1 = p2X, y1 = p2Y + p2H, x2 = p2X, y2 = p2Y},
        SvgBuild.text [SvgBuild.fillColor colOrange, SvgBuild.fontFamily "sans-serif",
                       SvgBuild.fontSize 10.0, SvgBuild.fontWeight "bold", SvgBuild.anchorMiddle]
          {x = p2X + 11.0 * barW, y = p2Y + 34.0}
          "Zero-codeword gap (0 < w < d = 21)",
        SvgBuild.text [SvgBuild.fillColor colText, SvgBuild.fontFamily "sans-serif",
                       SvgBuild.fontSize 11.0, SvgBuild.anchorMiddle]
          {x = p2X + p2W * 0.5, y = 362.0} "Hamming Weight w",
        SvgBuild.text [SvgBuild.fillColor colText, SvgBuild.fontFamily "sans-serif",
                       SvgBuild.fontSize 11.0, SvgBuild.anchorMiddle,
                       SvgBuild.rotateAround (~90.0, 452.0, p2Y + p2H * 0.5)]
          {x = 452.0, y = p2Y + p2H * 0.5} "Codeword Count A_w (log10)"
      ]
    in
      SvgBuild.doc {width = canvasW, height = canvasH} body
    end

  fun runExample (outOpt : string option) : unit =
    let
      val cBdg = CB.strict16MiB

      (* ================================================================== *)
      (* 1. Hermitian Function Field H_2: y^2 + y = x^3 over F_4 (q = 2)    *)
      (* ================================================================== *)
      val (f4, fldH2) = buildHermitianFunField (2, 2)
      val g2 = AFF.genus fldH2
      val () = need (AFF.degree fldH2 = 2 andalso g2 = 1
                     andalso AFF.isSeparable fldH2
                     andalso AFF.exactConstantDegree fldH2 = 1,
                     "H_2 function field invariants failed")

      val infPlaces2 = PL.infinitePlaces fldH2
      val () = need (List.length infPlaces2 = 1, "H_2 expected unique infinite place")
      val pInf2 = List.hd infPlaces2
      val () = need (PL.ramificationIndex pInf2 = 2 andalso PL.degree pInf2 = 1,
                     "H_2 P_oo ramification/degree mismatch")

      val allRat2 = PL.rationalPlaces fldH2
      val affPlaces2List = List.filter PL.isFinite allRat2
      val affPlaces2 = Vector.fromList affPlaces2List
      (* Hasse-Weil maximal curve bound: q^2 + 1 + 2*g*q = 4 + 1 + 4 = 9 = q^3 + 1 *)
      val () = need (List.length allRat2 = 9 andalso Vector.length affPlaces2 = 8,
                     "H_2 expected 9 total (8 affine) rational places")

      val gaps2 = RR.gapNumbers pInf2
      val () = need (gaps2 = [1], "H_2 gap numbers at P_oo <> [1]")

      (* Riemann-Roch spaces L(m * P_oo) and AG Goppa evaluation/differential codes *)
      val divInf2 = DV.fromPlace pInf2
      fun mkH2Code (m : int) : AC.t =
        let
          val gDiv = DV.scale (m, divInf2)
          val rr = RR.riemannRochSpace gDiv
          val () = need (#dim rr = (if m = 0 then 1 else m + 1 - g2),
                         "H_2 Riemann-Roch dim mismatch at m=" ^ Int.toString m)
          val () = need (RR.indexOfSpeciality gDiv = (if m = 0 then 1 else 0),
                         "H_2 indexOfSpeciality mismatch")
        in
          AC.evalCode {field = f4, places = affPlaces2, divisor = gDiv}
        end

      val h2m2 = mkH2Code 2
      val h2m3 = mkH2Code 3
      val h2m4 = mkH2Code 4
      val h2m5 = mkH2Code 5
      val h2m6 = mkH2Code 6
      val () = need (LC.equal (AC.toLinCode h2m4, AC.toLinCode (AC.hermitianCode (2, 4))),
                     "H_2 direct evalCode differs from AgCode.hermitianCode")
      val h2Tradeoff =
        List.map (fn (m, c) => (m, AC.dimension c, AC.designedMinimumDistance c))
          [(2, h2m2), (3, h2m3), (4, h2m4), (5, h2m5), (6, h2m6)]

      (* Differential code & Residue Theorem duality C_L(D, G)^perp = C_Omega(D, G) *)
      val diffH2m3 = AC.diffCode {field = f4, places = affPlaces2, divisor = DV.scale (3, divInf2)}
      val diffH2m4 = AC.diffCode {field = f4, places = affPlaces2, divisor = DV.scale (4, divInf2)}
      val lcH2m3 = AC.toLinCode h2m3
      val lcDiffH2m3 = AC.toLinCode diffH2m3
      val lcH2m4 = AC.toLinCode h2m4
      val lcDiffH2m4 = AC.toLinCode diffH2m4
      val () = need (LC.equal (LC.dual lcH2m3, lcDiffH2m3), "H_2(m=3) Residue duality failed")
      val () = need (LC.equal (LC.dual lcH2m4, lcDiffH2m4), "H_2(m=4) Residue duality failed")
      (* Self-dual [8, 4, 4] over F_4! *)
      val () = need (LC.isSelfDual lcH2m4 andalso LC.equal (lcH2m4, lcDiffH2m4),
                     "H_2(m=4) should be self-dual [8, 4, 4]")

      val dH2m3 = exactMinDist ("H2-m3", h2m3)
      val dH2m4 = exactMinDist ("H2-m4", h2m4)
      val () = need (dH2m3 = 5 andalso AC.designedMinimumDistance h2m3 = 5
                     andalso dH2m3 <= LC.singletonBound (8, 3),
                     "H_2(m=3) distance / Singleton check failed")
      val () = need (dH2m4 = 4 andalso AC.designedMinimumDistance h2m4 = 4
                     andalso dH2m4 <= LC.singletonBound (8, 4),
                     "H_2(m=4) distance / Singleton check failed")

      (* Exact weight enumerators & MacWilliams identity on H_2 *)
      val wdH2m3 = LC.weightDistribution cBdg lcH2m3
      val wdDiffH2m3 = LC.weightDistribution cBdg lcDiffH2m3
      val macH2m3 = LC.macWilliams {
        q = z 4, length = 8, card = LC.cardinality lcH2m3, weightDist = wdH2m3
      }
      val () = need (macH2m3 = wdDiffH2m3, "H_2(m=3) MacWilliams identity failed")

      val wdH2m4 = LC.weightDistribution cBdg lcH2m4
      val weH2m4 = LC.weightEnumerator cBdg lcH2m4
      val macH2m4 = LC.macWilliams {
        q = z 4, length = 8, card = LC.cardinality lcH2m4, weightDist = wdH2m4
      }
      val () = need (macH2m4 = wdH2m4 andalso IP.eval (weH2m4, z 1) = z 256,
                     "H_2(m=4) self-dual MacWilliams identity failed")

      (* ================================================================== *)
      (* 2. Hermitian Function Field H_3: y^3 + y = x^4 over F_9 (q = 3)    *)
      (* ================================================================== *)
      val (f9, fldH3) = buildHermitianFunField (3, 3)
      val g3 = AFF.genus fldH3
      val () = need (AFF.degree fldH3 = 3 andalso g3 = 3
                     andalso AFF.isSeparable fldH3
                     andalso AFF.exactConstantDegree fldH3 = 1,
                     "H_3 function field invariants failed")

      val infPlaces3 = PL.infinitePlaces fldH3
      val () = need (List.length infPlaces3 = 1, "H_3 expected unique infinite place")
      val pInf3 = List.hd infPlaces3
      val () = need (PL.ramificationIndex pInf3 = 3 andalso PL.degree pInf3 = 1,
                     "H_3 P_oo ramification/degree mismatch")

      val allRat3 = PL.rationalPlaces fldH3
      val affPlaces3 = Vector.fromList (List.filter PL.isFinite allRat3)
      (* Hasse-Weil maximal curve bound: 9 + 1 + 2*3*3 = 28 = 3^3 + 1 *)
      val () = need (List.length allRat3 = 28 andalso Vector.length affPlaces3 = 27,
                     "H_3 expected 28 total (27 affine) rational places")

      (* Weierstrass semigroup <3, 4> has gaps [1, 2, 5] and weight 2 *)
      val gaps3 = RR.gapNumbers pInf3
      val wWeight3 = RR.weierstrassWeight pInf3
      val () = need (gaps3 = [1, 2, 5] andalso wWeight3 = 2 andalso RR.isWeierstrassPlace pInf3,
                     "H_3 Weierstrass gap numbers at P_oo failed")

      val divInf3 = DV.fromPlace pInf3
      (* Verify Hess Riemann-Roch dimension directly at m = 6 *)
      val rrH3m6 = RR.riemannRochSpace (DV.scale (6, divInf3))
      val () = need (#dim rrH3m6 = 4 andalso RR.indexOfSpeciality (DV.scale (6, divInf3)) = 0,
                     "H_3 Riemann-Roch dim mismatch at m=6")

      fun mkH3Code (m : int) : AC.t =
        let
          val gDiv = DV.scale (m, divInf3)
          val ev = AC.evalCode {field = f9, places = affPlaces3, divisor = gDiv}
          val () = need (AC.dimension ev = m + 1 - g3,
                         "H_3 evalCode dim <> m + 1 - g at m=" ^ Int.toString m)
        in
          ev
        end

      val h3m6 = mkH3Code 6
      val h3m9 = mkH3Code 9
      val h3m12 = mkH3Code 12
      val h3m19 = mkH3Code 19
      val h3Tradeoff =
        List.map (fn (m, c) => (m, AC.dimension c, AC.designedMinimumDistance c))
          [(6, h3m6), (9, h3m9), (12, h3m12), (19, h3m19)]

      (* Exact Residue duality & Hermitian duality theorem: C_Omega(12) = C_L(19) *)
      val diffH3m12 = AC.diffCode {field = f9, places = affPlaces3, divisor = DV.scale (12, divInf3)}
      val lcH3m6 = AC.toLinCode h3m6
      val lcDualH3m6 = LC.dual lcH3m6
      val lcH3m12 = AC.toLinCode h3m12
      val lcDiffH3m12 = AC.toLinCode diffH3m12
      val () = need (LC.equal (LC.dual lcH3m12, lcDiffH3m12)
                     andalso LC.equal (lcDiffH3m12, AC.toLinCode h3m19),
                     "H_3(m=12) Residue & Hermitian duality failed")

      (* Exact minimum distance, Singleton bound, weight enumerator, & MacWilliams on [27, 4, 21] *)
      val dH3m6 = exactMinDist ("H3-m6", h3m6)
      val dStarH3m6 = AC.designedMinimumDistance h3m6
      val singH3m6 = LC.singletonBound (27, 4)
      val () = need (dH3m6 = 21 andalso dStarH3m6 = 21
                     andalso dStarH3m6 <= dH3m6 andalso dH3m6 <= singH3m6,
                     "H_3(m=6) [27,4,21] distance/Singleton check failed")
      val () = need (LC.rate lcH3m6 = R.make (z 4, z 27), "H_3(m=6) exact rational rate mismatch")

      val wdH3m6 = LC.weightDistribution cBdg lcH3m6
      val weH3m6 = LC.weightEnumerator cBdg lcH3m6
      val () = need (IP.eval (weH3m6, z 1) = z 6561, "H_3(m=6) weight enumerator sum <> 9^4")
      val wdDualH3m6 = LC.macWilliams {
        q = z 9, length = 27, card = LC.cardinality lcH3m6, weightDist = wdH3m6
      }
      val wdBackH3m6 = LC.macWilliams {
        q = z 9, length = 27, card = LC.cardinality lcDualH3m6, weightDist = wdDualH3m6
      }
      val () = need (wdBackH3m6 = wdH3m6, "H_3(m=6) MacWilliams involution failed")
      val dualMinWtH3m6 =
        case List.find (fn (w, _) => w > 0) wdDualH3m6 of
          SOME (w, _) => w
        | NONE => 0
      val () = need (dualMinWtH3m6 >= 6 - 2 * g3 + 2,
                     "dual min weight below Goppa differential designed distance")

      (* ================================================================== *)
      (* 3. Skorobogatov-Vladut Algebraic Error-Locator Decoding            *)
      (* ================================================================== *)
      val rng0 = Random.fromSeed (Word64.fromInt 20261230)
      fun testDecodeWeights (label : string, c : AC.t, weights : int list, gStart : Random.gen)
          : int * Random.gen =
        List.foldl (fn (w, (cnt, gCur)) =>
          let
            val (cw, g1) = randCodeword (c, gCur)
            val (recv, pos, g2) = injectErrors (c, cw, w, g1)
            val () = verifyDecode (label ^ "-w" ^ Int.toString w, c, cw, recv, pos)
          in
            (cnt + 1, g2)
          end) (0, gStart) weights

      val (nDec1, rng1) = testDecodeWeights ("H2-m3", h2m3, [0, 1], rng0)
      val (nDec2, rng2) = testDecodeWeights ("H2-m4", h2m4, [1], rng1)
      val (nDec3, rng3) = testDecodeWeights ("H3-m6", h3m6, [0, 4, 8], rng2)
      val (nDec4, rng4) = testDecodeWeights ("H3-m9", h3m9, [3, 7], rng3)
      val (nDec5, rng5) = testDecodeWeights ("H3-m12", h3m12, [2, 5], rng4)
      val (nDec6, _)    = testDecodeWeights ("H3-diff12", diffH3m12, [2], rng5)
      val totalDecodes = nDec1 + nDec2 + nDec3 + nDec4 + nDec5 + nDec6

      (* ================================================================== *)
      (* 4. Validated SVG 2 Figure, JSON Report, and Markdown Summary       *)
      (* ================================================================== *)
      val svgDoc = buildSvgFigure (h2Tradeoff, h3Tradeoff, wdH3m6)
      val svgDiags = SvgValidate.validate Svg.Svg2 svgDoc
      val () = need (SvgValidate.isValid Svg.Svg2 svgDoc andalso List.null svgDiags,
                     "SVG 2 validation failed")
      val svgText = Svg.toString svgDoc
      val reparsedSvg = Svg.parse svgText
      val () = need (SvgValidate.isValid Svg.Svg2 reparsedSvg, "reparsed SVG 2 invalid")

      val reportJson = Json.Object [
        ("example", Json.String "ag_goppa_code"),
        ("functionFields", Json.Array [
          Json.Object [
            ("name", Json.String "Hermitian H_2: y^2 + y = x^3 over F_4"),
            ("q", Json.int 2),
            ("fieldOrder", Json.int 4),
            ("genus", Json.int g2),
            ("rationalPlaces", Json.int (List.length allRat2)),
            ("affinePlaces", Json.int (Vector.length affPlaces2)),
            ("gapNumbersAtInf", Json.Array (List.map Json.int gaps2))
          ],
          Json.Object [
            ("name", Json.String "Hermitian H_3: y^3 + y = x^4 over F_9"),
            ("q", Json.int 3),
            ("fieldOrder", Json.int 9),
            ("genus", Json.int g3),
            ("rationalPlaces", Json.int (List.length allRat3)),
            ("affinePlaces", Json.int (Vector.length affPlaces3)),
            ("gapNumbersAtInf", Json.Array (List.map Json.int gaps3)),
            ("weierstrassWeightAtInf", Json.int wWeight3)
          ]
        ]),
        ("codes", Json.Array [
          Json.Object [
            ("name", Json.String "H_2 C_L(D, 3 P_oo)"),
            ("n", Json.int 8), ("k", Json.int 3),
            ("dStar", Json.int (AC.designedMinimumDistance h2m3)),
            ("exactDistance", Json.int dH2m3),
            ("singletonBound", Json.int (LC.singletonBound (8, 3))),
            ("macWilliamsVerified", Json.Bool true),
            ("weightDistribution", weightDistJson wdH2m3)
          ],
          Json.Object [
            ("name", Json.String "H_2 C_L(D, 4 P_oo) (self-dual)"),
            ("n", Json.int 8), ("k", Json.int 4),
            ("dStar", Json.int (AC.designedMinimumDistance h2m4)),
            ("exactDistance", Json.int dH2m4),
            ("selfDual", Json.Bool true),
            ("weightDistribution", weightDistJson wdH2m4)
          ],
          Json.Object [
            ("name", Json.String "H_3 C_L(D, 6 P_oo)"),
            ("n", Json.int 27), ("k", Json.int 4),
            ("rate", Json.String (R.toString (LC.rate lcH3m6))),
            ("dStar", Json.int dStarH3m6),
            ("exactDistance", Json.int dH3m6),
            ("singletonBound", Json.int singH3m6),
            ("decodingRadius", Json.int (AC.decodingRadius h3m6)),
            ("dualMinWeight", Json.int dualMinWtH3m6),
            ("weightDistribution", weightDistJson wdH3m6)
          ],
          Json.Object [
            ("name", Json.String "H_3 C_L(D, 12 P_oo)"),
            ("n", Json.int 27), ("k", Json.int 10),
            ("dStar", Json.int (AC.designedMinimumDistance h3m12)),
            ("decodingRadius", Json.int (AC.decodingRadius h3m12)),
            ("dualCodeEqualsM19", Json.Bool true)
          ]
        ]),
        ("decodingTrialsVerified", Json.int totalDecodes)
      ]
      val jsonText = Json.encodeIndented 2 reportJson ^ "\n"
      val _ = Json.decode jsonText

      val mdText = String.concat [
        "# Hermitian Algebraic Function Fields & AG Goppa Codes\n\n",
        "## 1. Hermitian Function Fields (`AlgFunField`, `Places`, `RiemannRoch`)\n",
        "- `H_2` (`y^2 + y = x^3 / F_4`): genus g=", Int.toString g2,
        ", rational places=9 (8 affine + 1 infinite, Hasse-Weil maximal), gaps=", fmtIntList gaps2, "\n",
        "- `H_3` (`y^3 + y = x^4 / F_9`): genus g=", Int.toString g3,
        ", rational places=28 (27 affine + 1 infinite, Hasse-Weil maximal), gaps=", fmtIntList gaps3,
        " (Weierstrass weight=", Int.toString wWeight3, ")\n\n",
        "## 2. AG Evaluation & Differential Codes (`AgCode`, `LinCode`)\n",
        "- `H_2(m=3)`: `[8, 3, 5]` over `F_4`, d*=5, Singleton<=6, Residue & MacWilliams dual verified\n",
        "- `H_2(m=4)`: `[8, 4, 4]` over `F_4`, self-dual (`C_L = C_Omega`), W(x) = ", fmtWeightDist wdH2m4, "\n",
        "- `H_3(m=6)`: `[27, 4, 21]` over `F_9`, rate=", R.toString (LC.rate lcH3m6),
        ", d*=21, Singleton<=24, t=8, dual min wt=", Int.toString dualMinWtH3m6, "\n",
        "  - Weight enumerator: `", fmtWeightDist wdH3m6, "`\n",
        "- `H_3(m=9)`: `[27, 7, d*=18]` over `F_9`, t=7\n",
        "- `H_3(m=12)`: `[27, 10, d*=15]` over `F_9`, t=5; dual `C_Omega(12) = C_L(19)` (`[27, 17, d*=8, t=2]`)\n\n",
        "## 3. Skorobogatov-Vladut Error-Locator Decoding\n",
        "- Verified ", Int.toString totalDecodes,
        " randomized multi-error decoding trials (up to 8 simultaneous errors on `[27, 4, 21]`),\n",
        "  confirming exact codeword recovery, exact error positions, and vanishing error-locator functions.\n"
      ]

      val (svgSz, jsonSz, mdSz) =
        withOutputDir (outOpt, fn dir =>
          let
            val pSvg = OS.Path.concat (dir, "ag_goppa_code.svg")
            val pJson = OS.Path.concat (dir, "ag_goppa_code.json")
            val pMd = OS.Path.concat (dir, "ag_goppa_code.md")
            val () = writeText (pSvg, svgText)
            val () = writeText (pJson, jsonText)
            val () = writeText (pMd, mdText)
            val s1 = Position.toInt (OS.FileSys.fileSize pSvg)
            val s2 = Position.toInt (OS.FileSys.fileSize pJson)
            val s3 = Position.toInt (OS.FileSys.fileSize pMd)
            val () = need (s1 = String.size svgText
                           andalso s2 = String.size jsonText
                           andalso s3 = String.size mdText,
                           "output artifact size mismatch")
          in
            (s1, s2, s3)
          end)
    in
      print "=== Hermitian Function Fields, AG Goppa Codes & Algebraic Decoding ===\n";
      print ("  H_2 (y^2+y=x^3 / F_4): g=" ^ Int.toString g2
             ^ ", places=8 affine + 1 inf (Hasse-Weil max=9), gaps=" ^ fmtIntList gaps2 ^ "\n");
      print ("    C_L(D, 3 P_oo): [8, 3, " ^ Int.toString dH2m3 ^ "] d*=5 Singleton="
             ^ Int.toString (LC.singletonBound (8, 3)) ^ " MacWilliams=OK\n");
      print ("    C_L(D, 4 P_oo): [8, 4, " ^ Int.toString dH2m4
             ^ "] self-dual=true W(x)=" ^ fmtWeightDist wdH2m4 ^ "\n");
      print ("  H_3 (y^3+y=x^4 / F_9): g=" ^ Int.toString g3
             ^ ", places=27 affine + 1 inf (Hasse-Weil max=28), gaps=" ^ fmtIntList gaps3
             ^ " (wt=" ^ Int.toString wWeight3 ^ ")\n");
      print ("    C_L(D, 6 P_oo):  [27, 4, " ^ Int.toString dH3m6 ^ "] rate="
             ^ R.toString (LC.rate lcH3m6) ^ " d*=" ^ Int.toString dStarH3m6
             ^ " Singleton=" ^ Int.toString singH3m6
             ^ " t=" ^ Int.toString (AC.decodingRadius h3m6)
             ^ " dualMinWt=" ^ Int.toString dualMinWtH3m6 ^ "\n");
      print ("    W_{[27,4,21]}(x) = " ^ fmtWeightDist wdH3m6 ^ "\n");
      print ("    C_L(D, 9 P_oo):  [27, 7, d*=18] t=" ^ Int.toString (AC.decodingRadius h3m9)
             ^ "; C_L(D, 12 P_oo): [27, 10, d*=15] t=" ^ Int.toString (AC.decodingRadius h3m12)
             ^ " (C_Omega(12)=C_L(19))\n");
      print ("  Skorobogatov-Vladut decoding: " ^ Int.toString totalDecodes
             ^ " trials verified (0..8 errors, locator vanishes at all error places)\n");
      print ("  artifacts: svg2=" ^ Int.toString svgSz ^ "B(diags=0)"
             ^ " json=" ^ Int.toString jsonSz ^ "B"
             ^ " md=" ^ Int.toString mdSz ^ "B\n");
      case outOpt of
        NONE => ()
      | SOME dir =>
          print ("  saved: " ^ dir ^ " (ag_goppa_code.{svg,json,md})\n")
    end

  fun main () : unit =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: ag_goppa_code [--out DIR]\n"
    | Run outOpt => runExample outOpt
end

val () = AgGoppaCodeExample.main ()
