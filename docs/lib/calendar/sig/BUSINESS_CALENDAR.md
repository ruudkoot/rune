# signature BUSINESS_CALENDAR

[Dates, times, and calendars](../README.md) &rsaquo; Date and time &rsaquo; **BUSINESS_CALENDAR**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 41 of 41 entries documented |
| Tests | not listed |
| Source | [lib/calendar/business\_calendar\_sig.sml](../../../../lib/calendar/business_calendar_sig.sml) |

## Synopsis

```sml
signature BUSINESS_CALENDAR
structure BusinessCalendar :> BUSINESS_CALENDAR
```

| Implementation |  | Source |
| --- | --- | --- |
| [`BusinessCalendar`](../str/BusinessCalendar.md) |  | [lib/calendar/business\_calendar.sml](../../../../lib/calendar/business_calendar.sml) |

Bitset-compiled business-day calendars with O(1) lookup, O(1) popcount
business-day counts, O(log W) business-day addition, joint FX calendars,
ISDA roll conventions, tenors, coupon schedules, and exact day-count fractions.

## Interface

<pre>
signature BUSINESS_CALENDAR =
sig
  type <a href="#type-t">t</a>
  datatype <a href="#type-observed_rule">observed_rule</a> =
      <a href="#con-unobserved">Unobserved</a>
    | <a href="#con-nearestweekday">NearestWeekday</a>
    | <a href="#con-nextmonday">NextMonday</a>
    | <a href="#con-nextbusinessday">NextBusinessDay</a>
  datatype <a href="#type-easter_kind">easter_kind</a> =
      <a href="#con-westerngregorian">WesternGregorian</a>
    | <a href="#con-easternorthodox">EasternOrthodox</a>
  datatype <a href="#type-holiday_rule">holiday_rule</a> =
      <a href="#con-fixeddate">FixedDate</a> of {
        <a href="#fld-fixeddate.name">name</a> : string, <a href="#fld-fixeddate.month">month</a> : int, <a href="#fld-fixeddate.day">day</a> : int,
        <a href="#fld-fixeddate.observed">observed</a> : observed_rule,
        <a href="#fld-fixeddate.fromyear">fromYear</a> : int option, <a href="#fld-fixeddate.toyear">toYear</a> : int option
      }
    | <a href="#con-nthweekday">NthWeekday</a> of {
        <a href="#fld-nthweekday.name">name</a> : string, <a href="#fld-nthweekday.month">month</a> : int, <a href="#fld-nthweekday.weekday">weekday</a> : CivilDate.weekday, <a href="#fld-nthweekday.nth">nth</a> : int,
        <a href="#fld-nthweekday.fromyear">fromYear</a> : int option, <a href="#fld-nthweekday.toyear">toYear</a> : int option
      }
    | <a href="#con-lastweekday">LastWeekday</a> of {
        <a href="#fld-lastweekday.name">name</a> : string, <a href="#fld-lastweekday.month">month</a> : int, <a href="#fld-lastweekday.weekday">weekday</a> : CivilDate.weekday,
        <a href="#fld-lastweekday.fromyear">fromYear</a> : int option, <a href="#fld-lastweekday.toyear">toYear</a> : int option
      }
    | <a href="#con-easteroffset">EasterOffset</a> of {
        <a href="#fld-easteroffset.name">name</a> : string, <a href="#fld-easteroffset.kind">kind</a> : easter_kind, <a href="#fld-easteroffset.offsetdays">offsetDays</a> : int,
        <a href="#fld-easteroffset.fromyear">fromYear</a> : int option, <a href="#fld-easteroffset.toyear">toYear</a> : int option
      }
    | <a href="#con-calendarholiday">CalendarHoliday</a> of {
        <a href="#fld-calendarholiday.name">name</a> : string, <a href="#fld-calendarholiday.system">system</a> : CalendarSystem.system,
        <a href="#fld-calendarholiday.month">month</a> : int, <a href="#fld-calendarholiday.isleapmonth">isLeapMonth</a> : bool, <a href="#fld-calendarholiday.day">day</a> : int,
        <a href="#fld-calendarholiday.observed">observed</a> : observed_rule,
        <a href="#fld-calendarholiday.fromyear">fromYear</a> : int option, <a href="#fld-calendarholiday.toyear">toYear</a> : int option
      }
    | <a href="#con-vernalequinoxjp">VernalEquinoxJp</a> of {<a href="#fld-vernalequinoxjp.name">name</a> : string, <a href="#fld-vernalequinoxjp.observed">observed</a> : observed_rule, <a href="#fld-vernalequinoxjp.fromyear">fromYear</a> : int option, <a href="#fld-vernalequinoxjp.toyear">toYear</a> : int option}
    | <a href="#con-autumnalequinoxjp">AutumnalEquinoxJp</a> of {<a href="#fld-autumnalequinoxjp.name">name</a> : string, <a href="#fld-autumnalequinoxjp.observed">observed</a> : observed_rule, <a href="#fld-autumnalequinoxjp.fromyear">fromYear</a> : int option, <a href="#fld-autumnalequinoxjp.toyear">toYear</a> : int option}
    | <a href="#con-citizenssandwichjp">CitizensSandwichJp</a> of {<a href="#fld-citizenssandwichjp.name">name</a> : string, <a href="#fld-citizenssandwichjp.fromyear">fromYear</a> : int option, <a href="#fld-citizenssandwichjp.toyear">toYear</a> : int option}
    | <a href="#con-incidentalholiday">IncidentalHoliday</a> of {<a href="#fld-incidentalholiday.name">name</a> : string, <a href="#fld-incidentalholiday.date">date</a> : CivilDate.t}
    | <a href="#con-extraworkingday">ExtraWorkingDay</a> of {<a href="#fld-extraworkingday.name">name</a> : string, <a href="#fld-extraworkingday.date">date</a> : CivilDate.t}
  type <a href="#type-weekend_regime">weekend_regime</a> = {
    <a href="#fld-weekend_regime.fromdate">fromDate</a> : CivilDate.t option,
    <a href="#fld-weekend_regime.weekends">weekends</a> : CivilDate.weekday list
  }
  type <a href="#type-spec">spec</a> = {
    <a href="#fld-spec.name">name</a> : string,
    <a href="#fld-spec.compiledyears">compiledYears</a> : int * int,
    <a href="#fld-spec.weekends">weekends</a> : CivilDate.weekday list,
    <a href="#fld-spec.weekendregimes">weekendRegimes</a> : weekend_regime list,
    <a href="#fld-spec.rules">rules</a> : holiday_rule list
  }
  datatype <a href="#type-roll_convention">roll_convention</a> =
      <a href="#con-unadjusted">Unadjusted</a>
    | <a href="#con-following">Following</a>
    | <a href="#con-modifiedfollowing">ModifiedFollowing</a>
    | <a href="#con-preceding">Preceding</a>
    | <a href="#con-modifiedpreceding">ModifiedPreceding</a>
    | <a href="#con-endofmonthmodifiedfollowing">EndOfMonthModifiedFollowing</a>
  datatype <a href="#type-tenor">tenor</a> =
      <a href="#con-spot">Spot</a> of int
    | <a href="#con-tenordays">TenorDays</a> of int
    | <a href="#con-tenorweeks">TenorWeeks</a> of int
    | <a href="#con-tenormonths">TenorMonths</a> of int
    | <a href="#con-tenoryears">TenorYears</a> of int
    | <a href="#con-immquarterly">ImmQuarterly</a> of int
  datatype <a href="#type-stub_rule">stub_rule</a> =
      <a href="#con-shortfront">ShortFront</a>
    | <a href="#con-longfront">LongFront</a>
    | <a href="#con-shortback">ShortBack</a>
    | <a href="#con-longback">LongBack</a>
  type <a href="#type-schedule_spec">schedule_spec</a> = {
    <a href="#fld-schedule_spec.effective">effective</a> : CivilDate.t,
    <a href="#fld-schedule_spec.termination">termination</a> : CivilDate.t,
    <a href="#fld-schedule_spec.tenor">tenor</a> : tenor,
    <a href="#fld-schedule_spec.calendar">calendar</a> : t,
    <a href="#fld-schedule_spec.roll">roll</a> : roll_convention,
    <a href="#fld-schedule_spec.stub">stub</a> : stub_rule,
    <a href="#fld-schedule_spec.endofmonth">endOfMonth</a> : bool,
    <a href="#fld-schedule_spec.maxperiods">maxPeriods</a> : int
  }
  datatype <a href="#type-day_count">day_count</a> =
      <a href="#con-act360">Act360</a>
    | <a href="#con-act365fixed">Act365Fixed</a>
    | <a href="#con-actactisda">ActActIsda</a>
    | <a href="#con-actacticma">ActActIcma</a> of {<a href="#fld-actacticma.frequency">frequency</a> : int, <a href="#fld-actacticma.refstart">refStart</a> : CivilDate.t, <a href="#fld-actacticma.refend">refEnd</a> : CivilDate.t}
    | <a href="#con-thirty360us">Thirty360Us</a>
    | <a href="#con-thirtye360eurobond">ThirtyE360Eurobond</a>
    | <a href="#con-thirtye360isda">ThirtyE360Isda</a> of {<a href="#fld-thirtye360isda.ismaturity">isMaturity</a> : bool}
    | <a href="#con-bus252">Bus252</a> of t
  val <a href="#val-maxcompiledyears">maxCompiledYears</a> : int
  val <a href="#val-compile">compile</a> : spec -&gt; t
  val <a href="#val-name">name</a> : t -&gt; string
  val <a href="#val-withextraholidays">withExtraHolidays</a> : t * (CivilDate.t * string) list -&gt; t
  val <a href="#val-withextraworkingdays">withExtraWorkingDays</a> : t * (CivilDate.t * string) list -&gt; t
  val <a href="#val-joinintersection">joinIntersection</a> : string * t * t -&gt; t
  val <a href="#val-joinunion">joinUnion</a> : string * t * t -&gt; t
  val <a href="#val-easterdate">easterDate</a> : easter_kind * int -&gt; CivilDate.t
  val <a href="#val-isbusinessday">isBusinessDay</a> : t * CivilDate.t -&gt; bool
  val <a href="#val-isweekend">isWeekend</a> : t * CivilDate.t -&gt; bool
  val <a href="#val-isholiday">isHoliday</a> : t * CivilDate.t -&gt; bool
  val <a href="#val-holidaynames">holidayNames</a> : t * CivilDate.t -&gt; string list
  val <a href="#val-adjust">adjust</a> : roll_convention -&gt; t * CivilDate.t -&gt; CivilDate.t
  val <a href="#val-nextbusinessday">nextBusinessDay</a> : t * CivilDate.t -&gt; CivilDate.t
  val <a href="#val-prevbusinessday">prevBusinessDay</a> : t * CivilDate.t -&gt; CivilDate.t
  val <a href="#val-addbusinessdays">addBusinessDays</a> : t * CivilDate.t * int -&gt; CivilDate.t
  val <a href="#val-businessdaysbetween">businessDaysBetween</a> : t * CivilDate.t * CivilDate.t -&gt; int
  val <a href="#val-businessdaysinrange">businessDaysInRange</a> : {<a href="#fld-businessdaysinrange.calendar">calendar</a> : t, <a href="#fld-businessdaysinrange.range">range</a> : DateRange.t, <a href="#fld-businessdaysinrange.maxdays">maxDays</a> : int} -&gt; CivilDate.t list
  val <a href="#val-immdate">immDate</a> : int * int -&gt; CivilDate.t
  val <a href="#val-nextimmdate">nextImmDate</a> : CivilDate.t -&gt; CivilDate.t
  val <a href="#val-advancetenor">advanceTenor</a> : t * roll_convention -&gt; CivilDate.t * tenor -&gt; CivilDate.t
  val <a href="#val-generateschedule">generateSchedule</a> : schedule_spec -&gt; CivilDate.t list
  val <a href="#val-yearfractionrational">yearFractionRational</a> : day_count -&gt; CivilDate.t * CivilDate.t -&gt; {<a href="#fld-yearfractionrational.num">num</a> : IntInf.int, <a href="#fld-yearfractionrational.den">den</a> : IntInf.int}
  val <a href="#val-yearfraction">yearFraction</a> : day_count -&gt; CivilDate.t * CivilDate.t -&gt; real
  val <a href="#val-isoweekends">isoWeekends</a> : t
  val <a href="#val-target2">target2</a> : t
  val <a href="#val-usnyse">usNyse</a> : t
  val <a href="#val-usfederal">usFederal</a> : t
  val <a href="#val-uklondon">ukLondon</a> : t
  val <a href="#val-jptokyo">jpTokyo</a> : t
