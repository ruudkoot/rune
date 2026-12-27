(* Standalone Rune-only example: Huckel MO diagonalization, ORCA/Gaussian/Psi4
   log parsing, Molden GTO evaluation onto a Gaussian Cube grid, Marching Cubes
   isosurface extraction, and 3D molecular orbital rendering via ChemDraw3d. *)
structure QuantumCubeMoldenAndHuckelExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("quantum_cube_molden_and_huckel: " ^ msg)

  fun fmt3 (x : real) : string =
    if not (Real.isFinite x) then "nan"
    else if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME 3)) (~x)
    else Real.fmt (StringCvt.FIX (SOME 3)) x

  fun run () : unit =
    let
      (* 1. Huckel MO pi-system on naphthalene (10 pi electrons) *)
      val naph = ChemSmiles.parse "c1ccc2ccccc2c1"
      val hmo = ChemQuantum.huckelMo {alpha = 0.0, beta = ~1.0} naph
      val () = need (Vector.length (#energies hmo) = 10
                     andalso #homoIndex hmo = SOME 4
                     andalso #lumoIndex hmo = SOME 5
                     andalso #totalPiEnergy hmo < ~13.0,
                     "naphthalene Huckel MO check failed")

      (* 2. ORCA / Gaussian / Psi4 log parsing *)
      val orcaSample =
        "O   R   C   A\n"
        ^ "CARTESIAN COORDINATES (ANGSTROEM)\n"
        ^ "  O   0.000000   0.000000   0.117300\n"
        ^ "  H   0.000000   0.757200  -0.469200\n"
        ^ "  H   0.000000  -0.757200  -0.469200\n\n"
        ^ "FINAL SINGLE POINT ENERGY     -76.342848\n"
        ^ "Total Dipole Moment    :      0.00000      0.00000     -0.73100\n"
        ^ "ORCA TERMINATED NORMALLY\n"
      val gaussSample =
        "Entering Gaussian System\n"
        ^ "SCF Done:  E(RHF) =  -76.026772\n"
        ^ "Normal termination of Gaussian\n"
      val psi4Sample =
        "Psi4: An Open-Source Ab Initio Electronic Structure Package\n"
        ^ "@DF-RHF Final Energy:   -76.026772\n"
        ^ "Psi4 exiting successfully\n"
      val rOrca = ChemQuantumIo.parseQcLog orcaSample
      val rGauss = ChemQuantumIo.parseQcLog gaussSample
      val rPsi4 = ChemQuantumIo.parseQcLog psi4Sample
      val () = need (#program rOrca = "ORCA" andalso #converged rOrca
                     andalso Vector.length (#atomicNums rOrca) = 3
                     andalso #program rGauss = "Gaussian" andalso #converged rGauss
                     andalso #program rPsi4 = "Psi4" andalso #converged rPsi4,
                     "QC log parsing check failed")

      (* 3. Molden GTO orbital -> Gaussian Cube -> Marching Cubes isosurface *)
      val moldenStr =
        "[Molden Format]\n"
        ^ "[Atoms] AU\n"
        ^ "H 1 1  0.000000  0.000000 -0.700000\n"
        ^ "H 2 1  0.000000  0.000000  0.700000\n"
        ^ "[GTO]\n"
        ^ "1 0\n"
        ^ "s 1 1.0\n"
        ^ "  0.500000  1.000000\n\n"
        ^ "2 0\n"
        ^ "s 1 1.0\n"
        ^ "  0.500000  1.000000\n\n"
        ^ "[MO]\n"
        ^ "Sym= 1sg\nEne= -0.59\nSpin= Alpha\nOccup= 2.0\n1 0.707107\n2 0.707107\n"
        ^ "Sym= 1su\nEne=  0.67\nSpin= Alpha\nOccup= 0.0\n1 0.707107\n2 -0.707107\n"
      val mdoc = ChemQuantumIo.parseMolden moldenStr
      val mdoc2 = ChemQuantumIo.parseMolden (ChemQuantumIo.toMolden mdoc)
      val () = need (Vector.length (#atoms mdoc2) = 2 andalso List.length (#mos mdoc2) = 2,
                     "Molden round-trip failed")

      (* Evaluate antibonding LUMO (moIdx = 1) with both + and - lobes *)
      val grid = ChemQuantum.evaluateMoOnGrid {
        origin = Geom3d.pt3 (~2.5, ~2.5, ~3.0),
        counts = (14, 14, 16),
        axes = (Geom3d.vec3 (0.38, 0.0, 0.0),
                Geom3d.vec3 (0.0, 0.38, 0.0),
                Geom3d.vec3 (0.0, 0.0, 0.40)),
        limits = ChemLimits.defaults
      } mdoc 1
      val cubeRound = ChemQuantumIo.parseCube (ChemQuantumIo.toCube grid)
      val isoPos = ChemQuantum.marchingCubes {isoLevel = 0.08} cubeRound
      val isoNeg = ChemQuantum.marchingCubes {isoLevel = ~0.08} cubeRound
      val () = need (Vector.length (#triangles isoPos) > 10
                     andalso Vector.length (#triangles isoNeg) > 10,
                     "expected non-empty dual-lobe Marching Cubes meshes")

      (* 4. 3D orbital visualization via ChemDraw3d *)
      val h2 = ChemSmiles.parse "[H][H]"
      val scOrb = ChemDraw3d.orbitalToScene3d {
        posColor = Color.fromRgb8 (45, 110, 225),
        negColor = Color.fromRgb8 (220, 65, 65),
        isoLevel = 0.08,
        theme = ChemDrawTheme.rdkitLight,
        camera = NONE,
        viewport = {minX = 0.0, minY = 0.0, maxX = 160.0, maxY = 120.0}
      } (SOME h2) cubeRound
      val svgOrb = Svg.toString (ChemDraw3d.toSvg Draw3d.DepthSortPainter scOrb)
      val pngOrb = Png.encode (ChemDraw3d.toImage {dpi = 72.0, supersample = 1} scOrb)
      val () = need (String.size svgOrb > 0 andalso Word8Vector.length pngOrb > 0,
                     "orbital 3D rendering failed")
    in
      print "Chem Example 6: Quantum Cube, Molden GTO, QC Logs & Huckel MO\n";
      print ("  naphthalene Huckel: piLevels=" ^ Int.toString (Vector.length (#energies hmo))
             ^ " totalEpi=" ^ fmt3 (#totalPiEnergy hmo)
             ^ " HOMO=" ^ fmt3 (Vector.sub (#energies hmo, 4))
             ^ " LUMO=" ^ fmt3 (Vector.sub (#energies hmo, 5)) ^ "\n");
      print ("  logs: ORCA=" ^ fmt3 (hd (#scfEnergies rOrca))
             ^ "Ha Gaussian=" ^ fmt3 (hd (#scfEnergies rGauss))
             ^ "Ha Psi4=" ^ fmt3 (hd (#scfEnergies rPsi4)) ^ "Ha\n");
      print ("  orbital(1su): posTris=" ^ Int.toString (Vector.length (#triangles isoPos))
             ^ " negTris=" ^ Int.toString (Vector.length (#triangles isoNeg))
             ^ " svg=" ^ Int.toString (String.size svgOrb) ^ "B"
             ^ " png=" ^ Int.toString (Word8Vector.length pngOrb) ^ "B\n")
    end
end

val () = QuantumCubeMoldenAndHuckelExample.run ()
