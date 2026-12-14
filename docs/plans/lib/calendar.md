# Roadmap: Human, Astronomical & Financial Calendars, Time Zones, Recurrences, and Economic Time Series (`lib/calendar`)

XML Part 1 ([xml.md](xml.md), `c721e789cb`), XML Part 2
([xml-part2.md](xml-part2.md), `0b21e11455`), SVG / CSS / 2D Geometry / Color /
Compression ([svg.md](svg.md), `68a43e2e9b`), Raster Images / ICC / Exif /
PNG-3 / JPEG ([image.md](image.md), `975bd07569`), TIFF 6.0 / OpenType /
PDF 1.7 & 2.0 ([pdf.md](pdf.md), `5b57373796`), and 3D Geometry / Numerical
Math & Statistics / Font Shaping & LaTeX Math / 2D & 3D Vector Graphics /
Mathematical & Statistical Plotting ([plot.md](plot.md), `3bbec81121`)
established Rune's text, data-format, numerical, typography, vector graphics,
and plotting stack. Building cleanly on those sealed foundations—and keeping
`lib/unicode`, the compiler build plans (`rune.plan`, `runedoc.plan`,
`runeopt.plan`, `runeisa.plan`), and
[libhosts.sml](../../../tests/runner/libhosts.sml) completely untouched—this
roadmap designs and specifies **a strictly acyclic, zero-graphics, Rune-only
pure-SML '97 calendar and civil-time library (`lib/calendar`,
`Area: Date and time`)** plus a **non-breaking demand-loaded economic and
financial plotting bridge (`PlotCalendar`) inside `lib/plot`** (mirroring
`SvgDraw`/`PdfDraw` under Alternative A1 in [plot.md](plot.md)), with zero C
FFI (`no _prim`), compiled, tested, and executed exclusively by Rune
(`bin/rune` on `bin/runevm`, following `D9` of [plot.md](plot.md) and `D42` of
[haskell98.md](../language/haskell98.md)):

- **Core Civil & Timeline Primitives (`CivilDate`, `TimeOfDay`, `DateTime`):**
  Unboxed 63-bit *Rata Die* `CivilDate.t` (`RD 1 = 0001-01-01` proleptic
  Gregorian, `RD 719,163 = 1970-01-01`), unboxed 63-bit nanosecond-of-day
  `TimeOfDay.t` (`[0 .. 86,399,999,999,999]`), zero-division two-word
  `DateTime.plain` (`{date, time}`), UTC timeline `DateTime.instant`
  (`{utcDays, utcNanos}` with Julian Date `JD` / Modified Julian Date `MJD`),
  split exact `DateTime.duration` vs. calendar-relative `CivilDate.period` with
  explicit end-of-month roll policies (`ConstrainEndOfMonth`, `OverflowMonth`,
  `PreserveEndOfMonth`, `RejectInvalidDay`), Neri-Schneider (2023) Euclidean
  Affine Function $O(1)$ Gregorian bijections, ISO-8601 week dates, sign-safe
  SML '97 Basis `Date`/`Time` bridges, and an embedded pure-SML **IERS
  leap-second table** (`taiMinusUtcSeconds`, `elapsedSiNanos`, plus a parser
  for `/usr/share/zoneinfo/leap-seconds.list`).
- **Pure-SML IANA Time Zones & DST Disambiguation (`TimeZone`):**
  Complete **RFC 8536 `TZif` (v1, v2, v3)** binary parser and **POSIX.1-2017 TZ
  footer rule** evaluator (`CET-1CEST,M3.5.0,M10.5.0/3` projecting arbitrary
  future years beyond 2038 and 2400), on-demand `/usr/share/zoneinfo` loader
  with a bounded LRU cache plus built-in offline `utc` and fixed ISO
  east-of-UTC offset zones, `TimeZone.zoned` readings, and **TC39 `Temporal`**
  gap/fold DST disambiguation (`DisambiguateCompatible`, `DisambiguateEarlier`,
  `DisambiguateLater`, `DisambiguateReject`).
- **Discrete Ranges, Coalesced Sets & Continuous Intervals (`DateRange`):**
  Closed discrete `DateRange.t` (`[first..last]` or empty), canonical sorted
  disjoint `DateRange.set` ($O(\log n)$ membership and $O(n + m)$ Boolean
  `union`, `intersect`, `difference`, `complementWithin`), continuous half-open
  `[start, stop)` intervals over `DateTime.plain` and `DateTime.instant`, and
  all 13 **Allen (1983) Interval Algebra** relations.
- **12 Human & Astronomical Calendar Systems + Pivot-Table Buckets (`CalendarSystem`):**
  Lossless bidirectional `CivilDate.t <-> cal_date` conversions across
  **Gregorian**, **Julian** (plus configurable historical Gregorian-reform
  cutovers such as `1582-10-15` Papal and `1752-09-14` British), **ISO-8601
  Week**, **Corporate Fiscal** (monthly & retail `4-4-5` / `4-5-4` / `5-4-4`),
  **Hebrew (Jewish)** (19-year Metonic cycle, *Molad* of Tishrei, all four
  *Dehiyyot* postponements, distinct `AdarI`/`AdarII` vs. `Adar`), **Islamic
  Tabular** (Civil Type IIa Friday epoch & Astronomical Type IIc Thursday
  epoch), **Islamic Umm al-Qura** (Saudi astronomical Hijri), **Persian (Solar
  Hijri / Jalali)** (astronomical Tehran vernal equinox & 33-year arithmetic),
  **Chinese Lunisolar** (pure-SML Meeus solar terms *Zhongqi* & new moons
  *Shuo* at `UTC+8`, 60-year sexagenary stem-branch cycle, exact leap months),
  **Coptic**, **Ethiopic**, **Indian National (Saka)**, and **Japanese Imperial
  Eras (`Meiji`..`Reiwa`)**—paired with a strictly chronologically ordered
  `CalendarSystem.bucket` (`GrainEra`..`GrainDay`) designed directly for pivot
  tables and temporal aggregations.
- **Bitset-Compiled Business-Day Calendars & Financial Tenors (`BusinessCalendar`):**
  Declarative recurring and incidental weekend/holiday rules (arbitrary 7-bit
  weekend masks and historical weekend-regime shifts, observed shift rules
  including US Fri/Mon and UK double-Mondayization cascades, Western and
  Eastern Orthodox Easter, Japanese vernal/autumnal equinox and Citizens'
  Holiday sandwich rules, movable cross-calendar Islamic/Hebrew/Chinese
  holidays, incidental closures, extra working weekend days, and joint FX
  calendars) compiled into a compact 1-bit-per-day bitmap + 64-day prefix-sum
  popcount rank table (~16 KiB for 300 years) delivering **$O(1)$
  `isBusinessDay`**, **$O(1)$ `businessDaysBetween`**, and **$O(\log W)$
  `addBusinessDays`**. Also provides `lib/finance`-ready ISDA roll conventions,
  tenors, IMM quarterly dates, coupon schedule generation with stub rules,
  exact rational (`IntInf` `{num, den}`) + `real` day-count fractions
  (`Act/360`, `Act/365F`, `Act/Act ISDA`, `Act/Act ICMA`, `30/360 US`,
  `30E/360`, `30E/360 ISDA`, `Bus/252`), and curated `isoWeekends`, `target2`,
  `usNyse`, `usFederal`, `ukLondon`, and `jpTokyo` presets.
- **Bounded RFC 5545 `RRULE` Recurrences (`CalendarRecurrence`):**
  Parser, serializer, and step-bounded lazy iterator supporting `DAILY`,
  `WEEKLY`, `MONTHLY`, `YEARLY`, `INTERVAL`, `COUNT`, `UNTIL`, `BYMONTH`,
  `BYMONTHDAY` (including `-1`), `BYDAY` (including `3MO` and `-1FR`),
  `BYSETPOS`, `WKST`, `RDATE`, and `EXDATE`.
- **Dual Custom Format Engine & Wire Codecs (`CalendarFormat`):**
  Compiled format AST supporting both **Unicode UTS #35 CLDR / JSR-310**
  patterns (`"yyyy-MM-dd"`, `"yyyy-'Q'Q"`, `"GGGG y MMMM d"`, leap-month
  markers) and Unix **`strftime`** (`"%Y-%m-%d %H:%M:%S %z"`, `"%G-W%V-%u"`,
  `"%Y-Q%q"`) across all 12 calendar systems and extensible `locale` records,
  bidirectional parsing, and fast-path **ISO 8601**, **RFC 3339**, and **RFC
  9557 IXDTF** (`2026-12-08T09:30:00+01:00[Europe/Amsterdam][u-ca=hebrew]`)
  codecs with configurable `:60` leap-second handling.
- **Pivot Aggregation, Time-Series Resampling & `PlotCalendar` (`CalendarSeries` + `lib/plot`):**
  Zero-graphics `CalendarSeries` provides polymorphic `'a` pivot-table
  grouping, gap filling, OHLC bar aggregation, rolling windows, `asOfJoin`, and
  multi-scale hierarchical calendar ticks. A demand-loaded **`PlotCalendar`**
  module in `lib/plot` (alongside two additive `Plot.withXTicks` /
  `Plot.withYTicks` modifiers on `PLOT`) composes directly with `Plot.grid`,
  `Plot.compile`, `Plot.toDraw`, and `Plot.toImage` to render multi-scale date
  axes, **business-day gap-compressed financial axes**, OHLC candlesticks,
  step-hold central-bank policy-rate curves, and NBER-style recession shading
  bands from `DateRange.t list`.
- **Explicit non-goals (with clean future-roadmap handoffs):**
  SI physical metrology (the `time, length, mass` dimensional unit system) and
  general/special relativistic proper-time scales (`TCG`, `TCB`, `TDB`,
  orbital satellite clock corrections) are deferred to a future physical-time
  roadmap; `lib/calendar` hands off cleanly via `DateTime.taiMinusUtcSeconds`,
  `DateTime.elapsedSiNanos`, `toJulianDate`, and `toModifiedJulianDate`.
  Quantitative derivative pricing, yield-curve bootstrapping, and portfolio
  valuation belong to a future `lib/finance` roadmap; `lib/calendar` provides
  the calendar, schedule, roll-convention, and exact day-count layer it builds
  on. Compilation on non-Rune SML '97 compilers (`MLton`, `SML/NJ`, `Poly/ML`,
  `MLKit`) is outside scope (`D9`). Full multi-megabyte CLDR locale bundles
  for all 800+ BCP-47 locales are omitted in favor of an extensible `locale`
  record with curated built-in tables (`D6`).

Written on 2026-12-08 in the `xml_roadmap_documentation` worktree on top of
XML Part 1 (`c721e789cb`), XML Part 2 (`0b21e11455`), SVG (`68a43e2e9b`),
Image (`975bd07569`), PDF (`5b57373796`), and Plot (`3bbec81121`). All ten
architectural decisions (`D1`–`D10`) were approved by the owner on 2026-12-08.

What it rests on:

- **The codebase.** Inspection of sealed public interfaces across
  [sig_date.sml](../../../lib/basis/sig_date.sml),
  [date.sml](../../../lib/basis/date.sml),
  [sig_time.sml](../../../lib/basis/sig_time.sml),
  [time.sml](../../../lib/basis/time.sml),
  [utf8_sig.sml](../../../lib/unicode/utf8_sig.sml),
  [color_sig.sml](../../../lib/color/color_sig.sml),
  [plot_sig.sml](../../../lib/plot/plot_sig.sml),
  [plot_scale_sig.sml](../../../lib/plot/plot_scale_sig.sml), and
  [plot_theme_sig.sml](../../../lib/plot/plot_theme_sig.sml), plus Rune's
  63-bit immediate `int` semantics in [language.md](../../language.md) and
  repository wiring in [Makefile](../../../Makefile),
  [AGENTS.md](../../../AGENTS.md), [tools.sml](../../../tests/runner/tools.sml),
  [libhosts.sml](../../../tests/runner/libhosts.sml),
  [exampleprojects.sml](../../../tests/runner/exampleprojects.sml), and
  [external-main.sml](../../../tests/runner/external-main.sml).
- **The specifications.** IETF RFC 8536 (`TZif`), IETF RFC 3339, IETF RFC 9557
  (IXDTF), IETF RFC 5545 (`RRULE`), ISO 8601-1:2019 & ISO 8601-2:2019,
  POSIX.1-2017 TZ rules, Unicode UTS #35 (LDML/CLDR date-time patterns), and
  ISDA 2006/2021 Definitions (business-day adjustments & day-count fractions).
- **The literature & host reference oracles.** Dershowitz & Reingold (2018),
  Neri & Schneider (2023), Meeus (1998), Allen (1983), Hinnant C++20
  `<chrono>`, TC39 `Temporal`, JSR-310 (`java.time`), Rust `jiff` & `icu4x`,
  QuantLib / OpenGamma Strata, and the host-installed **ICU 74**
  (`libicui18n.so.74` / `ucal_open_74`), `/usr/share/zoneinfo` (`TZif` +
  `tzdata.zi` + `leap-seconds.list`), `/usr/bin/zdump`, and Python 3
  `zoneinfo` / `datetime`.

---

## Status

