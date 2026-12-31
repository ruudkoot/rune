(* Unification, generalization and instantiation. *)
structure Unify =
struct
  open Types

  exception Unify of string
  (* two type names that are not one, which the message's printer tells apart *)
  exception Tycons of tycon * tycon
  (* the reason either gives *)
  fun reasonWith (p : printer) e =
    case e of
      Unify reason => reason
    | Tycons (c1, c2) =>
        let val n1 = tyconNameWith p c1 in "type constructor mismatch: " ^ n1 ^ " vs " ^ tyconNameWith p c2 end
    | _ => Error.bug "reasonWith: no unification failed"

  fun kindName KPlain = "type variable"
    | kindName (KRigid n) = "explicit type variable " ^ n
    | kindName (KOverload names) = "overloaded operator type (" ^ String.concatWith "/" names ^ ")"
    | kindName (KFlex _) = "flexible record type"

  (* Flexible record variables created by instantiation are reported here so
     that the elaborator can check that they get resolved. *)
  val flexHook : (tvar ref -> unit) ref = ref (fn _ => ())
  val () = CompilerState.cellRoot ("Unify.flexHook", flexHook)

  (* While a let that declares type names is elaborated: the variables made
     before it (their numbers under below) that are bound in it. A type of
     its context comes to mention one of its names through one of those
     alone. *)
  val outer : {below : int, bound : (int * tvar ref) list} option ref = ref NONE
  val () = CompilerState.cellRoot ("Unify.outer", outer)
  fun bind (r : tvar ref, t : ty) : unit =
    ((case (!outer, !r) of
        (SOME {below, bound}, Unbound {id, ...}) =>
          if id < below then outer := SOME {below = below, bound = (id, r) :: bound} else ()
      | _ => ());
     r := Bound t)
  (* f (), and those variables; those of them that were made before the let
     around it too, if there is one, are among that let's *)
  fun bindingOuter (f : unit -> 'a) : 'a * tvar ref list =
    let
      val saved = !outer
      val () = outer := SOME {below = !tvarCounter, bound = []}
      fun ended () =
        let
          val mine = case !outer of SOME {bound, ...} => bound | NONE => Error.bug "bindingOuter: no let is open"
        in
          outer := (case saved of
                      SOME {below, bound} => SOME {below = below, bound = List.filter (fn (id, _) => id < below) mine @ bound}
                    | NONE => NONE);
          List.map #2 mine
        end
      val x = f () handle e => (ignore (ended ()); raise e)
    in (x, ended ()) end

  (* Occurs check and level adjustment before binding variable r (at level lvl) to t. *)
  fun occursAdjust (r : tvar ref, lvl : int, t : ty) : unit =
    case prune t of
      TVar r' =>
        if r = r' then raise Unify "circular type"
        else
          (case !r' of
             Unbound {id, level, kind, eq} =>
               (if level > lvl then r' := Unbound {id = id, level = lvl, kind = kind, eq = eq} else ();
                case kind of
                  KFlex (fields, _) => List.app (fn (_, t) => occursAdjust (r, lvl, t)) fields
                | _ => ())
           | Bound _ => ())
    | TCon (_, args) => List.app (fn a => occursAdjust (r, lvl, a)) args
    | TRecord fields => List.app (fn (_, a) => occursAdjust (r, lvl, a)) fields
    | TArrow (a, b) => (occursAdjust (r, lvl, a); occursAdjust (r, lvl, b))

  fun levelOf (r : tvar ref) = case !r of Unbound {level, ...} => level | Bound _ => genericLevel

  fun unify (t1 : ty, t2 : ty) : unit =
    let
      val () = if !ElabStats.on then ElabStats.count ElabStats.Unifies else ()
      val t1 = prune t1
      val t2 = prune t2
      fun isRigid r = case !r of Unbound {kind = KRigid _, ...} => true | _ => false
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
          if sameTycon (c1, c2) then ListPair.app unify (a1, a2)
          else raise Tycons (c1, c2)
      | (TRecord f1, TRecord f2) =>
          let
            fun go ([], []) = ()
              | go ((l1, a) :: r1, (l2, b) :: r2) =
                if l1 = l2 then (unify (a, b); go (r1, r2))
                else raise Unify ("record label mismatch: " ^ l1 ^ " vs " ^ l2)
              | go _ = raise Unify "records have different numbers of fields"
          in go (f1, f2) end
      | (TArrow (a1, b1), TArrow (a2, b2)) => (unify (a1, a2); unify (b1, b2))
      | _ => raise Unify "type mismatch"
    end

  (* Equality attribute (Section 4.4): make t admit equality by marking its
     variables, and reject types that cannot. *)
  and makeEq (t : ty) : unit =
    case prune t of
      TVar r =>
        (case !r of
           Unbound {id, level, kind, eq} =>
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
                     | names' => r := Unbound {id = id, level = level, kind = KOverload names', eq = true})
                | KFlex (fields, _) =>
                    (r := Unbound {id = id, level = level, kind = kind, eq = true};
                     List.app (fn (_, a) => makeEq a) fields)
                | KPlain => r := Unbound {id = id, level = level, kind = kind, eq = true}
                | KRigid n => raise Unify ("the explicit type variable " ^ n ^ " does not admit equality"))
         | Bound _ => Error.bug "makeEq: pruned variable is bound")
    | TCon (c, args) =>
        if sameTycon (c, refTycon) orelse sameTycon (c, arrayTycon) then ()
        else if not (#eq c) then raise Unify ("type " ^ toString (TCon (c, args)) ^ " does not admit equality")
        else List.app makeEq args
    | TRecord fields => List.app (fn (_, a) => makeEq a) fields
    | TArrow _ => raise Unify "function types do not admit equality"

  (* Bind unbound variable r to t, respecting its kind and equality attribute. *)
  and bindVar (r : tvar ref, t : ty) : unit =
    case !r of
      Bound _ => Error.bug "bindVar on bound variable"
    | Unbound {id, level, kind, eq} =>
      (if eq then makeEq t else ();
       case kind of
         KPlain => (occursAdjust (r, level, t); bind (r, t))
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
                 | Unbound {id = id2, level = level2, kind = KOverload names2, eq = eq2} =>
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
                         (r2 := Unbound {id = id2, level = Int.min (level, level2), kind = KOverload common, eq = eq orelse eq2};
                          bind (r, TVar r2))
                     end
                 | Unbound {kind = KFlex _, ...} => raise Unify "overloaded operator applied to a record"
                 | Unbound {kind = KRigid n, ...} => raise Unify ("overloaded operator used at the explicit type variable " ^ n)
                 | Bound _ => Error.bug "bindVar: pruned variable is bound")
            | TCon (c, []) =>
                let
                  (* one admissible kind: the variable stands for a constant or
                     for operands of that kind, and reads like its default type *)
                  fun mismatch () =
                    case names of
                      [kind] => raise Unify ("type constructor mismatch: " ^ kind ^ " vs " ^ tyconName c)
                    | _ => raise Unify ("overloaded operator not defined at type " ^ toString t)
                in
                  case Overload.kindOf c of
                    SOME kind => if List.exists (fn n => n = kind) names then bind (r, t) else mismatch ()
                  | NONE => mismatch ()
                end
            | _ => raise Unify ("overloaded operator used at type " ^ toString t))
       | KFlex (fields, _) =>
           (* the fields the two have in common first; to unify those may
              itself determine either record, or give it another group,
              where a field's type is a record of its group: then the two
              are unified as what they have become *)
           (case t of
              TVar r2 =>
                (case !r2 of
                   Unbound {kind = KPlain, ...} => bindVar (r2, TVar r)
                 | Unbound {kind = KFlex (fields2, _), ...} =>
                     (List.app (fn (l, a) =>
                                  case List.find (fn (l2, _) => l2 = l) fields2 of
                                    SOME (_, b) => unify (a, b)
                                  | NONE => ()) fields;
                      case (!r, !r2) of
                        (Unbound {level, kind = KFlex (_, group), eq, ...},
                         Unbound {level = level2, kind = KFlex (_, group2), eq = eq2, ...}) =>
                          let
                            (* the fields of both; the two groups become one *)
                            val merged =
                              List.foldl (fn ((l, a), fs) => if List.exists (fn (l2, _) => l2 = l) fields2 then fs else sortFields ((l, a) :: fs))
                                         fields2 fields
                            val lvl = Int.min (level, level2)
                            val members = !group @ (if group = group2 then [] else !group2)
                            val group3 : flexgroup = ref members
                            val r3 = freshFlexIn (lvl, merged, eq orelse eq2, group3)
                          in
                            List.app (fn (_, a) => (occursAdjust (r, lvl, a); occursAdjust (r2, lvl, a))) merged;
                            bind (r, r3); bind (r2, r3);
                            (* redirect the other members to the merged group *)
                            List.app (fn m =>
                                         case !m of
                                           Unbound {id, level, kind = KFlex (fs, _), eq} =>
                                             m := Unbound {id = id, level = level, kind = KFlex (fs, group3), eq = eq}
                                         | _ => ()) members
                          end
                      | _ => unify (TVar r, t))
                 | Unbound {kind = KOverload _, ...} => raise Unify "record used with an overloaded operator"
                 | Unbound {kind = KRigid n, ...} => raise Unify ("record type expected but found the explicit type variable " ^ n)
                 | Bound _ => Error.bug "bindVar: pruned variable is bound")
            | TRecord fields2 =>
                (List.app (fn (l, a) =>
                             case List.find (fn (l2, _) => l2 = l) fields2 of
                               SOME (_, b) => unify (a, b)
                             | NONE => raise Unify ("record has no field '" ^ l ^ "'")) fields;
                 case !r of
                   Unbound {level, kind = KFlex (_, group), eq, ...} =>
                     (if eq then makeEq t else ();
                      occursAdjust (r, level, t);
                      bind (r, t);
                      (* the other variables of the group now know their labels too *)
                      List.app (fn m =>
                                   case !m of
                                     Unbound {level = lm, kind = KFlex (fs, _), ...} =>
                                       let
                                         val record =
                                           TRecord (List.map (fn (l, _) =>
                                                                 case List.find (fn (l', _) => l' = l) fs of
                                                                   SOME (_, a) => (l, a)
                                                                 | NONE => (l, freshTvar (lm, KPlain, false))) fields2)
                                       in bindVar (m, record) end
                                   | _ => ()) (!group))
                 | _ => unify (TVar r, t))
            | _ => raise Unify ("record type expected but found " ^ toString t)))

  (* Value restriction: keep variables monomorphic by lowering them to `level`. *)
  fun lowerLevels (level : int, t : ty) : unit =
    case prune t of
      TVar r =>
        (case !r of
           Unbound {id, level = l, kind, eq} =>
             (if l > level andalso l <> genericLevel then r := Unbound {id = id, level = level, kind = kind, eq = eq} else ();
              case kind of
                KFlex (fields, _) => List.app (fn (_, a) => lowerLevels (level, a)) fields
              | _ => ())
         | _ => ())
    | TCon (_, args) => List.app (fn a => lowerLevels (level, a)) args
    | TRecord fields => List.app (fn (_, a) => lowerLevels (level, a)) fields
    | TArrow (a, b) => (lowerLevels (level, a); lowerLevels (level, b))

  (* Mark variables above `level` as generic (let-polymorphism). Overloaded
     variables are never generalized. A flexible record variable is, together
     with its field types; its instances stay linked to it through the group,
     so the record's labels are shared by all uses once determined. *)
  (* note is given each variable as it is marked generic, once (a variable
     already generic, met again, is not given again): what a binding
     generalised, which the elaborator records (Witness) *)
  fun generalizeWith (note : tvar ref -> unit) (level : int, t : ty) : unit =
    let
      fun mark (r, l, v) = (r := v; if l = genericLevel then () else note r)
      fun go t =
        case prune t of
          TVar r =>
            (case !r of
               Unbound {id, level = l, kind = KPlain, eq} =>
                 if l > level then mark (r, l, Unbound {id = id, level = genericLevel, kind = KPlain, eq = eq}) else ()
             | Unbound {id, level = l, kind = kind as KRigid _, eq} =>
                 if l > level then mark (r, l, Unbound {id = id, level = genericLevel, kind = kind, eq = eq}) else ()
             | Unbound {id, level = l, kind = kind as KFlex (fields, _), eq} =>
                 (* once: records may share their fields' types *)
                 if l > level andalso l <> genericLevel then
                   (mark (r, l, Unbound {id = id, level = genericLevel, kind = kind, eq = eq});
                    List.app (fn (_, a) => go a) fields)
                 else ()
             | _ => ())
        | TCon (_, args) => List.app go args
        | TRecord fields => List.app (fn (_, a) => go a) fields
        | TArrow (a, b) => (go a; go b)
    in go t end
  fun generalize (level : int, t : ty) : unit = generalizeWith (fn _ => ()) (level, t)

  (* Copy a scheme replacing generic variables with fresh ones at `level`. *)
  fun instantiate (level : int, scheme : scheme) : ty =
    let
      val memo : (int * ty) list ref = ref []
      fun copy t =
        case prune t of
          t as TVar r =>
            (case !r of
               Unbound {id, level = l, kind, eq} =>
                 if l = genericLevel then
                   (case List.find (fn (i, _) => i = id) (!memo) of
                      SOME (_, t') => t'
                    | NONE =>
                      let
                        val t' =
                          case kind of
                            KRigid _ => freshTvar (level, KPlain, eq)
                          | KFlex (fields, group) =>
                              let val t' = freshFlexIn (level, List.map (fn (l, a) => (l, copy a)) fields, eq, group)
                              in (case t' of TVar r' => (!flexHook) r' | _ => ()); t' end
                          | k => freshTvar (level, k, eq)
                      in memo := (id, t') :: !memo; t' end)
                 else t
             | Bound _ => Error.bug "instantiate: pruned variable is bound")
        | TCon (c, args) => TCon (c, List.map copy args)
        | TRecord fields => TRecord (List.map (fn (l, a) => (l, copy a)) fields)
        | TArrow (a, b) => TArrow (copy a, copy b)
    in copy scheme end
end
