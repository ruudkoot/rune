(* libraries: test/unit compress io pretty geom3d chem chem/io *)
(* Consolidated unit tests for ChemMolFile, ChemStandardize, ChemFormat, ChemRepl,
   ChemFingerprint, and ChemDescriptor. *)
structure ChemFormatsFpDescTests =
struct
  val check = Expect.that

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun testMolFileAndCodecs () =
    let
      val lAla = ChemSmiles.parseCxSmiles "C[C@H](N)C(=O)O |a:1|"
      val rac = ChemSmiles.parseCxSmiles "C[C@H](N)[C@@H](O)C |&1:1|"
      val v2Text = ChemMolFile.toMolV2000 lAla
      val v2Parsed = ChemMolFile.parseMol v2Text
      val v3Text = ChemMolFile.toMolV3000 rac
      val v3Parsed = ChemMolFile.parseMolWith ChemLimits.strict v3Text
      val mdlOk =
        String.isSubstring "V2000" v2Text
        andalso ChemMol.atomCount v2Parsed = ChemMol.atomCount lAla
        andalso String.isSubstring "V3000" v3Text
        andalso String.isSubstring "STEABS" (ChemMolFile.toMolV3000 lAla)
        andalso ChemMol.atomCount v3Parsed = ChemMol.atomCount rac
        andalso not (List.null (ChemMol.stereoGroups v3Parsed))

      val asp = ChemSmiles.parse "CC(=O)Oc1ccccc1C(=O)O"
      val mol2Text = ChemMolFile.toMol2 asp
      val mol2Parsed = ChemMolFile.parseMol2 mol2Text
      val mol2Ok =
        String.isSubstring "@<TRIPOS>MOLECULE" mol2Text
        andalso ChemMol.atomCount mol2Parsed = 13
        andalso ChemMol.bondCount mol2Parsed = 13

      val xyzWater =
        "3\nwater\n"
        ^ "O 0.0000 0.0000 0.0000\n"
        ^ "H 0.9572 0.0000 0.0000\n"
        ^ "H -0.2399 0.9266 0.0000\n"
      val wXyz = ChemMolFile.parseXyz xyzWater
      val wBonded = ChemMolFile.perceiveBonds ChemLimits.defaults wXyz
      val wRound = ChemMolFile.parseXyz (ChemMolFile.toXyz wBonded)
      val extXyz =
        "2\nLattice=\"10.0 0.0 0.0 0.0 10.0 0.0 0.0 0.0 10.0\" Properties=species:S:1:pos:R:3\n"
        ^ "C 0.0 0.0 0.0\n"
        ^ "O 1.128 0.0 0.0\n"
      val coExt = ChemMolFile.parseXyz extXyz
      val xyzOk =
        ChemMol.atomCount wXyz = 3
        andalso ChemMol.bondCount wBonded = 2
        andalso ChemMol.atomCount wRound = 3
        andalso ChemMol.atomCount coExt = 2
        andalso Option.isSome (ChemMol.getProp (coExt, "Lattice"))

      val cmlText = ChemMolFile.toCml asp
      val cmlParsed = ChemMolFile.parseCml cmlText
      val ccText = ChemMolFile.toCommonChemJson asp
      val ccParsed = ChemMolFile.parseCommonChemJson ccText
      val cmlJsonOk =
        String.isSubstring "<molecule" cmlText
        andalso ChemMol.atomCount cmlParsed = 13
        andalso ChemMol.bondCount cmlParsed = 13
        andalso String.isSubstring "\"commonchem\"" ccText
        andalso ChemMol.atomCount ccParsed = 13
        andalso ChemMol.bondCount ccParsed = 13
    in
      check ("MDL V2000 and V3000 with enhanced stereo collections", mdlOk);
      check ("Tripos MOL2 round-trip", mol2Ok);
      check ("XYZ and extXYZ parsing plus perceiveBonds", xyzOk);
      check ("CML XML and CommonChem JSON round-trips", cmlJsonOk)
    end

  fun testSdfAndCompressedStreaming () =
    let
      val m1 = ChemMol.setProp (ChemMol.withTitle (ChemSmiles.parse "CCO", "ethanol"), "ID", "1")
      val m2 = ChemMol.setProp (ChemMol.withTitle (ChemSmiles.parse "c1ccccc1", "benzene"), "ID", "2")
      val sdfStr = ChemMolFile.toSdf [m1, m2]
      val sdfList = ChemMolFile.parseSdf sdfStr
      val sdfBytes = Byte.stringToBytes sdfStr

      fun drainStream strm =
        let
          fun loop acc =
            case ChemMolFile.SdfStream.next strm of
              NONE => (ChemMolFile.SdfStream.close strm; List.rev acc)
            | SOME m => loop (m :: acc)
        in
          loop []
        end

      val rawSdf = drainStream (ChemMolFile.SdfStream.openSource ChemLimits.defaults (ByteSource.fromBytes sdfBytes))
      val gzBytes = Gzip.compress Deflate.Default sdfBytes
      val gzSdf = drainStream (ChemMolFile.SdfStream.openSource ChemLimits.defaults (ByteSource.fromBytes gzBytes))
      val bz2Bytes = Bzip2.compress Bzip2.defaultBlockSize sdfBytes
      val bz2Sdf = drainStream (ChemMolFile.SdfStream.openSource ChemLimits.defaults (ByteSource.fromBytes bz2Bytes))
      val xzBytes = Xz.compress Xz.defaultEncodeOptions sdfBytes
      val xzSdf = drainStream (ChemMolFile.SdfStream.openSource ChemLimits.defaults (ByteSource.fromBytes xzBytes))
      val zstBytes = Zstd.compress Deflate.Default sdfBytes
      val zstSdf = drainStream (ChemMolFile.SdfStream.openSource ChemLimits.defaults (ByteSource.fromBytes zstBytes))

      fun checkTwo [a, b] =
            ChemMol.atomCount a = 3
            andalso ChemMol.getProp (a, "ID") = SOME "1"
            andalso ChemMol.atomCount b = 6
            andalso ChemMol.getProp (b, "ID") = SOME "2"
        | checkTwo _ = false

      val fmtOk =
        ChemFormat.detectFormat {filename = SOME "lib.sdf.gz", content = ""} = SOME ChemFormat.Sdf
        andalso ChemFormat.detectFormat {filename = SOME "x.mol2.zst", content = ""} = SOME ChemFormat.Mol2
        andalso ChemFormat.decompressBytes ChemLimits.defaults gzBytes = sdfBytes
        andalso ChemFormat.decompressBytes ChemLimits.defaults bz2Bytes = sdfBytes
        andalso ChemFormat.decompressBytes ChemLimits.defaults xzBytes = sdfBytes
        andalso ChemFormat.decompressBytes ChemLimits.defaults zstBytes = sdfBytes
        andalso ChemMol.atomCount (ChemFormat.readMol ChemLimits.defaults {
                  filename = SOME "etoh.smi.gz",
                  content = Byte.bytesToString (Gzip.compress Deflate.Default (Byte.stringToBytes "CCO"))
                }) = 3
        andalso ChemFormat.writeMol ChemFormat.Smiles (ChemSmiles.parse "OCC") = "CCO"
    in
      check ("SDF batch parse and SdfStream raw/gz/bz2/xz/zst streaming",
             checkTwo sdfList andalso checkTwo rawSdf andalso checkTwo gzSdf
             andalso checkTwo bz2Sdf andalso checkTwo xzSdf andalso checkTwo zstSdf);
      check ("ChemFormat detection, decompression (.gz/.bz2/.xz/.zst), and dispatch", fmtOk)
    end

  fun testStandardize () =
    let
      val frag = ChemStandardize.largestFragment (ChemSmiles.parse "CCO.O.[Na+]")
      val noSalt = ChemStandardize.stripSalts (ChemSmiles.parse "c1ccccc1.[Na+].[Cl-]")
      val unchg = ChemStandardize.uncharge (ChemSmiles.parse "CC(=O)[O-]")
      val normNitro = ChemStandardize.normalize (ChemSmiles.parseUnsanitized ChemLimits.defaults "CN(=O)=O")
      val reion = ChemStandardize.reionize (ChemSmiles.parse "O=C(O)c1ccc([O-])cc1")
      val disconn = ChemStandardize.disconnectMetals (ChemSmiles.parseUnsanitized ChemLimits.defaults "[Na]OC(=O)C")
      val stdMol = ChemStandardize.standardize (ChemSmiles.parseUnsanitized ChemLimits.defaults "[Na]OC(=O)c1ccc(N(=O)=O)cc1.O")

      val basicStdOk =
        ChemSmiles.toCanonicalSmiles frag = "CCO"
        andalso ChemSmiles.toCanonicalSmiles noSalt = "c1ccccc1"
        andalso ChemSmiles.toCanonicalSmiles unchg = ChemSmiles.toCanonicalSmiles (ChemSmiles.parse "CC(=O)O")
        andalso ChemSmiles.toCanonicalSmiles normNitro = ChemSmiles.toCanonicalSmiles (ChemSmiles.parse "C[N+](=O)[O-]")
        andalso ChemSmiles.toCanonicalSmiles reion = ChemSmiles.toCanonicalSmiles (ChemSmiles.parse "O=C([O-])c1ccc(O)cc1")
        andalso ChemSmiles.toCanonicalSmiles disconn = ChemSmiles.toCanonicalSmiles (ChemSmiles.parse "CC(=O)[O-].[Na+]")
        andalso ChemSmiles.toCanonicalSmiles stdMol = ChemSmiles.toCanonicalSmiles (ChemSmiles.parse "O=C(O)c1ccc([N+](=O)[O-])cc1")

      val tauts = ChemStandardize.enumerateTautomers {maxTautomers = 16} (ChemSmiles.parse "CC(=O)C")
      val canTaut = ChemStandardize.canonicalTautomer (ChemSmiles.parse "Oc1ccccn1")
      val tautOk =
        length tauts >= 2
        andalso ChemSmiles.toCanonicalSmiles canTaut = ChemSmiles.toCanonicalSmiles (ChemSmiles.parse "O=c1cccc[nH]1")

      val asp = ChemSmiles.parse "CC(=O)Oc1ccccc1C(=O)O"
      val murcko = ChemStandardize.murckoScaffold asp
      val murckoGen = ChemStandardize.murckoGeneric (ChemSmiles.parse "Cc1cccnc1")
      val brics = ChemStandardize.bricsDecomposeWith ChemSmiles.toCanonicalSmiles (ChemSmiles.parse "CC(=O)OCC")
      val recap = ChemStandardize.recapDecomposeWith ChemSmiles.toCanonicalSmiles (ChemSmiles.parse "CC(=O)OCC")
      val scaffOk =
        ChemSmiles.toCanonicalSmiles murcko = "c1ccccc1"
        andalso ChemSmiles.toCanonicalSmiles murckoGen = "C1CCCCC1"
        andalso length brics = 3
        andalso length recap = 3
    in
      check ("ChemStandardize largestFragment, stripSalts, uncharge, normalize, reionize, disconnectMetals, standardize",
             basicStdOk);
      check ("ChemStandardize tautomer enumeration and canonicalTautomer", tautOk);
      check ("ChemStandardize Murcko scaffolds, BRICS, and RECAP decomposition", scaffOk)
    end

  fun testFormatDocsAndRepl () =
    let
      val etoh = ChemSmiles.parse "CCO"
      val rxn = ChemReactionIo.parseSmirks "C.O>>CO"
      val docMol = Pretty.render 80 (ChemFormat.molToDoc {ascii = true, maxAtoms = 10} etoh)
      val docRxn = Pretty.render 80 (ChemFormat.reactionToDoc {ascii = true, maxAtoms = 10} rxn)
      val () = ChemRepl.installPrinters ()
      val savedOpts = ChemRepl.getPrintOptions ()
      val () = ChemRepl.ascii := true
      val syncedOpts = ChemRepl.getPrintOptions ()
      val replMol = Pretty.render 80 (ChemRepl.prettyMol etoh)
      val replRxn = Pretty.render 80 (ChemRepl.prettyReaction rxn)
      val () = ChemRepl.setPrintOptions {maxAtoms = 10, ascii = false, showFormula = false, showProperties = false}
      val compactMol = Pretty.render 80 (ChemRepl.prettyMol etoh)
      val () = ChemRepl.setPrintOptions savedOpts
    in
      check ("ChemFormat Pretty.doc formatters and ChemRepl printers render formulas and reactions",
             String.isSubstring "C2H6O" docMol
             andalso String.isSubstring "Reaction" docRxn
             andalso String.isSubstring "C2H6O" replMol
             andalso String.isSubstring "Reaction" replRxn
             andalso #ascii syncedOpts = true
             andalso not (String.isSubstring "C2H6O" compactMol)
             andalso not (!ChemRepl.ascii)
             andalso #showFormula (ChemRepl.getPrintOptions ()) = true)
    end

  fun testBitVectAndCountOps () =
    let
      val bv1 = ChemFingerprint.fromOnBits (64, [0, 2, 33, 63])
      val bv2 = ChemFingerprint.fromOnBits (64, [2, 3, 33])
      val ws = ChemFingerprint.toWord32Vector bv1
      val bv1Rt = ChemFingerprint.fromWord32Vector (64, ws)
      val bvAnd = ChemFingerprint.bitAnd (bv1, bv2)
      val bvOr = ChemFingerprint.bitOr (bv1, bv2)
      val bvXor = ChemFingerprint.bitXor (bv1, bv2)
      val cv1 : ChemFingerprint.count_vect = [(0w1, 2), (0w2, 1)]
      val cv2 : ChemFingerprint.count_vect = [(0w1, 1), (0w2, 1)]
      val folded = ChemFingerprint.foldCountVect 64 [(0w65, 2), (0w3, 1)]
      val opsOk =
        ChemFingerprint.numBits bv1 = 64
        andalso ChemFingerprint.popcount bv1 = 4
        andalso ChemFingerprint.getBit (bv1, 33)
        andalso not (ChemFingerprint.getBit (bv1, 1))
        andalso ChemFingerprint.onBits bv1Rt = [0, 2, 33, 63]
        andalso ChemFingerprint.onBits bvAnd = [2, 33]
        andalso ChemFingerprint.onBits bvOr = [0, 2, 3, 33, 63]
        andalso ChemFingerprint.onBits bvXor = [0, 3, 63]
        andalso ChemFingerprint.onBits folded = [1, 3]
        andalso ChemFingerprint.countTotal cv1 = 3
        andalso approx (1.0e~12, ChemFingerprint.countTanimoto (cv1, cv2), 2.0 / 3.0)
        andalso approx (1.0e~12, ChemFingerprint.countDice ([(0w1, 2)], cv2), 0.5)

      val a = ChemFingerprint.fromOnBits (64, [1, 2])
      val b = ChemFingerprint.fromOnBits (64, [2, 3])
      val bulk = ChemFingerprint.bulkTanimoto (a, Vector.fromList [a, b, ChemFingerprint.emptyBitVect 64])
      val simOk =
        approx (1.0e~12, ChemFingerprint.tanimoto (a, b), 1.0 / 3.0)
        andalso approx (1.0e~12, ChemFingerprint.dice (a, b), 0.5)
        andalso approx (1.0e~12, ChemFingerprint.cosine (a, a), 1.0)
        andalso approx (1.0e~12, ChemFingerprint.tversky {alpha = 1.0, beta = 1.0} (a, b), 1.0 / 3.0)
        andalso approx (1.0e~12, ChemFingerprint.tversky {alpha = 1.0, beta = 0.0} (a, b), 0.5)
        andalso approx (1.0e~12, Vector.sub (bulk, 0), 1.0)
        andalso approx (1.0e~12, Vector.sub (bulk, 1), 1.0 / 3.0)
        andalso approx (1.0e~12, Vector.sub (bulk, 2), 0.0)
    in
      check ("BitVect and CountVect operations and conversions", opsOk);
      check ("Tanimoto, Dice, Cosine, Tversky, and bulkTanimoto similarity metrics", simOk)
    end

  fun testMolecularFingerprintsClusteringAndMaxMin () =
    let
      val asp = ChemSmiles.parse "CC(=O)Oc1ccccc1C(=O)O"
      val sal = ChemSmiles.parse "Oc1ccccc1C(=O)O"
      val etoh = ChemSmiles.parse "CCO"
      val meoh = ChemSmiles.parse "CO"
      val benz = ChemSmiles.parse "c1ccccc1"
      val caf = ChemSmiles.parse "Cn1cnc2c1c(=O)n(C)c(=O)n2C"

      val ecfpCfg = {radius = 2, nBits = 2048, useChirality = false, useBondTypes = true, featureMode = false}
      val fcfpCfg = {radius = 2, nBits = 2048, useChirality = false, useBondTypes = true, featureMode = true}
      val fpAspE = ChemFingerprint.morgan ecfpCfg asp
      val fpSalE = ChemFingerprint.morgan ecfpCfg sal
      val fpEtohE = ChemFingerprint.morgan ecfpCfg etoh
      val fpAspF = ChemFingerprint.morgan fcfpCfg asp
      val bitInfoRes = ChemFingerprint.morganWithBitInfo
        {radius = 2, nBits = 1024, useChirality = true, useBondTypes = true, featureMode = false}
        (ChemSmiles.parse "C[C@H](N)C(=O)O")
      val cnt = ChemFingerprint.morganCount
        {radius = 2, useChirality = false, useBondTypes = true, featureMode = false} asp

      val morganOk =
        ChemFingerprint.popcount fpAspE > 0
        andalso ChemFingerprint.popcount fpAspF > 0
        andalso ChemFingerprint.tanimoto (fpAspE, fpSalE) > ChemFingerprint.tanimoto (fpAspE, fpEtohE)
        andalso length (#bitInfo bitInfoRes) = ChemFingerprint.popcount (#fp bitInfoRes)
        andalso ChemFingerprint.countTotal cnt > 0

      val maccsCno = ChemFingerprint.maccs166 (ChemSmiles.parse "CNO")
      val maccsAsp = ChemFingerprint.maccs166 asp
      val pathFp = ChemFingerprint.rdkitPath {minPath = 1, maxPath = 7, nBits = 2048} asp
      val apFp = ChemFingerprint.atomPair {minLen = 1, maxLen = 30, nBits = 2048} asp
      val ttFp = ChemFingerprint.topologicalTorsion {nBits = 2048} caf
      val otherFpOk =
        ChemFingerprint.numBits maccsCno = 167
        andalso not (ChemFingerprint.getBit (maccsCno, 0))
        andalso ChemFingerprint.getBit (maccsCno, 161)
        andalso ChemFingerprint.popcount maccsAsp > 10
        andalso ChemFingerprint.popcount pathFp > 10
        andalso ChemFingerprint.popcount apFp > 10
        andalso ChemFingerprint.popcount ttFp > 5

      val libFps = Vector.fromList (List.map (ChemFingerprint.morgan ecfpCfg) [asp, sal, etoh, meoh, benz, caf])
      val clusters = ChemFingerprint.butinaCluster {cutoff = 0.7} libFps
      val totalClustered = List.foldl (fn (c, acc) => acc + length c) 0 clusters
      val picks = ChemFingerprint.maxMinPick {count = 3, seed = 0w42} libFps
      val clusterPickOk =
        totalClustered = 6
        andalso length clusters >= 2
        andalso length picks = 3
        andalso List.nth (picks, 0) <> List.nth (picks, 1)
        andalso List.nth (picks, 1) <> List.nth (picks, 2)
    in
      check ("Morgan ECFP/FCFP, morganCount, and morganWithBitInfo", morganOk);
      check ("MACCS-166, rdkitPath, atomPair, and topologicalTorsion", otherFpOk);
      check ("Butina clustering and MaxMin diversity picking", clusterPickOk)
    end

  fun testPhysicochemicalAndAlerts () =
    let
      val asp = ChemSmiles.parse "CC(=O)Oc1ccccc1C(=O)O"
      val etoh = ChemSmiles.parse "CCO"
      val acet = ChemSmiles.parse "CC(=O)[O-]"
      val naph = ChemSmiles.parse "c1ccc2ccccc2c1"
      val dmso = ChemSmiles.parse "CS(=O)C"

      val basicOk =
        ChemDescriptor.molecularFormula etoh = "C2H6O"
        andalso approx (1.0e~4, ChemDescriptor.exactMass (ChemSmiles.parse "O"), 18.010564684)
        andalso approx (0.05, ChemDescriptor.molWt etoh, 46.069)
        andalso ChemDescriptor.heavyAtomCount asp = 13
        andalso ChemDescriptor.formalCharge acet = ~1
        andalso approx (1.0e~12, ChemDescriptor.fractionCsp3 (ChemSmiles.parse "CC(=O)O"), 0.5)

      val cripBenz = ChemDescriptor.crippenLogPAndMR (ChemSmiles.parse "c1ccccc1")
      val tpsaEtoh = ChemDescriptor.tpsa {includeSandP = false} etoh
      val tpsaDmso0 = ChemDescriptor.tpsa {includeSandP = false} dmso
      val tpsaDmso1 = ChemDescriptor.tpsa {includeSandP = true} dmso
      val qedAsp = ChemDescriptor.qed asp
      val physOk =
        #logP cripBenz > 1.0 andalso #logP cripBenz < 2.5
        andalso #mr cripBenz > 20.0
        andalso approx (0.05, tpsaEtoh, 20.23)
        andalso tpsaDmso1 > tpsaDmso0
        andalso ChemDescriptor.hbd asp = 1
        andalso ChemDescriptor.hba asp >= 3
        andalso ChemDescriptor.rotatableBonds (ChemSmiles.parse "CCCC") = 1
        andalso ChemDescriptor.aromaticRings naph = 2
        andalso ChemDescriptor.lipinskiViolations asp = 0
        andalso ChemDescriptor.veberPass asp
        andalso ChemDescriptor.ghosePass asp
        andalso qedAsp > 0.4 andalso qedAsp < 0.9

      val quinone = ChemSmiles.parse "O=C1C=CC(=O)C=C1"
      val aldehyde = ChemSmiles.parse "CC=O"
      val alertsOk =
        not (List.null (ChemDescriptor.painsAlerts quinone))
        andalso not (List.null (ChemDescriptor.brenkAlerts aldehyde))
        andalso List.null (ChemDescriptor.painsAlerts etoh)
    in
      check ("Formula, exactMass, molWt, heavyAtomCount, formalCharge, fractionCsp3", basicOk);
      check ("Crippen LogP/MR, Ertl TPSA, HBD/HBA, Lipinski/Veber/Ghose/QED", physOk);
      check ("PAINS and Brenk structural alerts", alertsOk)
    end

  fun testTopologicalElectronicAnd3d () =
    let
      val butane = ChemSmiles.parse "CCCC"
      val benz = ChemSmiles.parse "c1ccccc1"
      val etoh = ChemSmiles.parse "CCO"
      val topoOk =
        ChemDescriptor.wienerIndex butane = IntInf.fromInt 10
        andalso approx (0.02, ChemDescriptor.balabanJ benz, 3.0)
        andalso approx (0.02, ChemDescriptor.bertzCT etoh, 2.754888)
        andalso ChemDescriptor.zagrebM1 butane = 10
        andalso ChemDescriptor.zagrebM2 butane = 8
        andalso approx (0.02, ChemDescriptor.kappa1 etoh, 2.96)
        andalso approx (0.02, ChemDescriptor.kappa2 etoh, 1.96)
        andalso approx (0.02, ChemDescriptor.kappa3 etoh, 1.96)
        andalso approx (0.02, ChemDescriptor.chi0v etoh, 2.15432)
        andalso approx (0.02, ChemDescriptor.chi1v etoh, 1.023335)

      val qEtoh = ChemDescriptor.gasteigerCharges {nIter = 12} etoh
      val etohH = ChemMol.addHydrogens {explicitOnly = false, addCoords = false} etoh
      val qEtohH = ChemDescriptor.gasteigerCharges {nIter = 12} etohH
      val qSum = Vector.foldl (op+) 0.0 qEtohH
      val gasteigerOk =
        Vector.length qEtoh = 3
        andalso Vector.sub (qEtoh, 2) < ~0.3
        andalso Vector.length qEtohH = 9
        andalso approx (1.0e~9, qSum, 0.0)

      val linear = ChemMol.withConformer (butane, {
        id = 0, is3d = true,
        coords = Vector.fromList [
          Geom3d.pt3 (~2.25, 0.0, 0.0),
          Geom3d.pt3 (~0.75, 0.0, 0.0),
          Geom3d.pt3 (0.75, 0.0, 0.0),
          Geom3d.pt3 (2.25, 0.0, 0.0)
        ]
      })
      val pmiRes = ChemDescriptor.pmi linear 0
      val sasaRes = ChemDescriptor.sasa {probeRadius = 1.4, nSpherePoints = 162} linear 0
      val sumPerAtom = Vector.foldl (op+) 0.0 (#perAtom sasaRes)
      val shapeOk =
        approx (1.0e~9, #pmi1 pmiRes, 0.0)
        andalso #pmi2 pmiRes > 10.0
        andalso #pmi2 pmiRes <= #pmi3 pmiRes + 1.0e~9
        andalso approx (1.0e~9, #npr1 pmiRes, 0.0)
        andalso approx (1.0e~9, #npr2 pmiRes, 1.0)
        andalso #total sasaRes > 100.0
        andalso Vector.length (#perAtom sasaRes) = 4
        andalso approx (1.0e~9, sumPerAtom, #total sasaRes)
    in
      check ("Topological indices (Wiener, BalabanJ, BertzCT, Zagreb, Kappa1-3, Chi0v-1v)", topoOk);
      check ("Gasteiger PEOE charges and charge conservation", gasteigerOk);
      check ("PMI/NPR principal moments and Shrake-Rupley SASA", shapeOk)
    end

  fun testGate2Regressions () =
    let
      (* ChemStandardize.uncharge on aromatic azole anions [n-]1cccc1 and [n-]1nnnn1 *)
      val pyrrAnion = ChemStandardize.uncharge (ChemSmiles.parse "[n-]1cccc1")
      val tetrazAnion = ChemStandardize.uncharge (ChemSmiles.parse "[n-]1nnnn1")
      val unchgAzoleOk =
        ChemSmiles.toCanonicalSmiles pyrrAnion = ChemSmiles.toCanonicalSmiles (ChemSmiles.parse "[nH]1cccc1")
        andalso ChemSmiles.toCanonicalSmiles tetrazAnion = ChemSmiles.toCanonicalSmiles (ChemSmiles.parse "[nH]1nnnn1")
        andalso ChemDescriptor.formalCharge pyrrAnion = 0
        andalso ChemDescriptor.formalCharge tetrazAnion = 0

      (* ChemDescriptor.pmi / sasa reject non-finite coordinates with ChemError.Format *)
      val badMol = ChemMol.withConformer (ChemSmiles.parse "C", {
        id = 0, is3d = true,
        coords = Vector.fromList [Geom3d.pt3 (Real.posInf, 0.0, 0.0)]
      })
      val pmiErrOk =
        (ignore (ChemDescriptor.pmi badMol 0); false)
        handle ChemError.Error d => #category d = ChemError.Format
      val sasaErrOk =
        (ignore (ChemDescriptor.sasa {probeRadius = 1.4, nSpherePoints = 92} badMol 0); false)
        handle ChemError.Error d => #category d = ChemError.Format
    in
      check ("ChemStandardize.uncharge neutralizes [n-]1cccc1 and [n-]1nnnn1", unchgAzoleOk);
      check ("ChemDescriptor.pmi and sasa raise ChemError.Format on non-finite coordinates",
             pmiErrOk andalso sasaErrOk)
    end

  fun testSliceBHardening () =
    let
      fun rejectsWith (cat : ChemError.category) (f : unit -> 'a) : bool =
        (ignore (f ()); false)
        handle ChemError.Error err => #category err = cat
             | _ => false

      (* Fingerprint bit-size guards and 0/0 empty bitset similarity *)
      val fpCapsOk =
        rejectsWith ChemError.Format (fn () => ChemFingerprint.emptyBitVect 0)
        andalso rejectsWith ChemError.Format (fn () => ChemFingerprint.emptyBitVect ~8)
        andalso rejectsWith ChemError.LimitExceeded (fn () => ChemFingerprint.emptyBitVect 20000000)

      val e64 = ChemFingerprint.emptyBitVect 64
      val emptySimOk =
        approx (1.0e~12, ChemFingerprint.tanimoto (e64, e64), 1.0)
        andalso approx (1.0e~12, ChemFingerprint.dice (e64, e64), 0.0)
        andalso approx (1.0e~12, ChemFingerprint.cosine (e64, e64), 0.0)
        andalso approx (1.0e~12, ChemFingerprint.tversky {alpha = 1.0, beta = 1.0} (e64, e64), 1.0)

      (* countTanimoto/countDice normalize unsorted/duplicate inputs and reject negative counts *)
      val unsortedCv : ChemFingerprint.count_vect = [(0w5, 1), (0w1, 1), (0w1, 1)]
      val canonicalCv : ChemFingerprint.count_vect = [(0w1, 2), (0w5, 1)]
      val countNormOk =
        approx (1.0e~12, ChemFingerprint.countTanimoto (unsortedCv, canonicalCv), 1.0)
        andalso approx (1.0e~12, ChemFingerprint.countDice (unsortedCv, canonicalCv), 1.0)
        andalso rejectsWith ChemError.Format (fn () =>
          ChemFingerprint.countTanimoto ([(0w1, ~1)], canonicalCv))
        andalso rejectsWith ChemError.Format (fn () =>
          ChemFingerprint.countDice (canonicalCv, [(0w2, ~3)]))

      (* Morgan early-exit on huge radius & RDKit path termination when minPath > diameter *)
      val benz = ChemSmiles.parse "c1ccccc1"
      val fpR10 = ChemFingerprint.morgan {
        radius = 10, nBits = 1024, useChirality = false, useBondTypes = true, featureMode = false
      } benz
      val fpR10k = ChemFingerprint.morgan {
        radius = 10000, nBits = 1024, useChirality = false, useBondTypes = true, featureMode = false
      } benz
      val fpHighMin = ChemFingerprint.rdkitPath {minPath = 20, maxPath = 25, nBits = 512} benz
      val fpPerfOk =
        ChemFingerprint.onBits fpR10 = ChemFingerprint.onBits fpR10k
        andalso ChemFingerprint.popcount fpHighMin = 0

      (* ChemDescriptor: thiol HBD, triangle-corrected Kappa3, BFS Wiener index, Gasteiger huge nIter & noble gas *)
      val thiolHbd = ChemDescriptor.hbd (ChemSmiles.parse "CCS")
      val k3MeCycProp = ChemDescriptor.kappa3 (ChemSmiles.parse "CC1CC1")
      val k3Bicyclo = ChemDescriptor.kappa3 (ChemSmiles.parse "C12CC1C2")
      val wiBenz = ChemDescriptor.wienerIndex benz
      val wiIsobut = ChemDescriptor.wienerIndex (ChemSmiles.parse "CC(C)C")
      val wiDisconn = ChemDescriptor.wienerIndex (ChemSmiles.parse "C.C")

      val eth = ChemSmiles.parse "CCO"
      val g200 = ChemDescriptor.gasteigerCharges {nIter = 200} eth
      val g1M = ChemDescriptor.gasteigerCharges {nIter = 1000000} eth
      val gAr = ChemDescriptor.gasteigerCharges {nIter = 12} (ChemSmiles.parse "[Ar]")
      val gastOk =
        Vector.length g200 = Vector.length g1M
        andalso approx (1.0e~12, Vector.sub (g200, 0), Vector.sub (g1M, 0))
        andalso approx (1.0e~12, Vector.sub (g200, 2), Vector.sub (g1M, 2))
        andalso Vector.length gAr = 1 andalso approx (1.0e~12, Vector.sub (gAr, 0), 0.0)

      (* PMI scaling avoids intermediate overflow on 1e80 coordinates; SASA caps nSpherePoints & probeRadius *)
      val ccBig = ChemMol.withConformer (ChemSmiles.parse "CC", {
        id = 0, is3d = true,
        coords = Vector.fromList [Geom3d.pt3 (0.0, 0.0, 0.0), Geom3d.pt3 (1.0e80, 0.0, 0.0)]
      })
      val pmiBig = ChemDescriptor.pmi ccBig 0
      val pmiScaleOk =
        Real.isFinite (#pmi1 pmiBig) andalso Real.isFinite (#pmi2 pmiBig) andalso Real.isFinite (#pmi3 pmiBig)
        andalso approx (1.0e~9, #npr1 pmiBig, 0.0)
        andalso approx (1.0e~9, #npr2 pmiBig, 1.0)

      val sasaCapsOk =
        rejectsWith ChemError.LimitExceeded (fn () =>
          ChemDescriptor.sasa {probeRadius = 1.4, nSpherePoints = 2000000} ccBig 0)
        andalso rejectsWith ChemError.Format (fn () =>
          ChemDescriptor.sasa {probeRadius = 1.0e9, nSpherePoints = 92} ccBig 0)
    in
      check ("ChemFingerprint nBits caps and 0/0 empty bitset similarities", fpCapsOk andalso emptySimOk);
      check ("ChemFingerprint countTanimoto/countDice normalization and negative-count rejection", countNormOk);
      check ("ChemFingerprint Morgan huge-radius early exit and RDKit high-minPath termination", fpPerfOk);
      check ("ChemDescriptor thiol HBD, triangle-corrected Kappa3, and exact Wiener index",
             thiolHbd = 1
             andalso approx (1.0e~6, k3MeCycProp, 2.0 / 9.0)
             andalso approx (1.0e~6, k3Bicyclo, 0.03125)
             andalso wiBenz = IntInf.fromInt 27
             andalso wiIsobut = IntInf.fromInt 9
             andalso wiDisconn = IntInf.fromInt 0);
      check ("ChemDescriptor Gasteiger early termination, noble gas, PMI scaling, and SASA caps",
             gastOk andalso pmiScaleOk andalso sasaCapsOk)
    end

  fun testChemIoHardening () =
    let
      fun rejectsWith (cat : ChemError.category) (f : unit -> 'a) : bool =
        (ignore (f ()); false)
        handle ChemError.Error err => #category err = cat
             | _ => false

      val bom = "\239\187\191"
      val badLim : ChemLimits.limits = {
        maxAtoms = 0,
        maxBonds = #maxBonds ChemLimits.defaults,
        maxRings = #maxRings ChemLimits.defaults,
        maxRingSize = #maxRingSize ChemLimits.defaults,
        maxSmilesBranchDepth = #maxSmilesBranchDepth ChemLimits.defaults,
        maxRecursiveSmartsDepth = #maxRecursiveSmartsDepth ChemLimits.defaults,
        maxMatchStates = #maxMatchStates ChemLimits.defaults,
        maxMcsStates = #maxMcsStates ChemLimits.defaults,
        maxInputBytes = #maxInputBytes ChemLimits.defaults,
        maxDecompressedBytes = #maxDecompressedBytes ChemLimits.defaults,
        maxCifColumns = #maxCifColumns ChemLimits.defaults,
        maxCifRows = #maxCifRows ChemLimits.defaults,
        maxCubeGridPoints = #maxCubeGridPoints ChemLimits.defaults,
        maxSymOps = #maxSymOps ChemLimits.defaults,
        maxConformers = #maxConformers ChemLimits.defaults
      }
      val tinyLim : ChemLimits.limits = {
        maxAtoms = 4,
        maxBonds = 4,
        maxRings = #maxRings ChemLimits.defaults,
        maxRingSize = #maxRingSize ChemLimits.defaults,
        maxSmilesBranchDepth = #maxSmilesBranchDepth ChemLimits.defaults,
        maxRecursiveSmartsDepth = #maxRecursiveSmartsDepth ChemLimits.defaults,
        maxMatchStates = #maxMatchStates ChemLimits.defaults,
        maxMcsStates = #maxMcsStates ChemLimits.defaults,
        maxInputBytes = #maxInputBytes ChemLimits.defaults,
        maxDecompressedBytes = #maxDecompressedBytes ChemLimits.defaults,
        maxCifColumns = #maxCifColumns ChemLimits.defaults,
        maxCifRows = #maxCifRows ChemLimits.defaults,
        maxCubeGridPoints = #maxCubeGridPoints ChemLimits.defaults,
        maxSymOps = #maxSymOps ChemLimits.defaults,
        maxConformers = #maxConformers ChemLimits.defaults
      }

      (* 1. Strict ASCII numeric parsing ("1.e5", "1.", reject ~, NaN, Inf, trailing junk, overflow) *)
      val xyzSci = ChemMolFile.parseXyz (bom ^ "1\rsci\rC 1.e5 1. -2.5E-1\r")
      val xyzSciPt = Vector.sub (#coords (hd (ChemMol.conformers xyzSci)), 0)
      val strictNumOk =
        approx (1.0e~6, #x xyzSciPt, 100000.0)
        andalso approx (1.0e~6, #y xyzSciPt, 1.0)
        andalso approx (1.0e~6, #z xyzSciPt, ~0.25)
        andalso rejectsWith ChemError.Format (fn () => ChemMolFile.parseXyz "1\nt\nC ~1.0 0.0 0.0\n")
        andalso rejectsWith ChemError.Format (fn () => ChemMolFile.parseXyz "1\nt\nC NaN 0.0 0.0\n")
        andalso rejectsWith ChemError.Format (fn () => ChemMolFile.parseXyz "1\nt\nC Inf 0.0 0.0\n")
        andalso rejectsWith ChemError.Format (fn () => ChemMolFile.parseXyz "1\nt\nC 1.0abc 0.0 0.0\n")
        andalso rejectsWith ChemError.Valence (fn () =>
          ChemMolFile.parseXyz "1\nt\n99999999999999999999999 0.0 0.0 0.0\n")
        andalso rejectsWith ChemError.Format (fn () =>
          ChemMolFile.parseXyz "1\nProperties=species:S:1:pos:R:2\nC 0.0 0.0\n")
        andalso rejectsWith ChemError.Format (fn () =>
          ChemMolFile.parseXyz "1\nProperties=species:S:0:pos:R:3\nC 0.0 0.0 0.0\n")
        andalso rejectsWith ChemError.Format (fn () => ChemMolFile.parseXyzWith badLim "0\nt\n")

      (* 2. V2000 M CHG / M RAD / M ISO override semantics, S SKP, free-format M CHG, bounds *)
      val v2Override =
        "override\n  Rune\n\n  3  2  0  0  0  0  0  0  0  0999 V2000\n"
        ^ "    1.0000    0.0000    0.0000 C   1  3  0  0  0  0  0  0  0  0  0  0\n"
        ^ "    0.0000    0.0000    0.0000 D   0  0  0  0  0  0  0  0  0  0  0  0\n"
        ^ "    2.0000    0.0000    0.0000 C   1  0  0  0  0  0  0  0  0  0  0  0\n"
        ^ "  1  2  1  0  0  0  0\n"
        ^ "  1  3  1  0  0  0  0\n"
        ^ "S  SKP  1\n"
        ^ "M  CHG  1   1   7\n"
        ^ "M  CHG 1 3 0\n"
        ^ "M  ISO  1   1  14\n"
        ^ "M  END\n"
      val v2OvMol = ChemMolFile.parseMol v2Override
      val v2Atom0 = ChemMol.atom (v2OvMol, 0)
      val v2Atom1 = ChemMol.atom (v2OvMol, 1)
      val v2Atom2 = ChemMol.atom (v2OvMol, 2)
      val v2NegCnt = "t\n\n\n -1  0  0  0  0  0  0  0  0  0999 V2000\nM  END\n"
      val v2TooMany = "t\n\n\n  5  0  0  0  0  0  0  0  0  0999 V2000\nM  END\n"
      val v2Trunc = "t\n\n\n  1  0  0  0  0  0  0  0  0  0999 V2000\n   1.0\nM  END\n"
      val v2Ok =
        #formalCharge v2Atom0 = 0
        andalso #isotope v2Atom0 = SOME 14
        andalso #isotope v2Atom1 = SOME 2
        andalso #isotope v2Atom2 = NONE
        andalso rejectsWith ChemError.Format (fn () => ChemMolFile.parseMolWith tinyLim v2NegCnt)
        andalso rejectsWith ChemError.LimitExceeded (fn () => ChemMolFile.parseMolWith tinyLim v2TooMany)
        andalso rejectsWith ChemError.Format (fn () => ChemMolFile.parseMol v2Trunc)

      (* 3. V3000 continuations, quote/paren validation, negative MASS & non-positive STERAC0 *)
      val v3Cont =
        "cont\n  Rune\n\n  0  0  0     0  0            999 V3000\n"
        ^ "M  V30 BEGIN CTAB\n"
        ^ "M  V30 COUNTS 1 0 0 0 0\n"
        ^ "M  V30 BEGIN ATOM\n"
        ^ "M  V30 1 C 0.0 0.0 -\n"
        ^ "M  V30 0.0 0 MASS=13\n"
        ^ "M  V30 END ATOM\n"
        ^ "M  V30 END CTAB\n"
        ^ "M  END\n"
      val v3ContMol = ChemMolFile.parseMol v3Cont
      val v3BadQuote =
        "q\n  Rune\n\n  0  0  0     0  0            999 V3000\n"
        ^ "M  V30 BEGIN CTAB\nM  V30 COUNTS 1 0 0 0 0\nM  V30 BEGIN ATOM\n"
        ^ "M  V30 1 \"C 0.0 0.0 0.0 0\nM  V30 END ATOM\nM  V30 END CTAB\nM  END\n"
      val v3BadMass =
        "m\n  Rune\n\n  0  0  0     0  0            999 V3000\n"
        ^ "M  V30 BEGIN CTAB\nM  V30 COUNTS 1 0 0 0 0\nM  V30 BEGIN ATOM\n"
        ^ "M  V30 1 C 0.0 0.0 0.0 0 MASS=-2\nM  V30 END ATOM\nM  V30 END CTAB\nM  END\n"
      val v3BadSterac =
        "s\n  Rune\n\n  0  0  0     0  0            999 V3000\n"
        ^ "M  V30 BEGIN CTAB\nM  V30 COUNTS 1 0 0 0 0\nM  V30 BEGIN ATOM\n"
        ^ "M  V30 1 C 0.0 0.0 0.0 0\nM  V30 END ATOM\nM  V30 BEGIN COLLECTION\n"
        ^ "M  V30 MDLV30/STERAC0 ATOMS=(1 1)\nM  V30 END COLLECTION\nM  V30 END CTAB\nM  END\n"
      val v3Ok =
        ChemMol.atomCount v3ContMol = 1
        andalso #isotope (ChemMol.atom (v3ContMol, 0)) = SOME 13
        andalso rejectsWith ChemError.Format (fn () => ChemMolFile.parseMol v3BadQuote)
        andalso rejectsWith ChemError.Format (fn () => ChemMolFile.parseMol v3BadMass)
        andalso rejectsWith ChemError.Format (fn () => ChemMolFile.parseMol v3BadSterac)

      (* 4. SDF & SdfStream: UTF-8 BOM, CR-only line endings, M  END title, invalid limits *)
      val sdfCrOnly =
        bom
        ^ "M  END title\r  Rune\r\r  1  0  0  0  0  0  0  0  0  0999 V2000\r"
        ^ "    0.0000    0.0000    0.0000 C   0  0  0  0  0  0  0  0  0  0  0  0\r"
        ^ "M  END\r> <KEY>\rval1\r\r$$$$\r"
      val sdfList = ChemMolFile.parseSdf sdfCrOnly
      val strm = ChemMolFile.SdfStream.openSource ChemLimits.defaults
                   (ByteSource.fromBytes (Byte.stringToBytes sdfCrOnly))
      val strmM1 = ChemMolFile.SdfStream.next strm
      val strmM2 = ChemMolFile.SdfStream.next strm
      val () = ChemMolFile.SdfStream.close strm
      val sdfOk =
        List.length sdfList = 1
        andalso ChemMol.title (hd sdfList) = "M  END title"
        andalso ChemMol.getProp (hd sdfList, "KEY") = SOME "val1"
        andalso (case (strmM1, strmM2) of
                   (SOME m, NONE) =>
                     ChemMol.title m = "M  END title"
                     andalso ChemMol.atomCount m = 1
                     andalso ChemMol.getProp (m, "KEY") = SOME "val1"
                 | _ => false)
        andalso rejectsWith ChemError.Format (fn () =>
          ChemMolFile.SdfStream.openSource badLim (ByteSource.fromBytes (Byte.stringToBytes "")))

      (* 5. MOL2 multi-record isolation, blank title, duplicate atom id; CML & CommonChem JSON *)
      val mol2Multi =
        "@<TRIPOS>MOLECULE\n\n1 0 0 0 0\nSMALL\nNO_CHARGES\n\n"
        ^ "@<TRIPOS>ATOM\n1 C1 0.0 0.0 0.0 C.3\n"
        ^ "@<TRIPOS>MOLECULE\nrec2\n1 0 0 0 0\nSMALL\nNO_CHARGES\n\n"
        ^ "@<TRIPOS>ATOM\n1 O1 1.0 0.0 0.0 O.3\n"
      val mol2M1 = ChemMolFile.parseMol2 mol2Multi
      val mol2Dup =
        "@<TRIPOS>MOLECULE\ndup\n2 0 0 0 0\nSMALL\nNO_CHARGES\n\n"
        ^ "@<TRIPOS>ATOM\n1 C1 0.0 0.0 0.0 C.3\n1 O1 1.0 0.0 0.0 O.3\n"
      val cmlCompact =
        bom ^ "<molecule><atomArray atomID=\"a1 a2\" elementType=\"C O\" x3=\"0.0 1.4\" y3=\"0.0 0.0\" z3=\"0.0 0.0\"/>"
        ^ "<bondArray atomRef1=\"a1\" atomRef2=\"a2\" order=\"1\"/></molecule>"
      val cmlM = ChemMolFile.parseCml cmlCompact
      val cmlBadLen = "<molecule><atomArray atomID=\"a1 a2\" elementType=\"C\"/></molecule>"
      val cmlBadBondLen = "<molecule><atomArray atomID=\"a1 a2\" elementType=\"C O\"/><bondArray atomRef1=\"a1 a2\" atomRef2=\"a2\"/></molecule>"
      val cmlDupId = "<molecule><atomArray><atom id=\"a1\" elementType=\"C\"/><atom id=\"a1\" elementType=\"O\"/></atomArray></molecule>"
      val cmlBadSpin = "<molecule><atomArray><atom id=\"a1\" elementType=\"C\" spinMultiplicity=\"0\"/></atomArray></molecule>"
      val ccjBom = bom ^ ChemMolFile.toCommonChemJson (ChemSmiles.parse "CO")
      val ccjBadDim = "{\"commonchem\":{\"version\":10},\"molecules\":[{\"atoms\":[{\"z\":6}],\"bonds\":[],\"conformers\":[{\"dim\":4,\"coords\":[[0,0,0]]}]}]}"
      val ccjNegH = "{\"commonchem\":{\"version\":10},\"molecules\":[{\"atoms\":[{\"z\":6,\"impHs\":-1}],\"bonds\":[]}]}"
      val ccjBadStereo = "{\"commonchem\":{\"version\":10},\"molecules\":[{\"atoms\":[{\"z\":6},{\"z\":6}],\"bonds\":[{\"atoms\":[0,1],\"bo\":2,\"stereoAtoms\":[0,99]}]}]}"
      val mol2CmlCcjOk =
        ChemMol.atomCount mol2M1 = 1
        andalso #atomicNum (ChemMol.atom (mol2M1, 0)) = 6
        andalso rejectsWith ChemError.Format (fn () => ChemMolFile.parseMol2 mol2Dup)
        andalso ChemMol.atomCount cmlM = 2 andalso ChemMol.bondCount cmlM = 1
        andalso rejectsWith ChemError.Format (fn () => ChemMolFile.parseCml cmlBadLen)
        andalso rejectsWith ChemError.Format (fn () => ChemMolFile.parseCml cmlBadBondLen)
        andalso rejectsWith ChemError.Format (fn () => ChemMolFile.parseCml cmlDupId)
        andalso rejectsWith ChemError.Format (fn () => ChemMolFile.parseCml cmlBadSpin)
        andalso ChemMol.atomCount (ChemMolFile.parseCommonChemJson ccjBom) = 2
        andalso rejectsWith ChemError.Format (fn () => ChemMolFile.parseCommonChemJson ccjBadDim)
        andalso rejectsWith ChemError.Format (fn () => ChemMolFile.parseCommonChemJson ccjNegH)
        andalso rejectsWith ChemError.Format (fn () => ChemMolFile.parseCommonChemJson ccjBadStereo)

      (* 6. ChemSmiles, CXSMILES, SELFIES, and ChemInchi hardening *)
      val cxCoord = ChemSmiles.parseCxSmiles (bom ^ "C |(1.e2,1.,0)|")
      val cxPt = Vector.sub (#coords (hd (ChemMol.conformers cxCoord)), 0)
      val sfRtSrc = ChemSmiles.parse "c1ccccc1CC(C)O"
      val sfRt = ChemSmiles.fromSelfies (bom ^ ChemSmiles.toSelfies sfRtSrc)
      val smilesSelfiesOk =
        approx (1.0e~6, #x cxPt, 100.0) andalso approx (1.0e~6, #y cxPt, 1.0)
        andalso rejectsWith ChemError.Syntax (fn () => ChemSmiles.parseCxSmiles "C |(1,2,3|")
        andalso rejectsWith ChemError.Syntax (fn () => ChemSmiles.parseCxSmiles "C |$unclosed|")
        andalso rejectsWith ChemError.Syntax (fn () => ChemSmiles.parseCxSmiles "C |o0:0|")
        andalso rejectsWith ChemError.Syntax (fn () => ChemSmiles.parseCxSmiles "C |^-1:0|")
        andalso rejectsWith ChemError.Syntax (fn () => ChemSmiles.parseCxSmiles "C |(~1.0,0,0)|")
        andalso ChemMol.atomCount sfRt = ChemMol.atomCount sfRtSrc
        andalso ChemMol.bondCount sfRt = ChemMol.bondCount sfRtSrc
        andalso rejectsWith ChemError.Syntax (fn () => ChemSmiles.fromSelfies "[0C]")
        andalso rejectsWith ChemError.Syntax (fn () => ChemSmiles.fromSelfies "[Cfoo]")

      val keyMulProt = ChemInchi.inchiToKey (bom ^ "InChI=1S/2C2H4O2/c2*1-2(3)4/h2*1H3,(H,3,4)/p2*-1")
      val keyHugeProt = ChemInchi.inchiToKey "InChI=1S/C2H4O2/c1-2(3)4/h1H3,(H,3,4)/p999999999999999999999999"
      val inchiBomMol = ChemInchi.parse (bom ^ "InChI=1S/CH4/h1H4")
      val inchiOk =
        String.isSuffix "-L" keyMulProt
        andalso String.isSuffix "-A" keyHugeProt
        andalso ChemMol.atomCount inchiBomMol = 1
        andalso rejectsWith ChemError.Syntax (fn () => ChemInchi.parse "InChI=1S/0C")
        andalso rejectsWith ChemError.Valence (fn () => ChemInchi.parse "InChI=1S/CH4/h1H4/p+100000000")
        andalso rejectsWith ChemError.Valence (fn () => ChemInchi.parse "InChI=1S/CH4/h1H4/i1-20")
        andalso rejectsWith ChemError.Syntax (fn () => ChemInchi.parse "InChI=1S/CH4/h1abcH4")

      (* 7. ChemReactionIo, ChemFormat, and ChemRepl hardening *)
      val rxnCr = String.map (fn c => if c = #"\n" then #"\r" else c)
                    (ChemReactionIo.toRxnV2000 (ChemReactionIo.parseSmirks "C.O>>CO"))
      val rxnParsedCr = ChemReactionIo.parseRxn (bom ^ rxnCr)
      val rxnV3Bomb =
        "$RXN V3000\n\n\n\nM  V30 COUNTS 999999 0\nM  END\n"
      val rxnV3Neg =
        "$RXN V3000\n\n\n\nM  V30 COUNTS -1 0\nM  END\n"
      val rxnStereo = ChemReaction.fromParts {
        reactants = [ChemSmiles.parseCxSmiles "C[C@H](N)O |a:1|"],
        agents = [],
        products = [ChemSmiles.parse "CC(=O)N"],
        props = [("k\n2", "v")],
        title = ""
      }
      val rdText = ChemReactionIo.toRdfile [rxnStereo]
      val rxnOk =
        List.length (ChemReaction.reactants rxnParsedCr) = 2
        andalso rejectsWith ChemError.LimitExceeded (fn () => ChemReactionIo.parseRxnWith tinyLim rxnV3Bomb)
        andalso rejectsWith ChemError.Format (fn () => ChemReactionIo.parseRxnWith tinyLim rxnV3Neg)
        andalso String.isSubstring "$RXN V3000" rdText

      val pdbAltChg =
        "ATOM      1  FE  HEM A  10A      4.000   0.000   0.000  1.00 10.00          FE2+\n"
        ^ "ATOM      2  NE2BHIS A  11       6.000   0.000   0.000  1.00 10.00           N  \n"
        ^ "ATOM      3  NE2AHIS A  11       6.100   0.000   0.000  1.00 10.00           N  \n"
        ^ "CONECT    1    3\nEND\n"
      val pdbMol = ChemFormat.readMol ChemLimits.defaults {filename = SOME "t.pdb", content = bom ^ pdbAltChg}
      val pdbMolPt1 = Vector.sub (#coords (hd (ChemMol.conformers pdbMol)), 1)
      val detBomOk =
        ChemFormat.detectFormat {filename = NONE, content = bom ^ "InChI=1S/CH4/h1H4"} = SOME ChemFormat.Inchi
        andalso ChemFormat.detectFormat {
          filename = NONE, content = "9999999999999999999999999\nt\nC 0 0 0\n"
        } <> SOME ChemFormat.Xyz
      val ctrlMol = ChemMol.setProp (ChemMol.withTitle (ChemSmiles.parse "C", "hi\nthere"), "k\r", "v\n2")
      val savedReplOpts = ChemRepl.getPrintOptions ()
      val () = ChemRepl.setPrintOptions {maxAtoms = 10, ascii = true, showFormula = false, showProperties = true}
      val replRendered = Pretty.render 80 (ChemRepl.prettyMol ctrlMol)
      val () = ChemRepl.setPrintOptions savedReplOpts
      val fmtReplOk =
        detBomOk
        andalso ChemMol.atomCount pdbMol = 2
        andalso #formalCharge (ChemMol.atom (pdbMol, 0)) = 2
        andalso approx (1.0e~3, #x pdbMolPt1, 6.1)
        andalso ChemMol.bondCount pdbMol = 1
        andalso rejectsWith ChemError.Format (fn () =>
          ChemFormat.readMol badLim {filename = SOME "a.smi", content = "C"})
        andalso String.isSubstring "hi there" replRendered
        andalso not (String.isSubstring "\r" replRendered)
    in
      check ("Strict ASCII numeric parsing and ChemLimits validation in ChemMolFile", strictNumOk);
      check ("V2000 M CHG/RAD/ISO overrides, S SKP, free-format M pairs, and count bounds", v2Ok);
      check ("V3000 line continuations, quote/paren checks, and MASS/STERAC validation", v3Ok);
      check ("SDF and SdfStream UTF-8 BOM, CR-only line endings, and M END title handling", sdfOk);
      check ("MOL2 multi-record isolation, CML compact vectorization, and CommonChem JSON guards", mol2CmlCcjOk);
      check ("ChemSmiles/CXSMILES/SELFIES and ChemInchi hardening regressions", smilesSelfiesOk andalso inchiOk);
      check ("ChemReactionIo, ChemFormat PDB altLoc/charge/BOM, and ChemRepl control sanitization", rxnOk andalso fmtReplOk)
    end

  val tests =
    Test.describe "chem/formats_fp_desc"
      [Test.it "molfile-and-codecs" testMolFileAndCodecs,
       Test.it "sdf-and-compressed-streaming" testSdfAndCompressedStreaming,
       Test.it "standardize-tautomers-and-scaffolds" testStandardize,
       Test.it "format-docs-and-repl" testFormatDocsAndRepl,
       Test.it "bitvect-and-count-ops" testBitVectAndCountOps,
       Test.it "fingerprints-butina-and-maxmin" testMolecularFingerprintsClusteringAndMaxMin,
       Test.it "physicochemical-and-alerts" testPhysicochemicalAndAlerts,
       Test.it "topological-gasteiger-pmi-sasa" testTopologicalElectronicAnd3d,
       Test.it "gate2-regressions" testGate2Regressions,
       Test.it "slice-b-hardening" testSliceBHardening,
       Test.it "chem-io-hardening" testChemIoHardening]
end

structure ChemFormatsFpDescMain =
  Main (struct val name = "chem/formats_fp_desc" val tests = ChemFormatsFpDescTests.tests end)
val () = ChemFormatsFpDescMain.main ()
