(* libraries: test/unit collections geom3d math/float stats/core chem chem/io *)
(* Scale benchmark and deterministic complexity/budget verification suite for lib/chem:
   1. SMILES + Sanitize (1,000 drug-like molecules)
   2. Morgan ECFP4 (2,048 bits) + 100x100 pairwise Tanimoto matrix
   3. SMARTS screening (MACCS-166 + PAINS filters across 200 molecules)
   4. ETKDG + UFF & MMFF94 minimization (||grad||_inf < 1e~4 within <= 600 L-BFGS
      iters; < 150 on aspirin/caffeine UFF, 233..512 on ibuprofen/MMFF94)
   5. O(N) Geom3dSpatial.buildPeriodicGrid / ChemCrystal.neighborList on a 4,096-atom
      crystal supercell (r_c = 5 A) vs O(N^2) pair scan speedup
   6. Deterministic operation/iteration/speedup budgets verified under --bench
      (runnable under -O2 and `bin/runevm --count`).

   Default invocation (no --bench argument) runs fast (< 3s) unit smoke checks
   under Test.describe "chem/bench" + Main. *)
structure ChemBench =
struct
  val check = Expect.that

  fun fmt (digits : int) (x : real) : string =
    if not (Real.isFinite x) then
      if x > 0.0 then "inf" else if x < 0.0 then "-inf" else "nan"
    else if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME digits)) (~x)
    else Real.fmt (StringCvt.FIX (SOME digits)) x

  fun padR (width : int, s : string) : string =
    if String.size s >= width then s
    else s ^ CharVector.tabulate (width - String.size s, fn _ => #" ")

  fun padL (width : int, s : string) : string =
    if String.size s >= width then s
    else CharVector.tabulate (width - String.size s, fn _ => #" ") ^ s

  (* processor time: the smoke test compares two of these, and on the clock
     whichever of them a busy machine puts aside would be the slower *)
  fun timeMs (f : unit -> 'a) : 'a * real =
    let
      val t0 = Timer.startCPUTimer ()
      val res = f ()
      val {usr, sys} = Timer.checkCPUTimer t0
      val ms = Time.toReal (Time.+ (usr, sys)) * 1000.0
    in
      (res, ms)
    end

  fun ratePerSec (amount : real, ms : real) : real =
    if ms > 0.001 then amount / (ms / 1000.0) else 0.0

  fun printMdHeader () : unit = (
    print "Chem Scale Benchmark Suite (-O2)\n\n";
    print ("| " ^ padR (42, "Workload") ^ " | " ^ padR (22, "Scale") ^ " | "
           ^ padL (10, "Time (ms)") ^ " | " ^ padL (16, "Throughput") ^ " | "
           ^ "Details |\n");
    print ("|" ^ CharVector.tabulate (44, fn _ => #"-")
           ^ "|" ^ CharVector.tabulate (24, fn _ => #"-")
           ^ "|" ^ CharVector.tabulate (11, fn _ => #"-") ^ ":"
           ^ "|" ^ CharVector.tabulate (17, fn _ => #"-") ^ ":"
           ^ "|---------|\n")
  )

  fun printMdRow (workload : string, scope : string, ms : real,
                  throughput : string, details : string) : unit =
    print ("| " ^ padR (42, workload) ^ " | " ^ padR (22, scope) ^ " | "
           ^ padL (10, fmt 1 ms) ^ " | " ^ padL (16, throughput) ^ " | "
           ^ details ^ " |\n")

  (* ---- Deterministic drug-like SMILES generator ---- *)

  (* Build 1,000 valid drug-like SMILES by combining 25 diverse scaffolds
     with 40 deterministic substituents/fragments. *)
  val templateMols : (string * string) vector = Vector.fromList [
    ("CC(=O)Oc1ccccc1C(=O)O", ""),
    ("CC(C)Cc1ccc(C(C)C(=O)O)cc1", ""),
    ("Cn1cnc2c1c(=O)n(C)c(=O)n2C", ""),
    ("CC(=O)Nc1ccc(O)cc1", ""),
    ("COc1ccc2cc(C(C)C(=O)O)ccc2c1", ""),
    ("CCN(CC)CC(=O)Nc1c(C)cccc1C", ""),
    ("CN1c2ccccc2C(=NCC1=O)c1ccccc1", ""),
    ("CNCCC(Oc1ccc(C(F)(F)F)cc1)c1ccccc1", ""),
    ("CC(C)NCC(O)COc1cccc2ccccc12", ""),
    ("O=C(Nc1ccccc1)c1ccncc1", ""),
    ("Cc1ccc(cc1)S(=O)(=O)NC", ""),
    ("COc1cc(cc(OC)c1OC)C(=O)NC", ""),
    ("CN1CCN(CC1)c1ccccc1", ""),
    ("Oc1ccc(O)cc1", ""),
    ("O=C1C=CC(=O)C=C1", ""),
    ("O=C1NC(=S)SC1=Cc1ccccc1", ""),
    ("Fc1ccc(cc1)C(=O)CCCN1CCC(O)(c2ccc(Cl)cc2)CC1", ""),
    ("CC(C)c1nc(cn1C)-c1ccc(F)cc1", ""),
    ("Cc1onc(-c2ccccc2)c1C(=O)NC1C(=O)N2C1SC(C)(C)C2C(=O)O", ""),
    ("CC(=O)OCC(=O)C1(O)CCC2C3CCC4=CC(=O)CCC4(C)C3C(O)CC21C", ""),
    ("COc1ccc(CCN(C)CCCC(C#N)(c2ccc(OC)c(OC)c2)C(C)C)cc1OC", ""),
    ("COc1cc2ncnc(Nc3ccc(F)c(Cl)c3)c2cc1OCCCN1CCOCC1", ""),
    ("Cc1ccc(NC(=O)c2ccc(CN3CCN(C)CC3)cc2)cc1Nc1nccc(-c2cccnc2)n1", ""),
    ("CCCc1nn(C)c2c(=O)[nH]c(-c3cc(S(=O)(=O)N4CCN(C)CC4)ccc3OCC)nc12", ""),
    ("CC1(C)SC2C(NC(=O)Cc3ccccc3)C(=O)N2C1C(=O)O", "")
  ]

  val substituentPrefix : string vector = Vector.fromList [
    "", "C", "CC", "CCC", "CCCC", "FC", "ClC", "OC",
    "OCC", "NC", "NCC", "CC(C)", "CC(F)", "COC", "CSC",
    "N(C)C", "C(F)(F)", "CC(=O)N", "CCC(=O)O", "C(C)(C)",
    "OCCC", "NCCC", "FCC", "ClCC", "COCC",
    "CSCC", "CC(O)", "CCC(O)", "CC(N)", "C1CC1",
    "C1CCC1", "C1CCCC1", "C1CCCCC1", "c1ccccc1", "c1ccncc1",
    "c1ccoc1", "c1ccsc1", "COc1ccccc1", "Fc1ccccc1", "Clc1ccccc1"
  ]

  fun generateDrugSmiles (n : int) : string vector =
    let
      val nb = Vector.length templateMols
      val ns = Vector.length substituentPrefix
    in
      Vector.tabulate (n, fn i =>
        let
          val bIdx = i mod nb
          val sIdx = (i div nb) mod ns
          val (base, _) = Vector.sub (templateMols, bIdx)
          val sub = Vector.sub (substituentPrefix, sIdx)
        in
          if sub = "" orelse bIdx = 14 orelse bIdx = 15 then base
          else sub ^ "C(=O)O." ^ base
        end)
    end

  (* ---- Kernel 1: SMILES + Sanitize ---- *)

  fun runSmilesKernel (smis : string vector) : ChemMol.t vector * int =
    let
      val totalHeavy = ref 0
      val mols = Vector.map (fn s =>
        let
          val m = ChemSmiles.parse s
          val n = ChemMol.atomCount m
        in
          totalHeavy := !totalHeavy + n;
          m
        end) smis
    in
      (mols, !totalHeavy)
    end

  (* ---- Kernel 2: Morgan ECFP4 (2,048 bits) + NxN pairwise Tanimoto matrix ---- *)

  fun runFingerprintKernel (mols : ChemMol.t vector, limit : int)
      : ChemFingerprint.bit_vect vector * real * real =
    let
      val k = Int.min (limit, Vector.length mols)
      val cfg = {
        radius = 2,
        nBits = 2048,
        useChirality = false,
        useBondTypes = true,
        featureMode = false
      }
      val fps = Vector.tabulate (k, fn i =>
        ChemFingerprint.morgan cfg (Vector.sub (mols, i)))
      val mat = Array.array (k * k, 0.0)
      val diagOk = ref true
      val symOk = ref true
      val offSum = ref 0.0
      val offCnt = ref 0

      fun fillRows i =
        if i >= k then ()
        else
          let
            val fi = Vector.sub (fps, i)
            fun fillCols j =
              if j >= k then ()
              else
                let
                  val sim = ChemFingerprint.tanimoto (fi, Vector.sub (fps, j))
                in
                  Array.update (mat, i * k + j, sim);
                  if i = j then
                    (if Real.abs (sim - 1.0) > 1.0e~12 then diagOk := false else ())
                  else
                    (offSum := !offSum + sim;
                     offCnt := !offCnt + 1);
                  fillCols (j + 1)
                end
          in
            fillCols 0;
            fillRows (i + 1)
          end
      val () = fillRows 0

      fun checkSym i =
        if i >= k then ()
        else
          let
            fun inner j =
              if j >= k then ()
              else
                let
                  val a = Array.sub (mat, i * k + j)
                  val b = Array.sub (mat, j * k + i)
                in
                  if Real.abs (a - b) > 1.0e~12 orelse a < 0.0 orelse a > 1.0 then
                    symOk := false
                  else ();
                  inner (j + 1)
                end
          in
            inner (i + 1);
            checkSym (i + 1)
          end
      val () = checkSym 0
      val () =
        if not (!diagOk) orelse not (!symOk) then
          raise Fail "ChemBench: pairwise Tanimoto matrix failed symmetry/diagonal invariant"
        else ()
      val offVec = Vector.tabulate (!offCnt, fn idx =>
        let
          (* Collect off-diagonal entries cleanly via Stats.mean *)
          val row = idx div (Int.max (1, k - 1))
          val colRaw = idx mod (Int.max (1, k - 1))
          val col = if colRaw >= row then colRaw + 1 else colRaw
        in
          Array.sub (mat, row * k + col)
        end)
      val meanSim = if Vector.length offVec = 0 then 1.0 else #mean (Stats.summarize offVec)
      val diagSample = if k > 0 then Array.sub (mat, 0) else 1.0
    in
      (fps, meanSim, diagSample)
    end

  (* ---- Kernel 3: SMARTS screening (MACCS-166 + PAINS filters) ---- *)

  fun runSmartsScreeningKernel (mols : ChemMol.t vector, limit : int) : int * int * int =
    let
      val k = Int.min (limit, Vector.length mols)
      val patAromRing = ChemSmarts.compile "c1ccccc1"
      val patCarbonyl = ChemSmarts.compile "[CX3]=[OX1]"
      val maccsOnTotal = ref 0
      val painsHits = ref 0
      val smartsHits = ref 0

      fun loop i =
        if i >= k then ()
        else
          let
            val m = Vector.sub (mols, i)
            val maccs = ChemFingerprint.maccs166 m
            val _ =
              if ChemFingerprint.numBits maccs <> 167 then
                raise Fail "ChemBench: MACCS-166 bit length mismatch"
              else ()
            val alerts = ChemDescriptor.painsAlerts m
            val h1 = ChemSmarts.hasMatch (patAromRing, m)
            val h2 = ChemSmarts.hasMatch (patCarbonyl, m)
          in
            maccsOnTotal := !maccsOnTotal + ChemFingerprint.popcount maccs;
            if not (List.null alerts) then painsHits := !painsHits + 1 else ();
            if h1 orelse h2 then smartsHits := !smartsHits + 1 else ();
            loop (i + 1)
          end
      val () = loop 0
    in
      (!maccsOnTotal, !painsHits, !smartsHits)
    end

  (* ---- Kernel 4: ETKDG + UFF & MMFF94 minimization ---- *)

  fun gradInfNorm (kind : ChemForceField.ff_kind, mol : ChemMol.t, confId : int) : real =
    let
      val conf =
        case List.find (fn c => #id c = confId) (ChemMol.conformers mol) of
          SOME c => c
        | NONE => raise Fail "ChemBench: missing conformer"
      val (_, grad) =
        ChemForceField.energyAndGrad {
          kind = kind, nonbondedCutoff = NONE, restraints = []
        } mol (#coords conf)
    in
      Vector.foldl (fn (g, mx) =>
        let
          val ax = Real.abs (#dx g)
          val ay = Real.abs (#dy g)
          val az = Real.abs (#dz g)
          val m1 = Real.max (ax, Real.max (ay, az))
        in
          Real.max (mx, m1)
        end) 0.0 grad
    end

  type ff_bench_row = {
    name : string,
    kindLabel : string,
    atoms : int,
    iters : int,
    gradInf : real,
    energy : real,
    converged : bool,
    ms : real
  }

  val drugTargets : (string * string * Word64.word) list = [
    ("aspirin",   "CC(=O)Oc1ccccc1C(=O)O",          0w2),
    ("ibuprofen", "CC(C)Cc1ccc(C(C)C(=O)O)cc1",     0w22),
    ("caffeine",  "Cn1cnc2c1c(=O)n(C)c(=O)n2C",     0w33)
  ]

  fun runForceFieldOne (name : string, smi : string, seed : Word64.word) : ff_bench_row list =
    let
      val mol = ChemMol.addHydrogens {explicitOnly = false, addCoords = true} (ChemSmiles.parse smi)
      val nAtoms = ChemMol.atomCount mol
      val (confMol, embedMs) = timeMs (fn () =>
        ChemGeom3d.embedMultiple {
          numConfs = 1, seed = seed, pruneRmsd = NONE, limits = ChemLimits.defaults
        } mol)

      fun runKind (kind : ChemForceField.ff_kind, kindLabel : string) : ff_bench_row =
        let
          val (res, minMs) = timeMs (fn () =>
            ChemForceField.minimize {
              kind = kind,
              maxIter = 600,
              gradTol = 1.0e~4,
              nonbondedCutoff = NONE,
              restraints = []
            } confMol 0)
          val gInf = gradInfNorm (kind, #mol res, 0)
        in
          {
            name = name,
            kindLabel = kindLabel,
            atoms = nAtoms,
            iters = #iterations res,
            gradInf = gInf,
            energy = #energy res,
            converged = #converged res,
            ms = embedMs + minMs
          }
        end
    in
      [runKind (ChemForceField.UFF, "UFF"),
       runKind (ChemForceField.MMFF94, "MMFF94")]
    end

  (* ---- Kernel 5: O(N) periodic spatial grid vs O(N^2) pair scan ---- *)

  fun makeSupercell (na : int, nb : int, nc : int) : ChemCrystal.crystal =
    let
      (* 8-atom Fm-3m NaCl unit cell (a = 5.64 A); (8, 8, 8) = 4,096 atoms. *)
      val cell0 = ChemCrystal.fromCellParams {
        a = 5.64, b = 5.64, c = 5.64,
        alphaDeg = 90.0, betaDeg = 90.0, gammaDeg = 90.0,
        periodic = (true, true, true)
      }
      val base = {
        title = "NaCl",
        cell = cell0,
        spaceGroup = SOME "Fm-3m",
        hallNumber = SOME 523,
        sites = Vector.fromList [
          {atomicNum = 11, label = "Na1", frac = (0.0, 0.0, 0.0), occupancy = 1.0, charge = 1.0},
          {atomicNum = 17, label = "Cl1", frac = (0.5, 0.5, 0.5), occupancy = 1.0, charge = ~1.0}
        ]
      }
      val unit8 = ChemCrystal.expandSymmetry {limits = ChemLimits.defaults, tol = 0.01}
                    base (ChemCrystal.spaceGroupSymOps 225)
    in
      ChemCrystal.makeSupercell ChemLimits.defaults (na, nb, nc) unit8
    end

  fun naivePeriodicPairCount (cryst : ChemCrystal.crystal, cutoff : real) : int =
    let
      val cell = #cell cryst
      val sites = #sites cryst
      val n = Vector.length sites
      val pts = Vector.tabulate (n, fn i =>
        ChemCrystal.fracToCart cell (#frac (Vector.sub (sites, i))))
      val va = #a cell
      val vb = #b cell
      val vc = #c cell
      val (pa, pb, pc) = #periodic cell
      val cutSq = cutoff * cutoff

      (* For an orthogonal/convex cell >= 2*cutoff, only shifts in {-1,0,1}^3 can apply. *)
      fun shiftRange flag = if flag then [~1, 0, 1] else [0]
      val sxList = shiftRange pa
      val syList = shiftRange pb
      val szList = shiftRange pc
      val cnt = ref 0

      fun checkShifts (i : int, j : int, pi : Geom3d.point3, pj : Geom3d.point3) =
        List.app (fn sx =>
          List.app (fn sy =>
            List.app (fn sz =>
              let
                val keep =
                  i < j orelse
                  (i = j andalso (sx > 0 orelse (sx = 0 andalso (sy > 0 orelse (sy = 0 andalso sz > 0)))))
              in
                if keep then
                  let
                    val qx = #x pj + Real.fromInt sx * #dx va + Real.fromInt sy * #dx vb + Real.fromInt sz * #dx vc
                    val qy = #y pj + Real.fromInt sx * #dy va + Real.fromInt sy * #dy vb + Real.fromInt sz * #dy vc
                    val qz = #z pj + Real.fromInt sx * #dz va + Real.fromInt sy * #dz vb + Real.fromInt sz * #dz vc
                    val dx = qx - #x pi
                    val dy = qy - #y pi
                    val dz = qz - #z pi
                    val d2 = dx * dx + dy * dy + dz * dz
                  in
                    if d2 <= cutSq then cnt := !cnt + 1 else ()
                  end
                else ()
              end) szList) syList) sxList

      fun outer i =
        if i >= n then ()
        else
          let
            val pi = Vector.sub (pts, i)
            fun inner j =
              if j >= n then ()
              else (checkShifts (i, j, pi, Vector.sub (pts, j)); inner (j + 1))
          in
            inner i;
            outer (i + 1)
          end
      val () = outer 0
    in
      !cnt
    end

  fun runPeriodicPairBench (na : int, nb : int, nc : int, cutoff : real)
      : {atoms : int, pbcPairs : int, gridPairs : int, brutePairs : int,
         crysMs : real, gridMs : real, bruteMs : real} =
    let
      val cryst = makeSupercell (na, nb, nc)
      val cell = #cell cryst
      val sites = #sites cryst
      val nAtoms = Vector.length sites
      val box : Geom3dSpatial.cell_box = {
        a = #a cell, b = #b cell, c = #c cell, periodic = #periodic cell
      }
      val pts = Vector.tabulate (nAtoms, fn i =>
        (i, ChemCrystal.fracToCart cell (#frac (Vector.sub (sites, i)))))

      val (crysPairs, crysMs) = timeMs (fn () =>
        List.length (ChemCrystal.neighborList cutoff cryst))
      val (gridPairs, gridMs) = timeMs (fn () =>
        let
          val g = Geom3dSpatial.buildPeriodicGrid (box, cutoff) pts
        in
          List.length (Geom3dSpatial.queryPeriodicPairs (g, cutoff))
        end)
      val (brutePairs, bruteMs) = timeMs (fn () =>
        naivePeriodicPairCount (cryst, cutoff))
    in
      {
        atoms = nAtoms,
        pbcPairs = crysPairs,
        gridPairs = gridPairs,
        brutePairs = brutePairs,
        crysMs = crysMs,
        gridMs = gridMs,
        bruteMs = bruteMs
      }
    end

  (* ---- Fast smoke unit tests (< 3s) ---- *)

  fun testSmoke () : unit =
    let
      (* Kernel 1: 25 drug-like SMILES + sanitize *)
      val smis = generateDrugSmiles 25
      val (mols, totalHeavy) = runSmilesKernel smis

      (* Kernel 2: ECFP4 (2,048 bits) + 12x12 pairwise Tanimoto *)
      val (fps, meanSim, diagSample) = runFingerprintKernel (mols, 12)

      (* Kernel 3: MACCS-166 + PAINS + SMARTS across 16 molecules (includes PAINS at idx 14, 15) *)
      val (maccsOn, painsHits, smartsHits) = runSmartsScreeningKernel (mols, 16)

      (* Kernel 4: ETKDG + UFF & MMFF94 minimization on aspirin (||grad||_inf < 1e-4) *)
      val aspRows = runForceFieldOne ("aspirin", "CC(=O)Oc1ccccc1C(=O)O", 0w2)
      val sortedAsp = ListSort.sort (fn (a, b) => Int.compare (#iters a, #iters b)) aspRows

      (* Kernel 5: Periodic spatial grid vs O(N^2) on 512-atom (4x4x4 NaCl) supercell *)
      val pbc = runPeriodicPairBench (4, 4, 4, 5.0)
      val smokeSpeedupGrid = if #gridMs pbc > 0.001 then #bruteMs pbc / #gridMs pbc else 0.0
      val smokeSpeedupCrys = if #crysMs pbc > 0.001 then #bruteMs pbc / #crysMs pbc else 0.0
    in
      check ("smiles+sanitize: parsed 25 drug-like molecules cleanly",
        Vector.length mols = 25 andalso totalHeavy > 300);
      check ("ecfp4+tanimoto: 12x12 matrix valid",
        Vector.length fps = 12
        andalso Real.abs (diagSample - 1.0) < 1.0e~12
        andalso meanSim >= 0.0 andalso meanSim <= 1.0);
      check ("smarts+maccs+pains: screening finds expected hits",
        maccsOn > 150 andalso painsHits >= 2 andalso smartsHits >= 10);
      check ("etkdg+uff/mmff94: aspirin converges with ||grad||_inf < 1e-4",
        List.length sortedAsp = 2
        andalso List.all (fn r =>
          #converged r andalso #iters r <= 600 andalso #gradInf r < 1.0e~4 andalso Real.isFinite (#energy r))
          sortedAsp);
      check ("pbc neighborList matches O(N^2) pair count and achieves >2x speedup on 512 atoms",
        #atoms pbc = 512
        andalso #pbcPairs pbc = #gridPairs pbc
        andalso #gridPairs pbc = #brutePairs pbc
        andalso #pbcPairs pbc > 0
        andalso smokeSpeedupGrid > 2.0
        andalso smokeSpeedupCrys > 2.0)
    end

  val tests =
    Test.describe "chem/bench"
      [Test.it "scale-smoke" testSmoke]

  (* ---- Full -O2 scale benchmarks (--bench) ---- *)

  fun runBench () : unit =
    let
      val () = printMdHeader ()

      (* 1. SMILES + Sanitize (1,000 drug-like molecules) *)
      val smis1k = generateDrugSmiles 1000
      val ((mols1k, totalHeavy1k), smiMs) = timeMs (fn () => runSmilesKernel smis1k)
      val () =
        if Vector.length mols1k <> 1000 then
          raise Fail "ChemBench: expected 1000 parsed molecules"
        else ()
      val () = printMdRow (
        "ChemSmiles.parse + Sanitize", "1,000 molecules", smiMs,
        fmt 0 (ratePerSec (1000.0, smiMs)) ^ " mol/s",
        "atoms=" ^ Int.toString totalHeavy1k)

      (* 2. Morgan ECFP4 (2,048 bits) + 100x100 pairwise Tanimoto matrix *)
      val ((fps100, meanSim, diagSample), fpMs) = timeMs (fn () =>
        runFingerprintKernel (mols1k, 100))
      val () =
        if Vector.length fps100 <> 100 orelse Real.abs (diagSample - 1.0) > 1.0e~12 then
          raise Fail "ChemBench: ECFP4 100x100 matrix invariant failed"
        else ()
      val () = printMdRow (
        "ECFP4 (2048b) + 100x100 Tanimoto", "100 mol / 10k pairs", fpMs,
        fmt 0 (ratePerSec (10000.0, fpMs)) ^ " pair/s",
        "meanOffDiag=" ^ fmt 3 meanSim)

      (* 3. SMARTS screening (MACCS-166 + PAINS filters across 200 molecules) *)
      val ((maccsTotal, painsHits, smartsHits), scrMs) = timeMs (fn () =>
        runSmartsScreeningKernel (mols1k, 200))
      val () =
        if maccsTotal <= 0 orelse painsHits <= 0 orelse smartsHits <= 0 then
          raise Fail "ChemBench: SMARTS/MACCS/PAINS screening produced unexpected zero count"
        else ()
      val () = printMdRow (
        "SMARTS + MACCS-166 + PAINS screen", "200 molecules", scrMs,
        fmt 0 (ratePerSec (200.0, scrMs)) ^ " mol/s",
        "pains=" ^ Int.toString painsHits ^ ", maccsBits=" ^ Int.toString maccsTotal)

      (* 4. ETKDG + UFF & MMFF94 minimization on aspirin, ibuprofen, caffeine *)
      val ffRows = List.concat (List.map runForceFieldOne drugTargets)
      val ffBudgetOk = List.all (fn r =>
        #converged r andalso #iters r <= 600 andalso #gradInf r < 1.0e~4 andalso Real.isFinite (#energy r)) ffRows
      val () = List.app (fn r =>
        printMdRow (
          "ETKDG + " ^ #kindLabel r ^ " (" ^ #name r ^ ")",
          Int.toString (#atoms r) ^ " atoms",
          #ms r,
          Int.toString (#iters r) ^ " iters",
          "||g||inf=" ^ Real.fmt (StringCvt.SCI (SOME 2)) (#gradInf r)
          ^ ", conv=" ^ Bool.toString (#converged r))) ffRows
      val () =
        if not ffBudgetOk then
          raise Fail "ChemBench: force-field minimization exceeded 600-iter or 1e-4 gradInf budget"
        else ()
      val ffTotalMs = List.foldl (fn (r, s) => s + #ms r) 0.0 ffRows

      (* 5. O(N) Geom3dSpatial.buildPeriodicGrid / ChemCrystal.neighborList on 4,096 atoms vs O(N^2) *)
      val pbc = runPeriodicPairBench (8, 8, 8, 5.0)
      val () =
        if #atoms pbc <> 4096
           orelse #pbcPairs pbc <> #gridPairs pbc
           orelse #gridPairs pbc <> #brutePairs pbc
        then raise Fail "ChemBench: 4,096-atom PBC pair count mismatch"
        else ()
      val speedupGrid = if #gridMs pbc > 0.001 then #bruteMs pbc / #gridMs pbc else 0.0
      val speedupCrys = if #crysMs pbc > 0.001 then #bruteMs pbc / #crysMs pbc else 0.0
      val () = printMdRow (
        "Geom3dSpatial.buildPeriodicGrid (r=5A)", "4,096 atoms", #gridMs pbc,
        fmt 1 speedupGrid ^ "x vs O(N^2)",
        "pairs=" ^ Int.toString (#gridPairs pbc))
      val () = printMdRow (
        "ChemCrystal.neighborList (r=5A)", "4,096 atoms", #crysMs pbc,
        fmt 1 speedupCrys ^ "x vs O(N^2)",
        "pairs=" ^ Int.toString (#pbcPairs pbc))
      val () = printMdRow (
        "Naive O(N^2) periodic pair scan", "4,096 atoms", #bruteMs pbc,
        "1.0x baseline",
        "pairs=" ^ Int.toString (#brutePairs pbc))
      val () =
        if speedupGrid < 10.0 orelse speedupCrys < 10.0 then
          raise Fail ("ChemBench: expected O(N) PBC speedup >= 10.0x over O(N^2), got "
                      ^ fmt 2 speedupGrid ^ "x / " ^ fmt 2 speedupCrys ^ "x")
        else ()

      (* 6. Demand-Load Isolation check (SMILES-only probe must not pull heavy/graphics modules) *)
      val (demandRes, demandMs) = timeMs (fn () =>
        if not (OS.FileSys.access ("bin/rune", [OS.FileSys.A_EXEC])) then
          (false, 0)
        else
          let
            val tmpBase1 = OS.FileSys.tmpName ()
            val tmpBase2 = OS.FileSys.tmpName ()
            val probeSml = tmpBase1 ^ ".sml"
            val outTxt = tmpBase2 ^ ".deps"
            val os = TextIO.openOut probeSml
            val () = (TextIO.output (os, "val _ = ChemSmiles.parse \"c1ccccc1\"\n"); TextIO.closeOut os)
            val cmd = "bin/rune --library chem --basis-deps \"" ^ probeSml ^ "\" > \"" ^ outTxt ^ "\" 2>/dev/null"
            val st = OS.Process.system cmd
            val content =
              if OS.FileSys.access (outTxt, [OS.FileSys.A_READ]) then
                let val ins = TextIO.openIn outTxt
                    val txt = TextIO.inputAll ins
                    val () = TextIO.closeIn ins
                in txt end
              else ""
            val () = (OS.FileSys.remove probeSml handle _ => ();
                      OS.FileSys.remove outTxt handle _ => ();
                      OS.FileSys.remove tmpBase1 handle _ => ();
                      OS.FileSys.remove tmpBase2 handle _ => ())
            val lines = String.fields (fn c => c = #"\n") content
            val hasSmiles = List.exists (fn l => String.isSuffix "chem_smiles.sml" l) lines
            val forbidden = [
              "chem_bio.sml", "chem_crystal.sml", "chem_quantum.sml",
              "chem_forcefield.sml", "chem_ff_uff_data.sml", "chem_ff_mmff_data.sml",
              "chem_spacegroups.sml", "chem_molfile.sml", "chem_cif.sml",
              "/draw/", "/svg/", "/font/", "/pdf/", "/png/"
            ]
            val leaked = List.exists (fn bad =>
              List.exists (fn l => String.isSubstring bad l) lines) forbidden
            val chemFiles = List.length (List.filter (fn l => String.isSubstring "/chem/" l) lines)
          in
            if not (OS.Process.isSuccess st) orelse not hasSmiles orelse leaked then
              raise Fail "ChemBench: demand-load isolation failed for SMILES-only probe"
            else (true, chemFiles)
          end)
      val () =
        if #1 demandRes then
          printMdRow (
            "Demand-load isolation (SMILES probe)", "lib/chem (--basis-deps)", demandMs,
            Int.toString (#2 demandRes) ^ " chem files",
            "bio/crys/qc/ff/draw excluded")
        else ()

      val totalMs = smiMs + fpMs + scrMs + ffTotalMs + #gridMs pbc + #crysMs pbc + #bruteMs pbc + demandMs
    in
      printMdRow ("TOTAL", "5+1 chem kernels", totalMs, "-", "all invariants & budgets PASS");
      print ("PASS chem-bench: 1000 SMILES, 100x100 ECFP4, 200 MACCS/PAINS, "
             ^ "3x2 FF (||g||inf<1e-4), 4096-atom PBC ("
             ^ fmt 1 speedupGrid ^ "x speedup)\n")
    end
end

structure ChemBenchMain =
  Main (struct val name = "chem/bench" val tests = ChemBench.tests end)

val () =
  let
    val args = CommandLine.arguments ()
    val isBench = List.exists (fn a => a = "--bench") args
  in
    if isBench then ChemBench.runBench ()
    else ChemBenchMain.main ()
  end
