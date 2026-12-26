# structure AstroTime

[Astronomy and astrophysics (core)](../README.md) &rsaquo; Science and engineering &rsaquo; [Structures](../structures.md) &rsaquo; **AstroTime**

|  |  |
| --- | --- |
| Signature | [`ASTRO_TIME`](../sig/ASTRO_TIME.md) |
| Status | required |
| Members | 52 |
| Tests | not listed |
| Source | [lib/astro/astro\_time.sml](../../../../lib/astro/astro_time.sml) |

## Synopsis

```sml
structure AstroTime :> ASTRO_TIME
```

High-precision two-part Julian Date astronomical time scales (UTC, TAI, TT,
UT1, TCG, TCB, TDB, GPS), IERS Earth Orientation Parameter tables, Earth
Rotation Angle / Sidereal Time, and lossless `lib/calendar` bridges.

## Members

What each means is on [`ASTRO_TIME`](../sig/ASTRO_TIME.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`context`](../sig/ASTRO_TIME.md#type-context) | `{eopFallback : eop_fallback, eopTable : eop_table, leapTable : DateTime.leap_table}` |
| type | [`eop_entry`](../sig/ASTRO_TIME.md#type-eop_entry) | `{dXMas : real, dYMas : real, dut1Sec : real, mjdUtc : real, xpArcsec : real, ypArcsec : real}` |
| datatype | [`eop_fallback`](../sig/ASTRO_TIME.md#type-eop_fallback) | `FallbackEspenakMeeus` &#124; `FallbackZeroDut1` &#124; `FallbackReject` |
| type | [`eop_table`](../sig/ASTRO_TIME.md#type-eop_table) | *a type of its own* |
| datatype | [`scale`](../sig/ASTRO_TIME.md#type-scale) | `UTC` &#124; `TAI` &#124; `TT` &#124; `UT1` &#124; `TCG` &#124; `TCB` &#124; `TDB` &#124; `GPS` |
| type | [`t`](../sig/ASTRO_TIME.md#type-t) | *a type of its own* |
| type | [`tdb_site`](../sig/ASTRO_TIME.md#type-tdb_site) | `{eastLonRad : real, uKm : real, vKm : real}` |
| val | [`addDays`](../sig/ASTRO_TIME.md#val-adddays) | `t * real -> t` |
| val | [`addSeconds`](../sig/ASTRO_TIME.md#val-addseconds) | `t * real -> t` |
| val | [`compare`](../sig/ASTRO_TIME.md#val-compare) | `context -> t * t -> order` |
| val | [`convert`](../sig/ASTRO_TIME.md#val-convert) | `context -> scale -> t -> t` |
| val | [`convertWithSite`](../sig/ASTRO_TIME.md#val-convertwithsite) | `context -> tdb_site -> scale -> t -> t` |
| val | [`defaultContext`](../sig/ASTRO_TIME.md#val-defaultcontext) | `context` |
| val | [`deltaTSeconds`](../sig/ASTRO_TIME.md#val-deltatseconds) | `real -> real` |
| val | [`diffDays`](../sig/ASTRO_TIME.md#val-diffdays) | `context -> t * t -> real` |
| val | [`diffSeconds`](../sig/ASTRO_TIME.md#val-diffseconds) | `context -> t * t -> real` |
| val | [`dtdb`](../sig/ASTRO_TIME.md#val-dtdb) | `real * real * real * tdb_site -> real` |
| val | [`earthRotationAngle`](../sig/ASTRO_TIME.md#val-earthrotationangle) | `context -> t -> AstroConst.angle` |
| val | [`emptyEop`](../sig/ASTRO_TIME.md#val-emptyeop) | `eop_table` |
| val | [`eopAt`](../sig/ASTRO_TIME.md#val-eopat) | `context -> t -> eop_entry` |
| val | [`eopFromEntries`](../sig/ASTRO_TIME.md#val-eopfromentries) | `eop_entry list -> eop_table` |
| val | [`fromBesselianEpoch`](../sig/ASTRO_TIME.md#val-frombesselianepoch) | `scale * real -> t` |
| val | [`fromCalendarInstant`](../sig/ASTRO_TIME.md#val-fromcalendarinstant) | `DateTime.instant -> t` |
| val | [`fromCivilDate`](../sig/ASTRO_TIME.md#val-fromcivildate) | `scale * CivilDate.t -> t` |
| val | [`fromIsoUtc`](../sig/ASTRO_TIME.md#val-fromisoutc) | `string -> t` |
| val | [`fromJd`](../sig/ASTRO_TIME.md#val-fromjd) | `scale * real -> t` |
| val | [`fromJd2`](../sig/ASTRO_TIME.md#val-fromjd2) | `scale * real * real -> t` |
| val | [`fromJulianEpoch`](../sig/ASTRO_TIME.md#val-fromjulianepoch) | `scale * real -> t` |
| val | [`fromMjd`](../sig/ASTRO_TIME.md#val-frommjd) | `scale * real -> t` |
| val | [`fromMjd2`](../sig/ASTRO_TIME.md#val-frommjd2) | `scale * real * real -> t` |
| val | [`fromYmdHms`](../sig/ASTRO_TIME.md#val-fromymdhms) | `scale * {day : int, hour : int, minute : int, month : int, second : real, year : int} -> t` |
| val | [`gast`](../sig/ASTRO_TIME.md#val-gast) | `context -> t -> AstroConst.angle` |
| val | [`gmst`](../sig/ASTRO_TIME.md#val-gmst) | `context -> t -> AstroConst.angle` |
| val | [`j2000TDB`](../sig/ASTRO_TIME.md#val-j2000tdb) | `t` |
| val | [`j2000TT`](../sig/ASTRO_TIME.md#val-j2000tt) | `t` |
| val | [`last`](../sig/ASTRO_TIME.md#val-last) | `context -> AstroConst.angle -> t -> AstroConst.angle` |
| val | [`lmst`](../sig/ASTRO_TIME.md#val-lmst) | `context -> AstroConst.angle -> t -> AstroConst.angle` |
| val | [`parseIersEopc04Lines`](../sig/ASTRO_TIME.md#val-parseierseopc04lines) | `{maxAxes : int, maxElements : IntInf.int, maxFileBytes : IntInf.int, maxHdus : int, maxHeaderCards : int, maxHeapBytes : IntInf.int, maxMocRanges : int, maxSources : int, maxSpkSegments : int, maxTableCols : int, maxTableRows : int, maxTileBytes : int, maxXmlDepth : int} -> ((string -> unit) -> unit) -> eop_table` |
| val | [`parseIersEopc04Text`](../sig/ASTRO_TIME.md#val-parseierseopc04text) | `{maxAxes : int, maxElements : IntInf.int, maxFileBytes : IntInf.int, maxHdus : int, maxHeaderCards : int, maxHeapBytes : IntInf.int, maxMocRanges : int, maxSources : int, maxSpkSegments : int, maxTableCols : int, maxTableRows : int, maxTileBytes : int, maxXmlDepth : int} -> string -> eop_table` |
| val | [`parseIersFinals2000ALines`](../sig/ASTRO_TIME.md#val-parseiersfinals2000alines) | `{maxAxes : int, maxElements : IntInf.int, maxFileBytes : IntInf.int, maxHdus : int, maxHeaderCards : int, maxHeapBytes : IntInf.int, maxMocRanges : int, maxSources : int, maxSpkSegments : int, maxTableCols : int, maxTableRows : int, maxTileBytes : int, maxXmlDepth : int} -> ((string -> unit) -> unit) -> eop_table` |
| val | [`parseIersFinals2000AText`](../sig/ASTRO_TIME.md#val-parseiersfinals2000atext) | `{maxAxes : int, maxElements : IntInf.int, maxFileBytes : IntInf.int, maxHdus : int, maxHeaderCards : int, maxHeapBytes : IntInf.int, maxMocRanges : int, maxSources : int, maxSpkSegments : int, maxTableCols : int, maxTableRows : int, maxTileBytes : int, maxXmlDepth : int} -> string -> eop_table` |
| val | [`scaleFromString`](../sig/ASTRO_TIME.md#val-scalefromstring) | `string -> scale option` |
| val | [`scaleOf`](../sig/ASTRO_TIME.md#val-scaleof) | `t -> scale` |
| val | [`scaleToString`](../sig/ASTRO_TIME.md#val-scaletostring) | `scale -> string` |
| val | [`toBesselianEpoch`](../sig/ASTRO_TIME.md#val-tobesselianepoch) | `t -> real` |
| val | [`toCalendarInstant`](../sig/ASTRO_TIME.md#val-tocalendarinstant) | `context -> t -> DateTime.instant` |
| val | [`toIsoUtc`](../sig/ASTRO_TIME.md#val-toisoutc) | `int -> t -> string` |
| val | [`toJd`](../sig/ASTRO_TIME.md#val-tojd) | `t -> real` |
| val | [`toJd2`](../sig/ASTRO_TIME.md#val-tojd2) | `t -> real * real` |
| val | [`toJulianEpoch`](../sig/ASTRO_TIME.md#val-tojulianepoch) | `t -> real` |
| val | [`toMjd`](../sig/ASTRO_TIME.md#val-tomjd) | `t -> real` |
| val | [`toMjd2`](../sig/ASTRO_TIME.md#val-tomjd2) | `t -> real * real` |

---

<sub>Generated by runedoc from lib/astro/astro\_time.sml; do not edit.</sub>
