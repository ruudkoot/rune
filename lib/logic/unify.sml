(* Syntactic unification, matching, Plotkin anti-unification, E-unification
   modulo C, AC, AC1, and Boolean rings (Baader-Schulz combination), E-matching,
   and Miller L_lambda higher-order pattern unification
   (docs/plans/lib/logic.md, M5-M6). *)

(* Implements: UNIFY *)
structure Unify :> UNIFY =
struct
  type budget = {
    maxUnifiers : int,
    maxSteps : int,
    maxDiophantineBasis : int,
    maxTermNodes : int
  }

  datatype eq_theory =
      EmptyTheory
    | TheoryC
    | TheoryAc
    | TheoryAc1
    | TheoryBooleanRing of {
        xorSym : Signature.symbol_id,
        andSym : Signature.symbol_id,
        zeroSym : Signature.symbol_id,
        oneSym : Signature.symbol_id
      }
    | CombinedTheory of eq_theory list

  datatype e_result =
      Unifiers of {unifiers : Term.subst list, truncated : bool}
    | NotUnifiable

  datatype ho_result =
      HoUnifiable of {
        subst : HoTerm.meta_subst,
        residualFlexFlex : (HoTerm.t * HoTerm.t) list
      }
    | HoNotUnifiable

  val defaultBudget : budget = {
    maxUnifiers = 1024,
    maxSteps = 200000,
    maxDiophantineBasis = 4096,
    maxTermNodes = 200000
  }

  structure SymMap = LogicUtil.SymMap
  structure VarMap = LogicUtil.VarMap
  structure VarSet = LogicUtil.VarSet
  structure TermMap = LogicUtil.TermMap

  (* ---- Small Generic List & Comparison Helpers ---- *)

  val eqVar = LogicUtil.eqVar
  val compareTermPair = LogicUtil.compareTermPair
  val compareTermList = LogicUtil.compareTermList
  structure TermPairMap = LogicUtil.TermPairMap
  structure TermListSet = LogicUtil.TermListSet

  structure HoMetaSet = OrdSetFn(struct
    type ord_key = HoTerm.meta_var
    val compare = HoTerm.compareMeta
  end)

  fun validateBudget (bdg : budget) : int =
    LogicUtil.validateUnifyBudgetFields ("Unify", bdg)

  fun maxVarIndexOfEqs (eqs : Term.equation list) : int =
    let
      fun maxInTerm (tm : Term.t, acc : int) : int =
        List.foldl (fn (v, m) => Int.max (#index v, m)) acc (Term.vars tm)
    in
      List.foldl (fn ((s, t), m) => maxInTerm (t, maxInTerm (s, m))) 0 eqs
    end

  fun varsOfEqs (eqs : Term.equation list) : Term.var list =
    let
      val set0 =
        List.foldl
          (fn ((s, t), acc) =>
             let
               val acc1 = List.foldl (fn (v, a) => VarSet.add (a, v)) acc (Term.vars s)
             in
               List.foldl (fn (v, a) => VarSet.add (a, v)) acc1 (Term.vars t)
             end)
          VarSet.empty
          eqs
    in
      VarSet.toList set0
    end

  (* ---- Section 1: Syntactic Unification (Martelli-Montanari + DAG Bomb Guard) ---- *)

  fun derefTriWithVar (env : Term.t VarMap.map, tm : Term.t) : Term.var option * Term.t =
    case tm of
      Term.Var v =>
        (case VarMap.find (env, v) of
           NONE => (SOME v, tm)
         | SOME (Term.Var w) => derefTriWithVar (env, Term.Var w)
         | SOME rhs => (SOME v, rhs))
    | _ => (NONE, tm)

  fun ufFind (uf : Term.var VarMap.map, v : Term.var) : Term.var =
    case VarMap.find (uf, v) of
      NONE => v
    | SOME p => if eqVar (p, v) then v else ufFind (uf, p)

  fun ufUnion (uf : Term.var VarMap.map, v : Term.var, w : Term.var) : Term.var VarMap.map =
    let
      val rv = ufFind (uf, v)
      val rw = ufFind (uf, w)
    in
      if eqVar (rv, rw) then uf
      else
        case Term.compareVar (rv, rw) of
          LESS => VarMap.insert (uf, rw, rv)
        | _ => VarMap.insert (uf, rv, rw)
    end

  fun occursTri (env : Term.t VarMap.map, target : Term.var, tm : Term.t) : bool =
    let
      val visited : VarSet.set ref = ref VarSet.empty
      fun go (node : Term.t) : bool =
        case node of
          Term.Var u =>
            if eqVar (u, target) then true
            else if VarSet.member (!visited, u) then false
            else
              (visited := VarSet.add (!visited, u);
               case VarMap.find (env, u) of
                 NONE => false
               | SOME rhs => go rhs)
        | Term.App (_, args) => List.exists go args
    in
      go tm
    end

  fun materializeTri (ctx : string, maxNodes : int, env : Term.t VarMap.map) : Term.subst =
    let
      val sizeMemo : (int * int) VarMap.map ref = ref VarMap.empty

      fun measure (node : Term.t) : int * int =
        case node of
          Term.Var v =>
            (case VarMap.find (!sizeMemo, v) of
               SOME res => res
             | NONE =>
                 (case VarMap.find (env, v) of
                    NONE => (1, 0)
                  | SOME rhs =>
                      let
                        val res = measure rhs
                      in
                        sizeMemo := VarMap.insert (!sizeMemo, v, res);
                        res
                      end))
        | Term.App (_, []) => (1, 0)
        | Term.App (_, args) =>
            let
              fun foldArgs ([], nAcc, dMax) =
                    let
                      val dTotal = dMax + 1
                    in
                      if nAcc > maxNodes then
                        raise Signature.LogicError
                          (ctx ^ ": unifier exceeds maximum term node count")
                      else if dTotal > Term.maxTermDepth then
                        raise Signature.LogicError
                          (ctx ^ ": unifier exceeds maximum term depth")
                      else
                        (nAcc, dTotal)
                    end
                | foldArgs (a :: rest, nAcc, dMax) =
                    let
                      val (an, ad) = measure a
                      val n1 = nAcc + an
                    in
                      if n1 > maxNodes then
                        raise Signature.LogicError
                          (ctx ^ ": unifier exceeds maximum term node count")
                      else
                        foldArgs (rest, n1, Int.max (dMax, ad))
                    end
            in
              foldArgs (args, 1, 0)
            end

      val envList = VarMap.toList env

      val () =
        List.app
          (fn (v, rhs) =>
             let
               val (n, d) = measure rhs
             in
               if n > maxNodes then
                 raise Signature.LogicError
                   (ctx ^ ": unifier exceeds maximum term node count")
               else if d > Term.maxTermDepth then
                 raise Signature.LogicError
                   (ctx ^ ": unifier exceeds maximum term depth")
               else
                 sizeMemo := VarMap.insert (!sizeMemo, v, (n, d))
             end)
          envList

      val expMemo : Term.t VarMap.map ref = ref VarMap.empty

      fun expand (node : Term.t) : Term.t =
        case node of
          Term.Var v =>
            (case VarMap.find (!expMemo, v) of
               SOME tm' => tm'
             | NONE =>
                 (case VarMap.find (env, v) of
                    NONE => node
                  | SOME rhs =>
                      let
                        val rhs' = expand rhs
                      in
                        expMemo := VarMap.insert (!expMemo, v, rhs');
                        rhs'
                      end))
        | Term.App (f, args) => Term.App (f, List.map expand args)

      fun build ([], subAcc) = subAcc
        | build ((v, rhs) :: rest, subAcc) =
            let
              val rhs' = expand rhs
            in
              if Term.equal (rhs', Term.Var v) then build (rest, subAcc)
              else build (rest, Term.extendSubst (subAcc, v, rhs'))
            end
    in
      build (envList, Term.emptySubst)
    end

  fun unifyListWithFrozen
        (ctx : string,
         maxNodes : int,
         sig0 : Signature.t,
         frozen : VarSet.set,
         eqs : Term.equation list) : Term.subst option =
    let
      (* Validate all terms first and verify sort equality on every equation. *)
      fun checkAll ([], ok) = ok
        | checkAll ((s, t) :: rest, ok) =
            let
              val ss = Term.sortOf (sig0, s)
              val ts = Term.sortOf (sig0, t)
            in
              checkAll (rest, ok andalso (ss = ts))
            end

      fun zipPush ([], [], acc) = SOME acc
        | zipPush (a :: aRest, b :: bRest, acc) = zipPush (aRest, bRest, (a, b) :: acc)
        | zipPush _ = NONE

      fun solve ([], env, _) = SOME env
        | solve ((s0, t0) :: rest, env, eqUf) =
            let
              val (svOpt, s) = derefTriWithVar (env, s0)
              val (tvOpt, t) = derefTriWithVar (env, t0)
            in
              if Term.equal (s, t) then solve (rest, env, eqUf)
              else
                case (s, t) of
                  (Term.Var v, Term.Var w) =>
                    let
                      val vf = VarSet.member (frozen, v)
                      val wf = VarSet.member (frozen, w)
                    in
                      if #sort v <> #sort w then NONE
                      else if not vf andalso wf then
                        solve (rest, VarMap.insert (env, v, t), eqUf)
                      else if vf andalso not wf then
                        solve (rest, VarMap.insert (env, w, s), eqUf)
                      else if vf andalso wf then
                        NONE
                      else
                        solve (rest, VarMap.insert (env, v, t), eqUf)
                    end
                | (Term.Var v, _) =>
                    if VarSet.member (frozen, v) then NONE
                    else if occursTri (env, v, t) then NONE
                    else solve (rest, VarMap.insert (env, v, t), eqUf)
                | (_, Term.Var w) =>
                    if VarSet.member (frozen, w) then NONE
                    else if occursTri (env, w, s) then NONE
                    else solve (rest, VarMap.insert (env, w, s), eqUf)
                | (Term.App (f, ss), Term.App (g, ts)) =>
                    let
                      val alreadyEquated =
                        case (svOpt, tvOpt) of
                          (SOME sv, SOME tv) => eqVar (ufFind (eqUf, sv), ufFind (eqUf, tv))
                        | _ => false
                    in
                      if alreadyEquated then solve (rest, env, eqUf)
                      else if f <> g then NONE
                      else
                        let
                          val eqUf' =
                            case (svOpt, tvOpt) of
                              (SOME sv, SOME tv) => ufUnion (eqUf, sv, tv)
                            | _ => eqUf
                        in
                          case zipPush (ss, ts, rest) of
                            NONE => NONE
                          | SOME work' => solve (work', env, eqUf')
                        end
                    end
            end
    in
      if not (checkAll (eqs, true)) then NONE
      else
        case solve (eqs, VarMap.empty, VarMap.empty) of
          NONE => NONE
        | SOME env => SOME (materializeTri (ctx, maxNodes, env))
    end

  fun unifyList (sig0 : Signature.t, eqs : Term.equation list) : Term.subst option =
    unifyListWithFrozen ("Unify.unifyList", Term.maxTermNodes, sig0, VarSet.empty, eqs)

  fun unify (sig0 : Signature.t, s : Term.t, t : Term.t) : Term.subst option =
    unifyListWithFrozen ("Unify.unify", Term.maxTermNodes, sig0, VarSet.empty, [(s, t)])

  (* ---- Section 2: Syntactic Matching & Plotkin Anti-Unification ---- *)

  fun matchTerm (sig0 : Signature.t, pattern : Term.t, target : Term.t) : Term.subst option =
    let
      val pSort = Term.sortOf (sig0, pattern)
      val tSort = Term.sortOf (sig0, target)

      fun goList ([], [], env) = SOME env
        | goList (p :: ps, t :: ts, env) =
            (case go (p, t, env) of
               NONE => NONE
             | SOME env' => goList (ps, ts, env'))
        | goList _ = NONE

      and go (Term.Var v, t, env) =
            (case VarMap.find (env, v) of
               NONE => SOME (VarMap.insert (env, v, t))
             | SOME prev => if Term.equal (prev, t) then SOME env else NONE)
        | go (Term.App (f, ps), Term.App (g, ts), env) =
            if f = g then goList (ps, ts, env) else NONE
        | go (Term.App _, Term.Var _, _) = NONE
    in
      if pSort <> tSort then NONE
      else
        case go (pattern, target, VarMap.empty) of
          NONE => NONE
        | SOME env =>
            SOME
              (VarMap.foldri
                 (fn (v, rhs, acc) =>
                    if Term.equal (rhs, Term.Var v) then acc
                    else Term.extendSubst (acc, v, rhs))
                 Term.emptySubst
                 env)
    end

  fun antiUnify (sig0 : Signature.t, s : Term.t, t : Term.t) : Term.t * Term.subst * Term.subst =
    let
      val sSort = Term.sortOf (sig0, s)
      val tSort = Term.sortOf (sig0, t)
      val () =
        if sSort <> tSort then
          raise Signature.LogicError "Unify.antiUnify: terms have different sorts"
        else ()

      val avoidMax =
        List.foldl
          (fn (v, m) => Int.max (#index v, m))
          0
          (Term.vars s @ Term.vars t)

      val nextIdx : int ref = ref (avoidMax + 1)
      val memo : Term.var TermPairMap.map ref = ref TermPairMap.empty
      val subS : Term.subst ref = ref Term.emptySubst
      val subT : Term.subst ref = ref Term.emptySubst

      fun freshDisagreement (curSort : Signature.sort_id, a : Term.t, b : Term.t) : Term.t =
        case TermPairMap.find (!memo, (a, b)) of
          SOME v => Term.Var v
        | NONE =>
            let
              val idx = !nextIdx
              val () = nextIdx := idx + 1
              val v : Term.var = {name = "_g", index = idx, sort = curSort}
            in
              memo := TermPairMap.insert (!memo, (a, b), v);
              subS := Term.extendSubst (!subS, v, a);
              subT := Term.extendSubst (!subT, v, b);
              Term.Var v
            end

      fun lggArgs ([], [], [], revAcc) = List.rev revAcc
        | lggArgs (sr :: srs, a :: aRest, b :: bRest, revAcc) =
            lggArgs (srs, aRest, bRest, lgg (sr, a, b) :: revAcc)
        | lggArgs _ =
            raise Signature.LogicError "Unify.antiUnify: internal arity mismatch"

      and lgg (curSort : Signature.sort_id, a : Term.t, b : Term.t) : Term.t =
        if Term.equal (a, b) then a
        else
          case (a, b) of
            (Term.App (f, aArgs), Term.App (g, bArgs)) =>
              if f = g then
                let
                  val argSorts = #argSorts (Signature.symbolInfo (sig0, f))
                in
                  Term.App (f, lggArgs (argSorts, aArgs, bArgs, []))
                end
              else
                freshDisagreement (curSort, a, b)
          | _ => freshDisagreement (curSort, a, b)

      val res = lgg (sSort, s, t)
    in
      (res, !subS, !subT)
    end

  (* ---- Section 3: Theory Analysis, Boolean Ring ANF & Canonical E-Equality ---- *)

  type br_spec = {
    xorSym : Signature.symbol_id,
    andSym : Signature.symbol_id,
    zeroSym : Signature.symbol_id,
    oneSym : Signature.symbol_id,
    sort : Signature.sort_id
  }

  datatype th_tag =
      TagFree
    | TagC of Signature.symbol_id
    | TagAc of Signature.symbol_id
    | TagAc1 of Signature.symbol_id * Signature.symbol_id
    | TagBr of int

  fun compareThTag (TagFree, TagFree) = EQUAL
    | compareThTag (TagFree, _) = LESS
    | compareThTag (_, TagFree) = GREATER
    | compareThTag (TagC a, TagC b) = Signature.compareSymbol (a, b)
    | compareThTag (TagC _, _) = LESS
    | compareThTag (_, TagC _) = GREATER
    | compareThTag (TagAc a, TagAc b) = Signature.compareSymbol (a, b)
    | compareThTag (TagAc _, _) = LESS
    | compareThTag (_, TagAc _) = GREATER
    | compareThTag (TagAc1 (a1, _), TagAc1 (b1, _)) = Signature.compareSymbol (a1, b1)
    | compareThTag (TagAc1 _, _) = LESS
    | compareThTag (_, TagAc1 _) = GREATER
    | compareThTag (TagBr i, TagBr j) = Int.compare (i, j)

  structure ThTagMap = OrdMapFn(struct
    type ord_key = th_tag
    val compare = compareThTag
  end)

  type theory_info = {
    symTag : th_tag SymMap.map,
    brSpecs : br_spec vector
  }

  fun validateBrSpec
        (sig0 : Signature.t,
         {xorSym, andSym, zeroSym, oneSym} : {
           xorSym : Signature.symbol_id,
           andSym : Signature.symbol_id,
           zeroSym : Signature.symbol_id,
           oneSym : Signature.symbol_id
         }) : br_spec =
    let
      val xorInfo = Signature.symbolInfo (sig0, xorSym)
      val andInfo = Signature.symbolInfo (sig0, andSym)
      val zeroInfo = Signature.symbolInfo (sig0, zeroSym)
      val oneInfo = Signature.symbolInfo (sig0, oneSym)
      val bSort = #resultSort zeroInfo
      val () =
        if xorSym = andSym orelse xorSym = zeroSym orelse xorSym = oneSym
           orelse andSym = zeroSym orelse andSym = oneSym orelse zeroSym = oneSym then
          raise Signature.LogicError
            "Unify: Boolean ring symbols (xor, and, zero, one) must be pairwise distinct"
        else ()
      val () =
        if not (List.null (#argSorts zeroInfo)) then
          raise Signature.LogicError "Unify: Boolean ring zeroSym must be nullary"
        else if not (List.null (#argSorts oneInfo)) orelse #resultSort oneInfo <> bSort then
          raise Signature.LogicError
            "Unify: Boolean ring oneSym must be nullary of the same sort as zeroSym"
        else if #argSorts xorInfo <> [bSort, bSort] orelse #resultSort xorInfo <> bSort then
          raise Signature.LogicError
            "Unify: Boolean ring xorSym must have homogeneous binary sort (b, b) -> b"
        else if #argSorts andInfo <> [bSort, bSort] orelse #resultSort andInfo <> bSort then
          raise Signature.LogicError
            "Unify: Boolean ring andSym must have homogeneous binary sort (b, b) -> b"
        else ()
    in
      {xorSym = xorSym, andSym = andSym, zeroSym = zeroSym, oneSym = oneSym, sort = bSort}
    end

  fun eqBrSpec (a : br_spec, b : br_spec) : bool =
    #xorSym a = #xorSym b andalso #andSym a = #andSym b
    andalso #zeroSym a = #zeroSym b andalso #oneSym a = #oneSym b

  fun analyzeTheory (sig0 : Signature.t, theory : eq_theory) : theory_info =
    let
      val useC : bool ref = ref false
      val useAc : bool ref = ref false
      val useAc1 : bool ref = ref false
      val brList : br_spec list ref = ref []

      fun collect (th : eq_theory) : unit =
        case th of
          EmptyTheory => ()
        | TheoryC => useC := true
        | TheoryAc => useAc := true
        | TheoryAc1 => useAc1 := true
        | TheoryBooleanRing raw =>
            let
              val spec = validateBrSpec (sig0, raw)
            in
              if List.exists (fn s => eqBrSpec (s, spec)) (!brList) then ()
              else brList := spec :: (!brList)
            end
        | CombinedTheory ts => List.app collect ts

      val () = collect theory
      val brVec = Vector.fromList (List.rev (!brList))
      val tagMap : th_tag SymMap.map ref = ref SymMap.empty

      fun claimSym (sym : Signature.symbol_id, tag : th_tag, errMsg : string) : unit =
        case SymMap.find (!tagMap, sym) of
          NONE => tagMap := SymMap.insert (!tagMap, sym, tag)
        | SOME existing =>
            if compareThTag (existing, tag) = EQUAL then ()
            else raise Signature.LogicError errMsg

      val () =
        Vector.appi
          (fn (idx, spec) =>
             let
               val tag = TagBr idx
               val msg = "Unify: conflicting Boolean ring symbol assignment"
             in
               claimSym (#xorSym spec, tag, msg);
               claimSym (#andSym spec, tag, msg);
               claimSym (#zeroSym spec, tag, msg);
               claimSym (#oneSym spec, tag, msg)
             end)
          brVec

      val allSyms = Signature.symbols sig0

      val () =
        if !useAc1 then
          List.app
            (fn sym =>
               if SymMap.member (!tagMap, sym) then ()
               else if Signature.isAc (sig0, sym) then
                 case Signature.identityOf (sig0, sym) of
                   SOME idSym =>
                     let
                       val tag = TagAc1 (sym, idSym)
                     in
                       claimSym (sym, tag, "Unify: non-disjoint AC1 theory symbol");
                       claimSym (idSym, tag, "Unify: non-disjoint AC1 identity constant")
                     end
                 | NONE =>
                     claimSym (sym, TagAc sym, "Unify: non-disjoint AC theory symbol")
               else ())
            allSyms
        else ()

      val () =
        if !useAc then
          List.app
            (fn sym =>
               if SymMap.member (!tagMap, sym) then ()
               else if Signature.isAc (sig0, sym) then
                 claimSym (sym, TagAc sym, "Unify: non-disjoint AC theory symbol")
               else ())
            allSyms
        else ()

      val () =
        if !useC then
          List.app
            (fn sym =>
               if SymMap.member (!tagMap, sym) then ()
               else if Signature.isCommutative (sig0, sym) then
                 claimSym (sym, TagC sym, "Unify: non-disjoint C theory symbol")
               else ())
            allSyms
        else ()
    in
      {symTag = !tagMap, brSpecs = brVec}
    end

  fun tagOfSym (tinfo : theory_info, sym : Signature.symbol_id) : th_tag =
    case SymMap.find (#symTag tinfo, sym) of
      SOME tag => tag
    | NONE => TagFree

  (* ---- Zhegalkin ANF (Multilinear Polynomials over GF(2)) ---- *)

  type anf_mono = Term.t list  (* Strictly sorted ascending atoms; [] = 1 *)
  type anf = anf_mono list     (* Strictly sorted ascending monomials; [] = 0 *)

  val maxAnfTerms : int = 65536
  val anfZero : anf = []
  val anfOne : anf = [[]]

  fun compareMono (m1 : anf_mono, m2 : anf_mono) : order =
    case Int.compare (List.length m1, List.length m2) of
      EQUAL => compareTermList (m1, m2)
    | ord => ord

  fun monoMul (m1 : anf_mono, m2 : anf_mono) : anf_mono =
    let
      fun go ([], ys, revAcc) = List.revAppend (revAcc, ys)
        | go (xs, [], revAcc) = List.revAppend (revAcc, xs)
        | go (x :: xs, y :: ys, revAcc) =
            (case Term.compare (x, y) of
               LESS => go (xs, y :: ys, x :: revAcc)
             | GREATER => go (x :: xs, ys, y :: revAcc)
             | EQUAL => go (xs, ys, x :: revAcc))
    in
      go (m1, m2, [])
    end

  fun anfAdd (p : anf, q : anf) : anf =
    let
      fun go ([], ys, revAcc, cnt) =
            let
              val total = cnt + List.length ys
            in
              if total > maxAnfTerms then
                raise Signature.LogicError "Unify: Boolean ring ANF term limit exceeded"
              else
                List.revAppend (revAcc, ys)
            end
        | go (xs, [], revAcc, cnt) =
            let
              val total = cnt + List.length xs
            in
              if total > maxAnfTerms then
                raise Signature.LogicError "Unify: Boolean ring ANF term limit exceeded"
              else
                List.revAppend (revAcc, xs)
            end
        | go (x :: xs, y :: ys, revAcc, cnt) =
            (case compareMono (x, y) of
               LESS =>
                 if cnt + 1 > maxAnfTerms then
                   raise Signature.LogicError "Unify: Boolean ring ANF term limit exceeded"
                 else
                   go (xs, y :: ys, x :: revAcc, cnt + 1)
             | GREATER =>
                 if cnt + 1 > maxAnfTerms then
                   raise Signature.LogicError "Unify: Boolean ring ANF term limit exceeded"
                 else
                   go (x :: xs, ys, y :: revAcc, cnt + 1)
             | EQUAL => go (xs, ys, revAcc, cnt))
    in
      go (p, q, [], 0)
    end

  fun anfCanonFromMonos (ms : anf_mono list) : anf =
    let
      val sorted = ListSort.sort compareMono ms
      fun cancelPairs ([], revAcc) = List.rev revAcc
        | cancelPairs ([m], revAcc) = List.rev (m :: revAcc)
        | cancelPairs (m1 :: m2 :: rest, revAcc) =
            if compareMono (m1, m2) = EQUAL then cancelPairs (rest, revAcc)
            else cancelPairs (m2 :: rest, m1 :: revAcc)
    in
      cancelPairs (sorted, [])
    end

  fun anfMul (p : anf, q : anf) : anf =
    case (p, q) of
      ([], _) => []
    | (_, []) => []
    | ([[]], _) => q
    | (_, [[]]) => p
    | _ =>
        let
          fun mulOne (m : anf_mono, ys : anf, acc : anf) : anf =
            let
              val raw = List.map (fn y => monoMul (m, y)) ys
            in
              anfAdd (acc, anfCanonFromMonos raw)
            end
        in
          List.foldl (fn (m, acc) => mulOne (m, q, acc)) [] p
        end

  fun anfOr (p : anf, q : anf) : anf =
    anfAdd (p, anfAdd (q, anfMul (p, q)))

  fun termToAnf (br : br_spec, tm : Term.t) : anf =
    case tm of
      Term.App (f, []) =>
        if f = #zeroSym br then anfZero
        else if f = #oneSym br then anfOne
        else [[tm]]
    | Term.App (f, [a, b]) =>
        if f = #xorSym br then anfAdd (termToAnf (br, a), termToAnf (br, b))
        else if f = #andSym br then anfMul (termToAnf (br, a), termToAnf (br, b))
        else [[tm]]
    | _ => [[tm]]

  fun monoToTerm (br : br_spec, m : anf_mono) : Term.t =
    case m of
      [] => Term.App (#oneSym br, [])
    | [a] => a
    | a :: rest =>
        List.foldl (fn (b, acc) => Term.App (#andSym br, [acc, b])) a rest

  fun anfToTerm (br : br_spec, p : anf) : Term.t =
    case p of
      [] => Term.App (#zeroSym br, [])
    | m :: rest =>
        List.foldl
          (fn (m', acc) => Term.App (#xorSym br, [acc, monoToTerm (br, m')]))
          (monoToTerm (br, m))
          rest

  (* ---- Bottom-Up E-Canonicalization for Verifier & Deduplication ---- *)

  val flattenAcTerm = LogicUtil.flattenAc

  fun rebuildAcTerm (acSym : Signature.symbol_id, idOpt : Signature.symbol_id option,
                     terms : Term.t list) : Term.t =
    case terms of
      [] =>
        (case idOpt of
           SOME e => Term.App (e, [])
         | NONE => raise Signature.LogicError "Unify: internal empty AC term")
    | [a] => a
    | a :: rest =>
        List.foldl (fn (b, acc) => Term.App (acSym, [acc, b])) a rest

  fun canonE (tinfo : theory_info, tm : Term.t) : Term.t =
    case tm of
      Term.Var _ => tm
    | Term.App (f, args) =>
        let
          val cArgs = List.map (fn a => canonE (tinfo, a)) args
          val rebuilt = Term.App (f, cArgs)
        in
          case tagOfSym (tinfo, f) of
            TagFree => rebuilt
          | TagC _ =>
              (case cArgs of
                 [a, b] =>
                   if Term.compare (a, b) = GREATER then Term.App (f, [b, a])
                   else Term.App (f, [a, b])
               | _ => rebuilt)
          | TagAc acSym =>
              let
                val flat = flattenAcTerm (acSym, rebuilt, [])
                val sorted = ListSort.sort Term.compare flat
              in
                rebuildAcTerm (acSym, NONE, sorted)
              end
          | TagAc1 (acSym, idSym) =>
              if f = idSym then rebuilt
              else
                let
                  val idTm = Term.App (idSym, [])
                  val flat = flattenAcTerm (acSym, rebuilt, [])
                  val filtered = List.filter (fn x => not (Term.equal (x, idTm))) flat
                  val sorted = ListSort.sort Term.compare filtered
                in
                  rebuildAcTerm (acSym, SOME idSym, sorted)
                end
          | TagBr idx =>
              let
                val br = Vector.sub (#brSpecs tinfo, idx)
              in
                anfToTerm (br, termToAnf (br, rebuilt))
              end
        end

  (* ---- Independent Verifiers ---- *)

  fun checkSubstWellSorted (sig0 : Signature.t, sub : Term.subst) : bool =
    List.all
      (fn (v, rhs) =>
         let
           val _ = Signature.sortName (sig0, #sort v)
         in
           Term.sortOf (sig0, rhs) = #sort v
         end)
      (Term.substToList sub)

  fun verifySyntacticUnifier (sig0 : Signature.t, eqs : Term.equation list, sub : Term.subst) : bool =
    (if not (checkSubstWellSorted (sig0, sub)) then false
     else
       List.all
         (fn (s, t) =>
            Term.sortOf (sig0, s) = Term.sortOf (sig0, t)
            andalso Term.equal (Term.applySubst (sub, s), Term.applySubst (sub, t)))
         eqs)
    handle Signature.LogicError _ => false

  fun verifyEUnifierWithInfo (sig0 : Signature.t, tinfo : theory_info,
                              eqs : Term.equation list, sub : Term.subst) : bool =
    (if not (checkSubstWellSorted (sig0, sub)) then false
     else
       List.all
         (fn (s, t) =>
            Term.sortOf (sig0, s) = Term.sortOf (sig0, t)
            andalso
            Term.equal
              (canonE (tinfo, Term.applySubst (sub, s)),
               canonE (tinfo, Term.applySubst (sub, t))))
         eqs)
    handle Signature.LogicError _ => false

  fun verifyEUnifier (sig0 : Signature.t, theory : eq_theory,
                      eqs : Term.equation list, sub : Term.subst) : bool =
    (let
       val tinfo = analyzeTheory (sig0, theory)
     in
       verifyEUnifierWithInfo (sig0, tinfo, eqs, sub)
     end)
    handle Signature.LogicError _ => false

  fun verifyHoUnifier (hs : HoTerm.ho_sig,
                       eqs : (HoTerm.t * HoTerm.t) list,
                       sub : HoTerm.meta_subst) : bool =
    (let
       val bindingsOk =
         List.all
           (fn (mv, rhs) => HoTerm.typeOf (hs, rhs) = #ty mv)
           (HoTerm.metaSubstToList sub)
     in
       if not bindingsOk then false
       else
         List.all
           (fn (s, t) =>
              HoTerm.typeOf (hs, s) = HoTerm.typeOf (hs, t)
              andalso
              let
                val s' =
                  HoTerm.betaEtaNormalize
                    {maxSteps = HoTerm.maxBetaSteps}
                    (hs, HoTerm.applyMetaSubst (sub, s))
                val t' =
                  HoTerm.betaEtaNormalize
                    {maxSteps = HoTerm.maxBetaSteps}
                    (hs, HoTerm.applyMetaSubst (sub, t))
              in
                HoTerm.alphaEqual (s', t')
              end)
           eqs
     end)
    handle Signature.LogicError _ => false

  (* ---- Section 4: C-Unification (Direct + Swapped Branching) ---- *)

  fun solveCSystem
        (bdg : budget,
         maxNodes : int,
         stepsRef : int ref,
         truncRef : bool ref,
         sig0 : Signature.t,
         cPred : Signature.symbol_id -> bool,
         frozen : VarSet.set,
         eqs : Term.equation list) : Term.subst list =
    let
      val results : Term.subst list ref = ref []
      val resCount : int ref = ref 0

      fun zipPush ([], [], acc) = SOME acc
        | zipPush (a :: aRest, b :: bRest, acc) = zipPush (aRest, bRest, (a, b) :: acc)
        | zipPush _ = NONE

      fun search (work : Term.equation list,
                  env : Term.t VarMap.map,
                  eqUf : Term.var VarMap.map) : unit =
        if !truncRef then ()
        else
          let
            val st = !stepsRef + 1
            val () = stepsRef := st
          in
            if st > #maxSteps bdg then truncRef := true
            else
              case work of
                [] =>
                  if !resCount >= #maxUnifiers bdg then truncRef := true
                  else
                    let
                      val sub = materializeTri ("Unify.unifyC", maxNodes, env)
                    in
                      results := sub :: (!results);
                      resCount := !resCount + 1
                    end
              | (s0, t0) :: rest =>
                  let
                    val (svOpt, s) = derefTriWithVar (env, s0)
                    val (tvOpt, t) = derefTriWithVar (env, t0)
                  in
                    if Term.equal (s, t) then search (rest, env, eqUf)
                    else
                      case (s, t) of
                        (Term.Var v, Term.Var w) =>
                          let
                            val vf = VarSet.member (frozen, v)
                            val wf = VarSet.member (frozen, w)
                          in
                            if #sort v <> #sort w then ()
                            else if not vf andalso wf then
                              search (rest, VarMap.insert (env, v, t), eqUf)
                            else if vf andalso not wf then
                              search (rest, VarMap.insert (env, w, s), eqUf)
                            else if vf andalso wf then ()
                            else
                              search (rest, VarMap.insert (env, v, t), eqUf)
                          end
                      | (Term.Var v, _) =>
                          if VarSet.member (frozen, v) then ()
                          else if occursTri (env, v, t) then ()
                          else search (rest, VarMap.insert (env, v, t), eqUf)
                      | (_, Term.Var w) =>
                          if VarSet.member (frozen, w) then ()
                          else if occursTri (env, w, s) then ()
                          else search (rest, VarMap.insert (env, w, s), eqUf)
                      | (Term.App (f, ss), Term.App (g, ts)) =>
                          let
                            val alreadyEquated =
                              case (svOpt, tvOpt) of
                                (SOME sv, SOME tv) => eqVar (ufFind (eqUf, sv), ufFind (eqUf, tv))
                              | _ => false
                          in
                            if alreadyEquated then search (rest, env, eqUf)
                            else if f <> g then ()
                            else
                              let
                                val eqUf' =
                                  case (svOpt, tvOpt) of
                                    (SOME sv, SOME tv) => ufUnion (eqUf, sv, tv)
                                  | _ => eqUf
                              in
                                if cPred f then
                                  (case (ss, ts) of
                                     ([s1, s2], [t1, t2]) =>
                                       (search ((s1, t1) :: (s2, t2) :: rest, env, eqUf');
                                        if not (!truncRef)
                                           andalso not (Term.equal (s1, s2))
                                           andalso not (Term.equal (t1, t2)) then
                                          search ((s1, t2) :: (s2, t1) :: rest, env, eqUf')
                                        else ())
                                   | _ => ())
                                else
                                  (case zipPush (ss, ts, rest) of
                                     NONE => ()
                                   | SOME work' => search (work', env, eqUf'))
                              end
                          end
                  end
          end

      val () = search (eqs, VarMap.empty, VarMap.empty)
    in
      List.rev (!results)
    end

  (* ---- Section 5: Contejean-Devie (1994) Homogeneous Linear Diophantine Solver ---- *)

  fun vecLeq (a : int vector, b : int vector) : bool =
    let
      val n = Vector.length a
      fun go i =
        if i >= n then true
        else if Vector.sub (a, i) > Vector.sub (b, i) then false
        else go (i + 1)
    in
      go 0
    end

  fun vecInc (v : int vector, idx : int) : int vector =
    Vector.tabulate (Vector.length v, fn i => if i = idx then Vector.sub (v, i) + 1 else Vector.sub (v, i))

  fun boolVecSet (v : bool vector, idx : int) : bool vector =
    Vector.tabulate (Vector.length v, fn i => i = idx orelse Vector.sub (v, i))

  type cd_state = {
    vec : int vector,
    defect : int,
    sumX : int,
    sumY : int,
    constSum : int,
    frozen : bool vector
  }

  fun solveDiophantine
        (bdg : budget,
         stepsRef : int ref,
         truncRef : bool ref,
         lhsCoeffs : int list,
         rhsCoeffs : int list,
         lhsIsConst : bool list,
         rhsIsConst : bool list) : int vector list =
    let
      val m = List.length lhsCoeffs
      val n = List.length rhsCoeffs
      val q = m + n
      val coeffs = Vector.fromList (lhsCoeffs @ List.map Int.~ rhsCoeffs)
      val isConstVec = Vector.fromList (lhsIsConst @ rhsIsConst)
      val maxA = List.foldl Int.max 0 lhsCoeffs
      val maxB = List.foldl Int.max 0 rhsCoeffs
      val maxBasis = #maxDiophantineBasis bdg

      val basis : int vector list ref = ref []
      val basisCount : int ref = ref 0

      fun isDominated (v : int vector) : bool =
        List.exists (fn b => vecLeq (b, v)) (!basis)

      val zeroVec = Vector.tabulate (q, fn _ => 0)
      val falseVec = Vector.tabulate (q, fn _ => false)

      fun initQueue (i : int, curFrozen : bool vector, qAcc : cd_state Queue.t) : cd_state Queue.t =
        if i >= m then qAcc
        else
          let
            val cInc = if Vector.sub (isConstVec, i) then 1 else 0
            val st : cd_state = {
              vec = vecInc (zeroVec, i),
              defect = Vector.sub (coeffs, i),
              sumX = 1,
              sumY = 0,
              constSum = cInc,
              frozen = curFrozen
            }
            val qNext = if 1 <= maxB then Queue.enqueue (qAcc, st) else qAcc
          in
            initQueue (i + 1, boolVecSet (curFrozen, i), qNext)
          end

      fun expandRange
            (node : cd_state,
             k : int,
             hi : int,
             curFrozen : bool vector,
             qAcc : cd_state Queue.t) : cd_state Queue.t =
        if k >= hi orelse !truncRef then qAcc
        else if Vector.sub (curFrozen, k) then
          expandRange (node, k + 1, hi, curFrozen, qAcc)
        else
          let
            val newSumX = if k < m then #sumX node + 1 else #sumX node
            val newSumY = if k >= m then #sumY node + 1 else #sumY node
            val newConstSum =
              if Vector.sub (isConstVec, k) then #constSum node + 1 else #constSum node
            val nextFrozen = boolVecSet (curFrozen, k)
          in
            if newSumX > maxB orelse newSumY > maxA orelse newConstSum > 1 then
              expandRange (node, k + 1, hi, nextFrozen, qAcc)
            else
              let
                val newVec = vecInc (#vec node, k)
              in
                if isDominated newVec then
                  expandRange (node, k + 1, hi, nextFrozen, qAcc)
                else
                  let
                    val child : cd_state = {
                      vec = newVec,
                      defect = #defect node + Vector.sub (coeffs, k),
                      sumX = newSumX,
                      sumY = newSumY,
                      constSum = newConstSum,
                      frozen = curFrozen
                    }
                  in
                    expandRange (node, k + 1, hi, nextFrozen, Queue.enqueue (qAcc, child))
                  end
              end
          end

      fun bfs (queue : cd_state Queue.t) : unit =
        if !truncRef then ()
        else
          case Queue.dequeue queue of
            NONE => ()
          | SOME (node, qRest) =>
              let
                val st = !stepsRef + 1
                val () = stepsRef := st
              in
                if st > #maxSteps bdg then truncRef := true
                else if isDominated (#vec node) then bfs qRest
                else if #defect node = 0 then
                  if !basisCount >= maxBasis then truncRef := true
                  else
                    (basis := #vec node :: (!basis);
                     basisCount := !basisCount + 1;
                     bfs qRest)
                else if #defect node < 0 then
                  bfs (expandRange (node, 0, m, #frozen node, qRest))
                else
                  bfs (expandRange (node, m, q, #frozen node, qRest))
              end

      val () = bfs (initQueue (0, falseVec, Queue.empty))
    in
      List.rev (!basis)
    end

  (* ---- Section 6: Stickel AC & AC1 Unification (Elementary + Constants) ---- *)

  fun groupMultiset (ts : Term.t list) : (Term.t * int) list =
    let
      val sorted = ListSort.sort Term.compare ts
      fun go ([], revAcc) = List.rev revAcc
        | go (x :: rest, []) = go (rest, [(x, 1)])
        | go (x :: rest, (cur, cnt) :: accRest) =
            if Term.equal (x, cur) then go (rest, (cur, cnt + 1) :: accRest)
            else go (rest, (x, 1) :: (cur, cnt) :: accRest)
    in
      go (sorted, [])
    end

  fun cancelGroups (xs : (Term.t * int) list, ys : (Term.t * int) list)
        : (Term.t * int) list * (Term.t * int) list =
    let
      fun go ([], bs, revA, revB) = (List.rev revA, List.revAppend (revB, bs))
        | go (as0, [], revA, revB) = (List.revAppend (revA, as0), List.rev revB)
        | go ((a, ca) :: as0, (b, cb) :: bs0, revA, revB) =
            (case Term.compare (a, b) of
               LESS => go (as0, (b, cb) :: bs0, (a, ca) :: revA, revB)
             | GREATER => go ((a, ca) :: as0, bs0, revA, (b, cb) :: revB)
             | EQUAL =>
                 if ca = cb then go (as0, bs0, revA, revB)
                 else if ca > cb then go (as0, bs0, (a, ca - cb) :: revA, revB)
                 else go (as0, bs0, revA, (b, cb - ca) :: revB))
    in
      go (xs, ys, [], [])
    end

  fun repeatAtom (tm : Term.t, n : int, acc : Term.t list) : Term.t list =
    if n <= 0 then acc else repeatAtom (tm, n - 1, tm :: acc)

  fun buildAcFromGroups (acSym : Signature.symbol_id,
                         idOpt : Signature.symbol_id option,
                         groups : (Term.t * int) list) : Term.t =
    let
      val flat =
        List.foldr (fn ((tm, c), acc) => repeatAtom (tm, c, acc)) [] groups
    in
      rebuildAcTerm (acSym, idOpt, ListSort.sort Term.compare flat)
    end

  fun isConstAtom (frozen : VarSet.set, tm : Term.t) : bool =
    case tm of
      Term.Var v => VarSet.member (frozen, v)
    | Term.App _ => true

  fun simplifyFreshSingletons
        (freshSet : VarSet.set,
         bindings : (Term.var * Term.t) list) : Term.subst =
    let
      fun findSingleton [] = NONE
        | findSingleton ((origV, Term.Var z) :: rest) =
            if VarSet.member (freshSet, z) then SOME (z, origV)
            else findSingleton rest
        | findSingleton (_ :: rest) = findSingleton rest

      fun loop (cur : (Term.var * Term.t) list) : (Term.var * Term.t) list =
        case findSingleton cur of
          NONE => cur
        | SOME (z, origV) =>
            let
              val repSub = Term.singletonSubst (z, Term.Var origV)
              val next =
                List.mapPartial
                  (fn (v, rhs) =>
                     let
                       val rhs' = Term.applySubst (repSub, rhs)
                     in
                       if Term.equal (rhs', Term.Var v) then NONE
                       else SOME (v, rhs')
                     end)
                  cur
            in
              loop next
            end
    in
      Term.substFromList (loop bindings)
    end

  fun solveOneAcEq
        (bdg : budget,
         stepsRef : int ref,
         truncRef : bool ref,
         nextIdxRef : int ref,
         sig0 : Signature.t,
         acSym : Signature.symbol_id,
         idOpt : Signature.symbol_id option,
         frozen : VarSet.set,
         lhs : Term.t,
         rhs : Term.t) : Term.subst list =
    let
      val acSort = #resultSort (Signature.symbolInfo (sig0, acSym))
      fun stripId ts =
        case idOpt of
          NONE => ts
        | SOME idSym =>
            let
              val idTm = Term.App (idSym, [])
            in
              List.filter (fn x => not (Term.equal (x, idTm))) ts
            end
      val lhsFlat = stripId (flattenAcTerm (acSym, lhs, []))
      val rhsFlat = stripId (flattenAcTerm (acSym, rhs, []))
      val (lhsG, rhsG) = cancelGroups (groupMultiset lhsFlat, groupMultiset rhsFlat)
    in
      case (lhsG, rhsG) of
        ([], []) => [Term.emptySubst]
      | ([], _) =>
          (case idOpt of
             NONE => []
           | SOME idSym =>
               if List.exists (fn (a, _) => isConstAtom (frozen, a)) rhsG then []
               else
                 let
                   val idTm = Term.App (idSym, [])
                   val sub =
                     List.foldl
                       (fn ((tm, _), acc) =>
                          case tm of
                            Term.Var v => Term.extendSubst (acc, v, idTm)
                          | Term.App _ => acc)
                       Term.emptySubst
                       rhsG
                 in
                   [sub]
                 end)
      | (_, []) =>
          (case idOpt of
             NONE => []
           | SOME idSym =>
               if List.exists (fn (a, _) => isConstAtom (frozen, a)) lhsG then []
               else
                 let
                   val idTm = Term.App (idSym, [])
                   val sub =
                     List.foldl
                       (fn ((tm, _), acc) =>
                          case tm of
                            Term.Var v => Term.extendSubst (acc, v, idTm)
                          | Term.App _ => acc)
                       Term.emptySubst
                       lhsG
                 in
                   [sub]
                 end)
      | ([(Term.Var v, 1)], _) =>
          if not (VarSet.member (frozen, v)) then
            [Term.singletonSubst (v, buildAcFromGroups (acSym, idOpt, rhsG))]
          else if List.all (fn (a, _) => isConstAtom (frozen, a)) rhsG then
            []
          else
            (* Frozen constant vs variables: fall through to Diophantine solver *)
            let
              val allGroups = lhsG @ rhsG
            in
              solveOneAcEqGeneral
                (bdg, stepsRef, truncRef, nextIdxRef, acSym, acSort, idOpt, frozen, lhsG, rhsG, allGroups)
            end
      | (_, [(Term.Var v, 1)]) =>
          if not (VarSet.member (frozen, v)) then
            [Term.singletonSubst (v, buildAcFromGroups (acSym, idOpt, lhsG))]
          else if List.all (fn (a, _) => isConstAtom (frozen, a)) lhsG then
            []
          else
            let
              val allGroups = lhsG @ rhsG
            in
              solveOneAcEqGeneral
                (bdg, stepsRef, truncRef, nextIdxRef, acSym, acSort, idOpt, frozen, lhsG, rhsG, allGroups)
            end
      | _ =>
          let
            val allGroups = lhsG @ rhsG
          in
            if List.all (fn (a, _) => isConstAtom (frozen, a)) allGroups then []
            else
              solveOneAcEqGeneral
                (bdg, stepsRef, truncRef, nextIdxRef, acSym, acSort, idOpt, frozen, lhsG, rhsG, allGroups)
          end
    end

  and solveOneAcEqGeneral
        (bdg : budget,
         stepsRef : int ref,
         truncRef : bool ref,
         nextIdxRef : int ref,
         acSym : Signature.symbol_id,
         acSort : Signature.sort_id,
         idOpt : Signature.symbol_id option,
         frozen : VarSet.set,
         lhsG : (Term.t * int) list,
         rhsG : (Term.t * int) list,
         allGroups : (Term.t * int) list) : Term.subst list =
    let
      val lhsCoeffs = List.map #2 lhsG
      val rhsCoeffs = List.map #2 rhsG
      val lhsIsConst = List.map (fn (a, _) => isConstAtom (frozen, a)) lhsG
      val rhsIsConst = List.map (fn (a, _) => isConstAtom (frozen, a)) rhsG
      val atomsVec = Vector.fromList (List.map #1 allGroups)
      val isConstVec = Vector.fromList (lhsIsConst @ rhsIsConst)
      val q = Vector.length atomsVec

      val basis =
        solveDiophantine (bdg, stepsRef, truncRef, lhsCoeffs, rhsCoeffs, lhsIsConst, rhsIsConst)

      (* Separate constant columns and variable columns *)
      fun collectCols (i : int, cAcc : int list, vAcc : int list) : int list * int list =
        if i >= q then (List.rev cAcc, List.rev vAcc)
        else if Vector.sub (isConstVec, i) then collectCols (i + 1, i :: cAcc, vAcc)
        else collectCols (i + 1, cAcc, i :: vAcc)

      val (constCols, varCols) = collectCols (0, [], [])

      fun constColOfVec (v : int vector) : int option =
        let
          fun find [] = NONE
            | find (c :: rest) = if Vector.sub (v, c) > 0 then SOME c else find rest
        in
          find constCols
        end

      val freeVecs = List.filter (fn v => not (Option.isSome (constColOfVec v))) basis
      val constBuckets : (int * int vector list) list =
        List.map
          (fn c => (c, List.filter (fn v => Vector.sub (v, c) = 1) basis))
          constCols

      fun buildSubstFromSet (chosen : int vector list) : Term.subst =
        let
          val freshSet : VarSet.set ref = ref VarSet.empty
          val vecAtoms : (int vector * Term.t) list =
            List.map
              (fn v =>
                 case constColOfVec v of
                   SOME c => (v, Vector.sub (atomsVec, c))
                 | NONE =>
                     let
                       val idx = !nextIdxRef
                       val () = nextIdxRef := idx + 1
                       val z : Term.var = {name = "_z", index = idx, sort = acSort}
                     in
                       freshSet := VarSet.add (!freshSet, z);
                       (v, Term.Var z)
                     end)
              chosen

          val rawBindings : (Term.var * Term.t) list =
            List.mapPartial
              (fn col =>
                 case Vector.sub (atomsVec, col) of
                   Term.Var origV =>
                     let
                       val summands =
                         List.foldr
                           (fn ((v, atm), acc) => repeatAtom (atm, Vector.sub (v, col), acc))
                           []
                           vecAtoms
                       val rhs = rebuildAcTerm (acSym, idOpt, ListSort.sort Term.compare summands)
                     in
                       SOME (origV, rhs)
                     end
                 | Term.App _ => NONE)
              varCols
        in
          simplifyFreshSingletons (!freshSet, rawBindings)
        end

      val results : Term.subst list ref = ref []
      val resCount : int ref = ref 0

      fun emit (chosen : int vector list) : unit =
        if !truncRef then ()
        else if !resCount >= #maxUnifiers bdg then truncRef := true
        else
          (results := buildSubstFromSet chosen :: (!results);
           resCount := !resCount + 1)

      val anyEmptyConstBucket =
        List.exists (fn (_, vs) => List.null vs) constBuckets
    in
      if anyEmptyConstBucket then []
      else
        case idOpt of
          SOME _ =>
            (* AC1: pick one vector per constant column, and include ALL freeVecs *)
            let
              fun pickConsts ([], chosenRev) =
                    emit (List.revAppend (chosenRev, freeVecs))
                | pickConsts ((_, vs) :: rest, chosenRev) =
                    List.app
                      (fn v =>
                         if !truncRef then ()
                         else
                           let
                             val st = !stepsRef + 1
                           in
                             stepsRef := st;
                             if st > #maxSteps bdg then truncRef := true
                             else pickConsts (rest, v :: chosenRev)
                           end)
                      vs
              val () = pickConsts (constBuckets, [])
            in
              List.rev (!results)
            end
        | NONE =>
            (* AC: pick one vector per constant column, then cover every varCol >= 1 *)
            let
              val numVars = List.length varCols
              val varColsVec = Vector.fromList varCols
              val freeArr = Vector.fromList freeVecs
              val numFree = Vector.length freeArr

              fun coversVar (v : int vector, vi : int) : bool =
                Vector.sub (v, Vector.sub (varColsVec, vi)) > 0

              (* suffixCovers[idx][vi] = true iff some freeArr[k] (k >= idx) covers var vi *)
              val suffixCovers : bool vector vector =
                let
                  fun build (idx : int, nextRow : bool vector, acc : bool vector list) =
                    if idx < 0 then Vector.fromList acc
                    else
                      let
                        val v = Vector.sub (freeArr, idx)
                        val row =
                          Vector.tabulate
                            (numVars, fn vi => Vector.sub (nextRow, vi) orelse coversVar (v, vi))
                      in
                        build (idx - 1, row, row :: acc)
                      end
                  val emptyRow = Vector.tabulate (numVars, fn _ => false)
                in
                  build (numFree - 1, emptyRow, [emptyRow])
                end

              fun canStillCover (cov : bool vector, idx : int) : bool =
                let
                  val suf = Vector.sub (suffixCovers, idx)
                  fun go vi =
                    if vi >= numVars then true
                    else if Vector.sub (cov, vi) orelse Vector.sub (suf, vi) then go (vi + 1)
                    else false
                in
                  go 0
                end

              fun allCovered (cov : bool vector) : bool =
                let
                  fun go vi =
                    if vi >= numVars then true
                    else if Vector.sub (cov, vi) then go (vi + 1)
                    else false
                in
                  go 0
                end

              fun addCoverage (cov : bool vector, v : int vector) : bool vector =
                Vector.tabulate (numVars, fn vi => Vector.sub (cov, vi) orelse coversVar (v, vi))

              fun pickFree (idx : int, cov : bool vector, chosenRev : int vector list) : unit =
                if !truncRef then ()
                else
                  let
                    val st = !stepsRef + 1
                    val () = stepsRef := st
                  in
                    if st > #maxSteps bdg then truncRef := true
                    else if idx >= numFree then
                      if allCovered cov then emit (List.rev chosenRev) else ()
                    else if not (canStillCover (cov, idx)) then ()
                    else
                      let
                        val v = Vector.sub (freeArr, idx)
                        (* Branch 1: exclude v (only if remaining vectors can still cover) *)
                        val () =
                          if canStillCover (cov, idx + 1) then
                            pickFree (idx + 1, cov, chosenRev)
                          else ()
                        (* Branch 2: include v *)
                        val () =
                          if !truncRef then ()
                          else pickFree (idx + 1, addCoverage (cov, v), v :: chosenRev)
                      in
                        ()
                      end
                  end

              fun pickConsts ([], cov, chosenRev) =
                    pickFree (0, cov, chosenRev)
                | pickConsts ((_, vs) :: rest, cov, chosenRev) =
                    List.app
                      (fn v =>
                         if !truncRef then ()
                         else pickConsts (rest, addCoverage (cov, v), v :: chosenRev))
                      vs

              val initCov = Vector.tabulate (numVars, fn _ => false)
              val () = pickConsts (constBuckets, initCov, [])
            in
              List.rev (!results)
            end
    end

  fun solveAcSystem
        (bdg : budget,
         stepsRef : int ref,
         truncRef : bool ref,
         nextIdxRef : int ref,
         sig0 : Signature.t,
         acSym : Signature.symbol_id,
         idOpt : Signature.symbol_id option,
         frozen : VarSet.set,
         eqs : Term.equation list) : Term.subst list =
    let
      fun eqWeight (l : Term.t, r : Term.t) : int =
        List.length (flattenAcTerm (acSym, l, [])) + List.length (flattenAcTerm (acSym, r, []))

      fun pickSmallest (es : Term.equation list) : Term.equation * Term.equation list =
        case es of
          [] => raise Signature.LogicError "Unify: internal empty AC equation list"
        | [e] => (e, [])
        | e0 :: rest =>
            let
              fun go ([], best, _, revOthers) = (best, List.rev revOthers)
                | go (e :: more, best, bestW, revOthers) =
                    let
                      val w = eqWeight e
                    in
                      if w < bestW then go (more, e, w, best :: revOthers)
                      else go (more, best, bestW, e :: revOthers)
                    end
            in
              go (rest, e0, eqWeight e0, [])
            end

      val results : Term.subst list ref = ref []
      val resCount : int ref = ref 0

      fun go (remEqs : Term.equation list, accSub : Term.subst) : unit =
        if !truncRef then ()
        else
          case remEqs of
            [] =>
              if !resCount >= #maxUnifiers bdg then truncRef := true
              else (results := accSub :: (!results); resCount := !resCount + 1)
          | _ =>
              let
                val ((l, r), others) = pickSmallest remEqs
                val sols =
                  solveOneAcEq
                    (bdg, stepsRef, truncRef, nextIdxRef, sig0, acSym, idOpt, frozen, l, r)
              in
                List.app
                  (fn sub1 =>
                     if !truncRef then ()
                     else
                       let
                         val nextSub = Term.composeSubst (sub1, accSub)
                         val nextOthers =
                           List.map
                             (fn (a, b) => (Term.applySubst (sub1, a), Term.applySubst (sub1, b)))
                             others
                       in
                         go (nextOthers, nextSub)
                       end)
                  sols
              end

      val () = go (eqs, Term.emptySubst)
    in
      List.rev (!results)
    end

  (* ---- Section 7: Boolean Ring Unification (SVE & Loewenheim MGU) ---- *)

  fun monoHasAtom (atm : Term.t, m : anf_mono) : bool =
    List.exists (fn a => Term.equal (a, atm)) m

  fun monoRemoveAtom (atm : Term.t, m : anf_mono) : anf_mono =
    List.filter (fn a => not (Term.equal (a, atm))) m

  fun anfHasAtom (atm : Term.t, p : anf) : bool =
    List.exists (fn m => monoHasAtom (atm, m)) p

  (* Split p = atm * p1 (+) p0 where neither p0 nor p1 contains atm *)
  fun anfSplit (atm : Term.t, p : anf) : anf * anf =
    let
      fun go ([], rev1, rev0) =
            (anfCanonFromMonos rev1, List.rev rev0)
        | go (m :: rest, rev1, rev0) =
            if monoHasAtom (atm, m) then
              go (rest, monoRemoveAtom (atm, m) :: rev1, rev0)
            else
              go (rest, rev1, m :: rev0)
    in
      go (p, [], [])
    end

  fun applyAnfSubst (sub : anf VarMap.map, p : anf) : anf =
    let
      fun evalAtom (atm : Term.t) : anf =
        case atm of
          Term.Var v =>
            (case VarMap.find (sub, v) of
               SOME rhs => rhs
             | NONE => [[atm]])
        | Term.App _ => [[atm]]

      fun evalMono (m : anf_mono) : anf =
        List.foldl (fn (a, acc) => anfMul (acc, evalAtom a)) anfOne m
    in
      List.foldl (fn (m, acc) => anfAdd (acc, evalMono m)) anfZero p
    end

  (* Split polynomial p by every atom in `forbids`, requiring all coefficients = 0 *)
  fun anfForbidAtoms (forbids : Term.t list, p : anf) : anf =
    List.foldl
      (fn (atm, cur) =>
         if anfHasAtom (atm, cur) then
           let
             val (p1, p0) = anfSplit (atm, cur)
           in
             anfOr (p1, p0)
           end
         else
           cur)
      p
      forbids

  (* Successive Variable Elimination with optional per-variable forbidden constant lists *)
  fun solveAnfSveWithForbids
        (orderedVars : (Term.var * Term.t list) list,
         p : anf) : anf VarMap.map option =
    case orderedVars of
      [] => if List.null p then SOME VarMap.empty else NONE
    | (x, forbids) :: rest =>
        let
          val pClean = anfForbidAtoms (forbids, p)
          val xAtom = Term.Var x
        in
          if not (anfHasAtom (xAtom, pClean)) then
            solveAnfSveWithForbids (rest, pClean)
          else
            let
              val (p1, p0) = anfSplit (xAtom, pClean)
              val r = anfMul (p0, anfAdd (anfOne, p1))
            in
              case solveAnfSveWithForbids (rest, r) of
                NONE => NONE
              | SOME theta =>
                  let
                    val q0 = applyAnfSubst (theta, p0)
                    val q1 = applyAnfSubst (theta, p1)
                    val onePlusQ1 = anfAdd (anfOne, q1)
                    val rhs = anfAdd (q0, anfMul (onePlusQ1, [[xAtom]]))
                  in
                    if compareMono (case rhs of [m] => m | _ => [], [xAtom]) = EQUAL
                       andalso List.length rhs = 1 then
                      SOME theta
                    else
                      SOME (VarMap.insert (theta, x, rhs))
                  end
            end
        end

  fun anfSubToTermSubst (br : br_spec, anfSub : anf VarMap.map) : Term.subst =
    VarMap.foldri
      (fn (v, rhsAnf, acc) =>
         let
           val rhsTm = anfToTerm (br, rhsAnf)
         in
           if Term.equal (rhsTm, Term.Var v) then acc
           else Term.extendSubst (acc, v, rhsTm)
         end)
      Term.emptySubst
      anfSub

  fun takePerms (cap : int, xs : 'a list) : 'a list list =
    let
      fun insertAll (x : 'a, ys : 'a list, remCap : int) : 'a list list =
        if remCap <= 0 then []
        else
          case ys of
            [] => [[x]]
          | y :: rest =>
              let
                val head = x :: ys
              in
                if remCap = 1 then [head]
                else
                  head :: List.map (fn p => y :: p) (insertAll (x, rest, remCap - 1))
              end

      fun go [] = [[]]
        | go (x :: rest) =
            let
              val subPerms = go rest
              fun collect ([], _, revAcc) = List.rev revAcc
                | collect (p :: ps, rem, revAcc) =
                    if rem <= 0 then List.rev revAcc
                    else
                      let
                        val nexts = insertAll (x, p, rem)
                        val taken = List.length nexts
                      in
                        collect (ps, rem - taken, List.revAppend (nexts, revAcc))
                      end
            in
              collect (subPerms, cap, [])
            end
    in
      go xs
    end

  fun solveBrSystemWithOrders
        (br : br_spec,
         frozen : VarSet.set,
         forbidsByVar : Term.t list VarMap.map,
         eqs : Term.equation list,
         maxOrders : int) : Term.subst list =
    let
      (* Combine all equations s_i = t_i into single polynomial OR_i (s_i (+) t_i) = 0 *)
      val combined =
        List.foldl
          (fn ((s, t), acc) =>
             let
               val diff = anfAdd (termToAnf (br, s), termToAnf (br, t))
             in
               anfOr (acc, diff)
             end)
          anfZero
          eqs

      val solveVars =
        List.filter
          (fn v => not (VarSet.member (frozen, v)))
          (varsOfEqs eqs)

      val annotated =
        List.map
          (fn v =>
             let
               val rawFs =
                 case VarMap.find (forbidsByVar, v) of
                   SOME lst => lst
                 | NONE => []
               val activeFs = List.filter (fn atm => anfHasAtom (atm, combined)) rawFs
             in
               (v, activeFs)
             end)
          solveVars

      val (unconstrained, constrainedRaw) =
        List.partition (fn (_, fs) => List.null fs) annotated

      val constrainedSorted =
        ListSort.sort
          (fn ((v1, f1), (v2, f2)) =>
             case Int.compare (List.length f1, List.length f2) of
               EQUAL => Term.compareVar (v1, v2)
             | ord => ord)
          constrainedRaw

      (* Unconstrained vars have no forbidden constants and can always be eliminated first.
         For constrained vars, enumerate linear orderings up to `maxOrders` so every acyclic
         Baader-Schulz linear constant restriction is explored. *)
      val orderings =
        if maxOrders <= 1 orelse List.length constrainedSorted <= 1 then
          [unconstrained @ constrainedSorted]
        else
          List.map
            (fn perm => unconstrained @ perm)
            (takePerms (maxOrders, constrainedSorted))
    in
      List.mapPartial
        (fn ord =>
           case solveAnfSveWithForbids (ord, combined) of
             NONE => NONE
           | SOME anfSub => SOME (anfSubToTermSubst (br, anfSub)))
        orderings
    end

  fun solveBrSystem
        (br : br_spec,
         frozen : VarSet.set,
         forbidsByVar : Term.t list VarMap.map,
         eqs : Term.equation list) : Term.subst option =
    case solveBrSystemWithOrders (br, frozen, forbidsByVar, eqs, 1) of
      [] => NONE
    | s :: _ => SOME s

  (* ---- Section 8: Canonical Deduplication & E-Subsumption ---- *)

  fun alphaCanonicalKey (tinfo : theory_info, origVars : Term.var list, sub : Term.subst)
        : Term.t list =
    let
      val origSet = VarSet.fromList origVars
      val renameMap : Term.var VarMap.map ref = ref VarMap.empty
      val nextIdx : int ref = ref 0

      fun canonTerm (tm : Term.t) : Term.t =
        case tm of
          Term.Var v =>
            if VarSet.member (origSet, v) then tm
            else
              (case VarMap.find (!renameMap, v) of
                 SOME w => Term.Var w
               | NONE =>
                   let
                     val i = !nextIdx
                     val () = nextIdx := i + 1
                     val w : Term.var = {name = "_u", index = i, sort = #sort v}
                   in
                     renameMap := VarMap.insert (!renameMap, v, w);
                     Term.Var w
                   end)
        | Term.App (f, args) => Term.App (f, List.map canonTerm args)

      fun imgOf (v : Term.var) : Term.t =
        let
          val raw =
            case Term.lookupSubst (sub, v) of
              SOME t => canonE (tinfo, t)
            | NONE => Term.Var v
        in
          canonTerm raw
        end
    in
      List.map imgOf origVars
    end

  fun dedupSubsts (tinfo : theory_info, origVars : Term.var list, subs : Term.subst list)
        : Term.subst list =
    let
      fun go ([], _, revAcc) = List.rev revAcc
        | go (s :: rest, seen, revAcc) =
            let
              val key = alphaCanonicalKey (tinfo, origVars, s)
            in
              if TermListSet.member (seen, key) then go (rest, seen, revAcc)
              else go (rest, TermListSet.add (seen, key), s :: revAcc)
            end
    in
      go (subs, TermListSet.empty, [])
    end

  (* ---- Section 9: Baader-Schulz (1996) Combination & E-Unification Driver ---- *)

  fun isNonCollapsing (tag : th_tag) : bool =
    case tag of
      TagFree => true
    | TagC _ => true
    | TagAc _ => true
    | TagAc1 _ => false
    | TagBr _ => false

  fun sortOfTag (sig0 : Signature.t, tinfo : theory_info, tag : th_tag) : Signature.sort_id option =
    case tag of
      TagFree => NONE
    | TagC sym => SOME (#resultSort (Signature.symbolInfo (sig0, sym)))
    | TagAc sym => SOME (#resultSort (Signature.symbolInfo (sig0, sym)))
    | TagAc1 (sym, _) => SOME (#resultSort (Signature.symbolInfo (sig0, sym)))
    | TagBr idx => SOME (#sort (Vector.sub (#brSpecs tinfo, idx)))

  fun isPureSingleTheory
        (sig0 : Signature.t, tinfo : theory_info, eqs : Term.equation list)
        : th_tag option =
    let
      (* Free nullary constants are allowed directly inside a single theory fast path *)
      fun collectTerm (tm : Term.t, acc : th_tag option) : th_tag option option =
        case tm of
          Term.Var _ => SOME acc
        | Term.App (f, args) =>
            let
              val tag = tagOfSym (tinfo, f)
              val isNullaryFree = (tag = TagFree andalso Signature.arity (sig0, f) = 0)
              val acc' =
                if isNullaryFree then SOME acc
                else
                  case acc of
                    NONE => SOME (SOME tag)
                  | SOME prev =>
                      if compareThTag (prev, tag) = EQUAL then SOME (SOME prev)
                      else NONE
            in
              case acc' of
                NONE => NONE
              | SOME a1 => collectList (args, a1)
            end

      and collectList ([], acc) = SOME acc
        | collectList (t :: rest, acc) =
            (case collectTerm (t, acc) of
               NONE => NONE
             | SOME acc' => collectList (rest, acc'))

      fun go ([], acc) =
            (case acc of
               NONE => SOME TagFree
             | SOME tag => SOME tag)
        | go ((s, t) :: rest, acc) =
            (case collectTerm (s, acc) of
               NONE => NONE
             | SOME acc1 =>
                 (case collectTerm (t, acc1) of
                    NONE => NONE
                  | SOME acc2 => go (rest, acc2)))
    in
      case go (eqs, NONE) of
        NONE => NONE
      | SOME TagFree => SOME TagFree
      | SOME tag =>
          (case sortOfTag (sig0, tinfo, tag) of
             NONE => SOME tag
           | SOME expectedSort =>
               if List.all (fn (s, _) => Term.sortOf (sig0, s) = expectedSort) eqs then
                 SOME tag
               else
                 NONE)
    end

  fun onlyCandFree (tinfo : theory_info, eqs : Term.equation list) : bool =
    let
      fun okTerm (Term.Var _) = true
        | okTerm (Term.App (f, args)) =
            (case tagOfSym (tinfo, f) of
               TagFree => List.all okTerm args
             | TagC _ => List.all okTerm args
             | _ => false)
    in
      List.all (fn (s, t) => okTerm s andalso okTerm t) eqs
    end

  (* Deterministic free-head decomposition & var-var elimination before Baader-Schulz *)
  fun preSimplify
        (tinfo : theory_info,
         frozen : VarSet.set,
         eqs : Term.equation list)
        : (Term.equation list * Term.subst) option =
    let
      fun zipPush ([], [], acc) = SOME acc
        | zipPush (a :: aRest, b :: bRest, acc) = zipPush (aRest, bRest, (a, b) :: acc)
        | zipPush _ = NONE

      fun applyToEqs (sub : Term.subst, es : Term.equation list) : Term.equation list =
        List.map (fn (a, b) => (Term.applySubst (sub, a), Term.applySubst (sub, b))) es

      fun loop ([], revOut, subAcc) = SOME (List.rev revOut, subAcc)
        | loop ((s, t) :: rest, revOut, subAcc) =
            if Term.equal (s, t) then loop (rest, revOut, subAcc)
            else
              case (s, t) of
                (Term.Var v, Term.Var w) =>
                  let
                    val vf = VarSet.member (frozen, v)
                    val wf = VarSet.member (frozen, w)
                  in
                    if #sort v <> #sort w then NONE
                    else if vf andalso wf then NONE
                    else if not vf then
                      let
                        val step = Term.singletonSubst (v, t)
                      in
                        loop (applyToEqs (step, rest),
                              applyToEqs (step, revOut),
                              Term.composeSubst (step, subAcc))
                      end
                    else
                      let
                        val step = Term.singletonSubst (w, s)
                      in
                        loop (applyToEqs (step, rest),
                              applyToEqs (step, revOut),
                              Term.composeSubst (step, subAcc))
                      end
                  end
              | (Term.App (f, ss), Term.App (g, ts)) =>
                  if tagOfSym (tinfo, f) = TagFree andalso tagOfSym (tinfo, g) = TagFree then
                    if f <> g then NONE
                    else
                      (case zipPush (ss, ts, rest) of
                         NONE => NONE
                       | SOME work' => loop (work', revOut, subAcc))
                  else
                    loop (rest, (s, t) :: revOut, subAcc)
              | _ => loop (rest, (s, t) :: revOut, subAcc)
    in
      loop (eqs, [], Term.emptySubst)
    end

  (* Dependency-graph cycle detection and topological merge of disjoint-theory solutions *)
  fun mergeAcyclicSolutions
        (maxNodes : int,
         sols : Term.subst list) : Term.subst option =
    let
      (* Collect combined binding map; check no variable is bound twice inconsistently *)
      fun collect ([], env) = SOME env
        | collect (sub :: rest, env) =
            let
              fun addBindings ([], e) = SOME e
                | addBindings ((v, rhs) :: bs, e) =
                    (case VarMap.find (e, v) of
                       NONE => addBindings (bs, VarMap.insert (e, v, rhs))
                     | SOME prev =>
                         if Term.equal (prev, rhs) then addBindings (bs, e)
                         else NONE)
            in
              case addBindings (Term.substToList sub, env) of
                NONE => NONE
              | SOME env' => collect (rest, env')
            end
    in
      case collect (sols, VarMap.empty) of
        NONE => NONE
      | SOME env =>
          let
            (* Detect cycles in env (excluding self-loops from reproductive BR MGU x |-> ... x ...
               A true cross-theory cycle involves >= 1 OTHER variable, or a non-reproductive self loop
               in a non-BR theory. Only non-self edges are added to the dependency graph, while
               non-BR theories already ran occurs checks!) *)
            val allDom = VarMap.keys env
            fun depsOf (v : Term.var) : Term.var list =
              case VarMap.find (env, v) of
                NONE => []
              | SOME rhs => List.filter (fn u => not (eqVar (u, v))) (Term.vars rhs)
          in
            case DigraphOrder.topoSort Term.compareVar (allDom, depsOf) of
              DigraphOrder.TopoCycle _ => NONE
            | DigraphOrder.TopoOrder dependentsFirst =>
                let
                  (* Compose in topological order (dependencies first, dependents after) *)
                  val order = List.rev dependentsFirst
                  fun composeAll ([], subAcc) = SOME subAcc
                    | composeAll (v :: rest, subAcc) =
                        (case VarMap.find (env, v) of
                           NONE => composeAll (rest, subAcc)
                         | SOME rhs =>
                             let
                               val rhs' = Term.applySubst (subAcc, rhs)
                               val () =
                                 if not (LogicUtil.termWithinLimit (maxNodes, rhs')) then
                                   raise Signature.LogicError
                                     "Unify.unifyModulo: combined unifier exceeds maxTermNodes"
                                 else ()
                               val nextSub =
                                 if Term.equal (rhs', Term.Var v) then subAcc
                                 else Term.extendSubst (subAcc, v, rhs')
                             in
                               composeAll (rest, nextSub)
                             end)
                in
                  composeAll (order, Term.emptySubst)
                end
          end
    end

  (* Compute transitive dependency map from other theories for BR linear constant restriction *)
  fun computeOtherDeps (sols : Term.subst list) : Term.t list VarMap.map =
    let
      val direct : Term.var list VarMap.map =
        List.foldl
          (fn (sub, acc) =>
             List.foldl
               (fn ((v, rhs), a) => VarMap.insert (a, v, Term.vars rhs))
               acc
               (Term.substToList sub))
          VarMap.empty
          sols

      (* For each bound variable c in other theories, find all variables v it transitively depends on *)
      fun reachableFrom (root : Term.var) : Term.var list =
        let
          val seen : VarSet.set ref = ref VarSet.empty
          fun go (u : Term.var) : unit =
            case VarMap.find (direct, u) of
              NONE => ()
            | SOME deps =>
                List.app
                  (fn w =>
                     if VarSet.member (!seen, w) then ()
                     else (seen := VarSet.add (!seen, w); go w))
                  deps
          val () = go root
        in
          VarSet.toList (!seen)
        end

      (* Invert: if c depends on v, then c is forbidden in v's BR solution *)
      fun addForbid (v : Term.var, c : Term.var, acc : Term.t list VarMap.map)
            : Term.t list VarMap.map =
        let
          val prev =
            case VarMap.find (acc, v) of
              SOME lst => lst
            | NONE => []
          val cTm = Term.Var c
        in
          if List.exists (fn x => Term.equal (x, cTm)) prev then acc
          else VarMap.insert (acc, v, cTm :: prev)
        end
    in
      List.foldl
        (fn (c, acc) =>
           List.foldl (fn (v, a) => addForbid (v, c, a)) acc (reachableFrom c))
        VarMap.empty
        (VarMap.keys direct)
    end

  fun baaderSchulzSolve
        (bdg : budget,
         maxNodes : int,
         stepsRef : int ref,
         truncRef : bool ref,
         nextIdxRef : int ref,
         sig0 : Signature.t,
         tinfo : theory_info,
         frozen : VarSet.set,
         eqs : Term.equation list) : Term.subst list =
    let
      (* Phase 1: Variable Abstraction (Purification) *)
      val buckets : Term.equation list ThTagMap.map ref = ref ThTagMap.empty
      val alienMemo : Term.var TermMap.map ref = ref TermMap.empty

      fun addBucketEq (tag : th_tag, eq : Term.equation) : unit =
        let
          val prev =
            case ThTagMap.find (!buckets, tag) of
              SOME es => es
            | NONE => []
        in
          buckets := ThTagMap.insert (!buckets, tag, eq :: prev)
        end

      fun freshAbsVar (sort : Signature.sort_id) : Term.var =
        let
          val idx = !nextIdxRef
          val () = nextIdxRef := idx + 1
        in
          {name = "_a", index = idx, sort = sort}
        end

      fun purifyUnder (parentTag : th_tag, tm : Term.t) : Term.t =
        case tm of
          Term.Var _ => tm
        | Term.App (f, args) =>
            let
              val fTag = tagOfSym (tinfo, f)
            in
              if compareThTag (fTag, parentTag) = EQUAL then
                Term.App (f, List.map (fn a => purifyUnder (parentTag, a)) args)
              else
                case TermMap.find (!alienMemo, tm) of
                  SOME w => Term.Var w
                | NONE =>
                    let
                      val wSort = #resultSort (Signature.symbolInfo (sig0, f))
                      val w = freshAbsVar wSort
                      val () = alienMemo := TermMap.insert (!alienMemo, tm, w)
                      val pureChild =
                        Term.App (f, List.map (fn a => purifyUnder (fTag, a)) args)
                      val () = addBucketEq (fTag, (Term.Var w, pureChild))
                    in
                      Term.Var w
                    end
            end

      fun purifyEq (s : Term.t, t : Term.t) : unit =
        case (s, t) of
          (Term.Var _, Term.Var _) => addBucketEq (TagFree, (s, t))
        | (Term.Var _, Term.App (g, _)) =>
            let
              val gTag = tagOfSym (tinfo, g)
            in
              addBucketEq (gTag, (s, purifyUnder (gTag, t)))
            end
        | (Term.App (f, _), Term.Var _) =>
            let
              val fTag = tagOfSym (tinfo, f)
            in
              addBucketEq (fTag, (purifyUnder (fTag, s), t))
            end
        | (Term.App (f, _), Term.App (g, _)) =>
            let
              val fTag = tagOfSym (tinfo, f)
              val gTag = tagOfSym (tinfo, g)
            in
              if compareThTag (fTag, gTag) = EQUAL then
                addBucketEq (fTag, (purifyUnder (fTag, s), purifyUnder (gTag, t)))
              else
                let
                  val wSort = #resultSort (Signature.symbolInfo (sig0, f))
                  val w = freshAbsVar wSort
                in
                  addBucketEq (fTag, (Term.Var w, purifyUnder (fTag, s)));
                  addBucketEq (gTag, (Term.Var w, purifyUnder (gTag, t)))
                end
            end

      val () = List.app purifyEq eqs
      val bucketList : (th_tag * Term.equation list) list =
        List.map (fn (tag, es) => (tag, List.rev es)) (ThTagMap.toList (!buckets))

      (* Find all variables occurring in >= 2 buckets *)
      val varBuckets : th_tag list VarMap.map =
        List.foldl
          (fn ((tag, es), acc) =>
             List.foldl
               (fn (v, a) =>
                  let
                    val prev =
                      case VarMap.find (a, v) of
                        SOME ts => ts
                      | NONE => []
                  in
                    VarMap.insert (a, v, tag :: prev)
                  end)
               acc
               (varsOfEqs es))
          VarMap.empty
          bucketList

      val sharedVars : Term.var list =
        List.mapPartial
          (fn (v, ts) => if List.length ts >= 2 then SOME v else NONE)
          (VarMap.toList varBuckets)

      (* Precompute free-head signature for each variable to prune impossible merges *)
      val freeHeadMap : Signature.symbol_id VarMap.map =
        case ThTagMap.find (!buckets, TagFree) of
          NONE => VarMap.empty
        | SOME freeEqs =>
            List.foldl
              (fn ((l, r), acc) =>
                 case (l, r) of
                   (Term.Var v, Term.App (f, _)) => VarMap.insert (acc, v, f)
                 | (Term.App (f, _), Term.Var v) => VarMap.insert (acc, v, f)
                 | _ => acc)
              VarMap.empty
              freeEqs

      fun canMergeVars (u : Term.var, v : Term.var) : bool =
        if #sort u <> #sort v then false
        else if VarSet.member (frozen, u) andalso VarSet.member (frozen, v) then
          false
        else
          case (VarMap.find (freeHeadMap, u), VarMap.find (freeHeadMap, v)) of
            (SOME f, SOME g) => f = g
          | _ => true

      val results : Term.subst list ref = ref []
      val resCount : int ref = ref 0

      (* Solve one pure theory bucket *)
      fun solveBucket
            (tag : th_tag,
             es : Term.equation list,
             localFrozen : VarSet.set,
             brForbids : Term.t list VarMap.map) : Term.subst list =
        case tag of
          TagFree =>
            (case unifyListWithFrozen ("Unify.unifyModulo", maxNodes, sig0, localFrozen, es) of
               NONE => []
             | SOME s => [s])
        | TagC cSym =>
            solveCSystem
              (bdg, maxNodes, stepsRef, truncRef, sig0, fn f => f = cSym, localFrozen, es)
        | TagAc acSym =>
            solveAcSystem
              (bdg, stepsRef, truncRef, nextIdxRef, sig0, acSym, NONE, localFrozen, es)
        | TagAc1 (acSym, idSym) =>
            solveAcSystem
              (bdg, stepsRef, truncRef, nextIdxRef, sig0, acSym, SOME idSym, localFrozen, es)
        | TagBr idx =>
            let
              val br = Vector.sub (#brSpecs tinfo, idx)
              val maxOrders = if VarMap.isEmpty brForbids then 1 else 24
            in
              solveBrSystemWithOrders (br, localFrozen, brForbids, es, maxOrders)
            end

      fun solveWithLabels
            (repSub : Term.subst,
             partBuckets : (th_tag * Term.equation list) list,
             ownerMap : th_tag VarMap.map) : unit =
        if !truncRef then ()
        else
          let
            fun frozenForTag (tag : th_tag, es : Term.equation list) : VarSet.set =
              List.foldl
                (fn (v, acc) =>
                   if VarSet.member (frozen, v) then
                     VarSet.add (acc, v)
                   else
                     case VarMap.find (ownerMap, v) of
                       NONE => acc
                     | SOME ownerTag =>
                         if compareThTag (ownerTag, tag) = EQUAL then acc
                         else VarSet.add (acc, v))
                frozen
                (varsOfEqs es)

            (* Solve non-BR buckets first (starting with TagFree for fastest pruning), then BR *)
            val freeFirst =
              ListSort.sort
                (fn ((t1, _), (t2, _)) =>
                   case (t1, t2) of
                     (TagFree, TagFree) => EQUAL
                   | (TagFree, _) => LESS
                   | (_, TagFree) => GREATER
                   | (TagBr _, TagBr _) => compareThTag (t1, t2)
                   | (TagBr _, _) => GREATER
                   | (_, TagBr _) => LESS
                   | _ => compareThTag (t1, t2))
                partBuckets

            val (nonBrBuckets, brBuckets) =
              List.partition (fn (TagBr _, _) => false | _ => true) freeFirst

            fun combineNonBr ([], accSols) =
                  (case brBuckets of
                     [] =>
                       (case mergeAcyclicSolutions (maxNodes, accSols) of
                          NONE => ()
                        | SOME merged =>
                            if !resCount >= #maxUnifiers bdg then truncRef := true
                            else
                              (results := Term.composeSubst (merged, repSub) :: (!results);
                               resCount := !resCount + 1))
                   | _ =>
                       (* First try unconstrained BR solving; on cycle, retry across linear constant
                          restriction orderings so asymmetric and symmetric BR+free systems succeed *)
                       let
                         fun tryBrSingle (revBrSols : Term.subst list,
                                          rem : (th_tag * Term.equation list) list)
                               : Term.subst list option =
                           case rem of
                             [] => SOME (List.rev revBrSols)
                           | (tag, es) :: more =>
                               (case solveBucket (tag, es, frozenForTag (tag, es), VarMap.empty) of
                                  [] => NONE
                                | s :: _ => tryBrSingle (s :: revBrSols, more))

                         fun emitBrRestricted (forbids : Term.t list VarMap.map,
                                               revBrSols : Term.subst list,
                                               rem : (th_tag * Term.equation list) list) : unit =
                           if !truncRef then ()
                           else
                             case rem of
                               [] =>
                                 (case mergeAcyclicSolutions (maxNodes, accSols @ List.rev revBrSols) of
                                    NONE => ()
                                  | SOME merged2 =>
                                      if !resCount >= #maxUnifiers bdg then truncRef := true
                                      else
                                        (results := Term.composeSubst (merged2, repSub) :: (!results);
                                         resCount := !resCount + 1))
                             | (tag, es) :: more =>
                                 let
                                   val sols = solveBucket (tag, es, frozenForTag (tag, es), forbids)
                                 in
                                   List.app
                                     (fn s =>
                                        if !truncRef then ()
                                        else
                                          let
                                            val st = !stepsRef + 1
                                          in
                                            stepsRef := st;
                                            if st > #maxSteps bdg then truncRef := true
                                            else emitBrRestricted (forbids, s :: revBrSols, more)
                                          end)
                                     sols
                                 end
                       in
                         case tryBrSingle ([], brBuckets) of
                           NONE => ()
                         | SOME brSols =>
                             (case mergeAcyclicSolutions (maxNodes, accSols @ brSols) of
                                SOME merged =>
                                  if !resCount >= #maxUnifiers bdg then truncRef := true
                                  else
                                    (results := Term.composeSubst (merged, repSub) :: (!results);
                                     resCount := !resCount + 1)
                              | NONE =>
                                  let
                                    val forbids = computeOtherDeps accSols
                                  in
                                    emitBrRestricted (forbids, [], brBuckets)
                                  end)
                       end)
              | combineNonBr ((tag, es) :: rest, accSols) =
                  let
                    val sols = solveBucket (tag, es, frozenForTag (tag, es), VarMap.empty)
                  in
                    List.app
                      (fn s =>
                         if !truncRef then ()
                         else combineNonBr (rest, s :: accSols))
                      sols
                  end
          in
            combineNonBr (nonBrBuckets, [])
          end

      (* Given a partition (repSub), compute forced non-collapsing owners and enumerate remaining labels *)
      fun processPartition (repSub : Term.subst) : unit =
        if !truncRef then ()
        else
          let
            val st = !stepsRef + 1
            val () = stepsRef := st
          in
            if st > #maxSteps bdg then truncRef := true
            else
              let
                val partBuckets =
                  List.map
                    (fn (tag, es) =>
                       (tag,
                        List.map
                          (fn (a, b) => (Term.applySubst (repSub, a), Term.applySubst (repSub, b)))
                          es))
                    bucketList

                (* Quick check: if TagFree has no unifier even unconstrained, prune immediately *)
                val freeOk =
                  case List.find (fn (TagFree, _) => true | _ => false) partBuckets of
                    NONE => true
                  | SOME (_, freeEs) =>
                      Option.isSome
                        (unifyListWithFrozen ("Unify.unifyModulo", maxNodes, sig0, frozen, freeEs))
              in
                if not freeOk then ()
                else
                  let
                    (* Determine which buckets each variable appears in after applying repSub *)
                    val pVarBuckets : th_tag list VarMap.map =
                      List.foldl
                        (fn ((tag, es), acc) =>
                           List.foldl
                             (fn (v, a) =>
                                let
                                  val prev =
                                    case VarMap.find (a, v) of
                                      SOME ts => ts
                                    | NONE => []
                                in
                                  VarMap.insert (a, v, tag :: prev)
                                end)
                             acc
                             (varsOfEqs es))
                        VarMap.empty
                        partBuckets

                    (* Forced ownership: if v = App(...) in a non-collapsing theory, v MUST be owned by it *)
                    fun findForced ([], forcedMap) = SOME forcedMap
                      | findForced ((tag, es) :: rest, forcedMap) =
                          if not (isNonCollapsing tag) then findForced (rest, forcedMap)
                          else
                            let
                              fun checkEqs ([], fm) = SOME fm
                                | checkEqs ((l, r) :: more, fm) =
                                    let
                                      fun claim (v : Term.var, fm0) =
                                        if VarSet.member (frozen, v) then NONE
                                        else
                                          case VarMap.find (fm0, v) of
                                            NONE => SOME (VarMap.insert (fm0, v, tag))
                                          | SOME prev =>
                                              if compareThTag (prev, tag) = EQUAL then SOME fm0
                                              else NONE
                                    in
                                      case (l, r) of
                                        (Term.Var v, Term.App _) =>
                                          (case claim (v, fm) of
                                             NONE => NONE
                                           | SOME fm1 => checkEqs (more, fm1))
                                      | (Term.App _, Term.Var v) =>
                                          (case claim (v, fm) of
                                             NONE => NONE
                                           | SOME fm1 => checkEqs (more, fm1))
                                      | _ => checkEqs (more, fm)
                                    end
                            in
                              case checkEqs (es, forcedMap) of
                                NONE => NONE
                              | SOME fm1 => findForced (rest, fm1)
                            end
                  in
                    case findForced (partBuckets, VarMap.empty) of
                      NONE => ()
                    | SOME forcedMap =>
                        let
                          val unforcedShared : (Term.var * th_tag list) list =
                            List.mapPartial
                              (fn (v, ts) =>
                                 if List.length ts < 2 then NONE
                                 else if VarSet.member (frozen, v) then NONE
                                 else if VarMap.member (forcedMap, v) then NONE
                                 else SOME (v, ts))
                              (VarMap.toList pVarBuckets)

                          fun enumLabels ([], ownerMap) =
                                solveWithLabels (repSub, partBuckets, ownerMap)
                            | enumLabels ((v, tags) :: rest, ownerMap) =
                                List.app
                                  (fn tag =>
                                     if !truncRef then ()
                                     else
                                       enumLabels
                                         (rest, VarMap.insert (ownerMap, v, tag)))
                                  tags
                        in
                          enumLabels (unforcedShared, forcedMap)
                        end
                  end
              end
          end

      (* Phase 3: Sort-compatible partition enumeration over sharedVars *)
      fun enumPartitions (rem : Term.var list, classes : Term.var list list) : unit =
        if !truncRef then ()
        else
          case rem of
            [] =>
              let
                (* Choose frozen variable (if any) as representative of each class *)
                val repSub =
                  List.foldl
                    (fn (cls, subAcc) =>
                       case cls of
                         [] => subAcc
                       | _ =>
                           let
                             val rep =
                               case List.find (fn v => VarSet.member (frozen, v)) cls of
                                 SOME fv => fv
                               | NONE => List.hd cls
                           in
                             List.foldl
                               (fn (v, a) =>
                                  if eqVar (v, rep) then a
                                  else Term.extendSubst (a, v, Term.Var rep))
                               subAcc
                               cls
                           end)
                    Term.emptySubst
                    classes
              in
                processPartition repSub
              end
          | v :: rest =>
              let
                (* Option A: put v in its own new class (try distinct first!) *)
                val () = enumPartitions (rest, [v] :: classes)

                (* Option B: merge v into an existing compatible class *)
                fun tryMerge ([], _) = ()
                  | tryMerge (cls :: more, revPre) =
                      if !truncRef then ()
                      else
                        let
                          val compat = List.all (fn u => canMergeVars (u, v)) cls
                        in
                          if compat then
                            enumPartitions
                              (rest, List.revAppend (revPre, (v :: cls) :: more))
                          else ();
                          tryMerge (more, cls :: revPre)
                        end
              in
                tryMerge (classes, [])
              end

      val () = enumPartitions (sharedVars, [])
    in
      List.rev (!results)
    end

  (* Core E-unification entry point supporting frozen rigid variables (for E-matching & subsumption) *)
  fun unifyModuloCore
        (bdg : budget,
         runSubsumption : bool,
         sig0 : Signature.t,
         theory : eq_theory,
         frozen : VarSet.set,
         eqs : Term.equation list) : e_result =
    let
      val maxNodes = validateBudget bdg
      val tinfo = analyzeTheory (sig0, theory)

      fun checkAll ([], ok) = ok
        | checkAll ((s, t) :: rest, ok) =
            let
              val ss = Term.sortOf (sig0, s)
              val ts = Term.sortOf (sig0, t)
            in
              checkAll (rest, ok andalso (ss = ts))
            end

      val sortsOk = checkAll (eqs, true)
    in
      if not sortsOk then NotUnifiable
      else
        let
          val origVars = varsOfEqs eqs
          val nextIdxRef : int ref = ref (maxVarIndexOfEqs eqs + 1)
          val stepsRef : int ref = ref 0
          val truncRef : bool ref = ref false
        in
          case preSimplify (tinfo, frozen, eqs) of
            NONE => NotUnifiable
          | SOME ([], preSub) =>
              Unifiers {unifiers = [Term.restrictSubst (preSub, origVars)], truncated = false}
          | SOME (simpEqs, preSub) =>
              let
                val rawSols : Term.subst list =
                  case isPureSingleTheory (sig0, tinfo, simpEqs) of
                    SOME TagFree =>
                      (case unifyListWithFrozen
                              ("Unify.unifyModulo", maxNodes, sig0, frozen, simpEqs) of
                         NONE => []
                       | SOME s => [s])
                  | SOME (TagC cSym) =>
                      solveCSystem
                        (bdg, maxNodes, stepsRef, truncRef, sig0, fn f => f = cSym, frozen, simpEqs)
                  | SOME (TagAc acSym) =>
                      solveAcSystem
                        (bdg, stepsRef, truncRef, nextIdxRef, sig0, acSym, NONE, frozen, simpEqs)
                  | SOME (TagAc1 (acSym, idSym)) =>
                      solveAcSystem
                        (bdg, stepsRef, truncRef, nextIdxRef, sig0, acSym, SOME idSym, frozen, simpEqs)
                  | SOME (TagBr idx) =>
                      let
                        val br = Vector.sub (#brSpecs tinfo, idx)
                      in
                        case solveBrSystem (br, frozen, VarMap.empty, simpEqs) of
                          NONE => []
                        | SOME s => [s]
                      end
                  | NONE =>
                      if onlyCandFree (tinfo, simpEqs) then
                        solveCSystem
                          (bdg, maxNodes, stepsRef, truncRef, sig0,
                           fn f => (case tagOfSym (tinfo, f) of TagC _ => true | _ => false),
                           frozen, simpEqs)
                      else
                        baaderSchulzSolve
                          (bdg, maxNodes, stepsRef, truncRef, nextIdxRef, sig0, tinfo, frozen, simpEqs)

                (* Compose with preSub, canonicalize RHSs, restrict to origVars, verify soundness *)
                val composed =
                  List.mapPartial
                    (fn sol =>
                       let
                         val full = Term.composeSubst (sol, preSub)
                         val restricted = Term.restrictSubst (full, origVars)
                         val cleaned =
                           List.foldl
                             (fn ((v, rhs), acc) =>
                                let
                                  val cRhs = canonE (tinfo, rhs)
                                in
                                  if Term.equal (cRhs, Term.Var v) then acc
                                  else Term.extendSubst (acc, v, cRhs)
                                end)
                             Term.emptySubst
                             (Term.substToList restricted)
                       in
                         if verifyEUnifierWithInfo (sig0, tinfo, eqs, cleaned) then SOME cleaned
                         else NONE
                       end)
                    rawSols

                val deduped = dedupSubsts (tinfo, origVars, composed)

                (* Optional E-instance subsumption pruning for minimal CSUs on moderate sets *)
                val finalSols =
                  if not runSubsumption orelse !truncRef
                     orelse List.length deduped <= 1 orelse List.length deduped > 48 then
                    deduped
                  else
                    pruneSubsumed (sig0, theory, origVars, deduped)
              in
                case finalSols of
                  [] =>
                    if !truncRef then Unifiers {unifiers = [], truncated = true}
                    else NotUnifiable
                | _ => Unifiers {unifiers = finalSols, truncated = !truncRef}
              end
        end
    end

  and isEInstanceOf
        (sig0 : Signature.t,
         theory : eq_theory,
         origVars : Term.var list,
         general : Term.subst,
         specific : Term.subst) : bool =
    let
      fun img (sub : Term.subst, v : Term.var) : Term.t =
        case Term.lookupSubst (sub, v) of
          SOME t => t
        | NONE => Term.Var v

      val genTerms = List.map (fn v => img (general, v)) origVars
      val specTerms = List.map (fn v => img (specific, v)) origVars

      (* Rename all variables in specTerms to fresh frozen rigid variables *)
      val maxIdx =
        List.foldl
          (fn (t, m) => List.foldl (fn (v, a) => Int.max (#index v, a)) m (Term.vars t))
          0
          (genTerms @ specTerms)
      val specVars =
        VarSet.toList
          (List.foldl
             (fn (t, acc) =>
                List.foldl (fn (v, a) => VarSet.add (a, v)) acc (Term.vars t))
             VarSet.empty
             specTerms)
      val (freezeSub, frozenSet, _) =
        List.foldl
          (fn (v, (subAcc, fAcc, idx)) =>
             let
               val fv : Term.var = {name = "_r", index = idx, sort = #sort v}
             in
               (Term.extendSubst (subAcc, v, Term.Var fv),
                VarSet.add (fAcc, fv),
                idx + 1)
             end)
          (Term.emptySubst, VarSet.empty, maxIdx + 1)
          specVars

      val specFrozen = List.map (fn t => Term.applySubst (freezeSub, t)) specTerms
      val pairEqs = ListPair.zip (genTerms, specFrozen)
      val tinyBdg : budget = {
        maxUnifiers = 1,
        maxSteps = 2000,
        maxDiophantineBasis = 256,
        maxTermNodes = Term.maxTermNodes
      }
    in
      (case unifyModuloCore (tinyBdg, false, sig0, theory, frozenSet, pairEqs) of
         Unifiers {unifiers = _ :: _, ...} => true
       | _ => false)
      handle Signature.LogicError _ => false
    end

  and pruneSubsumed
        (sig0 : Signature.t,
         theory : eq_theory,
         origVars : Term.var list,
         subs : Term.subst list) : Term.subst list =
    let
      val arr = Vector.fromList subs
      val n = Vector.length arr

      fun isSubsumedByOther (i : int) : bool =
        let
          val si = Vector.sub (arr, i)
          fun check j =
            if j >= n then false
            else if j = i then check (j + 1)
            else
              let
                val sj = Vector.sub (arr, j)
              in
                if isEInstanceOf (sig0, theory, origVars, sj, si) then
                  if j < i then true
                  else if not (isEInstanceOf (sig0, theory, origVars, si, sj)) then true
                  else check (j + 1)
                else
                  check (j + 1)
              end
        in
          check 0
        end

      fun collect (i : int, revAcc : Term.subst list) : Term.subst list =
        if i >= n then List.rev revAcc
        else if isSubsumedByOther i then collect (i + 1, revAcc)
        else collect (i + 1, Vector.sub (arr, i) :: revAcc)
    in
      collect (0, [])
    end

  (* ---- Public E-Unification & E-Matching Functions ---- *)

  fun unifyModulo (bdg : budget) (sig0 : Signature.t, theory : eq_theory, eqs : Term.equation list)
        : e_result =
    unifyModuloCore (bdg, true, sig0, theory, VarSet.empty, eqs)

  fun unifyC (bdg : budget) (sig0 : Signature.t, s : Term.t, t : Term.t) : e_result =
    unifyModuloCore (bdg, true, sig0, TheoryC, VarSet.empty, [(s, t)])

  fun unifyAc (bdg : budget) (sig0 : Signature.t, s : Term.t, t : Term.t) : e_result =
    unifyModuloCore (bdg, true, sig0, TheoryAc, VarSet.empty, [(s, t)])

  fun unifyAc1 (bdg : budget) (sig0 : Signature.t, s : Term.t, t : Term.t) : e_result =
    unifyModuloCore (bdg, true, sig0, TheoryAc1, VarSet.empty, [(s, t)])

  fun unifyBooleanRing
        (spec : {
           xorSym : Signature.symbol_id,
           andSym : Signature.symbol_id,
           zeroSym : Signature.symbol_id,
           oneSym : Signature.symbol_id
         })
        (sig0 : Signature.t, s : Term.t, t : Term.t) : Term.subst option =
    let
      val br = validateBrSpec (sig0, spec)
      val sSort = Term.sortOf (sig0, s)
      val tSort = Term.sortOf (sig0, t)
    in
      if sSort <> tSort then NONE
      else
        let
          fun isPureBrTerm (tm : Term.t) : bool =
            case tm of
              Term.Var v => #sort v = #sort br
            | Term.App (f, args) =>
                if f = #xorSym br orelse f = #andSym br orelse f = #zeroSym br orelse f = #oneSym br then
                  List.all isPureBrTerm args
                else
                  (* Nullary free constants of sort b are allowed directly in unitary SVE *)
                  List.null args andalso #resultSort (Signature.symbolInfo (sig0, f)) = #sort br
        in
          if isPureBrTerm s andalso isPureBrTerm t then
            solveBrSystem (br, VarSet.empty, VarMap.empty, [(s, t)])
          else
            case unifyModuloCore (defaultBudget, false, sig0, TheoryBooleanRing spec, VarSet.empty, [(s, t)]) of
              Unifiers {unifiers = u :: _, ...} => SOME u
            | _ => NONE
        end
    end

  fun matchModulo
        (bdg : budget)
        (sig0 : Signature.t, theory : eq_theory, pattern : Term.t, target : Term.t) : e_result =
    let
      val _ = validateBudget bdg
      val tinfo = analyzeTheory (sig0, theory)
      val pSort = Term.sortOf (sig0, pattern)
      val tSort = Term.sortOf (sig0, target)
    in
      if pSort <> tSort then NotUnifiable
      else
        let
          val patVars = Term.vars pattern
          val tgtVars = Term.vars target
          val maxIdx =
            List.foldl (fn (v, m) => Int.max (#index v, m)) 0 (patVars @ tgtVars)

          val (freezeSub, unfreezeSub, frozenSet, _) =
            List.foldl
              (fn (v, (fSub, uSub, fSet, idx)) =>
                 let
                   val fv : Term.var = {name = "_t", index = idx, sort = #sort v}
                 in
                   (Term.extendSubst (fSub, v, Term.Var fv),
                    Term.extendSubst (uSub, fv, Term.Var v),
                    VarSet.add (fSet, fv),
                    idx + 1)
                 end)
              (Term.emptySubst, Term.emptySubst, VarSet.empty, maxIdx + 1)
              tgtVars

          val targetFrozen = Term.applySubst (freezeSub, target)
          val canonTarget = canonE (tinfo, target)
        in
          case unifyModuloCore (bdg, false, sig0, theory, frozenSet, [(pattern, targetFrozen)]) of
            NotUnifiable => NotUnifiable
          | Unifiers {unifiers, truncated} =>
              let
                val restored =
                  List.mapPartial
                    (fn u =>
                       let
                         val r0 = Term.restrictSubst (u, patVars)
                         val r1 =
                           List.foldl
                             (fn ((v, rhs), acc) =>
                                let
                                  val rhs' = canonE (tinfo, Term.applySubst (unfreezeSub, rhs))
                                in
                                  if Term.equal (rhs', Term.Var v) then acc
                                  else Term.extendSubst (acc, v, rhs')
                                end)
                             Term.emptySubst
                             (Term.substToList r0)
                         val applied = canonE (tinfo, Term.applySubst (r1, pattern))
                       in
                         if Term.equal (applied, canonTarget) then SOME r1
                         else NONE
                       end)
                    unifiers
                val deduped = dedupSubsts (tinfo, patVars, restored)
              in
                case deduped of
                  [] =>
                    if truncated then Unifiers {unifiers = [], truncated = true}
                    else NotUnifiable
                | _ => Unifiers {unifiers = deduped, truncated = truncated}
              end
        end
    end

  (* ---- Section 10: Miller L_lambda Higher-Order Pattern Unification (Nipkow 1993) ---- *)

  fun shiftHo (delta : int, cutoff : int, tm : HoTerm.t) : HoTerm.t =
    if delta = 0 then tm
    else
      case tm of
        HoTerm.Bound j => if j >= cutoff then HoTerm.Bound (j + delta) else tm
      | HoTerm.Free _ => tm
      | HoTerm.Meta _ => tm
      | HoTerm.Const _ => tm
      | HoTerm.Lam (n, ty, b) => HoTerm.Lam (n, ty, shiftHo (delta, cutoff + 1, b))
      | HoTerm.App (f, a) => HoTerm.App (shiftHo (delta, cutoff, f), shiftHo (delta, cutoff, a))

  fun hasBoundHo (target : int, tm : HoTerm.t) : bool =
    case tm of
      HoTerm.Bound j => j = target
    | HoTerm.Free _ => false
    | HoTerm.Meta _ => false
    | HoTerm.Const _ => false
    | HoTerm.Lam (_, _, b) => hasBoundHo (target + 1, b)
    | HoTerm.App (f, a) => hasBoundHo (target, f) orelse hasBoundHo (target, a)

  fun betaEtaNormOpen (tm : HoTerm.t) : HoTerm.t =
    let
      fun etaPass (node : HoTerm.t) : HoTerm.t * bool =
        case node of
          HoTerm.Lam (n, ty, b) =>
            let
              val (b', ch) = etaPass b
            in
              case b' of
                HoTerm.App (f, HoTerm.Bound 0) =>
                  if not (hasBoundHo (0, f)) then (shiftHo (~1, 0, f), true)
                  else (HoTerm.Lam (n, ty, b'), ch)
              | _ => (HoTerm.Lam (n, ty, b'), ch)
            end
        | HoTerm.App (f, a) =>
            let
              val (f', c1) = etaPass f
              val (a', c2) = etaPass a
            in
              (HoTerm.App (f', a'), c1 orelse c2)
            end
        | _ => (node, false)

      fun loop (cur : HoTerm.t) : HoTerm.t =
        let
          val b = HoTerm.betaNormalize {maxSteps = HoTerm.maxBetaSteps} cur
          val (e, changed) = etaPass b
        in
          if changed then loop e else e
        end
    in
      loop tm
    end

  fun nthList (xs : 'a list, idx : int) : 'a option =
    if idx < 0 then NONE
    else
      let
        fun go ([], _) = NONE
          | go (x :: _, 0) = SOME x
          | go (_ :: rest, k) = go (rest, k - 1)
      in
        go (xs, idx)
      end

  fun typeOfOpen (hs : HoTerm.ho_sig, env : HoTerm.ty list, tm : HoTerm.t) : HoTerm.ty =
    case tm of
      HoTerm.Bound k =>
        (case nthList (env, k) of
           SOME ty => ty
         | NONE => raise Signature.LogicError "Unify.unifyHoPattern: dangling Bound index")
    | HoTerm.Free v => #ty v
    | HoTerm.Meta mv => #ty mv
    | HoTerm.Const id => #ty (HoTerm.constInfo (hs, id))
    | HoTerm.Lam (_, ty, b) => HoTerm.Arrow (ty, typeOfOpen (hs, ty :: env, b))
    | HoTerm.App (f, _) =>
        (case typeOfOpen (hs, env, f) of
           HoTerm.Arrow (_, cod) => cod
         | HoTerm.Base _ => raise Signature.LogicError "Unify.unifyHoPattern: invalid application")

  fun splitNArrows (n : int, ty : HoTerm.ty) : HoTerm.ty list * HoTerm.ty =
    let
      fun go (0, cur, revArgs) = (List.rev revArgs, cur)
        | go (k, HoTerm.Arrow (a, b), revArgs) = go (k - 1, b, a :: revArgs)
        | go _ = raise Signature.LogicError "Unify.unifyHoPattern: insufficient arrow arity"
    in
      go (n, ty, [])
    end

  fun wrapLams (tys : HoTerm.ty list, body : HoTerm.t) : HoTerm.t =
    let
      fun go ([], _, b) = b
        | go (ty :: rest, i, b) =
            HoTerm.Lam ("_a" ^ Int.toString i, ty, go (rest, i + 1, b))
    in
      go (tys, 0, body)
    end

  (* Wrap an open term under `env` (innermost first!) to produce a locally closed term *)
  fun closeUnderEnv (env : HoTerm.ty list, tm : HoTerm.t) : HoTerm.t =
    List.foldl (fn (ty, acc) => HoTerm.Lam ("_x", ty, acc)) tm env

  fun asDistinctBounds (args : HoTerm.t list) : int list option =
    let
      fun go ([], seen, revIdx) = SOME (List.rev revIdx)
        | go (HoTerm.Bound k :: rest, seen, revIdx) =
            if IntSet.member (seen, k) then NONE
            else go (rest, IntSet.add (seen, k), k :: revIdx)
        | go (_ :: _, _, _) = NONE
    in
      go (args, IntSet.empty, [])
    end

  fun indexOfInt (x : int, xs : int list) : int option =
    let
      fun go ([], _) = NONE
        | go (y :: rest, i) = if y = x then SOME i else go (rest, i + 1)
    in
      go (xs, 0)
    end

  fun metaOccursHo (target : HoTerm.meta_var, tm : HoTerm.t) : bool =
    case tm of
      HoTerm.Meta mv => HoTerm.compareMeta (mv, target) = EQUAL
    | HoTerm.Bound _ => false
    | HoTerm.Free _ => false
    | HoTerm.Const _ => false
    | HoTerm.Lam (_, _, b) => metaOccursHo (target, b)
    | HoTerm.App (f, a) => metaOccursHo (target, f) orelse metaOccursHo (target, a)

  datatype proj_res =
      ProjOk of HoTerm.t
    | ProjFail
    | ProjDefer

  fun unifyHoPattern (hs : HoTerm.ho_sig, eqs : (HoTerm.t * HoTerm.t) list) : ho_result =
    let
      (* Validate all input equations and check simple type compatibility *)
      fun checkAll ([], ok) = ok
        | checkAll ((s, t) :: rest, ok) =
            let
              val ts = HoTerm.typeOf (hs, s)
              val tt = HoTerm.typeOf (hs, t)
            in
              checkAll (rest, ok andalso (ts = tt))
            end

      val typesOk = checkAll (eqs, true)
    in
      if not typesOk then HoNotUnifiable
      else
        let
          val origMetasSet : HoMetaSet.set =
            List.foldl
              (fn ((s, t), acc) =>
                 let
                   val a1 =
                     List.foldl
                       (fn (mv, a) => HoMetaSet.add (a, mv))
                       acc
                       (HoTerm.metaVars s)
                 in
                   List.foldl
                     (fn (mv, a) => HoMetaSet.add (a, mv))
                     a1
                     (HoTerm.metaVars t)
                 end)
              HoMetaSet.empty
              eqs

          val maxMetaIdx =
            List.foldl (fn (mv, m) => Int.max (#index mv, m)) 0 (HoMetaSet.toList origMetasSet)

          val nextIdx : int ref = ref (maxMetaIdx + 1)
          val substRef : HoTerm.meta_subst ref = ref HoTerm.emptyMetaSubst
          val substChanged : bool ref = ref false
          val deferred : (HoTerm.ty list * HoTerm.t * HoTerm.t) list ref = ref []
          val steps : int ref = ref 0
          val maxSteps = HoTerm.maxBetaSteps

          fun tick () : unit =
            let
              val s = !steps + 1
            in
              if s > maxSteps then
                raise Signature.LogicError "Unify.unifyHoPattern: maximum unification steps exceeded"
              else
                steps := s
            end

          fun freshMeta (ty : HoTerm.ty) : HoTerm.meta_var =
            let
              val idx = !nextIdx
              val () = nextIdx := idx + 1
            in
              {name = "_H", index = idx, ty = ty}
            end

          fun bindMeta (mv : HoTerm.meta_var, rhsRaw : HoTerm.t) : unit =
            let
              val rhs = betaEtaNormOpen (HoTerm.applyMetaSubst (!substRef, rhsRaw))
              val single = HoTerm.extendMetaSubst (HoTerm.emptyMetaSubst, mv, rhs)
            in
              substRef := HoTerm.composeMetaSubst (single, !substRef);
              substChanged := true
            end

          (* Project & prune RHS `tm` into the scope of `?mv (Bound b_0 ... Bound b_{k-1})` *)
          fun projRhs (mv : HoTerm.meta_var, bIndices : int list, k : int, rhs0 : HoTerm.t)
                : proj_res =
            let
              fun go (lamD : int, node0 : HoTerm.t) : proj_res =
                let
                  val node = betaEtaNormOpen (HoTerm.applyMetaSubst (!substRef, node0))
                in
                  case node of
                    HoTerm.Bound j =>
                      if j < lamD then ProjOk (HoTerm.Bound j)
                      else
                        (case indexOfInt (j - lamD, bIndices) of
                           SOME pos => ProjOk (HoTerm.Bound (lamD + (k - 1 - pos)))
                         | NONE => ProjFail)
                  | HoTerm.Free _ => ProjOk node
                  | HoTerm.Const _ => ProjOk node
                  | HoTerm.Lam (n, ty, b) =>
                      (case go (lamD + 1, b) of
                         ProjOk b' => ProjOk (HoTerm.Lam (n, ty, b'))
                       | other => other)
                  | HoTerm.Meta _ => goApp (lamD, node)
                  | HoTerm.App _ => goApp (lamD, node)
                end

              and goApp (lamD : int, node : HoTerm.t) : proj_res =
                let
                  val (head, args) = HoTerm.stripApp node
                in
                  case head of
                    HoTerm.Meta g =>
                      if HoTerm.compareMeta (g, mv) = EQUAL then
                        (* Occurs check failure: mv strictly inside rigid-headed RHS *)
                        ProjFail
                      else
                        (case asDistinctBounds args of
                           SOME gIndices =>
                             let
                               val m = List.length gIndices
                               fun isAllowed (gj : int) : bool =
                                 gj < lamD orelse Option.isSome (indexOfInt (gj - lamD, bIndices))
                               fun collectKept ([], _, revAcc) = List.rev revAcc
                                 | collectKept (gj :: more, p, revAcc) =
                                     if isAllowed gj then collectKept (more, p + 1, (p, gj) :: revAcc)
                                     else collectKept (more, p + 1, revAcc)
                               val kept = collectKept (gIndices, 0, [])
                               fun remapBound (gj : int) : HoTerm.t =
                                 if gj < lamD then HoTerm.Bound gj
                                 else
                                   case indexOfInt (gj - lamD, bIndices) of
                                     SOME pos => HoTerm.Bound (lamD + (k - 1 - pos))
                                   | NONE => raise Signature.LogicError "Unify: internal prune error"
                             in
                               if List.length kept = m then
                                 ProjOk
                                   (HoTerm.mkApp
                                      (HoTerm.Meta g, List.map (fn (_, gj) => remapBound gj) kept))
                               else
                                 (* Prune disallowed bound variables from ?g *)
                                 let
                                   val (gArgTys, gRemTy) = splitNArrows (m, #ty g)
                                   val hArgTys =
                                     List.map
                                       (fn (p, _) =>
                                          case nthList (gArgTys, p) of
                                            SOME ty => ty
                                          | NONE =>
                                              raise Signature.LogicError "Unify: internal prune arity")
                                       kept
                                   val hMeta = freshMeta (HoTerm.mkArrow (hArgTys, gRemTy))
                                   val gBody =
                                     HoTerm.mkApp
                                       (HoTerm.Meta hMeta,
                                        List.map (fn (p, _) => HoTerm.Bound (m - 1 - p)) kept)
                                   val gRhs = wrapLams (gArgTys, gBody)
                                   val () = bindMeta (g, gRhs)
                                 in
                                   ProjOk
                                     (HoTerm.mkApp
                                        (HoTerm.Meta hMeta,
                                         List.map (fn (_, gj) => remapBound gj) kept))
                                 end
                             end
                         | NONE =>
                             (* Nested metavariable outside L_lambda *)
                             if List.exists (fn a => metaOccursHo (mv, a)) args then ProjDefer
                             else
                               let
                                 fun mapArgs ([], revAcc) = ProjOk (HoTerm.mkApp (head, List.rev revAcc))
                                   | mapArgs (a :: more, revAcc) =
                                       (case go (lamD, a) of
                                          ProjOk a' => mapArgs (more, a' :: revAcc)
                                        | ProjFail => ProjDefer
                                        | ProjDefer => ProjDefer)
                               in
                                 mapArgs (args, [])
                               end)
                  | _ =>
                      (case goHead (lamD, head) of
                         ProjOk head' =>
                           let
                             fun mapArgs ([], revAcc) = ProjOk (HoTerm.mkApp (head', List.rev revAcc))
                               | mapArgs (a :: more, revAcc) =
                                   (case go (lamD, a) of
                                      ProjOk a' => mapArgs (more, a' :: revAcc)
                                    | other => other)
                           in
                             mapArgs (args, [])
                           end
                       | other => other)
                end

              and goHead (lamD : int, h : HoTerm.t) : proj_res =
                case h of
                  HoTerm.Bound j =>
                    if j < lamD then ProjOk (HoTerm.Bound j)
                    else
                      (case indexOfInt (j - lamD, bIndices) of
                         SOME pos => ProjOk (HoTerm.Bound (lamD + (k - 1 - pos)))
                       | NONE => ProjFail)
                | HoTerm.Free _ => ProjOk h
                | HoTerm.Const _ => ProjOk h
                | _ => go (lamD, h)
            in
              go (0, rhs0)
            end

          fun solveFlexRigid
                (env : HoTerm.ty list,
                 mv : HoTerm.meta_var,
                 fArgs : HoTerm.t list,
                 sFull : HoTerm.t,
                 tFull : HoTerm.t) : bool =
            case asDistinctBounds fArgs of
              NONE =>
                (deferred := (env, sFull, tFull) :: (!deferred); true)
            | SOME bIndices =>
                let
                  val k = List.length bIndices
                  val savedSub = !substRef
                  val savedChanged = !substChanged
                  val savedNextIdx = !nextIdx
                in
                  case projRhs (mv, bIndices, k, tFull) of
                    ProjFail =>
                      (substRef := savedSub;
                       substChanged := savedChanged;
                       nextIdx := savedNextIdx;
                       false)
                  | ProjDefer =>
                      (substRef := savedSub;
                       substChanged := savedChanged;
                       nextIdx := savedNextIdx;
                       deferred := (env, sFull, tFull) :: (!deferred);
                       true)
                  | ProjOk body =>
                      let
                        val (fArgTys, _) = splitNArrows (k, #ty mv)
                        val rhs = wrapLams (fArgTys, body)
                      in
                        bindMeta (mv, rhs);
                        true
                      end
                end

          fun solveFlexFlex
                (env : HoTerm.ty list,
                 mv1 : HoTerm.meta_var,
                 args1 : HoTerm.t list,
                 mv2 : HoTerm.meta_var,
                 args2 : HoTerm.t list,
                 sFull : HoTerm.t,
                 tFull : HoTerm.t) : bool =
            case (asDistinctBounds args1, asDistinctBounds args2) of
              (SOME b1, SOME b2) =>
                if HoTerm.compareMeta (mv1, mv2) = EQUAL then
                  let
                    val k = List.length b1
                    fun matchPos ([], [], _, revAcc) = List.rev revAcc
                      | matchPos (x :: xs, y :: ys, j, revAcc) =
                          if x = y then matchPos (xs, ys, j + 1, j :: revAcc)
                          else matchPos (xs, ys, j + 1, revAcc)
                      | matchPos _ = raise Signature.LogicError "Unify: internal flex-flex arity"
                    val kept = matchPos (b1, b2, 0, [])
                  in
                    if List.length kept = k then true
                    else
                      let
                        val (argTys, remTy) = splitNArrows (k, #ty mv1)
                        val hArgTys =
                          List.map
                            (fn j =>
                               case nthList (argTys, j) of
                                 SOME ty => ty
                               | NONE => raise Signature.LogicError "Unify: internal flex-flex type")
                            kept
                        val hMeta = freshMeta (HoTerm.mkArrow (hArgTys, remTy))
                        val body =
                          HoTerm.mkApp
                            (HoTerm.Meta hMeta,
                             List.map (fn j => HoTerm.Bound (k - 1 - j)) kept)
                        val rhs = wrapLams (argTys, body)
                      in
                        bindMeta (mv1, rhs);
                        true
                      end
                  end
                else
                  let
                    val k = List.length b1
                    val m = List.length b2
                    fun findPairs ([], _, revAcc) = List.rev revAcc
                      | findPairs (a :: more, i, revAcc) =
                          (case indexOfInt (a, b2) of
                             SOME j => findPairs (more, i + 1, (i, j) :: revAcc)
                           | NONE => findPairs (more, i + 1, revAcc))
                    val pairs = findPairs (b1, 0, [])
                    val (argTys1, remTy1) = splitNArrows (k, #ty mv1)
                    val (argTys2, _) = splitNArrows (m, #ty mv2)
                    val hArgTys =
                      List.map
                        (fn (i, _) =>
                           case nthList (argTys1, i) of
                             SOME ty => ty
                           | NONE => raise Signature.LogicError "Unify: internal flex-flex type")
                        pairs
                    val hMeta = freshMeta (HoTerm.mkArrow (hArgTys, remTy1))
                    val body1 =
                      HoTerm.mkApp
                        (HoTerm.Meta hMeta,
                         List.map (fn (i, _) => HoTerm.Bound (k - 1 - i)) pairs)
                    val body2 =
                      HoTerm.mkApp
                        (HoTerm.Meta hMeta,
                         List.map (fn (_, j) => HoTerm.Bound (m - 1 - j)) pairs)
                  in
                    bindMeta (mv1, wrapLams (argTys1, body1));
                    bindMeta (mv2, wrapLams (argTys2, body2));
                    true
                  end
            | _ =>
                (deferred := (env, sFull, tFull) :: (!deferred); true)

          fun unifyPair (env : HoTerm.ty list, s0 : HoTerm.t, t0 : HoTerm.t) : bool =
            let
              val () = tick ()
              val s = betaEtaNormOpen (HoTerm.applyMetaSubst (!substRef, s0))
              val t = betaEtaNormOpen (HoTerm.applyMetaSubst (!substRef, t0))
            in
              if HoTerm.alphaEqual (s, t) then true
              else
                case (s, t) of
                  (HoTerm.Lam (_, ty1, b1), HoTerm.Lam (_, ty2, b2)) =>
                    ty1 = ty2 andalso unifyPair (ty1 :: env, b1, b2)
                | (HoTerm.Lam (_, ty1, b1), u) =>
                    (case typeOfOpen (hs, env, u) of
                       HoTerm.Arrow (ty2, _) =>
                         ty1 = ty2
                         andalso unifyPair (ty1 :: env, b1, HoTerm.App (shiftHo (1, 0, u), HoTerm.Bound 0))
                     | HoTerm.Base _ => false)
                | (u, HoTerm.Lam (_, ty2, b2)) =>
                    (case typeOfOpen (hs, env, u) of
                       HoTerm.Arrow (ty1, _) =>
                         ty1 = ty2
                         andalso unifyPair (ty2 :: env, HoTerm.App (shiftHo (1, 0, u), HoTerm.Bound 0), b2)
                     | HoTerm.Base _ => false)
                | _ =>
                    let
                      val (h1, args1) = HoTerm.stripApp s
                      val (h2, args2) = HoTerm.stripApp t
                    in
                      case (h1, h2) of
                        (HoTerm.Meta mv1, HoTerm.Meta mv2) =>
                          solveFlexFlex (env, mv1, args1, mv2, args2, s, t)
                      | (HoTerm.Meta mv1, _) =>
                          solveFlexRigid (env, mv1, args1, s, t)
                      | (_, HoTerm.Meta mv2) =>
                          solveFlexRigid (env, mv2, args2, t, s)
                      | _ =>
                          if HoTerm.alphaEqual (h1, h2)
                             andalso List.length args1 = List.length args2 then
                            unifyArgLists (env, args1, args2)
                          else
                            false
                    end
            end

          and unifyArgLists (_ : HoTerm.ty list, [], []) = true
            | unifyArgLists (env, a :: aRest, b :: bRest) =
                unifyPair (env, a, b) andalso unifyArgLists (env, aRest, bRest)
            | unifyArgLists _ = false

          fun runPass (work : (HoTerm.ty list * HoTerm.t * HoTerm.t) list) : bool =
            case work of
              [] => true
            | (env, s, t) :: rest =>
                if unifyPair (env, s, t) then runPass rest else false

          fun fixpoint (work : (HoTerm.ty list * HoTerm.t * HoTerm.t) list) : bool =
            let
              val () = substChanged := false
              val () = deferred := []
            in
              if not (runPass work) then false
              else
                case List.rev (!deferred) of
                  [] => true
                | rem =>
                    if !substChanged then fixpoint rem
                    else true
            end

          val initWork = List.map (fn (s, t) => ([], s, t)) eqs
        in
          if not (fixpoint initWork) then HoNotUnifiable
          else
            let
              val fullSub = !substRef
              val finalSub =
                List.foldl
                  (fn ((mv, rhs), acc) =>
                     if not (HoMetaSet.member (origMetasSet, mv)) then acc
                     else
                       let
                         val normRhs =
                           HoTerm.betaEtaNormalize {maxSteps = HoTerm.maxBetaSteps} (hs, rhs)
                       in
                         if HoTerm.alphaEqual (normRhs, HoTerm.Meta mv) then acc
                         else HoTerm.extendMetaSubst (acc, mv, normRhs)
                       end)
                  HoTerm.emptyMetaSubst
                  (HoTerm.metaSubstToList fullSub)

              val residuals =
                List.mapPartial
                  (fn (env, s, t) =>
                     let
                       val sClosed =
                         HoTerm.betaEtaNormalize
                           {maxSteps = HoTerm.maxBetaSteps}
                           (hs, HoTerm.applyMetaSubst (fullSub, closeUnderEnv (env, s)))
                       val tClosed =
                         HoTerm.betaEtaNormalize
                           {maxSteps = HoTerm.maxBetaSteps}
                           (hs, HoTerm.applyMetaSubst (fullSub, closeUnderEnv (env, t)))
                     in
                       if HoTerm.alphaEqual (sClosed, tClosed) then NONE
                       else SOME (sClosed, tClosed)
                     end)
                  (List.rev (!deferred))
            in
              HoUnifiable {subst = finalSub, residualFlexFlex = residuals}
            end
        end
    end
end
