# signature ARCHIVE_LIMITS

[Archive foundations](../README.md) &rsaquo; Compression and archives &rsaquo; **ARCHIVE_LIMITS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 16 of 16 entries documented |
| Tests | not listed |
| Source | [lib/archive/archive\_limits\_sig.sml](../../../../lib/archive/archive_limits_sig.sml) |

## Synopsis

```sml
signature ARCHIVE_LIMITS
structure ArchiveLimits :> ARCHIVE_LIMITS
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ArchiveLimits`](../str/ArchiveLimits.md) | Shared resource and security limits presets and quota validators for Rune archive libraries. | [lib/archive/archive\_limits.sml](../../../../lib/archive/archive_limits.sml) |

Shared resource and security limits presets and quota validators for
Rune archive libraries.

## Interface

<pre>
signature ARCHIVE_LIMITS =
sig
  type <a href="#type-base_limits">base_limits</a> = {
    <a href="#fld-base_limits.maxentries">maxEntries</a> : int option,
    <a href="#fld-base_limits.maxentryuncompressed">maxEntryUncompressed</a> : IntInf.int option,
    <a href="#fld-base_limits.maxtotaluncompressed">maxTotalUncompressed</a> : IntInf.int option,
    <a href="#fld-base_limits.maxcompressionratio">maxCompressionRatio</a> : int option,
    <a href="#fld-base_limits.ratiominbytes">ratioMinBytes</a> : IntInf.int,
    <a href="#fld-base_limits.allowprefixbytes">allowPrefixBytes</a> : bool,
    <a href="#fld-base_limits.allowtrailingbytes">allowTrailingBytes</a> : bool,
    <a href="#fld-base_limits.allowduplicatenames">allowDuplicateNames</a> : bool
  }
  val <a href="#val-onekib">oneKiB</a> : IntInf.int
  val <a href="#val-onemib">oneMiB</a> : IntInf.int
  val <a href="#val-sixteenmib">sixteenMiB</a> : IntInf.int
  val <a href="#val-sixtyfourmib">sixtyFourMiB</a> : IntInf.int
  val <a href="#val-twofiftysixmib">twoFiftySixMiB</a> : IntInf.int
  val <a href="#val-onegib">oneGiB</a> : IntInf.int
  val <a href="#val-fourgib">fourGiB</a> : IntInf.int
  val <a href="#val-defaultbaselimits">defaultBaseLimits</a> : base_limits
  val <a href="#val-strictbaselimits">strictBaseLimits</a> : base_limits
  val <a href="#val-lenientbaselimits">lenientBaseLimits</a> : base_limits
  val <a href="#val-isratioexceeded">isRatioExceeded</a> : {
    <a href="#fld-isratioexceeded.maxratio">maxRatio</a> : int option,
    <a href="#fld-isratioexceeded.ratiominbytes">ratioMinBytes</a> : IntInf.int,
    <a href="#fld-isratioexceeded.compressed">compressed</a> : IntInf.int,
    <a href="#fld-isratioexceeded.uncompressed">uncompressed</a> : IntInf.int
  } -&gt; bool
  val <a href="#val-checkentrycount">checkEntryCount</a> : {
    <a href="#fld-checkentrycount.maxentries">maxEntries</a> : int option,
    <a href="#fld-checkentrycount.count">count</a> : int,
    <a href="#fld-checkentrycount.onexceeded">onExceeded</a> : string -&gt; 'a
  } -&gt; unit
  val <a href="#val-checkentrysize">checkEntrySize</a> : {
    <a href="#fld-checkentrysize.maxentryuncompressed">maxEntryUncompressed</a> : IntInf.int option,
    <a href="#fld-checkentrysize.size">size</a> : IntInf.int,
    <a href="#fld-checkentrysize.onexceeded">onExceeded</a> : string -&gt; 'a
  } -&gt; unit
  val <a href="#val-checktotalsize">checkTotalSize</a> : {
    <a href="#fld-checktotalsize.maxtotaluncompressed">maxTotalUncompressed</a> : IntInf.int option,
    <a href="#fld-checktotalsize.total">total</a> : IntInf.int,
    <a href="#fld-checktotalsize.onexceeded">onExceeded</a> : string -&gt; 'a
  } -&gt; unit
  val <a href="#val-checkcompressionratio">checkCompressionRatio</a> : {
    <a href="#fld-checkcompressionratio.maxratio">maxRatio</a> : int option,
    <a href="#fld-checkcompressionratio.ratiominbytes">ratioMinBytes</a> : IntInf.int,
    <a href="#fld-checkcompressionratio.compressed">compressed</a> : IntInf.int,
    <a href="#fld-checkcompressionratio.uncompressed">uncompressed</a> : IntInf.int,
    <a href="#fld-checkcompressionratio.onexceeded">onExceeded</a> : string -&gt; 'a
  } -&gt; unit
