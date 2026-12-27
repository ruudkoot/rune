(* libraries: test/unit test/property collections *)
(* The store of terms (lib/language/cic, TERM_STORE): one suite, a functor over
   the store, so that every implementation is held to the same. What `PlainStore`
   says is worked out by hand below; what another store says is compared with
   `PlainStore` on random terms (`Agree`). *)

(* Terms made by a program of numbers, which is what the random tests draw: a
   maker takes its choices from the front of the list, a child being one of the
   terms made before. The first terms are leaves. *)
functor Program (S : TERM_STORE) =
struct
  structure Text = TermTextFn (S)

  (* The terms `program` makes in `s`, the last first. *)
  fun run s program =
    let
      val rest = ref program
      fun next bound =
        case !rest of
          [] => 0
        | n :: ns => (rest := ns; n mod bound)
      val made = ref (Vector.fromList [S.var (s, 0), S.sort (s, 0), S.const (s, 1, 0)])
      fun child () = Vector.sub (!made, next (Vector.length (!made)))
      fun several (least, f) = Vector.tabulate (least + next 3, fn _ => f ())
      fun binders n = Vector.tabulate (n, fn _ => next 3)
      fun scope () = {binders = binders (next 3), body = child ()}
      fun block n = {binders = binders n, types = Vector.tabulate (n, fn _ => child ()),
                     bodies = Vector.tabulate (n, fn _ => child ())}
      fun word () = Word64.fromInt (next 1000)
      fun text () = String.implode (List.tabulate (next 4, fn _ => Char.chr (next 256)))
      fun make () =
        case next 22 of
          (* some reach further than a byte says *)
          0 => S.var (s, if next 6 = 0 then 250 + next 10 else next 5)
        | 1 => S.named (s, next 5)
        | 2 => S.sort (s, next 5)
        | 3 => S.const (s, next 5, next 3)
        | 4 => S.ind (s, next 5, next 3)
        | 5 => S.con (s, next 5, next 3)
        | 6 => S.app (s, child (), child ())
        | 7 => S.apps (s, child (), several (1, child))
        | 8 => S.lam (s, next 3, child (), child ())
        | 9 => S.pi (s, next 3, child (), child ())
        | 10 => S.letIn (s, next 3, child (), child (), child ())
        | 11 => S.proj (s, next 5, next 3, child ())
        | 12 => S.cast (s, next 3, child (), child ())
        | 13 => S.cases (s, {family = next 5, instance = next 3, relevance = next 2,
                             params = several (0, child), motive = scope (),
                             indices = if next 2 = 0 then NONE else SOME (several (0, child)),
                             subject = child (), branches = several (0, scope)})
        | 14 =>
            let val n = 1 + next 3
            in S.fix (s, {decreasing = binders n, index = next n, block = block n})
            end
        | 15 =>
            let val n = 1 + next 3
            in S.cofix (s, {index = next n, block = block n})
            end
        | 16 => S.array (s, {instance = next 3, elements = several (0, child), default = child (), ty = child ()})
        | 17 => S.nat (s, IntInf.pow (IntInf.fromInt (next 1000), next 5))
        | 18 => S.int (s, word ())
        | 19 => S.float (s, Word64.<< (word (), 0w54))
        | 20 => S.str (s, text ())
        | _ => S.bytes (s, text ())
      fun go terms =
        if null (!rest) then terms
        else
          let val t = make ()
          in made := Vector.concat [!made, Vector.fromList [t]]; go (t :: terms)
          end
    in
      go (rev (Vector.foldr (op ::) [] (!made)))
    end

  (* The node of t made anew from its parts. *)
  fun again (s, t) =
    let val n = S.node (s, t)
    in
      case S.kind n of
        TermKind.Var => S.var (s, S.index (s, n))
      | TermKind.Named => S.named (s, S.name (s, n))
      | TermKind.Sort => S.sort (s, S.universe (s, n))
      | TermKind.Const => S.const (s, S.name (s, n), S.instance (s, n))
      | TermKind.Ind => S.ind (s, S.name (s, n), S.instance (s, n))
      | TermKind.Con => S.con (s, S.name (s, n), S.instance (s, n))
      | TermKind.App => S.app (s, S.function (s, n), S.argument (s, n))
      | TermKind.Apps => S.apps (s, S.function (s, n), S.arguments (s, n))
      | TermKind.Lam => S.lam (s, S.binder (s, n), S.ty (s, n), S.body (s, n))
      | TermKind.Pi => S.pi (s, S.binder (s, n), S.ty (s, n), S.body (s, n))
      | TermKind.Let => S.letIn (s, S.binder (s, n), S.ty (s, n), S.value (s, n), S.body (s, n))
      | TermKind.Proj => S.proj (s, S.name (s, n), S.field (s, n), S.subject (s, n))
      | TermKind.Cast => S.cast (s, S.how (s, n), S.subject (s, n), S.ty (s, n))
      | TermKind.Case => S.cases (s, S.match (s, n))
      | TermKind.Fix => S.fix (s, S.fixpoint (s, n))
      | TermKind.CoFix => S.cofix (s, S.cofixpoint (s, n))
      | TermKind.Array => S.array (s, S.elements (s, n))
      | TermKind.Nat => S.nat (s, S.natural (s, n))
      | TermKind.Int => S.int (s, S.word (s, n))
      | TermKind.Float => S.float (s, S.word (s, n))
      | TermKind.Str => S.str (s, S.text (s, n))
      | TermKind.Bytes => S.bytes (s, S.text (s, n))
    end

  (* Whether a store that shares finds each of its nodes, and at its number. *)
  fun findsAll s =
    let
      val size = S.size s
      fun go i = i = size orelse (S.number (again (s, S.nth (s, i))) = i andalso go (i + 1))
    in go 0 andalso S.size s = size
    end

  fun line s i =
    let val t = S.nth (s, i)
    in Text.node (s, t) ^ " : " ^ Int.toString (S.range (s, t))
    end

  (* Every node the store has, a line each, with its range. *)
  fun dump s = List.tabulate (S.size s, line s)

  (* As many of a large store's as tell it from another: one in seven, those at
     the ends of a chunk of 16,384 and the last ones. *)
  fun sample s =
    let
      val size = S.size s
      fun one i = i mod 7 = 0 orelse i + 200 > size orelse (i + 3) mod 16384 < 6
      fun go (i, ls) = if i < 0 then ls else go (i - 1, if one i then line s i :: ls else ls)
    in
      Int.toString size ^ " nodes" :: go (size - 1, [])
    end
