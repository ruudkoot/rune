(* Periodic crystal structure file I/O codecs: CIF (with symmetry expansion),
   VASP POSCAR/CONTCAR, and Extended XYZ.

   Area: Science and engineering

   See also: `CHEM_CRYSTAL`, `CHEM_CIF`, `CHEM_LIMITS`, `CHEM_ERROR` *)
signature CHEM_CRYSTAL_IO =
sig
  (* `parseCif s` parses a crystallographic CIF document using `ChemLimits.defaults` and expands symmetry.

     Raises: `ChemError.Error` on CIF syntax, missing cell/site tags, invalid symmetry, or limit errors.

     Example: `Vector.length (#sites (parseCif (toCif {title = "H", cell = ChemCrystal.fromCellParams {a = 4.0, b = 4.0, c = 4.0, alphaDeg = 90.0, betaDeg = 90.0, gammaDeg = 90.0, periodic = (true, true, true)}, spaceGroup = SOME "P1", hallNumber = SOME 1, sites = Vector.fromList [{atomicNum = 1, label = "H1", frac = (0.0, 0.0, 0.0), occupancy = 1.0, charge = 0.0}]}))) = 1` *)
  val parseCif : string -> ChemCrystal.crystal

  (* `parseCifWith lim s` parses a crystallographic CIF document enforcing resource bounds `lim`.

     Automatically expands asymmetric units when `_space_group_symop_operation_xyz`, `_symmetry_equiv_pos_as_xyz`,
     space-group symbol, or IT number tags are present.

     Raises: `ChemError.Error` on syntax, symmetry, format, or exceeded `lim`.

     Example: `Vector.length (#sites (parseCifWith ChemLimits.strict "data_p1\n_cell_length_a 3.0\n_cell_length_b 3.0\n_cell_length_c 3.0\n_cell_angle_alpha 90\n_cell_angle_beta 90\n_cell_angle_gamma 90\nloop_\n_atom_site_label\n_atom_site_type_symbol\n_atom_site_fract_x\n_atom_site_fract_y\n_atom_site_fract_z\nH1 H 0.0 0.0 0.0\n")) = 1` *)
  val parseCifWith : ChemLimits.limits -> string -> ChemCrystal.crystal

  (* `toCif cryst` serializes `cryst` to a CIF 1.1 string via `ChemCif`.

     Example: `String.isSubstring "_cell_length_a" (toCif {title = "empty", cell = ChemCrystal.fromCellParams {a = 5.0, b = 5.0, c = 5.0, alphaDeg = 90.0, betaDeg = 90.0, gammaDeg = 90.0, periodic = (true, true, true)}, spaceGroup = NONE, hallNumber = NONE, sites = Vector.fromList []})` *)
  val toCif : ChemCrystal.crystal -> string

  (* `parsePoscar s` parses a VASP 4 or VASP 5 POSCAR/CONTCAR coordinate file.

     Supports positive or negative (target-volume) scaling factors, optional `Selective dynamics`,
     and `Direct` or `Cartesian` coordinate modes.

     Raises: `ChemError.Error` on malformed headers, unknown elements, or limit errors.

     Example: `Vector.length (#sites (parsePoscar (toPoscar {direct = true} {title = "Cu", cell = ChemCrystal.fromCellParams {a = 3.6, b = 3.6, c = 3.6, alphaDeg = 90.0, betaDeg = 90.0, gammaDeg = 90.0, periodic = (true, true, true)}, spaceGroup = NONE, hallNumber = NONE, sites = Vector.fromList [{atomicNum = 29, label = "Cu1", frac = (0.0, 0.0, 0.0), occupancy = 1.0, charge = 0.0}]}))) = 1` *)
  val parsePoscar : string -> ChemCrystal.crystal

  (* `toPoscar {direct} cryst` formats `cryst` as a VASP 5 POSCAR string in Direct or Cartesian coordinates.

     Example: `String.isSubstring "Direct" (toPoscar {direct = true} {title = "Cu", cell = ChemCrystal.fromCellParams {a = 3.6, b = 3.6, c = 3.6, alphaDeg = 90.0, betaDeg = 90.0, gammaDeg = 90.0, periodic = (true, true, true)}, spaceGroup = NONE, hallNumber = NONE, sites = Vector.fromList [{atomicNum = 29, label = "Cu1", frac = (0.0, 0.0, 0.0), occupancy = 1.0, charge = 0.0}]})` *)
  val toPoscar : {direct : bool} -> ChemCrystal.crystal -> string

  (* `parseExtXyz s` parses an Extended XYZ crystal record containing a `Lattice="..."` header.

     Raises: `ChemError.Error` on missing/malformed `Lattice`, invalid elements, or limit errors.

     Example: `Vector.length (#sites (parseExtXyz (toExtXyz {title = "Si", cell = ChemCrystal.fromCellParams {a = 5.43, b = 5.43, c = 5.43, alphaDeg = 90.0, betaDeg = 90.0, gammaDeg = 90.0, periodic = (true, true, true)}, spaceGroup = NONE, hallNumber = NONE, sites = Vector.fromList [{atomicNum = 14, label = "Si1", frac = (0.0, 0.0, 0.0), occupancy = 1.0, charge = 0.0}]}))) = 1` *)
  val parseExtXyz : string -> ChemCrystal.crystal

  (* `toExtXyz cryst` formats `cryst` as an Extended XYZ string with `Lattice`, `Properties`, and `pbc`.

     Example: `String.isSubstring "Lattice=" (toExtXyz {title = "empty", cell = ChemCrystal.fromCellParams {a = 4.0, b = 4.0, c = 4.0, alphaDeg = 90.0, betaDeg = 90.0, gammaDeg = 90.0, periodic = (true, true, true)}, spaceGroup = NONE, hallNumber = NONE, sites = Vector.fromList []})` *)
  val toExtXyz : ChemCrystal.crystal -> string
end
