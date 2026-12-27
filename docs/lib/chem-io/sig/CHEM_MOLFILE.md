# signature CHEM_MOLFILE

[Chemistry File I/O, Line Notations, and REPL Printers](../README.md) &rsaquo; Science and engineering &rsaquo; **CHEM_MOLFILE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 26 of 26 entries documented |
| Tests | not listed |
| Source | [lib/chem/io/chem\_molfile\_sig.sml](../../../../lib/chem/io/chem_molfile_sig.sml) |

## Synopsis

```sml
signature CHEM_MOLFILE
structure ChemMolFile :> CHEM_MOLFILE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ChemMolFile`](../str/ChemMolFile.md) | Small-molecule file format parsers, writers, and constant-memory compressed SDF streaming. | [lib/chem/io/chem\_molfile.sml](../../../../lib/chem/io/chem_molfile.sml) |

Small-molecule chemical file format parsers, writers, and constant-memory
compressed SDF streaming: MDL Molfile V2000/V3000, SDF, Tripos MOL2,
XYZ/Extended XYZ (with covalent bond perception), CML (`lib/xml`), and
CommonChem JSON (`lib/json`).

## Contents

[MDL Molfile V2000 and V3000](#mdl-molfile-v2000-and-v3000) &middot;
[SDF and constant-memory streaming SdfStream](#sdf-and-constant-memory-streaming-sdfstream) &middot;
[Tripos MOL2](#tripos-mol2) &middot;
[XYZ and Extended XYZ](#xyz-and-extended-xyz) &middot;
[Chemical Markup Language (CML)](#chemical-markup-language-cml) &middot;
[CommonChem JSON](#commonchem-json)

## Interface

<pre>
signature CHEM_MOLFILE =
sig
  val <a href="#val-parsemol">parseMol</a> : string -&gt; ChemMol.t
  val <a href="#val-parsemolwith">parseMolWith</a> : ChemLimits.limits -&gt; string -&gt; ChemMol.t
  val <a href="#val-tomolv2000">toMolV2000</a> : ChemMol.t -&gt; string
  val <a href="#val-tomolv3000">toMolV3000</a> : ChemMol.t -&gt; string
  val <a href="#val-parsesdf">parseSdf</a> : string -&gt; ChemMol.t list
  val <a href="#val-parsesdfwith">parseSdfWith</a> : ChemLimits.limits -&gt; string -&gt; ChemMol.t list
  val <a href="#val-tosdf">toSdf</a> : ChemMol.t list -&gt; string
  structure <a href="#str-sdfstream">SdfStream</a> :
  sig
    type <a href="#type-sdfstream.stream">stream</a>
    val <a href="#val-sdfstream.openfile">openFile</a> : ChemLimits.limits -&gt; string -&gt; stream
    val <a href="#val-sdfstream.opensource">openSource</a> : ChemLimits.limits -&gt; ByteSource.source -&gt; stream
    val <a href="#val-sdfstream.next">next</a> : stream -&gt; ChemMol.t option
    val <a href="#val-sdfstream.close">close</a> : stream -&gt; unit
  end
  val <a href="#val-parsemol2">parseMol2</a> : string -&gt; ChemMol.t
  val <a href="#val-parsemol2with">parseMol2With</a> : ChemLimits.limits -&gt; string -&gt; ChemMol.t
  val <a href="#val-tomol2">toMol2</a> : ChemMol.t -&gt; string
  val <a href="#val-parsexyz">parseXyz</a> : string -&gt; ChemMol.t
  val <a href="#val-parsexyzwith">parseXyzWith</a> : ChemLimits.limits -&gt; string -&gt; ChemMol.t
  val <a href="#val-toxyz">toXyz</a> : ChemMol.t -&gt; string
  val <a href="#val-perceivebonds">perceiveBonds</a> : ChemLimits.limits -&gt; ChemMol.t -&gt; ChemMol.t
  val <a href="#val-parsecml">parseCml</a> : string -&gt; ChemMol.t
  val <a href="#val-parsecmlwith">parseCmlWith</a> : ChemLimits.limits -&gt; string -&gt; ChemMol.t
  val <a href="#val-tocml">toCml</a> : ChemMol.t -&gt; string
  val <a href="#val-parsecommonchemjson">parseCommonChemJson</a> : string -&gt; ChemMol.t
  val <a href="#val-parsecommonchemjsonwith">parseCommonChemJsonWith</a> : ChemLimits.limits -&gt; string -&gt; ChemMol.t
  val <a href="#val-tocommonchemjson">toCommonChemJson</a> : ChemMol.t -&gt; string
end
</pre>

## MDL Molfile V2000 and V3000

### <a name="val-parsemol"></a>`parseMol`

```sml
val parseMol : string -> ChemMol.t
```

`parseMol s` parses an MDL Molfile (V2000 or V3000) using [`ChemLimits.defaults`](../../chem/sig/CHEM_LIMITS.md#val-defaults).

Auto-detects V2000 vs V3000 from the counts line, preserves 2D/3D conformers,
stereo wedges/hashes, `M  CHG`, `M  ISO`, `M  RAD`, and V3000 enhanced stereo
collections, and sanitizes the resulting molecule.

**Raises** [`ChemError.Error`](../../chem/sig/CHEM_ERROR.md#exn-error) on syntax, format, valence, stereo, or limit errors.

**Example** `ChemMol.atomCount (parseMol (toMolV2000 ChemMol.empty)) = 0`

### <a name="val-parsemolwith"></a>`parseMolWith`

```sml
val parseMolWith : ChemLimits.limits -> string -> ChemMol.t
```

`parseMolWith lim s` parses an MDL Molfile (V2000 or V3000) enforcing `lim` before allocating tables.

**Raises** [`ChemError.Error`](../../chem/sig/CHEM_ERROR.md#exn-error) with `LimitExceeded` if atom, bond, or input limits are exceeded.

**Example** `ChemMol.atomCount (parseMolWith ChemLimits.strict (toMolV3000 ChemMol.empty)) = 0`

### <a name="val-tomolv2000"></a>`toMolV2000`

```sml
val toMolV2000 : ChemMol.t -> string
```

`toMolV2000 mol` formats `mol` as an MDL V2000 Molfile string.

**Raises** [`ChemError.Error`](../../chem/sig/CHEM_ERROR.md#exn-error) with `Format` if `ChemMol.atomCount mol > 999` or `ChemMol.bondCount mol > 999`.

**Example** `String.isSubstring "V2000" (toMolV2000 ChemMol.empty)`

### <a name="val-tomolv3000"></a>`toMolV3000`

```sml
val toMolV3000 : ChemMol.t -> string
```

`toMolV3000 mol` formats `mol` as an MDL V3000 Molfile string including enhanced stereo collections.

**Example** `String.isSubstring "V3000" (toMolV3000 ChemMol.empty)`

## SDF and constant-memory streaming SdfStream

### <a name="val-parsesdf"></a>`parseSdf`

```sml
val parseSdf : string -> ChemMol.t list
```

`parseSdf s` parses all molecule records in an SDF string using [`ChemLimits.defaults`](../../chem/sig/CHEM_LIMITS.md#val-defaults).

**Raises** [`ChemError.Error`](../../chem/sig/CHEM_ERROR.md#exn-error) on malformed records or exceeded limits.

**Example** `List.null (parseSdf "")`

### <a name="val-parsesdfwith"></a>`parseSdfWith`

```sml
val parseSdfWith : ChemLimits.limits -> string -> ChemMol.t list
```

`parseSdfWith lim s` parses all molecule records in an SDF string enforcing `lim`.

**Raises** [`ChemError.Error`](../../chem/sig/CHEM_ERROR.md#exn-error) on malformed records or exceeded `lim`.

**Example** `List.length (parseSdfWith ChemLimits.strict (toSdf [ChemMol.empty])) = 1`

### <a name="val-tosdf"></a>`toSdf`

```sml
val toSdf : ChemMol.t list -> string
```

`toSdf mols` formats `mols` as an SDF string including `> <KEY>` property blocks and `$$$$` terminators.

**Example** `String.isSubstring "$$$$" (toSdf [ChemMol.empty])`

### <a name="str-sdfstream"></a>`SdfStream`

Constant-memory streaming SDF reader supporting transparent `.gz`, `.bz2`, `.xz`, and `.zst` decompression.

#### <a name="type-sdfstream.stream"></a>`stream`

```sml
type stream
```

Mutable handle for streaming SDF records one molecule at a time in O(1) memory per record.

#### <a name="val-sdfstream.openfile"></a>`openFile`

```sml
val openFile : ChemLimits.limits -> string -> stream
```

`openFile lim path` opens an SDF file at `path` for streaming under resource bounds `lim`.

Transparently decompresses `.gz`, `.bz2`, `.xz`, and `.zst` streams detected by magic bytes
or filename extension while enforcing `maxDecompressedBytes`.

**Raises** [`ChemError.Error`](../../chem/sig/CHEM_ERROR.md#exn-error) on I/O, compression, or limit errors.

#### <a name="val-sdfstream.opensource"></a>`openSource`

```sml
val openSource : ChemLimits.limits -> ByteSource.source -> stream
```

`openSource lim src` opens a [`ByteSource.source`](../../io/sig/BYTE_SOURCE.md#type-source) as an SDF stream under resource bounds `lim`.

Transparently detects gzip, bzip2, xz, and zstd magic bytes and enforces `maxDecompressedBytes`.

**Raises** [`ChemError.Error`](../../chem/sig/CHEM_ERROR.md#exn-error) on compression or limit errors.

#### <a name="val-sdfstream.next"></a>`next`

```sml
val next : stream -> ChemMol.t option
```

`next strm` parses and returns the next molecule up to `$$$$`, or `NONE` at clean EOF.

**Raises** [`ChemError.Error`](../../chem/sig/CHEM_ERROR.md#exn-error) on malformed records, corrupt compressed streams, or exceeded limits.

**Example** `let val strm = SdfStream.openSource ChemLimits.defaults (ByteSource.fromBytes (Byte.stringToBytes "")) val r = SdfStream.next strm val () = SdfStream.close strm in not (Option.isSome r) end`

#### <a name="val-sdfstream.close"></a>`close`

```sml
val close : stream -> unit
```

`close strm` closes `strm` and releases its underlying [`ByteSource.source`](../../io/sig/BYTE_SOURCE.md#type-source) (idempotent).

## Tripos MOL2

### <a name="val-parsemol2"></a>`parseMol2`

```sml
val parseMol2 : string -> ChemMol.t
```

`parseMol2 s` parses a Tripos MOL2 molecule record using [`ChemLimits.defaults`](../../chem/sig/CHEM_LIMITS.md#val-defaults).

Parses `@<TRIPOS>MOLECULE`, `@<TRIPOS>ATOM` Sybyl atom types, and `@<TRIPOS>BOND` orders (`1/2/3/ar/am/du/un/nc`).

**Raises** [`ChemError.Error`](../../chem/sig/CHEM_ERROR.md#exn-error) on syntax, format, valence, or limit errors.

**Example** `ChemMol.atomCount (parseMol2 (toMol2 ChemMol.empty)) = 0`

### <a name="val-parsemol2with"></a>`parseMol2With`

```sml
val parseMol2With : ChemLimits.limits -> string -> ChemMol.t
```

`parseMol2With lim s` parses a Tripos MOL2 molecule record enforcing `lim` before table allocation.

**Raises** [`ChemError.Error`](../../chem/sig/CHEM_ERROR.md#exn-error) on syntax, format, or exceeded `lim`.

**Example** `ChemMol.bondCount (parseMol2With ChemLimits.strict (toMol2 ChemMol.empty)) = 0`

### <a name="val-tomol2"></a>`toMol2`

```sml
val toMol2 : ChemMol.t -> string
```

`toMol2 mol` formats `mol` as a Tripos MOL2 record with Sybyl atom types.

**Example** `String.isSubstring "@<TRIPOS>MOLECULE" (toMol2 ChemMol.empty)`

## XYZ and Extended XYZ

### <a name="val-parsexyz"></a>`parseXyz`

```sml
val parseXyz : string -> ChemMol.t
```

`parseXyz s` parses a standard XYZ or Extended XYZ (`Lattice="..." Properties=...`) coordinate record using [`ChemLimits.defaults`](../../chem/sig/CHEM_LIMITS.md#val-defaults).

**Raises** [`ChemError.Error`](../../chem/sig/CHEM_ERROR.md#exn-error) on syntax, element, coordinate, or limit errors.

**Example** `ChemMol.atomCount (parseXyz (toXyz ChemMol.empty)) = 0`

### <a name="val-parsexyzwith"></a>`parseXyzWith`

```sml
val parseXyzWith : ChemLimits.limits -> string -> ChemMol.t
```

`parseXyzWith lim s` parses a standard XYZ or Extended XYZ record enforcing `lim`.

**Raises** [`ChemError.Error`](../../chem/sig/CHEM_ERROR.md#exn-error) on syntax, format, or exceeded `lim`.

**Example** `ChemMol.atomCount (parseXyzWith ChemLimits.strict "1\nH\nH 0.0 0.0 0.0\n") = 1`

### <a name="val-toxyz"></a>`toXyz`

```sml
val toXyz : ChemMol.t -> string
```

`toXyz mol` formats `mol` as an XYZ (or Extended XYZ if `Lattice` property is present) string.

**Example** `String.isPrefix "0\n" (toXyz ChemMol.empty)`

### <a name="val-perceivebonds"></a>`perceiveBonds`

```sml
val perceiveBonds : ChemLimits.limits -> ChemMol.t -> ChemMol.t
```

`perceiveBonds lim mol` infers covalent single bonds from 3D coordinates using [`Geom3dSpatial`](../../geom3d/str/Geom3dSpatial.md) and covalent radii.

**Raises** [`ChemError.Error`](../../chem/sig/CHEM_ERROR.md#exn-error) if `mol` has more than 1 atom and no conformer, or if `lim` is exceeded.

**Example** `ChemMol.bondCount (perceiveBonds ChemLimits.defaults ChemMol.empty) = 0`

## Chemical Markup Language (CML)

### <a name="val-parsecml"></a>`parseCml`

```sml
val parseCml : string -> ChemMol.t
```

`parseCml s` parses a Chemical Markup Language XML document using [`ChemLimits.defaults`](../../chem/sig/CHEM_LIMITS.md#val-defaults).

**Raises** [`ChemError.Error`](../../chem/sig/CHEM_ERROR.md#exn-error) on XML, CML structure, or limit errors.

**Example** `ChemMol.atomCount (parseCml (toCml ChemMol.empty)) = 0`

### <a name="val-parsecmlwith"></a>`parseCmlWith`

```sml
val parseCmlWith : ChemLimits.limits -> string -> ChemMol.t
```

`parseCmlWith lim s` parses a CML XML document enforcing `lim`.

**Raises** [`ChemError.Error`](../../chem/sig/CHEM_ERROR.md#exn-error) on XML, CML structure, or exceeded `lim`.

**Example** `ChemMol.atomCount (parseCmlWith ChemLimits.strict "<molecule/>") = 0`

### <a name="val-tocml"></a>`toCml`

```sml
val toCml : ChemMol.t -> string
```

`toCml mol` formats `mol` as a CML XML document via `lib/xml`.

**Example** `String.isSubstring "<molecule" (toCml ChemMol.empty)`

## CommonChem JSON

### <a name="val-parsecommonchemjson"></a>`parseCommonChemJson`

```sml
val parseCommonChemJson : string -> ChemMol.t
```

`parseCommonChemJson s` parses a CommonChem JSON document using [`ChemLimits.defaults`](../../chem/sig/CHEM_LIMITS.md#val-defaults).

**Raises** [`ChemError.Error`](../../chem/sig/CHEM_ERROR.md#exn-error) on JSON, schema, or limit errors.

**Example** `ChemMol.atomCount (parseCommonChemJson (toCommonChemJson ChemMol.empty)) = 0`

### <a name="val-parsecommonchemjsonwith"></a>`parseCommonChemJsonWith`

```sml
val parseCommonChemJsonWith : ChemLimits.limits -> string -> ChemMol.t
```

`parseCommonChemJsonWith lim s` parses a CommonChem JSON document enforcing `lim`.

**Raises** [`ChemError.Error`](../../chem/sig/CHEM_ERROR.md#exn-error) on JSON, schema, or exceeded `lim`.

**Example** `ChemMol.bondCount (parseCommonChemJsonWith ChemLimits.strict (toCommonChemJson ChemMol.empty)) = 0`

### <a name="val-tocommonchemjson"></a>`toCommonChemJson`

```sml
val toCommonChemJson : ChemMol.t -> string
```

`toCommonChemJson mol` formats `mol` in CommonChem JSON format via `lib/json`.

**Example** `String.isSubstring "\"commonchem\"" (toCommonChemJson ChemMol.empty)`

## See also

`CHEM_MOL`, `CHEM_PERCEIVE`, `CHEM_LIMITS`, `ByteSource`, `Xml`, `Json`

---

<sub>Generated by runedoc from lib/chem/io/chem\_molfile\_sig.sml; do not edit.</sub>
