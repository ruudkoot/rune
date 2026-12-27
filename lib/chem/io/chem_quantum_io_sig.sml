(* Quantum chemistry file I/O parsers and writers: Gaussian Cube volumetric
   grids, Molden basis/MO/frequency files, and ORCA, Gaussian, and Psi4
   quantum chemistry output logs.

   Area: Science and engineering

   See also: `CHEM_QUANTUM`, `CHEM_ERROR`, `CHEM_LIMITS`, `CHEM_ELEMENT`, `ByteSource` *)
signature CHEM_QUANTUM_IO =
sig
  (* ---- Gaussian Cube File I/O ---- *)

  (* `parseCube s` parses a Gaussian Cube file string `s` using `ChemLimits.defaults`.

     Raises: `ChemError.Error` on malformed Cube syntax or exceeded `ChemLimits.defaults`.

     Example: `let val g = parseCube "t\nc\n1 0.0 0.0 0.0\n2 1.0 0.0 0.0\n2 0.0 1.0 0.0\n2 0.0 0.0 1.0\n1 1.0 0.0 0.0 0.0\n0.0 0.1 0.2 0.3 0.4 0.5 0.6 0.7\n" in #counts g = (2, 2, 2) andalso Vector.length (#values g) = 8 end` *)
  val parseCube : string -> ChemQuantum.cube_grid

  (* `parseCubeWith lim s` parses a Gaussian Cube file string `s` enforcing resource limits `lim`.

     Checks `nx > 0`, `ny > 0`, `nz > 0`, `nx * ny * nz <= #maxCubeGridPoints lim` in `IntInf`,
     and `natoms <= #maxAtoms lim` before allocating the grid vector.

     Raises: `ChemError.Error` on syntax errors or exceeded `lim`.

     Example: `let val g = parseCubeWith ChemLimits.strict "t\nc\n1 0.0 0.0 0.0\n1 1.0 0.0 0.0\n1 0.0 1.0 0.0\n1 0.0 0.0 1.0\n6 6.0 0.0 0.0 0.0\n1.5\n" in Vector.sub (#atomicNums g, 0) = 6 end` *)
  val parseCubeWith : ChemLimits.limits -> string -> ChemQuantum.cube_grid

  (* `toCube grid` serializes `grid` into standard Gaussian Cube text format.

     Raises: `ChemError.Error` with `Format` if array lengths or grid counts are inconsistent.

     Example: `let val g = parseCube "t\nc\n1 0.0 0.0 0.0\n1 1.0 0.0 0.0\n1 0.0 1.0 0.0\n1 0.0 0.0 1.0\n1 1.0 0.0 0.0 0.0\n0.25\n" val g2 = parseCube (toCube g) in Real.abs (Vector.sub (#values g2, 0) - 0.25) < 1.0e~4 end` *)
  val toCube : ChemQuantum.cube_grid -> string

  (* ---- Molden Format I/O ---- *)

  (* `parseMolden s` parses a Molden format string `s` using `ChemLimits.defaults`.

     Raises: `ChemError.Error` on syntax errors or exceeded `ChemLimits.defaults`.

     Example: `let val m = parseMolden "[Molden Format]\n[Atoms] AU\nH 1 1 0.0 0.0 0.0\n[GTO]\n1 0\ns 1 1.0\n1.0 1.0\n\n[MO]\nSym= 1a\nEne= -0.5\nSpin= Alpha\nOccup= 2.0\n1 1.0\n" in Vector.length (#atoms m) = 1 end` *)
  val parseMolden : string -> ChemQuantum.molden_doc

  (* `parseMoldenWith lim s` parses a Molden format string `s` enforcing resource limits `lim`.

     Converts `[Atoms] Angs` coordinates to Bohr using CODATA 2022 `ChemQuantum.angToBohr` and preserves `[Atoms] AU` coordinates directly.

     Raises: `ChemError.Error` on syntax errors or exceeded `lim`.

     Example: `let val m = parseMoldenWith ChemLimits.strict "[Molden Format]\n[Atoms] AU\nHe 1 2 0.0 0.0 0.0\n" in #atomicNum (Vector.sub (#atoms m, 0)) = 2 end` *)
  val parseMoldenWith : ChemLimits.limits -> string -> ChemQuantum.molden_doc

  (* `toMolden doc` serializes `doc` into Molden format text with `[Atoms] AU`.

     Example: `let val m = parseMolden "[Molden Format]\n[Atoms] AU\nH 1 1 0.0 0.0 0.0\n" val m2 = parseMolden (toMolden m) in Vector.length (#atoms m2) = 1 end` *)
  val toMolden : ChemQuantum.molden_doc -> string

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
end
