(* Twelve human, historical, fiscal, and astronomical calendar systems with
   lossless Rata Die interchange and chronologically ordered pivot-table
   buckets (docs/plans/lib/calendar.md, M5 and M6). *)

(* Implements: CALENDAR_SYSTEM *)
structure CalendarSystem :> CALENDAR_SYSTEM =
struct
  datatype fiscal_kind =
      FiscalMonthly of {startMonth : int, labelByEndYear : bool}
    | FiscalRetail445 of {
        pattern : int * int * int,
        endMonth : int,
        lastWeekday : CivilDate.weekday
      }

  datatype system =
      Gregorian
    | Julian
    | JulianGregorian of CivilDate.t
    | IsoWeek
    | Fiscal of fiscal_kind
    | Hebrew
    | IslamicTabularCivil
    | IslamicTabularAstro
    | IslamicUmmAlQura
    | PersianAstro
    | PersianArithmetic
    | Chinese
    | Coptic
    | Ethiopic
    | IndianCivil
    | Japanese

  datatype grain =
      GrainEra
    | GrainYear
    | GrainHalfYear
    | GrainQuarter
    | GrainMonth
    | GrainWeek
    | GrainDay

  type cal_date = {
    system : system,
    era : int,
    year : int,
    month : int,
    isLeapMonth : bool,
    day : int
  }

  datatype japanese_era =
      PreMeiji
    | Meiji
    | Taisho
    | Showa
    | Heisei
    | Reiwa

  type chinese_stem_branch = {
    cycle : int,
    yearInCycle : int,
    stem : int,
    branch : int
  }

  type bucket = {
    first : CivilDate.t,
    last : CivilDate.t,
    system : system,
    grain : grain,
    era : int,
    year : int,
    index : int,
    isLeap : bool
  }

  type bucket_parts = {
    system : system,
    grain : grain,
    era : int,
    year : int,
    index : int,
    isLeap : bool
  }

  (* ---- Shared Constants & Helpers ---- *)

  val minRd = CivilDate.toRataDie CivilDate.minDate
  val maxRd = CivilDate.toRataDie CivilDate.maxDate
  val minYear = ~1000000000
  val maxYear = 1000000000

  val hebrewEpochRd = ~1373427
  val islamicCivilEpochRd = 227015
  val islamicAstroEpochRd = 227014
  val persianEpochRd = 226895
  val copticEpochRd = 103605
  val ethiopicEpochRd = 2796

  val meijiStart = CivilDate.fromYmd {year = 1868, month = 9, day = 8}
  val taishoStart = CivilDate.fromYmd {year = 1912, month = 7, day = 30}
  val showaStart = CivilDate.fromYmd {year = 1926, month = 12, day = 25}
  val heiseiStart = CivilDate.fromYmd {year = 1989, month = 1, day = 8}
  val reiwaStart = CivilDate.fromYmd {year = 2019, month = 5, day = 1}

  val meijiStartRd = CivilDate.toRataDie meijiStart
  val taishoStartRd = CivilDate.toRataDie taishoStart
  val showaStartRd = CivilDate.toRataDie showaStart
  val heiseiStartRd = CivilDate.toRataDie heiseiStart
  val reiwaStartRd = CivilDate.toRataDie reiwaStart

  fun calErr msg = raise CivilDate.CalendarError ("CalendarSystem: " ^ msg)

  fun clampRd rd =
    if rd < minRd then CivilDate.minDate
    else if rd > maxRd then CivilDate.maxDate
    else CivilDate.fromRataDie rd

  fun eraYearToAstro (era, year) =
    if year < 1 then NONE
    else if era = 1 then SOME year
    else if era = 0 then SOME (1 - year)
    else NONE

  fun astroToEraYear y =
    if y >= 1 then (1, y) else (0, 1 - y)

  fun signedEraYearValid (era, year) =
    (era = 1 andalso year >= 1) orelse (era = 0 andalso year <= 0)

  fun signedToEraYear y =
    if y >= 1 then (1, y) else (0, y)

  (* Unbounded Neri-Schneider Gregorian YMD -> RD helper for boundary arithmetic near minDate/maxDate. *)
  fun gregYmdToRdRaw (y, m, d) =
    let
      val yp = if m <= 2 then y - 1 else y
      val mp = if m <= 2 then m + 9 else m - 3
      val e = yp div 400
      val ye = yp - 400 * e
      val dy = (153 * mp + 2) div 5 + d - 1
    in
      146097 * e + 365 * ye + ye div 4 - ye div 100 + dy - 305
    end

  fun isoWeekMonRdRaw (weekYear, week) =
    let
      val jan4 = gregYmdToRdRaw (weekYear, 1, 4)
      val jan4Dow = ((jan4 - 1) mod 7) + 1
      val week1Mon = jan4 - (jan4Dow - 1)
    in
      week1Mon + (week - 1) * 7
    end

  (* ---- 1. Gregorian ---- *)

  fun gregorianFromRd rd =
    let
      val {year = ay, month, day} = CivilDate.toYmd (CivilDate.fromRataDie rd)
      val (era, year) = astroToEraYear ay
    in
      {system = Gregorian, era = era, year = year, month = month, isLeapMonth = false, day = day}
    end

  fun gregorianToRdOpt (era, year, month, isLeapMonth, day) =
    if isLeapMonth then NONE
    else
      case eraYearToAstro (era, year) of
        NONE => NONE
      | SOME ay =>
          Option.map CivilDate.toRataDie (CivilDate.fromYmdOpt {year = ay, month = month, day = day})

  (* ---- 2. Julian (Exact 4-year 1461-day EAF bijection) ---- *)

  fun julianIsLeapAstro ay = (ay mod 4 = 0)

  fun julianDaysInMonthAstro (ay, m) =
    case m of
      1 => 31
    | 2 => if julianIsLeapAstro ay then 29 else 28
    | 3 => 31
    | 4 => 30
    | 5 => 31
    | 6 => 30
    | 7 => 31
    | 8 => 31
    | 9 => 30
    | 10 => 31
    | 11 => 30
    | 12 => 31
    | _ => calErr ("invalid Julian month " ^ Int.toString m)

  fun julianYmdToRdUnchecked (ay, m, d) =
    let
      val yp = if m <= 2 then ay - 1 else ay
      val mp = if m <= 2 then m + 9 else m - 3
      val e = yp div 4
      val ye = yp - 4 * e
      val dy = (153 * mp + 2) div 5 + d - 1
    in
      1461 * e + 365 * ye + dy - 307
    end

  fun julianRdToYmd rd =
    let
      val z = rd + 307
      val e = z div 1461
      val de = z - 1461 * e
      val yc = (4 * de + 3) div 1461
      val dy = de - (1461 * yc) div 4
      val mp = (5 * dy + 2) div 153
      val day = dy - (153 * mp + 2) div 5 + 1
      val month = if mp < 10 then mp + 3 else mp - 9
      val ay = 4 * e + yc + (if month <= 2 then 1 else 0)
    in
      {year = ay, month = month, day = day}
    end

  fun julianFromRd rd =
    let
      val {year = ay, month, day} = julianRdToYmd rd
      val (era, year) = astroToEraYear ay
    in
      {system = Julian, era = era, year = year, month = month, isLeapMonth = false, day = day}
    end

  fun julianToRdOpt (era, year, month, isLeapMonth, day) =
    if isLeapMonth orelse month < 1 orelse month > 12 then NONE
    else
      case eraYearToAstro (era, year) of
        NONE => NONE
      | SOME ay =>
          if ay < minYear - 50 orelse ay > maxYear + 50 then NONE
          else if day < 1 orelse day > julianDaysInMonthAstro (ay, month) then NONE
          else
            let
              val rd = julianYmdToRdUnchecked (ay, month, day)
            in
              if rd < minRd orelse rd > maxRd then NONE else SOME rd
            end

  (* ---- 3. JulianGregorian Cutover ---- *)

  fun jgFromRd cutover rd =
    let
      val cutRd = CivilDate.toRataDie cutover
      val cd = if rd < cutRd then julianFromRd rd else gregorianFromRd rd
    in
      {
        system = JulianGregorian cutover,
        era = #era cd,
        year = #year cd,
        month = #month cd,
        isLeapMonth = false,
        day = #day cd
      }
    end

  fun jgToRdOpt cutover (era, year, month, isLeapMonth, day) =
    let
      val cutRd = CivilDate.toRataDie cutover
    in
      case gregorianToRdOpt (era, year, month, isLeapMonth, day) of
        SOME grd =>
          if grd >= cutRd then SOME grd
          else
            (case julianToRdOpt (era, year, month, isLeapMonth, day) of
               SOME jrd => if jrd < cutRd then SOME jrd else NONE
             | NONE => NONE)
      | NONE =>
          (case julianToRdOpt (era, year, month, isLeapMonth, day) of
             SOME jrd => if jrd < cutRd then SOME jrd else NONE
           | NONE => NONE)
    end

  fun jgMonthSpanOpt (cutover, era, year, month) =
    if month < 1 orelse month > 12 then NONE
    else
      case eraYearToAstro (era, year) of
        NONE => NONE
      | SOME ay =>
          let
            val cutRd = CivilDate.toRataDie cutover
            val jSpan =
              if ay < minYear - 50 orelse ay > maxYear + 50 orelse cutRd <= minRd then
                DateRange.empty
              else
                let
                  val j1 = julianYmdToRdUnchecked (ay, month, 1)
                  val j2 = julianYmdToRdUnchecked (ay, month, julianDaysInMonthAstro (ay, month))
                  val lo = Int.max (j1, minRd)
                  val hi = Int.min (j2, cutRd - 1)
                in
                  if lo <= hi then DateRange.closed (CivilDate.fromRataDie lo, CivilDate.fromRataDie hi)
                  else DateRange.empty
                end
            val gSpan =
              if ay < minYear orelse ay > maxYear then
                DateRange.empty
              else
                let
                  val g1 = CivilDate.toRataDie (CivilDate.fromYmd {year = ay, month = month, day = 1})
                  val g2 = CivilDate.toRataDie (CivilDate.fromYmd {year = ay, month = month, day = CivilDate.daysInMonth (ay, month)})
                  val lo = Int.max (g1, cutRd)
                  val hi = Int.min (g2, maxRd)
                in
                  if lo <= hi then DateRange.closed (CivilDate.fromRataDie lo, CivilDate.fromRataDie hi)
                  else DateRange.empty
                end
            val combined = DateRange.hull (jSpan, gSpan)
          in
            DateRange.bounds combined
          end

  (* ---- 4. IsoWeek ---- *)

  fun isoWeekFromRd rd =
    let
      val {weekYear, week, weekday} = CivilDate.toIsoWeek (CivilDate.fromRataDie rd)
      val (era, year) = signedToEraYear weekYear
    in
      {
        system = IsoWeek,
        era = era,
        year = year,
        month = week,
        isLeapMonth = false,
        day = CivilDate.weekdayToIso weekday
      }
    end

  fun isoWeekToRdOpt (era, year, month, isLeapMonth, day) =
    if isLeapMonth orelse not (signedEraYearValid (era, year)) then NONE
    else if day < 1 orelse day > 7 then NONE
    else if year < minYear - 1 orelse year > maxYear + 1 then NONE
    else if month < 1 orelse month > CivilDate.isoWeeksInYear year then NONE
    else
      (SOME (CivilDate.toRataDie (CivilDate.fromIsoWeek {
         weekYear = year,
         week = month,
         weekday = CivilDate.weekdayFromIso day
       }))
       handle CivilDate.CalendarError _ => NONE)

  (* ---- 5. Corporate Fiscal (Monthly & Retail 4-4-5) ---- *)

  fun validateFiscalMonthly {startMonth, labelByEndYear = _} =
    if startMonth < 1 orelse startMonth > 12 then
      calErr ("invalid FiscalMonthly startMonth " ^ Int.toString startMonth)
    else ()

  fun validateFiscal445 {pattern = (w1, w2, w3), endMonth, lastWeekday = _} =
    if endMonth < 1 orelse endMonth > 12 then
      calErr ("invalid FiscalRetail445 endMonth " ^ Int.toString endMonth)
    else if w1 <= 0 orelse w2 <= 0 orelse w3 <= 0 orelse w1 + w2 + w3 <> 13 then
      calErr "FiscalRetail445 pattern must be three positive week counts summing to 13"
    else ()

  fun fiscalMonthlyStartGregYear ({startMonth, labelByEndYear}, fy) =
    if startMonth = 1 orelse not labelByEndYear then fy else fy - 1

  fun fiscalMonthlyToGregYm (cfg as {startMonth, labelByEndYear = _}, fy, fm) =
    let
      val gyStart = fiscalMonthlyStartGregYear (cfg, fy)
      val totalM = (startMonth - 1) + (fm - 1)
    in
      (gyStart + totalM div 12, (totalM mod 12) + 1)
    end

  fun fiscalMonthlyFromRd (cfg as {startMonth, labelByEndYear}) rd =
    let
      val () = validateFiscalMonthly cfg
      val {year = gy, month = gm, day = gd} = CivilDate.toYmd (CivilDate.fromRataDie rd)
      val fm = ((gm - startMonth) mod 12) + 1
      val gyStart = if gm >= startMonth then gy else gy - 1
      val fy = if startMonth = 1 orelse not labelByEndYear then gyStart else gyStart + 1
      val (era, year) = signedToEraYear fy
    in
      {
        system = Fiscal (FiscalMonthly cfg),
        era = era,
        year = year,
        month = fm,
        isLeapMonth = false,
        day = gd
      }
    end

  fun fiscalMonthlyToRdOpt (cfg as {startMonth, labelByEndYear = _}) (era, year, month, isLeapMonth, day) =
    let
      val () = validateFiscalMonthly cfg
    in
      if isLeapMonth orelse not (signedEraYearValid (era, year)) orelse month < 1 orelse month > 12 then
        NONE
      else if year < minYear - 2 orelse year > maxYear + 2 then
        NONE
      else
        let
          val (gy, gm) = fiscalMonthlyToGregYm (cfg, year, month)
        in
          Option.map CivilDate.toRataDie (CivilDate.fromYmdOpt {year = gy, month = gm, day = day})
        end
    end

  (* Retail 4-4-5: fiscal year `fy` ends on the last occurrence of `lastWeekday` in `(fy, endMonth)`. *)
  fun fiscal445YearEndRd ({pattern = _, endMonth, lastWeekday}, fy) =
    let
      val dim = CivilDate.daysInMonth (fy, endMonth)
      val eomRd = gregYmdToRdRaw (fy, endMonth, dim)
      val eomIso = ((eomRd - 1) mod 7) + 1
      val targetIso = CivilDate.weekdayToIso lastWeekday
      val delta = (eomIso - targetIso) mod 7
    in
      eomRd - delta
    end

  fun fiscal445YearBounds (cfg, fy) =
    let
      val endRd = fiscal445YearEndRd (cfg, fy)
      val prevEndRd = fiscal445YearEndRd (cfg, fy - 1)
    in
      (prevEndRd + 1, endRd)
    end

  fun fiscal445IsLeap (cfg, fy) =
    let
      val (s, e) = fiscal445YearBounds (cfg, fy)
    in
      e - s + 1 = 371
    end

  fun fiscal445MonthDays (cfg as {pattern = (w1, w2, w3), ...}, fy, fm) =
    let
      val baseWeeks =
        case (fm - 1) mod 3 of
          0 => w1
        | 1 => w2
        | _ => w3
      val extra = if fm = 12 andalso fiscal445IsLeap (cfg, fy) then 1 else 0
    in
      7 * (baseWeeks + extra)
    end

  fun fiscal445FromRd (cfg as {pattern = _, endMonth = _, lastWeekday = _}) rd =
    let
      val () = validateFiscal445 cfg
      val {year = gy, ...} = CivilDate.toYmd (CivilDate.fromRataDie rd)
      fun findFy y =
        let
          val (s, e) = fiscal445YearBounds (cfg, y)
        in
          if rd < s then findFy (y - 1)
          else if rd > e then findFy (y + 1)
          else (y, s)
        end
      val (fy, startRd) = findFy gy
      val off = rd - startRd
      fun findMonth (fm, rem) =
        let
          val len = fiscal445MonthDays (cfg, fy, fm)
        in
          if rem < len then (fm, rem + 1)
          else findMonth (fm + 1, rem - len)
        end
      val (fm, fd) = findMonth (1, off)
      val (era, year) = signedToEraYear fy
    in
      {
        system = Fiscal (FiscalRetail445 cfg),
        era = era,
        year = year,
        month = fm,
        isLeapMonth = false,
        day = fd
      }
    end

  fun fiscal445ToRdOpt cfg (era, year, month, isLeapMonth, day) =
    let
      val () = validateFiscal445 cfg
    in
      if isLeapMonth orelse not (signedEraYearValid (era, year)) orelse month < 1 orelse month > 12 then
        NONE
      else if year < minYear - 2 orelse year > maxYear + 2 then
        NONE
      else
        let
          val (startRd, _) = fiscal445YearBounds (cfg, year)
          val mLen = fiscal445MonthDays (cfg, year, month)
        in
          if day < 1 orelse day > mLen then NONE
          else
            let
              fun sumPrev (m, acc) =
                if m >= month then acc
                else sumPrev (m + 1, acc + fiscal445MonthDays (cfg, year, m))
              val rd = startRd + sumPrev (1, 0) + (day - 1)
            in
              if rd < minRd orelse rd > maxRd then NONE else SOME rd
            end
        end
    end

  (* ---- 6. Hebrew (Dershowitz & Reingold Ch. 8: Molad + 4 Dehiyyot) ---- *)

  fun hebrewIsLeapAstro y = ((7 * (y mod 19) + 1) mod 19) < 7

  val big19 = IntInf.fromInt 19
  val big235 = IntInf.fromInt 235
  val big234 = IntInf.fromInt 234
  val big5604 = IntInf.fromInt 5604
  val big13753 = IntInf.fromInt 13753
  val big25920 = IntInf.fromInt 25920
  val big29 = IntInf.fromInt 29
  val bigHebrewEpoch = IntInf.fromInt hebrewEpochRd

  fun hebrewNewYearRdBig y =
    let
      val yBig = IntInf.fromInt y
      val months = IntInf.div (IntInf.- (IntInf.* (big235, yBig), big234), big19)
      val totalParts = IntInf.+ (big5604, IntInf.* (big13753, months))
      val (extraDays, p0Big) = IntInf.divMod (totalParts, big25920)
      val day = IntInf.+ (IntInf.* (big29, months), extraDays)
      val p0 = IntInf.toInt p0Big
      val baseRd = IntInf.+ (bigHebrewEpoch, day)
      val wd = IntInf.toInt (IntInf.mod (baseRd, IntInf.fromInt 7))
      val postpone =
        if p0 >= 19440 then
          let
            val wd2 = (wd + 1) mod 7
          in
            if wd2 = 0 orelse wd2 = 3 orelse wd2 = 5 then 2 else 1
          end
        else if not (hebrewIsLeapAstro y) andalso wd = 2 andalso p0 >= 9924 then
          2
        else if hebrewIsLeapAstro (y - 1) andalso wd = 1 andalso p0 >= 16789 then
          1
        else if wd = 0 orelse wd = 3 orelse wd = 5 then
          1
        else
          0
    in
      IntInf.+ (baseRd, IntInf.fromInt postpone)
    end

  fun hebrewNewYearRd y =
    if y >= ~10000000 andalso y <= 10000000 then
      let
        val months = (235 * y - 234) div 19
        val totalParts = 5604 + 13753 * months
        val day = 29 * months + totalParts div 25920
        val p0 = totalParts mod 25920
        val baseRd = hebrewEpochRd + day
        val wd = baseRd mod 7
        val postpone =
          if p0 >= 19440 then
            let
              val wd2 = (wd + 1) mod 7
            in
              if wd2 = 0 orelse wd2 = 3 orelse wd2 = 5 then 2 else 1
            end
          else if not (hebrewIsLeapAstro y) andalso wd = 2 andalso p0 >= 9924 then
            2
          else if hebrewIsLeapAstro (y - 1) andalso wd = 1 andalso p0 >= 16789 then
            1
          else if wd = 0 orelse wd = 3 orelse wd = 5 then
            1
          else
            0
      in
        baseRd + postpone
      end
    else
      IntInf.toInt (hebrewNewYearRdBig y)

  fun hebrewYearLength y =
    IntInf.toInt (IntInf.- (hebrewNewYearRdBig (y + 1), hebrewNewYearRdBig y))

  (* Ecclesiastical month numbering: 1=Nisan..6=Elul, 7=Tishrei..12=Adar/AdarI, 13=AdarII (leap). *)
  fun hebrewMonthSeq y =
    if hebrewIsLeapAstro y then [7, 8, 9, 10, 11, 12, 13, 1, 2, 3, 4, 5, 6]
    else [7, 8, 9, 10, 11, 12, 1, 2, 3, 4, 5, 6]

  fun hebrewDaysInMonthAstro (y, m, isLeapMonth) =
    if m = 13 then
      if isLeapMonth andalso hebrewIsLeapAstro y then 29
      else calErr "Hebrew month 13 (Adar II) requires a leap year with isLeapMonth = true"
    else if isLeapMonth then
      calErr "Hebrew isLeapMonth is true only for month 13 (Adar II)"
    else
      case m of
        1 => 30
      | 2 => 29
      | 3 => 30
      | 4 => 29
      | 5 => 30
      | 6 => 29
      | 7 => 30
      | 8 => if hebrewYearLength y mod 10 = 5 then 30 else 29
      | 9 => if hebrewYearLength y mod 10 = 3 then 29 else 30
      | 10 => 29
      | 11 => 30
      | 12 => if hebrewIsLeapAstro y then 30 else 29
      | _ => calErr ("invalid Hebrew month " ^ Int.toString m)

  fun hebrewFromRd rd =
    let
      val approxY =
        IntInf.toInt (
          IntInf.div (
            IntInf.* (IntInf.- (IntInf.fromInt rd, bigHebrewEpoch), IntInf.fromInt 98496),
            IntInf.fromInt 35975351)) + 1
      fun refine y =
        if hebrewNewYearRd (y + 1) <= rd then refine (y + 1)
        else if hebrewNewYearRd y > rd then refine (y - 1)
        else y
      val ay = refine approxY
      val ny = hebrewNewYearRd ay
      val off = rd - ny
      fun walk ([], _) = calErr "Hebrew internal month walk overflow"
        | walk (m :: rest, rem) =
            let
              val lp = (m = 13)
              val len = hebrewDaysInMonthAstro (ay, m, lp)
            in
              if rem < len then (m, lp, rem + 1)
              else walk (rest, rem - len)
            end
      val (month, isLeapMonth, day) = walk (hebrewMonthSeq ay, off)
      val (era, year) = astroToEraYear ay
    in
      {
        system = Hebrew,
        era = era,
        year = year,
        month = month,
        isLeapMonth = isLeapMonth,
        day = day
      }
    end

  fun hebrewToRdOpt (era, year, month, isLeapMonth, day) =
    case eraYearToAstro (era, year) of
      NONE => NONE
    | SOME ay =>
        if ay < minYear - 5000 orelse ay > maxYear + 5000 then NONE
        else if month = 13 andalso not (isLeapMonth andalso hebrewIsLeapAstro ay) then NONE
        else if month <> 13 andalso (isLeapMonth orelse month < 1 orelse month > 12) then NONE
        else
          let
            val mLen = hebrewDaysInMonthAstro (ay, month, isLeapMonth)
          in
            if day < 1 orelse day > mLen then NONE
            else
              let
                fun sumBefore ([], _) = calErr "Hebrew month missing from sequence"
                  | sumBefore (m :: rest, acc) =
                      if m = month then acc
                      else sumBefore (rest, acc + hebrewDaysInMonthAstro (ay, m, m = 13))
                val rdBig = IntInf.+ (hebrewNewYearRdBig ay, IntInf.fromInt (sumBefore (hebrewMonthSeq ay, 0) + day - 1))
              in
                if IntInf.< (rdBig, IntInf.fromInt minRd) orelse IntInf.> (rdBig, IntInf.fromInt maxRd) then NONE
                else SOME (IntInf.toInt rdBig)
              end
          end

  (* ---- 7. Islamic Tabular Civil (IIa) & Astronomical (IIc) ---- *)

  fun islamicTabularIsLeapAstro y = ((11 * (y mod 30) + 14) mod 30) < 11

  fun islamicTabularDaysInMonthAstro (y, m) =
    if m < 1 orelse m > 12 then calErr ("invalid Islamic month " ^ Int.toString m)
    else if m mod 2 = 1 then 30
    else if m = 12 andalso islamicTabularIsLeapAstro y then 30
    else 29

  fun islamicTabularToRdBig (epochRd, y, m, d) =
    let
      val yBig = IntInf.fromInt y
      val leapDays = IntInf.div (IntInf.+ (IntInf.fromInt 3, IntInf.* (IntInf.fromInt 11, yBig)), IntInf.fromInt 30)
      val yearDays = IntInf.* (IntInf.fromInt 354, IntInf.- (yBig, IntInf.fromInt 1))
      val monthDays = IntInf.fromInt (29 * (m - 1) + m div 2)
    in
      IntInf.+ (
        IntInf.+ (IntInf.fromInt (epochRd - 1), IntInf.+ (yearDays, leapDays)),
        IntInf.+ (monthDays, IntInf.fromInt d))
    end

  fun islamicTabularFromRd (sys, epochRd) rd =
    let
      val diffBig = IntInf.- (IntInf.fromInt rd, IntInf.fromInt epochRd)
      val y0 =
        IntInf.toInt (
          IntInf.div (
            IntInf.+ (IntInf.* (IntInf.fromInt 30, diffBig), IntInf.fromInt 10646),
            IntInf.fromInt 10631))
      val rdBig = IntInf.fromInt rd
      fun refineY y =
        if IntInf.<= (islamicTabularToRdBig (epochRd, y + 1, 1, 1), rdBig) then refineY (y + 1)
        else if IntInf.> (islamicTabularToRdBig (epochRd, y, 1, 1), rdBig) then refineY (y - 1)
        else y
      val ay = refineY y0
      val yStart = IntInf.toInt (islamicTabularToRdBig (epochRd, ay, 1, 1))
      val prior = rd - yStart
      val m0 = Int.min (12, Int.max (1, (prior * 11 + 330) div 325))
      fun refineM m =
        let
          val ms = yStart + 29 * (m - 1) + m div 2
        in
          if m > 1 andalso ms > rd then refineM (m - 1)
          else if m < 12 andalso (yStart + 29 * m + (m + 1) div 2) <= rd then refineM (m + 1)
          else (m, rd - ms + 1)
        end
      val (month, day) = refineM m0
      val (era, year) = astroToEraYear ay
    in
      {
        system = sys,
        era = era,
        year = year,
        month = month,
        isLeapMonth = false,
        day = day
      }
    end

  fun islamicTabularToRdOpt epochRd (era, year, month, isLeapMonth, day) =
    if isLeapMonth orelse month < 1 orelse month > 12 then NONE
    else
      case eraYearToAstro (era, year) of
        NONE => NONE
      | SOME ay =>
          if day < 1 orelse day > islamicTabularDaysInMonthAstro (ay, month) then NONE
          else
            let
              val rdBig = islamicTabularToRdBig (epochRd, ay, month, day)
            in
              if IntInf.< (rdBig, IntInf.fromInt minRd) orelse IntInf.> (rdBig, IntInf.fromInt maxRd) then NONE
              else SOME (IntInf.toInt rdBig)
            end

  (* ---- 8. Islamic Umm al-Qura (Official 1300..1600 AH table + Mecca Meeus fallback) ---- *)

  val uaqMinYear = 1300
  val uaqMaxYear = 1600
  val uaqStartRd = 687337 (* 1882-11-12 = 1300-01-01 AH *)
  val uaqLunation1300 = ~1449

  (* 12-bit month-length bitmasks for 1300..1600 AH (bit m-1 set iff month m has 30 days).
     Matches ICU 74 islamic-umalqura day-for-day across all 301 Hijri years. *)
  val uaqMasks : int vector = Vector.fromList [
    0x555, 0x2ab, 0x937, 0x2b6, 0x576, 0x36c, 0xb55, 0xaaa, 0x956, 0x49e,
    0x95d, 0x2ba, 0x5b5, 0x3aa, 0xb4b, 0xa96, 0x52e, 0x2ad, 0x56d, 0xb5a,
    0x752, 0xf25, 0xe8a, 0xd16, 0xa56, 0xab5, 0x6b4, 0xda9, 0xb92, 0xb25,
    0x64b, 0xa9b, 0x35a, 0x6d9, 0x5d4, 0xda5, 0xd4a, 0xa95, 0x536, 0x975,
    0x2f4, 0x6e9, 0x6d4, 0x6a9, 0x535, 0x25d, 0x4bd, 0x9ba, 0x3b4, 0xb69,
    0xb2a, 0xa55, 0x4ad, 0xa5d, 0x2da, 0x6d9, 0xeaa, 0xe94, 0xd2a, 0xc56,
    0x4ae, 0xa6d, 0x56a, 0xd55, 0xd4a, 0xa93, 0x52b, 0xa5b, 0x53a, 0x6b5,
    0xea9, 0xd52, 0xd29, 0xa55, 0x4ad, 0x56d, 0xaea, 0x6e4, 0xed1, 0xda2,
    0xaaa, 0x95a, 0x2da, 0x5b9, 0xbb2, 0x764, 0x6c9, 0x555, 0x2ab, 0x4db,
    0xaba, 0x5b4, 0xda9, 0xd52, 0xaa5, 0x92d, 0x26d, 0x8ed, 0x2da, 0xad5,
    0xaa5, 0xa4b, 0x497, 0x937, 0x2b6, 0x975, 0xd69, 0xd52, 0xc95, 0x92b,
    0x25b, 0x4db, 0x9d5, 0x5d2, 0xda5, 0xd4a, 0xa95, 0x54d, 0xaad, 0x3aa,
    0xbd2, 0xbc4, 0xb89, 0xa95, 0x52d, 0x5ad, 0xb6a, 0x6d4, 0xdc9, 0xd92,
    0xaa6, 0x956, 0x2ae, 0x56d, 0x36a, 0xb55, 0xaaa, 0x94d, 0x49d, 0x95d,
    0x2ba, 0x5b5, 0x5aa, 0xd55, 0xa9a, 0x92e, 0x26e, 0x55d, 0xada, 0x6d4,
    0x6a5, 0xb27, 0xa4d, 0x4ad, 0x56d, 0xb5a, 0x754, 0xf49, 0xe92, 0xd26,
    0xa56, 0x356, 0x6b5, 0xbaa, 0xb92, 0xb25, 0x68b, 0xa9b, 0x55a, 0xada,
    0x5b4, 0xda9, 0xb52, 0xa9a, 0x536, 0x276, 0x575, 0xaf2, 0x6d4, 0x6a9,
    0x555, 0x2ad, 0x4bd, 0x9ba, 0x574, 0xb69, 0xb52, 0xa95, 0x52d, 0xa5d,
    0x4da, 0xad9, 0x6b2, 0xe95, 0xe2a, 0xc96, 0x92e, 0xaad, 0x56a, 0xd65,
    0xd4a, 0xd15, 0x62b, 0xc5b, 0x53a, 0x6b5, 0xdb2, 0xd64, 0xd29, 0xa55,
    0x4ad, 0x96d, 0xaea, 0x6e8, 0xed1, 0xda4, 0xd4a, 0xa6a, 0x2da, 0x5b9,
    0xb72, 0xb68, 0x6d1, 0x655, 0x4ab, 0x95b, 0x2ba, 0x5b5, 0xda9, 0xd52,
    0xca6, 0x94e, 0x46e, 0x95d, 0x4da, 0xad5, 0xaaa, 0xa4d, 0x49b, 0x937,
    0x4b6, 0x975, 0xd6a, 0xd52, 0xaa5, 0x94b, 0x2ab, 0x55b, 0xad9, 0x5d2,
    0xdc5, 0xd92, 0xb25, 0x555, 0xab5, 0x5b4, 0xba9, 0x7a2, 0x745, 0x593,
    0xaab, 0x4d6, 0x9d6, 0x5d2, 0xba5, 0xb4a, 0xa95, 0x4ad, 0x15d, 0x2dd,
    0x9da, 0x5b4, 0x5a9, 0x52d, 0x25b, 0x8b7, 0x176, 0x56d, 0xb6a, 0xaca,
    0xa96, 0x52b, 0x15b, 0x2bb, 0x5b6, 0xdaa, 0xb94, 0xd46, 0xa8d, 0x52d,
    0xa9d, 0x55a, 0x755, 0x749, 0xf13, 0xe4a, 0xa96, 0x556, 0x6b5, 0xbaa,
    0xb94
  ]

  fun uaqMaskMonthDays (mask, m) =
    let
      val bit = Word.andb (Word.>> (Word.fromInt mask, Word.fromInt (m - 1)), 0w1)
    in
      if bit = 0w1 then 30 else 29
    end

  fun uaqMaskYearDays mask =
    let
      fun go (m, acc) = if m > 12 then acc else go (m + 1, acc + uaqMaskMonthDays (mask, m))
    in
      go (1, 0)
    end

  val uaqYearStarts : int vector =
    let
      val n = Vector.length uaqMasks
      fun build (i, cur, acc) =
        if i >= n then Vector.fromList (List.rev (cur :: acc))
        else build (i + 1, cur + uaqMaskYearDays (Vector.sub (uaqMasks, i)), cur :: acc)
    in
      build (0, uaqStartRd, [])
    end

  val uaqAfterEndRd = Vector.sub (uaqYearStarts, Vector.length uaqMasks) (* 794002 = 1601-01-01 AH *)

  (* Pure-SML Meeus Mecca sunset-conjunction fallback outside 1300..1600 AH. *)
  fun meccaMonthStartRd k =
    let
      val jde = CalAstro.newMoonJdeForK k
      val jdUt = CalAstro.jdeToUt jde
      val d0 = CalAstro.jdUtToRdFloor jdUt
      fun stepUp (n, d) =
        if n <= 0 then d
        else if CalAstro.sunsetJdUt (d, 21.4225, 39.8262) < jdUt then stepUp (n - 1, d + 1)
        else d
      fun stepDown (n, d) =
        if n <= 0 then d
        else if CalAstro.sunsetJdUt (d - 1, 21.4225, 39.8262) >= jdUt then stepDown (n - 1, d - 1)
        else d
    in
      stepDown (8, stepUp (8, d0)) + 1
    end

  fun uaqMonthStartRd (hy, hm) =
    if hy >= uaqMinYear andalso hy <= uaqMaxYear then
      let
        val idx = hy - uaqMinYear
        val yStart = Vector.sub (uaqYearStarts, idx)
        val mask = Vector.sub (uaqMasks, idx)
        fun sumPrev (m, acc) =
          if m >= hm then acc
          else sumPrev (m + 1, acc + uaqMaskMonthDays (mask, m))
      in
        yStart + sumPrev (1, 0)
      end
    else if hy = uaqMaxYear + 1 andalso hm = 1 then
      uaqAfterEndRd
    else if hy >= ~4000 andalso hy <= 12000 then
      let
        val k = uaqLunation1300 + (hy - uaqMinYear) * 12 + (hm - 1)
      in
        meccaMonthStartRd k
      end
    else
      IntInf.toInt (islamicTabularToRdBig (islamicCivilEpochRd, hy, hm, 1))

  fun uaqYearStartRd hy = uaqMonthStartRd (hy, 1)

  fun uaqDaysInMonthAstro (hy, hm) =
    if hm < 1 orelse hm > 12 then calErr ("invalid Islamic Umm al-Qura month " ^ Int.toString hm)
    else if hy >= uaqMinYear andalso hy <= uaqMaxYear then
      uaqMaskMonthDays (Vector.sub (uaqMasks, hy - uaqMinYear), hm)
    else
      let
        val (ny, nm) = if hm = 12 then (hy + 1, 1) else (hy, hm + 1)
      in
        uaqMonthStartRd (ny, nm) - uaqMonthStartRd (hy, hm)
      end

  fun uaqIsLeapAstro hy =
    if hy >= uaqMinYear andalso hy <= uaqMaxYear then
      uaqMaskYearDays (Vector.sub (uaqMasks, hy - uaqMinYear)) = 355
    else if hy >= ~4000 andalso hy <= 12000 then
      uaqYearStartRd (hy + 1) - uaqYearStartRd hy = 355
    else
      islamicTabularIsLeapAstro hy

  fun uaqFromRd rd =
    if rd >= uaqStartRd andalso rd < uaqAfterEndRd then
      let
        val idx = BinarySearch.partitionPoint (fn i => Vector.sub (uaqYearStarts, i) <= rd) (1, Vector.length uaqMasks) - 1
        val hy = uaqMinYear + idx
        val mask = Vector.sub (uaqMasks, idx)
        val off = rd - Vector.sub (uaqYearStarts, idx)
        fun walk (m, rem) =
          let
            val len = uaqMaskMonthDays (mask, m)
          in
            if rem < len then (m, rem + 1)
            else walk (m + 1, rem - len)
          end
        val (month, day) = walk (1, off)
      in
        {system = IslamicUmmAlQura, era = 1, year = hy, month = month, isLeapMonth = false, day = day}
      end
    else
      let
        val approxY =
          IntInf.toInt (
            IntInf.div (
              IntInf.+ (IntInf.* (IntInf.fromInt 30, IntInf.- (IntInf.fromInt rd, IntInf.fromInt islamicCivilEpochRd)), IntInf.fromInt 10646),
              IntInf.fromInt 10631))
        fun refineY y =
          if uaqYearStartRd (y + 1) <= rd then refineY (y + 1)
          else if uaqYearStartRd y > rd then refineY (y - 1)
          else y
        val hy = refineY approxY
        fun walkMonth m =
          if m = 12 then (12, rd - uaqMonthStartRd (hy, 12) + 1)
          else if uaqMonthStartRd (hy, m + 1) > rd then (m, rd - uaqMonthStartRd (hy, m) + 1)
          else walkMonth (m + 1)
        val (month, day) = walkMonth 1
        val (era, year) = astroToEraYear hy
      in
        {system = IslamicUmmAlQura, era = era, year = year, month = month, isLeapMonth = false, day = day}
      end

  fun uaqToRdOpt (era, year, month, isLeapMonth, day) =
    if isLeapMonth orelse month < 1 orelse month > 12 then NONE
    else
      case eraYearToAstro (era, year) of
        NONE => NONE
      | SOME hy =>
          if hy < ~1100000000 orelse hy > 1100000000 then NONE
          else
            let
              val dim = uaqDaysInMonthAstro (hy, month)
            in
              if day < 1 orelse day > dim then NONE
              else
                let
                  val rd = uaqMonthStartRd (hy, month) + (day - 1)
                in
                  if rd < minRd orelse rd > maxRd then NONE else SOME rd
                end
            end

  (* ---- 9. Persian Arithmetic (33-year cycle) & Persian Astronomical (Tehran 52.5 deg E) ---- *)

  fun persianArithYearStartRdBig y =
    let
      val yBig = IntInf.fromInt y
      val leapDays = IntInf.div (IntInf.+ (IntInf.* (IntInf.fromInt 8, yBig), IntInf.fromInt 21), IntInf.fromInt 33)
    in
      IntInf.+ (
        IntInf.fromInt persianEpochRd,
        IntInf.+ (IntInf.* (IntInf.fromInt 365, IntInf.- (yBig, IntInf.fromInt 1)), leapDays))
    end

  fun persianArithYearStartRd y = IntInf.toInt (persianArithYearStartRdBig y)

  fun persianArithIsLeapAstro y = ((8 * (y mod 33) + 21) mod 33) >= 25

  fun persianAstroYearStartRd y =
    if y < ~4000 orelse y > 10000 then
      persianArithYearStartRd y
    else
      let
        val gy = y + 621
        val guessRd = CivilDate.toRataDie (CivilDate.fromYmd {year = gy, month = 3, day = 20})
        val eqJde = CalAstro.solarLongitudeNear (CalAstro.rdToJdUt guessRd, 0.0)
        val eqJdUt = CalAstro.jdeToUt eqJde
        val r0 = CalAstro.jdUtToRdFloor eqJdUt
        fun stepUp (n, r) =
          if n <= 0 then r
          else if CalAstro.trueNoonJdUt (r, 52.5) < eqJdUt then stepUp (n - 1, r + 1)
          else r
        fun stepDown (n, r) =
          if n <= 0 then r
          else if CalAstro.trueNoonJdUt (r - 1, 52.5) >= eqJdUt then stepDown (n - 1, r - 1)
          else r
      in
        stepDown (8, stepUp (8, r0))
      end

  fun persianAstroIsLeapAstro y =
    if y < ~4000 orelse y > 10000 then persianArithIsLeapAstro y
    else persianAstroYearStartRd (y + 1) - persianAstroYearStartRd y = 366

  fun persianMonthOffset m =
    if m <= 7 then 31 * (m - 1) else 186 + 30 * (m - 7)

  fun persianDaysInMonth (isLeap, m) =
    if m < 1 orelse m > 12 then calErr ("invalid Persian month " ^ Int.toString m)
    else if m <= 6 then 31
    else if m <= 11 then 30
    else if isLeap then 30
    else 29

  fun persianFromRd (sys, yearStartFn) rd =
    let
      val {year = gy, ...} = CivilDate.toYmd (CivilDate.fromRataDie rd)
      fun refine y =
        if yearStartFn (y + 1) <= rd then refine (y + 1)
        else if yearStartFn y > rd then refine (y - 1)
        else y
      val ay = refine (gy - 621)
      val off = rd - yearStartFn ay
      val (month, day) =
        if off < 186 then
          (off div 31 + 1, off mod 31 + 1)
        else
          let
            val r = off - 186
          in
            (7 + r div 30, r mod 30 + 1)
          end
      val (era, year) = astroToEraYear ay
    in
      {system = sys, era = era, year = year, month = month, isLeapMonth = false, day = day}
    end

  fun persianToRdOpt (yearStartBigFn, isLeapFn) (era, year, month, isLeapMonth, day) =
    if isLeapMonth orelse month < 1 orelse month > 12 then NONE
    else
      case eraYearToAstro (era, year) of
        NONE => NONE
      | SOME ay =>
          if ay < minYear - 5000 orelse ay > maxYear + 5000 then NONE
          else
            let
              val dim = persianDaysInMonth (isLeapFn ay, month)
            in
              if day < 1 orelse day > dim then NONE
              else
                let
                  val rdBig = IntInf.+ (yearStartBigFn ay, IntInf.fromInt (persianMonthOffset month + day - 1))
                in
                  if IntInf.< (rdBig, IntInf.fromInt minRd) orelse IntInf.> (rdBig, IntInf.fromInt maxRd) then NONE
                  else SOME (IntInf.toInt rdBig)
                end
            end

  (* ---- 10. Chinese Lunisolar (Pure-SML Meeus Dongzhi-anchored Sui) ---- *)

  val chineseMinGregYear = ~5000
  val chineseMaxGregYear = 15000

  (* Standard China time: UTC+8 from 1929 onward, Beijing LMT (116 deg 25' E) before 1929. *)
  fun chineseTzHoursForGregYear gy =
    if gy >= 1929 then 8.0 else (116.0 + 25.0 / 60.0) / 15.0

  fun chineseJdeToLocalRd jde =
    let
      val jdUt = CalAstro.jdeToUt jde
      val approxRd = CalAstro.jdUtToRdFloor (jdUt + 8.0 / 24.0)
      val {year = gy, ...} = CivilDate.toYmd (clampRd approxRd)
      val tz = chineseTzHoursForGregYear gy
    in
      CalAstro.jdUtToRdFloor (jdUt + tz / 24.0)
    end

  fun chineseWinterSolsticeRd gy =
    let
      val guessRd = CivilDate.toRataDie (CivilDate.fromYmd {year = gy, month = 12, day = 21})
      val wsJde = CalAstro.solarLongitudeNear (CalAstro.rdToJdUt guessRd, 270.0)
    in
      chineseJdeToLocalRd wsJde
    end

  fun chineseNewMoonKOnOrBeforeRd targetRd =
    let
      val k0 = CalAstro.newMoonKApprox (CalAstro.rdToJdUt targetRd + 0.5)
      fun stepDown (n, k) =
        if n <= 0 then k
        else if chineseJdeToLocalRd (CalAstro.newMoonJdeForK k) > targetRd then stepDown (n - 1, k - 1)
        else k
      fun stepUp (n, k) =
        if n <= 0 then k
        else if chineseJdeToLocalRd (CalAstro.newMoonJdeForK (k + 1)) <= targetRd then stepUp (n - 1, k + 1)
        else k
    in
      stepUp (12, stepDown (12, k0))
    end

  fun chineseMajorSolarTermAtRd rd =
    let
      val {year = gy, ...} = CivilDate.toYmd (clampRd rd)
      val tz = chineseTzHoursForGregYear gy
      val jdUt = CalAstro.rdToJdUt rd - tz / 24.0
      val jde = CalAstro.utToJde jdUt
      val lon = CalAstro.solarLongitudeDeg jde
    in
      Real.floor (lon / 30.0) mod 12
    end

  (* A Chinese month entry: {cy, month, isLeap, firstRd, lastRd} where `cy` is Gregorian-aligned Chinese year. *)
  type chinese_month_info = {
    cy : int,
    month : int,
    isLeap : bool,
    firstRd : int,
    lastRd : int
  }

  (* Build all 12 or 13 lunations in the Sui from Dongzhi(gy-1) through Dongzhi(gy). *)
  fun chineseBuildSui gy : chinese_month_info list =
    let
      val wsPrev = chineseWinterSolsticeRd (gy - 1)
      val wsCurr = chineseWinterSolsticeRd gy
      val k0 = chineseNewMoonKOnOrBeforeRd wsPrev
      val k1 = chineseNewMoonKOnOrBeforeRd wsCurr
      val n = k1 - k0
      val rds = Vector.tabulate (n + 1, fn i => chineseJdeToLocalRd (CalAstro.newMoonJdeForK (k0 + i)))
      val leapIdxOpt =
        if n = 13 then
          let
            fun findNoZq i =
              if i >= n then NONE
              else if chineseMajorSolarTermAtRd (Vector.sub (rds, i)) = chineseMajorSolarTermAtRd (Vector.sub (rds, i + 1)) then
                SOME i
              else
                findNoZq (i + 1)
          in
            findNoZq 1
          end
        else
          NONE
      fun build (i, curCy, curM, acc) =
        if i >= n then List.rev acc
        else
          let
            val r1 = Vector.sub (rds, i)
            val r2 = Vector.sub (rds, i + 1) - 1
          in
            case leapIdxOpt of
              SOME li =>
                if i = li then
                  build (i + 1, curCy, curM, {cy = curCy, month = curM, isLeap = true, firstRd = r1, lastRd = r2} :: acc)
                else if i = 0 then
                  build (1, gy - 1, 11, [{cy = gy - 1, month = 11, isLeap = false, firstRd = r1, lastRd = r2}])
                else
                  let
                    val (nextCy, nextM) = if curM = 12 then (curCy + 1, 1) else (curCy, curM + 1)
                  in
                    build (i + 1, nextCy, nextM, {cy = nextCy, month = nextM, isLeap = false, firstRd = r1, lastRd = r2} :: acc)
                  end
            | NONE =>
                if i = 0 then
                  build (1, gy - 1, 11, [{cy = gy - 1, month = 11, isLeap = false, firstRd = r1, lastRd = r2}])
                else
                  let
                    val (nextCy, nextM) = if curM = 12 then (curCy + 1, 1) else (curCy, curM + 1)
                  in
                    build (i + 1, nextCy, nextM, {cy = nextCy, month = nextM, isLeap = false, firstRd = r1, lastRd = r2} :: acc)
                  end
          end
    in
      build (0, gy - 1, 11, [])
    end

  fun chineseYearMonths cy : chinese_month_info list =
    if cy < chineseMinGregYear orelse cy > chineseMaxGregYear then
      calErr "Chinese year outside astronomical range"
    else
      let
        val s1 = List.filter (fn m => #cy m = cy) (chineseBuildSui cy)
        val s2 = List.filter (fn m => #cy m = cy) (chineseBuildSui (cy + 1))
      in
        s1 @ s2
      end

  fun chineseCyToCycleYear cy =
    let
      val absY = cy + 2637
      val cycle = ((absY - 1) div 60) + 1
      val yearInCycle = ((absY - 1) mod 60) + 1
    in
      (cycle, yearInCycle)
    end

  fun chineseCycleYearToCy (era, year) =
    if year < 1 orelse year > 60 orelse era < ~100 orelse era > 400 then NONE
    else
      let
        val cy = (era - 1) * 60 + year - 2637
      in
        if cy < chineseMinGregYear orelse cy > chineseMaxGregYear then NONE
        else SOME cy
      end

  fun chineseFromRd rd =
    let
      val {year = gy, ...} = CivilDate.toYmd (CivilDate.fromRataDie rd)
      val () =
        if gy < chineseMinGregYear orelse gy > chineseMaxGregYear then
          calErr "Chinese date outside astronomical range"
        else ()
      fun searchMonths [] = NONE
        | searchMonths (m :: rest) =
            if rd >= #firstRd m andalso rd <= #lastRd m then SOME m
            else searchMonths rest
      val found =
        case searchMonths (chineseBuildSui gy) of
          SOME m => m
        | NONE =>
            (case searchMonths (chineseBuildSui (gy + 1)) of
               SOME m => m
             | NONE =>
                 (case searchMonths (chineseBuildSui (gy - 1)) of
                    SOME m => m
                  | NONE => calErr "Chinese Sui lookup failed"))
      val (cycle, yearInCycle) = chineseCyToCycleYear (#cy found)
    in
      {
        system = Chinese,
        era = cycle,
        year = yearInCycle,
        month = #month found,
        isLeapMonth = #isLeap found,
        day = rd - #firstRd found + 1
      }
    end

  fun chineseToRdOpt (era, year, month, isLeapMonth, day) =
    if month < 1 orelse month > 12 orelse day < 1 orelse day > 30 then NONE
    else
      case chineseCycleYearToCy (era, year) of
        NONE => NONE
      | SOME cy =>
          let
            val sui = if month >= 11 then chineseBuildSui (cy + 1) else chineseBuildSui cy
            fun find [] = NONE
              | find (m :: rest) =
                  if #cy m = cy andalso #month m = month andalso #isLeap m = isLeapMonth then
                    let
                      val len = #lastRd m - #firstRd m + 1
                    in
                      if day <= len then SOME (#firstRd m + day - 1) else NONE
                    end
                  else
                    find rest
          in
            find sui
          end

  fun chineseStemBranchOf d =
    let
      val cd = chineseFromRd (CivilDate.toRataDie d)
      val yic = #year cd
    in
      {
        cycle = #era cd,
        yearInCycle = yic,
        stem = ((yic - 1) mod 10) + 1,
        branch = ((yic - 1) mod 12) + 1
      }
    end

  (* ---- 11. Coptic & Ethiopic (12 x 30 + 5/6 Epagomenal/Pagume) ---- *)

  fun copticIsLeapAstro ay = (ay mod 4 = 3)

  fun copticDaysInMonthAstro (ay, m) =
    if m < 1 orelse m > 13 then calErr ("invalid Coptic/Ethiopic month " ^ Int.toString m)
    else if m <= 12 then 30
    else if copticIsLeapAstro ay then 6
    else 5

  fun copticToRdBig (epochRd, ay, m, d) =
    let
      val yBig = IntInf.fromInt ay
      val yDays = IntInf.* (IntInf.fromInt 365, IntInf.- (yBig, IntInf.fromInt 1))
      val leapDays = IntInf.div (yBig, IntInf.fromInt 4)
    in
      IntInf.+ (
        IntInf.+ (IntInf.fromInt (epochRd - 1), IntInf.+ (yDays, leapDays)),
        IntInf.fromInt (30 * (m - 1) + d))
    end

  fun copticFromRd (sys, epochRd) rd =
    let
      val ay =
        IntInf.toInt (
          IntInf.div (
            IntInf.+ (IntInf.* (IntInf.fromInt 4, IntInf.- (IntInf.fromInt rd, IntInf.fromInt epochRd)), IntInf.fromInt 1463),
            IntInf.fromInt 1461))
      val yStart = IntInf.toInt (copticToRdBig (epochRd, ay, 1, 1))
      val doy = rd - yStart
      val month = doy div 30 + 1
      val day = doy mod 30 + 1
      val (era, year) = astroToEraYear ay
    in
      {system = sys, era = era, year = year, month = month, isLeapMonth = false, day = day}
    end

  fun copticToRdOpt epochRd (era, year, month, isLeapMonth, day) =
    if isLeapMonth orelse month < 1 orelse month > 13 then NONE
    else
      case eraYearToAstro (era, year) of
        NONE => NONE
      | SOME ay =>
          if day < 1 orelse day > copticDaysInMonthAstro (ay, month) then NONE
          else
            let
              val rdBig = copticToRdBig (epochRd, ay, month, day)
            in
              if IntInf.< (rdBig, IntInf.fromInt minRd) orelse IntInf.> (rdBig, IntInf.fromInt maxRd) then NONE
              else SOME (IntInf.toInt rdBig)
            end

  (* ---- 12. Indian Civil (Saka 1957 Reform) ---- *)

  fun indianIsLeapAstro sy = CivilDate.isLeapYear ((sy mod 400) + 78)

  fun indianDaysInMonthAstro (sy, m) =
    if m < 1 orelse m > 12 then calErr ("invalid IndianCivil month " ^ Int.toString m)
    else if m = 1 then if indianIsLeapAstro sy then 31 else 30
    else if m <= 6 then 31
    else 30

  fun indianYearStartRd sy =
    let
      val gy = sy + 78
      val chaitraDay = if CivilDate.isLeapYear gy then 21 else 22
    in
      gregYmdToRdRaw (gy, 3, chaitraDay)
    end

  fun indianFromRd rd =
    let
      val {year = gy, ...} = CivilDate.toYmd (CivilDate.fromRataDie rd)
      val leap = CivilDate.isLeapYear gy
      val chaitra1 = gregYmdToRdRaw (gy, 3, if leap then 21 else 22)
      val (sy, off, chaitraLen) =
        if rd >= chaitra1 then
          (gy - 78, rd - chaitra1, if leap then 31 else 30)
        else
          let
            val prevLeap = CivilDate.isLeapYear (gy - 1)
            val prevChaitra1 = gregYmdToRdRaw (gy - 1, 3, if prevLeap then 21 else 22)
          in
            (gy - 79, rd - prevChaitra1, if prevLeap then 31 else 30)
          end
      val (month, day) =
        if off < chaitraLen then
          (1, off + 1)
        else
          let
            val r1 = off - chaitraLen
          in
            if r1 < 155 then (2 + r1 div 31, r1 mod 31 + 1)
            else
              let
                val r2 = r1 - 155
              in
                (7 + r2 div 30, r2 mod 30 + 1)
              end
          end
      val (era, year) = astroToEraYear sy
    in
      {system = IndianCivil, era = era, year = year, month = month, isLeapMonth = false, day = day}
    end

  fun indianToRdOpt (era, year, month, isLeapMonth, day) =
    if isLeapMonth orelse month < 1 orelse month > 12 then NONE
    else
      case eraYearToAstro (era, year) of
        NONE => NONE
      | SOME sy =>
          if sy < minYear - 200 orelse sy > maxYear + 200 then NONE
          else
            let
              val dim = indianDaysInMonthAstro (sy, month)
            in
              if day < 1 orelse day > dim then NONE
              else
                let
                  val chaitraLen = if indianIsLeapAstro sy then 31 else 30
                  val offset =
                    if month = 1 then day - 1
                    else if month <= 6 then chaitraLen + (month - 2) * 31 + (day - 1)
                    else chaitraLen + 155 + (month - 7) * 30 + (day - 1)
                  val rd = indianYearStartRd sy + offset
                in
                  if rd < minRd orelse rd > maxRd then NONE else SOME rd
                end
            end

  (* ---- 13. Japanese Imperial Eras (Meiji .. Reiwa) ---- *)

  fun japaneseEraBounds eraCode =
    case eraCode of
      0 => SOME (minRd, meijiStartRd - 1)
    | 1 => SOME (meijiStartRd, taishoStartRd - 1)
    | 2 => SOME (taishoStartRd, showaStartRd - 1)
    | 3 => SOME (showaStartRd, heiseiStartRd - 1)
    | 4 => SOME (heiseiStartRd, reiwaStartRd - 1)
    | 5 => SOME (reiwaStartRd, maxRd)
    | _ => NONE

  fun japaneseEraToGregYear (eraCode, year) =
    case eraCode of
      0 => if year >= minYear andalso year <= 1868 then SOME year else NONE
    | 1 => if year >= 1 andalso year <= 45 then SOME (1867 + year) else NONE
    | 2 => if year >= 1 andalso year <= 15 then SOME (1911 + year) else NONE
    | 3 => if year >= 1 andalso year <= 64 then SOME (1925 + year) else NONE
    | 4 => if year >= 1 andalso year <= 31 then SOME (1988 + year) else NONE
    | 5 => if year >= 1 andalso year <= maxYear - 2018 then SOME (2018 + year) else NONE
    | _ => NONE

  fun japaneseEraOf d =
    let
      val rd = CivilDate.toRataDie d
      val {year = gy, ...} = CivilDate.toYmd d
    in
      if rd < meijiStartRd then (PreMeiji, gy)
      else if rd < taishoStartRd then (Meiji, gy - 1867)
      else if rd < showaStartRd then (Taisho, gy - 1911)
      else if rd < heiseiStartRd then (Showa, gy - 1925)
      else if rd < reiwaStartRd then (Heisei, gy - 1988)
      else (Reiwa, gy - 2018)
    end

  fun japaneseEraCode je =
    case je of
      PreMeiji => 0
    | Meiji => 1
    | Taisho => 2
    | Showa => 3
    | Heisei => 4
    | Reiwa => 5

  fun japaneseFromRd rd =
    let
      val d = CivilDate.fromRataDie rd
      val {month, day, ...} = CivilDate.toYmd d
      val (je, eraYear) = japaneseEraOf d
    in
      {
        system = Japanese,
        era = japaneseEraCode je,
        year = eraYear,
        month = month,
        isLeapMonth = false,
        day = day
      }
    end

  fun japaneseToRdOpt (era, year, month, isLeapMonth, day) =
    if isLeapMonth orelse month < 1 orelse month > 12 then NONE
    else
      case (japaneseEraBounds era, japaneseEraToGregYear (era, year)) of
        (SOME (eLo, eHi), SOME gy) =>
          (case CivilDate.fromYmdOpt {year = gy, month = month, day = day} of
             NONE => NONE
           | SOME d =>
               let
                 val rd = CivilDate.toRataDie d
               in
                 if rd >= eLo andalso rd <= eHi then SOME rd else NONE
               end)
      | _ => NONE

  fun japaneseMonthSpanOpt (era, year, month) =
    if month < 1 orelse month > 12 then NONE
    else
      case (japaneseEraBounds era, japaneseEraToGregYear (era, year)) of
        (SOME (eLo, eHi), SOME gy) =>
          if gy < minYear orelse gy > maxYear then NONE
          else
            let
              val m1 = CivilDate.toRataDie (CivilDate.fromYmd {year = gy, month = month, day = 1})
              val m2 = CivilDate.toRataDie (CivilDate.fromYmd {year = gy, month = month, day = CivilDate.daysInMonth (gy, month)})
              val lo = Int.max (m1, eLo)
              val hi = Int.min (m2, eHi)
            in
              if lo <= hi then SOME {first = CivilDate.fromRataDie lo, last = CivilDate.fromRataDie hi}
              else NONE
            end
      | _ => NONE

  (* ---- BCP-47 / RFC 9557 Identifiers ---- *)

  fun padInt (w, n) =
    let
      val s = Int.toString n
      val pad = w - String.size s
    in
      if pad <= 0 then s else CharVector.tabulate (pad, fn _ => #"0") ^ s
    end

  fun formatCutoverIso d =
    let
      val {year, month, day} = CivilDate.toYmd d
      val yStr = if year < 0 then "-" ^ padInt (4, ~year) else padInt (4, year)
    in
      yStr ^ "-" ^ padInt (2, month) ^ "-" ^ padInt (2, day)
    end

  fun weekdayToSlug wd =
    case wd of
      CivilDate.Mon => "mon"
    | CivilDate.Tue => "tue"
    | CivilDate.Wed => "wed"
    | CivilDate.Thu => "thu"
    | CivilDate.Fri => "fri"
    | CivilDate.Sat => "sat"
    | CivilDate.Sun => "sun"

  fun weekdayFromSlug s =
    case s of
      "mon" => SOME CivilDate.Mon
    | "tue" => SOME CivilDate.Tue
    | "wed" => SOME CivilDate.Wed
    | "thu" => SOME CivilDate.Thu
    | "fri" => SOME CivilDate.Fri
    | "sat" => SOME CivilDate.Sat
    | "sun" => SOME CivilDate.Sun
    | _ => NONE

  fun systemId sys =
    case sys of
      Gregorian => "gregory"
    | Julian => "julian"
    | JulianGregorian cutover => "julian-gregorian-" ^ formatCutoverIso cutover
    | IsoWeek => "isoweek"
    | Fiscal (FiscalMonthly {startMonth, labelByEndYear}) =>
        "fiscal-m" ^ Int.toString startMonth ^ (if labelByEndYear then "-end" else "-start")
    | Fiscal (FiscalRetail445 {pattern = (w1, w2, w3), endMonth, lastWeekday}) =>
        "fiscal-" ^ Int.toString w1 ^ Int.toString w2 ^ Int.toString w3
        ^ "-m" ^ Int.toString endMonth ^ "-" ^ weekdayToSlug lastWeekday
    | Hebrew => "hebrew"
    | IslamicTabularCivil => "islamic-civil"
    | IslamicTabularAstro => "islamic-tbla"
    | IslamicUmmAlQura => "islamic-umalqura"
    | PersianAstro => "persian"
    | PersianArithmetic => "persian-arith"
    | Chinese => "chinese"
    | Coptic => "coptic"
    | Ethiopic => "ethiopic"
    | IndianCivil => "indian"
    | Japanese => "japanese"

  val toLowerAscii = Ascii.toLower

  fun parseUnsignedDigits s =
    if String.size s = 0 orelse String.size s > 15 then NONE
    else
      let
        fun loop (i, acc) =
          if i >= String.size s then SOME acc
          else
            let
              val c = String.sub (s, i)
            in
              if c >= #"0" andalso c <= #"9" then
                loop (i + 1, acc * 10 + (Char.ord c - Char.ord #"0"))
              else
                NONE
            end
      in
        loop (0, 0)
      end

  fun parseIsoCutover s =
    let
      val (neg, rest) =
        if String.size s > 0 andalso String.sub (s, 0) = #"-" then
          (true, String.extract (s, 1, NONE))
        else
          (false, s)
      val parts = String.fields (fn c => c = #"-") rest
    in
      case parts of
        [ys, ms, ds] =>
          (case (parseUnsignedDigits ys, parseUnsignedDigits ms, parseUnsignedDigits ds) of
             (SOME y, SOME m, SOME d) =>
               CivilDate.fromYmdOpt {year = if neg then ~y else y, month = m, day = d}
           | _ => NONE)
      | _ => NONE
    end

  fun parseFiscalId s =
    if String.isPrefix "fiscal-m" s then
      let
        val rest = String.extract (s, 8, NONE)
        val parts = String.fields (fn c => c = #"-") rest
      in
        case parts of
          [ms, tag] =>
            (case parseUnsignedDigits ms of
               SOME m =>
                 if m >= 1 andalso m <= 12 then
                   if tag = "end" then SOME (Fiscal (FiscalMonthly {startMonth = m, labelByEndYear = true}))
                   else if tag = "start" then SOME (Fiscal (FiscalMonthly {startMonth = m, labelByEndYear = false}))
                   else NONE
                 else NONE
             | NONE => NONE)
        | _ => NONE
      end
    else if String.isPrefix "fiscal-" s then
      let
        val rest = String.extract (s, 7, NONE)
        val parts = String.fields (fn c => c = #"-") rest
      in
        case parts of
          [pat, mStr, wdStr] =>
            if String.size pat = 3 andalso String.isPrefix "m" mStr then
              let
                val w1Opt = parseUnsignedDigits (String.substring (pat, 0, 1))
                val w2Opt = parseUnsignedDigits (String.substring (pat, 1, 1))
                val w3Opt = parseUnsignedDigits (String.substring (pat, 2, 1))
                val mOpt = parseUnsignedDigits (String.extract (mStr, 1, NONE))
                val wdOpt = weekdayFromSlug wdStr
              in
                case (w1Opt, w2Opt, w3Opt, mOpt, wdOpt) of
                  (SOME w1, SOME w2, SOME w3, SOME m, SOME wd) =>
                    if w1 > 0 andalso w2 > 0 andalso w3 > 0 andalso w1 + w2 + w3 = 13
                       andalso m >= 1 andalso m <= 12 then
                      SOME (Fiscal (FiscalRetail445 {pattern = (w1, w2, w3), endMonth = m, lastWeekday = wd}))
                    else NONE
                | _ => NONE
              end
            else NONE
        | _ => NONE
      end
    else
      NONE

  fun systemFromId raw =
    let
      val s = toLowerAscii raw
    in
      case s of
        "gregory" => SOME Gregorian
      | "gregorian" => SOME Gregorian
      | "iso8601" => SOME Gregorian
      | "julian" => SOME Julian
      | "isoweek" => SOME IsoWeek
      | "iso-week" => SOME IsoWeek
      | "hebrew" => SOME Hebrew
      | "islamic-civil" => SOME IslamicTabularCivil
      | "islamicc" => SOME IslamicTabularCivil
      | "islamic-tbla" => SOME IslamicTabularAstro
      | "islamic-umalqura" => SOME IslamicUmmAlQura
      | "persian" => SOME PersianAstro
      | "persian-astro" => SOME PersianAstro
      | "persian-arith" => SOME PersianArithmetic
      | "persian-arithmetic" => SOME PersianArithmetic
      | "chinese" => SOME Chinese
      | "coptic" => SOME Coptic
      | "ethiopic" => SOME Ethiopic
      | "indian" => SOME IndianCivil
      | "indian-civil" => SOME IndianCivil
      | "saka" => SOME IndianCivil
      | "japanese" => SOME Japanese
      | _ =>
          if String.isPrefix "julian-gregorian-" s then
            Option.map JulianGregorian (parseIsoCutover (String.extract (s, 17, NONE)))
          else
            parseFiscalId s
    end

  (* ---- Public Conversion & Inspection Functions ---- *)

  fun fromCivilDate sys d =
    let
      val rd = CivilDate.toRataDie d
    in
      case sys of
        Gregorian => gregorianFromRd rd
      | Julian => julianFromRd rd
      | JulianGregorian cutover => jgFromRd cutover rd
      | IsoWeek => isoWeekFromRd rd
      | Fiscal (FiscalMonthly cfg) => fiscalMonthlyFromRd cfg rd
      | Fiscal (FiscalRetail445 cfg) => fiscal445FromRd cfg rd
      | Hebrew => hebrewFromRd rd
      | IslamicTabularCivil => islamicTabularFromRd (IslamicTabularCivil, islamicCivilEpochRd) rd
      | IslamicTabularAstro => islamicTabularFromRd (IslamicTabularAstro, islamicAstroEpochRd) rd
      | IslamicUmmAlQura => uaqFromRd rd
      | PersianAstro => persianFromRd (PersianAstro, persianAstroYearStartRd) rd
      | PersianArithmetic => persianFromRd (PersianArithmetic, persianArithYearStartRd) rd
      | Chinese => chineseFromRd rd
      | Coptic => copticFromRd (Coptic, copticEpochRd) rd
      | Ethiopic => copticFromRd (Ethiopic, ethiopicEpochRd) rd
      | IndianCivil => indianFromRd rd
      | Japanese => japaneseFromRd rd
    end

  fun toCivilDateOpt ({system, era, year, month, isLeapMonth, day} : cal_date) =
    let
      val rdOpt =
        case system of
          Gregorian => gregorianToRdOpt (era, year, month, isLeapMonth, day)
        | Julian => julianToRdOpt (era, year, month, isLeapMonth, day)
        | JulianGregorian cutover => jgToRdOpt cutover (era, year, month, isLeapMonth, day)
        | IsoWeek => isoWeekToRdOpt (era, year, month, isLeapMonth, day)
        | Fiscal (FiscalMonthly cfg) => fiscalMonthlyToRdOpt cfg (era, year, month, isLeapMonth, day)
        | Fiscal (FiscalRetail445 cfg) => fiscal445ToRdOpt cfg (era, year, month, isLeapMonth, day)
        | Hebrew => hebrewToRdOpt (era, year, month, isLeapMonth, day)
        | IslamicTabularCivil => islamicTabularToRdOpt islamicCivilEpochRd (era, year, month, isLeapMonth, day)
        | IslamicTabularAstro => islamicTabularToRdOpt islamicAstroEpochRd (era, year, month, isLeapMonth, day)
        | IslamicUmmAlQura => uaqToRdOpt (era, year, month, isLeapMonth, day)
        | PersianAstro =>
            persianToRdOpt (fn y => IntInf.fromInt (persianAstroYearStartRd y), persianAstroIsLeapAstro)
              (era, year, month, isLeapMonth, day)
        | PersianArithmetic =>
            persianToRdOpt (persianArithYearStartRdBig, persianArithIsLeapAstro)
              (era, year, month, isLeapMonth, day)
        | Chinese => chineseToRdOpt (era, year, month, isLeapMonth, day)
        | Coptic => copticToRdOpt copticEpochRd (era, year, month, isLeapMonth, day)
        | Ethiopic => copticToRdOpt ethiopicEpochRd (era, year, month, isLeapMonth, day)
        | IndianCivil => indianToRdOpt (era, year, month, isLeapMonth, day)
        | Japanese => japaneseToRdOpt (era, year, month, isLeapMonth, day)
    in
      Option.map CivilDate.fromRataDie rdOpt
    end
    handle CivilDate.CalendarError _ => NONE

  fun toCivilDate cd =
    case toCivilDateOpt cd of
      SOME d => d
    | NONE =>
        calErr (
          "invalid calendar date in " ^ systemId (#system cd)
          ^ " (era=" ^ Int.toString (#era cd)
          ^ ", year=" ^ Int.toString (#year cd)
          ^ ", month=" ^ Int.toString (#month cd)
          ^ ", day=" ^ Int.toString (#day cd) ^ ")")

  fun isValidCalDate cd = Option.isSome (toCivilDateOpt cd)

  fun isLeapYear (sys, era, year) =
    case sys of
      Gregorian =>
        (case eraYearToAstro (era, year) of
           SOME ay => CivilDate.isLeapYear ay
         | NONE => false)
    | Julian =>
        (case eraYearToAstro (era, year) of
           SOME ay => julianIsLeapAstro ay
         | NONE => false)
    | JulianGregorian cutover =>
        Option.isSome (jgToRdOpt cutover (era, year, 2, false, 29))
    | IsoWeek =>
        signedEraYearValid (era, year) andalso CivilDate.isoWeeksInYear year = 53
    | Fiscal (FiscalMonthly cfg) =>
        let
          val () = validateFiscalMonthly cfg
        in
          if not (signedEraYearValid (era, year)) orelse year < minYear - 2 orelse year > maxYear + 2 then false
          else
            let
              val (gy1, gm1) = fiscalMonthlyToGregYm (cfg, year, 1)
              val (gy2, gm2) = fiscalMonthlyToGregYm (cfg, year + 1, 1)
            in
              gregYmdToRdRaw (gy2, gm2, 1) - gregYmdToRdRaw (gy1, gm1, 1) = 366
            end
        end
    | Fiscal (FiscalRetail445 cfg) =>
        let
          val () = validateFiscal445 cfg
        in
          signedEraYearValid (era, year)
          andalso year >= minYear - 2 andalso year <= maxYear + 2
          andalso fiscal445IsLeap (cfg, year)
        end
    | Hebrew =>
        (case eraYearToAstro (era, year) of
           SOME ay => hebrewIsLeapAstro ay
         | NONE => false)
    | IslamicTabularCivil =>
        (case eraYearToAstro (era, year) of
           SOME ay => islamicTabularIsLeapAstro ay
         | NONE => false)
    | IslamicTabularAstro =>
        (case eraYearToAstro (era, year) of
           SOME ay => islamicTabularIsLeapAstro ay
         | NONE => false)
    | IslamicUmmAlQura =>
        (case eraYearToAstro (era, year) of
           SOME hy => uaqIsLeapAstro hy
         | NONE => false)
    | PersianAstro =>
        (case eraYearToAstro (era, year) of
           SOME ay => persianAstroIsLeapAstro ay
         | NONE => false)
    | PersianArithmetic =>
        (case eraYearToAstro (era, year) of
           SOME ay => persianArithIsLeapAstro ay
         | NONE => false)
    | Chinese =>
        (case chineseCycleYearToCy (era, year) of
           SOME cy => List.length (chineseYearMonths cy) = 13
         | NONE => false)
    | Coptic =>
        (case eraYearToAstro (era, year) of
           SOME ay => copticIsLeapAstro ay
         | NONE => false)
    | Ethiopic =>
        (case eraYearToAstro (era, year) of
           SOME ay => copticIsLeapAstro ay
         | NONE => false)
    | IndianCivil =>
        (case eraYearToAstro (era, year) of
           SOME sy => indianIsLeapAstro sy
         | NONE => false)
    | Japanese =>
        Option.isSome (japaneseToRdOpt (era, year, 2, false, 29))

  fun monthsInYear (sys, era, year) =
    case sys of
      Gregorian => 12
    | Julian => 12
    | JulianGregorian _ => 12
    | IsoWeek => CivilDate.isoWeeksInYear year
    | Fiscal (FiscalMonthly cfg) => (validateFiscalMonthly cfg; 12)
    | Fiscal (FiscalRetail445 cfg) => (validateFiscal445 cfg; 12)
    | Hebrew => if isLeapYear (Hebrew, era, year) then 13 else 12
    | IslamicTabularCivil => 12
    | IslamicTabularAstro => 12
    | IslamicUmmAlQura => 12
    | PersianAstro => 12
    | PersianArithmetic => 12
    | Chinese =>
        (case chineseCycleYearToCy (era, year) of
           SOME cy => List.length (chineseYearMonths cy)
         | NONE => calErr "invalid Chinese (era, year)")
    | Coptic => 13
    | Ethiopic => 13
    | IndianCivil => 12
    | Japanese => 12

  fun daysInMonth (sys, era, year, month, isLeapMonth) =
    case sys of
      Gregorian =>
        if isLeapMonth then calErr "Gregorian has no leap months"
        else
          (case eraYearToAstro (era, year) of
             SOME ay => CivilDate.daysInMonth (ay, month)
           | NONE => calErr "invalid Gregorian (era, year)")
    | Julian =>
        if isLeapMonth then calErr "Julian has no leap months"
        else
          (case eraYearToAstro (era, year) of
             SOME ay => julianDaysInMonthAstro (ay, month)
           | NONE => calErr "invalid Julian (era, year)")
    | JulianGregorian cutover =>
        if isLeapMonth then calErr "JulianGregorian has no leap months"
        else
          (case jgMonthSpanOpt (cutover, era, year, month) of
             SOME {first, last} => CivilDate.diffDays (first, last) + 1
           | NONE => calErr "invalid JulianGregorian (era, year, month)")
    | IsoWeek =>
        if isLeapMonth orelse not (signedEraYearValid (era, year)) then
          calErr "invalid IsoWeek (era, year, isLeapMonth)"
        else if month < 1 orelse month > CivilDate.isoWeeksInYear year then
          calErr "invalid IsoWeek week number"
        else
          7
    | Fiscal (FiscalMonthly cfg) =>
        let
          val () = validateFiscalMonthly cfg
        in
          if isLeapMonth orelse not (signedEraYearValid (era, year)) orelse month < 1 orelse month > 12 then
            calErr "invalid FiscalMonthly month"
          else
            let
              val (gy, gm) = fiscalMonthlyToGregYm (cfg, year, month)
            in
              CivilDate.daysInMonth (gy, gm)
            end
        end
    | Fiscal (FiscalRetail445 cfg) =>
        let
          val () = validateFiscal445 cfg
        in
          if isLeapMonth orelse not (signedEraYearValid (era, year)) orelse month < 1 orelse month > 12 then
            calErr "invalid FiscalRetail445 month"
          else
            fiscal445MonthDays (cfg, year, month)
        end
    | Hebrew =>
        (case eraYearToAstro (era, year) of
           SOME ay => hebrewDaysInMonthAstro (ay, month, isLeapMonth)
         | NONE => calErr "invalid Hebrew (era, year)")
    | IslamicTabularCivil =>
        if isLeapMonth then calErr "IslamicTabularCivil has no leap months"
        else
          (case eraYearToAstro (era, year) of
             SOME ay => islamicTabularDaysInMonthAstro (ay, month)
           | NONE => calErr "invalid IslamicTabularCivil (era, year)")
    | IslamicTabularAstro =>
        if isLeapMonth then calErr "IslamicTabularAstro has no leap months"
        else
          (case eraYearToAstro (era, year) of
             SOME ay => islamicTabularDaysInMonthAstro (ay, month)
           | NONE => calErr "invalid IslamicTabularAstro (era, year)")
    | IslamicUmmAlQura =>
        if isLeapMonth then calErr "IslamicUmmAlQura has no leap months"
        else
          (case eraYearToAstro (era, year) of
             SOME hy => uaqDaysInMonthAstro (hy, month)
           | NONE => calErr "invalid IslamicUmmAlQura (era, year)")
    | PersianAstro =>
        if isLeapMonth then calErr "PersianAstro has no leap months"
        else
          (case eraYearToAstro (era, year) of
             SOME ay => persianDaysInMonth (persianAstroIsLeapAstro ay, month)
           | NONE => calErr "invalid PersianAstro (era, year)")
    | PersianArithmetic =>
        if isLeapMonth then calErr "PersianArithmetic has no leap months"
        else
          (case eraYearToAstro (era, year) of
             SOME ay => persianDaysInMonth (persianArithIsLeapAstro ay, month)
           | NONE => calErr "invalid PersianArithmetic (era, year)")
    | Chinese =>
        (case chineseCycleYearToCy (era, year) of
           NONE => calErr "invalid Chinese (era, year)"
         | SOME cy =>
             let
               val sui = if month >= 11 then chineseBuildSui (cy + 1) else chineseBuildSui cy
               fun find [] = calErr "invalid Chinese (month, isLeapMonth) for year"
                 | find (m :: rest) =
                     if #cy m = cy andalso #month m = month andalso #isLeap m = isLeapMonth then
                       #lastRd m - #firstRd m + 1
                     else
                       find rest
             in
               find sui
             end)
    | Coptic =>
        if isLeapMonth then calErr "Coptic has no leap months"
        else
          (case eraYearToAstro (era, year) of
             SOME ay => copticDaysInMonthAstro (ay, month)
           | NONE => calErr "invalid Coptic (era, year)")
    | Ethiopic =>
        if isLeapMonth then calErr "Ethiopic has no leap months"
        else
          (case eraYearToAstro (era, year) of
             SOME ay => copticDaysInMonthAstro (ay, month)
           | NONE => calErr "invalid Ethiopic (era, year)")
    | IndianCivil =>
        if isLeapMonth then calErr "IndianCivil has no leap months"
        else
          (case eraYearToAstro (era, year) of
             SOME sy => indianDaysInMonthAstro (sy, month)
           | NONE => calErr "invalid IndianCivil (era, year)")
    | Japanese =>
        if isLeapMonth then calErr "Japanese has no leap months"
        else
          (case japaneseMonthSpanOpt (era, year, month) of
             SOME {first, last} => CivilDate.diffDays (first, last) + 1
           | NONE => calErr "invalid Japanese (era, year, month)")

  (* ---- Chronological Pivot-Table Buckets ---- *)

  fun monthRangeFor (sys, era, year, month, isLeapMonth) : CivilDate.t * CivilDate.t =
    case sys of
      Gregorian =>
        let
          val ay = Option.valOf (eraYearToAstro (era, year))
          val f = CivilDate.fromYmd {year = ay, month = month, day = 1}
          val l = CivilDate.fromYmd {year = ay, month = month, day = CivilDate.daysInMonth (ay, month)}
        in
          (f, l)
        end
    | Julian =>
        let
          val ay = Option.valOf (eraYearToAstro (era, year))
          val f = clampRd (julianYmdToRdUnchecked (ay, month, 1))
          val l = clampRd (julianYmdToRdUnchecked (ay, month, julianDaysInMonthAstro (ay, month)))
        in
          (f, l)
        end
    | JulianGregorian cutover =>
        (case jgMonthSpanOpt (cutover, era, year, month) of
           SOME {first, last} => (first, last)
         | NONE => calErr "internal JulianGregorian month span error")
    | IsoWeek =>
        let
          val monRd = isoWeekMonRdRaw (year, month)
        in
          (clampRd monRd, clampRd (monRd + 6))
        end
    | Fiscal (FiscalMonthly cfg) =>
        let
          val (gy, gm) = fiscalMonthlyToGregYm (cfg, year, month)
          val f = clampRd (gregYmdToRdRaw (gy, gm, 1))
          val l = clampRd (gregYmdToRdRaw (gy, gm, CivilDate.daysInMonth (gy, gm)))
        in
          (f, l)
        end
    | Fiscal (FiscalRetail445 cfg) =>
        let
          val (yStart, _) = fiscal445YearBounds (cfg, year)
          fun sumPrev (m, acc) =
            if m >= month then acc
            else sumPrev (m + 1, acc + fiscal445MonthDays (cfg, year, m))
          val s = yStart + sumPrev (1, 0)
          val len = fiscal445MonthDays (cfg, year, month)
        in
          (clampRd s, clampRd (s + len - 1))
        end
    | Hebrew =>
        let
          val ay = Option.valOf (eraYearToAstro (era, year))
          val ny = hebrewNewYearRd ay
          fun sumBefore ([], _) = calErr "Hebrew month range error"
            | sumBefore (m :: rest, acc) =
                if m = month then acc
                else sumBefore (rest, acc + hebrewDaysInMonthAstro (ay, m, m = 13))
          val s = ny + sumBefore (hebrewMonthSeq ay, 0)
          val len = hebrewDaysInMonthAstro (ay, month, isLeapMonth)
        in
          (clampRd s, clampRd (s + len - 1))
        end
    | IslamicTabularCivil =>
        let
          val ay = Option.valOf (eraYearToAstro (era, year))
          val s = IntInf.toInt (islamicTabularToRdBig (islamicCivilEpochRd, ay, month, 1))
          val len = islamicTabularDaysInMonthAstro (ay, month)
        in
          (clampRd s, clampRd (s + len - 1))
        end
    | IslamicTabularAstro =>
        let
          val ay = Option.valOf (eraYearToAstro (era, year))
          val s = IntInf.toInt (islamicTabularToRdBig (islamicAstroEpochRd, ay, month, 1))
          val len = islamicTabularDaysInMonthAstro (ay, month)
        in
          (clampRd s, clampRd (s + len - 1))
        end
    | IslamicUmmAlQura =>
        let
          val hy = Option.valOf (eraYearToAstro (era, year))
          val s = uaqMonthStartRd (hy, month)
          val len = uaqDaysInMonthAstro (hy, month)
        in
          (clampRd s, clampRd (s + len - 1))
        end
    | PersianAstro =>
        let
          val ay = Option.valOf (eraYearToAstro (era, year))
          val s = persianAstroYearStartRd ay + persianMonthOffset month
          val len = persianDaysInMonth (persianAstroIsLeapAstro ay, month)
        in
          (clampRd s, clampRd (s + len - 1))
        end
    | PersianArithmetic =>
        let
          val ay = Option.valOf (eraYearToAstro (era, year))
          val s = persianArithYearStartRd ay + persianMonthOffset month
          val len = persianDaysInMonth (persianArithIsLeapAstro ay, month)
        in
          (clampRd s, clampRd (s + len - 1))
        end
    | Chinese =>
        let
          val cy = Option.valOf (chineseCycleYearToCy (era, year))
          val sui = if month >= 11 then chineseBuildSui (cy + 1) else chineseBuildSui cy
          fun find [] = calErr "Chinese month range error"
            | find (m :: rest) =
                if #cy m = cy andalso #month m = month andalso #isLeap m = isLeapMonth then
                  (clampRd (#firstRd m), clampRd (#lastRd m))
                else
                  find rest
        in
          find sui
        end
    | Coptic =>
        let
          val ay = Option.valOf (eraYearToAstro (era, year))
          val s = IntInf.toInt (copticToRdBig (copticEpochRd, ay, month, 1))
          val len = copticDaysInMonthAstro (ay, month)
        in
          (clampRd s, clampRd (s + len - 1))
        end
    | Ethiopic =>
        let
          val ay = Option.valOf (eraYearToAstro (era, year))
          val s = IntInf.toInt (copticToRdBig (ethiopicEpochRd, ay, month, 1))
          val len = copticDaysInMonthAstro (ay, month)
        in
          (clampRd s, clampRd (s + len - 1))
        end
    | IndianCivil =>
        let
          val sy = Option.valOf (eraYearToAstro (era, year))
          val chaitraLen = if indianIsLeapAstro sy then 31 else 30
          val off =
            if month = 1 then 0
            else if month <= 6 then chaitraLen + (month - 2) * 31
            else chaitraLen + 155 + (month - 7) * 30
          val s = indianYearStartRd sy + off
          val len = indianDaysInMonthAstro (sy, month)
        in
          (clampRd s, clampRd (s + len - 1))
        end
    | Japanese =>
        (case japaneseMonthSpanOpt (era, year, month) of
           SOME {first, last} => (first, last)
         | NONE => calErr "Japanese month range error")

  fun yearRangeFor (sys, era, year) : CivilDate.t * CivilDate.t =
    case sys of
      Gregorian =>
        let
          val ay = Option.valOf (eraYearToAstro (era, year))
        in
          (CivilDate.fromYmd {year = ay, month = 1, day = 1},
           CivilDate.fromYmd {year = ay, month = 12, day = 31})
        end
    | Julian =>
        let
          val ay = Option.valOf (eraYearToAstro (era, year))
        in
          (clampRd (julianYmdToRdUnchecked (ay, 1, 1)),
           clampRd (julianYmdToRdUnchecked (ay, 12, 31)))
        end
    | JulianGregorian cutover =>
        let
          fun collect (m, acc) =
            if m > 12 then acc
            else
              case jgMonthSpanOpt (cutover, era, year, m) of
                NONE => collect (m + 1, acc)
              | SOME {first, last} =>
                  collect (m + 1, DateRange.hull (acc, DateRange.closed (first, last)))
        in
          case DateRange.bounds (collect (1, DateRange.empty)) of
            SOME {first, last} => (first, last)
          | NONE => calErr "JulianGregorian year range error"
        end
    | IsoWeek =>
        let
          val wMax = CivilDate.isoWeeksInYear year
          val monRd = isoWeekMonRdRaw (year, 1)
        in
          (clampRd monRd, clampRd (monRd + wMax * 7 - 1))
        end
    | Fiscal (FiscalMonthly cfg) =>
        let
          val (f, _) = monthRangeFor (sys, era, year, 1, false)
          val (_, l) = monthRangeFor (sys, era, year, 12, false)
        in
          (f, l)
        end
    | Fiscal (FiscalRetail445 cfg) =>
        let
          val (s, e) = fiscal445YearBounds (cfg, year)
        in
          (clampRd s, clampRd e)
        end
    | Hebrew =>
        let
          val ay = Option.valOf (eraYearToAstro (era, year))
          val s = hebrewNewYearRd ay
          val e = hebrewNewYearRd (ay + 1) - 1
        in
          (clampRd s, clampRd e)
        end
    | IslamicTabularCivil =>
        let
          val ay = Option.valOf (eraYearToAstro (era, year))
          val s = IntInf.toInt (islamicTabularToRdBig (islamicCivilEpochRd, ay, 1, 1))
          val e = IntInf.toInt (islamicTabularToRdBig (islamicCivilEpochRd, ay + 1, 1, 1)) - 1
        in
          (clampRd s, clampRd e)
        end
    | IslamicTabularAstro =>
        let
          val ay = Option.valOf (eraYearToAstro (era, year))
          val s = IntInf.toInt (islamicTabularToRdBig (islamicAstroEpochRd, ay, 1, 1))
          val e = IntInf.toInt (islamicTabularToRdBig (islamicAstroEpochRd, ay + 1, 1, 1)) - 1
        in
          (clampRd s, clampRd e)
        end
    | IslamicUmmAlQura =>
        let
          val hy = Option.valOf (eraYearToAstro (era, year))
          val s = uaqYearStartRd hy
          val e = uaqYearStartRd (hy + 1) - 1
        in
          (clampRd s, clampRd e)
        end
    | PersianAstro =>
        let
          val ay = Option.valOf (eraYearToAstro (era, year))
          val s = persianAstroYearStartRd ay
          val e = persianAstroYearStartRd (ay + 1) - 1
        in
          (clampRd s, clampRd e)
        end
    | PersianArithmetic =>
        let
          val ay = Option.valOf (eraYearToAstro (era, year))
          val s = persianArithYearStartRd ay
          val e = persianArithYearStartRd (ay + 1) - 1
        in
          (clampRd s, clampRd e)
        end
    | Chinese =>
        let
          val cy = Option.valOf (chineseCycleYearToCy (era, year))
          val ms = chineseYearMonths cy
          val f = #firstRd (List.hd ms)
          val l = #lastRd (List.last ms)
        in
          (clampRd f, clampRd l)
        end
    | Coptic =>
        let
          val ay = Option.valOf (eraYearToAstro (era, year))
          val s = IntInf.toInt (copticToRdBig (copticEpochRd, ay, 1, 1))
          val e = IntInf.toInt (copticToRdBig (copticEpochRd, ay + 1, 1, 1)) - 1
        in
          (clampRd s, clampRd e)
        end
    | Ethiopic =>
        let
          val ay = Option.valOf (eraYearToAstro (era, year))
          val s = IntInf.toInt (copticToRdBig (ethiopicEpochRd, ay, 1, 1))
          val e = IntInf.toInt (copticToRdBig (ethiopicEpochRd, ay + 1, 1, 1)) - 1
        in
          (clampRd s, clampRd e)
        end
    | IndianCivil =>
        let
          val sy = Option.valOf (eraYearToAstro (era, year))
          val s = indianYearStartRd sy
          val e = indianYearStartRd (sy + 1) - 1
        in
          (clampRd s, clampRd e)
        end
    | Japanese =>
        (case (japaneseEraBounds era, japaneseEraToGregYear (era, year)) of
           (SOME (eLo, eHi), SOME gy) =>
             let
               val y1 = CivilDate.toRataDie (CivilDate.fromYmd {year = gy, month = 1, day = 1})
               val y2 = CivilDate.toRataDie (CivilDate.fromYmd {year = gy, month = 12, day = 31})
             in
               (CivilDate.fromRataDie (Int.max (y1, eLo)),
                CivilDate.fromRataDie (Int.min (y2, eHi)))
             end
         | _ => calErr "Japanese year range error")

  fun hullMonthSpans (sys, era, year, ms) =
    let
      fun go ([], acc) = acc
        | go ((m, lp) :: rest, acc) =
            let
              val rOpt =
                case sys of
                  Japanese => Option.map (fn {first, last} => DateRange.closed (first, last)) (japaneseMonthSpanOpt (era, year, m))
                | JulianGregorian cutover => Option.map (fn {first, last} => DateRange.closed (first, last)) (jgMonthSpanOpt (cutover, era, year, m))
                | _ =>
                    let
                      val (f, l) = monthRangeFor (sys, era, year, m, lp)
                    in
                      SOME (DateRange.closed (f, l))
                    end
            in
              case rOpt of
                NONE => go (rest, acc)
              | SOME r => go (rest, DateRange.hull (acc, r))
            end
    in
      case DateRange.bounds (go (ms, DateRange.empty)) of
        SOME {first, last} => (first, last)
      | NONE => calErr "empty quarter/half-year span"
    end

  fun quarterForCalDate (cd : cal_date) : int * CivilDate.t * CivilDate.t =
    let
      val sys = #system cd
      val era = #era cd
      val year = #year cd
      val m = #month cd
    in
      case sys of
        IsoWeek =>
          let
            val wMax = CivilDate.isoWeeksInYear year
            val (q, wLo, wHi) =
              if m <= 13 then (1, 1, 13)
              else if m <= 26 then (2, 14, 26)
              else if m <= 39 then (3, 27, 39)
              else (4, 40, wMax)
            val (f, _) = monthRangeFor (IsoWeek, era, year, wLo, false)
            val (_, l) = monthRangeFor (IsoWeek, era, year, wHi, false)
          in
            (q, f, l)
          end
      | Hebrew =>
          let
            val leap = isLeapYear (Hebrew, era, year)
            val (q, ms) =
              if m >= 7 andalso m <= 9 then (1, [(7, false), (8, false), (9, false)])
              else if m >= 10 then
                (2, if leap then [(10, false), (11, false), (12, false), (13, true)]
                    else [(10, false), (11, false), (12, false)])
              else if m <= 3 then (3, [(1, false), (2, false), (3, false)])
              else (4, [(4, false), (5, false), (6, false)])
            val (f, l) = hullMonthSpans (Hebrew, era, year, ms)
          in
            (q, f, l)
          end
      | Chinese =>
          let
            val cy = Option.valOf (chineseCycleYearToCy (era, year))
            val q = ((m - 1) div 3) + 1
            val mLo = (q - 1) * 3 + 1
            val mHi = q * 3
            val qMs = List.filter (fn info => #month info >= mLo andalso #month info <= mHi) (chineseYearMonths cy)
          in
            (q, clampRd (#firstRd (List.hd qMs)), clampRd (#lastRd (List.last qMs)))
          end
      | Coptic =>
          let
            val (q, ms) =
              if m <= 3 then (1, [(1, false), (2, false), (3, false)])
              else if m <= 6 then (2, [(4, false), (5, false), (6, false)])
              else if m <= 9 then (3, [(7, false), (8, false), (9, false)])
              else (4, [(10, false), (11, false), (12, false), (13, false)])
            val (f, l) = hullMonthSpans (Coptic, era, year, ms)
          in
            (q, f, l)
          end
      | Ethiopic =>
          let
            val (q, ms) =
              if m <= 3 then (1, [(1, false), (2, false), (3, false)])
              else if m <= 6 then (2, [(4, false), (5, false), (6, false)])
              else if m <= 9 then (3, [(7, false), (8, false), (9, false)])
              else (4, [(10, false), (11, false), (12, false), (13, false)])
            val (f, l) = hullMonthSpans (Ethiopic, era, year, ms)
          in
            (q, f, l)
          end
      | _ =>
          let
            val q = ((m - 1) div 3) + 1
            val mLo = (q - 1) * 3 + 1
            val ms = [(mLo, false), (mLo + 1, false), (mLo + 2, false)]
            val (f, l) = hullMonthSpans (sys, era, year, ms)
          in
            (q, f, l)
          end
    end

  fun halfYearForCalDate (cd : cal_date) : int * CivilDate.t * CivilDate.t =
    let
      val sys = #system cd
      val era = #era cd
      val year = #year cd
      val m = #month cd
    in
      case sys of
        IsoWeek =>
          let
            val wMax = CivilDate.isoWeeksInYear year
            val (h, wLo, wHi) = if m <= 26 then (1, 1, 26) else (2, 27, wMax)
            val (f, _) = monthRangeFor (IsoWeek, era, year, wLo, false)
            val (_, l) = monthRangeFor (IsoWeek, era, year, wHi, false)
          in
            (h, f, l)
          end
      | Hebrew =>
          let
            val leap = isLeapYear (Hebrew, era, year)
            val (h, ms) =
              if m >= 7 then
                (1, if leap then [(7, false), (8, false), (9, false), (10, false), (11, false), (12, false), (13, true)]
                    else [(7, false), (8, false), (9, false), (10, false), (11, false), (12, false)])
              else
                (2, [(1, false), (2, false), (3, false), (4, false), (5, false), (6, false)])
            val (f, l) = hullMonthSpans (Hebrew, era, year, ms)
          in
            (h, f, l)
          end
      | Chinese =>
          let
            val cy = Option.valOf (chineseCycleYearToCy (era, year))
            val h = if m <= 6 then 1 else 2
            val (mLo, mHi) = if h = 1 then (1, 6) else (7, 12)
            val hMs = List.filter (fn info => #month info >= mLo andalso #month info <= mHi) (chineseYearMonths cy)
          in
            (h, clampRd (#firstRd (List.hd hMs)), clampRd (#lastRd (List.last hMs)))
          end
      | Coptic =>
          let
            val (h, ms) =
              if m <= 6 then (1, [(1, false), (2, false), (3, false), (4, false), (5, false), (6, false)])
              else (2, [(7, false), (8, false), (9, false), (10, false), (11, false), (12, false), (13, false)])
            val (f, l) = hullMonthSpans (Coptic, era, year, ms)
          in
            (h, f, l)
          end
      | Ethiopic =>
          let
            val (h, ms) =
              if m <= 6 then (1, [(1, false), (2, false), (3, false), (4, false), (5, false), (6, false)])
              else (2, [(7, false), (8, false), (9, false), (10, false), (11, false), (12, false), (13, false)])
            val (f, l) = hullMonthSpans (Ethiopic, era, year, ms)
          in
            (h, f, l)
          end
      | _ =>
          let
            val h = if m <= 6 then 1 else 2
            val mLo = if h = 1 then 1 else 7
            val ms = [(mLo, false), (mLo + 1, false), (mLo + 2, false),
                      (mLo + 3, false), (mLo + 4, false), (mLo + 5, false)]
            val (f, l) = hullMonthSpans (sys, era, year, ms)
          in
            (h, f, l)
          end
    end

  fun eraRangeFor (sys, era, d) : CivilDate.t * CivilDate.t =
    case sys of
      Gregorian =>
        if era = 0 then (CivilDate.minDate, CivilDate.fromRataDie 0)
        else (CivilDate.fromRataDie 1, CivilDate.maxDate)
    | Julian =>
        if era = 0 then (CivilDate.minDate, CivilDate.fromRataDie ~2)
        else (CivilDate.fromRataDie ~1, CivilDate.maxDate)
    | JulianGregorian cutover =>
        let
          val cutRd = CivilDate.toRataDie cutover
          val rd = CivilDate.toRataDie d
        in
          if cutRd >= 2 then
            if era = 0 then (CivilDate.minDate, CivilDate.fromRataDie ~2)
            else (CivilDate.fromRataDie ~1, CivilDate.maxDate)
          else if cutRd <= ~1 then
            if era = 0 then (CivilDate.minDate, CivilDate.fromRataDie 0)
            else (CivilDate.fromRataDie 1, CivilDate.maxDate)
          else
            (* Unusual cutover right at RD 0 or RD 1: find contiguous era span around rd. *)
            if rd < cutRd then
              if era = 0 then (CivilDate.minDate, CivilDate.fromRataDie (Int.min (~2, cutRd - 1)))
              else (CivilDate.fromRataDie ~1, CivilDate.fromRataDie (cutRd - 1))
            else
              if era = 0 then (CivilDate.fromRataDie cutRd, CivilDate.fromRataDie 0)
              else (CivilDate.fromRataDie (Int.max (1, cutRd)), CivilDate.maxDate)
        end
    | IsoWeek =>
        let
          val y1Start = CivilDate.toRataDie (CivilDate.fromIsoWeek {weekYear = 1, week = 1, weekday = CivilDate.Mon})
        in
          if era = 0 then (CivilDate.minDate, CivilDate.fromRataDie (y1Start - 1))
          else (CivilDate.fromRataDie y1Start, CivilDate.maxDate)
        end
    | Fiscal (FiscalMonthly cfg) =>
        let
          val (y1First, _) = yearRangeFor (sys, 1, 1)
          val y1Rd = CivilDate.toRataDie y1First
        in
          if era = 0 then (CivilDate.minDate, CivilDate.fromRataDie (y1Rd - 1))
          else (y1First, CivilDate.maxDate)
        end
    | Fiscal (FiscalRetail445 cfg) =>
        let
          val (y1Start, _) = fiscal445YearBounds (cfg, 1)
        in
          if era = 0 then (CivilDate.minDate, CivilDate.fromRataDie (y1Start - 1))
          else (CivilDate.fromRataDie y1Start, CivilDate.maxDate)
        end
    | Hebrew =>
        if era = 0 then (CivilDate.minDate, CivilDate.fromRataDie (hebrewEpochRd - 1))
        else (CivilDate.fromRataDie hebrewEpochRd, CivilDate.maxDate)
    | IslamicTabularCivil =>
        if era = 0 then (CivilDate.minDate, CivilDate.fromRataDie (islamicCivilEpochRd - 1))
        else (CivilDate.fromRataDie islamicCivilEpochRd, CivilDate.maxDate)
    | IslamicTabularAstro =>
        if era = 0 then (CivilDate.minDate, CivilDate.fromRataDie (islamicAstroEpochRd - 1))
        else (CivilDate.fromRataDie islamicAstroEpochRd, CivilDate.maxDate)
    | IslamicUmmAlQura =>
        let
          val y1Rd = uaqYearStartRd 1
        in
          if era = 0 then (CivilDate.minDate, CivilDate.fromRataDie (y1Rd - 1))
          else (CivilDate.fromRataDie y1Rd, CivilDate.maxDate)
        end
    | PersianAstro =>
        let
          val y1Rd = persianAstroYearStartRd 1
        in
          if era = 0 then (CivilDate.minDate, CivilDate.fromRataDie (y1Rd - 1))
          else (CivilDate.fromRataDie y1Rd, CivilDate.maxDate)
        end
    | PersianArithmetic =>
        if era = 0 then (CivilDate.minDate, CivilDate.fromRataDie (persianEpochRd - 1))
        else (CivilDate.fromRataDie persianEpochRd, CivilDate.maxDate)
    | Chinese =>
        let
          val (f, _) = yearRangeFor (Chinese, era, 1)
          val (_, l) = yearRangeFor (Chinese, era, 60)
        in
          (f, l)
        end
    | Coptic =>
        if era = 0 then (CivilDate.minDate, CivilDate.fromRataDie (copticEpochRd - 1))
        else (CivilDate.fromRataDie copticEpochRd, CivilDate.maxDate)
    | Ethiopic =>
        if era = 0 then (CivilDate.minDate, CivilDate.fromRataDie (ethiopicEpochRd - 1))
        else (CivilDate.fromRataDie ethiopicEpochRd, CivilDate.maxDate)
    | IndianCivil =>
        let
          val y1Rd = indianYearStartRd 1
        in
          if era = 0 then (CivilDate.minDate, CivilDate.fromRataDie (y1Rd - 1))
          else (CivilDate.fromRataDie y1Rd, CivilDate.maxDate)
        end
    | Japanese =>
        (case japaneseEraBounds era of
           SOME (lo, hi) => (CivilDate.fromRataDie lo, CivilDate.fromRataDie hi)
         | NONE => calErr "invalid Japanese era")

  fun bucketOf (sys, g) d =
    case g of
      GrainDay =>
        let
          val cd = fromCivilDate sys d
          val (yStart, _) = yearRangeFor (sys, #era cd, #year cd)
          val doy = CivilDate.diffDays (yStart, d) + 1
        in
          {
            first = d,
            last = d,
            system = sys,
            grain = GrainDay,
            era = #era cd,
            year = #year cd,
            index = doy,
            isLeap = false
          }
        end
    | GrainWeek =>
        (case sys of
           IsoWeek =>
             let
               val cd = fromCivilDate IsoWeek d
               val (f, l) = monthRangeFor (IsoWeek, #era cd, #year cd, #month cd, false)
             in
               {
                 first = f,
                 last = l,
                 system = IsoWeek,
                 grain = GrainWeek,
                 era = #era cd,
                 year = #year cd,
                 index = #month cd,
                 isLeap = (#month cd = 53)
               }
             end
         | Fiscal (FiscalRetail445 cfg) =>
             let
               val cd = fromCivilDate sys d
               val (yStart, _) = fiscal445YearBounds (cfg, #year cd)
               val off = CivilDate.toRataDie d - yStart
               val wIdx = (off div 7) + 1
               val f = clampRd (yStart + (wIdx - 1) * 7)
               val l = clampRd (yStart + wIdx * 7 - 1)
             in
               {
                 first = f,
                 last = l,
                 system = sys,
                 grain = GrainWeek,
                 era = #era cd,
                 year = #year cd,
                 index = wIdx,
                 isLeap = (wIdx = 53)
               }
             end
         | _ =>
             let
               val rd = CivilDate.toRataDie d
               val monDelta = (rd - 1) mod 7
               val fRd = rd - monDelta
               val lRd = fRd + 6
               val f = clampRd fRd
               val l = clampRd lRd
               val anchor = clampRd (fRd + 3) (* Thursday anchor for canonical week ownership *)
               val cd = fromCivilDate sys anchor
               val (yStart, _) = yearRangeFor (sys, #era cd, #year cd)
               val wIdx = (CivilDate.diffDays (yStart, anchor) div 7) + 1
             in
               {
                 first = f,
                 last = l,
                 system = sys,
                 grain = GrainWeek,
                 era = #era cd,
                 year = #year cd,
                 index = wIdx,
                 isLeap = (wIdx > 52)
               }
             end)
    | GrainMonth =>
        let
          val cd = fromCivilDate sys d
          val (f, l) = monthRangeFor (sys, #era cd, #year cd, #month cd, #isLeapMonth cd)
          val lp =
            case sys of
              IsoWeek => (#month cd = 53)
            | _ => #isLeapMonth cd
        in
          {
            first = f,
            last = l,
            system = sys,
            grain = GrainMonth,
            era = #era cd,
            year = #year cd,
            index = #month cd,
            isLeap = lp
          }
        end
    | GrainQuarter =>
        let
          val cd = fromCivilDate sys d
          val (q, f, l) = quarterForCalDate cd
        in
          {
            first = f,
            last = l,
            system = sys,
            grain = GrainQuarter,
            era = #era cd,
            year = #year cd,
            index = q,
            isLeap = false
          }
        end
    | GrainHalfYear =>
        let
          val cd = fromCivilDate sys d
          val (h, f, l) = halfYearForCalDate cd
        in
          {
            first = f,
            last = l,
            system = sys,
            grain = GrainHalfYear,
            era = #era cd,
            year = #year cd,
            index = h,
            isLeap = false
          }
        end
    | GrainYear =>
        let
          val cd = fromCivilDate sys d
          val (f, l) = yearRangeFor (sys, #era cd, #year cd)
        in
          {
            first = f,
            last = l,
            system = sys,
            grain = GrainYear,
            era = #era cd,
            year = #year cd,
            index = 0,
            isLeap = false
          }
        end
    | GrainEra =>
        let
          val cd = fromCivilDate sys d
          val (f, l) = eraRangeFor (sys, #era cd, d)
        in
          {
            first = f,
            last = l,
            system = sys,
            grain = GrainEra,
            era = #era cd,
            year = 0,
            index = 0,
            isLeap = false
          }
        end

  fun compareBucket (a : bucket, b : bucket) =
    case CivilDate.compare (#first a, #first b) of
      EQUAL => CivilDate.compare (#last a, #last b)
    | other => other

  fun bucketRange (b : bucket) = DateRange.closed (#first b, #last b)

  fun bucketParts (b : bucket) : bucket_parts = {
    system = #system b,
    grain = #grain b,
    era = #era b,
    year = #year b,
    index = #index b,
    isLeap = #isLeap b
  }

  val minRdBig = IntInf.fromInt minRd
  val maxRdBig = IntInf.fromInt maxRd
  val minStepAyBig = IntInf.fromInt ~1200000000
  val maxStepAyBig = IntInf.fromInt 1200000000
  val bigOne = IntInf.fromInt 1

  fun resolveBucketSpan (sys, g, startBig, endBig) =
    if IntInf.< (endBig, minRdBig) orelse IntInf.> (startBig, maxRdBig) then
      calErr "stepBucket moved outside representable dates"
    else
      let
        val witness = IntInf.toInt (if IntInf.< (startBig, minRdBig) then minRdBig else startBig)
      in
        bucketOf (sys, g) (CivilDate.fromRataDie witness)
      end

  fun stepLinearSub (sys, g, curAy, curSub0, perYear, n, spanFor) =
    let
      val perBig = IntInf.fromInt perYear
      val curIdx = IntInf.+ (IntInf.* (IntInf.fromInt curAy, perBig), IntInf.fromInt curSub0)
      val targetIdx = IntInf.+ (curIdx, IntInf.fromInt n)
      val (tAyBig, tSubBig) = IntInf.divMod (targetIdx, perBig)
    in
      if IntInf.< (tAyBig, minStepAyBig) orelse IntInf.> (tAyBig, maxStepAyBig) then
        calErr "stepBucket moved outside representable dates"
      else
        let
          val (startBig, endBig) = spanFor (IntInf.toInt tAyBig, IntInf.toInt tSubBig)
        in
          resolveBucketSpan (sys, g, startBig, endBig)
        end
    end

  fun hebrewMonthOffsetDays (ay, targetPos) =
    let
      fun walk ([], _, acc) = acc
        | walk (m :: rest, idx, acc) =
            if idx >= targetPos then acc
            else walk (rest, idx + 1, acc + hebrewDaysInMonthAstro (ay, m, m = 13))
    in
      walk (hebrewMonthSeq ay, 0, 0)
    end

  fun hebrewMonthsBeforeBig yBig =
    IntInf.div (IntInf.- (IntInf.* (big235, yBig), big234), big19)

  fun fixedMonthStartOpt (sys, ay, m) =
    case sys of
      Julian => SOME (IntInf.fromInt (julianYmdToRdUnchecked (ay, m, 1)))
    | Fiscal (FiscalMonthly cfg) =>
        let
          val (gy, gm) = fiscalMonthlyToGregYm (cfg, ay, m)
        in
          SOME (IntInf.fromInt (gregYmdToRdRaw (gy, gm, 1)))
        end
    | Fiscal (FiscalRetail445 cfg) =>
        let
          val (yStart, _) = fiscal445YearBounds (cfg, ay)
          fun sumPrev (k, acc) =
            if k >= m then acc
            else sumPrev (k + 1, acc + fiscal445MonthDays (cfg, ay, k))
        in
          SOME (IntInf.fromInt (yStart + sumPrev (1, 0)))
        end
    | IslamicTabularCivil => SOME (islamicTabularToRdBig (islamicCivilEpochRd, ay, m, 1))
    | IslamicTabularAstro => SOME (islamicTabularToRdBig (islamicAstroEpochRd, ay, m, 1))
    | IslamicUmmAlQura => SOME (IntInf.fromInt (uaqMonthStartRd (ay, m)))
    | PersianAstro =>
        let
          val yStart =
            if ay < ~4000 orelse ay > 10000 then persianArithYearStartRdBig ay
            else IntInf.fromInt (persianAstroYearStartRd ay)
        in
          SOME (IntInf.+ (yStart, IntInf.fromInt (persianMonthOffset m)))
        end
    | PersianArithmetic =>
        SOME (IntInf.+ (persianArithYearStartRdBig ay, IntInf.fromInt (persianMonthOffset m)))
    | Coptic => SOME (copticToRdBig (copticEpochRd, ay, m, 1))
    | Ethiopic => SOME (copticToRdBig (ethiopicEpochRd, ay, m, 1))
    | IndianCivil =>
        let
          val chaitraLen = if indianIsLeapAstro ay then 31 else 30
          val off =
            if m = 1 then 0
            else if m <= 6 then chaitraLen + (m - 2) * 31
            else chaitraLen + 155 + (m - 7) * 30
        in
          SOME (IntInf.fromInt (indianYearStartRd ay + off))
        end
    | _ => NONE

  fun fixedMonthsPerYearOpt sys =
    case sys of
      Julian => SOME 12
    | Fiscal _ => SOME 12
    | IslamicTabularCivil => SOME 12
    | IslamicTabularAstro => SOME 12
    | IslamicUmmAlQura => SOME 12
    | PersianAstro => SOME 12
    | PersianArithmetic => SOME 12
    | Coptic => SOME 13
    | Ethiopic => SOME 13
    | IndianCivil => SOME 12
    | _ => NONE

  fun bucketSignedYear (b : bucket) =
    case #system b of
      IsoWeek => #year b
    | Fiscal _ => #year b
    | _ => Option.valOf (eraYearToAstro (#era b, #year b))

  fun stepWeekLike (sys, g, b : bucket, n : int) =
    let
      val targetBig =
        if n > 0 then
          IntInf.+ (
            IntInf.fromInt (CivilDate.toRataDie (#last b)),
            IntInf.+ (bigOne, IntInf.* (IntInf.fromInt (n - 1), IntInf.fromInt 7)))
        else
          IntInf.+ (
            IntInf.fromInt (CivilDate.toRataDie (#first b)),
            IntInf.- (IntInf.* (IntInf.fromInt (n + 1), IntInf.fromInt 7), bigOne))
    in
      if IntInf.< (targetBig, minRdBig) orelse IntInf.> (targetBig, maxRdBig) then
        calErr "stepBucket moved outside representable dates"
      else
        bucketOf (sys, g) (CivilDate.fromRataDie (IntInf.toInt targetBig))
    end

  fun stepBucket (b : bucket, n : int) : bucket =
    if n = 0 then b
    else
      let
        val sys = #system b
        val g = #grain b
        fun stepFallback (cur0, k0) =
          let
            val _ =
              case (sys, g) of
                (Chinese, _) =>
                  if k0 > 300000 orelse k0 < ~300000 then
                    calErr "stepBucket moved outside representable dates"
                  else ()
              | (_, GrainEra) =>
                  if k0 > 400 orelse k0 < ~400 then
                    calErr "stepBucket moved outside representable dates"
                  else ()
              | _ => ()
            fun jumpIfUniform (cur : bucket, rem : int) =
              case (sys, g) of
                (Japanese, GrainMonth) =>
                  if rem < 0 andalso #era cur = 0 andalso #year cur < 1868 then
                    SOME (bucketOf (Japanese, GrainMonth) (#first (stepBucket (bucketOf (Gregorian, GrainMonth) (#first cur), rem))))
                  else if rem > 0 andalso #era cur = 5 andalso #year cur > 1 then
                    SOME (bucketOf (Japanese, GrainMonth) (#first (stepBucket (bucketOf (Gregorian, GrainMonth) (#first cur), rem))))
                  else NONE
              | (Japanese, GrainQuarter) =>
                  if rem < 0 andalso #era cur = 0 andalso #year cur < 1868 then
                    SOME (bucketOf (Japanese, GrainQuarter) (#first (stepBucket (bucketOf (Gregorian, GrainQuarter) (#first cur), rem))))
                  else if rem > 0 andalso #era cur = 5 andalso #year cur > 1 then
                    SOME (bucketOf (Japanese, GrainQuarter) (#first (stepBucket (bucketOf (Gregorian, GrainQuarter) (#first cur), rem))))
                  else NONE
              | (Japanese, GrainHalfYear) =>
                  if rem < 0 andalso #era cur = 0 andalso #year cur < 1868 then
                    SOME (bucketOf (Japanese, GrainHalfYear) (#first (stepBucket (bucketOf (Gregorian, GrainHalfYear) (#first cur), rem))))
                  else if rem > 0 andalso #era cur = 5 andalso #year cur > 1 then
                    SOME (bucketOf (Japanese, GrainHalfYear) (#first (stepBucket (bucketOf (Gregorian, GrainHalfYear) (#first cur), rem))))
                  else NONE
              | (Japanese, GrainYear) =>
                  if rem < 0 andalso #era cur = 0 andalso #year cur < 1868 then
                    SOME (bucketOf (Japanese, GrainYear) (#first (stepBucket (bucketOf (Gregorian, GrainYear) (#first cur), rem))))
                  else if rem > 0 andalso #era cur = 5 andalso #year cur > 1 then
                    SOME (bucketOf (Japanese, GrainYear) (#first (stepBucket (bucketOf (Gregorian, GrainYear) (#first cur), rem))))
                  else NONE
              | (JulianGregorian cutover, GrainMonth) =>
                  if rem < 0 andalso CivilDate.compare (#last cur, cutover) = LESS
                     andalso #year (julianRdToYmd (CivilDate.toRataDie (#last cur))) < #year (julianRdToYmd (CivilDate.toRataDie cutover)) then
                    SOME (bucketOf (sys, GrainMonth) (#first (stepBucket (bucketOf (Julian, GrainMonth) (#first cur), rem))))
                  else if rem > 0 andalso CivilDate.compare (#first cur, cutover) = GREATER
                     andalso #year (CivilDate.toYmd (#first cur)) > #year (CivilDate.toYmd cutover) then
                    SOME (bucketOf (sys, GrainMonth) (#first (stepBucket (bucketOf (Gregorian, GrainMonth) (#first cur), rem))))
                  else NONE
              | (JulianGregorian cutover, GrainQuarter) =>
                  if rem < 0 andalso CivilDate.compare (#last cur, cutover) = LESS
                     andalso #year (julianRdToYmd (CivilDate.toRataDie (#last cur))) < #year (julianRdToYmd (CivilDate.toRataDie cutover)) then
                    SOME (bucketOf (sys, GrainQuarter) (#first (stepBucket (bucketOf (Julian, GrainQuarter) (#first cur), rem))))
                  else if rem > 0 andalso CivilDate.compare (#first cur, cutover) = GREATER
                     andalso #year (CivilDate.toYmd (#first cur)) > #year (CivilDate.toYmd cutover) then
                    SOME (bucketOf (sys, GrainQuarter) (#first (stepBucket (bucketOf (Gregorian, GrainQuarter) (#first cur), rem))))
                  else NONE
              | (JulianGregorian cutover, GrainHalfYear) =>
                  if rem < 0 andalso CivilDate.compare (#last cur, cutover) = LESS
                     andalso #year (julianRdToYmd (CivilDate.toRataDie (#last cur))) < #year (julianRdToYmd (CivilDate.toRataDie cutover)) then
                    SOME (bucketOf (sys, GrainHalfYear) (#first (stepBucket (bucketOf (Julian, GrainHalfYear) (#first cur), rem))))
                  else if rem > 0 andalso CivilDate.compare (#first cur, cutover) = GREATER
                     andalso #year (CivilDate.toYmd (#first cur)) > #year (CivilDate.toYmd cutover) then
                    SOME (bucketOf (sys, GrainHalfYear) (#first (stepBucket (bucketOf (Gregorian, GrainHalfYear) (#first cur), rem))))
                  else NONE
              | (JulianGregorian cutover, GrainYear) =>
                  if rem < 0 andalso CivilDate.compare (#last cur, cutover) = LESS
                     andalso #year (julianRdToYmd (CivilDate.toRataDie (#last cur))) < #year (julianRdToYmd (CivilDate.toRataDie cutover)) then
                    SOME (bucketOf (sys, GrainYear) (#first (stepBucket (bucketOf (Julian, GrainYear) (#first cur), rem))))
                  else if rem > 0 andalso CivilDate.compare (#first cur, cutover) = GREATER
                     andalso #year (CivilDate.toYmd (#first cur)) > #year (CivilDate.toYmd cutover) then
                    SOME (bucketOf (sys, GrainYear) (#first (stepBucket (bucketOf (Gregorian, GrainYear) (#first cur), rem))))
                  else NONE
              | _ => NONE
            fun forward (0, cur) = cur
              | forward (k, cur) =
                  (case jumpIfUniform (cur, k) of
                     SOME jumped => jumped
                   | NONE =>
                       let
                         val nextDay = CivilDate.addDays (#last cur, 1)
                       in
                         forward (k - 1, bucketOf (sys, g) nextDay)
                       end)
            fun backward (0, cur) = cur
              | backward (k, cur) =
                  (case jumpIfUniform (cur, k) of
                     SOME jumped => jumped
                   | NONE =>
                       let
                         val prevDay = CivilDate.addDays (#first cur, ~1)
                       in
                         backward (k + 1, bucketOf (sys, g) prevDay)
                       end)
          in
            if k0 > 0 then forward (k0, cur0) else backward (k0, cur0)
          end
      in
        case (sys, g) of
          (_, GrainDay) =>
            bucketOf (sys, GrainDay) (CivilDate.addDays (#first b, n))
        | (_, GrainWeek) => stepWeekLike (sys, GrainWeek, b, n)
        | (IsoWeek, GrainMonth) => stepWeekLike (IsoWeek, GrainMonth, b, n)
        | (Gregorian, GrainMonth) =>
            let
              val d1 = CivilDate.addPeriod CivilDate.ConstrainEndOfMonth (#first b, {years = 0, months = n, weeks = 0, days = 0})
            in
              bucketOf (Gregorian, GrainMonth) d1
            end
        | (Gregorian, GrainQuarter) =>
            let
              val mBig = IntInf.* (IntInf.fromInt n, IntInf.fromInt 3)
              val mInt = IntInf.toInt mBig handle Overflow => calErr "stepBucket overflow"
              val d1 = CivilDate.addPeriod CivilDate.ConstrainEndOfMonth (#first b, {years = 0, months = mInt, weeks = 0, days = 0})
            in
              bucketOf (Gregorian, GrainQuarter) d1
            end
        | (Gregorian, GrainHalfYear) =>
            let
              val mBig = IntInf.* (IntInf.fromInt n, IntInf.fromInt 6)
              val mInt = IntInf.toInt mBig handle Overflow => calErr "stepBucket overflow"
              val d1 = CivilDate.addPeriod CivilDate.ConstrainEndOfMonth (#first b, {years = 0, months = mInt, weeks = 0, days = 0})
            in
              bucketOf (Gregorian, GrainHalfYear) d1
            end
        | (Gregorian, GrainYear) =>
            let
              val d1 = CivilDate.addPeriod CivilDate.ConstrainEndOfMonth (#first b, {years = n, months = 0, weeks = 0, days = 0})
            in
              bucketOf (Gregorian, GrainYear) d1
            end
        | (IsoWeek, GrainYear) =>
            stepLinearSub (IsoWeek, GrainYear, #year b, 0, 1, n, fn (ay, _) =>
              (IntInf.fromInt (isoWeekMonRdRaw (ay, 1)),
               IntInf.fromInt (isoWeekMonRdRaw (ay + 1, 1) - 1)))
        | (IsoWeek, GrainHalfYear) =>
            stepLinearSub (IsoWeek, GrainHalfYear, #year b, #index b - 1, 2, n, fn (ay, sub0) =>
              if sub0 = 0 then
                (IntInf.fromInt (isoWeekMonRdRaw (ay, 1)),
                 IntInf.fromInt (isoWeekMonRdRaw (ay, 27) - 1))
              else
                (IntInf.fromInt (isoWeekMonRdRaw (ay, 27)),
                 IntInf.fromInt (isoWeekMonRdRaw (ay + 1, 1) - 1)))
        | (IsoWeek, GrainQuarter) =>
            stepLinearSub (IsoWeek, GrainQuarter, #year b, #index b - 1, 4, n, fn (ay, sub0) =>
              let
                val wStart = sub0 * 13 + 1
                val sRd = isoWeekMonRdRaw (ay, wStart)
                val nextRd =
                  if sub0 < 3 then isoWeekMonRdRaw (ay, wStart + 13)
                  else isoWeekMonRdRaw (ay + 1, 1)
              in
                (IntInf.fromInt sRd, IntInf.fromInt (nextRd - 1))
              end)
        | (Hebrew, GrainYear) =>
            stepLinearSub (Hebrew, GrainYear, bucketSignedYear b, 0, 1, n, fn (ay, _) =>
              (hebrewNewYearRdBig ay, IntInf.- (hebrewNewYearRdBig (ay + 1), bigOne)))
        | (Hebrew, GrainHalfYear) =>
            stepLinearSub (Hebrew, GrainHalfYear, bucketSignedYear b, #index b - 1, 2, n, fn (ay, sub0) =>
              let
                val ny = hebrewNewYearRdBig ay
                val nisanPos = if hebrewIsLeapAstro ay then 7 else 6
                val nisanStart = IntInf.+ (ny, IntInf.fromInt (hebrewMonthOffsetDays (ay, nisanPos)))
              in
                if sub0 = 0 then (ny, IntInf.- (nisanStart, bigOne))
                else (nisanStart, IntInf.- (hebrewNewYearRdBig (ay + 1), bigOne))
              end)
        | (Hebrew, GrainQuarter) =>
            stepLinearSub (Hebrew, GrainQuarter, bucketSignedYear b, #index b - 1, 4, n, fn (ay, sub0) =>
              let
                val ny = hebrewNewYearRdBig ay
                val nisanPos = if hebrewIsLeapAstro ay then 7 else 6
              in
                case sub0 of
                  0 => (ny, IntInf.- (IntInf.+ (ny, IntInf.fromInt (hebrewMonthOffsetDays (ay, 3))), bigOne))
                | 1 => (IntInf.+ (ny, IntInf.fromInt (hebrewMonthOffsetDays (ay, 3))),
                        IntInf.- (IntInf.+ (ny, IntInf.fromInt (hebrewMonthOffsetDays (ay, nisanPos))), bigOne))
                | 2 => (IntInf.+ (ny, IntInf.fromInt (hebrewMonthOffsetDays (ay, nisanPos))),
                        IntInf.- (IntInf.+ (ny, IntInf.fromInt (hebrewMonthOffsetDays (ay, nisanPos + 3))), bigOne))
                | _ => (IntInf.+ (ny, IntInf.fromInt (hebrewMonthOffsetDays (ay, nisanPos + 3))),
                        IntInf.- (hebrewNewYearRdBig (ay + 1), bigOne))
              end)
        | (Hebrew, GrainMonth) =>
            let
              val curAy = bucketSignedYear b
              val curPos =
                if #index b >= 7 then #index b - 7
                else (if hebrewIsLeapAstro curAy then 7 else 6) + (#index b - 1)
              val targetM =
                IntInf.+ (
                  IntInf.+ (hebrewMonthsBeforeBig (IntInf.fromInt curAy), IntInf.fromInt curPos),
                  IntInf.fromInt n)
              val y0 = IntInf.div (IntInf.+ (IntInf.* (big19, targetM), big234), big235)
              fun refine y =
                if IntInf.<= (hebrewMonthsBeforeBig (IntInf.+ (y, bigOne)), targetM) then
                  refine (IntInf.+ (y, bigOne))
                else if IntInf.> (hebrewMonthsBeforeBig y, targetM) then
                  refine (IntInf.- (y, bigOne))
                else y
              val tAyBig = refine y0
            in
              if IntInf.< (tAyBig, minStepAyBig) orelse IntInf.> (tAyBig, maxStepAyBig) then
                calErr "stepBucket moved outside representable dates"
              else
                let
                  val tAy = IntInf.toInt tAyBig
                  val tPos = IntInf.toInt (IntInf.- (targetM, hebrewMonthsBeforeBig tAyBig))
                  val tMonth = List.nth (hebrewMonthSeq tAy, tPos)
                  val startBig = IntInf.+ (hebrewNewYearRdBig tAy, IntInf.fromInt (hebrewMonthOffsetDays (tAy, tPos)))
                  val endBig = IntInf.+ (startBig, IntInf.fromInt (hebrewDaysInMonthAstro (tAy, tMonth, tMonth = 13) - 1))
                in
                  resolveBucketSpan (Hebrew, GrainMonth, startBig, endBig)
                end
            end
        | _ =>
            (case fixedMonthsPerYearOpt sys of
               NONE => stepFallback (b, n)
             | SOME mPerYear =>
                 let
                   fun startOf (ay, m) = Option.valOf (fixedMonthStartOpt (sys, ay, m))
                 in
                   case g of
                     GrainYear =>
                       stepLinearSub (sys, GrainYear, bucketSignedYear b, 0, 1, n, fn (ay, _) =>
                         (startOf (ay, 1), IntInf.- (startOf (ay + 1, 1), bigOne)))
                   | GrainHalfYear =>
                       stepLinearSub (sys, GrainHalfYear, bucketSignedYear b, #index b - 1, 2, n, fn (ay, sub0) =>
                         if sub0 = 0 then (startOf (ay, 1), IntInf.- (startOf (ay, 7), bigOne))
                         else (startOf (ay, 7), IntInf.- (startOf (ay + 1, 1), bigOne)))
                   | GrainQuarter =>
                       stepLinearSub (sys, GrainQuarter, bucketSignedYear b, #index b - 1, 4, n, fn (ay, sub0) =>
                         if sub0 < 3 then
                           let
                             val m = sub0 * 3 + 1
                           in
                             (startOf (ay, m), IntInf.- (startOf (ay, m + 3), bigOne))
                           end
                         else
                           (startOf (ay, 10), IntInf.- (startOf (ay + 1, 1), bigOne)))
                   | GrainMonth =>
                       stepLinearSub (sys, GrainMonth, bucketSignedYear b, #index b - 1, mPerYear, n, fn (ay, sub0) =>
                         let
                           val m = sub0 + 1
                           val nextS = if m = mPerYear then startOf (ay + 1, 1) else startOf (ay, m + 1)
                         in
                           (startOf (ay, m), IntInf.- (nextS, bigOne))
                         end)
                   | _ => stepFallback (b, n)
                 end)
      end

  fun bucketsInRange {system, grain, range, maxBuckets} =
    if maxBuckets < 0 then
      calErr "bucketsInRange: maxBuckets must be non-negative"
    else
      case DateRange.bounds range of
        NONE => []
      | SOME {first, last} =>
          let
            fun go (cur : bucket, count, acc) =
              if count > maxBuckets then
                calErr "bucketsInRange: bucket count exceeds maxBuckets"
              else
                let
                  val acc' = cur :: acc
                in
                  if CivilDate.compare (#last cur, last) <> LESS then
                    List.rev acc'
                  else
                    let
                      val nextDay = CivilDate.addDays (#last cur, 1)
                    in
                      go (bucketOf (system, grain) nextDay, count + 1, acc')
                    end
                end
          in
            go (bucketOf (system, grain) first, 1, [])
          end
end