| Milestone | What | Depends on | State |
|---|---|---|---|
| M0 | This roadmap (`docs/plans/lib/calendar.md`) | Plot (`3bbec81121`) | done 2026-12-08 |
| M1 | `CivilDate` & `TimeOfDay`: unboxed 63-bit Rata Die & nanosecond representations, Neri-Schneider (2023) EAF bijection, ISO-8601 weeks, `Period` with EOM roll policies, JDN/MJD, and sign-safe Basis `Date` bridge | M0 | done 2026-12-08 |
| M2 | `DateTime` (`duration`, `plain`, `instant`) & IERS Leap-Second Table (`defaultIersLeapTable`, `leap-seconds.list` parser, `taiMinusUtcSeconds`, `elapsedSiNanos`, Basis `Time` bridge) | M1 | done 2026-12-08 |
| M3 | `TimeZone`: pure-SML RFC 8536 `TZif` (v1/v2/v3) binary parser, POSIX.1-2017 TZ footer evaluator, `/usr/share/zoneinfo` bounded LRU loader, `zoned`, and TC39 `Temporal` DST disambiguation (`zdump` & Python `zoneinfo` parity) | M2 | done 2026-12-08 |
| M4 | `DateRange`: discrete `DateRange.t`, canonical coalesced `DateRange.set` ($O(\log n)$ membership, $O(n+m)$ Boolean algebra), continuous half-open `plain_interval` / `instant_interval`, and Allen's 13 Interval Algebra relations | M2 | done 2026-12-08 |
| M5 | `CalendarSystem` Part 1 (Solar, Fiscal & Pivot Buckets): `Gregorian`, `Julian`, `JulianGregorian` historical cutover, `IsoWeek`, `Fiscal` (monthly & retail `4-4-5`/`4-5-4`/`5-4-4`), `Coptic`, `Ethiopic`, `IndianCivil` (Saka), `Japanese` (`Meiji`..`Reiwa`), plus total-ordered chronological `bucket` & `grain` algebra | M1, M4 | done 2026-12-08 |
| M6 | `CalendarSystem` Part 2 (Lunisolar & Astronomical): `Hebrew` (19-year Metonic, *Molad*, 4 *Dehiyyot*, `AdarI`/`AdarII`), `IslamicTabularCivil`/`Astro`, `IslamicUmmAlQura`, `PersianAstro`/`Arithmetic`, and `Chinese` (pure-SML Meeus solar terms *Zhongqi* & new moons *Shuo* at `UTC+8`, 60-year stem-branch, leap months) — `ICU 74` parity | M5 | done 2026-12-08 |
| M7 | `BusinessCalendar`: declarative weekend/holiday DSL (historical weekend shifts, US/UK observed rules, Western & Orthodox Easter, JP equinox & sandwich rules, cross-calendar holidays, incidental closures/workdays, joint FX calendars), compiled ~16 KiB bitmap + prefix-sum popcount rank index ($O(1)$ `isBusinessDay` & `businessDaysBetween`, $O(\log W)$ `addBusinessDays`), ISDA roll conventions, tenors, IMM dates, coupon schedules, exact rational & float day counts, and `target2`/`usNyse`/`usFederal`/`ukLondon`/`jpTokyo` presets | M4, M6 | done 2026-12-08 |
| M8 | `CalendarRecurrence`: RFC 5545 `RRULE` parser, printer, and step-bounded lazy iterator (`DAILY`/`WEEKLY`/`MONTHLY`/`YEARLY`, `BYMONTH`, `BYMONTHDAY`, `BYDAY`, `BYSETPOS`, `COUNT`, `UNTIL`, `EXDATE`, `RDATE`) | M4, M7 | done 2026-12-08 |
| M9 | `CalendarFormat`: unified CLDR/JSR-310 + `strftime` compiled format engine across all 12 calendar systems & extensible `locale` records, bidirectional parsers, and fast-path ISO 8601, RFC 3339, and RFC 9557 IXDTF codecs with configurable `:60` leap-second modes | M3, M6 | done 2026-12-08 |
| M10 | `CalendarSeries` & demand-loaded `PlotCalendar` (`lib/plot` + additive `Plot.withXTicks`/`withYTicks`): pivot-table grouping, gap filling, OHLC aggregation, rolling windows, `asOfJoin`, hierarchical calendar ticks, business-day gap-compressed plot axis, candlesticks, step-hold policy-rate curves, and NBER recession bands | M7, M9 | done 2026-12-08 |
| M11 | Pure-SML external conformance runner `bin/rune-external calendarconf` (`tests/runner/calendarconf.sml`) verifying live parity against `ICU 74` (`libicui18n.so.74`), `zdump`, Python `zoneinfo`, `/usr/share/zoneinfo/leap-seconds.list`, and ISDA vectors | M8, M10 | done 2026-12-08 |
| M12 | Two standalone Rune-only example projects (`examples/calendar/{multi_calendar_pivot,finance_schedule_and_plot}`, `gate = RuneOnly`, with `--out DIR`) | M11 | done 2026-12-08 |
| M13 | `-O2 --count` performance benchmarks (`tests/lib/calendar/bench.sml`) & 16 MiB fixed-heap bomb-resistance proof (`tests/runner/calendar-bomb-bound.sml` -> `calendar/@bomb-bound`) | M11 | done 2026-12-08 |
| M14 | Full `runedoc` pages (`docs/lib/calendar/`, refreshed `docs/lib/plot/` & `docs/lib/README.md`), `AGENTS.md` Rune-only note, `make check-docs-generated`, `--tier test-lib`, `scenarios/install/rbc`, and final verification sign-off | M12, M13 | done 2026-12-08 |

Parallelism in the DAG:

- After `M1 -> M2` establish the core primitives (`CivilDate`, `TimeOfDay`,
  `DateTime`), **`M3` (`TimeZone`)** and **`M4 -> M5 -> M6` (`DateRange` +
  `CalendarSystem`)** have zero mutual dependencies and run fully in parallel.
- Once `M3` and `M6` land, **`M7` (`BusinessCalendar`)** and **`M9`
  (`CalendarFormat`)** run concurrently.
- Once `M10` (`CalendarSeries` + `PlotCalendar`) lands, **`M11`
  (`calendarconf`)**, **`M12` (examples)**, and **`M13` (benchmarks + 16 MiB
  bomb-bound)** can be developed and verified in parallel before `M14` wiring.

---

## Architectural Decisions (D1-D10)

```mermaid
flowchart BT
  unicode["lib/unicode (existing, untouched)"]
  calendar["lib/calendar (NEW, zero-graphics, Rune-only: CivilDate, TimeOfDay, DateTime, TimeZone, DateRange, CalendarSystem, BusinessCalendar, CalendarRecurrence, CalendarFormat, CalendarSeries)"]
  plot["lib/plot (existing + additive withXTicks/withYTicks + demand-loaded PlotCalendar)"]
  finance["future lib/finance (consumes BusinessCalendar, tenors, schedules, exact day counts)"]
  phys["future physical-time / orbital roadmap (consumes IERS leap_table & JD/MJD)"]

  calendar --> unicode
  plot --> calendar
  finance -.-> calendar
  phys -.-> calendar
```

### `D1` — Strict 5-Type Temporal Ontology, Collision-Free Naming & Zero-Overhead Representations

Naive calendar libraries (`java.util.Date`, C `struct tm`, JavaScript `Date`,
and unzoned-vs-zoned Python `datetime`) fail by collapsing distinct temporal
concepts into a single `datetime` type. An unzoned civil reading such as
`2026-03-29T02:30:00` does not exist in `Europe/Amsterdam` (DST spring-forward
gap), while `2026-10-25T02:30:00` occurs twice (DST fall-back fold). Adding
`"1 calendar day"` to a zoned `09:00` across a spring-forward transition must
yield `09:00` (23 elapsed hours), whereas adding `86,400` exact seconds to an
`Instant` yields `10:00`.

Furthermore, SML '97's Basis Library already binds top-level `Date` and `Time`,
with three legacy traps documented in [sig_date.sml](../../../lib/basis/sig_date.sml):
(a) `Date.offset` measures duration **west of UTC** (`+05:00` = `UTC-5`), the
opposite of ISO 8601 / RFC 3339 / RFC 9557 / RFC 8536; (b) `Date.yearDay` is
0-based (`0..365`) rather than ISO 1-based (`1..366`); and (c) local-zone
dates call C's 32-bit `struct tm` with no arbitrary IANA timezone support.

`lib/calendar` therefore uses collision-free names, strictly adopts ISO
**east-of-UTC** offsets and 1-based ordinal days, and separates five sealed
types exploiting Rune's **63-bit immediate `int`** ([language.md](../../language.md)):

| Type | Representation | Precision & Range | Complexity of Core Ops |
|---|---|---|---|
| `CivilDate.t` | Single unboxed 63-bit `int` (*Rata Die* `rd`, `RD 1 = 0001-01-01`) | 1 day across $\pm 1.26 \times 10^{16}$ years | $O(1)$ unboxed `+`, `-`, `compare`, `weekday` (`rd mod 7`), zero heap allocation |
| `TimeOfDay.t` | Single unboxed 63-bit `int` nanoseconds since midnight (`[0 .. 86,399,999,999,999]`) | 1 ns (uses 47 of 62 positive bits) | $O(1)$ unboxed `+`, `-`, `compare`, zero heap allocation |
| `DateTime.plain` | `{date : CivilDate.t, time : TimeOfDay.t}` | 1 ns across $\pm 10^9$ years | **$O(1)$ zero-division** `date`/`time` projection & `(d, tod)` combination; 2-word compare |
| `DateTime.instant` | `{utcDays : int, utcNanos : int}` (normalized `0 <= utcNanos < 86_400_000_000_000`) | 1 ns across $\pm 10^9$ years | Exact UTC timeline ordering, arithmetic, `JD`/`MJD`, and `IntInf` epoch-ns conversion |
| `TimeZone.zoned` | `{instant : DateTime.instant, zone : TimeZone.t, offsetSec : int, abbr : string, isDst : bool}` | Arbitrary IANA zone & year | Binary search over `TZif` transition table + POSIX TZ rule fallback + explicit DST disambiguation |

Why `DateTime.plain` and `DateTime.instant` use a two-word `(days, nanos)`
representation instead of a single 64-bit nanosecond counter: a signed 64-bit
nanosecond count overflows outside `1677..2262`, breaking historical Julian
(`4713 BCE`), Hebrew (`3761 BCE`), Islamic (`622 CE`), and multi-century
economic/astronomical calendars, and would force expensive 64-bit division on
every `toDate` / `toTimeOfDay` call. The `(days, nanos)` split achieves both
astronomical range and zero-division conversions between `CivilDate.t`,
`TimeOfDay.t`, and `DateTime.plain`.

### `D2` — Leap Seconds Policy & Future Physical-Time TAI Handoff

1. **Civil arithmetic uses exact 86,400-second proleptic civil days:** Every
   civil day in `CivilDate`, `TimeOfDay`, `DateTime.plain`, `DateTime.instant`,
   and `TimeZone.zoned` has exactly `86,400` civil seconds (matching POSIX,
   ISO 8601, RFC 3339, RFC 9557 `Temporal`, JSR-310, ISDA, and CGPM 2022
   Resolution 4). Thus `"2017-01-01T12:00Z - 2016-12-31T12:00Z"` is always
   `86,400s`, and future scheduled tenors never silently shift when IERS
   publishes a new leap-second bulletin.
2. **Explicit `:60` parser modes (`DateTime.leap_second_mode`):** External
   timestamps legally containing `:60` (e.g. `2016-12-31T23:59:60Z`) are
   governed by an explicit policy rather than silent truncation or crashes:
   - `ClampTo59_999999999` (default, matching TC39 `Temporal` and JSR-310),
   - `RollToNextSecond` (advances to `00:00:00` of the next day),
   - `ValidateIersTable of leap_table` (accepts `:60` *only* on genuine IERS
     UTC leap-second insertion instants—clamping to `59.999999999`—and rejects
     bogus `:60` timestamps such as `2026-05-10T12:00:60Z`),
   - `RejectLeapSecond`.
3. **Embedded IERS Leap-Second Table (`DateTime.leap_table`):** Bundles all 27
   historical UTC leap seconds (`1972-06-30` through `2016-12-31`, `TAI - UTC`
   from `10s` to `37s`) plus a pure-SML parser for
   `/usr/share/zoneinfo/leap-seconds.list` (NTP epoch `1900-01-01`). Exposes
   `taiMinusUtcSeconds` and `elapsedSiNanos`, providing the exact TAI/TT bridge
   needed by the future physical-time / satellite-mechanics roadmap without
   complicating civil calendar operations.

### `D3` — Split `Duration` vs. Calendar `Period`, plus `DateRange`, `DateRange.set` & Allen's 13 Relations

Mixing fixed time spans (`PT1H30M`) with calendar-relative spans (`P1M`) is a
classic source of bugs because months and years have variable lengths and are
non-associative (`(2026-01-31 + 1M) + 1M = 2026-03-28`, whereas
`2026-01-31 + 2M = 2026-03-31`).

- **`DateTime.duration`** represents an exact signed civil time span
  `{days : int, nanos : int}` (`0 <= nanos < 86_400_000_000_000`), forming an
  exact Abelian group.
- **`CivilDate.period`** represents a calendar-relative vector
  `{years : int, months : int, weeks : int, days : int}` (ISO 8601
  `P1Y2M3W4D`) evaluated under an explicit `CivilDate.roll_month_mode`:
  `ConstrainEndOfMonth` (default: `Jan 31 + 1M -> Feb 28/29`), `OverflowMonth`
  (`-> Mar 3/2`), `PreserveEndOfMonth` (`Feb 28 + 1M -> Mar 31`, required for
  financial EOM bond schedules), or `RejectInvalidDay`.
- **`DateRange`** provides closed discrete `DateRange.t` (`[first..last]` or
  empty), canonical coalesced disjoint **`DateRange.set`** (`DateRange.t vector`
  with $O(\log n)$ membership and $O(n + m)$ Boolean algebra), continuous
  half-open `[start, stop)` intervals (`plain_interval`, `instant_interval`),
  and all 13 **Allen (1983) Interval Algebra** relations.

### `D4` — 12 Human & Astronomical Calendar Systems + Chronological Pivot-Table Buckets

Every human calendar system converts losslessly through `CivilDate.t` (*Rata
Die*) with exact round-trip invariants `toCivilDate (fromCivilDate sys d) = d`
and `fromCivilDate sys (toCivilDate c) = c`:

1. **Gregorian** (`Gregorian`) — proleptic Gregorian (`BCE`/`CE` eras + signed
   astronomical year `0 = 1 BCE`).
2. **Julian & Historical Cutover** (`Julian`, `JulianGregorian of CivilDate.t`)
   — proleptic Julian plus configurable reform date (`1582-10-15` Papal,
   `1752-09-14` British/American, `1918-02-14` Russian, etc.).
3. **ISO-8601 Week Calendar** (`IsoWeek`) — 52/53-week Monday-start years.
4. **Corporate Fiscal & Retail 4-4-5** (`Fiscal of fiscal_kind`) — monthly
   fiscal years (e.g., US Federal Oct 1, UK/Japan Apr 1, Australia Jul 1) plus
   52/53-week retail `4-4-5`, `4-5-4`, and `5-4-4` accounting calendars.
5. **Hebrew (Jewish)** (`Hebrew`) — 19-year Metonic cycle, *Molad* of Tishrei
   in *halakim*, all four *Dehiyyot* postponements, 353/354/355 common and
   383/384/385 leap years with explicit `isLeapMonth` / `Adar I` (`month = 12`)
   and `Adar II` (`month = 13`).
6. **Islamic Tabular (Civil & Astronomical)** (`IslamicTabularCivil` Type IIa
   Friday epoch `622-07-16 Julian`, `IslamicTabularAstro` Type IIc Thursday
   epoch `622-07-15 Julian`) — 30-year leap cycle.
7. **Islamic Umm al-Qura** (`IslamicUmmAlQura`) — Saudi official astronomical
   Hijri calendar (bundled official month-length table `1300..1600 AH` + Meeus
   crescent-visibility fallback outside the table, matching ICU
   `islamic-umalqura`).
8. **Persian (Solar Hijri / Jalali)** (`PersianAstro` Tehran `52.5 deg E`
   astronomical vernal equinox noon rule matching ICU `persian`, plus
   `PersianArithmetic` 33-year / 2820-year cycle).
9. **Chinese Lunisolar** (`Chinese`) — pure-SML Meeus solar longitude (*Zhongqi*
   major solar terms at multiples of $30^\circ$) and lunar conjunction (*Shuo*)
   at China Standard Time (`UTC+8`), sexagenary 60-year Heavenly Stem + Earthly
   Branch cycle, and exact `isLeapMonth` detection (also underlying Korean
   Dangun and Vietnamese lunisolar dates).
10. **Coptic & Ethiopic** (`Coptic`, `Ethiopic`) — 12 × 30-day months plus a
    5- or 6-day 13th month (*Epagomenal* / *Pagume*).
