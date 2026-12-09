(* First-order and AC-modulo term rewriting systems (TRS), verifiable rewrite
   proof chains, critical pairs, and Newman local-confluence checks
   (docs/plans/lib/logic.md, M7). *)

(* Implements: REWRITE *)
structure Rewrite :> REWRITE =
struct
  type rule = {name : string, lhs : Term.t, rhs : Term.t}

  type trs = {sign : Signature.t, rules : rule list}

  type rewrite_step = {
    ruleName : string,
    pos : Term.pos,
    subst : Term.subst,
    moduloAc : bool,
    result : Term.t
  }

  type rewrite_proof = {
    start : Term.t,
    steps : rewrite_step list,
    finish : Term.t
  }

  datatype strategy =
      Innermost
    | Outermost

  type critical_pair = {
    outerRule : string,
    innerRule : string,
    pos : Term.pos,
    peak : Term.t,
    left : Term.t,
    right : Term.t
  }

  type rewrite_budget = {maxSteps : int, maxTermNodes : int}

  val defaultBudget : rewrite_budget = {
    maxSteps = 10000,
    maxTermNodes = 50000
  }

  (* ---- Internal Persistent AVL Map ---- *)

  datatype ('k, 'v) avl =
      Empty
    | Node of int * ('k, 'v) avl * 'k * 'v * ('k, 'v) avl

  fun avlHeight Empty = 0
    | avlHeight (Node (h, _, _, _, _)) = h

  fun avlMk (l, k, v, r) =
    let
      val hl = avlHeight l
      val hr = avlHeight r
    in
      Node (1 + (if hl >= hr then hl else hr), l, k, v, r)
    end

  fun avlBalance (l, k, v, r) =
    let
      val hl = avlHeight l
      val hr = avlHeight r
    in
      if hl > hr + 1 then
        (case l of
           Node (_, ll, lk, lv, lr) =>
             if avlHeight ll >= avlHeight lr then
               avlMk (ll, lk, lv, avlMk (lr, k, v, r))
             else
               (case lr of
                  Node (_, lrl, lrk, lrv, lrr) =>
                    avlMk (avlMk (ll, lk, lv, lrl), lrk, lrv, avlMk (lrr, k, v, r))
                | Empty => avlMk (l, k, v, r))
         | Empty => avlMk (l, k, v, r))
      else if hr > hl + 1 then
        (case r of
           Node (_, rl, rk, rv, rr) =>
             if avlHeight rr >= avlHeight rl then
               avlMk (avlMk (l, k, v, rl), rk, rv, rr)
             else
               (case rl of
                  Node (_, rll, rlk, rlv, rlr) =>
                    avlMk (avlMk (l, k, v, rll), rlk, rlv, avlMk (rlr, rk, rv, rr))
                | Empty => avlMk (l, k, v, r))
         | Empty => avlMk (l, k, v, r))
      else
        avlMk (l, k, v, r)
    end

  fun avlLookup (cmp : 'k * 'k -> order) (tree : ('k, 'v) avl, key : 'k) : 'v option =
    case tree of
      Empty => NONE
    | Node (_, l, k, v, r) =>
        (case cmp (key, k) of
           LESS => avlLookup cmp (l, key)
         | GREATER => avlLookup cmp (r, key)
         | EQUAL => SOME v)

  fun avlMem (cmp : 'k * 'k -> order) (tree : ('k, 'v) avl, key : 'k) : bool =
    Option.isSome (avlLookup cmp (tree, key))

  fun avlInsert (cmp : 'k * 'k -> order) (tree : ('k, 'v) avl, key : 'k, value : 'v) : ('k, 'v) avl =
    case tree of
      Empty => Node (1, Empty, key, value, Empty)
    | Node (h, l, k, v, r) =>
        (case cmp (key, k) of
           LESS => avlBalance (avlInsert cmp (l, key, value), k, v, r)
         | GREATER => avlBalance (l, k, v, avlInsert cmp (r, key, value))
         | EQUAL => Node (h, l, key, value, r))

  fun avlFoldr (f : 'k * 'v * 'a -> 'a) (acc : 'a) (tree : ('k, 'v) avl) : 'a =
    case tree of
      Empty => acc
    | Node (_, l, k, v, r) =>
        let
          val accR = avlFoldr f acc r
          val accM = f (k, v, accR)
        in
          avlFoldr f accM l
        end

  (* ---- Small Generic Helpers ---- *)

  fun mergeSort (cmp : 'a * 'a -> order) (xs : 'a list) : 'a list =
    let
      fun split ([], a, b) = (a, b)
        | split ([x], a, b) = (x :: a, b)
        | split (x :: y :: rest, a, b) = split (rest, x :: a, y :: b)
      fun merge ([], ys) = ys
        | merge (xs0, []) = xs0
        | merge (x :: xs0, y :: ys0) =
            (case cmp (x, y) of
               GREATER => y :: merge (x :: xs0, ys0)
             | _ => x :: merge (xs0, y :: ys0))
      fun sort [] = []
        | sort [x] = [x]
        | sort lst =
            let
              val (a, b) = split (lst, [], [])
            in
              merge (sort a, sort b)
            end
    in
      sort xs
    end

  fun eqVar (a : Term.var, b : Term.var) : bool =
    Term.compareVar (a, b) = EQUAL

  fun validateBudget (ctx : string, bdg : rewrite_budget) : int =
    if #maxSteps bdg < 0 then
      raise Signature.LogicError (ctx ^ ": budget maxSteps must be non-negative")
    else if #maxTermNodes bdg <= 0 then
      raise Signature.LogicError (ctx ^ ": budget maxTermNodes must be positive")
    else
      Int.min (#maxTermNodes bdg, Term.maxTermNodes)

  fun validateUnifyBudget (ctx : string, bdg : Unify.budget) : unit =
    if #maxUnifiers bdg <= 0 then
      raise Signature.LogicError (ctx ^ ": unify budget maxUnifiers must be positive")
    else if #maxSteps bdg <= 0 then
      raise Signature.LogicError (ctx ^ ": unify budget maxSteps must be positive")
    else if #maxDiophantineBasis bdg <= 0 then
      raise Signature.LogicError (ctx ^ ": unify budget maxDiophantineBasis must be positive")
    else if #maxTermNodes bdg <= 0 then
      raise Signature.LogicError (ctx ^ ": unify budget maxTermNodes must be positive")
    else ()

  fun checkTermBounds (ctx : string, maxNodes : int, tm : Term.t) : unit =
    let
      val nodes : int ref = ref 0
      fun go (d : int, node : Term.t) : unit =
        let
          val n = !nodes + 1
          val () =
            if n > maxNodes then
              raise Signature.LogicError (ctx ^ ": maximum term node count exceeded")
            else
              nodes := n
          val () =
            if d > Term.maxTermDepth then
              raise Signature.LogicError (ctx ^ ": maximum term depth exceeded")
            else ()
        in
          case node of
            Term.Var _ => ()
          | Term.App (_, args) => List.app (fn a => go (d + 1, a)) args
        end
    in
      go (0, tm)
    end

  fun applySubstBounded (ctx : string, maxNodes : int, sub : Term.subst, tm : Term.t) : Term.t =
    let
      val nodes : int ref = ref 0
      val rhsCache : (Term.var, int * int) avl ref = ref Empty

      fun measure (d : int, node : Term.t, nAcc : int, dMax : int) : int * int =
        let
          val n1 = nAcc + 1
          val () =
            if n1 > maxNodes then
              raise Signature.LogicError (ctx ^ ": maximum term node count exceeded")
            else ()
          val () =
            if d > Term.maxTermDepth then
              raise Signature.LogicError (ctx ^ ": maximum term depth exceeded")
            else ()
          val dMax1 = if d > dMax then d else dMax
        in
          case node of
            Term.Var _ => (n1, dMax1)
          | Term.App (_, args) =>
              List.foldl (fn (a, (na, dm)) => measure (d + 1, a, na, dm)) (n1, dMax1) args
        end

      fun go (curDepth : int, node : Term.t) : Term.t =
        let
          val () =
            if curDepth > Term.maxTermDepth then
              raise Signature.LogicError (ctx ^ ": maximum term depth exceeded")
            else ()
        in
          case node of
            Term.Var v =>
              (case Term.lookupSubst (sub, v) of
                 NONE =>
                   let
                     val n = !nodes + 1
                   in
                     if n > maxNodes then
                       raise Signature.LogicError (ctx ^ ": maximum term node count exceeded")
                     else
                       (nodes := n; node)
                   end
               | SOME rhs =>
                   (case avlLookup Term.compareVar (!rhsCache, v) of
                      SOME (rn, rd) =>
                        let
                          val n = !nodes + rn
                        in
                          if n > maxNodes then
                            raise Signature.LogicError (ctx ^ ": maximum term node count exceeded")
                          else if curDepth + rd > Term.maxTermDepth then
                            raise Signature.LogicError (ctx ^ ": maximum term depth exceeded")
                          else
                            (nodes := n; rhs)
                        end
                    | NONE =>
                        let
                          val (rn, rd) = measure (0, rhs, 0, 0)
                          val n = !nodes + rn
                        in
                          if n > maxNodes then
                            raise Signature.LogicError (ctx ^ ": maximum term node count exceeded")
                          else if curDepth + rd > Term.maxTermDepth then
                            raise Signature.LogicError (ctx ^ ": maximum term depth exceeded")
                          else
                            (rhsCache := avlInsert Term.compareVar (!rhsCache, v, (rn, rd));
                             nodes := n;
                             rhs)
                        end))
          | Term.App (f, args) =>
              let
                val n = !nodes + 1
                val () =
                  if n > maxNodes then
                    raise Signature.LogicError (ctx ^ ": maximum term node count exceeded")
                  else
                    nodes := n
              in
                Term.App (f, List.map (fn a => go (curDepth + 1, a)) args)
              end
        end
    in
      go (0, tm)
    end

  fun checkSubstWellSorted (sig0 : Signature.t, sub : Term.subst) : bool =
    List.all
      (fn (v, rhs) =>
         let
           val _ = Signature.sortName (sig0, #sort v)
         in
           Term.sortOf (sig0, rhs) = #sort v
         end)
      (Term.substToList sub)

  (* ---- TRS Validation ---- *)

  fun validateTrs ({sign, rules} : trs) : unit =
    let
      fun checkRule ({name, lhs, rhs} : rule, seenNames : (string, unit) avl)
            : (string, unit) avl =
        let
          val () =
            if name = "" then
              raise Signature.LogicError "Rewrite.validateTrs: rule name must be non-empty"
            else ()
          val () =
            if avlMem String.compare (seenNames, name) then
              raise Signature.LogicError
                ("Rewrite.validateTrs: duplicate rule name \"" ^ name ^ "\"")
            else ()
          val () =
            case lhs of
              Term.Var _ =>
                raise Signature.LogicError
                  ("Rewrite.validateTrs: rule \"" ^ name ^ "\" cannot have a bare variable LHS")
            | Term.App _ => ()
          val lSort = Term.sortOf (sign, lhs)
          val rSort = Term.sortOf (sign, rhs)
          val () =
            if lSort <> rSort then
              raise Signature.LogicError
                ("Rewrite.validateTrs: rule \"" ^ name ^ "\" LHS and RHS have different sorts")
            else ()
          val lhsVarSet =
            List.foldl
              (fn (v, acc) => avlInsert Term.compareVar (acc, v, ()))
              Empty
              (Term.vars lhs)
          val () =
            List.app
              (fn v =>
                 if avlMem Term.compareVar (lhsVarSet, v) then ()
                 else
                   raise Signature.LogicError
                     ("Rewrite.validateTrs: rule \"" ^ name ^ "\" RHS introduces extra variable \""
                      ^ #name v ^ "\""))
              (Term.vars rhs)
        in
          avlInsert String.compare (seenNames, name, ())
        end
    in
      ignore (List.foldl checkRule Empty rules)
    end

  (* ---- Syntactic Matching & Rewriting ---- *)

  fun envToSubst (env : (Term.var, Term.t) avl) : Term.subst =
    avlFoldr
      (fn (v, rhs, acc) =>
         if Term.equal (rhs, Term.Var v) then acc
         else Term.extendSubst (acc, v, rhs))
      Term.emptySubst
      env

  fun matchFast (pat : Term.t, tgt : Term.t) : Term.subst option =
    let
      fun goList ([], [], env) = SOME env
        | goList (p :: ps, t :: ts, env) =
            (case go (p, t, env) of
               NONE => NONE
             | SOME env' => goList (ps, ts, env'))
        | goList _ = NONE

      and go (Term.Var v, t, env) =
            (case avlLookup Term.compareVar (env, v) of
               NONE => SOME (avlInsert Term.compareVar (env, v, t))
             | SOME prev => if Term.equal (prev, t) then SOME env else NONE)
        | go (Term.App (f, ps), Term.App (g, ts), env) =
            if f = g then goList (ps, ts, env) else NONE
        | go (Term.App _, Term.Var _, _) = NONE
    in
      case go (pat, tgt, Empty) of
        NONE => NONE
      | SOME env => SOME (envToSubst env)
    end

  fun tryRulesSyntactic (ctx : string, maxNodes : int, rules : rule list, subtm : Term.t)
        : (string * Term.subst * Term.t) option =
    case subtm of
      Term.Var _ => NONE
    | Term.App _ =>
        let
          fun go [] = NONE
            | go (r :: rest) =
                (case matchFast (#lhs r, subtm) of
                   NONE => go rest
                 | SOME sub =>
                     let
                       val rhsInst = applySubstBounded (ctx, maxNodes, sub, #rhs r)
                     in
                       SOME (#name r, sub, rhsInst)
                     end)
        in
          go rules
        end

  fun stepSyntacticFast
        (ctx : string, maxNodes : int, strat : strategy, rules : rule list, rootTm : Term.t)
        : rewrite_step option =
    let
      fun searchChildren (f : Signature.symbol_id, args : Term.t list)
            : (string * Term.pos * Term.subst * Term.t) option =
        let
          fun go ([], _, _) = NONE
            | go (a :: rest, idx, revPre) =
                (case search a of
                   NONE => go (rest, idx + 1, a :: revPre)
                 | SOME (rName, subPos, sub, a') =>
                     SOME (rName, idx :: subPos, sub,
                           Term.App (f, List.revAppend (revPre, a' :: rest))))
        in
          go (args, 0, [])
        end

      and search (node : Term.t) : (string * Term.pos * Term.subst * Term.t) option =
        case strat of
          Outermost =>
            (case tryRulesSyntactic (ctx, maxNodes, rules, node) of
               SOME (rName, sub, node') => SOME (rName, [], sub, node')
             | NONE =>
                 (case node of
                    Term.Var _ => NONE
                  | Term.App (f, args) => searchChildren (f, args)))
        | Innermost =>
            let
              val childRes =
                case node of
                  Term.Var _ => NONE
                | Term.App (f, args) => searchChildren (f, args)
            in
              case childRes of
                SOME res => SOME res
              | NONE =>
                  (case tryRulesSyntactic (ctx, maxNodes, rules, node) of
                     SOME (rName, sub, node') => SOME (rName, [], sub, node')
                   | NONE => NONE)
            end
    in
      case search rootTm of
        NONE => NONE
      | SOME (ruleName, pos, subst, result) =>
          let
            val () = checkTermBounds (ctx, maxNodes, result)
          in
            SOME {
              ruleName = ruleName,
              pos = pos,
              subst = subst,
              moduloAc = false,
              result = result
            }
          end
    end

  fun step (strat : strategy) (trs0 : trs, tm : Term.t) : rewrite_step option =
    let
      val () = validateTrs trs0
      val () = Term.validate (#sign trs0, tm)
    in
      stepSyntacticFast ("Rewrite.step", Term.maxTermNodes, strat, #rules trs0, tm)
    end

  fun normalize (bdg : rewrite_budget) (strat : strategy) (trs0 : trs, tm : Term.t) : rewrite_proof =
    let
      val maxNodes = validateBudget ("Rewrite.normalize", bdg)
      val () = validateTrs trs0
      val () = Term.validate (#sign trs0, tm)
      val () = checkTermBounds ("Rewrite.normalize", maxNodes, tm)
      val maxSteps = #maxSteps bdg
      val rules = #rules trs0

      fun loop (curr : Term.t, nSteps : int, revSteps : rewrite_step list) : rewrite_proof =
        case stepSyntacticFast ("Rewrite.normalize", maxNodes, strat, rules, curr) of
          NONE => {start = tm, steps = List.rev revSteps, finish = curr}
        | SOME st =>
            if nSteps >= maxSteps then
              raise Signature.LogicError
                "Rewrite.normalize: maximum rewrite step budget exceeded"
            else
              loop (#result st, nSteps + 1, st :: revSteps)
    in
      loop (tm, 0, [])
    end

  (* ---- AC / C Canonicalization & Exact AC/C Matching ---- *)

  fun acTheoryOf (sig0 : Signature.t) : Unify.eq_theory =
    let
      val syms = Signature.symbols sig0
      val hasAc = List.exists (fn s => Signature.isAc (sig0, s)) syms
      val hasCOnly =
        List.exists
          (fn s => Signature.isCommutative (sig0, s) andalso not (Signature.isAc (sig0, s)))
          syms
    in
      if hasAc andalso hasCOnly then
        Unify.CombinedTheory [Unify.TheoryAc, Unify.TheoryC]
      else if hasAc then
        Unify.TheoryAc
      else if hasCOnly then
        Unify.TheoryC
      else
        Unify.EmptyTheory
    end

  fun hasAcOrC (sig0 : Signature.t) : bool =
    case acTheoryOf sig0 of
      Unify.EmptyTheory => false
    | _ => true

  fun flattenAc (acSym : Signature.symbol_id, tm : Term.t, acc : Term.t list) : Term.t list =
    case tm of
      Term.App (f, [a, b]) =>
        if f = acSym then flattenAc (acSym, a, flattenAc (acSym, b, acc))
        else tm :: acc
    | _ => tm :: acc

  fun rebuildAc (acSym : Signature.symbol_id, terms : Term.t list) : Term.t =
    case terms of
      [] => raise Signature.LogicError "Rewrite: internal empty AC term"
    | [a] => a
    | a :: rest =>
        List.foldl (fn (b, acc) => Term.App (acSym, [acc, b])) a rest

  fun canonAcC (sig0 : Signature.t, tm : Term.t) : Term.t =
    case tm of
      Term.Var _ => tm
    | Term.App (f, args) =>
        let
          val cArgs = List.map (fn a => canonAcC (sig0, a)) args
          val rebuilt = Term.App (f, cArgs)
        in
          if Signature.isAc (sig0, f) then
            let
              val flat = flattenAc (f, rebuilt, [])
              val sorted = mergeSort Term.compare flat
            in
              rebuildAc (f, sorted)
            end
          else if Signature.isCommutative (sig0, f) then
            (case cArgs of
               [a, b] =>
                 if Term.compare (a, b) = GREATER then Term.App (f, [b, a])
                 else Term.App (f, [a, b])
             | _ => rebuilt)
          else
            rebuilt
        end

  fun acEqual (sig0 : Signature.t, a : Term.t, b : Term.t) : bool =
    Term.equal (canonAcC (sig0, a), canonAcC (sig0, b))

  (* Subtract sorted canonical list `subList` from sorted canonical list `superList`. *)
  fun multisetSubtractSorted (superList : Term.t list, subList : Term.t list)
        : Term.t list option =
    let
      fun go (xs, [], revRem) = SOME (List.revAppend (revRem, xs))
        | go ([], _ :: _, _) = NONE
        | go (x :: xs, y :: ys, revRem) =
            (case Term.compare (x, y) of
               EQUAL => go (xs, ys, revRem)
             | LESS => go (xs, y :: ys, x :: revRem)
             | GREATER => NONE)
    in
      go (superList, subList, [])
    end

  (* Remove one canonicalized element matching `targetCanon` from `(canon, orig)` list. *)
  fun removeOneCanon (targetCanon : Term.t, items : (Term.t * Term.t) list)
        : (Term.t * Term.t) list option =
    let
      fun go ([], _) = NONE
        | go ((c, oTm) :: rest, revPre) =
            if Term.equal (c, targetCanon) then SOME (List.revAppend (revPre, rest))
            else go (rest, (c, oTm) :: revPre)
    in
      go (items, [])
    end

  fun removeManyCanon (targets : Term.t list, items : (Term.t * Term.t) list)
        : (Term.t * Term.t) list option =
    case targets of
      [] => SOME items
    | c :: more =>
        (case removeOneCanon (c, items) of
           NONE => NONE
         | SOME items' => removeManyCanon (more, items'))

  fun groupMultiset (items : (Term.t * Term.t) list) : (Term.t * Term.t * int) list =
    let
      val sorted = mergeSort (fn ((c1, _), (c2, _)) => Term.compare (c1, c2)) items
      fun run [] = []
        | run ((c, oTm) :: rest) =
            let
              fun takeExact ([], cnt) = (cnt, [])
                | takeExact ((c2, o2) :: more, cnt) =
                    if Term.equal (c, c2) then takeExact (more, cnt + 1)
                    else (cnt, (c2, o2) :: more)
              val (cnt, rem) = takeExact (rest, 1)
            in
              (c, oTm, cnt) :: run rem
            end
    in
      run sorted
    end

  fun groupVars (vs : Term.var list) : (Term.var * int) list =
    let
      val sorted = mergeSort Term.compareVar vs
      fun run [] = []
        | run (v :: rest) =
            let
              fun take ([], cnt) = (cnt, [])
                | take (v2 :: more, cnt) =
                    if eqVar (v, v2) then take (more, cnt + 1)
                    else (cnt, v2 :: more)
              val (cnt, rem) = take (rest, 1)
            in
              (v, cnt) :: run rem
            end
    in
      run sorted
    end

  fun replicateTerm (tm : Term.t, n : int, acc : Term.t list) : Term.t list =
    if n <= 0 then acc else replicateTerm (tm, n - 1, tm :: acc)

  fun expandGrouped (groups : (Term.t * Term.t * int) list) : Term.t list =
    List.foldr (fn ((_, oTm, cnt), acc) => replicateTerm (oTm, cnt, acc)) [] groups

  fun totalGrouped (groups : (Term.t * Term.t * int) list) : int =
    List.foldl (fn ((_, _, cnt), acc) => acc + cnt) 0 groups

  (* Exact backtracking AC/C matcher with step cap.
     If `allowExt = true` at the top AC symbol `f`, returns `(subst, SOME remTerm)`. *)
  fun matchAcCore
        (sig0 : Signature.t, allowExt : bool, pat0 : Term.t, tgt0 : Term.t)
        : (Term.subst * Term.t option) option =
    let
      val steps : int ref = ref 0
      val maxMatchSteps = 20000

      fun tick () : bool =
        let
          val s = !steps + 1
        in
          if s > maxMatchSteps then false
          else (steps := s; true)
        end

      fun matchSub
            (pat : Term.t,
             tgt : Term.t,
             env : (Term.var, Term.t) avl,
             cont : (Term.var, Term.t) avl -> 'a option) : 'a option =
        if not (tick ()) then NONE
        else
          case pat of
            Term.Var v =>
              (case avlLookup Term.compareVar (env, v) of
                 NONE => cont (avlInsert Term.compareVar (env, v, tgt))
               | SOME prev =>
                   if acEqual (sig0, prev, tgt) then cont env
                   else NONE)
          | Term.App (f, pArgs) =>
              (case tgt of
                 Term.Var _ => NONE
               | Term.App (g, tArgs) =>
                   if f <> g then NONE
                   else if Signature.isAc (sig0, f) then
                     matchAcApp
                       (f, false, flattenAc (f, pat, []), flattenAc (f, tgt, []), env,
                        fn (env', _) => cont env')
                   else if Signature.isCommutative (sig0, f) then
                     (case (pArgs, tArgs) of
                        ([p1, p2], [t1, t2]) =>
                          (case matchSub (p1, t1, env,
                                  fn env1 => matchSub (p2, t2, env1, cont)) of
                             SOME ans => SOME ans
                           | NONE =>
                               if acEqual (sig0, t1, t2) then NONE
                               else
                                 matchSub (p1, t2, env,
                                   fn env1 => matchSub (p2, t1, env1, cont)))
                      | _ => NONE)
                   else
                     matchList (pArgs, tArgs, env, cont))

      and matchList
            (ps : Term.t list,
             ts : Term.t list,
             env : (Term.var, Term.t) avl,
             cont : (Term.var, Term.t) avl -> 'a option) : 'a option =
        case (ps, ts) of
          ([], []) => cont env
        | (p :: pRest, t :: tRest) =>
            matchSub (p, t, env, fn env1 => matchList (pRest, tRest, env1, cont))
        | _ => NONE

      and matchAcApp
            (f : Signature.symbol_id,
             extMode : bool,
             pFlat : Term.t list,
             tFlat : Term.t list,
             env : (Term.var, Term.t) avl,
             cont : ((Term.var, Term.t) avl * Term.t option) -> 'a option) : 'a option =
        let
          val minNeed = List.length pFlat + (if extMode then 1 else 0)
        in
          if List.length tFlat < minNeed then NONE
          else
            let
              val (pVarsRaw, pNonVars) =
                List.foldr
                  (fn (p, (vs, nvs)) =>
                     case p of
                       Term.Var v => (v :: vs, nvs)
                     | Term.App _ => (vs, p :: nvs))
                  ([], [])
                  pFlat
              val tItems = List.map (fn t => (canonAcC (sig0, t), t)) tFlat

              fun matchNonVars
                    (nvs : Term.t list,
                     remItems : (Term.t * Term.t) list,
                     curEnv : (Term.var, Term.t) avl) : 'a option =
                if not (tick ()) then NONE
                else
                  case nvs of
                    [] => matchAcVars (f, extMode, pVarsRaw, remItems, curEnv, cont)
                  | nv :: nvRest =>
                      let
                        fun tryChoices
                              ([], _, _) = NONE
                          | tryChoices ((c, t) :: more, revPre, triedCanons) =
                              if List.exists (fn tc => Term.equal (tc, c)) triedCanons then
                                tryChoices (more, (c, t) :: revPre, triedCanons)
                              else
                                let
                                  val rem' = List.revAppend (revPre, more)
                                in
                                  case matchSub (nv, t, curEnv,
                                         fn env1 => matchNonVars (nvRest, rem', env1)) of
                                    SOME ans => SOME ans
                                  | NONE =>
                                      tryChoices (more, (c, t) :: revPre, c :: triedCanons)
                                end
                      in
                        tryChoices (remItems, [], [])
                      end
            in
              matchNonVars (pNonVars, tItems, env)
            end
        end

      and matchAcVars
            (f : Signature.symbol_id,
             extMode : bool,
             pVarsRaw : Term.var list,
             remItems0 : (Term.t * Term.t) list,
             env : (Term.var, Term.t) avl,
             cont : ((Term.var, Term.t) avl * Term.t option) -> 'a option) : 'a option =
        let
          fun peelBound ([], items, revUnbound) = SOME (items, List.rev revUnbound)
            | peelBound (v :: more, items, revUnbound) =
                (case avlLookup Term.compareVar (env, v) of
                   NONE => peelBound (more, items, v :: revUnbound)
                 | SOME valV =>
                     let
                       val vFlat = List.map (fn x => canonAcC (sig0, x)) (flattenAc (f, valV, []))
                     in
                       case removeManyCanon (vFlat, items) of
                         NONE => NONE
                       | SOME items' => peelBound (more, items', revUnbound)
                     end)
        in
          case peelBound (pVarsRaw, remItems0, []) of
            NONE => NONE
          | SOME (remItems, unboundRaw) =>
              let
                val unboundGroups = groupVars unboundRaw
                val availGroups = groupMultiset remItems
                val baseNeed = if extMode then 1 else 0

                fun assignVars
                      (vGroups : (Term.var * int) list,
                       avail : (Term.t * Term.t * int) list,
                       curEnv : (Term.var, Term.t) avl) : 'a option =
                  if not (tick ()) then NONE
                  else
                    case vGroups of
                      [] =>
                        let
                          val leftTerms = expandGrouped avail
                        in
                          if extMode then
                            (case leftTerms of
                               [] => NONE
                             | _ => cont (curEnv, SOME (rebuildAc (f, leftTerms))))
                          else
                            (case leftTerms of
                               [] => cont (curEnv, NONE)
                             | _ => NONE)
                        end
                    | [(v, k)] =>
                        if not extMode then
                          let
                            fun divAll ([], revChosen, cntChosen) =
                                  if cntChosen <= 0 then NONE
                                  else SOME (List.rev revChosen)
                              | divAll ((_, oTm, a) :: more, revChosen, cntChosen) =
                                  if a mod k <> 0 then NONE
                                  else
                                    let
                                      val q = a div k
                                    in
                                      divAll (more, replicateTerm (oTm, q, revChosen), cntChosen + q)
                                    end
                          in
                            case divAll (avail, [], 0) of
                              NONE => NONE
                            | SOME chosenTerms =>
                                let
                                  val valV = rebuildAc (f, chosenTerms)
                                  val env' = avlInsert Term.compareVar (curEnv, v, valV)
                                in
                                  cont (env', NONE)
                                end
                          end
                        else
                          chooseSubset (v, k, [], baseNeed, avail, curEnv)
                    | (v, k) :: restV =>
                        let
                          val restNeed =
                            List.foldl (fn ((_, kj), acc) => acc + kj) baseNeed restV
                        in
                          chooseSubset (v, k, restV, restNeed, avail, curEnv)
                        end

                and chooseSubset
                      (v : Term.var,
                       k : int,
                       restV : (Term.var * int) list,
                       restNeed : int,
                       avail : (Term.t * Term.t * int) list,
                       curEnv : (Term.var, Term.t) avl) : 'a option =
                  let
                    val availTotal = totalGrouped avail
                    val maxUseTotal = availTotal - restNeed

                    fun pick
                          ([], chosenTerms, chosenCnt, revRemAvail) =
                            if chosenCnt <= 0 then NONE
                            else
                              let
                                val valV = rebuildAc (f, List.rev chosenTerms)
                                val env' = avlInsert Term.compareVar (curEnv, v, valV)
                              in
                                assignVars (restV, List.rev revRemAvail, env')
                              end
                      | pick ((c, oTm, a) :: more, chosenTerms, chosenCnt, revRemAvail) =
                          if not (tick ()) then NONE
                          else
                            let
                              val maxC = Int.min (a div k, (maxUseTotal - chosenCnt * k) div k)
                              fun tryC (cnt : int) : 'a option =
                                if cnt < 0 then NONE
                                else
                                  let
                                    val remA = a - cnt * k
                                    val remAvail' =
                                      if remA > 0 then (c, oTm, remA) :: revRemAvail
                                      else revRemAvail
                                    val chosen' = replicateTerm (oTm, cnt, chosenTerms)
                                  in
                                    case pick (more, chosen', chosenCnt + cnt, remAvail') of
                                      SOME ans => SOME ans
                                    | NONE => tryC (cnt - 1)
                                  end
                            in
                              (* Try smaller non-zero subsets or 0 cleanly; start at maxC down to 0 *)
                              tryC (if maxC < 0 then 0 else maxC)
                            end
                  in
                    if maxUseTotal < k then NONE
                    else pick (avail, [], 0, [])
                  end
              in
                assignVars (unboundGroups, availGroups, env)
              end
        end
    in
      if allowExt then
        case (pat0, tgt0) of
          (Term.App (f, [_, _]), Term.App (g, [_, _])) =>
            if f = g andalso Signature.isAc (sig0, f) then
              matchAcApp
                (f, true, flattenAc (f, pat0, []), flattenAc (f, tgt0, []), Empty,
                 fn (env, remOpt) => SOME (envToSubst env, remOpt))
            else
              NONE
        | _ => NONE
      else
        matchSub (pat0, tgt0, Empty, fn env => SOME (envToSubst env, NONE))
    end

  fun tryRulesAc
        (ctx : string,
         maxNodes : int,
         sig0 : Signature.t,
         useAcC : bool,
         rules : rule list,
         subtm : Term.t) : (string * Term.subst * bool * Term.t) option =
    case subtm of
      Term.Var _ => NONE
    | Term.App (topSym, _) =>
        (case tryRulesSyntactic (ctx, maxNodes, rules, subtm) of
           SOME (rName, sub, rhsInst) => SOME (rName, sub, false, rhsInst)
         | NONE =>
             if not useAcC then NONE
             else
               let
                 fun tryDirect [] = NONE
                   | tryDirect (r :: rest) =
                       (case matchAcCore (sig0, false, #lhs r, subtm) of
                          SOME (sub, NONE) =>
                            let
                              val rhsInst = applySubstBounded (ctx, maxNodes, sub, #rhs r)
                            in
                              SOME (#name r, sub, true, rhsInst)
                            end
                        | _ => tryDirect rest)

                 fun tryExtended [] = NONE
                   | tryExtended (r :: rest) =
                       (case #lhs r of
                          Term.App (rf, [_, _]) =>
                            if rf = topSym then
                              (case matchAcCore (sig0, true, #lhs r, subtm) of
                                 SOME (sub, SOME remTerm) =>
                                   let
                                     val rhsInst = applySubstBounded (ctx, maxNodes, sub, #rhs r)
                                     val combined = Term.App (topSym, [rhsInst, remTerm])
                                   in
                                     SOME (#name r, sub, true, combined)
                                   end
                               | _ => tryExtended rest)
                            else
                              tryExtended rest
                        | _ => tryExtended rest)
               in
                 case tryDirect rules of
                   SOME res => SOME res
                 | NONE =>
                     if Signature.isAc (sig0, topSym) then tryExtended rules
                     else NONE
               end)

  fun stepAcFast
        (ctx : string,
         maxNodes : int,
         sig0 : Signature.t,
         useAcC : bool,
         rules : rule list,
         rootTm : Term.t) : rewrite_step option =
    let
      fun searchChildren (f : Signature.symbol_id, args : Term.t list)
            : (string * Term.pos * Term.subst * bool * Term.t) option =
        let
          fun go ([], _, _) = NONE
            | go (a :: rest, idx, revPre) =
                (case search a of
                   NONE => go (rest, idx + 1, a :: revPre)
                 | SOME (rName, subPos, sub, mAc, a') =>
                     SOME (rName, idx :: subPos, sub, mAc,
                           Term.App (f, List.revAppend (revPre, a' :: rest))))
        in
          go (args, 0, [])
        end

      and search (node : Term.t) : (string * Term.pos * Term.subst * bool * Term.t) option =
        let
          val childRes =
            case node of
              Term.Var _ => NONE
            | Term.App (f, args) => searchChildren (f, args)
        in
          case childRes of
            SOME res => SOME res
          | NONE =>
              (case tryRulesAc (ctx, maxNodes, sig0, useAcC, rules, node) of
                 SOME (rName, sub, mAc, node') => SOME (rName, [], sub, mAc, node')
               | NONE => NONE)
        end
    in
      case search rootTm of
        NONE => NONE
      | SOME (ruleName, pos, subst, moduloAc, result) =>
          let
            val () = checkTermBounds (ctx, maxNodes, result)
          in
            SOME {
              ruleName = ruleName,
              pos = pos,
              subst = subst,
              moduloAc = moduloAc,
              result = result
            }
          end
    end

  fun normalizeAc (bdg : rewrite_budget) (trs0 : trs, tm : Term.t) : rewrite_proof =
    let
      val maxNodes = validateBudget ("Rewrite.normalizeAc", bdg)
      val () = validateTrs trs0
      val sig0 = #sign trs0
      val () = Term.validate (sig0, tm)
      val () = checkTermBounds ("Rewrite.normalizeAc", maxNodes, tm)
      val maxSteps = #maxSteps bdg
      val rules = #rules trs0
      val useAcC = hasAcOrC sig0

      fun loop (curr : Term.t, nSteps : int, revSteps : rewrite_step list) : rewrite_proof =
        case stepAcFast ("Rewrite.normalizeAc", maxNodes, sig0, useAcC, rules, curr) of
          NONE => {start = tm, steps = List.rev revSteps, finish = curr}
        | SOME st =>
            if nSteps >= maxSteps then
              raise Signature.LogicError
                "Rewrite.normalizeAc: maximum rewrite step budget exceeded"
            else
              loop (#result st, nSteps + 1, st :: revSteps)
    in
      loop (tm, 0, [])
    end

  (* ---- Independent Rewrite Proof Verifier ---- *)

  fun verifyRewriteProof (trs0 : trs, pf : rewrite_proof) : bool =
    (let
       val () = validateTrs trs0
       val sig0 = #sign trs0
       val () = Term.validate (sig0, #start pf)
       val () = Term.validate (sig0, #finish pf)
       val theory = acTheoryOf sig0

       val ruleMap : (string, rule) avl =
         List.foldl (fn (r, acc) => avlInsert String.compare (acc, #name r, r)) Empty (#rules trs0)

       fun checkAcEq (a : Term.t, b : Term.t) : bool =
         if Term.equal (a, b) then true
         else
           case theory of
             Unify.EmptyTheory => false
           | _ => Unify.verifyEUnifier (sig0, theory, [(a, b)], Term.emptySubst)

       fun verifyStep (curr : Term.t, {ruleName, pos, subst, moduloAc, result} : rewrite_step)
             : bool =
         let
           val () = Term.validate (sig0, result)
         in
           if not (checkSubstWellSorted (sig0, subst)) then false
           else
             case avlLookup String.compare (ruleMap, ruleName) of
               NONE => false
             | SOME r =>
                 let
                   val subtm = Term.subtermAt (curr, pos)
                   val lhsInst = Term.applySubst (subst, #lhs r)
                   val rhsInst = Term.applySubst (subst, #rhs r)
                 in
                   if not moduloAc then
                     Term.equal (subtm, lhsInst)
                     andalso Term.equal (result, Term.replaceAt (curr, pos, rhsInst))
                   else
                     let
                       val resSub = Term.subtermAt (result, pos)
                       val contextSame = Term.equal (Term.replaceAt (result, pos, subtm), curr)
                     in
                       if not contextSame then false
                       else if checkAcEq (subtm, lhsInst) andalso checkAcEq (resSub, rhsInst) then
                         true
                       else
                         (* Check Peterson-Stickel extended AC step *)
                         case (#lhs r, subtm) of
                           (Term.App (f, [_, _]), Term.App (g, [_, _])) =>
                             if f = g andalso Signature.isAc (sig0, f) then
                               let
                                 val mSub =
                                   mergeSort Term.compare
                                     (List.map (fn x => canonAcC (sig0, x))
                                        (flattenAc (f, subtm, [])))
                                 val mLhs =
                                   mergeSort Term.compare
                                     (List.map (fn x => canonAcC (sig0, x))
                                        (flattenAc (f, lhsInst, [])))
                               in
                                 case multisetSubtractSorted (mSub, mLhs) of
                                   SOME (remHead :: remTail) =>
                                     let
                                       val expectedSub =
                                         Term.App (f, [rhsInst, rebuildAc (f, remHead :: remTail)])
                                     in
                                       checkAcEq (resSub, expectedSub)
                                     end
                                 | _ => false
                               end
                             else false
                         | _ => false
                     end
                 end
         end

       fun checkAll (curr : Term.t, []) = Term.equal (curr, #finish pf)
         | checkAll (curr, st :: rest) =
             if verifyStep (curr, st) then checkAll (#result st, rest)
             else false
     in
       checkAll (#start pf, #steps pf)
     end)
    handle Signature.LogicError _ => false

  (* ---- Variant Equivalence & Critical Pairs ---- *)

  fun variantPair ((a1, b1) : Term.t * Term.t, (a2, b2) : Term.t * Term.t) : bool =
    let
      fun goList ([], [], maps) = SOME maps
        | goList (x :: xs, y :: ys, maps) =
            (case go (x, y, maps) of
               NONE => NONE
             | SOME maps' => goList (xs, ys, maps'))
        | goList _ = NONE

      and go (Term.Var v1, Term.Var v2, (fwd, bwd)) =
            if #sort v1 <> #sort v2 then NONE
            else
              (case (avlLookup Term.compareVar (fwd, v1), avlLookup Term.compareVar (bwd, v2)) of
                 (NONE, NONE) =>
                   SOME (avlInsert Term.compareVar (fwd, v1, v2),
                         avlInsert Term.compareVar (bwd, v2, v1))
               | (SOME u2, SOME u1) =>
                   if eqVar (u2, v2) andalso eqVar (u1, v1) then SOME (fwd, bwd)
                   else NONE
               | _ => NONE)
        | go (Term.App (f1, args1), Term.App (f2, args2), maps) =
            if f1 = f2 then goList (args1, args2, maps) else NONE
        | go _ = NONE
    in
      case go (a1, a2, (Empty, Empty)) of
        NONE => false
      | SOME maps1 => Option.isSome (go (b1, b2, maps1))
    end

  fun unorderedVariantPair (p1 : Term.t * Term.t, (a2, b2) : Term.t * Term.t) : bool =
    variantPair (p1, (a2, b2)) orelse variantPair (p1, (b2, a2))

  fun renameRuleApart (avoidVars : Term.var list, r : rule) : Term.t * Term.t =
    let
      val (lhs', renSub) = Term.renameApart (avoidVars, #lhs r)
      val rhs' = Term.applySubst (renSub, #rhs r)
    in
      (lhs', rhs')
    end

  fun criticalPairs (trs0 : trs) : critical_pair list =
    let
      val () = validateTrs trs0
      val sig0 = #sign trs0
      val rules = #rules trs0

      val accRef : critical_pair list ref = ref []

      fun addIfNew (cp : critical_pair) : unit =
        let
          val pair = (#left cp, #right cp)
        in
          if List.exists
               (fn existing => unorderedVariantPair ((#left existing, #right existing), pair))
               (!accRef) then
            ()
          else
            accRef := cp :: (!accRef)
        end

      fun overlapPair (r1 : rule, r2 : rule) : unit =
        let
          val avoid = Term.vars (#lhs r2)
          val (l1, rhs1) = renameRuleApart (avoid, r1)
          val l2 = #lhs r2
          val rhs2 = #rhs r2
          val sameRule = (#name r1 = #name r2)
          val positions = Term.nonVarPositions l1

          fun sameTopSym (Term.App (f, _), Term.App (g, _)) = f = g
            | sameTopSym _ = false

          fun checkPos (p : Term.pos) : unit =
            if sameRule andalso List.null p then ()
            else
              let
                val sub = Term.subtermAt (l1, p)
              in
                if not (sameTopSym (sub, l2)) then ()
                else
                  case Unify.unify (sig0, sub, l2) of
                  NONE => ()
                | SOME mgu =>
                    let
                      val peak = Term.applySubst (mgu, l1)
                      val left = Term.applySubst (mgu, rhs1)
                      val right = Term.applySubst (mgu, Term.replaceAt (l1, p, rhs2))
                    in
                      if Term.equal (left, right) then ()
                      else
                        addIfNew {
                          outerRule = #name r1,
                          innerRule = #name r2,
                          pos = p,
                          peak = peak,
                          left = left,
                          right = right
                        }
                    end
              end
        in
          List.app checkPos positions
        end

      val () =
        List.app (fn r1 => List.app (fn r2 => overlapPair (r1, r2)) rules) rules
    in
      List.rev (!accRef)
    end

  (* ---- AC Critical Pairs (Peterson-Stickel Extended Rules) ---- *)

  fun countVarInTerm (target : Term.var, tm : Term.t) : int =
    case tm of
      Term.Var v => if eqVar (v, target) then 1 else 0
    | Term.App (_, args) =>
        List.foldl (fn (a, acc) => acc + countVarInTerm (target, a)) 0 args

  (* A rule `l -> r` with AC top `f` is self-extending if some direct summand of `l`
     is a linear variable `x` that is also a direct summand (or entire term) of `r`
     with no other occurrences in `l` or `r` (e.g. `0 + x -> x`). *)
  fun isSelfExtendingAcRule (f : Signature.symbol_id, r : rule) : bool =
    let
      val lFlat = flattenAc (f, #lhs r, [])
      val rFlat = flattenAc (f, #rhs r, [])
    in
      List.exists
        (fn summand =>
           case summand of
             Term.Var v =>
               countVarInTerm (v, #lhs r) = 1
               andalso countVarInTerm (v, #rhs r) = 1
               andalso List.exists (fn rs => Term.equal (rs, Term.Var v)) rFlat
           | _ => false)
        lFlat
    end

  fun makeExtendedRule (sig0 : Signature.t, r : rule) : (Signature.symbol_id * rule * Term.var) option =
    case #lhs r of
      Term.App (f, [_, _]) =>
        if Signature.isAc (sig0, f) andalso not (isSelfExtendingAcRule (f, r)) then
          let
            val fSort = #resultSort (Signature.symbolInfo (sig0, f))
            val maxIdx =
              List.foldl (fn (v, m) => Int.max (#index v, m)) 0 (Term.vars (#lhs r))
            val zVar : Term.var = {name = "_ext", index = maxIdx + 1, sort = fSort}
            val zTm = Term.Var zVar
          in
            SOME (f,
                  {name = #name r,
                   lhs = Term.App (f, [#lhs r, zTm]),
                   rhs = Term.App (f, [#rhs r, zTm])},
                  zVar)
          end
        else NONE
    | _ => NONE

  (* Generate all non-empty proper subsets `(chosen, remainder)` of a small list *)
  fun nonEmptyProperSplits (xs : Term.t list) : (Term.t list * Term.t list) list =
    let
      fun allSplits [] = [([], [])]
        | allSplits (a :: rest) =
            let
              val subs = allSplits rest
            in
              List.map (fn (c, r) => (a :: c, r)) subs
              @ List.map (fn (c, r) => (c, a :: r)) subs
            end
    in
      List.filter (fn (c, r) => not (List.null c) andalso not (List.null r)) (allSplits xs)
    end

  fun hasBareVar (ts : Term.t list) : bool =
    List.exists (fn Term.Var _ => true | Term.App _ => false) ts

  fun acCriticalPairs (bdg : Unify.budget) (trs0 : trs) : critical_pair list =
    let
      val () = validateUnifyBudget ("Rewrite.acCriticalPairs", bdg)
      val () = validateTrs trs0
      val sig0 = #sign trs0
      val theory = acTheoryOf sig0
    in
      case theory of
        Unify.EmptyTheory => criticalPairs trs0
      | _ =>
          let
            val rules = #rules trs0
            val accRef : (Term.t * Term.t * critical_pair) list ref = ref []

            fun addIfNew (cp : critical_pair) : unit =
              let
                val cLeft = canonAcC (sig0, #left cp)
                val cRight = canonAcC (sig0, #right cp)
              in
                if Term.equal (cLeft, cRight) then ()
                else if List.exists
                          (fn (el, er, _) => unorderedVariantPair ((el, er), (cLeft, cRight)))
                          (!accRef) then
                  ()
                else
                  accRef := (cLeft, cRight, cp) :: (!accRef)
              end

            fun emitUnifiers
                  (outerName : string,
                   innerName : string,
                   pos : Term.pos,
                   l1 : Term.t,
                   rhs1 : Term.t,
                   rhs2 : Term.t,
                   unifs : Term.subst list) : unit =
              List.app
                (fn mgu =>
                   let
                     val peak = Term.applySubst (mgu, l1)
                     val left = Term.applySubst (mgu, rhs1)
                     val right = Term.applySubst (mgu, Term.replaceAt (l1, pos, rhs2))
                   in
                     addIfNew {
                       outerRule = outerName,
                       innerRule = innerName,
                       pos = pos,
                       peak = peak,
                       left = left,
                       right = right
                     }
                   end)
                unifs

            fun unifyAndEmit
                  (outerName : string,
                   innerName : string,
                   pos : Term.pos,
                   l1 : Term.t,
                   rhs1 : Term.t,
                   sub : Term.t,
                   l2 : Term.t,
                   rhs2 : Term.t) : unit =
              let
                val clash =
                  case (sub, l2) of
                    (Term.App (f, _), Term.App (g, _)) => f <> g
                  | _ => false
              in
                if clash then ()
                else
                  case Unify.unifyModulo bdg (sig0, theory, [(sub, l2)]) of
                    Unify.NotUnifiable => ()
                  | Unify.Unifiers {unifiers, ...} =>
                      emitUnifiers (outerName, innerName, pos, l1, rhs1, rhs2, unifiers)
              end

            (* Exact subset-overlap decomposition for ext(r1) vs ext(r2) at root []
               avoiding redundant shared extension variables and disjoint parallel overlaps *)
            fun overlapExtPair
                  (f : Signature.symbol_id, r1 : rule, r2 : rule, sameRule : bool) : unit =
              let
                val (l1, rhs1) = renameRuleApart (Term.vars (#lhs r2), r1)
                val l2 = #lhs r2
                val rhs2 = #rhs r2
                val flat1 = flattenAc (f, l1, [])
                val flat2 = flattenAc (f, l2, [])
                val fSort = #resultSort (Signature.symbolInfo (sig0, f))
                val maxIdx =
                  List.foldl (fn (v, m) => Int.max (#index v, m)) 0
                    (Term.vars l1 @ Term.vars l2)
                val freshY = Term.Var {name = "_y", index = maxIdx + 1, sort = fSort}

                fun wrapRem (tm : Term.t, rem : Term.t list) : Term.t =
                  case rem of
                    [] => tm
                  | _ => Term.App (f, [tm, rebuildAc (f, rem)])

                fun solveAndEmit (eq : Term.equation, peakTm : Term.t, leftTm : Term.t, rightTm : Term.t) =
                  case Unify.unifyModulo bdg (sig0, theory, [eq]) of
                    Unify.NotUnifiable => ()
                  | Unify.Unifiers {unifiers, ...} =>
                      List.app
                        (fn mgu =>
                           addIfNew {
                             outerRule = #name r1,
                             innerRule = #name r2,
                             pos = [],
                             peak = Term.applySubst (mgu, peakTm),
                             left = Term.applySubst (mgu, leftTm),
                             right = Term.applySubst (mgu, rightTm)
                           })
                        unifiers
              in
                if List.length flat1 <= 5 andalso List.length flat2 <= 5 then
                  let
                    val splits1 = nonEmptyProperSplits flat1
                    val splits2 = nonEmptyProperSplits flat2
                  in
                    List.app
                      (fn (s1, rem1) =>
                         let
                           val s1Tm = rebuildAc (f, s1)
                           val s1HasVar = hasBareVar s1
                         in
                           List.app
                             (fn (s2, rem2) =>
                                let
                                  val s2Tm = rebuildAc (f, s2)
                                  val s2HasVar = hasBareVar s2
                                  (* Case A: exact subset overlap S1 =_AC S2 *)
                                  val () =
                                    solveAndEmit
                                      ((s1Tm, s2Tm),
                                       wrapRem (l1, rem2),
                                       wrapRem (rhs1, rem2),
                                       wrapRem (rhs2, rem1))
                                  (* Case B1: S1 + y =_AC S2 when S2 has a bare var *)
                                  val () =
                                    if s2HasVar then
                                      solveAndEmit
                                        ((Term.App (f, [s1Tm, freshY]), s2Tm),
                                         wrapRem (l1, freshY :: rem2),
                                         wrapRem (rhs1, freshY :: rem2),
                                         wrapRem (rhs2, rem1))
                                    else ()
                                  (* Case B2: S1 =_AC S2 + y when S1 has a bare var (skip if sameRule) *)
                                  val () =
                                    if (not sameRule) andalso s1HasVar then
                                      solveAndEmit
                                        ((s1Tm, Term.App (f, [s2Tm, freshY])),
                                         wrapRem (l2, freshY :: rem1),
                                         wrapRem (rhs1, rem2),
                                         wrapRem (rhs2, freshY :: rem1))
                                    else ()
                                in
                                  ()
                                end)
                             splits2
                         end)
                      splits1
                  end
                else ()
              end

            (* 1. Standard AC/C overlaps between original rules at all non-var positions,
                  plus proper subterm overlaps into extended rules for matching AC symbols *)
            fun overlapBase
                  (r1 : rule,
                   r2 : rule,
                   ext2Opt : (Signature.symbol_id * rule * Term.var) option,
                   idx1 : int,
                   idx2 : int) : unit =
              let
                val avoid2 =
                  case ext2Opt of
                    SOME (_, er2, _) => Term.vars (#lhs er2)
                  | NONE => Term.vars (#lhs r2)
                val (l1, rhs1) = renameRuleApart (avoid2, r1)
                val l2 = #lhs r2
                val rhs2 = #rhs r2
                val positions = Term.nonVarPositions l1

                fun checkPos (p : Term.pos) : unit =
                  (* For distinct rules at root, idx1 > idx2 is symmetric to idx1 < idx2 *)
                  if List.null p andalso idx1 > idx2 then ()
                  else
                    let
                      val sub = Term.subtermAt (l1, p)
                      val () = unifyAndEmit (#name r1, #name r2, p, l1, rhs1, sub, l2, rhs2)
                    in
                      if List.null p then ()
                      else
                        case (sub, ext2Opt) of
                          (Term.App (fs, [_, _]), SOME (f2, er2, _)) =>
                            if fs = f2 then
                              unifyAndEmit
                                (#name r1, #name r2, p, l1, rhs1, sub, #lhs er2, #rhs er2)
                            else ()
                        | _ => ()
                    end
              in
                List.app checkPos positions
              end

            (* 2. Extended-rule overlaps at root [] (ext(r1) vs r2 and ext(r1) vs ext(r2)) *)
            val extTable : (int * rule * (Signature.symbol_id * rule * Term.var) option) list =
              let
                fun number ([], _) = []
                  | number (r :: rest, i) = (i, r, makeExtendedRule (sig0, r)) :: number (rest, i + 1)
              in
                number (rules, 0)
              end

            val () =
              List.app
                (fn (i, r1, ext1Opt) =>
                   List.app
                     (fn (j, r2, ext2Opt) =>
                        let
                          val () = overlapBase (r1, r2, ext2Opt, i, j)
                          (* ext(r1) at root [] with base r2 (when same AC top symbol) *)
                          val () =
                            case (ext1Opt, #lhs r2) of
                              (SOME (f1, er1, _), Term.App (f2, [_, _])) =>
                                if f1 = f2 then
                                  let
                                    val (el1, erhs1) = renameRuleApart (Term.vars (#lhs r2), er1)
                                  in
                                    unifyAndEmit
                                      (#name r1, #name r2, [], el1, erhs1, el1, #lhs r2, #rhs r2)
                                  end
                                else ()
                            | _ => ()
                          (* ext(r1) at root [] with ext(r2) via subset-overlap decomposition *)
                          val () =
                            if i <= j then
                              case (ext1Opt, ext2Opt) of
                                (SOME (f1, _, _), SOME (f2, _, _)) =>
                                  if f1 = f2 then overlapExtPair (f1, r1, r2, i = j)
                                  else ()
                              | _ => ()
                            else ()
                        in
                          ()
                        end)
                     extTable)
                extTable
          in
            List.rev (List.map (fn (_, _, cp) => cp) (!accRef))
          end
    end

  (* ---- Local Confluence & Newman's Lemma ---- *)

  fun isLocallyConfluent (bdg : rewrite_budget) (trs0 : trs)
        : {joinable : bool, unjoined : critical_pair list} =
    let
      val _ = validateBudget ("Rewrite.isLocallyConfluent", bdg)
      val () = validateTrs trs0
      val cps = criticalPairs trs0

      fun joins (cp : critical_pair) : bool =
        (let
           val lp = normalize bdg Innermost (trs0, #left cp)
           val rp = normalize bdg Innermost (trs0, #right cp)
         in
           Term.equal (#finish lp, #finish rp)
         end)
        handle Signature.LogicError _ => false

      val unjoined = List.filter (fn cp => not (joins cp)) cps
    in
      {joinable = List.null unjoined, unjoined = unjoined}
    end

  fun checkConfluenceByNewman (bdg : rewrite_budget) (trs0 : trs, ord : TermOrder.order_spec)
        : {terminatingUnderOrder : bool, locallyConfluent : bool, confluent : bool} =
    let
      val _ = validateBudget ("Rewrite.checkConfluenceByNewman", bdg)
      val () = validateTrs trs0
      val sig0 = #sign trs0
      val () = TermOrder.validateOrder (sig0, ord)

      val terminating =
        List.all (fn r => TermOrder.greater (sig0, ord, #lhs r, #rhs r)) (#rules trs0)
      val lc = #joinable (isLocallyConfluent bdg trs0)
    in
      {
        terminatingUnderOrder = terminating,
        locallyConfluent = lc,
        confluent = terminating andalso lc
      }
    end
end
