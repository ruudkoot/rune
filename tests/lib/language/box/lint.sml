(* libraries: test/unit collections *)
(* The lint of Box against rules.box: for every rule a program that it accepts
   and one that it refuses, by the whole text of the breach. Every program there
   is also written as text and read back. *)
structure BoxLintTest =
struct
  val path = "tests/lib/language/box/rules.box"

  fun lines () =
    let
      val file = TextIO.openIn path
      fun go ls = case TextIO.inputLine file of NONE => List.rev ls | SOME l => go (l :: ls)
    in go [] before TextIO.closeIn file
    end

  (* The cases of the file: the words after `;;` and the text up to the next. *)
  val cases =
    let
      fun add (l, cases) =
        if String.isPrefix ";; " l then (String.substring (l, 3, String.size l - 4), []) :: cases
        else (case cases of (head, ls) :: rest => (head, l :: ls) :: rest | [] => [])
    in List.rev (map (fn (head, ls) => (head, String.concat (List.rev ls))) (List.foldl add [] (lines ())))
    end

  val prelude = case cases of ("prelude", text) :: _ => text | _ => raise Fail "rules.box starts with no prelude"

  datatype verdict = Accepts | Refuses of string

  fun caseOf (head, text) =
    case String.tokens Char.isSpace head of
      [rule, "accepts"] => (rule, Accepts, text)
    | rule :: "refuses:" :: _ =>
        (rule, Refuses (String.extract (head, String.size rule + String.size " refuses: ", NONE)), text)
    | _ => raise Fail ("a case of rules.box is headed " ^ head)

  val cases = map caseOf (tl cases)

  fun judge p =
    case BoxLint.breaches p of
      [] => "accepted"
    | b :: _ => BoxLint.describe b

  fun check (rule, verdict, text) =
    let val p = BoxText.parse (prelude ^ text)
    in
      Expect.eq (fn s => s) (text, case verdict of Accepts => "accepted" | Refuses why => why, fn () => judge p);
      Expect.that (rule ^ ", written and read: " ^ text, BoxText.parse (BoxText.show p) = p)
    end

  fun ofRule (rule, _) =
    Test.it rule (fn () =>
      let
        val mine = List.filter (fn (r, _, _) => r = rule) cases
        fun some f = List.exists (fn (_, v, _) => f v) mine
      in
        Expect.that ("a program that it accepts", some (fn Accepts => true | _ => false));
        Expect.that ("a breach of its name", some (fn Refuses why => String.isPrefix ("[" ^ rule ^ "]") why | _ => false));
        List.app check mine
      end)

  val suite =
    Test.describe "language/box/lint"
      (map ofRule BoxLint.rules
       @ [Test.it "every case is of a rule" (fn () =>
            List.app (fn (rule, _, _) => Expect.that (rule, List.exists (fn (r, _) => r = rule) BoxLint.rules)) cases),
          Test.it "the first breach of each declaration" (fn () =>
            Expect.eq (String.concatWith "\n")
              ("three declarations, two of them wrong",
               ["[define] in b: it is declared of the type Bool, and is of the type Nat",
                "[scope] in main: the variable 1 is not bound here"],
               fn () =>
                 map BoxLint.describe
                   (BoxLint.breaches
                      (BoxText.parse (prelude ^ "(define a : Nat (number Nat 1)) (define b : Bool @a) (define c : Nat @a) (main x.1)"))))),
          Test.it "check raises the first" (fn () =>
            Expect.raises ("a breach", fn BoxLint.Error s => String.isPrefix "[const] in main" s | _ => false,
                           fn () => BoxLint.check (BoxText.parse "(main @none)")))])
end

structure BoxLintMain = Main (struct val name = "language/box/lint" val tests = BoxLintTest.suite end)
val () = BoxLintMain.main ()
