(* ISO/IEC 13211-1 Clause 7.5.4 Logical Update View dynamic database
   (pl_db_sig.sml).

   Implements: PL_DB *)
structure PlDb : PL_DB =
struct
  datatype first_arg_key =
      KeyVar
    | KeyAtom of int
    | KeyInt of IntInf.int
    | KeyList
    | KeyStr of int
    | KeyString of string
    | KeyOther

  datatype pred_prop =
      PropDynamic
    | PropStatic
    | PropMultifile
    | PropDiscontiguous
    | PropBuiltIn
    | PropIncremental
    | PropTabled
    | PropExported
    | PropImportedFrom of string
    | PropMetaPredicate of PlTerm.term

  type clause_rec = {
    id : int,
    head : PlTerm.term,
    body : PlTerm.term,
    born : int,
    dead : int option ref,
    firstArgKey : first_arg_key
  }

  type snapshot = {
    gen : int,
    clauses : clause_rec list
  }

  type pred_entry = {
    pi : Wam.pi,
    props : pred_prop list ref,
    clauses : clause_rec list ref,
    active : bool ref
  }

  type state = {
    dbGen : int ref,
    nextClauseId : int ref,
    preds : pred_entry list ref,
    onMutation : (Wam.pi -> unit) option ref
  }

  exception DbError of PlTerm.term

  (* ---- ISO error builders ---- *)

  fun atomT (st : PlTerm.state, name : string) : PlTerm.term =
    PlTerm.Atom (PlTerm.internAtom (PlTerm.atoms st, name))

  fun str2 (st : PlTerm.state, name : string, a1 : PlTerm.term, a2 : PlTerm.term) : PlTerm.term =
    let
      val aid = PlTerm.internAtom (PlTerm.atoms st, name)
      val fid = PlTerm.internFunctor (PlTerm.functors st, aid, 2)
    in
      PlTerm.Str2 (fid, a1, a2)
    end

  fun str3 (st : PlTerm.state, name : string, a1 : PlTerm.term, a2 : PlTerm.term, a3 : PlTerm.term) : PlTerm.term =
    let
      val aid = PlTerm.internAtom (PlTerm.atoms st, name)
      val fid = PlTerm.internFunctor (PlTerm.functors st, aid, 3)
    in
      PlTerm.Str3 (fid, a1, a2, a3)
    end

  fun piTerm (st : PlTerm.state, pi : Wam.pi) : PlTerm.term =
    let
      val base = str2 (st, "/", atomT (st, #name pi), PlTerm.Int (IntInf.fromInt (#arity pi)))
    in
      if #module pi = "user" orelse #module pi = "" then base
      else str2 (st, ":", atomT (st, #module pi), base)
    end

  fun errStatic (st : PlTerm.state, pi : Wam.pi, ctx : string) : 'a =
    let
      val perm = str3 (st, "permission_error", atomT (st, "modify"), atomT (st, "static_procedure"), piTerm (st, pi))
    in
      raise DbError (str2 (st, "error", perm, atomT (st, ctx)))
    end

  (* ---- Lifecycle ---- *)

  fun create () : state =
    {dbGen = ref 0,
     nextClauseId = ref 1,
     preds = ref [],
     onMutation = ref NONE}

  fun currentGen (db : state) : int = !(#dbGen db)

  fun setOnMutation (db : state, cbOpt : (Wam.pi -> unit) option) : unit =
    #onMutation db := cbOpt

  fun notifyMutation (db : state, pi : Wam.pi) : unit =
    case !(#onMutation db) of
      NONE => ()
    | SOME f => f pi

  (* ---- First-argument key helpers ---- *)

  fun keyOfTerm (t : PlTerm.term) : first_arg_key =
    case PlTerm.deref t of
      PlTerm.Var _ => KeyVar
    | PlTerm.Atom aid => KeyAtom aid
    | PlTerm.Int z => KeyInt z
    | PlTerm.List _ => KeyList
    | PlTerm.Str1 (fid, _) => KeyStr fid
    | PlTerm.Str2 (fid, _, _) => KeyStr fid
    | PlTerm.Str3 (fid, _, _, _) => KeyStr fid
    | PlTerm.Str (fid, _) => KeyStr fid
    | PlTerm.String s => KeyString s
    | _ => KeyOther

  fun firstArgKeyOfHead (head : PlTerm.term) : first_arg_key =
    case PlTerm.deref head of
      PlTerm.List (h, _) => keyOfTerm h
    | PlTerm.Str1 (_, a1) => keyOfTerm a1
    | PlTerm.Str2 (_, a1, _) => keyOfTerm a1
    | PlTerm.Str3 (_, a1, _, _) => keyOfTerm a1
    | PlTerm.Str (_, args) =>
        if Vector.length args > 0 then keyOfTerm (Vector.sub (args, 0))
        else KeyVar
    | _ => KeyVar

  fun keysCompatible (clauseKey : first_arg_key, queryKey : first_arg_key) : bool =
    case (clauseKey, queryKey) of
      (KeyVar, _) => true
    | (_, KeyVar) => true
    | (KeyAtom a, KeyAtom b) => a = b
    | (KeyInt a, KeyInt b) => a = b
    | (KeyList, KeyList) => true
    | (KeyStr a, KeyStr b) => a = b
    | (KeyString a, KeyString b) => a = b
    | (KeyOther, KeyOther) => true
    | _ => false

  fun copyClause (plSt : PlTerm.state, c : clause_rec) : PlTerm.term * PlTerm.term =
    case PlTerm.copyTerms plSt [#head c, #body c] of
      [h, b] => (h, b)
    | _ => (PlTerm.copyTerm plSt (#head c), PlTerm.copyTerm plSt (#body c))

  (* ---- Predicate table lookup ---- *)

  fun propRank PropDynamic = 0
    | propRank PropStatic = 1
    | propRank PropMultifile = 2
    | propRank PropDiscontiguous = 3
    | propRank PropBuiltIn = 4
    | propRank PropIncremental = 5
    | propRank PropTabled = 6
    | propRank PropExported = 7
    | propRank (PropImportedFrom _) = 8
    | propRank (PropMetaPredicate _) = 9

  fun propEq (PropDynamic, PropDynamic) = true
    | propEq (PropStatic, PropStatic) = true
    | propEq (PropMultifile, PropMultifile) = true
    | propEq (PropDiscontiguous, PropDiscontiguous) = true
    | propEq (PropBuiltIn, PropBuiltIn) = true
    | propEq (PropIncremental, PropIncremental) = true
    | propEq (PropTabled, PropTabled) = true
    | propEq (PropExported, PropExported) = true
    | propEq (PropImportedFrom m1, PropImportedFrom m2) = m1 = m2
    | propEq (PropMetaPredicate t1, PropMetaPredicate t2) = PlTerm.termEq (t1, t2)
    | propEq _ = false

  fun insertProp (p : pred_prop, ps : pred_prop list) : pred_prop list =
    case ps of
      [] => [p]
    | q :: rest =>
        if propEq (p, q) then ps
        else if propRank p < propRank q then p :: ps
        else q :: insertProp (p, rest)

  fun findEntry (db : state, pi : Wam.pi) : pred_entry option =
    List.find (fn e => Wam.piEq (#pi e, pi)) (!(#preds db))

  fun getOrCreateEntry (db : state, pi : Wam.pi) : pred_entry =
    case findEntry (db, pi) of
      SOME e => e
    | NONE =>
        let
          val e : pred_entry = {
            pi = pi,
            props = ref [],
            clauses = ref [],
            active = ref true
          }
        in
          #preds db := e :: !(#preds db);
          e
        end

  fun declareProp (db : state, pi : Wam.pi, prop : pred_prop) : unit =
    let
      val e = getOrCreateEntry (db, pi)
    in
      #active e := true;
      #props e := insertProp (prop, !(#props e))
    end

  fun hasProp (db : state, pi : Wam.pi, prop : pred_prop) : bool =
    case findEntry (db, pi) of
      NONE => false
    | SOME e => !(#active e) andalso List.exists (fn p => propEq (p, prop)) (!(#props e))

  fun predProps (db : state, pi : Wam.pi) : pred_prop list =
    case findEntry (db, pi) of
      NONE => []
    | SOME e => if !(#active e) then !(#props e) else []

  fun isDynamic (db : state, pi : Wam.pi) : bool =
    hasProp (db, pi, PropDynamic)

  fun isStatic (db : state, pi : Wam.pi) : bool =
    hasProp (db, pi, PropStatic) orelse hasProp (db, pi, PropBuiltIn)

  fun sortPis (pis : Wam.pi list) : Wam.pi list =
    let
      fun merge ([], ys) = ys
        | merge (xs, []) = xs
        | merge (x :: xs, y :: ys) =
            if Wam.piCompare (x, y) <> GREATER then x :: merge (xs, y :: ys)
            else y :: merge (x :: xs, ys)
      fun msort [] = []
        | msort [x] = [x]
        | msort xs =
            let
              fun split ([], a, b) = (a, b)
                | split (x :: rest, a, b) = split (rest, b, x :: a)
              val (l, r) = split (xs, [], [])
            in
              merge (msort l, msort r)
            end
    in
      msort pis
    end

  fun currentPredicates (db : state) : Wam.pi list =
    let
      val activePis =
        List.mapPartial (fn e => if !(#active e) then SOME (#pi e) else NONE) (!(#preds db))
    in
      sortPis activePis
    end

  (* ---- Logical Update View mutations and snapshots ---- *)

  fun bumpGen (db : state) : int =
    let val g = !(#dbGen db) + 1 in
      #dbGen db := g;
      g
    end

  fun allocClauseId (db : state) : int =
    let val id = !(#nextClauseId db) in
      #nextClauseId db := id + 1;
      id
    end

  fun ensureModifiable (db : state, plSt : PlTerm.state, pi : Wam.pi, ctx : string) : pred_entry =
    let
      val () = if isStatic (db, pi) then errStatic (plSt, pi, ctx) else ()
      val e = getOrCreateEntry (db, pi)
    in
      #active e := true;
      if not (List.exists (fn p => propEq (p, PropDynamic)) (!(#props e))) then
        #props e := insertProp (PropDynamic, !(#props e))
      else ();
      e
    end

  fun makeClauseRec (db : state, plSt : PlTerm.state, head : PlTerm.term, body : PlTerm.term) : clause_rec =
    let
      val (hc, bc) =
        case PlTerm.copyTerms plSt [head, body] of
          [h, b] => (h, b)
        | _ => (PlTerm.copyTerm plSt head, PlTerm.copyTerm plSt body)
      val g = bumpGen db
      val cid = allocClauseId db
    in
      {id = cid,
       head = hc,
       body = bc,
       born = g,
       dead = ref NONE,
       firstArgKey = firstArgKeyOfHead hc}
    end

  fun asserta (db : state, plSt : PlTerm.state, pi : Wam.pi,
               head : PlTerm.term, body : PlTerm.term) : int =
    let
      val e = ensureModifiable (db, plSt, pi, "asserta/1")
      val rec' = makeClauseRec (db, plSt, head, body)
    in
      #clauses e := rec' :: !(#clauses e);
      notifyMutation (db, pi);
      #id rec'
    end

  fun assertz (db : state, plSt : PlTerm.state, pi : Wam.pi,
               head : PlTerm.term, body : PlTerm.term) : int =
    let
      val e = ensureModifiable (db, plSt, pi, "assertz/1")
      val rec' = makeClauseRec (db, plSt, head, body)
    in
      #clauses e := !(#clauses e) @ [rec'];
      notifyMutation (db, pi);
      #id rec'
    end

  fun visibleAt (gen : int, c : clause_rec) : bool =
    #born c <= gen andalso
    (case !(#dead c) of
       NONE => true
     | SOME d => gen < d)

  fun snapshot (db : state, pi : Wam.pi, firstArgOpt : PlTerm.term option) : snapshot =
    let
      val callGen = !(#dbGen db)
      val queryKey =
        case firstArgOpt of
          NONE => KeyVar
        | SOME arg => keyOfTerm arg
    in
      case findEntry (db, pi) of
        NONE => {gen = callGen, clauses = []}
      | SOME e =>
          let
            val matched =
              List.filter (fn c =>
                visibleAt (callGen, c) andalso keysCompatible (#firstArgKey c, queryKey))
                (!(#clauses e))
          in
            {gen = callGen, clauses = matched}
          end
    end

  fun retractById (db : state, pi : Wam.pi, clauseId : int) : bool =
    case findEntry (db, pi) of
      NONE => false
    | SOME e =>
        (case List.find (fn c => #id c = clauseId) (!(#clauses e)) of
           NONE => false
         | SOME c =>
             case !(#dead c) of
               SOME _ => false
             | NONE =>
                 let val g = bumpGen db in
                   #dead c := SOME g;
                   notifyMutation (db, pi);
                   true
                 end)

  fun retractFirst (db : state, plSt : PlTerm.state, pi : Wam.pi,
                    headPat : PlTerm.term, bodyPat : PlTerm.term) : bool =
    let
      val () = if isStatic (db, pi) then errStatic (plSt, pi, "retract/1") else ()
      val snap = snapshot (db, pi,
        case PlTerm.deref headPat of
          PlTerm.List (h, _) => SOME h
        | PlTerm.Str1 (_, a1) => SOME a1
        | PlTerm.Str2 (_, a1, _) => SOME a1
        | PlTerm.Str3 (_, a1, _, _) => SOME a1
        | PlTerm.Str (_, args) => if Vector.length args > 0 then SOME (Vector.sub (args, 0)) else NONE
        | _ => NONE)
      fun tryClauses [] = false
        | tryClauses (c :: rest) =
            let
              val (hc, bc) = copyClause (plSt, c)
              val mark = PlTerm.trailMark plSt
              val _ = PlTerm.bumpCpGen plSt
              val okH = PlTerm.unify plSt (headPat, hc)
            in
              case okH of
                PlTerm.UnifyOk =>
                  (case PlTerm.unify plSt (bodyPat, bc) of
                     PlTerm.UnifyOk =>
                       if retractById (db, pi, #id c) then true
                       else (PlTerm.trailUndo plSt mark; tryClauses rest)
                   | _ => (PlTerm.trailUndo plSt mark; tryClauses rest))
              | _ => (PlTerm.trailUndo plSt mark; tryClauses rest)
            end
    in
      tryClauses (#clauses snap)
    end

  fun retractAll (db : state, plSt : PlTerm.state, pi : Wam.pi, headPat : PlTerm.term) : int =
    let
      val () = if isStatic (db, pi) then errStatic (plSt, pi, "retractall/1") else ()
      val firstArgOpt =
        case PlTerm.deref headPat of
          PlTerm.List (h, _) => SOME h
        | PlTerm.Str1 (_, a1) => SOME a1
        | PlTerm.Str2 (_, a1, _) => SOME a1
        | PlTerm.Str3 (_, a1, _, _) => SOME a1
        | PlTerm.Str (_, args) => if Vector.length args > 0 then SOME (Vector.sub (args, 0)) else NONE
        | _ => NONE
      val snap = snapshot (db, pi, firstArgOpt)
      val toKill =
        List.filter (fn c =>
          let
            val (hc, _) = copyClause (plSt, c)
            val mark = PlTerm.trailMark plSt
            val _ = PlTerm.bumpCpGen plSt
            val res = PlTerm.unify plSt (headPat, hc)
            val () = PlTerm.trailUndo plSt mark
            val () = PlTerm.clearWakeups plSt
          in
            res = PlTerm.UnifyOk
          end) (#clauses snap)
    in
      case toKill of
        [] => 0
      | _ =>
          let
            val g = bumpGen db
            val cnt = ref 0
            val () =
              List.app (fn c =>
                case !(#dead c) of
                  NONE => (#dead c := SOME g; cnt := !cnt + 1)
                | SOME _ => ()) toKill
          in
            if !cnt > 0 then notifyMutation (db, pi) else ();
            !cnt
          end
    end

  fun abolish (db : state, plSt : PlTerm.state, pi : Wam.pi) : unit =
    let
      val () = if isStatic (db, pi) then errStatic (plSt, pi, "abolish/1") else ()
    in
      case findEntry (db, pi) of
        NONE => ()
      | SOME e =>
          let
            val g = bumpGen db
            val () =
              List.app (fn c =>
                case !(#dead c) of
                  NONE => #dead c := SOME g
                | SOME _ => ()) (!(#clauses e))
          in
            #props e := [];
            #active e := false;
            notifyMutation (db, pi)
          end
    end
end
