(* Private shared ordered maps/sets, budget validators, term/substitution
   helpers, variant/canonicalization utilities, and AC/C rewriting and
   Peterson-Stickel extended-rule helpers for lib/logic/rewrite and its
   friend lib/logic (not exported). *)

structure LogicUtil =
struct
  structure SortMap = OrdMapFn (struct type ord_key = Signature.sort_id val compare = Signature.compareSort end)
  structure SortSet = OrdSetFn (struct type ord_key = Signature.sort_id val compare = Signature.compareSort end)
  structure SymMap = OrdMapFn (struct type ord_key = Signature.symbol_id val compare = Signature.compareSymbol end)
  structure SymSet = OrdSetFn (struct type ord_key = Signature.symbol_id val compare = Signature.compareSymbol end)
  structure VarMap = OrdMapFn (struct type ord_key = Term.var val compare = Term.compareVar end)
  structure VarSet = OrdSetFn (struct type ord_key = Term.var val compare = Term.compareVar end)
  structure TermMap = OrdMapFn (struct type ord_key = Term.t val compare = Term.compare end)
  structure TermSet = OrdSetFn (struct type ord_key = Term.t val compare = Term.compare end)

  fun eqVar (a : Term.var, b : Term.var) : bool =
    Term.compareVar (a, b) = EQUAL

  fun compareTermPair ((a1, b1) : Term.t * Term.t, (a2, b2) : Term.t * Term.t) : order =
    case Term.compare (a1, a2) of
      EQUAL => Term.compare (b1, b2)
    | ord => ord

  fun compareTermList ([] : Term.t list, [] : Term.t list) : order = EQUAL
    | compareTermList ([], _ :: _) = LESS
    | compareTermList (_ :: _, []) = GREATER
    | compareTermList (x :: xs, y :: ys) =
        (case Term.compare (x, y) of
           EQUAL => compareTermList (xs, ys)
         | ord => ord)

  structure TermPairMap = OrdMapFn (
    struct
      type ord_key = Term.t * Term.t
      val compare = compareTermPair
    end)

  structure TermListSet = OrdSetFn (
    struct
      type ord_key = Term.t list
      val compare = compareTermList
    end)

  structure StringPairSet = OrdSetFn (
    struct
      type ord_key = string * string
      fun compare ((a1, b1), (a2, b2)) =
        case String.compare (a1, a2) of
          EQUAL => String.compare (b1, b2)
        | ord => ord
    end)

  (* ---- Budget Validation & Term Bound Checks ---- *)

  fun validateUnifyBudgetFields (
      ctx : string,
      {maxUnifiers, maxSteps, maxDiophantineBasis, maxTermNodes} : {
        maxUnifiers : int,
        maxSteps : int,
        maxDiophantineBasis : int,
        maxTermNodes : int
      }
    ) : int =
    if maxUnifiers <= 0 then
      raise Signature.LogicError (ctx ^ ": budget maxUnifiers must be positive")
    else if maxSteps <= 0 then
      raise Signature.LogicError (ctx ^ ": budget maxSteps must be positive")
    else if maxDiophantineBasis <= 0 then
      raise Signature.LogicError (ctx ^ ": budget maxDiophantineBasis must be positive")
    else if maxTermNodes <= 0 then
      raise Signature.LogicError (ctx ^ ": budget maxTermNodes must be positive")
    else
      Int.min (maxTermNodes, Term.maxTermNodes)

  fun validateRewriteBudgetFields (
      ctx : string,
      {maxSteps, maxTermNodes} : {maxSteps : int, maxTermNodes : int}
    ) : int =
    if maxSteps < 0 then
      raise Signature.LogicError (ctx ^ ": budget maxSteps must be non-negative")
    else if maxTermNodes <= 0 then
      raise Signature.LogicError (ctx ^ ": budget maxTermNodes must be positive")
    else
      Int.min (maxTermNodes, Term.maxTermNodes)

  fun termWithinLimit (maxNodes : int, tm : Term.t) : bool =
    if maxNodes <= 0 then false
    else
      let
        fun loop ([], _) = true
          | loop ((_, []) :: stack, cnt) = loop (stack, cnt)
          | loop ((d, node :: xs) :: stack, cnt) =
              let
                val cnt1 = cnt + 1
              in
                if cnt1 > maxNodes orelse d > Term.maxTermDepth then false
                else
                  case node of
                    Term.Var _ => loop ((d, xs) :: stack, cnt1)
                  | Term.App (_, args) => loop ((d + 1, args) :: (d, xs) :: stack, cnt1)
              end
      in
        loop ([(0, [tm])], 0)
      end

  fun eqWithinLimit (maxNodes : int, (s, t) : Term.equation) : bool =
    termWithinLimit (maxNodes, s) andalso termWithinLimit (maxNodes, t)

  fun checkSubstWellSorted (sig0 : Signature.t, sub : Term.subst) : bool =
    List.all
      (fn (v, rhs) =>
         let
           val _ = Signature.sortName (sig0, #sort v)
         in
           Term.sortOf (sig0, rhs) = #sort v
         end)
      (Term.substToList sub)

  (* ---- Variable Renaming, Canonicalization & Variants ---- *)

  fun renamePairApart (avoidVars : Term.var list, lhs : Term.t, rhs : Term.t) : Term.t * Term.t =
    let
      val pairVars = VarSet.toList (VarSet.fromList (Term.vars lhs @ Term.vars rhs))
    in
      case pairVars of
        [] => (lhs, rhs)
      | _ =>
          let
            val maxAvoid = List.foldl (fn (v, m) => Int.max (#index v, m)) 0 avoidVars
            val maxAll = List.foldl (fn (v, m) => Int.max (#index v, m)) maxAvoid pairVars
            val (renSub, _) =
              List.foldl
                (fn (v, (subAcc, nextIdx)) =>
                   let
                     val fresh : Term.var = {name = #name v, index = nextIdx, sort = #sort v}
                   in
                     (Term.extendSubst (subAcc, v, Term.Var fresh), nextIdx + 1)
                   end)
                (Term.emptySubst, maxAll + 1)
                pairVars
          in
            (Term.applySubst (renSub, lhs), Term.applySubst (renSub, rhs))
          end
    end

  fun canonVarsPair (s : Term.t, t : Term.t) : Term.equation =
    let
      val nextIdx : int ref = ref 0
      val mapRef : Term.var VarMap.map ref = ref VarMap.empty

      fun visit (tm : Term.t) : Term.t =
        case tm of
          Term.Var v =>
            (case VarMap.find (!mapRef, v) of
               SOME v' => Term.Var v'
             | NONE =>
                 let
                   val idx = !nextIdx
                   val () = nextIdx := idx + 1
                   val v' : Term.var = {name = "x", index = idx, sort = #sort v}
                 in
                   mapRef := VarMap.insert (!mapRef, v, v');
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
              (case (VarMap.find (fwd, v1), VarMap.find (bwd, v2)) of
                 (NONE, NONE) =>
                   SOME (VarMap.insert (fwd, v1, v2),
                         VarMap.insert (bwd, v2, v1))
               | (SOME u2, SOME u1) =>
                   if eqVar (u2, v2) andalso eqVar (u1, v1) then SOME (fwd, bwd)
                   else NONE
               | _ => NONE)
        | go (Term.App (f1, args1), Term.App (f2, args2), maps) =
            if f1 = f2 then goList (args1, args2, maps) else NONE
        | go _ = NONE
    in
      case go (a1, a2, (VarMap.empty, VarMap.empty)) of
        NONE => false
      | SOME maps1 => Option.isSome (go (b1, b2, maps1))
    end

  fun unorderedVariantPair (p1 : Term.equation, (s2, t2) : Term.equation) : bool =
    variantPair (p1, (s2, t2)) orelse variantPair (p1, (t2, s2))

  (* ---- AC/C Canonicalization, Multiset & Extended-Rule Helpers ---- *)

  fun classifyAc (sig0 : Signature.t) : {hasAc : bool, hasCOnly : bool} =
    let
      val syms = Signature.symbols sig0
      val hasAc = List.exists (fn s => Signature.isAc (sig0, s)) syms
      val hasCOnly =
        List.exists
          (fn s => Signature.isCommutative (sig0, s) andalso not (Signature.isAc (sig0, s)))
          syms
    in
      {hasAc = hasAc, hasCOnly = hasCOnly}
    end

  fun hasAcOrC (sig0 : Signature.t) : bool =
    let
      val {hasAc, hasCOnly} = classifyAc sig0
    in
      hasAc orelse hasCOnly
    end

  fun flattenAc (acSym : Signature.symbol_id, tm : Term.t, acc : Term.t list) : Term.t list =
    case tm of
      Term.App (f, [a, b]) =>
        if f = acSym then flattenAc (acSym, a, flattenAc (acSym, b, acc))
        else tm :: acc
    | _ => tm :: acc

  fun rebuildAc (ctx : string) (acSym : Signature.symbol_id, terms : Term.t list) : Term.t =
    case terms of
      [] => raise Signature.LogicError (ctx ^ ": internal empty AC term")
    | [a] => a
    | a :: rest =>
        List.foldl (fn (b, acc) => Term.App (acSym, [acc, b])) a rest

  fun canonAcC (ctx : string) (sig0 : Signature.t, tm : Term.t) : Term.t =
    case tm of
      Term.Var _ => tm
    | Term.App (f, args) =>
        let
          val cArgs = List.map (fn a => canonAcC ctx (sig0, a)) args
          val rebuilt = Term.App (f, cArgs)
        in
          if Signature.isAc (sig0, f) then
            let
              val flat = flattenAc (f, rebuilt, [])
              val sorted = ListSort.sort Term.compare flat
            in
              rebuildAc ctx (f, sorted)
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

  fun acEqual (ctx : string) (sig0 : Signature.t, a : Term.t, b : Term.t) : bool =
    if Term.equal (a, b) then true
    else if not (hasAcOrC sig0) then false
    else Term.equal (canonAcC ctx (sig0, a), canonAcC ctx (sig0, b))

  fun multisetSubtractSorted (superList : Term.t list, subList : Term.t list) : Term.t list option =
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

  fun countVarInTerm (target : Term.var, tm : Term.t) : int =
    case tm of
      Term.Var v => if eqVar (v, target) then 1 else 0
    | Term.App (_, args) =>
        List.foldl (fn (a, acc) => acc + countVarInTerm (target, a)) 0 args

  fun isSelfExtendingAcRule (f : Signature.symbol_id, r : {name : string, lhs : Term.t, rhs : Term.t}) : bool =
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

  fun makeExtendedRule (sig0 : Signature.t, r : {name : string, lhs : Term.t, rhs : Term.t})
        : (Signature.symbol_id * {name : string, lhs : Term.t, rhs : Term.t} * Term.var) option =
    case #lhs r of
      Term.App (f, [_, _]) =>
        if Signature.isAc (sig0, f) andalso not (isSelfExtendingAcRule (f, r)) then
          let
            val fSort = #resultSort (Signature.symbolInfo (sig0, f))
            val maxIdx =
              List.foldl
                (fn (v, m) => Int.max (#index v, m))
                0
                (Term.vars (#lhs r) @ Term.vars (#rhs r))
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

  fun groupSortedTerms (ts : Term.t list) : (Term.t * int) list =
    let
      val sorted = ListSort.sort Term.compare ts
      fun go ([], revAcc) = List.rev revAcc
        | go (x :: rest, []) = go (rest, [(x, 1)])
        | go (x :: rest, (cur, cnt) :: more) =
            if Term.equal (x, cur) then go (rest, (cur, cnt + 1) :: more)
            else go (rest, (x, 1) :: (cur, cnt) :: more)
    in
      go (sorted, [])
    end

  fun replicateTerm (tm : Term.t, n : int, acc : Term.t list) : Term.t list =
    if n <= 0 then acc else replicateTerm (tm, n - 1, tm :: acc)

  fun nonEmptyProperSplitsBounded (maxSplits : int, xs : Term.t list)
        : (Term.t list * Term.t list) list option =
    let
      val groups = groupSortedTerms xs
      fun countCombos ([], prod) = SOME prod
        | countCombos ((_, cnt) :: rest, prod) =
            if cnt > maxSplits + 2 then NONE
            else
              let
                val next = prod * (cnt + 1)
              in
                if next - 2 > maxSplits then NONE
                else countCombos (rest, next)
              end
    in
      case countCombos (groups, 1) of
        NONE => NONE
      | SOME _ =>
          let
            fun build [] = [([], [])]
              | build ((tm, cnt) :: rest) =
                  let
                    val subs = build rest
                    fun forK (k : int, acc : (Term.t list * Term.t list) list) =
                      if k > cnt then acc
                      else
                        let
                          val ext =
                            List.map
                              (fn (c, r) =>
                                 (replicateTerm (tm, k, c),
                                  replicateTerm (tm, cnt - k, r)))
                              subs
                        in
                          forK (k + 1, ext @ acc)
                        end
                  in
                    forK (0, [])
                  end
            val all = build groups
          in
            SOME (List.filter (fn (c, r) => not (List.null c) andalso not (List.null r)) all)
          end
    end

  fun hasBareVar (ts : Term.t list) : bool =
    List.exists (fn Term.Var _ => true | Term.App _ => false) ts

  fun overlapExtPair {
        ctx : string,
        sig0 : Signature.t,
        f : Signature.symbol_id,
        r1 : {name : string, lhs : Term.t, rhs : Term.t},
        r2 : {name : string, lhs : Term.t, rhs : Term.t},
        sameRule : bool,
        solveUnify : Term.equation -> Term.subst list,
        emitCp : Term.t * Term.t * Term.t -> unit
      } : unit =
    let
      val (l1, rhs1) =
        renamePairApart (Term.vars (#lhs r2) @ Term.vars (#rhs r2), #lhs r1, #rhs r1)
      val l2 = #lhs r2
      val rhs2 = #rhs r2
      val flat1 = flattenAc (f, l1, [])
      val flat2 = flattenAc (f, l2, [])
      val fSort = #resultSort (Signature.symbolInfo (sig0, f))
      val maxIdx =
        List.foldl
          (fn (v, m) => Int.max (#index v, m))
          0
          (Term.vars l1 @ Term.vars rhs1 @ Term.vars l2 @ Term.vars rhs2)
      val freshY = Term.Var {name = "_y", index = maxIdx + 1, sort = fSort}

      fun wrapRem (tm : Term.t, rem : Term.t list) : Term.t =
        case rem of
          [] => tm
        | _ => Term.App (f, [tm, rebuildAc ctx (f, rem)])

      fun solveAndEmit (eq : Term.equation, peakTm : Term.t, leftTm : Term.t, rightTm : Term.t) : unit =
        List.app
          (fn mgu =>
             (emitCp (Term.applySubst (mgu, peakTm),
                      Term.applySubst (mgu, leftTm),
                      Term.applySubst (mgu, rightTm)))
             handle Signature.LogicError _ => ())
          (solveUnify eq)
    in
      case (nonEmptyProperSplitsBounded (62, flat1),
            nonEmptyProperSplitsBounded (62, flat2)) of
        (SOME splits1, SOME splits2) =>
          List.app
            (fn (s1, rem1) =>
               let
                 val s1Tm = rebuildAc ctx (f, s1)
                 val s1HasVar = hasBareVar s1
               in
                 List.app
                   (fn (s2, rem2) =>
                      let
                        val s2Tm = rebuildAc ctx (f, s2)
                        val s2HasVar = hasBareVar s2
                        val () =
                          solveAndEmit
                            ((s1Tm, s2Tm),
                             wrapRem (l1, rem2),
                             wrapRem (rhs1, rem2),
                             wrapRem (rhs2, rem1))
                        val () =
                          if s2HasVar then
                            solveAndEmit
                              ((Term.App (f, [s1Tm, freshY]), s2Tm),
                               wrapRem (l1, freshY :: rem2),
                               wrapRem (rhs1, freshY :: rem2),
                               wrapRem (rhs2, rem1))
                          else ()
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
      | _ => ()
    end
end
