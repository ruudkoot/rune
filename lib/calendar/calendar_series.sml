(* Polymorphic pivot-table temporal aggregations, OHLC resampling, rolling
   windows, as-of joins, and multi-scale hierarchical calendar ticks
   (docs/plans/lib/calendar.md, M10). *)

(* Implements: CALENDAR_SERIES *)
structure CalendarSeries :> CALENDAR_SERIES =
struct
  type 'a timed = {date : CivilDate.t, value : 'a}

  type 'a instant_obs = {instant : DateTime.instant, value : 'a}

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

  type axis_tick = {
    value : real,
    label : string,
    major : bool
  }

  fun serErr msg = raise CivilDate.CalendarError ("CalendarSeries: " ^ msg)

  val nanosPerSec : int = TimeOfDay.nanosPerSecond
  val nanosPerMin : int = TimeOfDay.nanosPerMinute
  val nanosPerHour : int = TimeOfDay.nanosPerHour
  val nanosPerDay : int = TimeOfDay.nanosPerDay

  (* ---- Stack-Safe Stable Sorting ---- *)

  fun stableSort cmp xs = ListSort.sort cmp xs

  fun vectorToList v = Vector.foldr op:: [] v

  fun cmpTimed (a : 'a timed, b : 'a timed) = CivilDate.compare (#date a, #date b)

  fun isSortedByDate (xs : 'a timed vector) : bool = VectorSort.isSorted cmpTimed xs

  fun sortByDate (xs : 'a timed vector) : 'a timed vector = VectorSort.sort cmpTimed xs

  (* ---- Pivot-Table Grouping & Gap Filling ---- *)

  fun groupByBucket {system, grain} (xs : 'a timed vector)
                    : (CalendarSystem.bucket * 'a timed vector) vector =
    let
      val n = Vector.length xs
    in
      if n = 0 then Vector.fromList []
      else
        let
          val keyed =
            List.tabulate (n, fn i =>
              let val obs = Vector.sub (xs, i)
              in (CalendarSystem.bucketOf (system, grain) (#date obs), obs) end)
          val sorted =
            stableSort
              (fn ((b1, _), (b2, _)) => CalendarSystem.compareBucket (b1, b2))
              keyed
          fun collect ([], curB, curAcc, groups) =
                Vector.fromList (List.rev ((curB, Vector.fromList (List.rev curAcc)) :: groups))
            | collect ((b, obs) :: rest, curB, curAcc, groups) =
                if CalendarSystem.compareBucket (b, curB) = EQUAL then
                  collect (rest, curB, obs :: curAcc, groups)
                else
                  collect (rest, b, [obs], (curB, Vector.fromList (List.rev curAcc)) :: groups)
        in
          case sorted of
            [] => Vector.fromList []
          | (b0, obs0) :: rest => collect (rest, b0, [obs0], [])
        end
    end

  fun aggregateByBucket {system, grain, reduce} xs =
    Vector.map (fn (b, grp) => (b, reduce grp))
      (groupByBucket {system = system, grain = grain} xs)

  fun minBucketsLowerBound (grain : CalendarSystem.grain, spanDays : int) : int =
    if spanDays <= 0 then 1
    else
      case grain of
        CalendarSystem.GrainDay => spanDays + 1
      | CalendarSystem.GrainWeek => (spanDays div 7) + 1
      | CalendarSystem.GrainMonth => (spanDays div 35) + 1
      | CalendarSystem.GrainQuarter => (spanDays div 100) + 1
      | CalendarSystem.GrainHalfYear => (spanDays div 196) + 1
      | CalendarSystem.GrainYear => (spanDays div 386) + 1
      | CalendarSystem.GrainEra => 1

  fun fillMissingBuckets {default, maxBuckets} (bs : (CalendarSystem.bucket * 'b) vector)
                         : (CalendarSystem.bucket * 'b) vector =
    if maxBuckets < 0 then
      serErr "fillMissingBuckets: maxBuckets must be non-negative"
    else
      let
        val n = Vector.length bs
      in
        if n = 0 then Vector.fromList []
        else
          let
            val p0 = CalendarSystem.bucketParts (#1 (Vector.sub (bs, 0)))
            val sys0 = #system p0
            val g0 = #grain p0
            fun checkAll (i, sorted) =
              if i >= n then sorted
              else
                let
                  val bi = #1 (Vector.sub (bs, i))
                  val pi = CalendarSystem.bucketParts bi
                  val () =
                    if #system pi <> sys0 orelse #grain pi <> g0 then
                      serErr "fillMissingBuckets: mixed calendar systems or grains"
                    else ()
                  val sorted' =
                    if sorted andalso i > 0 then
                      CalendarSystem.compareBucket (#1 (Vector.sub (bs, i - 1)), bi) <> GREATER
                    else sorted
                in
                  checkAll (i + 1, sorted')
                end
            val isSorted = checkAll (0, true)
            val ordered =
              if isSorted then bs
              else
                Vector.fromList
                  (stableSort
                    (fn ((a, _), (b, _)) => CalendarSystem.compareBucket (a, b))
                    (vectorToList bs))
            val bStart = #1 (Vector.sub (ordered, 0))
            val bEnd = #1 (Vector.sub (ordered, n - 1))
            val () =
              case (DateRange.bounds (CalendarSystem.bucketRange bStart),
                    DateRange.bounds (CalendarSystem.bucketRange bEnd)) of
                (SOME {first = f1, ...}, SOME {first = f2, ...}) =>
                  let
                    val spanDays = CivilDate.diffDays (f1, f2)
                    val lb = minBucketsLowerBound (g0, spanDays)
                  in
                    if lb > maxBuckets then
                      serErr "fillMissingBuckets: bucket span exceeds maxBuckets"
                    else ()
                  end
              | _ => ()

            fun emitMatching (cur, idx, count, acc) =
              if idx < n andalso CalendarSystem.compareBucket (#1 (Vector.sub (ordered, idx)), cur) = EQUAL then
                if count >= maxBuckets then
                  serErr "fillMissingBuckets: bucket span exceeds maxBuckets"
                else
                  emitMatching (cur, idx + 1, count + 1, Vector.sub (ordered, idx) :: acc)
              else
                (idx, count, acc)

            fun stepLoop (cur, idx, count, acc) =
              let
                val (idx', count', acc') =
                  if idx < n andalso CalendarSystem.compareBucket (#1 (Vector.sub (ordered, idx)), cur) = EQUAL then
                    emitMatching (cur, idx, count, acc)
                  else if count >= maxBuckets then
                    serErr "fillMissingBuckets: bucket span exceeds maxBuckets"
                  else
                    (idx, count + 1, (cur, default cur) :: acc)
              in
                if CalendarSystem.compareBucket (cur, bEnd) <> LESS then
                  Vector.fromList (List.rev acc')
                else
                  let
                    val nextB = CalendarSystem.stepBucket (cur, 1)
                  in
                    if CalendarSystem.compareBucket (nextB, cur) <> GREATER then
                      Vector.fromList (List.rev acc')
                    else
                      stepLoop (nextB, idx', count', acc')
                  end
              end
          in
            stepLoop (bStart, 0, 0, [])
          end
      end

  (* ---- Financial Resampling, Rolling Windows & As-Of Joins ---- *)

  fun ohlcByBucket {system, grain, price, volume} (xs : 'a timed vector) : ohlc vector =
    let
      val sorted = sortByDate xs
      val grouped = groupByBucket {system = system, grain = grain} sorted
    in
      Vector.map (fn (b, grp) =>
        let
          val cnt = Vector.length grp
          val firstV = #value (Vector.sub (grp, 0))
          val lastV = #value (Vector.sub (grp, cnt - 1))
          val openV = price firstV
          val closeV = price lastV
          fun scan (i, hi, lo, volSum) =
            if i >= cnt then (hi, lo, volSum)
            else
              let
                val v = #value (Vector.sub (grp, i))
                val p = price v
                val hi' = Real.max (hi, p)
                val lo' = Real.min (lo, p)
              in
                scan (i + 1, hi', lo', volSum + volume v)
              end
          val (hiV, loV, volTotal) = scan (1, openV, openV, volume firstV)
        in
          {
            bucket = b,
            range = CalendarSystem.bucketRange b,
            openVal = openV,
            highVal = hiV,
            lowVal = loV,
            closeVal = closeV,
            volume = volTotal,
            count = cnt
          }
        end) grouped
    end

  fun rollingWindowDays {windowDays, reduce} (xs : 'a timed vector) : 'b timed vector =
    if windowDays <= 0 then
      serErr "rollingWindowDays: windowDays must be positive"
    else
      let
        val sorted = sortByDate xs
        val n = Vector.length sorted
      in
        if n = 0 then Vector.fromList []
        else
          let
            fun loop (i, left, acc) =
              if i >= n then Vector.fromList (List.rev acc)
              else
                let
                  val di = #date (Vector.sub (sorted, i))
                  fun advance l =
                    if l < i andalso CivilDate.diffDays (#date (Vector.sub (sorted, l)), di) >= windowDays then
                      advance (l + 1)
                    else l
                  val left' = advance left
                  val winLen = i - left' + 1
                  val win = Vector.tabulate (winLen, fn k => Vector.sub (sorted, left' + k))
                  val res = {date = di, value = reduce win}
                in
                  loop (i + 1, left', res :: acc)
                end
          in
            loop (0, 0, [])
          end
      end

  fun rollingWindowCount {windowSize, reduce} (xs : 'a timed vector) : 'b timed vector =
    if windowSize <= 0 then
      serErr "rollingWindowCount: windowSize must be positive"
    else
      let
        val sorted = sortByDate xs
        val n = Vector.length sorted
      in
        if n = 0 then Vector.fromList []
        else
          Vector.tabulate (n, fn i =>
            let
              val start = Int.max (0, i - windowSize + 1)
              val winLen = i - start + 1
              val win = Vector.tabulate (winLen, fn k => Vector.sub (sorted, start + k))
              val di = #date (Vector.sub (sorted, i))
            in
              {date = di, value = reduce win}
            end)
      end

  fun asOfJoin {maxStaleDays} (lefts : 'a timed vector, rights : 'b timed vector)
               : {date : CivilDate.t, left : 'a, right : 'b option} vector =
    let
      val () =
        case maxStaleDays of
          SOME m => if m < 0 then serErr "asOfJoin: maxStaleDays must be non-negative" else ()
        | NONE => ()
      val lLen = Vector.length lefts
    in
      if lLen = 0 then Vector.fromList []
      else
        let
          val rSorted = sortByDate rights
          val rLen = Vector.length rSorted

          fun matchRight (lDate, rPtr) =
            let
              fun advance p =
                if p + 1 < rLen
                   andalso CivilDate.compare (#date (Vector.sub (rSorted, p + 1)), lDate) <> GREATER
                then advance (p + 1)
                else p
              val p' = advance rPtr
              val rOpt =
                if p' < 0 then NONE
                else
                  let
                    val rObs = Vector.sub (rSorted, p')
                  in
                    case maxStaleDays of
                      NONE => SOME (#value rObs)
                    | SOME maxD =>
                        if CivilDate.diffDays (#date rObs, lDate) <= maxD then
                          SOME (#value rObs)
                        else NONE
                  end
            in
              (p', rOpt)
            end
        in
          if isSortedByDate lefts then
            let
              fun sweep (i, rPtr, acc) =
                if i >= lLen then Vector.fromList (List.rev acc)
                else
                  let
                    val lObs = Vector.sub (lefts, i)
                    val (rPtr', rOpt) = matchRight (#date lObs, rPtr)
                    val row = {date = #date lObs, left = #value lObs, right = rOpt}
                  in
                    sweep (i + 1, rPtr', row :: acc)
                  end
            in
              sweep (0, ~1, [])
            end
          else
            let
              val indexed = List.tabulate (lLen, fn i => (i, Vector.sub (lefts, i)))
              val lSorted =
                stableSort
                  (fn ((_, a), (_, b)) => CivilDate.compare (#date a, #date b))
                  indexed
              val firstRow : {date : CivilDate.t, left : 'a, right : 'b option} = {
                date = #date (Vector.sub (lefts, 0)),
                left = #value (Vector.sub (lefts, 0)),
                right = NONE
              }
              val outArr = Array.array (lLen, firstRow)
              fun sweep (xs : (int * 'a timed) list, rPtr : int)
                        : {date : CivilDate.t, left : 'a, right : 'b option} vector =
                case xs of
                  [] => Array.vector outArr
                | (origIdx, lObs) :: rest =>
                    let
                      val (rPtr', rOpt) = matchRight (#date lObs, rPtr)
                      val row : {date : CivilDate.t, left : 'a, right : 'b option} =
                        {date = #date lObs, left = #value lObs, right = rOpt}
                    in
                      Array.update (outArr, origIdx, row);
                      sweep (rest, rPtr')
                    end
            in
              sweep (lSorted, ~1)
            end
        end
    end

  (* ---- Multi-Scale Hierarchical Calendar Ticks ---- *)

  val patYear = CalendarFormat.compileCldr "yyyy"
  val patYearEra = CalendarFormat.compileCldr "y G"
  val patEraYear = CalendarFormat.compileCldr "G y"
  val patQuarterYear = CalendarFormat.compileCldr "QQQ yyyy"
  val patQuarterEraYear = CalendarFormat.compileCldr "QQQ G y"
  val patQuarter = CalendarFormat.compileCldr "QQQ"
  val patMonthYear = CalendarFormat.compileCldr "MMM yyyy"
  val patMonthEraYear = CalendarFormat.compileCldr "MMM G y"
  val patMonth = CalendarFormat.compileCldr "MMM"
  val patMonthDayYear = CalendarFormat.compileCldr "MMM d, yyyy"
  val patMonthDayEraYear = CalendarFormat.compileCldr "MMM d, G y"
  val patMonthDay = CalendarFormat.compileCldr "MMM d"
  val patDayOnly = CalendarFormat.compileCldr "d"
  val patDateHourMin = CalendarFormat.compileCldr "MMM d HH:mm"
  val patHourMin = CalendarFormat.compileCldr "HH:mm"
  val patDateHourMinSec = CalendarFormat.compileCldr "MMM d HH:mm:ss"
  val patHourMinSec = CalendarFormat.compileCldr "HH:mm:ss"
  val patDateHourMinSec1 = CalendarFormat.compileCldr "MMM d HH:mm:ss.S"
  val patHourMinSec1 = CalendarFormat.compileCldr "HH:mm:ss.S"
  val patDateHourMinSec3 = CalendarFormat.compileCldr "MMM d HH:mm:ss.SSS"
  val patHourMinSec3 = CalendarFormat.compileCldr "HH:mm:ss.SSS"
  val patDateFullTime = CalendarFormat.compileCldr "yyyy-MM-dd HH:mm:ss"

  fun dateToCoord (d : CivilDate.t) : real =
    Real.fromInt (CivilDate.toUnixDays d)

  fun instantToCoord (inst : DateTime.instant) : real =
    let
      val (secs, nanos) = DateTime.instantToEpochSeconds inst
    in
      Real.fromLargeInt secs + Real.fromInt nanos / 1.0e9
    end

  fun needsEraPrefix (sys : CalendarSystem.system, era : int) : bool =
    case sys of
      CalendarSystem.Japanese => era <> 0
    | CalendarSystem.Chinese => true
    | _ => false

  fun needsBceSuffix (sys : CalendarSystem.system, era : int) : bool =
    case sys of
      CalendarSystem.Gregorian => era = 0
    | CalendarSystem.Julian => era = 0
    | CalendarSystem.JulianGregorian _ => era = 0
    | _ => false

  fun formatYearBucket (sys, loc, b : CalendarSystem.bucket) : string =
    let val bp = CalendarSystem.bucketParts b
    in
      if needsEraPrefix (sys, #era bp) then
        CalendarFormat.formatBucket (loc, patEraYear) b
      else if needsBceSuffix (sys, #era bp) then
        CalendarFormat.formatBucket (loc, patYearEra) b
      else
        CalendarFormat.formatBucket (loc, patYear) b
    end

  fun formatQuarterBucket (sys, loc, b : CalendarSystem.bucket, showYear : bool) : string =
    if not showYear then
      CalendarFormat.formatBucket (loc, patQuarter) b
    else
      let val bp = CalendarSystem.bucketParts b
      in
        if needsEraPrefix (sys, #era bp) then
          CalendarFormat.formatBucket (loc, patQuarterEraYear) b
        else
          CalendarFormat.formatBucket (loc, patQuarterYear) b
      end

  fun formatMonthBucket (sys, loc, b : CalendarSystem.bucket, showYear : bool) : string =
    if not showYear then
      CalendarFormat.formatBucket (loc, patMonth) b
    else
      let val bp = CalendarSystem.bucketParts b
      in
        if needsEraPrefix (sys, #era bp) then
          CalendarFormat.formatBucket (loc, patMonthEraYear) b
        else
          CalendarFormat.formatBucket (loc, patMonthYear) b
      end

  fun formatDayFull (sys, loc, d : CivilDate.t) : string =
    let val cd = CalendarSystem.fromCivilDate sys d
    in
      if needsEraPrefix (sys, #era cd) then
        CalendarFormat.formatCalDate (loc, patMonthDayEraYear) cd
      else
        CalendarFormat.formatCalDate (loc, patMonthDayYear) cd
    end

  fun formatDayHier (sys, loc, d : CivilDate.t, prevOpt : (int * int * int * bool) option, compactDay : bool)
                    : string * (int * int * int * bool) =
    let
      val cd = CalendarSystem.fromCivilDate sys d
      val key = (#era cd, #year cd, #month cd, #isLeapMonth cd)
      val label =
        case prevOpt of
          NONE => formatDayFull (sys, loc, d)
        | SOME (pe, py, pm, pl) =>
            if pe <> #era cd orelse py <> #year cd then
              formatDayFull (sys, loc, d)
            else if pm <> #month cd orelse pl <> #isLeapMonth cd orelse not compactDay then
              CalendarFormat.formatCalDate (loc, patMonthDay) cd
            else
              CalendarFormat.formatCalDate (loc, patDayOnly) cd
    in
      (label, key)
    end

  fun bucketStartDate (b : CalendarSystem.bucket) : CivilDate.t =
    case DateRange.bounds (CalendarSystem.bucketRange b) of
      SOME {first, ...} => first
    | NONE => CivilDate.unixEpoch

  fun pickNiceYearStep (rawYears : real) : int =
    if rawYears <= 1.2 then 1
    else
      let
        fun loop mult =
          if Real.fromInt (1 * mult) >= rawYears * 0.75 then 1 * mult
          else if Real.fromInt (2 * mult) >= rawYears * 0.75 then 2 * mult
          else if Real.fromInt (5 * mult) >= rawYears * 0.75 then 5 * mult
          else if mult > 10000000 then mult * 10
          else loop (mult * 10)
      in
        loop 1
      end

  fun sortTicks (tks : axis_tick list) : axis_tick list =
    stableSort
      (fn (a : axis_tick, b : axis_tick) =>
        case Real.compare (#value a, #value b) of
          EQUAL =>
            if #major a andalso not (#major b) then LESS
            else if not (#major a) andalso #major b then GREATER
            else EQUAL
        | other => other)
      tks

  fun dedupTicks (tks : axis_tick list) : axis_tick list =
    let
      fun go ([], acc) = List.rev acc
        | go (t :: rest, []) = go (rest, [t])
        | go (t :: rest, prev :: accRest) =
            if Real.abs (#value t - #value prev) <= 1.0e~9 then
              if #major t andalso not (#major prev) then go (rest, t :: accRest)
              else go (rest, prev :: accRest)
            else
              go (rest, t :: prev :: accRest)
    in
      go (sortTicks tks, [])
    end

  fun collectBucketRange (sys, grain, lo, hi, stepN, maxOut) : CalendarSystem.bucket list =
    let
      val b0 = CalendarSystem.bucketOf (sys, grain) lo
      val startB =
        if CivilDate.compare (bucketStartDate b0, lo) = LESS then
          (CalendarSystem.stepBucket (b0, 1) handle CivilDate.CalendarError _ => b0)
        else b0
      fun loop (cur, count, acc) =
        if count >= maxOut then List.rev acc
        else
          let val d = bucketStartDate cur
          in
            if CivilDate.compare (d, hi) = GREATER then List.rev acc
            else
              let
                val acc' = if CivilDate.compare (d, lo) <> LESS then cur :: acc else acc
                val nextOpt =
                  SOME (CalendarSystem.stepBucket (cur, stepN))
                  handle CivilDate.CalendarError _ => NONE
              in
                case nextOpt of
                  NONE => List.rev acc'
                | SOME nxt =>
                    if CalendarSystem.compareBucket (nxt, cur) <> GREATER then List.rev acc'
                    else loop (nxt, count + 1, acc')
              end
          end
    in
      loop (startB, 0, [])
    end

  fun dateTicksYearly (sys, loc, lo, hi, yStep) : axis_tick list =
    let
      val b0 = CalendarSystem.bucketOf (sys, CalendarSystem.GrainYear) lo
      val bFirst =
        if CivilDate.compare (bucketStartDate b0, lo) = LESS then
          (CalendarSystem.stepBucket (b0, 1) handle CivilDate.CalendarError _ => b0)
        else b0
      val startB =
        if yStep <= 1 then bFirst
        else
          let
            val bp = CalendarSystem.bucketParts bFirst
            val y = #year bp
            val rem = y mod yStep
            val descendingEra =
              #era bp = 0
              andalso (case sys of
                         CalendarSystem.IsoWeek => false
                       | CalendarSystem.Fiscal _ => false
                       | CalendarSystem.Chinese => false
                       | CalendarSystem.Japanese => false
                       | _ => true)
            val shift =
              if rem = 0 then 0
              else if descendingEra then rem
              else yStep - rem
          in
            if shift = 0 then bFirst
            else (CalendarSystem.stepBucket (bFirst, shift) handle CivilDate.CalendarError _ => bFirst)
          end
      fun loop (cur, count, acc) =
        if count >= 128 then List.rev acc
        else
          let val d = bucketStartDate cur
          in
            if CivilDate.compare (d, hi) = GREATER then List.rev acc
            else
              let
                val tk = {value = dateToCoord d, label = formatYearBucket (sys, loc, cur), major = true}
                val acc' = if CivilDate.compare (d, lo) <> LESS then tk :: acc else acc
                val nextOpt =
                  SOME (CalendarSystem.stepBucket (cur, yStep))
                  handle CivilDate.CalendarError _ => NONE
              in
                case nextOpt of
                  NONE => List.rev acc'
                | SOME nxt =>
                    if CalendarSystem.compareBucket (nxt, cur) <> GREATER then List.rev acc'
                    else loop (nxt, count + 1, acc')
              end
          end
      val majors = loop (startB, 0, [])
      val minors =
        if yStep = 1 andalso List.length majors <= 8 then
          List.map (fn b => {value = dateToCoord (bucketStartDate b), label = "", major = false})
            (collectBucketRange (sys, CalendarSystem.GrainQuarter, lo, hi, 1, 64))
        else if yStep = 2 orelse yStep = 5 then
          List.map (fn b => {value = dateToCoord (bucketStartDate b), label = "", major = false})
            (collectBucketRange (sys, CalendarSystem.GrainYear, lo, hi, 1, 64))
        else []
    in
      dedupTicks (majors @ minors)
    end

  fun dateTicksQuarterly (sys, loc, lo, hi, qStep) : axis_tick list =
    let
      val bs = collectBucketRange (sys, CalendarSystem.GrainQuarter, lo, hi, qStep, 128)
      fun labelAll ([], _, acc) = List.rev acc
        | labelAll (b :: rest, prevOpt, acc) =
            let
              val bp = CalendarSystem.bucketParts b
              val key = (#era bp, #year bp)
              val showYr = case prevOpt of NONE => true | SOME pk => pk <> key
              val tk = {
                value = dateToCoord (bucketStartDate b),
                label = formatQuarterBucket (sys, loc, b, showYr),
                major = true
              }
            in
              labelAll (rest, SOME key, tk :: acc)
            end
      val majors = labelAll (bs, NONE, [])
      val minors =
        if qStep = 1 andalso List.length majors <= 10 then
          List.map (fn b => {value = dateToCoord (bucketStartDate b), label = "", major = false})
            (collectBucketRange (sys, CalendarSystem.GrainMonth, lo, hi, 1, 64))
        else []
    in
      dedupTicks (majors @ minors)
    end

  fun dateTicksMonthly (sys, loc, lo, hi, mStep) : axis_tick list =
    let
      val bs = collectBucketRange (sys, CalendarSystem.GrainMonth, lo, hi, mStep, 128)
      fun labelAll ([], _, acc) = List.rev acc
        | labelAll (b :: rest, prevOpt, acc) =
            let
              val bp = CalendarSystem.bucketParts b
              val key = (#era bp, #year bp)
              val showYr = case prevOpt of NONE => true | SOME pk => pk <> key
              val tk = {
                value = dateToCoord (bucketStartDate b),
                label = formatMonthBucket (sys, loc, b, showYr),
                major = true
              }
            in
              labelAll (rest, SOME key, tk :: acc)
            end
      val majors = labelAll (bs, NONE, [])
      val minors =
        if mStep > 1 andalso List.length majors <= 12 then
          List.map (fn b => {value = dateToCoord (bucketStartDate b), label = "", major = false})
            (collectBucketRange (sys, CalendarSystem.GrainMonth, lo, hi, 1, 64))
        else []
    in
      dedupTicks (majors @ minors)
    end

  fun dateTicksWeekly (sys, loc, lo, hi, wStep) : axis_tick list =
    let
      val firstMonOpt =
        SOME (CivilDate.onOrAfterWeekday (lo, CivilDate.Mon))
        handle CivilDate.CalendarError _ => NONE
      val stepDays = 7 * wStep
      fun loop (d, prevOpt, count, acc) =
        if count >= 128 orelse CivilDate.compare (d, hi) = GREATER then List.rev acc
        else
          let
            val (lbl, key) = formatDayHier (sys, loc, d, prevOpt, false)
            val tk = {value = dateToCoord d, label = lbl, major = true}
            val nextOpt =
              SOME (CivilDate.addDays (d, stepDays))
              handle CivilDate.CalendarError _ => NONE
          in
            case nextOpt of
              NONE => List.rev (tk :: acc)
            | SOME nxt => loop (nxt, SOME key, count + 1, tk :: acc)
          end
      val majors =
        case firstMonOpt of
          NONE => []
        | SOME firstMon => loop (firstMon, NONE, 0, [])
      val minors =
        if wStep = 1 andalso CivilDate.diffDays (lo, hi) <= 45 then
          let
            fun dLoop (d, count, acc) =
              if count >= 64 orelse CivilDate.compare (d, hi) = GREATER then List.rev acc
              else
                let
                  val tk = {value = dateToCoord d, label = "", major = false}
                  val nextOpt = SOME (CivilDate.addDays (d, 1)) handle CivilDate.CalendarError _ => NONE
                in
                  case nextOpt of
                    NONE => List.rev (tk :: acc)
                  | SOME nxt => dLoop (nxt, count + 1, tk :: acc)
                end
          in dLoop (lo, 0, []) end
        else []
    in
      dedupTicks (majors @ minors)
    end

  fun dateTicksDaily (sys, loc, lo, hi, dStep) : axis_tick list =
    let
      val step = Int.max (1, dStep)
      val compact = step = 1
      fun loop (d, prevOpt, count, acc) =
        if count >= 128 orelse CivilDate.compare (d, hi) = GREATER then List.rev acc
        else
          let
            val (lbl, key) = formatDayHier (sys, loc, d, prevOpt, compact)
            val tk = {value = dateToCoord d, label = lbl, major = true}
            val nextOpt = SOME (CivilDate.addDays (d, step)) handle CivilDate.CalendarError _ => NONE
          in
            case nextOpt of
              NONE => List.rev (tk :: acc)
            | SOME nxt => loop (nxt, SOME key, count + 1, tk :: acc)
          end
      val majors = loop (lo, NONE, 0, [])
      val minors =
        if step > 1 andalso CivilDate.diffDays (lo, hi) <= 60 then
          let
            fun dLoop (d, count, acc) =
              if count >= 64 orelse CivilDate.compare (d, hi) = GREATER then List.rev acc
              else
                let
                  val tk = {value = dateToCoord d, label = "", major = false}
                  val nextOpt = SOME (CivilDate.addDays (d, 1)) handle CivilDate.CalendarError _ => NONE
                in
                  case nextOpt of
                    NONE => List.rev (tk :: acc)
                  | SOME nxt => dLoop (nxt, count + 1, tk :: acc)
                end
          in dLoop (lo, 0, []) end
        else []
    in
      dedupTicks (majors @ minors)
    end

  fun countMajors (tks : axis_tick list) : int =
    List.foldl (fn (tk, n) => if #major tk then n + 1 else n) 0 tks

  fun autoDateTicks {system, locale, first, last, targetCount} : axis_tick list =
    let
      val (lo, hi) =
        if CivilDate.compare (first, last) = GREATER then (last, first)
        else (first, last)
      val target = Int.max (2, Int.min (64, targetCount))
      val spanDays = CivilDate.diffDays (lo, hi)
    in
      if spanDays = 0 then
        [{value = dateToCoord lo, label = formatDayFull (system, locale, lo), major = true}]
      else
        let
          val approxStep = Real.fromInt spanDays / Real.fromInt target
          fun fallbackEndpoints () =
            let
              val (lbl1, k1) = formatDayHier (system, locale, lo, NONE, false)
              val (lbl2, _) = formatDayHier (system, locale, hi, SOME k1, false)
            in
              [
                {value = dateToCoord lo, label = lbl1, major = true},
                {value = dateToCoord hi, label = lbl2, major = true}
              ]
            end

          fun tryCascade level =
            let
              val tks =
                case level of
                  0 => dateTicksYearly (system, locale, lo, hi, pickNiceYearStep (approxStep / 365.2425))
                | 1 => dateTicksYearly (system, locale, lo, hi, 1)
                | 2 => dateTicksQuarterly (system, locale, lo, hi, 2)
                | 3 => dateTicksQuarterly (system, locale, lo, hi, 1)
                | 4 => dateTicksMonthly (system, locale, lo, hi, 2)
                | 5 => dateTicksMonthly (system, locale, lo, hi, 1)
                | 6 => dateTicksWeekly (system, locale, lo, hi, 2)
                | 7 => dateTicksWeekly (system, locale, lo, hi, 1)
                | 8 =>
                    let
                      val ds =
                        if approxStep >= 3.5 then 5
                        else if approxStep >= 2.2 then 3
                        else if approxStep >= 1.3 then 2
                        else 1
                    in dateTicksDaily (system, locale, lo, hi, ds) end
                | _ => dateTicksDaily (system, locale, lo, hi, 1)
            in
              if countMajors tks >= 2 then tks
              else if level < 9 then tryCascade (level + 1)
              else fallbackEndpoints ()
            end

          val startLevel =
            if approxStep >= 320.0 then 0
            else if approxStep >= 240.0 then 1
            else if approxStep >= 135.0 then 2
            else if approxStep >= 68.0 then 3
            else if approxStep >= 45.0 then 4
            else if approxStep >= 20.0 then 5
            else if approxStep >= 10.5 then 6
            else if approxStep >= 5.5 then 7
            else 8
        in
          tryCascade startLevel
        end
    end

  (* ---- Instant Ticks (Zoned Multi-Scale) ---- *)

  val instantStepCandidatesNs : IntInf.int list = [
    IntInf.fromInt 10000000,         (* 10 ms *)
    IntInf.fromInt 20000000,         (* 20 ms *)
    IntInf.fromInt 50000000,         (* 50 ms *)
    IntInf.fromInt 100000000,        (* 100 ms *)
    IntInf.fromInt 200000000,        (* 200 ms *)
    IntInf.fromInt 500000000,        (* 500 ms *)
    IntInf.fromInt 1000000000,       (* 1 s *)
    IntInf.fromInt 2000000000,       (* 2 s *)
    IntInf.fromInt 5000000000,       (* 5 s *)
    IntInf.fromInt 10000000000,      (* 10 s *)
    IntInf.fromInt 15000000000,      (* 15 s *)
    IntInf.fromInt 30000000000,      (* 30 s *)
    IntInf.fromInt 60000000000,      (* 1 m *)
    IntInf.fromInt 120000000000,     (* 2 m *)
    IntInf.fromInt 300000000000,     (* 5 m *)
    IntInf.fromInt 600000000000,     (* 10 m *)
    IntInf.fromInt 900000000000,     (* 15 m *)
    IntInf.fromInt 1800000000000,    (* 30 m *)
    IntInf.fromInt 3600000000000,    (* 1 h *)
    IntInf.fromInt 7200000000000,    (* 2 h *)
    IntInf.fromInt 10800000000000,   (* 3 h *)
    IntInf.fromInt 21600000000000,   (* 6 h *)
    IntInf.fromInt 43200000000000,   (* 12 h *)
    IntInf.fromInt 86400000000000    (* 24 h *)
  ]

  fun pickInstantStepNs (approxSec : real) : IntInf.int =
    let
      val targetNs = approxSec * 1.0e9
      fun pick [last] = last
        | pick (s :: rest) =
            if Real.fromLargeInt s >= targetNs * 0.72 then s
            else pick rest
        | pick [] = IntInf.fromInt nanosPerSec
    in
      pick instantStepCandidatesNs
    end

  fun formatInstantLabel (loc : CalendarFormat.locale, z : TimeZone.zoned,
                          stepNs : IntInf.int, showDate : bool) : string =
    let
      val secNs = IntInf.fromInt nanosPerSec
      val minNs = IntInf.fromInt nanosPerMin
      val hunMsNs = IntInf.fromInt 100000000
      val pat =
        if IntInf.>= (stepNs, minNs) then
          if showDate then patDateHourMin else patHourMin
        else if IntInf.>= (stepNs, secNs) then
          if showDate then patDateHourMinSec else patHourMinSec
        else if IntInf.>= (stepNs, hunMsNs) then
          if showDate then patDateHourMinSec1 else patHourMinSec1
        else
          if showDate then patDateHourMinSec3 else patHourMinSec3
    in
      CalendarFormat.formatZoned (loc, pat) z
    end

  fun autoInstantTicks {zone, locale, start, stop, targetCount} : axis_tick list =
    let
      val (lo, hi) =
        if DateTime.compareInstant (start, stop) = GREATER then (stop, start)
        else (start, stop)
      val target = Int.max (2, Int.min (64, targetCount))
      val spanSec = DateTime.durationToSecondsReal (DateTime.instantDiff (lo, hi))
    in
      if spanSec <= 0.0 then
        let val z = TimeZone.fromInstant (zone, lo)
        in [{value = instantToCoord lo, label = CalendarFormat.formatZoned (locale, patDateFullTime) z, major = true}] end
      else
        let
          fun tryMultiDay () =
            let
              val zLo = TimeZone.fromInstant (zone, lo)
              val zHi = TimeZone.fromInstant (zone, hi)
              val dLo = DateTime.plainDate (#localPlain zLo)
              val dHi = DateTime.plainDate (#localPlain zHi)
              val dateTicks =
                autoDateTicks {
                  system = CalendarSystem.Gregorian,
                  locale = locale,
                  first = dLo,
                  last = dHi,
                  targetCount = target
                }
              val mapped =
                List.mapPartial (fn tk =>
                  let
                    val d = CivilDate.fromUnixDays (Real.round (#value tk))
                    val p = DateTime.makePlain (d, TimeOfDay.midnight)
                    val z = TimeZone.resolveLocal TimeZone.DisambiguateCompatible (zone, p)
                    val inst = #instant z
                  in
                    if DateTime.compareInstant (inst, lo) <> LESS
                       andalso DateTime.compareInstant (inst, hi) <> GREATER then
                      SOME {value = instantToCoord inst, label = #label tk, major = #major tk}
                    else NONE
                  end handle _ => NONE) dateTicks
            in
              dedupTicks mapped
            end

          fun buildIntraday (stepNs : IntInf.int) : axis_tick list =
            let
              val minNs = IntInf.fromInt nanosPerMin
              val stepDur = DateTime.durationFromNanos stepNs
            in
              if IntInf.>= (stepNs, minNs) then
                (* Align to local wall-clock midnight in zone, preserving both occurrences of DST fall-back folds. *)
                let
                  val zLo = TimeZone.fromInstant (zone, lo)
                  val zHi = TimeZone.fromInstant (zone, hi)
                  val pLo = #localPlain zLo
                  val pHi = #localPlain zHi
                  fun minPlain (a, b) =
                    if DateTime.comparePlain (a, b) = GREATER then b else a
                  val basePlain0 = minPlain (pLo, pHi)
                  val basePlain =
                    case TimeZone.nextTransition (zone, lo) of
                      SOME tr =>
                        if DateTime.compareInstant (#at tr, hi) <> GREATER
                           andalso #offsetSec (#afterInfo tr) < #offsetSec (#beforeInfo tr) then
                          (minPlain (basePlain0, #localPlain (TimeZone.fromInstant (zone, #at tr)))
                           handle CivilDate.CalendarError _ => basePlain0)
                        else basePlain0
                    | NONE => basePlain0
                  val d0 = DateTime.plainDate basePlain
                  val todNs = IntInf.fromInt (TimeOfDay.toNanos (DateTime.plainTime basePlain))
                  val rem = IntInf.mod (todNs, stepNs)
                  val firstOffset = if rem = IntInf.fromInt 0 then todNs else IntInf.+ (IntInf.- (todNs, rem), stepNs)
                  val dayNsBig = IntInf.fromInt nanosPerDay
                  val startPlainOpt =
                    if IntInf.>= (firstOffset, dayNsBig) then
                      (SOME (DateTime.makePlain (
                         CivilDate.addDays (d0, 1),
                         TimeOfDay.fromNanos (IntInf.toInt (IntInf.- (firstOffset, dayNsBig)))))
                       handle CivilDate.CalendarError _ => NONE)
                    else
                      SOME (DateTime.makePlain (d0, TimeOfDay.fromNanos (IntInf.toInt firstOffset)))

                  fun resolveCandidates (pCur : DateTime.plain) : (DateTime.instant * TimeZone.zoned) list option =
                    (case TimeZone.lookupLocal (zone, pCur) of
                       TimeZone.Unique {instant, info} =>
                         SOME [(instant, {instant = instant, zone = zone, localPlain = pCur, info = info})]
                     | TimeZone.AmbiguousFold {earlier, earlierInfo, later, laterInfo} =>
                         SOME [
                           (earlier, {instant = earlier, zone = zone, localPlain = pCur, info = earlierInfo}),
                           (later, {instant = later, zone = zone, localPlain = pCur, info = laterInfo})
                         ]
                     | TimeZone.SkippedGap _ =>
                         let
                           val z = TimeZone.resolveLocal TimeZone.DisambiguateCompatible (zone, pCur)
                         in
                           SOME [(#instant z, z)]
                         end)
                    handle CivilDate.CalendarError _ => NONE

                  fun collect (pCur, count, acc) =
                    if count >= 128 then acc
                    else
                      let
                        val candsOpt = resolveCandidates pCur
                        val stopNow =
                          case candsOpt of
                            NONE => false
                          | SOME [] => false
                          | SOME ((earliestInst, _) :: _) =>
                              DateTime.comparePlain (pCur, pHi) = GREATER
                              andalso DateTime.compareInstant (earliestInst, hi) = GREATER
                      in
                        if stopNow then acc
                        else
                          let
                            val acc' =
                              case candsOpt of
                                NONE => acc
                              | SOME cands =>
                                  List.foldl (fn (pair as (inst, _), a) =>
                                    if DateTime.compareInstant (inst, lo) <> LESS
                                       andalso DateTime.compareInstant (inst, hi) <> GREATER then
                                      pair :: a
                                    else a) acc cands
                            val nextOpt =
                              SOME (DateTime.plainAddDuration (pCur, stepDur))
                              handle CivilDate.CalendarError _ => NONE
                          in
                            case nextOpt of
                              NONE => acc'
                            | SOME nxt => collect (nxt, count + 1, acc')
                          end
                      end

                  fun formatChrono ([], _, acc) = List.rev acc
                    | formatChrono ((inst, z) :: rest, prevDateOpt, acc) =
                        let
                          val curD = DateTime.plainDate (#localPlain z)
                          val showD =
                            case prevDateOpt of
                              NONE => true
                            | SOME pd => CivilDate.compare (pd, curD) <> EQUAL
                          val tk = {
                            value = instantToCoord inst,
                            label = formatInstantLabel (locale, z, stepNs, showD),
                            major = true
                          }
                        in
                          formatChrono (rest, SOME curD, tk :: acc)
                        end
                in
                  case startPlainOpt of
                    NONE => []
                  | SOME startPlain =>
                      let
                        val rawPairs = collect (startPlain, 0, [])
                        val sortedPairs =
                          stableSort (fn ((a, _), (b, _)) => DateTime.compareInstant (a, b)) rawPairs
                        fun dedupPairs [] = []
                          | dedupPairs [x] = [x]
                          | dedupPairs (x :: y :: rest) =
                              if DateTime.compareInstant (#1 x, #1 y) = EQUAL then dedupPairs (x :: rest)
                              else x :: dedupPairs (y :: rest)
                      in
                        dedupTicks (formatChrono (dedupPairs sortedPairs, NONE, []))
                      end
                end
              else
                (* Sub-minute: step exact UTC instants aligned to stepNs. *)
                let
                  val loNs = DateTime.instantToEpochNanos lo
                  val hiNs = DateTime.instantToEpochNanos hi
                  val rem = IntInf.mod (loNs, stepNs)
                  val firstNs =
                    if rem = IntInf.fromInt 0 then loNs
                    else IntInf.+ (IntInf.- (loNs, rem), stepNs)
                  fun loop (curNs, prevDateOpt, count, acc) =
                    if count >= 128 orelse IntInf.> (curNs, hiNs) then List.rev acc
                    else
                      let
                        val inst = DateTime.instantFromEpochNanos curNs
                        val z = TimeZone.fromInstant (zone, inst)
                        val curD = DateTime.plainDate (#localPlain z)
                        val showD =
                          case prevDateOpt of
                            NONE => true
                          | SOME pd => CivilDate.compare (pd, curD) <> EQUAL
                        val tk = {
                          value = instantToCoord inst,
                          label = formatInstantLabel (locale, z, stepNs, showD),
                          major = true
                        }
                      in
                        loop (IntInf.+ (curNs, stepNs), SOME curD, count + 1, tk :: acc)
                      end
                in
                  dedupTicks (loop (firstNs, NONE, 0, []))
                end
            end

          fun fallbackTwo () =
            let
              val zLo = TimeZone.fromInstant (zone, lo)
              val zHi = TimeZone.fromInstant (zone, hi)
              val stepNs = pickInstantStepNs (spanSec / 2.0)
              val sameDay = CivilDate.compare (DateTime.plainDate (#localPlain zLo), DateTime.plainDate (#localPlain zHi)) = EQUAL
            in
              [
                {value = instantToCoord lo, label = formatInstantLabel (locale, zLo, stepNs, true), major = true},
                {value = instantToCoord hi, label = formatInstantLabel (locale, zHi, stepNs, not sameDay), major = true}
              ]
            end

          val initial =
            if spanSec >= 86400.0 * 3.0 then
              let val md = tryMultiDay ()
              in if countMajors md >= 2 then md else buildIntraday (pickInstantStepNs (spanSec / Real.fromInt target)) end
            else
              buildIntraday (pickInstantStepNs (spanSec / Real.fromInt target))
        in
          if countMajors initial >= 2 then initial
          else
            let val finer = buildIntraday (pickInstantStepNs (spanSec / Real.fromInt (target * 2)))
            in if countMajors finer >= 2 then finer else fallbackTwo () end
        end
    end

  (* ---- Gap-Compressed Business-Day Ticks ---- *)

  fun autoBusinessDayTicks {calendar, locale, first, last, targetCount} : axis_tick list =
    let
      val (lo, hi) =
        if CivilDate.compare (first, last) = GREATER then (last, first)
        else (first, last)
      val target = Int.max (2, Int.min (64, targetCount))
      val origin = BusinessCalendar.adjust BusinessCalendar.Following (calendar, lo)
      val lastBiz = BusinessCalendar.adjust BusinessCalendar.Preceding (calendar, hi)
      fun bizCoord d = Real.fromInt (BusinessCalendar.businessDaysBetween (calendar, origin, d))
    in
      if CivilDate.compare (origin, lastBiz) = GREATER then
        [{value = 0.0, label = formatDayFull (CalendarSystem.Gregorian, locale, origin), major = true}]
      else
        let
          val totalBiz = BusinessCalendar.businessDaysBetween (calendar, origin, lastBiz)
        in
          if totalBiz <= 0 then
            [{value = 0.0, label = formatDayFull (CalendarSystem.Gregorian, locale, origin), major = true}]
          else
            let
              fun directBusinessStep () =
                let
                  val raw = Real.fromInt totalBiz / Real.fromInt target
                  val bStep =
                    if raw <= 1.2 then 1
                    else if raw <= 2.3 then 2
                    else if raw <= 5.5 then 5
                    else if raw <= 11.0 then 10
                    else if raw <= 22.0 then 20
                    else Int.max (1, Real.round raw)
                  fun loop (k, prevOpt, count, acc) =
                    if count >= 128 orelse k > totalBiz then List.rev acc
                    else
                      let
                        val d = BusinessCalendar.addBusinessDays (calendar, origin, k)
                        val (lbl, key) = formatDayHier (CalendarSystem.Gregorian, locale, d, prevOpt, bStep = 1)
                        val tk = {value = Real.fromInt k, label = lbl, major = true}
                      in
                        loop (k + bStep, SOME key, count + 1, tk :: acc)
                      end
                  val majors = loop (0, NONE, 0, [])
                in
                  if countMajors majors >= 2 then dedupTicks majors
                  else
                    let
                      val (l1, k1) = formatDayHier (CalendarSystem.Gregorian, locale, origin, NONE, false)
                      val (l2, _) = formatDayHier (CalendarSystem.Gregorian, locale, lastBiz, SOME k1, false)
                    in
                      [
                        {value = 0.0, label = l1, major = true},
                        {value = Real.fromInt totalBiz, label = l2, major = true}
                      ]
                    end
                end
            in
              if totalBiz < 30 then
                directBusinessStep ()
              else
                let
                  val calTicks =
                    autoDateTicks {
                      system = CalendarSystem.Gregorian,
                      locale = locale,
                      first = origin,
                      last = lastBiz,
                      targetCount = target
                    }
                  val snapped =
                    List.mapPartial (fn tk =>
                      let
                        val dRaw = CivilDate.fromUnixDays (Real.round (#value tk))
                        val dBiz = BusinessCalendar.adjust BusinessCalendar.Following (calendar, dRaw)
                      in
                        if CivilDate.compare (dBiz, origin) <> LESS
                           andalso CivilDate.compare (dBiz, lastBiz) <> GREATER then
                          SOME {value = bizCoord dBiz, label = #label tk, major = #major tk}
                        else NONE
                      end handle _ => NONE) calTicks
                  val deduped = dedupTicks snapped
                in
                  if countMajors deduped >= 2 then deduped
                  else directBusinessStep ()
                end
            end
        end
    end
end
