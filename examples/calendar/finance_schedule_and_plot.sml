(* Standalone Rune-only example: Joint FX business-day calendar (TARGET2+NYSE),
   5-year semi-annual corporate bond coupon schedule with exact rational and
   floating-point ISDA day-count fractions, RFC 5545 RRULE quarter-end
   rebalance schedule, and a publication-grade 2-panel economic and financial
   figure composed with PlotCalendar + Plot.grid -> PNG / SVG 2 / PDF 2.0.
   Supports optional --out DIR (or --out=DIR) and -h/--help. *)
structure FinanceScheduleAndPlotExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("finance_schedule_and_plot failed: " ^ msg)

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun ymd (y : int, m : int, d : int) : CivilDate.t =
    CivilDate.fromYmd {year = y, month = m, day = d}

  fun fmtFix (n : int, x : real) : string =
    if not (Real.isFinite x) then
      if x > 0.0 then "inf" else if x < 0.0 then "-inf" else "nan"
    else if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME n)) (~x)
    else Real.fmt (StringCvt.FIX (SOME n)) x

  fun fmt2 (x : real) : string = fmtFix (2, x)
  fun fmt6 (x : real) : string = fmtFix (6, x)

  fun fmtRat (r : Rational.t) : string =
    IntInf.toString (Rational.num r) ^ "/" ^ IntInf.toString (Rational.den r)

  fun padLeft (w : int, s : string) : string =
    let val n = String.size s
    in if n >= w then s else CharVector.tabulate (w - n, fn _ => #" ") ^ s end

  fun padRight (w : int, s : string) : string =
    let val n = String.size s
    in if n >= w then s else s ^ CharVector.tabulate (w - n, fn _ => #" ") end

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

  (* Load Latin Modern Roman + Math when available on host; fall back seamlessly. *)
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

  (* Ensure exported SVG 2 has unique element IDs across multi-panel tags. *)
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

  fun checkRationalParity (dc : BusinessCalendar.day_count, d1 : CivilDate.t, d2 : CivilDate.t)
                          : Rational.t * real =
    let
      val r = BusinessCalendar.yearFractionRational dc (d1, d2)
      val f = BusinessCalendar.yearFraction dc (d1, d2)
      val expected = Rational.toReal r
      val () = need (IntInf.> (Rational.den r, IntInf.fromInt 0)
                     andalso IntInf.> (Rational.num r, IntInf.fromInt 0)
                     andalso approx (1.0e~12, f, expected),
                     "day-count rational vs float parity failed")
    in
      (r, f)
    end

  fun pairsOf ([] : 'a list) : ('a * 'a) list = []
    | pairsOf [_] = []
    | pairsOf (a :: (rest as b :: _)) = (a, b) :: pairsOf rest

  fun meanTimed (v : real CalendarSeries.timed vector) : real =
    let
      val n = Vector.length v
      val sum = Vector.foldl (fn ({value, ...}, acc) => acc + value) 0.0 v
    in
      if n = 0 then 0.0 else sum / Real.fromInt n
    end

  fun isWeekday (d : CivilDate.t) : bool =
    case CivilDate.weekday d of
      CivilDate.Sat => false
    | CivilDate.Sun => false
    | _ => true

  fun isLastWeekdayOfMonth (d : CivilDate.t) : bool =
    let
      val {year, month, ...} = CivilDate.toYmd d
      val lastDay = CivilDate.endOfMonth d
      fun checkAfter cur =
        if CivilDate.compare (cur, lastDay) = GREATER then true
        else not (isWeekday cur) andalso checkAfter (CivilDate.addDays (cur, 1))
    in
      isWeekday d
      andalso (month = 3 orelse month = 6 orelse month = 9 orelse month = 12)
      andalso year >= 2026
      andalso checkAfter (CivilDate.addDays (d, 1))
    end

  fun runExample (outOpt : string option) : unit =
    let
      val (book, hasLm) = loadPublicationBook ()
      val theme = PlotTheme.publication
      val loc = CalendarFormat.enUsLocale

      (* ---- 1. Joint FX Business-Day Calendar (TARGET2 + US NYSE) & IMM Dates ---- *)
      val fxCal =
        BusinessCalendar.joinIntersection ("TARGET2+NYSE", BusinessCalendar.target2, BusinessCalendar.usNyse)
      val () = need (BusinessCalendar.name fxCal = "TARGET2+NYSE",
                     "unexpected joint FX calendar name")

      (* Check O(1) isBusinessDay & holidayNames on cross-market dates in 2026 *)
      val dGoodFri = ymd (2026, 4, 3)   (* Both TARGET2 & NYSE closed *)
      val dEasterMon = ymd (2026, 4, 6) (* TARGET2 closed, NYSE open *)
      val dOpenTue = ymd (2026, 4, 7)   (* Both open *)
      val dLabour = ymd (2026, 5, 1)    (* TARGET2 closed, NYSE open *)
      val dIndepObs = ymd (2026, 7, 3)  (* NYSE closed (Jul 4 Sat -> Fri Jul 3), TARGET2 open *)
      val holGoodFri = BusinessCalendar.holidayNames (fxCal, dGoodFri)
      val holLabour = BusinessCalendar.holidayNames (fxCal, dLabour)
      val holIndep = BusinessCalendar.holidayNames (fxCal, dIndepObs)

      val () = need (not (BusinessCalendar.isBusinessDay (fxCal, dGoodFri))
                     andalso not (BusinessCalendar.isBusinessDay (fxCal, dEasterMon))
                     andalso BusinessCalendar.isBusinessDay (fxCal, dOpenTue)
                     andalso not (BusinessCalendar.isBusinessDay (fxCal, dLabour))
                     andalso not (BusinessCalendar.isBusinessDay (fxCal, dIndepObs))
                     andalso not (List.null holGoodFri)
                     andalso not (List.null holLabour)
                     andalso not (List.null holIndep)
                     andalso List.null (BusinessCalendar.holidayNames (fxCal, dOpenTue)),
                     "joint FX TARGET2+NYSE holiday checks failed")

      (* O(1) businessDaysBetween & O(log W) addBusinessDays round-trip + T+2 FX spot across Easter *)
      val fxBiz2026 =
        BusinessCalendar.businessDaysBetween (fxCal, ymd (2026, 1, 1), ymd (2027, 1, 1))
      val fxSpotStart = ymd (2026, 4, 1) (* Wed Apr 1 -> +1 Thu Apr 2 -> +2 Tue Apr 7 *)
      val fxSpotSettle =
        BusinessCalendar.advanceTenor (fxCal, BusinessCalendar.ModifiedFollowing)
          (fxSpotStart, BusinessCalendar.Spot 2)
      val fxPlus20 = BusinessCalendar.addBusinessDays (fxCal, dOpenTue, 20)
      val () = need (fxBiz2026 > 240 andalso fxBiz2026 < 260
                     andalso fxSpotSettle = dOpenTue
                     andalso BusinessCalendar.businessDaysBetween (fxCal, dOpenTue, fxPlus20) = 20
                     andalso BusinessCalendar.addBusinessDays (fxCal, fxPlus20, ~20) = dOpenTue,
                     "businessDaysBetween / addBusinessDays / Spot 2 checks failed")

      (* IMM quarterly dates for 2026 (3rd Wednesday of Mar, Jun, Sep, Dec) *)
      val imm2026 = List.tabulate (4, fn i => BusinessCalendar.immDate (2026, i + 1))
      val () = need (List.all (fn d => CivilDate.weekday d = CivilDate.Wed) imm2026
                     andalso BusinessCalendar.nextImmDate (ymd (2026, 3, 18)) = List.nth (imm2026, 1),
                     "IMM 2026 quarterly dates verification failed")

      (* ---- 2. 5-Year Semi-Annual Corporate Bond Coupon Schedule & Exact ISDA Day Counts ---- *)
      val bondEffective = ymd (2026, 4, 15)
      val bondMaturity = ymd (2031, 2, 28)
      val couponDates = BusinessCalendar.generateSchedule {
        effective = bondEffective,
        termination = bondMaturity,
        tenor = BusinessCalendar.TenorMonths 6,
        calendar = fxCal,
        roll = BusinessCalendar.ModifiedFollowing,
        stub = BusinessCalendar.ShortFront,
        endOfMonth = true,
        maxPeriods = 20
      }
      val couponPeriods = pairsOf couponDates
      val () = need (List.length couponPeriods = 10
                     andalso List.hd couponDates = bondEffective
                     andalso List.last couponDates = bondMaturity
                     andalso List.all (fn d => BusinessCalendar.isBusinessDay (fxCal, d)) couponDates
                     andalso List.exists (fn d => d = ymd (2028, 2, 29)) couponDates,
                     "5-year semi-annual corporate bond schedule verification failed")

      val dcBus252 = BusinessCalendar.Bus252 fxCal
      val bondRows =
        List.tabulate (List.length couponPeriods, fn idx =>
          let
            val (d1, d2) = List.nth (couponPeriods, idx)
            val (r360, f360) = checkRationalParity (BusinessCalendar.Act360, d1, d2)
            val (r365, f365) = checkRationalParity (BusinessCalendar.Act365Fixed, d1, d2)
            val (rIsda, fIsda) = checkRationalParity (BusinessCalendar.ActActIsda, d1, d2)
            val (r30360, f30360) = checkRationalParity (BusinessCalendar.Thirty360Us, d1, d2)
            val (rBus, fBus) = checkRationalParity (dcBus252, d1, d2)
            val calDays = CivilDate.diffDays (d1, d2)
            val bizDays = BusinessCalendar.businessDaysBetween (fxCal, d1, d2)
          in
            {
              index = idx + 1,
              startD = d1,
              endD = d2,
              calDays = calDays,
              bizDays = bizDays,
              r360 = r360, f360 = f360,
              r365 = r365, f365 = f365,
              rIsda = rIsda, fIsda = fIsda,
              r30360 = r30360, f30360 = f30360,
              rBus = rBus, fBus = fBus
            }
          end)

      val totalActActIsda = List.foldl (fn (row, acc) => acc + #fIsda row) 0.0 bondRows
      val () = need (totalActActIsda > 4.8 andalso totalActActIsda < 5.0,
                     "bond Act/Act ISDA total year fraction out of expected 5-year range")

      (* ---- 3. RFC 5545 RRULE Quarter-End Rebalance Schedule ---- *)
      val rruleText = "FREQ=MONTHLY;BYMONTH=3,6,9,12;BYDAY=MO,TU,WE,TH,FR;BYSETPOS=-1"
      val parsedRrule = CalendarRecurrence.parseRrule rruleText
      val roundTripRrule = CalendarRecurrence.toRruleString parsedRrule
      val () = need (CalendarRecurrence.parseRrule roundTripRrule = parsedRrule,
                     "RFC 5545 RRULE parse/serialize round-trip failed")
      val rebalanceSched : CalendarRecurrence.schedule = {
        dtStart = ymd (2026, 1, 1),
        rrule = parsedRrule,
        rDates = [],
        exDates = []
      }
      val rebalanceDates =
        CalendarRecurrence.occurrencesBetween CalendarRecurrence.defaultLimits
          (rebalanceSched, DateRange.closed (ymd (2026, 1, 1), ymd (2030, 12, 31)))
      val () = need (List.length rebalanceDates = 20
                     andalso List.all isLastWeekdayOfMonth rebalanceDates,
                     "RRULE quarter-end rebalance dates verification failed")
      val rebalanceAdjusted =
        List.map (fn d => (d, BusinessCalendar.adjust BusinessCalendar.Preceding (fxCal, d)))
          rebalanceDates
      val adjustedCount =
        List.length (List.filter (fn (raw, adj) => raw <> adj) rebalanceAdjusted)
      val () = need (adjustedCount >= 1,
                     "expected at least one quarter-end weekday holiday adjustment under TARGET2+NYSE")

      (* ---- 4. Panel 0: Macroeconomic Time Series (GDP + Policy Rate + Recession Bands) ---- *)
      val macroStart = ymd (2020, 1, 1)
      val macroEnd = ymd (2025, 12, 31)
      val macroAx = PlotCalendar.dateAxis {
        system = CalendarSystem.Gregorian,
        locale = loc,
        first = macroStart,
        last = macroEnd,
        targetTicks = 6
      }
      val () = need (PlotCalendar.xToDate macroAx (PlotCalendar.dateToX macroAx macroStart) = macroStart
                     andalso PlotCalendar.xToDate macroAx (PlotCalendar.dateToX macroAx macroEnd) = macroEnd,
                     "macro dateAxis round-trip failed")

      val gdpSeries : real CalendarSeries.timed vector = Vector.fromList [
        {date = ymd (2020, 1, 15), value = 2.1},
        {date = ymd (2020, 4, 15), value = ~7.6},
        {date = ymd (2020, 7, 15), value = ~1.8},
        {date = ymd (2020, 10, 15), value = ~1.0},
        {date = ymd (2021, 1, 15), value = 1.6},
        {date = ymd (2021, 4, 15), value = 11.9},
        {date = ymd (2021, 7, 15), value = 5.0},
        {date = ymd (2021, 10, 15), value = 5.7},
        {date = ymd (2022, 1, 15), value = 3.7},
        {date = ymd (2022, 4, 15), value = 2.0},
        {date = ymd (2022, 7, 15), value = 1.8},
        {date = ymd (2022, 10, 15), value = 1.1},
        {date = ymd (2023, 1, 15), value = 1.9},
        {date = ymd (2023, 4, 15), value = 2.6},
        {date = ymd (2023, 7, 15), value = 3.1},
        {date = ymd (2023, 10, 15), value = 3.2},
        {date = ymd (2024, 1, 15), value = 2.9},
        {date = ymd (2024, 4, 15), value = 3.0},
        {date = ymd (2024, 7, 15), value = 2.7},
        {date = ymd (2024, 10, 15), value = 2.5},
        {date = ymd (2025, 1, 15), value = 2.3},
        {date = ymd (2025, 4, 15), value = 2.2},
        {date = ymd (2025, 7, 15), value = 2.4},
        {date = ymd (2025, 10, 15), value = 2.5}
      ]

      val policySeries : real CalendarSeries.timed vector = Vector.fromList [
        {date = ymd (2020, 1, 1), value = 1.75},
        {date = ymd (2020, 3, 15), value = 0.25},
        {date = ymd (2022, 3, 16), value = 0.50},
        {date = ymd (2022, 6, 15), value = 1.75},
        {date = ymd (2022, 11, 2), value = 4.00},
        {date = ymd (2023, 2, 1), value = 4.75},
        {date = ymd (2023, 7, 26), value = 5.50},
        {date = ymd (2024, 9, 18), value = 5.00},
        {date = ymd (2024, 12, 18), value = 4.50},
        {date = ymd (2025, 6, 18), value = 4.00},
        {date = ymd (2025, 12, 17), value = 3.75},
        {date = ymd (2025, 12, 31), value = 3.75}
      ]

      val recessionRanges : DateRange.t list = [
        DateRange.closed (ymd (2020, 2, 1), ymd (2020, 4, 30)),
        DateRange.closed (ymd (2022, 1, 1), ymd (2022, 6, 30))
      ]
      val recBands = PlotCalendar.eventBands2d {
        axis = macroAx,
        yRange = (~9.0, 14.0),
        color = Color.fromRgb8 (148, 163, 184),
        opacity = 0.28
      } recessionRanges

      val policyEvents = PlotCalendar.verticalEvents2d {
        axis = macroAx,
        color = Color.fromRgb8 (185, 28, 28),
        dash = [4.0, 3.0]
      } [
        (ymd (2020, 3, 15), "Emergency Cut"),
        (ymd (2022, 3, 16), "Rate Liftoff"),
        (ymd (2024, 9, 18), "Easing Pivot")
      ]

      val panel0Layers =
        recBands
        @ [
          Plot.withLabel "Real GDP YoY (%)" (
            Plot.withColor (Vector.sub (ColorPalette.okabeIto, 4)) (
              Plot.withLineWidth 1.6 (
                PlotCalendar.timeSeries2d macroAx gdpSeries))),
          Plot.withLabel "Policy Rate (%)" (
            Plot.withColor (Vector.sub (ColorPalette.okabeIto, 5)) (
              Plot.withLineWidth 1.8 (
                PlotCalendar.stepHold2d macroAx policySeries)))
        ]
        @ policyEvents

      val panel0 =
        Plot.single (
          PlotCalendar.applyDateXAxis macroAx (
            Plot.withTheme theme (
              Plot.withSizePt (520.0, 210.0) (
                Plot.withTitle "GDP Growth & Policy Rate" (
                  Plot.withYLabel "Percent (%)" (
                    Plot.withYLim (~9.0, 14.0) (
                      Plot.withLegend Plot.LegendBottomRight (
                        Plot.plot2d panel0Layers))))))))

      (* ---- 5. Panel 1: 30 Trading-Day Compressed OHLC Candlestick + SMA-5 + asOfJoin ---- *)
      val eqCal = BusinessCalendar.usNyse
      val firstTradeDay = ymd (2026, 1, 5)
      val tradingDays =
        List.tabulate (30, fn k => BusinessCalendar.addBusinessDays (eqCal, firstTradeDay, k))
      val lastTradeDay = List.last tradingDays

      (* Spans weekends + MLK Day (2026-01-19) + Presidents' Day (2026-02-16) *)
      val () = need (not (BusinessCalendar.isBusinessDay (eqCal, ymd (2026, 1, 19)))
                     andalso not (BusinessCalendar.isBusinessDay (eqCal, ymd (2026, 2, 16)))
                     andalso CivilDate.compare (ymd (2026, 1, 19), lastTradeDay) = LESS
                     andalso CivilDate.compare (ymd (2026, 2, 16), lastTradeDay) = LESS,
                     "30-day NYSE window did not span MLK Day and Presidents' Day holidays")

      (* Generate 6 deterministic intraday ticks per trading day (180 ticks total)
         and aggregate into 30 daily OHLCV bars via CalendarSeries.ohlcByBucket. *)
      type tick = {price : real, vol : real}
      val rawTicks : tick CalendarSeries.timed vector =
        Vector.fromList (List.concat (List.tabulate (30, fn i =>
          let
            val d = List.nth (tradingDays, i)
            val t = Real.fromInt i
            val base = 182.0 + 0.55 * t + 3.8 * Math.sin (0.31 * t) - 1.4 * Math.cos (0.58 * t)
            val drift = 2.4 * Math.sin (0.72 * t + 0.4)
            val spread = 1.6 + 0.6 * Real.abs (Math.cos (0.45 * t))
            val p0 = base - 0.35 * drift
            val p1 = base + 0.50 * drift + spread
            val p2 = base - 0.25 * drift - 0.85 * spread
            val p3 = base + 0.20 * drift
            val p4 = base + 0.65 * drift + 0.30 * spread
            val p5 = base + 0.55 * drift
            val vBase = 12000.0 + Real.fromInt ((i * 137) mod 5000)
          in
            [
              {date = d, value = {price = p0, vol = vBase * 0.18}},
              {date = d, value = {price = p1, vol = vBase * 0.20}},
              {date = d, value = {price = p2, vol = vBase * 0.16}},
              {date = d, value = {price = p3, vol = vBase * 0.14}},
              {date = d, value = {price = p4, vol = vBase * 0.15}},
              {date = d, value = {price = p5, vol = vBase * 0.17}}
            ]
          end)))

      val ohlcAgg =
        CalendarSeries.ohlcByBucket {
          system = CalendarSystem.Gregorian,
          grain = CalendarSystem.GrainDay,
          price = #price,
          volume = #vol
        } rawTicks
      val () = need (Vector.length ohlcAgg = 30,
                     "expected 30 daily OHLC bars from ohlcByBucket")

      fun barDate (b : CalendarSeries.ohlc) : CivilDate.t =
        case DateRange.bounds (#range b) of
          SOME {first, ...} => first
        | NONE => raise Fail "empty OHLC bucket range"

      val ohlcBars : PlotCalendar.ohlc_bar vector =
        Vector.map (fn b =>
          {
            date = barDate b,
            openVal = #openVal b,
            highVal = #highVal b,
            lowVal = #lowVal b,
            closeVal = #closeVal b
          }) ohlcAgg

      val closeSeries : real CalendarSeries.timed vector =
        Vector.map (fn b => {date = #date b, value = #closeVal b}) ohlcBars

      val sma5Series : real CalendarSeries.timed vector =
        CalendarSeries.rollingWindowCount {
          windowSize = 5,
          reduce = meanTimed
        } closeSeries
      val () = need (Vector.length sma5Series = 30,
                     "expected 30 SMA-5 points from rollingWindowCount")

      (* Join daily equity closes with latest policy benchmark via CalendarSeries.asOfJoin *)
      val policyBenchmarks : real CalendarSeries.timed vector = Vector.fromList [
        {date = ymd (2025, 12, 17), value = 3.75},
        {date = ymd (2026, 1, 28), value = 3.50}
      ]
      val joinedBench =
        CalendarSeries.asOfJoin {maxStaleDays = NONE} (closeSeries, policyBenchmarks)
      val joinedFresh =
        CalendarSeries.asOfJoin {maxStaleDays = SOME 20} (closeSeries, policyBenchmarks)
      fun optApprox (opt : real option, want : real) : bool =
        case opt of
          SOME v => approx (1.0e~12, v, want)
        | NONE => false
      val () = need (Vector.length joinedBench = 30
                     andalso Vector.all (fn r => Option.isSome (#right r)) joinedBench
                     andalso optApprox (#right (Vector.sub (joinedBench, 0)), 3.75)
                     andalso optApprox (#right (Vector.sub (joinedBench, 29)), 3.50)
                     andalso Vector.exists (fn r => not (Option.isSome (#right r))) joinedFresh,
                     "asOfJoin equity-to-policy benchmark verification failed")

      val bizAx = PlotCalendar.businessDayAxis {
        calendar = eqCal,
        locale = loc,
        first = firstTradeDay,
        last = lastTradeDay,
        targetTicks = 6
      }

      (* Verify zero weekend/holiday gaps on compressed business-day axis *)
      fun verifyCompressed i =
        if i >= 30 then true
        else
          let
            val d = List.nth (tradingDays, i)
            val x = PlotCalendar.businessDateToX bizAx d
            val roundOk = PlotCalendar.xToBusinessDate bizAx x = d
            val stepOk =
              if i = 0 then approx (1.0e~12, x, 0.0)
              else
                let val xPrev = PlotCalendar.businessDateToX bizAx (List.nth (tradingDays, i - 1))
                in approx (1.0e~12, x - xPrev, 1.0) end
          in
            roundOk andalso stepOk andalso verifyCompressed (i + 1)
          end
      val () = need (verifyCompressed 0,
                     "businessDayAxis gap compression check failed")

      val upCol = Color.fromRgb8 (22, 138, 72)
      val downCol = Color.fromRgb8 (196, 48, 48)
      val panel1Layers =
        PlotCalendar.candlestick2d {
          axis = bizAx,
          upColor = upCol,
          downColor = downCol,
          bodyWidthRatio = 0.65
        } ohlcBars
        @ [
          Plot.withLabel "5-Day SMA" (
            Plot.withColor (Vector.sub (ColorPalette.okabeIto, 4)) (
              Plot.withLineWidth 1.7 (
                PlotCalendar.businessSeries2d bizAx sma5Series)))
        ]

      val panel1 =
        Plot.single (
          PlotCalendar.applyBusinessDayXAxis bizAx (
            Plot.withTheme theme (
              Plot.withSizePt (520.0, 210.0) (
                Plot.withTitle "NYSE 30-Day OHLC & SMA" (
                  Plot.withYLabel "Price (USD)" (
                    Plot.withLegend Plot.LegendTopLeft (
                      Plot.plot2d panel1Layers)))))))

      (* Compose 2-panel stacked publication figure via Plot.grid *)
      val figure = Plot.grid {rows = 2, cols = 1, gapPt = 14.0} [panel0, panel1]

      (* ---- 6. Verify Plot.compile, Plot.toImage (PNG), Plot.toDraw (SVG 2 & PDF 2.0) ---- *)
      val cf = Plot.compile book figure
      val () = need (Vector.length (#panels2d cf) = 2 andalso Vector.length (#panels3d cf) = 0,
                     "expected 2 2D panels in compiled figure")

      val pv0 = Vector.sub (#panels2d cf, 0)
      val probeData = (PlotCalendar.dateToX macroAx (ymd (2021, 4, 15)), 11.9)
      val probeScreen = #dataToScreen pv0 probeData
      val () = need (
        case #screenToData pv0 probeScreen of
          SOME (rx, ry) => approx (1.0e~6, rx, #1 probeData) andalso approx (1.0e~6, ry, #2 probeData)
        | NONE => false,
        "panel 0 screenToData o dataToScreen round-trip failed")
      val hits0 = Plot.hitTestFigure (cf, probeScreen, 5.0)
      val hitGdpOk =
        List.exists (fn Plot.HitCurve2d {panelId = 0, series = "Real GDP YoY (%)", ...} => true | _ => false) hits0
      val () = need (hitGdpOk, "hitTestFigure did not identify GDP curve on panel 0")

      val pv1 = Vector.sub (#panels2d cf, 1)
      val (bxLo, bxHi) = #xLim pv1
      val () = need (approx (1.0e~9, bxLo, ~0.5) andalso approx (1.0e~9, bxHi, 29.5),
                     "panel 1 business-day compressed xLim mismatch")

      val rasterImg = Plot.toImage (book, {dpi = 72.0, supersample = 1}) figure
      val imgW = Image.width rasterImg
      val imgH = Image.height rasterImg
      val () = need (imgW > 400 andalso imgH > 350, "figure raster dimensions too small")
      val pngBytes = Png.encode rasterImg
      val pngHdr = Png.inspectHeader pngBytes
      val () = need (#width pngHdr = imgW andalso #height pngHdr = imgH, "PNG header mismatch")

      val drawScene = Plot.toDraw book figure
      val svgDoc = SvgDraw.fromDraw (uniqueSvgTagIds drawScene)
      val svgDiags = SvgValidate.validate Svg.Svg2 svgDoc
      val () = need (SvgValidate.isValid Svg.Svg2 svgDoc andalso List.null svgDiags,
                     "finance_schedule_and_plot SVG 2 validation failed")
      val svgText = Svg.toString svgDoc

      val pdfOpts : PdfDraw.options = {
        version = Pdf.Pdf2_0,
        title = SOME "Rune Financial Schedule and Economic Plot",
        author = SOME "Rune Calendar & Plot Example",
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
                     "finance_schedule_and_plot PDF 2.0 validation failed")

      (* Build bond_schedule.txt report *)
      val bondTableRows =
        String.concat (List.map (fn r =>
          "| " ^ padLeft (2, Int.toString (#index r)) ^
          " | " ^ CalendarFormat.toIsoDate (#startD r) ^
          " | " ^ CalendarFormat.toIsoDate (#endD r) ^
          " | " ^ padLeft (3, Int.toString (#calDays r)) ^
          " | " ^ padLeft (3, Int.toString (#bizDays r)) ^
          " | " ^ padRight (11, fmtRat (#r360 r)) ^ " (" ^ fmt6 (#f360 r) ^ ")" ^
          " | " ^ padRight (11, fmtRat (#r365 r)) ^ " (" ^ fmt6 (#f365 r) ^ ")" ^
          " | " ^ padRight (13, fmtRat (#rIsda r)) ^ " (" ^ fmt6 (#fIsda r) ^ ")" ^
          " | " ^ padRight (11, fmtRat (#r30360 r)) ^ " (" ^ fmt6 (#f30360 r) ^ ")" ^
          " | " ^ padRight (11, fmtRat (#rBus r)) ^ " (" ^ fmt6 (#fBus r) ^ ") |\n")
          bondRows)

      val immLines =
        String.concatWith ", " (List.map CalendarFormat.toIsoDate imm2026)

      val rruleLines =
        String.concat (List.map (fn (raw, adj) =>
          let
            val sRaw = CalendarFormat.toIsoDate raw
            val sAdj = CalendarFormat.toIsoDate adj
            val note = if raw = adj then "open" else "adjusted (TARGET2+NYSE Preceding -> " ^ sAdj ^ ")"
          in
            "- " ^ sRaw ^ " : " ^ note ^ "\n"
          end) rebalanceAdjusted)

      val scheduleReport =
        "# Joint FX Calendar, Corporate Bond Schedule & Quarter-End Rebalance Report\n\n" ^
        "## 1. Joint FX Calendar (" ^ BusinessCalendar.name fxCal ^ ")\n\n" ^
        "- 2026 joint business days: " ^ Int.toString fxBiz2026 ^ "\n" ^
        "- Spot T+2 settlement from 2026-04-01 across Easter: " ^ CalendarFormat.toIsoDate fxSpotSettle ^ "\n" ^
        "- Sample holidays: 2026-04-03=(" ^ String.concatWith "; " holGoodFri ^
        "), 2026-05-01=(" ^ String.concatWith "; " holLabour ^
        "), 2026-07-03=(" ^ String.concatWith "; " holIndep ^ ")\n" ^
        "- 2026 IMM quarterly dates: " ^ immLines ^ "\n\n" ^
        "## 2. 5-Year Semi-Annual Corporate Bond Schedule (ModifiedFollowing, ShortFront, EOM=true)\n\n" ^
        "Effective: " ^ CalendarFormat.toIsoDate bondEffective ^
        " | Maturity: " ^ CalendarFormat.toIsoDate bondMaturity ^
        " | Periods: " ^ Int.toString (List.length bondRows) ^
        " | Total Act/Act ISDA: " ^ fmt6 totalActActIsda ^ "\n\n" ^
        "| # | Start | End | Cal | Biz | Act/360 | Act/365F | Act/Act ISDA | 30/360 US | Bus/252 |\n" ^
        "|---:|---|---|---:|---:|---|---|---|---|---|\n" ^
        bondTableRows ^ "\n" ^
        "## 3. RFC 5545 RRULE Quarter-End Rebalance Schedule (2026-2030)\n\n" ^
        "RRULE: `" ^ roundTripRrule ^ "` (" ^ Int.toString (List.length rebalanceDates) ^
        " dates, " ^ Int.toString adjustedCount ^ " adjusted for holidays)\n\n" ^
        rruleLines

      (* Write outputs to --out DIR (or temporary directory cleaned up on exit) *)
      val (pngSz, svgSz, pdfSz, txtSz) =
        withOutputDir (outOpt, fn dir =>
          let
            val pPng = OS.Path.concat (dir, "finance_schedule_and_plot.png")
            val pSvg = OS.Path.concat (dir, "finance_schedule_and_plot.svg")
            val pPdf = OS.Path.concat (dir, "finance_schedule_and_plot.pdf")
            val pTxt = OS.Path.concat (dir, "bond_schedule.txt")
            val () = writeBytes (pPng, pngBytes)
            val () = writeText (pSvg, svgText)
            val () = writeBytes (pPdf, pdfBytes)
            val () = writeText (pTxt, scheduleReport)
            val s1 = Position.toInt (OS.FileSys.fileSize pPng)
            val s2 = Position.toInt (OS.FileSys.fileSize pSvg)
            val s3 = Position.toInt (OS.FileSys.fileSize pPdf)
            val s4 = Position.toInt (OS.FileSys.fileSize pTxt)
            val () = need (s1 = Word8Vector.length pngBytes
                           andalso s2 = String.size svgText
                           andalso s3 = Word8Vector.length pdfBytes
                           andalso s4 = String.size scheduleReport,
                           "output artifact size mismatch")
          in (s1, s2, s3, s4) end)
    in
      print "Finance Schedule and Economic Plotting Example\n";
      print ("  fx-calendar: name=" ^ BusinessCalendar.name fxCal ^
             " bizDays2026=" ^ Int.toString fxBiz2026 ^
             " spotEaster=" ^ CalendarFormat.toIsoDate fxSpotSettle ^
             " imm2026=" ^ Int.toString (List.length imm2026) ^ "\n");
      print ("  bond-schedule: periods=" ^ Int.toString (List.length bondRows) ^
             " totalActActIsda=" ^ fmt6 totalActActIsda ^
             " rruleDates=" ^ Int.toString (List.length rebalanceDates) ^
             " holidayAdj=" ^ Int.toString adjustedCount ^ "\n");
      print ("  equity-series: bars=" ^ Int.toString (Vector.length ohlcBars) ^
             " sma5=" ^ Int.toString (Vector.length sma5Series) ^
             " asOfJoined=" ^ Int.toString (Vector.length joinedBench) ^
             " span=" ^ CalendarFormat.toIsoDate firstTradeDay ^ ".." ^ CalendarFormat.toIsoDate lastTradeDay ^ "\n");
      print ("  compiled: theme=" ^ #name (#base theme) ^
             " latinModernLoaded=" ^ Bool.toString hasLm ^
             " panels2d=" ^ Int.toString (Vector.length (#panels2d cf)) ^
             " scene=" ^ fmt2 (#widthPt drawScene) ^ "x" ^ fmt2 (#heightPt drawScene) ^ "pt" ^
             " hitGdp=" ^ Bool.toString hitGdpOk ^ "\n");
      print ("  artifacts: png=" ^ Int.toString imgW ^ "x" ^ Int.toString imgH ^
             "(" ^ Int.toString pngSz ^ "B)" ^
             " svg2=" ^ Int.toString svgSz ^ "B(diags=0)" ^
             " pdf2=" ^ Int.toString pdfSz ^ "B(diags=0)" ^
             " txt=" ^ Int.toString txtSz ^ "B\n");
      case outOpt of
        NONE => ()
      | SOME dir =>
          print ("  saved: " ^ dir ^ " (finance_schedule_and_plot.png, finance_schedule_and_plot.svg, finance_schedule_and_plot.pdf, bond_schedule.txt)\n")
    end

  fun main () : unit =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: finance_schedule_and_plot [--out DIR]\n"
    | Run outOpt => runExample outOpt
end

val () = FinanceScheduleAndPlotExample.main ()
