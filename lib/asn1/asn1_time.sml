(* Implements: ASN1_TIME *)
structure Asn1Time :> ASN1_TIME =
struct
  datatype zone =
      Utc
    | OffsetMinutes of int
    | Local

  type utc_time = {
    date : CivilDate.t,
    time : TimeOfDay.t,
    hasSeconds : bool,
    zone : zone
  }

  type generalized_time = {
    date : CivilDate.t,
    time : TimeOfDay.t,
    fracDigits : string option,
    zone : zone
  }

  fun fail (cat, code, msg) =
    raise Asn1Pos.Asn1Error {
      category = cat,
      code = code,
      message = msg,
      span = Asn1Pos.emptySpan,
      context = NONE
    }

  fun isCanonicalRule cfg =
    case Asn1Config.ruleOf cfg of
        Asn1Config.Der => true
      | Asn1Config.Cer => true
      | _ => false

  fun parseDigits (s, i, k) =
    if i < 0 orelse k <= 0 orelse i + k > size s then NONE
    else
      let
        fun loop j acc =
          if j >= i + k then SOME acc
          else
            let val c = String.sub (s, j)
            in
              if Ascii.isDigit c then loop (j + 1) (acc * 10 + (ord c - ord #"0"))
              else NONE
            end
      in
        loop i 0
      end

  fun pad2 n =
    let val s = Int.toString n
    in if size s = 1 then "0" ^ s else s end

  fun pad4 n =
    let val s = Int.toString n
    in
      if size s >= 4 then s
      else CharVector.tabulate (4 - size s, fn _ => #"0") ^ s
    end

  fun expandTwoDigitYear (pivot, yy) =
    let
      val base = (pivot div 100) * 100
      val cut = pivot mod 100
    in
      if yy >= cut then base + yy else base + 100 + yy
    end

  fun parseZone (s, i, allowLocal, isDer) =
    let val n = size s
    in
      if i = n then
        if allowLocal andalso not isDer then Local
        else fail (if isDer then Asn1Pos.Canonical else Asn1Pos.Content,
                   "E_TIME_ZONE", "missing UTC 'Z' timezone designator")
      else
        let val c = String.sub (s, i)
        in
          if c = #"Z" andalso i + 1 = n then Utc
          else if (c = #"+" orelse c = #"-") andalso (i + 5 = n orelse (allowLocal andalso i + 3 = n)) then
            if isDer then
              fail (Asn1Pos.Canonical, "E_TIME_DER_ZONE", "DER/CER time must use UTC 'Z', not numeric offset")
            else
              let
                val ohOpt = parseDigits (s, i + 1, 2)
                val omOpt = if i + 5 = n then parseDigits (s, i + 3, 2) else SOME 0
              in
                case (ohOpt, omOpt) of
                    (SOME oh, SOME om) =>
                      if oh <= 23 andalso om <= 59 then
                        let val mins = oh * 60 + om
                        in OffsetMinutes (if c = #"-" then ~mins else mins) end
                      else fail (Asn1Pos.Content, "E_TIME_ZONE", "invalid timezone offset in ASN.1 time")
                  | _ => fail (Asn1Pos.Content, "E_TIME_ZONE", "malformed timezone offset in ASN.1 time")
              end
          else fail (Asn1Pos.Content, "E_TIME_ZONE", "invalid trailing timezone in ASN.1 time '" ^ s ^ "'")
        end
    end

  fun parseUtcTime cfg s =
    let
      val n = size s
      val isDer = isCanonicalRule cfg
      val () = if n < 11 then fail (Asn1Pos.Content, "E_UTCTIME", "UTCTime too short: '" ^ s ^ "'") else ()
      val (yy, mo, dd, hh, mm) =
        case (parseDigits (s, 0, 2), parseDigits (s, 2, 2), parseDigits (s, 4, 2),
              parseDigits (s, 6, 2), parseDigits (s, 8, 2)) of
            (SOME a, SOME b, SOME c, SOME d, SOME e) => (a, b, c, d, e)
          | _ => fail (Asn1Pos.Content, "E_UTCTIME", "non-digit field in UTCTime '" ^ s ^ "'")
      val (ss, hasSec, zIdx) =
        if n >= 12 andalso Ascii.isDigit (String.sub (s, 10)) then
          case parseDigits (s, 10, 2) of
              SOME sec => (sec, true, 12)
            | NONE => fail (Asn1Pos.Content, "E_UTCTIME", "invalid seconds in UTCTime '" ^ s ^ "'")
        else if isDer then
          fail (Asn1Pos.Canonical, "E_UTCTIME_NOSEC", "DER/CER UTCTime requires seconds")
        else (0, false, 10)
      val z = parseZone (s, zIdx, false, isDer)
      val year = expandTwoDigitYear (Asn1Config.utcTimePivotOf cfg, yy)
      val date =
        case CivilDate.fromYmdOpt {year = year, month = mo, day = dd} of
            SOME d => d
          | NONE => fail (Asn1Pos.Content, "E_UTCTIME_DATE", "invalid calendar date in UTCTime '" ^ s ^ "'")
      val time =
        case TimeOfDay.fromHmsNanoOpt {hour = hh, minute = mm, second = ss, nanosecond = 0} of
            SOME t => t
          | NONE => fail (Asn1Pos.Content, "E_UTCTIME_HMS", "invalid time of day in UTCTime '" ^ s ^ "'")
    in
      {date = date, time = time, hasSeconds = hasSec, zone = z}
    end

  fun utcTimeToInstant ({date, time, zone, ...} : utc_time) =
    let
      val plain = DateTime.makePlain (date, time)
    in
      case zone of
          Utc => DateTime.instantFromUtcPlain plain
        | OffsetMinutes m => DateTime.instantFromOffsetPlain (plain, m * 60)
        | Local => DateTime.instantFromUtcPlain plain
    end

  fun utcTimeFromInstant inst : utc_time =
    let
      val plain = DateTime.instantToUtcPlain inst
      val t0 = DateTime.plainTime plain
      val t = TimeOfDay.truncate TimeOfDay.Second t0
    in
      {date = DateTime.plainDate plain, time = t, hasSeconds = true, zone = Utc}
    end

  fun formatZone Utc = "Z"
    | formatZone Local = ""
    | formatZone (OffsetMinutes m) =
        let
          val sign = if m < 0 then "-" else "+"
          val am = Int.abs m
        in
          sign ^ pad2 (am div 60) ^ pad2 (am mod 60)
        end

  fun formatUtcTimeDer u =
    let
      val inst = utcTimeToInstant u
      val plain = DateTime.instantToUtcPlain inst
      val {year, month, day} = CivilDate.toYmd (DateTime.plainDate plain)
      val {hour, minute, second, ...} = TimeOfDay.toHmsNano (DateTime.plainTime plain)
    in
      if year < 1950 orelse year > 2049 then
        fail (Asn1Pos.Serialization, "E_UTCTIME_RANGE",
              "year " ^ Int.toString year ^ " out of DER UTCTime range 1950..2049")
      else
        pad2 (year mod 100) ^ pad2 month ^ pad2 day ^ pad2 hour ^ pad2 minute ^ pad2 second ^ "Z"
    end

  fun formatUtcTimeBer ({date, time, hasSeconds, zone} : utc_time) =
    let
      val {year, month, day} = CivilDate.toYmd date
      val {hour, minute, second, ...} = TimeOfDay.toHmsNano time
      val secStr = if hasSeconds then pad2 second else ""
      val yy = ((year mod 100) + 100) mod 100
    in
      pad2 yy ^ pad2 month ^ pad2 day ^ pad2 hour ^ pad2 minute ^ secStr ^ formatZone zone
    end

  fun fracToNanos frac =
    let
      val n = size frac
      fun loop i acc =
        if i >= 9 then acc
        else
          let val d = if i < n then ord (String.sub (frac, i)) - ord #"0" else 0
          in loop (i + 1) (acc * 10 + d) end
    in
      loop 0 0
    end

  fun pow10Inf k =
    let
      val ten = IntInf.fromInt 10
      fun lp 0 acc = acc
        | lp i acc = lp (i - 1) (IntInf.* (acc, ten))
    in lp k (IntInf.fromInt 1) end

  (* Exact nanosecond value of fractional decimal string `frac` multiplied by `unitSecs`. *)
  fun fracUnitNanos (frac : string, unitSecs : int) : IntInf.int =
    let
      val n = size frac
      val nsPerSec = IntInf.fromInt 1000000000
      val ten = IntInf.fromInt 10
      val useLen = Int.min (n, 18)
      fun parseF i acc =
        if i >= useLen then acc
        else parseF (i + 1) (IntInf.+ (IntInf.* (acc, ten), IntInf.fromInt (ord (String.sub (frac, i)) - ord #"0")))
      val numer = IntInf.* (parseF 0 (IntInf.fromInt 0), IntInf.* (IntInf.fromInt unitSecs, nsPerSec))
      val denom = pow10Inf useLen
    in
      IntInf.quot (numer, denom)
    end

  fun trimTrailingZeros s =
    let
      fun loop i =
        if i <= 0 then ""
        else if String.sub (s, i - 1) = #"0" then loop (i - 1)
        else String.substring (s, 0, i)
    in
      loop (size s)
    end

  fun nanosToFrac ns =
    if ns = 0 then NONE
    else
      let
        val raw = Int.toString ns
        val padded = CharVector.tabulate (9 - size raw, fn _ => #"0") ^ raw
        val trimmed = trimTrailingZeros padded
      in
        if trimmed = "" then NONE else SOME trimmed
      end

  fun parseGeneralizedTime cfg s =
    let
      val n = size s
      val isDer = isCanonicalRule cfg
      val () = if n < 10 then fail (Asn1Pos.Content, "E_GENTIME", "GeneralizedTime too short: '" ^ s ^ "'") else ()
      val (yyyy, mo, dd, hh) =
        case (parseDigits (s, 0, 4), parseDigits (s, 4, 2), parseDigits (s, 6, 2), parseDigits (s, 8, 2)) of
            (SOME a, SOME b, SOME c, SOME d) => (a, b, c, d)
          | _ => fail (Asn1Pos.Content, "E_GENTIME", "non-digit field in GeneralizedTime '" ^ s ^ "'")
      val (mm0, ss0, fracIdx) =
        if n >= 12 andalso Ascii.isDigit (String.sub (s, 10)) then
          let
            val m = case parseDigits (s, 10, 2) of
                        SOME v => v
                      | NONE => fail (Asn1Pos.Content, "E_GENTIME", "invalid minute in GeneralizedTime")
          in
            if n >= 14 andalso Ascii.isDigit (String.sub (s, 12)) then
              let
                val sec = case parseDigits (s, 12, 2) of
                              SOME v => v
                            | NONE => fail (Asn1Pos.Content, "E_GENTIME", "invalid second in GeneralizedTime")
              in (m, sec, 14) end
            else if isDer then
              fail (Asn1Pos.Canonical, "E_GENTIME_NOSEC", "DER/CER GeneralizedTime requires seconds")
            else (m, 0, 12)
          end
        else if isDer then
          fail (Asn1Pos.Canonical, "E_GENTIME_NOMIN", "DER/CER GeneralizedTime requires minutes and seconds")
        else (0, 0, 10)
      val (fracOpt0, zIdx) =
        if fracIdx < n andalso (String.sub (s, fracIdx) = #"." orelse String.sub (s, fracIdx) = #",") then
          let
            val sep = String.sub (s, fracIdx)
            val () =
              if isDer andalso sep = #"," then
                fail (Asn1Pos.Canonical, "E_GENTIME_COMMA", "DER/CER GeneralizedTime forbids ',' decimal separator")
              else ()
            fun scan i =
              if i < n andalso Ascii.isDigit (String.sub (s, i)) then scan (i + 1)
              else i
            val endFrac = scan (fracIdx + 1)
            val len = endFrac - (fracIdx + 1)
            val () =
              if len = 0 then
                fail (Asn1Pos.Content, "E_GENTIME_FRAC", "dangling decimal point in GeneralizedTime")
              else ()
            val fstr = String.substring (s, fracIdx + 1, len)
            val () =
              if isDer andalso String.sub (fstr, len - 1) = #"0" then
                fail (Asn1Pos.Canonical, "E_GENTIME_TRAILZERO",
                      "DER/CER GeneralizedTime forbids trailing fractional zeros")
              else ()
          in
            (SOME fstr, endFrac)
          end
        else (NONE, fracIdx)
      val z = parseZone (s, zIdx, true, isDer)
      val date =
        case CivilDate.fromYmdOpt {year = yyyy, month = mo, day = dd} of
            SOME d => d
          | NONE => fail (Asn1Pos.Content, "E_GENTIME_DATE", "invalid calendar date in GeneralizedTime '" ^ s ^ "'")
      (* X.680 s46.3: fractional part applies to the least-significant time unit present
         (hours if fracIdx = 10, minutes if fracIdx = 12, seconds if fracIdx = 14). *)
      val (mm, ss, ns, fracOpt) =
        case fracOpt0 of
            NONE => (mm0, ss0, 0, NONE)
          | SOME f =>
              if fracIdx = 14 then (mm0, ss0, fracToNanos f, SOME f)
              else if fracIdx = 12 then
                let
                  val totalNs = fracUnitNanos (f, 60)
                  val nsPerSec = IntInf.fromInt 1000000000
                  val (addSec, remNs) = IntInf.quotRem (totalNs, nsPerSec)
                  val sVal = IntInf.toInt addSec
                  val nVal = IntInf.toInt remNs
                in (mm0, sVal, nVal, nanosToFrac nVal) end
              else
                let
                  val totalNs = fracUnitNanos (f, 3600)
                  val nsPerSec = IntInf.fromInt 1000000000
                  val (totalSec, remNs) = IntInf.quotRem (totalNs, nsPerSec)
                  val ts = IntInf.toInt totalSec
                  val nVal = IntInf.toInt remNs
                in (ts div 60, ts mod 60, nVal, nanosToFrac nVal) end
      val time =
        case TimeOfDay.fromHmsNanoOpt {hour = hh, minute = mm, second = ss, nanosecond = ns} of
            SOME t => t
          | NONE => fail (Asn1Pos.Content, "E_GENTIME_HMS", "invalid time in GeneralizedTime '" ^ s ^ "'")
    in
      {date = date, time = time, fracDigits = fracOpt, zone = z}
    end

  fun generalizedTimeToPlain ({date, time, ...} : generalized_time) =
    DateTime.makePlain (date, time)

  fun generalizedTimeToInstant (g as {zone, ...} : generalized_time) =
    let val plain = generalizedTimeToPlain g
    in
      case zone of
          Utc => SOME (DateTime.instantFromUtcPlain plain)
        | OffsetMinutes m => SOME (DateTime.instantFromOffsetPlain (plain, m * 60))
        | Local => NONE
    end

  fun generalizedTimeFromInstant inst : generalized_time =
    let
      val plain = DateTime.instantToUtcPlain inst
      val t = DateTime.plainTime plain
      val ns = TimeOfDay.nanosecond t
    in
      {date = DateTime.plainDate plain, time = t, fracDigits = nanosToFrac ns, zone = Utc}
    end

  fun formatGeneralizedTimeDer (g as {fracDigits, zone, ...} : generalized_time) =
    case zone of
        Local => fail (Asn1Pos.Serialization, "E_GENTIME_LOCAL", "cannot DER-encode floating local GeneralizedTime")
      | _ =>
          let
            val inst = valOf (generalizedTimeToInstant g)
            val plain = DateTime.instantToUtcPlain inst
            val {year, month, day} = CivilDate.toYmd (DateTime.plainDate plain)
            val {hour, minute, second, nanosecond} = TimeOfDay.toHmsNano (DateTime.plainTime plain)
            val () =
              if year < 0 orelse year > 9999 then
                fail (Asn1Pos.Serialization, "E_GENTIME_YEAR", "GeneralizedTime year outside 0000..9999")
              else ()
            val fstr =
              case fracDigits of
                  SOME f => trimTrailingZeros f
                | NONE => (case nanosToFrac nanosecond of SOME f => f | NONE => "")
            val fpart = if fstr = "" then "" else "." ^ fstr
          in
            pad4 year ^ pad2 month ^ pad2 day ^ pad2 hour ^ pad2 minute ^ pad2 second ^ fpart ^ "Z"
          end

  fun formatGeneralizedTimeBer ({date, time, fracDigits, zone} : generalized_time) =
    let
      val {year, month, day} = CivilDate.toYmd date
      val {hour, minute, second, nanosecond} = TimeOfDay.toHmsNano time
      val fpart =
        case fracDigits of
            SOME f => "." ^ f
          | NONE => (case nanosToFrac nanosecond of SOME f => "." ^ f | NONE => "")
    in
      pad4 year ^ pad2 month ^ pad2 day ^ pad2 hour ^ pad2 minute ^ pad2 second ^ fpart ^ formatZone zone
    end

  fun parseDate s =
    (CalendarFormat.fromIsoDate s)
    handle CivilDate.CalendarError msg => fail (Asn1Pos.Content, "E_ASN1_DATE", msg)

  fun formatDate d = CalendarFormat.toIsoDate d

  fun parseTimeOfDay s =
    (CalendarFormat.fromIsoTime DateTime.RejectLeapSecond s)
    handle CivilDate.CalendarError msg => fail (Asn1Pos.Content, "E_ASN1_TIMEOFDAY", msg)

  fun formatTimeOfDay t = CalendarFormat.toIsoTime t

  fun parseDateTime s =
    (CalendarFormat.fromIsoPlain DateTime.RejectLeapSecond s)
    handle CivilDate.CalendarError msg => fail (Asn1Pos.Content, "E_ASN1_DATETIME", msg)

  fun formatDateTime p = CalendarFormat.toIsoPlain p

  fun parseDuration s =
    let
      val n = size s
      val () = if n < 2 then fail (Asn1Pos.Content, "E_ASN1_DURATION", "empty DURATION") else ()
      val (neg, idx0) =
        if String.sub (s, 0) = #"-" then (true, 1)
        else if String.sub (s, 0) = #"+" then (false, 1)
        else (false, 0)
      val () =
        if idx0 >= n orelse String.sub (s, idx0) <> #"P" then
          fail (Asn1Pos.Content, "E_ASN1_DURATION", "DURATION must start with 'P'")
        else ()
      fun parseNum i =
        let
          fun scan j acc =
            if j < n andalso Ascii.isDigit (String.sub (s, j)) then
              scan (j + 1) (IntInf.+ (IntInf.* (acc, IntInf.fromInt 10),
                                      IntInf.fromInt (ord (String.sub (s, j)) - ord #"0")))
            else (acc, j)
        in
          scan i (IntInf.fromInt 0)
        end
      val nsPerSec = IntInf.fromInt 1000000000
      fun loop i inTime seenAfterT seenFrac lastRank totalNs seenAny =
        if i >= n then
          if not seenAny then fail (Asn1Pos.Content, "E_ASN1_DURATION", "DURATION has no components")
          else if inTime andalso not seenAfterT then
            fail (Asn1Pos.Content, "E_ASN1_DURATION", "trailing 'T' with no time components in DURATION")
          else
            let val signed = if neg then IntInf.~ totalNs else totalNs
            in
              (DateTime.durationFromNanos signed)
              handle CivilDate.CalendarError msg => fail (Asn1Pos.Content, "E_ASN1_DURATION", msg)
            end
        else if String.sub (s, i) = #"T" then
          if inTime then fail (Asn1Pos.Content, "E_ASN1_DURATION", "duplicate 'T' in DURATION")
          else if seenFrac then fail (Asn1Pos.Content, "E_ASN1_DURATION", "fractional unit must be the final component in DURATION")
          else if lastRank = 0 then fail (Asn1Pos.Content, "E_ASN1_DURATION", "cannot combine 'W' with time components in DURATION")
          else loop (i + 1) true false false lastRank totalNs seenAny
        else
          let
            val () =
              if seenFrac then
                fail (Asn1Pos.Content, "E_ASN1_DURATION", "fractional unit must be the final component in DURATION")
              else ()
            val (v, j) = parseNum i
            val () = if j = i orelse j >= n then fail (Asn1Pos.Content, "E_ASN1_DURATION", "malformed DURATION") else ()
            val (fracStrOpt, k) =
              if String.sub (s, j) = #"." orelse String.sub (s, j) = #"," then
                let
                  fun scanF p = if p < n andalso Ascii.isDigit (String.sub (s, p)) then scanF (p + 1) else p
                  val p = scanF (j + 1)
                in
                  if p = j + 1 then
                    fail (Asn1Pos.Content, "E_ASN1_DURATION", "dangling decimal point in DURATION")
                  else (SOME (String.substring (s, j + 1, p - (j + 1))), p)
                end
              else (NONE, j)
            val () = if k >= n then fail (Asn1Pos.Content, "E_ASN1_DURATION", "missing unit in DURATION") else ()
            val unitC = String.sub (s, k)
            val (unitRank, unitSecs) =
              case (inTime, unitC) of
                  (false, #"W") =>
                    if seenAny then fail (Asn1Pos.Content, "E_ASN1_DURATION", "'W' cannot follow other units in DURATION")
                    else (0, 604800)
                | (false, #"D") => (1, 86400)
                | (true, #"H") => (2, 3600)
                | (true, #"M") => (3, 60)
                | (true, #"S") => (4, 1)
                | _ => fail (Asn1Pos.Content, "E_ASN1_DURATION", "unsupported DURATION unit '" ^ str unitC ^ "'")
            val () =
              if lastRank >= 0 andalso (lastRank = 0 orelse unitRank <= lastRank) then
                fail (Asn1Pos.Content, "E_ASN1_DURATION", "out-of-order or duplicate unit in DURATION")
              else ()
            val fNs =
              case fracStrOpt of
                  SOME f => fracUnitNanos (f, unitSecs)
                | NONE => IntInf.fromInt 0
            val delta = IntInf.+ (IntInf.* (v, IntInf.* (IntInf.fromInt unitSecs, nsPerSec)), fNs)
          in
            loop (k + 1) inTime (seenAfterT orelse inTime) (isSome fracStrOpt) unitRank (IntInf.+ (totalNs, delta)) true
          end
    in
      loop (idx0 + 1) false false false ~1 (IntInf.fromInt 0) false
    end

  fun formatDuration d =
    let
      val total = DateTime.durationToTotalNanos d
      val neg = IntInf.< (total, IntInf.fromInt 0)
      val mag = if neg then IntInf.~ total else total
      val nsPerSec = IntInf.fromInt 1000000000
      val (totalSecs, remNs) = IntInf.quotRem (mag, nsPerSec)
      val (days, remDaySecs) = IntInf.quotRem (totalSecs, IntInf.fromInt 86400)
      val (hours, remHourSecs) = IntInf.quotRem (remDaySecs, IntInf.fromInt 3600)
      val (mins, secs) = IntInf.quotRem (remHourSecs, IntInf.fromInt 60)
      val buf = CharBuf.new 32
      val () = if neg then CharBuf.pushChar (buf, #"-") else ()
      val () = CharBuf.pushChar (buf, #"P")
      val () = if IntInf.> (days, IntInf.fromInt 0) then
                 CharBuf.pushString (buf, IntInf.toString days ^ "D")
               else ()
      val hasT = IntInf.> (hours, IntInf.fromInt 0)
                 orelse IntInf.> (mins, IntInf.fromInt 0)
                 orelse IntInf.> (secs, IntInf.fromInt 0)
                 orelse IntInf.> (remNs, IntInf.fromInt 0)
                 orelse days = IntInf.fromInt 0
      val () = if hasT then CharBuf.pushChar (buf, #"T") else ()
      val () = if IntInf.> (hours, IntInf.fromInt 0) then
                 CharBuf.pushString (buf, IntInf.toString hours ^ "H")
               else ()
      val () = if IntInf.> (mins, IntInf.fromInt 0) then
                 CharBuf.pushString (buf, IntInf.toString mins ^ "M")
               else ()
      val () =
        if IntInf.> (secs, IntInf.fromInt 0) orelse IntInf.> (remNs, IntInf.fromInt 0) orelse (not (IntInf.> (days, IntInf.fromInt 0)) andalso not (IntInf.> (hours, IntInf.fromInt 0)) andalso not (IntInf.> (mins, IntInf.fromInt 0))) then
          let
            val fpart = case nanosToFrac (IntInf.toInt remNs) of SOME f => "." ^ f | NONE => ""
          in
            CharBuf.pushString (buf, IntInf.toString secs ^ fpart ^ "S")
          end
        else ()
    in
      CharBuf.toString buf
    end

  fun compareUtcTime (a, b) =
    DateTime.compareInstant (utcTimeToInstant a, utcTimeToInstant b)

  fun compareGeneralizedTime (a, b) =
    case (generalizedTimeToInstant a, generalizedTimeToInstant b) of
        (SOME ia, SOME ib) =>
          (case DateTime.compareInstant (ia, ib) of
               EQUAL =>
                 let
                   fun effFrac (g : generalized_time) =
                     case #fracDigits g of
                         SOME f => trimTrailingZeros f
                       | NONE => getOpt (nanosToFrac (TimeOfDay.nanosecond (#time g)), "")
                 in String.compare (effFrac a, effFrac b) end
             | ord => ord)
      | (SOME _, NONE) => LESS
      | (NONE, SOME _) => GREATER
      | (NONE, NONE) => DateTime.comparePlain (generalizedTimeToPlain a, generalizedTimeToPlain b)
end
