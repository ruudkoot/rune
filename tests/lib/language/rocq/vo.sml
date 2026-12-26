(* libraries: test/unit *)
(* The header of a .vo (lib/language/rocq, ROCQ_VO). *)
structure RocqVoTest =
struct
  val eq = Expect.eq (fn NONE => "none" | SOME v => Int.toString v)

  fun version (what, answer, start) = eq (what, answer, fn () => RocqVo.version start)

  val suite =
    Test.describe "language/rocq/vo"
      [Test.it "version" (fn () =>
         (* 90301 = 1 * 65536 + 96 * 256 + 189 *)
         (version ("Rocq 9.3.1's", SOME 90301, "Coq!\000\001\096\189\000\000");
          version ("Rocq 9.3.0's", SOME 90300, "Coq!\000\001\096\188\000\000");
          version ("the highest byte first", SOME 16777216, "Coq!\001\000\000\000");
          version ("a header cut short", NONE, "Coq!\000\001\096");
          version ("another magic word", NONE, "Coq?\000\001\096\188");
          version ("nothing", NONE, "");
          Expect.that ("a short header is still a .vo's", RocqVo.recognise "Coq!");
          Expect.that ("less is not", not (RocqVo.recognise "Coq"));
          Expect.that ("the release of a number",
                       map RocqVo.release [90301, 90300, 81900] = ["9.3.1", "9.3.0", "8.19.0"])))]
end

structure RocqVoMain = Main (struct val name = "language/rocq/vo" val tests = RocqVoTest.suite end)
val () = RocqVoMain.main ()
