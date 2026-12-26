# signature CHEM_GEOM3D

[Chemistry and Molecular Modeling](../README.md) &rsaquo; Science and engineering &rsaquo; **CHEM_GEOM3D**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 12 of 12 entries documented |
| Tests | not listed |
| Source | [lib/chem/chem\_geom3d\_sig.sml](../../../../lib/chem/chem_geom3d_sig.sml) |

## Synopsis

```sml
signature CHEM_GEOM3D
structure ChemGeom3d :> CHEM_GEOM3D
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ChemGeom3d`](../str/ChemGeom3d.md) | 3D molecular geometry, Z-matrix conversion, symmetry-aware RMSD, and ETKDG-style distance-geometry conformer generation. | [lib/chem/chem\_geom3d.sml](../../../../lib/chem/chem_geom3d.sml) |

3D molecular geometry measurements, dihedral driving, Z-matrix conversion,
Kabsch and symmetry-aware RMSD, and ETKDG-style distance-geometry conformer
generation.

## Interface

<pre>
signature CHEM_GEOM3D =
sig
  type <a href="#type-zmatrix_row">zmatrix_row</a> = {
    <a href="#fld-zmatrix_row.atomicnum">atomicNum</a> : int,
    <a href="#fld-zmatrix_row.bondref">bondRef</a> : int option,
    <a href="#fld-zmatrix_row.bondlen">bondLen</a> : real,
    <a href="#fld-zmatrix_row.angleref">angleRef</a> : int option,
    <a href="#fld-zmatrix_row.angledeg">angleDeg</a> : real,
    <a href="#fld-zmatrix_row.dihedralref">dihedralRef</a> : int option,
    <a href="#fld-zmatrix_row.dihedraldeg">dihedralDeg</a> : real
  }
  val <a href="#val-bondlength">bondLength</a> : Geom3d.point3 vector * ChemMol.atom_id * ChemMol.atom_id -&gt; real
  val <a href="#val-bondangle">bondAngle</a> : Geom3d.point3 vector * ChemMol.atom_id * ChemMol.atom_id * ChemMol.atom_id -&gt; real
  val <a href="#val-dihedralangle">dihedralAngle</a> : Geom3d.point3 vector * ChemMol.atom_id * ChemMol.atom_id * ChemMol.atom_id * ChemMol.atom_id -&gt; real
  val <a href="#val-setdihedral">setDihedral</a> : ChemMol.t * Geom3d.point3 vector * ChemMol.atom_id * ChemMol.atom_id * ChemMol.atom_id * ChemMol.atom_id * real -&gt; Geom3d.point3 vector
  val <a href="#val-tozmatrix">toZMatrix</a> : ChemMol.t * Geom3d.point3 vector -&gt; zmatrix_row vector
  val <a href="#val-fromzmatrix">fromZMatrix</a> : zmatrix_row vector -&gt; Geom3d.point3 vector
  val <a href="#val-kabschrmsd">kabschRmsd</a> : Geom3d.point3 vector * Geom3d.point3 vector -&gt; real
  val <a href="#val-bestsymmetryrmsd">bestSymmetryRmsd</a> : {<a href="#fld-bestsymmetryrmsd.heavyonly">heavyOnly</a> : bool} -&gt; ChemMol.t * Geom3d.point3 vector * Geom3d.point3 vector -&gt; real
  val <a href="#val-embedconformer">embedConformer</a> : {<a href="#fld-embedconformer.seed">seed</a> : Word64.word, <a href="#fld-embedconformer.enforcechirality">enforceChirality</a> : bool, <a href="#fld-embedconformer.usetorsions">useTorsions</a> : bool} -&gt; ChemMol.t -&gt; Geom3d.point3 vector
  val <a href="#val-embedmultiple">embedMultiple</a> : {<a href="#fld-embedmultiple.numconfs">numConfs</a> : int, <a href="#fld-embedmultiple.seed">seed</a> : Word64.word, <a href="#fld-embedmultiple.prunermsd">pruneRmsd</a> : real option, <a href="#fld-embedmultiple.limits">limits</a> : ChemLimits.limits} -&gt; ChemMol.t -&gt; ChemMol.t
  val <a href="#val-perceivebonds">perceiveBonds</a> : ChemLimits.limits -&gt; ChemMol.t -&gt; ChemMol.t
