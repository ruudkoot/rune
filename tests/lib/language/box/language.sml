(* libraries: test/unit collections *)
(* Box's terms walked, its types compared and taken apart, and its text: the
   names and the numbers that need care, and what is no text of a program. The
   lint's suite reads and writes many more. *)
structure BoxLanguageTest =
struct
  open Box

  val ty = BoxText.parseType
  val exp = BoxText.parseExp

  val env =
    BoxTypes.env
      (BoxText.parse
         ("(data Nat : () (view natural) (zero :) (succ :v Nat))"
          ^ "(data Prod :tt ('a 'b) (pair :ttvv 'a 'b))"
          ^ "(alias Id ('a) 'a) (alias Arrow ('a 'b) (-> 'a 'b)) (alias State ('s 'a) (-> 's (Prod 'a 's)))"
          ^ "(alias Poly ('a) (forall ('b) (-> 'b (State 'a 'b))))"
          ^ "(define id : (forall ('a) (-> 'a 'a)) (fn ((type 'a.1) (x.1 'a.1)) 'a.1 x.1))"))

  fun eqType (what, expected, f) = Expect.eq BoxText.showType (what, ty expected, f)
  fun eqExp (what, expected, f) = Expect.eq BoxText.showExp (what, exp expected, f)
  val yes = Expect.that
  fun no (what, b) = Expect.that (what, not b)
  val number = Expect.eq Int.toString

  (* ---- Text ---- *)

  fun roundType t = BoxText.parseType (BoxText.showType t) = t
  fun roundExp e = BoxText.parseExp (BoxText.showExp e) = e

  val names = ["any", "box", "lazy", "forall", "bound", "else", "type", "view", "coinductive", "a b", "", "3", "x.3", "'a",
               "(", "a;b", "\"q\"", "\\", "\n\t\127", "\206\177", "Nat.\194\171a b\194\187", "_private.X.0.f", "@x", "->", "*"]

  fun named s =
    [Var 3, Const s,
     Fn {params = [TypeParam {var = 1, name = s, kind = Star}, TypeParam {var = 2, name = s, kind = Arrow (Star, Star)},
                   ValueParam {var = 3, name = s, ty = TApp (TVar 2, TCon s)}],
         result = TCon s, body = App (Const s, [TypeArg (TVar 1), ValueArg (Var 3)])},
     Let {binder = {var = 1, name = s, ty = TCon s}, value = Const s, body = Var 1},
     Con {con = s, types = [TCon s], fields = [Const s]},
     Field {con = s, index = 0, subject = Const s},
     Match {subject = Const s, result = TCon s, default = NONE,
            branches = [{con = s, binders = [{var = 1, name = s, ty = TCon s}], body = Var 1}]},
     Match {subject = Const s, result = TCon s, default = SOME (Const s), branches = []},
     Fix {functions = [{var = 1, name = s, params = [ValueParam {var = 2, name = s, ty = TCon s}], result = TCon s, body = Var 2}],
          body = Var 1},
     Cofix {functions = [{var = 1, name = s, params = [], result = TCon s, body = Var 1}], body = Var 1}]

  fun declsOf s =
    [Data {name = s, params = [Star], mask = [Type, Erased], coinductive = true, view = SOME (Truth 1),
           constructors = [{name = s, mask = [Type, Erased, Value], fields = [TCon s]}]},
     Data {name = s, params = [], mask = [], coinductive = false, view = NONE, constructors = [{name = s, mask = [], fields = []}]},
     Alias {name = s, params = [Arrow (Star, Star)], body = TCon s},
     Abstract {name = s, params = [], mask = [], view = SOME (Fixed {bits = 8, signed = true})},
     Define {name = s, mask = [Value], ty = TCon s, body = Const s},
     Extern {name = s, mask = [], ty = TCon s, symbol = s},
     Axiom {name = s, mask = [], ty = TCon s}]

  fun refuses (what, text, message) =
    Expect.raises (what ^ ": " ^ text, fn BoxText.Error s => (if s = message then () else print ("got " ^ s ^ "\n"); s = message) | _ => false,
                   fn () => BoxText.parse text)

  val text =
    Test.describe "text"
      [Test.it "names that the text would take for something else" (fn () =>
         List.app
           (fn s =>
              (List.app (fn e => yes ("a term with the name \"" ^ String.toString s ^ "\": " ^ BoxText.showExp e, roundExp e)) (named s);
               let val p = {decls = declsOf s, main = SOME (Const s)}
               in yes ("declarations of the name \"" ^ String.toString s ^ "\"", BoxText.parse (BoxText.show p) = p)
               end))
           names),
       Test.it "types" (fn () =>
         (List.app (fn t => yes (BoxText.showType t, roundType t))
            [TBound 0, TBound ~1, TForall (Star, TBound 1), TForall (Star, TForall (Arrow (Star, Star), TApp (TBound 0, TBound 1))),
             TArrow (TArrow (TBox, TAny), TArrow (TBox, TAny)), TApp (TApp (TCon "P", TCon "Q"), TApp (TCon "R", TCon "S")),
             TLazy (TLazy TAny), TVar 0, TVar 12, TVar ~3,
             List.foldl (fn (_, t) => TForall (Star, t)) (TArrow (TBound 0, TBound 29)) (List.tabulate (30, fn i => i))];
          Expect.eq (fn s => s) ("the variables of foralls are lettered from outside", "(forall ('a 'b) (-> 'b (forall ('c) (-> 'a 'c))))",
                                 fn () => BoxText.showType (TForall (Star, TForall (Star, TArrow (TBound 0, TForall (Star, TArrow (TBound 2, TBound 0)))))));
          eqType ("they are read by any name, the nearest first", "(forall ('a 'b) (-> 'a 'b))",
                  fn () => ty "(forall ('x) (forall ('y) (-> 'x 'y)))");
          eqType ("and one hides another", "(forall ('a 'b) 'b)", fn () => ty "(forall ('x 'x) 'x)"))),
       Test.it "literals" (fn () =>
         List.app
           (fn l => yes (BoxText.showExp (Literal (l, TCon "T")), roundExp (Literal (l, TCon "T"))))
           ([Number 0, Number ~7, Number (IntInf.pow (10, 60)), Text "", Text "\"\\\n\r\t\001\127\255 end",
             Text (CharVector.tabulate (256, Char.chr))]
            @ map Real [0wx0, 0wx8000000000000000, 0wx1, 0wx3FF8000000000000, 0wx3FB999999999999A, 0wx7FEFFFFFFFFFFFFF,
                        0wx7FF0000000000000, 0wxFFF0000000000000, 0wx7FF8000000000000, 0wxFFF8000000000000, 0wx7FF0000000000001,
                        0wx7FFFFFFFFFFFFFFF, 0wx000FFFFFFFFFFFFF])),
       Test.it "bits of real numbers" (fn () =>
         List.app
           (fn (w, r) => yes (Real.toString r, Box.bitsOfReal r = w andalso Real.== (Box.realOfBits w, r)))
           [(0wx3FF0000000000000, 1.0), (0wxC008000000000000, ~3.0), (0wx3FB999999999999A, 0.1), (0wx7FF0000000000000, Real.posInf)]),
       Test.it "a long term" (fn () =>
         let
           fun cons (0, e) = e
             | cons (n, e) = cons (n - 1, Con {con = "cons", types = [TCon "Nat"], fields = [Literal (Number (IntInf.fromInt n), TCon "Nat"), e]})
           val e = cons (3000, Con {con = "nil", types = [TCon "Nat"], fields = []})
           fun lets 0 = Var 1
             | lets n = Let {binder = {var = n, name = "x", ty = TCon "Nat"}, value = Var (n + 1), body = lets (n - 1)}
         in yes ("a list of 3,000", roundExp e); yes ("3,000 bindings", roundExp (lets 3000))
         end),
       Test.it "what is no program" (fn () =>
         List.app refuses
           [("a bracket", "(data Nat : ()\n  (zero :)", "1:1: unterminated list"),
            ("a declaration", "\n  (dato Nat)", "2:3: a declaration is wanted here"),
            ("after main", "(main @x) (axiom x : Nat)", "1:1: a declaration is wanted here"),
            ("a mask", "(axiom x :vx Nat)", "1:10: a mask is wanted here"),
            ("a type", "(axiom x : (-> Nat))", "1:12: a type is wanted here"),
            ("a variable of no forall", "(axiom x : (-> 'a Nat))", "1:16: a type variable that nothing binds"),
            ("a variable without a number", "(main x)", "1:7: a variable is wanted here"),
            ("too few parts", "(main (let ((x.1 @y)) x.1))", "1:13: a variable, its type and its value is wanted here"),
            ("no form", "(main (lat @x @y))", "1:8: no form of a term starts so, or not with as many parts: lat"),
            ("a number", "(main (number Nat 1x))", "1:19: a number is wanted here"),
            ("a view", "(abstract T : () (view fixed))", "1:24: a view is wanted here")])]

  (* ---- Terms ---- *)

  val sample =
    exp ("(fix ((f.1 ((type 'a.1) (x.2 'a.1)) any"
         ^ " (let ((y.3 any (cast 'a.1 any x.2)) (z.4 (Prod any any) (con pair (any any) y.3 y.3)))"
         ^ " (match (cast-at-depth (Prod any any) (Prod Nat any) z.4) any (pair ((l.5 Nat) (r.6 any)) r.6) (else (unreachable any))))))"
         ^ " (f.1 (type Nat) (force (delay (field pair 0 (array (Vec Nat) (box) @c))))))")

  val terms =
    Test.describe "terms"
      [Test.it "size, casts and folds" (fn () =>
         (number ("size", 21, fn () => size sample);
          Expect.eq (fn {plain, deep} => Int.toString plain ^ " and " ^ Int.toString deep)
            ("casts", {plain = 1, deep = 1}, fn () => casts sample);
          Expect.eq (String.concatWith " ") ("the constants", ["c"], fn () => fold (fn (Const c, cs) => c :: cs | (_, cs) => cs) [] sample);
          number ("a term is folded before those in it", 1, fn () =>
            fold (fn (Var v, 0) => v | (_, n) => n) 0 (exp "(x.1 x.2)")))),
       Test.it "mapSubterms f with f the identity" (fn () => eqExp ("the same", BoxText.showExp sample, fn () => mapSubterms (fn e => e) sample)),
       Test.it "types and terms put together and taken apart" (fn () =>
         (eqType ("arrows", "(-> Nat any Nat)", fn () => arrows ([TCon "Nat", TAny], TCon "Nat"));
          eqType ("apply", "(P Nat any)", fn () => apply (TCon "P", [TCon "Nat", TAny]));
          yes ("spine", spine (ty "(P Nat any)") = (TCon "P", [TCon "Nat", TAny]));
          eqExp ("call", "(@f x.1)", fn () => call (Const "f", [Var 1]));
          eqExp ("call with nothing", "@f", fn () => call (Const "f", []));
          eqExp ("instance", "(@f (type any))", fn () => instance (Const "f", [TAny]))))]

  (* ---- Types ---- *)

  val types =
    Test.describe "types"
      [Test.it "instantiate and abstract" (fn () =>
         let val t = TArrow (TBound 1, TForall (Star, TArrow (TBound 2, TArrow (TBound 0, TBound 1))))
         in
           eqType ("the last argument is for 0", "(-> Nat (forall ('a) (-> Nat 'a any)))", fn () => BoxTypes.instantiate (t, [TCon "Nat", TAny]));
           Expect.eq BoxText.showType ("an argument that is under a forall is moved", TForall (Star, TBound 4), fn () =>
             BoxTypes.instantiate (TForall (Star, TBound 1), [TBound 3]));
           Expect.eq BoxText.showType ("one that is out of reach is moved too", TBound 1, fn () => BoxTypes.instantiate (TBound 3, [TAny, TAny]));
           eqType ("abstract", "(forall ('a 'b) (-> 'b 'a (forall ('c) (-> 'a 'c))))", fn () =>
             TForall (Star, TForall (Star, BoxTypes.abstract ([7, 9], TArrow (TVar 9, TArrow (TVar 7, TForall (Star, TArrow (TVar 7, TBound 0))))))));
           yes ("one undoes the other", BoxTypes.instantiate (BoxTypes.abstract ([7, 9], ty "(-> 'a.7 'b.9 'c.8)"), [TVar 7, TVar 9])
                                        = ty "(-> 'a.7 'b.9 'c.8)")
         end),
       Test.it "substitute and freeVars" (fn () =>
         (eqType ("substitute", "(-> Nat 'b.2 (forall ('a) (P 'a Nat)))", fn () =>
            BoxTypes.substitute (IntMap.fromList [(1, TCon "Nat")], ty "(-> 'a.1 'b.2 (forall ('a) (P 'a 'a.1)))"));
          Expect.eq (String.concatWith " " o map Int.toString) ("freeVars", [1, 2], fn () =>
            IntSet.toList (BoxTypes.freeVars (ty "(-> 'a.1 'b.2 (forall ('a) (P 'a 'a.1)))"))))),
       Test.it "aliases" (fn () =>
         let
           fun same (t, u) = BoxTypes.equal env (ty t, ty u)
         in
           eqType ("head opens what has its arguments", "(-> Nat (Prod Nat Nat))", fn () => BoxTypes.head env (ty "(State Nat Nat)"));
           eqType ("again and again", "Nat", fn () => BoxTypes.head env (ty "(Id (Id Nat))"));
           eqType ("and leaves what has not", "(State Nat)", fn () => BoxTypes.head env (ty "(State Nat)"));
           yes ("an alias is what it stands for", same ("(State Nat (Id Nat))", "(-> Nat (Prod Nat Nat))"));
           yes ("under a forall", same ("(Poly Nat)", "(forall ('a) (-> 'a Nat (Prod 'a Nat)))"));
           no ("another type", same ("(State Nat any)", "(-> Nat (Prod Nat Nat))"));
           yes ("two that lack an argument", same ("(M (State Nat))", "(M (State (Id Nat)))"));
           yes ("two aliases of the same", same ("(M (Arrow Nat))", "(M (Arrow (Id Nat)))"));
           no ("two aliases of others", same ("(M (Arrow Nat))", "(M (State Nat))"));
           no ("one, and a type that is none", same ("(M Id)", "(M List)"));
           yes ("the variables of two foralls", same ("(forall ('x) (-> 'x 'x))", "(forall ('y) (-> 'y (Id 'y)))"));
           no ("foralls of two kinds", same ("(forall ('x) Nat)", "(forall (('x (-> * *))) Nat)"))
         end),
       Test.it "agree" (fn () =>
         let fun agree (t, u) = BoxTypes.agree env (ty t, ty u)
         in
           yes ("any inside", agree ("(List any)", "(List Nat)"));
           yes ("on both sides", agree ("(Prod any Nat)", "(Prod Nat any)"));
           yes ("in a function", agree ("(-> any Nat)", "(-> Nat (Id any))"));
           yes ("for a function", agree ("(Prod any any)", "(Prod (-> Nat Nat) any)"));
           no ("another type inside", agree ("(Prod any Nat)", "(Prod Nat Bool)"));
           no ("another type", agree ("(List any)", "(Vec any)"));
           yes ("through an alias", agree ("(State any Nat)", "(-> Nat (Prod Nat Nat))"))
         end),
       Test.it "cast" (fn () =>
         let fun cast (t, u) () = BoxTypes.cast env (ty t, ty u, Var 1)
         in
           eqExp ("none", "x.1", cast ("(Id Nat)", "Nat"));
           eqExp ("from any", "(cast any Nat x.1)", cast ("any", "Nat"));
           eqExp ("to any", "(cast (-> Nat Nat) any x.1)", cast ("(-> Nat Nat)", "any"));
           eqExp ("at depth", "(cast-at-depth (List any) (List Nat) x.1)", cast ("(List any)", "(List Nat)"));
           eqExp ("through any", "(cast any Nat (cast (List any) any x.1))", cast ("(List any)", "Nat"))
         end),
       Test.it "views and fields" (fn () =>
         (yes ("a view", BoxTypes.view env (ty "(Id Nat)") = SOME Natural);
          yes ("no view", BoxTypes.view env (ty "(Prod Nat Nat)") = NONE);
          yes ("fields", BoxTypes.fields env ("pair", [TAny, TCon "Nat"]) = [TAny, TCon "Nat"]);
          yes ("declared", BoxTypes.declared env (ty "(Id (Prod Nat any))") = (SOME "Prod", [TCon "Nat", TAny])))),
       Test.it "typeOf" (fn () =>
         let
           fun typeOf (t, e) =
             eqType (e, t, fn () => BoxTypes.typeOf env (IntMap.fromList [(8, ty "(lazy Nat)"), (9, ty "(Prod Nat any)")]) (exp e))
         in
           List.app typeOf
             [("(lazy Nat)", "x.8"), ("Nat", "(force x.8)"), ("any", "(field pair 1 x.9)"), ("(forall ('a) (-> 'a 'a))", "@id"),
              ("(-> Nat Nat)", "(@id (type Nat))"), ("Nat", "(@id (type (-> Nat Nat)) (@id (type Nat)) (number Nat 1))"),
              ("(forall ('a ('f (-> * *))) (-> ('f 'a) 'a any))", "(fn ((type 'a.1) (type 'f.2 (-> * *)) (x.1 ('f.2 'a.1))) (-> 'a.1 any) @c)"),
              ("(Prod Nat box)", "(con pair (Nat box) (number Nat 1) box)"), ("(lazy box)", "(delay box)"),
              ("(-> Nat any)", "(let ((x.1 any @c)) (fix ((f.2 ((n.3 Nat)) any x.1)) f.2))"), ("any", "(match x.9 any (else @c))"),
              ("Nat", "(cast any Nat @c)"), ("(Vec Nat)", "(array (Vec Nat) ())"), ("Nat", "(unreachable Nat)")]
         end),
       Test.it "refresh" (fn () =>
         let
           val next = ref 100
           val e = BoxTypes.refresh (fn () => !next before next := !next + 1) sample
           fun variables e =
             fold (fn (Var v, vs) => v :: vs | (_, vs) => vs) [] e
         in
           yes ("nothing old is left", List.all (fn v => v >= 100) (variables e));
           number ("the same size", size sample, fn () => size e);
           eqExp ("the type variable with its binder", "(fn ((type 'a.200) (x.201 'a.200)) 'a.200 x.201)", fn () =>
             let val next = ref 200
             in BoxTypes.refresh (fn () => !next before next := !next + 1) (exp "(fn ((type 'a.1) (x.1 'a.1)) 'a.1 x.1)")
             end);
           eqExp ("a variable of outside is kept", "(let ((x.300 Nat y.7)) x.300)", fn () =>
             BoxTypes.refresh (fn () => 300) (exp "(let ((x.1 Nat y.7)) x.1)"))
         end)]

  val suite = Test.describe "language/box/language" [text, terms, types]
end

structure BoxLanguageMain = Main (struct val name = "language/box/language" val tests = BoxLanguageTest.suite end)
val () = BoxLanguageMain.main ()
