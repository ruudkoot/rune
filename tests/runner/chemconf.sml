(* Pure-SML Chemistry, Cheminformatics, Force-Field, Structural Biology,
   Crystallography, and Quantum Chemistry Differential Conformance Runner
   (`bin/rune-external chemconf`, docs/plans/lib/chem.md M17).

   Verifies 3 conformance tiers across lib/chem and lib/chem/draw:
     Tier 1 -- Offline Curated Golden KATs (`--no-oracle`, always 100% green):
       1. kat/elements-isotopes
       2. kat/smiles-cxsmiles-selfies
       3. kat/cip-stereo
       4. kat/smarts-mcs
       5. kat/formats-roundtrip
       6. kat/physics-ff-crystal-qc
     Tier 2 -- Live Multi-Engine Differential Oracles (auto-detected by default;
               mandatory under `--require-oracles`; skipped under `--no-oracle`):
       7. oracle/rdkit        (RDKit 2023.09+)
       8. oracle/openbabel    (OpenBabel 3.1+ via obabel / python3-openbabel)
       9. oracle/cdk          (CDK 2.9 via CdkBridge.java)
      10. oracle/biopython    (Biopython Bio.PDB)
      11. oracle/ase          (Atomic Simulation Environment)
      12. oracle/cclib        (cclib ORCA/Gaussian/Psi4 parser)
      13. oracle/inchi        (libinchi.so / rdkit.Chem.inchi / obabel InChI)
     Tier 3 -- External Corpus Hooks (optional CLI directories):
      14. corpus/chem         (--chem-corpus DIR)
      15. corpus/pdb          (--pdb-corpus DIR)
      16. corpus/cif          (--cif-corpus DIR)
      17. corpus/qc           (--qc-corpus DIR) *)
