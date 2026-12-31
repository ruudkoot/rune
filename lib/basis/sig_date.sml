(* A moment as a person writes it down: a year, a month, a day and a time of
   day, in some time zone.

   A `date` is what `TIME` is not: a calendar reading. `fromTimeUniv` and
   `fromTimeLocal` turn a time into one, `toTime` turns one back, and the
   pair are inverse only as far as the calendar is -- a date carries fields
   that a time does not, and a time carries a fraction of a second that a
   date does not.

   The `offset` of a date is the time zone it is read in, as a duration west
   of UTC: `NONE` means the local zone of the machine, `SOME
   zeroTime` means UTC. A date with an offset is arithmetic; a local date is
   whatever the system's calendar says, daylight saving time and all.

   The fields given to `date` need not be in range: what is over is carried
   into the field above it, so the thirty-second of January is the first of
   February.

   Area: The operating system

   See also: `TIME`, `TIMER`, `OS_PROCESS`

   Implementation: `DATE/the-C-calendar`. Local dates are converted by the C
   library, so the local zone is the machine's and the calendar is the one it
   keeps; dates at a fixed offset, and UTC, are computed with the proleptic
   Gregorian calendar, which is how "leap years follow the Gregorian
   calendar" is read for years before it was adopted. *)
signature DATE =
sig
  (* The days of the week. *)
  datatype weekday = Mon | Tue | Wed | Thu | Fri | Sat | Sun

  (* The months of the year. *)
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

  (* The type of a calendar reading. *)
  type date

  (* Raised when a date cannot be made, converted or printed: a field is out of range, or the time does not fit. *)
  exception Date

  (* `date {year, month, day, hour, minute, second, offset}` is that date, with the fields carried into range.

     `offset` is the zone: `NONE` for the local one, `SOME t` for the zone
     `t` west of UTC. The weekday and the day of the year are worked out.

     Raises: `Date` if the date cannot be represented.

     Reading: `Date.date/fields-carry-upward`. Seconds, minutes, hours, days
     and months outside their range are carried into the field above, up to
     the year; an offset is reduced modulo twenty-four hours with the whole
     days moved into the hours. A local date is normalised by the C library
     instead.

     Pinned by: `Date.date/offset-of-the-local-zone`

     Example: `(fn d => (month d, day d, hour d)) (date {year = 2001, month =
     Jan, day = 32, hour = 25, minute = 0, second = 0, offset = SOME
     Time.zeroTime}) = (Feb, 2, 1)`

     Implementation: `Date.date/any-year`. The specification asks for the years
     from about 1900 to 2200, where the laws of `year` hold on every
     implementation; Rune's dates reach much further. The calendar of a date at
     an offset is computed and not looked up, so a year has its dates as long
     as the count of its days from 1970 is an `int`: the year ~5 and the year
     100000 too, and with the 63-bit `int` every year up to about 12.6 * 10^15
     either way. Beyond, `date` raises `Date`. A local date is made by the C
     library, whose fields are C `int`s: a field, or the year less 1900, that
     one cannot hold raises `Date`. The suite takes a date or `Date` beyond the
     range of a 32-bit `time_t`. `toTime` raises `Date` from about the year
     148000 on, where the microseconds no longer fit an `int`, and `fmt` for a
     year that C's `int` of 32 bits cannot hold. *)
  val date : {year : int,
              month : month,
              day : int,
              hour : int,
              minute : int,
              second : int,
              offset : Time.time option} -> date

  (* `year d` is the year of `d`, as a number and not counted from 1900.

     Law: `year (date r) = #year r`, and `month (date r) = #month r`, and `day
     (date r) = #day r`, and `hour (date r) = #hour r`, and `minute (date r) =
     #minute r`, and `second (date r) = #second r`, when `let val {year = y,
     month = m, day = d, hour = h, minute = mi, second = s, offset = off} = r
     val leap = (y mod 4 = 0 andalso y mod 100 <> 0) orelse y mod 400 = 0 val
     days = case m of Feb => if leap then 29 else 28 | Apr => 30 | Jun => 30 |
     Sep => 30 | Nov => 30 | _ => 31 in 1900 <= y andalso y <= 2200 andalso 1
     <= d andalso d <= days andalso 0 <= h andalso h <= 23 andalso 0 <= mi
     andalso mi <= 59 andalso 0 <= s andalso s <= 59 andalso (case off of NONE
     => true | SOME t => Time.< (Time.fromSeconds ~86400, t) andalso Time.< (t,
     Time.fromSeconds 86400)) end`, and it is run for `r` from
     `DateArb.fieldsInRange (1900, 2200)`: in the years every implementation
     supports, the specification's 1900 to 2200, a date of fields in range
     keeps them

     Law: `(year (date r) = #year r) handle Date => true`, and `(month (date r)
     = #month r) handle Date => true`, and `(day (date r) = #day r) handle Date
     => true`, and `(hour (date r) = #hour r) handle Date => true`, and
     `(minute (date r) = #minute r) handle Date => true`, and `(second (date r)
     = #second r) handle Date => true`, when `let val {year = y, month = m, day
     = d, hour = h, minute = mi, second = s, offset = off} = r val leap = (y
     mod 4 = 0 andalso y mod 100 <> 0) orelse y mod 400 = 0 val days = case m
     of Feb => if leap then 29 else 28 | Apr => 30 | Jun => 30 | Sep => 30 |
     Nov => 30 | _ => 31 in 1 <= d andalso d <= days andalso 0 <= h andalso h
     <= 23 andalso 0 <= mi andalso mi <= 59 andalso 0 <= s andalso s <= 59
     andalso (case off of NONE => true | SOME t => Time.< (Time.fromSeconds
     ~86400, t) andalso Time.< (t, Time.fromSeconds 86400)) end`, and it is run
     for `r` from `DateArb.fieldsInRange (valOf Int.minInt, valOf Int.maxInt)`:
     in another year an implementation may raise `Date` instead, as the
     specification lets it, but it does not give other fields. Rune's dates
     reach much further than 1900 to 2200 (`Date.date/any-year`)

     Example: `year (date {year = 1995, month = Mar, day = 8, hour = 19, minute
     = 6, second = 45, offset = SOME Time.zeroTime}) = 1995`

     Counterexample: `year (date {year = valOf Int.maxInt, month = Jan, day =
     1, hour = 0, minute = 0, second = 0, offset = SOME Time.zeroTime}) = valOf
     Int.maxInt`, for the days to such a year are past the largest int. *)
  val year : date -> int

  (* `month d` is the month of `d`.

     Example: `month (date {year = 1995, month = Mar, day = 8, hour = 19, minute = 6, second = 45, offset = SOME Time.zeroTime}) = Mar` *)
  val month : date -> month

  (* `day d` is the day of the month of `d`, from 1.

     Example: `day (date {year = 1995, month = Mar, day = 8, hour = 19, minute = 6, second = 45, offset = SOME Time.zeroTime}) = 8` *)
  val day : date -> int

  (* `hour d` is the hour of `d`, from 0 to 23.

     Example: `hour (date {year = 1995, month = Mar, day = 8, hour = 19, minute = 6, second = 45, offset = SOME Time.zeroTime}) = 19` *)
  val hour : date -> int

  (* `minute d` is the minute of `d`, from 0 to 59.

     Example: `minute (date {year = 1995, month = Mar, day = 8, hour = 19, minute = 6, second = 45, offset = SOME Time.zeroTime}) = 6` *)
  val minute : date -> int

  (* `second d` is the second of `d`, from 0 to 59, or up to 61 for a leap second.

     Example: `second (date {year = 1995, month = Mar, day = 8, hour = 19, minute = 6, second = 45, offset = SOME Time.zeroTime}) = 45` *)
  val second : date -> int

  (* `weekDay d` is the day of the week of `d`.

     Example: `weekDay (date {year = 1995, month = Mar, day = 8, hour = 19,
     minute = 6, second = 45, offset = SOME Time.zeroTime}) = Wed` *)
  val weekDay : date -> weekday

  (* `yearDay d` is the day of the year of `d`, from 0 for the first of January.

     Example: `yearDay (date {year = 1995, month = Mar, day = 8, hour = 0,
     minute = 0, second = 0, offset = SOME Time.zeroTime}) = 66` *)
  val yearDay : date -> int

  (* `offset d` is the zone of `d`: `NONE` for the local one, `SOME t` for `t` west of UTC.

     Example: `offset (date {year = 1995, month = Mar, day = 8, hour = 19, minute = 6, second = 45, offset = SOME Time.zeroTime}) = SOME Time.zeroTime` *)
  val offset : date -> Time.time option

  (* `isDst d` is `SOME true` when `d` is in daylight saving time, `SOME false` when it is not, `NONE` when that is unknown.

     Reading: `Date.isDst/UTC-has-none`. A date at a fixed offset is not in
     daylight saving time: `SOME true` is wrong for it, and `NONE` and `SOME
     false` are both right.

     Pinned by: `Date.isDst/UTC-is-not-daylight-saving`

     The suite assumes that no zone has daylight saving time both in January
     and in July.

     Example: `isDst (date {year = 1995, month = Mar, day = 8, hour = 19, minute = 6, second = 45, offset = SOME Time.zeroTime}) = SOME false` *)
  val isDst : date -> bool option

  (* `localOffset ()` is how far the local zone is west of UTC, now.

     Reading: `Date.localOffset/now-and-modulo-a-day`. The specification does
     not say whether daylight saving time counts, and takes offsets modulo
     twenty-four hours; the suite accepts the offset in force now, or an hour
     more, reduced modulo a day, west of UTC.

     Pinned by: `Date.localOffset/*`

     Example: `LargeInt.abs (Time.toSeconds (localOffset ())) <= 86400 = true` *)
  val localOffset : unit -> Time.time

  (* `fromTimeLocal t` is the moment `t` read in the local zone, with `offset` `NONE`.

     Implementation: `Date.fromTimeLocal/the-machines-zone`. Which zone that
     is depends on the machine, so the suite's checks of local dates are
     written to hold in any of them: the offset is `NONE`, whole minutes, and
     less than a day from UTC.

     Pinned by: `Date.fromTimeLocal/*`

     The suite's moments are noon UTC on 15 January and 15 July 2001, away from
     the changes of every zone, and the time at which it runs.

     Example: `offset (fromTimeLocal Time.zeroTime) = NONE` *)
  val fromTimeLocal : Time.time -> date

  (* `fromTimeUniv t` is the moment `t` read in UTC.

     Reading: `Date.fromTimeUniv/second-it-falls-in`. The date is that of the
     second the time falls in: a fraction of a second is dropped, also for
     times before the epoch, where dropping is towards the earlier second.

     Pinned by: `Date.fromTimeUniv/fraction-of-a-second*`

     The suite assumes that the clock of the machine shows a year from 2020 to
     2199.

     Law: `toTime (fromTimeUniv t) = Time.fromSeconds (Time.toSeconds t)` for
     `Time.>= (t, Time.zeroTime)`

     Example: `toString (fromTimeUniv (Time.fromSeconds 86400)) = "Fri Jan 02
     00:00:00 1970"` *)
  val fromTimeUniv : Time.time -> date

  (* `toTime d` is the moment that `d` names.

     Reading: `Date.toTime/read-in-its-own-zone`. A date is "interpreted in
     its own time zone": one at offset `t` west of UTC is the UTC reading of
     its fields plus `t`. A local date is converted by the C library.

     Reading: `Date.toTime/fields-out-of-range`. A date that `scan` gave may
     have fields no calendar has, as the thirtieth of February. `toTime` is
     "the analogue of the ISO C function mktime", which carries what is over
     into the field above, so that this date is the moment of the first or the
     second of March; the specification has `toTime` raise `Date` for a moment
     that is no `Time.time` and for nothing else, while `fmt` and `toString`
     refuse an invalid date.

     Pinned by: `Date.toTime/fields-out-of-range`

     Raises: `Date` if the moment does not fit in a `Time.time`.

     Example: `Time.toSeconds (toTime (date {year = 1970, month = Jan, day = 2,
     hour = 0, minute = 0, second = 0, offset = SOME Time.zeroTime})) = 86400` *)
  val toTime : date -> Time.time

  (* `compare (d, e)` orders two dates by year, month, day, hour, minute and second, in that order.

     Reading: `Date.compare/ignores-the-offset`. The fields are compared as
     they are written: two dates that name the same moment in different zones
     do not compare equal, and one written later in its own zone is the
     greater.

     Pinned by: `Date.compare/ignores-the-offset*`

     Example: `compare (date {year = 2000, month = Dec, day = 31, hour = 0,
     minute = 0, second = 0, offset = SOME Time.zeroTime}, date {year = 2001,
     month = Jan, day = 1, hour = 0, minute = 0, second = 0, offset = SOME
     Time.zeroTime}) = LESS` *)
  val compare : date * date -> order

  (* `fmt s d` is `d` written out by the directives of `s`, as C's `strftime` writes them.

     Raises: `Date` if `d` is not a valid date, which `scan` can produce.

     Implementation: `Date.fmt/strftime-in-the-C-locale`. The work is done by
     `strftime` in the "C" locale as it stood when the program started; only
     the directives the specification lists are passed on, and any other
     `%c` gives `c`. The specification names no text for `%Z` on a UTC date,
     and the suite accepts `"UTC"`, `"GMT"`, `"Z"` or nothing.

     Pinned by: `Date.fmt/%Z-UTC`, `Date.fmt/prints-*`

     Example: `fmt "%Y-%m-%d %H:%M" (date {year = 1995, month = Mar, day = 8,
     hour = 19, minute = 6, second = 45, offset = SOME Time.zeroTime}) =
     "1995-03-08 19:06"`

     Implementation: `Date.fmt/zone-names`. `%Z` is the C library's name of the
     zone for a local date, `UTC` for a date at the offset zero and nothing for
     one at any other offset. A `%` that ends the format is written as it is. *)
  val fmt : string -> date -> string

  (* `toString d` is `d` in the 24 characters of `"Wed Mar 08 19:06:45 1995"`, which is `fmt "%a %b %d %H:%M:%S %Y" d`.

     Raises: `Date` if `d` is not a valid date.

     Law: `toString d = fmt "%a %b %d %H:%M:%S %Y" d`

     Example: `toString (date {year = 1995, month = Mar, day = 8, hour = 19,
     minute = 6, second = 45, offset = SOME Time.zeroTime}) =
     "Wed Mar 08 19:06:45 1995"` *)
  val toString : date -> string

  (* `scan getc src` reads a date in the layout of `toString`, after leading whitespace.

     Reading: `Date.scan/does-not-validate`. It reads exactly that layout and
     checks nothing beyond it: the weekday is taken as written rather than
     worked out, and the date it gives is a local one (`offset` and `isDst`
     both `NONE`). So `scan` can give a date that `fmt` and `toString` then
     refuse.

     Reading: `Date.scan/precisely-the-layout`. "The format of the string must
     be precisely as produced by `toString`": 24 characters, the names with
     their capital, one space between two fields, two digits for each number
     and four for the year. Only the whitespace before them may be any.

     Pinned by: `Date.fromString/not-as-toString-writes-it`

     Example: `Option.map (toString o #1) (scan Substring.getc (Substring.full
     " Wed Mar 08 19:06:45 1995")) = SOME "Wed Mar 08 19:06:45 1995"` *)
  val scan : (char, 'a) StringCvt.reader -> (date, 'a) StringCvt.reader

  (* `fromString s` is `SOME` of the date that `s` begins with, after whitespace, or `NONE`.

     Law: `fromString s = StringCvt.scanString scan s`

     Example: `Option.map toString (fromString
     "  Wed Mar 08 19:06:45 1995 and more") = SOME "Wed Mar 08 19:06:45 1995"` *)
  val fromString : string -> date option
end
