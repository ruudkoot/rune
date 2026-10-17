(* unify.sml -- first-order unification with occurs check, a trail, sorted
   variables (the metavariable classes of the spec), overloading classes and
   row unification for record types (the flexible-record reading). *)
structure SpecUnify =
struct
  open Term

  (* ---- the trail ---- *)
  val trail : (mvar ref * mvar) list ref = ref []
  val trailLen = ref 0
  type mark = int
  fun mark () : mark = !trailLen
  val trailMax = ref 0          (* the longest the trail has been (the --count line) *)
  fun setVar (r : mvar ref, m : mvar) = (trail := (r, !r) :: !trail; trailLen := !trailLen + 1; if !trailLen > !trailMax then trailMax := !trailLen else (); r := m)
  fun undo (m : mark) =
    while !trailLen > m do
      (case !trail of
         (r, old) :: rest => (r := old; trail := rest; trailLen := !trailLen - 1)
       | [] => trailLen := m)
  fun commit () = (trail := []; trailLen := 0)
  (* drop the entries above a mark without undoing them: after the first (and only) derivation of a
     dynamic judgement, no choice point inside it is live (engine.sml, solveFirst) *)
  fun truncate (m : mark) =
    if !trailLen > m then (trail := List.drop (!trail, !trailLen - m); trailLen := m) else ()

  val unifications = ref 0

  (* why the last unification failed, when it is more than a shape mismatch (the oracle's wording) *)
  val reason : string option ref = ref NONE

  (* ---- sorts: which terms a metavariable of a given class may stand for ---- *)
  fun isPhrase (c : string) = Char.contains c #"/"
  val phraseClasses : string list ref = ref []     (* set by the spec loader *)
  (* the checker of one sort name, built once per sort set (sortId): the string dispatch below runs at load, not at every
     binding (the gate's remedy (b)); a phrase class accepts the constructors of its productions; an unknown name every
     term.  rebuildCheckers runs once the loader has set phraseClasses. *)
  fun isStatus t = (case t of Con ("v", []) => true | Con ("c", []) => true | Con ("e", []) => true | _ => false)
  fun firstValue (m, p) = (case mapFirst m of NONE => true | SOME (_, v) => p (deref v))
  (* a thunk of the lazy layer (spec/ext/lazy.rs, `Thunk th ::= (atexp, E)`): the pair of a phrase and an environment,
     which no value is, so that Mem's codomain Val | Thunk is told apart by the sorts of v and th (rules L4 and L5) *)
  fun isThunk t = (case t of Con ("tuple", [a, e]) => (case (deref a, deref e) of (Con (c, _), Con ("Env", _)) => String.isPrefix "atexp/" c | _ => false) | _ => false)
  fun checkerOf (sort : string) : term -> bool =
    case sort of
         "Val" => (fn t' => not (isPack t') andalso not (isFail t') andalso not (isThunk t'))
       | "Thunk" => isThunk
       | "Pack" => (fn t' => isPack t')
       | "FAIL" => (fn t' => isFail t')
       | "ExVal" => (fn t' => (case t' of Atom ("en", _) => true | Con ("tuple", [e, _]) => (case deref e of Atom ("en", _) => true | _ => false) | _ => false))
       | "ExName" => (fn t' => (case t' of Atom ("en", _) => true | _ => false))
       | "Addr" => (fn t' => (case t' of Atom ("a", _) => true | _ => false))
       | "BasVal" => (fn t' => (case t' of Con ("BasVal", _) => true | _ => false))
       | "VId" => (fn t' => (case t' of Str _ => true | _ => false))
       | "LongVId" => (fn t' => (case t' of Str _ => true | Con ("long", _) => true | _ => false))
       | "Lab" => (fn t' => (case t' of Str _ => true | Int _ => true | _ => false))
       | "TyCon" => (fn t' => (case t' of Str _ => true | _ => false))
       | "StrId" => (fn t' => (case t' of Str _ => true | _ => false))
       | "FunId" => (fn t' => (case t' of Str _ => true | _ => false))
       | "Record" => (fn t' => (case t' of Map _ => true | _ => false))
       | "FinMap" => (fn t' => (case t' of Map _ => true | _ => false))
       | "Int" => (fn t' => (case t' of Con ("Int", _) => true | _ => false))               (* the Modules objects of Figure 14 *)
       | "IntBasis" => (fn t' => (case t' of Con ("IntBasis", _) => true | _ => false))
       | "StrInt" => (fn t' => (case t' of Map m => firstValue (m, fn v => case v of Con ("Int", _) => true | _ => false) | _ => false))
       | "TyInt" => (fn t' => (case t' of Map m => firstValue (m, fn v => case v of Map _ => true | _ => false) | _ => false))
       | "ValInt" => (fn t' => (case t' of Map m => firstValue (m, fn v => isStatus v) | _ => false))
       | "Realisation" => (fn t' => (case t' of Map _ => true | _ => false))
       | "FunctorClosure" => (fn t' => (case t' of Con ("tuple", [Con (":", _), _, _]) => true | _ => false))
       (* the environments are finite maps told apart by their entries, as the book's reader tells them (Figures 10 and 13;
          the define bodies of 7.2 take two maps apart by their classes): a ValEnv's entry is (sigma, is) or (v, is), a
          TyEnv's (theta, VE) or VE, a StrEnv's an Env; the empty map is any of them *)
       | "ValEnv" => (fn t' => (case t' of Map m => firstValue (m, fn v => case v of Con ("tuple", [_, is]) => isStatus (deref is) | _ => false) | _ => false))
       | "DValEnv" => (fn t' => (case t' of Map m => firstValue (m, fn v => case v of Con ("tuple", [_, is]) => isStatus (deref is) | _ => false) | _ => false))
       | "TyEnv" => (fn t' => (case t' of Map m => firstValue (m, fn v => case v of Con ("tuple", [_, ve]) => (case deref ve of Map _ => true | _ => false) | Map _ => true | _ => false) | _ => false))
       | "DTyEnv" => (fn t' => (case t' of Map m => firstValue (m, fn v => case v of Map _ => true | _ => false) | _ => false))
       | "StrEnv" => (fn t' => (case t' of Map m => firstValue (m, fn v => case v of Con ("Env", _) => true | _ => false) | _ => false))
       | "DStrEnv" => (fn t' => (case t' of Map m => firstValue (m, fn v => case v of Con ("Env", _) => true | _ => false) | _ => false))
       | "FunEnv" => (fn t' => (case t' of Map _ => true | _ => false))
       | "SigEnv" => (fn t' => (case t' of Map _ => true | _ => false))
       | "Mem" => (fn t' => (case t' of Map _ => true | _ => false))
       | "Env" => (fn t' => (case t' of Con ("Env", _) => true | _ => false))
       | "DEnv" => (fn t' => (case t' of Con ("Env", _) => true | _ => false))
       | "Context" => (fn t' => (case t' of Con ("Context", _) => true | _ => false))
       | "Basis" => (fn t' => (case t' of Con ("Basis", _) => true
                                | Con ("tuple", [a, b]) => (case (deref a, deref b) of (Con ("Basis", _), Con ("Basis", _)) => true | _ => false)   (* Chapter 8: B = B_STAT, B_DYN *)
                                | _ => false))
       | "StaticBasis" => (fn t' => (case t' of Con ("Basis", _) => true | _ => false))
       | "DynamicBasis" => (fn t' => (case t' of Con ("Basis", _) => true | _ => false))
       | "DBasis" => (fn t' => (case t' of Con ("Basis", _) => true | _ => false))
       | "State" => (fn t' => (case t' of Con ("State", _) => true | _ => false))
       | "Type" => (fn t' => (case t' of Con ("con", _) => true | Con ("->", _) => true | Con ("rec", _) => true | Con ("tyvar", _) => true | _ => false))
       | "TypeScheme" => (fn t' => (case t' of Con ("con", _) => true | Con ("->", _) => true | Con ("rec", _) => true | Con ("tyvar", _) => true | Con ("forall", _) => true | _ => false))
       | "TyName" => (fn t' => (case t' of Atom ("t", _) => true | _ => false))
       | "TyVar" => (fn t' => (case t' of Con ("tyvar", _) => true | _ => false))
       | "TypeFcn" => (fn t' => (case t' of Atom ("t", _) => true | Con ("Lambda", _) => true | _ => false))
       | "RowType" => (fn t' => (case t' of Con ("row", _) => true | Map _ => true | Con ("closed", []) => true
                                | Con ("tyvar", [Str n]) => String.isPrefix "'row" n | _ => false))
       | "IdStatus" => (fn t' => (case t' of Con ("v", []) => true | Con ("c", []) => true | Con ("e", []) => true | _ => false))
       | "TyNameSet" => (fn t' => (case t' of Con ("set", _) => true | _ => false))
       | "TyVarSet" => (fn t' => (case t' of Con ("set", _) => true | _ => false))
       | "ExNameSet" => (fn t' => (case t' of Con ("set", _) => true | _ => false))
       | "Sig" => (fn t' => (case t' of Con ("Sig", _) => true | _ => false))
       | "FunSig" => (fn t' => (case t' of Con ("FunSig", _) => true | _ => false))
       | "nat" => (fn t' => (case t' of Int _ => true | _ => false))
       | "Typevec" => (fn t' => (case t' of Con ("tys", _) => true | _ => false))
       | "TyVarvec" => (fn t' => (case t' of Con ("tyvars", _) => true | _ => false))
       | "SCon" => (fn t' => (case t' of Con ("scon", _) => true | _ => false))
       | "LongTyCon" => (fn t' => (case t' of Str _ => true | Con ("long", _) => true | _ => false))
       | "LongStrId" => (fn t' => (case t' of Str _ => true | Con ("long", _) => true | _ => false))
       | "SigId" => (fn t' => (case t' of Str _ => true | _ => false))
       | "tyseq" => (fn t' => (case t' of Con ("tys", _) => true | _ => false))
       | "tyvarseq" => (fn t' => (case t' of Con ("tys", _) => true | _ => false))
       | s => if List.exists (fn c => c = s) (!phraseClasses)
              then (fn t' => case t' of Con (c, _) => String.size c > String.size s andalso String.sub (c, String.size s) = #"/" andalso String.isPrefix s c | _ => false)  (* a phrase class: the constructor's prefix *)
              else (fn _ => true)

  fun needsOccurs (sorts : string list) =
    List.null sorts orelse List.exists (fn s => s = "Type" orelse s = "TypeScheme" orelse s = "RowType" orelse s = "TyVar" orelse s = "Typevec" orelse s = "TypeFcn") sorts

  (* the table of sort sets: a variable's `sorts` is an index into it (term.sml) *)
  type sortset = {names : string list, ok : term -> bool, occurs : bool}
  fun mkSortset (names : string list) : sortset =
    {names = names,
     ok = (case names of
             [] => (fn _ => true)
           | _ => let val cs = List.map checkerOf names
                  in fn t => (case deref t of Var _ => true | t' => List.exists (fn c => c t') cs) end),
     occurs = needsOccurs names}
  val sortList : sortset list ref = ref []            (* in reverse order of id *)
  val sortVec : sortset vector ref = ref (Vector.fromList [])
  val sortIds : int StringMap.map ref = ref StringMap.empty
  fun sortId (names : string list) : int =
    let val key = String.concatWith "," names
    in case StringMap.find (!sortIds, key) of
         SOME i => i
       | NONE => let val i = List.length (!sortList)
                 in sortList := mkSortset names :: !sortList; sortVec := Vector.fromList (List.rev (!sortList));
                    sortIds := StringMap.insert (!sortIds, key, i); i end
    end
  fun rebuildCheckers () = (sortList := List.map (fn s => mkSortset (#names s)) (!sortList); sortVec := Vector.fromList (List.rev (!sortList)))
  val sortNone = sortId []
  val sortType = sortId ["Type"]
  val sortRowType = sortId ["RowType"]
  val () = Term.sortOfType := sortType
  fun sortsetOf (i : int) : sortset = Vector.sub (!sortVec, i)
  fun sortNames (i : int) : string list = #names (sortsetOf i)
  val rowsSharedRef = ref false            (* reading 4.11.program in force: the row groups below unifyRow *)
  (* the kind of an overloading class's members when they are all of one kind (int for {int, int64, ...}), NONE when
     they span kinds (Num); set by Builtins once the classes are declared (the wording of a failed binding, bindVar) *)
  val kindOfMembers : (string list -> string option) ref = ref (fn _ => NONE)
  val rowGroups : mvar ref IntMap.map ref = ref IntMap.empty     (* the group variables by id *)
  fun isRowVar (r : mvar ref) = (case !r of Free {sorts, ...} => List.exists (fn s => s = "RowType") (sortNames sorts) | _ => false)
  fun sortsOk (i : int, t : term) : bool = #ok (sortsetOf i) t
  fun needsOccursId (i : int) : bool = #occurs (sortsetOf i)

  (* ---- occurs check ---- *)
  fun occurs (r : mvar ref, t) =
    case deref t of
      Var r' => r = r'
    | Con (_, xs) => List.exists (fn x => occurs (r, x)) xs
    | Map kvs => mapExists (fn (k, v) => occurs (r, k) orelse occurs (r, v)) kvs
    | _ => false

  (* ---- overloading classes: a Var may carry the set of type names it may become, as their keys (term.sml, tyNameKey) ---- *)
  fun classOk (cls : string list, t) =
    case deref t of
      Con ("con", [tys, tn]) => (case deref tys of Con ("tys", []) => List.exists (fn n => n = tyNameKey tn) cls | _ => false)
    | Var _ => true
    | _ => false
  (* the members of a class that admit equality (4.4): what an equality variable may still become *)
  fun eqMembers (cls : string list) = List.filter keyAdmitsEq cls
  fun noEqReason (cls : string list) =
    reason := SOME ("type " ^ (case List.filter (fn k => not (keyAdmitsEq k)) cls of k :: _ => keyName k | [] => "real") ^ " does not admit equality")

  (* ---- equality types (4.4): a variable that must admit equality forces what it is bound to ---- *)
  fun tyNameAdmitsEq tn = case deref tn of Atom ("t", i) => #3 (tyNameInfo i) | _ => false
  fun forceEq (t : term) : bool =
    case deref t of
      Var (r as ref (Free {id, name, sorts, ovl, eq})) =>
        if eq then true
        else
          let val ovl' = (case ovl of SOME cls => SOME (eqMembers cls) | NONE => NONE)
          in case ovl' of
               SOME [] => ((case ovl of SOME cls => noEqReason cls | NONE => ()); false)
             | _ => (setVar (r, Free {id = id, name = name, sorts = sorts, ovl = ovl', eq = true}); true)
          end
    | Var _ => true
    | Con ("tyvar", [Str n]) => String.isPrefix "''" n
    | Con ("con", [tys, tn]) => isIdentityTyName tn orelse (tyNameAdmitsEq tn andalso List.all forceEq (case deref tys of Con ("tys", xs) => xs | _ => []))
    | Con ("rec", [row]) => forceEq row
    | Con ("row", [m, tail]) => List.all (fn (_, v) => forceEq v) (case deref m of Map kvs => mapList kvs | _ => []) andalso forceEq tail
    | Map kvs => mapAll (fn (_, v) => forceEq v) kvs
    | Con ("closed", []) => true
    | Con ("->", _) => false
    | _ => false

  (* the equality obligations of one unification: a variable that must admit equality, bound to a term, obliges the term
     (forceEq); within one unification the obligations are checked once the structure has unified, so that a term that
     both fails to unify and admits no equality is reported as the mismatch (the Modules pass: err.functor_generative_types,
     where A.d and B.d are distinct and admit no equality).  A direct bindVar (outside unify) checks at once. *)
  val eqPending : term list ref = ref []
  val unifyDepth = ref 0

  fun bindVar (r : mvar ref, t : term) : bool =
    case !r of
      Free {id, name, sorts, ovl, eq} =>
        (case deref t of
           Var r' =>
             if r = r' then true
             else
               (case !r' of
                  Free {id = id', name = name', sorts = sorts', ovl = ovl', eq = eq'} =>
                    let
                      (* merge sorts (keep the more specific: the non-empty one), overloading classes and the equality attribute *)
                      val sorts'' = if sorts = sortNone then sorts' else if sorts' = sortNone then sorts else sorts'
                      val eq'' = eq orelse eq'
                      val ovlOk = ref true
                      val ovl'' =
                        (case (ovl, ovl') of
                           (NONE, x) => x
                         | (x, NONE) => x
                         | (SOME a, SOME b) =>
                             let val c = List.filter (fn n => List.exists (fn m => m = n) b) a
                             in if List.null c then (ovlOk := false; NONE) else SOME c end)
                      val ovlBefore = ovl''
                      val ovl'' = (case ovl'' of SOME cls => if eq'' then SOME (eqMembers cls) else SOME cls | NONE => NONE)
                      val _ = (case ovl'' of SOME [] => (ovlOk := false; (case ovlBefore of SOME cls => noEqReason cls | NONE => ())) | _ => ())
                    in
                      !ovlOk andalso
                      (setVar (r', Free {id = id', name = name', sorts = sorts'', ovl = ovl'', eq = eq''});
                       setVar (r, Bound (Var r')); true)
                    end
                | Bound _ => bindVar (r, t))
         | t' =>
             sortsOk (sorts, t') andalso
             (case ovl of NONE => true | SOME cls => classOk (cls, t') orelse
                 (reason := SOME ((case t' of Con ("tyvar", [Str n]) => "explicit type variable " ^ n ^ " is rigid: " | _ => "") ^
                                  (* Rune's wording: a variable whose class is of one kind (an integer constant against real) is a
                                     mismatch of that kind; one that spans kinds (+ at string) an operator undefined at the type *)
                                  (case (!kindOfMembers) cls of
                                     SOME k => "no common type for overloaded operators (" ^ k ^ " vs " ^ toString t' ^ ")"
                                   | NONE => "overloaded operator not defined at type " ^ toString t')); false)) andalso
             (* the occurs check matters for types (fn x => x x); environments and values are
                well-founded by construction and may be huge DAGs, so they are not walked *)
             (not (needsOccursId sorts) orelse not (occurs (r, t')) orelse (reason := SOME ("circular type " ^ toString t'); false)) andalso
             (not eq orelse (if !unifyDepth > 0 then (eqPending := t' :: !eqPending; true)
                             else forceEq t' orelse (reason := SOME ("type " ^ toString t' ^ " does not admit equality"); false))) andalso
             (* the raw term keeps a phrase's position wrapper (term.sml) *)
             (setVar (r, Bound (derefRaw t)); true))
    | Bound b => unify (b, t)

  and unify (a, b) : bool =
    if !unifyDepth > 0 then unify0 (a, b)
    else
      let val _ = (unifyDepth := 1; eqPending := [])
          val ok = unify0 (a, b) handle e => (unifyDepth := 0; raise e)
          val ok = ok andalso List.all (fn t => forceEq t orelse (reason := SOME ("type " ^ toString t ^ " does not admit equality"); false)) (List.rev (!eqPending))
      in unifyDepth := 0; eqPending := []; ok end
  and unify0 (a, b) : bool =
    (unifications := !unifications + 1;
     case (deref a, deref b) of
       (Var r, _) => bindVar (r, b)       (* the raw term: a phrase keeps its position wrapper *)
     | (_, Var r) => bindVar (r, a)
     | (Str x, Str y) => x = y
     | (Int x, Int y) => x = y
     | (Atom (k, i), Atom (k', i')) => k = k' andalso i = i'
     | (Map ME, Con ("set", [])) => true          (* the book's {} is the empty map and the empty set *)
     | (Con ("set", []), Map ME) => true
     | (Con ("rec", [r1]), Con ("rec", [r2])) => unifyRow (r1, r2)
     | (a' as Con ("tuple", [m1, _, _]), b' as Con ("tuple", [m2, _, _])) =>
         if !dynamicPhase andalso isClosure a' andalso isClosure b' then unify (m1, m2)
         else (case (a', b') of (Con (f, xs), Con (g, ys)) => f = g andalso List.length xs = List.length ys andalso unifyList (xs, ys) | _ => false)
     | (Con ("row", _), _) => unifyRow (a, b)
     | (_, Con ("row", _)) => unifyRow (a, b)
     | (Con (f, xs), Con (g, ys)) => f = g andalso List.length xs = List.length ys andalso unifyList (xs, ys)
     | (Map m1, Map m2) =>
         mapCount m1 = mapCount m2 andalso
         List.all (fn ((k1, v1), (k2, v2)) => equal (k1, k2) andalso unify (v1, v2)) (ListPair.zip (mapList m1, mapList m2))
     | _ => false)
  and unifyList ([], []) = true
    | unifyList (x :: xs, y :: ys) = unify (x, y) andalso unifyList (xs, ys)
    | unifyList _ = false

  (* rows: Con("row",[Map fields, tail]) with tail Con("closed",[]) or a Var; a bare Map is a closed row *)
  and rowOf t =       (* flattened: fields, and a tail that is closed or an unbound variable *)
    case deref t of
      Con ("row", [m, tail]) =>
        let val kvs = (case deref m of Map kvs => mapList kvs | _ => [])
            val (kvs2, tl) = rowOf tail
        in (alistPlus (kvs, kvs2), tl) end
    | Map kvs => (mapList kvs, Con ("closed", []))
    | t' => ([], t')     (* closed, or a Var: the rest of the row is unknown *)
  and unifyRow (r1, r2) =
    let
      val shared = !rowsSharedRef
      val okGroups = not shared orelse (closeByGroup r1 andalso closeByGroup r2)
      val (m1, t1) = rowOf r1
      val (m2, t2) = rowOf r2
      fun only (m, m') = List.filter (fn (k, _) => not (isSome (alistFind (m', k)))) m
      val common = List.mapPartial (fn (k, v) => case alistFind (m2, k) of SOME v' => SOME (v, v') | NONE => NONE) m1
      val o1 = only (m1, m2)
      val o2 = only (m2, m1)
      fun closed t = case deref t of Con ("closed", []) => true | _ => false
      fun row (m, tail) = Con ("row", [Map (mapOfList m), tail])
      (* reading 4.11.program: a row variable closed here fixes the label set of its group; the tail of two open rows
         joins their groups *)
      fun labels () = List.map #1 (mapList (mapOfList (alistPlus (m1, m2))))
      fun fixed (g : mvar ref option) = (case g of SOME g => setGroupLabels (g, labels ()) | NONE => true)
      fun named (g : mvar ref) = newVar ("rho#" ^ Int.toString (idOf (rootGroup g)), sortRowType)
      fun joined (v1 : mvar ref, v2 : mvar ref) : term option =
        if not shared then SOME (newVar ("rho", sortRowType))
        else (case (groupOfVar v1, groupOfVar v2) of
                (SOME g1, SOME g2) => if unionGroups (g1, g2) then SOME (named g1) else NONE
              | (SOME g, NONE) => SOME (named g)
              | (NONE, SOME g) => SOME (named g)
              | (NONE, NONE) => SOME (newVar ("rho", sortRowType)))
    in
      okGroups andalso
      List.all unify common andalso
      (case (deref t1, deref t2) of
         (Var v1, Var v2) =>
           if v1 = v2 then List.null o1 andalso List.null o2
           else (case joined (v1, v2) of
                   SOME t => bindVar (v1, row (o2, t)) andalso bindVar (v2, row (o1, t))
                 | NONE => false)
       | (Var v1, _) => let val g = if shared then groupOfVar v1 else NONE      (* before the binding, which hides the group *)
                        in List.null o1 andalso bindVar (v1, row (o2, t2)) andalso (not (closed t2) orelse fixed g) end
       | (_, Var v2) => let val g = if shared then groupOfVar v2 else NONE
                        in List.null o2 andalso bindVar (v2, row (o1, t1)) andalso (not (closed t1) orelse fixed g) end
       | _ => List.null o1 andalso List.null o2 andalso closed t1 andalso closed t2)
    end

  (* ---- the groups of flexible rows (reading 4.11.program, spec/rune/rune.rs; Rune's flexgroup, src/elab/types.sml) ----
     Under the reading a generalised flexible record is resolved by any of its uses: the instances of the row share one
     label set, fixed by the first instance a closed record determines, and the types of the labels a use did not
     mention are its own.  A row variable belongs to a group, named in the variable's name as "rho#G"; the group is a
     variable of its own, registered under its id G, bound on the trail to `labels` (the label set, once known) or to
     another group (two groups joined), so that backtracking undoes what a branch learned.  A plain "rho" has no group
     until generalisation or a join needs one (groupOfRow, builtins.sml generalise). *)
  and groupVar (g : int) : mvar ref =
    (case IntMap.find (!rowGroups, g) of
       SOME v => v
     | NONE => let val v = ref (Free {id = g, name = "group", sorts = sortNone, ovl = NONE, eq = false})     (* an instance of a scheme the image holds: its group is made here *)
               in rowGroups := IntMap.insert (!rowGroups, g, v); v end)
  and groupIdOfName (name : string) : int option =
    if String.isPrefix "rho#" name then Int.fromString (String.extract (name, 4, NONE)) else NONE
  and groupOfVar (v : mvar ref) : mvar ref option =       (* the group a row variable has, if any *)
    (case !v of Free {name, ...} => Option.map groupVar (groupIdOfName name) | _ => NONE)
  and groupOfRow (v : mvar ref) : mvar ref =             (* the group of a row variable, made for it when it has none *)
    (case !v of
       Free {id, name, sorts, ovl, eq} =>
         (case groupIdOfName name of
            SOME g => groupVar g
          | NONE => let val g = fresh ()
                        val gv = groupVar g
                    in setVar (v, Free {id = id, name = "rho#" ^ Int.toString g, sorts = sorts, ovl = ovl, eq = eq}); gv end)
     | Bound _ => raise Fail "groupOfRow: bound")
  and idOf (v : mvar ref) : int = (case !v of Free {id, ...} => id | Bound _ => 0)
  and rootGroup (g : mvar ref) : mvar ref = (case !g of Bound (Var g') => rootGroup g' | _ => g)
  and groupLabels (g : mvar ref) : term list option =
    (case !(rootGroup g) of Bound (Con ("labels", ls)) => SOME ls | _ => NONE)
  and labelsText (ls : term list) = "{" ^ String.concatWith ", " (List.map toString ls) ^ "}"
  and sameLabels (a : term list, b : term list) = List.length a = List.length b andalso ListPair.all equal (a, b)
  and setGroupLabels (g : mvar ref, ls : term list) : bool =
    let val r = rootGroup g
    in case !r of
         Free _ => (setVar (r, Bound (Con ("labels", ls))); true)
       | Bound (Con ("labels", ls')) =>
           sameLabels (ls, ls')
           orelse (reason := SOME ("record label mismatch: the flexible record has the fields " ^ labelsText ls' ^ " at another use, here " ^ labelsText ls ^ " (reading 4.11.program)"); false)
       | _ => true
    end
  and unionGroups (g1 : mvar ref, g2 : mvar ref) : bool =
    let val (r1, r2) = (rootGroup g1, rootGroup g2)
    in if r1 = r2 then true
       else (case (!r1, !r2) of
               (Free _, _) => (setVar (r1, Bound (Var r2)); true)
             | (_, Free _) => (setVar (r2, Bound (Var r1)); true)
             | (Bound (Con ("labels", a)), Bound (Con ("labels", b))) =>
                 sameLabels (a, b)
                 orelse (reason := SOME ("record label mismatch: the flexible record has the fields " ^ labelsText a ^ " at one use and " ^ labelsText b ^ " at another (reading 4.11.program)"); false)
             | _ => true)
    end
  (* an open row whose group's labels are known is closed to them before unification: the fields it names must be among
     them, the others get fresh types (the use's own) *)
  and closeByGroup (r : term) : bool =
    let val (m, t) = rowOf r
    in case deref t of
         Var v =>
           (case groupOfVar v of
              SOME g =>
                (case groupLabels g of
                   SOME ls =>
                     if List.exists (fn (k, _) => not (List.exists (fn l => equal (l, k)) ls)) m
                     then (reason := SOME ("record label mismatch: the flexible record has the fields " ^ labelsText ls ^ " at another use (reading 4.11.program)"); false)
                     else let val missing = List.filter (fn l => not (isSome (alistFind (m, l)))) ls
                          in bindVar (v, Con ("row", [Map (mapOfList (List.map (fn l => (l, newVar ("tau", sortType))) missing)), Con ("closed", [])])) end
                 | NONE => true)
            | NONE => true)
       | _ => true
    end

  (* full resolution of a term (substitute bindings) *)
  fun resolve t =
    case deref t of
      Con (f, xs) => Con (f, List.map resolve xs)
    | Map kvs => Map (mapMapv (fn (_, v) => resolve v) kvs)     (* the keys are ground *)
    | t' => t'

  (* the free variables of a term, each once *)
  fun freeVars t : mvar ref list =
    let
      fun go (t, acc) =
        case deref t of
          Var r => if List.exists (fn r' => r = r') acc then acc else r :: acc
        | Con (_, xs) => List.foldl go acc xs
        | Map kvs => mapFoldl (fn ((k, v), a) => go (v, go (k, a))) acc kvs
        | _ => acc
    in List.rev (go (t, [])) end

  fun isGround t = List.null (freeVars t)
end
