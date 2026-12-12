(* Standalone Rune-only example: Multi-calendar conversions, CLDR / strftime /
   RFC 9557 IXDTF formatting and TimeZone DST transitions, and chronological
   pivot-table aggregation across Gregorian, Retail 4-4-5 Fiscal, Hebrew
   (including leap-year Adar I -> Adar II), and Islamic calendars.
   Supports optional --out DIR (or --out=DIR) and -h/--help. *)
structure MultiCalendarPivotExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("multi_calendar_pivot failed: " ^ msg)

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun ymd (y : int, m : int, d : int) : CivilDate.t =
    CivilDate.fromYmd {year = y, month = m, day = d}

  fun hms (h : int, m : int, s : int) : TimeOfDay.t =
    TimeOfDay.fromHms {hour = h, minute = m, second = s}

  fun fmt2 (x : real) : string =
    if not (Real.isFinite x) then
      if x > 0.0 then "inf" else if x < 0.0 then "-inf" else "nan"
    else if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME 2)) (~x)
    else Real.fmt (StringCvt.FIX (SOME 2)) x

  fun padLeft (w : int, s : string) : string =
    let val n = String.size s
    in if n >= w then s else CharVector.tabulate (w - n, fn _ => #" ") ^ s end

  fun padRight (w : int, s : string) : string =
    let val n = String.size s
    in if n >= w then s else s ^ CharVector.tabulate (w - n, fn _ => #" ") end

  fun csvEscape (s : string) : string =
    let
      val needsQuote =
        CharVector.exists (fn c => c = #"," orelse c = #"\"" orelse c = #"\n" orelse c = #"\r") s
    in
      if not needsQuote then s
      else "\"" ^ String.translate (fn #"\"" => "\"\"" | c => str c) s ^ "\""
    end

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

  fun jpEraName (e : CalendarSystem.japanese_era) : string =
    case e of
      CalendarSystem.PreMeiji => "Pre-Meiji"
    | CalendarSystem.Meiji => "Meiji"
    | CalendarSystem.Taisho => "Taisho"
    | CalendarSystem.Showa => "Showa"
    | CalendarSystem.Heisei => "Heisei"
    | CalendarSystem.Reiwa => "Reiwa"

  type sale_tx = {
    region : string,
    units : int,
    revenue : real
  }

  type bucket_summary = {
    txCount : int,
    units : int,
    totalRev : real,
    emeaRev : real,
    amerRev : real,
    apacRev : real
  }

  val emptySummary : bucket_summary = {
    txCount = 0,
    units = 0,
    totalRev = 0.0,
    emeaRev = 0.0,
    amerRev = 0.0,
    apacRev = 0.0
  }

  fun reduceSales (obs : sale_tx CalendarSeries.timed vector) : bucket_summary =
    Vector.foldl
      (fn ({value = {region, units, revenue}, ...}, acc : bucket_summary) =>
        {
          txCount = #txCount acc + 1,
          units = #units acc + units,
          totalRev = #totalRev acc + revenue,
          emeaRev = #emeaRev acc + (if region = "EMEA" then revenue else 0.0),
          amerRev = #amerRev acc + (if region = "AMER" then revenue else 0.0),
          apacRev = #apacRev acc + (if region = "APAC" then revenue else 0.0)
        })
      emptySummary
      obs

  fun sumPivotRev (v : (CalendarSystem.bucket * bucket_summary) vector) : real =
    Vector.foldl (fn ((_, s), acc) => acc + #totalRev s) 0.0 v

  fun countEmptyBuckets (v : (CalendarSystem.bucket * bucket_summary) vector) : int =
    Vector.foldl (fn ((_, s), acc) => if #txCount s = 0 then acc + 1 else acc) 0 v

  fun allStrictlyAdjacent (v : (CalendarSystem.bucket * 'a) vector) : bool =
    let
      val n = Vector.length v
      fun lp i =
        if i + 1 >= n then true
        else
          let
            val b1 = #1 (Vector.sub (v, i))
            val b2 = #1 (Vector.sub (v, i + 1))
            val r1 = CalendarSystem.bucketRange b1
            val r2 = CalendarSystem.bucketRange b2
          in
            CalendarSystem.compareBucket (b1, b2) = LESS
            andalso DateRange.adjacent (r1, r2)
            andalso lp (i + 1)
          end
    in
      lp 0
    end

  fun rangeBoundsIso (r : DateRange.t) : string * string =
    case DateRange.bounds r of
      NONE => ("", "")
    | SOME {first, last} => (CalendarFormat.toIsoDate first, CalendarFormat.toIsoDate last)

  (* Deterministic 2-year (2024-2025) multi-region transaction dataset.
     Intentionally pauses transactions during 2024-07-04..2024-08-28 so that
     fillMissingBuckets demonstrates zero-filled gap insertion across Hebrew
     and Islamic monthly pivots while retaining active sales in both Hebrew
     Adar I 5784 and Adar II 5784. *)
  fun buildDataset () : sale_tx CalendarSeries.timed vector =
    let
      val startD = ymd (2024, 1, 2)
      val endD = ymd (2025, 12, 30)
      val pauseRange = DateRange.closed (ymd (2024, 7, 4), ymd (2024, 8, 28))
      val regions = Vector.fromList ["EMEA", "AMER", "APAC"]
      val spanDays = CivilDate.diffDays (startD, endD)
      fun collect (offset, seq, acc) =
        if offset > spanDays then Vector.fromList (List.rev acc)
        else
          let
            val d = CivilDate.addDays (startD, offset)
          in
            if DateRange.contains (pauseRange, d) then
              collect (offset + 5, seq + 1, acc)
            else
              let
                val {month, day, ...} = CivilDate.toYmd d
                val reg = Vector.sub (regions, seq mod 3)
                val seasonal =
                  if month = 11 orelse month = 12 then 1.35
                  else if month = 2 orelse month = 3 then 1.10
                  else 1.00
                val regFactor =
                  if reg = "AMER" then 1.25
                  else if reg = "EMEA" then 1.15
                  else 0.95
                val units = 8 + ((seq * 7 + day * 3) mod 25)
                val unitPrice = 42.0 + Real.fromInt ((seq * 11 + month * 5) mod 19) * 1.5
                val rev = Real.fromInt units * unitPrice * seasonal * regFactor
                (* Round revenue to cents for clean exact reporting. *)
                val revCents = Real.fromInt (Real.round (rev * 100.0)) / 100.0
                val tx : sale_tx CalendarSeries.timed = {
                  date = d,
                  value = {region = reg, units = units, revenue = revCents}
                }
              in
                collect (offset + 5, seq + 1, tx :: acc)
              end
          end
    in
      collect (0, 0, [])
    end

  fun formatPivotSection
        (title : string,
         calTag : string,
         grainTag : string,
         labelPat : CalendarFormat.pattern,
         rows : (CalendarSystem.bucket * bucket_summary) vector)
        : string * string list =
    let
      val loc = CalendarFormat.enUsLocale
      val header =
        "## " ^ title ^ "\n\n" ^
        "| Bucket | Date Span | Tx | Units | Total Rev | EMEA | AMER | APAC |\n" ^
        "|---|---|---:|---:|---:|---:|---:|---:|\n"
      fun oneRow (b, s : bucket_summary) =
        let
          val lbl = CalendarFormat.formatBucket (loc, labelPat) b
          val (fIso, lIso) = rangeBoundsIso (CalendarSystem.bucketRange b)
          val mdLine =
            "| " ^ padRight (20, lbl) ^
            " | " ^ fIso ^ ".." ^ lIso ^
            " | " ^ padLeft (3, Int.toString (#txCount s)) ^
            " | " ^ padLeft (5, Int.toString (#units s)) ^
            " | " ^ padLeft (10, fmt2 (#totalRev s)) ^
            " | " ^ padLeft (9, fmt2 (#emeaRev s)) ^
            " | " ^ padLeft (9, fmt2 (#amerRev s)) ^
            " | " ^ padLeft (9, fmt2 (#apacRev s)) ^ " |\n"
          val csvLine =
            String.concatWith "," [
              csvEscape calTag,
              csvEscape grainTag,
              csvEscape lbl,
              fIso,
              lIso,
              Int.toString (#txCount s),
              Int.toString (#units s),
              fmt2 (#totalRev s),
              fmt2 (#emeaRev s),
              fmt2 (#amerRev s),
              fmt2 (#apacRev s)
            ] ^ "\n"
        in
          (mdLine, csvLine)
        end
      val pairs = Vector.foldr (fn (r, acc) => oneRow r :: acc) [] rows
      val mdBody = String.concat (List.map #1 pairs)
      val csvLines = List.map #2 pairs
    in
      (header ^ mdBody ^ "\n", csvLines)
    end

  fun runExample (outOpt : string option) : unit =
    let
      val loc = CalendarFormat.enUsLocale
      val retail445 = CalendarSystem.Fiscal (CalendarSystem.FiscalRetail445 {
        pattern = (4, 4, 5),
        endMonth = 1,
        lastWeekday = CivilDate.Sat
      })
      val papalCutover = CalendarSystem.JulianGregorian (ymd (1582, 10, 15))

      (* 1. Multi-calendar conversions across all 12 calendar families *)
      val allSystems : (string * CalendarSystem.system) list = [
        ("Gregorian", CalendarSystem.Gregorian),
        ("Julian", CalendarSystem.Julian),
        ("JulianGregorian(1582)", papalCutover),
        ("ISO-8601 Week", CalendarSystem.IsoWeek),
        ("Fiscal 4-4-5 Retail", retail445),
        ("Hebrew", CalendarSystem.Hebrew),
        ("Islamic Tabular Civil", CalendarSystem.IslamicTabularCivil),
        ("Islamic Tabular Astro", CalendarSystem.IslamicTabularAstro),
        ("Islamic Umm al-Qura", CalendarSystem.IslamicUmmAlQura),
        ("Persian Astro", CalendarSystem.PersianAstro),
        ("Persian Arithmetic", CalendarSystem.PersianArithmetic),
        ("Chinese Lunisolar", CalendarSystem.Chinese),
        ("Coptic", CalendarSystem.Coptic),
        ("Ethiopic", CalendarSystem.Ethiopic),
        ("Indian Saka", CalendarSystem.IndianCivil),
        ("Japanese Imperial", CalendarSystem.Japanese)
      ]

      val refDate = ymd (2026, 12, 8)
      val hebAdar1Date = CalendarSystem.toCivilDate {
        system = CalendarSystem.Hebrew, era = 1, year = 5784,
        month = 12, isLeapMonth = false, day = 14
      }
      val hebAdar2Date = CalendarSystem.toCivilDate {
        system = CalendarSystem.Hebrew, era = 1, year = 5784,
        month = 13, isLeapMonth = true, day = 14
      }
      val cnLeapDate = ymd (2023, 3, 22)   (* Chinese Cycle 78 Year 40, Leap Month 2 Day 1 *)
      val jpHeiseiEnd = ymd (2019, 4, 30)  (* Heisei 31 *)
      val jpReiwaStart = ymd (2019, 5, 1)  (* Reiwa 1 *)

      (* Verify lossless round-trip on milestone dates + 104 weekly dates across 2024..2025 *)
      val sampleDates =
        [refDate, hebAdar1Date, hebAdar2Date, cnLeapDate, jpHeiseiEnd, jpReiwaStart]
        @ List.tabulate (104, fn k => CivilDate.addDays (ymd (2024, 1, 1), k * 7))

      fun verifySystem (_, sys) =
        let
          val idOk = CalendarSystem.systemFromId (CalendarSystem.systemId sys) = SOME sys
          val rtOk =
            List.all (fn d =>
              let
                val cd = CalendarSystem.fromCivilDate sys d
                val dBack = CalendarSystem.toCivilDate cd
                val cdBack = CalendarSystem.fromCivilDate sys dBack
              in
                dBack = d andalso cdBack = cd andalso CalendarSystem.isValidCalDate cd
              end) sampleDates
        in
          idOk andalso rtOk
        end

      val () = need (List.all verifySystem allSystems,
                     "lossless multi-calendar round-trip failed")
      val roundTripCount = List.length allSystems * List.length sampleDates

      (* Verify Hebrew leap-year Adar I / Adar II, Chinese 60-year stem-branch & leap month,
         and Japanese Heisei / Reiwa eras. *)
      val patEraLong = CalendarFormat.compileCldr "GGGG y MMMM d"
      val patQuarter = CalendarFormat.compileCldr "yyyy-'Q'Q"
      val patStrftime = CalendarFormat.compileStrftime "%Y-%m-%d %H:%M:%S %z"

      val hebAdar1Cd = CalendarSystem.fromCivilDate CalendarSystem.Hebrew hebAdar1Date
      val hebAdar2Cd = CalendarSystem.fromCivilDate CalendarSystem.Hebrew hebAdar2Date
      val () = need (CalendarSystem.isLeapYear (CalendarSystem.Hebrew, 1, 5784)
                     andalso CalendarSystem.monthsInYear (CalendarSystem.Hebrew, 1, 5784) = 13
                     andalso #month hebAdar1Cd = 12 andalso not (#isLeapMonth hebAdar1Cd)
                     andalso #month hebAdar2Cd = 13 andalso #isLeapMonth hebAdar2Cd,
                     "Hebrew 5784 leap-year Adar I / Adar II check failed")
      val hebAdar1Fmt = CalendarFormat.formatCalDate (loc, patEraLong) hebAdar1Cd
      val hebAdar2Fmt = CalendarFormat.formatCalDate (loc, patEraLong) hebAdar2Cd
      val () = need (hebAdar1Fmt = "AM 5784 Adar I 14" andalso hebAdar2Fmt = "AM 5784 Adar II 14",
                     "Hebrew Adar I / Adar II CLDR format mismatch")

      val cnLeapCd = CalendarSystem.fromCivilDate CalendarSystem.Chinese cnLeapDate
      val cnSbLeap = CalendarSystem.chineseStemBranchOf cnLeapDate
      val cnSbRef = CalendarSystem.chineseStemBranchOf refDate
      val () = need (#isLeapMonth cnLeapCd
                     andalso #month cnLeapCd = 2 andalso #day cnLeapCd = 1
                     andalso #cycle cnSbLeap = 78 andalso #yearInCycle cnSbLeap = 40
                     andalso #stem cnSbLeap >= 1 andalso #stem cnSbLeap <= 10
                     andalso #branch cnSbLeap >= 1 andalso #branch cnSbLeap <= 12
                     andalso #yearInCycle cnSbRef = 43,
                     "Chinese lunisolar stem-branch and leap-month check failed")

      val (jpEraH, jpYrH) = CalendarSystem.japaneseEraOf jpHeiseiEnd
      val (jpEraR1, jpYrR1) = CalendarSystem.japaneseEraOf jpReiwaStart
      val (jpEraR8, jpYrR8) = CalendarSystem.japaneseEraOf refDate
      val () = need (jpEraH = CalendarSystem.Heisei andalso jpYrH = 31
                     andalso jpEraR1 = CalendarSystem.Reiwa andalso jpYrR1 = 1
                     andalso jpEraR8 = CalendarSystem.Reiwa andalso jpYrR8 = 8,
                     "Japanese Heisei / Reiwa era transition check failed")
      val jpHeiseiFmt =
        CalendarFormat.formatCalDate (loc, patEraLong)
          (CalendarSystem.fromCivilDate CalendarSystem.Japanese jpHeiseiEnd)
      val jpReiwaFmt =
        CalendarFormat.formatCalDate (loc, patEraLong)
          (CalendarSystem.fromCivilDate CalendarSystem.Japanese refDate)
      val () = need (jpHeiseiFmt = "Heisei 31 April 30" andalso jpReiwaFmt = "Reiwa 8 December 8",
                     "Japanese era CLDR format mismatch")

      (* 2. CalendarFormat CLDR, strftime, RFC 9557 IXDTF & TimeZone DST transitions *)
      val qFmt = CalendarFormat.formatCivilDate (loc, patQuarter) refDate
      val () = need (qFmt = "2026-Q4", "CLDR yyyy-'Q'Q format mismatch")
      val patFullCldr = CalendarFormat.compileCldr "EEEE, MMMM d, yyyy G"
      val refFullCldr = CalendarFormat.formatCivilDate (loc, patFullCldr) refDate
      val () = need (CalendarFormat.parseCivilDate (loc, patFullCldr) refFullCldr = refDate,
                     "CLDR parseCivilDate round-trip failed")

      val tzCache = TimeZone.defaultCache ()
      val iers = DateTime.defaultIersLeapTable
      val ixdtfInput = "2026-12-08T09:30:00+01:00[Europe/Amsterdam][u-ca=hebrew]"
      val parsed9557 = CalendarFormat.fromRfc9557 {
        cache = tzCache,
        leapMode = DateTime.ValidateIersTable,
        leapTable = iers,
        offsetConflict = TimeZone.OffsetReject,
        disambiguation = TimeZone.DisambiguateCompatible
      } ixdtfInput
      val ixdtfRoundTrip = CalendarFormat.toRfc9557 {
        zoned = #zoned parsed9557,
        calendar = #calendar parsed9557
      }
      val () = need (ixdtfRoundTrip = ixdtfInput
                     andalso #calendar parsed9557 = SOME CalendarSystem.Hebrew
                     andalso TimeZone.name (#zone (#zoned parsed9557)) = "Europe/Amsterdam",
                     "RFC 9557 IXDTF round-trip failed")

      val zAms = #zoned parsed9557
      val strfFormatted = CalendarFormat.formatZoned (loc, patStrftime) zAms
      val () = need (strfFormatted = "2026-12-08 09:30:00 +0100",
                     "strftime %Y-%m-%d %H:%M:%S %z mismatch")
      val zStrfParsed = CalendarFormat.parseZoned {
        locale = loc,
        pattern = patStrftime,
        cache = tzCache,
        leapMode = DateTime.RejectLeapSecond,
        leapTable = iers,
        disambiguation = TimeZone.DisambiguateCompatible
      } strfFormatted
      val () = need (#instant zStrfParsed = #instant zAms
                     andalso #offsetSec (#info zStrfParsed) = 3600,
                     "strftime parseZoned round-trip failed")

      (* TimeZone DST transitions in Europe/Amsterdam (2026) *)
      val tzAms = TimeZone.load (tzCache, "Europe/Amsterdam")
      val gapPlain = DateTime.makePlain (ymd (2026, 3, 29), hms (2, 30, 0))
      val foldPlain = DateTime.makePlain (ymd (2026, 10, 25), hms (2, 30, 0))
      val gapSec =
        case TimeZone.lookupLocal (tzAms, gapPlain) of
          TimeZone.SkippedGap {gapSeconds, ...} => gapSeconds
        | _ => raise Fail "expected SkippedGap for 2026-03-29T02:30:00 in Europe/Amsterdam"
      val () = need (gapSec = 3600, "expected 3600s spring-forward gap")
      val zGapCompat = TimeZone.resolveLocal TimeZone.DisambiguateCompatible (tzAms, gapPlain)
      val zGapEarly = TimeZone.resolveLocal TimeZone.DisambiguateEarlier (tzAms, gapPlain)
      val gapRejected =
        (ignore (TimeZone.resolveLocal TimeZone.DisambiguateReject (tzAms, gapPlain)); false)
        handle TimeZone.TimeZoneError _ => true
      val () = need (gapRejected
                     andalso #localPlain zGapCompat = DateTime.makePlain (ymd (2026, 3, 29), hms (3, 30, 0))
                     andalso #offsetSec (#info zGapCompat) = 7200
                     andalso #localPlain zGapEarly = DateTime.makePlain (ymd (2026, 3, 29), hms (1, 30, 0))
                     andalso #offsetSec (#info zGapEarly) = 3600,
                     "DST spring-forward disambiguation mismatch")

      val foldDiffSec =
        case TimeZone.lookupLocal (tzAms, foldPlain) of
          TimeZone.AmbiguousFold {earlier, later, earlierInfo, laterInfo} =>
            let
              val dSec = IntInf.toInt (IntInf.div (
                DateTime.durationToTotalNanos (DateTime.instantDiff (earlier, later)),
                IntInf.fromInt 1000000000))
            in
              need (#offsetSec earlierInfo = 7200 andalso #offsetSec laterInfo = 3600,
                    "DST fall-back fold offset mismatch");
              dSec
            end
        | _ => raise Fail "expected AmbiguousFold for 2026-10-25T02:30:00 in Europe/Amsterdam"
      val () = need (foldDiffSec = 3600, "expected 3600s fall-back fold separation")

      (* Compare civil period (+1 day = 23h elapsed across spring-forward) vs exact +86400s duration *)
      val preDst =
        TimeZone.resolveLocal TimeZone.DisambiguateCompatible
          (tzAms, DateTime.makePlain (ymd (2026, 3, 28), hms (9, 0, 0)))
      val plus1Day =
        TimeZone.zonedAddPeriod
          (CivilDate.ConstrainEndOfMonth, TimeZone.DisambiguateCompatible)
          (preDst, {years = 0, months = 0, weeks = 0, days = 1})
      val plus24h =
        TimeZone.zonedAddDuration (preDst, DateTime.durationFromSeconds (IntInf.fromInt 86400))
      val () = need (DateTime.plainTime (#localPlain plus1Day) = hms (9, 0, 0)
                     andalso DateTime.plainTime (#localPlain plus24h) = hms (10, 0, 0)
                     andalso DateTime.instantDiff (#instant preDst, #instant plus1Day)
                             = DateTime.durationFromSeconds (IntInf.fromInt 82800),
                     "zonedAddPeriod vs zonedAddDuration across DST mismatch")

      (* 3. Chronological pivot-table aggregation over 2-year multi-region dataset *)
      val dataset = buildDataset ()
      val datasetTotalRev =
        Vector.foldl (fn ({value, ...} : sale_tx CalendarSeries.timed, acc) => acc + #revenue value)
          0.0 dataset

      fun buildPivot (sys, grain) =
        let
          val sparse =
            CalendarSeries.aggregateByBucket {
              system = sys,
              grain = grain,
              reduce = reduceSales
            } dataset
          val dense =
            CalendarSeries.fillMissingBuckets {
              default = fn _ => emptySummary,
              maxBuckets = 64
            } sparse
          val () = need (allStrictlyAdjacent dense, "pivot buckets not strictly adjacent")
          val () = need (approx (0.01, sumPivotRev dense, datasetTotalRev),
                         "pivot revenue conservation violated")
        in
          dense
        end

      val gregQ = buildPivot (CalendarSystem.Gregorian, CalendarSystem.GrainQuarter)
      val fiscQ = buildPivot (retail445, CalendarSystem.GrainQuarter)
      val hebM = buildPivot (CalendarSystem.Hebrew, CalendarSystem.GrainMonth)
      val islM = buildPivot (CalendarSystem.IslamicTabularCivil, CalendarSystem.GrainMonth)

      (* Verify Hebrew pivot shows contiguous Shevat -> Adar I -> Adar II -> Nisan in 5784 *)
      fun findBucketIdx pred v =
        let
          val n = Vector.length v
          fun lp i =
            if i >= n then NONE
            else if pred (CalendarSystem.bucketParts (#1 (Vector.sub (v, i)))) then SOME i
            else lp (i + 1)
        in
          lp 0
        end

      val adar1Idx =
        findBucketIdx (fn p => #year p = 5784 andalso #index p = 12 andalso not (#isLeap p)) hebM
      val adar2Idx =
        findBucketIdx (fn p => #year p = 5784 andalso #index p = 13 andalso #isLeap p) hebM
      val nisanIdx =
        findBucketIdx (fn p => #year p = 5784 andalso #index p = 1 andalso not (#isLeap p)) hebM
      val () =
        case (adar1Idx, adar2Idx, nisanIdx) of
          (SOME i1, SOME i2, SOME i3) =>
            need (i2 = i1 + 1 andalso i3 = i2 + 1
                  andalso #txCount (#2 (Vector.sub (hebM, i1))) > 0
                  andalso #txCount (#2 (Vector.sub (hebM, i2))) > 0,
                  "Hebrew Adar I -> Adar II -> Nisan contiguity check failed")
        | _ => raise Fail "missing Hebrew 5784 Adar I / Adar II / Nisan buckets"

      val hebGaps = countEmptyBuckets hebM
      val islGaps = countEmptyBuckets islM
      val () = need (hebGaps >= 1 andalso islGaps >= 1,
                     "expected fillMissingBuckets to insert at least one gap month in Hebrew & Islamic pivots")

      (* Build Markdown summary report & CSV export *)
      val convRows =
        String.concat (List.map (fn (label, sys) =>
          let
            val cd = CalendarSystem.fromCivilDate sys refDate
            val fmt = CalendarFormat.formatCalDate (loc, patEraLong) cd
            val extra =
              case sys of
                CalendarSystem.Chinese =>
                  " (Cycle " ^ Int.toString (#cycle cnSbRef) ^
                  " Yr " ^ Int.toString (#yearInCycle cnSbRef) ^
                  ", Stem " ^ Int.toString (#stem cnSbRef) ^
                  ", Branch " ^ Int.toString (#branch cnSbRef) ^ ")"
              | CalendarSystem.Japanese =>
                  " (" ^ jpEraName jpEraR8 ^ " " ^ Int.toString jpYrR8 ^ ")"
              | _ => ""
          in
            "| " ^ padRight (21, label) ^
            " | " ^ padRight (22, CalendarSystem.systemId sys) ^
            " | " ^ fmt ^ extra ^ " |\n"
          end) allSystems)

      val patFiscalQ = CalendarFormat.compileCldr "G y-'Q'Q"
      val patMonthYear = CalendarFormat.compileCldr "MMMM y G"

      val (mdGregQ, csvGregQ) =
        formatPivotSection ("Pivot 1: Gregorian Quarters", "gregory", "quarter", patQuarter, gregQ)
      val (mdFiscQ, csvFiscQ) =
        formatPivotSection ("Pivot 2: Retail 4-4-5 Fiscal Quarters", "fiscal-445", "quarter", patFiscalQ, fiscQ)
      val (mdHebM, csvHebM) =
        formatPivotSection ("Pivot 3: Hebrew Months (Contiguous Adar I -> Adar II in 5784)", "hebrew", "month", patMonthYear, hebM)
      val (mdIslM, csvIslM) =
        formatPivotSection ("Pivot 4: Islamic Tabular Civil Months", "islamic-civil", "month", patMonthYear, islM)

      val reportText =
        "# Multi-Calendar Conversion & Chronological Pivot Report\n\n" ^
        "Reference civil date: " ^ CalendarFormat.toIsoDate refDate ^
        " (" ^ refFullCldr ^ ", " ^ qFmt ^ ")\n" ^
        "Verified round-trips: " ^ Int.toString roundTripCount ^
        " conversions across " ^ Int.toString (List.length allSystems) ^ " calendar systems\n\n" ^
        "## Multi-Calendar Conversions on " ^ CalendarFormat.toIsoDate refDate ^ "\n\n" ^
        "| Calendar System | RFC 9557 ID | CLDR (GGGG y MMMM d) |\n" ^
        "|---|---|---|\n" ^
        convRows ^ "\n" ^
        "## Special Calendar & Format Checks\n\n" ^
        "- Hebrew 5784 leap year: " ^ hebAdar1Fmt ^ " (" ^ CalendarFormat.toIsoDate hebAdar1Date ^
        ") -> " ^ hebAdar2Fmt ^ " (" ^ CalendarFormat.toIsoDate hebAdar2Date ^ ")\n" ^
        "- Chinese leap month: " ^ CalendarFormat.formatCalDate (loc, patEraLong) cnLeapCd ^
        " (" ^ CalendarFormat.toIsoDate cnLeapDate ^
        ", Stem " ^ Int.toString (#stem cnSbLeap) ^
        ", Branch " ^ Int.toString (#branch cnSbLeap) ^ ")\n" ^
        "- Japanese era boundary: " ^ jpHeiseiFmt ^ " (1989..2019) -> " ^
        CalendarFormat.formatCalDate (loc, patEraLong)
          (CalendarSystem.fromCivilDate CalendarSystem.Japanese jpReiwaStart) ^
        " (" ^ jpEraName jpEraR1 ^ " 1)\n" ^
        "- strftime (%Y-%m-%d %H:%M:%S %z): " ^ strfFormatted ^ "\n" ^
        "- RFC 9557 IXDTF round-trip: " ^ ixdtfRoundTrip ^ "\n" ^
        "- Europe/Amsterdam 2026 DST spring-forward gap: " ^ Int.toString gapSec ^
        "s (Compatible -> " ^ CalendarFormat.toIsoPlain (#localPlain zGapCompat) ^
        " " ^ #abbr (#info zGapCompat) ^ "), fall-back fold separation: " ^
        Int.toString foldDiffSec ^ "s\n\n" ^
        "## Dataset Summary\n\n" ^
        "- Observations: " ^ Int.toString (Vector.length dataset) ^
        " multi-region sales (2024-01-02..2025-12-30), total revenue: " ^ fmt2 datasetTotalRev ^ "\n" ^
        "- Gap-filled months inserted by fillMissingBuckets: Hebrew=" ^ Int.toString hebGaps ^
        ", Islamic=" ^ Int.toString islGaps ^ "\n\n" ^
        mdGregQ ^ mdFiscQ ^ mdHebM ^ mdIslM

      val csvText =
        "calendar,grain,bucket,first_date,last_date,tx_count,units,total_rev,emea_rev,amer_rev,apac_rev\n" ^
        String.concat (csvGregQ @ csvFiscQ @ csvHebM @ csvIslM)

      val (txtSz, csvSz) =
        withOutputDir (outOpt, fn dir =>
          let
            val pTxt = OS.Path.concat (dir, "multi_calendar_pivot.txt")
            val pCsv = OS.Path.concat (dir, "multi_calendar_pivot.csv")
            val () = writeText (pTxt, reportText)
            val () = writeText (pCsv, csvText)
            val s1 = Position.toInt (OS.FileSys.fileSize pTxt)
            val s2 = Position.toInt (OS.FileSys.fileSize pCsv)
            val () = need (s1 = String.size reportText andalso s2 = String.size csvText
                           andalso s1 > 0 andalso s2 > 0,
                           "output artifact size mismatch")
          in (s1, s2) end)
    in
      print "Multi-Calendar Conversion and Pivot Example\n";
      print ("  calendars: systems=" ^ Int.toString (List.length allSystems) ^
             " roundTrips=" ^ Int.toString roundTripCount ^
             " hebrew5784=(" ^ hebAdar1Fmt ^ " -> " ^ hebAdar2Fmt ^ ")" ^
             " japanese=(" ^ jpEraName jpEraH ^ " " ^ Int.toString jpYrH ^
             " -> " ^ jpEraName jpEraR8 ^ " " ^ Int.toString jpYrR8 ^ ")\n");
      print ("  formats: cldrQ=" ^ qFmt ^
             " strftime=\"" ^ strfFormatted ^ "\"" ^
             " ixdtf=" ^ ixdtfRoundTrip ^
             " dstGapSec=" ^ Int.toString gapSec ^
             " dstFoldSec=" ^ Int.toString foldDiffSec ^ "\n");
      print ("  pivots: tx=" ^ Int.toString (Vector.length dataset) ^
             " totalRev=" ^ fmt2 datasetTotalRev ^
             " gregQ=" ^ Int.toString (Vector.length gregQ) ^
             " fiscal445Q=" ^ Int.toString (Vector.length fiscQ) ^
             " hebrewM=" ^ Int.toString (Vector.length hebM) ^ "(gaps=" ^ Int.toString hebGaps ^ ")" ^
             " islamicM=" ^ Int.toString (Vector.length islM) ^ "(gaps=" ^ Int.toString islGaps ^ ")\n");
      print ("  reports: txtBytes=" ^ Int.toString txtSz ^
             " csvBytes=" ^ Int.toString csvSz ^ "\n");
      case outOpt of
        NONE => ()
      | SOME dir =>
          print ("  saved: " ^ dir ^ " (multi_calendar_pivot.txt, multi_calendar_pivot.csv)\n")
    end

  fun main () : unit =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: multi_calendar_pivot [--out DIR]\n"
    | Run outOpt => runExample outOpt
end

val () = MultiCalendarPivotExample.main ()
