(* Bounded RFC 5545 RRULE recurrence parser, serializer, and schedule
   iterator (docs/plans/lib/calendar.md, M8). *)

(* Implements: CALENDAR_RECURRENCE *)
structure CalendarRecurrence :> CALENDAR_RECURRENCE =
struct
  datatype freq =
      Daily
    | Weekly
    | Monthly
    | Yearly

  type weekday_nth = {nth : int option, weekday : CivilDate.weekday}

  type rrule = {
    freq : freq,
    interval : int,
    count : int option,
    until : CivilDate.t option,
    wkst : CivilDate.weekday,
    byMonth : int list,
    byMonthDay : int list,
    byDay : weekday_nth list,
    bySetPos : int list
  }

  type schedule = {
    dtStart : CivilDate.t,
    rrule : rrule,
    rDates : CivilDate.t list,
    exDates : CivilDate.t list
  }

  type limits = {
    maxResults : int,
    maxSteps : int
  }

  val defaultLimits : limits = {
    maxResults = 10000,
    maxSteps = 100000
  }

  fun defaultRrule (f : freq) : rrule = {
    freq = f,
    interval = 1,
    count = NONE,
    until = NONE,
    wkst = CivilDate.Mon,
    byMonth = [],
    byMonthDay = [],
    byDay = [],
    bySetPos = []
  }

  val minRd = CivilDate.toRataDie CivilDate.minDate
  val maxRd = CivilDate.toRataDie CivilDate.maxDate
  val minRdBig = IntInf.fromInt minRd
  val maxRdBig = IntInf.fromInt maxRd
  val minYearBig = IntInf.fromInt ~1000000000
  val maxYearBig = IntInf.fromInt 1000000000
  val zeroBig = IntInf.fromInt 0
  val oneBig = IntInf.fromInt 1
  val sixBig = IntInf.fromInt 6
  val twelveBig = IntInf.fromInt 12
  val sevenBig = IntInf.fromInt 7
  val maxRruleChars = 4096
  val maxRruleListItems = 1024

  fun recErr msg = raise CivilDate.CalendarError ("CalendarRecurrence: " ^ msg)

  (* ---- Sorting & Deduplication Helpers ---- *)

  fun mergeSort cmp xs = ListSort.sort cmp xs

  fun sortDedupInts xs = ListSort.sortUnique Int.compare xs

  fun intVecMember (vec : int vector, target : int) : bool =
    Option.isSome (BinarySearch.find Int.compare (vec, target))

  fun mergeSortedDedupInts (xs, ys) = ListSort.mergeUnique Int.compare (xs, ys)

  (* ---- ASCII Parsing & Formatting Helpers ---- *)

  val trim = Ascii.trim

  val toUpperAscii = Ascii.toUpper

  fun splitOn (sep : char) (s : string) : string list =
    let
      val n = String.size s
      fun go (start, i, acc) =
        if i >= n then
          List.rev (String.substring (s, start, n - start) :: acc)
        else if String.sub (s, i) = sep then
          go (i + 1, i + 1, String.substring (s, start, i - start) :: acc)
        else
          go (start, i + 1, acc)
    in
      if n = 0 then [] else go (0, 0, [])
    end

  fun splitFirstEq (s : string) : (string * string) option =
    let
      val n = String.size s
      fun find i =
        if i >= n then NONE
        else if String.sub (s, i) = #"=" then
          SOME (String.substring (s, 0, i), String.substring (s, i + 1, n - i - 1))
        else find (i + 1)
    in
      find 0
    end

  fun parseUnsignedInt (s : string) : int option =
    let
      val n = String.size s
      fun go (i, acc : IntInf.int) =
        if i >= n then
          (SOME (IntInf.toInt acc) handle Overflow => NONE)
        else
          let
            val c = String.sub (s, i)
          in
            if c >= #"0" andalso c <= #"9" then
              let
                val d = IntInf.fromInt (Char.ord c - Char.ord #"0")
                val acc' = IntInf.+ (IntInf.* (acc, IntInf.fromInt 10), d)
              in
                if IntInf.> (acc', IntInf.fromInt 1000000000000) then NONE
                else go (i + 1, acc')
              end
            else NONE
          end
    in
      if n = 0 then NONE else go (0, IntInf.fromInt 0)
    end

  fun parseSignedInt (s : string) : int option =
    let
      val n = String.size s
    in
      if n = 0 then NONE
      else
        let
          val c0 = String.sub (s, 0)
        in
          if c0 = #"+" then parseUnsignedInt (String.substring (s, 1, n - 1))
          else if c0 = #"-" then
            (case parseUnsignedInt (String.substring (s, 1, n - 1)) of
               NONE => NONE
             | SOME v => (SOME (Int.~ v) handle Overflow => NONE))
          else parseUnsignedInt s
        end
    end

  fun intToAscii (n : int) : string =
    if n < 0 then
      "-" ^ IntInf.toString (IntInf.~ (IntInf.fromInt n))
    else
      Int.toString n

  fun padDigits (width : int, n : int) : string =
    let
      val s = Int.toString n
      val pad = width - String.size s
    in
      if pad <= 0 then s
      else CharVector.tabulate (pad, fn _ => #"0") ^ s
    end

  fun parseWeekday (s : string) : CivilDate.weekday option =
    case s of
      "MO" => SOME CivilDate.Mon
    | "TU" => SOME CivilDate.Tue
    | "WE" => SOME CivilDate.Wed
    | "TH" => SOME CivilDate.Thu
    | "FR" => SOME CivilDate.Fri
    | "SA" => SOME CivilDate.Sat
    | "SU" => SOME CivilDate.Sun
    | _ => NONE

  fun formatWeekday (w : CivilDate.weekday) : string =
    case w of
      CivilDate.Mon => "MO"
    | CivilDate.Tue => "TU"
    | CivilDate.Wed => "WE"
    | CivilDate.Thu => "TH"
    | CivilDate.Fri => "FR"
    | CivilDate.Sat => "SA"
    | CivilDate.Sun => "SU"

  fun parseFreq (s : string) : freq option =
    case s of
      "DAILY" => SOME Daily
    | "WEEKLY" => SOME Weekly
    | "MONTHLY" => SOME Monthly
    | "YEARLY" => SOME Yearly
    | _ => NONE

  fun formatFreq (f : freq) : string =
    case f of
      Daily => "DAILY"
    | Weekly => "WEEKLY"
    | Monthly => "MONTHLY"
    | Yearly => "YEARLY"

  fun parseUntilDate (s : string) : CivilDate.t =
    let
      val n = String.size s
      fun parseCompact8 str =
        case (parseUnsignedInt (String.substring (str, 0, 4)),
              parseUnsignedInt (String.substring (str, 4, 2)),
              parseUnsignedInt (String.substring (str, 6, 2))) of
          (SOME y, SOME m, SOME d) => CivilDate.fromYmd {year = y, month = m, day = d}
        | _ => recErr ("invalid UNTIL date: " ^ s)
      fun checkTime6 str off =
        case (parseUnsignedInt (String.substring (str, off, 2)),
              parseUnsignedInt (String.substring (str, off + 2, 2)),
              parseUnsignedInt (String.substring (str, off + 4, 2))) of
          (SOME hh, SOME mm, SOME ss) =>
            if hh <= 23 andalso mm <= 59 andalso ss <= 60 then ()
            else recErr ("invalid UNTIL time: " ^ s)
        | _ => recErr ("invalid UNTIL time: " ^ s)
    in
      if n = 8 then
        parseCompact8 s
      else if n = 15 andalso String.sub (s, 8) = #"T" then
        (checkTime6 s 9; parseCompact8 (String.substring (s, 0, 8)))
      else if n = 16 andalso String.sub (s, 8) = #"T" andalso String.sub (s, 15) = #"Z" then
        (checkTime6 s 9; parseCompact8 (String.substring (s, 0, 8)))
      else if n >= 10 andalso String.sub (s, n - 6) = #"-" andalso String.sub (s, n - 3) = #"-" then
        let
          val yStr = String.substring (s, 0, n - 6)
          val mStr = String.substring (s, n - 5, 2)
          val dStr = String.substring (s, n - 2, 2)
        in
          case (parseSignedInt yStr, parseUnsignedInt mStr, parseUnsignedInt dStr) of
            (SOME y, SOME m, SOME d) => CivilDate.fromYmd {year = y, month = m, day = d}
          | _ => recErr ("invalid UNTIL date: " ^ s)
        end
      else
        recErr ("invalid UNTIL value: " ^ s)
    end

  fun formatUntilDate (d : CivilDate.t) : string =
    let
      val {year, month, day} = CivilDate.toYmd d
    in
      if year >= 0 andalso year <= 9999 then
        padDigits (4, year) ^ padDigits (2, month) ^ padDigits (2, day)
      else
        intToAscii year ^ "-" ^ padDigits (2, month) ^ "-" ^ padDigits (2, day)
    end

  fun parseWeekdayNth (tok : string) : weekday_nth =
    let
      val n = String.size tok
    in
      if n < 2 then recErr ("invalid BYDAY token: " ^ tok)
      else
        let
          val wdStr = String.substring (tok, n - 2, 2)
          val prefixStr = String.substring (tok, 0, n - 2)
        in
          case parseWeekday wdStr of
            NONE => recErr ("invalid BYDAY weekday: " ^ tok)
          | SOME w =>
              if prefixStr = "" then {nth = NONE, weekday = w}
              else
                case parseSignedInt prefixStr of
                  NONE => recErr ("invalid BYDAY ordinal: " ^ tok)
                | SOME k =>
                    if k = 0 orelse k < ~53 orelse k > 53 then
                      recErr ("BYDAY ordinal out of range: " ^ tok)
                    else {nth = SOME k, weekday = w}
        end
    end

  fun formatWeekdayNth ({nth, weekday} : weekday_nth) : string =
    (case nth of NONE => "" | SOME k => intToAscii k) ^ formatWeekday weekday

  (* ---- Validation ---- *)

  fun validateLimits ({maxResults, maxSteps} : limits) : unit =
    if maxResults < 0 then
      recErr "limits.maxResults must be non-negative"
    else if maxSteps < 1 then
      recErr "limits.maxSteps must be >= 1"
    else ()

  fun validateRrule ({freq, interval, count, until, wkst = _, byMonth, byMonthDay, byDay, bySetPos} : rrule) : unit =
    let
      val () =
        if interval < 1 then recErr ("INTERVAL must be >= 1, got " ^ intToAscii interval)
        else ()
      val () =
        case count of
          NONE => ()
        | SOME c => if c < 0 then recErr ("COUNT must be >= 0, got " ^ intToAscii c) else ()
      val () =
        if Option.isSome count andalso Option.isSome until then
          recErr "COUNT and UNTIL cannot both be specified"
        else ()
      val () =
        List.app (fn m =>
          if m < 1 orelse m > 12 then recErr ("BYMONTH out of range: " ^ intToAscii m) else ()
        ) byMonth
      val () =
        List.app (fn md =>
          if md = 0 orelse md < ~31 orelse md > 31 then
            recErr ("BYMONTHDAY out of range: " ^ intToAscii md)
          else ()
        ) byMonthDay
      val () =
        List.app (fn {nth, weekday = _} =>
          case nth of
            NONE => ()
          | SOME k =>
              if k = 0 orelse k < ~53 orelse k > 53 then
                recErr ("BYDAY ordinal out of range: " ^ intToAscii k)
              else if freq = Daily orelse freq = Weekly then
                recErr "BYDAY ordinal is not permitted with DAILY or WEEKLY frequency"
              else ()
        ) byDay
      val () =
        List.app (fn p =>
          if p = 0 orelse p < ~366 orelse p > 366 then
            recErr ("BYSETPOS out of range: " ^ intToAscii p)
          else ()
        ) bySetPos
    in
      ()
    end

  (* ---- RFC 5545 RRULE Parser & Serializer ---- *)

  fun parseRrule (rawText : string) : rrule =
    let
      val () =
        if String.size rawText > maxRruleChars then
          recErr ("RRULE string exceeds maximum length (" ^ intToAscii maxRruleChars ^ ")")
        else ()
      val trimmed = trim rawText
      val upper = toUpperAscii trimmed
      val body =
        if String.size upper >= 6 andalso String.substring (upper, 0, 6) = "RRULE:" then
          String.substring (upper, 6, String.size upper - 6)
        else
          upper
      val () = if body = "" then recErr "empty RRULE string" else ()
      val parts = splitOn #";" body
      fun parseIntList (keyName, lo, hi, allowZero, vStr) =
        let
          val toks = splitOn #"," vStr
          val () = if List.null toks then recErr (keyName ^ ": empty list") else ()
          val () =
            if List.length toks > maxRruleListItems then
              recErr (keyName ^ ": too many list elements")
            else ()
        in
          List.map (fn tok =>
            case parseSignedInt tok of
              NONE => recErr (keyName ^ ": invalid integer " ^ tok)
            | SOME v =>
                if (not allowZero andalso v = 0) orelse v < lo orelse v > hi then
                  recErr (keyName ^ ": value out of range " ^ tok)
                else v
          ) toks
        end

      type state = {
        freq : freq option,
        interval : int option,
        count : int option,
        until : CivilDate.t option,
        wkst : CivilDate.weekday option,
        byMonth : int list option,
        byMonthDay : int list option,
        byDay : weekday_nth list option,
        bySetPos : int list option
      }

      val initState : state = {
        freq = NONE,
        interval = NONE,
        count = NONE,
        until = NONE,
        wkst = NONE,
        byMonth = NONE,
        byMonthDay = NONE,
        byDay = NONE,
        bySetPos = NONE
      }

      fun stepPart (part : string, st : state) : state =
        if part = "" then recErr "empty RRULE part"
        else
          case splitFirstEq part of
            NONE => recErr ("expected KEY=VALUE in RRULE part: " ^ part)
          | SOME (k, v) =>
              if k = "" orelse v = "" then recErr ("empty key or value in RRULE part: " ^ part)
              else
                case k of
                  "FREQ" =>
                    if Option.isSome (#freq st) then recErr "duplicate FREQ"
                    else
                      (case parseFreq v of
                         NONE => recErr ("invalid FREQ: " ^ v)
                       | SOME f => {
                           freq = SOME f, interval = #interval st, count = #count st,
                           until = #until st, wkst = #wkst st, byMonth = #byMonth st,
                           byMonthDay = #byMonthDay st, byDay = #byDay st, bySetPos = #bySetPos st
                         })
                | "INTERVAL" =>
                    if Option.isSome (#interval st) then recErr "duplicate INTERVAL"
                    else
                      (case parseUnsignedInt v of
                         NONE => recErr ("invalid INTERVAL: " ^ v)
                       | SOME iv =>
                           if iv < 1 then recErr ("INTERVAL must be >= 1: " ^ v)
                           else {
                             freq = #freq st, interval = SOME iv, count = #count st,
                             until = #until st, wkst = #wkst st, byMonth = #byMonth st,
                             byMonthDay = #byMonthDay st, byDay = #byDay st, bySetPos = #bySetPos st
                           })
                | "COUNT" =>
                    if Option.isSome (#count st) then recErr "duplicate COUNT"
                    else
                      (case parseUnsignedInt v of
                         NONE => recErr ("invalid COUNT: " ^ v)
                       | SOME c => {
                           freq = #freq st, interval = #interval st, count = SOME c,
                           until = #until st, wkst = #wkst st, byMonth = #byMonth st,
                           byMonthDay = #byMonthDay st, byDay = #byDay st, bySetPos = #bySetPos st
                         })
                | "UNTIL" =>
                    if Option.isSome (#until st) then recErr "duplicate UNTIL"
                    else
                      let
                        val u = parseUntilDate v
                      in
                        {
                          freq = #freq st, interval = #interval st, count = #count st,
                          until = SOME u, wkst = #wkst st, byMonth = #byMonth st,
                          byMonthDay = #byMonthDay st, byDay = #byDay st, bySetPos = #bySetPos st
                        }
                      end
                | "WKST" =>
                    if Option.isSome (#wkst st) then recErr "duplicate WKST"
                    else
                      (case parseWeekday v of
                         NONE => recErr ("invalid WKST: " ^ v)
                       | SOME w => {
                           freq = #freq st, interval = #interval st, count = #count st,
                           until = #until st, wkst = SOME w, byMonth = #byMonth st,
                           byMonthDay = #byMonthDay st, byDay = #byDay st, bySetPos = #bySetPos st
                         })
                | "BYMONTH" =>
                    if Option.isSome (#byMonth st) then recErr "duplicate BYMONTH"
                    else {
                      freq = #freq st, interval = #interval st, count = #count st,
                      until = #until st, wkst = #wkst st,
                      byMonth = SOME (parseIntList ("BYMONTH", 1, 12, false, v)),
                      byMonthDay = #byMonthDay st, byDay = #byDay st, bySetPos = #bySetPos st
                    }
                | "BYMONTHDAY" =>
                    if Option.isSome (#byMonthDay st) then recErr "duplicate BYMONTHDAY"
                    else {
                      freq = #freq st, interval = #interval st, count = #count st,
                      until = #until st, wkst = #wkst st, byMonth = #byMonth st,
                      byMonthDay = SOME (parseIntList ("BYMONTHDAY", ~31, 31, false, v)),
                      byDay = #byDay st, bySetPos = #bySetPos st
                    }
                | "BYDAY" =>
                    if Option.isSome (#byDay st) then recErr "duplicate BYDAY"
                    else
                      let
                        val toks = splitOn #"," v
                        val () = if List.null toks then recErr "BYDAY: empty list" else ()
                        val () =
                          if List.length toks > maxRruleListItems then
                            recErr "BYDAY: too many list elements"
                          else ()
                        val days = List.map parseWeekdayNth toks
                      in
                        {
                          freq = #freq st, interval = #interval st, count = #count st,
                          until = #until st, wkst = #wkst st, byMonth = #byMonth st,
                          byMonthDay = #byMonthDay st, byDay = SOME days, bySetPos = #bySetPos st
                        }
                      end
                | "BYSETPOS" =>
                    if Option.isSome (#bySetPos st) then recErr "duplicate BYSETPOS"
                    else {
                      freq = #freq st, interval = #interval st, count = #count st,
                      until = #until st, wkst = #wkst st, byMonth = #byMonth st,
                      byMonthDay = #byMonthDay st, byDay = #byDay st,
                      bySetPos = SOME (parseIntList ("BYSETPOS", ~366, 366, false, v))
                    }
                | _ => recErr ("unknown RRULE key: " ^ k)

      val st = List.foldl stepPart initState parts
      val freqVal =
        case #freq st of
          NONE => recErr "missing required FREQ part"
        | SOME f => f
      val () =
        if Option.isSome (#count st) andalso Option.isSome (#until st) then
          recErr "COUNT and UNTIL must not both be specified in the same RRULE"
        else ()
      val r : rrule = {
        freq = freqVal,
        interval = Option.getOpt (#interval st, 1),
        count = #count st,
        until = #until st,
        wkst = Option.getOpt (#wkst st, CivilDate.Mon),
        byMonth = Option.getOpt (#byMonth st, []),
        byMonthDay = Option.getOpt (#byMonthDay st, []),
        byDay = Option.getOpt (#byDay st, []),
        bySetPos = Option.getOpt (#bySetPos st, [])
      }
      val () = validateRrule r
    in
      r
    end

  fun toRruleString (r as {freq, interval, count, until, wkst, byMonth, byMonthDay, byDay, bySetPos} : rrule) : string =
    let
      val () = validateRrule r
      val parts0 = ["FREQ=" ^ formatFreq freq]
      val parts1 =
        if interval <> 1 then parts0 @ ["INTERVAL=" ^ intToAscii interval] else parts0
      val parts2 =
        case count of
          NONE => parts1
        | SOME c => parts1 @ ["COUNT=" ^ intToAscii c]
      val parts3 =
        case until of
          NONE => parts2
        | SOME u => parts2 @ ["UNTIL=" ^ formatUntilDate u]
      val parts4 =
        if List.null byMonth then parts3
        else parts3 @ ["BYMONTH=" ^ String.concatWith "," (List.map intToAscii byMonth)]
      val parts5 =
        if List.null byMonthDay then parts4
        else parts4 @ ["BYMONTHDAY=" ^ String.concatWith "," (List.map intToAscii byMonthDay)]
      val parts6 =
        if List.null byDay then parts5
        else parts5 @ ["BYDAY=" ^ String.concatWith "," (List.map formatWeekdayNth byDay)]
      val parts7 =
        if List.null bySetPos then parts6
        else parts6 @ ["BYSETPOS=" ^ String.concatWith "," (List.map intToAscii bySetPos)]
      val parts8 =
        if wkst <> CivilDate.Mon then parts7 @ ["WKST=" ^ formatWeekday wkst] else parts7
    in
      String.concatWith ";" parts8
    end

  (* ---- Period Expansion & Filtering ---- *)

  fun intListHas ([], _) = false
    | intListHas (x :: xs, target : int) = (x = target) orelse intListHas (xs, target)

  fun weekdayListHas ([], _) = false
    | weekdayListHas (({weekday, ...} : weekday_nth) :: xs, target : CivilDate.weekday) =
        (weekday = target) orelse weekdayListHas (xs, target)

  fun matchesByMonthDay (byMonthDay : int list, y : int, m : int, day : int) : bool =
    let
      val dim = CivilDate.daysInMonth (y, m)
      fun go [] = false
        | go (md :: rest) =
            let
              val target = if md > 0 then md else dim + 1 + md
            in
              (day = target) orelse go rest
            end
    in
      go byMonthDay
    end

  fun expandByMonthDayInMonth (byMonthDay : int list, y : int, m : int) : int list =
    let
      val dim = CivilDate.daysInMonth (y, m)
      fun go ([], acc) = acc
        | go (md :: rest, acc) =
            let
              val day = if md > 0 then md else dim + 1 + md
            in
              if day >= 1 andalso day <= dim then
                go (rest, CivilDate.toRataDie (CivilDate.fromYmd {year = y, month = m, day = day}) :: acc)
              else go (rest, acc)
            end
    in
      go (byMonthDay, [])
    end

  fun expandByDayInMonth (byDay : weekday_nth list, y : int, m : int) : int list =
    let
      val firstD = CivilDate.fromYmd {year = y, month = m, day = 1}
      val lastD = CivilDate.fromYmd {year = y, month = m, day = CivilDate.daysInMonth (y, m)}
      val firstRd = CivilDate.toRataDie firstD
      val lastRd = CivilDate.toRataDie lastD
      fun allOfWeekday (w, acc) =
        let
          val startRd = CivilDate.toRataDie (CivilDate.onOrAfterWeekday (firstD, w))
          fun step (rd, a) =
            if rd > lastRd then a else step (rd + 7, rd :: a)
        in
          step (startRd, acc)
        end
      fun oneEntry ({nth = NONE, weekday = w}, acc) = allOfWeekday (w, acc)
        | oneEntry ({nth = SOME n, weekday = w}, acc) =
            if n > 0 then
              let
                val rd = CivilDate.toRataDie (CivilDate.onOrAfterWeekday (firstD, w)) + (n - 1) * 7
              in
                if rd <= lastRd then rd :: acc else acc
              end
            else
              let
                val rd = CivilDate.toRataDie (CivilDate.onOrBeforeWeekday (lastD, w)) + (n + 1) * 7
              in
                if rd >= firstRd then rd :: acc else acc
              end
    in
      List.foldl oneEntry [] byDay
    end

  fun expandByDayInYear (byDay : weekday_nth list, y : int) : int list =
    let
      val firstD = CivilDate.fromYmd {year = y, month = 1, day = 1}
      val lastD = CivilDate.fromYmd {year = y, month = 12, day = 31}
      val firstRd = CivilDate.toRataDie firstD
      val lastRd = CivilDate.toRataDie lastD
      fun allOfWeekday (w, acc) =
        let
          val startRd = CivilDate.toRataDie (CivilDate.onOrAfterWeekday (firstD, w))
          fun step (rd, a) =
            if rd > lastRd then a else step (rd + 7, rd :: a)
        in
          step (startRd, acc)
        end
      fun oneEntry ({nth = NONE, weekday = w}, acc) = allOfWeekday (w, acc)
        | oneEntry ({nth = SOME n, weekday = w}, acc) =
            if n > 0 then
              let
                val rd = CivilDate.toRataDie (CivilDate.onOrAfterWeekday (firstD, w)) + (n - 1) * 7
              in
                if rd <= lastRd then rd :: acc else acc
              end
            else
              let
                val rd = CivilDate.toRataDie (CivilDate.onOrBeforeWeekday (lastD, w)) + (n + 1) * 7
              in
                if rd >= firstRd then rd :: acc else acc
              end
    in
      List.foldl oneEntry [] byDay
    end

  fun intersectSortedInts ([], _) = []
    | intersectSortedInts (_, []) = []
    | intersectSortedInts (x :: xr, y :: yr) =
        if x < y then intersectSortedInts (xr, y :: yr)
        else if y < x then intersectSortedInts (x :: xr, yr)
        else x :: intersectSortedInts (xr, yr)

  fun applyBySetPos (bySetPos : int list, sortedRds : int list) : int list =
    if List.null bySetPos orelse List.null sortedRds then sortedRds
    else
      let
        val vec = Vector.fromList sortedRds
        val len = Vector.length vec
        fun pick ([], acc) = sortDedupInts acc
          | pick (p :: rest, acc) =
              let
                val idx = if p > 0 then p - 1 else len + p
              in
                if idx >= 0 andalso idx < len then
                  pick (rest, Vector.sub (vec, idx) :: acc)
                else
                  pick (rest, acc)
              end
      in
        pick (bySetPos, [])
      end

  fun compareWeekdayNth ({nth = n1, weekday = w1} : weekday_nth, {nth = n2, weekday = w2} : weekday_nth) =
    let
      val cW = Int.compare (CivilDate.weekdayToIso w1, CivilDate.weekdayToIso w2)
    in
      if cW <> EQUAL then cW
      else
        case (n1, n2) of
          (NONE, NONE) => EQUAL
        | (NONE, SOME _) => LESS
        | (SOME _, NONE) => GREATER
        | (SOME a, SOME b) => Int.compare (a, b)
    end

  fun dedupWeekdayNth xs = ListSort.sortUnique compareWeekdayNth xs

  (* Expand period `k` (0-based) for `sched`, returning `NONE` if period `k`
     lies beyond `CivilDate.maxDate`, or `SOME (periodMinRd, periodCandidates)`. *)
  fun periodCandidates (dtStart : CivilDate.t, {freq, interval, wkst, byMonth = rawByMonth, byMonthDay = rawByMonthDay, byDay = rawByDay, bySetPos = rawBySetPos, ...} : rrule) =
    let
      val byMonth = sortDedupInts rawByMonth
      val byMonthDay = sortDedupInts rawByMonthDay
      val byDay = dedupWeekdayNth rawByDay
      val bySetPos = sortDedupInts rawBySetPos
      val dtStartRd = CivilDate.toRataDie dtStart
      val {year = sy, month = sm, day = sd} = CivilDate.toYmd dtStart
      val sw = CivilDate.weekday dtStart
      val ivBig = IntInf.fromInt interval
      val weekOffset = (CivilDate.weekdayToIso sw - CivilDate.weekdayToIso wkst) mod 7
      val week0StartBig = IntInf.- (IntInf.fromInt dtStartRd, IntInf.fromInt weekOffset)
      val baseMonthsBig = IntInf.+ (IntInf.* (IntInf.fromInt sy, twelveBig), IntInf.fromInt (sm - 1))
      val syBig = IntInf.fromInt sy

      fun forPeriod (k : int) : (int * int list) option =
        let
          val kBig = IntInf.fromInt k
        in
          case freq of
            Daily =>
              let
                val rdBig = IntInf.+ (IntInf.fromInt dtStartRd, IntInf.* (kBig, ivBig))
              in
                if IntInf.> (rdBig, maxRdBig) orelse IntInf.< (rdBig, minRdBig) then NONE
                else
                  let
                    val rd = IntInf.toInt rdBig
                    val d = CivilDate.fromRataDie rd
                    val {year = y, month = m, day = day} = CivilDate.toYmd d
                    val okMonth = List.null byMonth orelse intListHas (byMonth, m)
                    val okDay = List.null byMonthDay orelse matchesByMonthDay (byMonthDay, y, m, day)
                    val okWd = List.null byDay orelse weekdayListHas (byDay, CivilDate.weekday d)
                    val cands = if okMonth andalso okDay andalso okWd then [rd] else []
                  in
                    SOME (rd, applyBySetPos (bySetPos, cands))
                  end
              end
          | Weekly =>
              let
                val wsBig = IntInf.+ (week0StartBig, IntInf.* (IntInf.* (kBig, ivBig), sevenBig))
              in
                if IntInf.> (wsBig, maxRdBig) then NONE
                else
                  let
                    val ws =
                      if IntInf.< (wsBig, minRdBig) then minRd
                      else IntInf.toInt wsBig
                    val rawRds =
                      if List.null byDay then
                        let
                          val rBig = IntInf.+ (wsBig, IntInf.fromInt weekOffset)
                        in
                          if IntInf.>= (rBig, minRdBig) andalso IntInf.<= (rBig, maxRdBig) then
                            [IntInf.toInt rBig]
                          else []
                        end
                      else
                        let
                          fun scanWeek (off, acc) =
                            if off >= 7 then acc
                            else
                              let
                                val rBig = IntInf.+ (wsBig, IntInf.fromInt off)
                              in
                                if IntInf.< (rBig, minRdBig) orelse IntInf.> (rBig, maxRdBig) then
                                  scanWeek (off + 1, acc)
                                else
                                  let
                                    val rd = IntInf.toInt rBig
                                    val w = CivilDate.weekday (CivilDate.fromRataDie rd)
                                  in
                                    if weekdayListHas (byDay, w) then scanWeek (off + 1, rd :: acc)
                                    else scanWeek (off + 1, acc)
                                  end
                              end
                        in
                          scanWeek (0, [])
                        end
                    val filtered =
                      List.filter (fn rd =>
                        let
                          val {year = y, month = m, day = day} = CivilDate.toYmd (CivilDate.fromRataDie rd)
                          val okM = List.null byMonth orelse intListHas (byMonth, m)
                          val okD = List.null byMonthDay orelse matchesByMonthDay (byMonthDay, y, m, day)
                        in
                          okM andalso okD
                        end) rawRds
                    val sorted = sortDedupInts filtered
                  in
                    SOME (ws, applyBySetPos (bySetPos, sorted))
                  end
              end
          | Monthly =>
              let
                val tmBig = IntInf.+ (baseMonthsBig, IntInf.* (kBig, ivBig))
                val (yBig, m0Big) = IntInf.divMod (tmBig, twelveBig)
              in
                if IntInf.> (yBig, maxYearBig) orelse IntInf.< (yBig, minYearBig) then NONE
                else
                  let
                    val y = IntInf.toInt yBig
                    val m = IntInf.toInt m0Big + 1
                    val pMin = CivilDate.toRataDie (CivilDate.fromYmd {year = y, month = m, day = 1})
                  in
                    if not (List.null byMonth) andalso not (intListHas (byMonth, m)) then
                      SOME (pMin, [])
                    else
                      let
                        val rawSorted =
                          case (List.null byMonthDay, List.null byDay) of
                            (true, true) =>
                              if sd <= CivilDate.daysInMonth (y, m) then
                                [CivilDate.toRataDie (CivilDate.fromYmd {year = y, month = m, day = sd})]
                              else []
                          | (false, true) =>
                              sortDedupInts (expandByMonthDayInMonth (byMonthDay, y, m))
                          | (true, false) =>
                              sortDedupInts (expandByDayInMonth (byDay, y, m))
                          | (false, false) =>
                              intersectSortedInts (
                                sortDedupInts (expandByMonthDayInMonth (byMonthDay, y, m)),
                                sortDedupInts (expandByDayInMonth (byDay, y, m)))
                      in
                        SOME (pMin, applyBySetPos (bySetPos, rawSorted))
                      end
                  end
              end
          | Yearly =>
              let
                val yBig = IntInf.+ (syBig, IntInf.* (kBig, ivBig))
              in
                if IntInf.> (yBig, maxYearBig) orelse IntInf.< (yBig, minYearBig) then NONE
                else
                  let
                    val y = IntInf.toInt yBig
                    val pMin = CivilDate.toRataDie (CivilDate.fromYmd {year = y, month = 1, day = 1})
                    val rawRds =
                      case (List.null byMonth, List.null byMonthDay, List.null byDay) of
                        (true, true, true) =>
                          if sd <= CivilDate.daysInMonth (y, sm) then
                            [CivilDate.toRataDie (CivilDate.fromYmd {year = y, month = sm, day = sd})]
                          else []
                      | (false, true, true) =>
                          List.foldl (fn (m, acc) =>
                            if sd <= CivilDate.daysInMonth (y, m) then
                              CivilDate.toRataDie (CivilDate.fromYmd {year = y, month = m, day = sd}) :: acc
                            else acc) [] byMonth
                      | (true, false, true) =>
                          expandByMonthDayInMonth (byMonthDay, y, sm)
                      | (false, false, true) =>
                          List.foldl (fn (m, acc) => List.revAppend (expandByMonthDayInMonth (byMonthDay, y, m), acc)) [] byMonth
                      | (true, true, false) =>
                          expandByDayInYear (byDay, y)
                      | (false, true, false) =>
                          List.foldl (fn (m, acc) => List.revAppend (expandByDayInMonth (byDay, y, m), acc)) [] byMonth
                      | (true, false, false) =>
                          intersectSortedInts (
                            sortDedupInts (expandByMonthDayInMonth (byMonthDay, y, sm)),
                            sortDedupInts (expandByDayInYear (byDay, y)))
                      | (false, false, false) =>
                          List.foldl (fn (m, acc) =>
                            List.revAppend (
                              intersectSortedInts (
                                sortDedupInts (expandByMonthDayInMonth (byMonthDay, y, m)),
                                sortDedupInts (expandByDayInMonth (byDay, y, m))),
                              acc)) [] byMonth
                    val sorted = sortDedupInts rawRds
                  in
                    SOME (pMin, applyBySetPos (bySetPos, sorted))
                  end
              end
        end
    in
      forPeriod
    end

  (* Shared RRULE stream driver returning, for period k, `(pMin, keptRds, emitted', done)`
     after enforcing `>= dtStart`, `<= until`, `COUNT` (before `EXDATE`), and `EXDATE`. *)
  fun prepareSchedule (lim : limits, {dtStart, rrule, rDates, exDates} : schedule) =
    let
      val () = validateLimits lim
      val () = validateRrule rrule
      val dtStartRd = CivilDate.toRataDie dtStart
      val exVec = Vector.fromList (sortDedupInts (List.map CivilDate.toRataDie exDates))
      val cleanRDates =
        List.filter (fn rd => not (intVecMember (exVec, rd)))
          (sortDedupInts (List.map CivilDate.toRataDie rDates))
      val untilRdOpt = Option.map CivilDate.toRataDie (#until rrule)
      val countOpt = #count rrule
      val rruleEmpty =
        (case countOpt of SOME 0 => true | _ => false)
        orelse (case untilRdOpt of SOME u => u < dtStartRd | NONE => false)
      val genPeriod = periodCandidates (dtStart, rrule)

      fun filterPeriodBatch (cands : int list, emitted : int) : int list * int * bool =
        let
          fun go ([], em, acc) = (List.rev acc, em, false)
            | go (rd :: rest, em, acc) =
                if rd < dtStartRd then
                  go (rest, em, acc)
                else
                  case untilRdOpt of
                    SOME uRd =>
                      if rd > uRd then (List.rev acc, em, true)
                      else
                        let
                          val em' = em + 1
                          val acc' = if intVecMember (exVec, rd) then acc else rd :: acc
                        in
                          case countOpt of
                            SOME c =>
                              if em' >= c then (List.rev acc', em', true)
                              else go (rest, em', acc')
                          | NONE => go (rest, em', acc')
                        end
                  | NONE =>
                      let
                        val em' = em + 1
                        val acc' = if intVecMember (exVec, rd) then acc else rd :: acc
                      in
                        case countOpt of
                          SOME c =>
                            if em' >= c then (List.rev acc', em', true)
                            else go (rest, em', acc')
                        | NONE => go (rest, em', acc')
                      end
        in
          go (cands, emitted, [])
        end
      fun fastForwardK (targetRd : int) : int option =
        if Option.isSome countOpt orelse targetRd <= dtStartRd then
          SOME 0
        else
          let
            val ivBig = IntInf.fromInt (#interval rrule)
            val kBig =
              case #freq rrule of
                Daily =>
                  let
                    val diff = IntInf.- (IntInf.fromInt targetRd, IntInf.fromInt dtStartRd)
                  in
                    IntInf.div (IntInf.+ (diff, IntInf.- (ivBig, oneBig)), ivBig)
                  end
              | Weekly =>
                  let
                    val sw = CivilDate.weekday dtStart
                    val weekOffset = (CivilDate.weekdayToIso sw - CivilDate.weekdayToIso (#wkst rrule)) mod 7
                    val week0StartBig = IntInf.- (IntInf.fromInt dtStartRd, IntInf.fromInt weekOffset)
                    val step = IntInf.* (ivBig, sevenBig)
                    val num = IntInf.- (IntInf.- (IntInf.fromInt targetRd, sixBig), week0StartBig)
                  in
                    if IntInf.<= (num, zeroBig) then zeroBig
                    else IntInf.div (IntInf.+ (num, IntInf.- (step, oneBig)), step)
                  end
              | Monthly =>
                  let
                    val {year = sy, month = sm, ...} = CivilDate.toYmd dtStart
                    val {year = ty, month = tm, ...} = CivilDate.toYmd (CivilDate.fromRataDie targetRd)
                    val baseM = IntInf.+ (IntInf.* (IntInf.fromInt sy, twelveBig), IntInf.fromInt (sm - 1))
                    val targetM = IntInf.+ (IntInf.* (IntInf.fromInt ty, twelveBig), IntInf.fromInt (tm - 1))
                    val num = IntInf.- (targetM, baseM)
                  in
                    if IntInf.<= (num, zeroBig) then zeroBig
                    else IntInf.div (IntInf.+ (num, IntInf.- (ivBig, oneBig)), ivBig)
                  end
              | Yearly =>
                  let
                    val {year = sy, ...} = CivilDate.toYmd dtStart
                    val {year = ty, ...} = CivilDate.toYmd (CivilDate.fromRataDie targetRd)
                    val num = IntInf.- (IntInf.fromInt ty, IntInf.fromInt sy)
                  in
                    if IntInf.<= (num, zeroBig) then zeroBig
                    else IntInf.div (IntInf.+ (num, IntInf.- (ivBig, oneBig)), ivBig)
                  end
          in
            SOME (IntInf.toInt kBig) handle Overflow => NONE
          end
    in
      {
        dtStartRd = dtStartRd,
        cleanRDates = cleanRDates,
        untilRdOpt = untilRdOpt,
        rruleEmpty = rruleEmpty,
        genPeriod = genPeriod,
        filterPeriodBatch = filterPeriodBatch,
        fastForwardK = fastForwardK
      }
    end

  (* ---- Public Schedule Iterators ---- *)

  fun occurrencesBetween (lim as {maxResults, maxSteps}) (sched : schedule, range : DateRange.t) : CivilDate.t list =
    let
      val prep = prepareSchedule (lim, sched)
    in
      case DateRange.bounds range of
        NONE => []
      | SOME {first, last} =>
          let
            val fRd = CivilDate.toRataDie first
            val lRd = CivilDate.toRataDie last
            val rInRange = List.filter (fn rd => rd >= fRd andalso rd <= lRd) (#cleanRDates prep)
            val rruleHits =
              if #rruleEmpty prep orelse lRd < #dtStartRd prep then []
              else
                case (#fastForwardK prep) fRd of
                  NONE => []
                | SOME k0 =>
                    let
                      fun loop (k, steps, emitted, hitCount, acc) =
                        case (#genPeriod prep) k of
                          NONE => List.rev acc
                        | SOME (pMin, rawCands) =>
                            let
                              val pastUntil =
                                case #untilRdOpt prep of
                                  SOME uRd => pMin > uRd
                                | NONE => false
                            in
                              if pMin > lRd orelse pastUntil then List.rev acc
                              else if steps + 1 > maxSteps then
                                recErr ("occurrencesBetween: exceeded maxSteps (" ^ intToAscii maxSteps ^ ")")
                              else
                                let
                                  val (batch, emitted', done) = (#filterPeriodBatch prep) (rawCands, emitted)
                                  fun takeInRange ([], hc, a) = (hc, a)
                                    | takeInRange (rd :: rest, hc, a) =
                                        if rd < fRd then takeInRange (rest, hc, a)
                                        else if rd > lRd then (hc, a)
                                        else if hc + 1 > maxResults then
                                          recErr ("occurrencesBetween: exceeded maxResults (" ^ intToAscii maxResults ^ ")")
                                        else takeInRange (rest, hc + 1, rd :: a)
                                  val (hitCount', acc') = takeInRange (batch, hitCount, acc)
                                in
                                  if done then List.rev acc'
                                  else loop (k + 1, steps + 1, emitted', hitCount', acc')
                                end
                            end
                    in
                      loop (k0, 0, 0, 0, [])
                    end
            val merged = mergeSortedDedupInts (rruleHits, rInRange)
          in
            if List.length merged > maxResults then
              recErr ("occurrencesBetween: exceeded maxResults (" ^ intToAscii maxResults ^ ")")
            else
              List.map CivilDate.fromRataDie merged
          end
    end

  fun takeOccurrences (lim as {maxResults, maxSteps}) (sched : schedule, n : int) : CivilDate.t list =
    let
      val prep = prepareSchedule (lim, sched)
      val () = if n < 0 then recErr ("takeOccurrences: n must be non-negative, got " ^ intToAscii n) else ()
    in
      if n = 0 then []
      else
        let
          val dtStartRd = #dtStartRd prep
          val initR = List.filter (fn rd => rd >= dtStartRd) (#cleanRDates prep)

          fun emitOne (rd : int, acc : int list, cnt : int) : int list * int =
            case acc of
              h :: _ =>
                if h = rd then (acc, cnt)
                else if cnt + 1 > maxResults then
                  recErr ("takeOccurrences: exceeded maxResults (" ^ intToAscii maxResults ^ ")")
                else (rd :: acc, cnt + 1)
            | [] =>
                if cnt + 1 > maxResults then
                  recErr ("takeOccurrences: exceeded maxResults (" ^ intToAscii maxResults ^ ")")
                else ([rd], cnt + 1)

          fun drainRBefore (boundRd : int, remR : int list, acc : int list, cnt : int) : int list * int list * int =
            if cnt >= n then (remR, acc, cnt)
            else
              case remR of
                [] => ([], acc, cnt)
              | r :: rest =>
                  if r < boundRd then
                    let
                      val (acc', cnt') = emitOne (r, acc, cnt)
                    in
                      drainRBefore (boundRd, rest, acc', cnt')
                    end
                  else (remR, acc, cnt)

          fun drainAllR (remR : int list, acc : int list, cnt : int) : int list =
            if cnt >= n then List.rev acc
            else
              case remR of
                [] => List.rev acc
              | r :: rest =>
                  let
                    val (acc', cnt') = emitOne (r, acc, cnt)
                  in
                    drainAllR (rest, acc', cnt')
                  end

          fun mergeBatch ([], remR, acc, cnt) = (remR, acc, cnt)
            | mergeBatch (rd :: rest, remR, acc, cnt) =
                if cnt >= n then (remR, acc, cnt)
                else
                  let
                    val (remR1, acc1, cnt1) = drainRBefore (rd, remR, acc, cnt)
                  in
                    if cnt1 >= n then (remR1, acc1, cnt1)
                    else
                      let
                        val (acc2, cnt2) = emitOne (rd, acc1, cnt1)
                      in
                        mergeBatch (rest, remR1, acc2, cnt2)
                      end
                  end

          fun loop (k, steps, emitted, remR, acc, cnt) =
            if cnt >= n then List.rev acc
            else if #rruleEmpty prep then drainAllR (remR, acc, cnt)
            else
              case (#genPeriod prep) k of
                NONE => drainAllR (remR, acc, cnt)
              | SOME (pMin, rawCands) =>
                  let
                    val pastUntil =
                      case #untilRdOpt prep of
                        SOME uRd => pMin > uRd
                      | NONE => false
                  in
                    if pastUntil then drainAllR (remR, acc, cnt)
                    else
                      let
                        val (remR0, acc0, cnt0) = drainRBefore (pMin, remR, acc, cnt)
                      in
                        if cnt0 >= n then List.rev acc0
                        else if steps + 1 > maxSteps then
                          recErr ("takeOccurrences: exceeded maxSteps (" ^ intToAscii maxSteps ^ ")")
                        else
                          let
                            val (batch, emitted', done) = (#filterPeriodBatch prep) (rawCands, emitted)
                            val (remR1, acc1, cnt1) = mergeBatch (batch, remR0, acc0, cnt0)
                          in
                            if cnt1 >= n then List.rev acc1
                            else if done then drainAllR (remR1, acc1, cnt1)
                            else loop (k + 1, steps + 1, emitted', remR1, acc1, cnt1)
                          end
                      end
                  end
        in
          List.map CivilDate.fromRataDie (loop (0, 0, 0, initR, [], 0))
        end
    end

  fun nextAfter (lim as {maxSteps, ...}) (sched : schedule, d : CivilDate.t) : CivilDate.t option =
    let
      val prep = prepareSchedule (lim, sched)
      val afterRd = CivilDate.toRataDie d
      val remR = List.filter (fn rd => rd > afterRd) (#cleanRDates prep)
      val firstROpt = case remR of [] => NONE | r :: _ => SOME r

      fun finishWithR () = Option.map CivilDate.fromRataDie firstROpt

      fun findFirstAfter [] = NONE
        | findFirstAfter (rd :: rest) =
            if rd > afterRd then SOME rd else findFirstAfter rest

      fun loop (k, steps, emitted) =
        if #rruleEmpty prep then finishWithR ()
        else
          case (#genPeriod prep) k of
            NONE => finishWithR ()
          | SOME (pMin, rawCands) =>
              let
                val pastUntil =
                  case #untilRdOpt prep of
                    SOME uRd => pMin > uRd
                  | NONE => false
              in
                if pastUntil then finishWithR ()
                else
                  case firstROpt of
                    SOME rHead =>
                      if rHead < pMin then SOME (CivilDate.fromRataDie rHead)
                      else if steps + 1 > maxSteps then
                        recErr ("nextAfter: exceeded maxSteps (" ^ intToAscii maxSteps ^ ")")
                      else
                        let
                          val (batch, emitted', done) = (#filterPeriodBatch prep) (rawCands, emitted)
                        in
                          case findFirstAfter batch of
                            SOME x =>
                              SOME (CivilDate.fromRataDie (Int.min (x, rHead)))
                          | NONE =>
                              if done then SOME (CivilDate.fromRataDie rHead)
                              else loop (k + 1, steps + 1, emitted')
                        end
                  | NONE =>
                      if steps + 1 > maxSteps then
                        recErr ("nextAfter: exceeded maxSteps (" ^ intToAscii maxSteps ^ ")")
                      else
                        let
                          val (batch, emitted', done) = (#filterPeriodBatch prep) (rawCands, emitted)
                        in
                          case findFirstAfter batch of
                            SOME x => SOME (CivilDate.fromRataDie x)
                          | NONE =>
                              if done then NONE
                              else loop (k + 1, steps + 1, emitted')
                        end
              end
    in
      if afterRd >= maxRd then NONE
      else
        case (#fastForwardK prep) (afterRd + 1) of
          NONE => finishWithR ()
        | SOME k0 => loop (k0, 0, 0)
    end
end
