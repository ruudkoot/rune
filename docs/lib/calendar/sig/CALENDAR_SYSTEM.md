# signature CALENDAR_SYSTEM

[Dates, times, and calendars](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **CALENDAR_SYSTEM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 25 of 25 entries documented |
| Tests | not listed |
| Source | [lib/calendar/calendar\_system\_sig.sml](../../../../lib/calendar/calendar_system_sig.sml) |

## Synopsis

```sml
signature CALENDAR_SYSTEM
structure CalendarSystem :> CALENDAR_SYSTEM
```

| Implementation |  | Source |
| --- | --- | --- |
| [`CalendarSystem`](../str/CalendarSystem.md) |  | [lib/calendar/calendar\_system.sml](../../../../lib/calendar/calendar_system.sml) |

Twelve human and astronomical calendar systems with lossless Rata Die
interchange and chronologically ordered temporal buckets for pivot tables.

## Contents

[Chronological Pivot-Table Buckets](#chronological-pivot-table-buckets)

## Interface

<pre>
signature CALENDAR_SYSTEM =
sig
  datatype <a href="#type-fiscal_kind">fiscal_kind</a> =
      <a href="#con-fiscalmonthly">FiscalMonthly</a> of {<a href="#fld-fiscalmonthly.startmonth">startMonth</a> : int, <a href="#fld-fiscalmonthly.labelbyendyear">labelByEndYear</a> : bool}
    | <a href="#con-fiscalretail445">FiscalRetail445</a> of {
        <a href="#fld-fiscalretail445.pattern">pattern</a> : int * int * int,
        <a href="#fld-fiscalretail445.endmonth">endMonth</a> : int,
        <a href="#fld-fiscalretail445.lastweekday">lastWeekday</a> : CivilDate.weekday
      }
  datatype <a href="#type-system">system</a> =
      <a href="#con-gregorian">Gregorian</a>
    | <a href="#con-julian">Julian</a>
    | <a href="#con-juliangregorian">JulianGregorian</a> of CivilDate.t
    | <a href="#con-isoweek">IsoWeek</a>
    | <a href="#con-fiscal">Fiscal</a> of fiscal_kind
    | <a href="#con-hebrew">Hebrew</a>
    | <a href="#con-islamictabularcivil">IslamicTabularCivil</a>
    | <a href="#con-islamictabularastro">IslamicTabularAstro</a>
    | <a href="#con-islamicummalqura">IslamicUmmAlQura</a>
    | <a href="#con-persianastro">PersianAstro</a>
    | <a href="#con-persianarithmetic">PersianArithmetic</a>
    | <a href="#con-chinese">Chinese</a>
    | <a href="#con-coptic">Coptic</a>
    | <a href="#con-ethiopic">Ethiopic</a>
    | <a href="#con-indiancivil">IndianCivil</a>
    | <a href="#con-japanese">Japanese</a>
  datatype <a href="#type-grain">grain</a> =
      <a href="#con-grainera">GrainEra</a>
    | <a href="#con-grainyear">GrainYear</a>
    | <a href="#con-grainhalfyear">GrainHalfYear</a>
    | <a href="#con-grainquarter">GrainQuarter</a>
    | <a href="#con-grainmonth">GrainMonth</a>
    | <a href="#con-grainweek">GrainWeek</a>
    | <a href="#con-grainday">GrainDay</a>
  type <a href="#type-cal_date">cal_date</a> = {
    <a href="#fld-cal_date.system">system</a> : system,
    <a href="#fld-cal_date.era">era</a> : int,
    <a href="#fld-cal_date.year">year</a> : int,
    <a href="#fld-cal_date.month">month</a> : int,
    <a href="#fld-cal_date.isleapmonth">isLeapMonth</a> : bool,
    <a href="#fld-cal_date.day">day</a> : int
  }
  datatype <a href="#type-japanese_era">japanese_era</a> =
      <a href="#con-premeiji">PreMeiji</a>
    | <a href="#con-meiji">Meiji</a>
    | <a href="#con-taisho">Taisho</a>
    | <a href="#con-showa">Showa</a>
    | <a href="#con-heisei">Heisei</a>
    | <a href="#con-reiwa">Reiwa</a>
  type <a href="#type-chinese_stem_branch">chinese_stem_branch</a> = {
    <a href="#fld-chinese_stem_branch.cycle">cycle</a> : int,
    <a href="#fld-chinese_stem_branch.yearincycle">yearInCycle</a> : int,
    <a href="#fld-chinese_stem_branch.stem">stem</a> : int,
    <a href="#fld-chinese_stem_branch.branch">branch</a> : int
  }
  eqtype <a href="#type-bucket">bucket</a>
  type <a href="#type-bucket_parts">bucket_parts</a> = {
    <a href="#fld-bucket_parts.system">system</a> : system,
    <a href="#fld-bucket_parts.grain">grain</a> : grain,
    <a href="#fld-bucket_parts.era">era</a> : int,
    <a href="#fld-bucket_parts.year">year</a> : int,
    <a href="#fld-bucket_parts.index">index</a> : int,
    <a href="#fld-bucket_parts.isleap">isLeap</a> : bool
  }
  val <a href="#val-systemid">systemId</a> : system -&gt; string
  val <a href="#val-systemfromid">systemFromId</a> : string -&gt; system option
  val <a href="#val-fromcivildate">fromCivilDate</a> : system -&gt; CivilDate.t -&gt; cal_date
  val <a href="#val-tocivildate">toCivilDate</a> : cal_date -&gt; CivilDate.t
  val <a href="#val-tocivildateopt">toCivilDateOpt</a> : cal_date -&gt; CivilDate.t option
  val <a href="#val-isvalidcaldate">isValidCalDate</a> : cal_date -&gt; bool
  val <a href="#val-isleapyear">isLeapYear</a> : system * int * int -&gt; bool
  val <a href="#val-monthsinyear">monthsInYear</a> : system * int * int -&gt; int
  val <a href="#val-daysinmonth">daysInMonth</a> : system * int * int * int * bool -&gt; int
  val <a href="#val-japaneseeraof">japaneseEraOf</a> : CivilDate.t -&gt; japanese_era * int
  val <a href="#val-chinesestembranchof">chineseStemBranchOf</a> : CivilDate.t -&gt; chinese_stem_branch
  val <a href="#val-bucketof">bucketOf</a> : system * grain -&gt; CivilDate.t -&gt; bucket
  val <a href="#val-comparebucket">compareBucket</a> : bucket * bucket -&gt; order
  val <a href="#val-bucketrange">bucketRange</a> : bucket -&gt; DateRange.t
  val <a href="#val-stepbucket">stepBucket</a> : bucket * int -&gt; bucket
  val <a href="#val-bucketparts">bucketParts</a> : bucket -&gt; bucket_parts
  val <a href="#val-bucketsinrange">bucketsInRange</a> : {<a href="#fld-bucketsinrange.system">system</a> : system, <a href="#fld-bucketsinrange.grain">grain</a> : grain, <a href="#fld-bucketsinrange.range">range</a> : DateRange.t, <a href="#fld-bucketsinrange.maxbuckets">maxBuckets</a> : int} -&gt; bucket list
end
</pre>

### <a name="type-fiscal_kind"></a>`fiscal_kind`

```sml
datatype fiscal_kind =
    FiscalMonthly of {startMonth : int, labelByEndYear : bool}
  | FiscalRetail445 of {
      pattern : int * int * int,
      endMonth : int,
      lastWeekday : CivilDate.weekday
    }
```

Corporate fiscal year and retail 4-4-5 accounting calendar rules.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-fiscalmonthly"></a>`FiscalMonthly` | `{startMonth : int, labelByEndYear : bool}` | Monthly fiscal year starting in `startMonth` (`1..12`). |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fiscalmonthly.startmonth"></a>`startMonth` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fiscalmonthly.labelbyendyear"></a>`labelByEndYear` | `bool` |  |
| <a name="con-fiscalretail445"></a>`FiscalRetail445` | `{ pattern : int * int * int, endMonth : int, lastWeekday : CivilDate.weekday }` | 52/53-week retail accounting calendar. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fiscalretail445.pattern"></a>`pattern` | `int * int * int` | Weekly quarter pattern such as `(4, 4, 5)`, `(4, 5, 4)`, or `(5, 4, 4)`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fiscalretail445.endmonth"></a>`endMonth` | `int` | Gregorian month containing fiscal year-end (`1..12`). |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fiscalretail445.lastweekday"></a>`lastWeekday` | `CivilDate.weekday` | Ending weekday of the retail fiscal year. |

### <a name="type-system"></a>`system`

```sml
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
```

Supported human, civil, historical, fiscal, and astronomical calendar systems.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-gregorian"></a>`Gregorian` |  | Proleptic Gregorian calendar (`BCE`/`CE`). |
| <a name="con-julian"></a>`Julian` |  | Proleptic Julian calendar (`BCE`/`CE`). |
| <a name="con-juliangregorian"></a>`JulianGregorian` | `CivilDate.t` | Historical Julian-to-Gregorian reform cutover at the first Gregorian date. |
| <a name="con-isoweek"></a>`IsoWeek` |  | ISO-8601 Monday-start 52/53-week year calendar. |
| <a name="con-fiscal"></a>`Fiscal` | `fiscal_kind` | Corporate monthly or retail 4-4-5 fiscal calendar. |
| <a name="con-hebrew"></a>`Hebrew` |  | Hebrew lunisolar calendar (Metonic cycle, Molad, and four Dehiyyot). |
| <a name="con-islamictabularcivil"></a>`IslamicTabularCivil` |  | Islamic tabular civil calendar (Type IIa Friday epoch `622-07-16` Julian). |
| <a name="con-islamictabularastro"></a>`IslamicTabularAstro` |  | Islamic tabular astronomical calendar (Type IIc Thursday epoch `622-07-15` Julian). |
| <a name="con-islamicummalqura"></a>`IslamicUmmAlQura` |  | Saudi official astronomical Hijri calendar (Umm al-Qura). |
| <a name="con-persianastro"></a>`PersianAstro` |  | Official Iranian astronomical Solar Hijri calendar (Tehran vernal equinox). |
| <a name="con-persianarithmetic"></a>`PersianArithmetic` |  | Arithmetic Solar Hijri calendar (33-year / 2820-year cycle). |
| <a name="con-chinese"></a>`Chinese` |  | Pure-SML Meeus UTC+8 Chinese lunisolar calendar with sexagenary cycles. |
| <a name="con-coptic"></a>`Coptic` |  | Coptic calendar (12 x 30-day months plus 5/6-day epagomenal month). |
| <a name="con-ethiopic"></a>`Ethiopic` |  | Ethiopic calendar (12 x 30-day months plus 5/6-day Pagume). |
| <a name="con-indiancivil"></a>`IndianCivil` |  | Indian National (Saka) 1957 reform calendar. |
| <a name="con-japanese"></a>`Japanese` |  | Japanese Imperial Gengo era calendar ([`Meiji`](#con-meiji) through [`Reiwa`](#con-reiwa)). |

### <a name="type-grain"></a>`grain`

```sml
datatype grain =
    GrainEra
  | GrainYear
  | GrainHalfYear
  | GrainQuarter
  | GrainMonth
  | GrainWeek
  | GrainDay
```

Temporal aggregation grain for pivot tables and time-series bucketing.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-grainera"></a>`GrainEra` |  | Calendar era bucket. |
| <a name="con-grainyear"></a>`GrainYear` |  | Calendar year bucket. |
| <a name="con-grainhalfyear"></a>`GrainHalfYear` |  | Calendar half-year bucket (`H1`..`H2`). |
| <a name="con-grainquarter"></a>`GrainQuarter` |  | Calendar quarter bucket (`Q1`..`Q4`). |
| <a name="con-grainmonth"></a>`GrainMonth` |  | Calendar month bucket (preserving intercalary leap months). |
| <a name="con-grainweek"></a>`GrainWeek` |  | Calendar week bucket. |
| <a name="con-grainday"></a>`GrainDay` |  | Single civil day bucket. |

### <a name="type-cal_date"></a>`cal_date`

```sml
type cal_date = {
  system : system,
  era : int,
  year : int,
  month : int,
  isLeapMonth : bool,
  day : int
}
```

Typed date in a specific calendar system.

For [`Gregorian`](#con-gregorian) and [`Julian`](#con-julian), `era = 0` is BCE (`year >= 1`) and `era = 1` is CE.
For [`Japanese`](#con-japanese), `era` is `1..5` (`Meiji..Reiwa`) and `0` for pre-Meiji Gregorian.
For [`Hebrew`](#con-hebrew), `month` is `1..12` (`1 = Nisan .. 7 = Tishrei .. 12 = Adar/AdarI`) and `13 = AdarII` with `isLeapMonth = true`.
For [`Chinese`](#con-chinese), `era` is the 60-year sexagenary cycle (`1 = 2637 BCE`), `year` is `1..60`, `month` is `1..12`, and `isLeapMonth` marks intercalary months.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cal_date.system"></a>`system` | `system` |  |
| <a name="fld-cal_date.era"></a>`era` | `int` |  |
| <a name="fld-cal_date.year"></a>`year` | `int` |  |
| <a name="fld-cal_date.month"></a>`month` | `int` |  |
| <a name="fld-cal_date.isleapmonth"></a>`isLeapMonth` | `bool` |  |
| <a name="fld-cal_date.day"></a>`day` | `int` |  |

### <a name="type-japanese_era"></a>`japanese_era`

```sml
datatype japanese_era =
    PreMeiji
  | Meiji
  | Taisho
  | Showa
  | Heisei
  | Reiwa
```

Japanese imperial era descriptor.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-premeiji"></a>`PreMeiji` |  | Dates prior to `1868-09-08`. |
| <a name="con-meiji"></a>`Meiji` |  | Meiji era (`1868-09-08` through `1912-07-29`). |
| <a name="con-taisho"></a>`Taisho` |  | Taisho era (`1912-07-30` through `1926-12-24`). |
| <a name="con-showa"></a>`Showa` |  | Showa era (`1926-12-25` through `1989-01-07`). |
| <a name="con-heisei"></a>`Heisei` |  | Heisei era (`1989-01-08` through `2019-04-30`). |
| <a name="con-reiwa"></a>`Reiwa` |  | Reiwa era (`2019-05-01` onward). |

### <a name="type-chinese_stem_branch"></a>`chinese_stem_branch`

```sml
type chinese_stem_branch = {
  cycle : int,
  yearInCycle : int,
  stem : int,
  branch : int
}
```

Chinese sexagenary cycle, year-in-cycle (`1..60`), Heavenly Stem (`1..10`), and Earthly Branch (`1..12`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-chinese_stem_branch.cycle"></a>`cycle` | `int` |  |
| <a name="fld-chinese_stem_branch.yearincycle"></a>`yearInCycle` | `int` |  |
| <a name="fld-chinese_stem_branch.stem"></a>`stem` | `int` |  |
| <a name="fld-chinese_stem_branch.branch"></a>`branch` | `int` |  |

### <a name="type-bucket"></a>`bucket`

```sml
eqtype bucket
```

Chronologically ordered abstract temporal bucket key for pivot tables.

### <a name="type-bucket_parts"></a>`bucket_parts`

```sml
type bucket_parts = {
  system : system,
  grain : grain,
  era : int,
  year : int,
  index : int,
  isLeap : bool
}
```

Decomposed fields of a [`bucket`](#type-bucket) for display or custom formatting.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bucket_parts.system"></a>`system` | `system` |  |
| <a name="fld-bucket_parts.grain"></a>`grain` | `grain` |  |
| <a name="fld-bucket_parts.era"></a>`era` | `int` |  |
| <a name="fld-bucket_parts.year"></a>`year` | `int` |  |
| <a name="fld-bucket_parts.index"></a>`index` | `int` | 1-based half/quarter/month/week/day index within `year`, or `0` for [`GrainEra`](#con-grainera) and [`GrainYear`](#con-grainyear). |
| <a name="fld-bucket_parts.isleap"></a>`isLeap` | `bool` | `true` for intercalary leap month or leap week buckets. |

### <a name="val-systemid"></a>`systemId`

```sml
val systemId : system -> string
```

`systemId sys` returns the canonical BCP-47 / RFC 9557 identifier string for `sys`.

**Example** `systemFromId (systemId Gregorian) = SOME Gregorian`

### <a name="val-systemfromid"></a>`systemFromId`

```sml
val systemFromId : string -> system option
```

`systemFromId id` parses a calendar system identifier string into `SOME sys`, or `NONE`.

### <a name="val-fromcivildate"></a>`fromCivilDate`

```sml
val fromCivilDate : system -> CivilDate.t -> cal_date
```

`fromCivilDate sys d` converts proleptic Gregorian `d` into calendar system `sys`.

**Example** `toCivilDate (fromCivilDate Gregorian CivilDate.unixEpoch) = CivilDate.unixEpoch`

### <a name="val-tocivildate"></a>`toCivilDate`

```sml
val toCivilDate : cal_date -> CivilDate.t
```

`toCivilDate cd` converts calendar date `cd` to its proleptic Gregorian [`CivilDate.t`](../sig/CIVIL_DATE.md#type-t).

**Raises** [`CivilDate.CalendarError`](../sig/CIVIL_DATE.md#exn-calendarerror) if `cd` is invalid or out of range.

### <a name="val-tocivildateopt"></a>`toCivilDateOpt`

```sml
val toCivilDateOpt : cal_date -> CivilDate.t option
```

`toCivilDateOpt cd` returns `SOME d` if `cd` is a valid calendar date, or `NONE`.

### <a name="val-isvalidcaldate"></a>`isValidCalDate`

```sml
val isValidCalDate : cal_date -> bool
```

`isValidCalDate cd` is `true` iff `cd` is a valid date in `#system cd`.

### <a name="val-isleapyear"></a>`isLeapYear`

```sml
val isLeapYear : system * int * int -> bool
```

`isLeapYear (sys, era, year)` is `true` iff `(era, year)` is a leap year in `sys`.

**Example** `isLeapYear (Gregorian, 1, 2000) andalso not (isLeapYear (Gregorian, 1, 1900))`

### <a name="val-monthsinyear"></a>`monthsInYear`

```sml
val monthsInYear : system * int * int -> int
```

`monthsInYear (sys, era, year)` returns the number of months in `(era, year)` under `sys`.

### <a name="val-daysinmonth"></a>`daysInMonth`

```sml
val daysInMonth : system * int * int * int * bool -> int
```

`daysInMonth (sys, era, year, month, isLeapMonth)` returns the number of days in that month under `sys`.

**Raises** [`CivilDate.CalendarError`](../sig/CIVIL_DATE.md#exn-calendarerror) if the month or leap-month flag is invalid for `(era, year)`.

### <a name="val-japaneseeraof"></a>`japaneseEraOf`

```sml
val japaneseEraOf : CivilDate.t -> japanese_era * int
```

`japaneseEraOf d` returns the Japanese imperial era and era year containing `d`.

### <a name="val-chinesestembranchof"></a>`chineseStemBranchOf`

```sml
val chineseStemBranchOf : CivilDate.t -> chinese_stem_branch
```

`chineseStemBranchOf d` returns the Chinese sexagenary cycle, stem, and branch for the lunisolar year of `d`.

## Chronological Pivot-Table Buckets

### <a name="val-bucketof"></a>`bucketOf`

```sml
val bucketOf : system * grain -> CivilDate.t -> bucket
```

`bucketOf (sys, g) d` maps civil date `d` to its chronological bucket at grain `g` in `sys`.

### <a name="val-comparebucket"></a>`compareBucket`

```sml
val compareBucket : bucket * bucket -> order
```

`compareBucket (a, b)` orders two buckets chronologically by their covered date spans.

### <a name="val-bucketrange"></a>`bucketRange`

```sml
val bucketRange : bucket -> DateRange.t
```

`bucketRange b` returns the exact contiguous [`DateRange.t`](../sig/DATE_RANGE.md#type-t) covered by bucket `b`.

### <a name="val-stepbucket"></a>`stepBucket`

```sml
val stepBucket : bucket * int -> bucket
```

`stepBucket (b, n)` advances or rewinds bucket `b` by `n` contiguous buckets of the same system and grain.

**Raises** [`CivilDate.CalendarError`](../sig/CIVIL_DATE.md#exn-calendarerror) if stepping moves outside representable dates.

### <a name="val-bucketparts"></a>`bucketParts`

```sml
val bucketParts : bucket -> bucket_parts
```

`bucketParts b` decomposes `b` into its [`bucket_parts`](#type-bucket_parts) fields.

### <a name="val-bucketsinrange"></a>`bucketsInRange`

```sml
val bucketsInRange : {system : system, grain : grain, range : DateRange.t, maxBuckets : int} -> bucket list
```

`bucketsInRange {system, grain, range, maxBuckets}` lists all buckets intersecting `range` in chronological order.

**Raises** [`CivilDate.CalendarError`](../sig/CIVIL_DATE.md#exn-calendarerror) if `maxBuckets < 0` or the resulting count exceeds `maxBuckets`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bucketsinrange.system"></a>`system` | `system` |  |
| <a name="fld-bucketsinrange.grain"></a>`grain` | `grain` |  |
| <a name="fld-bucketsinrange.range"></a>`range` | `DateRange.t` |  |
| <a name="fld-bucketsinrange.maxbuckets"></a>`maxBuckets` | `int` |  |

---

<sub>Generated by runedoc from lib/calendar/calendar\_system\_sig.sml; do not edit.</sub>
