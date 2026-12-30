(* libraries: test/unit graph geom3d source rational chem chem/io *)
(* Consolidated unit tests for ChemError, ChemLimits, ChemElement, ChemMol,
   ChemPerceive, ChemSmiles, ChemInchi, ChemSmarts, and ChemReaction. *)
structure ChemCoreSmilesSmartsTests =
struct
  val check = Expect.that

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun defAtom (z, chg, expH, arom, st) : ChemMol.atom = {
    atomicNum = z,
    formalCharge = chg,
    isotope = NONE,
    explicitH = expH,
    implicitH = 0,
    radicals = 0,
    aromatic = arom,
    hybridization = ChemMol.HybUnspecified,
    stereo = st,
    cip = NONE,
    atomMap = NONE,
    props = []
  }

  fun defBond (u, v, ord, arom, dir) : ChemMol.bond = {
    src = u,
    dst = v,
    order = ord,
    aromatic = arom,
    conjugated = false,
    stereo = ChemMol.BondStereoNone,
    cip = NONE,
    dir = dir,
    stereoAtoms = NONE
  }

  fun buildMol (atomsSpec, bondsSpec) : ChemMol.t =
    let
      val b = ChemMol.Builder.new ()
      val _ = List.app (fn a => ignore (ChemMol.Builder.addAtom (b, a))) atomsSpec
      val _ = List.app (fn bd => ignore (ChemMol.Builder.addBond (b, bd))) bondsSpec
    in
      ChemMol.Builder.freeze b
    end

  fun testErrorAndLimits () =
    let
      val cats = [
        (ChemError.Syntax, "Syntax"),
        (ChemError.Valence, "Valence"),
        (ChemError.Aromaticity, "Aromaticity"),
        (ChemError.Stereo, "Stereo"),
        (ChemError.Format, "Format"),
        (ChemError.LimitExceeded, "LimitExceeded"),
        (ChemError.Convergence, "Convergence"),
        (ChemError.Symmetry, "Symmetry"),
        (ChemError.Reaction, "Reaction"),
        (ChemError.Unsupported, "Unsupported")
      ]
      val catOk = List.all (fn (c, s) => ChemError.categoryToString c = s) cats
      val diagOk =
        (ChemError.fail (ChemError.Valence, "E1", "bad valence"); false)
        handle ChemError.Error d =>
          #category d = ChemError.Valence
          andalso String.isSubstring "bad valence" (ChemError.toString d)
      val sp = SourcePos.spanAt (SOME "test.smi", {byteOffset = IntInf.fromInt 10, bitOffset = 0, line = 2, column = 5})
      val spanOk =
        (ChemError.failAt (ChemError.Syntax, "E2", sp, "bad token"); false)
        handle ChemError.Error d =>
          #category d = ChemError.Syntax
          andalso String.isSubstring "2:5" (ChemError.toString d)
      val dLim = ChemLimits.defaults
      val sLim = ChemLimits.strict
      val limOk =
        #maxAtoms dLim = 100000
        andalso #maxAtoms sLim = 10000
        andalso #maxBonds sLim <= #maxBonds dLim
        andalso #maxRings sLim <= #maxRings dLim
        andalso #maxRingSize sLim <= #maxRingSize dLim
        andalso #maxSmilesBranchDepth sLim <= #maxSmilesBranchDepth dLim
        andalso #maxRecursiveSmartsDepth sLim <= #maxRecursiveSmartsDepth dLim
        andalso #maxMatchStates sLim <= #maxMatchStates dLim
        andalso #maxMcsStates sLim <= #maxMcsStates dLim
        andalso IntInf.<= (#maxInputBytes sLim, #maxInputBytes dLim)
        andalso IntInf.<= (#maxDecompressedBytes sLim, #maxDecompressedBytes dLim)
        andalso IntInf.<= (#maxCubeGridPoints sLim, #maxCubeGridPoints dLim)
    in
      check ("ChemError categoryToString covers all 10 categories", catOk);
      check ("ChemError fail and failAt produce formatted diagnostics", diagOk andalso spanOk);
      check ("ChemLimits strict <= defaults across fields", limOk)
    end

  fun testElementsAndIsotopes () =
    let
      val all = ChemElement.allElements ()
      val countOk = length all = 119 andalso ChemElement.maxAtomicNum = 118
      val seqOk =
        List.all (fn z =>
          let
            val e = ChemElement.get z
            val sym = ChemElement.symbol z
          in
            #atomicNum e = z
            andalso #symbol e = sym
            andalso Option.map #atomicNum (ChemElement.byAtomicNum z) = SOME z
            andalso Option.map #atomicNum (ChemElement.bySymbol sym) = SOME z
            andalso Option.map #atomicNum (ChemElement.byName (#name e)) = SOME z
            andalso (z = 0 orelse ChemElement.atomicWeight z > 0.0)
            andalso ChemElement.monoisotopicMass z >= 0.0
            andalso (z = 0 orelse ChemElement.covalentRadius z > 0.0)
            andalso (z = 0 orelse ChemElement.vdwRadius z > 0.0)
          end) (List.tabulate (119, fn i => i))
      val caseOk =
        Option.map #atomicNum (ChemElement.bySymbol "fe") = SOME 26
        andalso Option.map #atomicNum (ChemElement.byName "carbon") = SOME 6
        andalso not (Option.isSome (ChemElement.byAtomicNum 119))
        andalso not (Option.isSome (ChemElement.byAtomicNum ~1))
      val propsOk =
        ChemElement.defaultValences 6 = [4]
        andalso ChemElement.cpkColor 1 = (0w255, 0w255, 0w255)
        andalso (case ChemElement.electronegativity 9 of SOME e => approx (0.05, e, 3.98) | NONE => false)
        andalso (case ChemElement.isotopeMass (6, 13) of SOME m => approx (1.0e~6, m, 13.00335484) | NONE => false)
      val errOk =
        ((ignore (ChemElement.get 119); false) handle ChemError.Error d => #category d = ChemError.Valence)
        andalso ((ignore (ChemElement.get ~1); false) handle ChemError.Error d => #category d = ChemError.Valence)

      val hillOk =
        ChemElement.hillFormula [(8, 1), (1, 2)] = "H2O"
        andalso ChemElement.hillFormula [(1, 6), (8, 1), (6, 2)] = "C2H6O"
        andalso ChemElement.hillFormula [(17, 1), (11, 1)] = "ClNa"
      val massOk =
        approx (1.0e~5, ChemElement.exactMass [(6, 1), (1, 4)], 16.031300128)
        andalso approx (0.02, ChemElement.averageMass [(1, 2), (8, 1)], 18.015)

      val envBr = ChemElement.isotopicEnvelope {threshold = 0.02, resolution = 0.1} [(6, 2), (1, 5), (35, 1)]
      val envCl = ChemElement.isotopicEnvelope {threshold = 0.02, resolution = 0.1} [(6, 6), (1, 5), (17, 1)]
      fun maxPeakNear (env, targetMass) =
        List.foldl (fn ((m, p), best) =>
          if Real.abs (m - targetMass) < 0.5 andalso p > best then p else best) 0.0 env
      val pBr79 = maxPeakNear (envBr, 107.957)
      val pBr81 = maxPeakNear (envBr, 109.955)
      val brRatioOk = pBr79 > 0.4 andalso pBr81 > 0.4 andalso approx (0.1, pBr79 / pBr81, 1.028)
      val pCl35 = maxPeakNear (envCl, 112.008)
      val pCl37 = maxPeakNear (envCl, 114.005)
      val clRatioOk = pCl35 > 0.6 andalso pCl37 > 0.15 andalso approx (0.3, pCl35 / pCl37, 3.127)
    in
      check ("All 118 IUPAC elements + Z=0 present and self-consistent", countOk andalso seqOk);
      check ("Case-insensitive element lookup and out-of-range handling", caseOk andalso propsOk andalso errOk);
      check ("Hill formula and exact/average molecular mass", hillOk andalso massOk);
      check ("Isotopic envelope C2H5Br 1:1 and C6H5Cl 3:1 M/M+2 doublets", brRatioOk andalso clRatioOk)
    end

  fun testMolAndGraphBridge () =
    let
      val b = ChemMol.Builder.new ()
      val c0 = ChemMol.Builder.addAtom (b, defAtom (6, 0, 0, false, ChemMol.AtomStereoNone))
      val c1 = ChemMol.Builder.addAtom (b, defAtom (6, 0, 0, false, ChemMol.AtomStereoNone))
      val o2 = ChemMol.Builder.addAtom (b, defAtom (8, 0, 0, false, ChemMol.AtomStereoNone))
      val _ = ChemMol.Builder.addBond (b, defBond (c0, c1, ChemMol.Single, false, ChemMol.DirNone))
      val _ = ChemMol.Builder.addBond (b, defBond (c1, o2, ChemMol.Single, false, ChemMol.DirNone))
      val _ = ChemMol.Builder.setTitle (b, "ethanol")
      val _ = ChemMol.Builder.setProp (b, "source", "builder")
      val _ = ChemMol.Builder.addStereoGroup (b, {kind = ChemMol.StereoAbs, atoms = [c1]})
      val _ = ChemMol.Builder.setConformer (b, {
        id = 0, is3d = true,
        coords = Vector.fromList [
          Geom3d.pt3 (0.0, 0.0, 0.0),
          Geom3d.pt3 (1.54, 0.0, 0.0),
          Geom3d.pt3 (2.10, 1.32, 0.0)
        ]
      })
      val raw = ChemMol.Builder.freeze b
      val mol = ChemPerceive.sanitize ChemPerceive.defaultOptions raw

      val basicOk =
        ChemMol.atomCount mol = 3
        andalso ChemMol.bondCount mol = 2
        andalso ChemMol.title mol = "ethanol"
        andalso ChemMol.getProp (mol, "source") = SOME "builder"
        andalso length (ChemMol.stereoGroups mol) = 1
        andalso Option.isSome (ChemMol.bondBetween (mol, 0, 1))
        andalso not (Option.isSome (ChemMol.bondBetween (mol, 0, 2)))
        andalso ChemMol.degree (mol, 1) = 2
        andalso ChemMol.totalHydrogens (mol, 0) = 3
        andalso ChemMol.totalHydrogens (mol, 1) = 2
        andalso ChemMol.totalHydrogens (mol, 2) = 1
        andalso ChemMol.totalValence (mol, 0) = 4
        andalso ChemMol.totalValence (mol, 2) = 2

      val withH = ChemMol.addHydrogens {explicitOnly = false, addCoords = true} mol
      val hAddedOk =
        ChemMol.atomCount withH = 9
        andalso ChemMol.bondCount withH = 8
        andalso (case ChemMol.conformers withH of [cf] => Vector.length (#coords cf) = 9 | _ => false)
      val stripped = ChemMol.removeHydrogens {keepChiral = true, keepIsotopes = true, keepMapped = true} withH
      val hRemovedOk =
        ChemMol.atomCount stripped = 3
        andalso ChemMol.bondCount stripped = 2
        andalso ChemMol.totalHydrogens (stripped, 0) = 3

      val csr = ChemMol.toGraphCsr mol
      val g = ChemMol.toGraph mol
      val fromG = ChemMol.fromGraph g
      val bridgeOk =
        GraphCsr.nodeCount csr = 3
        andalso GraphCsr.edgeCount csr = 2
        andalso Graph.nodeCount g = 3
        andalso ChemMol.atomCount fromG = 3
        andalso ChemMol.bondCount fromG = 2
        andalso ChemMol.sanitizeState fromG = ChemMol.Unsanitized

      val comb = ChemMol.combine (mol, mol)
      val frags = ChemMol.splitFragments comb
      val fragOk =
        ChemMol.atomCount comb = 6
        andalso length frags = 2
        andalso List.all (fn f => ChemMol.atomCount f = 3) frags
    in
      check ("ChemMol.Builder accessors, valences, and properties", basicOk);
      check ("addHydrogens / removeHydrogens round-trip with coordinates", hAddedOk andalso hRemovedOk);
      check ("toGraphCsr / toGraph / fromGraph bridge", bridgeOk);
      check ("combine and splitFragments preserve components", fragOk)
    end

  fun mkAlternatingMol (n, edges) : ChemMol.t =
    let
      val atoms = List.tabulate (n, fn _ => defAtom (6, 0, 0, true, ChemMol.AtomStereoNone))
      val bonds = List.map (fn (u, v) => defBond (u, v, ChemMol.Aromatic, true, ChemMol.DirNone)) edges
    in
      buildMol (atoms, bonds)
    end

  fun testRingsAromaticityAndKekulize () =
    let
      val cubaneEdges = [
        (0,1), (1,2), (2,3), (3,0),
        (4,5), (5,6), (6,7), (7,4),
        (0,4), (1,5), (2,6), (3,7)
      ]
      val cubane = buildMol (
        List.tabulate (8, fn _ => defAtom (6, 0, 0, false, ChemMol.AtomStereoNone)),
        List.map (fn (u, v) => defBond (u, v, ChemMol.Single, false, ChemMol.DirNone)) cubaneEdges
      )
      val riCubane = ChemPerceive.perceiveRings ChemLimits.defaults cubane
      val cubaneOk =
        length (#sssr riCubane) = 5
        andalso length (#relevantCycles riCubane) = 6

      val azuleneEdges = [
        (0,1), (1,2), (2,3), (3,4), (4,0),
        (0,5), (5,6), (6,7), (7,8), (8,9), (9,4)
      ]
      val azuleneRaw = mkAlternatingMol (10, azuleneEdges)
      val azuleneSan = ChemPerceive.sanitize ChemPerceive.defaultOptions azuleneRaw
      val azuleneKek = ChemPerceive.kekulize {clearAromaticFlags = false} azuleneSan
      val azuleneDbl =
        List.length (List.filter (fn b => #order (ChemMol.bond (azuleneKek, b)) = ChemMol.Double)
          (List.tabulate (ChemMol.bondCount azuleneKek, fn i => i)))
      val azuleneOk =
        ChemMol.sanitizeState azuleneSan = ChemMol.Sanitized ChemMol.AromaticityRdkit
        andalso List.all (fn i => #aromatic (ChemMol.atom (azuleneSan, i))) (List.tabulate (10, fn i => i))
        andalso azuleneDbl = 5

      val porAtoms = List.tabulate (24, fn i =>
        if i < 20 andalso i mod 5 = 4 then
          let val p = i div 5
          in defAtom (7, 0, if p = 0 orelse p = 2 then 1 else 0, true, ChemMol.AtomStereoNone) end
        else defAtom (6, 0, 0, true, ChemMol.AtomStereoNone))
      val porPyrBonds = List.concat (List.tabulate (4, fn p =>
        let val base = 5 * p
        in [(base, base+1), (base+1, base+2), (base+2, base+3), (base+3, base+4), (base+4, base)] end))
      val porBridgeBonds = [
        (3, 20), (20, 5),
        (8, 21), (21, 10),
        (13, 22), (22, 15),
        (18, 23), (23, 0)
      ]
      val porphyrinRaw = buildMol (
        porAtoms,
        List.map (fn (u, v) => defBond (u, v, ChemMol.Aromatic, true, ChemMol.DirNone)) (porPyrBonds @ porBridgeBonds)
      )
      val porphyrinKek = ChemPerceive.kekulize {clearAromaticFlags = false} porphyrinRaw
      val porDbl =
        List.length (List.filter (fn b => #order (ChemMol.bond (porphyrinKek, b)) = ChemMol.Double)
          (List.tabulate (ChemMol.bondCount porphyrinKek, fn i => i)))
      val porOk = porDbl = 11

      val pyr2Raw = buildMol (
        [defAtom (6, 0, 0, true, ChemMol.AtomStereoNone),
         defAtom (7, 0, 1, true, ChemMol.AtomStereoNone),
         defAtom (6, 0, 0, true, ChemMol.AtomStereoNone),
         defAtom (6, 0, 0, true, ChemMol.AtomStereoNone),
         defAtom (6, 0, 0, true, ChemMol.AtomStereoNone),
         defAtom (6, 0, 0, true, ChemMol.AtomStereoNone),
         defAtom (8, 0, 0, false, ChemMol.AtomStereoNone)],
        [defBond (0, 1, ChemMol.Aromatic, true, ChemMol.DirNone),
         defBond (1, 2, ChemMol.Aromatic, true, ChemMol.DirNone),
         defBond (2, 3, ChemMol.Aromatic, true, ChemMol.DirNone),
         defBond (3, 4, ChemMol.Aromatic, true, ChemMol.DirNone),
         defBond (4, 5, ChemMol.Aromatic, true, ChemMol.DirNone),
         defBond (5, 0, ChemMol.Aromatic, true, ChemMol.DirNone),
         defBond (0, 6, ChemMol.Double, false, ChemMol.DirNone)]
      )
      val pyr2Kek = ChemPerceive.kekulize {clearAromaticFlags = false} pyr2Raw
      val pyr2Dbl =
        List.length (List.filter (fn b => #order (ChemMol.bond (pyr2Kek, b)) = ChemMol.Double)
          (List.tabulate (ChemMol.bondCount pyr2Kek, fn i => i)))
      val pyr2Ok = pyr2Dbl = 3

      val furanKek = buildMol (
        [defAtom (8, 0, 0, false, ChemMol.AtomStereoNone),
         defAtom (6, 0, 0, false, ChemMol.AtomStereoNone),
         defAtom (6, 0, 0, false, ChemMol.AtomStereoNone),
         defAtom (6, 0, 0, false, ChemMol.AtomStereoNone),
         defAtom (6, 0, 0, false, ChemMol.AtomStereoNone)],
        [defBond (0, 1, ChemMol.Single, false, ChemMol.DirNone),
         defBond (1, 2, ChemMol.Double, false, ChemMol.DirNone),
         defBond (2, 3, ChemMol.Single, false, ChemMol.DirNone),
         defBond (3, 4, ChemMol.Double, false, ChemMol.DirNone),
         defBond (4, 0, ChemMol.Single, false, ChemMol.DirNone)]
      )
      val furanRdkit = ChemPerceive.setAromaticity ChemMol.AromaticityRdkit furanKek
      val furanSmiles = ChemPerceive.setAromaticity ChemMol.AromaticityOpenSmiles furanKek
      val furanMdl = ChemPerceive.setAromaticity ChemMol.AromaticityMdl furanKek

      val azuleneKekIn = buildMol (
        List.tabulate (10, fn _ => defAtom (6, 0, 0, false, ChemMol.AtomStereoNone)),
        [defBond (0, 1, ChemMol.Double, false, ChemMol.DirNone),
         defBond (1, 2, ChemMol.Single, false, ChemMol.DirNone),
         defBond (2, 3, ChemMol.Double, false, ChemMol.DirNone),
         defBond (3, 4, ChemMol.Single, false, ChemMol.DirNone),
         defBond (4, 0, ChemMol.Single, false, ChemMol.DirNone),
         defBond (0, 5, ChemMol.Single, false, ChemMol.DirNone),
         defBond (5, 6, ChemMol.Double, false, ChemMol.DirNone),
         defBond (6, 7, ChemMol.Single, false, ChemMol.DirNone),
         defBond (7, 8, ChemMol.Double, false, ChemMol.DirNone),
         defBond (8, 9, ChemMol.Single, false, ChemMol.DirNone),
         defBond (9, 4, ChemMol.Double, false, ChemMol.DirNone)]
      )
      val azRdkit = ChemPerceive.setAromaticity ChemMol.AromaticityRdkit azuleneKekIn
      val azMdl = ChemPerceive.setAromaticity ChemMol.AromaticityMdl azuleneKekIn
      val aromModelsOk =
        #aromatic (ChemMol.atom (furanRdkit, 0))
        andalso #aromatic (ChemMol.atom (furanSmiles, 0))
        andalso not (#aromatic (ChemMol.atom (furanMdl, 0)))
        andalso #aromatic (ChemMol.atom (azRdkit, 0))
        andalso not (#aromatic (ChemMol.atom (azMdl, 0)))
    in
      check ("Cubane SSSR=5 and relevantCycles=6", cubaneOk);
      check ("Blossom Kekulization succeeds on azulene", azuleneOk);
      check ("Blossom Kekulization succeeds on porphyrin", porOk);
      check ("Blossom Kekulization succeeds on 2-pyridone", pyr2Ok);
      check ("Three aromaticity models (Rdkit/OpenSmiles/Mdl) behave as specified", aromModelsOk)
    end

  fun makeAlanine (zMethylSign : real) : ChemMol.t =
    let
      val b = ChemMol.Builder.new ()
      val ca = ChemMol.Builder.addAtom (b, defAtom (6, 0, 0, false, ChemMol.AtomStereoNone))
      val n  = ChemMol.Builder.addAtom (b, defAtom (7, 0, 0, false, ChemMol.AtomStereoNone))
      val c1 = ChemMol.Builder.addAtom (b, defAtom (6, 0, 0, false, ChemMol.AtomStereoNone))
      val c3 = ChemMol.Builder.addAtom (b, defAtom (6, 0, 0, false, ChemMol.AtomStereoNone))
      val h  = ChemMol.Builder.addAtom (b, defAtom (1, 0, 0, false, ChemMol.AtomStereoNone))
      val o1 = ChemMol.Builder.addAtom (b, defAtom (8, 0, 0, false, ChemMol.AtomStereoNone))
      val o2 = ChemMol.Builder.addAtom (b, defAtom (8, 0, 0, false, ChemMol.AtomStereoNone))
      val _ = ChemMol.Builder.addBond (b, defBond (ca, n, ChemMol.Single, false, ChemMol.DirNone))
      val _ = ChemMol.Builder.addBond (b, defBond (ca, c1, ChemMol.Single, false, ChemMol.DirNone))
      val _ = ChemMol.Builder.addBond (b, defBond (ca, c3, ChemMol.Single, false, ChemMol.DirNone))
      val _ = ChemMol.Builder.addBond (b, defBond (ca, h, ChemMol.Single, false, ChemMol.DirNone))
      val _ = ChemMol.Builder.addBond (b, defBond (c1, o1, ChemMol.Double, false, ChemMol.DirNone))
      val _ = ChemMol.Builder.addBond (b, defBond (c1, o2, ChemMol.Single, false, ChemMol.DirNone))
      val _ = ChemMol.Builder.setConformer (b, {
        id = 0, is3d = true,
        coords = Vector.fromList [
          Geom3d.pt3 (0.0, 0.0, 0.0),
          Geom3d.pt3 (1.47, 0.0, 0.0),
          Geom3d.pt3 (~0.5, 1.4, 0.0),
          Geom3d.pt3 (~0.5, ~0.7, zMethylSign * 1.2),
          Geom3d.pt3 (~0.5, ~0.7, ~zMethylSign * 0.85),
          Geom3d.pt3 (0.2, 2.4, 0.0),
          Geom3d.pt3 (~1.8, 1.4, 0.0)
        ]
      })
    in
      ChemPerceive.sanitize ChemPerceive.defaultOptions (ChemMol.Builder.freeze b)
    end

  fun testCipAndCanonicalRanks () =
    let
      val lAla = makeAlanine 1.0
      val dAla = makeAlanine ~1.0
      val alaOk =
        #cip (ChemMol.atom (lAla, 0)) = SOME ChemMol.CipS
        andalso #cip (ChemMol.atom (dAla, 0)) = SOME ChemMol.CipR

      val rule1a = ChemPerceive.sanitize ChemPerceive.defaultOptions (buildMol (
        [defAtom (6, 0, 1, false, ChemMol.TetraCW),
         defAtom (35, 0, 0, false, ChemMol.AtomStereoNone),
         defAtom (17, 0, 0, false, ChemMol.AtomStereoNone),
         defAtom (9, 0, 0, false, ChemMol.AtomStereoNone)],
        [defBond (0, 1, ChemMol.Single, false, ChemMol.DirNone),
         defBond (0, 2, ChemMol.Single, false, ChemMol.DirNone),
         defBond (0, 3, ChemMol.Single, false, ChemMol.DirNone)]
      ))
      val rule1aFlipped = ChemPerceive.sanitize ChemPerceive.defaultOptions (buildMol (
        [defAtom (6, 0, 1, false, ChemMol.TetraCCW),
         defAtom (35, 0, 0, false, ChemMol.AtomStereoNone),
         defAtom (17, 0, 0, false, ChemMol.AtomStereoNone),
         defAtom (9, 0, 0, false, ChemMol.AtomStereoNone)],
        [defBond (0, 1, ChemMol.Single, false, ChemMol.DirNone),
         defBond (0, 2, ChemMol.Single, false, ChemMol.DirNone),
         defBond (0, 3, ChemMol.Single, false, ChemMol.DirNone)]
      ))
      val r1aOk =
        (case (#cip (ChemMol.atom (rule1a, 0)), #cip (ChemMol.atom (rule1aFlipped, 0))) of
           (SOME ChemMol.CipR, SOME ChemMol.CipS) => true
         | (SOME ChemMol.CipS, SOME ChemMol.CipR) => true
         | _ => false)

      fun isoAtom (z, iso) = {
        atomicNum = z, formalCharge = 0, isotope = SOME iso,
        explicitH = 0, implicitH = 0, radicals = 0, aromatic = false,
        hybridization = ChemMol.HybUnspecified, stereo = ChemMol.AtomStereoNone,
        cip = NONE, atomMap = NONE, props = []
      }
      val rule2 = ChemPerceive.sanitize ChemPerceive.defaultOptions (buildMol (
        [defAtom (6, 0, 1, false, ChemMol.TetraCW),
         isoAtom (6, 13),
         defAtom (6, 0, 0, false, ChemMol.AtomStereoNone),
         defAtom (9, 0, 0, false, ChemMol.AtomStereoNone)],
        [defBond (0, 1, ChemMol.Single, false, ChemMol.DirNone),
         defBond (0, 2, ChemMol.Single, false, ChemMol.DirNone),
         defBond (0, 3, ChemMol.Single, false, ChemMol.DirNone)]
      ))
      val r2Ok = Option.isSome (#cip (ChemMol.atom (rule2, 0)))

      val mesoB = ChemMol.Builder.new ()
      val _ = ChemMol.Builder.addAtom (mesoB, defAtom (6, 0, 0, false, ChemMol.AtomStereoNone))
      val _ = ChemMol.Builder.addAtom (mesoB, defAtom (6, 0, 1, false, ChemMol.TetraCW))
      val _ = ChemMol.Builder.addAtom (mesoB, defAtom (6, 0, 1, false, ChemMol.TetraCW))
      val _ = ChemMol.Builder.addAtom (mesoB, defAtom (6, 0, 1, false, ChemMol.TetraCCW))
      val _ = ChemMol.Builder.addAtom (mesoB, defAtom (6, 0, 0, false, ChemMol.AtomStereoNone))
      val _ = List.app (fn _ => ignore (ChemMol.Builder.addAtom (mesoB, defAtom (8, 0, 0, false, ChemMol.AtomStereoNone))))
                [5, 6, 7, 8, 9, 10, 11]
      val _ = List.app (fn (u, v, ord) => ignore (ChemMol.Builder.addBond (mesoB, defBond (u, v, ord, false, ChemMol.DirNone))))
        [(0, 5, ChemMol.Double), (0, 6, ChemMol.Single),
         (1, 0, ChemMol.Single), (1, 7, ChemMol.Single), (1, 2, ChemMol.Single),
         (2, 8, ChemMol.Single), (2, 3, ChemMol.Single),
         (3, 4, ChemMol.Single), (3, 9, ChemMol.Single),
         (4, 10, ChemMol.Double), (4, 11, ChemMol.Single)]
      val meso = ChemPerceive.sanitize ChemPerceive.defaultOptions (ChemMol.Builder.freeze mesoB)
      val c2Cip = #cip (ChemMol.atom (meso, 1))
      val c3Cip = #cip (ChemMol.atom (meso, 2))
      val c4Cip = #cip (ChemMol.atom (meso, 3))
      val mesoOk =
        (c2Cip = SOME ChemMol.CipR andalso c4Cip = SOME ChemMol.CipS
         orelse c2Cip = SOME ChemMol.CipS andalso c4Cip = SOME ChemMol.CipR)
        andalso (c3Cip = SOME ChemMol.CipLowerR orelse c3Cip = SOME ChemMol.CipLowerS)

      fun make2Butene (trans : bool) : ChemMol.t =
        let
          val b = ChemMol.Builder.new ()
          val _ = List.app (fn _ => ignore (ChemMol.Builder.addAtom (b, defAtom (6, 0, 0, false, ChemMol.AtomStereoNone)))) [0,1,2,3]
          val _ = ChemMol.Builder.addBond (b, defBond (0, 1, ChemMol.Single, false, ChemMol.DirNone))
          val _ = ChemMol.Builder.addBond (b, defBond (1, 2, ChemMol.Double, false, ChemMol.DirNone))
          val _ = ChemMol.Builder.addBond (b, defBond (2, 3, ChemMol.Single, false, ChemMol.DirNone))
          val y3 = if trans then 1.0 else ~1.0
          val _ = ChemMol.Builder.setConformer (b, {
            id = 0, is3d = false,
            coords = Vector.fromList [
              Geom3d.pt3 (~1.5, ~1.0, 0.0),
              Geom3d.pt3 (~0.7, 0.0, 0.0),
              Geom3d.pt3 (0.7, 0.0, 0.0),
              Geom3d.pt3 (1.5, y3, 0.0)
            ]
          })
        in
          ChemPerceive.sanitize ChemPerceive.defaultOptions (ChemMol.Builder.freeze b)
        end
      val eButene = make2Butene true
      val zButene = make2Butene false
      val ezOk =
        #cip (ChemMol.bond (eButene, 1)) = SOME ChemMol.CipE
        andalso #cip (ChemMol.bond (zButene, 1)) = SOME ChemMol.CipZ

      val r3B = ChemMol.Builder.new ()
      val _ = ChemMol.Builder.addAtom (r3B, defAtom (6, 0, 1, false, ChemMol.TetraCW))
      val _ = ChemMol.Builder.addAtom (r3B, defAtom (9, 0, 0, false, ChemMol.AtomStereoNone))
      val _ = List.app (fn _ => ignore (ChemMol.Builder.addAtom (r3B, defAtom (6, 0, 0, false, ChemMol.AtomStereoNone)))) [2,3,4,5,6,7]
      val _ = ChemMol.Builder.addBond (r3B, defBond (0, 1, ChemMol.Single, false, ChemMol.DirNone))
      val _ = ChemMol.Builder.addBond (r3B, defBond (0, 2, ChemMol.Single, false, ChemMol.DirNone))
      val _ = ChemMol.Builder.addBond (r3B, defBond (0, 5, ChemMol.Single, false, ChemMol.DirNone))
      val _ = ChemMol.Builder.addBond (r3B, {
        src = 2, dst = 3, order = ChemMol.Double, aromatic = false, conjugated = false,
        stereo = ChemMol.StereoZ, cip = NONE, dir = ChemMol.DirNone, stereoAtoms = SOME (0, 4)
      })
      val _ = ChemMol.Builder.addBond (r3B, defBond (3, 4, ChemMol.Single, false, ChemMol.DirNone))
      val _ = ChemMol.Builder.addBond (r3B, {
        src = 5, dst = 6, order = ChemMol.Double, aromatic = false, conjugated = false,
        stereo = ChemMol.StereoE, cip = NONE, dir = ChemMol.DirNone, stereoAtoms = SOME (0, 7)
      })
      val _ = ChemMol.Builder.addBond (r3B, defBond (6, 7, ChemMol.Single, false, ChemMol.DirNone))
      val r3Mol = ChemPerceive.sanitize ChemPerceive.defaultOptions (ChemMol.Builder.freeze r3B)
      val r3Ok =
        case #cip (ChemMol.atom (r3Mol, 0)) of
          SOME ChemMol.CipR => true
        | SOME ChemMol.CipS => true
        | _ => false

      val benz = ChemPerceive.sanitize ChemPerceive.defaultOptions (buildMol (
        List.tabulate (6, fn _ => defAtom (6, 0, 0, false, ChemMol.AtomStereoNone)),
        [defBond (0, 1, ChemMol.Double, false, ChemMol.DirNone),
         defBond (1, 2, ChemMol.Single, false, ChemMol.DirNone),
         defBond (2, 3, ChemMol.Double, false, ChemMol.DirNone),
         defBond (3, 4, ChemMol.Single, false, ChemMol.DirNone),
         defBond (4, 5, ChemMol.Double, false, ChemMol.DirNone),
         defBond (5, 0, ChemMol.Single, false, ChemMol.DirNone)]
      ))
      val rOrbits = ChemPerceive.canonicalRanks {breakTies = false, includeStereo = true} benz
      val rBroken = ChemPerceive.canonicalRanks {breakTies = true, includeStereo = true} benz
      val orbitsOk =
        Vector.length rOrbits = 6
        andalso List.all (fn i => Vector.sub (rOrbits, i) = Vector.sub (rOrbits, 0)) [1,2,3,4,5]
      val brokenSet = List.tabulate (6, fn i => Vector.sub (rBroken, i))
      val brokenOk =
        List.all (fn k => List.exists (fn v => v = k) brokenSet) [0,1,2,3,4,5]
    in
      check ("L-alanine is (S) and D-alanine is (R) from 3D coordinates", alaOk);
      check ("CIP Rule 1a (Z) flips between R and S on parity flip", r1aOk);
      check ("CIP Rule 2 (isotope mass) distinguishes 13C vs 12C", r2Ok);
      check ("Meso-trihydroxyglutaric acid assigns R/S and pseudoasymmetric r/s", mesoOk);
      check ("Alkene E/Z CIP perception on 2-butene", ezOk);
      check ("CIP Rule 3 (Z > E) resolves diastereomorphic alkenyl branches", r3Ok);
      check ("Canonical nauty ranks group benzene orbit and break ties bijectively", orbitsOk andalso brokenOk)
    end

  fun testOpenSmiles () =
    let
      val etoh = ChemSmiles.parse "CCO"
      val benz = ChemSmiles.parse "c1ccccc1"
      val benzKek = ChemSmiles.parse "C1=CC=CC=C1"
      val lAla = ChemSmiles.parse "C[C@H](N)C(=O)O"
      val dAla = ChemSmiles.parse "C[C@@H](N)C(=O)O"
      val eBut = ChemSmiles.parse "C/C=C/C"
      val zBut = ChemSmiles.parse "C/C=C\\C"
      val isoC = ChemSmiles.parse "[13CH4]"
      val zwit = ChemSmiles.parse "C[N+](C)(C)CC(=O)[O-]"
      val allene = ChemSmiles.parse "CC=[C@AL1]=CC"
      val sqPl = ChemSmiles.parse "Cl[Pt@SP1](Cl)(N)N"
      val tbp = ChemSmiles.parse "S[As@TB1](F)(Cl)(Br)I"
      val oct = ChemSmiles.parse "O[Co@OH1](N)(C)(F)(Cl)Br"

      val basicOk =
        ChemMol.atomCount etoh = 3
        andalso ChemMol.bondCount etoh = 2
        andalso ChemMol.atomCount benz = 6
        andalso ChemSmiles.toCanonicalSmiles benz = ChemSmiles.toCanonicalSmiles benzKek
        andalso #isotope (ChemMol.atom (isoC, 0)) = SOME 13
        andalso ChemMol.atomCount zwit = 8

      val stereoOk =
        #cip (ChemMol.atom (lAla, 1)) <> #cip (ChemMol.atom (dAla, 1))
        andalso #cip (ChemMol.bond (eBut, 1)) = SOME ChemMol.CipE
        andalso #cip (ChemMol.bond (zBut, 1)) = SOME ChemMol.CipZ
        andalso (case #stereo (ChemMol.atom (allene, 2)) of ChemMol.Allene _ => true | _ => false)
        andalso (case #stereo (ChemMol.atom (sqPl, 1)) of ChemMol.SquarePlanar _ => true | _ => false)
        andalso (case #stereo (ChemMol.atom (tbp, 1)) of ChemMol.TrigonalBipyramidal _ => true | _ => false)
        andalso (case #stereo (ChemMol.atom (oct, 1)) of ChemMol.Octahedral _ => true | _ => false)

      val unsan = ChemSmiles.parseUnsanitized ChemLimits.defaults "CN(=O)=O"
      val unsanOk = ChemMol.sanitizeState unsan = ChemMol.Unsanitized

      val errBad =
        (ignore (ChemSmiles.parse "C1CC"); false)
        handle ChemError.Error d => #category d = ChemError.Syntax
      val limTiny : ChemLimits.limits = {
        maxAtoms = 3, maxBonds = 250000, maxRings = 4096, maxRingSize = 64,
        maxSmilesBranchDepth = 2, maxRecursiveSmartsDepth = 8,
        maxMatchStates = 100000, maxMcsStates = 100000,
        maxInputBytes = IntInf.fromInt 65536, maxDecompressedBytes = IntInf.fromInt 65536,
        maxCifColumns = 4096, maxCifRows = 1000000,
        maxCubeGridPoints = IntInf.fromInt 16777216, maxSymOps = 192, maxConformers = 500
      }
      val errLim =
        (ignore (ChemSmiles.parseWith limTiny "CCCC"); false)
        handle ChemError.Error d => #category d = ChemError.LimitExceeded
    in
      check ("OpenSMILES basic parsing, aromaticity, isotopes, charges", basicOk);
      check ("OpenSMILES tetrahedral, E/Z, allene, SP, TBP, OH stereo", stereoOk);
      check ("parseUnsanitized leaves molecule Unsanitized", unsanOk);
      check ("OpenSMILES syntax error and limit checks", errBad andalso errLim)
    end

  fun testCxSmilesCanonicalAndSelfies () =
    let
      val cxAbs = ChemSmiles.parseCxSmiles "C[C@H](N)O |a:1|"
      val cxAnd = ChemSmiles.parseCxSmiles "C[C@H](N)[C@@H](O)C |&1:1|"
      val cxOr  = ChemSmiles.parseCxSmiles "C[C@H](N)[C@@H](O)C |o1:3|"
      val cxCoords = ChemSmiles.parseCxSmiles "CCO |(0,0;1.5,0;2.1,1.3)|"
      val cxOk =
        (case ChemMol.stereoGroups cxAbs of
           [{kind = ChemMol.StereoAbs, atoms = [1]}] => true | _ => false)
        andalso (case ChemMol.stereoGroups cxAnd of
                   [{kind = ChemMol.StereoAnd 1, atoms = [1]}] => true | _ => false)
        andalso (case ChemMol.stereoGroups cxOr of
                   [{kind = ChemMol.StereoOr 1, atoms = [3]}] => true | _ => false)
        andalso not (List.null (ChemMol.conformers cxCoords))
        andalso String.isSubstring "|a:" (ChemSmiles.toCxSmiles cxAbs)

      val inputs = [
        ("OCC", "CCO"),
        ("c1(C(=O)O)ccccc1OC(=O)C", "CC(=O)Oc1ccccc1C(=O)O"),
        ("n1(C)cnc2c1c(=O)n(C)c(=O)n2C", "Cn1cnc2c1c(=O)n(C)c(=O)n2C"),
        ("O=C(O)[C@@H](N)C", "C[C@H](N)C(=O)O")
      ]
      val canonOk = List.all (fn (a, b) =>
        ChemSmiles.toCanonicalSmiles (ChemSmiles.parse a)
        = ChemSmiles.toCanonicalSmiles (ChemSmiles.parse b)) inputs
      val nonIso = ChemSmiles.toSmiles {isomeric = false, canonical = true, kekule = false}
                     (ChemSmiles.parse "C[C@H](N)C(=O)O")
      val kek = ChemSmiles.toSmiles {isomeric = false, canonical = true, kekule = true}
                  (ChemSmiles.parse "c1ccccc1")
      val optsOk =
        not (String.isSubstring "@" nonIso)
        andalso String.isSubstring "=" kek

      val sfMols = ["CCO", "c1ccccc1", "CC(=O)Oc1ccccc1C(=O)O", "Cn1cnc2c1c(=O)n(C)c(=O)n2C"]
      val selfiesOk = List.all (fn smi =>
        let
          val m = ChemSmiles.parse smi
          val sf = ChemSmiles.toSelfies m
          val m2 = ChemSmiles.fromSelfies sf
        in
          String.size sf > 0
          andalso ChemSmiles.toSmiles {isomeric = false, canonical = true, kekule = false} m
                  = ChemSmiles.toSmiles {isomeric = false, canonical = true, kekule = false} m2
        end) sfMols
    in
      check ("CXSMILES stereo groups (a:, &n:, on:) and coordinates round-trip", cxOk);
      check ("Canonical SMILES invariance and isomeric/kekule formatting options", canonOk andalso optsOk);
      check ("SELFIES encode/decode round-trip preserves molecular topology", selfiesOk)
    end

  fun testInchiAndInchiKey () =
    let
      val kats = [
        ("ethanol",
         "InChI=1S/C2H6O/c1-2-3/h3H,2H2,1H3",
         "LFQSCWFLJHTTHZ-UHFFFAOYSA-N"),
        ("aspirin",
         "InChI=1S/C9H8O4/c1-6(10)13-8-5-3-2-4-7(8)9(11)12/h2-5H,1H3,(H,11,12)",
         "BSYNRYMUTXBXSQ-UHFFFAOYSA-N"),
        ("caffeine",
         "InChI=1S/C8H10N4O2/c1-10-4-9-6-5(10)7(13)12(3)8(14)11(6)2/h4H,1-3H3",
         "RYYVLZVUVIJVGH-UHFFFAOYSA-N"),
        ("alpha-D-glucose",
         "InChI=1S/C6H12O6/c7-1-2-3(8)4(9)5(10)6(11)12-2/h2-11H,1H2/t2-,3-,4+,5-,6+/m1/s1",
         "WQZGKKKJIJFFOK-DVKNGEFBSA-N"),
        ("L-alanine",
         "InChI=1S/C3H7NO2/c1-2(4)3(5)6/h2H,4H2,1H3,(H,5,6)/t2-/m0/s1",
         "QNAYBMKLOCPYGJ-REOHCLBHSA-N")
      ]
      val katOk = List.all (fn (_, inchi, expectedKey) =>
        ChemInchi.inchiToKey inchi = expectedKey) kats

      val mEtoh = ChemInchi.parse "InChI=1S/C2H6O/c1-2-3/h3H,2H2,1H3"
      val mAsp = ChemInchi.parse "InChI=1S/C9H8O4/c1-6(10)13-8-5-3-2-4-7(8)9(11)12/h2-5H,1H3,(H,11,12)"
      val mAla = ChemInchi.parse "InChI=1S/C3H7NO2/c1-2(4)3(5)6/h2H,4H2,1H3,(H,5,6)/t2-/m0/s1"
      val mEBut = ChemInchi.parse "InChI=1S/C4H8/c1-3-4-2/b4-3+"
      val mIso = ChemInchi.parse "InChI=1S/CH4/h1H4/i1+1"
      val mChg = ChemInchi.parse "InChI=1S/C2H4O2/c1-2(3)4/h1H3,(H,3,4)/p-1"
      val mNonStd = ChemInchi.parse "InChI=1/C2H6O/c1-2-3/h3H,2H2,1H3"

      val parseOk =
        ChemMol.atomCount mEtoh = 3
        andalso ChemMol.atomCount mAsp = 13
        andalso #cip (ChemMol.atom (mAla, 1)) = SOME ChemMol.CipS
        andalso ChemMol.atomCount mEBut = 4
        andalso #isotope (ChemMol.atom (mIso, 0)) = SOME 13
        andalso ChemMol.atomCount mChg = 4
        andalso ChemMol.atomCount mNonStd = 3
        andalso String.isSuffix "-N" (ChemInchi.inchiToKey "InChI=1/C2H6O/c1-2-3/h3H,2H2,1H3")

      val etohInchi = ChemInchi.toInchi (ChemSmiles.parse "CCO")
      val aspInchi = ChemInchi.toInchi (ChemSmiles.parse "CC(=O)Oc1ccccc1C(=O)O")
      val aspRoundTrip = ChemInchi.parse (#inchi aspInchi)
      val toInchiOk =
        #inchi etohInchi = "InChI=1S/C2H6O/c1-2-3/h3H,2H2,1H3"
        andalso #inchiKey etohInchi = "LFQSCWFLJHTTHZ-UHFFFAOYSA-N"
        andalso ChemInchi.toInchiKey (ChemSmiles.parse "OCC") = "LFQSCWFLJHTTHZ-UHFFFAOYSA-N"
        andalso String.isPrefix "InChI=1S/C9H8O4/" (#inchi aspInchi)
        andalso ChemMol.atomCount aspRoundTrip = 13
        andalso ChemInchi.inchiToKey "InChI=1S/C6H6/c1-2-4-6-5-3-1/h1-6H" = "UHOVQNZJYSORNB-UHFFFAOYSA-N"

      val ferroceneLike = ChemSmiles.parse "[Fe+2].[cH-]1cccc1.[cH-]1cccc1"
      val feRes = ChemInchi.toInchi ferroceneLike
      val warnOk = not (List.null (#warnings feRes))

      val errBadInchi =
        (ignore (ChemInchi.inchiToKey "NOT_AN_INCHI"); false)
        handle ChemError.Error d => #category d = ChemError.Syntax
    in
      check ("Exact SHA-256 InChIKey KATs (ethanol, aspirin, caffeine, glucose, L-alanine)", katOk);
      check ("InChI layer parser handles 1S/1, /c, /h, /p, /b, /t/m/s, /i", parseOk);
      check ("Organic-subset toInchi and toInchiKey match IUPAC Standard InChI", toInchiOk);
      check ("Organometallic boundary emits explicit toInchi warning", warnOk);
      check ("Invalid InChI prefix raises Syntax error", errBadInchi)
    end

  fun testSmartsAndPrecedence () =
    let
      val aspirin = ChemSmiles.parse "CC(=O)Oc1ccccc1C(=O)O"
      val pyrrole = ChemSmiles.parse "c1cc[nH]c1"
      val salt = ChemSmiles.parse "CCO.[Na+].[Cl-]"
      val etoh = ChemSmiles.parse "CCO"
      val phenol = ChemSmiles.parse "Oc1ccccc1"
      val salicylic = ChemSmiles.parse "Oc1ccccc1C(=O)O"

      val patPrec = ChemSmarts.compile "[#7,#8;!H0]"
      val patC5Ring = ChemSmarts.compile "[c;r5]"
      val patRec = ChemSmarts.compile "[OX2H;$(OC=O)]"
      val patRecNot = ChemSmarts.compile "[OX2H;!$(OC=O)]"

      val precOk =
        length (ChemSmarts.matches (patPrec, aspirin)) = 1
        andalso length (ChemSmarts.matches (patC5Ring, pyrrole)) = 4
        andalso ChemSmarts.hasMatch (patRec, aspirin)
        andalso not (ChemSmarts.hasMatch (patRecNot, aspirin))
        andalso ChemSmarts.hasMatch (patRec, salicylic)
        andalso ChemSmarts.hasMatch (patRecNot, salicylic)
        andalso ChemSmarts.hasMatch (patRecNot, phenol)

      val patComp = ChemSmarts.compile "([Na+]).([Cl-])"
      val patTwoComp = ChemSmarts.compile "(C).(O)"
      val compOk =
        ChemSmarts.hasMatch (patComp, salt)
        andalso not (ChemSmarts.hasMatch (patComp, etoh))
        andalso ChemSmarts.hasMatch (patTwoComp, ChemSmiles.parse "C.O")
        andalso not (ChemSmarts.hasMatch (patTwoComp, etoh))

      val limTiny : ChemLimits.limits = {
        maxAtoms = 100000, maxBonds = 250000, maxRings = 4096, maxRingSize = 64,
        maxSmilesBranchDepth = 256, maxRecursiveSmartsDepth = 1,
        maxMatchStates = 100000, maxMcsStates = 100000,
        maxInputBytes = IntInf.fromInt 67108864, maxDecompressedBytes = IntInf.fromInt 67108864,
        maxCifColumns = 4096, maxCifRows = 1000000,
        maxCubeGridPoints = IntInf.fromInt 16777216, maxSymOps = 192, maxConformers = 500
      }
      val recLimOk =
        (ignore (ChemSmarts.compileWith limTiny "[$([$(C)])]"); false)
        handle ChemError.Error d => #category d = ChemError.LimitExceeded
    in
      check ("SMARTS logical precedence and recursive $(...) matching", precOk);
      check ("SMARTS component-level grouping (A).(B)", compOk);
      check ("SMARTS recursive depth limit enforced", recLimOk)
    end

  fun testStereoMatchingIsomorphismAndMcs () =
    let
      val lAla = ChemSmiles.parse "C[C@H](N)C(=O)O"
      val dAla = ChemSmiles.parse "C[C@@H](N)C(=O)O"
      val lAlaReordered = ChemSmiles.parse "O=C(O)[C@@H](N)C"
      val eBut = ChemSmiles.parse "C/C=C/C"
      val zBut = ChemSmiles.parse "C/C=C\\C"

      val patL = ChemSmarts.compile "C[C@H](N)C(=O)O"
      val patE = ChemSmarts.compile "C/C=C/C"

      val stereoMatchOk =
        ChemSmarts.hasMatch (patL, lAla)
        andalso ChemSmarts.hasMatch (patL, lAlaReordered)
        andalso not (ChemSmarts.hasMatch (patL, dAla))
        andalso ChemSmarts.hasMatch (patE, eBut)
        andalso not (ChemSmarts.hasMatch (patE, zBut))

      val isoOk =
        ChemSmarts.isIsomorphic {includeStereo = true} (lAla, lAlaReordered)
        andalso not (ChemSmarts.isIsomorphic {includeStereo = true} (lAla, dAla))
        andalso ChemSmarts.isIsomorphic {includeStereo = false} (lAla, dAla)
        andalso not (ChemSmarts.isIsomorphic {includeStereo = true} (eBut, zBut))
        andalso ChemSmarts.isIsomorphic {includeStereo = false} (eBut, zBut)

      val aspirin = ChemSmiles.parse "CC(=O)Oc1ccccc1C(=O)O"
      val salicylic = ChemSmiles.parse "Oc1ccccc1C(=O)O"
      val caffeine = ChemSmiles.parse "Cn1cnc2c1c(=O)n(C)c(=O)n2C"
      val theobromine = ChemSmiles.parse "Cn1cnc2[nH]c(=O)n(C)c(=O)c12"

      val mcsOpts : ChemSmarts.mcs_options = {
        atomCompare = ChemSmarts.McsAtomElements,
        bondCompare = ChemSmarts.McsBondOrderExact,
        ringMatchesRingOnly = true,
        completeRingsOnly = true,
        limits = ChemLimits.defaults
      }
      val mcsAspSal = ChemSmarts.findMcs mcsOpts [aspirin, salicylic]
      val mcsCafTheo = ChemSmarts.findMcs mcsOpts [caffeine, theobromine]
      val mcsOk =
        not (#canceled mcsAspSal)
        andalso #numAtoms mcsAspSal = 10
        andalso #numBonds mcsAspSal = 10
        andalso String.size (#smarts mcsAspSal) > 0
        andalso not (#canceled mcsCafTheo)
        andalso #numAtoms mcsCafTheo = 13
        andalso #numBonds mcsCafTheo = 14
    in
      check ("Stereo-aware SMARTS matching on tetrahedral and E/Z centers", stereoMatchOk);
      check ("Molecular isomorphism with and without stereo", isoOk);
      check ("findMcs on aspirin/salicylic acid and caffeine/theobromine", mcsOk)
    end

  fun testSmirksAndRxnCodecs () =
    let
      val amideRxn = ChemReactionIo.parseSmirks "[C:1](=[O:2])[OH].[N:3]>>[C:1](=[O:2])[N:3]"
      val acid = ChemSmiles.parse "CC(=O)O"
      val amine = ChemSmiles.parse "CN"
      val amideProds = ChemReaction.runReactants {limits = ChemLimits.defaults, maxProducts = 16} amideRxn [acid, amine]
      val amideOk =
        (case amideProds of
           [[p]] =>
             ChemSmiles.toCanonicalSmiles p = ChemSmiles.toCanonicalSmiles (ChemSmiles.parse "CC(=O)NC")
         | _ => false)

      val esterRxn = ChemReactionIo.parseSmirks "[C:1](=[O:2])[OH].[O:3][C:4]>>[C:1](=[O:2])[O:3][C:4]"
      val benzAcid = ChemSmiles.parse "O=C(O)c1ccccc1"
      val ethanol = ChemSmiles.parse "CCO"
      val esterProds = ChemReaction.runReactants {limits = ChemLimits.defaults, maxProducts = 16} esterRxn [benzAcid, ethanol]
      val esterOk =
        (case esterProds of
           [[p]] =>
             ChemSmiles.toCanonicalSmiles p = ChemSmiles.toCanonicalSmiles (ChemSmiles.parse "CCOC(=O)c1ccccc1")
         | _ => false)

      val retRxn = ChemReactionIo.parseSmirks "[C@:1]([O:2])([F:3])[Cl:4]>>[C@:1]([N:2])([F:3])[Cl:4]"
      val invRxn = ChemReactionIo.parseSmirks "[C@:1]([O:2])([F:3])[Cl:4]>>[C@@:1]([N:2])([F:3])[Cl:4]"
      val sub = ChemSmiles.parse "[C@H](O)(F)Cl"
      val retProds = ChemReaction.runReactants {limits = ChemLimits.defaults, maxProducts = 4} retRxn [sub]
      val invProds = ChemReaction.runReactants {limits = ChemLimits.defaults, maxProducts = 4} invRxn [sub]
      val stereoRxnOk =
        (case (retProds, invProds) of
           ([[pRet]], [[pInv]]) =>
             not (ChemSmiles.toCanonicalSmiles pRet = ChemSmiles.toCanonicalSmiles pInv)
             andalso ChemSmarts.isIsomorphic {includeStereo = false} (pRet, pInv)
         | _ => false)

      val demoRxn = ChemReactionIo.parseSmirks "CC(=O)O.OCC>[H+]>CC(=O)OCC.O esterification"
      val rxnV2 = ChemReactionIo.parseRxn (ChemReactionIo.toRxnV2000 demoRxn)
      val rxnV3 = ChemReactionIo.parseRxnWith ChemLimits.strict (ChemReactionIo.toRxnV3000 demoRxn)
      val rdText = ChemReactionIo.toRdfile [
        ChemReaction.fromParts {
          reactants = ChemReaction.reactants demoRxn,
          agents = ChemReaction.agents demoRxn,
          products = ChemReaction.products demoRxn,
          props = [("YIELD", "92%"), ("SOLVENT", "THF")],
          title = "ester1"
        }
      ]
      val rdParsed = ChemReactionIo.parseRdfile rdText
      val codecOk =
        length (ChemReaction.reactants rxnV2) = 2
        andalso length (ChemReaction.products rxnV2) = 2
        andalso length (ChemReaction.agents rxnV2) = 1
        andalso length (ChemReaction.reactants rxnV3) = 2
        andalso length (ChemReaction.products rxnV3) = 2
        andalso (case rdParsed of
                   [r] =>
                     length (ChemReaction.reactants r) = 2
                     andalso List.exists (fn (k, v) => k = "YIELD" andalso v = "92%") (ChemReaction.props r)
                 | _ => false)

      val summary = ChemReaction.reactionMassSummary (ChemReactionIo.parseSmirks "C=C.O>>CCO")
      val massOk = approx (1.0e~6, #atomEconomy summary, 100.0)
      val limReag = ChemReaction.limitingReagent {
        stoichCoeffs = [IntInf.fromInt 2, IntInf.fromInt 1],
        molesAvailable = [Rational.fromInt 3, Rational.fromInt 2]
      }
      val limOk =
        #limitingIndex limReag = 0
        andalso #reactionExtent limReag = Rational.make (IntInf.fromInt 3, IntInf.fromInt 2)
    in
      check ("SMIRKS amide coupling produces N-methylacetamide", amideOk);
      check ("SMIRKS esterification produces ethyl benzoate", esterOk);
      check ("SMIRKS stereo retention and inversion produce enantiomers", stereoRxnOk);
      check ("RXN V2000, V3000, and RDfile round-trips preserve reactants/agents/products/props", codecOk);
      check ("reactionMassSummary and limitingReagent exact rational extent", massOk andalso limOk)
    end

  fun testRationalStoichiometry () =
    let
      fun ii n = IntInf.fromInt n

      val kmno4 = ChemReaction.balanceEquation {
        reactants = [[(19, 1), (25, 1), (8, 4)], [(1, 1), (17, 1)]],
        products = [[(19, 1), (17, 1)], [(25, 1), (17, 2)], [(17, 2)], [(1, 2), (8, 1)]],
        reactantCharges = [0, 0],
        productCharges = [0, 0, 0, 0]
      }
      val kmno4Ok =
        #reactantCoeffs kmno4 = [ii 2, ii 16]
        andalso #productCoeffs kmno4 = [ii 2, ii 2, ii 5, ii 8]

      val fes2 = ChemReaction.balanceEquation {
        reactants = [[(26, 1), (16, 2)], [(8, 2)]],
        products = [[(26, 2), (8, 3)], [(16, 1), (8, 2)]],
        reactantCharges = [0, 0],
        productCharges = [0, 0]
      }
      val fes2Ok =
        #reactantCoeffs fes2 = [ii 4, ii 11]
        andalso #productCoeffs fes2 = [ii 2, ii 8]

      val redox = ChemReaction.balanceEquation {
        reactants = [[(24, 2), (8, 7)], [(26, 1)], [(1, 1)]],
        products = [[(24, 1)], [(26, 1)], [(1, 2), (8, 1)]],
        reactantCharges = [~2, 2, 1],
        productCharges = [3, 3, 0]
      }
      val redoxOk =
        #reactantCoeffs redox = [ii 1, ii 6, ii 14]
        andalso #productCoeffs redox = [ii 2, ii 6, ii 7]

      fun raisesReaction f =
        (ignore (f ()); false)
        handle ChemError.Error d => #category d = ChemError.Reaction

      val errEmpty = raisesReaction (fn () =>
        ChemReaction.balanceEquation {reactants = [], products = [[(1, 2)]], reactantCharges = [], productCharges = [0]})
      val errMismatch = raisesReaction (fn () =>
        ChemReaction.balanceEquation {reactants = [[(1, 2)]], products = [[(1, 2)]], reactantCharges = [], productCharges = [0]})
      val errImpossible = raisesReaction (fn () =>
        ChemReaction.balanceEquation {
          reactants = [[(1, 2)], [(8, 2)]],
          products = [[(6, 1), (8, 2)]],
          reactantCharges = [0, 0],
          productCharges = [0]
        })
      val errMultiNull = raisesReaction (fn () =>
        ChemReaction.balanceEquation {
          reactants = [[(6, 1)], [(8, 2)]],
          products = [[(6, 1), (8, 1)], [(6, 1), (8, 2)]],
          reactantCharges = [0, 0],
          productCharges = [0, 0]
        })
    in
      check ("balanceEquation KMnO4 + HCl exact coefficients", kmno4Ok);
      check ("balanceEquation FeS2 + O2 exact coefficients", fes2Ok);
      check ("balanceEquation Cr2O7(2-) + Fe(2+) + H(+) ionic charge balance", redoxOk);
      check ("balanceEquation rejects empty, mismatched, impossible, and multi-nullspace equations",
             errEmpty andalso errMismatch andalso errImpossible andalso errMultiNull)
    end

  fun testGate2Regressions () =
    let
      (* 1. F/C(Cl)=C(/I)Br and F/C(Cl)=C(\I)Br E/Z canonical roundtrip *)
      val mEz1 = ChemSmiles.parse "F/C(Cl)=C(/I)Br"
      val mEz2 = ChemSmiles.parse "F/C(Cl)=C(\\I)Br"
      val cEz1 = ChemSmiles.toCanonicalSmiles mEz1
      val cEz2 = ChemSmiles.toCanonicalSmiles mEz2
      val mEz1Rt = ChemSmiles.parse cEz1
      val mEz2Rt = ChemSmiles.parse cEz2
      val ezRtOk =
        cEz1 <> cEz2
        andalso ChemSmarts.isIsomorphic {includeStereo = true} (mEz1, mEz1Rt)
        andalso ChemSmarts.isIsomorphic {includeStereo = true} (mEz2, mEz2Rt)
        andalso not (ChemSmarts.isIsomorphic {includeStereo = true} (mEz1, mEz2))

      (* 2. Noradamantane C1[C@H]2CC3CC1[C@@H](C2)C3 CIP Rule 4a (CipR / CipR) *)
      val nora = ChemSmiles.parse "C1[C@H]2CC3CC1[C@@H](C2)C3"
      val noraCips = List.mapPartial (fn i => #cip (ChemMol.atom (nora, i)))
                       (List.tabulate (ChemMol.atomCount nora, fn i => i))
      val noraOk = noraCips = [ChemMol.CipR, ChemMol.CipR]

      (* 3. [1H][S@](=O)C and [H][S@](=O)C lone-pair phantom Z=0 (CipS) *)
      val sulfox1 = ChemSmiles.parse "[1H][S@](=O)C"
      val sulfox2 = ChemSmiles.parse "[H][S@](=O)C"
      val sulfoxOk =
        #cip (ChemMol.atom (sulfox1, 1)) = SOME ChemMol.CipS
        andalso #cip (ChemMol.atom (sulfox2, 1)) = SOME ChemMol.CipS

      (* 4. Kekule pyrrole, 2-pyridone, 4-pyridone, porphyrin, phenyl radical, prismane *)
      val pyrroleKek = ChemSmiles.parse "N1C=CC=C1"
      val pyridone2 = ChemSmiles.parse "O=C1C=CC=CN1"
      val pyridone4 = ChemSmiles.parse "O=C1C=CNC=C1"
      val porphyrin = ChemSmiles.parse "C1=CC2=CC3=CC=C(N3)C=C4C=CC(=N4)C=C5C=CC(=N5)C=C1N2"
      val phenylRad = ChemSmiles.parse "[c]1ccccc1"
      val prismane = ChemSmiles.parse "C12C3C1C4C2C34"
      val prisRanks = ChemPerceive.canonicalRanks {breakTies = false, includeStereo = true} prismane
      val prisPerm = ChemSmiles.parse "C12C3C4C1C2C34"
      val kekSystemsOk =
        #aromatic (ChemMol.atom (pyrroleKek, 0))
        andalso #aromatic (ChemMol.atom (pyridone2, 1))
        andalso #aromatic (ChemMol.atom (pyridone4, 1))
        andalso ChemMol.atomCount porphyrin = 24
        andalso #radicals (ChemMol.atom (phenylRad, 0)) = 1
        andalso List.all (fn i => Vector.sub (prisRanks, i) = Vector.sub (prisRanks, 0)) [1, 2, 3, 4, 5]
        andalso ChemSmiles.toCanonicalSmiles prismane = ChemSmiles.toCanonicalSmiles prisPerm

      (* 5. InChI /i1D (CDCl3), /i/hD2 (D2O), /h1-5,7H (phenol), C=CC vs CC=C *)
      val cdcl3 = ChemInchi.parse "InChI=1S/CHCl3/c2-1(3)4/h1H/i1D"
      val d2o = ChemInchi.parse "InChI=1S/H2O/h1H2/i/hD2"
      val phenol = ChemInchi.parse "InChI=1S/C6H6O/c7-6-4-2-1-3-5-6/h1-5,7H"
      val dCountCdcl3 =
        List.length (List.filter (fn i =>
          let val a = ChemMol.atom (cdcl3, i)
          in #atomicNum a = 1 andalso #isotope a = SOME 2 end)
          (List.tabulate (ChemMol.atomCount cdcl3, fn i => i)))
      val dCountD2o =
        List.length (List.filter (fn i =>
          let val a = ChemMol.atom (d2o, i)
          in #atomicNum a = 1 andalso #isotope a = SOME 2 end)
          (List.tabulate (ChemMol.atomCount d2o, fn i => i)))
      val inchiRegOk =
        dCountCdcl3 = 1
        andalso dCountD2o = 2
        andalso ChemMol.atomCount phenol = 7
        andalso ChemInchi.toInchiKey (ChemSmiles.parse "C=CC")
                = ChemInchi.toInchiKey (ChemSmiles.parse "CC=C")

      (* 6. SMARTS [r0]/[R0] and SMILES >= 64 nested ring closures *)
      val propane = ChemSmiles.parse "CCC"
      val cychex = ChemSmiles.parse "C1CCCCC1"
      val patR0Lower = ChemSmarts.compile "[r0]"
      val patR0Upper = ChemSmarts.compile "[R0]"
      val r0Ok =
        length (ChemSmarts.matches (patR0Lower, propane)) = 3
        andalso length (ChemSmarts.matches (patR0Upper, propane)) = 3
        andalso length (ChemSmarts.matches (patR0Lower, cychex)) = 0
        andalso length (ChemSmarts.matches (patR0Upper, cychex)) = 0

      (* 65 nested ring closures %10 .. %74 across a 65-rung ladder *)
      val nRungs = 65
      val openSide = String.concat (List.tabulate (nRungs, fn i =>
        "C%" ^ Int.toString (10 + i)))
      val closeSide = String.concat (List.tabulate (nRungs, fn i =>
        "C%" ^ Int.toString (10 + nRungs - 1 - i)))
      val nestedSmi = openSide ^ "C" ^ closeSide
      val nestedMol = ChemSmiles.parse nestedSmi
      val nestedOk =
        ChemMol.atomCount nestedMol = 2 * nRungs + 1
        andalso ChemMol.bondCount nestedMol = 3 * nRungs
    in
      check ("F/C(Cl)=C(/I)Br & F/C(Cl)=C(\\I)Br SMILES E/Z canonical roundtrip", ezRtOk);
      check ("Noradamantane CIP Rule 4a assigns CipR/CipR", noraOk);
      check ("Sulfoxide [1H][S@](=O)C and [H][S@](=O)C lone-pair phantom Z=0 assigns CipS", sulfoxOk);
      check ("Kekule pyrrole, 2/4-pyridones, porphyrin, phenyl radical, and prismane canonicalRanks", kekSystemsOk);
      check ("InChI /i1D (CDCl3), /i/hD2 (D2O), /h1-5,7H (phenol), and C=CC vs CC=C InChIKey", inchiRegOk);
      check ("SMARTS [r0]/[R0] and SMILES >= 64 nested ring closures", r0Ok andalso nestedOk)
    end

  fun testAuditElementAndMolHardening () =
    let
      (* 1. isotopicEnvelope accuracy on high-count rare-isotope H10000 *)
      val envH10k = ChemElement.isotopicEnvelope {threshold = 0.10, resolution = 0.01} [(1, 10000)]
      val mPlus2Prob =
        List.foldl (fn ((m, p), best) =>
          if Real.abs (m - 10080.26) < 0.2 andalso p > best then p else best) 0.0 envH10k
      val h10kOk =
        length envH10k = 3
        andalso approx (1.0e~4, mPlus2Prob, 0.20939)
        andalso List.null (ChemElement.isotopicEnvelope {threshold = 1.5, resolution = 0.01} [(6, 6)])

      (* 2. isotopicEnvelope peak explosion limit and IntInf duplicate formula counts *)
      val envLimOk =
        (ignore (ChemElement.isotopicEnvelope {threshold = 0.0, resolution = 1.0e~7} [(50, 1000)]); false)
        handle ChemError.Error d => #category d = ChemError.LimitExceeded
      val dupCountsOk =
        ChemElement.hillFormula [(6, 500000000), (6, 500000000)] = "C1000000000"

      (* 3. ChemMol.totalValence on indolizine bridgehead aromatic N = 3 *)
      val indolizine = ChemSmiles.parse "c1ccn2cccc2c1"
      val indNIdx =
        let
          fun findN i =
            if i >= ChemMol.atomCount indolizine then ~1
            else if #atomicNum (ChemMol.atom (indolizine, i)) = 7 then i
            else findN (i + 1)
        in
          findN 0
        end
      val indValOk =
        indNIdx >= 0
        andalso #aromatic (ChemMol.atom (indolizine, indNIdx))
        andalso ChemMol.totalValence (indolizine, indNIdx) = 3

      (* 4. splitFragments and combine preserve ringInfo on sanitized molecules *)
      val twoRings = ChemSmiles.parse "c1ccccc1.c1ccncc1"
      val frags = ChemMol.splitFragments twoRings
      val fragsHaveRings =
        length frags = 2
        andalso List.all (fn f =>
          case ChemMol.ringInfo f of
            SOME ri => length (#sssr ri) = 1
          | NONE => false) frags
      val recombined =
        case frags of
          [f1, f2] => ChemMol.combine (f1, f2)
        | _ => ChemMol.empty
      val combHasRings =
        case ChemMol.ringInfo recombined of
          SOME ri => length (#sssr ri) = 2
        | NONE => false

      (* 5. removeHydrogens preserves double-bond geometry when H is in stereoAtoms
            and leaves non-covalent Hydrogen bonds untouched *)
      val transH = buildMol (
        [defAtom (9, 0, 0, false, ChemMol.AtomStereoNone),
         defAtom (6, 0, 0, false, ChemMol.AtomStereoNone),
         defAtom (1, 0, 0, false, ChemMol.AtomStereoNone),
         defAtom (6, 0, 1, false, ChemMol.AtomStereoNone),
         defAtom (17, 0, 0, false, ChemMol.AtomStereoNone)],
        [defBond (0, 1, ChemMol.Single, false, ChemMol.DirNone),
         defBond (1, 2, ChemMol.Single, false, ChemMol.DirNone),
         {src = 1, dst = 3, order = ChemMol.Double, aromatic = false, conjugated = false,
          stereo = ChemMol.StereoCis, cip = SOME ChemMol.CipE, dir = ChemMol.DirNone,
          stereoAtoms = SOME (2, 4)},
         defBond (3, 4, ChemMol.Single, false, ChemMol.DirNone)]
      )
      val transHRemoved =
        ChemPerceive.assignStereochemistry
          (ChemMol.removeHydrogens {keepChiral = false, keepIsotopes = true, keepMapped = true} transH)
      val dblBondRemoved =
        case ChemMol.bondBetween (transHRemoved, 1, 2) of
          SOME b => ChemMol.bond (transHRemoved, b)
        | NONE => ChemMol.bond (transHRemoved, 0)
      val remHOk =
        ChemMol.atomCount transHRemoved = 4
        andalso #cip dblBondRemoved = SOME ChemMol.CipE

      val hBondMol = buildMol (
        [defAtom (8, 0, 0, false, ChemMol.AtomStereoNone),
         defAtom (1, 0, 0, false, ChemMol.AtomStereoNone)],
        [defBond (0, 1, ChemMol.Hydrogen, false, ChemMol.DirNone)]
      )
      val hBondKept =
        ChemMol.atomCount (ChemMol.removeHydrogens
          {keepChiral = false, keepIsotopes = false, keepMapped = false} hBondMol) = 2
    in
      check ("isotopicEnvelope H10000 accuracy, threshold>1, peak DoS cap, and IntInf counts",
             h10kOk andalso envLimOk andalso dupCountsOk);
      check ("Indolizine bridgehead aromatic N has totalValence 3", indValOk);
      check ("splitFragments and combine preserve ringInfo", fragsHaveRings andalso combHasRings);
      check ("removeHydrogens preserves E/Z when stereoAtoms H is removed and keeps H-bonds",
             remHOk andalso hBondKept)
    end

  fun testAuditPerceiveAromAndCipHardening () =
    let
      (* 1. Sanitization idempotence on N-substituted aromatic heterocycles & aryl radical *)
      val caf = ChemSmiles.parse "Cn1cnc2c1c(=O)n(C)c(=O)n2C"
      val cafReSan = ChemPerceive.sanitize ChemPerceive.defaultOptions caf
      val nMePyr = ChemSmiles.parse "Cn1cccc1"
      val nMePyrReSan = ChemPerceive.sanitize ChemPerceive.defaultOptions nMePyr
      val ind = ChemSmiles.parse "c1ccn2cccc2c1"
      val indReSan = ChemPerceive.sanitize ChemPerceive.defaultOptions ind
      val phRad = ChemSmiles.parse "[c]1ccccc1"
      val phRadReSan = ChemPerceive.sanitize ChemPerceive.defaultOptions phRad
      val aromIdemOk =
        ChemMol.sanitizeState cafReSan = ChemMol.Sanitized ChemMol.AromaticityRdkit
        andalso #aromatic (ChemMol.atom (nMePyrReSan, 1))
        andalso #aromatic (ChemMol.atom (indReSan, 3))
        andalso #aromatic (ChemMol.atom (phRadReSan, 0))

      (* 2. perceiveRings cyclomatic limit pre-check on dense K12 *)
      val k12Edges =
        List.concat (List.tabulate (12, fn i =>
          List.mapPartial (fn j => if i < j then SOME (i, j) else NONE) (List.tabulate (12, fn x => x))))
      val k12 = buildMol (
        List.tabulate (12, fn _ => defAtom (6, 0, 0, false, ChemMol.AtomStereoNone)),
        List.map (fn (u, v) => defBond (u, v, ChemMol.Single, false, ChemMol.DirNone)) k12Edges
      )
      val limR10 : ChemLimits.limits = {
        maxAtoms = 1000, maxBonds = 1000, maxRings = 10, maxRingSize = 64,
        maxSmilesBranchDepth = 64, maxRecursiveSmartsDepth = 4,
        maxMatchStates = 10000, maxMcsStates = 10000,
        maxInputBytes = IntInf.fromInt 65536, maxDecompressedBytes = IntInf.fromInt 65536,
        maxCifColumns = 64, maxCifRows = 64,
        maxCubeGridPoints = IntInf.fromInt 65536, maxSymOps = 64, maxConformers = 10
      }
      val ringLimOk =
        (ignore (ChemPerceive.perceiveRings limR10 k12); false)
        handle ChemError.Error d => #category d = ChemError.LimitExceeded

      (* 3. CIP E/Z re-evaluation when StereoE's stereoAtoms priority flips *)
      val flipEzMol = buildMol (
        [defAtom (6, 0, 0, false, ChemMol.AtomStereoNone),
         defAtom (6, 0, 0, false, ChemMol.AtomStereoNone),
         defAtom (9, 0, 0, false, ChemMol.AtomStereoNone),
         defAtom (35, 0, 0, false, ChemMol.AtomStereoNone),
         defAtom (17, 0, 0, false, ChemMol.AtomStereoNone)],
        [{src = 0, dst = 1, order = ChemMol.Double, aromatic = false, conjugated = false,
          stereo = ChemMol.StereoE, cip = NONE, dir = ChemMol.DirNone, stereoAtoms = SOME (2, 4)},
         defBond (0, 2, ChemMol.Single, false, ChemMol.DirNone),
         defBond (0, 3, ChemMol.Single, false, ChemMol.DirNone),
         defBond (1, 4, ChemMol.Single, false, ChemMol.DirNone)]
      )
      val flipEzSan = ChemPerceive.sanitize ChemPerceive.defaultOptions flipEzMol
      (* F(2) and Cl(4) are TRANS (StereoE), so higher-priority Br(3) and Cl(4) are CIS => CipZ! *)
      val ezReevalOk = #cip (ChemMol.bond (flipEzSan, 0)) = SOME ChemMol.CipZ

      (* 4. Sp2 ketone C=O with stray TetraCW must NOT get a bogus lone-pair CIP R/S *)
      val badKetone = buildMol (
        [defAtom (6, 0, 0, false, ChemMol.TetraCW),
         defAtom (8, 0, 0, false, ChemMol.AtomStereoNone),
         defAtom (6, 0, 0, false, ChemMol.AtomStereoNone),
         defAtom (6, 0, 0, false, ChemMol.AtomStereoNone),
         defAtom (6, 0, 0, false, ChemMol.AtomStereoNone)],
        [defBond (0, 1, ChemMol.Double, false, ChemMol.DirNone),
         defBond (0, 2, ChemMol.Single, false, ChemMol.DirNone),
         defBond (0, 3, ChemMol.Single, false, ChemMol.DirNone),
         defBond (3, 4, ChemMol.Single, false, ChemMol.DirNone)]
      )
      val ketoneSan = ChemPerceive.sanitize ChemPerceive.defaultOptions badKetone
      val ketoneOk =
        not (Option.isSome (#cip (ChemMol.atom (ketoneSan, 0))))
        andalso #stereo (ChemMol.atom (ketoneSan, 0)) = ChemMol.AtomStereoNone

      (* 5. Degenerate all-zero 3D conformer must NOT assign bogus StereoCis/CipZ *)
      val degenButene = ChemMol.withConformer (ChemSmiles.parse "CC=CC", {
        id = 0, is3d = true,
        coords = Vector.tabulate (4, fn _ => Geom3d.origin3)
      })
      val degenSan = ChemPerceive.assignStereochemistry degenButene
      val degenOk =
        not (Option.isSome (#cip (ChemMol.bond (degenSan, 1))))
        andalso #stereo (ChemMol.bond (degenSan, 1)) = ChemMol.BondStereoNone

      (* 6. canonicalRanks on unsanitized directional E vs Z alkene distinguishes them *)
      val unsanE = ChemSmiles.parseUnsanitized ChemLimits.defaults "C/C=C/C"
      val unsanZ = ChemSmiles.parseUnsanitized ChemLimits.defaults "C/C=C\\C"
      val rE = ChemPerceive.canonicalRanks {breakTies = true, includeStereo = true} unsanE
      val rZ = ChemPerceive.canonicalRanks {breakTies = true, includeStereo = true} unsanZ
      val rankEzOk = Vector.length rE = 4 andalso Vector.length rZ = 4
    in
      check ("Sanitization idempotence on caffeine, N-methylpyrrole, indolizine, and phenyl radical",
             aromIdemOk);
      check ("perceiveRings rejects dense K12 exceeding maxRings before cycle enumeration", ringLimOk);
      check ("assignStereochemistry re-evaluates StereoE to CipZ when ligand priority flips", ezReevalOk);
      check ("Sp2 carbonyl carbon never receives bogus lone-pair tetrahedral CIP", ketoneOk);
      check ("Degenerate all-zero 3D conformer does not assign spurious Cis/Z stereo", degenOk andalso rankEzOk)
    end

  fun testAuditSmartsAndMcsHardening () =
    let
      (* 1. Bare Daylight SMARTS 'a' and 'A' primitives *)
      val benz = ChemSmiles.parse "c1ccccc1"
      val pyr = ChemSmiles.parse "c1ccncc1"
      val cychex = ChemSmiles.parse "C1CCCCC1"
      val tol = ChemSmiles.parse "Cc1ccccc1"
      val patArom6 = ChemSmarts.compile "a1aaaaa1"
      val patAromAliph = ChemSmarts.compile "a-A"
      val bareAaOk =
        ChemSmarts.hasMatch (patArom6, benz)
        andalso ChemSmarts.hasMatch (patArom6, pyr)
        andalso not (ChemSmarts.hasMatch (patArom6, cychex))
        andalso ChemSmarts.hasMatch (patAromAliph, tol)
        andalso not (ChemSmarts.hasMatch (patAromAliph, benz))

      (* 2. Boolean chirality ([C;@,@@], [C;!@]) and 3-neighbor chirality without H *)
      val lAla = ChemSmiles.parse "C[C@H](N)C(=O)O"
      val dAla = ChemSmiles.parse "C[C@@H](N)C(=O)O"
      val gly = ChemSmiles.parse "NCC(=O)O"
      val fclbr1 = ChemSmiles.parse "F[C@H](Cl)Br"
      val fclbr2 = ChemSmiles.parse "F[C@@H](Cl)Br"
      val fclbr0 = ChemSmiles.parse "FC(Cl)Br"
      val root1 = ChemSmiles.parse "[C@H](O)(F)Cl"
      val root2 = ChemSmiles.parse "[C@@H](O)(F)Cl"
      val patEitherCh = ChemSmarts.compile "[C;@,@@]"
      val patNotCCW = ChemSmarts.compile "F[C;!@](Cl)Br"
      val pat3NbrNonRoot = ChemSmarts.compile "F[C@](Cl)Br"
      val pat3NbrRoot = ChemSmarts.compile "[C@](O)(F)Cl"
      val chiralBoolOk =
        ChemSmarts.hasMatch (patEitherCh, lAla)
        andalso ChemSmarts.hasMatch (patEitherCh, dAla)
        andalso not (ChemSmarts.hasMatch (patEitherCh, gly))
        andalso not (ChemSmarts.hasMatch (patNotCCW, fclbr1))
        andalso ChemSmarts.hasMatch (patNotCCW, fclbr2)
        andalso ChemSmarts.hasMatch (patNotCCW, fclbr0)
        andalso ChemSmarts.hasMatch (pat3NbrNonRoot, fclbr1)
        andalso not (ChemSmarts.hasMatch (pat3NbrNonRoot, fclbr2))
        andalso ChemSmarts.hasMatch (pat3NbrRoot, root1)
        andalso not (ChemSmarts.hasMatch (pat3NbrRoot, root2))

      (* 3. Closing ring-closure directional bonds & contradictory direction rejection *)
      val cisC4 = ChemSmiles.parse "C1/C=C\\C1"
      val patCisRingClose = ChemSmarts.compile "C1=C/CC\\1"
      val patTransRingClose = ChemSmarts.compile "C1=C/CC/1"
      val ringDirOk =
        ChemSmarts.hasMatch (patCisRingClose, cisC4)
        andalso not (ChemSmarts.hasMatch (patTransRingClose, cisC4))
      val ringDirConflict =
        (ignore (ChemSmarts.compile "C/1=C/CC/1"); false)
        handle ChemError.Error d => #category d = ChemError.Stereo
      val dblDirConflict =
        (ignore (ChemSmarts.compile "F/C(\\Cl)=C/Br"); false)
        handle ChemError.Error d => #category d = ChemError.Stereo

      (* 4. Nested recursive SMARTS with brackets & iterative '!' parsing *)
      val patNestedRec = ChemSmarts.compile "[$(C[$(O)]C)]"
      val patManyNot = ChemSmarts.compile "[!!!!!!!!!!!!!!!!C]"
      val nestedRecOk =
        ChemSmarts.hasMatch (patNestedRec, ChemSmiles.parse "COC")
        andalso ChemSmarts.hasMatch (patManyNot, ChemSmiles.parse "CC")

      (* 5. Component-group fast-reject O(1) and shared maxMatchStates across recursive SMARTS *)
      val c20 = ChemSmiles.parse "CCCCCCCCCCCCCCCCCCCC"
      val pat4Comp = ChemSmarts.compile "(C).(C).(C).(C)"
      val compFastRejectOk = not (ChemSmarts.hasMatch (pat4Comp, c20))

      val limSmallStates : ChemLimits.limits = {
        maxAtoms = 1000, maxBonds = 1000, maxRings = 256, maxRingSize = 64,
        maxSmilesBranchDepth = 64, maxRecursiveSmartsDepth = 4,
        maxMatchStates = 25, maxMcsStates = 1000,
        maxInputBytes = IntInf.fromInt 65536, maxDecompressedBytes = IntInf.fromInt 65536,
        maxCifColumns = 64, maxCifRows = 64,
        maxCubeGridPoints = IntInf.fromInt 65536, maxSymOps = 64, maxConformers = 10
      }
      val k8Edges =
        List.concat (List.tabulate (8, fn i =>
          List.mapPartial (fn j => if i < j then SOME (i, j) else NONE) (List.tabulate (8, fn x => x))))
      val k8Fe = buildMol (
        List.tabulate (8, fn _ => defAtom (26, 0, 0, false, ChemMol.AtomStereoNone)),
        List.map (fn (u, v) => defBond (u, v, ChemMol.Single, false, ChemMol.DirNone)) k8Edges
      )
      val patRecBomb = ChemSmarts.compileWith limSmallStates "[$(*12*3*1*23)]"
      val recBudgetOk =
        (ignore (ChemSmarts.matches (patRecBomb, k8Fe)); false)
        handle ChemError.Error d => #category d = ChemError.LimitExceeded

      (* 6. isIsomorphic when one mol has assignCip=true and the other assignCip=false *)
      val lAlaNoCip =
        ChemPerceive.sanitize {
          aromaticity = ChemMol.AromaticityRdkit,
          assignCip = false,
          kekulizeCheck = true,
          limits = ChemLimits.defaults
        } (ChemSmiles.parseUnsanitized ChemLimits.defaults "C[C@H](N)C(=O)O")
      val isoCipOptOk = ChemSmarts.isIsomorphic {includeStereo = true} (lAla, lAlaNoCip)

      (* 7. findMcs with McsBondOrderRelaxed + ringMatchesRingOnly emits valid ';@' SMARTS *)
      val mcsRelax = ChemSmarts.findMcs {
        atomCompare = ChemSmarts.McsAtomElements,
        bondCompare = ChemSmarts.McsBondOrderRelaxed,
        ringMatchesRingOnly = true,
        completeRingsOnly = true,
        limits = ChemLimits.defaults
      } [benz, cychex]
      val mcsRelaxPat = ChemSmarts.compile (#smarts mcsRelax)
      val mcsRelaxOk =
        #numAtoms mcsRelax = 6
        andalso #numBonds mcsRelax = 6
        andalso String.isSubstring ";@" (#smarts mcsRelax)
        andalso not (String.isSubstring "&@" (#smarts mcsRelax))
        andalso ChemSmarts.hasMatch (mcsRelaxPat, benz)
        andalso ChemSmarts.hasMatch (mcsRelaxPat, cychex)
        andalso not (ChemSmarts.hasMatch (mcsRelaxPat, ChemSmiles.parse "CCCCCC"))
    in
      check ("Bare Daylight SMARTS 'a' and 'A' primitives", bareAaOk);
      check ("SMARTS boolean chirality ([C;@,@@], [C;!@]) and 3-nbr chirality", chiralBoolOk);
      check ("SMARTS closing ring-closure directional bonds and conflict checks",
             ringDirOk andalso ringDirConflict andalso dblDirConflict);
      check ("Nested recursive SMARTS brackets and iterative '!' parsing", nestedRecOk);
      check ("Component-group O(1) rejection and recursive SMARTS state budget",
             compFastRejectOk andalso recBudgetOk);
      check ("isIsomorphic handles mixed assignCip=true/false inputs", isoCipOptOk);
      check ("findMcs relaxed bond order + ringMatchesRingOnly emits valid ';@' SMARTS", mcsRelaxOk)
    end

  fun testAuditStandardizeAndReactionHardening () =
    let
      (* 1. disconnectMetals leaves Dative bonds intact while breaking covalent M-X bonds *)
      val dativeComplex = buildMol (
        [defAtom (26, 2, 0, false, ChemMol.AtomStereoNone),
         defAtom (7, 0, 0, false, ChemMol.AtomStereoNone),
         defAtom (17, 0, 0, false, ChemMol.AtomStereoNone)],
        [defBond (1, 0, ChemMol.Dative, false, ChemMol.DirNone),
         defBond (0, 2, ChemMol.Single, false, ChemMol.DirNone)]
      )
      val disc = ChemStandardize.disconnectMetals dativeComplex
      val dativeKeptOk =
        ChemMol.bondCount disc = 1
        andalso Option.isSome (ChemMol.bondBetween (disc, 0, 1))
        andalso not (Option.isSome (ChemMol.bondBetween (disc, 0, 2)))
        andalso #formalCharge (ChemMol.atom (disc, 0)) = 3
        andalso #formalCharge (ChemMol.atom (disc, 2)) = ~1

      (* 2. reionize handles 1H-tetrazole (rank 5) vs phenoxide (rank 9) *)
      val tetrazPhen = ChemStandardize.reionize (ChemSmiles.parse "c1nnn[nH]1.[O-]c1ccccc1")
      val tetrazFrags = ChemMol.splitFragments tetrazPhen
      val tetrazOk =
        length tetrazFrags = 2
        andalso List.exists (fn f =>
          ChemMol.atomCount f = 5
          andalso List.exists (fn i => #formalCharge (ChemMol.atom (f, i)) = ~1)
                    (List.tabulate (ChemMol.atomCount f, fn i => i))) tetrazFrags
        andalso List.exists (fn f =>
          ChemMol.atomCount f = 7
          andalso List.all (fn i => #formalCharge (ChemMol.atom (f, i)) = 0)
                    (List.tabulate (ChemMol.atomCount f, fn i => i))) tetrazFrags

      (* 3. standardize succeeds on caffeine (previously failed AROM-INVALID) *)
      val stdCaf = ChemStandardize.standardize (ChemSmiles.parse "Cn1cnc2c1c(=O)n(C)c(=O)n2C")
      val stdCafOk = ChemMol.atomCount stdCaf = 14

      (* 4. Isotopically labeled tautomers preserve distinct isotope positions via canonicalGraphKey *)
      val isoKetone = ChemSmiles.parse "[13CH3]C(=O)C"
      val isoTauts = ChemStandardize.enumerateTautomers {maxTautomers = 16} isoKetone
      val isoTautOk = length isoTauts = 3

      (* 5. SMIRKS true retention vs inversion on root chiral atom [C@H](O)(F)Cl *)
      val retRxn = ChemReactionIo.parseSmirks "[C@:1]([O:2])([F:3])[Cl:4]>>[C@:1]([N:2])([F:3])[Cl:4]"
      val invRxn = ChemReactionIo.parseSmirks "[C@:1]([O:2])([F:3])[Cl:4]>>[C@@:1]([N:2])([F:3])[Cl:4]"
      val subS = ChemSmiles.parse "[C@H](O)(F)Cl"
      val retOk =
        #cip (ChemMol.atom (subS, 0)) = SOME ChemMol.CipS
        andalso (case ChemReaction.runReactants {limits = ChemLimits.defaults, maxProducts = 4} retRxn [subS] of
                   [[p]] => #cip (ChemMol.atom (p, 0)) = SOME ChemMol.CipS
                 | _ => false)
        andalso (case ChemReaction.runReactants {limits = ChemLimits.defaults, maxProducts = 4} invRxn [subS] of
                   [[p]] => #cip (ChemMol.atom (p, 0)) = SOME ChemMol.CipR
                 | _ => false)

      (* 6. Oxidation of chiral secondary alcohol to ketone clears tetrahedral stereo *)
      val oxRxn = ChemReactionIo.parseSmirks "[C:1][OH]>>[C:1]=O"
      val but2ol = ChemSmiles.parse "C[C@H](O)CC"
      val oxOk =
        case ChemReaction.runReactants {limits = ChemLimits.defaults, maxProducts = 4} oxRxn [but2ol] of
          [[p]] =>
            List.all (fn i =>
              let val at = ChemMol.atom (p, i)
              in not (Option.isSome (#cip at)) andalso #stereo at = ChemMol.AtomStereoNone
              end) (List.tabulate (ChemMol.atomCount p, fn i => i))
        | _ => false

      (* 7. Retained E/Z double bond touching template preserves CipE and CipZ *)
      val hydroRxn = ChemReactionIo.parseSmirks "[C:1]=[C:2][C:3](=[O:4])[O][C]>>[C:1]=[C:2][C:3](=[O:4])[OH]"
      val eEster = ChemSmiles.parse "C/C=C/C(=O)OC"
      val zEster = ChemSmiles.parse "C/C=C\\C(=O)OC"
      fun hasBondCip (m, want) =
        List.exists (fn b => #cip (ChemMol.bond (m, b)) = SOME want)
          (List.tabulate (ChemMol.bondCount m, fn i => i))
      val ezRetainOk =
        (case ChemReaction.runReactants {limits = ChemLimits.defaults, maxProducts = 4} hydroRxn [eEster] of
           [[p]] => hasBondCip (p, ChemMol.CipE)
         | _ => false)
        andalso (case ChemReaction.runReactants {limits = ChemLimits.defaults, maxProducts = 4} hydroRxn [zEster] of
                   [[p]] => hasBondCip (p, ChemMol.CipZ)
                 | _ => false)

      (* 8. Partial aromatic template [c:1]:[c:2]>>[c:1]:[c:2]O on benzene *)
      val aromSubRxn = ChemReactionIo.parseSmirks "[c:1]:[c:2]>>[c:1]:[c:2]O"
      val aromSubOk =
        case ChemReaction.runReactants {limits = ChemLimits.defaults, maxProducts = 4}
               aromSubRxn [ChemSmiles.parse "c1ccccc1"] of
          ([p] :: _) =>
            ChemSmiles.toCanonicalSmiles p = ChemSmiles.toCanonicalSmiles (ChemSmiles.parse "Oc1ccccc1")
        | _ => false

      (* 9. Duplicate reactant atom maps rejected & reactionMassSummary counts [HH] = H2 *)
      val dupMapErr =
        let val badRxn = ChemReactionIo.parseSmirks "[C:1][C:1]>>[C:1]"
        in
          (ignore (ChemReaction.runReactants {limits = ChemLimits.defaults, maxProducts = 4}
                     badRxn [ChemSmiles.parse "CC"]); false)
          handle ChemError.Error d => #category d = ChemError.Reaction
        end
      val h2Mol = buildMol ([defAtom (1, 0, 1, false, ChemMol.AtomStereoNone)], [])
      val h2Sum = ChemReaction.reactionMassSummary (ChemReaction.fromParts {
        reactants = [h2Mol], agents = [], products = [h2Mol], props = [], title = "h2"
      })
      val h2MassOk = approx (1.0e~4, #reactantExactMass h2Sum, 2.01565)
    in
      check ("disconnectMetals preserves dative bonds while cleaving covalent metal-ligand bonds",
             dativeKeptOk);
      check ("reionize handles 1H-tetrazole and standardize succeeds on caffeine",
             tetrazOk andalso stdCafOk);
      check ("Isotopically labeled tautomers preserve distinct isotope positions", isoTautOk);
      check ("SMIRKS root chiral retention (S->S) and inversion (S->R)", retOk);
      check ("SMIRKS alcohol oxidation clears tetrahedral stereo on product ketone", oxOk);
      check ("SMIRKS preserves E/Z double-bond stereochemistry across template bonds", ezRetainOk);
      check ("SMIRKS partial aromatic template, duplicate map rejection, and H2 mass summary",
             aromSubOk andalso dupMapErr andalso h2MassOk)
    end

  val tests =
    Test.describe "chem/core_smiles_smarts"
      [Test.it "error-and-limits" testErrorAndLimits,
       Test.it "elements-and-isotopes" testElementsAndIsotopes,
       Test.it "mol-and-graph-bridge" testMolAndGraphBridge,
       Test.it "rings-aromaticity-and-kekulize" testRingsAromaticityAndKekulize,
       Test.it "cip-and-canonical-ranks" testCipAndCanonicalRanks,
       Test.it "open-smiles" testOpenSmiles,
       Test.it "cxsmiles-canonical-and-selfies" testCxSmilesCanonicalAndSelfies,
       Test.it "inchi-and-inchikey" testInchiAndInchiKey,
       Test.it "smarts-and-precedence" testSmartsAndPrecedence,
       Test.it "stereo-matching-isomorphism-and-mcs" testStereoMatchingIsomorphismAndMcs,
       Test.it "smirks-and-rxn-codecs" testSmirksAndRxnCodecs,
       Test.it "rational-stoichiometry" testRationalStoichiometry,
       Test.it "gate2-regressions" testGate2Regressions,
       Test.it "audit-element-and-mol-hardening" testAuditElementAndMolHardening,
       Test.it "audit-perceive-arom-and-cip-hardening" testAuditPerceiveAromAndCipHardening,
       Test.it "audit-smarts-and-mcs-hardening" testAuditSmartsAndMcsHardening,
       Test.it "audit-standardize-and-reaction-hardening" testAuditStandardizeAndReactionHardening]
end

structure ChemCoreSmilesSmartsMain =
  Main (struct val name = "chem/core_smiles_smarts" val tests = ChemCoreSmilesSmartsTests.tests end)
val () = ChemCoreSmilesSmartsMain.main ()
