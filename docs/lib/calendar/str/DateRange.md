# structure DateRange

[Dates, times, and calendars](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; [Structures](../structures.md) &rsaquo; **DateRange**

|  |  |
| --- | --- |
| Signature | [`DATE_RANGE`](../sig/DATE_RANGE.md) |
| Status | required |
| Members | 47 |
| Tests | not listed |
| Source | [lib/calendar/date\_range.sml](../../../../lib/calendar/date_range.sml) |

## Synopsis

```sml
structure DateRange :> DATE_RANGE
```

## Members

What each means is on [`DATE_RANGE`](../sig/DATE_RANGE.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`allen_relation`](../sig/DATE_RANGE.md#type-allen_relation) | `Before` &#124; `Meets` &#124; `Overlaps` &#124; `FinishedBy` &#124; `Contains` &#124; `Starts` &#124; `Equals` &#124; `StartedBy` &#124; `During` &#124; `Finishes` &#124; `OverlappedBy` &#124; `MetBy` &#124; `After` |
| type | [`instant_interval`](../sig/DATE_RANGE.md#type-instant_interval) | *a type of its own* |
| type | [`plain_interval`](../sig/DATE_RANGE.md#type-plain_interval) | *a type of its own* |
| type | [`set`](../sig/DATE_RANGE.md#type-set) | *a type of its own* |
| type | [`t`](../sig/DATE_RANGE.md#type-t) | *a type of its own* |
| val | [`adjacent`](../sig/DATE_RANGE.md#val-adjacent) | `t * t -> bool` |
| val | [`allen`](../sig/DATE_RANGE.md#val-allen) | `t * t -> allen_relation option` |
| val | [`bounds`](../sig/DATE_RANGE.md#val-bounds) | `t -> {first : CivilDate.t, last : CivilDate.t} option` |
| val | [`clamp`](../sig/DATE_RANGE.md#val-clamp) | `t * CivilDate.t -> CivilDate.t option` |
| val | [`closed`](../sig/DATE_RANGE.md#val-closed) | `CivilDate.t * CivilDate.t -> t` |
| val | [`compare`](../sig/DATE_RANGE.md#val-compare) | `t * t -> order` |
| val | [`contains`](../sig/DATE_RANGE.md#val-contains) | `t * CivilDate.t -> bool` |
| val | [`dayCount`](../sig/DATE_RANGE.md#val-daycount) | `t -> int` |
| val | [`empty`](../sig/DATE_RANGE.md#val-empty) | `t` |
| val | [`emptySet`](../sig/DATE_RANGE.md#val-emptyset) | `set` |
| val | [`foldDays`](../sig/DATE_RANGE.md#val-folddays) | `(CivilDate.t * 'a -> 'a) -> 'a -> t -> 'a` |
| val | [`halfOpen`](../sig/DATE_RANGE.md#val-halfopen) | `CivilDate.t * CivilDate.t -> t` |
| val | [`hull`](../sig/DATE_RANGE.md#val-hull) | `t * t -> t` |
| val | [`instantIntervalAllen`](../sig/DATE_RANGE.md#val-instantintervalallen) | `instant_interval * instant_interval -> allen_relation option` |
| val | [`instantIntervalBounds`](../sig/DATE_RANGE.md#val-instantintervalbounds) | `instant_interval -> {start : DateTime.instant, stop : DateTime.instant} option` |
| val | [`instantIntervalContains`](../sig/DATE_RANGE.md#val-instantintervalcontains) | `instant_interval * DateTime.instant -> bool` |
| val | [`instantIntervalDuration`](../sig/DATE_RANGE.md#val-instantintervalduration) | `instant_interval -> DateTime.duration` |
| val | [`instantIntervalIntersect`](../sig/DATE_RANGE.md#val-instantintervalintersect) | `instant_interval * instant_interval -> instant_interval` |
| val | [`intersect`](../sig/DATE_RANGE.md#val-intersect) | `t * t -> t` |
| val | [`isEmpty`](../sig/DATE_RANGE.md#val-isempty) | `t -> bool` |
| val | [`isSubrange`](../sig/DATE_RANGE.md#val-issubrange) | `t * t -> bool` |
| val | [`makeInstantInterval`](../sig/DATE_RANGE.md#val-makeinstantinterval) | `DateTime.instant * DateTime.instant -> instant_interval` |
| val | [`makePlainInterval`](../sig/DATE_RANGE.md#val-makeplaininterval) | `DateTime.plain * DateTime.plain -> plain_interval` |
| val | [`overlaps`](../sig/DATE_RANGE.md#val-overlaps) | `t * t -> bool` |
| val | [`plainIntervalAllen`](../sig/DATE_RANGE.md#val-plainintervalallen) | `plain_interval * plain_interval -> allen_relation option` |
| val | [`plainIntervalBounds`](../sig/DATE_RANGE.md#val-plainintervalbounds) | `plain_interval -> {start : DateTime.plain, stop : DateTime.plain} option` |
| val | [`plainIntervalContains`](../sig/DATE_RANGE.md#val-plainintervalcontains) | `plain_interval * DateTime.plain -> bool` |
| val | [`plainIntervalDuration`](../sig/DATE_RANGE.md#val-plainintervalduration) | `plain_interval -> DateTime.duration` |
| val | [`plainIntervalIntersect`](../sig/DATE_RANGE.md#val-plainintervalintersect) | `plain_interval * plain_interval -> plain_interval` |
| val | [`setComplementWithin`](../sig/DATE_RANGE.md#val-setcomplementwithin) | `{exclude : set, universe : t} -> set` |
| val | [`setDifference`](../sig/DATE_RANGE.md#val-setdifference) | `set * set -> set` |
| val | [`setFromList`](../sig/DATE_RANGE.md#val-setfromlist) | `t list -> set` |
| val | [`setGaps`](../sig/DATE_RANGE.md#val-setgaps) | `set -> t list` |
| val | [`setIntersect`](../sig/DATE_RANGE.md#val-setintersect) | `set * set -> set` |
| val | [`setIsEmpty`](../sig/DATE_RANGE.md#val-setisempty) | `set -> bool` |
| val | [`setMember`](../sig/DATE_RANGE.md#val-setmember) | `set * CivilDate.t -> bool` |
| val | [`setRanges`](../sig/DATE_RANGE.md#val-setranges) | `set -> t vector` |
| val | [`setTotalDays`](../sig/DATE_RANGE.md#val-settotaldays) | `set -> IntInf.int` |
| val | [`setUnion`](../sig/DATE_RANGE.md#val-setunion) | `set * set -> set` |
| val | [`singleton`](../sig/DATE_RANGE.md#val-singleton) | `CivilDate.t -> t` |
| val | [`splitEveryDays`](../sig/DATE_RANGE.md#val-spliteverydays) | `{maxChunks : int, range : t, stepDays : int} -> t list` |
| val | [`toList`](../sig/DATE_RANGE.md#val-tolist) | `{maxDays : int, range : t} -> CivilDate.t list` |

---

<sub>Generated by runedoc from lib/calendar/date\_range.sml; do not edit.</sub>
