# signature CHEM_QUANTUM

[Chemistry and Molecular Modeling](../README.md) &rsaquo; Science and engineering &rsaquo; **CHEM_QUANTUM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 17 of 17 entries documented |
| Tests | not listed |
| Source | [lib/chem/chem\_quantum\_sig.sml](../../../../lib/chem/chem_quantum_sig.sml) |

## Synopsis

```sml
signature CHEM_QUANTUM
structure ChemQuantum :> CHEM_QUANTUM
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ChemQuantum`](../str/ChemQuantum.md) | Core quantum chemistry volumetric grids, triclinic Marching Cubes via `MeshImplicit`, Molden GTO/MO grid evaluation, CODATA 2022 constants via `PhysConst`, and Huckel molecular orbital solver. | [lib/chem/chem\_quantum.sml](../../../../lib/chem/chem_quantum.sml) |

Core quantum chemistry volumetric grid evaluation, triclinic-aware Marching
Cubes isosurface extraction via [`MeshImplicit`](../../mesh/str/MeshImplicit.md), Molden GTO/MO grid
evaluation, CODATA 2022 atomic-unit constants via [`PhysConst`](../../units/str/PhysConst.md), and Huckel
molecular orbital solver.

## Contents

[CODATA 2022 Atomic-Unit Conversion Constants](#codata-2022-atomic-unit-conversion-constants) &middot;
[Gaussian Cube Grids and Marching Cubes](#gaussian-cube-grids-and-marching-cubes) &middot;
[Molden GTO Basis and Grid Evaluation](#molden-gto-basis-and-grid-evaluation) &middot;
[Huckel Molecular Orbital (HMO) Solver](#huckel-molecular-orbital-hmo-solver)

## Interface

<pre>
signature CHEM_QUANTUM =
sig
  val <a href="#val-bohrtoang">bohrToAng</a> : real
  val <a href="#val-angtobohr">angToBohr</a> : real
  val <a href="#val-autodebye">auToDebye</a> : real
  type <a href="#type-cube_grid">cube_grid</a> = {
    <a href="#fld-cube_grid.title">title</a> : string,
    <a href="#fld-cube_grid.comment">comment</a> : string,
    <a href="#fld-cube_grid.origin">origin</a> : Geom3d.point3,
    <a href="#fld-cube_grid.counts">counts</a> : int * int * int,
    <a href="#fld-cube_grid.axes">axes</a> : Geom3d.vec3 * Geom3d.vec3 * Geom3d.vec3,
    <a href="#fld-cube_grid.atomicnums">atomicNums</a> : int vector,
    <a href="#fld-cube_grid.charges">charges</a> : real vector,
    <a href="#fld-cube_grid.coords">coords</a> : Geom3d.point3 vector,
    <a href="#fld-cube_grid.values">values</a> : real vector
  }
  type <a href="#type-isosurface">isosurface</a> = {
    <a href="#fld-isosurface.vertices">vertices</a> : Geom3d.point3 vector,
    <a href="#fld-isosurface.normals">normals</a> : Geom3d.vec3 vector,
    <a href="#fld-isosurface.triangles">triangles</a> : (int * int * int) vector
  }
  val <a href="#val-checkgridbounds">checkGridBounds</a> : ChemLimits.limits * IntInf.int * IntInf.int * IntInf.int -&gt; int * int * int
  val <a href="#val-marchingcubes">marchingCubes</a> : {<a href="#fld-marchingcubes.isolevel">isoLevel</a> : real} -&gt; cube_grid -&gt; isosurface
  datatype <a href="#type-gto_shell_kind">gto_shell_kind</a> =
      <a href="#con-shells">ShellS</a>
    | <a href="#con-shellp">ShellP</a>
    | <a href="#con-shelld">ShellD</a>
    | <a href="#con-shellf">ShellF</a>
    | <a href="#con-shellg">ShellG</a>
  type <a href="#type-gto_primitive">gto_primitive</a> = {
    <a href="#fld-gto_primitive.alpha">alpha</a> : real,
    <a href="#fld-gto_primitive.coeff">coeff</a> : real
  }
  type <a href="#type-gto_shell">gto_shell</a> = {
    <a href="#fld-gto_shell.atomidx">atomIdx</a> : int,
    <a href="#fld-gto_shell.kind">kind</a> : gto_shell_kind,
    <a href="#fld-gto_shell.primitives">primitives</a> : gto_primitive list
  }
  type <a href="#type-mo_orbital">mo_orbital</a> = {
    <a href="#fld-mo_orbital.symmetry">symmetry</a> : string,
    <a href="#fld-mo_orbital.energy">energy</a> : real,
    <a href="#fld-mo_orbital.spin">spin</a> : string,
    <a href="#fld-mo_orbital.occupation">occupation</a> : real,
    <a href="#fld-mo_orbital.coeffs">coeffs</a> : real vector
  }
  type <a href="#type-molden_doc">molden_doc</a> = {
    <a href="#fld-molden_doc.atoms">atoms</a> : {symbol : string, atomicNum : int, pos : Geom3d.point3} vector,
    <a href="#fld-molden_doc.spherical">spherical</a> : {d : bool, f : bool, g : bool},
    <a href="#fld-molden_doc.shells">shells</a> : gto_shell list,
    <a href="#fld-molden_doc.mos">mos</a> : mo_orbital list,
    <a href="#fld-molden_doc.vibfreqs">vibFreqs</a> : real list,
    <a href="#fld-molden_doc.vibmodes">vibModes</a> : Geom3d.vec3 vector list
  }
  val <a href="#val-shellbasiscount">shellBasisCount</a> : {<a href="#fld-shellbasiscount.d">d</a> : bool, <a href="#fld-shellbasiscount.f">f</a> : bool, <a href="#fld-shellbasiscount.g">g</a> : bool} -&gt; gto_shell_kind -&gt; int
  val <a href="#val-totalaocount">totalAoCount</a> : {<a href="#fld-totalaocount.d">d</a> : bool, <a href="#fld-totalaocount.f">f</a> : bool, <a href="#fld-totalaocount.g">g</a> : bool} -&gt; gto_shell list -&gt; int
  val <a href="#val-evaluatemoongrid">evaluateMoOnGrid</a> : {
    <a href="#fld-evaluatemoongrid.origin">origin</a> : Geom3d.point3,
    <a href="#fld-evaluatemoongrid.counts">counts</a> : int * int * int,
    <a href="#fld-evaluatemoongrid.axes">axes</a> : Geom3d.vec3 * Geom3d.vec3 * Geom3d.vec3,
    <a href="#fld-evaluatemoongrid.limits">limits</a> : ChemLimits.limits
  } -&gt; molden_doc -&gt; int -&gt; cube_grid
  type <a href="#type-huckel_result">huckel_result</a> = {
    <a href="#fld-huckel_result.piatomindices">piAtomIndices</a> : int vector,
    <a href="#fld-huckel_result.energies">energies</a> : real vector,
    <a href="#fld-huckel_result.orbitals">orbitals</a> : real vector vector,
    <a href="#fld-huckel_result.totalpienergy">totalPiEnergy</a> : real,
    <a href="#fld-huckel_result.homoindex">homoIndex</a> : int option,
    <a href="#fld-huckel_result.lumoindex">lumoIndex</a> : int option,
    <a href="#fld-huckel_result.charges">charges</a> : real vector,
    <a href="#fld-huckel_result.bondorders">bondOrders</a> : (int * int * real) list
  }
  val <a href="#val-huckelmo">huckelMo</a> : {<a href="#fld-huckelmo.alpha">alpha</a> : real, <a href="#fld-huckelmo.beta">beta</a> : real} -&gt; ChemMol.t -&gt; huckel_result
end
</pre>

## CODATA 2022 Atomic-Unit Conversion Constants

### <a name="val-bohrtoang"></a>`bohrToAng`

```sml
val bohrToAng : real
```

Bohr radius in Angstroms (`a_0 / Angstrom`), derived from [`PhysConst.bohrRadius`](../../units/sig/PHYS_CONST.md#val-bohrradius).

### <a name="val-angtobohr"></a>`angToBohr`

```sml
val angToBohr : real
```

Angstroms to Bohr conversion factor (`1.0 / bohrToAng`).

### <a name="val-autodebye"></a>`auToDebye`

```sml
val auToDebye : real
```

Atomic unit of electric dipole moment (`e * a_0`) in Debye, derived from [`PhysConst`](../../units/str/PhysConst.md).

## Gaussian Cube Grids and Marching Cubes

### <a name="type-cube_grid"></a>`cube_grid`

```sml
type cube_grid = {
  title : string,
  comment : string,
  origin : Geom3d.point3,
  counts : int * int * int,
  axes : Geom3d.vec3 * Geom3d.vec3 * Geom3d.vec3,
  atomicNums : int vector,
  charges : real vector,
  coords : Geom3d.point3 vector,
  values : real vector
}
```

Volumetric 3D scalar field in Gaussian Cube format (`values` indexed as `ix * ny * nz + iy * nz + iz`, lengths in Bohr).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cube_grid.title"></a>`title` | `string` |  |
| <a name="fld-cube_grid.comment"></a>`comment` | `string` |  |
| <a name="fld-cube_grid.origin"></a>`origin` | `Geom3d.point3` |  |
| <a name="fld-cube_grid.counts"></a>`counts` | `int * int * int` |  |
| <a name="fld-cube_grid.axes"></a>`axes` | `Geom3d.vec3 * Geom3d.vec3 * Geom3d.vec3` |  |
| <a name="fld-cube_grid.atomicnums"></a>`atomicNums` | `int vector` |  |
| <a name="fld-cube_grid.charges"></a>`charges` | `real vector` |  |
| <a name="fld-cube_grid.coords"></a>`coords` | `Geom3d.point3 vector` |  |
| <a name="fld-cube_grid.values"></a>`values` | `real vector` |  |

### <a name="type-isosurface"></a>`isosurface`

```sml
type isosurface = {
  vertices : Geom3d.point3 vector,
  normals : Geom3d.vec3 vector,
  triangles : (int * int * int) vector
}
```

Indexed triangle mesh extracted from a 3D scalar field with smooth vertex normals.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-isosurface.vertices"></a>`vertices` | `Geom3d.point3 vector` |  |
| <a name="fld-isosurface.normals"></a>`normals` | `Geom3d.vec3 vector` |  |
| <a name="fld-isosurface.triangles"></a>`triangles` | `(int * int * int) vector` |  |

### <a name="val-checkgridbounds"></a>`checkGridBounds`

```sml
val checkGridBounds : ChemLimits.limits * IntInf.int * IntInf.int * IntInf.int -> int * int * int
```

`checkGridBounds (lim, nx, ny, nz)` validates cube grid dimensions against `lim` and 31-bit bounds.

Checks `ChemLimits.validate lim`, strictly positive counts, `nx * ny * nz <= #maxCubeGridPoints lim` in [`IntInf`](../../basis/str/IntInf.md), and 31-bit vector size.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) with `Format` or `LimitExceeded` on invalid limits, non-positive dimensions, or exceeded limits.

**Example** `checkGridBounds (ChemLimits.defaults, IntInf.fromInt 2, IntInf.fromInt 3, IntInf.fromInt 4) = (2, 3, 4)`

### <a name="val-marchingcubes"></a>`marchingCubes`

```sml
val marchingCubes : {isoLevel : real} -> cube_grid -> isosurface
```

`marchingCubes {isoLevel} grid` extracts a watertight isosurface mesh at `isoLevel` via [`MeshImplicit.marchingCubesAffine`](../../mesh/sig/MESH_IMPLICIT.md#val-marchingcubesaffine).

Validates dimensions and `nx * ny * nz` in [`IntInf`](../../basis/str/IntInf.md) before grid conversion, delegates triclinic MC33 surface extraction to [`MeshImplicit`](../../mesh/str/MeshImplicit.md), and computes area-weighted smooth vertex normals.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) with `Format` or `LimitExceeded` if `grid` counts, axes, or values are invalid.

**Example** `let val g = {title = "s", comment = "c", origin = Geom3d.origin3, counts = (2, 2, 2), axes = (Geom3d.unitX, Geom3d.unitY, Geom3d.unitZ), atomicNums = Vector.fromList [], charges = Vector.fromList [], coords = Vector.fromList [], values = Vector.fromList [~1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0]} val iso = marchingCubes {isoLevel = 0.0} g in Vector.length (#triangles iso) = 1 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-marchingcubes.isolevel"></a>`isoLevel` | `real` |  |

## Molden GTO Basis and Grid Evaluation

### <a name="type-gto_shell_kind"></a>`gto_shell_kind`

```sml
datatype gto_shell_kind =
    ShellS
  | ShellP
  | ShellD
  | ShellF
  | ShellG
```

Angular momentum kind of a Gaussian-type orbital shell.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-shells"></a>`ShellS` |  | s-shell (l = 0, 1 basis function). |
| <a name="con-shellp"></a>`ShellP` |  | p-shell (l = 1, 3 basis functions: x, y, z). |
| <a name="con-shelld"></a>`ShellD` |  | d-shell (l = 2, 5 spherical or 6 Cartesian basis functions). |
| <a name="con-shellf"></a>`ShellF` |  | f-shell (l = 3, 7 spherical or 10 Cartesian basis functions). |
| <a name="con-shellg"></a>`ShellG` |  | g-shell (l = 4, 9 spherical or 15 Cartesian basis functions). |

### <a name="type-gto_primitive"></a>`gto_primitive`

```sml
type gto_primitive = {
  alpha : real,
  coeff : real
}
```

Single primitive Gaussian exponent (`Bohr^-2`) and contraction coefficient.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gto_primitive.alpha"></a>`alpha` | `real` |  |
| <a name="fld-gto_primitive.coeff"></a>`coeff` | `real` |  |

### <a name="type-gto_shell"></a>`gto_shell`

```sml
type gto_shell = {
  atomIdx : int,
  kind : gto_shell_kind,
  primitives : gto_primitive list
}
```

Contracted GTO shell centered on 0-based atom index `atomIdx`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gto_shell.atomidx"></a>`atomIdx` | `int` |  |
| <a name="fld-gto_shell.kind"></a>`kind` | `gto_shell_kind` |  |
| <a name="fld-gto_shell.primitives"></a>`primitives` | `gto_primitive list` |  |

### <a name="type-mo_orbital"></a>`mo_orbital`

```sml
type mo_orbital = {
  symmetry : string,
  energy : real,
  spin : string,
  occupation : real,
  coeffs : real vector
}
```

Molecular orbital metadata and linear-combination coefficients over atomic basis functions.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mo_orbital.symmetry"></a>`symmetry` | `string` |  |
| <a name="fld-mo_orbital.energy"></a>`energy` | `real` |  |
| <a name="fld-mo_orbital.spin"></a>`spin` | `string` |  |
| <a name="fld-mo_orbital.occupation"></a>`occupation` | `real` |  |
| <a name="fld-mo_orbital.coeffs"></a>`coeffs` | `real vector` |  |

### <a name="type-molden_doc"></a>`molden_doc`

```sml
type molden_doc = {
  atoms : {symbol : string, atomicNum : int, pos : Geom3d.point3} vector,
  spherical : {d : bool, f : bool, g : bool},
  shells : gto_shell list,
  mos : mo_orbital list,
  vibFreqs : real list,
  vibModes : Geom3d.vec3 vector list
}
```

Parsed Molden document with atom coordinates in Bohr, basis shells, MOs, and vibrational modes.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-molden_doc.atoms"></a>`atoms` | `{symbol : string, atomicNum : int, pos : Geom3d.point3} vector` |  |
| <a name="fld-molden_doc.spherical"></a>`spherical` | `{d : bool, f : bool, g : bool}` |  |
| <a name="fld-molden_doc.shells"></a>`shells` | `gto_shell list` |  |
| <a name="fld-molden_doc.mos"></a>`mos` | `mo_orbital list` |  |
| <a name="fld-molden_doc.vibfreqs"></a>`vibFreqs` | `real list` |  |
| <a name="fld-molden_doc.vibmodes"></a>`vibModes` | `Geom3d.vec3 vector list` |  |

### <a name="val-shellbasiscount"></a>`shellBasisCount`

```sml
val shellBasisCount : {d : bool, f : bool, g : bool} -> gto_shell_kind -> int
```

`shellBasisCount sph k` returns the number of basis functions in a shell of kind `k` under spherical flags `sph`.

**Example** `shellBasisCount {d = true, f = false, g = false} ShellD = 5`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-shellbasiscount.d"></a>`d` | `bool` |  |
| <a name="fld-shellbasiscount.f"></a>`f` | `bool` |  |
| <a name="fld-shellbasiscount.g"></a>`g` | `bool` |  |

### <a name="val-totalaocount"></a>`totalAoCount`

```sml
val totalAoCount : {d : bool, f : bool, g : bool} -> gto_shell list -> int
```

`totalAoCount sph shells` sums the atomic-orbital basis function counts across `shells`.

**Example** `totalAoCount {d = true, f = true, g = true} [{atomIdx = 0, kind = ShellS, primitives = []}, {atomIdx = 0, kind = ShellP, primitives = []}] = 4`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-totalaocount.d"></a>`d` | `bool` |  |
| <a name="fld-totalaocount.f"></a>`f` | `bool` |  |
| <a name="fld-totalaocount.g"></a>`g` | `bool` |  |

### <a name="val-evaluatemoongrid"></a>`evaluateMoOnGrid`

```sml
val evaluateMoOnGrid : {
  origin : Geom3d.point3,
  counts : int * int * int,
  axes : Geom3d.vec3 * Geom3d.vec3 * Geom3d.vec3,
  limits : ChemLimits.limits
} -> molden_doc -> int -> cube_grid
```

`evaluateMoOnGrid {origin, counts, axes, limits} doc moIdx` evaluates MO `moIdx` on a 3D Bohr grid.

Evaluates normalized Cartesian or real spherical Gaussian primitives and checks `maxCubeGridPoints` before allocation.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) on out-of-range `moIdx`, inconsistent AO counts, or exceeded `limits`.

**Example** `let val doc : molden_doc = {atoms = Vector.fromList [{symbol = "H", atomicNum = 1, pos = Geom3d.origin3}], spherical = {d = false, f = false, g = false}, shells = [{atomIdx = 0, kind = ShellS, primitives = [{alpha = 1.0, coeff = 1.0}]}], mos = [{symmetry = "1s", energy = ~0.5, spin = "Alpha", occupation = 2.0, coeffs = Vector.fromList [1.0]}], vibFreqs = [], vibModes = []} val g = evaluateMoOnGrid {origin = Geom3d.origin3, counts = (1, 1, 1), axes = (Geom3d.unitX, Geom3d.unitY, Geom3d.unitZ), limits = ChemLimits.strict} doc 0 in Vector.sub (#values g, 0) > 0.5 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-evaluatemoongrid.origin"></a>`origin` | `Geom3d.point3` |  |
| <a name="fld-evaluatemoongrid.counts"></a>`counts` | `int * int * int` |  |
| <a name="fld-evaluatemoongrid.axes"></a>`axes` | `Geom3d.vec3 * Geom3d.vec3 * Geom3d.vec3` |  |
| <a name="fld-evaluatemoongrid.limits"></a>`limits` | `ChemLimits.limits` |  |

## Huckel Molecular Orbital (HMO) Solver

### <a name="type-huckel_result"></a>`huckel_result`

```sml
type huckel_result = {
  piAtomIndices : int vector,
  energies : real vector,
  orbitals : real vector vector,
  totalPiEnergy : real,
  homoIndex : int option,
  lumoIndex : int option,
  charges : real vector,
  bondOrders : (int * int * real) list
}
```

Result of a Huckel pi-system diagonalization including orbitals, total pi energy, Coulson charges, and pi bond orders.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-huckel_result.piatomindices"></a>`piAtomIndices` | `int vector` |  |
| <a name="fld-huckel_result.energies"></a>`energies` | `real vector` |  |
| <a name="fld-huckel_result.orbitals"></a>`orbitals` | `real vector vector` |  |
| <a name="fld-huckel_result.totalpienergy"></a>`totalPiEnergy` | `real` |  |
| <a name="fld-huckel_result.homoindex"></a>`homoIndex` | `int option` |  |
| <a name="fld-huckel_result.lumoindex"></a>`lumoIndex` | `int option` |  |
| <a name="fld-huckel_result.charges"></a>`charges` | `real vector` |  |
| <a name="fld-huckel_result.bondorders"></a>`bondOrders` | `(int * int * real) list` |  |

### <a name="val-huckelmo"></a>`huckelMo`

```sml
val huckelMo : {alpha : real, beta : real} -> ChemMol.t -> huckel_result
```

`huckelMo {alpha, beta} mol` solves the Huckel MO Hamiltonian of `mol`'s conjugated sp2/aromatic pi system.

Applies Streitwieser heteroatom `h_X` and `k_XY` corrections for N, O, S, B, and halogens, diagonalizes via [`Lapack.eigh`](../../tensor/sig/LAPACK.md#val-eigh),
fills electrons by Aufbau/Hund rules, and computes Coulson net pi charges and pi bond orders. Conventionally `beta < 0.0`.

**Example** `let val b = ChemMol.Builder.new () val a = {atomicNum = 6, formalCharge = 0, isotope = NONE, explicitH = 0, implicitH = 0, radicals = 0, aromatic = false, hybridization = ChemMol.HybUnspecified, stereo = ChemMol.AtomStereoNone, cip = NONE, atomMap = NONE, props = []} val i0 = ChemMol.Builder.addAtom (b, a) val i1 = ChemMol.Builder.addAtom (b, a) val _ = ChemMol.Builder.addBond (b, {src = i0, dst = i1, order = ChemMol.Double, aromatic = false, conjugated = false, stereo = ChemMol.BondStereoNone, cip = NONE, dir = ChemMol.DirNone, stereoAtoms = NONE}) val res = huckelMo {alpha = 0.0, beta = ~1.0} (ChemMol.Builder.freeze b) in Real.abs (#totalPiEnergy res + 2.0) < 1.0e~9 andalso #homoIndex res = SOME 0 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-huckelmo.alpha"></a>`alpha` | `real` |  |
| <a name="fld-huckelmo.beta"></a>`beta` | `real` |  |

## See also

[`CHEM_ERROR`](../sig/CHEM_ERROR.md), [`CHEM_LIMITS`](../sig/CHEM_LIMITS.md), [`CHEM_MOL`](../sig/CHEM_MOL.md), `Geom3d`, `Lapack`, `MeshImplicit`, `PhysConst`

---

<sub>Generated by runedoc from lib/chem/chem\_quantum\_sig.sml; do not edit.</sub>