end
</pre>

### <a name="type-t"></a>`t`

```sml
type t
```

Immutable compiled business-day calendar backed by a 1-bit/day bitmap and prefix-sum popcount rank table.

### <a name="type-observed_rule"></a>`observed_rule`

```sml
datatype observed_rule =
    Unobserved
  | NearestWeekday
  | NextMonday
  | NextBusinessDay
```

Observed-holiday shift policy when a fixed holiday lands on a weekend.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-unobserved"></a>`Unobserved` |  | Holiday is observed only on its calendar date with no weekend shift. |
| <a name="con-nearestweekday"></a>`NearestWeekday` |  | US Federal shift: Saturday observed on Friday, Sunday observed on Monday. |
| <a name="con-nextmonday"></a>`NextMonday` |  | UK/Commonwealth shift: Saturday and Sunday shift to Monday, cascading consecutive holidays to Tuesday. |
| <a name="con-nextbusinessday"></a>`NextBusinessDay` |  | Advance to the first following non-weekend non-holiday date. |

### <a name="type-easter_kind"></a>`easter_kind`

```sml
datatype easter_kind =
    WesternGregorian
  | EasternOrthodox
```

Christian Easter computational basis.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-westerngregorian"></a>`WesternGregorian` |  | Anonymous Gregorian Easter computus. |
| <a name="con-easternorthodox"></a>`EasternOrthodox` |  | Julian Meeus Easter converted to proleptic Gregorian. |