11. **Indian National (Saka)** (`IndianCivil`) — 1957 reform calendar anchored
    to Gregorian leap years (`Chaitra 1 = Mar 22` common / `Mar 21` leap).
12. **Japanese Imperial Eras** (`Japanese`) — exact accession-day transitions
    for `Meiji` (`1868-09-08`), `Taisho` (`1912-07-30`), `Showa`
    (`1926-12-25`), `Heisei` (`1989-01-08`), and `Reiwa` (`2019-05-01`), with
    `Gannen` formatting for era year 1.

**Abstract Pivot-Table Buckets (`CalendarSystem.bucket`):** Grouping a pivot
table by formatted strings breaks sorting (`"Apr 2026" < "Jan 2026"`, `"Adar
II"` vs. `"Adar I"`) and prevents gap filling. `CalendarSystem.bucket` is a
typed abstract key parameterized by `(system, grain)` (`GrainEra`, `GrainYear`,
`GrainHalfYear`, `GrainQuarter`, `GrainMonth`, `GrainWeek`, `GrainDay`) with
strict chronological ordering (`compareBucket`), exact date coverage
(`bucketRange : bucket -> DateRange.t`), and sequential stepping
(`stepBucket : bucket * int -> bucket`).

### `D5` — Bitset-Compiled `BusinessCalendar` & `lib/finance` Primitives

Evaluating a holiday rule list on every date check makes multi-decade bond
cashflow schedules slow. `BusinessCalendar.compile` evaluates declarative
rules once over a configurable window (default `1900..2200`, ~110,000 days)
into a **`Word64Vector.vector` 1-bit-per-day bitmap (~13.7 KiB)** plus a
**64-day block prefix-sum popcount array (~2.4 KiB)**:

- `isBusinessDay (cal, d)`: **$O(1)$** single bit test inside the compiled
  window; exact rule evaluation outside.
- `businessDaysBetween (cal, d1, d2)`: **$O(1)$** prefix-sum popcount
  subtraction (zero day-by-day looping even across centuries).
- `addBusinessDays (cal, d, n)`: **$O(\log W)$** binary search on the prefix
  table followed by intra-word bit selection.
- **Rule expressiveness:** Historical weekend-regime cutovers (e.g., Saudi
  Arabia's 2013 Thu/Fri -> Fri/Sat shift), observed holiday shifts (`NearestWeekday`
  US Fri/Mon, `NextMonday` UK/Commonwealth including Dec 25/26 double-Mondayize
  cascade, `NextBusinessDay`), Western Gregorian & Eastern Orthodox Easter
  offsets, Japanese vernal/autumnal equinoxes & Citizens' Holiday sandwich
  rule, cross-calendar `CalendarHoliday` rules (Islamic/Hebrew/Chinese movable
  holidays), incidental closures (`IncidentalHoliday`) and make-up working
  weekend days (`ExtraWorkingDay`), year validity intervals, and joint FX
  calendars (`joinIntersection`, `joinUnion`).
- **Financial readiness for `lib/finance`:** ISDA business-day roll conventions
  (`Unadjusted`, `Following`, `ModifiedFollowing`, `Preceding`,
  `ModifiedPreceding`, `EndOfMonthModifiedFollowing`), tenors (`Spot`, `Days`,
  `Weeks`, `Months`, `Years`, `ImmQuarterly`), coupon schedule generation with
  front/back short/long stub rules, exact rational `{num : IntInf.int, den :
  IntInf.int}` + `real` day-count fractions (`Act360`, `Act365Fixed`,
  `ActActIsda`, `ActActIcma`, `Thirty360Us`, `ThirtyE360Isda`,
  `ThirtyE360Eurobond`, `Bus252`), and curated built-in calendars
  (`isoWeekends`, `target2`, `usNyse`, `usFederal`, `ukLondon`, `jpTokyo`).

### `D6` — Dual Custom Format Engine (CLDR + `strftime`) & Fast-Path Wire Codecs

Classic `strftime` (`%Y-%m-%d`) lacks era, quarter, leap-month, and RFC 9557
timezone-annotation tokens, while Unix/SML developers still expect `%Y-%m-%d`
convenience. `CalendarFormat` compiles **both** Unicode UTS #35 CLDR / JSR-310
patterns (`compileCldr`) and Unix `strftime` strings (`compileStrftime`) into
the same typed `pattern` AST, parameterized by an extensible `locale` record
(built-in `isoLocale` and `enUsLocale`, plus transliterated & native UTF-8
month/era tables for all 12 calendar systems). Dedicated fast-path codecs
implement **ISO 8601**, **RFC 3339**, and **RFC 9557 IXDTF**
(`2026-12-08T09:30:00.123456789+01:00[Europe/Amsterdam][u-ca=hebrew]`) with
configurable `:60` leap-second modes.

### `D7` — Bounded RFC 5545 `RRULE` Recurrence Engine

`CalendarRecurrence` parses, formats, and lazily evaluates RFC 5545 recurrence
rules (`FREQ`, `INTERVAL`, `COUNT`, `UNTIL`, `BYMONTH`, `BYMONTHDAY`, `BYDAY`,
`BYSETPOS`, `WKST`, `RDATE`, `EXDATE`) with strict iteration and candidate
caps (`limits`), eliminating starvation or exponential-expansion DoS on
unsatisfiable rules such as `FREQ=DAILY;BYMONTH=2;BYMONTHDAY=31`.

### `D8` — Zero-Graphics `lib/calendar` + Demand-Loaded `PlotCalendar` Bridge in `lib/plot`

Keeping `lib/calendar` strictly `requires unicode end` guarantees zero graphics
or XML dependencies for servers, databases, pivot tables, and `lib/finance`.
Inside `lib/calendar`, `CalendarSeries` implements polymorphic `'a` pivot-table
grouping, missing-bucket gap filling, OHLC aggregation, rolling windows,
as-of joins (`asOfJoin`), and multi-scale hierarchical calendar ticks.

Inside `lib/plot` (`annotate "demand"`, adding `calendar` to
`lib/plot/library.build`), two additive, backward-compatible functions on
`PLOT` (`withXTicks` and `withYTicks : PlotScale.tick list option -> plot2d ->
plot2d`) enable **`PlotCalendar` (`PLOT_CALENDAR`)** to produce ordinary
composable `Plot.layer2d` and `Plot.plot2d` values supporting:
- Multi-scale hierarchical calendar x-axes (`dateScale`, `instantScale`),
- **Business-day gap-compressed financial axes (`businessDayScale`)** collapsing
  weekends and `BusinessCalendar` holidays so equity/FX charts have zero dead
  weekend gaps,
- `timeSeries2d`, `stepHold2d` (zero-order hold for central-bank policy rates),
  `candlestick2d` / `ohlcBars2d`, and `eventBands2d` (NBER recession shading
  from `DateRange.t list`).

### `D9` — Rune-Only Target Policy

Following `D9` of [plot.md](plot.md) and `D42` of
[haskell98.md](../language/haskell98.md), `lib/calendar` and its examples
(`gate = RuneOnly` in [exampleprojects.sml](../../../tests/runner/exampleprojects.sml))
are compiled and verified exclusively by Rune (`bin/rune` on `bin/runevm`),
leaving [libhosts.sml](../../../tests/runner/libhosts.sml) and non-Rune host
compilers untouched.

### `D10` — Live Differential Oracles & 16 MiB Heap Proof

Zero new system packages are needed; all external reference engines are already
installed on the host:
- **ICU 74 (`libicui18n.so.74` / `ucal_open_74`):** live multi-century
  differential oracle for Gregorian, Julian, Hebrew, Islamic Tabular, Islamic
  Umm al-Qura, Persian, Chinese lunisolar, Coptic, Ethiopic, Indian Saka, and
  Japanese imperial eras.
- **`/usr/share/zoneinfo` + `/usr/bin/zdump` + Python 3 `zoneinfo`:** live
  RFC 8536 `TZif` and POSIX TZ rule parity across global IANA zones, pre-1970
  offsets, DST gaps/folds, `Pacific/Apia` (`2011-12-30` skipped day), and
  `Australia/Lord_Howe` (30-minute DST).
- **`/usr/share/zoneinfo/leap-seconds.list`:** live verification of the
  embedded IERS leap-second table and parser.
- **ISDA / QuantLib reference vectors & 16 MiB bomb proof:** certified
  day-count fractions, IMM dates, and `tests/runner/calendar-bomb-bound.sml`
  (`calendar/@bomb-bound`) under `--heap-size 16777216 --heap-limit 16777216`.

---

## Mathematical, Astronomical & Algorithmic Foundations

### 1. *Rata Die*, Unix Epoch & Astronomical Julian Date Relations

Let $r = \text{toRataDie}(d) \in \mathbb{Z}$ with $r = 1$ at proleptic
Gregorian `0001-01-01` (Monday). Then:

$$
\begin{aligned}
\text{UnixDay}(r) &= r - 719{,}163 & (\text{RD } 719{,}163 = \text{1970-01-01}) \\
\text{JDN}(r) &= r + 1{,}721{,}425 & (\text{noon-to-noon integer Julian Day Number}) \\
\text{MJD}(r) &= r - 678{,}576 & (\text{RD } 678{,}576 = \text{1858-11-17}) \\
\text{JD}(r, n) &= r + 1{,}721{,}424.5 + \frac{n}{8.64 \times 10^{13}} & (0 \le n < 8.64 \times 10^{13}\text{ ns}) \\
\text{weekday}_{\text{ISO}}(r) &= ((r - 1) \bmod 7) + 1 & (1 = \text{Mon}, \dots, 7 = \text{Sun})
\end{aligned}
$$

Because SML '97 `Int.div` and `Int.mod` implement Euclidean/floored division
toward $-\infty$ (unlike C's truncation toward $0$), modular weekday and
century-cycle arithmetic remain exact for all negative (BCE) *Rata Die* values
without sign-correction branches.

### 2. Neri-Schneider (2023) Euclidean Affine Functions ($O(1)$ Solar Bijections)

Shifting the civil year to begin on March 1 moves leap day (February 29) to the
end of the computational year (`m' in 0..11`, `0 = Mar .. 11 = Feb`). Over a
400-year Gregorian era of $146{,}097$ days ($z = r + 305$):

- **Forward (`fromYmd`):** Given $(y, m, d)$ with $y' = y - [m \le 2]$,
  $m' = m + (9 \text{ if } m \le 2 \text{ else } -3)$, era $e = \lfloor y' / 400 \rfloor$,
  year-of-era $y_e = y' - 400 e$, day-of-year $d_y = \lfloor (153 m' + 2) / 5 \rfloor + d - 1$:
  $$r = 146{,}097 e + 365 y_e + \lfloor y_e / 4 \rfloor - \lfloor y_e / 100 \rfloor + d_y - 305.$$
- **Inverse (`toYmd`):** Using Neri-Schneider EAF constants (eliminating
  iterative century loops):
  $e = \lfloor z / 146{,}097 \rfloor$, $d_e = z - 146{,}097 e$,
  $c = \lfloor (4 d_e + 3) / 146{,}097 \rfloor$ (century in $0..3$, clamped for
  the 400th leap day), $d_c = d_e - \lfloor 146{,}097 c / 4 \rfloor$,
  $y_c = \lfloor (4 d_c + 3) / 1{,}461 \rfloor$,
  $d_y = d_c - \lfloor 1{,}461 y_c / 4 \rfloor$,
  $m' = \lfloor (5 d_y + 2) / 153 \rfloor$,
  $d = d_y - \lfloor (153 m' + 2) / 5 \rfloor + 1$,
  $m = m' + (3 \text{ if } m' < 10 \text{ else } -9)$,
  $y = 400 e + 100 c + y_c + [m \le 2]$.
- **Julian & Coptic/Ethiopic:** The same EAF structure simplifies to 4-year
  eras of $1{,}461$ days (Julian epoch `RD ~1`, Coptic epoch `RD 103,605` =
  `0284-08-29` Julian, Ethiopic epoch `RD 2,796` = `0008-08-29` Julian).

### 3. Hebrew (Jewish) Lunisolar Calendar (Molad & Four *Dehiyyot*)

Following Dershowitz & Reingold §8:
- A Hebrew year $y$ is leap (13 months: `Adar I` = 30 days, `Adar II` = 29 days)
  iff $(7 y + 1) \bmod 19 < 7$ (7 leap years per 19-year Metonic cycle).
- Total months elapsed before Tishrei 1 of year $y$:
  $M(y) = \lfloor (235 y - 234) / 19 \rfloor$.
- Mean synodic month = $29\text{d } 12\text{h } 793\text{p}$ where
  $1\text{h} = 1{,}080$ *halakim* (`p`), i.e., $765{,}433$ *halakim* per
  lunation. Counting from the *Molad BaHaRaD* epoch (`RD ~1,373,427`), exact
  integer *halakim* yield the unpostponed day $d_0$ and fractional parts $p_0$
  without floating-point error:
  - **Dehiyyah 1 (*Molad Zaqen*):** if $p_0 \ge 19{,}440$ (18:00), postpone +1 day.
  - **Dehiyyah 2 (*Lo ADU Rosh*):** if weekday is Sun, Wed, or Fri, postpone +1 day.
  - **Dehiyyah 3 (*GaTaRaD*):** if common year, Tue, and $p_0 \ge 9{,}924$ (09:204), postpone +2 days (to Thu).
  - **Dehiyyah 4 (*BeTUTeKaPoT*):** if year after a leap year, Mon, and $p_0 \ge 16{,}789$ (15:589), postpone +1 day (to Tue).
- Year length $L(y) = \text{newYear}(y + 1) - \text{newYear}(y) \in \{353, 354, 355, 383, 384, 385\}$
  uniquely fixes `Cheshvan` (`29` vs `30` days) and `Kislev` (`29` vs `30` days).

### 4. Islamic, Persian & Chinese Astronomical Algorithms (Pure IEEE-754 Meeus)

- **Islamic Tabular (IIa / IIc):** Year $y$ is leap (`Dhu al-Hijjah` = 30 days)
  iff $(11 y + 14) \bmod 30 < 11$ (11 leap years per 30-year cycle = `10,631`
  days). Type IIa Civil epoch is `RD 227,015` (`622-07-16` Julian); Type IIc
  Astronomical epoch is `RD 227,014` (`622-07-15` Julian).
- **Islamic Umm al-Qura:** Bundles the compact official Umm al-Qura 12-bit
  month-length bitmask table (1,200 bytes covering `1300..1600 AH`, ~`1882..2173
  CE`, matching ICU 74 `islamic-umalqura` day-for-day), seamlessly falling back
  to the pure-SML Meeus sunset-conjunction criterion at Mecca
  ($21.4225^\circ\text{N}, 39.8262^\circ\text{E}$) outside the tabulated span.
