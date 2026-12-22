(* Standalone Rune-only example: SMILES/CXSMILES/SELFIES/InChI parsing,
   SMARTS & MCS screening, SDF streaming, Morgan/MACCS fingerprints, Butina
   clustering, MaxMin picking, and physicochemical/isotopic descriptors. *)
structure SmilesSmartsAndFingerprintsExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("smiles_smarts_and_fingerprints: " ^ msg)

  fun fmt2 (x : real) : string =
    if not (Real.isFinite x) then "nan"
    else if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME 2)) (~x)
    else Real.fmt (StringCvt.FIX (SOME 2)) x

  fun run () : unit =
    let
      val inputs = [
        ("aspirin",    "CC(=O)Oc1ccccc1C(=O)O"),
        ("salicylic",  "O=C(O)c1ccccc1O"),
        ("ibuprofen",  "CC(C)Cc1ccc(C(C)C(=O)O)cc1"),
        ("caffeine",   "Cn1cnc2c1c(=O)n(C)c(=O)n2C"),
        ("acetamin",   "CC(=O)Nc1ccc(O)cc1"),
        ("benzoquin",  "O=C1C=CC(=O)C=C1")
      ]
      val mols = List.map (fn (nm, sm) =>
        let val m = ChemSmiles.parse sm
        in (nm, ChemMol.withTitle (m, nm)) end) inputs

      (* Canonical SMILES, SELFIES round-trip, CXSMILES, and InChIKey *)
      val asp = #2 (hd mols)
      val aspCanon = ChemSmiles.toCanonicalSmiles asp
      val aspReordered = ChemSmiles.toCanonicalSmiles (ChemSmiles.parse "O=C(O)c1ccccc1OC(=O)C")
      val () = need (aspCanon = aspReordered, "canonical SMILES mismatch on aspirin")
      val aspSelfies = ChemSmiles.toSelfies asp
      val aspFromSelfies = ChemSmiles.fromSelfies aspSelfies
      val () = need (ChemSmarts.isIsomorphic {includeStereo = false} (asp, aspFromSelfies),
                     "SELFIES round-trip mismatch")
      val cxMol = ChemSmiles.parseCxSmiles "C[C@H](N)C(=O)O |&1:1|"
      val () = need (List.length (ChemMol.stereoGroups cxMol) = 1, "CXSMILES stereo group missing")
      val {inchi = aspInchi, inchiKey = aspKey, warnings = _} = ChemInchi.toInchi asp
      val () = need (String.size aspKey = 27 andalso ChemInchi.inchiToKey aspInchi = aspKey,
                     "InChIKey verification failed")

      (* SMARTS screening (including recursive SMARTS), PAINS, and MCS *)
      val coohPat = ChemSmarts.compile "[CX3](=O)[OX2H1]"
      val arylOhPat = ChemSmarts.compile "[$([OH]c1ccccc1)]"
      val coohHits = List.filter (fn (_, m) => ChemSmarts.hasMatch (coohPat, m)) mols
      val () = need (List.length coohHits = 3, "expected 3 carboxylic acids")
      val () = need (ChemSmarts.hasMatch (arylOhPat, #2 (List.nth (mols, 1))),
                     "recursive SMARTS phenol match failed")
      val bqPains = ChemDescriptor.painsAlerts (#2 (List.nth (mols, 5)))
      val () = need (not (List.null bqPains), "expected PAINS alert on benzoquinone")
      val mcs = ChemSmarts.findMcs {
        atomCompare = ChemSmarts.McsAtomElements,
        bondCompare = ChemSmarts.McsBondOrderExact,
        ringMatchesRingOnly = true,
        completeRingsOnly = true,
        limits = ChemLimits.defaults
      } [asp, #2 (List.nth (mols, 1))]
      val () = need (#numAtoms mcs >= 7 andalso not (#canceled mcs), "unexpected MCS result")

      (* SDF serialize + O(1) SdfStream round-trip *)
      val sdfText = ChemMolFile.toSdf (List.map (fn (_, m) => ChemPerceive.kekulize {clearAromaticFlags = true} m) mols)
      val strm = ChemMolFile.SdfStream.openSource ChemLimits.defaults
                   (ByteSource.fromBytes (Byte.stringToBytes sdfText))
      fun drain (acc, st) =
        case ChemMolFile.SdfStream.next st of
          NONE => List.rev acc
        | SOME m => drain (m :: acc, st)
      val streamed = drain ([], strm)
                     handle ex => (ChemMolFile.SdfStream.close strm; raise ex)
      val () = ChemMolFile.SdfStream.close strm
      val () = need (List.length streamed = List.length mols, "SdfStream record count mismatch")

      (* Fingerprints (Morgan ECFP4 + MACCS 166 + RDKit path), clustering, MaxMin *)
      val morganCfg = {
        radius = 2, nBits = 2048,
        useChirality = false, useBondTypes = true, featureMode = false
      }
      val fps = Vector.fromList (List.map (fn (_, m) => ChemFingerprint.morgan morganCfg m) mols)
      val {fp = aspFp, bitInfo = aspBits} = ChemFingerprint.morganWithBitInfo morganCfg asp
      val aspMaccs = ChemFingerprint.maccs166 asp
      val () = need (ChemFingerprint.numBits aspMaccs = 167 andalso not (List.null aspBits),
                     "Morgan/MACCS fingerprint check failed")
      val simAspSal = ChemFingerprint.tanimoto (Vector.sub (fps, 0), Vector.sub (fps, 1))
      val simAspCaf = ChemFingerprint.tanimoto (Vector.sub (fps, 0), Vector.sub (fps, 3))
      val () = need (simAspSal > simAspCaf, "expected aspirin closer to salicylic acid than caffeine")
      val clusters = ChemFingerprint.butinaCluster {cutoff = 0.75} fps
      val picked = ChemFingerprint.maxMinPick {count = 3, seed = 0w42} fps
      val () = need (not (List.null clusters) andalso List.length picked = 3,
                     "clustering or MaxMin pick failed")

      (* Descriptors & isotopic envelope *)
      val {logP, mr} = ChemDescriptor.crippenLogPAndMR asp
      val tpsaVal = ChemDescriptor.tpsa {includeSandP = false} asp
      val qedVal = ChemDescriptor.qed asp
      val env = ChemElement.isotopicEnvelope {threshold = 0.005, resolution = 0.01} [(6, 9), (1, 8), (8, 4)]
      val () = need (ChemDescriptor.lipinskiViolations asp = 0
                     andalso ChemDescriptor.veberPass asp
                     andalso qedVal > 0.4
                     andalso not (List.null env),
                     "descriptor or isotopic envelope check failed")
    in
      print "Chem Example 1: SMILES, SMARTS, Fingerprints & Descriptors\n";
      print ("  aspirin: formula=" ^ ChemDescriptor.molecularFormula asp
             ^ " exactMass=" ^ fmt2 (ChemDescriptor.exactMass asp)
             ^ " inchiKey=" ^ aspKey ^ "\n");
      print ("  aspirin descriptors: LogP=" ^ fmt2 logP
             ^ " MR=" ^ fmt2 mr
             ^ " TPSA=" ^ fmt2 tpsaVal
             ^ " QED=" ^ fmt2 qedVal
             ^ " isoPeaks=" ^ Int.toString (List.length env) ^ "\n");
      print ("  screen: coohHits=" ^ Int.toString (List.length coohHits)
             ^ " mcsAtoms(asp,sal)=" ^ Int.toString (#numAtoms mcs)
             ^ " sdfStreamed=" ^ Int.toString (List.length streamed) ^ "\n");
      print ("  fps: sim(asp,sal)=" ^ fmt2 simAspSal
             ^ " sim(asp,caf)=" ^ fmt2 simAspCaf
             ^ " butinaClusters=" ^ Int.toString (List.length clusters)
             ^ " maxMinPicked=" ^ Int.toString (List.length picked) ^ "\n")
    end
end

val () = SmilesSmartsAndFingerprintsExample.run ()