end
</pre>

### <a name="type-base_limits"></a>`base_limits`

```sml
type base_limits = {
  maxEntries : int option,
  maxEntryUncompressed : IntInf.int option,
  maxTotalUncompressed : IntInf.int option,
  maxCompressionRatio : int option,
  ratioMinBytes : IntInf.int,
  allowPrefixBytes : bool,
  allowTrailingBytes : bool,
  allowDuplicateNames : bool
}
```

Core resource and policy limits shared across ZIP, ARJ, LHA, 7z, and TAR.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-base_limits.maxentries"></a>`maxEntries` | `int option` |  |
| <a name="fld-base_limits.maxentryuncompressed"></a>`maxEntryUncompressed` | `IntInf.int option` |  |
| <a name="fld-base_limits.maxtotaluncompressed"></a>`maxTotalUncompressed` | `IntInf.int option` |  |
| <a name="fld-base_limits.maxcompressionratio"></a>`maxCompressionRatio` | `int option` |  |
| <a name="fld-base_limits.ratiominbytes"></a>`ratioMinBytes` | `IntInf.int` |  |
| <a name="fld-base_limits.allowprefixbytes"></a>`allowPrefixBytes` | `bool` |  |
| <a name="fld-base_limits.allowtrailingbytes"></a>`allowTrailingBytes` | `bool` |  |
| <a name="fld-base_limits.allowduplicatenames"></a>`allowDuplicateNames` | `bool` |  |

### <a name="val-onekib"></a>`oneKiB`

```sml
val oneKiB : IntInf.int
```

`1 KiB` (`1024` bytes).

### <a name="val-onemib"></a>`oneMiB`

```sml
val oneMiB : IntInf.int
```

`1 MiB` (`1048576` bytes).

### <a name="val-sixteenmib"></a>`sixteenMiB`

```sml
val sixteenMiB : IntInf.int
```

`16 MiB`.

### <a name="val-sixtyfourmib"></a>`sixtyFourMiB`

```sml
val sixtyFourMiB : IntInf.int
```

`64 MiB`.

### <a name="val-twofiftysixmib"></a>`twoFiftySixMiB`

```sml
val twoFiftySixMiB : IntInf.int
```

`256 MiB`.

### <a name="val-onegib"></a>`oneGiB`

```sml
val oneGiB : IntInf.int
```

`1 GiB`.

### <a name="val-fourgib"></a>`fourGiB`

```sml
val fourGiB : IntInf.int
```

`4 GiB`.

### <a name="val-defaultbaselimits"></a>`defaultBaseLimits`

```sml
val defaultBaseLimits : base_limits
```

Safe general-purpose baseline limits (`256 MiB` entry, `1 GiB` total, ratio `100:1` over `1 MiB`).

### <a name="val-strictbaselimits"></a>`strictBaseLimits`

```sml
val strictBaseLimits : base_limits
```

Strict limits forbidding SFX prefix bytes, trailing bytes, and duplicate names.

### <a name="val-lenientbaselimits"></a>`lenientBaseLimits`

```sml
val lenientBaseLimits : base_limits
```

Lenient recovery limits permitting SFX prefix, trailing bytes, and duplicate names with higher quotas.

### <a name="val-isratioexceeded"></a>`isRatioExceeded`

```sml
val isRatioExceeded : {
  maxRatio : int option,
  ratioMinBytes : IntInf.int,
  compressed : IntInf.int,
  uncompressed : IntInf.int
} -> bool
```

