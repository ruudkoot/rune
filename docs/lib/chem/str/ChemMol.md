# structure ChemMol

[Chemistry and Molecular Modeling](../README.md) &rsaquo; Science and engineering &rsaquo; [Structures](../structures.md) &rsaquo; **ChemMol**

|  |  |
| --- | --- |
| Signature | [`CHEM_MOL`](../sig/CHEM_MOL.md) |
| Status | required |
| Members | 45 |
| Tests | not listed |
| Source | [lib/chem/chem\_mol.sml](../../../../lib/chem/chem_mol.sml) |

## Synopsis

```sml
structure ChemMol :> CHEM_MOL
```

Immutable densely-indexed molecular graph and [`Builder`](../sig/CHEM_MOL.md#str-builder) implementation.

## Members

What each means is on [`CHEM_MOL`](../sig/CHEM_MOL.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`aromaticity_model`](../sig/CHEM_MOL.md#type-aromaticity_model) | `AromaticityRdkit` &#124; `AromaticityOpenSmiles` &#124; `AromaticityMdl` |
| type | [`atom`](../sig/CHEM_MOL.md#type-atom) | `{aromatic : bool, atomMap : int option, atomicNum : int, cip : cip_label option, explicitH : int, formalCharge : int, hybridization : hybridization, implicitH : int, isotope : int option, props : (string * string) list, radicals : int, stereo : atom_stereo}` |
| type | [`atom_id`](../sig/CHEM_MOL.md#type-atom_id) | `int` |
| datatype | [`atom_stereo`](../sig/CHEM_MOL.md#type-atom_stereo) | `AtomStereoNone` &#124; `TetraCW` &#124; `TetraCCW` &#124; `Allene` &#124; `SquarePlanar` &#124; `TrigonalBipyramidal` &#124; `Octahedral` |
| type | [`bond`](../sig/CHEM_MOL.md#type-bond) | `{aromatic : bool, cip : cip_label option, conjugated : bool, dir : bond_dir, dst : int, order : bond_order, src : int, stereo : bond_stereo, stereoAtoms : (int * int) option}` |
| datatype | [`bond_dir`](../sig/CHEM_MOL.md#type-bond_dir) | `DirNone` &#124; `DirWedge` &#124; `DirHash` &#124; `DirWavy` &#124; `DirUp` &#124; `DirDown` |
| type | [`bond_id`](../sig/CHEM_MOL.md#type-bond_id) | `int` |
| datatype | [`bond_order`](../sig/CHEM_MOL.md#type-bond_order) | `Single` &#124; `Double` &#124; `Triple` &#124; `Quadruple` &#124; `Aromatic` &#124; `Dative` &#124; `Hydrogen` &#124; `BondAny` |
| datatype | [`bond_stereo`](../sig/CHEM_MOL.md#type-bond_stereo) | `BondStereoNone` &#124; `StereoE` &#124; `StereoZ` &#124; `StereoCis` &#124; `StereoTrans` &#124; `StereoEither` |
| datatype | [`cip_label`](../sig/CHEM_MOL.md#type-cip_label) | `CipR` &#124; `CipS` &#124; `CipLowerR` &#124; `CipLowerS` &#124; `CipE` &#124; `CipZ` |
| type | [`conformer`](../sig/CHEM_MOL.md#type-conformer) | `{coords : {x : real, y : real, z : real} vector, id : int, is3d : bool}` |
| datatype | [`hybridization`](../sig/CHEM_MOL.md#type-hybridization) | `S` &#124; `Sp` &#124; `Sp2` &#124; `Sp3` &#124; `Sp3d` &#124; `Sp3d2` &#124; `HybUnspecified` |
| type | [`ring_info`](../sig/CHEM_MOL.md#type-ring_info) | `{atomRingMembership : bool vector, bondRingMembership : bool vector, relevantCycles : {atoms : int list, bonds : int list} list, sssr : {atoms : int list, bonds : int list} list}` |
| datatype | [`sanitize_state`](../sig/CHEM_MOL.md#type-sanitize_state) | `Unsanitized` &#124; `Sanitized` |
| type | [`stereo_group`](../sig/CHEM_MOL.md#type-stereo_group) | `{atoms : int list, kind : stereo_group_kind}` |
| datatype | [`stereo_group_kind`](../sig/CHEM_MOL.md#type-stereo_group_kind) | `StereoAbs` &#124; `StereoAnd` &#124; `StereoOr` |
| type | [`t`](../sig/CHEM_MOL.md#type-t) | *a type of its own* |
| val | [`addHydrogens`](../sig/CHEM_MOL.md#val-addhydrogens) | `{addCoords : bool, explicitOnly : bool} -> t -> t` |
| val | [`atom`](../sig/CHEM_MOL.md#val-atom) | `t * int -> atom` |
| val | [`atomCount`](../sig/CHEM_MOL.md#val-atomcount) | `t -> int` |
| val | [`bond`](../sig/CHEM_MOL.md#val-bond) | `t * int -> bond` |
| val | [`bondBetween`](../sig/CHEM_MOL.md#val-bondbetween) | `t * int * int -> int option` |
| val | [`bondCount`](../sig/CHEM_MOL.md#val-bondcount) | `t -> int` |
| val | [`combine`](../sig/CHEM_MOL.md#val-combine) | `t * t -> t` |
| val | [`conformers`](../sig/CHEM_MOL.md#val-conformers) | `t -> conformer list` |
| val | [`degree`](../sig/CHEM_MOL.md#val-degree) | `t * int -> int` |
| val | [`empty`](../sig/CHEM_MOL.md#val-empty) | `t` |
| val | [`fromGraph`](../sig/CHEM_MOL.md#val-fromgraph) | `(atom, bond) Graph.t -> t` |
| val | [`getProp`](../sig/CHEM_MOL.md#val-getprop) | `t * string -> string option` |
| val | [`neighbors`](../sig/CHEM_MOL.md#val-neighbors) | `t * int -> (int * int) list` |
| val | [`props`](../sig/CHEM_MOL.md#val-props) | `t -> (string * string) list` |
| val | [`removeHydrogens`](../sig/CHEM_MOL.md#val-removehydrogens) | `{keepChiral : bool, keepIsotopes : bool, keepMapped : bool} -> t -> t` |
| val | [`ringInfo`](../sig/CHEM_MOL.md#val-ringinfo) | `t -> ring_info option` |
| val | [`sanitizeState`](../sig/CHEM_MOL.md#val-sanitizestate) | `t -> sanitize_state` |
| val | [`setProp`](../sig/CHEM_MOL.md#val-setprop) | `t * string * string -> t` |
| val | [`splitFragments`](../sig/CHEM_MOL.md#val-splitfragments) | `t -> t list` |
| val | [`stereoGroups`](../sig/CHEM_MOL.md#val-stereogroups) | `t -> stereo_group list` |
| val | [`title`](../sig/CHEM_MOL.md#val-title) | `t -> string` |
| val | [`toGraph`](../sig/CHEM_MOL.md#val-tograph) | `t -> (atom, bond) Graph.t` |
| val | [`toGraphCsr`](../sig/CHEM_MOL.md#val-tographcsr) | `t -> GraphCsr.t` |
| val | [`totalHydrogens`](../sig/CHEM_MOL.md#val-totalhydrogens) | `t * int -> int` |
| val | [`totalValence`](../sig/CHEM_MOL.md#val-totalvalence) | `t * int -> int` |
| val | [`withConformer`](../sig/CHEM_MOL.md#val-withconformer) | `t * conformer -> t` |
| val | [`withTitle`](../sig/CHEM_MOL.md#val-withtitle) | `t * string -> t` |
| structure | [`Builder`](../str/ChemMol.Builder.md) |  |

---

<sub>Generated by runedoc from lib/chem/chem\_mol.sml; do not edit.</sub>
