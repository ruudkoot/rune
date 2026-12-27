# structure ChemQuantumIo

[Chemistry File I/O, Line Notations, and REPL Printers](../README.md) &rsaquo; Science and engineering &rsaquo; [Structures](../structures.md) &rsaquo; **ChemQuantumIo**

|  |  |
| --- | --- |
| Signature | [`CHEM_QUANTUM_IO`](../sig/CHEM_QUANTUM_IO.md) |
| Status | required |
| Members | 14 |
| Tests | not listed |
| Source | [lib/chem/io/chem\_quantum\_io.sml](../../../../lib/chem/io/chem_quantum_io.sml) |

## Synopsis

```sml
structure ChemQuantumIo :> CHEM_QUANTUM_IO
```

Gaussian Cube volumetric I/O, Molden basis/MO/frequency codecs, and
streaming ORCA/Gaussian/Psi4 log parsers.

## Members

What each means is on [`CHEM_QUANTUM_IO`](../sig/CHEM_QUANTUM_IO.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`qc_result`](../sig/CHEM_QUANTUM_IO.md#type-qc_result) | `{atomicNums : int vector, basisCount : int, converged : bool, coords : {x : real, y : real, z : real} vector, dipole : {dx : real, dy : real, dz : real} option, homoIndex : int option, lowdinCharges : real vector option, moEnergies : real vector, mulCharges : real vector option, program : string, scfEnergies : real list, vibFreqs : real vector}` |
| val | [`parseCube`](../sig/CHEM_QUANTUM_IO.md#val-parsecube) | `string -> {atomicNums : int vector, axes : {dx : real, dy : real, dz : real} * {dx : real, dy : real, dz : real} * {dx : real, dy : real, dz : real}, charges : real vector, comment : string, coords : {x : real, y : real, z : real} vector, counts : int * int * int, origin : {x : real, y : real, z : real}, title : string, values : real vector}` |
| val | [`parseCubeWith`](../sig/CHEM_QUANTUM_IO.md#val-parsecubewith) | `{maxAtoms : int, maxBonds : int, maxCifColumns : int, maxCifRows : int, maxConformers : int, maxCubeGridPoints : IntInf.int, maxDecompressedBytes : IntInf.int, maxInputBytes : IntInf.int, maxMatchStates : int, maxMcsStates : int, maxRecursiveSmartsDepth : int, maxRingSize : int, maxRings : int, maxSmilesBranchDepth : int, maxSymOps : int} -> string -> {atomicNums : int vector, axes : {dx : real, dy : real, dz : real} * {dx : real, dy : real, dz : real} * {dx : real, dy : real, dz : real}, charges : real vector, comment : string, coords : {x : real, y : real, z : real} vector, counts : int * int * int, origin : {x : real, y : real, z : real}, title : string, values : real vector}` |
| val | [`parseGaussianLog`](../sig/CHEM_QUANTUM_IO.md#val-parsegaussianlog) | `string -> qc_result` |
| val | [`parseGaussianLogWith`](../sig/CHEM_QUANTUM_IO.md#val-parsegaussianlogwith) | `{maxAtoms : int, maxBonds : int, maxCifColumns : int, maxCifRows : int, maxConformers : int, maxCubeGridPoints : IntInf.int, maxDecompressedBytes : IntInf.int, maxInputBytes : IntInf.int, maxMatchStates : int, maxMcsStates : int, maxRecursiveSmartsDepth : int, maxRingSize : int, maxRings : int, maxSmilesBranchDepth : int, maxSymOps : int} -> string -> qc_result` |
| val | [`parseMolden`](../sig/CHEM_QUANTUM_IO.md#val-parsemolden) | `string -> {atoms : {atomicNum : int, pos : {x : real, y : real, z : real}, symbol : string} vector, mos : {coeffs : real vector, energy : real, occupation : real, spin : string, symmetry : string} list, shells : {atomIdx : int, kind : ChemQuantum.gto_shell_kind, primitives : {alpha : real, coeff : real} list} list, spherical : {d : bool, f : bool, g : bool}, vibFreqs : real list, vibModes : {dx : real, dy : real, dz : real} vector list}` |
| val | [`parseMoldenWith`](../sig/CHEM_QUANTUM_IO.md#val-parsemoldenwith) | `{maxAtoms : int, maxBonds : int, maxCifColumns : int, maxCifRows : int, maxConformers : int, maxCubeGridPoints : IntInf.int, maxDecompressedBytes : IntInf.int, maxInputBytes : IntInf.int, maxMatchStates : int, maxMcsStates : int, maxRecursiveSmartsDepth : int, maxRingSize : int, maxRings : int, maxSmilesBranchDepth : int, maxSymOps : int} -> string -> {atoms : {atomicNum : int, pos : {x : real, y : real, z : real}, symbol : string} vector, mos : {coeffs : real vector, energy : real, occupation : real, spin : string, symmetry : string} list, shells : {atomIdx : int, kind : ChemQuantum.gto_shell_kind, primitives : {alpha : real, coeff : real} list} list, spherical : {d : bool, f : bool, g : bool}, vibFreqs : real list, vibModes : {dx : real, dy : real, dz : real} vector list}` |
| val | [`parseOrcaLog`](../sig/CHEM_QUANTUM_IO.md#val-parseorcalog) | `string -> qc_result` |
| val | [`parseOrcaLogWith`](../sig/CHEM_QUANTUM_IO.md#val-parseorcalogwith) | `{maxAtoms : int, maxBonds : int, maxCifColumns : int, maxCifRows : int, maxConformers : int, maxCubeGridPoints : IntInf.int, maxDecompressedBytes : IntInf.int, maxInputBytes : IntInf.int, maxMatchStates : int, maxMcsStates : int, maxRecursiveSmartsDepth : int, maxRingSize : int, maxRings : int, maxSmilesBranchDepth : int, maxSymOps : int} -> string -> qc_result` |
| val | [`parsePsi4Log`](../sig/CHEM_QUANTUM_IO.md#val-parsepsi4log) | `string -> qc_result` |
| val | [`parsePsi4LogWith`](../sig/CHEM_QUANTUM_IO.md#val-parsepsi4logwith) | `{maxAtoms : int, maxBonds : int, maxCifColumns : int, maxCifRows : int, maxConformers : int, maxCubeGridPoints : IntInf.int, maxDecompressedBytes : IntInf.int, maxInputBytes : IntInf.int, maxMatchStates : int, maxMcsStates : int, maxRecursiveSmartsDepth : int, maxRingSize : int, maxRings : int, maxSmilesBranchDepth : int, maxSymOps : int} -> string -> qc_result` |
| val | [`parseQcLog`](../sig/CHEM_QUANTUM_IO.md#val-parseqclog) | `string -> qc_result` |
| val | [`toCube`](../sig/CHEM_QUANTUM_IO.md#val-tocube) | `{atomicNums : int vector, axes : {dx : real, dy : real, dz : real} * {dx : real, dy : real, dz : real} * {dx : real, dy : real, dz : real}, charges : real vector, comment : string, coords : {x : real, y : real, z : real} vector, counts : int * int * int, origin : {x : real, y : real, z : real}, title : string, values : real vector} -> string` |
| val | [`toMolden`](../sig/CHEM_QUANTUM_IO.md#val-tomolden) | `{atoms : {atomicNum : int, pos : {x : real, y : real, z : real}, symbol : string} vector, mos : {coeffs : real vector, energy : real, occupation : real, spin : string, symmetry : string} list, shells : {atomIdx : int, kind : ChemQuantum.gto_shell_kind, primitives : {alpha : real, coeff : real} list} list, spherical : {d : bool, f : bool, g : bool}, vibFreqs : real list, vibModes : {dx : real, dy : real, dz : real} vector list} -> string` |

---

<sub>Generated by runedoc from lib/chem/io/chem\_quantum\_io.sml; do not edit.</sub>
