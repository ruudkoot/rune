(* Programs of Standard ML drawn at random, for the back end
   (docs/testing.md, Random programs): typed by construction, with effects.

   A program is refs, arrays and exceptions of the top level, functions that
   read and write them and call the functions before them, and for each
   function some calls, a line of output for each with what it gave or
   raised, and the state after. Every loop has a bound, no function calls
   itself but in such a loop, and what a call costs is counted as it is made,
   so that every program ends.

   What is drawn is a tree of terms, each with its type, and not a text: a
   program that shows a fault is made smaller by taking terms out of it
   (RandomCut), and what is left is well typed still. Every name that a
   program binds is another, so that a term may stand wherever the names it
   uses are bound. *)
structure RandomSml =
struct
  structure P = PropertySource

  datatype ty = Int | Word | Bool | Real | Char | I64 | W64 | Big | Data | Kind | Str | List
              | Ints | Reals | Bytes | Datas | Vec
              | Ref of ty | Fun of ty list * ty | Tuple of ty list | Unit
  (* V uses a name that the program binds, B binds one. The parts K (n, _) of
     one n in one term go together: one binding of many and its uses. *)
  datatype term = T of ty * part list
       and part = S of string | V of string | B of string | E of term | K of int * part list

  fun name t =
    case t of
      Int => "int" | Word => "word" | Bool => "bool" | Real => "real" | Char => "char" | I64 => "Int64.int" | W64 => "Word64.word"
    | Big => "IntInf.int" | Data => "data" | Kind => "kind" | Str => "string" | List => "int list" | Ints => "int array"
    | Reals => "RealArray.array" | Bytes => "CharArray.array" | Datas => "data array" | Vec => "int vector" | Unit => "unit"
    | Ref t => name t ^ " ref"
    | Fun (ts, r) => "(" ^ String.concat (List.map (fn t => name t ^ " -> ") ts) ^ name r ^ ")"
    | Tuple ts => "(" ^ String.concatWith " * " (List.map name ts) ^ ")"

  (* ---- drawing: each draw reads a node of its own of the seed's source *)
  val source = ref (P.new (0w0, 0, [], []))
  val drawn = ref 0
  val names = ref 0
  val cost = ref 0
  fun draw g = (drawn := !drawn + 1; Gen.draw g (!source, P.child (P.root, !drawn)))
  fun below n = draw (Gen.elements (Vector.tabulate (n, fn i => i)))
  fun chance (k, n) = below n < k
  fun pick xs = List.nth (xs, below (List.length xs))
  fun weighted ws =
    let
      fun find (_, []) = raise Empty
        | find (k, (w, x) :: rest) = if k < w then x else find (k - w, rest)
    in find (below (List.foldl (fn ((w, _), n) => w + n) 0 ws), ws) end
  fun choose ws = weighted ws ()
  fun some (n, f) = List.tabulate (n, fn _ => f ())
  fun i n = Int.toString n
  fun fresh p = (names := !names + 1; p ^ i (!names))

  (* a term of a text with a % for each of its parts *)
  fun parts (text, ps) =
    let
      fun go (s :: ss, p :: ps) = S s :: p :: go (ss, ps)
        | go ([s], []) = [S s]
        | go _ = raise Fail ("not as many parts: " ^ text)
    in go (String.fields (fn c => c = #"%") text, ps) end
  fun fill (t, text, ps) = T (t, parts (text, ps))
  fun between s [] = []
    | between s [p] = p
    | between s (p :: ps) = p @ S s :: between s ps
  fun formal (x, t) = [B x, S (" : " ^ name t)]

  (* ---- where a term stands *)
  type function = {name : string, args : ty list, result : ty, curried : bool, cost : int}
  type ctx = {env : (string * ty) list, fns : function list, depth : int,
              mult : int,                            (* how often it is evaluated in a call, at the most *)
              light : bool,                          (* in a closure that anyone may call: it calls nothing and has no loop *)
              over : (ty * string * string) list}    (* the arrays that loops go over, each with its loop's counter *)
  fun deeper ({env, fns, depth, mult, light, over} : ctx) = {env = env, fns = fns, depth = depth - 1, mult = mult, light = light, over = over}
  fun at n ({env, fns, depth, mult, light, over} : ctx) = {env = env, fns = fns, depth = Int.min (depth, n), mult = mult, light = light, over = over}
  fun bind (vs, {env, fns, depth, mult, light, over} : ctx) = {env = vs @ env, fns = fns, depth = depth, mult = mult, light = light, over = over}
  fun times (k, {env, fns, depth, mult, light, over} : ctx) = {env = env, fns = fns, depth = depth, mult = k * mult, light = light, over = over}
  fun along (o', {env, fns, depth, mult, light, over} : ctx) = {env = env, fns = fns, depth = depth, mult = mult, light = light, over = o' @ over}
  fun lighter ({env, depth, mult, ...} : ctx) = {env = env, fns = [], depth = Int.min (depth, 2), mult = 20 * mult, light = true, over = []}
  fun vars (c : ctx, t) = List.mapPartial (fn (x, u) => if u = t then SOME x else NONE) (#env c)
  val affordable = 1500

  (* ---- constants *)
  fun constant t : term =
    let
      fun text s = T (t, [S s])
      fun signed ty ns = text ("(" ^ pick ns ^ " : " ^ ty ^ ")")
    in
      case t of
        Int => choose [(6, fn () => text (i (below 10))), (2, fn () => text (i (draw (Gen.intRange (~300, 300))))), (1, fn () => text (i (draw Gen.int))),
                       (1, fn () => text (pick ["4611686018427387903", "~4611686018427387904", "~1", "1073741824", "4611686018427387902", "2147483648"]))]
      | Word => choose [(6, fn () => text ("0w" ^ i (below 10))), (1, fn () => text ("0wx" ^ Word.toString (draw Gen.word))),
                        (1, fn () => text (pick ["0wx7FFFFFFFFFFFFFFF", "0wx4000000000000000", "0w62", "0w63", "0w64", "0wxFFFFFFFF", "0wxFF"]))]
      | Bool => text (pick ["false", "true"])
      | Real => text (pick ["0.0", "1.0", "~1.5", "0.1", "3.0", "~0.0", "1E300", "1E~300", "(1.0 / 0.0)", "(0.0 / 0.0)", "4503599627370497.5", "1E10"])
      | Char => text (pick ["#\"a\"", "#\"b\"", "#\"z\"", "#\"0\"", "#\"\\000\"", "#\"\\255\""])
      | I64 => if chance (5, 7) then signed "Int64.int" [i (below 19 - 9)]
               else signed "Int64.int" ["9223372036854775807", "~9223372036854775808", "4611686018427387904", "~4611686018427387904", "~4611686018427387905", "4611686018427387903"]
      | W64 => if chance (5, 7) then signed "Word64.word" ["0w" ^ i (below 10)]
               else signed "Word64.word" ["0wxFFFFFFFFFFFFFFFF", "0wx8000000000000000", "0wx7FFFFFFFFFFFFFFF", "0wx4000000000000000"]
      | Big => if chance (5, 7) then signed "IntInf.int" [i (below 19 - 9)]
               else signed "IntInf.int" ["4611686018427387904", "~4611686018427387905", "4611686018427387903", "~4611686018427387904", "340282366920938463463374607431768211456"]
      | Data => text "Nought"
      | Kind => text (pick ["K0", "K1", "K2"])
      | Str => text (pick ["\"\"", "\"abc\"", "\"zebra\"", "\"a\\000b\""])
      | List => text (pick ["[]", "[1]", "[3, ~4, 5]"])
      | Unit => text "()"
      | Ref u => fill (t, "(ref %)", [E (constant u)])
      | Fun (us, r) => T (t, S "(" :: List.map (fn _ => S "fn _ => ") us @ [E (constant r), S ")"])
      | Tuple us => T (t, S "(" :: between ", " (List.map (fn u => [E (constant u)]) us) @ [S ")"])
      | Ints => text "(Array.array (3, 1))"
      | Reals => text "(RealArray.array (3, 1.0))"
      | Bytes => text "(CharArray.array (3, #\"c\"))"
      | Datas => text "(Array.array (3, One 1))"
      | Vec => text "(Vector.fromList [1, 2])"
    end
  (* the simplest of a type, which a term is cut down to *)
  fun least t : term =
    case t of
      Int => T (t, [S "1"]) | Word => T (t, [S "0w1"]) | Bool => T (t, [S "true"]) | Real => T (t, [S "1.0"]) | Char => T (t, [S "#\"a\""])
    | I64 => T (t, [S "(1 : Int64.int)"]) | W64 => T (t, [S "(0w1 : Word64.word)"]) | Big => T (t, [S "(1 : IntInf.int)"])
    | Kind => T (t, [S "K0"]) | Str => T (t, [S "\"\""]) | List => T (t, [S "[]"])
    | Ref u => fill (t, "(ref %)", [E (least u)])
    | Fun (us, r) => T (t, S "(" :: List.map (fn _ => S "fn _ => ") us @ [E (least r), S ")"])
    | Tuple us => T (t, S "(" :: between ", " (List.map (fn u => [E (least u)]) us) @ [S ")"])
    | _ => constant t

  (* a leaf: a variable twice as often as a constant, and always of what has
     a state, or is a function *)
  fun leaf (c : ctx, t) : term =
    case (vars (c, t), t) of
      ([], Tuple us) => T (t, S "(" :: between ", " (List.map (fn u => [E (leaf (c, u))]) us) @ [S ")"])
    | ([], Ref u) => fill (t, "(ref %)", [E (leaf (c, u))])
    | ([], _) => constant t
    | (vs, _) =>
        if chance (2, 3) orelse List.exists (fn u => u = t) [Ints, Reals, Bytes, Datas, Vec] orelse (case t of Ref _ => true | Fun _ => true | _ => false)
        then T (t, [V (pick vs)]) else constant t

  val plain = [Int, Int, Word, Real, Char, I64, W64, Big, Data, Kind, Bool, Str, List]
  (* what a machine has in a register of its own *)
  val raw = [Int, Int, Word, Word, Real, Real, I64, I64, W64, Str]
  val closures = [("c1", Fun ([Int, Int, Int], Int)), ("c2", Fun ([Real, Int], Real)), ("c3", Fun ([I64, Word, Int, I64], I64)), ("c4", Fun ([Word, Word], Word))]
  val lengthOf = fn Ints => "Array.length" | Datas => "Array.length" | Vec => "Vector.length" | Str => "size" | Reals => "RealArray.length" | _ => "CharArray.length"

  (* what a value leaves in the word g5, so that it is read: a few
     instructions in line, or a call *)
  fun hashed (x, t) =
    parts (case t of
             Int => "Word.fromInt %" | Word => "%" | Real => if chance (1, 2) then "(if % < 0.5 then 0w3 else 0w1)" else "hashReal %"
           | I64 => if chance (1, 2) then "(if % < 4 then 0w5 else 0w2)" else "hashI64 %" | W64 => "Word.fromLarge %" | Char => "Word.fromInt (ord %)"
           | Bool => "(if % then 0w7 else 0w4)" | Str => "Word.fromInt (size %)" | Big => "hashBig %" | Data => "hashData %" | Kind => "hashKind %"
           | List => "Word.fromInt (length %)" | _ => "(ignore %; 0w6)", [V x])
  (* a statement that reads all of these; each goes with its number *)
  fun readAll xs =
    let fun one (k, (x, t)) = K (k, S " + " :: hashed (x, t))
    in T (Unit, S "g5 := !g5 * 0w31" :: ListPair.map one (List.tabulate (List.length xs, fn k => k), xs)) end

  (* two options of the generator: suspensions, and functions that C calls *)
  val suspensions = ref false
  val callbacks = ref false

  fun exp (c : ctx, t) : term =
    (cost := !cost + #mult c;
     if #depth c <= 0 then leaf (c, t)
     else choose ((if #depth c > 3 then 0 else 3, fn () => leaf (c, t)) :: common (c, t) @ special (c, t)))

  (* what gives a value of any type *)
  and common (c : ctx, t) : (int * (unit -> term)) list =
    let
      val d = deeper c
      fun e u = E (exp (d, u))
      fun under vs = E (exp (bind (vs, d), t))
      fun form text ps = fill (t, text, ps)
      fun unless b w = if b then 0 else w
      val light = #light c
      val busy = light orelse #mult c > 100
      val callable = List.filter (fn f : function => #result f = t andalso #cost f * #mult c < affordable) (#fns c)
      val known = List.filter (fn (_, u) => case u of Fun (_, r) => r = t | Ref (Fun (_, r)) => r = t | _ => false) (#env c)
      val word = List.exists (fn u => u = t) [Int, I64, Real, Word, W64]
    in
      [(2, fn () => form "(if % then % else %)" [e Bool, e t, e t]),
       (3, fn () => let val u = pick plain val x = fresh "x" val a = e u in form "(let val % = % in % end)" [B x, a, under [(x, u)]] end),
       (3, fn () => form "(%; %)" [E (kept d), e t]),
       (1, fn () => let val a = e t in form ("(% handle " ^ pick ["Overflow", "Subscript", "Div", "_"] ^ " => %)") [a, e t] end),
       (1, fn () => let val a = e t val n = fresh "n" in form "(% handle Mine % => %)" [a, B n, under [(n, Int)]] end),
       (unless light 3, fn () => loop (d, t)),
       (unless busy 1, fn () => recursion (d, t)),
       (unless busy 1, fn () => pairOfLoops (d, t)),
       (unless (busy orelse #depth c < 3) 1, fn () => wideLoop (d, t)),
       (unless (busy orelse #depth c < 3) 1, fn () => wideLet (d, t)),
       (1, fn () => dense (d, t)),
       (1, fn () => let val a = e Data val b = e t val n = fresh "n" val x = under [(n, Int)] val m = fresh "n" val y = fresh "y"
                    in form "(case % of Nought => % | One % => % | Two (%, %) => %)" [a, b, B n, x, B m, B y, under [(m, Int), (y, I64)]] end),
       (1, fn () => kinds (d, t)),
       (1, fn () => let val a = e Str val ss = pick [["", "abc", "zebra"], ["a", "b", "c", "d"], ["abc", "abd"]]
                    in T (t, parts ("(case % of ", [a]) @ List.concat (List.map (fn s => [S ("\"" ^ s ^ "\" => "), E (leaf (d, t)), S " | "]) ss)
                             @ parts ("_ => %)", [e t])) end),
       (1, fn () => let val us = (case List.mapPartial (fn f : function => case #result f of Tuple us => SOME us | _ => NONE) (#fns c) of
                                    [] => some (2 + below 4, fn () => pick plain) | uss => pick uss)
                        val a = e (Tuple us) val xs = List.map (fn u => (fresh "x", u)) us
                    in T (t, S "(case " :: a :: S " of (" :: between ", " (List.map (fn (x, _) => [B x]) xs) @ parts (") => %)", [under xs])) end),
       (unless light 1, fn () => local' (d, t)),
       (unless busy 1, fn () => fold (d, t)),
       (if null callable then 0 else 5, fn () => call (c, pick callable)),
       (if light orelse null known then 0 else 2, fn () =>
          let val (f, u) = pick known val (us, f) = case u of Fun (us, _) => (us, [V f]) | Ref (Fun (us, _)) => (us, [S "(!", V f, S ")"]) | _ => raise Match
          in cost := !cost + 20 * #mult c; T (t, S "(" :: f @ List.concat (List.map (fn u => [S " ", e u]) us) @ [S ")"]) end),
       (if null (vars (c, Ref t)) then 0 else 5, fn () => form "(!%)" [V (pick (vars (c, Ref t)))]),
       (if List.exists (fn u => u = t) [Int, Real, Char, Data] then 3 else 0, fn () => twice (d, t)),
       (if word andalso #depth c < 4 then 1 else 0, fn () => form "(raise Mine %)" [e Int]),
       (if word then 1 else 0, fn () => let val n = pick ["0", "1", "2", "3"] in form ("(nth (" ^ n ^ ", [%, %, %]))") [e t, e t, e t] end),
       (if word then 2 else 0, fn () =>
          let val x = fresh "x" val first = e t val inner = bind ([(x, Ref t)], d) val a = e t val s = E (stm inner)
          in form "(let val % = ref % in ((% := %; %; %) handle Overflow => !% | Subscript => !%) end)" [B x, first, V x, a, s, E (exp (inner, t)), V x, V x] end),
       (if !suspensions andalso not light then 2 else 0, fn () =>
          let val x = fresh "z" val a = E (exp (lighter d, t)) in form ("(let val % = delay (fn () => %) in (%; force % : " ^ name t ^ ") end)") [B x, a, E (stm d), V x] end),
       (if !callbacks andalso not busy then 1 else 0, fn () => form "(through (fn () => %))" [e t])]
    end

  (* an element read, something written, and the same element read again:
     what is known of memory *)
  and twice (c : ctx, t) =
    let
      val (f, arrays) = case t of Int => ("Array", Ints) | Real => ("RealArray", Reals) | Data => ("Array", Datas) | _ => ("CharArray", Bytes)
      val (a, k) = place (c, arrays)
      val x = fresh "x"
      val read = [S (f ^ ".sub ("), E a, S ", ", E k, S ")"]
      val w = choose [(2, fn () => let val b = leaf (c, arrays) in fill (Unit, f ^ ".copy {src = %, dst = %, di = " ^ pick ["0", "0", "1"] ^ "}", [E b, E a]) end),
                      (2, fn () => let val b = leaf (c, arrays) val k = index c in fill (Unit, f ^ ".update (%, %, %)", [E b, E k, E (exp (deeper c, t))]) end),
                      (2, fn () => stm c)]
      val inner = bind ([(x, t)], c)
      val b = exp (deeper inner, t)
    in
      T (t, S "(let val " :: B x :: S " = " :: read @ S " in (" :: E w :: S "; if "
            :: (if t = Real then S "Real.== (" :: V x :: S ", " :: read @ [S ")"] else V x :: S " = " :: read)
            @ [S " then ", E b, S " else ", E (leaf (inner, t)), S ") end)"])
    end

  and call (c : ctx, f : function) =
    let
      val () = cost := !cost + #cost f * #mult c
      val args = List.map (fn t => [E (exp (deeper c, t))]) (#args f)
    in T (#result f, if #curried f then S "(" :: V (#name f) :: S " " :: between " " args @ [S ")"]
                     else S "(" :: V (#name f) :: S " (" :: between ", " args @ [S "))"]) end

  (* a closure of any arity at each of its steps, which may do something
     between two of them: one that is called with what it takes and more *)
  and lambda (c : ctx, ts, r) : term =
    let
      fun go (c, []) = exp (c, r)
        | go (c, t :: ts) =
            let
              val x = fresh "p" val inner = bind ([(x, t)], c)
              val f = T (Fun (t :: ts, r), S "(fn (" :: formal (x, t) @ [S ") => ", E (go (inner, ts)), S ")"])
            in f end
      fun between' (c, []) = go (c, [])
        | between' (c, t :: ts) =
            let val x = fresh "p" val inner = bind ([(x, t)], c)
                val rest =
                  if null ts orelse chance (1, 2) then between' (inner, ts)
                  else if chance (1, 2) then let val s = stm inner in fill (Fun (ts, r), "(%; %)", [E s, E (between' (inner, ts))]) end
                  else let val u = pick plain val y = fresh "x" val a = exp (deeper inner, u)
                       in fill (Fun (ts, r), "(let val % = % in % end)", [B y, E a, E (between' (bind ([(y, u)], inner), ts))]) end
            in T (Fun (t :: ts, r), S "(fn (" :: formal (x, t) @ [S ") => ", E rest, S ")"]) end
    in between' (lighter c, ts) end

  (* a function of the term's own, curried or not, that reads its variables;
     and the term that may call it, give it away or give it less than it takes *)
  and local' (c : ctx, t) =
    let
      val (ts, r) = case pick closures of (_, Fun (ts, r)) => if chance (1, 2) then (ts, r) else (some (1 + below 3, fn () => pick plain), t) | _ => raise Match
      val h = fresh "h"
      val ps = List.map (fn t => (fresh "p", t)) ts
      val body = exp (bind (ps, lighter c), r)
    in
      T (t, S "(let fun " :: B h :: List.concat (List.map (fn p => S " (" :: formal p @ [S ")"]) ps) @ S (" : " ^ name r ^ " = ") :: E body
            :: S " in " :: [E (exp (bind ([(h, Fun (ts, r))], c), t)), S " end)"])
    end

  and dense (c : ctx, t) =
    let
      val n = 2 + below 9
      val from = pick [0, 0, 1, ~3]
      val step = pick [1, 1, 1, 2, 50]
      val a = exp (c, Int)
      val cases = List.tabulate (n, fn k => [S (i (from + k * step) ^ " => "), E (if k < 3 then exp (c, t) else leaf (c, t)), S " | "])
    in T (t, S "(case " :: E a :: S " of " :: List.concat cases @ [S "_ => ", E (exp (c, t)), S ")"]) end

  and kinds (c : ctx, t) =
    let
      fun one (con, us) = let val xs = List.map (fn u => (fresh "q", u)) us
                          in [S con, S (if null us then "" else " ("), S ""] @ between ", " (List.map (fn (x, _) => [B x]) xs)
                             @ [S (if null us then " => " else ") => "), E (exp (bind (xs, at 1 c), t))] end
      val all = [("K0", []), ("K1", []), ("K2", []), ("K3", [Int]), ("K4", [Real]), ("K5", [I64, Int]), ("K6", [List]), ("K7", [Str, Word]), ("K8", [Data])]
      val a = exp (c, Kind)
      (* all of them, or some and a last for the others *)
      val cases = if chance (1, 2) then between " | " (List.map one all)
                  else let val cs = List.filter (fn _ => chance (1, 2)) all in between " | " (List.map one cs @ [[S "_ => ", E (exp (c, t))]]) end
    in T (t, S "(case " :: E a :: S " of " :: cases @ [S ")"]) end

  (* an index: small or a loop's counter for the most part, so that most are
     of the array *)
  and index (c : ctx) : term =
    let
      val ks = List.filter (String.isPrefix "k") (vars (c, Int))
      fun near s = fill (Int, s, [V (pick ks)])
    in
      choose ([(4, fn () => T (Int, [S (pick ["0", "1", "2", "3"])])), (if #depth c > 1 then 1 else 0, fn () => exp (deeper c, Int))]
              @ (if null ks then [] else [(6, fn () => near "%"), (2, fn () => near "(% + 1)"), (1, fn () => near "(% - 1)")]))
    end
  (* an array and an index into it: where a loop goes over one, half the
     time that one, at the counter or next to it *)
  and place (c : ctx, t) : term * term =
    case List.filter (fn (u, _, _) => u = t) (#over c) of
      [] => let val a = leaf (c, t) in (a, index c) end
    | vs => if chance (1, 2) then let val a = leaf (c, t) in (a, index c) end
            else let val (_, v, k) = pick vs in (T (t, [V v]), fill (Int, pick ["%", "%", "(% + 1)", "(% - 1)"], [V k])) end

  (* what gives a value of one type *)
  and special (c : ctx, t) : (int * (unit -> term)) list =
    let
      val d = deeper c
      fun e u = E (exp (d, u))
      fun form text ps = fill (t, text, ps)
      fun two (w, u, ops) = (w, fn () => let val a = e u in form ("(% " ^ pick ops ^ " %)") [a, e u] end)
      fun fun2 (w, f, u, v) = (w, fn () => let val a = e u in form ("(" ^ f ^ " (%, %))") [a, e v] end)
      fun fun1 (w, f, u) = (w, fn () => form ("(" ^ f ^ " %)") [e u])
      fun sub (w, f, u) = (w, fn () => let val (a, k) = place (c, u) in form ("(" ^ f ^ " (%, %))") [E a, E k] end)
    in
      case t of
        Int => [two (8, Int, ["+", "-", "*"]), two (3, Int, ["div", "mod"]), fun2 (1, "Int.quot", Int, Int), fun2 (1, "Int.rem", Int, Int), fun1 (1, "~", Int), fun1 (1, "abs", Int),
                (3, fn () => let val a = e Int in let val (before', after) = pick [("(% div ", ")"), ("(% mod ", ")"), ("(Int.quot (%, ", "))"), ("(Int.rem (%, ", "))")]
                                            in form (before' ^ pick ["2", "3", "7", "8", "10", "~2", "~5", "1000"] ^ after) [a] end end),
                sub (6, "Array.sub", Ints), sub (3, "Vector.sub", Vec), fun1 (1, "ord", Char), fun1 (1, "Word.toIntX", Word), fun1 (1, "Word.toInt", Word), fun1 (2, "Int64.toInt", I64),
                fun1 (1, "Word64.toInt", W64), fun1 (1, "IntInf.toInt", Big), fun1 (1, "trunc", Real), fun1 (1, "floor", Real), fun2 (1, "Int.max", Int, Int), fun1 (1, "length", List), fun1 (1, "hd", List),
                (1, fn () => let val u = pick [Ints, Reals, Bytes, Vec, Str] in form ("(" ^ lengthOf u ^ " %)") [E (leaf (c, u))] end),
                (2, fn () => form ("(" ^ pick ["!m1 + ", "!m2 - ", "~3 + !m2 - ", "2 * !m1 - ", "4 + !m1 - "] ^ i (1 + below 9) ^ ")") [])]
      | Word => [two (5, Word, ["+", "-", "*"]), two (1, Word, ["div", "mod"]), fun2 (2, "Word.andb", Word, Word), fun2 (1, "Word.orb", Word, Word), fun2 (1, "Word.xorb", Word, Word), fun1 (1, "Word.notb", Word),
                 fun2 (2, "Word.<<", Word, Word), fun2 (2, "Word.>>", Word, Word), fun2 (1, "Word.~>>", Word, Word), fun1 (2, "Word.fromInt", Int), fun1 (1, "Word.fromLarge", W64),
                 (1, fn () => form (pick ["(Word.<< (%, 0w3))", "(Word.>> (%, 0w5))", "(% div 0w10)", "(% mod 0w8)", "(Word.andb (%, 0w255))"]) [e Word])]
      | Bool => [two (5, Int, ["<", "<=", ">", ">=", "=", "<>"]), two (1, Word, ["<", "<=", ">", ">=", "="]), two (1, Real, ["<", "<=", ">", ">="]), two (1, Char, ["<", "=", ">="]), two (2, I64, ["<", "<=", ">", ">=", "=", "<>"]),
                 two (1, W64, ["<", "<=", ">", ">=", "="]), two (1, Big, ["<", "<=", ">", "="]), two (1, Str, ["<", "=", ">="]), two (1, Data, ["=", "<>"]), fun2 (1, "Real.==", Real, Real), fun1 (1, "not", Bool),
                 fun1 (1, "null", List), two (1, Bool, ["andalso", "orelse"]), (1, fn () => form "(case % of K3 _ => true | K7 _ => true | K1 => true | _ => false)" [e Kind])]
      | Real => [two (8, Real, ["+", "-", "*", "/"]), fun1 (1, "~", Real), fun1 (1, "abs", Real), fun1 (2, "real", Int), sub (6, "RealArray.sub", Reals), fun1 (1, "Math.sqrt", Real), fun2 (1, "Real.max", Real, Real)]
      | Char => [fun1 (1, "chr", Int), sub (5, "CharArray.sub", Bytes), sub (3, "String.sub", Str)]
      | I64 => [two (7, I64, ["+", "-", "*"]), two (2, I64, ["div", "mod"]), fun2 (1, "Int64.quot", I64, I64), fun1 (1, "~", I64), fun1 (1, "abs", I64), fun1 (3, "Int64.fromInt", Int),
                (1, fn () => form (pick ["(% div 3)", "(% mod 8)", "(% * 5)"]) [e I64]), (1, fn () => form ("(" ^ pick ["!m3 + ", "~1 - !m3 - "] ^ i (1 + below 9) ^ ")") [])]
      | W64 => [two (5, W64, ["+", "-", "*"]), two (1, W64, ["div", "mod"]), fun2 (2, "Word64.andb", W64, W64), fun2 (1, "Word64.xorb", W64, W64), fun2 (2, "Word64.<<", W64, Word), fun2 (2, "Word64.>>", W64, Word),
                fun2 (1, "Word64.~>>", W64, Word), fun1 (2, "Word64.fromInt", Int), fun1 (1, "(Word64.fromLargeInt o Int64.toLarge)", I64), fun1 (1, "Word.toLarge", Word)]
      | Big => [two (5, Big, ["+", "-"]), fun2 (2, "times", Big, Big), two (2, Big, ["div", "mod"]), fun2 (1, "IntInf.quot", Big, Big), fun2 (1, "IntInf.rem", Big, Big), fun1 (3, "IntInf.fromInt", Int), fun1 (1, "~", Big),
                fun1 (1, "Int64.toLarge", I64)]
      | Data => [fun1 (2, "One", Int), fun2 (2, "Two", Int, I64), sub (3, "Array.sub", Datas)]
      | Kind => [fun1 (1, "K3", Int), fun1 (1, "K4", Real), fun2 (1, "K5", I64, Int), fun1 (1, "K6", List), fun2 (1, "K7", Str, Word), fun1 (1, "K8", Data)]
      | Str => [fun2 (2, "cat", Str, Str), fun1 (1, "str", Char), fun1 (1, "Int.toString", Int), (1, fn () => let val a = e Str val k = index c in form "(String.substring (%, %, 1))" [a, E k] end)]
      | List => [(3, fn () => let val a = e Int in form "(% :: %)" [a, e List] end), fun1 (1, "rev", List), fun1 (1, "tl", List),
                 (1, fn () => let val x = fresh "x" val f = exp (bind ([(x, Int)], lighter d), Int) in form "(List.map (fn % => %) %)" [B x, E f, e List] end)]
      | Tuple us => [(6, fn () => T (t, S "(" :: between ", " (List.map (fn u => [e u]) us) @ [S ")"]))]
      | Fun (us, r) =>
          (6, fn () => lambda (d, us, r))
          :: (case List.filter (fn (_, v) => case v of Fun (_ :: vs, r') => vs = us andalso r' = r | _ => false) (#env c) of
                [] => []
              | hs => [(4, fn () => let val (h, v) = pick hs in form "(% %)" [V h, e (case v of Fun (v :: _, _) => v | _ => raise Match)] end)])
      | _ => []
    end

  (* a statement after which the term goes on, whatever it raises, half the time *)
  and kept (c : ctx) = let val s = stm c in if chance (1, 2) then fill (Unit, "(% handle _ => ())", [E s]) else s end
  (* a statement: what writes *)
  and stm (c : ctx) : term =
    let
      val d = deeper c
      fun e t = E (exp (d, t))
      fun form text ps = fill (Unit, text, ps)
      fun update (w, f, t, u) = (w, fn () => let val (a, k) = place (c, t) in form (f ^ " (%, %, %)") [E a, E k, e u] end)
      fun copy (w, f, t) = (w, fn () => let val a = leaf (c, t) val b = leaf (c, t) in form (f ^ " {src = %, dst = %, di = " ^ pick ["0", "0", "1"] ^ "}") [E a, E b] end)
      fun set (w, t, text) = (if null (vars (c, Ref t)) then 0 else w, fn () => let val v = pick (vars (c, Ref t)) in form text [V v, e t] end)
      val calls = List.filter (fn f : function => #cost f * #mult c < affordable) (#fns c)
    in
      cost := !cost + #mult c;
      if #depth c <= 0 then (case vars (c, Ref Int) of [] => form "()" [] | vs => if chance (1, 3) then form "()" [] else let val v = pick vs in form "% := !% + 1" [V v, V v] end)
      else choose
        [(1, fn () => form "()" []), update (4, "Array.update", Ints, Int), update (3, "RealArray.update", Reals, Real), update (3, "CharArray.update", Bytes, Char), update (2, "Array.update", Datas, Data),
         copy (1, "CharArray.copy", Bytes), copy (1, "RealArray.copy", Reals), copy (1, "Array.copy", Ints),
         (2, fn () => let val a = E (kept d) in form "(%; %)" [a, E (stm d)] end), (1, fn () => let val a = e Bool in form "(if % then % else ())" [a, E (stm d)] end),
         (if #light c then 0 else 2, fn () => let val k = fresh "k" in form ("(each (" ^ pick ["2", "3", "5", "9"] ^ ", fn % => %))") [B k, E (kept (bind ([(k, Int)], times (9, d))))] end),
         set (4, Int, "% := %"), set (2, I64, "% := %"), set (2, Real, "% := %"), set (1, Word, "% := %"), set (1, Big, "% := %"), set (1, Kind, "% := %"), set (1, Str, "% := %"), set (1, List, "% := cut %"),
         (2, fn () => let val (c', u) = pick closures in form (c' ^ " := %") [e u] end),
         (if null calls then 0 else 3, fn () => form "ignore %" [E (call (c, pick calls))])]
    end

  (* a loop of one to three values more than its counter, which goes up, or
     down, or to an array's end *)
  and loop (c : ctx, t) =
    let
      val k = fresh "k" val go = fresh "go"
      val ends = List.concat (List.map (fn u => List.map (fn v => (u, v)) (vars (c, u))) [Ints, Reals, Bytes, Vec, Str, Datas])
      val (from, stop, step, over) =
        choose [(4, fn () => ("0", [S " >= 7"], " + 1", [])), (2, fn () => ("8", [S " <= 0"], " - 1", [])), (2, fn () => ("8", [S " < 0"], " - 1", [])), (1, fn () => ("0", [S " > 5"], " + 2", [])),
                (1, fn () => ("1", [S " >= 9"], " + 1", [])),
                (if null ends then 0 else 12, fn () => let val (u, v) = pick ends in (pick ["0", "0", "1"], [S (" >= " ^ lengthOf u ^ " "), V v], " + 1", [(u, v, k)]) end)]
      val ts = t :: some (below 3, fn () => pick [Int, Real, I64, W64, Word, Int, I64])
      val xs = List.map (fn t => (fresh "x", t)) ts
      val starts = List.map (fn t => [E (leaf (c, t))]) ts
      val inner = along (over, bind ((k, Int) :: xs, times (9, c)))
      val s = if chance (1, 2) then [E (stm inner), S "; "] else [S "(); "]
      val next = List.map (fn t => [E (exp (inner, t))]) ts
    in
      T (t, S "(let fun " :: B go :: S " (" :: between ", " (List.map formal ((k, Int) :: xs)) @ S ") = if " :: V k :: stop @ S " then " :: V (#1 (hd xs)) :: S " else (" :: s
            @ V go :: S " (" :: between ", " ([V k, S step] :: next) @ S (")) in ") :: V go :: S " (" :: between ", " ([S from] :: starts) @ [S ") end)"])
    end

  (* a recursion that goes on after its call: a few turns of much, or many of
     little, for which the stack grows *)
  and recursion (c : ctx, t) =
    let
      val k = fresh "k" val go = fresh "go" val x = fresh "x" val y = fresh "y"
      val deep = #mult c = 1 andalso chance (1, 8)
      val start = leaf (c, t)
      val inner = bind ([(k, Int), (x, t)], if deep then times (200, at 0 c) else times (9, c))
      val next = exp (inner, t)
      val after = exp (bind ([(y, t)], inner), t)
    in
      fill (t, "(let fun % (% : int, % : " ^ name t ^ ") = if % <= 0 then % else let val % = % (% - 1, %) in % end in % (" ^ (if deep then "4000" else i (1 + below 9)) ^ ", %) end)",
            [B go, B k, B x, V k, V x, B y, V go, V k, E next, E after, V go, E start])
    end

  (* the values of a jump: another of the type for the most part, so that
     they move round, or one made of two *)
  and moved (c : ctx, xs) (x, t) : term =
    let
      val same = List.mapPartial (fn (y, u) => if u = t then SOME y else NONE) xs
      fun v () = V (pick same)
    in
      choose [(4, fn () => T (t, [v ()])), (1, fn () => T (t, [V x])), (1, fn () => exp (at 1 c, t)),
              (3, fn () => case t of
                             Int => let val a = v () in fill (t, pick ["(% div 3 + % div 3)", "(Int.min (%, %) + 1)", "(% mod 1000 - % mod 77)"], [a, v ()]) end
                           | Word => let val a = v () in fill (t, pick ["(% + %)", "(% * %)", "(Word.xorb (%, %))", "(% - %)"], [a, v ()]) end
                           | Real => let val a = v () in fill (t, pick ["(% + %)", "(% * %)", "(% - %)"], [a, v ()]) end
                           | I64 => let val a = v () in fill (t, pick ["(% div 3 + % div 5)", "(% mod 1000 - % mod 77)"], [a, v ()]) end
                           | W64 => let val a = v () in fill (t, pick ["(% + %)", "(% * %)", "(Word64.xorb (%, %))"], [a, v ()]) end
                           | Str => fill (t, "(cat (%, \"x\"))", [v ()])
                           | _ => T (t, [v ()]))]
    end

  (* two loops that jump to each other, each with values of its own *)
  and pairOfLoops (c : ctx, t) =
    let
      val go = fresh "go" val og = fresh "go"
      fun formals () = (fresh "k", Int) :: some (pick [1, 2, 3, 5, 9, 14], fn () => let val t = pick raw in (fresh "x", t) end)
      val xs = formals () val ys = formals ()
      fun side (f, xs, g, ys) =
        let
          val inner = bind (xs, times (9, at 1 c))
          val result = exp (inner, t)
          val k = #1 (hd xs)
          (* what the other takes: of the values of this one where it has one of the type *)
          fun given (_, t) =
            case List.find (fn (_, u) => u = t) (tl xs) of
              SOME (x, _) => [E (moved (inner, tl xs) (x, t))]
            | NONE => [E (leaf (inner, t))]
        in
          B f :: S " (" :: between ", " (List.map formal xs) @ S (") : " ^ name t ^ " = if ") :: V k :: S " <= 0 then " :: E result :: S " else " :: V g :: S " ("
          :: between ", " ([V k, S " - 1"] :: List.map given (tl ys)) @ [S ")"]
        end
      val one = side (go, xs, og, ys)
      val other = side (og, ys, go, xs)
    in
      T (t, S "(let fun " :: one @ S " and " :: other @ S " in " :: V go :: S " (" :: between ", " ([S (i (1 + below 8))] :: List.map (fn (_, t) => [E (leaf (c, t))]) (tl xs)) @ [S ") end)"])
    end

  (* a loop of more values than a machine has registers, which move round *)
  and wideLoop (c : ctx, t) =
    let
      val k = fresh "k" val go = fresh "go"
      val n = pick [6, 10, 14, 18, 22, 30]
      val few = some (1 + below 3, fn () => pick raw)
      val xs = some (n, fn () => let val t = pick (if chance (1, 2) then few else raw) in (fresh "x", t) end)
      val starts = List.map (fn (_, t) => [E (leaf (c, t))]) xs
      val inner = bind ((k, Int) :: xs, times (6, c))
      val s = if chance (1, 3) then [S "(", E (stm (at 1 inner)), S "; "] else [S "("]
      val next = List.map (fn x => [E (moved (inner, xs) x)]) xs
      val last = exp (at 1 (bind (xs, c)), t)
    in
      T (t, S "(let fun " :: B go :: S " (" :: between ", " (List.map formal ((k, Int) :: xs)) @ S ") = if " :: V k :: S " >= 6 then (" :: E (readAll xs) :: S "; " :: E last :: S ") else " :: s
            @ V go :: S " (" :: between ", " ([V k, S " + 1"] :: next) @ S ")) in " :: V go :: S " (" :: between ", " ([S "0"] :: starts) @ [S ") end)"])
    end

  (* many variables that live at once, over what the term does *)
  and wideLet (c : ctx, t) =
    let
      val n = 12 + below 30
      fun go (0, _, done) = List.rev done
        | go (k, c, done) = let val t = pick raw val a = exp (at 1 c, t) val x = fresh "x" in go (k - 1, bind ([(x, t)], c), ((x, t), a) :: done) end
      val bs = go (n, c, [])
      val xs = List.map #1 bs
      val inner = bind (xs, c)
      val s = kept inner
      val e = exp (at 2 inner, t)
      fun one (k, ((x, _), a)) = K (k, [S "val ", B x, S " = ", E a, S " "])
      val T (_, all) = readAll xs
    in
      T (t, S "(let " :: ListPair.map one (List.tabulate (n, fn k => k), bs) @ S "in (" :: E s :: S "; " :: all @ [S "; ", E e, S ") end)"])
    end

  and fold (c : ctx, t) =
    let
      val (f, u, over) = pick [("List.foldl", Int, List), ("List.foldr", Int, List), ("Array.foldl", Int, Ints), ("Vector.foldl", Int, Vec), ("RealArray.foldl", Real, Reals), ("CharVector.foldl", Char, Str)]
      val x = fresh "x" val y = fresh "y"
      val body = exp (at 2 (bind ([(x, u), (y, t)], times (10, c))), t)
      val start = exp (at 1 c, t)
    in fill (t, "(" ^ f ^ " (fn (% : " ^ name u ^ ", % : " ^ name t ^ ") => %) % %)", [B x, B y, E body, E start, E (leaf (c, over))]) end

  (* ---- a program *)
  val globals = [("g1", Ref Int), ("g2", Ref Int), ("g3", Ref I64), ("g4", Ref Real), ("g5", Ref Word), ("g6", Ref Big), ("g7", Ref Kind), ("g8", Ref Str), ("g9", Ref List),
                 ("a1", Ints), ("a2", Ints), ("r1", Reals), ("r2", Reals), ("b1", Bytes), ("b2", Bytes), ("d1", Datas), ("v1", Vec), ("s1", Str)]
                @ List.map (fn (c, t) => (c, Ref t)) closures
  (* what the functions use: each of these is there on its own, for a
     program that is made smaller to do without *)
  val declared =
    ["exception Mine of int",
     "datatype data = Nought | One of int | Two of int * Int64.int",
     "datatype kind = K0 | K1 | K2 | K3 of int | K4 of real | K5 of Int64.int * int | K6 of int list | K7 of string * word | K8 of data",
     "val g1 = ref 3",
     "val g2 = ref ~7",
     "val g3 = ref (4611686018427387900 : Int64.int)",
     "val g4 = ref 0.5",
     "val g5 = ref 0w9",
     "val g6 = ref (4611686018427387890 : IntInf.int)",
     "val g7 = ref (K5 (3, 4))",
     "val g8 = ref \"first\"",
     "val g9 = ref [5, 6]",
     "val a1 = Array.tabulate (10, fn i => i * 3 - 4)",
     "val a2 = Array.tabulate (8, fn i => if i = 5 then 4611686018427387900 else 2 - i)",
     "val r1 = RealArray.tabulate (10, fn i => real i / 3.0)",
     "val r2 = RealArray.tabulate (8, fn i => 1.0 - real i)",
     "val b1 = CharArray.tabulate (10, fn i => chr (97 + i))",
     "val b2 = CharArray.tabulate (8, fn i => chr (248 + i))",
     "val d1 = Array.tabulate (6, fn i => if i mod 3 = 0 then Nought else if i mod 3 = 1 then One i else Two (i, 4611686018427387904))",
     "val v1 = Vector.tabulate (9, fn i => i * i - 6)",
     "val s1 = CharVector.tabulate (9, fn i => chr (100 + i))",
     "val m1 = ref 4611686018427387900",
     "val m2 = ref ~4611686018427387900",
     "val m3 = ref (9223372036854775803 : Int64.int)",
     "val c1 = ref (fn (a : int) => fn (b : int) => fn (c : int) => a - b + c)",
     "val c2 = ref (fn (x : real) => fn (n : int) => x + real n)",
     "val c3 = ref (fn (a : Int64.int) => fn (w : word) => fn (n : int) => fn (b : Int64.int) => if n < 0 then a else b)",
     "val c4 = ref (fn (v : word) => fn (w : word) => v + w)",
     "fun nth (_, []) = raise Mine 0 | nth (_, [x]) = x | nth (n, x :: xs) = if n = 0 then x else nth (n - 1, xs)",
     "fun each (n, f) = let fun go k = if k >= n then () else (f k : unit; go (k + 1)) in go 0 end",
     "fun times (a : IntInf.int, b : IntInf.int) = let val p = a * b in if abs p > 1000000000000000000000000000000000000000000000000000000000000 then p mod 2305843009213693951 else p end",
     "fun cat (a, b) = if size a + size b > 200 then a else a ^ b",
     "fun cut l = if length l > 50 then List.take (l, 10) else l",
     "fun showReal r = if Real.isNan r then \"nan\" else Real.fmt StringCvt.EXACT r",
     "fun showList l = \"[\" ^ String.concatWith \",\" (List.map Int.toString l) ^ \"]\"",
     "fun showData Nought = \"Nought\" | showData (One n) = \"One \" ^ Int.toString n | showData (Two (n, m)) = \"Two \" ^ Int.toString n ^ \" \" ^ Int64.toString m",
     "fun showKind k = case k of K0 => \"K0\" | K1 => \"K1\" | K2 => \"K2\" | K3 n => \"K3 \" ^ Int.toString n | K4 r => \"K4 \" ^ showReal r | K5 (m, n) => \"K5 \" ^ Int64.toString m ^ \" \" ^ Int.toString n | K6 l => \"K6 \" ^ showList l | K7 (s, w) => \"K7 \" ^ String.toString s ^ \" \" ^ Word.toString w | K8 d => \"K8 \" ^ showData d",
     "fun hashReal (r : real) = if r > 0.0 andalso r < 1E15 then Word.fromInt (floor r) else if r < 0.0 then 0w11 else 0w12",
     "fun hashI64 (n : Int64.int) = Word.fromLargeInt (Int64.toLarge n)",
     "fun hashBig (n : IntInf.int) = Word.fromLargeInt n",
     "fun hashData Nought = 0w1 | hashData (One n) = Word.fromInt n | hashData (Two (n, m)) = Word.fromInt n * 0w3 + hashI64 m",
     "fun hashKind k = case k of K0 => 0w1 | K3 n => Word.fromInt n | K4 r => hashReal r | K6 l => Word.fromInt (length l) | K8 d => hashData d | _ => 0w2"]
  (* each variable of the program's as it is now, on two lines *)
  val states =
    (["Int.toString (!g1)", "Int.toString (!g2)", "Int64.toString (!g3)", "showReal (!g4)", "Word.toString (!g5)", "IntInf.toString (!g6)", "showKind (!g7)", "String.toString (!g8)", "showList (!g9)",
      "Array.foldr (fn (x, l) => Int.toString x ^ \" \" ^ l) \"\" a1", "Array.foldr (fn (x, l) => Int.toString x ^ \" \" ^ l) \"\" a2"],
     ["RealArray.foldr (fn (x, l) => showReal x ^ \" \" ^ l) \"\" r1", "RealArray.foldr (fn (x, l) => showReal x ^ \" \" ^ l) \"\" r2",
      "String.toString (CharArray.vector b1)", "String.toString (CharArray.vector b2)", "Array.foldr (fn (x, l) => showData x ^ \" \" ^ l) \"\" d1"])
  fun head before' =
    let
      fun grouped (texts, f) = ListPair.map (fn (k, x) => K (k, f x)) (List.tabulate (List.length texts, fn k => k), texts)
      fun shows (xs, k) = List.map (fn K (j, ps) => K (j + k, ps) | p => p) (grouped (xs, fn x => [S "print (", S x, S " ^ \" \"); "]))
      val (one, other) = states
    in
      grouped (List.map (fn l => l ^ "\n") (before' @ declared)
               @ ["fun line f = (print (String.concatWith \" \" f); print \"\\n\")\n",
                  "fun try (s, f) = line [s, f () handle Mine n => \"Mine \" ^ Int.toString n | e => exnName e]\n"], fn x => [S x])
      @ [K (1000, S "fun state () =\n  (" :: shows (one, 0) @ S "print \"\\n\";\n   " :: shows (other, List.length one) @ [S "print \"\\n\")\n"])]
    end
  (* an interrupt that waits behind the mask from here on, so that each poll
     goes its slow way, and comes back *)
  val waiting =
    ["val _ = (Runtime.catchInterrupt (); Runtime.maskInterrupt true; Posix.Process.kill (Posix.Process.K_PROC (Posix.ProcEnv.getpid ()), Posix.Signal.int))"]
  val suspended =
    ["val make = _prim \"thunk_make\" : (unit -> 'a) -> 'a _prim \"susp\"", "val force = _prim \"thunk_force\" : 'a _prim \"susp\" -> 'a",
     "val blackhole = _prim \"thunk_blackhole\" : unit -> unit", "val update = _prim \"thunk_self_update\" : 'a -> unit",
     "fun delay f = make (fn () => let val () = blackhole () val v = f () val () = update v in v end)"]
  (* f called once by C, as what compares two words for qsort *)
  val called =
    ["val compare = ref (fn () => ())",
     "val through' =\n\
     \  let\n\
     \    open RuneForeign\n\
     \    val libc = openLibrary \"libc.so.6\"\n\
     \    val sort = prepare {symbol = symbol (libc, \"qsort\"), abi = 0, result = Void, arguments = [Pointer, UInt64, UInt64, Pointer]}\n\
     \    val space = allocate 0w8\n\
     \    val () = write (space, 0w0, \"\\001\\000\\000\\000\\002\\000\\000\\000\")\n\
     \    val back = callback {abi = 0, result = SInt32, arguments = [Pointer, Pointer], failure = Default (Signed 0), function = fn _ => (!compare (); Signed 0)}\n\
     \  in fn () => ignore (invoke (sort, [Address (SOME space), Unsigned 0w2, Unsigned 0w4, Address (SOME back)])) end",
     "fun through f =\n\
     \  let val r = ref NONE val before' = !compare\n\
     \  in compare := (fn () => if isSome (!r) then () else r := SOME (let val x = f () in fn () => x end handle e => fn () => raise e)); through' (); compare := before'; valOf (!r) () end"]

  fun shown t (x : part list) : part list =
    case t of
      Int => S "Int.toString " :: x | Word => S "Word.toString " :: x | Bool => S "Bool.toString " :: x | Real => S "showReal " :: x | Char => S "Char.toString " :: x
    | I64 => S "Int64.toString " :: x | W64 => S "Word64.toString " :: x | Big => S "IntInf.toString " :: x | Data => S "showData " :: x | Kind => S "showKind " :: x
    | Str => S "String.toString " :: x | List => S "showList " :: x
    | Tuple ts =>
        let val xs = List.map (fn t => (fresh "x", t)) ts
        in S "(case " :: x @ S " of (" :: between ", " (List.map (fn (x, _) => [B x]) xs) @ S ") => String.concatWith \", \" [" :: between ", " (List.map (fn (x, t) => shown t [V x]) xs) @ [S "])"] end
    | _ => S "(fn _ => \"?\") " :: x

  (* what is declared, and the lines that show what it does *)
  type made = {name : string, text : part list, shows : part list}
  type program = {head : part list, made : made list}

  fun function (k, fns) : made * function =
    let
      val f = "f" ^ i k
      val wide = chance (1, 6)
      val args = some (if wide then 8 + below 12 else 1 + below 5,
                       fn () => if wide then pick raw
                                else weighted [(3, Int), (2, I64), (2, Real), (1, Word), (1, W64), (1, Ints), (1, Reals), (1, Bytes), (1, Ref Int), (1, Data), (1, Bool), (1, Char), (1, Datas), (1, Vec), (1, Str),
                                               (1, Big), (1, Kind), (1, List), (1, #2 (pick closures))])
      val result = if chance (1, 6) then Tuple (some (2 + below 5, fn () => pick plain)) else pick [Int, Int, Real, I64, W64, Word, Bool, Data, Char, Big, Kind, Str]
      val curried = chance (1, 5)
      val ps = List.map (fn t => (fresh "p", t)) args
      val c = {env = ps @ globals, fns = fns, depth = 5, mult = 1, light = false, over = []}
      val () = cost := 1
      val body = exp (c, result)
      val body = if wide then fill (result, "(%; %)", [E (readAll ps), E body]) else body
      val formals = if curried then between " " (List.map (fn p => S "(" :: formal p @ [S ")"]) ps) else S "(" :: between ", " (List.map formal ps) @ [S ")"]
      val made = {name = f, args = args, result = result, curried = curried, cost = !cost}
      val outside = {env = globals, fns = [], depth = 0, mult = 1, light = false, over = []}
      fun test k = K (k, S ("val () = try (\"" ^ f ^ "\", fn () => ") :: shown result [E (call (outside, made))] @ [S ")\n"])
    in
      ({name = f, text = S "fun " :: B f :: S " " :: formals @ [S (" : " ^ name result ^ " =\n  "), E body, S "\n"], shows = List.tabulate (3, test) @ [K (3, [S "val () = state ()\n"])]}, made)
    end

  (* many bindings, all of them read at the end: of the top level, whose
     variables a whole program keeps in globals and whose frame has what lives
     across its calls; or of one let, whose variables are all in the frame *)
  fun many (n, inside) : made =
    let
      (* what nobody knows before it runs, alone or over two calls *)
      fun read (k, t) =
        let
          fun one n = case t of
                        Int => "(!g1 mod 1000 + " ^ i n ^ ")" | Word => "(!g5 + 0w" ^ i n ^ ")" | Real => "(!g4 + " ^ i n ^ ".0)" | I64 => "(!g3 - " ^ i n ^ ")"
                      | W64 => "(Word64.fromInt (!g1) + 0w" ^ i n ^ ")" | _ => "(cat (!g8, Int.toString (!g1 + " ^ i n ^ ")))"
          fun called n = "nth (" ^ i (below 3) ^ ", [" ^ one n ^ ", " ^ one (n + 1) ^ "])"
        in
          T (t, [S (if chance (2, 3) then one k else "(" ^ called k ^ (case t of Str => " ^ " | I64 => " - " | _ => " + ") ^ called (k + 2) ^ ")")])
        end
      fun go (0, _, done) = List.rev done
        | go (k, c, done) =
            let
              val t = pick raw val x = fresh "t"
              (* the last ones, or this list is gone over for each *)
              val near = List.take (c, Int.min (30, List.length c))
              val a = if chance (2, 3) then read (k, t)
                      else exp ({env = near @ [("g1", Ref Int), ("a1", Ints)], fns = [], depth = if chance (1, 3) then 1 else 0, mult = 1, light = true, over = []}, t)
              val a = fill (t, case t of Int => "(% handle Overflow => 5 | _ => 6)" | I64 => "(% handle _ => 7)" | Real => "(% handle _ => 2.0)" | Str => "(% handle _ => \"\")" | _ => "(% handle _ => 0w2)", [E a])
            in go (k - 1, (x, t) :: near, (x, t, a) :: done) end
      val bs = go (n, [], [])
      (* now and then something is written, past which no read before it may go *)
      fun bound (k, (x, t, a)) =
        K (k, S "val " :: B x :: S (" : " ^ name t ^ " = ") :: [E a, S "\n"])
        :: (if k mod 10 = 9 then [K (n + k, [S "val () = (g1 := !g1 + 1; g3 := !g3 - 1; g4 := !g4 + 1.0; g5 := !g5 + 0w1) handle Overflow => ()\n"])] else [])
      fun uses (_, []) = []
        | uses (k, bs) =
            let val m = Int.min (40, List.length bs)
            in S (if inside then "g5 := !g5 * 0w31" else "val () = g5 := !g5 * 0w31")
               :: ListPair.map (fn (j, (x, t, _)) => K (k + j, S " + " :: hashed (x, t))) (List.tabulate (m, fn j => j), List.take (bs, m))
               @ S (if inside then ";\n" else "\n") :: uses (k + m, List.drop (bs, m)) end
      val bindings = List.concat (ListPair.map bound (List.tabulate (n, fn k => k), bs))
    in
      {name = "many", text = if inside then S "val () = let\n" :: bindings @ S "in\n" :: uses (0, bs) @ [K (3 * n, [S "state ();\n"]), S "() end\n"]
                             else bindings @ uses (0, bs) @ [K (3 * n, [S "val () = state ()\n"])], shows = []}
    end

  type options = {seed : int, size : int, interrupted : bool, bindings : int, inside : bool, suspensions : bool, callbacks : bool}
  fun program ({seed, size, interrupted, bindings, inside, suspensions = ss, callbacks = cs} : options) : program =
    let
      val () = (source := P.new (Word64.fromInt seed, size, [], []); drawn := 0; names := 0; suspensions := ss; callbacks := cs)
      fun go (k, fns, done) = if k > size then List.rev done else let val (m, f) = function (k, fns) in go (k + 1, f :: fns, m :: done) end
      val made = go (1, [], [])
      val made = if bindings = 0 then made else made @ [many (bindings, inside)]
    in {head = head ((if interrupted then waiting else []) @ (if ss then suspended else []) @ (if cs then called else [])), made = made} end

  fun text (ps : part list, rest : string list) : string list =
    List.foldr (fn (p, rest) => case p of S s => s :: rest | V x => x :: rest | B x => x :: rest | E (T (_, qs)) => text (qs, rest) | K (_, qs) => text (qs, rest)) rest ps
  fun show ({head, made} : program) : string = String.concat (text (head, List.foldr (fn (m, rest) => text (#text m, text (#shows m, rest))) [] made))
end