- **Pure-SML Meeus Solar Longitude & Lunar Conjunction (`lib/calendar/cal_astro.sml`):**
  Computes Terrestrial Time `JDE` via polynomial $\Delta T$ (Espenak & Meeus
  2006), apparent solar ecliptic longitude $\lambda_\odot(\text{JDE})$ to
  $< 0.01^\circ$ (Meeus Ch. 25, VSOP87-truncated series + nutation/aberration),
  and true new-moon conjunctions (*Shuo*) to $< 1\text{ minute}$ (Meeus Ch. 49
  periodic lunar/solar terms refined by Newton-Raphson on
  $\lambda_\text{moon} - \lambda_\odot \equiv 0 \pmod{360^\circ}$).
  - **Astronomical Persian (`PersianAstro`):** `Nowruz` (`1 Farvardin`) is the
    first day whose true solar noon at the official Iranian reference meridian
    (`52.5 deg E`, `UTC+03:30`) occurs on or after the spring equinox
    ($\lambda_\odot = 0^\circ$).
  - **Chinese Lunisolar (`Chinese`):** Anchored at China Standard Time
    (`UTC+8`) between consecutive *Dongzhi* (winter solstice, $\lambda_\odot =
    270^\circ$) lunations (a *Sui*). If a *Sui* contains 13 new moons, the
    first lunation containing no major solar term (*Zhongqi*, multiples of
    $30^\circ$) is designated the leap month (`isLeapMonth = true`).

### 5. RFC 8536 `TZif` Binary Layout & POSIX TZ Footer Evaluation

`TimeZone.fromTzifBytes` parses strictly with bounds checks:
1. Verify 4-byte magic `"TZif"` and version byte (`0x00`, `"2"`, or `"3"`).
2. If version `"2"` or `"3"`, skip the 32-bit v1 block using exact computed byte
   length and parse the second 44-byte header + 64-bit transition timestamps
   (`tzh_timecnt`), 1-byte type indices, `ttinfo` 6-byte structs
   (`utoff : int32 BE`, `isdst : u8`, `desigidx : u8`), abbreviation string
   pool, and optional leap-second pairs.
3. Extract the trailing newline-delimited POSIX.1-2017 `TZ` footer string
   (`std offset [dst [offset], start[/time], end[/time]]`) supporting `Jn`
   (1..365 ignoring Feb 29), `n` (0..365 counting Feb 29), and `Mm.w.d`
   (week $w \in 1..5$ of month $m$, weekday $d \in 0..6$) with extended
   RFC 8536 v3 transition hours in `[-167..167]`.
4. Instant lookup uses binary search in $O(\log T)$ over transitions, falling
   back to the POSIX footer rule for timestamps after the final transition.
   Local wall-clock lookup (`lookupLocal`) inspects bracketing transitions to
   classify every `(zone, DateTime.plain)` cleanly as `Unique`,
   `AmbiguousFold {earlier, later}`, or `SkippedGap {before, after, gapSeconds}`
   and resolves via the caller's `disambiguation` mode.

### 6. Compiled `BusinessCalendar` Bitmap & Prefix-Sum Popcount Rank Index

For a compiled window `[baseRd, baseRd + totalDays)` covering `totalDays` days:
- Store `bits : Word64Vector.vector` of length $W = \lceil \text{totalDays} / 64 \rceil$
  where bit `i mod 64` of word `i div 64` is `1` iff `baseRd + i` is a
  business day.
- Store `prefix : int vector` of length $W + 1$ with `prefix[0] = 0` and
  `prefix[k + 1] = prefix[k] + popcount64(bits[k])`.
- **`rank(rd)`** (number of business days in `[baseRd, rd)`):
  `prefix[w] + popcount64(bits[w] & ((1 << b) - 1))` in **$O(1)$** (where
  `w = (rd - baseRd) div 64`, `b = (rd - baseRd) mod 64`).
- **`businessDaysBetween(d1, d2)`**: `rank(d2) - rank(d1)` in **$O(1)$**!
- **`addBusinessDays(d, n)`**: Compute target rank $t = \text{rank}(d) + n$
  (adjusted for direction if $d$ is non-business), binary-search `prefix` in
  $O(\log W)$ to locate word $w$ with `prefix[w] <= t < prefix[w+1]`, and
  select the $(t - \text{prefix}[w])$-th set bit in `bits[w]` in $O(1)$!

### 7. Exact ISDA / ICMA Day-Count Fractions

All day-count conventions compute an exact reduced fraction
`{num : IntInf.int, den : IntInf.int}` (and `yearFraction` converts to `real`):
- `Act360`: $(d_2 - d_1) / 360$.
- `Act365Fixed`: $(d_2 - d_1) / 365$.
- `ActActIsda`: exact rational sum
  $\frac{\text{days in non-leap years}}{365} + \frac{\text{days in leap years}}{366}$
  (reduced by $\gcd$).
- `ActActIcma {frequency}`: for regular/quasi-coupon period $[r_1, r_2]$ of
  frequency $f \in \{1, 2, 4, 12\}$, $(d_2 - d_1) / (f \cdot (r_2 - r_1))$.
- `Thirty360Us` (Bond Basis / NASD), `ThirtyE360Eurobond` (Eurobond Basis),
  `ThirtyE360Isda`: exact $(360 (y_2 - y_1) + 30 (m_2 - m_1) + (d'_2 - d'_1)) / 360$
  following ISDA 2006 §4.16(f)-(h) end-of-month / end-of-February adjustments.
- `Bus252 cal`: `businessDaysBetween (cal, d1, d2) / 252`.

---

## Complete Public SML '97 Signatures

All 10 signatures of `lib/calendar` (`requires unicode end`, `annotate "demand"`)
plus the demand-loaded `PLOT_CALENDAR` signature in `lib/plot` (and the 2-line
additive `withXTicks` / `withYTicks` extension on `PLOT`) are specified below
token-for-token in pure 7-bit ASCII Standard ML '97.

### 1. `CIVIL_DATE` (`lib/calendar/civil_date_sig.sml`)

```sml
(* Unboxed 63-bit Rata Die proleptic Gregorian civil dates, ISO-8601 week dates,
   astronomical Julian Day Numbers, and calendar-relative period arithmetic.

   Area: Date and time *)
signature CIVIL_DATE =
sig
  (* Calendar-agnostic civil day represented as an unboxed 63-bit Rata Die
     integer (`RD 1 = 0001-01-01` proleptic Gregorian; `RD 719163 = 1970-01-01`). *)
  eqtype t

  (* Raised on invalid dates, range overflow, or strict month-roll rejection. *)
  exception CalendarError of string

  (* ISO-8601 days of the week (`Mon = 1 .. Sun = 7`). *)
  datatype weekday = Mon | Tue | Wed | Thu | Fri | Sat | Sun

  (* Policy governing end-of-month overflow when adding years or months. *)
  datatype roll_month_mode =
      ConstrainEndOfMonth (* Clamp day to last valid day of target month (`Jan 31 + 1M -> Feb 28/29`). *)
    | OverflowMonth       (* Carry excess days into following month (`Jan 31 + 1M -> Mar 3/2`). *)
    | PreserveEndOfMonth  (* If source date is last day of its month, snap result to last day of target month. *)
    | RejectInvalidDay    (* Raise `CalendarError` if target month lacks the source day. *)

  (* Proleptic Gregorian year-month-day triple (`month` in `1..12`, `day` in `1..31`,
     astronomical year numbering where `0 = 1 BCE`). *)
  type ymd = {year : int, month : int, day : int}

  (* ISO-8601 week date (`week` in `1..53`). *)
  type iso_week = {weekYear : int, week : int, weekday : weekday}

  (* Calendar-relative signed period vector (ISO 8601 `P_Y_M_W_D`). *)
  type period = {years : int, months : int, weeks : int, days : int}

  val unixEpoch : t
  val rataDieEpoch : t
  val minDate : t
  val maxDate : t

  val fromRataDie : int -> t
  val toRataDie : t -> int
  val fromUnixDays : int -> t
  val toUnixDays : t -> int
  val fromJdn : int -> t
  val toJdn : t -> int
  val fromMjd : int -> t
  val toMjd : t -> int

  val fromYmd : ymd -> t
  val fromYmdOpt : ymd -> t option
  val toYmd : t -> ymd
  val fromOrdinal : {year : int, dayOfYear : int} -> t
  val toOrdinal : t -> {year : int, dayOfYear : int}
  val fromIsoWeek : iso_week -> t
  val toIsoWeek : t -> iso_week

  val isLeapYear : int -> bool
  val daysInMonth : int * int -> int
  val daysInYear : int -> int
  val isoWeeksInYear : int -> int
  val weekday : t -> weekday
  val weekdayToIso : weekday -> int
  val weekdayFromIso : int -> weekday
  val quarter : t -> int
  val isEndOfMonth : t -> bool
  val startOfMonth : t -> t
  val endOfMonth : t -> t
  val startOfQuarter : t -> t
  val endOfQuarter : t -> t
  val startOfYear : t -> t
  val endOfYear : t -> t
  val nextWeekday : t * weekday -> t
  val prevWeekday : t * weekday -> t
  val onOrAfterWeekday : t * weekday -> t
  val onOrBeforeWeekday : t * weekday -> t
  val nthWeekdayOfMonth : {year : int, month : int, weekday : weekday, nth : int} -> t

  val addDays : t * int -> t
  val diffDays : t * t -> int
  val zeroPeriod : period
  val negatePeriod : period -> period
  val addPeriod : roll_month_mode -> t * period -> t
  val diffPeriod : t * t -> period

  val compare : t * t -> order
  val min : t * t -> t
  val max : t * t -> t

  val fromBasisDate : Date.date -> t
  val toBasisDateUtc : t -> Date.date
end
```

### 2. `TIME_OF_DAY` (`lib/calendar/time_of_day_sig.sml`)

```sml
(* Unboxed 63-bit nanosecond-resolution civil wall-clock time of day in
   `[00:00:00.000000000 .. 23:59:59.999999999]`.

   Area: Date and time *)
signature TIME_OF_DAY =
sig
  (* Civil time of day stored as an unboxed 63-bit nanosecond count since midnight. *)
  eqtype t

  (* Sub-day unit granularity for truncation and rounding. *)
  datatype unit_grain =
      Hour | Minute | Second | Millisecond | Microsecond | Nanosecond

  (* Rounding tie-breaking strategy. *)
  datatype rounding_mode =
      Trunc | Floor | Ceil | HalfEven | HalfExpand

  (* Decomposed civil time fields (`hour` in `0..23`, `minute` in `0..59`,
     `second` in `0..59`, `nanosecond` in `0..999999999`). *)
  type hms_nano = {hour : int, minute : int, second : int, nanosecond : int}

  val nanosPerSecond : int
  val nanosPerMinute : int
  val nanosPerHour : int
  val nanosPerDay : int

  val midnight : t
  val noon : t
  val maxTime : t

  val fromNanos : int -> t
  val fromNanosOpt : int -> t option
  val toNanos : t -> int
  val fromSeconds : int -> t
  val fromHms : {hour : int, minute : int, second : int} -> t
  val fromHmsNano : hms_nano -> t
  val fromHmsNanoOpt : hms_nano -> t option
  val toHmsNano : t -> hms_nano

  val hour : t -> int
  val minute : t -> int
  val second : t -> int
  val millisecond : t -> int
  val microsecond : t -> int
  val nanosecond : t -> int

  val addNanosWrap : t * IntInf.int -> {time : t, dayCarry : int}
  val diffNanos : t * t -> int
  val truncate : unit_grain -> t -> t
  val round : unit_grain * rounding_mode -> t -> {time : t, dayCarry : int}

  val compare : t * t -> order
  val min : t * t -> t
  val max : t * t -> t
end
```

### 3. `DATE_TIME` (`lib/calendar/date_time_sig.sml`)

```sml
(* Exact civil durations, unzoned plain date-times, unambiguous UTC instants,
   astronomical Julian Dates, and the embedded IERS leap-second TAI bridge.

   Area: Date and time *)
signature DATE_TIME =
sig
  (* Exact signed civil duration normalized to `{days, nanos}` with
     `0 <= nanos < 86400000000000`. *)
  eqtype duration

  (* Unzoned civil wall-clock date and time (`{date, time}`) with O(1)
     zero-division conversion to and from `CivilDate.t` and `TimeOfDay.t`. *)
  eqtype plain

  (* Unambiguous UTC proleptic timeline instant with 1 ns resolution across
     +/- 10^9 years. *)
  eqtype instant

  (* Leap-second handling policy used by RFC 3339 / ISO 8601 / RFC 9557 parsers. *)
  datatype leap_second_mode =
      ClampTo59_999999999
    | RollToNextSecond
    | ValidateIersTable
    | RejectLeapSecond

  (* Immutable IERS UTC-to-TAI leap-second table. *)
  type leap_table

  (* Single IERS leap-second entry effective at 00:00:00 UTC on `effectiveDate`. *)
  type leap_entry = {
    effectiveDate : CivilDate.t,
    taiMinusUtcSec : int
  }

  (* ---- Duration ---- *)
  val zeroDuration : duration
  val durationFromDaysNanos : int * int -> duration
  val durationFromSeconds : IntInf.int -> duration
  val durationFromMillis : IntInf.int -> duration
  val durationFromMicros : IntInf.int -> duration
  val durationFromNanos : IntInf.int -> duration
  val durationToDaysNanos : duration -> int * int
  val durationToTotalNanos : duration -> IntInf.int
  val durationToSecondsReal : duration -> real
  val durationAdd : duration * duration -> duration
  val durationSub : duration * duration -> duration
  val durationNeg : duration -> duration
  val durationAbs : duration -> duration
  val durationScale : duration * int -> duration
  val compareDuration : duration * duration -> order
  val durationFromBasisTime : Time.time -> duration
  val durationToBasisTime : duration -> Time.time

  (* ---- PlainDateTime (unzoned civil wall clock) ---- *)
  val makePlain : CivilDate.t * TimeOfDay.t -> plain
  val plainDate : plain -> CivilDate.t
  val plainTime : plain -> TimeOfDay.t
  val plainAddDuration : plain * duration -> plain
  val plainDiff : plain * plain -> duration
  val plainAddPeriod : CivilDate.roll_month_mode -> plain * CivilDate.period -> plain
  val comparePlain : plain * plain -> order

  (* ---- Instant (unambiguous UTC timeline) ---- *)
  val unixEpochInstant : instant
  val now : unit -> instant
  val instantFromUtcPlain : plain -> instant
  val instantToUtcPlain : instant -> plain
  val instantFromOffsetPlain : plain * int -> instant
  val instantToOffsetPlain : instant * int -> plain
  val instantFromEpochSeconds : IntInf.int * int -> instant
  val instantToEpochSeconds : instant -> IntInf.int * int
  val instantFromEpochMillis : IntInf.int -> instant
  val instantToEpochMillis : instant -> IntInf.int
  val instantFromEpochNanos : IntInf.int -> instant
  val instantToEpochNanos : instant -> IntInf.int
  val instantToJulianDate : instant -> real
  val instantFromJulianDate : real -> instant
  val instantToModifiedJulianDate : instant -> real
  val instantFromModifiedJulianDate : real -> instant
  val instantAdd : instant * duration -> instant
  val instantDiff : instant * instant -> duration
  val compareInstant : instant * instant -> order
  val instantFromBasisTime : Time.time -> instant
  val instantToBasisTime : instant -> Time.time

  (* ---- IERS Leap-Second Table & Future Physical-Time TAI Bridge ---- *)
  val defaultIersLeapTable : leap_table
  val parseLeapSecondsList : string -> leap_table
  val leapEntries : leap_table -> leap_entry list
  val isLeapSecondUtc : leap_table * CivilDate.t -> bool
  val taiMinusUtcSeconds : leap_table * instant -> int
  val elapsedSiNanos : leap_table -> instant * instant -> IntInf.int
end
```

