(* basis.sml -- the initial basis (Appendices C, D and E: B0 of both
   semantics, the overloading classes and the overloaded identifiers of
   Figure 27, the state) built from the `basis` sections of the loaded
   specification (spec/sml97/core.rs; a layer may add entries), and APPLY
   (6.4): the book's `=`, the overloaded operators and the primitives the
   prelude names with `_prim "NAME" : ty` (spec/sml97/prelude.sml,
   spec/prims.txt).  A `_prim "NAME"` is the identifier `_prim:NAME` of the
   initial basis, of type scheme forall 'a. 'a, which the prelude's type
   constraint fixes; its value is the basic value NAME.  An entry the engine
   cannot build is a loader warning (build, below).  Integers and words are
   IntInf under reading int.width (63 bits: an integer result outside the
   range is the packet Overflow, a word wraps); reals are the host's, printed
   as Rune prints them (realToString), so that every host build writes the
   same output (docs/building.md, rules 3 and 4). *)
structure Basis =
struct
  open Term
  structure B = Builtins
  structure P = RsParse

  fun tv n = Con ("tyvar", [Str n])
  val a = tv "'a"
  fun forall (vs, t) = Con ("forall", [Con ("tyvars", vs), t])
  fun arrow (x, y) = Con ("->", [x, y])
  fun rec' fields = Con ("rec", [Con ("row", [mapOf fields, Con ("closed", [])])])
  val unit = rec' []
  val V = Con ("v", []) val Cst = Con ("c", []) val Ex = Con ("e", [])

  (* ---- the basis built from the entries ---- *)
  exception Entry of string
  val built = ref 0
  val warnings : string list ref = ref []
  fun warn s = (warnings := s :: !warnings; P.warn ("basis: " ^ s))
  (* the type names of the `tyname` lines, over the engine's own (the builtins know int, bool, string, char, word, real,
     exn, list and ref by name) *)
  val predeclared = [("int", B.tInt), ("bool", B.tBool), ("string", B.tString), ("char", B.tChar), ("word", B.tWord),
                     ("real", B.tReal), ("exn", B.tExn), ("list", B.tList), ("ref", B.tRef)]
  val tynameTable : (string * term) list ref = ref []
  fun tynameOf n = (case List.find (fn (m, _) => m = n) (!tynameTable) of SOME (_, t) => SOME t | NONE => NONE)
  (* the overloading classes (Appendix E): each with its type names, the default first; and the `default` line *)
  val classTable : (string * string list) list ref = ref []
  val defaultTable : (string * string) list ref = ref []
  fun lower s = String.map Char.toLower s
  fun classNamed n = List.find (fn (c, _) => lower c = lower n) (!classTable)
  fun ovlTyvar members = tv ("'ov:" ^ String.concatWith "," members)

  (* a type or type scheme of Appendix C as the loader parsed it (rsparse.sml, parseTyScheme), as the engine's term *)
  fun resolveTy (t : term) : term =
    case t of
      Str tc => (case tynameOf tc of
                   SOME tn => B.basic tn
                 | NONE => (case classNamed tc of SOME (_, ms) => ovlTyvar ms | NONE => raise Entry ("unknown type constructor " ^ tc)))
    | Con ("con", [Con ("tys", ts), Str tc]) =>
        (case tynameOf tc of
           SOME tn => if arityOf tn = List.length ts then B.conTy (List.map resolveTy ts, tn)
                      else raise Entry ("type constructor " ^ tc ^ " applied to " ^ Int.toString (List.length ts) ^ " arguments")
         | NONE => raise Entry ("unknown type constructor " ^ tc))
    | Con ("rec", [Map kvs]) => rec' (List.map (fn (k, v) => (k, resolveTy v)) (mapList kvs))
    | Map ME => unit
    | Con ("tyvar", _) => t
    | Con ("->", [x, y]) => arrow (resolveTy x, resolveTy y)
    | Con ("forall", [Con ("tyvars", vs), body]) => forall (vs, resolveTy body)
    | Con ("Lambda", [Con ("tys", vs), body]) => Con ("Lambda", [Con ("tys", vs), resolveTy body])
    | _ => raise Entry ("not a type: " ^ toString t)
  (* a type function of a TE0 line: a type name, or Lambda *)
  fun resolveFcn (t : term) : term =
    case t of
      Str tc => (case tynameOf tc of SOME tn => tn | NONE => raise Entry ("unknown type constructor " ^ tc))
    | Con ("Lambda", _) => resolveTy t
    | _ => raise Entry ("not a type function: " ^ toString t)
  (* a type of Figure 27, over the overloading classes written in lower case: the class variables are bound *)
  fun resolveOverloaded (t : term) : term =
    let val ty = resolveTy t
        fun vars (t, acc) = (case t of
                               Con ("tyvar", [Str n]) => if String.isPrefix "'ov:" n andalso not (List.exists (fn v => equal (v, t)) acc) then acc @ [t] else acc
                             | Con (_, xs) => List.foldl vars acc xs
                             | Map kvs => mapFoldl (fn ((_, v), a) => vars (v, a)) acc kvs
                             | _ => acc)
    in case vars (ty, []) of [] => ty | vs => forall (vs, ty) end
  val statuses = [("c", Cst), ("v", V), ("e", Ex)]
  fun statusOf t = (case t of Con (s, []) => (case List.find (fn (n, _) => n = s) statuses of SOME (_, is) => is | NONE => raise Entry ("not a status: " ^ toString t)) | _ => raise Entry ("not a status: " ^ toString t))
  (* a static VE entry (sigma, is) *)
  fun staticEntry (t : term) : term =
    case t of Con ("tuple", [sigma, is]) => Con ("tuple", [resolveTy sigma, statusOf is]) | _ => raise Entry ("not (sigma, is): " ^ toString t)
  (* a dynamic VE entry (v, is): a constructor is its identifier, an exception constructor its exception name (Match and
     Bind are the engine's, the others fresh and registered under their vid, which the primitives find), a variable the
     basic value of its name (:= its own constant) *)
  fun exNameFor (vid : string) : term =
    if vid = "Match" then (nameExName (B.enMatch, "Match"); B.enMatch) else if vid = "Bind" then (nameExName (B.enBind, "Bind"); B.enBind)
    else (case findExName vid of SOME e => e | NONE => let val e = B.newExName vid in nameExName (e, vid); e end)
  fun dynEntry (vid : string, t : term) : term =
    case t of
      Con ("tuple", [v, is]) =>
        let val is = statusOf is
        in Con ("tuple", [if equal (is, Cst) then (case v of Str n => Str n | _ => raise Entry ("not a constructor: " ^ toString v))
                          else if equal (is, Ex) then exNameFor vid
                          else (case v of Con (":=", []) => v | Str n => Con ("BasVal", [Str n]) | _ => raise Entry ("not a basic value: " ^ toString v)),
                          is]) end
    | _ => raise Entry ("not (v, is): " ^ toString t)
  fun mapEntries (f : string * term -> term, m : term) : term =
    (case m of Map kvs => mapOf (List.map (fn (k, v) => (k, f (case deref k of Str n => n | _ => toString k, v))) (mapList kvs)) | _ => raise Entry ("not a map: " ^ toString m))
  fun idText t = (case t of Str n => n | Con (n, []) => n | _ => toString t)

  val staticTE : (term * term) list ref = ref []
  val staticVE : (term * term) list ref = ref []
  val dynTE : (term * term) list ref = ref []
  val dynVE : (term * term) list ref = ref []
  val t0 : term list ref = ref []
  val s0 : term ref = ref (Con ("State", [Map ME, emptySet]))

  (* the type names first, then the environments, then what refers to them (T0, s0); the classes before the
     overloaded identifiers; an entry that cannot be built is a warning and is left out *)
  fun build () =
    let
      val es = !P.basis
      fun one (e : P.basisEntry) (f : term -> unit) =
        (case #value e of
           SOME v => ((f v; built := !built + 1) handle Entry m => warn (#sem e ^ " " ^ #kind e ^ " " ^ #name e ^ ": " ^ m ^ " (not built)"))
         | NONE => warn (#sem e ^ " " ^ #kind e ^ " " ^ #name e ^ ": not parsed (not built)"))
      fun kind (sem, k) = List.filter (fn e => #sem e = sem andalso #kind e = k) es
      fun names (t : term) = List.map idText (setElems t)
      (* 1. type names *)
      val _ = List.app (fn e => one e (fn v =>
                case v of
                  Con ("tyname", [Str n, Int k, Str eq]) =>
                    let val k = IntInf.toInt k val eq = eq = "equality"
                    in case List.find (fn (m, _) => m = n) predeclared of
                         SOME (_, tn) => (if arityOf tn = k andalso #3 (tyNameInfo (case deref tn of Atom (_, i) => i | _ => 0)) = eq then ()
                                          else warn ("tyname " ^ n ^ ": the engine's " ^ n ^ " has another arity or equality attribute");
                                          tynameTable := !tynameTable @ [(n, tn)])
                       | NONE => tynameTable := !tynameTable @ [(n, newTyName (n, k, eq))]
                    end
                | _ => raise Entry "not a tyname line")) (kind ("static", "tyname"))
      (* 2. the overloading classes: basic classes list type names, composite ones classes; the default first *)
      val _ = List.app (fn e => one e (fn v =>
                case v of
                  Con ("default", _) => ()
                | _ => (case #kind e of
                          "default" => (case v of Map kvs => defaultTable := !defaultTable @ List.map (fn (c, t) => (idText (deref c), idText (deref t))) (mapList kvs) | _ => raise Entry "default")
                        | _ => raise Entry "default"))) (kind ("overloading", "default"))
      val _ = List.app (fn e => one e (fn v =>
                case v of
                  Con ("class", [Str ">=", ms]) =>
                    (List.app (fn n => if isSome (tynameOf n) then () else raise Entry ("unknown type name " ^ n)) (names ms);
                     classTable := !classTable @ [(#name e, names ms)])
                | Con ("class", [Str "=", ms]) =>
                    let val parts = List.map (fn c => case classNamed c of SOME (_, ms) => ms | NONE => raise Entry ("unknown class " ^ c)) (names ms)
                        val all = List.foldl (fn (ms, acc) => acc @ List.filter (fn m => not (List.exists (fn x => x = m) acc)) ms) [] parts
                        (* E.2: a composite class defaults to its int member when it has one *)
                        val dflt = (case List.find (fn (c, _) => c = "Int") (!defaultTable) of
                                      SOME (_, d) => if List.exists (fn m => m = d) all then SOME d else NONE | NONE => NONE)
                        val ordered = (case dflt of SOME d => d :: List.filter (fn m => m <> d) all | NONE => all)
                    in classTable := !classTable @ [(#name e, ordered)] end
                | _ => raise Entry "not a class line")) (kind ("overloading", "class"))
      val _ = classTable := List.map (fn (c, ms) => (case List.find (fn (c', _) => c' = c) (!defaultTable) of
                                                      SOME (_, d) => (c, d :: List.filter (fn m => m <> d) ms) | NONE => (c, ms))) (!classTable)
      val _ = B.sconClasses := !classTable
      (* 3. the environments *)
      val _ = List.app (fn e =>
                case (#sem e, #kind e) of
                  ("static", "TE0") => one e (fn v => case v of Con ("tuple", [th, ve]) => staticTE := !staticTE @ [(Str (#name e), Con ("tuple", [resolveFcn th, mapEntries (fn (_, x) => staticEntry x, ve)]))]
                                                               | _ => raise Entry "not (theta, VE)")
                | ("static", "VE0") => one e (fn v => staticVE := !staticVE @ [(Str (#name e), staticEntry v)])
                (* an overloaded identifier of Figure 27: its scheme in the static basis, and in the dynamic basis the basic
                   value of its name, whose APPLY case the section gives *)
                | ("overloading", "VE0") => one e (fn v => (staticVE := !staticVE @ [(Str (#name e), Con ("tuple", [resolveOverloaded v, V]))];
                                                           dynVE := !dynVE @ [(Str (#name e), Con ("tuple", [Con ("BasVal", [Str (#name e)]), V]))]))
                | ("dynamic", "TE0") => one e (fn v => dynTE := !dynTE @ [(Str (#name e), mapEntries (dynEntry, v))])
                | ("dynamic", "VE0") => one e (fn v => dynVE := !dynVE @ [(Str (#name e), dynEntry (#name e, v))])
                | _ => ()) es
      (* 4. the sets and the state *)
      val _ = List.app (fn e =>
                case (#sem e, #kind e, #name e) of
                  ("static", "=", "T0") => one e (fn v => t0 := List.map (fn n => case tynameOf n of SOME t => t | NONE => raise Entry ("unknown type name " ^ n)) (names v))
                | ("static", "=", n) => one e (fn v => if equal (v, Map ME) then () else raise Entry (n ^ " is not empty"))      (* F0, G0, SE0 *)
                | ("dynamic", "=", "s0") => one e (fn v => case v of Con ("tuple", [mem, ens]) => s0 := Con ("State", [Map ME, setOf (List.map exNameFor (names ens))])
                                                                   | _ => raise Entry "not (mem, ens)")
                | ("dynamic", "=", "BasVal") => one e (fn _ => ())
                | ("dynamic", "=", "BasExc") => one e (fn _ => ())
                | ("dynamic", "=", n) => one e (fn v => if equal (v, Map ME) then () else raise Entry (n ^ " is not empty"))
                | (_, "APPLY", b) => one e (fn _ => if List.exists (fn (n, _) => n = b) (!B.applyTable) then () else raise Entry ("no implementation of APPLY(" ^ b ^ ", ...)"))
                | _ => ()) es
    in () end

  val staticE = fn () => B.envOf (Map ME, mapOf (!staticTE), mapOf (!staticVE))
  fun staticBasis () = let val e = staticE () in Con ("Basis", [setOf (!t0 @ B.tynamesOf e), Map ME, Map ME, e]) end
  fun dynBasis () = Con ("Basis", [emptySet, Map ME, Map ME, B.envOf (Map ME, mapOf (!dynTE), mapOf (!dynVE))])
  fun initialState () = !s0
  fun summary () = Int.toString (!built) ^ " of " ^ Int.toString (List.length (!P.basis)) ^ " entries built (" ^
                   Int.toString (List.length (!tynameTable)) ^ " type names, " ^ Int.toString (List.length (!staticTE)) ^ " static TE0, " ^
                   Int.toString (List.length (!staticVE)) ^ " static VE0, " ^ Int.toString (List.length (!dynTE)) ^ " dynamic TE0, " ^
                   Int.toString (List.length (!dynVE)) ^ " dynamic VE0, " ^ Int.toString (List.length (!classTable)) ^ " overloading classes" ^
                   (if List.null (!warnings) then "" else "; " ^ Int.toString (List.length (!warnings)) ^ " not built")

  (* the exceptions the primitives raise (General's, which the basis section binds): found by their vid *)
  fun en n = (case findExName n of SOME e => e | NONE => raise B.Undefined ("exception " ^ n ^ " is not in the initial basis"))

  (* the primitives the prelude names: _prim:NAME in both bases *)
  fun withPrims (bs : term, bd : term, names : string list) : term * term =
    let
      val sve = mapOf (List.map (fn n => (Str ("_prim:" ^ n), Con ("tuple", [forall ([a], a), V]))) names)
      val dve = mapOf (List.map (fn n => (Str ("_prim:" ^ n), Con ("tuple", [Con ("BasVal", [Str n]), V]))) names)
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
    case (case deref v of Map m => mapList m | _ => []) of
      [(_, s), (_, i), (_, n)] =>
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
