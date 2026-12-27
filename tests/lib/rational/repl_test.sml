(* libraries: test/unit rational *)
(* Unit tests for RationalRepl: print_options, setPrintOptions/getPrintOptions,
   depth truncation, and Compiler.prettyPrint formatting. *)
structure RationalReplTest =
struct
  fun render (p : Compiler.pretty) : string =
    let
      val parts = ref ([] : string list)
      val () = Compiler.prettyPrint (fn s => parts := s :: !parts, 80) p
    in
      String.concat (List.rev (!parts))
    end

  fun testRationalRepl () =
    let
      val saved = RationalRepl.getPrintOptions ()
      val rInt = Rational.fromInt 42
      val rFrac = Rational.make (IntInf.fromInt ~3, IntInf.fromInt 4)
      val big = Rational.make (IntInf.pow (IntInf.fromInt 10, 40), IntInf.fromInt 7)
    in
      Expect.that ("default-maxDigits", #maxDigits RationalRepl.defaultOptions = 0);
      Expect.that ("default-showUnitDen", not (#showUnitDen RationalRepl.defaultOptions));
      Expect.eq (fn s => s) ("depth-0", "...", fn () => render (RationalRepl.prettyRational 0 () rFrac));
      Expect.eq (fn s => s) ("frac-default", "-3/4", fn () => render (RationalRepl.prettyRational 10 () rFrac));
      Expect.eq (fn s => s) ("int-default", "42", fn () => render (RationalRepl.prettyRational 10 () rInt));
      RationalRepl.setPrintOptions {maxDigits = 16, showUnitDen = true};
      Expect.that ("getPrintOptions-updated",
        #showUnitDen (RationalRepl.getPrintOptions ())
        andalso #maxDigits (RationalRepl.getPrintOptions ()) = 16);
      Expect.eq (fn s => s) ("int-unit-den", "42/1", fn () => render (RationalRepl.prettyRational 10 () rInt));
      Expect.that ("big-truncated",
        String.isSubstring "..." (render (RationalRepl.prettyRational 10 () big)));
      RationalRepl.installPrinters ();
      RationalRepl.setPrintOptions saved
    end

  val tests =
    Test.describe "rational/repl"
      [Test.it "pretty-and-options" testRationalRepl]
end

structure RationalReplTestMain =
  Main (struct val name = "rational/repl" val tests = RationalReplTest.tests end)
val () = RationalReplTestMain.main ()
