(* Polymorphic pivot-table temporal aggregations, OHLC resampling, rolling
   windows, as-of joins, and multi-scale hierarchical calendar ticks.

   Area: Mathematics, time, and finance *)
signature CALENDAR_SERIES =
sig
  (* Observation stamped with a civil date. *)
  type 'a timed = {date : CivilDate.t, value : 'a}

  (* Observation stamped with an exact UTC instant. *)
  type 'a instant_obs = {instant : DateTime.instant, value : 'a}

  (* Aggregated OHLCV financial bar for one temporal bucket. *)
  type ohlc = {
    bucket : CalendarSystem.bucket,
    range : DateRange.t,
    openVal : real,
    highVal : real,
    lowVal : real,
    closeVal : real,
    volume : real,
    count : int
  }

  (* Axis tick emitted for plotting libraries (structurally compatible with PlotScale.tick). *)
  type axis_tick = {
    value : real,
    label : string,
    major : bool
  }

  (* ---- Pivot-Table Grouping & Gap Filling ---- *)

  (* `groupByBucket {system, grain} xs` partitions observations `xs` into chronologically sorted calendar buckets.

     Example: `Vector.length (groupByBucket {system = CalendarSystem.Gregorian, grain = CalendarSystem.GrainMonth} (Vector.fromList [{date = CivilDate.fromYmd {year = 2026, month = 1, day = 5}, value = 1}, {date = CivilDate.fromYmd {year = 2026, month = 1, day = 20}, value = 2}])) = 1` *)
  val groupByBucket : {
    system : CalendarSystem.system,
    grain : CalendarSystem.grain
  } -> 'a timed vector -> (CalendarSystem.bucket * 'a timed vector) vector

  (* `aggregateByBucket {system, grain, reduce} xs` groups `xs` by calendar bucket and summarizes each bucket via `reduce`. *)
  val aggregateByBucket : {
    system : CalendarSystem.system,
    grain : CalendarSystem.grain,
    reduce : 'a timed vector -> 'b
  } -> 'a timed vector -> (CalendarSystem.bucket * 'b) vector

  (* `fillMissingBuckets {default, maxBuckets} bs` inserts missing contiguous buckets between the first and last key in `bs`.

     Raises: `CivilDate.CalendarError` if `maxBuckets < 0` or the dense bucket span exceeds `maxBuckets`. *)
  val fillMissingBuckets : {
    default : CalendarSystem.bucket -> 'b,
    maxBuckets : int
  } -> (CalendarSystem.bucket * 'b) vector -> (CalendarSystem.bucket * 'b) vector

  (* ---- Financial Resampling, Rolling Windows & As-Of Joins ---- *)

  (* `ohlcByBucket {system, grain, price, volume} xs` aggregates observations `xs` into chronological OHLCV bars. *)
  val ohlcByBucket : {
    system : CalendarSystem.system,
    grain : CalendarSystem.grain,
    price : 'a -> real,
    volume : 'a -> real
  } -> 'a timed vector -> ohlc vector

  (* `rollingWindowDays {windowDays, reduce} xs` applies `reduce` over trailing `[d - windowDays + 1 .. d]` windows.

     Raises: `CivilDate.CalendarError` if `windowDays <= 0`. *)
  val rollingWindowDays : {
    windowDays : int,
    reduce : 'a timed vector -> 'b
  } -> 'a timed vector -> 'b timed vector

  (* `rollingWindowCount {windowSize, reduce} xs` applies `reduce` over trailing windows of at most `windowSize` observations.

     Raises: `CivilDate.CalendarError` if `windowSize <= 0`. *)
  val rollingWindowCount : {
    windowSize : int,
    reduce : 'a timed vector -> 'b
  } -> 'a timed vector -> 'b timed vector

  (* `asOfJoin {maxStaleDays} (left, right)` joins each `left` observation with the latest `right` observation on or before its date. *)
  val asOfJoin : {
    maxStaleDays : int option
  } -> 'a timed vector * 'b timed vector -> {date : CivilDate.t, left : 'a, right : 'b option} vector

  (* ---- Multi-Scale Hierarchical Calendar Ticks ---- *)

  (* `autoDateTicks {system, locale, first, last, targetCount}` generates hierarchical calendar axis ticks over `[first .. last]`. *)
  val autoDateTicks : {
    system : CalendarSystem.system,
    locale : CalendarFormat.locale,
    first : CivilDate.t,
    last : CivilDate.t,
    targetCount : int
  } -> axis_tick list

  (* `autoInstantTicks {zone, locale, start, stop, targetCount}` generates hierarchical zoned axis ticks over `[start, stop]`. *)
  val autoInstantTicks : {
    zone : TimeZone.t,
    locale : CalendarFormat.locale,
    start : DateTime.instant,
    stop : DateTime.instant,
    targetCount : int
  } -> axis_tick list

  (* `autoBusinessDayTicks {calendar, locale, first, last, targetCount}` generates gap-compressed business-day axis ticks. *)
  val autoBusinessDayTicks : {
    calendar : BusinessCalendar.t,
    locale : CalendarFormat.locale,
    first : CivilDate.t,
    last : CivilDate.t,
    targetCount : int
  } -> axis_tick list
end
