# signature DATE

[The Standard ML Basis Library](../README.md) &rsaquo; The operating system &rsaquo; **DATE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 24 of 24 entries documented |
| Tests | 211 checks of 21 entries |
| Source | [lib/basis/sig\_date.sml](../../../../lib/basis/sig_date.sml) |

## Synopsis

```sml
signature DATE
structure Date :> DATE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Date`](../str/Date.md) | Date: a moment as a person writes it down. | [lib/basis/date.sml](../../../../lib/basis/date.sml) |

A moment as a person writes it down: a year, a month, a day and a time of
day, in some time zone.

A [`date`](#val-date) is what [`TIME`](../sig/TIME.md) is not: a calendar reading. [`fromTimeUniv`](#val-fromtimeuniv) and
[`fromTimeLocal`](#val-fromtimelocal) turn a time into one, [`toTime`](#val-totime) turns one back, and the
pair are inverse only as far as the calendar is -- a date carries fields
that a time does not, and a time carries a fraction of a second that a
date does not.

The [`offset`](#val-offset) of a date is the time zone it is read in, as a duration west
of UTC: `NONE` means the local zone of the machine, `SOME zeroTime` means UTC. A date with an offset is arithmetic; a local date is
whatever the system's calendar says, daylight saving time and all.

The fields given to [`date`](#val-date) need not be in range: what is over is carried
into the field above it, so the thirty-second of January is the first of
February.

> **Implementation** `DATE/the-C-calendar`. Local dates are converted by the C
> library, so the local zone is the machine's and the calendar is the one it
> keeps; dates at a fixed offset, and UTC, are computed with the proleptic
> Gregorian calendar, which is how "leap years follow the Gregorian
> calendar" is read for years before it was adopted.

## Interface

<pre>
signature DATE =
sig
  datatype <a href="#type-weekday">weekday</a> = <a href="#con-mon">Mon</a> | <a href="#con-tue">Tue</a> | <a href="#con-wed">Wed</a> | <a href="#con-thu">Thu</a> | <a href="#con-fri">Fri</a> | <a href="#con-sat">Sat</a> | <a href="#con-sun">Sun</a>
  datatype <a href="#type-month">month</a>
    = <a href="#con-jan">Jan</a>
    | <a href="#con-feb">Feb</a>
    | <a href="#con-mar">Mar</a>
    | <a href="#con-apr">Apr</a>
    | <a href="#con-may">May</a>
    | <a href="#con-jun">Jun</a>
    | <a href="#con-jul">Jul</a>
    | <a href="#con-aug">Aug</a>
    | <a href="#con-sep">Sep</a>
    | <a href="#con-oct">Oct</a>
    | <a href="#con-nov">Nov</a>
    | <a href="#con-dec">Dec</a>
  type <a href="#type-date">date</a>
  exception <a href="#exn-date">Date</a>
  val <a href="#val-date">date</a> : {<a href="#fld-date.year">year</a> : int,
              <a href="#fld-date.month">month</a> : month,
              <a href="#fld-date.day">day</a> : int,
              <a href="#fld-date.hour">hour</a> : int,
              <a href="#fld-date.minute">minute</a> : int,
              <a href="#fld-date.second">second</a> : int,
              <a href="#fld-date.offset">offset</a> : Time.time option} -&gt; date
  val <a href="#val-year">year</a> : date -&gt; int
  val <a href="#val-month">month</a> : date -&gt; month
  val <a href="#val-day">day</a> : date -&gt; int
  val <a href="#val-hour">hour</a> : date -&gt; int
  val <a href="#val-minute">minute</a> : date -&gt; int
  val <a href="#val-second">second</a> : date -&gt; int
  val <a href="#val-weekday">weekDay</a> : date -&gt; weekday
  val <a href="#val-yearday">yearDay</a> : date -&gt; int
  val <a href="#val-offset">offset</a> : date -&gt; Time.time option
  val <a href="#val-isdst">isDst</a> : date -&gt; bool option
  val <a href="#val-localoffset">localOffset</a> : unit -&gt; Time.time
  val <a href="#val-fromtimelocal">fromTimeLocal</a> : Time.time -&gt; date
  val <a href="#val-fromtimeuniv">fromTimeUniv</a> : Time.time -&gt; date
  val <a href="#val-totime">toTime</a> : date -&gt; Time.time
  val <a href="#val-compare">compare</a> : date * date -&gt; order
  val <a href="#val-fmt">fmt</a> : string -&gt; date -&gt; string
  val <a href="#val-tostring">toString</a> : date -&gt; string
  val <a href="#val-scan">scan</a> : (char, 'a) StringCvt.reader -&gt; (date, 'a) StringCvt.reader
  val <a href="#val-fromstring">fromString</a> : string -&gt; date option
end
</pre>

### <a name="type-weekday"></a>`weekday`

```sml
datatype weekday = Mon | Tue | Wed | Thu | Fri | Sat | Sun
```

The days of the week.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-mon"></a>`Mon` |  |  |
| <a name="con-tue"></a>`Tue` |  |  |
| <a name="con-wed"></a>`Wed` |  |  |
| <a name="con-thu"></a>`Thu` |  |  |
| <a name="con-fri"></a>`Fri` |  |  |
| <a name="con-sat"></a>`Sat` |  |  |
| <a name="con-sun"></a>`Sun` |  |  |

### <a name="type-month"></a>`month`

```sml
datatype month
  = Jan
  | Feb
  | Mar
  | Apr
  | May
  | Jun
  | Jul
  | Aug
  | Sep
  | Oct
  | Nov
  | Dec
```

The months of the year.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-jan"></a>`Jan` |  |  |
| <a name="con-feb"></a>`Feb` |  |  |
| <a name="con-mar"></a>`Mar` |  |  |
| <a name="con-apr"></a>`Apr` |  |  |
| <a name="con-may"></a>`May` |  |  |
| <a name="con-jun"></a>`Jun` |  |  |
| <a name="con-jul"></a>`Jul` |  |  |
| <a name="con-aug"></a>`Aug` |  |  |
| <a name="con-sep"></a>`Sep` |  |  |
| <a name="con-oct"></a>`Oct` |  |  |
| <a name="con-nov"></a>`Nov` |  |  |
| <a name="con-dec"></a>`Dec` |  |  |

### <a name="type-date"></a>`date`

```sml
type date
```

The type of a calendar reading.

<details><summary>Other implementations (3)</summary>

- **MLton, SML/NJ (32-bit)** &mdash; date of year 10^8 raises Overflow, not Date
- **SML/NJ** &mdash; toTime ignores the offset of a date
- **MLton** &mdash; takes the answer -1 of C's mktime, which is the second before 1970, for a failure

</details>

### <a name="exn-date"></a>`Date`

```sml
exception Date
```

Raised when a date cannot be made, converted or printed: a field is out of range, or the time does not fit.

<details><summary>Tests (2)</summary>

For `Date`, in [tests/basis/date.sml](../../../../tests/basis/date.sml): `raise-and-handle` &middot; `is-its-own-exception`

</details>

### <a name="val-date"></a>`date`

```sml
val date : {year : int,
            month : month,
            day : int,
            hour : int,
            minute : int,
            second : int,
            offset : Time.time option} -> date
```

`date {year, month, day, hour, minute, second, offset}` is that date, with the fields carried into range.

`offset` is the zone: `NONE` for the local one, `SOME t` for the zone
`t` west of UTC. The weekday and the day of the year are worked out.

**Raises** [`Date`](#exn-date) if the date cannot be represented.

> **Reading** `Date.date/fields-carry-upward`. Seconds, minutes, hours, days
> and months outside their range are carried into the field above, up to
> the year; an offset is reduced modulo twenty-four hours with the whole
> days moved into the hours. A local date is normalised by the C library
> instead.

**Example** `(fn d => (month d, day d, hour d)) (date {year = 2001, month = Jan, day = 32, hour = 25, minute = 0, second = 0, offset = SOME Time.zeroTime}) = (Feb, 2, 1)`

> **Implementation** `Date.date/any-year`. The specification asks for the years
> from about 1900 to 2200, where the laws of `year` hold on every
> implementation; Rune's dates reach much further. The calendar of a date at
> an offset is computed and not looked up, so a year has its dates as long
> as the count of its days from 1970 is an `int`: the year \~5 and the year
> 100000 too, and with the 63-bit `int` every year up to about 12.6 \* 10^15
> either way. Beyond, [`date`](#val-date) raises [`Date`](#exn-date). A local date is made by the C
> library, whose fields are C `int`s: a field, or the year less 1900, that
> one cannot hold raises [`Date`](#exn-date). The suite takes a date or [`Date`](#exn-date) beyond the
> range of a 32-bit `time_t`. [`toTime`](#val-totime) raises [`Date`](#exn-date) from about the year
> 148000 on, where the microseconds no longer fit an `int`, and [`fmt`](#val-fmt) for a
> year that C's `int` of 32 bits cannot hold.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-date.year"></a>`year` | `int` |  |
| <a name="fld-date.month"></a>`month` | `month` |  |
| <a name="fld-date.day"></a>`day` | `int` |  |
| <a name="fld-date.hour"></a>`hour` | `int` |  |
| <a name="fld-date.minute"></a>`minute` | `int` |  |
| <a name="fld-date.second"></a>`second` | `int` |  |
| <a name="fld-date.offset"></a>`offset` | `Time.time option` |  |

<details><summary>Other implementations (3)</summary>

- **MLton, SML/NJ (32-bit)** &mdash; date of year 10^8 raises Overflow, not Date
- **SML/NJ** &mdash; toTime ignores the offset of a date
- **MLton** &mdash; takes the answer -1 of C's mktime, which is the second before 1970, for a failure

</details>

<details><summary>Tests (28)</summary>

For `Date`, in [tests/basis/date.sml](../../../../tests/basis/date.sml): `canonical-is-kept` &middot; `spec-example-negative-seconds` &middot; `second-60` &middot; `minutes-to-hours` &middot; `hour-24` &middot; `negative-hour` &middot; `days-to-months` &middot; `day-0` &middot; `negative-day` &middot; `months-to-years` &middot; `seconds-carry-to-the-year` &middot; `seconds-borrow-from-the-year` &middot; `a-year-of-seconds` &middot; `366-days-of-2000` &middot; `leap-2000` &middot; `leap-2004` &middot; `not-leap-2001` &middot; `not-leap-1900` &middot; `not-leap-2100` &middot; `weekDay-of-normalised` &middot; `yearDay-of-normalised` &middot; `is-canonical` &middot; `Date-or-a-year-far-away` &middot; `local-Date-or-the-year-past-an-int-of-C` &middot; `local-last-second-of-1969` &middot; `calendar-1900-2199` &middot; `offset-of-the-local-zone` &middot; `local-normalises`

</details>

### <a name="val-year"></a>`year`

```sml
val year : date -> int
```

`year d` is the year of `d`, as a number and not counted from 1900.

**Law** `year (date r) = #year r`, and `month (date r) = #month r`, and `day (date r) = #day r`, and `hour (date r) = #hour r`, and `minute (date r) = #minute r`, and `second (date r) = #second r`, when `let val {year = y, month = m, day = d, hour = h, minute = mi, second = s, offset = off} = r val leap = (y mod 4 = 0 andalso y mod 100 <> 0) orelse y mod 400 = 0 val days = case m of Feb => if leap then 29 else 28 | Apr => 30 | Jun => 30 | Sep => 30 | Nov => 30 | _ => 31 in 1900 <= y andalso y <= 2200 andalso 1 <= d andalso d <= days andalso 0 <= h andalso h <= 23 andalso 0 <= mi andalso mi <= 59 andalso 0 <= s andalso s <= 59 andalso (case off of NONE => true | SOME t => Time.< (Time.fromSeconds ~86400, t) andalso Time.< (t, Time.fromSeconds 86400)) end`, and it is run for `r` from
`DateArb.fieldsInRange (1900, 2200)`: in the years every implementation
supports, the specification's 1900 to 2200, a date of fields in range
keeps them (for every `r : {day : int, hour : int, minute : int, month : Date.month, offset : Time.time option, second : int, year : int}`)

**Law** `(year (date r) = #year r) handle Date => true`, and `(month (date r) = #month r) handle Date => true`, and `(day (date r) = #day r) handle Date => true`, and `(hour (date r) = #hour r) handle Date => true`, and
`(minute (date r) = #minute r) handle Date => true`, and `(second (date r) = #second r) handle Date => true`, when `let val {year = y, month = m, day = d, hour = h, minute = mi, second = s, offset = off} = r val leap = (y mod 4 = 0 andalso y mod 100 <> 0) orelse y mod 400 = 0 val days = case m of Feb => if leap then 29 else 28 | Apr => 30 | Jun => 30 | Sep => 30 | Nov => 30 | _ => 31 in 1 <= d andalso d <= days andalso 0 <= h andalso h <= 23 andalso 0 <= mi andalso mi <= 59 andalso 0 <= s andalso s <= 59 andalso (case off of NONE => true | SOME t => Time.< (Time.fromSeconds ~86400, t) andalso Time.< (t, Time.fromSeconds 86400)) end`, and it is run
for `r` from `DateArb.fieldsInRange (valOf Int.minInt, valOf Int.maxInt)`:
in another year an implementation may raise [`Date`](#exn-date) instead, as the
specification lets it, but it does not give other fields. Rune's dates
reach much further than 1900 to 2200 (`Date.date/any-year`) (for every `r : {day : int, hour : int, minute : int, month : Date.month, offset : Time.time option, second : int, year : int}`)

**Example** `year (date {year = 1995, month = Mar, day = 8, hour = 19, minute = 6, second = 45, offset = SOME Time.zeroTime}) = 1995`

**Counterexample** `year (date {year = valOf Int.maxInt, month = Jan, day = 1, hour = 0, minute = 0, second = 0, offset = SOME Time.zeroTime}) = valOf Int.maxInt`, for the days to such a year are past the largest int.

<details><summary>Tests (2)</summary>

For `Date`, in [tests/basis/date.sml](../../../../tests/basis/date.sml): `example` &middot; `base-0`

</details>

### <a name="val-month"></a>`month`

```sml
val month : date -> month
```

`month d` is the month of `d`.

**Example** `month (date {year = 1995, month = Mar, day = 8, hour = 19, minute = 6, second = 45, offset = SOME Time.zeroTime}) = Mar`

<details><summary>Tests (1)</summary>

For `Date`, in [tests/basis/date.sml](../../../../tests/basis/date.sml): `example`

</details>

### <a name="val-day"></a>`day`

```sml
val day : date -> int
```

`day d` is the day of the month of `d`, from 1.

**Example** `day (date {year = 1995, month = Mar, day = 8, hour = 19, minute = 6, second = 45, offset = SOME Time.zeroTime}) = 8`

<details><summary>Tests (1)</summary>

For `Date`, in [tests/basis/date.sml](../../../../tests/basis/date.sml): `example`

</details>

### <a name="val-hour"></a>`hour`

```sml
val hour : date -> int
```

`hour d` is the hour of `d`, from 0 to 23.

**Example** `hour (date {year = 1995, month = Mar, day = 8, hour = 19, minute = 6, second = 45, offset = SOME Time.zeroTime}) = 19`

<details><summary>Tests (1)</summary>

For `Date`, in [tests/basis/date.sml](../../../../tests/basis/date.sml): `example`

</details>

### <a name="val-minute"></a>`minute`

```sml
val minute : date -> int
```

`minute d` is the minute of `d`, from 0 to 59.

**Example** `minute (date {year = 1995, month = Mar, day = 8, hour = 19, minute = 6, second = 45, offset = SOME Time.zeroTime}) = 6`

<details><summary>Tests (1)</summary>

For `Date`, in [tests/basis/date.sml](../../../../tests/basis/date.sml): `example`

</details>

### <a name="val-second"></a>`second`

```sml
val second : date -> int
```

`second d` is the second of `d`, from 0 to 59, or up to 61 for a leap second.

**Example** `second (date {year = 1995, month = Mar, day = 8, hour = 19, minute = 6, second = 45, offset = SOME Time.zeroTime}) = 45`

<details><summary>Tests (1)</summary>

For `Date`, in [tests/basis/date.sml](../../../../tests/basis/date.sml): `example`

</details>

### <a name="val-weekday"></a>`weekDay`

```sml
val weekDay : date -> weekday
```

`weekDay d` is the day of the week of `d`.

**Example** `weekDay (date {year = 1995, month = Mar, day = 8, hour = 19, minute = 6, second = 45, offset = SOME Time.zeroTime}) = Wed`

<details><summary>Tests (5)</summary>

For `Date`, in [tests/basis/date.sml](../../../../tests/basis/date.sml): `example` &middot; `2000-01-01` &middot; `2000-02-29` &middot; `1900-01-01` &middot; `2200-01-01`

</details>

### <a name="val-yearday"></a>`yearDay`

```sml
val yearDay : date -> int
```

`yearDay d` is the day of the year of `d`, from 0 for the first of January.

**Example** `yearDay (date {year = 1995, month = Mar, day = 8, hour = 0, minute = 0, second = 0, offset = SOME Time.zeroTime}) = 66`

<details><summary>Tests (6)</summary>

For `Date`, in [tests/basis/date.sml](../../../../tests/basis/date.sml): `example` &middot; `1-January-is-0` &middot; `31-December` &middot; `31-December-leap` &middot; `1-March-leap` &middot; `1-March`

</details>

### <a name="val-offset"></a>`offset`

```sml
val offset : date -> Time.time option
```

`offset d` is the zone of `d`: `NONE` for the local one, `SOME t` for `t` west of UTC.

**Example** `offset (date {year = 1995, month = Mar, day = 8, hour = 19, minute = 6, second = 45, offset = SOME Time.zeroTime}) = SOME Time.zeroTime`

<details><summary>Other implementations (4)</summary>

- **MLton** &mdash; offset reports the time east of UTC modulo a day (an offset of 5 hours west gives 19 hours, 5:30 east gives 5:30), not "the amount of time west of UTC"
- **SML/NJ** &mdash; date does not add the whole days of an offset of 24 hours or more to the hours ("sgn(t)(24\*d) is added to the hours")
- **MLKit** &mdash; offset reports the time west of UTC modulo a day, never negative: 5:30 east gives 18:30 west (66600 s)
- **MLKit** &mdash; date keeps an offset of more than a day east whole while it moves the date back a day, and offset reports it modulo a day (82800 s)

</details>

<details><summary>Tests (13)</summary>

For `Date`, in [tests/basis/date.sml](../../../../tests/basis/date.sml): `UTC` &middot; `west` &middot; `east` &middot; `west-keeps-the-fields` &middot; `east-keeps-the-fields` &middot; `modulo-24-hours` &middot; `modulo-24-hours-moves-the-date` &middot; `modulo-24-hours-negative` &middot; `modulo-24-hours-negative-moves-the-date` &middot; `24-hours` &middot; `24-hours-moves-the-date` &middot; `49-hours-and-a-half` &middot; `local-is-NONE`

</details>

### <a name="val-isdst"></a>`isDst`

```sml
val isDst : date -> bool option
```

`isDst d` is `SOME true` when `d` is in daylight saving time, `SOME false` when it is not, `NONE` when that is unknown.

> **Reading** `Date.isDst/UTC-has-none`. A date at a fixed offset is not in
> daylight saving time: `SOME true` is wrong for it, and `NONE` and `SOME false` are both right.

The suite assumes that no zone has daylight saving time both in January
and in July.

**Example** `isDst (date {year = 1995, month = Mar, day = 8, hour = 19, minute = 6, second = 45, offset = SOME Time.zeroTime}) = SOME false`

<details><summary>Tests (2)</summary>

For `Date`, in [tests/basis/date.sml](../../../../tests/basis/date.sml): `UTC-is-not-daylight-saving` &middot; `not-both-January-and-July`

</details>

### <a name="val-localoffset"></a>`localOffset`

```sml
val localOffset : unit -> Time.time
```

`localOffset ()` is how far the local zone is west of UTC, now.

> **Reading** `Date.localOffset/now-and-modulo-a-day`. The specification does
> not say whether daylight saving time counts, and takes offsets modulo
> twenty-four hours; the suite accepts the offset in force now, or an hour
> more, reduced modulo a day, west of UTC.

**Example** `LargeInt.abs (Time.toSeconds (localOffset ())) <= 86400 = true`

<details><summary>Other implementations (1)</summary>

- **SML/NJ** &mdash; localOffset is east of UTC (110.79), or toTime reads UTC dates as local time (110.99.9), so it disagrees with the offset of fromTimeLocal

</details>

<details><summary>Tests (3)</summary>

For `Date`, in [tests/basis/date.sml](../../../../tests/basis/date.sml): `west-of-UTC-now` &middot; `less-than-a-day` &middot; `whole-minutes`

</details>

### <a name="val-fromtimelocal"></a>`fromTimeLocal`

```sml
val fromTimeLocal : Time.time -> date
```

`fromTimeLocal t` is the moment `t` read in the local zone, with [`offset`](#val-offset) `NONE`.

> **Implementation** `Date.fromTimeLocal/the-machines-zone`. Which zone that
> is depends on the machine, so the suite's checks of local dates are
> written to hold in any of them: the offset is `NONE`, whole minutes, and
> less than a day from UTC.

The suite's moments are noon UTC on 15 January and 15 July 2001, away from
the changes of every zone, and the time at which it runs.

**Example** `offset (fromTimeLocal Time.zeroTime) = NONE`

<details><summary>Tests (5)</summary>

For `Date`, in [tests/basis/date.sml](../../../../tests/basis/date.sml): `offset-is-NONE` &middot; `toTime-inverts` &middot; `differs-from-UTC-by-less-than-a-day` &middot; `differs-from-UTC-by-whole-minutes` &middot; `same-weekDay-and-yearDay-as-the-fields`

</details>

### <a name="val-fromtimeuniv"></a>`fromTimeUniv`

```sml
val fromTimeUniv : Time.time -> date
```

`fromTimeUniv t` is the moment `t` read in UTC.

> **Reading** `Date.fromTimeUniv/second-it-falls-in`. The date is that of the
> second the time falls in: a fraction of a second is dropped, also for
> times before the epoch, where dropping is towards the earlier second.

The suite assumes that the clock of the machine shows a year from 2020 to
2199\.

**Law** `toTime (fromTimeUniv t) = Time.fromSeconds (Time.toSeconds t)` for
`Time.>= (t, Time.zeroTime)` (for every `t : Time.time`)

**Example** `toString (fromTimeUniv (Time.fromSeconds 86400)) = "Fri Jan 02 00:00:00 1970"`

<details><summary>Other implementations (3)</summary>

- **MLton, SML/NJ (32-bit), SML/NJ** &mdash; toTime of a date before 1970 raises Date
- **SML/NJ** &mdash; fromTimeUniv is off by twice the local offset, the wrong way: 23:59:59 UTC comes back as 4:59:59 the next day in summer time (2:30 west) and 6:59:59 in winter (3:30 west)
- **MLKit** &mdash; toTime of a date before 1970 raises Date, and fromTimeUniv truncates a negative time towards zero instead of flooring it to its second

</details>

<details><summary>Tests (10)</summary>

For `Date`, in [tests/basis/date.sml](../../../../tests/basis/date.sml): `offset-is-SOME-0` &middot; `not-daylight-saving` &middot; `inverts-toTime` &middot; `weekDay` &middot; `yearDay` &middot; `fraction-of-a-second` &middot; `fraction-of-a-second-1969` &middot; `now-is-after-2020` &middot; `calendar-1972-2037` &middot; `calendar-1900-2199`

</details>

### <a name="val-totime"></a>`toTime`

```sml
val toTime : date -> Time.time
```

`toTime d` is the moment that `d` names.

> **Reading** `Date.toTime/read-in-its-own-zone`. A date is "interpreted in
> its own time zone": one at offset `t` west of UTC is the UTC reading of
> its fields plus `t`. A local date is converted by the C library.

> **Reading** `Date.toTime/fields-out-of-range`. A date that [`scan`](#val-scan) gave may
> have fields no calendar has, as the thirtieth of February. [`toTime`](#val-totime) is
> "the analogue of the ISO C function mktime", which carries what is over
> into the field above, so that this date is the moment of the first or the
> second of March; the specification has [`toTime`](#val-totime) raise [`Date`](#exn-date) for a moment
> that is no [`Time.time`](../sig/TIME.md#type-time) and for nothing else, while [`fmt`](#val-fmt) and [`toString`](#val-tostring)
> refuse an invalid date.

**Raises** [`Date`](#exn-date) if the moment does not fit in a [`Time.time`](../sig/TIME.md#type-time).

**Example** `Time.toSeconds (toTime (date {year = 1970, month = Jan, day = 2, hour = 0, minute = 0, second = 0, offset = SOME Time.zeroTime})) = 86400`

<details><summary>Other implementations (14)</summary>

- **MLton** &mdash; date with an offset of more than a day east moves the date a day the wrong way
- **MLton, SML/NJ (32-bit)** &mdash; date of year 10^8 raises Overflow, not Date
- **MLton** &mdash; toTime of a date after 2038 raises Overflow ("A conforming Date structure should support date values ranging from around 1900 to 2200")
- **MLton, MLKit** &mdash; toTime of a date before 1970 raises Date ("support date values ranging from around 1900 to 2200")
- **MLton, SML/NJ** &mdash; toTime of a date before 1970 raises Date
- **SML/NJ (32-bit)** &mdash; date does not add the whole days of an offset of 24 hours or more to the hours, so that the date is another time
- **SML/NJ** &mdash; toTime of a UTC date from fromTimeUniv is not the time converted: it is off by the local offset
- **SML/NJ 110.99.9 (64-bit), SML/NJ development 2026.2** &mdash; toTime of a date of year 10^8 gives a time of the year 2092 instead of raising Date
- **SML/NJ (32-bit)** &mdash; toTime of a date after 2038 raises Date (32-bit time; "support date values ranging from around 1900 to 2200")
- **SML/NJ** &mdash; toTime ignores the offset of a date (12:00 at 5 hours west is 12:00 UTC)
- **Poly/ML, MLKit** &mdash; toTime of a date of year 10^8 raises Time, not Date ("It raises Date if the date date cannot be represented as a Time.time value")
- **MLKit** &mdash; date keeps an offset of more than a day east whole while it moves the date back a day, so that the date is a day earlier than the time given
- **MLton** &mdash; toTime of a date that scan gave with fields that no calendar has raises an exception, where C's mktime carries them
- **MLton** &mdash; takes the answer -1 of C's mktime, which is the second before 1970, for a failure

</details>

<details><summary>Tests (24)</summary>

For `Date`, in [tests/basis/date.sml](../../../../tests/basis/date.sml): `offset-west` &middot; `offset-east` &middot; `offset-west-in-UTC` &middot; `offset-east-in-UTC` &middot; `offset-modulo-24-hours-is-the-same-time` &middot; `offset-modulo-24-hours-negative-is-the-same-time` &middot; `a-day` &middot; `a-second` &middot; `leap-day` &middot; `no-leap-day` &middot; `leap-year` &middot; `year` &middot; `1972-to-2037` &middot; `last-second-of-1969` &middot; `local-last-second-of-1969` &middot; `century-from-1900` &middot; `century-to-2100-beyond-2038` &middot; `1900-to-2200` &middot; `Date-or-a-year-far-away` &middot; `inverts-fromTimeUniv` &middot; `fromTimeUniv-inverts-1972-2037` &middot; `local-date` &middot; `local-date-in-January`

For `Date`, in [tests/basis/date\_fmt.sml](../../../../tests/basis/date_fmt.sml): `fields-out-of-range`

</details>

### <a name="val-compare"></a>`compare`

```sml
val compare : date * date -> order
```

`compare (d, e)` orders two dates by year, month, day, hour, minute and second, in that order.

> **Reading** `Date.compare/ignores-the-offset`. The fields are compared as
> they are written: two dates that name the same moment in different zones
> do not compare equal, and one written later in its own zone is the
> greater.

**Example** `compare (date {year = 2000, month = Dec, day = 31, hour = 0, minute = 0, second = 0, offset = SOME Time.zeroTime}, date {year = 2001, month = Jan, day = 1, hour = 0, minute = 0, second = 0, offset = SOME Time.zeroTime}) = LESS`

<details><summary>Tests (11)</summary>

For `Date`, in [tests/basis/date.sml](../../../../tests/basis/date.sml): `equal` &middot; `year` &middot; `month` &middot; `day` &middot; `hour` &middot; `minute` &middot; `second` &middot; `ignores-the-offset` &middot; `ignores-the-offset-not-the-time` &middot; `local-and-UTC` &middot; `agrees-with-toTime-for-UTC`

</details>

### <a name="val-fmt"></a>`fmt`

```sml
val fmt : string -> date -> string
```

`fmt s d` is `d` written out by the directives of `s`, as C's `strftime` writes them.

**Raises** [`Date`](#exn-date) if `d` is not a valid date, which [`scan`](#val-scan) can produce.

> **Implementation** `Date.fmt/strftime-in-the-C-locale`. The work is done by
> `strftime` in the "C" locale as it stood when the program started; only
> the directives the specification lists are passed on, and any other
> `%c` gives `c`. The specification names no text for `%Z` on a UTC date,
> and the suite accepts `"UTC"`, `"GMT"`, `"Z"` or nothing.

**Example** `fmt "%Y-%m-%d %H:%M" (date {year = 1995, month = Mar, day = 8, hour = 19, minute = 6, second = 45, offset = SOME Time.zeroTime}) = "1995-03-08 19:06"`

> **Implementation** `Date.fmt/zone-names`. `%Z` is the C library's name of the
> zone for a local date, `UTC` for a date at the offset zero and nothing for
> one at any other offset. A `%` that ends the format is written as it is.

<details><summary>Other implementations (7)</summary>

- **SML/NJ** &mdash; fmt "%%Y" gives "1995": after %% the Y is taken as a directive, not the character Y
- **SML/NJ (32-bit)** &mdash; fmt "%Z" raises Date for a UTC date
- **Poly/ML** &mdash; fmt "" raises Date instead of giving ""
- **MLton, SML/NJ 110.99.9 (64-bit), SML/NJ development 2026.2** &mdash; fmt "%Z" of a UTC date gives the name of the local time zone ("NST"), not that of UTC
- **Poly/ML** &mdash; fmt "%Z" raises Date for a UTC date (an empty result of strftime)
- **MLKit** &mdash; fmt "%Z" of a UTC date gives the name of the local time zone ("NST") or garbage: the runtime's sml\_strftime leaves tm\_zone unset, and strftime reads it (for a local date it may crash)
- **Poly/ML** &mdash; what follows a NUL in the format is lost

</details>

<details><summary>Tests (59)</summary>

For `Date`, in [tests/basis/date\_fmt.sml](../../../../tests/basis/date_fmt.sml): `%d` &middot; `%H` &middot; `%I` &middot; `%I-morning` &middot; `a-NUL-in-the-format` &middot; `%I-midnight` &middot; `%I-noon` &middot; `%I-one` &middot; `%j` &middot; `%j-first-day` &middot; `%j-last-day-of-a-leap-year` &middot; `%m` &middot; `%m-December` &middot; `%M` &middot; `%S` &middot; `%S-zero` &middot; `%U` &middot; `%U-Sunday` &middot; `%W` &middot; `%W-Sunday` &middot; `%U-before-the-first-Sunday` &middot; `%W-before-the-first-Monday` &middot; `%W-first-Monday` &middot; `%w` &middot; `%w-Sunday` &middot; `%w-Saturday` &middot; `%y` &middot; `%y-2005` &middot; `%Y` &middot; `%%` &middot; `%%Y` &middot; `text-around-directives` &middot; `no-directive` &middot; `empty` &middot; `several` &middot; `other-character` &middot; `other-character-e` &middot; `other-character-digit` &middot; `other-characters-in-text` &middot; `%Z-UTC` &middot; `numeric-directives` &middot; `prints-no-second-99` &middot; `prints-no-hour-24` &middot; `prints-no-30-February` &middot; `prints-a-valid-date` &middot; `%a` &middot; `%a-Sunday` &middot; `%A` &middot; `%A-Sunday` &middot; `%b` &middot; `%B` &middot; `%B-September` &middot; `%p` &middot; `%p-morning` &middot; `%c` &middot; `%x` &middot; `%X` &middot; `names-of-every-month` &middot; `names-of-every-weekday`

</details>

### <a name="val-tostring"></a>`toString`

```sml
val toString : date -> string
```

`toString d` is `d` in the 24 characters of `"Wed Mar 08 19:06:45 1995"`, which is `fmt "%a %b %d %H:%M:%S %Y" d`.

**Raises** [`Date`](#exn-date) if `d` is not a valid date.

**Law** `toString d = fmt "%a %b %d %H:%M:%S %Y" d` (for every `d : Date.date`)

**Example** `toString (date {year = 1995, month = Mar, day = 8, hour = 19, minute = 6, second = 45, offset = SOME Time.zeroTime}) = "Wed Mar 08 19:06:45 1995"`

<details><summary>Tests (9)</summary>

For `Date`, in [tests/basis/date\_fmt.sml](../../../../tests/basis/date_fmt.sml): `prints-no-31-April` &middot; `prints-no-minute-60` &middot; `spec-example` &middot; `morning` &middot; `midnight` &middot; `end-of-year` &middot; `every-month` &middot; `every-weekday` &middot; `24-characters-as-fmt`

</details>

### <a name="val-scan"></a>`scan`

```sml
val scan : (char, 'a) StringCvt.reader -> (date, 'a) StringCvt.reader
```

`scan getc src` reads a date in the layout of [`toString`](#val-tostring), after leading whitespace.

> **Reading** `Date.scan/does-not-validate`. It reads exactly that layout and
> checks nothing beyond it: the weekday is taken as written rather than
> worked out, and the date it gives is a local one ([`offset`](#val-offset) and [`isDst`](#val-isdst)
> both `NONE`). So [`scan`](#val-scan) can give a date that [`fmt`](#val-fmt) and [`toString`](#val-tostring) then
> refuse.

> **Reading** `Date.scan/precisely-the-layout`. "The format of the string must
> be precisely as produced by [`toString`](#val-tostring)": 24 characters, the names with
> their capital, one space between two fields, two digits for each number
> and four for the year. Only the whitespace before them may be any.

**Example** `Option.map (toString o #1) (scan Substring.getc (Substring.full " Wed Mar 08 19:06:45 1995")) = SOME "Wed Mar 08 19:06:45 1995"`

<details><summary>Other implementations (3)</summary>

- **SML/NJ** &mdash; scan and fromString do not skip initial whitespace ("after ignoring possible initial whitespace")
- **SML/NJ, MLKit** &mdash; scan reads a year of five digits (19956), not the 24-character date ("scan a 24-character date")
- **MLton** &mdash; another reading of the specification: takes a day without its zero, other whitespace between the fields and more digits, where "the format of the string must be precisely as produced by toString" (Date.scan/precisely-the-layout)

</details>

<details><summary>Tests (7)</summary>

For `Date`, in [tests/basis/date\_fmt.sml](../../../../tests/basis/date_fmt.sml): `not-as-toString-writes-it` &middot; `rest` &middot; `time-zone-not-parsed` &middot; `24-characters` &middot; `initial-whitespace` &middot; `NONE` &middot; `list-reader`

</details>

### <a name="val-fromstring"></a>`fromString`

```sml
val fromString : string -> date option
```

`fromString s` is `SOME` of the date that `s` begins with, after whitespace, or `NONE`.

**Law** `fromString s = StringCvt.scanString scan s` (for every `s : string`)

**Example** `Option.map toString (fromString "  Wed Mar 08 19:06:45 1995 and more") = SOME "Wed Mar 08 19:06:45 1995"`

<details><summary>Other implementations (1)</summary>

- **SML/NJ** &mdash; scan and fromString do not skip initial whitespace ("after ignoring possible initial whitespace")

</details>

<details><summary>Tests (20)</summary>

For `Date`, in [tests/basis/date\_fmt.sml](../../../../tests/basis/date_fmt.sml): `spec-example` &middot; `weekDay` &middot; `yearDay` &middot; `initial-whitespace` &middot; `rest-ignored` &middot; `morning` &middot; `no-consistency-check-of-the-weekday` &middot; `empty` &middot; `blank` &middot; `letters` &middot; `weekday-only` &middot; `no-year` &middot; `no-seconds` &middot; `unknown-weekday` &middot; `unknown-month` &middot; `dashes` &middot; `numeric-date` &middot; `every-month` &middot; `every-weekday` &middot; `inverts-toString`

</details>

## See also

[`TIME`](../sig/TIME.md), [`TIMER`](../sig/TIMER.md), [`OS_PROCESS`](../sig/OS_PROCESS.md)

---

<sub>Generated by runedoc from lib/basis/sig\_date.sml; do not edit.</sub>
