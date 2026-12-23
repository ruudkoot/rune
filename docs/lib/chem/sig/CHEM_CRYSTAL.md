# signature CHEM_CRYSTAL

[Chemistry and Molecular Modeling](../README.md) &rsaquo; Science and engineering &rsaquo; **CHEM_CRYSTAL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 28 of 28 entries documented |
| Tests | not listed |
| Source | [lib/chem/chem\_crystal\_sig.sml](../../../../lib/chem/chem_crystal_sig.sml) |

## Synopsis

```sml
signature CHEM_CRYSTAL
structure ChemCrystal :> CHEM_CRYSTAL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ChemCrystal`](../str/ChemCrystal.md) | Periodic crystal structures, exact rational symmetry operations, full 230 space groups, CIF/POSCAR/extXYZ codecs, Niggli reduction, supercells, surface slabs, PBC neighbor lists, RDF, and powder XRD. | [lib/chem/chem\_crystal.sml](../../../../lib/chem/chem_crystal.sml) |

Periodic crystal structures, exact rational symmetry operations, full 230
space groups, CIF/POSCAR/extXYZ codecs, Niggli reduction, supercells,
surface slabs, PBC neighbor lists, RDF, and powder XRD.

## Contents

[Types](#types) &middot;
[Unit cell and lattice geometry](#unit-cell-and-lattice-geometry) &middot;
[Exact rational symmetry operations and 230 space groups](#exact-rational-symmetry-operations-and-230-space-groups) &middot;
[Crystal file formats and ChemMol conversion](#crystal-file-formats-and-chemmol-conversion) &middot;
[Materials science algorithms](#materials-science-algorithms)

## Interface

<pre>
signature CHEM_CRYSTAL =
sig
  type <a href="#type-cell">cell</a> = {
    <a href="#fld-cell.a">a</a> : Geom3d.vec3,
    <a href="#fld-cell.b">b</a> : Geom3d.vec3,
    <a href="#fld-cell.c">c</a> : Geom3d.vec3,
    <a href="#fld-cell.periodic">periodic</a> : bool * bool * bool
  }
  type <a href="#type-site">site</a> = {
    <a href="#fld-site.atomicnum">atomicNum</a> : int,
    <a href="#fld-site.label">label</a> : string,
    <a href="#fld-site.frac">frac</a> : real * real * real,
    <a href="#fld-site.occupancy">occupancy</a> : real,
    <a href="#fld-site.charge">charge</a> : real
  }
  type <a href="#type-symop">symop</a> = {
    <a href="#fld-symop.rot">rot</a> : (int * int * int) * (int * int * int) * (int * int * int),
    <a href="#fld-symop.trans">trans</a> : Rational.t * Rational.t * Rational.t
  }
  type <a href="#type-crystal">crystal</a> = {
    <a href="#fld-crystal.title">title</a> : string,
    <a href="#fld-crystal.cell">cell</a> : cell,
    <a href="#fld-crystal.spacegroup">spaceGroup</a> : string option,
    <a href="#fld-crystal.hallnumber">hallNumber</a> : int option,
    <a href="#fld-crystal.sites">sites</a> : site vector
  }
  val <a href="#val-fromcellparams">fromCellParams</a> : {
    <a href="#fld-fromcellparams.a">a</a> : real,
    <a href="#fld-fromcellparams.b">b</a> : real,
    <a href="#fld-fromcellparams.c">c</a> : real,
    <a href="#fld-fromcellparams.alphadeg">alphaDeg</a> : real,
    <a href="#fld-fromcellparams.betadeg">betaDeg</a> : real,
    <a href="#fld-fromcellparams.gammadeg">gammaDeg</a> : real,
    <a href="#fld-fromcellparams.periodic">periodic</a> : bool * bool * bool
  } -&gt; cell
  val <a href="#val-tocellparams">toCellParams</a> : cell -&gt; {
    <a href="#fld-tocellparams.a">a</a> : real,
    <a href="#fld-tocellparams.b">b</a> : real,
    <a href="#fld-tocellparams.c">c</a> : real,
    <a href="#fld-tocellparams.alphadeg">alphaDeg</a> : real,
    <a href="#fld-tocellparams.betadeg">betaDeg</a> : real,
    <a href="#fld-tocellparams.gammadeg">gammaDeg</a> : real
  }
  val <a href="#val-cellvolume">cellVolume</a> : cell -&gt; real
  val <a href="#val-reciprocalcell">reciprocalCell</a> : cell -&gt; {
    <a href="#fld-reciprocalcell.astar">aStar</a> : Geom3d.vec3,
    <a href="#fld-reciprocalcell.bstar">bStar</a> : Geom3d.vec3,
    <a href="#fld-reciprocalcell.cstar">cStar</a> : Geom3d.vec3
  }
  val <a href="#val-fractocart">fracToCart</a> : cell -&gt; real * real * real -&gt; Geom3d.point3
  val <a href="#val-carttofrac">cartToFrac</a> : cell -&gt; Geom3d.point3 -&gt; real * real * real
  val <a href="#val-parsesymop">parseSymOp</a> : string -&gt; symop
  val <a href="#val-spacegroupsymops">spaceGroupSymOps</a> : int -&gt; symop list
  val <a href="#val-spacegroupbysymbol">spaceGroupBySymbol</a> : string -&gt; {<a href="#fld-spacegroupbysymbol.number">number</a> : int, <a href="#fld-spacegroupbysymbol.symbol">symbol</a> : string, <a href="#fld-spacegroupbysymbol.ops">ops</a> : symop list}
  val <a href="#val-expandsymmetry">expandSymmetry</a> : {<a href="#fld-expandsymmetry.limits">limits</a> : ChemLimits.limits, <a href="#fld-expandsymmetry.tol">tol</a> : real} -&gt; crystal -&gt; symop list -&gt; crystal
  val <a href="#val-parsecif">parseCif</a> : string -&gt; crystal
  val <a href="#val-parsecifwith">parseCifWith</a> : ChemLimits.limits -&gt; string -&gt; crystal
  val <a href="#val-tocif">toCif</a> : crystal -&gt; string
  val <a href="#val-parseposcar">parsePoscar</a> : string -&gt; crystal
  val <a href="#val-toposcar">toPoscar</a> : {<a href="#fld-toposcar.direct">direct</a> : bool} -&gt; crystal -&gt; string
  val <a href="#val-parseextxyz">parseExtXyz</a> : string -&gt; crystal
  val <a href="#val-toextxyz">toExtXyz</a> : crystal -&gt; string
  val <a href="#val-tochemmol">toChemMol</a> : ChemLimits.limits -&gt; crystal -&gt; ChemMol.t
  val <a href="#val-nigglireduce">niggliReduce</a> : {<a href="#fld-nigglireduce.tol">tol</a> : real} -&gt; crystal -&gt; crystal
  val <a href="#val-makesupercell">makeSupercell</a> : ChemLimits.limits -&gt; (int * int * int) -&gt; crystal -&gt; crystal
  val <a href="#val-cutslab">cutSlab</a> : {<a href="#fld-cutslab.miller">miller</a> : int * int * int, <a href="#fld-cutslab.layers">layers</a> : int, <a href="#fld-cutslab.vacuum">vacuum</a> : real} -&gt; crystal -&gt; crystal
  val <a href="#val-neighborlist">neighborList</a> : real -&gt; crystal -&gt; {<a href="#fld-neighborlist.i">i</a> : int, <a href="#fld-neighborlist.j">j</a> : int, <a href="#fld-neighborlist.shift">shift</a> : int * int * int, <a href="#fld-neighborlist.dist">dist</a> : real} list
  val <a href="#val-rdf">rdf</a> : {<a href="#fld-rdf.rmax">rMax</a> : real, <a href="#fld-rdf.bins">bins</a> : int} -&gt; crystal -&gt; {r : real vector, g : real vector}
  val <a href="#val-powderxrd">powderXrd</a> : {
    <a href="#fld-powderxrd.wavelength">wavelength</a> : real,
    <a href="#fld-powderxrd.twothetamin">twoThetaMin</a> : real,
    <a href="#fld-powderxrd.twothetamax">twoThetaMax</a> : real,
    <a href="#fld-powderxrd.step">step</a> : real,
    <a href="#fld-powderxrd.fwhm">fwhm</a> : real
  } -&gt; crystal -&gt; {
    twoTheta : real vector,
    intensity : real vector,
    reflections : {h : int, k : int, l : int, twoTheta : real, intensity : real} list
  }
end
</pre>

## Types

### <a name="type-cell"></a>`cell`

```sml
type cell = {
  a : Geom3d.vec3,
  b : Geom3d.vec3,
  c : Geom3d.vec3,
  periodic : bool * bool * bool
}
```

Periodic unit cell spanned by lattice vectors `a`, `b`, `c` (Angstroms) and per-axis periodicity flags.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cell.a"></a>`a` | `Geom3d.vec3` |  |
| <a name="fld-cell.b"></a>`b` | `Geom3d.vec3` |  |
| <a name="fld-cell.c"></a>`c` | `Geom3d.vec3` |  |
| <a name="fld-cell.periodic"></a>`periodic` | `bool * bool * bool` |  |

### <a name="type-site"></a>`site`

```sml
type site = {
  atomicNum : int,
  label : string,
  frac : real * real * real,
  occupancy : real,
  charge : real
}
```

Crystallographic atomic site in fractional coordinates `(u, v, w)` with occupancy and formal charge.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-site.atomicnum"></a>`atomicNum` | `int` |  |
| <a name="fld-site.label"></a>`label` | `string` |  |
| <a name="fld-site.frac"></a>`frac` | `real * real * real` |  |
| <a name="fld-site.occupancy"></a>`occupancy` | `real` |  |
| <a name="fld-site.charge"></a>`charge` | `real` |  |

### <a name="type-symop"></a>`symop`

```sml
type symop = {
  rot : (int * int * int) * (int * int * int) * (int * int * int),
  trans : Rational.t * Rational.t * Rational.t
}
```

Exact crystallographic affine symmetry operation `(R, t)` mapping `r' = R * r + t`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-symop.rot"></a>`rot` | `(int * int * int) * (int * int * int) * (int * int * int)` |  |
| <a name="fld-symop.trans"></a>`trans` | `Rational.t * Rational.t * Rational.t` |  |

### <a name="type-crystal"></a>`crystal`

```sml
type crystal = {
  title : string,
  cell : cell,
  spaceGroup : string option,
  hallNumber : int option,
  sites : site vector
}
```

Periodic crystal structure with title, unit cell, optional space-group metadata, and sites.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-crystal.title"></a>`title` | `string` |  |
| <a name="fld-crystal.cell"></a>`cell` | `cell` |  |
| <a name="fld-crystal.spacegroup"></a>`spaceGroup` | `string option` |  |
| <a name="fld-crystal.hallnumber"></a>`hallNumber` | `int option` |  |
| <a name="fld-crystal.sites"></a>`sites` | `site vector` |  |

## Unit cell and lattice geometry

### <a name="val-fromcellparams"></a>`fromCellParams`

```sml
val fromCellParams : {
  a : real,
  b : real,
  c : real,
  alphaDeg : real,
  betaDeg : real,
  gammaDeg : real,
  periodic : bool * bool * bool
} -> cell
```

`fromCellParams {a, b, c, alphaDeg, betaDeg, gammaDeg, periodic}` builds a right-handed unit [`cell`](#type-cell).

Uses the standard crystallographic Cartesian alignment with `a` along `+X`, `b` in the `XY` plane
with positive `Y`, and `c` completing a right-handed basis with positive `Z`.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) with `Symmetry` if lengths are non-positive, angles are outside `(0, 180)`, or the cell is singular.

**Example** `let val c = fromCellParams {a = 5.0, b = 5.0, c = 5.0, alphaDeg = 90.0, betaDeg = 90.0, gammaDeg = 90.0, periodic = (true, true, true)} in Real.abs (cellVolume c - 125.0) < 1.0e~9 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromcellparams.a"></a>`a` | `real` |  |
| <a name="fld-fromcellparams.b"></a>`b` | `real` |  |
| <a name="fld-fromcellparams.c"></a>`c` | `real` |  |
| <a name="fld-fromcellparams.alphadeg"></a>`alphaDeg` | `real` |  |
| <a name="fld-fromcellparams.betadeg"></a>`betaDeg` | `real` |  |
| <a name="fld-fromcellparams.gammadeg"></a>`gammaDeg` | `real` |  |
| <a name="fld-fromcellparams.periodic"></a>`periodic` | `bool * bool * bool` |  |

### <a name="val-tocellparams"></a>`toCellParams`

```sml
val toCellParams : cell -> {
  a : real,
  b : real,
  c : real,
  alphaDeg : real,
  betaDeg : real,
  gammaDeg : real
}
```

`toCellParams cell` extracts cell edge lengths (Angstroms) and interaxial angles (degrees).

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) with `Symmetry` if any lattice vector has non-positive or non-finite length.

**Example** `let val c = fromCellParams {a = 4.0, b = 5.0, c = 6.0, alphaDeg = 90.0, betaDeg = 100.0, gammaDeg = 90.0, periodic = (true, true, true)} val p = toCellParams c in Real.abs (#betaDeg p - 100.0) < 1.0e~9 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tocellparams.a"></a>`a` | `real` |  |
| <a name="fld-tocellparams.b"></a>`b` | `real` |  |
| <a name="fld-tocellparams.c"></a>`c` | `real` |  |
| <a name="fld-tocellparams.alphadeg"></a>`alphaDeg` | `real` |  |
| <a name="fld-tocellparams.betadeg"></a>`betaDeg` | `real` |  |
| <a name="fld-tocellparams.gammadeg"></a>`gammaDeg` | `real` |  |

### <a name="val-cellvolume"></a>`cellVolume`

```sml
val cellVolume : cell -> real
```

`cellVolume cell` returns the positive unit-cell volume `|a . (b x c)|` in cubic Angstroms.

**Example** `let val c = fromCellParams {a = 2.0, b = 3.0, c = 4.0, alphaDeg = 90.0, betaDeg = 90.0, gammaDeg = 90.0, periodic = (true, true, true)} in Real.abs (cellVolume c - 24.0) < 1.0e~9 end`

### <a name="val-reciprocalcell"></a>`reciprocalCell`

```sml
val reciprocalCell : cell -> {
  aStar : Geom3d.vec3,
  bStar : Geom3d.vec3,
  cStar : Geom3d.vec3
}
```

`reciprocalCell cell` returns the crystallographic reciprocal lattice vectors `(1/V` convention).

Computes `aStar = (b x c) / V`, `bStar = (c x a) / V`, and `cStar = (a x b) / V` where `V = a . (b x c)`
without the `2*pi` factor, so `a_i . a*_j = delta_ij` and `|h*aStar + k*bStar + l*cStar| = 1 / d_hkl`.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) with `Symmetry` if `cell` has zero or non-finite volume.

**Example** `let val c = fromCellParams {a = 2.0, b = 4.0, c = 5.0, alphaDeg = 90.0, betaDeg = 90.0, gammaDeg = 90.0, periodic = (true, true, true)} val rc = reciprocalCell c in Real.abs (Geom3d.dot3 (#a c, #aStar rc) - 1.0) < 1.0e~12 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-reciprocalcell.astar"></a>`aStar` | `Geom3d.vec3` |  |
| <a name="fld-reciprocalcell.bstar"></a>`bStar` | `Geom3d.vec3` |  |
| <a name="fld-reciprocalcell.cstar"></a>`cStar` | `Geom3d.vec3` |  |

### <a name="val-fractocart"></a>`fracToCart`

```sml
val fracToCart : cell -> real * real * real -> Geom3d.point3
```

`fracToCart cell (u, v, w)` maps fractional coordinates `(u, v, w)` to Cartesian coordinates `u*a + v*b + w*c`.

**Example** `let val c = fromCellParams {a = 10.0, b = 10.0, c = 10.0, alphaDeg = 90.0, betaDeg = 90.0, gammaDeg = 90.0, periodic = (true, true, true)} in Real.abs (#x (fracToCart c (0.5, 0.0, 0.0)) - 5.0) < 1.0e~12 end`

### <a name="val-carttofrac"></a>`cartToFrac`

```sml
val cartToFrac : cell -> Geom3d.point3 -> real * real * real
```

`cartToFrac cell p` maps Cartesian point `p` to fractional coordinates `(u, v, w)`.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) with `Symmetry` if `cell` has zero or non-finite volume.

**Example** `let val c = fromCellParams {a = 10.0, b = 10.0, c = 10.0, alphaDeg = 90.0, betaDeg = 90.0, gammaDeg = 90.0, periodic = (true, true, true)} val (u, v, w) = cartToFrac c (Geom3d.pt3 (5.0, 2.5, 0.0)) in Real.abs (u - 0.5) < 1.0e~12 andalso Real.abs (v - 0.25) < 1.0e~12 andalso Real.abs w < 1.0e~12 end`

## Exact rational symmetry operations and 230 space groups

### <a name="val-parsesymop"></a>`parseSymOp`

```sml
val parseSymOp : string -> symop
```

`parseSymOp s` parses an International Tables affine triplet such as `"-x+1/2, y-1/2, z+1/4"`.

Uses exact [`Rational.t`](../../rational/sig/RATIONAL.md#type-t) translation vectors and integer rotation rows.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) with `Symmetry` if `s` is malformed or divides by zero.

**Example** `let val so = parseSymOp "-x+1/2, y-1/2, z+1/4" in #1 (#1 (#rot so)) = ~1 andalso Rational.toString (#1 (#trans so)) = "1/2" end`

### <a name="val-spacegroupsymops"></a>`spaceGroupSymOps`

```sml
val spaceGroupSymOps : int -> symop list
```

`spaceGroupSymOps num` expands the canonical setting of International Tables space group `num` (`1..230`).

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) with `Symmetry` if `num < 1` or `num > 230`.

**Example** `List.length (spaceGroupSymOps 225) = 192 andalso List.length (spaceGroupSymOps 152) = 6`

### <a name="val-spacegroupbysymbol"></a>`spaceGroupBySymbol`

```sml
val spaceGroupBySymbol : string -> {number : int, symbol : string, ops : symop list}
```

`spaceGroupBySymbol sym` resolves a Hermann-Mauguin or Hall symbol and returns its full symmetry group.

Supports short/full Hermann-Mauguin symbols (with optional `:choice` suffix) and Hall symbols.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) with `Symmetry` if `sym` is not a recognized space-group symbol.

**Example** `let val sg = spaceGroupBySymbol "Fm-3m" in #number sg = 225 andalso List.length (#ops sg) = 192 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-spacegroupbysymbol.number"></a>`number` | `int` |  |
| <a name="fld-spacegroupbysymbol.symbol"></a>`symbol` | `string` |  |
| <a name="fld-spacegroupbysymbol.ops"></a>`ops` | `symop list` |  |

### <a name="val-expandsymmetry"></a>`expandSymmetry`

```sml
val expandSymmetry : {limits : ChemLimits.limits, tol : real} -> crystal -> symop list -> crystal
```

`expandSymmetry {limits, tol} cryst ops` generates the full unit cell by applying `ops` to `#sites cryst`.

Wraps fractional coordinates into `[0, 1)` along periodic axes and merges same-element images within
Cartesian distance `tol`, enforcing `#maxSymOps limits` and `#maxAtoms limits`.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) with `LimitExceeded` if limits are exceeded, or `Symmetry` on invalid `tol` or cell.

**Example** `let val c = fromCellParams {a = 5.64, b = 5.64, c = 5.64, alphaDeg = 90.0, betaDeg = 90.0, gammaDeg = 90.0, periodic = (true, true, true)} val cr = {title = "NaCl", cell = c, spaceGroup = SOME "Fm-3m", hallNumber = SOME 523, sites = Vector.fromList [{atomicNum = 11, label = "Na1", frac = (0.0, 0.0, 0.0), occupancy = 1.0, charge = 1.0}, {atomicNum = 17, label = "Cl1", frac = (0.5, 0.5, 0.5), occupancy = 1.0, charge = ~1.0}]} in Vector.length (#sites (expandSymmetry {limits = ChemLimits.defaults, tol = 0.01} cr (spaceGroupSymOps 225))) = 8 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-expandsymmetry.limits"></a>`limits` | `ChemLimits.limits` |  |
| <a name="fld-expandsymmetry.tol"></a>`tol` | `real` |  |

## Crystal file formats and ChemMol conversion

### <a name="val-parsecif"></a>`parseCif`

```sml
val parseCif : string -> crystal
```

`parseCif s` parses a crystallographic CIF document using [`ChemLimits.defaults`](../sig/CHEM_LIMITS.md#val-defaults) and expands symmetry.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) on CIF syntax, missing cell/site tags, invalid symmetry, or limit errors.

**Example** `Vector.length (#sites (parseCif (toCif {title = "H", cell = fromCellParams {a = 4.0, b = 4.0, c = 4.0, alphaDeg = 90.0, betaDeg = 90.0, gammaDeg = 90.0, periodic = (true, true, true)}, spaceGroup = SOME "P1", hallNumber = SOME 1, sites = Vector.fromList [{atomicNum = 1, label = "H1", frac = (0.0, 0.0, 0.0), occupancy = 1.0, charge = 0.0}]}))) = 1`

### <a name="val-parsecifwith"></a>`parseCifWith`

```sml
val parseCifWith : ChemLimits.limits -> string -> crystal
```

`parseCifWith lim s` parses a crystallographic CIF document enforcing resource bounds `lim`.

Automatically expands asymmetric units when `_space_group_symop_operation_xyz`, `_symmetry_equiv_pos_as_xyz`,
space-group symbol, or IT number tags are present.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) on syntax, symmetry, format, or exceeded `lim`.

**Example** `Vector.length (#sites (parseCifWith ChemLimits.strict "data_p1\n_cell_length_a 3.0\n_cell_length_b 3.0\n_cell_length_c 3.0\n_cell_angle_alpha 90\n_cell_angle_beta 90\n_cell_angle_gamma 90\nloop_\n_atom_site_label\n_atom_site_type_symbol\n_atom_site_fract_x\n_atom_site_fract_y\n_atom_site_fract_z\nH1 H 0.0 0.0 0.0\n")) = 1`

### <a name="val-tocif"></a>`toCif`

```sml
val toCif : crystal -> string
```

`toCif cryst` serializes `cryst` to a CIF 1.1 string via [`ChemCif`](../str/ChemCif.md).

**Example** `String.isSubstring "_cell_length_a" (toCif {title = "empty", cell = fromCellParams {a = 5.0, b = 5.0, c = 5.0, alphaDeg = 90.0, betaDeg = 90.0, gammaDeg = 90.0, periodic = (true, true, true)}, spaceGroup = NONE, hallNumber = NONE, sites = Vector.fromList []})`

### <a name="val-parseposcar"></a>`parsePoscar`

```sml
val parsePoscar : string -> crystal
```

`parsePoscar s` parses a VASP 4 or VASP 5 POSCAR/CONTCAR coordinate file.

Supports positive or negative (target-volume) scaling factors, optional `Selective dynamics`,
and `Direct` or `Cartesian` coordinate modes.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) on malformed headers, unknown elements, or limit errors.

**Example** `Vector.length (#sites (parsePoscar (toPoscar {direct = true} {title = "Cu", cell = fromCellParams {a = 3.6, b = 3.6, c = 3.6, alphaDeg = 90.0, betaDeg = 90.0, gammaDeg = 90.0, periodic = (true, true, true)}, spaceGroup = NONE, hallNumber = NONE, sites = Vector.fromList [{atomicNum = 29, label = "Cu1", frac = (0.0, 0.0, 0.0), occupancy = 1.0, charge = 0.0}]}))) = 1`

### <a name="val-toposcar"></a>`toPoscar`

```sml
val toPoscar : {direct : bool} -> crystal -> string
```

`toPoscar {direct} cryst` formats `cryst` as a VASP 5 POSCAR string in Direct or Cartesian coordinates.

**Example** `String.isSubstring "Direct" (toPoscar {direct = true} {title = "Cu", cell = fromCellParams {a = 3.6, b = 3.6, c = 3.6, alphaDeg = 90.0, betaDeg = 90.0, gammaDeg = 90.0, periodic = (true, true, true)}, spaceGroup = NONE, hallNumber = NONE, sites = Vector.fromList [{atomicNum = 29, label = "Cu1", frac = (0.0, 0.0, 0.0), occupancy = 1.0, charge = 0.0}]})`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-toposcar.direct"></a>`direct` | `bool` |  |

### <a name="val-parseextxyz"></a>`parseExtXyz`

```sml
val parseExtXyz : string -> crystal
```

`parseExtXyz s` parses an Extended XYZ crystal record containing a `Lattice="..."` header.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) on missing/malformed `Lattice`, invalid elements, or limit errors.

