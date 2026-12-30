(* Standalone Rune-only example: Finite-Group Invariant Rings, Quotient
   Varieties, & Minimal Free Resolutions:
     - Non-modular reflection & permutation invariant rings over Q[x, y, z]
       and Q[x, y] (S_3, A_3 = C_3, D_4, C_4) plus non-modular Veronese
       cyclic group mu_3 = <diag(2, 2)> over F_7[u, v] (Brauer-lifted Molien):
       Molien series, Reynolds operator, primary & secondary invariants
       (Hironaka decomposition), fundamental invariants, & syzygy relations
     - Modular invariant theory over F_2: Cohen-Macaulay C_2 swap and Bertin's
       classic 1967 non-Cohen-Macaulay C_4 action on F_2[x, y, z, w]
     - Quotient varieties in lib/math/scheme (Scheme): affine & projective
       models of A^3/C_3, A^2/C_4 (isolated quotient singularity), and
       Proj(F_7[u, v]^{mu_3}) = twisted cubic in P^3, certifying dimension,
       degree, arithmetic genus, smoothness, and singular subscheme
     - Minimal graded free resolutions, exactness verification, Betti tables,
       projective dimension, Auslander-Buchsbaum depth, and regularity in
       lib/math/commalg (PModule), contrasting CM vs non-CM graded rings
     - Validated SVG 2 2-panel Hilbert-Molien & Betti-table figure + JSON +
       Markdown report export.
   Supports optional --out DIR (or --out=DIR) and -h/--help. *)
