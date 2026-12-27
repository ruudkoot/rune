(* Demand-loaded economic and financial time-series plotting bridge in
   lib/calendar/plot over lib/calendar, lib/viz, and lib/plot
   (docs/plans/lib/calendar.md, D8 and M10; docs/plans/lib/lib-refactor4.md, D7). *)

(* Implements: PLOT_CALENDAR *)
structure PlotCalendar :> PLOT_CALENDAR =
struct
  type date_axis = {
    system : CalendarSystem.system,
    locale : CalendarFormat.locale,
    first : CivilDate.t,
    last : CivilDate.t,
    xMin : real,
    xMax : real,
    ticks : VizScale.tick list
  }

  type instant_axis = {
    zone : TimeZone.t,
    locale : CalendarFormat.locale,
    start : DateTime.instant,
    stop : DateTime.instant,
    xMin : real,
    xMax : real,
    ticks : VizScale.tick list
  }

  type business_day_axis = {
    calendar : BusinessCalendar.t,
    locale : CalendarFormat.locale,
    origin : CivilDate.t,
    first : CivilDate.t,
    last : CivilDate.t,
    xMin : real,
    xMax : real,
    ticks : VizScale.tick list
  }

  type ohlc_bar = {
    date : CivilDate.t,
    openVal : real,
    highVal : real,
    lowVal : real,
    closeVal : real
  }

  val nan : real = 0.0 / 0.0

  fun clamp01 (a : real) : real =
    if not (Real.isFinite a) then 1.0
    else if a < 0.0 then 0.0
    else if a > 1.0 then 1.0
    else a

  fun dateCoord (d : CivilDate.t) : real =
    Real.fromInt (CivilDate.toUnixDays d)

  fun instantCoord (inst : DateTime.instant) : real =
    let
      val (secs, nanos) = DateTime.instantToEpochSeconds inst
    in
      Real.fromLargeInt secs + Real.fromInt nanos / 1.0e9
    end

  fun dateAxis {system, locale, first, last, targetTicks} : date_axis =
    let
      val (lo, hi) =
        if CivilDate.compare (first, last) = GREATER then (last, first)
        else (first, last)
      val tks =
        CalendarSeries.autoDateTicks {
          system = system,
          locale = locale,
          first = lo,
          last = hi,
          targetCount = targetTicks
        }
    in
      {
        system = system,
        locale = locale,
        first = lo,
        last = hi,
        xMin = dateCoord lo,
        xMax = dateCoord hi,
        ticks = tks
      }
    end

  fun instantAxis {zone, locale, start, stop, targetTicks} : instant_axis =
    let
      val (lo, hi) =
        if DateTime.compareInstant (start, stop) = GREATER then (stop, start)
        else (start, stop)
      val tks =
        CalendarSeries.autoInstantTicks {
          zone = zone,
          locale = locale,
          start = lo,
          stop = hi,
          targetCount = targetTicks
        }
    in
      {
        zone = zone,
        locale = locale,
        start = lo,
        stop = hi,
        xMin = instantCoord lo,
        xMax = instantCoord hi,
        ticks = tks
      }
    end

  fun businessDayAxis {calendar, locale, first, last, targetTicks} : business_day_axis =
    let
      val (lo, hi) =
        if CivilDate.compare (first, last) = GREATER then (last, first)
        else (first, last)
      val origin = BusinessCalendar.adjust BusinessCalendar.Following (calendar, lo)
      val lastBiz = BusinessCalendar.adjust BusinessCalendar.Preceding (calendar, hi)
      val maxSlot =
        if CivilDate.compare (origin, lastBiz) = GREATER then 0
        else BusinessCalendar.businessDaysBetween (calendar, origin, lastBiz)
      val tks =
        CalendarSeries.autoBusinessDayTicks {
          calendar = calendar,
          locale = locale,
          first = lo,
          last = hi,
          targetCount = targetTicks
        }
    in
      {
        calendar = calendar,
        locale = locale,
        origin = origin,
        first = lo,
        last = hi,
        xMin = ~0.5,
        xMax = Real.fromInt maxSlot + 0.5,
        ticks = tks
      }
    end

  fun dateToX (_ : date_axis) (d : CivilDate.t) : real =
    dateCoord d

  fun xToDate (_ : date_axis) (x : real) : CivilDate.t =
    if not (Real.isFinite x) then
      raise CivilDate.CalendarError "PlotCalendar.xToDate: non-finite coordinate"
    else
      let
        val u =
          Real.round x
          handle Overflow => raise CivilDate.CalendarError "PlotCalendar.xToDate: coordinate overflow"
      in
        CivilDate.fromUnixDays u
      end

  fun instantToX (_ : instant_axis) (inst : DateTime.instant) : real =
    instantCoord inst

  fun xToInstant (_ : instant_axis) (x : real) : DateTime.instant =
    if not (Real.isFinite x) then
      raise CivilDate.CalendarError "PlotCalendar.xToInstant: non-finite coordinate"
    else
      let
        val s0 =
          Real.toLargeInt IEEEReal.TO_NEGINF x
          handle Overflow => raise CivilDate.CalendarError "PlotCalendar.xToInstant: coordinate overflow"
        val frac = x - Real.fromLargeInt s0
        val ns0 = Real.round (frac * 1.0e9)
        val (s, ns) =
          if ns0 >= 1000000000 then (IntInf.+ (s0, IntInf.fromInt 1), ns0 - 1000000000)
          else if ns0 < 0 then (IntInf.- (s0, IntInf.fromInt 1), ns0 + 1000000000)
          else (s0, ns0)
      in
        DateTime.instantFromEpochSeconds (s, ns)
      end

  fun businessDateToX (ax : business_day_axis) (d : CivilDate.t) : real =
    Real.fromInt (BusinessCalendar.businessDaysBetween (#calendar ax, #origin ax, d))

  fun xToBusinessDate (ax : business_day_axis) (x : real) : CivilDate.t =
    if not (Real.isFinite x) then
      raise CivilDate.CalendarError "PlotCalendar.xToBusinessDate: non-finite coordinate"
    else
      let
        val slot =
          Real.round x
          handle Overflow => raise CivilDate.CalendarError "PlotCalendar.xToBusinessDate: coordinate overflow"
      in
        BusinessCalendar.addBusinessDays (#calendar ax, #origin ax, slot)
      end

  fun timeSeries2d (ax : date_axis) (obs : real CalendarSeries.timed vector) : Plot.layer2d =
    Plot.line (Vector.map (fn {date, value} => (dateToX ax date, value)) obs)

  fun instantSeries2d (ax : instant_axis) (obs : real CalendarSeries.instant_obs vector) : Plot.layer2d =
    Plot.line (Vector.map (fn {instant, value} => (instantToX ax instant, value)) obs)

  fun businessSeries2d (ax : business_day_axis) (obs : real CalendarSeries.timed vector) : Plot.layer2d =
    Plot.line (Vector.map (fn {date, value} => (businessDateToX ax date, value)) obs)

  fun stepHold2d (ax : date_axis) (obs : real CalendarSeries.timed vector) : Plot.layer2d =
    Plot.step (Vector.map (fn {date, value} => (dateToX ax date, value)) obs)

  fun candlestick2d {axis, upColor, downColor, bodyWidthRatio} (bars : ohlc_bar vector)
                    : Plot.layer2d list =
    let
      val n = Vector.length bars
      val ratio =
        if Real.isFinite bodyWidthRatio then Real.max (0.1, Real.min (0.95, bodyWidthRatio))
        else 0.65
      val halfW = 0.5 * ratio

      fun pushSeg (p1, p2, acc) = (nan, nan) :: p2 :: p1 :: acc

      fun pushRect (x0, x1, y0, y1, acc) =
        (nan, nan) :: (x0, y0) :: (x0, y1) :: (x1, y1) :: (x1, y0) :: (x0, y0) :: acc

      fun collect (i, fillsAcc, upPts, downPts) =
        if i >= n then (List.rev fillsAcc, List.rev upPts, List.rev downPts)
        else
          let
            val b = Vector.sub (bars, i)
            val oV = #openVal b
            val hV = #highVal b
            val lV = #lowVal b
            val cV = #closeVal b
          in
            if not (Real.isFinite oV andalso Real.isFinite hV
                    andalso Real.isFinite lV andalso Real.isFinite cV) then
              collect (i + 1, fillsAcc, upPts, downPts)
            else
              let
                val x = businessDateToX axis (#date b)
                val isUp = cV >= oV
                val col = if isUp then upColor else downColor
                val bodyLo = Real.min (oV, cV)
                val bodyHi = Real.max (oV, cV)
                val wickLo = Real.min (lV, bodyLo)
                val wickHi = Real.max (hV, bodyHi)
                val x0 = x - halfW
                val x1 = x + halfW
                fun addLines pts0 =
                  let
                    val pts1 =
                      if wickHi > bodyHi then pushSeg ((x, bodyHi), (x, wickHi), pts0)
                      else pts0
                    val pts2 =
                      if bodyLo > wickLo then pushSeg ((x, wickLo), (x, bodyLo), pts1)
                      else pts1
                  in
                    if bodyHi > bodyLo then pushRect (x0, x1, bodyLo, bodyHi, pts2)
                    else pushSeg ((x0, oV), (x1, oV), pts2)
                  end
                val fills' =
                  if bodyHi > bodyLo then
                    let
                      val bodyLayer =
                        Plot.withFillColor col
                          (Plot.withColor col
                            (Plot.ribbon (Vector.fromList [
                              {x = x0, yLo = bodyLo, yHi = bodyHi},
                              {x = x1, yLo = bodyLo, yHi = bodyHi}
                            ])))
                    in
                      bodyLayer :: fillsAcc
                    end
                  else fillsAcc
              in
                if isUp then collect (i + 1, fills', addLines upPts, downPts)
                else collect (i + 1, fills', upPts, addLines downPts)
              end
          end

      val (fillLayers, upPts, downPts) = collect (0, [], [], [])
      val upLayer =
        if List.null upPts then []
        else [Plot.withLineWidth 1.1 (Plot.withColor upColor (Plot.line (Vector.fromList upPts)))]
      val downLayer =
        if List.null downPts then []
        else [Plot.withLineWidth 1.1 (Plot.withColor downColor (Plot.line (Vector.fromList downPts)))]
    in
      fillLayers @ upLayer @ downLayer
    end

  fun ohlcBars2d {axis, upColor, downColor} (bars : ohlc_bar vector) : Plot.layer2d list =
    let
      val n = Vector.length bars
      val tickHalf = 0.35

      fun pushSeg (p1, p2, acc) = (nan, nan) :: p2 :: p1 :: acc

      fun collect (i, upPts, downPts) =
        if i >= n then (List.rev upPts, List.rev downPts)
        else
          let
            val b = Vector.sub (bars, i)
            val oV = #openVal b
            val hV = #highVal b
            val lV = #lowVal b
            val cV = #closeVal b
          in
            if not (Real.isFinite oV andalso Real.isFinite hV
                    andalso Real.isFinite lV andalso Real.isFinite cV) then
              collect (i + 1, upPts, downPts)
            else
              let
                val x = businessDateToX axis (#date b)
                val hi = Real.max (hV, Real.max (oV, cV))
                val lo = Real.min (lV, Real.min (oV, cV))
                fun addBar pts0 =
                  let
                    val pts1 = pushSeg ((x, lo), (x, hi), pts0)
                    val pts2 = pushSeg ((x - tickHalf, oV), (x, oV), pts1)
                  in
                    pushSeg ((x, cV), (x + tickHalf, cV), pts2)
                  end
              in
                if cV >= oV then collect (i + 1, addBar upPts, downPts)
                else collect (i + 1, upPts, addBar downPts)
              end
          end

      val (upPts, downPts) = collect (0, [], [])
      val upLayer =
        if List.null upPts then []
        else [Plot.withLineWidth 1.2 (Plot.withColor upColor (Plot.line (Vector.fromList upPts)))]
      val downLayer =
        if List.null downPts then []
        else [Plot.withLineWidth 1.2 (Plot.withColor downColor (Plot.line (Vector.fromList downPts)))]
    in
      upLayer @ downLayer
    end

  fun eventBands2d {axis, yRange = (y0, y1), color, opacity} (ranges : DateRange.t list)
                   : Plot.layer2d list =
    let
      val yLo = Real.min (y0, y1)
      val yHi = Real.max (y0, y1)
      val alpha = clamp01 opacity
      fun buildOne r =
        case DateRange.bounds r of
          NONE => NONE
        | SOME {first, last} =>
            let
              val x0 = dateToX axis first
              val x1 = dateToX axis last
              val (xa, xb) = if x1 > x0 then (x0, x1) else (x0 - 0.5, x0 + 0.5)
              val rib =
                Plot.ribbon (Vector.fromList [
                  {x = xa, yLo = yLo, yHi = yHi},
                  {x = xb, yLo = yLo, yHi = yHi}
                ])
            in
              SOME (Plot.withOpacity alpha (Plot.withFillColor color (Plot.withColor color rib)))
            end
    in
      List.mapPartial buildOne ranges
    end

  fun verticalEvents2d {axis, color, dash} (events : (CivilDate.t * string) list)
                       : Plot.layer2d list =
    List.map (fn (d, lbl) =>
      let
        val x = dateToX axis d
        val base = Plot.withDash dash (Plot.withColor color (Plot.vline x))
      in
        if String.size lbl > 0 then Plot.withLabel lbl base else base
      end) events

  fun applyDateXAxis (ax : date_axis) (p : Plot.plot2d) : Plot.plot2d =
    let
      val (lo, hi) =
        if #xMax ax > #xMin ax then (#xMin ax, #xMax ax)
        else (#xMin ax - 0.5, #xMax ax + 0.5)
    in
      Plot.withXTicks (SOME (#ticks ax)) (Plot.withXLim (lo, hi) p)
    end

  fun applyInstantXAxis (ax : instant_axis) (p : Plot.plot2d) : Plot.plot2d =
    let
      val (lo, hi) =
        if #xMax ax > #xMin ax then (#xMin ax, #xMax ax)
        else (#xMin ax - 0.5, #xMax ax + 0.5)
    in
      Plot.withXTicks (SOME (#ticks ax)) (Plot.withXLim (lo, hi) p)
    end

  fun applyBusinessDayXAxis (ax : business_day_axis) (p : Plot.plot2d) : Plot.plot2d =
    Plot.withXTicks (SOME (#ticks ax)) (Plot.withXLim (#xMin ax, #xMax ax) p)
end
