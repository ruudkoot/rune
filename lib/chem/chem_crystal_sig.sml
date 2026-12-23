(* Periodic crystal structures, exact rational symmetry operations, full 230
   space groups, CIF/POSCAR/extXYZ codecs, Niggli reduction, supercells,
   surface slabs, PBC neighbor lists, RDF, and powder XRD.

   Area: Science and engineering

   See also: `CHEM_CIF`, `CHEM_MOL`, `CHEM_ELEMENT`, `CHEM_LIMITS`, `CHEM_ERROR`, `Geom3dSpatial`, `Rational` *)
signature CHEM_CRYSTAL =
sig
  (* ---- Types ---- *)

  (* Periodic unit cell spanned by lattice vectors `a`, `b`, `c` (Angstroms) and per-axis periodicity flags. *)
  type cell = {
    a : Geom3d.vec3,
    b : Geom3d.vec3,
    c : Geom3d.vec3,
    periodic : bool * bool * bool
  }

  (* Crystallographic atomic site in fractional coordinates `(u, v, w)` with occupancy and formal charge. *)
  type site = {
    atomicNum : int,
    label : string,
    frac : real * real * real,
    occupancy : real,
    charge : real
  }

  (* Exact crystallographic affine symmetry operation `(R, t)` mapping `r' = R * r + t`. *)
  type symop = {
    rot : (int * int * int) * (int * int * int) * (int * int * int),
    trans : Rational.t * Rational.t * Rational.t
  }

  (* Periodic crystal structure with title, unit cell, optional space-group metadata, and sites. *)
  type crystal = {
    title : string,
    cell : cell,
    spaceGroup : string option,
    hallNumber : int option,
    sites : site vector
  }

  (* ---- Unit cell and lattice geometry ---- *)

  (* `fromCellParams {a, b, c, alphaDeg, betaDeg, gammaDeg, periodic}` builds a right-handed unit `cell`.

     Uses the standard crystallographic Cartesian alignment with `a` along `+X`, `b` in the `XY` plane
     with positive `Y`, and `c` completing a right-handed basis with positive `Z`.

     Raises: `ChemError.Error` with `Symmetry` if lengths are non-positive, angles are outside `(0, 180)`, or the cell is singular.

     Example: `let val c = fromCellParams {a = 5.0, b = 5.0, c = 5.0, alphaDeg = 90.0, betaDeg = 90.0, gammaDeg = 90.0, periodic = (true, true, true)} in Real.abs (cellVolume c - 125.0) < 1.0e~9 end` *)
  val fromCellParams : {
    a : real,
    b : real,
    c : real,
    alphaDeg : real,
    betaDeg : real,
    gammaDeg : real,
    periodic : bool * bool * bool
  } -> cell

  (* `toCellParams cell` extracts cell edge lengths (Angstroms) and interaxial angles (degrees).

     Raises: `ChemError.Error` with `Symmetry` if any lattice vector has non-positive or non-finite length.

     Example: `let val c = fromCellParams {a = 4.0, b = 5.0, c = 6.0, alphaDeg = 90.0, betaDeg = 100.0, gammaDeg = 90.0, periodic = (true, true, true)} val p = toCellParams c in Real.abs (#betaDeg p - 100.0) < 1.0e~9 end` *)
  val toCellParams : cell -> {
    a : real,
    b : real,
    c : real,
    alphaDeg : real,
    betaDeg : real,
    gammaDeg : real
  }

  (* `cellVolume cell` returns the positive unit-cell volume `|a . (b x c)|` in cubic Angstroms.

     Example: `let val c = fromCellParams {a = 2.0, b = 3.0, c = 4.0, alphaDeg = 90.0, betaDeg = 90.0, gammaDeg = 90.0, periodic = (true, true, true)} in Real.abs (cellVolume c - 24.0) < 1.0e~9 end` *)
  val cellVolume : cell -> real

  (* `reciprocalCell cell` returns the crystallographic reciprocal lattice vectors `(1/V` convention).

     Computes `aStar = (b x c) / V`, `bStar = (c x a) / V`, and `cStar = (a x b) / V` where `V = a . (b x c)`
     without the `2*pi` factor, so `a_i . a*_j = delta_ij` and `|h*aStar + k*bStar + l*cStar| = 1 / d_hkl`.

     Raises: `ChemError.Error` with `Symmetry` if `cell` has zero or non-finite volume.

     Example: `let val c = fromCellParams {a = 2.0, b = 4.0, c = 5.0, alphaDeg = 90.0, betaDeg = 90.0, gammaDeg = 90.0, periodic = (true, true, true)} val rc = reciprocalCell c in Real.abs (Geom3d.dot3 (#a c, #aStar rc) - 1.0) < 1.0e~12 end` *)
  val reciprocalCell : cell -> {
    aStar : Geom3d.vec3,
    bStar : Geom3d.vec3,
    cStar : Geom3d.vec3
  }

  (* `fracToCart cell (u, v, w)` maps fractional coordinates `(u, v, w)` to Cartesian coordinates `u*a + v*b + w*c`.

     Example: `let val c = fromCellParams {a = 10.0, b = 10.0, c = 10.0, alphaDeg = 90.0, betaDeg = 90.0, gammaDeg = 90.0, periodic = (true, true, true)} in Real.abs (#x (fracToCart c (0.5, 0.0, 0.0)) - 5.0) < 1.0e~12 end` *)
  val fracToCart : cell -> real * real * real -> Geom3d.point3

  (* `cartToFrac cell p` maps Cartesian point `p` to fractional coordinates `(u, v, w)`.

     Raises: `ChemError.Error` with `Symmetry` if `cell` has zero or non-finite volume.

     Example: `let val c = fromCellParams {a = 10.0, b = 10.0, c = 10.0, alphaDeg = 90.0, betaDeg = 90.0, gammaDeg = 90.0, periodic = (true, true, true)} val (u, v, w) = cartToFrac c (Geom3d.pt3 (5.0, 2.5, 0.0)) in Real.abs (u - 0.5) < 1.0e~12 andalso Real.abs (v - 0.25) < 1.0e~12 andalso Real.abs w < 1.0e~12 end` *)
  val cartToFrac : cell -> Geom3d.point3 -> real * real * real

  (* ---- Exact rational symmetry operations and 230 space groups ---- *)

  (* `parseSymOp s` parses an International Tables affine triplet such as `"-x+1/2, y-1/2, z+1/4"`.

     Uses exact `Rational.t` translation vectors and integer rotation rows.

     Raises: `ChemError.Error` with `Symmetry` if `s` is malformed or divides by zero.

     Example: `let val so = parseSymOp "-x+1/2, y-1/2, z+1/4" in #1 (#1 (#rot so)) = ~1 andalso Rational.toString (#1 (#trans so)) = "1/2" end` *)
  val parseSymOp : string -> symop

  (* `spaceGroupSymOps num` expands the canonical setting of International Tables space group `num` (`1..230`).

     Raises: `ChemError.Error` with `Symmetry` if `num < 1` or `num > 230`.

     Example: `List.length (spaceGroupSymOps 225) = 192 andalso List.length (spaceGroupSymOps 152) = 6` *)
  val spaceGroupSymOps : int -> symop list

  (* `spaceGroupBySymbol sym` resolves a Hermann-Mauguin or Hall symbol and returns its full symmetry group.

     Supports short/full Hermann-Mauguin symbols (with optional `:choice` suffix) and Hall symbols.

     Raises: `ChemError.Error` with `Symmetry` if `sym` is not a recognized space-group symbol.

     Example: `let val sg = spaceGroupBySymbol "Fm-3m" in #number sg = 225 andalso List.length (#ops sg) = 192 end` *)
  val spaceGroupBySymbol : string -> {number : int, symbol : string, ops : symop list}

  (* `expandSymmetry {limits, tol} cryst ops` generates the full unit cell by applying `ops` to `#sites cryst`.

     Wraps fractional coordinates into `[0, 1)` along periodic axes and merges same-element images within
     Cartesian distance `tol`, enforcing `#maxSymOps limits` and `#maxAtoms limits`.

     Raises: `ChemError.Error` with `LimitExceeded` if limits are exceeded, or `Symmetry` on invalid `tol` or cell.

     Example: `let val c = fromCellParams {a = 5.64, b = 5.64, c = 5.64, alphaDeg = 90.0, betaDeg = 90.0, gammaDeg = 90.0, periodic = (true, true, true)} val cr = {title = "NaCl", cell = c, spaceGroup = SOME "Fm-3m", hallNumber = SOME 523, sites = Vector.fromList [{atomicNum = 11, label = "Na1", frac = (0.0, 0.0, 0.0), occupancy = 1.0, charge = 1.0}, {atomicNum = 17, label = "Cl1", frac = (0.5, 0.5, 0.5), occupancy = 1.0, charge = ~1.0}]} in Vector.length (#sites (expandSymmetry {limits = ChemLimits.defaults, tol = 0.01} cr (spaceGroupSymOps 225))) = 8 end` *)
  val expandSymmetry : {limits : ChemLimits.limits, tol : real} -> crystal -> symop list -> crystal

  (* ---- Crystal file formats and ChemMol conversion ---- *)

  (* `parseCif s` parses a crystallographic CIF document using `ChemLimits.defaults` and expands symmetry.

     Raises: `ChemError.Error` on CIF syntax, missing cell/site tags, invalid symmetry, or limit errors.

     Example: `Vector.length (#sites (parseCif (toCif {title = "H", cell = fromCellParams {a = 4.0, b = 4.0, c = 4.0, alphaDeg = 90.0, betaDeg = 90.0, gammaDeg = 90.0, periodic = (true, true, true)}, spaceGroup = SOME "P1", hallNumber = SOME 1, sites = Vector.fromList [{atomicNum = 1, label = "H1", frac = (0.0, 0.0, 0.0), occupancy = 1.0, charge = 0.0}]}))) = 1` *)
  val parseCif : string -> crystal

  (* `parseCifWith lim s` parses a crystallographic CIF document enforcing resource bounds `lim`.

     Automatically expands asymmetric units when `_space_group_symop_operation_xyz`, `_symmetry_equiv_pos_as_xyz`,
     space-group symbol, or IT number tags are present.

     Raises: `ChemError.Error` on syntax, symmetry, format, or exceeded `lim`.

     Example: `Vector.length (#sites (parseCifWith ChemLimits.strict "data_p1\n_cell_length_a 3.0\n_cell_length_b 3.0\n_cell_length_c 3.0\n_cell_angle_alpha 90\n_cell_angle_beta 90\n_cell_angle_gamma 90\nloop_\n_atom_site_label\n_atom_site_type_symbol\n_atom_site_fract_x\n_atom_site_fract_y\n_atom_site_fract_z\nH1 H 0.0 0.0 0.0\n")) = 1` *)
  val parseCifWith : ChemLimits.limits -> string -> crystal

  (* `toCif cryst` serializes `cryst` to a CIF 1.1 string via `ChemCif`.

     Example: `String.isSubstring "_cell_length_a" (toCif {title = "empty", cell = fromCellParams {a = 5.0, b = 5.0, c = 5.0, alphaDeg = 90.0, betaDeg = 90.0, gammaDeg = 90.0, periodic = (true, true, true)}, spaceGroup = NONE, hallNumber = NONE, sites = Vector.fromList []})` *)
  val toCif : crystal -> string

  (* `parsePoscar s` parses a VASP 4 or VASP 5 POSCAR/CONTCAR coordinate file.

     Supports positive or negative (target-volume) scaling factors, optional `Selective dynamics`,
     and `Direct` or `Cartesian` coordinate modes.

     Raises: `ChemError.Error` on malformed headers, unknown elements, or limit errors.

     Example: `Vector.length (#sites (parsePoscar (toPoscar {direct = true} {title = "Cu", cell = fromCellParams {a = 3.6, b = 3.6, c = 3.6, alphaDeg = 90.0, betaDeg = 90.0, gammaDeg = 90.0, periodic = (true, true, true)}, spaceGroup = NONE, hallNumber = NONE, sites = Vector.fromList [{atomicNum = 29, label = "Cu1", frac = (0.0, 0.0, 0.0), occupancy = 1.0, charge = 0.0}]}))) = 1` *)
  val parsePoscar : string -> crystal

  (* `toPoscar {direct} cryst` formats `cryst` as a VASP 5 POSCAR string in Direct or Cartesian coordinates.

     Example: `String.isSubstring "Direct" (toPoscar {direct = true} {title = "Cu", cell = fromCellParams {a = 3.6, b = 3.6, c = 3.6, alphaDeg = 90.0, betaDeg = 90.0, gammaDeg = 90.0, periodic = (true, true, true)}, spaceGroup = NONE, hallNumber = NONE, sites = Vector.fromList [{atomicNum = 29, label = "Cu1", frac = (0.0, 0.0, 0.0), occupancy = 1.0, charge = 0.0}]})` *)
  val toPoscar : {direct : bool} -> crystal -> string

  (* `parseExtXyz s` parses an Extended XYZ crystal record containing a `Lattice="..."` header.

     Raises: `ChemError.Error` on missing/malformed `Lattice`, invalid elements, or limit errors.

     Example: `Vector.length (#sites (parseExtXyz (toExtXyz {title = "Si", cell = fromCellParams {a = 5.43, b = 5.43, c = 5.43, alphaDeg = 90.0, betaDeg = 90.0, gammaDeg = 90.0, periodic = (true, true, true)}, spaceGroup = NONE, hallNumber = NONE, sites = Vector.fromList [{atomicNum = 14, label = "Si1", frac = (0.0, 0.0, 0.0), occupancy = 1.0, charge = 0.0}]}))) = 1` *)
  val parseExtXyz : string -> crystal

  (* `toExtXyz cryst` formats `cryst` as an Extended XYZ string with `Lattice`, `Properties`, and `pbc`.

     Example: `String.isSubstring "Lattice=" (toExtXyz {title = "empty", cell = fromCellParams {a = 4.0, b = 4.0, c = 4.0, alphaDeg = 90.0, betaDeg = 90.0, gammaDeg = 90.0, periodic = (true, true, true)}, spaceGroup = NONE, hallNumber = NONE, sites = Vector.fromList []})` *)
  val toExtXyz : crystal -> string

  (* `toChemMol lim cryst` converts `cryst`'s unit cell to a 3D `ChemMol.t` with perceived covalent bonds.

     Stores `"Lattice"` and `"pbc"` molecule properties and perceives bonds via `ChemMolFile.perceiveBonds`.

     Raises: `ChemError.Error` with `LimitExceeded` if site count exceeds `#maxAtoms lim`.

     Example: `ChemMol.atomCount (toChemMol ChemLimits.defaults {title = "H2", cell = fromCellParams {a = 10.0, b = 10.0, c = 10.0, alphaDeg = 90.0, betaDeg = 90.0, gammaDeg = 90.0, periodic = (true, true, true)}, spaceGroup = NONE, hallNumber = NONE, sites = Vector.fromList [{atomicNum = 1, label = "H1", frac = (0.0, 0.0, 0.0), occupancy = 1.0, charge = 0.0}, {atomicNum = 1, label = "H2", frac = (0.074, 0.0, 0.0), occupancy = 1.0, charge = 0.0}]}) = 2` *)
  val toChemMol : ChemLimits.limits -> crystal -> ChemMol.t

  (* ---- Materials science algorithms ---- *)

  (* `niggliReduce {tol} cryst` computes the canonical Niggli-reduced cell and remaps fractional coordinates.

     Implements the Krivy-Gruber (1976) / Grosse-Kunstleve (2004) reduction algorithm while conserving
     cell volume and periodic lattice equivalence.

     Raises: `ChemError.Error` with `Symmetry` on singular cells or negative/non-finite `tol`, or `Convergence` if iteration limit is reached.

     Example: `let val c = {a = Geom3d.vec3 (4.0, 0.0, 0.0), b = Geom3d.vec3 (4.0, 4.0, 0.0), c = Geom3d.vec3 (4.0, 0.0, 4.0), periodic = (true, true, true)} val cr = {title = "skew", cell = c, spaceGroup = NONE, hallNumber = NONE, sites = Vector.fromList []} val red = niggliReduce {tol = 1.0e~5} cr in Real.abs (cellVolume (#cell red) - cellVolume c) < 1.0e~9 end` *)
  val niggliReduce : {tol : real} -> crystal -> crystal

  (* `makeSupercell lim (na, nb, nc) cryst` replicates `cryst` by `(na, nb, nc)` along `(a, b, c)`.

     Validates `na > 0`, `nb > 0`, `nc > 0`, and `IntInf` product `na * nb * nc * natoms <= #maxAtoms lim`
     before allocating the supercell site vector.

     Raises: `ChemError.Error` with `Symmetry` if multipliers are non-positive, or `LimitExceeded` if atom count exceeds `#maxAtoms lim`.

     Example: `let val c = fromCellParams {a = 3.0, b = 3.0, c = 3.0, alphaDeg = 90.0, betaDeg = 90.0, gammaDeg = 90.0, periodic = (true, true, true)} val cr = {title = "sc", cell = c, spaceGroup = NONE, hallNumber = NONE, sites = Vector.fromList [{atomicNum = 29, label = "Cu1", frac = (0.0, 0.0, 0.0), occupancy = 1.0, charge = 0.0}]} in Vector.length (#sites (makeSupercell ChemLimits.defaults (2, 2, 2) cr)) = 8 end` *)
  val makeSupercell : ChemLimits.limits -> (int * int * int) -> crystal -> crystal

  (* `cutSlab {miller, layers, vacuum} cryst` cleaves a periodic surface slab along Miller plane `(h, k, l)`.

     Aligns the `(h, k, l)` surface normal with `+Z`, replicates `layers` along the out-of-plane lattice
     vector, adds `vacuum` Angstroms along `+Z`, and sets `periodic = (true, true, false)`.

     Raises: `ChemError.Error` with `Symmetry` if `miller = (0, 0, 0)`, `layers < 1`, `vacuum < 0.0`, or cell is singular.

     Example: `let val c = fromCellParams {a = 4.0, b = 4.0, c = 4.0, alphaDeg = 90.0, betaDeg = 90.0, gammaDeg = 90.0, periodic = (true, true, true)} val cr = {title = "sl", cell = c, spaceGroup = NONE, hallNumber = NONE, sites = Vector.fromList [{atomicNum = 29, label = "Cu1", frac = (0.0, 0.0, 0.0), occupancy = 1.0, charge = 0.0}]} val sl = cutSlab {miller = (1, 0, 0), layers = 3, vacuum = 10.0} cr in #periodic (#cell sl) = (true, true, false) andalso Vector.length (#sites sl) = 3 end` *)
  val cutSlab : {miller : int * int * int, layers : int, vacuum : real} -> crystal -> crystal

  (* `neighborList cutoff cryst` returns periodic minimum-image half-pairs within Euclidean distance `cutoff`.

     Delegates directly to `Geom3dSpatial.buildPeriodicGrid` and `Geom3dSpatial.queryPeriodicPairs`.

     Raises: `ChemError.Error` with `Symmetry` if `cutoff < 0.0`, non-finite, or `cell` is singular.

     Example: `let val c = fromCellParams {a = 5.0, b = 5.0, c = 5.0, alphaDeg = 90.0, betaDeg = 90.0, gammaDeg = 90.0, periodic = (true, true, true)} val cr = {title = "nl", cell = c, spaceGroup = NONE, hallNumber = NONE, sites = Vector.fromList [{atomicNum = 1, label = "H1", frac = (0.0, 0.0, 0.0), occupancy = 1.0, charge = 0.0}]} in List.length (neighborList 5.1 cr) = 3 end` *)
  val neighborList : real -> crystal -> {i : int, j : int, shift : int * int * int, dist : real} list

  (* `rdf {rMax, bins} cryst` computes the normalized periodic radial distribution function `g(r)`.

     Returns bin center radii `r` in `(0, rMax)` and dimensionless pair correlation values `g` normalized
     to the unit-cell number density `N / V`.

     Raises: `ChemError.Error` with `Symmetry` if `rMax <= 0.0`, `bins <= 0`, or `cell` is singular.

     Example: `let val c = fromCellParams {a = 4.0, b = 4.0, c = 4.0, alphaDeg = 90.0, betaDeg = 90.0, gammaDeg = 90.0, periodic = (true, true, true)} val cr = {title = "rdf", cell = c, spaceGroup = NONE, hallNumber = NONE, sites = Vector.fromList [{atomicNum = 1, label = "H1", frac = (0.0, 0.0, 0.0), occupancy = 1.0, charge = 0.0}]} val res = rdf {rMax = 5.0, bins = 50} cr in Vector.length (#r res) = 50 andalso Vector.length (#g res) = 50 end` *)
  val rdf : {rMax : real, bins : int} -> crystal -> {r : real vector, g : real vector}

  (* `powderXrd {wavelength, twoThetaMin, twoThetaMax, step, fwhm} cryst` simulates a powder X-ray diffraction pattern.

     Computes structure factors using 5-Gaussian Waasmaier-Kirfel / Cromer-Mann atomic scattering factors `f_j(s)`,
     unpolarized Lorentz-polarization weighting `(1 + cos^2(2*theta)) / (sin^2(theta) * cos(theta))`,
     and Gaussian peak broadening with width `fwhm` (degrees), normalizing max intensity to `100.0`.

     Raises: `ChemError.Error` with `Symmetry` on invalid angles, non-positive parameters, or singular cell.

     Example: `let val c = fromCellParams {a = 5.6402, b = 5.6402, c = 5.6402, alphaDeg = 90.0, betaDeg = 90.0, gammaDeg = 90.0, periodic = (true, true, true)} val cr = expandSymmetry {limits = ChemLimits.defaults, tol = 0.01} {title = "NaCl", cell = c, spaceGroup = SOME "Fm-3m", hallNumber = SOME 523, sites = Vector.fromList [{atomicNum = 11, label = "Na1", frac = (0.0, 0.0, 0.0), occupancy = 1.0, charge = 1.0}, {atomicNum = 17, label = "Cl1", frac = (0.5, 0.5, 0.5), occupancy = 1.0, charge = ~1.0}]} (spaceGroupSymOps 225) val xrd = powderXrd {wavelength = 1.54056, twoThetaMin = 10.0, twoThetaMax = 80.0, step = 0.05, fwhm = 0.25} cr in not (List.null (#reflections xrd)) end` *)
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
end
