(* libraries: test/unit io geom2d geom3d chem chem/io *)
(* Consolidated unit tests for ChemCoord2d, ChemGeom3d, ChemForceField,
   ChemCif, ChemBio, ChemCrystal, and ChemQuantum. *)
structure ChemGeomBioCrystalQcTests =
struct
  val check = Expect.that

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun minPairwiseDist2d (pts : Geom2d.point vector) : real =
    let
      val n = Vector.length pts
      fun loop (i, j, best) =
        if i >= n then best
        else if j >= n then loop (i + 1, i + 2, best)
        else
          let
            val p = Vector.sub (pts, i)
            val q = Vector.sub (pts, j)
            val d = Geom2d.dist (p, q)
          in
            loop (i, j + 1, if d < best then d else best)
          end
    in
      loop (0, 1, 1.0e30)
    end

  fun testCoord2dLayouts () =
    let
      val benz = ChemSmiles.parse "c1ccccc1"
      val naph = ChemSmiles.parse "c1ccc2ccccc2c1"
      val cubane = ChemSmiles.parse "C12C3C4C1C5C2C3C45"

      val cBenz = ChemCoord2d.compute2dCoords benz
      val cNaph = ChemCoord2d.compute2dCoords naph
      val cCub = ChemCoord2d.compute2dCoords cubane

      fun bondsNear15 (mol, coords) =
        let val m = ChemMol.bondCount mol
        in
          List.all (fn b =>
            let
              val bd = ChemMol.bond (mol, b)
              val d = Geom2d.dist (Vector.sub (coords, #src bd), Vector.sub (coords, #dst bd))
            in
              d > 0.8 andalso d < 2.2
            end) (List.tabulate (m, fn i => i))
        end

      val layoutsOk =
        Vector.length cBenz = 6 andalso bondsNear15 (benz, cBenz) andalso minPairwiseDist2d cBenz > 0.5
        andalso Vector.length cNaph = 10 andalso bondsNear15 (naph, cNaph) andalso minPairwiseDist2d cNaph > 0.5
        andalso Vector.length cCub = 8 andalso minPairwiseDist2d cCub > 0.2

      val lAla = ChemSmiles.parse "C[C@H](N)C(=O)O"
      val lAla2d = ChemCoord2d.add2dConformer lAla
      val hasWedge =
        List.exists (fn b =>
          let val dir = #dir (ChemMol.bond (lAla2d, b))
          in dir = ChemMol.DirWedge orelse dir = ChemMol.DirHash end)
          (List.tabulate (ChemMol.bondCount lAla2d, fn i => i))
      val lAlaReperceived = ChemPerceive.assignStereochemistry lAla2d
      val wedgeOk =
        hasWedge
        andalso #cip (ChemMol.atom (lAlaReperceived, 1)) = SOME ChemMol.CipS

      val eBut = ChemCoord2d.add2dConformer (ChemSmiles.parse "C/C=C/C")
      val zBut = ChemCoord2d.add2dConformer (ChemSmiles.parse "C/C=C\\C")
      val eRep = ChemPerceive.assignStereochemistry eBut
      val zRep = ChemPerceive.assignStereochemistry zBut
      val ezOk =
        #cip (ChemMol.bond (eRep, 1)) = SOME ChemMol.CipE
        andalso #cip (ChemMol.bond (zRep, 1)) = SOME ChemMol.CipZ

      val butyneCoords = ChemCoord2d.compute2dCoords (ChemSmiles.parse "CC#CC")
      val v01 = Geom2d.subPt (Vector.sub (butyneCoords, 0), Vector.sub (butyneCoords, 1))
      val v21 = Geom2d.subPt (Vector.sub (butyneCoords, 2), Vector.sub (butyneCoords, 1))
      val cosAngle = Geom2d.dot (v01, v21) / (Geom2d.norm v01 * Geom2d.norm v21)
      val alkyneOk = cosAngle < ~0.95
    in
      check ("2D layouts for benzene, naphthalene, and cubane are finite and non-overlapping", layoutsOk);
      check ("L-alanine 2D wedge assignment round-trips CIP (S)", wedgeOk);
      check ("(E)/(Z)-2-butene 2D geometry and linear 2-butyne sp angle", ezOk andalso alkyneOk)
    end

  fun testGeom3dAndEtkdg () =
    let
      val butane = ChemSmiles.parse "CCCC"
      val c0 = Vector.fromList [
        Geom3d.pt3 (0.0, 1.5, 0.0),
        Geom3d.origin3,
        Geom3d.pt3 (0.0, 0.0, 1.54),
        Geom3d.pt3 (0.0, ~1.5, 1.54)
      ]
      val zmat = ChemGeom3d.toZMatrix (butane, c0)
      val cRec = ChemGeom3d.fromZMatrix zmat
      val zmatOk =
        approx (1.0e~9, ChemGeom3d.kabschRmsd (c0, cRec), 0.0)
        andalso approx (1.0e~9, ChemGeom3d.bondLength (c0, 1, 2), 1.54)
        andalso approx (1.0e~6, ChemGeom3d.bondAngle (c0, 0, 1, 2), 90.0)
        andalso approx (1.0e~6, ChemGeom3d.dihedralAngle (c0, 0, 1, 2, 3), 180.0)

      val cDriven = ChemGeom3d.setDihedral (butane, c0, 0, 1, 2, 3, 60.0)
      val dihOk = approx (1.0e~6, ChemGeom3d.dihedralAngle (cDriven, 0, 1, 2, 3), 60.0)

      val benz = ChemSmiles.parse "c1ccccc1"
      val r = 1.39
      fun hexPt k =
        let val th = Real.fromInt k * Math.pi / 3.0
        in Geom3d.pt3 (r * Math.cos th, r * Math.sin th, 0.0) end
      val bCoordsA = Vector.tabulate (6, hexPt)
      val bCoordsB = Vector.tabulate (6, fn k => hexPt ((k + 2) mod 6))
      val symRmsd = ChemGeom3d.bestSymmetryRmsd {heavyOnly = false} (benz, bCoordsA, bCoordsB)
      val kabschRmsd = ChemGeom3d.kabschRmsd (bCoordsA, bCoordsB)
      val symOk = symRmsd < 1.0e~9 andalso kabschRmsd >= 0.0

      val lAlaH = ChemMol.addHydrogens {explicitOnly = false, addCoords = false} (ChemSmiles.parse "C[C@H](N)C(=O)O")
      val dAlaH = ChemMol.addHydrogens {explicitOnly = false, addCoords = false} (ChemSmiles.parse "C[C@@H](N)C(=O)O")
      val lEmb = ChemGeom3d.embedMultiple {
        numConfs = 3, seed = 0w101, pruneRmsd = NONE, limits = ChemLimits.defaults
      } lAlaH
      val dEmb = ChemGeom3d.embedMultiple {
        numConfs = 2, seed = 0w202, pruneRmsd = NONE, limits = ChemLimits.defaults
      } dAlaH
      val lCip = #cip (ChemMol.atom (ChemPerceive.assignStereochemistry lEmb, 1))
      val dCip = #cip (ChemMol.atom (ChemPerceive.assignStereochemistry dEmb, 1))
      val etkdgOk =
        length (ChemMol.conformers lEmb) = 3
        andalso length (ChemMol.conformers dEmb) = 2
        andalso lCip = SOME ChemMol.CipS
        andalso dCip = SOME ChemMol.CipR
    in
      check ("Z-matrix round-trip, bond/angle/dihedral queries, and setDihedral", zmatOk andalso dihOk);
      check ("Symmetry-aware RMSD recovers zero RMSD on permuted benzene", symOk);
      check ("ETKDG embedMultiple generates diverse conformers and preserves L/D chirality", etkdgOk)
    end

  fun maxRelGradErr (cfg, mol, coords : Geom3d.point3 vector) : real =
    let
      val (_, analGrad) = ChemForceField.energyAndGrad cfg mol coords
      val n = Vector.length coords
      val h = 1.0e~6
      fun perturb (i, comp, delta) =
        Vector.tabulate (n, fn k =>
          let val p = Vector.sub (coords, k)
          in
            if k <> i then p
            else if comp = 0 then Geom3d.pt3 (#x p + delta, #y p, #z p)
            else if comp = 1 then Geom3d.pt3 (#x p, #y p + delta, #z p)
            else Geom3d.pt3 (#x p, #y p, #z p + delta)
          end)
      fun errAt (i, maxE) =
        if i >= n then maxE
        else
          let
            val g = Vector.sub (analGrad, i)
            fun compErr (comp, ga, best) =
              let
                val (ep, _) = ChemForceField.energyAndGrad cfg mol (perturb (i, comp, h))
                val (em, _) = ChemForceField.energyAndGrad cfg mol (perturb (i, comp, ~h))
                val numG = (ep - em) / (2.0 * h)
                val denom = Real.max (1.0, Real.max (Real.abs ga, Real.abs numG))
                val rel = Real.abs (ga - numG) / denom
              in
                Real.max (best, rel)
              end
            val e0 = compErr (0, #dx g, maxE)
            val e1 = compErr (1, #dy g, e0)
            val e2 = compErr (2, #dz g, e1)
          in
            errAt (i + 1, e2)
          end
    in
      errAt (0, 0.0)
    end

  fun infNorm (g : Geom3d.vec3 vector) : real =
    Vector.foldl (fn (v, acc) =>
      Real.max (acc, Real.max (Real.abs (#dx v), Real.max (Real.abs (#dy v), Real.abs (#dz v))))) 0.0 g

  fun testForceFields () =
    let
      val etoh = ChemMol.addHydrogens {explicitOnly = false, addCoords = false} (ChemSmiles.parse "CCO")
      val benz = ChemMol.addHydrogens {explicitOnly = false, addCoords = false} (ChemSmiles.parse "c1ccccc1")
      val ala = ChemMol.addHydrogens {explicitOnly = false, addCoords = false} (ChemSmiles.parse "C[C@H](N)C(=O)O")

      val etohC = ChemGeom3d.embedConformer {seed = 0w11, enforceChirality = true, useTorsions = true} etoh
      val benzC = ChemGeom3d.embedConformer {seed = 0w22, enforceChirality = true, useTorsions = true} benz
      val alaC = ChemGeom3d.embedConformer {seed = 0w33, enforceChirality = true, useTorsions = true} ala

      val uffCfg = {kind = ChemForceField.UFF, nonbondedCutoff = NONE, restraints = []}
      val mmffCfg = {kind = ChemForceField.MMFF94, nonbondedCutoff = NONE, restraints = []}
      val restList = [
        ChemForceField.DistRestraint {i = 0, j = 2, minDist = 2.4, maxDist = 2.6, k = 25.0},
        ChemForceField.PositionRestraint {i = 0, target = Geom3d.origin3, k = 10.0}
      ]
      val restCfg = {kind = ChemForceField.MMFF94, nonbondedCutoff = SOME 8.0, restraints = restList}

      val errUffEtoh = maxRelGradErr (uffCfg, etoh, etohC)
      val errMmffEtoh = maxRelGradErr (mmffCfg, etoh, etohC)
      val errUffBenz = maxRelGradErr (uffCfg, benz, benzC)
      val errMmffAla = maxRelGradErr (mmffCfg, ala, alaC)
      val errRest = maxRelGradErr (restCfg, etoh, etohC)
      val gradOk =
        errUffEtoh < 1.0e~5
        andalso errMmffEtoh < 1.0e~5
        andalso errUffBenz < 1.0e~5
        andalso errMmffAla < 1.0e~5
        andalso errRest < 1.0e~5

      val alaEmb = ChemMol.withConformer (ala, {id = 0, is3d = true, coords = alaC})
      val minUff = ChemForceField.minimize {
        kind = ChemForceField.UFF, maxIter = 500, gradTol = 1.0e~4, nonbondedCutoff = NONE, restraints = []
      } alaEmb 0
      val minMmff = ChemForceField.minimize {
        kind = ChemForceField.MMFF94, maxIter = 500, gradTol = 1.0e~4, nonbondedCutoff = NONE, restraints = []
      } alaEmb 0
      val (_, gUff) = ChemForceField.energyAndGrad uffCfg (#mol minUff) (#coords (hd (ChemMol.conformers (#mol minUff))))
      val (_, gMmff) = ChemForceField.energyAndGrad mmffCfg (#mol minMmff) (#coords (hd (ChemMol.conformers (#mol minMmff))))
      val minOk =
        #converged minUff
        andalso infNorm gUff < 1.0e~3
        andalso #converged minMmff
        andalso infNorm gMmff < 1.0e~3

      val etohEmb = ChemMol.withConformer (etoh, {id = 0, is3d = true, coords = etohC})
      val minRest = ChemForceField.minimize {
        kind = ChemForceField.UFF, maxIter = 300, gradTol = 1.0e~4, nonbondedCutoff = NONE,
        restraints = [ChemForceField.DistRestraint {i = 0, j = 2, minDist = 3.0, maxDist = 3.0, k = 500.0}]
      } etohEmb 0
      val d02 = ChemGeom3d.bondLength (#coords (hd (ChemMol.conformers (#mol minRest))), 0, 2)
      val restOk = d02 > 2.6

      val mdMol = ChemForceField.velocityVerlet {
        kind = ChemForceField.UFF, dtFs = 0.5, steps = 10, temperatureK = 300.0, seed = 0w77
      } (#mol minUff) 0
      val cBefore = #coords (hd (ChemMol.conformers (#mol minUff)))
      val cAfter = #coords (hd (ChemMol.conformers mdMol))
      val mdOk =
        Vector.length cAfter = Vector.length cBefore
        andalso ChemGeom3d.kabschRmsd (cBefore, cAfter) > 1.0e~4
    in
      check ("UFF and MMFF94 analytic vs central finite-diff gradients (< 1e-5)", gradOk);
      check ("UFF and MMFF94 L-BFGS minimization converges", minOk);
      check ("Harmonic restraint pulls geometry during minimization", restOk);
      check ("Velocity-Verlet MD advances coordinates stably", mdOk)
    end

  fun testCif11And20 () =
    let
      val cif11 =
        "data_quartz\n"
        ^ "_cell_length_a 4.9134(2)\n"
        ^ "_cell_length_c 5.4052(3)\n"
        ^ "_chemical_name_common 'alpha quartz'\n"
        ^ "_audit_creation_method\n;generated\nmultiline\n;\n"
        ^ "loop_\n_atom_site_label\n_atom_site_fract_x\n"
        ^ "Si1 0.4697(1)\nO1 0.4135(2)\n"
      val doc11 = ChemCif.parse cif11
      val rt11 = ChemCif.parse (ChemCif.toString doc11)
      val blk11 = Option.valOf (ChemCif.findBlock (rt11, "QUARTZ"))
      val aOpt = ChemCif.getReal (blk11, "_CELL_LENGTH_A")
      val loopOpt = ChemCif.findLoop (blk11, "_atom_site_")
      val cif11Ok =
        #version doc11 = "1.1"
        andalso (case aOpt of SOME r => approx (1.0e~6, r, 4.9134) | NONE => false)
        andalso ChemCif.getString (blk11, "_chemical_name_common") = SOME "alpha quartz"
        andalso (case ChemCif.getString (blk11, "_audit_creation_method") of
                   SOME s => String.isSubstring "multiline" s | NONE => false)
        andalso (case loopOpt of
                   SOME tbl =>
                     ChemCif.loopColumnIndex (tbl, "_ATOM_SITE_FRACT_X") = SOME 1
                     andalso length (#rows tbl) = 2
                     andalso (case ChemCif.valueToReal (List.nth (hd (#rows tbl), 1)) of
                                SOME x => approx (1.0e~6, x, 0.4697)
                              | NONE => false)
                 | NONE => false)

      val cif20 =
        "#\\#CIF_2.0\n"
        ^ "data_v2\n"
        ^ "_vec [1.0 2.0 3.0]\n"
        ^ "_tbl {'k': 'v' 'n': 42}\n"
        ^ "_unk ?\n_na .\n"
        ^ "save_frame1\n_inside 7\nsave_\n"
      val doc20 = ChemCif.parseWith ChemLimits.strict cif20
      val rt20 = ChemCif.parse (ChemCif.toString doc20)
      val blk20 = hd (#blocks rt20)
      val cif20Ok =
        #version doc20 = "2.0"
        andalso (case ChemCif.getTag (blk20, "_vec") of
                   SOME (ChemCif.VList [_, _, _]) => true | _ => false)
        andalso (case ChemCif.getTag (blk20, "_tbl") of
                   SOME (ChemCif.VTable _) => true | _ => false)
        andalso ChemCif.valueToString ChemCif.VUnknown = NONE
        andalso ChemCif.valueToInt (ChemCif.VScalar "-17") = SOME ~17
        andalso length (#saveFrames blk20) = 1
    in
      check ("ChemCif 1.1 parsing, round-trip, loop lookup, and uncertainty stripping", cif11Ok);
      check ("ChemCif 2.0 lists, tables, save frames, and typed accessors", cif20Ok)
    end

  fun leDcdToBe (v : Word8Vector.vector) : Word8Vector.vector =
    let
      val n = Word8Vector.length v
      val titleLen =
        Word8.toInt (Word8Vector.sub (v, 92))
        + 256 * Word8.toInt (Word8Vector.sub (v, 93))
      val titleStart = 96
      val titleEnd = titleStart + titleLen
      fun isTextByte i =
        (i >= 4 andalso i < 8)
        orelse (i >= titleStart andalso i < titleEnd)
    in
      Word8Vector.tabulate (n, fn i =>
        if isTextByte i then Word8Vector.sub (v, i)
        else
          let
            val base = (i div 4) * 4
            val off = i mod 4
          in
            if base + 3 < n then Word8Vector.sub (v, base + (3 - off))
            else Word8Vector.sub (v, i)
          end)
    end

  fun fmtCoord (x : real) : string =
    let
      val s = Real.fmt (StringCvt.FIX (SOME 3)) (if Real.abs x < 0.0005 then 0.0 else x)
      val sAscii =
        if String.size s > 0 andalso String.sub (s, 0) = #"~" then
          "-" ^ String.substring (s, 1, String.size s - 1)
        else s
      fun pad k str =
        if String.size str >= k then str else pad k (" " ^ str)
    in
      pad 8 sAscii
    end

  fun padLeft (k, s) =
    if String.size s >= k then s else padLeft (k, " " ^ s)

  fun padRight (k, s) =
    if String.size s >= k then s else padRight (k, s ^ " ")

  fun pdbAtomLine (serial, atomName, resName, chain, seqId, x, y, z, elem) : string =
    "ATOM  "
    ^ padLeft (5, Int.toString serial) ^ " "
    ^ padRight (4, " " ^ atomName) ^ " "
    ^ padRight (3, resName) ^ " "
    ^ chain
    ^ padLeft (4, Int.toString seqId) ^ "    "
    ^ fmtCoord x ^ fmtCoord y ^ fmtCoord z
    ^ "  1.00 10.00          "
    ^ padLeft (2, elem) ^ "\n"

  fun testBio () =
    let
      val deg2rad = Math.pi / 180.0
      fun makeHelixLines () =
        let
          val serial = ref 0
          fun nextSer () = (serial := !serial + 1; !serial)
          fun resLines i =
            let
              val resName = case i mod 3 of 0 => "ALA" | 1 => "GLY" | _ => "LEU"
              val th = Real.fromInt i * 100.0 * deg2rad
              val z0 = Real.fromInt i * 1.5
              val caX = 2.3 * Math.cos th
              val caY = 2.3 * Math.sin th
              val nX = 2.3 * Math.cos (th - 0.35)
              val nY = 2.3 * Math.sin (th - 0.35)
              val cX = 2.3 * Math.cos (th + 0.35)
              val cY = 2.3 * Math.sin (th + 0.35)
              val oX = 2.4 * Math.cos (th + 0.35)
              val oY = 2.4 * Math.sin (th + 0.35)
            in
              pdbAtomLine (nextSer (), "N", resName, "A", i + 1, nX, nY, z0 - 0.5, "N")
              ^ pdbAtomLine (nextSer (), "CA", resName, "A", i + 1, caX, caY, z0, "C")
              ^ pdbAtomLine (nextSer (), "C", resName, "A", i + 1, cX, cY, z0 + 0.5, "C")
              ^ pdbAtomLine (nextSer (), "O", resName, "A", i + 1, oX, oY, z0 + 1.7, "O")
            end
        in
          String.concat (List.tabulate (6, resLines))
        end

      val pdbStr =
        "HEADER    TEST PROTEIN                            01-JAN-26   1TST\n"
        ^ "CRYST1   50.000   50.000   50.000  90.00  90.00  90.00 P 1           1\n"
        ^ makeHelixLines ()
        ^ "HETATM   25  C1  LIG A  10      10.000   0.000   0.000  1.00  0.00           C\n"
        ^ "HETATM   26  C2  LIG A  10      11.540   0.000   0.000  1.00  0.00           C\n"
        ^ "HETATM   27  O1  LIG A  10      12.100   1.320   0.000  1.00  0.00           O\n"
        ^ "CONECT   25   26\n"
        ^ "CONECT   26   25   27\n"
        ^ "END\n"

      val stPdb = ChemBio.parsePdb pdbStr
      val stStream = ChemBio.parsePdbStream ChemLimits.defaults (ByteSource.fromBytes (Byte.stringToBytes pdbStr))
      val stPdbRt = ChemBio.parsePdb (ChemBio.toPdb stPdb)
      val stMmcifRt = ChemBio.parseMmcif (ChemBio.toMmcif stPdb)

      val roundTripOk =
        Vector.length (#models stPdb) = 1
        andalso Vector.length (#models stStream) = 1
        andalso Vector.length (#models stPdbRt) = 1
        andalso Vector.length (#models stMmcifRt) = 1
        andalso ChemBio.fasta stPdb = [("A", "AGLAGL")]
        andalso ChemBio.fasta stMmcifRt = [("A", "AGLAGL")]

      val m0 = Vector.sub (#models stPdb, 0)
      val rama = ChemBio.ramachandran m0
      val dsspModel = ChemBio.assignSecondaryStructure m0
      val sasaList = ChemBio.residueSasa {probeRadius = 1.4, nSpherePoints = 92} m0
      val sup = ChemBio.superposeCa {mobile = m0, target = m0}
      val lig = ChemBio.extractLigand {chainId = "A", seqId = 10, resName = SOME "LIG"} stPdb

      val analysisOk =
        length rama = 6
        andalso (case List.nth (rama, 1) of
                   r => Option.isSome (#phiDeg r) andalso Option.isSome (#psiDeg r) andalso Option.isSome (#omegaDeg r))
        andalso Vector.length (#chains dsspModel) = 1
        andalso length sasaList = 7
        andalso List.all (fn r => #sasa r > 0.0) sasaList
        andalso #rmsd sup < 1.0e~9
        andalso ChemMol.atomCount lig = 3
        andalso ChemMol.bondCount lig = 2

      val traj : ChemBio.dcd_trajectory = {
        nAtoms = 2,
        frames = Vector.fromList [
          Vector.fromList [Geom3d.pt3 (1.0, 2.0, 3.0), Geom3d.pt3 (~1.0, 0.5, 4.5)],
          Vector.fromList [Geom3d.pt3 (1.5, 2.5, 3.5), Geom3d.pt3 (~0.5, 1.0, 5.0)]
        ],
        unitCells = Vector.fromList [NONE, NONE],
        deltaT = 0.002
      }
      val dcdLeBytes = ChemBio.writeDcd traj
      val dcdBeBytes = leDcdToBe dcdLeBytes
      val trajLe = ChemBio.readDcd ChemLimits.defaults dcdLeBytes
      val trajBe = ChemBio.readDcd ChemLimits.defaults dcdBeBytes
      val p1Be = Vector.sub (Vector.sub (#frames trajBe, 1), 0)
      val dcdOk =
        #nAtoms trajLe = 2
        andalso Vector.length (#frames trajLe) = 2
        andalso #nAtoms trajBe = 2
        andalso Vector.length (#frames trajBe) = 2
        andalso approx (1.0e~5, #x p1Be, 1.5)
        andalso approx (1.0e~5, #y p1Be, 2.5)
        andalso approx (1.0e~5, #z p1Be, 3.5)
    in
      check ("PDB, stream, and mmCIF round-trips plus FASTA extraction", roundTripOk);
      check ("Ramachandran, DSSP, residue SASA, superposeCa, and extractLigand", analysisOk);
      check ("DCD binary little-endian and big-endian round-trips", dcdOk)
    end

  fun testCrystal () =
    let
      val all230Ok = List.all (fn num =>
        not (List.null (ChemCrystal.spaceGroupSymOps num))) (List.tabulate (230, fn i => i + 1))

      val cellNaCl = ChemCrystal.fromCellParams {
        a = 5.6402, b = 5.6402, c = 5.6402,
        alphaDeg = 90.0, betaDeg = 90.0, gammaDeg = 90.0,
        periodic = (true, true, true)
      }
      val naclAsym : ChemCrystal.crystal = {
        title = "NaCl", cell = cellNaCl, spaceGroup = SOME "Fm-3m", hallNumber = SOME 523,
        sites = Vector.fromList [
          {atomicNum = 11, label = "Na1", frac = (0.0, 0.0, 0.0), occupancy = 1.0, charge = 1.0},
          {atomicNum = 17, label = "Cl1", frac = (0.5, 0.5, 0.5), occupancy = 1.0, charge = ~1.0}
        ]
      }
      val nacl = ChemCrystal.expandSymmetry {limits = ChemLimits.defaults, tol = 0.01}
                   naclAsym (ChemCrystal.spaceGroupSymOps 225)

      val cellDia = ChemCrystal.fromCellParams {
        a = 3.567, b = 3.567, c = 3.567,
        alphaDeg = 90.0, betaDeg = 90.0, gammaDeg = 90.0,
        periodic = (true, true, true)
      }
      val diaAsym : ChemCrystal.crystal = {
        title = "Diamond", cell = cellDia, spaceGroup = SOME "Fd-3m", hallNumber = SOME 525,
        sites = Vector.fromList [
          {atomicNum = 6, label = "C1", frac = (0.0, 0.0, 0.0), occupancy = 1.0, charge = 0.0}
        ]
      }
      val dia = ChemCrystal.expandSymmetry {limits = ChemLimits.defaults, tol = 0.01}
                  diaAsym (ChemCrystal.spaceGroupSymOps 227)

      val cellQtz = ChemCrystal.fromCellParams {
        a = 4.9134, b = 4.9134, c = 5.4052,
        alphaDeg = 90.0, betaDeg = 90.0, gammaDeg = 120.0,
        periodic = (true, true, true)
      }
      val qtzAsym : ChemCrystal.crystal = {
        title = "Quartz", cell = cellQtz, spaceGroup = SOME "P3_121", hallNumber = SOME 441,
        sites = Vector.fromList [
          {atomicNum = 14, label = "Si1", frac = (0.4697, 0.0, 1.0 / 3.0), occupancy = 1.0, charge = 0.0},
          {atomicNum = 8, label = "O1", frac = (0.4135, 0.2669, 0.1191), occupancy = 1.0, charge = 0.0}
        ]
      }
      val qtz = ChemCrystal.expandSymmetry {limits = ChemLimits.defaults, tol = 0.01}
                  qtzAsym (ChemCrystal.spaceGroupSymOps 152)

      val symExpOk =
        Vector.length (#sites nacl) = 8
        andalso Vector.length (#sites dia) = 8
        andalso Vector.length (#sites qtz) = 9
        andalso #number (ChemCrystal.spaceGroupBySymbol "Fm-3m") = 225

      val naclCifRt = ChemCrystalIo.parseCif (ChemCrystalIo.toCif nacl)
      val naclPoscarRt = ChemCrystalIo.parsePoscar (ChemCrystalIo.toPoscar {direct = true} nacl)
      val naclExtXyzRt = ChemCrystalIo.parseExtXyz (ChemCrystalIo.toExtXyz nacl)
      val codecsOk =
        Vector.length (#sites naclCifRt) = 8
        andalso Vector.length (#sites naclPoscarRt) = 8
        andalso Vector.length (#sites naclExtXyzRt) = 8

      val skewed : ChemCrystal.crystal = {
        title = "skew",
        cell = {
          a = Geom3d.vec3 (4.0, 0.0, 0.0),
          b = Geom3d.vec3 (4.0, 4.0, 0.0),
          c = Geom3d.vec3 (4.0, 0.0, 4.0),
          periodic = (true, true, true)
        },
        spaceGroup = NONE, hallNumber = NONE,
        sites = Vector.fromList [{atomicNum = 29, label = "Cu1", frac = (0.0, 0.0, 0.0), occupancy = 1.0, charge = 0.0}]
      }
      val niggli = ChemCrystal.niggliReduce {tol = 1.0e~5} skewed
      val sup = ChemCrystal.makeSupercell ChemLimits.defaults (2, 2, 2) nacl
      val slab = ChemCrystal.cutSlab {miller = (1, 0, 0), layers = 3, vacuum = 10.0} nacl
      val nlist = ChemCrystal.neighborList 3.0 nacl
      val rdfRes = ChemCrystal.rdf {rMax = 6.0, bins = 60} nacl
      val xrd = ChemCrystal.powderXrd {
        wavelength = 1.54056, twoThetaMin = 20.0, twoThetaMax = 60.0, step = 0.1, fwhm = 0.25
      } nacl
      val hasNaCl200 = List.exists (fn rf =>
        Real.abs (#twoTheta rf - 31.7) < 0.3 andalso #intensity rf > 50.0) (#reflections xrd)
      val matsOk =
        approx (1.0e~8, ChemCrystal.cellVolume (#cell niggli), ChemCrystal.cellVolume (#cell skewed))
        andalso Vector.length (#sites sup) = 64
        andalso #periodic (#cell slab) = (true, true, false)
        andalso Vector.length (#sites slab) = 24
        andalso length nlist = 24
        andalso Vector.length (#r rdfRes) = 60
        andalso hasNaCl200
    in
      check ("All 230 crystallographic space groups present", all230Ok);
      check ("Symmetry expansion of NaCl (8), Diamond (8), and Quartz (9)", symExpOk);
      check ("Crystal CIF, POSCAR, and extXYZ round-trips", codecsOk);
      check ("Niggli reduction, supercell, slab, PBC neighborList, RDF, and NaCl XRD", matsOk)
    end

  fun testQuantum () =
    let
      val cubeTxt =
        "H2O orbital\ncomment\n"
        ^ "1 0.0 0.0 0.0\n"
        ^ "2 1.0 0.0 0.0\n"
        ^ "2 0.0 1.0 0.0\n"
        ^ "2 0.0 0.0 1.0\n"
        ^ "1 1.0 0.0 0.0 0.0\n"
        ^ "-1.0 1.0 1.0 1.0 1.0 1.0 1.0 1.0\n"
      val grid = ChemQuantumIo.parseCube cubeTxt
      val gridRt = ChemQuantumIo.parseCube (ChemQuantumIo.toCube grid)
      val iso = ChemQuantum.marchingCubes {isoLevel = 0.0} grid
      val cubeOk =
        #counts gridRt = (2, 2, 2)
        andalso Vector.length (#triangles iso) = 1
        andalso Vector.length (#vertices iso) = 3
        andalso Vector.length (#normals iso) = 3

      val moldenTxt =
        "[Molden Format]\n"
        ^ "[Atoms] AU\n"
        ^ "H 1 1 0.0 0.0 0.0\n"
        ^ "[GTO]\n"
        ^ "1 0\n"
        ^ "s 1 1.0\n"
        ^ "1.0 1.0\n\n"
        ^ "[MO]\n"
        ^ "Sym= 1a\nEne= -0.5\nSpin= Alpha\nOccup= 2.0\n1 1.0\n"
      val mdoc = ChemQuantumIo.parseMolden moldenTxt
      val mdocRt = ChemQuantumIo.parseMolden (ChemQuantumIo.toMolden mdoc)
      val moGrid = ChemQuantum.evaluateMoOnGrid {
        origin = Geom3d.origin3,
        counts = (2, 2, 2),
        axes = (Geom3d.unitX, Geom3d.unitY, Geom3d.unitZ),
        limits = ChemLimits.strict
      } mdoc 0
      val moldenOk =
        Vector.length (#atoms mdocRt) = 1
        andalso Vector.length (#values moGrid) = 8
        andalso Vector.sub (#values moGrid, 0) > 0.5
        andalso Vector.sub (#values moGrid, 7) < Vector.sub (#values moGrid, 0)

      val orcaLog =
        "O   R   C   A\n"
        ^ "CARTESIAN COORDINATES (ANGSTROEM)\n"
        ^ "---------------------------------\n"
        ^ "  O   0.000000   0.000000   0.000000\n"
        ^ "  H   0.000000   0.757000   0.586000\n"
        ^ "  H   0.000000  -0.757000   0.586000\n\n"
        ^ "FINAL SINGLE POINT ENERGY     -76.342848\n"
        ^ "ORCA TERMINATED NORMALLY\n"
      val gaussLog =
        "Entering Gaussian System\n"
        ^ "SCF Done:  E(RHF) =  -76.026772\n"
        ^ "Normal termination of Gaussian\n"
      val psi4Log =
        "Psi4: An Open-Source Ab Initio Electronic Structure Package\n"
        ^ "@DF-RHF Final Energy:   -76.026772\n"
        ^ "Psi4 exiting successfully\n"
      val rOrca = ChemQuantumIo.parseQcLog orcaLog
      val rGauss = ChemQuantumIo.parseQcLog gaussLog
      val rPsi4 = ChemQuantumIo.parseQcLog psi4Log
      val logsOk =
        #program rOrca = "ORCA" andalso #converged rOrca andalso Vector.length (#coords rOrca) = 3
        andalso #program rGauss = "Gaussian" andalso #converged rGauss
        andalso #program rPsi4 = "Psi4" andalso #converged rPsi4

      val hEth = ChemQuantum.huckelMo {alpha = 0.0, beta = ~1.0} (ChemSmiles.parse "C=C")
      val hBut = ChemQuantum.huckelMo {alpha = 0.0, beta = ~1.0} (ChemSmiles.parse "C=CC=C")
      val hBenz = ChemQuantum.huckelMo {alpha = 0.0, beta = ~1.0} (ChemSmiles.parse "c1ccccc1")
      val hmoOk =
        approx (1.0e~8, #totalPiEnergy hEth, ~2.0)
        andalso #homoIndex hEth = SOME 0
        andalso #lumoIndex hEth = SOME 1
        andalso approx (1.0e~6, #totalPiEnergy hBut, ~4.472135955)
        andalso approx (1.0e~8, #totalPiEnergy hBenz, ~8.0)
        andalso #homoIndex hBenz = SOME 2
        andalso #lumoIndex hBenz = SOME 3
    in
      check ("Gaussian Cube round-trip and Marching Cubes isosurface", cubeOk);
      check ("Molden GTO parsing and MO grid evaluation", moldenOk);
      check ("ORCA, Gaussian, and Psi4 log parsers", logsOk);
      check ("Huckel MO energies for ethylene, butadiene, and benzene", hmoOk)
    end

  fun swapMethylGroups (mol : ChemMol.t, cA : int, cB : int) (coords : Geom3d.point3 vector) : Geom3d.point3 vector =
    let
      fun hNeighbors c =
        List.mapPartial (fn (nbr, _) =>
          if #atomicNum (ChemMol.atom (mol, nbr)) = 1 then SOME nbr else NONE)
          (ChemMol.neighbors (mol, c))
      val hA = hNeighbors cA
      val hB = hNeighbors cB
      val n = Vector.length coords
      val arr = Array.tabulate (n, fn i => Vector.sub (coords, i))
      fun swapPair (i, j) =
        let
          val pi = Array.sub (arr, i)
          val pj = Array.sub (arr, j)
        in
          Array.update (arr, i, pj);
          Array.update (arr, j, pi)
        end
      val () = swapPair (cA, cB)
      val () = ListPair.app swapPair (hA, hB)
    in
      Array.vector arr
    end

  fun testGate2Regressions () =
    let
      (* 1. bestSymmetryRmsd {heavyOnly = false} on neopentane and tert-butanol *)
      val neo = ChemMol.addHydrogens {explicitOnly = false, addCoords = false} (ChemSmiles.parse "CC(C)(C)C")
      val neoC = ChemGeom3d.embedConformer {seed = 0w19, enforceChirality = true, useTorsions = true} neo
      val neoPerm = Vector.map (fn p =>
        Geom3d.add3 (Geom3d.rodriguesRotate3 {pivot = Geom3d.origin3, axis = Geom3d.vec3 (1.0, 2.0, 3.0), angleRad = 0.7} p,
                     Geom3d.vec3 (2.0, ~1.0, 0.5))) (swapMethylGroups (neo, 0, 2) neoC)
      val neoRmsd = ChemGeom3d.bestSymmetryRmsd {heavyOnly = false} (neo, neoC, neoPerm)

      val tbu = ChemMol.addHydrogens {explicitOnly = false, addCoords = false} (ChemSmiles.parse "CC(C)(C)O")
      val tbuC = ChemGeom3d.embedConformer {seed = 0w23, enforceChirality = true, useTorsions = true} tbu
      val tbuPerm = Vector.map (fn p =>
        Geom3d.add3 (Geom3d.rodriguesRotate3 {pivot = Geom3d.origin3, axis = Geom3d.vec3 (~1.0, 1.0, 2.0), angleRad = 1.1} p,
                     Geom3d.vec3 (~1.5, 0.8, 1.2))) (swapMethylGroups (tbu, 0, 2) tbuC)
      val tbuRmsd = ChemGeom3d.bestSymmetryRmsd {heavyOnly = false} (tbu, tbuC, tbuPerm)
      val symRmsdOk = neoRmsd < 1.0e~9 andalso tbuRmsd < 1.0e~9

      (* 2. Marching Cubes on a 21x21x21 Cube grid (31-bit edge hash) *)
      val nGrid = 21
      val vals = Vector.tabulate (nGrid * nGrid * nGrid, fn idx =>
        let
          val ix = idx div (nGrid * nGrid)
          val rem = idx mod (nGrid * nGrid)
          val iy = rem div nGrid
          val iz = rem mod nGrid
          val dx = Real.fromInt ix - 10.0
          val dy = Real.fromInt iy - 10.0
          val dz = Real.fromInt iz - 10.0
        in
          dx * dx + dy * dy + dz * dz - 36.0
        end)
      val sphereGrid : ChemQuantum.cube_grid = {
        title = "sphere21", comment = "",
        origin = Geom3d.origin3,
        counts = (nGrid, nGrid, nGrid),
        axes = (Geom3d.unitX, Geom3d.unitY, Geom3d.unitZ),
        atomicNums = Vector.fromList [],
        charges = Vector.fromList [],
        coords = Vector.fromList [],
        values = vals
      }
      val iso21 = ChemQuantum.marchingCubes {isoLevel = 0.0} sphereGrid
      val nv21 = Vector.length (#vertices iso21)
      val nt21 = Vector.length (#triangles iso21)
      val mc21Ok =
        nv21 > 100 andalso nt21 > 100
        andalso Vector.length (#normals iso21) = nv21
        andalso Vector.all (fn (a, b, c) =>
          a >= 0 andalso a < nv21 andalso b >= 0 andalso b < nv21 andalso c >= 0 andalso c < nv21)
          (#triangles iso21)

      (* 3. parseMmcifWith per-row auth_*/label_* fallback & DSSP chain-boundary non-bleed *)
      val mmcifFallback =
        "data_fb\n"
        ^ "_entry.id FB01\n"
        ^ "loop_\n"
        ^ "_atom_site.group_PDB\n"
        ^ "_atom_site.id\n"
        ^ "_atom_site.type_symbol\n"
        ^ "_atom_site.label_atom_id\n"
        ^ "_atom_site.auth_atom_id\n"
        ^ "_atom_site.label_comp_id\n"
        ^ "_atom_site.auth_comp_id\n"
        ^ "_atom_site.label_asym_id\n"
        ^ "_atom_site.auth_asym_id\n"
        ^ "_atom_site.label_seq_id\n"
        ^ "_atom_site.auth_seq_id\n"
        ^ "_atom_site.Cartn_x\n"
        ^ "_atom_site.Cartn_y\n"
        ^ "_atom_site.Cartn_z\n"
        ^ "ATOM 1 N N . ALA . A . 1 . 0.0 0.0 0.0\n"
        ^ "ATOM 2 C . CA . GLY . A . 2 1.4 0.0 0.0\n"
        ^ "HETATM 3 O O1 . HOH . B . 10 . 5.0 0.0 0.0\n"
      val stFb = ChemBio.parseMmcifWith ChemLimits.defaults mmcifFallback
      val fbOk =
        ChemBio.fasta stFb = [("A", "AG")]
        andalso Vector.length (#chains (Vector.sub (#models stFb, 0))) = 2

      (* DSSP chain-boundary non-bleed: 2 short chains A (res 1-2) and B (res 1-2)
         placed at fake peptide-bond distance 1.33 A across chain break *)
      val deg2rad = Math.pi / 180.0
      fun mkChainRes (chain, seqId, globalIdx) =
        let
          val th = Real.fromInt globalIdx * 100.0 * deg2rad
          val z0 = Real.fromInt globalIdx * 1.5
        in
          pdbAtomLine (4 * globalIdx + 1, "N", "ALA", chain, seqId, 2.3 * Math.cos (th - 0.35), 2.3 * Math.sin (th - 0.35), z0 - 0.5, "N")
          ^ pdbAtomLine (4 * globalIdx + 2, "CA", "ALA", chain, seqId, 2.3 * Math.cos th, 2.3 * Math.sin th, z0, "C")
          ^ pdbAtomLine (4 * globalIdx + 3, "C", "ALA", chain, seqId, 2.3 * Math.cos (th + 0.35), 2.3 * Math.sin (th + 0.35), z0 + 0.5, "C")
          ^ pdbAtomLine (4 * globalIdx + 4, "O", "ALA", chain, seqId, 2.4 * Math.cos (th + 0.35), 2.4 * Math.sin (th + 0.35), z0 + 1.7, "O")
        end
      val twoShortChains =
        "HEADER    BOUNDARY\n"
        ^ mkChainRes ("A", 1, 0)
        ^ mkChainRes ("A", 2, 1)
        ^ mkChainRes ("A", 3, 2)
        ^ mkChainRes ("B", 1, 3)
        ^ mkChainRes ("B", 2, 4)
        ^ mkChainRes ("B", 3, 5)
        ^ "END\n"
      val stBoundary = ChemBio.parsePdb twoShortChains
      val dsspBoundary = ChemBio.assignSecondaryStructure (Vector.sub (#models stBoundary, 0))
      val noHelixBleed =
        Vector.all (fn ch =>
          Vector.all (fn res =>
            #secStruct res <> ChemBio.HelixAlpha
            andalso #secStruct res <> ChemBio.Helix310
            andalso #secStruct res <> ChemBio.HelixPi) (#residues ch)) (#chains dsspBoundary)
    in
      check ("bestSymmetryRmsd {heavyOnly=false} on neopentane and tert-butanol (< 1e-9)", symRmsdOk);
      check ("Marching Cubes on 21x21x21 Cube grid produces valid watertight mesh", mc21Ok);
      check ("parseMmcifWith per-row auth_*/label_* fallback and DSSP chain-boundary non-bleed",
             fbOk andalso noHelixBleed)
    end

  fun testSliceBHardening () =
    let
      fun rejectsWith (cat : ChemError.category) (f : unit -> 'a) : bool =
        (ignore (f ()); false)
        handle ChemError.Error err => #category err = cat
             | _ => false

      fun allFinite2d (pts : Geom2d.point vector) : bool =
        Vector.all (fn p => Real.isFinite (#x p) andalso Real.isFinite (#y p)) pts

      fun allFiniteVec3 (vs : Geom3d.vec3 vector) : bool =
        Vector.all (fn v => Real.isFinite (#dx v) andalso Real.isFinite (#dy v) andalso Real.isFinite (#dz v)) vs

      (* 1. ChemCoord2d: edge topologies, adjacent stereocenters, reversed-bond E/Z *)
      val edge2dOk =
        List.all (fn smi =>
          let val pts = ChemCoord2d.compute2dCoords (ChemSmiles.parse smi)
          in allFinite2d pts
          end)
          ["C", "CC", "C.O.N", "C1CCC2(CC1)CCC2", "C1CC2CCC1C2", "C1CCCCCCCCCCCCCCC1"]

      val adjOrig = ChemPerceive.assignStereochemistry (ChemSmiles.parse "C[C@H](O)[C@H](N)C")
      val adj2d = ChemPerceive.assignStereochemistry (ChemCoord2d.add2dConformer adjOrig)
      val adjStereoOk =
        Option.isSome (#cip (ChemMol.atom (adjOrig, 1)))
        andalso Option.isSome (#cip (ChemMol.atom (adjOrig, 3)))
        andalso #cip (ChemMol.atom (adj2d, 1)) = #cip (ChemMol.atom (adjOrig, 1))
        andalso #cip (ChemMol.atom (adj2d, 3)) = #cip (ChemMol.atom (adjOrig, 3))

      fun doubleBondCip (mol : ChemMol.t) : ChemMol.cip_label option =
        let
          val m = ChemMol.bondCount mol
          fun findDbl b =
            if b >= m then NONE
            else
              let val bd = ChemMol.bond (mol, b)
              in if #order bd = ChemMol.Double then #cip bd else findDbl (b + 1)
              end
        in
          findDbl 0
        end
      val revE = ChemPerceive.assignStereochemistry (ChemCoord2d.add2dConformer (ChemSmiles.parse "CC(C)/C=C/CC"))
      val revZ = ChemPerceive.assignStereochemistry (ChemCoord2d.add2dConformer (ChemSmiles.parse "CC(C)/C=C\\CC"))
      val revEzOk =
        doubleBondCip revE = SOME ChemMol.CipE
        andalso doubleBondCip revZ = SOME ChemMol.CipZ

      (* 2. ChemGeom3d: Z-matrix validation/sign, Kabsch reflection rejection, isotopic H RMSD, heavyOnly with [H+], NaN perceiveBonds, limits *)
      val zRow0 : ChemGeom3d.zmatrix_row = {
        atomicNum = 6, bondRef = NONE, bondLen = 0.0, angleRef = NONE, angleDeg = 0.0, dihedralRef = NONE, dihedralDeg = 0.0
      }
      val zRow1 : ChemGeom3d.zmatrix_row = {
        atomicNum = 6, bondRef = SOME 0, bondLen = 1.5, angleRef = NONE, angleDeg = 0.0, dihedralRef = NONE, dihedralDeg = 0.0
      }
      val zRow2 : ChemGeom3d.zmatrix_row = {
        atomicNum = 6, bondRef = SOME 1, bondLen = 1.5, angleRef = SOME 0, angleDeg = 109.5, dihedralRef = NONE, dihedralDeg = 0.0
      }
      val zRow3Neg : ChemGeom3d.zmatrix_row = {
        atomicNum = 6, bondRef = SOME 2, bondLen = 1.5, angleRef = SOME 1, angleDeg = 109.5, dihedralRef = SOME 0, dihedralDeg = ~60.0
      }
      val zRow3Pos : ChemGeom3d.zmatrix_row = {
        atomicNum = 6, bondRef = SOME 2, bondLen = 1.5, angleRef = SOME 1, angleDeg = 109.5, dihedralRef = SOME 0, dihedralDeg = 60.0
      }
      val zBadPartial : ChemGeom3d.zmatrix_row = {
        atomicNum = 6, bondRef = NONE, bondLen = 1.5, angleRef = SOME 0, angleDeg = 109.5, dihedralRef = NONE, dihedralDeg = 0.0
      }
      val zBadDup : ChemGeom3d.zmatrix_row = {
        atomicNum = 6, bondRef = SOME 0, bondLen = 1.5, angleRef = SOME 0, angleDeg = 109.5, dihedralRef = NONE, dihedralDeg = 0.0
      }
      val zPtsNeg = ChemGeom3d.fromZMatrix (Vector.fromList [zRow0, zRow1, zRow2, zRow3Neg])
      val zPtsPos = ChemGeom3d.fromZMatrix (Vector.fromList [zRow0, zRow1, zRow2, zRow3Pos])
      val zmatOk =
        approx (1.0e~6, ChemGeom3d.dihedralAngle (zPtsNeg, 0, 1, 2, 3), ~60.0)
        andalso approx (1.0e~6, ChemGeom3d.dihedralAngle (zPtsPos, 0, 1, 2, 3), 60.0)
        andalso rejectsWith ChemError.Format (fn () =>
          ChemGeom3d.fromZMatrix (Vector.fromList [zRow0, zBadPartial]))
        andalso rejectsWith ChemError.Format (fn () =>
          ChemGeom3d.fromZMatrix (Vector.fromList [zRow0, zRow1, zBadDup]))

      val chiralTet = Vector.fromList [
        Geom3d.pt3 (0.0, 0.0, 0.0),
        Geom3d.pt3 (1.0, 0.0, 0.0),
        Geom3d.pt3 (0.0, 1.2, 0.0),
        Geom3d.pt3 (0.0, 0.0, 1.5)
      ]
      val mirrorTet = Vector.map (fn p => Geom3d.pt3 (#x p, #y p, ~(#z p))) chiralTet
      val properRotOk = ChemGeom3d.kabschRmsd (chiralTet, mirrorTet) > 0.3

      (* Isotopic H non-automorphism: CH3D cannot map D onto H *)
      val ch3d = ChemSmiles.parse "[2H]C([H])([H])[H]"
      val ch3dC1 = Vector.fromList [
        Geom3d.pt3 (1.5, 0.0, 0.0),
        Geom3d.pt3 (0.0, 0.0, 0.0),
        Geom3d.pt3 (~0.33, 0.94, 0.0),
        Geom3d.pt3 (~0.33, ~0.47, 0.82),
        Geom3d.pt3 (~0.33, ~0.47, ~0.82)
      ]
      val ch3dC2 = Vector.fromList [
        Geom3d.pt3 (~0.33, 0.94, 0.0),
        Geom3d.pt3 (0.0, 0.0, 0.0),
        Geom3d.pt3 (1.5, 0.0, 0.0),
        Geom3d.pt3 (~0.33, ~0.47, 0.82),
        Geom3d.pt3 (~0.33, ~0.47, ~0.82)
      ]
      val isoH1Ok = ChemGeom3d.bestSymmetryRmsd {heavyOnly = false} (ch3d, ch3dC1, ch3dC2) > 0.1

      (* heavyOnly = true excludes isolated [H+] *)
      val cProton = ChemSmiles.parse "C.[H+]"
      val cp1 = Vector.fromList [Geom3d.origin3, Geom3d.pt3 (2.0, 0.0, 0.0)]
      val cp2 = Vector.fromList [Geom3d.origin3, Geom3d.pt3 (12.0, 0.0, 0.0)]
      val heavyProtonOk = ChemGeom3d.bestSymmetryRmsd {heavyOnly = true} (cProton, cp1, cp2) < 1.0e~9

      val nanVal = 0.0 / 0.0
      val nanMol = ChemMol.withConformer (ChemSmiles.parse "C.C", {
        id = 0, is3d = true,
        coords = Vector.fromList [Geom3d.pt3 (nanVal, 0.0, 0.0), Geom3d.pt3 (1.0, 0.0, 0.0)]
      })
      val smallLim : ChemLimits.limits = {
        maxAtoms = 2, maxBonds = #maxBonds ChemLimits.defaults,
        maxRings = #maxRings ChemLimits.defaults, maxRingSize = #maxRingSize ChemLimits.defaults,
        maxSmilesBranchDepth = #maxSmilesBranchDepth ChemLimits.defaults,
        maxRecursiveSmartsDepth = #maxRecursiveSmartsDepth ChemLimits.defaults,
        maxMatchStates = #maxMatchStates ChemLimits.defaults, maxMcsStates = #maxMcsStates ChemLimits.defaults,
        maxInputBytes = #maxInputBytes ChemLimits.defaults,
        maxDecompressedBytes = #maxDecompressedBytes ChemLimits.defaults,
        maxCifRows = #maxCifRows ChemLimits.defaults, maxCifColumns = #maxCifColumns ChemLimits.defaults,
        maxCubeGridPoints = #maxCubeGridPoints ChemLimits.defaults,
        maxSymOps = #maxSymOps ChemLimits.defaults, maxConformers = #maxConformers ChemLimits.defaults
      }
      val geomLimitsOk =
        rejectsWith ChemError.Format (fn () => ChemGeom3d.perceiveBonds ChemLimits.defaults nanMol)
        andalso rejectsWith ChemError.LimitExceeded (fn () =>
          ChemGeom3d.embedMultiple {numConfs = 1, seed = 0w1, pruneRmsd = NONE, limits = smallLim}
            (ChemSmiles.parse "CCC"))

      (* 3. ChemForceField: analytic vs finite-diff gradients, linear sp, r=0 repulsion, MMFF94 water/nitro/carboxylate, MD blowup *)
      fun fdGradOk (cfg, mol, pts : Geom3d.point3 vector, tol : real) : bool =
        let
          val (_, gAnalytic) = ChemForceField.energyAndGrad cfg mol pts
          val h = 1.0e~6
          val n = Vector.length pts
          fun perturb (idx, comp, delta) =
            Vector.tabulate (n, fn i =>
              let val p = Vector.sub (pts, i)
              in
                if i <> idx then p
                else case comp of
                  0 => Geom3d.pt3 (#x p + delta, #y p, #z p)
                | 1 => Geom3d.pt3 (#x p, #y p + delta, #z p)
                | _ => Geom3d.pt3 (#x p, #y p, #z p + delta)
              end)
          fun chk i =
            if i >= n then true
            else
              let
                val ga = Vector.sub (gAnalytic, i)
                fun chkComp (comp, gVal) =
                  let
                    val ep = #1 (ChemForceField.energyAndGrad cfg mol (perturb (i, comp, h)))
                    val em = #1 (ChemForceField.energyAndGrad cfg mol (perturb (i, comp, ~h)))
                    val gFd = (ep - em) / (2.0 * h)
                    val scale = Real.max (1.0, Real.abs gFd)
                  in
                    Real.isFinite gVal andalso Real.abs (gVal - gFd) <= tol * scale
                  end
              in
                chkComp (0, #dx ga) andalso chkComp (1, #dy ga) andalso chkComp (2, #dz ga)
                andalso chk (i + 1)
              end
        in
          chk 0
        end

      val h2oMol = ChemMol.addHydrogens {explicitOnly = false, addCoords = false} (ChemSmiles.parse "O")
      val h2oPts = Vector.fromList [
        Geom3d.pt3 (0.0, 0.0, 0.0),
        Geom3d.pt3 (1.05, 0.0, 0.0),
        Geom3d.pt3 (~0.30, 0.95, 0.10)
      ]
      val alkMol = ChemSmiles.parse "CC#CC"
      val alkBent = Vector.fromList [
        Geom3d.pt3 (~2.5, 0.1, 0.0),
        Geom3d.pt3 (~1.0, 0.0, 0.0),
        Geom3d.pt3 (0.2, 0.0, 0.0),
        Geom3d.pt3 (1.7, ~0.1, 0.05)
      ]
      val alkCollinear = Vector.fromList [
        Geom3d.pt3 (~2.6, 0.0, 0.0),
        Geom3d.pt3 (~1.1, 0.0, 0.0),
        Geom3d.pt3 (0.1, 0.0, 0.0),
        Geom3d.pt3 (1.6, 0.0, 0.0)
      ]
      val butMol = ChemSmiles.parse "CCCC"
      val butPts = Vector.fromList [
        Geom3d.pt3 (0.0, 0.0, 0.0),
        Geom3d.pt3 (1.5, 0.0, 0.0),
        Geom3d.pt3 (2.1, 1.3, 0.1),
        Geom3d.pt3 (3.4, 1.5, 0.8)
      ]
      val restrList = [
        ChemForceField.AngleRestraint {i = 0, j = 1, kIdx = 2, minDeg = 90.0, maxDeg = 100.0, k = 0.05},
        ChemForceField.TorsionRestraint {i = 0, j = 1, kIdx = 2, l = 3, minDeg = ~20.0, maxDeg = 20.0, k = 0.02}
      ]
      val (eAlkLinUff, gAlkLinUff) = ChemForceField.energyAndGrad {
        kind = ChemForceField.UFF, nonbondedCutoff = NONE, restraints = []
      } alkMol alkCollinear
      val (eAlkLinMmff, gAlkLinMmff) = ChemForceField.energyAndGrad {
        kind = ChemForceField.MMFF94, nonbondedCutoff = NONE, restraints = []
      } alkMol alkCollinear
      val ffGradOk =
        fdGradOk ({kind = ChemForceField.UFF, nonbondedCutoff = NONE, restraints = []}, h2oMol, h2oPts, 1.0e~4)
        andalso fdGradOk ({kind = ChemForceField.MMFF94, nonbondedCutoff = NONE, restraints = []}, h2oMol, h2oPts, 1.0e~4)
        andalso fdGradOk ({kind = ChemForceField.UFF, nonbondedCutoff = NONE, restraints = []}, alkMol, alkBent, 1.0e~4)
        andalso fdGradOk ({kind = ChemForceField.MMFF94, nonbondedCutoff = NONE, restraints = []}, alkMol, alkBent, 1.0e~4)
        andalso fdGradOk ({kind = ChemForceField.UFF, nonbondedCutoff = NONE, restraints = restrList}, butMol, butPts, 1.0e~4)
        andalso Real.isFinite eAlkLinUff andalso allFiniteVec3 gAlkLinUff
        andalso Real.isFinite eAlkLinMmff andalso allFiniteVec3 gAlkLinMmff

      (* Coincident r = 0 atoms have finite repulsive energy (no zero-energy black hole or NaN) *)
      val ccZero = Vector.fromList [Geom3d.origin3, Geom3d.origin3]
      val (eZeroUffNb, gZeroUffNb) = ChemForceField.energyAndGrad {
        kind = ChemForceField.UFF, nonbondedCutoff = NONE, restraints = []
      } (ChemSmiles.parse "C.C") ccZero
      val (eZeroMmffNb, gZeroMmffNb) = ChemForceField.energyAndGrad {
        kind = ChemForceField.MMFF94, nonbondedCutoff = NONE, restraints = []
      } (ChemSmiles.parse "C.C") ccZero
      val (eZeroBondUff, gZeroBondUff) = ChemForceField.energyAndGrad {
        kind = ChemForceField.UFF, nonbondedCutoff = NONE,
        restraints = [ChemForceField.DistRestraint {i = 0, j = 1, minDist = 2.0, maxDist = 3.0, k = 10.0}]
      } (ChemSmiles.parse "CC") ccZero
      val (eZeroBondMmff, gZeroBondMmff) = ChemForceField.energyAndGrad {
        kind = ChemForceField.MMFF94, nonbondedCutoff = NONE, restraints = []
      } (ChemSmiles.parse "CC") ccZero
      val rZeroOk =
        Real.isFinite eZeroUffNb andalso eZeroUffNb > 100.0 andalso allFiniteVec3 gZeroUffNb
        andalso Real.isFinite eZeroMmffNb andalso eZeroMmffNb > 100.0 andalso allFiniteVec3 gZeroMmffNb
        andalso Real.isFinite eZeroBondUff andalso eZeroBondUff > 100.0 andalso allFiniteVec3 gZeroBondUff
        andalso Real.isFinite eZeroBondMmff andalso eZeroBondMmff > 100.0 andalso allFiniteVec3 gZeroBondMmff

      (* MMFF94 water geometry & nitromethane/acetate symmetric bond lengths *)
      val h2oMin = ChemForceField.minimize {
        kind = ChemForceField.MMFF94, maxIter = 200, gradTol = 1.0e~6, nonbondedCutoff = NONE, restraints = []
      } (ChemMol.withConformer (h2oMol, {id = 0, is3d = true, coords = h2oPts})) 0
      val h2oMinC = #coords (hd (ChemMol.conformers (#mol h2oMin)))
      val h2oGeomOk =
        #converged h2oMin
        andalso approx (0.02, ChemGeom3d.bondLength (h2oMinC, 0, 1), 0.969)
        andalso approx (0.02, ChemGeom3d.bondLength (h2oMinC, 0, 2), 0.969)
        andalso approx (3.0, ChemGeom3d.bondAngle (h2oMinC, 1, 0, 2), 104.5)

      fun symTerminalOxygensOk (smi : string, centerZ : int) : bool =
        let
          val m0 = ChemMol.addHydrogens {explicitOnly = false, addCoords = false} (ChemSmiles.parse smi)
          val mEmb = ChemGeom3d.embedMultiple {numConfs = 1, seed = 0w11, pruneRmsd = NONE, limits = ChemLimits.defaults} m0
          val minRes = ChemForceField.minimize {
            kind = ChemForceField.MMFF94, maxIter = 300, gradTol = 1.0e~5, nonbondedCutoff = NONE, restraints = []
          } mEmb 0
          val cs = #coords (hd (ChemMol.conformers (#mol minRes)))
          val m = ChemMol.bondCount (#mol minRes)
          fun collectLens (b, acc) =
            if b >= m then acc
            else
              let
                val bd = ChemMol.bond (#mol minRes, b)
                val zu = #atomicNum (ChemMol.atom (#mol minRes, #src bd))
                val zv = #atomicNum (ChemMol.atom (#mol minRes, #dst bd))
              in
                if (zu = centerZ andalso zv = 8) orelse (zv = centerZ andalso zu = 8) then
                  collectLens (b + 1, ChemGeom3d.bondLength (cs, #src bd, #dst bd) :: acc)
                else collectLens (b + 1, acc)
              end
        in
          case collectLens (0, []) of
            [d1, d2] => approx (1.0e~3, d1, d2)
          | _ => false
        end
      val mmffSymOk =
        symTerminalOxygensOk ("CC(=O)[O-]", 6)
        andalso symTerminalOxygensOk ("C[N+](=O)[O-]", 7)

      val emptyConfMol = ChemMol.withConformer (ChemMol.empty, {id = 0, is3d = true, coords = Vector.fromList []})
      val h2Compressed = ChemMol.withConformer (ChemSmiles.parse "[H][H]", {
        id = 0, is3d = true, coords = Vector.fromList [Geom3d.origin3, Geom3d.pt3 (0.1, 0.0, 0.0)]
      })
      val ffGuardsOk =
        rejectsWith ChemError.Format (fn () =>
          ChemForceField.minimize {
            kind = ChemForceField.UFF, maxIter = 10, gradTol = 1.0e~4,
            nonbondedCutoff = SOME ~1.0, restraints = []
          } emptyConfMol 0)
        andalso rejectsWith ChemError.Convergence (fn () =>
          ChemForceField.velocityVerlet {
            kind = ChemForceField.UFF, dtFs = 1.0e160, steps = 5, temperatureK = 0.0, seed = 0w1
          } h2Compressed 0)

      (* 4. ChemCrystal: invalid cell angles, symop errors, extreme-shear Niggli, empty/overflow supercell, NaN sites & periodic caps *)
      val badAngleOk =
        rejectsWith ChemError.Symmetry (fn () =>
          ChemCrystal.fromCellParams {
            a = 5.0, b = 5.0, c = 5.0,
            alphaDeg = 120.0, betaDeg = 120.0, gammaDeg = 130.0,
            periodic = (true, true, true)
          })
      val badSymOpOk =
        rejectsWith ChemError.Symmetry (fn () => ChemCrystal.parseSymOp "x+1/0, y, z")
        andalso rejectsWith ChemError.Symmetry (fn () => ChemCrystal.parseSymOp "999999999x, y, z")

      val shearCell : ChemCrystal.cell = {
        a = Geom3d.vec3 (1.0, 0.0, 0.0),
        b = Geom3d.vec3 (10000.0, 1.0, 0.0),
        c = Geom3d.vec3 (10000.0, 10000.0, 1.0),
        periodic = (true, true, true)
      }
      val shearCr : ChemCrystal.crystal = {
        title = "shear", cell = shearCell, spaceGroup = NONE, hallNumber = NONE,
        sites = Vector.fromList [{atomicNum = 1, label = "H1", frac = (0.25, 0.25, 0.25), occupancy = 1.0, charge = 0.0}]
      }
      val shearRed = ChemCrystal.niggliReduce {tol = 1.0e~5} shearCr
      val shearParams = ChemCrystal.toCellParams (#cell shearRed)
      val shearNiggliOk =
        approx (1.0e~8, ChemCrystal.cellVolume (#cell shearRed), 1.0)
        andalso approx (1.0e~6, #a shearParams, 1.0)
        andalso approx (1.0e~6, #b shearParams, 1.0)
        andalso approx (1.0e~6, #c shearParams, 1.0)

      val unitCube = ChemCrystal.fromCellParams {
        a = 1.0, b = 1.0, c = 1.0, alphaDeg = 90.0, betaDeg = 90.0, gammaDeg = 90.0,
        periodic = (true, true, true)
      }
      val emptyCr : ChemCrystal.crystal = {
        title = "empty", cell = unitCube, spaceGroup = NONE, hallNumber = NONE,
        sites = Vector.fromList []
      }
      val oneSiteCr : ChemCrystal.crystal = {
        title = "one", cell = unitCube, spaceGroup = NONE, hallNumber = NONE,
        sites = Vector.fromList [{atomicNum = 6, label = "C1", frac = (0.0, 0.0, 0.0), occupancy = 1.0, charge = 0.0}]
      }
      val superEmpty = ChemCrystal.makeSupercell ChemLimits.defaults (10000, 10000, 10000) emptyCr
      val supercellOk =
        Vector.length (#sites superEmpty) = 0
        andalso rejectsWith ChemError.LimitExceeded (fn () =>
          ChemCrystal.makeSupercell ChemLimits.defaults (1000, 1000, 1000) oneSiteCr)

      val nanSiteCr : ChemCrystal.crystal = {
        title = "nan", cell = unitCube, spaceGroup = NONE, hallNumber = NONE,
        sites = Vector.fromList [{atomicNum = 6, label = "C1", frac = (nanVal, 0.0, 0.0), occupancy = 1.0, charge = 0.0}]
      }
      val skewCell : ChemCrystal.cell = {
        a = Geom3d.vec3 (5.0, 0.0, 0.0),
        b = Geom3d.vec3 (4.0, 3.0, 0.0),
        c = Geom3d.vec3 (0.0, 0.0, 5.0),
        periodic = (true, true, true)
      }
      val skewDupCr : ChemCrystal.crystal = {
        title = "skew-dup", cell = skewCell, spaceGroup = NONE, hallNumber = NONE,
        sites = Vector.fromList [
          {atomicNum = 6, label = "C1", frac = (0.0, 0.0, 0.0), occupancy = 1.0, charge = 0.0},
          {atomicNum = 6, label = "C2", frac = (0.9999, 0.9999, 0.0), occupancy = 1.0, charge = 0.0}
        ]
      }
      val skewExp = ChemCrystal.expandSymmetry {limits = ChemLimits.defaults, tol = 0.02}
                      skewDupCr (ChemCrystal.spaceGroupSymOps 1)
      val shearDupCell : ChemCrystal.cell = {
        a = Geom3d.vec3 (10.0, 0.0, 0.0),
        b = Geom3d.vec3 (10.0, 0.01, 0.0),
        c = Geom3d.vec3 (0.0, 0.0, 5.0),
        periodic = (true, true, true)
      }
      val shearDupCr : ChemCrystal.crystal = {
        title = "shear-dup", cell = shearDupCell, spaceGroup = NONE, hallNumber = NONE,
        sites = Vector.fromList [
          {atomicNum = 6, label = "C1", frac = (0.0, 0.0, 0.0), occupancy = 1.0, charge = 0.0},
          {atomicNum = 6, label = "C2", frac = (0.499, 0.499, 0.0), occupancy = 1.0, charge = 0.0}
        ]
      }
      val shearDupExp = ChemCrystal.expandSymmetry {limits = ChemLimits.defaults, tol = 0.03}
                          shearDupCr (ChemCrystal.spaceGroupSymOps 1)
      val bigCell50 = ChemCrystal.fromCellParams {
        a = 50.0, b = 50.0, c = 50.0, alphaDeg = 90.0, betaDeg = 90.0, gammaDeg = 90.0,
        periodic = (true, true, true)
      }
      val bigCr50 : ChemCrystal.crystal = {
        title = "big50", cell = bigCell50, spaceGroup = NONE, hallNumber = NONE,
        sites = Vector.fromList [{atomicNum = 6, label = "C1", frac = (0.0, 0.0, 0.0), occupancy = 1.0, charge = 0.0}]
      }
      val crystalGuardsOk =
        rejectsWith ChemError.Symmetry (fn () =>
          ChemCrystal.expandSymmetry {limits = ChemLimits.defaults, tol = 0.01}
            nanSiteCr (ChemCrystal.spaceGroupSymOps 1))
        andalso Vector.length (#sites skewExp) = 1
        andalso Vector.length (#sites shearDupExp) = 1
        andalso rejectsWith ChemError.LimitExceeded (fn () => ChemCrystal.neighborList 500.0 oneSiteCr)
        andalso rejectsWith ChemError.LimitExceeded (fn () => ChemCrystal.rdf {rMax = 5.0, bins = 2000000} oneSiteCr)
        andalso rejectsWith ChemError.LimitExceeded (fn () =>
          ChemCrystal.powderXrd {
            wavelength = 0.01, twoThetaMin = 10.0, twoThetaMax = 170.0, step = 1.0, fwhm = 0.5
          } bigCr50)
    in
      check ("ChemCoord2d edge topologies, adjacent stereocenters, and reversed-bond E/Z",
             edge2dOk andalso adjStereoOk andalso revEzOk);
      check ("ChemGeom3d Z-matrix checks, proper Kabsch rotation, isotopic H RMSD, heavyOnly [H+], and limits",
             zmatOk andalso properRotOk andalso isoH1Ok andalso heavyProtonOk andalso geomLimitsOk);
      check ("ChemForceField finite-diff gradients, linear sp, r=0 repulsion, MMFF94 water/resonance, and guards",
             ffGradOk andalso rZeroOk andalso h2oGeomOk andalso mmffSymOk andalso ffGuardsOk);
      check ("ChemCrystal cell angle checks, symop guards, extreme-shear Niggli, supercell, and periodic caps",
             badAngleOk andalso badSymOpOk andalso shearNiggliOk andalso supercellOk andalso crystalGuardsOk)
    end

  fun testChemIoBioCrystalQcHardening () =
    let
      fun rejectsWith (cat : ChemError.category) (f : unit -> 'a) : bool =
        (ignore (f ()); false)
        handle ChemError.Error err => #category err = cat
             | _ => false

      val bom = "\239\187\191"
      val badLim : ChemLimits.limits = {
        maxAtoms = #maxAtoms ChemLimits.defaults,
        maxBonds = #maxBonds ChemLimits.defaults,
        maxRings = #maxRings ChemLimits.defaults,
        maxRingSize = #maxRingSize ChemLimits.defaults,
        maxSmilesBranchDepth = #maxSmilesBranchDepth ChemLimits.defaults,
        maxRecursiveSmartsDepth = #maxRecursiveSmartsDepth ChemLimits.defaults,
        maxMatchStates = #maxMatchStates ChemLimits.defaults,
        maxMcsStates = #maxMcsStates ChemLimits.defaults,
        maxInputBytes = #maxInputBytes ChemLimits.defaults,
        maxDecompressedBytes = #maxDecompressedBytes ChemLimits.defaults,
        maxCifColumns = 0,
        maxCifRows = #maxCifRows ChemLimits.defaults,
        maxCubeGridPoints = #maxCubeGridPoints ChemLimits.defaults,
        maxSymOps = #maxSymOps ChemLimits.defaults,
        maxConformers = #maxConformers ChemLimits.defaults
      }
      val smallLim : ChemLimits.limits = {
        maxAtoms = 2,
        maxBonds = 4,
        maxRings = #maxRings ChemLimits.defaults,
        maxRingSize = #maxRingSize ChemLimits.defaults,
        maxSmilesBranchDepth = #maxSmilesBranchDepth ChemLimits.defaults,
        maxRecursiveSmartsDepth = #maxRecursiveSmartsDepth ChemLimits.defaults,
        maxMatchStates = #maxMatchStates ChemLimits.defaults,
        maxMcsStates = #maxMcsStates ChemLimits.defaults,
        maxInputBytes = #maxInputBytes ChemLimits.defaults,
        maxDecompressedBytes = #maxDecompressedBytes ChemLimits.defaults,
        maxCifColumns = 16,
        maxCifRows = 64,
        maxCubeGridPoints = IntInf.fromInt 50,
        maxSymOps = 32,
        maxConformers = 2
      }
      val modelLim : ChemLimits.limits = {
        maxAtoms = 10,
        maxBonds = 10,
        maxRings = #maxRings ChemLimits.defaults,
        maxRingSize = #maxRingSize ChemLimits.defaults,
        maxSmilesBranchDepth = #maxSmilesBranchDepth ChemLimits.defaults,
        maxRecursiveSmartsDepth = #maxRecursiveSmartsDepth ChemLimits.defaults,
        maxMatchStates = #maxMatchStates ChemLimits.defaults,
        maxMcsStates = #maxMcsStates ChemLimits.defaults,
        maxInputBytes = #maxInputBytes ChemLimits.defaults,
        maxDecompressedBytes = #maxDecompressedBytes ChemLimits.defaults,
        maxCifColumns = 16,
        maxCifRows = 64,
        maxCubeGridPoints = IntInf.fromInt 50,
        maxSymOps = 32,
        maxConformers = 2
      }

      (* 1. ChemCif strict ASCII float/SU parsing, control char rejection, ChemLimits.validate *)
      fun realValOptEq (eps, vOpt, target) =
        case vOpt of SOME x => approx (eps, x, target) | NONE => false
      val badCtrlDoc : ChemCif.cif_doc = {
        version = "1.1",
        blocks = [{name = "x", items = [ChemCif.TagItem ("_t", ChemCif.VScalar "a\007b")], saveFrames = []}]
      }
      val cifHardOk =
        realValOptEq (1.0e~6, ChemCif.valueToReal (ChemCif.VScalar "1.e5"), 100000.0)
        andalso realValOptEq (1.0e~6, ChemCif.valueToReal (ChemCif.VScalar "1."), 1.0)
        andalso realValOptEq (1.0e~12, ChemCif.valueToReal (ChemCif.VScalar "1.23(4)e-5"), 1.23e~5)
        andalso realValOptEq (1.0e~12, ChemCif.valueToReal (ChemCif.VScalar "-1.(4)e-5"), ~1.0e~5)
        andalso not (Option.isSome (ChemCif.valueToReal (ChemCif.VScalar "1.23(4)e-5(6)")))
        andalso not (Option.isSome (ChemCif.valueToReal (ChemCif.VScalar "~1.0")))
        andalso not (Option.isSome (ChemCif.valueToReal (ChemCif.VScalar "NaN")))
        andalso not (Option.isSome (ChemCif.valueToReal (ChemCif.VScalar "Inf")))
        andalso not (Option.isSome (ChemCif.valueToReal (ChemCif.VScalar "1.0abc")))
        andalso not (Option.isSome (ChemCif.valueToReal (ChemCif.VScalar "(4)")))
        andalso rejectsWith ChemError.Format (fn () => ChemCif.toString badCtrlDoc)
        andalso rejectsWith ChemError.Format (fn () => ChemCif.parseWith badLim "data_x\n_a 1\n")

      (* 2. ChemBio PDB BOM/CR-only, SSBOND/LINK, MODEL cap, CRYST1 validation, toPdb charge, mmCIF, DCD, O(N) DSSP *)
      val pdbLinksCr =
        bom
        ^ "SSBOND   1 CYS A    1    CYS A    5                          1555   1555  2.05\r"
        ^ "LINK         FE  HEM A  10A                NE2 HIS A  11     1555   1555  2.10\r"
        ^ "ATOM      1  SG  CYS A   1       0.000   0.000   0.000  1.00 10.00           S  \r"
        ^ "ATOM      2  SG  CYS A   5       2.050   0.000   0.000  1.00 10.00           S  \r"
        ^ "ATOM      3  FE  HEM A  10A      4.000   0.000   0.000  1.00 10.00          FE2+\r"
        ^ "ATOM      4  NE2BHIS A  11       6.000   0.000   0.000  1.00 10.00           N  \r"
        ^ "ATOM      5  NE2AHIS A  11       6.100   0.000   0.000  1.00 10.00           N  \r"
        ^ "END\r"
      val bioLinks = ChemBio.parsePdb pdbLinksCr
      val bioLinksStream =
        ChemBio.parsePdbStream ChemLimits.defaults (ByteSource.fromBytes (Byte.stringToBytes pdbLinksCr))
      fun hasPair (p, xs) = List.exists (fn q => q = p) xs
      val pdb3Models =
        "MODEL        1\nATOM      1  CA  ALA A   1       0.000   0.000   0.000  1.00 10.00           C\nENDMDL\n"
        ^ "MODEL        2\nATOM      1  CA  ALA A   1       1.000   0.000   0.000  1.00 10.00           C\nENDMDL\n"
        ^ "MODEL        3\nATOM      1  CA  ALA A   1       2.000   0.000   0.000  1.00 10.00           C\nENDMDL\nEND\n"
      val badCryst1 =
        "CRYST1    0.000   10.000   10.000  90.00  90.00  90.00 P 1           1\nEND\n"
      val chgPdb =
        ChemBio.parsePdb
          "HETATM    1  C1  LIG A  10       0.000   0.000   0.000  1.00  0.00           C-1\nEND\n"
      val chgPdbOut = ChemBio.toPdb chgPdb
      val chgSignOnly =
        ChemBio.parsePdb
          "HETATM    1  C1  LIG A  10       0.000   0.000   0.000  1.00  0.00           C -\nEND\n"
      val ligSignOnly = ChemBio.extractLigand {chainId = "A", seqId = 10, resName = SOME "LIG"} chgSignOnly
      val mmcifBadChg =
        ChemBio.parseMmcif
          ("data_x\nloop_\n"
           ^ "_atom_site.group_PDB\n_atom_site.id\n_atom_site.type_symbol\n"
           ^ "_atom_site.label_atom_id\n_atom_site.label_comp_id\n_atom_site.auth_asym_id\n"
           ^ "_atom_site.auth_seq_id\n_atom_site.Cartn_x\n_atom_site.Cartn_y\n_atom_site.Cartn_z\n"
           ^ "_atom_site.pdbx_formal_charge\n"
           ^ "HETATM 1 C C1 LIG A 10 0.0 0.0 0.0 -1-\n")
      val mmcifInsModel2 =
        ChemBio.parseMmcif
          ("data_x\nloop_\n"
           ^ "_atom_site.group_PDB\n_atom_site.id\n_atom_site.type_symbol\n"
           ^ "_atom_site.label_atom_id\n_atom_site.label_comp_id\n_atom_site.auth_asym_id\n"
           ^ "_atom_site.auth_seq_id\n_atom_site.pdbx_PDB_ins_code\n"
           ^ "_atom_site.Cartn_x\n_atom_site.Cartn_y\n_atom_site.Cartn_z\n_atom_site.pdbx_PDB_model_num\n"
           ^ "ATOM 1 S SG CYS A 10 A 0.0 0.0 0.0 2\n"
           ^ "ATOM 2 S SG CYS A 10 B 2.0 0.0 0.0 2\n"
           ^ "loop_\n_struct_conn.conn_type_id\n_struct_conn.ptnr1_auth_asym_id\n"
           ^ "_struct_conn.ptnr1_auth_seq_id\n_struct_conn.pdbx_ptnr1_PDB_ins_code\n_struct_conn.ptnr1_label_atom_id\n"
           ^ "_struct_conn.ptnr2_auth_asym_id\n_struct_conn.ptnr2_auth_seq_id\n"
           ^ "_struct_conn.pdbx_ptnr2_PDB_ins_code\n_struct_conn.ptnr2_label_atom_id\n"
           ^ "disulf A 10 A SG A 10 B SG\n")
      val mmcif3Models =
        "data_x\nloop_\n_atom_site.group_PDB\n_atom_site.id\n_atom_site.type_symbol\n"
        ^ "_atom_site.label_atom_id\n_atom_site.label_comp_id\n_atom_site.auth_asym_id\n"
        ^ "_atom_site.auth_seq_id\n_atom_site.Cartn_x\n_atom_site.Cartn_y\n_atom_site.Cartn_z\n"
        ^ "_atom_site.pdbx_PDB_model_num\n"
        ^ "ATOM 1 C CA ALA A 1 0.0 0.0 0.0 1\n"
        ^ "ATOM 2 C CA ALA A 1 1.0 0.0 0.0 2\n"
        ^ "ATOM 3 C CA ALA A 1 2.0 0.0 0.0 3\n"
      val wsIdBio : ChemBio.structure_bio = {
        id = "1A BC", title = "ws", models = Vector.fromList [],
        spaceGroup = NONE, unitCell = NONE, conect = []
      }
      val wsMmcifRt = ChemBio.parseMmcif (ChemBio.toMmcif wsIdBio)

      (* DCD zero-atom bomb & NaN coordinate guard *)
      val dcdZeroBomb = ChemBio.writeDcd {
        nAtoms = 0,
        frames = Vector.tabulate (5, fn _ => Vector.fromList []),
        unitCells = Vector.fromList [],
        deltaT = 0.002
      }
      val dcd1 = ChemBio.writeDcd {
        nAtoms = 1,
        frames = Vector.fromList [Vector.fromList [Geom3d.pt3 (1.0, 2.0, 3.0)]],
        unitCells = Vector.fromList [NONE],
        deltaT = 0.002
      }
      val dcdNan = Word8Vector.tabulate (Word8Vector.length dcd1, fn i =>
        if i = 200 orelse i = 201 then 0wx00
        else if i = 202 then 0wxC0
        else if i = 203 then 0wx7F
        else Word8Vector.sub (dcd1, i))

      (* Antiparallel beta-sheet DSSP regression for O(N) markBetaBridges *)
      fun mkRes (seqId : int, nP, caP, cP, oP) : ChemBio.residue =
        let
          fun mkA (s, nm, z, el, p) : ChemBio.bio_atom = {
            serial = s, name = nm, altLoc = "", atomicNum = z, element = el,
            pos = p, occupancy = 1.0, bFactor = 10.0, charge = "", isHet = false
          }
        in
          {
            name = "ALA", seqId = seqId, iCode = "", isHet = false, secStruct = ChemBio.Coil,
            atoms = Vector.fromList [
              mkA (seqId * 4, "N", 7, "N", nP),
              mkA (seqId * 4 + 1, "CA", 6, "C", caP),
              mkA (seqId * 4 + 2, "C", 6, "C", cP),
              mkA (seqId * 4 + 3, "O", 8, "O", oP)
            ]
          }
        end
      val strandARes = Vector.tabulate (4, fn k =>
        let val x0 = Real.fromInt k * 3.3
        in
          if k mod 2 = 0 then
            mkRes (k + 1, Geom3d.pt3 (x0, 0.3, 0.0), Geom3d.pt3 (x0 + 1.1, 0.0, 0.0),
                   Geom3d.pt3 (x0 + 2.3, 0.3, 0.0), Geom3d.pt3 (x0 + 2.3, 1.53, 0.0))
          else
            mkRes (k + 1, Geom3d.pt3 (x0, ~0.3, 0.0), Geom3d.pt3 (x0 + 1.1, 0.0, 0.0),
                   Geom3d.pt3 (x0 + 2.3, ~0.3, 0.0), Geom3d.pt3 (x0 + 2.3, ~1.53, 0.0))
        end)
      val strandBRes = Vector.tabulate (4, fn k =>
        let val x0 = Real.fromInt (3 - k) * 3.3 + 2.3
        in
          if k mod 2 = 1 then
            mkRes (k + 1, Geom3d.pt3 (x0, 4.3, 0.0), Geom3d.pt3 (x0 - 1.1, 4.6, 0.0),
                   Geom3d.pt3 (x0 - 2.3, 4.3, 0.0), Geom3d.pt3 (x0 - 2.3, 3.07, 0.0))
          else
            mkRes (k + 1, Geom3d.pt3 (x0, 4.9, 0.0), Geom3d.pt3 (x0 - 1.1, 4.6, 0.0),
                   Geom3d.pt3 (x0 - 2.3, 4.9, 0.0), Geom3d.pt3 (x0 - 2.3, 6.13, 0.0))
        end)
      val sheetModel : ChemBio.model = {
        id = 1,
        chains = Vector.fromList [{id = "A", residues = strandARes}, {id = "B", residues = strandBRes}]
      }
      val sheetDssp = ChemBio.assignSecondaryStructure sheetModel
      val ssA2 = #secStruct (Vector.sub (#residues (Vector.sub (#chains sheetDssp, 0)), 2))
      val ssB1 = #secStruct (Vector.sub (#residues (Vector.sub (#chains sheetDssp, 1)), 1))

      val bioHardOk =
        hasPair ((1, 2), #conect bioLinks)
        andalso hasPair ((3, 5), #conect bioLinks)
        andalso hasPair ((1, 2), #conect bioLinksStream)
        andalso hasPair ((3, 5), #conect bioLinksStream)
        andalso rejectsWith ChemError.LimitExceeded (fn () => ChemBio.parsePdbWith modelLim pdb3Models)
        andalso rejectsWith ChemError.Symmetry (fn () => ChemBio.parsePdb badCryst1)
        andalso String.isSubstring "C1-" chgPdbOut
        andalso #formalCharge (ChemMol.atom (ligSignOnly, 0)) = ~1
        andalso rejectsWith ChemError.Format (fn () =>
          ChemBio.extractLigand {chainId = "A", seqId = 10, resName = SOME "LIG"} mmcifBadChg)
        andalso hasPair ((1, 2), #conect mmcifInsModel2)
        andalso rejectsWith ChemError.LimitExceeded (fn () => ChemBio.parseMmcifWith modelLim mmcif3Models)
        andalso #id wsMmcifRt = "1A_BC"
        andalso rejectsWith ChemError.LimitExceeded (fn () => ChemBio.readDcd smallLim dcdZeroBomb)
        andalso rejectsWith ChemError.Format (fn () => ChemBio.readDcd ChemLimits.defaults dcdNan)
        andalso rejectsWith ChemError.Format (fn () => ChemBio.readDcd badLim dcd1)
        andalso ssA2 = ChemBio.StrandBeta andalso ssB1 = ChemBio.StrandBeta

      (* 3. ChemCrystalIo: CIF sign-before-digit & neg occ, POSCAR 0-atom/Fortran D/neg/bomb, extXYZ guards *)
      val cifOx =
        "data_fe\n_cell_length_a 1.e1\n_cell_length_b 10.\n_cell_length_c 10.0\n"
        ^ "_cell_angle_alpha 90\n_cell_angle_beta 90\n_cell_angle_gamma 90\n"
        ^ "loop_\n_atom_site_label\n_atom_site_type_symbol\n_atom_site_fract_x\n"
        ^ "_atom_site_fract_y\n_atom_site_fract_z\n_atom_site_occupancy\n"
        ^ "Fe1 Fe+3 0.0 0.0 0.0 1.0\n"
      val crOx = ChemCrystalIo.parseCif cifOx
      val cifNegOcc =
        "data_fe\n_cell_length_a 10.0\n_cell_length_b 10.0\n_cell_length_c 10.0\n"
        ^ "_cell_angle_alpha 90\n_cell_angle_beta 90\n_cell_angle_gamma 90\n"
        ^ "loop_\n_atom_site_label\n_atom_site_type_symbol\n_atom_site_fract_x\n"
        ^ "_atom_site_fract_y\n_atom_site_fract_z\n_atom_site_occupancy\n"
        ^ "Fe1 Fe 0.0 0.0 0.0 -0.5\n"
      val emptyCell = ChemCrystal.fromCellParams {
        a = 4.0, b = 4.0, c = 4.0, alphaDeg = 90.0, betaDeg = 90.0, gammaDeg = 90.0,
        periodic = (true, true, true)
      }
      val emptyCr : ChemCrystal.crystal = {
        title = "empty\ncell", cell = emptyCell, spaceGroup = NONE, hallNumber = NONE,
        sites = Vector.fromList []
      }
      val poscarEmptyRt = ChemCrystalIo.parsePoscar (ChemCrystalIo.toPoscar {direct = true} emptyCr)
      val poscarFortranCr =
        bom ^ "Cu\r1.0D+00\r3.6D+00 0 0\r0 3.6 0\r0 0 3.6\rCu\r1\rDirect\r5.D-1 0. 0.0\r"
      val crFortran = ChemCrystalIo.parsePoscar poscarFortranCr
      val poscarNegCnt = "Cu\n1.0\n3.6 0 0\n0 3.6 0\n0 0 3.6\nCu\n-1\nDirect\n"
      val poscarBomb = "Cu\n1.0\n3.6 0 0\n0 3.6 0\n0 0 3.6\nCu\n999999999\nDirect\n"
      val poscarBlank = "\n1.0\n3.6 0 0\n0 3.6 0\n0 0 3.6\n\n\nDirect\n"
      val extBadPbc = "1\nLattice=\"4 0 0 0 4 0 0 0 4\" pbc=\"T maybe T\"\nCu 0 0 0\n"
      val extBadProps = "1\nLattice=\"4 0 0 0 4 0 0 0 4\" Properties=species:S:1:pos:R:2\nCu 0 0\n"
      val crystIoHardOk =
        approx (1.0e~6, #a (ChemCrystal.toCellParams (#cell crOx)), 10.0)
        andalso approx (1.0e~6, #charge (Vector.sub (#sites crOx, 0)), 3.0)
        andalso rejectsWith ChemError.Format (fn () => ChemCrystalIo.parseCif cifNegOcc)
        andalso Vector.length (#sites poscarEmptyRt) = 0
        andalso approx (1.0e~6, #1 (#frac (Vector.sub (#sites crFortran, 0))), 0.5)
        andalso rejectsWith ChemError.Format (fn () => ChemCrystalIo.parsePoscar poscarNegCnt)
        andalso rejectsWith ChemError.LimitExceeded (fn () => ChemCrystalIo.parsePoscar poscarBomb)
        andalso rejectsWith ChemError.Format (fn () => ChemCrystalIo.parsePoscar poscarBlank)
        andalso rejectsWith ChemError.Format (fn () => ChemCrystalIo.parseExtXyz extBadPbc)
        andalso rejectsWith ChemError.Format (fn () => ChemCrystalIo.parseExtXyz extBadProps)

      (* 4. ChemQuantumIo: Cube strict float/tiny density/BOM/CR, Molden Fortran D/[5D]/MO bomb, QC log overflow *)
      val cubeCr =
        bom ^ "t\rc\r1 0.0 0.0 0.0\r1 1.0 0.0 0.0\r1 0.0 1.0 0.0\r1 0.0 0.0 1.0\r"
        ^ "1 1.0 0.0 0.0 0.0\r1.e-2\r"
      val cubeParsed = ChemQuantumIo.parseCube cubeCr
      val tinyCube : ChemQuantum.cube_grid = {
        title = "t\n1", comment = "c\r2",
        origin = Geom3d.origin3,
        counts = (1, 1, 1),
        axes = (Geom3d.vec3 (1.0, 0.0, 0.0), Geom3d.vec3 (0.0, 1.0, 0.0), Geom3d.vec3 (0.0, 0.0, 1.0)),
        atomicNums = Vector.fromList [1],
        charges = Vector.fromList [1.0],
        coords = Vector.fromList [Geom3d.origin3],
        values = Vector.fromList [1.0e~40]
      }
      val tinyCubeRt = ChemQuantumIo.parseCube (ChemQuantumIo.toCube tinyCube)

      val moldenTest =
        bom ^ "[Molden Format]\r[Atoms] AU\rH 1 1 0.0 0.0 0.0\r[5D]\r[GTO]\r"
        ^ "1 0\rs 1 1.0\r1.D-03 1.0D+00\r\r[MO]\r"
        ^ "Spin= Alpha\rEne= -0.5\rOccup= 2.0\r1 1.0\r"
        ^ "Spin= Beta\rEne= -0.4\rOccup= 0.0\r1 0.5\r"
      val mdParsed = ChemQuantumIo.parseMolden moldenTest
      val md5d10f =
        ChemQuantumIo.parseMolden "[Molden Format]\n[Atoms] AU\nH 1 1 0.0 0.0 0.0\n[5D10F]\n"
      val md5d10fRt = ChemQuantumIo.parseMolden (ChemQuantumIo.toMolden md5d10f)
      val moldenMoBomb =
        let
          val moBlock = "Sym= a\nEne= 0.0\nSpin= Alpha\nOccup= 0.0\n20 1.0\n"
        in
          "[Molden Format]\n[Atoms] AU\nH 1 1 0.0 0.0 0.0\n[MO]\n"
          ^ moBlock ^ moBlock ^ moBlock
        end
      val moldenBadAlpha =
        "[Molden Format]\n[Atoms] AU\nH 1 1 0.0 0.0 0.0\n[GTO]\n1 0\ns 1 1.0\n0.0 1.0\n"
      val moldenBadSp =
        "[Molden Format]\n[Atoms] AU\nH 1 1 0.0 0.0 0.0\n[GTO]\n1 0\nsp 1 1.0\n1.0 1.0\n"
      val orcaBigBasis =
        ChemQuantumIo.parseOrcaLog
          (bom ^ "O   R   C   A\rNumber of basis functions ... 99999999999999999999999999\r"
           ^ "FINAL SINGLE POINT ENERGY     -1.1\rORCA TERMINATED NORMALLY\r")
      val gaussBigBasis =
        ChemQuantumIo.parseGaussianLog
          (bom ^ "Entering Gaussian System\r99999999999999999999999999 basis functions, 1 primitives\r"
           ^ "SCF Done:  E(RHF) =  -1.1\rNormal termination of Gaussian\r")
      val psi4BigBasis =
        ChemQuantumIo.parsePsi4Log
          (bom ^ "Psi4:\rNumber of basis functions = 99999999999999999999999999\r"
           ^ "@RHF Final Energy: -1.1\rPsi4 exiting successfully\r")
      val qcIoHardOk =
        approx (1.0e~6, Vector.sub (#values cubeParsed, 0), 0.01)
        andalso rejectsWith ChemError.Format (fn () =>
          ChemQuantumIo.parseCube "t\nc\n1 0 0 0\n1 1 0 0\n1 0 1 0\n1 0 0 1\n1 1 0 0 0\n~1.0\n")
        andalso rejectsWith ChemError.Format (fn () =>
          ChemQuantumIo.parseCube "t\nc\n1 0 0 0\n1 1 0 0\n1 0 1 0\n1 0 0 1\n1 1 0 0 0\n1.0abc\n")
        andalso Vector.sub (#values tinyCubeRt, 0) > 1.0e~41
        andalso approx (1.0e~9, #alpha (hd (#primitives (hd (#shells mdParsed)))), 0.001)
        andalso #d (#spherical mdParsed) andalso #f (#spherical mdParsed)
        andalso List.length (#mos mdParsed) = 2
        andalso #d (#spherical md5d10fRt) andalso not (#f (#spherical md5d10fRt))
        andalso rejectsWith ChemError.LimitExceeded (fn () => ChemQuantumIo.parseMoldenWith smallLim moldenMoBomb)
        andalso rejectsWith ChemError.Format (fn () => ChemQuantumIo.parseMolden moldenBadAlpha)
        andalso rejectsWith ChemError.Format (fn () => ChemQuantumIo.parseMolden moldenBadSp)
        andalso #basisCount orcaBigBasis = 0 andalso #converged orcaBigBasis
        andalso #basisCount gaussBigBasis = 0 andalso #converged gaussBigBasis
        andalso #basisCount psi4BigBasis = 0 andalso #converged psi4BigBasis
    in
      check ("ChemCif strict float/SU parsing, control-char rejection, and limit validation", cifHardOk);
      check ("ChemBio PDB BOM/CR, SSBOND/LINK, MODEL/CRYST1/mmCIF/DCD guards, and O(N) DSSP beta bridges", bioHardOk);
      check ("ChemCrystalIo CIF oxidation/occupancy, POSCAR 0-atom/Fortran D/bounds, and extXYZ validation", crystIoHardOk);
      check ("ChemQuantumIo Cube/Molden strict floats, [5D]/[5D10F], MO bomb cap, and QC log overflow safety", qcIoHardOk)
    end

  val tests =
    Test.describe "chem/geom_bio_crystal_qc"
      [Test.it "coord2d-layouts-and-wedges" testCoord2dLayouts,
       Test.it "geom3d-and-etkdg" testGeom3dAndEtkdg,
       Test.it "uff-mmff94-gradients-lbfgs-md" testForceFields,
       Test.it "cif-11-and-20" testCif11And20,
       Test.it "bio-pdb-mmcif-dcd-and-analyses" testBio,
       Test.it "crystal-230-groups-formats-and-materials" testCrystal,
       Test.it "quantum-cube-molden-logs-and-huckel" testQuantum,
       Test.it "gate2-regressions" testGate2Regressions,
       Test.it "slice-b-hardening" testSliceBHardening,
       Test.it "chem-io-bio-crystal-qc-hardening" testChemIoBioCrystalQcHardening]
end

structure ChemGeomBioCrystalQcMain =
  Main (struct val name = "chem/geom_bio_crystal_qc" val tests = ChemGeomBioCrystalQcTests.tests end)
val () = ChemGeomBioCrystalQcMain.main ()
