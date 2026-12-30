# signature EXIF

[Exif Metadata](../README.md) &rsaquo; Graphics &rsaquo; **EXIF**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 31 of 31 entries documented |
| Tests | not listed |
| Source | [lib/exif/exif\_sig.sml](../../../../lib/exif/exif_sig.sml) |

## Synopsis

```sml
signature EXIF
structure Exif :> EXIF
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Exif`](../str/Exif.md) |  | [lib/exif/exif.sml](../../../../lib/exif/exif.sml) |

TIFF 6.0 and Exif 2.32 IFD metadata reader and writer shared by PNG-3 eXIf
chunks and JPEG APP1 Exif segments.

Parses and serializes little-endian ('II') and big-endian ('MM') TIFF
directory hierarchies (IFD0, IFD1, ExifIFD 0x8769, GPSIFD 0x8825, and
InteropIFD 0xA005) across all ten TIFF 6.0 field types with cyclic-offset
and entry-count guards.

## Contents

[Types](#types) &middot;
[Parsing and serialization](#parsing-and-serialization) &middot;
[Inspection and editing](#inspection-and-editing) &middot;
[Common camera and geometry tag helpers](#common-camera-and-geometry-tag-helpers) &middot;
[GPS WGS84 coordinate helpers](#gps-wgs84-coordinate-helpers) &middot;
[Shared TIFF 6.0 Field Codecs (used by \`lib/tiff\`)](#shared-tiff-60-field-codecs-used-by-libtiff)

## Interface

<pre>
signature EXIF =
sig
  type <a href="#type-t">t</a>
  datatype <a href="#type-byte_order">byte_order</a> = datatype Binary.order
  datatype <a href="#type-ifd_kind">ifd_kind</a> =
      <a href="#con-ifd0">Ifd0</a>
    | <a href="#con-ifd1">Ifd1</a>
    | <a href="#con-exififd">ExifIfd</a>
    | <a href="#con-gpsifd">GpsIfd</a>
    | <a href="#con-interopifd">InteropIfd</a>
  datatype <a href="#type-value">value</a> =
      <a href="#con-bytes">Bytes</a> of Word8Vector.vector
    | <a href="#con-ascii">Ascii</a> of string
    | <a href="#con-shorts">Shorts</a> of int vector
    | <a href="#con-longs">Longs</a> of Word32.word vector
    | <a href="#con-rationals">Rationals</a> of (Word32.word * Word32.word) vector
    | <a href="#con-sbytes">SBytes</a> of int vector
    | <a href="#con-undefined">Undefined</a> of Word8Vector.vector
    | <a href="#con-sshorts">SShorts</a> of int vector
    | <a href="#con-slongs">SLongs</a> of Int32.int vector
    | <a href="#con-srationals">SRationals</a> of (Int32.int * Int32.int) vector
  type <a href="#type-entry">entry</a> = {<a href="#fld-entry.ifd">ifd</a> : ifd_kind, <a href="#fld-entry.tag">tag</a> : int, <a href="#fld-entry.value">value</a> : value}
  datatype <a href="#type-error_code">error_code</a> =
      <a href="#con-invalidheader">InvalidHeader</a>
    | <a href="#con-invalidbyteorder">InvalidByteOrder</a>
    | <a href="#con-invalidoffset">InvalidOffset</a>
    | <a href="#con-cyclicifd">CyclicIfd</a>
    | <a href="#con-limitexceeded">LimitExceeded</a>
    | <a href="#con-truncateddata">TruncatedData</a>
    | <a href="#con-invalidapp1prefix">InvalidApp1Prefix</a>
  exception <a href="#exn-exiferror">ExifError</a> of {<a href="#fld-exiferror.code">code</a> : error_code, <a href="#fld-exiferror.offset">offset</a> : int option, <a href="#fld-exiferror.message">message</a> : string}
  val <a href="#val-empty">empty</a> : t
  val <a href="#val-parse">parse</a> : Word8Vector.vector -&gt; t
  val <a href="#val-parseapp1">parseApp1</a> : Word8Vector.vector -&gt; t
  val <a href="#val-tobytes">toBytes</a> : byte_order -&gt; t -&gt; Word8Vector.vector
  val <a href="#val-toapp1bytes">toApp1Bytes</a> : byte_order -&gt; t -&gt; Word8Vector.vector
  val <a href="#val-byteorder">byteOrder</a> : t -&gt; byte_order
  val <a href="#val-entries">entries</a> : t -&gt; entry list
  val <a href="#val-lookup">lookup</a> : t * ifd_kind * int -&gt; value option
  val <a href="#val-set">set</a> : t * entry -&gt; t
  val <a href="#val-remove">remove</a> : t * ifd_kind * int -&gt; t
  val <a href="#val-orientation">orientation</a> : t -&gt; int option
  val <a href="#val-setorientation">setOrientation</a> : t * int -&gt; t
  val <a href="#val-dpi">dpi</a> : t -&gt; {<a href="#fld-dpi.x">x</a> : real, <a href="#fld-dpi.y">y</a> : real} option
  val <a href="#val-setdpi">setDpi</a> : t * {<a href="#fld-setdpi.x">x</a> : real, <a href="#fld-setdpi.y">y</a> : real} -&gt; t
  val <a href="#val-datetimeoriginal">dateTimeOriginal</a> : t -&gt; string option
  val <a href="#val-make">make</a> : t -&gt; string option
  val <a href="#val-model">model</a> : t -&gt; string option
  val <a href="#val-software">software</a> : t -&gt; string option
  type <a href="#type-gps_coord">gps_coord</a> = {
    <a href="#fld-gps_coord.latdeg">latDeg</a> : real,
    <a href="#fld-gps_coord.londeg">lonDeg</a> : real,
    <a href="#fld-gps_coord.altmeters">altMeters</a> : real option
  }
  val <a href="#val-gpscoord">gpsCoord</a> : t -&gt; gps_coord option
  val <a href="#val-setgpscoord">setGpsCoord</a> : t * gps_coord -&gt; t
  val <a href="#val-fieldtypesize">fieldTypeSize</a> : int -&gt; int option
  val <a href="#val-decodefield">decodeField</a> : byte_order -&gt; {<a href="#fld-decodefield.fieldtype">fieldType</a> : int, <a href="#fld-decodefield.count">count</a> : int, <a href="#fld-decodefield.bytes">bytes</a> : Word8Vector.vector, <a href="#fld-decodefield.offset">offset</a> : int} -&gt; value option
  val <a href="#val-encodefield">encodeField</a> : byte_order -&gt; value -&gt; {<a href="#fld-encodefield.fieldtype">fieldType</a> : int, <a href="#fld-encodefield.count">count</a> : int, <a href="#fld-encodefield.bytes">bytes</a> : Word8Vector.vector}
end
</pre>

## Types

### <a name="type-t"></a>`t`

```sml
type t
```

An immutable collection of TIFF/Exif metadata entries and its byte order.

### <a name="type-byte_order"></a>`byte_order`

```sml
datatype byte_order = datatype Binary.order
```

Byte order of a serialized TIFF/Exif payload (aliased to [`Binary.order`](../../binary/sig/BINARY.md#type-order)).

### <a name="type-ifd_kind"></a>`ifd_kind`

```sml
datatype ifd_kind =
    Ifd0
  | Ifd1
  | ExifIfd
  | GpsIfd
  | InteropIfd
```

Image File Directory (IFD) in which a metadata entry resides.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-ifd0"></a>`Ifd0` |  | Primary image IFD (TIFF IFD0). |
| <a name="con-ifd1"></a>`Ifd1` |  | Optional thumbnail IFD linked from IFD0's next-IFD offset. |
| <a name="con-exififd"></a>`ExifIfd` |  | Exif private sub-IFD referenced by IFD0 tag 0x8769. |
| <a name="con-gpsifd"></a>`GpsIfd` |  | GPS info sub-IFD referenced by IFD0 tag 0x8825. |
| <a name="con-interopifd"></a>`InteropIfd` |  | Interoperability sub-IFD referenced by ExifIFD tag 0xA005. |

### <a name="type-value"></a>`value`

```sml
datatype value =
    Bytes of Word8Vector.vector
  | Ascii of string
  | Shorts of int vector
  | Longs of Word32.word vector
  | Rationals of (Word32.word * Word32.word) vector
  | SBytes of int vector
  | Undefined of Word8Vector.vector
  | SShorts of int vector
  | SLongs of Int32.int vector
  | SRationals of (Int32.int * Int32.int) vector
```

Typed TIFF 6.0 field payload covering field types 1 through 10.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-bytes"></a>`Bytes` | `Word8Vector.vector` | Type 1: unsigned 8-bit bytes. |
| <a name="con-ascii"></a>`Ascii` | `string` | Type 2: ASCII string (trailing NULs trimmed on read, one NUL appended on write). |
| <a name="con-shorts"></a>`Shorts` | `int vector` | Type 3: unsigned 16-bit integers (`0..65535`). |
| <a name="con-longs"></a>`Longs` | `Word32.word vector` | Type 4: unsigned 32-bit integers. |
| <a name="con-rationals"></a>`Rationals` | `(Word32.word * Word32.word) vector` | Type 5: unsigned `(numerator, denominator)` rational pairs. |
| <a name="con-sbytes"></a>`SBytes` | `int vector` | Type 6: signed 8-bit integers (`~128..127`). |
| <a name="con-undefined"></a>`Undefined` | `Word8Vector.vector` | Type 7: raw uninterpreted bytes. |
| <a name="con-sshorts"></a>`SShorts` | `int vector` | Type 8: signed 16-bit integers (`~32768..32767`). |
| <a name="con-slongs"></a>`SLongs` | `Int32.int vector` | Type 9: signed 32-bit integers. |
| <a name="con-srationals"></a>`SRationals` | `(Int32.int * Int32.int) vector` | Type 10: signed `(numerator, denominator)` rational pairs. |

### <a name="type-entry"></a>`entry`

```sml
type entry = {ifd : ifd_kind, tag : int, value : value}
```

A tagged metadata entry identifying its `ifd`, 16-bit `tag`, and [`value`](#type-value).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-entry.ifd"></a>`ifd` | `ifd_kind` |  |
| <a name="fld-entry.tag"></a>`tag` | `int` |  |
| <a name="fld-entry.value"></a>`value` | `value` |  |

### <a name="type-error_code"></a>`error_code`

```sml
datatype error_code =
    InvalidHeader
  | InvalidByteOrder
  | InvalidOffset
  | CyclicIfd
  | LimitExceeded
  | TruncatedData
  | InvalidApp1Prefix
```

Category of a failure reported through [`ExifError`](#exn-exiferror).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-invalidheader"></a>`InvalidHeader` |  | Invalid TIFF magic number, invalid tag, or out-of-range field argument. |
| <a name="con-invalidbyteorder"></a>`InvalidByteOrder` |  | TIFF byte-order mark is neither 'II' (0x4949) nor 'MM' (0x4D4D). |
| <a name="con-invalidoffset"></a>`InvalidOffset` |  | IFD or out-of-line data offset lies outside the TIFF payload. |
| <a name="con-cyclicifd"></a>`CyclicIfd` |  | An IFD link or sub-IFD pointer forms a loop to an already visited IFD. |
| <a name="con-limitexceeded"></a>`LimitExceeded` |  | Total IFD entry count (4096), IFD count (1024), or decoded byte budget exceeded. |
| <a name="con-truncateddata"></a>`TruncatedData` |  | Payload ends before a header, IFD directory, or field value completes. |
| <a name="con-invalidapp1prefix"></a>`InvalidApp1Prefix` |  | JPEG APP1 payload does not begin with the 6-byte "Exif\\000\\000" prefix. |

### <a name="exn-exiferror"></a>`ExifError`

```sml
exception ExifError of {code : error_code, offset : int option, message : string}
```

Raised on malformed TIFF/Exif input, security-limit violations, or invalid
tag arguments.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-exiferror.code"></a>`code` | `error_code` |  |
| <a name="fld-exiferror.offset"></a>`offset` | `int option` |  |
| <a name="fld-exiferror.message"></a>`message` | `string` |  |

## Parsing and serialization

### <a name="val-empty"></a>`empty`

```sml
val empty : t
```

An empty metadata set with default `LittleEndian` byte order.

**Example** `entries empty = [] andalso byteOrder empty = LittleEndian`

### <a name="val-parse"></a>`parse`

```sml
val parse : Word8Vector.vector -> t
```

`parse bytes` parses a raw TIFF 6.0 / Exif payload starting with `'II'` or
`'MM'`.

Validates the 8-byte header, traverses [`Ifd0`](#con-ifd0), optional [`Ifd1`](#con-ifd1), [`ExifIfd`](#con-exififd)
(`0x8769`), [`GpsIfd`](#con-gpsifd) (`0x8825`), and [`InteropIfd`](#con-interopifd) (`0xA005`), checks all
offsets without overflow, detects IFD cycles, and caps total entries at
4096\. Sub-IFD pointer tags that are followed are omitted from [`entries`](#val-entries).

**Raises** [`ExifError`](#exn-exiferror) if the header, byte order, offsets, or data are
malformed, cyclic, truncated, or exceed 4096 entries.

**Example** `entries (parse (toBytes LittleEndian empty)) = []`

### <a name="val-parseapp1"></a>`parseApp1`

```sml
val parseApp1 : Word8Vector.vector -> t
```

`parseApp1 bytes` strips the 6-byte JPEG APP1 `"Exif\000\000"` prefix and
parses the embedded TIFF payload.

**Raises** [`ExifError`](#exn-exiferror) with [`InvalidApp1Prefix`](#con-invalidapp1prefix) if `bytes` does not start with
`"Exif\000\000"`, or any error raised by [`parse`](#val-parse).

**Example** `byteOrder (parseApp1 (toApp1Bytes BigEndian empty)) = BigEndian`

### <a name="val-tobytes"></a>`toBytes`

```sml
val toBytes : byte_order -> t -> Word8Vector.vector
```

`toBytes order exif` serializes `exif` as a deterministic TIFF 6.0 payload
in byte order `order`.

Entries are sorted in ascending `tag` order within each IFD, out-of-line
data areas are 2-byte aligned, sub-IFD pointer tags (`0x8769`, `0x8825`,
`0xA005`) are generated automatically for non-empty sub-IFDs, and [`Ifd1`](#con-ifd1) is
linked when non-empty.

**Raises** [`ExifError`](#exn-exiferror) if an IFD exceeds the TIFF 16-bit entry count limit or
contains an out-of-range integer element.

**Example** `Word8Vector.length (toBytes LittleEndian empty) = 14`

### <a name="val-toapp1bytes"></a>`toApp1Bytes`

```sml
val toApp1Bytes : byte_order -> t -> Word8Vector.vector
```

`toApp1Bytes order exif` serializes `exif` prefixed with the 6-byte JPEG
APP1 `"Exif\000\000"` identifier.

**Raises** [`ExifError`](#exn-exiferror) under the same conditions as [`toBytes`](#val-tobytes).

**Example** `Word8Vector.length (toApp1Bytes BigEndian empty) = 20`

## Inspection and editing

### <a name="val-byteorder"></a>`byteOrder`

```sml
val byteOrder : t -> byte_order
```

`byteOrder exif` returns the byte order recorded on `exif`.

**Example** `byteOrder (parse (toBytes BigEndian empty)) = BigEndian`

### <a name="val-entries"></a>`entries`

```sml
val entries : t -> entry list
```

`entries exif` returns all metadata entries of `exif` in canonical order.

**Example** `List.length (entries (setOrientation (empty, 6))) = 1`

### <a name="val-lookup"></a>`lookup`

```sml
val lookup : t * ifd_kind * int -> value option
```

`lookup (exif, ifd, tag)` returns the value bound to `(ifd, tag)`, or
`NONE` if absent.

**Example** `lookup (setOrientation (empty, 3), Ifd0, 0x0112) = SOME (Shorts (Vector.fromList [3]))`

### <a name="val-set"></a>`set`

```sml
val set : t * entry -> t
```

`set (exif, entry)` returns `exif` with `entry` inserted or replacing any
prior value for the same `(ifd, tag)`.

**Raises** [`ExifError`](#exn-exiferror) if `tag` is outside `0..65535` or a [`Shorts`](#con-shorts), [`SBytes`](#con-sbytes),
or [`SShorts`](#con-sshorts) element is out of its TIFF integer range.

**Example** `make (set (empty, {ifd = Ifd0, tag = 0x010F, value = Ascii "Rune"})) = SOME "Rune"`

### <a name="val-remove"></a>`remove`

```sml
val remove : t * ifd_kind * int -> t
```

`remove (exif, ifd, tag)` returns `exif` without any entry for `(ifd, tag)`.

**Example** `orientation (remove (setOrientation (empty, 6), Ifd0, 0x0112)) = NONE`

## Common camera and geometry tag helpers

### <a name="val-orientation"></a>`orientation`

```sml
val orientation : t -> int option
```

`orientation exif` returns the validated [`Ifd0`](#con-ifd0) Orientation tag (`0x0112`)
in `1..8`, or `NONE` if absent or invalid.

**Example** `orientation (setOrientation (empty, 6)) = SOME 6`

### <a name="val-setorientation"></a>`setOrientation`

```sml
val setOrientation : t * int -> t
```

`setOrientation (exif, n)` sets the [`Ifd0`](#con-ifd0) Orientation tag (`0x0112`) to
`n` (`1..8`).

**Raises** [`ExifError`](#exn-exiferror) if `n < 1` or `n > 8`.

**Example** `orientation (parse (toBytes BigEndian (setOrientation (empty, 8)))) = SOME 8`

### <a name="val-dpi"></a>`dpi`

```sml
val dpi : t -> {x : real, y : real} option
```

`dpi exif` returns the `{x, y}` resolution in dots per inch from [`Ifd0`](#con-ifd0)
tags `0x011A`, `0x011B`, and `0x0128`.

Interprets `ResolutionUnit` `2` (default when absent) as pixels per inch
and `3` as pixels per centimeter (scaled by `2.54`). Returns `NONE` if
either resolution tag is missing, a denominator is zero, or the unit is
neither `2` nor `3`.

**Example** `case dpi (setDpi (empty, {x = 300.0, y = 150.0})) of SOME {x, y} => Real.== (x, 300.0) andalso Real.== (y, 150.0) | NONE => false`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-dpi.x"></a>`x` | `real` |  |
| <a name="fld-dpi.y"></a>`y` | `real` |  |

### <a name="val-setdpi"></a>`setDpi`

```sml
val setDpi : t * {x : real, y : real} -> t
```

`setDpi (exif, {x, y})` sets [`Ifd0`](#con-ifd0) `XResolution` (`0x011A`),
`YResolution` (`0x011B`), and `ResolutionUnit` (`0x0128` \= `2`).

Encodes `x` and `y` as positive GCD-reduced unsigned rationals.

**Raises** [`ExifError`](#exn-exiferror) if `x` or `y` is non-finite or not positive.

**Example** `lookup (setDpi (empty, {x = 72.0, y = 72.0}), Ifd0, 0x0128) = SOME (Shorts (Vector.fromList [2]))`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-setdpi.x"></a>`x` | `real` |  |
| <a name="fld-setdpi.y"></a>`y` | `real` |  |

### <a name="val-datetimeoriginal"></a>`dateTimeOriginal`

```sml
val dateTimeOriginal : t -> string option
```

`dateTimeOriginal exif` returns the [`ExifIfd`](#con-exififd) `DateTimeOriginal` ASCII tag
(`0x9003`), if present.

**Example** `dateTimeOriginal (set (empty, {ifd = ExifIfd, tag = 0x9003, value = Ascii "2026:12:07 12:00:00"})) = SOME "2026:12:07 12:00:00"`

### <a name="val-make"></a>`make`

```sml
val make : t -> string option
```

`make exif` returns the [`Ifd0`](#con-ifd0) camera manufacturer `Make` ASCII tag
(`0x010F`), if present.

**Example** `make (set (empty, {ifd = Ifd0, tag = 0x010F, value = Ascii "RuneCam"})) = SOME "RuneCam"`

### <a name="val-model"></a>`model`

```sml
val model : t -> string option
```

`model exif` returns the [`Ifd0`](#con-ifd0) camera `Model` ASCII tag (`0x0110`), if
present.

**Example** `model (set (empty, {ifd = Ifd0, tag = 0x0110, value = Ascii "RC-1"})) = SOME "RC-1"`

### <a name="val-software"></a>`software`

```sml
val software : t -> string option
```

`software exif` returns the [`Ifd0`](#con-ifd0) `Software` ASCII tag (`0x0131`), if
present.

**Example** `software (set (empty, {ifd = Ifd0, tag = 0x0131, value = Ascii "Rune 1.0"})) = SOME "Rune 1.0"`

## GPS WGS84 coordinate helpers

### <a name="type-gps_coord"></a>`gps_coord`

```sml
type gps_coord = {
  latDeg : real,
  lonDeg : real,
  altMeters : real option
}
```

WGS84 geographic coordinates decoded from or encoded into [`GpsIfd`](#con-gpsifd).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gps_coord.latdeg"></a>`latDeg` | `real` | Latitude in decimal degrees `[-90.0, 90.0]` (`N >= 0`, `S < 0`). |
| <a name="fld-gps_coord.londeg"></a>`lonDeg` | `real` | Longitude in decimal degrees `[-180.0, 180.0]` (`E >= 0`, `W < 0`). |
| <a name="fld-gps_coord.altmeters"></a>`altMeters` | `real option` | Optional altitude in meters (`>= 0` above sea level, `< 0` below). |

### <a name="val-gpscoord"></a>`gpsCoord`

```sml
val gpsCoord : t -> gps_coord option
```

`gpsCoord exif` decodes WGS84 latitude, longitude, and optional altitude
from [`GpsIfd`](#con-gpsifd) tags `0x0001`..`0x0006`.

Returns `NONE` if latitude or longitude tags are absent, malformed,
have zero denominators, or fall outside `[-90, 90]` / `[-180, 180]`. If
altitude tags are absent or malformed, `altMeters` is `NONE`.

**Example** `case gpsCoord (setGpsCoord (empty, {latDeg = 52.37, lonDeg = 4.89, altMeters = SOME 12.5})) of SOME c => Real.abs (#latDeg c - 52.37) < 1.0e~6 andalso Real.abs (#lonDeg c - 4.89) < 1.0e~6 | NONE => false`

### <a name="val-setgpscoord"></a>`setGpsCoord`

```sml
val setGpsCoord : t * gps_coord -> t
```

`setGpsCoord (exif, coord)` writes WGS84 DMS latitude, longitude, and
optional altitude into [`GpsIfd`](#con-gpsifd) tags `0x0001`..`0x0006`.

Removes `0x0005` and `0x0006` when `altMeters` is `NONE`.

**Raises** [`ExifError`](#exn-exiferror) if `latDeg` is outside `[-90.0, 90.0]`, `lonDeg` is
outside `[-180.0, 180.0]`, or any coordinate or altitude is non-finite.

**Example** `lookup (setGpsCoord (empty, {latDeg = ~33.86, lonDeg = 151.21, altMeters = NONE}), GpsIfd, 0x0001) = SOME (Ascii "S")`

## Shared TIFF 6.0 Field Codecs (used by \`lib/tiff\`)

### <a name="val-fieldtypesize"></a>`fieldTypeSize`

```sml
val fieldTypeSize : int -> int option
```

`fieldTypeSize fieldType` returns the byte width of one element of TIFF field type `fieldType` (`1..10`, `13`), or `NONE` if unknown.

**Example** `fieldTypeSize 3 = SOME 2 andalso fieldTypeSize 5 = SOME 8 andalso fieldTypeSize 99 = NONE`

### <a name="val-decodefield"></a>`decodeField`

```sml
val decodeField : byte_order -> {fieldType : int, count : int, bytes : Word8Vector.vector, offset : int} -> value option
```

`decodeField order {fieldType, count, bytes, offset}` decodes `count` TIFF
field elements starting at `offset` in byte order `order`.

Returns `NONE` if `fieldType` is not in `{1..10, 13}`.

**Raises** [`ExifError`](#exn-exiferror) ([`TruncatedData`](#con-truncateddata)) if `count < 0`, `offset < 0`, or the
requested byte span exceeds `bytes`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decodefield.fieldtype"></a>`fieldType` | `int` |  |
| <a name="fld-decodefield.count"></a>`count` | `int` |  |
| <a name="fld-decodefield.bytes"></a>`bytes` | `Word8Vector.vector` |  |
| <a name="fld-decodefield.offset"></a>`offset` | `int` |  |

### <a name="val-encodefield"></a>`encodeField`

```sml
val encodeField : byte_order -> value -> {fieldType : int, count : int, bytes : Word8Vector.vector}
```

`encodeField order v` encodes `v` into its TIFF `(fieldType, count, bytes)` representation in byte order `order`.

**Raises** [`ExifError`](#exn-exiferror) ([`InvalidHeader`](#con-invalidheader)) if a [`Shorts`](#con-shorts), [`SBytes`](#con-sbytes), or [`SShorts`](#con-sshorts)
element is out of its TIFF integer range.

**Example** `decodeField LittleEndian {fieldType = 3, count = 1, bytes = #bytes (encodeField LittleEndian (Shorts (Vector.fromList [6]))), offset = 0} = SOME (Shorts (Vector.fromList [6]))`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encodefield.fieldtype"></a>`fieldType` | `int` |  |
| <a name="fld-encodefield.count"></a>`count` | `int` |  |
| <a name="fld-encodefield.bytes"></a>`bytes` | `Word8Vector.vector` |  |

---

<sub>Generated by runedoc from lib/exif/exif\_sig.sml; do not edit.</sub>