**Example** `Vector.length (#sites (parseExtXyz (toExtXyz {title = "Si", cell = fromCellParams {a = 5.43, b = 5.43, c = 5.43, alphaDeg = 90.0, betaDeg = 90.0, gammaDeg = 90.0, periodic = (true, true, true)}, spaceGroup = NONE, hallNumber = NONE, sites = Vector.fromList [{atomicNum = 14, label = "Si1", frac = (0.0, 0.0, 0.0), occupancy = 1.0, charge = 0.0}]}))) = 1`

### <a name="val-toextxyz"></a>`toExtXyz`

```sml
val toExtXyz : crystal -> string
```

`toExtXyz cryst` formats `cryst` as an Extended XYZ string with `Lattice`, `Properties`, and `pbc`.

**Example** `String.isSubstring "Lattice=" (toExtXyz {title = "empty", cell = fromCellParams {a = 4.0, b = 4.0, c = 4.0, alphaDeg = 90.0, betaDeg = 90.0, gammaDeg = 90.0, periodic = (true, true, true)}, spaceGroup = NONE, hallNumber = NONE, sites = Vector.fromList []})`

### <a name="val-tochemmol"></a>`toChemMol`

```sml
val toChemMol : ChemLimits.limits -> crystal -> ChemMol.t
```

