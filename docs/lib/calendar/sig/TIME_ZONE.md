# signature TIME_ZONE

[Dates, times, and calendars](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **TIME_ZONE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 30 of 30 entries documented |
| Tests | not listed |
| Source | [lib/calendar/time\_zone\_sig.sml](../../../../lib/calendar/time_zone_sig.sml) |

## Synopsis

```sml
signature TIME_ZONE
structure TimeZone :> TIME_ZONE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`TimeZone`](../str/TimeZone.md) |  | [lib/calendar/time\_zone.sml](../../../../lib/calendar/time_zone.sml) |

Pure-SML IANA RFC 8536 TZif (v1/v2/v3) and POSIX.1-2017 TZ rule engine with
TC39 Temporal DST disambiguation and ZonedDateTime arithmetic.

## Interface

<pre>
signature TIME_ZONE =
sig
  type <a href="#type-t">t</a>
  exception <a href="#exn-timezoneerror">TimeZoneError</a> of string
  datatype <a href="#type-disambiguation">disambiguation</a> =
      <a href="#con-disambiguatecompatible">DisambiguateCompatible</a>
    | <a href="#con-disambiguateearlier">DisambiguateEarlier</a>
    | <a href="#con-disambiguatelater">DisambiguateLater</a>
    | <a href="#con-disambiguatereject">DisambiguateReject</a>
  datatype <a href="#type-offset_conflict">offset_conflict</a> =
      <a href="#con-offsetreject">OffsetReject</a>
    | <a href="#con-offsetuseinstant">OffsetUseInstant</a>
    | <a href="#con-offsetpreferwall">OffsetPreferWall</a>
    | <a href="#con-offsetclip">OffsetClip</a>
  type <a href="#type-offset_info">offset_info</a> = {
    <a href="#fld-offset_info.offsetsec">offsetSec</a> : int,
    <a href="#fld-offset_info.abbr">abbr</a> : string,
    <a href="#fld-offset_info.isdst">isDst</a> : bool
  }
  type <a href="#type-transition">transition</a> = {
    <a href="#fld-transition.at">at</a> : DateTime.instant,
    <a href="#fld-transition.beforeinfo">beforeInfo</a> : offset_info,
    <a href="#fld-transition.afterinfo">afterInfo</a> : offset_info
  }
  datatype <a href="#type-local_lookup">local_lookup</a> =
      <a href="#con-unique">Unique</a> of {<a href="#fld-unique.instant">instant</a> : DateTime.instant, <a href="#fld-unique.info">info</a> : offset_info}
    | <a href="#con-ambiguousfold">AmbiguousFold</a> of {
        <a href="#fld-ambiguousfold.earlier">earlier</a> : DateTime.instant, <a href="#fld-ambiguousfold.earlierinfo">earlierInfo</a> : offset_info,
        <a href="#fld-ambiguousfold.later">later</a> : DateTime.instant, <a href="#fld-ambiguousfold.laterinfo">laterInfo</a> : offset_info
      }
    | <a href="#con-skippedgap">SkippedGap</a> of {
        <a href="#fld-skippedgap.beforeinfo">beforeInfo</a> : offset_info,
        <a href="#fld-skippedgap.afterinfo">afterInfo</a> : offset_info,
        <a href="#fld-skippedgap.gapseconds">gapSeconds</a> : int,
        <a href="#fld-skippedgap.transitionat">transitionAt</a> : DateTime.instant
      }
  type <a href="#type-zoned">zoned</a> = {
    <a href="#fld-zoned.instant">instant</a> : DateTime.instant,
    <a href="#fld-zoned.zone">zone</a> : t,
    <a href="#fld-zoned.localplain">localPlain</a> : DateTime.plain,
    <a href="#fld-zoned.info">info</a> : offset_info
  }
  type <a href="#type-tz_cache">tz_cache</a>
  val <a href="#val-utc">utc</a> : t
  val <a href="#val-fixedoffset">fixedOffset</a> : int -&gt; t
  val <a href="#val-name">name</a> : t -&gt; string
  val <a href="#val-fromtzifbytes">fromTzifBytes</a> : string * Word8Vector.vector -&gt; t
  val <a href="#val-fromposixtz">fromPosixTz</a> : string * string -&gt; t
  val <a href="#val-createcache">createCache</a> : {<a href="#fld-createcache.zoneinfodir">zoneinfoDir</a> : string, <a href="#fld-createcache.maxentries">maxEntries</a> : int} -&gt; tz_cache
  val <a href="#val-defaultcache">defaultCache</a> : unit -&gt; tz_cache
  val <a href="#val-load">load</a> : tz_cache * string -&gt; t
  val <a href="#val-availablezones">availableZones</a> : tz_cache -&gt; string list
  val <a href="#val-offsetat">offsetAt</a> : t * DateTime.instant -&gt; offset_info
  val <a href="#val-nexttransition">nextTransition</a> : t * DateTime.instant -&gt; transition option
  val <a href="#val-prevtransition">prevTransition</a> : t * DateTime.instant -&gt; transition option
  val <a href="#val-lookuplocal">lookupLocal</a> : t * DateTime.plain -&gt; local_lookup
  val <a href="#val-frominstant">fromInstant</a> : t * DateTime.instant -&gt; zoned
  val <a href="#val-resolvelocal">resolveLocal</a> : disambiguation -&gt; t * DateTime.plain -&gt; zoned
  val <a href="#val-resolvewithoffset">resolveWithOffset</a> : offset_conflict * disambiguation -&gt; t * DateTime.plain * int -&gt; zoned
  val <a href="#val-zonedaddduration">zonedAddDuration</a> : zoned * DateTime.duration -&gt; zoned
  val <a href="#val-zonedaddperiod">zonedAddPeriod</a> : CivilDate.roll_month_mode * disambiguation -&gt; zoned * CivilDate.period -&gt; zoned
  val <a href="#val-withzonesameinstant">withZoneSameInstant</a> : zoned * t -&gt; zoned
  val <a href="#val-withzonesamelocal">withZoneSameLocal</a> : disambiguation -&gt; zoned * t -&gt; zoned
  val <a href="#val-comparezonedinstant">compareZonedInstant</a> : zoned * zoned -&gt; order
end
</pre>

### <a name="type-t"></a>`t`

```sml
type t
```

Immutable compiled time zone (UTC, fixed east-of-UTC offset, POSIX rule, or RFC 8536 TZif table).

### <a name="exn-timezoneerror"></a>`TimeZoneError`

```sml
exception TimeZoneError of string
```

Raised on malformed TZif payloads, invalid POSIX TZ rules, missing zone files, or rejected gaps/folds.

### <a name="type-disambiguation"></a>`disambiguation`

```sml
datatype disambiguation =
    DisambiguateCompatible
  | DisambiguateEarlier
  | DisambiguateLater
  | DisambiguateReject
```

Policy for resolving skipped DST spring-forward gaps and ambiguous fall-back folds (TC39 Temporal).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-disambiguatecompatible"></a>`DisambiguateCompatible` |  | Earlier offset for fold, later (shifted forward) for gap. |
| <a name="con-disambiguateearlier"></a>`DisambiguateEarlier` |  | Earlier offset for both fold and gap. |
| <a name="con-disambiguatelater"></a>`DisambiguateLater` |  | Later offset for both fold and gap. |
| <a name="con-disambiguatereject"></a>`DisambiguateReject` |  | Raise [`TimeZoneError`](#exn-timezoneerror) on any gap or fold. |

### <a name="type-offset_conflict"></a>`offset_conflict`

```sml
datatype offset_conflict =
    OffsetReject
  | OffsetUseInstant
  | OffsetPreferWall
  | OffsetClip
```

Policy when parsing a timestamp whose explicit offset disagrees with its named IANA time zone (RFC 9557).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-offsetreject"></a>`OffsetReject` |  | Raise [`TimeZoneError`](#exn-timezoneerror) when explicit offset disagrees with zone offset. |
| <a name="con-offsetuseinstant"></a>`OffsetUseInstant` |  | Trust the explicit offset instant and project into the named zone. |
| <a name="con-offsetpreferwall"></a>`OffsetPreferWall` |  | Re-resolve the wall-clock reading in the named zone using disambiguation. |
| <a name="con-offsetclip"></a>`OffsetClip` |  | Preserve wall clock when valid for the zone, else fall back to explicit offset instant. |

### <a name="type-offset_info"></a>`offset_info`

```sml
type offset_info = {
  offsetSec : int,
  abbr : string,
  isDst : bool
}
```

Offset metadata in effect at a particular instant.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-offset_info.offsetsec"></a>`offsetSec` | `int` | East of UTC in seconds (`+3600 = UTC+01:00`). |
| <a name="fld-offset_info.abbr"></a>`abbr` | `string` | Short time-zone abbreviation (for example `"CET"`, `"CEST"`, or `"UTC"`). |
| <a name="fld-offset_info.isdst"></a>`isDst` | `bool` | `true` when daylight saving time is in effect. |

### <a name="type-transition"></a>`transition`

```sml
type transition = {
  at : DateTime.instant,
  beforeInfo : offset_info,
  afterInfo : offset_info
}
```

Single UTC offset transition.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-transition.at"></a>`at` | `DateTime.instant` | Exact UTC instant at which `afterInfo` takes effect. |
| <a name="fld-transition.beforeinfo"></a>`beforeInfo` | `offset_info` | Offset metadata immediately prior to `at`. |
| <a name="fld-transition.afterinfo"></a>`afterInfo` | `offset_info` | Offset metadata starting at `at`. |

### <a name="type-local_lookup"></a>`local_lookup`

```sml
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
```

Result of mapping a civil wall-clock [`DateTime.plain`](../sig/DATE_TIME.md#type-plain) into a time zone.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-unique"></a>`Unique` | `{instant : DateTime.instant, info : offset_info}` | Wall-clock time maps unambiguously to one instant. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-unique.instant"></a>`instant` | `DateTime.instant` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-unique.info"></a>`info` | `offset_info` |  |
| <a name="con-ambiguousfold"></a>`AmbiguousFold` | `{ earlier : DateTime.instant, earlierInfo : offset_info, later : DateTime.instant, laterInfo : offset_info }` | Wall-clock time occurs twice across a fall-back transition. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ambiguousfold.earlier"></a>`earlier` | `DateTime.instant` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ambiguousfold.earlierinfo"></a>`earlierInfo` | `offset_info` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ambiguousfold.later"></a>`later` | `DateTime.instant` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ambiguousfold.laterinfo"></a>`laterInfo` | `offset_info` |  |
| <a name="con-skippedgap"></a>`SkippedGap` | `{ beforeInfo : offset_info, afterInfo : offset_info, gapSeconds : int, transitionAt : DateTime.instant }` | Wall-clock time falls inside a skipped spring-forward transition. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-skippedgap.beforeinfo"></a>`beforeInfo` | `offset_info` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-skippedgap.afterinfo"></a>`afterInfo` | `offset_info` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-skippedgap.gapseconds"></a>`gapSeconds` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-skippedgap.transitionat"></a>`transitionAt` | `DateTime.instant` |  |

### <a name="type-zoned"></a>`zoned`

```sml
type zoned = {
  instant : DateTime.instant,
  zone : t,
  localPlain : DateTime.plain,
  info : offset_info
}
```

Timezone-aware date-time binding an unambiguous instant to a zone and its local reading.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-zoned.instant"></a>`instant` | `DateTime.instant` |  |
| <a name="fld-zoned.zone"></a>`zone` | `t` |  |
| <a name="fld-zoned.localplain"></a>`localPlain` | `DateTime.plain` |  |
| <a name="fld-zoned.info"></a>`info` | `offset_info` |  |

### <a name="type-tz_cache"></a>`tz_cache`

```sml
type tz_cache
```

Bounded LRU cache for host `/usr/share/zoneinfo` TZif lookups.

### <a name="val-utc"></a>`utc`

```sml
val utc : t
```

The built-in UTC time zone (`offsetSec = 0`, `isDst = false`).

**Example** `#offsetSec (offsetAt (utc, DateTime.unixEpochInstant)) = 0 andalso not (#isDst (offsetAt (utc, DateTime.unixEpochInstant)))`

### <a name="val-fixedoffset"></a>`fixedOffset`

```sml
val fixedOffset : int -> t
```

`fixedOffset offsetSec` creates a fixed ISO east-of-UTC offset zone (`+3600 = UTC+01:00`).

**Raises** [`TimeZoneError`](#exn-timezoneerror) if `offsetSec` lies outside valid bounds.

**Example** `#offsetSec (offsetAt (fixedOffset 3600, DateTime.unixEpochInstant)) = 3600`

### <a name="val-name"></a>`name`

```sml
val name : t -> string
```

`name tz` returns the canonical identifier of `tz`.

### <a name="val-fromtzifbytes"></a>`fromTzifBytes`

```sml
val fromTzifBytes : string * Word8Vector.vector -> t
```

`fromTzifBytes (id, bytes)` compiles an RFC 8536 TZif v1/v2/v3 binary payload named `id`.

**Raises** [`TimeZoneError`](#exn-timezoneerror) on malformed, truncated, unsorted, or out-of-bounds payloads.

### <a name="val-fromposixtz"></a>`fromPosixTz`

```sml
val fromPosixTz : string * string -> t
```

`fromPosixTz (id, rule)` compiles a POSIX.1-2017 TZ rule string named `id`.

**Raises** [`TimeZoneError`](#exn-timezoneerror) if `rule` is syntactically invalid.

### <a name="val-createcache"></a>`createCache`

```sml
val createCache : {zoneinfoDir : string, maxEntries : int} -> tz_cache
```

`createCache {zoneinfoDir, maxEntries}` creates a bounded LRU zoneinfo cache rooted at `zoneinfoDir`.

**Raises** [`TimeZoneError`](#exn-timezoneerror) if `maxEntries <= 0`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-createcache.zoneinfodir"></a>`zoneinfoDir` | `string` |  |
| <a name="fld-createcache.maxentries"></a>`maxEntries` | `int` |  |

### <a name="val-defaultcache"></a>`defaultCache`

```sml
val defaultCache : unit -> tz_cache
```

`defaultCache ()` returns a bounded LRU cache targeting `/usr/share/zoneinfo`.

### <a name="val-load"></a>`load`

```sml
val load : tz_cache * string -> t
```

`load (cache, id)` loads and caches IANA time zone `id` from `cache`.

**Raises** [`TimeZoneError`](#exn-timezoneerror) on invalid zone names, path traversal, missing files, or malformed TZif data.

### <a name="val-availablezones"></a>`availableZones`

```sml
val availableZones : tz_cache -> string list
```

`availableZones cache` lists available zone identifiers under the cache's zoneinfo directory.

### <a name="val-offsetat"></a>`offsetAt`

```sml
val offsetAt : t * DateTime.instant -> offset_info
```

`offsetAt (tz, inst)` returns the [`offset_info`](#type-offset_info) active in `tz` at UTC instant `inst`.

### <a name="val-nexttransition"></a>`nextTransition`

```sml
val nextTransition : t * DateTime.instant -> transition option
```

`nextTransition (tz, inst)` returns the first offset transition strictly after `inst`, if any.

### <a name="val-prevtransition"></a>`prevTransition`

```sml
val prevTransition : t * DateTime.instant -> transition option
```

`prevTransition (tz, inst)` returns the latest offset transition at or before `inst`, if any.

### <a name="val-lookuplocal"></a>`lookupLocal`

```sml
val lookupLocal : t * DateTime.plain -> local_lookup
```

`lookupLocal (tz, plain)` classifies wall-clock `plain` in `tz` as [`Unique`](#con-unique), [`AmbiguousFold`](#con-ambiguousfold), or [`SkippedGap`](#con-skippedgap).

### <a name="val-frominstant"></a>`fromInstant`

```sml
val fromInstant : t * DateTime.instant -> zoned
```

`fromInstant (tz, inst)` projects UTC instant `inst` into a [`zoned`](#type-zoned) reading in `tz`.

### <a name="val-resolvelocal"></a>`resolveLocal`

```sml
val resolveLocal : disambiguation -> t * DateTime.plain -> zoned
```

`resolveLocal mode (tz, plain)` resolves wall-clock `plain` in `tz` using DST disambiguation `mode`.

**Raises** [`TimeZoneError`](#exn-timezoneerror) if `mode` is [`DisambiguateReject`](#con-disambiguatereject) on a gap or fold.

### <a name="val-resolvewithoffset"></a>`resolveWithOffset`

```sml
val resolveWithOffset : offset_conflict * disambiguation -> t * DateTime.plain * int -> zoned
```

`resolveWithOffset (conflict, disamb) (tz, plain, offsetSec)` resolves `plain` with explicit `offsetSec` in `tz`.

**Raises** [`TimeZoneError`](#exn-timezoneerror) if `conflict` or `disamb` rejects the input.

### <a name="val-zonedaddduration"></a>`zonedAddDuration`

```sml
val zonedAddDuration : zoned * DateTime.duration -> zoned
```

`zonedAddDuration (z, dur)` advances `z` by exact elapsed duration `dur` on the UTC timeline.

### <a name="val-zonedaddperiod"></a>`zonedAddPeriod`

```sml
val zonedAddPeriod : CivilDate.roll_month_mode * disambiguation -> zoned * CivilDate.period -> zoned
```

`zonedAddPeriod (roll, disamb) (z, per)` adds calendar period `per` to `#localPlain z` and re-resolves in `#zone z`.

### <a name="val-withzonesameinstant"></a>`withZoneSameInstant`

```sml
val withZoneSameInstant : zoned * t -> zoned
```

`withZoneSameInstant (z, tz)` re-projects `#instant z` into time zone `tz`.

### <a name="val-withzonesamelocal"></a>`withZoneSameLocal`

```sml
val withZoneSameLocal : disambiguation -> zoned * t -> zoned
```

`withZoneSameLocal disamb (z, tz)` re-interprets `#localPlain z` in time zone `tz` using `disamb`.

### <a name="val-comparezonedinstant"></a>`compareZonedInstant`

```sml
val compareZonedInstant : zoned * zoned -> order
```

`compareZonedInstant (a, b)` orders two zoned date-times by their underlying UTC instants.

---

<sub>Generated by runedoc from lib/calendar/time\_zone\_sig.sml; do not edit.</sub>
