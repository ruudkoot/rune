# signature ARCHIVE_TIME

[Archive foundations](../README.md) &rsaquo; Compression and archives &rsaquo; **ARCHIVE_TIME**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 9 of 9 entries documented |
| Tests | not listed |
| Source | [lib/archive/archive\_time\_sig.sml](../../../../lib/archive/archive_time_sig.sml) |

## Synopsis

```sml
signature ARCHIVE_TIME
structure ArchiveTime :> ARCHIVE_TIME
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ArchiveTime`](../str/ArchiveTime.md) | Archive timestamp codecs bridging MS-DOS, NTFS FILETIME, and unsigned 32-bit Unix epoch seconds to `lib/calendar`. | [lib/archive/archive\_time.sml](../../../../lib/archive/archive_time.sml) |

Archive timestamp codecs bridging MS-DOS 16/32-bit timestamps, Windows
NTFS 100-ns FILETIME ticks, and unsigned 32-bit Unix epoch seconds directly
to `lib/calendar`.

## Interface

<pre>
signature ARCHIVE_TIME =
sig
  val <a href="#val-dosepoch">dosEpoch</a> : DateTime.plain
  val <a href="#val-decodedosdatetime">decodeDosDateTime</a> : {<a href="#fld-decodedosdatetime.dosdate">dosDate</a> : int, <a href="#fld-decodedosdatetime.dostime">dosTime</a> : int} -&gt; DateTime.plain
  val <a href="#val-encodedosdatetime">encodeDosDateTime</a> : DateTime.plain -&gt; {<a href="#fld-encodedosdatetime.dosdate">dosDate</a> : int, <a href="#fld-encodedosdatetime.dostime">dosTime</a> : int}
  val <a href="#val-decodedospacked32">decodeDosPacked32</a> : Word32.word -&gt; DateTime.plain option
  val <a href="#val-encodedospacked32">encodeDosPacked32</a> : DateTime.plain -&gt; Word32.word
  val <a href="#val-ntfstickstoinstant">ntfsTicksToInstant</a> : IntInf.int -&gt; DateTime.instant
  val <a href="#val-instanttontfsticks">instantToNtfsTicks</a> : DateTime.instant -&gt; IntInf.int
  val <a href="#val-unixu32toinstant">unixU32ToInstant</a> : Word32.word -&gt; DateTime.instant option
  val <a href="#val-instanttounixu32">instantToUnixU32</a> : DateTime.instant -&gt; Word32.word
end
</pre>

### <a name="val-dosepoch"></a>`dosEpoch`

```sml
val dosEpoch : DateTime.plain
```

MS-DOS epoch `1980-01-01 00:00:00`.

### <a name="val-decodedosdatetime"></a>`decodeDosDateTime`

```sml
val decodeDosDateTime : {dosDate : int, dosTime : int} -> DateTime.plain
```

`decodeDosDateTime {dosDate, dosTime}` decodes MS-DOS 16-bit date and time to [`DateTime.plain`](../../calendar/sig/DATE_TIME.md#type-plain) (clamping invalid calendar fields safely).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decodedosdatetime.dosdate"></a>`dosDate` | `int` |  |
| <a name="fld-decodedosdatetime.dostime"></a>`dosTime` | `int` |  |

### <a name="val-encodedosdatetime"></a>`encodeDosDateTime`

```sml
val encodeDosDateTime : DateTime.plain -> {dosDate : int, dosTime : int}
```

`encodeDosDateTime plain` packs `plain` into `{dosDate, dosTime}`, clamping to `1980-01-01 00:00:00 .. 2107-12-31 23:59:58`.

**Example** `decodeDosDateTime (encodeDosDateTime dosEpoch) = dosEpoch`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encodedosdatetime.dosdate"></a>`dosDate` | `int` |  |
| <a name="fld-encodedosdatetime.dostime"></a>`dosTime` | `int` |  |

### <a name="val-decodedospacked32"></a>`decodeDosPacked32`

```sml
val decodeDosPacked32 : Word32.word -> DateTime.plain option
```

`decodeDosPacked32 w` unpacks an ARJ/DOS 32-bit timestamp `(dosDate << 16) | dosTime` (returning `NONE` when `w = 0w0`).

### <a name="val-encodedospacked32"></a>`encodeDosPacked32`

```sml
val encodeDosPacked32 : DateTime.plain -> Word32.word
```

`encodeDosPacked32 plain` packs `plain` into a 32-bit ARJ/DOS timestamp `(dosDate << 16) | dosTime`.

**Example** `decodeDosPacked32 (encodeDosPacked32 dosEpoch) = SOME dosEpoch`

### <a name="val-ntfstickstoinstant"></a>`ntfsTicksToInstant`

```sml
val ntfsTicksToInstant : IntInf.int -> DateTime.instant
```

`ntfsTicksToInstant ticks` converts Windows FILETIME 100-ns ticks since `1601-01-01T00:00:00Z` to [`DateTime.instant`](../../calendar/sig/DATE_TIME.md#type-instant).

### <a name="val-instanttontfsticks"></a>`instantToNtfsTicks`

```sml
val instantToNtfsTicks : DateTime.instant -> IntInf.int
```

`instantToNtfsTicks inst` converts [`DateTime.instant`](../../calendar/sig/DATE_TIME.md#type-instant) to Windows FILETIME 100-ns ticks.

**Example** `ntfsTicksToInstant (instantToNtfsTicks DateTime.unixEpochInstant) = DateTime.unixEpochInstant`

### <a name="val-unixu32toinstant"></a>`unixU32ToInstant`

```sml
val unixU32ToInstant : Word32.word -> DateTime.instant option
```

`unixU32ToInstant w` converts an unsigned 32-bit Unix epoch second value (`0..4294967295`, `1970..2106`) to [`DateTime.instant`](../../calendar/sig/DATE_TIME.md#type-instant) (returning `NONE` for `0w0`).

### <a name="val-instanttounixu32"></a>`instantToUnixU32`

```sml
val instantToUnixU32 : DateTime.instant -> Word32.word
```

`instantToUnixU32 inst` converts [`DateTime.instant`](../../calendar/sig/DATE_TIME.md#type-instant) to unsigned 32-bit Unix epoch seconds (clamped to `0..0xFFFFFFFF`).

**Example** `unixU32ToInstant (instantToUnixU32 (DateTime.instantFromEpochSeconds (IntInf.fromInt 1234567890, 0))) = SOME (DateTime.instantFromEpochSeconds (IntInf.fromInt 1234567890, 0))`

---

<sub>Generated by runedoc from lib/archive/archive\_time\_sig.sml; do not edit.</sub>
