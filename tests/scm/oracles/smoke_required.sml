(* libraries: test/unit *)
(* Smoke probes for the 4 required Scheme differential oracles (M3):
   chezscheme 9.5.8, plt-r5rs, plt-r6rs (Racket 8.10), and guile 3.0.9. *)
structure ScmOraclesSmokeRequired =
struct
  val check = Expect.that

  fun testR5rs () : unit =
    let
      val dir = ScmOracle.mkTempDir "scm_smoke_r5"
      val file = "tests/scm/oracles/smoke_r5rs.scm"
    in
      (let
        val chez = ScmOracle.runFile (ScmOracle.ChezR5rs, file, dir, 30)
        val plt = ScmOracle.runFile (ScmOracle.PltR5rs, file, dir, 30)
        val guile = ScmOracle.runFile (ScmOracle.GuileR5rs, file, dir, 30)
      in
        ScmOracle.assertAgree ("r5rs-smoke", [
          (ScmOracle.ChezR5rs, chez),
          (ScmOracle.PltR5rs, plt),
          (ScmOracle.GuileR5rs, guile)
        ]);
        check ("r5rs-smoke:contains expected values",
               String.isSubstring "3628800 1180591620717411303424" (#stdout plt)
               andalso String.isSubstring "in body out" (#stdout plt))
      end)
      before ScmOracle.rmTree dir
    end

  fun testR6rs () : unit =
    let
      val dir = ScmOracle.mkTempDir "scm_smoke_r6"
      val file = "tests/scm/oracles/smoke_r6rs.scm"
    in
      (let
        val chez = ScmOracle.runFile (ScmOracle.ChezR6rs, file, dir, 30)
        val plt = ScmOracle.runFile (ScmOracle.PltR6rs, file, dir, 30)
        val guile = ScmOracle.runFile (ScmOracle.GuileR6rs, file, dir, 30)
      in
        ScmOracle.assertAgree ("r6rs-smoke", [
          (ScmOracle.ChezR6rs, chez),
          (ScmOracle.PltR6rs, plt),
          (ScmOracle.GuileR6rs, guile)
        ]);
        check ("r6rs-smoke:contains expected vector and fold",
               String.isSubstring "#(1/3 255 #t #f)" (#stdout plt)
               andalso String.isSubstring "6" (#stdout plt))
      end)
      before ScmOracle.rmTree dir
    end

  fun testR6rsPhasingDivergence () : unit =
    let
      val dir = ScmOracle.mkTempDir "scm_smoke_phase"
      val file = "tests/scm/oracles/smoke_r6rs_phase.scm"
    in
      (let
        val chez = ScmOracle.runFile (ScmOracle.ChezR6rs, file, dir, 30)
        val guile = ScmOracle.runFile (ScmOracle.GuileR6rs, file, dir, 30)
        val plt = ScmOracle.runFile (ScmOracle.PltR6rs, file, dir, 30)
      in
        check ("r6rs-phasing:chez implicit succeeds", #ok chez andalso ScmOracle.trim (#stdout chez) = "42");
        check ("r6rs-phasing:guile implicit succeeds", #ok guile andalso ScmOracle.trim (#stdout guile) = "42");
        check ("r6rs-phasing:plt-r6rs explicit rejects", not (#ok plt))
      end)
      before ScmOracle.rmTree dir
    end

  fun testR7rsGuile () : unit =
    let
      val dir = ScmOracle.mkTempDir "scm_smoke_r7g"
      val file = "tests/scm/oracles/smoke_r7rs.scm"
    in
      (let
        val guile = ScmOracle.runFile (ScmOracle.GuileR7rs, file, dir, 30)
      in
        check ("r7rs-guile-smoke:exits 0", #ok guile);
        Expect.eq (fn s => s) ("r7rs-guile-smoke:output", "#(-3 2 4 3 \"strasse\" #f)", fn () => ScmOracle.trim (#stdout guile))
      end)
      before ScmOracle.rmTree dir
    end

  val tests =
    Test.describe "scm/oracles/smoke/required" [
      Test.it "r5rs" testR5rs,
      Test.it "r6rs" testR6rs,
      Test.it "r6rs-phasing-divergence" testR6rsPhasingDivergence,
      Test.it "r7rs-guile" testR7rsGuile
    ]
end

structure ScmOraclesSmokeRequiredMain =
  Main (struct val name = "scm/oracles/smoke/required" val tests = ScmOraclesSmokeRequired.tests end)
val () = ScmOraclesSmokeRequiredMain.main ()
