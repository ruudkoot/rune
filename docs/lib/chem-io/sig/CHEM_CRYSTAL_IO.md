# signature CHEM_CRYSTAL_IO

[Chemistry File I/O, Line Notations, and REPL Printers](../README.md) &rsaquo; Science and engineering &rsaquo; **CHEM_CRYSTAL_IO**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 7 of 7 entries documented |
| Tests | not listed |
| Source | [lib/chem/io/chem\_crystal\_io\_sig.sml](../../../../lib/chem/io/chem_crystal_io_sig.sml) |

## Synopsis

```sml
signature CHEM_CRYSTAL_IO
structure ChemCrystalIo :> CHEM_CRYSTAL_IO
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ChemCrystalIo`](../str/ChemCrystalIo.md) | Periodic crystal file I/O codecs: CIF, VASP POSCAR/CONTCAR, and Extended XYZ. | [lib/chem/io/chem\_crystal\_io.sml](../../../../lib/chem/io/chem_crystal_io.sml) |

Periodic crystal structure file I/O codecs: CIF (with symmetry expansion),
VASP POSCAR/CONTCAR, and Extended XYZ.

## Interface

<pre>
signature CHEM_CRYSTAL_IO =
sig
  val <a href="#val-parsecif">parseCif</a> : string -&gt; ChemCrystal.crystal
  val <a href="#val-parsecifwith">parseCifWith</a> : ChemLimits.limits -&gt; string -&gt; ChemCrystal.crystal
  val <a href="#val-tocif">toCif</a> : ChemCrystal.crystal -&gt; string
  val <a href="#val-parseposcar">parsePoscar</a> : string -&gt; ChemCrystal.crystal
  val <a href="#val-toposcar">toPoscar</a> : {<a href="#fld-toposcar.direct">direct</a> : bool} -&gt; ChemCrystal.crystal -&gt; string
  val <a href="#val-parseextxyz">parseExtXyz</a> : string -&gt; ChemCrystal.crystal
  val <a href="#val-toextxyz">toExtXyz</a> : ChemCrystal.crystal -&gt; string
end
</pre>

### <a name="val-parsecif"></a>`parseCif`

```sml
val parseCif : string -> ChemCrystal.crystal
```