### 4. `TIME_ZONE` (`lib/calendar/time_zone_sig.sml`)

```sml
(* Pure-SML IANA RFC 8536 TZif (v1/v2/v3) and POSIX.1-2017 TZ rule engine with
   TC39 Temporal DST disambiguation and ZonedDateTime arithmetic.

   Area: Date and time *)
signature TIME_ZONE =
sig
  (* Immutable compiled time zone (UTC, fixed east-of-UTC offset, POSIX rule,
     or RFC 8536 TZif transition table). *)
  type t

  (* Raised on malformed TZif payloads, invalid POSIX TZ rules, missing zone
     files, or rejected ambiguous/skipped wall-clock times. *)
  exception TimeZoneError of string

  (* Policy for resolving skipped DST spring-forward gaps and ambiguous
     fall-back folds (matching TC39 Temporal). *)
  datatype disambiguation =
      DisambiguateCompatible (* Earlier offset for fold, later (shifted forward) for gap. *)
    | DisambiguateEarlier    (* Earlier offset for both fold and gap. *)
    | DisambiguateLater      (* Later offset for both fold and gap. *)
    | DisambiguateReject     (* Raise `TimeZoneError` on any gap or fold. *)

  (* Policy when parsing a timestamp whose explicit offset disagrees with its
     named IANA time zone (RFC 9557). *)
  datatype offset_conflict =
      OffsetReject
    | OffsetUseInstant
    | OffsetPreferWall
    | OffsetClip

  (* Offset metadata in effect at a particular instant. *)
  type offset_info = {
    offsetSec : int, (* East of UTC in seconds (`+3600 = UTC+01:00`). *)
    abbr : string,
    isDst : bool
  }

  (* Single UTC offset transition. *)
  type transition = {
    at : DateTime.instant,
    beforeInfo : offset_info,
    afterInfo : offset_info
  }

  (* Result of mapping a civil wall-clock `DateTime.plain` into a zone. *)
  datatype local_lookup =
      Unique of {instant : DateTime.instant, info : offset_info}
    | AmbiguousFold of {
        earlier : DateTime.instant, earlierInfo : offset_info,
        later : DateTime.instant, laterInfo : offset_info
      }
    | SkippedGap of {
        beforeInfo : offset_info,
        afterInfo : offset_info,
        gapSeconds : int,
        transitionAt : DateTime.instant
      }

  (* Timezone-aware date-time binding an unambiguous instant to a zone. *)
  type zoned = {
    instant : DateTime.instant,
    zone : t,
    localPlain : DateTime.plain,
    info : offset_info
  }

  (* Bounded LRU cache for host `/usr/share/zoneinfo` TZif lookups. *)
  type tz_cache

  val utc : t
  val fixedOffset : int -> t
  val name : t -> string
  val fromTzifBytes : string * Word8Vector.vector -> t
  val fromPosixTz : string * string -> t

  val createCache : {zoneinfoDir : string, maxEntries : int} -> tz_cache
  val defaultCache : unit -> tz_cache
  val load : tz_cache * string -> t
  val availableZones : tz_cache -> string list

  val offsetAt : t * DateTime.instant -> offset_info
  val nextTransition : t * DateTime.instant -> transition option
  val prevTransition : t * DateTime.instant -> transition option
  val lookupLocal : t * DateTime.plain -> local_lookup

  val fromInstant : t * DateTime.instant -> zoned
  val resolveLocal : disambiguation -> t * DateTime.plain -> zoned
  val resolveWithOffset : offset_conflict * disambiguation -> t * DateTime.plain * int -> zoned

  val zonedAddDuration : zoned * DateTime.duration -> zoned
  val zonedAddPeriod : CivilDate.roll_month_mode * disambiguation -> zoned * CivilDate.period -> zoned
  val withZoneSameInstant : zoned * t -> zoned
  val withZoneSameLocal : disambiguation -> zoned * t -> zoned
  val compareZonedInstant : zoned * zoned -> order
end
```

### 5. `DATE_RANGE` (`lib/calendar/date_range_sig.sml`)

```sml
(* Discrete civil date ranges, canonical coalesced range sets, continuous
   half-open date-time intervals, and Allen's 13 Interval Algebra relations.

   Area: Date and time *)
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

  (* All 13 mutually exclusive relations of J. F. Allen (1983) between two
     non-empty ranges/intervals `a` and `b`. *)
  datatype allen_relation =
      Before | Meets | Overlaps | FinishedBy | Contains | Starts | Equals
    | StartedBy | During | Finishes | OverlappedBy | MetBy | After

  (* ---- Discrete DateRange.t ---- *)
  val empty : t
  val singleton : CivilDate.t -> t
  val closed : CivilDate.t * CivilDate.t -> t     (* `[first .. last]`; empty if `first > last` *)
  val halfOpen : CivilDate.t * CivilDate.t -> t   (* `[start, stop)`; empty if `start >= stop` *)
  val isEmpty : t -> bool
  val bounds : t -> {first : CivilDate.t, last : CivilDate.t} option
  val dayCount : t -> int
  val contains : t * CivilDate.t -> bool
  val overlaps : t * t -> bool
  val adjacent : t * t -> bool
  val isSubrange : t * t -> bool
  val intersect : t * t -> t
  val hull : t * t -> t
  val clamp : t * CivilDate.t -> CivilDate.t option
  val allen : t * t -> allen_relation option
  val splitEveryDays : {range : t, stepDays : int, maxChunks : int} -> t list
  val foldDays : (CivilDate.t * 'a -> 'a) -> 'a -> t -> 'a
  val toList : {range : t, maxDays : int} -> CivilDate.t list
  val compare : t * t -> order

  (* ---- Canonical Coalesced DateRange.set ---- *)
  val emptySet : set
  val setFromList : t list -> set
  val setRanges : set -> t vector
  val setIsEmpty : set -> bool
  val setTotalDays : set -> IntInf.int
  val setMember : set * CivilDate.t -> bool            (* O(log n) binary search *)
  val setUnion : set * set -> set                      (* O(n + m) *)
  val setIntersect : set * set -> set                  (* O(n + m) *)
  val setDifference : set * set -> set                 (* O(n + m) *)
  val setComplementWithin : {universe : t, exclude : set} -> set
  val setGaps : set -> t list

  (* ---- Continuous Half-Open Intervals ---- *)
  val makePlainInterval : DateTime.plain * DateTime.plain -> plain_interval
  val plainIntervalBounds : plain_interval -> {start : DateTime.plain, stop : DateTime.plain} option
  val plainIntervalContains : plain_interval * DateTime.plain -> bool
  val plainIntervalDuration : plain_interval -> DateTime.duration
  val plainIntervalIntersect : plain_interval * plain_interval -> plain_interval
  val plainIntervalAllen : plain_interval * plain_interval -> allen_relation option

  val makeInstantInterval : DateTime.instant * DateTime.instant -> instant_interval
  val instantIntervalBounds : instant_interval -> {start : DateTime.instant, stop : DateTime.instant} option
  val instantIntervalContains : instant_interval * DateTime.instant -> bool
  val instantIntervalDuration : instant_interval -> DateTime.duration
  val instantIntervalIntersect : instant_interval * instant_interval -> instant_interval
  val instantIntervalAllen : instant_interval * instant_interval -> allen_relation option
end
```

### 6. `CALENDAR_SYSTEM` (`lib/calendar/calendar_system_sig.sml`)

```sml
(* Twelve human and astronomical calendar systems with lossless Rata Die
   interchange and chronologically ordered temporal buckets for pivot tables.

   Area: Date and time *)
signature CALENDAR_SYSTEM =
sig
  (* Corporate fiscal year and retail 4-4-5 accounting calendar rules. *)
  datatype fiscal_kind =
      FiscalMonthly of {startMonth : int, labelByEndYear : bool}
    | FiscalRetail445 of {
        pattern : int * int * int, (* e.g. `(4, 4, 5)`, `(4, 5, 4)`, `(5, 4, 4)` *)
        endMonth : int,            (* Gregorian month containing fiscal year-end, e.g. `1` for Jan *)
        lastWeekday : CivilDate.weekday
      }

  (* Supported human, civil, historical, fiscal, and astronomical calendar systems. *)
  datatype system =
      Gregorian
    | Julian
    | JulianGregorian of CivilDate.t (* First proleptic Gregorian date on/after reform cutover *)
    | IsoWeek
    | Fiscal of fiscal_kind
    | Hebrew
    | IslamicTabularCivil            (* Type IIa Friday epoch `622-07-16` Julian *)
    | IslamicTabularAstro            (* Type IIc Thursday epoch `622-07-15` Julian *)
    | IslamicUmmAlQura               (* Saudi official astronomical Hijri *)
    | PersianAstro                   (* Official Tehran vernal-equinox Solar Hijri *)
    | PersianArithmetic              (* 33-year / 2820-year arithmetic Solar Hijri *)
    | Chinese                        (* Pure-SML Meeus UTC+8 lunisolar *)
    | Coptic
    | Ethiopic
    | IndianCivil                    (* 1957 Saka national calendar *)
    | Japanese                       (* Imperial Gengo eras: Meiji..Reiwa *)

  (* Temporal aggregation grain for pivot tables and time-series bucketing. *)
  datatype grain =
      GrainEra
    | GrainYear
    | GrainHalfYear
    | GrainQuarter
    | GrainMonth
    | GrainWeek
    | GrainDay

  (* Typed date in a specific calendar system.
     For `Gregorian`/`Julian`: `era = 0` is BCE (`year >= 1`), `era = 1` is CE.
     For `Japanese`: `era = 1..5` (`Meiji..Reiwa`), `era = 0` pre-Meiji Gregorian.
     For `Hebrew`: `month` in `1..12` (1=Nisan .. 7=Tishrei .. 12=Adar/AdarI, 13=AdarII with `isLeapMonth = true`).
     For `Chinese`: `era` = 60-year sexagenary cycle (`1` = 2637 BCE), `year` in `1..60`,
     `month` in `1..12`, `isLeapMonth` distinguishes intercalary months. *)
  type cal_date = {
    system : system,
    era : int,
    year : int,
    month : int,
    isLeapMonth : bool,
    day : int
  }

  (* Japanese imperial era descriptor. *)
  datatype japanese_era = PreMeiji | Meiji | Taisho | Showa | Heisei | Reiwa

  (* Chinese sexagenary stem (`1..10`) and branch (`1..12`, zodiac animal). *)
  type chinese_stem_branch = {
    cycle : int,
    yearInCycle : int,
    stem : int,
    branch : int
  }

  (* Chronologically ordered abstract temporal bucket key for pivot tables. *)
  eqtype bucket

  (* Decomposed fields of a `bucket` for display or custom formatting. *)
  type bucket_parts = {
    system : system,
    grain : grain,
    era : int,
    year : int,
    index : int,  (* 1-based half/quarter/month/week/day index within `year`, or 0 for `GrainEra`/`GrainYear` *)
    isLeap : bool (* true for intercalary leap month/week buckets *)
  }

  val systemId : system -> string
  val systemFromId : string -> system option

  val fromCivilDate : system -> CivilDate.t -> cal_date
  val toCivilDate : cal_date -> CivilDate.t
  val toCivilDateOpt : cal_date -> CivilDate.t option
  val isValidCalDate : cal_date -> bool

  val isLeapYear : system * int * int -> bool (* `(system, era, year)` *)
  val monthsInYear : system * int * int -> int
  val daysInMonth : system * int * int * int * bool -> int (* `(system, era, year, month, isLeapMonth)` *)

  val japaneseEraOf : CivilDate.t -> japanese_era * int
  val chineseStemBranchOf : CivilDate.t -> chinese_stem_branch

  (* ---- Chronological Pivot-Table Buckets ---- *)
  val bucketOf : system * grain -> CivilDate.t -> bucket
  val compareBucket : bucket * bucket -> order
  val bucketRange : bucket -> DateRange.t
  val stepBucket : bucket * int -> bucket
  val bucketParts : bucket -> bucket_parts
  val bucketsInRange : {system : system, grain : grain, range : DateRange.t, maxBuckets : int} -> bucket list
end
```

### 7. `BUSINESS_CALENDAR` (`lib/calendar/business_calendar_sig.sml`)

```sml
(* Bitset-compiled business-day calendars with O(1) lookup, O(1) popcount
   business-day counts, O(log W) business-day addition, joint FX calendars,
   ISDA roll conventions, tenors, coupon schedules, and exact day-count fractions.

   Area: Date and time *)
signature BUSINESS_CALENDAR =
sig
  (* Immutable compiled business-day calendar backed by a compact 1-bit/day
     bitmap and prefix-sum popcount rank table with exact out-of-window rule fallback. *)
  type t

  (* Observed-holiday shift policy when a fixed holiday lands on a weekend. *)
  datatype observed_rule =
      Unobserved
    | NearestWeekday   (* US Federal: Sat -> Fri, Sun -> Mon *)
    | NextMonday       (* UK/Commonwealth: Sat/Sun -> Mon; consecutive Sat+Sun cascade to Mon+Tue *)
    | NextBusinessDay  (* Advance to first following non-weekend non-holiday day *)

  (* Christian Easter computational basis. *)
  datatype easter_kind = WesternGregorian | EasternOrthodox

  (* Declarative recurring or incidental holiday/working-day rule. *)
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

  (* Historical weekend regime effective from `fromDate` (inclusive). *)
  type weekend_regime = {
    fromDate : CivilDate.t option,
    weekends : CivilDate.weekday list
  }

  (* Compilation specification with explicit bitmap window cap. *)
  type spec = {
    name : string,
    compiledYears : int * int, (* e.g. `(1900, 2200)`; capped by `maxCompiledYears` *)
    weekends : CivilDate.weekday list,
    weekendRegimes : weekend_regime list,
    rules : holiday_rule list
  }

  (* ISDA 2006/2021 business-day adjustment roll conventions. *)
  datatype roll_convention =
      Unadjusted
    | Following
    | ModifiedFollowing
    | Preceding
    | ModifiedPreceding
    | EndOfMonthModifiedFollowing

  (* Financial tenor descriptors for `lib/finance`. *)
  datatype tenor =
      Spot of int
    | TenorDays of int
    | TenorWeeks of int
    | TenorMonths of int
    | TenorYears of int
    | ImmQuarterly of int (* `n`-th IMM 3rd Wednesday of Mar/Jun/Sep/Dec *)

  (* Coupon schedule stub placement policy. *)
  datatype stub_rule =
      ShortFront | LongFront | ShortBack | LongBack

  (* Bond/swap coupon schedule generator specification. *)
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

  (* ISDA / ICMA day-count fraction conventions. *)
  datatype day_count =
      Act360
    | Act365Fixed
    | ActActIsda
    | ActActIcma of {frequency : int, refStart : CivilDate.t, refEnd : CivilDate.t}
    | Thirty360Us
    | ThirtyE360Eurobond
    | ThirtyE360Isda of {isMaturity : bool}
    | Bus252 of t

  val maxCompiledYears : int (* 1000 years cap to bound bitmap allocation *)

  val compile : spec -> t
  val name : t -> string
  val withExtraHolidays : t * (CivilDate.t * string) list -> t
  val withExtraWorkingDays : t * (CivilDate.t * string) list -> t
  val joinIntersection : string * t * t -> t (* Open only if BOTH calendars are open (FX settlement) *)
  val joinUnion : string * t * t -> t        (* Open if EITHER calendar is open *)

  val easterDate : easter_kind * int -> CivilDate.t
  val isBusinessDay : t * CivilDate.t -> bool               (* O(1) bitmap lookup *)
  val isWeekend : t * CivilDate.t -> bool
  val isHoliday : t * CivilDate.t -> bool
  val holidayNames : t * CivilDate.t -> string list

  val adjust : roll_convention -> t * CivilDate.t -> CivilDate.t
  val nextBusinessDay : t * CivilDate.t -> CivilDate.t      (* strictly after *)
  val prevBusinessDay : t * CivilDate.t -> CivilDate.t      (* strictly before *)
  val addBusinessDays : t * CivilDate.t * int -> CivilDate.t     (* O(log W) rank search *)
  val businessDaysBetween : t * CivilDate.t * CivilDate.t -> int (* O(1) popcount rank diff *)
  val businessDaysInRange : {calendar : t, range : DateRange.t, maxDays : int} -> CivilDate.t list

  val immDate : int * int -> CivilDate.t                    (* `(year, quarter 1..4)` *)
  val nextImmDate : CivilDate.t -> CivilDate.t
  val advanceTenor : t * roll_convention -> CivilDate.t * tenor -> CivilDate.t
  val generateSchedule : schedule_spec -> CivilDate.t list

  val yearFractionRational : day_count -> CivilDate.t * CivilDate.t -> {num : IntInf.int, den : IntInf.int}
  val yearFraction : day_count -> CivilDate.t * CivilDate.t -> real

  (* Curated built-in market holiday calendars. *)
  val isoWeekends : t
  val target2 : t
  val usNyse : t
  val usFederal : t
  val ukLondon : t
  val jpTokyo : t
end
```

