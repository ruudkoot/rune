(* libraries: test/unit rational random math/algebra math/nt math/poly math/realinf math/linalg *)
(* Unit tests for MathLinalgRepl: print_options, setPrintOptions/getPrintOptions,
   IntMat.t and RatMat.t single-line, multi-line, and truncated formatting. *)
structure MathLinalgReplTest =
struct
  fun render (p : Compiler.pretty) : string =
    let
      val parts = ref ([] : string list)
      val () = Compiler.prettyPrint (fn s => parts := s :: !parts, 80) p
    in
      String.concat (List.rev (!parts))
    end

  fun testLinalgRepl () =
    let
      val saved = MathLinalgRepl.getPrintOptions ()
      val im = IntMat.fromRows (Vector.fromList [
        Vector.fromList (List.map IntInf.fromInt [1, 2]),
        Vector.fromList (List.map IntInf.fromInt [3, 4])
      ])
      val rm = RatMat.hilbert 2
      val wide = IntMat.fromRows (Vector.fromList [
        Vector.fromList (List.map IntInf.fromInt [100000, 200000, 300000]),
        Vector.fromList (List.map IntInf.fromInt [400000, 500000, 600000])
      ])
      val big = IntMat.identity 10
    in
      Expect.that ("default-maxRows", #maxRows MathLinalgRepl.defaultOptions = 8);
      Expect.eq (fn s => s) ("depth-0-im", "...", fn () => render (MathLinalgRepl.prettyIntMat 0 () im));
      Expect.eq (fn s => s) ("depth-0-rm", "...", fn () => render (MathLinalgRepl.prettyRatMat 0 () rm));
      Expect.eq (fn s => s) ("intmat-2x2", "[1, 2; 3, 4]",
        fn () => render (MathLinalgRepl.prettyIntMat 10 () im));
      Expect.eq (fn s => s) ("ratmat-hilbert2", "[1, 1/2; 1/2, 1/3]",
        fn () => render (MathLinalgRepl.prettyRatMat 10 () rm));
      Expect.that ("big-truncated",
        String.isSubstring "(10x10)" (render (MathLinalgRepl.prettyIntMat 10 () big)));
      MathLinalgRepl.setPrintOptions {maxRows = 2, maxCols = 3, lineWidth = 20};
      Expect.that ("multiline-wrap",
        String.isSubstring "\n" (render (MathLinalgRepl.prettyIntMat 10 () wide)));
      MathLinalgRepl.installPrinters ();
      MathLinalgRepl.setPrintOptions saved
    end

  val tests =
    Test.describe "math/linalg/repl"
      [Test.it "pretty-and-options" testLinalgRepl]
end

structure MathLinalgReplTestMain =
  Main (struct val name = "math/linalg/repl" val tests = MathLinalgReplTest.tests end)
val () = MathLinalgReplTestMain.main ()
