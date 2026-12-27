# signature OGG

[RFC 3533 Ogg Container and Vorbis Comment Metadata](../README.md) &rsaquo; Audio and MIDI &rsaquo; **OGG**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 21 of 21 entries documented |
| Tests | not listed |
| Source | [lib/ogg/ogg\_sig.sml](../../../../lib/ogg/ogg_sig.sml) |

## Synopsis

```sml
signature OGG
structure Ogg :> OGG
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Ogg`](../str/Ogg.md) | Shared IETF RFC 3533 Ogg page/packet container and Vorbis Comment metadata codec (docs/plans/lib/flac.md, M1). | [lib/ogg/ogg.sml](../../../../lib/ogg/ogg.sml) |

IETF RFC 3533 Ogg page/packet framing (`OggS`) and shared Vorbis Comment
UTF-8 metadata codec over `lib/binary`, `lib/unicode`, and `lib/checksum`.

Shared identically by `lib/flac` (native `VORBIS_COMMENT` and RFC 9639
section 10 Ogg FLAC) and future Ogg audio codecs.

## Contents

[Types](#types) &middot;
[Defaults](#defaults) &middot;
[Ogg Page &amp; Packet Codec (RFC 3533)](#ogg-page--packet-codec-rfc-3533) &middot;
[Shared Vorbis Comment Codec](#shared-vorbis-comment-codec)

## Interface

<pre>
signature OGG =
sig
  type <a href="#type-page">page</a> = {
    <a href="#fld-page.continued">continued</a> : bool,
    <a href="#fld-page.bos">bos</a> : bool,
    <a href="#fld-page.eos">eos</a> : bool,
    <a href="#fld-page.granulepos">granulePos</a> : IntInf.int,
    <a href="#fld-page.serial">serial</a> : Word32.word,
    <a href="#fld-page.pageseq">pageSeq</a> : Word32.word,
    <a href="#fld-page.segments">segments</a> : Word8Vector.vector list
  }
  type <a href="#type-packet">packet</a> = {
    <a href="#fld-packet.serial">serial</a> : Word32.word,
    <a href="#fld-packet.granulepos">granulePos</a> : IntInf.int,
    <a href="#fld-packet.bos">bos</a> : bool,
    <a href="#fld-packet.eos">eos</a> : bool,
    <a href="#fld-packet.data">data</a> : Word8Vector.vector
  }
  type <a href="#type-vorbis_comment">vorbis_comment</a> = {
    <a href="#fld-vorbis_comment.vendor">vendor</a> : string,
    <a href="#fld-vorbis_comment.comments">comments</a> : (string * string) list
  }
  type <a href="#type-limits">limits</a> = {
    <a href="#fld-limits.verifycrc">verifyCrc</a> : bool,
    <a href="#fld-limits.maxpages">maxPages</a> : int,
    <a href="#fld-limits.maxpacketbytes">maxPacketBytes</a> : int
  }
  datatype <a href="#type-error_code">error_code</a> =
      <a href="#con-invalidcapture">InvalidCapture</a>
    | <a href="#con-badcrc">BadCrc</a>
    | <a href="#con-truncateddata">TruncatedData</a>
    | <a href="#con-invalidcomment">InvalidComment</a>
    | <a href="#con-limitexceeded">LimitExceeded</a>
  exception <a href="#exn-oggerror">OggError</a> of {<a href="#fld-oggerror.code">code</a> : error_code, <a href="#fld-oggerror.offset">offset</a> : int option, <a href="#fld-oggerror.message">message</a> : string}
  val <a href="#val-defaultlimits">defaultLimits</a> : limits
  val <a href="#val-emptycomment">emptyComment</a> : vorbis_comment
  val <a href="#val-isogg">isOgg</a> : Word8Vector.vector -&gt; bool
  val <a href="#val-decodepages">decodePages</a> : limits -&gt; Word8Vector.vector -&gt; page list
  val <a href="#val-syncpages">syncPages</a> : limits -&gt; Word8Vector.vector -&gt; page list
  val <a href="#val-encodepage">encodePage</a> : page -&gt; Word8Vector.vector
  val <a href="#val-decodepackets">decodePackets</a> : limits -&gt; Word8Vector.vector -&gt; packet list
  val <a href="#val-syncpackets">syncPackets</a> : limits -&gt; Word8Vector.vector -&gt; packet list
  val <a href="#val-encodepackets">encodePackets</a> : {<a href="#fld-encodepackets.serial">serial</a> : Word32.word, <a href="#fld-encodepackets.packets">packets</a> : (IntInf.int * Word8Vector.vector) list} -&gt; Word8Vector.vector
  val <a href="#val-parsevorbiscomment">parseVorbisComment</a> : Word8Vector.vector -&gt; vorbis_comment
  val <a href="#val-encodevorbiscomment">encodeVorbisComment</a> : vorbis_comment -&gt; Word8Vector.vector
  val <a href="#val-findtag">findTag</a> : string * vorbis_comment -&gt; string option
  val <a href="#val-findalltags">findAllTags</a> : string * vorbis_comment -&gt; string list
  val <a href="#val-settag">setTag</a> : string * string * vorbis_comment -&gt; vorbis_comment
  val <a href="#val-removetag">removeTag</a> : string * vorbis_comment -&gt; vorbis_comment
end
</pre>

## Types

### <a name="type-page"></a>`page`

```sml
type page = {
  continued : bool,
  bos : bool,
  eos : bool,
  granulePos : IntInf.int,
  serial : Word32.word,
  pageSeq : Word32.word,
  segments : Word8Vector.vector list
}
```

One RFC 3533 Ogg page (`OggS`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-page.continued"></a>`continued` | `bool` | Header flag `0x01`: packet continues from previous page. |
| <a name="fld-page.bos"></a>`bos` | `bool` | Header flag `0x02`: Beginning Of Stream. |
| <a name="fld-page.eos"></a>`eos` | `bool` | Header flag `0x04`: End Of Stream. |
| <a name="fld-page.granulepos"></a>`granulePos` | `IntInf.int` | Signed 64-bit codec granule position (`~1` \= none). |
| <a name="fld-page.serial"></a>`serial` | `Word32.word` | 32-bit logical bitstream serial number. |
| <a name="fld-page.pageseq"></a>`pageSeq` | `Word32.word` | 32-bit monotonic page sequence number. |
| <a name="fld-page.segments"></a>`segments` | `Word8Vector.vector list` | Laced segment payloads (`0..255` bytes each). |

### <a name="type-packet"></a>`packet`

```sml
type packet = {
  serial : Word32.word,
  granulePos : IntInf.int,
  bos : bool,
  eos : bool,
  data : Word8Vector.vector
}
```

Complete logical Ogg packet reassembled across one or more segments/pages.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-packet.serial"></a>`serial` | `Word32.word` | Logical bitstream serial number. |
| <a name="fld-packet.granulepos"></a>`granulePos` | `IntInf.int` | Granule position of the completing page (`~1` for earlier packets on a multi-packet page). |
| <a name="fld-packet.bos"></a>`bos` | `bool` | True if packet began on a BOS page. |
| <a name="fld-packet.eos"></a>`eos` | `bool` | True if packet ended on an EOS page. |
| <a name="fld-packet.data"></a>`data` | `Word8Vector.vector` | Reassembled packet bytes. |

### <a name="type-vorbis_comment"></a>`vorbis_comment`

```sml
type vorbis_comment = {
  vendor : string,
  comments : (string * string) list
}
```

Shared Xiph Vorbis Comment UTF-8 metadata block (little-endian framing).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-vorbis_comment.vendor"></a>`vendor` | `string` | UTF-8 vendor string (e.g. `"Rune lib/flac"`). |
| <a name="fld-vorbis_comment.comments"></a>`comments` | `(string * string) list` | Ordered `(FIELD_NAME, value)` pairs. |

### <a name="type-limits"></a>`limits`

```sml
type limits = {
  verifyCrc : bool,
  maxPages : int,
  maxPacketBytes : int
}
```

Resource limits enforced while parsing Ogg streams.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-limits.verifycrc"></a>`verifyCrc` | `bool` | Validate Ogg CRC-32 (`0x04C11DB7`) on every page. |
| <a name="fld-limits.maxpages"></a>`maxPages` | `int` | Maximum number of pages accepted. |
| <a name="fld-limits.maxpacketbytes"></a>`maxPacketBytes` | `int` | Maximum assembled size of any single packet. |

### <a name="type-error_code"></a>`error_code`

```sml
datatype error_code =
    InvalidCapture
  | BadCrc
  | TruncatedData
  | InvalidComment
  | LimitExceeded
```

Diagnostic categories carried by [`OggError`](#exn-oggerror).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-invalidcapture"></a>`InvalidCapture` |  | Missing `"OggS"` capture pattern or unsupported version. |
| <a name="con-badcrc"></a>`BadCrc` |  | Ogg CRC-32 page checksum mismatch. |
| <a name="con-truncateddata"></a>`TruncatedData` |  | Stream ended mid-page or mid-comment. |
| <a name="con-invalidcomment"></a>`InvalidComment` |  | Malformed Vorbis Comment block or invalid UTF-8. |
| <a name="con-limitexceeded"></a>`LimitExceeded` |  | Page count or packet byte size exceeded [`limits`](#type-limits). |

### <a name="exn-oggerror"></a>`OggError`

```sml
exception OggError of {code : error_code, offset : int option, message : string}
```

Raised on malformed Ogg pages, CRC failures, malformed comments, or limit violations.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-oggerror.code"></a>`code` | `error_code` |  |
| <a name="fld-oggerror.offset"></a>`offset` | `int option` |  |
| <a name="fld-oggerror.message"></a>`message` | `string` |  |

## Defaults

### <a name="val-defaultlimits"></a>`defaultLimits`

```sml
val defaultLimits : limits
```

Default Ogg parsing limits (CRC verification enabled, 1,048,576 pages, 64 MiB max packet).

**Example** `#verifyCrc defaultLimits`

### <a name="val-emptycomment"></a>`emptyComment`

```sml
val emptyComment : vorbis_comment
```

Empty [`vorbis_comment`](#type-vorbis_comment) with vendor `"Rune lib/ogg"` and empty comment list.

## Ogg Page &amp; Packet Codec (RFC 3533)

### <a name="val-isogg"></a>`isOgg`

```sml
val isOgg : Word8Vector.vector -> bool
```

`isOgg bytes` returns `true` iff `bytes` starts with `"OggS"`.

**Example** `isOgg (Byte.stringToBytes "OggS\000") andalso not (isOgg (Byte.stringToBytes "fLaC"))`

### <a name="val-decodepages"></a>`decodePages`

```sml
val decodePages : limits -> Word8Vector.vector -> page list
```

`decodePages limits bytes` decodes every Ogg page in `bytes`, checking `"OggS"`, version 0, and CRC-32 when enabled.

**Raises** [`OggError`](#exn-oggerror) on malformed pages, CRC failure, or limit violations.

### <a name="val-syncpages"></a>`syncPages`

```sml
val syncPages : limits -> Word8Vector.vector -> page list
```

`syncPages limits bytes` scans `bytes` for valid RFC 3533 `"OggS"` pages, skipping leading junk and resynchronizing past corrupted bytes or pages.

**Raises** [`OggError`](#exn-oggerror) ([`LimitExceeded`](#con-limitexceeded)) if the number of recovered pages exceeds `maxPages`.

### <a name="val-encodepage"></a>`encodePage`

```sml
val encodePage : page -> Word8Vector.vector
```

`encodePage page` serializes one RFC 3533 Ogg page with computed Ogg CRC-32.

**Raises** [`OggError`](#exn-oggerror) ([`LimitExceeded`](#con-limitexceeded)) if `segments` exceeds 255 entries or any segment exceeds 255 bytes.

### <a name="val-decodepackets"></a>`decodePackets`

```sml
val decodePackets : limits -> Word8Vector.vector -> packet list
```

`decodePackets limits bytes` decodes all Ogg pages and reassembles logical packets across segment/page boundaries.

**Raises** [`OggError`](#exn-oggerror) on malformed pages, CRC failure, or limit violations.

### <a name="val-syncpackets"></a>`syncPackets`

```sml
val syncPackets : limits -> Word8Vector.vector -> packet list
```

`syncPackets limits bytes` recovers valid Ogg pages via capture-pattern resynchronization and reassembles complete logical packets.

Orphaned continuations and packets broken by dropped pages are discarded.

**Raises** [`OggError`](#exn-oggerror) ([`LimitExceeded`](#con-limitexceeded)) if page count or packet size exceeds `limits`.

### <a name="val-encodepackets"></a>`encodePackets`

```sml
val encodePackets : {serial : Word32.word, packets : (IntInf.int * Word8Vector.vector) list} -> Word8Vector.vector
```

`encodePackets {serial, packets}` packs `(granulePos, data)` packets into compliant RFC 3533 Ogg pages with BOS on page 0 and EOS on the final page.

**Example** `let val raw = encodePackets {serial = 0w1, packets = [(IntInf.fromInt 0, Byte.stringToBytes "hdr"), (IntInf.fromInt 100, Byte.stringToBytes "body")]} val pkts = decodePackets defaultLimits raw in length pkts = 2 andalso Byte.bytesToString (#data (hd pkts)) = "hdr" end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encodepackets.serial"></a>`serial` | `Word32.word` |  |
| <a name="fld-encodepackets.packets"></a>`packets` | `(IntInf.int * Word8Vector.vector) list` |  |

## Shared Vorbis Comment Codec

### <a name="val-parsevorbiscomment"></a>`parseVorbisComment`

```sml
val parseVorbisComment : Word8Vector.vector -> vorbis_comment
```

`parseVorbisComment bytes` decodes a little-endian Vorbis Comment payload (used in FLAC metadata block type 4, Vorbis, and Opus).

**Raises** [`OggError`](#exn-oggerror) ([`InvalidComment`](#con-invalidcomment) or [`TruncatedData`](#con-truncateddata)) on malformed lengths.

### <a name="val-encodevorbiscomment"></a>`encodeVorbisComment`

```sml
val encodeVorbisComment : vorbis_comment -> Word8Vector.vector
```

`encodeVorbisComment vc` serializes `vc` into canonical little-endian Vorbis Comment bytes.

**Raises** [`OggError`](#exn-oggerror) ([`InvalidComment`](#con-invalidcomment)) if the vendor or any tag value is invalid UTF-8 or a field name violates RFC 9639 (`0x20..0x7D`, excluding `'='`).

**Example** `let val vc = {vendor = "Rune", comments = [("TITLE", "Aria"), ("ARTIST", "Bach")]} in parseVorbisComment (encodeVorbisComment vc) = vc end`

### <a name="val-findtag"></a>`findTag`

```sml
val findTag : string * vorbis_comment -> string option
```

`findTag (name, vc)` performs ASCII case-insensitive lookup of the first tag matching `name`.

**Example** `findTag ("title", {vendor = "v", comments = [("TITLE", "Nocturne")]}) = SOME "Nocturne"`

### <a name="val-findalltags"></a>`findAllTags`

```sml
val findAllTags : string * vorbis_comment -> string list
```

`findAllTags (name, vc)` returns all tag values matching `name` (ASCII case-insensitive) in order.

### <a name="val-settag"></a>`setTag`

```sml
val setTag : string * string * vorbis_comment -> vorbis_comment
```

`setTag (name, value, vc)` replaces all tags matching `name` (case-insensitive) with a single `(name, value)` entry.

### <a name="val-removetag"></a>`removeTag`

```sml
val removeTag : string * vorbis_comment -> vorbis_comment
```

`removeTag (name, vc)` removes all tags matching `name` (ASCII case-insensitive).

## See also

`CHECKSUM`, `BINARY`, `UTF8`

---

<sub>Generated by runedoc from lib/ogg/ogg\_sig.sml; do not edit.</sub>