end
</pre>

### <a name="type-zmatrix_row"></a>`zmatrix_row`

```sml
type zmatrix_row = {
  atomicNum : int,
  bondRef : int option,
  bondLen : real,
  angleRef : int option,
  angleDeg : real,
  dihedralRef : int option,
  dihedralDeg : real
}
```

A single row of an internal-coordinate Z-matrix representation.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-zmatrix_row.atomicnum"></a>`atomicNum` | `int` |  |
| <a name="fld-zmatrix_row.bondref"></a>`bondRef` | `int option` |  |
| <a name="fld-zmatrix_row.bondlen"></a>`bondLen` | `real` |  |
| <a name="fld-zmatrix_row.angleref"></a>`angleRef` | `int option` |  |
| <a name="fld-zmatrix_row.angledeg"></a>`angleDeg` | `real` |  |
| <a name="fld-zmatrix_row.dihedralref"></a>`dihedralRef` | `int option` |  |
| <a name="fld-zmatrix_row.dihedraldeg"></a>`dihedralDeg` | `real` |  |

### <a name="val-bondlength"></a>`bondLength`

```sml
val bondLength : Geom3d.point3 vector * ChemMol.atom_id * ChemMol.atom_id -> real
```

`bondLength (coords, i, j)` returns the Euclidean distance in Angstroms between atoms `i` and `j`.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) with `Format` if `i` or `j` is out of bounds or coordinates are non-finite.

**Example** `Real.abs (bondLength (Vector.fromList [Geom3d.origin3, Geom3d.pt3 (1.5, 0.0, 0.0)], 0, 1) - 1.5) < 1.0e~12`

### <a name="val-bondangle"></a>`bondAngle`

```sml
val bondAngle : Geom3d.point3 vector * ChemMol.atom_id * ChemMol.atom_id * ChemMol.atom_id -> real
```

`bondAngle (coords, i, j, k)` returns the bond angle `i - j - k` in degrees (`[0.0, 180.0]`) using [`Geom3d.angle3`](../../geom3d/sig/GEOM3D.md#val-angle3).

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) with `Format` if any index is out of bounds or coordinates are non-finite.

**Example** `Real.abs (bondAngle (Vector.fromList [Geom3d.pt3 (1.0, 0.0, 0.0), Geom3d.origin3, Geom3d.pt3 (0.0, 1.0, 0.0)], 0, 1, 2) - 90.0) < 1.0e~9`

### <a name="val-dihedralangle"></a>`dihedralAngle`

```sml
val dihedralAngle : Geom3d.point3 vector * ChemMol.atom_id * ChemMol.atom_id * ChemMol.atom_id * ChemMol.atom_id -> real
```

`dihedralAngle (coords, i, j, k, l)` returns the signed dihedral torsion angle `i - j - k - l` in degrees (`(~180.0, 180.0]`) using [`Geom3d.dihedral3`](../../geom3d/sig/GEOM3D.md#val-dihedral3).

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) with `Format` if any index is out of bounds or coordinates are non-finite.

**Example** `Real.abs (dihedralAngle (Vector.fromList [Geom3d.pt3 (0.0, 1.0, 0.0), Geom3d.origin3, Geom3d.pt3 (0.0, 0.0, 1.0), Geom3d.pt3 (0.0, ~1.0, 1.0)], 0, 1, 2, 3) - 180.0) < 1.0e~9`

### <a name="val-setdihedral"></a>`setDihedral`

```sml
val setDihedral : ChemMol.t * Geom3d.point3 vector * ChemMol.atom_id * ChemMol.atom_id * ChemMol.atom_id * ChemMol.atom_id * real -> Geom3d.point3 vector
```

`setDihedral (mol, coords, i, j, k, l, deg)` rotates the downstream fragment attached to `k` around bond `j -> k` so torsion `i - j - k - l` equals `deg` degrees.

