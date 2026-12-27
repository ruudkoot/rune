(* Bitset-compiled business-day calendars with O(1) lookup, O(1) popcount
   business-day counts, O(log W) business-day addition, joint FX calendars,
   ISDA roll conventions, tenors, coupon schedules, and exact day-count
   fractions (docs/plans/lib/calendar.md, M7). *)

(* Implements: BUSINESS_CALENDAR *)
structure BusinessCalendar :> BUSINESS_CALENDAR =
struct
  datatype observed_rule =
      Unobserved
    | NearestWeekday
    | NextMonday
    | NextBusinessDay

  datatype easter_kind =
      WesternGregorian
    | EasternOrthodox

  datatype holiday_rule =
      FixedDate of {
        name : string,
        month : int,
        day : int,
        observed : observed_rule,
        fromYear : int option,
        toYear : int option
      }
    | NthWeekday of {
        name : string,
        month : int,
        weekday : CivilDate.weekday,
        nth : int,
        fromYear : int option,
        toYear : int option
      }
    | LastWeekday of {
        name : string,
        month : int,
        weekday : CivilDate.weekday,
        fromYear : int option,
        toYear : int option
      }
    | EasterOffset of {
        name : string,
        kind : easter_kind,
        offsetDays : int,
        fromYear : int option,
        toYear : int option
      }
    | CalendarHoliday of {
        name : string,
        system : CalendarSystem.system,
        month : int,
        isLeapMonth : bool,
        day : int,
        observed : observed_rule,
        fromYear : int option,
        toYear : int option
      }
    | VernalEquinoxJp of {
        name : string,
        observed : observed_rule,
        fromYear : int option,
        toYear : int option
      }
    | AutumnalEquinoxJp of {
        name : string,
        observed : observed_rule,
        fromYear : int option,
        toYear : int option
      }
    | CitizensSandwichJp of {
        name : string,
        fromYear : int option,
        toYear : int option
      }
    | IncidentalHoliday of {
        name : string,
        date : CivilDate.t
      }
    | ExtraWorkingDay of {
        name : string,
        date : CivilDate.t
      }

  type weekend_regime = {
    fromDate : CivilDate.t option,
    weekends : CivilDate.weekday list
  }

  type spec = {
    name : string,
    compiledYears : int * int,
    weekends : CivilDate.weekday list,
    weekendRegimes : weekend_regime list,
    rules : holiday_rule list
  }

  datatype roll_convention =
      Unadjusted
    | Following
    | ModifiedFollowing
    | Preceding
    | ModifiedPreceding
    | EndOfMonthModifiedFollowing

  datatype tenor =
      Spot of int
    | TenorDays of int
    | TenorWeeks of int
    | TenorMonths of int
    | TenorYears of int
    | ImmQuarterly of int

  datatype stub_rule =
      ShortFront
    | LongFront
    | ShortBack
    | LongBack

  (* Internal rule expression supporting exact out-of-window evaluation, holiday
     name queries, incidental overrides, and joint intersection/union calendars. *)
  datatype rule_expr =
      Base of {
        defaultMask : Word.word,
        timedRegimes : (int * Word.word) vector,
        rules : holiday_rule list,
        extraWorkdays : int vector,
        sandwichRules : {name : string, fromYear : int option, toYear : int option} list
      }
    | AddExtras of {
        inner : rule_expr,
        extraHolidays : (int * string) list,
        extraWorkdays : int vector
      }
    | JoinInter of rule_expr * rule_expr
    | JoinUnion of rule_expr * rule_expr

  datatype t = Cal of {
    label : string,
    baseRd : int,
    totalDays : int,
    bits : Word64Vector.vector,
    prefix : int vector,
    expr : rule_expr
  }

  type schedule_spec = {
    effective : CivilDate.t,
    termination : CivilDate.t,
    tenor : tenor,
    calendar : t,
    roll : roll_convention,
    stub : stub_rule,
    endOfMonth : bool,
    maxPeriods : int
  }

  datatype day_count =
      Act360
    | Act365Fixed
    | ActActIsda
    | ActActIcma of {frequency : int, refStart : CivilDate.t, refEnd : CivilDate.t}
    | Thirty360Us
    | ThirtyE360Eurobond
    | ThirtyE360Isda of {isMaturity : bool}
    | Bus252 of t

  val maxCompiledYears : int = 1000

  val minRd = CivilDate.toRataDie CivilDate.minDate
  val maxRd = CivilDate.toRataDie CivilDate.maxDate

  val zeroBig = IntInf.fromInt 0
  val oneBig = IntInf.fromInt 1
  val thirtyBig = IntInf.fromInt 30
  val threeSixtyBig = IntInf.fromInt 360
  val threeSixtyFiveBig = IntInf.fromInt 365
  val twoFiftyTwoBig = IntInf.fromInt 252

  (* Maximum step search for next/prev/add business day to guard against
     degenerate calendars with all 7 weekdays closed. *)
  val maxDegenerateGap = 4000

  fun bizErr msg = raise CivilDate.CalendarError ("BusinessCalendar: " ^ msg)

  (* ---- SWAR 64-bit Popcount and Bit Selection ---- *)

  val m1 : Word64.word = 0wx5555555555555555
  val m2 : Word64.word = 0wx3333333333333333
  val m4 : Word64.word = 0wx0F0F0F0F0F0F0F0F
  val h01 : Word64.word = 0wx0101010101010101

  fun popcount64 (x : Word64.word) : int =
    let
      val x1 = Word64.- (x, Word64.andb (Word64.>> (x, 0w1), m1))
      val x2 = Word64.+ (Word64.andb (x1, m2), Word64.andb (Word64.>> (x1, 0w2), m2))
      val x3 = Word64.andb (Word64.+ (x2, Word64.>> (x2, 0w4)), m4)
    in
      Word64.toInt (Word64.>> (Word64.* (x3, h01), 0w56))
    end

  fun selectBit64 (word : Word64.word, k : int) : int =
    let
      val c32 = popcount64 (Word64.andb (word, 0wx00000000FFFFFFFF))
      val (w1, k1, pos1) =
        if k < c32 then (word, k, 0)
        else (Word64.>> (word, 0w32), k - c32, 32)
      val c16 = popcount64 (Word64.andb (w1, 0wx000000000000FFFF))
      val (w2, k2, pos2) =
        if k1 < c16 then (w1, k1, pos1)
        else (Word64.>> (w1, 0w16), k1 - c16, pos1 + 16)
      val c8 = popcount64 (Word64.andb (w2, 0wx00000000000000FF))
      val (w3, k3, pos3) =
        if k2 < c8 then (w2, k2, pos2)
        else (Word64.>> (w2, 0w8), k2 - c8, pos2 + 8)
      val c4 = popcount64 (Word64.andb (w3, 0wx000000000000000F))
      val (w4, k4, pos4) =
        if k3 < c4 then (w3, k3, pos3)
        else (Word64.>> (w3, 0w4), k3 - c4, pos3 + 4)
      val c2 = popcount64 (Word64.andb (w4, 0wx0000000000000003))
      val (w5, k5, pos5) =
        if k4 < c2 then (w4, k4, pos4)
        else (Word64.>> (w4, 0w2), k4 - c2, pos4 + 2)
      val c1 = Word64.toInt (Word64.andb (w5, 0w1))
    in
      if k5 < c1 then pos5 else pos5 + 1
    end

  fun buildPrefix (bits : Word64Vector.vector) : int vector =
    let
      val wLen = Word64Vector.length bits
      val arr = Array.array (wLen + 1, 0)
      fun fill (i, acc) =
        if i >= wLen then ()
        else
          let
            val acc' = acc + popcount64 (Word64Vector.sub (bits, i))
          in
            Array.update (arr, i + 1, acc');
            fill (i + 1, acc')
          end
    in
      fill (0, 0);
      Array.vector arr
    end

  (* ---- General Sorting & Set Helpers ---- *)

  fun mergeSort cmp xs = ListSort.sort cmp xs

  fun intVecFromList xs =
    Vector.fromList (ListSort.sortUnique Int.compare xs)

  fun intVecMember (vec : int vector, target : int) : bool =
    Option.isSome (BinarySearch.find Int.compare (vec, target))

  fun dedupStrings xs =
    let
      fun has ([], _) = false
        | has (y :: ys, s) = (y = s) orelse has (ys, s)
      fun go ([], acc) = List.rev acc
        | go (s :: rest, acc) =
            if has (acc, s) then go (rest, acc)
            else go (rest, s :: acc)
    in
      go (xs, [])
    end

  (* ---- Weekend Masks and Regimes ---- *)

  fun weekdayBit (w : CivilDate.weekday) : Word.word =
    Word.<< (0w1, Word.fromInt (CivilDate.weekdayToIso w - 1))

  fun maskFromWeekdays (ws : CivilDate.weekday list) : Word.word =
    List.foldl (fn (w, acc) => Word.orb (acc, weekdayBit w)) 0w0 ws

  fun isWeekendMask (mask : Word.word, rd : int) : bool =
    let
      val bitIdx = (rd - 1) mod 7
    in
      Word.andb (mask, Word.<< (0w1, Word.fromInt bitIdx)) <> 0w0
    end

  fun weekendMaskAt (defaultMask : Word.word, timedRegimes : (int * Word.word) vector, rd : int) : Word.word =
    let
      val n = Vector.length timedRegimes
    in
      if n = 0 then defaultMask
      else
        let
          val k = BinarySearch.partitionPoint (fn i => #1 (Vector.sub (timedRegimes, i)) <= rd) (0, n)
        in
          if k = 0 then defaultMask else #2 (Vector.sub (timedRegimes, k - 1))
        end
    end

  fun isWeekendBase (defaultMask, timedRegimes, rd) =
    isWeekendMask (weekendMaskAt (defaultMask, timedRegimes, rd), rd)

  (* ---- Easter & Japanese Equinox Helpers ---- *)

  fun westernEaster (y : int) : CivilDate.t =
    let
      val a = y mod 19
      val b = y div 100
      val c = y mod 100
      val d = b div 4
      val e = b mod 4
      val f = (b + 8) div 25
      val g = (b - f + 1) div 3
      val h = (19 * a + b - d - g + 15) mod 30
      val i = c div 4
      val k = c mod 4
      val l = (32 + 2 * e + 2 * i - h - k) mod 7
      val m = (a + 11 * h + 22 * l) div 451
      val month = (h + l - 7 * m + 114) div 31
      val day = ((h + l - 7 * m + 114) mod 31) + 1
    in
      CivilDate.fromYmd {year = y, month = month, day = day}
    end

  fun orthodoxEaster (y : int) : CivilDate.t =
    let
      val a = y mod 4
      val b = y mod 7
      val c = y mod 19
      val d = (19 * c + 15) mod 30
      val e = (2 * a + 4 * b - d + 34) mod 7
      val month = (d + e + 114) div 31
      val day = ((d + e + 114) mod 31) + 1
      val (era, yr) = if y >= 1 then (1, y) else (0, 1 - y)
    in
      CalendarSystem.toCivilDate {
        system = CalendarSystem.Julian,
        era = era,
        year = yr,
        month = month,
        isLeapMonth = false,
        day = day
      }
    end

  fun easterDate (WesternGregorian, y) = westernEaster y
    | easterDate (EasternOrthodox, y) = orthodoxEaster y

  (* Japanese equinox dates in JST (UTC+9) via CalAstro Meeus apparent solar longitude. *)
  fun jpEquinoxRd (y : int, approxMonth : int, approxDay : int, targetDeg : real) : int =
    let
      val approxRd = CivilDate.toRataDie (CivilDate.fromYmd {year = y, month = approxMonth, day = approxDay})
      val guessJde = CalAstro.utToJde (CalAstro.rdToJdUt approxRd + 0.5)
      val exactJde = CalAstro.solarLongitudeNear (guessJde, targetDeg)
      val exactJdUt = CalAstro.jdeToUt exactJde
      (* Add +9 hours = 9/24 = 0.375 days for JST (UTC+9). *)
      val jstJd = exactJdUt + 0.375
    in
      CalAstro.jdUtToRdFloor jstJd
    end

  fun vernalEquinoxJpRd y = jpEquinoxRd (y, 3, 20, 0.0)
  fun autumnalEquinoxJpRd y = jpEquinoxRd (y, 9, 22, 180.0)

  (* ---- Rule Validation and Declarative Evaluation ---- *)

  fun yearInBounds (fromOpt : int option, toOpt : int option, y : int) : bool =
    (case fromOpt of NONE => true | SOME fy => y >= fy)
    andalso (case toOpt of NONE => true | SOME ty => y <= ty)

  fun validateRule (r : holiday_rule) : unit =
    case r of
      FixedDate {month, day, ...} =>
        if month < 1 orelse month > 12 then
          bizErr ("FixedDate: invalid month " ^ Int.toString month)
        else if day < 1 orelse day > CivilDate.daysInMonth (2000, month) then
          bizErr ("FixedDate: invalid day " ^ Int.toString day ^ " for month " ^ Int.toString month)
        else ()
    | NthWeekday {month, nth, ...} =>
        if month < 1 orelse month > 12 then
          bizErr ("NthWeekday: invalid month " ^ Int.toString month)
        else if nth = 0 orelse nth < ~5 orelse nth > 5 then
          bizErr ("NthWeekday: invalid nth " ^ Int.toString nth)
        else ()
    | LastWeekday {month, ...} =>
        if month < 1 orelse month > 12 then
          bizErr ("LastWeekday: invalid month " ^ Int.toString month)
        else ()
    | EasterOffset _ => ()
    | CalendarHoliday {month, day, ...} =>
        if month < 1 orelse day < 1 then
          bizErr "CalendarHoliday: month and day must be positive"
        else ()
    | VernalEquinoxJp _ => ()
    | AutumnalEquinoxJp _ => ()
    | CitizensSandwichJp _ => ()
    | IncidentalHoliday _ => ()
    | ExtraWorkingDay _ => ()

  (* Fast sorted-array occupancy & lookup over a range of days using a
     mutable array for the compilation/year window, keeping resolution O(H). *)
  fun resolveRangeHolidays (
      defaultMask : Word.word,
      timedRegimes : (int * Word.word) vector,
      rules : holiday_rule list,
      sandwichRules : {name : string, fromYear : int option, toYear : int option} list,
      startYr : int,
      endYr : int,
      winStartRd : int,
      winEndRd : int
    ) : (int * string list) vector =
    let
      val pad = 31
      val bufStart = Int.max (minRd, winStartRd - pad)
      val bufEnd = Int.min (maxRd, winEndRd + pad)
      val bufLen = bufEnd - bufStart + 1
      val isWkd = fn rd => isWeekendBase (defaultMask, timedRegimes, rd)

      val slots : string list Array.array = Array.array (bufLen, [])

      fun markSlot (rd : int, nm : string) =
        if rd >= bufStart andalso rd <= bufEnd then
          let
            val idx = rd - bufStart
            val cur = Array.sub (slots, idx)
          in
            if List.exists (fn s => s = nm) cur then ()
            else Array.update (slots, idx, cur @ [nm])
          end
        else ()

      fun isSlotOccupied (rd : int) =
        if rd >= bufStart andalso rd <= bufEnd then
          not (List.null (Array.sub (slots, rd - bufStart)))
        else false

      fun nearestNonWeekend (rd : int) : int =
        if not (isWkd rd) then rd
        else
          let
            val prevOpen = rd - 1 >= minRd andalso not (isWkd (rd - 1))
            val nextOpen = rd + 1 <= maxRd andalso not (isWkd (rd + 1))
          in
            if prevOpen andalso not nextOpen then rd - 1
            else if nextOpen andalso not prevOpen then rd + 1
            else if nextOpen then rd + 1
            else
              let
                fun search step =
                  if step > 14 then rd
                  else if rd + step <= maxRd andalso not (isWkd (rd + step)) then rd + step
                  else if rd - step >= minRd andalso not (isWkd (rd - step)) then rd - step
                  else search (step + 1)
              in
                search 2
              end
          end

      (* Collect raw events (rd, seqIdx, name, observed) across startYr-1 .. endYr+1. *)
      val genStartYr = Int.max (~1000000000, startYr - 1)
      val genEndYr = Int.min (1000000000, endYr + 1)

      fun collectForRule (r : holiday_rule, acc : (int * int * string * observed_rule) list, seq : int) =
        case r of
          IncidentalHoliday {name = nm, date} =>
            let
              val rd = CivilDate.toRataDie date
            in
              if rd >= bufStart andalso rd <= bufEnd then
                ((rd, seq, nm, Unobserved) :: acc, seq + 1)
              else (acc, seq)
            end
        | ExtraWorkingDay _ => (acc, seq)
        | CitizensSandwichJp _ => (acc, seq)
        | FixedDate {name = nm, month, day, observed, fromYear, toYear} =>
            let
              fun loop (y, a, s) =
                if y > genEndYr then (a, s)
                else if not (yearInBounds (fromYear, toYear, y)) then loop (y + 1, a, s)
                else
                  case CivilDate.fromYmdOpt {year = y, month = month, day = day} of
                    NONE => loop (y + 1, a, s)
                  | SOME d =>
                      let
                        val rd = CivilDate.toRataDie d
                      in
                        if rd >= bufStart andalso rd <= bufEnd then
                          loop (y + 1, (rd, s, nm, observed) :: a, s + 1)
                        else loop (y + 1, a, s)
                      end
            in
              loop (genStartYr, acc, seq)
            end
        | NthWeekday {name = nm, month, weekday, nth, fromYear, toYear} =>
            let
              fun loop (y, a, s) =
                if y > genEndYr then (a, s)
                else if not (yearInBounds (fromYear, toYear, y)) then loop (y + 1, a, s)
                else
                  let
                    val dOpt =
                      SOME (CivilDate.nthWeekdayOfMonth {year = y, month = month, weekday = weekday, nth = nth})
                      handle CivilDate.CalendarError _ => NONE
                  in
                    case dOpt of
                      NONE => loop (y + 1, a, s)
                    | SOME d =>
                        let
                          val rd = CivilDate.toRataDie d
                        in
                          if rd >= bufStart andalso rd <= bufEnd then
                            loop (y + 1, (rd, s, nm, Unobserved) :: a, s + 1)
                          else loop (y + 1, a, s)
                        end
                  end
            in
              loop (genStartYr, acc, seq)
            end
        | LastWeekday {name = nm, month, weekday, fromYear, toYear} =>
            let
              fun loop (y, a, s) =
                if y > genEndYr then (a, s)
                else if not (yearInBounds (fromYear, toYear, y)) then loop (y + 1, a, s)
                else
                  let
                    val d = CivilDate.nthWeekdayOfMonth {year = y, month = month, weekday = weekday, nth = ~1}
                    val rd = CivilDate.toRataDie d
                  in
                    if rd >= bufStart andalso rd <= bufEnd then
                      loop (y + 1, (rd, s, nm, Unobserved) :: a, s + 1)
                    else loop (y + 1, a, s)
                  end
            in
              loop (genStartYr, acc, seq)
            end
        | EasterOffset {name = nm, kind, offsetDays, fromYear, toYear} =>
            let
              fun loop (y, a, s) =
                if y > genEndYr then (a, s)
                else if not (yearInBounds (fromYear, toYear, y)) then loop (y + 1, a, s)
                else
                  let
                    val dOpt =
                      SOME (CivilDate.addDays (easterDate (kind, y), offsetDays))
                      handle CivilDate.CalendarError _ => NONE
                  in
                    case dOpt of
                      NONE => loop (y + 1, a, s)
                    | SOME d =>
                        let
                          val rd = CivilDate.toRataDie d
                        in
                          if rd >= bufStart andalso rd <= bufEnd then
                            loop (y + 1, (rd, s, nm, Unobserved) :: a, s + 1)
                          else loop (y + 1, a, s)
                        end
                  end
            in
              loop (genStartYr, acc, seq)
            end
        | VernalEquinoxJp {name = nm, observed, fromYear, toYear} =>
            let
              fun loop (y, a, s) =
                if y > genEndYr then (a, s)
                else if not (yearInBounds (fromYear, toYear, y)) then loop (y + 1, a, s)
                else
                  let
                    val rd = vernalEquinoxJpRd y
                  in
                    if rd >= bufStart andalso rd <= bufEnd then
                      loop (y + 1, (rd, s, nm, observed) :: a, s + 1)
                    else loop (y + 1, a, s)
                  end
            in
              loop (genStartYr, acc, seq)
            end
        | AutumnalEquinoxJp {name = nm, observed, fromYear, toYear} =>
            let
              fun loop (y, a, s) =
                if y > genEndYr then (a, s)
                else if not (yearInBounds (fromYear, toYear, y)) then loop (y + 1, a, s)
                else
                  let
                    val rd = autumnalEquinoxJpRd y
                  in
                    if rd >= bufStart andalso rd <= bufEnd then
                      loop (y + 1, (rd, s, nm, observed) :: a, s + 1)
                    else loop (y + 1, a, s)
                  end
            in
              loop (genStartYr, acc, seq)
            end
        | CalendarHoliday {name = nm, system, month, isLeapMonth, day, observed, fromYear, toYear} =>
            let
              val spanRange = DateRange.closed (CivilDate.fromRataDie bufStart, CivilDate.fromRataDie bufEnd)
              val maxB = Int.max (32, (genEndYr - genStartYr + 4) * 4)
              val buckets =
                CalendarSystem.bucketsInRange {
                  system = system,
                  grain = CalendarSystem.GrainYear,
                  range = spanRange,
                  maxBuckets = maxB
                }
              fun loopBuckets ([], a, s) = (a, s)
                | loopBuckets (b :: bs, a, s) =
                    let
                      val {era, year = cy, ...} = CalendarSystem.bucketParts b
                    in
                      case CalendarSystem.toCivilDateOpt {
                        system = system,
                        era = era,
                        year = cy,
                        month = month,
                        isLeapMonth = isLeapMonth,
                        day = day
                      } of
                        NONE => loopBuckets (bs, a, s)
                      | SOME d =>
                          let
                            val rd = CivilDate.toRataDie d
                            val gy = #year (CivilDate.toYmd d)
                          in
                            if rd >= bufStart andalso rd <= bufEnd
                               andalso yearInBounds (fromYear, toYear, gy) then
                              loopBuckets (bs, (rd, s, nm, observed) :: a, s + 1)
                            else loopBuckets (bs, a, s)
                          end
                    end
            in
              loopBuckets (buckets, acc, seq)
            end

      val (rawEventsRev, _) =
        List.foldl (fn (r, (a, s)) => collectForRule (r, a, s)) ([], 0) rules
      val rawEvents = List.rev rawEventsRev

      (* Pass 1a: Unobserved holidays and non-weekend holidays land directly. *)
      val () =
        List.app (fn (rd, _, nm, obs) =>
          case obs of
            Unobserved => markSlot (rd, nm)
          | _ => if not (isWkd rd) then markSlot (rd, nm) else ()
        ) rawEvents

      (* Pass 1b: NearestWeekday holidays falling on weekends shift to nearest non-weekend. *)
      val () =
        List.app (fn (rd, _, nm, obs) =>
          case obs of
            NearestWeekday =>
              if isWkd rd then markSlot (nearestNonWeekend rd, nm) else ()
          | _ => ()
        ) rawEvents

      (* Pass 2: NextMonday and NextBusinessDay holidays falling on weekends cascade forward
         in ascending chronological order of raw date. *)
      val cascading =
        List.filter (fn (rd, _, _, obs) =>
          (obs = NextMonday orelse obs = NextBusinessDay) andalso isWkd rd
        ) rawEvents

      val sortedCascading =
        mergeSort (fn ((rd1, s1, _, _), (rd2, s2, _, _)) =>
          case Int.compare (rd1, rd2) of
            EQUAL => Int.compare (s1, s2)
          | other => other) cascading

      fun advanceCascade (cur : int, stepsLeft : int) : int option =
        if stepsLeft <= 0 orelse cur > maxRd then NONE
        else if not (isWkd cur) andalso not (isSlotOccupied cur) then SOME cur
        else advanceCascade (cur + 1, stepsLeft - 1)

      val () =
        List.app (fn (rd, _, nm, _) =>
          case advanceCascade (rd + 1, 366) of
            SOME target => markSlot (target, nm)
          | NONE => ()
        ) sortedCascading

      (* Pass 3: CitizensSandwichJp -- any non-weekend non-holiday day directly
         sandwiched between two holidays (rd - 1 and rd + 1) becomes a holiday. *)
      val () =
        if List.null sandwichRules then ()
        else
          let
            fun collectSandwiches (idx, acc) =
              if idx >= bufLen - 1 then List.rev acc
              else
                let
                  val rd = bufStart + idx
                in
                  if List.null (Array.sub (slots, idx))
                     andalso not (isWkd rd)
                     andalso not (List.null (Array.sub (slots, idx - 1)))
                     andalso not (List.null (Array.sub (slots, idx + 1))) then
                    collectSandwiches (idx + 1, rd :: acc)
                  else
                    collectSandwiches (idx + 1, acc)
                end
            val candidates = collectSandwiches (1, [])
          in
            List.app (fn rd =>
              let
                val gy = #year (CivilDate.toYmd (CivilDate.fromRataDie rd))
              in
                List.app (fn {name = nm, fromYear, toYear} =>
                  if yearInBounds (fromYear, toYear, gy) then markSlot (rd, nm)
                  else ()
                ) sandwichRules
              end
            ) candidates
          end

      (* Extract entries strictly inside [winStartRd, winEndRd]. *)
      fun extract (rd, acc) =
        if rd > winEndRd then Vector.fromList (List.rev acc)
        else
          let
            val nms = Array.sub (slots, rd - bufStart)
          in
            if List.null nms then extract (rd + 1, acc)
            else extract (rd + 1, (rd, nms) :: acc)
          end
    in
      extract (winStartRd, [])
    end

  fun lookupHolVec (vec : (int * string list) vector, rd : int) : string list =
    let
      fun go (lo, hi) =
        if lo > hi then []
        else
          let
            val mid = lo + (hi - lo) div 2
            val (k, nms) = Vector.sub (vec, mid)
          in
            if rd = k then nms
            else if rd < k then go (lo, mid - 1)
            else go (mid + 1, hi)
          end
    in
      go (0, Vector.length vec - 1)
    end

  (* ---- Rule Expression Evaluation (Exact Out-of-Window & Query Engine) ---- *)

  fun evalYearHolidaysBase (
      {defaultMask, timedRegimes, rules, extraWorkdays = _, sandwichRules},
      year : int
    ) : (int * string list) vector =
    let
      val yStart = CivilDate.toRataDie (CivilDate.fromYmd {year = year, month = 1, day = 1})
      val yEnd = CivilDate.toRataDie (CivilDate.fromYmd {year = year, month = 12, day = 31})
    in
      resolveRangeHolidays (defaultMask, timedRegimes, rules, sandwichRules, year, year, yStart, yEnd)
    end

  fun evalIsWeekend (expr : rule_expr, rd : int) : bool =
    case expr of
      Base {defaultMask, timedRegimes, ...} =>
        isWeekendBase (defaultMask, timedRegimes, rd)
    | AddExtras {inner, ...} =>
        evalIsWeekend (inner, rd)
    | JoinInter (a, b) =>
        evalIsWeekend (a, rd) orelse evalIsWeekend (b, rd)
    | JoinUnion (a, b) =>
        evalIsWeekend (a, rd) andalso evalIsWeekend (b, rd)

  fun evalHolidayNames (expr : rule_expr, rd : int) : string list =
    case expr of
      Base (b as {extraWorkdays, ...}) =>
        if intVecMember (extraWorkdays, rd) then []
        else
          let
            val y = #year (CivilDate.toYmd (CivilDate.fromRataDie rd))
            val hols = evalYearHolidaysBase (b, y)
          in
            lookupHolVec (hols, rd)
          end
    | AddExtras {inner, extraHolidays, extraWorkdays} =>
        if intVecMember (extraWorkdays, rd) then []
        else
          let
            val added =
              List.foldr (fn ((hrd, nm), acc) => if hrd = rd then nm :: acc else acc) [] extraHolidays
          in
            if List.null added then evalHolidayNames (inner, rd)
            else dedupStrings (added @ evalHolidayNames (inner, rd))
          end
    | JoinInter (a, b) =>
        dedupStrings (evalHolidayNames (a, rd) @ evalHolidayNames (b, rd))
    | JoinUnion (a, b) =>
        if evalIsBusinessDayExpr (JoinUnion (a, b), rd) then []
        else dedupStrings (evalHolidayNames (a, rd) @ evalHolidayNames (b, rd))

  and evalIsHoliday (expr : rule_expr, rd : int) : bool =
    not (List.null (evalHolidayNames (expr, rd)))

  and evalIsBusinessDayExpr (expr : rule_expr, rd : int) : bool =
    case expr of
      Base (b as {defaultMask, timedRegimes, extraWorkdays, ...}) =>
        if intVecMember (extraWorkdays, rd) then true
        else if isWeekendBase (defaultMask, timedRegimes, rd) then false
        else
          let
            val y = #year (CivilDate.toYmd (CivilDate.fromRataDie rd))
            val hols = evalYearHolidaysBase (b, y)
          in
            List.null (lookupHolVec (hols, rd))
          end
    | AddExtras {inner, extraHolidays, extraWorkdays} =>
        if intVecMember (extraWorkdays, rd) then true
        else if List.exists (fn (hrd, _) => hrd = rd) extraHolidays then false
        else evalIsBusinessDayExpr (inner, rd)
    | JoinInter (a, b) =>
        evalIsBusinessDayExpr (a, rd) andalso evalIsBusinessDayExpr (b, rd)
    | JoinUnion (a, b) =>
        evalIsBusinessDayExpr (a, rd) orelse evalIsBusinessDayExpr (b, rd)

  (* Fast year-granularity evaluator for out-of-window counting & stepping.
     Evaluates all days of Gregorian year `y` into a 365/366-element boolean array. *)
  fun evalYearBizArray (expr : rule_expr, y : int) : int * bool array =
    let
      val yStart = CivilDate.toRataDie (CivilDate.fromYmd {year = y, month = 1, day = 1})
      val yEnd = CivilDate.toRataDie (CivilDate.fromYmd {year = y, month = 12, day = 31})
      val len = yEnd - yStart + 1
      fun fillExpr e =
        case e of
          Base (b as {defaultMask, timedRegimes, extraWorkdays, ...}) =>
            let
              val arr = Array.array (len, false)
              val hols = evalYearHolidaysBase (b, y)
              fun fillWeek i =
                if i >= len then ()
                else
                  let
                    val rd = yStart + i
                  in
                    Array.update (arr, i, not (isWeekendBase (defaultMask, timedRegimes, rd)));
                    fillWeek (i + 1)
                  end
              val () = fillWeek 0
              val () =
                Vector.app (fn (hrd, _) =>
                  if hrd >= yStart andalso hrd <= yEnd then
                    Array.update (arr, hrd - yStart, false)
                  else ()
                ) hols
              val () =
                Vector.app (fn wrd =>
                  if wrd >= yStart andalso wrd <= yEnd then
                    Array.update (arr, wrd - yStart, true)
                  else ()
                ) extraWorkdays
            in
              arr
            end
        | AddExtras {inner, extraHolidays, extraWorkdays} =>
            let
              val arr = fillExpr inner
              val () =
                List.app (fn (hrd, _) =>
                  if hrd >= yStart andalso hrd <= yEnd then
                    Array.update (arr, hrd - yStart, false)
                  else ()
                ) extraHolidays
              val () =
                Vector.app (fn wrd =>
                  if wrd >= yStart andalso wrd <= yEnd then
                    Array.update (arr, wrd - yStart, true)
                  else ()
                ) extraWorkdays
            in
              arr
            end
        | JoinInter (a, b) =>
            let
              val arrA = fillExpr a
              val arrB = fillExpr b
              fun combine i =
                if i >= len then arrA
                else (
                  Array.update (arrA, i, Array.sub (arrA, i) andalso Array.sub (arrB, i));
                  combine (i + 1)
                )
            in
              combine 0
            end
        | JoinUnion (a, b) =>
            let
              val arrA = fillExpr a
              val arrB = fillExpr b
              fun combine i =
                if i >= len then arrA
                else (
                  Array.update (arrA, i, Array.sub (arrA, i) orelse Array.sub (arrB, i));
                  combine (i + 1)
                )
            in
              combine 0
            end
    in
      (yStart, fillExpr expr)
    end

  (* ---- Compilation ---- *)

  fun compile ({name = label, compiledYears = (startYr, endYr), weekends, weekendRegimes, rules} : spec) : t =
    let
      val spanBig = IntInf.+ (IntInf.- (IntInf.fromInt endYr, IntInf.fromInt startYr), oneBig)
      val () =
        if IntInf.< (spanBig, oneBig) then
          bizErr "compile: compiledYears startYear must be <= endYear"
        else if IntInf.> (spanBig, IntInf.fromInt maxCompiledYears) then
          bizErr ("compile: compiledYears span exceeds maxCompiledYears (" ^ Int.toString maxCompiledYears ^ ")")
        else ()
      val baseDate = CivilDate.fromYmd {year = startYr, month = 1, day = 1}
      val endDate = CivilDate.fromYmd {year = endYr, month = 12, day = 31}
      val () = List.app validateRule rules

      (* Normalize weekend regimes: NONE entry overrides spec.weekends as baseline;
         SOME d entries sorted ascending (later list entry wins on identical fromDate). *)
      val baseMask0 = maskFromWeekdays weekends
      fun partitionRegimes ([], defMask, timed, _) = (defMask, timed)
        | partitionRegimes ({fromDate = NONE, weekends = ws} :: rest, _, timed, seq) =
            partitionRegimes (rest, maskFromWeekdays ws, timed, seq + 1)
        | partitionRegimes ({fromDate = SOME d, weekends = ws} :: rest, defMask, timed, seq) =
            partitionRegimes (rest, defMask, (CivilDate.toRataDie d, seq, maskFromWeekdays ws) :: timed, seq + 1)
      val (defaultMask, rawTimed) = partitionRegimes (weekendRegimes, baseMask0, [], 0)
      val sortedTimed =
        mergeSort (fn ((rd1, s1, _), (rd2, s2, _)) =>
          case Int.compare (rd1, rd2) of
            EQUAL => Int.compare (s1, s2)
          | other => other) rawTimed
      fun collapseDupTimed [] = []
        | collapseDupTimed [(rd, _, m)] = [(rd, m)]
        | collapseDupTimed ((rd1, s1, m1) :: (rd2, s2, m2) :: rest) =
            if rd1 = rd2 then collapseDupTimed ((rd2, s2, m2) :: rest)
            else (rd1, m1) :: collapseDupTimed ((rd2, s2, m2) :: rest)
      val timedRegimes = Vector.fromList (collapseDupTimed sortedTimed)

      val extraWorkList =
        List.foldl (fn (r, acc) =>
          case r of
            ExtraWorkingDay {date, ...} => CivilDate.toRataDie date :: acc
          | _ => acc) [] rules
      val extraWorkdays = intVecFromList extraWorkList

      val sandwichRules =
        List.rev (List.foldl (fn (r, acc) =>
          case r of
            CitizensSandwichJp sr => sr :: acc
          | _ => acc) [] rules)

      val baseRd = CivilDate.toRataDie baseDate
      val endRd = CivilDate.toRataDie endDate
      val totalDays = endRd - baseRd + 1
      val wLen = (totalDays + 63) div 64
      val wordArr = Word64Array.array (wLen, 0w0)

      fun setBit idx =
        let
          val w = idx div 64
          val b = idx mod 64
          val cur = Word64Array.sub (wordArr, w)
        in
          Word64Array.update (wordArr, w, Word64.orb (cur, Word64.<< (0w1, Word.fromInt b)))
        end

      fun clearBit idx =
        let
          val w = idx div 64
          val b = idx mod 64
          val cur = Word64Array.sub (wordArr, w)
        in
          Word64Array.update (wordArr, w, Word64.andb (cur, Word64.notb (Word64.<< (0w1, Word.fromInt b))))
        end

      (* Step 1: Mark all non-weekend days in [baseRd, endRd] as 1. *)
      fun markWeekdays idx =
        if idx >= totalDays then ()
        else
          let
            val rd = baseRd + idx
          in
            if not (isWeekendBase (defaultMask, timedRegimes, rd)) then setBit idx else ();
            markWeekdays (idx + 1)
          end
      val () = markWeekdays 0

      (* Step 2: Clear all resolved holiday days in [baseRd, endRd]. *)
      val hols =
        resolveRangeHolidays (defaultMask, timedRegimes, rules, sandwichRules, startYr, endYr, baseRd, endRd)
      val () =
        Vector.app (fn (hrd, _) =>
          if hrd >= baseRd andalso hrd <= endRd then clearBit (hrd - baseRd) else ()
        ) hols

      (* Step 3: Set all ExtraWorkingDay overrides in [baseRd, endRd]. *)
      val () =
        Vector.app (fn wrd =>
          if wrd >= baseRd andalso wrd <= endRd then setBit (wrd - baseRd) else ()
        ) extraWorkdays

      val bits = Word64Array.vector wordArr
      val prefix = buildPrefix bits
      val expr = Base {
        defaultMask = defaultMask,
        timedRegimes = timedRegimes,
        rules = rules,
        extraWorkdays = extraWorkdays,
        sandwichRules = sandwichRules
      }
    in
      Cal {
        label = label,
        baseRd = baseRd,
        totalDays = totalDays,
        bits = bits,
        prefix = prefix,
        expr = expr
      }
    end

  fun name (Cal {label, ...}) = label

  fun updateBitsCopy (bits : Word64Vector.vector, baseRd : int, totalDays : int, rds : int list, setFlag : bool) =
    let
      val wLen = Word64Vector.length bits
      val arr = Word64Array.tabulate (wLen, fn i => Word64Vector.sub (bits, i))
      val () =
        List.app (fn rd =>
          let
            val idx = rd - baseRd
          in
            if idx >= 0 andalso idx < totalDays then
              let
                val w = idx div 64
                val b = idx mod 64
                val bit = Word64.<< (0w1, Word.fromInt b)
                val cur = Word64Array.sub (arr, w)
                val next = if setFlag then Word64.orb (cur, bit) else Word64.andb (cur, Word64.notb bit)
              in
                Word64Array.update (arr, w, next)
              end
            else ()
          end
        ) rds
      val bits' = Word64Array.vector arr
    in
      (bits', buildPrefix bits')
    end

  fun withExtraHolidays (Cal {label, baseRd, totalDays, bits, prefix = _, expr}, hs) =
    let
      val pairs = List.map (fn (d, nm) => (CivilDate.toRataDie d, nm)) hs
      val rds = List.map #1 pairs
      val (bits', prefix') = updateBitsCopy (bits, baseRd, totalDays, rds, false)
    in
      Cal {
        label = label,
        baseRd = baseRd,
        totalDays = totalDays,
        bits = bits',
        prefix = prefix',
        expr = AddExtras {inner = expr, extraHolidays = pairs, extraWorkdays = Vector.fromList []}
      }
    end

  fun withExtraWorkingDays (Cal {label, baseRd, totalDays, bits, prefix = _, expr}, ws) =
    let
      val rds = List.map (fn (d, _) => CivilDate.toRataDie d) ws
      val (bits', prefix') = updateBitsCopy (bits, baseRd, totalDays, rds, true)
    in
      Cal {
        label = label,
        baseRd = baseRd,
        totalDays = totalDays,
        bits = bits',
        prefix = prefix',
        expr = AddExtras {inner = expr, extraHolidays = [], extraWorkdays = intVecFromList rds}
      }
    end

  fun bitAt (bits : Word64Vector.vector, idx : int) : bool =
    let
      val w = idx div 64
      val b = idx mod 64
    in
      Word64.andb (Word64.>> (Word64Vector.sub (bits, w), Word.fromInt b), 0w1) <> 0w0
    end

  fun joinCombine (isInter : bool, label : string, Cal a, Cal b) : t =
    let
      val aEnd = #baseRd a + #totalDays a
      val bEnd = #baseRd b + #totalDays b
      val ovStart = Int.max (#baseRd a, #baseRd b)
      val ovEnd = Int.min (aEnd, bEnd)
      val ovDays = Int.max (0, ovEnd - ovStart)
      val (bits', prefix') =
        if ovDays = 0 then
          (Word64Vector.fromList [], Vector.fromList [0])
        else if #baseRd a = #baseRd b andalso #totalDays a = #totalDays b then
          let
            val wLen = Word64Vector.length (#bits a)
            val combined =
              Word64Vector.tabulate (wLen, fn i =>
                let
                  val wa = Word64Vector.sub (#bits a, i)
                  val wb = Word64Vector.sub (#bits b, i)
                in
                  if isInter then Word64.andb (wa, wb) else Word64.orb (wa, wb)
                end)
          in
            (combined, buildPrefix combined)
          end
        else
          let
            val wLen = (ovDays + 63) div 64
            val arr = Word64Array.array (wLen, 0w0)
            fun fill i =
              if i >= ovDays then ()
              else
                let
                  val rd = ovStart + i
                  val ba = bitAt (#bits a, rd - #baseRd a)
                  val bb = bitAt (#bits b, rd - #baseRd b)
                  val res = if isInter then ba andalso bb else ba orelse bb
                in
                  if res then
                    let
                      val w = i div 64
                      val bit = Word64.<< (0w1, Word.fromInt (i mod 64))
                    in
                      Word64Array.update (arr, w, Word64.orb (Word64Array.sub (arr, w), bit))
                    end
                  else ();
                  fill (i + 1)
                end
            val () = fill 0
            val vec = Word64Array.vector arr
          in
            (vec, buildPrefix vec)
          end
      val expr' = if isInter then JoinInter (#expr a, #expr b) else JoinUnion (#expr a, #expr b)
    in
      Cal {
        label = label,
        baseRd = ovStart,
        totalDays = ovDays,
        bits = bits',
        prefix = prefix',
        expr = expr'
      }
    end

  fun joinIntersection (label, a, b) = joinCombine (true, label, a, b)
  fun joinUnion (label, a, b) = joinCombine (false, label, a, b)

  (* ---- O(1) Lookup, O(1) Popcount Rank, and O(log W) Addition ---- *)

  fun isBusinessDayRd (Cal {baseRd, totalDays, bits, expr, ...}, rd : int) : bool =
    let
      val idx = rd - baseRd
    in
      if idx >= 0 andalso idx < totalDays then bitAt (bits, idx)
      else evalIsBusinessDayExpr (expr, rd)
    end

  fun isBusinessDay (cal, d) = isBusinessDayRd (cal, CivilDate.toRataDie d)

  fun isWeekend (Cal {expr, ...}, d) = evalIsWeekend (expr, CivilDate.toRataDie d)

  fun isHoliday (Cal {expr, ...}, d) = evalIsHoliday (expr, CivilDate.toRataDie d)

  fun holidayNames (Cal {expr, ...}, d) = evalHolidayNames (expr, CivilDate.toRataDie d)

  (* O(1) business-day rank in [baseRd, rd) for baseRd <= rd <= baseRd + totalDays. *)
  fun rankInWindow (baseRd : int, totalDays : int, bits : Word64Vector.vector, prefix : int vector, rd : int) : int =
    if rd = baseRd + totalDays then
      Vector.sub (prefix, Word64Vector.length bits)
    else
      let
        val idx = rd - baseRd
        val w = idx div 64
        val b = idx mod 64
        val mask = Word64.- (Word64.<< (0w1, Word.fromInt b), 0w1)
      in
        Vector.sub (prefix, w) + popcount64 (Word64.andb (Word64Vector.sub (bits, w), mask))
      end

  (* O(log W) select of 0-based `target`-th business day in compiled window. *)
  fun selectInWindow (baseRd : int, bits : Word64Vector.vector, prefix : int vector, target : int) : int =
    let
      val wLen = Word64Vector.length bits
      val w = BinarySearch.partitionPoint (fn i => Vector.sub (prefix, i + 1) <= target) (0, wLen - 1)
      val rem = target - Vector.sub (prefix, w)
      val bitPos = selectBit64 (Word64Vector.sub (bits, w), rem)
    in
      baseRd + w * 64 + bitPos
    end

  fun pureWeeklyMaskOpt (expr : rule_expr) : Word.word option =
    case expr of
      Base {defaultMask, timedRegimes, rules, extraWorkdays, sandwichRules} =>
        if Vector.length timedRegimes = 0
           andalso List.null rules
           andalso Vector.length extraWorkdays = 0
           andalso List.null sandwichRules then
          SOME defaultMask
        else
          NONE
    | AddExtras {inner, extraHolidays, extraWorkdays} =>
        if List.null extraHolidays andalso Vector.length extraWorkdays = 0 then
          pureWeeklyMaskOpt inner
        else
          NONE
    | JoinInter (a, b) =>
        (case (pureWeeklyMaskOpt a, pureWeeklyMaskOpt b) of
           (SOME ma, SOME mb) => SOME (Word.orb (ma, mb))
         | _ => NONE)
    | JoinUnion (a, b) =>
        (case (pureWeeklyMaskOpt a, pureWeeklyMaskOpt b) of
           (SOME ma, SOME mb) => SOME (Word.andb (ma, mb))
         | _ => NONE)

  fun openDaysPerWeek (mask : Word.word) : int =
    let
      fun go (i, acc) =
        if i >= 7 then acc
        else
          let
            val openBit = Word.andb (mask, Word.<< (0w1, Word.fromInt i)) = 0w0
          in
            go (i + 1, if openBit then acc + 1 else acc)
          end
    in
      go (0, 0)
    end

  (* O(1) closed-form count of open days in half-open [rdStart, rdEnd) for pure weekly masks. *)
  fun countPureWeekly (mask : Word.word, rdStart : int, rdEnd : int) : int =
    if rdStart >= rdEnd then 0
    else
      let
        val total = rdEnd - rdStart
        val fullWeeks = total div 7
        val remDays = total mod 7
        fun countTail (j, acc) =
          if j >= remDays then acc
          else countTail (j + 1, if isWeekendMask (mask, rdStart + j) then acc else acc + 1)
      in
        fullWeeks * openDaysPerWeek mask + countTail (0, 0)
      end

  (* O(1) closed-form forward step for pure weekly masks (rem >= 1). *)
  fun stepForwardPureWeekly (mask : Word.word, startRd : int, rem : int) : int =
    let
      val openW = openDaysPerWeek mask
    in
      if openW = 0 then
        bizErr "addBusinessDays: calendar has no business days in search window"
      else
        let
          val fullWeeks = (rem - 1) div openW
          val left0 = ((rem - 1) mod openW) + 1
          val baseBig = IntInf.+ (IntInf.fromInt startRd, IntInf.* (IntInf.fromInt fullWeeks, IntInf.fromInt 7))
        in
          if IntInf.> (baseBig, IntInf.fromInt maxRd) then
            bizErr "addBusinessDays: date exceeded maxDate"
          else
            let
              fun scan (rd, left) =
                if rd > maxRd then bizErr "addBusinessDays: date exceeded maxDate"
                else if not (isWeekendMask (mask, rd)) then
                  if left = 1 then rd else scan (rd + 1, left - 1)
                else
                  scan (rd + 1, left)
            in
              scan (IntInf.toInt baseBig, left0)
            end
        end
    end

  (* O(1) closed-form backward step for pure weekly masks (rem >= 1). *)
  fun stepBackwardPureWeekly (mask : Word.word, startRd : int, rem : int) : int =
    let
      val openW = openDaysPerWeek mask
    in
      if openW = 0 then
        bizErr "addBusinessDays: calendar has no business days in search window"
      else
        let
          val fullWeeks = (rem - 1) div openW
          val left0 = ((rem - 1) mod openW) + 1
          val baseBig = IntInf.- (IntInf.fromInt startRd, IntInf.* (IntInf.fromInt fullWeeks, IntInf.fromInt 7))
        in
          if IntInf.< (baseBig, IntInf.fromInt minRd) then
            bizErr "addBusinessDays: date preceded minDate"
          else
            let
              fun scan (rd, left) =
                if rd < minRd then bizErr "addBusinessDays: date preceded minDate"
                else if not (isWeekendMask (mask, rd)) then
                  if left = 1 then rd else scan (rd - 1, left - 1)
                else
                  scan (rd - 1, left)
            in
              scan (IntInf.toInt baseBig, left0)
            end
        end
    end

  (* Count business days in half-open [rdStart, rdEnd) outside the compiled window
     using O(1) weekly arithmetic for rule-free calendars and year-granularity arrays otherwise. *)
  fun countOutOfWindow (expr : rule_expr, rdStart : int, rdEnd : int) : int =
    if rdStart >= rdEnd then 0
    else
      case pureWeeklyMaskOpt expr of
        SOME mask => countPureWeekly (mask, rdStart, rdEnd)
      | NONE =>
          let
            val y1 = #year (CivilDate.toYmd (CivilDate.fromRataDie rdStart))
            val y2 = #year (CivilDate.toYmd (CivilDate.fromRataDie (rdEnd - 1)))
            fun loopYear (y, acc) =
              if y > y2 then acc
              else
                let
                  val (yStart, arr) = evalYearBizArray (expr, y)
                  val len = Array.length arr
                  val lo = Int.max (0, rdStart - yStart)
                  val hi = Int.min (len, rdEnd - yStart)
                  fun countSlice (i, c) =
                    if i >= hi then c
                    else countSlice (i + 1, if Array.sub (arr, i) then c + 1 else c)
                in
                  loopYear (y + 1, countSlice (lo, acc))
                end
          in
            loopYear (y1, 0)
          end

  fun businessDaysBetweenRd (Cal {baseRd, totalDays, bits, prefix, expr, ...}, rd1 : int, rd2 : int) : int =
    if rd1 = rd2 then 0
    else if rd1 > rd2 then ~(businessDaysBetweenRd (Cal {label = "", baseRd = baseRd, totalDays = totalDays, bits = bits, prefix = prefix, expr = expr}, rd2, rd1))
    else
      case pureWeeklyMaskOpt expr of
        SOME mask => countPureWeekly (mask, rd1, rd2)
      | NONE =>
          let
            val winEnd = baseRd + totalDays
          in
            if totalDays > 0 andalso rd1 >= baseRd andalso rd2 <= winEnd then
              (* Fast O(1) path: entirely inside compiled window. *)
              rankInWindow (baseRd, totalDays, bits, prefix, rd2)
              - rankInWindow (baseRd, totalDays, bits, prefix, rd1)
            else if totalDays = 0 orelse rd2 <= baseRd orelse rd1 >= winEnd then
              countOutOfWindow (expr, rd1, rd2)
            else
              let
                val pre = if rd1 < baseRd then countOutOfWindow (expr, rd1, baseRd) else 0
                val ovLo = Int.max (rd1, baseRd)
                val ovHi = Int.min (rd2, winEnd)
                val mid =
                  rankInWindow (baseRd, totalDays, bits, prefix, ovHi)
                  - rankInWindow (baseRd, totalDays, bits, prefix, ovLo)
                val post = if rd2 > winEnd then countOutOfWindow (expr, winEnd, rd2) else 0
              in
                pre + mid + post
              end
          end

  fun businessDaysBetween (cal, d1, d2) =
    businessDaysBetweenRd (cal, CivilDate.toRataDie d1, CivilDate.toRataDie d2)

  (* Step forward `rem` (> 0) business days starting at `startRd` (inclusive),
     using O(1) weekly arithmetic for rule-free calendars and year-granularity arrays otherwise. *)
  fun stepForwardOut (expr : rule_expr, startRd : int, rem : int) : int =
    case pureWeeklyMaskOpt expr of
      SOME mask => stepForwardPureWeekly (mask, startRd, rem)
    | NONE =>
        let
          fun loopYear (rdCur, left, dryDays) =
            if rdCur > maxRd then bizErr "addBusinessDays: date exceeded maxDate"
            else if dryDays > maxDegenerateGap then
              bizErr "addBusinessDays: calendar has no business days in search window"
            else
              let
                val y = #year (CivilDate.toYmd (CivilDate.fromRataDie rdCur))
                val (yStart, arr) = evalYearBizArray (expr, y)
                val len = Array.length arr
                val startIdx = rdCur - yStart
                fun scan (i, l, dry) =
                  if i >= len then loopYear (yStart + len, l, dry)
                  else if Array.sub (arr, i) then
                    if l = 1 then yStart + i
                    else scan (i + 1, l - 1, 0)
                  else if dry + 1 > maxDegenerateGap then
                    bizErr "addBusinessDays: calendar has no business days in search window"
                  else
                    scan (i + 1, l, dry + 1)
              in
                scan (startIdx, left, dryDays)
              end
        in
          loopYear (startRd, rem, 0)
        end

  (* Step backward `rem` (> 0) business days starting at `startRd` (inclusive). *)
  fun stepBackwardOut (expr : rule_expr, startRd : int, rem : int) : int =
    case pureWeeklyMaskOpt expr of
      SOME mask => stepBackwardPureWeekly (mask, startRd, rem)
    | NONE =>
        let
          fun loopYear (rdCur, left, dryDays) =
            if rdCur < minRd then bizErr "addBusinessDays: date preceded minDate"
            else if dryDays > maxDegenerateGap then
              bizErr "addBusinessDays: calendar has no business days in search window"
            else
              let
                val y = #year (CivilDate.toYmd (CivilDate.fromRataDie rdCur))
                val (yStart, arr) = evalYearBizArray (expr, y)
                val startIdx = rdCur - yStart
                fun scan (i, l, dry) =
                  if i < 0 then loopYear (yStart - 1, l, dry)
                  else if Array.sub (arr, i) then
                    if l = 1 then yStart + i
                    else scan (i - 1, l - 1, 0)
                  else if dry + 1 > maxDegenerateGap then
                    bizErr "addBusinessDays: calendar has no business days in search window"
                  else
                    scan (i - 1, l, dry + 1)
              in
                scan (startIdx, left, dryDays)
              end
        in
          loopYear (startRd, rem, 0)
        end

  fun addBusinessDaysForward (cal as Cal {baseRd, totalDays, bits, prefix, expr, ...}, startRd : int, k : int) : int =
    let
      val winEnd = baseRd + totalDays
      val winTotal = Vector.sub (prefix, Word64Vector.length bits)
    in
      if startRd > maxRd then bizErr "addBusinessDays: date exceeded maxDate"
      else
        case pureWeeklyMaskOpt expr of
          SOME mask => stepForwardPureWeekly (mask, startRd, k)
        | NONE =>
            if totalDays > 0 andalso startRd >= baseRd andalso startRd < winEnd then
              let
                val rStart = rankInWindow (baseRd, totalDays, bits, prefix, startRd)
                val targetBig = IntInf.+ (IntInf.fromInt rStart, IntInf.- (IntInf.fromInt k, oneBig))
              in
                if IntInf.< (targetBig, IntInf.fromInt winTotal) then
                  selectInWindow (baseRd, bits, prefix, IntInf.toInt targetBig)
                else
                  let
                    val remBig = IntInf.+ (IntInf.- (targetBig, IntInf.fromInt winTotal), oneBig)
                    val rem = IntInf.toInt remBig handle Overflow => bizErr "addBusinessDays: step overflow"
                  in
                    stepForwardOut (expr, winEnd, rem)
                  end
              end
            else if totalDays > 0 andalso startRd < baseRd then
              let
                (* Check whether target lands before baseRd or enters the compiled window. *)
                fun loopBefore (rdCur, left, dryDays) =
                  if rdCur >= baseRd then addBusinessDaysForward (cal, baseRd, left)
                  else if dryDays > maxDegenerateGap then
                    bizErr "addBusinessDays: calendar has no business days in search window"
                  else
                    let
                      val y = #year (CivilDate.toYmd (CivilDate.fromRataDie rdCur))
                      val (yStart, arr) = evalYearBizArray (expr, y)
                      val len = Array.length arr
                      val stopIdx = Int.min (len, baseRd - yStart)
                      fun scan (i, l, dry) =
                        if i >= stopIdx then loopBefore (yStart + stopIdx, l, dry)
                        else if Array.sub (arr, i) then
                          if l = 1 then yStart + i
                          else scan (i + 1, l - 1, 0)
                        else if dry + 1 > maxDegenerateGap then
                          bizErr "addBusinessDays: calendar has no business days in search window"
                        else scan (i + 1, l, dry + 1)
                    in
                      scan (rdCur - yStart, left, dryDays)
                    end
              in
                loopBefore (startRd, k, 0)
              end
            else
              stepForwardOut (expr, startRd, k)
    end

  fun addBusinessDaysBackward (cal as Cal {baseRd, totalDays, bits, prefix, expr, ...}, startRd : int, k : int) : int =
    let
      val winEnd = baseRd + totalDays
    in
      if startRd < minRd then bizErr "addBusinessDays: date preceded minDate"
      else
        case pureWeeklyMaskOpt expr of
          SOME mask => stepBackwardPureWeekly (mask, startRd, k)
        | NONE =>
            if totalDays > 0 andalso startRd >= baseRd andalso startRd < winEnd then
              let
                (* Number of business days in [baseRd, startRd + 1). *)
                val rIncl = rankInWindow (baseRd, totalDays, bits, prefix, startRd + 1)
                val targetBig = IntInf.- (IntInf.fromInt rIncl, IntInf.fromInt k)
              in
                if IntInf.>= (targetBig, zeroBig) then
                  selectInWindow (baseRd, bits, prefix, IntInf.toInt targetBig)
                else
                  let
                    val remBig = IntInf.~ targetBig
                    val rem = IntInf.toInt remBig handle Overflow => bizErr "addBusinessDays: step overflow"
                  in
                    stepBackwardOut (expr, baseRd - 1, rem)
                  end
              end
            else if totalDays > 0 andalso startRd >= winEnd then
              let
                fun loopAfter (rdCur, left, dryDays) =
                  if rdCur < winEnd then addBusinessDaysBackward (cal, winEnd - 1, left)
                  else if dryDays > maxDegenerateGap then
                    bizErr "addBusinessDays: calendar has no business days in search window"
                  else
                    let
                      val y = #year (CivilDate.toYmd (CivilDate.fromRataDie rdCur))
                      val (yStart, arr) = evalYearBizArray (expr, y)
                      val stopIdx = Int.max (0, winEnd - yStart)
                      fun scan (i, l, dry) =
                        if i < stopIdx then loopAfter (yStart + stopIdx - 1, l, dry)
                        else if Array.sub (arr, i) then
                          if l = 1 then yStart + i
                          else scan (i - 1, l - 1, 0)
                        else if dry + 1 > maxDegenerateGap then
                          bizErr "addBusinessDays: calendar has no business days in search window"
                        else scan (i - 1, l, dry + 1)
                    in
                      scan (rdCur - yStart, left, dryDays)
                    end
              in
                loopAfter (startRd, k, 0)
              end
            else
              stepBackwardOut (expr, startRd, k)
    end

  fun addBusinessDays (cal, d, n) =
    if n = 0 then d
    else if n > 0 then
      let
        val rd = CivilDate.toRataDie d
      in
        if rd >= maxRd then bizErr "addBusinessDays: date exceeded maxDate"
        else CivilDate.fromRataDie (addBusinessDaysForward (cal, rd + 1, n))
      end
    else
      let
        val rd = CivilDate.toRataDie d
        val k =
          Int.~ n handle Overflow => bizErr "addBusinessDays: step overflow"
      in
        if rd <= minRd then bizErr "addBusinessDays: date preceded minDate"
        else CivilDate.fromRataDie (addBusinessDaysBackward (cal, rd - 1, k))
      end

  fun nextBusinessDay (cal, d) = addBusinessDays (cal, d, 1)

  fun prevBusinessDay (cal, d) = addBusinessDays (cal, d, ~1)

  fun adjust (roll : roll_convention) (cal : t, d : CivilDate.t) : CivilDate.t =
    case roll of
      Unadjusted => d
    | Following =>
        if isBusinessDay (cal, d) then d else nextBusinessDay (cal, d)
    | Preceding =>
        if isBusinessDay (cal, d) then d else prevBusinessDay (cal, d)
    | ModifiedFollowing =>
        if isBusinessDay (cal, d) then d
        else
          let
            val f = nextBusinessDay (cal, d)
          in
            if #month (CivilDate.toYmd f) = #month (CivilDate.toYmd d) then f
            else prevBusinessDay (cal, d)
          end
    | ModifiedPreceding =>
        if isBusinessDay (cal, d) then d
        else
          let
            val p = prevBusinessDay (cal, d)
          in
            if #month (CivilDate.toYmd p) = #month (CivilDate.toYmd d) then p
            else nextBusinessDay (cal, d)
          end
    | EndOfMonthModifiedFollowing =>
        adjust ModifiedFollowing (cal, d)

  fun businessDaysInRange {calendar as Cal {baseRd, totalDays, bits, prefix, expr, ...}, range, maxDays} =
    if maxDays < 0 then
      bizErr "businessDaysInRange: maxDays must be non-negative"
    else
      case DateRange.bounds range of
        NONE => []
      | SOME {first, last} =>
          let
            val rd1 = CivilDate.toRataDie first
            val rd2 = CivilDate.toRataDie last
            val winEnd = baseRd + totalDays
            val inWindow = totalDays > 0 andalso rd1 >= baseRd andalso rd2 < winEnd
          in
            if inWindow then
              let
                val total =
                  rankInWindow (baseRd, totalDays, bits, prefix, rd2 + 1)
                  - rankInWindow (baseRd, totalDays, bits, prefix, rd1)
              in
                if total > maxDays then
                  bizErr "businessDaysInRange: business day count exceeds maxDays"
                else
                  let
                    fun collect (curRd, acc) =
                      let
                        val acc' =
                          if bitAt (bits, curRd - baseRd) then CivilDate.fromRataDie curRd :: acc
                          else acc
                      in
                        if curRd >= rd2 then List.rev acc'
                        else collect (curRd + 1, acc')
                      end
                  in
                    collect (rd1, [])
                  end
              end
            else
              let
                val y1 = #year (CivilDate.toYmd first)
                val y2 = #year (CivilDate.toYmd last)
                fun loopYear (y, count, acc) =
                  if y > y2 then List.rev acc
                  else
                    let
                      val (yStart, arr) = evalYearBizArray (expr, y)
                      val len = Array.length arr
                      val lo = Int.max (0, rd1 - yStart)
                      val hi = Int.min (len - 1, rd2 - yStart)
                      fun scan (i, c, a) =
                        if i > hi then loopYear (y + 1, c, a)
                        else if Array.sub (arr, i) then
                          if c >= maxDays then
                            bizErr "businessDaysInRange: business day count exceeds maxDays"
                          else
                            scan (i + 1, c + 1, CivilDate.fromRataDie (yStart + i) :: a)
                        else
                          scan (i + 1, c, a)
                    in
                      scan (lo, count, acc)
                    end
              in
                loopYear (y1, 0, [])
              end
          end

  (* ---- IMM Dates, Tenors & Coupon Schedules ---- *)

  fun immDate (year : int, quarter : int) : CivilDate.t =
    if quarter < 1 orelse quarter > 4 then
      bizErr ("immDate: quarter must be in 1..4, got " ^ Int.toString quarter)
    else
      CivilDate.nthWeekdayOfMonth {
        year = year,
        month = quarter * 3,
        weekday = CivilDate.Wed,
        nth = 3
      }

  fun immShiftQuarter (year : int, quarter : int, deltaQ : int) : CivilDate.t =
    let
      val q0 = IntInf.+ (IntInf.* (IntInf.fromInt year, IntInf.fromInt 4), IntInf.fromInt (quarter - 1))
      val q1 = IntInf.+ (q0, IntInf.fromInt deltaQ)
      val (yBig, remBig) = IntInf.divMod (q1, IntInf.fromInt 4)
      val y = IntInf.toInt yBig handle Overflow => bizErr "immDate: year overflow"
      val q = IntInf.toInt remBig + 1
    in
      immDate (y, q)
    end

  fun nextImmDate (d : CivilDate.t) : CivilDate.t =
    let
      val {year, month, ...} = CivilDate.toYmd d
      val q0 = (month - 1) div 3 + 1
      val cand = immDate (year, q0)
    in
      if CivilDate.compare (cand, d) = GREATER then cand
      else immShiftQuarter (year, q0, 1)
    end

  fun prevImmDate (d : CivilDate.t) : CivilDate.t =
    let
      val {year, month, ...} = CivilDate.toYmd d
      val q0 = (month - 1) div 3 + 1
      val cand = immDate (year, q0)
    in
      if CivilDate.compare (cand, d) = LESS then cand
      else immShiftQuarter (year, q0, ~1)
    end

  fun immAdvance (d : CivilDate.t, n : int) : CivilDate.t =
    if n = 0 then d
    else if n > 0 then
      let
        val first = nextImmDate d
        val {year, month, ...} = CivilDate.toYmd first
      in
        immShiftQuarter (year, month div 3, n - 1)
      end
    else
      let
        val first = prevImmDate d
        val {year, month, ...} = CivilDate.toYmd first
        val back = Int.~ n handle Overflow => bizErr "advanceTenor: IMM shift overflow"
      in
        immShiftQuarter (year, month div 3, ~(back - 1))
      end

  fun advanceTenor (cal : t, roll : roll_convention) (d : CivilDate.t, ten : tenor) : CivilDate.t =
    let
      val monthMode =
        case roll of
          EndOfMonthModifiedFollowing => CivilDate.PreserveEndOfMonth
        | _ => CivilDate.ConstrainEndOfMonth
      val unadj =
        case ten of
          Spot n => addBusinessDays (cal, d, n)
        | TenorDays n => CivilDate.addDays (d, n)
        | TenorWeeks n =>
            CivilDate.addPeriod monthMode (d, {years = 0, months = 0, weeks = n, days = 0})
        | TenorMonths n =>
            CivilDate.addPeriod monthMode (d, {years = 0, months = n, weeks = 0, days = 0})
        | TenorYears n =>
            CivilDate.addPeriod monthMode (d, {years = n, months = 0, weeks = 0, days = 0})
        | ImmQuarterly n => immAdvance (d, n)
    in
      adjust roll (cal, unadj)
    end

  fun tenorStepAmount (ten : tenor) : int =
    case ten of
      Spot n => n
    | TenorDays n => n
    | TenorWeeks n => n
    | TenorMonths n => n
    | TenorYears n => n
    | ImmQuarterly n => n

  fun generateSchedule ({effective, termination, tenor, calendar, roll, stub, endOfMonth, maxPeriods} : schedule_spec) : CivilDate.t list =
    let
      val () =
        if maxPeriods < 1 then
          bizErr "generateSchedule: maxPeriods must be >= 1"
        else if CivilDate.compare (effective, termination) <> LESS then
          bizErr "generateSchedule: effective date must be strictly before termination date"
        else if tenorStepAmount tenor <= 0 then
          bizErr "generateSchedule: tenor must be strictly positive"
        else ()

      val useEom = endOfMonth orelse (roll = EndOfMonthModifiedFollowing)
      fun monthModeFor anchor =
        if useEom andalso CivilDate.isEndOfMonth anchor then CivilDate.PreserveEndOfMonth
        else CivilDate.ConstrainEndOfMonth

      fun stepFromOpt (anchor : CivilDate.t, k : int) : CivilDate.t option =
        let
          val mode = monthModeFor anchor
          fun mulIntOpt (a, b) =
            SOME (IntInf.toInt (IntInf.* (IntInf.fromInt a, IntInf.fromInt b)))
            handle Overflow => NONE
        in
          case tenor of
            Spot n =>
              (case mulIntOpt (k, n) of
                 NONE => NONE
               | SOME delta =>
                   SOME (addBusinessDays (calendar, anchor, delta))
                   handle CivilDate.CalendarError msg =>
                     if String.isSubstring "preceded minDate" msg
                        orelse String.isSubstring "exceeded maxDate" msg then
                       NONE
                     else
                       raise CivilDate.CalendarError msg)
          | TenorDays n =>
              (case mulIntOpt (k, n) of
                 NONE => NONE
               | SOME delta =>
                   SOME (CivilDate.addDays (anchor, delta))
                   handle CivilDate.CalendarError _ => NONE)
          | TenorWeeks n =>
              (case mulIntOpt (k, n) of
                 NONE => NONE
               | SOME delta =>
                   SOME (CivilDate.addPeriod mode (anchor, {years = 0, months = 0, weeks = delta, days = 0}))
                   handle CivilDate.CalendarError _ => NONE)
          | TenorMonths n =>
              (case mulIntOpt (k, n) of
                 NONE => NONE
               | SOME delta =>
                   SOME (CivilDate.addPeriod mode (anchor, {years = 0, months = delta, weeks = 0, days = 0}))
                   handle CivilDate.CalendarError _ => NONE)
          | TenorYears n =>
              (case mulIntOpt (k, n) of
                 NONE => NONE
               | SOME delta =>
                   SOME (CivilDate.addPeriod mode (anchor, {years = delta, months = 0, weeks = 0, days = 0}))
                   handle CivilDate.CalendarError _ => NONE)
          | ImmQuarterly n =>
              (case mulIntOpt (k, n) of
                 NONE => NONE
               | SOME delta =>
                   SOME (immAdvance (anchor, delta))
                   handle CivilDate.CalendarError _ => NONE)
        end

      val unadjusted =
        case stub of
          ShortFront =>
            let
              fun buildBack (k, acc) =
                if k > maxPeriods + 2 then
                  bizErr "generateSchedule: period count exceeds maxPeriods"
                else
                  case stepFromOpt (termination, ~k) of
                    NONE => effective :: acc
                  | SOME d =>
                      (case CivilDate.compare (d, effective) of
                         GREATER => buildBack (k + 1, d :: acc)
                       | EQUAL => effective :: acc
                       | LESS => effective :: acc)
            in
              buildBack (1, [termination])
            end
        | LongFront =>
            let
              fun buildBack (k, acc) =
                if k > maxPeriods + 2 then
                  bizErr "generateSchedule: period count exceeds maxPeriods"
                else
                  case stepFromOpt (termination, ~k) of
                    NONE =>
                      (case acc of
                         _ :: (rest as _ :: _) => effective :: rest
                       | _ => effective :: acc)
                  | SOME d =>
                      (case CivilDate.compare (d, effective) of
                         GREATER => buildBack (k + 1, d :: acc)
                       | EQUAL => effective :: acc
                       | LESS =>
                           (case acc of
                              _ :: (rest as _ :: _) => effective :: rest
                            | _ => effective :: acc))
            in
              buildBack (1, [termination])
            end
        | ShortBack =>
            let
              fun buildFwd (k, acc) =
                if k > maxPeriods + 2 then
                  bizErr "generateSchedule: period count exceeds maxPeriods"
                else
                  case stepFromOpt (effective, k) of
                    NONE => List.rev (termination :: acc)
                  | SOME d =>
                      (case CivilDate.compare (d, termination) of
                         LESS => buildFwd (k + 1, d :: acc)
                       | EQUAL => List.rev (termination :: acc)
                       | GREATER => List.rev (termination :: acc))
            in
              buildFwd (1, [effective])
            end
        | LongBack =>
            let
              fun buildFwd (k, acc) =
                if k > maxPeriods + 2 then
                  bizErr "generateSchedule: period count exceeds maxPeriods"
                else
                  case stepFromOpt (effective, k) of
                    NONE =>
                      (case acc of
                         _ :: (rest as _ :: _) => List.rev (termination :: rest)
                       | _ => List.rev (termination :: acc))
                  | SOME d =>
                      (case CivilDate.compare (d, termination) of
                         LESS => buildFwd (k + 1, d :: acc)
                       | EQUAL => List.rev (termination :: acc)
                       | GREATER =>
                           (case acc of
                              _ :: (rest as _ :: _) => List.rev (termination :: rest)
                            | _ => List.rev (termination :: acc)))
            in
              buildFwd (1, [effective])
            end

      val periods = List.length unadjusted - 1
    in
      if periods > maxPeriods then
        bizErr "generateSchedule: period count exceeds maxPeriods"
      else
        List.map (fn d => adjust roll (calendar, d)) unadjusted
    end

  (* ---- Exact ISDA / ICMA Day-Count Fractions ---- *)

  fun makeRational (n : IntInf.int, d : IntInf.int) : Rational.t =
    Rational.make (n, d)
    handle Rational.DivByZero => bizErr "yearFractionRational: zero denominator"

  fun diffDaysBig (d1 : CivilDate.t, d2 : CivilDate.t) : IntInf.int =
    IntInf.- (IntInf.fromInt (CivilDate.toRataDie d2), IntInf.fromInt (CivilDate.toRataDie d1))

  fun isLastDayOfFeb (y : int, m : int, day : int) : bool =
    m = 2 andalso day = CivilDate.daysInMonth (y, 2)

  fun thirty360Formula (y1, m1, d1, y2, m2, d2) =
    let
      val dy = IntInf.- (IntInf.fromInt y2, IntInf.fromInt y1)
      val dm = IntInf.- (IntInf.fromInt m2, IntInf.fromInt m1)
      val dd = IntInf.- (IntInf.fromInt d2, IntInf.fromInt d1)
      val num = IntInf.+ (IntInf.* (threeSixtyBig, dy), IntInf.+ (IntInf.* (thirtyBig, dm), dd))
    in
      makeRational (num, threeSixtyBig)
    end

  fun yearFractionOrdered (dc : day_count) (d1 : CivilDate.t, d2 : CivilDate.t) : Rational.t =
    case dc of
      Act360 =>
        makeRational (diffDaysBig (d1, d2), threeSixtyBig)
    | Act365Fixed =>
        makeRational (diffDaysBig (d1, d2), threeSixtyFiveBig)
    | ActActIsda =>
        let
          val {year = y1, dayOfYear = doy1} = CivilDate.toOrdinal d1
          val {year = y2, dayOfYear = doy2} = CivilDate.toOrdinal d2
          val len1 = IntInf.fromInt (CivilDate.daysInYear y1)
        in
          if y1 = y2 then
            makeRational (diffDaysBig (d1, d2), len1)
          else
            let
              val len2 = IntInf.fromInt (CivilDate.daysInYear y2)
              val days1 = IntInf.fromInt (CivilDate.daysInYear y1 - doy1 + 1)
              val days2 = IntInf.fromInt (doy2 - 1)
              val fullYears = IntInf.- (IntInf.- (IntInf.fromInt y2, IntInf.fromInt y1), oneBig)
              (* Exact sum: days1/len1 + fullYears + days2/len2 *)
              val den = IntInf.* (len1, len2)
              val num =
                IntInf.+ (
                  IntInf.* (days1, len2),
                  IntInf.+ (IntInf.* (fullYears, den), IntInf.* (days2, len1)))
            in
              makeRational (num, den)
            end
        end
    | ActActIcma {frequency, refStart, refEnd} =>
        if frequency <= 0 then
          bizErr "yearFractionRational: ActActIcma frequency must be positive"
        else if CivilDate.compare (refStart, refEnd) <> LESS then
          bizErr "yearFractionRational: ActActIcma refStart must be strictly before refEnd"
        else
          let
            val refDays = diffDaysBig (refStart, refEnd)
            val den = IntInf.* (IntInf.fromInt frequency, refDays)
          in
            makeRational (diffDaysBig (d1, d2), den)
          end
    | Thirty360Us =>
        let
          val {year = y1, month = m1, day = day1} = CivilDate.toYmd d1
          val {year = y2, month = m2, day = day2} = CivilDate.toYmd d2
          val eomFeb1 = isLastDayOfFeb (y1, m1, day1)
          val eomFeb2 = isLastDayOfFeb (y2, m2, day2)
          val d2a = if eomFeb1 andalso eomFeb2 then 30 else day2
          val d1a = if eomFeb1 then 30 else day1
          val d2b = if d2a = 31 andalso (d1a = 30 orelse d1a = 31) then 30 else d2a
          val d1b = if d1a = 31 then 30 else d1a
        in
          thirty360Formula (y1, m1, d1b, y2, m2, d2b)
        end
    | ThirtyE360Eurobond =>
        let
          val {year = y1, month = m1, day = day1} = CivilDate.toYmd d1
          val {year = y2, month = m2, day = day2} = CivilDate.toYmd d2
          val d1a = if day1 = 31 then 30 else day1
          val d2a = if day2 = 31 then 30 else day2
        in
          thirty360Formula (y1, m1, d1a, y2, m2, d2a)
        end
    | ThirtyE360Isda {isMaturity} =>
        let
          val {year = y1, month = m1, day = day1} = CivilDate.toYmd d1
          val {year = y2, month = m2, day = day2} = CivilDate.toYmd d2
          val d1a = if day1 = 31 orelse isLastDayOfFeb (y1, m1, day1) then 30 else day1
          val d2a =
            if day2 = 31 orelse (not isMaturity andalso isLastDayOfFeb (y2, m2, day2)) then 30
            else day2
        in
          thirty360Formula (y1, m1, d1a, y2, m2, d2a)
        end
    | Bus252 cal =>
        makeRational (IntInf.fromInt (businessDaysBetween (cal, d1, d2)), twoFiftyTwoBig)

  fun yearFractionRational (dc : day_count) (d1 : CivilDate.t, d2 : CivilDate.t) : Rational.t =
    case CivilDate.compare (d1, d2) of
      EQUAL =>
        (case dc of
           ActActIcma {frequency, refStart, refEnd} =>
             if frequency <= 0 orelse CivilDate.compare (refStart, refEnd) <> LESS then
               bizErr "yearFractionRational: invalid ActActIcma parameters"
             else Rational.zero
         | _ => Rational.zero)
    | LESS => yearFractionOrdered dc (d1, d2)
    | GREATER => Rational.~ (yearFractionOrdered dc (d2, d1))

  fun thirty360Real (y1 : int, m1 : int, d1 : int, y2 : int, m2 : int, d2 : int) : real =
    (360.0 * (Real.fromInt y2 - Real.fromInt y1) + Real.fromInt (30 * (m2 - m1) + (d2 - d1))) / 360.0

  (* Fast IEEE-754 binary64 path: exact whenever numerator and denominator are < 2^53,
     falling back to Rational.toReal (exact big-integer rounding) for giant denominators. *)
  fun yearFractionOrderedReal (dc : day_count) (d1 : CivilDate.t, d2 : CivilDate.t) : real =
    case dc of
      Act360 =>
        (Real.fromInt (CivilDate.toRataDie d2) - Real.fromInt (CivilDate.toRataDie d1)) / 360.0
    | Act365Fixed =>
        (Real.fromInt (CivilDate.toRataDie d2) - Real.fromInt (CivilDate.toRataDie d1)) / 365.0
    | ActActIsda =>
        let
          val {year = y1, dayOfYear = doy1} = CivilDate.toOrdinal d1
          val {year = y2, dayOfYear = doy2} = CivilDate.toOrdinal d2
          val len1 = CivilDate.daysInYear y1
        in
          if y1 = y2 then
            (Real.fromInt (CivilDate.toRataDie d2) - Real.fromInt (CivilDate.toRataDie d1))
            / Real.fromInt len1
          else
            let
              val len2 = CivilDate.daysInYear y2
              val den = Real.fromInt (len1 * len2)
              val fullYears = Real.fromInt y2 - Real.fromInt y1 - 1.0
              val remNum = Real.fromInt ((len1 - doy1 + 1) * len2 + (doy2 - 1) * len1)
              val num = remNum + fullYears * den
            in
              if num < 4.5e15 then num / den
              else Rational.toReal (yearFractionOrdered dc (d1, d2))
            end
        end
    | ActActIcma {frequency, refStart, refEnd} =>
        if frequency <= 0 then
          bizErr "yearFractionRational: ActActIcma frequency must be positive"
        else if CivilDate.compare (refStart, refEnd) <> LESS then
          bizErr "yearFractionRational: ActActIcma refStart must be strictly before refEnd"
        else
          let
            val refDays =
              Real.fromInt (CivilDate.toRataDie refEnd) - Real.fromInt (CivilDate.toRataDie refStart)
            val den = Real.fromInt frequency * refDays
          in
            if den < 4.5e15 then
              (Real.fromInt (CivilDate.toRataDie d2) - Real.fromInt (CivilDate.toRataDie d1)) / den
            else
              Rational.toReal (yearFractionOrdered dc (d1, d2))
          end
    | Thirty360Us =>
        let
          val {year = y1, month = m1, day = day1} = CivilDate.toYmd d1
          val {year = y2, month = m2, day = day2} = CivilDate.toYmd d2
          val eomFeb1 = isLastDayOfFeb (y1, m1, day1)
          val eomFeb2 = isLastDayOfFeb (y2, m2, day2)
          val d2a = if eomFeb1 andalso eomFeb2 then 30 else day2
          val d1a = if eomFeb1 then 30 else day1
          val d2b = if d2a = 31 andalso (d1a = 30 orelse d1a = 31) then 30 else d2a
          val d1b = if d1a = 31 then 30 else d1a
        in
          thirty360Real (y1, m1, d1b, y2, m2, d2b)
        end
    | ThirtyE360Eurobond =>
        let
          val {year = y1, month = m1, day = day1} = CivilDate.toYmd d1
          val {year = y2, month = m2, day = day2} = CivilDate.toYmd d2
          val d1a = if day1 = 31 then 30 else day1
          val d2a = if day2 = 31 then 30 else day2
        in
          thirty360Real (y1, m1, d1a, y2, m2, d2a)
        end
    | ThirtyE360Isda {isMaturity} =>
        let
          val {year = y1, month = m1, day = day1} = CivilDate.toYmd d1
          val {year = y2, month = m2, day = day2} = CivilDate.toYmd d2
          val d1a = if day1 = 31 orelse isLastDayOfFeb (y1, m1, day1) then 30 else day1
          val d2a =
            if day2 = 31 orelse (not isMaturity andalso isLastDayOfFeb (y2, m2, day2)) then 30
            else day2
        in
          thirty360Real (y1, m1, d1a, y2, m2, d2a)
        end
    | Bus252 cal =>
        Real.fromInt (businessDaysBetween (cal, d1, d2)) / 252.0

  fun yearFraction (dc : day_count) (d1 : CivilDate.t, d2 : CivilDate.t) : real =
    case CivilDate.compare (d1, d2) of
      EQUAL =>
        (case dc of
           ActActIcma {frequency, refStart, refEnd} =>
             if frequency <= 0 orelse CivilDate.compare (refStart, refEnd) <> LESS then
               bizErr "yearFractionRational: invalid ActActIcma parameters"
             else 0.0
         | _ => 0.0)
    | LESS => yearFractionOrderedReal dc (d1, d2)
    | GREATER => Real.~ (yearFractionOrderedReal dc (d2, d1))

  (* ---- Curated Built-in Market Calendars ---- *)

  val defaultWindow = (1900, 2200)
  val stdWeekends = [CivilDate.Sat, CivilDate.Sun]

  val isoWeekends : t =
    compile {
      name = "ISO-Weekends",
      compiledYears = defaultWindow,
      weekends = stdWeekends,
      weekendRegimes = [],
      rules = []
    }

  val target2 : t =
    compile {
      name = "TARGET2",
      compiledYears = defaultWindow,
      weekends = stdWeekends,
      weekendRegimes = [],
      rules = [
        FixedDate {name = "New Year's Day", month = 1, day = 1, observed = Unobserved, fromYear = NONE, toYear = NONE},
        EasterOffset {name = "Good Friday", kind = WesternGregorian, offsetDays = ~2, fromYear = NONE, toYear = NONE},
        EasterOffset {name = "Easter Monday", kind = WesternGregorian, offsetDays = 1, fromYear = NONE, toYear = NONE},
        FixedDate {name = "Labour Day", month = 5, day = 1, observed = Unobserved, fromYear = NONE, toYear = NONE},
        FixedDate {name = "Christmas Day", month = 12, day = 25, observed = Unobserved, fromYear = NONE, toYear = NONE},
        FixedDate {name = "Christmas Holiday", month = 12, day = 26, observed = Unobserved, fromYear = NONE, toYear = NONE}
      ]
    }

  val usNyse : t =
    compile {
      name = "US-NYSE",
      compiledYears = defaultWindow,
      weekends = stdWeekends,
      weekendRegimes = [],
      rules = [
        FixedDate {name = "New Year's Day", month = 1, day = 1, observed = NearestWeekday, fromYear = NONE, toYear = NONE},
        NthWeekday {name = "Martin Luther King Jr. Day", month = 1, weekday = CivilDate.Mon, nth = 3, fromYear = SOME 1998, toYear = NONE},
        FixedDate {name = "Washington's Birthday", month = 2, day = 22, observed = NearestWeekday, fromYear = NONE, toYear = SOME 1970},
        NthWeekday {name = "Presidents' Day", month = 2, weekday = CivilDate.Mon, nth = 3, fromYear = SOME 1971, toYear = NONE},
        EasterOffset {name = "Good Friday", kind = WesternGregorian, offsetDays = ~2, fromYear = NONE, toYear = NONE},
        FixedDate {name = "Memorial Day", month = 5, day = 30, observed = NearestWeekday, fromYear = NONE, toYear = SOME 1970},
        LastWeekday {name = "Memorial Day", month = 5, weekday = CivilDate.Mon, fromYear = SOME 1971, toYear = NONE},
        FixedDate {name = "Juneteenth National Independence Day", month = 6, day = 19, observed = NearestWeekday, fromYear = SOME 2022, toYear = NONE},
        FixedDate {name = "Independence Day", month = 7, day = 4, observed = NearestWeekday, fromYear = NONE, toYear = NONE},
        NthWeekday {name = "Labor Day", month = 9, weekday = CivilDate.Mon, nth = 1, fromYear = NONE, toYear = NONE},
        NthWeekday {name = "Thanksgiving Day", month = 11, weekday = CivilDate.Thu, nth = 4, fromYear = NONE, toYear = NONE},
        FixedDate {name = "Christmas Day", month = 12, day = 25, observed = NearestWeekday, fromYear = NONE, toYear = NONE}
      ]
    }

  val usFederal : t =
    compile {
      name = "US-Federal",
      compiledYears = defaultWindow,
      weekends = stdWeekends,
      weekendRegimes = [],
      rules = [
        FixedDate {name = "New Year's Day", month = 1, day = 1, observed = NearestWeekday, fromYear = NONE, toYear = NONE},
        NthWeekday {name = "Martin Luther King Jr. Day", month = 1, weekday = CivilDate.Mon, nth = 3, fromYear = SOME 1986, toYear = NONE},
        FixedDate {name = "Washington's Birthday", month = 2, day = 22, observed = NearestWeekday, fromYear = NONE, toYear = SOME 1970},
        NthWeekday {name = "Washington's Birthday", month = 2, weekday = CivilDate.Mon, nth = 3, fromYear = SOME 1971, toYear = NONE},
        FixedDate {name = "Memorial Day", month = 5, day = 30, observed = NearestWeekday, fromYear = NONE, toYear = SOME 1970},
        LastWeekday {name = "Memorial Day", month = 5, weekday = CivilDate.Mon, fromYear = SOME 1971, toYear = NONE},
        FixedDate {name = "Juneteenth National Independence Day", month = 6, day = 19, observed = NearestWeekday, fromYear = SOME 2021, toYear = NONE},
        FixedDate {name = "Independence Day", month = 7, day = 4, observed = NearestWeekday, fromYear = NONE, toYear = NONE},
        NthWeekday {name = "Labor Day", month = 9, weekday = CivilDate.Mon, nth = 1, fromYear = NONE, toYear = NONE},
        FixedDate {name = "Columbus Day", month = 10, day = 12, observed = NearestWeekday, fromYear = NONE, toYear = SOME 1970},
        NthWeekday {name = "Columbus Day", month = 10, weekday = CivilDate.Mon, nth = 2, fromYear = SOME 1971, toYear = NONE},
        FixedDate {name = "Veterans Day", month = 11, day = 11, observed = NearestWeekday, fromYear = NONE, toYear = NONE},
        NthWeekday {name = "Thanksgiving Day", month = 11, weekday = CivilDate.Thu, nth = 4, fromYear = NONE, toYear = NONE},
        FixedDate {name = "Christmas Day", month = 12, day = 25, observed = NearestWeekday, fromYear = NONE, toYear = NONE}
      ]
    }

  val ukLondon : t =
    compile {
      name = "UK-London",
      compiledYears = defaultWindow,
      weekends = stdWeekends,
      weekendRegimes = [],
      rules = [
        FixedDate {name = "New Year's Day", month = 1, day = 1, observed = NextMonday, fromYear = SOME 1974, toYear = NONE},
        EasterOffset {name = "Good Friday", kind = WesternGregorian, offsetDays = ~2, fromYear = NONE, toYear = NONE},
        EasterOffset {name = "Easter Monday", kind = WesternGregorian, offsetDays = 1, fromYear = NONE, toYear = NONE},
        NthWeekday {name = "Early May Bank Holiday", month = 5, weekday = CivilDate.Mon, nth = 1, fromYear = SOME 1978, toYear = NONE},
        LastWeekday {name = "Spring Bank Holiday", month = 5, weekday = CivilDate.Mon, fromYear = SOME 1971, toYear = NONE},
        LastWeekday {name = "Summer Bank Holiday", month = 8, weekday = CivilDate.Mon, fromYear = SOME 1971, toYear = NONE},
        FixedDate {name = "Christmas Day", month = 12, day = 25, observed = NextMonday, fromYear = NONE, toYear = NONE},
        FixedDate {name = "Boxing Day", month = 12, day = 26, observed = NextMonday, fromYear = NONE, toYear = NONE}
      ]
    }

  val jpTokyo : t =
    compile {
      name = "JP-Tokyo",
      compiledYears = defaultWindow,
      weekends = stdWeekends,
      weekendRegimes = [],
      rules = [
        FixedDate {name = "New Year's Day", month = 1, day = 1, observed = NextBusinessDay, fromYear = NONE, toYear = NONE},
        FixedDate {name = "Coming of Age Day", month = 1, day = 15, observed = NextBusinessDay, fromYear = SOME 1949, toYear = SOME 1999},
        NthWeekday {name = "Coming of Age Day", month = 1, weekday = CivilDate.Mon, nth = 2, fromYear = SOME 2000, toYear = NONE},
        FixedDate {name = "National Foundation Day", month = 2, day = 11, observed = NextBusinessDay, fromYear = SOME 1967, toYear = NONE},
        FixedDate {name = "Emperor's Birthday", month = 4, day = 29, observed = NextBusinessDay, fromYear = SOME 1949, toYear = SOME 1988},
        FixedDate {name = "Emperor's Birthday", month = 12, day = 23, observed = NextBusinessDay, fromYear = SOME 1989, toYear = SOME 2018},
        FixedDate {name = "Emperor's Birthday", month = 2, day = 23, observed = NextBusinessDay, fromYear = SOME 2020, toYear = NONE},
        VernalEquinoxJp {name = "Vernal Equinox Day", observed = NextBusinessDay, fromYear = SOME 1949, toYear = NONE},
        FixedDate {name = "Greenery Day", month = 4, day = 29, observed = NextBusinessDay, fromYear = SOME 1989, toYear = SOME 2006},
        FixedDate {name = "Showa Day", month = 4, day = 29, observed = NextBusinessDay, fromYear = SOME 2007, toYear = NONE},
        FixedDate {name = "Constitution Memorial Day", month = 5, day = 3, observed = NextBusinessDay, fromYear = SOME 1949, toYear = NONE},
        FixedDate {name = "Greenery Day", month = 5, day = 4, observed = NextBusinessDay, fromYear = SOME 2007, toYear = NONE},
        FixedDate {name = "Children's Day", month = 5, day = 5, observed = NextBusinessDay, fromYear = SOME 1949, toYear = NONE},
        FixedDate {name = "Marine Day", month = 7, day = 20, observed = NextBusinessDay, fromYear = SOME 1996, toYear = SOME 2002},
        NthWeekday {name = "Marine Day", month = 7, weekday = CivilDate.Mon, nth = 3, fromYear = SOME 2003, toYear = NONE},
        FixedDate {name = "Mountain Day", month = 8, day = 11, observed = NextBusinessDay, fromYear = SOME 2016, toYear = NONE},
        FixedDate {name = "Respect for the Aged Day", month = 9, day = 15, observed = NextBusinessDay, fromYear = SOME 1966, toYear = SOME 2002},
        NthWeekday {name = "Respect for the Aged Day", month = 9, weekday = CivilDate.Mon, nth = 3, fromYear = SOME 2003, toYear = NONE},
        AutumnalEquinoxJp {name = "Autumnal Equinox Day", observed = NextBusinessDay, fromYear = SOME 1948, toYear = NONE},
        FixedDate {name = "Sports Day", month = 10, day = 10, observed = NextBusinessDay, fromYear = SOME 1966, toYear = SOME 1999},
        NthWeekday {name = "Sports Day", month = 10, weekday = CivilDate.Mon, nth = 2, fromYear = SOME 2000, toYear = NONE},
        FixedDate {name = "Culture Day", month = 11, day = 3, observed = NextBusinessDay, fromYear = SOME 1948, toYear = NONE},
        FixedDate {name = "Labor Thanksgiving Day", month = 11, day = 23, observed = NextBusinessDay, fromYear = SOME 1948, toYear = NONE},
        FixedDate {name = "Bank Holiday", month = 12, day = 31, observed = Unobserved, fromYear = NONE, toYear = NONE},
        CitizensSandwichJp {name = "Citizens' Holiday", fromYear = SOME 1986, toYear = NONE}
      ]
    }
end
