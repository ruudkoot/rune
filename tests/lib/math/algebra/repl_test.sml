(* libraries: test/unit rational random collections math/algebra *)
(* Unit tests for MathAlgebraRepl: print_options, setPrintOptions/getPrintOptions,
   and prettyZnRing/prettyZnElem/prettyFiniteField/prettyFiniteFieldElt. *)
structure MathAlgebraReplTest =
struct
  fun render (p : Compiler.pretty) : string =
    let
      val parts = ref ([] : string list)
      val () = Compiler.prettyPrint (fn s => parts := s :: !parts, 80) p
    in
      String.concat (List.rev (!parts))
    end

  fun testAlgebraRepl () =
    let
      val saved = MathAlgebraRepl.getPrintOptions ()
      val r = Zn.make (IntInf.fromInt 13)
      val x = Zn.ofInt (r, IntInf.fromInt 5)
      val f = FiniteField.init (IntInf.fromInt 5, 2)
      val g = FiniteField.gen f
    in
      Expect.that ("default-varName", #varName MathAlgebraRepl.defaultOptions = "a");
      Expect.that ("default-showModWrapper", not (#showModWrapper MathAlgebraRepl.defaultOptions));
      Expect.eq (fn s => s) ("depth-0-zn", "...", fn () => render (MathAlgebraRepl.prettyZnElem 0 () x));
      Expect.eq (fn s => s) ("depth-0-ff", "...", fn () => render (MathAlgebraRepl.prettyFiniteFieldElt 0 () g));
      Expect.eq (fn s => s) ("zn-ring", "Z/13Z", fn () => render (MathAlgebraRepl.prettyZnRing 10 () r));
      Expect.eq (fn s => s) ("zn-elem", "5", fn () => render (MathAlgebraRepl.prettyZnElem 10 () x));
      Expect.eq (fn s => s) ("ff-field", "F_{5^2}", fn () => render (MathAlgebraRepl.prettyFiniteField 10 () f));
      Expect.eq (fn s => s) ("ff-elt", "a", fn () => render (MathAlgebraRepl.prettyFiniteFieldElt 10 () g));
      MathAlgebraRepl.setPrintOptions {varName = "t", showModWrapper = true};
      Expect.eq (fn s => s) ("zn-wrapped", "Mod(5)", fn () => render (MathAlgebraRepl.prettyZnElem 10 () x));
      Expect.eq (fn s => s) ("ff-elt-var-t", "t", fn () => render (MathAlgebraRepl.prettyFiniteFieldElt 10 () g));
      MathAlgebraRepl.installPrinters ();
      MathAlgebraRepl.setPrintOptions saved
    end

  val tests =
    Test.describe "math/algebra/repl"
      [Test.it "pretty-and-options" testAlgebraRepl]
end

structure MathAlgebraReplTestMain =
  Main (struct val name = "math/algebra/repl" val tests = MathAlgebraReplTest.tests end)
val () = MathAlgebraReplTestMain.main ()