`toChemMol lim cryst` converts `cryst`'s unit cell to a 3D [`ChemMol.t`](../sig/CHEM_MOL.md#type-t) with perceived covalent bonds.

Stores `"Lattice"` and `"pbc"` molecule properties and perceives bonds via [`ChemMolFile.perceiveBonds`](../sig/CHEM_MOLFILE.md#val-perceivebonds).

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) with `LimitExceeded` if site count exceeds `#maxAtoms lim`.

**Example** `ChemMol.atomCount (toChemMol ChemLimits.defaults {title = "H2", cell = fromCellParams {a = 10.0, b = 10.0, c = 10.0, alphaDeg = 90.0, betaDeg = 90.0, gammaDeg = 90.0, periodic = (true, true, true)}, spaceGroup = NONE, hallNumber = NONE, sites = Vector.fromList [{atomicNum = 1, label = "H1", frac = (0.0, 0.0, 0.0), occupancy = 1.0, charge = 0.0}, {atomicNum = 1, label = "H2", frac = (0.074, 0.0, 0.0), occupancy = 1.0, charge = 0.0}]}) = 2`

## Materials science algorithms

### <a name="val-nigglireduce"></a>`niggliReduce`

```sml
val niggliReduce : {tol : real} -> crystal -> crystal
```

