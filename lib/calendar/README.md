# Dates, times, and calendars

<!-- Area: Mathematics, time, and finance -->

Pure Standard ML civil dates, wall-clock times, UTC instants, IANA time zones,
discrete and continuous date ranges, twelve calendar systems, business-day
calendars, RFC 5545 recurrences, format codecs, and temporal aggregations.

Provides unboxed 63-bit Rata Die `CivilDate` and nanosecond `TimeOfDay`
primitives; `DateTime` durations, unzoned `plain` date-times, unambiguous UTC
`instant` values, astronomical Julian Dates, and an embedded IERS leap-second
table; pure-SML RFC 8536 TZif and POSIX.1-2017 `TimeZone` evaluation with TC39
Temporal DST disambiguation; `DateRange` discrete ranges, coalesced sets,
continuous half-open intervals, and Allen's 13 relations; `CalendarSystem`
interchange and chronological pivot buckets across Gregorian, Julian, ISO-8601,
Fiscal 4-4-5, Hebrew, Islamic Tabular, Islamic Umm al-Qura, Persian, Chinese
lunisolar, Coptic, Ethiopic, Indian Saka, and Japanese eras; bitset-compiled
`BusinessCalendar` schedules and ISDA day counts; bounded RFC 5545
`CalendarRecurrence`; CLDR, `strftime`, ISO 8601, RFC 3339, and RFC 9557
`CalendarFormat` codecs; and polymorphic `CalendarSeries` pivot aggregations.

This library is Rune-only per `docs/plans/lib/calendar.md` D9: compiled,
documented, and executed exclusively with `rune` and `runevm` without non-Rune
host compiler shims.
