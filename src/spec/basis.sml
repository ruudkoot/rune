(* basis.sml -- the initial basis (Appendices C, D and E: B0 of both
   semantics, the overloading classes and the overloaded identifiers of
   Figure 27, the state) built from the `basis` sections of the loaded
   specification (spec/sml97/core.rs; a layer may add entries), and APPLY
   (6.4): the book's `=`, the overloaded operators and the primitives the
   library names with `_prim "NAME" : ty` (lib/basis, spec/prims.txt), whose
   cases are the generated table src/spec/prims_apply.sml over the
   implementations of primimpl.sml.  A `_prim "NAME"` is the identifier
   `_prim:NAME` of the initial basis, of type scheme forall 'a. 'a, which
   the library's type constraint fixes; its value is the basic value NAME.
   An entry the engine cannot build is a loader warning (build, below).
   Integers and words are IntInf under reading int.width (63 bits: an
   integer result outside the range is the packet Overflow, a word wraps);
   reals are the host's, read and written by the exact arithmetic of
   primimpl.sml, so that every host build writes the same output
   (docs/building.md, rules 3 and 4).  The overloading classes live in
   Builtins (the library extends them: reading E.classes); this module
   fills them from the entries. *)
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
  (* the overloading classes (Appendix E) are Builtins' table; a class is named in a type by its bound variable 'ov:CLASS,
     whose members are read when the scheme is instantiated *)
  fun ovlTyvar (cls : string) = tv ("'ov:" ^ cls)

  (* a type or type scheme of Appendix C as the loader parsed it (rsparse.sml, parseTyScheme), as the engine's term.
     The recursions over the arguments and the fields are top-level mutual recursions, not maps with a local closure:
     MLKit 4.7.23's region inference fails on the latter here ("Impossible: Mul: diffef failed", as builtins.sml met) *)
  fun resolveTy (t : term) : term =
    case t of
      Str tc => (case tynameOf tc of
                   SOME tn => B.basic tn
                 | NONE => (case B.classNamed tc of SOME (c, _) => ovlTyvar c | NONE => raise Entry ("unknown type constructor " ^ tc)))
    | Con ("con", [Con ("tys", ts), Str tc]) =>
        (case tynameOf tc of
           SOME tn => if arityOf tn = List.length ts then B.conTy (resolveTys ts, tn)
                      else raise Entry ("type constructor " ^ tc ^ " applied to " ^ Int.toString (List.length ts) ^ " arguments")
         | NONE => raise Entry ("unknown type constructor " ^ tc))
    | Con ("rec", [Map kvs]) => rec' (resolveFields (mapList kvs))
    | Map ME => unit
    | Con ("tyvar", _) => t
    | Con ("->", [x, y]) => arrow (resolveTy x, resolveTy y)
    | Con ("forall", [Con ("tyvars", vs), body]) => forall (vs, resolveTy body)
    | Con ("Lambda", [Con ("tys", vs), body]) => Con ("Lambda", [Con ("tys", vs), resolveTy body])
    | _ => raise Entry ("not a type: " ^ toString t)
  and resolveTys [] = []
    | resolveTys (t :: ts) = resolveTy t :: resolveTys ts
  and resolveFields [] = []
    | resolveFields ((k, v) :: rest) = (k, resolveTy v) :: resolveFields rest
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
                       | NONE => let val t = newTyName (n, k, eq)
                                 in tynameTable := !tynameTable @ [(n, t)];
                                    (* an array admits equality whatever its elements, as a reference does (4.4) *)
                                    if n = "array" then identityTyNames := t :: !identityTyNames else ()
                                 end
                    end
                | _ => raise Entry "not a tyname line")) (kind ("static", "tyname"))
      (* 2. the overloading classes: basic classes list type names (by their keys: term.sml), composite ones classes; the
         `default` line names a class's default type (E.1) *)
      fun keyOfName n = (case tynameOf n of SOME t => tyNameKey t | NONE => raise Entry ("unknown type name " ^ n))
      val _ = List.app (fn e => one e (fn v =>
                case (#kind e, v) of
                  ("default", Map kvs) => List.app (fn (c, t) => B.setDefault (idText (deref c), keyOfName (idText (deref t)))) (mapList kvs)
                | _ => raise Entry "default")) (kind ("overloading", "default"))
      val _ = List.app (fn e => one e (fn v =>
                case v of
                  Con ("class", [Str ">=", ms]) => B.declareClass (#name e, B.Basic (List.map keyOfName (names ms)))
                | Con ("class", [Str "=", ms]) =>
                    (List.app (fn c => if isSome (B.classNamed c) then () else raise Entry ("unknown class " ^ c)) (names ms);
                     B.declareClass (#name e, B.Composite (names ms)))
                | _ => raise Entry "not a class line")) (kind ("overloading", "class"))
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
                | (_, "APPLY", b) => one e (fn _ => if isSome (StringMap.find (!B.applyIndex, b)) then () else raise Entry ("no implementation of APPLY(" ^ b ^ ", ...)"))
                | _ => ()) es
    in B.tynamesByName := !tynameTable end

  (* A layer's entries over an image written without the layer (specmain.sml, --image: the image of lib/basis is
     written over the sml97 files and the Rune layer, and replaces the bases built above): a `tyname` the image's static
     basis lacks is made afresh, after the image has restored the name counter (the one made at build would share its
     number with a name of the library), its TE0 entries join both bases and its name the T of the static basis, and a
     VE0 entry the image lacks joins likewise.  The entries the image has are the image's. *)
  fun supplement (bs : term, bd : term) : term * term =
    let
      val es = !P.basis
      val (_, teS, veS) = B.envParts (case bs of Con ("Basis", [_, _, _, e]) => e | _ => raise Entry "not a basis")
      fun hasTE n = isSome (mapFind (B.mapTreeOf teS, Str n))
      fun hasVE n = isSome (mapFind (B.mapTreeOf veS, Str n))
      val newTys : term list ref = ref []
      val sTE : (term * term) list ref = ref [] val dTE : (term * term) list ref = ref []
      val sVE : (term * term) list ref = ref [] val dVE : (term * term) list ref = ref []
      fun one (e : P.basisEntry) (f : term -> unit) =
        (case #value e of SOME v => (f v handle Entry m => warn (#sem e ^ " " ^ #kind e ^ " " ^ #name e ^ ": " ^ m ^ " (not built over the image)")) | NONE => ())
      val _ = List.app (fn e => if hasTE (#name e) then () else one e (fn v =>
                case v of
                  Con ("tyname", [Str n, Int k, Str eq]) =>
                    if List.exists (fn (m, _) => m = n) predeclared then ()
                    else let val t = newTyName (n, IntInf.toInt k, eq = "equality")
                         in tynameTable := List.map (fn (m, t') => if m = n then (m, t) else (m, t')) (!tynameTable); newTys := t :: !newTys end
                | _ => ())) (List.filter (fn e => #sem e = "static" andalso #kind e = "tyname") es)
      val _ = List.app (fn e =>
                case (#sem e, #kind e) of
                  ("static", "TE0") => if hasTE (#name e) then () else one e (fn v => case v of Con ("tuple", [th, ve]) => sTE := !sTE @ [(Str (#name e), Con ("tuple", [resolveFcn th, mapEntries (fn (_, x) => staticEntry x, ve)]))]
                                                                                   | _ => raise Entry "not (theta, VE)")
                | ("dynamic", "TE0") => if hasTE (#name e) then () else one e (fn v => dTE := !dTE @ [(Str (#name e), mapEntries (dynEntry, v))])
                | ("static", "VE0") => if hasVE (#name e) then () else one e (fn v => sVE := !sVE @ [(Str (#name e), staticEntry v)])
                | ("dynamic", "VE0") => if hasVE (#name e) then () else one e (fn v => dVE := !dVE @ [(Str (#name e), dynEntry (#name e, v))])
                | _ => ()) es
      val _ = B.tynamesByName := !tynameTable
    in
      if List.null (!newTys) andalso List.null (!sTE) andalso List.null (!sVE) andalso List.null (!dTE) andalso List.null (!dVE) then (bs, bd)
      else (B.plus (B.plus (bs, setOf (!newTys)), B.envOf (Map ME, mapOf (!sTE), mapOf (!sVE))), B.plus (bd, B.envOf (Map ME, mapOf (!dTE), mapOf (!dVE))))
    end

  val staticE = fn () => B.envOf (Map ME, mapOf (!staticTE), mapOf (!staticVE))
  fun staticBasis () = let val e = staticE () in Con ("Basis", [setOf (!t0 @ B.tynamesOf e), Map ME, Map ME, e]) end
  fun dynBasis () = Con ("Basis", [emptySet, Map ME, Map ME, B.envOf (Map ME, mapOf (!dynTE), mapOf (!dynVE))])
  fun initialState () = !s0
  fun summary () = Int.toString (!built) ^ " of " ^ Int.toString (List.length (!P.basis)) ^ " entries built (" ^
                   Int.toString (List.length (!tynameTable)) ^ " type names, " ^ Int.toString (List.length (!staticTE)) ^ " static TE0, " ^
                   Int.toString (List.length (!staticVE)) ^ " static VE0, " ^ Int.toString (List.length (!dynTE)) ^ " dynamic TE0, " ^
                   Int.toString (List.length (!dynVE)) ^ " dynamic VE0, " ^ Int.toString (List.length (!B.classDefs)) ^ " overloading classes" ^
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
  structure P = PrimImpl
  val packet = P.packet
  val intOf = P.intOf val strOf = P.strOf val realOf = P.realOf val wordOf = P.wordOf val charOf = P.charOf
  val en = P.en
  val mkReal = P.vReal
  val realToString = RealText.toString
  val wordToString = P.wordToString
  fun inRange r = P.inRange r

  (* the overloaded operators of Figure 27 at every type of their class (an int result outside the range is Overflow, a
     word wraps, a real is the host's double) *)
  fun numeric (name, fi : IntInf.int * IntInf.int -> IntInf.int, fr : real * real -> real, fw : IntInf.int * IntInf.int -> IntInf.int) v =
    let val (x, y) = B.pairOf v
    in case (x, y) of
         (Int i, Int j) => P.checked (fi (i, j))
       | (Con ("real", _), _) => mkReal (fr (realOf x, realOf y))
       | (Con ("word", _), _) => B.vWord (P.wrapWord (fw (wordOf x, wordOf y)))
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
  fun intDiv (f : IntInf.int * IntInf.int -> IntInf.int) v =
    let val (x, y) = B.pairOf v
    in case (x, y) of
         (Int i, Int j) => if j = zero then packet (en "Div") else P.checked (f (i, j))
       | _ => if wordOf y = zero then packet (en "Div") else B.vWord (f (wordOf x, wordOf y))
    end

  (* the book's `=` and the overloaded operators of Appendix E; `<>` and `!`, which Rune's compiler has built in and its
     library assumes, as the Rune layer's basis declares them (`!` reads the memory: reading 101.state) *)
  val bookApplies : (string * (term -> term)) list =
    [ ("=", fn v => let val (x, y) = B.pairOf v in B.vBool (equal (x, y)) end),
      ("<>", fn v => let val (x, y) = B.pairOf v in B.vBool (not (equal (x, y))) end),
      ("!", fn v => P.memGet (deref v)),
      ("+", numeric ("+", IntInf.+, Real.+, IntInf.+)),
      ("-", numeric ("-", IntInf.-, Real.-, IntInf.-)),
      ("*", numeric ("*", IntInf.*, Real.*, IntInf.* )),
      ("div", intDiv IntInf.div),
      ("mod", intDiv IntInf.mod),
      ("/", fn v => let val (x, y) = B.pairOf v in mkReal (Real./ (realOf x, realOf y)) end),
      ("<", compare ("<", fn ord => ord = LESS)), (">", compare (">", fn ord => ord = GREATER)),
      ("<=", compare ("<=", fn ord => ord <> GREATER)), (">=", compare (">=", fn ord => ord <> LESS)),
      ("~", fn v => case deref v of Int i => P.checked (IntInf.~ i) | Con ("word", _) => B.vWord (P.wrapWord (IntInf.~ (wordOf v))) | _ => mkReal (Real.~ (realOf v))),
      ("abs", fn v => case deref v of Int i => P.checked (IntInf.abs i) | _ => mkReal (Real.abs (realOf v))) ]

  (* the primitives of spec/prims.txt: the generated table, each case given its arguments by its arity (one value, or
     the components of the record {1 |-> v1, ..., n |-> vn}) *)
  fun values [] = []
    | values ((_, x) :: rest) = deref x :: values rest
  fun args (arity : int, v : term) : term list =
    if arity = 1 then [v]
    else (case B.pairList v of
            kvs => if List.length kvs = arity then values kvs else raise B.Undefined ("a primitive of " ^ Int.toString arity ^ " arguments"))
  (* the table's closures built by a top-level recursion rather than a map over the cases: MLKit 4.7.23's region
     inference fails ("Impossible: Mul: diffef failed") on a map whose function makes a closure applying a function of
     the list's own element *)
  fun applyCase (arity : int, f : term list -> term) : term -> term = fn v => f (args (arity, v))
  fun wrapCases [] = []
    | wrapCases ((name, arity, _, f) :: rest) = (name, applyCase (arity, f)) :: wrapCases rest
  val primApplies : (string * (term -> term)) list = wrapCases PrimsApply.cases
  val () = B.setApplyTable (bookApplies @ primApplies)
  val applyCount = List.length bookApplies + List.length primApplies
  val primCount = List.length primApplies
  fun hasPrim name = List.exists (fn (n, _, _, _) => n = name) PrimsApply.cases
  fun primClass name = (case List.find (fn (n, _, _, _) => n = name) PrimsApply.cases of SOME (_, _, c, _) => c | NONE => "")
  val routedCount = List.length (List.filter (fn (n, _, c, _) => c = "os" andalso List.exists (fn r => r = n) P.routedNames) PrimsApply.cases)
  fun classCount c = List.length (List.filter (fn (_, _, c', _) => c' = c) PrimsApply.cases)
end
