# signature ARJ_PROTECT

[ARJ archives](../README.md) &rsaquo; Compression and archives &rsaquo; **ARJ_PROTECT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 14 of 14 entries documented |
| Tests | not listed |
| Source | [lib/arj/arj\_protect\_sig.sml](../../../../lib/arj/arj_protect_sig.sml) |

## Synopsis

```sml
signature ARJ_PROTECT
structure ArjProtect :> ARJ_PROTECT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ArjProtect`](../str/ArjProtect.md) | Pure Standard ML ARJ-PROTECT (`"PSigx\0"` trailer and standalone `.xrj`) dual-parity error-correcting recovery records (docs/plans/lib/arj.md, M6). | [lib/arj/arj\_protect.sml](../../../../lib/arj/arj_protect.sml) |

Pure Standard ML ARJ-PROTECT (`"PSigx\0"` trailer and standalone `.xrj`)
dual-parity error-correcting recovery records.

Implements the exact prime-1031 horizontal XOR + cyclically-rotated diagonal
XOR parity algorithm of open-source ARJ 3.10.22 (recovery module), capable of
detecting and mathematically repairing up to two damaged 1024-byte sectors
per recovery stripe.

## Interface

<pre>
signature ARJ_PROTECT =
sig
  type <a href="#type-limits">limits</a> = {
    <a href="#fld-limits.maxprotectionblocks">maxProtectionBlocks</a> : int,
    <a href="#fld-limits.maxrecoverbytes">maxRecoverBytes</a> : IntInf.int
  }
  val <a href="#val-defaultlimits">defaultLimits</a> : limits
  type <a href="#type-info">info</a> = {
    <a href="#fld-info.signatureoffset">signatureOffset</a> : IntInf.int,
    <a href="#fld-info.dataoffset">dataOffset</a> : IntInf.int,
    <a href="#fld-info.totalblocks">totalBlocks</a> : int,
    <a href="#fld-info.sectorsize">sectorSize</a> : int,
    <a href="#fld-info.protectedarchivesize">protectedArchiveSize</a> : IntInf.int,
    <a href="#fld-info.protectionbytes">protectionBytes</a> : IntInf.int
  }
  datatype <a href="#type-verify_status">verify_status</a> =
      <a href="#con-intact">Intact</a>
    | <a href="#con-damagedrecoverable">DamagedRecoverable</a> of {<a href="#fld-damagedrecoverable.damagedsectors">damagedSectors</a> : int}
    | <a href="#con-damagedunrecoverable">DamagedUnrecoverable</a> of string
    | <a href="#con-noprotectionrecord">NoProtectionRecord</a>
  type <a href="#type-recovery_report">recovery_report</a> = {
    <a href="#fld-recovery_report.repaired">repaired</a> : bool,
    <a href="#fld-recovery_report.sectorsrecovered">sectorsRecovered</a> : int,
    <a href="#fld-recovery_report.originalsize">originalSize</a> : IntInf.int
  }
  exception <a href="#exn-protecterror">ProtectError</a> of string
  val <a href="#val-inspectbytes">inspectBytes</a> : Word8Vector.vector -&gt; info option
  val <a href="#val-inspectsource">inspectSource</a> : ByteSource.source -&gt; info option
  val <a href="#val-createprotectionbytes">createProtectionBytes</a> : {<a href="#fld-createprotectionbytes.archivebytes">archiveBytes</a> : Word8Vector.vector, <a href="#fld-createprotectionbytes.factor">factor</a> : int} -&gt; Word8Vector.vector
  val <a href="#val-attachbytes">attachBytes</a> : {<a href="#fld-attachbytes.archivebytes">archiveBytes</a> : Word8Vector.vector, <a href="#fld-attachbytes.factor">factor</a> : int} -&gt; Word8Vector.vector
  val <a href="#val-stripbytes">stripBytes</a> : Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-verifybytes">verifyBytes</a> : limits -&gt; {
    <a href="#fld-verifybytes.archivebytes">archiveBytes</a> : Word8Vector.vector,
    <a href="#fld-verifybytes.externalxrj">externalXrj</a> : Word8Vector.vector option
  } -&gt; verify_status
  val <a href="#val-recoverbytes">recoverBytes</a> : limits -&gt; {
    <a href="#fld-recoverbytes.archivebytes">archiveBytes</a> : Word8Vector.vector,
    <a href="#fld-recoverbytes.externalxrj">externalXrj</a> : Word8Vector.vector option
  } -&gt; Word8Vector.vector * recovery_report
  val <a href="#val-recoverfile">recoverFile</a> : limits -&gt; {
    <a href="#fld-recoverfile.archivepath">archivePath</a> : string,
    <a href="#fld-recoverfile.externalxrjpath">externalXrjPath</a> : string option,
    <a href="#fld-recoverfile.outpath">outPath</a> : string
  } -&gt; recovery_report
