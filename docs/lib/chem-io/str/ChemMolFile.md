# structure ChemMolFile

[Chemistry File I/O, Line Notations, and REPL Printers](../README.md) &rsaquo; Science and engineering &rsaquo; [Structures](../structures.md) &rsaquo; **ChemMolFile**

|  |  |
| --- | --- |
| Signature | [`CHEM_MOLFILE`](../sig/CHEM_MOLFILE.md) |
| Status | required |
| Members | 21 |
| Tests | not listed |
| Source | [lib/chem/io/chem\_molfile.sml](../../../../lib/chem/io/chem_molfile.sml) |

## Synopsis

```sml
structure ChemMolFile :> CHEM_MOLFILE
```

Small-molecule file format parsers, writers, and constant-memory
compressed SDF streaming.

## Members

What each means is on [`CHEM_MOLFILE`](../sig/CHEM_MOLFILE.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| val | [`parseCml`](../sig/CHEM_MOLFILE.md#val-parsecml) | `string -> ChemMol.t` |
| val | [`parseCmlWith`](../sig/CHEM_MOLFILE.md#val-parsecmlwith) | `{maxAtoms : int, maxBonds : int, maxCifColumns : int, maxCifRows : int, maxConformers : int, maxCubeGridPoints : IntInf.int, maxDecompressedBytes : IntInf.int, maxInputBytes : IntInf.int, maxMatchStates : int, maxMcsStates : int, maxRecursiveSmartsDepth : int, maxRingSize : int, maxRings : int, maxSmilesBranchDepth : int, maxSymOps : int} -> string -> ChemMol.t` |
| val | [`parseCommonChemJson`](../sig/CHEM_MOLFILE.md#val-parsecommonchemjson) | `string -> ChemMol.t` |
| val | [`parseCommonChemJsonWith`](../sig/CHEM_MOLFILE.md#val-parsecommonchemjsonwith) | `{maxAtoms : int, maxBonds : int, maxCifColumns : int, maxCifRows : int, maxConformers : int, maxCubeGridPoints : IntInf.int, maxDecompressedBytes : IntInf.int, maxInputBytes : IntInf.int, maxMatchStates : int, maxMcsStates : int, maxRecursiveSmartsDepth : int, maxRingSize : int, maxRings : int, maxSmilesBranchDepth : int, maxSymOps : int} -> string -> ChemMol.t` |
| val | [`parseMol`](../sig/CHEM_MOLFILE.md#val-parsemol) | `string -> ChemMol.t` |
| val | [`parseMol2`](../sig/CHEM_MOLFILE.md#val-parsemol2) | `string -> ChemMol.t` |
| val | [`parseMol2With`](../sig/CHEM_MOLFILE.md#val-parsemol2with) | `{maxAtoms : int, maxBonds : int, maxCifColumns : int, maxCifRows : int, maxConformers : int, maxCubeGridPoints : IntInf.int, maxDecompressedBytes : IntInf.int, maxInputBytes : IntInf.int, maxMatchStates : int, maxMcsStates : int, maxRecursiveSmartsDepth : int, maxRingSize : int, maxRings : int, maxSmilesBranchDepth : int, maxSymOps : int} -> string -> ChemMol.t` |
| val | [`parseMolWith`](../sig/CHEM_MOLFILE.md#val-parsemolwith) | `{maxAtoms : int, maxBonds : int, maxCifColumns : int, maxCifRows : int, maxConformers : int, maxCubeGridPoints : IntInf.int, maxDecompressedBytes : IntInf.int, maxInputBytes : IntInf.int, maxMatchStates : int, maxMcsStates : int, maxRecursiveSmartsDepth : int, maxRingSize : int, maxRings : int, maxSmilesBranchDepth : int, maxSymOps : int} -> string -> ChemMol.t` |
| val | [`parseSdf`](../sig/CHEM_MOLFILE.md#val-parsesdf) | `string -> ChemMol.t list` |
| val | [`parseSdfWith`](../sig/CHEM_MOLFILE.md#val-parsesdfwith) | `{maxAtoms : int, maxBonds : int, maxCifColumns : int, maxCifRows : int, maxConformers : int, maxCubeGridPoints : IntInf.int, maxDecompressedBytes : IntInf.int, maxInputBytes : IntInf.int, maxMatchStates : int, maxMcsStates : int, maxRecursiveSmartsDepth : int, maxRingSize : int, maxRings : int, maxSmilesBranchDepth : int, maxSymOps : int} -> string -> ChemMol.t list` |
| val | [`parseXyz`](../sig/CHEM_MOLFILE.md#val-parsexyz) | `string -> ChemMol.t` |
| val | [`parseXyzWith`](../sig/CHEM_MOLFILE.md#val-parsexyzwith) | `{maxAtoms : int, maxBonds : int, maxCifColumns : int, maxCifRows : int, maxConformers : int, maxCubeGridPoints : IntInf.int, maxDecompressedBytes : IntInf.int, maxInputBytes : IntInf.int, maxMatchStates : int, maxMcsStates : int, maxRecursiveSmartsDepth : int, maxRingSize : int, maxRings : int, maxSmilesBranchDepth : int, maxSymOps : int} -> string -> ChemMol.t` |
| val | [`perceiveBonds`](../sig/CHEM_MOLFILE.md#val-perceivebonds) | `{maxAtoms : int, maxBonds : int, maxCifColumns : int, maxCifRows : int, maxConformers : int, maxCubeGridPoints : IntInf.int, maxDecompressedBytes : IntInf.int, maxInputBytes : IntInf.int, maxMatchStates : int, maxMcsStates : int, maxRecursiveSmartsDepth : int, maxRingSize : int, maxRings : int, maxSmilesBranchDepth : int, maxSymOps : int} -> ChemMol.t -> ChemMol.t` |
| val | [`toCml`](../sig/CHEM_MOLFILE.md#val-tocml) | `ChemMol.t -> string` |
| val | [`toCommonChemJson`](../sig/CHEM_MOLFILE.md#val-tocommonchemjson) | `ChemMol.t -> string` |
| val | [`toMol2`](../sig/CHEM_MOLFILE.md#val-tomol2) | `ChemMol.t -> string` |
| val | [`toMolV2000`](../sig/CHEM_MOLFILE.md#val-tomolv2000) | `ChemMol.t -> string` |
| val | [`toMolV3000`](../sig/CHEM_MOLFILE.md#val-tomolv3000) | `ChemMol.t -> string` |
| val | [`toSdf`](../sig/CHEM_MOLFILE.md#val-tosdf) | `ChemMol.t list -> string` |
| val | [`toXyz`](../sig/CHEM_MOLFILE.md#val-toxyz) | `ChemMol.t -> string` |
| structure | [`SdfStream`](../str/ChemMolFile.SdfStream.md) |  |

---

<sub>Generated by runedoc from lib/chem/io/chem\_molfile.sml; do not edit.</sub>
