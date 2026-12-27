(* libraries: test/unit rational random math/algebra math/realinf math/nt math/poly math/padic math/linalg compat/pari *)
(* Unit tests for PariRepl: print_options, setPrintOptions/getPrintOptions,
   depth truncation, and PariGen.t REPL formatting. *)
structure PariReplTest =
struct
  fun render (p : Compiler.pretty) : string =
    let
      val parts = ref ([] : string list)
      val () = Compiler.prettyPrint (fn s => parts := s :: !parts, 80) p
    in
      String.concat (List.rev (!parts))
    end

  fun testPariRepl () =
    let
      val saved = PariRepl.getPrintOptions ()
      val gFrac = PariGen.GFrac (Rational.make (IntInf.fromInt 3, IntInf.fromInt 7))
      val gPol = PariGen.GPol ("x", Vector.fromList [PariGen.GInt (IntInf.fromInt 1), PariGen.GInt (IntInf.fromInt 2)])
      val gVec = PariGen.GVec (Vector.tabulate (40, fn i => PariGen.GInt (IntInf.fromInt i)))
    in
      Expect.that ("default-bitPrec", #bitPrec PariRepl.defaultOptions = 128);
      Expect.eq (fn s => s) ("depth-0", "...", fn () => render (PariRepl.prettyPariGen 0 () gFrac));
      Expect.eq (fn s => s) ("frac", "3/7", fn () => render (PariRepl.prettyPariGen 10 () gFrac));
      Expect.eq (fn s => s) ("pol", "2*x + 1", fn () => render (PariRepl.prettyPariGen 10 () gPol));
      PariRepl.setPrintOptions {bitPrec = 64, seriesPrec = 8, maxChars = 24};
      Expect.that ("summarized-vec",
        String.isSuffix "..." (render (PariRepl.prettyPariGen 10 () gVec)));
      PariRepl.installPrinters ();
      PariRepl.setPrintOptions saved
    end

  val tests =
    Test.describe "compat/pari/repl"
      [Test.it "pretty-and-options" testPariRepl]
end

structure PariReplTestMain =
  Main (struct val name = "compat/pari/repl" val tests = PariReplTest.tests end)
val () = PariReplTestMain.main ()
