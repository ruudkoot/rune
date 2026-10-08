(* builtins.sml -- the operations of the book that the spec marks `builtin`
   (and the `where`-defined ones the prototype does not interpret).
   Every entry of `table` is one built-in: the "built-in count" of the report. *)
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
  val tOption = newTyName ("option", 1, true)
  val tOrder = newTyName ("order", 0, true)
  fun conTy (tys, t) = Con ("con", [Con ("tys", tys), t])
  fun basic t = conTy ([], t)
  val enMatch = Atom ("en", fresh ())
  val enBind = Atom ("en", fresh ())
  val basicExNames : (string * term) list ref = ref [("Match", enMatch), ("Bind", enBind)]
  fun exName name = case List.find (fn (n, _) => n = name) (!basicExNames) of SOME (_, e) => e | NONE => raise Undefined ("exname " ^ name)
  fun newExName name = let val e = Atom ("en", fresh ()) in basicExNames := (name, e) :: !basicExNames; e end

  (* ---- values ---- *)
  fun vString s = Con ("string", [Str s])
  fun vChar c = Con ("char", [Int c])
  fun vWord w = Con ("word", [Int w])
  fun vReal r = Con ("real", [Str r])
  fun vBool b = Str (if b then "true" else "false")
  val vUnit = Map []
  fun vTuple vs = Map (List.foldl (fn ((i, v), m) => mapInsert (m, Int i, v)) [] (ListPair.zip (List.tabulate (List.length vs, fn i => i + 1), vs)))
  fun vList [] = Str "nil"
    | vList (v :: vs) = Con ("tuple", [Str "::", vTuple [v, vList vs]])
  fun listOf v = case deref v of Str "nil" => [] | Con ("tuple", [Str "::", p]) => (case deref p of Map [(_, a), (_, b)] => deref a :: listOf b | _ => raise Undefined "list") | _ => raise Undefined "list"
  fun pairOf v = case deref v of Map [(_, a), (_, b)] => (deref a, deref b) | _ => raise Undefined "pair"

  (* ---- environments ---- *)
  val emptyEnv = Con ("Env", [Map [], Map [], Map []])
  fun envOf (se, te, ve) = Con ("Env", [se, te, ve])
  fun envParts t = case need (t, "Env") of Con ("Env", [se, te, ve]) => (se, te, ve) | t' => raise Undefined ("not an Env: " ^ toString t')
  fun ctxParts t = case need (t, "Context") of Con ("Context", [tn, u, e]) => (tn, u, e) | _ => raise Undefined "not a Context"
  fun basisParts t = case need (t, "Basis") of Con ("Basis", [tn, f, g, e]) => (tn, f, g, e) | _ => raise Undefined "not a Basis"
  fun stateParts t = case need (t, "State") of Con ("State", [mem, ens]) => (mem, ens) | _ => raise Undefined "not a State"
  fun mapOfT t = case need (t, "map") of Map m => m | Con ("FAIL", []) => raise Undefined "FAIL" | t' => raise Undefined ("not a map: " ^ toString t')
  fun envOfAny t = (* Context, Basis or Env *)
    case need (t, "env") of
      Con ("Context", [_, _, e]) => e
    | Con ("Basis", [_, _, _, e]) => e
    | Con ("Env", _) => t
    | t' => raise Undefined ("not an environment: " ^ toString t')

  (* long identifiers: Str vid or Con("long", [Str strid, ..., Str id]) *)
  fun longParts id = case deref id of Con ("long", xs) => (List.map deref (List.take (xs, List.length xs - 1)), deref (List.last xs)) | x => ([], x)
  (* the wording of an undefined lookup is the oracle's vocabulary (tools/spec-proto/README.md): unbound identifier,
     unbound type constructor, unbound structure *)
  fun idText id = Pretty.id id
  fun lookupStr (e, strids) = List.foldl (fn (sid, e) => let val (se, _, _) = envParts e in case mapFind (mapOfT se, sid) of SOME e' => e' | NONE => raise Undefined ("unbound structure " ^ idText sid) end) (envOfAny e) strids
  fun lookupVE (e, id) = let val (strids, vid) = longParts id val (_, _, ve) = envParts (lookupStr (e, strids))
                         in case mapFind (mapOfT ve, vid) of SOME x => x | NONE => raise Undefined ("unbound identifier " ^ idText id) end
  fun lookupTE (e, id) = let val (strids, tc) = longParts id val (_, te, _) = envParts (lookupStr (e, strids))
                         in case mapFind (mapOfT te, tc) of SOME x => x | NONE => raise Undefined ("unbound type constructor " ^ idText id) end
  fun lookupSE (e, id) = let val (strids, sid) = longParts id val (se, _, _) = envParts (lookupStr (e, strids))
                         in case mapFind (mapOfT se, sid) of SOME x => x | NONE => raise Undefined ("unbound structure " ^ idText id) end

  (* ---- type variables and type names ---- *)
  fun tyvarsOf (t : term) : term list =     (* explicit tyvars and free unification variables, each once *)
    let fun go (t, acc) =
          case deref t of
            Var _ => if List.exists (fn x => equal (x, t)) acc then acc else deref t :: acc
          | Con ("tyvar", _) => if List.exists (fn x => equal (x, t)) acc then acc else deref t :: acc
          | Con ("forall", [Con ("tyvars", bs), body]) => List.filter (fn x => not (List.exists (fn b => equal (b, x)) bs)) (go (body, [])) @ acc
          | Con ("Lambda", [Con ("tys", bs), body]) => List.filter (fn x => not (List.exists (fn b => equal (b, x)) bs)) (go (body, [])) @ acc
          | Con (_, xs) => List.foldl go acc xs
          | Map kvs => List.foldl (fn ((_, v), a) => go (v, a)) acc kvs
          | _ => acc
    in go (t, []) end
  fun tynamesOf (t : term) : term list =
    let fun go (t, acc) =
          case deref t of
            Atom ("t", _) => if List.exists (fn x => equal (x, t)) acc then acc else deref t :: acc
          | Con (_, xs) => List.foldl go acc xs
          | Map kvs => List.foldl (fn ((_, v), a) => go (v, a)) acc kvs
          | _ => acc
    in go (t, []) end

  (* substitute type variables (atoms or Vars) by terms *)
  fun subst (pairs : (term * term) list, t) =
    case deref t of
      Con (f, xs) => (case List.find (fn (a, _) => equal (a, t)) pairs of SOME (_, b) => b | NONE => Con (f, List.map (fn x => subst (pairs, x)) xs))
    | Map kvs => Map (List.map (fn (k, v) => (k, subst (pairs, v))) kvs)
    | t' => (case List.find (fn (a, _) => equal (a, t')) pairs of SOME (_, b) => b | NONE => t')

  val tyvarCounter = ref 0
  fun freshTyVarName prefix = (tyvarCounter := !tyvarCounter + 1; Con ("tyvar", [Str (prefix ^ Int.toString (!tyvarCounter))]))

  (* instantiation sigma > tau: the bound variables become fresh unification variables *)
  fun instantiate (sigma : term) : term =
    case deref sigma of
      Con ("forall", [Con ("tyvars", bs), body]) =>
        let fun freshFor b =
              (case deref b of
                 Con ("tyvar", [Str n]) =>
                   if String.isPrefix "'ov:" n then newOvlVar ("ov", String.fields (fn c => c = #",") (String.extract (n, 4, NONE)))
                   else if String.isPrefix "''ov:" n then
                     let val v = newOvlVar ("ov", List.filter (fn c => c <> "real") (String.fields (fn c => c = #",") (String.extract (n, 5, NONE))))
                     in Unify.forceEq v; v end
                   else if String.isPrefix "'row" n then newVar ("rho", ["RowType"])
                   else if String.isPrefix "''" n then newEqVar ("tau", ["Type"])     (* an equality type variable (4.4) *)
                   else newVar ("tau", ["Type"])
               | _ => newVar ("tau", ["Type"]))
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
              if List.exists (fn s => s = "RowType") sorts then NONE      (* an open row stays open: restriction 4.11.flexible reports it *)
              else let val a = freshTyVarName (if eq then "''a" else "'a")
                   in if Unify.bindVar (r, a) then SOME a else NONE end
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
      Map (List.map (fn (vid, entry) =>
        case deref entry of
          Con ("tuple", [tau, is]) =>
            let val nonexp = (case List.find (fn (v, _) => equal (v, vid)) binders of SOME (_, e) => nonexpansive (c, e) | NONE => true)
            in (vid, Con ("tuple", [if nonexp then generalise (tau, cvars) else tau, is])) end
        | _ => (vid, entry)) (mapOfT ve))
    end

  fun closAll ve = Map (List.map (fn (vid, entry) => case deref entry of Con ("tuple", [tau, is]) => (vid, Con ("tuple", [generalise (tau, []), is])) | _ => (vid, entry)) (mapOfT ve))

  (* ---- modification + and (+) ---- *)
  fun isRow t = case deref t of Con ("row", _) => true | _ => false
  fun rowPlus (a, b) =
    let val (m1, t1) = Unify.rowOf a val (m2, t2) = Unify.rowOf b
    in Con ("row", [Map (mapPlus (m1, m2)), (case deref t2 of Con ("closed", []) => t1 | t => t)]) end
  fun classifyMap m = (* which component of an Env a bare map belongs to *)
    case m of
      [] => "VE"
    | (_, v) :: _ => (case deref v of
                        Con ("Env", _) => "SE"
                      | Con ("FunSig", _) => "F"
                      | Con ("tuple", [Con (":", _), _, _]) => "F"      (* a dynamic functor closure (strid : I, strexp, B) *)
                      | Con ("tuple", [_, is]) => (case deref is of Con ("v", []) => "VE" | Con ("c", []) => "VE" | Con ("e", []) => "VE" | _ => "TE")
                      | Map _ => "TE"
                      | _ => "VE")
  fun envPlusMap (e, m) =
    let val (se, te, ve) = envParts e
    in case classifyMap m of
         "SE" => envOf (Map (mapPlus (mapOfT se, m)), te, ve)
       | "TE" => envOf (se, Map (mapPlus (mapOfT te, m)), ve)
       | _ => envOf (se, te, Map (mapPlus (mapOfT ve, m)))
    end
  fun envPlus (e1, e2) =
    let val (se1, te1, ve1) = envParts e1 val (se2, te2, ve2) = envParts e2
    in envOf (Map (mapPlus (mapOfT se1, mapOfT se2)), Map (mapPlus (mapOfT te1, mapOfT te2)), Map (mapPlus (mapOfT ve1, mapOfT ve2))) end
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
    | (Con ("Context", [tn, u, e]), Con ("Env", _)) => Con ("Context", [tn, u, envPlus (e, b)])
    | (Con ("Context", [tn, u, e]), Map m) => Con ("Context", [tn, u, envPlusMap (e, m)])
    | (Con ("Context", [tn, u, e]), Con ("set", _)) => if isTyVarSet b then Con ("Context", [tn, setUnion (u, b), e]) else Con ("Context", [setUnion (tn, b), u, e])
    | (Con ("Context", [tn, u, e]), Con ("tuple", [tn', e'])) => Con ("Context", [setUnion (tn, tn'), u, envPlus (e, e')])
    | (Con ("Basis", [tn, f, g, e]), Con ("Env", _)) => Con ("Basis", [tn, f, g, envPlus (e, b)])
    | (Con ("Basis", [tn, f, g, e]), Map m) => (case classifyMap m of
                                                  "F" => Con ("Basis", [tn, Map (mapPlus (mapOfT f, m)), g, e])
                                                | _ => Con ("Basis", [tn, f, g, envPlusMap (e, m)]))
    | (Con ("Basis", [tn, f, g, e]), Con ("set", _)) => Con ("Basis", [setUnion (tn, b), f, g, e])
    | (Con ("Basis", [tn, f, g, e]), Con ("tuple", [tn', e'])) => Con ("Basis", [setUnion (tn, tn'), f, g, envPlus (e, e')])
    | (Con ("State", [mem, ens]), Map m) => Con ("State", [Map (mapPlus (mapOfT mem, m)), ens])
    | (Con ("State", [mem, ens]), Con ("set", _)) => Con ("State", [mem, setUnion (ens, b)])
    | (x, y) => raise Undefined ("+ undefined on " ^ toString x ^ " and " ^ toString y)

  fun oplus (a, b) =   (* C (+) E = C + (tynames E, E); C (+) (VE, TE) = C (+) ((VE, TE) in Env) *)
    let val tn = setOf (tynamesOf b)
        val b' = (case deref b of
                    Map m => (case classifyMap m of "TE" => envOf (Map [], b, Map []) | "SE" => envOf (b, Map [], Map []) | "F" => b | _ => envOf (Map [], Map [], b))
                  | Con ("tuple", [x, y]) => (case (deref x, deref y) of (Map mx, Map my) => (case (classifyMap mx, classifyMap my) of ("VE", _) => envOf (Map [], y, x) | (_, "VE") => envOf (Map [], x, y) | _ => b) | _ => b)
                  | _ => b)
    in plus (plus (a, tn), b') end

  (* ---- Rec (6.6) ---- *)
  fun recVE ve =
    let val m = mapOfT ve
    in Map (List.map (fn (vid, entry) =>
         case deref entry of
           Con ("tuple", [clos, is]) =>
             (case deref clos of
                Con ("tuple", [match, e, _]) => if deref is = Con ("v", []) then (vid, Con ("tuple", [Con ("tuple", [match, e, Map m]), is])) else (vid, entry)
              | _ => (vid, entry))
         | _ => (vid, entry)) m) end

  (* ---- Inter (7.2): the interface of an environment, the interface basis of a basis ---- *)
  fun interVE ve = Map (List.map (fn (vid, x) => (vid, case deref x of Con ("tuple", [_, is]) => is | _ => x)) (mapOfT ve))
  fun interEnv e = let val (se, te, ve) = envParts e
                   in Con ("Int", [Map (List.map (fn (sid, e') => (sid, interEnv e')) (mapOfT se)), Map (List.map (fn (tc, ve') => (tc, interVE ve')) (mapOfT te)), interVE ve]) end

  (* ---- special constants ---- *)
  fun sconType sc = case deref sc of
      Con ("scon", [Str k, _]) => (case k of "int" => basic tInt | "word" => basic tWord | "real" => basic tReal | "string" => basic tString | "char" => basic tChar | _ => raise Undefined "scon")
    | _ => raise Undefined "scon"
  fun sconVal sc = case deref sc of
      Con ("scon", [Str k, v]) => (case (k, deref v) of ("int", Int n) => Int n | ("word", Int n) => vWord n | ("real", Str r) => vReal r | ("string", Str s) => vString s | ("char", Int c) => vChar c | _ => raise Undefined "scon")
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
    | Con ("rec", [row]) => List.all (fn (_, v) => admitsEq v) (#1 (Unify.rowOf row))
    | Con ("con", [tys, tn]) => (equal (tn, tRef)) orelse ((#3 (tyNameInfo (case deref tn of Atom (_, i) => i | _ => 0))) andalso List.all admitsEq (case deref tys of Con ("tys", xs) => xs | _ => []))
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
      val te' = Map (List.map (fn (tc, ts) => (tc, case deref ts of Con ("tuple", [t, _]) => Con ("tuple", [ren t, Map []]) | x => ren x)) (mapOfT te))
      val (se, teE, ve) = envParts e
    in envOf (ren se, Map (mapPlus (mapOfT (ren teE), mapOfT te')), ren ve) end

  (* ---- skeletons for the recursive premises (rules 17 and 26) ---- *)
  fun skeleton (phrase : term) : term =
    case deref phrase of
      Con ("datbind/tyvarseq tycon = conbind <and datbind>", [tvs, tycon, _, opt]) =>
        let val k = (case deref tvs of Con ("tys", xs) => List.length xs | _ => 0)
            (* the name starts with the maximal attribute: `TE maximises equality` (4.9) is the greatest fixpoint and only lowers
               it, and rule 19's `with dec` sees the same TE (the premise is `after`, the body is elaborated before it) *)
            val t = newTyName (toString tycon, k, true)
            val rest = (case deref opt of Con ("<>", [db]) => mapOfT (skeleton db) | _ => [])
        in Map (mapInsert (rest, deref tycon, Con ("tuple", [t, Map []]))) end
    | Con ("valbind/pat = exp <and valbind>", [p, _, opt]) =>
        let val rest = (case deref opt of Con ("<>", [vb]) => mapOfT (skeleton vb) | _ => [])
        in Map (List.foldl (fn (v, m) => mapInsert (m, v, Con ("tuple", [newVar ("tau", ["Type"]), Con ("v", [])]))) rest (patVars (NONE, p))) end
    | Con ("valbind/rec valbind", [vb]) => skeleton vb
    | t => raise Undefined ("skeleton of " ^ toString t)

  (* ---- APPLY (6.4): the basic values; filled by Basis ---- *)
  val applyTable : (string * (term -> term)) list ref = ref []
  fun apply (b, v) =
    case deref b of
      Con ("BasVal", [Str name]) => (case List.find (fn (n, _) => n = name) (!applyTable) of SOME (_, f) => f (deref v) | NONE => raise Undefined ("APPLY " ^ name))
    | _ => raise Undefined "APPLY"

  (* ---- the dispatch table: name -> implementation. Count = the built-in count. ---- *)
  fun domOf t = case need (t, "Dom") of
      Map m => setOf (List.map #1 m)
    | Con ("Context", [_, _, e]) => let val (_, _, ve) = envParts e in setOf (List.map #1 (mapOfT ve)) end
    | Con ("Env", [_, _, ve]) => setOf (List.map #1 (mapOfT ve))
    | Con ("row", [m, _]) => setOf (List.map #1 (mapOfT m))
    | t' => raise Undefined ("Dom of " ^ toString t')
  fun ranOf t = setOf (List.map #2 (mapOfT t))

  val table : (string * (term list -> term)) list =
    [ ("type", fn [sc] => sconType sc | _ => raise Undefined "type"),
      ("val", fn [sc] => sconVal sc | _ => raise Undefined "val"),
      ("lookup", fn [Str cls, x, y] =>
          (case (need (x, "lookup env"), cls) of
             (Con ("State", [mem, _]), _) => (case mapFind (mapOfT mem, need (y, "addr")) of SOME v => v | NONE => raise Undefined "address")
           | (Map m, _) => (case mapFind (m, need (y, "key")) of SOME v => v | NONE => raise Undefined "field")
           | (Con ("Basis", [_, f, _, _]), "FunId") => (case mapFind (mapOfT f, deref y) of SOME v => v | NONE => raise Undefined ("functor " ^ toString y))
           | (e, "LongTyCon") => lookupTE (envOfAny e, y)
           | (e, "TyCon") => lookupTE (envOfAny e, y)
           | (e, "LongStrId") => lookupSE (envOfAny e, y)
           | (e, "StrId") => lookupSE (envOfAny e, y)
           | (e, _) => lookupVE (envOfAny e, y))
        | _ => raise Undefined "lookup"),
      ("of", fn [Str comp, x] =>
          (case (comp, need (x, "of")) of
             ("T", Con ("Context", [tn, _, _])) => tn
           | ("U", Con ("Context", [_, u, _])) => u
           | ("E", Con ("Context", [_, _, e])) => e
           | ("T", Con ("Basis", [tn, _, _, _])) => tn
           | ("C", Con ("Basis", [tn, _, _, e])) => Con ("Context", [tn, emptySet, e])     (* C of B: 5.1 *)
           | ("F", Con ("Basis", [_, f, _, _])) => f
           | ("E", Con ("Basis", [_, _, _, e])) => e
           | ("mem", Con ("State", [mem, _])) => mem
           | ("ens", Con ("State", [_, ens])) => ens
           | ("is", Con ("tuple", [_, is])) => is
           | ("VE", Con ("Env", [_, _, ve])) => ve
           | ("TE", Con ("Env", [_, te, _])) => te
           | ("SE", Con ("Env", [se, _, _])) => se
           | (c, t) => raise Undefined (c ^ " of " ^ toString t))
        | _ => raise Undefined "of"),
      ("tyvars", fn [x] => (case deref x of Con ("tys", xs) => setOf (List.map deref xs) | _ => setOf (tyvarsOf x)) | _ => raise Undefined "tyvars"),
      ("tynames", fn [x] => setOf (tynamesOf x) | _ => raise Undefined "tynames"),
      ("arity", fn [t] => Int (arityOf (need (t, "arity"))) | _ => raise Undefined "arity"),
      ("Clos_", fn [c, vb, ve] => closValbind (c, vb, ve) | _ => raise Undefined "Clos_"),
      ("Clos", fn [ve] => closAll ve | _ => raise Undefined "Clos"),
      ("+", fn [a, b] => plus (a, b) | _ => raise Undefined "+"),
      ("(+)", fn [a, b] => oplus (a, b) | _ => raise Undefined "(+)"),
      ("map", fn args => let fun go (k :: v :: rest) = (deref k, v) :: go rest | go _ = [] in Map (List.foldl (fn ((k, v), m) => mapInsert (m, k, v)) [] (go args)) end),
      ("set", fn xs => setOf (List.map deref xs)),
      ("Dom", fn [m] => domOf m | _ => raise Undefined "Dom"),
      ("Ran", fn [m] => ranOf m | _ => raise Undefined "Ran"),
      ("inter", fn [a, b] => setInter (need (a, "inter"), need (b, "inter")) | _ => raise Undefined "inter"),
      ("union", fn [a, b] => setUnion (need (a, "union"), need (b, "union")) | _ => raise Undefined "union"),
      ("\\", fn [a, b] => setDiff (need (a, "diff"), need (b, "diff")) | _ => raise Undefined "\\"),
      ("Rec", fn [ve] => recVE ve | _ => raise Undefined "Rec"),
      ("APPLY", fn [b, v] => apply (b, v) | _ => raise Undefined "APPLY"),
      ("tyapp", fn [tys, theta] => tyapp (tys, theta) | _ => raise Undefined "tyapp"),
      ("Match", fn _ => enMatch),
      ("Bind", fn _ => enBind),
      ("exn", fn _ => basic tExn),
      ("maximises", fn [te] => vBool (maximises te) | _ => raise Undefined "maximises"),
      ("skeleton", fn [ph] => skeleton ph | _ => raise Undefined "skeleton"),
      ("cutdown", fn [e, _] => e | _ => raise Undefined "cutdown"),     (* E |> I : PROTO takes the identity (7.2's cut-down is not implemented) *)
      ("Inter", fn [b] => (case need (b, "Inter") of Con ("Basis", [_, _, g, e]) => Con ("IntBasis", [g, interEnv e]) | e => Con ("IntBasis", [Map [], interEnv e])) | _ => raise Undefined "Inter"),   (* 7.2: rules 152, 153, 182, 185 *)
      ("admits", fn [t] => vBool (case deref t of Atom ("t", i) => #3 (tyNameInfo i) | _ => admitsEq t) | _ => raise Undefined "admits"),   (* t admits equality: rules 69, 70 *)
      ("not", fn [b] => vBool (not (equal (b, vBool true))) | _ => raise Undefined "not"),
      ("instantiate", fn [sigma] => instantiate (need (sigma, "sigma")) | _ => raise Undefined "instantiate"),
      ("Abs", fn [te, e] => absEnv (need (te, "Abs"), need (e, "Abs")) | _ => raise Undefined "Abs")
    ]

  fun call (name : string, args : term list) : term =
    case List.find (fn (n, _) => n = name) table of
      SOME (_, f) => f args
    | NONE => raise Undefined ("no builtin " ^ name)

  val count = List.length table
end
