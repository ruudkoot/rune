(* libraries: test/unit collections random logic/sat *)
(* Unit test suite for `SatPb` (exact IntInf normalization, cardinality helpers,
   CNF encodings, PB decision/optimization, OPB codec), `SatMax` (Oll, FuMalik,
   LinearDown, stratification, core minimization, WCNF codec, evaluateCost),
   and `SatProof` (RUP, DRAT including RAT, LRAT including RAT & deletions,
   and DRAT/LRAT codecs). *)
structure SatPbMaxProofTests =
struct
  val check = Expect.that
  val ii = IntInf.fromInt

  fun mkClause (lits : int list) : SatCore.clause = Vector.fromList lits

  fun mkCnf (nv : int, cls : int list list) : SatCore.cnf =
    {numVars = nv, clauses = Vector.fromList (List.map mkClause cls)}

  fun raisesSatError (wantCode : SatError.error_code, f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle SatError.Error {code, ...} => code = wantCode

  (* ---- 1. SatPb Normalization, Cardinalities, Encoding, Optimization & OPB ---- *)

  fun testSatPbNormalizeAndCardinality () =
    let
      (* Negative coeffs, duplicate vars, GCD, saturation *)
      (* 6 x1 - 4 x2 + 2 ~x2 >= 4
         Note: -4 x2 + 2(1 - x2) = 2 - 6 x2 = -4 + 6 ~x2
         So 6 x1 + 6 ~x2 >= 8 -> saturate(8) -> 6 x1 + 6 ~x2 >= 8 -> gcd 6 -> x1 + ~x2 >= ceil(8/6) = 2 *)
      val pb1 : SatPb.pb_constraint = {
        terms = [(ii 6, 1), (ii ~4, 2), (ii 2, ~2)],
        rel = SatPb.Ge,
        rhs = ii 4
      }
      val norms1 = SatPb.normalize pb1
      val () = check ("normalize Ge returns 1 constraint", List.length norms1 = 1)
      val n1 = List.hd norms1
      val () = check ("normalize GCD+complement rhs = 2", #rhs n1 = ii 2)
      val () = check ("normalize GCD+complement terms = [(1, ~2), (1, 1)]",
                      Vector.foldr op:: [] (#terms n1) = [(ii 1, ~2), (ii 1, 1)])

      (* Saturation before GCD: 5 x1 + 2 x2 >= 4 -> 4 x1 + 2 x2 >= 4 -> 2 x1 + x2 >= 2 *)
      val pbSat : SatPb.pb_constraint = {
        terms = [(ii 5, 1), (ii 2, 2)],
        rel = SatPb.Ge,
        rhs = ii 4
      }
      val nSat = List.hd (SatPb.normalize pbSat)
      val () = check ("saturation before GCD rhs = 2", #rhs nSat = ii 2)
      val () = check ("saturation before GCD terms = [(1, 2), (2, 1)]",
                      Vector.foldr op:: [] (#terms nSat) = [(ii 1, 2), (ii 2, 1)])

      (* Eq returns 2 constraints *)
      val pbEq = SatPb.exactlyOne [1, 2, 3]
      val () = check ("normalize Eq returns 2 constraints", List.length (SatPb.normalize pbEq) = 2)

      (* Trivial SAT and trivial UNSAT *)
      val trivSat = List.hd (SatPb.normalize {terms = [(ii 2, 1)], rel = SatPb.Ge, rhs = ii 0})
      val trivUnsat = List.hd (SatPb.normalize {terms = [(ii 2, 1)], rel = SatPb.Ge, rhs = ii 5})
      val () = check ("trivial SAT -> 0 >= 0", Vector.length (#terms trivSat) = 0 andalso #rhs trivSat = ii 0)
      val () = check ("trivial UNSAT -> 0 >= 1", Vector.length (#terms trivUnsat) = 0 andalso #rhs trivUnsat = ii 1)

      (* Zero literal rejected *)
      val () = check ("normalize rejects literal 0",
                      raisesSatError (SatError.InvalidLiteral, fn () =>
                        SatPb.normalize {terms = [(ii 1, 0)], rel = SatPb.Ge, rhs = ii 1}))

      (* Cardinality constructors: commander AMO for n = 10 + atLeastK / atMostK *)
      val lits10 = List.tabulate (10, fn i => i + 1)
      val probCard : SatPb.pb_problem = {
        numVars = 10,
        objective = [],
        constraints = [
          SatPb.atMostOne lits10,
          SatPb.atLeastK (ii 1, [3, 7, 9])
        ]
      }
      val () =
        case SatPb.solve SatCore.defaultOptions probCard of
          SatPb.PbOptimal {model, objVal, ...} =>
            (check ("commander AMO decision verifyPb", SatPb.verifyPb (probCard, model));
             check ("decision objVal = 0", objVal = ii 0))
        | _ => check ("commander AMO expected PbOptimal", false)

      (* Infeasible cardinality: sum <= 3 and sum >= 4 *)
      val probInfeas : SatPb.pb_problem = {
        numVars = 6,
        objective = [],
        constraints = [
          SatPb.atMostK (ii 3, [1, 2, 3, 4, 5, 6]),
          SatPb.atLeastK (ii 4, [1, 2, 3, 4, 5, 6])
        ]
      }
      val () = check ("atMostK 3 + atLeastK 4 is PbUnsat",
                      case SatPb.solve SatCore.defaultOptions probInfeas of SatPb.PbUnsat _ => true | _ => false)
    in
      ()
    end

  fun testSatPbOptimizeAndOpb () =
    let
      (* 0-1 Knapsack as PB minimization:
         Maximize 6 x1 + 10 x2 + 12 x3 + 7 x4 = Minimize -6 x1 - 10 x2 - 12 x3 - 7 x4
         s.t. 1 x1 + 2 x2 + 3 x3 + 2 x4 <= 5
         Optimal: x1=1, x2=1, x4=1 -> weight=5, value=23 (obj = -23) OR x2=1, x3=1 -> weight=5, value=22.
         So exact min objVal = -23! *)
      val knap : SatPb.pb_problem = {
        numVars = 4,
        objective = [(ii ~6, 1), (ii ~10, 2), (ii ~12, 3), (ii ~7, 4)],
        constraints = [{
          terms = [(ii 1, 1), (ii 2, 2), (ii 3, 3), (ii 2, 4)],
          rel = SatPb.Le,
          rhs = ii 5
        }]
      }
      val () =
        case SatPb.solve SatCore.defaultOptions knap of
          SatPb.PbOptimal {model, objVal, ...} =>
            (check ("knapsack verifyPb", SatPb.verifyPb (knap, model));
             check ("knapsack optimal objVal = -23", objVal = ii ~23))
        | _ => check ("knapsack expected PbOptimal", false)

      (* Huge arbitrary-precision IntInf weights (beyond 64-bit!) *)
      val big = IntInf.pow (ii 10, 20)
      val bigProb : SatPb.pb_problem = {
        numVars = 3,
        objective = [(IntInf.* (ii 3, big), 1), (IntInf.* (ii 5, big), 2), (IntInf.* (ii 2, big), 3)],
        constraints = [{
          terms = [(big, 1), (IntInf.* (ii 2, big), 2), (big, 3)],
          rel = SatPb.Ge,
          rhs = IntInf.* (ii 2, big)
        }]
      }
      (* Either x2=1 (cost 5*big) or x1=1, x3=1 (cost 5*big); optimal = 5*big! *)
      val () =
        case SatPb.solve SatCore.defaultOptions bigProb of
          SatPb.PbOptimal {model, objVal, ...} =>
            (check ("10^20 IntInf PB verifyPb", SatPb.verifyPb (bigProb, model));
             check ("10^20 IntInf PB optimal = 5*10^20", objVal = IntInf.* (ii 5, big)))
        | _ => check ("10^20 IntInf PB expected PbOptimal", false)

      (* OPB round-trip + parsing signed, negated ~x, optional '*', and comments *)
      val opbTxt = SatPb.formatOpb knap
      val parsed = SatPb.parseOpb SatCore.defaultLimits opbTxt
      val () = check ("OPB roundtrip numVars", #numVars parsed = 4)
      val () = check ("OPB roundtrip objective", #objective parsed = #objective knap)
      val () = check ("OPB roundtrip constraints", #constraints parsed = #constraints knap)

      val opbMixed =
        "* #variable= 3 #constraint= 2\n" ^
        "* custom comment\n" ^
        "min: +5 * x1 -3 ~x2 ;\n" ^
        "+2 x1 +3 ~x2 +1 x3 >= 3 ;\n" ^
        "+1 x1 +1 x2 +1 x3 = 2 ;\n"
      val pMixed = SatPb.parseOpb SatCore.defaultLimits opbMixed
      val () = check ("OPB mixed parsed 3 vars, 2 cons",
                      #numVars pMixed = 3 andalso List.length (#constraints pMixed) = 2)
      val () =
        case SatPb.solve SatCore.defaultOptions pMixed of
          SatPb.PbOptimal {model, ...} =>
            check ("OPB mixed solved model verifies", SatPb.verifyPb (pMixed, model))
        | _ => check ("OPB mixed expected PbOptimal", false)

      (* OPB error handling *)
      val () = check ("OPB rejects missing semicolon",
                      raisesSatError (SatError.CodecError, fn () =>
                        SatPb.parseOpb SatCore.defaultLimits "+1 x1 >= 1\n"))
      val () = check ("OPB rejects x0",
                      raisesSatError (SatError.InvalidLiteral, fn () =>
                        SatPb.parseOpb SatCore.defaultLimits "+1 x0 >= 1 ;\n"))
      val () = check ("OPB enforces maxBytes",
                      raisesSatError (SatError.LimitExceeded, fn () =>
                        SatPb.parseOpb {
                          maxVars = 10, maxClauses = 10, maxTotalLits = 100,
                          maxConflicts = 10, maxDecisions = 10, maxBytes = IntInf.fromInt 5
                        } opbTxt))
    in
      ()
    end

  (* ---- 2. SatMax: OLL, FuMalik, LinearDown, Stratification, Core Minimization, WCNF ---- *)

  fun testSatMaxAllMethodsAndWcnf () =
    let
      (* Weighted Partial MaxSAT:
         Hard: (~1 \/ ~2), (~2 \/ ~3), (~1 \/ ~3)  (at most one of x1, x2, x3 is true)
         Soft:
           w=10: [1]
           w=7:  [2]
           w=4:  [3]
           w=6:  [1, 3]
           w=5:  [~1, 4]
           w=5:  [~4]
         Wait: check every assignment of (x1, x2, x3, x4) obeying hard:
         - x1=1, x2=0, x3=0, x4=1: violates [2](7), [3](4), [~4](5) => cost = 16
         - x1=1, x2=0, x3=0, x4=0: violates [2](7), [3](4), [~1,4](5) => cost = 16
         - x1=0, x2=1, x3=0, x4=0: violates [1](10), [3](4), [1,3](6) => cost = 20
         - x1=0, x2=0, x3=1, x4=0: violates [1](10), [2](7) => cost = 17
         - x1=0, x2=0, x3=0, x4=0: violates [1](10), [2](7), [3](4), [1,3](6) => cost = 27
         Exact optimum = 16! *)
      val inst : SatMax.wcnf = {
        numVars = 4,
        hard = Vector.fromList [mkClause [~1, ~2], mkClause [~2, ~3], mkClause [~1, ~3]],
        soft = Vector.fromList [
          {weight = ii 10, clause = mkClause [1]},
          {weight = ii 7, clause = mkClause [2]},
          {weight = ii 4, clause = mkClause [3]},
          {weight = ii 6, clause = mkClause [1, 3]},
          {weight = ii 5, clause = mkClause [~1, 4]},
          {weight = ii 5, clause = mkClause [~4]}
        ]
      }

      fun checkMethod (label, meth, strat, minC, wantCost) =
        let
          val opts : SatMax.options = {
            method = meth,
            stratify = strat,
            minimizeCores = minC,
            satOptions = SatCore.defaultOptions
          }
        in
          case SatMax.solve opts inst of
            SatMax.Optimal {model, cost, ...} =>
              (check (label ^ " exact cost = 16", cost = wantCost);
               check (label ^ " evaluateCost matches", SatMax.evaluateCost (inst, model) = SOME wantCost))
          | _ => check (label ^ " expected Optimal", false)
        end

      val () = checkMethod ("Oll strat+min", SatMax.Oll, true, true, ii 16)
      val () = checkMethod ("Oll noStrat+noMin", SatMax.Oll, false, false, ii 16)
      val () = checkMethod ("FuMalik strat+min", SatMax.FuMalik, true, true, ii 16)
      val () = checkMethod ("FuMalik noStrat", SatMax.FuMalik, false, true, ii 16)
      val () = checkMethod ("LinearDown", SatMax.LinearDown, false, false, ii 16)

      (* Overlapping totalizer stress: 4 pigeons in 2 holes where pigeon clauses are soft!
         4 pigeons, 2 holes: at most 2 pigeons can be placed, so >= 2 soft clauses falsified.
         Weights: p1=100, p2=50, p3=50, p4=30 -> place p1 & p2 (or p1 & p3) -> min falsified = 50 + 30 = 80! *)
      val phpSoft : SatMax.wcnf = {
        numVars = 8,
        hard = Vector.fromList [
          (* Hole 1: vars 1,3,5,7 pairwise AMO *)
          mkClause [~1, ~3], mkClause [~1, ~5], mkClause [~1, ~7],
          mkClause [~3, ~5], mkClause [~3, ~7], mkClause [~5, ~7],
          (* Hole 2: vars 2,4,6,8 pairwise AMO *)
          mkClause [~2, ~4], mkClause [~2, ~6], mkClause [~2, ~8],
          mkClause [~4, ~6], mkClause [~4, ~8], mkClause [~6, ~8]
        ],
        soft = Vector.fromList [
          {weight = ii 100, clause = mkClause [1, 2]},
          {weight = ii 50, clause = mkClause [3, 4]},
          {weight = ii 50, clause = mkClause [5, 6]},
          {weight = ii 30, clause = mkClause [7, 8]}
        ]
      }
      val () =
        List.app (fn (nm, m) =>
          case SatMax.solve {method = m, stratify = true, minimizeCores = true, satOptions = SatCore.defaultOptions} phpSoft of
            SatMax.Optimal {model, cost, ...} =>
              (check ("phpSoft " ^ nm ^ " cost = 80", cost = ii 80);
               check ("phpSoft " ^ nm ^ " evaluateCost = 80", SatMax.evaluateCost (phpSoft, model) = SOME (ii 80)))
          | _ => check ("phpSoft " ^ nm ^ " expected Optimal", false))
          [("Oll", SatMax.Oll), ("FuMalik", SatMax.FuMalik), ("LinearDown", SatMax.LinearDown)]

      (* Hard UNSAT -> SatMax.Unsat *)
      val hardUnsat : SatMax.wcnf = {
        numVars = 1,
        hard = Vector.fromList [mkClause [1], mkClause [~1]],
        soft = Vector.fromList [{weight = ii 5, clause = mkClause [1]}]
      }
      val () = check ("Oll hard UNSAT",
                      case SatMax.solve SatMax.defaultOptions hardUnsat of SatMax.Unsat _ => true | _ => false)
      val () = check ("LinearDown hard UNSAT",
                      case SatMax.solve {method = SatMax.LinearDown, stratify = false, minimizeCores = false,
                                         satOptions = SatCore.defaultOptions} hardUnsat of
                        SatMax.Unsat _ => true | _ => false)

      (* evaluateCost returns NONE when hard clause violated *)
      val () = check ("evaluateCost rejects hard violation",
                      not (Option.isSome (SatMax.evaluateCost (inst, [(1, true), (2, true), (3, false), (4, false)]))))

      (* Invalid non-positive soft weight rejected *)
      val () = check ("solve rejects zero soft weight",
                      raisesSatError (SatError.InvalidFormula, fn () =>
                        SatMax.solve SatMax.defaultOptions {
                          numVars = 1, hard = Vector.fromList [],
                          soft = Vector.fromList [{weight = ii 0, clause = mkClause [1]}]
                        }))

      (* Post-2022 WCNF round-trip *)
      val wcnfPost = SatMax.formatWcnf inst
      val parsedPost = SatMax.parseWcnf SatCore.defaultLimits wcnfPost
      val () = check ("post-2022 WCNF roundtrip numVars", #numVars parsedPost = 4)
      val () = check ("post-2022 WCNF roundtrip hard count", Vector.length (#hard parsedPost) = 3)
      val () = check ("post-2022 WCNF roundtrip soft count", Vector.length (#soft parsedPost) = 6)

      (* Legacy WCNF parsing (with top weight) *)
      val legacyWcnf =
        "c legacy weighted partial MaxSAT\n" ^
        "p wcnf 3 4 100\n" ^
        "100 -1 -2 0\n" ^
        "10 1 0\n" ^
        "7 2 0\n" ^
        "5 -2 3 0\n"
      val pLeg = SatMax.parseWcnf SatCore.defaultLimits legacyWcnf
      val () = check ("legacy WCNF numVars=3, 1 hard, 3 soft",
                      #numVars pLeg = 3 andalso Vector.length (#hard pLeg) = 1 andalso Vector.length (#soft pLeg) = 3)
      val () =
        case SatMax.solve SatMax.defaultOptions pLeg of
          SatMax.Optimal {cost, ...} => check ("legacy WCNF optimal cost = 7", cost = ii 7)
        | _ => check ("legacy WCNF expected Optimal", false)
    in
      ()
    end

  (* ---- 3. SatProof: RUP, Genuine RAT in DRAT & LRAT, Deletions & Codecs ---- *)

  fun testSatProofRupsRatsAndCodecs () =
    let
      val unsatCnf = mkCnf (2, [[1, 2], [1, ~2], [~1, 2], [~1, ~2]])
      val satCnf = mkCnf (2, [[1, 2], [~1, 2]])

      (* RUP valid & invalid *)
      val () = check ("checkRup valid",
                      case SatProof.checkRup (unsatCnf, {lemmas = [mkClause [1], mkClause []]}) of
                        SatProof.Valid {stepsChecked = 2} => true
                      | _ => false)
      val () = check ("checkRup rejects non-RUP",
                      case SatProof.checkRup (satCnf, {lemmas = [mkClause [~2], mkClause []]}) of
                        SatProof.Invalid {stepIndex = 0, ...} => true
                      | _ => false)
      val () = check ("checkRup rejects missing empty clause",
                      case SatProof.checkRup (unsatCnf, {lemmas = [mkClause [1]]}) of
                        SatProof.Invalid _ => true
                      | _ => false)

      (* Genuine RAT (non-RUP!) in DRAT:
         Formula: C1=(1 \/ 2), C2=(1 \/ ~2), C3=(~1 \/ 2), C4=(~1 \/ ~2).
         Add fresh extension variable 3 <-> (1 /\ 2) via RAT clauses:
         - [~3, 1] (pivot ~3: no clause contains +3 -> trivially RAT, NOT RUP!)
         - [~3, 2] (pivot ~3: no clause contains +3 -> trivially RAT, NOT RUP!)
         - [3, ~1, ~2] (pivot 3: resolvents with [~3, 1] and [~3, 2] are tautologies -> RAT, NOT RUP!)
         Then delete [~3, 1], derive [1] by RUP, derive [] by RUP! *)
      val ratDrat : SatCore.drat_step list = [
        SatCore.DratAdd (mkClause [~3, 1]),
        SatCore.DratAdd (mkClause [~3, 2]),
        SatCore.DratAdd (mkClause [3, ~1, ~2]),
        SatCore.DratDelete (mkClause [~3, 1]),
        SatCore.DratAdd (mkClause [1]),
        SatCore.DratAdd (mkClause [])
      ]
      val () = check ("checkDrat accepts genuine RAT + deletion proof",
                      case SatProof.checkDrat (unsatCnf, ratDrat) of
                        SatProof.Valid {stepsChecked = 6} => true
                      | _ => false)

      (* Reject invalid RAT: [~2] on satCnf {[1, 2], [~1, 2]} fails both RUP and RAT
         (resolving [~2] with [~1, 2] yields [~1, ~2], which is not RUP since satCnf entails 2). *)
      val () = check ("checkDrat rejects invalid RAT step",
                      case SatProof.checkDrat (satCnf, [SatCore.DratAdd (mkClause [~2]), SatCore.DratAdd (mkClause [])]) of
                        SatProof.Invalid {stepIndex = 0, ...} => true
                      | _ => false)

      (* Symmetry-breaking RAT: [~1] on satCnf {[1, 2], [~1, 2]} IS valid RAT (resolvent with [1, 2]
         is [2], which is RUP), so step 0 succeeds and step 1 ([]) is rejected as non-RUP. *)
      val () = check ("checkDrat accepts symmetry-breaking RAT [~1] then rejects [] at step 1",
                      case SatProof.checkDrat (satCnf, [SatCore.DratAdd (mkClause [~1]), SatCore.DratAdd (mkClause [])]) of
                        SatProof.Invalid {stepIndex = 1, ...} => true
                      | _ => false)

      (* Reject RAT against unit clause [~1]: adding [1] fails RAT! *)
      val unitCnf = mkCnf (1, [[~1]])
      val () = check ("checkDrat rejects [1] against unit [~1]",
                      case SatProof.checkDrat (unitCnf, [SatCore.DratAdd (mkClause [1]), SatCore.DratAdd (mkClause [])]) of
                        SatProof.Invalid {stepIndex = 0, ...} => true
                      | _ => false)

      (* Genuine LRAT proof with RUP, RAT negative hints, and deletion!
         On F = 1:[~3, 1], 2:[~3, 2], 3:[1, 2], 4:[1, ~2], 5:[~1, 2], 6:[~1, ~2]:
         On pivot 3, active clauses containing ~3 are 1:[~3, 1] and 2:[~3, 2].
         Resolving [3, ~1, ~2] with 1:[~3, 1] or 2:[~3, 2] yields tautologies,
         so negative RAT hints [~1, ~2] justify adding 7:[3, ~1, ~2]!
         Then delete 1 and 2, derive 8:[1] by RUP [3, 4], and derive 9:[] by RUP [8, 5, 6]. *)
      val ratLratCnf = mkCnf (3, [[~3, 1], [~3, 2], [1, 2], [1, ~2], [~1, 2], [~1, ~2]])
      val ratLratSteps : SatCore.lrat_step list = [
        SatCore.LratAdd {id = 7, clause = mkClause [3, ~1, ~2], hints = [~1, ~2]},
        SatCore.LratDelete {id = 7, deleteIds = [1, 2]},
        SatCore.LratAdd {id = 8, clause = mkClause [1], hints = [3, 4]},
        SatCore.LratAdd {id = 9, clause = mkClause [], hints = [8, 5, 6]}
      ]
      val () = check ("checkLrat accepts genuine RAT negative hints + deletion + RUP",
                      case SatProof.checkLrat (ratLratCnf, ratLratSteps) of
                        SatProof.Valid {stepsChecked = 4} => true
                      | _ => false)

      (* LRAT rejects using a deleted clause ID in hints *)
      val badDeletedLrat : SatCore.lrat_step list = [
        SatCore.LratDelete {id = 4, deleteIds = [1]},
        SatCore.LratAdd {id = 5, clause = mkClause [1], hints = [1, 2]},
        SatCore.LratAdd {id = 6, clause = mkClause [], hints = [5, 3, 4]}
      ]
      val () = check ("checkLrat rejects deleted hint ID",
                      case SatProof.checkLrat (unsatCnf, badDeletedLrat) of
                        SatProof.Invalid {stepIndex = 1, ...} => true
                      | _ => false)

      (* LRAT rejects non-monotonic clause ID *)
      val badIdLrat : SatCore.lrat_step list = [
        SatCore.LratAdd {id = 4, clause = mkClause [1], hints = [1, 2]},
        SatCore.LratAdd {id = 5, clause = mkClause [], hints = [4, 3, 4]}
      ]
      val () = check ("checkLrat rejects non-increasing ID",
                      case SatProof.checkLrat (unsatCnf, badIdLrat) of
                        SatProof.Invalid {stepIndex = 0, ...} => true
                      | _ => false)

      (* LRAT rejects missing RAT hint for active clause containing ~pivot *)
      val badMissingRat : SatCore.lrat_step list = [
        SatCore.LratAdd {id = 7, clause = mkClause [3, ~1, ~2], hints = [~1]},
        SatCore.LratAdd {id = 8, clause = mkClause [1], hints = [3, 4]},
        SatCore.LratAdd {id = 9, clause = mkClause [], hints = [8, 5, 6]}
      ]
      val () = check ("checkLrat rejects missing RAT hint",
                      case SatProof.checkLrat (ratLratCnf, badMissingRat) of
                        SatProof.Invalid {stepIndex = 0, ...} => true
                      | _ => false)

      (* DRAT & LRAT ASCII codecs round-trip *)
      val dratTxt = SatProof.formatDrat ratDrat
      val dratParsed = SatProof.parseDrat SatCore.defaultLimits dratTxt
      val () = check ("DRAT codec roundtrip valid",
                      case SatProof.checkDrat (unsatCnf, dratParsed) of
                        SatProof.Valid {stepsChecked = 6} => true
                      | _ => false)

      val lratTxt = SatProof.formatLrat ratLratSteps
      val lratParsed = SatProof.parseLrat SatCore.defaultLimits lratTxt
      val () = check ("LRAT codec roundtrip valid",
                      case SatProof.checkLrat (ratLratCnf, lratParsed) of
                        SatProof.Valid {stepsChecked = 4} => true
                      | _ => false)

      val () = check ("parseDrat rejects unterminated clause",
                      raisesSatError (SatError.CodecError, fn () => SatProof.parseDrat SatCore.defaultLimits "1 2\n"))
      val () = check ("parseLrat rejects missing hint terminator",
                      raisesSatError (SatError.CodecError, fn () => SatProof.parseLrat SatCore.defaultLimits "5 1 0 1 2\n"))
    in
      ()
    end

  val tests =
    Test.describe "logic/sat/pb-max-proof"
      [Test.it "pb-normalize-and-cardinality" testSatPbNormalizeAndCardinality,
       Test.it "pb-optimize-intinf-and-opb-codec" testSatPbOptimizeAndOpb,
       Test.it "maxsat-oll-fumalik-lineardown-and-wcnf" testSatMaxAllMethodsAndWcnf,
       Test.it "proof-rup-drat-lrat-rat-and-codecs" testSatProofRupsRatsAndCodecs]
end

structure SatPbMaxProofTestsMain =
  Main (struct val name = "logic/sat/pb-max-proof" val tests = SatPbMaxProofTests.tests end)
val () = SatPbMaxProofTestsMain.main ()