end
</pre>

### <a name="type-limits"></a>`limits`

```sml
type limits = {
  maxProtectionBlocks : int,
  maxRecoverBytes : IntInf.int
}
```

Resource limits guarding ARJ-PROTECT inspection and repair against crafted OOM headers.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-limits.maxprotectionblocks"></a>`maxProtectionBlocks` | `int` |  |
| <a name="fld-limits.maxrecoverbytes"></a>`maxRecoverBytes` | `IntInf.int` |  |

### <a name="val-defaultlimits"></a>`defaultLimits`

```sml
val defaultLimits : limits
```

Safe default limits: `maxProtectionBlocks = 4096`, `maxRecoverBytes = 256 MiB`.

### <a name="type-info"></a>`info`

```sml
type info = {
  signatureOffset : IntInf.int,
  dataOffset : IntInf.int,
  totalBlocks : int,
  sectorSize : int,
  protectedArchiveSize : IntInf.int,
  protectionBytes : IntInf.int
}
```

Parsed ARJ-PROTECT recovery header summary.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-info.signatureoffset"></a>`signatureOffset` | `IntInf.int` |  |
| <a name="fld-info.dataoffset"></a>`dataOffset` | `IntInf.int` |  |
| <a name="fld-info.totalblocks"></a>`totalBlocks` | `int` |  |
| <a name="fld-info.sectorsize"></a>`sectorSize` | `int` |  |
| <a name="fld-info.protectedarchivesize"></a>`protectedArchiveSize` | `IntInf.int` |  |
| <a name="fld-info.protectionbytes"></a>`protectionBytes` | `IntInf.int` |  |

### <a name="type-verify_status"></a>`verify_status`

```sml
datatype verify_status =
    Intact
  | DamagedRecoverable of {damagedSectors : int}
  | DamagedUnrecoverable of string
  | NoProtectionRecord
```

