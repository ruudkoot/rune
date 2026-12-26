# signature ASTRO_TIME

[Astronomy and astrophysics (core)](../README.md) &rsaquo; Science and engineering &rsaquo; **ASTRO_TIME**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 52 of 52 entries documented |
| Tests | not listed |
| Source | [lib/astro/astro\_time\_sig.sml](../../../../lib/astro/astro_time_sig.sml) |

## Synopsis

```sml
signature ASTRO_TIME
structure AstroTime :> ASTRO_TIME
```

| Implementation |  | Source |
| --- | --- | --- |
| [`AstroTime`](../str/AstroTime.md) | High-precision two-part Julian Date astronomical time scales (UTC, TAI, TT, UT1, TCG, TCB, TDB, GPS), IERS Earth Orientation Parameter tables, Earth Rotation Angle / Sidereal Time, and lossless `lib/calendar` bridges. | [lib/astro/astro\_time.sml](../../../../lib/astro/astro_time.sml) |

High-precision two-part Julian Date astronomical time scales (UTC, TAI, TT,
UT1, TCG, TCB, TDB, GPS), IERS Earth Orientation Parameter tables, Earth
Rotation Angle / Sidereal Time, and lossless `lib/calendar` bridges.

## Contents

[Types](#types) &middot;
[Context &amp; IERS EOP Tables](#context--iers-eop-tables) &middot;
[Constructors &amp; Projections](#constructors--projections) &middot;
[Lossless \`lib/calendar\` Bridges](#lossless-libcalendar-bridges) &middot;
[Scale Conversions &amp; Arithmetic](#scale-conversions--arithmetic) &middot;
[Earth Rotation Angle &amp; Sidereal Time](#earth-rotation-angle--sidereal-time)

## Interface

<pre>
signature ASTRO_TIME =
sig
  datatype <a href="#type-scale">scale</a> =
      <a href="#con-utc">UTC</a>
    | <a href="#con-tai">TAI</a>
    | <a href="#con-tt">TT</a>
    | <a href="#con-ut1">UT1</a>
    | <a href="#con-tcg">TCG</a>
    | <a href="#con-tcb">TCB</a>
    | <a href="#con-tdb">TDB</a>
    | <a href="#con-gps">GPS</a>
  type <a href="#type-t">t</a>
  type <a href="#type-eop_entry">eop_entry</a> = {
    <a href="#fld-eop_entry.mjdutc">mjdUtc</a> : real,
    <a href="#fld-eop_entry.dut1sec">dut1Sec</a> : real,
    <a href="#fld-eop_entry.xparcsec">xpArcsec</a> : real,
    <a href="#fld-eop_entry.yparcsec">ypArcsec</a> : real,
    <a href="#fld-eop_entry.dxmas">dXMas</a> : real,
    <a href="#fld-eop_entry.dymas">dYMas</a> : real
  }
  type <a href="#type-eop_table">eop_table</a>
  datatype <a href="#type-eop_fallback">eop_fallback</a> =
      <a href="#con-fallbackespenakmeeus">FallbackEspenakMeeus</a>
    | <a href="#con-fallbackzerodut1">FallbackZeroDut1</a>
    | <a href="#con-fallbackreject">FallbackReject</a>
  type <a href="#type-context">context</a> = {
    <a href="#fld-context.leaptable">leapTable</a> : DateTime.leap_table,
    <a href="#fld-context.eoptable">eopTable</a> : eop_table,
    <a href="#fld-context.eopfallback">eopFallback</a> : eop_fallback
  }
  type <a href="#type-tdb_site">tdb_site</a> = {
    <a href="#fld-tdb_site.eastlonrad">eastLonRad</a> : real,
    <a href="#fld-tdb_site.ukm">uKm</a> : real,
    <a href="#fld-tdb_site.vkm">vKm</a> : real
  }
  val <a href="#val-emptyeop">emptyEop</a> : eop_table
  val <a href="#val-defaultcontext">defaultContext</a> : context
  val <a href="#val-eopfromentries">eopFromEntries</a> : eop_entry list -&gt; eop_table
  val <a href="#val-parseiersfinals2000alines">parseIersFinals2000ALines</a> : AstroError.limits -&gt; ((string -&gt; unit) -&gt; unit) -&gt; eop_table
  val <a href="#val-parseiersfinals2000atext">parseIersFinals2000AText</a> : AstroError.limits -&gt; string -&gt; eop_table
  val <a href="#val-parseierseopc04lines">parseIersEopc04Lines</a> : AstroError.limits -&gt; ((string -&gt; unit) -&gt; unit) -&gt; eop_table
  val <a href="#val-parseierseopc04text">parseIersEopc04Text</a> : AstroError.limits -&gt; string -&gt; eop_table
  val <a href="#val-eopat">eopAt</a> : context -&gt; t -&gt; eop_entry
  val <a href="#val-deltatseconds">deltaTSeconds</a> : real -&gt; real
  val <a href="#val-j2000tt">j2000TT</a> : t
  val <a href="#val-j2000tdb">j2000TDB</a> : t
  val <a href="#val-fromjd2">fromJd2</a> : scale * real * real -&gt; t
  val <a href="#val-fromjd">fromJd</a> : scale * real -&gt; t
  val <a href="#val-frommjd2">fromMjd2</a> : scale * real * real -&gt; t
  val <a href="#val-frommjd">fromMjd</a> : scale * real -&gt; t
  val <a href="#val-fromjulianepoch">fromJulianEpoch</a> : scale * real -&gt; t
  val <a href="#val-frombesselianepoch">fromBesselianEpoch</a> : scale * real -&gt; t
  val <a href="#val-fromymdhms">fromYmdHms</a> : scale * {<a href="#fld-fromymdhms.year">year</a> : int, <a href="#fld-fromymdhms.month">month</a> : int, <a href="#fld-fromymdhms.day">day</a> : int, <a href="#fld-fromymdhms.hour">hour</a> : int, <a href="#fld-fromymdhms.minute">minute</a> : int, <a href="#fld-fromymdhms.second">second</a> : real} -&gt; t
  val <a href="#val-fromisoutc">fromIsoUtc</a> : string -&gt; t
  val <a href="#val-scaleof">scaleOf</a> : t -&gt; scale
  val <a href="#val-tojd2">toJd2</a> : t -&gt; real * real
  val <a href="#val-tojd">toJd</a> : t -&gt; real
  val <a href="#val-tomjd2">toMjd2</a> : t -&gt; real * real
  val <a href="#val-tomjd">toMjd</a> : t -&gt; real
  val <a href="#val-tojulianepoch">toJulianEpoch</a> : t -&gt; real
  val <a href="#val-tobesselianepoch">toBesselianEpoch</a> : t -&gt; real
  val <a href="#val-toisoutc">toIsoUtc</a> : int -&gt; t -&gt; string
  val <a href="#val-fromcalendarinstant">fromCalendarInstant</a> : DateTime.instant -&gt; t
  val <a href="#val-tocalendarinstant">toCalendarInstant</a> : context -&gt; t -&gt; DateTime.instant
  val <a href="#val-fromcivildate">fromCivilDate</a> : scale * CivilDate.t -&gt; t
  val <a href="#val-convert">convert</a> : context -&gt; scale -&gt; t -&gt; t
  val <a href="#val-convertwithsite">convertWithSite</a> : context -&gt; tdb_site -&gt; scale -&gt; t -&gt; t
  val <a href="#val-dtdb">dtdb</a> : real * real * real * tdb_site -&gt; real
  val <a href="#val-adddays">addDays</a> : t * real -&gt; t
  val <a href="#val-addseconds">addSeconds</a> : t * real -&gt; t
  val <a href="#val-diffdays">diffDays</a> : context -&gt; t * t -&gt; real
  val <a href="#val-diffseconds">diffSeconds</a> : context -&gt; t * t -&gt; real
  val <a href="#val-compare">compare</a> : context -&gt; t * t -&gt; order
  val <a href="#val-earthrotationangle">earthRotationAngle</a> : context -&gt; t -&gt; AstroConst.angle
  val <a href="#val-gmst">gmst</a> : context -&gt; t -&gt; AstroConst.angle
  val <a href="#val-gast">gast</a> : context -&gt; t -&gt; AstroConst.angle
  val <a href="#val-lmst">lmst</a> : context -&gt; AstroConst.angle -&gt; t -&gt; AstroConst.angle
  val <a href="#val-last">last</a> : context -&gt; AstroConst.angle -&gt; t -&gt; AstroConst.angle
  val <a href="#val-scaletostring">scaleToString</a> : scale -&gt; string
  val <a href="#val-scalefromstring">scaleFromString</a> : string -&gt; scale option
end
</pre>

## Types

### <a name="type-scale"></a>`scale`

```sml
datatype scale =
    UTC
  | TAI
  | TT
  | UT1
  | TCG
  | TCB
  | TDB
  | GPS
```

All 8 IAU/SOFA astronomical time scales.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-utc"></a>`UTC` |  | Coordinated Universal Time (civil atomic time with leap seconds). |
| <a name="con-tai"></a>`TAI` |  | International Atomic Time (`TT = TAI + 32.184 s`). |
| <a name="con-tt"></a>`TT` |  | Terrestrial Time (ideal clock on the rotating geoid). |
| <a name="con-ut1"></a>`UT1` |  | Universal Time determined by actual Earth rotation angle (`ERA`). |
| <a name="con-tcg"></a>`TCG` |  | Geocentric Coordinate Time (non-rotating geocentric metric). |
| <a name="con-tcb"></a>`TCB` |  | Barycentric Coordinate Time (Solar System barycenter metric). |
| <a name="con-tdb"></a>`TDB` |  | Barycentric Dynamical Time (scaled TCB for JPL/INPOP ephemerides). |
| <a name="con-gps"></a>`GPS` |  | Global Positioning System time (`TAI - 19.0 s`). |

### <a name="type-t"></a>`t`

```sml
type t
```

Immutable astronomical instant represented as a SOFA two-part Julian Date `(jd1, jd2)` tagged with [`scale`](#type-scale).

Maintains \~20 ps resolution across millennia without double-precision cancellation.

### <a name="type-eop_entry"></a>`eop_entry`

```sml
type eop_entry = {
  mjdUtc : real,
  dut1Sec : real,
  xpArcsec : real,
  ypArcsec : real,
  dXMas : real,
  dYMas : real
}
```

Single IERS Earth Orientation Parameter (EOP) daily record at `mjdUtc`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-eop_entry.mjdutc"></a>`mjdUtc` | `real` | Integer MJD (UTC midnight) of the IERS entry. |
| <a name="fld-eop_entry.dut1sec"></a>`dut1Sec` | `real` | `UT1 - UTC` in seconds. |
| <a name="fld-eop_entry.xparcsec"></a>`xpArcsec` | `real` | Terrestrial pole x-coordinate in arcseconds. |
| <a name="fld-eop_entry.yparcsec"></a>`ypArcsec` | `real` | Terrestrial pole y-coordinate in arcseconds. |
| <a name="fld-eop_entry.dxmas"></a>`dXMas` | `real` | IAU 2006/2000A celestial pole offset dX in milliarcseconds. |
| <a name="fld-eop_entry.dymas"></a>`dYMas` | `real` | IAU 2006/2000A celestial pole offset dY in milliarcseconds. |

### <a name="type-eop_table"></a>`eop_table`

```sml
type eop_table
```

Immutable sorted table of IERS EOP records with fallback Delta-T policy.

### <a name="type-eop_fallback"></a>`eop_fallback`

```sml
datatype eop_fallback =
    FallbackEspenakMeeus
  | FallbackZeroDut1
  | FallbackReject
```

Policy when querying [`eop_table`](#type-eop_table) outside its tabulated MJD span.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-fallbackespenakmeeus"></a>`FallbackEspenakMeeus` |  | Estimate `UT1 - TT` via Espenak &amp; Meeus (2006) polynomials; zero pole offsets. |
| <a name="con-fallbackzerodut1"></a>`FallbackZeroDut1` |  | Assume `dUT1 = 0`, `xp = yp = dX = dY = 0`. |
| <a name="con-fallbackreject"></a>`FallbackReject` |  | Raise [`AstroError`](../str/AstroError.md) (`MissingData`) outside the table range. |

### <a name="type-context"></a>`context`

```sml
type context = {
  leapTable : DateTime.leap_table,
  eopTable : eop_table,
  eopFallback : eop_fallback
}
```

Context supplying leap seconds and Earth orientation parameters for scale conversions.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-context.leaptable"></a>`leapTable` | `DateTime.leap_table` |  |
| <a name="fld-context.eoptable"></a>`eopTable` | `eop_table` |  |
| <a name="fld-context.eopfallback"></a>`eopFallback` | `eop_fallback` |  |

### <a name="type-tdb_site"></a>`tdb_site`

```sml
type tdb_site = {
  eastLonRad : real,
  uKm : real,
  vKm : real
}
```

Geocentric topocentric observer parameters for relativistic `TT <-> TDB` [`dtdb`](#val-dtdb).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tdb_site.eastlonrad"></a>`eastLonRad` | `real` | East longitude in radians. |
| <a name="fld-tdb_site.ukm"></a>`uKm` | `real` | Distance from Earth spin axis in km. |
| <a name="fld-tdb_site.vkm"></a>`vKm` | `real` | Distance north of equatorial plane in km. |

## Context &amp; IERS EOP Tables

### <a name="val-emptyeop"></a>`emptyEop`

```sml
val emptyEop : eop_table
```

Empty EOP table relying solely on `eopFallback`.

### <a name="val-defaultcontext"></a>`defaultContext`

```sml
val defaultContext : context
```

Default time context using [`DateTime.defaultIersLeapTable`](../../calendar/sig/DATE_TIME.md#val-defaultiersleaptable), [`emptyEop`](#val-emptyeop), and [`FallbackEspenakMeeus`](#con-fallbackespenakmeeus).

### <a name="val-eopfromentries"></a>`eopFromEntries`

```sml
val eopFromEntries : eop_entry list -> eop_table
```

`eopFromEntries entries` validates and indexes `entries` sorted by `mjdUtc`.

### <a name="val-parseiersfinals2000alines"></a>`parseIersFinals2000ALines`

```sml
val parseIersFinals2000ALines : AstroError.limits -> ((string -> unit) -> unit) -> eop_table
```

`parseIersFinals2000ALines lim feedLines` parses an IERS Bulletin A/B finals2000A.all or `.data` line stream into an [`eop_table`](#type-eop_table).

### <a name="val-parseiersfinals2000atext"></a>`parseIersFinals2000AText`

```sml
val parseIersFinals2000AText : AstroError.limits -> string -> eop_table
```

`parseIersFinals2000AText lim text` parses an IERS Bulletin A/B finals2000A.all or `.data` string into an [`eop_table`](#type-eop_table).

### <a name="val-parseierseopc04lines"></a>`parseIersEopc04Lines`

```sml
val parseIersEopc04Lines : AstroError.limits -> ((string -> unit) -> unit) -> eop_table
```

`parseIersEopc04Lines lim feedLines` parses an IERS `eopc04` 14/20 C04 daily EOP line stream into an [`eop_table`](#type-eop_table).

### <a name="val-parseierseopc04text"></a>`parseIersEopc04Text`

```sml
val parseIersEopc04Text : AstroError.limits -> string -> eop_table
```

`parseIersEopc04Text lim text` parses an IERS `eopc04` 14/20 C04 daily EOP string into an [`eop_table`](#type-eop_table).

### <a name="val-eopat"></a>`eopAt`

```sml
val eopAt : context -> t -> eop_entry
```

`eopAt ctx tm` interpolates `{dut1Sec, xpArcsec, ypArcsec, dXMas, dYMas}` at instant `tm`.

### <a name="val-deltatseconds"></a>`deltaTSeconds`

```sml
val deltaTSeconds : real -> real
```

`deltaTSeconds year` evaluates the Espenak &amp; Meeus (2006) historical `Delta T = TT - UT1` polynomial in seconds.

## Constructors &amp; Projections

### <a name="val-j2000tt"></a>`j2000TT`

```sml
val j2000TT : t
```

The J2000.0 TT epoch (`JD 2451545.0 TT`).

### <a name="val-j2000tdb"></a>`j2000TDB`

```sml
val j2000TDB : t
```

The J2000.0 TDB epoch (`JD 2451545.0 TDB`).

### <a name="val-fromjd2"></a>`fromJd2`

```sml
val fromJd2 : scale * real * real -> t
```

`fromJd2 (sc, jd1, jd2)` constructs an instant in scale `sc` from two-part Julian Date `(jd1, jd2)`.

### <a name="val-fromjd"></a>`fromJd`

```sml
val fromJd : scale * real -> t
```

`fromJd (sc, jd)` constructs an instant in scale `sc` from a single-double Julian Date.

### <a name="val-frommjd2"></a>`fromMjd2`

```sml
val fromMjd2 : scale * real * real -> t
```

`fromMjd2 (sc, mjd1, mjd2)` constructs an instant in scale `sc` from two-part Modified Julian Date.

### <a name="val-frommjd"></a>`fromMjd`

```sml
val fromMjd : scale * real -> t
```

`fromMjd (sc, mjd)` constructs an instant in scale `sc` from a single-double Modified Julian Date.

### <a name="val-fromjulianepoch"></a>`fromJulianEpoch`

```sml
val fromJulianEpoch : scale * real -> t
```

`fromJulianEpoch (sc, epoch)` constructs an instant from Julian epoch (e.g. `2000.0` \-\> J2000.0).

### <a name="val-frombesselianepoch"></a>`fromBesselianEpoch`

```sml
val fromBesselianEpoch : scale * real -> t
```

`fromBesselianEpoch (sc, epoch)` constructs an instant from Besselian epoch (e.g. `1950.0` \-\> B1950.0).

### <a name="val-fromymdhms"></a>`fromYmdHms`

```sml
val fromYmdHms : scale * {year : int, month : int, day : int, hour : int, minute : int, second : real} -> t
```

`fromYmdHms (sc, {year, month, day, hour, minute, second})` builds an instant (allowing `second in [60, 61)` on UTC leap seconds).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromymdhms.year"></a>`year` | `int` |  |
| <a name="fld-fromymdhms.month"></a>`month` | `int` |  |
| <a name="fld-fromymdhms.day"></a>`day` | `int` |  |
| <a name="fld-fromymdhms.hour"></a>`hour` | `int` |  |
| <a name="fld-fromymdhms.minute"></a>`minute` | `int` |  |
| <a name="fld-fromymdhms.second"></a>`second` | `real` |  |

### <a name="val-fromisoutc"></a>`fromIsoUtc`

```sml
val fromIsoUtc : string -> t
```

`fromIsoUtc text` parses an ISO-8601 / FITS `YYYY-MM-DDThh:mm:ss.sss` UTC timestamp (including `:60`).

### <a name="val-scaleof"></a>`scaleOf`

```sml
val scaleOf : t -> scale
```

`scaleOf tm` returns the time scale tag of `tm`.

### <a name="val-tojd2"></a>`toJd2`

```sml
val toJd2 : t -> real * real
```

`toJd2 tm` returns normalized two-part Julian Date `(jd1, jd2)`.

### <a name="val-tojd"></a>`toJd`

```sml
val toJd : t -> real
```

`toJd tm` returns `jd1 + jd2`.

### <a name="val-tomjd2"></a>`toMjd2`

```sml
val toMjd2 : t -> real * real
```

`toMjd2 tm` returns two-part Modified Julian Date `(mjd1, mjd2)`.

### <a name="val-tomjd"></a>`toMjd`

```sml
val toMjd : t -> real
```

`toMjd tm` returns `toJd tm - 2400000.5`.

### <a name="val-tojulianepoch"></a>`toJulianEpoch`

```sml
val toJulianEpoch : t -> real
```

`toJulianEpoch tm` returns the Julian epoch `2000.0 + ((jd1 - 2451545.0) + jd2) / 365.25`.

### <a name="val-tobesselianepoch"></a>`toBesselianEpoch`

```sml
val toBesselianEpoch : t -> real
```

`toBesselianEpoch tm` returns the Besselian epoch (SOFA `iauEpb`).

### <a name="val-toisoutc"></a>`toIsoUtc`

```sml
val toIsoUtc : int -> t -> string
```

`toIsoUtc prec tm` formats UTC instant `tm` as `"YYYY-MM-DDThh:mm:ss.sss"` with `prec` fractional digits.

## Lossless \`lib/calendar\` Bridges

### <a name="val-fromcalendarinstant"></a>`fromCalendarInstant`

```sml
val fromCalendarInstant : DateTime.instant -> t
```

`fromCalendarInstant inst` lifts a [`DateTime.instant`](../../calendar/sig/DATE_TIME.md#type-instant) into a two-part [`UTC`](#con-utc) [`AstroTime.t`](#type-t).

### <a name="val-tocalendarinstant"></a>`toCalendarInstant`

```sml
val toCalendarInstant : context -> t -> DateTime.instant
```

`toCalendarInstant ctx tm` converts `tm` (via UTC) to the nearest nanosecond [`DateTime.instant`](../../calendar/sig/DATE_TIME.md#type-instant).

### <a name="val-fromcivildate"></a>`fromCivilDate`

```sml
val fromCivilDate : scale * CivilDate.t -> t
```

`fromCivilDate (sc, d)` constructs midnight `00:00:00` of civil date `d` in scale `sc`.

## Scale Conversions &amp; Arithmetic

### <a name="val-convert"></a>`convert`

```sml
val convert : context -> scale -> t -> t
```

`convert ctx targetScale tm` converts `tm` accurately to `targetScale` across all 8 IAU scales.

### <a name="val-convertwithsite"></a>`convertWithSite`

```sml
val convertWithSite : context -> tdb_site -> scale -> t -> t
```

`convertWithSite ctx site targetScale tm` converts `tm` using topocentric observer `site` for `TT <-> TDB`.

### <a name="val-dtdb"></a>`dtdb`

```sml
val dtdb : real * real * real * tdb_site -> real
```

`dtdb (tt1, tt2, utFrac, site)` evaluates the Fairhead &amp; Bretagnon (1990) / SOFA `iauDtdb` `TDB - TT` offset in seconds.

### <a name="val-adddays"></a>`addDays`

```sml
val addDays : t * real -> t
```

`addDays (tm, days)` advances `tm` by `days` days in its own scale.

### <a name="val-addseconds"></a>`addSeconds`

```sml
val addSeconds : t * real -> t
```

`addSeconds (tm, secs)` advances `tm` by `secs` seconds in its own scale.

### <a name="val-diffdays"></a>`diffDays`

```sml
val diffDays : context -> t * t -> real
```

`diffDays ctx (a, b)` returns exact `(a - b)` in days after aligning scales through TAI/TT.

### <a name="val-diffseconds"></a>`diffSeconds`

```sml
val diffSeconds : context -> t * t -> real
```

`diffSeconds ctx (a, b)` returns exact `(a - b)` in seconds after aligning scales through TAI/TT.

### <a name="val-compare"></a>`compare`

```sml
val compare : context -> t * t -> order
```

`compare ctx (a, b)` orders two astronomical instants chronologically.

## Earth Rotation Angle &amp; Sidereal Time

### <a name="val-earthrotationangle"></a>`earthRotationAngle`

```sml
val earthRotationAngle : context -> t -> AstroConst.angle
```

`earthRotationAngle ctx tm` returns the IAU 2000 Earth Rotation Angle `ERA` (SOFA `iauEra00`).

### <a name="val-gmst"></a>`gmst`

```sml
val gmst : context -> t -> AstroConst.angle
```

`gmst ctx tm` returns IAU 2006 Greenwich Mean Sidereal Time (SOFA `iauGmst06`).

### <a name="val-gast"></a>`gast`

```sml
val gast : context -> t -> AstroConst.angle
```

`gast ctx tm` returns IAU 2006/2000A Greenwich Apparent Sidereal Time (SOFA `iauGst06a`).

### <a name="val-lmst"></a>`lmst`

```sml
val lmst : context -> AstroConst.angle -> t -> AstroConst.angle
```

`lmst ctx eastLon tm` returns Local Mean Sidereal Time at east longitude `eastLon`.

### <a name="val-last"></a>`last`

```sml
val last : context -> AstroConst.angle -> t -> AstroConst.angle
```

`last ctx eastLon tm` returns Local Apparent Sidereal Time at east longitude `eastLon`.

### <a name="val-scaletostring"></a>`scaleToString`

```sml
val scaleToString : scale -> string
```

`scaleToString sc` returns the canonical FITS/IAU scale string (`"UTC"`, `"TT"`, `"TDB"`, etc.).

### <a name="val-scalefromstring"></a>`scaleFromString`

```sml
val scaleFromString : string -> scale option
```

`scaleFromString s` parses a case-insensitive IAU/FITS scale name.

---

<sub>Generated by runedoc from lib/astro/astro\_time\_sig.sml; do not edit.</sub>
