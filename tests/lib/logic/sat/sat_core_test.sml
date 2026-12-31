(* libraries: test/unit collections random logic/sat *)
(* Unit test suite for `SatError` and `SatCore` (2-watched literals, 1-UIP,
   LBD, EVSIDS, Luby/Glucose/Fixed restarts, phase saving, incremental
   assumptions and UNSAT cores, inprocessing: UP/subsumption/probing/
   vivification/BVE, RUP/DRAT/LRAT logging + `SatProof` verification, DIMACS
   codec, and limits/error handling). *)
structure SatCoreTests =
struct
  val check = Expect.that

  fun mkClause (lits : int list) : SatCore.clause = Vector.fromList lits

  fun mkCnf (nv : int, cls : int list list) : SatCore.cnf =
    {numVars = nv, clauses = Vector.fromList (List.map mkClause cls)}

  fun raisesSatError (wantCode : SatError.error_code, f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle SatError.Error {code, ...} => code = wantCode

  fun mkPhp (pigeons : int, holes : int) : SatCore.cnf =
    let
      fun varId (p, h) = (p - 1) * holes + h
      val numVars = pigeons * holes
      val al =
        List.tabulate (pigeons, fn p =>
          List.tabulate (holes, fn h => varId (p + 1, h + 1)))
      val am =
        List.concat
          (List.tabulate (holes, fn h =>
            List.concat
              (List.tabulate (pigeons, fn p1 =>
                List.tabulate (pigeons - p1 - 1, fn d =>
                  [~(varId (p1 + 1, h + 1)), ~(varId (p1 + 2 + d, h + 1))])))))
    in
      mkCnf (numVars, al @ am)
    end

  fun mkNQueens (n : int) : SatCore.cnf =
    let
      fun qVar (r, c) = (r - 1) * n + c
      fun amo [] = []
        | amo (x :: xs) = List.map (fn y => [~x, ~y]) xs @ amo xs
      val rows =
        List.concat
          (List.tabulate (n, fn r =>
            let val vs = List.tabulate (n, fn c => qVar (r + 1, c + 1))
            in vs :: amo vs end))
      val cols =
        List.concat
          (List.tabulate (n, fn c =>
            amo (List.tabulate (n, fn r => qVar (r + 1, c + 1)))))
      val d1 =
        List.concat
          (List.tabulate (2 * n - 1, fn idx =>
            let
              val diff = idx - (n - 1)
              val vs =
                List.mapPartial
                  (fn r0 =>
                     let val r = r0 + 1 val c = r - diff
                     in if c >= 1 andalso c <= n then SOME (qVar (r, c)) else NONE end)
                  (List.tabulate (n, fn i => i))
            in amo vs end))
      val d2 =
        List.concat
          (List.tabulate (2 * n - 1, fn idx =>
            let
              val sum = idx + 2
              val vs =
                List.mapPartial
                  (fn r0 =>
                     let val r = r0 + 1 val c = sum - r
                     in if c >= 1 andalso c <= n then SOME (qVar (r, c)) else NONE end)
                  (List.tabulate (n, fn i => i))
            in amo vs end))
    in
      mkCnf (n * n, rows @ cols @ d1 @ d2)
    end

  fun mkDiamondDag (nDiamonds : int) : SatCore.cnf =
    let
      val topRoot = 1
      val botRoot = 3 * nDiamonds + 1
      val p1 = botRoot + 1
      val p2 = botRoot + 2
      val p3 = botRoot + 3
      val p4 = botRoot + 4
      val topClauses = [
        [p1, p2, topRoot], [~p1, p2, topRoot],
        [p1, ~p2, topRoot], [~p1, ~p2, topRoot]
      ]
      val diamonds =
        List.concat
          (List.tabulate (nDiamonds, fn k =>
            let
              val a = 3 * k + 1
              val b = 3 * k + 2
              val c = 3 * k + 3
              val nextA = 3 * (k + 1) + 1
            in
              [[~a, b], [~a, c], [~b, ~c, nextA]]
            end))
      val botClauses = [
        [~botRoot, p3, p4], [~botRoot, ~p3, p4],
        [~botRoot, p3, ~p4], [~botRoot, ~p3, ~p4]
      ]
    in
      mkCnf (p4, topClauses @ diamonds @ botClauses)
    end

  fun mkRandom3Sat (seed : Word64.word, numVars : int, numClauses : int) : SatCore.cnf =
    let
      fun pickDistinct (g0 : Random.gen) : int list * Random.gen =
        let
          fun pickLit g =
            let
              val (v, g1) = Random.int (1, numVars) g
              val (s, g2) = Random.bool g1
            in
              (if s then v else ~v, v, g2)
            end
          val (l1, v1, g1) = pickLit g0
          fun p2 g =
            let val (l, v, g') = pickLit g
            in if v = v1 then p2 g' else (l, v, g') end
          val (l2, v2, g2) = p2 g1
          fun p3 g =
            let val (l, v, g') = pickLit g
            in if v = v1 orelse v = v2 then p3 g' else (l, g') end
          val (l3, g3) = p3 g2
        in
          ([l1, l2, l3], g3)
        end
      fun gen (0, _, acc) = acc
        | gen (k, g, acc) =
            let val (cl, g') = pickDistinct g
            in gen (k - 1, g', cl :: acc) end
    in
      mkCnf (numVars, gen (numClauses, Random.fromSeed seed, []))
    end

  fun eqCnf (a : SatCore.cnf, b : SatCore.cnf) : bool =
    #numVars a = #numVars b andalso
    Vector.length (#clauses a) = Vector.length (#clauses b) andalso
    let
      val n = Vector.length (#clauses a)
      fun eqCl (c1, c2) =
        Vector.length c1 = Vector.length c2 andalso
        let
          val m = Vector.length c1
          fun go j = j >= m orelse (Vector.sub (c1, j) = Vector.sub (c2, j) andalso go (j + 1))
        in go 0 end
      fun go i = i >= n orelse (eqCl (Vector.sub (#clauses a, i), Vector.sub (#clauses b, i)) andalso go (i + 1))
    in
      go 0
    end

  (* ---- 1. Error Codes, Limits & Validation ---- *)

  fun testErrorAndValidation () =
    let
      val () = check ("codeToString InvalidLiteral", SatError.codeToString SatError.InvalidLiteral = "InvalidLiteral")
      val () = check ("codeToString InvalidFormula", SatError.codeToString SatError.InvalidFormula = "InvalidFormula")
      val () = check ("codeToString InvalidConfig", SatError.codeToString SatError.InvalidConfig = "InvalidConfig")
      val () = check ("codeToString InvalidProof", SatError.codeToString SatError.InvalidProof = "InvalidProof")
      val () = check ("codeToString CodecError", SatError.codeToString SatError.CodecError = "CodecError")
      val () = check ("codeToString LimitExceeded", SatError.codeToString SatError.LimitExceeded = "LimitExceeded")
      val () = check ("format error info",
                      SatError.format {code = SatError.CodecError, message = "bad header"}
                      = "[CodecError] bad header")
      val () = check ("fail raises Error",
                      raisesSatError (SatError.InvalidProof, fn () => SatError.fail (SatError.InvalidProof, "nope")))

      val () = SatCore.validateLimits SatCore.defaultLimits
      val () = SatCore.validateLimits SatCore.strictLimits

      fun withLim (mv, mc, ml, mcf, md, mb) : SatCore.limits = {
        maxVars = mv, maxClauses = mc, maxTotalLits = ml,
        maxConflicts = mcf, maxDecisions = md, maxBytes = IntInf.fromInt mb
      }
      val () = check ("validateLimits rejects maxVars=0",
                      raisesSatError (SatError.LimitExceeded, fn () => SatCore.validateLimits (withLim (0, 1, 1, 1, 1, 1))))
      val () = check ("validateLimits rejects maxClauses=0",
                      raisesSatError (SatError.LimitExceeded, fn () => SatCore.validateLimits (withLim (1, 0, 1, 1, 1, 1))))
      val () = check ("validateLimits rejects maxTotalLits=0",
                      raisesSatError (SatError.LimitExceeded, fn () => SatCore.validateLimits (withLim (1, 1, 0, 1, 1, 1))))
      val () = check ("validateLimits rejects maxConflicts=0",
                      raisesSatError (SatError.LimitExceeded, fn () => SatCore.validateLimits (withLim (1, 1, 1, 0, 1, 1))))
      val () = check ("validateLimits rejects maxDecisions=0",
                      raisesSatError (SatError.LimitExceeded, fn () => SatCore.validateLimits (withLim (1, 1, 1, 1, 0, 1))))
      val () = check ("validateLimits rejects maxBytes=0",
                      raisesSatError (SatError.LimitExceeded, fn () => SatCore.validateLimits (withLim (1, 1, 1, 1, 1, 0))))

      val () = check ("validateCnf rejects negative numVars",
                      raisesSatError (SatError.InvalidFormula, fn () => SatCore.validateCnf SatCore.defaultLimits (mkCnf (~1, []))))
      val () = check ("validateCnf rejects zero literal",
                      raisesSatError (SatError.InvalidLiteral, fn () => SatCore.validateCnf SatCore.defaultLimits (mkCnf (2, [[1, 0]]))))
      val () = check ("validateCnf rejects out-of-range literal",
                      raisesSatError (SatError.InvalidLiteral, fn () => SatCore.validateCnf SatCore.defaultLimits (mkCnf (2, [[~3]]))))
      val () = check ("validateCnf enforces maxVars",
                      raisesSatError (SatError.LimitExceeded, fn () => SatCore.validateCnf (withLim (2, 10, 100, 10, 10, 100)) (mkCnf (3, []))))
      val () = check ("validateCnf enforces maxTotalLits",
                      raisesSatError (SatError.LimitExceeded, fn () => SatCore.validateCnf (withLim (5, 10, 2, 10, 10, 100)) (mkCnf (3, [[1, 2, 3]]))))

      val badOptLuby : SatCore.options = {
        restarts = SatCore.Luby 0, inprocessing = true, phaseSaving = true,
        proofMode = SatCore.LogNone, limits = SatCore.defaultLimits
      }
      val badOptGluc : SatCore.options = {
        restarts = SatCore.GlucoseLbd {window = 0, ratio = 0.8}, inprocessing = true, phaseSaving = true,
        proofMode = SatCore.LogNone, limits = SatCore.defaultLimits
      }
      val badOptFixed : SatCore.options = {
        restarts = SatCore.FixedInterval ~5, inprocessing = true, phaseSaving = true,
        proofMode = SatCore.LogNone, limits = SatCore.defaultLimits
      }
      val () = check ("invalid Luby base rejected",
                      raisesSatError (SatError.InvalidConfig, fn () => SatCore.fromCnf badOptLuby (mkCnf (1, []))))
      val () = check ("invalid GlucoseLbd window rejected",
                      raisesSatError (SatError.InvalidConfig, fn () => SatCore.fromCnf badOptGluc (mkCnf (1, []))))
      val () = check ("invalid FixedInterval rejected",
                      raisesSatError (SatError.InvalidConfig, fn () => SatCore.fromCnf badOptFixed (mkCnf (1, []))))
    in
      ()
    end

  (* ---- 2. CDCL Restarts, Phase Saving, Benchmarks & Proof Modes ---- *)

  fun testCdclAndProofModes () =
    let
      val php43 = mkPhp (4, 3)
      val php54 = mkPhp (5, 4)
      val php65 = mkPhp (6, 5)
      val q4 = mkNQueens 4
      val q6 = mkNQueens 6
      val q8 = mkNQueens 8
      val q3 = mkNQueens 3
      val dag18 = mkDiamondDag 18

      fun mkOpts (rst, inproc, ps, pm) : SatCore.options = {
        restarts = rst,
        inprocessing = inproc,
        phaseSaving = ps,
        proofMode = pm,
        limits = SatCore.defaultLimits
      }

      (* SAT instances across all restart policies & inprocessing modes *)
      fun checkSat (label, cnf, opts) =
        case SatCore.solve opts cnf of
          SatCore.Sat {model, ...} =>
            check (label ^ " valid model", SatCore.verifyModel (cnf, model))
        | _ => check (label ^ " expected Sat", false)

      val () = checkSat ("4-Queens Glucose+inproc", q4, mkOpts (SatCore.GlucoseLbd {window = 50, ratio = 0.8}, true, true, SatCore.LogNone))
      val () = checkSat ("6-Queens Luby+noInproc", q6, mkOpts (SatCore.Luby 32, false, true, SatCore.LogNone))
      val () = checkSat ("8-Queens Glucose+inproc", q8, mkOpts (SatCore.GlucoseLbd {window = 40, ratio = 1.25}, true, true, SatCore.LogNone))
      val () = checkSat ("6-Queens Fixed+noPS", q6, mkOpts (SatCore.FixedInterval 50, true, false, SatCore.LogNone))
      val () = checkSat ("empty CNF", mkCnf (0, []), SatCore.defaultOptions)
      val () = checkSat ("tautology CNF", mkCnf (2, [[1, ~1], [2, ~2, 1]]), SatCore.defaultOptions)

      (* UNSAT instances with verified RUP, DRAT, AND LRAT proofs (with and without inprocessing!) *)
      fun checkUnsatProof (label, cnf, inproc, pm) =
        let
          val opts = mkOpts (SatCore.GlucoseLbd {window = 30, ratio = 0.8}, inproc, true, pm)
        in
          case SatCore.solve opts cnf of
            SatCore.Unsat {proof, core, ...} =>
              (check (label ^ " core empty without assumptions", List.null core);
               case (pm, proof) of
                 (SatCore.LogNone, SatCore.NoProof) => ()
               | (SatCore.LogRup, SatCore.ProofRup pf) =>
                   check (label ^ " RUP valid",
                          case SatProof.checkRup (cnf, pf) of SatProof.Valid _ => true | _ => false)
               | (SatCore.LogDrat, SatCore.ProofDrat steps) =>
                   check (label ^ " DRAT valid",
                          case SatProof.checkDrat (cnf, steps) of SatProof.Valid _ => true | _ => false)
               | (SatCore.LogLrat, SatCore.ProofLrat steps) =>
                   check (label ^ " LRAT valid",
                          case SatProof.checkLrat (cnf, steps) of SatProof.Valid _ => true | _ => false)
               | _ => check (label ^ " proof mode mismatch", false))
          | _ => check (label ^ " expected Unsat", false)
        end

      val unsatBench = [
        ("empty-clause", mkCnf (0, [[]])),
        ("unit-contra", mkCnf (1, [[1], [~1]])),
        ("dup-lits-contra", mkCnf (1, [[1, 1], [~1, ~1]])),
        ("unit-chain", mkCnf (4, [[1], [~1, 2], [~2, 3], [~3, 4], [~4]])),
        ("3-Queens", q3),
        ("PHP(4,3)", php43),
        ("PHP(5,4)", php54),
        ("18-diamond", dag18)
      ]
      val () =
        List.app (fn (nm, cnf) =>
          (checkUnsatProof (nm ^ " noInproc RUP", cnf, false, SatCore.LogRup);
           checkUnsatProof (nm ^ " noInproc DRAT", cnf, false, SatCore.LogDrat);
           checkUnsatProof (nm ^ " noInproc LRAT", cnf, false, SatCore.LogLrat);
           checkUnsatProof (nm ^ " inproc RUP", cnf, true, SatCore.LogRup);
           checkUnsatProof (nm ^ " inproc DRAT", cnf, true, SatCore.LogDrat);
           checkUnsatProof (nm ^ " inproc LRAT", cnf, true, SatCore.LogLrat)))
          unsatBench

      (* Larger PHP(6,5) with LRAT proof verification *)
      val () = checkUnsatProof ("PHP(6,5) LRAT", php65, false, SatCore.LogLrat)

      (* Random 3-SAT phase transition with both inprocessing and LRAT proof checks *)
      fun checkRand i =
        if i >= 12 then ()
        else
          let
            val cnf = mkRandom3Sat (Word64.fromInt (1000 + i * 77), 30, 130)
            val opts = mkOpts (SatCore.GlucoseLbd {window = 40, ratio = 0.8}, true, true, SatCore.LogLrat)
          in
            (case SatCore.solve opts cnf of
               SatCore.Sat {model, ...} =>
                 check ("rand3sat#" ^ Int.toString i ^ " model", SatCore.verifyModel (cnf, model))
             | SatCore.Unsat {proof = SatCore.ProofLrat steps, ...} =>
                 check ("rand3sat#" ^ Int.toString i ^ " LRAT",
                        case SatProof.checkLrat (cnf, steps) of SatProof.Valid _ => true | _ => false)
             | _ => check ("rand3sat#" ^ Int.toString i ^ " unexpected outcome", false));
            checkRand (i + 1)
          end
      val () = checkRand 0

      (* Conflict & decision limit enforcement *)
      val tinyConf : SatCore.options = {
        restarts = SatCore.Luby 64, inprocessing = false, phaseSaving = true,
        proofMode = SatCore.LogNone,
        limits = {
          maxVars = 1000, maxClauses = 10000, maxTotalLits = 50000,
          maxConflicts = 2, maxDecisions = 10000, maxBytes = IntInf.fromInt 65536
        }
      }
      val () = check ("maxConflicts limit returns Unknown",
                      case SatCore.solve tinyConf php54 of SatCore.Unknown _ => true | _ => false)
      val tinyDec : SatCore.options = {
        restarts = SatCore.Luby 64, inprocessing = false, phaseSaving = true,
        proofMode = SatCore.LogNone,
        limits = {
          maxVars = 1000, maxClauses = 10000, maxTotalLits = 50000,
          maxConflicts = 10000, maxDecisions = 1, maxBytes = IntInf.fromInt 65536
        }
      }
      val () = check ("maxDecisions limit returns Unknown",
                      case SatCore.solve tinyDec php54 of SatCore.Unknown _ => true | _ => false)
    in
      ()
    end

  (* ---- 3. Immutability, Incremental addClause, Assumptions & UNSAT Core ---- *)

  fun testIncrementalAndAssumptions () =
    let
      (* Base: (1 -> 2), (2 -> 3), (3 -> ~4), and independent (5 \/ 6) *)
      val baseCnf = mkCnf (6, [[~1, 2], [~2, 3], [~3, ~4], [5, 6]])
      val st0 = SatCore.fromCnf SatCore.defaultOptions baseCnf

      (* Immutability check: adding [1] and [4] makes st2 UNSAT, while st0 stays SAT *)
      val st1 = SatCore.addClause (mkClause [1], st0)
      val st2 = SatCore.addClause (mkClause [4], st1)
      val () = check ("st2 is Unsat",
                      case SatCore.solveWithAssumptions ([], st2) of SatCore.Unsat _ => true | _ => false)
      val () = check ("st0 remains Sat (immutable!)",
                      case SatCore.solveWithAssumptions ([], st0) of
                        SatCore.Sat {model, ...} => SatCore.verifyModel (baseCnf, model)
                      | _ => false)

      (* Out-of-range literal in addClause / solveWithAssumptions *)
      val () = check ("addClause rejects out-of-range lit",
                      raisesSatError (SatError.InvalidLiteral, fn () => SatCore.addClause (mkClause [7], st0)))
      val () = check ("addClause rejects zero lit",
                      raisesSatError (SatError.InvalidLiteral, fn () => SatCore.addClause (mkClause [0], st0)))
      val () = check ("solveWithAssumptions rejects out-of-range lit",
                      raisesSatError (SatError.InvalidLiteral, fn () => SatCore.solveWithAssumptions ([~7], st0)))

      (* Assumptions SAT: [1, 5] forces 1=T, 2=T, 3=T, 4=F, 5=T *)
      val () =
        case SatCore.solveWithAssumptions ([1, 5], st0) of
          SatCore.Sat {model, ...} =>
            let
              fun valOfVar k =
                case List.find (fn (v, _) => v = k) model of SOME (_, b) => b | NONE => false
            in
              check ("assumps SAT valid model", SatCore.verifyModel (baseCnf, model));
              check ("assumps SAT x1=T", valOfVar 1);
              check ("assumps SAT x2=T", valOfVar 2);
              check ("assumps SAT x3=T", valOfVar 3);
              check ("assumps SAT x4=F", not (valOfVar 4));
              check ("assumps SAT x5=T", valOfVar 5)
            end
        | _ => check ("assumps [1, 5] expected Sat", false)

      (* Assumptions UNSAT with irrelevant assumption 5: core MUST be subset of {1, 4} (not 5!) *)
      val () =
        case SatCore.solveWithAssumptions ([5, 1, 4], st0) of
          SatCore.Unsat {core, ...} =>
            let
              val isSub = List.all (fn l => l = 5 orelse l = 1 orelse l = 4) core
              val noIrrel = not (List.exists (fn l => l = 5) core)
              val coreIsUnsat =
                case SatCore.solveWithAssumptions (core, st0) of SatCore.Unsat _ => true | _ => false
            in
              check ("core is subset of assumptions", isSub);
              check ("core excludes irrelevant literal 5", noIrrel);
              check ("core itself is UNSAT", coreIsUnsat);
              check ("core size = 2 ({1, 4})", List.length core = 2)
            end
        | _ => check ("assumps [5, 1, 4] expected Unsat", false)

      (* Contradictory assumptions [5, ~5] on SAT formula *)
      val () =
        case SatCore.solveWithAssumptions ([1, 5, ~5], st0) of
          SatCore.Unsat {core, ...} =>
            (check ("contradictory assumps core subset",
                    List.all (fn l => l = 5 orelse l = ~5) core);
             check ("contradictory assumps core size 2", List.length core = 2))
        | _ => check ("assumps [1, 5, ~5] expected Unsat", false)

      (* Level-0 forced unit contradicted by assumption gives 1-literal core *)
      val stForced = SatCore.addClause (mkClause [1], st0)
      val () =
        case SatCore.solveWithAssumptions ([5, ~3, 6], stForced) of
          SatCore.Unsat {core, ...} =>
            check ("level-0 forced contradiction gives singleton core [~3]", core = [~3])
        | _ => check ("level-0 forced contradiction expected Unsat", false)
    in
      ()
    end

  (* ---- 4. Inprocessing (`simplify`: UP, Subsumption, Probing, Vivification, BVE) ---- *)

  fun testSimplifyInprocessing () =
    let
      (* UP + Subsumption: [1] satisfies [1, 2], simplifies [~1, 2, 3] -> [2, 3], subsumes [2, 3, 4] *)
      val cnfSub = mkCnf (4, [[1], [1, 2], [~1, 2, 3], [2, 3, 4]])
      val simpSub = SatCore.simplify SatCore.defaultOptions cnfSub
      val () = check ("simplify preserves SAT on subsumption",
                      case SatCore.solve SatCore.defaultOptions simpSub of SatCore.Sat _ => true | _ => false)
      val () = check ("simplify reduces clauses on subsumption",
                      Vector.length (#clauses simpSub) <= 2)

      (* Self-subsuming resolution: [1, 2] and [~1, 2, 3] -> strengthens [~1, 2, 3] to [2, 3] *)
      val cnfSsr = mkCnf (4, [[1, 2], [~1, 2, 3], [~2, 4], [~3, 4], [~4, 1]])
      val simpSsr = SatCore.simplify SatCore.defaultOptions cnfSsr
      val () = check ("simplify preserves SAT on SSR",
                      case SatCore.solve SatCore.defaultOptions simpSsr of SatCore.Sat _ => true | _ => false)

      (* Failed-literal probing: [~1, 2], [~1, ~2], [1, 3] -> probing 1 conflicts, forcing ~1 and then 3! *)
      val cnfProbe = mkCnf (3, [[~1, 2], [~1, ~2], [1, 3]])
      val simpProbe = SatCore.simplify SatCore.defaultOptions cnfProbe
      val () = check ("probing forces ~1 and 3",
                      case SatCore.solve SatCore.defaultOptions simpProbe of
                        SatCore.Sat {model, ...} =>
                          let
                            fun v k = case List.find (fn (i, _) => i = k) model of SOME (_, b) => b | NONE => false
                          in not (v 1) andalso v 3 end
                      | _ => false)

      (* BVE with model reconstruction: chain of 10 equivalences x1 <-> x2 <-> ... <-> x10 /\ x1 /\ ~x10 (UNSAT)
         and SAT version x1 <-> x2 <-> ... <-> x10 /\ x1 *)
      val equivClauses =
        List.concat (List.tabulate (9, fn i => [[~(i + 1), i + 2], [i + 1, ~(i + 2)]]))
      val chainSat = mkCnf (10, [1] :: equivClauses)
      val chainUnsat = mkCnf (10, [1] :: [~10] :: equivClauses)
      val () =
        case SatCore.solve SatCore.defaultOptions chainSat of
          SatCore.Sat {model, ...} =>
            check ("BVE model reconstruction satisfies ALL original clauses",
                   SatCore.verifyModel (chainSat, model))
        | _ => check ("chainSat expected Sat", false)
      val simpUnsat = SatCore.simplify SatCore.defaultOptions chainUnsat
      val () = check ("simplify detects chainUnsat -> empty clause",
                      Vector.length (#clauses simpUnsat) = 1
                      andalso Vector.length (Vector.sub (#clauses simpUnsat, 0)) = 0)

      (* Pure BVE SAT formula where variables are eliminated and reconstructed *)
      val bveSat = mkCnf (6, [[1, 2], [~2, 3], [~3, 4], [~4, 5], [~5, 6], [~1, 6], [~6, 1]])
      val () =
        case SatCore.solve SatCore.defaultOptions bveSat of
          SatCore.Sat {model, ...} =>
            check ("BVE eliminated vars reconstructed accurately", SatCore.verifyModel (bveSat, model))
        | _ => check ("bveSat expected Sat", false)
    in
      ()
    end

  (* ---- 5. DIMACS Codec Round-Trip & Adversarial Inputs ---- *)

  fun testDimacsCodec () =
    let
      val cnf = mkCnf (3, [[1, ~2, 3], [~1, 2], [~3]])
      val txt = SatCore.formatDimacs cnf
      val () = check ("formatDimacs ASCII minus", txt = "p cnf 3 3\n1 -2 3 0\n-1 2 0\n-3 0\n")
      val () = check ("parseDimacs roundtrip", eqCnf (SatCore.parseDimacs SatCore.defaultLimits txt, cnf))

      val messy = "c top\r\np cnf 3 3\nc mid\n1 -2 3 0\n-1 2 0 -3 0\n%\ngarbage\n"
      val () = check ("parseDimacs comments and % EOF", eqCnf (SatCore.parseDimacs SatCore.defaultLimits messy, cnf))

      val () = check ("parseDimacs enforces maxBytes",
                      raisesSatError (SatError.LimitExceeded, fn () =>
                        SatCore.parseDimacs {
                          maxVars = 10, maxClauses = 10, maxTotalLits = 100,
                          maxConflicts = 10, maxDecisions = 10, maxBytes = IntInf.fromInt 10
                        } txt))
      val () = check ("parseDimacs rejects missing header",
                      raisesSatError (SatError.CodecError, fn () => SatCore.parseDimacs SatCore.defaultLimits "1 2 0\n"))
      val () = check ("parseDimacs rejects -0",
                      raisesSatError (SatError.InvalidLiteral, fn () => SatCore.parseDimacs SatCore.defaultLimits "p cnf 2 1\n-0\n"))
      val () = check ("parseDimacs rejects overflow var",
                      raisesSatError (SatError.LimitExceeded, fn () =>
                        SatCore.parseDimacs SatCore.defaultLimits "p cnf 9999999999999999999 1\n1 0\n"))
    in
      ()
    end

  val tests =
    Test.describe "logic/sat/core"
      [Test.it "error-codes-limits-and-validation" testErrorAndValidation,
       Test.it "cdcl-restarts-benchmarks-and-rup-drat-lrat" testCdclAndProofModes,
       Test.it "incremental-addClause-assumptions-and-cores" testIncrementalAndAssumptions,
       Test.it "simplify-inprocessing-and-bve-reconstruction" testSimplifyInprocessing,
       Test.it "dimacs-codec-roundtrip-and-bombs" testDimacsCodec]
end

structure SatCoreTestsMain =
  Main (struct val name = "logic/sat/core" val tests = SatCoreTests.tests end)
val () = SatCoreTestsMain.main ()
