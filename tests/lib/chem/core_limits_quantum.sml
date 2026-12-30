(* libraries: test/unit units mesh math/linalg geom3d chem *)
(* Core-only regression tests for lib/chem (no chem/io dependency):
   - B15: ChemLimits.validate rejects zero and negative caps with structured ChemError.Error
   - B17: ChemQuantum.marchingCubes triclinic negative-det affine delegate + IntInf overflow cap
   - B22 / D10: CODATA 2022 quantum constants via PhysConst / SiUnits
   - RatMat stoichiometry + pure-core ChemStandardize + ChemGeom3d.perceiveBonds *)
structure ChemCoreLimitsQuantumTests =
struct
  val check = Expect.that

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun rejectsWith (cat : ChemError.category) (f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle ChemError.Error err => #category err = cat
         | _ => false

  fun mkAtom z = {
    atomicNum = z,
    formalCharge = 0,
    isotope = NONE,
    explicitH = 0,
    implicitH = 0,
    radicals = 0,
    aromatic = false,
    hybridization = ChemMol.HybUnspecified,
    stereo = ChemMol.AtomStereoNone,
    cip = NONE,
    atomMap = NONE,
    props = []
  }

  fun mkBond (u, v, ord) = {
    src = u,
    dst = v,
    order = ord,
    aromatic = false,
    conjugated = false,
    stereo = ChemMol.BondStereoNone,
    cip = NONE,
    dir = ChemMol.DirNone,
    stereoAtoms = NONE
  }

  fun withMaxAtoms n (l : ChemLimits.limits) : ChemLimits.limits = {
    maxAtoms = n, maxBonds = #maxBonds l, maxRings = #maxRings l,
    maxRingSize = #maxRingSize l, maxSmilesBranchDepth = #maxSmilesBranchDepth l,
    maxRecursiveSmartsDepth = #maxRecursiveSmartsDepth l,
    maxMatchStates = #maxMatchStates l, maxMcsStates = #maxMcsStates l,
    maxInputBytes = #maxInputBytes l, maxDecompressedBytes = #maxDecompressedBytes l,
    maxCifRows = #maxCifRows l, maxCifColumns = #maxCifColumns l,
    maxCubeGridPoints = #maxCubeGridPoints l, maxSymOps = #maxSymOps l,
    maxConformers = #maxConformers l
  }

  fun withMaxBonds n (l : ChemLimits.limits) : ChemLimits.limits = {
    maxAtoms = #maxAtoms l, maxBonds = n, maxRings = #maxRings l,
    maxRingSize = #maxRingSize l, maxSmilesBranchDepth = #maxSmilesBranchDepth l,
    maxRecursiveSmartsDepth = #maxRecursiveSmartsDepth l,
    maxMatchStates = #maxMatchStates l, maxMcsStates = #maxMcsStates l,
    maxInputBytes = #maxInputBytes l, maxDecompressedBytes = #maxDecompressedBytes l,
    maxCifRows = #maxCifRows l, maxCifColumns = #maxCifColumns l,
    maxCubeGridPoints = #maxCubeGridPoints l, maxSymOps = #maxSymOps l,
    maxConformers = #maxConformers l
  }

  fun withMaxInputBytes (n : IntInf.int) (l : ChemLimits.limits) : ChemLimits.limits = {
    maxAtoms = #maxAtoms l, maxBonds = #maxBonds l, maxRings = #maxRings l,
    maxRingSize = #maxRingSize l, maxSmilesBranchDepth = #maxSmilesBranchDepth l,
    maxRecursiveSmartsDepth = #maxRecursiveSmartsDepth l,
    maxMatchStates = #maxMatchStates l, maxMcsStates = #maxMcsStates l,
    maxInputBytes = n, maxDecompressedBytes = #maxDecompressedBytes l,
    maxCifRows = #maxCifRows l, maxCifColumns = #maxCifColumns l,
    maxCubeGridPoints = #maxCubeGridPoints l, maxSymOps = #maxSymOps l,
    maxConformers = #maxConformers l
  }

  fun withMaxCubePts (n : IntInf.int) (l : ChemLimits.limits) : ChemLimits.limits = {
    maxAtoms = #maxAtoms l, maxBonds = #maxBonds l, maxRings = #maxRings l,
    maxRingSize = #maxRingSize l, maxSmilesBranchDepth = #maxSmilesBranchDepth l,
    maxRecursiveSmartsDepth = #maxRecursiveSmartsDepth l,
    maxMatchStates = #maxMatchStates l, maxMcsStates = #maxMcsStates l,
    maxInputBytes = #maxInputBytes l, maxDecompressedBytes = #maxDecompressedBytes l,
    maxCifRows = #maxCifRows l, maxCifColumns = #maxCifColumns l,
    maxCubeGridPoints = n, maxSymOps = #maxSymOps l,
    maxConformers = #maxConformers l
  }

  fun withMaxSymOps n (l : ChemLimits.limits) : ChemLimits.limits = {
    maxAtoms = #maxAtoms l, maxBonds = #maxBonds l, maxRings = #maxRings l,
    maxRingSize = #maxRingSize l, maxSmilesBranchDepth = #maxSmilesBranchDepth l,
    maxRecursiveSmartsDepth = #maxRecursiveSmartsDepth l,
    maxMatchStates = #maxMatchStates l, maxMcsStates = #maxMcsStates l,
    maxInputBytes = #maxInputBytes l, maxDecompressedBytes = #maxDecompressedBytes l,
    maxCifRows = #maxCifRows l, maxCifColumns = #maxCifColumns l,
    maxCubeGridPoints = #maxCubeGridPoints l, maxSymOps = n,
    maxConformers = #maxConformers l
  }

  fun testLimitsValidationB15 () =
    let
      val () = ChemLimits.validate ChemLimits.defaults
      val () = ChemLimits.validate ChemLimits.default
      val () = ChemLimits.validate ChemLimits.strict
      val () = ChemLimits.validate ChemLimits.unlimited
      val badZeroAtoms = rejectsWith ChemError.Format (fn () =>
        ChemLimits.validate (withMaxAtoms 0 ChemLimits.defaults))
      val badNegBonds = rejectsWith ChemError.Format (fn () =>
        ChemLimits.validate (withMaxBonds ~5 ChemLimits.defaults))
      val badZeroBytes = rejectsWith ChemError.Format (fn () =>
        ChemLimits.validate (withMaxInputBytes (IntInf.fromInt 0) ChemLimits.defaults))
      val badNegCube = rejectsWith ChemError.Format (fn () =>
        ChemLimits.validate (withMaxCubePts (IntInf.fromInt ~1) ChemLimits.defaults))
      val badZeroSym = rejectsWith ChemError.Format (fn () =>
        ChemLimits.validate (withMaxSymOps 0 ChemLimits.defaults))
      val badGeom3d = rejectsWith ChemError.Format (fn () =>
        ChemGeom3d.embedMultiple
          {limits = withMaxAtoms 0 ChemLimits.defaults, numConfs = 1, seed = 0w1, pruneRmsd = NONE}
          ChemMol.empty)
      val cell = ChemCrystal.fromCellParams {
        a = 4.0, b = 4.0, c = 4.0,
        alphaDeg = 90.0, betaDeg = 90.0, gammaDeg = 90.0,
        periodic = (true, true, true)
      }
      val cr : ChemCrystal.crystal = {
        title = "empty", cell = cell, spaceGroup = NONE, hallNumber = NONE,
        sites = Vector.fromList []
      }
      val badCrystal = rejectsWith ChemError.Format (fn () =>
        ChemCrystal.makeSupercell (withMaxAtoms ~1 ChemLimits.defaults) (1, 1, 1) cr)
    in
      check ("ChemLimits.validate accepts defaults/strict and rejects zero/negative caps (B15)",
             badZeroAtoms andalso badNegBonds andalso badZeroBytes
             andalso badNegCube andalso badZeroSym andalso badGeom3d andalso badCrystal)
    end

  fun testQuantumConstantsB22 () =
    let
      val refBohrAng =
        UncertainQuantity.value (UncertainQuantity.to (PhysConst.bohrRadius, SiUnits.angstrom))
      val refDebye =
        UncertainQuantity.value PhysConst.eCharge
        * UncertainQuantity.value PhysConst.bohrRadius
        * UncertainQuantity.value PhysConst.c
        * 1.0e21
      val ffMdOk =
        let
          val b = ChemMol.Builder.new ()
          val _ = ChemMol.Builder.addAtom (b, mkAtom 6)
          val mH = ChemMol.addHydrogens {explicitOnly = false, addCoords = true} (ChemMol.Builder.freeze b)
          val m0 = ChemGeom3d.embedMultiple
            {numConfs = 1, seed = 0w7, pruneRmsd = NONE, limits = ChemLimits.defaults} mH
          val m1 = ChemForceField.velocityVerlet
            {kind = ChemForceField.UFF, dtFs = 0.5, steps = 5, temperatureK = 300.0, seed = 0w11} m0 0
        in
          List.length (ChemMol.conformers m1) = 1
        end
      fun ok () =
        approx (1.0e~12, ChemQuantum.bohrToAng, refBohrAng)
        andalso approx (1.0e~12, ChemQuantum.bohrToAng * ChemQuantum.angToBohr, 1.0)
        andalso approx (1.0e~12, ChemQuantum.auToDebye, refDebye)
        andalso Real.abs (ChemQuantum.bohrToAng - 0.529177210544) < 1.0e~9
        andalso ffMdOk
    in
      check ("ChemQuantum CODATA 2022 PhysConst conversions (B22 / D10)", ok ())
    end

  fun testMarchingCubesTriclinicAndOverflowB17 () =
    let
      (* Grid whose nx*ny overflows 31/32-bit int: 65536 * 65536 = 2^32 *)
      val ovfBoundsRejected = rejectsWith ChemError.LimitExceeded (fn () =>
        ChemQuantum.checkGridBounds (ChemLimits.defaults, IntInf.fromInt 65536, IntInf.fromInt 65536, IntInf.fromInt 1))
      val hugeBoundsRejected = rejectsWith ChemError.LimitExceeded (fn () =>
        ChemQuantum.checkGridBounds (ChemLimits.defaults, IntInf.fromInt 10000, IntInf.fromInt 10000, IntInf.fromInt 10000))
      val mcOvfRejected = rejectsWith ChemError.LimitExceeded (fn () =>
        ChemQuantum.marchingCubes {isoLevel = 0.0} {
          title = "ovf", comment = "",
          origin = Geom3d.origin3,
          counts = (65536, 65536, 1),
          axes = (Geom3d.unitX, Geom3d.unitY, Geom3d.unitZ),
          atomicNums = Vector.fromList [],
          charges = Vector.fromList [],
          coords = Vector.fromList [],
          values = Vector.fromList []
        })

      (* Triclinic sheared grid with negative determinant: a = (-0.5, 0, 0), b = (0.15, 0.5, 0), c = (0, 0, 0.5) *)
      val nx = 9
      val ny = 9
      val nz = 9
      val orig = Geom3d.pt3 (2.0, ~2.0, ~2.0)
      val ax = Geom3d.vec3 (~0.5, 0.0, 0.0)
      val ay = Geom3d.vec3 (0.15, 0.5, 0.0)
      val az = Geom3d.vec3 (0.0, 0.0, 0.5)
      (* Signed volume of cell axes is negative *)
      val det = Geom3d.dot3 (ax, Geom3d.cross3 (ay, az))
      fun gridPt (ix, iy, iz) =
        let
          val x = #x orig + Real.fromInt ix * #dx ax + Real.fromInt iy * #dx ay + Real.fromInt iz * #dx az
          val y = #y orig + Real.fromInt ix * #dy ax + Real.fromInt iy * #dy ay + Real.fromInt iz * #dy az
          val z = #z orig + Real.fromInt ix * #dz ax + Real.fromInt iy * #dz ay + Real.fromInt iz * #dz az
        in
          (x, y, z)
        end
      val values = Vector.tabulate (nx * ny * nz, fn idx =>
        let
          val ix = idx div (ny * nz)
          val rem = idx mod (ny * nz)
          val iy = rem div nz
          val iz = rem mod nz
          val (x, y, z) = gridPt (ix, iy, iz)
        in
          (* Sphere centered at (0.3, 0.0, 0.0) radius 1.1: negative inside, positive outside *)
          Math.sqrt ((x - 0.3) * (x - 0.3) + y * y + z * z) - 1.1
        end)
      val grid : ChemQuantum.cube_grid = {
        title = "triclinic sphere", comment = "negative det",
        origin = orig, counts = (nx, ny, nz),
        axes = (ax, ay, az),
        atomicNums = Vector.fromList [6], charges = Vector.fromList [6.0],
        coords = Vector.fromList [Geom3d.pt3 (0.3, 0.0, 0.0)],
        values = values
      }
      val iso = ChemQuantum.marchingCubes {isoLevel = 0.0} grid
      val nVerts = Vector.length (#vertices iso)
      val nTris = Vector.length (#triangles iso)
      val vertsOk =
        nVerts > 12 andalso nTris > 12
        andalso Vector.length (#normals iso) = nVerts
        andalso Vector.all (fn p =>
          let
            val dx = #x p - 0.3
            val dy = #y p
            val dz = #z p
            val r = Math.sqrt (dx * dx + dy * dy + dz * dz)
          in
            Real.abs (r - 1.1) < 0.25
          end) (#vertices iso)
        andalso Vector.all (fn n =>
          Real.abs (Geom3d.norm3 n - 1.0) < 1.0e~6) (#normals iso)
    in
      check ("ChemQuantum.marchingCubes prevents IntInf overflow (B17)",
             ovfBoundsRejected andalso hugeBoundsRejected andalso mcOvfRejected);
      check ("ChemQuantum.marchingCubes triclinic negative-det affine mesh matches sphere SDF",
             det < 0.0 andalso vertsOk)
    end

  fun testCoreReactionAndStandardize () =
    let
      (* Complex redox stoichiometry via RatMat.ker: KMnO4 + HCl -> KCl + MnCl2 + Cl2 + H2O
         Reactants: KMnO4 [(19,1),(25,1),(8,4)], HCl [(1,1),(17,1)]
         Products:  KCl [(19,1),(17,1)], MnCl2 [(25,1),(17,2)], Cl2 [(17,2)], H2O [(1,2),(8,1)] *)
      val kmno4 = ChemReaction.balanceEquation {
        reactants = [[(19, 1), (25, 1), (8, 4)], [(1, 1), (17, 1)]],
        products = [[(19, 1), (17, 1)], [(25, 1), (17, 2)], [(17, 2)], [(1, 2), (8, 1)]],
        reactantCharges = [0, 0],
        productCharges = [0, 0, 0, 0]
      }
      val stoichOk =
        #reactantCoeffs kmno4 = [IntInf.fromInt 2, IntInf.fromInt 16]
        andalso #productCoeffs kmno4 = [IntInf.fromInt 2, IntInf.fromInt 2, IntInf.fromInt 5, IntInf.fromInt 8]

      (* Pure-core ChemReaction.fromTemplates + runReactants on C=O -> C-O *)
      val tplR = ChemReaction.templateMolFromSmarts ChemLimits.defaults "[C:1]=[O:2]"
      val tplP = ChemReaction.templateMolFromSmarts ChemLimits.defaults "[C:1]-[O:2]"
      val rxn = ChemReaction.fromTemplates {
        reactants = [tplR], agents = [], products = [tplP],
        reactantSmarts = SOME ["[C:1]=[O:2]"], agentSmarts = NONE, productSmarts = SOME ["[C:1]-[O:2]"],
        props = [], title = "reduce"
      }
      val b = ChemMol.Builder.new ()
      val _ = ChemMol.Builder.addAtom (b, mkAtom 6)
      val _ = ChemMol.Builder.addAtom (b, mkAtom 8)
      val _ = ChemMol.Builder.addBond (b, mkBond (0, 1, ChemMol.Double))
      val coMol = ChemMol.Builder.freeze b
      val prods = ChemReaction.runReactants {limits = ChemLimits.defaults, maxProducts = 4} rxn [coMol]
      val coreRxnOk =
        (case prods of
           [[p]] => ChemMol.atomCount p = 2 andalso #order (ChemMol.bond (p, 0)) = ChemMol.Single
         | _ => false)

      (* Pure-core ChemStandardize: salt stripping (Na+ + ethanol) & BRICS fragments *)
      val sb = ChemMol.Builder.new ()
      val _ = ChemMol.Builder.addAtom (sb, {
        atomicNum = 11, formalCharge = 1, isotope = NONE, explicitH = 0, implicitH = 0,
        radicals = 0, aromatic = false, hybridization = ChemMol.HybUnspecified,
        stereo = ChemMol.AtomStereoNone, cip = NONE, atomMap = NONE, props = []
      })
      val _ = ChemMol.Builder.addAtom (sb, mkAtom 6)
      val _ = ChemMol.Builder.addAtom (sb, mkAtom 6)
      val _ = ChemMol.Builder.addAtom (sb, mkAtom 8)
      val _ = ChemMol.Builder.addBond (sb, mkBond (1, 2, ChemMol.Single))
      val _ = ChemMol.Builder.addBond (sb, mkBond (2, 3, ChemMol.Single))
      val salted = ChemMol.Builder.freeze sb
      val stripped = ChemStandardize.stripSalts salted

      (* Pure-core ChemGeom3d.perceiveBonds on H2O coordinates *)
      val wb = ChemMol.Builder.new ()
      val _ = ChemMol.Builder.addAtom (wb, mkAtom 8)
      val _ = ChemMol.Builder.addAtom (wb, mkAtom 1)
      val _ = ChemMol.Builder.addAtom (wb, mkAtom 1)
      val _ = ChemMol.Builder.setConformer (wb, {
        id = 0, is3d = true,
        coords = Vector.fromList [
          Geom3d.pt3 (0.0, 0.0, 0.0),
          Geom3d.pt3 (0.957, 0.0, 0.0),
          Geom3d.pt3 (~0.240, 0.927, 0.0)
        ]
      })
      val waterPerceived = ChemGeom3d.perceiveBonds ChemLimits.defaults (ChemMol.Builder.freeze wb)
    in
      check ("RatMat stoichiometry balancing (KMnO4 + HCl) and core template reaction",
             stoichOk andalso coreRxnOk);
      check ("Pure-core ChemStandardize.stripSalts and ChemGeom3d.perceiveBonds",
             ChemMol.atomCount stripped = 3 andalso ChemMol.bondCount waterPerceived = 2)
    end

  fun testQuantumHardening () =
    let
      val nanVal = 0.0 / 0.0
      val zeroV = Geom3d.vec3 (0.0, 0.0, 0.0)
      val gNanVal : ChemQuantum.cube_grid = {
        title = "nan", comment = "",
        origin = Geom3d.origin3,
        counts = (1, 1, 1),
        axes = (Geom3d.unitX, Geom3d.unitY, Geom3d.unitZ),
        atomicNums = Vector.fromList [],
        charges = Vector.fromList [],
        coords = Vector.fromList [],
        values = Vector.fromList [nanVal]
      }
      val gSingAxes : ChemQuantum.cube_grid = {
        title = "sing", comment = "",
        origin = Geom3d.origin3,
        counts = (1, 1, 1),
        axes = (Geom3d.unitX, Geom3d.unitX, zeroV),
        atomicNums = Vector.fromList [],
        charges = Vector.fromList [],
        coords = Vector.fromList [],
        values = Vector.fromList [0.0]
      }
      val gNanOrigin : ChemQuantum.cube_grid = {
        title = "nan-orig", comment = "",
        origin = Geom3d.pt3 (nanVal, 0.0, 0.0),
        counts = (2, 2, 2),
        axes = (Geom3d.unitX, Geom3d.unitY, Geom3d.unitZ),
        atomicNums = Vector.fromList [],
        charges = Vector.fromList [],
        coords = Vector.fromList [],
        values = Vector.tabulate (8, fn _ => 1.0)
      }
      val mcRejectOk =
        rejectsWith ChemError.Format (fn () => ChemQuantum.marchingCubes {isoLevel = 0.0} gNanVal)
        andalso rejectsWith ChemError.Format (fn () => ChemQuantum.marchingCubes {isoLevel = 0.0} gSingAxes)
        andalso rejectsWith ChemError.Format (fn () => ChemQuantum.marchingCubes {isoLevel = 0.0} gNanOrigin)

      fun mkMoldenDoc (alpha, coeff, moCoeff, pos) : ChemQuantum.molden_doc = {
        atoms = Vector.fromList [{symbol = "H", atomicNum = 1, pos = pos}],
        spherical = {d = false, f = false, g = false},
        shells = [{atomIdx = 0, kind = ChemQuantum.ShellS,
                   primitives = [{alpha = alpha, coeff = coeff}]}],
        mos = [{symmetry = "1s", energy = ~0.5, spin = "Alpha",
                occupation = 2.0, coeffs = Vector.fromList [moCoeff]}],
        vibFreqs = [],
        vibModes = []
      }
      val evalCfg = {
        origin = Geom3d.origin3,
        counts = (1, 1, 1),
        axes = (Geom3d.unitX, Geom3d.unitY, Geom3d.unitZ),
        limits = ChemLimits.strict
      }
      val moRejectOk =
        rejectsWith ChemError.Format (fn () =>
          ChemQuantum.evaluateMoOnGrid evalCfg (mkMoldenDoc (0.0, 1.0, 1.0, Geom3d.origin3)) 0)
        andalso rejectsWith ChemError.Format (fn () =>
          ChemQuantum.evaluateMoOnGrid evalCfg (mkMoldenDoc (~1.0, 1.0, 1.0, Geom3d.origin3)) 0)
        andalso rejectsWith ChemError.Format (fn () =>
          ChemQuantum.evaluateMoOnGrid evalCfg (mkMoldenDoc (nanVal, 1.0, 1.0, Geom3d.origin3)) 0)
        andalso rejectsWith ChemError.Format (fn () =>
          ChemQuantum.evaluateMoOnGrid evalCfg (mkMoldenDoc (1.0, nanVal, 1.0, Geom3d.origin3)) 0)
        andalso rejectsWith ChemError.Format (fn () =>
          ChemQuantum.evaluateMoOnGrid evalCfg (mkMoldenDoc (1.0, 1.0, nanVal, Geom3d.origin3)) 0)
        andalso rejectsWith ChemError.Format (fn () =>
          ChemQuantum.evaluateMoOnGrid evalCfg (mkMoldenDoc (1.0, 1.0, 1.0, Geom3d.pt3 (nanVal, 0.0, 0.0))) 0)

      (* Cyclobutadiene C1=CC=C1: 2-fold degenerate non-bonding shell must split 1+1 symmetrically *)
      val b4 = ChemMol.Builder.new ()
      val _ = ChemMol.Builder.addAtom (b4, mkAtom 6)
      val _ = ChemMol.Builder.addAtom (b4, mkAtom 6)
      val _ = ChemMol.Builder.addAtom (b4, mkAtom 6)
      val _ = ChemMol.Builder.addAtom (b4, mkAtom 6)
      val _ = ChemMol.Builder.addBond (b4, mkBond (0, 1, ChemMol.Double))
      val _ = ChemMol.Builder.addBond (b4, mkBond (1, 2, ChemMol.Single))
      val _ = ChemMol.Builder.addBond (b4, mkBond (2, 3, ChemMol.Double))
      val _ = ChemMol.Builder.addBond (b4, mkBond (3, 0, ChemMol.Single))
      val c4 = ChemMol.Builder.freeze b4
      val hC4 = ChemQuantum.huckelMo {alpha = 0.0, beta = ~1.0} c4
      val c4SymOk =
        approx (1.0e~8, #totalPiEnergy hC4, ~4.0)
        andalso Vector.length (#charges hC4) = 4
        andalso Vector.all (fn q => approx (1.0e~8, q, 0.0)) (#charges hC4)
        andalso List.length (#bondOrders hC4) = 4
        andalso List.all (fn (_, _, bo) => approx (1.0e~8, bo, 0.5)) (#bondOrders hC4)

      (* Carbanion dianion [C-2]=C clamps pi-electron contribution to [0, 2] instead of 3 *)
      val bClamp = ChemMol.Builder.new ()
      val _ = ChemMol.Builder.addAtom (bClamp, {
        atomicNum = 6, formalCharge = ~2, isotope = NONE, explicitH = 0, implicitH = 0,
        radicals = 0, aromatic = false, hybridization = ChemMol.Sp2,
        stereo = ChemMol.AtomStereoNone, cip = NONE, atomMap = NONE, props = []
      })
      val _ = ChemMol.Builder.addAtom (bClamp, mkAtom 6)
      val _ = ChemMol.Builder.addBond (bClamp, mkBond (0, 1, ChemMol.Double))
      val hClamp = ChemQuantum.huckelMo {alpha = 0.0, beta = ~1.0} (ChemMol.Builder.freeze bClamp)
      val clampOk = approx (1.0e~8, #totalPiEnergy hClamp, ~1.0)
    in
      check ("marchingCubes rejects NaN values, singular axes, and NaN origin even on 1x1x1 grid", mcRejectOk);
      check ("evaluateMoOnGrid rejects non-positive/NaN alpha, NaN coeffs, and NaN atom coords", moRejectOk);
      check ("huckelMo preserves degenerate open-shell symmetry on cyclobutadiene and clamps pi electrons",
             c4SymOk andalso clampOk)
    end

  val tests =
    Test.describe "chem/core_limits_quantum"
      [Test.it "limits-validate-b15" testLimitsValidationB15,
       Test.it "quantum-constants-b22" testQuantumConstantsB22,
       Test.it "marching-cubes-triclinic-overflow-b17" testMarchingCubesTriclinicAndOverflowB17,
       Test.it "core-reaction-standardize-perceive" testCoreReactionAndStandardize,
       Test.it "quantum-hardening" testQuantumHardening]
end

structure ChemCoreLimitsQuantumMain =
  Main (struct val name = "chem/core_limits_quantum" val tests = ChemCoreLimitsQuantumTests.tests end)
val () = ChemCoreLimitsQuantumMain.main ()
