# signature ASN1_TIME

[ASN.1](../README.md) &rsaquo; Data formats &rsaquo; **ASN1_TIME**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 24 of 24 entries documented |
| Tests | not listed |
| Source | [lib/asn1/asn1\_time\_sig.sml](../../../../lib/asn1/asn1_time_sig.sml) |

## Synopsis

```sml
signature ASN1_TIME
structure Asn1Time :> ASN1_TIME
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Asn1Time`](../str/Asn1Time.md) |  | [lib/asn1/asn1\_time.sml](../../../../lib/asn1/asn1_time.sml) |

Strict ITU-T X.690 and X.680:2008+ ASN.1 temporal codecs over `lib/calendar`.

Covers `UTCTime`, `GeneralizedTime`, [`TIME`](../../basis/sig/TIME.md), [`DATE`](../../basis/sig/DATE.md), `TIME-OF-DAY`,
`DATE-TIME`, and `DURATION` values bridged directly to `lib/calendar`.

## Contents

[ITU-T X.680:2008+ ISO 8601 Temporal Types (tags 14, 31-34)](#itu-t-x6802008-iso-8601-temporal-types-tags-14-31-34)

## Interface

<pre>
signature ASN1_TIME =
sig
  datatype <a href="#type-zone">zone</a> =
      <a href="#con-utc">Utc</a>
    | <a href="#con-offsetminutes">OffsetMinutes</a> of int
    | <a href="#con-local">Local</a>
  type <a href="#type-utc_time">utc_time</a> = {
    <a href="#fld-utc_time.date">date</a> : CivilDate.t,
    <a href="#fld-utc_time.time">time</a> : TimeOfDay.t,
    <a href="#fld-utc_time.hasseconds">hasSeconds</a> : bool,
    <a href="#fld-utc_time.zone">zone</a> : zone
  }
  type <a href="#type-generalized_time">generalized_time</a> = {
    <a href="#fld-generalized_time.date">date</a> : CivilDate.t,
    <a href="#fld-generalized_time.time">time</a> : TimeOfDay.t,
    <a href="#fld-generalized_time.fracdigits">fracDigits</a> : string option,
    <a href="#fld-generalized_time.zone">zone</a> : zone
  }
  val <a href="#val-parseutctime">parseUtcTime</a> : Asn1Config.config -&gt; string -&gt; utc_time
  val <a href="#val-formatutctimeder">formatUtcTimeDer</a> : utc_time -&gt; string
  val <a href="#val-formatutctimeber">formatUtcTimeBer</a> : utc_time -&gt; string
  val <a href="#val-utctimefrominstant">utcTimeFromInstant</a> : DateTime.instant -&gt; utc_time
  val <a href="#val-utctimetoinstant">utcTimeToInstant</a> : utc_time -&gt; DateTime.instant
  val <a href="#val-parsegeneralizedtime">parseGeneralizedTime</a> : Asn1Config.config -&gt; string -&gt; generalized_time
  val <a href="#val-formatgeneralizedtimeder">formatGeneralizedTimeDer</a> : generalized_time -&gt; string
  val <a href="#val-formatgeneralizedtimeber">formatGeneralizedTimeBer</a> : generalized_time -&gt; string
  val <a href="#val-generalizedtimefrominstant">generalizedTimeFromInstant</a> : DateTime.instant -&gt; generalized_time
  val <a href="#val-generalizedtimetoinstant">generalizedTimeToInstant</a> : generalized_time -&gt; DateTime.instant option
  val <a href="#val-generalizedtimetoplain">generalizedTimeToPlain</a> : generalized_time -&gt; DateTime.plain
  val <a href="#val-parsedate">parseDate</a> : string -&gt; CivilDate.t
  val <a href="#val-formatdate">formatDate</a> : CivilDate.t -&gt; string
  val <a href="#val-parsetimeofday">parseTimeOfDay</a> : string -&gt; TimeOfDay.t
  val <a href="#val-formattimeofday">formatTimeOfDay</a> : TimeOfDay.t -&gt; string
  val <a href="#val-parsedatetime">parseDateTime</a> : string -&gt; DateTime.plain
  val <a href="#val-formatdatetime">formatDateTime</a> : DateTime.plain -&gt; string
  val <a href="#val-parseduration">parseDuration</a> : string -&gt; DateTime.duration
  val <a href="#val-formatduration">formatDuration</a> : DateTime.duration -&gt; string
  val <a href="#val-compareutctime">compareUtcTime</a> : utc_time * utc_time -&gt; order
  val <a href="#val-comparegeneralizedtime">compareGeneralizedTime</a> : generalized_time * generalized_time -&gt; order
end
</pre>

### <a name="type-zone"></a>`zone`

```sml
datatype zone =
    Utc
  | OffsetMinutes of int
  | Local
```

Time zone offset representation preserved for BER round-tripping.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-utc"></a>`Utc` |  | Trailing `Z` (required by DER/CER). |
| <a name="con-offsetminutes"></a>`OffsetMinutes` | `int` | Explicit `+/-HHMM` offset in minutes (BER only). |
| <a name="con-local"></a>`Local` |  | Floating local time with no zone designator (`GeneralizedTime` BER only). |

### <a name="type-utc_time"></a>`utc_time`

```sml
type utc_time = {
  date : CivilDate.t,
  time : TimeOfDay.t,
  hasSeconds : bool,
  zone : zone
}
```

Decoded `UTCTime` bridged to `lib/calendar`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-utc_time.date"></a>`date` | `CivilDate.t` |  |
| <a name="fld-utc_time.time"></a>`time` | `TimeOfDay.t` |  |
| <a name="fld-utc_time.hasseconds"></a>`hasSeconds` | `bool` |  |
| <a name="fld-utc_time.zone"></a>`zone` | `zone` |  |

### <a name="type-generalized_time"></a>`generalized_time`

```sml
type generalized_time = {
  date : CivilDate.t,
  time : TimeOfDay.t,
  fracDigits : string option,
  zone : zone
}
```

Decoded `GeneralizedTime` bridged to `lib/calendar`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-generalized_time.date"></a>`date` | `CivilDate.t` |  |
| <a name="fld-generalized_time.time"></a>`time` | `TimeOfDay.t` |  |
| <a name="fld-generalized_time.fracdigits"></a>`fracDigits` | `string option` | Preserves exact fractional precision beyond ns if any. |
| <a name="fld-generalized_time.zone"></a>`zone` | `zone` |  |

### <a name="val-parseutctime"></a>`parseUtcTime`

```sml
val parseUtcTime : Asn1Config.config -> string -> utc_time
```

`parseUtcTime cfg s` parses a `UTCTime` string under `cfg` (enforcing DER
seconds + `Z` when `rule = Der | Cer`, using `utcTimePivot` for 2-digit years).

**Raises** [`Asn1Pos.Asn1Error`](../sig/ASN1_POS.md#exn-asn1error) (`Content` or `Canonical`) on invalid syntax or date.

**Example** `CivilDate.toYmd (#date (Asn1Time.parseUtcTime Asn1Config.der "261212103000Z")) = {year = 2026, month = 12, day = 12}`

### <a name="val-formatutctimeder"></a>`formatUtcTimeDer`

```sml
val formatUtcTimeDer : utc_time -> string
```

`formatUtcTimeDer u` formats `u` in strict canonical DER `YYMMDDhhmmssZ` UTC form.

**Raises** [`Asn1Pos.Asn1Error`](../sig/ASN1_POS.md#exn-asn1error) (`Serialization`) if the UTC year falls outside 1950..2049.

### <a name="val-formatutctimeber"></a>`formatUtcTimeBer`

```sml
val formatUtcTimeBer : utc_time -> string
```

`formatUtcTimeBer u` formats `u` preserving `hasSeconds` and [`zone`](#type-zone).

### <a name="val-utctimefrominstant"></a>`utcTimeFromInstant`

```sml
val utcTimeFromInstant : DateTime.instant -> utc_time
```

`utcTimeFromInstant inst` constructs a canonical UTC [`utc_time`](#type-utc_time) from a [`DateTime.instant`](../../calendar/sig/DATE_TIME.md#type-instant).

### <a name="val-utctimetoinstant"></a>`utcTimeToInstant`

```sml
val utcTimeToInstant : utc_time -> DateTime.instant
```

`utcTimeToInstant u` converts `u` to an exact `lib/calendar` [`DateTime.instant`](../../calendar/sig/DATE_TIME.md#type-instant).

### <a name="val-parsegeneralizedtime"></a>`parseGeneralizedTime`

```sml
val parseGeneralizedTime : Asn1Config.config -> string -> generalized_time
```

`parseGeneralizedTime cfg s` parses a `GeneralizedTime` string under `cfg`
(enforcing DER `YYYYMMDDhhmmss[.f...]Z` with no trailing fractional zeros).

**Raises** [`Asn1Pos.Asn1Error`](../sig/ASN1_POS.md#exn-asn1error) (`Content` or `Canonical`) on invalid syntax or non-DER form.

### <a name="val-formatgeneralizedtimeder"></a>`formatGeneralizedTimeDer`

```sml
val formatGeneralizedTimeDer : generalized_time -> string
```

`formatGeneralizedTimeDer g` formats `g` in strict canonical DER `YYYYMMDDhhmmss[.f...]Z`.

**Raises** [`Asn1Pos.Asn1Error`](../sig/ASN1_POS.md#exn-asn1error) (`Serialization`) if `zone = Local` or year outside `0000..9999`.

### <a name="val-formatgeneralizedtimeber"></a>`formatGeneralizedTimeBer`

```sml
val formatGeneralizedTimeBer : generalized_time -> string
```

`formatGeneralizedTimeBer g` formats `g` preserving [`zone`](#type-zone) and precision.

### <a name="val-generalizedtimefrominstant"></a>`generalizedTimeFromInstant`

```sml
val generalizedTimeFromInstant : DateTime.instant -> generalized_time
```

`generalizedTimeFromInstant inst` constructs a canonical UTC [`generalized_time`](#type-generalized_time).

### <a name="val-generalizedtimetoinstant"></a>`generalizedTimeToInstant`

```sml
val generalizedTimeToInstant : generalized_time -> DateTime.instant option
```

`generalizedTimeToInstant g` converts `g` to `SOME instant`, or `NONE` if `zone = Local`.

### <a name="val-generalizedtimetoplain"></a>`generalizedTimeToPlain`

```sml
val generalizedTimeToPlain : generalized_time -> DateTime.plain
```

`generalizedTimeToPlain g` projects the wall-clock [`DateTime.plain`](../../calendar/sig/DATE_TIME.md#type-plain) of `g`.

## ITU-T X.680:2008+ ISO 8601 Temporal Types (tags 14, 31-34)

### <a name="val-parsedate"></a>`parseDate`

```sml
val parseDate : string -> CivilDate.t
```

`parseDate s` parses an X.680 [`DATE`](../../basis/sig/DATE.md) (`YYYY-MM-DD`) into [`CivilDate.t`](../../calendar/sig/CIVIL_DATE.md#type-t).

**Raises** [`Asn1Pos.Asn1Error`](../sig/ASN1_POS.md#exn-asn1error) (`Content`) on invalid syntax or date.

### <a name="val-formatdate"></a>`formatDate`

```sml
val formatDate : CivilDate.t -> string
```

`formatDate d` formats `d` as X.680 [`DATE`](../../basis/sig/DATE.md) (`YYYY-MM-DD`).

### <a name="val-parsetimeofday"></a>`parseTimeOfDay`

```sml
val parseTimeOfDay : string -> TimeOfDay.t
```

`parseTimeOfDay s` parses an X.680 `TIME-OF-DAY` (`HH:MM:SS[.fff]`) into [`TimeOfDay.t`](../../calendar/sig/TIME_OF_DAY.md#type-t).

**Raises** [`Asn1Pos.Asn1Error`](../sig/ASN1_POS.md#exn-asn1error) (`Content`) on invalid syntax or time.

### <a name="val-formattimeofday"></a>`formatTimeOfDay`

```sml
val formatTimeOfDay : TimeOfDay.t -> string
```

`formatTimeOfDay t` formats `t` as X.680 `TIME-OF-DAY`.

### <a name="val-parsedatetime"></a>`parseDateTime`

```sml
val parseDateTime : string -> DateTime.plain
```

`parseDateTime s` parses an X.680 `DATE-TIME` (`YYYY-MM-DDTHH:MM:SS[.fff]`) into [`DateTime.plain`](../../calendar/sig/DATE_TIME.md#type-plain).

**Raises** [`Asn1Pos.Asn1Error`](../sig/ASN1_POS.md#exn-asn1error) (`Content`) on invalid syntax.

### <a name="val-formatdatetime"></a>`formatDateTime`

```sml
val formatDateTime : DateTime.plain -> string
```

`formatDateTime p` formats `p` as X.680 `DATE-TIME`.

### <a name="val-parseduration"></a>`parseDuration`

```sml
val parseDuration : string -> DateTime.duration
```

`parseDuration s` parses an X.680 `DURATION` (ISO 8601 `P...`) into [`DateTime.duration`](../../calendar/sig/DATE_TIME.md#type-duration).

**Raises** [`Asn1Pos.Asn1Error`](../sig/ASN1_POS.md#exn-asn1error) (`Content`) on invalid duration syntax.

### <a name="val-formatduration"></a>`formatDuration`

```sml
val formatDuration : DateTime.duration -> string
```

`formatDuration d` formats `d` as ISO 8601 `DURATION`.

### <a name="val-compareutctime"></a>`compareUtcTime`

```sml
val compareUtcTime : utc_time * utc_time -> order
```

`compareUtcTime (a, b)` orders two [`utc_time`](#type-utc_time) values chronologically.

### <a name="val-comparegeneralizedtime"></a>`compareGeneralizedTime`

```sml
val compareGeneralizedTime : generalized_time * generalized_time -> order
```

`compareGeneralizedTime (a, b)` orders two [`generalized_time`](#type-generalized_time) values deterministically.

---

<sub>Generated by runedoc from lib/asn1/asn1\_time\_sig.sml; do not edit.</sub>
