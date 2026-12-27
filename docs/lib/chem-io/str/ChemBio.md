# structure ChemBio

[Chemistry File I/O, Line Notations, and REPL Printers](../README.md) &rsaquo; Science and engineering &rsaquo; [Structures](../structures.md) &rsaquo; **ChemBio**

|  |  |
| --- | --- |
| Signature | [`CHEM_BIO`](../sig/CHEM_BIO.md) |
| Status | required |
| Members | 23 |
| Tests | not listed |
| Source | [lib/chem/io/chem\_bio.sml](../../../../lib/chem/io/chem_bio.sml) |

## Synopsis

```sml
structure ChemBio :> CHEM_BIO
```

Macromolecular structural biology hierarchy, bounded streaming PDB and
PDBx/mmCIF I/O, CHARMM/NAMD DCD trajectories, and structural analyses.

## Members

What each means is on [`CHEM_BIO`](../sig/CHEM_BIO.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`bio_atom`](../sig/CHEM_BIO.md#type-bio_atom) | `{altLoc : string, atomicNum : int, bFactor : real, charge : string, element : string, isHet : bool, name : string, occupancy : real, pos : {x : real, y : real, z : real}, serial : int}` |
| type | [`chain`](../sig/CHEM_BIO.md#type-chain) | `{id : string, residues : residue vector}` |
| type | [`dcd_trajectory`](../sig/CHEM_BIO.md#type-dcd_trajectory) | `{deltaT : real, frames : {x : real, y : real, z : real} vector vector, nAtoms : int, unitCells : (real * real * real * real * real * real) option vector}` |
| type | [`model`](../sig/CHEM_BIO.md#type-model) | `{chains : chain vector, id : int}` |
| type | [`residue`](../sig/CHEM_BIO.md#type-residue) | `{atoms : bio_atom vector, iCode : string, isHet : bool, name : string, secStruct : sec_struct, seqId : int}` |
| datatype | [`sec_struct`](../sig/CHEM_BIO.md#type-sec_struct) | `Coil` &#124; `HelixAlpha` &#124; `Helix310` &#124; `HelixPi` &#124; `StrandBeta` &#124; `Turn` &#124; `Bend` |
| type | [`structure_bio`](../sig/CHEM_BIO.md#type-structure_bio) | `{conect : (int * int) list, id : string, models : model vector, spaceGroup : string option, title : string, unitCell : {a : real, alpha : real, b : real, beta : real, c : real, gamma : real} option}` |
| val | [`assignSecondaryStructure`](../sig/CHEM_BIO.md#val-assignsecondarystructure) | `model -> model` |
| val | [`extractLigand`](../sig/CHEM_BIO.md#val-extractligand) | `{chainId : string, resName : string option, seqId : int} -> structure_bio -> ChemMol.t` |
| val | [`fasta`](../sig/CHEM_BIO.md#val-fasta) | `structure_bio -> (string * string) list` |
| val | [`parseMmcif`](../sig/CHEM_BIO.md#val-parsemmcif) | `string -> structure_bio` |
| val | [`parseMmcifWith`](../sig/CHEM_BIO.md#val-parsemmcifwith) | `{maxAtoms : int, maxBonds : int, maxCifColumns : int, maxCifRows : int, maxConformers : int, maxCubeGridPoints : IntInf.int, maxDecompressedBytes : IntInf.int, maxInputBytes : IntInf.int, maxMatchStates : int, maxMcsStates : int, maxRecursiveSmartsDepth : int, maxRingSize : int, maxRings : int, maxSmilesBranchDepth : int, maxSymOps : int} -> string -> structure_bio` |
| val | [`parsePdb`](../sig/CHEM_BIO.md#val-parsepdb) | `string -> structure_bio` |
| val | [`parsePdbFile`](../sig/CHEM_BIO.md#val-parsepdbfile) | `{maxAtoms : int, maxBonds : int, maxCifColumns : int, maxCifRows : int, maxConformers : int, maxCubeGridPoints : IntInf.int, maxDecompressedBytes : IntInf.int, maxInputBytes : IntInf.int, maxMatchStates : int, maxMcsStates : int, maxRecursiveSmartsDepth : int, maxRingSize : int, maxRings : int, maxSmilesBranchDepth : int, maxSymOps : int} -> string -> structure_bio` |
| val | [`parsePdbStream`](../sig/CHEM_BIO.md#val-parsepdbstream) | `{maxAtoms : int, maxBonds : int, maxCifColumns : int, maxCifRows : int, maxConformers : int, maxCubeGridPoints : IntInf.int, maxDecompressedBytes : IntInf.int, maxInputBytes : IntInf.int, maxMatchStates : int, maxMcsStates : int, maxRecursiveSmartsDepth : int, maxRingSize : int, maxRings : int, maxSmilesBranchDepth : int, maxSymOps : int} -> ByteSource.source -> structure_bio` |
| val | [`parsePdbWith`](../sig/CHEM_BIO.md#val-parsepdbwith) | `{maxAtoms : int, maxBonds : int, maxCifColumns : int, maxCifRows : int, maxConformers : int, maxCubeGridPoints : IntInf.int, maxDecompressedBytes : IntInf.int, maxInputBytes : IntInf.int, maxMatchStates : int, maxMcsStates : int, maxRecursiveSmartsDepth : int, maxRingSize : int, maxRings : int, maxSmilesBranchDepth : int, maxSymOps : int} -> string -> structure_bio` |
| val | [`ramachandran`](../sig/CHEM_BIO.md#val-ramachandran) | `model -> {chainId : string, omegaDeg : real option, phiDeg : real option, psiDeg : real option, resName : string, seqId : int} list` |
| val | [`readDcd`](../sig/CHEM_BIO.md#val-readdcd) | `{maxAtoms : int, maxBonds : int, maxCifColumns : int, maxCifRows : int, maxConformers : int, maxCubeGridPoints : IntInf.int, maxDecompressedBytes : IntInf.int, maxInputBytes : IntInf.int, maxMatchStates : int, maxMcsStates : int, maxRecursiveSmartsDepth : int, maxRingSize : int, maxRings : int, maxSmilesBranchDepth : int, maxSymOps : int} -> Word8Vector.vector -> dcd_trajectory` |
| val | [`residueSasa`](../sig/CHEM_BIO.md#val-residuesasa) | `{nSpherePoints : int, probeRadius : real} -> model -> {chainId : string, resName : string, sasa : real, seqId : int} list` |
| val | [`superposeCa`](../sig/CHEM_BIO.md#val-superposeca) | `{mobile : model, target : model} -> {aligned : model, rmsd : real, rotation : Geom3d.mat4, translation : {dx : real, dy : real, dz : real}}` |
| val | [`toMmcif`](../sig/CHEM_BIO.md#val-tommcif) | `structure_bio -> string` |
| val | [`toPdb`](../sig/CHEM_BIO.md#val-topdb) | `structure_bio -> string` |
| val | [`writeDcd`](../sig/CHEM_BIO.md#val-writedcd) | `dcd_trajectory -> Word8Vector.vector` |

---

<sub>Generated by runedoc from lib/chem/io/chem\_bio.sml; do not edit.</sub>