`isRatioExceeded {maxRatio, ratioMinBytes, compressed, uncompressed}` tests
whether decompression ratio exceeds `maxRatio`.

Returns `true` when `uncompressed > ratioMinBytes` and
`uncompressed > maxRatio * max (1, compressed)`.

**Example** `isRatioExceeded {maxRatio = SOME 100, ratioMinBytes = oneMiB, compressed = IntInf.fromInt 10, uncompressed = sixteenMiB}`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-isratioexceeded.maxratio"></a>`maxRatio` | `int option` |  |
| <a name="fld-isratioexceeded.ratiominbytes"></a>`ratioMinBytes` | `IntInf.int` |  |
| <a name="fld-isratioexceeded.compressed"></a>`compressed` | `IntInf.int` |  |
| <a name="fld-isratioexceeded.uncompressed"></a>`uncompressed` | `IntInf.int` |  |

### <a name="val-checkentrycount"></a>`checkEntryCount`

```sml
val checkEntryCount : {
  maxEntries : int option,
  count : int,
  onExceeded : string -> 'a
} -> unit
```

`checkEntryCount {maxEntries, count, onExceeded}` invokes `onExceeded` if `count < 0` or `count` exceeds `maxEntries`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-checkentrycount.maxentries"></a>`maxEntries` | `int option` |  |
| <a name="fld-checkentrycount.count"></a>`count` | `int` |  |
| <a name="fld-checkentrycount.onexceeded"></a>`onExceeded` | `string -> 'a` |  |

### <a name="val-checkentrysize"></a>`checkEntrySize`

```sml
val checkEntrySize : {
  maxEntryUncompressed : IntInf.int option,
  size : IntInf.int,
  onExceeded : string -> 'a
} -> unit
```

`checkEntrySize {maxEntryUncompressed, size, onExceeded}` invokes `onExceeded` if `size < 0` or `size > maxEntryUncompressed`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-checkentrysize.maxentryuncompressed"></a>`maxEntryUncompressed` | `IntInf.int option` |  |
| <a name="fld-checkentrysize.size"></a>`size` | `IntInf.int` |  |
| <a name="fld-checkentrysize.onexceeded"></a>`onExceeded` | `string -> 'a` |  |

### <a name="val-checktotalsize"></a>`checkTotalSize`

```sml
val checkTotalSize : {
  maxTotalUncompressed : IntInf.int option,
  total : IntInf.int,
  onExceeded : string -> 'a
} -> unit
```

`checkTotalSize {maxTotalUncompressed, total, onExceeded}` invokes `onExceeded` if `total < 0` or `total > maxTotalUncompressed`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-checktotalsize.maxtotaluncompressed"></a>`maxTotalUncompressed` | `IntInf.int option` |  |
| <a name="fld-checktotalsize.total"></a>`total` | `IntInf.int` |  |
| <a name="fld-checktotalsize.onexceeded"></a>`onExceeded` | `string -> 'a` |  |

### <a name="val-checkcompressionratio"></a>`checkCompressionRatio`

```sml
val checkCompressionRatio : {
  maxRatio : int option,
  ratioMinBytes : IntInf.int,
  compressed : IntInf.int,
  uncompressed : IntInf.int,
  onExceeded : string -> 'a
} -> unit
```

`checkCompressionRatio {maxRatio, ratioMinBytes, compressed, uncompressed, onExceeded}` invokes `onExceeded` if [`isRatioExceeded`](#val-isratioexceeded) holds.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-checkcompressionratio.maxratio"></a>`maxRatio` | `int option` |  |
| <a name="fld-checkcompressionratio.ratiominbytes"></a>`ratioMinBytes` | `IntInf.int` |  |
| <a name="fld-checkcompressionratio.compressed"></a>`compressed` | `IntInf.int` |  |
| <a name="fld-checkcompressionratio.uncompressed"></a>`uncompressed` | `IntInf.int` |  |
| <a name="fld-checkcompressionratio.onexceeded"></a>`onExceeded` | `string -> 'a` |  |

---

<sub>Generated by runedoc from lib/archive/archive\_limits\_sig.sml; do not edit.</sub>
