# signature CHEM_FORMAT

[Chemistry File I/O, Line Notations, and REPL Printers](../README.md) &rsaquo; Science and engineering &rsaquo; **CHEM_FORMAT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 15 of 15 entries documented |
| Tests | not listed |
| Source | [lib/chem/io/chem\_format\_sig.sml](../../../../lib/chem/io/chem_format_sig.sml) |

## Synopsis

```sml
signature CHEM_FORMAT
structure ChemFormat :> CHEM_FORMAT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ChemFormat`](../str/ChemFormat.md) | Unified chemical format detection, transparent decompression, molecule dispatch, and Wadler-Lindig `Pretty.doc` structural formatters. | [lib/chem/io/chem\_format.sml](../../../../lib/chem/io/chem_format.sml) |

Unified chemical file format enumeration, magic/extension detection,
transparent `.gz`/`.bz2`/`.xz`/`.zst` decompression, molecule dispatch,
and Wadler-Lindig [`Pretty.doc`](../../pretty/sig/PRETTY.md#type-doc) structural formatters.

## Contents

[Wadler-Lindig Pretty.doc formatters](#wadler-lindig-prettydoc-formatters)

## Interface

<pre>
signature CHEM_FORMAT =
sig
  datatype <a href="#type-format">format</a> =
      <a href="#con-smiles">Smiles</a>
    | <a href="#con-cxsmiles">CxSmiles</a>
    | <a href="#con-selfies">Selfies</a>
    | <a href="#con-inchi">Inchi</a>
    | <a href="#con-molv2000">MolV2000</a>
    | <a href="#con-molv3000">MolV3000</a>
    | <a href="#con-sdf">Sdf</a>
    | <a href="#con-mol2">Mol2</a>
    | <a href="#con-xyz">Xyz</a>
    | <a href="#con-extxyz">ExtXyz</a>
    | <a href="#con-cml">Cml</a>
    | <a href="#con-commonchemjson">CommonChemJson</a>
    | <a href="#con-pdb">Pdb</a>
    | <a href="#con-mmcif">Mmcif</a>
    | <a href="#con-cif">Cif</a>
    | <a href="#con-poscar">Poscar</a>
    | <a href="#con-cube">Cube</a>
    | <a href="#con-molden">Molden</a>
    | <a href="#con-orcalog">OrcaLog</a>
    | <a href="#con-gaussianlog">GaussianLog</a>
    | <a href="#con-psi4log">Psi4Log</a>
  val <a href="#val-formatname">formatName</a> : format -&gt; string
  val <a href="#val-formatfromname">formatFromName</a> : string -&gt; format option
  val <a href="#val-detectformat">detectFormat</a> : {<a href="#fld-detectformat.filename">filename</a> : string option, <a href="#fld-detectformat.content">content</a> : string} -&gt; format option
  val <a href="#val-decompressbytes">decompressBytes</a> : ChemLimits.limits -&gt; Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-decompressifneeded">decompressIfNeeded</a> : ChemLimits.limits -&gt; string -&gt; string
  val <a href="#val-readmol">readMol</a> : ChemLimits.limits -&gt; {<a href="#fld-readmol.filename">filename</a> : string option, <a href="#fld-readmol.content">content</a> : string} -&gt; ChemMol.t
  val <a href="#val-readmolfile">readMolFile</a> : ChemLimits.limits -&gt; string -&gt; ChemMol.t
  val <a href="#val-writemol">writeMol</a> : format -&gt; ChemMol.t -&gt; string
  val <a href="#val-writemolfile">writeMolFile</a> : format -&gt; string -&gt; ChemMol.t -&gt; unit
  val <a href="#val-moltodoc">molToDoc</a> : {<a href="#fld-moltodoc.ascii">ascii</a> : bool, <a href="#fld-moltodoc.maxatoms">maxAtoms</a> : int} -&gt; ChemMol.t -&gt; unit Pretty.doc
  val <a href="#val-reactiontodoc">reactionToDoc</a> : {<a href="#fld-reactiontodoc.ascii">ascii</a> : bool, <a href="#fld-reactiontodoc.maxatoms">maxAtoms</a> : int} -&gt; ChemReaction.reaction -&gt; unit Pretty.doc
  val <a href="#val-biotodoc">bioToDoc</a> : {<a href="#fld-biotodoc.ascii">ascii</a> : bool, <a href="#fld-biotodoc.maxchains">maxChains</a> : int} -&gt; ChemBio.structure_bio -&gt; unit Pretty.doc
  val <a href="#val-crystaltodoc">crystalToDoc</a> : {<a href="#fld-crystaltodoc.ascii">ascii</a> : bool, <a href="#fld-crystaltodoc.maxsites">maxSites</a> : int} -&gt; ChemCrystal.crystal -&gt; unit Pretty.doc
  val <a href="#val-qctodoc">qcToDoc</a> : {<a href="#fld-qctodoc.ascii">ascii</a> : bool} -&gt; ChemQuantumIo.qc_result -&gt; unit Pretty.doc
end
</pre>

### <a name="type-format"></a>`format`

```sml
datatype format =
    Smiles
  | CxSmiles
  | Selfies
  | Inchi
  | MolV2000
  | MolV3000
  | Sdf
  | Mol2
  | Xyz
  | ExtXyz
  | Cml
  | CommonChemJson
  | Pdb
  | Mmcif
  | Cif
  | Poscar
  | Cube
  | Molden
  | OrcaLog
  | GaussianLog
  | Psi4Log
```

Supported small-molecule, macromolecular, crystallographic, and quantum file formats.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-smiles"></a>`Smiles` |  | OpenSMILES line notation. |
| <a name="con-cxsmiles"></a>`CxSmiles` |  | ChemAxon Extended SMILES with `\|...\|` extensions. |
| <a name="con-selfies"></a>`Selfies` |  | Self-Referencing Embedded Strings line notation. |
| <a name="con-inchi"></a>`Inchi` |  | IUPAC International Chemical Identifier (`InChI=1S/` or `InChI=1/`). |
| <a name="con-molv2000"></a>`MolV2000` |  | MDL CTfile V2000 Molfile. |
| <a name="con-molv3000"></a>`MolV3000` |  | MDL CTfile V3000 Molfile. |
| <a name="con-sdf"></a>`Sdf` |  | MDL Structure-Data File. |
| <a name="con-mol2"></a>`Mol2` |  | Tripos SYBYL MOL2 format. |
| <a name="con-xyz"></a>`Xyz` |  | Cartesian XYZ coordinate format. |
| <a name="con-extxyz"></a>`ExtXyz` |  | Extended XYZ format with `Lattice=` and `Properties=` headers. |
| <a name="con-cml"></a>`Cml` |  | Chemical Markup Language XML format. |
| <a name="con-commonchemjson"></a>`CommonChemJson` |  | CommonChem JSON molecular exchange format. |
| <a name="con-pdb"></a>`Pdb` |  | Legacy fixed-column Protein Data Bank format. |
| <a name="con-mmcif"></a>`Mmcif` |  | Macromolecular Crystallographic Information File (PDBx/mmCIF). |
| <a name="con-cif"></a>`Cif` |  | Crystallographic Information File (CIF 1.1 / 2.0). |
| <a name="con-poscar"></a>`Poscar` |  | VASP POSCAR / CONTCAR crystal structure format. |
| <a name="con-cube"></a>`Cube` |  | Gaussian Cube 3D volumetric grid format. |
| <a name="con-molden"></a>`Molden` |  | Molden molecular orbital and basis format. |
| <a name="con-orcalog"></a>`OrcaLog` |  | ORCA quantum chemistry output log. |
| <a name="con-gaussianlog"></a>`GaussianLog` |  | Gaussian quantum chemistry output log. |
| <a name="con-psi4log"></a>`Psi4Log` |  | Psi4 quantum chemistry output log. |

### <a name="val-formatname"></a>`formatName`

```sml
val formatName : format -> string
```

`formatName fmt` returns the canonical lowercase name string for `fmt`.

**Example** `formatName Smiles = "smiles" andalso formatName MolV3000 = "mol3000"`

### <a name="val-formatfromname"></a>`formatFromName`

```sml
val formatFromName : string -> format option
```

`formatFromName s` parses a case-insensitive format name or extension alias.

**Example** `formatFromName "SMI" = SOME Smiles andalso formatFromName "unknown" = NONE`

### <a name="val-detectformat"></a>`detectFormat`

```sml
val detectFormat : {filename : string option, content : string} -> format option
```

`detectFormat {filename, content}` infers the chemical format from content signatures and filename.

Strips trailing `.gz`, `.bz2`, `.xz`, and `.zst` compression extensions before matching file extensions.

**Example** `detectFormat {filename = SOME "aspirin.sdf.gz", content = ""} = SOME Sdf`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-detectformat.filename"></a>`filename` | `string option` |  |
| <a name="fld-detectformat.content"></a>`content` | `string` |  |

### <a name="val-decompressbytes"></a>`decompressBytes`

```sml
val decompressBytes : ChemLimits.limits -> Word8Vector.vector -> Word8Vector.vector
```

`decompressBytes lim bytes` decompresses `.gz`, `.bz2`, `.xz`, or `.zst` payloads detected by magic bytes.

Enforces `#maxInputBytes lim` and `#maxDecompressedBytes lim` before and during inflation.

**Raises** [`ChemError.Error`](../../chem/sig/CHEM_ERROR.md#exn-error) with `LimitExceeded` or `Format` on bomb limits or corrupt streams.

**Example** `decompressBytes ChemLimits.defaults (Gzip.compress Deflate.Default (Byte.stringToBytes "CCO")) = Byte.stringToBytes "CCO"`

### <a name="val-decompressifneeded"></a>`decompressIfNeeded`

```sml
val decompressIfNeeded : ChemLimits.limits -> string -> string
```

`decompressIfNeeded lim s` transparently decompresses `s` if it begins with compression magic bytes.

**Raises** [`ChemError.Error`](../../chem/sig/CHEM_ERROR.md#exn-error) with `LimitExceeded` or `Format` on bomb limits or corrupt streams.

**Example** `decompressIfNeeded ChemLimits.defaults "CCO" = "CCO"`

### <a name="val-readmol"></a>`readMol`

```sml
val readMol : ChemLimits.limits -> {filename : string option, content : string} -> ChemMol.t
```

`readMol lim {filename, content}` detects the format, transparently decompresses if needed, and reads a [`ChemMol.t`](../../chem/sig/CHEM_MOL.md#type-t).

Dispatches SMILES, CXSMILES, SELFIES, InChI, V2000/V3000, SDF, MOL2, XYZ, ExtXYZ, CML, CommonChem JSON, CIF, POSCAR, PDB, mmCIF, and QC files.

**Raises** [`ChemError.Error`](../../chem/sig/CHEM_ERROR.md#exn-error) on unrecognized formats, parse errors, or exceeded limits `lim`.

**Example** `ChemMol.atomCount (readMol ChemLimits.defaults {filename = SOME "etoh.smi", content = "CCO"}) = 3`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-readmol.filename"></a>`filename` | `string option` |  |
| <a name="fld-readmol.content"></a>`content` | `string` |  |

### <a name="val-readmolfile"></a>`readMolFile`

```sml
val readMolFile : ChemLimits.limits -> string -> ChemMol.t
```

`readMolFile lim path` reads bytes from `path` under `lim`, decompresses if needed, and dispatches [`readMol`](#val-readmol).

**Raises** [`ChemError.Error`](../../chem/sig/CHEM_ERROR.md#exn-error) on I/O errors, compression bombs, unrecognized formats, or parse errors.

### <a name="val-writemol"></a>`writeMol`

```sml
val writeMol : format -> ChemMol.t -> string
```

`writeMol fmt mol` serializes `mol` in format `fmt`.

**Raises** [`ChemError.Error`](../../chem/sig/CHEM_ERROR.md#exn-error) with `Unsupported` for formats requiring volumetric/wavefunction data, or `Format` if format constraints are exceeded.

**Example** `writeMol Smiles (ChemSmiles.parse "OCC") = "CCO"`

### <a name="val-writemolfile"></a>`writeMolFile`

```sml
val writeMolFile : format -> string -> ChemMol.t -> unit
```

`writeMolFile fmt path mol` serializes `mol` in format `fmt` and writes it atomically to `path`.

Applies `.gz`, `.bz2`, `.xz`, or `.zst` compression automatically when `path` ends with that extension.

**Raises** [`ChemError.Error`](../../chem/sig/CHEM_ERROR.md#exn-error) on unsupported write formats or I/O failures.

## Wadler-Lindig Pretty.doc formatters

### <a name="val-moltodoc"></a>`molToDoc`

```sml
val molToDoc : {ascii : bool, maxAtoms : int} -> ChemMol.t -> unit Pretty.doc
```

`molToDoc {ascii, maxAtoms} mol` formats `mol` as a Wadler-Lindig `unit Pretty.doc`.

Displays title, Hill formula, mass, counts, SMILES, and up to `maxAtoms` atom entries.

**Example** `String.isSubstring "C2H6O" (Pretty.render 80 (molToDoc {ascii = true, maxAtoms = 10} (ChemSmiles.parse "CCO")))`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-moltodoc.ascii"></a>`ascii` | `bool` |  |
| <a name="fld-moltodoc.maxatoms"></a>`maxAtoms` | `int` |  |

### <a name="val-reactiontodoc"></a>`reactionToDoc`

```sml
val reactionToDoc : {ascii : bool, maxAtoms : int} -> ChemReaction.reaction -> unit Pretty.doc
```

`reactionToDoc {ascii, maxAtoms} rxn` formats `rxn` as a Wadler-Lindig `unit Pretty.doc`.

**Example** `String.isSubstring "Reaction" (Pretty.render 80 (reactionToDoc {ascii = true, maxAtoms = 10} (ChemReactionIo.parseSmirks "C.O>>CO")))`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-reactiontodoc.ascii"></a>`ascii` | `bool` |  |
| <a name="fld-reactiontodoc.maxatoms"></a>`maxAtoms` | `int` |  |

### <a name="val-biotodoc"></a>`bioToDoc`

```sml
val bioToDoc : {ascii : bool, maxChains : int} -> ChemBio.structure_bio -> unit Pretty.doc
```

`bioToDoc {ascii, maxChains} st` formats macromolecular structure `st` as a Wadler-Lindig `unit Pretty.doc`.

**Example** `String.isSubstring "Structure" (Pretty.render 80 (bioToDoc {ascii = true, maxChains = 4} (ChemBio.parsePdb "HEADER    DEMO\nEND\n")))`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-biotodoc.ascii"></a>`ascii` | `bool` |  |
| <a name="fld-biotodoc.maxchains"></a>`maxChains` | `int` |  |

### <a name="val-crystaltodoc"></a>`crystalToDoc`

```sml
val crystalToDoc : {ascii : bool, maxSites : int} -> ChemCrystal.crystal -> unit Pretty.doc
```

`crystalToDoc {ascii, maxSites} cryst` formats periodic crystal `cryst` as a Wadler-Lindig `unit Pretty.doc`.

**Example** `String.isSubstring "Crystal" (Pretty.render 80 (crystalToDoc {ascii = true, maxSites = 8} (ChemCrystalIo.parsePoscar "Cu\n1.0\n3.6 0 0\n0 3.6 0\n0 0 3.6\nCu\n1\nDirect\n0 0 0\n")))`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-crystaltodoc.ascii"></a>`ascii` | `bool` |  |
| <a name="fld-crystaltodoc.maxsites"></a>`maxSites` | `int` |  |

### <a name="val-qctodoc"></a>`qcToDoc`

```sml
val qcToDoc : {ascii : bool} -> ChemQuantumIo.qc_result -> unit Pretty.doc
```

`qcToDoc {ascii} qc` formats quantum chemistry summary `qc` as a Wadler-Lindig `unit Pretty.doc`.

**Example** `String.isSubstring "ORCA" (Pretty.render 80 (qcToDoc {ascii = true} (ChemQuantumIo.parseOrcaLog "O   R   C   A\nFINAL SINGLE POINT ENERGY     -1.0\nORCA TERMINATED NORMALLY\n")))`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-qctodoc.ascii"></a>`ascii` | `bool` |  |

## See also

`CHEM_ERROR`, `CHEM_LIMITS`, `CHEM_MOL`, `CHEM_REACTION`, [`CHEM_REACTION_IO`](../sig/CHEM_REACTION_IO.md), [`CHEM_BIO`](../sig/CHEM_BIO.md), `CHEM_CRYSTAL`, [`CHEM_CRYSTAL_IO`](../sig/CHEM_CRYSTAL_IO.md), `CHEM_QUANTUM`, [`CHEM_QUANTUM_IO`](../sig/CHEM_QUANTUM_IO.md), `Pretty`

---

<sub>Generated by runedoc from lib/chem/io/chem\_format\_sig.sml; do not edit.</sub>
