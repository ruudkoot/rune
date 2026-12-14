(* Unboxed 63-bit Rata Die proleptic Gregorian civil dates, ISO-8601 week dates,
   astronomical Julian Day Numbers, and calendar-relative period arithmetic
   (docs/plans/lib/calendar.md, M1). *)

(* Implements: CIVIL_DATE *)
structure CivilDate :> CIVIL_DATE =
struct
  type t = int

  exception CalendarError of string

  datatype weekday = Mon | Tue | Wed | Thu | Fri | Sat | Sun

  datatype roll_month_mode =
      ConstrainEndOfMonth
    | OverflowMonth
    | PreserveEndOfMonth
    | RejectInvalidDay

  type ymd = {year : int, month : int, day : int}

  type iso_week = {weekYear : int, week : int, weekday : weekday}

  type period = {years : int, months : int, weeks : int, days : int}

  val minYear = ~1000000000
  val maxYear = 1000000000
  val minRd = ~365242500365
  val maxRd = 365242500000
  val unixEpochRd = 719163
  val rataDieEpochRd = 1
  val jdnOffset = 1721425
  val mjdOffset = 678576

  val minUnix = minRd - unixEpochRd
  val maxUnix = maxRd - unixEpochRd
  val minJdn = minRd + jdnOffset
  val maxJdn = maxRd + jdnOffset
  val minMjd = minRd - mjdOffset
  val maxMjd = maxRd - mjdOffset

  val minRdBig = IntInf.fromInt minRd
  val maxRdBig = IntInf.fromInt maxRd
  val minYearSafeBig = IntInf.fromInt (minYear - 2)
  val maxYearSafeBig = IntInf.fromInt (maxYear + 2)
  val twelveBig = IntInf.fromInt 12
  val sevenBig = IntInf.fromInt 7

  val monthStartDoy = Vector.fromList [0, 31, 59, 90, 120, 151, 181, 212, 243, 273, 304, 334]

  val unixEpoch : t = unixEpochRd
  val rataDieEpoch : t = rataDieEpochRd
  val minDate : t = minRd
  val maxDate : t = maxRd

  fun isLeapYear y =
    (y mod 4 = 0 andalso y mod 100 <> 0) orelse (y mod 400 = 0)

  fun daysInMonthUnchecked (y, m) =
    case m of
      1 => 31
    | 2 => if isLeapYear y then 29 else 28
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
    | _ => raise CalendarError ("CivilDate.daysInMonth: invalid month " ^ Int.toString m)

  fun daysInMonth (y, m) = daysInMonthUnchecked (y, m)

  fun daysInYear y = if isLeapYear y then 366 else 365

  (* Neri-Schneider (2023) forward Euclidean Affine Function. *)
  fun fromYmdUnchecked (y, m, d) =
    let
      val y' = if m <= 2 then y - 1 else y
      val m' = if m <= 2 then m + 9 else m - 3
      val e = y' div 400
      val ye = y' - 400 * e
      val dy = (153 * m' + 2) div 5 + d - 1
    in
      146097 * e + 365 * ye + ye div 4 - ye div 100 + dy - 305
    end

  (* Neri-Schneider (2023) inverse Euclidean Affine Function. *)
  fun toYmd r =
    let
      val z = r + 305
      val e = z div 146097
      val de = z - 146097 * e
      val c = (4 * de + 3) div 146097
      val dc = de - (146097 * c) div 4
      val yc = (4 * dc + 3) div 1461
      val dy = dc - (1461 * yc) div 4
      val mp = (5 * dy + 2) div 153
      val day = dy - (153 * mp + 2) div 5 + 1
      val month = if mp < 10 then mp + 3 else mp - 9
      val year = 400 * e + 100 * c + yc + (if month <= 2 then 1 else 0)
    in
      {year = year, month = month, day = day}
    end

  fun fromRataDie rd =
    if rd < minRd orelse rd > maxRd then
      raise CalendarError "CivilDate.fromRataDie: date out of representable range"
    else
      rd

  fun toRataDie d = d

  fun fromUnixDays u =
    if u < minUnix orelse u > maxUnix then
      raise CalendarError "CivilDate.fromUnixDays: date out of representable range"
    else
      u + unixEpochRd

  fun toUnixDays d = d - unixEpochRd

  fun fromJdn jdn =
    if jdn < minJdn orelse jdn > maxJdn then
      raise CalendarError "CivilDate.fromJdn: date out of representable range"
    else
      jdn - jdnOffset

  fun toJdn d = d + jdnOffset

  fun fromMjd mjd =
    if mjd < minMjd orelse mjd > maxMjd then
      raise CalendarError "CivilDate.fromMjd: date out of representable range"
    else
      mjd + mjdOffset

  fun toMjd d = d - mjdOffset

  fun fromYmdOpt ({year, month, day} : ymd) =
    if year < minYear orelse year > maxYear then NONE
    else if month < 1 orelse month > 12 then NONE
    else
      let
        val dim = daysInMonthUnchecked (year, month)
      in
        if day < 1 orelse day > dim then NONE
        else SOME (fromYmdUnchecked (year, month, day))
      end

  fun fromYmd (ymd as {year, month, day}) =
    case fromYmdOpt ymd of
      SOME d => d
    | NONE =>
        raise CalendarError (
          "CivilDate.fromYmd: invalid date "
          ^ Int.toString year ^ "-" ^ Int.toString month ^ "-" ^ Int.toString day)

  fun fromOrdinal {year, dayOfYear} =
    if year < minYear orelse year > maxYear then
      raise CalendarError "CivilDate.fromOrdinal: year out of representable range"
    else if dayOfYear < 1 orelse dayOfYear > daysInYear year then
      raise CalendarError "CivilDate.fromOrdinal: dayOfYear out of range"
    else
      fromYmdUnchecked (year, 1, 1) + (dayOfYear - 1)

  fun toOrdinal d =
    let
      val {year, month, day} = toYmd d
      val leapAdj = if month > 2 andalso isLeapYear year then 1 else 0
    in
      {year = year, dayOfYear = Vector.sub (monthStartDoy, month - 1) + day + leapAdj}
    end

  fun weekdayToIso wd =
    case wd of
      Mon => 1
    | Tue => 2
    | Wed => 3
    | Thu => 4
    | Fri => 5
    | Sat => 6
    | Sun => 7

  fun weekdayFromIso n =
    case n of
      1 => Mon
    | 2 => Tue
    | 3 => Wed
    | 4 => Thu
    | 5 => Fri
    | 6 => Sat
    | 7 => Sun
    | _ => raise CalendarError ("CivilDate.weekdayFromIso: invalid ISO weekday " ^ Int.toString n)

  fun weekday d =
    case (d - 1) mod 7 of
      0 => Mon
    | 1 => Tue
    | 2 => Wed
    | 3 => Thu
    | 4 => Fri
    | 5 => Sat
    | _ => Sun

  fun isoWeeksInYear y =
    let
      val y400 = y mod 400
      val jan1Rd = fromYmdUnchecked (y400, 1, 1)
      val jan1Dow = ((jan1Rd - 1) mod 7) + 1
    in
      if jan1Dow = 4 orelse (jan1Dow = 3 andalso isLeapYear y400) then 53 else 52
    end

  fun fromIsoWeek ({weekYear, week, weekday = wd} : iso_week) =
    if weekYear < minYear - 1 orelse weekYear > maxYear + 1 then
      raise CalendarError "CivilDate.fromIsoWeek: weekYear out of representable range"
    else
      let
        val maxWeeks = isoWeeksInYear weekYear
      in
        if week < 1 orelse week > maxWeeks then
          raise CalendarError "CivilDate.fromIsoWeek: week out of range"
        else
          let
            val jan4 = fromYmdUnchecked (weekYear, 1, 4)
            val jan4Dow = ((jan4 - 1) mod 7) + 1
            val week1Mon = jan4 - (jan4Dow - 1)
            val rd = week1Mon + (week - 1) * 7 + (weekdayToIso wd - 1)
          in
            fromRataDie rd
          end
      end

  fun toIsoWeek d =
    let
      val {year, dayOfYear} = toOrdinal d
      val wd = weekday d
      val dow = weekdayToIso wd
      val rawWeek = (dayOfYear - dow + 10) div 7
    in
      if rawWeek < 1 then
        {weekYear = year - 1, week = isoWeeksInYear (year - 1), weekday = wd}
      else if rawWeek > isoWeeksInYear year then
        {weekYear = year + 1, week = 1, weekday = wd}
      else
        {weekYear = year, week = rawWeek, weekday = wd}
    end

  fun quarter d =
    let
      val {month, ...} = toYmd d
    in
      ((month - 1) div 3) + 1
    end

  fun isEndOfMonth d =
    let
      val {year, month, day} = toYmd d
    in
      day = daysInMonthUnchecked (year, month)
    end

  fun startOfMonth d =
    let
      val {year, month, ...} = toYmd d
    in
      fromYmdUnchecked (year, month, 1)
    end

  fun endOfMonth d =
    let
      val {year, month, ...} = toYmd d
    in
      fromYmdUnchecked (year, month, daysInMonthUnchecked (year, month))
    end

  fun startOfQuarter d =
    let
      val {year, month, ...} = toYmd d
      val qm = ((month - 1) div 3) * 3 + 1
    in
      fromYmdUnchecked (year, qm, 1)
    end

  fun endOfQuarter d =
    let
      val {year, month, ...} = toYmd d
      val qmEnd = ((month - 1) div 3) * 3 + 3
    in
      fromYmdUnchecked (year, qmEnd, daysInMonthUnchecked (year, qmEnd))
    end

  fun startOfYear d =
    let
      val {year, ...} = toYmd d
    in
      fromYmdUnchecked (year, 1, 1)
    end

  fun endOfYear d =
    let
      val {year, ...} = toYmd d
    in
      fromYmdUnchecked (year, 12, 31)
    end

  fun addDays (d, n) =
    if n > maxRd - d orelse n < minRd - d then
      raise CalendarError "CivilDate.addDays: resulting date out of representable range"
    else
      d + n

  fun diffDays (d1, d2) = d2 - d1

  fun nextWeekday (d, target) =
    let
      val delta = ((weekdayToIso target - weekdayToIso (weekday d) - 1) mod 7) + 1
    in
      addDays (d, delta)
    end

  fun prevWeekday (d, target) =
    let
      val delta = ((weekdayToIso (weekday d) - weekdayToIso target - 1) mod 7) + 1
    in
      addDays (d, ~delta)
    end

  fun onOrAfterWeekday (d, target) =
    let
      val delta = (weekdayToIso target - weekdayToIso (weekday d)) mod 7
    in
      addDays (d, delta)
    end

  fun onOrBeforeWeekday (d, target) =
    let
      val delta = (weekdayToIso (weekday d) - weekdayToIso target) mod 7
    in
      addDays (d, ~delta)
    end

  fun nthWeekdayOfMonth {year, month, weekday = target, nth} =
    if year < minYear orelse year > maxYear then
      raise CalendarError "CivilDate.nthWeekdayOfMonth: year out of representable range"
    else if month < 1 orelse month > 12 then
      raise CalendarError "CivilDate.nthWeekdayOfMonth: invalid month"
    else if nth = 0 orelse nth > 5 orelse nth < ~5 then
      raise CalendarError "CivilDate.nthWeekdayOfMonth: nth occurrence out of range"
    else if nth > 0 then
      let
        val firstDay = fromYmdUnchecked (year, month, 1)
        val firstMatch = onOrAfterWeekday (firstDay, target)
        val candidate = firstMatch + (nth - 1) * 7
        val lastDay = fromYmdUnchecked (year, month, daysInMonthUnchecked (year, month))
      in
        if candidate > lastDay then
          raise CalendarError "CivilDate.nthWeekdayOfMonth: occurrence does not exist in month"
        else
          candidate
      end
    else
      let
        val firstDay = fromYmdUnchecked (year, month, 1)
        val lastDay = fromYmdUnchecked (year, month, daysInMonthUnchecked (year, month))
        val lastMatch = onOrBeforeWeekday (lastDay, target)
        val candidate = lastMatch + (nth + 1) * 7
      in
        if candidate < firstDay then
          raise CalendarError "CivilDate.nthWeekdayOfMonth: occurrence does not exist in month"
        else
          candidate
      end

  val zeroPeriod : period = {years = 0, months = 0, weeks = 0, days = 0}

  fun negatePeriod ({years, months, weeks, days} : period) : period =
    {years = ~years, months = ~months, weeks = ~weeks, days = ~days}
    handle Overflow => raise CalendarError "CivilDate.negatePeriod: integer overflow"

  fun addPeriod mode (d, {years, months, weeks, days} : period) =
    let
      val {year = y0, month = m0, day = d0} = toYmd d
      val totalMonths =
        IntInf.+ (
          IntInf.+ (IntInf.* (IntInf.fromInt y0, twelveBig), IntInf.fromInt (m0 - 1)),
          IntInf.+ (IntInf.* (IntInf.fromInt years, twelveBig), IntInf.fromInt months))
      val (y1Big, m1ZeroBig) = IntInf.divMod (totalMonths, twelveBig)
    in
      if IntInf.< (y1Big, minYearSafeBig) orelse IntInf.> (y1Big, maxYearSafeBig) then
        raise CalendarError "CivilDate.addPeriod: resulting year out of representable range"
      else
        let
          val y1 = IntInf.toInt y1Big
          val m1 = IntInf.toInt m1ZeroBig + 1
          val dim0 = daysInMonthUnchecked (y0, m0)
          val dim1 = daysInMonthUnchecked (y1, m1)
          val baseRd =
            case mode of
              ConstrainEndOfMonth =>
                fromYmdUnchecked (y1, m1, Int.min (d0, dim1))
            | OverflowMonth =>
                fromYmdUnchecked (y1, m1, 1) + (d0 - 1)
            | PreserveEndOfMonth =>
                let
                  val targetDay = if d0 = dim0 then dim1 else Int.min (d0, dim1)
                in
                  fromYmdUnchecked (y1, m1, targetDay)
                end
            | RejectInvalidDay =>
                if d0 > dim1 then
                  raise CalendarError "CivilDate.addPeriod: target month lacks source day"
                else
                  fromYmdUnchecked (y1, m1, d0)
          val deltaDaysBig =
            IntInf.+ (IntInf.* (IntInf.fromInt weeks, sevenBig), IntInf.fromInt days)
          val finalRdBig = IntInf.+ (IntInf.fromInt baseRd, deltaDaysBig)
        in
          if IntInf.< (finalRdBig, minRdBig) orelse IntInf.> (finalRdBig, maxRdBig) then
            raise CalendarError "CivilDate.addPeriod: resulting date out of representable range"
          else
            IntInf.toInt finalRdBig
        end
    end

  fun addMonthsConstrained (d, deltaMonths) =
    addPeriod ConstrainEndOfMonth (d, {years = 0, months = deltaMonths, weeks = 0, days = 0})

  fun diffPeriod (d1, d2) =
    if d1 = d2 then
      zeroPeriod
    else
      let
        val {year = y1, month = m1, ...} = toYmd d1
        val {year = y2, month = m2, ...} = toYmd d2
        val tentative = (y2 - y1) * 12 + (m2 - m1)
        val cand = addMonthsConstrained (d1, tentative)
      in
        if d1 < d2 then
          let
            val totalMonths = if cand > d2 then tentative - 1 else tentative
            val anchor = if totalMonths = tentative then cand else addMonthsConstrained (d1, totalMonths)
            val remDays = d2 - anchor
          in
            {years = totalMonths div 12, months = totalMonths mod 12, weeks = 0, days = remDays}
          end
        else
          let
            val totalMonths = if cand < d2 then tentative + 1 else tentative
            val anchor = if totalMonths = tentative then cand else addMonthsConstrained (d1, totalMonths)
            val remDays = d2 - anchor
          in
            {years = Int.quot (totalMonths, 12), months = Int.rem (totalMonths, 12), weeks = 0, days = remDays}
          end
      end

  fun compare (a, b) = Int.compare (a, b)
  fun min (a, b) = if a <= b then a else b
  fun max (a, b) = if a >= b then a else b

  fun basisMonthToInt m =
    case m of
      Date.Jan => 1
    | Date.Feb => 2
    | Date.Mar => 3
    | Date.Apr => 4
    | Date.May => 5
    | Date.Jun => 6
    | Date.Jul => 7
    | Date.Aug => 8
    | Date.Sep => 9
    | Date.Oct => 10
    | Date.Nov => 11
    | Date.Dec => 12

  fun intToBasisMonth m =
    case m of
      1 => Date.Jan
    | 2 => Date.Feb
    | 3 => Date.Mar
    | 4 => Date.Apr
    | 5 => Date.May
    | 6 => Date.Jun
    | 7 => Date.Jul
    | 8 => Date.Aug
    | 9 => Date.Sep
    | 10 => Date.Oct
    | 11 => Date.Nov
    | 12 => Date.Dec
    | _ => raise CalendarError "CivilDate.toBasisDateUtc: invalid month"

  fun fromBasisDate bd =
    fromYmd {
      year = Date.year bd,
      month = basisMonthToInt (Date.month bd),
      day = Date.day bd
    }

  fun toBasisDateUtc d =
    let
      val {year, month, day} = toYmd d
    in
      Date.date {
        year = year,
        month = intToBasisMonth month,
        day = day,
        hour = 0,
        minute = 0,
        second = 0,
        offset = SOME Time.zeroTime
      }
      handle Date.Date => raise CalendarError "CivilDate.toBasisDateUtc: Basis Date conversion failed"
    end
end
