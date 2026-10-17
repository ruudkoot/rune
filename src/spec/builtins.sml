(* builtins.sml -- the operations of the book that the spec marks `builtin`
   (and the `where`-defined ones the engine does not interpret; M4 item 4
   of spec/notes/GATE-REPORT.md).  Every entry of `table` is one built-in:
   the "built-in count" of --check-spec. *)
structure Builtins =
struct
  open Term

  exception Undefined of string     (* a partial operation is undefined here: the premise fails *)
  exception Unknown of string       (* an argument is still an unsolved variable: the premise is delayed *)

  fun need (t, what) = case deref t of Var _ => raise Unknown what | t' => t'

  (* ---- the simple objects of the initial basis ---- *)
  val tInt = newTyName ("int", 0, true)
  val tBool = newTyName ("bool", 0, true)
  val tString = newTyName ("string", 0, true)
  val tChar = newTyName ("char", 0, true)
  val tWord = newTyName ("word", 0, true)
  val tReal = newTyName ("real", 0, false)
  val tExn = newTyName ("exn", 0, false)
  val tUnit = newTyName ("unit", 0, true)
  val tList = newTyName ("list", 1, true)
  val tRef = newTyName ("ref", 1, true)
  val () = refTyName := SOME tRef
  (* the keys of the basic types in the overloading classes (term.sml, tyNameKey) *)
  val () = List.app registerBasicKey [(tInt, "int"), (tWord, "word"), (tReal, "real"), (tChar, "char"), (tString, "string")]
  fun conTy (tys, t) = Con ("con", [Con ("tys", tys), t])
  fun basic t = conTy ([], t)
  val enMatch = Atom ("en", fresh ())
  val enBind = Atom ("en", fresh ())
  val basicExNames : (string * term) list ref = ref [("Match", enMatch), ("Bind", enBind)]
  fun exName name = case List.find (fn (n, _) => n = name) (!basicExNames) of SOME (_, e) => e | NONE => raise Undefined ("exname " ^ name)
  fun newExName name = let val e = Atom ("en", fresh ()) in basicExNames := (name, e) :: !basicExNames; e end

  (* ---- values ---- *)
  fun vString s = Con ("string", [Str s])
  fun vChar (c : int) = Con ("char", [Int (IntInf.fromInt c)])
  fun vWord w = Con ("word", [Int w])
  fun vReal r = Con ("real", [Str r])
  fun vBool b = Str (if b then "true" else "false")
  val vUnit = Map ME
  fun vTuple vs = Map (List.foldl (fn ((i, v), m) => mapInsert (m, ofInt i, v)) ME (ListPair.zip (List.tabulate (List.length vs, fn i => i + 1), vs)))
  fun vList [] = Str "nil"
    | vList (v :: vs) = Con ("tuple", [Str "::", vTuple [v, vList vs]])
  fun pairList v = (case deref v of Map m => mapList m | _ => [])
  fun listOf v = case deref v of Str "nil" => [] | Con ("tuple", [Str "::", p]) => (case pairList p of [(_, a), (_, b)] => deref a :: listOf b | _ => raise Undefined "list") | _ => raise Undefined "list"
  fun pairOf v = case pairList v of [(_, a), (_, b)] => (deref a, deref b) | _ => raise Undefined "pair"

  (* ---- environments ---- *)
  val emptyEnv = Con ("Env", [Map ME, Map ME, Map ME])
  fun envOf (se, te, ve) = Con ("Env", [se, te, ve])
  fun envParts t = case need (t, "Env") of Con ("Env", [se, te, ve]) => (se, te, ve) | t' => raise Undefined ("not an Env: " ^ toString t')
  fun ctxParts t = case need (t, "Context") of Con ("Context", [tn, u, e]) => (tn, u, e) | _ => raise Undefined "not a Context"
  fun basisParts t = case need (t, "Basis") of Con ("Basis", [tn, f, g, e]) => (tn, f, g, e) | _ => raise Undefined "not a Basis"
  fun stateParts t = case need (t, "State") of Con ("State", [mem, ens]) => (mem, ens) | _ => raise Undefined "not a State"
  fun mapTreeOf t = case need (t, "map") of Map m => m | Con ("FAIL", []) => raise Undefined "FAIL" | t' => raise Undefined ("not a map: " ^ toString t')
  fun mapOfT t = mapList (mapTreeOf t)     (* the entries in key order *)
  fun envOfAny t = (* Context, Basis or Env *)
    case need (t, "env") of
      Con ("Context", [_, _, e]) => e
    | Con ("Basis", [_, _, _, e]) => e
    | Con ("Env", _) => t
    | t' => raise Undefined ("not an environment: " ^ toString t')

  (* long identifiers: Str vid or Con("long", [Str strid, ..., Str id]) *)
  fun longParts id = case deref id of Con ("long", xs) => (List.map deref (List.take (xs, List.length xs - 1)), deref (List.last xs)) | x => ([], x)
  (* the wording of an undefined lookup is the oracle's vocabulary (the section Running a program of docs/spec.md): unbound identifier,
     unbound type constructor, unbound structure *)
  fun idText id = Pretty.id id
  fun lookupStr (e, strids) = List.foldl (fn (sid, e) => let val (se, _, _) = envParts e in case mapFind (mapTreeOf se, sid) of SOME e' => e' | NONE => raise Undefined ("unbound structure " ^ idText sid) end) (envOfAny e) strids
  fun lookupVE (e, id) = let val (strids, vid) = longParts id val (_, _, ve) = envParts (lookupStr (e, strids))
                         in case mapFind (mapTreeOf ve, vid) of SOME x => x | NONE => raise Undefined ("unbound identifier " ^ idText id) end
  fun lookupTE (e, id) = let val (strids, tc) = longParts id val (_, te, _) = envParts (lookupStr (e, strids))
                         in case mapFind (mapTreeOf te, tc) of SOME x => x | NONE => raise Undefined ("unbound type constructor " ^ idText id) end
  fun lookupSE (e, id) = let val (strids, sid) = longParts id val (se, _, _) = envParts (lookupStr (e, strids))
                         in case mapFind (mapTreeOf se, sid) of SOME x => x | NONE => raise Undefined ("unbound structure " ^ idText id) end

  (* ---- type variables and type names ---- *)
  fun tyvarsOf (t : term) : term list =     (* explicit tyvars and free unification variables, each once *)
    let fun go (t, acc) =
          case deref t of
            Var _ => if List.exists (fn x => equal (x, t)) acc then acc else deref t :: acc
          | Con ("tyvar", _) => if List.exists (fn x => equal (x, t)) acc then acc else deref t :: acc
          | Con ("forall", [Con ("tyvars", bs), body]) => List.filter (fn x => not (List.exists (fn b => equal (b, x)) bs)) (go (body, [])) @ acc
          | Con ("Lambda", [Con ("tys", bs), body]) => List.filter (fn x => not (List.exists (fn b => equal (b, x)) bs)) (go (body, [])) @ acc
          | Con (_, xs) => List.foldl go acc xs
          | Map kvs => mapFoldl (fn ((_, v), a) => go (v, a)) acc kvs
          | _ => acc
    in go (t, []) end
  fun tynamesOf (t : term) : term list =     (* the prefix (T) of a signature or functor signature binds (5.1) *)
    let fun go (t, acc) =
          case deref t of
            Atom ("t", _) => if List.exists (fn x => equal (x, t)) acc then acc else deref t :: acc
          | Con ("Sig", [tset, e]) => List.filter (fn x => not (setMember (x, tset))) (go (e, [])) @ acc
          | Con ("FunSig", [tset, e, sg]) => List.filter (fn x => not (setMember (x, tset))) (go (sg, go (e, []))) @ acc
          | Con (_, xs) => List.foldl go acc xs
          | Map kvs => mapFoldl (fn ((_, v), a) => go (v, a)) acc kvs
          | _ => acc
    in go (t, []) end

  (* substitute type variables (atoms or Vars) by terms *)
  fun subst (pairs : (term * term) list, t) =
    case deref t of
      Con (f, xs) => (case List.find (fn (a, _) => equal (a, t)) pairs of SOME (_, b) => b | NONE => Con (f, List.map (fn x => subst (pairs, x)) xs))
    | Map kvs => Map (mapMapv (fn (_, v) => subst (pairs, v)) kvs)
    | t' => (case List.find (fn (a, _) => equal (a, t')) pairs of SOME (_, b) => b | NONE => t')

  val tyvarCounter = ref 0
  fun freshTyVarName prefix = (tyvarCounter := !tyvarCounter + 1; Con ("tyvar", [Str (prefix ^ Int.toString (!tyvarCounter))]))

  (* ---- the overloading classes of Appendix E, as the basis section declares them (basis.sml fills the table) and as
     the library extends them (reading E.classes: a `_overload` declaration adds a type name to a basic class, and the
     composite classes follow).  A member is the key of a type name (term.sml); a class's members list its default first
     (E.1; E.2: a composite class defaults to its int member when it has one).  The classes are read by name when a
     scheme is instantiated (the bound variable 'ov:CLASS) and when a special constant is typed, so that an extension
     reaches every later use. ---- *)
  datatype classDef = Basic of string list | Composite of string list
  val classDefs : (string * classDef) list ref = ref []
  val classDefaults : (string * string) list ref = ref []        (* class |-> the key of its default type *)
  fun lower s = String.map Char.toLower s
  fun classNamed (n : string) = List.find (fn (c, _) => lower c = lower n) (!classDefs)
  fun classDefault (n : string) = (case List.find (fn (c, _) => lower c = lower n) (!classDefaults) of SOME (_, d) => SOME d | NONE => NONE)
  fun dedup l = List.foldl (fn (m, acc) => if List.exists (fn x => x = m) acc then acc else acc @ [m]) [] l
  fun putFirst (d : string option, ms : string list) = (case d of SOME k => if List.exists (fn m => m = k) ms then k :: List.filter (fn m => m <> k) ms else ms | NONE => ms)
  fun classMembers (n : string) : string list =
    case classNamed n of
      SOME (c, Basic ms) => putFirst (classDefault c, ms)
    | SOME (c, Composite parts) =>
        let val all = dedup (List.concat (List.map classMembers parts))
            val d = (case classDefault c of
                       SOME k => SOME k
                     | NONE => if List.exists (fn p => lower p = "int") parts then classDefault "Int" else NONE)
        in putFirst (d, all) end
    | NONE => []
  fun declareClass (name : string, def : classDef) = classDefs := List.filter (fn (c, _) => c <> name) (!classDefs) @ [(name, def)]
  fun setDefault (cls : string, key : string) = classDefaults := List.filter (fn (c, _) => c <> cls) (!classDefaults) @ [(cls, key)]
  fun extendClass (name : string, key : string) : bool =
    (case classNamed name of
       SOME (c, Basic ms) => (declareClass (c, Basic (if List.exists (fn m => m = key) ms then ms else ms @ [key])); true)
     | _ => false)
  (* the overloaded variables an instantiation makes, for the engine to record against the identifier it instantiated
     (ovlRecords: position, identifier, variable): reading E.classes gives an overloaded identifier of Figure 27 at a
     type the library added the structure's own value as its meaning, which the driver substitutes when the
     declaration crosses into the dynamic semantics (specmain.sml, crossing) *)
  val lastOvlVars : term list ref = ref []
  val ovlRecords : (int * string * term) list ref = ref []
  fun ovlVarOf (cls : string) = let val v = newOvlVar ("ov", classMembers cls) in lastOvlVars := v :: !lastOvlVars; v end
  val sconRecords : (int * term * term) list ref = ref []     (* position, the constant, its type (sconOf, below) *)
  (* reading E.default: an overloaded variable still undetermined takes the default type of its class, the first member
     (int for Int, WordInt, RealInt and Num; real for Real; word, string and char for Word, String and Char) *)
  fun defaultVar (r : mvar ref) : unit =
    (case !r of
       Free {ovl = SOME (c :: _), ...} => ignore (SpecUnify.bindVar (r, basic (case tyNameOfKey c of SOME t => t | NONE => tInt)))
     | _ => ())
  fun defaultOverloadedIn (t : term) : unit = List.app defaultVar (SpecUnify.freeVars t)
  (* HaMLet's bound (`engine declaration`, engine.sml solve): the records made since a value declaration began *)
  fun defaultRecordsSince (ovlMark : int, sconMark : int) : unit =
    (List.app (fn (_, _, v) => defaultOverloadedIn v) (List.take (!ovlRecords, List.length (!ovlRecords) - ovlMark));
     List.app (fn (_, _, ty) => defaultOverloadedIn ty) (List.take (!sconRecords, List.length (!sconRecords) - sconMark)))

  (* the kind of a class's members when all are of one basic class (int for Int's members, real for Real's ...), for the
     unifier's wording of a failed binding (specunify.sml, kindOfMembers): NONE when the members span the basic classes *)
  fun kindOfMembers (ms : string list) : string option =
    let val basics = [("Int", "int"), ("Word", "word"), ("Real", "real"), ("String", "string"), ("Char", "char")]
        fun inClass c m = List.exists (fn x => x = m) (classMembers c)
    in case List.filter (fn (c, _) => List.all (inClass c) ms) basics of
         [(_, k)] => if List.null ms then NONE else SOME k
       | _ => NONE
    end
  val () = SpecUnify.kindOfMembers := kindOfMembers

  (* instantiation sigma > tau: the bound variables become fresh unification variables *)
  fun instantiate (sigma : term) : term =
    case deref sigma of
      Con ("forall", [Con ("tyvars", bs), body]) =>
        let fun freshFor b =
              (case deref b of
                 Con ("tyvar", [Str n]) =>
                   if String.isPrefix "'ov:" n then ovlVarOf (String.extract (n, 4, NONE))
                   else if String.isPrefix "''ov:" n then
                     let val v = ovlVarOf (String.extract (n, 5, NONE))
                     in SpecUnify.forceEq v; v end
                   else if String.isPrefix "'row#" n then
                     (* a generalised flexible row (reading 4.11.program): the instance joins the group of the row it came from *)
                     newVar ("rho#" ^ (case String.fields (fn c => c = #".") (String.extract (n, 5, NONE)) of g :: _ => g | [] => "0"), SpecUnify.sortRowType)
                   else if String.isPrefix "'row" n then newVar ("rho", SpecUnify.sortRowType)
                   else if String.isPrefix "''" n then newEqVar ("tau", SpecUnify.sortType)     (* an equality type variable (4.4) *)
                   else newVar ("tau", SpecUnify.sortType)
               | _ => newVar ("tau", SpecUnify.sortType))
        in subst (List.map (fn b => (b, freshFor b)) bs, body) end
    | t => t

  (* generalisation: bind each free variable not excluded to a fresh rigid type variable *)
  fun generalise (tau : term, excluded : term list) : term =
    let
      val vs = List.filter (fn v => not (List.exists (fn x => equal (x, v)) excluded)) (tyvarsOf tau)
      val bound =
        List.mapPartial (fn v =>
          case v of
            Var (r as ref (Free {ovl = SOME _, ...})) => NONE        (* overloaded: defaulted later (reading E.default) *)
          | Var (r as ref (Free {sorts, eq, ...})) =>
              if List.exists (fn s => s = "RowType") (SpecUnify.sortNames sorts) then
                (* an open row: under reading 4.11.records it stays open (restriction 4.11.flexible reports it at the end
                   of the top-level declaration); under 4.11.program it is generalised with its group, whose label set the
                   first use fixes for every instance (specunify.sml, the row groups) *)
                if !SpecUnify.rowsSharedRef then
                  let val g = SpecUnify.groupOfRow r
                      val a = freshTyVarName ("'row#" ^ Int.toString (SpecUnify.idOf (SpecUnify.rootGroup g)) ^ ".")
                  in if SpecUnify.bindVar (r, a) then SOME a else NONE end
                else NONE
              else let val a = freshTyVarName (if eq then "''a" else "'a")
                   in if SpecUnify.bindVar (r, a) then SOME a else NONE end
          | Con ("tyvar", _) => SOME v
          | _ => NONE) vs
    in if List.null bound then tau else Con ("forall", [Con ("tyvars", bound), tau]) end

  (* ---- non-expansive expressions (4.7) ---- *)
  fun isConExp (c, e) =
    case deref e of
      Con ("exp/atexp", [a]) => isConAt (c, a)
    | Con ("exp/exp : ty", [e', _]) => isConExp (c, e')
    | _ => false
  and isConAt (c, a) =
    case deref a of
      Con ("atexp/longvid", [id]) =>
        (case deref id of Str "ref" => false | _ =>
          (let val st = (case lookupVE (c, id) of Con ("tuple", [_, is]) => deref is | _ => Con ("v", []))
           in st = Con ("c", []) orelse st = Con ("e", []) end handle Undefined _ => false))
    | Con ("atexp/( exp )", [e]) => isConExp (c, e)
    | _ => false
  fun nonexpansive (c, e) =
    case deref e of
      Con ("exp/atexp", [a]) => nonexpAt (c, a)
    | Con ("exp/exp atexp", [f, a]) => isConExp (c, f) andalso nonexpAt (c, a)
    | Con ("exp/exp : ty", [e', _]) => nonexpansive (c, e')
    | Con ("exp/fn match", _) => true
    | Con ("exp/$ atexp", [a]) => nonexpAt (c, a)      (* the lazy layer: a suspension is non-expansive iff its body is (reading 4.7.suspension) *)
    | _ => false
  and nonexpAt (c, a) =
    case deref a of
      Con ("atexp/scon", _) => true
    | Con ("atexp/longvid", _) => true
    | Con ("atexp/{ <exprow> }", [opt]) => (case deref opt of Con ("<>", [row]) => nonexpRow (c, row) | _ => true)
    | Con ("atexp/( exp )", [e]) => nonexpansive (c, e)
    | _ => false
  and nonexpRow (c, row) =
    case deref row of
      Con ("exprow/lab = exp <, exprow>", [_, e, opt]) => nonexpansive (c, e) andalso (case deref opt of Con ("<>", [r]) => nonexpRow (c, r) | _ => true)
    | _ => false

  (* the variables bound by a pattern (Section 2.9: a vid is a variable unless it has constructor status in C) *)
  fun patVars (cOpt : term option, p : term) : term list =
    case deref p of
      Con ("pat/atpat", [a]) => atpatVars (cOpt, a)
    | Con ("pat/longvid atpat", [_, a]) => atpatVars (cOpt, a)
    | Con ("pat/pat : ty", [p', _]) => patVars (cOpt, p')
    | Con ("pat/vid <: ty> as pat", [v, _, p']) => deref v :: patVars (cOpt, p')
    | Con ("pat/$ atpat", [a]) => atpatVars (cOpt, a)      (* the lazy layer's forcing pattern binds what its pattern binds *)
    | _ => []
  and atpatVars (cOpt, a) =
    case deref a of
      Con ("atpat/longvid", [id]) =>
        (case (deref id, cOpt) of
           (Str v, NONE) => [Str v]
         | (Str v, SOME c) => ((case lookupVE (c, id) of Con ("tuple", [_, is]) => if deref is = Con ("v", []) then [Str v] else [] | _ => [Str v]) handle Undefined _ => [Str v])
         | _ => [])
    | Con ("atpat/{ <patrow> }", [opt]) => (case deref opt of Con ("<>", [row]) => patrowVars (cOpt, row) | _ => [])
    | Con ("atpat/( pat )", [p]) => patVars (cOpt, p)
    | _ => []
  and patrowVars (cOpt, row) =
    case deref row of
      Con ("patrow/lab = pat <, patrow>", [_, p, opt]) => patVars (cOpt, p) @ (case deref opt of Con ("<>", [r]) => patrowVars (cOpt, r) | _ => [])
    | _ => []

  (* which expression binds each vid in a valbind *)
  fun valbindExps (c, vb) : (term * term) list =
    case deref vb of
      Con ("valbind/pat = exp <and valbind>", [p, e, opt]) =>
        List.map (fn v => (v, e)) (patVars (SOME c, p)) @ (case deref opt of Con ("<>", [vb']) => valbindExps (c, vb') | _ => [])
    | Con ("valbind/rec valbind", [vb']) => valbindExps (c, vb')
    | _ => []

  (* Clos_{C,valbind} VE *)
  fun closValbind (c, vb, ve) =
    let
      val cvars = tyvarsOf c
      val binders = valbindExps (c, vb)
    in
      Map (mapMapv (fn (vid, entry) =>
        case deref entry of
          Con ("tuple", [tau, is]) =>
            let val nonexp = (case List.find (fn (v, _) => equal (v, vid)) binders of SOME (_, e) => nonexpansive (c, e) | NONE => true)
            in Con ("tuple", [if nonexp then generalise (tau, cvars) else tau, is]) end
        | _ => entry) (mapTreeOf ve))
    end

  fun closAll ve = Map (mapMapv (fn (_, entry) => case deref entry of Con ("tuple", [tau, is]) => Con ("tuple", [generalise (tau, []), is]) | _ => entry) (mapTreeOf ve))

  (* ---- modification + and (+) ---- *)
  fun isRow t = case deref t of Con ("row", _) => true | _ => false
  fun rowPlus (a, b) =
    let val (m1, t1) = SpecUnify.rowOf a val (m2, t2) = SpecUnify.rowOf b
    in Con ("row", [Map (mapOfList (alistPlus (m1, m2))), (case deref t2 of Con ("closed", []) => t1 | t => t)]) end
  fun classifyMap m = (* which component of an Env a bare map belongs to *)
    case mapFirst m of
      NONE => "VE"
    | SOME (_, v) => (case deref v of
                        Con ("Env", _) => "SE"
                      | Con ("FunSig", _) => "F"
                      | Con ("Sig", _) => "G"
                      | Con ("Int", _) => "G"                           (* a dynamic signature environment: sigid |-> I (7.2) *)
                      | Con ("tuple", [Con (":", _), _, _]) => "F"      (* a dynamic functor closure (strid : I, strexp, B) *)
                      | Con ("tuple", [_, is]) => (case deref is of Con ("v", []) => "VE" | Con ("c", []) => "VE" | Con ("e", []) => "VE" | _ => "TE")
                      | Map _ => "TE"
                      | _ => "VE")
  fun envPlusMap (e, m) =
    let val (se, te, ve) = envParts e
    in case classifyMap m of
         "SE" => envOf (Map (mapPlus (mapTreeOf se, m)), te, ve)
       | "TE" => envOf (se, Map (mapPlus (mapTreeOf te, m)), ve)
       | _ => envOf (se, te, Map (mapPlus (mapTreeOf ve, m)))
    end
  fun envPlus (e1, e2) =
    let val (se1, te1, ve1) = envParts e1 val (se2, te2, ve2) = envParts e2
    in envOf (Map (mapPlus (mapTreeOf se1, mapTreeOf se2)), Map (mapPlus (mapTreeOf te1, mapTreeOf te2)), Map (mapPlus (mapTreeOf ve1, mapTreeOf ve2))) end
  fun isTyVarSet s = List.all (fn x => case deref x of Con ("tyvar", _) => true | Var _ => true | _ => false) (setElems s) andalso not (List.null (setElems s))
  fun plus (a, b) =
    case (need (a, "+ left"), deref b) of
      (_, Var _) => (case deref a of Map m => Con ("row", [Map m, b]) | Con ("row", _) => rowPlus (a, b) | _ => raise Unknown "+ right")
    | (Con ("FAIL", []), _) => fail
    | (_, Con ("FAIL", [])) => fail
    | (Map m1, Map m2) => Map (mapPlus (m1, m2))
    | (Map _, Con ("row", _)) => rowPlus (a, b)
    | (Con ("row", _), _) => rowPlus (a, b)
    | (Con ("Env", _), Con ("Env", _)) => envPlus (a, b)
    | (Con ("Env", _), Map m) => envPlusMap (a, m)
    | (Con ("Env", _), Con ("tuple", [se, te, ve])) => envPlus (a, Con ("Env", [se, te, ve]))     (* 4.3: a tuple written for an Env (E + ({}, {}, VE)) *)
    | (Con ("Context", [tn, u, e]), Con ("Env", _)) => Con ("Context", [tn, u, envPlus (e, b)])
    | (Con ("Context", [tn, u, e]), Map m) => Con ("Context", [tn, u, envPlusMap (e, m)])
    | (Con ("Context", [tn, u, e]), Con ("set", _)) => if isTyVarSet b then Con ("Context", [tn, setUnion (u, b), e]) else Con ("Context", [setUnion (tn, b), u, e])
    | (Con ("Context", [tn, u, e]), Con ("tuple", [tn', e'])) => Con ("Context", [setUnion (tn, tn'), u, plus (e, e')])     (* C + (T, X): X an Env or a component *)
    | (Con ("Context", [tn, u, e]), Con ("tuple", [tn', u', e'])) => Con ("Context", [setUnion (tn, tn'), setUnion (u, u'), plus (e, e')])
    | (Con ("Basis", [tn, f, g, e]), Con ("Env", _)) => Con ("Basis", [tn, f, g, envPlus (e, b)])
    | (Con ("Basis", [tn, f, g, e]), Map m) => (case classifyMap m of
                                                  "F" => Con ("Basis", [tn, Map (mapPlus (mapTreeOf f, m)), g, e])
                                                | "G" => Con ("Basis", [tn, f, Map (mapPlus (mapTreeOf g, m)), e])
                                                | _ => Con ("Basis", [tn, f, g, envPlusMap (e, m)]))
    | (Con ("Basis", [tn, f, g, e]), Con ("Basis", [tn', f', g', e'])) =>     (* B + B' (5.1): each component modified, T by union *)
        Con ("Basis", [setUnion (tn, tn'), Map (mapPlus (mapTreeOf f, mapTreeOf f')), Map (mapPlus (mapTreeOf g, mapTreeOf g')), envPlus (e, e')])
    | (Con ("IntBasis", [g, i]), Con ("Int", _)) => Con ("IntBasis", [g, plus (i, b)])     (* IB + I (7.2) *)
    | (Con ("Int", [si, ti, vi]), Con ("Int", [si', ti', vi'])) =>
        Con ("Int", [Map (mapPlus (mapTreeOf si, mapTreeOf si')), Map (mapPlus (mapTreeOf ti, mapTreeOf ti')), Map (mapPlus (mapTreeOf vi, mapTreeOf vi'))])
    | (Con ("Basis", [tn, f, g, e]), Con ("set", _)) => Con ("Basis", [setUnion (tn, b), f, g, e])
    | (Con ("Basis", [tn, f, g, e]), Con ("tuple", [tn', e'])) =>     (* B + (T, X): X an Env, a component or a basis (5.1, Chapter 8) *)
        (case deref e' of
           Con ("Basis", _) => plus (Con ("Basis", [setUnion (tn, tn'), f, g, e]), e')
         | Map _ => plus (Con ("Basis", [setUnion (tn, tn'), f, g, e]), e')     (* F or G of rules 88 and 89 (B (+) G in a chain), or an environment component *)
         | _ => Con ("Basis", [setUnion (tn, tn'), f, g, plus (e, e')]))
    | (Con ("Basis", _), Con ("tuple", [tn', f', g', e'])) => plus (a, Con ("Basis", [tn', f', g', e']))     (* a tuple written for a Basis *)
    | (Con ("State", [mem, ens]), Map m) => Con ("State", [Map (mapPlus (mapTreeOf mem, m)), ens])
    | (Con ("State", [mem, ens]), Con ("set", _)) => Con ("State", [mem, setUnion (ens, b)])
    | (x, y) => raise Undefined ("+ undefined on " ^ toString x ^ " and " ^ toString y)

  fun oplus (a, b) =   (* C (+) E = C + (tynames E, E); C (+) (VE, TE) = C (+) ((VE, TE) in Env) *)
    case (deref a, deref b) of
      (Con ("tuple", [bs, bd]), Con ("tuple", [bs', bd'])) =>     (* Chapter 8: (B_STAT, B_DYN) (+) (B_STAT', B_DYN') = (B_STAT (+) B_STAT', B_DYN + B_DYN') *)
        Con ("tuple", [oplus (bs, bs'), plus (bd, bd')])
    | _ =>
    let val tn = setOf (tynamesOf b)
        val b' = (case deref b of
                    (* a bare map: a type, structure or value environment into an Env; F and G of rules 88 and 89 (and 184
                       and 185 in a chain `fundec <topdec>`) are the basis's own components, which plus places *)
                    Map m => (case classifyMap m of "TE" => envOf (Map ME, b, Map ME) | "SE" => envOf (b, Map ME, Map ME) | "F" => b | "G" => b | _ => envOf (Map ME, Map ME, b))
                  | Con ("tuple", [x, y]) => (case (deref x, deref y) of (Map mx, Map my) => (case (classifyMap mx, classifyMap my) of ("VE", _) => envOf (Map ME, y, x) | (_, "VE") => envOf (Map ME, x, y) | _ => b) | _ => b)
                  | _ => b)
    in plus (plus (a, tn), b') end

  (* ---- Rec (6.6) ---- *)
  fun recVE ve =
    let val m = mapTreeOf ve
    in Map (mapMapv (fn (_, entry) =>
         case deref entry of
           Con ("tuple", [clos, is]) =>
             (case deref clos of
                Con ("tuple", [match, e, _]) => if deref is = Con ("v", []) then Con ("tuple", [Con ("tuple", [match, e, Map m]), is]) else entry
              | _ => entry)
         | _ => entry) m) end

  (* ---- Inter (7.2): the interface of an environment, the interface basis of a basis ---- *)
  fun interVE ve = Map (mapMapv (fn (_, x) => case deref x of Con ("tuple", [_, is]) => is | _ => x) (mapTreeOf ve))
  (* the recursion over the substructures is a top-level mutual recursion, not a recursive call from inside a local
     function: MLKit 4.7.23's region inference fails on the latter here ("Impossible: Mul: diffef failed") *)
  fun interEnv e =
    let val (se, te, ve) = envParts e
    in Con ("Int", [mapOf (interStrs (mapOfT se)), Map (mapMapv (fn (_, ve') => interVE ve') (mapTreeOf te)), interVE ve]) end
  and interStrs [] = []
    | interStrs ((sid, e') :: rest) = (sid, interEnv e') :: interStrs rest

  (* ---- special constants ---- *)
  (* reading E.scon: a constant is overloaded within its basic class (Appendix E.1): Int for an integer constant, Word, Real,
     String and Char for the others, the classes as the basis section of the specification declares them and the library
     extends them (classMembers: the class's default first).  A class of one member is that type; a larger one is an
     overloaded variable, defaulted by E.default at the end of the declaration.  Every constant typed is recorded with its
     position and its type, so that the driver can check it against the type it resolves to (the width of the type's
     constants: reading E.classes) and rewrite it for a type whose constants a function of the library reads (the `via`
     form); a wide string or character constant (a code point above 255, the kind wstring or wchar) is typed in the class
     of its 8-bit kind and rejected at an 8-bit type by that check. *)
  fun sconKind sc = (case deref sc of Con ("scon", Str k :: _) => k | _ => raise Undefined "scon")
  fun sconClass k = (case k of "int" => "Int" | "word" => "Word" | "real" => "Real" | "string" => "String" | "wstring" => "String" | "char" => "Char" | "wchar" => "Char" | _ => raise Undefined "scon")
  fun sconType sc =
    let val k = sconKind sc
        val cls = sconClass k
        val base = (case cls of "Int" => basic tInt | "Word" => basic tWord | "Real" => basic tReal | "String" => basic tString | _ => basic tChar)
        val ty = (case classMembers cls of _ :: _ :: _ => ovlVarOf cls | _ => base)
        val _ = (case posOf sc of SOME p => sconRecords := (p, deref sc, ty) :: !sconRecords | NONE => ())
    in ty end
  fun sconVal sc = case deref sc of
      Con ("scon", [Str _, _, v]) => v      (* a constant the library's function has read (the via form): its value *)
    | Con ("scon", [Str k, v]) => (case (k, deref v) of ("int", Int n) => Int n | ("word", Int n) => vWord n | ("real", Str r) => vReal r | ("string", Str s) => vString s | ("char", Int c) => Con ("char", [Int c])
                                   | ("wstring", _) => raise Undefined "wide string constant at an 8-bit type" | ("wchar", _) => raise Undefined "wide character constant at an 8-bit type"
                                   | _ => raise Undefined "scon")
    | _ => raise Undefined "scon"

  (* ---- type function application ---- *)
  fun tyapp (tys, theta) =
    case deref theta of
      Atom ("t", _) => if List.length (case deref tys of Con ("tys", xs) => xs | _ => raise Unknown "tys") = arityOf theta then Con ("con", [tys, theta]) else raise Undefined "arity"
    | Con ("Lambda", [Con ("tys", bs), body]) =>
        let val args = (case deref tys of Con ("tys", xs) => xs | _ => raise Unknown "tys")
        in if List.length args = List.length bs then subst (ListPair.zip (bs, args), body) else raise Undefined "arity" end
    | Var _ => raise Unknown "theta"
    | _ => raise Undefined "tyapp"

  (* ---- TE maximises equality (4.9): the greatest fixpoint over the equality attributes ---- *)
  fun admitsEq t =
    case deref t of
      Con ("tyvar", _) => true
    | Var _ => true
    | Con ("rec", [row]) => List.all (fn (_, v) => admitsEq v) (#1 (SpecUnify.rowOf row))
    | Con ("con", [tys, tn]) => isIdentityTyName tn orelse ((#3 (tyNameInfo (case deref tn of Atom (_, i) => i | _ => 0))) andalso List.all admitsEq (case deref tys of Con ("tys", xs) => xs | _ => []))
    | Con ("->", _) => false
    | _ => false
  fun maximises te =
    let
      val entries = List.mapPartial (fn (_, ts) => case deref ts of Con ("tuple", [t, ve]) => (case deref t of Atom ("t", _) => SOME (t, ve) | _ => NONE) | _ => NONE) (mapOfT te)
      val _ = List.app (fn (t, _) => setEq (t, true)) entries
      fun respects (t, ve) =
        List.all (fn (_, entry) =>
          case deref entry of
            Con ("tuple", [sigma, _]) =>
              (case deref (case deref sigma of Con ("forall", [_, b]) => b | s => s) of
                 Con ("->", [arg, _]) => admitsEq arg
               | _ => true)
          | _ => true) (mapOfT ve)
      fun iterate () =
        let val changed = List.foldl (fn ((t, ve), ch) => if #3 (tyNameInfo (case deref t of Atom (_, i) => i | _ => 0)) andalso not (respects (t, ve)) then (setEq (t, false); true) else ch) false entries
        in if changed then iterate () else () end
    in iterate (); true end

  (* ---- Abs(TE, E) (4.9): the constructors of TE's type structures are hidden and the type names of TE are
     replaced, in TE and E, by new names that do not admit equality ---- *)
  fun absEnv (te, e) =
    let
      val names = List.mapPartial (fn (_, ts) => case deref ts of Con ("tuple", [t, _]) => (case deref t of Atom ("t", i) => SOME t | _ => NONE) | _ => NONE) (mapOfT te)
      val renaming = List.map (fn t => let val (n, a, _) = tyNameInfo (case deref t of Atom (_, i) => i | _ => 0) in (t, newTyName (n, a, false)) end) names
      fun ren x = subst (renaming, x)
      val te' = Map (mapMapv (fn (_, ts) => case deref ts of Con ("tuple", [t, _]) => Con ("tuple", [ren t, Map ME]) | x => ren x) (mapTreeOf te))
      val (se, teE, ve) = envParts e
    in envOf (ren se, Map (mapPlus (mapTreeOf (ren teE), mapTreeOf te')), ren ve) end

  (* ---- skeletons for the recursive premises (rules 17 and 26) ---- *)
  fun skeleton (phrase : term) : term =
    case deref phrase of
      Con ("datbind/tyvarseq tycon = conbind <and datbind>", [tvs, tycon, _, opt]) =>
        let val k = (case deref tvs of Con ("tys", xs) => List.length xs | _ => 0)
            (* the name starts with the maximal attribute: `TE maximises equality` (4.9) is the greatest fixpoint and only lowers
               it, and rule 19's `with dec` sees the same TE (the premise is `after`, the body is elaborated before it) *)
            val t = newTyName (toString tycon, k, true)
            val rest = (case deref opt of Con ("<>", [db]) => mapTreeOf (skeleton db) | _ => ME)
        in Map (mapInsert (rest, deref tycon, Con ("tuple", [t, Map ME]))) end
    | Con ("datdesc/tyvarseq tycon = condesc <and datdesc>", [tvs, tycon, _, opt]) =>     (* rule 71 as rule 17 *)
        let val k = (case deref tvs of Con ("tys", xs) => List.length xs | _ => 0)
            val t = newTyName (toString tycon, k, true)
            val rest = (case deref opt of Con ("<>", [db]) => mapTreeOf (skeleton db) | _ => ME)
        in Map (mapInsert (rest, deref tycon, Con ("tuple", [t, Map ME]))) end
    | Con ("valbind/pat = exp <and valbind>", [p, _, opt]) =>
        let val rest = (case deref opt of Con ("<>", [vb]) => mapTreeOf (skeleton vb) | _ => ME)
        in Map (List.foldl (fn (v, m) => mapInsert (m, v, Con ("tuple", [newVar ("tau", SpecUnify.sortType), Con ("v", [])]))) rest (patVars (NONE, p))) end
    | Con ("valbind/rec valbind", [vb]) => skeleton vb
    | t => raise Undefined ("skeleton of " ^ toString t)

  (* ---- APPLY (6.4): the basic values; filled by Basis.  A basic value of the library that reads or writes the memory
     (the state primitives of spec/prims.txt: ref_get, ref_set, the arrays) finds the state of rule 101 in applyState,
     which the engine sets before the premise APPLY(b, v) = v'/p runs (reading 101.state), and leaves the state it made
     in applyStateOut; an OS-bound primitive the oracle does not route raises Unsupported, which ends the run. ---- *)
  val applyTable : (string * (term -> term)) list ref = ref []
  val applyIndex : (term -> term) StringMap.map ref = ref StringMap.empty
  val applyState : term option ref = ref NONE
  val applyStateOut : term option ref = ref NONE
  exception Unsupported of string
  fun setApplyTable (t : (string * (term -> term)) list) =
    (applyTable := t; applyIndex := List.foldl (fn ((n, f), m) => StringMap.insert (m, n, f)) StringMap.empty t)
  fun apply (b, v) =
    case deref b of
      Con ("BasVal", [Str name]) => (case StringMap.find (!applyIndex, name) of SOME f => f (deref v) | NONE => raise Undefined ("APPLY " ^ name))
    | _ => raise Undefined "APPLY"

  (* ---- reading 80.equality: the equality attribute of a type name rule 80 generates is settled by the condition of the
     specification it is under (rule 69: does not admit; rule 70: admits); until then it is undetermined ---- *)
  val undeterminedEq : int list ref = ref []
  fun markUndetermined t = (case deref t of Atom ("t", i) => undeterminedEq := i :: !undeterminedEq | _ => ())
  fun isUndetermined t = (case deref t of Atom ("t", i) => List.exists (fn j => j = i) (!undeterminedEq) | _ => false)
  fun settleEq (t, b) = (case deref t of Atom ("t", i) => (undeterminedEq := List.filter (fn j => j <> i) (!undeterminedEq); setEq (t, b)) | _ => ())
  fun tyNameEq t = (case deref t of Atom ("t", i) => #3 (tyNameInfo i) | _ => false)
  (* a type function admits equality: a type name by its attribute, Lambda alpha^(k). tau when tau does with the alpha taken as equality variables *)
  fun fcnAdmitsEq theta = (case deref theta of Atom ("t", _) => not (isUndetermined theta) andalso tyNameEq theta | Con ("Lambda", [_, body]) => admitsEq body | _ => false)
  fun fcnArity theta = (case deref theta of Con ("Lambda", [Con ("tys", bs), _]) => List.length bs | _ => arityOf theta)
  fun fcnText theta = (case deref theta of Con ("Lambda", [Con ("tys", []), body]) => toString body | _ => toString theta)

  (* ---- 5.2: phi(A), a realisation applied to an object: every type name t in Supp phi is replaced by phi(t), a type
     constructor application by the application of the type function; the bound names of a prefix (T) inside A are fresh
     by construction (reading 54.names), so none needs changing ---- *)
  fun realise (phi : term, a : term) : term =
    let
      val m = mapTreeOf phi
      fun look t = (case deref t of Atom ("t", _) => mapFind (m, t) | _ => NONE)
      fun go t =
        case deref t of
          Con ("con", [tys, tn]) =>
            let val tys' = (case deref tys of Con ("tys", xs) => Con ("tys", List.map go xs) | x => go x)
            in case look tn of SOME theta => tyapp (tys', theta) | NONE => Con ("con", [tys', tn]) end
        | Con ("tuple", [theta, ve]) => Con ("tuple", [goFcn theta, go ve])      (* a type structure (theta, VE), or any pair *)
        | Con (f, xs) => Con (f, List.map go xs)
        | Map kvs => Map (mapMapv (fn (_, v) => go v) kvs)
        | t' => t'
      and goFcn th = (case look th of SOME theta => theta | NONE => go th)
    in go a end
  (* phi is a realisation only when t and phi(t) have the same arity (5.2); the wording is Rune's (rule 64, rule 78) *)
  fun checkRealisation (phi : term) : unit =
    List.app (fn (t, theta) =>
      if fcnArity theta <> arityOf t
      then raise Undefined ("type " ^ tyNameName t ^ " has " ^ Int.toString (arityOf t) ^ " parameter(s) but its definition has " ^ Int.toString (fcnArity theta))
      else ()) (mapOfT phi)
  (* 4.9 over an environment (rule 64): every type structure (theta, VE) with VE <> {} has theta a type name; a type
     function Lambda alpha^(k). alpha^(k) t is the type name t (4.4 identifies them), as a `where type` of a datatype by
     another datatype's name gives it *)
  fun isTyNameFcn (theta : term) : bool =
    case deref theta of
      Atom ("t", _) => true
    | Con ("Lambda", [Con ("tys", vs), body]) =>
        (case deref body of
           Con ("con", [args, t]) => (case (deref args, deref t) of
                                        (Con ("tys", xs), Atom ("t", _)) => List.length xs = List.length vs andalso ListPair.all equal (xs, vs)
                                      | _ => false)
         | _ => false)
    | _ => false
  (* the recursions over the substructures are top-level mutual recursions, as interEnv's is, for MLKit *)
  fun wellformed (e : term) : bool =
    let val (se, te, _) = envParts e
    in List.all (fn (_, ts) => case deref ts of Con ("tuple", [theta, ve]) => isTyNameFcn theta orelse List.null (mapOfT ve) | _ => true) (mapOfT te)
       andalso wellformedStrs (mapOfT se)
    end
  and wellformedStrs [] = true
    | wellformedStrs ((_, e') :: rest) = wellformed e' andalso wellformedStrs rest
  fun illformedAt (e : term) : string option =     (* the type constructor that fails, for the wording *)
    let val (se, te, _) = envParts e
        fun first [] = NONE | first (x :: xs) = (case x of SOME _ => x | NONE => first xs)
    in first (List.map (fn (tc, ts) => case deref ts of Con ("tuple", [theta, ve]) => if isTyNameFcn theta orelse List.null (mapOfT ve) then NONE else SOME (toString tc) | _ => NONE) (mapOfT te)
              @ illformedStrs (mapOfT se))
    end
  and illformedStrs [] = []
    | illformedStrs ((sid, e') :: rest) = Option.map (fn n => toString sid ^ "." ^ n) (illformedAt e') :: illformedStrs rest

  (* ---- reading 54.names: a signature's bound names are renamed apart each time it is used (rule 63's T inter (T of B) = {}) ---- *)
  fun renameSig (sg : term) : term =
    case deref sg of
      Con ("Sig", [tset, e]) =>
        let val renaming = List.map (fn t => let val (n, a, q) = tyNameInfo (case deref t of Atom (_, i) => i | _ => 0) in (t, newTyName (n, a, q)) end) (setElems tset)
        in Con ("Sig", [setOf (List.map #2 renaming), realise (mapOf renaming, e)]) end
    | t => t

  (* ---- 7.2: the cut-down E |> I ---- *)
  fun cutVE (ve, vi) = let val vt = mapTreeOf ve in mapOf (List.mapPartial (fn (vid, is) => case mapFind (vt, vid) of SOME x => (case deref x of Con ("tuple", [v, _]) => SOME (vid, Con ("tuple", [v, is])) | _ => NONE) | NONE => NONE) (mapOfT vi)) end
  fun cutdown (e, i) =
    case (need (e, "cutdown"), need (i, "cutdown")) of
      (Con ("Env", [se, te, ve]), Con ("Int", [si, ti, vi])) =>
        envOf (mapOf (cutdownStrs (mapOfT se, mapOfT si)),
               mapOf (List.mapPartial (fn (tycon, vi') => Option.map (fn ve' => (tycon, cutVE (ve', vi'))) (mapFind (mapTreeOf te, tycon))) (mapOfT ti)),
               cutVE (ve, vi))
    | (x, y) => raise Undefined ("cut-down of " ^ toString x ^ " by " ^ toString y)
  and cutdownStrs (_, []) = []
    | cutdownStrs (se, (strid, i') :: rest) =
        (case alistFind (se, strid) of SOME e' => (strid, cutdown (e', i')) :: cutdownStrs (se, rest) | NONE => cutdownStrs (se, rest))
  (* IB(strid1.....stridk.tycon): through SI of I (7.2) *)
  fun lookupTI (i, id) =
    let val (strids, tc) = longParts id
        val i' = List.foldl (fn (sid, i) => case need (i, "Int") of Con ("Int", [si, _, _]) => (case mapFind (mapTreeOf si, sid) of SOME x => x | NONE => raise Undefined ("unbound structure " ^ idText sid)) | _ => raise Undefined "Int") i strids
    in case need (i', "Int") of Con ("Int", [_, ti, _]) => (case mapFind (mapTreeOf ti, tc) of SOME x => x | NONE => raise Undefined ("unbound type constructor " ^ idText id)) | _ => raise Undefined "Int" end

  (* ---- the dispatch table: name -> implementation. Count = the built-in count. ---- *)
  fun domOf t = case need (t, "Dom") of
      Map m => setOf (List.map #1 (mapList m))
    | Con ("set", []) => emptySet
    | Con ("Context", [_, _, e]) => let val (_, _, ve) = envParts e in setOf (List.map #1 (mapOfT ve)) end
    | Con ("Env", [se, te, ve]) =>      (* the domains of the three components, tagged by their class (rule 77) *)
        setOf (List.map (fn (k, _) => Con ("dom", [Str "structure", k])) (mapOfT se) @ List.map (fn (k, _) => Con ("dom", [Str "type", k])) (mapOfT te)
               @ List.map (fn (k, _) => Con ("dom", [Str "value", k])) (mapOfT ve))
    | Con ("row", [m, _]) => setOf (List.map #1 (mapOfT m))
    | t' => raise Undefined ("Dom of " ^ toString t')
  fun ranOf t = setOf (List.map #2 (mapOfT t))

  (* The table, in three groups.  `marked`: the operations the text marks builtin, implemented here.  `notation`: the
     finite maps and sets of 4.2, which the text uses without defining, and the bases of the operations the text
     defines by clauses the interpreter runs (defines.sml): + on maps and componentwise on the tuples of 4.3 and 5.1,
     the application of a finite map and the paths of 4.3's long identifiers, a type name as the type function of
     4.4's eta-conversion.  `schemas`: what the engine needs beyond an operation: instantiation (the generator sigma >
     tau), the skeletons of the recursive premises, the closure under the readings E.default and 4.11.flexible, the
     fixpoint of 4.9, and the conditions of rules 64, 69 and 70. *)
  val marked : (string * (term list -> term)) list =
    [ ("type", fn [sc] => sconType sc | _ => raise Undefined "type"),
      ("val", fn [sc] => sconVal sc | _ => raise Undefined "val"),
      ("Dom", fn [m] => domOf m | _ => raise Undefined "Dom"),
      ("Ran", fn [m] => ranOf m | _ => raise Undefined "Ran"),
      ("tyvars", fn [x] => (case deref x of
                              Con ("tys", xs) => setOf (List.map deref xs)
                              (* reading 4.11.program: an open row is not a type variable of the basis (rules 87 and 89):
                                 the end of the program closes it *)
                            | _ => setOf (List.filter (fn v => not (!SpecUnify.rowsSharedRef) orelse (case v of Var r => not (SpecUnify.isRowVar r) | _ => true)) (tyvarsOf x)))
                 | _ => raise Undefined "tyvars"),
      ("tynames", fn [x] => setOf (tynamesOf x) | _ => raise Undefined "tynames"),
      ("arity", fn [t] => ofInt (arityOf (need (t, "arity"))) | _ => raise Undefined "arity"),
      ("subst", fn [t, news, olds] =>      (* tau{tau^(k)/alpha^(k)}: the substitution of 4.4 *)
          (case (deref news, deref olds) of
             (Con ("tys", ns), Con ("tys", os)) => if List.length ns = List.length os then subst (ListPair.zip (os, ns), t) else raise Undefined "arity"
           | (Var _, _) => raise Unknown "subst" | (_, Var _) => raise Unknown "subst"
           | (n, o') => subst ([(o', n)], t))
        | _ => raise Undefined "subst"),
      ("Abs", fn [te, e] => absEnv (need (te, "Abs"), need (e, "Abs")) | _ => raise Undefined "Abs"),
      ("APPLY", fn [b, v] => apply (b, v) | _ => raise Undefined "APPLY"),
      ("Match", fn _ => enMatch),
      ("Bind", fn _ => enBind),
      ("exn", fn _ => basic tExn),
      ("realise", fn [phi, a] => realise (need (phi, "phi"), need (a, "realise")) | _ => raise Undefined "realise"),   (* phi(A) (5.2): the spec's one Modules builtin *)
      ("of", fn [Str comp, x] =>
          (case (comp, need (x, "of")) of
             ("T", Con ("Context", [tn, _, _])) => tn
           | ("U", Con ("Context", [_, u, _])) => u
           | ("E", Con ("Context", [_, _, e])) => e
           | ("VE", Con ("Context", [_, _, e])) => #3 (envParts e)     (* 4.3: TE of C is TE of (E of C), and so on *)
           | ("TE", Con ("Context", [_, _, e])) => #2 (envParts e)
           | ("SE", Con ("Context", [_, _, e])) => #1 (envParts e)
           | ("T", Con ("Basis", [tn, _, _, _])) => tn
           | ("F", Con ("Basis", [_, f, _, _])) => f
           | ("G", Con ("Basis", [_, _, g, _])) => g
           | ("E", Con ("Basis", [_, _, _, e])) => e
           | ("G", Con ("IntBasis", [g, _])) => g
           | ("I", Con ("IntBasis", [_, i])) => i
           | ("mem", Con ("State", [mem, _])) => mem
           | ("ens", Con ("State", [_, ens])) => ens
           | ("is", Con ("tuple", [_, is])) => is
           | ("VE", Con ("Env", [_, _, ve])) => ve
           | ("TE", Con ("Env", [_, te, _])) => te
           | ("SE", Con ("Env", [se, _, _])) => se
           | (c, t) => raise Undefined (c ^ " of " ^ toString t))
        | _ => raise Undefined "of")
    ]
  val notation : (string * (term list -> term)) list =
    [ ("map", fn args => let fun go (k :: v :: rest) = (deref k, v) :: go rest | go _ = [] in Map (List.foldl (fn ((k, v), m) => mapInsert (m, k, v)) ME (go args)) end),
      ("set", fn xs => setOf (List.map deref xs)),
      ("inter", fn [a, b] => setInter (need (a, "inter"), need (b, "inter")) | _ => raise Undefined "inter"),
      ("union", fn [a, b] => setUnion (need (a, "union"), need (b, "union")) | _ => raise Undefined "union"),
      ("\\", fn [a, b] => setDiff (need (a, "diff"), need (b, "diff")) | _ => raise Undefined "\\"),
      ("not", fn [b] => vBool (not (equal (b, vBool true))) | _ => raise Undefined "not"),
      ("+", fn [a, b] => plus (a, b) | _ => raise Undefined "+"),
      ("lookup", fn [Str cls, x, y] =>
          (case (need (x, "lookup env"), cls) of
             (Map m, _) =>      (* f(a): the application of a finite map, undefined in the oracle's words for the key's class;
                                   a signature looked up is renamed apart (reading 54.names) *)
               (case mapFind (m, need (y, "key")) of
                  SOME v => if cls = "SigId" then renameSig v else v
                | NONE => raise Undefined (case cls of
                                             "VId" => "unbound identifier " ^ idText y | "LongVId" => "unbound identifier " ^ idText y
                                           | "TyCon" => "unbound type constructor " ^ idText y | "LongTyCon" => "unbound type constructor " ^ idText y
                                           | "StrId" => "unbound structure " ^ idText y | "LongStrId" => "unbound structure " ^ idText y
                                           | "FunId" => "unbound functor " ^ idText y | "SigId" => "unbound signature " ^ idText y
                                           | "Addr" => "address" | _ => "field"))
           | (Con ("State", [mem, _]), _) => (case mapFind (mapTreeOf mem, need (y, "addr")) of SOME v => v | NONE => raise Undefined "address")
           | (Con ("IntBasis", [_, i]), "LongTyCon") => lookupTI (i, y)
           | (Con ("IntBasis", [_, i]), "TyCon") => lookupTI (i, y)
           | (e, "LongTyCon") => lookupTE (envOfAny e, y)
           | (e, "TyCon") => lookupTE (envOfAny e, y)
           | (e, "LongStrId") => lookupSE (envOfAny e, y)
           | (e, "StrId") => lookupSE (envOfAny e, y)
           | (e, _) => lookupVE (envOfAny e, y))
        | _ => raise Undefined "lookup"),
      ("tyapp", fn [tys, theta] => (case deref theta of Atom _ => tyapp (tys, theta) | Var _ => raise Unknown "theta" | _ => raise Undefined "tyapp") | _ => raise Undefined "tyapp")
    ]
  val schemas : (string * (term list -> term)) list =
    [ ("instantiate", fn [sigma] => instantiate (need (sigma, "sigma")) | _ => raise Undefined "instantiate"),
      ("skeleton", fn [ph] => skeleton ph | _ => raise Undefined "skeleton"),
      ("Clos_", fn [c, vb, ve] => closValbind (c, vb, ve) | _ => raise Undefined "Clos_"),
      ("Clos", fn [ve] => closAll ve | _ => raise Undefined "Clos"),
      ("maximises", fn [te] => vBool (maximises te) | _ => raise Undefined "maximises"),
      ("wellformed", fn [e] => vBool (wellformed (need (e, "well-formed"))) | _ => raise Undefined "wellformed"),   (* rule 64 *)
      ("admits", fn [t] => vBool (case deref t of Atom ("t", i) => #3 (tyNameInfo i) | _ => admitsEq t) | _ => raise Undefined "admits")   (* t admits equality: rules 69, 70 *)
    ]
  val table = marked @ notation @ schemas

  (* the operations the text defines by clauses: filled by Defines.install (defines.sml); tried before the table *)
  val textTable : (string * (term list -> term option)) list ref = ref []
  (* the type names of the basis sections by name (basis.sml fills it): a `define NAME : TyName builtin` of a layer
     (spec/ext/lazy.rs: susp, written postfix as tau susp) is the type name of its `tyname` entry *)
  val tynamesByName : (string * term) list ref = ref []

  (* the implementation of an operation, resolved once when a rule is compiled (engine.sml, remedy (b)): the text's
     clauses first, the builtin of the name as the base case, then a type name of the basis *)
  fun resolve (name : string) : term list -> term =
    let val base = List.find (fn (n, _) => n = name) table
        val text = List.find (fn (n, _) => n = name) (!textTable)
    in case (text, base) of
         (NONE, SOME (_, f)) => f
       | (NONE, NONE) => (fn _ => case List.find (fn (n, _) => n = name) (!tynamesByName) of SOME (_, t) => t | NONE => raise Undefined ("no builtin " ^ name))
       | (SOME (_, g), SOME (_, f)) => (fn args => case g args of SOME v => v | NONE => f args)
       | (SOME (_, g), NONE) => (fn args => case g args of SOME v => v | NONE => raise Undefined ("no clause of " ^ name ^ " applies to " ^ String.concatWith ", " (List.map toString args)))
    end
  fun call (name : string, args : term list) : term = resolve name args

  val count = List.length table
  val markedCount = List.length marked
  val notationCount = List.length notation
  val schemaCount = List.length schemas
end
