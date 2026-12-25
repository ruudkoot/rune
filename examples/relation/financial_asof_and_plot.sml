(* Standalone Rune-only example: Financial As-Of Joins, Rolling Windows & Plotting.
   Demonstrates lib/calendar (CivilDate), lib/stats/core (Stats), lib/plot (SVG 2 & PNG
   figure generation to a temp dir or --out DIR), Rel.orderBy, Rel.window
   (Win.rolling, Win.lag, Win.cumsum), and unboxed Rel.asofJoin (Order.backward,
   Order.withTolerance) on financial quotes and trades.
   Supports optional --out DIR (or --out=DIR) and -h/--help. *)
structure FinancialAsofAndPlotExample =
struct
  infix 1 |>
  fun x |> f = f x

  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("financial_asof_and_plot failed: " ^ msg)

  fun approx (a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b
    andalso Real.abs (a - b) <= 1.0e~6 * Real.max (1.0, Real.max (Real.abs a, Real.abs b))

  fun optApprox (NONE, NONE) = true
    | optApprox (SOME a, SOME b) = approx (a, b)
    | optApprox _ = false

  fun vecToList v = Vector.foldr (op ::) [] v

  fun fmt2 (x : real) : string =
    if not (Real.isFinite x) then "0.00"
    else if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME 2)) (~x)
    else Real.fmt (StringCvt.FIX (SOME 2)) x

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

  fun loadBook () : FontBook.t =
    let
      val paths = ["/usr/share/texmf/fonts/opentype/public/lm/lmroman10-regular.otf"]
      fun addIf (p, b) =
        case readAllBytes p of
          NONE => b
        | SOME bytes =>
            (FontBook.addFontBytes (b, bytes)
             handle OpenType.OpenTypeError _ => b)
    in
      List.foldl addIf (FontBook.default ()) paths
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

  fun runExample (outOpt : string option) : unit =
    withOutputDir (outOpt, fn dir =>
      let
        (* 1. Trading Dates via lib/calendar (CivilDate) *)
        val day0 = CivilDate.fromYmd {year = 2026, month = 6, day = 1}
        val day1 = CivilDate.addDays (day0, 1)
        val day2 = CivilDate.addDays (day0, 2)
        val day3 = CivilDate.addDays (day0, 3)
        val day4 = CivilDate.addDays (day0, 4)

        (* Column witnesses *)
        val cSym = RelCol.string "sym"
        val cTs = RelCol.int "ts"
        val cBid = RelCol.real "bid"
        val cAsk = RelCol.real "ask"
        val cMid = RelCol.real "mid"
        val cPx = RelCol.real "trade_px"
        val cQty = RelCol.int "qty"
        val cDate = RelCol.date "trade_date"
        val cRate = RelCol.real "rf_rate"

        (* Deliberately unsorted quote & trade inputs -> sorted via Rel.orderBy *)
        val quotesRaw =
          Rel.fromColumns
            [RelCol.fromList cSym ["ZEN",  "ACME", "ACME", "ZEN",  "ACME", "ACME", "ZEN",  "ACME"],
             RelCol.fromList cTs  [10,     10,     35,     25,     20,     55,     40,     70],
             RelCol.fromList cBid [219.8,  99.9,   101.4,  220.4,  100.6,  102.0,  221.2,  102.8],
             RelCol.fromList cAsk [220.2,  100.1,  101.8,  220.8,  101.0,  102.4,  221.6,  103.2]]
          |> Rel.extend (cMid,
               RelExpr.mul (RelExpr.add (RelExpr.col cBid, RelExpr.col cAsk), RelExpr.litReal 0.5))

        val tradesRaw =
          Rel.fromColumns
            [RelCol.fromList cSym  ["ACME", "ZEN",  "ACME", "ACME", "ZEN",  "ACME", "ZEN",  "ACME", "ZEN"],
             RelCol.fromList cTs   [22,     28,     12,     68,     15,     38,     42,     85,     55],
             RelCol.fromList cPx   [100.9,  220.7,  100.2,  102.3,  220.1,  101.7,  221.5,  103.1,  222.0],
             RelCol.fromList cQty  [100,    60,     150,    200,    80,     120,    90,     140,    110],
             RelCol.fromList cDate [day1,   day1,   day0,   day3,   day0,   day2,   day2,   day4,   day3]]

        val quotesOrd = Rel.orderBy [RelExpr.Order.asc cSym, RelExpr.Order.asc cTs] quotesRaw
        val tradesOrd = Rel.orderBy [RelExpr.Order.asc cSym, RelExpr.Order.asc cTs] tradesRaw

        (* 2. Unboxed Rel.asofJoin: backward & withTolerance (max staleness = 10 ticks) *)
        val alignedBack =
          Rel.asofJoin
            {by = [RelCol.any cSym], on = cTs, direction = RelExpr.Order.backward}
            (tradesOrd, quotesOrd)

        val alignedTol =
          Rel.asofJoin
            {by = [RelCol.any cSym], on = cTs,
             direction = RelExpr.Order.withTolerance (RelExpr.Order.backward, fn (lt, rt) => lt - rt <= 10)}
            (tradesOrd, quotesOrd)

        (* ACME sorted timestamps: 12(q@10,dt=2), 22(q@20,dt=2), 38(q@35,dt=3), 68(q@55,dt=13>10), 85(q@70,dt=15>10)
           ZEN  sorted timestamps: 15(q@10,dt=5), 28(q@25,dt=3), 42(q@40,dt=2), 55(q@40,dt=15>10) *)
        val midsBack = vecToList (Rel.orderedGetColOpt cMid alignedBack)
        val midsTol = vecToList (Rel.orderedGetColOpt cMid alignedTol)
        val () = need (ListPair.all optApprox
                         (midsBack,
                          [SOME 100.0, SOME 100.8, SOME 101.6, SOME 102.2, SOME 103.0,
                           SOME 220.0, SOME 220.6, SOME 221.4, SOME 221.4]),
                       "asofJoin backward mids mismatch")
        val () = need (ListPair.all optApprox
                         (midsTol,
                          [SOME 100.0, SOME 100.8, SOME 101.6, NONE, NONE,
                           SOME 220.0, SOME 220.6, SOME 221.4, NONE]),
                       "asofJoin withTolerance mids mismatch")

        (* Unboxed KDate asofJoin: align trades to benchmark risk-free rate schedule within 2 days *)
        val ratesOrd =
          Rel.orderBy [RelExpr.Order.asc cDate]
            (Rel.fromColumns
               [RelCol.fromList cDate [day0, day3],
                RelCol.fromList cRate [0.0425, 0.0450]])
        val tradesByDate = Rel.orderBy [RelExpr.Order.asc cDate] (Rel.toRel alignedBack)
        val tradesWithRate =
          Rel.asofJoin
            {by = [], on = cDate,
             direction = RelExpr.Order.withTolerance
               (RelExpr.Order.backward, fn (ld, rd) => CivilDate.diffDays (rd, ld) <= 2)}
            (tradesByDate, ratesOrd)
        val matchedRates = vecToList (Rel.orderedGetColOpt cRate tradesWithRate)
        (* Sorted by trade_date: day0, day0, day1, day1, day2, day2, day3, day3, day4 ->
           day0..day2 match day0 (diff <= 2), day3..day4 match day3 (diff <= 1) *)
        val () = need (ListPair.all optApprox
                         (matchedRates,
                          [SOME 0.0425, SOME 0.0425, SOME 0.0425, SOME 0.0425,
                           SOME 0.0425, SOME 0.0425, SOME 0.0450, SOME 0.0450, SOME 0.0450]),
                       "KDate asofJoin rate alignment mismatch")

        (* 3. Fused Single-Pass Window Computations: Win.rolling, Win.lag, Win.cumsum *)
        val cNotional = RelCol.real "notional"
        val cPrevPx = RelCol.real "prev_px"
        val cCumNotional = RelCol.real "cum_notional"
        val cRollMean = RelCol.real "roll_mean_3"
        val cRollStd = RelCol.real "roll_std_3"

        val tradesNotional =
          Rel.toRel alignedBack
          |> Rel.extend (cNotional,
               RelExpr.mul (RelExpr.col cPx, RelExpr.toReal (RelExpr.col cQty)))

        val windowed =
          Rel.window
            [RelCol.any cSym]
            [RelExpr.Order.asc cTs]
            [RelExpr.Win.lag {out = cPrevPx, src = cPx, offset = 1, default = NONE},
             RelExpr.Win.cumsum (cCumNotional, cNotional),
             RelExpr.Win.rolling {out = cRollMean, src = cPx, windowSize = 3,
                                  minPeriods = 1, aggOp = RelExpr.RollMean},
             RelExpr.Win.rolling {out = cRollStd, src = cPx, windowSize = 3,
                                  minPeriods = 2, aggOp = RelExpr.RollStd}]
            tradesNotional

        (* Verify ACME's first 5 rows in windowed output *)
        val acmeWin = Rel.orderedHead 5 windowed
        val acmePrev = vecToList (Rel.orderedGetColOpt cPrevPx acmeWin)
        val acmeRollMean = vecToList (Rel.orderedGetCol cRollMean acmeWin)
        val acmeRollStd = vecToList (Rel.orderedGetColOpt cRollStd acmeWin)
        val acmeCumNotional = vecToList (Rel.orderedGetCol cCumNotional acmeWin)

        val () = need (ListPair.all optApprox
                         (acmePrev, [NONE, SOME 100.2, SOME 100.9, SOME 101.7, SOME 102.3]),
                       "Win.lag mismatch on ACME")
        val () = need (ListPair.all approx
                         (acmeRollMean,
                          [100.2, (100.2 + 100.9) / 2.0, (100.2 + 100.9 + 101.7) / 3.0,
                           (100.9 + 101.7 + 102.3) / 3.0, (101.7 + 102.3 + 103.1) / 3.0]),
                       "Win.rolling RollMean mismatch on ACME")
        val () = need (not (Option.isSome (List.hd acmeRollStd))
                       andalso List.all Option.isSome (List.tl acmeRollStd),
                       "Win.rolling RollStd minPeriods=2 mismatch")

        (* 4. Cross-check lib/stats/core (Stats.summarize & Stats.corPearson) with Rel *)
        val acmePxVec = Rel.orderedGetCol cPx acmeWin
        val acmeMidVec =
          Vector.fromList
            (List.map Option.valOf (vecToList (Rel.orderedGetColOpt cMid acmeWin)))
        val statsSum = Stats.summarize acmePxVec
        val pxMidCorr = Stats.corPearson (acmePxVec, acmeMidVec)
        val () = need (pxMidCorr > 0.99, "expected strong correlation between ACME trade_px and as-of mid")

        val acmeRel = Rel.select (RelExpr.eq (RelExpr.col cSym, RelExpr.litStr "ACME")) (Rel.toRel windowed)
        val descRows = Rel.describe acmeRel
        val pxDesc =
          case List.find (fn r => #col r = "trade_px") descRows of
            SOME r => r
          | NONE => raise Fail "missing trade_px in Rel.describe"
        val () = need (optApprox (#mean pxDesc, SOME (#mean statsSum))
                       andalso optApprox (#std pxDesc, SOME (#sd statsSum)),
                       "Rel.describe vs Stats.summarize mismatch")

        (* 5. Plot 2-Panel SVG 2 & PNG Chart via lib/plot *)
        val book = loadBook ()
        val theme = PlotTheme.publication
        val cBlue = Vector.sub (ColorPalette.okabeIto, 4)
        val cOrange = Vector.sub (ColorPalette.okabeIto, 0)
        val cGreen = Vector.sub (ColorPalette.okabeIto, 2)

        val acmeTsVec =
          Vector.tabulate (5, fn i => Real.fromInt (Vector.sub (Rel.orderedGetCol cTs acmeWin, i)))
        val acmeRollVec = Rel.orderedGetCol cRollMean acmeWin

        val pxPts = Vector.tabulate (5, fn i => (Vector.sub (acmeTsVec, i), Vector.sub (acmePxVec, i)))
        val midPts = Vector.tabulate (5, fn i => (Vector.sub (acmeTsVec, i), Vector.sub (acmeMidVec, i)))
        val rollPts = Vector.tabulate (5, fn i => (Vector.sub (acmeTsVec, i), Vector.sub (acmeRollVec, i)))

        val zenWin = Rel.orderedTail 4 windowed
        val zenTsVec =
          Vector.tabulate (4, fn i => Real.fromInt (Vector.sub (Rel.orderedGetCol cTs zenWin, i)))
        val zenCumVec = Rel.orderedGetCol cCumNotional zenWin
        val acmeCumVec = Vector.fromList acmeCumNotional
        val acmeCumPts =
          Vector.tabulate (5, fn i => (Vector.sub (acmeTsVec, i), Vector.sub (acmeCumVec, i) / 1000.0))
        val zenCumPts =
          Vector.tabulate (4, fn i => (Vector.sub (zenTsVec, i), Vector.sub (zenCumVec, i) / 1000.0))

        val panel1 =
          Plot.single (
            Plot.withTheme theme (
              Plot.withSizePt (300.0, 200.0) (
                Plot.withTitle "ACME Trades vs As-Of Mid & Rolling Mean" (
                  Plot.withXLabel "Timestamp (ticks)" (
                    Plot.withYLabel "Price" (
                      Plot.withLegend Plot.LegendTopLeft (
                        Plot.plot2d [
                          Plot.withLabel "Trade Px" (
                            Plot.withColor cBlue (Plot.withLineWidth 1.8 (Plot.line pxPts))),
                          Plot.withLabel "As-Of Mid" (
                            Plot.withColor cOrange (Plot.withLineWidth 1.5 (Plot.line midPts))),
                          Plot.withLabel "3-Trade Mean" (
                            Plot.withColor cGreen (Plot.withLineWidth 1.8 (Plot.line rollPts)))
                        ])))))))

        val panel2 =
          Plot.single (
            Plot.withTheme theme (
              Plot.withSizePt (300.0, 200.0) (
                Plot.withTitle "Cumulative Traded Notional (Win.cumsum)" (
                  Plot.withXLabel "Timestamp (ticks)" (
                    Plot.withYLabel "Notional (k$)" (
                      Plot.withLegend Plot.LegendTopLeft (
                        Plot.plot2d [
                          Plot.withLabel "ACME" (
                            Plot.withColor cBlue (Plot.withLineWidth 1.8 (Plot.line acmeCumPts))),
                          Plot.withLabel "ZEN" (
                            Plot.withColor cOrange (Plot.withLineWidth 1.8 (Plot.line zenCumPts)))
                        ])))))))

        val figure = Plot.grid {rows = 1, cols = 2, gapPt = 14.0} [panel1, panel2]
        val cf = Plot.compile book figure
        val () = need (Vector.length (#panels2d cf) = 2, "expected 2 plot panels")

        val rasterImg = Plot.toImage (book, {dpi = 72.0, supersample = 1}) figure
        val imgW = Image.width rasterImg
        val imgH = Image.height rasterImg
        val pngBytes = Png.encode rasterImg
        val pngHdr = Png.inspectHeader pngBytes
        val () = need (#width pngHdr = imgW andalso #height pngHdr = imgH, "PNG header mismatch")

        val drawScene = Plot.toDraw book figure
        val svgDoc = SvgDraw.fromDraw (uniqueSvgTagIds drawScene)
        val svgDiags = SvgValidate.validate Svg.Svg2 svgDoc
        val () = need (SvgValidate.isValid Svg.Svg2 svgDoc andalso List.null svgDiags,
                       "SVG 2 validation failed")
        val svgText = Svg.toString svgDoc

        val pPng = OS.Path.concat (dir, "financial_asof.png")
        val pSvg = OS.Path.concat (dir, "financial_asof.svg")
        val () = writeBytes (pPng, pngBytes)
        val () = writeText (pSvg, svgText)

        val tableTxt =
          RelFmt.orderedToString windowed
        val () = need (String.isSubstring "roll_mean_3" tableTxt
                       andalso String.isSubstring "cum_notional" tableTxt,
                       "orderedToString missing expected window columns")

        val () =
          print ("Financial As-Of Join, Window & Plot Summary\n" ^
                 "  ACME Stats: mean=" ^ fmt2 (#mean statsSum) ^
                 " sd=" ^ fmt2 (#sd statsSum) ^
                 " corr(px, asof_mid)=" ^ fmt2 pxMidCorr ^ "\n" ^
                 "  Artifacts: png=" ^ Int.toString imgW ^ "x" ^ Int.toString imgH ^
                 " (" ^ Int.toString (Word8Vector.length pngBytes) ^ "B)" ^
                 " svg2=" ^ Int.toString (String.size svgText) ^ "B (diags=0)\n" ^
                 "  Windowed Trades (ordered):\n" ^ tableTxt ^ "\n")

        val () =
          case outOpt of
            NONE => ()
          | SOME d => print ("  saved: " ^ d ^ " (financial_asof.{png,svg})\n")
      in
        ()
      end)

  fun main () : unit =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: financial_asof_and_plot [--out DIR]\n"
    | Run outOpt => runExample outOpt
end

val () = FinancialAsofAndPlotExample.main ()
