(* Core quantum chemistry volumetric grid evaluation, triclinic-aware Marching
   Cubes isosurface extraction via `MeshImplicit`, Molden GTO/MO grid
   evaluation, CODATA 2022 atomic-unit constants via `PhysConst`, and Huckel
   molecular orbital solver.

   Area: Science and engineering

   See also: `CHEM_ERROR`, `CHEM_LIMITS`, `CHEM_MOL`, `Geom3d`, `Lapack`, `MeshImplicit`, `PhysConst` *)
signature CHEM_QUANTUM =
sig
  (* ---- CODATA 2022 Atomic-Unit Conversion Constants ---- *)

  (* Bohr radius in Angstroms (`a_0 / Angstrom`), derived from `PhysConst.bohrRadius`. *)
  val bohrToAng : real

  (* Angstroms to Bohr conversion factor (`1.0 / bohrToAng`). *)
  val angToBohr : real

  (* Atomic unit of electric dipole moment (`e * a_0`) in Debye, derived from `PhysConst`. *)
  val auToDebye : real

  (* ---- Gaussian Cube Grids and Marching Cubes ---- *)

  (* Volumetric 3D scalar field in Gaussian Cube format (`values` indexed as `ix * ny * nz + iy * nz + iz`, lengths in Bohr). *)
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

  (* Indexed triangle mesh extracted from a 3D scalar field with smooth vertex normals. *)
  type isosurface = {
    vertices : Geom3d.point3 vector,
    normals : Geom3d.vec3 vector,
    triangles : (int * int * int) vector
  }

  (* `checkGridBounds (lim, nx, ny, nz)` validates cube grid dimensions against `lim` and 31-bit bounds.

     Checks `ChemLimits.validate lim`, strictly positive counts, `nx * ny * nz <= #maxCubeGridPoints lim` in `IntInf`, and 31-bit vector size.

     Raises: `ChemError.Error` with `Format` or `LimitExceeded` on invalid limits, non-positive dimensions, or exceeded limits.

     Example: `checkGridBounds (ChemLimits.defaults, IntInf.fromInt 2, IntInf.fromInt 3, IntInf.fromInt 4) = (2, 3, 4)` *)
  val checkGridBounds : ChemLimits.limits * IntInf.int * IntInf.int * IntInf.int -> int * int * int

  (* `marchingCubes {isoLevel} grid` extracts a watertight isosurface mesh at `isoLevel` via `MeshImplicit.marchingCubesAffine`.

     Validates dimensions and `nx * ny * nz` in `IntInf` before grid conversion, delegates triclinic MC33 surface extraction to `MeshImplicit`, and computes area-weighted smooth vertex normals.

     Raises: `ChemError.Error` with `Format` or `LimitExceeded` if `grid` counts, axes, or values are invalid.

     Example: `let val g = {title = "s", comment = "c", origin = Geom3d.origin3, counts = (2, 2, 2), axes = (Geom3d.unitX, Geom3d.unitY, Geom3d.unitZ), atomicNums = Vector.fromList [], charges = Vector.fromList [], coords = Vector.fromList [], values = Vector.fromList [~1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0]} val iso = marchingCubes {isoLevel = 0.0} g in Vector.length (#triangles iso) = 1 end` *)
  val marchingCubes : {isoLevel : real} -> cube_grid -> isosurface

  (* ---- Molden GTO Basis and Grid Evaluation ---- *)

  (* Angular momentum kind of a Gaussian-type orbital shell. *)
  datatype gto_shell_kind =
      ShellS  (* s-shell (l = 0, 1 basis function). *)
    | ShellP  (* p-shell (l = 1, 3 basis functions: x, y, z). *)
    | ShellD  (* d-shell (l = 2, 5 spherical or 6 Cartesian basis functions). *)
    | ShellF  (* f-shell (l = 3, 7 spherical or 10 Cartesian basis functions). *)
    | ShellG  (* g-shell (l = 4, 9 spherical or 15 Cartesian basis functions). *)

  (* Single primitive Gaussian exponent (`Bohr^-2`) and contraction coefficient. *)
  type gto_primitive = {
    alpha : real,
    coeff : real
  }

  (* Contracted GTO shell centered on 0-based atom index `atomIdx`. *)
  type gto_shell = {
    atomIdx : int,
    kind : gto_shell_kind,
    primitives : gto_primitive list
  }

  (* Molecular orbital metadata and linear-combination coefficients over atomic basis functions. *)
  type mo_orbital = {
    symmetry : string,
    energy : real,
    spin : string,
    occupation : real,
    coeffs : real vector
  }

  (* Parsed Molden document with atom coordinates in Bohr, basis shells, MOs, and vibrational modes. *)
  type molden_doc = {
    atoms : {symbol : string, atomicNum : int, pos : Geom3d.point3} vector,
    spherical : {d : bool, f : bool, g : bool},
    shells : gto_shell list,
    mos : mo_orbital list,
    vibFreqs : real list,
    vibModes : Geom3d.vec3 vector list
  }

  (* `shellBasisCount sph k` returns the number of basis functions in a shell of kind `k` under spherical flags `sph`.

     Example: `shellBasisCount {d = true, f = false, g = false} ShellD = 5` *)
  val shellBasisCount : {d : bool, f : bool, g : bool} -> gto_shell_kind -> int

  (* `totalAoCount sph shells` sums the atomic-orbital basis function counts across `shells`.

     Example: `totalAoCount {d = true, f = true, g = true} [{atomIdx = 0, kind = ShellS, primitives = []}, {atomIdx = 0, kind = ShellP, primitives = []}] = 4` *)
  val totalAoCount : {d : bool, f : bool, g : bool} -> gto_shell list -> int

  (* `evaluateMoOnGrid {origin, counts, axes, limits} doc moIdx` evaluates MO `moIdx` on a 3D Bohr grid.

     Evaluates normalized Cartesian or real spherical Gaussian primitives and checks `maxCubeGridPoints` before allocation.

     Raises: `ChemError.Error` on out-of-range `moIdx`, inconsistent AO counts, or exceeded `limits`.

     Example: `let val doc : molden_doc = {atoms = Vector.fromList [{symbol = "H", atomicNum = 1, pos = Geom3d.origin3}], spherical = {d = false, f = false, g = false}, shells = [{atomIdx = 0, kind = ShellS, primitives = [{alpha = 1.0, coeff = 1.0}]}], mos = [{symmetry = "1s", energy = ~0.5, spin = "Alpha", occupation = 2.0, coeffs = Vector.fromList [1.0]}], vibFreqs = [], vibModes = []} val g = evaluateMoOnGrid {origin = Geom3d.origin3, counts = (1, 1, 1), axes = (Geom3d.unitX, Geom3d.unitY, Geom3d.unitZ), limits = ChemLimits.strict} doc 0 in Vector.sub (#values g, 0) > 0.5 end` *)
  val evaluateMoOnGrid : {
    origin : Geom3d.point3,
    counts : int * int * int,
    axes : Geom3d.vec3 * Geom3d.vec3 * Geom3d.vec3,
    limits : ChemLimits.limits
  } -> molden_doc -> int -> cube_grid

  (* ---- Huckel Molecular Orbital (HMO) Solver ---- *)

  (* Result of a Huckel pi-system diagonalization including orbitals, total pi energy, Coulson charges, and pi bond orders. *)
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

  (* `huckelMo {alpha, beta} mol` solves the Huckel MO Hamiltonian of `mol`'s conjugated sp2/aromatic pi system.

     Applies Streitwieser heteroatom `h_X` and `k_XY` corrections for N, O, S, B, and halogens, diagonalizes via `Lapack.eigh`,
     fills electrons by Aufbau/Hund rules, and computes Coulson net pi charges and pi bond orders. Conventionally `beta < 0.0`.

     Example: `let val b = ChemMol.Builder.new () val a = {atomicNum = 6, formalCharge = 0, isotope = NONE, explicitH = 0, implicitH = 0, radicals = 0, aromatic = false, hybridization = ChemMol.HybUnspecified, stereo = ChemMol.AtomStereoNone, cip = NONE, atomMap = NONE, props = []} val i0 = ChemMol.Builder.addAtom (b, a) val i1 = ChemMol.Builder.addAtom (b, a) val _ = ChemMol.Builder.addBond (b, {src = i0, dst = i1, order = ChemMol.Double, aromatic = false, conjugated = false, stereo = ChemMol.BondStereoNone, cip = NONE, dir = ChemMol.DirNone, stereoAtoms = NONE}) val res = huckelMo {alpha = 0.0, beta = ~1.0} (ChemMol.Builder.freeze b) in Real.abs (#totalPiEnergy res + 2.0) < 1.0e~9 andalso #homoIndex res = SOME 0 end` *)
  val huckelMo : {alpha : real, beta : real} -> ChemMol.t -> huckel_result
end
