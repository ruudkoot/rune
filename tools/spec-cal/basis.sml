(* basis.sml -- the initial basis (Appendix C/D, the slice the calibration
   programs need) and the primitives as APPLY cases.  Functions that take
   functions (map, foldl, ...) are SML source: `prelude`. *)
structure Basis =
struct
  open Term
  structure B = Builtins

  fun tv n = Con ("tyvar", [Str n])
  val a = tv "'a"
  val eqa = tv "''a"
  fun forall (vs, t) = Con ("forall", [Con ("tyvars", vs), t])
  fun arrow (x, y) = Con ("->", [x, y])
  fun rec' fields = Con ("rec", [Con ("row", [mapOf fields, Con ("closed", [])])])
  fun tup ts = rec' (ListPair.zip (List.tabulate (List.length ts, fn i => Int (i + 1)), ts))
  val unit = rec' []
  val int = B.basic B.tInt val bool = B.basic B.tBool val string = B.basic B.tString val char = B.basic B.tChar
  val word = B.basic B.tWord val real = B.basic B.tReal val exn = B.basic B.tExn val order = B.basic B.tOrder
  fun list t = B.conTy ([t], B.tList)
  fun reft t = B.conTy ([t], B.tRef)
  fun option t = B.conTy ([t], B.tOption)
  val num = tv "'ov:int,word,real"
  val numtxt = tv "'ov:int,word,real,char,string"
  val wordint = tv "'ov:int,word"
  val realint = tv "'ov:int,real"
  val V = Con ("v", []) val Cst = Con ("c", []) val Ex = Con ("e", [])

  (* ---- static value environments ---- *)
  val staticVE : (string * term * term) list =
    [ ("true", bool, Cst), ("false", bool, Cst),
      ("nil", forall ([a], list a), Cst), ("::", forall ([a], arrow (tup [a, list a], list a)), Cst),
      ("ref", forall ([a], arrow (a, reft a)), Cst), (":=", forall ([a], arrow (tup [reft a, a], unit)), V),
      ("SOME", forall ([a], arrow (a, option a)), Cst), ("NONE", forall ([a], option a), Cst),
      ("LESS", order, Cst), ("EQUAL", order, Cst), ("GREATER", order, Cst),
      ("Match", exn, Ex), ("Bind", exn, Ex), ("Div", exn, Ex), ("Overflow", exn, Ex), ("Empty", exn, Ex), ("Subscript", exn, Ex),
      ("Fail", arrow (string, exn), Ex),
      ("=", forall ([eqa], arrow (tup [eqa, eqa], bool)), V),
      ("+", forall ([num], arrow (tup [num, num], num)), V), ("-", forall ([num], arrow (tup [num, num], num)), V),
      ("*", forall ([num], arrow (tup [num, num], num)), V),
      ("div", forall ([wordint], arrow (tup [wordint, wordint], wordint)), V), ("mod", forall ([wordint], arrow (tup [wordint, wordint], wordint)), V),
      ("/", arrow (tup [real, real], real), V),
      ("<", forall ([numtxt], arrow (tup [numtxt, numtxt], bool)), V), (">", forall ([numtxt], arrow (tup [numtxt, numtxt], bool)), V),
      ("<=", forall ([numtxt], arrow (tup [numtxt, numtxt], bool)), V), (">=", forall ([numtxt], arrow (tup [numtxt, numtxt], bool)), V),
      ("~", forall ([realint], arrow (realint, realint)), V), ("abs", forall ([realint], arrow (realint, realint)), V),
      ("print", arrow (string, unit), V), ("^", arrow (tup [string, string], string), V), ("size", arrow (string, int), V)
    ]
  val structures : (string * (string * term) list) list =
    [ ("Int", [("toString", arrow (int, string)), ("compare", arrow (tup [int, int], order))]),
      ("Bool", [("toString", arrow (bool, string))]),
      ("Real", [("toString", arrow (real, string))]),
      ("Word", [("toString", arrow (word, string))]),
      ("String", [("compare", arrow (tup [string, string], order))]) ]

  fun veOf entries = mapOf (List.map (fn (n, sigma, is) => (Str n, Con ("tuple", [sigma, is]))) entries)
  val staticTE =
    mapOf [ (Str "int", Con ("tuple", [B.tInt, Map []])), (Str "bool", Con ("tuple", [B.tBool, veOf [("true", bool, Cst), ("false", bool, Cst)]])),
            (Str "string", Con ("tuple", [B.tString, Map []])), (Str "char", Con ("tuple", [B.tChar, Map []])), (Str "word", Con ("tuple", [B.tWord, Map []])),
            (Str "real", Con ("tuple", [B.tReal, Map []])), (Str "exn", Con ("tuple", [B.tExn, Map []])),
            (Str "unit", Con ("tuple", [Con ("Lambda", [Con ("tys", []), unit]), Map []])),
            (Str "list", Con ("tuple", [B.tList, veOf [("nil", forall ([a], list a), Cst), ("::", forall ([a], arrow (tup [a, list a], list a)), Cst)]])),
            (Str "ref", Con ("tuple", [B.tRef, veOf [("ref", forall ([a], arrow (a, reft a)), Cst)]])),
            (Str "option", Con ("tuple", [B.tOption, veOf [("SOME", forall ([a], arrow (a, option a)), Cst), ("NONE", forall ([a], option a), Cst)]])),
            (Str "order", Con ("tuple", [B.tOrder, veOf [("LESS", order, Cst), ("EQUAL", order, Cst), ("GREATER", order, Cst)]])) ]
  val staticSE = mapOf (List.map (fn (s, vs) => (Str s, B.envOf (Map [], Map [], veOf (List.map (fn (n, t) => (n, t, V)) vs)))) structures)
  val staticE = B.envOf (staticSE, staticTE, veOf staticVE)
  val staticT = setOf (B.tynamesOf staticE)
  fun staticBasis () = Con ("Basis", [staticT, Map [], Map [], staticE])

  (* ---- dynamic ---- *)
  val exnames = List.map (fn n => (n, if n = "Match" then B.enMatch else if n = "Bind" then B.enBind else B.newExName n)) ["Match", "Bind", "Div", "Overflow", "Empty", "Subscript", "Fail"]
  fun en n = case List.find (fn (m, _) => m = n) exnames of SOME (_, e) => e | NONE => raise Fail n
  val dynVE =
    mapOf (List.map (fn n => (Str n, Con ("tuple", [Str n, Cst]))) ["true", "false", "nil", "::", "ref", "SOME", "NONE", "LESS", "EQUAL", "GREATER"]
           @ [(Str ":=", Con ("tuple", [Con (":=", []), V]))]
           @ List.map (fn (n, e) => (Str n, Con ("tuple", [e, Ex]))) exnames
           @ List.map (fn n => (Str n, Con ("tuple", [Con ("BasVal", [Str n]), V]))) ["=", "+", "-", "*", "div", "mod", "/", "<", ">", "<=", ">=", "~", "abs", "print", "^", "size"])
  val dynSE = mapOf (List.map (fn (s, vs) => (Str s, B.envOf (Map [], Map [], mapOf (List.map (fn (n, _) => (Str n, Con ("tuple", [Con ("BasVal", [Str (s ^ "." ^ n)]), V]))) vs)))) structures)
  val dynTE = mapOf (List.map (fn (n, cs) => (Str n, mapOf (List.map (fn c => (Str c, Con ("tuple", [Str c, Cst]))) cs)))
                       [("bool", ["true", "false"]), ("list", ["nil", "::"]), ("ref", ["ref"]), ("option", ["SOME", "NONE"]), ("order", ["LESS", "EQUAL", "GREATER"]),
                        ("int", []), ("string", []), ("char", []), ("word", []), ("real", []), ("exn", []), ("unit", [])])
  val dynE = B.envOf (dynSE, dynTE, dynVE)
  fun dynBasis () = Con ("Basis", [emptySet, Map [], Map [], dynE])
  fun initialState () = Con ("State", [Map [], setOf (List.map #2 exnames)])

  (* ---- APPLY ---- *)
  exception Raise of term
  fun packet e = Con ("Pack", [e])
  fun intOf v = case deref v of Int n => n | _ => raise B.Undefined "int"
  fun strOf v = case deref v of Con ("string", [Str s]) => s | _ => raise B.Undefined "string"
  fun realOf v = case deref v of Con ("real", [Str r]) => (case Real.fromString r of SOME x => x | NONE => raise B.Undefined "real") | _ => raise B.Undefined "real"
  fun wordOf v = case deref v of Con ("word", [Int n]) => n | _ => raise B.Undefined "word"
  fun charOf v = case deref v of Con ("char", [Int n]) => n | _ => raise B.Undefined "char"
  fun mkReal r = B.vReal (Real.toString r)
  val wordModulus = 268435456      (* 2^28: words wrap below the width of every host's int, 31-bit SML/NJ included (portability rule 3) *)
  fun wrapWord n = let val m = n mod wordModulus in if m < 0 then m + wordModulus else m end
  fun numeric (name, fi : int * int -> int, fr : real * real -> real, fw : int * int -> int) v =
    let val (x, y) = B.pairOf v
    in case (x, y) of
         (Int i, Int j) => Int (fi (i, j))
       | (Con ("real", _), _) => mkReal (fr (realOf x, realOf y))
       | (Con ("word", _), _) => B.vWord (wrapWord (fw (wordOf x, wordOf y)))
       | _ => raise B.Undefined ("APPLY " ^ name)
    end
  fun compare (name, f : order -> bool) v =
    let val (x, y) = B.pairOf v
        val ord = (case (x, y) of
                     (Int i, Int j) => Int.compare (i, j)
                   | (Con ("real", _), _) => Real.compare (realOf x, realOf y)
                   | (Con ("word", _), _) => Int.compare (wordOf x, wordOf y)
                   | (Con ("char", _), _) => Int.compare (charOf x, charOf y)
                   | (Con ("string", _), _) => String.compare (strOf x, strOf y)
                   | _ => raise B.Undefined ("APPLY " ^ name))
    in B.vBool (f ord) end
  fun orderVal ord = Str (case ord of LESS => "LESS" | EQUAL => "EQUAL" | GREATER => "GREATER")
  val applies : (string * (term -> term)) list =
    [ ("=", fn v => let val (x, y) = B.pairOf v in B.vBool (equal (x, y)) end),
      ("+", numeric ("+", op +, op +, op +)),
      ("-", numeric ("-", op -, op -, op -)),
      ("*", numeric ("*", op *, op *, op * )),
      ("div", fn v => (let val (x, y) = B.pairOf v in
                         case (x, y) of (Int i, Int j) => if j = 0 then packet (en "Div") else Int (i div j)
                                      | _ => if wordOf y = 0 then packet (en "Div") else B.vWord (wordOf x div wordOf y) end)),
      ("mod", fn v => (let val (x, y) = B.pairOf v in
                         case (x, y) of (Int i, Int j) => if j = 0 then packet (en "Div") else Int (i mod j)
                                      | _ => if wordOf y = 0 then packet (en "Div") else B.vWord (wordOf x mod wordOf y) end)),
      ("/", fn v => let val (x, y) = B.pairOf v in mkReal (realOf x / realOf y) end),
      ("<", compare ("<", fn ord => ord = LESS)), (">", compare (">", fn ord => ord = GREATER)),
      ("<=", compare ("<=", fn ord => ord <> GREATER)), (">=", compare (">=", fn ord => ord <> LESS)),
      ("~", fn v => case deref v of Int i => Int (~i) | _ => mkReal (~ (realOf v))),
      ("abs", fn v => case deref v of Int i => Int (abs i) | _ => mkReal (abs (realOf v))),
      ("print", fn v => (print (strOf v); B.vUnit)),
      ("^", fn v => let val (x, y) = B.pairOf v in B.vString (strOf x ^ strOf y) end),
      ("size", fn v => Int (String.size (strOf v))),
      ("Int.toString", fn v => B.vString (let val i = intOf v in if i < 0 then "~" ^ Int.toString (~i) else Int.toString i end)),
      ("Int.compare", fn v => let val (x, y) = B.pairOf v in orderVal (Int.compare (intOf x, intOf y)) end),
      ("Bool.toString", fn v => B.vString (case deref v of Str s => s | _ => raise B.Undefined "bool")),
      ("Real.toString", fn v => B.vString (Real.toString (realOf v))),
      ("Word.toString", fn v => B.vString (Word.toString (Word.fromInt (wordOf v)))),
      ("String.compare", fn v => let val (x, y) = B.pairOf v in orderVal (String.compare (strOf x, strOf y)) end)
    ]
  val () = B.applyTable := applies

  (* ---- the prelude: library functions as SML source, elaborated and evaluated through the rules ---- *)
  val prelude =
    "fun not true = false | not false = true\n\
    \fun ignore _ = ()\n\
    \fun ! (ref x) = x\n\
    \fun length [] = 0 | length (_ :: xs) = 1 + length xs\n\
    \fun map f [] = [] | map f (x :: xs) = f x :: map f xs\n\
    \fun hd (x :: _) = x | hd [] = raise Empty\n\
    \fun foldl f b [] = b | foldl f b (x :: xs) = foldl f (f (x, b)) xs\n"
  val preludeAliases = [("List", ["foldl", "length"])]   (* List.foldl, List.length: copies of the prelude's bindings *)
end
