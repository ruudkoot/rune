(* libraries: test/unit calendar *)
(* DateRange, coalesced DateRange.set Boolean algebra, continuous half-open
   intervals, and Allen's 13 Interval Algebra relations (docs/plans/lib/calendar.md, M4). *)
structure CalendarRangesAllenTests =
struct
  val check = Expect.that

  fun raisesCalendarError f =
    (ignore (f ()); false) handle CivilDate.CalendarError _ => true

  fun d n = CivilDate.addDays (CivilDate.fromYmd {year = 2026, month = 1, day = 1}, n)

  fun p n = DateTime.makePlain (d 0, TimeOfDay.fromNanos (n * 1000000000))

  fun inst n = DateTime.instantFromUtcPlain (p n)

  fun converse r =
    case r of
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

  fun discreteRangeBasics () =
    let
      val r = DateRange.closed (d 10, d 19)
      val h = DateRange.halfOpen (d 10, d 20)
      val s = DateRange.singleton (d 10)
      val rAdj = DateRange.closed (d 20, d 25)
      val rOvl = DateRange.closed (d 15, d 25)
      val rGap = DateRange.closed (d 22, d 25)
      val chunks = DateRange.splitEveryDays {range = r, stepDays = 3, maxChunks = 10}
      val nearMax = DateRange.closed (CivilDate.addDays (CivilDate.maxDate, ~2), CivilDate.maxDate)
      val nearMin = DateRange.closed (CivilDate.minDate, CivilDate.addDays (CivilDate.minDate, 2))
      val huge = DateRange.closed (CivilDate.minDate, CivilDate.maxDate)
    in
      check ("empty invariants",
        DateRange.isEmpty DateRange.empty
        andalso DateRange.bounds DateRange.empty = NONE
        andalso DateRange.dayCount DateRange.empty = 0
        andalso not (DateRange.contains (DateRange.empty, d 0))
        andalso DateRange.clamp (DateRange.empty, d 0) = NONE
        andalso DateRange.isSubrange (DateRange.empty, r)
        andalso not (DateRange.isSubrange (r, DateRange.empty))
        andalso DateRange.intersect (DateRange.empty, r) = DateRange.empty
        andalso DateRange.hull (DateRange.empty, r) = r
        andalso DateRange.hull (r, DateRange.empty) = r);
      check ("closed and halfOpen equivalence and inverted empties",
        r = h
        andalso DateRange.dayCount r = 10
        andalso DateRange.bounds r = SOME {first = d 10, last = d 19}
        andalso DateRange.isEmpty (DateRange.closed (d 10, d 9))
        andalso DateRange.isEmpty (DateRange.halfOpen (d 10, d 10))
        andalso DateRange.isEmpty (DateRange.halfOpen (d 10, d 9))
        andalso DateRange.dayCount s = 1);
      check ("contains, overlaps, adjacent, isSubrange, intersect, hull, clamp",
        DateRange.contains (r, d 10)
        andalso DateRange.contains (r, d 19)
        andalso not (DateRange.contains (r, d 9))
        andalso not (DateRange.contains (r, d 20))
        andalso DateRange.overlaps (r, rOvl)
        andalso not (DateRange.overlaps (r, rAdj))
        andalso DateRange.adjacent (r, rAdj)
        andalso DateRange.adjacent (rAdj, r)
        andalso not (DateRange.adjacent (r, rOvl))
        andalso not (DateRange.adjacent (r, rGap))
        andalso DateRange.isSubrange (s, r)
        andalso not (DateRange.isSubrange (r, s))
        andalso DateRange.intersect (r, rOvl) = DateRange.closed (d 15, d 19)
        andalso DateRange.intersect (r, rAdj) = DateRange.empty
        andalso DateRange.hull (r, rGap) = DateRange.closed (d 10, d 25)
        andalso DateRange.clamp (r, d 0) = SOME (d 10)
        andalso DateRange.clamp (r, d 15) = SOME (d 15)
        andalso DateRange.clamp (r, d 99) = SOME (d 19));
      check ("splitEveryDays chunks",
        chunks = [
          DateRange.closed (d 10, d 12),
          DateRange.closed (d 13, d 15),
          DateRange.closed (d 16, d 18),
          DateRange.closed (d 19, d 19)
        ]
        andalso DateRange.splitEveryDays {range = DateRange.empty, stepDays = 3, maxChunks = 0} = []
        andalso List.length (DateRange.splitEveryDays {range = nearMax, stepDays = 2, maxChunks = 5}) = 2);
      check ("foldDays and toList including minDate/maxDate endpoints",
        DateRange.foldDays (fn (_, acc) => acc + 1) 0 r = 10
        andalso DateRange.foldDays (fn (_, acc) => acc + 1) 0 nearMax = 3
        andalso List.length (DateRange.toList {range = r, maxDays = 10}) = 10
        andalso List.hd (DateRange.toList {range = nearMin, maxDays = 5}) = CivilDate.minDate
        andalso DateRange.toList {range = DateRange.empty, maxDays = 0} = []);
      check ("DoS caps reject oversized expansions pre-allocation",
        raisesCalendarError (fn () => DateRange.splitEveryDays {range = r, stepDays = 0, maxChunks = 10})
        andalso raisesCalendarError (fn () => DateRange.splitEveryDays {range = r, stepDays = 3, maxChunks = 3})
        andalso raisesCalendarError (fn () => DateRange.splitEveryDays {range = huge, stepDays = 365, maxChunks = 1000})
        andalso raisesCalendarError (fn () => DateRange.toList {range = r, maxDays = 9})
        andalso raisesCalendarError (fn () => DateRange.toList {range = huge, maxDays = 1000})
        andalso raisesCalendarError (fn () => DateRange.toList {range = DateRange.empty, maxDays = ~1}));
      check ("compare ordering",
        DateRange.compare (DateRange.empty, s) = LESS
        andalso DateRange.compare (s, r) = LESS
        andalso DateRange.compare (r, r) = EQUAL)
    end

  fun allenRelationsAllThreeTypes () =
    let
      (* Canonical 13 test pairs over integer half-open coordinates [a1, a2) vs [b1, b2)
         (for discrete closed ranges, [a1 .. a2 - 1] vs [b1 .. b2 - 1]). *)
      val cases = [
        ((0, 3), (5, 8), DateRange.Before),
        ((0, 3), (3, 6), DateRange.Meets),
        ((0, 5), (3, 8), DateRange.Overlaps),
        ((0, 8), (3, 8), DateRange.FinishedBy),
        ((0, 9), (3, 6), DateRange.Contains),
        ((0, 4), (0, 8), DateRange.Starts),
        ((2, 6), (2, 6), DateRange.Equals),
        ((0, 8), (0, 4), DateRange.StartedBy),
        ((3, 6), (0, 9), DateRange.During),
        ((3, 8), (0, 8), DateRange.Finishes),
        ((3, 8), (0, 5), DateRange.OverlappedBy),
        ((3, 6), (0, 3), DateRange.MetBy),
        ((5, 8), (0, 3), DateRange.After)
      ]

      fun checkDiscrete ((a1, a2), (b1, b2), expected) =
        let
          val ra = DateRange.halfOpen (d a1, d a2)
          val rb = DateRange.halfOpen (d b1, d b2)
        in
          DateRange.allen (ra, rb) = SOME expected
          andalso DateRange.allen (rb, ra) = SOME (converse expected)
        end

      fun checkPlain ((a1, a2), (b1, b2), expected) =
        let
          val ra = DateRange.makePlainInterval (p a1, p a2)
          val rb = DateRange.makePlainInterval (p b1, p b2)
        in
          DateRange.plainIntervalAllen (ra, rb) = SOME expected
          andalso DateRange.plainIntervalAllen (rb, ra) = SOME (converse expected)
        end

      fun checkInstant ((a1, a2), (b1, b2), expected) =
        let
          val ra = DateRange.makeInstantInterval (inst a1, inst a2)
          val rb = DateRange.makeInstantInterval (inst b1, inst b2)
        in
          DateRange.instantIntervalAllen (ra, rb) = SOME expected
          andalso DateRange.instantIntervalAllen (rb, ra) = SOME (converse expected)
        end

      (* Exhaustive 21 x 21 = 441-pair converse symmetry check on all non-empty subintervals of [0..6). *)
      val grid =
        let
          fun loopI (i, acc) =
            if i >= 6 then acc
            else
              let
                fun loopJ (j, acc') =
                  if j > 6 then loopI (i + 1, acc')
                  else loopJ (j + 1, (i, j) :: acc')
              in
                loopJ (i + 1, acc)
              end
        in
          loopI (0, [])
        end

      fun checkGridSymmetry makeFn allenFn =
        List.all (fn x =>
          List.all (fn y =>
            case (allenFn (makeFn x, makeFn y), allenFn (makeFn y, makeFn x)) of
              (SOME r1, SOME r2) => r2 = converse r1
            | _ => false) grid) grid

      val emptyPlain = DateRange.makePlainInterval (p 5, p 5)
      val emptyInst = DateRange.makeInstantInterval (inst 5, inst 3)
      val nonEmptyPlain = DateRange.makePlainInterval (p 1, p 5)
      val nonEmptyInst = DateRange.makeInstantInterval (inst 1, inst 5)
    in
      check ("all 13 Allen relations + converses on discrete DateRange.t",
        List.all checkDiscrete cases);
      check ("all 13 Allen relations + converses on plain_interval",
        List.all checkPlain cases);
      check ("all 13 Allen relations + converses on instant_interval",
        List.all checkInstant cases);
      check ("empty ranges/intervals yield NONE in Allen",
        DateRange.allen (DateRange.empty, DateRange.singleton (d 0)) = NONE
        andalso DateRange.allen (DateRange.singleton (d 0), DateRange.empty) = NONE
        andalso DateRange.plainIntervalAllen (emptyPlain, nonEmptyPlain) = NONE
        andalso DateRange.instantIntervalAllen (emptyInst, nonEmptyInst) = NONE);
      check ("441-pair exhaustive converse symmetry on discrete DateRange.t",
        checkGridSymmetry (fn (a, b) => DateRange.halfOpen (d a, d b)) DateRange.allen);
      check ("441-pair exhaustive converse symmetry on plain_interval",
        checkGridSymmetry (fn (a, b) => DateRange.makePlainInterval (p a, p b)) DateRange.plainIntervalAllen);
      check ("441-pair exhaustive converse symmetry on instant_interval",
        checkGridSymmetry (fn (a, b) => DateRange.makeInstantInterval (inst a, inst b)) DateRange.instantIntervalAllen);
      check ("continuous interval contains, bounds, duration, intersect",
        DateRange.plainIntervalBounds emptyPlain = NONE
        andalso DateRange.plainIntervalDuration emptyPlain = DateTime.zeroDuration
        andalso DateRange.plainIntervalContains (nonEmptyPlain, p 1)
        andalso not (DateRange.plainIntervalContains (nonEmptyPlain, p 5))
        andalso DateRange.plainIntervalDuration nonEmptyPlain = DateTime.durationFromSeconds (IntInf.fromInt 4)
        andalso DateRange.plainIntervalIntersect (nonEmptyPlain, DateRange.makePlainInterval (p 3, p 9))
          = DateRange.makePlainInterval (p 3, p 5)
        andalso DateRange.instantIntervalBounds emptyInst = NONE
        andalso DateRange.instantIntervalDuration emptyInst = DateTime.zeroDuration
        andalso DateRange.instantIntervalContains (nonEmptyInst, inst 1)
        andalso not (DateRange.instantIntervalContains (nonEmptyInst, inst 5))
        andalso DateRange.instantIntervalDuration nonEmptyInst = DateTime.durationFromSeconds (IntInf.fromInt 4)
        andalso DateRange.instantIntervalIntersect (nonEmptyInst, DateRange.makeInstantInterval (inst 3, inst 9))
          = DateRange.makeInstantInterval (inst 3, inst 5))
    end

  fun setBooleanAlgebraAndCoalescing () =
    let
      fun isCanonical s =
        let
          val rs = DateRange.setRanges s
          val n = Vector.length rs
          fun go i =
            if i >= n then true
            else
              case DateRange.bounds (Vector.sub (rs, i)) of
                NONE => false
              | SOME {first, last} =>
                  CivilDate.compare (first, last) <> GREATER
                  andalso (i = 0 orelse
                    case DateRange.bounds (Vector.sub (rs, i - 1)) of
                      NONE => false
                    | SOME {last = prevLast, ...} => CivilDate.diffDays (prevLast, first) >= 2)
                  andalso go (i + 1)
        in
          go 0
        end

      val u = DateRange.closed (d 0, d 59)
      val setA = DateRange.setFromList [
        DateRange.empty,
        DateRange.closed (d 20, d 25),
        DateRange.closed (d 2, d 5),
        DateRange.closed (d 6, d 10),   (* adjacent to [2..5] -> merges to [2..10] *)
        DateRange.closed (d 8, d 12),   (* overlaps -> merges to [2..12] *)
        DateRange.closed (d 40, d 45),
        DateRange.closed (d 42, d 44)   (* nested -> absorbed *)
      ]
      val setB = DateRange.setFromList [
        DateRange.closed (d 0, d 3),
        DateRange.closed (d 10, d 21),
        DateRange.closed (d 25, d 30),
        DateRange.closed (d 44, d 59)
      ]
      val setC = DateRange.setFromList [
        DateRange.closed (d 5, d 15),
        DateRange.closed (d 22, d 42),
        DateRange.closed (d 50, d 55)
      ]

      fun comp s = DateRange.setComplementWithin {universe = u, exclude = s}

      fun allDays pred =
        let
          fun go i = if i >= 60 then true else pred (d i) andalso go (i + 1)
        in
          go 0
        end

      (* 200 disjoint spans to stress O(log n) binary search *)
      val manySpans =
        DateRange.setFromList (
          List.tabulate (200, fn i => DateRange.closed (d (i * 5), d (i * 5 + 2))))

      val abU = DateRange.setUnion (setA, setB)
      val abI = DateRange.setIntersect (setA, setB)
      val abD = DateRange.setDifference (setA, setB)
      val gapsA = DateRange.setGaps setA
    in
      check ("canonical coalescing of adjacent, overlapping, nested, and empty spans",
        isCanonical setA
        andalso isCanonical setB
        andalso isCanonical setC
        andalso isCanonical abU
        andalso isCanonical abI
        andalso isCanonical abD
        andalso DateRange.setRanges setA = Vector.fromList [
          DateRange.closed (d 2, d 12),
          DateRange.closed (d 20, d 25),
          DateRange.closed (d 40, d 45)
        ]
        andalso DateRange.setTotalDays setA = IntInf.fromInt (11 + 6 + 6)
        andalso DateRange.setIsEmpty DateRange.emptySet
        andalso not (DateRange.setIsEmpty setA));
      check ("gaps and total days",
        gapsA = [DateRange.closed (d 13, d 19), DateRange.closed (d 26, d 39)]
        andalso DateRange.setGaps DateRange.emptySet = []
        andalso DateRange.setGaps (DateRange.setFromList [DateRange.singleton (d 5)]) = []
        andalso DateRange.setUnion (setA, DateRange.setFromList gapsA) = DateRange.setFromList [DateRange.closed (d 2, d 45)]);
      check ("commutativity, associativity, idempotence, identities",
        DateRange.setUnion (setA, setB) = DateRange.setUnion (setB, setA)
        andalso DateRange.setIntersect (setA, setB) = DateRange.setIntersect (setB, setA)
        andalso DateRange.setUnion (DateRange.setUnion (setA, setB), setC)
          = DateRange.setUnion (setA, DateRange.setUnion (setB, setC))
        andalso DateRange.setIntersect (DateRange.setIntersect (setA, setB), setC)
          = DateRange.setIntersect (setA, DateRange.setIntersect (setB, setC))
        andalso DateRange.setUnion (setA, setA) = setA
        andalso DateRange.setIntersect (setA, setA) = setA
        andalso DateRange.setUnion (setA, DateRange.emptySet) = setA
        andalso DateRange.setIntersect (setA, DateRange.emptySet) = DateRange.emptySet
        andalso DateRange.setDifference (setA, DateRange.emptySet) = setA
        andalso DateRange.setDifference (DateRange.emptySet, setA) = DateRange.emptySet
        andalso DateRange.setDifference (setA, setA) = DateRange.emptySet);
      check ("distributivity laws",
        DateRange.setIntersect (setA, DateRange.setUnion (setB, setC))
          = DateRange.setUnion (DateRange.setIntersect (setA, setB), DateRange.setIntersect (setA, setC))
        andalso DateRange.setUnion (setA, DateRange.setIntersect (setB, setC))
          = DateRange.setIntersect (DateRange.setUnion (setA, setB), DateRange.setUnion (setA, setC)));
      check ("De Morgan laws and double complement",
        comp (DateRange.setUnion (setA, setB)) = DateRange.setIntersect (comp setA, comp setB)
        andalso comp (DateRange.setIntersect (setA, setB)) = DateRange.setUnion (comp setA, comp setB)
        andalso comp (comp setA) = setA
        andalso DateRange.setUnion (abD, abI) = setA
        andalso DateRange.setIntersect (abD, abI) = DateRange.emptySet);
      check ("pointwise membership equivalence across universe",
        allDays (fn x =>
          let
            val inA = DateRange.setMember (setA, x)
            val inB = DateRange.setMember (setB, x)
          in
            DateRange.setMember (abU, x) = (inA orelse inB)
            andalso DateRange.setMember (abI, x) = (inA andalso inB)
            andalso DateRange.setMember (abD, x) = (inA andalso not inB)
            andalso DateRange.setMember (comp setA, x) = (not inA)
          end));
      check ("O(log n) setMember across 200 spans",
        let
          fun go i =
            if i >= 1005 then true
            else
              let
                val expected = i >= 0 andalso i < 1000 andalso (i mod 5 <= 2)
              in
                DateRange.setMember (manySpans, d i) = expected andalso go (i + 1)
              end
        in
          go ~5
        end)
    end

  val tests =
    Test.describe "calendar/ranges_allen"
      [Test.it "discrete-range-basics-and-caps" discreteRangeBasics,
       Test.it "allen-13-relations-and-converses" allenRelationsAllThreeTypes,
       Test.it "set-boolean-algebra-and-coalescing" setBooleanAlgebraAndCoalescing]
end

structure CalendarRangesAllenTestsMain =
  Main (struct val name = "calendar/ranges_allen" val tests = CalendarRangesAllenTests.tests end)
val () = CalendarRangesAllenTestsMain.main ()
