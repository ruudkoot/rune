(* Exact civil durations, unzoned plain date-times, unambiguous UTC instants,
   astronomical Julian Dates, and the embedded IERS leap-second TAI bridge
   (docs/plans/lib/calendar.md, M2). *)

(* Implements: DATE_TIME *)
structure DateTime :> DATE_TIME =
struct
  type duration = {days : int, nanos : int}

  type plain = {date : CivilDate.t, time : TimeOfDay.t}

  type instant = {utcDays : int, utcNanos : int}

  datatype leap_second_mode =
      ClampTo59_999999999
    | RollToNextSecond
    | ValidateIersTable
    | RejectLeapSecond

  type leap_entry = {
    effectiveDate : CivilDate.t,
    taiMinusUtcSec : int
  }

  type leap_table = leap_entry vector

  val nanosPerSec = TimeOfDay.nanosPerSecond
  val nanosPerDay = TimeOfDay.nanosPerDay
  val secsPerDay = 86400

  val nanosPerSecBig = IntInf.fromInt nanosPerSec
  val nanosPerMilliBig = IntInf.fromInt 1000000
  val nanosPerMicroBig = IntInf.fromInt 1000
  val nanosPerDayBig = IntInf.fromInt nanosPerDay
  val secsPerDayBig = IntInf.fromInt secsPerDay
  val zeroBig = IntInf.fromInt 0
  val tenBig = IntInf.fromInt 10

  val unixEpochRd = CivilDate.toRataDie CivilDate.unixEpoch
  val unixEpochRdBig = IntInf.fromInt unixEpochRd
  val ntpEpochRd = CivilDate.toRataDie (CivilDate.fromYmd {year = 1900, month = 1, day = 1})
  val ntpEpochRdBig = IntInf.fromInt ntpEpochRd
  val minRd = CivilDate.toRataDie CivilDate.minDate
  val maxRd = CivilDate.toRataDie CivilDate.maxDate
  val minRdBig = IntInf.fromInt minRd
  val maxRdBig = IntInf.fromInt maxRd

  val nanosPerDayReal = 8.64e13
  val jdRdOffset = 1721424.5
  val mjdRdOffset = 678576.0
  val minRdRealBound = Real.fromInt (minRd - 1)
  val maxRdRealBound = Real.fromInt (maxRd + 1)

  (* ---- Duration ---- *)

  val zeroDuration : duration = {days = 0, nanos = 0}

  fun normalizeDurationBig totalNanos : duration =
    let
      val (daysBig, nanosBig) = IntInf.divMod (totalNanos, nanosPerDayBig)
      val days =
        IntInf.toInt daysBig
        handle Overflow =>
          raise CivilDate.CalendarError "DateTime: duration day count overflows int"
    in
      {days = days, nanos = IntInf.toInt nanosBig}
    end

  fun durationFromNanos ns = normalizeDurationBig ns
  fun durationFromMicros us = normalizeDurationBig (IntInf.* (us, nanosPerMicroBig))
  fun durationFromMillis ms = normalizeDurationBig (IntInf.* (ms, nanosPerMilliBig))
  fun durationFromSeconds s = normalizeDurationBig (IntInf.* (s, nanosPerSecBig))

  fun durationFromDaysNanos (days, nanos) =
    let
      val total = IntInf.+ (IntInf.* (IntInf.fromInt days, nanosPerDayBig), IntInf.fromInt nanos)
    in
      normalizeDurationBig total
    end

  fun durationToDaysNanos ({days, nanos} : duration) = (days, nanos)

  fun durationToTotalNanos ({days, nanos} : duration) =
    IntInf.+ (IntInf.* (IntInf.fromInt days, nanosPerDayBig), IntInf.fromInt nanos)

  fun durationToSecondsReal ({days, nanos} : duration) =
    Real.fromInt days * 86400.0 + Real.fromInt nanos / 1.0e9

  fun durationAdd ({days = d1, nanos = n1} : duration, {days = d2, nanos = n2} : duration) : duration =
    let
      val sumNanos = n1 + n2
      val (carry, nanos) =
        if sumNanos >= nanosPerDay then (1, sumNanos - nanosPerDay)
        else (0, sumNanos)
      val daysBig =
        IntInf.+ (IntInf.+ (IntInf.fromInt d1, IntInf.fromInt d2), IntInf.fromInt carry)
      val days =
        IntInf.toInt daysBig
        handle Overflow =>
          raise CivilDate.CalendarError "DateTime.durationAdd: duration overflows int"
    in
      {days = days, nanos = nanos}
    end

  fun durationNeg ({days, nanos} : duration) : duration =
    if nanos = 0 then
      let
        val d =
          Int.~ days
          handle Overflow =>
            raise CivilDate.CalendarError "DateTime.durationNeg: duration overflows int"
      in
        {days = d, nanos = 0}
      end
    else
      let
        val dBig = IntInf.- (IntInf.~ (IntInf.fromInt days), IntInf.fromInt 1)
        val d =
          IntInf.toInt dBig
          handle Overflow =>
            raise CivilDate.CalendarError "DateTime.durationNeg: duration overflows int"
      in
        {days = d, nanos = nanosPerDay - nanos}
      end

  fun durationSub (a, b) =
    normalizeDurationBig (IntInf.- (durationToTotalNanos a, durationToTotalNanos b))

  fun durationAbs (d as {days, ...} : duration) =
    if days < 0 then durationNeg d else d

  fun durationScale (d, k) =
    normalizeDurationBig (IntInf.* (durationToTotalNanos d, IntInf.fromInt k))

  fun compareDuration ({days = d1, nanos = n1} : duration, {days = d2, nanos = n2} : duration) =
    case Int.compare (d1, d2) of
      EQUAL => Int.compare (n1, n2)
    | other => other

  fun durationFromBasisTime t =
    durationFromMicros (Time.toMicroseconds t)

  fun durationToBasisTime d =
    let
      val micros = IntInf.quot (durationToTotalNanos d, nanosPerMicroBig)
    in
      Time.fromMicroseconds micros
      handle Time.Time =>
        raise CivilDate.CalendarError "DateTime.durationToBasisTime: duration outside Basis Time range"
    end

  (* ---- PlainDateTime ---- *)

  fun makePlain (date, time) : plain = {date = date, time = time}
  fun plainDate ({date, ...} : plain) = date
  fun plainTime ({time, ...} : plain) = time

  fun shiftRdNanos (rd, nanos, {days = dAdd, nanos = nAdd} : duration) =
    let
      val sumNanos = nanos + nAdd
      val (carry, newNanos) =
        if sumNanos >= nanosPerDay then (1, sumNanos - nanosPerDay)
        else (0, sumNanos)
      val newRdBig =
        IntInf.+ (
          IntInf.fromInt rd,
          IntInf.+ (IntInf.fromInt dAdd, IntInf.fromInt carry))
    in
      if IntInf.< (newRdBig, minRdBig) orelse IntInf.> (newRdBig, maxRdBig) then
        raise CivilDate.CalendarError "DateTime: shifted date-time out of representable range"
      else
        (IntInf.toInt newRdBig, newNanos)
    end

  fun plainAddDuration ({date, time} : plain, dur : duration) : plain =
    let
      val (newRd, newNanos) =
        shiftRdNanos (CivilDate.toRataDie date, TimeOfDay.toNanos time, dur)
    in
      {date = CivilDate.fromRataDie newRd, time = TimeOfDay.fromNanos newNanos}
    end

  fun plainDiff ({date = d1, time = t1} : plain, {date = d2, time = t2} : plain) : duration =
    let
      val dDiff = CivilDate.diffDays (d1, d2)
      val nDiff = TimeOfDay.diffNanos (t1, t2)
    in
      if nDiff < 0 then {days = dDiff - 1, nanos = nDiff + nanosPerDay}
      else {days = dDiff, nanos = nDiff}
    end

  fun plainAddPeriod mode ({date, time} : plain, per) : plain =
    {date = CivilDate.addPeriod mode (date, per), time = time}

  fun comparePlain ({date = d1, time = t1} : plain, {date = d2, time = t2} : plain) =
    case CivilDate.compare (d1, d2) of
      EQUAL => TimeOfDay.compare (t1, t2)
    | other => other

  (* ---- Instant ---- *)

  val unixEpochInstant : instant = {utcDays = unixEpochRd, utcNanos = 0}

  fun instantFromEpochNanos ns : instant =
    let
      val (unixDaysBig, remNanosBig) = IntInf.divMod (ns, nanosPerDayBig)
      val rdBig = IntInf.+ (unixDaysBig, unixEpochRdBig)
    in
      if IntInf.< (rdBig, minRdBig) orelse IntInf.> (rdBig, maxRdBig) then
        raise CivilDate.CalendarError "DateTime.instantFromEpochNanos: instant out of representable range"
      else
        {utcDays = IntInf.toInt rdBig, utcNanos = IntInf.toInt remNanosBig}
    end

  fun instantToEpochNanos ({utcDays, utcNanos} : instant) =
    IntInf.+ (
      IntInf.* (IntInf.fromInt (utcDays - unixEpochRd), nanosPerDayBig),
      IntInf.fromInt utcNanos)

  fun instantFromEpochMillis ms =
    instantFromEpochNanos (IntInf.* (ms, nanosPerMilliBig))

  fun instantToEpochMillis inst =
    IntInf.div (instantToEpochNanos inst, nanosPerMilliBig)

  fun instantFromEpochSeconds (secs, nanos) =
    instantFromEpochNanos (IntInf.+ (IntInf.* (secs, nanosPerSecBig), IntInf.fromInt nanos))

  fun instantToEpochSeconds ({utcDays, utcNanos} : instant) =
    let
      val secOfDay = utcNanos div nanosPerSec
      val subNano = utcNanos mod nanosPerSec
      val secs =
        IntInf.+ (
          IntInf.* (IntInf.fromInt (utcDays - unixEpochRd), secsPerDayBig),
          IntInf.fromInt secOfDay)
    in
      (secs, subNano)
    end

  fun instantFromBasisTime t =
    instantFromEpochNanos (IntInf.* (Time.toMicroseconds t, nanosPerMicroBig))

  fun instantToBasisTime inst =
    let
      val micros = IntInf.quot (instantToEpochNanos inst, nanosPerMicroBig)
    in
      Time.fromMicroseconds micros
      handle Time.Time =>
        raise CivilDate.CalendarError "DateTime.instantToBasisTime: instant outside Basis Time range"
    end

  fun now () = instantFromBasisTime (Time.now ())

  fun instantFromUtcPlain ({date, time} : plain) : instant =
    {utcDays = CivilDate.toRataDie date, utcNanos = TimeOfDay.toNanos time}

  fun instantToUtcPlain ({utcDays, utcNanos} : instant) : plain =
    {date = CivilDate.fromRataDie utcDays, time = TimeOfDay.fromNanos utcNanos}

  fun instantAdd ({utcDays, utcNanos} : instant, dur : duration) : instant =
    let
      val (newRd, newNanos) = shiftRdNanos (utcDays, utcNanos, dur)
    in
      {utcDays = newRd, utcNanos = newNanos}
    end

  fun instantDiff ({utcDays = d1, utcNanos = n1} : instant, {utcDays = d2, utcNanos = n2} : instant) : duration =
    let
      val dDiff = d2 - d1
      val nDiff = n2 - n1
    in
      if nDiff < 0 then {days = dDiff - 1, nanos = nDiff + nanosPerDay}
      else {days = dDiff, nanos = nDiff}
    end

  fun instantFromOffsetPlain (p, offsetSec) =
    instantAdd (instantFromUtcPlain p, durationFromSeconds (IntInf.~ (IntInf.fromInt offsetSec)))

  fun instantToOffsetPlain (inst, offsetSec) =
    instantToUtcPlain (instantAdd (inst, durationFromSeconds (IntInf.fromInt offsetSec)))

  fun instantToJulianDate ({utcDays, utcNanos} : instant) =
    Real.fromInt utcDays + jdRdOffset + Real.fromInt utcNanos / nanosPerDayReal

  fun instantToModifiedJulianDate ({utcDays, utcNanos} : instant) =
    Real.fromInt utcDays - mjdRdOffset + Real.fromInt utcNanos / nanosPerDayReal

  fun instantFromRdReal rdReal =
    if not (Real.isFinite rdReal)
       orelse rdReal < minRdRealBound
       orelse rdReal > maxRdRealBound then
      raise CivilDate.CalendarError "DateTime: Julian Date out of representable range"
    else
      let
        val dayFloor = Real.toInt IEEEReal.TO_NEGINF rdReal
        val frac = rdReal - Real.fromInt dayFloor
        val rawNanos = Real.toInt IEEEReal.TO_NEAREST (frac * nanosPerDayReal)
        val (d, n) =
          if rawNanos >= nanosPerDay then (dayFloor + 1, rawNanos - nanosPerDay)
          else if rawNanos < 0 then (dayFloor - 1, rawNanos + nanosPerDay)
          else (dayFloor, rawNanos)
      in
        if d < minRd orelse d > maxRd then
          raise CivilDate.CalendarError "DateTime: Julian Date out of representable range"
        else
          {utcDays = d, utcNanos = n}
      end

  fun instantFromJulianDate jd =
    if not (Real.isFinite jd) then
      raise CivilDate.CalendarError "DateTime.instantFromJulianDate: non-finite Julian Date"
    else
      instantFromRdReal (jd - jdRdOffset)

  fun instantFromModifiedJulianDate mjd =
    if not (Real.isFinite mjd) then
      raise CivilDate.CalendarError "DateTime.instantFromModifiedJulianDate: non-finite Modified Julian Date"
    else
      instantFromRdReal (mjd + mjdRdOffset)

  fun compareInstant ({utcDays = d1, utcNanos = n1} : instant, {utcDays = d2, utcNanos = n2} : instant) =
    case Int.compare (d1, d2) of
      EQUAL => Int.compare (n1, n2)
    | other => other

  (* ---- IERS Leap-Second Table ---- *)

  fun mkLeapEntry (y, m, d, dtai) : leap_entry =
    {effectiveDate = CivilDate.fromYmd {year = y, month = m, day = d}, taiMinusUtcSec = dtai}

  (* Official IERS Bulletin C history: 1972-01-01 base (10s) plus all 27 positive
     leap seconds through 2017-01-01 (37s). *)
  val defaultIersLeapTable : leap_table =
    Vector.fromList [
      mkLeapEntry (1972, 1, 1, 10),
      mkLeapEntry (1972, 7, 1, 11),
      mkLeapEntry (1973, 1, 1, 12),
      mkLeapEntry (1974, 1, 1, 13),
      mkLeapEntry (1975, 1, 1, 14),
      mkLeapEntry (1976, 1, 1, 15),
      mkLeapEntry (1977, 1, 1, 16),
      mkLeapEntry (1978, 1, 1, 17),
      mkLeapEntry (1979, 1, 1, 18),
      mkLeapEntry (1980, 1, 1, 19),
      mkLeapEntry (1981, 7, 1, 20),
      mkLeapEntry (1982, 7, 1, 21),
      mkLeapEntry (1983, 7, 1, 22),
      mkLeapEntry (1985, 7, 1, 23),
      mkLeapEntry (1988, 1, 1, 24),
      mkLeapEntry (1990, 1, 1, 25),
      mkLeapEntry (1991, 1, 1, 26),
      mkLeapEntry (1992, 7, 1, 27),
      mkLeapEntry (1993, 7, 1, 28),
      mkLeapEntry (1994, 7, 1, 29),
      mkLeapEntry (1996, 1, 1, 30),
      mkLeapEntry (1997, 7, 1, 31),
      mkLeapEntry (1999, 1, 1, 32),
      mkLeapEntry (2006, 1, 1, 33),
      mkLeapEntry (2009, 1, 1, 34),
      mkLeapEntry (2012, 7, 1, 35),
      mkLeapEntry (2015, 7, 1, 36),
      mkLeapEntry (2017, 1, 1, 37)
    ]

  fun isWs c = c = #" " orelse c = #"\t" orelse c = #"\r"

  fun stripComment line =
    let
      val len = String.size line
      fun findHash i =
        if i >= len then len
        else if String.sub (line, i) = #"#" then i
        else findHash (i + 1)
    in
      String.substring (line, 0, findHash 0)
    end

  fun splitTokens s =
    let
      val len = String.size s
      fun skipWs i =
        if i < len andalso isWs (String.sub (s, i)) then skipWs (i + 1) else i
      fun scanTok i =
        if i < len andalso not (isWs (String.sub (s, i))) then scanTok (i + 1) else i
      fun loop i acc =
        let
          val start = skipWs i
        in
          if start >= len then List.rev acc
          else
            let
              val stop = scanTok start
            in
              loop stop (String.substring (s, start, stop - start) :: acc)
            end
        end
    in
      loop 0 []
    end

  val maxLeapListBytes = 1048576
  val maxLeapTokenChars = 32

  fun parseUnsignedBig tok =
    let
      val len = String.size tok
      fun go i acc =
        if i >= len then acc
        else
          let
            val c = String.sub (tok, i)
          in
            if c >= #"0" andalso c <= #"9" then
              go (i + 1) (IntInf.+ (IntInf.* (acc, tenBig), IntInf.fromInt (Char.ord c - 48)))
            else
              raise CivilDate.CalendarError ("DateTime.parseLeapSecondsList: invalid NTP timestamp " ^ tok)
          end
    in
      if len = 0 then
        raise CivilDate.CalendarError "DateTime.parseLeapSecondsList: empty NTP timestamp"
      else if len > maxLeapTokenChars then
        raise CivilDate.CalendarError "DateTime.parseLeapSecondsList: NTP timestamp token too long"
      else
        go 0 zeroBig
    end

  fun parseSignedInt tok =
    let
      val len = String.size tok
      val _ =
        if len > maxLeapTokenChars then
          raise CivilDate.CalendarError "DateTime.parseLeapSecondsList: DTAI token too long"
        else ()
      val (neg, start) =
        if len = 0 then
          raise CivilDate.CalendarError "DateTime.parseLeapSecondsList: empty DTAI value"
        else
          case String.sub (tok, 0) of
            #"-" => (true, 1)
          | #"+" => (false, 1)
          | _ => (false, 0)
      fun go i acc =
        if i >= len then acc
        else
          let
            val c = String.sub (tok, i)
          in
            if c >= #"0" andalso c <= #"9" then
              go (i + 1) (IntInf.+ (IntInf.* (acc, tenBig), IntInf.fromInt (Char.ord c - 48)))
            else
              raise CivilDate.CalendarError ("DateTime.parseLeapSecondsList: invalid DTAI value " ^ tok)
          end
    in
      if start >= len then
        raise CivilDate.CalendarError ("DateTime.parseLeapSecondsList: invalid DTAI value " ^ tok)
      else
        let
          val mag = go start zeroBig
          val signed = if neg then IntInf.~ mag else mag
        in
          IntInf.toInt signed
          handle Overflow =>
            raise CivilDate.CalendarError "DateTime.parseLeapSecondsList: DTAI value overflows int"
        end
    end

  fun parseLeapSecondsList text =
    let
      val _ =
        if String.size text > maxLeapListBytes then
          raise CivilDate.CalendarError "DateTime.parseLeapSecondsList: input exceeds 1 MiB safety limit"
        else ()
      val lines = String.fields (fn c => c = #"\n") text
      fun parseLine (line, (prevOpt, acc)) =
        let
          val clean = stripComment line
          val toks = splitTokens clean
        in
          case toks of
            [] => (prevOpt, acc)
          | [ntpTok, dtaiTok] =>
              let
                val ntpSec = parseUnsignedBig ntpTok
                val (daysFrom1900, remSec) = IntInf.divMod (ntpSec, secsPerDayBig)
                val _ =
                  if remSec <> zeroBig then
                    raise CivilDate.CalendarError
                      "DateTime.parseLeapSecondsList: NTP timestamp is not a midnight UTC day boundary"
                  else ()
                val rdBig = IntInf.+ (ntpEpochRdBig, daysFrom1900)
                val effDate =
                  if IntInf.< (rdBig, minRdBig) orelse IntInf.> (rdBig, maxRdBig) then
                    raise CivilDate.CalendarError "DateTime.parseLeapSecondsList: effective date out of range"
                  else
                    CivilDate.fromRataDie (IntInf.toInt rdBig)
                val _ =
                  case prevOpt of
                    NONE => ()
                  | SOME prevDate =>
                      if CivilDate.compare (prevDate, effDate) <> LESS then
                        raise CivilDate.CalendarError
                          "DateTime.parseLeapSecondsList: effective dates must be strictly increasing"
                      else ()
                val dtai = parseSignedInt dtaiTok
                val entry : leap_entry = {effectiveDate = effDate, taiMinusUtcSec = dtai}
              in
                (SOME effDate, entry :: acc)
              end
          | _ =>
              raise CivilDate.CalendarError "DateTime.parseLeapSecondsList: expected '<ntp_time> <dtai>' fields"
        end
      val (_, revEntries) = List.foldl parseLine (NONE, []) lines
      val entries = List.rev revEntries
    in
      case entries of
        [] => raise CivilDate.CalendarError "DateTime.parseLeapSecondsList: no leap-second entries found"
      | _ => Vector.fromList entries
    end

  fun leapEntries table =
    Vector.foldr (op ::) [] table

  (* Binary search for greatest index i with effectiveDate(i) <= rd, or ~1. *)
  fun findEntryIndex (table : leap_table, rd : int) =
    let
      val n = Vector.length table
      fun search (lo, hi, best) =
        if lo > hi then best
        else
          let
            val mid = lo + (hi - lo) div 2
            val midRd = CivilDate.toRataDie (#effectiveDate (Vector.sub (table, mid)))
          in
            if midRd <= rd then search (mid + 1, hi, mid)
            else search (lo, mid - 1, best)
          end
    in
      search (0, n - 1, ~1)
    end

  fun isLeapSecondUtc (table : leap_table, d : CivilDate.t) =
    let
      val rd = CivilDate.toRataDie d
    in
      if rd >= maxRd then false
      else
        let
          val nextRd = rd + 1
          val idx = findEntryIndex (table, nextRd)
        in
          if idx <= 0 then false
          else
            let
              val prev = Vector.sub (table, idx - 1)
              val curr = Vector.sub (table, idx)
            in
              CivilDate.toRataDie (#effectiveDate curr) = nextRd
              andalso #taiMinusUtcSec curr > #taiMinusUtcSec prev
            end
        end
    end

  fun taiMinusUtcSeconds (table : leap_table, {utcDays, ...} : instant) =
    let
      val idx = findEntryIndex (table, utcDays)
    in
      if idx < 0 then 0
      else #taiMinusUtcSec (Vector.sub (table, idx))
    end

  fun elapsedSiNanos (table : leap_table) (a : instant, b : instant) =
    case compareInstant (a, b) of
      EQUAL => zeroBig
    | GREATER => IntInf.~ (elapsedSiNanos table (b, a))
    | LESS =>
        let
          val civilNanos = durationToTotalNanos (instantDiff (a, b))
          val ia = findEntryIndex (table, #utcDays a)
          val ib = findEntryIndex (table, #utcDays b)
          val startIdx = Int.max (1, ia + 1)
          val leapDeltaSec =
            if startIdx > ib then zeroBig
            else
              let
                val fromTai = IntInf.fromInt (#taiMinusUtcSec (Vector.sub (table, startIdx - 1)))
                val toTai = IntInf.fromInt (#taiMinusUtcSec (Vector.sub (table, ib)))
              in
                IntInf.- (toTai, fromTai)
              end
        in
          IntInf.+ (civilNanos, IntInf.* (leapDeltaSec, nanosPerSecBig))
        end
end