`parseCif s` parses a crystallographic CIF document using [`ChemLimits.defaults`](../../chem/sig/CHEM_LIMITS.md#val-defaults) and expands symmetry.

**Raises** [`ChemError.Error`](../../chem/sig/CHEM_ERROR.md#exn-error) on CIF syntax, missing cell/site tags, invalid symmetry, or limit errors.

**Example** `Vector.length (#sites (parseCif (toCif {title = "H", cell = ChemCrystal.fromCellParams {a = 4.0, b = 4.0, c = 4.0, alphaDeg = 90.0, betaDeg = 90.0, gammaDeg = 90.0, periodic = (true, true, true)}, spaceGroup = SOME "P1", hallNumber = SOME 1, sites = Vector.fromList [{atomicNum = 1, label = "H1", frac = (0.0, 0.0, 0.0), occupancy = 1.0, charge = 0.0}]}))) = 1`

### <a name="val-parsecifwith"></a>`parseCifWith`

```sml
val parseCifWith : ChemLimits.limits -> string -> ChemCrystal.crystal
```

`parseCifWith lim s` parses a crystallographic CIF document enforcing resource bounds `lim`.

Automatically expands asymmetric units when `_space_group_symop_operation_xyz`, `_symmetry_equiv_pos_as_xyz`,
space-group symbol, or IT number tags are present.

**Raises** [`ChemError.Error`](../../chem/sig/CHEM_ERROR.md#exn-error) on syntax, symmetry, format, or exceeded `lim`.

**Example** `Vector.length (#sites (parseCifWith ChemLimits.strict "data_p1\n_cell_length_a 3.0\n_cell_length_b 3.0\n_cell_length_c 3.0\n_cell_angle_alpha 90\n_cell_angle_beta 90\n_cell_angle_gamma 90\nloop_\n_atom_site_label\n_atom_site_type_symbol\n_atom_site_fract_x\n_atom_site_fract_y\n_atom_site_fract_z\nH1 H 0.0 0.0 0.0\n")) = 1`

### <a name="val-tocif"></a>`toCif`

```sml
val toCif : ChemCrystal.crystal -> string
```

`toCif cryst` serializes `cryst` to a CIF 1.1 string via [`ChemCif`](../str/ChemCif.md).

**Example** `String.isSubstring "_cell_length_a" (toCif {title = "empty", cell = ChemCrystal.fromCellParams {a = 5.0, b = 5.0, c = 5.0, alphaDeg = 90.0, betaDeg = 90.0, gammaDeg = 90.0, periodic = (true, true, true)}, spaceGroup = NONE, hallNumber = NONE, sites = Vector.fromList []})`

### <a name="val-parseposcar"></a>`parsePoscar`

```sml
val parsePoscar : string -> ChemCrystal.crystal
```

`parsePoscar s` parses a VASP 4 or VASP 5 POSCAR/CONTCAR coordinate file.

Supports positive or negative (target-volume) scaling factors, optional `Selective dynamics`,
and `Direct` or `Cartesian` coordinate modes.

**Raises** [`ChemError.Error`](../../chem/sig/CHEM_ERROR.md#exn-error) on malformed headers, unknown elements, or limit errors.

**Example** `Vector.length (#sites (parsePoscar (toPoscar {direct = true} {title = "Cu", cell = ChemCrystal.fromCellParams {a = 3.6, b = 3.6, c = 3.6, alphaDeg = 90.0, betaDeg = 90.0, gammaDeg = 90.0, periodic = (true, true, true)}, spaceGroup = NONE, hallNumber = NONE, sites = Vector.fromList [{atomicNum = 29, label = "Cu1", frac = (0.0, 0.0, 0.0), occupancy = 1.0, charge = 0.0}]}))) = 1`

### <a name="val-toposcar"></a>`toPoscar`

```sml
val toPoscar : {direct : bool} -> ChemCrystal.crystal -> string
```

`toPoscar {direct} cryst` formats `cryst` as a VASP 5 POSCAR string in Direct or Cartesian coordinates.

**Example** `String.isSubstring "Direct" (toPoscar {direct = true} {title = "Cu", cell = ChemCrystal.fromCellParams {a = 3.6, b = 3.6, c = 3.6, alphaDeg = 90.0, betaDeg = 90.0, gammaDeg = 90.0, periodic = (true, true, true)}, spaceGroup = NONE, hallNumber = NONE, sites = Vector.fromList [{atomicNum = 29, label = "Cu1", frac = (0.0, 0.0, 0.0), occupancy = 1.0, charge = 0.0}]})`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-toposcar.direct"></a>`direct` | `bool` |  |

### <a name="val-parseextxyz"></a>`parseExtXyz`

```sml
val parseExtXyz : string -> ChemCrystal.crystal
```

`parseExtXyz s` parses an Extended XYZ crystal record containing a `Lattice="..."` header.

**Raises** [`ChemError.Error`](../../chem/sig/CHEM_ERROR.md#exn-error) on missing/malformed `Lattice`, invalid elements, or limit errors.

**Example** `Vector.length (#sites (parseExtXyz (toExtXyz {title = "Si", cell = ChemCrystal.fromCellParams {a = 5.43, b = 5.43, c = 5.43, alphaDeg = 90.0, betaDeg = 90.0, gammaDeg = 90.0, periodic = (true, true, true)}, spaceGroup = NONE, hallNumber = NONE, sites = Vector.fromList [{atomicNum = 14, label = "Si1", frac = (0.0, 0.0, 0.0), occupancy = 1.0, charge = 0.0}]}))) = 1`

### <a name="val-toextxyz"></a>`toExtXyz`

```sml
val toExtXyz : ChemCrystal.crystal -> string
```

`toExtXyz cryst` formats `cryst` as an Extended XYZ string with `Lattice`, `Properties`, and `pbc`.

**Example** `String.isSubstring "Lattice=" (toExtXyz {title = "empty", cell = ChemCrystal.fromCellParams {a = 4.0, b = 4.0, c = 4.0, alphaDeg = 90.0, betaDeg = 90.0, gammaDeg = 90.0, periodic = (true, true, true)}, spaceGroup = NONE, hallNumber = NONE, sites = Vector.fromList []})`

## See also

`CHEM_CRYSTAL`, [`CHEM_CIF`](../sig/CHEM_CIF.md), `CHEM_LIMITS`, `CHEM_ERROR`

---

<sub>Generated by runedoc from lib/chem/io/chem\_crystal\_io\_sig.sml; do not edit.</sub>
