(* libraries: test/unit collections random io fd math/cpsat math/cpsat/io *)
(* Comprehensive unit tests for `Bop`, `FlatZinc`, `CpSatProto` BooleanProblem
   wire codecs, and `CpSatIo` FlatZinc/BOP file I/O (Pillar 3 M4 & M5). *)
structure BopFlatZincTests =
struct
  structure E = CpSatError
  structure L = CpSatLimits
  structure M = CpModel
  structure C = CpModelChecker
  structure S = CpSolver
  structure B = Bop
  structure F = FlatZinc

  val check = Expect.that
  val ii = IntInf.fromInt

  fun approx (tol : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= tol

  fun approxOpt (tol : real, opt : real option, want : real) : bool =
    case opt of
      SOME a => approx (tol, a, want)
    | NONE => false

  fun raisesCode (want : E.error_code, f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle E.Error {code, ...} => code = want

  val testCpOpts : S.options = {
    presolve = true,
    symmetry = true,
    probing = true,
    useLp = true,
    useCuts = true,
    maxCutRounds = 4,
    searchBranching = S.AutomaticSearch,
    enumerateAllSolutions = false,
    maxSolutions = NONE,
    fillTightenedDomains = false,
    randomSeed = 0w42,
    limits = L.strict
  }

  val testBopOpts : B.options = {
    maxConflicts = 2000,
    maxIterations = 500,
    useSat = true,
    useLp = true,
    useLocalSearch = true,
    useLns = true,
    useComplete = true,
    randomSeed = 0w42,
    limits = L.strict
  }

  (* ---- 1. BOP 0-1 Portfolio Optimizer & BooleanProblem Proto ---- *)

  fun testBopKnapsackAndProto () : unit =
    let
      (* Maximize 10 x0 + 13 x1 + 18 x2 + 31 x3 + 7 x4 + 15 x5
         s.t.     11 x0 + 15 x1 + 20 x2 + 35 x3 + 10 x4 + 33 x5 <= 47
         Using negative scalingFactor = ~1.0 (min -(sum v_i x_i)) + offset 0.0.
         Best selection: x0=1, x3=1 -> w=46 <= 47, val=41 (check: x1+x2+x4 = 45 <= 47, val = 38;
         x0+x2+x4 = 41, val=35; x0+x3 = 46, val=41; x1+x3=50>47). Optimal = 41.0. *)
      val prob : B.problem = {
        name = "knapsack_bop",
        numVars = 6,
        varNames = Vector.fromList ["x0", "x1", "x2", "x3", "x4", "x5"],
        constraints = [
          {name = "cap",
           literals = Vector.fromList [B.posLit 0, B.posLit 1, B.posLit 2, B.posLit 3, B.posLit 4, B.posLit 5],
           coefficients = Vector.fromList [ii 11, ii 15, ii 20, ii 35, ii 10, ii 33],
           lowerBound = NONE,
           upperBound = SOME (ii 47)}
        ],
        objective = SOME {
          literals = Vector.fromList [B.posLit 0, B.posLit 1, B.posLit 2, B.posLit 3, B.posLit 4, B.posLit 5],
          coefficients = Vector.fromList [ii ~10, ii ~13, ii ~18, ii ~31, ii ~7, ii ~15],
          offset = 0.0,
          scalingFactor = ~1.0
        },
        assignment = SOME (Vector.fromList [B.posLit 0, B.negLit 1, B.negLit 2, B.negLit 3, B.negLit 4, B.negLit 5]),
        originalNumVars = SOME 6
      }
      val () = check ("Bop knapsack validates", B.validate prob = NONE)
      val sol = B.solve testBopOpts prob
      val () = check ("Bop knapsack optimal = 41.0",
        #status sol = B.Optimal
        andalso approx (1.0e~9, #objectiveValue sol, 41.0)
        andalso approx (1.0e~9, #bestBound sol, 41.0)
        andalso #innerObjective sol = SOME (ii ~41)
        andalso B.checkSolution (prob, #assignment sol) = NONE)

      (* Deterministic repeatability *)
      val sol2 = B.solve testBopOpts prob
      val () = check ("Bop solve is deterministic",
        #status sol2 = #status sol andalso #assignment sol2 = #assignment sol)

      (* Equivalence with toCpModel *)
      val cpM = B.toCpModel L.strict prob
      val () = check ("Bop.toCpModel validates", C.validateModel cpM = NONE)
      val cpResp = S.solve testCpOpts cpM
      val () = check ("CpSolver agrees with Bop at 41.0",
        #status cpResp = S.Optimal andalso approx (1.0e~9, #objectiveValue cpResp, 41.0))

      (* Signed negated literals and two-sided constraint *)
      val negProb : B.problem = {
        name = "neg_lits",
        numVars = 3,
        varNames = Vector.fromList ["a", "b", "c"],
        constraints = [
          (* (1 - a) + b + (1 - c) = 2  <=>  b - a - c = 0 *)
          {name = "eq2",
           literals = Vector.fromList [B.negLit 0, B.posLit 1, B.negLit 2],
           coefficients = Vector.fromList [ii 1, ii 1, ii 1],
           lowerBound = SOME (ii 2),
           upperBound = SOME (ii 2)},
          (* a + c >= 1 *)
          {name = "ge1",
           literals = Vector.fromList [B.posLit 0, B.posLit 2],
           coefficients = Vector.fromList [ii 1, ii 1],
           lowerBound = SOME (ii 1),
           upperBound = NONE}
        ],
        objective = SOME {
          literals = Vector.fromList [B.posLit 0, B.negLit 1, B.posLit 2],
          coefficients = Vector.fromList [ii 3, ii 2, ii 5],
          offset = 1.0,
          scalingFactor = 2.0
        },
        assignment = NONE,
        originalNumVars = NONE
      }
      (* b = a + c, a + c >= 1, b <= 1 => b = 1, a + c = 1 => either (1,1,0) inner=3 or (0,1,1) inner=5.
         Best: (true, true, false), inner = 3, displayed = 2.0 * (3.0 + 1.0) = 8.0 *)
      val negSol = B.solve testBopOpts negProb
      val () = check ("Bop negated literals optimal = 8.0",
        #status negSol = B.Optimal
        andalso approx (1.0e~9, #objectiveValue negSol, 8.0)
        andalso #assignment negSol = Vector.fromList [true, true, false]
        andalso B.checkSolution (negProb, #assignment negSol) = NONE)

      (* Infeasible BOP problem *)
      val unsatProb : B.problem = {
        name = "unsat",
        numVars = 2,
        varNames = Vector.fromList [],
        constraints = [
          {name = "c1", literals = Vector.fromList [B.posLit 0, B.posLit 1],
           coefficients = Vector.fromList [ii 1, ii 1], lowerBound = SOME (ii 2), upperBound = NONE},
          {name = "c2", literals = Vector.fromList [B.posLit 0, B.posLit 1],
           coefficients = Vector.fromList [ii 1, ii 1], lowerBound = NONE, upperBound = SOME (ii 1)}
        ],
        objective = NONE,
        assignment = NONE,
        originalNumVars = NONE
      }
      val () = check ("Bop detects Infeasible", #status (B.solve testBopOpts unsatProb) = B.Infeasible)

      (* Validation catches invalid problem *)
      val badProb : B.problem = {
        name = "bad",
        numVars = 2,
        varNames = Vector.fromList [],
        constraints = [
          {name = "bad_lit", literals = Vector.fromList [0],
           coefficients = Vector.fromList [ii 1], lowerBound = SOME (ii 0), upperBound = NONE}
        ],
        objective = NONE,
        assignment = NONE,
        originalNumVars = NONE
      }
      val () = check ("Bop returns InvalidProblem on literal 0",
        #status (B.solve testBopOpts badProb) = B.InvalidProblem)

      (* BooleanProblem Protobuf wire + Gzip file round-trip *)
      val rawBytes = CpSatProto.encodeBooleanProblem prob
      val decProb = CpSatProto.decodeBooleanProblem L.strict rawBytes
      val () = check ("BooleanProblem proto round-trip preserves metadata and fields",
        #name decProb = #name prob
        andalso #numVars decProb = #numVars prob
        andalso #varNames decProb = #varNames prob
        andalso List.length (#constraints decProb) = List.length (#constraints prob)
        andalso #originalNumVars decProb = #originalNumVars prob
        andalso isSome (#assignment decProb)
        andalso isSome (#objective decProb))
      val decSol = B.solve testBopOpts decProb
      val () = check ("Decoded BooleanProblem solves identically",
        #status decSol = B.Optimal andalso approx (1.0e~9, #objectiveValue decSol, 41.0))

      val pBop = "/tmp/rune-bop-test-prob.pb"
      val pBopGz = "/tmp/rune-bop-test-prob.pb.gz"
      val () = CpSatIo.writeBooleanProblem {compress = false} (pBop, prob)
      val () = CpSatIo.writeBooleanProblem {compress = true} (pBopGz, prob)
      val p1 = CpSatIo.readBooleanProblem L.strict pBop
      val p2 = CpSatIo.readBooleanProblem L.strict pBopGz
      val () = check ("CpSatIo plain & gz BooleanProblem round-trip",
        #numVars p1 = 6 andalso #numVars p2 = 6 andalso #name p2 = "knapsack_bop")
      val () = (OS.FileSys.remove pBop handle OS.SysErr _ => ())
      val () = (OS.FileSys.remove pBopGz handle OS.SysErr _ => ())
    in
      ()
    end

  (* ---- 2. FlatZinc 2.0 Core, Annotations, Formatting & File I/O ---- *)

  fun testFlatZincCoreAndFormatting () : unit =
    let
      (* 4-Queens via fzn_all_different_int, linear constraints, search & output_array annotations *)
      val queensFzn = String.concatWith "\n" [
        "% 4-Queens FlatZinc 2.0 model",
        "predicate fzn_all_different_int(array [int] of var int: x);",
        "var 1..4: q1;",
        "var 1..4: q2;",
        "var 1..4: q3;",
        "var 1..4: q4;",
        "var 2..8: d1; var 3..8: d2; var 4..8: d3; var 5..8: d4;",
        "var -3..3: e1; var -3..3: e2; var -3..3: e3; var -3..3: e4;",
        "array [1..4] of var int: q :: output_array([1..4]) = [q1, q2, q3, q4];",
        "constraint fzn_all_different_int(q);",
        "constraint int_plus(q1, 1, d1); constraint int_plus(q2, 2, d2);",
        "constraint int_plus(q3, 3, d3); constraint int_plus(q4, 4, d4);",
        "constraint fzn_all_different_int([d1, d2, d3, d4]);",
        "constraint int_minus(q1, 1, e1); constraint int_minus(q2, 2, e2);",
        "constraint int_minus(q3, 3, e3); constraint int_minus(q4, 4, e4);",
        "constraint fzn_all_different_int([e1, e2, e3, e4]);",
        "solve :: int_search(q, first_fail, indomain_min, complete) satisfy;"
      ]
      val qMdl = F.parse L.strict queensFzn
      val qSol = F.solve testCpOpts qMdl
      val () = check ("FlatZinc 4-Queens solved & AST-verified",
        #status qSol = S.Optimal andalso F.checkSolution (qMdl, #values qSol) = NONE)
      val qOut = F.formatSolution (qMdl, qSol)
      val () = check ("FlatZinc formatSolution emits array1d & separators",
        String.isSubstring "q = array1d(1..4, [" qOut
        andalso String.isSubstring "----------\n" qOut
        andalso String.isSubstring "==========\n" qOut)

      (* Optimization, negative ints, half-reified int_le_imp, int_abs, int_div, int_mod, int_pow *)
      val optFzn = String.concatWith "\n" [
        "int: limit = 10;",
        "var -5..5: x :: output_var;",
        "var 1..5: y :: output_var;",
        "var 0..5: ax :: output_var;",
        "var -5..5: q :: output_var;",
        "var -5..5: r :: output_var;",
        "var 0..25: sq :: output_var;",
        "var bool: b :: output_var;",
        "constraint int_abs(x, ax);",
        "constraint int_div(x, y, q);",
        "constraint int_mod(x, y, r);",
        "constraint int_pow(ax, 2, sq);",
        "constraint int_eq(b, true);",
        "constraint int_le_imp(x, -2, b);",
        "constraint int_lin_le([1, 1], [ax, y], limit);",
        "solve maximize sq;"
      ]
      val oMdl = F.parse L.strict optFzn
      val oSol = F.solve testCpOpts oMdl
      val () = check ("FlatZinc optimization + half-reified + arith optimal = 25",
        #status oSol = S.Optimal
        andalso approxOpt (1.0e~9, #objectiveValue oSol, 25.0)
        andalso F.checkSolution (oMdl, #values oSol) = NONE)
      val oOut = F.formatSolution (oMdl, oSol)
      val () = check ("FlatZinc formatSolution uses ASCII minus for negative x = -5",
        String.isSubstring "x = -5;\n" oOut andalso String.isSubstring "b = true;\n" oOut)

      (* UNSAT formatting *)
      val unsatFzn = "var 1..2: x; constraint int_eq(x, 1); constraint int_eq(x, 2); solve satisfy;"
      val uMdl = F.parse L.strict unsatFzn
      val uSol = F.solve testCpOpts uMdl
      val () = check ("FlatZinc UNSAT formats =====UNSATISFIABLE=====",
        #status uSol = S.Infeasible
        andalso F.formatSolution (uMdl, uSol) = "=====UNSATISFIABLE=====\n")

      (* CpSatIo.readFlatZinc file check *)
      val fznPath = "/tmp/rune-fzn-test-sample.fzn"
      val () = FileIo.writeTextAtomic (fznPath, optFzn)
      val fMdl = CpSatIo.readFlatZinc L.strict fznPath
      val fSol = F.solve testCpOpts fMdl
      val () = check ("CpSatIo.readFlatZinc parses and solves cleanly",
        #status fSol = S.Optimal andalso F.checkSolution (fMdl, #values fSol) = NONE)
      val () = (OS.FileSys.remove fznPath handle OS.SysErr _ => ())

      (* Strict limits bomb: deeply nested brackets & maxBytes *)
      val deepStr = String.concat (List.tabulate (80, fn _ => "["))
      val () = check ("FlatZinc rejects deeply nested expression",
        raisesCode (E.LimitExceeded, fn () => F.parse L.strict ("array [1..1] of int: a = " ^ deepStr ^ "; solve satisfy;")))
      val tinyLim : L.t = {
        maxVars = 10, maxConstraints = 10, maxBoolLiterals = 100,
        maxDomainIntervals = 10, maxConflicts = 10, maxBranches = 10,
        maxLpSolves = 1, maxPresolvePasses = 1, maxBytes = ii 8
      }
      val () = check ("FlatZinc enforces maxBytes limit",
        raisesCode (E.LimitExceeded, fn () => F.parse tinyLim optFzn))
    in
      ()
    end

  (* ---- 3. FlatZinc OR-Tools mznlib Globals & Set Constraints ---- *)

  fun testFlatZincGlobalsAndSets () : unit =
    let
      (* Set constraints: union, intersect, card, disjoint, partition_set, set_le, set_in_reif *)
      val setsFzn = String.concatWith "\n" [
        "var set of 1..4: s1 :: output_var;",
        "var set of 1..4: s2 :: output_var;",
        "var set of 1..4: su :: output_var;",
        "var 1..4: k :: output_var;",
        "var bool: in_s1 :: output_var;",
        "constraint set_card(s1, 2);",
        "constraint set_card(s2, 2);",
        "constraint fzn_partition_set([s1, s2], 1..4);",
        "constraint set_union(s1, s2, su);",
        "constraint set_lt(s1, s2);",
        "constraint int_eq(k, 1);",
        "constraint set_in_reif(k, s1, in_s1);",
        "constraint bool_eq(in_s1, true);",
        "solve satisfy;"
      ]
      val sMdl = F.parse L.strict setsFzn
      val sSol = F.solve testCpOpts sMdl
      val () = check ("FlatZinc set variables + partition + set_lt + set_in_reif verified",
        #status sSol = S.Optimal andalso F.checkSolution (sMdl, #values sSol) = NONE)

      (* OR-Tools mznlib globals: circuit, inverse, table, regular, lex, gcc, nvalue, bin_packing, network_flow, arg_max *)
      val mznlibFzn = String.concatWith "\n" [
        "array [1..3] of var 1..3: cyc;",
        "constraint ortools_circuit(cyc, 1);",
        "array [1..3] of var 1..3: inv_cyc;",
        "constraint ortools_inverse(cyc, inv_cyc, 1, 1);",
        "array [1..2] of var 1..3: t;",
        "constraint ortools_table_int(t, [1, 2, 2, 3, 3, 1]);",
        "constraint ortools_lex_less_int([t[1], 1], [t[2], 3]);",
        "array [1..3] of var 1..2: reg;",
        "% DFA: states 1..2, alphabet 1..2, must alternate starting with 1, accept state 2",
        "constraint ortools_regular(reg, 2, 2, [2, 0, 0, 1], 1, {2});",
        "var 1..3: nv;",
        "constraint ortools_nvalue(nv, reg);",
        "array [1..2] of var 0..3: cnts;",
        "constraint ortools_global_cardinality(reg, [1, 2], cnts, true);",
        "array [1..2] of var 0..10: loads;",
        "array [1..3] of var 1..2: bins;",
        "constraint ortools_bin_packing_load(loads, bins, 1..2, [4, 3, 3]);",
        "constraint int_le(loads[1], 6);",
        "constraint int_le(loads[2], 6);",
        "array [1..2] of var 0..5: flow;",
        "var 0..50: fcost;",
        "constraint ortools_network_flow_cost([1, 2, 2, 3], [2, 0, -2], 1, flow, [3, 4], fcost);",
        "var 1..3: amax;",
        "constraint ortools_arg_max_int([1, 5, 3], amax, 1, 1);",
        "solve satisfy;"
      ]
      val gMdl = F.parse L.strict mznlibFzn
      val gSol = F.solve testCpOpts gMdl
      val () = check ("FlatZinc OR-Tools mznlib globals bundle solved & AST-verified",
        #status gSol = S.Optimal andalso F.checkSolution (gMdl, #values gSol) = NONE)

      (* Scheduling & 2D packing: cumulative_opt, disjunctive_strict_opt, diffn *)
      val schedFzn = String.concatWith "\n" [
        "var 0..10: s1; var 0..10: s2; var 0..10: s3;",
        "var bool: o1; var bool: o2; var bool: o3;",
        "constraint bool_eq(o1, true); constraint bool_eq(o2, true); constraint bool_eq(o3, false);",
        "constraint ortools_disjunctive_strict_opt([o1, o2, o3], [s1, s2, s3], [4, 4, 4]);",
        "constraint ortools_cumulative_opt([o1, o2, o3], [s1, s2, s3], [4, 4, 4], [2, 2, 2], 3);",
        "var 0..4: rx1; var 0..4: rx2; var 0..4: ry1; var 0..4: ry2;",
        "constraint fzn_diffn([rx1, rx2], [ry1, ry2], [3, 3], [3, 3]);",
        "var 0..20: makespan;",
        "constraint int_lin_ge([1, -1], [makespan, s1], 4);",
        "constraint int_lin_ge([1, -1], [makespan, s2], 4);",
        "solve minimize makespan;"
      ]
      val scMdl = F.parse L.strict schedFzn
      val scSol = F.solve testCpOpts scMdl
      val () = check ("FlatZinc optional scheduling + diffn optimal makespan = 8",
        #status scSol = S.Optimal
        andalso approxOpt (1.0e~9, #objectiveValue scSol, 8.0)
        andalso F.checkSolution (scMdl, #values scSol) = NONE)
    in
      ()
    end

  val tests =
    Test.describe "math/cpsat/bop-flatzinc"
      [Test.it "bop-knapsack-negated-lits-and-proto" testBopKnapsackAndProto,
       Test.it "flatzinc-core-annotations-format-and-io" testFlatZincCoreAndFormatting,
       Test.it "flatzinc-ortools-mznlib-globals-and-sets" testFlatZincGlobalsAndSets]
end

structure BopFlatZincTestsMain =
  Main (struct val name = "math/cpsat/bop-flatzinc" val tests = BopFlatZincTests.tests end)
val () = BopFlatZincTestsMain.main ()
