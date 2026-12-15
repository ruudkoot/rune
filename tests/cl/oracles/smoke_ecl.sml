(* libraries: test/unit *)
(* Smoke probe for optional third ANSI Common Lisp differential oracle: ecl
   (gated by Test.requires ["ecl"] in ClChecks). *)
structure ClOraclesSmokeEcl =
struct
  val check = Expect.that

  fun testEclCore () : unit =
    let
      val dir = ClOracle.mkTempDir "cl_smoke_ecl_core"
      val file = "tests/cl/oracles/smoke_core.lisp"
    in
      (let
        val sbcl = ClOracle.runFile (ClOracle.Sbcl, file, dir, 30)
        val clisp = ClOracle.runFile (ClOracle.ClispAnsi, file, dir, 30)
        val ecl = ClOracle.runFile (ClOracle.Ecl, file, dir, 30)
      in
        ClOracle.assertAgree ("cl-ecl-core-smoke", [
          (ClOracle.Sbcl, sbcl),
          (ClOracle.ClispAnsi, clisp),
          (ClOracle.Ecl, ecl)
        ])
      end)
      before ClOracle.rmTree dir
    end

  fun testEclClosAndConditions () : unit =
    let
      val dir = ClOracle.mkTempDir "cl_smoke_ecl_clos"
      val file = "tests/cl/oracles/smoke_clos_cond.lisp"
    in
      (let
        val sbcl = ClOracle.runFile (ClOracle.Sbcl, file, dir, 30)
        val clisp = ClOracle.runFile (ClOracle.ClispAnsi, file, dir, 30)
        val ecl = ClOracle.runFile (ClOracle.Ecl, file, dir, 30)
      in
        ClOracle.assertAgree ("cl-ecl-clos-smoke", [
          (ClOracle.Sbcl, sbcl),
          (ClOracle.ClispAnsi, clisp),
          (ClOracle.Ecl, ecl)
        ])
      end)
      before ClOracle.rmTree dir
    end

  fun testEclErrorExit () : unit =
    let
      val errRes = ClOracle.runSource (ClOracle.Ecl, "(error \"smoke-error\")\n", 30)
    in
      check ("cl-ecl-error-exit:non-zero", not (#ok errRes))
    end

  val tests =
    Test.describe "cl/oracles/smoke/ecl" [
      Test.it "core" testEclCore,
      Test.it "clos-and-conditions" testEclClosAndConditions,
      Test.it "error-exit" testEclErrorExit
    ]
end

structure ClOraclesSmokeEclMain =
  Main (struct val name = "cl/oracles/smoke/ecl" val tests = ClOraclesSmokeEcl.tests end)
val () = ClOraclesSmokeEclMain.main ()
