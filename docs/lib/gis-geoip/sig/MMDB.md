# signature MMDB

[Geospatial GeoIP and MaxMind DB](../README.md) &rsaquo; Geospatial and GIS &rsaquo; **MMDB**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 20 of 20 entries documented |
| Tests | not listed |
| Source | [lib/gis/geoip/mmdb\_sig.sml](../../../../lib/gis/geoip/mmdb_sig.sml) |

## Synopsis

```sml
signature MMDB
structure Mmdb :> MMDB
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Mmdb`](../str/Mmdb.md) | MaxMind DB (MMDB) v2.0 binary search tree reader and pointer-deduplicating writer over lib/net/addr (docs/plans/lib/gis.md, M15). | [lib/gis/geoip/mmdb.sml](../../../../lib/gis/geoip/mmdb.sml) |

Pure Standard ML '97 MaxMind DB (MMDB) v2.0 reader and pointer-deduplicating
writer over `lib/net/addr` ([`IpAddr`](../../net-addr/str/IpAddr.md), [`IpPrefix`](../../net-addr/str/IpPrefix.md), [`IpTrie`](../../net-addr/str/IpTrie.md)).

Supports 24-, 28-, and 32-bit search tree record sizes, IPv4 and IPv6 trees
(with `::/96` and `::ffff:0:0/96` IPv4-in-IPv6 lookup semantics), all 15 MMDB
data types, cycle-safe pointer resolution, and bounded pre-allocation checks.

## Interface

<pre>
signature MMDB =
sig
  type <a href="#type-t">t</a>
  datatype <a href="#type-value">value</a> =
      <a href="#con-utf8string">Utf8String</a> of string
    | <a href="#con-double">Double</a> of real
    | <a href="#con-bytes">Bytes</a> of Word8Vector.vector
    | <a href="#con-uint16">Uint16</a> of int
    | <a href="#con-uint32">Uint32</a> of Word32.word
    | <a href="#con-map">Map</a> of (string * value) list
    | <a href="#con-int32">Int32</a> of Int32.int
    | <a href="#con-uint64">Uint64</a> of Word64.word
    | <a href="#con-uint128">Uint128</a> of IntInf.int
    | <a href="#con-array">Array</a> of value list
    | <a href="#con-datacachecontainer">DataCacheContainer</a>
    | <a href="#con-endmarker">EndMarker</a>
    | <a href="#con-boolean">Boolean</a> of bool
    | <a href="#con-float">Float</a> of real
  type <a href="#type-metadata">metadata</a> = {
    <a href="#fld-metadata.nodecount">nodeCount</a> : int,
    <a href="#fld-metadata.recordsize">recordSize</a> : int,
    <a href="#fld-metadata.ipversion">ipVersion</a> : int,
    <a href="#fld-metadata.databasetype">databaseType</a> : string,
    <a href="#fld-metadata.languages">languages</a> : string list,
    <a href="#fld-metadata.binaryformatmajorversion">binaryFormatMajorVersion</a> : int,
    <a href="#fld-metadata.binaryformatminorversion">binaryFormatMinorVersion</a> : int,
    <a href="#fld-metadata.buildepoch">buildEpoch</a> : Word64.word,
    <a href="#fld-metadata.description">description</a> : (string * string) list
  }
  type <a href="#type-metadata_spec">metadata_spec</a> = {
    <a href="#fld-metadata_spec.ipversion">ipVersion</a> : int,
    <a href="#fld-metadata_spec.recordsize">recordSize</a> : int option,
    <a href="#fld-metadata_spec.databasetype">databaseType</a> : string,
    <a href="#fld-metadata_spec.languages">languages</a> : string list,
    <a href="#fld-metadata_spec.description">description</a> : (string * string) list,
    <a href="#fld-metadata_spec.buildepoch">buildEpoch</a> : Word64.word option
  }
  val <a href="#val-maxpointerdepth">maxPointerDepth</a> : int
  val <a href="#val-frombytes">fromBytes</a> : Word8Vector.vector -&gt; t
  val <a href="#val-frombyteswith">fromBytesWith</a> : GisLimits.limits -&gt; Word8Vector.vector -&gt; t
  val <a href="#val-fromfile">fromFile</a> : string -&gt; t
  val <a href="#val-fromfilewith">fromFileWith</a> : GisLimits.limits -&gt; string -&gt; t
  val <a href="#val-tobytes">toBytes</a> : t -&gt; Word8Vector.vector
  val <a href="#val-writefile">writeFile</a> : string * t -&gt; unit
  val <a href="#val-metadata">metadata</a> : t -&gt; metadata
  val <a href="#val-lookup">lookup</a> : t * IpAddr.t -&gt; value option
  val <a href="#val-lookupprefix">lookupPrefix</a> : t * IpAddr.t -&gt; (IpPrefix.t * value) option
  val <a href="#val-foldnetworks">foldNetworks</a> : (IpPrefix.t * value * 'a -&gt; 'a) -&gt; 'a -&gt; t -&gt; 'a
  val <a href="#val-toiptrie">toIpTrie</a> : t -&gt; value IpTrie.t
  val <a href="#val-fromiptrie">fromIpTrie</a> : metadata_spec * value IpTrie.t -&gt; t
  val <a href="#val-build">build</a> : metadata_spec * (IpPrefix.t * value) list -&gt; t
  val <a href="#val-equalvalue">equalValue</a> : value * value -&gt; bool
  val <a href="#val-mapfind">mapFind</a> : string * value -&gt; value option
