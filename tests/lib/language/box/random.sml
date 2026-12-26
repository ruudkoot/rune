(* libraries: test/unit test/property collections sexpr *)
(* Programs of Box made at random, each right by the way it is made. The lint
   accepts them and says their type; they end with a value, so nothing that the
   lint accepts gets stuck; their text, a copy with other variables and
   Peregrine's files of both kinds give the same value. One that is damaged in a
   place is refused, or is right again; and so is a file of Peregrine's in which
   forms have taken the place of others of their sort. *)
structure RandomBoxTest =
struct
  open Box

  (* ---- What the programs have ---- *)

  val prelude =
    "(data Nat : () (view natural) (zero :) (succ :v Nat))\n\
    \(data Bool : () (view (truth 1)) (false :) (true :))\n\
    \(data List :t ('a) (nil :t) (cons :tvv 'a (List 'a)))\n\
    \(data Prod :tt ('a 'b) (pair :ttvv 'a 'b))\n\
    \(data Wrap :t (('f (-> * *))) (wrap :tvv ('f Nat) (forall ('a) (-> 'a ('f 'a) ('f 'a)))))\n\
    \(data Stream :t ('a) coinductive (more :tvv 'a (Stream 'a)))\n\
    \(alias Pair ('a) (Prod 'a 'a))\n\
    \(abstract Vec :t ('a) (view vector))\n\
    \(define id :tv (forall ('a) (-> 'a 'a)) (fn ((type 'a.1) (x.1 'a.1)) 'a.1 x.1))\n\
    \(define twice :tvv (forall ('a) (-> (-> 'a 'a) 'a 'a)) (fn ((type 'a.1) (f.1 (-> 'a.1 'a.1)) (x.2 'a.1)) 'a.1 (f.1 (f.1 x.2))))\n\
    \(define map :ttvv (forall ('a 'b) (-> (-> 'a 'b) (List 'a) (List 'b)))\n\
    \  (fn ((type 'a.1) (type 'b.2) (f.1 (-> 'a.1 'b.2)) (xs.4 (List 'a.1))) (List 'b.2)\n\
    \    (match xs.4 (List 'b.2)\n\
    \      (nil () (con nil ('b.2)))\n\
    \      (cons ((x.2 'a.1) (ys.3 (List 'a.1))) (con cons ('b.2) (f.1 x.2) (@map (type 'a.1) (type 'b.2) f.1 ys.3))))))\n"
  val declarations = #decls (BoxText.parse prelude)
  val env = BoxTypes.env {decls = declarations, main = NONE}

  val nat = TCon "Nat"
  val bool = TCon "Bool"
  fun list t = TApp (TCon "List", t)
  fun prod (t, u) = apply (TCon "Prod", [t, u])
  fun stream t = TApp (TCon "Stream", t)
  fun vec t = TApp (TCon "Vec", t)
  val wrap = TApp (TCon "Wrap", TCon "List")
  val equal = BoxTypes.equal env

  fun number n = Literal (Number (IntInf.fromInt n), nat)
  fun plain (from, to, e) = Cast {from = from, to = to, deep = false, subject = e}
  fun deep (from, to, e) = Cast {from = from, to = to, deep = true, subject = e}

  (* ---- Making them ----
     A program is made of a list of numbers, each of which is a choice where one is
     made; the first is always the least, and is taken when the list is at its end.
     So a program shrinks as the list does. *)

  type scope = {atoms : (exp * ty) list, tyvars : int list}

  fun make streams choices =
    let
      val left = ref choices
      fun pick n = case !left of [] => 0 | c :: cs => (left := cs; c mod n)
      fun oneOf xs = List.nth (xs, pick (List.length xs))
      val next = ref 0
      fun new () = !next before next := !next + 1

      (* A type of about `n` parts, for a place where `bound` is a type of its own. *)
      fun ty (scope as {tyvars, ...} : scope, bound, n) =
        let
          val leaves = [nat, bool, TAny, TBox] @ map TVar tyvars @ bound
          fun part () = ty (scope, bound, n - 1)
        in
          if n <= 0 then oneOf leaves
          else
            case pick (if streams then 14 else 13) of
              5 => list (part ())
            | 6 => prod (part (), part ())
            | 7 => TApp (TCon "Pair", part ())
            | 8 => TArrow (part (), part ())
            | 9 => TLazy (part ())
            | 10 => vec (part ())
            | 11 => wrap
            | 12 => if List.null bound then TForall (Star, TArrow (TBound 0, ty (scope, [TBound 0], n - 1))) else nat
            | 13 => stream (part ())
            | _ => oneOf leaves
        end

      fun bindIn ({atoms, tyvars} : scope, name, t) =
        let val v = new () in ({var = v, name = name, ty = t}, {atoms = (Var v, t) :: atoms, tyvars = tyvars}) end
      fun bindType ({atoms, tyvars} : scope) =
        let val v = new () in ({var = v, name = "a", kind = Star}, {atoms = atoms, tyvars = v :: tyvars}) end

      (* A value of the type `t`, made of `n` parts or so. *)
      fun value (scope, t, n) =
        let
          fun part t = term (scope, t, n - 1)
          fun con (c, types, fields) = Con {con = c, types = types, fields = fields}
        in
          case spine (BoxTypes.head env t) of
            (TCon "Nat", _) => if n > 0 andalso pick 3 = 1 then con ("succ", [], [part nat]) else number (pick 4)
          | (TCon "Bool", _) => con (oneOf ["false", "true"], [], [])
          | (TCon "List", [u]) => if n > 0 andalso pick 3 > 0 then con ("cons", [u], [part u, part t]) else con ("nil", [u], [])
          | (TCon "Prod", [u, u']) => let val e = part u in con ("pair", [u, u'], [e, part u']) end
          | (TCon "Vec", [u]) =>
              let val elements = List.tabulate (pick 3, fn _ => part u)
              in Array {ty = t, elements = elements, default = if pick 2 = 0 then NONE else SOME (part u)}
              end
          | (TCon "Wrap", _) =>
              let
                val e = part (list nat)
                val (a, inner) = bindType scope
                val (x, inner) = bindIn (inner, "x", TVar (#var a))
                val (xs, inner) = bindIn (inner, "xs", list (TVar (#var a)))
                val params = [TypeParam a, ValueParam x, ValueParam xs]
              in
                con ("wrap", [TCon "List"], [e, Fn {params = params, result = #ty xs, body = term (inner, #ty xs, n - 1)}])
              end
          | (TCon "Stream", [u]) =>
              let val (s, inner) = bindIn (scope, "s", t)
              in
                (* the tail is late, and does not ask for itself *)
                Cofix {functions = [{var = #var s, name = "s", params = [], result = t, body = con ("more", [u], [part u, Var (#var s)])}],
                       body = Var (#var s)}
              end
          | (TArrow (u, r), _) =>
              let val (x, inner) = bindIn (scope, "x", u)
              in Fn {params = [ValueParam x], result = r, body = term (inner, r, n - 1)}
              end
          | (TForall (_, b), _) =>
              let val (a, inner) = bindType scope
              in
                case BoxTypes.instantiate (b, [TVar (#var a)]) of
                  TArrow (u, r) =>
                    let val (x, inner) = bindIn (inner, "x", u)
                    in Fn {params = [TypeParam a, ValueParam x], result = r, body = term (inner, r, n - 1)}
                    end
                | b => raise Fail (BoxText.showType b)
              end
          | (TLazy u, _) => Delay (part u)
          | (TBox, _) => Box
          | (TAny, _) => let val u = ty (scope, [], n - 1) in if u = TAny then plain (nat, TAny, number 0) else plain (u, TAny, part u) end
          | (TVar v, _) =>
              (case List.find (fn (_, u) => u = TVar v) (#atoms scope) of
                 SOME (e, _) => e
               | NONE => raise Fail "a type variable without a value of it")
          | _ => raise Fail (BoxText.showType t)
        end

      (* What is in the scope and is of the type `t`, or gives it when it is called. *)
      and use (scope : scope, t, n) =
        let
          fun gives u =
            if equal (t, u) then SOME []
            else case BoxTypes.head env u of TArrow (a, r) => Option.map (fn ts => a :: ts) (gives r) | _ => NONE
          val uses = List.mapPartial (fn (e, u) => Option.map (fn ts => (e, ts)) (gives u)) (#atoms scope)
        in
          if List.null uses then value (scope, t, n)
          else let val (e, ts) = oneOf uses in call (e, map (fn t => if n > 0 then term (scope, t, n - 1) else value (scope, t, 0)) ts) end
        end

      (* A term of the type `t`. *)
      and term (scope, t, n) =
        let
          fun part t = term (scope, t, n - 1)
          fun fresh () = ty (scope, [], 2)
          (* `t` with `any` in a place *)
          fun looser t =
            case spine t of
              (TCon "List", [_]) => SOME (list TAny)
            | (TCon "Prod", [u, _]) => SOME (prod (u, TAny))
            | (TArrow (_, r), _) => SOME (TArrow (TAny, r))
            | (TLazy _, _) => SOME (TLazy TAny)
            | _ => NONE
        in
          if n <= 0 then if pick 2 = 0 then value (scope, t, 0) else use (scope, t, 0)
          else
            case pick (if streams then 17 else 16) of
              0 => value (scope, t, n)
            | 1 => value (scope, t, n)
            | 2 => use (scope, t, n)
            | 3 => use (scope, t, n)
            | 4 =>
                let
                  val u = fresh ()
                  val e = part u
                  val (x, inner) = bindIn (scope, "y", u)
                in Let {binder = x, value = e, body = term (inner, t, n - 1)}
                end
            | 5 =>
                let
                  val u = fresh ()
                  val (a, inner) = bindType scope
                  val (x, inner) = bindIn (inner, "z", TVar (#var a))
                in App (Fn {params = [TypeParam a, ValueParam x], result = t, body = term (inner, t, n - 1)}, [TypeArg u, ValueArg (part u)])
                end
            | 6 => match (scope, t, n)
            | 7 => match (scope, t, n)
            | 8 => if BoxTypes.head env t = TAny then part t else plain (TAny, t, plain (t, TAny, part t))
            | 9 => (case looser t of SOME u => if equal (t, u) then part t else deep (u, t, deep (t, u, part t)) | NONE => part t)
            | 10 => App (Const "id", [TypeArg t, ValueArg (part t)])
            | 11 =>
                (case spine t of
                   (TCon "List", [u]) =>
                     let val v = fresh ()
                     in App (Const "map", [TypeArg v, TypeArg u, ValueArg (part (TArrow (v, u))), ValueArg (part (list v))])
                     end
                 | _ => App (Const "twice", [TypeArg t, ValueArg (part (TArrow (t, t))), ValueArg (part t)]))
            | 12 =>
                let val u = fresh ()
                in
                  if pick 2 = 0 then Field {con = "pair", index = 0, subject = part (prod (t, u))}
                  else Field {con = "pair", index = 1, subject = part (prod (u, t))}
                end
            | 13 => Force (part (TLazy t))
            | 14 => loop (scope, t, n)
            | 15 => loop (scope, t, n)
            | _ => Field {con = "more", index = 0, subject = part (stream t)}
        end

      and match (scope, t, n) =
        let
          val data = oneOf [nat, bool, list (ty (scope, [], 1)), prod (ty (scope, [], 1), nat)]
          val subject = term (scope, data, n - 1)
          val (name, types) = BoxTypes.declared env data
          val constructors =
            case BoxTypes.typeDecl (env, valOf name) of SOME (Data {constructors, ...}) => constructors | _ => []
          fun branch {name, mask = _, fields = _} =
            let
              fun one (t, (xs, scope)) = let val (x, scope) = bindIn (scope, "w", t) in (xs @ [x], scope) end
              val (binders, inner) = List.foldl one ([], scope) (BoxTypes.fields env (name, types))
            in {con = name, binders = binders, body = term (inner, t, n - 1)}
            end
          (* a constructor is left to the default now and then *)
          val left = if pick 3 = 1 then pick (List.length constructors) else ~1
          val kept = List.filter (fn c => left < 0 orelse #name c <> #name (List.nth (constructors, left))) constructors
        in
          Match {subject = subject, result = t, branches = map branch kept,
                 default = if left < 0 then NONE else SOME (term (scope, t, n - 1))}
        end

      (* One function or two that count a number down, with what is given for the number
         before in the scope. *)
      and loop (scope, t, n) =
        let
          val names = List.tabulate (1 + pick 2, fn _ => new ())
          fun function (i, v) =
            let
              val (k, inner) = bindIn (scope, "k", nat)
              val base = term (inner, t, n - 1)
              val (m, inner) = bindIn (inner, "m", nat)
              val (r, inner) = bindIn (inner, "r", t)
              val other = List.nth (names, (i + 1) mod List.length names)
            in
              {var = v, name = "f", params = [ValueParam k], result = t,
               body =
                 Match {subject = Var (#var k), result = t, default = NONE,
                        branches = [{con = "zero", binders = [], body = base},
                                    {con = "succ", binders = [m],
                                     body = Let {binder = r, value = call (Var other, [Var (#var m)]), body = term (inner, t, n - 1)}}]}}
            end
          val functions = ListPair.map function (List.tabulate (List.length names, fn i => i), names)
        in Fix {functions = functions, body = call (Var (hd names), [number (pick 4)])}
        end

      (* constants, each of which may name those before it *)
      fun constants (0, _, decls) = List.rev decls
        | constants (n, scope as {atoms, tyvars}, decls) =
            let
              val () = next := 0
              val t = ty (scope, [], 2)
              val name = "c" ^ Int.toString n
            in constants (n - 1, {atoms = (Const name, t) :: atoms, tyvars = tyvars}, Define {name = name, mask = [], ty = t, body = term (scope, t, 4)} :: decls)
            end
      val decls = constants (pick 3, {atoms = [], tyvars = []}, [])
      val () = next := 0
      val scope = {atoms = List.mapPartial (fn Define {name, ty, ...} => SOME (Const name, ty) | _ => NONE) decls, tyvars = []}
      val t = ty (scope, [], 2)
    in
      ({decls = declarations @ decls, main = SOME (term (scope, t, 6))}, t)
    end

  (* ---- What they do ---- *)

  (* A value as text, with a number by its constructors as one. *)
  fun show v =
    let
      fun count (BoxEval.Cell {con = "succ", fields, ...}, n) = count (Vector.sub (fields, 0), n + 1)
        | count (BoxEval.Cell {con = "zero", ...}, n) = SOME n
        | count (BoxEval.Number {value, ...}, n) = SOME (n + value)
        | count _ = NONE
      fun all vs = map show (Vector.foldr (op ::) [] vs)
    in
      case (count (v, 0), v) of
        (SOME n, _) => IntInf.toString n
      | (_, BoxEval.Cell {con, fields, ...}) => "(" ^ String.concatWith " " (con :: all fields) ^ ")"
      | (_, BoxEval.Vector {elements, ...}) => "[" ^ String.concatWith " " (all elements) ^ "]"
      | (_, v) => BoxEval.show v
    end

  datatype run = Gives of string | Stops of string | Endless

  fun run p =
    case BoxEval.run (BoxEval.machine {program = p, externs = fn _ => fn _ => NONE, steps = SOME 100000, depth = NONE}) of
      BoxEval.Value v => Gives (show v)
    | BoxEval.Stop {reason, place, ...} =>
        if String.isSubstring "the steps that it was given" reason then Endless else Stops (place ^ ": " ^ reason)

  fun said (Gives s) = "gives " ^ s
    | said (Stops s) = "stops in " ^ s
    | said Endless = "takes too long"

  (* ---- The properties ---- *)

  fun holds (name, tests, property) =
    let
      val config =
        {seed = NONE, tests = tests, maxSize = 100, maxDiscards = tests, maxShrinks = 3000, exhaustiveBelow = 0, smallScope = 0}
      val result = Check.check config name property
    in if Check.passed result then () else Expect.fail (Check.report name result)
    end

  fun check (name, tests, streams, property) =
    Test.it name (fn () =>
      let
        val choices = Gen.pair (Gen.listOf (Gen.intRange (50, 600)) (Gen.intRange (0, 99999)), Gen.intRange (0, 99999))
        fun text (cs, _) =
          let val (p, _) = make streams cs in "\n" ^ BoxText.show {decls = List.drop (#decls p, List.length declarations), main = #main p} end
      in holds (name, tests, Prop.forAllGen (choices, text) (fn (cs, extra) => property (make streams cs, extra)))
      end)

  fun same (a, b) = Prop.equal Arb.string (fn () => a, fn () => b)

  (* What `p` gives, where it is right and ends. *)
  fun value p =
    case BoxLint.breaches p of
      b :: _ => BoxLint.describe b
    | [] => (case run p of Endless => raise Gen.Discarded | r => said r)

  fun given p = let val v = value p in if String.isPrefix "gives " v then v else raise Fail v end

  fun right ((p as {main, ...}, t), _) =
    let
      val v = given p
      val t' = BoxTypes.typeOf (BoxTypes.env p) IntMap.empty (valOf main)
    in
      if not (equal (t, t')) then same (BoxText.showType t, BoxText.showType t')
      else if BoxText.parse (BoxText.show p) <> p then same ("the program", BoxText.show p)
      else Prop.classify (String.size v > 40) "of a large value" (Prop.holds true)
    end

  (* The program and a copy of its term with other variables, one in the other. *)
  fun copied ((p as {decls, main}, t), _) =
    let
      val v = given p
      val e = valOf main
      val next = ref 1000000
      val copy = BoxTypes.refresh (fn () => (next := !next + 1; !next)) e
      val whole = Let {binder = {var = 1000000, name = "copy", ty = t}, value = copy, body = e}
    in same (v, value {decls = decls, main = SOME whole})
    end

  fun written kind ((p, _), _) =
    let
      val v = given p
      val file = PeregrineAst.print (PeregrineBox.write kind p)
    in same (v, value (PeregrineBox.read (PeregrineAst.parse file)))
    end

  (* `e` with `f` applied to its `k`th term. *)
  fun at (k, f) e =
    let
      val n = ref 0
      fun go e = let val here = !n in n := here + 1; if here = k then f e else mapSubterms go e end
    in go e
    end

  fun damage extra e =
    let
      fun last xs = List.take (xs, Int.max (0, List.length xs - 1))
      fun first e = case subterms e of e :: _ => e | [] => number 1
    in
      case (extra mod 9, e) of
        (0, _) => number 0
      | (1, _) => Con {con = "true", types = [], fields = []}
      | (2, _) => first e
      | (3, _) => List.last (first e :: subterms e)
      | (4, _) => BoxTypes.mapTypes (fn t => if t = nat then bool else t) e
      | (5, _) => BoxTypes.mapTypes (fn _ => TAny) e
      | (6, _) => plain (nat, TAny, e)
      | (_, Var v) => Var (Int.max (0, v - 1))
      | (_, App (f, args)) => App (f, if extra mod 2 = 0 orelse List.length args = 1 then args @ args else last args)
      | (_, Match {subject, result, branches, default}) =>
          Match {subject = subject, result = result, default = default, branches = if extra mod 2 = 0 then List.rev branches else last branches}
      | (_, Con {con, types, fields}) => Con {con = con, types = List.rev types, fields = List.rev fields}
      | (_, Cast {from, to, deep, subject}) =>
          if extra mod 2 = 0 then Cast {from = from, to = to, deep = not deep, subject = subject}
          else Cast {from = to, to = from, deep = deep, subject = subject}
      | (_, Fn {params, result, body}) => Fn {params = List.rev params, result = result, body = body}
      | (_, e) => e
    end

  (* What a program may do that the lint accepts, beside giving a value: a cast from
     `any` may be wrong, and a stream may ask for itself. *)
  fun allowed (Stops s) = String.isSubstring " is cast to " s orelse String.isSubstring " is asked for while it is computed" s
    | allowed _ = true

  fun damaged ((p as {decls, main}, _), extra) =
    let
      val e = valOf main
      val e' = at (extra div 100 mod size e, damage (extra mod 100)) e
      val refused = not (List.null (BoxLint.breaches {decls = decls, main = SOME e'}))
      val result = if refused then Endless else run {decls = decls, main = SOME e'}
    in
      if e = e' then raise Gen.Discarded
      else
        Prop.cover 40.0 refused "refused"
          (if allowed result then Prop.holds true else same ("a value or a refusal", BoxText.showExp e' ^ " " ^ said result))
    end

  (* ---- Files with forms in the place of others ---- *)

  fun readFile name =
    let val file = TextIO.openIn ("tests/lib/language/box/peregrine/" ^ name)
    in TextIO.inputAll file before TextIO.closeIn file
    end

  (* The sort of a form: a term, a type, a name, or that of its first word. *)
  fun sortOf e =
    let
      fun word s =
        if String.size s > 1 andalso Char.isUpper (String.sub (s, 1)) andalso Char.contains "tT" (String.sub (s, 0)) then String.substring (s, 0, 1)
        else if Char.isDigit (String.sub (s, 0)) then "0"
        else s
    in
      case e of
        Sexpr.Atom s => word s
      | Sexpr.List (Sexpr.Atom s :: _) => word s
      | Sexpr.List _ => "("
      | Sexpr.Str _ => "\""
    end

  fun forms e = e :: (case e of Sexpr.List es => List.concat (map forms es) | _ => [])

  (* `file` with its form number `i` replaced by the `j`th of those of its sort. *)
  fun exchange ((i, j), file) =
    let
      val all = forms file
      val k = i mod List.length all
      val sort = sortOf (List.nth (all, k))
      val like = List.filter (fn e => sortOf e = sort) all
      val new = List.nth (like, j mod List.length like)
      val n = ref 0
      fun go e =
        let val here = !n
        in
          n := here + 1;
          if here = k then new else case e of Sexpr.List es => Sexpr.List (map go es) | _ => e
        end
    in go file
    end

  fun files () =
    let
      val files =
        Vector.fromList
          (map (Sexpr.parse o readFile) ["Mutual.ast", "Demo2.ast", "Proj.typed.ast", "Map.typed.ast", "Equality.typed.ast", "STLC.typed.ast"])
      val places = Gen.intRange (0, 99999)
      val choices = Gen.pair (Gen.intRange (0, Vector.length files - 1), Gen.listOf (Gen.intRange (1, 3)) (Gen.pair (places, places)))
      fun damaged (f, places) = Sexpr.toString (List.foldl exchange (Vector.sub (files, f)) places)
      fun property choice =
        case SOME (PeregrineBox.read (PeregrineAst.parse (damaged choice))) handle PeregrineAst.Error _ => NONE | PeregrineBox.Error _ => NONE of
          NONE => Prop.cover 20.0 true "refused" (Prop.holds true)
        | SOME p =>
            Prop.cover 20.0 false "refused"
              (case BoxLint.breaches p of
                 b :: _ => same ("what the lint accepts", BoxLint.describe b)
               | [] =>
                   let
                     (* a cast of a function is known to be wrong only when what the function
                        gives is used, so one that has casts may stop anywhere *)
                     fun sound e = let val {plain, deep} = casts e in plain + deep = 0 end
                     val sure = sound (valOf (#main p)) andalso List.all (fn Define {body, ...} => sound body | _ => true) (#decls p)
                     val result = run p
                   in
                     Prop.classify sure "without a cast"
                       (if not sure orelse allowed result then Prop.holds true else same ("a value", said result))
                   end)
    in holds ("files with forms exchanged", 400, Prop.forAllGen (choices, damaged) property)
    end

  val suite =
    Test.describe "language/box/random"
      [check ("they are right, and give a value", 300, true, right),
       check ("a copy beside the program", 100, true, copied),
       check ("untyped files", 200, false, written PeregrineBox.Untyped),
       check ("typed files", 200, false, written PeregrineBox.Typed),
       check ("damaged programs", 400, true, damaged),
       Test.it "files with forms exchanged" files]
end

structure RandomBoxMain = Main (struct val name = "language/box/random" val tests = RandomBoxTest.suite end)
val () = RandomBoxMain.main ()
