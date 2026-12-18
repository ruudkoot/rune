(* Twelve human and astronomical calendar systems with lossless Rata Die
   interchange and chronologically ordered temporal buckets for pivot tables.

   Area: Mathematics, time, and finance *)
signature CALENDAR_SYSTEM =
sig
  (* Corporate fiscal year and retail 4-4-5 accounting calendar rules. *)
  datatype fiscal_kind =
      FiscalMonthly of {startMonth : int, labelByEndYear : bool} (* Monthly fiscal year starting in `startMonth` (`1..12`). *)
    | FiscalRetail445 of {
        pattern : int * int * int, (* Weekly quarter pattern such as `(4, 4, 5)`, `(4, 5, 4)`, or `(5, 4, 4)`. *)
        endMonth : int,            (* Gregorian month containing fiscal year-end (`1..12`). *)
        lastWeekday : CivilDate.weekday (* Ending weekday of the retail fiscal year. *)
      } (* 52/53-week retail accounting calendar. *)

  (* Supported human, civil, historical, fiscal, and astronomical calendar systems. *)
  datatype system =
      Gregorian                        (* Proleptic Gregorian calendar (`BCE`/`CE`). *)
    | Julian                           (* Proleptic Julian calendar (`BCE`/`CE`). *)
    | JulianGregorian of CivilDate.t   (* Historical Julian-to-Gregorian reform cutover at the first Gregorian date. *)
    | IsoWeek                          (* ISO-8601 Monday-start 52/53-week year calendar. *)
    | Fiscal of fiscal_kind            (* Corporate monthly or retail 4-4-5 fiscal calendar. *)
    | Hebrew                           (* Hebrew lunisolar calendar (Metonic cycle, Molad, and four Dehiyyot). *)
    | IslamicTabularCivil              (* Islamic tabular civil calendar (Type IIa Friday epoch `622-07-16` Julian). *)
    | IslamicTabularAstro              (* Islamic tabular astronomical calendar (Type IIc Thursday epoch `622-07-15` Julian). *)
    | IslamicUmmAlQura                 (* Saudi official astronomical Hijri calendar (Umm al-Qura). *)
    | PersianAstro                     (* Official Iranian astronomical Solar Hijri calendar (Tehran vernal equinox). *)
    | PersianArithmetic                (* Arithmetic Solar Hijri calendar (33-year / 2820-year cycle). *)
    | Chinese                          (* Pure-SML Meeus UTC+8 Chinese lunisolar calendar with sexagenary cycles. *)
    | Coptic                           (* Coptic calendar (12 x 30-day months plus 5/6-day epagomenal month). *)
    | Ethiopic                         (* Ethiopic calendar (12 x 30-day months plus 5/6-day Pagume). *)
    | IndianCivil                      (* Indian National (Saka) 1957 reform calendar. *)
    | Japanese                         (* Japanese Imperial Gengo era calendar (`Meiji` through `Reiwa`). *)

  (* Temporal aggregation grain for pivot tables and time-series bucketing. *)
  datatype grain =
      GrainEra      (* Calendar era bucket. *)
    | GrainYear     (* Calendar year bucket. *)
    | GrainHalfYear (* Calendar half-year bucket (`H1`..`H2`). *)
    | GrainQuarter  (* Calendar quarter bucket (`Q1`..`Q4`). *)
    | GrainMonth    (* Calendar month bucket (preserving intercalary leap months). *)
    | GrainWeek     (* Calendar week bucket. *)
    | GrainDay      (* Single civil day bucket. *)

  (* Typed date in a specific calendar system.

     For `Gregorian` and `Julian`, `era = 0` is BCE (`year >= 1`) and `era = 1` is CE.
     For `Japanese`, `era` is `1..5` (`Meiji..Reiwa`) and `0` for pre-Meiji Gregorian.
     For `Hebrew`, `month` is `1..12` (`1 = Nisan .. 7 = Tishrei .. 12 = Adar/AdarI`) and `13 = AdarII` with `isLeapMonth = true`.
     For `Chinese`, `era` is the 60-year sexagenary cycle (`1 = 2637 BCE`), `year` is `1..60`, `month` is `1..12`, and `isLeapMonth` marks intercalary months. *)
  type cal_date = {
    system : system,
    era : int,
    year : int,
    month : int,
    isLeapMonth : bool,
    day : int
  }

  (* Japanese imperial era descriptor. *)
  datatype japanese_era =
      PreMeiji (* Dates prior to `1868-09-08`. *)
    | Meiji    (* Meiji era (`1868-09-08` through `1912-07-29`). *)
    | Taisho   (* Taisho era (`1912-07-30` through `1926-12-24`). *)
    | Showa    (* Showa era (`1926-12-25` through `1989-01-07`). *)
    | Heisei   (* Heisei era (`1989-01-08` through `2019-04-30`). *)
    | Reiwa    (* Reiwa era (`2019-05-01` onward). *)

  (* Chinese sexagenary cycle, year-in-cycle (`1..60`), Heavenly Stem (`1..10`), and Earthly Branch (`1..12`). *)
  type chinese_stem_branch = {
    cycle : int,
    yearInCycle : int,
    stem : int,
    branch : int
  }

  (* Chronologically ordered abstract temporal bucket key for pivot tables. *)
  eqtype bucket

  (* Decomposed fields of a `bucket` for display or custom formatting. *)
  type bucket_parts = {
    system : system,
    grain : grain,
    era : int,
    year : int,
    index : int,  (* 1-based half/quarter/month/week/day index within `year`, or `0` for `GrainEra` and `GrainYear`. *)
    isLeap : bool (* `true` for intercalary leap month or leap week buckets. *)
  }

  (* `systemId sys` returns the canonical BCP-47 / RFC 9557 identifier string for `sys`.

     Example: `systemFromId (systemId Gregorian) = SOME Gregorian` *)
  val systemId : system -> string

  (* `systemFromId id` parses a calendar system identifier string into `SOME sys`, or `NONE`. *)
  val systemFromId : string -> system option

  (* `fromCivilDate sys d` converts proleptic Gregorian `d` into calendar system `sys`.

     Example: `toCivilDate (fromCivilDate Gregorian CivilDate.unixEpoch) = CivilDate.unixEpoch` *)
  val fromCivilDate : system -> CivilDate.t -> cal_date

  (* `toCivilDate cd` converts calendar date `cd` to its proleptic Gregorian `CivilDate.t`.

     Raises: `CivilDate.CalendarError` if `cd` is invalid or out of range. *)
  val toCivilDate : cal_date -> CivilDate.t

  (* `toCivilDateOpt cd` returns `SOME d` if `cd` is a valid calendar date, or `NONE`. *)
  val toCivilDateOpt : cal_date -> CivilDate.t option

  (* `isValidCalDate cd` is `true` iff `cd` is a valid date in `#system cd`. *)
  val isValidCalDate : cal_date -> bool

  (* `isLeapYear (sys, era, year)` is `true` iff `(era, year)` is a leap year in `sys`.

     Example: `isLeapYear (Gregorian, 1, 2000) andalso not (isLeapYear (Gregorian, 1, 1900))` *)
  val isLeapYear : system * int * int -> bool

  (* `monthsInYear (sys, era, year)` returns the number of months in `(era, year)` under `sys`. *)
  val monthsInYear : system * int * int -> int

  (* `daysInMonth (sys, era, year, month, isLeapMonth)` returns the number of days in that month under `sys`.

     Raises: `CivilDate.CalendarError` if the month or leap-month flag is invalid for `(era, year)`. *)
  val daysInMonth : system * int * int * int * bool -> int

  (* `japaneseEraOf d` returns the Japanese imperial era and era year containing `d`. *)
  val japaneseEraOf : CivilDate.t -> japanese_era * int

  (* `chineseStemBranchOf d` returns the Chinese sexagenary cycle, stem, and branch for the lunisolar year of `d`. *)
  val chineseStemBranchOf : CivilDate.t -> chinese_stem_branch

  (* ---- Chronological Pivot-Table Buckets ---- *)

  (* `bucketOf (sys, g) d` maps civil date `d` to its chronological bucket at grain `g` in `sys`. *)
  val bucketOf : system * grain -> CivilDate.t -> bucket

  (* `compareBucket (a, b)` orders two buckets chronologically by their covered date spans. *)
  val compareBucket : bucket * bucket -> order

  (* `bucketRange b` returns the exact contiguous `DateRange.t` covered by bucket `b`. *)
  val bucketRange : bucket -> DateRange.t

  (* `stepBucket (b, n)` advances or rewinds bucket `b` by `n` contiguous buckets of the same system and grain.

     Raises: `CivilDate.CalendarError` if stepping moves outside representable dates. *)
  val stepBucket : bucket * int -> bucket

  (* `bucketParts b` decomposes `b` into its `bucket_parts` fields. *)
  val bucketParts : bucket -> bucket_parts

  (* `bucketsInRange {system, grain, range, maxBuckets}` lists all buckets intersecting `range` in chronological order.

     Raises: `CivilDate.CalendarError` if `maxBuckets < 0` or the resulting count exceeds `maxBuckets`. *)
  val bucketsInRange : {system : system, grain : grain, range : DateRange.t, maxBuckets : int} -> bucket list
end