### 8. `CALENDAR_RECURRENCE` (`lib/calendar/calendar_recurrence_sig.sml`)

```sml
(* Bounded RFC 5545 RRULE recurrence parser, serializer, and schedule iterator.

   Area: Date and time *)
signature CALENDAR_RECURRENCE =
sig
  datatype freq = Daily | Weekly | Monthly | Yearly

  (* Weekday selector with optional signed nth-occurrence specifier (`NONE` = every,
     `SOME 3` = 3rd, `SOME ~1` = last). *)
  type weekday_nth = {nth : int option, weekday : CivilDate.weekday}

  (* RFC 5545 RRULE value. *)
  type rrule = {
    freq : freq,
    interval : int,
    count : int option,
    until : CivilDate.t option,
    wkst : CivilDate.weekday,
    byMonth : int list,
    byMonthDay : int list, (* positive `1..31` or negative `~31..~1` *)
    byDay : weekday_nth list,
    bySetPos : int list
  }

  (* Complete recurrence schedule anchored at `dtStart` with explicit inclusions
     and exclusions. *)
  type schedule = {
    dtStart : CivilDate.t,
    rrule : rrule,
    rDates : CivilDate.t list,
    exDates : CivilDate.t list
  }

  (* Hard evaluation limits preventing starvation on unsatisfiable filters. *)
  type limits = {
    maxResults : int,
    maxSteps : int
  }

  val defaultLimits : limits
  val defaultRrule : freq -> rrule
  val parseRrule : string -> rrule
  val toRruleString : rrule -> string

  val occurrencesBetween : limits -> schedule * DateRange.t -> CivilDate.t list
  val takeOccurrences : limits -> schedule * int -> CivilDate.t list
  val nextAfter : limits -> schedule * CivilDate.t -> CivilDate.t option
end
```

### 9. `CALENDAR_FORMAT` (`lib/calendar/calendar_format_sig.sml`)

```sml
(* Unified Unicode UTS #35 CLDR / JSR-310 and Unix strftime custom format
   compiler, multi-calendar pretty-printer and parser, and fast-path ISO 8601,
   RFC 3339, and RFC 9557 IXDTF codecs.

   Area: Date and time *)
signature CALENDAR_FORMAT =
sig
  (* Extensible locale table for weekday, month, quarter, era, and AM/PM names. *)
  type locale = {
    tag : string,
    weekdaysWide : string vector,    (* 7 entries: Mon..Sun *)
    weekdaysAbbr : string vector,
    weekdaysNarrow : string vector,
    monthsWide : CalendarSystem.system -> string vector,
    monthsAbbr : CalendarSystem.system -> string vector,
    quartersWide : string vector,    (* 4 entries: Q1..Q4 *)
    quartersAbbr : string vector,
    eraName : CalendarSystem.system * int -> string,
    leapMonthPrefix : string,        (* e.g. `"Leap "` or `"Adar II"` handling *)
    amPm : string * string
  }

  (* Compiled reusable format pattern AST. *)
  type pattern

  (* RFC 9557 IXDTF decoded payload preserving optional calendar annotation. *)
  type rfc9557_value = {
    zoned : TimeZone.zoned,
    calendar : CalendarSystem.system option
  }

  val isoLocale : locale
  val enUsLocale : locale

  val compileCldr : string -> pattern
  val compileStrftime : string -> pattern

  val formatCivilDate : locale * pattern -> CivilDate.t -> string
  val formatCalDate : locale * pattern -> CalendarSystem.cal_date -> string
  val formatBucket : locale * pattern -> CalendarSystem.bucket -> string
  val formatTimeOfDay : locale * pattern -> TimeOfDay.t -> string
  val formatPlainDateTime : locale * pattern -> DateTime.plain -> string
  val formatInstant : locale * pattern -> DateTime.instant -> string
  val formatZoned : locale * pattern -> TimeZone.zoned -> string

  val parseCivilDate : locale * pattern -> string -> CivilDate.t
  val parseTimeOfDay : locale * pattern * DateTime.leap_second_mode -> string -> TimeOfDay.t
  val parsePlainDateTime : locale * pattern * DateTime.leap_second_mode -> string -> DateTime.plain
  val parseZoned : {
    locale : locale,
    pattern : pattern,
    cache : TimeZone.tz_cache,
    leapMode : DateTime.leap_second_mode,
    leapTable : DateTime.leap_table,
    disambiguation : TimeZone.disambiguation
  } -> string -> TimeZone.zoned

  (* ---- Fast-Path Standards Codecs (ISO 8601, RFC 3339, RFC 9557 IXDTF) ---- *)
  val toIsoDate : CivilDate.t -> string
  val fromIsoDate : string -> CivilDate.t
  val toIsoTime : TimeOfDay.t -> string
  val fromIsoTime : DateTime.leap_second_mode -> string -> TimeOfDay.t
  val toIsoPlain : DateTime.plain -> string
  val fromIsoPlain : DateTime.leap_second_mode -> string -> DateTime.plain

  val toRfc3339Utc : DateTime.instant -> string
  val toRfc3339Zoned : TimeZone.zoned -> string
  val fromRfc3339 : {leapMode : DateTime.leap_second_mode, leapTable : DateTime.leap_table} -> string -> DateTime.instant

  val toRfc9557 : {zoned : TimeZone.zoned, calendar : CalendarSystem.system option} -> string
  val fromRfc9557 : {
    cache : TimeZone.tz_cache,
    leapMode : DateTime.leap_second_mode,
    leapTable : DateTime.leap_table,
    offsetConflict : TimeZone.offset_conflict,
    disambiguation : TimeZone.disambiguation
  } -> string -> rfc9557_value

  val durationToIso8601 : DateTime.duration -> string
  val durationFromIso8601 : string -> DateTime.duration
  val periodToIso8601 : CivilDate.period -> string
  val periodFromIso8601 : string -> CivilDate.period
end
```

### 10. `CALENDAR_SERIES` (`lib/calendar/calendar_series_sig.sml`)

```sml
(* Polymorphic pivot-table temporal aggregations, OHLC resampling, rolling
   windows, as-of joins, and multi-scale hierarchical calendar ticks.

   Area: Date and time *)
signature CALENDAR_SERIES =
sig
  (* Observation stamped with a civil date. *)
  type 'a timed = {date : CivilDate.t, value : 'a}

  (* Observation stamped with an exact UTC instant. *)
  type 'a instant_obs = {instant : DateTime.instant, value : 'a}

  (* Aggregated OHLCV financial bar for one temporal bucket. *)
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

  (* Axis tick emitted for plotting libraries (structurally compatible with
     `PlotScale.tick`). *)
  type axis_tick = {
    value : real,
    label : string,
    major : bool
  }

  (* ---- Pivot-Table Grouping & Gap Filling ---- *)
  val groupByBucket : {
    system : CalendarSystem.system,
    grain : CalendarSystem.grain
  } -> 'a timed vector -> (CalendarSystem.bucket * 'a timed vector) vector

  val aggregateByBucket : {
    system : CalendarSystem.system,
    grain : CalendarSystem.grain,
    reduce : 'a timed vector -> 'b
  } -> 'a timed vector -> (CalendarSystem.bucket * 'b) vector

  val fillMissingBuckets : {
    default : CalendarSystem.bucket -> 'b,
    maxBuckets : int
  } -> (CalendarSystem.bucket * 'b) vector -> (CalendarSystem.bucket * 'b) vector

  (* ---- Financial Resampling, Rolling Windows & As-Of Joins ---- *)
  val ohlcByBucket : {
    system : CalendarSystem.system,
    grain : CalendarSystem.grain,
    price : 'a -> real,
    volume : 'a -> real
  } -> 'a timed vector -> ohlc vector

  val rollingWindowDays : {
    windowDays : int,
    reduce : 'a timed vector -> 'b
  } -> 'a timed vector -> 'b timed vector

  val rollingWindowCount : {
    windowSize : int,
    reduce : 'a timed vector -> 'b
  } -> 'a timed vector -> 'b timed vector

  val asOfJoin : {
    maxStaleDays : int option
  } -> 'a timed vector * 'b timed vector -> {date : CivilDate.t, left : 'a, right : 'b option} vector

  (* ---- Multi-Scale Hierarchical Calendar Ticks ---- *)
  val autoDateTicks : {
    system : CalendarSystem.system,
    locale : CalendarFormat.locale,
    first : CivilDate.t,
    last : CivilDate.t,
    targetCount : int
  } -> axis_tick list

  val autoInstantTicks : {
    zone : TimeZone.t,
    locale : CalendarFormat.locale,
    start : DateTime.instant,
    stop : DateTime.instant,
    targetCount : int
  } -> axis_tick list

  val autoBusinessDayTicks : {
    calendar : BusinessCalendar.t,
    locale : CalendarFormat.locale,
    first : CivilDate.t,
    last : CivilDate.t,
    targetCount : int
  } -> axis_tick list
end
```

### 11. `PLOT_CALENDAR` (`lib/plot/plot_calendar_sig.sml`, Demand-Loaded in `lib/plot`)

Along with two backward-compatible additive modifiers on `PLOT`
([plot_sig.sml](../../../lib/plot/plot_sig.sml)):

```sml
  (* Additive extensions in `signature PLOT` (non-breaking): *)
  val withXTicks : PlotScale.tick list option -> plot2d -> plot2d
  val withYTicks : PlotScale.tick list option -> plot2d -> plot2d
```

`PlotCalendar` composes directly with `Plot.layer2d`, `Plot.plot2d`,
`Plot.grid`, `Plot.compile`, `Plot.toDraw`, and `Plot.toImage`:

```sml
(* Demand-loaded economic and financial time-series plotting bridge over
   `lib/calendar` and `lib/plot`: multi-scale hierarchical calendar axes,
   business-day gap-compressed axes, step-hold policy-rate curves, OHLC
   candlesticks, and NBER-style recession/event shading bands.

   Area: Graphics *)
signature PLOT_CALENDAR =
sig
  (* Calendar x-axis coordinate mapping between `CivilDate.t` and plot X `real`. *)
  type date_axis

  (* Instant x-axis coordinate mapping between `DateTime.instant` and plot X `real`. *)
  type instant_axis

  (* Business-day compressed x-axis collapsing weekends and holidays into
     uniform contiguous integer slots (`businessDaysBetween(origin, d)`). *)
  type business_day_axis

  (* OHLC bar rendered by `candlestick2d` and `ohlcBars2d`. *)
  type ohlc_bar = {
    date : CivilDate.t,
    openVal : real,
    highVal : real,
    lowVal : real,
    closeVal : real
  }

  val dateAxis : {
    system : CalendarSystem.system,
    locale : CalendarFormat.locale,
    first : CivilDate.t,
    last : CivilDate.t,
    targetTicks : int
  } -> date_axis

  val instantAxis : {
    zone : TimeZone.t,
    locale : CalendarFormat.locale,
    start : DateTime.instant,
    stop : DateTime.instant,
    targetTicks : int
  } -> instant_axis

  val businessDayAxis : {
    calendar : BusinessCalendar.t,
    locale : CalendarFormat.locale,
    first : CivilDate.t,
    last : CivilDate.t,
    targetTicks : int
  } -> business_day_axis

  val dateToX : date_axis -> CivilDate.t -> real
  val xToDate : date_axis -> real -> CivilDate.t
  val instantToX : instant_axis -> DateTime.instant -> real
  val xToInstant : instant_axis -> real -> DateTime.instant
  val businessDateToX : business_day_axis -> CivilDate.t -> real
  val xToBusinessDate : business_day_axis -> real -> CivilDate.t

  val timeSeries2d : date_axis -> real CalendarSeries.timed vector -> Plot.layer2d
  val instantSeries2d : instant_axis -> real CalendarSeries.instant_obs vector -> Plot.layer2d
  val businessSeries2d : business_day_axis -> real CalendarSeries.timed vector -> Plot.layer2d
  val stepHold2d : date_axis -> real CalendarSeries.timed vector -> Plot.layer2d
  val candlestick2d : {
    axis : business_day_axis,
    upColor : Color.t,
    downColor : Color.t,
    bodyWidthRatio : real
  } -> ohlc_bar vector -> Plot.layer2d list
  val ohlcBars2d : {
    axis : business_day_axis,
    upColor : Color.t,
    downColor : Color.t
  } -> ohlc_bar vector -> Plot.layer2d list
  val eventBands2d : {
    axis : date_axis,
    yRange : real * real,
    color : Color.t,
    opacity : real
  } -> DateRange.t list -> Plot.layer2d list
  val verticalEvents2d : {
    axis : date_axis,
    color : Color.t,
    dash : real list
  } -> (CivilDate.t * string) list -> Plot.layer2d list

  val applyDateXAxis : date_axis -> Plot.plot2d -> Plot.plot2d
  val applyInstantXAxis : instant_axis -> Plot.plot2d -> Plot.plot2d
  val applyBusinessDayXAxis : business_day_axis -> Plot.plot2d -> Plot.plot2d
end
```

