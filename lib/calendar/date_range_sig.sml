(* Discrete civil date ranges, canonical coalesced range sets, continuous
   half-open date-time intervals, and Allen's 13 Interval Algebra relations.

   Area: Mathematics, time, and finance *)
signature DATE_RANGE =
sig
  (* Closed discrete civil date range `[first .. last]` or empty. *)
  eqtype t

  (* Canonical sorted, non-overlapping, non-adjacent coalesced union of `t`. *)
  eqtype set

  (* Half-open continuous interval `[start, stop)` over `DateTime.plain`. *)
  eqtype plain_interval

  (* Half-open continuous interval `[start, stop)` over `DateTime.instant`. *)
  eqtype instant_interval

  (* All 13 mutually exclusive relations of J. F. Allen (1983) between two non-empty ranges or intervals `a` and `b`. *)
  datatype allen_relation =
      Before       (* `a` ends strictly before `b` starts with a positive gap. *)
    | Meets        (* `a` ends immediately where `b` starts with no gap and no overlap. *)
    | Overlaps     (* `a` starts before `b` and ends strictly inside `b`. *)
    | FinishedBy   (* `a` starts before `b` and both end at the same boundary. *)
    | Contains     (* `a` starts strictly before `b` and ends strictly after `b`. *)
    | Starts       (* `a` and `b` share their start and `a` ends strictly earlier. *)
    | Equals       (* `a` and `b` have identical start and end boundaries. *)
    | StartedBy    (* `a` and `b` share their start and `a` ends strictly later. *)
    | During       (* `a` starts strictly after `b` and ends strictly before `b`. *)
    | Finishes     (* `a` starts strictly after `b` and both end at the same boundary. *)
    | OverlappedBy (* `b` starts before `a` and ends strictly inside `a`. *)
    | MetBy        (* `b` ends immediately where `a` starts. *)
    | After        (* `a` starts strictly after `b` ends with a positive gap. *)

  (* ---- Discrete DateRange.t ---- *)

  (* The empty discrete date range.

     Example: `isEmpty empty andalso dayCount empty = 0` *)
  val empty : t

  (* `singleton d` constructs the single-day closed range `[d .. d]`. *)
  val singleton : CivilDate.t -> t

  (* `closed (first, last)` constructs the closed range `[first .. last]`, or `empty` if `first > last`.

     Example: `dayCount (closed (CivilDate.fromYmd {year = 2026, month = 1, day = 1}, CivilDate.fromYmd {year = 2026, month = 1, day = 10})) = 10` *)
  val closed : CivilDate.t * CivilDate.t -> t

  (* `halfOpen (start, stop)` constructs the half-open discrete range `[start, stop)`, or `empty` if `start >= stop`. *)
  val halfOpen : CivilDate.t * CivilDate.t -> t

  (* `isEmpty r` is `true` iff `r` contains no civil dates. *)
  val isEmpty : t -> bool

  (* `bounds r` returns `SOME {first, last}` for a non-empty range, or `NONE` for `empty`. *)
  val bounds : t -> {first : CivilDate.t, last : CivilDate.t} option

  (* `dayCount r` returns the number of civil dates in `r` (`0` for `empty`). *)
  val dayCount : t -> int

  (* `contains (r, d)` is `true` iff `d` lies within `r`. *)
  val contains : t * CivilDate.t -> bool

  (* `overlaps (a, b)` is `true` iff `a` and `b` share at least one civil date. *)
  val overlaps : t * t -> bool

  (* `adjacent (a, b)` is `true` iff `a` and `b` are non-empty, disjoint, and meet with zero gap. *)
  val adjacent : t * t -> bool

  (* `isSubrange (a, b)` is `true` iff every date in `a` also belongs to `b`. *)
  val isSubrange : t * t -> bool

  (* `intersect (a, b)` returns the range of dates belonging to both `a` and `b`. *)
  val intersect : t * t -> t

  (* `hull (a, b)` returns the smallest single range containing both `a` and `b`. *)
  val hull : t * t -> t

  (* `clamp (r, d)` clamps `d` to the nearest date inside `r`, or returns `NONE` if `r` is empty. *)
  val clamp : t * CivilDate.t -> CivilDate.t option

  (* `allen (a, b)` classifies the Allen (1983) interval relation between non-empty ranges `a` and `b`, or `NONE`.

     Example: `allen (closed (CivilDate.fromYmd {year = 2026, month = 1, day = 1}, CivilDate.fromYmd {year = 2026, month = 1, day = 5}), closed (CivilDate.fromYmd {year = 2026, month = 1, day = 6}, CivilDate.fromYmd {year = 2026, month = 1, day = 10})) = SOME Meets` *)
  val allen : t * t -> allen_relation option

  (* `splitEveryDays {range, stepDays, maxChunks}` partitions `range` into contiguous chunks of at most `stepDays` days.

     Raises: `CivilDate.CalendarError` if `stepDays <= 0`, `maxChunks < 0`, or the chunk count exceeds `maxChunks`. *)
  val splitEveryDays : {range : t, stepDays : int, maxChunks : int} -> t list

  (* `foldDays f init r` folds `f` left-to-right over every civil date in `r` from `first` to `last`. *)
  val foldDays : (CivilDate.t * 'a -> 'a) -> 'a -> t -> 'a

  (* `toList {range, maxDays}` expands `range` into a chronological list of civil dates.

     Raises: `CivilDate.CalendarError` if `maxDays < 0` or `dayCount range > maxDays`. *)
  val toList : {range : t, maxDays : int} -> CivilDate.t list

  (* `compare (a, b)` orders ranges with `empty` first and non-empty ranges by `(first, last)`. *)
  val compare : t * t -> order

  (* ---- Canonical Coalesced DateRange.set ---- *)

  (* The empty coalesced date-range set. *)
  val emptySet : set

  (* `setFromList rs` normalizes `rs` by dropping empties, sorting, and coalescing overlapping or adjacent spans.

     Example: `Vector.length (setRanges (setFromList [closed (CivilDate.fromYmd {year = 2026, month = 1, day = 1}, CivilDate.fromYmd {year = 2026, month = 1, day = 3}), closed (CivilDate.fromYmd {year = 2026, month = 1, day = 4}, CivilDate.fromYmd {year = 2026, month = 1, day = 5})])) = 1` *)
  val setFromList : t list -> set

  (* `setRanges s` returns the canonical vector of sorted, disjoint, non-adjacent non-empty spans in `s`. *)
  val setRanges : set -> t vector

  (* `setIsEmpty s` is `true` iff `s` contains no civil dates. *)
  val setIsEmpty : set -> bool

  (* `setTotalDays s` returns the exact total number of distinct civil dates contained in `s`. *)
  val setTotalDays : set -> IntInf.int

  (* `setMember (s, d)` tests membership of `d` in `s` via O(log n) binary search. *)
  val setMember : set * CivilDate.t -> bool

  (* `setUnion (a, b)` computes the canonical coalesced union of `a` and `b` in O(n + m). *)
  val setUnion : set * set -> set

  (* `setIntersect (a, b)` computes the canonical intersection of `a` and `b` in O(n + m). *)
  val setIntersect : set * set -> set

  (* `setDifference (a, b)` computes the canonical set difference `a \ b` in O(n + m). *)
  val setDifference : set * set -> set

  (* `setComplementWithin {universe, exclude}` returns all dates in `universe` not contained in `exclude`. *)
  val setComplementWithin : {universe : t, exclude : set} -> set

  (* `setGaps s` returns the non-empty gap ranges strictly between consecutive spans of `s`. *)
  val setGaps : set -> t list

  (* ---- Continuous Half-Open Intervals ---- *)

  (* `makePlainInterval (start, stop)` constructs the half-open interval `[start, stop)`, empty if `start >= stop`. *)
  val makePlainInterval : DateTime.plain * DateTime.plain -> plain_interval

  (* `plainIntervalBounds iv` returns `SOME {start, stop}` when non-empty, or `NONE` when empty. *)
  val plainIntervalBounds : plain_interval -> {start : DateTime.plain, stop : DateTime.plain} option

  (* `plainIntervalContains (iv, p)` is `true` iff `start <= p < stop` for non-empty `iv`. *)
  val plainIntervalContains : plain_interval * DateTime.plain -> bool

  (* `plainIntervalDuration iv` returns the duration of `iv`, or `DateTime.zeroDuration` when empty. *)
  val plainIntervalDuration : plain_interval -> DateTime.duration

  (* `plainIntervalIntersect (a, b)` returns the half-open intersection of `a` and `b`. *)
  val plainIntervalIntersect : plain_interval * plain_interval -> plain_interval

  (* `plainIntervalAllen (a, b)` classifies the Allen (1983) relation between non-empty plain intervals `a` and `b`. *)
  val plainIntervalAllen : plain_interval * plain_interval -> allen_relation option

  (* `makeInstantInterval (start, stop)` constructs the half-open UTC interval `[start, stop)`, empty if `start >= stop`. *)
  val makeInstantInterval : DateTime.instant * DateTime.instant -> instant_interval

  (* `instantIntervalBounds iv` returns `SOME {start, stop}` when non-empty, or `NONE` when empty. *)
  val instantIntervalBounds : instant_interval -> {start : DateTime.instant, stop : DateTime.instant} option

  (* `instantIntervalContains (iv, inst)` is `true` iff `start <= inst < stop` for non-empty `iv`. *)
  val instantIntervalContains : instant_interval * DateTime.instant -> bool

  (* `instantIntervalDuration iv` returns the duration of `iv`, or `DateTime.zeroDuration` when empty. *)
  val instantIntervalDuration : instant_interval -> DateTime.duration

  (* `instantIntervalIntersect (a, b)` returns the half-open intersection of `a` and `b`. *)
  val instantIntervalIntersect : instant_interval * instant_interval -> instant_interval

  (* `instantIntervalAllen (a, b)` classifies the Allen (1983) relation between non-empty instant intervals `a` and `b`. *)
  val instantIntervalAllen : instant_interval * instant_interval -> allen_relation option
end
