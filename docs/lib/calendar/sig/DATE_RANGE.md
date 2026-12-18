# signature DATE_RANGE

[Dates, times, and calendars](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **DATE_RANGE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 47 of 47 entries documented |
| Tests | not listed |
| Source | [lib/calendar/date\_range\_sig.sml](../../../../lib/calendar/date_range_sig.sml) |

## Synopsis

```sml
signature DATE_RANGE
structure DateRange :> DATE_RANGE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`DateRange`](../str/DateRange.md) |  | [lib/calendar/date\_range.sml](../../../../lib/calendar/date_range.sml) |

Discrete civil date ranges, canonical coalesced range sets, continuous
half-open date-time intervals, and Allen's 13 Interval Algebra relations.

## Contents

[Discrete DateRange.t](#discrete-dateranget) &middot;
[Canonical Coalesced DateRange.set](#canonical-coalesced-daterangeset) &middot;
[Continuous Half-Open Intervals](#continuous-half-open-intervals)

## Interface

<pre>
signature DATE_RANGE =
sig
  eqtype <a href="#type-t">t</a>
  eqtype <a href="#type-set">set</a>
  eqtype <a href="#type-plain_interval">plain_interval</a>
  eqtype <a href="#type-instant_interval">instant_interval</a>
  datatype <a href="#type-allen_relation">allen_relation</a> =
      <a href="#con-before">Before</a>
    | <a href="#con-meets">Meets</a>
    | <a href="#con-overlaps">Overlaps</a>
    | <a href="#con-finishedby">FinishedBy</a>
    | <a href="#con-contains">Contains</a>
    | <a href="#con-starts">Starts</a>
    | <a href="#con-equals">Equals</a>
    | <a href="#con-startedby">StartedBy</a>
    | <a href="#con-during">During</a>
    | <a href="#con-finishes">Finishes</a>
    | <a href="#con-overlappedby">OverlappedBy</a>
    | <a href="#con-metby">MetBy</a>
    | <a href="#con-after">After</a>
  val <a href="#val-empty">empty</a> : t
  val <a href="#val-singleton">singleton</a> : CivilDate.t -&gt; t
  val <a href="#val-closed">closed</a> : CivilDate.t * CivilDate.t -&gt; t
  val <a href="#val-halfopen">halfOpen</a> : CivilDate.t * CivilDate.t -&gt; t
  val <a href="#val-isempty">isEmpty</a> : t -&gt; bool
  val <a href="#val-bounds">bounds</a> : t -&gt; {<a href="#fld-bounds.first">first</a> : CivilDate.t, <a href="#fld-bounds.last">last</a> : CivilDate.t} option
  val <a href="#val-daycount">dayCount</a> : t -&gt; int
  val <a href="#val-contains">contains</a> : t * CivilDate.t -&gt; bool
  val <a href="#val-overlaps">overlaps</a> : t * t -&gt; bool
  val <a href="#val-adjacent">adjacent</a> : t * t -&gt; bool
  val <a href="#val-issubrange">isSubrange</a> : t * t -&gt; bool
  val <a href="#val-intersect">intersect</a> : t * t -&gt; t
  val <a href="#val-hull">hull</a> : t * t -&gt; t
  val <a href="#val-clamp">clamp</a> : t * CivilDate.t -&gt; CivilDate.t option
  val <a href="#val-allen">allen</a> : t * t -&gt; allen_relation option
  val <a href="#val-spliteverydays">splitEveryDays</a> : {<a href="#fld-spliteverydays.range">range</a> : t, <a href="#fld-spliteverydays.stepdays">stepDays</a> : int, <a href="#fld-spliteverydays.maxchunks">maxChunks</a> : int} -&gt; t list
  val <a href="#val-folddays">foldDays</a> : (CivilDate.t * 'a -&gt; 'a) -&gt; 'a -&gt; t -&gt; 'a
  val <a href="#val-tolist">toList</a> : {<a href="#fld-tolist.range">range</a> : t, <a href="#fld-tolist.maxdays">maxDays</a> : int} -&gt; CivilDate.t list
  val <a href="#val-compare">compare</a> : t * t -&gt; order
  val <a href="#val-emptyset">emptySet</a> : set
  val <a href="#val-setfromlist">setFromList</a> : t list -&gt; set
  val <a href="#val-setranges">setRanges</a> : set -&gt; t vector
  val <a href="#val-setisempty">setIsEmpty</a> : set -&gt; bool
  val <a href="#val-settotaldays">setTotalDays</a> : set -&gt; IntInf.int
  val <a href="#val-setmember">setMember</a> : set * CivilDate.t -&gt; bool
  val <a href="#val-setunion">setUnion</a> : set * set -&gt; set
  val <a href="#val-setintersect">setIntersect</a> : set * set -&gt; set
  val <a href="#val-setdifference">setDifference</a> : set * set -&gt; set
  val <a href="#val-setcomplementwithin">setComplementWithin</a> : {<a href="#fld-setcomplementwithin.universe">universe</a> : t, <a href="#fld-setcomplementwithin.exclude">exclude</a> : set} -&gt; set
  val <a href="#val-setgaps">setGaps</a> : set -&gt; t list
  val <a href="#val-makeplaininterval">makePlainInterval</a> : DateTime.plain * DateTime.plain -&gt; plain_interval
  val <a href="#val-plainintervalbounds">plainIntervalBounds</a> : plain_interval -&gt; {<a href="#fld-plainintervalbounds.start">start</a> : DateTime.plain, <a href="#fld-plainintervalbounds.stop">stop</a> : DateTime.plain} option
  val <a href="#val-plainintervalcontains">plainIntervalContains</a> : plain_interval * DateTime.plain -&gt; bool
  val <a href="#val-plainintervalduration">plainIntervalDuration</a> : plain_interval -&gt; DateTime.duration
  val <a href="#val-plainintervalintersect">plainIntervalIntersect</a> : plain_interval * plain_interval -&gt; plain_interval
  val <a href="#val-plainintervalallen">plainIntervalAllen</a> : plain_interval * plain_interval -&gt; allen_relation option
  val <a href="#val-makeinstantinterval">makeInstantInterval</a> : DateTime.instant * DateTime.instant -&gt; instant_interval
  val <a href="#val-instantintervalbounds">instantIntervalBounds</a> : instant_interval -&gt; {<a href="#fld-instantintervalbounds.start">start</a> : DateTime.instant, <a href="#fld-instantintervalbounds.stop">stop</a> : DateTime.instant} option
  val <a href="#val-instantintervalcontains">instantIntervalContains</a> : instant_interval * DateTime.instant -&gt; bool
  val <a href="#val-instantintervalduration">instantIntervalDuration</a> : instant_interval -&gt; DateTime.duration
  val <a href="#val-instantintervalintersect">instantIntervalIntersect</a> : instant_interval * instant_interval -&gt; instant_interval
  val <a href="#val-instantintervalallen">instantIntervalAllen</a> : instant_interval * instant_interval -&gt; allen_relation option
end
</pre>

### <a name="type-t"></a>`t`

```sml
eqtype t
```

Closed discrete civil date range `[first .. last]` or empty.

### <a name="type-set"></a>`set`

```sml
eqtype set
```

Canonical sorted, non-overlapping, non-adjacent coalesced union of [`t`](#type-t).

### <a name="type-plain_interval"></a>`plain_interval`

```sml
eqtype plain_interval
```

Half-open continuous interval `[start, stop)` over [`DateTime.plain`](../sig/DATE_TIME.md#type-plain).

### <a name="type-instant_interval"></a>`instant_interval`

```sml
eqtype instant_interval
```

Half-open continuous interval `[start, stop)` over [`DateTime.instant`](../sig/DATE_TIME.md#type-instant).

### <a name="type-allen_relation"></a>`allen_relation`

```sml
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
```

All 13 mutually exclusive relations of J. F. Allen (1983) between two non-empty ranges or intervals `a` and `b`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-before"></a>`Before` |  | `a` ends strictly before `b` starts with a positive gap. |
| <a name="con-meets"></a>`Meets` |  | `a` ends immediately where `b` starts with no gap and no overlap. |
| <a name="con-overlaps"></a>`Overlaps` |  | `a` starts before `b` and ends strictly inside `b`. |
| <a name="con-finishedby"></a>`FinishedBy` |  | `a` starts before `b` and both end at the same boundary. |
| <a name="con-contains"></a>`Contains` |  | `a` starts strictly before `b` and ends strictly after `b`. |
| <a name="con-starts"></a>`Starts` |  | `a` and `b` share their start and `a` ends strictly earlier. |
| <a name="con-equals"></a>`Equals` |  | `a` and `b` have identical start and end boundaries. |
| <a name="con-startedby"></a>`StartedBy` |  | `a` and `b` share their start and `a` ends strictly later. |
| <a name="con-during"></a>`During` |  | `a` starts strictly after `b` and ends strictly before `b`. |
| <a name="con-finishes"></a>`Finishes` |  | `a` starts strictly after `b` and both end at the same boundary. |
| <a name="con-overlappedby"></a>`OverlappedBy` |  | `b` starts before `a` and ends strictly inside `a`. |
| <a name="con-metby"></a>`MetBy` |  | `b` ends immediately where `a` starts. |
| <a name="con-after"></a>`After` |  | `a` starts strictly after `b` ends with a positive gap. |

## Discrete DateRange.t

### <a name="val-empty"></a>`empty`

```sml
val empty : t
```

The empty discrete date range.

**Example** `isEmpty empty andalso dayCount empty = 0`

### <a name="val-singleton"></a>`singleton`

```sml
val singleton : CivilDate.t -> t
```

`singleton d` constructs the single-day closed range `[d .. d]`.

### <a name="val-closed"></a>`closed`

```sml
val closed : CivilDate.t * CivilDate.t -> t
```

`closed (first, last)` constructs the closed range `[first .. last]`, or [`empty`](#val-empty) if `first > last`.

**Example** `dayCount (closed (CivilDate.fromYmd {year = 2026, month = 1, day = 1}, CivilDate.fromYmd {year = 2026, month = 1, day = 10})) = 10`

### <a name="val-halfopen"></a>`halfOpen`

```sml
val halfOpen : CivilDate.t * CivilDate.t -> t
```

`halfOpen (start, stop)` constructs the half-open discrete range `[start, stop)`, or [`empty`](#val-empty) if `start >= stop`.

### <a name="val-isempty"></a>`isEmpty`

```sml
val isEmpty : t -> bool
```

`isEmpty r` is `true` iff `r` contains no civil dates.

### <a name="val-bounds"></a>`bounds`

```sml
val bounds : t -> {first : CivilDate.t, last : CivilDate.t} option
```

`bounds r` returns `SOME {first, last}` for a non-empty range, or `NONE` for [`empty`](#val-empty).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bounds.first"></a>`first` | `CivilDate.t` |  |
| <a name="fld-bounds.last"></a>`last` | `CivilDate.t` |  |

### <a name="val-daycount"></a>`dayCount`

```sml
val dayCount : t -> int
```

`dayCount r` returns the number of civil dates in `r` (`0` for [`empty`](#val-empty)).

### <a name="val-contains"></a>`contains`

```sml
val contains : t * CivilDate.t -> bool
```

`contains (r, d)` is `true` iff `d` lies within `r`.

### <a name="val-overlaps"></a>`overlaps`

```sml
val overlaps : t * t -> bool
```

`overlaps (a, b)` is `true` iff `a` and `b` share at least one civil date.

### <a name="val-adjacent"></a>`adjacent`

```sml
val adjacent : t * t -> bool
```

`adjacent (a, b)` is `true` iff `a` and `b` are non-empty, disjoint, and meet with zero gap.

### <a name="val-issubrange"></a>`isSubrange`

```sml
val isSubrange : t * t -> bool
```

`isSubrange (a, b)` is `true` iff every date in `a` also belongs to `b`.

### <a name="val-intersect"></a>`intersect`

```sml
val intersect : t * t -> t
```

`intersect (a, b)` returns the range of dates belonging to both `a` and `b`.

### <a name="val-hull"></a>`hull`

```sml
val hull : t * t -> t
```

`hull (a, b)` returns the smallest single range containing both `a` and `b`.

### <a name="val-clamp"></a>`clamp`

```sml
val clamp : t * CivilDate.t -> CivilDate.t option
```

`clamp (r, d)` clamps `d` to the nearest date inside `r`, or returns `NONE` if `r` is empty.

### <a name="val-allen"></a>`allen`

```sml
val allen : t * t -> allen_relation option
```

`allen (a, b)` classifies the Allen (1983) interval relation between non-empty ranges `a` and `b`, or `NONE`.

**Example** `allen (closed (CivilDate.fromYmd {year = 2026, month = 1, day = 1}, CivilDate.fromYmd {year = 2026, month = 1, day = 5}), closed (CivilDate.fromYmd {year = 2026, month = 1, day = 6}, CivilDate.fromYmd {year = 2026, month = 1, day = 10})) = SOME Meets`

### <a name="val-spliteverydays"></a>`splitEveryDays`

```sml
val splitEveryDays : {range : t, stepDays : int, maxChunks : int} -> t list
```

`splitEveryDays {range, stepDays, maxChunks}` partitions `range` into contiguous chunks of at most `stepDays` days.

**Raises** [`CivilDate.CalendarError`](../sig/CIVIL_DATE.md#exn-calendarerror) if `stepDays <= 0`, `maxChunks < 0`, or the chunk count exceeds `maxChunks`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-spliteverydays.range"></a>`range` | `t` |  |
| <a name="fld-spliteverydays.stepdays"></a>`stepDays` | `int` |  |
| <a name="fld-spliteverydays.maxchunks"></a>`maxChunks` | `int` |  |

### <a name="val-folddays"></a>`foldDays`

```sml
val foldDays : (CivilDate.t * 'a -> 'a) -> 'a -> t -> 'a
```

`foldDays f init r` folds `f` left-to-right over every civil date in `r` from `first` to `last`.

### <a name="val-tolist"></a>`toList`

```sml
val toList : {range : t, maxDays : int} -> CivilDate.t list
```

`toList {range, maxDays}` expands `range` into a chronological list of civil dates.

**Raises** [`CivilDate.CalendarError`](../sig/CIVIL_DATE.md#exn-calendarerror) if `maxDays < 0` or `dayCount range > maxDays`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tolist.range"></a>`range` | `t` |  |
| <a name="fld-tolist.maxdays"></a>`maxDays` | `int` |  |

### <a name="val-compare"></a>`compare`

```sml
val compare : t * t -> order
```

`compare (a, b)` orders ranges with [`empty`](#val-empty) first and non-empty ranges by `(first, last)`.

## Canonical Coalesced DateRange.set

### <a name="val-emptyset"></a>`emptySet`

```sml
val emptySet : set
```

The empty coalesced date-range set.

### <a name="val-setfromlist"></a>`setFromList`

```sml
val setFromList : t list -> set
```

`setFromList rs` normalizes `rs` by dropping empties, sorting, and coalescing overlapping or adjacent spans.

**Example** `Vector.length (setRanges (setFromList [closed (CivilDate.fromYmd {year = 2026, month = 1, day = 1}, CivilDate.fromYmd {year = 2026, month = 1, day = 3}), closed (CivilDate.fromYmd {year = 2026, month = 1, day = 4}, CivilDate.fromYmd {year = 2026, month = 1, day = 5})])) = 1`

### <a name="val-setranges"></a>`setRanges`

```sml
val setRanges : set -> t vector
```

`setRanges s` returns the canonical vector of sorted, disjoint, non-adjacent non-empty spans in `s`.

### <a name="val-setisempty"></a>`setIsEmpty`

```sml
val setIsEmpty : set -> bool
```

`setIsEmpty s` is `true` iff `s` contains no civil dates.

### <a name="val-settotaldays"></a>`setTotalDays`

```sml
val setTotalDays : set -> IntInf.int
```

`setTotalDays s` returns the exact total number of distinct civil dates contained in `s`.

### <a name="val-setmember"></a>`setMember`

```sml
val setMember : set * CivilDate.t -> bool
```

`setMember (s, d)` tests membership of `d` in `s` via O(log n) binary search.

### <a name="val-setunion"></a>`setUnion`

```sml
val setUnion : set * set -> set
```

`setUnion (a, b)` computes the canonical coalesced union of `a` and `b` in O(n + m).

### <a name="val-setintersect"></a>`setIntersect`

```sml
val setIntersect : set * set -> set
```

`setIntersect (a, b)` computes the canonical intersection of `a` and `b` in O(n + m).

### <a name="val-setdifference"></a>`setDifference`

```sml
val setDifference : set * set -> set
```

`setDifference (a, b)` computes the canonical set difference `a \ b` in O(n + m).

### <a name="val-setcomplementwithin"></a>`setComplementWithin`

```sml
val setComplementWithin : {universe : t, exclude : set} -> set
```

`setComplementWithin {universe, exclude}` returns all dates in `universe` not contained in `exclude`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-setcomplementwithin.universe"></a>`universe` | `t` |  |
| <a name="fld-setcomplementwithin.exclude"></a>`exclude` | `set` |  |

### <a name="val-setgaps"></a>`setGaps`

```sml
val setGaps : set -> t list
```

`setGaps s` returns the non-empty gap ranges strictly between consecutive spans of `s`.

## Continuous Half-Open Intervals

### <a name="val-makeplaininterval"></a>`makePlainInterval`

```sml
val makePlainInterval : DateTime.plain * DateTime.plain -> plain_interval
```

`makePlainInterval (start, stop)` constructs the half-open interval `[start, stop)`, empty if `start >= stop`.

### <a name="val-plainintervalbounds"></a>`plainIntervalBounds`

```sml
val plainIntervalBounds : plain_interval -> {start : DateTime.plain, stop : DateTime.plain} option
```

`plainIntervalBounds iv` returns `SOME {start, stop}` when non-empty, or `NONE` when empty.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-plainintervalbounds.start"></a>`start` | `DateTime.plain` |  |
| <a name="fld-plainintervalbounds.stop"></a>`stop` | `DateTime.plain` |  |

### <a name="val-plainintervalcontains"></a>`plainIntervalContains`

```sml
val plainIntervalContains : plain_interval * DateTime.plain -> bool
```

`plainIntervalContains (iv, p)` is `true` iff `start <= p < stop` for non-empty `iv`.

### <a name="val-plainintervalduration"></a>`plainIntervalDuration`

```sml
val plainIntervalDuration : plain_interval -> DateTime.duration
```

`plainIntervalDuration iv` returns the duration of `iv`, or [`DateTime.zeroDuration`](../sig/DATE_TIME.md#val-zeroduration) when empty.

### <a name="val-plainintervalintersect"></a>`plainIntervalIntersect`

```sml
val plainIntervalIntersect : plain_interval * plain_interval -> plain_interval
```

`plainIntervalIntersect (a, b)` returns the half-open intersection of `a` and `b`.

### <a name="val-plainintervalallen"></a>`plainIntervalAllen`

```sml
val plainIntervalAllen : plain_interval * plain_interval -> allen_relation option
```

`plainIntervalAllen (a, b)` classifies the Allen (1983) relation between non-empty plain intervals `a` and `b`.

### <a name="val-makeinstantinterval"></a>`makeInstantInterval`

```sml
val makeInstantInterval : DateTime.instant * DateTime.instant -> instant_interval
```

`makeInstantInterval (start, stop)` constructs the half-open UTC interval `[start, stop)`, empty if `start >= stop`.

### <a name="val-instantintervalbounds"></a>`instantIntervalBounds`

```sml
val instantIntervalBounds : instant_interval -> {start : DateTime.instant, stop : DateTime.instant} option
```

`instantIntervalBounds iv` returns `SOME {start, stop}` when non-empty, or `NONE` when empty.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-instantintervalbounds.start"></a>`start` | `DateTime.instant` |  |
| <a name="fld-instantintervalbounds.stop"></a>`stop` | `DateTime.instant` |  |

### <a name="val-instantintervalcontains"></a>`instantIntervalContains`

```sml
val instantIntervalContains : instant_interval * DateTime.instant -> bool
```

`instantIntervalContains (iv, inst)` is `true` iff `start <= inst < stop` for non-empty `iv`.

### <a name="val-instantintervalduration"></a>`instantIntervalDuration`

```sml
val instantIntervalDuration : instant_interval -> DateTime.duration
```

`instantIntervalDuration iv` returns the duration of `iv`, or [`DateTime.zeroDuration`](../sig/DATE_TIME.md#val-zeroduration) when empty.

### <a name="val-instantintervalintersect"></a>`instantIntervalIntersect`

```sml
val instantIntervalIntersect : instant_interval * instant_interval -> instant_interval
```

`instantIntervalIntersect (a, b)` returns the half-open intersection of `a` and `b`.

### <a name="val-instantintervalallen"></a>`instantIntervalAllen`

```sml
val instantIntervalAllen : instant_interval * instant_interval -> allen_relation option
```

`instantIntervalAllen (a, b)` classifies the Allen (1983) relation between non-empty instant intervals `a` and `b`.

---

<sub>Generated by runedoc from lib/calendar/date\_range\_sig.sml; do not edit.</sub>
