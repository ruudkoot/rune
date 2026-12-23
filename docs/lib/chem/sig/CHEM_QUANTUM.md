# signature CHEM_QUANTUM

[Chemistry and Molecular Modeling](../README.md) &rsaquo; Science and engineering &rsaquo; **CHEM_QUANTUM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 25 of 25 entries documented |
| Tests | not listed |
| Source | [lib/chem/chem\_quantum\_sig.sml](../../../../lib/chem/chem_quantum_sig.sml) |

## Synopsis

```sml
signature CHEM_QUANTUM
structure ChemQuantum :> CHEM_QUANTUM
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ChemQuantum`](../str/ChemQuantum.md) | Gaussian Cube volumetric I/O, 256-case Marching Cubes isosurface extraction, Molden GTO/MO/frequency evaluation, streaming ORCA/Gaussian/Psi4 log parsers, and Huckel molecular orbital solver. | [lib/chem/chem\_quantum.sml](../../../../lib/chem/chem_quantum.sml) |

Quantum chemistry I/O, Gaussian Cube volumetric grids and Marching Cubes
isosurfaces, Molden GTO evaluation, ORCA/Gaussian/Psi4 log parsers, and
Huckel molecular orbital solver.

## Contents

[Gaussian Cube Grids and Marching Cubes](#gaussian-cube-grids-and-marching-cubes) &middot;
[Molden GTO Basis, Molecular Orbitals, and Grid Evaluation](#molden-gto-basis-molecular-orbitals-and-grid-evaluation) &middot;
[Quantum Chemistry Log Parsers (ORCA / Gaussian / Psi4)](#quantum-chemistry-log-parsers-orca--gaussian--psi4) &middot;
[Huckel Molecular Orbital (HMO) Solver](#huckel-molecular-orbital-hmo-solver)

## Interface

<pre>
signature CHEM_QUANTUM =
sig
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
  val <a href="#val-parsecube">parseCube</a> : string -&gt; cube_grid
  val <a href="#val-parsecubewith">parseCubeWith</a> : ChemLimits.limits -&gt; string -&gt; cube_grid
  val <a href="#val-tocube">toCube</a> : cube_grid -&gt; string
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
  val <a href="#val-parsemolden">parseMolden</a> : string -&gt; molden_doc
  val <a href="#val-parsemoldenwith">parseMoldenWith</a> : ChemLimits.limits -&gt; string -&gt; molden_doc
  val <a href="#val-tomolden">toMolden</a> : molden_doc -&gt; string
  val <a href="#val-evaluatemoongrid">evaluateMoOnGrid</a> : {
    <a href="#fld-evaluatemoongrid.origin">origin</a> : Geom3d.point3,
    <a href="#fld-evaluatemoongrid.counts">counts</a> : int * int * int,
    <a href="#fld-evaluatemoongrid.axes">axes</a> : Geom3d.vec3 * Geom3d.vec3 * Geom3d.vec3,
    <a href="#fld-evaluatemoongrid.limits">limits</a> : ChemLimits.limits
  } -&gt; molden_doc -&gt; int -&gt; cube_grid
  type <a href="#type-qc_result">qc_result</a> = {
    <a href="#fld-qc_result.program">program</a> : string,
    <a href="#fld-qc_result.coords">coords</a> : Geom3d.point3 vector,
    <a href="#fld-qc_result.atomicnums">atomicNums</a> : int vector,
    <a href="#fld-qc_result.scfenergies">scfEnergies</a> : real list,
    <a href="#fld-qc_result.moenergies">moEnergies</a> : real vector,
    <a href="#fld-qc_result.homoindex">homoIndex</a> : int option,
    <a href="#fld-qc_result.mulcharges">mulCharges</a> : real vector option,
    <a href="#fld-qc_result.lowdincharges">lowdinCharges</a> : real vector option,
    <a href="#fld-qc_result.dipole">dipole</a> : Geom3d.vec3 option,
    <a href="#fld-qc_result.vibfreqs">vibFreqs</a> : real vector,
    <a href="#fld-qc_result.basiscount">basisCount</a> : int,
    <a href="#fld-qc_result.converged">converged</a> : bool
  }
  val <a href="#val-parseorcalog">parseOrcaLog</a> : string -&gt; qc_result
  val <a href="#val-parseorcalogwith">parseOrcaLogWith</a> : ChemLimits.limits -&gt; string -&gt; qc_result
  val <a href="#val-parsegaussianlog">parseGaussianLog</a> : string -&gt; qc_result
  val <a href="#val-parsegaussianlogwith">parseGaussianLogWith</a> : ChemLimits.limits -&gt; string -&gt; qc_result
  val <a href="#val-parsepsi4log">parsePsi4Log</a> : string -&gt; qc_result
  val <a href="#val-parsepsi4logwith">parsePsi4LogWith</a> : ChemLimits.limits -&gt; string -&gt; qc_result
  val <a href="#val-parseqclog">parseQcLog</a> : string -&gt; qc_result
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

Indexed triangle mesh extracted from a 3D scalar field with smooth gradient vertex normals.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-isosurface.vertices"></a>`vertices` | `Geom3d.point3 vector` |  |
| <a name="fld-isosurface.normals"></a>`normals` | `Geom3d.vec3 vector` |  |
| <a name="fld-isosurface.triangles"></a>`triangles` | `(int * int * int) vector` |  |

### <a name="val-parsecube"></a>`parseCube`

```sml
val parseCube : string -> cube_grid
```

`parseCube s` parses a Gaussian Cube file string `s` using [`ChemLimits.defaults`](../sig/CHEM_LIMITS.md#val-defaults).

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) on malformed Cube syntax or exceeded [`ChemLimits.defaults`](../sig/CHEM_LIMITS.md#val-defaults).

**Example** `let val g = parseCube "t\nc\n1 0.0 0.0 0.0\n2 1.0 0.0 0.0\n2 0.0 1.0 0.0\n2 0.0 0.0 1.0\n1 1.0 0.0 0.0 0.0\n0.0 0.1 0.2 0.3 0.4 0.5 0.6 0.7\n" in #counts g = (2, 2, 2) andalso Vector.length (#values g) = 8 end`

### <a name="val-parsecubewith"></a>`parseCubeWith`

```sml
val parseCubeWith : ChemLimits.limits -> string -> cube_grid
```

`parseCubeWith lim s` parses a Gaussian Cube file string `s` enforcing resource limits `lim`.

Checks `nx > 0`, `ny > 0`, `nz > 0`, `nx * ny * nz <= #maxCubeGridPoints lim` in [`IntInf`](../../basis/str/IntInf.md),
and `natoms <= #maxAtoms lim` before allocating the grid vector.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) on syntax errors or exceeded `lim`.

**Example** `let val g = parseCubeWith ChemLimits.strict "t\nc\n1 0.0 0.0 0.0\n1 1.0 0.0 0.0\n1 0.0 1.0 0.0\n1 0.0 0.0 1.0\n6 6.0 0.0 0.0 0.0\n1.5\n" in Vector.sub (#atomicNums g, 0) = 6 end`

### <a name="val-tocube"></a>`toCube`

```sml
val toCube : cube_grid -> string
```

`toCube grid` serializes `grid` into standard Gaussian Cube text format.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) with `Format` if array lengths or grid counts are inconsistent.

**Example** `let val g = parseCube "t\nc\n1 0.0 0.0 0.0\n1 1.0 0.0 0.0\n1 0.0 1.0 0.0\n1 0.0 0.0 1.0\n1 1.0 0.0 0.0 0.0\n0.25\n" val g2 = parseCube (toCube g) in Real.abs (Vector.sub (#values g2, 0) - 0.25) < 1.0e~4 end`

### <a name="val-marchingcubes"></a>`marchingCubes`

```sml
val marchingCubes : {isoLevel : real} -> cube_grid -> isosurface
```

`marchingCubes {isoLevel} grid` extracts a watertight isosurface mesh at `isoLevel` using 256-case Marching Cubes.

Deduplicates vertices along shared grid edges and computes smooth central-difference gradient normals.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) with `Format` if `grid` counts or values are invalid.

**Example** `let val g = {title = "s", comment = "c", origin = Geom3d.origin3, counts = (2, 2, 2), axes = (Geom3d.unitX, Geom3d.unitY, Geom3d.unitZ), atomicNums = Vector.fromList [], charges = Vector.fromList [], coords = Vector.fromList [], values = Vector.fromList [~1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0]} val iso = marchingCubes {isoLevel = 0.0} g in Vector.length (#triangles iso) = 1 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-marchingcubes.isolevel"></a>`isoLevel` | `real` |  |

## Molden GTO Basis, Molecular Orbitals, and Grid Evaluation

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

### <a name="val-parsemolden"></a>`parseMolden`

```sml
val parseMolden : string -> molden_doc
```

`parseMolden s` parses a Molden format string `s` using [`ChemLimits.defaults`](../sig/CHEM_LIMITS.md#val-defaults).

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) on syntax errors or exceeded [`ChemLimits.defaults`](../sig/CHEM_LIMITS.md#val-defaults).

**Example** `let val m = parseMolden "[Molden Format]\n[Atoms] AU\nH 1 1 0.0 0.0 0.0\n[GTO]\n1 0\ns 1 1.0\n1.0 1.0\n\n[MO]\nSym= 1a\nEne= -0.5\nSpin= Alpha\nOccup= 2.0\n1 1.0\n" in Vector.length (#atoms m) = 1 end`

### <a name="val-parsemoldenwith"></a>`parseMoldenWith`

```sml
val parseMoldenWith : ChemLimits.limits -> string -> molden_doc
```

`parseMoldenWith lim s` parses a Molden format string `s` enforcing resource limits `lim`.

Converts `[Atoms] Angs` coordinates to Bohr and preserves `[Atoms] AU` coordinates directly.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) on syntax errors or exceeded `lim`.

**Example** `let val m = parseMoldenWith ChemLimits.strict "[Molden Format]\n[Atoms] AU\nHe 1 2 0.0 0.0 0.0\n" in #atomicNum (Vector.sub (#atoms m, 0)) = 2 end`

### <a name="val-tomolden"></a>`toMolden`

```sml
val toMolden : molden_doc -> string
```

`toMolden doc` serializes `doc` into Molden format text with `[Atoms] AU`.

**Example** `let val m = parseMolden "[Molden Format]\n[Atoms] AU\nH 1 1 0.0 0.0 0.0\n" val m2 = parseMolden (toMolden m) in Vector.length (#atoms m2) = 1 end`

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

**Example** `let val m = parseMolden "[Molden Format]\n[Atoms] AU\nH 1 1 0.0 0.0 0.0\n[GTO]\n1 0\ns 1 1.0\n1.0 1.0\n\n[MO]\nSym= 1s\nEne= -0.5\nSpin= Alpha\nOccup= 2.0\n1 1.0\n" val g = evaluateMoOnGrid {origin = Geom3d.origin3, counts = (1, 1, 1), axes = (Geom3d.unitX, Geom3d.unitY, Geom3d.unitZ), limits = ChemLimits.strict} m 0 in Vector.sub (#values g, 0) > 0.5 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-evaluatemoongrid.origin"></a>`origin` | `Geom3d.point3` |  |
| <a name="fld-evaluatemoongrid.counts"></a>`counts` | `int * int * int` |  |
| <a name="fld-evaluatemoongrid.axes"></a>`axes` | `Geom3d.vec3 * Geom3d.vec3 * Geom3d.vec3` |  |
| <a name="fld-evaluatemoongrid.limits"></a>`limits` | `ChemLimits.limits` |  |

## Quantum Chemistry Log Parsers (ORCA / Gaussian / Psi4)

### <a name="type-qc_result"></a>`qc_result`

```sml
type qc_result = {
  program : string,
  coords : Geom3d.point3 vector,
  atomicNums : int vector,
  scfEnergies : real list,
  moEnergies : real vector,
  homoIndex : int option,
  mulCharges : real vector option,
  lowdinCharges : real vector option,
  dipole : Geom3d.vec3 option,
  vibFreqs : real vector,
  basisCount : int,
  converged : bool
}
```

Normalized cclib-style electronic structure summary (`coords` in Angstrom, energies in Hartree, `dipole` in Debye, `vibFreqs` in cm^-1).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-qc_result.program"></a>`program` | `string` |  |
| <a name="fld-qc_result.coords"></a>`coords` | `Geom3d.point3 vector` |  |
| <a name="fld-qc_result.atomicnums"></a>`atomicNums` | `int vector` |  |
| <a name="fld-qc_result.scfenergies"></a>`scfEnergies` | `real list` |  |
| <a name="fld-qc_result.moenergies"></a>`moEnergies` | `real vector` |  |
| <a name="fld-qc_result.homoindex"></a>`homoIndex` | `int option` |  |
| <a name="fld-qc_result.mulcharges"></a>`mulCharges` | `real vector option` |  |
| <a name="fld-qc_result.lowdincharges"></a>`lowdinCharges` | `real vector option` |  |
| <a name="fld-qc_result.dipole"></a>`dipole` | `Geom3d.vec3 option` |  |
| <a name="fld-qc_result.vibfreqs"></a>`vibFreqs` | `real vector` |  |
| <a name="fld-qc_result.basiscount"></a>`basisCount` | `int` |  |
| <a name="fld-qc_result.converged"></a>`converged` | `bool` |  |

### <a name="val-parseorcalog"></a>`parseOrcaLog`

```sml
val parseOrcaLog : string -> qc_result
```

`parseOrcaLog s` parses an ORCA output log string `s` using [`ChemLimits.defaults`](../sig/CHEM_LIMITS.md#val-defaults).

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) on malformed numbers or exceeded [`ChemLimits.defaults`](../sig/CHEM_LIMITS.md#val-defaults).

**Example** `let val r = parseOrcaLog "O   R   C   A\nFINAL SINGLE POINT ENERGY     -76.342848\nORCA TERMINATED NORMALLY\n" in #program r = "ORCA" andalso #converged r end`

### <a name="val-parseorcalogwith"></a>`parseOrcaLogWith`

```sml
val parseOrcaLogWith : ChemLimits.limits -> string -> qc_result
```

`parseOrcaLogWith lim s` parses an ORCA output log string `s` in bounded memory under `lim`.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) on exceeded `maxInputBytes`/`maxAtoms` or malformed numbers.

**Example** `let val r = parseOrcaLogWith ChemLimits.strict "O   R   C   A\nFINAL SINGLE POINT ENERGY     -1.11\n" in List.length (#scfEnergies r) = 1 end`

### <a name="val-parsegaussianlog"></a>`parseGaussianLog`

```sml
val parseGaussianLog : string -> qc_result
```

`parseGaussianLog s` parses a Gaussian output log string `s` using [`ChemLimits.defaults`](../sig/CHEM_LIMITS.md#val-defaults).

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) on malformed numbers or exceeded [`ChemLimits.defaults`](../sig/CHEM_LIMITS.md#val-defaults).

**Example** `let val r = parseGaussianLog "Entering Gaussian System\nSCF Done:  E(RHF) =  -76.026772\nNormal termination of Gaussian\n" in #program r = "Gaussian" andalso #converged r end`

### <a name="val-parsegaussianlogwith"></a>`parseGaussianLogWith`

```sml
val parseGaussianLogWith : ChemLimits.limits -> string -> qc_result
```

`parseGaussianLogWith lim s` parses a Gaussian output log string `s` in bounded memory under `lim`.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) on exceeded `maxInputBytes`/`maxAtoms` or malformed numbers.

**Example** `let val r = parseGaussianLogWith ChemLimits.strict "SCF Done:  E(RHF) =  -1.11\n" in List.length (#scfEnergies r) = 1 end`

### <a name="val-parsepsi4log"></a>`parsePsi4Log`

```sml
val parsePsi4Log : string -> qc_result
```

`parsePsi4Log s` parses a Psi4 output log string `s` using [`ChemLimits.defaults`](../sig/CHEM_LIMITS.md#val-defaults).

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) on malformed numbers or exceeded [`ChemLimits.defaults`](../sig/CHEM_LIMITS.md#val-defaults).

**Example** `let val r = parsePsi4Log "Psi4: An Open-Source Ab Initio Electronic Structure Package\n@DF-RHF Final Energy:   -76.026772\nPsi4 exiting successfully\n" in #program r = "Psi4" andalso #converged r end`

### <a name="val-parsepsi4logwith"></a>`parsePsi4LogWith`

```sml
val parsePsi4LogWith : ChemLimits.limits -> string -> qc_result
```

`parsePsi4LogWith lim s` parses a Psi4 output log string `s` in bounded memory under `lim`.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) on exceeded `maxInputBytes`/`maxAtoms` or malformed numbers.

**Example** `let val r = parsePsi4LogWith ChemLimits.strict "@RHF Final Energy:   -1.11\n" in List.length (#scfEnergies r) = 1 end`

### <a name="val-parseqclog"></a>`parseQcLog`

```sml
val parseQcLog : string -> qc_result
```

`parseQcLog s` auto-detects ORCA, Gaussian, or Psi4 format and parses `s`.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) with `Format` if the log format is unrecognized.

