(* libraries: test/unit collections sexpr *)
(* What programs of Box mean, by its evaluator (BoxEval, BoxPrims): the cases of
   runs.box, each of which the lint accepts and the text gives back; and what the
   bounds of a machine do, what an extern may answer and how a value is asked for. *)
structure BoxEvalTest =
struct
  val path = "tests/lib/language/box/runs.box"

  fun lines () =
    let
      val file = TextIO.openIn path
      fun go ls = case TextIO.inputLine file of NONE => List.rev ls | SOME l => go (l :: ls)
    in go [] before TextIO.closeIn file
    end

  val cases =
    let
      fun add (l, cases) =
        if String.isPrefix ";; " l then (String.substring (l, 3, String.size l - 4), []) :: cases
        else (case cases of (head, ls) :: rest => (head, l :: ls) :: rest | [] => [])
    in List.rev (map (fn (head, ls) => (head, String.concat (List.rev ls))) (List.foldl add [] (lines ())))
    end

  val prelude = case cases of ("prelude", text) :: _ => text | _ => raise Fail "runs.box starts with no prelude"

  fun machine (print, steps, depth) p =
    BoxEval.machine {program = p, externs = BoxPrims.externs {print = print, args = ["one", "two"]}, steps = steps, depth = depth}

  fun ends (BoxEval.Value v) = "gives: " ^ BoxEval.show v
    | ends (BoxEval.Stop {place, reason, ...}) = "stops in " ^ place ^ ": " ^ reason

  fun read text =
    let val p = BoxText.parse (prelude ^ text)
    in
      BoxLint.check p;
      Expect.that ("written and read back", BoxText.parse (BoxText.show p) = p);
      p
    end

  fun run text = BoxEval.run (machine (fn _ => (), NONE, NONE) (read text))

  (* Where `word` starts in `s`. *)
  fun split word s =
    let val (before', after) = Substring.position word (Substring.full s)
    in if Substring.isEmpty after then NONE else SOME (Substring.string before', Substring.string (Substring.triml 1 after))
    end

  fun case' (head, text) =
    let
      fun one [] = raise Fail ("a case of runs.box is headed " ^ head)
        | one (word :: words) =
            (case split word head of
               SOME (name, expected) => (name, expected)
             | NONE => one words)
      val (name, expected) = one [" gives: ", " prints: ", " stops in "]
    in
      Test.it name (fn () =>
        let
          val printed = ref []
          val out = BoxEval.run (machine (fn s => printed := s :: !printed, NONE, NONE) (read text))
          fun quoted s = let val buf = CharBuf.new 64 in Sexpr.pushEscapedString (buf, s); CharBuf.toString buf end
        in
          Expect.eq (fn s => s)
            ("the end", expected, fn () =>
               if String.isPrefix "prints: " expected then
                 (case out of BoxEval.Value _ => "prints: " ^ quoted (String.concat (List.rev (!printed))) | _ => ends out)
               else ends out)
        end)
    end

  fun eq (what, expected, text) = Expect.eq (fn s => s) (what, expected, fn () => ends (run text))

  val more =
    [Test.it "millions of steps" (fn () =>
       eq ("two million calls", "gives: 1999999000000",
           "(define go :vv (-> Nat Nat Nat) (fix ((go.1 ((n.2 Nat) (s.3 Nat)) Nat"
           ^ " (match n.2 Nat (zero () s.3) (succ ((m.4 Nat)) (go.1 m.4 (@add s.3 m.4)))))) go.1))"
           ^ "(main (@go (number Nat 2000000) (number Nat 0)))")),
     Test.it "the bounds of a machine" (fn () =>
       let
         val p = read "(define loop :v (-> Nat Nat) (fn ((n.1 Nat)) Nat (@loop n.1)))\
                      \(define deep :v (-> Nat Nat) (fn ((n.1 Nat)) Nat (@add (number Nat 1) (@deep n.1))))"
         fun with' (steps, depth) c =
           ends (BoxEval.evaluate (machine (fn _ => (), steps, depth) p) (BoxText.parseExp ("(@" ^ c ^ " (number Nat 0))")))
       in
         Expect.eq (fn s => s) ("steps", "stops in loop: the steps that it was given are over", fn () => with' (SOME 1000, NONE) "loop");
         Expect.eq (fn s => s) ("depth", "stops in deep: more than 1000 terms wait for a value", fn () => with' (NONE, SOME 1000) "deep")
       end),
     Test.it "the trace of a stop" (fn () =>
       case run ("(define f :v (-> Nat Nat) (fn ((n.1 Nat)) Nat (@add (number Nat 1) (@g n.1))))"
                 ^ "(define g :v (-> Nat Nat) (fn ((n.1 Nat)) Nat (match (@h n.1) Nat (zero () n.1) (else n.1))))"
                 ^ "(define h :v (-> Nat Nat) (fn ((n.1 Nat)) Nat (unreachable Nat)))"
                 ^ "(main (@add (@f (number Nat 1)) (number Nat 2)))") of
         BoxEval.Stop {place, trace, ...} => Expect.eq (String.concatWith " < ") ("the places", ["h", "g", "f", "main"], fn () => place :: trace)
       | BoxEval.Value _ => Expect.fail "it does not stop"),
     Test.it "an extern that calls a function" (fn () =>
       let
         open BoxEval
         (* the sum of f 0, f 1, ... below n *)
         fun sum m {symbol = "sum", ty} =
               SOME {arity = 2, run = fn vs =>
                 (case vs of
                    [Number {value = n, ...}, f] =>
                      let
                        fun go (i, s) =
                          if i = n then Return (BoxPrims.number m (BoxPrims.result m 2 ty) s)
                          else Call (f, [Number {ty = "Nat", value = i}], fn Number {value, ...} => go (i + 1, s + value)
                                                                        | v => Refuse ("no number: " ^ show v))
                      in go (0, 0)
                      end
                  | _ => Refuse "it is given something else")}
           | sum m e = BoxPrims.externs {print = fn _ => (), args = []} m e
         val p = read "(extern total :vv (-> Nat (-> Nat Nat) Nat) \"sum\") (main (@total (number Nat 100000) (@mul (number Nat 2))))"
       in
         Expect.eq (fn s => s) ("the sum", "gives: 9999900000", fn () => ends (run (machine {program = p, externs = sum, steps = NONE, depth = NONE})))
       end),
     Test.it "force" (fn () =>
       let
         val p = read "(define from :v (-> Nat (Stream Nat)) (cofix ((from.1 ((n.2 Nat)) (Stream Nat) (con more (Nat) n.2 (from.1 (con succ () n.2))))) from.1))\
                      \(main (@from (number Nat 1)))"
         val m = machine (fn _ => (), NONE, NONE) p
       in
         case BoxEval.run m of
           BoxEval.Value v =>
             (Expect.eq (fn s => s) ("not asked for", "<later>", fn () => BoxEval.show v);
              Expect.eq (fn s => s) ("its start", "gives: (more 1 (more 2 (more 3 <later>)))", fn () => ends (BoxEval.force m 6 v)))
         | _ => Expect.fail "it stops"
       end),
     Test.it "values made from outside" (fn () =>
       let
         val m = machine (fn _ => (), NONE, NONE) (read "")
         val nat = BoxText.parseType "Nat"
         fun fails f = (ignore (f ()); false) handle Fail _ => true
         val number = BoxPrims.number m nat
         val list = BoxPrims.list m (BoxText.parseType "(List Nat)") (map number [1, 2])
       in
         Expect.eq (fn s => s) ("a list", "(cons 1 (cons 2 nil))", fn () => BoxEval.show list);
         Expect.eq Int.toString ("and back", 2, fn () => List.length (BoxPrims.ofList list));
         Expect.eq (fn s => s) ("a constructor of a number", "8", fn () => BoxEval.show (BoxEval.construct m ("succ", [number 7])));
         Expect.eq (fn s => s) ("true", "true", fn () => BoxEval.show (BoxPrims.truth m (BoxText.parseType "Bool") true));
         Expect.eq (fn s => s) ("nothing", "unit box", fn () =>
           BoxEval.show (BoxPrims.nothing m (BoxText.parseType "Unit")) ^ " " ^ BoxEval.show (BoxPrims.nothing m Box.TBox));
         Expect.that ("no constructor", fails (fn () => BoxEval.construct m ("none", [])));
         Expect.that ("a constructor without its field", fails (fn () => BoxEval.construct m ("succ", [])));
         Expect.that ("a number of a type that has none", fails (fn () => BoxPrims.number m (BoxText.parseType "Bool") 1));
         Expect.that ("a truth of a type that has none", fails (fn () => BoxPrims.truth m nat true));
         Expect.that ("a list of a type that has none", fails (fn () => BoxPrims.list m nat []));
         Expect.that ("no program", fails (fn () => BoxEval.run m))
       end),
     Test.it "each symbol of the table is there" (fn () =>
       let
         val m = machine (fn _ => (), NONE, NONE) (read "")
         val find = BoxPrims.externs {print = fn _ => (), args = []} m
       in
         List.app (fn s => Expect.that (s, Option.isSome (find {symbol = s, ty = Box.TAny}))) BoxPrims.symbols;
         Expect.that ("another is not", not (Option.isSome (find {symbol = "number.none", ty = Box.TAny})))
       end)]

  val suite = Test.describe "language/box/eval" [Test.describe "runs" (map case' (tl cases)), Test.describe "more" more]
end

structure BoxEvalMain = Main (struct val name = "language/box/eval" val tests = BoxEvalTest.suite end)
val () = BoxEvalMain.main ()
