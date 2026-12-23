# signature CHEM_MOL

[Chemistry and Molecular Modeling](../README.md) &rsaquo; Science and engineering &rsaquo; **CHEM_MOL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 59 of 59 entries documented |
| Tests | not listed |
| Source | [lib/chem/chem\_mol\_sig.sml](../../../../lib/chem/chem_mol_sig.sml) |

## Synopsis

```sml
signature CHEM_MOL
structure ChemMol :> CHEM_MOL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ChemMol`](../str/ChemMol.md) | Immutable densely-indexed molecular graph and [`Builder`](#str-builder) implementation. | [lib/chem/chem\_mol.sml](../../../../lib/chem/chem_mol.sml) |

Immutable densely-indexed molecular graph ([`ChemMol.t`](#type-t)), mutable/functional
[`Builder`](#str-builder), conformers, enhanced stereo groups, implicit/explicit hydrogen
manipulation, and bidirectional `lib/graph` bridges.

For tetrahedral centers ([`TetraCW`](#con-tetracw) / [`TetraCCW`](#con-tetraccw)), parity is defined over the
atom's neighbors in [`bond_id`](#type-bond_id) order `[n0, n1, n2, n3]`, with a single implicit
or unindexed `explicitH` hydrogen (or lone pair) treated as the final fourth
ligand `[n0, n1, n2, H]`.

## Interface

<pre>
signature CHEM_MOL =
sig
  type <a href="#type-atom_id">atom_id</a> = int
  type <a href="#type-bond_id">bond_id</a> = int
  datatype <a href="#type-hybridization">hybridization</a> =
      <a href="#con-s">S</a>
    | <a href="#con-sp">Sp</a>
    | <a href="#con-sp2">Sp2</a>
    | <a href="#con-sp3">Sp3</a>
    | <a href="#con-sp3d">Sp3d</a>
    | <a href="#con-sp3d2">Sp3d2</a>
    | <a href="#con-hybunspecified">HybUnspecified</a>
  datatype <a href="#type-cip_label">cip_label</a> =
      <a href="#con-cipr">CipR</a>
    | <a href="#con-cips">CipS</a>
    | <a href="#con-ciplowerr">CipLowerR</a>
    | <a href="#con-ciplowers">CipLowerS</a>
    | <a href="#con-cipe">CipE</a>
    | <a href="#con-cipz">CipZ</a>
  datatype <a href="#type-atom_stereo">atom_stereo</a> =
      <a href="#con-atomstereonone">AtomStereoNone</a>
    | <a href="#con-tetracw">TetraCW</a>
    | <a href="#con-tetraccw">TetraCCW</a>
    | <a href="#con-allene">Allene</a> of int
    | <a href="#con-squareplanar">SquarePlanar</a> of int
    | <a href="#con-trigonalbipyramidal">TrigonalBipyramidal</a> of int
    | <a href="#con-octahedral">Octahedral</a> of int
  datatype <a href="#type-bond_order">bond_order</a> =
      <a href="#con-single">Single</a>
    | <a href="#con-double">Double</a>
    | <a href="#con-triple">Triple</a>
    | <a href="#con-quadruple">Quadruple</a>
    | <a href="#con-aromatic">Aromatic</a>
    | <a href="#con-dative">Dative</a>
    | <a href="#con-hydrogen">Hydrogen</a>
    | <a href="#con-bondany">BondAny</a>
  datatype <a href="#type-bond_stereo">bond_stereo</a> =
      <a href="#con-bondstereonone">BondStereoNone</a>
    | <a href="#con-stereoe">StereoE</a>
    | <a href="#con-stereoz">StereoZ</a>
    | <a href="#con-stereocis">StereoCis</a>
    | <a href="#con-stereotrans">StereoTrans</a>
    | <a href="#con-stereoeither">StereoEither</a>
  datatype <a href="#type-bond_dir">bond_dir</a> =
      <a href="#con-dirnone">DirNone</a>
    | <a href="#con-dirwedge">DirWedge</a>
    | <a href="#con-dirhash">DirHash</a>
    | <a href="#con-dirwavy">DirWavy</a>
    | <a href="#con-dirup">DirUp</a>
    | <a href="#con-dirdown">DirDown</a>
  datatype <a href="#type-stereo_group_kind">stereo_group_kind</a> =
      <a href="#con-stereoabs">StereoAbs</a>
    | <a href="#con-stereoand">StereoAnd</a> of int
    | <a href="#con-stereoor">StereoOr</a> of int
  type <a href="#type-stereo_group">stereo_group</a> = {
    <a href="#fld-stereo_group.kind">kind</a> : stereo_group_kind,
    <a href="#fld-stereo_group.atoms">atoms</a> : atom_id list
  }
  type <a href="#type-atom">atom</a> = {
    <a href="#fld-atom.atomicnum">atomicNum</a> : int,
    <a href="#fld-atom.formalcharge">formalCharge</a> : int,
    <a href="#fld-atom.isotope">isotope</a> : int option,
    <a href="#fld-atom.explicith">explicitH</a> : int,
    <a href="#fld-atom.implicith">implicitH</a> : int,
    <a href="#fld-atom.radicals">radicals</a> : int,
    <a href="#fld-atom.aromatic">aromatic</a> : bool,
    <a href="#fld-atom.hybridization">hybridization</a> : hybridization,
    <a href="#fld-atom.stereo">stereo</a> : atom_stereo,
    <a href="#fld-atom.cip">cip</a> : cip_label option,
    <a href="#fld-atom.atommap">atomMap</a> : int option,
    <a href="#fld-atom.props">props</a> : (string * string) list
  }
  type <a href="#type-bond">bond</a> = {
    <a href="#fld-bond.src">src</a> : atom_id,
    <a href="#fld-bond.dst">dst</a> : atom_id,
    <a href="#fld-bond.order">order</a> : bond_order,
    <a href="#fld-bond.aromatic">aromatic</a> : bool,
    <a href="#fld-bond.conjugated">conjugated</a> : bool,
    <a href="#fld-bond.stereo">stereo</a> : bond_stereo,
    <a href="#fld-bond.cip">cip</a> : cip_label option,
    <a href="#fld-bond.dir">dir</a> : bond_dir,
    <a href="#fld-bond.stereoatoms">stereoAtoms</a> : (atom_id * atom_id) option
  }
  type <a href="#type-conformer">conformer</a> = {
    <a href="#fld-conformer.id">id</a> : int,
    <a href="#fld-conformer.is3d">is3d</a> : bool,
    <a href="#fld-conformer.coords">coords</a> : Geom3d.point3 vector
  }
  datatype <a href="#type-aromaticity_model">aromaticity_model</a> =
      <a href="#con-aromaticityrdkit">AromaticityRdkit</a>
    | <a href="#con-aromaticityopensmiles">AromaticityOpenSmiles</a>
    | <a href="#con-aromaticitymdl">AromaticityMdl</a>
  datatype <a href="#type-sanitize_state">sanitize_state</a> =
      <a href="#con-unsanitized">Unsanitized</a>
    | <a href="#con-sanitized">Sanitized</a> of aromaticity_model
  type <a href="#type-ring_info">ring_info</a> = {
    <a href="#fld-ring_info.sssr">sssr</a> : {atoms : atom_id list, bonds : bond_id list} list,
    <a href="#fld-ring_info.relevantcycles">relevantCycles</a> : {atoms : atom_id list, bonds : bond_id list} list,
    <a href="#fld-ring_info.atomringmembership">atomRingMembership</a> : bool vector,
    <a href="#fld-ring_info.bondringmembership">bondRingMembership</a> : bool vector
  }
  type <a href="#type-t">t</a>
  val <a href="#val-empty">empty</a> : t
  val <a href="#val-atomcount">atomCount</a> : t -&gt; int
  val <a href="#val-bondcount">bondCount</a> : t -&gt; int
  val <a href="#val-atom">atom</a> : t * atom_id -&gt; atom
  val <a href="#val-bond">bond</a> : t * bond_id -&gt; bond
  val <a href="#val-bondbetween">bondBetween</a> : t * atom_id * atom_id -&gt; bond_id option
  val <a href="#val-neighbors">neighbors</a> : t * atom_id -&gt; (atom_id * bond_id) list
  val <a href="#val-degree">degree</a> : t * atom_id -&gt; int
  val <a href="#val-totalhydrogens">totalHydrogens</a> : t * atom_id -&gt; int
  val <a href="#val-totalvalence">totalValence</a> : t * atom_id -&gt; int
  val <a href="#val-sanitizestate">sanitizeState</a> : t -&gt; sanitize_state
  val <a href="#val-ringinfo">ringInfo</a> : t -&gt; ring_info option
  val <a href="#val-conformers">conformers</a> : t -&gt; conformer list
  val <a href="#val-withconformer">withConformer</a> : t * conformer -&gt; t
  val <a href="#val-stereogroups">stereoGroups</a> : t -&gt; stereo_group list
  val <a href="#val-props">props</a> : t -&gt; (string * string) list
  val <a href="#val-getprop">getProp</a> : t * string -&gt; string option
  val <a href="#val-setprop">setProp</a> : t * string * string -&gt; t
  val <a href="#val-title">title</a> : t -&gt; string
  val <a href="#val-withtitle">withTitle</a> : t * string -&gt; t
  val <a href="#val-addhydrogens">addHydrogens</a> : {<a href="#fld-addhydrogens.explicitonly">explicitOnly</a> : bool, <a href="#fld-addhydrogens.addcoords">addCoords</a> : bool} -&gt; t -&gt; t
  val <a href="#val-removehydrogens">removeHydrogens</a> : {<a href="#fld-removehydrogens.keepchiral">keepChiral</a> : bool, <a href="#fld-removehydrogens.keepisotopes">keepIsotopes</a> : bool, <a href="#fld-removehydrogens.keepmapped">keepMapped</a> : bool} -&gt; t -&gt; t
  val <a href="#val-splitfragments">splitFragments</a> : t -&gt; t list
  val <a href="#val-combine">combine</a> : t * t -&gt; t
  val <a href="#val-tographcsr">toGraphCsr</a> : t -&gt; GraphCsr.t
  val <a href="#val-tograph">toGraph</a> : t -&gt; (atom, bond) Graph.t
  val <a href="#val-fromgraph">fromGraph</a> : (atom, bond) Graph.t -&gt; t
  structure <a href="#str-builder">Builder</a> :
  sig
    type <a href="#type-builder.builder">builder</a>
    val <a href="#val-builder.new">new</a> : unit -&gt; builder
    val <a href="#val-builder.frommol">fromMol</a> : t -&gt; builder
    val <a href="#val-builder.addatom">addAtom</a> : builder * atom -&gt; atom_id
    val <a href="#val-builder.addbond">addBond</a> : builder * bond -&gt; bond_id
    val <a href="#val-builder.setatom">setAtom</a> : builder * atom_id * atom -&gt; unit
    val <a href="#val-builder.setbond">setBond</a> : builder * bond_id * bond -&gt; unit
    val <a href="#val-builder.setconformer">setConformer</a> : builder * conformer -&gt; unit
    val <a href="#val-builder.addstereogroup">addStereoGroup</a> : builder * stereo_group -&gt; unit
    val <a href="#val-builder.setprop">setProp</a> : builder * string * string -&gt; unit
    val <a href="#val-builder.settitle">setTitle</a> : builder * string -&gt; unit
    val <a href="#val-builder.setsanitizestate">setSanitizeState</a> : builder * sanitize_state -&gt; unit
    val <a href="#val-builder.setringinfo">setRingInfo</a> : builder * ring_info option -&gt; unit
    val <a href="#val-builder.freeze">freeze</a> : builder -&gt; t
  end
end
</pre>

### <a name="type-atom_id"></a>`atom_id`

```sml
type atom_id = int
```

Dense 0-based atom index in `0 .. atomCount mol - 1`.

### <a name="type-bond_id"></a>`bond_id`

```sml
type bond_id = int
```

Dense 0-based bond index in `0 .. bondCount mol - 1`.

### <a name="type-hybridization"></a>`hybridization`

```sml
datatype hybridization =
    S
  | Sp
  | Sp2
  | Sp3
  | Sp3d
  | Sp3d2
  | HybUnspecified
```

Atomic orbital hybridization perceived or assigned on an atom.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-s"></a>`S` |  | s-orbital (terminal H, He). |
| <a name="con-sp"></a>`Sp` |  | Linear sp hybridization. |
| <a name="con-sp2"></a>`Sp2` |  | Trigonal planar sp2 hybridization. |
| <a name="con-sp3"></a>`Sp3` |  | Tetrahedral sp3 hybridization. |
| <a name="con-sp3d"></a>`Sp3d` |  | Trigonal bipyramidal sp3d hybridization. |
| <a name="con-sp3d2"></a>`Sp3d2` |  | Octahedral sp3d2 hybridization. |
| <a name="con-hybunspecified"></a>`HybUnspecified` |  | Unspecified or unperceived hybridization. |

### <a name="type-cip_label"></a>`cip_label`

```sml
datatype cip_label =
    CipR
  | CipS
  | CipLowerR
  | CipLowerS
  | CipE
  | CipZ
```

IUPAC 2013 Cahn-Ingold-Prelog stereodescriptor for chiral centers and double bonds.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-cipr"></a>`CipR` |  | Tetrahedral (R) configuration. |
| <a name="con-cips"></a>`CipS` |  | Tetrahedral (S) configuration. |
| <a name="con-ciplowerr"></a>`CipLowerR` |  | Pseudoasymmetric (r) configuration. |
| <a name="con-ciplowers"></a>`CipLowerS` |  | Pseudoasymmetric (s) configuration. |
| <a name="con-cipe"></a>`CipE` |  | Alkene/double-bond entgegen (E) configuration. |
| <a name="con-cipz"></a>`CipZ` |  | Alkene/double-bond zusammen (Z) configuration. |

### <a name="type-atom_stereo"></a>`atom_stereo`

```sml
datatype atom_stereo =
    AtomStereoNone
  | TetraCW
  | TetraCCW
  | Allene of int
  | SquarePlanar of int
  | TrigonalBipyramidal of int
  | Octahedral of int
```

Local stereochemical parity at an atom.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-atomstereonone"></a>`AtomStereoNone` |  | No local atom stereochemistry. |
| <a name="con-tetracw"></a>`TetraCW` |  | Clockwise tetrahedral ligand order looking from first neighbor. |
| <a name="con-tetraccw"></a>`TetraCCW` |  | Counter-clockwise tetrahedral ligand order looking from first neighbor. |
| <a name="con-allene"></a>`Allene` | `int` | Extended tetrahedral allene-like parity `1..2`. |
| <a name="con-squareplanar"></a>`SquarePlanar` | `int` | Square-planar stereochemical arrangement `1..3`. |
| <a name="con-trigonalbipyramidal"></a>`TrigonalBipyramidal` | `int` | Trigonal bipyramidal stereochemical arrangement `1..20`. |
| <a name="con-octahedral"></a>`Octahedral` | `int` | Octahedral stereochemical arrangement `1..30`. |

### <a name="type-bond_order"></a>`bond_order`

```sml
datatype bond_order =
    Single
  | Double
  | Triple
  | Quadruple
  | Aromatic
  | Dative
  | Hydrogen
  | BondAny
```

Chemical bond order classification.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-single"></a>`Single` |  | Single covalent bond (order 1). |
| <a name="con-double"></a>`Double` |  | Double covalent bond (order 2). |
| <a name="con-triple"></a>`Triple` |  | Triple covalent bond (order 3). |
| <a name="con-quadruple"></a>`Quadruple` |  | Quadruple metal-metal or specialty bond (order 4). |
| <a name="con-aromatic"></a>`Aromatic` |  | Delocalized aromatic bond. |
| <a name="con-dative"></a>`Dative` |  | Coordinate / dative bond from `src` donor to `dst` acceptor. |
| <a name="con-hydrogen"></a>`Hydrogen` |  | Explicit hydrogen bond. |
| <a name="con-bondany"></a>`BondAny` |  | Wildcard / unspecified bond order. |

### <a name="type-bond_stereo"></a>`bond_stereo`

```sml
datatype bond_stereo =
    BondStereoNone
  | StereoE
  | StereoZ
  | StereoCis
  | StereoTrans
  | StereoEither
```

Double-bond stereochemical configuration.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-bondstereonone"></a>`BondStereoNone` |  | Unspecified or non-stereogenic double-bond geometry. |
| <a name="con-stereoe"></a>`StereoE` |  | Opposite-side (E) configuration wrt CIP priorities. |
| <a name="con-stereoz"></a>`StereoZ` |  | Same-side (Z) configuration wrt CIP priorities. |
| <a name="con-stereocis"></a>`StereoCis` |  | Cis configuration wrt `stereoAtoms`. |
| <a name="con-stereotrans"></a>`StereoTrans` |  | Trans configuration wrt `stereoAtoms`. |
| <a name="con-stereoeither"></a>`StereoEither` |  | Crossed / explicitly unspecified double-bond stereochemistry. |

### <a name="type-bond_dir"></a>`bond_dir`

```sml
datatype bond_dir =
    DirNone
  | DirWedge
  | DirHash
  | DirWavy
  | DirUp
  | DirDown
```

2D wedge/hash or SMILES cis/trans directional bond annotation.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-dirnone"></a>`DirNone` |  | No directional bond annotation. |
| <a name="con-dirwedge"></a>`DirWedge` |  | Solid wedge pointing up toward viewer from `src` to `dst`. |
| <a name="con-dirhash"></a>`DirHash` |  | Hashed wedge pointing away from viewer from `src` to `dst`. |
| <a name="con-dirwavy"></a>`DirWavy` |  | Wavy bond indicating unknown/racemic stereochemistry. |
| <a name="con-dirup"></a>`DirUp` |  | OpenSMILES `/` upward bond direction. |
| <a name="con-dirdown"></a>`DirDown` |  | OpenSMILES `\` downward bond direction. |

### <a name="type-stereo_group_kind"></a>`stereo_group_kind`

```sml
datatype stereo_group_kind =
    StereoAbs
  | StereoAnd of int
  | StereoOr of int
```

Enhanced V3000 / CXSMILES stereocenter group kind.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-stereoabs"></a>`StereoAbs` |  | Absolute known enantiomer configuration. |
| <a name="con-stereoand"></a>`StereoAnd` | `int` | Racemic/enantiomeric mixture (`ANDn`). |
| <a name="con-stereoor"></a>`StereoOr` | `int` | Relative unknown single enantiomer (`ORn`). |

### <a name="type-stereo_group"></a>`stereo_group`

```sml
type stereo_group = {
  kind : stereo_group_kind,
  atoms : atom_id list
}
```

Collection of stereocenters sharing an enhanced stereochemical group.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-stereo_group.kind"></a>`kind` | `stereo_group_kind` |  |
| <a name="fld-stereo_group.atoms"></a>`atoms` | `atom_id list` |  |

### <a name="type-atom"></a>`atom`

```sml
type atom = {
  atomicNum : int,
  formalCharge : int,
  isotope : int option,
  explicitH : int,
  implicitH : int,
  radicals : int,
  aromatic : bool,
  hybridization : hybridization,
  stereo : atom_stereo,
  cip : cip_label option,
  atomMap : int option,
  props : (string * string) list
}
```

Immutable per-atom chemical and stereochemical attributes.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-atom.atomicnum"></a>`atomicNum` | `int` |  |
| <a name="fld-atom.formalcharge"></a>`formalCharge` | `int` |  |
| <a name="fld-atom.isotope"></a>`isotope` | `int option` |  |
| <a name="fld-atom.explicith"></a>`explicitH` | `int` |  |
| <a name="fld-atom.implicith"></a>`implicitH` | `int` |  |
| <a name="fld-atom.radicals"></a>`radicals` | `int` |  |
| <a name="fld-atom.aromatic"></a>`aromatic` | `bool` |  |
| <a name="fld-atom.hybridization"></a>`hybridization` | `hybridization` |  |
| <a name="fld-atom.stereo"></a>`stereo` | `atom_stereo` |  |
| <a name="fld-atom.cip"></a>`cip` | `cip_label option` |  |
| <a name="fld-atom.atommap"></a>`atomMap` | `int option` |  |
| <a name="fld-atom.props"></a>`props` | `(string * string) list` |  |

### <a name="type-bond"></a>`bond`

```sml
type bond = {
  src : atom_id,
  dst : atom_id,
  order : bond_order,
  aromatic : bool,
  conjugated : bool,
  stereo : bond_stereo,
  cip : cip_label option,
  dir : bond_dir,
  stereoAtoms : (atom_id * atom_id) option
}
```

Immutable per-bond chemical and stereochemical attributes.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bond.src"></a>`src` | `atom_id` |  |
| <a name="fld-bond.dst"></a>`dst` | `atom_id` |  |
| <a name="fld-bond.order"></a>`order` | `bond_order` |  |
| <a name="fld-bond.aromatic"></a>`aromatic` | `bool` |  |
| <a name="fld-bond.conjugated"></a>`conjugated` | `bool` |  |
| <a name="fld-bond.stereo"></a>`stereo` | `bond_stereo` |  |
| <a name="fld-bond.cip"></a>`cip` | `cip_label option` |  |
| <a name="fld-bond.dir"></a>`dir` | `bond_dir` |  |
| <a name="fld-bond.stereoatoms"></a>`stereoAtoms` | `(atom_id * atom_id) option` |  |

### <a name="type-conformer"></a>`conformer`

```sml
type conformer = {
  id : int,
  is3d : bool,
  coords : Geom3d.point3 vector
}
```

A 2D (`is3d = false`) or 3D (`is3d = true`) coordinate conformer aligned with `0 .. atomCount mol - 1`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-conformer.id"></a>`id` | `int` |  |
| <a name="fld-conformer.is3d"></a>`is3d` | `bool` |  |
| <a name="fld-conformer.coords"></a>`coords` | `Geom3d.point3 vector` |  |

### <a name="type-aromaticity_model"></a>`aromaticity_model`

```sml
datatype aromaticity_model =
    AromaticityRdkit
  | AromaticityOpenSmiles
  | AromaticityMdl
```

Aromaticity perception model selector.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-aromaticityrdkit"></a>`AromaticityRdkit` |  | RDKit Hueckel model over simple rings and fused perimeters. |
| <a name="con-aromaticityopensmiles"></a>`AromaticityOpenSmiles` |  | OpenSMILES aromatic element and 4n+2 Hueckel model. |
| <a name="con-aromaticitymdl"></a>`AromaticityMdl` |  | MDL 6-membered conjugated C/N aromaticity model. |

### <a name="type-sanitize_state"></a>`sanitize_state`

```sml
datatype sanitize_state =
    Unsanitized
  | Sanitized of aromaticity_model
```

Molecular perception and sanitization status.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-unsanitized"></a>`Unsanitized` |  | Raw parsed or constructed molecule before perception. |
| <a name="con-sanitized"></a>`Sanitized` | `aromaticity_model` | Validated and perceived under the given aromaticity model. |

### <a name="type-ring_info"></a>`ring_info`

```sml
type ring_info = {
  sssr : {atoms : atom_id list, bonds : bond_id list} list,
  relevantCycles : {atoms : atom_id list, bonds : bond_id list} list,
  atomRingMembership : bool vector,
  bondRingMembership : bool vector
}
```

Perceived ring systems: SSSR (minimal cycle basis), Vismara relevant cycles, and membership masks.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ring_info.sssr"></a>`sssr` | `{atoms : atom_id list, bonds : bond_id list} list` |  |
| <a name="fld-ring_info.relevantcycles"></a>`relevantCycles` | `{atoms : atom_id list, bonds : bond_id list} list` |  |
| <a name="fld-ring_info.atomringmembership"></a>`atomRingMembership` | `bool vector` |  |
| <a name="fld-ring_info.bondringmembership"></a>`bondRingMembership` | `bool vector` |  |

### <a name="type-t"></a>`t`

```sml
type t
```

Immutable densely-indexed molecular graph.

### <a name="val-empty"></a>`empty`

```sml
val empty : t
```

The empty molecule with zero atoms and zero bonds.

**Example** `atomCount empty = 0 andalso bondCount empty = 0`

### <a name="val-atomcount"></a>`atomCount`

```sml
val atomCount : t -> int
```

`atomCount m` returns the number of explicit atom vertices in `m`.

**Example** `atomCount empty = 0`

### <a name="val-bondcount"></a>`bondCount`

```sml
val bondCount : t -> int
```

`bondCount m` returns the number of covalent/explicit bonds in `m`.

**Example** `bondCount empty = 0`

### <a name="val-atom"></a>`atom`

```sml
val atom : t * atom_id -> atom
```

`atom (m, a)` returns the [`atom`](#val-atom) record at index `a`.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) with `Format` if `a < 0` or `a >= atomCount m`.

### <a name="val-bond"></a>`bond`

```sml
val bond : t * bond_id -> bond
```

`bond (m, b)` returns the [`bond`](#val-bond) record at index `b`.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) with `Format` if `b < 0` or `b >= bondCount m`.

### <a name="val-bondbetween"></a>`bondBetween`

```sml
val bondBetween : t * atom_id * atom_id -> bond_id option
```

`bondBetween (m, a1, a2)` returns `SOME b` if an edge connects `a1` and `a2`, or `NONE`.

### <a name="val-neighbors"></a>`neighbors`

```sml
val neighbors : t * atom_id -> (atom_id * bond_id) list
```

`neighbors (m, a)` returns `(neighborAtomId, bondId)` pairs incident to `a` in ascending `bondId` order.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) with `Format` if `a` is out of range.

### <a name="val-degree"></a>`degree`

```sml
val degree : t * atom_id -> int
```

`degree (m, a)` returns the number of explicit incident bonds at `a`.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) with `Format` if `a` is out of range.

### <a name="val-totalhydrogens"></a>`totalHydrogens`

```sml
val totalHydrogens : t * atom_id -> int
```

`totalHydrogens (m, a)` returns the sum of `explicitH`, `implicitH`, and explicit hydrogen neighbors of `a`.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) with `Format` if `a` is out of range.

### <a name="val-totalvalence"></a>`totalValence`

```sml
val totalValence : t * atom_id -> int
```

`totalValence (m, a)` returns the total valence of `a` including explicit bonds, `explicitH`, and `implicitH`.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) with `Format` if `a` is out of range.

### <a name="val-sanitizestate"></a>`sanitizeState`

```sml
val sanitizeState : t -> sanitize_state
```

`sanitizeState m` returns whether `m` is [`Unsanitized`](#con-unsanitized) or [`Sanitized`](#con-sanitized) and under which model.

**Example** `sanitizeState empty = Unsanitized`

### <a name="val-ringinfo"></a>`ringInfo`

```sml
val ringInfo : t -> ring_info option
```

`ringInfo m` returns `SOME info` if ring perception has been populated on `m`, or `NONE`.

**Example** `not (Option.isSome (ringInfo empty))`

### <a name="val-conformers"></a>`conformers`

```sml
val conformers : t -> conformer list
```

`conformers m` returns all stored 2D/3D coordinate conformers of `m`.

**Example** `List.null (conformers empty)`

### <a name="val-withconformer"></a>`withConformer`

```sml
val withConformer : t * conformer -> t
```

`withConformer (m, conf)` returns `m` with `conf` added or replacing any conformer sharing `#id conf`.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) with `Format` if `Vector.length (#coords conf) <> atomCount m`.

### <a name="val-stereogroups"></a>`stereoGroups`

```sml
val stereoGroups : t -> stereo_group list
```

`stereoGroups m` returns all enhanced `ABS`/`AND`/`OR` stereocenter groups of `m`.

### <a name="val-props"></a>`props`

```sml
val props : t -> (string * string) list
```

`props m` returns molecule-level key-value metadata properties.

### <a name="val-getprop"></a>`getProp`

```sml
val getProp : t * string -> string option
```

`getProp (m, key)` returns `SOME value` if `key` is set on `m`, or `NONE`.

### <a name="val-setprop"></a>`setProp`

```sml
val setProp : t * string * string -> t
```

`setProp (m, key, value)` returns `m` with molecule property `key` bound to `value`.

**Example** `getProp (setProp (empty, "name", "water"), "name") = SOME "water"`

### <a name="val-title"></a>`title`

```sml
val title : t -> string
```

`title m` returns the title string of `m` (`""` if unset).

**Example** `title empty = ""`

### <a name="val-withtitle"></a>`withTitle`

```sml
val withTitle : t * string -> t
```

`withTitle (m, t)` returns `m` with its title set to `t`.

**Example** `title (withTitle (empty, "benzene")) = "benzene"`

### <a name="val-addhydrogens"></a>`addHydrogens`

```sml
val addHydrogens : {explicitOnly : bool, addCoords : bool} -> t -> t
```

`addHydrogens {explicitOnly, addCoords} m` materializes implicit and/or unindexed `explicitH` hydrogens as explicit vertices.

When `addCoords` is `true`, approximate 2D or 3D positions are generated for newly added hydrogens in existing conformers.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addhydrogens.explicitonly"></a>`explicitOnly` | `bool` |  |
| <a name="fld-addhydrogens.addcoords"></a>`addCoords` | `bool` |  |

### <a name="val-removehydrogens"></a>`removeHydrogens`

```sml
val removeHydrogens : {keepChiral : bool, keepIsotopes : bool, keepMapped : bool} -> t -> t
```

`removeHydrogens {keepChiral, keepIsotopes, keepMapped} m` folds removable explicit degree-1 hydrogens back into heavy-atom hydrogen counts.

Preserves chiral-attached, isotopically labeled, or atom-mapped hydrogens according to the flags, and adjusts tetrahedral parity when removing an explicit chiral hydrogen.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-removehydrogens.keepchiral"></a>`keepChiral` | `bool` |  |
| <a name="fld-removehydrogens.keepisotopes"></a>`keepIsotopes` | `bool` |  |
| <a name="fld-removehydrogens.keepmapped"></a>`keepMapped` | `bool` |  |

### <a name="val-splitfragments"></a>`splitFragments`

```sml
val splitFragments : t -> t list
```

`splitFragments m` decomposes `m` into its connected molecular components ordered by smallest original [`atom_id`](#type-atom_id).

**Example** `List.null (splitFragments empty)`

### <a name="val-combine"></a>`combine`

```sml
val combine : t * t -> t
```

`combine (m1, m2)` returns the disjoint union of `m1` and `m2` with shifted indices.

**Example** `atomCount (combine (empty, empty)) = 0`

### <a name="val-tographcsr"></a>`toGraphCsr`

```sml
val toGraphCsr : t -> GraphCsr.t
```

`toGraphCsr m` converts `m`'s bond topology into an undirected unweighted [`GraphCsr.t`](../../graph/sig/GRAPH_CSR.md#type-t) preserving atom and bond indices.

**Example** `GraphCsr.nodeCount (toGraphCsr empty) = 0`

### <a name="val-tograph"></a>`toGraph`

```sml
val toGraph : t -> (atom, bond) Graph.t
```

`toGraph m` converts `m` into an undirected `(atom, bond) Graph.t`.

**Example** `Graph.nodeCount (toGraph empty) = 0`

### <a name="val-fromgraph"></a>`fromGraph`

```sml
val fromGraph : (atom, bond) Graph.t -> t
```

`fromGraph g` constructs a densely-indexed [`Unsanitized`](#con-unsanitized) [`ChemMol.t`](#type-t) from an `(atom, bond) Graph.t`.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) on invalid atomic numbers, self-loops, or parallel edges.

**Example** `atomCount (fromGraph (toGraph empty)) = 0`

### <a name="str-builder"></a>`Builder`

Imperative/incremental builder for constructing or updating [`ChemMol.t`](#type-t) values.

#### <a name="type-builder.builder"></a>`builder`

```sml
type builder
```

Mutable molecular graph builder.

#### <a name="val-builder.new"></a>`new`

```sml
val new : unit -> builder
```

`new ()` creates an empty [`Builder.builder`](#type-builder.builder).

#### <a name="val-builder.frommol"></a>`fromMol`

```sml
val fromMol : t -> builder
```

`fromMol m` initializes a mutable builder pre-populated with all data from `m`.

#### <a name="val-builder.addatom"></a>`addAtom`

```sml
val addAtom : builder * atom -> atom_id
```

`addAtom (b, at)` appends atom `at` and returns its dense [`atom_id`](#type-atom_id).

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) with `Valence` if `#atomicNum at` is outside `0 .. 118`.

#### <a name="val-builder.addbond"></a>`addBond`

```sml
val addBond : builder * bond -> bond_id
```

`addBond (b, bd)` appends bond `bd` and returns its dense [`bond_id`](#type-bond_id).

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) with `Format` on out-of-range endpoints, self-loops, or duplicate bonds.

#### <a name="val-builder.setatom"></a>`setAtom`

```sml
val setAtom : builder * atom_id * atom -> unit
```

`setAtom (b, id, at)` replaces the atom record at `id`.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) on out-of-range `id` or invalid `#atomicNum at`.

#### <a name="val-builder.setbond"></a>`setBond`

```sml
val setBond : builder * bond_id * bond -> unit
```

`setBond (b, id, bd)` replaces the bond record at `id`.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) on out-of-range `id` or invalid endpoints.

#### <a name="val-builder.setconformer"></a>`setConformer`

```sml
val setConformer : builder * conformer -> unit
```

`setConformer (b, conf)` adds `conf` or replaces any existing conformer with matching `#id conf`.

#### <a name="val-builder.addstereogroup"></a>`addStereoGroup`

```sml
val addStereoGroup : builder * stereo_group -> unit
```

`addStereoGroup (b, sg)` appends enhanced stereo group `sg` to the builder.

#### <a name="val-builder.setprop"></a>`setProp`

```sml
val setProp : builder * string * string -> unit
```

`setProp (b, key, value)` sets molecule-level property `key` to `value`.

#### <a name="val-builder.settitle"></a>`setTitle`

```sml
val setTitle : builder * string -> unit
```

`setTitle (b, s)` sets the molecule title to `s`.

#### <a name="val-builder.setsanitizestate"></a>`setSanitizeState`

```sml
val setSanitizeState : builder * sanitize_state -> unit
```

`setSanitizeState (b, st)` sets the molecule's [`sanitize_state`](#type-sanitize_state) to `st`.

#### <a name="val-builder.setringinfo"></a>`setRingInfo`

```sml
val setRingInfo : builder * ring_info option -> unit
```

`setRingInfo (b, ri)` sets the molecule's cached [`ring_info`](#type-ring_info) to `ri`.

#### <a name="val-builder.freeze"></a>`freeze`

```sml
val freeze : builder -> t
```

`freeze b` validates conformer lengths and returns an immutable [`ChemMol.t`](#type-t).

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) with `Format` if any conformer's coordinate vector length mismatches [`atomCount`](#val-atomcount).

## See also

[`CHEM_ELEMENT`](../sig/CHEM_ELEMENT.md), [`CHEM_PERCEIVE`](../sig/CHEM_PERCEIVE.md), `GraphCsr`, `Graph`

---

<sub>Generated by runedoc from lib/chem/chem\_mol\_sig.sml; do not edit.</sub>
