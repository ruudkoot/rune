# signature CAL_ASTRO

[Dates, times, and calendars](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **CAL_ASTRO**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 30 of 30 entries documented |
| Tests | not listed |
| Source | [lib/calendar/cal\_astro\_sig.sml](../../../../lib/calendar/cal_astro_sig.sml) |

## Synopsis

```sml
signature CAL_ASTRO
structure CalAstro :> CAL_ASTRO
```

| Implementation |  | Source |
| --- | --- | --- |
| [`CalAstro`](../str/CalAstro.md) |  | [lib/calendar/cal\_astro.sml](../../../../lib/calendar/cal_astro.sml) |

Pure-SML IEEE-754 astronomical algorithms for calendar calculations:
Espenak &amp; Meeus (2006) polynomial Delta T, Jean Meeus (1998) Ch. 25 apparent
solar ecliptic longitude, Ch. 28 equation of time and solar noon/sunset,
exact solar-longitude crossing solver, and Ch. 49 true lunar conjunction
(new moon) solver.

## Contents

[Fundamental Astronomical Constants](#fundamental-astronomical-constants) &middot;
[Angle &amp; Modular Arithmetic Helpers](#angle--modular-arithmetic-helpers) &middot;
[Julian Date, Rata Die &amp; Delta T](#julian-date-rata-die--delta-t) &middot;
[Solar Longitude, Equation of Time &amp; Lunar Conjunctions](#solar-longitude-equation-of-time--lunar-conjunctions)

## Interface

<pre>
signature CAL_ASTRO =
sig
  val <a href="#val-pi">pi</a> : real
  val <a href="#val-degtoradfactor">degToRadFactor</a> : real
  val <a href="#val-j2000">j2000</a> : real
  val <a href="#val-rdtojdmidnightoffset">rdToJdMidnightOffset</a> : real
  val <a href="#val-meantropicalyear">meanTropicalYear</a> : real
  val <a href="#val-meansynodicmonth">meanSynodicMonth</a> : real
  val <a href="#val-newmoonepochjde">newMoonEpochJde</a> : real
  val <a href="#val-degtorad">degToRad</a> : real -&gt; real
  val <a href="#val-modpos">modPos</a> : real * real -&gt; real
  val <a href="#val-mod360">mod360</a> : real -&gt; real
  val <a href="#val-signedanglediff">signedAngleDiff</a> : real * real -&gt; real
  val <a href="#val-sind">sind</a> : real -&gt; real
  val <a href="#val-cosd">cosd</a> : real -&gt; real
  val <a href="#val-clamp">clamp</a> : real * real * real -&gt; real
  val <a href="#val-rdtojdut">rdToJdUt</a> : int -&gt; real
  val <a href="#val-jduttordfloor">jdUtToRdFloor</a> : real -&gt; int
  val <a href="#val-jdtoapproxyear">jdToApproxYear</a> : real -&gt; real
  val <a href="#val-deltatseconds">deltaTSeconds</a> : real -&gt; real
  val <a href="#val-uttojde">utToJde</a> : real -&gt; real
  val <a href="#val-jdetout">jdeToUt</a> : real -&gt; real
  val <a href="#val-solarlongitudedeg">solarLongitudeDeg</a> : real -&gt; real
  val <a href="#val-equationoftimedays">equationOfTimeDays</a> : real -&gt; real
  val <a href="#val-truenoonjdut">trueNoonJdUt</a> : int * real -&gt; real
  val <a href="#val-sunsetjdut">sunsetJdUt</a> : int * real * real -&gt; real
  val <a href="#val-solarlongitudenear">solarLongitudeNear</a> : real * real -&gt; real
  val <a href="#val-solarlongitudeafter">solarLongitudeAfter</a> : real * real -&gt; real
  val <a href="#val-newmoonjdefork">newMoonJdeForK</a> : int -&gt; real
  val <a href="#val-newmoonkapprox">newMoonKApprox</a> : real -&gt; int
  val <a href="#val-newmoonatorafter">newMoonAtOrAfter</a> : real -&gt; real
  val <a href="#val-newmoonbefore">newMoonBefore</a> : real -&gt; real
end
</pre>

## Fundamental Astronomical Constants

### <a name="val-pi"></a>`pi`

```sml
val pi : real
```

Mathematical constant pi.

### <a name="val-degtoradfactor"></a>`degToRadFactor`

```sml
val degToRadFactor : real
```

Degrees-to-radians conversion factor `pi / 180.0`.

### <a name="val-j2000"></a>`j2000`

```sml
val j2000 : real
```

Julian Date of the J2000.0 standard epoch (`2451545.0`).

### <a name="val-rdtojdmidnightoffset"></a>`rdToJdMidnightOffset`

```sml
val rdToJdMidnightOffset : real
```

Offset added to Rata Die day number to obtain midnight UT Julian Date (`1721424.5`).

### <a name="val-meantropicalyear"></a>`meanTropicalYear`

```sml
val meanTropicalYear : real
```

Mean tropical year length in days (`365.2421897`).

### <a name="val-meansynodicmonth"></a>`meanSynodicMonth`

```sml
val meanSynodicMonth : real
```

Mean synodic month length in days (`29.530588861`).

### <a name="val-newmoonepochjde"></a>`newMoonEpochJde`

```sml
val newMoonEpochJde : real
```

JDE of the reference new moon `k = 0` on 2000-01-06 (`2451550.09766`).

## Angle &amp; Modular Arithmetic Helpers

### <a name="val-degtorad"></a>`degToRad`

```sml
val degToRad : real -> real
```

`degToRad deg` converts `deg` degrees to radians.

### <a name="val-modpos"></a>`modPos`

```sml
val modPos : real * real -> real
```

`modPos (x, m)` returns the positive remainder of `x` modulo `m` in `[0, m)`.

### <a name="val-mod360"></a>`mod360`

```sml
val mod360 : real -> real
```

`mod360 deg` normalizes `deg` degrees into `[0, 360)`.

### <a name="val-signedanglediff"></a>`signedAngleDiff`

```sml
val signedAngleDiff : real * real -> real
```

`signedAngleDiff (a, b)` returns the signed angular difference `a - b` wrapped to `[-180, 180)` degrees.

### <a name="val-sind"></a>`sind`

```sml
val sind : real -> real
```

`sind deg` evaluates the sine of `deg` degrees.

### <a name="val-cosd"></a>`cosd`

```sml
val cosd : real -> real
```

`cosd deg` evaluates the cosine of `deg` degrees.

### <a name="val-clamp"></a>`clamp`

```sml
val clamp : real * real * real -> real
```

`clamp (lo, hi, x)` clamps `x` to the closed interval `[lo, hi]`.

## Julian Date, Rata Die &amp; Delta T

### <a name="val-rdtojdut"></a>`rdToJdUt`

```sml
val rdToJdUt : int -> real
```

`rdToJdUt rd` returns midnight UTC of Rata Die day `rd` as an astronomical Julian Date (UT).

### <a name="val-jduttordfloor"></a>`jdUtToRdFloor`

```sml
val jdUtToRdFloor : real -> int
```

`jdUtToRdFloor jdUt` returns the floored Rata Die day number for UT Julian Date `jdUt`.

### <a name="val-jdtoapproxyear"></a>`jdToApproxYear`

```sml
val jdToApproxYear : real -> real
```

`jdToApproxYear jd` estimates the decimal astronomical year from Julian Date `jd` for Delta T evaluation.

### <a name="val-deltatseconds"></a>`deltaTSeconds`

```sml
val deltaTSeconds : real -> real
```

`deltaTSeconds year` evaluates the Espenak &amp; Meeus (2006) polynomial expressions for `Delta T = TT - UT` in seconds.

**Example** `Real.abs (deltaTSeconds 2000.0 - 63.86) < 1.0e~6`

### <a name="val-uttojde"></a>`utToJde`

```sml
val utToJde : real -> real
```

`utToJde jdUt` converts a UT Julian Date to Julian Ephemeris Date (TT/TDT).

### <a name="val-jdetout"></a>`jdeToUt`

```sml
val jdeToUt : real -> real
```

`jdeToUt jde` converts a Julian Ephemeris Date (TT/TDT) to UT Julian Date.

## Solar Longitude, Equation of Time &amp; Lunar Conjunctions

### <a name="val-solarlongitudedeg"></a>`solarLongitudeDeg`

```sml
val solarLongitudeDeg : real -> real
```

`solarLongitudeDeg jde` evaluates Meeus (1998) Ch. 25 apparent geocentric solar ecliptic longitude in `[0, 360)` degrees.

### <a name="val-equationoftimedays"></a>`equationOfTimeDays`

```sml
val equationOfTimeDays : real -> real
```

`equationOfTimeDays jde` evaluates Meeus (1998) Ch. 28 Equation of Time (apparent minus mean solar time) in days.

### <a name="val-truenoonjdut"></a>`trueNoonJdUt`

```sml
val trueNoonJdUt : int * real -> real
```

`trueNoonJdUt (rd, lonEastDeg)` returns true solar noon in UT Julian Date on Rata Die `rd` at east longitude `lonEastDeg`.

### <a name="val-sunsetjdut"></a>`sunsetJdUt`

```sml
val sunsetJdUt : int * real * real -> real
```

`sunsetJdUt (rd, latNorthDeg, lonEastDeg)` returns apparent sunset in UT Julian Date on Rata Die `rd` at `(latNorthDeg, lonEastDeg)`.

### <a name="val-solarlongitudenear"></a>`solarLongitudeNear`

```sml
val solarLongitudeNear : real * real -> real
```

`solarLongitudeNear (jdeGuess, targetDeg)` refines a JDE near `jdeGuess` where apparent solar longitude equals `targetDeg`.

### <a name="val-solarlongitudeafter"></a>`solarLongitudeAfter`

```sml
val solarLongitudeAfter : real * real -> real
```

`solarLongitudeAfter (jdeStart, targetDeg)` finds the earliest JDE `>= jdeStart` where apparent solar longitude equals `targetDeg`.

### <a name="val-newmoonjdefork"></a>`newMoonJdeForK`

```sml
val newMoonJdeForK : int -> real
```

`newMoonJdeForK k` evaluates Meeus (1998) Ch. 49 true lunar conjunction (new moon) JDE for integer lunation `k`.

### <a name="val-newmoonkapprox"></a>`newMoonKApprox`

```sml
val newMoonKApprox : real -> int
```

`newMoonKApprox jde` estimates the integer lunation index `k` nearest to `jde`.

### <a name="val-newmoonatorafter"></a>`newMoonAtOrAfter`

```sml
val newMoonAtOrAfter : real -> real
```

`newMoonAtOrAfter jde` returns the earliest true new moon JDE `>= jde`.

### <a name="val-newmoonbefore"></a>`newMoonBefore`

```sml
val newMoonBefore : real -> real
```

`newMoonBefore jde` returns the latest true new moon JDE strictly `< jde`.

---

<sub>Generated by runedoc from lib/calendar/cal\_astro\_sig.sml; do not edit.</sub>
