(* Unidata UDUNITS-2 and CF-Conventions unit parser, formatter, and epoch
   time-axis codec bridged directly to `lib/calendar`.

   Implements: UDUNITS *)
structure Udunits :> UDUNITS =
struct
  datatype cf_calendar =
      CfStandard
    | CfGregorian
    | CfProlepticGregorian
    | CfJulian
    | CfNoLeap
    | CfAllLeap
    | Cf360Day

  type time_ref = {
    unit : Unit.t,
    origin : DateTime.instant,
    calendar : cf_calendar
  }

  datatype parsed =
      UdUnit of Unit.t
    | UdTimeRef of time_ref

  val udunitsVersion = UdunitsData.udunitsVersion

  (* ---- Build Lookup Maps from UdunitsData ---- *)

  fun baseDimFromCode (s : string) : Dimension.base_dim =
    case s of
      "L" => Dimension.Length
    | "M" => Dimension.Mass
    | "T" => Dimension.Time
    | "I" => Dimension.Current
    | "Theta" => Dimension.Temperature
    | "N" => Dimension.Amount
    | "J" => Dimension.LuminousIntensity
    | "Info" => Dimension.Information
    | _ => Dimension.Custom s

  fun kindFromString (s : string) : Dimension.quantity_kind =
    case s of
      "" => Dimension.KindPlain
    | "Angle" => Dimension.KindAngle
    | "SolidAngle" => Dimension.KindSolidAngle
    | "Torque" => Dimension.KindTorque
    | "Energy" => Dimension.KindEnergy
    | "Frequency" => Dimension.KindFrequency
    | "AngularVelocity" => Dimension.KindAngularVelocity
    | "Activity" => Dimension.KindActivity
    | "AbsorbedDose" => Dimension.KindAbsorbedDose
    | "EquivalentDose" => Dimension.KindEquivalentDose
    | "LogRatio" => Dimension.KindLogRatio
    | _ => Dimension.KindCustom s

  fun buildDim (pairs : (string * int * int) list, kindStr : string) : Dimension.t =
    let
      val basePairs =
        List.map (fn (b, n, d) =>
          (baseDimFromCode b, Rational.make (IntInf.fromInt n, IntInf.fromInt d))) pairs
    in
      Dimension.withKind (kindFromString kindStr, Dimension.fromExponents basePairs)
    end

  val (unitByKey, prefixableSet) : (Unit.t StringMap.map * StringSet.set) =
    List.foldl (fn (e : UdunitsData.unit_entry, (um, ps)) =>
      let
        val dim = buildDim (#dim e, #kind e)
        val fac =
          case #exactRatPi e of
            SOME (nStr, dStr, piExp) =>
              let
                val nInf = Option.valOf (IntInf.fromString nStr)
                val dInf = Option.valOf (IntInf.fromString dStr)
              in
                Unit.factorFromPi (Rational.make (nInf, dInf), Rational.fromInt piExp)
              end
          | NONE =>
              let
                val (v, u) = #realFactor e
              in
                Unit.factorMeasured (v, u)
              end
        val unitVal =
          case #offsetRat e of
            NONE => Unit.derived {name = #name e, symbol = #symbol e, factor = fac, dim = dim}
          | SOME (onStr, odStr) =>
              let
                val onInf = Option.valOf (IntInf.fromString onStr)
                val odInf = Option.valOf (IntInf.fromString odStr)
              in
                Unit.withAffine {
                  name = #name e, symbol = #symbol e,
                  factor = fac,
                  offset = Unit.factorFromRational (Rational.make (onInf, odInf)),
                  dim = dim
                }
              end
        val um1 = StringMap.insert (um, #symbol e, unitVal)
        val um2 = StringMap.insert (um1, #name e, unitVal)
        val um3 = List.foldl (fn (al, m) => StringMap.insert (m, al, unitVal)) um2 (#aliases e)
        val ps' = if #prefixable e then StringSet.add (ps, #symbol e) else ps
      in
        (um3, ps')
      end) (StringMap.empty, StringSet.empty) UdunitsData.units

  val prefixByKey : Unit.prefix StringMap.map =
    List.foldl (fn (pe : UdunitsData.prefix_entry, m) =>
      let
        val p : Unit.prefix = {
          name = #name pe,
          symbol = #symbol pe,
          unicodeSymbol = #unicodeSymbol pe,
          ucumCode = #ucumCode pe,
          base = #base pe,
          exponent = #exponent pe
        }
        val m1 = StringMap.insert (m, #symbol pe, p)
        val m2 = StringMap.insert (m1, #name pe, p)
      in
        List.foldl (fn (al, acc) => StringMap.insert (acc, al, p)) m2 (#aliases pe)
      end) StringMap.empty UdunitsData.prefixes

  fun lookupUnitOrPrefixed (sym : string) : Unit.t option =
    case StringMap.find (unitByKey, sym) of
      SOME u => SOME u
    | NONE =>
        let
          val n = String.size sym
          fun tryLen k =
            if k <= 0 then NONE
            else
              let
                val pStr = String.substring (sym, 0, k)
                val uStr = String.extract (sym, k, NONE)
              in
                case (StringMap.find (prefixByKey, pStr), StringMap.find (unitByKey, uStr)) of
                  (SOME p, SOME u) =>
                    if StringSet.member (prefixableSet, Unit.symbol u) andalso Unit.isLinear u then
                      (SOME (Unit.withPrefix (p, u)) handle UnitError.Error _ => NONE)
                    else tryLen (k - 1)
                | _ => tryLen (k - 1)
              end
        in
          if n <= 1 then NONE else tryLen (Int.min (n - 1, 8))
        end

  (* ---- Calendar Helpers ---- *)

  fun calendarToString (c : cf_calendar) : string =
    case c of
      CfStandard => "standard"
    | CfGregorian => "gregorian"
    | CfProlepticGregorian => "proleptic_gregorian"
    | CfJulian => "julian"
    | CfNoLeap => "noleap"
    | CfAllLeap => "all_leap"
    | Cf360Day => "360_day"

  fun calendarFromString (s : string) : cf_calendar option =
    case Ascii.toLower (Ascii.trim s) of
      "standard" => SOME CfStandard
    | "gregorian" => SOME CfGregorian
    | "proleptic_gregorian" => SOME CfProlepticGregorian
    | "julian" => SOME CfJulian
    | "noleap" => SOME CfNoLeap
    | "365_day" => SOME CfNoLeap
    | "all_leap" => SOME CfAllLeap
    | "366_day" => SOME CfAllLeap
    | "360_day" => SOME Cf360Day
    | _ => NONE

  val nanosPerDayInf : IntInf.int = IntInf.fromLarge 86400000000000
  val nanosPerSecInf : IntInf.int = IntInf.fromInt 1000000000

  val noLeapMonthDays = Vector.fromList [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
  val allLeapMonthDays = Vector.fromList [31, 29, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]

  fun cfDaysInMonth (cal : cf_calendar, year : int, month : int) : int =
    if month < 1 orelse month > 12 then 0
    else
      case cal of
        CfNoLeap => Vector.sub (noLeapMonthDays, month - 1)
      | CfAllLeap => Vector.sub (allLeapMonthDays, month - 1)
      | Cf360Day => 30
      | CfProlepticGregorian => CivilDate.daysInMonth (year, month)
      | CfJulian =>
          let
            val (era, yr) = if year >= 1 then (1, year) else (0, 1 - year)
          in
            CalendarSystem.daysInMonth (CalendarSystem.Julian, era, yr, month, false)
          end
      | _ =>
          let
            val cut = CivilDate.fromYmd {year = 1582, month = 10, day = 15}
            val (era, yr) = if year >= 1 then (1, year) else (0, 1 - year)
          in
            CalendarSystem.daysInMonth (CalendarSystem.JulianGregorian cut, era, yr, month, false)
          end

  fun cumDaysNoLeap m =
    let
      fun lp (i, acc) = if i >= m - 1 then acc else lp (i + 1, acc + Vector.sub (noLeapMonthDays, i))
    in
      lp (0, 0)
    end

  fun cumDaysAllLeap m =
    let
      fun lp (i, acc) = if i >= m - 1 then acc else lp (i + 1, acc + Vector.sub (allLeapMonthDays, i))
    in
      lp (0, 0)
    end

  fun floorDivModInf (a : IntInf.int, b : IntInf.int) : IntInf.int * IntInf.int =
    let
      val q = IntInf.div (a, b)
      val r = IntInf.mod (a, b)
    in
      (q, r)
    end

  fun cfYmdToDayIndex (cal : cf_calendar, y : int, m : int, d : int) : IntInf.int =
    let
      val yi = IntInf.fromInt y
    in
      case cal of
        CfNoLeap =>
          IntInf.+ (IntInf.* (yi, 365), IntInf.fromInt (cumDaysNoLeap m + (d - 1)))
      | CfAllLeap =>
          IntInf.+ (IntInf.* (yi, 366), IntInf.fromInt (cumDaysAllLeap m + (d - 1)))
      | Cf360Day =>
          IntInf.+ (IntInf.* (yi, 360), IntInf.fromInt (30 * (m - 1) + (d - 1)))
      | _ =>
          UnitError.fail (UnitError.InvalidArgument, "Internal: cfYmdToDayIndex on non-model calendar")
    end

  fun cfDayIndexToYmd (cal : cf_calendar, idx : IntInf.int) : {year : int, month : int, day : int} =
    let
      val yrLen : IntInf.int =
        case cal of
          CfNoLeap => 365
        | CfAllLeap => 366
        | Cf360Day => 360
        | _ => 365
      val (yInf, doyInf) = floorDivModInf (idx, yrLen)
      val y =
        IntInf.toInt yInf
        handle Overflow =>
          UnitError.fail (UnitError.Overflow, "CF calendar year overflows int")
      val doy = IntInf.toInt doyInf
    in
      case cal of
        Cf360Day =>
          {year = y, month = (doy div 30) + 1, day = (doy mod 30) + 1}
      | CfNoLeap =>
          let
            fun findM (m, rem) =
              let
                val dm = Vector.sub (noLeapMonthDays, m - 1)
              in
                if rem < dm then {year = y, month = m, day = rem + 1}
                else findM (m + 1, rem - dm)
              end
          in
            findM (1, doy)
          end
      | CfAllLeap =>
          let
            fun findM (m, rem) =
              let
                val dm = Vector.sub (allLeapMonthDays, m - 1)
              in
                if rem < dm then {year = y, month = m, day = rem + 1}
                else findM (m + 1, rem - dm)
              end
          in
            findM (1, doy)
          end
      | _ => {year = y, month = 1, day = 1}
    end

  fun calSysOf (cal : cf_calendar) : CalendarSystem.system =
    case cal of
      CfProlepticGregorian => CalendarSystem.Gregorian
    | CfJulian => CalendarSystem.Julian
    | _ => CalendarSystem.JulianGregorian (CivilDate.fromYmd {year = 1582, month = 10, day = 15})

  fun isModelCalendar (cal : cf_calendar) : bool =
    case cal of
      CfNoLeap => true
    | CfAllLeap => true
    | Cf360Day => true
    | _ => false

  fun validateModelYmd (cal : cf_calendar, y : int, m : int, d : int) : unit =
    if y < ~100000000 orelse y > 100000000 then
      UnitError.fail (UnitError.Overflow, "Calendar year out of representable range: " ^ Int.toString y)
    else if m < 1 orelse m > 12 orelse d < 1 orelse d > cfDaysInMonth (cal, y, m) then
      UnitError.fail (UnitError.ParseError, "Invalid calendar date")
    else ()

  fun modelYmdToCivilDate (cal : cf_calendar, y : int, m : int, d : int) : CivilDate.t =
    let
      val () = validateModelYmd (cal, y, m, d)
      val maxD = CivilDate.daysInMonth (y, m)
      val clampedD = Int.min (d, maxD)
    in
      CivilDate.fromYmd {year = y, month = m, day = clampedD}
      handle CivilDate.CalendarError msg => UnitError.fail (UnitError.Overflow, msg)
    end

  fun ymdToCivilDate (cal : cf_calendar, y : int, m : int, d : int) : CivilDate.t =
    if y < ~100000000 orelse y > 100000000 then
      UnitError.fail (UnitError.Overflow, "Calendar year out of representable range: " ^ Int.toString y)
    else if m < 1 orelse m > 12 orelse d < 1 then
      UnitError.fail (UnitError.ParseError, "Invalid calendar date")
    else if isModelCalendar cal then
      modelYmdToCivilDate (cal, y, m, d)
    else
      case cal of
        CfProlepticGregorian =>
          (CivilDate.fromYmd {year = y, month = m, day = d}
           handle CivilDate.CalendarError msg => UnitError.fail (UnitError.ParseError, msg))
      | _ =>
          let
            val sys = calSysOf cal
            val (era, yr) = if y >= 1 then (1, y) else (0, 1 - y)
            val cd : CalendarSystem.cal_date = {
              system = sys, era = era, year = yr,
              month = m, isLeapMonth = false, day = d
            }
          in
            CalendarSystem.toCivilDate cd
            handle CivilDate.CalendarError msg => UnitError.fail (UnitError.ParseError, msg)
          end

  (* ---- CF Timestamp Parser ---- *)

  fun parseUnsignedIntInf (s : string) : IntInf.int option =
    if s = "" then NONE
    else if CharVector.all Ascii.isDigit s then IntInf.fromString s
    else NONE

  fun parseUnsignedIntBounded (s : string, maxVal : int) : int option =
    case parseUnsignedIntInf s of
      NONE => NONE
    | SOME iv =>
        if iv > IntInf.fromInt maxVal then NONE
        else SOME (IntInf.toInt iv)

  fun parseStrictReal (s : string) : real option =
    let
      val trimmed = Ascii.trim s
    in
      if trimmed = "" then NONE
      else
        case Real.scan Substring.getc (Substring.full trimmed) of
          SOME (v, rem) =>
            if Substring.isEmpty rem then SOME v else NONE
        | NONE => NONE
    end

  fun parseSignedYear (s : string) : int option =
    if s = "" then NONE
    else
      let
        val (neg, rest) =
          if String.sub (s, 0) = #"-" then (true, String.extract (s, 1, NONE))
          else if String.sub (s, 0) = #"+" then (false, String.extract (s, 1, NONE))
          else (false, s)
      in
        case parseUnsignedIntInf rest of
          NONE => NONE
        | SOME iv =>
            if iv > IntInf.fromInt 100000000 then
              UnitError.fail (UnitError.Overflow, "CF timestamp year out of bounds: " ^ s)
            else
              let
                val y = IntInf.toInt iv
              in
                SOME (if neg then ~y else y)
              end
      end

  fun parseCfTimestamp (cal : cf_calendar, tsRaw : string) : DateTime.instant =
    let
      val ts = Ascii.trim tsRaw
      val n = String.size ts
      val () =
        if n = 0 then UnitError.fail (UnitError.ParseError, "Empty CF timestamp")
        else ()
      (* Split date part from optional time part at ' ' or 'T' or 't' *)
      fun findSep i =
        if i >= n then NONE
        else
          let val c = String.sub (ts, i)
          in
            if c = #" " orelse c = #"T" orelse c = #"t" orelse c = #"\t" then SOME i
            else findSep (i + 1)
          end
      val (dateStr, restTimeStr) =
        case findSep 0 of
          NONE => (ts, "")
        | SOME idx => (String.substring (ts, 0, idx), Ascii.trim (String.extract (ts, idx + 1, NONE)))

      (* Parse YYYY-M-D with optional leading '-' *)
      val (yearNeg, dateBody) =
        if String.sub (dateStr, 0) = #"-" then (true, String.extract (dateStr, 1, NONE))
        else (false, dateStr)
      val dateParts = String.fields (fn c => c = #"-") dateBody
      val (y, m, d) =
        case dateParts of
          [ys, ms, ds] =>
            let
              val y0 =
                case parseSignedYear ys of
                  SOME v => if yearNeg then ~v else v
                | NONE => UnitError.fail (UnitError.ParseError, "Invalid year in CF timestamp: " ^ dateStr)
              val m0 =
                case parseUnsignedIntInf ms of
                  SOME v => (IntInf.toInt v handle Overflow => ~1)
                | NONE => UnitError.fail (UnitError.ParseError, "Invalid month in CF timestamp: " ^ dateStr)
              val d0 =
                case parseUnsignedIntInf ds of
                  SOME v => (IntInf.toInt v handle Overflow => ~1)
                | NONE => UnitError.fail (UnitError.ParseError, "Invalid day in CF timestamp: " ^ dateStr)
            in
              (y0, m0, d0)
            end
        | _ => UnitError.fail (UnitError.ParseError, "Malformed CF date '" ^ dateStr ^ "' (expected YYYY-MM-DD)")

      val civilD = ymdToCivilDate (cal, y, m, d)

      (* Parse optional time + optional timezone *)
      fun parseTz (tzRaw : string) : int =
        let
          val tz = Ascii.toUpper (Ascii.trim tzRaw)
        in
          if tz = "" orelse tz = "Z" orelse tz = "UTC" orelse tz = "GMT" then 0
          else
            let
              val sign =
                case String.sub (tz, 0) of
                  #"+" => 1
                | #"-" => ~1
                | _ => UnitError.fail (UnitError.ParseError, "Invalid CF timezone '" ^ tzRaw ^ "'")
              val body = String.extract (tz, 1, NONE)
              val (hh, mm) =
                case String.fields (fn c => c = #":") body of
                  [hs] =>
                    if String.size hs = 4 then
                      (Option.getOpt (parseUnsignedIntBounded (String.substring (hs, 0, 2), 23), ~1),
                       Option.getOpt (parseUnsignedIntBounded (String.substring (hs, 2, 2), 59), ~1))
                    else if String.size hs = 2 orelse String.size hs = 1 then
                      (Option.getOpt (parseUnsignedIntBounded (hs, 23), ~1), 0)
                    else (~1, ~1)
                | [hs, ms] =>
                    (Option.getOpt (parseUnsignedIntBounded (hs, 23), ~1),
                     Option.getOpt (parseUnsignedIntBounded (ms, 59), ~1))
                | _ => (~1, ~1)
            in
              if hh < 0 orelse hh > 23 orelse mm < 0 orelse mm > 59 then
                UnitError.fail (UnitError.ParseError, "Invalid CF timezone '" ^ tzRaw ^ "'")
              else sign * (hh * 3600 + mm * 60)
            end
        end

      val (tod, tzOffSec) =
        if restTimeStr = "" then (TimeOfDay.midnight, 0)
        else
          let
            val rn = String.size restTimeStr
            fun findTzStart i =
              if i >= rn then rn
              else
                let val c = String.sub (restTimeStr, i)
                in
                  if c = #"Z" orelse c = #"z" orelse c = #"+" orelse c = #"-"
                     orelse c = #" " orelse c = #"\t"
                     orelse Ascii.isAlpha c then i
                  else findTzStart (i + 1)
                end
            val tzIdx = findTzStart 0
            val hmsStr = Ascii.trim (String.substring (restTimeStr, 0, tzIdx))
            val tzStr = String.extract (restTimeStr, tzIdx, NONE)
            val tzSec = parseTz tzStr
            val (hmsCore, fracStr) =
              case String.fields (fn c => c = #".") hmsStr of
                [core] => (core, "")
              | [core, frac] => (core, frac)
              | _ => UnitError.fail (UnitError.ParseError, "Malformed time in CF timestamp: " ^ hmsStr)
            val (hh, mm, ss) =
              case String.fields (fn c => c = #":") hmsCore of
                [hs, ms] =>
                  (Option.getOpt (parseUnsignedIntBounded (hs, 23), ~1),
                   Option.getOpt (parseUnsignedIntBounded (ms, 59), ~1), 0)
              | [hs, ms, ss] =>
                  (Option.getOpt (parseUnsignedIntBounded (hs, 23), ~1),
                   Option.getOpt (parseUnsignedIntBounded (ms, 59), ~1),
                   Option.getOpt (parseUnsignedIntBounded (ss, 60), ~1))
              | _ => UnitError.fail (UnitError.ParseError, "Malformed HH:MM:SS in CF timestamp: " ^ hmsStr)
            val nanos =
              if fracStr = "" then 0
              else if not (CharVector.all Ascii.isDigit fracStr) then
                UnitError.fail (UnitError.ParseError, "Invalid fractional seconds in CF timestamp")
              else
                let
                  val fLen = String.size fracStr
                  val padded =
                    if fLen >= 9 then String.substring (fracStr, 0, 9)
                    else fracStr ^ CharVector.tabulate (9 - fLen, fn _ => #"0")
                in
                  Option.getOpt (parseUnsignedIntBounded (padded, 999999999), ~1)
                end
            val todVal =
              TimeOfDay.fromHmsNano {hour = hh, minute = mm, second = ss, nanosecond = nanos}
              handle CivilDate.CalendarError msg =>
                UnitError.fail (UnitError.ParseError, "Invalid time of day in CF timestamp: " ^ msg)
          in
            (todVal, tzSec)
          end

      val plain = DateTime.makePlain (civilD, tod)
    in
      DateTime.instantFromOffsetPlain (plain, tzOffSec)
      handle CivilDate.CalendarError msg => UnitError.fail (UnitError.Overflow, msg)
    end

  (* ---- UDUNITS-2 Expression Lexer & Parser ---- *)

  datatype tok =
      TId of string * SourcePos.span
    | TNum of real * Rational.t option * SourcePos.span
    | TPlus of SourcePos.span
    | TMinus of SourcePos.span
    | TStar of SourcePos.span
    | TSlash of SourcePos.span
    | TCaret of SourcePos.span
    | TLParen of SourcePos.span
    | TRParen of SourcePos.span
    | TSpace of SourcePos.span

  fun tokSpan t =
    case t of
      TId (_, sp) => sp
    | TNum (_, _, sp) => sp
    | TPlus sp => sp
    | TMinus sp => sp
    | TStar sp => sp
    | TSlash sp => sp
    | TCaret sp => sp
    | TLParen sp => sp
    | TRParen sp => sp
    | TSpace sp => sp

  fun mkSpan (c1, c2) : SourcePos.span = {
    source = NONE,
    startPos = {byteOffset = IntInf.fromInt (c1 - 1), bitOffset = 0, line = 1, column = c1},
    endPos = {byteOffset = IntInf.fromInt (c2 - 1), bitOffset = 0, line = 1, column = c2}
  }

  fun parseSignedIntInf (s : string) : IntInf.int option =
    let
      val n = String.size s
    in
      if n = 0 then NONE
      else if String.sub (s, 0) = #"-" then
        Option.map IntInf.~ (parseUnsignedIntInf (String.extract (s, 1, NONE)))
      else if String.sub (s, 0) = #"+" then
        parseUnsignedIntInf (String.extract (s, 1, NONE))
      else parseUnsignedIntInf s
    end

  fun parseRationalFromFloatStr (s : string) : Rational.t option =
    let
      val trimmed = Ascii.trim s
      val (neg, body) =
        if String.size trimmed > 0 andalso String.sub (trimmed, 0) = #"-" then
          (true, String.extract (trimmed, 1, NONE))
        else if String.size trimmed > 0 andalso String.sub (trimmed, 0) = #"+" then
          (false, String.extract (trimmed, 1, NONE))
        else (false, trimmed)
      fun splitExp i =
        if i >= String.size body then (body, SOME (IntInf.fromInt 0))
        else if String.sub (body, i) = #"e" orelse String.sub (body, i) = #"E" then
          let
            val mant = String.substring (body, 0, i)
            val expS = String.extract (body, i + 1, NONE)
          in
            (mant, parseSignedIntInf expS)
          end
        else splitExp (i + 1)
      val (mant, expOpt) = splitExp 0
      fun splitDot i =
        if i >= String.size mant then (mant, "")
        else if String.sub (mant, i) = #"." then
          (String.substring (mant, 0, i), String.extract (mant, i + 1, NONE))
        else splitDot (i + 1)
      val (whole, frac) = splitDot 0
      val digits = whole ^ frac
    in
      case expOpt of
        NONE => NONE
      | SOME exp10Inf =>
          let
            val shiftInf = IntInf.- (exp10Inf, IntInf.fromInt (String.size frac))
          in
            if IntInf.abs shiftInf > 60 orelse String.size digits > 120 then NONE
            else
              let val shift = IntInf.toInt shiftInf
              in
                case parseUnsignedIntInf digits of
                  NONE => NONE
                | SOME iv0 =>
                    let
                      val iv = if neg then IntInf.~ iv0 else iv0
                    in
                      if shift >= 0 then
                        SOME (Rational.fromIntInf (IntInf.* (iv, IntInf.pow (10, shift))))
                      else
                        SOME (Rational.make (iv, IntInf.pow (10, ~shift)))
                    end
              end
          end
    end

  fun isSepUtf8 (s : string, i : int) : bool =
    let
      val len = String.size s
      val c = String.sub (s, i)
    in
      (c = #"\194" andalso i + 1 < len andalso String.sub (s, i + 1) = #"\183")
      orelse (c = #"\195" andalso i + 1 < len andalso String.sub (s, i + 1) = #"\151")
      orelse (c = #"\226" andalso i + 2 < len andalso String.sub (s, i + 1) = #"\139"
              andalso String.sub (s, i + 2) = #"\133")
    end

  fun isIdentStartChar (s : string, i : int) : bool =
    let
      val c = String.sub (s, i)
    in
      not (isSepUtf8 (s, i))
      andalso (Ascii.isAlpha c orelse c = #"_" orelse c = #"%" orelse Char.ord c >= 128)
    end

  fun isIdentContChar (s : string, i : int) : bool =
    let
      val c = String.sub (s, i)
    in
      not (isSepUtf8 (s, i))
      andalso (Ascii.isAlpha c orelse c = #"_" orelse c = #"%" orelse Char.ord c >= 128)
    end

  fun tokenizeUd (lim : UnitLimits.t, s : string) : tok list =
    let
      val len = String.size s
      fun scan (i, acc, count) =
        if i >= len then List.rev acc
        else if count >= #maxTokens lim then
          UnitError.failAt (UnitError.LimitExceeded, mkSpan (i + 1, i + 2),
            "UDUNITS expression exceeds maxTokens")
        else
          let
            val c = String.sub (s, i)
          in
            if Ascii.isSpace c then
              let
                fun skipSp j = if j < len andalso Ascii.isSpace (String.sub (s, j)) then skipSp (j + 1) else j
                val jEnd = skipSp (i + 1)
              in
                case acc of
                  [] => scan (jEnd, acc, count)
                | TSpace _ :: _ => scan (jEnd, acc, count)
                | _ =>
                    if jEnd >= len then List.rev acc
                    else scan (jEnd, TSpace (mkSpan (i + 1, jEnd + 1)) :: acc, count + 1)
              end
            else if c = #"*" andalso i + 1 < len andalso String.sub (s, i + 1) = #"*" then
              scan (i + 2, TCaret (mkSpan (i + 1, i + 3)) :: acc, count + 1)
            else if c = #"*" orelse c = #"." then
              scan (i + 1, TStar (mkSpan (i + 1, i + 2)) :: acc, count + 1)
            else if c = #"\194" andalso i + 1 < len andalso String.sub (s, i + 1) = #"\183" then
              scan (i + 2, TStar (mkSpan (i + 1, i + 3)) :: acc, count + 1)
            else if c = #"\195" andalso i + 1 < len andalso String.sub (s, i + 1) = #"\151" then
              scan (i + 2, TStar (mkSpan (i + 1, i + 3)) :: acc, count + 1)
            else if c = #"\226" andalso i + 2 < len andalso String.sub (s, i + 1) = #"\139"
                    andalso String.sub (s, i + 2) = #"\133" then
              scan (i + 3, TStar (mkSpan (i + 1, i + 4)) :: acc, count + 1)
            else if c = #"/" then
              scan (i + 1, TSlash (mkSpan (i + 1, i + 2)) :: acc, count + 1)
            else if c = #"^" then
              scan (i + 1, TCaret (mkSpan (i + 1, i + 2)) :: acc, count + 1)
            else if c = #"(" then
              scan (i + 1, TLParen (mkSpan (i + 1, i + 2)) :: acc, count + 1)
            else if c = #")" then
              scan (i + 1, TRParen (mkSpan (i + 1, i + 2)) :: acc, count + 1)
            else if c = #"+" then
              scan (i + 1, TPlus (mkSpan (i + 1, i + 2)) :: acc, count + 1)
            else if c = #"-" then
              scan (i + 1, TMinus (mkSpan (i + 1, i + 2)) :: acc, count + 1)
            else if Ascii.isDigit c then
              let
                fun takeDigits j = if j < len andalso Ascii.isDigit (String.sub (s, j)) then takeDigits (j + 1) else j
                val j0 = takeDigits i
                val j1 =
                  if j0 + 1 < len andalso String.sub (s, j0) = #"."
                     andalso Ascii.isDigit (String.sub (s, j0 + 1)) then
                    takeDigits (j0 + 1)
                  else j0
                val jEnd =
                  if j1 < len andalso (String.sub (s, j1) = #"e" orelse String.sub (s, j1) = #"E") then
                    let
                      val j2 =
                        if j1 + 1 < len andalso (String.sub (s, j1 + 1) = #"+" orelse String.sub (s, j1 + 1) = #"-") then
                          j1 + 2
                        else j1 + 1
                      val j3 = takeDigits j2
                    in
                      if j3 > j2 then j3 else j1
                    end
                  else j1
                val txt = String.substring (s, i, jEnd - i)
                val sp = mkSpan (i + 1, jEnd + 1)
                val rv =
                  case parseStrictReal txt of
                    SOME r => r
                  | NONE => UnitError.failAt (UnitError.ParseError, sp, "Invalid number '" ^ txt ^ "'")
                val qOpt = parseRationalFromFloatStr txt
              in
                scan (jEnd, TNum (rv, qOpt, sp) :: acc, count + 1)
              end
            else if isIdentStartChar (s, i) then
              let
                fun takeId j =
                  if j < len andalso isIdentContChar (s, j) then takeId (j + 1) else j
                val jEnd = takeId (i + 1)
                val txt = String.substring (s, i, jEnd - i)
                val sp = mkSpan (i + 1, jEnd + 1)
              in
                if txt = "per" then scan (jEnd, TSlash sp :: acc, count + 1)
                else scan (jEnd, TId (txt, sp) :: acc, count + 1)
              end
            else
              UnitError.failAt (UnitError.ParseError, mkSpan (i + 1, i + 2),
                "Unexpected character '" ^ Char.toString c ^ "' in UDUNITS expression")
          end
    in
      scan (0, [], 0)
    end

  fun isSignedIntNum (rv : real, qOpt : Rational.t option) : IntInf.int option =
    case qOpt of
      SOME q => if Rational.isInt q then SOME (Rational.num q) else NONE
    | NONE =>
        if Real.isFinite rv andalso Real.== (rv, Real.realRound rv) then
          (SOME (Real.toLargeInt IEEEReal.TO_NEAREST rv) handle Overflow => NONE)
        else NONE

  fun parseUdUnitExpr (lim : UnitLimits.t, exprStr : string) : Unit.t =
    let
      val trimmed = Ascii.trim exprStr
      val () =
        if String.size trimmed > #maxInputBytes lim then
          UnitError.fail (UnitError.LimitExceeded, "UDUNITS expression exceeds maxInputBytes")
        else if trimmed = "" then
          UnitError.fail (UnitError.ParseError, "Empty UDUNITS expression")
        else ()
      val toks = tokenizeUd (lim, trimmed)
      val termCountRef = ref 0
      fun bumpTerms sp =
        let val c = !termCountRef + 1
        in
          if c > #maxTerms lim then
            UnitError.failAt (UnitError.LimitExceeded, sp, "UDUNITS expression exceeds maxTerms")
          else termCountRef := c
        end

      fun intInfBitLen (x : IntInf.int) : int =
        let val ax = IntInf.abs x
        in if ax = 0 then 0 else IntInf.log2 ax + 1 end

      fun checkUnitBounds (sp : SourcePos.span, u : Unit.t) : Unit.t =
        let
          val () =
            if List.length (Unit.terms u) > #maxTerms lim then
              UnitError.failAt (UnitError.LimitExceeded, sp, "UDUNITS expression exceeds maxTerms")
            else ()
          val () =
            case Unit.factor u of
              Unit.ExactFactor {rat, ...} =>
                let val maxB = #maxFactorBits lim
                in
                  if intInfBitLen (Rational.num rat) > maxB
                     orelse intInfBitLen (Rational.den rat) > maxB then
                    UnitError.failAt (UnitError.LimitExceeded, sp,
                      "UDUNITS factor exceeds maxFactorBits (" ^ Int.toString maxB ^ ")")
                  else ()
                end
            | Unit.MeasuredFactor _ => ()
        in
          u
        end

      fun stripLeadingSpaces (TSpace _ :: rest) = stripLeadingSpaces rest
        | stripLeadingSpaces ts = ts

      fun parseSignedNum ts =
        case ts of
          TMinus _ :: TNum (rv, qOpt, sp) :: rest =>
            (Option.map Rational.~ qOpt, ~rv, sp, rest)
        | TPlus _ :: TNum (rv, qOpt, sp) :: rest =>
            (qOpt, rv, sp, rest)
        | TNum (rv, qOpt, sp) :: rest =>
            (qOpt, rv, sp, rest)
        | t :: _ => UnitError.failAt (UnitError.ParseError, tokSpan t, "Expected numeric value")
        | [] => UnitError.fail (UnitError.ParseError, "Unexpected end of UDUNITS expression")

      fun requireExactExp (qOpt, rv, sp) : Rational.t =
        case qOpt of
          SOME q => q
        | NONE =>
            if not (Real.isFinite rv) orelse Real.abs rv > Real.fromInt (#maxExponentNum lim) then
              UnitError.failAt (UnitError.LimitExceeded, sp, "Exponent exceeds UnitLimits")
            else
              UnitError.failAt (UnitError.ParseError, sp, "Exponent must be an exact rational")

      fun parseExponent ts =
        case stripLeadingSpaces ts of
          TLParen sp :: rest =>
            let
              val (qOpt, rv, spEnd, r1) = parseSignedNum (stripLeadingSpaces rest)
              val q = requireExactExp (qOpt, rv, spEnd)
              val (qFin, rFin) =
                case stripLeadingSpaces r1 of
                  TSlash _ :: r2 =>
                    let
                      val (qDenOpt, rvDen, spDen, r3) = parseSignedNum (stripLeadingSpaces r2)
                      val qDen = requireExactExp (qDenOpt, rvDen, spDen)
                    in
                      if Rational.isZero qDen then
                        UnitError.failAt (UnitError.Overflow, spEnd, "Zero denominator in exponent")
                      else (Rational./ (q, qDen), r3)
                    end
                | r => (q, r)
            in
              case stripLeadingSpaces rFin of
                TRParen _ :: rOut => (qFin, sp, rOut)
              | t :: _ => UnitError.failAt (UnitError.ParseError, tokSpan t, "Expected ')' after exponent")
              | [] => UnitError.failAt (UnitError.ParseError, sp, "Unclosed '(' in exponent")
            end
        | ts' =>
            let
              val (qOpt, rv, sp, rest) = parseSignedNum ts'
            in
              case isSignedIntNum (rv, qOpt) of
                SOME n => (Rational.fromIntInf n, sp, rest)
              | NONE =>
                  if not (Real.isFinite rv) orelse Real.abs rv > Real.fromInt (#maxExponentNum lim) then
                    UnitError.failAt (UnitError.LimitExceeded, sp, "Exponent exceeds UnitLimits")
                  else
                    UnitError.failAt (UnitError.ParseError, sp, "Non-integer exponent must be parenthesized")
            end

      fun parseAtom (depth : int, ts : tok list) : Unit.t * tok list =
        if depth > #maxDepth lim then
          UnitError.fail (UnitError.LimitExceeded, "UDUNITS parenthesis depth exceeds maxDepth")
        else
          case stripLeadingSpaces ts of
            TLParen sp :: rest =>
              let
                val (u, r1) = parseMulDiv (depth + 1, rest)
              in
                case stripLeadingSpaces r1 of
                  TRParen _ :: r2 => (u, r2)
                | t :: _ => UnitError.failAt (UnitError.ParseError, tokSpan t, "Expected ')'")
                | [] => UnitError.failAt (UnitError.ParseError, sp, "Unclosed '('")
              end
          | TId (id, sp) :: rest =>
              if (id = "lg" orelse id = "ln" orelse id = "lb")
                 andalso (case rest of TLParen _ :: _ => true | _ => false) then
                let
                  val (spL, restAfterL) =
                    case rest of TLParen s0 :: r0 => (s0, r0) | _ => (sp, [])
                  val r0 = stripLeadingSpaces restAfterL
                  val r1 =
                    case r0 of
                      TId ("re", _) :: r => stripLeadingSpaces r
                    | _ => r0
                  val (refU, r2) = parseMulDiv (depth + 1, r1)
                  val r3 =
                    case stripLeadingSpaces r2 of
                      TRParen _ :: r => r
                    | t :: _ => UnitError.failAt (UnitError.ParseError, tokSpan t, "Expected ')' closing log unit")
                    | [] => UnitError.failAt (UnitError.ParseError, spL, "Unclosed '(' in log unit")
                  val baseVal =
                    case id of
                      "lg" => 10.0
                    | "ln" => Math.e
                    | _ => 2.0
                  val logDim =
                    if Unit.isDimensionless refU then
                      Dimension.withKind (Dimension.KindLogRatio, Dimension.one)
                    else Unit.dimension refU
                  val logU = Unit.withLog {
                    name = id ^ "(re " ^ Unit.symbol refU ^ ")",
                    symbol = id ^ "(re " ^ Unit.symbol refU ^ ")",
                    base = baseVal,
                    refFactor = Unit.factor refU,
                    multiplier = 1.0,
                    dim = logDim
                  }
                in
                  (logU, r3)
                end
              else
                let
                  val () = bumpTerms sp
                  val u0 =
                    case lookupUnitOrPrefixed id of
                      SOME u => u
                    | NONE =>
                        UnitError.failAt (UnitError.UnknownUnit, sp,
                          "Unknown UDUNITS unit '" ^ id ^ "'")
                in
                  (* Handle attached trailing integer exponent without space: e.g. m2, s-1, s+2 *)
                  case rest of
                    TNum (rv, qOpt, spE) :: rest1 =>
                      (case isSignedIntNum (rv, qOpt) of
                        SOME eVal =>
                          if IntInf.abs eVal > IntInf.fromInt (#maxExponentNum lim) then
                            UnitError.failAt (UnitError.LimitExceeded, spE, "Exponent exceeds maxExponentNum")
                          else (Unit.powRatWith lim (u0, Rational.fromIntInf eVal), rest1)
                      | NONE => (u0, rest))
                  | TMinus _ :: TNum (rv, qOpt, spE) :: rest1 =>
                      (* Only treat '-' immediately after identifier (no TSpace!) as negative exponent *)
                      (case isSignedIntNum (rv, qOpt) of
                        SOME eVal =>
                          if IntInf.abs eVal > IntInf.fromInt (#maxExponentNum lim) then
                            UnitError.failAt (UnitError.LimitExceeded, spE, "Exponent exceeds maxExponentNum")
                          else (Unit.powRatWith lim (u0, Rational.fromIntInf (IntInf.~ eVal)), rest1)
                      | NONE => (u0, rest))
                  | TPlus _ :: TNum (rv, qOpt, spE) :: rest1 =>
                      (case isSignedIntNum (rv, qOpt) of
                        SOME eVal =>
                          if IntInf.abs eVal > IntInf.fromInt (#maxExponentNum lim) then
                            UnitError.failAt (UnitError.LimitExceeded, spE, "Exponent exceeds maxExponentNum")
                          else (Unit.powRatWith lim (u0, Rational.fromIntInf eVal), rest1)
                      | NONE => (u0, rest))
                  | _ => (u0, rest)
                end
          | TNum (rv, qOpt, sp) :: rest =>
              let
                val () = bumpTerms sp
                val () =
                  if not (Real.isFinite rv) orelse rv <= 0.0 then
                    UnitError.failAt (UnitError.InvalidArgument, sp,
                      "Numeric unit multiplier must be positive and finite")
                  else ()
                val fac =
                  case qOpt of
                    SOME q =>
                      let
                        val maxB = #maxFactorBits lim
                        val () =
                          if intInfBitLen (Rational.num q) > maxB
                             orelse intInfBitLen (Rational.den q) > maxB then
                            UnitError.failAt (UnitError.LimitExceeded, sp,
                              "UDUNITS numeric factor exceeds maxFactorBits")
                          else ()
                      in
                        Unit.factorFromRational q
                      end
                  | NONE => Unit.factorMeasured (rv, 0.0)
                val sym = Real.toString rv
                val u = Unit.derived {name = sym, symbol = sym, factor = fac, dim = Dimension.one}
              in
                (u, rest)
              end
          | t :: _ =>
              UnitError.failAt (UnitError.ParseError, tokSpan t, "Unexpected token in UDUNITS expression")
          | [] =>
              UnitError.fail (UnitError.ParseError, "Unexpected end of UDUNITS expression")

      and parsePower (depth : int, ts : tok list) : Unit.t * tok list =
        let
          val (lhs, rest) = parseAtom (depth, ts)
        in
          case stripLeadingSpaces rest of
            TCaret _ :: r1 =>
              let
                val (q, spQ, r2) = parseExponent r1
                val maxN = IntInf.fromInt (#maxExponentNum lim)
                val maxD = IntInf.fromInt (#maxExponentDen lim)
                val () =
                  if IntInf.abs (Rational.num q) > maxN orelse Rational.den q > maxD then
                    UnitError.failAt (UnitError.LimitExceeded, spQ, "Exponent exceeds UnitLimits")
                  else ()
              in
                (Unit.powRatWith lim (lhs, q), r2)
              end
          | _ => (lhs, rest)
        end

      and scaleLogUnit (k : real, logU : Unit.t) : Unit.t =
        case Unit.scale logU of
          Unit.ScaleLog {base, refFactor, multiplier} =>
            Unit.withLog {
              name = Real.toString k ^ " " ^ Unit.name logU,
              symbol = Real.toString k ^ " " ^ Unit.symbol logU,
              base = base,
              refFactor = refFactor,
              multiplier = multiplier / k,
              dim = Unit.dimension logU
            }
        | _ => logU

      and parseMulDiv (depth : int, ts : tok list) : Unit.t * tok list =
        let
          val (first, rest) = parsePower (depth, ts)
          fun combineMul (sp, a, b) =
            if Unit.isLog b andalso Unit.isLinear a andalso Unit.isDimensionless a then
              scaleLogUnit (Unit.factorToReal (Unit.factor a), b)
            else if Unit.isLog a andalso Unit.isLinear b andalso Unit.isDimensionless b then
              scaleLogUnit (Unit.factorToReal (Unit.factor b), a)
            else checkUnitBounds (sp, Unit.mul (a, b))
          fun combineDiv (sp, a, b) =
            if Unit.isLog a andalso Unit.isLinear b andalso Unit.isDimensionless b then
              scaleLogUnit (1.0 / Unit.factorToReal (Unit.factor b), a)
            else checkUnitBounds (sp, Unit.divOp (a, b))
          fun loop (acc, r) =
            case r of
              TStar sp :: r1 =>
                let val (rhs, r2) = parsePower (depth, r1)
                in loop (combineMul (sp, acc, rhs), r2) end
            | TSlash sp :: r1 =>
                let val (rhs, r2) = parsePower (depth, r1)
                in loop (combineDiv (sp, acc, rhs), r2) end
            | TSpace sp :: r1 =>
                (case r1 of
                  [] => (acc, [])
                | TRParen _ :: _ => (acc, r1)
                | TStar _ :: _ => loop (acc, r1)
                | TSlash _ :: _ => loop (acc, r1)
                | _ =>
                    let val (rhs, r2) = parsePower (depth, r1)
                    in loop (combineMul (sp, acc, rhs), r2) end)
            | _ => (acc, r)
        in
          loop (first, rest)
        end

      val (u, rem) = parseMulDiv (0, toks)
    in
      case stripLeadingSpaces rem of
        [] => u
      | t :: _ =>
          UnitError.failAt (UnitError.ParseError, tokSpan t,
            "Unexpected trailing token in UDUNITS expression")
    end

  (* ---- Splitting Epoch / Offset Keyword Clauses ---- *)

  fun splitOnSep (s : string) : (string * string * string) option =
    let
      val n = String.size s
      val kws = [" since ", " after ", " from ", " ref "]
      val lower = Ascii.toLower s
      fun findSub (pat : string) : int option =
        let
          val m = String.size pat
          fun lp i =
            if i + m > n then NONE
            else if String.substring (lower, i, m) = pat then SOME i
            else lp (i + 1)
        in
          lp 0
        end
      fun tryKws [] =
            let
              fun findAt i =
                if i >= n then NONE
                else if String.sub (s, i) = #"@" then SOME i
                else findAt (i + 1)
            in
              case findAt 0 of
                SOME idx =>
                  SOME (Ascii.trim (String.substring (s, 0, idx)),
                        "@",
                        Ascii.trim (String.extract (s, idx + 1, NONE)))
              | NONE => NONE
            end
        | tryKws (kw :: rest) =
            case findSub kw of
              SOME idx =>
                SOME (Ascii.trim (String.substring (s, 0, idx)),
                      Ascii.trim kw,
                      Ascii.trim (String.extract (s, idx + String.size kw, NONE)))
            | NONE => tryKws rest
    in
      tryKws kws
    end

  fun looksLikeDate (rhs : string) : bool =
    let
      val trimmed = Ascii.trim rhs
      val parts = String.tokens (fn c => c = #"-" orelse c = #" " orelse c = #"T") trimmed
    in
      (* If the ENTIRE string parses as a finite real, it is a numeric affine offset, NOT a date *)
      case parseStrictReal trimmed of
        SOME _ => false
      | NONE => List.length parts >= 3
    end

  fun makeAffineOffsetUnit (baseU : Unit.t, offVal : real, offRatOpt : Rational.t option) : Unit.t =
    if not (Real.isFinite offVal) then
      UnitError.fail (UnitError.Overflow, "Non-finite affine offset")
    else
      let
        val (f0Fac, f0RatOpt, o0RatOpt, o0Real) =
          case Unit.scale baseU of
            Unit.ScaleLinear =>
              let val f = Unit.factor baseU
              in (f, Unit.factorToRationalOpt f, SOME Rational.zero, 0.0) end
          | Unit.ScaleAffine {offset} =>
              let val f = Unit.factor baseU
              in (f, Unit.factorToRationalOpt f,
                  Unit.factorToRationalOpt offset, Unit.factorToReal offset) end
          | Unit.ScaleLog _ =>
              UnitError.fail (UnitError.LogScaleError,
                "Cannot apply affine offset to logarithmic unit " ^ Unit.symbol baseU)
          | Unit.ScaleSpecial {id, toLinear, ...} =>
              if String.isPrefix "affine_neg:" id then
                let
                  val o0R = toLinear 0.0
                  val slopeR = toLinear 1.0 - o0R
                  val f0 =
                    if Real.== (slopeR, 1.0) then Unit.factorOne
                    else Unit.factorMeasured (slopeR, 0.0)
                  val f0Q = if Real.== (slopeR, 1.0) then SOME Rational.one else NONE
                in
                  (f0, f0Q, NONE, o0R)
                end
              else
                UnitError.fail (UnitError.LogScaleError,
                  "Cannot apply affine offset to special unit " ^ Unit.symbol baseU)
        val f0 = Unit.factorToReal f0Fac
      in
        case (f0RatOpt, offRatOpt, o0RatOpt) of
          (SOME qF0, SOME qOff, SOME qO0) =>
            let
              val qTot = Rational.+ (Rational.* (qF0, qOff), qO0)
            in
              case Rational.sign qTot of
                0 =>
                  Unit.derived {
                    name = Unit.name baseU,
                    symbol = Unit.symbol baseU,
                    factor = f0Fac,
                    dim = Unit.dimension baseU
                  }
              | 1 =>
                  Unit.withAffine {
                    name = Unit.symbol baseU ^ " @ " ^ Real.toString offVal,
                    symbol = Unit.symbol baseU ^ "@" ^ Real.toString offVal,
                    factor = f0Fac,
                    offset = Unit.factorFromRational qTot,
                    dim = Unit.dimension baseU
                  }
              | _ =>
                  let
                    val slope = Rational.toReal qF0
                    val newOff = Rational.toReal qTot
                  in
                    Unit.withSpecial {
                      name = Unit.symbol baseU ^ " @ " ^ Real.toString offVal,
                      symbol = Unit.symbol baseU ^ "@" ^ Real.toString offVal,
                      id = "affine_neg:" ^ Unit.symbol baseU ^ "@" ^ Real.toString offVal,
                      dim = Unit.dimension baseU,
                      toLinear = fn x => slope * x + newOff,
                      fromLinear = fn y => (y - newOff) / slope
                    }
                  end
            end
        | _ =>
            let
              val newOff = f0 * offVal + o0Real
            in
              if not (Real.isFinite newOff) then
                UnitError.fail (UnitError.Overflow, "Non-finite affine offset")
              else if Real.== (newOff, 0.0) then
                Unit.derived {
                  name = Unit.name baseU,
                  symbol = Unit.symbol baseU,
                  factor = f0Fac,
                  dim = Unit.dimension baseU
                }
              else if newOff > 0.0 then
                Unit.withAffine {
                  name = Unit.symbol baseU ^ " @ " ^ Real.toString offVal,
                  symbol = Unit.symbol baseU ^ "@" ^ Real.toString offVal,
                  factor = f0Fac,
                  offset = Unit.factorMeasured (newOff, 0.0),
                  dim = Unit.dimension baseU
                }
              else
                Unit.withSpecial {
                  name = Unit.symbol baseU ^ " @ " ^ Real.toString offVal,
                  symbol = Unit.symbol baseU ^ "@" ^ Real.toString offVal,
                  id = "affine_neg:" ^ Unit.symbol baseU ^ "@" ^ Real.toString offVal,
                  dim = Unit.dimension baseU,
                  toLinear = fn x => f0 * x + newOff,
                  fromLinear = fn y => (y - newOff) / f0
                }
            end
      end

  fun parseWith {limits : UnitLimits.t, calendar : cf_calendar} (spec : string) : parsed =
    let
      val () = UnitLimits.validate limits
      val trimmed = Ascii.trim spec
      val () =
        if String.size trimmed > #maxInputBytes limits then
          UnitError.fail (UnitError.LimitExceeded, "UDUNITS spec exceeds maxInputBytes")
        else if trimmed = "" then
          UnitError.fail (UnitError.ParseError, "Empty UDUNITS specification")
        else ()
    in
      case splitOnSep trimmed of
        NONE => UdUnit (parseUdUnitExpr (limits, trimmed))
      | SOME (lhs, kw, rhs) =>
          if (kw = "@" orelse kw = "from") andalso not (looksLikeDate rhs) then
            let
              val baseU = parseUdUnitExpr (limits, lhs)
              val offVal =
                case parseStrictReal rhs of
                  SOME r => r
                | NONE =>
                    UnitError.fail (UnitError.ParseError,
                      "Expected numeric offset or CF date after '" ^ kw ^ "', got '" ^ rhs ^ "'")
              val offRatOpt = parseRationalFromFloatStr rhs
            in
              UdUnit (makeAffineOffsetUnit (baseU, offVal, offRatOpt))
            end
          else
            let
              val stepU = parseUdUnitExpr (limits, lhs)
              val () =
                if not (Unit.isLinear stepU)
                   orelse not (Dimension.compatibleWith Dimension.IgnoreKinds
                                (Unit.dimension stepU, Dimension.time)) then
                  UnitError.fail (UnitError.DimensionMismatch,
                    "CF reference-time step unit must have Time dimension, got '" ^ lhs ^ "'")
                else ()
              val inst = parseCfTimestamp (calendar, rhs)
            in
              UdTimeRef {unit = stepU, origin = inst, calendar = calendar}
            end
    end

  fun parse (spec : string) : parsed =
    parseWith {limits = UnitLimits.default, calendar = CfStandard} spec

  fun parseUnit (spec : string) : Unit.t =
    case parse spec of
      UdUnit u => u
    | UdTimeRef _ =>
        UnitError.fail (UnitError.ParseError,
          "Expected unit expression in Udunits.parseUnit, got CF epoch time reference")

  fun parseTimeRef {calendar : cf_calendar} (spec : string) : time_ref =
    case parseWith {limits = UnitLimits.default, calendar = calendar} spec of
      UdTimeRef tr => tr
    | UdUnit _ =>
        UnitError.fail (UnitError.ParseError,
          "Expected CF '<unit> since <timestamp>' time reference, got '" ^ spec ^ "'")

  (* ---- Formatting ---- *)

  fun format (u : Unit.t) : string =
    if Unit.isLog u orelse Unit.isSpecial u orelse Unit.isAffine u then
      Unit.symbol u
    else
      let
        val ts = Unit.terms u
        fun fmtTerm (t : Unit.term) =
          let
            val p = case #prefix t of NONE => "" | SOME pr => #symbol pr
            val b = p ^ #symbol t
            val e = #exp t
          in
            if e = Rational.one then b
            else if Rational.isInt e then
              let
                val n = Rational.num e
                val absS = IntInf.toString (IntInf.abs n)
              in
                if n < 0 then b ^ "-" ^ absS else b ^ absS
              end
            else b ^ "^(" ^ Rational.toString e ^ ")"
          end
      in
        case ts of
          [] => "1"
        | _ => String.concatWith " " (List.map fmtTerm ts)
      end

  fun pad2 n =
    if n < 10 then "0" ^ Int.toString n else Int.toString n

  fun pad4Year y =
    let
      val neg = y < 0
      val ay = Int.abs y
      val s = Int.toString ay
      val pad =
        if String.size s >= 4 then s
        else CharVector.tabulate (4 - String.size s, fn _ => #"0") ^ s
    in
      if neg then "-" ^ pad else pad
    end

  fun formatTimeRef (tref : time_ref) : string =
    let
      val plain = DateTime.instantToUtcPlain (#origin tref)
      val cd = DateTime.plainDate plain
      val tod = DateTime.plainTime plain
      val (y, m, d) =
        if isModelCalendar (#calendar tref) orelse #calendar tref = CfProlepticGregorian then
          let val ymd = CivilDate.toYmd cd
          in (#year ymd, #month ymd, #day ymd) end
        else
          let
            val calD = CalendarSystem.fromCivilDate (calSysOf (#calendar tref)) cd
            val astroY = if #era calD = 0 then 1 - (#year calD) else #year calD
          in
            (astroY, #month calD, #day calD)
          end
      val hms = TimeOfDay.toHmsNano tod
      val baseStr =
        format (#unit tref) ^ " since "
        ^ pad4Year y ^ "-" ^ pad2 m ^ "-" ^ pad2 d ^ " "
        ^ pad2 (#hour hms) ^ ":" ^ pad2 (#minute hms) ^ ":" ^ pad2 (#second hms)
    in
      if #nanosecond hms = 0 then baseStr ^ " UTC"
      else
        let
          val nsStr = Int.toString (#nanosecond hms)
          val padded = CharVector.tabulate (9 - String.size nsStr, fn _ => #"0") ^ nsStr
          fun trimZeros k =
            if k <= 1 then String.substring (padded, 0, k)
            else if String.sub (padded, k - 1) = #"0" then trimZeros (k - 1)
            else String.substring (padded, 0, k)
        in
          baseStr ^ "." ^ trimZeros 9 ^ " UTC"
        end
    end

  (* ---- Time-Axis Offset <-> Instant Bridges (IntInf-safe) ---- *)

  fun offsetToDeltaNanos (u : Unit.t, offset : real) : IntInf.int =
    if not (Real.isFinite offset) then
      UnitError.fail (UnitError.Overflow, "Non-finite time offset")
    else
      let
        val secPerUnit = Unit.factorToReal (Unit.factor u)
        val secsReal = offset * secPerUnit
        val () =
          if not (Real.isFinite secsReal) orelse Real.abs secsReal > 1.0e17 then
            UnitError.fail (UnitError.Overflow, "Time offset overflows representable calendar range")
          else ()
        val wholeSecs =
          Real.toLargeInt IEEEReal.TO_ZERO secsReal
          handle Overflow =>
            UnitError.fail (UnitError.Overflow, "Time offset overflows IntInf seconds")
        val fracSecs = secsReal - Real.fromLargeInt wholeSecs
        val fracNanos =
          Real.toLargeInt IEEEReal.TO_NEAREST (fracSecs * 1.0e9)
          handle Overflow =>
            UnitError.fail (UnitError.Overflow, "Time offset overflows IntInf nanoseconds")
      in
        IntInf.+ (IntInf.* (wholeSecs, nanosPerSecInf), fracNanos)
      end

  fun deltaNanosToOffset (u : Unit.t, nanosInf : IntInf.int) : real =
    let
      val secPerUnit = Unit.factorToReal (Unit.factor u)
      val qSecs = IntInf.quot (nanosInf, nanosPerSecInf)
      val rNanos = IntInf.rem (nanosInf, nanosPerSecInf)
      val secs = Real.fromLargeInt qSecs + Real.fromLargeInt rNanos / 1.0e9
      val res = secs / secPerUnit
    in
      if Real.isFinite res then res
      else UnitError.fail (UnitError.Overflow, "Time offset overflows IEEE-754 real")
    end

  fun instantToModelNanos (cal : cf_calendar, inst : DateTime.instant) : IntInf.int =
    let
      val plain = DateTime.instantToUtcPlain inst
      val ymd = CivilDate.toYmd (DateTime.plainDate plain)
      val dayIdx = cfYmdToDayIndex (cal, #year ymd, #month ymd, #day ymd)
      val todNanos = IntInf.fromInt (TimeOfDay.toNanos (DateTime.plainTime plain))
    in
      IntInf.+ (IntInf.* (dayIdx, nanosPerDayInf), todNanos)
    end

  fun modelNanosToInstant (cal : cf_calendar, totalNanos : IntInf.int) : DateTime.instant =
    let
      val (dayIdx, todNanosInf) = floorDivModInf (totalNanos, nanosPerDayInf)
      val {year, month, day} = cfDayIndexToYmd (cal, dayIdx)
      val cd = modelYmdToCivilDate (cal, year, month, day)
      val tod =
        TimeOfDay.fromNanos (IntInf.toInt todNanosInf)
        handle CivilDate.CalendarError msg => UnitError.fail (UnitError.Overflow, msg)
    in
      DateTime.instantFromUtcPlain (DateTime.makePlain (cd, tod))
    end

  fun offsetToInstant (tref : time_ref, offset : real) : DateTime.instant =
    let
      val deltaNanos = offsetToDeltaNanos (#unit tref, offset)
    in
      if isModelCalendar (#calendar tref) then
        let
          val origNanos = instantToModelNanos (#calendar tref, #origin tref)
        in
          modelNanosToInstant (#calendar tref, IntInf.+ (origNanos, deltaNanos))
        end
      else
        let
          val dur =
            DateTime.durationFromNanos deltaNanos
            handle CivilDate.CalendarError msg => UnitError.fail (UnitError.Overflow, msg)
        in
          DateTime.instantAdd (#origin tref, dur)
          handle CivilDate.CalendarError msg => UnitError.fail (UnitError.Overflow, msg)
        end
    end

  fun instantToOffset (tref : time_ref, inst : DateTime.instant) : real =
    let
      val deltaNanos =
        if isModelCalendar (#calendar tref) then
          IntInf.- (instantToModelNanos (#calendar tref, inst),
                    instantToModelNanos (#calendar tref, #origin tref))
        else
          DateTime.durationToTotalNanos (DateTime.instantDiff (#origin tref, inst))
    in
      deltaNanosToOffset (#unit tref, deltaNanos)
    end

  fun convertTimeRef {src : time_ref, dst : time_ref, offset : real} : real =
    if isModelCalendar (#calendar src) andalso #calendar src = #calendar dst then
      let
        val cal = #calendar src
        val deltaNanos = offsetToDeltaNanos (#unit src, offset)
        val targetNanos = IntInf.+ (instantToModelNanos (cal, #origin src), deltaNanos)
        val diffDst = IntInf.- (targetNanos, instantToModelNanos (cal, #origin dst))
      in
        deltaNanosToOffset (#unit dst, diffDst)
      end
    else
      instantToOffset (dst, offsetToInstant (src, offset))

  (* ---- Compatibility & Direct String Conversion ---- *)

  fun isCompatible (specA : string, specB : string) : bool =
    (case (parse specA, parse specB) of
      (UdUnit uA, UdUnit uB) =>
        UnitConvert.canConvert {src = uA, dst = uB, policy = UnitConvert.ignoreKindsPolicy}
    | (UdTimeRef tA, UdTimeRef tB) => #calendar tA = #calendar tB orelse
        (not (isModelCalendar (#calendar tA)) andalso not (isModelCalendar (#calendar tB)))
    | _ => false)
    handle UnitError.Error _ => false

  fun convert {value : real, fromSpec : string, toSpec : string} : real =
    case (parse fromSpec, parse toSpec) of
      (UdUnit uA, UdUnit uB) =>
        UnitConvert.convertRealWith UnitConvert.ignoreKindsPolicy {
          src = uA, dst = uB, value = value
        }
    | (UdTimeRef tA, UdTimeRef tB) =>
        convertTimeRef {src = tA, dst = tB, offset = value}
    | _ =>
        UnitError.fail (UnitError.DimensionMismatch,
          "Cannot convert between an ordinary unit and a CF reference-epoch time axis")
end
