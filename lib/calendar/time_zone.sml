(* Pure-SML IANA RFC 8536 TZif (v1/v2/v3) and POSIX.1-2017 TZ rule engine with
   TC39 Temporal DST disambiguation and ZonedDateTime arithmetic
   (docs/plans/lib/calendar.md, M3). *)

(* Implements: TIME_ZONE *)
structure TimeZone :> TIME_ZONE =
struct
  exception TimeZoneError of string

  datatype disambiguation =
      DisambiguateCompatible
    | DisambiguateEarlier
    | DisambiguateLater
    | DisambiguateReject

  datatype offset_conflict =
      OffsetReject
    | OffsetUseInstant
    | OffsetPreferWall
    | OffsetClip

  type offset_info = {
    offsetSec : int,
    abbr : string,
    isDst : bool
  }

  type transition = {
    at : DateTime.instant,
    beforeInfo : offset_info,
    afterInfo : offset_info
  }

  datatype local_lookup =
      Unique of {instant : DateTime.instant, info : offset_info}
    | AmbiguousFold of {
        earlier : DateTime.instant, earlierInfo : offset_info,
        later : DateTime.instant, laterInfo : offset_info
      }
    | SkippedGap of {
        beforeInfo : offset_info,
        afterInfo : offset_info,
        gapSeconds : int,
        transitionAt : DateTime.instant
      }

  datatype date_rule =
      JulianNoLeap of int
    | JulianZero of int
    | MonthWeekDay of int * int * int

  type transition_rule = {
    dateRule : date_rule,
    timeSec : int
  }

  type posix_dst = {
    stdInfo : offset_info,
    dstInfo : offset_info,
    startRule : transition_rule,
    endRule : transition_rule
  }

  datatype posix_rule =
      PosixFixed of offset_info
    | PosixDst of posix_dst

  datatype zone_impl =
      Fixed of offset_info
    | Posix of posix_dst
    | Tzif of {
        initialInfo : offset_info,
        transSecs : IntInf.int vector,
        transInfos : offset_info vector,
        footer : posix_rule option
      }

  type t = {
    id : string,
    impl : zone_impl
  }

  type zoned = {
    instant : DateTime.instant,
    zone : t,
    localPlain : DateTime.plain,
    info : offset_info
  }

  structure TzKey =
  struct
    type hash_key = string
    val hash = Hash.string
    fun same (a : string, b : string) = a = b
  end

  structure TzLru = LruCacheFn (TzKey)

  type tz_cache = {
    zoneinfoDir : string,
    maxEntries : int,
    lru : t TzLru.cache
  }

  (* ---- Constants & Pre-Allocation Security Bounds ---- *)

  val maxFixedOffsetSec = 86399
  val maxTzOffsetSec = 89999
  val maxTransitionTimeSec = 604799 (* 167:59:59 per RFC 8536 section 3.3.1 *)
  val defaultTransitionTimeSec = 7200 (* 02:00:00 *)

  val maxTimeCnt = 100000
  val maxTypeCnt = 4096
  val maxCharCnt = 65536
  val maxLeapCnt = 4096
  val maxFooterLen = 4096
  val maxTzifFileBytes = 1048576
  val maxDesigLen = 64
  val maxZoneIdLen = 255
  val maxDirDepth = 6
  val localWindowSec = 93600 (* 26 hours *)

  val secsPerDay = 86400
  val secsPerDayBig = IntInf.fromInt secsPerDay
  val minTzOffset32 = Int32.fromInt (~maxTzOffsetSec)
  val maxTzOffset32 = Int32.fromInt maxTzOffsetSec

  val minInstant = DateTime.instantFromUtcPlain (DateTime.makePlain (CivilDate.minDate, TimeOfDay.midnight))
  val maxInstant = DateTime.instantFromUtcPlain (DateTime.makePlain (CivilDate.maxDate, TimeOfDay.maxTime))
  val (minEpochSec, _) = DateTime.instantToEpochSeconds minInstant
  val (maxEpochSec, _) = DateTime.instantToEpochSeconds maxInstant
  val minYear = #year (CivilDate.toYmd CivilDate.minDate)
  val maxYear = #year (CivilDate.toYmd CivilDate.maxDate)

  val localWindowDur = DateTime.durationFromSeconds (IntInf.fromInt localWindowSec)
  val negLocalWindowDur = DateTime.durationNeg localWindowDur

  (* ---- Formatting Fixed Offset Names ---- *)

  fun pad2 n =
    if n < 10 then "0" ^ Int.toString n else Int.toString n

  fun formatFixedOffsetName offsetSec =
    let
      val sign = if offsetSec < 0 then "-" else "+"
      val mag = if offsetSec < 0 then ~offsetSec else offsetSec
      val h = mag div 3600
      val rem = mag mod 3600
      val m = rem div 60
      val s = rem mod 60
    in
      if s = 0 then
        sign ^ pad2 h ^ ":" ^ pad2 m
      else
        sign ^ pad2 h ^ ":" ^ pad2 m ^ ":" ^ pad2 s
    end

  val utcInfo : offset_info = {offsetSec = 0, abbr = "UTC", isDst = false}
  val gmtInfo : offset_info = {offsetSec = 0, abbr = "GMT", isDst = false}

  val utc : t = {id = "UTC", impl = Fixed utcInfo}

  fun fixedOffset offsetSec : t =
    if offsetSec < ~maxFixedOffsetSec orelse offsetSec > maxFixedOffsetSec then
      raise TimeZoneError
        ("TimeZone.fixedOffset: offset out of [-86399, 86399]: " ^ Int.toString offsetSec)
    else
      let
        val label = formatFixedOffsetName offsetSec
      in
        {id = label, impl = Fixed {offsetSec = offsetSec, abbr = label, isDst = false}}
      end

  fun name ({id, ...} : t) = id

  (* ---- POSIX.1-2017 + RFC 8536 v3 TZ Rule Parser ---- *)

  fun isAsciiAlpha c =
    (c >= #"A" andalso c <= #"Z") orelse (c >= #"a" andalso c <= #"z")

  fun isAsciiDigit c =
    c >= #"0" andalso c <= #"9"

  fun isQuotedDesigChar c =
    isAsciiAlpha c orelse isAsciiDigit c orelse c = #"+" orelse c = #"-"

  fun digitVal c = Char.ord c - 48

  fun parseDesig (s, len, pos) =
    if pos >= len then
      raise TimeZoneError "TimeZone.fromPosixTz: expected time zone designation"
    else if String.sub (s, pos) = #"<" then
      let
        fun scan i =
          if i >= len then
            raise TimeZoneError "TimeZone.fromPosixTz: unterminated quoted designation"
          else
            let
              val c = String.sub (s, i)
            in
              if c = #">" then i
              else if isQuotedDesigChar c then
                if i - (pos + 1) >= maxDesigLen then
                  raise TimeZoneError "TimeZone.fromPosixTz: quoted designation too long"
                else
                  scan (i + 1)
              else
                raise TimeZoneError "TimeZone.fromPosixTz: invalid character in quoted designation"
            end
        val endIdx = scan (pos + 1)
        val n = endIdx - (pos + 1)
      in
        if n < 3 then
          raise TimeZoneError "TimeZone.fromPosixTz: quoted designation must have at least 3 characters"
        else
          (String.substring (s, pos + 1, n), endIdx + 1)
      end
    else
      let
        fun scan i =
          if i < len andalso isAsciiAlpha (String.sub (s, i)) then
            if i - pos >= maxDesigLen then
              raise TimeZoneError "TimeZone.fromPosixTz: designation too long"
            else
              scan (i + 1)
          else i
        val endIdx = scan pos
        val n = endIdx - pos
      in
        if n < 3 then
          raise TimeZoneError "TimeZone.fromPosixTz: designation must have at least 3 ASCII letters"
        else
          (String.substring (s, pos, n), endIdx)
      end

  fun parseBoundedUint (s, len, pos, maxDigits, maxVal, errMsg) =
    let
      fun go (i, digits, acc) =
        if i < len andalso isAsciiDigit (String.sub (s, i)) then
          if digits >= maxDigits then
            raise TimeZoneError errMsg
          else
            let
              val next = acc * 10 + digitVal (String.sub (s, i))
            in
              if next > maxVal then raise TimeZoneError errMsg
              else go (i + 1, digits + 1, next)
            end
        else if digits = 0 then
          raise TimeZoneError errMsg
        else
          (acc, i)
    in
      go (pos, 0, 0)
    end

  fun parseHms (s, len, pos, maxHour, maxHourDigits, errMsg) =
    let
      val (sign, p0) =
        if pos < len then
          case String.sub (s, pos) of
            #"+" => (1, pos + 1)
          | #"-" => (~1, pos + 1)
          | _ => (1, pos)
        else
          raise TimeZoneError errMsg
      val (h, p1) = parseBoundedUint (s, len, p0, maxHourDigits, maxHour, errMsg)
      val (m, p2) =
        if p1 < len andalso String.sub (s, p1) = #":" then
          parseBoundedUint (s, len, p1 + 1, 2, 59, errMsg)
        else
          (0, p1)
      val (sec, p3) =
        if p2 < len andalso String.sub (s, p2) = #":" then
          parseBoundedUint (s, len, p2 + 1, 2, 59, errMsg)
        else
          (0, p2)
    in
      (sign * ((h * 60 + m) * 60 + sec), p3)
    end

  (* POSIX offset sign is opposite ISO east-of-UTC: `EST5` -> ~18000, `CET-1` -> +3600. *)
  fun parsePosixOffset (s, len, pos) =
    let
      val (posixSec, nextPos) =
        parseHms (s, len, pos, 24, 2, "TimeZone.fromPosixTz: invalid UTC offset")
      val isoSec = ~posixSec
    in
      if isoSec < ~maxTzOffsetSec orelse isoSec > maxTzOffsetSec then
        raise TimeZoneError "TimeZone.fromPosixTz: UTC offset out of bounds"
      else
        (isoSec, nextPos)
    end

  fun parseTransitionRule (s, len, pos) =
    if pos >= len then
      raise TimeZoneError "TimeZone.fromPosixTz: missing transition rule"
    else
      let
        val c = String.sub (s, pos)
        val (dateRule, pDate) =
          if c = #"M" then
            let
              val (m, p1) =
                parseBoundedUint (s, len, pos + 1, 2, 12, "TimeZone.fromPosixTz: invalid M month")
              val _ =
                if m < 1 orelse p1 >= len orelse String.sub (s, p1) <> #"." then
                  raise TimeZoneError "TimeZone.fromPosixTz: invalid Mm.w.d syntax"
                else ()
              val (w, p2) =
                parseBoundedUint (s, len, p1 + 1, 1, 5, "TimeZone.fromPosixTz: invalid M week")
              val _ =
                if w < 1 orelse p2 >= len orelse String.sub (s, p2) <> #"." then
                  raise TimeZoneError "TimeZone.fromPosixTz: invalid Mm.w.d syntax"
                else ()
              val (d, p3) =
                parseBoundedUint (s, len, p2 + 1, 1, 6, "TimeZone.fromPosixTz: invalid M weekday")
            in
              (MonthWeekDay (m, w, d), p3)
            end
          else if c = #"J" then
            let
              val (n, p1) =
                parseBoundedUint (s, len, pos + 1, 3, 365, "TimeZone.fromPosixTz: invalid Jn day")
            in
              if n < 1 then
                raise TimeZoneError "TimeZone.fromPosixTz: Jn day must be in 1..365"
              else
                (JulianNoLeap n, p1)
            end
          else if isAsciiDigit c then
            let
              val (n, p1) =
                parseBoundedUint (s, len, pos, 3, 365, "TimeZone.fromPosixTz: invalid Julian day")
            in
              (JulianZero n, p1)
            end
          else
            raise TimeZoneError "TimeZone.fromPosixTz: invalid transition date spec"
        val (timeSec, pEnd) =
          if pDate < len andalso String.sub (s, pDate) = #"/" then
            let
              val (ts, pT) =
                parseHms (s, len, pDate + 1, 167, 3, "TimeZone.fromPosixTz: invalid transition time")
            in
              if ts < ~maxTransitionTimeSec orelse ts > maxTransitionTimeSec then
                raise TimeZoneError "TimeZone.fromPosixTz: transition time out of [-167:59:59, +167:59:59]"
              else
                (ts, pT)
            end
          else
            (defaultTransitionTimeSec, pDate)
      in
        ({dateRule = dateRule, timeSec = timeSec}, pEnd)
      end

  fun parsePosixRule rule =
    let
      val len = String.size rule
      val _ =
        if len = 0 then
          raise TimeZoneError "TimeZone.fromPosixTz: empty POSIX TZ string"
        else if len > maxFooterLen then
          raise TimeZoneError "TimeZone.fromPosixTz: POSIX TZ string exceeds maximum length"
        else ()
      val (stdAbbr, p1) = parseDesig (rule, len, 0)
      val (stdOffsetSec, p2) = parsePosixOffset (rule, len, p1)
      val stdInfo : offset_info = {offsetSec = stdOffsetSec, abbr = stdAbbr, isDst = false}
    in
      if p2 = len then
        PosixFixed stdInfo
      else
        let
          val (dstAbbr, p3) = parseDesig (rule, len, p2)
          val (dstOffsetSec, p4) =
            if p3 < len andalso String.sub (rule, p3) <> #"," then
              parsePosixOffset (rule, len, p3)
            else
              let
                val defDst = stdOffsetSec + 3600
              in
                if defDst > maxTzOffsetSec then
                  raise TimeZoneError "TimeZone.fromPosixTz: default DST offset out of bounds"
                else
                  (defDst, p3)
              end
          val dstInfo : offset_info = {offsetSec = dstOffsetSec, abbr = dstAbbr, isDst = true}
          val _ =
            if p4 >= len orelse String.sub (rule, p4) <> #"," then
              raise TimeZoneError "TimeZone.fromPosixTz: DST specification requires ',start,end' rules"
            else ()
          val (startRule, p5) = parseTransitionRule (rule, len, p4 + 1)
          val _ =
            if p5 >= len orelse String.sub (rule, p5) <> #"," then
              raise TimeZoneError "TimeZone.fromPosixTz: missing ',end' transition rule"
            else ()
          val (endRule, p6) = parseTransitionRule (rule, len, p5 + 1)
        in
          if p6 <> len then
            raise TimeZoneError "TimeZone.fromPosixTz: unexpected trailing characters in POSIX TZ rule"
          else
            PosixDst {
              stdInfo = stdInfo,
              dstInfo = dstInfo,
              startRule = startRule,
              endRule = endRule
            }
        end
    end

  fun fromPosixTz (id, rule) : t =
    case parsePosixRule rule of
      PosixFixed info => {id = id, impl = Fixed info}
    | PosixDst pd => {id = id, impl = Posix pd}

  (* ---- POSIX TZ Rule Evaluator ---- *)

  fun posixWeekday d =
    case d of
      0 => CivilDate.Sun
    | 1 => CivilDate.Mon
    | 2 => CivilDate.Tue
    | 3 => CivilDate.Wed
    | 4 => CivilDate.Thu
    | 5 => CivilDate.Fri
    | _ => CivilDate.Sat

  fun dateRuleUnixDays (dr, y) =
    case dr of
      JulianNoLeap n =>
        let
          val jan1 = CivilDate.toUnixDays (CivilDate.fromYmd {year = y, month = 1, day = 1})
          val leapAdj = if n >= 60 andalso CivilDate.isLeapYear y then 1 else 0
        in
          jan1 + (n - 1) + leapAdj
        end
    | JulianZero n =>
        CivilDate.toUnixDays (CivilDate.fromYmd {year = y, month = 1, day = 1}) + n
    | MonthWeekDay (m, w, d) =>
        let
          val nth = if w = 5 then ~1 else w
          val cd = CivilDate.nthWeekdayOfMonth {year = y, month = m, weekday = posixWeekday d, nth = nth}
        in
          CivilDate.toUnixDays cd
        end

  fun ruleTransitionUtcSec ({dateRule, timeSec} : transition_rule, y, priorOffsetSec) =
    let
      val daySec = IntInf.* (IntInf.fromInt (dateRuleUnixDays (dateRule, y)), secsPerDayBig)
    in
      IntInf.- (IntInf.+ (daySec, IntInf.fromInt timeSec), IntInf.fromInt priorOffsetSec)
    end

  fun posixYearPair ({stdInfo, dstInfo, startRule, endRule} : posix_dst, y) =
    (ruleTransitionUtcSec (startRule, y, #offsetSec stdInfo),
     ruleTransitionUtcSec (endRule, y, #offsetSec dstInfo))

  fun yearStartEpochSec y =
    IntInf.* (
      IntInf.fromInt (CivilDate.toUnixDays (CivilDate.fromYmd {year = y, month = 1, day = 1})),
      secsPerDayBig)

  fun insertInterval (iv as (a, _), acc) =
    case acc of
      [] => [iv]
    | (h as (ha, _)) :: rest =>
        if IntInf.<= (a, ha) then iv :: acc
        else h :: insertInterval (iv, rest)

  fun mergeSortedIntervals [] = []
    | mergeSortedIntervals [iv] = [iv]
    | mergeSortedIntervals ((a1, b1) :: (a2, b2) :: rest) =
        if IntInf.>= (b1, a2) then
          mergeSortedIntervals ((a1, if IntInf.> (b2, b1) then b2 else b1) :: rest)
        else
          (a1, b1) :: mergeSortedIntervals ((a2, b2) :: rest)

  (* Build coalesced active intervals across [wLo..wHi] (clamped to [minYear, maxYear]).
     Returns (inactiveInfo, activeInfo, mergedIntervals), where each interval (a, b)
     represents [a, b) under activeInfo and gaps outside mergedIntervals are inactiveInfo. *)
  fun posixWindowIntervals (pd as {stdInfo, dstInfo, ...} : posix_dst, targetY : int, wLo : int, wHi : int)
      : offset_info * offset_info * (IntInf.int * IntInf.int) list =
    let
      fun collect (yr, acc, hasLt, hasGt) =
        if yr > wHi then (acc, hasLt, hasGt)
        else
          let
            val (s, e) = posixYearPair (pd, yr)
            val lt = hasLt orelse IntInf.< (s, e)
            val gt = hasGt orelse IntInf.> (s, e)
          in
            collect (yr + 1, (s, e) :: acc, lt, gt)
          end
      val (pairs, hasLt, hasGt) = collect (wLo, [], false, false)
      val isNorthern =
        if hasLt andalso not hasGt then true
        else if hasGt andalso not hasLt then false
        else if not hasLt andalso not hasGt then
          (* All years in window have s = e; probe leap year 2000 for consistent polarity. *)
          let
            val (sRef, eRef) = posixYearPair (pd, 2000)
          in
            not (IntInf.> (sRef, eRef))
          end
        else
          let
            val (sT, eT) = posixYearPair (pd, targetY)
          in
            not (IntInf.> (sT, eT))
          end
    in
      if isNorthern then
        let
          val raw =
            List.foldl
              (fn ((s, e), acc) => if IntInf.< (s, e) then (s, e) :: acc else acc)
              []
              pairs
          val merged = mergeSortedIntervals (List.foldl insertInterval [] raw)
        in
          (stdInfo, dstInfo, merged)
        end
      else
        let
          val raw =
            List.foldl
              (fn ((s, e), acc) => if IntInf.< (e, s) then (e, s) :: acc else acc)
              []
              pairs
          val merged = mergeSortedIntervals (List.foldl insertInterval [] raw)
        in
          (dstInfo, stdInfo, merged)
        end
    end

  fun utcYearOfEpochSec sec =
    let
      val clamped =
        if IntInf.< (sec, minEpochSec) then minEpochSec
        else if IntInf.> (sec, maxEpochSec) then maxEpochSec
        else sec
      val unixDays = IntInf.toInt (IntInf.div (clamped, secsPerDayBig))
    in
      #year (CivilDate.toYmd (CivilDate.fromUnixDays unixDays))
    end

  fun evalPosixDst (pd : posix_dst, instSec : IntInf.int) : offset_info =
    let
      val y = utcYearOfEpochSec instSec
      val wLo = Int.max (minYear, y - 2)
      val wHi = Int.min (maxYear, y + 2)
      val (inactiveInfo, activeInfo, merged) = posixWindowIntervals (pd, y, wLo, wHi)
      fun inMerged [] = false
        | inMerged ((a, b) :: rest) =
            if IntInf.< (instSec, a) then false
            else if IntInf.< (instSec, b) then true
            else inMerged rest
    in
      if inMerged merged then activeInfo else inactiveInfo
    end

  fun evalPosixRule (rule : posix_rule, instSec : IntInf.int) : offset_info =
    case rule of
      PosixFixed info => info
    | PosixDst pd => evalPosixDst (pd, instSec)

  fun epochSecToInstantOpt sec =
    if IntInf.< (sec, minEpochSec) orelse IntInf.> (sec, maxEpochSec) then
      NONE
    else
      SOME (DateTime.instantFromEpochSeconds (sec, 0))

  fun posixNextTransitionSec (pd as {stdInfo, dstInfo, ...} : posix_dst, instSec : IntInf.int)
      : (IntInf.int * offset_info * offset_info) option =
    if #offsetSec stdInfo = #offsetSec dstInfo then
      NONE
    else
      let
        val y = utcYearOfEpochSec instSec
        fun searchSpan span =
          let
            val yLo = y
            val yHi = if y > maxYear - span then maxYear else y + span
            val wLo = Int.max (minYear, yLo - 2)
            val wHi = if yHi > maxYear - 2 then maxYear else yHi + 2
            val safeMin = if wLo = minYear then minEpochSec else yearStartEpochSec yLo
            val safeMax = if wHi = maxYear then maxEpochSec else yearStartEpochSec (yHi + 1)
            val (inactiveInfo, activeInfo, merged) = posixWindowIntervals (pd, y, wLo, wHi)
            fun scan [] = NONE
              | scan ((a, b) :: rest) =
                  if IntInf.> (a, instSec) andalso IntInf.>= (a, safeMin) andalso IntInf.<= (a, safeMax) then
                    SOME (a, inactiveInfo, activeInfo)
                  else if IntInf.> (b, instSec) andalso IntInf.>= (b, safeMin) andalso IntInf.<= (b, safeMax) then
                    SOME (b, activeInfo, inactiveInfo)
                  else
                    scan rest
          in
            scan merged
          end
      in
        case searchSpan 1 of
          SOME tr => SOME tr
        | NONE => searchSpan 41
      end

  fun posixPrevTransitionSec (pd as {stdInfo, dstInfo, ...} : posix_dst, instSec : IntInf.int)
      : (IntInf.int * offset_info * offset_info) option =
    if #offsetSec stdInfo = #offsetSec dstInfo then
      NONE
    else
      let
        val y = utcYearOfEpochSec instSec
        fun searchSpan span =
          let
            val yLo = if y < minYear + span then minYear else y - span
            val yHi = y
            val wLo = if yLo < minYear + 2 then minYear else yLo - 2
            val wHi = if yHi > maxYear - 2 then maxYear else yHi + 2
            val safeMin = if wLo = minYear then minEpochSec else yearStartEpochSec yLo
            val safeMax = if wHi = maxYear then maxEpochSec else yearStartEpochSec (yHi + 1)
            val (inactiveInfo, activeInfo, merged) = posixWindowIntervals (pd, y, wLo, wHi)
            fun scan (best, []) = best
              | scan (best, (a, b) :: rest) =
                  let
                    val best1 =
                      if IntInf.<= (a, instSec) andalso IntInf.>= (a, safeMin) andalso IntInf.<= (a, safeMax) then
                        SOME (a, inactiveInfo, activeInfo)
                      else
                        best
                    val best2 =
                      if IntInf.<= (b, instSec) andalso IntInf.>= (b, safeMin) andalso IntInf.<= (b, safeMax) then
                        SOME (b, activeInfo, inactiveInfo)
                      else
                        best1
                  in
                    if IntInf.> (a, instSec) then best
                    else scan (best2, rest)
                  end
          in
            scan (NONE, merged)
          end
      in
        case searchSpan 1 of
          SOME tr => SOME tr
        | NONE => searchSpan 41
      end

  (* ---- RFC 8536 TZif (v1 / v2 / v3) Binary Parser ---- *)

  fun byteAt (bytes, off) = Binary.getU8 (bytes, off)

  fun readU32Count (bytes, off, label) =
    case Binary.u32ToInt (Binary.getU32BE (bytes, off)) of
      SOME n => n
    | NONE => raise TimeZoneError ("TimeZone.fromTzifBytes: " ^ label ^ " exceeds integer range")

  type tzif_header = {
    version : int,
    isutcnt : int,
    isstdcnt : int,
    leapcnt : int,
    timecnt : int,
    typecnt : int,
    charcnt : int
  }

  fun parseTzifHeader (bytes, len, off) : tzif_header =
    if off + 44 > len then
      raise TimeZoneError "TimeZone.fromTzifBytes: truncated TZif header"
    else if byteAt (bytes, off) <> 84
            orelse byteAt (bytes, off + 1) <> 90
            orelse byteAt (bytes, off + 2) <> 105
            orelse byteAt (bytes, off + 3) <> 102 then
      raise TimeZoneError "TimeZone.fromTzifBytes: invalid TZif magic bytes"
    else
      let
        val verByte = byteAt (bytes, off + 4)
        val version =
          case verByte of
            0 => 1
          | 50 => 2
          | 51 => 3
          | _ => raise TimeZoneError "TimeZone.fromTzifBytes: unsupported TZif version"
        val isutcnt = readU32Count (bytes, off + 20, "isutcnt")
        val isstdcnt = readU32Count (bytes, off + 24, "isstdcnt")
        val leapcnt = readU32Count (bytes, off + 28, "leapcnt")
        val timecnt = readU32Count (bytes, off + 32, "timecnt")
        val typecnt = readU32Count (bytes, off + 36, "typecnt")
        val charcnt = readU32Count (bytes, off + 40, "charcnt")
      in
        if timecnt > maxTimeCnt then
          raise TimeZoneError "TimeZone.fromTzifBytes: timecnt exceeds DoS limit"
        else if typecnt < 1 orelse typecnt > maxTypeCnt then
          raise TimeZoneError "TimeZone.fromTzifBytes: typecnt out of valid bounds"
        else if charcnt < 1 orelse charcnt > maxCharCnt then
          raise TimeZoneError "TimeZone.fromTzifBytes: charcnt out of valid bounds"
        else if leapcnt > maxLeapCnt then
          raise TimeZoneError "TimeZone.fromTzifBytes: leapcnt exceeds DoS limit"
        else if isstdcnt <> 0 andalso isstdcnt <> typecnt then
          raise TimeZoneError "TimeZone.fromTzifBytes: isstdcnt must be 0 or typecnt"
        else if isutcnt <> 0 andalso isutcnt <> typecnt then
          raise TimeZoneError "TimeZone.fromTzifBytes: isutcnt must be 0 or typecnt"
        else
          {
            version = version,
            isutcnt = isutcnt,
            isstdcnt = isstdcnt,
            leapcnt = leapcnt,
            timecnt = timecnt,
            typecnt = typecnt,
            charcnt = charcnt
          }
      end

  fun extractAbbr (bytes, abOff, charcnt, desigIdx) =
    if desigIdx >= charcnt then
      raise TimeZoneError "TimeZone.fromTzifBytes: abbreviation index out of bounds"
    else
      let
        val stop = abOff + charcnt
        fun findNul i =
          if i >= stop then
            raise TimeZoneError "TimeZone.fromTzifBytes: unterminated abbreviation string"
          else
            let
              val b = byteAt (bytes, i)
            in
              if b = 0 then i
              else if b < 32 orelse b >= 127 then
                raise TimeZoneError "TimeZone.fromTzifBytes: invalid non-ASCII byte in abbreviation"
              else
                findNul (i + 1)
            end
        val start = abOff + desigIdx
        val endIdx = findNul start
      in
        CharVector.tabulate (endIdx - start, fn k => Char.chr (byteAt (bytes, start + k)))
      end

  fun parseTzifBlock (bytes, dataOff, is64, hdr : tzif_header) =
    let
      val timecnt = #timecnt hdr
      val typecnt = #typecnt hdr
      val charcnt = #charcnt hdr
      val leapcnt = #leapcnt hdr
      val isstdcnt = #isstdcnt hdr
      val isutcnt = #isutcnt hdr
      val timeSize = if is64 then 8 else 4
      val leapRecSize = if is64 then 12 else 8
      val idxOff = dataOff + timecnt * timeSize
      val ttOff = idxOff + timecnt
      val abOff = ttOff + typecnt * 6
      val isstdOff = abOff + charcnt + leapcnt * leapRecSize
      val isutOff = isstdOff + isstdcnt

      fun verifyBoolFlags (base, cnt, name) =
        let
          fun go i =
            if i >= cnt then ()
            else
              let
                val b = byteAt (bytes, base + i)
              in
                if b = 0 orelse b = 1 then go (i + 1)
                else
                  raise TimeZoneError
                    ("TimeZone.fromTzifBytes: invalid " ^ name ^ " indicator byte")
              end
        in
          go 0
        end
      val _ = verifyBoolFlags (isstdOff, isstdcnt, "isstd")
      val _ = verifyBoolFlags (isutOff, isutcnt, "isut")

      (* Parse ttinfo records first so transitions can resolve directly to offset_info. *)
      fun readTt i : offset_info =
        let
          val base = ttOff + i * 6
          val utoff32 = Binary.getI32BE (bytes, base)
          val isdstByte = byteAt (bytes, base + 4)
          val desigIdx = byteAt (bytes, base + 5)
          val _ =
            if Int32.< (utoff32, minTzOffset32) orelse Int32.> (utoff32, maxTzOffset32) then
              raise TimeZoneError "TimeZone.fromTzifBytes: ttinfo utoff out of valid range"
            else ()
          val utoff = Int32.toInt utoff32
          val isDst =
            case isdstByte of
              0 => false
            | 1 => true
            | _ => raise TimeZoneError "TimeZone.fromTzifBytes: invalid ttinfo isdst flag"
          val abbr = extractAbbr (bytes, abOff, charcnt, desigIdx)
        in
          {offsetSec = utoff, abbr = abbr, isDst = isDst}
        end

      val ttinfos = Vector.tabulate (typecnt, readTt)

      (* Pre-first-transition type per RFC 8536 section 3.2: first non-DST ttinfo,
         or ttinfo[0] if all local time types are DST. *)
      fun findInitial i =
        if i >= typecnt then Vector.sub (ttinfos, 0)
        else
          let
            val info = Vector.sub (ttinfos, i)
          in
            if not (#isDst info) then info else findInitial (i + 1)
          end
      val initialInfo = findInitial 0

      val transSecs =
        Vector.tabulate (timecnt, fn i =>
          if is64 then Binary.getI64BE (bytes, dataOff + i * 8)
          else Int32.toLarge (Binary.getI32BE (bytes, dataOff + i * 4)))

      (* Verify strictly increasing transition timestamps. *)
      fun verifyMonotonic i =
        if i >= timecnt then ()
        else if IntInf.<= (Vector.sub (transSecs, i), Vector.sub (transSecs, i - 1)) then
          raise TimeZoneError "TimeZone.fromTzifBytes: transition timestamps are not strictly increasing"
        else
          verifyMonotonic (i + 1)
      val _ = verifyMonotonic 1

      val transInfos =
        Vector.tabulate (timecnt, fn i =>
          let
            val ti = byteAt (bytes, idxOff + i)
          in
            if ti >= typecnt then
              raise TimeZoneError "TimeZone.fromTzifBytes: transition type index out of bounds"
            else
              Vector.sub (ttinfos, ti)
          end)
    in
      (initialInfo, transSecs, transInfos)
    end

  fun parseFooterBytes (bytes, footerOff, len) : posix_rule option =
    if footerOff + 2 > len then
      raise TimeZoneError "TimeZone.fromTzifBytes: missing TZif v2/v3 POSIX footer"
    else if byteAt (bytes, footerOff) <> 10 orelse byteAt (bytes, len - 1) <> 10 then
      raise TimeZoneError "TimeZone.fromTzifBytes: TZif POSIX footer must be newline-delimited"
    else
      let
        val contentLen = len - footerOff - 2
      in
        if contentLen > maxFooterLen then
          raise TimeZoneError "TimeZone.fromTzifBytes: TZif POSIX footer exceeds maximum length"
        else if contentLen = 0 then
          NONE
        else
          let
            fun buildChar k =
              let
                val b = byteAt (bytes, footerOff + 1 + k)
              in
                if b = 0 orelse b = 10 orelse b < 32 orelse b >= 127 then
                  raise TimeZoneError "TimeZone.fromTzifBytes: invalid byte in TZif POSIX footer"
                else
                  Char.chr b
              end
            val footerStr = CharVector.tabulate (contentLen, buildChar)
          in
            SOME (parsePosixRule footerStr)
          end
      end

  fun fromTzifBytes (id, bytes) : t =
    let
      val len = Word8Vector.length bytes
      val hdr1 = parseTzifHeader (bytes, len, 0)
      val v1DataSize =
        #timecnt hdr1 * 4
        + #timecnt hdr1
        + #typecnt hdr1 * 6
        + #charcnt hdr1
        + #leapcnt hdr1 * 8
        + #isstdcnt hdr1
        + #isutcnt hdr1
      val v1End = 44 + v1DataSize
      val _ =
        if v1End > len then
          raise TimeZoneError "TimeZone.fromTzifBytes: truncated TZif v1 data block"
        else ()
    in
      if #version hdr1 = 1 then
        if v1End <> len then
          raise TimeZoneError "TimeZone.fromTzifBytes: unexpected trailing bytes after TZif v1 block"
        else
          let
            val (initialInfo, transSecs, transInfos) = parseTzifBlock (bytes, 44, false, hdr1)
          in
            {
              id = id,
              impl = Tzif {
                initialInfo = initialInfo,
                transSecs = transSecs,
                transInfos = transInfos,
                footer = NONE
              }
            }
          end
      else
        let
          val hdr2 = parseTzifHeader (bytes, len, v1End)
          val _ =
            if #version hdr2 <> #version hdr1 then
              raise TimeZoneError "TimeZone.fromTzifBytes: mismatched v1 and v2/v3 header versions"
            else ()
          val v2DataOff = v1End + 44
          val v2DataSize =
            #timecnt hdr2 * 8
            + #timecnt hdr2
            + #typecnt hdr2 * 6
            + #charcnt hdr2
            + #leapcnt hdr2 * 12
            + #isstdcnt hdr2
            + #isutcnt hdr2
          val footerOff = v2DataOff + v2DataSize
          val _ =
            if footerOff > len then
              raise TimeZoneError "TimeZone.fromTzifBytes: truncated TZif v2/v3 data block"
            else ()
          val (initialInfo, transSecs, transInfos) = parseTzifBlock (bytes, v2DataOff, true, hdr2)
          val footer = parseFooterBytes (bytes, footerOff, len)
        in
          {
            id = id,
            impl = Tzif {
              initialInfo = initialInfo,
              transSecs = transSecs,
              transInfos = transInfos,
              footer = footer
            }
          }
        end
    end

  (* ---- Instant Offset Lookup & Transition Queries ---- *)

  (* Greatest index i in [0, n-1] with transSecs[i] <= target, or ~1 if target < transSecs[0]. *)
  fun findLastLe (transSecs : IntInf.int vector, target : IntInf.int) =
    BinarySearch.upperBound IntInf.compare (transSecs, target) - 1

  (* Smallest index i in [0, n-1] with transSecs[i] > target, or n if none. *)
  fun findFirstGt (transSecs : IntInf.int vector, target : IntInf.int) =
    BinarySearch.upperBound IntInf.compare (transSecs, target)

  fun offsetAtSec ({impl, ...} : t, instSec : IntInf.int) : offset_info =
    case impl of
      Fixed info => info
    | Posix pd => evalPosixDst (pd, instSec)
    | Tzif {initialInfo, transSecs, transInfos, footer} =>
        let
          val n = Vector.length transSecs
        in
          if n = 0 then
            case footer of
              SOME rule => evalPosixRule (rule, instSec)
            | NONE => initialInfo
          else
            let
              val lastSec = Vector.sub (transSecs, n - 1)
            in
              if IntInf.>= (instSec, lastSec) then
                case footer of
                  SOME rule => evalPosixRule (rule, instSec)
                | NONE => Vector.sub (transInfos, n - 1)
              else
                let
                  val idx = findLastLe (transSecs, instSec)
                in
                  if idx < 0 then initialInfo
                  else Vector.sub (transInfos, idx)
                end
            end
        end

  fun offsetAt (tz, inst) =
    let
      val (instSec, _) = DateTime.instantToEpochSeconds inst
    in
      offsetAtSec (tz, instSec)
    end

  fun mkTransitionOpt (tSec, beforeInfo, afterInfo) : transition option =
    case epochSecToInstantOpt tSec of
      NONE => NONE
    | SOME at => SOME {at = at, beforeInfo = beforeInfo, afterInfo = afterInfo}

  fun nextTransition ({impl, ...} : t, inst : DateTime.instant) : transition option =
    let
      val (instSec, _) = DateTime.instantToEpochSeconds inst
    in
      case impl of
        Fixed _ => NONE
      | Posix pd =>
          (case posixNextTransitionSec (pd, instSec) of
            NONE => NONE
          | SOME triple => mkTransitionOpt triple)
      | Tzif {initialInfo, transSecs, transInfos, footer} =>
          let
            val n = Vector.length transSecs
            fun footerNext afterSec =
              case footer of
                NONE => NONE
              | SOME (PosixFixed _) => NONE
              | SOME (PosixDst pd) =>
                  (case posixNextTransitionSec (pd, afterSec) of
                    NONE => NONE
                  | SOME triple => mkTransitionOpt triple)
          in
            if n = 0 then
              footerNext instSec
            else
              let
                val lastSec = Vector.sub (transSecs, n - 1)
                fun afterInfoAt i =
                  if i = n - 1 then
                    case footer of
                      SOME rule => evalPosixRule (rule, lastSec)
                    | NONE => Vector.sub (transInfos, n - 1)
                  else
                    Vector.sub (transInfos, i)
                fun beforeInfoAt i =
                  if i = 0 then initialInfo else Vector.sub (transInfos, i - 1)
                fun scanTable i =
                  if i >= n then
                    footerNext (if IntInf.> (instSec, lastSec) then instSec else lastSec)
                  else
                    let
                      val bInfo = beforeInfoAt i
                      val aInfo = afterInfoAt i
                      val tSec = Vector.sub (transSecs, i)
                    in
                      if #offsetSec bInfo <> #offsetSec aInfo then
                        case mkTransitionOpt (tSec, bInfo, aInfo) of
                          SOME tr => SOME tr
                        | NONE => scanTable (i + 1)
                      else
                        scanTable (i + 1)
                    end
              in
                if IntInf.< (instSec, lastSec) then
                  scanTable (findFirstGt (transSecs, instSec))
                else
                  footerNext instSec
              end
          end
    end

  fun prevTransition ({impl, ...} : t, inst : DateTime.instant) : transition option =
    let
      val (instSec, _) = DateTime.instantToEpochSeconds inst
    in
      case impl of
        Fixed _ => NONE
      | Posix pd =>
          (case posixPrevTransitionSec (pd, instSec) of
            NONE => NONE
          | SOME triple => mkTransitionOpt triple)
      | Tzif {initialInfo, transSecs, transInfos, footer} =>
          let
            val n = Vector.length transSecs
          in
            if n = 0 then
              case footer of
                SOME (PosixDst pd) =>
                  (case posixPrevTransitionSec (pd, instSec) of
                    NONE => NONE
                  | SOME triple => mkTransitionOpt triple)
              | _ => NONE
            else
              let
                val lastSec = Vector.sub (transSecs, n - 1)
                fun afterInfoAt i =
                  if i = n - 1 then
                    case footer of
                      SOME rule => evalPosixRule (rule, lastSec)
                    | NONE => Vector.sub (transInfos, n - 1)
                  else
                    Vector.sub (transInfos, i)
                fun beforeInfoAt i =
                  if i = 0 then initialInfo else Vector.sub (transInfos, i - 1)
                fun scanDown i =
                  if i < 0 then NONE
                  else
                    let
                      val bInfo = beforeInfoAt i
                      val aInfo = afterInfoAt i
                      val tSec = Vector.sub (transSecs, i)
                    in
                      if #offsetSec bInfo <> #offsetSec aInfo then
                        case mkTransitionOpt (tSec, bInfo, aInfo) of
                          SOME tr => SOME tr
                        | NONE => scanDown (i - 1)
                      else
                        scanDown (i - 1)
                    end
                val footerCandidate =
                  if IntInf.> (instSec, lastSec) then
                    case footer of
                      SOME (PosixDst pd) =>
                        (case posixPrevTransitionSec (pd, instSec) of
                          SOME (tSec, bInfo, aInfo) =>
                            if IntInf.> (tSec, lastSec) then
                              mkTransitionOpt (tSec, bInfo, aInfo)
                            else
                              NONE
                        | NONE => NONE)
                    | _ => NONE
                  else
                    NONE
              in
                case footerCandidate of
                  SOME tr => SOME tr
                | NONE =>
                    let
                      val startIdx =
                        if IntInf.>= (instSec, lastSec) then n - 1
                        else findLastLe (transSecs, instSec)
                    in
                      scanDown startIdx
                    end
              end
          end
    end

  (* ---- Local Wall-Clock Lookup & TC39 Temporal Disambiguation ---- *)

  fun addIntUnique (x : int, xs : int list) =
    if List.exists (fn y => y = x) xs then xs else x :: xs

  fun insertInstantCandidate (item as (inst, _), acc) =
    case acc of
      [] => [item]
    | (h as (hInst, _)) :: rest =>
        case DateTime.compareInstant (inst, hInst) of
          LESS => item :: acc
        | EQUAL => acc
        | GREATER => h :: insertInstantCandidate (item, rest)

  fun lastElem [x] = x
    | lastElem (_ :: rest) = lastElem rest
    | lastElem [] = raise TimeZoneError "TimeZone: internal empty candidate list"

  fun lookupLocal (tz as {impl, ...} : t, plain : DateTime.plain) : local_lookup =
    case impl of
      Fixed info =>
        Unique {
          instant = DateTime.instantFromOffsetPlain (plain, #offsetSec info),
          info = info
        }
    | _ =>
        let
          val utcPlain = DateTime.instantFromUtcPlain plain
          val winStart =
            DateTime.instantAdd (utcPlain, negLocalWindowDur)
            handle CivilDate.CalendarError _ => minInstant
          val winEnd =
            DateTime.instantAdd (utcPlain, localWindowDur)
            handle CivilDate.CalendarError _ => maxInstant

          fun collectTransitions (cur, acc) =
            case nextTransition (tz, cur) of
              NONE => List.rev acc
            | SOME tr =>
                if DateTime.compareInstant (#at tr, winEnd) = GREATER then
                  List.rev acc
                else
                  collectTransitions (#at tr, tr :: acc)

          val trs = collectTransitions (winStart, [])
          val initOff = #offsetSec (offsetAt (tz, winStart))
          val candidateOffsets =
            List.foldl
              (fn (tr, acc) => addIntUnique (#offsetSec (#afterInfo tr), acc))
              [initOff]
              trs

          fun tryOffset (offSec, (acc, anyOor)) =
            let
              val candOpt =
                SOME (DateTime.instantFromOffsetPlain (plain, offSec))
                handle CivilDate.CalendarError _ => NONE
            in
              case candOpt of
                NONE => (acc, true)
              | SOME cand =>
                  let
                    val actualInfo = offsetAt (tz, cand)
                  in
                    if #offsetSec actualInfo = offSec then
                      (insertInstantCandidate ((cand, actualInfo), acc), anyOor)
                    else
                      (acc, anyOor)
                  end
            end

          val (solutions, anyOutOfRange) = List.foldl tryOffset ([], false) candidateOffsets
        in
          case solutions of
            [(inst, info)] => Unique {instant = inst, info = info}
          | (eInst, eInfo) :: (rest as _ :: _) =>
              let
                val (lInst, lInfo) = lastElem rest
              in
                AmbiguousFold {
                  earlier = eInst,
                  earlierInfo = eInfo,
                  later = lInst,
                  laterInfo = lInfo
                }
              end
          | [] =>
              let
                fun findGap [] =
                      if anyOutOfRange then
                        raise CivilDate.CalendarError
                          "TimeZone.lookupLocal: resulting UTC instant out of representable range"
                      else
                        raise TimeZoneError "TimeZone.lookupLocal: unable to locate skipped gap transition"
                  | findGap (tr :: rest) =
                      let
                        val bOff = #offsetSec (#beforeInfo tr)
                        val aOff = #offsetSec (#afterInfo tr)
                      in
                        if aOff > bOff then
                          (let
                            val gapStart = DateTime.instantToOffsetPlain (#at tr, bOff)
                            val gapEnd = DateTime.instantToOffsetPlain (#at tr, aOff)
                          in
                            if DateTime.comparePlain (plain, gapStart) <> LESS
                               andalso DateTime.comparePlain (plain, gapEnd) = LESS then
                              SkippedGap {
                                beforeInfo = #beforeInfo tr,
                                afterInfo = #afterInfo tr,
                                gapSeconds = aOff - bOff,
                                transitionAt = #at tr
                              }
                            else
                              findGap rest
                          end
                          handle CivilDate.CalendarError _ => findGap rest)
                        else
                          findGap rest
                      end
              in
                findGap trs
              end
        end

  fun fromInstant (tz, inst) : zoned =
    let
      val info = offsetAt (tz, inst)
      val localPlain = DateTime.instantToOffsetPlain (inst, #offsetSec info)
    in
      {instant = inst, zone = tz, localPlain = localPlain, info = info}
    end

  fun resolveLocal mode (tz, plain) : zoned =
    case lookupLocal (tz, plain) of
      Unique {instant, info} =>
        {instant = instant, zone = tz, localPlain = plain, info = info}
    | AmbiguousFold {earlier, earlierInfo, later, laterInfo} =>
        (case mode of
          DisambiguateCompatible =>
            {instant = earlier, zone = tz, localPlain = plain, info = earlierInfo}
        | DisambiguateEarlier =>
            {instant = earlier, zone = tz, localPlain = plain, info = earlierInfo}
        | DisambiguateLater =>
            {instant = later, zone = tz, localPlain = plain, info = laterInfo}
        | DisambiguateReject =>
            raise TimeZoneError "TimeZone.resolveLocal: ambiguous local time during fall-back fold")
    | SkippedGap {beforeInfo, afterInfo, ...} =>
        (case mode of
          DisambiguateCompatible =>
            fromInstant (tz, DateTime.instantFromOffsetPlain (plain, #offsetSec beforeInfo))
        | DisambiguateLater =>
            fromInstant (tz, DateTime.instantFromOffsetPlain (plain, #offsetSec beforeInfo))
        | DisambiguateEarlier =>
            fromInstant (tz, DateTime.instantFromOffsetPlain (plain, #offsetSec afterInfo))
        | DisambiguateReject =>
            raise TimeZoneError "TimeZone.resolveLocal: nonexistent local time during spring-forward gap")

  fun resolveWithOffset (conflict, disamb) (tz, plain, offsetSec) : zoned =
    if offsetSec < ~maxFixedOffsetSec orelse offsetSec > maxFixedOffsetSec then
      raise TimeZoneError
        ("TimeZone.resolveWithOffset: offset out of [-86399, 86399]: " ^ Int.toString offsetSec)
    else
      let
        val candInst = DateTime.instantFromOffsetPlain (plain, offsetSec)
        val candInfo = offsetAt (tz, candInst)
      in
        if #offsetSec candInfo = offsetSec then
          {instant = candInst, zone = tz, localPlain = plain, info = candInfo}
        else
          case conflict of
            OffsetReject =>
              raise TimeZoneError
                "TimeZone.resolveWithOffset: explicit UTC offset disagrees with time zone"
          | OffsetUseInstant =>
              fromInstant (tz, candInst)
          | OffsetPreferWall =>
              resolveLocal disamb (tz, plain)
          | OffsetClip =>
              (case lookupLocal (tz, plain) of
                Unique {instant, info} =>
                  {instant = instant, zone = tz, localPlain = plain, info = info}
              | AmbiguousFold _ =>
                  resolveLocal disamb (tz, plain)
              | SkippedGap _ =>
                  fromInstant (tz, candInst))
      end

  fun zonedAddDuration (z : zoned, dur : DateTime.duration) : zoned =
    fromInstant (#zone z, DateTime.instantAdd (#instant z, dur))

  fun zonedAddPeriod (roll, disamb) (z : zoned, per : CivilDate.period) : zoned =
    resolveLocal disamb (#zone z, DateTime.plainAddPeriod roll (#localPlain z, per))

  fun withZoneSameInstant (z : zoned, tz : t) : zoned =
    fromInstant (tz, #instant z)

  fun withZoneSameLocal disamb (z : zoned, tz : t) : zoned =
    resolveLocal disamb (tz, #localPlain z)

  fun compareZonedInstant (a : zoned, b : zoned) =
    DateTime.compareInstant (#instant a, #instant b)

  (* ---- Bounded LRU Zoneinfo Cache & Safe Host Directory Loader ---- *)

  fun isSafeZoneChar c =
    isAsciiAlpha c
    orelse isAsciiDigit c
    orelse c = #"_"
    orelse c = #"+"
    orelse c = #"-"
    orelse c = #"."
    orelse c = #"/"

  fun validateZoneId id =
    let
      val len = String.size id
      val _ =
        if len = 0 then
          raise TimeZoneError "TimeZone.load: empty time zone identifier"
        else if len > maxZoneIdLen then
          raise TimeZoneError "TimeZone.load: time zone identifier exceeds maximum length"
        else if String.sub (id, 0) = #"/" orelse String.sub (id, len - 1) = #"/" then
          raise TimeZoneError ("TimeZone.load: invalid path syntax in time zone identifier: " ^ id)
        else ()
      fun checkChars i =
        if i >= len then ()
        else
          let
            val c = String.sub (id, i)
          in
            if not (isSafeZoneChar c) then
              raise TimeZoneError ("TimeZone.load: forbidden character in time zone identifier: " ^ id)
            else
              checkChars (i + 1)
          end
      val _ = checkChars 0
      val segs = String.fields (fn c => c = #"/") id
      fun checkSeg seg =
        if seg = "" orelse seg = "." orelse seg = ".." then
          raise TimeZoneError ("TimeZone.load: path traversal rejected in time zone identifier: " ^ id)
        else ()
    in
      List.app checkSeg segs
    end

  fun joinPath (dir, rel) =
    let
      val n = String.size dir
    in
      if n = 0 then rel
      else if String.sub (dir, n - 1) = #"/" then dir ^ rel
      else dir ^ "/" ^ rel
    end

  fun builtinOfflineZone id =
    case id of
      "UTC" => SOME {id = "UTC", impl = Fixed utcInfo}
    | "Etc/UTC" => SOME {id = "Etc/UTC", impl = Fixed utcInfo}
    | "GMT" => SOME {id = "GMT", impl = Fixed gmtInfo}
    | "Z" => SOME {id = "Z", impl = Fixed utcInfo}
    | _ => NONE

  fun readBinaryFileBounded path =
    let
      val isDirectory =
        OS.FileSys.isDir path
        handle OS.SysErr (msg, _) =>
          raise TimeZoneError ("TimeZone.load: cannot open zoneinfo file " ^ path ^ ": " ^ msg)
      val _ =
        if isDirectory then
          raise TimeZoneError ("TimeZone.load: zoneinfo path is a directory: " ^ path)
        else ()
      val bytes =
        FileIo.readBytesBounded (Int.toLarge maxTzifFileBytes, path)
        handle FileIo.FileTooLarge _ =>
          raise TimeZoneError ("TimeZone.load: zoneinfo file size out of bounds: " ^ path)
             | IO.Io {name, ...} =>
          raise TimeZoneError ("TimeZone.load: cannot open zoneinfo file " ^ name)
             | OS.SysErr (msg, _) =>
          raise TimeZoneError ("TimeZone.load: cannot open zoneinfo file " ^ path ^ ": " ^ msg)
      val _ =
        if Word8Vector.length bytes < 44 then
          raise TimeZoneError ("TimeZone.load: zoneinfo file size out of bounds: " ^ path)
        else ()
    in
      bytes
    end

  fun createCache {zoneinfoDir, maxEntries} : tz_cache =
    if maxEntries <= 0 then
      raise TimeZoneError "TimeZone.createCache: maxEntries must be positive"
    else
      {zoneinfoDir = zoneinfoDir,
       maxEntries = maxEntries,
       lru = TzLru.new {maxEntries = maxEntries, maxWeight = NONE}}

  fun defaultCache () : tz_cache =
    createCache {zoneinfoDir = "/usr/share/zoneinfo", maxEntries = 64}

  fun load ({zoneinfoDir, maxEntries = _, lru} : tz_cache, id : string) : t =
    let
      val _ = validateZoneId id
    in
      case TzLru.find (lru, id) of
        SOME tz => tz
      | NONE =>
          let
            val tz =
              case builtinOfflineZone id of
                SOME builtin => builtin
              | NONE =>
                  let
                    val path = joinPath (zoneinfoDir, id)
                    val bytes = readBinaryFileBounded path
                  in
                    fromTzifBytes (id, bytes)
                  end
            val () = TzLru.insert (lru, id, tz)
          in
            tz
          end
    end

  fun endsWith (s, suffix) =
    let
      val n = String.size s
      val m = String.size suffix
    in
      n >= m andalso String.substring (s, n - m, m) = suffix
    end

  fun isSkippedTopDir name =
    name = "posix" orelse name = "right"

  fun isSkippedMetaFile name =
    name = "localtime"
    orelse name = "posixrules"
    orelse name = "leapseconds"
    orelse name = "tzdata.zi"
    orelse name = "SECURITY"
    orelse name = "README"
    orelse name = "+VERSION"
    orelse endsWith (name, ".tab")
    orelse endsWith (name, ".list")
    orelse endsWith (name, ".zi")

  fun hasTzifMagic path =
    let
      val hdr = FileIo.readPrefixBytes (4, path) handle _ => Word8Vector.fromList []
    in
      Word8Vector.length hdr = 4
      andalso byteAt (hdr, 0) = 84
      andalso byteAt (hdr, 1) = 90
      andalso byteAt (hdr, 2) = 105
      andalso byteAt (hdr, 3) = 102
    end
    handle _ => false

  fun sortStrings xs = ListSort.sort String.compare xs

  fun availableZones ({zoneinfoDir, ...} : tz_cache) : string list =
    let
      fun walkDir (absDir, relPrefix, depth, acc) =
        if depth > maxDirDepth then acc
        else
          let
            val ds =
              OS.FileSys.openDir absDir
              handle OS.SysErr (msg, _) =>
                if depth = 0 then
                  raise TimeZoneError ("TimeZone.availableZones: cannot open " ^ absDir ^ ": " ^ msg)
                else
                  raise OS.SysErr (msg, NONE)
            fun loop curAcc =
              case OS.FileSys.readDir ds of
                NONE => curAcc
              | SOME entry =>
                  if entry = "" orelse String.sub (entry, 0) = #"." then
                    loop curAcc
                  else if depth = 0 andalso isSkippedTopDir entry then
                    loop curAcc
                  else if isSkippedMetaFile entry then
                    loop curAcc
                  else
                    let
                      val fullPath = joinPath (absDir, entry)
                      val relPath = if relPrefix = "" then entry else relPrefix ^ "/" ^ entry
                      val isDir = (OS.FileSys.isDir fullPath) handle OS.SysErr _ => false
                      val nextAcc =
                        if isDir then
                          (walkDir (fullPath, relPath, depth + 1, curAcc)
                           handle OS.SysErr _ => curAcc)
                        else if hasTzifMagic fullPath then
                          relPath :: curAcc
                        else
                          curAcc
                    in
                      loop nextAcc
                    end
            val res =
              (loop acc before OS.FileSys.closeDir ds)
              handle e => ((OS.FileSys.closeDir ds handle _ => ()); raise e)
          in
            res
          end
    in
      sortStrings (walkDir (zoneinfoDir, "", 0, []))
    end
end
