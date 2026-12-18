# signature OPC_CFB

[Open Packaging Conventions](../README.md) &rsaquo; Data formats &rsaquo; **OPC_CFB**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 25 of 25 entries documented |
| Tests | not listed |
| Source | [lib/opc/opc\_cfb\_sig.sml](../../../../lib/opc/opc_cfb_sig.sml) |

## Synopsis

```sml
signature OPC_CFB
structure OpcCfb :> OPC_CFB
```

| Implementation |  | Source |
| --- | --- | --- |
| [`OpcCfb`](../str/OpcCfb.md) | Microsoft \[MS-CFB\] OLE2 Compound File Binary Format (v3 &amp; v4) (docs/plans/lib/ooxml.md, M3). | [lib/opc/opc\_cfb.sml](../../../../lib/opc/opc_cfb.sml) |

Microsoft \[MS-CFB\] OLE2 Compound File Binary Format (v3 512-byte and
v4 4096-byte sectors) reader, validator, and creator.

Used by \[MS-OFFCRYPTO\] encrypted OOXML containers (`EncryptionInfo` \+
`EncryptedPackage`), macro-enabled VBA project streams, and
embedded OLE objects.

## Interface

<pre>
signature OPC_CFB =
sig
  type <a href="#type-cfb">cfb</a>
  datatype <a href="#type-version">version</a> = <a href="#con-v3">V3</a> | <a href="#con-v4">V4</a>
  datatype <a href="#type-entry_kind">entry_kind</a> = <a href="#con-rootstorage">RootStorage</a> | <a href="#con-storage">Storage</a> | <a href="#con-stream">Stream</a>
  type <a href="#type-clsid">clsid</a> = Word8Vector.vector
  type <a href="#type-dir_entry">dir_entry</a> = {
    <a href="#fld-dir_entry.path">path</a> : string,
    <a href="#fld-dir_entry.name">name</a> : string,
    <a href="#fld-dir_entry.kind">kind</a> : entry_kind,
    <a href="#fld-dir_entry.size">size</a> : IntInf.int,
    <a href="#fld-dir_entry.clsid">clsid</a> : clsid,
    <a href="#fld-dir_entry.statebits">stateBits</a> : Word32.word,
    <a href="#fld-dir_entry.ctime">ctime</a> : DateTime.instant option,
    <a href="#fld-dir_entry.mtime">mtime</a> : DateTime.instant option
  }
  type <a href="#type-limits">limits</a> = {
    <a href="#fld-limits.maxentries">maxEntries</a> : int,
    <a href="#fld-limits.maxstreambytes">maxStreamBytes</a> : IntInf.int,
    <a href="#fld-limits.maxtotalbytes">maxTotalBytes</a> : IntInf.int,
    <a href="#fld-limits.maxfatchainsteps">maxFatChainSteps</a> : int
  }
  val <a href="#val-defaultlimits">defaultLimits</a> : limits
  datatype <a href="#type-error_kind">error_kind</a> =
      <a href="#con-notacfb">NotACfb</a>
    | <a href="#con-truncated">Truncated</a>
    | <a href="#con-corruptheader">CorruptHeader</a>
    | <a href="#con-corruptfat">CorruptFat</a>
    | <a href="#con-corruptdirectory">CorruptDirectory</a>
    | <a href="#con-cycledetected">CycleDetected</a>
    | <a href="#con-limitexceeded">LimitExceeded</a>
    | <a href="#con-streamnotfound">StreamNotFound</a>
    | <a href="#con-ioerror">IoError</a>
  exception <a href="#exn-cfberror">CfbError</a> of {<a href="#fld-cfberror.kind">kind</a> : error_kind, <a href="#fld-cfberror.message">message</a> : string}
  val <a href="#val-iscfb">isCfb</a> : Word8Vector.vector -&gt; bool
  val <a href="#val-openbytes">openBytes</a> : Word8Vector.vector -&gt; cfb
  val <a href="#val-openbyteswith">openBytesWith</a> : limits -&gt; Word8Vector.vector -&gt; cfb
  val <a href="#val-openfile">openFile</a> : string -&gt; cfb
  val <a href="#val-openfilewith">openFileWith</a> : limits -&gt; string -&gt; cfb
  val <a href="#val-opensource">openSource</a> : limits -&gt; ByteSource.source -&gt; cfb
  val <a href="#val-close">close</a> : cfb -&gt; unit
  val <a href="#val-versionof">versionOf</a> : cfb -&gt; version
  val <a href="#val-entries">entries</a> : cfb -&gt; dir_entry list
  val <a href="#val-find">find</a> : cfb * string -&gt; dir_entry option
  val <a href="#val-readstream">readStream</a> : cfb * string -&gt; Word8Vector.vector
  val <a href="#val-streamstream">streamStream</a> : cfb * string * (Word8VectorSlice.slice -&gt; unit) -&gt; unit
  val <a href="#val-validate">validate</a> : cfb -&gt; string list
  type <a href="#type-stream_spec">stream_spec</a> = {
    <a href="#fld-stream_spec.path">path</a> : string,
    <a href="#fld-stream_spec.data">data</a> : Word8Vector.vector,
    <a href="#fld-stream_spec.clsid">clsid</a> : clsid option,
    <a href="#fld-stream_spec.mtime">mtime</a> : DateTime.instant option
  }
  val <a href="#val-createbytes">createBytes</a> : {<a href="#fld-createbytes.version">version</a> : version, <a href="#fld-createbytes.rootclsid">rootClsid</a> : clsid option} -&gt; stream_spec list -&gt; Word8Vector.vector
  val <a href="#val-createfile">createFile</a> : {<a href="#fld-createfile.version">version</a> : version, <a href="#fld-createfile.rootclsid">rootClsid</a> : clsid option} -&gt; string -&gt; stream_spec list -&gt; unit
