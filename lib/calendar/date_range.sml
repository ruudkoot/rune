(* Discrete civil date ranges, canonical coalesced range sets, continuous
   half-open date-time intervals, and Allen's 13 Interval Algebra relations
   (docs/plans/lib/calendar.md, M4). *)

(* Implements: DATE_RANGE *)
structure DateRange :> DATE_RANGE =
struct
  datatype t =
      Empty
    | Span of {first : CivilDate.t, last : CivilDate.t}

  type set = t vector

  datatype plain_interval =
      EmptyPlain
    | PlainSpan of {start : DateTime.plain, stop : DateTime.plain}

  datatype instant_interval =
      EmptyInstant
    | InstantSpan of {start : DateTime.instant, stop : DateTime.instant}

  datatype allen_relation =
      Before
    | Meets
    | Overlaps
    | FinishedBy
    | Contains
    | Starts
    | Equals
    | StartedBy
    | During
    | Finishes
    | OverlappedBy
    | MetBy
    | After

  (* Shared exact Allen (1983) classifier over half-open intervals [a1, a2) and [b1, b2)
     with a1 < a2 and b1 < b2 under total order cmp. *)
  fun allenHalfOpen cmp ((a1, a2), (b1, b2)) =
    case cmp (a2, b1) of
      LESS => Before
    | EQUAL => Meets
    | GREATER =>
        (case cmp (b2, a1) of
           LESS => After
         | EQUAL => MetBy
         | GREATER =>
             (case (cmp (a1, b1), cmp (a2, b2)) of
                (EQUAL, EQUAL) => Equals
              | (EQUAL, LESS) => Starts
              | (EQUAL, GREATER) => StartedBy
              | (GREATER, EQUAL) => Finishes
              | (LESS, EQUAL) => FinishedBy
              | (GREATER, LESS) => During
              | (LESS, GREATER) => Contains
              | (LESS, LESS) => Overlaps
              | (GREATER, GREATER) => OverlappedBy))

  (* ---- Discrete DateRange.t ---- *)

  val empty : t = Empty

  fun singleton d = Span {first = d, last = d}

  fun closed (first, last) =
    if CivilDate.compare (first, last) = GREATER then Empty
    else Span {first = first, last = last}

  fun halfOpen (start, stop) =
    if CivilDate.compare (start, stop) <> LESS then Empty
    else Span {first = start, last = CivilDate.addDays (stop, ~1)}

  fun isEmpty Empty = true
    | isEmpty (Span _) = false

  fun bounds Empty = NONE
    | bounds (Span r) = SOME r

  fun dayCount Empty = 0
    | dayCount (Span {first, last}) = CivilDate.diffDays (first, last) + 1

  fun contains (Empty, _) = false
    | contains (Span {first, last}, d) =
        CivilDate.compare (first, d) <> GREATER
        andalso CivilDate.compare (d, last) <> GREATER

  fun overlaps (Span {first = a1, last = a2}, Span {first = b1, last = b2}) =
        CivilDate.compare (a1, b2) <> GREATER
        andalso CivilDate.compare (b1, a2) <> GREATER
    | overlaps _ = false

  fun adjacent (Span {first = a1, last = a2}, Span {first = b1, last = b2}) =
        CivilDate.diffDays (a2, b1) = 1 orelse CivilDate.diffDays (b2, a1) = 1
    | adjacent _ = false

  fun isSubrange (Empty, _) = true
    | isSubrange (Span _, Empty) = false
    | isSubrange (Span {first = a1, last = a2}, Span {first = b1, last = b2}) =
        CivilDate.compare (b1, a1) <> GREATER
        andalso CivilDate.compare (a2, b2) <> GREATER

  fun intersect (Span {first = a1, last = a2}, Span {first = b1, last = b2}) =
        closed (CivilDate.max (a1, b1), CivilDate.min (a2, b2))
    | intersect _ = Empty

  fun hull (Empty, r) = r
    | hull (r, Empty) = r
    | hull (Span {first = a1, last = a2}, Span {first = b1, last = b2}) =
        Span {first = CivilDate.min (a1, b1), last = CivilDate.max (a2, b2)}

  fun clamp (Empty, _) = NONE
    | clamp (Span {first, last}, d) =
        SOME (CivilDate.min (last, CivilDate.max (first, d)))

  fun allen (Span {first = a1, last = a2}, Span {first = b1, last = b2}) =
        let
          val aStart = CivilDate.toRataDie a1
          val aStop = CivilDate.toRataDie a2 + 1
          val bStart = CivilDate.toRataDie b1
          val bStop = CivilDate.toRataDie b2 + 1
        in
          SOME (allenHalfOpen Int.compare ((aStart, aStop), (bStart, bStop)))
        end
    | allen _ = NONE

  fun splitEveryDays {range, stepDays, maxChunks} =
    if stepDays <= 0 then
      raise CivilDate.CalendarError "DateRange.splitEveryDays: stepDays must be positive"
    else if maxChunks < 0 then
      raise CivilDate.CalendarError "DateRange.splitEveryDays: maxChunks must be non-negative"
    else
      case range of
        Empty => []
      | Span {first, last} =>
          let
            val totalBig = IntInf.fromInt (dayCount range)
            val stepBig = IntInf.fromInt stepDays
            val chunksBig = IntInf.div (IntInf.- (IntInf.+ (totalBig, stepBig), IntInf.fromInt 1), stepBig)
          in
            if IntInf.> (chunksBig, IntInf.fromInt maxChunks) then
              raise CivilDate.CalendarError "DateRange.splitEveryDays: chunk count exceeds maxChunks"
            else
              let
                fun go (cur, acc) =
                  let
                    val rem = CivilDate.diffDays (cur, last)
                  in
                    if rem < stepDays then
                      List.rev (Span {first = cur, last = last} :: acc)
                    else
                      let
                        val chunkLast = CivilDate.addDays (cur, stepDays - 1)
                        val nextFirst = CivilDate.addDays (cur, stepDays)
                      in
                        go (nextFirst, Span {first = cur, last = chunkLast} :: acc)
                      end
                  end
              in
                go (first, [])
              end
          end

  fun foldDays _ init Empty = init
    | foldDays f init (Span {first, last}) =
        let
          fun go (cur, acc) =
            let
              val acc' = f (cur, acc)
            in
              if cur = last then acc'
              else go (CivilDate.addDays (cur, 1), acc')
            end
        in
          go (first, init)
        end

  fun toList {range, maxDays} =
    if maxDays < 0 then
      raise CivilDate.CalendarError "DateRange.toList: maxDays must be non-negative"
    else
      case range of
        Empty => []
      | Span {first, last} =>
          if dayCount range > maxDays then
            raise CivilDate.CalendarError "DateRange.toList: range exceeds maxDays"
          else
            let
              fun go (cur, acc) =
                let
                  val acc' = cur :: acc
                in
                  if cur = first then acc'
                  else go (CivilDate.addDays (cur, ~1), acc')
                end
            in
              go (last, [])
            end

  fun compare (Empty, Empty) = EQUAL
    | compare (Empty, Span _) = LESS
    | compare (Span _, Empty) = GREATER
    | compare (Span {first = a1, last = a2}, Span {first = b1, last = b2}) =
        case CivilDate.compare (a1, b1) of
          EQUAL => CivilDate.compare (a2, b2)
        | other => other

  (* ---- Canonical Coalesced DateRange.set ---- *)

  val emptySet : set = Vector.fromList []

  fun compareSpan ({first = a1, last = a2}, {first = b1, last = b2}) =
    case CivilDate.compare (a1, b1) of
      EQUAL => CivilDate.compare (a2, b2)
    | other => other

  fun mergeSortSpans [] = []
    | mergeSortSpans [x] = [x]
    | mergeSortSpans xs =
        let
          fun split ([], l, r) = (l, r)
            | split ([x], l, r) = (x :: l, r)
            | split (x :: y :: rest, l, r) = split (rest, x :: l, y :: r)
          fun merge ([], ys) = ys
            | merge (xs, []) = xs
            | merge (x :: xs', y :: ys') =
                if compareSpan (x, y) <> GREATER then x :: merge (xs', y :: ys')
                else y :: merge (x :: xs', ys')
          val (l, r) = split (xs, [], [])
        in
          merge (mergeSortSpans l, mergeSortSpans r)
        end

  fun pushCoalesced (sp as {first = b1, last = b2}, []) = [sp]
    | pushCoalesced (sp as {first = b1, last = b2}, {first = a1, last = a2} :: rest) =
        if CivilDate.diffDays (a2, b1) <= 1 then
          {first = a1, last = CivilDate.max (a2, b2)} :: rest
        else
          sp :: {first = a1, last = a2} :: rest

  fun setFromList rs =
    let
      fun collect ([], acc) = acc
        | collect (Empty :: rest, acc) = collect (rest, acc)
        | collect (Span sp :: rest, acc) = collect (rest, sp :: acc)
      val sorted = mergeSortSpans (collect (rs, []))
      val coalescedRev = List.foldl pushCoalesced [] sorted
    in
      Vector.fromList (List.map Span (List.rev coalescedRev))
    end

  fun setRanges s = s

  fun setIsEmpty s = Vector.length s = 0

  fun setTotalDays s =
    Vector.foldl (fn (r, acc) => IntInf.+ (acc, IntInf.fromInt (dayCount r))) (IntInf.fromInt 0) s

  fun spanOf (Span sp) = sp
    | spanOf Empty = raise CivilDate.CalendarError "DateRange: internal invariant violation"

  fun setMember (s, d) =
    let
      fun search (lo, hi) =
        if lo > hi then false
        else
          let
            val mid = lo + (hi - lo) div 2
            val {first, last} = spanOf (Vector.sub (s, mid))
          in
            case CivilDate.compare (d, first) of
              LESS => search (lo, mid - 1)
            | _ =>
                (case CivilDate.compare (d, last) of
                   GREATER => search (mid + 1, hi)
                 | _ => true)
          end
    in
      search (0, Vector.length s - 1)
    end

  fun setUnion (a, b) =
    let
      val lenA = Vector.length a
      val lenB = Vector.length b
      fun go (i, j, acc) =
        if i >= lenA andalso j >= lenB then
          Vector.fromList (List.map Span (List.rev acc))
        else if i >= lenA then
          go (i, j + 1, pushCoalesced (spanOf (Vector.sub (b, j)), acc))
        else if j >= lenB then
          go (i + 1, j, pushCoalesced (spanOf (Vector.sub (a, i)), acc))
        else
          let
            val sa = spanOf (Vector.sub (a, i))
            val sb = spanOf (Vector.sub (b, j))
          in
            if compareSpan (sa, sb) <> GREATER then
              go (i + 1, j, pushCoalesced (sa, acc))
            else
              go (i, j + 1, pushCoalesced (sb, acc))
          end
    in
      go (0, 0, [])
    end

  fun setIntersect (a, b) =
    let
      val lenA = Vector.length a
      val lenB = Vector.length b
      fun go (i, j, acc) =
        if i >= lenA orelse j >= lenB then
          Vector.fromList (List.rev acc)
        else
          let
            val {first = a1, last = a2} = spanOf (Vector.sub (a, i))
            val {first = b1, last = b2} = spanOf (Vector.sub (b, j))
            val lo = CivilDate.max (a1, b1)
            val hi = CivilDate.min (a2, b2)
            val acc' =
              if CivilDate.compare (lo, hi) <> GREATER then Span {first = lo, last = hi} :: acc
              else acc
          in
            case CivilDate.compare (a2, b2) of
              LESS => go (i + 1, j, acc')
            | GREATER => go (i, j + 1, acc')
            | EQUAL => go (i + 1, j + 1, acc')
          end
    in
      go (0, 0, [])
    end

  fun setDifference (a, b) =
    let
      val lenA = Vector.length a
      val lenB = Vector.length b
      fun nextA (i, j, acc) =
        if i >= lenA then
          Vector.fromList (List.rev acc)
        else
          let
            val {first, last} = spanOf (Vector.sub (a, i))
          in
            trim (i, first, last, j, acc)
          end
      and trim (i, curFirst, curLast, j, acc) =
        if j >= lenB then
          nextA (i + 1, j, Span {first = curFirst, last = curLast} :: acc)
        else
          let
            val {first = b1, last = b2} = spanOf (Vector.sub (b, j))
          in
            if CivilDate.compare (b2, curFirst) = LESS then
              trim (i, curFirst, curLast, j + 1, acc)
            else if CivilDate.compare (b1, curLast) = GREATER then
              nextA (i + 1, j, Span {first = curFirst, last = curLast} :: acc)
            else
              let
                val acc' =
                  if CivilDate.compare (b1, curFirst) = GREATER then
                    Span {first = curFirst, last = CivilDate.addDays (b1, ~1)} :: acc
                  else
                    acc
              in
                if CivilDate.compare (b2, curLast) = LESS then
                  trim (i, CivilDate.addDays (b2, 1), curLast, j + 1, acc')
                else
                  nextA (i + 1, j, acc')
              end
          end
    in
      nextA (0, 0, [])
    end

  fun setComplementWithin {universe, exclude} =
    setDifference (setFromList [universe], exclude)

  fun setGaps s =
    let
      val n = Vector.length s
      fun go (i, acc) =
        if i + 1 >= n then List.rev acc
        else
          let
            val {last = a2, ...} = spanOf (Vector.sub (s, i))
            val {first = b1, ...} = spanOf (Vector.sub (s, i + 1))
            val gap = Span {first = CivilDate.addDays (a2, 1), last = CivilDate.addDays (b1, ~1)}
          in
            go (i + 1, gap :: acc)
          end
    in
      go (0, [])
    end

  (* ---- Continuous Half-Open Intervals ---- *)

  fun makePlainInterval (start, stop) =
    if DateTime.comparePlain (start, stop) = LESS then
      PlainSpan {start = start, stop = stop}
    else
      EmptyPlain

  fun plainIntervalBounds EmptyPlain = NONE
    | plainIntervalBounds (PlainSpan r) = SOME r

  fun plainIntervalContains (EmptyPlain, _) = false
    | plainIntervalContains (PlainSpan {start, stop}, p) =
        DateTime.comparePlain (start, p) <> GREATER
        andalso DateTime.comparePlain (p, stop) = LESS

  fun plainIntervalDuration EmptyPlain = DateTime.zeroDuration
    | plainIntervalDuration (PlainSpan {start, stop}) = DateTime.plainDiff (start, stop)

  fun plainMin (a, b) = if DateTime.comparePlain (a, b) <> GREATER then a else b
  fun plainMax (a, b) = if DateTime.comparePlain (a, b) <> LESS then a else b

  fun plainIntervalIntersect (PlainSpan a, PlainSpan b) =
        makePlainInterval (plainMax (#start a, #start b), plainMin (#stop a, #stop b))
    | plainIntervalIntersect _ = EmptyPlain

  fun plainIntervalAllen (PlainSpan a, PlainSpan b) =
        SOME (allenHalfOpen DateTime.comparePlain ((#start a, #stop a), (#start b, #stop b)))
    | plainIntervalAllen _ = NONE

  fun makeInstantInterval (start, stop) =
    if DateTime.compareInstant (start, stop) = LESS then
      InstantSpan {start = start, stop = stop}
    else
      EmptyInstant

  fun instantIntervalBounds EmptyInstant = NONE
    | instantIntervalBounds (InstantSpan r) = SOME r

  fun instantIntervalContains (EmptyInstant, _) = false
    | instantIntervalContains (InstantSpan {start, stop}, inst) =
        DateTime.compareInstant (start, inst) <> GREATER
        andalso DateTime.compareInstant (inst, stop) = LESS

  fun instantIntervalDuration EmptyInstant = DateTime.zeroDuration
    | instantIntervalDuration (InstantSpan {start, stop}) = DateTime.instantDiff (start, stop)

  fun instantMin (a, b) = if DateTime.compareInstant (a, b) <> GREATER then a else b
  fun instantMax (a, b) = if DateTime.compareInstant (a, b) <> LESS then a else b

  fun instantIntervalIntersect (InstantSpan a, InstantSpan b) =
        makeInstantInterval (instantMax (#start a, #start b), instantMin (#stop a, #stop b))
    | instantIntervalIntersect _ = EmptyInstant

  fun instantIntervalAllen (InstantSpan a, InstantSpan b) =
        SOME (allenHalfOpen DateTime.compareInstant ((#start a, #stop a), (#start b, #stop b)))
    | instantIntervalAllen _ = NONE
end
