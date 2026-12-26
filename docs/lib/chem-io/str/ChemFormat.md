# structure ChemFormat

[Chemistry File I/O, Line Notations, and REPL Printers](../README.md) &rsaquo; Science and engineering &rsaquo; [Structures](../structures.md) &rsaquo; **ChemFormat**

|  |  |
| --- | --- |
| Signature | [`CHEM_FORMAT`](../sig/CHEM_FORMAT.md) |
| Status | required |
| Members | 15 |
| Tests | not listed |
| Source | [lib/chem/io/chem\_format.sml](../../../../lib/chem/io/chem_format.sml) |

## Synopsis

```sml
structure ChemFormat :> CHEM_FORMAT
```

Unified chemical format detection, transparent decompression, molecule
dispatch, and Wadler-Lindig [`Pretty.doc`](../../pretty/sig/PRETTY.md#type-doc) structural formatters.

## Members

What each means is on [`CHEM_FORMAT`](../sig/CHEM_FORMAT.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`format`](../sig/CHEM_FORMAT.md#type-format) | `Smiles` &#124; `CxSmiles` &#124; `Selfies` &#124; `Inchi` &#124; `MolV2000` &#124; `MolV3000` &#124; `Sdf` &#124; `Mol2` &#124; `Xyz` &#124; `ExtXyz` &#124; `Cml` &#124; `CommonChemJson` &#124; `Pdb` &#124; `Mmcif` &#124; `Cif` &#124; `Poscar` &#124; `Cube` &#124; `Molden` &#124; `OrcaLog` &#124; `GaussianLog` &#124; `Psi4Log` |
| val | [`bioToDoc`](../sig/CHEM_FORMAT.md#val-biotodoc) | `{ascii : bool, maxChains : int} -> {conect : (int * int) list, id : string, models : {chains : {id : string, residues : {atoms : {altLoc : string, atomicNum : int, bFactor : real, charge : string, element : string, isHet : bool, name : string, occupancy : real, pos : {x : real, y : real, z : real}, serial : int} vector, iCode : string, isHet : bool, name : string, secStruct : ChemBio.sec_struct, seqId : int} vector} vector, id : int} vector, spaceGroup : string option, title : string, unitCell : {a : real, alpha : real, b : real, beta : real, c : real, gamma : real} option} -> unit Pretty.doc` |
| val | [`crystalToDoc`](../sig/CHEM_FORMAT.md#val-crystaltodoc) | `{ascii : bool, maxSites : int} -> {cell : {a : {dx : real, dy : real, dz : real}, b : {dx : real, dy : real, dz : real}, c : {dx : real, dy : real, dz : real}, periodic : bool * bool * bool}, hallNumber : int option, sites : {atomicNum : int, charge : real, frac : real * real * real, label : string, occupancy : real} vector, spaceGroup : string option, title : string} -> unit Pretty.doc` |
| val | [`decompressBytes`](../sig/CHEM_FORMAT.md#val-decompressbytes) | `{maxAtoms : int, maxBonds : int, maxCifColumns : int, maxCifRows : int, maxConformers : int, maxCubeGridPoints : IntInf.int, maxDecompressedBytes : IntInf.int, maxInputBytes : IntInf.int, maxMatchStates : int, maxMcsStates : int, maxRecursiveSmartsDepth : int, maxRingSize : int, maxRings : int, maxSmilesBranchDepth : int, maxSymOps : int} -> Word8Vector.vector -> Word8Vector.vector` |
| val | [`decompressIfNeeded`](../sig/CHEM_FORMAT.md#val-decompressifneeded) | `{maxAtoms : int, maxBonds : int, maxCifColumns : int, maxCifRows : int, maxConformers : int, maxCubeGridPoints : IntInf.int, maxDecompressedBytes : IntInf.int, maxInputBytes : IntInf.int, maxMatchStates : int, maxMcsStates : int, maxRecursiveSmartsDepth : int, maxRingSize : int, maxRings : int, maxSmilesBranchDepth : int, maxSymOps : int} -> string -> string` |
| val | [`detectFormat`](../sig/CHEM_FORMAT.md#val-detectformat) | `{content : string, filename : string option} -> format option` |
| val | [`formatFromName`](../sig/CHEM_FORMAT.md#val-formatfromname) | `string -> format option` |
| val | [`formatName`](../sig/CHEM_FORMAT.md#val-formatname) | `format -> string` |
| val | [`molToDoc`](../sig/CHEM_FORMAT.md#val-moltodoc) | `{ascii : bool, maxAtoms : int} -> ChemMol.t -> unit Pretty.doc` |
| val | [`qcToDoc`](../sig/CHEM_FORMAT.md#val-qctodoc) | `{ascii : bool} -> {atomicNums : int vector, basisCount : int, converged : bool, coords : {x : real, y : real, z : real} vector, dipole : {dx : real, dy : real, dz : real} option, homoIndex : int option, lowdinCharges : real vector option, moEnergies : real vector, mulCharges : real vector option, program : string, scfEnergies : real list, vibFreqs : real vector} -> unit Pretty.doc` |
| val | [`reactionToDoc`](../sig/CHEM_FORMAT.md#val-reactiontodoc) | `{ascii : bool, maxAtoms : int} -> ChemReaction.reaction -> unit Pretty.doc` |
| val | [`readMol`](../sig/CHEM_FORMAT.md#val-readmol) | `{maxAtoms : int, maxBonds : int, maxCifColumns : int, maxCifRows : int, maxConformers : int, maxCubeGridPoints : IntInf.int, maxDecompressedBytes : IntInf.int, maxInputBytes : IntInf.int, maxMatchStates : int, maxMcsStates : int, maxRecursiveSmartsDepth : int, maxRingSize : int, maxRings : int, maxSmilesBranchDepth : int, maxSymOps : int} -> {content : string, filename : string option} -> ChemMol.t` |
| val | [`readMolFile`](../sig/CHEM_FORMAT.md#val-readmolfile) | `{maxAtoms : int, maxBonds : int, maxCifColumns : int, maxCifRows : int, maxConformers : int, maxCubeGridPoints : IntInf.int, maxDecompressedBytes : IntInf.int, maxInputBytes : IntInf.int, maxMatchStates : int, maxMcsStates : int, maxRecursiveSmartsDepth : int, maxRingSize : int, maxRings : int, maxSmilesBranchDepth : int, maxSymOps : int} -> string -> ChemMol.t` |
| val | [`writeMol`](../sig/CHEM_FORMAT.md#val-writemol) | `format -> ChemMol.t -> string` |
| val | [`writeMolFile`](../sig/CHEM_FORMAT.md#val-writemolfile) | `format -> string -> ChemMol.t -> unit` |

---

<sub>Generated by runedoc from lib/chem/io/chem\_format.sml; do not edit.</sub>