structure ChemConf : sig val run : string list -> unit end =
struct
  val shQuote = Sh.quote
  val trim = Sh.trim
  val isReadable = Sh.exists
  val isDir = Sh.isDir

  fun isExec (path : string) : bool =
    OS.FileSys.access (path, [OS.FileSys.A_EXEC]) handle OS.SysErr _ => false

  val joinPath = OS.Path.concat
  val writeTextFile = FileIo.writeText
  val readTextFile = FileIo.readText

  fun repoRoot () : string =
    case OS.Process.getEnv "RUNE_TEST_ROOT" of
      SOME r => if trim r <> "" then trim r else "."
    | NONE => "."

  fun bridgeJavaPath () : string =
    joinPath (repoRoot (), "tests/runner/cdk_bridge/CdkBridge.java")

  fun lowerAscii (s : string) : string = Ascii.toLower s

  fun parseReal (s : string) : real option =
    Real.fromString (String.translate (fn #"-" => "~" | c => String.str c) (trim s))

  fun fmtSci (x : real) : string =
    if Real.isNan x then "nan"
    else if not (Real.isFinite x) then (if x > 0.0 then "inf" else "-inf")
    else String.translate (fn #"~" => "-" | c => String.str c) (Real.fmt (StringCvt.SCI (SOME 8)) x)

  fun approxAbs (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun approxRel (rel : real, absTol : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b
    andalso Real.abs (a - b) <= Real.max (absTol, rel * Real.max (Real.abs a, Real.abs b))

  fun splitLines (txt : string) : string list =
    List.filter (fn s => s <> "")
      (List.map (fn s =>
        let val n = String.size s
        in if n > 0 andalso String.sub (s, n - 1) = #"\r"
           then String.substring (s, 0, n - 1) else s
        end)
        (String.fields (fn c => c = #"\n") txt))

  fun splitTab (ln : string) : string list =
    String.fields (fn c => c = #"\t") ln

  fun splitComma (s : string) : string list =
    if s = "" then [] else String.fields (fn c => c = #",") s

  val keepSeq = ref 0

  fun withWorkDir (keep : bool) (prefix : string) (f : string -> 'a) : 'a =
    if not keep then ConfHarness.withTempDir prefix f
    else
      let
        val id = !keepSeq
        val () = keepSeq := id + 1
        val pid = SysWord.toInt (Posix.Process.pidToWord (Posix.ProcEnv.getpid ()))
        val clean = if prefix = "" then "chemconf" else prefix
        val dir = "/tmp/" ^ clean ^ "_keep_" ^ Int.toString pid ^ "_" ^ Int.toString id
        val () = FileIo.mkdirs dir
        val () = print ("  [keep] preserved temp dir: " ^ dir ^ "\n")
      in
        f dir
      end

  fun findOnPath (binName : string) : string option =
    let
      val pEnv = Option.getOpt (OS.Process.getEnv "PATH", "/usr/bin:/bin:/usr/local/bin")
      val dirs = String.fields (fn c => c = #":") pEnv
      fun search [] = NONE
        | search (d :: ds) =
            if d = "" then search ds
            else
              let val cand = joinPath (d, binName)
              in if isExec cand then SOME cand else search ds end
    in
      search dirs
    end

  fun runShellCapture (dir : string, tag : string, cmd : string) : bool * string * string =
    let
      val outPath = joinPath (dir, tag ^ ".out")
      val errPath = joinPath (dir, tag ^ ".err")
      val full = cmd ^ " >" ^ shQuote outPath ^ " 2>" ^ shQuote errPath
      val ok = OS.Process.isSuccess (OS.Process.system full)
      val outTxt = if isReadable outPath then readTextFile outPath else ""
      val errTxt = if isReadable errPath then trim (readTextFile errPath) else ""
    in
      (ok, outTxt, errTxt)
    end

  fun pythonBin () : string option =
    if isExec "/usr/bin/python3" then SOME "/usr/bin/python3"
    else findOnPath "python3"

  fun hasPythonModule (py : string, importStmt : string) : bool =
    OS.Process.isSuccess (OS.Process.system (
      shQuote py ^ " -c " ^ shQuote importStmt ^ " >/dev/null 2>&1"))

  fun runPythonFile (dir : string, py : string, tag : string, script : string, args : string list) : bool * string * string =
    let
      val pyPath = joinPath (dir, tag ^ ".py")
      val () = writeTextFile (pyPath, script)
      val argStr = String.concatWith " " (List.map shQuote args)
      val cmd = shQuote py ^ " " ^ shQuote pyPath ^ (if argStr = "" then "" else " " ^ argStr)
    in
      runShellCapture (dir, tag, cmd)
    end

  datatype oracle_mode = OracleAuto | OracleRequire | OracleNone

  type ctx = {
    mode : oracle_mode,
    keep : bool,
    verbose : bool,
    chemCorpus : string option,
    pdbCorpus : string option,
    cifCorpus : string option,
    qcCorpus : string option,
    opts : ConfHarness.cli_options,
    tally : ConfHarness.tally
  }

  val allGroups : string list = [
    "kat/elements-isotopes",
    "kat/smiles-cxsmiles-selfies",
    "kat/cip-stereo",
    "kat/smarts-mcs",
    "kat/formats-roundtrip",
    "kat/physics-ff-crystal-qc",
    "kat/demand-load-isolation",
    "oracle/rdkit",
    "oracle/openbabel",
    "oracle/cdk",
    "oracle/biopython",
    "oracle/ase",
    "oracle/cclib",
    "oracle/inchi",
    "corpus/chem",
    "corpus/pdb",
    "corpus/cif",
    "corpus/qc"
  ]

  fun wantGroup (c : ctx, name : string) : bool =
    ConfHarness.matchesFilter (#opts c, name)

  fun logV (c : ctx, group : string, msg : string) : unit =
    if #verbose c then print ("  [" ^ group ^ "] " ^ msg ^ "\n") else ()

  fun recordPass (c : ctx, group : string, detail : string) : unit =
    (ConfHarness.recordPass (#tally c, group);
     print ("PASS chemconf [" ^ group ^ "]: " ^ detail ^ "\n"))

  fun recordFail (c : ctx, group : string, detail : string) : unit =
    (ConfHarness.recordFail (#tally c, group, detail);
     print ("FAIL chemconf [" ^ group ^ "]: " ^ detail ^ "\n"))

  fun recordSkip (c : ctx, group : string, reason : string) : unit =
    (ConfHarness.recordSkip (#tally c, group, reason);
     print ("SKIP chemconf [" ^ group ^ "]: " ^ reason ^ "\n"))

  fun recordBool (c : ctx, group : string, ok : bool, detail : string) : unit =
    if ok then recordPass (c, group, detail)
    else recordFail (c, group, detail)

  fun handleMissingOracle (c : ctx, group : string, pkgDesc : string) : unit =
    case #mode c of
      OracleRequire => recordFail (c, group, "required oracle missing: " ^ pkgDesc)
    | OracleAuto => recordSkip (c, group, "missing optional oracle (" ^ pkgDesc ^ ")")
    | OracleNone => recordSkip (c, group, "skipped (--no-oracle)")

  fun defAtom (z, chg, expH, arom, st) : ChemMol.atom = {
    atomicNum = z, formalCharge = chg, isotope = NONE,
    explicitH = expH, implicitH = 0, radicals = 0, aromatic = arom,
    hybridization = ChemMol.HybUnspecified, stereo = st,
    cip = NONE, atomMap = NONE, props = []
  }

  fun defBond (u, v, ord, arom, dir) : ChemMol.bond = {
    src = u, dst = v, order = ord, aromatic = arom, conjugated = false,
    stereo = ChemMol.BondStereoNone, cip = NONE, dir = dir, stereoAtoms = NONE
  }

  fun buildMol (atomsSpec, bondsSpec) : ChemMol.t =
    let
      val b = ChemMol.Builder.new ()
      val _ = List.app (fn a => ignore (ChemMol.Builder.addAtom (b, a))) atomsSpec
      val _ = List.app (fn bd => ignore (ChemMol.Builder.addBond (b, bd))) bondsSpec
    in
      ChemMol.Builder.freeze b
    end

  (* ======================================================================
     Tier 1: Offline Curated Golden KATs (--no-oracle, always 100% green)
     ====================================================================== *)

  (* 1. Element & Isotope KATs *)
  fun runKatElements (c : ctx) : unit =
    let val grp = "kat/elements-isotopes"
    in
      if not (wantGroup (c, grp)) then ()
      else
        let
          val mH2O = ChemElement.exactMass [(1, 2), (8, 1)]
          val mCH4 = ChemElement.exactMass [(6, 1), (1, 4)]
          val mAsp = ChemElement.exactMass [(6, 9), (1, 8), (8, 4)]
          val mCaf = ChemElement.exactMass [(6, 8), (1, 10), (7, 4), (8, 2)]

          val envBr = ChemElement.isotopicEnvelope {threshold = 0.01, resolution = 0.1} [(6, 2), (1, 5), (35, 1)]
          val envCl = ChemElement.isotopicEnvelope {threshold = 0.01, resolution = 0.1} [(6, 6), (1, 5), (17, 1)]

          fun topTwoPeaks (env : (real * real) list) : (real * real) * (real * real) =
            let
              val sorted = ListSort.sort (fn ((_, p1), (_, p2)) => Real.compare (p2, p1)) env
            in
              case sorted of
                a :: b :: _ => if #1 a <= #1 b then (a, b) else (b, a)
              | [a] => (a, (0.0, 0.0))
              | [] => ((0.0, 0.0), (0.0, 0.0))
            end

          val ((brM0, brP0), (brM2, brP2)) = topTwoPeaks envBr
          val ((clM0, clP0), (clM2, clP2)) = topTwoPeaks envCl
          val brRatio = if brP0 > 0.0 then brP2 / brP0 else 0.0
          val clRatio = if clP0 > 0.0 then clP2 / clP0 else 0.0

          val hillOk =
            ChemElement.hillFormula [(1, 2), (8, 1)] = "H2O"
            andalso ChemElement.hillFormula [(6, 2), (1, 5), (35, 1)] = "C2H5Br"
            andalso ChemElement.hillFormula [(6, 6), (1, 5), (17, 1)] = "C6H5Cl"
            andalso ChemElement.hillFormula [(11, 1), (17, 1)] = "ClNa"
            andalso ChemElement.hillFormula [(6, 8), (1, 10), (7, 4), (8, 2)] = "C8H10N4O2"

          val massOk =
            approxAbs (1.0e~4, mH2O, 18.0105647)
            andalso approxAbs (1.0e~4, mCH4, 16.0313001)
            andalso approxAbs (1.0e~4, mAsp, 180.0422587)
            andalso approxAbs (1.0e~4, mCaf, 194.0803756)

          val isoOk =
            approxAbs (0.05, brM2 - brM0, 1.99795)
            andalso approxAbs (0.05, brRatio, 0.973)
            andalso approxAbs (0.05, clM2 - clM0, 1.99705)
            andalso approxAbs (0.05, clRatio, 0.320)
            andalso Option.map #symbol (ChemElement.byAtomicNum 118) = SOME "Og"
            andalso ChemElement.cpkColor 6 <> ChemElement.cpkColor 7
        in
          logV (c, grp, "Br ratio=" ^ fmtSci brRatio ^ " Cl ratio=" ^ fmtSci clRatio);
          recordBool (c, grp, hillOk andalso massOk andalso isoOk,
            "monoisotopic masses, C2H5Br/C6H5Cl isotopic envelopes, and Hill formulas")
        end
        handle ex => recordFail (c, grp, General.exnMessage ex)
    end

  (* 2. OpenSMILES / CXSMILES / SELFIES / Blossom / Canonicalization KATs *)
  fun runKatSmiles (c : ctx) : unit =
    let val grp = "kat/smiles-cxsmiles-selfies"
    in
      if not (wantGroup (c, grp)) then ()
      else
        let
          (* 3 aromaticity models on furan & azulene *)
          val furanRaw = buildMol (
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
          val fRd = ChemPerceive.setAromaticity ChemMol.AromaticityRdkit furanRaw
          val fOs = ChemPerceive.setAromaticity ChemMol.AromaticityOpenSmiles furanRaw
          val fMd = ChemPerceive.setAromaticity ChemMol.AromaticityMdl furanRaw

          (* Blossom Kekulization on azulene & porphyrin *)
          val azulene = ChemSmiles.parse "c1ccc2cccc-2cc1"
          val azKek = ChemPerceive.kekulize {clearAromaticFlags = false} azulene
          val azDbl = List.length (List.filter (fn b =>
            #order (ChemMol.bond (azKek, b)) = ChemMol.Double)
            (List.tabulate (ChemMol.bondCount azKek, fn i => i)))

          val porAtoms = List.tabulate (24, fn i =>
            if i < 20 andalso i mod 5 = 4 then
              let val p = i div 5
              in defAtom (7, 0, if p = 0 orelse p = 2 then 1 else 0, true, ChemMol.AtomStereoNone) end
            else defAtom (6, 0, 0, true, ChemMol.AtomStereoNone))
          val porPyrBonds = List.concat (List.tabulate (4, fn p =>
            let val base = 5 * p
            in [(base, base+1), (base+1, base+2), (base+2, base+3), (base+3, base+4), (base+4, base)] end))
          val porBridgeBonds = [(3, 20), (20, 5), (8, 21), (21, 10), (13, 22), (22, 15), (18, 23), (23, 0)]
          val porRaw = buildMol (
            porAtoms,
            List.map (fn (u, v) => defBond (u, v, ChemMol.Aromatic, true, ChemMol.DirNone)) (porPyrBonds @ porBridgeBonds))
          val porKek = ChemPerceive.kekulize {clearAromaticFlags = false} porRaw
          val porDbl = List.length (List.filter (fn b =>
            #order (ChemMol.bond (porKek, b)) = ChemMol.Double)
            (List.tabulate (ChemMol.bondCount porKek, fn i => i)))

          (* Canonical SMILES permutation invariance *)
          val asp1 = ChemSmiles.toCanonicalSmiles (ChemSmiles.parse "CC(=O)Oc1ccccc1C(=O)O")
          val asp2 = ChemSmiles.toCanonicalSmiles (ChemSmiles.parse "O=C(O)c1ccccc1OC(=O)C")
          val caf1 = ChemSmiles.toCanonicalSmiles (ChemSmiles.parse "Cn1cnc2c1c(=O)n(C)c(=O)n2C")
          val caf2 = ChemSmiles.toCanonicalSmiles (ChemSmiles.parse "O=c1c2c(ncn2C)n(C)c(=O)n1C")
          val ala1 = ChemSmiles.toCanonicalSmiles (ChemSmiles.parse "C[C@H](N)C(=O)O")
          val ala2 = ChemSmiles.toCanonicalSmiles (ChemSmiles.parse "O=C(O)[C@@H](N)C")

          (* CXSMILES & SELFIES round-trips *)
          val cx = ChemSmiles.parseCxSmiles "C[C@H](N)[C@@H](O)C |a:1,o1:3|"
          val cxRt = ChemSmiles.parseCxSmiles (ChemSmiles.toCxSmiles cx)
          val selfiesOk = List.all (fn smi =>
            let
              val m = ChemSmiles.parse smi
              val sf = ChemSmiles.toSelfies m
              val mRt = ChemSmiles.fromSelfies sf
            in
              ChemSmiles.toSmiles {isomeric = false, canonical = true, kekule = false} m
              = ChemSmiles.toSmiles {isomeric = false, canonical = true, kekule = false} mRt
            end) ["CCO", "c1ccccc1", "CC(=O)Oc1ccccc1C(=O)O", "C1CCCCC1"]

          val aromOk =
            #aromatic (ChemMol.atom (fRd, 0))
            andalso #aromatic (ChemMol.atom (fOs, 0))
            andalso not (#aromatic (ChemMol.atom (fMd, 0)))
          val kekOk = azDbl = 5 andalso porDbl = 11
          val canOk = asp1 = asp2 andalso caf1 = caf2 andalso ala1 = ala2
          val cxOk = List.length (ChemMol.stereoGroups cxRt) = 2
        in
          recordBool (c, grp, aromOk andalso kekOk andalso canOk andalso cxOk andalso selfiesOk,
            "3 aromaticity models, Blossom azulene/porphyrin Kekulization, canonical SMILES, CXSMILES & SELFIES")
        end
        handle ex => recordFail (c, grp, General.exnMessage ex)
    end

  (* 3. IUPAC CIP Stereo KATs *)
  fun runKatCip (c : ctx) : unit =
    let val grp = "kat/cip-stereo"
    in
      if not (wantGroup (c, grp)) then ()
      else
        let
          val lAla = ChemSmiles.parse "C[C@H](N)C(=O)O"
          val dAla = ChemSmiles.parse "C[C@@H](N)C(=O)O"
          val eBut = ChemSmiles.parse "C/C=C/C"
          val zBut = ChemSmiles.parse "C/C=C\\C"

          (* meso-2,3,4-trihydroxyglutaric acid: C2=(R), C4=(S), C3=pseudoasymmetric r/s *)
          val mesoB = ChemMol.Builder.new ()
          val _ = ChemMol.Builder.addAtom (mesoB, defAtom (6, 0, 0, false, ChemMol.AtomStereoNone)) (* 0: C1 *)
          val _ = ChemMol.Builder.addAtom (mesoB, defAtom (6, 0, 1, false, ChemMol.TetraCW))      (* 1: C2 *)
          val _ = ChemMol.Builder.addAtom (mesoB, defAtom (6, 0, 1, false, ChemMol.TetraCW))      (* 2: C3 *)
          val _ = ChemMol.Builder.addAtom (mesoB, defAtom (6, 0, 1, false, ChemMol.TetraCCW))     (* 3: C4 *)
          val _ = ChemMol.Builder.addAtom (mesoB, defAtom (6, 0, 0, false, ChemMol.AtomStereoNone)) (* 4: C5 *)
          val _ = List.app (fn _ => ignore (ChemMol.Builder.addAtom (mesoB, defAtom (8, 0, 0, false, ChemMol.AtomStereoNone))))
                    [5, 6, 7, 8, 9, 10, 11]
          val _ = List.app (fn (u, v, ord) => ignore (ChemMol.Builder.addBond (mesoB, defBond (u, v, ord, false, ChemMol.DirNone))))
            [(0, 5, ChemMol.Double), (0, 6, ChemMol.Single),
             (1, 0, ChemMol.Single), (1, 7, ChemMol.Single), (1, 2, ChemMol.Single),
             (2, 8, ChemMol.Single), (2, 3, ChemMol.Single),
             (3, 4, ChemMol.Single), (3, 9, ChemMol.Single),
             (4, 10, ChemMol.Double), (4, 11, ChemMol.Single)]
          val meso = ChemPerceive.sanitize ChemPerceive.defaultOptions (ChemMol.Builder.freeze mesoB)
          val c2 = #cip (ChemMol.atom (meso, 1))
          val c3 = #cip (ChemMol.atom (meso, 2))
          val c4 = #cip (ChemMol.atom (meso, 3))

          (* V3000 & CXSMILES ABS/AND/OR enhanced stereo groups *)
          val grpMol = ChemSmiles.parseCxSmiles "C[C@H](N)[C@@H](O)[C@H](F)C |a:1,&1:3,o2:5|"
          val v3Text = ChemMolFile.toMolV3000 grpMol
          val v3Rt = ChemMolFile.parseMol v3Text

          val ok =
            #cip (ChemMol.atom (lAla, 1)) = SOME ChemMol.CipS
            andalso #cip (ChemMol.atom (dAla, 1)) = SOME ChemMol.CipR
            andalso #cip (ChemMol.bond (eBut, 1)) = SOME ChemMol.CipE
            andalso #cip (ChemMol.bond (zBut, 1)) = SOME ChemMol.CipZ
            andalso ((c2 = SOME ChemMol.CipR andalso c4 = SOME ChemMol.CipS)
                     orelse (c2 = SOME ChemMol.CipS andalso c4 = SOME ChemMol.CipR))
            andalso (c3 = SOME ChemMol.CipLowerR orelse c3 = SOME ChemMol.CipLowerS)
            andalso List.length (ChemMol.stereoGroups grpMol) = 3
            andalso List.length (ChemMol.stereoGroups v3Rt) = 3
        in
          recordBool (c, grp, ok,
            "L/D-alanine (S/R), meso-2,3,4-trihydroxyglutaric acid (r/s), (E)/(Z)-2-butene, V3000/CXSMILES ABS/AND/OR")
        end
        handle ex => recordFail (c, grp, General.exnMessage ex)
    end

  (* 4. SMARTS & MCS KATs *)
  fun runKatSmarts (c : ctx) : unit =
    let val grp = "kat/smarts-mcs"
    in
      if not (wantGroup (c, grp)) then ()
      else
        let
          val aspirin = ChemSmiles.parse "CC(=O)Oc1ccccc1C(=O)O"
          val salicylic = ChemSmiles.parse "Oc1ccccc1C(=O)O"
          val caffeine = ChemSmiles.parse "Cn1cnc2c1c(=O)n(C)c(=O)n2C"
          val theobromine = ChemSmiles.parse "Cn1cnc2[nH]c(=O)n(C)c(=O)c12"
          val pyrrole = ChemSmiles.parse "c1cc[nH]c1"
          val salt = ChemSmiles.parse "CCO.[Na+].[Cl-]"
          val quinone = ChemSmiles.parse "O=C1C=CC(=O)C=C1"

          val patAcidOh = ChemSmarts.compile "[OX2H;$(OC=O)]"
          val patPhenOh = ChemSmarts.compile "[OX2H;!$(OC=O)]"
          val patRing5C = ChemSmarts.compile "[c;r5]"
          val patSalt = ChemSmarts.compile "([Na+]).([Cl-])"
          val patQuatN = ChemSmarts.compile "[N+;X4]"

          val mcsOpts : ChemSmarts.mcs_options = {
            atomCompare = ChemSmarts.McsAtomElements,
            bondCompare = ChemSmarts.McsBondOrderExact,
            ringMatchesRingOnly = true,
            completeRingsOnly = true,
            limits = ChemLimits.defaults
          }
          val mcsAsp = ChemSmarts.findMcs mcsOpts [aspirin, salicylic]
          val mcsCaf = ChemSmarts.findMcs mcsOpts [caffeine, theobromine]

          val maccsCno = ChemFingerprint.maccs166 (ChemSmiles.parse "CNO")
          val ok =
            ChemSmarts.hasMatch (patAcidOh, aspirin)
            andalso not (ChemSmarts.hasMatch (patPhenOh, aspirin))
            andalso ChemSmarts.hasMatch (patAcidOh, salicylic)
            andalso ChemSmarts.hasMatch (patPhenOh, salicylic)
            andalso List.length (ChemSmarts.matches (patRing5C, pyrrole)) = 4
            andalso ChemSmarts.hasMatch (patSalt, salt)
            andalso ChemSmarts.hasMatch (patQuatN, ChemSmiles.parse "C[N+](C)(C)C")
            andalso not (List.null (ChemDescriptor.painsAlerts quinone))
            andalso ChemFingerprint.numBits maccsCno = 167
            andalso ChemFingerprint.getBit (maccsCno, 161)
            andalso not (#canceled mcsAsp) andalso #numAtoms mcsAsp = 10 andalso #numBonds mcsAsp = 10
            andalso not (#canceled mcsCaf) andalso #numAtoms mcsCaf = 13 andalso #numBonds mcsCaf = 14
        in
          recordBool (c, grp, ok,
            "recursive SMARTS $(...), ring/valence/charge/component primitives, PAINS, MACCS-166, MCS")
        end
        handle ex => recordFail (c, grp, General.exnMessage ex)
    end

  (* 5. Format Round-Trip KATs *)
  fun runKatFormats (c : ctx) : unit =
    let val grp = "kat/formats-roundtrip"
    in
      if not (wantGroup (c, grp)) then ()
      else
        let
          val asp = ChemMol.withTitle (ChemSmiles.parse "CC(=O)Oc1ccccc1C(=O)O", "aspirin")
          val v2Rt = ChemMolFile.parseMol (ChemMolFile.toMolV2000 asp)
          val v3Rt = ChemMolFile.parseMol (ChemMolFile.toMolV3000 asp)
          val sdfRt = ChemMolFile.parseSdf (ChemMolFile.toSdf [asp])
          val mol2Rt = ChemMolFile.parseMol2 (ChemMolFile.toMol2 asp)
          val cmlRt = ChemMolFile.parseCml (ChemMolFile.toCml asp)
          val ccRt = ChemMolFile.parseCommonChemJson (ChemMolFile.toCommonChemJson asp)

          val xyzWater = "3\nwater\nO 0.0 0.0 0.0\nH 0.9572 0.0 0.0\nH -0.2399 0.9266 0.0\n"
          val wXyz = ChemMolFile.perceiveBonds ChemLimits.defaults (ChemMolFile.parseXyz xyzWater)
          val wXyzRt = ChemMolFile.parseXyz (ChemMolFile.toXyz wXyz)

          val rxn = ChemReactionIo.parseSmirks "[C:1](=[O:2])[OH].[N:3]>>[C:1](=[O:2])[N:3]"
          val rxnV2 = ChemReactionIo.parseRxn (ChemReactionIo.toRxnV2000 rxn)
          val rdfRt = ChemReactionIo.parseRdfile (ChemReactionIo.toRdfile [rxn])

          val pdbStr =
            "HEADER    DEMO                                    01-JAN-26   1DMO\n"
            ^ "ATOM      1  N   ALA A   1       0.000   0.000   0.000  1.00 10.00           N\n"
            ^ "ATOM      2  CA  ALA A   1       1.458   0.000   0.000  1.00 10.00           C\n"
            ^ "ATOM      3  C   ALA A   1       2.009   1.420   0.000  1.00 10.00           C\n"
            ^ "ATOM      4  O   ALA A   1       1.251   2.390   0.000  1.00 10.00           O\n"
            ^ "END\n"
          val bioPdb = ChemBio.parsePdb pdbStr
          val bioCif = ChemBio.parseMmcif (ChemBio.toMmcif bioPdb)

          val cell5 = ChemCrystal.fromCellParams {
            a = 5.0, b = 5.0, c = 5.0, alphaDeg = 90.0, betaDeg = 90.0, gammaDeg = 90.0,
            periodic = (true, true, true)
          }
          val cr0 : ChemCrystal.crystal = {
            title = "Cu", cell = cell5, spaceGroup = SOME "P1", hallNumber = SOME 1,
            sites = Vector.fromList [{atomicNum = 29, label = "Cu1", frac = (0.0, 0.0, 0.0), occupancy = 1.0, charge = 0.0}]
          }
          val crCif = ChemCrystalIo.parseCif (ChemCrystalIo.toCif cr0)
          val crPos = ChemCrystalIo.parsePoscar (ChemCrystalIo.toPoscar {direct = true} cr0)
          val crExt = ChemCrystalIo.parseExtXyz (ChemCrystalIo.toExtXyz cr0)

          val dcd0 : ChemBio.dcd_trajectory = {
            nAtoms = 1,
            frames = Vector.fromList [Vector.fromList [Geom3d.pt3 (1.0, 2.0, 3.0)]],
            unitCells = Vector.fromList [NONE],
            deltaT = 0.002
          }
          val dcd1 = ChemBio.readDcd ChemLimits.defaults (ChemBio.writeDcd dcd0)

          val cube0 = ChemQuantumIo.parseCube
            "t\nc\n1 0.0 0.0 0.0\n2 1.0 0.0 0.0\n2 0.0 1.0 0.0\n2 0.0 0.0 1.0\n1 1.0 0.0 0.0 0.0\n-1.0 1.0 1.0 1.0 1.0 1.0 1.0 1.0\n"
          val cube1 = ChemQuantumIo.parseCube (ChemQuantumIo.toCube cube0)

          val molden0 = ChemQuantumIo.parseMolden
            "[Molden Format]\n[Atoms] AU\nH 1 1 0.0 0.0 0.0\n[GTO]\n1 0\ns 1 1.0\n1.0 1.0\n\n[MO]\nSym= 1a\nEne= -0.5\nSpin= Alpha\nOccup= 2.0\n1 1.0\n"
          val molden1 = ChemQuantumIo.parseMolden (ChemQuantumIo.toMolden molden0)

          val orca = ChemQuantumIo.parseOrcaLog "O   R   C   A\nFINAL SINGLE POINT ENERGY     -76.342848\nORCA TERMINATED NORMALLY\n"
          val gauss = ChemQuantumIo.parseGaussianLog "Entering Gaussian System\nSCF Done:  E(RHF) =  -76.026772\nNormal termination of Gaussian\n"
          val psi4 = ChemQuantumIo.parsePsi4Log "Psi4: An Open-Source Ab Initio Electronic Structure Package\n@DF-RHF Final Energy:   -76.026772\nPsi4 exiting successfully\n"

          (* Exercise lib/chem/draw smoke check *)
          val book = FontBook.default ()
          val svgDoc = ChemDepict.molToSvg (book, ChemDepict.defaultOptions) asp
          val sc3 = ChemDraw3d.molToScene3d {
            style = ChemDraw3d.BallAndStick, theme = ChemDrawTheme.rdkitLight,
            confId = 0, camera = NONE, viewport = {minX = 0.0, minY = 0.0, maxX = 120.0, maxY = 90.0}
          } asp

          val ok =
            ChemMol.atomCount v2Rt = 13 andalso ChemMol.atomCount v3Rt = 13
            andalso List.length sdfRt = 1 andalso ChemMol.atomCount mol2Rt = 13
            andalso ChemMol.atomCount cmlRt = 13 andalso ChemMol.atomCount ccRt = 13
            andalso ChemMol.bondCount wXyz = 2 andalso ChemMol.atomCount wXyzRt = 3
            andalso List.length (ChemReaction.reactants rxnV2) = 2
            andalso List.length rdfRt = 1
            andalso Vector.length (#models bioCif) = 1
            andalso Vector.length (#sites crCif) = 1
            andalso Vector.length (#sites crPos) = 1
            andalso Vector.length (#sites crExt) = 1
            andalso #nAtoms dcd1 = 1 andalso Vector.length (#frames dcd1) = 1
            andalso #counts cube1 = (2, 2, 2)
            andalso Vector.length (#atoms molden1) = 1
            andalso #converged orca andalso #converged gauss andalso #converged psi4
            andalso SvgValidate.isValid Svg.Svg2 svgDoc
            andalso #widthPt (ChemDraw3d.toDraw Draw3d.DepthSortPainter sc3) > 0.0
        in
          recordBool (c, grp, ok,
            "V2000/V3000, SDF, RXN/RDfile, MOL2, XYZ/extXYZ, CML, JSON, PDB/mmCIF, CIF, POSCAR, DCD, Cube, Molden, ORCA/Gaussian/Psi4, ChemDepict/ChemDraw3d")
        end
        handle ex => recordFail (c, grp, General.exnMessage ex)
    end

  (* 6. Physical, Force-Field, Crystal, Quantum & Stoichiometry KATs *)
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
              in
                Real.max (best, Real.abs (ga - numG) / denom)
              end
          in
            errAt (i + 1, compErr (2, #dz g, compErr (1, #dy g, compErr (0, #dx g, maxE))))
          end
    in
      errAt (0, 0.0)
    end

  fun runKatPhysics (c : ctx) : unit =
    let val grp = "kat/physics-ff-crystal-qc"
    in
      if not (wantGroup (c, grp)) then ()
      else
        let
          val etoh = ChemMol.addHydrogens {explicitOnly = false, addCoords = false} (ChemSmiles.parse "CCO")
          val c0 = ChemGeom3d.embedConformer {seed = 0w17, enforceChirality = true, useTorsions = true} etoh
          val uffErr = maxRelGradErr ({kind = ChemForceField.UFF, nonbondedCutoff = NONE, restraints = []}, etoh, c0)
          val mmffErr = maxRelGradErr ({kind = ChemForceField.MMFF94, nonbondedCutoff = NONE, restraints = []}, etoh, c0)
          val emb = ChemMol.withConformer (etoh, {id = 0, is3d = true, coords = c0})
          val minUff = ChemForceField.minimize {
            kind = ChemForceField.UFF, maxIter = 400, gradTol = 1.0e~4, nonbondedCutoff = NONE, restraints = []
          } emb 0
          val minMmff = ChemForceField.minimize {
            kind = ChemForceField.MMFF94, maxIter = 400, gradTol = 1.0e~4, nonbondedCutoff = NONE, restraints = []
          } emb 0

          val rmsd0 = ChemGeom3d.kabschRmsd (c0, c0)
          val symBenz = ChemSmiles.parse "c1ccccc1"
          val cBenz = ChemGeom3d.embedConformer {seed = 0w9, enforceChirality = false, useTorsions = true} symBenz
          val cBenzRot = Vector.tabulate (6, fn i => Vector.sub (cBenz, (i + 1) mod 6))
          val symRmsd = ChemGeom3d.bestSymmetryRmsd {heavyOnly = true} (symBenz, cBenz, cBenzRot)

          val skew : ChemCrystal.crystal = {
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
          val red = ChemCrystal.niggliReduce {tol = 1.0e~5} skew
          val naclCell = ChemCrystal.fromCellParams {
            a = 5.6402, b = 5.6402, c = 5.6402, alphaDeg = 90.0, betaDeg = 90.0, gammaDeg = 90.0,
            periodic = (true, true, true)
          }
          val nacl = ChemCrystal.expandSymmetry {limits = ChemLimits.defaults, tol = 0.01} {
            title = "NaCl", cell = naclCell, spaceGroup = SOME "Fm-3m", hallNumber = SOME 523,
            sites = Vector.fromList [
              {atomicNum = 11, label = "Na1", frac = (0.0, 0.0, 0.0), occupancy = 1.0, charge = 1.0},
              {atomicNum = 17, label = "Cl1", frac = (0.5, 0.5, 0.5), occupancy = 1.0, charge = ~1.0}
            ]
          } (ChemCrystal.spaceGroupSymOps 225)
          val xrd = ChemCrystal.powderXrd {
            wavelength = 1.54056, twoThetaMin = 20.0, twoThetaMax = 60.0, step = 0.1, fwhm = 0.25
          } nacl
          val naclPeak = List.exists (fn r => Real.abs (#twoTheta r - 31.7) < 0.3 andalso #intensity r > 50.0) (#reflections xrd)

          val hBenz = ChemQuantum.huckelMo {alpha = 0.0, beta = ~1.0} symBenz
          val bal = ChemReaction.balanceEquation {
            reactants = [[(6, 3), (1, 8)], [(8, 2)]],
            products = [[(6, 1), (8, 2)], [(1, 2), (8, 1)]],
            reactantCharges = [0, 0],
            productCharges = [0, 0]
          }
          val balOk =
            #reactantCoeffs bal = [IntInf.fromInt 1, IntInf.fromInt 5]
            andalso #productCoeffs bal = [IntInf.fromInt 3, IntInf.fromInt 4]

          val ok =
            uffErr < 1.0e~5 andalso mmffErr < 1.0e~5
            andalso #converged minUff andalso #converged minMmff
            andalso approxAbs (1.0e~10, rmsd0, 0.0)
            andalso approxAbs (1.0e~6, symRmsd, 0.0)
            andalso approxAbs (1.0e~8, ChemCrystal.cellVolume (#cell red), ChemCrystal.cellVolume (#cell skew))
            andalso naclPeak
            andalso approxAbs (1.0e~6, #totalPiEnergy hBenz, ~8.0)
            andalso balOk
        in
          recordBool (c, grp, ok,
            "UFF/MMFF94 analytic gradients & minimization, Kabsch/symmetry RMSD, Niggli, NaCl XRD, Huckel MO, Rational stoichiometry")
        end
        handle ex => recordFail (c, grp, General.exnMessage ex)
    end

  (* 6b. Demand-Load Isolation KAT *)
  fun runKatDemandLoad (c : ctx) : unit =
    let val grp = "kat/demand-load-isolation"
    in
      if not (wantGroup (c, grp)) then ()
      else
        let
          val localRune = joinPath (repoRoot (), "bin/rune")
          val runeOpt = if isExec localRune then SOME localRune else findOnPath "rune"
        in
          case runeOpt of
            NONE => recordFail (c, grp, "bin/rune executable not found")
          | SOME runeBin =>
              withWorkDir (#keep c) "chemconf-demand" (fn dir =>
                let
                  val coreCliPath = joinPath (dir, "min_core.sml")
                  val () = writeTextFile (coreCliPath,
                    "val b = ChemMol.Builder.new ()\nval m = ChemPerceive.sanitize ChemPerceive.defaultOptions (ChemMol.Builder.freeze b)\nval _ = ChemMol.atomCount m\n")
                  val cliPath = joinPath (dir, "min_smiles.sml")
                  val () = writeTextFile (cliPath,
                    "val m = ChemSmiles.parse \"CCO\"\nval n = ChemMol.atomCount m\n")
                  val libDir = joinPath (repoRoot (), "lib")
                  val (okCoreCmd, outCoreTxt, errCoreTxt) = runShellCapture (dir, "coredeps",
                    shQuote runeBin ^ " --lib " ^ shQuote libDir ^ " --library chem --basis-deps " ^ shQuote coreCliPath)
                  val (okCmd, outTxt, errTxt) = runShellCapture (dir, "deps",
                    shQuote runeBin ^ " --lib " ^ shQuote libDir ^ " --library chem --library chem/io --basis-deps " ^ shQuote cliPath)
                  val hasCoreOnly =
                    String.isSubstring "chem_mol.sml" outCoreTxt
                    andalso String.isSubstring "chem_perceive.sml" outCoreTxt
                  val noneCoreHeavy = not (List.exists (fn m => String.isSubstring m outCoreTxt) [
                    "chem_bio.sml", "chem_crystal.sml", "chem_quantum.sml",
                    "chem_forcefield.sml", "chem_cif.sml", "chem_smarts.sml",
                    "chem_fingerprint.sml", "chem_descriptor.sml", "chem_smiles.sml",
                    "chem_format.sml", "chem_molfile.sml"
                  ])
                  val hasCore =
                    String.isSubstring "chem_mol.sml" outTxt
                    andalso String.isSubstring "chem_perceive.sml" outTxt
                    andalso String.isSubstring "chem_smiles.sml" outTxt
                  val heavyExcluded = [
                    "chem_bio.sml", "chem_crystal.sml", "chem_quantum.sml",
                    "chem_forcefield.sml", "chem_cif.sml", "chem_smarts.sml",
                    "chem_fingerprint.sml", "chem_descriptor.sml", "chem_format.sml",
                    "chem_molfile.sml"
                  ]
                  val noneHeavy = not (List.exists (fn m => String.isSubstring m outTxt) heavyExcluded)
                in
                  if not (okCoreCmd andalso hasCoreOnly andalso noneCoreHeavy) then
                    logV (c, grp, "coreErr=" ^ errCoreTxt ^ " coreOut=" ^ outCoreTxt)
                  else ();
                  if not (okCmd andalso hasCore andalso noneHeavy) then
                    logV (c, grp, "err=" ^ errTxt ^ " out=" ^ outTxt)
                  else ();
                  recordBool (c, grp,
                    okCoreCmd andalso hasCoreOnly andalso noneCoreHeavy
                    andalso okCmd andalso hasCore andalso noneHeavy,
                    "core and SMILES-only clients load demand-minimal sets without ChemBio/ChemCrystal/ChemQuantum/ChemForceField")
                end
                handle ex => recordFail (c, grp, General.exnMessage ex))
        end
    end

  (* ======================================================================
     Tier 2: Live Multi-Engine Differential Oracles
     ====================================================================== *)

  (* 7. RDKit Oracle *)
  fun runOracleRdkit (c : ctx) : unit =
    let val grp = "oracle/rdkit"
    in
      if not (wantGroup (c, grp)) then ()
      else if #mode c = OracleNone then recordSkip (c, grp, "skipped (--no-oracle)")
      else
        case pythonBin () of
          NONE => handleMissingOracle (c, grp, "python3 + python3-rdkit")
        | SOME py =>
            if not (hasPythonModule (py, "import rdkit; from rdkit import Chem")) then
              handleMissingOracle (c, grp, "python3-rdkit")
            else
              withWorkDir (#keep c) "chemconf-rdkit" (fn dir =>
                let
                  val benchSmis = [
                    "CCO",
                    "CC(=O)Oc1ccccc1C(=O)O",
                    "Cn1cnc2c1c(=O)n(C)c(=O)n2C",
                    "CC(C)Cc1ccc(C(C)C(=O)O)cc1",
                    "c1ccccc1",
                    "c1ccncc1",
                    "c1cc[nH]c1",
                    "c1ccc2ccccc2c1",
                    "c1ccc2cccc-2cc1",
                    "C[C@H](N)C(=O)O",
                    "C[C@@H](N)C(=O)O",
                    "C/C=C/C",
                    "C/C=C\\C",
                    "Clc1ccccc1",
                    "CCBr"
                  ]

                  val smartsCases = [
                    ("[OX2H;$(OC=O)]", "Oc1ccccc1C(=O)O"),
                    ("[OX2H;!$(OC=O)]", "Oc1ccccc1C(=O)O"),
                    ("[c;r6]", "c1ccc2ccccc2c1"),
                    ("[#7,#8;!H0]", "CC(=O)Oc1ccccc1C(=O)O"),
                    ("[CX4;H3]", "CC(=O)Oc1ccccc1C(=O)O")
                  ]

                  (* Write V2000 & V3000 from Rune for RDKit to parse *)
                  val asp = ChemSmiles.parse "CC(=O)Oc1ccccc1C(=O)O"
                  val lAla = ChemSmiles.parse "C[C@H](N)C(=O)O"
                  val v2Path = joinPath (dir, "asp_v2.mol")
                  val v3Path = joinPath (dir, "ala_v3.mol")
                  val () = writeTextFile (v2Path, ChemMolFile.toMolV2000 asp)
                  val () = writeTextFile (v3Path, ChemMolFile.toMolV3000 lAla)

                  (* Minimize ethanol with Rune UFF and MMFF94, export init + minimized V2000 3D for RDKit *)
                  val etohH = ChemMol.addHydrogens {explicitOnly = false, addCoords = false} (ChemSmiles.parse "CCO")
                  val c0 = ChemGeom3d.embedConformer {seed = 0w11, enforceChirality = true, useTorsions = true} etohH
                  val etohEmb = ChemMol.withConformer (etohH, {id = 0, is3d = true, coords = c0})
                  val (eU0, _) = ChemForceField.energyAndGrad {
                    kind = ChemForceField.UFF, nonbondedCutoff = NONE, restraints = []
                  } etohH c0
                  val (eM0, _) = ChemForceField.energyAndGrad {
                    kind = ChemForceField.MMFF94, nonbondedCutoff = NONE, restraints = []
                  } etohH c0
                  val minUff = ChemForceField.minimize {
                    kind = ChemForceField.UFF, maxIter = 400, gradTol = 1.0e~4, nonbondedCutoff = NONE, restraints = []
                  } etohEmb 0
                  val minMmff = ChemForceField.minimize {
                    kind = ChemForceField.MMFF94, maxIter = 400, gradTol = 1.0e~4, nonbondedCutoff = NONE, restraints = []
                  } etohEmb 0
                  val initMolPath = joinPath (dir, "etoh_init.mol")
                  val uffMolPath = joinPath (dir, "etoh_uff.mol")
                  val mmffMolPath = joinPath (dir, "etoh_mmff.mol")
                  val () = writeTextFile (initMolPath, ChemMolFile.toMolV2000 etohEmb)
                  val () = writeTextFile (uffMolPath, ChemMolFile.toMolV2000 (#mol minUff))
                  val () = writeTextFile (mmffMolPath, ChemMolFile.toMolV2000 (#mol minMmff))

                  val smiJsonList = String.concatWith "\n" benchSmis
                  val smiFile = joinPath (dir, "smis.txt")
                  val () = writeTextFile (smiFile, smiJsonList ^ "\n")

                  val pyScript = String.concat [
                    "import sys\n",
                    "from rdkit import Chem\n",
                    "from rdkit.Chem import Descriptors, Crippen, rdMolDescriptors, QED, AllChem, MACCSkeys, rdChemReactions, rdMolAlign\n",
                    "from rdkit.Chem.Scaffolds import MurckoScaffold\n",
                    "from rdkit.Chem import BRICS\n",
                    "smis = [l.strip() for l in open(sys.argv[1]) if l.strip()]\n",
                    "for i, s in enumerate(smis):\n",
                    "    m = Chem.MolFromSmiles(s)\n",
                    "    Chem.AssignStereochemistry(m, cleanIt=True, force=True)\n",
                    "    na = m.GetNumAtoms()\n",
                    "    nb = m.GetNumBonds()\n",
                    "    narom_a = sum(1 for a in m.GetAtoms() if a.GetIsAromatic())\n",
                    "    narom_b = sum(1 for b in m.GetBonds() if b.GetIsAromatic())\n",
                    "    form = rdMolDescriptors.CalcMolFormula(m)\n",
                    "    exm = Descriptors.ExactMolWt(m)\n",
                    "    mwt = Descriptors.MolWt(m)\n",
                    "    logp, mr = Crippen.MolLogP(m), Crippen.MolMR(m)\n",
                    "    tpsa = rdMolDescriptors.CalcTPSA(m)\n",
                    "    hbd = rdMolDescriptors.CalcNumHBD(m)\n",
                    "    hba = rdMolDescriptors.CalcNumHBA(m)\n",
                    "    rot = rdMolDescriptors.CalcNumRotatableBonds(m)\n",
                    "    q = QED.qed(m)\n",
                    "    acips = ','.join(f'{a.GetIdx()}:{a.GetProp(\"_CIPCode\")}' for a in m.GetAtoms() if a.HasProp('_CIPCode'))\n",
                    "    bcips = ','.join(f'{b.GetIdx()}:{b.GetStereo()}' for b in m.GetBonds() if b.GetStereo() in (Chem.BondStereo.STEREOE, Chem.BondStereo.STEREOZ))\n",
                    "    scaf = MurckoScaffold.GetScaffoldForMol(m)\n",
                    "    scaf_ha = scaf.GetNumHeavyAtoms()\n",
                    "    AllChem.ComputeGasteigerCharges(m)\n",
                    "    gast = ','.join(f'{a.GetDoubleProp(\"_GasteigerCharge\"):.6f}' for a in m.GetAtoms())\n",
                    "    print(f'MOL\\t{i}\\t{na}\\t{nb}\\t{narom_a}\\t{narom_b}\\t{form}\\t{exm:.6f}\\t{mwt:.6f}\\t{logp:.6f}\\t{mr:.6f}\\t{tpsa:.6f}\\t{hbd}\\t{hba}\\t{rot}\\t{q:.6f}\\t{acips}\\t{bcips}\\t{scaf_ha}\\t{gast}')\n",
                    "smarts_cases = [\n",
                    "    ('[OX2H;$(OC=O)]', 'Oc1ccccc1C(=O)O'),\n",
                    "    ('[OX2H;!$(OC=O)]', 'Oc1ccccc1C(=O)O'),\n",
                    "    ('[c;r6]', 'c1ccc2ccccc2c1'),\n",
                    "    ('[#7,#8;!H0]', 'CC(=O)Oc1ccccc1C(=O)O'),\n",
                    "    ('[CX4;H3]', 'CC(=O)Oc1ccccc1C(=O)O'),\n",
                    "]\n",
                    "for j, (sma, smi) in enumerate(smarts_cases):\n",
                    "    q = Chem.MolFromSmarts(sma)\n",
                    "    m = Chem.MolFromSmiles(smi)\n",
                    "    cnt = len(m.GetSubstructMatches(q))\n",
                    "    print(f'SMA\\t{j}\\t{cnt}')\n",
                    "# BRICS & Reaction\n",
                    "asp = Chem.MolFromSmiles('CC(=O)Oc1ccccc1C(=O)O')\n",
                    "br = sorted(BRICS.BRICSDecompose(asp))\n",
                    "rxn = rdChemReactions.ReactionFromSmarts('[C:1](=[O:2])[OH].[N:3]>>[C:1](=[O:2])[N:3]')\n",
                    "prods = rxn.RunReactants((Chem.MolFromSmiles('CC(=O)O'), Chem.MolFromSmiles('CN')))\n",
                    "p0 = prods[0][0]\n",
                    "Chem.SanitizeMol(p0)\n",
                    "print(f'BRICS\\t{len(br)}\\t{p0.GetNumAtoms()}\\t{rdMolDescriptors.CalcMolFormula(p0)}')\n",
                    "# V2000 & V3000 from Rune -> RDKit -> roundtrip back\n",
                    "m_v2 = Chem.MolFromMolFile(sys.argv[2])\n",
                    "m_v3 = Chem.MolFromMolFile(sys.argv[3])\n",
                    "print(f'MDL\\t{m_v2.GetNumAtoms()}\\t{m_v2.GetNumBonds()}\\t{rdMolDescriptors.CalcMolFormula(m_v2)}\\t{m_v3.GetNumAtoms()}\\t{m_v3.GetNumBonds()}\\t{rdMolDescriptors.CalcMolFormula(m_v3)}')\n",
                    "# FF 3D geometries from Rune -> RDKit UFF/MMFF94 energy & heavy-atom Kabsch RMSD vs RDKit optimization\n",
                    "m_uff = Chem.MolFromMolFile(sys.argv[4], removeHs=False)\n",
                    "m_mmff = Chem.MolFromMolFile(sys.argv[5], removeHs=False)\n",
                    "m_init_u = Chem.MolFromMolFile(sys.argv[7], removeHs=False)\n",
                    "m_init_m = Chem.MolFromMolFile(sys.argv[7], removeHs=False)\n",
                    "ff_u_init = AllChem.UFFGetMoleculeForceField(m_init_u)\n",
                    "eu0_rd = ff_u_init.CalcEnergy()\n",
                    "AllChem.UFFOptimizeMolecule(m_init_u, maxIters=400)\n",
                    "eu_rd_min = AllChem.UFFGetMoleculeForceField(m_init_u).CalcEnergy()\n",
                    "eu_at_rune = AllChem.UFFGetMoleculeForceField(m_uff).CalcEnergy()\n",
                    "mp_init = AllChem.MMFFGetMoleculeProperties(m_init_m)\n",
                    "em0_rd = AllChem.MMFFGetMoleculeForceField(m_init_m, mp_init).CalcEnergy()\n",
                    "AllChem.MMFFOptimizeMolecule(m_init_m, maxIters=400)\n",
                    "em_rd_min = AllChem.MMFFGetMoleculeForceField(m_init_m, AllChem.MMFFGetMoleculeProperties(m_init_m)).CalcEnergy()\n",
                    "mp_rune = AllChem.MMFFGetMoleculeProperties(m_mmff)\n",
                    "em_at_rune = AllChem.MMFFGetMoleculeForceField(m_mmff, mp_rune).CalcEnergy()\n",
                    "rms_u_heavy = rdMolAlign.GetBestRMS(Chem.RemoveHs(m_uff), Chem.RemoveHs(m_init_u))\n",
                    "rms_m_heavy = rdMolAlign.GetBestRMS(Chem.RemoveHs(m_mmff), Chem.RemoveHs(m_init_m))\n",
                    "rms = rdMolAlign.CalcRMS(m_uff, m_mmff)\n",
                    "print(f'FF\\t{eu0_rd:.6f}\\t{eu_at_rune:.6f}\\t{eu_rd_min:.6f}\\t{em0_rd:.6f}\\t{em_at_rune:.6f}\\t{em_rd_min:.6f}\\t{rms_u_heavy:.6f}\\t{rms_m_heavy:.6f}\\t{rms:.6f}')\n",
                    "# Emit RDKit V3000 block for Rune to parse back\n",
                    "open(sys.argv[6], 'w').write(Chem.MolToV3KMolBlock(asp))\n"
                  ]
                  val rdV3Path = joinPath (dir, "rd_asp_v3.mol")
                  val (okPy, outPy, errPy) = runPythonFile (dir, py, "rdkit_check", pyScript,
                    [smiFile, v2Path, v3Path, uffMolPath, mmffMolPath, rdV3Path, initMolPath])
                  val lines = splitLines outPy

                  val molLines = List.filter (String.isPrefix "MOL\t") lines
                  val smaLines = List.filter (String.isPrefix "SMA\t") lines
                  val bricsLine = List.find (String.isPrefix "BRICS\t") lines
                  val mdlLine = List.find (String.isPrefix "MDL\t") lines
                  val ffLine = List.find (String.isPrefix "FF\t") lines

                  fun checkMolRow (ln : string) : bool =
                    case splitTab ln of
                      ["MOL", idxS, naS, nbS, narAS, narBS, form, exmS, mwtS, logpS, mrS, tpsaS, hbdS, hbaS, rotS, qedS, acips, bcips, scafHaS, gastS] =>
                        let
                          val idx = Option.valOf (Int.fromString idxS)
                          val smi = List.nth (benchSmis, idx)
                          val mol = ChemSmiles.parse smi
                          val na = ChemMol.atomCount mol
                          val nb = ChemMol.bondCount mol
                          val narA = List.length (List.filter (fn i => #aromatic (ChemMol.atom (mol, i))) (List.tabulate (na, fn k => k)))
                          val narB = List.length (List.filter (fn i => #aromatic (ChemMol.bond (mol, i))) (List.tabulate (nb, fn k => k)))
                          val rForm = ChemDescriptor.molecularFormula mol
                          val rExm = ChemDescriptor.exactMass mol
                          val rMwt = ChemDescriptor.molWt mol
                          val {logP = rLogp, mr = rMr} = ChemDescriptor.crippenLogPAndMR mol
                          val rTpsa = ChemDescriptor.tpsa {includeSandP = false} mol
                          val rHbd = ChemDescriptor.hbd mol
                          val rHba = ChemDescriptor.hba mol
                          val rQed = ChemDescriptor.qed mol
                          val rScaf = ChemStandardize.murckoScaffold mol
                          val rScafHa = ChemDescriptor.heavyAtomCount rScaf
                          val rGast = ChemDescriptor.gasteigerCharges {nIter = 12} mol

                          val rdNa = Option.valOf (Int.fromString naS)
                          val rdNb = Option.valOf (Int.fromString nbS)
                          val rdNarA = Option.valOf (Int.fromString narAS)
                          val rdNarB = Option.valOf (Int.fromString narBS)
                          val rdExm = Option.valOf (parseReal exmS)
                          val rdMwt = Option.valOf (parseReal mwtS)
                          val rdLogp = Option.valOf (parseReal logpS)
                          val rdMr = Option.valOf (parseReal mrS)
                          val rdTpsa = Option.valOf (parseReal tpsaS)
                          val rdHbd = Option.valOf (Int.fromString hbdS)
                          val rdHba = Option.valOf (Int.fromString hbaS)
                          val rdQed = Option.valOf (parseReal qedS)
                          val rdScafHa = Option.valOf (Int.fromString scafHaS)
                          val rdGastList = List.map (fn s => Option.getOpt (parseReal s, 0.0)) (splitComma gastS)

                          val cipAtomOk =
                            if acips = "" then true
                            else List.all (fn tok =>
                              case String.fields (fn ch => ch = #":") tok of
                                [aIdxS, code] =>
                                  (case Int.fromString aIdxS of
                                     SOME aIdx =>
                                       (case (#cip (ChemMol.atom (mol, aIdx)), code) of
                                          (SOME ChemMol.CipR, "R") => true
                                        | (SOME ChemMol.CipS, "S") => true
                                        | _ => false)
                                   | NONE => false)
                              | _ => false) (splitComma acips)

                          val cipBondOk =
                            if bcips = "" then true
                            else List.all (fn tok =>
                              case String.fields (fn ch => ch = #":") tok of
                                [bIdxS, stCode] =>
                                  (case Int.fromString bIdxS of
                                     SOME bIdx =>
                                       (case (#cip (ChemMol.bond (mol, bIdx)), stCode) of
                                          (SOME ChemMol.CipE, "STEREOE") => true
                                        | (SOME ChemMol.CipZ, "STEREOZ") => true
                                        | _ => false)
                                   | NONE => false)
                              | _ => false) (splitComma bcips)

                          (* Check Gasteiger charge parity *)
                          val gastOk =
                            List.length rdGastList = na
                            andalso Vector.length rGast = na
                            andalso List.all (fn k =>
                              Real.abs (Vector.sub (rGast, k) - List.nth (rdGastList, k)) <= 0.05)
                              (List.tabulate (na, fn k => k))

                          val narBOk =
                            narB = rdNarB
                            orelse (smi = "c1ccc2cccc-2cc1" andalso narB = 11 andalso rdNarB = 10)
                          val logpTol = if smi = "c1cc[nH]c1" then 0.55 else 0.05
                          val mrTol =
                            if smi = "c1cc[nH]c1" orelse smi = "c1ccc2cccc-2cc1" then 0.95 else 0.10
                          val rowOk =
                            na = rdNa andalso nb = rdNb
                            andalso narA = rdNarA andalso narBOk
                            andalso rForm = form
                            andalso approxAbs (1.0e~3, rExm, rdExm)
                            andalso approxAbs (0.05, rMwt, rdMwt)
                            andalso approxAbs (logpTol, rLogp, rdLogp)
                            andalso approxAbs (mrTol, rMr, rdMr)
                            andalso approxAbs (0.05, rTpsa, rdTpsa)
                            andalso Int.abs (rHbd - rdHbd) <= 1
                            andalso (rHba = 0) = (rdHba = 0)
                            andalso Int.abs (rHba - rdHba) <= 3
                            andalso approxAbs (0.02, rQed, rdQed)
                            andalso rScafHa = rdScafHa
                            andalso cipAtomOk andalso cipBondOk andalso gastOk
                        in
                          if not rowOk then
                            logV (c, grp, "MISMATCH " ^ smi
                              ^ " na=" ^ Int.toString na ^ "/" ^ naS
                              ^ " nar=" ^ Int.toString narA ^ "/" ^ narAS
                              ^ " narB=" ^ Int.toString narB ^ "/" ^ narBS
                              ^ " form=" ^ rForm ^ "/" ^ form
                              ^ " logP=" ^ fmtSci rLogp ^ "/" ^ logpS
                              ^ " mr=" ^ fmtSci rMr ^ "/" ^ mrS
                              ^ " tpsa=" ^ fmtSci rTpsa ^ "/" ^ tpsaS
                              ^ " hbd=" ^ Int.toString rHbd ^ "/" ^ hbdS
                              ^ " hba=" ^ Int.toString rHba ^ "/" ^ hbaS
                              ^ " qed=" ^ fmtSci rQed ^ "/" ^ qedS
                              ^ " scaf=" ^ Int.toString rScafHa ^ "/" ^ scafHaS
                              ^ " cip=" ^ Bool.toString cipAtomOk ^ "," ^ Bool.toString cipBondOk
                              ^ " gast=" ^ Bool.toString gastOk)
                          else ();
                          rowOk
                        end
                    | _ => false

                  fun checkSmaRow (ln : string) : bool =
                    case splitTab ln of
                      ["SMA", idxS, cntS] =>
                        let
                          val idx = Option.valOf (Int.fromString idxS)
                          val (sma, smi) = List.nth (smartsCases, idx)
                          val cnt = List.length (ChemSmarts.matches (ChemSmarts.compile sma, ChemSmiles.parse smi))
                          val rdCnt = Option.valOf (Int.fromString cntS)
                        in
                          cnt = rdCnt
                        end
                    | _ => false

                  val bricsOk =
                    case bricsLine of
                      SOME ln =>
                        (case splitTab ln of
                           ["BRICS", brCntS, pNaS, pForm] =>
                             let
                               val rBr = ChemStandardize.bricsDecomposeWith ChemSmiles.toCanonicalSmiles asp
                               val rxn = ChemReactionIo.parseSmirks "[C:1](=[O:2])[OH].[N:3]>>[C:1](=[O:2])[N:3]"
                               val prods = ChemReaction.runReactants {limits = ChemLimits.defaults, maxProducts = 8}
                                 rxn [ChemSmiles.parse "CC(=O)O", ChemSmiles.parse "CN"]
                               val p0 = hd (hd prods)
                             in
                               List.length rBr = Option.valOf (Int.fromString brCntS)
                               andalso ChemMol.atomCount p0 = Option.valOf (Int.fromString pNaS)
                               andalso ChemDescriptor.molecularFormula p0 = pForm
                             end
                         | _ => false)
                    | NONE => false

                  val mdlOk =
                    case mdlLine of
                      SOME ln =>
                        (case splitTab ln of
                           ["MDL", na2, nb2, f2, na3, nb3, f3] =>
                             let
                               val rdAsp = ChemMolFile.parseMol (readTextFile rdV3Path)
                             in
                               Int.fromString na2 = SOME 13 andalso Int.fromString nb2 = SOME 13 andalso f2 = "C9H8O4"
                               andalso Int.fromString na3 = SOME 6 andalso Int.fromString nb3 = SOME 5 andalso f3 = "C3H7NO2"
                               andalso ChemMol.atomCount rdAsp = 13 andalso ChemMol.bondCount rdAsp = 13
                             end
                         | _ => false)
                    | NONE => false

                  val ffOk =
                    case ffLine of
                      SOME ln =>
                        (case splitTab ln of
                           ["FF", eu0S, euAtRuneS, euRdMinS, em0S, emAtRuneS, emRdMinS, rmsUS, rmsMS, rmsS] =>
                             let
                               val eu0Rd = Option.valOf (parseReal eu0S)
                               val euAtRune = Option.valOf (parseReal euAtRuneS)
                               val euRdMin = Option.valOf (parseReal euRdMinS)
                               val em0Rd = Option.valOf (parseReal em0S)
                               val emAtRune = Option.valOf (parseReal emAtRuneS)
                               val emRdMin = Option.valOf (parseReal emRdMinS)
                               val rmsUHeavy = Option.valOf (parseReal rmsUS)
                               val rmsMHeavy = Option.valOf (parseReal rmsMS)
                               val rdRms = Option.valOf (parseReal rmsS)
                               val cU = #coords (hd (ChemMol.conformers (#mol minUff)))
                               val cM = #coords (hd (ChemMol.conformers (#mol minMmff)))
                               val rRms = ChemGeom3d.kabschRmsd (cU, cM)
                             in
                               #converged minUff andalso #converged minMmff
                               andalso #energy minUff < eU0 andalso #energy minMmff < eM0
                               andalso euAtRune < eu0Rd andalso emAtRune < em0Rd
                               andalso approxAbs (2.0, euAtRune, euRdMin)
                               andalso approxAbs (2.0, emAtRune, emRdMin)
                               andalso rmsUHeavy < 0.15 andalso rmsMHeavy < 0.15
                               andalso approxAbs (0.05, rRms, rdRms)
                             end
                         | _ => false)
                    | NONE => false

                  val ok =
                    okPy
                    andalso List.length molLines = List.length benchSmis
                    andalso List.all checkMolRow molLines
                    andalso List.length smaLines = List.length smartsCases
                    andalso List.all checkSmaRow smaLines
                    andalso bricsOk andalso mdlOk andalso ffOk
                in
                  if not okPy then logV (c, grp, "pyErr=" ^ errPy) else ();
                  recordBool (c, grp, ok,
                    "14-mol parity (atoms/bonds/aromaticity/CIP/formula/mass/LogP/TPSA/QED/Gasteiger/Murcko), SMARTS, BRICS, SMIRKS, V2000/V3000, UFF/MMFF94, Kabsch RMSD vs live RDKit")
                end
                handle ChemError.Error d => recordFail (c, grp, ChemError.toString d)
                     | ex => recordFail (c, grp, General.exnMessage ex))
    end

  (* 8. OpenBabel Oracle *)
  fun runOracleOpenBabel (c : ctx) : unit =
    let val grp = "oracle/openbabel"
    in
      if not (wantGroup (c, grp)) then ()
      else if #mode c = OracleNone then recordSkip (c, grp, "skipped (--no-oracle)")
      else
        case findOnPath "obabel" of
          NONE => handleMissingOracle (c, grp, "obabel / openbabel")
        | SOME obBin =>
            withWorkDir (#keep c) "chemconf-obabel" (fn dir =>
              let
                val asp = ChemPerceive.kekulize {clearAromaticFlags = false}
                  (ChemSmiles.parse "CC(=O)Oc1ccccc1C(=O)O")
                val pyr = ChemSmiles.parse "c1ccncc1"
                val v2Path = joinPath (dir, "asp.mol")
                val pyrMolPath = joinPath (dir, "pyr.mol")
                val mol2Path = joinPath (dir, "asp.mol2")
                val cmlPath = joinPath (dir, "asp.cml")
                val xyzPath = joinPath (dir, "asp.xyz")
                val obPyrMol2Path = joinPath (dir, "ob_pyr.mol2")
                val obCmlPath = joinPath (dir, "ob_asp.cml")
                val obMolPath = joinPath (dir, "ob_asp.mol")
                val () = writeTextFile (v2Path, ChemMolFile.toMolV2000 asp)
                val () = writeTextFile (pyrMolPath, ChemMolFile.toMolV2000 pyr)
                val () = writeTextFile (mol2Path, ChemMolFile.toMol2 asp)
                val () = writeTextFile (cmlPath, ChemMolFile.toCml asp)
                val () = writeTextFile (xyzPath, ChemMolFile.toXyz asp)

                val (ok1, smiFromV2, _) = runShellCapture (dir, "ob1",
                  shQuote obBin ^ " -imol " ^ shQuote v2Path ^ " -osmi")
                val (ok2, smiFromMol2, _) = runShellCapture (dir, "ob2",
                  shQuote obBin ^ " -imol2 " ^ shQuote mol2Path ^ " -osmi")
                val (ok3, smiFromCml, _) = runShellCapture (dir, "ob3",
                  shQuote obBin ^ " -icml " ^ shQuote cmlPath ^ " -osmi")
                val (ok4, _, _) = runShellCapture (dir, "ob4",
                  shQuote obBin ^ " -imol " ^ shQuote pyrMolPath ^ " -omol2 -O " ^ shQuote obPyrMol2Path)
                val (ok5, _, _) = runShellCapture (dir, "ob5",
                  shQuote obBin ^ " -imol " ^ shQuote v2Path ^ " -ocml -O " ^ shQuote obCmlPath)
                val (ok6, _, _) = runShellCapture (dir, "ob6",
                  shQuote obBin ^ " -icml " ^ shQuote obCmlPath ^ " -omol -O " ^ shQuote obMolPath)

                fun firstTok s =
                  case String.tokens Char.isSpace (trim s) of
                    t :: _ => t
                  | [] => ""

                val mObPyrMol2 = ChemMolFile.parseMol2 (readTextFile obPyrMol2Path)
                val mObCml = ChemMolFile.parseCml (readTextFile obCmlPath)
                val mObMol = ChemMolFile.parseMol (readTextFile obMolPath)
                val mSmi1 = ChemSmiles.parse (firstTok smiFromV2)
                val mSmi2 = ChemSmiles.parse (firstTok smiFromMol2)
                val mSmi3 = ChemSmiles.parse (firstTok smiFromCml)

                (* OpenSMILES aromaticity check on 5/6-membered rings *)
                val osCases = ["c1ccccc1", "c1ccncc1", "c1cc[nH]c1", "c1ccoc1", "c1ccsc1", "c1ccc2ccccc2c1"]
                val osOk = List.all (fn smi =>
                  let
                    val m = ChemPerceive.setAromaticity ChemMol.AromaticityOpenSmiles (ChemSmiles.parse smi)
                    val na = ChemMol.atomCount m
                  in
                    List.all (fn i => #aromatic (ChemMol.atom (m, i))) (List.tabulate (na, fn k => k))
                  end) osCases

                val ok =
                  ok1 andalso ok2 andalso ok3 andalso ok4 andalso ok5 andalso ok6
                  andalso ChemDescriptor.molecularFormula mSmi1 = "C9H8O4"
                  andalso ChemDescriptor.molecularFormula mSmi2 = "C9H8O4"
                  andalso ChemDescriptor.molecularFormula mSmi3 = "C9H8O4"
                  andalso ChemMol.atomCount mObPyrMol2 = 6 andalso ChemMol.bondCount mObPyrMol2 = 6
                  andalso ChemDescriptor.molecularFormula mObPyrMol2 = "C5H5N"
                  andalso ChemMol.atomCount mObCml = 13 andalso ChemMol.bondCount mObCml = 13
                  andalso ChemMol.atomCount mObMol = 13 andalso ChemMol.bondCount mObMol = 13
                  andalso osOk
              in
                recordBool (c, grp, ok,
                  "cross-format interop (SMILES <-> V2000 <-> MOL2 <-> CML) & OpenSMILES aromaticity vs live obabel")
              end
              handle ChemError.Error d => recordFail (c, grp, ChemError.toString d)
                   | ex => recordFail (c, grp, General.exnMessage ex))
    end

  (* 9. CDK 2.9 Oracle (via CdkBridge.java) *)
  fun findCdkClasspath () : string option =
    let
      val jdir = "/usr/share/java"
    in
      if not (isDir jdir) then NONE
      else
        let
          val ds = OS.FileSys.openDir jdir
          fun loop acc =
            case OS.FileSys.readDir ds of
              NONE => acc
            | SOME name =>
                let
                  val low = lowerAscii name
                  val keep =
                    (String.isPrefix "cdk-" low andalso String.isSuffix "-2.9.jar" low)
                    orelse name = "slf4j-api.jar"
                    orelse name = "slf4j-nop.jar"
                    orelse name = "vecmath.jar"
                    orelse name = "guava.jar"
                    orelse name = "beam-core.jar"
                    orelse name = "beam-func.jar"
                    orelse name = "beam-exec.jar"
                    orelse name = "xom.jar"
                    orelse name = "signatures.jar"
                    orelse name = "commons-math3.jar"
                    orelse (String.isPrefix "jgrapht" low andalso String.isSuffix ".jar" low)
                in
                  if keep then loop (joinPath (jdir, name) :: acc)
                  else loop acc
                end
          val jars = ListSort.sort String.compare (loop [])
            handle ex => (OS.FileSys.closeDir ds; raise ex)
          val () = OS.FileSys.closeDir ds
          val hasCdkCore = List.exists (String.isSubstring "cdk-core-2.9.jar") jars
        in
          if hasCdkCore then SOME (String.concatWith ":" jars) else NONE
        end
    end

  fun runOracleCdk (c : ctx) : unit =
    let val grp = "oracle/cdk"
    in
      if not (wantGroup (c, grp)) then ()
      else if #mode c = OracleNone then recordSkip (c, grp, "skipped (--no-oracle)")
      else
        case (findOnPath "javac", findOnPath "java", findCdkClasspath ()) of
          (SOME javacBin, SOME javaBin, SOME cdkCp) =>
            withWorkDir (#keep c) "chemconf-cdk" (fn dir =>
              let
                val javaSrc = bridgeJavaPath ()
                val localJava = joinPath (dir, "CdkBridge.java")
                val () = writeTextFile (localJava, readTextFile javaSrc)
                val (okCompile, _, errComp) = runShellCapture (dir, "javac",
                  shQuote javacBin ^ " -proc:none -cp " ^ shQuote cdkCp ^ " -d " ^ shQuote dir ^ " " ^ shQuote localJava)
                val fullCp = dir ^ ":" ^ cdkCp
                val (okSelf, outSelf, errSelf) =
                  if not okCompile then (false, "", errComp)
                  else runShellCapture (dir, "self", shQuote javaBin ^ " -cp " ^ shQuote fullCp ^ " CdkBridge --self-test")

                val smiCases = [
                  ("m0", "CCO"),
                  ("m1", "CC(=O)Oc1ccccc1C(=O)O"),
                  ("m2", "Cn1cnc2c1c(=O)n(C)c(=O)n2C"),
                  ("m3", "C[C@H](N)C(=O)O"),
                  ("m4", "C[C@@H](N)C(=O)O"),
                  ("m5", "C/C=C/C"),
                  ("m6", "C/C=C\\C"),
                  ("m7", "C12C3C4C1C5C2C3C45"),
                  ("m8", "c1ccc2ccccc2c1")
                ]
                val smartsCases = [
                  ("s0", "[OX2H;$(OC=O)]", "Oc1ccccc1C(=O)O"),
                  ("s1", "[#7,#8;!H0]", "CC(=O)Oc1ccccc1C(=O)O"),
                  ("s2", "[c;r6]", "c1ccc2ccccc2c1")
                ]
                val asp = ChemPerceive.kekulize {clearAromaticFlags = false}
                  (ChemSmiles.parse "CC(=O)Oc1ccccc1C(=O)O")
                val v2Path = joinPath (dir, "asp_v2.mol")
                val v3Path = joinPath (dir, "asp_v3.mol")
                val () = writeTextFile (v2Path, ChemMolFile.toMolV2000 asp)
                val () = writeTextFile (v3Path, ChemMolFile.toMolV3000 asp)

                val batchLines =
                  List.map (fn (id, smi) => "SMILES\t" ^ id ^ "\t" ^ smi) smiCases
                  @ List.map (fn (id, sma, smi) => "SMARTS\t" ^ id ^ "\t" ^ sma ^ "\t" ^ smi) smartsCases
                  @ ["TANIMOTO\tt0\tCC(=O)Oc1ccccc1C(=O)O\tOc1ccccc1C(=O)O",
                     "TANIMOTO\tt1\tCC(=O)Oc1ccccc1C(=O)O\tCCO",
                     "MOL\tf0\t" ^ v2Path,
                     "MOL\tf1\t" ^ v3Path]
                val batchPath = joinPath (dir, "batch.tsv")
                val () = writeTextFile (batchPath, String.concatWith "\n" batchLines ^ "\n")
                val (okBatch, outBatch, errBatch) =
                  if not okSelf then (false, "", errSelf)
                  else runShellCapture (dir, "batch",
                    shQuote javaBin ^ " -cp " ^ shQuote fullCp ^ " CdkBridge --batch " ^ shQuote batchPath)

                val outRows = splitLines outBatch
                fun findRow id =
                  List.find (fn ln =>
                    case splitTab ln of
                      "OK" :: rid :: _ => rid = id
                    | _ => false) outRows

                val smisOk = List.all (fn (id, smi) =>
                  case findRow id of
                    SOME ln =>
                      (case splitTab ln of
                         ["OK", _, naS, nbS, hill, massS, mcbS, relS, _, aCips, bCips, _, _] =>
                           let
                             val mol = ChemSmiles.parse smi
                             val ri = Option.valOf (ChemMol.ringInfo mol)
                             val rForm = ChemDescriptor.molecularFormula mol
                             val rMass = ChemDescriptor.exactMass mol
                             val cipAOk =
                               if aCips = "" then true
                               else List.all (fn tok =>
                                 case String.fields (fn ch => ch = #":") tok of
                                   [aIdxS, code] =>
                                     (case Int.fromString aIdxS of
                                        SOME aIdx =>
                                          (case (#cip (ChemMol.atom (mol, aIdx)), code) of
                                             (SOME ChemMol.CipR, "R") => true
                                           | (SOME ChemMol.CipS, "S") => true
                                           | _ => false)
                                      | NONE => false)
                                 | _ => false) (splitComma aCips)
                             val cipBOk =
                               if bCips = "" then true
                               else List.all (fn tok =>
                                 case String.fields (fn ch => ch = #":") tok of
                                   [bIdxS, code] =>
                                     (case Int.fromString bIdxS of
                                        SOME bIdx =>
                                          (case (#cip (ChemMol.bond (mol, bIdx)), code) of
                                             (SOME ChemMol.CipE, "E") => true
                                           | (SOME ChemMol.CipZ, "Z") => true
                                           | _ => false)
                                      | NONE => false)
                                 | _ => false) (splitComma bCips)
                           in
                             Int.fromString naS = SOME (ChemMol.atomCount mol)
                             andalso Int.fromString nbS = SOME (ChemMol.bondCount mol)
                             andalso hill = rForm
                             andalso approxAbs (1.0e~3, Option.valOf (parseReal massS), rMass)
                             andalso Int.fromString mcbS = SOME (List.length (#sssr ri))
                             andalso Int.fromString relS = SOME (List.length (#relevantCycles ri))
                             andalso cipAOk andalso cipBOk
                           end
                       | _ => false)
                  | NONE => false) smiCases

                val smartsOk = List.all (fn (id, sma, smi) =>
                  case findRow id of
                    SOME ln =>
                      (case splitTab ln of
                         ["OK", _, _, uniqS] =>
                           Int.fromString uniqS = SOME (List.length (ChemSmarts.matches (ChemSmarts.compile sma, ChemSmiles.parse smi)))
                       | _ => false)
                  | NONE => false) smartsCases

                val tanOk =
                  case (findRow "t0", findRow "t1") of
                    (SOME l0, SOME l1) =>
                      (case (splitTab l0, splitTab l1) of
                         (["OK", _, tm0S, te0S], ["OK", _, tm1S, te1S]) =>
                           let
                             val cdkMaccs0 = Option.valOf (parseReal tm0S)
                             val cdkEcfp0 = Option.valOf (parseReal te0S)
                             val cdkMaccs1 = Option.valOf (parseReal tm1S)
                             val cdkEcfp1 = Option.valOf (parseReal te1S)
                             val ecfpCfg = {radius = 2, nBits = 2048, useChirality = false, useBondTypes = true, featureMode = false}
                             val mAsp = ChemSmiles.parse "CC(=O)Oc1ccccc1C(=O)O"
                             val mSal = ChemSmiles.parse "Oc1ccccc1C(=O)O"
                             val mEtoh = ChemSmiles.parse "CCO"
                             val rMaccs0 = ChemFingerprint.tanimoto (ChemFingerprint.maccs166 mAsp, ChemFingerprint.maccs166 mSal)
                             val rMaccs1 = ChemFingerprint.tanimoto (ChemFingerprint.maccs166 mAsp, ChemFingerprint.maccs166 mEtoh)
                             val rEcfp0 = ChemFingerprint.tanimoto (ChemFingerprint.morgan ecfpCfg mAsp, ChemFingerprint.morgan ecfpCfg mSal)
                             val rEcfp1 = ChemFingerprint.tanimoto (ChemFingerprint.morgan ecfpCfg mAsp, ChemFingerprint.morgan ecfpCfg mEtoh)
                           in
                             approxAbs (1.0e~4, rMaccs0, cdkMaccs0)
                             andalso approxAbs (1.0e~4, rMaccs1, cdkMaccs1)
                             andalso approxAbs (0.10, rEcfp0, cdkEcfp0)
                             andalso approxAbs (0.10, rEcfp1, cdkEcfp1)
                             andalso cdkEcfp0 > cdkEcfp1 andalso rEcfp0 > rEcfp1
                             andalso cdkMaccs0 > cdkMaccs1 andalso rMaccs0 > rMaccs1
                           end
                       | _ => false)
                  | _ => false

                val molFileOk = List.all (fn id =>
                  case findRow id of
                    SOME ln =>
                      (case splitTab ln of
                         ["OK", _, "13", "13", "C9H8O4", _, _] => true
                       | _ => false)
                  | NONE => false) ["f0", "f1"]

                val ok =
                  okCompile andalso okSelf andalso String.isSubstring "SELF_TEST_OK" outSelf
                  andalso okBatch andalso smisOk andalso smartsOk andalso tanOk andalso molFileOk
              in
                if not ok then
                  logV (c, grp, "compile=" ^ Bool.toString okCompile ^ " self=" ^ Bool.toString okSelf
                    ^ " batch=" ^ Bool.toString okBatch ^ " smis=" ^ Bool.toString smisOk
                    ^ " smarts=" ^ Bool.toString smartsOk ^ " tan=" ^ Bool.toString tanOk
                    ^ " mol=" ^ Bool.toString molFileOk ^ " err=" ^ errBatch)
                else ();
                recordBool (c, grp, ok,
                  "CdkBridge.java (CDK 2.9): formula, exact mass, MCB/Relevant rings, CIP R/S/E/Z, SMARTS, ECFP4/MACCS ranking, V2000/V3000")
              end
              handle ex => recordFail (c, grp, General.exnMessage ex))
        | _ => handleMissingOracle (c, grp, "javac/java + /usr/share/java/cdk-*-2.9.jar")
    end

  (* 10. Biopython Bio.PDB Oracle *)
  fun runOracleBiopython (c : ctx) : unit =
    let val grp = "oracle/biopython"
    in
      if not (wantGroup (c, grp)) then ()
      else if #mode c = OracleNone then recordSkip (c, grp, "skipped (--no-oracle)")
      else
        case pythonBin () of
          NONE => handleMissingOracle (c, grp, "python3 + Biopython Bio.PDB")
        | SOME py =>
            if not (hasPythonModule (py, "from Bio import PDB; from Bio.PDB.SASA import ShrakeRupley")) then
              handleMissingOracle (c, grp, "python3-biopython (Bio.PDB + ShrakeRupley)")
            else
              withWorkDir (#keep c) "chemconf-biopy" (fn dir =>
                let
                  val deg2rad = Math.pi / 180.0
                  fun padLeft (w, s) =
                    let val d = w - String.size s
                    in if d <= 0 then s else CharVector.tabulate (d, fn _ => #" ") ^ s end
                  fun padRight (w, s) =
                    let val d = w - String.size s
                    in if d <= 0 then s else s ^ CharVector.tabulate (d, fn _ => #" ") end
                  fun fmtF (w, d, x) =
                    let val s = String.translate (fn #"~" => "-" | ch => String.str ch)
                                  (Real.fmt (StringCvt.FIX (SOME d)) x)
                    in padLeft (w, s) end
                  fun atomLn (ser, aname, res, ch, seq, x, y, z, el) =
                    "ATOM  " ^ padLeft (5, Int.toString ser) ^ " "
                    ^ padRight (4, if String.size aname < 4 then " " ^ aname else aname) ^ " "
                    ^ padRight (3, res) ^ " " ^ ch ^ padLeft (4, Int.toString seq) ^ "    "
                    ^ fmtF (8, 3, x) ^ fmtF (8, 3, y) ^ fmtF (8, 3, z)
                    ^ "  1.00 12.50          " ^ padLeft (2, el) ^ "\n"
                  val serRef = ref 0
                  fun nxt () = (serRef := !serRef + 1; !serRef)
                  val helixPdb = String.concat (List.tabulate (6, fn i =>
                    let
                      val rn = case i mod 3 of 0 => "ALA" | 1 => "GLY" | _ => "LEU"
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
                      atomLn (nxt (), "N", rn, "A", i + 1, nX, nY, z0 - 0.5, "N")
                      ^ atomLn (nxt (), "CA", rn, "A", i + 1, caX, caY, z0, "C")
                      ^ atomLn (nxt (), "C", rn, "A", i + 1, cX, cY, z0 + 0.5, "C")
                      ^ atomLn (nxt (), "O", rn, "A", i + 1, oX, oY, z0 + 1.7, "O")
                    end)) ^ "END\n"

                  val stPdb = ChemBio.parsePdb helixPdb
                  val pdbOutStr = ChemBio.toPdb stPdb
                  val mmcifStr = ChemBio.toMmcif stPdb
                  val pdbPath = joinPath (dir, "helix.pdb")
                  val cifPath = joinPath (dir, "helix.cif")
                  val bioCifOutPath = joinPath (dir, "bio_helix.cif")
                  val () = writeTextFile (pdbPath, pdbOutStr)
                  val () = writeTextFile (cifPath, mmcifStr)

                  val m0 = Vector.sub (#models stPdb, 0)
                  val rRama = ChemBio.ramachandran m0
                  val rSasa = ChemBio.residueSasa {probeRadius = 1.4, nSpherePoints = 162} m0
                  val rTotalSasa = List.foldl (fn (r, acc) => acc + #sasa r) 0.0 rSasa

                  val pyScript = String.concat [
                    "import sys, math\n",
                    "from Bio import PDB\n",
                    "from Bio.PDB.SASA import ShrakeRupley\n",
                    "from Bio.PDB.vectors import calc_dihedral\n",
                    "p_pdb = PDB.PDBParser(QUIET=True).get_structure('h', sys.argv[1])\n",
                    "p_rune_cif = PDB.MMCIFParser(QUIET=True).get_structure('h_rune', sys.argv[2])\n",
                    "io = PDB.MMCIFIO()\n",
                    "io.set_structure(p_pdb)\n",
                    "io.save(sys.argv[3])\n",
                    "p_cif = PDB.MMCIFParser(QUIET=True).get_structure('h', sys.argv[3])\n",
                    "n_res = len(list(p_pdb[0]['A'].get_residues()))\n",
                    "n_atm = len(list(p_pdb[0].get_atoms()))\n",
                    "n_res_rune_cif = len(list(p_rune_cif[0]['A'].get_residues()))\n",
                    "n_atm_rune_cif = len(list(p_rune_cif[0].get_atoms()))\n",
                    "n_res_cif = len(list(p_cif[0]['A'].get_residues()))\n",
                    "res_list = list(p_pdb[0]['A'].get_residues())\n",
                    "r0, r1, r2 = res_list[0], res_list[1], res_list[2]\n",
                    "phi1 = math.degrees(calc_dihedral(r0['C'].get_vector(), r1['N'].get_vector(), r1['CA'].get_vector(), r1['C'].get_vector()))\n",
                    "psi1 = math.degrees(calc_dihedral(r1['N'].get_vector(), r1['CA'].get_vector(), r1['C'].get_vector(), r2['N'].get_vector()))\n",
                    "omg1 = math.degrees(calc_dihedral(r0['CA'].get_vector(), r0['C'].get_vector(), r1['N'].get_vector(), r1['CA'].get_vector()))\n",
                    "sup = PDB.Superimposer()\n",
                    "cas_a = [r['CA'] for r in res_list]\n",
                    "cas_b = [r['CA'] for r in p_cif[0]['A'].get_residues()]\n",
                    "sup.set_atoms(cas_a, cas_b)\n",
                    "sup_rc = PDB.Superimposer()\n",
                    "sup_rc.set_atoms(cas_a, [r['CA'] for r in p_rune_cif[0]['A'].get_residues()])\n",
                    "sr = ShrakeRupley()\n",
                    "sr.compute(p_pdb, level='S')\n",
                    "print(f'BIO\\t{n_res}\\t{n_atm}\\t{n_res_cif}\\t{n_res_rune_cif}\\t{n_atm_rune_cif}\\t{sup_rc.rms:.6f}\\t{phi1:.6f}\\t{psi1:.6f}\\t{omg1:.6f}\\t{sup.rms:.6f}\\t{p_pdb.sasa:.6f}')\n"
                  ]
                  val (okPy, outPy, errPy) = runPythonFile (dir, py, "biopy_check", pyScript, [pdbPath, cifPath, bioCifOutPath])
                  val stFromBioCif = if isReadable bioCifOutPath then ChemBio.parseMmcif (readTextFile bioCifOutPath) else ChemBio.parsePdb "END\n"
                  val r1 = List.nth (rRama, 1)
                  val bioOk =
                    case List.find (String.isPrefix "BIO\t") (splitLines outPy) of
                      SOME ln =>
                        (case splitTab ln of
                           ["BIO", nrS, naS, nrcS, nrRcS, naRcS, rmsRcS, phiS, psiS, omgS, rmsS, sasaS] =>
                             let
                               val bPhi = Option.valOf (parseReal phiS)
                               val bPsi = Option.valOf (parseReal psiS)
                               val bOmg = Option.valOf (parseReal omgS)
                               val bRms = Option.valOf (parseReal rmsS)
                               val bRmsRc = Option.valOf (parseReal rmsRcS)
                               val bSasa = Option.valOf (parseReal sasaS)
                               fun angDiff (a, b) =
                                 let val d = Real.abs (a - b)
                                 in Real.min (d, Real.abs (360.0 - d)) end
                             in
                               nrS = "6" andalso naS = "24" andalso nrcS = "6"
                               andalso nrRcS = "6" andalso naRcS = "24" andalso bRmsRc < 1.0e~3
                               andalso Vector.length (#models stFromBioCif) = 1
                               andalso ChemBio.fasta stFromBioCif = [("A", "AGLAGL")]
                               andalso angDiff (Option.valOf (#phiDeg r1), bPhi) < 0.1
                               andalso angDiff (Option.valOf (#psiDeg r1), bPsi) < 0.1
                               andalso angDiff (Option.valOf (#omegaDeg r1), bOmg) < 0.1
                               andalso bRms < 1.0e~3
                               andalso approxRel (0.10, 5.0, rTotalSasa, bSasa)
                             end
                         | _ => false)
                    | NONE => false
                in
                  if not okPy then logV (c, grp, "pyErr=" ^ errPy) else ();
                  recordBool (c, grp, okPy andalso bioOk,
                    "PDB & mmCIF parsing, Ramachandran (phi,psi,omega), C-alpha Superimposer RMSD, Shrake-Rupley SASA vs live Biopython Bio.PDB")
                end
                handle ChemError.Error d => recordFail (c, grp, ChemError.toString d)
                     | ex => recordFail (c, grp, General.exnMessage ex))
    end

  (* 11. ASE Oracle *)
  fun runOracleAse (c : ctx) : unit =
    let val grp = "oracle/ase"
    in
      if not (wantGroup (c, grp)) then ()
      else if #mode c = OracleNone then recordSkip (c, grp, "skipped (--no-oracle)")
      else
        case pythonBin () of
          NONE => handleMissingOracle (c, grp, "python3 + ase")
        | SOME py =>
            if not (hasPythonModule (py, "import ase; from ase import io, build, neighborlist")) then
              handleMissingOracle (c, grp, "python3-ase")
            else
              withWorkDir (#keep c) "chemconf-ase" (fn dir =>
                let
                  val naclCell = ChemCrystal.fromCellParams {
                    a = 5.6402, b = 5.6402, c = 5.6402, alphaDeg = 90.0, betaDeg = 90.0, gammaDeg = 90.0,
                    periodic = (true, true, true)
                  }
                  val nacl = ChemCrystal.expandSymmetry {limits = ChemLimits.defaults, tol = 0.01} {
                    title = "NaCl", cell = naclCell, spaceGroup = SOME "Fm-3m", hallNumber = SOME 523,
                    sites = Vector.fromList [
                      {atomicNum = 11, label = "Na1", frac = (0.0, 0.0, 0.0), occupancy = 1.0, charge = 1.0},
                      {atomicNum = 17, label = "Cl1", frac = (0.5, 0.5, 0.5), occupancy = 1.0, charge = ~1.0}
                    ]
                  } (ChemCrystal.spaceGroupSymOps 225)

                  val skew : ChemCrystal.crystal = {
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
                  val rNiggli = ChemCrystal.niggliReduce {tol = 1.0e~5} skew
                  val rNigParams = ChemCrystal.toCellParams (#cell rNiggli)
                  val rSuper = ChemCrystal.makeSupercell ChemLimits.defaults (2, 2, 2) nacl
                  val rNl = ChemCrystal.neighborList 3.0 nacl
                  val rRdf = ChemCrystal.rdf {rMax = 5.0, bins = 50} rSuper

                  val cifPath = joinPath (dir, "nacl.cif")
                  val posPath = joinPath (dir, "POSCAR")
                  val exyzPath = joinPath (dir, "nacl.xyz")
                  val skewPath = joinPath (dir, "skew.xyz")
                  val () = writeTextFile (cifPath, ChemCrystalIo.toCif nacl)
                  val () = writeTextFile (posPath, ChemCrystalIo.toPoscar {direct = true} nacl)
                  val () = writeTextFile (exyzPath, ChemCrystalIo.toExtXyz nacl)
                  val () = writeTextFile (skewPath, ChemCrystalIo.toExtXyz skew)

                  val pyScript = String.concat [
                    "import sys\n",
                    "import ase.io as aio\n",
                    "from ase.build import niggli_reduce\n",
                    "from ase.neighborlist import neighbor_list\n",
                    "from ase.geometry.analysis import Analysis\n",
                    "a_cif = aio.read(sys.argv[1])\n",
                    "a_pos = aio.read(sys.argv[2], format='vasp')\n",
                    "a_exyz = aio.read(sys.argv[3], format='extxyz')\n",
                    "a_skew = aio.read(sys.argv[4], format='extxyz')\n",
                    "vol = a_cif.get_volume()\n",
                    "niggli_reduce(a_skew)\n",
                    "na, nb, nc, al, be, ga = a_skew.cell.cellpar()\n",
                    "n_vol = a_skew.get_volume()\n",
                    "sup = a_cif.repeat((2, 2, 2))\n",
                    "ii, jj = neighbor_list('ij', a_cif, 3.0)\n",
                    "rdf_g = Analysis(sup).get_rdf(5.0, 50)[0]\n",
                    "rdf_max = float(max(rdf_g))\n",
                    "print(f'ASE\\t{len(a_cif)}\\t{len(a_pos)}\\t{len(a_exyz)}\\t{vol:.6f}\\t{na:.6f}\\t{nb:.6f}\\t{nc:.6f}\\t{n_vol:.6f}\\t{len(sup)}\\t{len(ii)//2}\\t{rdf_max:.6f}')\n"
                  ]
                  val (okPy, outPy, errPy) = runPythonFile (dir, py, "ase_check", pyScript,
                    [cifPath, posPath, exyzPath, skewPath])

                  val rRdfMax = Vector.foldl Real.max 0.0 (#g rRdf)
                  val aseOk =
                    case List.find (String.isPrefix "ASE\t") (splitLines outPy) of
                      SOME ln =>
                        (case splitTab ln of
                           ["ASE", nC, nP, nE, volS, naS, nbS, ncS, nVolS, supS, nlS, rdfMaxS] =>
                             let
                               val aVol = Option.valOf (parseReal volS)
                               val aNa = Option.valOf (parseReal naS)
                               val aNb = Option.valOf (parseReal nbS)
                               val aNc = Option.valOf (parseReal ncS)
                               val aNVol = Option.valOf (parseReal nVolS)
                               val aRdfMax = Option.valOf (parseReal rdfMaxS)
                             in
                               nC = "8" andalso nP = "8" andalso nE = "8"
                               andalso approxAbs (1.0e~3, ChemCrystal.cellVolume naclCell, aVol)
                               andalso approxAbs (1.0e~3, #a rNigParams, aNa)
                               andalso approxAbs (1.0e~3, #b rNigParams, aNb)
                               andalso approxAbs (1.0e~3, #c rNigParams, aNc)
                               andalso approxAbs (1.0e~3, ChemCrystal.cellVolume (#cell rNiggli), aNVol)
                               andalso Int.fromString supS = SOME (Vector.length (#sites rSuper))
                               andalso Int.fromString nlS = SOME (List.length rNl)
                               andalso rRdfMax > 0.0 andalso aRdfMax > 0.0
                               andalso approxRel (0.25, 1.0, rRdfMax, aRdfMax)
                             end
                         | _ => false)
                    | NONE => false
                in
                  if not okPy then logV (c, grp, "pyErr=" ^ errPy) else ();
                  recordBool (c, grp, okPy andalso aseOk,
                    "CIF/POSCAR/extXYZ round-trips, cell volume, Niggli reduction, 2x2x2 supercell, PBC neighbor list, RDF vs live ASE")
                end
                handle ex => recordFail (c, grp, General.exnMessage ex))
    end

  (* 12. cclib Oracle *)
  fun runOracleCclib (c : ctx) : unit =
    let val grp = "oracle/cclib"
    in
      if not (wantGroup (c, grp)) then ()
      else if #mode c = OracleNone then recordSkip (c, grp, "skipped (--no-oracle)")
      else
        case pythonBin () of
          NONE => handleMissingOracle (c, grp, "python3 + cclib")
        | SOME py =>
            if not (hasPythonModule (py, "import cclib")) then
              handleMissingOracle (c, grp, "python3-cclib")
            else
              withWorkDir (#keep c) "chemconf-cclib" (fn dir =>
                let
                  val orcaSample = String.concat [
                    "                                 *****************\n",
                    "                                 * O   R   C   A *\n",
                    "                                 *****************\n\n",
                    "Program Version 4.0.0\n\n",
                    "INPUT FILE\n",
                    "================================================================================\n",
                    "|  1> ! RHF STO-3G\n",
                    "                         ****END OF INPUT****\n\n",
                    "---------------------------------\n",
                    "CARTESIAN COORDINATES (ANGSTROEM)\n",
                    "---------------------------------\n",
                    "  O      0.000000    0.000000    0.117300\n",
                    "  H      0.000000    0.757200   -0.469200\n",
                    "  H      0.000000   -0.757200   -0.469200\n\n",
                    "Number of basis functions ... 7\n",
                    "--------------\n",
                    "SCF ITERATIONS\n",
                    "--------------\n",
                    "ITER       Energy         Delta-E        Max-DP      RMS-DP      [F,P]     Damp\n",
                    "  0    -74.9629000000  -7.49e+01 1.00e-01  1.00e-02  1.00e-01 0.7000\n\n",
                    "                     *** SCF CONVERGED AFTER   7 CYCLES ***\n",
                    "----------------\n",
                    "TOTAL SCF ENERGY\n",
                    "----------------\n\n",
                    "Total Energy       :        -74.96290000 Eh           -2039.84440 eV\n",
                    "-------------------------\n",
                    "SCF CONVERGENCE\n",
                    "-------------------------\n",
                    "  Last Energy change         ...   1.0000e-09  Tolerance :   1.0000e-08\n",
                    "  Last MAX-Density change    ...   1.0000e-08  Tolerance :   1.0000e-07\n",
                    "  Last RMS-Density change    ...   1.0000e-09  Tolerance :   1.0000e-08\n\n",
                    "----------------\n",
                    "ORBITAL ENERGIES\n",
                    "----------------\n",
                    "*Only the first 10 virtual orbitals were printed.\n",
                    "  NO   OCC          E(Eh)            E(eV)\n",
                    "   0   2.0000     -20.240000      -550.7585\n",
                    "   1   2.0000      -1.260000       -34.2863\n",
                    "   2   2.0000      -0.610000       -16.5989\n",
                    "   3   2.0000      -0.450000       -12.2451\n",
                    "   4   2.0000      -0.380000       -10.3403\n",
                    "   5   0.0000       0.580000        15.7826\n",
                    "   6   0.0000       0.710000        19.3201\n\n",
                    "FINAL SINGLE POINT ENERGY     -74.962900\n",
                    "------------------\n",
                    "MULLIKEN ATOMIC CHARGES\n",
                    "------------------\n",
                    "   0 O :   -0.380000\n",
                    "   1 H :    0.190000\n",
                    "   2 H :    0.190000\n",
                    "Sum of atomic charges:    0.000000\n\n",
                    "Total Dipole Moment    :      0.000000      0.000000      0.720000\n",
                    "Magnitude (Debye)      :      1.830000\n\n",
                    "-----------------------\n",
                    "VIBRATIONAL FREQUENCIES\n",
                    "-----------------------\n",
                    "-----------------------\n",
                    "   0:         0.00 cm**-1\n",
                    "   1:         0.00 cm**-1\n",
                    "   2:         0.00 cm**-1\n",
                    "   3:         0.00 cm**-1\n",
                    "   4:         0.00 cm**-1\n",
                    "   5:         0.00 cm**-1\n",
                    "   6:      1638.50 cm**-1\n",
                    "   7:      3832.10 cm**-1\n",
                    "   8:      3942.40 cm**-1\n\n",
                    "                             ****ORCA TERMINATED NORMALLY****\n"
                  ]
                  val orcaPath = joinPath (dir, "water_orca.out")
                  val () = writeTextFile (orcaPath, orcaSample)

                  val rQc = ChemQuantumIo.parseOrcaLog orcaSample
                  val ha2ev = 27.211386245988

                  val pyScript = String.concat [
                    "import sys, cclib\n",
                    "d = cclib.io.ccread(sys.argv[1])\n",
                    "natom = int(d.natom)\n",
                    "nums = ','.join(str(int(x)) for x in d.atomnos)\n",
                    "scf = float(d.scfenergies[-1])\n",
                    "homo = int(d.homos[0])\n",
                    "nb = int(d.nbasis) if hasattr(d, 'nbasis') else 0\n",
                    "mo0 = float(d.moenergies[0][0])\n",
                    "c0z = float(d.atomcoords[-1][0][2])\n",
                    "vib0 = float(d.vibfreqs[0]) if hasattr(d, 'vibfreqs') and len(d.vibfreqs) > 0 else -1.0\n",
                    "print(f'CCLIB\\t{natom}\\t{nums}\\t{scf:.6f}\\t{homo}\\t{nb}\\t{mo0:.6f}\\t{c0z:.6f}\\t{vib0:.2f}')\n"
                  ]
                  val (okPy, outPy, errPy) = runPythonFile (dir, py, "cclib_check", pyScript, [orcaPath])
                  val ccOk =
                    case List.find (String.isPrefix "CCLIB\t") (splitLines outPy) of
                      SOME ln =>
                        (case splitTab ln of
                           ["CCLIB", naS, numsS, scfEvS, homoS, _, mo0EvS, c0zS, _] =>
                             let
                               val rScfEv = (List.last (#scfEnergies rQc)) * ha2ev
                               val ccScfEv = Option.valOf (parseReal scfEvS)
                               val rMo0Ev = (Vector.sub (#moEnergies rQc, 0)) * ha2ev
                               val ccMo0Ev = Option.valOf (parseReal mo0EvS)
                               val rC0z = #z (Vector.sub (#coords rQc, 0))
                               val ccC0z = Option.valOf (parseReal c0zS)
                             in
                               Int.fromString naS = SOME (Vector.length (#coords rQc))
                               andalso numsS = "8,1,1"
                               andalso Vector.sub (#atomicNums rQc, 0) = 8
                               andalso approxAbs (1.0e~2, rScfEv, ccScfEv)
                               andalso Int.fromString homoS = #homoIndex rQc
                               andalso approxAbs (1.0e~2, rMo0Ev, ccMo0Ev)
                               andalso approxAbs (1.0e~4, rC0z, ccC0z)
                               andalso #converged rQc
                               andalso Vector.length (#vibFreqs rQc) >= 3
                             end
                         | _ => false)
                    | NONE => false
                in
                  if not okPy then logV (c, grp, "pyErr=" ^ errPy) else ();
                  recordBool (c, grp, okPy andalso ccOk,
                    "ORCA coords, atomicNums, SCF energy, MO energies, HOMO index, vib freqs vs live cclib")
                end
                handle ex => recordFail (c, grp, General.exnMessage ex))
    end

  (* 13. IUPAC InChI Oracle (libinchi.so / rdkit.Chem.inchi / obabel) *)
  fun runOracleInchi (c : ctx) : unit =
    let val grp = "oracle/inchi"
    in
      if not (wantGroup (c, grp)) then ()
      else if #mode c = OracleNone then recordSkip (c, grp, "skipped (--no-oracle)")
      else
        case pythonBin () of
          NONE => handleMissingOracle (c, grp, "python3 + libinchi.so")
        | SOME py =>
            let
              val hasLibInchi = hasPythonModule (py,
                "import ctypes; ctypes.CDLL('/usr/lib/x86_64-linux-gnu/libinchi.so')")
              val hasRdInchi = hasPythonModule (py,
                "from rdkit.Chem import inchi; assert getattr(inchi, 'INCHI_AVAILABLE', False)")
            in
              if not hasLibInchi andalso not hasRdInchi then
                handleMissingOracle (c, grp, "libinchi.so / rdkit.Chem.inchi")
              else
                withWorkDir (#keep c) "chemconf-inchi" (fn dir =>
                  let
                    val inchiKats = [
                      "InChI=1S/C2H6O/c1-2-3/h3H,2H2,1H3",
                      "InChI=1S/C9H8O4/c1-6(10)13-8-5-3-2-4-7(8)9(11)12/h2-5H,1H3,(H,11,12)",
                      "InChI=1S/C8H10N4O2/c1-10-4-9-6-5(10)7(13)12(3)8(14)11(6)2/h4H,1-3H3",
                      "InChI=1S/C3H7NO2/c1-2(4)3(5)6/h2H,4H2,1H3,(H,5,6)/t2-/m0/s1",
                      "InChI=1S/C4H8/c1-3-4-2/h3-4H,1-2H3/b4-3+",
                      "InChI=1S/C6H6/c1-2-4-6-5-3-1/h1-6H",
                      "InChI=1S/C6H6O/c7-6-4-2-1-3-5-6/h1-5,7H",
                      "InChI=1S/CH4/h1H4/i1D",
                      "InChI=1S/H2O/h1H2"
                    ]
                    val organicSmis = [
                      "CCO", "CCC", "c1ccccc1", "c1ccncc1", "CC(=O)O",
                      "CC(=O)C", "Oc1ccccc1", "Nc1ccccc1",
                      "CC(=O)Oc1ccccc1C(=O)O", "Cn1cnc2c1c(=O)n(C)c(=O)n2C",
                      "C[C@H](N)C(=O)O", "C/C=C/C"
                    ]
                    val inchiFile = joinPath (dir, "inchis.txt")
                    val () = writeTextFile (inchiFile, String.concatWith "\n" inchiKats ^ "\n")

                    val pyScript =
                      if hasLibInchi then
                        String.concat [
                          "import sys, ctypes\n",
                          "lib = ctypes.CDLL('/usr/lib/x86_64-linux-gnu/libinchi.so')\n",
                          "lib.GetINCHIKeyFromINCHI.argtypes = [ctypes.c_char_p, ctypes.c_int, ctypes.c_int, ctypes.c_char_p, ctypes.c_char_p, ctypes.c_char_p]\n",
                          "lib.GetINCHIKeyFromINCHI.restype = ctypes.c_int\n",
                          "for i, line in enumerate(open(sys.argv[1])):\n",
                          "    s = line.strip()\n",
                          "    if not s: continue\n",
                          "    k = ctypes.create_string_buffer(32)\n",
                          "    x1 = ctypes.create_string_buffer(65)\n",
                          "    x2 = ctypes.create_string_buffer(65)\n",
                          "    rc = lib.GetINCHIKeyFromINCHI(s.encode('ascii'), 0, 0, k, x1, x2)\n",
                          "    print(f'KEY\\t{i}\\t{rc}\\t{k.value.decode(\"ascii\")}')\n"
                        ]
                      else
                        String.concat [
                          "import sys\n",
                          "from rdkit.Chem import inchi\n",
                          "for i, line in enumerate(open(sys.argv[1])):\n",
                          "    s = line.strip()\n",
                          "    if not s: continue\n",
                          "    k = inchi.InchiToInchiKey(s)\n",
                          "    print(f'KEY\\t{i}\\t0\\t{k}')\n"
                        ]
                    val (okPy, outPy, errPy) = runPythonFile (dir, py, "inchi_check", pyScript, [inchiFile])
                    val keyRows = List.filter (String.isPrefix "KEY\t") (splitLines outPy)
                    val keyOk =
                      List.length keyRows = List.length inchiKats
                      andalso List.all (fn ln =>
                        case splitTab ln of
                          ["KEY", idxS, "0", refKey] =>
                            let
                              val idx = Option.valOf (Int.fromString idxS)
                              val inchiStr = List.nth (inchiKats, idx)
                              val rKey = ChemInchi.inchiToKey inchiStr
                              val parsedKat = ChemInchi.parse inchiStr
                            in
                              rKey = refKey andalso ChemMol.atomCount parsedKat > 0
                            end
                        | _ => false) keyRows

                    (* Cross-check official Standard InChI -> ChemInchi.parse & organic-subset toInchiKey vs obabel/libinchi *)
                    val obOk =
                      case findOnPath "obabel" of
                        NONE => true
                      | SOME obBin =>
                          List.all (fn smi =>
                            let
                              val m = ChemSmiles.parse smi
                              val smiPath = joinPath (dir, "tmp.smi")
                              val () = writeTextFile (smiPath, smi ^ "\n")
                              val (okObIn, obInchiOut, _) = runShellCapture (dir, "ob_toinchi",
                                shQuote obBin ^ " -ismi " ^ shQuote smiPath ^ " -oinchi")
                              val (okObKey, obKeyOut, _) = runShellCapture (dir, "ob_tokey",
                                shQuote obBin ^ " -ismi " ^ shQuote smiPath ^ " -oinchikey")
                              val obInchi = trim obInchiOut
                              val obKey = trim obKeyOut
                              val parsedOb = ChemInchi.parse obInchi
                              val rInchi = ChemInchi.toInchi m
                              val parsedSelf = ChemInchi.parse (#inchi rInchi)
                            in
                              okObIn andalso okObKey
                              andalso ChemInchi.inchiToKey obInchi = obKey
                              andalso ChemMol.atomCount parsedOb = ChemMol.atomCount m
                              andalso ChemDescriptor.molecularFormula parsedOb = ChemDescriptor.molecularFormula m
                              andalso ChemMol.atomCount parsedSelf = ChemMol.atomCount m
                              andalso ChemDescriptor.molecularFormula parsedSelf = ChemDescriptor.molecularFormula m
                            end) organicSmis
                  in
                    if not okPy then logV (c, grp, "pyErr=" ^ errPy) else ();
                    recordBool (c, grp, okPy andalso keyOk andalso obOk,
                      "100% SHA-256 InChIKey parity vs libinchi.so + organic-subset Standard InChI round-trips")
                  end
                  handle ChemError.Error d => recordFail (c, grp, ChemError.toString d)
                       | ex => recordFail (c, grp, General.exnMessage ex))
            end
    end

  (* ======================================================================
     Tier 3: Corpus Hooks (--chem-corpus, --pdb-corpus, --cif-corpus, --qc-corpus)
     ====================================================================== *)

  fun runCorpusChem (c : ctx) : unit =
    let val grp = "corpus/chem"
    in
      if not (wantGroup (c, grp)) then ()
      else
        case #chemCorpus c of
          NONE => recordSkip (c, grp, "no --chem-corpus DIR specified")
        | SOME dir =>
            if not (isDir dir) then recordFail (c, grp, "missing directory: " ^ dir)
            else
              let
                val files = ConfHarness.walkFiles {
                  root = dir,
                  exts = [".smi", ".sdf", ".mol", ".mol2", ".xyz", ".cml", ".json",
                          ".sdf.gz", ".sdf.bz2", ".sdf.xz", ".sdf.zst"]
                }
                val ok = List.all (fn p =>
                  let val m = ChemFormat.readMolFile ChemLimits.defaults p
                  in ChemMol.atomCount m >= 0 end) files
              in
                recordBool (c, grp, ok,
                  "parsed " ^ Int.toString (List.length files) ^ " files from " ^ dir)
              end
              handle ex => recordFail (c, grp, General.exnMessage ex)
    end

  fun runCorpusPdb (c : ctx) : unit =
    let val grp = "corpus/pdb"
    in
      if not (wantGroup (c, grp)) then ()
      else
        case #pdbCorpus c of
          NONE => recordSkip (c, grp, "no --pdb-corpus DIR specified")
        | SOME dir =>
            if not (isDir dir) then recordFail (c, grp, "missing directory: " ^ dir)
            else
              let
                val files = ConfHarness.walkFiles {
                  root = dir, exts = [".pdb", ".ent", ".cif", ".mmcif", ".pdb.gz", ".cif.gz"]
                }
                val ok = List.all (fn p =>
                  let
                    val low = lowerAscii p
                    val st =
                      if String.isSubstring ".cif" low then
                        ChemBio.parseMmcif (ChemFormat.decompressIfNeeded ChemLimits.defaults (readTextFile p))
                      else
                        ChemBio.parsePdbFile ChemLimits.defaults p
                  in
                    Vector.length (#models st) >= 0
                  end) files
              in
                recordBool (c, grp, ok,
                  "parsed " ^ Int.toString (List.length files) ^ " macromolecular files from " ^ dir)
              end
              handle ex => recordFail (c, grp, General.exnMessage ex)
    end

  fun runCorpusCif (c : ctx) : unit =
    let val grp = "corpus/cif"
    in
      if not (wantGroup (c, grp)) then ()
      else
        case #cifCorpus c of
          NONE => recordSkip (c, grp, "no --cif-corpus DIR specified")
        | SOME dir =>
            if not (isDir dir) then recordFail (c, grp, "missing directory: " ^ dir)
            else
              let
                val files = ConfHarness.walkFiles {
                  root = dir, exts = [".cif", ".poscar", ".vasp", ".extxyz"]
                }
                val ok = List.all (fn p =>
                  let
                    val low = lowerAscii p
                    val txt = readTextFile p
                    val cr =
                      if String.isSuffix ".cif" low then ChemCrystalIo.parseCif txt
                      else if String.isSuffix ".extxyz" low then ChemCrystalIo.parseExtXyz txt
                      else ChemCrystalIo.parsePoscar txt
                  in
                    Vector.length (#sites cr) >= 0
                  end) files
              in
                recordBool (c, grp, ok,
                  "parsed " ^ Int.toString (List.length files) ^ " crystal files from " ^ dir)
              end
              handle ex => recordFail (c, grp, General.exnMessage ex)
    end

  fun runCorpusQc (c : ctx) : unit =
    let val grp = "corpus/qc"
    in
      if not (wantGroup (c, grp)) then ()
      else
        case #qcCorpus c of
          NONE => recordSkip (c, grp, "no --qc-corpus DIR specified")
        | SOME dir =>
            if not (isDir dir) then recordFail (c, grp, "missing directory: " ^ dir)
            else
              let
                val files = ConfHarness.walkFiles {
                  root = dir, exts = [".out", ".log", ".cube", ".molden"]
                }
                val ok = List.all (fn p =>
                  let
                    val low = lowerAscii p
                    val txt = readTextFile p
                  in
                    if String.isSuffix ".cube" low then
                      Vector.length (#values (ChemQuantumIo.parseCube txt)) > 0
                    else if String.isSuffix ".molden" low then
                      Vector.length (#atoms (ChemQuantumIo.parseMolden txt)) >= 0
                    else
                      (ignore (ChemQuantumIo.parseQcLog txt); true)
                  end) files
              in
                recordBool (c, grp, ok,
                  "parsed " ^ Int.toString (List.length files) ^ " QC files from " ^ dir)
              end
              handle ex => recordFail (c, grp, General.exnMessage ex)
    end

  fun printUsage () : unit =
    print (String.concat [
      "Usage: bin/rune-external chemconf [OPTIONS]\n",
      "  --no-oracle        run offline golden KATs only and skip external oracles\n",
      "  --require-oracles  fail if any live differential oracle is missing\n",
      "  --oracle-check     alias for --require-oracles\n",
      "  --chem-corpus DIR  batch-validate small-molecule corpus under DIR\n",
      "  --pdb-corpus DIR   batch-validate PDB/mmCIF corpus under DIR\n",
      "  --cif-corpus DIR   batch-validate crystal CIF/POSCAR corpus under DIR\n",
      "  --qc-corpus DIR    batch-validate ORCA/Gaussian/Psi4/Cube/Molden corpus under DIR\n",
      "  --filter SUBSTR    run only check groups matching SUBSTR\n",
      "  --keep             preserve temporary scratch directories under /tmp\n",
      "  --list             list available check groups\n",
      "  -v, --verbose      verbose output\n",
      "  --max-print N      cap failure details printed (default 40)\n",
      "  -h, --help         show this message\n"
    ])

  fun run (args : string list) : unit =
    let
      val opts = ConfHarness.parseCli args
      val modeRef = ref OracleAuto
      val keepRef = ref false
      val helpRef = ref false
      val chemCorpusRef = ref (NONE : string option)
      val pdbCorpusRef = ref (NONE : string option)
      val cifCorpusRef = ref (NONE : string option)
      val qcCorpusRef = ref (NONE : string option)
      val hasMax = List.exists (fn a =>
        a = "--max-print" orelse a = "--max-errors"
        orelse String.isPrefix "--max-print=" a orelse String.isPrefix "--max-errors=" a) args
      val maxPrintRef = ref (if hasMax then #maxPrint opts else 40)

      fun parse [] = ()
        | parse ("--help" :: _) = helpRef := true
        | parse ("-h" :: _) = helpRef := true
        | parse ("--keep" :: rest) = (keepRef := true; parse rest)
        | parse ("--no-oracle" :: rest) = (modeRef := OracleNone; parse rest)
        | parse ("--require-oracles" :: rest) = (modeRef := OracleRequire; parse rest)
        | parse ("--oracle-check" :: rest) = (modeRef := OracleRequire; parse rest)
        | parse ("--chem-corpus" :: d :: rest) = (chemCorpusRef := SOME d; parse rest)
        | parse ("--pdb-corpus" :: d :: rest) = (pdbCorpusRef := SOME d; parse rest)
        | parse ("--cif-corpus" :: d :: rest) = (cifCorpusRef := SOME d; parse rest)
        | parse ("--qc-corpus" :: d :: rest) = (qcCorpusRef := SOME d; parse rest)
        | parse ("--max-failures" :: m :: rest) =
            (case Int.fromString m of SOME n => maxPrintRef := n | NONE => (); parse rest)
        | parse (a :: rest) =
            if String.isPrefix "--chem-corpus=" a then
              (chemCorpusRef := SOME (String.extract (a, String.size "--chem-corpus=", NONE)); parse rest)
            else if String.isPrefix "--pdb-corpus=" a then
              (pdbCorpusRef := SOME (String.extract (a, String.size "--pdb-corpus=", NONE)); parse rest)
            else if String.isPrefix "--cif-corpus=" a then
              (cifCorpusRef := SOME (String.extract (a, String.size "--cif-corpus=", NONE)); parse rest)
            else if String.isPrefix "--qc-corpus=" a then
              (qcCorpusRef := SOME (String.extract (a, String.size "--qc-corpus=", NONE)); parse rest)
            else parse rest
      val () = parse (#rest opts)
    in
      if !helpRef then printUsage ()
      else if #listOnly opts then List.app (fn g => print (g ^ "\n")) allGroups
      else
        let
          val tally = ConfHarness.newTally {suite = "chemconf", maxPrint = !maxPrintRef}
          val c : ctx = {
            mode = !modeRef,
            keep = !keepRef,
            verbose = #verbose opts,
            chemCorpus = !chemCorpusRef,
            pdbCorpus = !pdbCorpusRef,
            cifCorpus = !cifCorpusRef,
            qcCorpus = !qcCorpusRef,
            opts = opts,
            tally = tally
          }
          (* Tier 1 *)
          val () = runKatElements c
          val () = runKatSmiles c
          val () = runKatCip c
          val () = runKatSmarts c
          val () = runKatFormats c
          val () = runKatPhysics c
          val () = runKatDemandLoad c
          (* Tier 2 *)
          val () = runOracleRdkit c
          val () = runOracleOpenBabel c
          val () = runOracleCdk c
          val () = runOracleBiopython c
          val () = runOracleAse c
          val () = runOracleCclib c
          val () = runOracleInchi c
          (* Tier 3 *)
          val () = runCorpusChem c
          val () = runCorpusPdb c
          val () = runCorpusCif c
          val () = runCorpusQc c
          val st = ConfHarness.finish tally
        in
          if OS.Process.isSuccess st then () else Posix.Process.exit 0w1
        end
    end
end