end

functor StoreSuite (structure S : TERM_STORE val name : string) =
struct
  structure P = Program (S)
  structure Text = P.Text

  val eqInt = Expect.eq Int.toString
  val eqText = Expect.eq (fn x => x)
  val eqTexts = Expect.eq (Show.list Show.string)

  fun vec xs = Vector.fromList xs

  fun domain (what, f) = Expect.raises (what, fn Domain => true | _ => false, f)

  (* A property over programs of up to 150 numbers. *)
  fun random what test =
    Test.property what (fn () =>
      Prop.forAllGen (Gen.resize 150 (Gen.list (Gen.intRange (0, 999))), Show.list Show.int)
                     (fn p => Prop.holds (test p)))

  (* One of every kind, in the order of `TermKind.all`; the children are the
     terms before them. *)
  fun everyKind s =
    let
      val v0 = S.var (s, 0)
      val x7 = S.named (s, 7)
      val u = S.sort (s, 3)
      val c = S.const (s, 4, 2)
      val i = S.ind (s, 5, 0)
      val k = S.con (s, 6, 1)
      val a = S.app (s, c, v0)
      val b = S.apps (s, c, vec [v0, u, a])
      val l = S.lam (s, 1, u, v0)
      val p = S.pi (s, 0, u, b)
      val e = S.letIn (s, 2, u, c, a)
      val j = S.proj (s, 8, 1, v0)
      val g = S.cast (s, 2, v0, i)
    in
      vec [v0, x7, u, c, i, k, a, b, l, p, e, j, g,
           S.cases (s, {family = 9, instance = 1, relevance = 0, params = vec [u],
                        motive = {binders = vec [0, 1], body = u}, indices = NONE, subject = v0,
                        branches = vec [{binders = vec [], body = c}, {binders = vec [0, 0], body = a}]}),
           S.fix (s, {decreasing = vec [0, 1], index = 1,
                      block = {binders = vec [0, 2], types = vec [p, u], bodies = vec [l, v0]}}),
           S.cofix (s, {index = 0, block = {binders = vec [1], types = vec [i], bodies = vec [v0]}}),
           S.array (s, {instance = 1, elements = vec [c, v0], default = c, ty = i}),
           S.nat (s, IntInf.pow (IntInf.fromInt 2, 70)),
           S.int (s, 0wx7FFFFFFFFFFFFFFF),
           S.float (s, 0wx8000000000000000),
           S.str (s, "a\n"),
           S.bytes (s, "\000\255")]
    end

  (* What each of them says of itself, and its range: worked out by hand. *)
  val expected =
    ["var 0 : 1",
     "named 7 : 0",
     "sort 3 : 0",
     "const 4 2 : 0",
     "ind 5 0 : 0",
     "con 6 1 : 0",
     "app #3 #0 : 1",
     "apps #3 [#0 #2 #6] : 1",
     "lam 1 #2 #0 : 0",
     "pi 0 #2 #7 : 0",
     "let 2 #2 #3 #6 : 0",
     "proj 8 1 #0 : 1",
     "cast 2 #0 #4 : 1",
     "case 9 1 0 [#2] {[0 1] #2} - #0 [{[] #3} {[0 0] #6}] : 1",
     "fix [0 1] 1 [0 2] [#9 #2] [#8 #0] : 0",
     "cofix 0 [1] [#4] [#0] : 0",
     "array 1 [#3 #0] #3 #4 : 1",
     "nat 1180591620717411303424 : 0",
     "int 0x7FFFFFFFFFFFFFFF : 0",
     "float 0x8000000000000000 : 0",
     "str \"a\\n\" : 0",
     "bytes \"\\^@\\255\" : 0"]

  fun kinds shared () =
    let
      val s = S.new {shared = shared}
      val terms = everyKind s
      val kindOf = TermKind.toString o S.kind
    in
      eqInt ("the number of terms", 22, fn () => S.size s);
      eqTexts ("the kinds", map TermKind.toString TermKind.all,
               fn () => map (fn t => kindOf (S.node (s, t))) (Vector.foldr (op ::) [] terms));
      eqTexts ("the nodes", expected, fn () => P.dump s)
    end

  (* The nodes that have children: a maker from the children in the order of
     the signature, and how many of the node's binders each child is under. *)
  val binding =
    let
      fun nth (v, i) = Vector.sub (v, i)
      fun between (v, i, j) = Vector.tabulate (j - i, fn k => nth (v, i + k))
      fun zeros n = Vector.tabulate (n, fn _ => 0)
      fun scope (n, t) = {binders = zeros n, body = t}
      fun block v = {binders = zeros 2, types = between (v, 0, 2), bodies = between (v, 2, 4)}
    in
      [("app", [0, 0], fn (s, v) => S.app (s, nth (v, 0), nth (v, 1))),
       ("apps", [0, 0, 0], fn (s, v) => S.apps (s, nth (v, 0), between (v, 1, 3))),
       ("lam", [0, 1], fn (s, v) => S.lam (s, 0, nth (v, 0), nth (v, 1))),
       ("pi", [0, 1], fn (s, v) => S.pi (s, 0, nth (v, 0), nth (v, 1))),
       ("let", [0, 0, 1], fn (s, v) => S.letIn (s, 0, nth (v, 0), nth (v, 1), nth (v, 2))),
       ("proj", [0], fn (s, v) => S.proj (s, 0, 0, nth (v, 0))),
       ("cast", [0, 0], fn (s, v) => S.cast (s, 0, nth (v, 0), nth (v, 1))),
       (* two parameters, the motive under 3, two indices, the subject, two branches *)
       ("case", [0, 0, 3, 0, 0, 0, 0, 2],
        fn (s, v) => S.cases (s, {family = 0, instance = 0, relevance = 0, params = between (v, 0, 2),
                                  motive = scope (3, nth (v, 2)), indices = SOME (between (v, 3, 5)),
                                  subject = nth (v, 5),
                                  branches = vec [scope (0, nth (v, 6)), scope (2, nth (v, 7))]})),
       ("fix", [0, 0, 2, 2], fn (s, v) => S.fix (s, {decreasing = zeros 2, index = 0, block = block v})),
       ("cofix", [0, 0, 2, 2], fn (s, v) => S.cofix (s, {index = 0, block = block v})),
       ("array", [0, 0, 0, 0],
        fn (s, v) => S.array (s, {instance = 0, elements = between (v, 0, 2), default = nth (v, 2),
                                  ty = nth (v, 3)}))]
    end

  (* What `subterms` says of each, and the range with a variable in one place
     at a time and closed terms in the others. *)
  fun underBinders () =
    app (fn (what, unders, make) =>
           let
             val s = S.new {shared = false}
             val n = length unders
             val children = Vector.tabulate (n, fn i => S.const (s, i, 0))
             fun listed t =
               let val seen = ref []
               in S.subterms (fn (k, c) => seen := (k, S.number c) :: !seen) (s, S.node (s, t)); rev (!seen)
               end
             val x = S.var (s, 6)
             fun rangeWith i = S.range (s, make (s, Vector.mapi (fn (j, c) => if i = j then x else c) children))
           in
             Expect.eq (Show.list (Show.pair (Show.int, Show.int)))
               (what ^ "'s children", ListPair.zip (unders, List.tabulate (n, fn i => i)),
                fn () => listed (make (s, children)));
             Expect.eq (Show.list Show.int)
               (what ^ "'s range", map (fn k => 7 - k) unders, fn () => List.tabulate (n, rangeWith))
           end)
        binding

  (* The free variables of a term, by walking it whole: the largest that
     reaches out of it, and one more. *)
  fun reach (s, t) =
    let
      val most = ref 0
      fun walk under t =
        let val n = S.node (s, t)
        in
          case S.kind n of
            TermKind.Var => most := Int.max (!most, S.index (s, n) + 1 - under)
          | _ => S.subterms (fn (k, c) => walk (under + k) c) (s, n)
        end
    in
      walk 0 t; !most
    end

  (* How many nodes the term has as a tree, or `bound` if more. *)
  fun treeSize bound (s, t) =
    let
      fun go (t, n) =
        if n >= bound then n
        else
          let val total = ref (n + 1)
          in S.subterms (fn (_, c) => total := go (c, !total)) (s, S.node (s, t)); !total
          end
    in go (t, 0)
    end

  fun distinct (x : string) = List.all (fn y => x <> y)
  fun allDistinct xs = case xs of [] => true | x :: rest => distinct x rest andalso allDistinct rest

  val suite =
    Test.describe name
      [Test.it "kinds" (kinds false),
       Test.it "kinds-shared" (kinds true),
       Test.it "under-binders" underBinders,
       Test.it "numbers" (fn () =>
         let
           val s = S.new {shared = false}
           val a = S.sort (s, 1)
           val b = S.sort (s, 1)
           val c = S.copy (s, a)
         in
           Expect.that ("in the order they are made", map S.number [a, b, c] = [0, 1, 2]);
           eqText ("a copy has the same node", Text.node (s, a), fn () => Text.node (s, c));
           Expect.that ("nth", S.nth (s, 1) = b);
           Expect.raises ("nth past the end", fn Subscript => true | _ => false, fn () => S.nth (s, 3));
           Expect.raises ("nth below 0", fn Subscript => true | _ => false, fn () => S.nth (s, ~1))
         end),
       (* What the reader of a file that numbers its terms rests on. *)
       Test.it "without sharing a number for each call" (fn () =>
         let
           val s = S.new {shared = false}
           fun numbers () = map (Int.toString o S.number) (Vector.foldr (op ::) [] (everyKind s))
           fun from n = List.tabulate (22, fn i => Int.toString (n + i))
           val () = eqTexts ("every kind", from 0, numbers)
           val m = S.mark s
         in
           eqTexts ("the same nodes again", from 22, numbers);
           eqTexts ("and again", from 44, numbers);
           S.release (s, m);
           eqTexts ("and after a release", from 22, numbers)
         end),
       Test.it "sharing" (fn () =>
         let
           val s = S.new {shared = true}
           val u = S.sort (s, 1)
           val x = S.var (s, 0)
           val f = S.lam (s, 0, u, x)
           val n = S.size s
         in
           Expect.that ("an equal node", S.lam (s, 0, S.sort (s, 1), S.var (s, 0)) = f);
           Expect.that ("a copy", S.copy (s, f) = f);
           eqInt ("nothing was added", n, fn () => S.size s);
           Expect.that ("another binder", S.lam (s, 1, u, x) <> f);
           Expect.that ("another kind", S.pi (s, 0, u, x) <> f);
           Expect.that ("the two zeros", S.float (s, 0w0) <> S.float (s, 0wx8000000000000000));
           Expect.that ("a NaN", S.float (s, 0wx7FF8000000000001) = S.float (s, 0wx7FF8000000000001));
           Expect.that ("a string and bytes", S.str (s, "a") <> S.bytes (s, "a"))
         end),
       Test.it "each part counts" (fn () =>
         let
           val s = S.new {shared = true}
           val x = S.var (s, 0)
           val y = S.var (s, 1)
           val scope = {binders = vec [1], body = x}
           fun match (family, instance, relevance, params, motive, indices, subject, branches) =
             S.cases (s, {family = family, instance = instance, relevance = relevance, params = vec params, motive = motive,
                          indices = Option.map vec indices, subject = subject, branches = vec branches})
           fun fix (decreasing, index, binders, types, bodies) =
             S.fix (s, {decreasing = vec decreasing, index = index,
                        block = {binders = vec binders, types = vec types, bodies = vec bodies}})
           fun cofix (index, binders, types, bodies) =
             S.cofix (s, {index = index, block = {binders = vec binders, types = vec types, bodies = vec bodies}})
           fun array (instance, elements, default, ty) =
             S.array (s, {instance = instance, elements = vec elements, default = default, ty = ty})
           (* in each group the first, and then it with one part changed at a time *)
           fun terms () =
             [x, y, S.named (s, 0), S.named (s, 1), S.sort (s, 0), S.sort (s, 1),
              S.const (s, 1, 1), S.const (s, 2, 1), S.const (s, 1, 2), S.ind (s, 1, 1), S.con (s, 1, 1),
              S.app (s, x, x), S.app (s, y, x), S.app (s, x, y),
              S.apps (s, x, vec [x, x]), S.apps (s, y, vec [x, x]), S.apps (s, x, vec [y, x]), S.apps (s, x, vec [x, y]),
              S.apps (s, x, vec [x, x, x])]
             @ List.concat
                 (map (fn b =>
                         [S.lam (s, b, x, x), S.lam (s, b, y, x), S.lam (s, b, x, y),
                          S.pi (s, b, x, x), S.pi (s, b, y, x), S.pi (s, b, x, y),
                          S.letIn (s, b, x, x, x), S.letIn (s, b, y, x, x), S.letIn (s, b, x, y, x), S.letIn (s, b, x, x, y),
                          S.proj (s, b, 0, x), S.proj (s, b, 1, x), S.proj (s, b, 0, y),
                          S.cast (s, b, x, x), S.cast (s, b, y, x), S.cast (s, b, x, y)]) [0, 3, 4, 5])
             @ [match (1, 1, 0, [x], scope, NONE, x, [scope]), match (2, 1, 0, [x], scope, NONE, x, [scope]),
                match (1, 2, 0, [x], scope, NONE, x, [scope]), match (1, 1, 1, [x], scope, NONE, x, [scope]),
                match (1, 1, 0, [], scope, NONE, x, [scope]), match (1, 1, 0, [y], scope, NONE, x, [scope]),
                match (1, 1, 0, [x], {binders = vec [], body = x}, NONE, x, [scope]),
                match (1, 1, 0, [x], {binders = vec [0], body = x}, NONE, x, [scope]),
                match (1, 1, 0, [x], {binders = vec [1], body = y}, NONE, x, [scope]),
                match (1, 1, 0, [x], scope, SOME [], x, [scope]), match (1, 1, 0, [x], scope, SOME [x], x, [scope]),
                match (1, 1, 0, [x], scope, NONE, y, [scope]), match (1, 1, 0, [x], scope, NONE, x, []),
                match (1, 1, 0, [x], scope, NONE, x, [{binders = vec [2], body = x}]),
                match (1, 1, 0, [x], scope, NONE, x, [{binders = vec [1], body = y}]),
                match (1, 1, 0, [x], scope, NONE, x, [scope, scope]),
                fix ([0, 1], 0, [0, 1], [x, y], [x, y]), fix ([0, 0], 0, [0, 1], [x, y], [x, y]),
                fix ([0, 1], 1, [0, 1], [x, y], [x, y]), fix ([0, 1], 0, [1, 1], [x, y], [x, y]),
                fix ([0, 1], 0, [0, 1], [x, x], [x, y]), fix ([0, 1], 0, [0, 1], [x, y], [y, y]),
                cofix (0, [0, 1], [x, y], [x, y]), cofix (1, [0, 1], [x, y], [x, y]), cofix (0, [0, 0], [x, y], [x, y]),
                cofix (0, [0, 1], [y, y], [x, y]), cofix (0, [0, 1], [x, y], [x, x]), cofix (0, [0], [x], [x]),
                array (0, [x], x, x), array (1, [x], x, x), array (0, [], x, x), array (0, [y], x, x), array (0, [x, x], x, x),
                array (0, [x], y, x), array (0, [x], x, y),
                S.nat (s, IntInf.fromInt 0), S.nat (s, IntInf.fromInt 1), S.nat (s, IntInf.pow (IntInf.fromInt 2, 64)),
                S.nat (s, IntInf.pow (IntInf.fromInt 2, 128)),
                S.int (s, 0w0), S.int (s, 0w1), S.int (s, 0wx7FFFFFFFFFFFFFFF), S.int (s, 0wx7FFFFFFFFFFFFFFE),
                S.float (s, 0w0), S.float (s, 0w1), S.float (s, 0wx7FFFFFFFFFFFFFFF),
                S.str (s, ""), S.str (s, "a"), S.str (s, "aa"), S.str (s, "b"), S.bytes (s, ""), S.bytes (s, "a")]
           val first = terms ()
         in
           eqInt ("each is another term", length first, fn () => S.size s);
           Expect.that ("and is found again", terms () = first);
           eqInt ("without one more", length first, fn () => S.size s)
         end),
       Test.it "one-argument" (fn () =>
         let
           val s = S.new {shared = true}
           val f = S.const (s, 0, 0)
           val x = S.var (s, 0)
         in
           Expect.that ("is what app makes", S.apps (s, f, vec [x]) = S.app (s, f, x));
           domain ("no argument", fn () => S.apps (s, f, vec []))
         end),
       Test.it "refusals" (fn () =>
         let
           val s = S.new {shared = false}
           val x = S.var (s, 0)
           fun block n = {binders = vec (List.tabulate (n, fn _ => 0)), types = vec [x], bodies = vec [x]}
         in
           domain ("a variable below 0", fn () => S.var (s, ~1));
           domain ("a name below 0", fn () => S.const (s, ~1, 0));
           domain ("an instance below 0", fn () => S.ind (s, 0, ~1));
           domain ("a binder below 0", fn () => S.lam (s, ~1, x, x));
           domain ("a natural below 0", fn () => S.nat (s, IntInf.fromInt ~1));
           domain ("an integer of 64 bits", fn () => S.int (s, 0wx8000000000000000));
           domain ("a block of two lengths", fn () => S.cofix (s, {index = 0, block = block 2}));
           domain ("a function that is not there", fn () => S.cofix (s, {index = 1, block = block 1}));
           domain ("an argument for each function",
                   fn () => S.fix (s, {decreasing = vec [], index = 0, block = block 1}));
           Expect.raises ("a variable without a range", fn S.Full => true | _ => false,
                          fn () => S.var (s, valOf Int.maxInt));
           eqInt ("nothing was added", 1, fn () => S.size s)
         end),
       Test.it "inversion" (fn () =>
         let
           val s = S.new {shared = false}
           val x = S.var (s, 2)
           val t = S.cases (s, {family = 0, instance = 0, relevance = 1, params = vec [],
                                motive = {binders = vec [0], body = x}, indices = SOME (vec [x]),
                                subject = S.sort (s, 0), branches = vec []})
         in
           eqText ("with the indices", "case 0 0 1 [] {[0] #0} [#0] #1 []", fn () => Text.node (s, t));
           eqInt ("which count", 3, fn () => S.range (s, t))
         end),
       Test.it "release" (fn () =>
         let
           val s = S.new {shared = true}
           val u = S.sort (s, 0)
           val m = S.mark s
           val x = S.var (s, 4)
           val m2 = S.mark s
           val () = S.release (s, m)
         in
           eqInt ("the size", 1, fn () => S.size s);
           Expect.that ("what was before stays", S.sort (s, 0) = u);
           Expect.that ("a number is given again", S.number (S.var (s, 9)) = 1);
           eqText ("for the new node", "var 9", fn () => Text.node (s, S.nth (s, 1)));
           Expect.that ("the old one is forgotten", S.number (S.var (s, 4)) = 2);
           S.release (s, m);
           domain ("a mark that is void", fn () => S.release (s, m2))
         end),
       random "shared terms are the same terms" (fn p =>
         let
           (* written out to their variables, where that is not too long *)
           fun texts shared =
             let val s = S.new {shared = shared}
             in map (fn t => if treeSize 300 (s, t) < 300 then Text.term 300 (s, t) else "large") (P.run s p)
             end
         in texts true = texts false
         end),
       random "no node twice in a store that shares" (fn p =>
         let val s = S.new {shared = true}
         in ignore (P.run s p); allDistinct (P.dump s) andalso P.findsAll s
         end),
       random "the range is what walking finds" (fn p =>
         let val s = S.new {shared = true}
         in
           List.all (fn t => treeSize 300 (s, t) >= 300 orelse S.range (s, t) = reach (s, t)) (P.run s p)
         end),
       random "released terms leave no trace" (fn p =>
         let
           val s = S.new {shared = true}
           val _ = P.run s (List.take (p, length p div 2))
           val before' = P.dump s
           val m = S.mark s
           fun again () = (ignore (P.run s p); P.dump s)
           val once = again ()
           val () = S.release (s, m)
         in
           P.dump s = before' andalso P.findsAll s andalso again () = once
         end)]
end

(* A store against the plain one: the same programs make the same nodes at the
   same numbers. *)
functor Agree (structure S : TERM_STORE val name : string) =
struct
  structure P = Program (S)
  structure Q = Program (PlainStore)

  fun agrees shared p =
    let
      val s = S.new {shared = shared}
      val q = PlainStore.new {shared = shared}
    in
      map S.number (P.run s p) = map PlainStore.number (Q.run q p) andalso P.dump s = Q.dump q
    end

  val suite =
    Test.describe name
      (map (fn (what, shared) =>
              Test.property what (fn () =>
                Prop.forAllGen (Gen.list (Gen.intRange (0, 999)), Show.list Show.int)
                               (Prop.holds o agrees shared)))
           [("unshared", false), ("shared", true)])
end

structure PlainSuite = StoreSuite (structure S = PlainStore val name = "plain")
structure PlainAgrees = Agree (structure S = TermStore val name = "the store in use against the plain one")

structure PlainParts =
struct
  (* What the plain store alone promises. *)
  val suite =
    Test.it "a part that is not there" (fn () =>
      let
        val s = PlainStore.new {shared = false}
        val n = PlainStore.node (s, PlainStore.var (s, 0))
        fun refuses (what, f) =
          Expect.raises (what, fn PlainStore.NoPart (w, k) => w = what andalso k = TermKind.Var | _ => false,
                         fn () => (ignore (f (s, n)); ()))
      in
        refuses ("body", PlainStore.number o PlainStore.body);
        refuses ("name", PlainStore.name);
        refuses ("text", fn x => String.size (PlainStore.text x))
      end)
end

(* What the packed store has to get right beside what every store has: more terms
   than a chunk and an index begin with, ranges past a byte, numbers past what a
   word holds, its bounds, and marks among all of it.

   `links` is how long the chain of `large` is. It is chosen so that an index
   doubles between the mark and the release: what is entered again then stands
   in another order than it was made in. *)
functor PackedParts (structure S : PACKED_STORE
                     val links : int val least : int val length : int val rounds : int) =
struct
  structure P = Program (S)
  structure Q = Program (PlainStore)

  val eqInt = Expect.eq Int.toString
  fun full (what, f) = Expect.raises (what, fn S.Full => true | _ => false, fn () => ignore (f ()))

  (* Where two samples differ first. *)
  fun difference (xs, ys) =
    case (xs, ys) of
      ([], []) => ""
    | (x :: xs, y :: ys) => if x = y then difference (xs, ys) else x ^ " and not " ^ y
    | (x :: _, []) => x ^ " more"
    | ([], y :: _) => y ^ " less"

  fun same (what, s, q) = Expect.eq (fn x => x) (what, "", fn () => difference (P.sample s, Q.sample q))

  (* A program of n numbers, always the same. *)
  fun numbers n =
    let
      fun go (0, _, ns) = ns
        | go (n, x, ns) =
            let val x = (x * 1103 + 12289) mod 1000003 in go (n - 1, x, x :: ns) end
    in go (n, 1, [])
    end

  (* A chain in which every term is new: more than a chunk of them, and more
     than the indexes begin with. *)
  fun chain (var, lam, app, letIn, n) =
    let
      fun go (i, t) =
        if i = n then ()
        else go (i + 1, case i mod 4 of
                          0 => lam (i, t, var i)
                        | 1 => app (t, t)
                        | 2 => letIn (i, t, var (i mod 7), t)
                        | _ => app (var i, t))
    in go (0, var 0)
    end

  fun large shared () =
    let
      val s = S.new {shared = shared}
      val q = PlainStore.new {shared = shared}
      val () = chain (fn i => S.var (s, i), fn (x, t, b) => S.lam (s, x, t, b), fn (f, a) => S.app (s, f, a),
                      fn (x, t, v, b) => S.letIn (s, x, t, v, b), links)
      val () = chain (fn i => PlainStore.var (q, i), fn (x, t, b) => PlainStore.lam (q, x, t, b),
                      fn (f, a) => PlainStore.app (q, f, a),
                      fn (x, t, v, b) => PlainStore.letIn (q, x, t, v, b), links)
      val m = S.mark s
      val m' = PlainStore.mark q
      val ns = numbers length
      fun more () = (ignore (P.run s ns); ignore (Q.run q ns))
      fun found what = if shared then Expect.that (what, P.findsAll s) else ()
    in
      if shared then eqInt ("the terms before the mark", least, fn () => S.size s) else ();
      same ("a chain", s, q);
      more ();
      same ("with a program", s, q);
      S.release (s, m); PlainStore.release (q, m');
      same ("back at the mark", s, q);
      found "each is found, back at the mark";
      more ();
      same ("and again", s, q);
      found "each is found again"
    end

  (* Pieces of a program, with marks and releases between them. *)
  fun pieces shared ps =
    let
      val s = S.new {shared = shared}
      val q = PlainStore.new {shared = shared}
      fun go ([], _) = true
        | go ((p, act) :: rest, marks) =
            let
              val () = (ignore (P.run s p); ignore (Q.run q p))
              val marks =
                case (act, marks) of
                  (0, _) => (S.mark s, PlainStore.mark q) :: marks
                | (1, (m, m') :: _) => (S.release (s, m); PlainStore.release (q, m'); marks)
                | (2, _ :: (m, m') :: ms) => (S.release (s, m); PlainStore.release (q, m'); (m, m') :: ms)
                | _ => marks
            in
              P.dump s = Q.dump q andalso (not shared orelse P.findsAll s) andalso go (rest, marks)
            end
    in
      go (ps, [])
    end

  fun marks (what, shared) =
    Test.property what (fn () =>
      Prop.forAllGen (Gen.resize 16 (Gen.list (Gen.pair (Gen.resize 60 (Gen.list (Gen.intRange (0, 999))),
                                                         Gen.intRange (0, 3)))),
                      Show.list (Show.pair (Show.list Show.int, Show.int)))
                     (Prop.holds o pieces shared))

  (* Both sides of every number at which something is kept in another way. *)
  fun edges shared () =
    let
      val s = S.new {shared = shared}
      val q = PlainStore.new {shared = shared}
      val top = 536870911
      val vars = [0, 1, 253, 254, 255, 256, 1000, top - 1, top]
      val binders = [0, 1, 2, 3, 4, 5, top]
      fun big (n, d) = IntInf.+ (IntInf.<< (IntInf.fromInt 1, Word.fromInt n), IntInf.fromInt d)
      val naturals = [big (0, 0), big (28, 0), big (29, 0), big (57, 0), big (58, ~1), big (58, 0), big (58, 1), big (62, 0),
                      big (63, 0), big (64, 0), big (121, 5), big (200, ~1)]
      val words = [0w0, 0wx1FFFFFFF, 0wx20000000, 0wx3FFFFFFFFFFFFFF, 0wx400000000000000, 0wx7FFFFFFFFFFFFFFF] : Word64.word list
      (* twice, so that a store that shares has to find them *)
      fun make (var, sort, const, proj, cast, lam, pi, letIn, apps, nat, int, float) =
        app (fn _ =>
          (app (fn i =>
              let
                val v = var i
                val u = sort i
              in
                ignore (const (i, top - i)); ignore (proj (i, top - i, v)); ignore (cast (i, v, u));
                app (fn x =>
                       (ignore (lam (x, v, u)); ignore (lam (x, u, v)); ignore (pi (x, v, u)); ignore (pi (x, u, v));
                        ignore (letIn (x, v, u, v)); ignore (letIn (x, u, v, u)))) binders;
                ignore (apps (u, Vector.fromList [u, v]))
              end) vars;
           app (fn n => ignore (nat n)) naturals;
           app (fn w => (ignore (int w); ignore (float w); ignore (float (Word64.orb (w, 0wx8000000000000000))))) words)) [1, 2]
    in
      make (fn i => S.var (s, i), fn i => S.sort (s, i), fn (c, u) => S.const (s, c, u), fn (p, i, t) => S.proj (s, p, i, t),
            fn (h, t, u) => S.cast (s, h, t, u), fn (x, t, b) => S.lam (s, x, t, b), fn (x, t, b) => S.pi (s, x, t, b),
            fn (x, t, v, b) => S.letIn (s, x, t, v, b), fn (f, v) => S.apps (s, f, v), fn n => S.nat (s, n),
            fn w => S.int (s, w), fn w => S.float (s, w));
      make (fn i => PlainStore.var (q, i), fn i => PlainStore.sort (q, i), fn (c, u) => PlainStore.const (q, c, u),
            fn (p, i, t) => PlainStore.proj (q, p, i, t), fn (h, t, u) => PlainStore.cast (q, h, t, u),
            fn (x, t, b) => PlainStore.lam (q, x, t, b), fn (x, t, b) => PlainStore.pi (q, x, t, b),
            fn (x, t, v, b) => PlainStore.letIn (q, x, t, v, b), fn (f, v) => PlainStore.apps (q, f, v),
            fn n => PlainStore.nat (q, n), fn w => PlainStore.int (q, w), fn w => PlainStore.float (q, w));
      same ("the edges", s, q)
    end

  (* What a mark lets go of is let go of: a store that is used for one thing
     after another takes no more than for the largest of them. *)
  val reuse =
    Test.it "used over and over" (fn () =>
      let
        val s = S.new {shared = true}
        val x = S.var (s, 0)
        val m = S.mark s
        fun fill i =
          if i = 0 then ()
          else
            (ignore (S.str (s, "a string of its own, " ^ Int.toString i));
             ignore (S.apps (s, S.lam (s, 9, x, S.var (s, 300 + i)), Vector.fromList [x, x])); fill (i - 1))
        val many = rounds
        fun rounds 0 = () | rounds n = (fill 200; S.release (s, m); rounds (n - 1))
        fun live () = (Runtime.collect (); #live (Runtime.stats ()))
        val () = rounds 1
        val first = live ()
      in
        rounds many;
        Expect.that ("after many times as much no more than 100 kB", live () - first < 100000);
        eqInt ("and the term before the mark", 1, fn () => S.size s)
      end)

  val bounds =
    Test.it "bounds" (fn () =>
      let
        val top = 536870911
        fun few shared =
          let
            val s = S.bounded {shared = shared, most = 3}
            val x = S.var (s, 0)
            val y = S.app (s, x, x)
            val m = S.mark s
            val z = S.nat (s, IntInf.pow (IntInf.fromInt 2, 80))
          in
            app (fn (what, f) => full (what, f))
              [("a variable more", fn () => S.var (s, 1)),
               ("a node of two more", fn () => S.app (s, y, x)),
               ("a function more", fn () => S.lam (s, 9, x, x)),
               ("a record more", fn () => S.str (s, "x"))];
            eqInt ("it holds what it held", 3, fn () => S.size s);
            Expect.that ("and says so", S.argument (s, S.node (s, y)) = x);
            if shared then Expect.that ("one that is there is found", S.app (s, x, x) = y andalso S.number z = 2) else ();
            S.release (s, m);
            eqInt ("after a release there is room", 2, fn () => S.number (S.var (s, 1)))
          end
        val s = S.new {shared = true}
        val x = S.var (s, 0)
      in
        app few [false, true];
        eqInt ("the most", top, fn () => S.most);
        full ("a variable of 2^29", fn () => S.var (s, top + 1));
        full ("a name of 2^29", fn () => S.const (s, top + 1, 0));
        full ("an instance of 2^29", fn () => S.ind (s, 0, top + 1));
        full ("a binder of 2^29", fn () => S.lam (s, top + 1, x, x));
        full ("a field of 2^29", fn () => S.proj (s, 0, top + 1, x));
        full ("the greatest int", fn () => S.sort (s, valOf Int.maxInt));
        full ("a store of none", fn () => S.var (S.bounded {shared = false, most = 0}, 0));
        Expect.raises ("less than none", fn Domain => true | _ => false,
                       fn () => ignore (S.bounded {shared = false, most = ~1}));
        eqInt ("nothing was added", 1, fn () => S.size s)
      end)

  (* What the index has no part in, and what it has. *)
  val alone = [Test.it "a large store" (large false), Test.it "edges" (edges false), marks ("marks", false)]
  val shared =
    [Test.it "a large store that shares" (large true), Test.it "edges, shared" (edges true),
     marks ("marks, shared", true), reuse, bounds]
end

structure PackedSuite = StoreSuite (structure S = PackedStore val name = "packed")
structure PackedAlone =
  PackedParts (structure S = PackedStore
               (* 21,846 terms double an index, and 16,384 fill a chunk *)
               val links = 14400 val least = 21604 val length = 3000 val rounds = 100)

(* The packed store with hashes that are worth little: one for all, and seven.
   Whatever is looked for is then among all that is there, or among a part of
   it, so that nodes are told apart by what they say alone, and what is taken
   out of an index leaves a hole before others. 683 terms double an index. *)
structure OneHash = PackedStoreFn (fun hash _ = 0w0)
structure SevenHashes = PackedStoreFn (fun hash w = (w mod 0w7) * 0wx40000000 * 0w1021)
structure OneSuite = StoreSuite (structure S = OneHash val name = "one hash")
structure OneAlone =
  PackedParts (structure S = OneHash
               val links = 420 val least = 634 val length = 1500 val rounds = 3)
structure SevenSuite = StoreSuite (structure S = SevenHashes val name = "seven hashes")
structure SevenAlone =
  PackedParts (structure S = SevenHashes
               val links = 420 val least = 634 val length = 1500 val rounds = 3)

structure TermStoreMain =
  Main (struct
          val name = "language/cic/term_store"
          val tests = Test.describe name [PlainSuite.suite, PackedSuite.suite, PlainAgrees.suite, PlainParts.suite, Test.describe "packed alone" (PackedAlone.alone @ PackedAlone.shared),
                                          OneSuite.suite, Test.describe "one hash alone" OneAlone.shared,
                                          SevenSuite.suite, Test.describe "seven hashes alone" SevenAlone.shared]
        end)
val () = TermStoreMain.main ()