### <a name="type-holiday_rule"></a>`holiday_rule`

```sml
datatype holiday_rule =
    FixedDate of {
      name : string, month : int, day : int,
      observed : observed_rule,
      fromYear : int option, toYear : int option
    }
  | NthWeekday of {
      name : string, month : int, weekday : CivilDate.weekday, nth : int,
      fromYear : int option, toYear : int option
    }
  | LastWeekday of {
      name : string, month : int, weekday : CivilDate.weekday,
      fromYear : int option, toYear : int option
    }
  | EasterOffset of {
      name : string, kind : easter_kind, offsetDays : int,
      fromYear : int option, toYear : int option
    }
  | CalendarHoliday of {
      name : string, system : CalendarSystem.system,
      month : int, isLeapMonth : bool, day : int,
      observed : observed_rule,
      fromYear : int option, toYear : int option
    }
  | VernalEquinoxJp of {name : string, observed : observed_rule, fromYear : int option, toYear : int option}
  | AutumnalEquinoxJp of {name : string, observed : observed_rule, fromYear : int option, toYear : int option}
  | CitizensSandwichJp of {name : string, fromYear : int option, toYear : int option}
  | IncidentalHoliday of {name : string, date : CivilDate.t}
  | ExtraWorkingDay of {name : string, date : CivilDate.t}
```

