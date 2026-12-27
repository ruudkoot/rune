# signature CHEM_BIO

[Chemistry File I/O, Line Notations, and REPL Printers](../README.md) &rsaquo; Science and engineering &rsaquo; **CHEM_BIO**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 23 of 23 entries documented |
| Tests | not listed |
| Source | [lib/chem/io/chem\_bio\_sig.sml](../../../../lib/chem/io/chem_bio_sig.sml) |

## Synopsis

```sml
signature CHEM_BIO
structure ChemBio :> CHEM_BIO
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ChemBio`](../str/ChemBio.md) | Macromolecular structural biology hierarchy, bounded streaming PDB and PDBx/mmCIF I/O, CHARMM/NAMD DCD trajectories, and structural analyses. | [lib/chem/io/chem\_bio.sml](../../../../lib/chem/io/chem_bio.sml) |

Macromolecular structural biology hierarchy, bounded streaming PDB and
PDBx/mmCIF I/O, CHARMM/NAMD DCD binary trajectories, FASTA extraction,
Ramachandran torsions, DSSP secondary structure, per-residue SASA,
C-alpha superposition, and ligand extraction.

## Contents

[Macromolecular hierarchy types](#macromolecular-hierarchy-types) &middot;
[Legacy PDB and PDBx/mmCIF I/O](#legacy-pdb-and-pdbxmmcif-io) &middot;
[CHARMM / NAMD DCD Binary Trajectories](#charmm--namd-dcd-binary-trajectories) &middot;
[Structural Biology Analyses](#structural-biology-analyses)

## Interface

<pre>
signature CHEM_BIO =
sig
  datatype <a href="#type-sec_struct">sec_struct</a> =
      <a href="#con-coil">Coil</a>
    | <a href="#con-helixalpha">HelixAlpha</a>
    | <a href="#con-helix310">Helix310</a>
    | <a href="#con-helixpi">HelixPi</a>
    | <a href="#con-strandbeta">StrandBeta</a>
    | <a href="#con-turn">Turn</a>
    | <a href="#con-bend">Bend</a>
  type <a href="#type-bio_atom">bio_atom</a> = {
    <a href="#fld-bio_atom.serial">serial</a> : int,
    <a href="#fld-bio_atom.name">name</a> : string,
    <a href="#fld-bio_atom.altloc">altLoc</a> : string,
    <a href="#fld-bio_atom.atomicnum">atomicNum</a> : int,
    <a href="#fld-bio_atom.element">element</a> : string,
    <a href="#fld-bio_atom.pos">pos</a> : Geom3d.point3,
    <a href="#fld-bio_atom.occupancy">occupancy</a> : real,
    <a href="#fld-bio_atom.bfactor">bFactor</a> : real,
    <a href="#fld-bio_atom.charge">charge</a> : string,
    <a href="#fld-bio_atom.ishet">isHet</a> : bool
  }
  type <a href="#type-residue">residue</a> = {
    <a href="#fld-residue.name">name</a> : string,
    <a href="#fld-residue.seqid">seqId</a> : int,
    <a href="#fld-residue.icode">iCode</a> : string,
    <a href="#fld-residue.ishet">isHet</a> : bool,
    <a href="#fld-residue.secstruct">secStruct</a> : sec_struct,
    <a href="#fld-residue.atoms">atoms</a> : bio_atom vector
  }
  type <a href="#type-chain">chain</a> = {
    <a href="#fld-chain.id">id</a> : string,
    <a href="#fld-chain.residues">residues</a> : residue vector
  }
  type <a href="#type-model">model</a> = {
    <a href="#fld-model.id">id</a> : int,
    <a href="#fld-model.chains">chains</a> : chain vector
  }
  type <a href="#type-structure_bio">structure_bio</a> = {
    <a href="#fld-structure_bio.id">id</a> : string,
    <a href="#fld-structure_bio.title">title</a> : string,
    <a href="#fld-structure_bio.models">models</a> : model vector,
    <a href="#fld-structure_bio.spacegroup">spaceGroup</a> : string option,
    <a href="#fld-structure_bio.unitcell">unitCell</a> : {a : real, b : real, c : real, alpha : real, beta : real, gamma : real} option,
    <a href="#fld-structure_bio.conect">conect</a> : (int * int) list
  }
  type <a href="#type-dcd_trajectory">dcd_trajectory</a> = {
    <a href="#fld-dcd_trajectory.natoms">nAtoms</a> : int,
    <a href="#fld-dcd_trajectory.frames">frames</a> : Geom3d.point3 vector vector,
    <a href="#fld-dcd_trajectory.unitcells">unitCells</a> : (real * real * real * real * real * real) option vector,
    <a href="#fld-dcd_trajectory.deltat">deltaT</a> : real
  }
  val <a href="#val-parsepdb">parsePdb</a> : string -&gt; structure_bio
  val <a href="#val-parsepdbwith">parsePdbWith</a> : ChemLimits.limits -&gt; string -&gt; structure_bio
  val <a href="#val-parsepdbstream">parsePdbStream</a> : ChemLimits.limits -&gt; ByteSource.source -&gt; structure_bio
  val <a href="#val-parsepdbfile">parsePdbFile</a> : ChemLimits.limits -&gt; string -&gt; structure_bio
  val <a href="#val-topdb">toPdb</a> : structure_bio -&gt; string
  val <a href="#val-parsemmcif">parseMmcif</a> : string -&gt; structure_bio
  val <a href="#val-parsemmcifwith">parseMmcifWith</a> : ChemLimits.limits -&gt; string -&gt; structure_bio
  val <a href="#val-tommcif">toMmcif</a> : structure_bio -&gt; string
  val <a href="#val-readdcd">readDcd</a> : ChemLimits.limits -&gt; Word8Vector.vector -&gt; dcd_trajectory
  val <a href="#val-writedcd">writeDcd</a> : dcd_trajectory -&gt; Word8Vector.vector
  val <a href="#val-fasta">fasta</a> : structure_bio -&gt; (string * string) list
  val <a href="#val-ramachandran">ramachandran</a> : model -&gt; {
    <a href="#fld-ramachandran.chainid">chainId</a> : string,
    <a href="#fld-ramachandran.seqid">seqId</a> : int,
    <a href="#fld-ramachandran.resname">resName</a> : string,
    <a href="#fld-ramachandran.phideg">phiDeg</a> : real option,
    <a href="#fld-ramachandran.psideg">psiDeg</a> : real option,
    <a href="#fld-ramachandran.omegadeg">omegaDeg</a> : real option
  } list
  val <a href="#val-assignsecondarystructure">assignSecondaryStructure</a> : model -&gt; model
  val <a href="#val-residuesasa">residueSasa</a> : {<a href="#fld-residuesasa.proberadius">probeRadius</a> : real, <a href="#fld-residuesasa.nspherepoints">nSpherePoints</a> : int} -&gt; model -&gt; {
    chainId : string,
    seqId : int,
    resName : string,
    sasa : real
  } list
  val <a href="#val-superposeca">superposeCa</a> : {<a href="#fld-superposeca.mobile">mobile</a> : model, <a href="#fld-superposeca.target">target</a> : model} -&gt; {
    rmsd : real,
    aligned : model,
    rotation : Geom3d.mat4,
    translation : Geom3d.vec3
  }
  val <a href="#val-extractligand">extractLigand</a> : {<a href="#fld-extractligand.chainid">chainId</a> : string, <a href="#fld-extractligand.seqid">seqId</a> : int, <a href="#fld-extractligand.resname">resName</a> : string option} -&gt; structure_bio -&gt; ChemMol.t
end
</pre>

## Macromolecular hierarchy types

### <a name="type-sec_struct"></a>`sec_struct`

```sml
datatype sec_struct =
    Coil
  | HelixAlpha
  | Helix310
  | HelixPi
  | StrandBeta
  | Turn
  | Bend
```

DSSP secondary structure classification assigned per residue.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-coil"></a>`Coil` |  | Loop, irregular, or unassigned conformation. |
| <a name="con-helixalpha"></a>`HelixAlpha` |  | Right-handed alpha-helix (4-turn hydrogen-bonding pattern). |
| <a name="con-helix310"></a>`Helix310` |  | 3\_10-helix (3-turn hydrogen-bonding pattern). |
| <a name="con-helixpi"></a>`HelixPi` |  | Pi-helix (5-turn hydrogen-bonding pattern). |
| <a name="con-strandbeta"></a>`StrandBeta` |  | Extended beta-strand in a parallel or antiparallel beta-sheet. |
| <a name="con-turn"></a>`Turn` |  | Isolated hydrogen-bonded 3-, 4-, or 5-turn. |
| <a name="con-bend"></a>`Bend` |  | Non-hydrogen-bonded backbone bend exceeding 70 degrees. |

### <a name="type-bio_atom"></a>`bio_atom`

```sml
type bio_atom = {
  serial : int,
  name : string,
  altLoc : string,
  atomicNum : int,
  element : string,
  pos : Geom3d.point3,
  occupancy : real,
  bFactor : real,
  charge : string,
  isHet : bool
}
```

Single macromolecular atom record from PDB or mmCIF coordinates.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bio_atom.serial"></a>`serial` | `int` |  |
| <a name="fld-bio_atom.name"></a>`name` | `string` |  |
| <a name="fld-bio_atom.altloc"></a>`altLoc` | `string` |  |
| <a name="fld-bio_atom.atomicnum"></a>`atomicNum` | `int` |  |
| <a name="fld-bio_atom.element"></a>`element` | `string` |  |
| <a name="fld-bio_atom.pos"></a>`pos` | `Geom3d.point3` |  |
| <a name="fld-bio_atom.occupancy"></a>`occupancy` | `real` |  |
| <a name="fld-bio_atom.bfactor"></a>`bFactor` | `real` |  |
| <a name="fld-bio_atom.charge"></a>`charge` | `string` |  |
| <a name="fld-bio_atom.ishet"></a>`isHet` | `bool` |  |

### <a name="type-residue"></a>`residue`

```sml
type residue = {
  name : string,
  seqId : int,
  iCode : string,
  isHet : bool,
  secStruct : sec_struct,
  atoms : bio_atom vector
}
```

Residue or heterogen group belonging to a macromolecular chain.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-residue.name"></a>`name` | `string` |  |
| <a name="fld-residue.seqid"></a>`seqId` | `int` |  |
| <a name="fld-residue.icode"></a>`iCode` | `string` |  |
| <a name="fld-residue.ishet"></a>`isHet` | `bool` |  |
| <a name="fld-residue.secstruct"></a>`secStruct` | `sec_struct` |  |
| <a name="fld-residue.atoms"></a>`atoms` | `bio_atom vector` |  |

### <a name="type-chain"></a>`chain`

```sml
type chain = {
  id : string,
  residues : residue vector
}
```

Single macromolecular polymer or heterogen chain.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-chain.id"></a>`id` | `string` |  |
| <a name="fld-chain.residues"></a>`residues` | `residue vector` |  |

### <a name="type-model"></a>`model`

```sml
type model = {
  id : int,
  chains : chain vector
}
```

Coordinate model (ensemble member or single crystal structure).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-model.id"></a>`id` | `int` |  |
| <a name="fld-model.chains"></a>`chains` | `chain vector` |  |

### <a name="type-structure_bio"></a>`structure_bio`

```sml
type structure_bio = {
  id : string,
  title : string,
  models : model vector,
  spaceGroup : string option,
  unitCell : {a : real, b : real, c : real, alpha : real, beta : real, gamma : real} option,
  conect : (int * int) list
}
```

Top-level macromolecular structure with crystal metadata and CONECT links.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-structure_bio.id"></a>`id` | `string` |  |
| <a name="fld-structure_bio.title"></a>`title` | `string` |  |
| <a name="fld-structure_bio.models"></a>`models` | `model vector` |  |
| <a name="fld-structure_bio.spacegroup"></a>`spaceGroup` | `string option` |  |
| <a name="fld-structure_bio.unitcell"></a>`unitCell` | `{a : real, b : real, c : real, alpha : real, beta : real, gamma : real} option` |  |
| <a name="fld-structure_bio.conect"></a>`conect` | `(int * int) list` |  |

### <a name="type-dcd_trajectory"></a>`dcd_trajectory`

```sml
type dcd_trajectory = {
  nAtoms : int,
  frames : Geom3d.point3 vector vector,
  unitCells : (real * real * real * real * real * real) option vector,
  deltaT : real
}
```

Binary CHARMM/NAMD DCD trajectory coordinates and optional unit cells.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-dcd_trajectory.natoms"></a>`nAtoms` | `int` |  |
| <a name="fld-dcd_trajectory.frames"></a>`frames` | `Geom3d.point3 vector vector` |  |
| <a name="fld-dcd_trajectory.unitcells"></a>`unitCells` | `(real * real * real * real * real * real) option vector` |  |
| <a name="fld-dcd_trajectory.deltat"></a>`deltaT` | `real` |  |

## Legacy PDB and PDBx/mmCIF I/O

### <a name="val-parsepdb"></a>`parsePdb`

```sml
val parsePdb : string -> structure_bio
```

`parsePdb s` parses a legacy PDB coordinate string using [`ChemLimits.defaults`](../../chem/sig/CHEM_LIMITS.md#val-defaults).

**Raises** [`ChemError.Error`](../../chem/sig/CHEM_ERROR.md#exn-error) on malformed records or exceeded resource limits.

**Example** `Vector.length (#models (parsePdb "ATOM      1  CA  ALA A   1       0.000   0.000   0.000  1.00 10.00           C\nEND\n")) = 1`

### <a name="val-parsepdbwith"></a>`parsePdbWith`

```sml
val parsePdbWith : ChemLimits.limits -> string -> structure_bio
```

`parsePdbWith lim s` parses a legacy PDB string enforcing resource limits `lim`.

**Raises** [`ChemError.Error`](../../chem/sig/CHEM_ERROR.md#exn-error) on malformed records or exceeded `lim`.

**Example** `Vector.length (#models (parsePdbWith ChemLimits.strict "END\n")) = 0`

### <a name="val-parsepdbstream"></a>`parsePdbStream`

```sml
val parsePdbStream : ChemLimits.limits -> ByteSource.source -> structure_bio
```

`parsePdbStream lim src` streams a PDB from [`ByteSource.source`](../../io/sig/BYTE_SOURCE.md#type-source) with transparent decompression.

Supports `.gz`, `.bz2`, `.xz`, and `.zst` via [`PullBuf`](../../io/str/PullBuf.md) and enforces `maxAtoms`,
`maxInputBytes`, and `maxDecompressedBytes` without loading the entire file into one string.

**Raises** [`ChemError.Error`](../../chem/sig/CHEM_ERROR.md#exn-error) on malformed records, corrupt compressed streams, or exceeded `lim`.

**Example** `Vector.length (#models (parsePdbStream ChemLimits.defaults (ByteSource.fromBytes (Byte.stringToBytes "END\n")))) = 0`

### <a name="val-parsepdbfile"></a>`parsePdbFile`

```sml
val parsePdbFile : ChemLimits.limits -> string -> structure_bio
```

`parsePdbFile lim path` streams a PDB file at `path` with transparent decompression under `lim`.

**Raises** [`ChemError.Error`](../../chem/sig/CHEM_ERROR.md#exn-error) on I/O, compression, format, or exceeded `lim`.

### <a name="val-topdb"></a>`toPdb`

```sml
val toPdb : structure_bio -> string
```

`toPdb st` formats `st` in standard fixed-column PDB format with HEADER, CRYST1, ATOM/HETATM, TER, CONECT, and END.

**Example** `String.isSubstring "END" (toPdb {id = "1ABC", title = "DEMO", models = Vector.fromList [], spaceGroup = NONE, unitCell = NONE, conect = []})`

### <a name="val-parsemmcif"></a>`parseMmcif`

```sml
val parseMmcif : string -> structure_bio
```

`parseMmcif s` parses a PDBx/mmCIF document via [`ChemCif`](../str/ChemCif.md) using [`ChemLimits.defaults`](../../chem/sig/CHEM_LIMITS.md#val-defaults).

Reads `_atom_site.*`, `_struct_conf`, `_struct_sheet_range`, `_cell`, `_symmetry`,
`_struct.title`, and `_entry.id`.

**Raises** [`ChemError.Error`](../../chem/sig/CHEM_ERROR.md#exn-error) on CIF syntax, missing coordinate fields, or exceeded limits.

**Example** `Vector.length (#models (parseMmcif "data_demo\n_entry.id DEMO\nloop_\n_atom_site.group_PDB\n_atom_site.id\n_atom_site.type_symbol\n_atom_site.label_atom_id\n_atom_site.label_comp_id\n_atom_site.label_asym_id\n_atom_site.label_seq_id\n_atom_site.Cartn_x\n_atom_site.Cartn_y\n_atom_site.Cartn_z\nATOM 1 C CA ALA A 1 0.0 0.0 0.0\n")) = 1`

### <a name="val-parsemmcifwith"></a>`parseMmcifWith`

```sml
val parseMmcifWith : ChemLimits.limits -> string -> structure_bio
```

`parseMmcifWith lim s` parses a PDBx/mmCIF document enforcing resource limits `lim`.

**Raises** [`ChemError.Error`](../../chem/sig/CHEM_ERROR.md#exn-error) on CIF syntax, malformed coordinates, or exceeded `lim`.

**Example** `#id (parseMmcifWith ChemLimits.strict "data_demo\n_entry.id DEMO\n") = "DEMO"`

### <a name="val-tommcif"></a>`toMmcif`

```sml
val toMmcif : structure_bio -> string
```

`toMmcif st` serializes `st` as a valid PDBx/mmCIF string via [`ChemCif.toString`](../sig/CHEM_CIF.md#val-tostring).

**Example** `String.isSubstring "data_" (toMmcif {id = "1ABC", title = "", models = Vector.fromList [], spaceGroup = NONE, unitCell = NONE, conect = []})`

## CHARMM / NAMD DCD Binary Trajectories

### <a name="val-readdcd"></a>`readDcd`

```sml
val readDcd : ChemLimits.limits -> Word8Vector.vector -> dcd_trajectory
```

`readDcd lim bytes` decodes a little- or big-endian CHARMM/NAMD DCD binary trajectory.

Validates `nAtoms <= #maxAtoms lim`, `nAtoms * nSets <= #maxAtoms lim * #maxConformers lim`,
and byte sizes against `#maxInputBytes lim` before allocating trajectory frame vectors.

**Raises** [`ChemError.Error`](../../chem/sig/CHEM_ERROR.md#exn-error) with `LimitExceeded` or `Format` on bomb headers or malformed records.

**Example** `let val tr : dcd_trajectory = {nAtoms = 1, frames = Vector.fromList [Vector.fromList [Geom3d.pt3 (1.0, 2.0, 3.0)]], unitCells = Vector.fromList [NONE], deltaT = 0.002} val tr2 = readDcd ChemLimits.defaults (writeDcd tr) in #nAtoms tr2 = 1 andalso Vector.length (#frames tr2) = 1 end`

### <a name="val-writedcd"></a>`writeDcd`

```sml
val writeDcd : dcd_trajectory -> Word8Vector.vector
```

`writeDcd traj` encodes `traj` as a little-endian CHARMM-compatible DCD binary vector.

**Raises** [`ChemError.Error`](../../chem/sig/CHEM_ERROR.md#exn-error) with `Format` if frame atom counts or `unitCells` length mismatch `traj`.

## Structural Biology Analyses

### <a name="val-fasta"></a>`fasta`

```sml
val fasta : structure_bio -> (string * string) list
```

`fasta st` extracts `(chainId, sequence)` 1-letter amino acid and nucleotide FASTA strings from model 0.

**Example** `fasta (parsePdb "ATOM      1  CA  ALA A   1       0.000   0.000   0.000  1.00 10.00           C\nATOM      2  CA  GLY A   2       3.800   0.000   0.000  1.00 10.00           C\nEND\n") = [("A", "AG")]`

### <a name="val-ramachandran"></a>`ramachandran`

```sml
val ramachandran : model -> {
  chainId : string,
  seqId : int,
  resName : string,
  phiDeg : real option,
  psiDeg : real option,
  omegaDeg : real option
} list
```

`ramachandran m` computes backbone phi, psi, and omega torsion angles in degrees via [`Geom3d.dihedral3`](../../geom3d/sig/GEOM3D.md#val-dihedral3).

**Example** `List.length (ramachandran (Vector.sub (#models (parsePdb "ATOM      1  CA  ALA A   1       0.000   0.000   0.000  1.00 10.00           C\nEND\n"), 0))) = 1`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ramachandran.chainid"></a>`chainId` | `string` |  |
| <a name="fld-ramachandran.seqid"></a>`seqId` | `int` |  |
| <a name="fld-ramachandran.resname"></a>`resName` | `string` |  |
| <a name="fld-ramachandran.phideg"></a>`phiDeg` | `real option` |  |
| <a name="fld-ramachandran.psideg"></a>`psiDeg` | `real option` |  |
| <a name="fld-ramachandran.omegadeg"></a>`omegaDeg` | `real option` |  |

### <a name="val-assignsecondarystructure"></a>`assignSecondaryStructure`

```sml
val assignSecondaryStructure : model -> model
```

`assignSecondaryStructure m` assigns DSSP secondary structure labels via Kabsch-Sander H-bond energies.

Uses [`Geom3dSpatial`](../../geom3d/str/Geom3dSpatial.md) to accelerate backbone donor-acceptor hydrogen bond pairing (`E < ~0.5` kcal/mol).

**Example** `Vector.length (#chains (assignSecondaryStructure (Vector.sub (#models (parsePdb "ATOM      1  CA  ALA A   1       0.000   0.000   0.000  1.00 10.00           C\nEND\n"), 0)))) = 1`

### <a name="val-residuesasa"></a>`residueSasa`

```sml
val residueSasa : {probeRadius : real, nSpherePoints : int} -> model -> {
  chainId : string,
  seqId : int,
  resName : string,
  sasa : real
} list
```

`residueSasa {probeRadius, nSpherePoints} m` computes Shrake-Rupley per-residue SASA via [`Geom3dSpatial`](../../geom3d/str/Geom3dSpatial.md).

**Raises** [`ChemError.Error`](../../chem/sig/CHEM_ERROR.md#exn-error) with `Format` if `probeRadius < 0.0`, non-finite, or `nSpherePoints < 1`.

**Example** `let val res = residueSasa {probeRadius = 1.4, nSpherePoints = 92} (Vector.sub (#models (parsePdb "ATOM      1  CA  ALA A   1       0.000   0.000   0.000  1.00 10.00           C\nEND\n"), 0)) in case res of [r] => #sasa r > 100.0 | _ => false end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-residuesasa.proberadius"></a>`probeRadius` | `real` |  |
| <a name="fld-residuesasa.nspherepoints"></a>`nSpherePoints` | `int` |  |

### <a name="val-superposeca"></a>`superposeCa`

```sml
val superposeCa : {mobile : model, target : model} -> {
  rmsd : real,
  aligned : model,
  rotation : Geom3d.mat4,
  translation : Geom3d.vec3
}
```

`superposeCa {mobile, target}` aligns matched C-alpha atoms onto `target` via [`Geom3d.kabschAlign`](../../geom3d/sig/GEOM3D.md#val-kabschalign).

**Raises** [`ChemError.Error`](../../chem/sig/CHEM_ERROR.md#exn-error) with `Format` if non-empty models share no matched C-alpha atoms.

**Example** `let val m = Vector.sub (#models (parsePdb "ATOM      1  CA  ALA A   1       0.000   0.000   0.000  1.00 10.00           C\nATOM      2  CA  GLY A   2       3.800   0.000   0.000  1.00 10.00           C\nATOM      3  CA  SER A   3       7.600   1.000   0.000  1.00 10.00           C\nEND\n"), 0) in #rmsd (superposeCa {mobile = m, target = m}) < 1.0e~9 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-superposeca.mobile"></a>`mobile` | `model` |  |
| <a name="fld-superposeca.target"></a>`target` | `model` |  |

### <a name="val-extractligand"></a>`extractLigand`

```sml
val extractLigand : {chainId : string, seqId : int, resName : string option} -> structure_bio -> ChemMol.t
```

`extractLigand {chainId, seqId, resName} st` extracts the selected residue as a sanitized [`ChemMol.t`](../../chem/sig/CHEM_MOL.md#type-t).

Uses PDB `CONECT` records when present and/or [`ChemMolFile.perceiveBonds`](../sig/CHEM_MOLFILE.md#val-perceivebonds), then runs [`ChemPerceive.sanitize`](../../chem/sig/CHEM_PERCEIVE.md#val-sanitize).

**Raises** [`ChemError.Error`](../../chem/sig/CHEM_ERROR.md#exn-error) if the residue is not found, bond perception fails, or sanitization fails.

**Example** `ChemMol.atomCount (extractLigand {chainId = "A", seqId = 10, resName = SOME "LIG"} (parsePdb "HETATM    1  C1  LIG A  10       0.000   0.000   0.000  1.00  0.00           C\nEND\n")) = 1`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-extractligand.chainid"></a>`chainId` | `string` |  |
| <a name="fld-extractligand.seqid"></a>`seqId` | `int` |  |
| <a name="fld-extractligand.resname"></a>`resName` | `string option` |  |

## See also

[`CHEM_CIF`](../sig/CHEM_CIF.md), `CHEM_MOL`, [`CHEM_MOLFILE`](../sig/CHEM_MOLFILE.md), `CHEM_PERCEIVE`, `CHEM_LIMITS`, `Geom3d`, `Geom3dSpatial`

---

<sub>Generated by runedoc from lib/chem/io/chem\_bio\_sig.sml; do not edit.</sub>