structure InvariantSchemeExample =
struct
  structure R = Rational
  structure Z = IntInf
  structure RC = RingCtx
  structure FF = FiniteField
  structure MP = MPoly
  structure GC = GroebnerCtx
  structure PC = PolyCtx
  structure RF = RatFunc
  structure IP = IntPoly
  structure RP = RatPoly
  structure IR = InvarRing
  structure PM = PModule
  structure SC = Scheme

  fun z (n : int) : Z.int = Z.fromInt n
  fun qi (n : int) : R.t = R.fromInt n
  fun mkM (es : int list) : MP.mono = Vector.fromList es
  fun mkSpec (vs : string list) : MP.ring_spec = {vars = Vector.fromList vs}

  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("invariant_scheme failed: " ^ msg)

  fun unwrap (label : string, d : ('a, 'p) MathError.decision) : 'a =
    case d of
      MathError.Decided v => v
    | MathError.Undetermined {reason, ...} =>
        raise Fail ("invariant_scheme undetermined in " ^ label ^ ": " ^ reason)

  fun sortInts (xs : int list) : int list =
    let
      fun ins (x, []) = [x]
        | ins (x, y :: ys) = if x <= y then x :: y :: ys else y :: ins (x, ys)
    in
      List.foldl ins [] xs
    end

  fun degsOf (ps : 'a MP.mpoly list) : int list =
    sortInts (List.map MP.totalDegree ps)

  fun fmtIntList (xs : int list) : string =
    "[" ^ String.concatWith ", " (List.map Int.toString xs) ^ "]"

  fun matQ (rows : int list list) : R.t MatCtx.mat =
    Vector.fromList (List.map (fn row => Vector.fromList (List.map qi row)) rows)

  fun matField (fctx : 'a RC.field_ctx) (rows : int list list) : 'a MatCtx.mat =
    let val rCtx = #ring fctx in
      Vector.fromList (List.map (fn row =>
        Vector.fromList (List.map (fn k => #fromInt rCtx (z k)) row)) rows)
    end

  fun mpQ (sp : MP.ring_spec, terms : (int * int list) list) : R.t MP.mpoly =
    MP.fromTerms (#ring RC.ratFieldCtx) (sp, List.map (fn (c, es) => (qi c, mkM es)) terms)

  fun ratPolyInts (cs : int list) : R.t PC.poly =
    PC.normalize (#ring RC.ratFieldCtx) (Vector.fromList (List.map qi cs))

  fun equalRatPoly (a : R.t PC.poly, b : R.t PC.poly) : bool =
    let
      val na = Vector.length a
      val nb = Vector.length b
      fun go i = i >= na orelse (Vector.sub (a, i) = Vector.sub (b, i) andalso go (i + 1))
    in
      na = nb andalso go 0
    end

  fun equalRatFunc (actual : R.t RF.rfrac, numCs : int list, denCs : int list) : bool =
    let
      val expect = RF.make RC.ratFieldCtx (ratPolyInts numCs, ratPolyInts denCs)
    in
      equalRatPoly (RF.numerator actual, RF.numerator expect)
      andalso equalRatPoly (RF.denominator actual, RF.denominator expect)
    end

  fun fmtRatPoly (varName : string, p : R.t PC.poly) : string =
    let
      val n = Vector.length p
      fun collect (i, acc) =
        if i >= n then acc
        else
          let val c = Vector.sub (p, i) in
            if R.isZero c then collect (i + 1, acc)
            else
              let
                val neg = R.sign c < 0
                val ac = R.abs c
                val mag =
                  if i = 0 then R.toString ac
                  else
                    let
                      val vpart = if i = 1 then varName else varName ^ "^" ^ Int.toString i
                    in
                      if ac = R.one then vpart else R.toString ac ^ "*" ^ vpart
                    end
              in
                collect (i + 1, (neg, mag) :: acc)
              end
          end
      val terms = List.rev (collect (0, []))
      fun join ([], _) = "0"
        | join ((neg, mag) :: rest, true) =
            (if neg then "-" else "") ^ mag ^ joinRest rest
        | join (ts, false) = joinRest ts
      and joinRest [] = ""
        | joinRest ((neg, mag) :: rest) =
            (if neg then " - " else " + ") ^ mag ^ joinRest rest
    in
      join (terms, true)
    end

  fun fmtRatFunc (rf : R.t RF.rfrac) : string =
    let
      val num = RF.numerator rf
      val den = RF.denominator rf
      val flip = Vector.length den > 0 andalso R.sign (Vector.sub (den, 0)) < 0
      fun negP p = Vector.map R.~ p
      val (nOut, dOut) = if flip then (negP num, negP den) else (num, den)
    in
      "(" ^ fmtRatPoly ("t", nOut) ^ ") / (" ^ fmtRatPoly ("t", dOut) ^ ")"
    end

  (* Exact power series expansion of Molien series N(t)/D(t) up to degree maxDeg. *)
  fun molienSeriesCoeffs (rf : R.t RF.rfrac, maxDeg : int) : int list =
    let
      val num = RF.numerator rf
      val den = RF.denominator rf
      val d0 = if Vector.length den > 0 then Vector.sub (den, 0) else R.zero
      val () = need (not (R.isZero d0), "Molien denominator has zero constant term")
      val arr = Array.array (maxDeg + 1, R.zero)
      fun coeffOf (p, k) =
        if k < Vector.length p then Vector.sub (p, k) else R.zero
      fun step k =
        if k > maxDeg then ()
        else
          let
            fun sumPrev (j, acc) =
              if j > k then acc
              else
                let val dj = coeffOf (den, j) in
                  if R.isZero dj then sumPrev (j + 1, acc)
                  else sumPrev (j + 1, R.+ (acc, R.* (dj, Array.sub (arr, k - j))))
                end
            val rhs = R.- (coeffOf (num, k), sumPrev (1, R.zero))
            val ck = R./ (rhs, d0)
            val () = need (R.isInt ck, "non-integer Molien Taylor coefficient")
          in
            Array.update (arr, k, ck);
            step (k + 1)
          end
      val () = step 0
    in
      List.tabulate (maxDeg + 1, fn i => Z.toInt (R.num (Array.sub (arr, i))))
    end

  (* Evaluate a syzygy relation rel(y_1, ..., y_m) at y_j = invs_j in ambient ring. *)
  fun evalRelAtInvars (rCtx : 'a RC.ring_ctx, sp : MP.ring_spec,
                       rel : 'a MP.mpoly, invs : 'a MP.mpoly list) : 'a MP.mpoly =
    let
      val invVec = Vector.fromList invs
      val m = Vector.length invVec
      val oneP = MP.const rCtx (sp, #one rCtx)
      fun evalTerm (c, mo) =
        let
          fun mulVars (j, acc) =
            if j >= m then acc
            else
              let val e = Vector.sub (mo, j) in
                if e = 0 then mulVars (j + 1, acc)
                else mulVars (j + 1, MP.mul rCtx (acc, MP.pow rCtx (Vector.sub (invVec, j), e)))
              end
        in
          MP.scale rCtx (c, mulVars (0, oneP))
        end
    in
      List.foldl (fn (term, acc) => MP.add rCtx (acc, evalTerm term))
        (MP.zero sp) (MP.toTerms rel)
    end

  (* Independently certify that primaries form a zero-dimensional HSOP via F4 + HilbertGb. *)
  fun isZeroDimHsop (bdg : IR.budget, fctx : 'a RC.field_ctx, sp : MP.ring_spec,
                     ps : 'a MP.mpoly list) : bool =
    let
      val rCtx = #ring fctx
      val n = Vector.length (#vars sp)
      val ring : GC.ring = {spec = sp, order = GC.GrevLex}
      val gs = List.map (fn p => GC.fromMPoly rCtx (ring, p)) ps
    in
      case F4.groebner bdg F4.defaultOptions fctx (ring, gs) of
        MathError.Undetermined _ => false
      | MathError.Decided {basis, ...} =>
          let
            val lms = List.mapPartial GC.leadMono basis
            val hs = HilbertGb.monomialHilbertSeries (n, lms)
          in
            not (IP.isZero (#numerator hs)) andalso #denominatorExp hs = 0
          end
    end

  fun bettiRowsToLists (bt : PM.betti_table) : int list list =
    Vector.foldr (fn (row, acc) => Vector.foldr (op ::) [] row :: acc) [] (#entries bt)

  fun fmtBettiTable (bt : PM.betti_table) : string =
    let
      val rows = bettiRowsToLists bt
    in
      "[" ^ String.concatWith "; " (List.map fmtIntList rows) ^ "]"
    end

  fun intListJson (xs : int list) : Json.value =
    Json.Array (List.map Json.int xs)

  fun bettiJson (bt : PM.betti_table) : Json.value =
    Json.Object [
      ("minShift", Json.int (#minShift bt)),
      ("maxShift", Json.int (#maxShift bt)),
      ("maxHomDeg", Json.int (#maxHomDeg bt)),
      ("entries", Json.Array (List.map intListJson (bettiRowsToLists bt)))
    ]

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

  (* Build a validated 2-panel SVG 2 visualization:
       Left panel:  Homogeneous Molien-Hilbert dimension growth dim K[x]^G_d (d = 0..6)
       Right panel: Graded Betti table heatmaps (CM Veronese quotient vs non-CM Macaulay quartic) *)
  fun buildSvgFigure (s3Dims : int list, c3Dims : int list,
                      d4Dims : int list, c4Dims : int list,
                      btVeronese : PM.betti_table,
                      btMacaulay : PM.betti_table) : Svg.document =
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
      val colPurple = Vector.sub (ColorPalette.okabeIto, 6)

      (* Left panel geometry *)
      val p1X = 64.0
      val p1Y = 74.0
      val p1W = 340.0
      val p1H = 248.0
      val maxDeg = 6.0
      val maxDim = 12.0
      fun mapL (d : int, v : int) : Geom2d.point =
        Geom2d.pt (p1X + (Real.fromInt d / maxDeg) * p1W,
                   p1Y + p1H - (Real.fromInt v / maxDim) * p1H)

      fun mkSeries (seriesId : string, col : Color.t, dashOpt : real list option, vals : int list) =
        let
          val pts = List.tabulate (List.length vals, fn i => mapL (i, List.nth (vals, i)))
          val lineMods =
            [SvgBuild.noFill, SvgBuild.strokeColor col, SvgBuild.strokeWidth 2.2,
             SvgBuild.linecap SvgStyle.RoundCap, SvgBuild.linejoin SvgStyle.RoundJoin]
            @ (case dashOpt of NONE => [] | SOME ds => [SvgBuild.dash ds])
          val dots =
            List.map (fn pt =>
              SvgBuild.circle
                [SvgBuild.fillColor col, SvgBuild.strokeColor Color.white, SvgBuild.strokeWidth 1.2]
                {cx = #x pt, cy = #y pt, r = 3.6}) pts
        in
          SvgBuild.g [SvgBuild.id seriesId] (SvgBuild.polyline lineMods pts :: dots)
        end

      val yTicksL = [0, 2, 4, 6, 8, 10, 12]
      val gridL =
        List.map (fn yv =>
          let val py = p1Y + p1H - (Real.fromInt yv / maxDim) * p1H in
            SvgBuild.g [] [
              SvgBuild.line [SvgBuild.strokeColor colGrid, SvgBuild.strokeWidth 1.0,
                             SvgBuild.dash [3.0, 3.0]]
                {x1 = p1X, y1 = py, x2 = p1X + p1W, y2 = py},
              SvgBuild.text [SvgBuild.fillColor colMuted, SvgBuild.fontFamily "sans-serif",
                             SvgBuild.fontSize 10.0, SvgBuild.anchorEnd, SvgBuild.baselineMiddle]
                {x = p1X - 8.0, y = py} (Int.toString yv)
            ]
          end) yTicksL

      val xTicksL = List.tabulate (7, fn d =>
        let val px = p1X + (Real.fromInt d / maxDeg) * p1W in
          SvgBuild.g [] [
            SvgBuild.line [SvgBuild.strokeColor colAxis, SvgBuild.strokeWidth 1.0]
              {x1 = px, y1 = p1Y + p1H, x2 = px, y2 = p1Y + p1H + 4.0},
            SvgBuild.text [SvgBuild.fillColor colMuted, SvgBuild.fontFamily "sans-serif",
                           SvgBuild.fontSize 10.0, SvgBuild.anchorMiddle]
              {x = px, y = p1Y + p1H + 17.0} (Int.toString d)
          ]
        end)

      fun legendItem (idx : int, col : Color.t, label : string) =
        let
          val lx = p1X + 12.0 + Real.fromInt (idx mod 2) * 155.0
          val ly = p1Y + 14.0 + Real.fromInt (idx div 2) * 16.0
        in
          SvgBuild.g [] [
            SvgBuild.line [SvgBuild.strokeColor col, SvgBuild.strokeWidth 2.5]
              {x1 = lx, y1 = ly, x2 = lx + 18.0, y2 = ly},
            SvgBuild.text [SvgBuild.fillColor colText, SvgBuild.fontFamily "sans-serif",
                           SvgBuild.fontSize 10.0, SvgBuild.baselineMiddle]
              {x = lx + 24.0, y = ly} label
          ]
        end

      (* Right panel: Betti table heatmap cards *)
      fun bettiGrid (originX : real, originY : real, heading : string, subtitle : string,
                     accent : Color.t, bt : PM.betti_table) =
        let
          val rows = bettiRowsToLists bt
          val nCols = if List.null rows then 0 else List.length (List.hd rows)
          val cellW = 54.0
          val cellH = 26.0
          val headerNodes =
            [SvgBuild.text [SvgBuild.fillColor colText, SvgBuild.fontFamily "sans-serif",
                            SvgBuild.fontSize 11.5, SvgBuild.fontWeight "bold"]
               {x = originX, y = originY} heading,
             SvgBuild.text [SvgBuild.fillColor colMuted, SvgBuild.fontFamily "sans-serif",
                            SvgBuild.fontSize 9.5]
               {x = originX, y = originY + 14.0} subtitle]
          val colHdrs =
            List.tabulate (nCols, fn c =>
              SvgBuild.text [SvgBuild.fillColor colMuted, SvgBuild.fontFamily "sans-serif",
                             SvgBuild.fontSize 9.5, SvgBuild.anchorMiddle]
                {x = originX + 38.0 + (Real.fromInt c + 0.5) * cellW, y = originY + 34.0}
                ("i=" ^ Int.toString c))
          fun buildRow (rIdx, row) =
            let
              val ry = originY + 40.0 + Real.fromInt rIdx * cellH
              val rowLbl =
                SvgBuild.text [SvgBuild.fillColor colMuted, SvgBuild.fontFamily "sans-serif",
                               SvgBuild.fontSize 9.5, SvgBuild.anchorEnd, SvgBuild.baselineMiddle]
                  {x = originX + 32.0, y = ry + cellH * 0.5}
                  ("j=" ^ Int.toString (#minShift bt + rIdx))
              val cells =
                List.tabulate (List.length row, fn c =>
                  let
                    val v = List.nth (row, c)
                    val cx = originX + 38.0 + Real.fromInt c * cellW
                    val fillC =
                      if v = 0 then Color.fromRgb8 (241, 245, 249)
                      else
                        let val t = Real.min (1.0, Real.fromInt v / 4.0) in
                          ColorPalette.mix ColorPalette.InterpOklch (0.25 + 0.65 * t) (Color.white, accent)
                        end
                    val txtC = if v = 0 then colMuted else Color.bestTextColor fillC
                    val txt = if v = 0 then "." else Int.toString v
                  in
                    SvgBuild.g [] [
                      SvgBuild.roundedRect [SvgBuild.fillColor fillC, SvgBuild.strokeColor colBorder,
                                            SvgBuild.strokeWidth 0.8]
                        {x = cx + 2.0, y = ry + 2.0, width = cellW - 4.0, height = cellH - 4.0,
                         rx = 4.0, ry = 4.0},
                      SvgBuild.text [SvgBuild.fillColor txtC, SvgBuild.fontFamily "sans-serif",
                                     SvgBuild.fontSize 11.0, SvgBuild.fontWeight "bold",
                                     SvgBuild.anchorMiddle, SvgBuild.baselineMiddle]
                        {x = cx + cellW * 0.5, y = ry + cellH * 0.5} txt
                    ]
                  end)
            in
              SvgBuild.g [] (rowLbl :: cells)
            end
          val rowNodes = List.tabulate (List.length rows, fn r => buildRow (r, List.nth (rows, r)))
        in
          SvgBuild.g [] (headerNodes @ colHdrs @ rowNodes)
        end

      val body = [
        SvgBuild.title "Finite-Group Invariant Rings, Quotient Schemes, and Graded Betti Tables",
        SvgBuild.desc "Molien-Hilbert homogeneous dimension growth and minimal free resolution Betti tables.",
        SvgBuild.rect [SvgBuild.fillColor colBg] {x = 0.0, y = 0.0, width = canvasW, height = canvasH},
        SvgBuild.text [SvgBuild.fillColor colText, SvgBuild.fontFamily "sans-serif",
                       SvgBuild.fontSize 15.0, SvgBuild.fontWeight "bold", SvgBuild.anchorMiddle]
          {x = canvasW * 0.5, y = 26.0}
          "Invariant Rings, Quotient Varieties & Minimal Free Resolutions",
        (* Left card *)
        SvgBuild.roundedRect [SvgBuild.fillColor colCard, SvgBuild.strokeColor colBorder,
                              SvgBuild.strokeWidth 1.0]
          {x = 18.0, y = 44.0, width = 408.0, height = 336.0, rx = 8.0, ry = 8.0},
        SvgBuild.text [SvgBuild.fillColor colText, SvgBuild.fontFamily "sans-serif",
                       SvgBuild.fontSize 12.0, SvgBuild.fontWeight "bold", SvgBuild.anchorMiddle]
          {x = 222.0, y = 62.0}
          "Molien-Hilbert Dimensions dim K[x]^G_d",
        SvgBuild.g [SvgBuild.id "molien-grid"] gridL,
        SvgBuild.g [SvgBuild.id "molien-xticks"] xTicksL,
        SvgBuild.line [SvgBuild.strokeColor colAxis, SvgBuild.strokeWidth 1.4]
          {x1 = p1X, y1 = p1Y + p1H, x2 = p1X + p1W, y2 = p1Y + p1H},
        SvgBuild.line [SvgBuild.strokeColor colAxis, SvgBuild.strokeWidth 1.4]
          {x1 = p1X, y1 = p1Y + p1H, x2 = p1X, y2 = p1Y},
        mkSeries ("series-c3", colBlue, NONE, c3Dims),
        mkSeries ("series-s3", colOrange, SOME [6.0, 3.0], s3Dims),
        mkSeries ("series-c4", colGreen, NONE, c4Dims),
        mkSeries ("series-d4", colPurple, SOME [3.0, 3.0], d4Dims),
        SvgBuild.g [SvgBuild.id "molien-legend"] [
          legendItem (0, colBlue, "C_3 / Q[x,y,z] (hypersurf)"),
          legendItem (1, colOrange, "S_3 / Q[x,y,z] (free)"),
          legendItem (2, colGreen, "C_4 / Q[x,y] (sing surf)"),
          legendItem (3, colPurple, "D_4 / Q[x,y] (free)")
        ],
        SvgBuild.text [SvgBuild.fillColor colText, SvgBuild.fontFamily "sans-serif",
                       SvgBuild.fontSize 11.0, SvgBuild.anchorMiddle]
          {x = p1X + p1W * 0.5, y = 362.0} "Homogeneous Degree d",
        SvgBuild.text [SvgBuild.fillColor colText, SvgBuild.fontFamily "sans-serif",
                       SvgBuild.fontSize 11.0, SvgBuild.anchorMiddle,
                       SvgBuild.rotateAround (~90.0, 34.0, p1Y + p1H * 0.5)]
          {x = 34.0, y = p1Y + p1H * 0.5} "Dimension dim_K (K[x]^G_d)",
        (* Right card *)
        SvgBuild.roundedRect [SvgBuild.fillColor colCard, SvgBuild.strokeColor colBorder,
                              SvgBuild.strokeWidth 1.0]
          {x = 440.0, y = 44.0, width = 402.0, height = 336.0, rx = 8.0, ry = 8.0},
        SvgBuild.text [SvgBuild.fillColor colText, SvgBuild.fontFamily "sans-serif",
                       SvgBuild.fontSize 12.0, SvgBuild.fontWeight "bold", SvgBuild.anchorMiddle]
          {x = 641.0, y = 62.0}
          "Minimal Free Resolution Betti Tables (PModule)",
        bettiGrid (462.0, 92.0,
                   "F_7[u,v]^{mu_3} Veronese Quotient (Twisted Cubic)",
                   "Cohen-Macaulay: pdim = 2, depth = 2 = dim, reg = 1",
                   colBlue, btVeronese),
        bettiGrid (462.0, 224.0,
                   "Macaulay Quartic Curve in P^3",
                   "Non-Cohen-Macaulay: pdim = 3, depth = 1 < dim = 2, reg = 2",
                   colOrange, btMacaulay)
      ]
    in
      SvgBuild.doc {width = canvasW, height = canvasH} body
    end

  fun runExample (outOpt : string option) : unit =
    let
      val cBdg : IR.budget = CommAlgBudget.strict16MiB
      val sBdg : SC.budget = SchemeBudget.strict16MiB
      val ratF = RC.ratFieldCtx
      val ratR = #ring ratF
      val sp3 = mkSpec ["x", "y", "z"]
      val sp2 = mkSpec ["x", "y"]

      (* ================================================================== *)
      (* 1. S_3 on Q[x, y, z]: Reflection Group -> Free Polynomial Ring     *)
      (* ================================================================== *)
      val s12 = Perm.fromCycles (3, [[1, 2]])
      val s123 = Perm.fromCycles (3, [[1, 2, 3]])
      val irS3 = IR.init (ratF, sp3, IR.PermGroup [s12, s123])
      val () = need (IR.groupOrderOpt cBdg irS3 = SOME (z 6), "S3 order <> 6")
      val () = need (not (IR.isModular cBdg irS3), "S3 should be non-modular")
      val molS3 = unwrap ("S3 Molien", IR.molienSeries cBdg irS3)
      val () = need (equalRatFunc (molS3, [1], [1, ~1, ~1, 0, 1, 1, ~1]), "S3 Molien mismatch")
      val s3Dims =
        List.tabulate (7, fn d =>
          let val bs = unwrap ("S3 deg", IR.invariantsOfDegree cBdg (irS3, d)) in
            need (List.all (fn p => IR.isInvariant (irS3, p)) bs, "S3 non-invariant basis elt");
            List.length bs
          end)
      val () = need (s3Dims = [1, 1, 2, 3, 4, 5, 7], "S3 Hilbert dims mismatch")
      val () = need (molienSeriesCoeffs (molS3, 6) = s3Dims, "S3 Molien expansion mismatch")

      val xPoly3 = mpQ (sp3, [(1, [1, 0, 0])])
      val reyX = unwrap ("S3 Reynolds", IR.reynoldsOperator cBdg (irS3, xPoly3))
      val () = need (IR.isInvariant (irS3, reyX), "S3 Reynolds(x) not invariant")

      val s3Prims = unwrap ("S3 primaries", IR.primaryInvariants cBdg irS3)
      val () = need (degsOf s3Prims = [1, 2, 3] andalso isZeroDimHsop (cBdg, ratF, sp3, s3Prims),
                     "S3 primaries HSOP check failed")
      val s3Hir = unwrap ("S3 secondaries", IR.secondaryInvariants cBdg (irS3, s3Prims))
      val () = need (degsOf (#secondary s3Hir) = [0]
                     andalso List.null (#irreducibleSecondary s3Hir)
                     andalso #isCohenMacaulay s3Hir,
                     "S3 Hironaka check failed")
      val s3Fund = unwrap ("S3 fundamental", IR.fundamentalInvariants cBdg irS3)
      val s3Alg = unwrap ("S3 algebraRelations", IR.algebraRelations cBdg (irS3, s3Fund))
      val () = need (degsOf s3Fund = [1, 2, 3] andalso List.null (#relations s3Alg),
                     "S3 should be a free polynomial ring with 0 syzygies")

      (* ================================================================== *)
      (* 2. C_3 = A_3 on Q[x, y, z]: Discriminant Hypersurface Quotient     *)
      (* ================================================================== *)
      val irC3 = IR.init (ratF, sp3, IR.PermGroup [s123])
      val () = need (IR.groupOrderOpt cBdg irC3 = SOME (z 3), "C3 order <> 3")
      val molC3 = unwrap ("C3 Molien", IR.molienSeries cBdg irC3)
      val () = need (equalRatFunc (molC3, [1, ~1, 1], [1, ~2, 1, ~1, 2, ~1]), "C3 Molien mismatch")
      val c3Dims =
        List.tabulate (7, fn d =>
          List.length (unwrap ("C3 deg", IR.invariantsOfDegree cBdg (irC3, d))))
      val () = need (c3Dims = [1, 1, 2, 4, 5, 7, 10], "C3 Hilbert dims mismatch")
      val () = need (molienSeriesCoeffs (molC3, 6) = c3Dims, "C3 Molien expansion mismatch")
      val c3Prims = unwrap ("C3 primaries", IR.primaryInvariants cBdg irC3)
      val () = need (degsOf c3Prims = [1, 2, 3] andalso isZeroDimHsop (cBdg, ratF, sp3, c3Prims),
                     "C3 primaries HSOP failed")
      val c3Hir = unwrap ("C3 secondaries", IR.secondaryInvariants cBdg (irC3, c3Prims))
      val () = need (degsOf (#secondary c3Hir) = [0, 3]
                     andalso degsOf (#irreducibleSecondary c3Hir) = [3]
                     andalso #isCohenMacaulay c3Hir,
                     "C3 Hironaka failed")
      val c3Fund = unwrap ("C3 fundamental", IR.fundamentalInvariants cBdg irC3)
      val () = need (degsOf c3Fund = [1, 2, 3, 3], "C3 fundamental degs <> [1,2,3,3]")
      val c3FundRel = unwrap ("C3 fund rels", IR.algebraRelations cBdg (irC3, c3Fund))
      val () = need (List.length (#relations c3FundRel) = 1
                     andalso MP.isZero (evalRelAtInvars (ratR, sp3, List.hd (#relations c3FundRel), c3Fund)),
                     "C3 fundamental syzygy verification failed")

      (* Explicit elementary + Vandermonde quotient hypersurface A^3 / C_3 in A^4 *)
      val e1 = mpQ (sp3, [(1, [1, 0, 0]), (1, [0, 1, 0]), (1, [0, 0, 1])])
      val e2 = mpQ (sp3, [(1, [1, 1, 0]), (1, [1, 0, 1]), (1, [0, 1, 1])])
      val e3 = mpQ (sp3, [(1, [1, 1, 1])])
      val delta = mpQ (sp3, [(1, [2, 0, 1]), (~1, [2, 1, 0]), (1, [1, 2, 0]),
                             (~1, [0, 2, 1]), (1, [0, 1, 2]), (~1, [1, 0, 2])])
      val c3StdRel = unwrap ("C3 std rels", IR.algebraRelations cBdg (irC3, [e1, e2, e3, delta]))
      val () = need (List.length (#relations c3StdRel) = 1, "C3 std syzygy count <> 1")
      val relC3 = List.hd (#relations c3StdRel)
      val () = need (MP.isZero (evalRelAtInvars (ratR, sp3, relC3, [e1, e2, e3, delta])),
                     "C3 Vandermonde syzygy does not vanish")

      val aff4 = SC.affineSpace (ratF, #vars (#spec c3StdRel))
      val quotC3 = SC.fromPolys (aff4, [relC3])
      val dimQuotC3 = unwrap ("quotC3 dim", SC.dimension sBdg quotC3)
      val () = need (dimQuotC3 = 3 andalso SC.isHypersurface sBdg quotC3,
                     "A^3/C_3 should be a 3-fold hypersurface in A^4")
      val ptOrigin4 = Vector.fromList [qi 0, qi 0, qi 0, qi 0]
      (* Orbit of (0, 1, 2): e1=3, e2=2, e3=0, delta = (0-1)(1-2)(2-0) = 2 *)
      val ptSmooth4 = Vector.fromList [qi 3, qi 2, qi 0, qi 2]
      val () = need (SC.isPointOn (quotC3, ptOrigin4) andalso SC.isPointOn (quotC3, ptSmooth4),
                     "expected test points on A^3/C_3")
      val () = need (SC.isSingularAt sBdg (quotC3, ptOrigin4)
                     andalso not (SC.isSingularAt sBdg (quotC3, ptSmooth4)),
                     "A^3/C_3 singularity test at origin vs smooth orbit failed")

      (* ================================================================== *)
      (* 3. D_4 & C_4 on Q[x, y]: Reflection vs Isolated Quotient Surface   *)
      (* ================================================================== *)
      val r4 = matQ [[0, 1], [~1, 0]]
      val ref2 = matQ [[1, 0], [0, ~1]]
      val r4Sq = MatCtx.mul ratR (r4, r4)
      val r4Pow4 = MatCtx.mul ratR (r4Sq, r4Sq)
      val () = need (Vector.sub (Vector.sub (r4Pow4, 0), 0) = R.one
                     andalso Vector.sub (Vector.sub (r4Pow4, 1), 1) = R.one,
                     "r4^4 <> I_2")

      val irD4 = IR.init (ratF, sp2, IR.MatrixGroup [r4, ref2])
      val () = need (IR.groupOrderOpt cBdg irD4 = SOME (z 8), "D4 order <> 8")
      val molD4 = unwrap ("D4 Molien", IR.molienSeries cBdg irD4)
      val () = need (equalRatFunc (molD4, [1], [1, 0, ~1, 0, ~1, 0, 1]), "D4 Molien mismatch")
      val d4Dims = molienSeriesCoeffs (molD4, 6)
      val d4Fund = unwrap ("D4 fundamental", IR.fundamentalInvariants cBdg irD4)
      val d4Alg = unwrap ("D4 relations", IR.algebraRelations cBdg (irD4, d4Fund))
      val () = need (degsOf d4Fund = [2, 4] andalso List.null (#relations d4Alg),
                     "D4 reflection group should have free invariants [2, 4]")

      val irC4 = IR.init (ratF, sp2, IR.MatrixGroup [r4])
      val () = need (IR.groupOrderOpt cBdg irC4 = SOME (z 4), "C4 order <> 4")
      val molC4 = unwrap ("C4 Molien", IR.molienSeries cBdg irC4)
      val () = need (equalRatFunc (molC4, [1, 0, 0, 0, 1], [1, 0, ~1, 0, ~1, 0, 1]), "C4 Molien mismatch")
      val c4Dims = molienSeriesCoeffs (molC4, 6)
      val c4Prims = unwrap ("C4 primaries", IR.primaryInvariants cBdg irC4)
      val c4Hir = unwrap ("C4 secondaries", IR.secondaryInvariants cBdg (irC4, c4Prims))
      val () = need (degsOf c4Prims = [2, 4]
                     andalso degsOf (#secondary c4Hir) = [0, 4]
                     andalso #isCohenMacaulay c4Hir,
                     "C4 Hironaka check failed")
      val c4Fund = unwrap ("C4 fundamental", IR.fundamentalInvariants cBdg irC4)
      val c4Alg = unwrap ("C4 relations", IR.algebraRelations cBdg (irC4, c4Fund))
      val () = need (degsOf c4Fund = [2, 4, 4] andalso List.length (#relations c4Alg) = 1,
                     "C4 fundamental invariants & syzygy check failed")
      val relC4 = List.hd (#relations c4Alg)
      val () = need (MP.isZero (evalRelAtInvars (ratR, sp2, relC4, c4Fund)),
                     "C4 syzygy does not vanish on fundamental invariants")

      (* Affine quotient surface S = A^2 / C_4 in A^3 and its isolated singular locus *)
      val aff3 = SC.affineSpace (ratF, #vars (#spec c4Alg))
      val quotC4 = SC.fromPolys (aff3, [relC4])
      val dimQuotC4 = unwrap ("quotC4 dim", SC.dimension sBdg quotC4)
      val () = need (dimQuotC4 = 2 andalso SC.isSurface sBdg quotC4
                     andalso SC.isHypersurface sBdg quotC4
                     andalso not (SC.isNonsingular sBdg quotC4),
                     "A^2/C_4 should be a singular affine surface")
      val singC4 = unwrap ("quotC4 singularSubscheme", SC.singularSubscheme sBdg quotC4)
      val dimSingC4 = unwrap ("singC4 dim", SC.dimension sBdg singC4)
      val ptOrigin3 = Vector.fromList [qi 0, qi 0, qi 0]
      val () = need (dimSingC4 = 0 andalso SC.isPointOn (singC4, ptOrigin3),
                     "A^2/C_4 singular locus should be isolated (dim 0) at origin")

      (* Projective closure of A^2 / C_4 in P^3 *)
      val projC4 = unwrap ("quotC4 projectiveClosure", SC.projectiveClosure sBdg quotC4)
      val dimProjC4 = unwrap ("projC4 dim", SC.dimension sBdg projC4)
      val degProjC4 = unwrap ("projC4 deg", SC.degree sBdg projC4)
      val () = need (dimProjC4 = 2 andalso degProjC4 = z 3,
                     "projective closure of A^2/C_4 should be a cubic surface in P^3")

      (* ================================================================== *)
      (* 4. Modular Invariants over F_2: CM C_2 & Non-CM Bertin (1967) C_4  *)
      (* ================================================================== *)
      val f2Ctx = #field RC.gf2FiniteFieldCtx
      val swapMat = matField f2Ctx [[0, 1], [1, 0]]
      val irC2Mod = IR.init (f2Ctx, sp2, IR.MatrixGroup [swapMat])
      val () = need (IR.isModular cBdg irC2Mod andalso IR.groupOrderOpt cBdg irC2Mod = SOME (z 2),
                     "C2/F2 modular metadata mismatch")
      val c2ModPrims = unwrap ("C2/F2 prims", IR.primaryInvariants cBdg irC2Mod)
      val c2ModHir = unwrap ("C2/F2 secs", IR.secondaryInvariants cBdg (irC2Mod, c2ModPrims))
      val () = need (degsOf c2ModPrims = [1, 2] andalso #isCohenMacaulay c2ModHir,
                     "C2/F2 should be Cohen-Macaulay with primaries [1, 2]")

      val sp4 = mkSpec ["x", "y", "z", "w"]
      val c4Perm = Perm.fromCycles (4, [[1, 2, 3, 4]])
      val irBertin = IR.init (f2Ctx, sp4, IR.PermGroup [c4Perm])
      val () = need (IR.isModular cBdg irBertin andalso IR.groupOrderOpt cBdg irBertin = SOME (z 4),
                     "Bertin C4/F2 modular metadata mismatch")
      val bertPrims = unwrap ("Bertin prims", IR.primaryInvariants cBdg irBertin)
      val bertHir = unwrap ("Bertin secs", IR.secondaryInvariants cBdg (irBertin, bertPrims))
      val () = need (degsOf bertPrims = [1, 2, 2, 4]
                     andalso isZeroDimHsop (cBdg, f2Ctx, sp4, bertPrims)
                     andalso degsOf (#secondary bertHir) = [0, 3, 3, 4, 5]
                     andalso degsOf (#irreducibleSecondary bertHir) = [3, 3, 4, 5]
                     andalso not (#isCohenMacaulay bertHir),
                     "Bertin C4/F2 non-Cohen-Macaulay certification failed")

      (* ================================================================== *)
      (* 5. Veronese Quotient F_7[u, v]^{mu_3} -> Projective Twisted Cubic  *)
      (*    & Minimal Graded Free Resolutions / Betti Tables (PModule)      *)
      (* ================================================================== *)
      val f7 = FF.init (z 7, 1)
      val f7Ctx = FF.fieldCtx f7
      val f7R = #ring f7Ctx
      val spUV = mkSpec ["u", "v"]
      (* 2 is a primitive 3rd root of unity in F_7 (2^3 = 8 = 1 mod 7, 7 does not divide 3) *)
      val mu3Mat = matField f7Ctx [[2, 0], [0, 2]]
      val irMu3 = IR.init (f7Ctx, spUV, IR.MatrixGroup [mu3Mat])
      val () = need (not (IR.isModular cBdg irMu3) andalso IR.groupOrderOpt cBdg irMu3 = SOME (z 3),
                     "mu_3/F_7 should be non-modular of order 3")
      val molMu3 = unwrap ("mu_3 Molien", IR.molienSeries cBdg irMu3)
      (* Molien series via Brauer lift: (1 + 2 t^3) / (1 - t^3)^2 *)
      val () = need (equalRatFunc (molMu3, [1, 0, 0, 2], [1, 0, 0, ~2, 0, 0, 1]),
                     "mu_3/F_7 Brauer-lifted Molien mismatch")
      val mu3Fund = unwrap ("mu_3 fundamental", IR.fundamentalInvariants cBdg irMu3)
      val () = need (degsOf mu3Fund = [3, 3, 3, 3], "mu_3 fundamental degs <> [3,3,3,3]")
      val mu3Alg = unwrap ("mu_3 relations", IR.algebraRelations cBdg (irMu3, mu3Fund))
      val mu3Rels = #relations mu3Alg
      val mu3RelSpec = #spec mu3Alg
      val () = need (List.length mu3Rels = 3
                     andalso List.all (fn r => MP.totalDegree r = 2) mu3Rels
                     andalso List.all (fn r => MP.isZero (evalRelAtInvars (f7R, spUV, r, mu3Fund))) mu3Rels,
                     "mu_3 Veronese syzygy ideal should be 3 quadrics")

      (* Projective quotient Proj(F_7[u, v]^{mu_3}) = smooth twisted cubic in P^3_{F_7} *)
      val p3F7 = SC.projectiveSpace (f7Ctx, #vars mu3RelSpec)
      val veroneseProj = SC.fromPolys (p3F7, mu3Rels)
      val dimVer = unwrap ("veronese dim", SC.dimension sBdg veroneseProj)
      val degVer = unwrap ("veronese deg", SC.degree sBdg veroneseProj)
      val paVer = unwrap ("veronese pa", SC.arithmeticGenus sBdg veroneseProj)
      val hpVer = unwrap ("veronese hilbPoly", SC.hilbertPolynomial sBdg veroneseProj)
      val () = need (dimVer = 1 andalso degVer = z 3 andalso paVer = 0
                     andalso SC.isNonsingular sBdg veroneseProj
                     andalso hpVer = RP.fromCoeffs (Vector.fromList [qi 1, qi 3]),
                     "Proj(F_7[u,v]^{mu_3}) twisted cubic scheme invariants failed")

      (* Affine quotient cone A^2 / mu_3 in A^4_{F_7}: 2D cyclic quotient singularity at origin *)
      val aff4F7 = SC.affineSpace (f7Ctx, #vars mu3RelSpec)
      val veroneseCone = SC.fromPolys (aff4F7, mu3Rels)
      val dimCone = unwrap ("cone dim", SC.dimension sBdg veroneseCone)
      val singCone = unwrap ("cone sing", SC.singularSubscheme sBdg veroneseCone)
      val dimSingCone = unwrap ("cone sing dim", SC.dimension sBdg singCone)
      val () = need (dimCone = 2 andalso not (SC.isNonsingular sBdg veroneseCone)
                     andalso dimSingCone = 0,
                     "A^2/mu_3 affine cone should have isolated singularity at origin")

      (* Minimal free resolution of coordinate ring F_7[y]/I(Veronese) via PModule *)
      val ordTop = PM.TOP GC.GrevLex
      val freeVer = PM.free (f7Ctx, mu3RelSpec, ordTop, Vector.fromList [0])
      val modVer = PM.quotient (freeVer, List.map (fn r => Vector.fromList [r]) mu3Rels)
      val resVer = unwrap ("veronese mres", PM.minimalFreeResolution cBdg modVer)
      val ranksVer = Vector.foldr (op ::) [] (#ranks resVer)
      val pdVer = unwrap ("veronese pdim", PM.projectiveDimension cBdg modVer)
      val depthVer = unwrap ("veronese depth", PM.depth cBdg modVer)
      val regVer = unwrap ("veronese reg", PM.regularity cBdg modVer)
      val hsVer = unwrap ("veronese hs", PM.hilbertSeries cBdg modVer)
      val () = need (#isMinimal resVer
                     andalso PM.verifyResolutionExact cBdg (f7Ctx, resVer)
                     andalso ranksVer = [1, 3, 2]
                     andalso bettiRowsToLists (#betti resVer) = [[1, 0, 0], [0, 3, 2]]
                     andalso pdVer = 2 andalso depthVer = 2 andalso regVer = 1
                     andalso #numerator hsVer = IP.fromCoeffs (Vector.fromList [z 1, z 2])
                     andalso #denominatorExp hsVer = 2,
                     "Veronese quotient minimal free resolution check failed")

      (* Minimal free resolution of projective closure of A^2/C_4 (cubic hypersurface) *)
      val projC4Spec = SC.ambientRingSpec (SC.ambientOf projC4)
      val projC4Eqs = SC.definingPolys projC4
      val freeC4P = PM.free (ratF, projC4Spec, ordTop, Vector.fromList [0])
      val modC4P = PM.quotient (freeC4P, List.map (fn f => Vector.fromList [f]) projC4Eqs)
      val resC4P = unwrap ("projC4 mres", PM.minimalFreeResolution cBdg modC4P)
      val pdC4P = unwrap ("projC4 pdim", PM.projectiveDimension cBdg modC4P)
      val depthC4P = unwrap ("projC4 depth", PM.depth cBdg modC4P)
      val () = need (#isMinimal resC4P
                     andalso PM.verifyResolutionExact cBdg (ratF, resC4P)
                     andalso pdC4P = 1 andalso depthC4P = 3,
                     "projC4 hypersurface resolution check failed")

      (* Contrast: non-Cohen-Macaulay Macaulay quartic curve in Q[x, y, z, w] *)
      val freeMac = PM.free (ratF, sp4, ordTop, Vector.fromList [0])
      val modMac = PM.quotient (freeMac, [
        Vector.fromList [mpQ (sp4, [(1, [1, 0, 0, 1]), (~1, [0, 1, 1, 0])])],
        Vector.fromList [mpQ (sp4, [(1, [2, 0, 1, 0]), (~1, [0, 3, 0, 0])])],
        Vector.fromList [mpQ (sp4, [(1, [0, 1, 0, 2]), (~1, [0, 0, 3, 0])])],
        Vector.fromList [mpQ (sp4, [(1, [1, 0, 2, 0]), (~1, [0, 2, 0, 1])])]
      ])
      val resMac = unwrap ("macaulay mres", PM.minimalFreeResolution cBdg modMac)
      val ranksMac = Vector.foldr (op ::) [] (#ranks resMac)
      val pdMac = unwrap ("macaulay pdim", PM.projectiveDimension cBdg modMac)
      val depthMac = unwrap ("macaulay depth", PM.depth cBdg modMac)
      val regMac = unwrap ("macaulay reg", PM.regularity cBdg modMac)
      val () = need (#isMinimal resMac
                     andalso PM.verifyResolutionExact cBdg (ratF, resMac)
                     andalso ranksMac = [1, 4, 4, 1]
                     andalso bettiRowsToLists (#betti resMac) = [[1, 0, 0, 0], [0, 1, 0, 0], [0, 3, 4, 1]]
                     andalso pdMac = 3 andalso depthMac = 1 andalso regMac = 2,
                     "Macaulay quartic non-CM resolution check failed")

      (* ================================================================== *)
      (* 6. Validated SVG 2 Figure, JSON Report, and Markdown Summary       *)
      (* ================================================================== *)
      val svgDoc = buildSvgFigure (s3Dims, c3Dims, d4Dims, c4Dims, #betti resVer, #betti resMac)
      val svgDiags = SvgValidate.validate Svg.Svg2 svgDoc
      val () = need (SvgValidate.isValid Svg.Svg2 svgDoc andalso List.null svgDiags,
                     "SVG 2 validation failed")
      val svgText = Svg.toString svgDoc
      val reparsedSvg = Svg.parse svgText
      val () = need (SvgValidate.isValid Svg.Svg2 reparsedSvg, "reparsed SVG 2 invalid")

      val reportJson = Json.Object [
        ("example", Json.String "invariant_scheme"),
        ("invariantRings", Json.Array [
          Json.Object [
            ("name", Json.String "S_3 on Q[x,y,z]"),
            ("order", Json.int 6),
            ("modular", Json.Bool false),
            ("molien", Json.String (fmtRatFunc molS3)),
            ("hilbertDims0to6", intListJson s3Dims),
            ("primaryDegrees", intListJson (degsOf s3Prims)),
            ("secondaryDegrees", intListJson (degsOf (#secondary s3Hir))),
            ("cohenMacaulay", Json.Bool (#isCohenMacaulay s3Hir)),
            ("syzygyCount", Json.int (List.length (#relations s3Alg)))
          ],
          Json.Object [
            ("name", Json.String "C_3 on Q[x,y,z]"),
            ("order", Json.int 3),
            ("modular", Json.Bool false),
            ("molien", Json.String (fmtRatFunc molC3)),
            ("hilbertDims0to6", intListJson c3Dims),
            ("primaryDegrees", intListJson (degsOf c3Prims)),
            ("secondaryDegrees", intListJson (degsOf (#secondary c3Hir))),
            ("cohenMacaulay", Json.Bool (#isCohenMacaulay c3Hir)),
            ("syzygyCount", Json.int (List.length (#relations c3StdRel)))
          ],
          Json.Object [
            ("name", Json.String "D_4 on Q[x,y]"),
            ("order", Json.int 8),
            ("modular", Json.Bool false),
            ("molien", Json.String (fmtRatFunc molD4)),
            ("hilbertDims0to6", intListJson d4Dims),
            ("fundamentalDegrees", intListJson (degsOf d4Fund)),
            ("syzygyCount", Json.int (List.length (#relations d4Alg)))
          ],
          Json.Object [
            ("name", Json.String "C_4 on Q[x,y]"),
            ("order", Json.int 4),
            ("modular", Json.Bool false),
            ("molien", Json.String (fmtRatFunc molC4)),
            ("hilbertDims0to6", intListJson c4Dims),
            ("primaryDegrees", intListJson (degsOf c4Prims)),
            ("secondaryDegrees", intListJson (degsOf (#secondary c4Hir))),
            ("cohenMacaulay", Json.Bool (#isCohenMacaulay c4Hir)),
            ("syzygyCount", Json.int (List.length (#relations c4Alg)))
          ],
          Json.Object [
            ("name", Json.String "mu_3 on F_7[u,v] (3rd Veronese)"),
            ("order", Json.int 3),
            ("modular", Json.Bool false),
            ("molien", Json.String (fmtRatFunc molMu3)),
            ("fundamentalDegrees", intListJson (degsOf mu3Fund)),
            ("syzygyCount", Json.int (List.length mu3Rels))
          ],
          Json.Object [
            ("name", Json.String "Bertin C_4 on F_2[x,y,z,w]"),
            ("order", Json.int 4),
            ("modular", Json.Bool true),
            ("primaryDegrees", intListJson (degsOf bertPrims)),
            ("secondaryDegrees", intListJson (degsOf (#secondary bertHir))),
            ("irreducibleSecondaryDegrees", intListJson (degsOf (#irreducibleSecondary bertHir))),
            ("cohenMacaulay", Json.Bool (#isCohenMacaulay bertHir))
          ]
        ]),
        ("quotientSchemes", Json.Array [
          Json.Object [
            ("name", Json.String "A^3 / C_3 in A^4_Q"),
            ("dimension", Json.int dimQuotC3),
            ("singularAtOrigin", Json.Bool true)
          ],
          Json.Object [
            ("name", Json.String "A^2 / C_4 in A^3_Q"),
            ("dimension", Json.int dimQuotC4),
            ("singularLocusDim", Json.int dimSingC4),
            ("projectiveClosureDeg", Json.intInf degProjC4)
          ],
          Json.Object [
            ("name", Json.String "Proj(F_7[u,v]^{mu_3}) in P^3"),
            ("dimension", Json.int dimVer),
            ("degree", Json.intInf degVer),
            ("arithmeticGenus", Json.int paVer),
            ("nonsingular", Json.Bool true),
            ("affineConeSingDim", Json.int dimSingCone)
          ]
        ]),
        ("resolutions", Json.Array [
          Json.Object [
            ("name", Json.String "F_7[u,v]^{mu_3} Veronese quotient"),
            ("ranks", intListJson ranksVer),
            ("pdim", Json.int pdVer),
            ("depth", Json.int depthVer),
            ("regularity", Json.int regVer),
            ("betti", bettiJson (#betti resVer))
          ],
          Json.Object [
            ("name", Json.String "Macaulay quartic curve"),
            ("ranks", intListJson ranksMac),
            ("pdim", Json.int pdMac),
            ("depth", Json.int depthMac),
            ("regularity", Json.int regMac),
            ("betti", bettiJson (#betti resMac))
          ]
        ])
      ]
      val jsonText = Json.encodeIndented 2 reportJson ^ "\n"
      val _ = Json.decode jsonText

      val mdText = String.concat [
        "# Finite-Group Invariant Rings, Quotient Schemes & Minimal Free Resolutions\n\n",
        "## 1. Invariant Rings (`InvarRing`)\n",
        "- `S_3` on `Q[x,y,z]`: |G|=6, Molien `", fmtRatFunc molS3,
        "`, primaries ", fmtIntList (degsOf s3Prims), ", CM=true, syzygies=0\n",
        "- `C_3` on `Q[x,y,z]`: |G|=3, Molien `", fmtRatFunc molC3,
        "`, primaries ", fmtIntList (degsOf c3Prims), ", secondaries ",
        fmtIntList (degsOf (#secondary c3Hir)), ", CM=true, syzygies=1\n",
        "- `D_4` on `Q[x,y]`: |G|=8, Molien `", fmtRatFunc molD4,
        "`, fundamental ", fmtIntList (degsOf d4Fund), ", syzygies=0\n",
        "- `C_4` on `Q[x,y]`: |G|=4, Molien `", fmtRatFunc molC4,
        "`, primaries ", fmtIntList (degsOf c4Prims), ", secondaries ",
        fmtIntList (degsOf (#secondary c4Hir)), ", CM=true, syzygies=1\n",
        "- `mu_3` on `F_7[u,v]`: |G|=3, Brauer-lifted Molien `", fmtRatFunc molMu3,
        "`, fundamental ", fmtIntList (degsOf mu3Fund), ", quadric syzygies=3\n",
        "- Modular `C_2` on `F_2[x,y]`: primaries ", fmtIntList (degsOf c2ModPrims), ", CM=true\n",
        "- Modular Bertin `C_4` on `F_2[x,y,z,w]`: primaries ", fmtIntList (degsOf bertPrims),
        ", secondaries ", fmtIntList (degsOf (#secondary bertHir)), ", CM=false\n\n",
        "## 2. Quotient Varieties (`Scheme`)\n",
        "- `A^3 / C_3` in `A^4_Q`: dim=", Int.toString dimQuotC3, ", singular at origin, smooth at (3,2,0,2)\n",
        "- `A^2 / C_4` in `A^3_Q`: dim=", Int.toString dimQuotC4,
        ", isolated singular locus dim=", Int.toString dimSingC4,
        ", projective closure cubic surface (deg=", Z.toString degProjC4, ")\n",
        "- `Proj(F_7[u,v]^{mu_3})` in `P^3`: smooth twisted cubic, dim=", Int.toString dimVer,
        ", deg=", Z.toString degVer, ", p_a=", Int.toString paVer,
        ", affine cone singular locus dim=", Int.toString dimSingCone, "\n\n",
        "## 3. Minimal Free Resolutions & Betti Tables (`PModule`)\n",
        "- Veronese quotient `F_7[u,v]^{mu_3}`: ranks=", fmtIntList ranksVer,
        ", pdim=", Int.toString pdVer, ", depth=", Int.toString depthVer,
        ", reg=", Int.toString regVer, ", Betti=", fmtBettiTable (#betti resVer), "\n",
        "- Projective closure `A^2/C_4`: pdim=", Int.toString pdC4P,
        ", depth=", Int.toString depthC4P, "\n",
        "- Macaulay quartic (non-CM): ranks=", fmtIntList ranksMac,
        ", pdim=", Int.toString pdMac, ", depth=", Int.toString depthMac,
        ", reg=", Int.toString regMac, ", Betti=", fmtBettiTable (#betti resMac), "\n"
      ]

      val (svgSz, jsonSz, mdSz) =
        withOutputDir (outOpt, fn dir =>
          let
            val pSvg = OS.Path.concat (dir, "invariant_scheme.svg")
            val pJson = OS.Path.concat (dir, "invariant_scheme.json")
            val pMd = OS.Path.concat (dir, "invariant_scheme.md")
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
      print "=== Invariant Rings, Quotient Schemes & Minimal Free Resolutions ===\n";
      print ("  S_3 / Q[x,y,z]: Molien=" ^ fmtRatFunc molS3
             ^ " prims=" ^ fmtIntList (degsOf s3Prims)
             ^ " secs=" ^ fmtIntList (degsOf (#secondary s3Hir))
             ^ " CM=true syz=0\n");
      print ("  C_3 / Q[x,y,z]: Molien=" ^ fmtRatFunc molC3
             ^ " prims=" ^ fmtIntList (degsOf c3Prims)
             ^ " secs=" ^ fmtIntList (degsOf (#secondary c3Hir))
             ^ " CM=true syz=1 (A^3/C_3 dim=" ^ Int.toString dimQuotC3 ^ ")\n");
      print ("  D_4 / Q[x,y]:   Molien=" ^ fmtRatFunc molD4
             ^ " fund=" ^ fmtIntList (degsOf d4Fund) ^ " syz=0 (reflection)\n");
      print ("  C_4 / Q[x,y]:   Molien=" ^ fmtRatFunc molC4
             ^ " prims=" ^ fmtIntList (degsOf c4Prims)
             ^ " secs=" ^ fmtIntList (degsOf (#secondary c4Hir))
             ^ " syz=1 -> A^2/C_4 dim=" ^ Int.toString dimQuotC4
             ^ ", singDim=" ^ Int.toString dimSingC4
             ^ ", projDeg=" ^ Z.toString degProjC4 ^ "\n");
      print ("  Modular F_2:    C_2 prims=" ^ fmtIntList (degsOf c2ModPrims)
             ^ " (CM=true); Bertin C_4 prims=" ^ fmtIntList (degsOf bertPrims)
             ^ " secs=" ^ fmtIntList (degsOf (#secondary bertHir)) ^ " (CM=false)\n");
      print ("  mu_3 / F_7[u,v]: Brauer Molien=" ^ fmtRatFunc molMu3
             ^ " -> Proj twisted cubic (dim=" ^ Int.toString dimVer
             ^ ", deg=" ^ Z.toString degVer
             ^ ", p_a=" ^ Int.toString paVer
             ^ ", smooth=true, coneSingDim=" ^ Int.toString dimSingCone ^ ")\n");
      print ("  PModule mres (Veronese CM):  ranks=" ^ fmtIntList ranksVer
             ^ " pdim=" ^ Int.toString pdVer ^ " depth=" ^ Int.toString depthVer
             ^ " reg=" ^ Int.toString regVer ^ " Betti=" ^ fmtBettiTable (#betti resVer) ^ "\n");
      print ("  PModule mres (Macaulay !CM): ranks=" ^ fmtIntList ranksMac
             ^ " pdim=" ^ Int.toString pdMac ^ " depth=" ^ Int.toString depthMac
             ^ " reg=" ^ Int.toString regMac ^ " Betti=" ^ fmtBettiTable (#betti resMac) ^ "\n");
      print ("  artifacts: svg2=" ^ Int.toString svgSz ^ "B(diags=0)"
             ^ " json=" ^ Int.toString jsonSz ^ "B"
             ^ " md=" ^ Int.toString mdSz ^ "B\n");
      case outOpt of
        NONE => ()
      | SOME dir =>
          print ("  saved: " ^ dir ^ " (invariant_scheme.{svg,json,md})\n")
    end

  fun main () : unit =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: invariant_scheme [--out DIR]\n"
    | Run outOpt => runExample outOpt
end

val () = InvariantSchemeExample.main ()
