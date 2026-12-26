(* libraries: test/unit collections *)
(* Peregrine's files (lib/language/box, PEREGRINE_AST and PEREGRINE_BOX): Agda's
   programs in both kinds, which come back to the byte and give what Peregrine
   records of them (peregrine/PROVENANCE); what a term means in Box; programs of Box
   that go there and back (written.box); and what is refused, with its place. *)
structure PeregrineTest =
struct
  open PeregrineAst

  fun text s = s
  fun same (what, expected, actual) = Expect.eq text (what, expected, actual)

  fun readFile name =
    let val file = TextIO.openIn ("tests/lib/language/box/" ^ name)
    in TextIO.inputAll file before TextIO.closeIn file
    end

  (* ---- Values in few words ---- *)

  fun last name = List.last (String.fields (fn c => c = #".") name)

  fun elements v = Vector.foldr (op ::) [] v

  (* A number of a type with constructors by its constructors; a natural number stays
     one. *)
  fun spell (ty, n : IntInf.int) =
    let
      fun bits (1 : IntInf.int) = "xH"
        | bits n = "(" ^ (if n mod 2 = 1 then "xI " else "xO ") ^ bits (n div 2) ^ ")"
    in
      case (ty, IntInf.compare (n, 0)) of
        ("Int", LESS) => "(negSucc " ^ IntInf.toString (~n - 1) ^ ")"
      | ("Int", _) => "(ofNat " ^ IntInf.toString n ^ ")"
      | ("Positive", _) => bits n
      | ("N", GREATER) => "(Npos " ^ bits n ^ ")"
      | ("N", _) => "N0"
      | ("Z", LESS) => "(Zneg " ^ bits (~n) ^ ")"
      | ("Z", EQUAL) => "Z0"
      | ("Z", GREATER) => "(Zpos " ^ bits n ^ ")"
      | _ => IntInf.toString n
    end

  (* A value with numbers and lists written as such, whatever type they are of, and
     the other constructors without their modules. *)
  fun short v =
    let
      fun number (BoxEval.Cell {con, fields, ...}, n) =
            if List.exists (fn s => s = last con) ["suc", "succ", "S"] andalso Vector.length fields = 1 then
              number (Vector.sub (fields, 0), n + 1)
            else if List.exists (fn s => s = last con) ["zero", "O"] then SOME n
            else NONE
        | number _ = NONE
      fun list (BoxEval.Cell {con, fields, ...}, vs) =
            if List.exists (fn s => s = last con) ["cons", "_$8759_", "_$58$58_"] then
              let val vs' = elements fields
              in case List.rev vs' of tail :: v :: _ => list (tail, v :: vs) | _ => NONE
              end
            else if List.exists (fn s => s = last con) ["empty", "nil", "$91$93"] then SOME (List.rev vs)
            else NONE
        | list _ = NONE
    in
      case (number (v, 0), list (v, []), v) of
        (SOME n, _, _) => Int.toString n
      | (_, SOME vs, _) => "[" ^ String.concatWith ", " (map short vs) ^ "]"
      | (_, _, BoxEval.Cell {con, fields, ...}) =>
          if Vector.length fields = 0 then last con else "(" ^ String.concatWith " " (last con :: map short (elements fields)) ^ ")"
      | (_, _, BoxEval.Number {ty, value}) => spell (ty, value)
      | (_, _, v) => BoxEval.show v
    end

  fun run (p : Box.program) =
    case #main p of
      NONE => "no term"
    | SOME _ =>
        (case BoxEval.run (BoxEval.machine {program = p, externs = fn _ => fn _ => NONE, steps = SOME 10000000, depth = NONE}) of
           BoxEval.Value v => short v
         | BoxEval.Stop {place, reason, ...} => "stops in " ^ place ^ ": " ^ reason)

  fun accepted p = (BoxLint.check p; p)

  (* `p` as a file of the kind and back. *)
  fun again kind p =
    let
      val q = PeregrineBox.write kind p
      val q' = parse (print q)
    in Expect.that ("what is written is read back", q' = q); accepted (PeregrineBox.read q')
    end

  (* ---- Agda's programs ---- *)

  fun casts ({decls, main} : Box.program) =
    let
      fun add (e, n) = let val {plain, deep} = Box.casts e in n + plain + deep end
    in List.foldl (fn (Box.Define {body, ...}, n) => add (body, n) | (_, n) => n) (case main of SOME e => add (e, 0) | NONE => 0) decls
    end

  (* What Peregrine records of the program, and the casts in the untyped program and
     in the typed one: more of them would say that types are recovered less well.
     Agda's own types need them, where a function gives its empty argument as a list
     of another type (Map, Imports), or a type is computed (STLC, Equality). *)
  val programs =
    [("Demo", "[true, false, true, false, true]", 0, 0),
     ("Demo2", "[[true], [false]]", 4, 0),
     ("Equality", "2", 0, 15),
     ("Hello", "[72, 101, 108, 108, 111, 33]", 0, 7),
     ("Imports", "[6]", 12, 2),
     ("Irr", "[2, 1]", 0, 2),
     ("K", "<function>", 0, 0),
     ("Levels", "42", 3, 4),
     ("Map", "[2, 6, 10]", 0, 2),
     ("Mutual", "1", 0, 0),
     ("Nat", "3", 0, 0),
     ("OddEven", "true", 0, 0),
     ("PatternLambda", "false", 0, 0),
     ("Proj", "false", 0, 0),
     ("STLC", "2", 8, 16),
     ("With", "[true]", 0, 0)]

  fun file (name, result, wanted) =
    Test.it name (fn () =>
      let
        val content = readFile ("peregrine/" ^ name)
        val ast = parse content
        val p = accepted (PeregrineBox.read ast)
      in
        Expect.that ("it is written as it was", print ast ^ "\n" = content);
        same ("its value", result, fn () => run p);
        Expect.eq Int.toString ("its casts", wanted, fn () => casts p);
        same ("its value by an untyped file", result, fn () => run (again PeregrineBox.Untyped p));
        same ("its value by a typed file", result, fn () => run (again PeregrineBox.Typed p));
        Expect.that ("the text of Box", BoxText.parse (BoxText.show p) = p)
      end)

  val files =
    List.concat (map (fn (name, result, untyped, typed) =>
                        [file (name ^ ".ast", result, untyped), file (name ^ ".typed.ast", result, typed)]) programs)
    @ map (fn name => file (name ^ ".typed.ast", "no term", 0)) ["EtaCon", "Test", "Types"]

  (* ---- The syntax ---- *)

  fun is (what, answer, start) = Expect.that (what, recognise start = answer)

  val nat = {block = (File [], "Nat"), index = 0}

  (* Every form of a term and of a type, and strings with every byte. *)
  val everything =
    [Untyped ([], NONE),
     Untyped
       ([((Dot (Bound (["a", "b"], "F", 3), "M"), "c"), Constant NONE),
         ((File ["b", "a"], "d"), Constant (SOME (Rel 0))),
         ((File [], CharVector.tabulate (256, Char.chr)),
          Inductive {finite = CoFinite, params = 2,
                     bodies = [{name = "s", propositional = true, elimination = IntoSProp, constructors = [("n", 0), ("c", 2)],
                                projections = ["head", "tail"]}]})],
        SOME
          (App (Lambda (SOME "x", LetIn (NONE, Evar (1, [Box, Named "v"]), Const (File [], "d"))),
                Case {inductive = nat, params = 1, subject = Construct (nat, 1, [Construct (nat, 0, [])]),
                      branches = [([], Fix ([{name = SOME "f", body = Box, principal = 2}], 0)),
                                  ([NONE, SOME "y"], CoFix ([{name = NONE, body = Lazy (Force Box), principal = 0}], 0))]}))),
     Untyped
       ([], SOME (Array {default = Proj {inductive = nat, params = 2, field = 1, subject = Box},
                         elements = [String "a\"\\\n\t\r\000\127\200", Int 0, Int 4611686018427387903, Int ~4611686018427387904]})),
     Typed
       ([{name = (File [], "t"), deps = false,
          decl = Alias (SOME ([{name = SOME "A", logical = true, arity = false, sort = true}], TArr (TApp (TInd nat, TVar 0), TBox)))},
         {name = (File [], "o"), deps = true, decl = Alias NONE},
         {name = (File [], "k"), deps = true, decl = TypedConstant {params = [NONE, SOME "B"], ty = TConst (File [], "t"), body = SOME Box}},
         {name = (File [], "i"), deps = true,
          decl = TypedInductive
                   {finite = BiFinite, params = 0,
                    bodies = [{name = "i", propositional = false, elimination = IntoPropSProp, params = [],
                               constructors = [{name = "c", fields = [(SOME "a", TAny), (NONE, TBox)], arity = 2}], projections = [("p", TAny)]},
                              {name = "j", propositional = false, elimination = IntoSetPropSProp, params = [], constructors = [], projections = []}]}}],
        SOME Box)]

  val floats =
    [("S754_nan", 0.0 / 0.0), ("(S754_infinity true)", ~1.0 / 0.0), ("(S754_zero true)", ~0.0), ("(S754_zero false)", 0.0),
     ("(S754_finite false 4503599627370496 -52)", 1.0), ("(S754_finite true 6755399441055744 -51)", ~3.0),
     ("(S754_finite false 9007199254740991 971)", Real.maxFinite), ("(S754_finite false 1 -1074)", Real.minPos),
     ("(S754_finite false 4503599627370496 -1074)", Real.minNormalPos)]

  fun fails (wanted, text) = same (text, wanted, fn () => (ignore (parse text); "it is read") handle Error s => s)

  val syntax =
    [Test.it "recognise" (fn () =>
       (is ("untyped", true, "(Untyped () None)");
        is ("typed, with blanks", true, "\n( Typed\n(");
        is ("another word", false, "(Typedef ()");
        is ("no bracket", false, "Typed");
        is ("a bracket alone", false, "(");
        is ("an empty file", false, ""))),
     Test.it "every form" (fn () => List.app (fn p => Expect.that (print p, parse (print p) = p)) everything),
     Test.it "strings" (fn () =>
       (same ("written", "(Untyped () (Some (tVar \"\\\"\\\\\\n\\t\\r\\000\\127\200 \195\169\")))",
              fn () => print (Untyped ([], SOME (Named "\"\\\n\t\r\000\127\200 \195\169"))));
        Expect.that ("read by the byte's number", parse "(Untyped () (Some (tVar \"\\065\\\\066\\255\")))" = Untyped ([], SOME (Named "A\\066\255"))))),
     Test.it "floating-point numbers" (fn () =>
       List.app
         (fn (text, r) =>
            let val file = "(Untyped () (Some (tPrim (primFloat " ^ text ^ "))))"
            in
              (case parse file of
                 Untyped ([], SOME (Float w)) =>
                   Expect.that (text ^ " is read", Box.bitsOfReal (Box.realOfBits w) = Box.bitsOfReal r orelse Real.isNan (Box.realOfBits w) andalso Real.isNan r)
               | _ => Expect.fail text);
              same (text, file, fn () => print (parse file))
            end) floats),
     Test.it "what is no such file" (fn () =>
       (fails ("1:1: (Untyped ENV MAIN) or (Typed ENV MAIN) is expected", "(Untyped ())");
        fails ("1:10: a list is expected", "(Untyped None None)");
        fails ("2:3: a term is expected", "(Untyped () (Some\n  (tRelation 0)))");
        fails ("1:25: a natural number is expected", "(Untyped () (Some (tRel -1)))");
        fails ("1:25: a smaller number is expected", "(Untyped () (Some (tRel 99999999999999999999)))");
        fails ("1:25: a number is expected", "(Untyped () (Some (tRel 1x)))");
        fails ("1:35: an integer of 63 bits is expected", "(Untyped () (Some (tPrim (primInt 4611686018427387904))))");
        fails ("1:11: a pair is expected", "(Untyped ((((MPfile ()) \"a\"))) None)");
        fails ("1:13: None or (Some X) is expected", "(Untyped () tBox)")))]

  (* ---- What a term means ---- *)

  (* `bool`, `nat`, lists with a parameter, and a proposition with one constructor. *)
  val prelude =
    let
      fun block (name, params, constructors, propositional) =
        ((File ["m"], name),
         Inductive {finite = Finite, params = params,
                    bodies = [{name = name, propositional = propositional, elimination = IntoAny, constructors = constructors, projections = []}]})
    in
      [block ("bool", 0, [("true", 0), ("false", 0)], false), block ("nat", 0, [("O", 0), ("S", 1)], false),
       block ("list", 1, [("nil", 0), ("cons", 2)], false), block ("eq", 2, [("refl", 1)], true),
       block ("False", 0, [], true), block ("empty", 0, [], false),
       ((File ["m"], "stream"),
        Inductive {finite = CoFinite, params = 0,
                   bodies = [{name = "stream", propositional = false, elimination = IntoAny, constructors = [("more", 2)], projections = []}]}),
       ((File ["m"], "ghost"), Constant NONE)]
    end

  fun ind name = {block = (File ["m"], name), index = 0}
  fun apps (f, xs) = List.foldl (fn (x, f) => App (f, x)) f xs
  fun con (name, i, xs) = apps (Construct (ind name, i, []), xs)
  fun lam (x, t) = Lambda (SOME x, t)
  val yes = con ("bool", 0, [])
  val zero = con ("nat", 0, [])
  fun succ t = con ("nat", 1, [t])
  fun cons (x, t) = con ("list", 1, [Box, x, t])
  val none = con ("list", 0, [Box])
  fun case' (name, params, subject, branches) = Case {inductive = ind name, params = params, subject = subject, branches = branches}

  fun program t = Untyped (List.rev prelude, SOME t)

  fun words s = String.concatWith " " (String.tokens Char.isSpace s)

  (* The term as Box has it, its value, and that of what is written of it. *)
  fun meansBut (name, t, box, value, written) =
    Test.it name (fn () =>
      let val p = accepted (PeregrineBox.read (program t))
      in
        same ("the term", box, fn () => words (BoxText.showExp (valOf (#main p))));
        same ("its value", value, fn () => run p);
        same ("its value by a typed file", written, fn () => run (again PeregrineBox.Typed p) handle PeregrineBox.Error s => s)
      end)
  fun means (name, t, box, value) = meansBut (name, t, box, value, value)

  fun refuses (name, message, p) =
    Test.it name (fn () =>
      same ("the reason", message, fn () => (ignore (PeregrineBox.read p); "it is read") handle PeregrineBox.Error s => s))

  fun fn' body = Lambda (NONE, body)
  fun stream (x, t) = con ("stream", 0, [x, t])
  fun field (i, t) = Proj {inductive = ind "stream", params = 0, field = i, subject = t}
  val ones = CoFix ([{name = SOME "ones", body = stream (succ zero, Rel 0), principal = 0}], 0)
  (* a number matched, with the number before it as Rel 0 in the second branch *)
  fun natCase (subject, base, step) = case' ("nat", 0, subject, [([], base), ([SOME "m"], step)])
  (* the functions even and odd, of which odd is the nearer one inside *)
  val evenOdd =
    [{name = SOME "even", body = lam ("n", natCase (Rel 0, yes, App (Rel 2, Rel 0))), principal = 0},
     {name = SOME "odd", body = lam ("n", natCase (Rel 0, con ("bool", 1, []), App (Rel 3, Rel 0))), principal = 0}]
  val ghost = Const (File ["m"], "ghost")

  (* ---- Types that a file says ---- *)

  local
    fun name s = (File ["m"], s)
    fun ty s = TInd (ind s)
    fun apply (t, ts) = List.foldl (fn (u, t) => TApp (t, u)) t ts
    fun arrows (ts, t) = List.foldr TArr t ts
    val star = {name = SOME "A", logical = false, arity = true, sort = true}
    fun data (s, params, constructors) =
      {name = name s, deps = true,
       decl = TypedInductive
                {finite = Finite, params = 0,
                 bodies = [{name = s, propositional = false, elimination = IntoAny, params = List.tabulate (params, fn _ => star),
                            constructors = map (fn (c, ts, n) => {name = c, fields = map (fn t => (NONE, t)) ts, arity = n}) constructors,
                            projections = []}]}}
    fun constant (s, params, t, body) =
      {name = name s, deps = true, decl = TypedConstant {params = List.tabulate (params, fn i => SOME (String.str (Char.chr (65 + i)))), ty = t, body = body}}
    fun alias (s, params, t) = {name = name s, deps = true, decl = Alias (SOME (List.tabulate (params, fn _ => star), t))}
    fun list t = TApp (ty "list", t)

    val decls =
      [data ("nat", 0, [("O", [], 0), ("S", [ty "nat"], 1)]),
       data ("list", 1, [("nil", [], 0), ("cons", [TVar 0, list (TVar 0)], 2)]),
       (* the file says the types of two of its three fields *)
       data ("odd", 0, [("mk", [ty "nat", ty "nat"], 3)]),
       (* the parameter of a functor's type is of another kind than that of values *)
       data ("wrap", 2, [("w", [TApp (TVar 0, TVar 1), list (ty "list"), apply (ty "list", [ty "nat", ty "nat"])], 3)]),
       alias ("nats", 0, list (ty "nat")),
       alias ("fn", 2, TArr (TVar 0, TVar 1)),
       alias ("endless", 0, TArr (ty "nat", TConst (name "endless"))),
       {name = name "opaque", deps = true, decl = Alias NONE},
       constant ("id", 1, arrows ([TBox, TVar 0], TVar 0), SOME (Lambda (NONE, Lambda (SOME "x", Rel 0)))),
       constant ("const", 2, arrows ([TVar 0, TVar 1], TVar 0), SOME (lam ("x", lam ("y", Rel 1)))),
       constant ("wrong", 1, TArr (TVar 0, TVar 1), SOME (lam ("x", Rel 0))),
       constant ("aliases", 0, apply (TConst (name "fn"), [TConst (name "nats"), TConst (name "opaque")]), SOME (lam ("x", Box))),
       constant ("less", 0, TArr (TConst (name "fn"), TConst (name "endless")), NONE),
       (* a proposition that the file leaves out, since no term uses it *)
       constant ("rec", 0, arrows ([ty "nat", ty "Acc"], ty "nat"), SOME (lam ("x", lam ("a", Rel 1)))),
       constant ("one", 0, ty "nat", SOME (apps (Const (name "id"), [Const (name "nats"), con ("nat", 1, [con ("nat", 0, [])])]))),
       constant ("two", 0, list (ty "nat"),
                 SOME (con ("list", 1, [apps (Const (name "id"), [Box, con ("nat", 0, [])]),
                                        con ("list", 1, [apps (Const (name "const"), [con ("nat", 0, []), Box]), con ("list", 0, [])])])))]

    fun declared (s, text) =
      Test.it ("the type of " ^ s) (fn () =>
        let val {decls, ...} = accepted (PeregrineBox.read (Typed (List.rev decls, NONE)))
        in
          case List.find (fn d => Box.declName d = "m." ^ s) decls of
            SOME d => same (s, text, fn () => words (BoxText.showDecl d))
          | NONE => Expect.fail (s ^ " is not declared")
        end)
  in
    val declarations =
      [declared ("list", "(data m.list :t ('a) (m.nil :t) (m.cons :tvv 'a (m.list 'a)))"),
       declared ("odd", "(data m.odd : () (m.mk :vvv any any any))"),
       declared ("wrap", "(data m.wrap :tt ('a 'b) (m.w :ttvvv any (m.list any) (m.list m.nat)))"),
       declared ("id",
                 "(define m.id : (forall ('a) (-> box 'a 'a)) (fn ((type 'A.0)) (-> box 'A.0 'A.0) (fn ((_.0 box) (x.1 \
                 \'A.0)) 'A.0 x.1)))"),
       declared ("const",
                 "(define m.const : (forall ('a 'b) (-> 'a 'b 'a)) (fn ((type 'A.0) (type 'B.1)) (-> 'A.0 'B.1 'A.0) (fn \
                 \((x.0 'A.0) (y.1 'B.1)) 'A.0 x.0)))"),
       declared ("wrong",
                 "(define m.wrong : (forall ('a) (-> 'a any)) (fn ((type 'A.0)) (-> 'A.0 any) (cast-at-depth (-> 'A.0 'A.0) \
                 \(-> 'A.0 any) (fn ((x.0 'A.0)) 'A.0 x.0))))"),
       declared ("aliases",
                 "(define m.aliases : (-> (m.list m.nat) any) (cast-at-depth (-> (m.list m.nat) box) (-> (m.list m.nat) \
                 \any) (fn ((x.0 (m.list m.nat))) box box)))"),
       declared ("less", "(axiom m.less : (-> any m.nat any))"),
       declared ("rec", "(define m.rec : (-> m.nat any m.nat) (fn ((x.0 m.nat) (a.1 any)) m.nat x.0))"),
       declared ("one", "(define m.one : m.nat (@m.id (type m.nat) box (con m.S () (con m.O ()))))"),
       declared ("two",
                 "(define m.two : (m.list m.nat) (con m.cons (m.nat) (@m.id (type m.nat) box (con m.O ())) (con m.cons \
                 \(m.nat) (@m.const (type m.nat) (type box) (con m.O ()) box) (con m.nil (m.nat)))))")]
  end

  (* ---- Terms ---- *)

  val noCofix = "main: it is made with cofix, which Peregrine has not"

  val meaning =
    [means ("a match", case' ("bool", 0, yes, [([], zero), ([], succ zero)]),
            "(match (con m.true ()) m.nat (m.true () (con m.O ())) (m.false () (con m.S () (con m.O ()))))", "0"),
     means ("the fields of a match, the last the nearest", case' ("list", 1, cons (zero, cons (succ zero, none)), [([], none), ([SOME "t", SOME "h"], cons (Rel 1, Rel 0))]),
            "(match (con m.cons () (con m.O ()) (con m.cons () (con m.S () (con m.O ())) (con m.nil ()))) m.list \
            \(m.nil () (con m.nil ())) (m.cons ((h.0 m.nat) (t.1 m.list)) (con m.cons () h.0 t.1)))", "[0, 1]"),
     means ("a variable at two types", LetIn (SOME "id", lam ("x", Rel 0), cons (App (Rel 0, yes), cons (App (Rel 0, zero), none))),
            "(let ((id.1 (-> any any) (fn ((x.0 any)) any x.0))) (con m.cons () (id.1 (cast m.bool any (con \
            \m.true ()))) (con m.cons () (id.1 (cast m.nat any (con m.O ()))) (con m.nil ()))))", "[true, 0]"),
     means ("a match on what may be anything",
            LetIn (SOME "id", lam ("x", Rel 0), natCase (App (Rel 0, succ zero), App (Rel 0, yes), Rel 0)),
            "(let ((id.1 (-> any any) (fn ((x.0 any)) any x.0))) (match (cast any m.nat (id.1 (cast m.nat any \
            \(con m.S () (con m.O ()))))) any (m.O () (id.1 (cast m.bool any (con m.true ())))) (m.S ((m.2 \
            \m.nat)) (cast m.nat any m.2))))", "0"),
     means ("a function applied to itself", App (App (lam ("x", App (Rel 0, Rel 0)), lam ("y", Rel 0)), zero),
            "((cast any (-> m.nat any) ((fn ((x.0 (-> any any))) any (x.0 (cast (-> any any) any x.0))) (fn ((y.1 \
            \any)) any y.1))) (con m.O ()))", "0"),
     means ("a constructor as a function", App (App (lam ("f", lam ("x", App (Rel 1, App (Rel 1, Rel 0)))), Construct (ind "nat", 1, [])), zero),
            "((fn ((f.0 (-> m.nat m.nat)) (x.1 m.nat)) m.nat (f.0 (f.0 x.1))) (fn ((_.2 m.nat)) m.nat (con m.S () \
            \_.2)) (con m.O ()))", "2"),
     means ("a constructor with some of its arguments", App (LetIn (NONE, con ("list", 1, [Box, App (lam ("x", Rel 0), zero)]), Rel 0), none),
            "((let ((_.2 (-> m.list m.list) (let ((_.3 m.nat ((fn ((x.0 m.nat)) m.nat x.0) (con m.O ())))) (fn \
            \((_.1 m.list)) m.list (con m.cons () _.3 _.1))))) _.2) (con m.nil ()))", "[0]"),
     means ("a constructor without the parameters of its type", apps (LetIn (NONE, Construct (ind "list", 1, []), Rel 0), [Box, zero, none]),
            "((let ((_.3 (-> box m.nat m.list m.list) (fn ((_.0 box) (_.1 m.nat) (_.2 m.list)) m.list (con m.cons \
            \() _.1 _.2)))) _.3) box (con m.O ()) (con m.nil ()))", "[0]"),
     means ("a constructor with its arguments inside", Construct (ind "list", 1, [Box, Construct (ind "nat", 0, []), Construct (ind "list", 0, [Box])]),
            "(con m.cons () (con m.O ()) (con m.nil ()))", "[0]"),
     means ("what is left of a proof is called", apps (Box, [zero, yes]),
            "box", "box"),
     means ("what it is given is computed", apps (Box, [zero, ghost]),
            "(let ((_.0 any @m.ghost)) box)", "stops in main: it uses the axiom m.ghost, which nothing makes"),
     means ("a function of a proof", App (lam ("p", App (Rel 0, zero)), Box),
            "((fn ((p.0 (-> m.nat any))) any (p.0 (con m.O ()))) (cast any (-> m.nat any) (cast box any box)))", "box"),
     means ("a proof in a let", LetIn (SOME "p", Box, App (fn' (cons (Rel 1, none)), Rel 0)),
            "((fn ((_.0 box)) m.list (con m.cons () box (con m.nil ()))) box)", "[box]"),
     means ("a match on a proof", case' ("eq", 2, Box, [([SOME "x"], cons (Rel 0, none))]),
            "(con m.cons () box (con m.nil ()))", "[box]"),
     means ("a proof is computed before what it is matched for", case' ("eq", 2, ghost, [([SOME "x"], zero)]),
            "(let ((_.0 any @m.ghost)) (con m.O ()))", "stops in main: it uses the axiom m.ghost, which nothing makes"),
     meansBut ("a match on the proof of what is false", case' ("False", 0, Box, []),
               "(unreachable any)", "stops in main: it comes to a place that no run comes to", "box"),
     means ("a match on an empty type", case' ("empty", 0, App (fn' (Rel 0), Box), []),
            "(match ((fn ((_.0 m.empty)) m.empty _.0) (cast any m.empty (cast box any box))) any)", "stops in main: a match is on what is left of a proof or of a type"),
     means ("a branch that cannot be taken", natCase (succ zero, Box, Rel 0),
            "(match (con m.S () (con m.O ())) m.nat (m.O () (cast any m.nat (cast box any box))) (m.S ((m.0 \
            \m.nat)) m.0))", "0"),
     means ("functions of a fixpoint, the last the nearest", App (Fix (evenOdd, 0), succ (succ (succ zero))),
            "((fix ((even.1 ((n.0 m.nat)) m.bool (match n.0 m.bool (m.O () (con m.true ())) (m.S ((m.4 m.nat)) \
            \(odd.3 m.4)))) (odd.3 ((n.2 m.nat)) m.bool (match n.2 m.bool (m.O () (con m.false ())) (m.S ((m.5 \
            \m.nat)) (even.1 m.5))))) even.1) (con m.S () (con m.S () (con m.S () (con m.O ())))))", "false"),
     meansBut ("a stream, and its fields", cons (field (0, field (1, ones)), none),
               "(con m.cons () (field m.more 0 (field m.more 1 (cofix ((ones.0 () m.stream (con m.more () (con m.S \
               \() (con m.O ())) ones.0))) ones.0))) (con m.nil ()))", "[1]", noCofix),
     meansBut ("a corecursive function",
               field (0, field (1, App (CoFix ([{name = SOME "from", body = lam ("n", stream (Rel 0, App (Rel 1, succ (Rel 0)))), principal = 0}], 0), zero))),
               "(field m.more 0 (field m.more 1 ((cofix ((from.1 ((n.0 m.nat)) m.stream (con m.more () n.0 (from.1 \
               \(con m.S () n.0))))) from.1) (con m.O ()))))", "1", noCofix),
     means ("a lazy value", LetIn (SOME "l", Lazy (succ zero), Force (Rel 0)),
            "(let ((l.0 (lazy m.nat) (delay (con m.S () (con m.O ()))))) (force l.0))", "1"),
     means ("a lazy value at two types", LetIn (SOME "id", lam ("x", Rel 0), cons (App (Rel 0, yes), cons (Force (App (Rel 0, Lazy zero)), none))),
            "(let ((id.1 (-> any any) (fn ((x.0 any)) any x.0))) (con m.cons () (id.1 (cast m.bool any (con \
            \m.true ()))) (con m.cons () (force (cast any (lazy any) (id.1 (cast (lazy m.nat) any (delay (con m.O \
            \())))))) (con m.nil ()))))", "[true, 0]"),
     means ("numbers, strings and arrays of the machine",
            Array {default = Array {default = Int 0, elements = []}, elements = [Array {default = Int 1, elements = [Int ~5, Int 7]}]},
            "(array (array (array int63)) ((array (array int63) ((number int63 -5) (number int63 7)) (number \
            \int63 1))) (array (array int63) () (number int63 0)))", "[[-5 7]]"),
     means ("a floating-point number and a string", cons (Float (Box.bitsOfReal 0.5), cons (String "a\"b", none)),
            "(con m.cons () (cast float64 any (real float64 0.5)) (con m.cons () (cast string any (text string \
            \\"a\\\"b\")) (con m.nil ())))", "[0.5, \"a\\\"b\"]")]

  val refusals =
    let fun main (what, message, t) = refuses (what, "main: " ^ message, program t)
    in
      [main ("a variable outside", "nothing binds the variable 1", lam ("x", Rel 1)),
       main ("a constant that is not there", "the constant m.nobody is not declared before it is used", Const (File ["m"], "nobody")),
       main ("a type that is not there", "the inductive type nat is not declared", Construct ({block = (File [], "nat"), index = 0}, 0, [])),
       main ("a type of a block that is not there", "the block of m.nat has no type of the number 1",
             Construct ({block = (File ["m"], "nat"), index = 1}, 0, [])),
       main ("a constructor that is not there", "m.nat has no constructor of the number 2", con ("nat", 2, [])),
       main ("a branch too few", "a match on m.nat has 1 branches, and the type 2 constructors", case' ("nat", 0, zero, [([], zero)])),
       main ("a branch with another number of fields", "the branch of m.S binds 0 fields of 1", case' ("nat", 0, zero, [([], zero), ([], zero)])),
       main ("a field of a type of two constructors", "a field of m.nat is asked, which has 2 constructors",
             Proj {inductive = ind "nat", params = 0, field = 0, subject = zero}),
       main ("a field that is not there", "m.more has no field of the number 2", field (2, ones)),
       main ("a fixpoint of a value", "x in a fixpoint is no function", Fix ([{name = SOME "x", body = succ (Rel 0), principal = 0}], 0)),
       main ("a function of a fixpoint that is not there", "a fixpoint has no function of the number 2", Fix (evenOdd, 2)),
       main ("a cofixpoint of an inductive type", "x in a cofixpoint gives a value of which nothing says that it is coinductive",
             CoFix ([{name = SOME "x", body = succ (Rel 0), principal = 0}], 0)),
       main ("a hole", "the term has a hole", Evar (0, [])),
       main ("a free variable", "the term has the free variable v", Named "v"),
       refuses ("the constant that is wrong", "m.a: nothing binds the variable 0",
                Untyped ([((File ["m"], "a"), Constant (SOME (Rel 0)))], NONE)),
       refuses ("a type declared twice", "m.t is declared twice",
                let val t = ((File ["m"], "t"), Inductive {finite = Finite, params = 0, bodies = []}) in Untyped ([t, t], NONE) end),
       refuses ("a type of more parameters than there can be", "m.t has 500000000 arguments, and at most 10000 are read",
                Untyped ([((File ["m"], "t"), Inductive {finite = Finite, params = 500000000, bodies = []})], NONE)),
       refuses ("a constructor of more fields than there can be", "m.t: c has 10001 arguments, and at most 10000 are read",
                Untyped ([((File ["m"], "t"),
                           Inductive {finite = Finite, params = 0,
                                      bodies = [{name = "t", propositional = false, elimination = IntoAny, constructors = [("c", 10001)],
                                                 projections = []}]})], NONE)),
       refuses ("a constant declared twice", "m.a is declared twice",
                Untyped ([((File ["m"], "a"), Constant (SOME Box)), ((File ["m"], "a"), Constant NONE)], NONE)),
       refuses ("a constant before the one that it names", "m.a: the constant m.b is not declared before it is used",
                Untyped ([((File ["m"], "b"), Constant (SOME Box)), ((File ["m"], "a"), Constant (SOME (Const (File ["m"], "b"))))], NONE))]
    end
end

(* The cases of written.box. *)
structure WrittenTest =
struct
  open PeregrineTest

  val cases =
    let
      fun add (l, cases) =
        if String.isPrefix ";; " l then (String.extract (l, 3, NONE), []) :: cases
        else (case cases of (head, ls) :: rest => (head, l :: ls) :: rest | [] => [])
    in
      List.rev (map (fn (head, ls) => (head, String.concatWith "\n" (List.rev ls)))
                  (List.foldl add [] (String.fields (fn c => c = #"\n") (readFile "written.box"))))
    end

  val prelude = case cases of ("prelude", text) :: _ => text | _ => raise Fail "written.box starts with no prelude"

  fun case' (head, text) =
    let
      fun split word =
        let val (name, rest) = Substring.position word (Substring.full head)
        in if Substring.isEmpty rest then NONE else SOME (Substring.string name, Substring.string (Substring.triml (String.size word) rest))
        end
    in
      case (split " gives: ", split " refused: ") of
        (SOME (name, value), _) =>
          Test.it name (fn () =>
            let val p = accepted (BoxText.parse (prelude ^ text))
            in
              same ("its value", value, fn () => run p);
              same ("its value by an untyped file", value, fn () => run (again PeregrineBox.Untyped p));
              same ("its value by a typed file", value, fn () => run (again PeregrineBox.Typed p))
            end)
      | (_, SOME (name, reason)) =>
          Test.it name (fn () =>
            let
              val p = accepted (BoxText.parse (prelude ^ text))
              fun refused kind = (ignore (PeregrineBox.write kind p); "it is written") handle PeregrineBox.Error s => s
            in same ("untyped", reason, fn () => refused PeregrineBox.Untyped); same ("typed", reason, fn () => refused PeregrineBox.Typed)
            end)
      | _ => raise Fail ("a case of written.box is headed " ^ head)
    end

  val tests = map case' (tl cases)
end

structure PeregrineMain =
  Main (struct
    val name = "language/box/peregrine"
    val tests = Test.describe "language/box/peregrine" (PeregrineTest.files @ PeregrineTest.syntax @ PeregrineTest.declarations @ PeregrineTest.meaning @ PeregrineTest.refusals
                                                  @ WrittenTest.tests)
  end)
val () = PeregrineMain.main ()