**Example** `let val r = parseQcLog "Entering Gaussian System\nSCF Done:  E(RHF) =  -76.026\n" in #program r = "Gaussian" end`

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

Applies Streitwieser heteroatom `h_X` and `k_XY` corrections for N, O, S, B, and halogens, diagonalizes via [`LinAlg.symEigen`](../../math/float/sig/LIN_ALG.md#val-symeigen),
fills electrons by Aufbau/Hund rules, and computes Coulson net pi charges and pi bond orders. Conventionally `beta < 0.0`.

**Example** `let val b = ChemMol.Builder.new () val a = {atomicNum = 6, formalCharge = 0, isotope = NONE, explicitH = 0, implicitH = 0, radicals = 0, aromatic = false, hybridization = ChemMol.HybUnspecified, stereo = ChemMol.AtomStereoNone, cip = NONE, atomMap = NONE, props = []} val i0 = ChemMol.Builder.addAtom (b, a) val i1 = ChemMol.Builder.addAtom (b, a) val _ = ChemMol.Builder.addBond (b, {src = i0, dst = i1, order = ChemMol.Double, aromatic = false, conjugated = false, stereo = ChemMol.BondStereoNone, cip = NONE, dir = ChemMol.DirNone, stereoAtoms = NONE}) val res = huckelMo {alpha = 0.0, beta = ~1.0} (ChemMol.Builder.freeze b) in Real.abs (#totalPiEnergy res + 2.0) < 1.0e~9 andalso #homoIndex res = SOME 0 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-huckelmo.alpha"></a>`alpha` | `real` |  |
| <a name="fld-huckelmo.beta"></a>`beta` | `real` |  |

## See also

[`CHEM_ERROR`](../sig/CHEM_ERROR.md), [`CHEM_LIMITS`](../sig/CHEM_LIMITS.md), [`CHEM_MOL`](../sig/CHEM_MOL.md), `Geom3d`, `LinAlg`

---

<sub>Generated by runedoc from lib/chem/chem\_quantum\_sig.sml; do not edit.</sub>