end
</pre>

### <a name="type-t"></a>`t`

```sml
type t
```

An immutable MaxMind DB v2.0 database handle.

### <a name="type-value"></a>`value`

```sml
datatype value =
    Utf8String of string
  | Double of real
  | Bytes of Word8Vector.vector
  | Uint16 of int
  | Uint32 of Word32.word
  | Map of (string * value) list
  | Int32 of Int32.int
  | Uint64 of Word64.word
  | Uint128 of IntInf.int
  | Array of value list
  | DataCacheContainer
  | EndMarker
  | Boolean of bool
  | Float of real
```

Decoded MMDB data value covering all 15 MMDB v2.0 types (`Pointer` values
are resolved transparently during decoding and deduplicated on encoding).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-utf8string"></a>`Utf8String` | `string` |  |
| <a name="con-double"></a>`Double` | `real` |  |
| <a name="con-bytes"></a>`Bytes` | `Word8Vector.vector` |  |
| <a name="con-uint16"></a>`Uint16` | `int` |  |
| <a name="con-uint32"></a>`Uint32` | `Word32.word` |  |
| <a name="con-map"></a>`Map` | `(string * value) list` |  |
| <a name="con-int32"></a>`Int32` | `Int32.int` |  |
| <a name="con-uint64"></a>`Uint64` | `Word64.word` |  |
| <a name="con-uint128"></a>`Uint128` | `IntInf.int` |  |
| <a name="con-array"></a>`Array` | `value list` |  |
| <a name="con-datacachecontainer"></a>`DataCacheContainer` |  |  |
| <a name="con-endmarker"></a>`EndMarker` |  |  |
| <a name="con-boolean"></a>`Boolean` | `bool` |  |
| <a name="con-float"></a>`Float` | `real` |  |

### <a name="type-metadata"></a>`metadata`

```sml
type metadata = {
  nodeCount : int,
  recordSize : int,
  ipVersion : int,
  databaseType : string,
  languages : string list,
  binaryFormatMajorVersion : int,
  binaryFormatMinorVersion : int,
  buildEpoch : Word64.word,
  description : (string * string) list
}
```

Metadata header parsed from the MMDB `\xab\xcd\xefMaxMind.com` footer.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-metadata.nodecount"></a>`nodeCount` | `int` |  |
| <a name="fld-metadata.recordsize"></a>`recordSize` | `int` |  |
| <a name="fld-metadata.ipversion"></a>`ipVersion` | `int` |  |
| <a name="fld-metadata.databasetype"></a>`databaseType` | `string` |  |
| <a name="fld-metadata.languages"></a>`languages` | `string list` |  |
| <a name="fld-metadata.binaryformatmajorversion"></a>`binaryFormatMajorVersion` | `int` |  |
| <a name="fld-metadata.binaryformatminorversion"></a>`binaryFormatMinorVersion` | `int` |  |
| <a name="fld-metadata.buildepoch"></a>`buildEpoch` | `Word64.word` |  |
| <a name="fld-metadata.description"></a>`description` | `(string * string) list` |  |

