(* libraries: test/unit *)
(* Which files are exports of Lean (lib/language/lean, LEAN_EXPORT). *)
structure LeanExportTest =
struct
  fun is (what, answer, start) = Expect.that (what, LeanExport.recognise start = answer)

  val suite =
    Test.describe "language/lean/export"
      [Test.it "recognise" (fn () =>
         (is ("the exporter's first line", true, "{\"meta\":{\"exporter\":{\"name\":\"lean4export\"");
          is ("blanks before it", true, "\n {");
          is ("an empty file", false, "");
          is ("blanks alone", false, "  \n");
          is ("an array", false, "[{}]");
          is ("a .vo", false, "Coq!\000\001\096\188")))]
end

structure LeanExportMain = Main (struct val name = "language/lean/export" val tests = LeanExportTest.suite end)
val () = LeanExportMain.main ()