`niggliReduce {tol} cryst` computes the canonical Niggli-reduced cell and remaps fractional coordinates.

Implements the Krivy-Gruber (1976) / Grosse-Kunstleve (2004) reduction algorithm while conserving
cell volume and periodic lattice equivalence.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) with `Symmetry` on singular cells or negative/non-finite `tol`, or `Convergence` if iteration limit is reached.

**Example** `let val c = {a = Geom3d.vec3 (4.0, 0.0, 0.0), b = Geom3d.vec3 (4.0, 4.0, 0.0), c = Geom3d.vec3 (4.0, 0.0, 4.0), periodic = (true, true, true)} val cr = {title = "skew", cell = c, spaceGroup = NONE, hallNumber = NONE, sites = Vector.fromList []} val red = niggliReduce {tol = 1.0e~5} cr in Real.abs (cellVolume (#cell red) - cellVolume c) < 1.0e~9 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nigglireduce.tol"></a>`tol` | `real` |  |

### <a name="val-makesupercell"></a>`makeSupercell`

```sml
val makeSupercell : ChemLimits.limits -> (int * int * int) -> crystal -> crystal
```

`makeSupercell lim (na, nb, nc) cryst` replicates `cryst` by `(na, nb, nc)` along `(a, b, c)`.

Validates `na > 0`, `nb > 0`, `nc > 0`, and [`IntInf`](../../basis/str/IntInf.md) product `na * nb * nc * natoms <= #maxAtoms lim`
before allocating the supercell site vector.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) with `Symmetry` if multipliers are non-positive, or `LimitExceeded` if atom count exceeds `#maxAtoms lim`.

