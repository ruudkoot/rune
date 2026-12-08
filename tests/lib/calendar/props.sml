(* libraries: test/unit calendar *)
(* Deterministic QuickCheck-style randomized property laws for lib/calendar
   (docs/plans/lib/calendar.md, M11):
     1. CivilDate bijections (YMD, Ordinal, ISO week, JDN/MJD/UnixDays),
        addDays invertibility, diffDays antisymmetry, diffPeriod round-trip.
     2. DateTime.duration Abelian group laws, TimeOfDay rounding & wrap
        invertibility, DateTime.plain & DateTime.instant offset/epoch round-trips.
     3. DateRange.set canonical coalescing & Boolean algebra laws (idempotence,
        commutativity, associativity, distributivity, De Morgan) and Allen's 13
        relations converse symmetry across discrete & continuous intervals.
     4. All 16 CalendarSystem round-trips & pivot bucket contiguous tiling,
        stepBucket invertibility, and compareBucket monotonicity.
     5. BusinessCalendar businessDaysBetween / addBusinessDays invertibility,
        adjust idempotence, and yearFractionRational non-negativity, reduced
        fractions, and exact rational additivity.
     6. CalendarFormat ISO 8601, RFC 3339, RFC 9557 IXDTF, CLDR, and strftime
        bidirectional round-trips. *)
