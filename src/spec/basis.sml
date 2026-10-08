(* basis.sml -- the initial basis (Appendices C, D and E: B0 of both
   semantics, the overloaded identifiers of Figure 27, the basic exceptions
   the primitives raise) and APPLY (6.4): the book's `=`, the overloaded
   operators and the primitives the prelude names with `_prim "NAME" : ty`
   (spec/sml97/prelude.sml, spec/prims.txt).  A `_prim "NAME"` is the
   identifier `_prim:NAME` of the initial basis, of type scheme forall 'a. 'a,
   which the prelude's type constraint fixes; its value is the basic value NAME.
   Integers and words are IntInf under reading int.width (63 bits: an
   integer result outside the range is the packet Overflow, a word wraps);
   reals are the host's, printed as Rune prints them (realToString), so that
   every host build writes the same output (docs/building.md, rules 3 and 4). *)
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
  fun tup ts = rec' (ListPair.zip (List.tabulate (List.length ts, fn i => ofInt (i + 1)), ts))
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
  fun intOf v : IntInf.int = case deref v of Int n => n | _ => raise B.Undefined "int"
  fun strOf v = case deref v of Con ("string", [Str s]) => s | _ => raise B.Undefined "string"
  fun realOf v = case deref v of Con ("real", [Str r]) => (case Real.fromString r of SOME x => x | NONE => raise B.Undefined "real") | _ => raise B.Undefined "real"
  fun wordOf v : IntInf.int = case deref v of Con ("word", [Int n]) => n | _ => raise B.Undefined "word"
  fun charOf v : IntInf.int = case deref v of Con ("char", [Int n]) => n | _ => raise B.Undefined "char"
  fun boolOf v = case deref v of Str "true" => true | Str "false" => false | _ => raise B.Undefined "bool"
  fun vOption NONE = Str "NONE" | vOption (SOME v) = Con ("tuple", [Str "SOME", v])
  fun orderVal ord = Str (case ord of LESS => "LESS" | EQUAL => "EQUAL" | GREATER => "GREATER")
  fun vCharI (c : IntInf.int) = Con ("char", [Int c])

  (* integers are 63 bits (reading int.width): a result outside the range is the packet Overflow *)
  fun inRange (r : IntInf.int) = not (IntInf.> (r, maxInt63) orelse IntInf.< (r, minInt63))
  fun checked (r : IntInf.int) : term = if inRange r then Int r else packet (en "Overflow")
  fun intOp (f : IntInf.int * IntInf.int -> IntInf.int) v = let val (x, y) = B.pairOf v in checked (f (intOf x, intOf y)) end
  fun intDivOp f v = let val (x, y) = B.pairOf v in if intOf y = zero then packet (en "Div") else intOp f v end
  fun intCmp (f : IntInf.int * IntInf.int -> bool) v = let val (x, y) = B.pairOf v in B.vBool (f (intOf x, intOf y)) end
  fun intNeg v = checked (IntInf.~ (intOf v))
  fun intAbs v = checked (IntInf.abs (intOf v))
  (* words are 63 bits too: arithmetic wraps modulo 2^63 *)
  fun wrapWord (n : IntInf.int) = IntInf.mod (n, two63)
  fun words (f : IntInf.int * IntInf.int -> IntInf.int) v = let val (x, y) = B.pairOf v in B.vWord (wrapWord (f (wordOf x, wordOf y))) end
  fun wordCmp (f : IntInf.int * IntInf.int -> bool) v = let val (x, y) = B.pairOf v in B.vBool (f (wordOf x, wordOf y)) end
  val sixtyThree = IntInf.fromInt 63
  fun shiftAmount (y : IntInf.int) : word option = if IntInf.>= (y, sixtyThree) then NONE else SOME (Word.fromInt (IntInf.toInt y))
  (* reals: the host's, with the rounding of a real into an integer by the mode the primitive names *)
  fun mkReal r = B.vReal (Real.toString r)
  fun reals (f : real * real -> real) v = let val (x, y) = B.pairOf v in mkReal (f (realOf x, realOf y)) end
  fun realCmp (f : real * real -> bool) v = let val (x, y) = B.pairOf v in B.vBool (f (realOf x, realOf y)) end
  fun realToInt (mode : IEEEReal.rounding_mode) v =
    checked (Real.toLargeInt mode (realOf v)) handle Overflow => packet (en "Overflow") | Domain => packet (en "Domain")
  fun strCmp (f : string * string -> bool) v = let val (x, y) = B.pairOf v in B.vBool (f (strOf x, strOf y)) end
  fun charCmp (f : IntInf.int * IntInf.int -> bool) v = let val (x, y) = B.pairOf v in B.vBool (f (charOf x, charOf y)) end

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

  fun intToString (i : IntInf.int) = IntInf.toString i
  fun wordToString (w : IntInf.int) = hexString w

  fun numeric (name, fi : IntInf.int * IntInf.int -> IntInf.int, fr : real * real -> real, fw : IntInf.int * IntInf.int -> IntInf.int) v =
    let val (x, y) = B.pairOf v
    in case (x, y) of
         (Int i, Int j) => intOp fi v
       | (Con ("real", _), _) => mkReal (fr (realOf x, realOf y))
       | (Con ("word", _), _) => words fw v
       | _ => raise B.Undefined ("APPLY " ^ name)
    end
  fun compare (name, f : order -> bool) v =
    let val (x, y) = B.pairOf v
        val ord = (case (x, y) of
                     (Int i, Int j) => IntInf.compare (i, j)
                   | (Con ("real", _), _) => Real.compare (realOf x, realOf y)
                   | (Con ("word", _), _) => IntInf.compare (wordOf x, wordOf y)
                   | (Con ("char", _), _) => IntInf.compare (charOf x, charOf y)
                   | (Con ("string", _), _) => String.compare (strOf x, strOf y)
                   | _ => raise B.Undefined ("APPLY " ^ name))
    in B.vBool (f ord) end

  (* the book's `=` and the overloaded operators of Appendix E *)
  val bookApplies : (string * (term -> term)) list =
    [ ("=", fn v => let val (x, y) = B.pairOf v in B.vBool (equal (x, y)) end),
      ("+", numeric ("+", IntInf.+, Real.+, IntInf.+)),
      ("-", numeric ("-", IntInf.-, Real.-, IntInf.-)),
      ("*", numeric ("*", IntInf.*, Real.*, IntInf.* )),
      ("div", fn v => (let val (x, y) = B.pairOf v in
                         case (x, y) of (Int i, Int j) => intDivOp IntInf.div v
                                      | _ => if wordOf y = zero then packet (en "Div") else B.vWord (IntInf.div (wordOf x, wordOf y)) end)),
      ("mod", fn v => (let val (x, y) = B.pairOf v in
                         case (x, y) of (Int i, Int j) => intDivOp IntInf.mod v
                                      | _ => if wordOf y = zero then packet (en "Div") else B.vWord (IntInf.mod (wordOf x, wordOf y)) end)),
      ("/", fn v => let val (x, y) = B.pairOf v in mkReal (Real./ (realOf x, realOf y)) end),
      ("<", compare ("<", fn ord => ord = LESS)), (">", compare (">", fn ord => ord = GREATER)),
      ("<=", compare ("<=", fn ord => ord <> GREATER)), (">=", compare (">=", fn ord => ord <> LESS)),
      ("~", fn v => case deref v of Int _ => intNeg v | _ => mkReal (Real.~ (realOf v))),
      ("abs", fn v => case deref v of Int _ => intAbs v | _ => mkReal (Real.abs (realOf v))) ]

  (* the primitives (spec/prims.txt names and types) *)
  fun strSub v = let val (s, i) = B.pairOf v val s = strOf s val i = intOf i
                 in if IntInf.< (i, zero) orelse IntInf.>= (i, IntInf.fromInt (String.size s)) then packet (en "Subscript")
                    else B.vChar (Char.ord (String.sub (s, IntInf.toInt i))) end
  fun strExtract v =
    case deref v of
      Map [(_, s), (_, i), (_, n)] =>
        let val s = strOf s val i = intOf i val n = intOf n
        in if IntInf.< (i, zero) orelse IntInf.< (n, zero) orelse IntInf.> (IntInf.+ (i, n), IntInf.fromInt (String.size s)) then packet (en "Subscript")
           else B.vString (String.substring (s, IntInf.toInt i, IntInf.toInt n)) end
    | _ => raise B.Undefined "string_extract"
  fun intFromString s = (case IntInf.fromString s of SOME i => if inRange i then vOption (SOME (Int i)) else packet (en "Overflow") | NONE => vOption NONE)
  val primApplies : (string * (term -> term)) list =
    [ ("int_add", intOp IntInf.+), ("int_sub", intOp IntInf.-), ("int_mul", intOp IntInf.* ),
      ("int_div", intDivOp IntInf.div), ("int_mod", intDivOp IntInf.mod), ("int_quot", intDivOp IntInf.quot), ("int_rem", intDivOp IntInf.rem),
      ("int_neg", intNeg), ("int_abs", intAbs),
      ("int_lt", intCmp IntInf.<), ("int_le", intCmp IntInf.<=), ("int_gt", intCmp IntInf.>), ("int_ge", intCmp IntInf.>=),
      ("int_to_string", fn v => B.vString (intToString (intOf v))),
      ("int_from_string", fn v => intFromString (strOf v)),
      ("int_to_char", fn v => let val i = intOf v in if IntInf.< (i, zero) orelse IntInf.> (i, IntInf.fromInt 255) then packet (en "Chr") else vCharI i end),
      ("int_to_real", fn v => mkReal (Real.fromLargeInt (intOf v))),
      ("int_order", fn v => let val (x, y) = B.pairOf v in orderVal (IntInf.compare (intOf x, intOf y)) end),
      ("real_add", reals Real.+), ("real_sub", reals Real.-), ("real_mul", reals Real.* ), ("real_div", reals Real./),
      ("real_neg", fn v => mkReal (Real.~ (realOf v))), ("real_abs", fn v => mkReal (Real.abs (realOf v))),
      ("real_lt", realCmp Real.<), ("real_le", realCmp Real.<=), ("real_gt", realCmp Real.>), ("real_ge", realCmp Real.>=),
      ("real_eq", realCmp Real.==),
      ("real_floor", realToInt IEEEReal.TO_NEGINF), ("real_ceil", realToInt IEEEReal.TO_POSINF),
      ("real_round", realToInt IEEEReal.TO_NEAREST), ("real_trunc", realToInt IEEEReal.TO_ZERO),
      ("real_to_string", fn v => B.vString (realToString (realOf v))),
      ("real_from_string", fn v => vOption (Option.map mkReal (Real.fromString (strOf v)))),
      ("real_sqrt", fn v => mkReal (Math.sqrt (realOf v))),
      ("word_add", words IntInf.+), ("word_sub", words IntInf.-), ("word_mul", words IntInf.* ),
      ("word_div", fn v => let val (_, y) = B.pairOf v in if wordOf y = zero then packet (en "Div") else words IntInf.div v end),
      ("word_mod", fn v => let val (_, y) = B.pairOf v in if wordOf y = zero then packet (en "Div") else words IntInf.mod v end),
      ("word_lt", wordCmp IntInf.<), ("word_le", wordCmp IntInf.<=), ("word_gt", wordCmp IntInf.>), ("word_ge", wordCmp IntInf.>=),
      ("word_andb", words IntInf.andb), ("word_orb", words IntInf.orb), ("word_xorb", words IntInf.xorb),
      ("word_notb", fn v => B.vWord (wrapWord (IntInf.notb (wordOf v)))),
      ("word_lsl", fn v => let val (x, y) = B.pairOf v in B.vWord (case shiftAmount (wordOf y) of SOME w => wrapWord (IntInf.<< (wordOf x, w)) | NONE => zero) end),
      ("word_lsr", fn v => let val (x, y) = B.pairOf v in B.vWord (case shiftAmount (wordOf y) of SOME w => wrapWord (IntInf.~>> (wordOf x, w)) | NONE => zero) end),
      ("word_neg", fn v => B.vWord (wrapWord (IntInf.~ (wordOf v)))),
      ("word_to_int", fn v => let val w = wordOf v in if IntInf.> (w, maxInt63) then packet (en "Overflow") else Int w end),
      ("word_to_int_x", fn v => let val w = wordOf v in Int (if IntInf.> (w, maxInt63) then IntInf.- (w, two63) else w) end),
      ("word_from_int", fn v => B.vWord (wrapWord (intOf v))),
      ("word_order", fn v => let val (x, y) = B.pairOf v in orderVal (IntInf.compare (wordOf x, wordOf y)) end),
      ("word_to_string", fn v => B.vString (wordToString (wordOf v))),
      ("char_ord", fn v => Int (charOf v)),
      ("char_lt", charCmp IntInf.<), ("char_le", charCmp IntInf.<=), ("char_gt", charCmp IntInf.>), ("char_ge", charCmp IntInf.>=),
      ("char_order", fn v => let val (x, y) = B.pairOf v in orderVal (IntInf.compare (charOf x, charOf y)) end),
      ("string_size", fn v => ofInt (String.size (strOf v))),
      ("string_sub", strSub),
      ("string_concat", fn v => let val (x, y) = B.pairOf v in B.vString (strOf x ^ strOf y) end),
      ("string_extract", strExtract),
      ("string_lt", strCmp String.<), ("string_le", strCmp String.<=), ("string_gt", strCmp String.>), ("string_ge", strCmp String.>=),
      ("string_order", fn v => let val (x, y) = B.pairOf v in orderVal (String.compare (strOf x, strOf y)) end),
      ("string_from_char", fn v => B.vString (String.str (Char.chr (IntInf.toInt (charOf v))))),
      ("string_implode", fn v => B.vString (String.implode (List.map (fn c => Char.chr (IntInf.toInt (charOf c))) (B.listOf v)))),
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