**Example** `let val c = fromCellParams {a = 3.0, b = 3.0, c = 3.0, alphaDeg = 90.0, betaDeg = 90.0, gammaDeg = 90.0, periodic = (true, true, true)} val cr = {title = "sc", cell = c, spaceGroup = NONE, hallNumber = NONE, sites = Vector.fromList [{atomicNum = 29, label = "Cu1", frac = (0.0, 0.0, 0.0), occupancy = 1.0, charge = 0.0}]} in Vector.length (#sites (makeSupercell ChemLimits.defaults (2, 2, 2) cr)) = 8 end`

### <a name="val-cutslab"></a>`cutSlab`

```sml
val cutSlab : {miller : int * int * int, layers : int, vacuum : real} -> crystal -> crystal
```

`cutSlab {miller, layers, vacuum} cryst` cleaves a periodic surface slab along Miller plane `(h, k, l)`.

Aligns the `(h, k, l)` surface normal with `+Z`, replicates `layers` along the out-of-plane lattice
vector, adds `vacuum` Angstroms along `+Z`, and sets `periodic = (true, true, false)`.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) with `Symmetry` if `miller = (0, 0, 0)`, `layers < 1`, `vacuum < 0.0`, or cell is singular.

**Example** `let val c = fromCellParams {a = 4.0, b = 4.0, c = 4.0, alphaDeg = 90.0, betaDeg = 90.0, gammaDeg = 90.0, periodic = (true, true, true)} val cr = {title = "sl", cell = c, spaceGroup = NONE, hallNumber = NONE, sites = Vector.fromList [{atomicNum = 29, label = "Cu1", frac = (0.0, 0.0, 0.0), occupancy = 1.0, charge = 0.0}]} val sl = cutSlab {miller = (1, 0, 0), layers = 3, vacuum = 10.0} cr in #periodic (#cell sl) = (true, true, false) andalso Vector.length (#sites sl) = 3 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cutslab.miller"></a>`miller` | `int * int * int` |  |
| <a name="fld-cutslab.layers"></a>`layers` | `int` |  |
| <a name="fld-cutslab.vacuum"></a>`vacuum` | `real` |  |

### <a name="val-neighborlist"></a>`neighborList`

```sml
val neighborList : real -> crystal -> {i : int, j : int, shift : int * int * int, dist : real} list
```

`neighborList cutoff cryst` returns periodic minimum-image half-pairs within Euclidean distance `cutoff`.

Delegates directly to [`Geom3dSpatial.buildPeriodicGrid`](../../geom3d/sig/GEOM3D_SPATIAL.md#val-buildperiodicgrid) and [`Geom3dSpatial.queryPeriodicPairs`](../../geom3d/sig/GEOM3D_SPATIAL.md#val-queryperiodicpairs).

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) with `Symmetry` if `cutoff < 0.0`, non-finite, or [`cell`](#type-cell) is singular.

**Example** `let val c = fromCellParams {a = 5.0, b = 5.0, c = 5.0, alphaDeg = 90.0, betaDeg = 90.0, gammaDeg = 90.0, periodic = (true, true, true)} val cr = {title = "nl", cell = c, spaceGroup = NONE, hallNumber = NONE, sites = Vector.fromList [{atomicNum = 1, label = "H1", frac = (0.0, 0.0, 0.0), occupancy = 1.0, charge = 0.0}]} in List.length (neighborList 5.1 cr) = 3 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-neighborlist.i"></a>`i` | `int` |  |
| <a name="fld-neighborlist.j"></a>`j` | `int` |  |
| <a name="fld-neighborlist.shift"></a>`shift` | `int * int * int` |  |
| <a name="fld-neighborlist.dist"></a>`dist` | `real` |  |

