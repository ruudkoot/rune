(* Equational completion procedures: Classic Knuth-Bendix (with step-level
   abstract KB rules), Huet's (1981) fair inter-reducing completion, Ordered /
   Unfailing Completion (Bachmair-Dershowitz-Plaisted), and Peterson-Stickel
   AC-Completion, with verifiable equational proof chains
   (docs/plans/lib/logic.md, M8). *)

(* Implements: COMPLETION *)
structure Completion :> COMPLETION =
struct
  type budget = {
    maxIterations : int,
    maxRules : int,
    maxEquations : int,
    maxTermNodes : int,
    rewriteSteps : int
  }

  datatype kb_step_kind =
      Deduce
    | Orient
    | Delete
    | Simplify
    | Compose
    | Collapse

  type kb_state = {
    sign : Signature.t,
    order : TermOrder.order_spec,
    equations : Term.equation list,
    rules : Rewrite.rule list
  }

  datatype eq_proof =
      JoinProof of {
        lhs : Term.t,
        rhs : Term.t,
        joinTerm : Term.t,
        leftProof : Rewrite.rewrite_proof,
        rightProof : Rewrite.rewrite_proof
      }
    | OrderedChain of {
        lhs : Term.t,
        rhs : Term.t,
        steps : (Term.t * string * bool * Term.pos * Term.subst * Term.t) list
      }

  datatype completion_result =
      Convergent of {
        rules : Rewrite.rule list,
        unorientable : Term.equation list,
        iterations : int
      }
    | FailedUnorientable of {
        equation : Term.equation,
        rules : Rewrite.rule list,
        iterations : int
      }
    | BudgetExhausted of {
        rules : Rewrite.rule list,
        pendingEquations : Term.equation list,
        iterations : int,
        reason : string
      }

  val defaultBudget : budget = {
    maxIterations = 2000,
    maxRules = 256,
    maxEquations = 1024,
    maxTermNodes = 50000,
    rewriteSteps = 10000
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

  fun compareTermPair ((a1, b1) : Term.t * Term.t, (a2, b2) : Term.t * Term.t) : order =
    case Term.compare (a1, a2) of
      EQUAL => Term.compare (b1, b2)
    | ord => ord

  fun compareStringPair ((a1, b1) : string * string, (a2, b2) : string * string) : order =
    case String.compare (a1, a2) of
      EQUAL => String.compare (b1, b2)
    | ord => ord

  fun validateBudget (ctx : string, bdg : budget) : int =
    if #maxIterations bdg < 0 then
      raise Signature.LogicError (ctx ^ ": budget maxIterations must be non-negative")
    else if #maxRules bdg <= 0 then
      raise Signature.LogicError (ctx ^ ": budget maxRules must be positive")
    else if #maxEquations bdg <= 0 then
      raise Signature.LogicError (ctx ^ ": budget maxEquations must be positive")
    else if #maxTermNodes bdg <= 0 then
      raise Signature.LogicError (ctx ^ ": budget maxTermNodes must be positive")
    else if #rewriteSteps bdg < 0 then
      raise Signature.LogicError (ctx ^ ": budget rewriteSteps must be non-negative")
    else
      Int.min (#maxTermNodes bdg, Term.maxTermNodes)

  fun validateEquations (ctx : string, sig0 : Signature.t, eqs : Term.equation list) : unit =
    List.app
      (fn (s, t) =>
         let
           val ss = Term.sortOf (sig0, s)
           val ts = Term.sortOf (sig0, t)
         in
           if ss <> ts then
             raise Signature.LogicError (ctx ^ ": equation sides have different sorts")
           else ()
         end)
      eqs

  fun checkSubstWellSorted (sig0 : Signature.t, sub : Term.subst) : bool =
    List.all
      (fn (v, rhs) =>
         let
           val _ = Signature.sortName (sig0, #sort v)
         in
           Term.sortOf (sig0, rhs) = #sort v
         end)
      (Term.substToList sub)

  fun termWithinLimit (maxNodes : int, tm : Term.t) : bool =
    Term.size tm <= maxNodes andalso Term.depth tm <= Term.maxTermDepth

  fun eqWithinLimit (maxNodes : int, (s, t) : Term.equation) : bool =
    termWithinLimit (maxNodes, s) andalso termWithinLimit (maxNodes, t)

  fun isNonVar (Term.Var _) = false
    | isNonVar (Term.App _) = true

  fun varsSubset (subVars : Term.var list, supVars : Term.var list) : bool =
    let
      val supSet =
        List.foldl (fn (v, acc) => avlInsert Term.compareVar (acc, v, ())) Empty supVars
    in
      List.all (fn v => avlMem Term.compareVar (supSet, v)) subVars
    end

  (* Canonicalize variables in `(s, t)` to `{name = "x", index = 0, 1, ...}` in preorder *)
  fun canonVarsPair (s : Term.t, t : Term.t) : Term.equation =
    let
      val nextIdx : int ref = ref 0
      val mapRef : (Term.var, Term.var) avl ref = ref Empty

      fun visit (tm : Term.t) : Term.t =
        case tm of
          Term.Var v =>
            (case avlLookup Term.compareVar (!mapRef, v) of
               SOME v' => Term.Var v'
             | NONE =>
                 let
                   val idx = !nextIdx
                   val () = nextIdx := idx + 1
                   val v' : Term.var = {name = "x", index = idx, sort = #sort v}
                 in
                   mapRef := avlInsert Term.compareVar (!mapRef, v, v');
                   Term.Var v'
                 end)
        | Term.App (f, args) => Term.App (f, List.map visit args)

      val s' = visit s
      val t' = visit t
    in
      (s', t')
    end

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

  fun unorderedVariantEq (e1 : Term.equation, (s2, t2) : Term.equation) : bool =
    variantPair (e1, (s2, t2)) orelse variantPair (e1, (t2, s2))

  fun addEqDedup (eq : Term.equation, eqs : Term.equation list) : Term.equation list =
    if List.exists (fn existing => unorderedVariantEq (existing, eq)) eqs then eqs
    else eq :: eqs

  fun eqWeight ((s, t) : Term.equation) : int = Term.size s + Term.size t

  fun ruleWeight (r : Rewrite.rule) : int = Term.size (#lhs r) + Term.size (#rhs r)

  fun pickSmallestEq (eqs : Term.equation list) : (Term.equation * Term.equation list) option =
    case eqs of
      [] => NONE
    | first :: rest =>
        let
          fun findBest ([], best, bestW, _) = (best, bestW)
            | findBest (e :: more, best, bestW, idx) =
                let
                  val w = eqWeight e
                in
                  if w < bestW orelse (w = bestW andalso compareTermPair (e, best) = LESS) then
                    findBest (more, e, w, idx + 1)
                  else
                    findBest (more, best, bestW, idx + 1)
                end
          val (bestEq, _) = findBest (rest, first, eqWeight first, 1)
          fun removeFirst ([], _) = []
            | removeFirst (e :: more, revPre) =
                if Term.equal (#1 e, #1 bestEq) andalso Term.equal (#2 e, #2 bestEq) then
                  List.revAppend (revPre, more)
                else
                  removeFirst (more, e :: revPre)
        in
          SOME (bestEq, removeFirst (eqs, []))
        end

  fun pickSmallestRule (rules : Rewrite.rule list) : (Rewrite.rule * Rewrite.rule list) option =
    case rules of
      [] => NONE
    | first :: rest =>
        let
          fun findBest ([], best, bestW) = best
            | findBest (r :: more, best, bestW) =
                let
                  val w = ruleWeight r
                in
                  if w < bestW
                     orelse (w = bestW
                             andalso compareTermPair ((#lhs r, #rhs r), (#lhs best, #rhs best)) = LESS) then
                    findBest (more, r, w)
                  else
                    findBest (more, best, bestW)
                end
          val bestR = findBest (rest, first, ruleWeight first)
          val rem = List.filter (fn r => #name r <> #name bestR) rules
        in
          SOME (bestR, rem)
        end

  fun freshRuleNameFromList (rules : Rewrite.rule list) : string =
    let
      val used =
        List.foldl (fn (r, acc) => avlInsert String.compare (acc, #name r, ())) Empty rules
      fun go k =
        let
          val cand = "R" ^ Int.toString k
        in
          if avlMem String.compare (used, cand) then go (k + 1) else cand
        end
    in
      go 1
    end

  fun nextRuleName (counter : int ref) : string =
    let
      val k = !counter
      val () = counter := k + 1
    in
      "R" ^ Int.toString k
    end

  (* ---- AC/C Helpers ---- *)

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

  fun flattenAc (acSym : Signature.symbol_id, tm : Term.t, acc : Term.t list) : Term.t list =
    case tm of
      Term.App (f, [a, b]) =>
        if f = acSym then flattenAc (acSym, a, flattenAc (acSym, b, acc))
        else tm :: acc
    | _ => tm :: acc

  fun rebuildAc (acSym : Signature.symbol_id, terms : Term.t list) : Term.t =
    case terms of
      [] => raise Signature.LogicError "Completion: internal empty AC term"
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
    if Term.equal (a, b) then true
    else
      case acTheoryOf sig0 of
        Unify.EmptyTheory => false
      | _ => Term.equal (canonAcC (sig0, a), canonAcC (sig0, b))

  (* ---- Incremental Critical Pair Generation (Syntactic & AC) ---- *)

  fun renameRuleApart (avoidVars : Term.var list, lhs : Term.t, rhs : Term.t) : Term.t * Term.t =
    let
      val (lhs', renSub) = Term.renameApart (avoidVars, lhs)
      val rhs' = Term.applySubst (renSub, rhs)
    in
      (lhs', rhs')
    end

  fun sameTopSym (Term.App (f, _), Term.App (g, _)) = f = g
    | sameTopSym _ = false

  fun syntacticCpsOneWay
        (sig0 : Signature.t,
         maxNodes : int,
         sameRule : bool,
         outerL : Term.t,
         outerR : Term.t,
         innerL : Term.t,
         innerR : Term.t) : Term.equation list =
    let
      val (l1, r1) = renameRuleApart (Term.vars innerL, outerL, outerR)
      val positions = Term.nonVarPositions l1

      fun collect ([], acc) = acc
        | collect (p :: rest, acc) =
            if sameRule andalso List.null p then collect (rest, acc)
            else
              let
                val sub = Term.subtermAt (l1, p)
              in
                if not (sameTopSym (sub, innerL)) then collect (rest, acc)
                else
                  case Unify.unify (sig0, sub, innerL) of
                    NONE => collect (rest, acc)
                  | SOME mgu =>
                      (let
                         val left = Term.applySubst (mgu, r1)
                         val right = Term.applySubst (mgu, Term.replaceAt (l1, p, innerR))
                       in
                         if Term.equal (left, right) then collect (rest, acc)
                         else if not (eqWithinLimit (maxNodes, (left, right))) then
                           collect (rest, acc)
                         else
                           collect (rest, canonVarsPair (left, right) :: acc)
                       end
                       handle Signature.LogicError _ => collect (rest, acc))
              end
    in
      collect (positions, [])
    end

  fun syntacticCpsAgainst
        (sig0 : Signature.t, maxNodes : int, rNew : Rewrite.rule, others : Rewrite.rule list)
        : Term.equation list =
    let
      val selfCps =
        syntacticCpsOneWay (sig0, maxNodes, true, #lhs rNew, #rhs rNew, #lhs rNew, #rhs rNew)
      val pairCps =
        List.foldl
          (fn (r, acc) =>
             let
               val c1 = syntacticCpsOneWay (sig0, maxNodes, false, #lhs rNew, #rhs rNew, #lhs r, #rhs r)
               val c2 = syntacticCpsOneWay (sig0, maxNodes, false, #lhs r, #rhs r, #lhs rNew, #rhs rNew)
             in
               c1 @ c2 @ acc
             end)
          selfCps
          others
    in
      pairCps
    end

  (* ---- Fast Syntactic Matching & Bounded Normalization (Validated Internal Rules) ---- *)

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
      | SOME env =>
          SOME
            (avlFoldr
               (fn (v, rhs, acc) =>
                  if Term.equal (rhs, Term.Var v) then acc
                  else Term.extendSubst (acc, v, rhs))
               Term.emptySubst
               env)
    end

  fun stepSyntacticFast (maxNodes : int, rules : Rewrite.rule list, rootTm : Term.t)
        : Term.t option =
    let
      fun tryRules ([], _) = NONE
        | tryRules (r :: rest, node) =
            (case matchFast (#lhs r, node) of
               NONE => tryRules (rest, node)
             | SOME sub =>
                 let
                   val rhsInst = Term.applySubst (sub, #rhs r)
                 in
                   if termWithinLimit (maxNodes, rhsInst) then SOME rhsInst
                   else raise Signature.LogicError "Completion: maximum term node count exceeded"
                 end)

      fun searchChildren (f : Signature.symbol_id, args : Term.t list) : Term.t option =
        let
          fun go ([], _) = NONE
            | go (a :: rest, revPre) =
                (case search a of
                   NONE => go (rest, a :: revPre)
                 | SOME a' => SOME (Term.App (f, List.revAppend (revPre, a' :: rest))))
        in
          go (args, [])
        end

      and search (node : Term.t) : Term.t option =
        case node of
          Term.Var _ => NONE
        | Term.App (f, args) =>
            (case searchChildren (f, args) of
               SOME res => SOME res
             | NONE => tryRules (rules, node))
    in
      case search rootTm of
        NONE => NONE
      | SOME res =>
          if termWithinLimit (maxNodes, res) then SOME res
          else raise Signature.LogicError "Completion: maximum term node count exceeded"
    end

  datatype norm_res =
      NormOk of Term.t
    | NormOverflow of string

  fun normalizeSafe (rewBdg : Rewrite.rewrite_budget, trs : Rewrite.trs, tm : Term.t) : norm_res =
    (let
       val maxSteps = #maxSteps rewBdg
       val maxNodes = Int.min (#maxTermNodes rewBdg, Term.maxTermNodes)
       val rules = #rules trs

       fun loop (curr : Term.t, n : int) : norm_res =
         case stepSyntacticFast (maxNodes, rules, curr) of
           NONE => NormOk curr
         | SOME next =>
             if n >= maxSteps then NormOverflow "maximum rewrite step budget exceeded"
             else loop (next, n + 1)
     in
       if not (termWithinLimit (maxNodes, tm)) then
         NormOverflow "maximum term node count exceeded"
       else
         loop (tm, 0)
     end)
    handle Signature.LogicError msg => NormOverflow msg

  fun normalizeAcSafe (rewBdg : Rewrite.rewrite_budget, trs : Rewrite.trs, tm : Term.t) : norm_res =
    NormOk (#finish (Rewrite.normalizeAc rewBdg (trs, tm)))
    handle Signature.LogicError msg => NormOverflow msg

  (* ---- 1. Abstract Knuth-Bendix Single Step (`kbStep`) ---- *)

  fun kbStep (st : kb_state) : (kb_step_kind * kb_state) option =
    let
      val sig0 = #sign st
      val ord = #order st
      val eqs = #equations st
      val rules = #rules st
      val () = TermOrder.validateOrder (sig0, ord)
      val trs : Rewrite.trs = {sign = sig0, rules = rules}
      val () = Rewrite.validateTrs trs
      val () = validateEquations ("Completion.kbStep", sig0, eqs)

      (* 1. Delete: remove first trivial equation s = s *)
      fun tryDelete ([], _) = NONE
        | tryDelete ((s, t) :: rest, revPre) =
            if Term.equal (s, t) then
              SOME (Delete, {sign = sig0, order = ord,
                             equations = List.revAppend (revPre, rest),
                             rules = rules})
            else
              tryDelete (rest, (s, t) :: revPre)

      (* 2. Simplify: reduce either side of first reducible equation under R *)
      fun trySimplify ([], _) = NONE
        | trySimplify ((s, t) :: rest, revPre) =
            (case Rewrite.step Rewrite.Innermost (trs, s) of
               SOME {result = s', ...} =>
                 SOME (Simplify,
                       {sign = sig0, order = ord,
                        equations = List.revAppend (revPre, (s', t) :: rest),
                        rules = rules})
             | NONE =>
                 (case Rewrite.step Rewrite.Innermost (trs, t) of
                    SOME {result = t', ...} =>
                      SOME (Simplify,
                            {sign = sig0, order = ord,
                             equations = List.revAppend (revPre, (s, t') :: rest),
                             rules = rules})
                  | NONE => trySimplify (rest, (s, t) :: revPre)))

      (* 3. Compose: reduce RHS of first rule under R *)
      fun tryCompose ([], _) = NONE
        | tryCompose (r :: rest, revPre) =
            (case Rewrite.step Rewrite.Innermost (trs, #rhs r) of
               SOME {result = rhs', ...} =>
                 let
                   val r' : Rewrite.rule = {name = #name r, lhs = #lhs r, rhs = rhs'}
                 in
                   SOME (Compose,
                         {sign = sig0, order = ord,
                          equations = eqs,
                          rules = List.revAppend (revPre, r' :: rest)})
                 end
             | NONE => tryCompose (rest, r :: revPre))

      (* 4. Collapse: reduce LHS of rule r by another rule r' with strict encompassment *)
      fun tryCollapse () =
        let
          val indexed : (int * Rewrite.rule) list =
            let
              fun num ([], _) = []
                | num (r :: more, i) = (i, r) :: num (more, i + 1)
            in
              num (rules, 0)
            end

          fun canCollapseWith (i : int, r : Rewrite.rule, j : int, r' : Rewrite.rule)
                : Term.t option =
            if i = j then NONE
            else
              case Rewrite.step Rewrite.Innermost ({sign = sig0, rules = [r']}, #lhs r) of
                NONE => NONE
              | SOME {pos, result = lhs', ...} =>
                  if not (List.null pos) then SOME lhs'
                  else if not (Term.variant (#lhs r, #lhs r')) then SOME lhs'
                  else if j < i then SOME lhs'
                  else NONE

          fun findTarget [] = NONE
            | findTarget ((i, r) :: rest) =
                let
                  fun findReducer [] = NONE
                    | findReducer ((j, r') :: more) =
                        (case canCollapseWith (i, r, j, r') of
                           SOME lhs' => SOME (r, lhs')
                         | NONE => findReducer more)
                in
                  case findReducer indexed of
                    SOME (targetR, lhs') => SOME (targetR, lhs')
                  | NONE => findTarget rest
                end
        in
          case findTarget indexed of
            NONE => NONE
          | SOME (targetR, lhs') =>
              let
                val remRules = List.filter (fn r => #name r <> #name targetR) rules
                val newEqs = eqs @ [(lhs', #rhs targetR)]
              in
                SOME (Collapse,
                      {sign = sig0, order = ord, equations = newEqs, rules = remRules})
              end
        end

      (* 5. Orient: orient smallest orientable equation into a rule *)
      fun tryOrient () =
        let
          fun findBest ([], _, best) = best
            | findBest ((s, t) :: rest, idx, best) =
                (case TermOrder.orient (sig0, ord, (s, t)) of
                   TermOrder.Unorientable => findBest (rest, idx + 1, best)
                 | dir =>
                     let
                       val w = eqWeight (s, t)
                       val (lhs, rhs) =
                         case dir of
                           TermOrder.OrientLR => (s, t)
                         | TermOrder.OrientRL => (t, s)
                         | TermOrder.Unorientable => (s, t)
                     in
                       case best of
                         NONE => findBest (rest, idx + 1, SOME (idx, w, lhs, rhs))
                       | SOME (_, bw, bLhs, bRhs) =>
                           if w < bw
                              orelse (w = bw andalso compareTermPair ((lhs, rhs), (bLhs, bRhs)) = LESS) then
                             findBest (rest, idx + 1, SOME (idx, w, lhs, rhs))
                           else
                             findBest (rest, idx + 1, best)
                     end)

          fun dropAt ([], _, _, revPre) = List.rev revPre
            | dropAt (e :: rest, idx, target, revPre) =
                if idx = target then List.revAppend (revPre, rest)
                else dropAt (rest, idx + 1, target, e :: revPre)
        in
          case findBest (eqs, 0, NONE) of
            NONE => NONE
          | SOME (idx, _, lhs, rhs) =>
              let
                val r : Rewrite.rule = {name = freshRuleNameFromList rules, lhs = lhs, rhs = rhs}
              in
                SOME (Orient,
                      {sign = sig0, order = ord,
                       equations = dropAt (eqs, 0, idx, []),
                       rules = rules @ [r]})
              end
        end

      (* 6. Deduce: add smallest unjoined critical pair not already in equations *)
      fun tryDeduce () =
        let
          val cps = Rewrite.criticalPairs trs
          fun findBest ([], best) = best
            | findBest (cp :: rest, best) =
                let
                  val rawPair = canonVarsPair (#left cp, #right cp)
                  val (nl, nr) =
                    (case (normalizeSafe (Rewrite.defaultBudget, trs, #1 rawPair),
                           normalizeSafe (Rewrite.defaultBudget, trs, #2 rawPair)) of
                       (NormOk a, NormOk b) => (a, b)
                     | _ => rawPair)
                in
                  if Term.equal (nl, nr) then findBest (rest, best)
                  else if List.exists (fn e => unorderedVariantEq (e, rawPair)) eqs
                          orelse List.exists (fn e => unorderedVariantEq (e, (nl, nr))) eqs then
                    findBest (rest, best)
                  else
                    let
                      val w = eqWeight rawPair
                    in
                      case best of
                        NONE => findBest (rest, SOME (w, rawPair))
                      | SOME (bw, bp) =>
                          if w < bw orelse (w = bw andalso compareTermPair (rawPair, bp) = LESS) then
                            findBest (rest, SOME (w, rawPair))
                          else
                            findBest (rest, best)
                    end
                end
        in
          case findBest (cps, NONE) of
            NONE => NONE
          | SOME (_, newEq) =>
              SOME (Deduce,
                    {sign = sig0, order = ord, equations = eqs @ [newEq], rules = rules})
        end
    in
      case tryDelete (eqs, []) of
        SOME res => SOME res
      | NONE =>
          (case trySimplify (eqs, []) of
             SOME res => SOME res
           | NONE =>
               (case tryCompose (rules, []) of
                  SOME res => SOME res
                | NONE =>
                    (case tryCollapse () of
                       SOME res => SOME res
                     | NONE =>
                         (case tryOrient () of
                            SOME res => SOME res
                          | NONE => tryDeduce ()))))
    end

  (* ---- Shared Inter-Reduction Helper (Syntactic) ---- *)

  datatype inter_res =
      InterOk of Rewrite.rule list * Term.equation list
    | InterOverflow of string

  fun interReduceSyntactic
        (sig0 : Signature.t,
         rewBdg : Rewrite.rewrite_budget,
         newRule : Rewrite.rule,
         allRulesForCompose : Rewrite.rule list,
         targetRules : Rewrite.rule list,
         initCollapsed : Term.equation list) : inter_res =
    let
      val maxNodes = Int.min (#maxTermNodes rewBdg, Term.maxTermNodes)
      val fullTrs : Rewrite.trs = {sign = sig0, rules = allRulesForCompose}

      fun go ([], revKept, collapsed) = InterOk (List.rev revKept, collapsed)
        | go (r :: rest, revKept, collapsed) =
            let
              val collapseRes =
                (SOME (stepSyntacticFast (maxNodes, [newRule], #lhs r)))
                handle Signature.LogicError _ => NONE
            in
              case collapseRes of
                NONE => InterOverflow "maximum term node count exceeded during collapse"
              | SOME (SOME lhs') =>
                  let
                    val eq = canonVarsPair (lhs', #rhs r)
                  in
                    go (rest, revKept, addEqDedup (eq, collapsed))
                  end
              | SOME NONE =>
                  (case normalizeSafe (rewBdg, fullTrs, #rhs r) of
                     NormOverflow msg => InterOverflow msg
                   | NormOk rhs' =>
                       let
                         val r' : Rewrite.rule = {name = #name r, lhs = #lhs r, rhs = rhs'}
                       in
                         go (rest, r' :: revKept, collapsed)
                       end)
            end
    in
      go (targetRules, [], initCollapsed)
    end

  (* ---- 2. Classic Knuth-Bendix Completion (`classicKnuthBendix`) ---- *)

  fun classicKnuthBendix
        (bdg : budget)
        (sig0 : Signature.t, ord : TermOrder.order_spec, eqs0 : Term.equation list)
        : completion_result =
    let
      val effMaxNodes = validateBudget ("Completion.classicKnuthBendix", bdg)
      val () = TermOrder.validateOrder (sig0, ord)
      val () = validateEquations ("Completion.classicKnuthBendix", sig0, eqs0)
      val rewBdg : Rewrite.rewrite_budget = {
        maxSteps = #rewriteSteps bdg,
        maxTermNodes = effMaxNodes
      }
      val nextId : int ref = ref 1

      val initEqs =
        List.foldl (fn (e, acc) => addEqDedup (canonVarsPair e, acc)) [] eqs0

      fun loop
            (eqs : Term.equation list,
             rules : Rewrite.rule list,
             donePairs : (string * string, unit) avl,
             iter : int) : completion_result =
        if List.length rules > #maxRules bdg then
          BudgetExhausted {
            rules = rules,
            pendingEquations = eqs,
            iterations = iter,
            reason = "maxRules budget exceeded"
          }
        else if List.length eqs > #maxEquations bdg then
          BudgetExhausted {
            rules = rules,
            pendingEquations = eqs,
            iterations = iter,
            reason = "maxEquations budget exceeded"
          }
        else
          case pickSmallestEq eqs of
            SOME ((s, t), restEqs) =>
              if iter >= #maxIterations bdg then
                BudgetExhausted {
                  rules = rules,
                  pendingEquations = eqs,
                  iterations = iter,
                  reason = "maxIterations budget exceeded"
                }
              else
                let
                  val trs : Rewrite.trs = {sign = sig0, rules = rules}
                in
                  case (normalizeSafe (rewBdg, trs, s), normalizeSafe (rewBdg, trs, t)) of
                    (NormOverflow msg, _) =>
                      BudgetExhausted {
                        rules = rules,
                        pendingEquations = eqs,
                        iterations = iter + 1,
                        reason = msg
                      }
                  | (_, NormOverflow msg) =>
                      BudgetExhausted {
                        rules = rules,
                        pendingEquations = eqs,
                        iterations = iter + 1,
                        reason = msg
                      }
                  | (NormOk s', NormOk t') =>
                      if Term.equal (s', t') then
                        loop (restEqs, rules, donePairs, iter + 1)
                      else if not (eqWithinLimit (effMaxNodes, (s', t'))) then
                        BudgetExhausted {
                          rules = rules,
                          pendingEquations = (s', t') :: restEqs,
                          iterations = iter + 1,
                          reason = "maxTermNodes budget exceeded"
                        }
                      else
                        (case TermOrder.orient (sig0, ord, (s', t')) of
                           TermOrder.Unorientable =>
                             FailedUnorientable {
                               equation = (s', t'),
                               rules = rules,
                               iterations = iter + 1
                             }
                         | orientDir =>
                             let
                               val (lhs, rhs) =
                                 case orientDir of
                                   TermOrder.OrientLR => canonVarsPair (s', t')
                                 | TermOrder.OrientRL => canonVarsPair (t', s')
                                 | TermOrder.Unorientable => canonVarsPair (s', t')
                               val newRule : Rewrite.rule = {
                                 name = nextRuleName nextId,
                                 lhs = lhs,
                                 rhs = rhs
                               }
                               val withNew = newRule :: rules
                             in
                               case interReduceSyntactic
                                      (sig0, rewBdg, newRule, withNew, rules, restEqs) of
                                 InterOverflow msg =>
                                   BudgetExhausted {
                                     rules = rules,
                                     pendingEquations = (s', t') :: restEqs,
                                     iterations = iter + 1,
                                     reason = msg
                                   }
                               | InterOk (keptRules, eqsAfterCollapse) =>
                                   let
                                     val rules' = keptRules @ [newRule]
                                     val cps =
                                       syntacticCpsAgainst (sig0, effMaxNodes, newRule, keptRules)
                                     val done1 =
                                       List.foldl
                                         (fn (r, acc) =>
                                            let
                                              val a1 =
                                                avlInsert compareStringPair
                                                  (acc, (#name newRule, #name r), ())
                                            in
                                              avlInsert compareStringPair
                                                (a1, (#name r, #name newRule), ())
                                            end)
                                         (avlInsert compareStringPair
                                            (donePairs, (#name newRule, #name newRule), ()))
                                         keptRules
                                     val eqs' =
                                       List.foldl
                                         (fn (cpEq, acc) => addEqDedup (cpEq, acc))
                                         eqsAfterCollapse
                                         cps
                                   in
                                     loop (eqs', rules', done1, iter + 1)
                                   end
                             end)
                end
          | NONE =>
              (* Verify no unchecked critical pairs remain *)
              let
                val missing : Term.equation list ref = ref []
                val done2 : (string * string, unit) avl ref = ref donePairs
                val () =
                  List.app
                    (fn r1 =>
                       List.app
                         (fn r2 =>
                            if avlMem compareStringPair (!done2, (#name r1, #name r2)) then ()
                            else
                              let
                                val () =
                                  done2 :=
                                    avlInsert compareStringPair (!done2, (#name r1, #name r2), ())
                                val cps =
                                  syntacticCpsOneWay
                                    (sig0, effMaxNodes, #name r1 = #name r2,
                                     #lhs r1, #rhs r1, #lhs r2, #rhs r2)
                              in
                                List.app (fn e => missing := addEqDedup (e, !missing)) cps
                              end)
                         rules)
                    rules
              in
                case !missing of
                  [] => Convergent {rules = rules, unorientable = [], iterations = iter}
                | moreEqs => loop (moreEqs, rules, !done2, iter)
              end
    in
      loop (initEqs, [], Empty, 0)
    end

  (* ---- 3. Huet's (1981) Fair Marked/Unmarked Completion (`huetCompletion`) ---- *)

  fun huetCompletion
        (bdg : budget)
        (sig0 : Signature.t, ord : TermOrder.order_spec, eqs0 : Term.equation list)
        : completion_result =
    let
      val effMaxNodes = validateBudget ("Completion.huetCompletion", bdg)
      val () = TermOrder.validateOrder (sig0, ord)
      val () = validateEquations ("Completion.huetCompletion", sig0, eqs0)
      val rewBdg : Rewrite.rewrite_budget = {
        maxSteps = #rewriteSteps bdg,
        maxTermNodes = effMaxNodes
      }
      val nextId : int ref = ref 1

      val initEqs =
        List.foldl (fn (e, acc) => addEqDedup (canonVarsPair e, acc)) [] eqs0

      fun loop
            (eqs : Term.equation list,
             rUnmarked : Rewrite.rule list,
             rMarked : Rewrite.rule list,
             iter : int) : completion_result =
        let
          val rAll = rUnmarked @ rMarked
        in
          if List.length rAll > #maxRules bdg then
            BudgetExhausted {
              rules = rAll,
              pendingEquations = eqs,
              iterations = iter,
              reason = "maxRules budget exceeded"
            }
          else if List.length eqs > #maxEquations bdg then
            BudgetExhausted {
              rules = rAll,
              pendingEquations = eqs,
              iterations = iter,
              reason = "maxEquations budget exceeded"
            }
          else
            case pickSmallestEq eqs of
              SOME ((s, t), restEqs) =>
                if iter >= #maxIterations bdg then
                  BudgetExhausted {
                    rules = rAll,
                    pendingEquations = eqs,
                    iterations = iter,
                    reason = "maxIterations budget exceeded"
                  }
                else
                  let
                    val trs : Rewrite.trs = {sign = sig0, rules = rAll}
                  in
                    case (normalizeSafe (rewBdg, trs, s), normalizeSafe (rewBdg, trs, t)) of
                      (NormOverflow msg, _) =>
                        BudgetExhausted {
                          rules = rAll,
                          pendingEquations = eqs,
                          iterations = iter + 1,
                          reason = msg
                        }
                    | (_, NormOverflow msg) =>
                        BudgetExhausted {
                          rules = rAll,
                          pendingEquations = eqs,
                          iterations = iter + 1,
                          reason = msg
                        }
                    | (NormOk s', NormOk t') =>
                        if Term.equal (s', t') then
                          loop (restEqs, rUnmarked, rMarked, iter + 1)
                        else if not (eqWithinLimit (effMaxNodes, (s', t'))) then
                          BudgetExhausted {
                            rules = rAll,
                            pendingEquations = (s', t') :: restEqs,
                            iterations = iter + 1,
                            reason = "maxTermNodes budget exceeded"
                          }
                        else
                          (case TermOrder.orient (sig0, ord, (s', t')) of
                             TermOrder.Unorientable =>
                               FailedUnorientable {
                                 equation = (s', t'),
                                 rules = rAll,
                                 iterations = iter + 1
                               }
                           | orientDir =>
                               let
                                 val (lhs, rhs) =
                                   case orientDir of
                                     TermOrder.OrientLR => canonVarsPair (s', t')
                                   | TermOrder.OrientRL => canonVarsPair (t', s')
                                   | TermOrder.Unorientable => canonVarsPair (s', t')
                                 val newRule : Rewrite.rule = {
                                   name = nextRuleName nextId,
                                   lhs = lhs,
                                   rhs = rhs
                                 }
                                 val withNew = newRule :: rAll
                               in
                                 case interReduceSyntactic
                                        (sig0, rewBdg, newRule, withNew, rUnmarked, restEqs) of
                                   InterOverflow msg =>
                                     BudgetExhausted {
                                       rules = rAll,
                                       pendingEquations = (s', t') :: restEqs,
                                       iterations = iter + 1,
                                       reason = msg
                                     }
                                 | InterOk (rUnm', eqs1) =>
                                     (case interReduceSyntactic
                                             (sig0, rewBdg, newRule, withNew, rMarked, eqs1) of
                                        InterOverflow msg =>
                                          BudgetExhausted {
                                            rules = rAll,
                                            pendingEquations = (s', t') :: restEqs,
                                            iterations = iter + 1,
                                            reason = msg
                                          }
                                      | InterOk (rMrk', eqs2) =>
                                          loop (eqs2, rUnm' @ [newRule], rMrk', iter + 1))
                               end)
                  end
            | NONE =>
                (* Phase B: E is empty; pick minimal-size unmarked rule and deduce CPs *)
                (case pickSmallestRule rUnmarked of
                   NONE =>
                     Convergent {rules = rMarked, unorientable = [], iterations = iter}
                 | SOME (rMin, restUnmarked) =>
                     if iter >= #maxIterations bdg then
                       BudgetExhausted {
                         rules = rAll,
                         pendingEquations = [],
                         iterations = iter,
                         reason = "maxIterations budget exceeded"
                       }
                     else
                       let
                         val cps = syntacticCpsAgainst (sig0, effMaxNodes, rMin, rMarked)
                         val eqs' =
                           List.foldl (fn (e, acc) => addEqDedup (e, acc)) [] cps
                       in
                         loop (eqs', restUnmarked, rMarked @ [rMin], iter + 1)
                       end)
        end
    in
      loop (initEqs, [], [], 0)
    end

  (* ---- 4. Ordered / Unfailing Completion (Bachmair-Dershowitz-Plaisted 1989) ---- *)

  (* Conservative extension of `ord` with a strict ranking on variables ONLY
     (never assumes any variable > or < any signature symbol).
     Sound by stability for every ground substitution respecting the variable ranking. *)
  fun buildPrecedenceMap (prec : TermOrder.precedence) : (Signature.symbol_id, int) avl =
    let
      fun go ([], _, acc) = acc
        | go (sym :: rest, rank, acc) =
            go (rest, rank + 1, avlInsert Signature.compareSymbol (acc, sym, rank))
    in
      go (prec, 0, Empty)
    end

  fun precGreater (ranks : (Signature.symbol_id, int) avl,
                   f : Signature.symbol_id,
                   g : Signature.symbol_id) : bool =
    if f = g then false
    else
      case (avlLookup Signature.compareSymbol (ranks, f),
            avlLookup Signature.compareSymbol (ranks, g)) of
        (SOME rf, SOME rg) => rf < rg
      | _ => false

  fun removeOneTerm (x : Term.t, ys : Term.t list) : Term.t list option =
    let
      fun go ([], _) = NONE
        | go (y :: rest, revPre) =
            if Term.equal (x, y) then SOME (List.revAppend (revPre, rest))
            else go (rest, y :: revPre)
    in
      go (ys, [])
    end

  fun multisetDiff (ms : Term.t list, ns : Term.t list) : Term.t list * Term.t list =
    let
      fun go ([], nRem, revM) = (List.rev revM, nRem)
        | go (m :: mRest, nRem, revM) =
            (case removeOneTerm (m, nRem) of
               SOME nRem' => go (mRest, nRem', revM)
             | NONE => go (mRest, nRem, m :: revM))
    in
      go (ms, ns, [])
    end

  fun gtWithVarRank
        (sig0 : Signature.t,
         ord : TermOrder.order_spec,
         varRanks : (Term.var, int) avl,
         s0 : Term.t,
         t0 : Term.t) : bool =
    case varRanks of
      Empty => TermOrder.greater (sig0, ord, s0, t0)
    | _ =>
        let
          fun varGt (u : Term.var, v : Term.var) : bool =
            case (avlLookup Term.compareVar (varRanks, u),
                  avlLookup Term.compareVar (varRanks, v)) of
              (SOME ru, SOME rv) => ru < rv
            | _ => false

          fun lpoVarGt (ranks : (Signature.symbol_id, int) avl) : bool =
            let
              val memo : (Term.t * Term.t, bool) avl ref = ref Empty

              fun gt (s : Term.t, t : Term.t) : bool =
                if Term.equal (s, t) then false
                else
                  case (s, t) of
                    (Term.Var u, Term.Var v) => varGt (u, v)
                  | (Term.Var _, Term.App _) => false
                  | (Term.App (_, ss), Term.Var x) =>
                      Term.occurs (x, s) orelse List.exists (fn si => gt (si, t)) ss
                  | (Term.App (f, ss), Term.App (g, ts)) =>
                      (case avlLookup compareTermPair (!memo, (s, t)) of
                         SOME ans => ans
                       | NONE =>
                           let
                             val lpo2a =
                               List.exists (fn si => Term.equal (si, t) orelse gt (si, t)) ss
                             val ans =
                               if lpo2a then true
                               else if precGreater (ranks, f, g) then
                                 List.all (fn tj => gt (s, tj)) ts
                               else if f = g then
                                 gtLex (s, ss, ts)
                               else
                                 false
                           in
                             memo := avlInsert compareTermPair (!memo, (s, t), ans);
                             ans
                           end)

              and gtLex (_ : Term.t, [], []) = false
                | gtLex (s, si :: sRest, ti :: tRest) =
                    if Term.equal (si, ti) then gtLex (s, sRest, tRest)
                    else if gt (si, ti) then List.all (fn tj => gt (s, tj)) tRest
                    else false
                | gtLex _ = false
            in
              gt (s0, t0)
            end

          fun mpoVarGt (ranks : (Signature.symbol_id, int) avl) : bool =
            let
              val memo : (Term.t * Term.t, bool) avl ref = ref Empty

              fun gt (s : Term.t, t : Term.t) : bool =
                if Term.equal (s, t) then false
                else
                  case (s, t) of
                    (Term.Var u, Term.Var v) => varGt (u, v)
                  | (Term.Var _, Term.App _) => false
                  | (Term.App (_, ss), Term.Var x) =>
                      Term.occurs (x, s) orelse List.exists (fn si => gt (si, t)) ss
                  | (Term.App (f, ss), Term.App (g, ts)) =>
                      (case avlLookup compareTermPair (!memo, (s, t)) of
                         SOME ans => ans
                       | NONE =>
                           let
                             val mpo2a =
                               List.exists (fn si => Term.equal (si, t) orelse gt (si, t)) ss
                             val ans =
                               if mpo2a then true
                               else if precGreater (ranks, f, g) then
                                 List.all (fn tj => gt (s, tj)) ts
                               else if f = g then
                                 gtMul (ss, ts)
                               else
                                 false
                           in
                             memo := avlInsert compareTermPair (!memo, (s, t), ans);
                             ans
                           end)

              and gtMul (ms : Term.t list, ns : Term.t list) : bool =
                let
                  val (mDiff, nDiff) = multisetDiff (ms, ns)
                in
                  case mDiff of
                    [] => false
                  | _ => List.all (fn y => List.exists (fn x => gt (x, y)) mDiff) nDiff
                end
            in
              gt (s0, t0)
            end

          fun kboVarGt
                (ranks : (Signature.symbol_id, int) avl,
                 weights : TermOrder.kbo_weights) : bool =
            let
              val wMap =
                List.foldl
                  (fn ((sym, w), acc) => avlInsert Signature.compareSymbol (acc, sym, w))
                  Empty
                  (#symbolWeights weights)
              val w0Big = IntInf.fromInt (#varWeight weights)
              val defW = #defaultWeight weights
              fun weightOf sym =
                case avlLookup Signature.compareSymbol (wMap, sym) of
                  SOME w => w
                | NONE => defW

              fun addVarCount (v : Term.var, delta : int, counts : (Term.var, int) avl) =
                let
                  val prev =
                    case avlLookup Term.compareVar (counts, v) of
                      SOME c => c
                    | NONE => 0
                in
                  avlInsert Term.compareVar (counts, v, prev + delta)
                end

              fun analyze (tm : Term.t, sgn : int, wAcc : IntInf.int, counts : (Term.var, int) avl) =
                case tm of
                  Term.Var v =>
                    (IntInf.+ (wAcc, if sgn > 0 then w0Big else IntInf.~ w0Big),
                     addVarCount (v, sgn, counts))
                | Term.App (f, args) =>
                    let
                      val wf = IntInf.fromInt (weightOf f)
                      val w1 = IntInf.+ (wAcc, if sgn > 0 then wf else IntInf.~ wf)
                    in
                      List.foldl
                        (fn (a, (wa, cs)) => analyze (a, sgn, wa, cs))
                        (w1, counts)
                        args
                    end

              fun allZero counts = avlFoldr (fn (_, c, ok) => ok andalso c = 0) true counts
              fun allNonNeg counts = avlFoldr (fn (_, c, ok) => ok andalso c >= 0) true counts

              fun gt (s : Term.t, t : Term.t) : bool =
                if Term.equal (s, t) then false
                else
                  case (s, t) of
                    (Term.Var u, Term.Var v) => varGt (u, v)
                  | (Term.Var _, Term.App _) => false
                  | (Term.App (_, ss), Term.Var x) =>
                      Term.occurs (x, s) orelse List.exists (fn si => gt (si, t)) ss
                  | (Term.App (f, ss), Term.App (g, ts)) =>
                      let
                        val (wS, cS) = analyze (s, 1, IntInf.fromInt 0, Empty)
                        val (wDiff, cDiff) = analyze (t, ~1, wS, cS)
                      in
                        if allNonNeg cDiff andalso IntInf.> (wDiff, IntInf.fromInt 0) then true
                        else if IntInf.compare (wDiff, IntInf.fromInt 0) = EQUAL andalso allZero cDiff then
                          if precGreater (ranks, f, g) then true
                          else if f = g then gtLex (ss, ts)
                          else false
                        else
                          TermOrder.greater (sig0, ord, s, t)
                      end

              and gtLex ([], []) = false
                | gtLex (si :: sRest, ti :: tRest) =
                    if Term.equal (si, ti) then gtLex (sRest, tRest)
                    else gt (si, ti)
                | gtLex _ = false
            in
              gt (s0, t0)
            end
        in
          case ord of
            TermOrder.Lpo prec => lpoVarGt (buildPrecedenceMap prec)
          | TermOrder.Mpo prec => mpoVarGt (buildPrecedenceMap prec)
          | TermOrder.Kbo {precedence, weights} =>
              kboVarGt (buildPrecedenceMap precedence, weights)
        end

  type ordered_step = Term.t * string * bool * Term.pos * Term.subst * Term.t

  fun stepOrdered
        (sig0 : Signature.t,
         ord : TermOrder.order_spec,
         varRanks : (Term.var, int) avl,
         maxNodes : int,
         rules : Rewrite.rule list,
         unorientable : Term.equation list,
         rootTm : Term.t) : ordered_step option =
    let
      fun tryRules ([], _) = NONE
        | tryRules (r :: rest, subtm) =
            (case matchFast (#lhs r, subtm) of
               NONE => tryRules (rest, subtm)
             | SOME sub =>
                 (let
                    val rhsInst = Term.applySubst (sub, #rhs r)
                  in
                    if termWithinLimit (maxNodes, rhsInst) then
                      SOME (#name r, true, sub, rhsInst)
                    else
                      raise Signature.LogicError "Completion: maximum term node count exceeded"
                  end))

      fun tryUnorientable ([], _, _) = NONE
        | tryUnorientable ((u, v) :: rest, idx, subtm) =
            let
              val uVars = Term.vars u
              val vVars = Term.vars v
              val lbl = "U" ^ Int.toString idx

              fun tryDir (pat : Term.t, rep : Term.t, patVars : Term.var list, repVars : Term.var list,
                          fwd : bool) =
                if not (isNonVar pat) orelse not (varsSubset (repVars, patVars)) then NONE
                else
                  case matchFast (pat, subtm) of
                    NONE => NONE
                  | SOME sub =>
                      let
                        val repInst = Term.applySubst (sub, rep)
                      in
                        if not (termWithinLimit (maxNodes, repInst)) then
                          raise Signature.LogicError "Completion: maximum term node count exceeded"
                        else if gtWithVarRank (sig0, ord, varRanks, subtm, repInst) then
                          SOME (lbl, fwd, sub, repInst)
                        else
                          NONE
                      end
            in
              case tryDir (u, v, uVars, vVars, true) of
                SOME ans => SOME ans
              | NONE =>
                  (case tryDir (v, u, vVars, uVars, false) of
                     SOME ans => SOME ans
                   | NONE => tryUnorientable (rest, idx + 1, subtm))
            end

      fun tryAtNode (node : Term.t) =
        case node of
          Term.Var _ => NONE
        | Term.App _ =>
            (case tryRules (rules, node) of
               SOME ans => SOME ans
             | NONE => tryUnorientable (unorientable, 1, node))

      fun searchChildren (f : Signature.symbol_id, args : Term.t list)
            : (string * bool * Term.pos * Term.subst * Term.t) option =
        let
          fun go ([], _, _) = NONE
            | go (a :: rest, idx, revPre) =
                (case search a of
                   NONE => go (rest, idx + 1, a :: revPre)
                 | SOME (lbl, fwd, subPos, sub, a') =>
                     SOME (lbl, fwd, idx :: subPos, sub,
                           Term.App (f, List.revAppend (revPre, a' :: rest))))
        in
          go (args, 0, [])
        end

      and search (node : Term.t) : (string * bool * Term.pos * Term.subst * Term.t) option =
        let
          val childRes =
            case node of
              Term.Var _ => NONE
            | Term.App (f, args) => searchChildren (f, args)
        in
          case childRes of
            SOME res => SOME res
          | NONE =>
              (case tryAtNode node of
                 SOME (lbl, fwd, sub, node') => SOME (lbl, fwd, [], sub, node')
               | NONE => NONE)
        end
    in
      case search rootTm of
        NONE => NONE
      | SOME (lbl, fwd, pos, sub, result) =>
          if not (termWithinLimit (maxNodes, result)) then
            raise Signature.LogicError "Completion: maximum term node count exceeded"
          else
            SOME (rootTm, lbl, fwd, pos, sub, result)
    end

  fun normalizeOrderedTrace
        (sig0 : Signature.t,
         ord : TermOrder.order_spec,
         varRanks : (Term.var, int) avl,
         maxSteps : int,
         maxNodes : int,
         rules : Rewrite.rule list,
         unorientable : Term.equation list,
         tm : Term.t) : (Term.t * ordered_step list) option =
    (let
       fun loop (curr : Term.t, n : int, revSteps : ordered_step list) =
         case stepOrdered (sig0, ord, varRanks, maxNodes, rules, unorientable, curr) of
           NONE => SOME (curr, List.rev revSteps)
         | SOME st =>
             if n >= maxSteps then NONE
             else loop (#6 st, n + 1, st :: revSteps)
     in
       loop (tm, 0, [])
     end)
    handle Signature.LogicError _ => NONE

  (* Enumerate all sort-compatible weak total orders (ordered partitions) on up to 4 variables. *)
  fun orderedPartitions (vs : Term.var list) : Term.var list list list =
    let
      fun insertEverywhere (v : Term.var, blocks : Term.var list list) : Term.var list list list =
        let
          (* Insert [v] as a new singleton block before each position, or merge into compatible block *)
          fun go ([], revPre, acc) =
                List.revAppend (revPre, [[v]]) :: acc
            | go (blk :: more, revPre, acc) =
                let
                  val acc1 = List.revAppend (revPre, [v] :: blk :: more) :: acc
                  val canMerge =
                    case blk of
                      u :: _ => #sort u = #sort v
                    | [] => false
                  val acc2 =
                    if canMerge then
                      List.revAppend (revPre, (v :: blk) :: more) :: acc1
                    else
                      acc1
                in
                  go (more, blk :: revPre, acc2)
                end
        in
          go (blocks, [], [])
        end

      fun build [] = [[]]
        | build (v :: rest) =
            let
              val subParts = build rest
            in
              List.foldl (fn (p, acc) => insertEverywhere (v, p) @ acc) [] subParts
            end
    in
      build vs
    end

  (* Sound ground-joinability test (Bachmair-Dershowitz-Plaisted / Martin-Nipkow):
     returns true ONLY if (s, t) joins under EVERY sort-compatible weak total order
     on its variables without assuming any variable vs signature-symbol ordering. *)
  fun isGroundJoinable
        (sig0 : Signature.t,
         ord : TermOrder.order_spec,
         maxSteps : int,
         maxNodes : int,
         rules : Rewrite.rule list,
         unorientable : Term.equation list,
         s : Term.t,
         t : Term.t) : bool =
    if Term.equal (s, t) then true
    else if List.null unorientable then false
    else
      let
        val allVars =
          let
            val set0 =
              List.foldl
                (fn (v, acc) => avlInsert Term.compareVar (acc, v, ()))
                Empty
                (Term.vars s @ Term.vars t)
          in
            avlFoldr (fn (v, _, acc) => v :: acc) [] set0
          end
        val k = List.length allVars
      in
        if k > 4 then false
        else
          let
            val parts = orderedPartitions allVars
            val stepCap = Int.min (maxSteps, 250)

            fun checkPart (blocks : Term.var list list) : bool =
              let
                fun buildMaps ([], _, idSub, rankMap) = (idSub, rankMap)
                  | buildMaps (blk :: more, rank, idSub, rankMap) =
                      (case blk of
                         [] => buildMaps (more, rank, idSub, rankMap)
                       | rep :: restBlk =>
                           let
                             val idSub' =
                               List.foldl
                                 (fn (v, sub) => Term.extendSubst (sub, v, Term.Var rep))
                                 idSub
                                 restBlk
                             val rankMap' = avlInsert Term.compareVar (rankMap, rep, rank)
                           in
                             buildMaps (more, rank + 1, idSub', rankMap')
                           end)
                val (idSub, rankMap) = buildMaps (blocks, 0, Term.emptySubst, Empty)
                val sInst = Term.applySubst (idSub, s)
                val tInst = Term.applySubst (idSub, t)
              in
                case (normalizeOrderedTrace (sig0, ord, rankMap, stepCap, maxNodes, rules, unorientable, sInst),
                      normalizeOrderedTrace (sig0, ord, rankMap, stepCap, maxNodes, rules, unorientable, tInst)) of
                  (SOME (sn, _), SOME (tn, _)) => Term.equal (sn, tn)
                | _ => false
              end
          in
            List.all checkPart parts
          end
      end

  fun orderedCpsOneWay
        (sig0 : Signature.t,
         ord : TermOrder.order_spec,
         maxNodes : int,
         sameItem : bool,
         outerIsU : bool,
         outerL : Term.t,
         outerR : Term.t,
         innerIsU : bool,
         innerL : Term.t,
         innerR : Term.t) : Term.equation list =
    if not (isNonVar outerL) orelse not (isNonVar innerL) then []
    else
      let
        val (l1, r1) = renameRuleApart (Term.vars innerL @ Term.vars innerR, outerL, outerR)
        val positions = Term.nonVarPositions l1

        fun collect ([], acc) = acc
          | collect (p :: rest, acc) =
              if sameItem andalso List.null p then collect (rest, acc)
              else
                let
                  val sub = Term.subtermAt (l1, p)
                in
                  if not (sameTopSym (sub, innerL)) then collect (rest, acc)
                  else
                    case Unify.unify (sig0, sub, innerL) of
                    NONE => collect (rest, acc)
                  | SOME mgu =>
                      (let
                         val outerBad =
                           outerIsU
                           andalso TermOrder.greater
                                     (sig0, ord, Term.applySubst (mgu, r1), Term.applySubst (mgu, l1))
                         val innerBad =
                           innerIsU
                           andalso TermOrder.greater
                                     (sig0, ord, Term.applySubst (mgu, innerR), Term.applySubst (mgu, innerL))
                       in
                         if outerBad orelse innerBad then collect (rest, acc)
                         else
                           let
                             val left = Term.applySubst (mgu, r1)
                             val right = Term.applySubst (mgu, Term.replaceAt (l1, p, innerR))
                           in
                             if Term.equal (left, right) then collect (rest, acc)
                             else if not (eqWithinLimit (maxNodes, (left, right))) then
                               collect (rest, acc)
                             else
                               collect (rest, canonVarsPair (left, right) :: acc)
                           end
                       end
                       handle Signature.LogicError _ => collect (rest, acc))
                end
      in
        collect (positions, [])
      end

  fun directionsOfU ((u, v) : Term.equation) : Term.equation list =
    if variantPair ((u, v), (v, u)) then [(u, v)]
    else [(u, v), (v, u)]

  fun orderedCompletionCore
        (bdg : budget,
         goalCheckOpt : (Rewrite.rule list * Term.equation list -> bool) option)
        (sig0 : Signature.t, ord : TermOrder.order_spec, eqs0 : Term.equation list)
        : completion_result * Rewrite.rule list * Term.equation list =
    let
      val effMaxNodes = validateBudget ("Completion.orderedCompletion", bdg)
      val () = TermOrder.validateOrder (sig0, ord)
      val () = validateEquations ("Completion.orderedCompletion", sig0, eqs0)
      val maxRew = #rewriteSteps bdg
      val nextId : int ref = ref 1

      val initEqs =
        List.foldl (fn (e, acc) => addEqDedup (canonVarsPair e, acc)) [] eqs0

      fun pruneRedundantU (rList : Rewrite.rule list, uList : Term.equation list)
            : Term.equation list =
        let
          fun go ([], revKept) = List.rev revKept
            | go (u :: rest, revKept) =
                let
                  val others = List.revAppend (revKept, rest)
                in
                  if isGroundJoinable (sig0, ord, maxRew, effMaxNodes, rList, others, #1 u, #2 u) then
                    go (rest, revKept)
                  else
                    go (rest, u :: revKept)
                end
        in
          go (uList, [])
        end

      fun interReduceOrdRules
            (newRuleOpt : Rewrite.rule option,
             newUOpt : Term.equation option,
             allR : Rewrite.rule list,
             allU : Term.equation list,
             targetR : Rewrite.rule list,
             initEqsAcc : Term.equation list)
            : (Rewrite.rule list * Term.equation list) option =
        let
          val checkR = case newRuleOpt of SOME r => [r] | NONE => []
          val checkU = case newUOpt of SOME u => [u] | NONE => []

          fun go ([], revKept, eqAcc) = SOME (List.rev revKept, eqAcc)
            | go (r :: rest, revKept, eqAcc) =
                (case stepOrdered (sig0, ord, Empty, effMaxNodes, checkR, checkU, #lhs r) of
                   SOME (_, _, _, _, _, lhs') =>
                     go (rest, revKept, addEqDedup (canonVarsPair (lhs', #rhs r), eqAcc))
                 | NONE =>
                     (case normalizeOrderedTrace
                             (sig0, ord, Empty, maxRew, effMaxNodes, allR, allU, #rhs r) of
                        NONE => NONE
                      | SOME (rhs', _) =>
                          go (rest, {name = #name r, lhs = #lhs r, rhs = rhs'} :: revKept, eqAcc)))
        in
          go (targetR, [], initEqsAcc)
        end

      fun collapseUByNew
            (newRuleOpt : Rewrite.rule option,
             newUOpt : Term.equation option,
             targetU : Term.equation list,
             initEqsAcc : Term.equation list) : Term.equation list * Term.equation list =
        let
          val checkR = case newRuleOpt of SOME r => [r] | NONE => []
          val checkU = case newUOpt of SOME u => [u] | NONE => []

          fun go ([], revKept, eqAcc) = (List.rev revKept, eqAcc)
            | go ((u, v) :: rest, revKept, eqAcc) =
                (case stepOrdered (sig0, ord, Empty, effMaxNodes, checkR, checkU, u) of
                   SOME (_, _, _, _, _, u') =>
                     go (rest, revKept, addEqDedup (canonVarsPair (u', v), eqAcc))
                 | NONE =>
                     (case stepOrdered (sig0, ord, Empty, effMaxNodes, checkR, checkU, v) of
                        SOME (_, _, _, _, _, v') =>
                          go (rest, revKept, addEqDedup (canonVarsPair (u, v'), eqAcc))
                      | NONE => go (rest, (u, v) :: revKept, eqAcc)))
        in
          go (targetU, [], initEqsAcc)
        end

      fun mkExhausted (rAll, uAll, pending, iter, reason) =
        (BudgetExhausted {
           rules = rAll,
           pendingEquations = uAll @ pending,
           iterations = iter,
           reason = reason
         },
         rAll,
         uAll)

      fun loop
            (eqs : Term.equation list,
             rUnm : Rewrite.rule list,
             rMrk : Rewrite.rule list,
             uUnm : Term.equation list,
             uMrk : Term.equation list,
             iter : int) : completion_result * Rewrite.rule list * Term.equation list =
        let
          val rAll = rUnm @ rMrk
          val uAll = uUnm @ uMrk
          val earlyHit =
            if iter >= 180 andalso iter mod 40 = 0 then
              (case goalCheckOpt of
                 SOME f => f (rAll, uAll)
               | NONE => false)
            else false
        in
          if earlyHit then
            mkExhausted (rAll, uAll, eqs, iter, "goal proved during ordered completion")
          else if List.length rAll > #maxRules bdg then
            mkExhausted (rAll, uAll, eqs, iter, "maxRules budget exceeded")
          else if List.length eqs > #maxEquations bdg orelse List.length uAll > #maxEquations bdg then
            mkExhausted (rAll, uAll, eqs, iter, "maxEquations budget exceeded")
          else
            case pickSmallestEq eqs of
              SOME ((s, t), restEqs) =>
                if iter >= #maxIterations bdg then
                  mkExhausted (rAll, uAll, eqs, iter, "maxIterations budget exceeded")
                else
                  (case (normalizeOrderedTrace (sig0, ord, Empty, maxRew, effMaxNodes, rAll, uAll, s),
                         normalizeOrderedTrace (sig0, ord, Empty, maxRew, effMaxNodes, rAll, uAll, t)) of
                     (SOME (s', _), SOME (t', _)) =>
                       if Term.equal (s', t') then
                         loop (restEqs, rUnm, rMrk, uUnm, uMrk, iter + 1)
                       else if not (eqWithinLimit (effMaxNodes, (s', t'))) then
                         mkExhausted (rAll, uAll, (s', t') :: restEqs, iter + 1, "maxTermNodes budget exceeded")
                       else if isGroundJoinable (sig0, ord, maxRew, effMaxNodes, rAll, uAll, s', t') then
                         loop (restEqs, rUnm, rMrk, uUnm, uMrk, iter + 1)
                       else
                         (case TermOrder.orient (sig0, ord, (s', t')) of
                            TermOrder.Unorientable =>
                              let
                                val uEq = canonVarsPair (s', t')
                              in
                                if List.exists (fn e => unorderedVariantEq (e, uEq)) uAll then
                                  loop (restEqs, rUnm, rMrk, uUnm, uMrk, iter + 1)
                                else
                                  let
                                    val uWithNew = uEq :: uAll
                                    val (uUnm1, eqs0a) = collapseUByNew (NONE, SOME uEq, uUnm, restEqs)
                                    val (uMrk1, eqs0b) = collapseUByNew (NONE, SOME uEq, uMrk, eqs0a)
                                  in
                                    case interReduceOrdRules (NONE, SOME uEq, rAll, uWithNew, rUnm, eqs0b) of
                                      NONE =>
                                        mkExhausted
                                          (rAll, uAll, eqs, iter + 1,
                                           "rewrite budget exceeded during ordered inter-reduction")
                                    | SOME (rUnm1, eqs1) =>
                                        (case interReduceOrdRules (NONE, SOME uEq, rAll, uWithNew, rMrk, eqs1) of
                                           NONE =>
                                             mkExhausted
                                               (rAll, uAll, eqs, iter + 1,
                                                "rewrite budget exceeded during ordered inter-reduction")
                                         | SOME (rMrk1, eqs2) =>
                                             loop (eqs2, rUnm1, rMrk1, uUnm1 @ [uEq], uMrk1, iter + 1))
                                  end
                              end
                          | orientDir =>
                              let
                                val (lhs, rhs) =
                                  case orientDir of
                                    TermOrder.OrientLR => canonVarsPair (s', t')
                                  | TermOrder.OrientRL => canonVarsPair (t', s')
                                  | TermOrder.Unorientable => canonVarsPair (s', t')
                                val newRule : Rewrite.rule = {
                                  name = nextRuleName nextId,
                                  lhs = lhs,
                                  rhs = rhs
                                }
                                val rWithNew = newRule :: rAll
                                val (uUnm1, eqs0a) = collapseUByNew (SOME newRule, NONE, uUnm, restEqs)
                                val (uMrk1, eqs0b) = collapseUByNew (SOME newRule, NONE, uMrk, eqs0a)
                              in
                                case interReduceOrdRules (SOME newRule, NONE, rWithNew, uAll, rUnm, eqs0b) of
                                  NONE =>
                                    mkExhausted
                                      (rAll, uAll, eqs, iter + 1,
                                       "rewrite budget exceeded during ordered inter-reduction")
                                | SOME (rUnm1, eqs1) =>
                                    (case interReduceOrdRules (SOME newRule, NONE, rWithNew, uAll, rMrk, eqs1) of
                                       NONE =>
                                         mkExhausted
                                           (rAll, uAll, eqs, iter + 1,
                                            "rewrite budget exceeded during ordered inter-reduction")
                                     | SOME (rMrk1, eqs2) =>
                                         loop (eqs2, rUnm1 @ [newRule], rMrk1, uUnm1, uMrk1, iter + 1))
                              end)
                   | _ =>
                       mkExhausted (rAll, uAll, eqs, iter + 1, "rewrite budget exceeded"))
            | NONE =>
                (* Phase B: choose smallest unmarked rule or unorientable equation *)
                let
                  val minROpt = pickSmallestRule rUnm
                  val minUOpt = pickSmallestEq uUnm
                  val chooseRule =
                    case (minROpt, minUOpt) of
                      (SOME _, NONE) => true
                    | (NONE, SOME _) => false
                    | (NONE, NONE) => true
                    | (SOME (r, _), SOME (u, _)) => ruleWeight r <= eqWeight u
                in
                  if chooseRule then
                    case minROpt of
                      NONE =>
                        let
                          val cleanU = pruneRedundantU (rMrk, uMrk)
                        in
                          (Convergent {rules = rMrk, unorientable = cleanU, iterations = iter},
                           rMrk,
                           cleanU)
                        end
                    | SOME (rMin, restRUnm) =>
                        if iter >= #maxIterations bdg then
                          mkExhausted (rAll, uAll, [], iter, "maxIterations budget exceeded")
                        else
                          let
                            val cpsRR =
                              syntacticCpsAgainst (sig0, effMaxNodes, rMin, rMrk)
                            val cpsRU =
                              List.foldl
                                (fn (uEq, acc) =>
                                   List.foldl
                                     (fn ((ul, ur), acc2) =>
                                        let
                                          val c1 =
                                            orderedCpsOneWay
                                              (sig0, ord, effMaxNodes, false, false, #lhs rMin, #rhs rMin,
                                               true, ul, ur)
                                          val c2 =
                                            orderedCpsOneWay
                                              (sig0, ord, effMaxNodes, false, true, ul, ur,
                                               false, #lhs rMin, #rhs rMin)
                                        in
                                          c1 @ c2 @ acc2
                                        end)
                                     acc
                                     (directionsOfU uEq))
                                cpsRR
                                uMrk
                            val eqs' =
                              List.foldl (fn (e, acc) => addEqDedup (e, acc)) [] cpsRU
                          in
                            loop (eqs', restRUnm, rMrk @ [rMin], uUnm, uMrk, iter + 1)
                          end
                  else
                    case minUOpt of
                      NONE =>
                        let
                          val cleanU = pruneRedundantU (rMrk, uMrk)
                        in
                          (Convergent {rules = rMrk, unorientable = cleanU, iterations = iter},
                           rMrk,
                           cleanU)
                        end
                    | SOME (uMin, restUUnm) =>
                        if iter >= #maxIterations bdg then
                          mkExhausted (rAll, uAll, [], iter, "maxIterations budget exceeded")
                        else
                          let
                            val dirsMin = directionsOfU uMin
                            val cpsUR =
                              List.foldl
                                (fn ((ul, ur), acc) =>
                                   List.foldl
                                     (fn (r, acc2) =>
                                        let
                                          val c1 =
                                            orderedCpsOneWay
                                              (sig0, ord, effMaxNodes, false, true, ul, ur,
                                               false, #lhs r, #rhs r)
                                          val c2 =
                                            orderedCpsOneWay
                                              (sig0, ord, effMaxNodes, false, false, #lhs r, #rhs r,
                                               true, ul, ur)
                                        in
                                          c1 @ c2 @ acc2
                                        end)
                                     acc
                                     rMrk)
                                []
                                dirsMin
                            val cpsUSelf =
                              List.foldl
                                (fn ((ul1, ur1), acc) =>
                                   List.foldl
                                     (fn ((ul2, ur2), acc2) =>
                                        let
                                          val same = Term.equal (ul1, ul2) andalso Term.equal (ur1, ur2)
                                          val c =
                                            orderedCpsOneWay
                                              (sig0, ord, effMaxNodes, same, true, ul1, ur1,
                                               true, ul2, ur2)
                                        in
                                          c @ acc2
                                        end)
                                     acc
                                     dirsMin)
                                cpsUR
                                dirsMin
                            val cpsUU =
                              List.foldl
                                (fn ((ul1, ur1), acc) =>
                                   List.foldl
                                     (fn (uOther, acc2) =>
                                        List.foldl
                                          (fn ((ul2, ur2), acc3) =>
                                             let
                                               val c1 =
                                                 orderedCpsOneWay
                                                   (sig0, ord, effMaxNodes, false, true, ul1, ur1,
                                                    true, ul2, ur2)
                                               val c2 =
                                                 orderedCpsOneWay
                                                   (sig0, ord, effMaxNodes, false, true, ul2, ur2,
                                                    true, ul1, ur1)
                                             in
                                               c1 @ c2 @ acc3
                                             end)
                                          acc2
                                          (directionsOfU uOther))
                                     acc
                                     uMrk)
                                cpsUSelf
                                dirsMin
                            val eqs' =
                              List.foldl (fn (e, acc) => addEqDedup (e, acc)) [] cpsUU
                          in
                            loop (eqs', rUnm, rMrk, restUUnm, uMrk @ [uMin], iter + 1)
                          end
                end
        end
    in
      loop (initEqs, [], [], [], [], 0)
    end

  fun orderedCompletion
        (bdg : budget)
        (sig0 : Signature.t, ord : TermOrder.order_spec, eqs0 : Term.equation list)
        : completion_result =
    #1 (orderedCompletionCore (bdg, NONE) (sig0, ord, eqs0))

  (* ---- 5. Peterson-Stickel AC-Completion (`petersonStickelAcCompletion`) ---- *)

  fun countVarInTerm (target : Term.var, tm : Term.t) : int =
    case tm of
      Term.Var v => if eqVar (v, target) then 1 else 0
    | Term.App (_, args) =>
        List.foldl (fn (a, acc) => acc + countVarInTerm (target, a)) 0 args

  fun isSelfExtendingAcRule (f : Signature.symbol_id, r : Rewrite.rule) : bool =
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

  fun makeExtendedRule (sig0 : Signature.t, r : Rewrite.rule)
        : (Signature.symbol_id * Rewrite.rule * Term.var) option =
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

  fun acCpsAgainst
        (sig0 : Signature.t,
         theory : Unify.eq_theory,
         uBdg : Unify.budget,
         maxNodes : int,
         rNew : Rewrite.rule,
         others : Rewrite.rule list) : Term.equation list =
    let
      val accRef : (Term.t * Term.t * Term.equation) list ref = ref []

      fun addIfNew (left : Term.t, right : Term.t) : unit =
        if not (eqWithinLimit (maxNodes, (left, right))) then ()
        else
          let
            val cLeft = canonAcC (sig0, left)
            val cRight = canonAcC (sig0, right)
          in
            if Term.equal (cLeft, cRight) then ()
            else if List.exists
                      (fn (el, er, _) => unorderedVariantEq ((el, er), (cLeft, cRight)))
                      (!accRef) then
              ()
            else
              accRef := (cLeft, cRight, canonVarsPair (left, right)) :: (!accRef)
          end

      fun unifyAndEmit
            (pos : Term.pos,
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
            case Unify.unifyModulo uBdg (sig0, theory, [(sub, l2)]) of
              Unify.NotUnifiable => ()
            | Unify.Unifiers {unifiers, ...} =>
                List.app
                  (fn mgu =>
                     (let
                        val left = Term.applySubst (mgu, rhs1)
                        val right = Term.applySubst (mgu, Term.replaceAt (l1, pos, rhs2))
                      in
                        addIfNew (left, right)
                      end
                      handle Signature.LogicError _ => ()))
                  unifiers
        end

      fun overlapExtPair
            (f : Signature.symbol_id, r1 : Rewrite.rule, r2 : Rewrite.rule, sameRule : bool) : unit =
        let
          val (l1, rhs1) = renameRuleApart (Term.vars (#lhs r2), #lhs r1, #rhs r1)
          val l2 = #lhs r2
          val rhs2 = #rhs r2
          val flat1 = flattenAc (f, l1, [])
          val flat2 = flattenAc (f, l2, [])
          val fSort = #resultSort (Signature.symbolInfo (sig0, f))
          val maxIdx =
            List.foldl (fn (v, m) => Int.max (#index v, m)) 0 (Term.vars l1 @ Term.vars l2)
          val freshY = Term.Var {name = "_y", index = maxIdx + 1, sort = fSort}

          fun wrapRem (tm : Term.t, rem : Term.t list) : Term.t =
            case rem of
              [] => tm
            | _ => Term.App (f, [tm, rebuildAc (f, rem)])

          fun solveAndEmit (eq : Term.equation, leftTm : Term.t, rightTm : Term.t) : unit =
            case Unify.unifyModulo uBdg (sig0, theory, [eq]) of
              Unify.NotUnifiable => ()
            | Unify.Unifiers {unifiers, ...} =>
                List.app
                  (fn mgu =>
                     (addIfNew (Term.applySubst (mgu, leftTm), Term.applySubst (mgu, rightTm)))
                     handle Signature.LogicError _ => ())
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
                            val () =
                              solveAndEmit
                                ((s1Tm, s2Tm), wrapRem (rhs1, rem2), wrapRem (rhs2, rem1))
                            val () =
                              if s2HasVar then
                                solveAndEmit
                                  ((Term.App (f, [s1Tm, freshY]), s2Tm),
                                   wrapRem (rhs1, freshY :: rem2),
                                   wrapRem (rhs2, rem1))
                              else ()
                            val () =
                              if (not sameRule) andalso s1HasVar then
                                solveAndEmit
                                  ((s1Tm, Term.App (f, [s2Tm, freshY])),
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

      fun overlapBaseOneWay
            (r1 : Rewrite.rule,
             r2 : Rewrite.rule,
             ext2Opt : (Signature.symbol_id * Rewrite.rule * Term.var) option,
             skipRoot : bool) : unit =
        let
          val avoid2 =
            case ext2Opt of
              SOME (_, er2, _) => Term.vars (#lhs er2)
            | NONE => Term.vars (#lhs r2)
          val (l1, rhs1) = renameRuleApart (avoid2, #lhs r1, #rhs r1)
          val l2 = #lhs r2
          val rhs2 = #rhs r2
          val positions = Term.nonVarPositions l1
        in
          List.app
            (fn p =>
               if skipRoot andalso List.null p then ()
               else
                 let
                   val sub = Term.subtermAt (l1, p)
                   val () = unifyAndEmit (p, l1, rhs1, sub, l2, rhs2)
                 in
                   if List.null p then ()
                   else
                     case (sub, ext2Opt) of
                       (Term.App (fs, [_, _]), SOME (f2, er2, _)) =>
                         if fs = f2 then
                           unifyAndEmit (p, l1, rhs1, sub, #lhs er2, #rhs er2)
                         else ()
                     | _ => ()
                 end)
            positions
        end

      fun overlapPairFull (r1 : Rewrite.rule, ext1Opt, r2 : Rewrite.rule, ext2Opt, sameRule : bool) =
        let
          val () = overlapBaseOneWay (r1, r2, ext2Opt, false)
          val () = if sameRule then () else overlapBaseOneWay (r2, r1, ext1Opt, true)

          (* ext(r1) at [] with base r2 *)
          val () =
            case (ext1Opt, #lhs r2) of
              (SOME (f1, er1, _), Term.App (f2, [_, _])) =>
                if f1 = f2 then
                  let
                    val (el1, erhs1) = renameRuleApart (Term.vars (#lhs r2), #lhs er1, #rhs er1)
                  in
                    unifyAndEmit ([], el1, erhs1, el1, #lhs r2, #rhs r2)
                  end
                else ()
            | _ => ()

          (* ext(r2) at [] with base r1 (when r1 <> r2) *)
          val () =
            if sameRule then ()
            else
              case (ext2Opt, #lhs r1) of
                (SOME (f2, er2, _), Term.App (f1, [_, _])) =>
                  if f1 = f2 then
                    let
                      val (el2, erhs2) = renameRuleApart (Term.vars (#lhs r1), #lhs er2, #rhs er2)
                    in
                      unifyAndEmit ([], el2, erhs2, el2, #lhs r1, #rhs r1)
                    end
                  else ()
              | _ => ()

          (* ext(r1) at [] with ext(r2) via subset-overlap decomposition *)
          val () =
            case (ext1Opt, ext2Opt) of
              (SOME (f1, _, _), SOME (f2, _, _)) =>
                if f1 = f2 then overlapExtPair (f1, r1, r2, sameRule)
                else ()
            | _ => ()
        in
          ()
        end

      val extNew = makeExtendedRule (sig0, rNew)
      val () = overlapPairFull (rNew, extNew, rNew, extNew, true)
      val () =
        List.app
          (fn r => overlapPairFull (rNew, extNew, r, makeExtendedRule (sig0, r), false))
          others
    in
      List.rev (List.map (fn (_, _, eq) => eq) (!accRef))
    end

  fun petersonStickelAcCompletion
        (bdg : budget)
        (sig0 : Signature.t, ord : TermOrder.order_spec, eqs0 : Term.equation list)
        : completion_result =
    let
      val effMaxNodes = validateBudget ("Completion.petersonStickelAcCompletion", bdg)
      val () = TermOrder.validateOrder (sig0, ord)
      val () = validateEquations ("Completion.petersonStickelAcCompletion", sig0, eqs0)
      val theory = acTheoryOf sig0
    in
      case theory of
        Unify.EmptyTheory => huetCompletion bdg (sig0, ord, eqs0)
      | _ =>
          let
            val rewBdg : Rewrite.rewrite_budget = {
              maxSteps = #rewriteSteps bdg,
              maxTermNodes = effMaxNodes
            }
            val uBdg : Unify.budget = {
              maxUnifiers = 128,
              maxSteps = 50000,
              maxDiophantineBasis = 512,
              maxTermNodes = effMaxNodes
            }
            val nextId : int ref = ref 1

            fun addAcEqDedup (eq : Term.equation, eqs : Term.equation list) : Term.equation list =
              let
                val cPair = (canonAcC (sig0, #1 eq), canonAcC (sig0, #2 eq))
              in
                if Term.equal (#1 cPair, #2 cPair) then eqs
                else if List.exists
                          (fn e => unorderedVariantEq ((canonAcC (sig0, #1 e), canonAcC (sig0, #2 e)), cPair))
                          eqs then
                  eqs
                else
                  eq :: eqs
              end

            (* Strip pure A/C/AC axioms already satisfied by declared AC/C symbols *)
            val initEqs =
              List.foldl (fn (e, acc) => addAcEqDedup (canonVarsPair e, acc)) [] eqs0

            fun interReduceAc
                  (newRule : Rewrite.rule,
                   allRulesForCompose : Rewrite.rule list,
                   targetRules : Rewrite.rule list,
                   initCollapsed : Term.equation list) : inter_res =
              let
                val newOnlyTrs : Rewrite.trs = {sign = sig0, rules = [newRule]}
                val fullTrs : Rewrite.trs = {sign = sig0, rules = allRulesForCompose}

                fun go ([], revKept, collapsed) = InterOk (List.rev revKept, collapsed)
                  | go (r :: rest, revKept, collapsed) =
                      let
                        val collapseTry =
                          (SOME (Rewrite.normalizeAc rewBdg (newOnlyTrs, #lhs r)))
                          handle Signature.LogicError _ => NONE
                      in
                        case collapseTry of
                          NONE => InterOverflow "rewrite budget exceeded during AC collapse"
                        | SOME pf =>
                            if not (List.null (#steps pf)) then
                              go (rest, revKept,
                                  addAcEqDedup (canonVarsPair (#finish pf, #rhs r), collapsed))
                            else
                              (case normalizeAcSafe (rewBdg, fullTrs, #rhs r) of
                                 NormOverflow msg => InterOverflow msg
                               | NormOk rhs' =>
                                   go (rest,
                                       {name = #name r, lhs = #lhs r, rhs = rhs'} :: revKept,
                                       collapsed))
                      end
              in
                go (targetRules, [], initCollapsed)
              end

            fun orientAc (s' : Term.t, t' : Term.t) : (Term.t * Term.t) option =
              case TermOrder.orient (sig0, ord, (s', t')) of
                TermOrder.OrientLR => SOME (canonVarsPair (s', t'))
              | TermOrder.OrientRL => SOME (canonVarsPair (t', s'))
              | TermOrder.Unorientable =>
                  let
                    val cs = canonAcC (sig0, s')
                    val ct = canonAcC (sig0, t')
                  in
                    case TermOrder.orient (sig0, ord, (cs, ct)) of
                      TermOrder.OrientLR => SOME (canonVarsPair (cs, ct))
                    | TermOrder.OrientRL => SOME (canonVarsPair (ct, cs))
                    | TermOrder.Unorientable => NONE
                  end

            fun loop
                  (eqs : Term.equation list,
                   rUnm : Rewrite.rule list,
                   rMrk : Rewrite.rule list,
                   iter : int) : completion_result =
              let
                val rAll = rUnm @ rMrk
              in
                if List.length rAll > #maxRules bdg then
                  BudgetExhausted {
                    rules = rAll,
                    pendingEquations = eqs,
                    iterations = iter,
                    reason = "maxRules budget exceeded"
                  }
                else if List.length eqs > #maxEquations bdg then
                  BudgetExhausted {
                    rules = rAll,
                    pendingEquations = eqs,
                    iterations = iter,
                    reason = "maxEquations budget exceeded"
                  }
                else
                  case pickSmallestEq eqs of
                    SOME ((s, t), restEqs) =>
                      if iter >= #maxIterations bdg then
                        BudgetExhausted {
                          rules = rAll,
                          pendingEquations = eqs,
                          iterations = iter,
                          reason = "maxIterations budget exceeded"
                        }
                      else
                        let
                          val trs : Rewrite.trs = {sign = sig0, rules = rAll}
                        in
                          case (normalizeAcSafe (rewBdg, trs, s), normalizeAcSafe (rewBdg, trs, t)) of
                            (NormOverflow msg, _) =>
                              BudgetExhausted {
                                rules = rAll,
                                pendingEquations = eqs,
                                iterations = iter + 1,
                                reason = msg
                              }
                          | (_, NormOverflow msg) =>
                              BudgetExhausted {
                                rules = rAll,
                                pendingEquations = eqs,
                                iterations = iter + 1,
                                reason = msg
                              }
                          | (NormOk s', NormOk t') =>
                              if acEqual (sig0, s', t') then
                                loop (restEqs, rUnm, rMrk, iter + 1)
                              else if not (eqWithinLimit (effMaxNodes, (s', t'))) then
                                BudgetExhausted {
                                  rules = rAll,
                                  pendingEquations = (s', t') :: restEqs,
                                  iterations = iter + 1,
                                  reason = "maxTermNodes budget exceeded"
                                }
                              else
                                (case orientAc (s', t') of
                                   NONE =>
                                     FailedUnorientable {
                                       equation = (s', t'),
                                       rules = rAll,
                                       iterations = iter + 1
                                     }
                                 | SOME (lhs, rhs) =>
                                     let
                                       val newRule : Rewrite.rule = {
                                         name = nextRuleName nextId,
                                         lhs = lhs,
                                         rhs = rhs
                                       }
                                       val withNew = newRule :: rAll
                                     in
                                       case interReduceAc (newRule, withNew, rUnm, restEqs) of
                                         InterOverflow msg =>
                                           BudgetExhausted {
                                             rules = rAll,
                                             pendingEquations = (s', t') :: restEqs,
                                             iterations = iter + 1,
                                             reason = msg
                                           }
                                       | InterOk (rUnm', eqs1) =>
                                           (case interReduceAc (newRule, withNew, rMrk, eqs1) of
                                              InterOverflow msg =>
                                                BudgetExhausted {
                                                  rules = rAll,
                                                  pendingEquations = (s', t') :: restEqs,
                                                  iterations = iter + 1,
                                                  reason = msg
                                                }
                                            | InterOk (rMrk', eqs2) =>
                                                loop (eqs2, rUnm' @ [newRule], rMrk', iter + 1))
                                     end)
                        end
                  | NONE =>
                      (case pickSmallestRule rUnm of
                         NONE =>
                           Convergent {rules = rMrk, unorientable = [], iterations = iter}
                       | SOME (rMin, restUnm) =>
                           if iter >= #maxIterations bdg then
                             BudgetExhausted {
                               rules = rAll,
                               pendingEquations = [],
                               iterations = iter,
                               reason = "maxIterations budget exceeded"
                             }
                           else
                             let
                               val cps = acCpsAgainst (sig0, theory, uBdg, effMaxNodes, rMin, rMrk)
                               val eqs' =
                                 List.foldl (fn (e, acc) => addAcEqDedup (e, acc)) [] cps
                             in
                               loop (eqs', restUnm, rMrk @ [rMin], iter + 1)
                             end)
              end
          in
            loop (initEqs, [], [], 0)
          end
    end

  (* ---- 6. Equational Theorem Proving & Proof Verification ---- *)

  fun proveEquational
        (bdg : budget)
        ({sign, order, axioms, goal, useOrdered, moduloAc} : {
           sign : Signature.t,
           order : TermOrder.order_spec,
           axioms : Term.equation list,
           goal : Term.equation,
           useOrdered : bool,
           moduloAc : bool
         }) : eq_proof option =
    let
      val effMaxNodes = validateBudget ("Completion.proveEquational", bdg)
      val () = TermOrder.validateOrder (sign, order)
      val () = validateEquations ("Completion.proveEquational", sign, axioms)
      val () = validateEquations ("Completion.proveEquational", sign, [goal])

      val rewBdg : Rewrite.rewrite_budget = {
        maxSteps = #rewriteSteps bdg,
        maxTermNodes = effMaxNodes
      }
      val (lhs, rhs) = goal

      val goalVarRanks : (Term.var, int) avl =
        let
          val set0 =
            List.foldl
              (fn (v, acc) => avlInsert Term.compareVar (acc, v, ()))
              Empty
              (Term.vars lhs @ Term.vars rhs)
          val allVars = avlFoldr (fn (v, _, acc) => v :: acc) [] set0
        in
          #1 (List.foldl (fn (v, (m, r)) => (avlInsert Term.compareVar (m, v, r), r + 1))
                (Empty, 0) allVars)
        end

      fun goalJoinsOrdered (rs : Rewrite.rule list, us : Term.equation list) : bool =
        case (normalizeOrderedTrace
                (sign, order, goalVarRanks, #rewriteSteps bdg, effMaxNodes, rs, us, lhs),
              normalizeOrderedTrace
                (sign, order, goalVarRanks, #rewriteSteps bdg, effMaxNodes, rs, us, rhs)) of
          (SOME (lNorm, _), SOME (rNorm, _)) => Term.equal (lNorm, rNorm)
        | _ => false

      val (rules, unorientable) =
        if moduloAc then
          (case petersonStickelAcCompletion bdg (sign, order, axioms) of
             Convergent {rules, unorientable, ...} => (rules, unorientable)
           | FailedUnorientable {rules, ...} => (rules, [])
           | BudgetExhausted {rules, ...} => (rules, []))
        else if useOrdered then
          let
            val (_, rs, us) =
              orderedCompletionCore (bdg, SOME goalJoinsOrdered) (sign, order, axioms)
          in
            (rs, us)
          end
        else
          (case huetCompletion bdg (sign, order, axioms) of
             Convergent {rules, unorientable, ...} => (rules, unorientable)
           | FailedUnorientable {rules, ...} => (rules, [])
           | BudgetExhausted {rules, ...} => (rules, []))

      val trs : Rewrite.trs = {sign = sign, rules = rules}

      fun tryJoinStandard () : eq_proof option =
        (let
           val lp = Rewrite.normalize rewBdg Rewrite.Innermost (trs, lhs)
           val rp = Rewrite.normalize rewBdg Rewrite.Innermost (trs, rhs)
         in
           if Term.equal (#finish lp, #finish rp) then
             SOME (JoinProof {
               lhs = lhs,
               rhs = rhs,
               joinTerm = #finish lp,
               leftProof = lp,
               rightProof = rp
             })
           else
             NONE
         end)
        handle Signature.LogicError _ => NONE

      fun tryJoinAc () : eq_proof option =
        (let
           val lp = Rewrite.normalizeAc rewBdg (trs, lhs)
           val rp = Rewrite.normalizeAc rewBdg (trs, rhs)
         in
           if acEqual (sign, #finish lp, #finish rp) then
             SOME (JoinProof {
               lhs = lhs,
               rhs = rhs,
               joinTerm = #finish lp,
               leftProof = lp,
               rightProof = rp
             })
           else
             NONE
         end)
        handle Signature.LogicError _ => NONE

      fun tryOrderedChain () : eq_proof option =
        case (normalizeOrderedTrace
                (sign, order, goalVarRanks, #rewriteSteps bdg, effMaxNodes, rules, unorientable, lhs),
              normalizeOrderedTrace
                (sign, order, goalVarRanks, #rewriteSteps bdg, effMaxNodes, rules, unorientable, rhs)) of
          (SOME (lNorm, lSteps), SOME (rNorm, rSteps)) =>
            if Term.equal (lNorm, rNorm) then
              let
                val revRight =
                  List.map
                    (fn (a, lbl, fwd, p, sub, b) => (b, lbl, not fwd, p, sub, a))
                    (List.rev rSteps)
              in
                SOME (OrderedChain {lhs = lhs, rhs = rhs, steps = lSteps @ revRight})
              end
            else
              NONE
        | _ => NONE
    in
      if moduloAc then
        tryJoinAc ()
      else if useOrdered then
        (case tryJoinStandard () of
           SOME pf => SOME pf
         | NONE => tryOrderedChain ())
      else
        tryJoinStandard ()
    end

  fun parseULabel (lbl : string) : int option =
    let
      val n = String.size lbl
    in
      if n < 2 orelse String.sub (lbl, 0) <> #"U" then NONE
      else
        let
          fun go (i : int, acc : int) : int option =
            if i >= n then
              if acc >= 1 then SOME (acc - 1) else NONE
            else
              let
                val c = String.sub (lbl, i)
              in
                if c >= #"0" andalso c <= #"9" then
                  go (i + 1, acc * 10 + (Char.ord c - Char.ord #"0"))
                else
                  NONE
              end
        in
          go (1, 0)
        end
    end

  fun verifyEqProof
        (sig0 : Signature.t,
         rules : Rewrite.rule list,
         unorientable : Term.equation list,
         pf : eq_proof) : bool =
    (let
       val trs : Rewrite.trs = {sign = sig0, rules = rules}
       val () = Rewrite.validateTrs trs
       val () = validateEquations ("Completion.verifyEqProof", sig0, unorientable)
     in
       case pf of
         JoinProof {lhs, rhs, joinTerm, leftProof, rightProof} =>
           let
             val () = Term.validate (sig0, lhs)
             val () = Term.validate (sig0, rhs)
             val () = Term.validate (sig0, joinTerm)
           in
             Term.equal (#start leftProof, lhs)
             andalso Term.equal (#start rightProof, rhs)
             andalso Rewrite.verifyRewriteProof (trs, leftProof)
             andalso Rewrite.verifyRewriteProof (trs, rightProof)
             andalso acEqual (sig0, #finish leftProof, joinTerm)
             andalso acEqual (sig0, #finish rightProof, joinTerm)
           end
       | OrderedChain {lhs, rhs, steps} =>
           let
             val () = Term.validate (sig0, lhs)
             val () = Term.validate (sig0, rhs)
             val ruleMap : (string, Rewrite.rule) avl =
               List.foldl (fn (r, acc) => avlInsert String.compare (acc, #name r, r)) Empty rules
             val unorientVec = Vector.fromList unorientable

             fun matchesPair
                   (from : Term.t,
                    fwd : bool,
                    pos : Term.pos,
                    sub : Term.subst,
                    to : Term.t,
                    (a, b) : Term.equation) : bool =
               let
                 val (pat, rep) = if fwd then (a, b) else (b, a)
                 val subtm = Term.subtermAt (from, pos)
                 val patInst = Term.applySubst (sub, pat)
                 val repInst = Term.applySubst (sub, rep)
               in
                 Term.equal (subtm, patInst)
                 andalso Term.equal (to, Term.replaceAt (from, pos, repInst))
               end

             fun verifyStep (from, lbl, fwd, pos, sub, to) : bool =
               let
                 val () = Term.validate (sig0, from)
                 val () = Term.validate (sig0, to)
               in
                 if not (checkSubstWellSorted (sig0, sub)) then false
                 else
                   case avlLookup String.compare (ruleMap, lbl) of
                     SOME r => matchesPair (from, fwd, pos, sub, to, (#lhs r, #rhs r))
                   | NONE =>
                       (case parseULabel lbl of
                          SOME idx =>
                            if idx >= 0 andalso idx < Vector.length unorientVec then
                              matchesPair (from, fwd, pos, sub, to, Vector.sub (unorientVec, idx))
                            else
                              false
                        | NONE =>
                            List.exists
                              (fn eq => matchesPair (from, fwd, pos, sub, to, eq))
                              unorientable)
               end

             fun checkChain (curr : Term.t, []) = Term.equal (curr, rhs)
               | checkChain (curr, (st as (from, _, _, _, _, to)) :: rest) =
                   Term.equal (curr, from)
                   andalso verifyStep st
                   andalso checkChain (to, rest)
           in
             checkChain (lhs, steps)
           end
     end)
    handle Signature.LogicError _ => false
end
