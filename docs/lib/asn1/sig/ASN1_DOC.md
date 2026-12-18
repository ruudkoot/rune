# signature ASN1_DOC

[ASN.1](../README.md) &rsaquo; Data formats &rsaquo; **ASN1_DOC**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 33 of 33 entries documented |
| Tests | not listed |
| Source | [lib/asn1/asn1\_doc\_sig.sml](../../../../lib/asn1/asn1_doc_sig.sml) |

## Synopsis

```sml
signature ASN1_DOC
structure Asn1Doc : ASN1_DOC
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Asn1Doc`](../str/Asn1Doc.md) |  | [lib/asn1/asn1\_doc.sml](../../../../lib/asn1/asn1_doc.sml) |

Lossless byte-span-preserving Concrete Syntax Tree for surgical minimal-diff
updating of binary DER/BER/CER files and multi-block RFC 7468 PEM bundles.

Untouched TLV nodes and PEM framing segments retain their exact original
bytes (`toBytes (parseDer b) = b` and `toPem (parsePem s) = s`). Updating a
descendant recomputes only ancestor length octets along the modified spine
and leaves untouched sibling raw bytes identical.

## Contents

[Parsing](#parsing) &middot;
[Inspection and Lossless Emission](#inspection-and-lossless-emission) &middot;
[Surgical Minimal-Diff TLV and PEM Updates](#surgical-minimal-diff-tlv-and-pem-updates) &middot;
[Multi-Block PEM Bundle Updates](#multi-block-pem-bundle-updates) &middot;
[Atomic File Persistence](#atomic-file-persistence)

## Interface

<pre>
signature ASN1_DOC =
sig
  type <a href="#type-doc">doc</a>
  type <a href="#type-diff_stats">diff_stats</a> = {
    <a href="#fld-diff_stats.totalbytes">totalBytes</a> : int,
    <a href="#fld-diff_stats.preservedbytes">preservedBytes</a> : int,
    <a href="#fld-diff_stats.rewrittennodes">rewrittenNodes</a> : int,
    <a href="#fld-diff_stats.insertednodes">insertedNodes</a> : int,
    <a href="#fld-diff_stats.deletednodes">deletedNodes</a> : int
  }
  val <a href="#val-parseder">parseDer</a> : Word8Vector.vector -&gt; doc
  val <a href="#val-parseber">parseBer</a> : Word8Vector.vector -&gt; doc
  val <a href="#val-parsebytes">parseBytes</a> : Asn1Config.config -&gt; Word8Vector.vector -&gt; doc
  val <a href="#val-parsepem">parsePem</a> : string -&gt; doc
  val <a href="#val-parsepemwith">parsePemWith</a> : Asn1Config.config -&gt; string -&gt; doc
  val <a href="#val-parsefile">parseFile</a> : Asn1Config.config -&gt; string -&gt; doc
  val <a href="#val-parsepemfile">parsePemFile</a> : Asn1Config.config -&gt; string -&gt; doc
  val <a href="#val-fromtlv">fromTlv</a> : Asn1.tlv -&gt; doc
  val <a href="#val-frompemblocks">fromPemBlocks</a> : Asn1.pem_block list -&gt; doc
  val <a href="#val-ispem">isPem</a> : doc -&gt; bool
  val <a href="#val-tobytes">toBytes</a> : doc -&gt; Word8Vector.vector
  val <a href="#val-topem">toPem</a> : doc -&gt; string
  val <a href="#val-totlv">toTlv</a> : doc -&gt; Asn1.tlv
  val <a href="#val-rawslice">rawSlice</a> : doc * Asn1Path.path -&gt; Word8Vector.vector option
  val <a href="#val-get">get</a> : doc * Asn1Path.path -&gt; Asn1.tlv option
  val <a href="#val-diffstats">diffStats</a> : doc -&gt; diff_stats
  val <a href="#val-settlv">setTlv</a> : doc * Asn1Path.path * Asn1.tlv -&gt; doc
  val <a href="#val-setvalue">setValue</a> : doc * Asn1Path.path * Asn1.value -&gt; doc
  val <a href="#val-modifytlv">modifyTlv</a> : doc * Asn1Path.path * (Asn1.tlv -&gt; Asn1.tlv) -&gt; doc
  val <a href="#val-delete">delete</a> : doc * Asn1Path.path -&gt; doc
  val <a href="#val-insertat">insertAt</a> : doc * Asn1Path.path * int * Asn1.tlv -&gt; doc
  val <a href="#val-appendchild">appendChild</a> : doc * Asn1Path.path * Asn1.tlv -&gt; doc
  val <a href="#val-reencodederat">reencodeDerAt</a> : doc * Asn1Path.path -&gt; doc
  val <a href="#val-pemblockcount">pemBlockCount</a> : doc -&gt; int
  val <a href="#val-getpemblock">getPemBlock</a> : doc * int -&gt; Asn1.pem_block option
  val <a href="#val-setpemblock">setPemBlock</a> : doc * int * Asn1.pem_block -&gt; doc
  val <a href="#val-appendpemblock">appendPemBlock</a> : doc * Asn1.pem_block -&gt; doc
  val <a href="#val-deletepemblock">deletePemBlock</a> : doc * int -&gt; doc
  val <a href="#val-writefile">writeFile</a> : string -&gt; doc -&gt; unit
  val <a href="#val-updatefile">updateFile</a> : Asn1Config.config -&gt; string -&gt; (doc -&gt; doc) -&gt; diff_stats
  val <a href="#val-updatepemfile">updatePemFile</a> : Asn1Config.config -&gt; string -&gt; (doc -&gt; doc) -&gt; diff_stats
end
</pre>

### <a name="type-doc"></a>`doc`

```sml
type doc
```

Immutable lossless binary TLV or PEM bundle Concrete Syntax Tree.

### <a name="type-diff_stats"></a>`diff_stats`

```sml
type diff_stats = {
  totalBytes : int,
  preservedBytes : int,
  rewrittenNodes : int,
  insertedNodes : int,
  deletedNodes : int
}
```

Summary of byte preservation across surgical edits.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-diff_stats.totalbytes"></a>`totalBytes` | `int` |  |
| <a name="fld-diff_stats.preservedbytes"></a>`preservedBytes` | `int` |  |
| <a name="fld-diff_stats.rewrittennodes"></a>`rewrittenNodes` | `int` |  |
| <a name="fld-diff_stats.insertednodes"></a>`insertedNodes` | `int` |  |
| <a name="fld-diff_stats.deletednodes"></a>`deletedNodes` | `int` |  |

## Parsing

### <a name="val-parseder"></a>`parseDer`

```sml
val parseDer : Word8Vector.vector -> doc
```

`parseDer bytes` parses strict DER into a lossless CST.

### <a name="val-parseber"></a>`parseBer`

```sml
val parseBer : Word8Vector.vector -> doc
```

`parseBer bytes` parses general BER (preserving definite and indefinite lengths).

### <a name="val-parsebytes"></a>`parseBytes`

```sml
val parseBytes : Asn1Config.config -> Word8Vector.vector -> doc
```

`parseBytes cfg bytes` parses binary DER/BER/CER under `cfg`.

### <a name="val-parsepem"></a>`parsePem`

```sml
val parsePem : string -> doc
```

`parsePem text` parses a single or multi-block PEM bundle losslessly.

### <a name="val-parsepemwith"></a>`parsePemWith`

```sml
val parsePemWith : Asn1Config.config -> string -> doc
```

`parsePemWith cfg text` parses a PEM bundle under `cfg`.

### <a name="val-parsefile"></a>`parseFile`

```sml
val parseFile : Asn1Config.config -> string -> doc
```

`parseFile cfg path` parses a binary DER/BER/CER file into a lossless [`doc`](#type-doc).

### <a name="val-parsepemfile"></a>`parsePemFile`

```sml
val parsePemFile : Asn1Config.config -> string -> doc
```

`parsePemFile cfg path` parses a PEM file into a lossless [`doc`](#type-doc).

### <a name="val-fromtlv"></a>`fromTlv`

```sml
val fromTlv : Asn1.tlv -> doc
```

`fromTlv t` wraps a constructed [`Asn1.tlv`](../sig/ASN1.md#type-tlv) as a fresh binary [`doc`](#type-doc).

### <a name="val-frompemblocks"></a>`fromPemBlocks`

```sml
val fromPemBlocks : Asn1.pem_block list -> doc
```

`fromPemBlocks blocks` wraps PEM blocks as a fresh PEM bundle [`doc`](#type-doc).

## Inspection and Lossless Emission

### <a name="val-ispem"></a>`isPem`

```sml
val isPem : doc -> bool
```

`isPem d` is `true` iff `d` is a PEM bundle document.

### <a name="val-tobytes"></a>`toBytes`

```sml
val toBytes : doc -> Word8Vector.vector
```

`toBytes d` emits the binary DER/BER/CER bytes (verbatim when unedited).

**Raises** [`Asn1Pos.Asn1Error`](../sig/ASN1_POS.md#exn-asn1error) (`Serialization`) if `d` is a multi-block PEM bundle.

### <a name="val-topem"></a>`toPem`

```sml
val toPem : doc -> string
```

`toPem d` emits the lossless PEM bundle text (verbatim when unedited).

**Raises** [`Asn1Pos.Asn1Error`](../sig/ASN1_POS.md#exn-asn1error) (`Serialization`) if `d` is not a PEM document.

### <a name="val-totlv"></a>`toTlv`

```sml
val toTlv : doc -> Asn1.tlv
```

`toTlv d` projects the root [`Asn1.tlv`](../sig/ASN1.md#type-tlv) of a binary or single-block PEM [`doc`](#type-doc).

### <a name="val-rawslice"></a>`rawSlice`

```sml
val rawSlice : doc * Asn1Path.path -> Word8Vector.vector option
```

`rawSlice (d, p)` returns the exact current raw encoded bytes of the TLV at `p`.

### <a name="val-get"></a>`get`

```sml
val get : doc * Asn1Path.path -> Asn1.tlv option
```

`get (d, p)` retrieves the [`Asn1.tlv`](../sig/ASN1.md#type-tlv) at concrete path `p`, or `NONE`.

### <a name="val-diffstats"></a>`diffStats`

```sml
val diffStats : doc -> diff_stats
```

`diffStats d` computes byte-preservation metrics relative to the parsed source.

## Surgical Minimal-Diff TLV and PEM Updates

### <a name="val-settlv"></a>`setTlv`

```sml
val setTlv : doc * Asn1Path.path * Asn1.tlv -> doc
```

`setTlv (d, p, t)` replaces the TLV at concrete path `p` with `t`, recomputing
only ancestor length octets along `p` and leaving all other bytes untouched.

### <a name="val-setvalue"></a>`setValue`

```sml
val setValue : doc * Asn1Path.path * Asn1.value -> doc
```

`setValue (d, p, v)` replaces the TLV at `p` with DER-encoded `v`.

### <a name="val-modifytlv"></a>`modifyTlv`

```sml
val modifyTlv : doc * Asn1Path.path * (Asn1.tlv -> Asn1.tlv) -> doc
```

`modifyTlv (d, p, f)` transforms the TLV at `p` with `f`.

### <a name="val-delete"></a>`delete`

```sml
val delete : doc * Asn1Path.path -> doc
```

`delete (d, p)` deletes the child TLV at `p` from its parent container.

### <a name="val-insertat"></a>`insertAt`

```sml
val insertAt : doc * Asn1Path.path * int * Asn1.tlv -> doc
```

`insertAt (d, parentPath, index, t)` inserts `t` into the constructed container
at `parentPath` at 0-based `index`.

### <a name="val-appendchild"></a>`appendChild`

```sml
val appendChild : doc * Asn1Path.path * Asn1.tlv -> doc
```

`appendChild (d, parentPath, t)` appends `t` to the container at `parentPath`.

### <a name="val-reencodederat"></a>`reencodeDerAt`

```sml
val reencodeDerAt : doc * Asn1Path.path -> doc
```

`reencodeDerAt (d, p)` canonicalizes the subtree at `p` to strict DER while
leaving all sibling bytes outside `p` untouched.

## Multi-Block PEM Bundle Updates

### <a name="val-pemblockcount"></a>`pemBlockCount`

```sml
val pemBlockCount : doc -> int
```

`pemBlockCount d` returns the number of PEM blocks in `d`.

### <a name="val-getpemblock"></a>`getPemBlock`

```sml
val getPemBlock : doc * int -> Asn1.pem_block option
```

`getPemBlock (d, idx)` returns PEM block `idx` (0-based), or `NONE`.

### <a name="val-setpemblock"></a>`setPemBlock`

```sml
val setPemBlock : doc * int * Asn1.pem_block -> doc
```

`setPemBlock (d, idx, blk)` replaces PEM block `idx` preserving surrounding text.

### <a name="val-appendpemblock"></a>`appendPemBlock`

```sml
val appendPemBlock : doc * Asn1.pem_block -> doc
```

`appendPemBlock (d, blk)` appends `blk` to the end of PEM bundle `d`.

### <a name="val-deletepemblock"></a>`deletePemBlock`

```sml
val deletePemBlock : doc * int -> doc
```

`deletePemBlock (d, idx)` removes PEM block `idx` preserving surrounding blocks.

## Atomic File Persistence

### <a name="val-writefile"></a>`writeFile`

```sml
val writeFile : string -> doc -> unit
```

`writeFile path d` writes `d` (binary or PEM) atomically via [`FileIo.writeBytesAtomic`](../../io/sig/FILE_IO.md#val-writebytesatomic) / [`FileIo.writeTextAtomic`](../../io/sig/FILE_IO.md#val-writetextatomic).

### <a name="val-updatefile"></a>`updateFile`

```sml
val updateFile : Asn1Config.config -> string -> (doc -> doc) -> diff_stats
```

`updateFile cfg path f` parses binary `path`, applies `f`, and atomically commits.

### <a name="val-updatepemfile"></a>`updatePemFile`

```sml
val updatePemFile : Asn1Config.config -> string -> (doc -> doc) -> diff_stats
```

`updatePemFile cfg path f` parses PEM `path`, applies `f`, and atomically commits.

---

<sub>Generated by runedoc from lib/asn1/asn1\_doc\_sig.sml; do not edit.</sub>