end
</pre>

### <a name="type-cfb"></a>`cfb`

```sml
type cfb
```

An open random-access Compound File Binary container.

### <a name="type-version"></a>`version`

```sml
datatype version = V3 | V4
```

Major CFB format version ([`V3`](#con-v3) \= 512-byte sectors, [`V4`](#con-v4) \= 4096-byte sectors).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-v3"></a>`V3` |  |  |
| <a name="con-v4"></a>`V4` |  |  |

### <a name="type-entry_kind"></a>`entry_kind`

```sml
datatype entry_kind = RootStorage | Storage | Stream
```

Directory entry kind (`[MS-CFB]` section 2.6.1).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-rootstorage"></a>`RootStorage` |  |  |
| <a name="con-storage"></a>`Storage` |  |  |
| <a name="con-stream"></a>`Stream` |  |  |

### <a name="type-clsid"></a>`clsid`

```sml
type clsid = Word8Vector.vector
```

16-byte raw CLSID / GUID.

### <a name="type-dir_entry"></a>`dir_entry`

```sml
type dir_entry = {
  path : string,
  name : string,
  kind : entry_kind,
  size : IntInf.int,
  clsid : clsid,
  stateBits : Word32.word,
  ctime : DateTime.instant option,
  mtime : DateTime.instant option
}
```

Metadata for one storage or stream in the CFB directory hierarchy.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-dir_entry.path"></a>`path` | `string` |  |
| <a name="fld-dir_entry.name"></a>`name` | `string` |  |
| <a name="fld-dir_entry.kind"></a>`kind` | `entry_kind` |  |
| <a name="fld-dir_entry.size"></a>`size` | `IntInf.int` |  |
| <a name="fld-dir_entry.clsid"></a>`clsid` | `clsid` |  |
| <a name="fld-dir_entry.statebits"></a>`stateBits` | `Word32.word` |  |
| <a name="fld-dir_entry.ctime"></a>`ctime` | `DateTime.instant option` |  |
| <a name="fld-dir_entry.mtime"></a>`mtime` | `DateTime.instant option` |  |

### <a name="type-limits"></a>`limits`

```sml
type limits = {
  maxEntries : int,
  maxStreamBytes : IntInf.int,
  maxTotalBytes : IntInf.int,
  maxFatChainSteps : int
}
```

Resource and bomb-defense bounds (preventing FAT/DIFAT cycles and OOM).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-limits.maxentries"></a>`maxEntries` | `int` |  |
| <a name="fld-limits.maxstreambytes"></a>`maxStreamBytes` | `IntInf.int` |  |
| <a name="fld-limits.maxtotalbytes"></a>`maxTotalBytes` | `IntInf.int` |  |
| <a name="fld-limits.maxfatchainsteps"></a>`maxFatChainSteps` | `int` |  |

### <a name="val-defaultlimits"></a>`defaultLimits`

```sml
val defaultLimits : limits
```

Safe default CFB limits.

### <a name="type-error_kind"></a>`error_kind`

```sml
datatype error_kind =
    NotACfb
  | Truncated
  | CorruptHeader
  | CorruptFat
  | CorruptDirectory
  | CycleDetected
  | LimitExceeded
  | StreamNotFound
  | IoError
```

Failure categories for `[MS-CFB]` parsing and I/O.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-notacfb"></a>`NotACfb` |  |  |
| <a name="con-truncated"></a>`Truncated` |  |  |
| <a name="con-corruptheader"></a>`CorruptHeader` |  |  |
| <a name="con-corruptfat"></a>`CorruptFat` |  |  |
| <a name="con-corruptdirectory"></a>`CorruptDirectory` |  |  |
| <a name="con-cycledetected"></a>`CycleDetected` |  |  |
| <a name="con-limitexceeded"></a>`LimitExceeded` |  |  |
| <a name="con-streamnotfound"></a>`StreamNotFound` |  |  |
| <a name="con-ioerror"></a>`IoError` |  |  |

### <a name="exn-cfberror"></a>`CfbError`

```sml
exception CfbError of {kind : error_kind, message : string}
```

Raised on malformed CFB containers, FAT cycles, limit breaches, or missing streams.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cfberror.kind"></a>`kind` | `error_kind` |  |
| <a name="fld-cfberror.message"></a>`message` | `string` |  |

### <a name="val-iscfb"></a>`isCfb`

```sml
val isCfb : Word8Vector.vector -> bool
```

`isCfb bytes` checks for the 8-byte OLE2 magic `D0 CF 11 E0 A1 B1 1A E1`.

**Example** `not (isCfb (Byte.stringToBytes "PK\003\004"))`

### <a name="val-openbytes"></a>`openBytes`

```sml
val openBytes : Word8Vector.vector -> cfb
```

`openBytes data` opens an in-memory CFB container under [`defaultLimits`](#val-defaultlimits).

### <a name="val-openbyteswith"></a>`openBytesWith`

```sml
val openBytesWith : limits -> Word8Vector.vector -> cfb
```

`openBytesWith lim data` opens an in-memory CFB container under `lim`.

### <a name="val-openfile"></a>`openFile`

```sml
val openFile : string -> cfb
```

`openFile path` opens an on-disk CFB container under [`defaultLimits`](#val-defaultlimits).

### <a name="val-openfilewith"></a>`openFileWith`

```sml
val openFileWith : limits -> string -> cfb
```

`openFileWith lim path` opens an on-disk CFB container under `lim`.

### <a name="val-opensource"></a>`openSource`

```sml
val openSource : limits -> ByteSource.source -> cfb
```

`openSource lim src` opens a CFB container backed by `src` under `lim`.

### <a name="val-close"></a>`close`

```sml
val close : cfb -> unit
```

`close c` closes the underlying source (idempotent).

### <a name="val-versionof"></a>`versionOf`

```sml
val versionOf : cfb -> version
```

`versionOf c` returns the CFB major version ([`V3`](#con-v3) or [`V4`](#con-v4)).

### <a name="val-entries"></a>`entries`

```sml
val entries : cfb -> dir_entry list
```

`entries c` returns all storages and streams in directory order.

### <a name="val-find"></a>`find`

```sml
val find : cfb * string -> dir_entry option
```

`find (c, path)` looks up a storage or stream by case-insensitive slash-separated path (e.g. `"EncryptionInfo"` or `"/VBA/dir"`).

### <a name="val-readstream"></a>`readStream`

```sml
val readStream : cfb * string -> Word8Vector.vector
```

`readStream (c, path)` reads the complete bytes of stream `path`.

### <a name="val-streamstream"></a>`streamStream`

```sml
val streamStream : cfb * string * (Word8VectorSlice.slice -> unit) -> unit
```

`streamStream (c, path, emit)` streams chunks of stream `path` to `emit` without allocating one huge vector.

### <a name="val-validate"></a>`validate`

```sml
val validate : cfb -> string list
```

`validate c` audits CFB structural integrity and returns any findings.

### <a name="type-stream_spec"></a>`stream_spec`

```sml
type stream_spec = {
  path : string,
  data : Word8Vector.vector,
  clsid : clsid option,
  mtime : DateTime.instant option
}
```

One stream entry specification for [`createBytes`](#val-createbytes) / [`createFile`](#val-createfile).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-stream_spec.path"></a>`path` | `string` |  |
| <a name="fld-stream_spec.data"></a>`data` | `Word8Vector.vector` |  |
| <a name="fld-stream_spec.clsid"></a>`clsid` | `clsid option` |  |
| <a name="fld-stream_spec.mtime"></a>`mtime` | `DateTime.instant option` |  |

### <a name="val-createbytes"></a>`createBytes`

```sml
val createBytes : {version : version, rootClsid : clsid option} -> stream_spec list -> Word8Vector.vector
```

`createBytes opts specs` builds a compliant v3 or v4 OLE2 Compound File Binary container.

**Example** `let val bv = createBytes {version = V4, rootClsid = NONE} [{path = "Hello", data = Byte.stringToBytes "world", clsid = NONE, mtime = NONE}] val c = openBytes bv in Byte.bytesToString (readStream (c, "Hello")) end = "world"`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-createbytes.version"></a>`version` | `version` |  |
| <a name="fld-createbytes.rootclsid"></a>`rootClsid` | `clsid option` |  |

### <a name="val-createfile"></a>`createFile`

```sml
val createFile : {version : version, rootClsid : clsid option} -> string -> stream_spec list -> unit
```

`createFile opts path specs` writes a CFB container atomically to `path`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-createfile.version"></a>`version` | `version` |  |
| <a name="fld-createfile.rootclsid"></a>`rootClsid` | `clsid option` |  |

---

<sub>Generated by runedoc from lib/opc/opc\_cfb\_sig.sml; do not edit.</sub>