Uses [`Geom3d.rodriguesRotate3`](../../geom3d/sig/GEOM3D.md#val-rodriguesrotate3) on the connected subgraph reachable from `k` without crossing bond `(j, k)`.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) with `Format` if lengths mismatch, indices are invalid, `(j, k)` is not an acyclic bond, or `j -> k` has zero length.

**Example** `let val b = ChemMol.Builder.new () val c6 = {atomicNum = 6, formalCharge = 0, isotope = NONE, explicitH = 0, implicitH = 0, radicals = 0, aromatic = false, hybridization = ChemMol.HybUnspecified, stereo = ChemMol.AtomStereoNone, cip = NONE, atomMap = NONE, props = []} val _ = List.tabulate (4, fn _ => ChemMol.Builder.addAtom (b, c6)) val mkB = fn (u, v) => {src = u, dst = v, order = ChemMol.Single, aromatic = false, conjugated = false, stereo = ChemMol.BondStereoNone, cip = NONE, dir = ChemMol.DirNone, stereoAtoms = NONE} val _ = List.app (fn p => ignore (ChemMol.Builder.addBond (b, mkB p))) [(0, 1), (1, 2), (2, 3)] val m = ChemMol.Builder.freeze b val c = Vector.fromList [Geom3d.pt3 (0.0, 1.0, 0.0), Geom3d.origin3, Geom3d.pt3 (0.0, 0.0, 1.0), Geom3d.pt3 (0.0, ~1.0, 1.0)] val c2 = setDihedral (m, c, 0, 1, 2, 3, 60.0) in Real.abs (dihedralAngle (c2, 0, 1, 2, 3) - 60.0) < 1.0e~9 end`

### <a name="val-tozmatrix"></a>`toZMatrix`

```sml
val toZMatrix : ChemMol.t * Geom3d.point3 vector -> zmatrix_row vector
```

`toZMatrix (mol, coords)` converts Cartesian 3D coordinates of `mol` into a Z-matrix aligned with atom indices `0 .. atomCount mol - 1`.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) with `Format` if `Vector.length coords <> ChemMol.atomCount mol` or coordinates are non-finite.

**Example** `let val b = ChemMol.Builder.new () val c6 = {atomicNum = 6, formalCharge = 0, isotope = NONE, explicitH = 0, implicitH = 0, radicals = 0, aromatic = false, hybridization = ChemMol.HybUnspecified, stereo = ChemMol.AtomStereoNone, cip = NONE, atomMap = NONE, props = []} val i0 = ChemMol.Builder.addAtom (b, c6) val i1 = ChemMol.Builder.addAtom (b, c6) val _ = ChemMol.Builder.addBond (b, {src = i0, dst = i1, order = ChemMol.Single, aromatic = false, conjugated = false, stereo = ChemMol.BondStereoNone, cip = NONE, dir = ChemMol.DirNone, stereoAtoms = NONE}) in Vector.length (toZMatrix (ChemMol.Builder.freeze b, Vector.fromList [Geom3d.origin3, Geom3d.pt3 (1.54, 0.0, 0.0)])) = 2 end`

### <a name="val-fromzmatrix"></a>`fromZMatrix`

```sml
val fromZMatrix : zmatrix_row vector -> Geom3d.point3 vector
```

`fromZMatrix rows` reconstructs Cartesian 3D coordinates from Z-matrix `rows`.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) with `Format` if any reference index is invalid (`< 0` or `>= i`), `bondLen < 0.0`, or values are non-finite.

**Example** `let val b = ChemMol.Builder.new () val c6 = {atomicNum = 6, formalCharge = 0, isotope = NONE, explicitH = 0, implicitH = 0, radicals = 0, aromatic = false, hybridization = ChemMol.HybUnspecified, stereo = ChemMol.AtomStereoNone, cip = NONE, atomMap = NONE, props = []} val _ = List.tabulate (3, fn _ => ChemMol.Builder.addAtom (b, c6)) val mkB = fn (u, v) => {src = u, dst = v, order = ChemMol.Single, aromatic = false, conjugated = false, stereo = ChemMol.BondStereoNone, cip = NONE, dir = ChemMol.DirNone, stereoAtoms = NONE} val _ = (ChemMol.Builder.addBond (b, mkB (0, 1)); ChemMol.Builder.addBond (b, mkB (1, 2))) val m = ChemMol.Builder.freeze b val c = Vector.fromList [Geom3d.origin3, Geom3d.pt3 (1.54, 0.0, 0.0), Geom3d.pt3 (2.05, 1.45, 0.0)] in Real.abs (kabschRmsd (c, fromZMatrix (toZMatrix (m, c)))) < 1.0e~9 end`

