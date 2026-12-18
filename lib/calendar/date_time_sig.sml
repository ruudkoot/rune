(* Exact civil durations, unzoned plain date-times, unambiguous UTC instants,
   astronomical Julian Dates, and the embedded IERS leap-second TAI bridge.

   Area: Mathematics, time, and finance *)
signature DATE_TIME =
sig
  (* Exact signed civil duration normalized to `{days, nanos}` with `0 <= nanos < 86400000000000`. *)
  eqtype duration

  (* Unzoned civil wall-clock date and time with O(1) zero-division projection to `CivilDate.t` and `TimeOfDay.t`. *)
  eqtype plain

  (* Unambiguous UTC proleptic timeline instant with 1 ns resolution across +/- 10^9 years. *)
  eqtype instant

  (* Leap-second handling policy used by RFC 3339, ISO 8601, and RFC 9557 parsers. *)
  datatype leap_second_mode =
      ClampTo59_999999999 (* Clamp `:60` to `23:59:59.999999999` (or `:59.999999999` of that minute). *)
    | RollToNextSecond    (* Advance `:60` to `:00` of the following second/day. *)
    | ValidateIersTable   (* Accept `:60` only on genuine IERS UTC leap seconds and clamp to `:59.999999999`. *)
    | RejectLeapSecond    (* Reject any `:60` timestamp with an error. *)

  (* Immutable IERS UTC-to-TAI leap-second table. *)
  type leap_table

  (* Single IERS leap-second entry effective at `00:00:00` UTC on `effectiveDate`. *)
  type leap_entry = {
    effectiveDate : CivilDate.t,
    taiMinusUtcSec : int
  }

  (* ---- Duration ---- *)

  (* The zero duration (`0` days, `0` nanoseconds).

     Example: `durationToDaysNanos zeroDuration = (0, 0)` *)
  val zeroDuration : duration

  (* `durationFromDaysNanos (days, nanos)` normalizes signed `days` and `nanos` into a `duration`.

     Raises: `CivilDate.CalendarError` if the normalized day count overflows `int`. *)
  val durationFromDaysNanos : int * int -> duration

  (* `durationFromSeconds s` constructs a `duration` from `s` signed civil seconds.

     Raises: `CivilDate.CalendarError` if the normalized day count overflows `int`. *)
  val durationFromSeconds : IntInf.int -> duration

  (* `durationFromMillis ms` constructs a `duration` from `ms` signed milliseconds.

     Raises: `CivilDate.CalendarError` if the normalized day count overflows `int`. *)
  val durationFromMillis : IntInf.int -> duration

  (* `durationFromMicros us` constructs a `duration` from `us` signed microseconds.

     Raises: `CivilDate.CalendarError` if the normalized day count overflows `int`. *)
  val durationFromMicros : IntInf.int -> duration

  (* `durationFromNanos ns` constructs a `duration` from `ns` signed nanoseconds.

     Raises: `CivilDate.CalendarError` if the normalized day count overflows `int`. *)
  val durationFromNanos : IntInf.int -> duration

  (* `durationToDaysNanos d` returns normalized `(days, nanos)` with `0 <= nanos < 86400000000000`. *)
  val durationToDaysNanos : duration -> int * int

  (* `durationToTotalNanos d` returns the exact signed total nanosecond count of `d`. *)
  val durationToTotalNanos : duration -> IntInf.int

  (* `durationToSecondsReal d` converts `d` to floating-point seconds. *)
  val durationToSecondsReal : duration -> real

  (* `durationAdd (a, b)` returns the exact sum `a + b`.

     Raises: `CivilDate.CalendarError` if the normalized day count overflows `int`. *)
  val durationAdd : duration * duration -> duration

  (* `durationSub (a, b)` returns the exact difference `a - b`.

     Raises: `CivilDate.CalendarError` if the normalized day count overflows `int`. *)
  val durationSub : duration * duration -> duration

  (* `durationNeg d` returns the exact negation `~d`.

     Raises: `CivilDate.CalendarError` if the normalized day count overflows `int`. *)
  val durationNeg : duration -> duration

  (* `durationAbs d` returns the non-negative magnitude of `d`.

     Raises: `CivilDate.CalendarError` if negation overflows `int`. *)
  val durationAbs : duration -> duration

  (* `durationScale (d, k)` multiplies `d` by signed integer factor `k`.

     Raises: `CivilDate.CalendarError` if the normalized day count overflows `int`. *)
  val durationScale : duration * int -> duration

  (* `compareDuration (a, b)` orders two durations chronologically. *)
  val compareDuration : duration * duration -> order

  (* `durationFromBasisTime t` converts a Basis `Time.time` losslessly at microsecond precision. *)
  val durationFromBasisTime : Time.time -> duration

  (* `durationToBasisTime d` converts `d` to Basis `Time.time`, truncating sub-microsecond nanoseconds toward zero.

     Raises: `CivilDate.CalendarError` if `d` lies outside the Basis `Time.time` range. *)
  val durationToBasisTime : duration -> Time.time

  (* ---- PlainDateTime (unzoned civil wall clock) ---- *)

  (* `makePlain (d, t)` combines civil date `d` and time of day `t` without division.

     Example: `plainDate (makePlain (CivilDate.unixEpoch, TimeOfDay.noon)) = CivilDate.unixEpoch` *)
  val makePlain : CivilDate.t * TimeOfDay.t -> plain

  (* `plainDate p` projects the `CivilDate.t` component of `p` in O(1). *)
  val plainDate : plain -> CivilDate.t

  (* `plainTime p` projects the `TimeOfDay.t` component of `p` in O(1). *)
  val plainTime : plain -> TimeOfDay.t

  (* `plainAddDuration (p, dur)` shifts unzoned plain date-time `p` by exact civil duration `dur`.

     Raises: `CivilDate.CalendarError` if the resulting date lies outside `[CivilDate.minDate, CivilDate.maxDate]`. *)
  val plainAddDuration : plain * duration -> plain

  (* `plainDiff (p1, p2)` returns the exact signed civil duration from `p1` to `p2`. *)
  val plainDiff : plain * plain -> duration

  (* `plainAddPeriod mode (p, per)` adds calendar period `per` to `plainDate p` while preserving `plainTime p`.

     Raises: `CivilDate.CalendarError` if `CivilDate.addPeriod` fails. *)
  val plainAddPeriod : CivilDate.roll_month_mode -> plain * CivilDate.period -> plain

  (* `comparePlain (a, b)` orders two plain date-times by date then time of day. *)
  val comparePlain : plain * plain -> order

  (* ---- Instant (unambiguous UTC timeline) ---- *)

  (* The Unix epoch instant `1970-01-01T00:00:00Z`.

     Example: `instantToEpochNanos unixEpochInstant = IntInf.fromInt 0` *)
  val unixEpochInstant : instant

  (* `now ()` returns the current system UTC instant obtained from `Time.now`. *)
  val now : unit -> instant

  (* `instantFromUtcPlain p` interprets `p` as a UTC wall-clock instant. *)
  val instantFromUtcPlain : plain -> instant

  (* `instantToUtcPlain inst` projects `inst` to its UTC civil date and time of day. *)
  val instantToUtcPlain : instant -> plain

  (* `instantFromOffsetPlain (p, offsetSec)` converts wall-clock `p` at ISO east-of-UTC `offsetSec` to a UTC instant.

     Raises: `CivilDate.CalendarError` if the resulting instant lies out of range. *)
  val instantFromOffsetPlain : plain * int -> instant

  (* `instantToOffsetPlain (inst, offsetSec)` projects `inst` to wall-clock civil time at ISO east-of-UTC `offsetSec`.

     Raises: `CivilDate.CalendarError` if the resulting date lies out of range. *)
  val instantToOffsetPlain : instant * int -> plain

  (* `instantFromEpochSeconds (secs, nanos)` constructs an instant from signed Unix epoch seconds and nanoseconds.

     Raises: `CivilDate.CalendarError` if the resulting instant lies out of range. *)
  val instantFromEpochSeconds : IntInf.int * int -> instant

  (* `instantToEpochSeconds inst` returns `(secs, nanos)` with floored `secs` and `0 <= nanos < 1000000000`. *)
  val instantToEpochSeconds : instant -> IntInf.int * int

  (* `instantFromEpochMillis ms` constructs an instant from signed Unix epoch milliseconds.

     Raises: `CivilDate.CalendarError` if the resulting instant lies out of range. *)
  val instantFromEpochMillis : IntInf.int -> instant

  (* `instantToEpochMillis inst` returns floored signed Unix epoch milliseconds. *)
  val instantToEpochMillis : instant -> IntInf.int

  (* `instantFromEpochNanos ns` constructs an instant from signed Unix epoch nanoseconds.

     Raises: `CivilDate.CalendarError` if the resulting instant lies out of range. *)
  val instantFromEpochNanos : IntInf.int -> instant

  (* `instantToEpochNanos inst` returns exact signed Unix epoch nanoseconds. *)
  val instantToEpochNanos : instant -> IntInf.int

  (* `instantToJulianDate inst` returns the continuous astronomical Julian Date (`J2000.0 = 2451545.0`).

     Example: `Real.== (instantToJulianDate (instantFromUtcPlain (makePlain (CivilDate.fromYmd {year = 2000, month = 1, day = 1}, TimeOfDay.noon))), 2451545.0)` *)
  val instantToJulianDate : instant -> real

  (* `instantFromJulianDate jd` converts a finite Julian Date to the nearest nanosecond UTC instant.

     Raises: `CivilDate.CalendarError` if `jd` is non-finite or out of range. *)
  val instantFromJulianDate : real -> instant

  (* `instantToModifiedJulianDate inst` returns the continuous Modified Julian Date (`JD - 2400000.5`). *)
  val instantToModifiedJulianDate : instant -> real

  (* `instantFromModifiedJulianDate mjd` converts a finite Modified Julian Date to the nearest nanosecond UTC instant.

     Raises: `CivilDate.CalendarError` if `mjd` is non-finite or out of range. *)
  val instantFromModifiedJulianDate : real -> instant

  (* `instantAdd (inst, dur)` advances UTC instant `inst` by civil duration `dur`.

     Raises: `CivilDate.CalendarError` if the resulting instant lies out of range. *)
  val instantAdd : instant * duration -> instant

  (* `instantDiff (a, b)` returns the exact signed civil duration from `a` to `b`. *)
  val instantDiff : instant * instant -> duration

  (* `compareInstant (a, b)` orders two UTC instants chronologically. *)
  val compareInstant : instant * instant -> order

  (* `instantFromBasisTime t` converts a Basis `Time.time` (since Unix epoch) to a UTC instant.

     Raises: `CivilDate.CalendarError` if out of range. *)
  val instantFromBasisTime : Time.time -> instant

  (* `instantToBasisTime inst` converts `inst` to Basis `Time.time`, truncating sub-microsecond nanoseconds toward zero.

     Raises: `CivilDate.CalendarError` if `inst` lies outside the Basis `Time.time` range. *)
  val instantToBasisTime : instant -> Time.time

  (* ---- IERS Leap-Second Table & Future Physical-Time TAI Bridge ---- *)

  (* Embedded IERS leap-second table from `1972-01-01` (`10s`) through `2017-01-01` (`37s`, 27 leap seconds).

     Example: `taiMinusUtcSeconds (defaultIersLeapTable, instantFromUtcPlain (makePlain (CivilDate.fromYmd {year = 2017, month = 1, day = 1}, TimeOfDay.midnight))) = 37` *)
  val defaultIersLeapTable : leap_table

  (* `parseLeapSecondsList text` parses an IERS/NIST `leap-seconds.list` file (NTP epoch `1900-01-01`).

     Raises: `CivilDate.CalendarError` on malformed lines, non-day NTP timestamps, empty tables, or non-monotonic dates. *)
  val parseLeapSecondsList : string -> leap_table

  (* `leapEntries table` returns the chronological list of `leap_entry` records in `table`. *)
  val leapEntries : leap_table -> leap_entry list

  (* `isLeapSecondUtc (table, d)` is `true` iff UTC day `d` ends with a positive `23:59:60` leap second in `table`.

     Example: `isLeapSecondUtc (defaultIersLeapTable, CivilDate.fromYmd {year = 2016, month = 12, day = 31})` *)
  val isLeapSecondUtc : leap_table * CivilDate.t -> bool

  (* `taiMinusUtcSeconds (table, inst)` returns integer `TAI - UTC` seconds effective at `inst`, or `0` before the first entry. *)
  val taiMinusUtcSeconds : leap_table * instant -> int

  (* `elapsedSiNanos table (a, b)` returns signed SI nanoseconds from `a` to `b`, including leap seconds inserted in `(a, b]`.

     Example: `elapsedSiNanos defaultIersLeapTable (instantFromUtcPlain (makePlain (CivilDate.fromYmd {year = 2016, month = 12, day = 31}, TimeOfDay.fromHms {hour = 23, minute = 59, second = 59})), instantFromUtcPlain (makePlain (CivilDate.fromYmd {year = 2017, month = 1, day = 1}, TimeOfDay.fromHms {hour = 0, minute = 0, second = 1}))) = IntInf.fromInt 3000000000` *)
  val elapsedSiNanos : leap_table -> instant * instant -> IntInf.int
end
