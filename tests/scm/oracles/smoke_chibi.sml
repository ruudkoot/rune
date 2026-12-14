(* libraries: test/unit *)
(* Smoke probe for optional strict R7RS-small differential oracle: chibi-scheme
   (gated by Test.requires ["chibi-scheme"] in ScmChecks). *)
structure ScmOraclesSmokeChibi =
struct
  val check = Expect.that

  fun testChibiVsGuile () : unit =
    let
      val dir = ScmOracle.mkTempDir "scm_smoke_chibi"
      val file = "tests/scm/oracles/smoke_r7rs.scm"
    in
      (let
        val guile = ScmOracle.runFile (ScmOracle.GuileR7rs, file, dir, 30)
        val chibi = ScmOracle.runFile (ScmOracle.ChibiR7rs, file, dir, 30)
      in
        ScmOracle.assertAgree ("r7rs-chibi-vs-guile", [
          (ScmOracle.GuileR7rs, guile),
          (ScmOracle.ChibiR7rs, chibi)
        ])
      end)
      before ScmOracle.rmTree dir
    end

  fun testChibiStrictCyclesAndUnicode () : unit =
    let
      val dir = ScmOracle.mkTempDir "scm_smoke_chibi_cyc"
      val file = "tests/scm/oracles/smoke_r7rs_chibi.scm"
    in
      (let
        val chibi = ScmOracle.runFile (ScmOracle.ChibiR7rs, file, dir, 30)
      in
        check ("r7rs-chibi-cyclic:exits 0", #ok chibi);
        Expect.eq (fn s => s) ("r7rs-chibi-cyclic:output", "#(#t \"strasse\" 5)", fn () => ScmOracle.trim (#stdout chibi))
      end)
      before ScmOracle.rmTree dir
    end

  val tests =
    Test.describe "scm/oracles/smoke/chibi" [
      Test.it "r7rs-chibi-vs-guile" testChibiVsGuile,
      Test.it "r7rs-chibi-cycles-and-unicode" testChibiStrictCyclesAndUnicode
    ]
end

structure ScmOraclesSmokeChibiMain =
  Main (struct val name = "scm/oracles/smoke/chibi" val tests = ScmOraclesSmokeChibi.tests end)
val () = ScmOraclesSmokeChibiMain.main ()