Verification status of an archive against its embedded or external `.xrj` recovery record.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-intact"></a>`Intact` |  |  |
| <a name="con-damagedrecoverable"></a>`DamagedRecoverable` | `{damagedSectors : int}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-damagedrecoverable.damagedsectors"></a>`damagedSectors` | `int` |  |
| <a name="con-damagedunrecoverable"></a>`DamagedUnrecoverable` | `string` |  |
| <a name="con-noprotectionrecord"></a>`NoProtectionRecord` |  |  |

### <a name="type-recovery_report"></a>`recovery_report`

```sml
type recovery_report = {
  repaired : bool,
  sectorsRecovered : int,
  originalSize : IntInf.int
}
```

Outcome of [`recoverBytes`](#val-recoverbytes) / [`recoverFile`](#val-recoverfile).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-recovery_report.repaired"></a>`repaired` | `bool` |  |
| <a name="fld-recovery_report.sectorsrecovered"></a>`sectorsRecovered` | `int` |  |
| <a name="fld-recovery_report.originalsize"></a>`originalSize` | `IntInf.int` |  |

### <a name="exn-protecterror"></a>`ProtectError`

```sml
exception ProtectError of string
```

Raised on malformed recovery records, unrecoverable corruption, or resource-limit breaches.

### <a name="val-inspectbytes"></a>`inspectBytes`

```sml
val inspectBytes : Word8Vector.vector -> info option
```

`inspectBytes archiveBytes` locates and inspects any embedded `"PSigx\0"` ARJ-PROTECT trailer.

### <a name="val-inspectsource"></a>`inspectSource`

```sml
val inspectSource : ByteSource.source -> info option
```

`inspectSource src` locates and inspects any embedded ARJ-PROTECT trailer in `src`.

### <a name="val-createprotectionbytes"></a>`createProtectionBytes`

```sml
val createProtectionBytes : {archiveBytes : Word8Vector.vector, factor : int} -> Word8Vector.vector
```

`createProtectionBytes {archiveBytes, factor}` builds standalone `.xrj` recovery bytes for `archiveBytes`.

`factor` is in `1..10`, where `1` adds roughly 1% recovery parity overhead.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-createprotectionbytes.archivebytes"></a>`archiveBytes` | `Word8Vector.vector` |  |
| <a name="fld-createprotectionbytes.factor"></a>`factor` | `int` |  |

### <a name="val-attachbytes"></a>`attachBytes`

```sml
val attachBytes : {archiveBytes : Word8Vector.vector, factor : int} -> Word8Vector.vector
```

`attachBytes {archiveBytes, factor}` appends a `"PSigx\0"` ARJ-PROTECT trailer and updates the Main Header `PROT_FLAG`, `protectionFactor`, and `headerCrc32`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-attachbytes.archivebytes"></a>`archiveBytes` | `Word8Vector.vector` |  |
| <a name="fld-attachbytes.factor"></a>`factor` | `int` |  |

### <a name="val-stripbytes"></a>`stripBytes`

```sml
val stripBytes : Word8Vector.vector -> Word8Vector.vector
```

`stripBytes archiveBytes` removes any embedded ARJ-PROTECT trailer and clears `PROT_FLAG` in the Main Header.

### <a name="val-verifybytes"></a>`verifyBytes`

```sml
val verifyBytes : limits -> {
  archiveBytes : Word8Vector.vector,
  externalXrj : Word8Vector.vector option
} -> verify_status
```

`verifyBytes limits {archiveBytes, externalXrj}` checks sector integrity against an embedded trailer (when `externalXrj = NONE`) or standalone `.xrj` bytes.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-verifybytes.archivebytes"></a>`archiveBytes` | `Word8Vector.vector` |  |
| <a name="fld-verifybytes.externalxrj"></a>`externalXrj` | `Word8Vector.vector option` |  |

### <a name="val-recoverbytes"></a>`recoverBytes`

```sml
val recoverBytes : limits -> {
  archiveBytes : Word8Vector.vector,
  externalXrj : Word8Vector.vector option
} -> Word8Vector.vector * recovery_report
```

`recoverBytes limits {archiveBytes, externalXrj}` repairs up to two damaged sectors per stripe.

Returns the restored archive bytes together with a [`recovery_report`](#type-recovery_report).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-recoverbytes.archivebytes"></a>`archiveBytes` | `Word8Vector.vector` |  |
| <a name="fld-recoverbytes.externalxrj"></a>`externalXrj` | `Word8Vector.vector option` |  |

### <a name="val-recoverfile"></a>`recoverFile`

```sml
val recoverFile : limits -> {
  archivePath : string,
  externalXrjPath : string option,
  outPath : string
} -> recovery_report
```

`recoverFile limits {archivePath, externalXrjPath, outPath}` repairs a damaged on-disk archive into `outPath`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-recoverfile.archivepath"></a>`archivePath` | `string` |  |
| <a name="fld-recoverfile.externalxrjpath"></a>`externalXrjPath` | `string option` |  |
| <a name="fld-recoverfile.outpath"></a>`outPath` | `string` |  |

---

<sub>Generated by runedoc from lib/arj/arj\_protect\_sig.sml; do not edit.</sub>