Declarative recurring or incidental holiday or working-day rule.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-fixeddate"></a>`FixedDate` | `{ name : string, month : int, day : int, observed : observed_rule, fromYear : int option, toYear : int option }` | Fixed Gregorian month/day holiday with optional observed shift and year bounds. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fixeddate.name"></a>`name` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fixeddate.month"></a>`month` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fixeddate.day"></a>`day` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fixeddate.observed"></a>`observed` | `observed_rule` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fixeddate.fromyear"></a>`fromYear` | `int option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fixeddate.toyear"></a>`toYear` | `int option` |  |
| <a name="con-nthweekday"></a>`NthWeekday` | `{ name : string, month : int, weekday : CivilDate.weekday, nth : int, fromYear : int option, toYear : int option }` | `nth` occurrence of `weekday` in `month`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-nthweekday.name"></a>`name` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-nthweekday.month"></a>`month` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-nthweekday.weekday"></a>`weekday` | `CivilDate.weekday` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-nthweekday.nth"></a>`nth` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-nthweekday.fromyear"></a>`fromYear` | `int option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-nthweekday.toyear"></a>`toYear` | `int option` |  |
| <a name="con-lastweekday"></a>`LastWeekday` | `{ name : string, month : int, weekday : CivilDate.weekday, fromYear : int option, toYear : int option }` | Final occurrence of `weekday` in `month`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-lastweekday.name"></a>`name` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-lastweekday.month"></a>`month` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-lastweekday.weekday"></a>`weekday` | `CivilDate.weekday` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-lastweekday.fromyear"></a>`fromYear` | `int option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-lastweekday.toyear"></a>`toYear` | `int option` |  |
| <a name="con-easteroffset"></a>`EasterOffset` | `{ name : string, kind : easter_kind, offsetDays : int, fromYear : int option, toYear : int option }` | Fixed day offset from Western Gregorian or Eastern Orthodox Easter Sunday. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-easteroffset.name"></a>`name` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-easteroffset.kind"></a>`kind` | `easter_kind` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-easteroffset.offsetdays"></a>`offsetDays` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-easteroffset.fromyear"></a>`fromYear` | `int option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-easteroffset.toyear"></a>`toYear` | `int option` |  |
| <a name="con-calendarholiday"></a>`CalendarHoliday` | `{ name : string, system : CalendarSystem.system, month : int, isLeapMonth : bool, day : int, observed : observed_rule, fromYear : int option, toYear : int option }` | Movable holiday defined in another [`CalendarSystem.system`](../sig/CALENDAR_SYSTEM.md#type-system). |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-calendarholiday.name"></a>`name` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-calendarholiday.system"></a>`system` | `CalendarSystem.system` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-calendarholiday.month"></a>`month` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-calendarholiday.isleapmonth"></a>`isLeapMonth` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-calendarholiday.day"></a>`day` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-calendarholiday.observed"></a>`observed` | `observed_rule` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-calendarholiday.fromyear"></a>`fromYear` | `int option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-calendarholiday.toyear"></a>`toYear` | `int option` |  |
| <a name="con-vernalequinoxjp"></a>`VernalEquinoxJp` | `{name : string, observed : observed_rule, fromYear : int option, toYear : int option}` | Japanese Vernal Equinox Day. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-vernalequinoxjp.name"></a>`name` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-vernalequinoxjp.observed"></a>`observed` | `observed_rule` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-vernalequinoxjp.fromyear"></a>`fromYear` | `int option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-vernalequinoxjp.toyear"></a>`toYear` | `int option` |  |
| <a name="con-autumnalequinoxjp"></a>`AutumnalEquinoxJp` | `{name : string, observed : observed_rule, fromYear : int option, toYear : int option}` | Japanese Autumnal Equinox Day. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-autumnalequinoxjp.name"></a>`name` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-autumnalequinoxjp.observed"></a>`observed` | `observed_rule` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-autumnalequinoxjp.fromyear"></a>`fromYear` | `int option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-autumnalequinoxjp.toyear"></a>`toYear` | `int option` |  |
| <a name="con-citizenssandwichjp"></a>`CitizensSandwichJp` | `{name : string, fromYear : int option, toYear : int option}` | Japanese Citizens' Holiday between two national holidays. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-citizenssandwichjp.name"></a>`name` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-citizenssandwichjp.fromyear"></a>`fromYear` | `int option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-citizenssandwichjp.toyear"></a>`toYear` | `int option` |  |
| <a name="con-incidentalholiday"></a>`IncidentalHoliday` | `{name : string, date : CivilDate.t}` | One-off unscheduled market or national closure on `date`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-incidentalholiday.name"></a>`name` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-incidentalholiday.date"></a>`date` | `CivilDate.t` |  |
| <a name="con-extraworkingday"></a>`ExtraWorkingDay` | `{name : string, date : CivilDate.t}` | Make-up working day overriding weekend or holiday closure on `date`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-extraworkingday.name"></a>`name` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-extraworkingday.date"></a>`date` | `CivilDate.t` |  |

### <a name="type-weekend_regime"></a>`weekend_regime`

```sml
type weekend_regime = {
  fromDate : CivilDate.t option,
  weekends : CivilDate.weekday list
}
```

Historical weekend regime effective from `fromDate` (inclusive).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-weekend_regime.fromdate"></a>`fromDate` | `CivilDate.t option` |  |
| <a name="fld-weekend_regime.weekends"></a>`weekends` | `CivilDate.weekday list` |  |

### <a name="type-spec"></a>`spec`

```sml
type spec = {
  name : string,
  compiledYears : int * int,
  weekends : CivilDate.weekday list,
  weekendRegimes : weekend_regime list,
  rules : holiday_rule list
}
```

Compilation specification with explicit bitmap window cap.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-spec.name"></a>`name` | `string` |  |
| <a name="fld-spec.compiledyears"></a>`compiledYears` | `int * int` | Inclusive `(startYear, endYear)` window capped by [`maxCompiledYears`](#val-maxcompiledyears). |
| <a name="fld-spec.weekends"></a>`weekends` | `CivilDate.weekday list` |  |
| <a name="fld-spec.weekendregimes"></a>`weekendRegimes` | `weekend_regime list` |  |
| <a name="fld-spec.rules"></a>`rules` | `holiday_rule list` |  |

### <a name="type-roll_convention"></a>`roll_convention`

```sml
datatype roll_convention =
    Unadjusted
  | Following
  | ModifiedFollowing
  | Preceding
  | ModifiedPreceding
  | EndOfMonthModifiedFollowing
```

ISDA 2006/2021 business-day adjustment roll conventions.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-unadjusted"></a>`Unadjusted` |  | Leave date unchanged even if non-business. |
| <a name="con-following"></a>`Following` |  | Roll forward to the next business day. |
| <a name="con-modifiedfollowing"></a>`ModifiedFollowing` |  | Roll forward unless that crosses a month boundary, else roll backward. |
| <a name="con-preceding"></a>`Preceding` |  | Roll backward to the previous business day. |
| <a name="con-modifiedpreceding"></a>`ModifiedPreceding` |  | Roll backward unless that crosses a month boundary, else roll forward. |
| <a name="con-endofmonthmodifiedfollowing"></a>`EndOfMonthModifiedFollowing` |  | Preserve month-end snapping with Modified Following adjustment. |

### <a name="type-tenor"></a>`tenor`

```sml
datatype tenor =
    Spot of int
  | TenorDays of int
  | TenorWeeks of int
  | TenorMonths of int
  | TenorYears of int
  | ImmQuarterly of int
```

Financial tenor descriptors for schedule and maturity calculation.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-spot"></a>`Spot` | `int` | `n` business-day settlement spot lag. |
| <a name="con-tenordays"></a>`TenorDays` | `int` | `n` calendar days. |
| <a name="con-tenorweeks"></a>`TenorWeeks` | `int` | `n` calendar weeks. |
| <a name="con-tenormonths"></a>`TenorMonths` | `int` | `n` calendar months. |
| <a name="con-tenoryears"></a>`TenorYears` | `int` | `n` calendar years. |
| <a name="con-immquarterly"></a>`ImmQuarterly` | `int` | `n`\-th IMM date (3rd Wednesday of March, June, September, or December). |

### <a name="type-stub_rule"></a>`stub_rule`

```sml
datatype stub_rule =
    ShortFront
  | LongFront
  | ShortBack
  | LongBack
```

Coupon schedule stub placement policy.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-shortfront"></a>`ShortFront` |  | Short irregular first period at effective date. |
| <a name="con-longfront"></a>`LongFront` |  | Long irregular first period merged with the adjacent regular period. |
| <a name="con-shortback"></a>`ShortBack` |  | Short irregular final period at termination date. |
| <a name="con-longback"></a>`LongBack` |  | Long irregular final period merged with the preceding regular period. |

### <a name="type-schedule_spec"></a>`schedule_spec`

```sml
type schedule_spec = {
  effective : CivilDate.t,
  termination : CivilDate.t,
  tenor : tenor,
  calendar : t,
  roll : roll_convention,
  stub : stub_rule,
  endOfMonth : bool,
  maxPeriods : int
}
```

Bond or swap coupon schedule generator specification.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-schedule_spec.effective"></a>`effective` | `CivilDate.t` |  |
| <a name="fld-schedule_spec.termination"></a>`termination` | `CivilDate.t` |  |
| <a name="fld-schedule_spec.tenor"></a>`tenor` | `tenor` |  |
| <a name="fld-schedule_spec.calendar"></a>`calendar` | `t` |  |
| <a name="fld-schedule_spec.roll"></a>`roll` | `roll_convention` |  |
| <a name="fld-schedule_spec.stub"></a>`stub` | `stub_rule` |  |
| <a name="fld-schedule_spec.endofmonth"></a>`endOfMonth` | `bool` |  |
| <a name="fld-schedule_spec.maxperiods"></a>`maxPeriods` | `int` |  |

### <a name="type-day_count"></a>`day_count`

```sml
datatype day_count =
    Act360
  | Act365Fixed
  | ActActIsda
  | ActActIcma of {frequency : int, refStart : CivilDate.t, refEnd : CivilDate.t}
  | Thirty360Us
  | ThirtyE360Eurobond
  | ThirtyE360Isda of {isMaturity : bool}
  | Bus252 of t
```

ISDA / ICMA day-count fraction conventions.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-act360"></a>`Act360` |  | Actual / 360. |
| <a name="con-act365fixed"></a>`Act365Fixed` |  | Actual / 365 Fixed. |
| <a name="con-actactisda"></a>`ActActIsda` |  | Actual / Actual (ISDA). |
| <a name="con-actacticma"></a>`ActActIcma` | `{frequency : int, refStart : CivilDate.t, refEnd : CivilDate.t}` | Actual / Actual (ICMA Rule 251). |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-actacticma.frequency"></a>`frequency` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-actacticma.refstart"></a>`refStart` | `CivilDate.t` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-actacticma.refend"></a>`refEnd` | `CivilDate.t` |  |
| <a name="con-thirty360us"></a>`Thirty360Us` |  | 30/360 US Bond Basis (NASD). |
| <a name="con-thirtye360eurobond"></a>`ThirtyE360Eurobond` |  | 30E/360 Eurobond Basis. |
| <a name="con-thirtye360isda"></a>`ThirtyE360Isda` | `{isMaturity : bool}` | 30E/360 (ISDA). |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-thirtye360isda.ismaturity"></a>`isMaturity` | `bool` |  |
| <a name="con-bus252"></a>`Bus252` | `t` | Business days under [`t`](#type-t) divided by 252. |

### <a name="val-maxcompiledyears"></a>`maxCompiledYears`

```sml
val maxCompiledYears : int
```

Maximum span in years allowed in `compiledYears` (`1000`) to bound bitmap allocation.

### <a name="val-compile"></a>`compile`

```sml
val compile : spec -> t
```

`compile spec` compiles declarative weekend and holiday rules into a bitset-indexed calendar.

**Raises** [`CivilDate.CalendarError`](../sig/CIVIL_DATE.md#exn-calendarerror) if `compiledYears` is invalid or exceeds [`maxCompiledYears`](#val-maxcompiledyears).

### <a name="val-name"></a>`name`

```sml
val name : t -> string
```

`name cal` returns the display identifier of `cal`.

### <a name="val-withextraholidays"></a>`withExtraHolidays`

```sml
val withExtraHolidays : t * (CivilDate.t * string) list -> t
```

`withExtraHolidays (cal, hs)` returns a calendar adding incidental closures `hs` to `cal`.

### <a name="val-withextraworkingdays"></a>`withExtraWorkingDays`

```sml
val withExtraWorkingDays : t * (CivilDate.t * string) list -> t
```

`withExtraWorkingDays (cal, ws)` returns a calendar adding make-up working days `ws` to `cal`.

### <a name="val-joinintersection"></a>`joinIntersection`

```sml
val joinIntersection : string * t * t -> t
```

`joinIntersection (label, a, b)` builds a joint calendar open only when both `a` and `b` are open.

### <a name="val-joinunion"></a>`joinUnion`

```sml
val joinUnion : string * t * t -> t
```

`joinUnion (label, a, b)` builds a joint calendar open whenever either `a` or `b` is open.

### <a name="val-easterdate"></a>`easterDate`

```sml
val easterDate : easter_kind * int -> CivilDate.t
```

`easterDate (kind, year)` computes Western Gregorian or Eastern Orthodox Easter Sunday for `year`.

**Example** `easterDate (WesternGregorian, 2026) = CivilDate.fromYmd {year = 2026, month = 4, day = 5}`

### <a name="val-isbusinessday"></a>`isBusinessDay`

```sml
val isBusinessDay : t * CivilDate.t -> bool
```

`isBusinessDay (cal, d)` tests whether `d` is a business day in `cal` (O(1) inside the compiled window).

**Example** `isBusinessDay (isoWeekends, CivilDate.fromYmd {year = 2026, month = 12, day = 8}) andalso not (isBusinessDay (isoWeekends, CivilDate.fromYmd {year = 2026, month = 12, day = 6}))`

### <a name="val-isweekend"></a>`isWeekend`

```sml
val isWeekend : t * CivilDate.t -> bool
```

`isWeekend (cal, d)` is `true` iff `d` falls on a configured weekend day for `cal`.

### <a name="val-isholiday"></a>`isHoliday`

```sml
val isHoliday : t * CivilDate.t -> bool
```

`isHoliday (cal, d)` is `true` iff `d` is closed due to a holiday rule (excluding extra working days).

### <a name="val-holidaynames"></a>`holidayNames`

```sml
val holidayNames : t * CivilDate.t -> string list
```

`holidayNames (cal, d)` returns the list of holiday names observed on `d` in `cal`.

### <a name="val-adjust"></a>`adjust`

```sml
val adjust : roll_convention -> t * CivilDate.t -> CivilDate.t
```

`adjust roll (cal, d)` adjusts `d` according to ISDA roll convention `roll` under `cal`.

### <a name="val-nextbusinessday"></a>`nextBusinessDay`

```sml
val nextBusinessDay : t * CivilDate.t -> CivilDate.t
```

`nextBusinessDay (cal, d)` returns the earliest business day strictly after `d`.

### <a name="val-prevbusinessday"></a>`prevBusinessDay`

```sml
val prevBusinessDay : t * CivilDate.t -> CivilDate.t
```

`prevBusinessDay (cal, d)` returns the latest business day strictly before `d`.

### <a name="val-addbusinessdays"></a>`addBusinessDays`

```sml
val addBusinessDays : t * CivilDate.t * int -> CivilDate.t
```

`addBusinessDays (cal, d, n)` moves `d` by `n` signed business days via O(log W) rank search.

### <a name="val-businessdaysbetween"></a>`businessDaysBetween`

```sml
val businessDaysBetween : t * CivilDate.t * CivilDate.t -> int
```

`businessDaysBetween (cal, d1, d2)` returns the signed business-day count in `[d1, d2)` via O(1) popcount rank.

### <a name="val-businessdaysinrange"></a>`businessDaysInRange`

```sml
val businessDaysInRange : {calendar : t, range : DateRange.t, maxDays : int} -> CivilDate.t list
```

`businessDaysInRange {calendar, range, maxDays}` lists all business days in `range` chronologically.

**Raises** [`CivilDate.CalendarError`](../sig/CIVIL_DATE.md#exn-calendarerror) if `maxDays < 0` or the count exceeds `maxDays`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-businessdaysinrange.calendar"></a>`calendar` | `t` |  |
| <a name="fld-businessdaysinrange.range"></a>`range` | `DateRange.t` |  |
| <a name="fld-businessdaysinrange.maxdays"></a>`maxDays` | `int` |  |

### <a name="val-immdate"></a>`immDate`

```sml
val immDate : int * int -> CivilDate.t
```

`immDate (year, quarter)` returns the IMM third Wednesday of March, June, September, or December (`quarter` in `1..4`).

**Raises** [`CivilDate.CalendarError`](../sig/CIVIL_DATE.md#exn-calendarerror) if `quarter` is outside `1..4`.

### <a name="val-nextimmdate"></a>`nextImmDate`

```sml
val nextImmDate : CivilDate.t -> CivilDate.t
```

`nextImmDate d` returns the first IMM quarterly date strictly after `d`.

### <a name="val-advancetenor"></a>`advanceTenor`

```sml
val advanceTenor : t * roll_convention -> CivilDate.t * tenor -> CivilDate.t
```

`advanceTenor (cal, roll) (d, ten)` advances `d` by tenor `ten` and adjusts under `(cal, roll)`.

### <a name="val-generateschedule"></a>`generateSchedule`

```sml
val generateSchedule : schedule_spec -> CivilDate.t list
```

`generateSchedule spec` generates an adjusted coupon date schedule from `spec`.

**Raises** [`CivilDate.CalendarError`](../sig/CIVIL_DATE.md#exn-calendarerror) on invalid bounds, non-positive tenor, or exceeding `maxPeriods`.

### <a name="val-yearfractionrational"></a>`yearFractionRational`

```sml
val yearFractionRational : day_count -> CivilDate.t * CivilDate.t -> {num : IntInf.int, den : IntInf.int}
```

`yearFractionRational dc (d1, d2)` computes the exact reduced rational day-count fraction from `d1` to `d2`.

**Example** `yearFractionRational Act360 (CivilDate.fromYmd {year = 2026, month = 1, day = 1}, CivilDate.fromYmd {year = 2026, month = 4, day = 1}) = {num = IntInf.fromInt 1, den = IntInf.fromInt 4}`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-yearfractionrational.num"></a>`num` | `IntInf.int` |  |
| <a name="fld-yearfractionrational.den"></a>`den` | `IntInf.int` |  |

### <a name="val-yearfraction"></a>`yearFraction`

```sml
val yearFraction : day_count -> CivilDate.t * CivilDate.t -> real
```

`yearFraction dc (d1, d2)` computes the floating-point day-count fraction from `d1` to `d2`.

### <a name="val-isoweekends"></a>`isoWeekends`

```sml
val isoWeekends : t
```

Built-in calendar closing Saturdays and Sundays with no holidays.

### <a name="val-target2"></a>`target2`

```sml
val target2 : t
```

Built-in Eurozone TARGET2 payment system holiday calendar.

### <a name="val-usnyse"></a>`usNyse`

```sml
val usNyse : t
```

Built-in New York Stock Exchange holiday calendar.

### <a name="val-usfederal"></a>`usFederal`

```sml
val usFederal : t
```

Built-in United States Federal Reserve holiday calendar.

### <a name="val-uklondon"></a>`ukLondon`

```sml
val ukLondon : t
```

Built-in United Kingdom (London) bank holiday calendar.

### <a name="val-jptokyo"></a>`jpTokyo`

```sml
val jpTokyo : t
```

Built-in Japan (Tokyo) national and market holiday calendar.

---

<sub>Generated by runedoc from lib/calendar/business\_calendar\_sig.sml; do not edit.</sub>