### <a name="type-metadata_spec"></a>`metadata_spec`

```sml
type metadata_spec = {
  ipVersion : int,
  recordSize : int option,
  databaseType : string,
  languages : string list,
  description : (string * string) list,
  buildEpoch : Word64.word option
}
```

Input specification for building a new MMDB database.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-metadata_spec.ipversion"></a>`ipVersion` | `int` |  |
| <a name="fld-metadata_spec.recordsize"></a>`recordSize` | `int option` |  |
| <a name="fld-metadata_spec.databasetype"></a>`databaseType` | `string` |  |
| <a name="fld-metadata_spec.languages"></a>`languages` | `string list` |  |
| <a name="fld-metadata_spec.description"></a>`description` | `(string * string) list` |  |
| <a name="fld-metadata_spec.buildepoch"></a>`buildEpoch` | `Word64.word option` |  |

### <a name="val-maxpointerdepth"></a>`maxPointerDepth`

```sml
val maxPointerDepth : int
```

Maximum pointer indirection depth enforced to prevent cyclic pointer loops (`32`).

**Example** `Mmdb.maxPointerDepth = 32`

### <a name="val-frombytes"></a>`fromBytes`

```sml
val fromBytes : Word8Vector.vector -> t
```

`fromBytes bytes` parses an MMDB v2.0 database using [`GisLimits.defaults`](../../gis/sig/GIS_LIMITS.md#val-defaults).

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) on malformed headers, missing metadata, or limit violations.

**Example** `not (isSome (Mmdb.lookup (Mmdb.fromBytes (Mmdb.toBytes (Mmdb.build ({ipVersion = 4, recordSize = SOME 24, databaseType = "Test", languages = ["en"], description = [], buildEpoch = NONE}, []))), IpAddr.loopbackV4)))`

### <a name="val-frombyteswith"></a>`fromBytesWith`

```sml
val fromBytesWith : GisLimits.limits -> Word8Vector.vector -> t
```

`fromBytesWith limits bytes` parses an MMDB v2.0 database enforcing explicit `limits`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` or `LimitExceeded` on invalid input.

### <a name="val-fromfile"></a>`fromFile`

```sml
val fromFile : string -> t
```

`fromFile path` reads and parses an MMDB v2.0 file bounded by [`GisLimits.defaults`](../../gis/sig/GIS_LIMITS.md#val-defaults).

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) on format or size limit errors; [`IO.Io`](../../basis/sig/IO.md#exn-io) on file open failure.

### <a name="val-fromfilewith"></a>`fromFileWith`

```sml
val fromFileWith : GisLimits.limits -> string -> t
```

`fromFileWith limits path` reads and parses an MMDB file bounded by `limits`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) on format or size limit errors; [`IO.Io`](../../basis/sig/IO.md#exn-io) on file open failure.

### <a name="val-tobytes"></a>`toBytes`

```sml
val toBytes : t -> Word8Vector.vector
```

`toBytes db` serializes `db` into canonical MMDB v2.0 bytes.

**Example** `#ipVersion (Mmdb.metadata (Mmdb.fromBytes (Mmdb.toBytes (Mmdb.build ({ipVersion = 6, recordSize = NONE, databaseType = "T", languages = [], description = [], buildEpoch = NONE}, []))))) = 6`

### <a name="val-writefile"></a>`writeFile`

```sml
val writeFile : string * t -> unit
```

`writeFile (path, db)` atomically writes `db` in MMDB v2.0 format to `path`.

### <a name="val-metadata"></a>`metadata`

```sml
val metadata : t -> metadata
```

`metadata db` returns the parsed MMDB metadata header of `db`.

**Example** `#databaseType (Mmdb.metadata (Mmdb.build ({ipVersion = 4, recordSize = SOME 24, databaseType = "GeoLite2-City", languages = ["en"], description = [], buildEpoch = NONE}, []))) = "GeoLite2-City"`

### <a name="val-lookup"></a>`lookup`

```sml
val lookup : t * IpAddr.t -> value option
```

`lookup (db, addr)` finds the data value associated with `addr`, or `NONE` if unmapped.

