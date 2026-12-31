(* libraries: test/unit collections math/cpsat math/cpsat/io compat/ortools/flatzinc *)
(* Compatibility facade test suite for `lib/compat/ortools/flatzinc` (`OrToolsFlatZinc`). *)
structure OrToolsFlatZincCompatTest =
struct
  structure OF = OrToolsFlatZinc

  val check = Expect.that

  fun approxOpt (tol : real, opt : real option, want : real) : bool =
    case opt of
      SOME a => Real.isFinite a andalso Real.abs (a - want) <= tol
    | NONE => false

  val strictOpts : OF.options = {
    presolve = true,
    symmetry = true,
    probing = true,
    useLp = true,
    useCuts = true,
    maxCutRounds = 4,
    searchBranching = CpSolver.AutomaticSearch,
    enumerateAllSolutions = false,
    maxSolutions = NONE,
    fillTightenedDomains = false,
    randomSeed = 0w11,
    limits = CpSatLimits.strict
  }

  fun writeTextFile (path : string, text : string) : unit =
    let
      val out = TextIO.openOut path
      val () = (TextIO.output (out, text); TextIO.closeOut out)
        handle ex => (TextIO.closeOut out handle _ => (); raise ex)
    in () end

  fun testFlatZincFacade () : unit =
    let
      val src = String.concatWith "\n" [
        "% Simple Latin-row optimization FlatZinc 2.0 test",
        "var 1..4: x :: output_var;",
        "var 1..4: y :: output_var;",
        "var 1..4: z :: output_var;",
        "var 3..12: obj :: output_var;",
        "constraint fzn_all_different_int([x, y, z]);",
        "constraint int_lin_eq([1, 1, 1, -1], [x, y, z, obj], 0);",
        "constraint int_lt(x, y);",
        "solve maximize obj;"
      ]
      val mdl = OF.parse CpSatLimits.strict src
      val sol = OF.solve strictOpts mdl
      (* Max sum of 3 distinct in 1..4 is 2 + 3 + 4 = 9 *)
      val () = check ("OrToolsFlatZinc solve optimal = 9.0 & AST-checked",
        #status sol = CpSolver.Optimal
        andalso approxOpt (1.0e~9, #objectiveValue sol, 9.0)
        andalso OF.checkSolution (mdl, #values sol) = NONE)

      val formatted = OF.formatSolution (mdl, sol)
      val () = check ("OrToolsFlatZinc formatSolution emits obj = 9 and separators",
        String.isSubstring "obj = 9;\n" formatted
        andalso String.isSubstring "----------\n" formatted
        andalso String.isSubstring "==========\n" formatted)

      val solStr = OF.solveString strictOpts src
      val () = check ("OrToolsFlatZinc.solveString matches solve",
        #status solStr = CpSolver.Optimal andalso approxOpt (1.0e~9, #objectiveValue solStr, 9.0))

      (* File-based parseFile & solveFile *)
      val path = "/tmp/rune-ortools-fzn-compat.fzn"
      val () = writeTextFile (path, src)
      val fMdl = OF.parseFile CpSatLimits.strict path
      val fSol = OF.solveFile strictOpts path
      val () = check ("OrToolsFlatZinc parseFile & solveFile succeed",
        #status fSol = CpSolver.Optimal
        andalso approxOpt (1.0e~9, #objectiveValue fSol, 9.0)
        andalso OF.checkSolution (fMdl, #values fSol) = NONE)
      val () = (OS.FileSys.remove path handle OS.SysErr _ => ())

      (* UNSAT check *)
      val unsatSrc = "var 1..2: a; constraint int_lt(a, 1); solve satisfy;"
      val uMdl = OF.parse CpSatLimits.strict unsatSrc
      val uSol = OF.solve strictOpts uMdl
      val () = check ("OrToolsFlatZinc detects UNSAT",
        #status uSol = CpSolver.Infeasible
        andalso OF.formatSolution (uMdl, uSol) = "=====UNSATISFIABLE=====\n")
    in
      ()
    end

  val tests =
    Test.describe "compat/ortools/flatzinc"
      [Test.it "flatzinc-parse-solve-check-format-and-file" testFlatZincFacade]
end

structure OrToolsFlatZincCompatTestMain =
  Main (struct val name = "compat/ortools/flatzinc" val tests = OrToolsFlatZincCompatTest.tests end)
val () = OrToolsFlatZincCompatTestMain.main ()