---

## Security, Resource Bounds & DoS Hardening

Every externally supplied input (`TZif` files, POSIX TZ strings, RFC 5545
`RRULE`s, CLDR/`strftime` patterns, RFC 3339/9557 timestamps, calendar
compilation specs, and gap-filling bucket ranges) is validated pre-allocation.
Milestone `M13` proves all **six adversarial bomb classes** are cleanly
rejected or bounded under a strict **16 MiB fixed heap**
(`bin/runevm --heap-size 16777216 --heap-limit 16777216` via
`tests/runner/calendar-bomb-bound.sml` -> `calendar/@bomb-bound`):

1. **Malformed `TZif` & POSIX TZ bombs:** Truncated headers, billion-transition
   `tzh_timecnt` claims, out-of-bounds `ttinfo` / abbreviation offsets,
   unsorted transitions, and cyclic/unterminated POSIX TZ footers rejected
   pre-allocation with `TimeZone.TimeZoneError`.
2. **Extreme year / overflow bombs:** `Int.minInt` / `Int.maxInt` years,
   massive `addPeriod` multipliers, and extreme `yearFractionRational` spans
   either produce exact bounded results or raise `CivilDate.CalendarError`
   without unhandled `Overflow`.
3. **Pathological RFC 5545 `RRULE` starvation & expansion bombs:** Unsatisfiable
   filters (`FREQ=DAILY;BYMONTH=2;BYMONTHDAY=31`) and huge `COUNT=100000000`
   terminate cleanly at `limits.maxSteps` / `limits.maxResults`.
4. **Format & timestamp parser bombs:** Unterminated `'...'` quotes, 100,000-token
   patterns, billion-digit fractional seconds, invalid `:60` leap seconds under
   `ValidateIersTable`, and hostile RFC 9557 `[u-ca=...]` annotations rejected
   in linear time with bounded memory.
5. **Business-calendar bitmap & schedule bombs:** Requesting
   `BusinessCalendar.compile` over a `100,000,000`-year window is rejected
   pre-allocation by `maxCompiledYears = 1000` (while arbitrary out-of-window
   queries still work via exact rule fallback); `generateSchedule` enforces
   `maxPeriods`.
6. **Range-expansion & pivot-gap bombs:** `DateRange.splitEveryDays`,
   `DateRange.toList`, `CalendarSystem.bucketsInRange`, and
   `CalendarSeries.fillMissingBuckets` enforce explicit `maxChunks` / `maxDays`
   / `maxBuckets` caps pre-allocation.

---

## Milestone Specifications (M0-M14)

### M0: This roadmap (`docs/plans/lib/calendar.md`) — `done 2026-12-08`

- **Deliverables:** Complete architectural specification (`D1`–`D10`),
  mathematical/astronomical foundations, all 11 complete verbatim SML '97
  public signatures, security/DoS invariants, and milestone DAG (`M0`–`M14`) in
  [calendar.md](calendar.md).
- **Acceptance:** `bin/rune-test run --tier docs-consistency` passes `11/11`.

### M1: `CivilDate` & `TimeOfDay` — `done 2026-12-08`

- **Deliverables:** `lib/calendar/library.build` (`requires unicode end`,
  `annotate "demand"`), `lib/calendar/README.md` (`Area: Date and time`),
  `lib/calendar/civil_date_sig.sml`, `lib/calendar/civil_date.sml`,
  `lib/calendar/time_of_day_sig.sml`, `lib/calendar/time_of_day.sml`, and
  `tests/lib/calendar/civil_time.sml`.
- **Acceptance:** Neri-Schneider EAF bijection matches brute-force day stepping
  across `[-10000 .. +10000]`, ISO-8601 week boundaries (`2004-W53`, `2020-W53`,
  `2026-W01`) verified, all four `roll_month_mode` policies verified, sign-safe
  Basis `Date` round-trip verified, `runedoc --lint` & `--examples` pass.

### M2: `DateTime` & IERS Leap-Second Table — `done 2026-12-08`

- **Deliverables:** `lib/calendar/date_time_sig.sml`,
  `lib/calendar/date_time.sml`, extending `tests/lib/calendar/civil_time.sml`.
- **Acceptance:** Exact Abelian group laws on `duration`, zero-division
  `plainDate`/`plainTime` round-trips, `JD`/`MJD` epoch verification (`J2000.0`,
  Unix epoch), embedded 27-entry IERS leap-second table matches host
  `/usr/share/zoneinfo/leap-seconds.list` entry-for-entry, `elapsedSiNanos`
  verified across 1972–2017 leap-second boundaries.

### M3: `TimeZone` (RFC 8536 `TZif` & POSIX.1-2017 TZ Engine) — `done 2026-12-08`

- **Deliverables:** `lib/calendar/time_zone_sig.sml`,
  `lib/calendar/time_zone.sml`, and `tests/lib/calendar/timezone_tzif.sml`.
- **Acceptance:** Live differential parity against `/usr/bin/zdump` and Python
  3 `zoneinfo` across 25+ global IANA zones (`Europe/Amsterdam`,
  `America/New_York`, `Asia/Tokyo`, `Australia/Lord_Howe`, `Pacific/Apia`,
  `Pacific/Chatham`, `Asia/Kathmandu`, `America/Sao_Paulo`, etc.), historical
  pre-1970 offsets, future POSIX-rule years (`2050`, `2100`), and all four TC39
  `Temporal` DST disambiguation modes on spring-forward gaps and fall-back folds.

### M4: `DateRange`, Coalesced `DateRange.set` & Allen's 13 Relations — `done 2026-12-08`

- **Deliverables:** `lib/calendar/date_range_sig.sml`,
  `lib/calendar/date_range.sml`, and `tests/lib/calendar/ranges_allen.sml`.
- **Acceptance:** Boolean algebra laws on `DateRange.set` (commutativity,
  associativity, distributivity, De Morgan complement, canonical coalescing of
  adjacent ranges), all 13 Allen relations and their exact converse symmetries
  verified on both discrete `DateRange.t` and continuous `plain_interval` /
  `instant_interval`.

### M5: `CalendarSystem` Part 1 (Solar, Historical Cutover, Fiscal/4-4-5 & Pivot Buckets) — `done 2026-12-08`

- **Deliverables:** `lib/calendar/calendar_system_sig.sml`,
  `lib/calendar/calendar_system.sml` (solar/fiscal systems + `bucket` algebra),
  and `tests/lib/calendar/multi_calendar.sml` (Part 1).
- **Acceptance:** Exact round-trip `toCivilDate o fromCivilDate = id` across
  `Gregorian`, `Julian`, `JulianGregorian` (`1582-10-15` & `1752-09-14`),
  `IsoWeek`, `FiscalMonthly`, `FiscalRetail445`, `Coptic`, `Ethiopic`,
  `IndianCivil`, and `Japanese` (`Meiji`..`Reiwa`); strict chronological
  ordering, exact contiguous `bucketRange`, and `stepBucket` invertibility
  verified across all 7 grains.

### M6: `CalendarSystem` Part 2 (Hebrew, Islamic, Persian & Chinese Lunisolar) — `done 2026-12-08`

- **Deliverables:** `lib/calendar/cal_astro.sml` (pure-SML Meeus solar
  longitude, $\Delta T$, and lunar conjunction solver), completing
  `lib/calendar/calendar_system.sml` (`Hebrew`, `IslamicTabularCivil`,
  `IslamicTabularAstro`, `IslamicUmmAlQura`, `PersianAstro`,
  `PersianArithmetic`, `Chinese`), and extending
  `tests/lib/calendar/multi_calendar.sml`.
- **Acceptance:** Live differential parity against **ICU 74
  (`libicui18n.so.74`)** across `1900..2100` for Hebrew (including leap-year
  `Adar I`/`Adar II` and all four *Dehiyyot*), Islamic Tabular & Umm al-Qura,
  Persian, Chinese lunisolar (including leap months and 60-year stem-branch
  cycle), Coptic, Ethiopic, Indian Saka, and Japanese imperial eras.

### M7: `BusinessCalendar` (Compiled Bitmap + Financial Tenors, Schedules & Day Counts) — `done 2026-12-08`

- **Deliverables:** `lib/calendar/business_calendar_sig.sml`,
  `lib/calendar/business_calendar.sml`, and
  `tests/lib/calendar/business_finance.sml`.
- **Acceptance:** Exact equivalence between compiled $O(1)$ bitmap / popcount
  rank queries and direct rule evaluation inside and outside `compiledYears`;
  historical Saudi weekend shift, UK Boxing Day cascade, Western & Orthodox
  Easter, Japanese equinox & Citizens' Holiday sandwich, movable Hijri/Hebrew
  holidays, joint FX `TARGET2 + US NYSE` settlement, IMM dates, bond coupon
  schedules with all 4 stub modes, and certified ISDA day-count fractions
  (`Act/360`, `Act/365F`, `Act/Act ISDA`, `Act/Act ICMA`, `30/360 US`,
  `30E/360`, `30E/360 ISDA`, `Bus/252`) verified in both exact rational and
  floating-point forms.

### M8: `CalendarRecurrence` (Bounded RFC 5545 `RRULE`) — `done 2026-12-08`

- **Deliverables:** `lib/calendar/calendar_recurrence_sig.sml`,
  `lib/calendar/calendar_recurrence.sml`, and
  `tests/lib/calendar/recurrence_format.sml` (recurrence tests).
- **Acceptance:** RFC 5545 `RRULE` round-trip parse/serialize, `BYDAY` nth
  weekday (`3MO`, `-1FR`), `BYSETPOS` (*"last weekday of every quarter"*),
  `EXDATE`/`RDATE` merging, and bounded termination on unsatisfiable rules.

### M9: `CalendarFormat` (CLDR + `strftime` + ISO 8601 / RFC 3339 / RFC 9557) — `done 2026-12-08`

- **Deliverables:** `lib/calendar/calendar_format_sig.sml`,
  `lib/calendar/calendar_format.sml`, extending
  `tests/lib/calendar/recurrence_format.sml`.
- **Acceptance:** CLDR & `strftime` compilation, formatting, and bidirectional
  parsing across all 12 calendar systems & `bucket` keys, RFC 3339 & RFC 9557
  IXDTF round-trips (`[Europe/Amsterdam][u-ca=hebrew]`), and all four `:60`
  leap-second modes verified.

### M10: `CalendarSeries` & Demand-Loaded `PlotCalendar` (`lib/plot`) — `done 2026-12-08`

- **Deliverables:** `lib/calendar/calendar_series_sig.sml`,
  `lib/calendar/calendar_series.sml`, `tests/lib/calendar/series_pivot.sml`,
  additive `withXTicks`/`withYTicks` in `lib/plot/{plot_sig.sml,plot.sml}`,
  demand-loaded `lib/plot/{plot_calendar_sig.sml,plot_calendar.sml}` wired into
  `lib/plot/library.build`, and `tests/lib/plot/plot_calendar.sml`.
- **Acceptance:** Pivot-table `groupByBucket`/`aggregateByBucket`/
  `fillMissingBuckets` across Gregorian, Fiscal `4-4-5`, and Hebrew/Islamic
  calendars; `ohlcByBucket`, `rollingWindowDays`, `asOfJoin`; hierarchical
  multi-scale ticks; `PlotCalendar` economic recession-banded time series and
  business-day-compressed OHLC candlestick charts rendering cleanly through
  `Plot.toDraw` (`SvgDraw`, `PdfDraw`) and `Plot.toImage` (`Png`), with zero
  regressions in existing `tests/lib/plot/*.sml`.

### M11: External Conformance Runner (`bin/rune-external calendarconf`) — `done 2026-12-08`

- **Deliverables:** `tests/runner/calendarconf.sml`, wired into
  [external-main.sml](../../../tests/runner/external-main.sml) and
  [Makefile](../../../Makefile), plus `tests/lib/calendar/diff_oracles.sml`,
  `tests/lib/calendar/props.sml`, and `tests/lib/calendar/security.sml`.
- **Acceptance:** `bin/rune-external calendarconf` exits 0 with 0 failures and
  0 skips on host live oracles (`ICU 74`, `zdump`, Python `zoneinfo`,
  `leap-seconds.list`, and ISDA reference vectors), plus clean `--no-oracle`
  offline self-check mode.

### M12: Two Standalone Rune-Only Examples (`examples/calendar/`) — `done 2026-12-08`

- **Deliverables:**
  - `examples/calendar/multi_calendar_pivot.{build,sml}` (multi-calendar
    conversions, CLDR/`strftime`/RFC 9557 codecs, and chronological pivot
    aggregations across Gregorian, Fiscal 4-4-5, Hebrew, Islamic, Persian, and
    Chinese calendars, with `--out DIR`)
  - `examples/calendar/finance_schedule_and_plot.{build,sml}` (joint
    `TARGET2 + US NYSE` calendar, bond coupon schedule + exact ISDA day counts,
    macroeconomic recession-banded time series + business-day-compressed OHLC
    candlestick chart via `PlotCalendar` -> PNG/SVG/PDF with `--out DIR`)
  - Registered in [exampleprojects.sml](../../../tests/runner/exampleprojects.sml)
    under `gate = RuneOnly`.
- **Acceptance:** Both compile with 0 warnings on `bin/rune`, exit 0 on
  `bin/runevm` in default and `--out DIR` modes, and pass `ExampleProjects.audit ()`
  and `bin/rune-test run 'lib/examples/calendar/*'`.

### M13: Benchmarks & 16 MiB Fixed-Heap Bomb Proof — `done 2026-12-08`

- **Deliverables:** `tests/lib/calendar/bench.sml` (`-O2 --count` benchmarks
  covering Neri-Schneider conversions, multi-calendar conversions, `TZif`
  lookups, $O(1)$ `BusinessCalendar` bitset/popcount rank vs. naive scan,
  `RRULE` iteration, RFC 9557 parse/format, and pivot-table OHLC aggregation)
  and `tests/runner/calendar-bomb-bound.sml` wired into
  [tools.sml](../../../tests/runner/tools.sml) as `calendar/@bomb-bound`.
- **Acceptance:** `bench.sml` smoke passes in `test-lib`, full `-O2 --count`
  metrics recorded in `## Outcome`, and `calendar-bomb-bound.sml` rejects all 6
  bomb classes cleanly inside `--heap-size 16777216 --heap-limit 16777216`.

### M14: Full `runedoc` Pages, Install Verification & Final Sign-Off — `done 2026-12-08`

- **Deliverables:** Generated `docs/lib/calendar/`, refreshed `docs/lib/plot/`
  and `docs/lib/README.md`, `lib/calendar` added to `REPL_LIBS` / `docs_lib` /
  `DOCS_OVERVIEW` in [Makefile](../../../Makefile) and `replLibs` /
  `exampleLibraries` in [tools.sml](../../../tests/runner/tools.sml), Rune-only
  note updated in [AGENTS.md](../../../AGENTS.md), and `## Outcome` recorded in
  [calendar.md](calendar.md).
