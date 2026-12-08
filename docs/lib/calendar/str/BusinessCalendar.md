# structure BusinessCalendar

[Dates, times, and calendars](../README.md) &rsaquo; Date and time &rsaquo; [Structures](../structures.md) &rsaquo; **BusinessCalendar**

|  |  |
| --- | --- |
| Signature | [`BUSINESS_CALENDAR`](../sig/BUSINESS_CALENDAR.md) |
| Status | required |
| Members | 41 |
| Tests | not listed |
| Source | [lib/calendar/business\_calendar.sml](../../../../lib/calendar/business_calendar.sml) |

## Synopsis

```sml
structure BusinessCalendar :> BUSINESS_CALENDAR
```

## Members

What each means is on [`BUSINESS_CALENDAR`](../sig/BUSINESS_CALENDAR.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`day_count`](../sig/BUSINESS_CALENDAR.md#type-day_count) | `Act360` &#124; `Act365Fixed` &#124; `ActActIsda` &#124; `ActActIcma` &#124; `Thirty360Us` &#124; `ThirtyE360Eurobond` &#124; `ThirtyE360Isda` &#124; `Bus252` |
| datatype | [`easter_kind`](../sig/BUSINESS_CALENDAR.md#type-easter_kind) | `WesternGregorian` &#124; `EasternOrthodox` |
| datatype | [`holiday_rule`](../sig/BUSINESS_CALENDAR.md#type-holiday_rule) | `FixedDate` &#124; `NthWeekday` &#124; `LastWeekday` &#124; `EasterOffset` &#124; `CalendarHoliday` &#124; `VernalEquinoxJp` &#124; `AutumnalEquinoxJp` &#124; `CitizensSandwichJp` &#124; `IncidentalHoliday` &#124; `ExtraWorkingDay` |
| datatype | [`observed_rule`](../sig/BUSINESS_CALENDAR.md#type-observed_rule) | `Unobserved` &#124; `NearestWeekday` &#124; `NextMonday` &#124; `NextBusinessDay` |
| datatype | [`roll_convention`](../sig/BUSINESS_CALENDAR.md#type-roll_convention) | `Unadjusted` &#124; `Following` &#124; `ModifiedFollowing` &#124; `Preceding` &#124; `ModifiedPreceding` &#124; `EndOfMonthModifiedFollowing` |
| type | [`schedule_spec`](../sig/BUSINESS_CALENDAR.md#type-schedule_spec) | `{calendar : t, effective : CivilDate.t, endOfMonth : bool, maxPeriods : int, roll : roll_convention, stub : stub_rule, tenor : tenor, termination : CivilDate.t}` |
| type | [`spec`](../sig/BUSINESS_CALENDAR.md#type-spec) | `{compiledYears : int * int, name : string, rules : holiday_rule list, weekendRegimes : weekend_regime list, weekends : CivilDate.weekday list}` |
| datatype | [`stub_rule`](../sig/BUSINESS_CALENDAR.md#type-stub_rule) | `ShortFront` &#124; `LongFront` &#124; `ShortBack` &#124; `LongBack` |
| type | [`t`](../sig/BUSINESS_CALENDAR.md#type-t) | *a type of its own* |
| datatype | [`tenor`](../sig/BUSINESS_CALENDAR.md#type-tenor) | `Spot` &#124; `TenorDays` &#124; `TenorWeeks` &#124; `TenorMonths` &#124; `TenorYears` &#124; `ImmQuarterly` |
| type | [`weekend_regime`](../sig/BUSINESS_CALENDAR.md#type-weekend_regime) | `{fromDate : CivilDate.t option, weekends : CivilDate.weekday list}` |
| val | [`addBusinessDays`](../sig/BUSINESS_CALENDAR.md#val-addbusinessdays) | `t * CivilDate.t * int -> CivilDate.t` |
| val | [`adjust`](../sig/BUSINESS_CALENDAR.md#val-adjust) | `roll_convention -> t * CivilDate.t -> CivilDate.t` |
| val | [`advanceTenor`](../sig/BUSINESS_CALENDAR.md#val-advancetenor) | `t * roll_convention -> CivilDate.t * tenor -> CivilDate.t` |
| val | [`businessDaysBetween`](../sig/BUSINESS_CALENDAR.md#val-businessdaysbetween) | `t * CivilDate.t * CivilDate.t -> int` |
| val | [`businessDaysInRange`](../sig/BUSINESS_CALENDAR.md#val-businessdaysinrange) | `{calendar : t, maxDays : int, range : DateRange.t} -> CivilDate.t list` |
| val | [`compile`](../sig/BUSINESS_CALENDAR.md#val-compile) | `spec -> t` |
| val | [`easterDate`](../sig/BUSINESS_CALENDAR.md#val-easterdate) | `easter_kind * int -> CivilDate.t` |
| val | [`generateSchedule`](../sig/BUSINESS_CALENDAR.md#val-generateschedule) | `schedule_spec -> CivilDate.t list` |
| val | [`holidayNames`](../sig/BUSINESS_CALENDAR.md#val-holidaynames) | `t * CivilDate.t -> string list` |
| val | [`immDate`](../sig/BUSINESS_CALENDAR.md#val-immdate) | `int * int -> CivilDate.t` |
| val | [`isBusinessDay`](../sig/BUSINESS_CALENDAR.md#val-isbusinessday) | `t * CivilDate.t -> bool` |
| val | [`isHoliday`](../sig/BUSINESS_CALENDAR.md#val-isholiday) | `t * CivilDate.t -> bool` |
| val | [`isWeekend`](../sig/BUSINESS_CALENDAR.md#val-isweekend) | `t * CivilDate.t -> bool` |
| val | [`isoWeekends`](../sig/BUSINESS_CALENDAR.md#val-isoweekends) | `t` |
| val | [`joinIntersection`](../sig/BUSINESS_CALENDAR.md#val-joinintersection) | `string * t * t -> t` |
| val | [`joinUnion`](../sig/BUSINESS_CALENDAR.md#val-joinunion) | `string * t * t -> t` |
| val | [`jpTokyo`](../sig/BUSINESS_CALENDAR.md#val-jptokyo) | `t` |
| val | [`maxCompiledYears`](../sig/BUSINESS_CALENDAR.md#val-maxcompiledyears) | `int` |
| val | [`name`](../sig/BUSINESS_CALENDAR.md#val-name) | `t -> string` |
| val | [`nextBusinessDay`](../sig/BUSINESS_CALENDAR.md#val-nextbusinessday) | `t * CivilDate.t -> CivilDate.t` |
| val | [`nextImmDate`](../sig/BUSINESS_CALENDAR.md#val-nextimmdate) | `CivilDate.t -> CivilDate.t` |
| val | [`prevBusinessDay`](../sig/BUSINESS_CALENDAR.md#val-prevbusinessday) | `t * CivilDate.t -> CivilDate.t` |
| val | [`target2`](../sig/BUSINESS_CALENDAR.md#val-target2) | `t` |
| val | [`ukLondon`](../sig/BUSINESS_CALENDAR.md#val-uklondon) | `t` |
| val | [`usFederal`](../sig/BUSINESS_CALENDAR.md#val-usfederal) | `t` |
| val | [`usNyse`](../sig/BUSINESS_CALENDAR.md#val-usnyse) | `t` |
| val | [`withExtraHolidays`](../sig/BUSINESS_CALENDAR.md#val-withextraholidays) | `t * (CivilDate.t * string) list -> t` |
| val | [`withExtraWorkingDays`](../sig/BUSINESS_CALENDAR.md#val-withextraworkingdays) | `t * (CivilDate.t * string) list -> t` |
| val | [`yearFraction`](../sig/BUSINESS_CALENDAR.md#val-yearfraction) | `day_count -> CivilDate.t * CivilDate.t -> real` |
| val | [`yearFractionRational`](../sig/BUSINESS_CALENDAR.md#val-yearfractionrational) | `day_count -> CivilDate.t * CivilDate.t -> {den : IntInf.int, num : IntInf.int}` |

---

<sub>Generated by runedoc from lib/calendar/business\_calendar.sml; do not edit.</sub>
