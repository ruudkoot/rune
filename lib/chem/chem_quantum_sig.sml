(* Quantum chemistry I/O, Gaussian Cube volumetric grids and Marching Cubes
   isosurfaces, Molden GTO evaluation, ORCA/Gaussian/Psi4 log parsers, and
   Huckel molecular orbital solver.

   Area: Science and engineering

   See also: `CHEM_ERROR`, `CHEM_LIMITS`, `CHEM_MOL`, `Geom3d`, `LinAlg` *)
signature CHEM_QUANTUM =
sig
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

  (* Indexed triangle mesh extracted from a 3D scalar field with smooth gradient vertex normals. *)
  type isosurface = {
    vertices : Geom3d.point3 vector,
    normals : Geom3d.vec3 vector,
    triangles : (int * int * int) vector
  }

  (* `parseCube s` parses a Gaussian Cube file string `s` using `ChemLimits.defaults`.

     Raises: `ChemError.Error` on malformed Cube syntax or exceeded `ChemLimits.defaults`.

     Example: `let val g = parseCube "t\nc\n1 0.0 0.0 0.0\n2 1.0 0.0 0.0\n2 0.0 1.0 0.0\n2 0.0 0.0 1.0\n1 1.0 0.0 0.0 0.0\n0.0 0.1 0.2 0.3 0.4 0.5 0.6 0.7\n" in #counts g = (2, 2, 2) andalso Vector.length (#values g) = 8 end` *)
  val parseCube : string -> cube_grid

  (* `parseCubeWith lim s` parses a Gaussian Cube file string `s` enforcing resource limits `lim`.

     Checks `nx > 0`, `ny > 0`, `nz > 0`, `nx * ny * nz <= #maxCubeGridPoints lim` in `IntInf`,
     and `natoms <= #maxAtoms lim` before allocating the grid vector.

     Raises: `ChemError.Error` on syntax errors or exceeded `lim`.

     Example: `let val g = parseCubeWith ChemLimits.strict "t\nc\n1 0.0 0.0 0.0\n1 1.0 0.0 0.0\n1 0.0 1.0 0.0\n1 0.0 0.0 1.0\n6 6.0 0.0 0.0 0.0\n1.5\n" in Vector.sub (#atomicNums g, 0) = 6 end` *)
  val parseCubeWith : ChemLimits.limits -> string -> cube_grid

  (* `toCube grid` serializes `grid` into standard Gaussian Cube text format.

     Raises: `ChemError.Error` with `Format` if array lengths or grid counts are inconsistent.

     Example: `let val g = parseCube "t\nc\n1 0.0 0.0 0.0\n1 1.0 0.0 0.0\n1 0.0 1.0 0.0\n1 0.0 0.0 1.0\n1 1.0 0.0 0.0 0.0\n0.25\n" val g2 = parseCube (toCube g) in Real.abs (Vector.sub (#values g2, 0) - 0.25) < 1.0e~4 end` *)
  val toCube : cube_grid -> string

  (* `marchingCubes {isoLevel} grid` extracts a watertight isosurface mesh at `isoLevel` using 256-case Marching Cubes.

     Deduplicates vertices along shared grid edges and computes smooth central-difference gradient normals.

     Raises: `ChemError.Error` with `Format` if `grid` counts or values are invalid.

     Example: `let val g = {title = "s", comment = "c", origin = Geom3d.origin3, counts = (2, 2, 2), axes = (Geom3d.unitX, Geom3d.unitY, Geom3d.unitZ), atomicNums = Vector.fromList [], charges = Vector.fromList [], coords = Vector.fromList [], values = Vector.fromList [~1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0]} val iso = marchingCubes {isoLevel = 0.0} g in Vector.length (#triangles iso) = 1 end` *)
  val marchingCubes : {isoLevel : real} -> cube_grid -> isosurface

  (* ---- Molden GTO Basis, Molecular Orbitals, and Grid Evaluation ---- *)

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

  (* `parseMolden s` parses a Molden format string `s` using `ChemLimits.defaults`.

     Raises: `ChemError.Error` on syntax errors or exceeded `ChemLimits.defaults`.

     Example: `let val m = parseMolden "[Molden Format]\n[Atoms] AU\nH 1 1 0.0 0.0 0.0\n[GTO]\n1 0\ns 1 1.0\n1.0 1.0\n\n[MO]\nSym= 1a\nEne= -0.5\nSpin= Alpha\nOccup= 2.0\n1 1.0\n" in Vector.length (#atoms m) = 1 end` *)
  val parseMolden : string -> molden_doc

  (* `parseMoldenWith lim s` parses a Molden format string `s` enforcing resource limits `lim`.

     Converts `[Atoms] Angs` coordinates to Bohr and preserves `[Atoms] AU` coordinates directly.

     Raises: `ChemError.Error` on syntax errors or exceeded `lim`.

     Example: `let val m = parseMoldenWith ChemLimits.strict "[Molden Format]\n[Atoms] AU\nHe 1 2 0.0 0.0 0.0\n" in #atomicNum (Vector.sub (#atoms m, 0)) = 2 end` *)
  val parseMoldenWith : ChemLimits.limits -> string -> molden_doc

  (* `toMolden doc` serializes `doc` into Molden format text with `[Atoms] AU`.

     Example: `let val m = parseMolden "[Molden Format]\n[Atoms] AU\nH 1 1 0.0 0.0 0.0\n" val m2 = parseMolden (toMolden m) in Vector.length (#atoms m2) = 1 end` *)
  val toMolden : molden_doc -> string

  (* `evaluateMoOnGrid {origin, counts, axes, limits} doc moIdx` evaluates MO `moIdx` on a 3D Bohr grid.

     Evaluates normalized Cartesian or real spherical Gaussian primitives and checks `maxCubeGridPoints` before allocation.

     Raises: `ChemError.Error` on out-of-range `moIdx`, inconsistent AO counts, or exceeded `limits`.

     Example: `let val m = parseMolden "[Molden Format]\n[Atoms] AU\nH 1 1 0.0 0.0 0.0\n[GTO]\n1 0\ns 1 1.0\n1.0 1.0\n\n[MO]\nSym= 1s\nEne= -0.5\nSpin= Alpha\nOccup= 2.0\n1 1.0\n" val g = evaluateMoOnGrid {origin = Geom3d.origin3, counts = (1, 1, 1), axes = (Geom3d.unitX, Geom3d.unitY, Geom3d.unitZ), limits = ChemLimits.strict} m 0 in Vector.sub (#values g, 0) > 0.5 end` *)
  val evaluateMoOnGrid : {
    origin : Geom3d.point3,
    counts : int * int * int,
    axes : Geom3d.vec3 * Geom3d.vec3 * Geom3d.vec3,
    limits : ChemLimits.limits
  } -> molden_doc -> int -> cube_grid

  (* ---- Quantum Chemistry Log Parsers (ORCA / Gaussian / Psi4) ---- *)

  (* Normalized cclib-style electronic structure summary (`coords` in Angstrom, energies in Hartree, `dipole` in Debye, `vibFreqs` in cm^-1). *)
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

  (* `parseOrcaLog s` parses an ORCA output log string `s` using `ChemLimits.defaults`.

     Raises: `ChemError.Error` on malformed numbers or exceeded `ChemLimits.defaults`.

     Example: `let val r = parseOrcaLog "O   R   C   A\nFINAL SINGLE POINT ENERGY     -76.342848\nORCA TERMINATED NORMALLY\n" in #program r = "ORCA" andalso #converged r end` *)
  val parseOrcaLog : string -> qc_result

  (* `parseOrcaLogWith lim s` parses an ORCA output log string `s` in bounded memory under `lim`.

     Raises: `ChemError.Error` on exceeded `maxInputBytes`/`maxAtoms` or malformed numbers.

     Example: `let val r = parseOrcaLogWith ChemLimits.strict "O   R   C   A\nFINAL SINGLE POINT ENERGY     -1.11\n" in List.length (#scfEnergies r) = 1 end` *)
  val parseOrcaLogWith : ChemLimits.limits -> string -> qc_result

  (* `parseGaussianLog s` parses a Gaussian output log string `s` using `ChemLimits.defaults`.

     Raises: `ChemError.Error` on malformed numbers or exceeded `ChemLimits.defaults`.

     Example: `let val r = parseGaussianLog "Entering Gaussian System\nSCF Done:  E(RHF) =  -76.026772\nNormal termination of Gaussian\n" in #program r = "Gaussian" andalso #converged r end` *)
  val parseGaussianLog : string -> qc_result

  (* `parseGaussianLogWith lim s` parses a Gaussian output log string `s` in bounded memory under `lim`.

     Raises: `ChemError.Error` on exceeded `maxInputBytes`/`maxAtoms` or malformed numbers.

     Example: `let val r = parseGaussianLogWith ChemLimits.strict "SCF Done:  E(RHF) =  -1.11\n" in List.length (#scfEnergies r) = 1 end` *)
  val parseGaussianLogWith : ChemLimits.limits -> string -> qc_result

  (* `parsePsi4Log s` parses a Psi4 output log string `s` using `ChemLimits.defaults`.

     Raises: `ChemError.Error` on malformed numbers or exceeded `ChemLimits.defaults`.

     Example: `let val r = parsePsi4Log "Psi4: An Open-Source Ab Initio Electronic Structure Package\n@DF-RHF Final Energy:   -76.026772\nPsi4 exiting successfully\n" in #program r = "Psi4" andalso #converged r end` *)
  val parsePsi4Log : string -> qc_result

  (* `parsePsi4LogWith lim s` parses a Psi4 output log string `s` in bounded memory under `lim`.

     Raises: `ChemError.Error` on exceeded `maxInputBytes`/`maxAtoms` or malformed numbers.

     Example: `let val r = parsePsi4LogWith ChemLimits.strict "@RHF Final Energy:   -1.11\n" in List.length (#scfEnergies r) = 1 end` *)
  val parsePsi4LogWith : ChemLimits.limits -> string -> qc_result

  (* `parseQcLog s` auto-detects ORCA, Gaussian, or Psi4 format and parses `s`.

     Raises: `ChemError.Error` with `Format` if the log format is unrecognized.

     Example: `let val r = parseQcLog "Entering Gaussian System\nSCF Done:  E(RHF) =  -76.026\n" in #program r = "Gaussian" end` *)
  val parseQcLog : string -> qc_result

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

     Applies Streitwieser heteroatom `h_X` and `k_XY` corrections for N, O, S, B, and halogens, diagonalizes via `LinAlg.symEigen`,
     fills electrons by Aufbau/Hund rules, and computes Coulson net pi charges and pi bond orders. Conventionally `beta < 0.0`.

     Example: `let val b = ChemMol.Builder.new () val a = {atomicNum = 6, formalCharge = 0, isotope = NONE, explicitH = 0, implicitH = 0, radicals = 0, aromatic = false, hybridization = ChemMol.HybUnspecified, stereo = ChemMol.AtomStereoNone, cip = NONE, atomMap = NONE, props = []} val i0 = ChemMol.Builder.addAtom (b, a) val i1 = ChemMol.Builder.addAtom (b, a) val _ = ChemMol.Builder.addBond (b, {src = i0, dst = i1, order = ChemMol.Double, aromatic = false, conjugated = false, stereo = ChemMol.BondStereoNone, cip = NONE, dir = ChemMol.DirNone, stereoAtoms = NONE}) val res = huckelMo {alpha = 0.0, beta = ~1.0} (ChemMol.Builder.freeze b) in Real.abs (#totalPiEnergy res + 2.0) < 1.0e~9 andalso #homoIndex res = SOME 0 end` *)
  val huckelMo : {alpha : real, beta : real} -> ChemMol.t -> huckel_result
end
