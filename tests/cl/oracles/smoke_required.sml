(* libraries: test/unit *)
(* Smoke probes for the required ANSI Common Lisp differential oracles (M1):
   sbcl 2.2.9 (--noinform --non-interactive) and clisp 2.49.93 (-ansi -q -norc). *)
structure ClOraclesSmokeRequired =
struct
  val check = Expect.that

  fun testCore () : unit =
    let
      val dir = ClOracle.mkTempDir "cl_smoke_core"
      val file = "tests/cl/oracles/smoke_core.lisp"
    in
      (let
        val sbcl = ClOracle.runFile (ClOracle.Sbcl, file, dir, 30)
        val clisp = ClOracle.runFile (ClOracle.ClispAnsi, file, dir, 30)
      in
        ClOracle.assertAgree ("cl-core-smoke", [
          (ClOracle.Sbcl, sbcl),
          (ClOracle.ClispAnsi, clisp)
        ]);
        check ("cl-core-smoke:contains expected values",
               String.isSubstring "T T T 3628800 1180591620717411303424 1/2 55 -3 2 1114112" (#stdout sbcl)
               andalso String.isSubstring "in body out" (#stdout sbcl))
      end)
      before ClOracle.rmTree dir
    end

  fun testClosAndConditions () : unit =
    let
      val dir = ClOracle.mkTempDir "cl_smoke_clos"
      val file = "tests/cl/oracles/smoke_clos_cond.lisp"
    in
      (let
        val sbcl = ClOracle.runFile (ClOracle.Sbcl, file, dir, 30)
        val clisp = ClOracle.runFile (ClOracle.ClispAnsi, file, dir, 30)
      in
        ClOracle.assertAgree ("cl-clos-cond-smoke", [
          (ClOracle.Sbcl, sbcl),
          (ClOracle.ClispAnsi, clisp)
        ]);
        Expect.eq (fn s => s) ("cl-clos-cond-smoke:output", "1 2 3 [blue:hex] 42",
                               fn () => ClOracle.trim (#stdout sbcl))
      end)
      before ClOracle.rmTree dir
    end

  fun testReadingsAndErrors () : unit =
    let
      val floatSrc = "(format t \"~S ~S ~S ~S~%\" (type-of 1.0s0) (type-of 1.0f0) (type-of 1.0d0) (type-of 1.0l0))\n"
      val sbclF = ClOracle.runSource (ClOracle.Sbcl, floatSrc, 30)
      val clispF = ClOracle.runSource (ClOracle.ClispAnsi, floatSrc, 30)
      val errSrc = "(error \"smoke-error\")\n"
      val sbclE = ClOracle.runSource (ClOracle.Sbcl, errSrc, 30)
      val clispE = ClOracle.runSource (ClOracle.ClispAnsi, errSrc, 30)
    in
      check ("cl-float-reading:sbcl 2 formats",
             #ok sbclF andalso ClOracle.trim (#stdout sbclF) = "SINGLE-FLOAT SINGLE-FLOAT DOUBLE-FLOAT DOUBLE-FLOAT");
      check ("cl-float-reading:clisp 4 formats",
             #ok clispF andalso ClOracle.trim (#stdout clispF) = "SHORT-FLOAT SINGLE-FLOAT DOUBLE-FLOAT LONG-FLOAT");
      check ("cl-error-exit:sbcl non-zero", not (#ok sbclE));
      check ("cl-error-exit:clisp non-zero", not (#ok clispE))
    end

  val tests =
    Test.describe "cl/oracles/smoke/required" [
      Test.it "core" testCore,
      Test.it "clos-and-conditions" testClosAndConditions,
      Test.it "readings-and-errors" testReadingsAndErrors
    ]
end

structure ClOraclesSmokeRequiredMain =
  Main (struct val name = "cl/oracles/smoke/required" val tests = ClOraclesSmokeRequired.tests end)
val () = ClOraclesSmokeRequiredMain.main ()
