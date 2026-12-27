(* libraries: test/unit rational math/algebra math/nt math/realinf math/poly *)
(* Unit tests for MathPolyRepl: print_options, setPrintOptions/getPrintOptions,
   IntPoly.t and RatPoly.t formatting and degree summarization. *)
structure MathPolyReplTest =
struct
  fun render (p : Compiler.pretty) : string =
    let
      val parts = ref ([] : string list)
      val () = Compiler.prettyPrint (fn s => parts := s :: !parts, 80) p
    in
      String.concat (List.rev (!parts))
    end

  fun testPolyRepl () =
    let
      val saved = MathPolyRepl.getPrintOptions ()
      val ip = IntPoly.fromCoeffs (Vector.fromList (List.map IntInf.fromInt [1, ~2, 3]))
      val rp = RatPoly.fromCoeffs (Vector.fromList [Rational.make (IntInf.fromInt 1, IntInf.fromInt 2), Rational.fromInt 1])
      val hi = IntPoly.pow (IntPoly.fromCoeffs (Vector.fromList (List.map IntInf.fromInt [1, 1])), 10)
    in
      Expect.that ("default-varName", #varName MathPolyRepl.defaultOptions = "x");
      Expect.eq (fn s => s) ("depth-0-ip", "...", fn () => render (MathPolyRepl.prettyIntPoly 0 () ip));
      Expect.eq (fn s => s) ("depth-0-rp", "...", fn () => render (MathPolyRepl.prettyRatPoly 0 () rp));
      Expect.eq (fn s => s) ("intpoly-default", "3*x^2 - 2*x + 1",
        fn () => render (MathPolyRepl.prettyIntPoly 10 () ip));
      Expect.eq (fn s => s) ("ratpoly-default", "x + 1/2",
        fn () => render (MathPolyRepl.prettyRatPoly 10 () rp));
      MathPolyRepl.setPrintOptions {varName = "z", maxDegree = 4};
      Expect.eq (fn s => s) ("intpoly-var-z", "3*z^2 - 2*z + 1",
        fn () => render (MathPolyRepl.prettyIntPoly 10 () ip));
      Expect.that ("high-deg-summary",
        String.isSubstring "IntPoly(deg=10" (render (MathPolyRepl.prettyIntPoly 10 () hi)));
      MathPolyRepl.installPrinters ();
      MathPolyRepl.setPrintOptions saved
    end

  val tests =
    Test.describe "math/poly/repl"
      [Test.it "pretty-and-options" testPolyRepl]
end

structure MathPolyReplTestMain =
  Main (struct val name = "math/poly/repl" val tests = MathPolyReplTest.tests end)
val () = MathPolyReplTestMain.main ()
