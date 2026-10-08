(* basis.sml -- the initial basis (Appendices C, D and E: B0 of both
   semantics, the overloaded identifiers of Figure 27, the basic exceptions
   the primitives raise) and APPLY (6.4): the book's `=`, the overloaded
   operators and the primitives the prelude names with `_prim "NAME" : ty`
   (prelude.sml, spec/prims.txt).  A `_prim "NAME"` is the identifier
   `_prim:NAME` of the initial basis, of type scheme forall 'a. 'a, which the
   prelude's type constraint fixes; its value is the basic value NAME. *)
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

  (* the basic exceptions: the book's Match and Bind, and those the primitives raise (General) *)
  val basicExceptions = ["Match", "Bind", "Div", "Overflow", "Empty", "Subscript", "Size", "Chr", "Domain", "Option", "Span", "Fail"]
  val exnames = List.map (fn n => (n, if n = "Match" then B.enMatch else if n = "Bind" then B.enBind else B.newExName n)) basicExceptions
  val () = List.app (fn (n, e) => nameExName (e, n)) exnames
  fun en n = case List.find (fn (m, _) => m = n) exnames of SOME (_, e) => e | NONE => raise Fail n

  (* ---- static value environments ---- *)
  val staticVE : (string * term * term) list =
    [ ("true", bool, Cst), ("false", bool, Cst),
      ("nil", forall ([a], list a), Cst), ("::", forall ([a], arrow (tup [a, list a], list a)), Cst),
      ("ref", forall ([a], arrow (a, reft a)), Cst), (":=", forall ([a], arrow (tup [reft a, a], unit)), V),
      ("SOME", forall ([a], arrow (a, option a)), Cst), ("NONE", forall ([a], option a), Cst),
      ("LESS", order, Cst), ("EQUAL", order, Cst), ("GREATER", order, Cst),
      ("=", forall ([eqa], arrow (tup [eqa, eqa], bool)), V),
      ("+", forall ([num], arrow (tup [num, num], num)), V), ("-", forall ([num], arrow (tup [num, num], num)), V),
      ("*", forall ([num], arrow (tup [num, num], num)), V),
      ("div", forall ([wordint], arrow (tup [wordint, wordint], wordint)), V), ("mod", forall ([wordint], arrow (tup [wordint, wordint], wordint)), V),
      ("/", arrow (tup [real, real], real), V),
      ("<", forall ([numtxt], arrow (tup [numtxt, numtxt], bool)), V), (">", forall ([numtxt], arrow (tup [numtxt, numtxt], bool)), V),
      ("<=", forall ([numtxt], arrow (tup [numtxt, numtxt], bool)), V), (">=", forall ([numtxt], arrow (tup [numtxt, numtxt], bool)), V),
      ("~", forall ([realint], arrow (realint, realint)), V), ("abs", forall ([realint], arrow (realint, realint)), V)
    ] @ List.map (fn n => (n, if n = "Fail" then arrow (string, exn) else exn, Ex)) basicExceptions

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
  val staticE = B.envOf (Map [], staticTE, veOf staticVE)
  val staticT = setOf (B.tynamesOf staticE)
  fun staticBasis () = Con ("Basis", [staticT, Map [], Map [], staticE])

  (* ---- dynamic ---- *)
  val dynVE =
    mapOf (List.map (fn n => (Str n, Con ("tuple", [Str n, Cst]))) ["true", "false", "nil", "::", "ref", "SOME", "NONE", "LESS", "EQUAL", "GREATER"]
           @ [(Str ":=", Con ("tuple", [Con (":=", []), V]))]
           @ List.map (fn (n, e) => (Str n, Con ("tuple", [e, Ex]))) exnames
           @ List.map (fn n => (Str n, Con ("tuple", [Con ("BasVal", [Str n]), V]))) ["=", "+", "-", "*", "div", "mod", "/", "<", ">", "<=", ">=", "~", "abs"])
  val dynTE = mapOf (List.map (fn (n, cs) => (Str n, mapOf (List.map (fn c => (Str c, Con ("tuple", [Str c, Cst]))) cs)))
                       [("bool", ["true", "false"]), ("list", ["nil", "::"]), ("ref", ["ref"]), ("option", ["SOME", "NONE"]), ("order", ["LESS", "EQUAL", "GREATER"]),
                        ("int", []), ("string", []), ("char", []), ("word", []), ("real", []), ("exn", []), ("unit", [])])
  val dynE = B.envOf (Map [], dynTE, dynVE)
  fun dynBasis () = Con ("Basis", [emptySet, Map [], Map [], dynE])
  fun initialState () = Con ("State", [Map [], setOf (List.map #2 exnames)])

  (* the primitives the prelude names: _prim:NAME in both bases *)
  fun withPrims (bs : term, bd : term, names : string list) : term * term =
    let
      val sve = Map (List.map (fn n => (Str ("_prim:" ^ n), Con ("tuple", [forall ([a], a), V]))) names)
      val dve = Map (List.map (fn n => (Str ("_prim:" ^ n), Con ("tuple", [Con ("BasVal", [Str n]), V]))) names)
    in (B.plus (bs, sve), B.plus (bd, dve)) end

  (* ---- APPLY ---- *)
  fun packet e = Con ("Pack", [e])
  fun intOf v = case deref v of Int n => n | _ => raise B.Undefined "int"
  fun strOf v = case deref v of Con ("string", [Str s]) => s | _ => raise B.Undefined "string"
  fun realOf v = case deref v of Con ("real", [Str r]) => (case Real.fromString r of SOME x => x | NONE => raise B.Undefined "real") | _ => raise B.Undefined "real"
  fun wordOf v = case deref v of Con ("word", [Int n]) => n | _ => raise B.Undefined "word"
  fun charOf v = case deref v of Con ("char", [Int n]) => n | _ => raise B.Undefined "char"
  fun boolOf v = case deref v of Str "true" => true | Str "false" => false | _ => raise B.Undefined "bool"
  fun mkReal r = B.vReal (Real.toString r)
  fun vOption NONE = Str "NONE" | vOption (SOME v) = Con ("tuple", [Str "SOME", v])
  fun orderVal ord = Str (case ord of LESS => "LESS" | EQUAL => "EQUAL" | GREATER => "GREATER")
  fun ints f v = let val (x, y) = B.pairOf v in Int (f (intOf x, intOf y)) end
  fun intCmp f v = let val (x, y) = B.pairOf v in B.vBool (f (intOf x, intOf y)) end
  fun reals f v = let val (x, y) = B.pairOf v in mkReal (f (realOf x, realOf y)) end
  fun realCmp f v = let val (x, y) = B.pairOf v in B.vBool (f (realOf x, realOf y)) end
  fun strCmp f v = let val (x, y) = B.pairOf v in B.vBool (f (strOf x, strOf y)) end
  fun charCmp f v = let val (x, y) = B.pairOf v in B.vBool (f (charOf x, charOf y)) end
  fun wordCmp f v = let val (x, y) = B.pairOf v in B.vBool (f (wordOf x, wordOf y)) end

  (* words are the VM's 63 bits; arithmetic wraps modulo 2^63 (IntInf, since the modulus is beyond int) *)
  val two63 = IntInf.pow (IntInf.fromInt 2, 63)
  fun wrapWord (n : IntInf.int) = IntInf.toInt (IntInf.mod (n, two63))
  fun words (f : IntInf.int * IntInf.int -> IntInf.int) v = let val (x, y) = B.pairOf v in B.vWord (wrapWord (f (IntInf.fromInt (wordOf x), IntInf.fromInt (wordOf y)))) end
  (* ints are the VM's 63 bits: the host's 64-bit arithmetic overflows later, so the range is checked *)
  val maxInt63 = IntInf.pow (IntInf.fromInt 2, 62) - IntInf.fromInt 1
  val minInt63 = ~ (IntInf.pow (IntInf.fromInt 2, 62))
  fun checked (f : IntInf.int * IntInf.int -> IntInf.int) (x, y) =
    let val r = f (IntInf.fromInt x, IntInf.fromInt y)
    in if r > maxInt63 orelse r < minInt63 then raise Overflow else IntInf.toInt r end
  fun intOp f v = (ints (checked f) v) handle Overflow => packet (en "Overflow")
  fun intDivOp f v = let val (x, y) = B.pairOf v in if intOf y = 0 then packet (en "Div") else intOp f v end

  (* Rune's Real.toString (lib/basis/real.sml, gen 12): the shorter of scientific and fixed notation at 12 significant digits *)
  fun realToString (r : real) : string =
    if Real.isNan r then "nan" else if Real.== (r, Real.posInf) then "inf" else if Real.== (r, Real.negInf) then "~inf" else
    let
      val sci = Real.fmt (StringCvt.SCI (SOME 11)) (Real.abs r)        (* d.ddddddddddd E e *)
      val (mant, ex) = (case String.fields (fn c => c = #"E") sci of [m, e] => (m, valOf (Int.fromString (String.map (fn #"~" => #"-" | c => c) e))) | _ => (sci, 0))
      val ds = List.filter Char.isDigit (String.explode mant)
      fun stripZeros l = List.rev (let fun go (#"0" :: r) = go r | go r = r in go (List.rev l) end)
      val ds = (case stripZeros ds of [] => [#"0"] | l => l)
      fun expText e = if e < 0 then "~" ^ Int.toString (~e) else Int.toString e
      val scientific = (case ds of [d] => String.str d | d :: rest => String.implode (d :: #"." :: rest) | [] => "0") ^ "E" ^ expText ex
      fun take (l, 0) = [] | take ([], n) = #"0" :: take ([], n - 1) | take (d :: l, n) = d :: take (l, n - 1)
      fun drop (l, 0) = l | drop ([], _) = [] | drop (_ :: l, n) = drop (l, n - 1)
      val fixed = if ex >= 0 then (case drop (ds, ex + 1) of [] => String.implode (take (ds, ex + 1)) | frac => String.implode (take (ds, ex + 1) @ (#"." :: frac)))
                  else String.implode (#"0" :: #"." :: (List.tabulate (~ex - 1, fn _ => #"0") @ ds))
      val body = if String.size scientific < String.size fixed then scientific else fixed
    in if Real.signBit r then "~" ^ body else body end

  fun intToString i = if i < 0 then "~" ^ Int.toString (~i) else Int.toString i
  fun wordToString w = Word64.fmt StringCvt.HEX (Word64.fromLargeInt (IntInf.fromInt w))

  fun numeric (name, fi : int * int -> int, fr : real * real -> real, fw : IntInf.int * IntInf.int -> IntInf.int) v =
    let val (x, y) = B.pairOf v
    in case (x, y) of
         (Int i, Int j) => intOp (fn (a, b) => IntInf.fromInt (fi (IntInf.toInt a, IntInf.toInt b))) v
       | (Con ("real", _), _) => mkReal (fr (realOf x, realOf y))
       | (Con ("word", _), _) => words fw v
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
  fun realInt (fi, fr) v = case deref v of Int i => Int (fi i) | _ => mkReal (fr (realOf v))

  (* the book's `=` and the overloaded operators of Appendix E *)
  val bookApplies : (string * (term -> term)) list =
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
      ("abs", fn v => case deref v of Int i => Int (abs i) | _ => mkReal (abs (realOf v))) ]

  (* the primitives (spec/prims.txt names and types) *)
  fun strSub v = let val (s, i) = B.pairOf v val s = strOf s val i = intOf i in if i < 0 orelse i >= String.size s then packet (en "Subscript") else B.vChar (Char.ord (String.sub (s, i))) end
  fun strExtract v =
    case deref v of
      Map [(_, s), (_, i), (_, n)] => let val s = strOf s val i = intOf i val n = intOf n
                                      in if i < 0 orelse n < 0 orelse i + n > String.size s then packet (en "Subscript") else B.vString (String.substring (s, i, n)) end
    | _ => raise B.Undefined "string_extract"
  val primApplies : (string * (term -> term)) list =
    [ ("int_add", intOp (op +)), ("int_sub", intOp (op -)), ("int_mul", intOp (op * )),
      ("int_div", intDivOp IntInf.div), ("int_mod", intDivOp IntInf.mod), ("int_quot", intDivOp IntInf.quot), ("int_rem", intDivOp IntInf.rem),
      ("int_neg", fn v => (Int (IntInf.toInt (let val r = ~ (IntInf.fromInt (intOf v)) in if r > maxInt63 then raise Overflow else r end))) handle Overflow => packet (en "Overflow")),
      ("int_abs", fn v => if intOf v = IntInf.toInt minInt63 then packet (en "Overflow") else Int (abs (intOf v))),
      ("int_lt", intCmp (op <)), ("int_le", intCmp (op <=)), ("int_gt", intCmp (op >)), ("int_ge", intCmp (op >=)),
      ("int_to_string", fn v => B.vString (intToString (intOf v))),
      ("int_from_string", fn v => vOption (Option.map Int (Int.fromString (strOf v)))),
      ("int_to_char", fn v => let val i = intOf v in if i < 0 orelse i > 255 then packet (en "Chr") else B.vChar i end),
      ("int_to_real", fn v => mkReal (Real.fromInt (intOf v))),
      ("int_order", fn v => let val (x, y) = B.pairOf v in orderVal (Int.compare (intOf x, intOf y)) end),
      ("real_add", reals (op +)), ("real_sub", reals (op -)), ("real_mul", reals (op * )), ("real_div", reals (op /)),
      ("real_neg", fn v => mkReal (~ (realOf v))), ("real_abs", fn v => mkReal (abs (realOf v))),
      ("real_lt", realCmp (op <)), ("real_le", realCmp (op <=)), ("real_gt", realCmp (op >)), ("real_ge", realCmp (op >=)),
      ("real_eq", realCmp Real.==),
      ("real_floor", fn v => Int (Real.floor (realOf v))), ("real_ceil", fn v => Int (Real.ceil (realOf v))),
      ("real_round", fn v => Int (Real.round (realOf v))), ("real_trunc", fn v => Int (Real.trunc (realOf v))),
      ("real_to_string", fn v => B.vString (realToString (realOf v))),
      ("real_from_string", fn v => vOption (Option.map mkReal (Real.fromString (strOf v)))),
      ("real_sqrt", fn v => mkReal (Math.sqrt (realOf v))),
      ("word_add", words (op +)), ("word_sub", words (op -)), ("word_mul", words (op * )),
      ("word_div", fn v => let val (_, y) = B.pairOf v in if wordOf y = 0 then packet (en "Div") else words IntInf.div v end),
      ("word_mod", fn v => let val (_, y) = B.pairOf v in if wordOf y = 0 then packet (en "Div") else words IntInf.mod v end),
      ("word_lt", wordCmp (op <)), ("word_le", wordCmp (op <=)), ("word_gt", wordCmp (op >)), ("word_ge", wordCmp (op >=)),
      ("word_andb", words IntInf.andb), ("word_orb", words IntInf.orb), ("word_xorb", words IntInf.xorb),
      ("word_notb", fn v => B.vWord (wrapWord (IntInf.notb (IntInf.fromInt (wordOf v))))),
      ("word_lsl", fn v => let val (x, y) = B.pairOf v in B.vWord (wrapWord (IntInf.<< (IntInf.fromInt (wordOf x), Word.fromInt (wordOf y)))) end),
      ("word_lsr", fn v => let val (x, y) = B.pairOf v in B.vWord (wrapWord (IntInf.~>> (IntInf.fromInt (wordOf x), Word.fromInt (wordOf y)))) end),
      ("word_neg", fn v => B.vWord (wrapWord (~ (IntInf.fromInt (wordOf v))))),
      ("word_to_int", fn v => let val w = wordOf v in if IntInf.fromInt w > maxInt63 then packet (en "Overflow") else Int w end),
      ("word_to_int_x", fn v => let val w = IntInf.fromInt (wordOf v) in Int (IntInf.toInt (if w > maxInt63 then w - two63 else w)) end),
      ("word_from_int", fn v => B.vWord (wrapWord (IntInf.fromInt (intOf v)))),
      ("word_order", fn v => let val (x, y) = B.pairOf v in orderVal (Int.compare (wordOf x, wordOf y)) end),
      ("word_to_string", fn v => B.vString (wordToString (wordOf v))),
      ("char_ord", fn v => Int (charOf v)),
      ("char_lt", charCmp (op <)), ("char_le", charCmp (op <=)), ("char_gt", charCmp (op >)), ("char_ge", charCmp (op >=)),
      ("char_order", fn v => let val (x, y) = B.pairOf v in orderVal (Int.compare (charOf x, charOf y)) end),
      ("string_size", fn v => Int (String.size (strOf v))),
      ("string_sub", strSub),
      ("string_concat", fn v => let val (x, y) = B.pairOf v in B.vString (strOf x ^ strOf y) end),
      ("string_extract", strExtract),
      ("string_lt", strCmp (op <)), ("string_le", strCmp (op <=)), ("string_gt", strCmp (op >)), ("string_ge", strCmp (op >=)),
      ("string_order", fn v => let val (x, y) = B.pairOf v in orderVal (String.compare (strOf x, strOf y)) end),
      ("string_from_char", fn v => B.vString (String.str (Char.chr (charOf v)))),
      ("string_implode", fn v => B.vString (String.implode (List.map (fn c => Char.chr (charOf c)) (B.listOf v)))),
      ("string_explode", fn v => B.vList (List.map (fn c => B.vChar (Char.ord c)) (String.explode (strOf v)))),
      ("string_concat_list", fn v => B.vString (String.concat (List.map strOf (B.listOf v)))),
      ("print", fn v => (print (strOf v); B.vUnit)),
      ("exn_name", fn v => B.vString (case deref v of Con ("tuple", [e, _]) => exNameName e | e => exNameName e))
    ]
  val () = B.applyTable := bookApplies @ primApplies
  val applyCount = List.length bookApplies + List.length primApplies
  val primCount = List.length primApplies
  fun hasPrim name = List.exists (fn (n, _) => n = name) primApplies
end