Supports IPv4-in-IPv6 (`::/96` and `::ffff:0:0/96`) lookup semantics.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) if the matched data record is corrupt or exceeds pointer depth.

**Example** `let val pfx = valOf (IpPrefix.fromString "192.0.2.0/24") val db = Mmdb.build ({ipVersion = 6, recordSize = NONE, databaseType = "T", languages = [], description = [], buildEpoch = NONE}, [(pfx, Mmdb.Utf8String "test")]) in case Mmdb.lookup (db, IpAddr.v4 (0w192, 0w0, 0w2, 0w42)) of SOME (Mmdb.Utf8String "test") => true | _ => false end`

### <a name="val-lookupprefix"></a>`lookupPrefix`

```sml
val lookupPrefix : t * IpAddr.t -> (IpPrefix.t * value) option
```

`lookupPrefix (db, addr)` returns the matching network prefix and value for `addr`, or `NONE`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) if the matched data record is corrupt or exceeds pointer depth.

**Example** `let val pfx = valOf (IpPrefix.fromString "10.0.0.0/8") val db = Mmdb.build ({ipVersion = 4, recordSize = SOME 24, databaseType = "T", languages = [], description = [], buildEpoch = NONE}, [(pfx, Mmdb.Boolean true)]) in Option.map #1 (Mmdb.lookupPrefix (db, IpAddr.v4 (0w10, 0w1, 0w2, 0w3))) = SOME pfx end`

### <a name="val-foldnetworks"></a>`foldNetworks`

```sml
val foldNetworks : (IpPrefix.t * value * 'a -> 'a) -> 'a -> t -> 'a
```

`foldNetworks f init db` folds `f (prefix, value, acc)` over all mapped networks in ascending trie order.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) on malformed search trees or corrupt data records.

### <a name="val-toiptrie"></a>`toIpTrie`

```sml
val toIpTrie : t -> value IpTrie.t
```

`toIpTrie db` converts all mapped networks in `db` into an immutable `value IpTrie.t`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) on malformed search trees or corrupt data records.

### <a name="val-fromiptrie"></a>`fromIpTrie`

```sml
val fromIpTrie : metadata_spec * value IpTrie.t -> t
```

`fromIpTrie (spec, trie)` builds an MMDB database from `trie` with pointer deduplication.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) if `spec` is invalid or contains an IPv6 prefix when `ipVersion = 4`.

### <a name="val-build"></a>`build`

```sml
val build : metadata_spec * (IpPrefix.t * value) list -> t
```

`build (spec, entries)` builds an MMDB database from `(prefix, value)` pairs with pointer deduplication.

Shorter prefixes are overridden by longer prefixes on overlapping sub-ranges.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) if `spec` is invalid, `recordSize` overflows, or prefixes mismatch `ipVersion`.

**Example** `let val pfx = valOf (IpPrefix.fromString "2001:db8::/32") val db = Mmdb.build ({ipVersion = 6, recordSize = SOME 28, databaseType = "T", languages = ["en"], description = [], buildEpoch = NONE}, [(pfx, Mmdb.Uint16 42)]) in case Mmdb.lookup (db, valOf (IpAddr.fromString "2001:db8::1")) of SOME (Mmdb.Uint16 42) => true | _ => false end`

### <a name="val-equalvalue"></a>`equalValue`

```sml
val equalValue : value * value -> bool
```

`equalValue (a, b)` tests deep structural equality of two MMDB values ([`Real.==`](../../basis/sig/REAL.md#val-op-eq-eq) for floats/doubles).

**Example** `Mmdb.equalValue (Mmdb.Double 1.5, Mmdb.Double 1.5)`

### <a name="val-mapfind"></a>`mapFind`

```sml
val mapFind : string * value -> value option
```

`mapFind (key, v)` looks up `key` inside [`Map`](#con-map) value `v`, returning `NONE` if absent or not a [`Map`](#con-map).

**Example** `case Mmdb.mapFind ("k", Mmdb.Map [("k", Mmdb.Boolean true)]) of SOME (Mmdb.Boolean true) => true | _ => false`

## See also

[`GEO_IP`](../sig/GEO_IP.md), `IP_ADDR`, `IP_TRIE`

---

<sub>Generated by runedoc from lib/gis/geoip/mmdb\_sig.sml; do not edit.</sub>