structure CalendarPropsTests =
struct
  val check = Expect.that

  (* ---- Deterministic SplitMix64 PRNG ---- *)

  type rng = Word64.word ref

  fun makeRng (seed : Word64.word) : rng = ref seed

  fun nextWord64 (r : rng) : Word64.word =
    let
      val s = Word64.+ (!r, 0wx9E3779B97F4A7C15)
      val () = r := s
      val z1 = Word64.xorb (s, Word64.>> (s, 0w30))
      val z2 = Word64.* (z1, 0wxBF58476D1CE4E5B9)
      val z3 = Word64.xorb (z2, Word64.>> (z2, 0w27))
      val z4 = Word64.* (z3, 0wx94D049BB133111EB)
    in
      Word64.xorb (z4, Word64.>> (z4, 0w31))
    end

  fun randRange (r : rng, lo : int, hi : int) : int =
    if lo >= hi then lo
    else
      let
        val span = Word64.fromInt (hi - lo + 1)
        val w = nextWord64 r
        val off = Word64.toInt (Word64.mod (w, span))
      in
        lo + off
      end

  fun randBool (r : rng) : bool =
    Word64.andb (nextWord64 r, 0wx1) = 0wx1

  fun pick (r : rng, xs : 'a list) : 'a =
    List.nth (xs, randRange (r, 0, List.length xs - 1))

  fun runCases (name : string, seed : Word64.word, n : int, prop : rng * int -> string option) : unit =
    let
      val r = makeRng seed
      fun loop i =
        if i >= n then check (name ^ " (" ^ Int.toString n ^ " cases)", true)
        else
          case prop (r, i) of
            NONE => loop (i + 1)
          | SOME msg => Expect.fail (name ^ " failed at case " ^ Int.toString i ^ ": " ^ msg)
    in
      loop 0
    end

  fun fmtInt (n : int) : string =
    if n < 0 then "-" ^ Int.toString (~n) else Int.toString n

  fun ymd (y, m, d) = CivilDate.fromYmd {year = y, month = m, day = d}

  (* ---- Property Group 1: CivilDate Bijections & Arithmetic ---- *)

  fun lawCivilDate () =
    runCases ("civil-date-bijections-and-arithmetic", 0wxC1A10001, 500, fn (r, _) =>
      let
        val rd1 = randRange (r, ~18000000, 18000000)
        val rd2 = randRange (r, ~18000000, 18000000)
        val delta = randRange (r, ~500000, 500000)
        val d1 = CivilDate.fromRataDie rd1
        val d2 = CivilDate.fromRataDie rd2
        val ymd1 = CivilDate.toYmd d1
        val ord1 = CivilDate.toOrdinal d1
        val iso1 = CivilDate.toIsoWeek d1
        val shifted = CivilDate.addDays (d1, delta)
        val diff12 = CivilDate.diffDays (d1, d2)
        val diff21 = CivilDate.diffDays (d2, d1)
        val per12 = CivilDate.diffPeriod (d1, d2)
        val basisOk =
          if #year ymd1 >= 1 andalso #year ymd1 <= 9999 then
            CivilDate.fromBasisDate (CivilDate.toBasisDateUtc d1) = d1
          else true
      in
        if CivilDate.fromYmd ymd1 <> d1 then SOME ("fromYmd o toYmd failed for rd=" ^ fmtInt rd1)
        else if CivilDate.fromYmdOpt ymd1 <> SOME d1 then SOME ("fromYmdOpt failed for rd=" ^ fmtInt rd1)
        else if CivilDate.fromOrdinal ord1 <> d1 then SOME ("fromOrdinal o toOrdinal failed for rd=" ^ fmtInt rd1)
        else if CivilDate.fromIsoWeek iso1 <> d1 then SOME ("fromIsoWeek o toIsoWeek failed for rd=" ^ fmtInt rd1)
        else if #weekday iso1 <> CivilDate.weekday d1 then SOME ("toIsoWeek weekday mismatch for rd=" ^ fmtInt rd1)
        else if CivilDate.fromUnixDays (CivilDate.toUnixDays d1) <> d1 then SOME "UnixDays round-trip failed"
        else if CivilDate.fromJdn (CivilDate.toJdn d1) <> d1 then SOME "JDN round-trip failed"
        else if CivilDate.fromMjd (CivilDate.toMjd d1) <> d1 then SOME "MJD round-trip failed"
        else if CivilDate.addDays (shifted, ~delta) <> d1 then SOME "addDays invertibility failed"
        else if diff12 <> ~diff21 then SOME "diffDays antisymmetry failed"
        else if CivilDate.addDays (d1, diff12) <> d2 then SOME "addDays(d1, diffDays(d1, d2)) <> d2"
        else if CivilDate.addPeriod CivilDate.ConstrainEndOfMonth (d1, per12) <> d2 then SOME "addPeriod o diffPeriod failed"
        else if not basisOk then SOME "Basis Date round-trip failed"
        else NONE
      end)

  (* ---- Property Group 2: TimeOfDay & DateTime Laws ---- *)

  fun lawDateTimeAndTimeOfDay () =
    runCases ("datetime-abelian-group-and-roundtrips", 0wxD7A70002, 400, fn (r, _) =>
      let
        fun randDur () =
          let
            val d = randRange (r, ~50000, 50000)
            val ns = randRange (r, ~1000000000, 1000000000)
          in
            DateTime.durationFromDaysNanos (d, ns)
          end
        val a = randDur ()
        val b = randDur ()
        val c = randDur ()
        val z = DateTime.zeroDuration
        val k = randRange (r, ~15, 15)
        val (_, aNs) = DateTime.durationToDaysNanos a

        val todNs = randRange (r, 0, TimeOfDay.nanosPerDay - 1)
        val tod = TimeOfDay.fromNanos todNs
        val hmsn = TimeOfDay.toHmsNano tod
        val wrapDelta = IntInf.fromInt (randRange (r, ~300000000000, 300000000000))
        val w1 = TimeOfDay.addNanosWrap (tod, wrapDelta)
        val w2 = TimeOfDay.addNanosWrap (#time w1, IntInf.~ wrapDelta)
        val rdF = TimeOfDay.round (TimeOfDay.Minute, TimeOfDay.Floor) tod
        val rdC = TimeOfDay.round (TimeOfDay.Minute, TimeOfDay.Ceil) tod
        val ceilVal = #dayCarry rdC * TimeOfDay.nanosPerDay + TimeOfDay.toNanos (#time rdC)

        val d1 = CivilDate.fromRataDie (randRange (r, 600000, 800000))
        val d2 = CivilDate.fromRataDie (randRange (r, 600000, 800000))
        val t2 = TimeOfDay.fromNanos (randRange (r, 0, TimeOfDay.nanosPerDay - 1))
        val p1 = DateTime.makePlain (d1, tod)
        val p2 = DateTime.makePlain (d2, t2)
        val dp12 = DateTime.plainDiff (p1, p2)
        val dp21 = DateTime.plainDiff (p2, p1)

        val offSec = randRange (r, ~43200, 50400)
        val inst1 = DateTime.instantFromOffsetPlain (p1, offSec)
        val pBack = DateTime.instantToOffsetPlain (inst1, offSec)
        val instBack = DateTime.instantFromOffsetPlain (pBack, offSec)
        val (eSec, eNs) = DateTime.instantToEpochSeconds inst1
        val jd = DateTime.instantToJulianDate inst1
        val instFromJd = DateTime.instantFromJulianDate jd
        val jdDiffNs = IntInf.abs (DateTime.durationToTotalNanos (DateTime.instantDiff (inst1, instFromJd)))
      in
        if aNs < 0 orelse aNs >= TimeOfDay.nanosPerDay then SOME "duration nanos unnormalized"
        else if DateTime.durationAdd (a, z) <> a orelse DateTime.durationAdd (z, a) <> a then SOME "duration identity failed"
        else if DateTime.durationAdd (a, b) <> DateTime.durationAdd (b, a) then SOME "duration commutativity failed"
        else if DateTime.durationAdd (DateTime.durationAdd (a, b), c) <> DateTime.durationAdd (a, DateTime.durationAdd (b, c)) then SOME "duration associativity failed"
        else if DateTime.durationAdd (a, DateTime.durationNeg a) <> z then SOME "duration inverse failed"
        else if DateTime.durationSub (a, b) <> DateTime.durationAdd (a, DateTime.durationNeg b) then SOME "durationSub law failed"
        else if DateTime.durationFromNanos (DateTime.durationToTotalNanos a) <> a then SOME "duration totalNanos round-trip failed"
        else if DateTime.durationToTotalNanos (DateTime.durationScale (a, k)) <> IntInf.* (DateTime.durationToTotalNanos a, IntInf.fromInt k) then SOME "durationScale homomorphism failed"
        else if TimeOfDay.fromHmsNano hmsn <> tod then SOME "TimeOfDay fromHmsNano o toHmsNano failed"
        else if #time w2 <> tod orelse (#dayCarry w1 + #dayCarry w2) <> 0 then SOME "TimeOfDay addNanosWrap invertibility failed"
        else if TimeOfDay.toNanos (#time rdF) > todNs orelse ceilVal < todNs then SOME "TimeOfDay Floor/Ceil bracket violated"
        else if DateTime.plainDate p1 <> d1 orelse DateTime.plainTime p1 <> tod then SOME "plain projection failed"
        else if DateTime.plainAddDuration (p1, dp12) <> p2 then SOME "plainAddDuration o plainDiff failed"
        else if dp12 <> DateTime.durationNeg dp21 then SOME "plainDiff antisymmetry failed"
        else if pBack <> p1 orelse instBack <> inst1 then SOME "instantFromOffsetPlain o instantToOffsetPlain failed"
        else if DateTime.instantFromEpochNanos (DateTime.instantToEpochNanos inst1) <> inst1 then SOME "epochNanos round-trip failed"
        else if DateTime.instantFromEpochSeconds (eSec, eNs) <> inst1 then SOME "epochSeconds round-trip failed"
        else if IntInf.> (jdDiffNs, IntInf.fromInt 2000000) then SOME "JD round-trip drift > 2ms"
        else NONE
      end)

  (* ---- Property Group 3: DateRange.set Boolean Algebra & Allen Converse ---- *)

  fun allenConverse (rel : DateRange.allen_relation) : DateRange.allen_relation =
    case rel of
      DateRange.Before => DateRange.After
    | DateRange.After => DateRange.Before
    | DateRange.Meets => DateRange.MetBy
    | DateRange.MetBy => DateRange.Meets
    | DateRange.Overlaps => DateRange.OverlappedBy
    | DateRange.OverlappedBy => DateRange.Overlaps
    | DateRange.Starts => DateRange.StartedBy
    | DateRange.StartedBy => DateRange.Starts
    | DateRange.During => DateRange.Contains
    | DateRange.Contains => DateRange.During
    | DateRange.Finishes => DateRange.FinishedBy
    | DateRange.FinishedBy => DateRange.Finishes
    | DateRange.Equals => DateRange.Equals

  fun isCanonicalSet (s : DateRange.set) : bool =
    let
      val v = DateRange.setRanges s
      val n = Vector.length v
      fun loop i =
        if i >= n then true
        else
          let
            val ri = Vector.sub (v, i)
            val nonEmpty = not (DateRange.isEmpty ri)
            val sepOk =
              if i + 1 >= n then true
              else
                let val rNext = Vector.sub (v, i + 1)
                in
                  DateRange.compare (ri, rNext) = LESS
                  andalso not (DateRange.overlaps (ri, rNext))
                  andalso not (DateRange.adjacent (ri, rNext))
                end
          in
            nonEmpty andalso sepOk andalso loop (i + 1)
          end
    in
      loop 0
    end

  fun lawDateRangeAndAllen () =
    runCases ("daterange-boolean-algebra-and-allen-converse", 0wxA11E0003, 300, fn (r, _) =>
      let
        val base = ymd (2026, 1, 1)
        val uFirst = base
        val uLast = CivilDate.addDays (base, 63)
        val univ = DateRange.closed (uFirst, uLast)

        fun randRangeVal () =
          let
            val a = randRange (r, 0, 63)
            val b = randRange (r, 0, 63)
          in
            if randBool r andalso a > b then DateRange.closed (CivilDate.addDays (base, a), CivilDate.addDays (base, b))
            else DateRange.closed (CivilDate.addDays (base, Int.min (a, b)), CivilDate.addDays (base, Int.max (a, b)))
          end

        fun randSet () =
          let
            val k = randRange (r, 0, 7)
          in
            DateRange.setFromList (List.tabulate (k, fn _ => randRangeVal ()))
          end

        val sA = randSet ()
        val sB = randSet ()
        val sC = randSet ()
        fun comp s = DateRange.setComplementWithin {universe = univ, exclude = s}

        val uAB = DateRange.setUnion (sA, sB)
        val iAB = DateRange.setIntersect (sA, sB)
        val dAB = DateRange.setDifference (sA, sB)

        (* Exact day-by-day membership check on sA over [0..63] *)
        val countedDays =
          let
            fun go (i, acc) =
              if i > 63 then acc
              else go (i + 1, if DateRange.setMember (sA, CivilDate.addDays (base, i)) then acc + 1 else acc)
          in go (0, 0) end

        (* Allen converse on discrete, plain, and instant intervals *)
        val a1 = randRange (r, 0, 30)
        val a2 = a1 + randRange (r, 1, 20)
        val b1 = randRange (r, 0, 30)
        val b2 = b1 + randRange (r, 1, 20)
        val rA = DateRange.halfOpen (CivilDate.addDays (base, a1), CivilDate.addDays (base, a2))
        val rB = DateRange.halfOpen (CivilDate.addDays (base, b1), CivilDate.addDays (base, b2))
        val alD1 = DateRange.allen (rA, rB)
        val alD2 = DateRange.allen (rB, rA)

        fun mkP n = DateTime.makePlain (base, TimeOfDay.fromSeconds (n * 60))
        val piA = DateRange.makePlainInterval (mkP a1, mkP a2)
        val piB = DateRange.makePlainInterval (mkP b1, mkP b2)
        val alP1 = DateRange.plainIntervalAllen (piA, piB)
        val alP2 = DateRange.plainIntervalAllen (piB, piA)

        val iiA = DateRange.makeInstantInterval (DateTime.instantFromUtcPlain (mkP a1), DateTime.instantFromUtcPlain (mkP a2))
        val iiB = DateRange.makeInstantInterval (DateTime.instantFromUtcPlain (mkP b1), DateTime.instantFromUtcPlain (mkP b2))
        val alI1 = DateRange.instantIntervalAllen (iiA, iiB)
        val alI2 = DateRange.instantIntervalAllen (iiB, iiA)
      in
        if not (isCanonicalSet sA andalso isCanonicalSet uAB andalso isCanonicalSet iAB andalso isCanonicalSet dAB) then
          SOME "DateRange.set canonical coalescing invariant violated"
        else if DateRange.setTotalDays sA <> IntInf.fromInt countedDays then
          SOME "setTotalDays disagrees with setMember count"
        else if DateRange.setUnion (sA, sA) <> sA orelse DateRange.setIntersect (sA, sA) <> sA then
          SOME "idempotence failed"
        else if uAB <> DateRange.setUnion (sB, sA) orelse iAB <> DateRange.setIntersect (sB, sA) then
          SOME "commutativity failed"
        else if DateRange.setUnion (uAB, sC) <> DateRange.setUnion (sA, DateRange.setUnion (sB, sC)) then
          SOME "union associativity failed"
        else if DateRange.setIntersect (iAB, sC) <> DateRange.setIntersect (sA, DateRange.setIntersect (sB, sC)) then
          SOME "intersect associativity failed"
        else if DateRange.setIntersect (sA, DateRange.setUnion (sB, sC))
                <> DateRange.setUnion (iAB, DateRange.setIntersect (sA, sC)) then
          SOME "distributivity failed"
        else if dAB <> DateRange.setIntersect (sA, comp sB) then
          SOME "difference = intersect complement failed"
        else if comp (comp sA) <> sA then
          SOME "double complement failed"
        else if comp uAB <> DateRange.setIntersect (comp sA, comp sB) then
          SOME "De Morgan union failed"
        else if comp iAB <> DateRange.setUnion (comp sA, comp sB) then
          SOME "De Morgan intersect failed"
        else if alD1 = NONE orelse alD2 <> Option.map allenConverse alD1 then
          SOME "discrete Allen converse symmetry failed"
        else if alP1 <> alD1 orelse alP2 <> Option.map allenConverse alP1 then
          SOME "plain_interval Allen converse symmetry failed"
        else if alI1 <> alD1 orelse alI2 <> Option.map allenConverse alI1 then
          SOME "instant_interval Allen converse symmetry failed"
        else NONE
      end)

  (* ---- Property Group 4: All 16 CalendarSystem Round-Trips & Pivot Buckets ---- *)

  val all16Systems : CalendarSystem.system list = [
    CalendarSystem.Gregorian,
    CalendarSystem.Julian,
    CalendarSystem.JulianGregorian (ymd (1582, 10, 15)),
    CalendarSystem.IsoWeek,
    CalendarSystem.Fiscal (CalendarSystem.FiscalMonthly {startMonth = 10, labelByEndYear = true}),
    CalendarSystem.Fiscal (CalendarSystem.FiscalRetail445 {pattern = (4, 4, 5), endMonth = 12, lastWeekday = CivilDate.Fri}),
    CalendarSystem.Hebrew,
    CalendarSystem.IslamicTabularCivil,
    CalendarSystem.IslamicTabularAstro,
    CalendarSystem.IslamicUmmAlQura,
    CalendarSystem.PersianAstro,
    CalendarSystem.PersianArithmetic,
    CalendarSystem.Chinese,
    CalendarSystem.Coptic,
    CalendarSystem.Ethiopic,
    CalendarSystem.IndianCivil,
    CalendarSystem.Japanese
  ]

  val allGrains : CalendarSystem.grain list = [
    CalendarSystem.GrainEra,
    CalendarSystem.GrainYear,
    CalendarSystem.GrainHalfYear,
    CalendarSystem.GrainQuarter,
    CalendarSystem.GrainMonth,
    CalendarSystem.GrainWeek,
    CalendarSystem.GrainDay
  ]

  fun lawCalendarSystemsAndBuckets () =
    let
      val loRd = CivilDate.toRataDie (ymd (1900, 1, 1))
      val hiRd = CivilDate.toRataDie (ymd (2100, 12, 31))
    in
      runCases ("calendar-systems-16-roundtrips-and-bucket-tiling", 0wxCA1E0004, 240, fn (r, idx) =>
        let
          val d1 = CivilDate.fromRataDie (randRange (r, loRd, hiRd))
          val d2 = CivilDate.fromRataDie (randRange (r, loRd, hiRd))
          val (dLo, dHi) = if CivilDate.compare (d1, d2) = GREATER then (d2, d1) else (d1, d2)

          (* Check every one of the 16 systems on the first 60 cases, and 1 random system on all 240 *)
          val symsToCheck = if idx < 60 then all16Systems else [pick (r, all16Systems)]
          fun checkSys sys =
            let
              val cd = CalendarSystem.fromCivilDate sys d1
              val back = CalendarSystem.toCivilDate cd
            in
              back = d1
              andalso CalendarSystem.toCivilDateOpt cd = SOME d1
              andalso CalendarSystem.isValidCalDate cd
              andalso CalendarSystem.systemFromId (CalendarSystem.systemId sys) = SOME sys
            end
          val sysOk = List.all checkSys symsToCheck

          val bSys = pick (r, all16Systems)
          val g = pick (r, allGrains)
          val b = CalendarSystem.bucketOf (bSys, g) d1
          val br = CalendarSystem.bucketRange b
          val bLo = CalendarSystem.bucketOf (bSys, g) dLo
          val bHi = CalendarSystem.bucketOf (bSys, g) dHi
          fun raisesCal f = (ignore (f ()); false) handle CivilDate.CalendarError _ => true
          val bucketOk =
            case DateRange.bounds br of
              NONE => false
            | SOME {first, last} =>
                let
                  val fwdOk =
                    if last = CivilDate.maxDate then
                      raisesCal (fn () => CalendarSystem.stepBucket (b, 1))
                    else
                      let val bNext = CalendarSystem.stepBucket (b, 1)
                      in
                        CalendarSystem.stepBucket (bNext, ~1) = b
                        andalso CalendarSystem.compareBucket (b, bNext) = LESS
                        andalso DateRange.adjacent (br, CalendarSystem.bucketRange bNext)
                      end
                  val bwdOk =
                    if first = CivilDate.minDate then
                      raisesCal (fn () => CalendarSystem.stepBucket (b, ~1))
                    else
                      let val bPrev = CalendarSystem.stepBucket (b, ~1)
                      in
                        CalendarSystem.stepBucket (bPrev, 1) = b
                        andalso CalendarSystem.compareBucket (bPrev, b) = LESS
                        andalso DateRange.adjacent (CalendarSystem.bucketRange bPrev, br)
                      end
                  val step3Ok =
                    if g = CalendarSystem.GrainEra then true
                    else CalendarSystem.stepBucket (CalendarSystem.stepBucket (b, 3), ~3) = b
                in
                  DateRange.contains (br, d1)
                  andalso CalendarSystem.bucketOf (bSys, g) first = b
                  andalso CalendarSystem.bucketOf (bSys, g) last = b
                  andalso CalendarSystem.stepBucket (b, 0) = b
                  andalso CalendarSystem.compareBucket (bLo, bHi) <> GREATER
                  andalso fwdOk andalso bwdOk andalso step3Ok
                end
        in
          if not sysOk then SOME ("CalendarSystem round-trip failed for rd=" ^ fmtInt (CivilDate.toRataDie d1))
          else if not bucketOk then SOME ("bucket tiling/monotonicity failed for system=" ^ CalendarSystem.systemId bSys)
          else NONE
        end)
    end

  (* ---- Property Group 5: BusinessCalendar & Exact Rational Day-Count Laws ---- *)

  fun ratAdd ({num = n1, den = d1}, {num = n2, den = d2}) =
    let
      val num = IntInf.+ (IntInf.* (n1, d2), IntInf.* (n2, d1))
      val den = IntInf.* (d1, d2)
      fun gcd (a, b) =
        if b = IntInf.fromInt 0 then a else gcd (b, IntInf.mod (a, b))
      val g = gcd (IntInf.abs num, IntInf.abs den)
    in
      {num = IntInf.div (num, g), den = IntInf.div (den, g)}
    end

  fun gcdBig (a, b) =
    if b = IntInf.fromInt 0 then a else gcdBig (b, IntInf.mod (a, b))

  fun lawBusinessCalendarAndDayCounts () =
    let
      val fxJoint = BusinessCalendar.joinIntersection ("TARGET2+NYSE", BusinessCalendar.target2, BusinessCalendar.usNyse)
      val cals = [
        BusinessCalendar.isoWeekends,
        BusinessCalendar.target2,
        BusinessCalendar.usNyse,
        BusinessCalendar.ukLondon,
        BusinessCalendar.jpTokyo,
        fxJoint
      ]
      val rolls = [
        BusinessCalendar.Unadjusted,
        BusinessCalendar.Following,
        BusinessCalendar.ModifiedFollowing,
        BusinessCalendar.Preceding,
        BusinessCalendar.ModifiedPreceding,
        BusinessCalendar.EndOfMonthModifiedFollowing
      ]
      val loRd = CivilDate.toRataDie (ymd (1990, 1, 1))
      val hiRd = CivilDate.toRataDie (ymd (2060, 12, 31))
    in
      runCases ("business-calendar-and-rational-daycount-laws", 0wxB15C0005, 300, fn (r, _) =>
        let
          val cal = pick (r, cals)
          val rawD = CivilDate.fromRataDie (randRange (r, loRd, hiRd))
          val bizD = BusinessCalendar.adjust BusinessCalendar.Following (cal, rawD)
          val n = randRange (r, ~80, 80)
          val moved = BusinessCalendar.addBusinessDays (cal, bizD, n)

          val dA = CivilDate.fromRataDie (randRange (r, loRd, hiRd))
          val dB = CivilDate.fromRataDie (randRange (r, loRd, hiRd))
          val dC = CivilDate.fromRataDie (randRange (r, loRd, hiRd))

          val roll = pick (r, rolls)
          val adj1 = BusinessCalendar.adjust roll (cal, rawD)
          val adj2 = BusinessCalendar.adjust roll (cal, adj1)
          val adjBizOk = (roll = BusinessCalendar.Unadjusted) orelse BusinessCalendar.isBusinessDay (cal, adj1)

          (* Additive day counts: Act360, Act365Fixed, ActActIsda, Bus252 *)
          val dc = pick (r, [
            BusinessCalendar.Act360,
            BusinessCalendar.Act365Fixed,
            BusinessCalendar.ActActIsda,
            BusinessCalendar.Bus252 cal
          ])
          val (s1, s2) = if CivilDate.compare (dA, dB) = GREATER then (dB, dA) else (dA, dB)
          val r12 = BusinessCalendar.yearFractionRational dc (s1, s2)
          val r21 = BusinessCalendar.yearFractionRational dc (s2, s1)
          val rAB = BusinessCalendar.yearFractionRational dc (dA, dB)
          val rBC = BusinessCalendar.yearFractionRational dc (dB, dC)
          val rAC = BusinessCalendar.yearFractionRational dc (dA, dC)
          val yfReal = BusinessCalendar.yearFraction dc (s1, s2)
          val ratReal = Real.fromLargeInt (#num r12) / Real.fromLargeInt (#den r12)
          val g12 = gcdBig (IntInf.abs (#num r12), #den r12)
        in
          if not (BusinessCalendar.isBusinessDay (cal, moved)) then SOME "addBusinessDays returned non-business day"
          else if BusinessCalendar.businessDaysBetween (cal, bizD, moved) <> n then
            SOME ("businessDaysBetween(d, addBusinessDays(d, " ^ fmtInt n ^ ")) <> n")
          else if BusinessCalendar.businessDaysBetween (cal, dA, dB) <> ~(BusinessCalendar.businessDaysBetween (cal, dB, dA)) then
            SOME "businessDaysBetween antisymmetry failed"
          else if BusinessCalendar.businessDaysBetween (cal, dA, dB) + BusinessCalendar.businessDaysBetween (cal, dB, dC)
                  <> BusinessCalendar.businessDaysBetween (cal, dA, dC) then
            SOME "businessDaysBetween additivity failed"
          else if adj1 <> adj2 orelse not adjBizOk then SOME "adjust idempotence or business-day postcondition failed"
          else if IntInf.< (#num r12, IntInf.fromInt 0) orelse IntInf.<= (#den r12, IntInf.fromInt 0) then
            SOME "yearFractionRational non-negativity failed"
          else if g12 <> IntInf.fromInt 1 then SOME "yearFractionRational not reduced"
          else if #num r21 <> IntInf.~ (#num r12) orelse #den r21 <> #den r12 then
            SOME "yearFractionRational antisymmetry failed"
          else if ratAdd (rAB, rBC) <> rAC then SOME "yearFractionRational additivity failed"
          else if not (Real.isFinite yfReal) orelse Real.abs (yfReal - ratReal) > 1.0E~12 then
            SOME "yearFraction float disagrees with exact rational"
          else NONE
        end)
    end

  (* ---- Property Group 6: CalendarFormat Round-Trips ---- *)

  fun lawCalendarFormatRoundTrips () =
    let
      val loc = CalendarFormat.enUsLocale
      val tzCache = TimeZone.defaultCache ()
      val iers = DateTime.defaultIersLeapTable
      val zones = [
        TimeZone.utc,
        TimeZone.load (tzCache, "Europe/Amsterdam"),
        TimeZone.load (tzCache, "America/New_York"),
        TimeZone.load (tzCache, "Asia/Tokyo"),
        TimeZone.load (tzCache, "Australia/Lord_Howe")
      ]
      val calOpts = [
        NONE,
        SOME CalendarSystem.Gregorian,
        SOME CalendarSystem.Hebrew,
        SOME CalendarSystem.IslamicUmmAlQura,
        SOME CalendarSystem.PersianAstro,
        SOME CalendarSystem.Japanese
      ]
      val patCldrDate = CalendarFormat.compileCldr "EEEE, MMMM d, yyyy G"
      val patCldrPlain = CalendarFormat.compileCldr "yyyy-MM-dd'T'HH:mm:ss.SSSSSSSSS"
      val patStrfDate = CalendarFormat.compileStrftime "%Y-%m-%d"
      val patStrfIsoWk = CalendarFormat.compileStrftime "%G-W%V-%u"
      val patStrfPlain = CalendarFormat.compileStrftime "%F %T.%N"
      val loRd = CivilDate.toRataDie (ymd (1970, 1, 1))
      val hiRd = CivilDate.toRataDie (ymd (2099, 12, 31))
    in
      runCases ("calendar-format-iso-rfc3339-rfc9557-cldr-strftime-roundtrips", 0wxF04A0006, 250, fn (r, _) =>
        let
          val d = CivilDate.fromRataDie (randRange (r, loRd, hiRd))
          val ns = randRange (r, 0, TimeOfDay.nanosPerDay - 1)
          val tod = TimeOfDay.fromNanos ns
          val p = DateTime.makePlain (d, tod)
          val inst = DateTime.instantFromUtcPlain p
          val tz = pick (r, zones)
          val z = TimeZone.fromInstant (tz, inst)
          val calOpt = pick (r, calOpts)

          val dur = DateTime.durationFromDaysNanos (randRange (r, ~1000, 1000), randRange (r, ~86400000000, 86400000000))
          val per = {
            years = randRange (r, ~50, 50),
            months = randRange (r, ~24, 24),
            weeks = randRange (r, ~10, 10),
            days = randRange (r, ~40, 40)
          }
          (* ISO 8601 period strings carry one sign for all components; test uniform-sign periods *)
          val perUniform =
            if randBool r then {
              years = Int.abs (#years per), months = Int.abs (#months per),
              weeks = Int.abs (#weeks per), days = Int.abs (#days per)
            }
            else {
              years = ~(Int.abs (#years per)), months = ~(Int.abs (#months per)),
              weeks = ~(Int.abs (#weeks per)), days = ~(Int.abs (#days per))
            }

          val r9557Str = CalendarFormat.toRfc9557 {zoned = z, calendar = calOpt}
          val r9557Dec = CalendarFormat.fromRfc9557 {
            cache = tzCache,
            leapMode = DateTime.RejectLeapSecond,
            leapTable = iers,
            offsetConflict = TimeZone.OffsetReject,
            disambiguation = TimeZone.DisambiguateCompatible
          } r9557Str
        in
          if CalendarFormat.fromIsoDate (CalendarFormat.toIsoDate d) <> d then SOME "ISO date round-trip failed"
          else if CalendarFormat.fromIsoTime DateTime.RejectLeapSecond (CalendarFormat.toIsoTime tod) <> tod then SOME "ISO time round-trip failed"
          else if CalendarFormat.fromIsoPlain DateTime.RejectLeapSecond (CalendarFormat.toIsoPlain p) <> p then SOME "ISO plain round-trip failed"
          else if CalendarFormat.fromRfc3339 {leapMode = DateTime.RejectLeapSecond, leapTable = iers} (CalendarFormat.toRfc3339Utc inst) <> inst then
            SOME "RFC 3339 UTC round-trip failed"
          else if CalendarFormat.fromRfc3339 {leapMode = DateTime.RejectLeapSecond, leapTable = iers} (CalendarFormat.toRfc3339Zoned z) <> #instant z then
            SOME "RFC 3339 Zoned round-trip failed"
          else if #instant (#zoned r9557Dec) <> #instant z
                  orelse TimeZone.name (#zone (#zoned r9557Dec)) <> TimeZone.name tz
                  orelse #calendar r9557Dec <> calOpt then
            SOME ("RFC 9557 IXDTF round-trip failed for " ^ r9557Str)
          else if CalendarFormat.parseCivilDate (loc, patCldrDate) (CalendarFormat.formatCivilDate (loc, patCldrDate) d) <> d then
            SOME "CLDR date round-trip failed"
          else if CalendarFormat.parsePlainDateTime (loc, patCldrPlain, DateTime.RejectLeapSecond) (CalendarFormat.formatPlainDateTime (loc, patCldrPlain) p) <> p then
            SOME "CLDR plain round-trip failed"
          else if CalendarFormat.parseCivilDate (loc, patStrfDate) (CalendarFormat.formatCivilDate (loc, patStrfDate) d) <> d then
            SOME "strftime %Y-%m-%d round-trip failed"
          else if CalendarFormat.parseCivilDate (loc, patStrfIsoWk) (CalendarFormat.formatCivilDate (loc, patStrfIsoWk) d) <> d then
            SOME "strftime %G-W%V-%u round-trip failed"
          else if CalendarFormat.parsePlainDateTime (loc, patStrfPlain, DateTime.RejectLeapSecond) (CalendarFormat.formatPlainDateTime (loc, patStrfPlain) p) <> p then
            SOME "strftime %F %T.%N round-trip failed"
          else if CalendarFormat.durationFromIso8601 (CalendarFormat.durationToIso8601 dur) <> dur then
            SOME "ISO duration round-trip failed"
          else if CalendarFormat.periodFromIso8601 (CalendarFormat.periodToIso8601 perUniform) <> perUniform then
            SOME "ISO period round-trip failed"
          else NONE
        end)
    end

  val tests =
    Test.describe "calendar/props"
      [Test.it "civil-date-laws" lawCivilDate,
       Test.it "datetime-and-timeofday-laws" lawDateTimeAndTimeOfDay,
       Test.it "daterange-boolean-algebra-and-allen" lawDateRangeAndAllen,
       Test.it "calendar-systems-and-buckets" lawCalendarSystemsAndBuckets,
       Test.it "business-calendar-and-daycounts" lawBusinessCalendarAndDayCounts,
       Test.it "calendar-format-roundtrips" lawCalendarFormatRoundTrips]
end

structure CalendarPropsTestsMain =
  Main (struct val name = "calendar/props" val tests = CalendarPropsTests.tests end)
val () = CalendarPropsTestsMain.main ()
