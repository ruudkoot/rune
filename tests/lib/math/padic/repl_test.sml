(* libraries: test/unit rational math/algebra math/nt math/poly math/padic *)
(* Unit tests for MathPadicRepl: print_options, setPrintOptions/getPrintOptions,
   prime-agnostic summary and prime-expanded Padic.toString output. *)
structure MathPadicReplTest =
struct
  fun render (p : Compiler.pretty) : string =
    let
      val parts = ref ([] : string list)
      val () = Compiler.prettyPrint (fn s => parts := s :: !parts, 80) p
    in
      String.concat (List.rev (!parts))
    end

  fun testPadicRepl () =
    let
      val saved = MathPadicRepl.getPrintOptions ()
      val f5 = Padic.makeField (IntInf.fromInt 5)
      val x = Padic.fromInt (f5, IntInf.fromInt 17, 4)
      val z = Padic.zero (f5, 3)
    in
      Expect.that ("default-prime-none", #prime MathPadicRepl.defaultOptions = NONE);
      Expect.eq (fn s => s) ("depth-0-field", "...", fn () => render (MathPadicRepl.prettyPadicField 0 () f5));
      Expect.eq (fn s => s) ("depth-0-elem", "...", fn () => render (MathPadicRepl.prettyPadic 0 () x));
      Expect.eq (fn s => s) ("padic-field", "Q_5", fn () => render (MathPadicRepl.prettyPadicField 10 () f5));
      Expect.eq (fn s => s) ("padic-zero-summary", "O(p^3)", fn () => render (MathPadicRepl.prettyPadic 10 () z));
      Expect.eq (fn s => s) ("padic-nonzero-summary", "<padic O(p^4)>",
        fn () => render (MathPadicRepl.prettyPadic 10 () x));
      Expect.raises ("nonprime-rejected",
        fn MathError.Error {kind = MathError.NotPrime, ...} => true | _ => false,
        fn () => MathPadicRepl.setPrintOptions {prime = SOME (IntInf.fromInt 6)});
      MathPadicRepl.setPrintOptions {prime = SOME (IntInf.fromInt 5)};
      Expect.eq (fn s => s) ("padic-expanded", "2 + 3*5 + O(5^4)",
        fn () => render (MathPadicRepl.prettyPadic 10 () x));
      MathPadicRepl.installPrinters ();
      MathPadicRepl.setPrintOptions saved
    end

  val tests =
    Test.describe "math/padic/repl"
      [Test.it "pretty-and-options" testPadicRepl]
end

structure MathPadicReplTestMain =
  Main (struct val name = "math/padic/repl" val tests = MathPadicReplTest.tests end)
val () = MathPadicReplTestMain.main ()
