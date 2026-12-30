(* First-order logic with and without equality: Prenex/Skolem clausification,
   TPTP CNF/FOF subset codec, pure binary resolution, and Given-Clause Ordered
   Resolution & Superposition with independently checkable refutation DAGs
   (docs/plans/lib/logic.md, M10). *)

(* Implements: FOL *)
structure Fol :> FOL =
struct
  datatype atom =
      Pred of Signature.symbol_id * Term.t list
    | Eq of Term.t * Term.t

  type literal = {positive : bool, atom : atom}

  datatype formula =
      FTrue
    | FFalse
    | FAtom of atom
    | FNot of formula
    | FAnd of formula * formula
    | FOr of formula * formula
    | FImpl of formula * formula
    | FIff of formula * formula
    | FForall of Term.var * formula
    | FExists of Term.var * formula

  type clause = {id : int, literals : literal list}

  type clause_set = {sign : Signature.t, clauses : clause list}

  datatype justification =
      JInput of string
    | JResolution of int * int * int * int * Term.subst
    | JFactor of int * int * int * Term.subst
    | JSuperposition of {
        fromId : int,
        fromLit : int,
        fromLtr : bool,
        intoId : int,
        intoLit : int,
        pos : Term.pos,
        subst : Term.subst
      }
    | JEqResolution of int * int * Term.subst
    | JEqFactor of int * int * int * Term.subst
    | JDemodulate of int * int * Term.pos * Term.subst

  type proof_step = {clause : clause, why : justification}

  type refutation_proof = {
    sign : Signature.t,
    steps : proof_step vector
  }

  datatype prover_mode =
      PureBinaryResolution
    | OrderedResolution
    | Superposition

  type prover_budget = {
    maxGivenClauses : int,
    maxClauses : int,
    maxClauseLiterals : int,
    maxTermNodes : int
  }

  datatype prove_result =
      Refuted of refutation_proof
    | Saturated of clause_set
    | BudgetExhausted of {
        processedCount : int,
        reason : string
      }

  type ho_fol_encoding = {
    hoSig : HoTerm.ho_sig,
    propSort : Signature.sort_id,
    topSym : HoTerm.ho_sym_id,
    botSym : HoTerm.ho_sym_id,
    notSym : HoTerm.ho_sym_id,
    andSym : HoTerm.ho_sym_id,
    orSym : HoTerm.ho_sym_id,
    implSym : HoTerm.ho_sym_id,
    iffSym : HoTerm.ho_sym_id,
    forallSyms : (Signature.sort_id * HoTerm.ho_sym_id) list,
    existsSyms : (Signature.sort_id * HoTerm.ho_sym_id) list,
    eqSyms : (Signature.sort_id * HoTerm.ho_sym_id) list
  }

  val defaultBudget : prover_budget = {
    maxGivenClauses = 2000,
    maxClauses = 20000,
    maxClauseLiterals = 64,
    maxTermNodes = 200000
  }

  structure SymMap = LogicUtil.SymMap
  structure SymSet = LogicUtil.SymSet
  structure VarMap = LogicUtil.VarMap
  structure VarSet = LogicUtil.VarSet
  structure TermPairMap = LogicUtil.TermPairMap

  structure IntPairMap = OrdMapFn(struct
    type ord_key = int * int
    fun compare ((a1, b1), (a2, b2)) =
      case Int.compare (a1, a2) of
        EQUAL => Int.compare (b1, b2)
      | ord => ord
  end)

  (* ---- Small Generic Helpers ---- *)

  val eqVar = LogicUtil.eqVar
  val compareTermList = LogicUtil.compareTermList

  fun equalTermList ([], []) = true
    | equalTermList (x :: xs, y :: ys) =
        Term.equal (x, y) andalso equalTermList (xs, ys)
    | equalTermList _ = false

  fun equalAtomExact (Pred (p1, a1), Pred (p2, a2)) =
        p1 = p2 andalso equalTermList (a1, a2)
    | equalAtomExact (Eq (s1, t1), Eq (s2, t2)) =
        Term.equal (s1, s2) andalso Term.equal (t1, t2)
    | equalAtomExact _ = false

  fun equalAtomSym (Pred (p1, a1), Pred (p2, a2)) =
        p1 = p2 andalso equalTermList (a1, a2)
    | equalAtomSym (Eq (s1, t1), Eq (s2, t2)) =
        (Term.equal (s1, s2) andalso Term.equal (t1, t2))
        orelse (Term.equal (s1, t2) andalso Term.equal (t1, s2))
    | equalAtomSym _ = false

  fun equalLitSym (l1 : literal, l2 : literal) : bool =
    #positive l1 = #positive l2 andalso equalAtomSym (#atom l1, #atom l2)

  fun compareAtom (Pred (p1, a1), Pred (p2, a2)) =
        (case Signature.compareSymbol (p1, p2) of
           EQUAL => compareTermList (a1, a2)
         | ord => ord)
    | compareAtom (Pred _, Eq _) = LESS
    | compareAtom (Eq _, Pred _) = GREATER
    | compareAtom (Eq (s1, t1), Eq (s2, t2)) =
        (case Term.compare (s1, s2) of
           EQUAL => Term.compare (t1, t2)
         | ord => ord)

  fun nthOpt ([], _) = NONE
    | nthOpt (x :: xs, i) =
        if i < 0 then NONE
        else if i = 0 then SOME x
        else nthOpt (xs, i - 1)

  fun removeAt (xs : 'a list, idx : int) : 'a list =
    let
      fun go ([], _, revAcc) = List.rev revAcc
        | go (y :: ys, i, revAcc) =
            if i = idx then List.revAppend (revAcc, ys)
            else go (ys, i + 1, y :: revAcc)
    in
      go (xs, 0, [])
    end

  fun replaceListAt (xs : 'a list, idx : int, v : 'a) : 'a list option =
    let
      fun go ([], _, _) = NONE
        | go (y :: ys, i, revAcc) =
            if i = idx then SOME (List.revAppend (revAcc, v :: ys))
            else go (ys, i + 1, y :: revAcc)
    in
      if idx < 0 then NONE else go (xs, 0, [])
    end

  fun dedupLits (lits : literal list) : literal list =
    let
      fun go ([], revAcc) = List.rev revAcc
        | go (l :: rest, revAcc) =
            if List.exists (fn prev => equalLitSym (prev, l)) revAcc then
              go (rest, revAcc)
            else
              go (rest, l :: revAcc)
    in
      go (lits, [])
    end

  fun isTautology (checkEqRefl : bool, lits : literal list) : bool =
    let
      fun hasRefl [] = false
        | hasRefl ({positive = true, atom = Eq (s, t)} :: rest) =
            Term.equal (s, t) orelse hasRefl rest
        | hasRefl (_ :: rest) = hasRefl rest

      fun hasComp [] = false
        | hasComp (l :: rest) =
            List.exists
              (fn r => #positive l <> #positive r andalso equalAtomSym (#atom l, #atom r))
              rest
            orelse hasComp rest
    in
      (checkEqRefl andalso hasRefl lits) orelse hasComp lits
    end

  fun atomSubtermAt (a : atom, pos : Term.pos) : Term.t option =
    case pos of
      [] => NONE
    | argIdx :: termPos =>
        (case a of
           Pred (_, args) =>
             (case nthOpt (args, argIdx) of
                NONE => NONE
              | SOME tm =>
                  (SOME (Term.subtermAt (tm, termPos))
                   handle Signature.LogicError _ => NONE))
         | Eq (lhs, rhs) =>
             if argIdx = 0 then
               (SOME (Term.subtermAt (lhs, termPos))
                handle Signature.LogicError _ => NONE)
             else if argIdx = 1 then
               (SOME (Term.subtermAt (rhs, termPos))
                handle Signature.LogicError _ => NONE)
             else NONE)

  fun atomReplaceAt (a : atom, pos : Term.pos, repl : Term.t) : atom option =
    case pos of
      [] => NONE
    | argIdx :: termPos =>
        (case a of
           Pred (p, args) =>
             (case nthOpt (args, argIdx) of
                NONE => NONE
              | SOME tm =>
                  let
                    val tm' = Term.replaceAt (tm, termPos, repl)
                  in
                    case replaceListAt (args, argIdx, tm') of
                      NONE => NONE
                    | SOME args' => SOME (Pred (p, args'))
                  end
                  handle Signature.LogicError _ => NONE)
         | Eq (lhs, rhs) =>
             if argIdx = 0 then
               (SOME (Eq (Term.replaceAt (lhs, termPos, repl), rhs))
                handle Signature.LogicError _ => NONE)
             else if argIdx = 1 then
               (SOME (Eq (lhs, Term.replaceAt (rhs, termPos, repl)))
                handle Signature.LogicError _ => NONE)
             else NONE)

  fun applySubstAtom (sub : Term.subst, a : atom) : atom =
    case a of
      Pred (p, args) => Pred (p, List.map (fn t => Term.applySubst (sub, t)) args)
    | Eq (s, t) => Eq (Term.applySubst (sub, s), Term.applySubst (sub, t))

  fun applySubstLit (sub : Term.subst, {positive, atom} : literal) : literal =
    {positive = positive, atom = applySubstAtom (sub, atom)}

  fun applySubstLits (sub : Term.subst, lits : literal list) : literal list =
    List.map (fn l => applySubstLit (sub, l)) lits

  fun addTermVars (tm : Term.t, acc : VarSet.set) : VarSet.set =
    List.foldl (fn (v, s) => VarSet.add (s, v)) acc (Term.vars tm)

  fun addAtomVars (a : atom, acc : VarSet.set) : VarSet.set =
    case a of
      Pred (_, args) => List.foldl addTermVars acc args
    | Eq (s, t) => addTermVars (t, addTermVars (s, acc))

  fun varsOfLits (lits : literal list) : Term.var list =
    VarSet.toList (List.foldl (fn (l, acc) => addAtomVars (#atom l, acc)) VarSet.empty lits)

  fun maxVarIndexOfLits (lits : literal list) : int =
    List.foldl (fn (v, m) => Int.max (#index v, m)) 0 (varsOfLits lits)

  fun varsDisjoint (vs1 : Term.var list, vs2 : Term.var list) : bool =
    let
      val set1 = VarSet.fromList vs1
    in
      not (List.exists (fn v => VarSet.member (set1, v)) vs2)
    end

  fun shiftTermVars (offset : int, tm : Term.t) : Term.t =
    case tm of
      Term.Var v => Term.Var {name = #name v, index = #index v + offset, sort = #sort v}
    | Term.App (f, args) => Term.App (f, List.map (fn a => shiftTermVars (offset, a)) args)

  fun shiftAtomVars (offset : int, a : atom) : atom =
    case a of
      Pred (p, args) => Pred (p, List.map (fn t => shiftTermVars (offset, t)) args)
    | Eq (s, t) => Eq (shiftTermVars (offset, s), shiftTermVars (offset, t))

  fun shiftLitsVars (offset : int, lits : literal list) : literal list =
    List.map (fn {positive, atom} => {positive = positive, atom = shiftAtomVars (offset, atom)}) lits

  fun prepareBinaryLits (lits1 : literal list, lits2 : literal list) : literal list =
    let
      val vs1 = varsOfLits lits1
      val vs2 = varsOfLits lits2
    in
      if varsDisjoint (vs1, vs2) then lits1
      else
        let
          val m2 = List.foldl (fn (v, m) => Int.max (#index v, m)) 0 vs2
          val m1 = List.foldl (fn (v, m) => Int.min (#index v, m)) 0 vs1
          val m1Max = List.foldl (fn (v, m) => Int.max (#index v, m)) 0 vs1
          val offsetBig =
            IntInf.+ (IntInf.- (IntInf.fromInt (if m2 >= 0 then m2 else 0),
                                IntInf.fromInt (if m1 < 0 then m1 else 0)),
                      IntInf.fromInt 1)
          val maxTargetBig = IntInf.+ (IntInf.fromInt m1Max, offsetBig)
        in
          case Int.maxInt of
            SOME hi =>
              if IntInf.<= (maxTargetBig, IntInf.fromInt hi) then
                shiftLitsVars (IntInf.toInt offsetBig, lits1)
              else
                let
                  val avoid = VarSet.fromList vs2
                  fun renameAll ([], _, acc) = acc
                    | renameAll (v :: rest, nextK, acc) =
                        let
                          fun findFree k =
                            let
                              val cand : Term.var = {name = #name v, index = k, sort = #sort v}
                            in
                              if VarSet.member (avoid, cand) then findFree (k + 1)
                              else (cand, k + 1)
                            end
                          val (v', k') = findFree nextK
                        in
                          renameAll (rest, k', (v, Term.Var v') :: acc)
                        end
                  val renSub = Term.substFromList (renameAll (vs1, 0, []))
                in
                  applySubstLits (renSub, lits1)
                end
          | NONE => shiftLitsVars (IntInf.toInt offsetBig, lits1)
        end
    end

  fun termSizeSafe (tm : Term.t) : int = Term.size tm

  fun atomSize (a : atom) : int =
    case a of
      Pred (_, args) => 1 + List.foldl (fn (t, acc) => acc + termSizeSafe t) 0 args
    | Eq (s, t) => 1 + termSizeSafe s + termSizeSafe t

  fun litsTermNodes (lits : literal list) : int =
    List.foldl (fn (l, acc) => acc + atomSize (#atom l)) 0 lits

  fun clauseWeight (lits : literal list) : int =
    litsTermNodes lits + 2 * List.length lits

  fun atomMaxDepth (a : atom) : int =
    case a of
      Pred (_, args) => List.foldl (fn (t, m) => Int.max (Term.depth t, m)) 0 args
    | Eq (s, t) => Int.max (Term.depth s, Term.depth t)

  fun litsMaxDepth (lits : literal list) : int =
    List.foldl (fn (l, m) => Int.max (atomMaxDepth (#atom l), m)) 0 lits

  (* ---- Validation ---- *)

  val maxFormulaDepth : int = 512
  val maxFormulaNodes : int = 200000

  fun validateAtom (ctx : string, sig0 : Signature.t, a : atom) : unit =
    case a of
      Pred (p, args) =>
        let
          val info = Signature.symbolInfo (sig0, p)
          val expSorts = #argSorts info
          fun checkArgs ([], []) = ()
            | checkArgs (tm :: ts, s :: ss) =
                let
                  val got = Term.sortOf (sig0, tm)
                in
                  if got = s then checkArgs (ts, ss)
                  else
                    raise Signature.LogicError
                      (ctx ^ ": argument sort mismatch for predicate \"" ^ #name info ^ "\"")
                end
            | checkArgs _ =
                raise Signature.LogicError
                  (ctx ^ ": arity mismatch for predicate \"" ^ #name info ^ "\"")
        in
          checkArgs (args, expSorts)
        end
    | Eq (s, t) =>
        let
          val s1 = Term.sortOf (sig0, s)
          val s2 = Term.sortOf (sig0, t)
        in
          if s1 = s2 then ()
          else raise Signature.LogicError (ctx ^ ": equality sort mismatch")
        end

  fun validateFormula (ctx : string, sig0 : Signature.t, phi : formula) : unit =
    let
      val nodes : int ref = ref 0
      fun walk (d : int, f : formula) : unit =
        if d > maxFormulaDepth then
          raise Signature.LogicError (ctx ^ ": maximum formula depth exceeded")
        else
          let
            val n = !nodes + 1
            val () =
              if n > maxFormulaNodes then
                raise Signature.LogicError (ctx ^ ": maximum formula nodes exceeded")
              else nodes := n
          in
            case f of
              FTrue => ()
            | FFalse => ()
            | FAtom a => validateAtom (ctx, sig0, a)
            | FNot a => walk (d + 1, a)
            | FAnd (a, b) => (walk (d + 1, a); walk (d + 1, b))
            | FOr (a, b) => (walk (d + 1, a); walk (d + 1, b))
            | FImpl (a, b) => (walk (d + 1, a); walk (d + 1, b))
            | FIff (a, b) => (walk (d + 1, a); walk (d + 1, b))
            | FForall (v, body) =>
                (ignore (Signature.sortName (sig0, #sort v)); walk (d + 1, body))
            | FExists (v, body) =>
                (ignore (Signature.sortName (sig0, #sort v)); walk (d + 1, body))
          end
    in
      walk (0, phi)
    end

  fun validateClause (ctx : string, sig0 : Signature.t, {literals, ...} : clause) : unit =
    List.app (fn l => validateAtom (ctx, sig0, #atom l)) literals

  fun validateBudget (bdg : prover_budget) : unit =
    if #maxGivenClauses bdg <= 0 then
      raise Signature.LogicError "Fol: budget maxGivenClauses must be positive"
    else if #maxClauses bdg <= 0 then
      raise Signature.LogicError "Fol: budget maxClauses must be positive"
    else if #maxClauseLiterals bdg <= 0 then
      raise Signature.LogicError "Fol: budget maxClauseLiterals must be positive"
    else if #maxTermNodes bdg <= 0 then
      raise Signature.LogicError "Fol: budget maxTermNodes must be positive"
    else ()

  (* ---- Section 1: Prenex / Skolem Clausification ---- *)

  fun simplifyFormula (phi : formula) : formula =
    case phi of
      FTrue => FTrue
    | FFalse => FFalse
    | FAtom a => FAtom a
    | FNot a =>
        (case simplifyFormula a of
           FTrue => FFalse
         | FFalse => FTrue
         | FNot b => b
         | a' => FNot a')
    | FAnd (a, b) =>
        (case (simplifyFormula a, simplifyFormula b) of
           (FFalse, _) => FFalse
         | (_, FFalse) => FFalse
         | (FTrue, b') => b'
         | (a', FTrue) => a'
         | (a', b') => FAnd (a', b'))
    | FOr (a, b) =>
        (case (simplifyFormula a, simplifyFormula b) of
           (FTrue, _) => FTrue
         | (_, FTrue) => FTrue
         | (FFalse, b') => b'
         | (a', FFalse) => a'
         | (a', b') => FOr (a', b'))
    | FImpl (a, b) =>
        (case (simplifyFormula a, simplifyFormula b) of
           (FFalse, _) => FTrue
         | (_, FTrue) => FTrue
         | (FTrue, b') => b'
         | (a', FFalse) => simplifyFormula (FNot a')
         | (a', b') => FImpl (a', b'))
    | FIff (a, b) =>
        (case (simplifyFormula a, simplifyFormula b) of
           (FTrue, b') => b'
         | (a', FTrue) => a'
         | (FFalse, b') => simplifyFormula (FNot b')
         | (a', FFalse) => simplifyFormula (FNot a')
         | (a', b') => FIff (a', b'))
    | FForall (v, body) =>
        (case simplifyFormula body of
           FTrue => FTrue
         | FFalse => FFalse
         | body' => FForall (v, body'))
    | FExists (v, body) =>
        (case simplifyFormula body of
           FTrue => FTrue
         | FFalse => FFalse
         | body' => FExists (v, body'))

  fun freeVarsFormula (phi : formula) : Term.var list =
    let
      fun go (bound : VarSet.set, f : formula, acc : VarSet.set) : VarSet.set =
        case f of
          FTrue => acc
        | FFalse => acc
        | FAtom a =>
            let
              val vs = VarSet.toList (addAtomVars (a, VarSet.empty))
            in
              List.foldl
                (fn (v, s) =>
                   if VarSet.member (bound, v) then s
                   else VarSet.add (s, v))
                acc
                vs
            end
        | FNot a => go (bound, a, acc)
        | FAnd (a, b) => go (bound, b, go (bound, a, acc))
        | FOr (a, b) => go (bound, b, go (bound, a, acc))
        | FImpl (a, b) => go (bound, b, go (bound, a, acc))
        | FIff (a, b) => go (bound, b, go (bound, a, acc))
        | FForall (v, body) => go (VarSet.add (bound, v), body, acc)
        | FExists (v, body) => go (VarSet.add (bound, v), body, acc)
    in
      VarSet.toList (go (VarSet.empty, phi, VarSet.empty))
    end

  fun occursFreeInFormula (v : Term.var, phi : formula) : bool =
    case phi of
      FTrue => false
    | FFalse => false
    | FAtom (Pred (_, args)) => List.exists (fn t => Term.occurs (v, t)) args
    | FAtom (Eq (s, t)) => Term.occurs (v, s) orelse Term.occurs (v, t)
    | FNot a => occursFreeInFormula (v, a)
    | FAnd (a, b) => occursFreeInFormula (v, a) orelse occursFreeInFormula (v, b)
    | FOr (a, b) => occursFreeInFormula (v, a) orelse occursFreeInFormula (v, b)
    | FImpl (a, b) => occursFreeInFormula (v, a) orelse occursFreeInFormula (v, b)
    | FIff (a, b) => occursFreeInFormula (v, a) orelse occursFreeInFormula (v, b)
    | FForall (u, body) => not (eqVar (u, v)) andalso occursFreeInFormula (v, body)
    | FExists (u, body) => not (eqVar (u, v)) andalso occursFreeInFormula (v, body)

  fun maxVarIndexTerm (tm : Term.t, acc : int) : int =
    case tm of
      Term.Var v => Int.max (#index v, acc)
    | Term.App (_, args) => List.foldl maxVarIndexTerm acc args

  fun maxVarIndexAtom (a : atom, acc : int) : int =
    case a of
      Pred (_, args) => List.foldl maxVarIndexTerm acc args
    | Eq (s, t) => maxVarIndexTerm (t, maxVarIndexTerm (s, acc))

  fun maxVarIndexFormula (phi : formula, acc : int) : int =
    case phi of
      FTrue => acc
    | FFalse => acc
    | FAtom a => maxVarIndexAtom (a, acc)
    | FNot a => maxVarIndexFormula (a, acc)
    | FAnd (a, b) => maxVarIndexFormula (b, maxVarIndexFormula (a, acc))
    | FOr (a, b) => maxVarIndexFormula (b, maxVarIndexFormula (a, acc))
    | FImpl (a, b) => maxVarIndexFormula (b, maxVarIndexFormula (a, acc))
    | FIff (a, b) => maxVarIndexFormula (b, maxVarIndexFormula (a, acc))
    | FForall (v, body) => maxVarIndexFormula (body, Int.max (#index v, acc))
    | FExists (v, body) => maxVarIndexFormula (body, Int.max (#index v, acc))

  fun substFormula (sub : Term.subst, phi : formula) : formula =
    let
      fun rangeVars (s : Term.subst) : VarSet.set =
        List.foldl
          (fn ((_, rhs), acc) => addTermVars (rhs, acc))
          VarSet.empty
          (Term.substToList s)

      fun go (s : Term.subst, f : formula) : formula =
        case f of
          FTrue => FTrue
        | FFalse => FFalse
        | FAtom a => FAtom (applySubstAtom (s, a))
        | FNot a => FNot (go (s, a))
        | FAnd (a, b) => FAnd (go (s, a), go (s, b))
        | FOr (a, b) => FOr (go (s, a), go (s, b))
        | FImpl (a, b) => FImpl (go (s, a), go (s, b))
        | FIff (a, b) => FIff (go (s, a), go (s, b))
        | FForall (v, body) =>
            let
              val s' =
                Term.substFromList
                  (List.filter (fn (u, _) => not (eqVar (u, v))) (Term.substToList s))
              val rvs = rangeVars s'
            in
              if VarSet.member (rvs, v) then
                let
                  val maxR = List.foldl (fn (u, m) => Int.max (#index u, m)) 0 (VarSet.toList rvs)
                  val maxB = maxVarIndexFormula (body, Int.max (#index v, maxR))
                  val v' : Term.var = {name = #name v, index = maxB + 1, sort = #sort v}
                  val s'' = Term.extendSubst (s', v, Term.Var v')
                in
                  FForall (v', go (s'', body))
                end
              else
                FForall (v, go (s', body))
            end
        | FExists (v, body) =>
            let
              val s' =
                Term.substFromList
                  (List.filter (fn (u, _) => not (eqVar (u, v))) (Term.substToList s))
              val rvs = rangeVars s'
            in
              if VarSet.member (rvs, v) then
                let
                  val maxR = List.foldl (fn (u, m) => Int.max (#index u, m)) 0 (VarSet.toList rvs)
                  val maxB = maxVarIndexFormula (body, Int.max (#index v, maxR))
                  val v' : Term.var = {name = #name v, index = maxB + 1, sort = #sort v}
                  val s'' = Term.extendSubst (s', v, Term.Var v')
                in
                  FExists (v', go (s'', body))
                end
              else
                FExists (v, go (s', body))
            end
    in
      go (sub, phi)
    end

  fun formulaSize (phi : formula) : int =
    case phi of
      FTrue => 1
    | FFalse => 1
    | FAtom _ => 1
    | FNot a => 1 + formulaSize a
    | FAnd (a, b) => 1 + formulaSize a + formulaSize b
    | FOr (a, b) => 1 + formulaSize a + formulaSize b
    | FImpl (a, b) => 1 + formulaSize a + formulaSize b
    | FIff (a, b) => 1 + formulaSize a + formulaSize b
    | FForall (_, body) => 1 + formulaSize body
    | FExists (_, body) => 1 + formulaSize body

  fun countIff (phi : formula) : int =
    case phi of
      FTrue => 0
    | FFalse => 0
    | FAtom _ => 0
    | FNot a => countIff a
    | FAnd (a, b) => countIff a + countIff b
    | FOr (a, b) => countIff a + countIff b
    | FImpl (a, b) => countIff a + countIff b
    | FIff (a, b) => 1 + countIff a + countIff b
    | FForall (_, body) => countIff body
    | FExists (_, body) => countIff body

  fun findPredSortInFormulas (sig0 : Signature.t, fs : formula list) : Signature.sort_id option =
    let
      fun scan f =
        case f of
          FAtom (Pred (p, _)) => SOME (#resultSort (Signature.symbolInfo (sig0, p)))
        | FNot a => scan a
        | FAnd (a, b) => (case scan a of SOME s => SOME s | NONE => scan b)
        | FOr (a, b) => (case scan a of SOME s => SOME s | NONE => scan b)
        | FImpl (a, b) => (case scan a of SOME s => SOME s | NONE => scan b)
        | FIff (a, b) => (case scan a of SOME s => SOME s | NONE => scan b)
        | FForall (_, b) => scan b
        | FExists (_, b) => scan b
        | _ => NONE
      fun go [] = NONE
        | go (f :: rest) = (case scan f of SOME s => SOME s | NONE => go rest)
    in
      case Signature.findSort (sig0, "o") of
        SOME s => SOME s
      | NONE => go fs
    end

  fun clausify (sig0 : Signature.t, formulas : formula list) : clause_set =
    let
      val () = List.app (fn f => validateFormula ("Fol.clausify", sig0, f)) formulas

      val sigRef : Signature.t ref = ref sig0
      val skCounter : int ref = ref 0
      val defCounter : int ref = ref 0
      val initMaxIdx = List.foldl maxVarIndexFormula 0 formulas
      val varCounter : int ref = ref (if initMaxIdx >= 0 then initMaxIdx + 1 else 1)
      val defPropSortRef : Signature.sort_id option ref =
        ref (findPredSortInFormulas (sig0, formulas))

      fun freshVar (v : Term.var) : Term.var =
        let
          val idx = !varCounter
          val () = varCounter := idx + 1
        in
          {name = #name v, index = idx, sort = #sort v}
        end

      fun ensureDefPropSort () : Signature.sort_id =
        case !defPropSortRef of
          SOME s => s
        | NONE =>
            let
              fun pickName k =
                let
                  val nm = if k = 0 then "$o" else "$o_" ^ Int.toString k
                in
                  case Signature.findSort (!sigRef, nm) of
                    NONE => nm
                  | SOME _ => pickName (k + 1)
                end
              val (s', sid) = Signature.addSort (!sigRef, pickName 0)
            in
              sigRef := s';
              defPropSortRef := SOME sid;
              sid
            end

      fun addFreshSym (prefix : string, counter : int ref,
                       argSorts : Signature.sort_id list,
                       resultSort : Signature.sort_id) : Signature.symbol_id =
        let
          fun pick () =
            let
              val k = !counter
              val () = counter := k + 1
              val nm = prefix ^ Int.toString k
            in
              case Signature.findSymbol (!sigRef, nm) of
                NONE => nm
              | SOME _ => pick ()
            end
          val nm = pick ()
          val (s', sym) =
            Signature.addSymbol
              (!sigRef, {name = nm, argSorts = argSorts, resultSort = resultSort,
                         props = [], syntax = NONE})
        in
          sigRef := s';
          sym
        end

      (* Standardize every bound variable in phi to a fresh globally unique variable. *)
      fun standardizeApart (phi : formula) : formula =
        let
          fun go (env : Term.t VarMap.map, f : formula) : formula =
            case f of
              FTrue => FTrue
            | FFalse => FFalse
            | FAtom a =>
                let
                  val sub = Term.substFromList (VarMap.toList env)
                in
                  FAtom (applySubstAtom (sub, a))
                end
            | FNot a => FNot (go (env, a))
            | FAnd (a, b) => FAnd (go (env, a), go (env, b))
            | FOr (a, b) => FOr (go (env, a), go (env, b))
            | FImpl (a, b) => FImpl (go (env, a), go (env, b))
            | FIff (a, b) => FIff (go (env, a), go (env, b))
            | FForall (v, body) =>
                let
                  val v' = freshVar v
                  val env' = VarMap.insert (env, v, Term.Var v')
                in
                  FForall (v', go (env', body))
                end
            | FExists (v, body) =>
                let
                  val v' = freshVar v
                  val env' = VarMap.insert (env, v, Term.Var v')
                in
                  FExists (v', go (env', body))
                end
        in
          go (VarMap.empty, phi)
        end

      (* Definitional splitting for nested FIff so deep biconditionals (e.g. Pelletier 34)
         avoid exponential blowup while preserving equisatisfiability. *)
      val extraDefs : formula list ref = ref ([] : formula list)

      fun splitNestedIff (phi : formula) : formula =
        let
          fun wrapForall ([], body) = body
            | wrapForall (v :: vs, body) = FForall (v, wrapForall (vs, body))

          fun defineSub (sub : formula) : formula =
            let
              val sub' = go sub
              val fvs = freeVarsFormula sub'
              val pSort = ensureDefPropSort ()
              val sym = addFreshSym ("$def_", defCounter, List.map #sort fvs, pSort)
              val defAtom = FAtom (Pred (sym, List.map Term.Var fvs))
              val defFormula = wrapForall (fvs, FIff (defAtom, sub'))
            in
              extraDefs := defFormula :: !extraDefs;
              defAtom
            end

          and go (f : formula) : formula =
            case f of
              FTrue => FTrue
            | FFalse => FFalse
            | FAtom a => FAtom a
            | FNot a => FNot (go a)
            | FAnd (a, b) => FAnd (go a, go b)
            | FOr (a, b) => FOr (go a, go b)
            | FImpl (a, b) => FImpl (go a, go b)
            | FIff (a, b) =>
                let
                  val a' =
                    if countIff a > 0 orelse formulaSize a > 12 then defineSub a else go a
                  val b' =
                    if countIff b > 0 orelse formulaSize b > 12 then defineSub b else go b
                in
                  FIff (a', b')
                end
            | FForall (v, body) => FForall (v, go body)
            | FExists (v, body) => FExists (v, go body)
        in
          go phi
        end

      (* Push negations to NNF and eliminate FImpl / FIff. *)
      fun toNnf (pol : bool, phi : formula) : formula =
        case phi of
          FTrue => if pol then FTrue else FFalse
        | FFalse => if pol then FFalse else FTrue
        | FAtom a => if pol then FAtom a else FNot (FAtom a)
        | FNot a => toNnf (not pol, a)
        | FAnd (a, b) =>
            if pol then FAnd (toNnf (true, a), toNnf (true, b))
            else FOr (toNnf (false, a), toNnf (false, b))
        | FOr (a, b) =>
            if pol then FOr (toNnf (true, a), toNnf (true, b))
            else FAnd (toNnf (false, a), toNnf (false, b))
        | FImpl (a, b) =>
            if pol then FOr (toNnf (false, a), toNnf (true, b))
            else FAnd (toNnf (true, a), toNnf (false, b))
        | FIff (a, b) =>
            if pol then
              FAnd (FOr (toNnf (false, a), toNnf (true, b)),
                    FOr (toNnf (false, b), toNnf (true, a)))
            else
              FAnd (FOr (toNnf (true, a), toNnf (true, b)),
                    FOr (toNnf (false, a), toNnf (false, b)))
        | FForall (v, body) =>
            if pol then FForall (v, toNnf (true, body))
            else FExists (v, toNnf (false, body))
        | FExists (v, body) =>
            if pol then FExists (v, toNnf (true, body))
            else FForall (v, toNnf (false, body))

      (* Miniscope NNF to shrink quantifier scopes and minimize Skolem arity. *)
      fun miniscope (phi : formula) : formula =
        case phi of
          FAnd (a, b) => FAnd (miniscope a, miniscope b)
        | FOr (a, b) => FOr (miniscope a, miniscope b)
        | FForall (v, body) =>
            let
              val b' = miniscope body
            in
              if not (occursFreeInFormula (v, b')) then b'
              else
                case b' of
                  FAnd (x, y) => FAnd (miniscope (FForall (v, x)), miniscope (FForall (v, y)))
                | FOr (x, y) =>
                    if not (occursFreeInFormula (v, x)) then
                      FOr (x, miniscope (FForall (v, y)))
                    else if not (occursFreeInFormula (v, y)) then
                      FOr (miniscope (FForall (v, x)), y)
                    else
                      FForall (v, b')
                | _ => FForall (v, b')
            end
        | FExists (v, body) =>
            let
              val b' = miniscope body
            in
              if not (occursFreeInFormula (v, b')) then b'
              else
                case b' of
                  FOr (x, y) => FOr (miniscope (FExists (v, x)), miniscope (FExists (v, y)))
                | FAnd (x, y) =>
                    if not (occursFreeInFormula (v, x)) then
                      FAnd (x, miniscope (FExists (v, y)))
                    else if not (occursFreeInFormula (v, y)) then
                      FAnd (miniscope (FExists (v, x)), y)
                    else
                      FExists (v, b')
                | _ => FExists (v, b')
            end
        | _ => phi

      fun splitTopAnd (FAnd (a, b), acc) = splitTopAnd (a, splitTopAnd (b, acc))
        | splitTopAnd (FTrue, acc) = acc
        | splitTopAnd (f, acc) = f :: acc

      (* Skolemize NNF formula (all bound vars already standardized apart). *)
      fun skolemize (univVars : Term.var list, phi : formula) : formula =
        case phi of
          FTrue => FTrue
        | FFalse => FFalse
        | FAtom a => FAtom a
        | FNot a => FNot a
        | FAnd (a, b) => FAnd (skolemize (univVars, a), skolemize (univVars, b))
        | FOr (a, b) => FOr (skolemize (univVars, a), skolemize (univVars, b))
        | FForall (v, body) => skolemize (univVars @ [v], body)
        | FExists (v, body) =>
            let
              val depVars = List.filter (fn u => occursFreeInFormula (u, body)) univVars
              val skSym =
                addFreshSym ("$sk_", skCounter, List.map #sort depVars, #sort v)
              val skTerm = Term.App (skSym, List.map Term.Var depVars)
              val body' = substFormula (Term.singletonSubst (v, skTerm), body)
            in
              skolemize (univVars, body')
            end
        | FImpl _ => phi
        | FIff _ => phi

      (* Distribute FOr over FAnd to CNF, with Tseitin guard on blowup. *)
      fun cnfClauseCount (cap : int, phi : formula) : int =
        case phi of
          FAnd (a, b) =>
            let
              val ca = cnfClauseCount (cap, a)
            in
              if ca > cap then cap + 1
              else ca + cnfClauseCount (cap - ca, b)
            end
        | FOr (a, b) =>
            let
              val ca = cnfClauseCount (cap, a)
            in
              if ca > cap then cap + 1
              else
                let
                  val cb = cnfClauseCount (cap, b)
                in
                  if cb > cap orelse ca * cb > cap then cap + 1
                  else ca * cb
                end
            end
        | FTrue => 0
        | _ => 1

      fun flattenOr (FOr (a, b), acc) = flattenOr (a, flattenOr (b, acc))
        | flattenOr (f, acc) = f :: acc

      fun rebuildOr ([] : formula list) : formula = FFalse
        | rebuildOr [x] = x
        | rebuildOr (x :: xs) = FOr (x, rebuildOr xs)

      fun splitFirstAnd ([] : formula list, _ : formula list)
            : ((formula * formula) * formula list) option = NONE
        | splitFirstAnd (FAnd (x, y) :: rest, revPrev) =
            SOME ((x, y), List.revAppend (revPrev, rest))
        | splitFirstAnd (d :: rest, revPrev) =
            splitFirstAnd (rest, d :: revPrev)

      fun hasAnd ([] : formula list) : bool = false
        | hasAnd (FAnd _ :: _) = true
        | hasAnd (_ :: rest) = hasAnd rest

      fun distributeCnf (phi : formula) : literal list list =
        case phi of
          FTrue => []
        | FFalse => [[]]
        | FAtom a => [[{positive = true, atom = a}]]
        | FNot (FAtom a) => [[{positive = false, atom = a}]]
        | FAnd (a, b) => distributeCnf a @ distributeCnf b
        | FOr (a, b) =>
            if cnfClauseCount (64, phi) > 64 then
              let
                val disjuncts0 = flattenOr (phi, [])
              in
                if List.exists (fn FTrue => true | _ => false) disjuncts0 then
                  []
                else
                  let
                    val disjuncts =
                      List.filter (fn FFalse => false | _ => true) disjuncts0
                  in
                    case splitFirstAnd (disjuncts, []) of
                      NONE =>
                        let
                          val lits =
                            List.map
                              (fn FAtom at => {positive = true, atom = at}
                                | FNot (FAtom at) => {positive = false, atom = at}
                                | _ => raise Signature.LogicError "Fol.clausify: unexpected connective in CNF")
                              disjuncts
                        in
                          [lits]
                        end
                    | SOME ((x, y), others) =>
                        if not (hasAnd others) andalso List.length others <= 1 then
                          distributeCnf (rebuildOr (x :: others))
                          @ distributeCnf (rebuildOr (y :: others))
                        else
                          let
                            val fvs = freeVarsFormula (FAnd (x, y))
                            val pSort = ensureDefPropSort ()
                            val sym = addFreshSym ("$def_", defCounter, List.map #sort fvs, pSort)
                            val defAtom = Pred (sym, List.map Term.Var fvs)
                            val c1 = distributeCnf (FOr (FNot (FAtom defAtom), x))
                            val c2 = distributeCnf (FOr (FNot (FAtom defAtom), y))
                            val c3 = distributeCnf (rebuildOr (FAtom defAtom :: others))
                          in
                            c1 @ c2 @ c3
                          end
                  end
              end
            else
              let
                val ca = distributeCnf a
                val cb = distributeCnf b
              in
                List.concat (List.map (fn la => List.map (fn lb => la @ lb) cb) ca)
              end
        | _ => raise Signature.LogicError "Fol.clausify: unexpected connective in CNF"

      fun cleanClauseLits (lits : literal list) : literal list option =
        let
          (* Drop trivially false `t != t` literals during clausification. *)
          val filtered =
            List.filter
              (fn {positive = false, atom = Eq (s, t)} => not (Term.equal (s, t))
                | _ => true)
              lits
          val deduped = dedupLits filtered
        in
          if isTautology (true, deduped) then NONE
          else SOME deduped
        end

      fun processInput (f : formula) : formula list =
        let
          val f0 = simplifyFormula f
        in
          case f0 of
            FTrue => []
          | FFalse => [FFalse]
          | _ =>
              let
                val f1 = splitNestedIff (standardizeApart f0)
                val defs = List.rev (!extraDefs)
                val () = extraDefs := []
                val all = f1 :: defs
              in
                List.concat
                  (List.map
                     (fn g =>
                        let
                          val nnf = simplifyFormula (toNnf (true, g))
                          val mini = miniscope nnf
                          val parts = splitTopAnd (mini, [])
                        in
                          List.map
                            (fn p =>
                               let
                                 val std = standardizeApart p
                                 val fvs = freeVarsFormula std
                               in
                                 skolemize (fvs, std)
                               end)
                            parts
                        end)
                     all)
              end
        end

      val qfFormulas = List.concat (List.map processInput formulas)
      val rawClauses = List.concat (List.map distributeCnf qfFormulas)

      fun buildClauses ([], _, revAcc) = List.rev revAcc
        | buildClauses (lits :: rest, nextId, revAcc) =
            (case cleanClauseLits lits of
               NONE => buildClauses (rest, nextId, revAcc)
             | SOME lits' =>
                 buildClauses (rest, nextId + 1, {id = nextId, literals = lits'} :: revAcc))
    in
      {sign = !sigRef, clauses = buildClauses (rawClauses, 0, [])}
    end

  (* ---- Section 2: Bidirectional HoTerm <-> FOL.formula Bridge ---- *)

  fun lookupSortAssoc ([], _) = NONE
    | lookupSortAssoc ((s, h) :: rest, target : Signature.sort_id) =
        if s = target then SOME h else lookupSortAssoc (rest, target)

  fun lookupSymAssoc ([], _) = NONE
    | lookupSymAssoc ((s, h) :: rest, target : HoTerm.ho_sym_id) =
        if h = target then SOME s else lookupSymAssoc (rest, target)

  fun toHoTerm (enc : ho_fol_encoding, phi : formula) : HoTerm.t =
    let
      val hs = #hoSig enc
      val fo = HoTerm.foSig hs
      val pSort = #propSort enc
      val () = validateFormula ("Fol.toHoTerm", fo, phi)

      fun go (f : formula) : HoTerm.t =
        case f of
          FTrue => HoTerm.Const (#topSym enc)
        | FFalse => HoTerm.Const (#botSym enc)
        | FAtom (Pred (p, args)) =>
            let
              val info = Signature.symbolInfo (fo, p)
            in
              if #resultSort info <> pSort then
                raise Signature.LogicError
                  ("Fol.toHoTerm: predicate \"" ^ #name info ^ "\" does not return propSort")
              else
                HoTerm.fromFoTerm (hs, Term.App (p, args))
            end
        | FAtom (Eq (s, t)) =>
            let
              val sid = Term.sortOf (fo, s)
              val sid2 = Term.sortOf (fo, t)
            in
              if sid <> sid2 then
                raise Signature.LogicError "Fol.toHoTerm: equality sort mismatch"
              else
                case lookupSortAssoc (#eqSyms enc, sid) of
                  NONE =>
                    raise Signature.LogicError
                      "Fol.toHoTerm: no equality symbol registered for sort"
                | SOME eqSym =>
                    HoTerm.mkApp
                      (HoTerm.Const eqSym,
                       [HoTerm.fromFoTerm (hs, s), HoTerm.fromFoTerm (hs, t)])
            end
        | FNot a =>
            HoTerm.App (HoTerm.Const (#notSym enc), go a)
        | FAnd (a, b) =>
            HoTerm.mkApp (HoTerm.Const (#andSym enc), [go a, go b])
        | FOr (a, b) =>
            HoTerm.mkApp (HoTerm.Const (#orSym enc), [go a, go b])
        | FImpl (a, b) =>
            HoTerm.mkApp (HoTerm.Const (#implSym enc), [go a, go b])
        | FIff (a, b) =>
            HoTerm.mkApp (HoTerm.Const (#iffSym enc), [go a, go b])
        | FForall (v, body) =>
            (case lookupSortAssoc (#forallSyms enc, #sort v) of
               NONE =>
                 raise Signature.LogicError
                   "Fol.toHoTerm: no forall quantifier symbol registered for sort"
             | SOME qSym =>
                 let
                   val hoV : HoTerm.ho_var =
                     {name = #name v, index = #index v, ty = HoTerm.Base (#sort v)}
                   val closed = HoTerm.closeTerm (hoV, go body)
                 in
                   HoTerm.App (HoTerm.Const qSym, HoTerm.Lam (#name v, HoTerm.Base (#sort v), closed))
                 end)
        | FExists (v, body) =>
            (case lookupSortAssoc (#existsSyms enc, #sort v) of
               NONE =>
                 raise Signature.LogicError
                   "Fol.toHoTerm: no exists quantifier symbol registered for sort"
             | SOME qSym =>
                 let
                   val hoV : HoTerm.ho_var =
                     {name = #name v, index = #index v, ty = HoTerm.Base (#sort v)}
                   val closed = HoTerm.closeTerm (hoV, go body)
                 in
                   HoTerm.App (HoTerm.Const qSym, HoTerm.Lam (#name v, HoTerm.Base (#sort v), closed))
                 end)
    in
      go phi
    end

  fun fromHoTerm (enc : ho_fol_encoding, tm : HoTerm.t) : formula =
    let
      val hs = #hoSig enc
      val fo = HoTerm.foSig hs
      val pSort = #propSort enc

      val ty = HoTerm.typeOf (hs, tm)
      val () =
        if ty = HoTerm.Base pSort then ()
        else raise Signature.LogicError "Fol.fromHoTerm: term does not have propSort"

      fun freshBinderVar (hint : string, sid : Signature.sort_id,
                          avoid : VarSet.set) : Term.var =
        let
          val nm = if hint = "" then "x" else hint
          fun tryIdx k =
            let
              val cand : Term.var = {name = nm, index = k, sort = sid}
            in
              if VarSet.member (avoid, cand) then tryIdx (k + 1)
              else cand
            end
        in
          tryIdx 0
        end

      fun addHoFreeVars (body : HoTerm.t, avoid : VarSet.set) : VarSet.set =
        List.foldl
          (fn (hv, acc) =>
             case #ty hv of
               HoTerm.Base s =>
                 VarSet.add (acc, {name = #name hv, index = #index hv, sort = s})
             | HoTerm.Arrow _ => acc)
          avoid
          (HoTerm.freeVars body)

      fun openBinder (sid : Signature.sort_id, arg : HoTerm.t,
                      inScope : VarSet.set) : Term.var * HoTerm.t =
        case arg of
          HoTerm.Lam (hint, HoTerm.Base domSort, body) =>
            if domSort <> sid then
              raise Signature.LogicError "Fol.fromHoTerm: quantifier lambda domain sort mismatch"
            else
              let
                val avoid = addHoFreeVars (body, inScope)
                val v = freshBinderVar (hint, sid, avoid)
                val hoV : HoTerm.ho_var =
                  {name = #name v, index = #index v, ty = HoTerm.Base sid}
              in
                (v, HoTerm.openTerm (body, HoTerm.Free hoV))
              end
        | _ =>
            let
              val avoid = addHoFreeVars (arg, inScope)
              val v = freshBinderVar ("x", sid, avoid)
              val hoV : HoTerm.ho_var =
                {name = #name v, index = #index v, ty = HoTerm.Base sid}
            in
              (v, HoTerm.App (arg, HoTerm.Free hoV))
            end

      fun go (inScope : VarSet.set, node : HoTerm.t) : formula =
        let
          val (head, args) = HoTerm.stripApp node
        in
          case head of
            HoTerm.Const c =>
              if c = #topSym enc andalso null args then FTrue
              else if c = #botSym enc andalso null args then FFalse
              else if c = #notSym enc then
                (case args of
                   [a] => FNot (go (inScope, a))
                 | _ => raise Signature.LogicError "Fol.fromHoTerm: unary not expects 1 argument")
              else if c = #andSym enc then
                (case args of
                   [a, b] => FAnd (go (inScope, a), go (inScope, b))
                 | _ => raise Signature.LogicError "Fol.fromHoTerm: and expects 2 arguments")
              else if c = #orSym enc then
                (case args of
                   [a, b] => FOr (go (inScope, a), go (inScope, b))
                 | _ => raise Signature.LogicError "Fol.fromHoTerm: or expects 2 arguments")
              else if c = #implSym enc then
                (case args of
                   [a, b] => FImpl (go (inScope, a), go (inScope, b))
                 | _ => raise Signature.LogicError "Fol.fromHoTerm: impl expects 2 arguments")
              else if c = #iffSym enc then
                (case args of
                   [a, b] => FIff (go (inScope, a), go (inScope, b))
                 | _ => raise Signature.LogicError "Fol.fromHoTerm: iff expects 2 arguments")
              else
                (case lookupSymAssoc (#forallSyms enc, c) of
                   SOME sid =>
                     (case args of
                        [arg] =>
                          let
                            val (v, opened) = openBinder (sid, arg, inScope)
                            val inScope' = VarSet.add (inScope, v)
                          in
                            FForall (v, go (inScope', opened))
                          end
                      | _ => raise Signature.LogicError "Fol.fromHoTerm: forall expects 1 argument")
                 | NONE =>
                     (case lookupSymAssoc (#existsSyms enc, c) of
                        SOME sid =>
                          (case args of
                             [arg] =>
                               let
                                 val (v, opened) = openBinder (sid, arg, inScope)
                                 val inScope' = VarSet.add (inScope, v)
                               in
                                 FExists (v, go (inScope', opened))
                               end
                           | _ => raise Signature.LogicError "Fol.fromHoTerm: exists expects 1 argument")
                      | NONE =>
                          (case lookupSymAssoc (#eqSyms enc, c) of
                             SOME sid =>
                               (case args of
                                  [a, b] =>
                                    (case (HoTerm.toFoTerm (hs, a), HoTerm.toFoTerm (hs, b)) of
                                       (SOME s, SOME t) =>
                                         if Term.sortOf (fo, s) = sid andalso Term.sortOf (fo, t) = sid then
                                           FAtom (Eq (s, t))
                                         else
                                           raise Signature.LogicError
                                             "Fol.fromHoTerm: equality operand sort mismatch"
                                     | _ =>
                                         raise Signature.LogicError
                                           "Fol.fromHoTerm: equality operands must be first-order terms")
                                | _ => raise Signature.LogicError "Fol.fromHoTerm: eq expects 2 arguments")
                           | NONE =>
                               (case HoTerm.toFoTerm (hs, node) of
                                  SOME (Term.App (p, foArgs)) =>
                                    if #resultSort (Signature.symbolInfo (fo, p)) = pSort then
                                      FAtom (Pred (p, foArgs))
                                    else
                                      raise Signature.LogicError
                                        "Fol.fromHoTerm: atomic head is not a predicate"
                                | _ =>
                                    raise Signature.LogicError
                                      "Fol.fromHoTerm: unsupported higher-order formula head"))))
          | _ =>
              raise Signature.LogicError "Fol.fromHoTerm: formula head must be a constant"
        end
    in
      go (VarSet.empty, tm)
    end

  (* ---- Section 3: TPTP FOF & CNF Codec ---- *)

  val maxTptpBytes : int = 1048576
  val maxTptpTokens : int = 200000
  val maxTptpFormulas : int = 4096
  val maxTptpDepth : int = 256

  datatype tptp_tok =
      TokLower of string
    | TokUpper of string
    | TokDefined of string
    | TokInt of string
    | TokLParen
    | TokRParen
    | TokLBrack
    | TokRBrack
    | TokComma
    | TokDot
    | TokColon
    | TokTilde
    | TokAnd
    | TokOr
    | TokImpl
    | TokRevImpl
    | TokIff
    | TokXor
    | TokNand
    | TokNor
    | TokEq
    | TokNeq
    | TokBang
    | TokQuest
    | TokEof

  fun failTptp (sp : SourcePos.span, msg : string) : 'a =
    raise Signature.LogicError ("Fol.parseTptp: " ^ SourcePos.formatSpan sp ^ ": " ^ msg)

  fun lexTptp (lt : LineTable.t, text : string) : (tptp_tok * SourcePos.span) vector =
    let
      val len = String.size text

      fun span (lo, hi) = LineTable.spanOf (lt, NONE, lo, hi)
      fun isIdChar c = Char.isAlphaNum c orelse c = #"_"

      fun scanIdent (i : int) : int =
        if i < len andalso isIdChar (String.sub (text, i)) then scanIdent (i + 1)
        else i

      fun scanDigits (i : int) : int =
        if i < len andalso Char.isDigit (String.sub (text, i)) then scanDigits (i + 1)
        else i

      fun skipLineComment (i : int) : int =
        if i >= len then len
        else if String.sub (text, i) = #"\n" then i + 1
        else skipLineComment (i + 1)

      fun skipBlockComment (start : int, i : int) : int =
        if i + 1 >= len then
          failTptp (span (start, len), "unterminated block comment")
        else if String.sub (text, i) = #"*" andalso String.sub (text, i + 1) = #"/" then
          i + 2
        else
          skipBlockComment (start, i + 1)

      fun scanQuoted (start : int, i : int, revChars : char list) : string * int =
        if i >= len then
          failTptp (span (start, len), "unterminated single-quoted word")
        else
          let
            val c = String.sub (text, i)
          in
            if c = #"'" then
              (String.implode (List.rev revChars), i + 1)
            else if c = #"\\" then
              if i + 1 >= len then
                failTptp (span (i, len), "unterminated escape in quoted word")
              else
                scanQuoted (start, i + 2, String.sub (text, i + 1) :: revChars)
            else
              scanQuoted (start, i + 1, c :: revChars)
          end

      fun loop (i : int, count : int, revAcc : (tptp_tok * SourcePos.span) list)
            : (tptp_tok * SourcePos.span) vector =
        if count > maxTptpTokens then
          failTptp (span (i, i), "token limit exceeded")
        else if i >= len then
          Vector.fromList (List.rev ((TokEof, span (len, len)) :: revAcc))
        else
          let
            val c = String.sub (text, i)
            fun emit (tok, nextI) =
              loop (nextI, count + 1, (tok, span (i, nextI)) :: revAcc)
          in
            if c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r" then
              loop (i + 1, count, revAcc)
            else if c = #"%" then
              loop (skipLineComment (i + 1), count, revAcc)
            else if c = #"/" andalso i + 1 < len andalso String.sub (text, i + 1) = #"*" then
              loop (skipBlockComment (i, i + 2), count, revAcc)
            else if c = #"(" then emit (TokLParen, i + 1)
            else if c = #")" then emit (TokRParen, i + 1)
            else if c = #"[" then emit (TokLBrack, i + 1)
            else if c = #"]" then emit (TokRBrack, i + 1)
            else if c = #"," then emit (TokComma, i + 1)
            else if c = #"." then emit (TokDot, i + 1)
            else if c = #":" then emit (TokColon, i + 1)
            else if c = #"&" then emit (TokAnd, i + 1)
            else if c = #"|" then emit (TokOr, i + 1)
            else if c = #"?" then emit (TokQuest, i + 1)
            else if c = #"!" then
              if i + 1 < len andalso String.sub (text, i + 1) = #"=" then
                emit (TokNeq, i + 2)
              else
                emit (TokBang, i + 1)
            else if c = #"=" then
              if i + 1 < len andalso String.sub (text, i + 1) = #">" then
                emit (TokImpl, i + 2)
              else
                emit (TokEq, i + 1)
            else if c = #"<" then
              if i + 2 < len andalso String.sub (text, i + 1) = #"="
                 andalso String.sub (text, i + 2) = #">" then
                emit (TokIff, i + 3)
              else if i + 2 < len andalso String.sub (text, i + 1) = #"~"
                      andalso String.sub (text, i + 2) = #">" then
                emit (TokXor, i + 3)
              else if i + 1 < len andalso String.sub (text, i + 1) = #"=" then
                emit (TokRevImpl, i + 2)
              else
                failTptp (span (i, i + 1), "unexpected character '<'")
            else if c = #"~" then
              if i + 1 < len andalso String.sub (text, i + 1) = #"&" then
                emit (TokNand, i + 2)
              else if i + 1 < len andalso String.sub (text, i + 1) = #"|" then
                emit (TokNor, i + 2)
              else
                emit (TokTilde, i + 1)
            else if c = #"'" then
              let
                val (w, nextI) = scanQuoted (i, i + 1, [])
                val () =
                  if w = "" then
                    failTptp (span (i, nextI), "empty single-quoted word")
                  else ()
              in
                emit (TokLower w, nextI)
              end
            else if c = #"$" then
              let
                val nextI = scanIdent (i + 1)
                val w = String.substring (text, i, nextI - i)
              in
                if nextI = i + 1 then
                  failTptp (span (i, i + 1), "bare '$' token")
                else
                  emit (TokDefined w, nextI)
              end
            else if Char.isUpper c then
              let
                val nextI = scanIdent (i + 1)
                val w = String.substring (text, i, nextI - i)
              in
                emit (TokUpper w, nextI)
              end
            else if Char.isLower c then
              let
                val nextI = scanIdent (i + 1)
                val w = String.substring (text, i, nextI - i)
              in
                emit (TokLower w, nextI)
              end
            else if Char.isDigit c then
              let
                val nextI = scanDigits (i + 1)
                val w = String.substring (text, i, nextI - i)
              in
                emit (TokInt w, nextI)
              end
            else
              failTptp (span (i, i + 1), "unexpected character '" ^ Char.toString c ^ "'")
          end
    in
      loop (0, 0, [])
    end

  fun parseTptp (text : string) : {
    sign : Signature.t,
    axioms : (string * formula) list,
    conjecture : (string * formula) option
  } =
    let
      val len = String.size text
      val () =
        if len > maxTptpBytes then
          raise Signature.LogicError "Fol.parseTptp: input exceeds maximum byte limit"
        else ()
      val lt = LineTable.build text
      val toks = lexTptp (lt, text)
      val nToks = Vector.length toks
      val posRef : int ref = ref 0
      val eofSpan = LineTable.spanOf (lt, NONE, len, len)

      val (s0, sortI) = Signature.addSort (Signature.empty, "i")
      val (s1, sortO) = Signature.addSort (s0, "o")
      val sigRef : Signature.t ref = ref s1

      fun peekSpanned () =
        let
          val p = !posRef
        in
          if p >= nToks then (TokEof, eofSpan) else Vector.sub (toks, p)
        end

      fun peek () = #1 (peekSpanned ())

      fun peekSpan () = #2 (peekSpanned ())

      fun advanceSpanned () =
        let
          val t = peekSpanned ()
          val () = if !posRef < nToks then posRef := !posRef + 1 else ()
        in
          t
        end

      fun advance () = #1 (advanceSpanned ())

      fun expect (tok : tptp_tok, what : string) : unit =
        let
          val (got, sp) = advanceSpanned ()
        in
          if got = tok then ()
          else failTptp (sp, "expected " ^ what)
        end

      fun ensureSym (sp : SourcePos.span, name : string, arity : int, isPred : bool) : Signature.symbol_id =
        let
          val resSort = if isPred then sortO else sortI
        in
          case Signature.findSymbol (!sigRef, name) of
            SOME sym =>
              let
                val info = Signature.symbolInfo (!sigRef, sym)
              in
                if List.length (#argSorts info) <> arity then
                  failTptp (sp, "inconsistent arity for symbol \"" ^ name ^ "\"")
                else if #resultSort info <> resSort then
                  failTptp (sp, "symbol \"" ^ name ^ "\" used as both predicate and function")
                else
                  sym
              end
          | NONE =>
              let
                val (s', sym) =
                  Signature.addSymbol
                    (!sigRef, {name = name,
                               argSorts = List.tabulate (arity, fn _ => sortI),
                               resultSort = resSort,
                               props = [],
                               syntax = NONE})
              in
                sigRef := s';
                sym
              end
        end

      fun mkVarI (name : string) : Term.var =
        {name = name, index = 0, sort = sortI}

      fun parseTerm (d : int) : Term.t =
        if d > maxTptpDepth then
          failTptp (peekSpan (), "maximum term nesting depth exceeded")
        else
          case advanceSpanned () of
            (TokUpper v, _) => Term.Var (mkVarI v)
          | (TokLower f, sp) => parseFunTail (sp, d, f)
          | (TokDefined f, sp) =>
              if f = "$true" orelse f = "$false" then
                failTptp (sp, "boolean constant " ^ f ^ " used as term")
              else
                parseFunTail (sp, d, f)
          | (TokInt k, sp) => parseFunTail (sp, d, k)
          | (_, sp) => failTptp (sp, "expected term")

      and parseFunTail (sp : SourcePos.span, d : int, name : string) : Term.t =
        case peek () of
          TokLParen =>
            let
              val _ = advance ()
              val args = parseTermList (d + 1)
              val () = expect (TokRParen, "')'")
              val sym = ensureSym (sp, name, List.length args, false)
            in
              Term.App (sym, args)
            end
        | _ =>
            let
              val sym = ensureSym (sp, name, 0, false)
            in
              Term.App (sym, [])
            end

      and parseTermList (d : int) : Term.t list =
        let
          val first = parseTerm d
          fun more revAcc =
            case peek () of
              TokComma =>
                let
                  val _ = advance ()
                  val nxt = parseTerm d
                in
                  more (nxt :: revAcc)
                end
            | _ => List.rev revAcc
        in
          more [first]
        end

      fun parseVarList () : Term.var list =
        let
          fun oneVar () =
            case advanceSpanned () of
              (TokUpper v, _) => mkVarI v
            | (_, sp) => failTptp (sp, "expected uppercase variable in quantifier")
          val first = oneVar ()
          fun more revAcc =
            case peek () of
              TokComma =>
                let
                  val _ = advance ()
                  val nxt = oneVar ()
                in
                  more (nxt :: revAcc)
                end
            | _ => List.rev revAcc
        in
          more [first]
        end

      fun parseFormula (d : int) : formula =
        if d > maxTptpDepth then
          failTptp (peekSpan (), "maximum formula nesting depth exceeded")
        else
          parseIff d

      and parseIff (d : int) : formula =
        let
          val lhs = parseImpl d
        in
          case peek () of
            TokIff => (ignore (advance ()); FIff (lhs, parseImpl d))
          | TokXor => (ignore (advance ()); FNot (FIff (lhs, parseImpl d)))
          | _ => lhs
        end

      and parseImpl (d : int) : formula =
        let
          val lhs = parseOr d
        in
          case peek () of
            TokImpl => (ignore (advance ()); FImpl (lhs, parseImpl (d + 1)))
          | TokRevImpl => (ignore (advance ()); FImpl (parseImpl (d + 1), lhs))
          | _ => lhs
        end

      and parseOr (d : int) : formula =
        let
          fun more acc =
            case peek () of
              TokOr => (ignore (advance ()); more (FOr (acc, parseAnd d)))
            | TokNor => (ignore (advance ()); more (FNot (FOr (acc, parseAnd d))))
            | _ => acc
        in
          more (parseAnd d)
        end

      and parseAnd (d : int) : formula =
        let
          fun more acc =
            case peek () of
              TokAnd => (ignore (advance ()); more (FAnd (acc, parseUnary d)))
            | TokNand => (ignore (advance ()); more (FNot (FAnd (acc, parseUnary d))))
            | _ => acc
        in
          more (parseUnary d)
        end

      and parseUnary (d : int) : formula =
        if d > maxTptpDepth then
          failTptp (peekSpan (), "maximum formula nesting depth exceeded")
        else
          case peek () of
            TokTilde => (ignore (advance ()); FNot (parseUnary (d + 1)))
          | TokBang =>
              let
                val _ = advance ()
                val () = expect (TokLBrack, "'['")
                val vs = parseVarList ()
                val () = expect (TokRBrack, "']'")
                val () = expect (TokColon, "':'")
                val body = parseUnary (d + 1)
              in
                List.foldr (fn (v, acc) => FForall (v, acc)) body vs
              end
          | TokQuest =>
              let
                val _ = advance ()
                val () = expect (TokLBrack, "'['")
                val vs = parseVarList ()
                val () = expect (TokRBrack, "']'")
                val () = expect (TokColon, "':'")
                val body = parseUnary (d + 1)
              in
                List.foldr (fn (v, acc) => FExists (v, acc)) body vs
              end
          | _ => parseAtomic d

      and parseAtomic (d : int) : formula =
        case peekSpanned () of
          (TokLParen, _) =>
            let
              val _ = advance ()
              val f = parseFormula (d + 1)
              val () = expect (TokRParen, "')'")
            in
              f
            end
        | (TokDefined "$true", _) => (ignore (advance ()); FTrue)
        | (TokDefined "$false", _) => (ignore (advance ()); FFalse)
        | (TokUpper _, _) =>
            let
              val lhs = parseTerm (d + 1)
            in
              case advanceSpanned () of
                (TokEq, _) => FAtom (Eq (lhs, parseTerm (d + 1)))
              | (TokNeq, _) => FNot (FAtom (Eq (lhs, parseTerm (d + 1))))
              | (_, sp) => failTptp (sp, "expected '=' or '!=' after variable")
            end
        | (TokInt k, sp) =>
            let
              val _ = advance ()
              val sym = ensureSym (sp, k, 0, false)
              val lhs = Term.App (sym, [])
            in
              case advanceSpanned () of
                (TokEq, _) => FAtom (Eq (lhs, parseTerm (d + 1)))
              | (TokNeq, _) => FNot (FAtom (Eq (lhs, parseTerm (d + 1))))
              | (_, sp2) => failTptp (sp2, "expected '=' or '!=' after integer constant")
            end
        | (TokLower name, sp) =>
            let
              val _ = advance ()
              val argsOpt =
                case peek () of
                  TokLParen =>
                    let
                      val _ = advance ()
                      val args = parseTermList (d + 1)
                      val () = expect (TokRParen, "')'")
                    in
                      SOME args
                    end
                | _ => NONE
              val args = case argsOpt of SOME xs => xs | NONE => []
            in
              case peek () of
                TokEq =>
                  let
                    val _ = advance ()
                    val sym = ensureSym (sp, name, List.length args, false)
                    val lhs = Term.App (sym, args)
                    val rhs = parseTerm (d + 1)
                  in
                    FAtom (Eq (lhs, rhs))
                  end
              | TokNeq =>
                  let
                    val _ = advance ()
                    val sym = ensureSym (sp, name, List.length args, false)
                    val lhs = Term.App (sym, args)
                    val rhs = parseTerm (d + 1)
                  in
                    FNot (FAtom (Eq (lhs, rhs)))
                  end
              | _ =>
                  let
                    val sym = ensureSym (sp, name, List.length args, true)
                  in
                    FAtom (Pred (sym, args))
                  end
            end
        | (TokDefined name, sp) =>
            let
              val _ = advance ()
              val args =
                case peek () of
                  TokLParen =>
                    let
                      val _ = advance ()
                      val xs = parseTermList (d + 1)
                      val () = expect (TokRParen, "')'")
                    in
                      xs
                    end
                | _ => []
            in
              case peek () of
                TokEq =>
                  let
                    val _ = advance ()
                    val sym = ensureSym (sp, name, List.length args, false)
                    val rhs = parseTerm (d + 1)
                  in
                    FAtom (Eq (Term.App (sym, args), rhs))
                  end
              | TokNeq =>
                  let
                    val _ = advance ()
                    val sym = ensureSym (sp, name, List.length args, false)
                    val rhs = parseTerm (d + 1)
                  in
                    FNot (FAtom (Eq (Term.App (sym, args), rhs)))
                  end
              | _ =>
                  let
                    val sym = ensureSym (sp, name, List.length args, true)
                  in
                    FAtom (Pred (sym, args))
                  end
            end
        | (_, sp) => failTptp (sp, "expected atomic formula")

      fun parseName () : string =
        case advanceSpanned () of
          (TokLower s, _) => s
        | (TokInt s, _) => s
        | (TokUpper s, _) => s
        | (_, sp) => failTptp (sp, "expected formula name")

      fun skipAnnotations (closers : tptp_tok list, depth : int) : unit =
        if depth > maxTptpDepth then
          failTptp (peekSpan (), "maximum annotation nesting depth exceeded")
        else
          case peekSpanned () of
            (TokRParen, sp) =>
              (case closers of
                 [] => ()
               | TokRParen :: rest => (ignore (advance ()); skipAnnotations (rest, depth - 1))
               | _ => failTptp (sp, "mismatched ')' in annotations"))
          | (TokRBrack, sp) =>
              (case closers of
                 TokRBrack :: rest => (ignore (advance ()); skipAnnotations (rest, depth - 1))
               | _ => failTptp (sp, "mismatched ']' in annotations"))
          | (TokLParen, _) =>
              (ignore (advance ()); skipAnnotations (TokRParen :: closers, depth + 1))
          | (TokLBrack, _) =>
              (ignore (advance ()); skipAnnotations (TokRBrack :: closers, depth + 1))
          | (TokEof, sp) => failTptp (sp, "unexpected EOF in annotations")
          | _ => (ignore (advance ()); skipAnnotations (closers, depth))

      fun isAxiomRole r =
        r = "axiom" orelse r = "hypothesis" orelse r = "definition"
        orelse r = "lemma" orelse r = "theorem" orelse r = "plain"
        orelse r = "assumption" orelse r = "negated_conjecture"
        orelse r = "fi_domain" orelse r = "fi_functors" orelse r = "fi_predicates"

      fun parseEntries (count : int,
                        revAxioms : (string * formula) list,
                        conj : (string * formula) option) =
        case peekSpanned () of
          (TokEof, _) =>
            {sign = !sigRef, axioms = List.rev revAxioms, conjecture = conj}
        | (_, entrySp) =>
            if count >= maxTptpFormulas then
              failTptp (entrySp, "maximum formula count exceeded")
            else
              let
                val kind =
                  case advanceSpanned () of
                    (TokLower "fof", _) => "fof"
                  | (TokLower "cnf", _) => "cnf"
                  | (_, sp) => failTptp (sp, "expected 'fof' or 'cnf'")
                val () = expect (TokLParen, "'('")
                val name = parseName ()
                val () = expect (TokComma, "','")
                val (role, roleSp) =
                  case advanceSpanned () of
                    (TokLower r, sp) => (r, sp)
                  | (_, sp) => failTptp (sp, "expected formula role")
                val () = expect (TokComma, "','")
                val rawPhi = parseFormula 0
                val () =
                  case peek () of
                    TokComma => (ignore (advance ()); skipAnnotations ([], 0))
                  | _ => ()
                val () = expect (TokRParen, "')'")
                val () = expect (TokDot, "'.'")

                val phi =
                  if kind = "cnf" then
                    let
                      val fvs = freeVarsFormula rawPhi
                    in
                      List.foldr (fn (v, acc) => FForall (v, acc)) rawPhi fvs
                    end
                  else
                    rawPhi
              in
                if role = "conjecture" then
                  (case conj of
                     SOME _ =>
                       failTptp (roleSp, "multiple conjectures in input")
                   | NONE =>
                       parseEntries (count + 1, revAxioms, SOME (name, phi)))
                else if isAxiomRole role then
                  parseEntries (count + 1, (name, phi) :: revAxioms, conj)
                else
                  failTptp (roleSp, "unsupported role \"" ^ role ^ "\"")
              end
    in
      parseEntries (0, [], NONE)
    end

  fun isTptpLowerWord (s : string) : bool =
    let
      val n = String.size s
      fun rest i =
        if i >= n then true
        else
          let
            val c = String.sub (s, i)
          in
            (Char.isAlphaNum c orelse c = #"_") andalso rest (i + 1)
          end
    in
      n > 0 andalso Char.isLower (String.sub (s, 0)) andalso rest 1
    end

  fun quoteTptpSingle (s : string) : string =
    let
      val n = String.size s
      fun go (i, revAcc) =
        if i >= n then "'" ^ String.implode (List.rev revAcc) ^ "'"
        else
          let
            val c = String.sub (s, i)
          in
            if c = #"'" orelse c = #"\\" then
              go (i + 1, c :: #"\\" :: revAcc)
            else
              go (i + 1, c :: revAcc)
          end
    in
      go (0, [])
    end

  fun fmtTptpLower (s : string) : string =
    if isTptpLowerWord s then s else quoteTptpSingle s

  fun fmtTptpVar (v : Term.var) : string =
    let
      val raw = #name v
      val n = String.size raw
      fun clean i revAcc =
        if i >= n then String.implode (List.rev revAcc)
        else
          let
            val c = String.sub (raw, i)
            val c' = if Char.isAlphaNum c orelse c = #"_" then c else #"_"
          in
            clean (i + 1) (c' :: revAcc)
          end
      val cleaned = clean 0 []
      val base =
        if cleaned = "" then "V"
        else
          let
            val c0 = String.sub (cleaned, 0)
          in
            if Char.isUpper c0 then cleaned
            else if Char.isLower c0 then
              Char.toString (Char.toUpper c0) ^ String.extract (cleaned, 1, NONE)
            else "V_" ^ cleaned
          end
    in
      if #index v = 0 then base
      else if #index v > 0 then base ^ "_" ^ Int.toString (#index v)
      else base ^ "_m" ^ IntInf.toString (IntInf.~ (IntInf.fromInt (#index v)))
    end

  fun toTptp {sign : Signature.t,
              axioms : (string * formula) list,
              conjecture : (string * formula) option} : string =
    let
      val buf : string list ref = ref ([] : string list)
      fun out s = buf := s :: !buf

      fun emitSep (sep : string, emitItem : 'a -> unit, xs : 'a list) : unit =
        case xs of
          [] => ()
        | [x] => emitItem x
        | x :: rest => (emitItem x; out sep; emitSep (sep, emitItem, rest))

      fun emitTerm (tm : Term.t) : unit =
        case tm of
          Term.Var v => out (fmtTptpVar v)
        | Term.App (sym, args) =>
            let
              val nm = fmtTptpLower (#name (Signature.symbolInfo (sign, sym)))
            in
              out nm;
              case args of
                [] => ()
              | _ => (out "("; emitSep (", ", emitTerm, args); out ")")
            end

      fun emitAtom (a : atom) : unit =
        case a of
          Pred (p, args) =>
            let
              val nm = fmtTptpLower (#name (Signature.symbolInfo (sign, p)))
            in
              out nm;
              case args of
                [] => ()
              | _ => (out "("; emitSep (", ", emitTerm, args); out ")")
            end
        | Eq (s, t) => (out "("; emitTerm s; out " = "; emitTerm t; out ")")

      fun collectForall (FForall (v, body), revVs) = collectForall (body, v :: revVs)
        | collectForall (body, revVs) = (List.rev revVs, body)

      fun collectExists (FExists (v, body), revVs) = collectExists (body, v :: revVs)
        | collectExists (body, revVs) = (List.rev revVs, body)

      fun emitFormula (phi : formula) : unit =
        case phi of
          FTrue => out "$true"
        | FFalse => out "$false"
        | FAtom a => emitAtom a
        | FNot (FAtom (Eq (s, t))) =>
            (out "("; emitTerm s; out " != "; emitTerm t; out ")")
        | FNot (FAtom (Pred (p, args))) =>
            (out "~"; emitAtom (Pred (p, args)))
        | FNot f => (out "~("; emitFormula f; out ")")
        | FAnd (a, b) => (out "("; emitFormula a; out " & "; emitFormula b; out ")")
        | FOr (a, b) => (out "("; emitFormula a; out " | "; emitFormula b; out ")")
        | FImpl (a, b) => (out "("; emitFormula a; out " => "; emitFormula b; out ")")
        | FIff (a, b) => (out "("; emitFormula a; out " <=> "; emitFormula b; out ")")
        | FForall _ =>
            let
              val (vs, body) = collectForall (phi, [])
            in
              out "(![ ";
              emitSep (", ", fn v => out (fmtTptpVar v), vs);
              out " ] : ";
              emitFormula body;
              out ")"
            end
        | FExists _ =>
            let
              val (vs, body) = collectExists (phi, [])
            in
              out "(?[ ";
              emitSep (", ", fn v => out (fmtTptpVar v), vs);
              out " ] : ";
              emitFormula body;
              out ")"
            end

      fun emitEntry (role : string) (name : string, phi : formula) : unit =
        (validateFormula ("Fol.toTptp", sign, phi);
         out "fof(";
         out (fmtTptpLower name);
         out ", ";
         out role;
         out ", ";
         emitFormula phi;
         out ").\n")

      val () = List.app (emitEntry "axiom") axioms
      val () =
        case conjecture of
          NONE => ()
        | SOME entry => emitEntry "conjecture" entry
    in
      String.concat (List.rev (!buf))
    end

  (* ---- Section 4: Fast Precompiled Term & Literal Ordering ---- *)

  datatype compiled_order =
      CompLpo of int SymMap.map
    | CompMpo of int SymMap.map
    | CompKbo of {
        ranks : int SymMap.map,
        wMap : int SymMap.map,
        varWeight : int,
        defaultWeight : int
      }

  fun extendOrderForSig (sig0 : Signature.t, ord : TermOrder.order_spec) : TermOrder.order_spec =
    let
      val allSyms = Signature.symbols sig0
      fun extendPrec (prec : Signature.symbol_id list) : Signature.symbol_id list =
        let
          val present = SymSet.fromList prec
          val missing =
            List.filter (fn s => not (SymSet.member (present, s))) allSyms
        in
          prec @ missing
        end
    in
      case ord of
        TermOrder.Lpo prec => TermOrder.Lpo (extendPrec prec)
      | TermOrder.Mpo prec => TermOrder.Mpo (extendPrec prec)
      | TermOrder.Kbo {precedence, weights = {varWeight, symbolWeights, defaultWeight}} =>
          let
            val prec' = extendPrec precedence
            val wPresent =
              List.foldl (fn ((s, _), acc) => SymSet.add (acc, s))
                SymSet.empty symbolWeights
            val extraWeights =
              List.foldr
                (fn (s, acc) =>
                   if SymSet.member (wPresent, s) then acc
                   else
                     let
                       val ar = Signature.arity (sig0, s)
                     in
                       if ar = 0 andalso defaultWeight < varWeight then
                         (s, varWeight) :: acc
                       else if ar = 1 andalso defaultWeight = 0 then
                         (s, varWeight) :: acc
                       else acc
                     end)
                []
                allSyms
          in
            TermOrder.Kbo {
              precedence = prec',
              weights = {
                varWeight = varWeight,
                symbolWeights = symbolWeights @ extraWeights,
                defaultWeight = defaultWeight
              }
            }
          end
    end

  fun compileOrder (sig0 : Signature.t, ord : TermOrder.order_spec) : compiled_order =
    let
      val () = TermOrder.validateOrder (sig0, ord)
      val ordExt = extendOrderForSig (sig0, ord)
      val () = TermOrder.validateOrder (sig0, ordExt)

      fun buildRanks (prec : Signature.symbol_id list) : int SymMap.map =
        let
          fun go ([], _, acc) = acc
            | go (s :: rest, r, acc) =
                go (rest, r + 1, SymMap.insert (acc, s, r))
        in
          go (prec, 0, SymMap.empty)
        end
    in
      case ordExt of
        TermOrder.Lpo prec => CompLpo (buildRanks prec)
      | TermOrder.Mpo prec => CompMpo (buildRanks prec)
      | TermOrder.Kbo {precedence, weights = {varWeight, symbolWeights, defaultWeight}} =>
          let
            val ranks = buildRanks precedence
            val wMap =
              List.foldl
                (fn ((s, w), acc) => SymMap.insert (acc, s, w))
                SymMap.empty
                symbolWeights
          in
            CompKbo {ranks = ranks, wMap = wMap, varWeight = varWeight, defaultWeight = defaultWeight}
          end
    end

  fun precGt (ranks : int SymMap.map,
              f : Signature.symbol_id,
              g : Signature.symbol_id) : bool =
    if f = g then false
    else
      case (SymMap.find (ranks, f), SymMap.find (ranks, g)) of
        (SOME rf, SOME rg) => rf < rg
      | _ => false

  fun termGt (cord : compiled_order, s0 : Term.t, t0 : Term.t) : bool =
    if Term.equal (s0, t0) then false
    else
      case cord of
        CompLpo ranks =>
          let
            val memo : bool TermPairMap.map ref = ref TermPairMap.empty
            fun gt (s : Term.t, t : Term.t) : bool =
              case s of
                Term.Var _ => false
              | Term.App (f, ss) =>
                  (case t of
                     Term.Var x => Term.occurs (x, s)
                   | Term.App (g, ts) =>
                       if Term.equal (s, t) then false
                       else
                         case TermPairMap.find (!memo, (s, t)) of
                           SOME ans => ans
                         | NONE =>
                             let
                               val ans =
                                 if List.exists (fn si => Term.equal (si, t) orelse gt (si, t)) ss then
                                   true
                                 else if precGt (ranks, f, g) then
                                   List.all (fn tj => gt (s, tj)) ts
                                 else if f = g then
                                   gtLex (s, ss, ts)
                                 else
                                   false
                             in
                               memo := TermPairMap.insert (!memo, (s, t), ans);
                               ans
                             end)
            and gtLex (_, [], []) = false
              | gtLex (s, si :: sRest, ti :: tRest) =
                  if Term.equal (si, ti) then gtLex (s, sRest, tRest)
                  else if gt (si, ti) then List.all (fn tj => gt (s, tj)) tRest
                  else false
              | gtLex _ = false
          in
            gt (s0, t0)
          end
      | CompMpo ranks =>
          let
            val memo : bool TermPairMap.map ref = ref TermPairMap.empty
            fun removeOne (_, []) = NONE
              | removeOne (x, y :: ys) =
                  if Term.equal (x, y) then SOME ys
                  else
                    case removeOne (x, ys) of
                      NONE => NONE
                    | SOME ys' => SOME (y :: ys')
            fun mDiff ([], ns, revM) = (List.rev revM, ns)
              | mDiff (m :: ms, ns, revM) =
                  (case removeOne (m, ns) of
                     SOME ns' => mDiff (ms, ns', revM)
                   | NONE => mDiff (ms, ns, m :: revM))
            fun gt (s : Term.t, t : Term.t) : bool =
              case s of
                Term.Var _ => false
              | Term.App (f, ss) =>
                  (case t of
                     Term.Var x => Term.occurs (x, s)
                   | Term.App (g, ts) =>
                       if Term.equal (s, t) then false
                       else
                         case TermPairMap.find (!memo, (s, t)) of
                           SOME ans => ans
                         | NONE =>
                             let
                               val ans =
                                 if List.exists (fn si => Term.equal (si, t) orelse gt (si, t)) ss then
                                   true
                                 else if precGt (ranks, f, g) then
                                   List.all (fn tj => gt (s, tj)) ts
                                 else if f = g then
                                   let
                                     val (md, nd) = mDiff (ss, ts, [])
                                   in
                                     not (null md)
                                     andalso List.all (fn y => List.exists (fn x => gt (x, y)) md) nd
                                   end
                                 else
                                   false
                             in
                               memo := TermPairMap.insert (!memo, (s, t), ans);
                               ans
                             end)
          in
            gt (s0, t0)
          end
      | CompKbo {ranks, wMap, varWeight, defaultWeight} =>
          let
            val w0Big = IntInf.fromInt varWeight
            val zeroBig = IntInf.fromInt 0
            fun weightOf sym =
              case SymMap.find (wMap, sym) of
                SOME w => w
              | NONE => defaultWeight

            fun addCount (v, d, counts) =
              let
                val prev =
                  case VarMap.find (counts, v) of
                    SOME c => c
                  | NONE => 0
              in
                VarMap.insert (counts, v, prev + d)
              end

            fun analyze (tm, sign : int, wAcc : IntInf.int, counts) =
              case tm of
                Term.Var v =>
                  let
                    val w1 =
                      if sign > 0 then IntInf.+ (wAcc, w0Big)
                      else IntInf.- (wAcc, w0Big)
                  in
                    (w1, addCount (v, sign, counts))
                  end
              | Term.App (f, args) =>
                  let
                    val wf = IntInf.fromInt (weightOf f)
                    val w1 =
                      if sign > 0 then IntInf.+ (wAcc, wf)
                      else IntInf.- (wAcc, wf)
                  in
                    List.foldl (fn (a, (w, cs)) => analyze (a, sign, w, cs)) (w1, counts) args
                  end

            fun allNonNeg counts =
              VarMap.foldr (fn (c, ok) => ok andalso c >= 0) true counts

            fun isUnaryZeroPower (s, t) =
              case s of
                Term.App (f, [arg]) =>
                  weightOf f = 0 andalso (Term.equal (arg, t) orelse isUnaryZeroPower (arg, t))
              | _ => false

            fun gt (s, t) =
              if Term.equal (s, t) then false
              else
                let
                  val (wS, cS) = analyze (s, 1, zeroBig, VarMap.empty)
                  val (wDiff, cDiff) = analyze (t, ~1, wS, cS)
                in
                  if not (allNonNeg cDiff) then false
                  else if IntInf.> (wDiff, zeroBig) then true
                  else if IntInf.< (wDiff, zeroBig) then false
                  else if isUnaryZeroPower (s, t) then true
                  else
                    case (s, t) of
                      (Term.App (f, ss), Term.App (g, ts)) =>
                        if precGt (ranks, f, g) then true
                        else if f = g then gtLex (ss, ts)
                        else false
                    | _ => false
                end
            and gtLex ([], []) = false
              | gtLex (si :: sRest, ti :: tRest) =
                  if Term.equal (si, ti) then gtLex (sRest, tRest)
                  else gt (si, ti)
              | gtLex _ = false
          in
            gt (s0, t0)
          end

  (* Dershowitz-Manna multiset lifting of termGt to literals (Bachmair & Ganzinger). *)
  fun litMultiset ({positive, atom} : literal) : Term.t list =
    case atom of
      Pred (p, args) =>
        let
          val t = Term.App (p, args)
        in
          if positive then [t] else [t, t]
        end
    | Eq (s, t) =>
        if positive then [s, t] else [s, s, t, t]

  fun litGt (cord : compiled_order, l1 : literal, l2 : literal) : bool =
    if equalLitSym (l1, l2) then false
    else
      let
        fun removeOne (_, []) = NONE
          | removeOne (x, y :: ys) =
              if Term.equal (x, y) then SOME ys
              else
                case removeOne (x, ys) of
                  NONE => NONE
                | SOME ys' => SOME (y :: ys')
        fun mDiff ([], ns, revM) = (List.rev revM, ns)
          | mDiff (m :: ms, ns, revM) =
              (case removeOne (m, ns) of
                 SOME ns' => mDiff (ms, ns', revM)
               | NONE => mDiff (ms, ns, m :: revM))
        val (md, nd) = mDiff (litMultiset l1, litMultiset l2, [])
      in
        not (null md)
        andalso List.all (fn y => List.exists (fn x => termGt (cord, x, y)) md) nd
      end

  fun maximalLitIndices (cord : compiled_order, lits : literal list) : int list =
    let
      val indexed =
        let
          fun go ([], _, revAcc) = List.rev revAcc
            | go (l :: ls, i, revAcc) = go (ls, i + 1, (i, l) :: revAcc)
        in
          go (lits, 0, [])
        end
      fun isMax (i, li) =
        not (List.exists (fn (j, lj) => j <> i andalso litGt (cord, lj, li)) indexed)
    in
      List.map #1 (List.filter isMax indexed)
    end

  fun selectNegativeLit (cord : compiled_order, lits : literal list) : int option =
    let
      val negs =
        let
          fun go ([], _, revAcc) = List.rev revAcc
            | go (l :: ls, i, revAcc) =
                if not (#positive l) then go (ls, i + 1, (i, l) :: revAcc)
                else go (ls, i + 1, revAcc)
        in
          go (lits, 0, [])
        end
      (* Prefer destructive negative equality (x != t, x not in t) first,
         then negative literal with fewest distinct variables (ground first),
         breaking ties by literal order / atom size. *)
      fun isDestructiveVarEq (_, {atom = Eq (Term.Var v, t), ...} : literal) =
            not (Term.occurs (v, t))
        | isDestructiveVarEq (_, {atom = Eq (s, Term.Var v), ...}) =
            not (Term.occurs (v, s))
        | isDestructiveVarEq _ = false

      fun litVarCount (l : literal) : int =
        List.length (varsOfLits [l])
    in
      case negs of
        [] => NONE
      | _ =>
          (case List.find isDestructiveVarEq negs of
             SOME (idx, _) => SOME idx
           | NONE =>
               let
                 fun better ((i1, l1), (i2, l2)) =
                   let
                     val v1 = litVarCount l1
                     val v2 = litVarCount l2
                   in
                     if v2 < v1 then (i2, l2)
                     else if v1 < v2 then (i1, l1)
                     else if litGt (cord, l2, l1) then (i2, l2)
                     else if litGt (cord, l1, l2) then (i1, l1)
                     else if atomSize (#atom l2) > atomSize (#atom l1) then (i2, l2)
                     else (i1, l1)
                   end
                 val (bestIdx, _) = List.foldl better (List.hd negs) (List.tl negs)
               in
                 SOME bestIdx
               end)
    end

  (* ---- Section 5: Matching, Variant Checking & Subsumption ---- *)

  fun matchTermExt (sig0 : Signature.t,
                    env : Term.t VarMap.map,
                    pat : Term.t,
                    tgt : Term.t) : Term.t VarMap.map option =
    case pat of
      Term.Var v =>
        (case VarMap.find (env, v) of
           SOME bound => if Term.equal (bound, tgt) then SOME env else NONE
         | NONE =>
             if Term.sortOf (sig0, tgt) = #sort v then
               SOME (VarMap.insert (env, v, tgt))
             else NONE)
    | Term.App (f, pargs) =>
        (case tgt of
           Term.App (g, targs) =>
             if f = g then matchTermListExt (sig0, env, pargs, targs) else NONE
         | Term.Var _ => NONE)

  and matchTermListExt (_, env, [], []) = SOME env
    | matchTermListExt (sig0, env, p :: ps, t :: ts) =
        (case matchTermExt (sig0, env, p, t) of
           NONE => NONE
         | SOME env' => matchTermListExt (sig0, env', ps, ts))
    | matchTermListExt _ = NONE

  fun matchLitExt (sig0 : Signature.t,
                   env : Term.t VarMap.map,
                   pat : literal,
                   tgt : literal) : Term.t VarMap.map list =
    if #positive pat <> #positive tgt then []
    else
      case (#atom pat, #atom tgt) of
        (Pred (p1, a1), Pred (p2, a2)) =>
          if p1 = p2 then
            (case matchTermListExt (sig0, env, a1, a2) of
               SOME env' => [env']
             | NONE => [])
          else []
      | (Eq (s1, t1), Eq (s2, t2)) =>
          let
            val r1 =
              case matchTermListExt (sig0, env, [s1, t1], [s2, t2]) of
                SOME env' => [env']
              | NONE => []
            val r2 =
              if Term.equal (s2, t2) then []
              else
                case matchTermListExt (sig0, env, [s1, t1], [t2, s2]) of
                  SOME env' => [env']
                | NONE => []
          in
            r1 @ r2
          end
      | _ => []

  fun litSignature ({positive, atom} : literal) : bool * Signature.symbol_id option =
    case atom of
      Pred (p, _) => (positive, SOME p)
    | Eq _ => (positive, NONE)

  fun subsumesLits (sig0 : Signature.t, c : literal list, d : literal list) : bool =
    let
      val nc = List.length c
      val nd = List.length d
    in
      if nc > nd then false
      else if nc = 0 then true
      else if nc > 8 then
        (* Fast structural subset fallback for very large clauses. *)
        List.all (fn l => List.exists (fn m => equalLitSym (l, m)) d) c
      else
        let
          val dSigs = List.map litSignature d
          fun hasSig s = List.exists (fn ds => ds = s) dSigs
        in
          if not (List.all (fn l => hasSig (litSignature l)) c) then false
          else
            let
              val steps : int ref = ref 0
              fun search ([], _) = true
                | search (cl :: rest, env) =
                    if !steps > 64 then false
                    else
                      let
                        fun tryTargets [] = false
                          | tryTargets (dl :: dRest) =
                              let
                                val envs = matchLitExt (sig0, env, cl, dl)
                                fun tryEnvs [] = tryTargets dRest
                                  | tryEnvs (e :: eRest) =
                                      (steps := !steps + 1;
                                       if search (rest, e) then true
                                       else tryEnvs eRest)
                              in
                                tryEnvs envs
                              end
                      in
                        tryTargets d
                      end
            in
              search (c, VarMap.empty)
            end
        end
    end

  (* Bijective variable-renaming equivalence of two normalized literal lists
     (modulo literal order, duplicate removal, and Eq symmetry). *)
  fun isVariantLits (lits1Raw : literal list, lits2Raw : literal list) : bool =
    let
      val l1 = dedupLits lits1Raw
      val l2 = dedupLits lits2Raw
      val n1 = List.length l1
      val n2 = List.length l2

      fun sameSetNoRename () =
        List.all (fn a => List.exists (fn b => equalLitSym (a, b)) l2) l1
        andalso List.all (fn b => List.exists (fn a => equalLitSym (a, b)) l1) l2

      fun matchBijectiveTerm (fwd : Term.var VarMap.map,
                              revMap : Term.var VarMap.map,
                              a : Term.t,
                              b : Term.t)
            : (Term.var VarMap.map * Term.var VarMap.map) option =
        case (a, b) of
          (Term.Var va, Term.Var vb) =>
            if #sort va <> #sort vb then NONE
            else
              (case (VarMap.find (fwd, va), VarMap.find (revMap, vb)) of
                 (SOME mappedB, SOME mappedA) =>
                   if eqVar (mappedB, vb) andalso eqVar (mappedA, va) then SOME (fwd, revMap)
                   else NONE
               | (NONE, NONE) =>
                   SOME (VarMap.insert (fwd, va, vb),
                         VarMap.insert (revMap, vb, va))
               | _ => NONE)
        | (Term.App (f, fa), Term.App (g, ga)) =>
            if f = g then matchBijectiveList (fwd, revMap, fa, ga) else NONE
        | _ => NONE

      and matchBijectiveList (fwd, revMap, [], []) = SOME (fwd, revMap)
        | matchBijectiveList (fwd, revMap, x :: xs, y :: ys) =
            (case matchBijectiveTerm (fwd, revMap, x, y) of
               NONE => NONE
             | SOME (f', r') => matchBijectiveList (f', r', xs, ys))
        | matchBijectiveList _ = NONE

      fun matchBijectiveLit (fwd, revMap, a : literal, b : literal)
            : (Term.var VarMap.map * Term.var VarMap.map) list =
        if #positive a <> #positive b then []
        else
          case (#atom a, #atom b) of
            (Pred (p1, a1), Pred (p2, a2)) =>
              if p1 = p2 then
                (case matchBijectiveList (fwd, revMap, a1, a2) of
                   SOME st => [st]
                 | NONE => [])
              else []
          | (Eq (s1, t1), Eq (s2, t2)) =>
              let
                val r1 =
                  case matchBijectiveList (fwd, revMap, [s1, t1], [s2, t2]) of
                    SOME st => [st]
                  | NONE => []
                val r2 =
                  case matchBijectiveList (fwd, revMap, [s1, t1], [t2, s2]) of
                    SOME st => [st]
                  | NONE => []
              in
                r1 @ r2
              end
          | _ => []
    in
      if n1 <> n2 then false
      else if n1 = 0 then true
      else if sameSetNoRename () then true
      else
        let
          val steps : int ref = ref 0
          fun search ([], [], _, _) = true
            | search (x :: xs, ys, fwd, revMap) =
                if !steps > 4096 then false
                else
                  let
                    fun pick ([], _) = false
                      | pick (y :: yRest, revPrev) =
                          let
                            val nextYs = List.revAppend (revPrev, yRest)
                            val cands = matchBijectiveLit (fwd, revMap, x, y)
                            fun tryCands [] = pick (yRest, y :: revPrev)
                              | tryCands ((f', r') :: cs) =
                                  (steps := !steps + 1;
                                   if search (xs, nextYs, f', r') then true
                                   else tryCands cs)
                          in
                            tryCands cands
                          end
                  in
                    pick (ys, [])
                  end
            | search _ = false
        in
          search (l1, l2, VarMap.empty, VarMap.empty)
        end
    end

  (* ---- Section 6: Independent O(n) Refutation DAG Verifier ---- *)

  fun substWellSorted (sig0 : Signature.t, sub : Term.subst) : bool =
    List.all
      (fn (v, tm) =>
         ((Term.sortOf (sig0, tm) = #sort v) handle Signature.LogicError _ => false))
      (Term.substToList sub)

  fun unifyAtoms (sig0 : Signature.t, a1 : atom, a2 : atom) : Term.subst list =
    case (a1, a2) of
      (Pred (p1, args1), Pred (p2, args2)) =>
        if p1 = p2 andalso List.length args1 = List.length args2 then
          (case Unify.unifyList (sig0, ListPair.zip (args1, args2)) of
             SOME s => [s]
           | NONE => [])
        else []
    | (Eq (s1, t1), Eq (s2, t2)) =>
        let
          val u1 =
            case Unify.unifyList (sig0, [(s1, s2), (t1, t2)]) of
              SOME s => [s]
            | NONE => []
          val u2 =
            case Unify.unifyList (sig0, [(s1, t2), (t1, s2)]) of
              SOME s => [s]
            | NONE => []
        in
          u1 @ u2
        end
    | _ => []

  fun verifyRefutation (inputClauses : clause_set,
                        {sign, steps} : refutation_proof) : bool =
    let
      val nSteps = Vector.length steps
      val inputs = #clauses inputClauses

      fun checkPairWithSub (lits1 : literal list, lits2 : literal list,
                            checkFn : literal list * literal list -> bool) : bool =
        let
          val l1Prep = prepareBinaryLits (lits1, lits2)
        in
          if checkFn (l1Prep, lits2) then true
          else if not (varsDisjoint (varsOfLits lits1, varsOfLits lits2)) then
            checkFn (lits1, lits2)
          else false
        end

      fun checkStep (verified : clause IntMap.map, {clause, why} : proof_step) : bool =
        let
          val () = validateClause ("Fol.verifyRefutation", sign, clause)
          val derivedLits = #literals clause
        in
          case why of
            JInput _ =>
              List.exists (fn ic => isVariantLits (#literals ic, derivedLits)) inputs
          | JResolution (id1, idx1, id2, idx2, subst) =>
              if not (substWellSorted (sign, subst)) then false
              else
                (case (IntMap.find (verified, id1), IntMap.find (verified, id2)) of
                   (SOME c1, SOME c2) =>
                     checkPairWithSub
                       (#literals c1, #literals c2,
                        fn (ls1, ls2) =>
                          case (nthOpt (ls1, idx1), nthOpt (ls2, idx2)) of
                            (SOME lit1, SOME lit2) =>
                              if #positive lit1 = #positive lit2 then false
                              else
                                let
                                  val a1 = applySubstAtom (subst, #atom lit1)
                                  val a2 = applySubstAtom (subst, #atom lit2)
                                in
                                  if not (equalAtomSym (a1, a2)) then false
                                  else
                                    let
                                      val rest1 = applySubstLits (subst, removeAt (ls1, idx1))
                                      val rest2 = applySubstLits (subst, removeAt (ls2, idx2))
                                    in
                                      isVariantLits (rest1 @ rest2, derivedLits)
                                    end
                                end
                          | _ => false)
                 | _ => false)
          | JFactor (cid, idx1, idx2, subst) =>
              if idx1 = idx2 orelse not (substWellSorted (sign, subst)) then false
              else
                (case IntMap.find (verified, cid) of
                   NONE => false
                 | SOME c =>
                     let
                       val ls = #literals c
                     in
                       case (nthOpt (ls, idx1), nthOpt (ls, idx2)) of
                         (SOME lit1, SOME lit2) =>
                           if #positive lit1 <> #positive lit2 then false
                           else
                             let
                               val a1 = applySubstAtom (subst, #atom lit1)
                               val a2 = applySubstAtom (subst, #atom lit2)
                             in
                               if not (equalAtomSym (a1, a2)) then false
                               else
                                 let
                                   val expected = applySubstLits (subst, removeAt (ls, idx2))
                                 in
                                   isVariantLits (expected, derivedLits)
                                 end
                             end
                       | _ => false
                     end)
          | JEqResolution (cid, idx, subst) =>
              if not (substWellSorted (sign, subst)) then false
              else
                (case IntMap.find (verified, cid) of
                   NONE => false
                 | SOME c =>
                     let
                       val ls = #literals c
                     in
                       case nthOpt (ls, idx) of
                         SOME {positive = false, atom = Eq (s, t)} =>
                           let
                             val s' = Term.applySubst (subst, s)
                             val t' = Term.applySubst (subst, t)
                           in
                             if not (Term.equal (s', t')) then false
                             else
                               let
                                 val expected = applySubstLits (subst, removeAt (ls, idx))
                               in
                                 isVariantLits (expected, derivedLits)
                               end
                           end
                       | _ => false
                     end)
          | JEqFactor (cid, idx1, idx2, subst) =>
              if idx1 = idx2 orelse not (substWellSorted (sign, subst)) then false
              else
                (case IntMap.find (verified, cid) of
                   NONE => false
                 | SOME c =>
                     let
                       val ls = #literals c
                     in
                       case (nthOpt (ls, idx1), nthOpt (ls, idx2)) of
                         (SOME {positive = true, atom = Eq (s1, t1)},
                          SOME {positive = true, atom = Eq (s2, t2)}) =>
                           let
                             val rest = applySubstLits (subst, removeAt (ls, idx1))
                             fun tryOrient (a1, b1, a2, b2) =
                               let
                                 val sa1 = Term.applySubst (subst, a1)
                                 val sa2 = Term.applySubst (subst, a2)
                               in
                                 if not (Term.equal (sa1, sa2)) then false
                                 else
                                   let
                                     val neqLit =
                                       {positive = false,
                                        atom = Eq (Term.applySubst (subst, b1),
                                                   Term.applySubst (subst, b2))}
                                   in
                                     isVariantLits (neqLit :: rest, derivedLits)
                                   end
                               end
                           in
                             tryOrient (s1, t1, s2, t2)
                             orelse tryOrient (s1, t1, t2, s2)
                             orelse tryOrient (t1, s1, s2, t2)
                             orelse tryOrient (t1, s1, t2, s2)
                           end
                       | _ => false
                     end)
          | JSuperposition {fromId, fromLit, fromLtr, intoId, intoLit, pos, subst} =>
              if not (substWellSorted (sign, subst)) then false
              else
                (case (IntMap.find (verified, fromId), IntMap.find (verified, intoId)) of
                   (SOME cFrom, SOME cInto) =>
                     checkPairWithSub
                       (#literals cFrom, #literals cInto,
                        fn (lsFrom, lsInto) =>
                          case (nthOpt (lsFrom, fromLit), nthOpt (lsInto, intoLit)) of
                            (SOME {positive = true, atom = Eq (l0, r0)}, SOME tgtLit) =>
                              let
                                val (l, r) = if fromLtr then (l0, r0) else (r0, l0)
                              in
                                case atomSubtermAt (#atom tgtLit, pos) of
                                  NONE => false
                                | SOME u =>
                                    let
                                      val sl = Term.applySubst (subst, l)
                                      val su = Term.applySubst (subst, u)
                                    in
                                      if not (Term.equal (sl, su)) then false
                                      else
                                        case atomReplaceAt (#atom tgtLit, pos, r) of
                                          NONE => false
                                        | SOME newAtom =>
                                            let
                                              val newLit =
                                                applySubstLit (subst, {positive = #positive tgtLit, atom = newAtom})
                                              val restFrom = applySubstLits (subst, removeAt (lsFrom, fromLit))
                                              val restInto = applySubstLits (subst, removeAt (lsInto, intoLit))
                                            in
                                              isVariantLits (restFrom @ (newLit :: restInto), derivedLits)
                                            end
                                    end
                              end
                          | _ => false)
                 | _ => false)
          | JDemodulate (targetId, unitId, pos, subst) =>
              if not (substWellSorted (sign, subst)) then false
              else
                (case (pos,
                       IntMap.find (verified, targetId),
                       IntMap.find (verified, unitId)) of
                   (litIdx :: atomPos, SOME cTgt, SOME {literals = [{positive = true, atom = Eq (l0, r0)}], ...}) =>
                     let
                       val tgtLits = #literals cTgt
                       fun checkDir (l, r) =
                         case nthOpt (tgtLits, litIdx) of
                           NONE => false
                         | SOME tgtLit =>
                             (case atomSubtermAt (#atom tgtLit, atomPos) of
                                NONE => false
                              | SOME u =>
                                  let
                                    val sl = Term.applySubst (subst, l)
                                  in
                                    if not (Term.equal (sl, u)) then false
                                    else
                                      let
                                        val sr = Term.applySubst (subst, r)
                                      in
                                        case atomReplaceAt (#atom tgtLit, atomPos, sr) of
                                          NONE => false
                                        | SOME newAtom =>
                                            let
                                              val newLit = {positive = #positive tgtLit, atom = newAtom}
                                            in
                                              case replaceListAt (tgtLits, litIdx, newLit) of
                                                NONE => false
                                              | SOME newLits => isVariantLits (newLits, derivedLits)
                                            end
                                      end
                                  end)
                     in
                       checkDir (l0, r0) orelse checkDir (r0, l0)
                     end
                 | _ => false)
        end
        handle Signature.LogicError _ => false

      fun walk (i : int, verified : clause IntMap.map) : bool =
        if i >= nSteps then
          let
            val lastStep = Vector.sub (steps, nSteps - 1)
          in
            null (#literals (#clause lastStep))
          end
        else
          let
            val step = Vector.sub (steps, i)
            val cid = #id (#clause step)
          in
            if IntMap.member (verified, cid) then false
            else if not (checkStep (verified, step)) then false
            else walk (i + 1, IntMap.insert (verified, cid, #clause step))
          end
    in
      if nSteps = 0 then false
      else walk (0, IntMap.empty)
    end

  (* ---- Section 7: Given-Clause Prover (Pure / Ordered / Superposition) ---- *)

  type active_clause = {
    clause : clause,
    weight : int,
    selected : int option,
    eligible : int list,
    hasPosEq : bool
  }

  type demod_rule = {
    clauseId : int,
    lhs : Term.t,
    rhs : Term.t
  }

  fun parentIdsOf (why : justification) : int list =
    case why of
      JInput _ => []
    | JResolution (a, _, b, _, _) => if a = b then [a] else [a, b]
    | JFactor (a, _, _, _) => [a]
    | JSuperposition {fromId, intoId, ...} =>
        if fromId = intoId then [fromId] else [fromId, intoId]
    | JEqResolution (a, _, _) => [a]
    | JEqFactor (a, _, _, _) => [a]
    | JDemodulate (a, b, _, _) => if a = b then [a] else [a, b]

  fun remapJustification (idMap : int IntMap.map, why : justification) : justification =
    let
      fun lk i =
        case IntMap.find (idMap, i) of
          SOME j => j
        | NONE => i
    in
      case why of
        JInput s => JInput s
      | JResolution (a, la, b, lb, sub) => JResolution (lk a, la, lk b, lb, sub)
      | JFactor (a, l1, l2, sub) => JFactor (lk a, l1, l2, sub)
      | JSuperposition {fromId, fromLit, fromLtr, intoId, intoLit, pos, subst} =>
          JSuperposition {
            fromId = lk fromId,
            fromLit = fromLit,
            fromLtr = fromLtr,
            intoId = lk intoId,
            intoLit = intoLit,
            pos = pos,
            subst = subst
          }
      | JEqResolution (a, l, sub) => JEqResolution (lk a, l, sub)
      | JEqFactor (a, l1, l2, sub) => JEqFactor (lk a, l1, l2, sub)
      | JDemodulate (a, b, p, sub) => JDemodulate (lk a, lk b, p, sub)
    end

  fun extractProof (sig0 : Signature.t,
                    history : proof_step IntMap.map,
                    emptyId : int) : refutation_proof =
    let
      val visited : IntSet.set ref = ref IntSet.empty
      val revOrder : proof_step list ref = ref ([] : proof_step list)

      fun dfs (cid : int) : unit =
        if IntSet.member (!visited, cid) then ()
        else
          (visited := IntSet.add (!visited, cid);
           case IntMap.find (history, cid) of
             NONE => ()
           | SOME step =>
               (List.app dfs (parentIdsOf (#why step));
                revOrder := step :: !revOrder))

      val () = dfs emptyId
      val ordered = List.rev (!revOrder)

      fun renumber ([], _, idMap, revSteps) = Vector.fromList (List.rev revSteps)
        | renumber ({clause, why} :: rest, newId, idMap, revSteps) =
            let
              val idMap' = IntMap.insert (idMap, #id clause, newId)
              val step' : proof_step = {
                clause = {id = newId, literals = #literals clause},
                why = remapJustification (idMap, why)
              }
            in
              renumber (rest, newId + 1, idMap', step' :: revSteps)
            end
    in
      {sign = sig0, steps = renumber (ordered, 0, IntMap.empty, [])}
    end

  exception FoundEmpty of int
  exception HitBudget of string
  exception FoundSubsumer

  fun prove (bdg : prover_budget)
            {mode : prover_mode,
             order : TermOrder.order_spec,
             clauses : clause_set} : prove_result =
    let
      val () = validateBudget bdg
      val sig0 = #sign clauses
      val () = List.app (fn c => validateClause ("Fol.prove", sig0, c)) (#clauses clauses)
      val cord = compileOrder (sig0, order)

      val maxGiven = #maxGivenClauses bdg
      val maxClauses = #maxClauses bdg
      val maxLits = #maxClauseLiterals bdg
      val maxNodes = Int.min (#maxTermNodes bdg, Term.maxTermNodes)

      val historyRef : proof_step IntMap.map ref = ref IntMap.empty
      val nextIdRef : int ref = ref 0
      val nextVarRef : int ref = ref 1
      val keptCountRef : int ref = ref 0
      val processedRef : int ref = ref 0
      val droppedForLimitRef : bool ref = ref false

      val activeRef : active_clause IntMap.map ref = ref IntMap.empty
      val passiveByWeightRef : active_clause IntPairMap.map ref = ref IntPairMap.empty
      val passiveByAgeRef : active_clause IntMap.map ref = ref IntMap.empty
      val demodsRef : demod_rule list ref = ref ([] : demod_rule list)

      fun recordStep (lits : literal list, why : justification) : clause =
        let
          val cid = !nextIdRef
          val () = nextIdRef := cid + 1
          val cl : clause = {id = cid, literals = lits}
          val () = historyRef := IntMap.insert (!historyRef, cid, {clause = cl, why = why})
        in
          if null lits then raise FoundEmpty cid
          else cl
        end

      fun freshRenaming (lits : literal list) : Term.subst =
        let
          val vs = varsOfLits lits
          val pairs =
            List.map
              (fn v =>
                 let
                   val idx = !nextVarRef
                   val () = nextVarRef := idx + 1
                 in
                   (v, Term.Var {name = #name v, index = idx, sort = #sort v})
                 end)
              vs
        in
          Term.substFromList pairs
        end

      fun classifyClause (cl : clause) : active_clause =
        let
          val ls = #literals cl
          val (sel, elig) =
            case mode of
              PureBinaryResolution =>
                (NONE, List.tabulate (List.length ls, fn i => i))
            | OrderedResolution =>
                (case selectNegativeLit (cord, ls) of
                   SOME idx => (SOME idx, [idx])
                 | NONE => (NONE, maximalLitIndices (cord, ls)))
            | Superposition =>
                (case selectNegativeLit (cord, ls) of
                   SOME idx => (SOME idx, [idx])
                 | NONE => (NONE, maximalLitIndices (cord, ls)))
          val hasPosEq =
            case sel of
              SOME _ => false
            | NONE =>
                List.exists
                  (fn idx =>
                     case nthOpt (ls, idx) of
                       SOME {positive = true, atom = Eq _} => true
                     | _ => false)
                  elig
        in
          {clause = cl,
           weight = clauseWeight ls,
           selected = sel,
           eligible = elig,
           hasPosEq = hasPosEq}
        end

      fun passiveInsert (ac : active_clause) : unit =
        let
          val cid = #id (#clause ac)
          val w = #weight ac
        in
          passiveByWeightRef := IntPairMap.insert (!passiveByWeightRef, (w, cid), ac);
          passiveByAgeRef := IntMap.insert (!passiveByAgeRef, cid, ac)
        end

      fun passiveDelete (ac : active_clause) : unit =
        let
          val cid = #id (#clause ac)
          val w = #weight ac
        in
          passiveByWeightRef := IntPairMap.remove (!passiveByWeightRef, (w, cid));
          passiveByAgeRef := IntMap.remove (!passiveByAgeRef, cid)
        end

      fun popGiven (pickNum : int) : active_clause option =
        if pickNum mod 5 = 4 then
          (case IntMap.minView (!passiveByAgeRef) of
             NONE => NONE
           | SOME ((cid, ac), ageRest) =>
               (passiveByAgeRef := ageRest;
                passiveByWeightRef := IntPairMap.remove (!passiveByWeightRef, (#weight ac, cid));
                SOME ac))
        else
          (case IntPairMap.minView (!passiveByWeightRef) of
             NONE => NONE
           | SOME (((_, cid), ac), wRest) =>
               (passiveByWeightRef := wRest;
                passiveByAgeRef := IntMap.remove (!passiveByAgeRef, cid);
                SOME ac))

      (* One step of unit demodulation on a clause using active oriented demodulators. *)
      fun demodOneStep (cl : clause, rules : demod_rule list) : clause option =
        let
          val cid = #id cl
          val lits = #literals cl

          fun tryAtom (litIdx : int, lit : literal, rule : demod_rule) : clause option =
            let
              fun tryTerm (argIdx : int, tm : Term.t) : clause option =
                let
                  val positions = Term.nonVarPositions tm
                  fun goPos [] = NONE
                    | goPos (tp :: tps) =
                        let
                          val subTm = Term.subtermAt (tm, tp)
                        in
                          case Unify.matchTerm (sig0, #lhs rule, subTm) of
                            NONE => goPos tps
                          | SOME mSub =>
                              let
                                val repl = Term.applySubst (mSub, #rhs rule)
                                val atomPos = argIdx :: tp
                              in
                                case atomReplaceAt (#atom lit, atomPos, repl) of
                                  NONE => goPos tps
                                | SOME newAtom =>
                                    let
                                      val newLit = {positive = #positive lit, atom = newAtom}
                                    in
                                      case replaceListAt (lits, litIdx, newLit) of
                                        NONE => goPos tps
                                      | SOME newLitsRaw =>
                                          let
                                            val newLits = dedupLits newLitsRaw
                                          in
                                            if litsTermNodes newLits > maxNodes then
                                              (droppedForLimitRef := true; NONE)
                                            else
                                              SOME (recordStep
                                                (newLits,
                                                 JDemodulate (cid, #clauseId rule,
                                                              litIdx :: atomPos, mSub)))
                                          end
                                    end
                              end
                              handle Signature.LogicError _ =>
                                (droppedForLimitRef := true; NONE)
                        end
                in
                  goPos positions
                end
            in
              case #atom lit of
                Pred (_, args) =>
                  let
                    fun goArgs ([], _) = NONE
                      | goArgs (a :: rest, ai) =
                          (case tryTerm (ai, a) of
                             SOME c' => SOME c'
                           | NONE => goArgs (rest, ai + 1))
                  in
                    goArgs (args, 0)
                  end
              | Eq (lhs, rhs) =>
                  (case tryTerm (0, lhs) of
                     SOME c' => SOME c'
                   | NONE => tryTerm (1, rhs))
            end

          fun tryRules (_, _, []) = NONE
            | tryRules (li, lit, r :: rs) =
                if #clauseId r = cid then tryRules (li, lit, rs)
                else
                  (case tryAtom (li, lit, r) of
                     SOME c' => SOME c'
                   | NONE => tryRules (li, lit, rs))

          fun goLits ([], _) = NONE
            | goLits (lit :: rest, li) =
                (case tryRules (li, lit, rules) of
                   SOME c' => SOME c'
                 | NONE => goLits (rest, li + 1))
        in
          goLits (lits, 0)
        end

      fun forwardDemodulate (cl : clause) : clause =
        if mode <> Superposition orelse null (!demodsRef) then cl
        else
          let
            fun loop (cur : clause, stepsLeft : int) : clause =
              if stepsLeft <= 0 then cur
              else
                case demodOneStep (cur, !demodsRef) of
                  NONE => cur
                | SOME nxt => loop (nxt, stepsLeft - 1)
          in
            loop (cl, 200)
          end

      (* Eagerly eliminate trivial `t != t` literals via explicit JEqResolution steps. *)
      fun simplifyTrivialNeq (cl : clause) : clause =
        if mode <> Superposition then cl
        else
          let
            fun findTriv ([], _) = NONE
              | findTriv ({positive = false, atom = Eq (s, t)} :: rest, i) =
                  if Term.equal (s, t) then SOME i else findTriv (rest, i + 1)
              | findTriv (_ :: rest, i) = findTriv (rest, i + 1)

            fun loop (cur : clause) : clause =
              case findTriv (#literals cur, 0) of
                NONE => cur
              | SOME idx =>
                  let
                    val newLits = dedupLits (removeAt (#literals cur, idx))
                    val nxt = recordStep (newLits, JEqResolution (#id cur, idx, Term.emptySubst))
                  in
                    loop nxt
                  end
          in
            loop cl
          end

      fun isSubsumedByExisting (lits : literal list) : bool =
        let
          val checkSub =
            case mode of
              PureBinaryResolution =>
                (fn existing => isVariantLits (#literals (#clause existing), lits))
            | OrderedResolution =>
                (fn existing => subsumesLits (sig0, #literals (#clause existing), lits))
            | Superposition =>
                (fn existing => subsumesLits (sig0, #literals (#clause existing), lits))

          fun existsInMap m =
            (IntMap.app (fn v => if checkSub v then raise FoundSubsumer else ()) m; false)
            handle FoundSubsumer => true
        in
          existsInMap (!activeRef) orelse existsInMap (!passiveByAgeRef)
        end

      fun admitDerived (litsRaw : literal list, why : justification) : unit =
        let
          val lits = dedupLits litsRaw
          val nLits = List.length lits
          val nodes = litsTermNodes lits
          val depth = litsMaxDepth lits
        in
          if nLits = 0 then
            ignore (recordStep ([], why))
          else if nLits > maxLits orelse nodes > maxNodes orelse depth > 64 then
            droppedForLimitRef := true
          else if isTautology (mode = Superposition, lits) then
            ()
          else
            let
              val cl0 = recordStep (lits, why)
              val cl1 = forwardDemodulate cl0
              val cl2 = simplifyTrivialNeq cl1
              val lits2 = #literals cl2
            in
              if isTautology (mode = Superposition, lits2) then ()
              else if List.length lits2 > maxLits orelse litsTermNodes lits2 > maxNodes then
                droppedForLimitRef := true
              else if isSubsumedByExisting lits2 then
                ()
              else
                let
                  val kept = !keptCountRef + 1
                  val () =
                    if kept > maxClauses then
                      raise HitBudget "maxClauses budget exhausted"
                    else
                      keptCountRef := kept
                  val ac = classifyClause cl2
                in
                  passiveInsert ac
                end
            end
        end

      (* ---- Inference Generators ---- *)

      fun runBinaryResolution (ac1 : active_clause, ac2 : active_clause) : unit =
        let
          val c1 = #clause ac1
          val c2 = #clause ac2
          val ls1Orig = #literals c1
          val ls2 = #literals c2
          val ls1 = prepareBinaryLits (ls1Orig, ls2)

          fun isEligible1 (idx1 : int, lit1 : literal) =
            case mode of
              PureBinaryResolution => true
            | _ =>
                (case #selected ac1 of
                   SOME s => s = idx1
                 | NONE => #positive lit1 andalso List.exists (fn e => e = idx1) (#eligible ac1))

          fun isEligible2 (idx2 : int, lit2 : literal) =
            case mode of
              PureBinaryResolution => true
            | _ =>
                (case #selected ac2 of
                   SOME s => s = idx2
                 | NONE => #positive lit2 andalso List.exists (fn e => e = idx2) (#eligible ac2))

          fun checkPostMax (mgu : Term.subst, selOpt : int option,
                            lits : literal list, litIdx : int) : bool =
            case (mode, selOpt) of
              (PureBinaryResolution, _) => true
            | (_, SOME _) => true
            | (_, NONE) =>
                let
                  val instLits = applySubstLits (mgu, lits)
                in
                  case nthOpt (instLits, litIdx) of
                    NONE => false
                  | SOME instLit =>
                      let
                        fun dominated ([], _) = false
                          | dominated (lj :: rest, j) =
                              (j <> litIdx andalso litGt (cord, lj, instLit))
                              orelse dominated (rest, j + 1)
                      in
                        not (dominated (instLits, 0))
                      end
                end

          fun tryPair (idx1 : int, idx2 : int) : unit =
            case (nthOpt (ls1, idx1), nthOpt (ls2, idx2)) of
              (SOME lit1, SOME lit2) =>
                if #positive lit1 = #positive lit2 then ()
                else if not (isEligible1 (idx1, lit1) andalso isEligible2 (idx2, lit2)) then ()
                else
                  let
                    val mgus =
                      (unifyAtoms (sig0, #atom lit1, #atom lit2)
                       handle Signature.LogicError _ => (droppedForLimitRef := true; []))
                  in
                    List.app
                      (fn mgu =>
                         if checkPostMax (mgu, #selected ac1, ls1, idx1)
                            andalso checkPostMax (mgu, #selected ac2, ls2, idx2) then
                           let
                             val rawRest =
                               applySubstLits (mgu, removeAt (ls1, idx1))
                               @ applySubstLits (mgu, removeAt (ls2, idx2))
                             val rho = freshRenaming rawRest
                             val sub' = Term.composeSubst (rho, mgu)
                             val derived = applySubstLits (rho, rawRest)
                           in
                             admitDerived (derived, JResolution (#id c1, idx1, #id c2, idx2, sub'))
                           end
                           handle Signature.LogicError _ => droppedForLimitRef := true
                         else ())
                      mgus
                  end
            | _ => ()
        in
          List.app
            (fn i1 => List.app (fn i2 => tryPair (i1, i2)) (#eligible ac2))
            (#eligible ac1)
        end

      fun runFactoring (ac : active_clause) : unit =
        let
          val c = #clause ac
          val ls = #literals c
          val n = List.length ls

          fun tryIdx1 (i1 : int) : unit =
            case nthOpt (ls, i1) of
              NONE => ()
            | SOME lit1 =>
                let
                  val allow =
                    case mode of
                      PureBinaryResolution => true
                    | _ =>
                        (case #selected ac of
                           SOME _ => false
                         | NONE => #positive lit1)
                in
                  if not allow then ()
                  else
                    let
                      fun loop2 i2 =
                        if i2 >= n then ()
                        else
                          (if i2 <> i1 then
                             case nthOpt (ls, i2) of
                               SOME lit2 =>
                                 if #positive lit1 = #positive lit2 then
                                   let
                                     val mgus =
                                       (unifyAtoms (sig0, #atom lit1, #atom lit2)
                                        handle Signature.LogicError _ =>
                                          (droppedForLimitRef := true; []))
                                   in
                                     List.app
                                       (fn mgu =>
                                          let
                                            val raw = applySubstLits (mgu, removeAt (ls, i2))
                                            val rho = freshRenaming raw
                                            val sub' = Term.composeSubst (rho, mgu)
                                            val derived = applySubstLits (rho, raw)
                                          in
                                            admitDerived (derived, JFactor (#id c, i1, i2, sub'))
                                          end
                                          handle Signature.LogicError _ => droppedForLimitRef := true)
                                       mgus
                                   end
                                 else ()
                             | NONE => ()
                           else ();
                           loop2 (i2 + 1))
                    in
                      loop2 (if mode = PureBinaryResolution then i1 + 1 else 0)
                    end
                end
        in
          List.app tryIdx1 (#eligible ac)
        end

      fun runEqResolution (ac : active_clause) : unit =
        if mode <> Superposition then ()
        else
          let
            val c = #clause ac
            val ls = #literals c
          in
            List.app
              (fn idx =>
                 case nthOpt (ls, idx) of
                   SOME {positive = false, atom = Eq (s, t)} =>
                     (case (Unify.unify (sig0, s, t)
                            handle Signature.LogicError _ => (droppedForLimitRef := true; NONE)) of
                        NONE => ()
                      | SOME mgu =>
                          let
                            val raw = applySubstLits (mgu, removeAt (ls, idx))
                            val rho = freshRenaming raw
                            val sub' = Term.composeSubst (rho, mgu)
                            val derived = applySubstLits (rho, raw)
                          in
                            admitDerived (derived, JEqResolution (#id c, idx, sub'))
                          end
                          handle Signature.LogicError _ => droppedForLimitRef := true)
                 | _ => ())
              (#eligible ac)
          end

      fun runEqFactoring (ac : active_clause) : unit =
        if mode <> Superposition orelse Option.isSome (#selected ac) then ()
        else
          let
            val c = #clause ac
            val ls = #literals c
            val n = List.length ls
          in
            List.app
              (fn idx1 =>
                 case nthOpt (ls, idx1) of
                   SOME {positive = true, atom = Eq (s1, t1)} =>
                     let
                       fun loop2 idx2 =
                         if idx2 >= n then ()
                         else
                           (if idx2 <> idx1 then
                              case nthOpt (ls, idx2) of
                                SOME {positive = true, atom = Eq (s2, t2)} =>
                                  let
                                    fun tryPair (a1, b1, a2, b2) =
                                      if termGt (cord, b1, a1) orelse termGt (cord, b2, a2) then ()
                                      else
                                        case (Unify.unify (sig0, a1, a2)
                                              handle Signature.LogicError _ =>
                                                (droppedForLimitRef := true; NONE)) of
                                          NONE => ()
                                        | SOME mgu =>
                                            let
                                              val sa1 = Term.applySubst (mgu, a1)
                                              val sb1 = Term.applySubst (mgu, b1)
                                            in
                                              if termGt (cord, sb1, sa1) then ()
                                              else
                                                let
                                                  val neq =
                                                    {positive = false,
                                                     atom = Eq (sb1, Term.applySubst (mgu, b2))}
                                                  val raw = neq :: applySubstLits (mgu, removeAt (ls, idx1))
                                                  val rho = freshRenaming raw
                                                  val sub' = Term.composeSubst (rho, mgu)
                                                  val derived = applySubstLits (rho, raw)
                                                in
                                                  admitDerived (derived, JEqFactor (#id c, idx1, idx2, sub'))
                                                end
                                            end
                                            handle Signature.LogicError _ =>
                                              droppedForLimitRef := true
                                  in
                                    tryPair (s1, t1, s2, t2);
                                    tryPair (s1, t1, t2, s2);
                                    tryPair (t1, s1, s2, t2);
                                    tryPair (t1, s1, t2, s2)
                                  end
                              | _ => ()
                            else ();
                            loop2 (idx2 + 1))
                     in
                       loop2 0
                     end
                 | _ => ())
              (#eligible ac)
          end

      fun runSuperposition (fromAc : active_clause, intoAc : active_clause) : unit =
        if mode <> Superposition orelse not (#hasPosEq fromAc) then ()
        else
          let
            val cFrom = #clause fromAc
            val cInto = #clause intoAc
            val lsFrom = prepareBinaryLits (#literals cFrom, #literals cInto)
            val lsInto = #literals cInto

            fun checkMaxAfter (mgu : Term.subst, selOpt : int option,
                               lits : literal list, litIdx : int) : bool =
              case selOpt of
                SOME _ => true
              | NONE =>
                  let
                    val instLits = applySubstLits (mgu, lits)
                  in
                    case nthOpt (instLits, litIdx) of
                      NONE => false
                    | SOME instLit =>
                        let
                          fun dom ([], _) = false
                            | dom (lj :: rest, j) =
                                (j <> litIdx andalso litGt (cord, lj, instLit))
                                orelse dom (rest, j + 1)
                        in
                          not (dom (instLits, 0))
                        end
                  end

            fun superposeDir (fromLitIdx : int, fromLtr : bool, l : Term.t, r : Term.t) : unit =
              if Term.equal (l, r) orelse termGt (cord, r, l) then ()
              else
                let
                  fun intoLitFn (intoLitIdx : int) : unit =
                    case nthOpt (lsInto, intoLitIdx) of
                      NONE => ()
                    | SOME tgtLit =>
                        let
                          fun intoArg (argIdx : int, argTm : Term.t, otherSide : Term.t option) : unit =
                            let
                              val skipArg =
                                case otherSide of
                                  SOME other => termGt (cord, other, argTm)
                                | NONE => false
                            in
                              if skipArg then ()
                              else
                                List.app
                                  (fn termPos =>
                                     let
                                       val u = Term.subtermAt (argTm, termPos)
                                       val pos = argIdx :: termPos
                                     in
                                       case (Unify.unify (sig0, l, u)
                                             handle Signature.LogicError _ =>
                                               (droppedForLimitRef := true; NONE)) of
                                         NONE => ()
                                       | SOME mgu =>
                                           let
                                             val sl = Term.applySubst (mgu, l)
                                             val sr = Term.applySubst (mgu, r)
                                             val sideOk =
                                               not (Term.equal (sl, sr))
                                               andalso not (termGt (cord, sr, sl))
                                               andalso
                                               (case otherSide of
                                                  NONE => true
                                                | SOME other =>
                                                    not (termGt (cord,
                                                                 Term.applySubst (mgu, other),
                                                                 Term.applySubst (mgu, argTm))))
                                           in
                                             if sideOk
                                                andalso checkMaxAfter (mgu, NONE, lsFrom, fromLitIdx)
                                                andalso checkMaxAfter (mgu, #selected intoAc, lsInto, intoLitIdx) then
                                               (case atomReplaceAt (#atom tgtLit, pos, r) of
                                                  NONE => ()
                                                | SOME newAtom =>
                                                    let
                                                      val newLit =
                                                        applySubstLit (mgu, {positive = #positive tgtLit, atom = newAtom})
                                                      val restFrom = applySubstLits (mgu, removeAt (lsFrom, fromLitIdx))
                                                      val restInto = applySubstLits (mgu, removeAt (lsInto, intoLitIdx))
                                                      val raw = restFrom @ (newLit :: restInto)
                                                      val rho = freshRenaming raw
                                                      val sub' = Term.composeSubst (rho, mgu)
                                                      val derived = applySubstLits (rho, raw)
                                                    in
                                                      admitDerived
                                                        (derived,
                                                         JSuperposition {
                                                           fromId = #id cFrom,
                                                           fromLit = fromLitIdx,
                                                           fromLtr = fromLtr,
                                                           intoId = #id cInto,
                                                           intoLit = intoLitIdx,
                                                           pos = pos,
                                                           subst = sub'
                                                         })
                                                    end)
                                             else ()
                                           end
                                           handle Signature.LogicError _ =>
                                             droppedForLimitRef := true
                                     end)
                                  (Term.nonVarPositions argTm)
                            end
                        in
                          case #atom tgtLit of
                            Pred (_, args) =>
                              let
                                fun go ([], _) = ()
                                  | go (a :: rest, ai) = (intoArg (ai, a, NONE); go (rest, ai + 1))
                              in
                                go (args, 0)
                              end
                          | Eq (lhs, rhs) =>
                              (intoArg (0, lhs, SOME rhs);
                               intoArg (1, rhs, SOME lhs))
                        end
                in
                  List.app intoLitFn (#eligible intoAc)
                end
          in
            List.app
              (fn fromLitIdx =>
                 case nthOpt (lsFrom, fromLitIdx) of
                   SOME {positive = true, atom = Eq (l, r)} =>
                     (superposeDir (fromLitIdx, true, l, r);
                      if not (Term.equal (l, r)) then superposeDir (fromLitIdx, false, r, l)
                      else ())
                 | _ => ())
              (#eligible fromAc)
          end

      fun backwardSubsumption (given : active_clause) : unit =
        if mode = PureBinaryResolution then ()
        else
          let
            val gId = #id (#clause given)
            val gLits = #literals (#clause given)
            val activeList = IntMap.values (!activeRef)
            val () =
              List.app
                (fn ac =>
                   let
                     val aid = #id (#clause ac)
                   in
                     if aid <> gId andalso subsumesLits (sig0, gLits, #literals (#clause ac)) then
                       (activeRef := IntMap.remove (!activeRef, aid);
                        demodsRef := List.filter (fn d => #clauseId d <> aid) (!demodsRef))
                     else ()
                   end)
                activeList
            val passiveList = IntMap.values (!passiveByAgeRef)
            val () =
              List.app
                (fn pc =>
                   if subsumesLits (sig0, gLits, #literals (#clause pc)) then
                     passiveDelete pc
                   else ())
                passiveList
          in
            ()
          end

      fun registerDemodulatorAndBackwardSimplify (given : active_clause) : unit =
        if mode <> Superposition then ()
        else
          case #literals (#clause given) of
            [{positive = true, atom = Eq (lhs, rhs)}] =>
              let
                val ruleOpt =
                  if termGt (cord, lhs, rhs) then
                    SOME {clauseId = #id (#clause given), lhs = lhs, rhs = rhs}
                  else if termGt (cord, rhs, lhs) then
                    SOME {clauseId = #id (#clause given), lhs = rhs, rhs = lhs}
                  else NONE
              in
                case ruleOpt of
                  NONE => ()
                | SOME rule =>
                    let
                      val () = demodsRef := rule :: !demodsRef
                      val activeList = IntMap.values (!activeRef)
                    in
                      List.app
                        (fn ac =>
                           let
                             val aid = #id (#clause ac)
                           in
                             if aid = #clauseId rule then ()
                             else
                               case demodOneStep (#clause ac, [rule]) of
                                 NONE => ()
                               | SOME simplified0 =>
                                   (activeRef := IntMap.remove (!activeRef, aid);
                                    demodsRef := List.filter (fn d => #clauseId d <> aid) (!demodsRef);
                                    let
                                      val s1 = forwardDemodulate simplified0
                                      val s2 = simplifyTrivialNeq s1
                                      val ls2 = #literals s2
                                    in
                                      if isTautology (true, ls2) then ()
                                      else if List.length ls2 > maxLits orelse litsTermNodes ls2 > maxNodes then
                                        droppedForLimitRef := true
                                      else if isSubsumedByExisting ls2 then ()
                                      else passiveInsert (classifyClause s2)
                                    end)
                           end)
                        activeList
                    end
              end
          | _ => ()

      (* ---- Main Saturation Loop ---- *)

      fun runSearch () : prove_result =
        let
          (* Seed Passive from input clauses with disjoint fresh variables. *)
          val () =
            List.app
              (fn ic =>
                 let
                   val lits0 = dedupLits (#literals ic)
                   val rho = freshRenaming lits0
                   val lits1 = applySubstLits (rho, lits0)
                   val nm = "c" ^ Int.toString (#id ic)
                 in
                   admitDerived (lits1, JInput nm)
                 end)
              (#clauses clauses)

          fun loop (pickNum : int) : prove_result =
            case popGiven pickNum of
              NONE =>
                if !droppedForLimitRef then
                  BudgetExhausted {
                    processedCount = !processedRef,
                    reason = "clause literal or term node limit exceeded"
                  }
                else
                  Saturated {
                    sign = sig0,
                    clauses = List.map #clause (IntMap.values (!activeRef))
                  }
            | SOME given =>
                let
                  val done = !processedRef
                in
                  if done >= maxGiven then
                    BudgetExhausted {
                      processedCount = done,
                      reason = "maxGivenClauses budget exhausted"
                    }
                  else
                    let
                      val () = processedRef := done + 1
                      (* Re-simplify given clause against any newer demodulators. *)
                      val gCl0 = forwardDemodulate (#clause given)
                      val gCl1 = simplifyTrivialNeq gCl0
                      val gLits = #literals gCl1
                    in
                      if isTautology (mode = Superposition, gLits) then
                        loop (pickNum + 1)
                      else if List.length gLits > maxLits orelse litsTermNodes gLits > maxNodes then
                        (droppedForLimitRef := true; loop (pickNum + 1))
                      else if #id gCl1 <> #id (#clause given) andalso isSubsumedByExisting gLits then
                        loop (pickNum + 1)
                      else
                        let
                          val given' =
                            if #id gCl1 = #id (#clause given) then given
                            else classifyClause gCl1
                          val () = backwardSubsumption given'
                          val () = activeRef := IntMap.insert (!activeRef, #id (#clause given'), given')
                          val () = registerDemodulatorAndBackwardSimplify given'

                          (* Generate inferences with Active (including self). *)
                          val () = runEqResolution given'
                          val () = runFactoring given'
                          val () = runEqFactoring given'
                          val snapshot = IntMap.values (!activeRef)
                          val () =
                            List.app
                              (fn act =>
                                 (runBinaryResolution (given', act);
                                  runSuperposition (given', act);
                                  if #id (#clause act) <> #id (#clause given') then
                                    runSuperposition (act, given')
                                  else ()))
                              snapshot
                        in
                          loop (pickNum + 1)
                        end
                    end
                end
        in
          loop 0
        end
    in
      runSearch ()
      handle FoundEmpty emptyId =>
               Refuted (extractProof (sig0, !historyRef, emptyId))
           | HitBudget reason =>
               BudgetExhausted {processedCount = !processedRef, reason = reason}
    end

  fun proveEntailment (bdg : prover_budget)
                      {sign : Signature.t,
                       mode : prover_mode,
                       order : TermOrder.order_spec,
                       axioms : formula list,
                       goal : formula} : prove_result =
    let
      val () = validateBudget bdg
      val () = TermOrder.validateOrder (sign, order)
      val cs = clausify (sign, axioms @ [FNot goal])
      val ordExt = extendOrderForSig (#sign cs, order)
    in
      prove bdg {mode = mode, order = ordExt, clauses = cs}
    end
end
