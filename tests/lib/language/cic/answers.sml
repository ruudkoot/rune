(* libraries: test/unit test/property collections *)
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

  (* The parts of the names of the two tests after this. The numbers are about
     2^29, from where a number is kept by its digits, and there is a string of
     the same digits for each. "costarring" and "liquid" have one hash. *)
  val numbers =
    let fun near k = let val n = IntInf.<< (IntInf.fromInt 1, k) in [IntInf.- (n, IntInf.fromInt 1), n] end
    in map IntInf.fromInt [0, 1] @ List.concat (map near [0w29, 0w30, 0w58, 0w62, 0w63, 0w100])
    end
  val parts =
    Vector.fromList
      (map (fn i => Names.Num (Names.anonymous, i)) numbers
       @ map (fn s => Names.Str (Names.anonymous, s)) (["", "a", "b", "ab", "a\000", "costarring", "liquid"] @ map IntInf.toString numbers))

  fun named (t, n, part) =
    case part of
      Names.Str (_, s) => Names.str (t, n, s)
    | Names.Num (_, i) => Names.num (t, n, i)
    | Names.Anonymous => n

  (* What `named` should have made of it. *)
  fun after (n, part) =
    case part of
      Names.Str (_, s) => Names.Str (n, s)
    | Names.Num (_, i) => Names.Num (n, i)
    | Names.Anonymous => Names.Anonymous

  (* Each number is a name before and a part. The model is the list of the views
     in the order they were made, searched from its start. *)
  val names'model =
    Test.property "names are what a list of them says" (fn () =>
      Prop.forAllGen (Gen.resize 120 (Gen.list (Gen.pair (Gen.intRange (0, 7), Gen.intRange (0, 999)))),
                      Show.list (Show.pair (Show.int, Show.int)))
         (fn steps =>
            let
              val t = Names.new ()
              val model = ref [Names.Anonymous]
              fun find v = List.find (fn (_, w) => w = v) (ListPair.zip (List.tabulate (length (!model), fn i => i), !model))
              fun step (n, k) =
                let
                  val before' = Names.nth (t, n mod Names.size t)
                  val part = Vector.sub (parts, k mod Vector.length parts)
                  val expected = after (before', part)
                  val made = Names.number (named (t, before', part))
                in
                  case find expected of
                    SOME (i, _) => made = i
                  | NONE => (model := !model @ [expected]; made = length (!model) - 1)
                end
            in
              Prop.holds
                (List.all step steps
                 andalso Names.size t = length (!model)
                 andalso ListPair.all (fn (i, v) => Names.view (t, Names.nth (t, i)) = v)
                           (List.tabulate (length (!model), fn i => i), !model))
            end))

  val names'many =
    Test.it "many names" (fn () =>
      let
        val t = Names.new ()
        val n = 40000
        fun name i = Names.num (t, Names.str (t, Names.anonymous, "n" ^ Int.toString (i div 4)), IntInf.fromInt (i mod 4))
        val made = Vector.tabulate (n, name)
      in
        eqInt ("each is there once", 1 + n + n div 4, fn () => Names.size t);
        Expect.that ("and found again", Vector.all (fn i => name i = Vector.sub (made, i)) (Vector.tabulate (n, fn i => i)));
        eqInt ("none came in", 1 + n + n div 4, fn () => Names.size t);
        Expect.that ("the two strings do have one hash", Hash.string "costarring" = Hash.string "liquid");
        eq ("the last", "n9999.3", fn () => Names.toString (t, Vector.sub (made, n - 1)))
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

  val json =
    Test.it "a report for programs" (fn () =>
      (eq ("accepted",
           "{\"verdict\":\"accepted\",\"exitCode\":0,\"files\":[\"a.vo\",\"b.vo\"],\"rules\":\"Rocq X\",\"reasons\":[],"
           ^ "\"counts\":{\"theorems\":12,\"axioms\":3},\"axioms\":[\"a\",\"b\"],\"native\":[],\"unchecked\":[]}",
           fn () => CheckReport.json
                      {verdict = Verdict.Accepted, files = ["a.vo", "b.vo"], rules = "Rocq X", reasons = [],
                       counts = [("theorems", 12), ("axioms", 3)], axioms = ["a", "b"], native = [], unchecked = []});
       eq ("out of resources, with what a string may not have as it is",
           "{\"verdict\":\"out of resources\",\"exitCode\":3,\"files\":[],\"rules\":\"\",\"reasons\":["
           ^ "{\"declaration\":\"\206\177.\\\"x\\\\y\\\"\",\"why\":\"a\\u000Ab\\u0000\\u001F\127\"},{\"declaration\":null,\"why\":\"c\"}],"
           ^ "\"counts\":{},\"axioms\":[],\"native\":[\"Nat.add\"],\"unchecked\":[\"all\"]}",
           fn () => CheckReport.json
                      {verdict = Verdict.OutOfResources, files = [], rules = "",
                       reasons = [{declaration = SOME "\206\177.\"x\\y\"", why = "a\nb\000\031\127"},
                                  {declaration = NONE, why = "c"}],
                       counts = [], axioms = [], native = ["Nat.add"], unchecked = ["all"]})))

  val pins =
    Test.it "pins" (fn () =>
      eqLines ("what --version prints",
               ["Lean 4.38.0-rc1, export formats 3.1.0 and 3.2.0", "Rocq 9.3.1, .vo files of version 90301"],
               fn () => Pins.lines))

  val suite = Test.describe "language/cic/answers" [names, names'model, names'many, verdicts, report, json, pins]
end

structure AnswersMain = Main (struct val name = "language/cic/answers" val tests = AnswersTest.suite end)
val () = AnswersMain.main ()