### <a name="val-kabschrmsd"></a>`kabschRmsd`

```sml
val kabschRmsd : Geom3d.point3 vector * Geom3d.point3 vector -> real
```

`kabschRmsd (coordsA, coordsB)` returns the minimum RMSD after optimal rigid-body superposition via [`Geom3d.kabschAlign`](../../geom3d/sig/GEOM3D.md#val-kabschalign).

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) with `Format` if lengths differ or coordinates are non-finite.

**Example** `Real.abs (kabschRmsd (Vector.fromList [Geom3d.origin3, Geom3d.pt3 (1.0, 0.0, 0.0)], Vector.fromList [Geom3d.pt3 (0.0, 2.0, 0.0), Geom3d.pt3 (0.0, 3.0, 0.0)])) < 1.0e~12`

### <a name="val-bestsymmetryrmsd"></a>`bestSymmetryRmsd`

```sml
val bestSymmetryRmsd : {heavyOnly : bool} -> ChemMol.t * Geom3d.point3 vector * Geom3d.point3 vector -> real
```

`bestSymmetryRmsd {heavyOnly} (mol, coordsA, coordsB)` computes the minimum Kabsch RMSD over molecular graph automorphisms via [`GraphIso.vf2AllIso`](../../graph/sig/GRAPH_ISO.md#val-vf2alliso).

Auto-sanitizes `Unsanitized` molecules and bounds enumeration with [`ChemLimits.defaults`](../sig/CHEM_LIMITS.md#val-defaults).

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) with `Format` if coordinate lengths mismatch `ChemMol.atomCount mol` or coordinates are non-finite.

**Example** `let val b = ChemMol.Builder.new () val c6 = {atomicNum = 6, formalCharge = 0, isotope = NONE, explicitH = 0, implicitH = 0, radicals = 0, aromatic = false, hybridization = ChemMol.HybUnspecified, stereo = ChemMol.AtomStereoNone, cip = NONE, atomMap = NONE, props = []} val i0 = ChemMol.Builder.addAtom (b, c6) val i1 = ChemMol.Builder.addAtom (b, c6) val _ = ChemMol.Builder.addBond (b, {src = i0, dst = i1, order = ChemMol.Single, aromatic = false, conjugated = false, stereo = ChemMol.BondStereoNone, cip = NONE, dir = ChemMol.DirNone, stereoAtoms = NONE}) val m = ChemMol.Builder.freeze b val c1 = Vector.fromList [Geom3d.origin3, Geom3d.pt3 (1.5, 0.0, 0.0)] val c2 = Vector.fromList [Geom3d.pt3 (1.5, 0.0, 0.0), Geom3d.origin3] in Real.abs (bestSymmetryRmsd {heavyOnly = false} (m, c1, c2)) < 1.0e~12 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bestsymmetryrmsd.heavyonly"></a>`heavyOnly` | `bool` |  |

### <a name="val-embedconformer"></a>`embedConformer`

```sml
val embedConformer : {seed : Word64.word, enforceChirality : bool, useTorsions : bool} -> ChemMol.t -> Geom3d.point3 vector
```

`embedConformer opts mol` generates a 3D conformer for all atoms in `mol` using ETKDG-style distance geometry.

Auto-sanitizes `Unsanitized` molecules, builds and triangle-smooths distance bounds, samples metric distances via [`Random.gen`](../../random/sig/RANDOM.md#type-gen),
embeds top 4 eigenmodes via [`Lapack.eigh`](../../tensor/sig/LAPACK.md#val-eigh), refines 4D bounds/chirality/planarity/torsions via [`Optimize.lbfgs`](../../math/float/sig/OPTIMIZE.md#val-lbfgs), and projects to 3D.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) with `Convergence` on inconsistent distance bounds or sanitization failures.

**Example** `let val b = ChemMol.Builder.new () val c6 = {atomicNum = 6, formalCharge = 0, isotope = NONE, explicitH = 0, implicitH = 0, radicals = 0, aromatic = false, hybridization = ChemMol.HybUnspecified, stereo = ChemMol.AtomStereoNone, cip = NONE, atomMap = NONE, props = []} val i0 = ChemMol.Builder.addAtom (b, c6) val i1 = ChemMol.Builder.addAtom (b, c6) val _ = ChemMol.Builder.addBond (b, {src = i0, dst = i1, order = ChemMol.Single, aromatic = false, conjugated = false, stereo = ChemMol.BondStereoNone, cip = NONE, dir = ChemMol.DirNone, stereoAtoms = NONE}) in Vector.length (embedConformer {seed = 0w1, enforceChirality = true, useTorsions = true} (ChemMol.Builder.freeze b)) = 2 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-embedconformer.seed"></a>`seed` | `Word64.word` |  |
| <a name="fld-embedconformer.enforcechirality"></a>`enforceChirality` | `bool` |  |
| <a name="fld-embedconformer.usetorsions"></a>`useTorsions` | `bool` |  |

### <a name="val-embedmultiple"></a>`embedMultiple`

```sml
val embedMultiple : {numConfs : int, seed : Word64.word, pruneRmsd : real option, limits : ChemLimits.limits} -> ChemMol.t -> ChemMol.t
```

`embedMultiple opts mol` generates up to `numConfs` diverse 3D conformers attached to `mol`.

Enforces `numConfs <= #maxConformers limits` and prunes conformers within `pruneRmsd` via symmetry-aware Kabsch RMSD.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) with `LimitExceeded` if `numConfs > #maxConformers limits`, or `Format` on invalid arguments.

