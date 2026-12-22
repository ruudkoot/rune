# structure ChemQuantum

[Chemistry and Molecular Modeling](../README.md) &rsaquo; Science and engineering &rsaquo; [Structures](../structures.md) &rsaquo; **ChemQuantum**

|  |  |
| --- | --- |
| Signature | [`CHEM_QUANTUM`](../sig/CHEM_QUANTUM.md) |
| Status | required |
| Members | 25 |
| Tests | not listed |
| Source | [lib/chem/chem\_quantum.sml](../../../../lib/chem/chem_quantum.sml) |

## Synopsis

```sml
structure ChemQuantum :> CHEM_QUANTUM
```

Gaussian Cube volumetric I/O, 256-case Marching Cubes isosurface
extraction, Molden GTO/MO/frequency evaluation, streaming ORCA/Gaussian/Psi4
log parsers, and Huckel molecular orbital solver.

## Members

What each means is on [`CHEM_QUANTUM`](../sig/CHEM_QUANTUM.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`cube_grid`](../sig/CHEM_QUANTUM.md#type-cube_grid) | `{atomicNums : int vector, axes : {dx : real, dy : real, dz : real} * {dx : real, dy : real, dz : real} * {dx : real, dy : real, dz : real}, charges : real vector, comment : string, coords : {x : real, y : real, z : real} vector, counts : int * int * int, origin : {x : real, y : real, z : real}, title : string, values : real vector}` |
| type | [`gto_primitive`](../sig/CHEM_QUANTUM.md#type-gto_primitive) | `{alpha : real, coeff : real}` |
| type | [`gto_shell`](../sig/CHEM_QUANTUM.md#type-gto_shell) | `{atomIdx : int, kind : gto_shell_kind, primitives : gto_primitive list}` |
| datatype | [`gto_shell_kind`](../sig/CHEM_QUANTUM.md#type-gto_shell_kind) | `ShellS` &#124; `ShellP` &#124; `ShellD` &#124; `ShellF` &#124; `ShellG` |
| type | [`huckel_result`](../sig/CHEM_QUANTUM.md#type-huckel_result) | `{bondOrders : (int * int * real) list, charges : real vector, energies : real vector, homoIndex : int option, lumoIndex : int option, orbitals : real vector vector, piAtomIndices : int vector, totalPiEnergy : real}` |
| type | [`isosurface`](../sig/CHEM_QUANTUM.md#type-isosurface) | `{normals : {dx : real, dy : real, dz : real} vector, triangles : (int * int * int) vector, vertices : {x : real, y : real, z : real} vector}` |
| type | [`mo_orbital`](../sig/CHEM_QUANTUM.md#type-mo_orbital) | `{coeffs : real vector, energy : real, occupation : real, spin : string, symmetry : string}` |
| type | [`molden_doc`](../sig/CHEM_QUANTUM.md#type-molden_doc) | `{atoms : {atomicNum : int, pos : {x : real, y : real, z : real}, symbol : string} vector, mos : mo_orbital list, shells : gto_shell list, spherical : {d : bool, f : bool, g : bool}, vibFreqs : real list, vibModes : {dx : real, dy : real, dz : real} vector list}` |
| type | [`qc_result`](../sig/CHEM_QUANTUM.md#type-qc_result) | `{atomicNums : int vector, basisCount : int, converged : bool, coords : {x : real, y : real, z : real} vector, dipole : {dx : real, dy : real, dz : real} option, homoIndex : int option, lowdinCharges : real vector option, moEnergies : real vector, mulCharges : real vector option, program : string, scfEnergies : real list, vibFreqs : real vector}` |
| val | [`evaluateMoOnGrid`](../sig/CHEM_QUANTUM.md#val-evaluatemoongrid) | `{axes : {dx : real, dy : real, dz : real} * {dx : real, dy : real, dz : real} * {dx : real, dy : real, dz : real}, counts : int * int * int, limits : {maxAtoms : int, maxBonds : int, maxCifColumns : int, maxCifRows : int, maxConformers : int, maxCubeGridPoints : IntInf.int, maxDecompressedBytes : IntInf.int, maxInputBytes : IntInf.int, maxMatchStates : int, maxMcsStates : int, maxRecursiveSmartsDepth : int, maxRingSize : int, maxRings : int, maxSmilesBranchDepth : int, maxSymOps : int}, origin : {x : real, y : real, z : real}} -> molden_doc -> int -> cube_grid` |
| val | [`huckelMo`](../sig/CHEM_QUANTUM.md#val-huckelmo) | `{alpha : real, beta : real} -> ChemMol.t -> huckel_result` |
| val | [`marchingCubes`](../sig/CHEM_QUANTUM.md#val-marchingcubes) | `{isoLevel : real} -> cube_grid -> isosurface` |
| val | [`parseCube`](../sig/CHEM_QUANTUM.md#val-parsecube) | `string -> cube_grid` |
| val | [`parseCubeWith`](../sig/CHEM_QUANTUM.md#val-parsecubewith) | `{maxAtoms : int, maxBonds : int, maxCifColumns : int, maxCifRows : int, maxConformers : int, maxCubeGridPoints : IntInf.int, maxDecompressedBytes : IntInf.int, maxInputBytes : IntInf.int, maxMatchStates : int, maxMcsStates : int, maxRecursiveSmartsDepth : int, maxRingSize : int, maxRings : int, maxSmilesBranchDepth : int, maxSymOps : int} -> string -> cube_grid` |
| val | [`parseGaussianLog`](../sig/CHEM_QUANTUM.md#val-parsegaussianlog) | `string -> qc_result` |
| val | [`parseGaussianLogWith`](../sig/CHEM_QUANTUM.md#val-parsegaussianlogwith) | `{maxAtoms : int, maxBonds : int, maxCifColumns : int, maxCifRows : int, maxConformers : int, maxCubeGridPoints : IntInf.int, maxDecompressedBytes : IntInf.int, maxInputBytes : IntInf.int, maxMatchStates : int, maxMcsStates : int, maxRecursiveSmartsDepth : int, maxRingSize : int, maxRings : int, maxSmilesBranchDepth : int, maxSymOps : int} -> string -> qc_result` |
| val | [`parseMolden`](../sig/CHEM_QUANTUM.md#val-parsemolden) | `string -> molden_doc` |
| val | [`parseMoldenWith`](../sig/CHEM_QUANTUM.md#val-parsemoldenwith) | `{maxAtoms : int, maxBonds : int, maxCifColumns : int, maxCifRows : int, maxConformers : int, maxCubeGridPoints : IntInf.int, maxDecompressedBytes : IntInf.int, maxInputBytes : IntInf.int, maxMatchStates : int, maxMcsStates : int, maxRecursiveSmartsDepth : int, maxRingSize : int, maxRings : int, maxSmilesBranchDepth : int, maxSymOps : int} -> string -> molden_doc` |
| val | [`parseOrcaLog`](../sig/CHEM_QUANTUM.md#val-parseorcalog) | `string -> qc_result` |
| val | [`parseOrcaLogWith`](../sig/CHEM_QUANTUM.md#val-parseorcalogwith) | `{maxAtoms : int, maxBonds : int, maxCifColumns : int, maxCifRows : int, maxConformers : int, maxCubeGridPoints : IntInf.int, maxDecompressedBytes : IntInf.int, maxInputBytes : IntInf.int, maxMatchStates : int, maxMcsStates : int, maxRecursiveSmartsDepth : int, maxRingSize : int, maxRings : int, maxSmilesBranchDepth : int, maxSymOps : int} -> string -> qc_result` |
| val | [`parsePsi4Log`](../sig/CHEM_QUANTUM.md#val-parsepsi4log) | `string -> qc_result` |
| val | [`parsePsi4LogWith`](../sig/CHEM_QUANTUM.md#val-parsepsi4logwith) | `{maxAtoms : int, maxBonds : int, maxCifColumns : int, maxCifRows : int, maxConformers : int, maxCubeGridPoints : IntInf.int, maxDecompressedBytes : IntInf.int, maxInputBytes : IntInf.int, maxMatchStates : int, maxMcsStates : int, maxRecursiveSmartsDepth : int, maxRingSize : int, maxRings : int, maxSmilesBranchDepth : int, maxSymOps : int} -> string -> qc_result` |
| val | [`parseQcLog`](../sig/CHEM_QUANTUM.md#val-parseqclog) | `string -> qc_result` |
| val | [`toCube`](../sig/CHEM_QUANTUM.md#val-tocube) | `cube_grid -> string` |
| val | [`toMolden`](../sig/CHEM_QUANTUM.md#val-tomolden) | `molden_doc -> string` |

---

<sub>Generated by runedoc from lib/chem/chem\_quantum.sml; do not edit.</sub>
