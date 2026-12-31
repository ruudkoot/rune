(* libraries: test/unit test/property collections random logic/sat *)
(* QuickCheck property tests for `lib/logic/sat`:
   1. `SatCore.solve` (with inprocessing + RUP/DRAT/LRAT logging) matches exact
      brute-force truth-table oracle, and every proof verifies via `SatProof`.
   2. `SatCore.simplify` preserves exact satisfiability against brute-force oracle.
   3. `SatCore.solveWithAssumptions` matches brute-force oracle and extracts
      valid UNSAT cores.
   4. `SatCore.formatDimacs` / `parseDimacs` exact round-trip.
   5. `SatPb.normalize` preserves exact Boolean semantics and canonical invariants.
   6. `SatPb.solve` matches exact brute-force PB optimum on random weighted instances.
   7. `SatMax.solve` (`Oll`, `FuMalik`, `LinearDown`) matches exact brute-force
      minimum falsified weight on random Weighted Partial MaxSAT instances. *)
structure SatProps =
struct
  val ii = IntInf.fromInt
  val z0 = ii 0

  fun runProp (name : string, cases : int, prop : Prop.prop) : unit =
    let
      val cfg : Check.config = {
        seed = #seed Check.default,
        tests = cases,
        maxSize = 20,
        maxDiscards = cases * 5,
        maxShrinks = 50,
        exhaustiveBelow = 0,
        smallScope = 20
      }
      val res = Check.check cfg name prop
    in
      if Check.passed res then ()
      else Expect.fail (Check.report name res)
    end

  (* Enumerate all 2^n models for n <= 6. *)
  fun allModels (n : int) : SatCore.model list =
    let
      fun go 0 = [[]]
        | go k =
            let
              val tail = go (k - 1)
            in
              List.map (fn m => (k, false) :: m) tail
              @ List.map (fn m => (k, true) :: m) tail
            end
    in
      List.map List.rev (go n)
    end

  fun bruteSatCnf (cnf : SatCore.cnf) : bool =
    List.exists (fn m => SatCore.verifyModel (cnf, m)) (allModels (#numVars cnf))

  fun genLit (nv : int) : SatCore.lit Gen.gen =
    Gen.map2 (fn (v, s) => if s then v else ~v) (Gen.intRange (1, nv), Gen.bool)

  fun genCnf (nv : int, minCl : int, maxCl : int) : SatCore.cnf Gen.gen =
    let
      val genCl =
        Gen.map Vector.fromList (Gen.listOf (Gen.intRange (1, 3)) (genLit nv))
    in
      Gen.map (fn cls => {numVars = nv, clauses = Vector.fromList cls})
        (Gen.listOf (Gen.intRange (minCl, maxCl)) genCl)
    end

  (* ---- Property 1: SatCore CDCL + Inprocessing + RUP/DRAT/LRAT vs Brute-Force Oracle ---- *)

  fun lawCdclOracleAndProofs () =
    runProp ("cdcl-oracle-and-rup-drat-lrat", 35,
      Prop.forAllGen (genCnf (5, 4, 24), fn _ => "cnf-5v") (fn cnf =>
        let
          val expSat = bruteSatCnf cnf
          fun checkMode (inproc, pm) =
            let
              val opts : SatCore.options = {
                restarts = SatCore.GlucoseLbd {window = 10, ratio = 0.8},
                inprocessing = inproc,
                phaseSaving = true,
                proofMode = pm,
                limits = SatCore.strictLimits
              }
            in
              case SatCore.solve opts cnf of
                SatCore.Sat {model, ...} =>
                  expSat andalso SatCore.verifyModel (cnf, model)
              | SatCore.Unsat {proof, core, ...} =>
                  (not expSat) andalso List.null core andalso
                  (case (pm, proof) of
                     (SatCore.LogRup, SatCore.ProofRup pf) =>
                       (case SatProof.checkRup (cnf, pf) of SatProof.Valid _ => true | _ => false)
                   | (SatCore.LogDrat, SatCore.ProofDrat steps) =>
                       (case SatProof.checkDrat (cnf, steps) of SatProof.Valid _ => true | _ => false)
                   | (SatCore.LogLrat, SatCore.ProofLrat steps) =>
                       (case SatProof.checkLrat (cnf, steps) of SatProof.Valid _ => true | _ => false)
                   | (SatCore.LogNone, SatCore.NoProof) => true
                   | _ => false)
              | SatCore.Unknown _ => false
            end
        in
          Prop.holds (
            checkMode (false, SatCore.LogLrat)
            andalso checkMode (true, SatCore.LogRup)
            andalso checkMode (true, SatCore.LogDrat)
            andalso checkMode (true, SatCore.LogLrat))
        end))

  (* ---- Property 2: SatCore.simplify Preserves Satisfiability ---- *)

  fun lawSimplifyEquisat () =
    runProp ("simplify-equisat", 35,
      Prop.forAllGen (genCnf (5, 2, 22), fn _ => "cnf-simp") (fn cnf =>
        let
          val expSat = bruteSatCnf cnf
          val simp = SatCore.simplify SatCore.defaultOptions cnf
          val gotSat = bruteSatCnf simp
        in
          Prop.holds (expSat = gotSat)
        end))

  (* ---- Property 3: Assumptions & UNSAT Core Soundness ---- *)

  fun lawAssumptionsAndCore () =
    let
      val genCase =
        Gen.pair (genCnf (5, 4, 16), Gen.listOf (Gen.intRange (1, 4)) (genLit 5))
    in
      runProp ("assumptions-and-unsat-core", 35,
        Prop.forAllGen (genCase, fn _ => "assump-case") (fn (cnf, assumps) =>
          let
            val st = SatCore.fromCnf SatCore.defaultOptions cnf
            val augCnf : SatCore.cnf = {
              numVars = #numVars cnf,
              clauses = Vector.concat [
                #clauses cnf,
                Vector.fromList (List.map (fn l => Vector.fromList [l]) assumps)
              ]
            }
            val expSat = bruteSatCnf augCnf
          in
            case SatCore.solveWithAssumptions (assumps, st) of
              SatCore.Sat {model, ...} =>
                Prop.holds (expSat andalso SatCore.verifyModel (augCnf, model))
            | SatCore.Unsat {core, ...} =>
                let
                  val isSub = List.all (fn l => List.exists (fn a => a = l) assumps) core
                  val coreCnf : SatCore.cnf = {
                    numVars = #numVars cnf,
                    clauses = Vector.concat [
                      #clauses cnf,
                      Vector.fromList (List.map (fn l => Vector.fromList [l]) core)
                    ]
                  }
                in
                  Prop.holds ((not expSat) andalso isSub andalso not (bruteSatCnf coreCnf))
                end
            | SatCore.Unknown _ => Prop.holds false
          end))
    end

  (* ---- Property 4: DIMACS Round-Trip ---- *)

  fun lawDimacsRoundtrip () =
    runProp ("dimacs-roundtrip", 30,
      Prop.forAllGen (genCnf (5, 0, 12), fn _ => "dimacs-cnf") (fn cnf =>
        let
          val txt = SatCore.formatDimacs cnf
          val parsed = SatCore.parseDimacs SatCore.strictLimits txt
          val same =
            #numVars parsed = #numVars cnf
            andalso Vector.length (#clauses parsed) = Vector.length (#clauses cnf)
            andalso SatCore.formatDimacs parsed = txt
        in
          Prop.holds same
        end))

  (* ---- Property 5: SatPb.normalize Exact Equivalence & Canonical Invariants ---- *)

  fun lawPbNormalizeExact () =
    let
      val genTerm = Gen.pair (Gen.map ii (Gen.intRange (~6, 6)), genLit 4)
      val genRel = Gen.elements (Vector.fromList [SatPb.Ge, SatPb.Le, SatPb.Eq])
      val genPb =
        Gen.map (fn ((ts, r), rhs) => {terms = ts, rel = r, rhs = ii rhs})
          (Gen.pair (Gen.pair (Gen.listOf (Gen.intRange (0, 5)) genTerm, genRel), Gen.intRange (~8, 8)))
      val models4 = allModels 4

      fun checkCanonical ({terms, rhs} : SatPb.norm_pb) : bool =
        let
          val ts = Vector.foldr op:: [] terms
          val allPos = List.all (fn (c, _) => IntInf.> (c, z0)) ts
          val saturated =
            if IntInf.<= (rhs, z0) then List.null ts
            else List.all (fn (c, _) => IntInf.<= (c, rhs)) ts
          fun sorted [] = true
            | sorted [_] = true
            | sorted ((c1, l1) :: (rest as (c2, l2) :: _)) =
                (case IntInf.compare (c1, c2) of
                   LESS => true
                 | EQUAL => l1 < l2
                 | GREATER => false)
                andalso sorted rest
        in
          allPos andalso saturated andalso sorted ts
        end
    in
      runProp ("pb-normalize-exact-and-canonical", 40,
        Prop.forAllGen (genPb, fn _ => "pb-con") (fn pb =>
          let
            val norms = SatPb.normalize pb
            val canonOk = List.all checkCanonical norms
            val origProb : SatPb.pb_problem = {numVars = 4, objective = [], constraints = [pb]}
            val normProb : SatPb.pb_problem = {
              numVars = 4,
              objective = [],
              constraints =
                List.map (fn {terms, rhs} => {
                  terms = Vector.foldr op:: [] terms,
                  rel = SatPb.Ge,
                  rhs = rhs
                }) norms
            }
            val eqAll =
              List.all (fn m => SatPb.verifyPb (origProb, m) = SatPb.verifyPb (normProb, m)) models4
          in
            Prop.holds (canonOk andalso eqAll)
          end))
    end

  (* ---- Property 6: SatPb.solve Optimization vs Brute-Force Oracle ---- *)

  fun lawPbSolveOracle () =
    let
      val genTerm = Gen.pair (Gen.map ii (Gen.intRange (~5, 5)), genLit 4)
      val genRel = Gen.elements (Vector.fromList [SatPb.Ge, SatPb.Le, SatPb.Eq])
      val genCon =
        Gen.map (fn ((ts, r), rhs) => {terms = ts, rel = r, rhs = ii rhs})
          (Gen.pair (Gen.pair (Gen.listOf (Gen.intRange (1, 4)) genTerm, genRel), Gen.intRange (~4, 5)))
      val genProb =
        Gen.map2 (fn (obj, cons) => {numVars = 4, objective = obj, constraints = cons})
          (Gen.listOf (Gen.intRange (1, 4)) genTerm, Gen.listOf (Gen.intRange (1, 3)) genCon)
      val models4 = allModels 4

      fun evalObj (obj : (IntInf.int * SatCore.lit) list, m : SatCore.model) : IntInf.int =
        let
          fun litVal l =
            let val v = if l > 0 then l else ~l
                val b = case List.find (fn (i, _) => i = v) m of SOME (_, x) => x | NONE => false
            in if l > 0 then b else not b end
        in
          List.foldl (fn ((c, l), acc) => if litVal l then IntInf.+ (acc, c) else acc) z0 obj
        end
    in
      runProp ("pb-solve-vs-bruteforce", 30,
        Prop.forAllGen (genProb, fn _ => "pb-prob") (fn prob =>
          let
            val feas = List.filter (fn m => SatPb.verifyPb (prob, m)) models4
            val bestBrute =
              case feas of
                [] => NONE
              | m0 :: ms =>
                  SOME (List.foldl
                    (fn (m, best) =>
                       let val v = evalObj (#objective prob, m)
                       in if IntInf.< (v, best) then v else best end)
                    (evalObj (#objective prob, m0)) ms)
          in
            case (bestBrute, SatPb.solve SatCore.defaultOptions prob) of
              (NONE, SatPb.PbUnsat _) => Prop.holds true
            | (SOME want, SatPb.PbOptimal {model, objVal, ...}) =>
                Prop.holds (
                  objVal = want
                  andalso SatPb.verifyPb (prob, model)
                  andalso evalObj (#objective prob, model) = want)
            | _ => Prop.holds false
          end))
    end

  (* ---- Property 7: SatMax (Oll, FuMalik, LinearDown) vs Brute-Force Oracle ---- *)

  fun lawMaxSatOracle () =
    let
      val genHardCl = Gen.map Vector.fromList (Gen.listOf (Gen.intRange (2, 3)) (genLit 4))
      val genSoftCl =
        Gen.map2 (fn (w, lits) => {weight = ii w, clause = Vector.fromList lits})
          (Gen.intRange (1, 10), Gen.listOf (Gen.intRange (1, 3)) (genLit 4))
      val genWcnf =
        Gen.map2 (fn (h, s) => {numVars = 4, hard = Vector.fromList h, soft = Vector.fromList s})
          (Gen.listOf (Gen.intRange (0, 4)) genHardCl,
           Gen.listOf (Gen.intRange (1, 7)) genSoftCl)
      val models4 = allModels 4
    in
      runProp ("maxsat-oll-fumalik-lineardown-oracle", 30,
        Prop.forAllGen (genWcnf, fn _ => "wcnf-4v") (fn inst =>
          let
            val costs = List.mapPartial (fn m => SatMax.evaluateCost (inst, m)) models4
            val bestBrute =
              case costs of
                [] => NONE
              | c0 :: cs =>
                  SOME (List.foldl (fn (c, b) => if IntInf.< (c, b) then c else b) c0 cs)
            fun checkMeth meth =
              let
                val opts : SatMax.options = {
                  method = meth,
                  stratify = true,
                  minimizeCores = true,
                  satOptions = SatCore.defaultOptions
                }
              in
                case (bestBrute, SatMax.solve opts inst) of
                  (NONE, SatMax.Unsat _) => true
                | (SOME want, SatMax.Optimal {model, cost, ...}) =>
                    cost = want andalso SatMax.evaluateCost (inst, model) = SOME want
                | _ => false
              end
          in
            Prop.holds (
              checkMeth SatMax.Oll
              andalso checkMeth SatMax.FuMalik
              andalso checkMeth SatMax.LinearDown)
          end))
    end

  val tests =
    Test.describe "logic/sat/props"
      [Test.it "law-cdcl-oracle-and-proofs" lawCdclOracleAndProofs,
       Test.it "law-simplify-equisat" lawSimplifyEquisat,
       Test.it "law-assumptions-and-core" lawAssumptionsAndCore,
       Test.it "law-dimacs-roundtrip" lawDimacsRoundtrip,
       Test.it "law-pb-normalize-exact" lawPbNormalizeExact,
       Test.it "law-pb-solve-oracle" lawPbSolveOracle,
       Test.it "law-maxsat-oracle" lawMaxSatOracle]
end

structure SatPropsMain =
  Main (struct val name = "logic/sat/props" val tests = SatProps.tests end)
val () = SatPropsMain.main ()