**Example** `let val b = ChemMol.Builder.new () val c6 = {atomicNum = 6, formalCharge = 0, isotope = NONE, explicitH = 0, implicitH = 0, radicals = 0, aromatic = false, hybridization = ChemMol.HybUnspecified, stereo = ChemMol.AtomStereoNone, cip = NONE, atomMap = NONE, props = []} val i0 = ChemMol.Builder.addAtom (b, c6) val i1 = ChemMol.Builder.addAtom (b, c6) val _ = ChemMol.Builder.addBond (b, {src = i0, dst = i1, order = ChemMol.Single, aromatic = false, conjugated = false, stereo = ChemMol.BondStereoNone, cip = NONE, dir = ChemMol.DirNone, stereoAtoms = NONE}) in List.length (ChemMol.conformers (embedMultiple {numConfs = 2, seed = 0w42, pruneRmsd = NONE, limits = ChemLimits.defaults} (ChemMol.Builder.freeze b))) = 2 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-embedmultiple.numconfs"></a>`numConfs` | `int` |  |
| <a name="fld-embedmultiple.seed"></a>`seed` | `Word64.word` |  |
| <a name="fld-embedmultiple.prunermsd"></a>`pruneRmsd` | `real option` |  |
| <a name="fld-embedmultiple.limits"></a>`limits` | `ChemLimits.limits` |  |

### <a name="val-perceivebonds"></a>`perceiveBonds`

```sml
val perceiveBonds : ChemLimits.limits -> ChemMol.t -> ChemMol.t
```

`perceiveBonds lim mol` infers covalent single bonds from 3D coordinates using [`Geom3dSpatial`](../../geom3d/str/Geom3dSpatial.md) and covalent radii.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) if `mol` has more than 1 atom and no conformer, or if `lim` is invalid or exceeded.

**Example** `ChemMol.bondCount (perceiveBonds ChemLimits.defaults ChemMol.empty) = 0`

## See also

[`CHEM_MOL`](../sig/CHEM_MOL.md), [`CHEM_PERCEIVE`](../sig/CHEM_PERCEIVE.md), [`CHEM_FORCEFIELD`](../sig/CHEM_FORCEFIELD.md), `Geom3d`, `Lapack`, `Optimize`, `Random`

---

<sub>Generated by runedoc from lib/chem/chem\_geom3d\_sig.sml; do not edit.</sub>