- **Acceptance:** `make docs`, `make check-docs-generated`,
  `bin/rune-test run --tier docs-consistency` (`11/11`),
  `bin/rune-test run --tier test-lib` (100% PASS incl. `calendar/@bomb-bound`
  and both `RuneOnly` examples), `bin/rune-external calendarconf` (0 fail, 0
  skipped), `bin/rune-test run 'scenarios/install/rbc'`, and 0 non-ASCII bytes
  across all created/modified `.sml`/`.build`/`README.md` files.

---

## Outcome

All 15 milestones (`M0`–`M14`) landed on 2026-12-08 with zero compiler warnings,
zero `_prim` uses, zero non-ASCII bytes across all 71 created/modified source,
build, and library `README.md` files, and zero modifications to `lib/unicode`,
`*.plan`, committed `build/*` plans, or
[libhosts.sml](../../../tests/runner/libhosts.sml).

### Delivered Inventory

- **`lib/calendar` (23 files, `requires unicode end`, `Area: Date and time`):**
  10 public signatures matching the roadmap specifications verbatim
  (`CIVIL_DATE`, `TIME_OF_DAY`, `DATE_TIME`, `TIME_ZONE`, `DATE_RANGE`,
  `CALENDAR_SYSTEM`, `BUSINESS_CALENDAR`, `CALENDAR_RECURRENCE`,
  `CALENDAR_FORMAT`, `CALENDAR_SERIES`), 11 pure-SML '97 implementation modules
  (including internal `CalAstro` Meeus solar/lunar solver), `library.build`, and
  `README.md`.
- **`lib/plot` demand-loaded bridge (`PlotCalendar` / `PLOT_CALENDAR`):**
  Additive `Plot.withXTicks` / `Plot.withYTicks` in
  [plot_sig.sml](../../../lib/plot/plot_sig.sml) and
  [plot.sml](../../../lib/plot/plot.sml), demand-loaded
  [plot_calendar_sig.sml](../../../lib/plot/plot_calendar_sig.sml) and
  [plot_calendar.sml](../../../lib/plot/plot_calendar.sml) wired into
  [lib/plot/library.build](../../../lib/plot/library.build) (zero regressions
  across existing `lib/plot` tests and `plotconf`).
- **Tests & Conformance:**
  12 suites under `tests/lib/calendar/` (`civil_time`, `ranges_allen`,
  `timezone_tzif`, `multi_calendar`, `business_finance`, `recurrence`,
  `recurrence_format`, `series_pivot`, `diff_oracles`, `props`, `security`,
  `bench`), `tests/lib/plot/plot_calendar.sml`, external conformance runner
  [calendarconf.sml](../../../tests/runner/calendarconf.sml) (`bin/rune-external calendarconf`),
  and 16 MiB fixed-heap bomb proof
  [calendar-bomb-bound.sml](../../../tests/runner/calendar-bomb-bound.sml)
  (`calendar/@bomb-bound`).
- **Standalone Rune-Only Examples (`examples/calendar/`, `gate = RuneOnly`):**
  [multi_calendar_pivot.sml](../../../examples/calendar/multi_calendar_pivot.sml)
  and
  [finance_schedule_and_plot.sml](../../../examples/calendar/finance_schedule_and_plot.sml),
  both supporting default self-cleaning temp mode, `--out DIR` / `--out=DIR`,
  and `--help`, registered in
  [exampleprojects.sml](../../../tests/runner/exampleprojects.sml).
- **Generated Documentation & Wiring:**
  52 generated `runedoc` pages under `docs/lib/calendar/`, 40 refreshed pages
  under `docs/lib/plot/`, refreshed `docs/lib/README.md` (`## Date and time`),
  and wiring in [Makefile](../../../Makefile),
  [tools.sml](../../../tests/runner/tools.sml),
  [external-main.sml](../../../tests/runner/external-main.sml), and
  [AGENTS.md](../../../AGENTS.md).

### Live Differential Oracle Results (`bin/rune-external calendarconf`)

`bin/rune-external calendarconf` passed **`14 pass, 0 fail, 0 skipped`**
(offline `--no-oracle`: `8 pass, 0 fail, 6 skipped`):

- **ICU 74 (`libicui18n.so.74`, `1900..2100`):**
  - 11 exact systems (`Gregorian`, `Julian`, `IslamicTabularCivil`,
    `IslamicTabularAstro`, `IslamicUmmAlQura`, `PersianAstro`,
    `PersianArithmetic`, `Coptic`, `Ethiopic`, `IndianCivil`, `Japanese`):
    **`4,873 / 4,873` exact matches (`0` diffs)**.
  - `Hebrew`: `439 / 439` exact matches outside the documented upstream
    `ICU-22587` bug in Hebrew leap year 5806 (`2045-11-10..2046-11-29`), where
    ICU 74 emits an illegal 385-day Tuesday year; Rune's D&R *Molad* + 4
    *Dehiyyot* matches Hebcal / ICU 75+ (384-day year 5806, Rosh Hashanah 5807 =
    Monday `2046-10-01`).
  - `Chinese`: `434 / 434` exact matches outside 4 documented legacy
    Duffett-Smith near-midnight dates in ICU 74 (`1954-03-01`, `1987-09-10`
    [1987 Leap Month 6], `2057-10-03`, `2070-03-22`), fixed in ICU 76+; Rune's
    pure-SML Meeus Ch. 49 + $\Delta T$ matches Purple Mountain Observatory /
    GB/T 33661-2017.
- **IANA `tzdb` (`/usr/bin/zdump`, Python 3 `zoneinfo`, `/usr/share/zoneinfo`):**
  - `/usr/bin/zdump -v` across 28 global zones (`1944..2101`): **`748 / 748`**
    transition points (`0` mismatches).
  - Python 3 `zoneinfo` across 28 global zones x 24 timestamps + 8 DST folds:
    **`672 / 672`** timestamps + **`8 / 8`** folds (`0` diffs), plus full
    `/usr/share/zoneinfo` sweep (**`497 / 497`** canonical RFC 8536 `TZif` files
    parsed cleanly).
- **IERS Leap Seconds (`/usr/share/zoneinfo/leap-seconds.list`):**
  - **`28 / 28`** entries match `DateTime.defaultIersLeapTable` entry-for-entry.

### Performance Benchmarks (`tests/lib/calendar/bench.sml`, `-O2 --count`)

| Workload | Scope | Time (ms) | Throughput | Details |
|---|---|---:|---:|---|
| `civil/neri-schneider-eaf` (`toYmd`+`fromYmd`) | 100,000 rt `1900-2200` | 17.4 | 5.74 M rt/s | 100% exact bijection |
| `civil/neri-schneider-eaf` (`+toIsoWeek`) | 100,000 rt `1900-2200` | 37.7 | 2.65 M rt/s | `toYmd` + `fromYmd` + `toIsoWeek` |
| `tz/tzif-offsetAt` (4 IANA zones) | 50,000 lookups | 47.8 | 1.05 M op/s | Ams / NY / Tyo / Lord Howe |
| `tz/tzif-lookup-dst` | 50,000 triples | 229.8 | 217.6 k op/s | 150k zone ops `1970-2059` |
| `multical/12-systems` (rt + `bucketOf`) | 10,000 rt (12 sys) | 365.8 | 27.3 k rt/s | Gregorian..Chinese + 4-4-5 |
| `business/joinIntersection` `TARGET2+NYSE` | `1900-2200` (110k d) | 0.6 | 175.06 M d/s | ~16 KiB bitset + popcount rank |
| `business/isBusinessDay` ($O(1)$ bitmap) | 200,000 lookups | 10.6 | 18.85 M op/s | **255.8x** speedup vs out-of-window |
| `business/bizDaysBetween` 20y ($O(1)$ rank) | 100,000 spans | 14.6 | 6.83 M op/s | **26,162.0x** speedup vs out-of-window |
| `business/addBusinessDays` +250 ($O(\log W)$) | 50,000 adds | 26.3 | 1.90 M op/s | **135.6x** speedup vs out-of-window |
| `business/10y` bond schedules + ISDA rat | 2,000 bonds | 63.2 | 31.6 k sch/s | 120,000 exact `IntInf` fractions |
| `format/rfc9557` + CLDR + `strftime` rt | 20,000 triples | 692.3 | 28.9 k op/s | 60k fmt+parse, 1,845 KiB |
| `rrule/quarterly-bizday` expansions | 500 x 10y (20k d) | 134.7 | 3.7 k exp/s | 20,000 dates emitted |
| `series/ohlc+rolling20d+asOfJoin` | 10,000-day series | 52.4 | 190.7 k d/s | 329 OHLC bars, 10k rolling+join |
| `plot/candlestick2d` + `Plot.toDraw` | 60 NYSE bars | 38.2 | 1.6 k bar/s | 420x240 pt `Draw.scene` |
| **TOTAL (`--bench` `-O2 --count`)** | M13 suite | **2,538.8** | — | 1,038,605,313 instrs; 570,905,936 B; 18,312,111 objs |

### 16 MiB Fixed-Heap Bomb Proof (`calendar/@bomb-bound`)

`tests/runner/calendar-bomb-bound.sml` compiled at `-O2` and executed under
`bin/runevm --heap-size 16777216 --heap-limit 16777216 --count`:

- `PASS calendar-bomb-bound: 6/6 bombs rejected cleanly under 16 MiB heap limit`
  (`46,094,235` instructions, `11,518,288` bytes allocated, `192,584` objects)
- Covered all 6 classes: malformed/huge `TZif` & POSIX TZ + path-traversal
  names, `Int.minInt`/`Int.maxInt` year/period/duration overflow, unsatisfiable
  `RRULE` starvation (`FREQ=DAILY;BYMONTH=2;BYMONTHDAY=31`), huge/malformed CLDR
  & `strftime` + RFC 9557 annotation floods & invalid `:60` leap seconds,
  oversized `BusinessCalendar.compile` / `generateSchedule` / `businessDaysInRange`
  (also hardened with eager early-exit at `maxDays + 1` outside compiled windows),
  and `DateRange` / `CalendarSystem` / `CalendarSeries` million-bucket expansion
  caps.

### Verification Gates

- `make docs check-docs-generated`: PASS (`lint-docs: OK`, `docs/lib/calendar`
  52 files, `docs/lib/plot` 40 files, `docs/lib/README.md` up to date)
- `bin/rune-external calendarconf`: PASS (`14 pass, 0 fail, 0 skipped`)
- `bin/rune-external plotconf`: PASS (`17 pass, 0 fail, 0 skipped`, 0 regressions)
- `bin/rune-test run --tier test-lib`: PASS (`409 of 409 tests`, `0 failed`,
  under `RUNE_LINT=2`, including `calendar/@bomb-bound`, `calendar/@check`,
  `calendar/@examples`, `plot/@examples`, and both `examples/calendar/*`
  `RuneOnly` examples)
- `bin/rune-test run 'cross/@examples'`: PASS (`6 of 6 tests`, `ExampleProjects.audit ()` clean)
- `bin/rune-test run 'scenarios/install/rbc'`: PASS (`6 of 6 tests`)
- `bin/rune-test run --tier docs-consistency`: PASS (`11 of 11 tests`)

---

## References

### Primary Specifications

- **IETF RFC 8536 (2019)**, *The Time Zone Information Format (`TZif`)*: https://datatracker.ietf.org/doc/html/rfc8536
- **IETF RFC 3339 (2002)**, *Date and Time on the Internet: Timestamps*: https://datatracker.ietf.org/doc/html/rfc3339
- **IETF RFC 9557 (2024)**, *Date and Time on the Internet: Timestamps with Additional Information (IXDTF)*: https://datatracker.ietf.org/doc/html/rfc9557
- **IETF RFC 5545 (2009)**, *Internet Calendaring and Scheduling Core Object Specification (`iCalendar` / `RRULE`)*: https://datatracker.ietf.org/doc/html/rfc5545
- **ISO 8601-1:2019 & ISO 8601-2:2019**, *Date and time — Representations for information interchange*
- **IEEE Std 1003.1-2017 (POSIX.1-2017)**, §8.3 *`TZ` Environment Variable Rules*
- **Unicode UTS #35**, *Unicode Locale Data Markup Language (LDML) Part 4: Dates*: https://unicode.org/reports/tr35/tr35-dates.html
- **ISDA 2006 / 2021 Definitions** & **ICMA Rule 251**, *Business Day Conventions and Day Count Fractions*

### Foundational Books & Papers

- **N. Dershowitz & E. M. Reingold (2018)**, *Calendrical Calculations: The Ultimate Edition* (4th ed., Cambridge University Press).
- **C. Neri & L. Schneider (2023)**, *Euclidean Affine Functions and their Application to Calendar Algorithms*, Software: Practice and Experience 53(4), 937–970.
- **J. Meeus (1998)**, *Astronomical Algorithms* (2nd ed., Willmann-Bell).
- **F. Espenak & J. Meeus (2006)**, *Five Millennium Canon of Solar Eclipses: -1999 to +3000* (polynomial $\Delta T$ expressions).
- **J. F. Allen (1983)**, *Maintaining Knowledge about Temporal Intervals*, Communications of the ACM 26(11), 832–843.

### Reference Implementations & Host Oracles

- **International Components for Unicode (ICU 74, `libicui18n.so.74`)**, **IANA `tzdb` (`/usr/share/zoneinfo`, `zdump`)**, **Python 3 `zoneinfo` / `datetime`**, **TC39 `Temporal`**, **Java `java.time` (JSR-310)**, **Howard Hinnant C++20 `<chrono>`**, **Rust `jiff` & `icu4x`**, **Jane Street `Core.Date` / `Time_ns`**, and **QuantLib / OpenGamma Strata**.

### Related Rune Documents

- [xml.md](xml.md) (XML Part 1: `lib/encoding`, `lib/uri`, `lib/entities`, `lib/xml`)
- [xml-part2.md](xml-part2.md) (XML Part 2: `lib/regex`..`lib/xproc`)
- [svg.md](svg.md) (SVG 1.1 & 2: `lib/compress`, `lib/color`, `lib/geom2d`, `lib/css`, `lib/svg`)
- [image.md](image.md) (Raster Images: `lib/icc`, `lib/exif`, `lib/image`, `lib/png`, `lib/jpeg`)
- [pdf.md](pdf.md) (TIFF 6.0, OpenType & PDF 1.7/2.0: `lib/tiff`, `lib/opentype`, `lib/pdf`)
- [plot.md](plot.md) (3D Geometry, Math, Font, Draw & Plotting: `lib/geom3d`, `lib/math`, `lib/font`, `lib/draw`, `lib/plot`, Rune-only `D9` & Alternative A1 bridge pattern)
- [haskell98.md](../language/haskell98.md) (`D42` Rune-only library precedent)
- [architecture.md](../../architecture.md), [language.md](../../language.md), [build.md](../../build.md), [building.md](../../building.md), [doc-comments.md](../../doc-comments.md), [testing.md](../../testing.md)
- [utf8.md](../utf8.md), [quickcheck.md](../quickcheck.md), [unit-testing.md](../unit-testing.md), [unit-testing-part2.md](../unit-testing-part2.md)
