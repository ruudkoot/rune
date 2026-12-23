# structure ChemCrystal

[Chemistry and Molecular Modeling](../README.md) &rsaquo; Science and engineering &rsaquo; [Structures](../structures.md) &rsaquo; **ChemCrystal**

|  |  |
| --- | --- |
| Signature | [`CHEM_CRYSTAL`](../sig/CHEM_CRYSTAL.md) |
| Status | required |
| Members | 28 |
| Tests | not listed |
| Source | [lib/chem/chem\_crystal.sml](../../../../lib/chem/chem_crystal.sml) |

## Synopsis

```sml
structure ChemCrystal :> CHEM_CRYSTAL
```

Periodic crystal structures, exact rational symmetry operations, full 230
space groups, CIF/POSCAR/extXYZ codecs, Niggli reduction, supercells,
surface slabs, PBC neighbor lists, RDF, and powder XRD.

## Members

What each means is on [`CHEM_CRYSTAL`](../sig/CHEM_CRYSTAL.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`cell`](../sig/CHEM_CRYSTAL.md#type-cell) | `{a : {dx : real, dy : real, dz : real}, b : {dx : real, dy : real, dz : real}, c : {dx : real, dy : real, dz : real}, periodic : bool * bool * bool}` |
| type | [`crystal`](../sig/CHEM_CRYSTAL.md#type-crystal) | `{cell : cell, hallNumber : int option, sites : site vector, spaceGroup : string option, title : string}` |
| type | [`site`](../sig/CHEM_CRYSTAL.md#type-site) | `{atomicNum : int, charge : real, frac : real * real * real, label : string, occupancy : real}` |
| type | [`symop`](../sig/CHEM_CRYSTAL.md#type-symop) | `{rot : (int * int * int) * (int * int * int) * (int * int * int), trans : Rational.t * Rational.t * Rational.t}` |
| val | [`cartToFrac`](../sig/CHEM_CRYSTAL.md#val-carttofrac) | `cell -> {x : real, y : real, z : real} -> real * real * real` |
| val | [`cellVolume`](../sig/CHEM_CRYSTAL.md#val-cellvolume) | `cell -> real` |
| val | [`cutSlab`](../sig/CHEM_CRYSTAL.md#val-cutslab) | `{layers : int, miller : int * int * int, vacuum : real} -> crystal -> crystal` |
| val | [`expandSymmetry`](../sig/CHEM_CRYSTAL.md#val-expandsymmetry) | `{limits : {maxAtoms : int, maxBonds : int, maxCifColumns : int, maxCifRows : int, maxConformers : int, maxCubeGridPoints : IntInf.int, maxDecompressedBytes : IntInf.int, maxInputBytes : IntInf.int, maxMatchStates : int, maxMcsStates : int, maxRecursiveSmartsDepth : int, maxRingSize : int, maxRings : int, maxSmilesBranchDepth : int, maxSymOps : int}, tol : real} -> crystal -> symop list -> crystal` |
| val | [`fracToCart`](../sig/CHEM_CRYSTAL.md#val-fractocart) | `cell -> real * real * real -> {x : real, y : real, z : real}` |
| val | [`fromCellParams`](../sig/CHEM_CRYSTAL.md#val-fromcellparams) | `{a : real, alphaDeg : real, b : real, betaDeg : real, c : real, gammaDeg : real, periodic : bool * bool * bool} -> cell` |
| val | [`makeSupercell`](../sig/CHEM_CRYSTAL.md#val-makesupercell) | `{maxAtoms : int, maxBonds : int, maxCifColumns : int, maxCifRows : int, maxConformers : int, maxCubeGridPoints : IntInf.int, maxDecompressedBytes : IntInf.int, maxInputBytes : IntInf.int, maxMatchStates : int, maxMcsStates : int, maxRecursiveSmartsDepth : int, maxRingSize : int, maxRings : int, maxSmilesBranchDepth : int, maxSymOps : int} -> int * int * int -> crystal -> crystal` |
| val | [`neighborList`](../sig/CHEM_CRYSTAL.md#val-neighborlist) | `real -> crystal -> {dist : real, i : int, j : int, shift : int * int * int} list` |
| val | [`niggliReduce`](../sig/CHEM_CRYSTAL.md#val-nigglireduce) | `{tol : real} -> crystal -> crystal` |
| val | [`parseCif`](../sig/CHEM_CRYSTAL.md#val-parsecif) | `string -> crystal` |
| val | [`parseCifWith`](../sig/CHEM_CRYSTAL.md#val-parsecifwith) | `{maxAtoms : int, maxBonds : int, maxCifColumns : int, maxCifRows : int, maxConformers : int, maxCubeGridPoints : IntInf.int, maxDecompressedBytes : IntInf.int, maxInputBytes : IntInf.int, maxMatchStates : int, maxMcsStates : int, maxRecursiveSmartsDepth : int, maxRingSize : int, maxRings : int, maxSmilesBranchDepth : int, maxSymOps : int} -> string -> crystal` |
| val | [`parseExtXyz`](../sig/CHEM_CRYSTAL.md#val-parseextxyz) | `string -> crystal` |
| val | [`parsePoscar`](../sig/CHEM_CRYSTAL.md#val-parseposcar) | `string -> crystal` |
| val | [`parseSymOp`](../sig/CHEM_CRYSTAL.md#val-parsesymop) | `string -> symop` |
| val | [`powderXrd`](../sig/CHEM_CRYSTAL.md#val-powderxrd) | `{fwhm : real, step : real, twoThetaMax : real, twoThetaMin : real, wavelength : real} -> crystal -> {intensity : real vector, reflections : {h : int, intensity : real, k : int, l : int, twoTheta : real} list, twoTheta : real vector}` |
| val | [`rdf`](../sig/CHEM_CRYSTAL.md#val-rdf) | `{bins : int, rMax : real} -> crystal -> {g : real vector, r : real vector}` |
| val | [`reciprocalCell`](../sig/CHEM_CRYSTAL.md#val-reciprocalcell) | `cell -> {aStar : {dx : real, dy : real, dz : real}, bStar : {dx : real, dy : real, dz : real}, cStar : {dx : real, dy : real, dz : real}}` |
| val | [`spaceGroupBySymbol`](../sig/CHEM_CRYSTAL.md#val-spacegroupbysymbol) | `string -> {number : int, ops : symop list, symbol : string}` |
| val | [`spaceGroupSymOps`](../sig/CHEM_CRYSTAL.md#val-spacegroupsymops) | `int -> symop list` |
| val | [`toCellParams`](../sig/CHEM_CRYSTAL.md#val-tocellparams) | `cell -> {a : real, alphaDeg : real, b : real, betaDeg : real, c : real, gammaDeg : real}` |
| val | [`toChemMol`](../sig/CHEM_CRYSTAL.md#val-tochemmol) | `{maxAtoms : int, maxBonds : int, maxCifColumns : int, maxCifRows : int, maxConformers : int, maxCubeGridPoints : IntInf.int, maxDecompressedBytes : IntInf.int, maxInputBytes : IntInf.int, maxMatchStates : int, maxMcsStates : int, maxRecursiveSmartsDepth : int, maxRingSize : int, maxRings : int, maxSmilesBranchDepth : int, maxSymOps : int} -> crystal -> ChemMol.t` |
| val | [`toCif`](../sig/CHEM_CRYSTAL.md#val-tocif) | `crystal -> string` |
| val | [`toExtXyz`](../sig/CHEM_CRYSTAL.md#val-toextxyz) | `crystal -> string` |
| val | [`toPoscar`](../sig/CHEM_CRYSTAL.md#val-toposcar) | `{direct : bool} -> crystal -> string` |

---

<sub>Generated by runedoc from lib/chem/chem\_crystal.sml; do not edit.</sub>
