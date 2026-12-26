(* libraries: test/unit collections *)
(* What the kernels share beside the store (lib/language/cic): names, the
   verdicts and their exit codes, the frame of a report, the pins. *)
structure AnswersTest =
struct
  val eq = Expect.eq (fn x => x)
  val eqInt = Expect.eq Int.toString
  val eqLines = Expect.eq (String.concatWith "\n")

  val names =
    Test.it "names" (fn () =>
      let
        val t = Names.new ()
        val a = Names.anonymous
        fun str (n, s) = Names.str (t, n, s)
        fun num (n, i) = Names.num (t, n, IntInf.fromInt i)
        val nat = str (a, "Nat")
        val add = str (nat, "add")
        fun shows (n, text) = eq (text, text, fn () => Names.toString (t, n))
      in
        eqInt ("the anonymous name is 0", 0, fn () => Names.number a);
        eqInt ("the first is 1", 1, fn () => Names.number nat);
        Expect.that ("a name made twice is one", str (str (a, "Nat"), "add") = add);
        eqInt ("the table has three", 3, fn () => Names.size t);
        Expect.that ("nth", Names.nth (t, 2) = add);
        Expect.raises ("nth past the end", fn Subscript => true | _ => false, fn () => Names.nth (t, 3));
        Expect.that ("a number is no string of digits", num (nat, 1) <> str (nat, "1"));
        Expect.raises ("a number below 0", fn Domain => true | _ => false, fn () => num (nat, ~1));
        Expect.that ("view", case Names.view (t, add) of
                               Names.Str (n, s) => n = nat andalso s = "add"
                             | _ => false);
        shows (a, "[anonymous]");
        shows (add, "Nat.add");
        shows (num (str (num (str (a, "_private"), 0), "foo'"), 12), "_private.0.foo'.12");
        shows (str (nat, "1"), "Nat.\194\1711\194\187");
        shows (str (nat, "a b"), "Nat.\194\171a b\194\187");
        shows (str (nat, ""), "Nat.\194\171\194\187");
        shows (str (nat, "a.b"), "Nat.\194\171a.b\194\187");
        shows (str (a, "\206\177"), "\206\177")
      end)

  val verdicts =
    Test.it "verdicts" (fn () =>
      let
        fun stops (what, v, f) =
          Expect.raises (what, fn Verdict.Stop (w, why) => w = v andalso why = what | _ => false,
                         fn () => (f what; ()))
      in
        eqLines ("in words", ["accepted 0", "rejected 1", "declined 2", "out of resources 3"],
                 fn () => map (fn v => Verdict.toString v ^ " " ^ Int.toString (Verdict.exitCode v)) Verdict.all);
        Expect.that ("no answer is none of them",
                     not (List.exists (fn v => Verdict.exitCode v = Verdict.noAnswer) Verdict.all));
        stops ("reject", Verdict.Rejected, Verdict.reject);
        stops ("decline", Verdict.Declined, Verdict.decline);
        stops ("exhausted", Verdict.OutOfResources, Verdict.exhausted)
      end)

  val report =
    Test.it "report" (fn () =>
      (eqLines ("accepted",
                ["accepted",
                 "  files       a.ndjson",
                 "  rules       Lean X",
                 "  checked     12 theorems",
                 "              3 axioms",
                 "  axioms      propext",
                 "              Quot.sound",
                 "  native      none",
                 "  unchecked   none"],
                fn () => CheckReport.lines
                           {verdict = Verdict.Accepted, files = ["a.ndjson"], rules = "Lean X", reasons = [],
                            counts = [("theorems", 12), ("axioms", 3)], axioms = ["propext", "Quot.sound"],
                            native = [], unchecked = []});
       eqLines ("rejected",
                ["rejected",
                 "  files       a.vo",
                 "              b.vo",
                 "  rules       Rocq X",
                 "  because     b.foo: the types differ",
                 "  checked     1 constants"],
                fn () => CheckReport.lines
                           {verdict = Verdict.Rejected, files = ["a.vo", "b.vo"], rules = "Rocq X",
                            reasons = [{declaration = SOME "b.foo", why = "the types differ"}],
                            counts = [("constants", 1)], axioms = [], native = [], unchecked = []})))

  val pins =
    Test.it "pins" (fn () =>
      eqLines ("what --version prints",
               ["Lean 4.38.0-rc1, export formats 3.1.0 and 3.2.0", "Rocq 9.3.1, .vo files of version 90301"],
               fn () => Pins.lines))

  val suite = Test.describe "language/cic/answers" [names, verdicts, report, pins]
end

structure AnswersMain = Main (struct val name = "language/cic/answers" val tests = AnswersTest.suite end)
val () = AnswersMain.main ()
