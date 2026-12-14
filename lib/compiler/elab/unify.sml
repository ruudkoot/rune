(* Unification, generalization and instantiation. *)
structure Unify =
struct
  open Types

  exception Unify of string

  fun kindName KPlain = "type variable"
    | kindName (KRigid n) = "explicit type variable " ^ n
    | kindName (KOverload names) = "overloaded operator type (" ^ String.concatWith "/" names ^ ")"
    | kindName (KFlex _) = "flexible record type"
    | kindName (KPolyRec _) = "polymorphic record type"

  (* Flexible record variables created by instantiation are reported here so
     that the elaborator can check that they get resolved. *)
  val flexHook : (tvar ref -> unit) ref = ref (fn _ => ())
  val () = CompilerState.cellRoot ("Unify.flexHook", flexHook)

  (* Stamp of RelRt.t lives on Types.relRtStamp; helper checks if c is RelRt.t. *)
  fun isRelRtTycon (c : tycon) : bool =
    case !relRtStamp of
      SOME s => #stamp c = s
    | NONE => false

  fun lowerLevelsWith (seen : tvar ref list ref, level : int, t : ty) : unit =
    case prune t of
      TVar r =>
        if List.exists (fn r' => r' = r) (!seen) then ()
        else
          (seen := r :: !seen;
           case !r of
             Unbound {id, level = l, kind, eq, ordHash} =>
               (if l > level andalso l <> genericLevel then
                  r := Unbound {id = id, level = level, kind = kind, eq = eq, ordHash = ordHash}
                else ();
                case kind of
                  KFlex (fields, _) => List.app (fn (_, a) => lowerLevelsWith (seen, level, a)) fields
                | KPolyRec {fields, ops, ...} =>
                    (List.app (fn (_, a) => lowerLevelsWith (seen, level, a)) fields;
                     List.app (fn RowExt {fieldTy, out, ...} =>
                                    (lowerLevelsWith (seen, level, fieldTy); lowerLevelsWith (seen, level, out))
                                | RowRestrict {fields = rfs, out} =>
                                    (List.app (fn (_, a) => lowerLevelsWith (seen, level, a)) rfs;
                                     lowerLevelsWith (seen, level, out))
                                | RowMerge {right, out} =>
                                    (lowerLevelsWith (seen, level, right); lowerLevelsWith (seen, level, out))
                                | RevExt {src, fieldTy, ...} =>
                                    (lowerLevelsWith (seen, level, src); lowerLevelsWith (seen, level, fieldTy))
                                | RevRestrict {src, fields = rfs} =>
                                    (lowerLevelsWith (seen, level, src);
                                     List.app (fn (_, a) => lowerLevelsWith (seen, level, a)) rfs)
                                | RevMergeRight {left, out} =>
                                    (lowerLevelsWith (seen, level, left); lowerLevelsWith (seen, level, out))
                                | RevMergeOut {left, right} =>
                                    (lowerLevelsWith (seen, level, left); lowerLevelsWith (seen, level, right))) ops)
                | _ => ())
           | _ => ())
    | TCon (_, args) => List.app (fn a => lowerLevelsWith (seen, level, a)) args
    | TRecord fields => List.app (fn (_, a) => lowerLevelsWith (seen, level, a)) fields
    | TRelation {fields, ...} => List.app (fn (_, a) => lowerLevelsWith (seen, level, a)) fields
    | TArrow (a, b) => (lowerLevelsWith (seen, level, a); lowerLevelsWith (seen, level, b))

  (* Occurs check and level adjustment before binding variable r (at level lvl) to t. *)
  fun occursAdjust (r : tvar ref, lvl : int, t : ty) : unit =
    let
      val seen : tvar ref list ref = ref []
      val lvlSeen : tvar ref list ref = ref []
      fun go t =
        case prune t of
          TVar r' =>
            if r = r' then raise Unify "circular type"
            else if List.exists (fn s => s = r') (!seen) then ()
            else
              (seen := r' :: !seen;
               case !r' of
                 Unbound {id, level, kind, eq, ordHash} =>
                   (if level > lvl andalso level <> genericLevel then
                      r' := Unbound {id = id, level = lvl, kind = kind, eq = eq, ordHash = ordHash}
                    else ();
                    case kind of
                      KFlex (fields, _) => List.app (fn (_, ft) => go ft) fields
                    | KPolyRec {fields, ops, ...} =>
                        (List.app (fn (_, ft) => go ft) fields;
                         List.app (fn RowExt {fieldTy, out, ...} =>
                                        (go fieldTy; lowerLevelsWith (lvlSeen, lvl, out))
                                    | RowRestrict {fields = rfs, out} =>
                                        (List.app (fn (_, ft) => go ft) rfs; lowerLevelsWith (lvlSeen, lvl, out))
                                    | RowMerge {right, out} =>
                                        (lowerLevelsWith (lvlSeen, lvl, right); lowerLevelsWith (lvlSeen, lvl, out))
                                    | RevExt {src, fieldTy, ...} =>
                                        (go fieldTy; lowerLevelsWith (lvlSeen, lvl, src))
                                    | RevRestrict {src, fields = rfs} =>
                                        (List.app (fn (_, ft) => go ft) rfs; lowerLevelsWith (lvlSeen, lvl, src))
                                    | RevMergeRight {left, out} =>
                                        (lowerLevelsWith (lvlSeen, lvl, left); lowerLevelsWith (lvlSeen, lvl, out))
                                    | RevMergeOut {left, right} =>
                                        (lowerLevelsWith (lvlSeen, lvl, left); lowerLevelsWith (lvlSeen, lvl, right))) ops)
                    | _ => ())
               | Bound _ => ())
        | TCon (_, args) => List.app go args
        | TRecord fields => List.app (fn (_, a) => go a) fields
        | TRelation {fields, ...} => List.app (fn (_, a) => go a) fields
        | TArrow (a, b) => (go a; go b)
    in go t end

  fun levelOf (r : tvar ref) = case !r of Unbound {level, ...} => level | Bound _ => genericLevel

  fun unifyFds (dir : int, fd1 : (string list * string list) list option, fd2 : (string list * string list) list option) : unit =
    if dir = 0 then
      (case (fd1, fd2) of
         (SOME a, SOME b) =>
           if FdSet.equivalent (a, b) then ()
           else raise Unify "relation functional dependency mismatch"
       | _ => ())
    else if dir > 0 then
      (case (fd1, fd2) of
         (SOME a, SOME b) =>
           if FdSet.impliesAll (a, b) then ()
           else raise Unify "relation functional dependencies do not entail signature"
       | (SOME _, NONE) => ()
       | (NONE, SOME b) =>
           if FdSet.impliesAll ([], b) then ()
           else raise Unify "relation lacks signature functional dependencies"
       | (NONE, NONE) => ())
    else
      (case (fd1, fd2) of
         (SOME a, SOME b) =>
           if FdSet.impliesAll (b, a) then ()
           else raise Unify "relation functional dependencies in argument are too strong for signature"
       | (NONE, SOME _) => ()
       | (SOME a, NONE) =>
           if FdSet.impliesAll ([], a) then ()
           else raise Unify "relation in argument requires functional dependencies not guaranteed by signature"
       | (NONE, NONE) => ())

  fun unifyWith (dir : int) (t1 : ty, t2 : ty) : unit =
    let
      val () = if !ElabStats.on then ElabStats.count ElabStats.Unifies else ()
      val t1 = prune t1
      val t2 = prune t2
      fun isRigid r = case !r of Unbound {kind = KRigid _, ...} => true | _ => false
      fun unifyFields ([], []) = ()
        | unifyFields ((l1, a) :: r1, (l2, b) :: r2) =
            if l1 = l2 then (unifyWith dir (a, b); unifyFields (r1, r2))
            else raise Unify ("record label mismatch: " ^ l1 ^ " vs " ^ l2)
        | unifyFields _ = raise Unify "records have different numbers of fields"
    in
      case (t1, t2) of
        (TVar r1, TVar r2) =>
          if r1 = r2 then ()
          else if isRigid r1 andalso isRigid r2 then
            raise Unify ("the explicit type variables " ^ toString t1 ^ " and " ^ toString t2 ^ " are distinct")
          else if isRigid r1 then bindVar (r2, t1)
          else bindVar (r1, t2)
      | (TVar r, t) => bindVar (r, t)
      | (t, TVar r) => bindVar (r, t)
      | (TCon (c1, a1), TCon (c2, a2)) =>
          if sameTycon (c1, c2) then ListPair.app (unifyWith 0) (a1, a2)
          else raise Unify ("type constructor mismatch: " ^ tyconName c1 ^ " vs " ^ tyconName c2)
      | (TRecord f1, TRecord f2) => unifyFields (f1, f2)
      | (TRelation {fields = f1, fds = fd1}, TRelation {fields = f2, fds = fd2}) =>
          (unifyFields (f1, f2); unifyFds (dir, fd1, fd2))
      | (TRelation {fields, ...}, TCon (c, [rowArg])) =>
          if isRelRtTycon c then unifyWith 0 (TRecord fields, rowArg)
          else raise Unify "type mismatch"
      | (TCon (c, [rowArg]), TRelation {fields, ...}) =>
          if isRelRtTycon c then unifyWith 0 (rowArg, TRecord fields)
          else raise Unify "type mismatch"
      | (TArrow (a1, b1), TArrow (a2, b2)) => (unifyWith (~dir) (a1, a2); unifyWith dir (b1, b2))
      | _ => raise Unify "type mismatch"
    end

  and unify (t1 : ty, t2 : ty) : unit = unifyWith 0 (t1, t2)
  and unifySubsumes (actual : ty, spec : ty) : unit = unifyWith 1 (actual, spec)

  (* Equality attribute (Section 4.4): make t admit equality by marking its
     variables, and reject types that cannot. *)
  and makeEq (t : ty) : unit =
    case prune t of
      TVar r =>
        (case !r of
           Unbound {id, level, kind, eq, ordHash} =>
             if eq then ()
             else
               (case kind of
                  KOverload names =>
                    (case List.filter (fn n => n <> "real") names of
                       [] =>
                         (* a real constant, or an operator at the kind real alone *)
                         if List.all (fn n => n = "real") names
                         then raise Unify "type real does not admit equality (an overloaded operator or constant of kind real)"
                         else raise Unify "overloaded operator used at a type that does not admit equality"
                     | names' => r := Unbound {id = id, level = level, kind = KOverload names', eq = true, ordHash = ordHash})
                | KFlex (fields, _) =>
                    (r := Unbound {id = id, level = level, kind = kind, eq = true, ordHash = ordHash};
                     List.app (fn (_, a) => makeEq a) fields)
                | KPolyRec {fields, ...} =>
                    (r := Unbound {id = id, level = level, kind = kind, eq = true, ordHash = ordHash};
                     List.app (fn (_, a) => makeEq a) fields)
                | KPlain => r := Unbound {id = id, level = level, kind = kind, eq = true, ordHash = ordHash}
                | KRigid n => raise Unify ("the explicit type variable " ^ n ^ " does not admit equality"))
         | Bound _ => Error.bug "makeEq: pruned variable is bound")
    | TCon (c, args) =>
        if sameTycon (c, refTycon) orelse sameTycon (c, arrayTycon) then ()
        else if not (#eq c) then raise Unify ("type " ^ toString (TCon (c, args)) ^ " does not admit equality")
        else List.app makeEq args
    | TRecord fields => List.app (fn (_, a) => makeEq a) fields
    | TRelation {fields, ...} => List.app (fn (_, a) => makeEq a) fields
    | TArrow _ => raise Unify "function types do not admit equality"

  and makeOrdHashCheck (seenStamps : int list, t : ty) : unit =
    let
      fun isBuiltinOrdHash c =
        List.exists (fn b => sameTycon (c, b))
          [intTycon, wordTycon, realTycon, charTycon, stringTycon, boolTycon, int64Tycon, word64Tycon, intinfTycon]
      fun isBadOrdHash c =
        List.exists (fn b => sameTycon (c, b))
          [refTycon, arrayTycon, exnTycon, suspTycon, bytearrayTycon, realarrayTycon]
      fun checkIrTy (seen, params, args, irTy) =
        case Ty.view irTy of
          Ty.Var _ => ()
        | Ty.Gen i =>
            let
              fun findArg ([], _) = ()
                | findArg (p :: ps, a :: rest) = if p = i then makeOrdHashCheck (seen, a) else findArg (ps, rest)
                | findArg _ = ()
            in findArg (params, args) end
        | Ty.Con (stamp, _, cArgs) =>
            if List.exists (fn s => s = stamp) seen then ()
            else if List.exists (fn b => #stamp b = stamp)
                      [intTycon, wordTycon, realTycon, charTycon, stringTycon, boolTycon, int64Tycon, word64Tycon, intinfTycon]
                    orelse IntMap.member (!Types.orderTypes, stamp) then ()
            else if List.exists (fn b => #stamp b = stamp)
                      [refTycon, arrayTycon, exnTycon, suspTycon, bytearrayTycon, realarrayTycon] then
              raise Unify "type does not support _ordHash"
            else if stamp = #stamp listTycon orelse stamp = #stamp vectorTycon then
              List.app (fn a => checkIrTy (seen, params, args, a)) cArgs
            else
              let
                fun resolveArgIr a =
                  case Ty.view a of
                    Ty.Gen idx =>
                      let fun go ([], _) = unitTy
                            | go (p :: ps, x :: xs) = if p = idx then x else go (ps, xs)
                            | go _ = unitTy
                      in go (params, args) end
                  | Ty.Con (s, n, ca) =>
                      TCon ({name = n, stamp = s, arity = List.length ca, eq = false}, List.map resolveArgIr ca)
                  | Ty.Tuple ts => tupleTy (List.map resolveArgIr ts)
                  | Ty.Arrow (a1, a2) => TArrow (resolveArgIr a1, resolveArgIr a2)
                  | _ => unitTy
                val subArgs = List.map resolveArgIr cArgs
              in
                case IntMap.find (!Ty.datatypes, stamp) of
                  SOME {params = p2, cons, ...} =>
                    Vector.app (fn (_, NONE) => ()
                                 | (_, SOME (Ty.FromElab ty)) =>
                                     let val inst = if List.length p2 = List.length subArgs then substitute (p2, subArgs, ty) else ty
                                     in makeOrdHashCheck (stamp :: seen, inst) end
                                 | (_, SOME (Ty.Direct ty)) =>
                                     checkIrTy (stamp :: seen, p2, subArgs, ty)) cons
                | NONE =>
                    (case IntTable.find (Ty.realizations, stamp) of
                       SOME fcn => makeOrdHashCheck (stamp :: seen, applyFcn (fcn, subArgs))
                     | NONE => raise Unify "opaque type does not support _ordHash")
              end
        | Ty.Tuple fs => List.app (fn a => checkIrTy (seen, params, args, a)) fs
        | Ty.Arrow _ => raise Unify "function types do not support _ordHash"
        | Ty.ExnCon => raise Unify "exception type does not support _ordHash"
        | Ty.App (f, a) => (checkIrTy (seen, params, args, f); List.app (fn x => checkIrTy (seen, params, args, x)) a)
        | Ty.Forall (_, body) => checkIrTy (seen, params, args, body)
    in
      case prune t of
        TVar r =>
          (case !r of
             Unbound {id, level, kind, eq, ordHash} =>
               if ordHash then ()
               else
                 (case kind of
                    KOverload names =>
                      r := Unbound {id = id, level = level, kind = KOverload names, eq = eq, ordHash = true}
                  | KFlex (fields, _) =>
                      (r := Unbound {id = id, level = level, kind = kind, eq = eq, ordHash = true};
                       List.app (fn (_, a) => makeOrdHashCheck (seenStamps, a)) fields)
                  | KPolyRec {fields, ...} =>
                      (r := Unbound {id = id, level = level, kind = kind, eq = eq, ordHash = true};
                       List.app (fn (_, a) => makeOrdHashCheck (seenStamps, a)) fields)
                  | KPlain =>
                      r := Unbound {id = id, level = level, kind = kind, eq = eq, ordHash = true}
                  | KRigid n =>
                      raise Unify ("explicit type variable " ^ n ^ " does not support _ordHash"))
           | Bound _ => Error.bug "makeOrdHash: pruned variable is bound")
      | TCon (c, args) =>
          if List.exists (fn s => s = #stamp c) seenStamps then ()
          else if IntMap.member (!Types.orderTypes, #stamp c) orelse isBuiltinOrdHash c then ()
          else if isBadOrdHash c then
            raise Unify ("type " ^ toString (TCon (c, args)) ^ " does not support _ordHash")
          else if sameTycon (c, listTycon) orelse sameTycon (c, vectorTycon) then
            List.app (fn a => makeOrdHashCheck (seenStamps, a)) args
          else
            (case IntMap.find (!Ty.datatypes, #stamp c) of
               SOME {params, cons, ...} =>
                 let
                   val seen' = #stamp c :: seenStamps
                 in
                   Vector.app
                     (fn (_, NONE) => ()
                       | (_, SOME (Ty.FromElab argTy)) =>
                           let val instArg = if List.length params = List.length args then substitute (params, args, argTy) else argTy
                           in makeOrdHashCheck (seen', instArg) end
                       | (_, SOME (Ty.Direct irTy)) =>
                           checkIrTy (seen', params, args, irTy)) cons
                 end
             | NONE =>
                 (case IntTable.find (Ty.realizations, #stamp c) of
                    SOME fcn => makeOrdHashCheck (#stamp c :: seenStamps, applyFcn (fcn, args))
                  | NONE => raise Unify ("type " ^ toString (TCon (c, args)) ^ " does not support _ordHash")))
      | TRecord fields => List.app (fn (_, a) => makeOrdHashCheck (seenStamps, a)) fields
      | TRelation {fields, ...} => List.app (fn (_, a) => makeOrdHashCheck (seenStamps, a)) fields
      | TArrow _ => raise Unify "function types do not support _ordHash"
    end

  and makeOrdHash (t : ty) : unit = makeOrdHashCheck ([], t)

  (* Helpers for KPolyRec constraint merging and bidirectional solving. *)
  and mergePolyFields ([], f2) = f2
    | mergePolyFields ((l, a) :: rest, f2) =
      case List.find (fn (l2, _) => l2 = l) f2 of
        SOME (_, b) => (unify (a, b); mergePolyFields (rest, f2))
      | NONE => mergePolyFields (rest, sortFields ((l, a) :: f2))

  and checkDisjointAbsent (fields : (string * ty) list, absent : string list) : unit =
    List.app (fn (l, _) =>
                if List.exists (fn a => a = l) absent then
                  raise Unify ("conflicting constraints on record label '" ^ l ^ "'")
                else ()) fields

  and addAbsentToVar (v : ty, labels : string list) : unit =
    if List.null labels then ()
    else
      case prune v of
        TRecord fs =>
          List.app (fn l =>
                      if List.exists (fn (l', _) => l' = l) fs then
                        raise Unify ("duplicate label in record: '" ^ l ^ "'")
                      else ()) labels
      | TVar r =>
          (case !r of
             Unbound {id, level, kind = KPolyRec {fields, absent, ops, group}, eq, ordHash} =>
               let
                 val absent' = mergeLabels (absent, labels)
               in
                 checkDisjointAbsent (fields, absent');
                 r := Unbound {id = id, level = level,
                               kind = KPolyRec {fields = fields, absent = absent', ops = ops, group = group},
                               eq = eq, ordHash = ordHash}
               end
           | Unbound {kind = KPlain, ...} =>
               let val pr = freshPolyRec (levelOf r, [], sortLabels labels, [], false, false)
               in bindVar (r, pr) end
           | Unbound {kind = KFlex (fields, _), ...} =>
               let val pr = freshPolyRec (levelOf r, fields, sortLabels labels, [], false, false)
               in bindVar (r, pr) end
           | _ => ())
      | _ => raise Unify ("record type expected but found " ^ toString (prune v))

  and ensureFieldsOnVar (v : ty, fs : (string * ty) list) : unit =
    if List.null fs then ()
    else
      case prune v of
        TRecord fs2 =>
          List.app (fn (l, a) =>
                      case List.find (fn (l', _) => l' = l) fs2 of
                        SOME (_, b) => unify (a, b)
                      | NONE => raise Unify ("record has no field '" ^ l ^ "'")) fs
      | TVar r =>
          (case !r of
             Unbound {kind = KPolyRec _, ...} =>
               let val pr = freshPolyRec (levelOf r, fs, [], [], false, false)
               in bindVar (r, pr) end
           | Unbound {kind = KPlain, ...} =>
               let val pr = freshPolyRec (levelOf r, fs, [], [], false, false)
               in bindVar (r, pr) end
           | _ => ())
      | _ => raise Unify ("record type expected but found " ^ toString (prune v))

  and checkMergeDisjointOps (fs : (string * ty) list, ops : row_op list) : unit =
    let
      fun fieldsOfTy t =
        case prune t of
          TRecord f => f
        | TVar (ref (Unbound {kind = KPolyRec {fields, ...}, ...})) => fields
        | TVar (ref (Unbound {kind = KFlex (fields, _), ...})) => fields
        | _ => []
      fun checkDisj (f1, f2) =
        List.app (fn (l, _) =>
                    if List.exists (fn (l', _) => l' = l) f2 then
                      raise Unify ("record merge conflict: duplicate label '" ^ l ^ "'")
                    else ()) f1
    in
      List.app (fn RowMerge {right, ...} => checkDisj (fs, fieldsOfTy right)
                 | RevMergeRight {left, ...} => checkDisj (fs, fieldsOfTy left)
                 | _ => ()) ops
    end

  and propagatePolyOps (fs : (string * ty) list, ops : row_op list) : unit =
    let
      fun propagateOp opk =
        case opk of
          RowExt {label, fieldTy, out} =>
            if List.exists (fn (l, _) => l = label) fs then
              raise Unify ("duplicate label in record extension: '" ^ label ^ "'")
            else
              unify (prune out, TRecord (sortFields ((label, fieldTy) :: fs)))
        | RowRestrict {fields = rfs, out} =>
            let
              val () =
                List.app (fn (l, ft) =>
                            case List.find (fn (l', _) => l' = l) fs of
                              SOME (_, b) => unify (ft, b)
                            | NONE => raise Unify ("record has no field '" ^ l ^ "'")) rfs
              val drops = List.map #1 rfs
              val outFs = List.filter (fn (l, _) => not (List.exists (fn d => d = l) drops)) fs
            in
              unify (prune out, TRecord outFs)
            end
        | RowMerge {right, out} =>
            (case prune right of
               TRecord fs2 =>
                 let
                   val () =
                     List.app (fn (l, _) =>
                                 if List.exists (fn (l2, _) => l2 = l) fs2 then
                                   raise Unify ("record merge conflict: duplicate label '" ^ l ^ "'")
                                 else ()) fs
                 in
                   unify (prune out, TRecord (sortFields (fs @ fs2)))
                 end
             | TVar _ =>
                 (addAbsentToVar (right, List.map #1 fs);
                  case prune out of
                    TRecord fs3 =>
                      (List.app (fn (l, a) =>
                                   case List.find (fn (l3, _) => l3 = l) fs3 of
                                     SOME (_, b) => unify (a, b)
                                   | NONE => raise Unify ("record has no field '" ^ l ^ "'")) fs;
                       let val fs2 = List.filter (fn (l, _) => not (List.exists (fn (l1, _) => l1 = l) fs)) fs3
                       in unify (prune right, TRecord fs2) end)
                  | _ => ensureFieldsOnVar (out, fs))
             | bad => raise Unify ("record type expected in '++' but found " ^ toString bad))
        | RevExt {src, label, fieldTy} =>
            (case List.find (fn (l, _) => l = label) fs of
               SOME (_, b) =>
                 let
                   val () = unify (fieldTy, b)
                   val srcFs = List.filter (fn (l, _) => l <> label) fs
                 in
                   unify (prune src, TRecord srcFs)
                 end
             | NONE => raise Unify ("record has no field '" ^ label ^ "'"))
        | RevRestrict {src, fields = rfs} =>
            let
              val () =
                List.app (fn (l, _) =>
                            if List.exists (fn (l', _) => l' = l) fs then
                              raise Unify ("duplicate label '" ^ l ^ "'")
                            else ()) rfs
            in
              unify (prune src, TRecord (sortFields (rfs @ fs)))
            end
        | RevMergeRight {left, out} =>
            (case prune left of
               TRecord fs1 =>
                 let
                   val () =
                     List.app (fn (l, _) =>
                                 if List.exists (fn (l1, _) => l1 = l) fs1 then
                                   raise Unify ("record merge conflict: duplicate label '" ^ l ^ "'")
                                 else ()) fs
                 in
                   unify (prune out, TRecord (sortFields (fs1 @ fs)))
                 end
             | TVar _ =>
                 (addAbsentToVar (left, List.map #1 fs);
                  case prune out of
                    TRecord fs3 =>
                      (List.app (fn (l, a) =>
                                   case List.find (fn (l3, _) => l3 = l) fs3 of
                                     SOME (_, b) => unify (a, b)
                                   | NONE => raise Unify ("record has no field '" ^ l ^ "'")) fs;
                       let val fs1 = List.filter (fn (l, _) => not (List.exists (fn (l2, _) => l2 = l) fs)) fs3
                       in unify (prune left, TRecord fs1) end)
                  | _ => ensureFieldsOnVar (out, fs))
             | bad => raise Unify ("record type expected in '++' but found " ^ toString bad))
        | RevMergeOut {left, right} =>
            (case (prune left, prune right) of
               (TRecord fs1, _) =>
                 (List.app (fn (l, a) =>
                              case List.find (fn (l3, _) => l3 = l) fs of
                                SOME (_, b) => unify (a, b)
                              | NONE => raise Unify ("record has no field '" ^ l ^ "'")) fs1;
                  let val fs2 = List.filter (fn (l, _) => not (List.exists (fn (l1, _) => l1 = l) fs1)) fs
                  in unify (prune right, TRecord fs2) end)
             | (_, TRecord fs2) =>
                 (List.app (fn (l, a) =>
                              case List.find (fn (l3, _) => l3 = l) fs of
                                SOME (_, b) => unify (a, b)
                              | NONE => raise Unify ("record has no field '" ^ l ^ "'")) fs2;
                  let val fs1 = List.filter (fn (l, _) => not (List.exists (fn (l2, _) => l2 = l) fs2)) fs
                  in unify (prune left, TRecord fs1) end)
             | (TVar r1, TVar r2) =>
                 let
                   fun checkKnown (side, other) =
                     case !side of
                       Unbound {kind = KPolyRec {fields, ...}, ...} =>
                         (List.app (fn (l, a) =>
                                      case List.find (fn (l3, _) => l3 = l) fs of
                                        SOME (_, b) => unify (a, b)
                                      | NONE => raise Unify ("record has no field '" ^ l ^ "'")) fields;
                          addAbsentToVar (TVar other, List.map #1 fields))
                     | Unbound {kind = KFlex (fields, _), ...} =>
                         (List.app (fn (l, a) =>
                                      case List.find (fn (l3, _) => l3 = l) fs of
                                        SOME (_, b) => unify (a, b)
                                      | NONE => raise Unify ("record has no field '" ^ l ^ "'")) fields;
                          addAbsentToVar (TVar other, List.map #1 fields))
                     | _ => ()
                 in
                   checkKnown (r1, r2);
                   checkKnown (r2, r1)
                 end
             | _ => raise Unify "record type expected in '++'")
    in
      List.app propagateOp ops
    end

  (* Bind unbound variable r to t, respecting its kind and attributes. *)
  and bindVar (r : tvar ref, t : ty) : unit =
    case !r of
      Bound _ => Error.bug "bindVar on bound variable"
    | Unbound {id, level, kind, eq, ordHash} =>
      (if eq then makeEq t else ();
       if ordHash then makeOrdHash t else ();
       case kind of
         KPlain => (occursAdjust (r, level, t); r := Bound t)
       | KRigid n =>
           (case t of
              TVar r2 => (case !r2 of
                            Unbound {kind = KPlain, ...} => bindVar (r2, TVar r)
                          | _ => raise Unify ("the explicit type variable " ^ n ^ " cannot be instantiated"))
            | _ => raise Unify ("the explicit type variable " ^ n ^ " cannot be instantiated to " ^ toString t))
       | KOverload names =>
           (case t of
              TVar r2 =>
                (case !r2 of
                   Unbound {kind = KPlain, ...} => bindVar (r2, TVar r)
                 | Unbound {id = id2, level = level2, kind = KOverload names2, eq = eq2, ordHash = oh2} =>
                     let
                       val common = List.filter (fn n => List.exists (fn m => m = n) names2) names
                     in
                       (* a variable of one kind reads like its default type,
                          whether a constant or an operator made it; one of
                          several kinds stands for an operator *)
                       case (common, names, names2) of
                         ([], [k1], [k2]) => raise Unify ("type constructor mismatch: " ^ k1 ^ " vs " ^ k2)
                       | ([], [k], _) => raise Unify ("overloaded operator not defined at type " ^ k)
                       | ([], _, [k]) => raise Unify ("overloaded operator not defined at type " ^ k)
                       | ([], _, _) =>
                           raise Unify ("no common type for overloaded operators (" ^
                                        String.concatWith "/" names ^ " vs " ^ String.concatWith "/" names2 ^ ")")
                       | _ =>
                         (r2 := Unbound {id = id2, level = Int.min (level, level2), kind = KOverload common,
                                         eq = eq orelse eq2, ordHash = ordHash orelse oh2};
                          r := Bound (TVar r2))
                     end
                 | Unbound {kind = KFlex _, ...} => raise Unify "overloaded operator applied to a record"
                 | Unbound {kind = KPolyRec _, ...} => raise Unify "overloaded operator applied to a record"
                 | Unbound {kind = KRigid n, ...} => raise Unify ("overloaded operator used at the explicit type variable " ^ n)
                 | Bound _ => Error.bug "bindVar: pruned variable is bound")
            | TCon (c, []) =>
                let
                  (* one admissible kind: the variable stands for a constant or
                     for operands of that kind, and reads like its default type *)
                  fun mismatch () =
                    case names of
                      [kind] => raise Unify ("type constructor mismatch: " ^ kind ^ " vs " ^ #name c)
                    | _ => raise Unify ("overloaded operator not defined at type " ^ toString t)
                in
                  case Overload.kindOf c of
                    SOME kind => if List.exists (fn n => n = kind) names then r := Bound t else mismatch ()
                  | NONE => mismatch ()
                end
            | _ => raise Unify ("overloaded operator used at type " ^ toString t))
       | KFlex (fields, group) =>
           (case t of
              TVar r2 =>
                (case !r2 of
                   Unbound {kind = KPlain, ...} => bindVar (r2, TVar r)
                 | Unbound {id = id2, level = level2, kind = KFlex (fields2, group2), eq = eq2, ordHash = oh2} =>
                     let
                       val merged = mergePolyFields (fields, fields2)
                       val lvl = Int.min (level, level2)
                       val members = !group @ (if group = group2 then [] else !group2)
                       val group3 : flexgroup = ref members
                       val r3 = freshFlexIn (lvl, merged, eq orelse eq2, group3)
                       val () =
                         if ordHash orelse oh2 then
                           (case r3 of
                              TVar rr =>
                                (case !rr of
                                   Unbound {id, level, kind, eq, ...} =>
                                     rr := Unbound {id = id, level = level, kind = kind, eq = eq, ordHash = true}
                                 | _ => ())
                            | _ => ())
                         else ()
                     in
                       List.app (fn (_, a) => occursAdjust (r, lvl, a)) merged;
                       r := Bound r3; r2 := Bound r3;
                       (* redirect the other members to the merged group *)
                       List.app (fn m =>
                                    case !m of
                                      Unbound {id, level, kind = KFlex (fs, _), eq, ordHash = oh} =>
                                        m := Unbound {id = id, level = level, kind = KFlex (fs, group3), eq = eq, ordHash = oh}
                                    | Unbound {id, level, kind = KPolyRec {fields = fs, absent = ab, ops = os, ...}, eq, ordHash = oh} =>
                                        m := Unbound {id = id, level = level,
                                                      kind = KPolyRec {fields = fs, absent = ab, ops = os, group = group3},
                                                      eq = eq, ordHash = oh}
                                    | _ => ()) members
                     end
                 | Unbound {kind = KPolyRec _, ...} => bindVar (r2, TVar r)
                 | Unbound {kind = KOverload _, ...} => raise Unify "record used with an overloaded operator"
                 | Unbound {kind = KRigid n, ...} => raise Unify ("record type expected but found the explicit type variable " ^ n)
                 | Bound _ => Error.bug "bindVar: pruned variable is bound")
            | TRecord fields2 =>
                (List.app (fn (l, a) =>
                             case List.find (fn (l2, _) => l2 = l) fields2 of
                               SOME (_, b) => unify (a, b)
                             | NONE => raise Unify ("record has no field '" ^ l ^ "'")) fields;
                 occursAdjust (r, level, t);
                 r := Bound t;
                 (* the other variables of the group now know their labels too *)
                 List.app (fn m =>
                              let
                                val mfs =
                                  case !m of
                                    Unbound {level = lm, kind = KFlex (fs, _), ...} => SOME (lm, fs)
                                  | Unbound {level = lm, kind = KPolyRec {fields = fs, ...}, ...} => SOME (lm, fs)
                                  | _ => NONE
                              in
                                case mfs of
                                  SOME (lm, fs) =>
                                    let
                                      val record =
                                        TRecord (List.map (fn (l, _) =>
                                                              case List.find (fn (l', _) => l' = l) fs of
                                                                SOME (_, a) => (l, a)
                                                              | NONE => (l, freshTvar (lm, KPlain, false))) fields2)
                                    in bindVar (m, record) end
                                | NONE => ()
                              end) (!group))
            | _ => raise Unify ("record type expected but found " ^ toString t))
       | KPolyRec {fields, absent, ops, group} =>
           (case t of
              TVar r2 =>
                (case !r2 of
                   Unbound {kind = KPlain, ...} => bindVar (r2, TVar r)
                 | Unbound {level = level2, kind = KFlex (fields2, group2), eq = eq2, ordHash = oh2, ...} =>
                     let
                       val merged = mergePolyFields (fields, fields2)
                       val lvl = Int.min (level, level2)
                       val () = checkDisjointAbsent (merged, absent)
                       val () = checkMergeDisjointOps (merged, ops)
                       val members = !group @ (if group = group2 then [] else !group2)
                       val group3 : flexgroup = ref members
                       val r3 = freshPolyRecIn (lvl, merged, absent, ops, eq orelse eq2, ordHash orelse oh2, group3)
                     in
                       List.app (fn (_, a) => occursAdjust (r, lvl, a)) merged;
                       r := Bound r3; r2 := Bound r3;
                       List.app (fn m =>
                                    case !m of
                                      Unbound {id, level, kind = KPolyRec {fields = fs, absent = ab, ops = os, ...}, eq, ordHash = oh} =>
                                        m := Unbound {id = id, level = level,
                                                      kind = KPolyRec {fields = fs, absent = ab, ops = os, group = group3},
                                                      eq = eq, ordHash = oh}
                                    | Unbound {id, level, kind = KFlex (fs, _), eq, ordHash = oh} =>
                                        m := Unbound {id = id, level = level, kind = KFlex (fs, group3), eq = eq, ordHash = oh}
                                    | _ => ()) members
                     end
                 | Unbound {level = level2, kind = KPolyRec {fields = f2, absent = a2, ops = o2, group = g2}, eq = eq2, ordHash = oh2, ...} =>
                     let
                       val merged = mergePolyFields (fields, f2)
                       val absent3 = mergeLabels (absent, a2)
                       val () = checkDisjointAbsent (merged, absent3)
                       val ops3 = ops @ o2
                       val () = checkMergeDisjointOps (merged, ops3)
                       val lvl = Int.min (level, level2)
                       val members = !group @ (if group = g2 then [] else !g2)
                       val group3 : flexgroup = ref members
                       val r3 = freshPolyRecIn (lvl, merged, absent3, ops3, eq orelse eq2, ordHash orelse oh2, group3)
                     in
                       List.app (fn (_, a) => occursAdjust (r, lvl, a)) merged;
                       r := Bound r3; r2 := Bound r3;
                       List.app (fn m =>
                                    case !m of
                                      Unbound {id, level, kind = KPolyRec {fields = fs, absent = ab, ops = os, ...}, eq, ordHash = oh} =>
                                        m := Unbound {id = id, level = level,
                                                      kind = KPolyRec {fields = fs, absent = ab, ops = os, group = group3},
                                                      eq = eq, ordHash = oh}
                                    | Unbound {id, level, kind = KFlex (fs, _), eq, ordHash = oh} =>
                                        m := Unbound {id = id, level = level, kind = KFlex (fs, group3), eq = eq, ordHash = oh}
                                    | _ => ()) members
                     end
                 | Unbound {kind = KOverload _, ...} => raise Unify "record used with an overloaded operator"
                 | Unbound {kind = KRigid n, ...} => raise Unify ("record type expected but found the explicit type variable " ^ n)
                 | Bound _ => Error.bug "bindVar: pruned variable is bound")
            | TRecord fields2 =>
                (List.app (fn l =>
                             if List.exists (fn (l2, _) => l2 = l) fields2 then
                               raise Unify ("duplicate label in record: '" ^ l ^ "'")
                             else ()) absent;
                 List.app (fn (l, a) =>
                             case List.find (fn (l2, _) => l2 = l) fields2 of
                               SOME (_, b) => unify (a, b)
                             | NONE => raise Unify ("record has no field '" ^ l ^ "'")) fields;
                 occursAdjust (r, level, t);
                 r := Bound t;
                 List.app (fn m =>
                              if m = r then ()
                              else
                                let
                                  val mfs =
                                    case !m of
                                      Unbound {level = lm, kind = KPolyRec {fields = fs, ...}, ...} => SOME (lm, fs)
                                    | Unbound {level = lm, kind = KFlex (fs, _), ...} => SOME (lm, fs)
                                    | _ => NONE
                                in
                                  case mfs of
                                    SOME (lm, fs) =>
                                      let
                                        val record =
                                          TRecord (List.map (fn (l, _) =>
                                                                case List.find (fn (l', _) => l' = l) fs of
                                                                  SOME (_, a) => (l, a)
                                                                | NONE => (l, freshTvar (lm, KPlain, false))) fields2)
                                      in bindVar (m, record) end
                                  | NONE => ()
                                end) (!group);
                 propagatePolyOps (fields2, ops))
            | _ => raise Unify ("record type expected but found " ^ toString t)))

  (* Value restriction: keep variables monomorphic by lowering them to `level`. *)
  fun lowerLevels (level : int, t : ty) : unit =
    let val seen : tvar ref list ref = ref []
    in lowerLevelsWith (seen, level, t) end

  (* Mark variables above `level` as generic (let-polymorphism). Overloaded
     variables are never generalized. Flexible/polymorphic record variables are
     traversed with cycle protection so bidirectional row_op graphs never loop. *)
  fun generalizeWith (note : tvar ref -> unit) (level : int, t : ty) : unit =
    let
      val seen : tvar ref list ref = ref []
      fun mark (r, l, v) = (r := v; if l = genericLevel then () else note r)
      fun go t =
        case prune t of
          TVar r =>
            if List.exists (fn r' => r' = r) (!seen) then ()
            else
              (seen := r :: !seen;
               case !r of
                 Unbound {id, level = l, kind = KPlain, eq, ordHash} =>
                   if l > level then mark (r, l, Unbound {id = id, level = genericLevel, kind = KPlain, eq = eq, ordHash = ordHash}) else ()
               | Unbound {id, level = l, kind = kind as KRigid _, eq, ordHash} =>
                   if l > level then mark (r, l, Unbound {id = id, level = genericLevel, kind = kind, eq = eq, ordHash = ordHash}) else ()
               | Unbound {id, level = l, kind = kind as KFlex (fields, _), eq, ordHash} =>
                   if l > level then
                     (mark (r, l, Unbound {id = id, level = genericLevel, kind = kind, eq = eq, ordHash = ordHash});
                      List.app (fn (_, a) => go a) fields)
                   else ()
               | Unbound {id, level = l, kind = kind as KPolyRec {fields, ops, ...}, eq, ordHash} =>
                   if l > level then
                     (mark (r, l, Unbound {id = id, level = genericLevel, kind = kind, eq = eq, ordHash = ordHash});
                      List.app (fn (_, a) => go a) fields;
                      List.app (fn RowExt {fieldTy, out, ...} => (go fieldTy; go out)
                                 | RowRestrict {fields = rfs, out} => (List.app (fn (_, a) => go a) rfs; go out)
                                 | RowMerge {right, out} => (go right; go out)
                                 | RevExt {src, fieldTy, ...} => (go src; go fieldTy)
                                 | RevRestrict {src, fields = rfs} => (go src; List.app (fn (_, a) => go a) rfs)
                                 | RevMergeRight {left, out} => (go left; go out)
                                 | RevMergeOut {left, right} => (go left; go right)) ops)
                   else ()
               | _ => ())
        | TCon (_, args) => List.app go args
        | TRecord fields => List.app (fn (_, a) => go a) fields
        | TRelation {fields, ...} => List.app (fn (_, a) => go a) fields
        | TArrow (a, b) => (go a; go b)
    in go t end
  fun generalize (level : int, t : ty) : unit = generalizeWith (fn _ => ()) (level, t)

  (* Copy a scheme replacing generic variables with fresh ones at `level`,
     returning the instantiated type and the full substitution map (id -> ty). *)
  fun instantiateWithMap (level : int, scheme : scheme) : ty * (int * ty) list =
    let
      val memo : (int * ty) list ref = ref []
      fun copy t =
        case prune t of
          t as TVar r =>
            (case !r of
               Unbound {id, level = l, kind, eq, ordHash} =>
                 if l = genericLevel then
                   (case List.find (fn (i, _) => i = id) (!memo) of
                      SOME (_, t') => t'
                    | NONE =>
                      (case kind of
                         KRigid _ =>
                           let val t' = freshTvarFull (level, KPlain, eq, ordHash)
                           in memo := (id, t') :: !memo; t' end
                       | KFlex (fields, group) =>
                           let
                             val t' = freshFlexIn (level, [], eq, group)
                             val () =
                               if ordHash then
                                 (case t' of
                                    TVar r' =>
                                      (case !r' of
                                         Unbound {id = id', level = lv', kind = k', eq = eq', ...} =>
                                           r' := Unbound {id = id', level = lv', kind = k', eq = eq', ordHash = true}
                                       | _ => ())
                                  | _ => ())
                               else ()
                             val () = memo := (id, t') :: !memo
                             val fields' = List.map (fn (l, a) => (l, copy a)) fields
                             val () =
                               case t' of
                                 TVar r' =>
                                   (case !r' of
                                      Unbound {id = id', level = lv', eq = eq', ordHash = oh', ...} =>
                                        r' := Unbound {id = id', level = lv', kind = KFlex (fields', group), eq = eq', ordHash = oh'}
                                    | _ => ();
                                    (!flexHook) r')
                               | _ => ()
                           in t' end
                       | KPolyRec {fields, absent, ops, ...} =>
                           let
                             val group' : flexgroup = ref []
                             val t' = freshPolyRecIn (level, [], absent, [], eq, ordHash, group')
                             val () = memo := (id, t') :: !memo
                             val fields' = List.map (fn (l, a) => (l, copy a)) fields
                             fun copyOp opk =
                               case opk of
                                 RowExt {label, fieldTy, out} =>
                                   RowExt {label = label, fieldTy = copy fieldTy, out = copy out}
                               | RowRestrict {fields = rfs, out} =>
                                   RowRestrict {fields = List.map (fn (l, a) => (l, copy a)) rfs, out = copy out}
                               | RowMerge {right, out} =>
                                   RowMerge {right = copy right, out = copy out}
                               | RevExt {src, label, fieldTy} =>
                                   RevExt {src = copy src, label = label, fieldTy = copy fieldTy}
                               | RevRestrict {src, fields = rfs} =>
                                   RevRestrict {src = copy src, fields = List.map (fn (l, a) => (l, copy a)) rfs}
                               | RevMergeRight {left, out} =>
                                   RevMergeRight {left = copy left, out = copy out}
                               | RevMergeOut {left, right} =>
                                   RevMergeOut {left = copy left, right = copy right}
                             val ops' = List.map copyOp ops
                             val () =
                               case t' of
                                 TVar r' =>
                                   (case !r' of
                                      Unbound {id = id', level = lv', eq = eq', ordHash = oh', ...} =>
                                        r' := Unbound {id = id', level = lv',
                                                       kind = KPolyRec {fields = fields', absent = absent, ops = ops', group = group'},
                                                       eq = eq', ordHash = oh'}
                                    | _ => ())
                               | _ => ()
                           in t' end
                       | k =>
                           let val t' = freshTvarFull (level, k, eq, ordHash)
                           in memo := (id, t') :: !memo; t' end))
                 else t
             | Bound _ => Error.bug "instantiate: pruned variable is bound")
        | TCon (c, args) => TCon (c, List.map copy args)
        | TRecord fields => TRecord (List.map (fn (l, a) => (l, copy a)) fields)
        | TRelation {fields, fds} => TRelation {fields = List.map (fn (l, a) => (l, copy a)) fields, fds = fds}
        | TArrow (a, b) => TArrow (copy a, copy b)
    in (copy scheme, List.rev (!memo)) end

  fun instantiate (level : int, scheme : scheme) : ty = #1 (instantiateWithMap (level, scheme))
end
