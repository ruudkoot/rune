(* libraries: test/unit *)
(* Which files are Peregrine's (lib/language/box, PEREGRINE_AST). *)
structure PeregrineTest =
struct
  fun is (what, answer, start) = Expect.that (what, PeregrineAst.recognise start = answer)

  val suite =
    Test.describe "language/box/peregrine"
      [Test.it "recognise" (fn () =>
         (is ("untyped", true, "(Untyped () None)");
          is ("typed, with blanks", true, "\n( Typed\n(");
          is ("another word", false, "(Typedef ()");
          is ("no bracket", false, "Typed");
          is ("a bracket alone", false, "(");
          is ("an empty file", false, "")))]
end

structure PeregrineMain = Main (struct val name = "language/box/peregrine" val tests = PeregrineTest.suite end)
val () = PeregrineMain.main ()