### <a name="val-rdf"></a>`rdf`

```sml
val rdf : {rMax : real, bins : int} -> crystal -> {r : real vector, g : real vector}
```

`rdf {rMax, bins} cryst` computes the normalized periodic radial distribution function `g(r)`.

Returns bin center radii `r` in `(0, rMax)` and dimensionless pair correlation values `g` normalized
to the unit-cell number density `N / V`.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) with `Symmetry` if `rMax <= 0.0`, `bins <= 0`, or [`cell`](#type-cell) is singular.

**Example** `let val c = fromCellParams {a = 4.0, b = 4.0, c = 4.0, alphaDeg = 90.0, betaDeg = 90.0, gammaDeg = 90.0, periodic = (true, true, true)} val cr = {title = "rdf", cell = c, spaceGroup = NONE, hallNumber = NONE, sites = Vector.fromList [{atomicNum = 1, label = "H1", frac = (0.0, 0.0, 0.0), occupancy = 1.0, charge = 0.0}]} val res = rdf {rMax = 5.0, bins = 50} cr in Vector.length (#r res) = 50 andalso Vector.length (#g res) = 50 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rdf.rmax"></a>`rMax` | `real` |  |
| <a name="fld-rdf.bins"></a>`bins` | `int` |  |

### <a name="val-powderxrd"></a>`powderXrd`

```sml
val powderXrd : {
  wavelength : real,
  twoThetaMin : real,
  twoThetaMax : real,
  step : real,
  fwhm : real
} -> crystal -> {
  twoTheta : real vector,
  intensity : real vector,
  reflections : {h : int, k : int, l : int, twoTheta : real, intensity : real} list
}
```

`powderXrd {wavelength, twoThetaMin, twoThetaMax, step, fwhm} cryst` simulates a powder X-ray diffraction pattern.

Computes structure factors using 5-Gaussian Waasmaier-Kirfel / Cromer-Mann atomic scattering factors `f_j(s)`,
unpolarized Lorentz-polarization weighting `(1 + cos^2(2*theta)) / (sin^2(theta) * cos(theta))`,
and Gaussian peak broadening with width `fwhm` (degrees), normalizing max intensity to `100.0`.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) with `Symmetry` on invalid angles, non-positive parameters, or singular cell.

**Example** `let val c = fromCellParams {a = 5.6402, b = 5.6402, c = 5.6402, alphaDeg = 90.0, betaDeg = 90.0, gammaDeg = 90.0, periodic = (true, true, true)} val cr = expandSymmetry {limits = ChemLimits.defaults, tol = 0.01} {title = "NaCl", cell = c, spaceGroup = SOME "Fm-3m", hallNumber = SOME 523, sites = Vector.fromList [{atomicNum = 11, label = "Na1", frac = (0.0, 0.0, 0.0), occupancy = 1.0, charge = 1.0}, {atomicNum = 17, label = "Cl1", frac = (0.5, 0.5, 0.5), occupancy = 1.0, charge = ~1.0}]} (spaceGroupSymOps 225) val xrd = powderXrd {wavelength = 1.54056, twoThetaMin = 10.0, twoThetaMax = 80.0, step = 0.05, fwhm = 0.25} cr in not (List.null (#reflections xrd)) end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-powderxrd.wavelength"></a>`wavelength` | `real` |  |
| <a name="fld-powderxrd.twothetamin"></a>`twoThetaMin` | `real` |  |
| <a name="fld-powderxrd.twothetamax"></a>`twoThetaMax` | `real` |  |
| <a name="fld-powderxrd.step"></a>`step` | `real` |  |
| <a name="fld-powderxrd.fwhm"></a>`fwhm` | `real` |  |

## See also

[`CHEM_CIF`](../sig/CHEM_CIF.md), [`CHEM_MOL`](../sig/CHEM_MOL.md), [`CHEM_ELEMENT`](../sig/CHEM_ELEMENT.md), [`CHEM_LIMITS`](../sig/CHEM_LIMITS.md), [`CHEM_ERROR`](../sig/CHEM_ERROR.md), `Geom3dSpatial`, `Rational`

---

<sub>Generated by runedoc from lib/chem/chem\_crystal\_sig.sml; do not edit.</sub>
