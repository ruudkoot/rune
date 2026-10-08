(* unify.sml -- first-order unification with occurs check, a trail, sorted
   variables (the metavariable classes of the spec), overloading classes and
   row unification for record types (the flexible-record reading). *)
structure Unify =
struct
  open Term

  (* ---- the trail ---- *)
  val trail : (mvar ref * mvar) list ref = ref []
  val trailLen = ref 0
  type mark = int
  fun mark () : mark = !trailLen
  fun setVar (r : mvar ref, m : mvar) = (trail := (r, !r) :: !trail; trailLen := !trailLen + 1; r := m)
  fun undo (m : mark) =
    while !trailLen > m do
      (case !trail of
         (r, old) :: rest => (r := old; trail := rest; trailLen := !trailLen - 1)
       | [] => trailLen := m)
  fun commit () = (trail := []; trailLen := 0)

  val unifications = ref 0

  (* ---- sorts: which terms a metavariable of a given class may stand for ---- *)
  fun isPhrase (c : string) = Char.contains c #"/"
  val phraseClasses : string list ref = ref []     (* set by the spec loader *)
  fun sortOk (sort : string, t : term) : bool =
    case deref t of
      Var _ => true
    | t' =>
      (case sort of
         "Val" => not (isPack t') andalso not (isFail t')
       | "Pack" => isPack t'
       | "FAIL" => isFail t'
       | "ExVal" => (case t' of Atom ("en", _) => true | Con ("tuple", [e, _]) => (case deref e of Atom ("en", _) => true | _ => false) | _ => false)
       | "ExName" => (case t' of Atom ("en", _) => true | _ => false)
       | "Addr" => (case t' of Atom ("a", _) => true | _ => false)
       | "BasVal" => (case t' of Con ("BasVal", _) => true | _ => false)
       | "VId" => (case t' of Str _ => true | _ => false)
       | "LongVId" => (case t' of Str _ => true | Con ("long", _) => true | _ => false)
       | "Lab" => (case t' of Str _ => true | Int _ => true | _ => false)
       | "TyCon" => (case t' of Str _ => true | _ => false)
       | "StrId" => (case t' of Str _ => true | _ => false)
       | "FunId" => (case t' of Str _ => true | _ => false)
       | "Record" => (case t' of Map _ => true | _ => false)
       | "ValEnv" => (case t' of Map _ => true | _ => false)
       | "DValEnv" => (case t' of Map _ => true | _ => false)
       | "TyEnv" => (case t' of Map _ => true | _ => false)
       | "StrEnv" => (case t' of Map _ => true | _ => false)
       | "FunEnv" => (case t' of Map _ => true | _ => false)
       | "SigEnv" => (case t' of Map _ => true | _ => false)
       | "Mem" => (case t' of Map _ => true | _ => false)
       | "Env" => (case t' of Con ("Env", _) => true | _ => false)
       | "DEnv" => (case t' of Con ("Env", _) => true | _ => false)
       | "Context" => (case t' of Con ("Context", _) => true | _ => false)
       | "Basis" => (case t' of Con ("Basis", _) => true | _ => false)
       | "DBasis" => (case t' of Con ("Basis", _) => true | _ => false)
       | "State" => (case t' of Con ("State", _) => true | _ => false)
       | "Type" => (case t' of Con ("con", _) => true | Con ("->", _) => true | Con ("rec", _) => true | Con ("tyvar", _) => true | _ => false)
       | "TypeScheme" => (case t' of Con ("con", _) => true | Con ("->", _) => true | Con ("rec", _) => true | Con ("tyvar", _) => true | Con ("forall", _) => true | _ => false)
       | "TyName" => (case t' of Atom ("t", _) => true | _ => false)
       | "TyVar" => (case t' of Con ("tyvar", _) => true | _ => false)
       | "TypeFcn" => (case t' of Atom ("t", _) => true | Con ("Lambda", _) => true | _ => false)
       | "RowType" => (case t' of Con ("row", _) => true | Map _ => true | Con ("closed", []) => true
                                | Con ("tyvar", [Str n]) => String.isPrefix "'row" n | _ => false)
       | "IdStatus" => (case t' of Con ("v", []) => true | Con ("c", []) => true | Con ("e", []) => true | _ => false)
       | "TyNameSet" => (case t' of Con ("set", _) => true | _ => false)
       | "TyVarSet" => (case t' of Con ("set", _) => true | _ => false)
       | "ExNameSet" => (case t' of Con ("set", _) => true | _ => false)
       | "Sig" => (case t' of Con ("Sig", _) => true | _ => false)
       | "FunSig" => (case t' of Con ("FunSig", _) => true | _ => false)
       | "nat" => (case t' of Int _ => true | _ => false)
       | "Typevec" => (case t' of Con ("tys", _) => true | _ => false)
       | "TyVarvec" => (case t' of Con ("tyvars", _) => true | _ => false)
       | "SCon" => (case t' of Con ("scon", _) => true | _ => false)
       | "LongTyCon" => (case t' of Str _ => true | Con ("long", _) => true | _ => false)
       | "LongStrId" => (case t' of Str _ => true | Con ("long", _) => true | _ => false)
       | "SigId" => (case t' of Str _ => true | _ => false)
       | "tyseq" => (case t' of Con ("tys", _) => true | _ => false)
       | "tyvarseq" => (case t' of Con ("tys", _) => true | _ => false)
       | s => if List.exists (fn c => c = s) (!phraseClasses)
              then (case t' of Con (c, _) => String.isPrefix (s ^ "/") c | _ => false)  (* a phrase class: the constructor's prefix *)
              else true
      )
  fun sortsOk ([], _) = true
    | sortsOk (sorts, t) = List.exists (fn s => sortOk (s, t)) sorts

  (* ---- occurs check ---- *)
  fun occurs (r : mvar ref, t) =
    case deref t of
      Var r' => r = r'
    | Con (_, xs) => List.exists (fn x => occurs (r, x)) xs
    | Map kvs => List.exists (fn (k, v) => occurs (r, k) orelse occurs (r, v)) kvs
    | _ => false

  fun needsOccurs (sorts : string list) =
    List.null sorts orelse List.exists (fn s => s = "Type" orelse s = "TypeScheme" orelse s = "RowType" orelse s = "TyVar" orelse s = "Typevec" orelse s = "TypeFcn") sorts

  (* ---- overloading classes: a Var may carry the set of type names it may become ---- *)
  fun classOk (cls : string list, t) =
    case deref t of
      Con ("con", [tys, tn]) => (case deref tys of Con ("tys", []) => List.exists (fn n => n = tyNameName tn) cls | _ => false)
    | Var _ => true
    | _ => false

  fun bindVar (r : mvar ref, t : term) : bool =
    case !r of
      Free {id, name, sorts, ovl} =>
        (case deref t of
           Var r' =>
             if r = r' then true
             else
               (case !r' of
                  Free {id = id', name = name', sorts = sorts', ovl = ovl'} =>
                    let
                      (* merge sorts (keep the more specific: the non-empty one) and overloading classes *)
                      val sorts'' = if List.null sorts then sorts' else if List.null sorts' then sorts else sorts'
                      val ovlOk = ref true
                      val ovl'' =
                        (case (ovl, ovl') of
                           (NONE, x) => x
                         | (x, NONE) => x
                         | (SOME a, SOME b) =>
                             let val c = List.filter (fn n => List.exists (fn m => m = n) b) a
                             in if List.null c then (ovlOk := false; NONE) else SOME c end)
                    in
                      !ovlOk andalso
                      (setVar (r', Free {id = id', name = name', sorts = sorts'', ovl = ovl''});
                       setVar (r, Bound (Var r')); true)
                    end
                | Bound _ => bindVar (r, t))
         | t' =>
             sortsOk (sorts, t') andalso
             (case ovl of NONE => true | SOME cls => classOk (cls, t')) andalso
             (* the occurs check matters for types (fn x => x x); environments and values are
                well-founded by construction and may be huge DAGs, so they are not walked *)
             (not (needsOccurs sorts) orelse not (occurs (r, t'))) andalso
             (setVar (r, Bound t'); true))
    | Bound b => unify (b, t)

  and unify (a, b) : bool =
    (unifications := !unifications + 1;
     case (deref a, deref b) of
       (Var r, t) => bindVar (r, t)
     | (t, Var r) => bindVar (r, t)
     | (Str x, Str y) => x = y
     | (Int x, Int y) => x = y
     | (Atom (k, i), Atom (k', i')) => k = k' andalso i = i'
     | (Map [], Con ("set", [])) => true          (* the book's {} is the empty map and the empty set *)
     | (Con ("set", []), Map []) => true
     | (Con ("rec", [r1]), Con ("rec", [r2])) => unifyRow (r1, r2)
     | (Con ("row", _), _) => unifyRow (a, b)
     | (_, Con ("row", _)) => unifyRow (a, b)
     | (Con (f, xs), Con (g, ys)) => f = g andalso List.length xs = List.length ys andalso unifyList (xs, ys)
     | (Map m1, Map m2) =>
         List.length m1 = List.length m2 andalso
         List.all (fn ((k1, v1), (k2, v2)) => equal (k1, k2) andalso unify (v1, v2)) (ListPair.zip (m1, m2))
     | _ => false)
  and unifyList ([], []) = true
    | unifyList (x :: xs, y :: ys) = unify (x, y) andalso unifyList (xs, ys)
    | unifyList _ = false

  (* rows: Con("row",[Map fields, tail]) with tail Con("closed",[]) or a Var; a bare Map is a closed row *)
  and rowOf t =       (* flattened: fields, and a tail that is closed or an unbound variable *)
    case deref t of
      Con ("row", [m, tail]) =>
        let val kvs = (case deref m of Map kvs => kvs | _ => [])
            val (kvs2, tl) = rowOf tail
        in (mapPlus (kvs, kvs2), tl) end
    | Map kvs => (kvs, Con ("closed", []))
    | t' => ([], t')     (* closed, or a Var: the rest of the row is unknown *)
  and unifyRow (r1, r2) =
    let
      val (m1, t1) = rowOf r1
      val (m2, t2) = rowOf r2
      fun only (m, m') = List.filter (fn (k, _) => not (isSome (mapFind (m', k)))) m
      val common = List.mapPartial (fn (k, v) => case mapFind (m2, k) of SOME v' => SOME (v, v') | NONE => NONE) m1
      val o1 = only (m1, m2)
      val o2 = only (m2, m1)
      fun closed t = case deref t of Con ("closed", []) => true | _ => false
      fun row (m, tail) = Con ("row", [Map m, tail])
    in
      List.all unify common andalso
      (case (deref t1, deref t2) of
         (Var v1, Var v2) =>
           if v1 = v2 then List.null o1 andalso List.null o2
           else let val t = newVar ("rho", ["RowType"])
                in bindVar (v1, row (o2, t)) andalso bindVar (v2, row (o1, t)) end
       | (Var v1, _) => List.null o1 andalso bindVar (v1, row (o2, t2))
       | (_, Var v2) => List.null o2 andalso bindVar (v2, row (o1, t1))
       | _ => List.null o1 andalso List.null o2 andalso closed t1 andalso closed t2)
    end

  (* full resolution of a term (substitute bindings) *)
  fun resolve t =
    case deref t of
      Con (f, xs) => Con (f, List.map resolve xs)
    | Map kvs => Map (List.map (fn (k, v) => (resolve k, resolve v)) kvs)
    | t' => t'

  (* the free variables of a term, each once *)
  fun freeVars t : mvar ref list =
    let
      fun go (t, acc) =
        case deref t of
          Var r => if List.exists (fn r' => r = r') acc then acc else r :: acc
        | Con (_, xs) => List.foldl go acc xs
        | Map kvs => List.foldl (fn ((k, v), a) => go (v, go (k, a))) acc kvs
        | _ => acc
    in List.rev (go (t, [])) end

  fun isGround t = List.null (freeVars t)
end
