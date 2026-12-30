(* Pure-text proof and graph exporters: self-contained Rocq / Coq 9.3.0 `.v`
   proof scripts for equational, rewrite, completion, propositional RUP, and
   simply-typed lambda beta-eta proofs, plus Graphviz DOT diagrams for FOL
   refutations, Kripke models, ROBDDs, and rewrite chains
   (docs/plans/lib/logic.md, M13). *)

(* Implements: PROOF_EXPORT *)
structure ProofExport :> PROOF_EXPORT =
struct
  structure VarSet = LogicUtil.VarSet
  structure SortSet = LogicUtil.SortSet
  structure HoVarMap = OrdMapFn (struct type ord_key = HoTerm.ho_var val compare = HoTerm.compareVar end)
  structure MetaMap = OrdMapFn (struct type ord_key = HoTerm.meta_var val compare = HoTerm.compareMeta end)
  structure BddNodeTable = HashTableFn (struct
    type hash_key = Bdd.node
    val hash = Bdd.hash
    val same = Bdd.same
  end)

  (* ---- Small Generic Helpers ---- *)

  fun eqVarsOf (lhs : Term.t, rhs : Term.t) : Term.var list =
    ListSort.mergeUnique Term.compareVar (Term.vars lhs, Term.vars rhs)

  fun negMagStr (n : int) : string =
    IntInf.toString (IntInf.~ (IntInf.fromInt n))

  fun intToStr (n : int) : string =
    if n < 0 then "-" ^ negMagStr n else Int.toString n

  (* ---- Injective Rocq Identifier Sanitization ---- *)

  fun hexByte (n : int) : string =
    Hex.encodeString (String.str (Char.chr (n mod 256)))

  (* Strictly injective encoding into [A-Za-z0-9_]+:
     empty -> "_e"; alnum -> itself; '_' -> "__"; any other byte -> "_xHH". *)
  fun encodeIdent (s : string) : string =
    let
      val n = String.size s
      fun loop (i : int, revAcc : string list) : string =
        if i >= n then String.concat (List.rev revAcc)
        else
          let
            val c = String.sub (s, i)
            val piece =
              if Ascii.isAlphaNum c then String.str c
              else if c = #"_" then "__"
              else "_x" ^ hexByte (Char.ord c)
          in
            loop (i + 1, piece :: revAcc)
          end
    in
      if n = 0 then "_e" else loop (0, [])
    end

  val rocqReserved : string list = [
    "_", "as", "at", "by", "cofix", "else", "end", "exists", "exists2", "fix",
    "for", "forall", "fun", "if", "IF", "in", "let", "match", "mod",
    "Prop", "return", "Set", "SProp", "then", "Type", "using", "where", "with",
    "Theorem", "Lemma", "Goal", "Proof", "Qed", "Defined", "Admitted", "Abort",
    "Section", "End", "Module", "Context", "Variable", "Variables",
    "Hypothesis", "Hypotheses", "Definition", "Axiom", "Parameter", "Parameters",
    "Inductive", "CoInductive", "Variant", "Fixpoint", "CoFixpoint", "Record",
    "Structure", "Class", "Instance", "Canonical", "Notation", "Arguments",
    "Implicit", "Local", "Global", "Private", "Hint", "Coercion", "Program",
    "Require", "Import", "Export", "Open", "Close", "Declare", "Register",
    "Scheme", "Function", "Derive", "Obligation", "Ltac", "Ltac2", "Tactic",
    "Eval", "Check", "Print", "About", "Search", "Locate", "Undo", "Restart",
    "Unset", "Test", "Show", "Fail", "Succeed", "Redirect", "Timeout", "Time",
    "bool", "true", "false", "eq", "eq_refl", "eq_sym", "eq_trans", "f_equal",
    "False", "True", "I", "or", "or_introl", "or_intror", "and", "not", "S", "O"
  ]

  val rocqInternalPrefixes : string list = [
    "rune_", "sort_", "sym_", "v_", "inh_", "ax_", "rule_", "unor_",
    "ac_comm_", "ac_assoc_", "vf_", "vm_", "b_", "x_", "Hc_", "Hl_",
    "Ha_", "Hp_", "ru_"
  ]

  fun isValidRocqIdent (s : string) : bool =
    let
      val n = String.size s
      fun allRest i =
        if i >= n then true
        else
          let
            val c = String.sub (s, i)
          in
            (Ascii.isAlphaNum c orelse c = #"_") andalso allRest (i + 1)
          end
    in
      n > 0
      andalso (Ascii.isAlpha (String.sub (s, 0)) orelse String.sub (s, 0) = #"_")
      andalso allRest 1
      andalso not (List.exists (fn kw => kw = s) rocqReserved)
      andalso not (List.exists (fn pfx => String.isPrefix pfx s) rocqInternalPrefixes)
    end

  fun rocqTheoremName (ctx : string, raw : string) : string =
    if raw = "" then
      raise Signature.LogicError (ctx ^ ": theoremName must be non-empty")
    else if isValidRocqIdent raw then raw
    else "thm_" ^ encodeIdent raw

  fun rocqSectionName (thmName : string) : string =
    thmName ^ "_Sec"

  fun rocqSortName (sig0 : Signature.t, sid : Signature.sort_id) : string =
    "sort_" ^ encodeIdent (Signature.sortName (sig0, sid))

  fun rocqSymName (sig0 : Signature.t, symId : Signature.symbol_id) : string =
    "sym_" ^ encodeIdent (#name (Signature.symbolInfo (sig0, symId)))

  fun rocqHoConstName (hs : HoTerm.ho_sig, cid : HoTerm.ho_sym_id) : string =
    "sym_" ^ encodeIdent (#name (HoTerm.constInfo (hs, cid)))

  fun rocqFoVarName (sig0 : Signature.t, v : Term.var) : string =
    let
      val idxPart =
        if #index v = 0 then ""
        else if #index v > 0 then "_i" ^ Int.toString (#index v)
        else "_in" ^ negMagStr (#index v)
    in
      "v_" ^ encodeIdent (#name v) ^ idxPart ^ "_s" ^ encodeIdent (Signature.sortName (sig0, #sort v))
    end

  fun rocqInhName (sig0 : Signature.t, sid : Signature.sort_id) : string =
    "inh_" ^ encodeIdent (Signature.sortName (sig0, sid))

  (* ---- Shared First-Order Rocq Proof AST & Emitter ---- *)

  datatype rocq_pf =
      PRefl of Term.t
    | PSym of rocq_pf
    | PTrans of rocq_pf * rocq_pf
    | PCong of Signature.symbol_id * rocq_pf list
    | PHyp of string * Term.t list

  fun isReflPf (PRefl _) = true
    | isReflPf _ = false

  fun mkSymPf (p : rocq_pf) : rocq_pf =
    case p of
      PRefl _ => p
    | PSym inner => inner
    | _ => PSym p

  fun mkTransPf (p1 : rocq_pf, p2 : rocq_pf) : rocq_pf =
    case (p1, p2) of
      (PRefl _, _) => p2
    | (_, PRefl _) => p1
    | _ => PTrans (p1, p2)

  fun mkCongPf (sym : Signature.symbol_id, ps : rocq_pf list) : rocq_pf =
    if List.all isReflPf ps then
      PRefl (Term.App (sym, List.map (fn PRefl t => t | _ => raise Signature.LogicError "ProofExport: internal") ps))
    else
      PCong (sym, ps)

  fun collectPfVars (pf : rocq_pf, acc : VarSet.set) : VarSet.set =
    let
      fun addTerm (tm : Term.t, s : VarSet.set) : VarSet.set =
        List.foldl (fn (v, a) => VarSet.add (a, v)) s (Term.vars tm)
    in
      case pf of
        PRefl t => addTerm (t, acc)
      | PSym p => collectPfVars (p, acc)
      | PTrans (p1, p2) => collectPfVars (p2, collectPfVars (p1, acc))
      | PCong (_, ps) => List.foldl (fn (p, a) => collectPfVars (p, a)) acc ps
      | PHyp (_, args) => List.foldl addTerm acc args
    end

  fun renderFoTerm
        (sig0 : Signature.t,
         thmVarSet : VarSet.set,
         tm : Term.t,
         needParens : bool) : string =
    case tm of
      Term.Var v =>
        if VarSet.member (thmVarSet, v) then rocqFoVarName (sig0, v)
        else rocqInhName (sig0, #sort v)
    | Term.App (sym, []) => rocqSymName (sig0, sym)
    | Term.App (sym, args) =>
        let
          val head = rocqSymName (sig0, sym)
          val argStrs = List.map (fn a => renderFoTerm (sig0, thmVarSet, a, true)) args
          val body = String.concatWith " " (head :: argStrs)
        in
          if needParens then "(" ^ body ^ ")" else body
        end

  fun renderFoSymType (sig0 : Signature.t, symId : Signature.symbol_id) : string =
    let
      val info = Signature.symbolInfo (sig0, symId)
      val argTys = List.map (fn s => rocqSortName (sig0, s)) (#argSorts info)
      val resTy = rocqSortName (sig0, #resultSort info)
    in
      String.concatWith " -> " (argTys @ [resTy])
    end

  fun renderBinders (sig0 : Signature.t, vs : Term.var list) : string =
    case vs of
      [] => ""
    | _ =>
        "forall "
        ^ String.concatWith " "
            (List.map
               (fn v => "(" ^ rocqFoVarName (sig0, v) ^ " : " ^ rocqSortName (sig0, #sort v) ^ ")")
               vs)
        ^ ", "

  fun renderEqProp (sig0 : Signature.t, thmVarSet : VarSet.set, lhs : Term.t, rhs : Term.t)
        : string =
    renderFoTerm (sig0, thmVarSet, lhs, false)
    ^ " = "
    ^ renderFoTerm (sig0, thmVarSet, rhs, false)

  fun emitCongHelper () : string =
    "  Definition rune_eq_cong (A B : Type) (f g : A -> B) (x y : A)\n"
    ^ "    (Hf : f = g) (Hx : x = y) : f x = g y :=\n"
    ^ "    match Hf in (_ = g') return f x = g' y with\n"
    ^ "    | eq_refl =>\n"
    ^ "        match Hx in (_ = y') return f x = f y' with\n"
    ^ "        | eq_refl => eq_refl\n"
    ^ "        end\n"
    ^ "    end.\n"

  fun renderRocqPf
        (sig0 : Signature.t,
         thmVarSet : VarSet.set,
         pf : rocq_pf) : string =
    let
      val buf : string list ref = ref ([] : string list)
      fun out s = buf := s :: !buf

      fun go (node : rocq_pf) : unit =
        case node of
          PRefl t =>
            let
              val sName = rocqSortName (sig0, Term.sortOf (sig0, t))
            in
              out "(@eq_refl ";
              out sName;
              out " ";
              out (renderFoTerm (sig0, thmVarSet, t, true));
              out ")"
            end
        | PSym p =>
            (out "(eq_sym ";
             go p;
             out ")")
        | PTrans (p1, p2) =>
            (out "(eq_trans ";
             go p1;
             out " ";
             go p2;
             out ")")
        | PCong (sym, []) =>
            let
              val resSort = rocqSortName (sig0, #resultSort (Signature.symbolInfo (sig0, sym)))
            in
              out "(@eq_refl ";
              out resSort;
              out " ";
              out (rocqSymName (sig0, sym));
              out ")"
            end
        | PCong (sym, ps) =>
            let
              val symTy = renderFoSymType (sig0, sym)
              fun foldCong ([], accEmit : unit -> unit) = accEmit ()
                | foldCong (p :: rest, accEmit) =
                    foldCong
                      (rest,
                       fn () =>
                         (out "(rune_eq_cong _ _ _ _ _ _ ";
                          accEmit ();
                          out " ";
                          go p;
                          out ")"))
              fun baseEmit () =
                (out "(@eq_refl (";
                 out symTy;
                 out ") ";
                 out (rocqSymName (sig0, sym));
                 out ")")
            in
              foldCong (ps, baseEmit)
            end
        | PHyp (hName, []) => out hName
        | PHyp (hName, args) =>
            (out "(";
             out hName;
             List.app
               (fn a => (out " "; out (renderFoTerm (sig0, thmVarSet, a, true))))
               args;
             out ")")
    in
      go pf;
      String.concat (List.rev (!buf))
    end

  fun emitFoSectionScript
        {theoremName : string,
         sign : Signature.t,
         hyps : (string * Term.var list * Term.t * Term.t) list,
         lhs : Term.t,
         rhs : Term.t,
         proof : rocq_pf} : string =
    let
      val secName = rocqSectionName theoremName
      val thmVars = eqVarsOf (lhs, rhs)
      val thmVarSet = VarSet.fromList thmVars
      val allPfVars = VarSet.toList (collectPfVars (proof, VarSet.empty))
      val extraSorts =
        SortSet.toList
          (List.foldl
             (fn (v, acc) =>
                if VarSet.member (thmVarSet, v) then acc
                else SortSet.add (acc, #sort v))
             SortSet.empty
             allPfVars)

      val lines : string list ref = ref ([] : string list)
      fun emit s = lines := s :: !lines

      val () = emit ("(* Exported by Rune ProofExport for Rocq / Coq 9.3.0 *)\n")
      val () = emit ("Section " ^ secName ^ ".\n")
      val () =
        List.app
          (fn sid => emit ("  Variable " ^ rocqSortName (sign, sid) ^ " : Type.\n"))
          (Signature.sorts sign)
      val () =
        List.app
          (fn sid => emit ("  Variable " ^ rocqInhName (sign, sid) ^ " : " ^ rocqSortName (sign, sid) ^ ".\n"))
          extraSorts
      val () =
        List.app
          (fn symId =>
             emit ("  Variable " ^ rocqSymName (sign, symId) ^ " : " ^ renderFoSymType (sign, symId) ^ ".\n"))
          (Signature.symbols sign)
      val () = emit (emitCongHelper ())
      val () =
        List.app
          (fn (hName, hVars, hL, hR) =>
             let
               val hVarSet = VarSet.fromList hVars
             in
               emit
                 ("  Hypothesis " ^ hName ^ " : "
                  ^ renderBinders (sign, hVars)
                  ^ renderEqProp (sign, hVarSet, hL, hR) ^ ".\n")
             end)
          hyps
      val () =
        emit
          ("  Theorem " ^ theoremName ^ " : "
           ^ renderBinders (sign, thmVars)
           ^ renderEqProp (sign, thmVarSet, lhs, rhs) ^ ".\n")
      val () = emit "  Proof.\n"
      val () =
        case thmVars of
          [] => ()
        | _ =>
            emit
              ("    intros "
               ^ String.concatWith " " (List.map (fn v => rocqFoVarName (sign, v)) thmVars)
               ^ ".\n")
      val () = emit ("    exact (" ^ renderRocqPf (sign, thmVarSet, proof) ^ ").\n")
      val () = emit "  Qed.\n"
      val () = emit ("End " ^ secName ^ ".\n")
    in
      String.concat (List.rev (!lines))
    end

  (* ---- 1. birkhoffToRocq ---- *)

  fun birkhoffToRocq
        {theoremName : string,
         sign : Signature.t,
         axioms : (string * Term.equation) list,
         proof : UniversalAlgebra.birkhoff_proof} : string =
    let
      val thmName = rocqTheoremName ("ProofExport.birkhoffToRocq", theoremName)
      val (provedLhs, provedRhs) = UniversalAlgebra.verifyBirkhoffProof (sign, axioms, proof)

      fun indexAxioms ([], _, revHyps, revLookup) = (List.rev revHyps, List.rev revLookup)
        | indexAxioms ((nm, (l, r)) :: rest, idx, revHyps, revLookup) =
            let
              val hName = "ax_" ^ Int.toString idx ^ "_" ^ encodeIdent nm
              val vs = eqVarsOf (l, r)
            in
              indexAxioms
                (rest, idx + 1, (hName, vs, l, r) :: revHyps, (nm, l, r, hName, vs) :: revLookup)
            end

      val (hyps, axLookup) = indexAxioms (axioms, 0, [], [])

      fun findAxiom (nm : string, l : Term.t, r : Term.t) : string * Term.var list =
        let
          fun go [] =
                raise Signature.LogicError
                  ("ProofExport.birkhoffToRocq: missing verified axiom \"" ^ nm ^ "\"")
            | go ((aNm, aL, aR, hName, vs) :: rest) =
                if aNm = nm andalso Term.equal (aL, l) andalso Term.equal (aR, r) then
                  (hName, vs)
                else
                  go rest
        in
          go axLookup
        end

      fun buildPf (env : Term.subst, node : UniversalAlgebra.birkhoff_proof) : rocq_pf =
        case node of
          UniversalAlgebra.BRefl t => PRefl (Term.applySubst (env, t))
        | UniversalAlgebra.BSym p => mkSymPf (buildPf (env, p))
        | UniversalAlgebra.BTrans (p1, p2) => mkTransPf (buildPf (env, p1), buildPf (env, p2))
        | UniversalAlgebra.BCong (sym, ps) =>
            mkCongPf (sym, List.map (fn p => buildPf (env, p)) ps)
        | UniversalAlgebra.BSubst (sub, inner) =>
            buildPf (Term.composeSubst (env, sub), inner)
        | UniversalAlgebra.BAxiom (nm, (l, r)) =>
            let
              val (hName, vs) = findAxiom (nm, l, r)
              val instArgs = List.map (fn v => Term.applySubst (env, Term.Var v)) vs
            in
              PHyp (hName, instArgs)
            end

      val pfAst = buildPf (Term.emptySubst, proof)
    in
      emitFoSectionScript {
        theoremName = thmName,
        sign = sign,
        hyps = hyps,
        lhs = provedLhs,
        rhs = provedRhs,
        proof = pfAst
      }
    end

  (* ---- Shared Rewrite / AC Proof Synthesis for rewriteToRocq & eqProofToRocq ---- *)

  fun commHypName (sig0 : Signature.t, sym : Signature.symbol_id) : string =
    "ac_comm_" ^ encodeIdent (#name (Signature.symbolInfo (sig0, sym)))

  fun assocHypName (sig0 : Signature.t, sym : Signature.symbol_id) : string =
    "ac_assoc_" ^ encodeIdent (#name (Signature.symbolInfo (sig0, sym)))

  fun acHypEntries (sig0 : Signature.t) : (string * Term.var list * Term.t * Term.t) list =
    let
      fun forSym (sym : Signature.symbol_id, acc) =
        let
          val info = Signature.symbolInfo (sig0, sym)
          val s = #resultSort info
          val vx = Term.mkVar ("ac_x", s)
          val vy = Term.mkVar ("ac_y", s)
          val vz = Term.mkVar ("ac_z", s)
          val x = Term.Var vx
          val y = Term.Var vy
          val z = Term.Var vz
          val acc1 =
            if Signature.isCommutative (sig0, sym) then
              (commHypName (sig0, sym), [vx, vy],
               Term.App (sym, [x, y]), Term.App (sym, [y, x])) :: acc
            else acc
        in
          if Signature.isAc (sig0, sym) then
            (assocHypName (sig0, sym), [vx, vy, vz],
             Term.App (sym, [Term.App (sym, [x, y]), z]),
             Term.App (sym, [x, Term.App (sym, [y, z])])) :: acc1
          else
            acc1
        end
    in
      List.rev (List.foldl forSym [] (Signature.symbols sig0))
    end

  fun rightComb (f : Signature.symbol_id, xs : Term.t list) : Term.t =
    case xs of
      [] => raise Signature.LogicError "ProofExport: internal empty AC comb"
    | [a] => a
    | a :: rest => Term.App (f, [a, rightComb (f, rest)])

  val flattenAcRight = LogicUtil.flattenAc

  (* Construct explicit Rocq proof of `a =_AC b` whenever `a` and `b` are C/AC-equal. *)
  fun proveToAcCanon (sig0 : Signature.t, tm : Term.t) : Term.t * rocq_pf =
    case tm of
      Term.Var _ => (tm, PRefl tm)
    | Term.App (f, args) =>
        let
          val subPairs = List.map (fn a => proveToAcCanon (sig0, a)) args
          val cArgs = List.map #1 subPairs
          val pfArgs = mkCongPf (f, List.map #2 subPairs)
          val rebuilt = Term.App (f, cArgs)
        in
          if Signature.isAc (sig0, f) then
            let
              val cHyp = commHypName (sig0, f)
              val aHyp = assocHypName (sig0, f)

              (* Prove `f(rightComb ls, rightComb rs) = rightComb (ls @ rs)` *)
              fun proveAppend (ls : Term.t list, rs : Term.t list) : rocq_pf =
                case ls of
                  [] => raise Signature.LogicError "ProofExport: internal empty append"
                | [x] => PRefl (Term.App (f, [x, rightComb (f, rs)]))
                | x :: lsRest =>
                    let
                      val rLs = rightComb (f, lsRest)
                      val rRs = rightComb (f, rs)
                      val pAssoc = PHyp (aHyp, [x, rLs, rRs])
                      val pTail = proveAppend (lsRest, rs)
                    in
                      mkTransPf (pAssoc, mkCongPf (f, [PRefl x, pTail]))
                    end

              (* Flatten any f-tree of already-canonical leaves into a right comb with proof *)
              fun flattenProof (node : Term.t) : Term.t list * rocq_pf =
                case node of
                  Term.App (g, [l, r]) =>
                    if g = f then
                      let
                        val (ls, pL) = flattenProof l
                        val (rs, pR) = flattenProof r
                        val pCong = mkCongPf (f, [pL, pR])
                        val pApp = proveAppend (ls, rs)
                      in
                        (ls @ rs, mkTransPf (pCong, pApp))
                      end
                    else
                      ([node], PRefl node)
                | _ => ([node], PRefl node)

              (* Prove `rightComb (a :: b :: rest) = rightComb (b :: a :: rest)` *)
              fun proveSwapHead (a : Term.t, b : Term.t, rest : Term.t list) : rocq_pf =
                case rest of
                  [] => PHyp (cHyp, [a, b])
                | _ =>
                    let
                      val rTerm = rightComb (f, rest)
                      val p1 = mkSymPf (PHyp (aHyp, [a, b, rTerm]))
                      val p2 = mkCongPf (f, [PHyp (cHyp, [a, b]), PRefl rTerm])
                      val p3 = PHyp (aHyp, [b, a, rTerm])
                    in
                      mkTransPf (mkTransPf (p1, p2), p3)
                    end

              (* Insertion sort on right-comb list producing sorted list + proof *)
              fun insertSorted (x : Term.t, ys : Term.t list) : Term.t list * rocq_pf =
                case ys of
                  [] => ([x], PRefl x)
                | y :: yRest =>
                    (case Term.compare (x, y) of
                       GREATER =>
                         let
                           val pSwap = proveSwapHead (x, y, yRest)
                           val (tailSorted, pTail) = insertSorted (x, yRest)
                         in
                           (y :: tailSorted, mkTransPf (pSwap, mkCongPf (f, [PRefl y, pTail])))
                         end
                     | _ => (x :: ys, PRefl (rightComb (f, x :: ys))))

              fun sortComb (xs : Term.t list) : Term.t list * rocq_pf =
                case xs of
                  [] => raise Signature.LogicError "ProofExport: internal empty sortComb"
                | [x] => ([x], PRefl x)
                | x :: rest =>
                    let
                      val (sRest, pRest) = sortComb rest
                      val pLift = mkCongPf (f, [PRefl x, pRest])
                      val (sAll, pIns) = insertSorted (x, sRest)
                    in
                      (sAll, mkTransPf (pLift, pIns))
                    end

              val (flatList, pfFlat) = flattenProof rebuilt
              val (sortedList, pfSort) = sortComb flatList
              val canonTm = rightComb (f, sortedList)
            in
              (canonTm, mkTransPf (mkTransPf (pfArgs, pfFlat), pfSort))
            end
          else if Signature.isCommutative (sig0, f) then
            (case cArgs of
               [c1, c2] =>
                 if Term.compare (c1, c2) = GREATER then
                   (Term.App (f, [c2, c1]),
                    mkTransPf (pfArgs, PHyp (commHypName (sig0, f), [c1, c2])))
                 else
                   (rebuilt, pfArgs)
             | _ => (rebuilt, pfArgs))
          else
            (rebuilt, pfArgs)
        end

  fun proveAcEq (sig0 : Signature.t, a : Term.t, b : Term.t) : rocq_pf =
    if Term.equal (a, b) then PRefl a
    else
      let
        val (ca, pfA) = proveToAcCanon (sig0, a)
        val (cb, pfB) = proveToAcCanon (sig0, b)
      in
        if Term.equal (ca, cb) then
          mkTransPf (pfA, mkSymPf pfB)
        else
          raise Signature.LogicError "ProofExport: terms are not AC/C equal"
      end

  fun acEqualTerms (sig0 : Signature.t, a : Term.t, b : Term.t) : bool =
    if Term.equal (a, b) then true
    else
      let
        val (ca, _) = proveToAcCanon (sig0, a)
        val (cb, _) = proveToAcCanon (sig0, b)
      in
        Term.equal (ca, cb)
      end

  val multisetSubtractSorted = LogicUtil.multisetSubtractSorted

  fun liftProofAtPos (tm : Term.t, pos : Term.pos, subPf : rocq_pf) : rocq_pf =
    case pos of
      [] => subPf
    | idx :: restPos =>
        (case tm of
           Term.App (f, args) =>
             let
               fun mapArgs ([], _) = []
                 | mapArgs (a :: more, i) =
                     if i = idx then
                       liftProofAtPos (a, restPos, subPf) :: mapArgs (more, i + 1)
                     else
                       PRefl a :: mapArgs (more, i + 1)
             in
               mkCongPf (f, mapArgs (args, 0))
             end
         | Term.Var _ =>
             raise Signature.LogicError "ProofExport: position descends into variable")

  fun proveRewriteStep
        (sig0 : Signature.t,
         ruleMap : (string * Term.var list * Term.t * Term.t) list StringMap.map,
         curr : Term.t,
         {ruleName, pos, subst, moduloAc, result} : Rewrite.rewrite_step) : rocq_pf =
    let
      val subtm = Term.subtermAt (curr, pos)
      val resSub = Term.subtermAt (result, pos)

      fun tryEntry (hName, rVars, rLhs, rRhs) : rocq_pf option =
        let
          val instArgs = List.map (fn v => Term.applySubst (subst, Term.Var v)) rVars
          val rulePf = PHyp (hName, instArgs)
          val lhsInst = Term.applySubst (subst, rLhs)
          val rhsInst = Term.applySubst (subst, rRhs)
        in
          if not moduloAc then
            if Term.equal (subtm, lhsInst) andalso Term.equal (resSub, rhsInst) then
              SOME (liftProofAtPos (curr, pos, rulePf))
            else
              NONE
          else if acEqualTerms (sig0, subtm, lhsInst) andalso acEqualTerms (sig0, resSub, rhsInst) then
            SOME
              (liftProofAtPos
                 (curr, pos,
                  mkTransPf
                    (mkTransPf (proveAcEq (sig0, subtm, lhsInst), rulePf),
                     proveAcEq (sig0, rhsInst, resSub))))
          else
            (* Peterson-Stickel extended AC step: subtm =_AC f(lhsInst, rem) -> f(rhsInst, rem) =_AC resSub *)
            (case (rLhs, subtm) of
               (Term.App (f, [_, _]), Term.App (g, [_, _])) =>
                 if f = g andalso Signature.isAc (sig0, f) then
                   let
                     fun flatCanon t =
                       ListSort.sort Term.compare
                         (List.map (fn x => #1 (proveToAcCanon (sig0, x)))
                            (flattenAcRight (f, t, [])))
                     val mSub = flatCanon subtm
                     val mLhs = flatCanon lhsInst
                   in
                     case multisetSubtractSorted (mSub, mLhs) of
                       SOME (remHead :: remTail) =>
                         let
                           val remTerm = rightComb (f, remHead :: remTail)
                           val midL = Term.App (f, [lhsInst, remTerm])
                           val midR = Term.App (f, [rhsInst, remTerm])
                         in
                           if acEqualTerms (sig0, subtm, midL)
                              andalso acEqualTerms (sig0, midR, resSub)
                           then
                             let
                               val p1 = proveAcEq (sig0, subtm, midL)
                               val p2 = mkCongPf (f, [rulePf, PRefl remTerm])
                               val p3 = proveAcEq (sig0, midR, resSub)
                             in
                               SOME
                                 (liftProofAtPos
                                    (curr, pos, mkTransPf (mkTransPf (p1, p2), p3)))
                             end
                           else
                             NONE
                         end
                     | _ => NONE
                   end
                 else
                   NONE
             | _ => NONE)
        end

      fun findProof [] =
            raise Signature.LogicError
              ("ProofExport: unable to reconstruct rewrite step for rule \"" ^ ruleName ^ "\"")
        | findProof (entry :: rest) =
            (case tryEntry entry of
               SOME pf => pf
             | NONE => findProof rest)
    in
      case StringMap.find (ruleMap, ruleName) of
        NONE =>
          raise Signature.LogicError ("ProofExport: unknown rewrite rule \"" ^ ruleName ^ "\"")
      | SOME entries => findProof entries
    end

  fun proveRewriteChain
        (sig0 : Signature.t,
         ruleMap : (string * Term.var list * Term.t * Term.t) list StringMap.map,
         pf : Rewrite.rewrite_proof) : rocq_pf =
    let
      fun loop (curr : Term.t, steps : Rewrite.rewrite_step list, accPf : rocq_pf) : rocq_pf =
        case steps of
          [] => accPf
        | st :: rest =>
            let
              val stPf = proveRewriteStep (sig0, ruleMap, curr, st)
            in
              loop (#result st, rest, mkTransPf (accPf, stPf))
            end
    in
      loop (#start pf, #steps pf, PRefl (#start pf))
    end

  fun indexRules (rules : Rewrite.rule list)
        : (string * Term.var list * Term.t * Term.t) list
          * (string * Term.var list * Term.t * Term.t) list StringMap.map =
    let
      fun go ([], _, revHyps, revMap) =
            (List.rev revHyps, StringMap.map List.rev revMap)
        | go ({name, lhs, rhs} :: rest, idx, revHyps, revMap) =
            let
              val hName = "rule_" ^ Int.toString idx ^ "_" ^ encodeIdent name
              val vs = eqVarsOf (lhs, rhs)
              val entry = (hName, vs, lhs, rhs)
              val prev =
                case StringMap.find (revMap, name) of
                  SOME xs => xs
                | NONE => []
            in
              go (rest, idx + 1, entry :: revHyps, StringMap.insert (revMap, name, entry :: prev))
            end
    in
      go (rules, 0, [], StringMap.empty)
    end

  (* ---- 2. rewriteToRocq ---- *)

  fun rewriteToRocq
        {theoremName : string,
         trs : Rewrite.trs,
         proof : Rewrite.rewrite_proof} : string =
    let
      val thmName = rocqTheoremName ("ProofExport.rewriteToRocq", theoremName)
      val () =
        if Rewrite.verifyRewriteProof (trs, proof) then ()
        else raise Signature.LogicError "ProofExport.rewriteToRocq: invalid rewrite proof"
      val sign = #sign trs
      val (ruleHyps, ruleMap) = indexRules (#rules trs)
      val usesAc = List.exists (fn st => #moduloAc st) (#steps proof)
      val hyps = (if usesAc then acHypEntries sign else []) @ ruleHyps
      val pfAst = proveRewriteChain (sign, ruleMap, proof)
    in
      emitFoSectionScript {
        theoremName = thmName,
        sign = sign,
        hyps = hyps,
        lhs = #start proof,
        rhs = #finish proof,
        proof = pfAst
      }
    end

  (* ---- 3. eqProofToRocq ---- *)

  fun parseULabel (lbl : string, maxCount : int) : int option =
    let
      val n = String.size lbl
    in
      if n < 2 orelse maxCount <= 0 orelse String.sub (lbl, 0) <> #"U" then NONE
      else
        let
          fun go (i : int, acc : int) : int option =
            if i >= n then
              if acc >= 1 then SOME (acc - 1) else NONE
            else
              let
                val c = String.sub (lbl, i)
              in
                if Ascii.isDigit c then
                  let
                    val d = Char.ord c - Char.ord #"0"
                  in
                    if d > maxCount orelse acc > (maxCount - d) div 10 then NONE
                    else go (i + 1, acc * 10 + d)
                  end
                else
                  NONE
              end
        in
          go (1, 0)
        end
    end

  fun eqProofToRocq
        {theoremName : string,
         sign : Signature.t,
         rules : Rewrite.rule list,
         unorientable : Term.equation list,
         proof : Completion.eq_proof} : string =
    let
      val thmName = rocqTheoremName ("ProofExport.eqProofToRocq", theoremName)
      val () =
        if Completion.verifyEqProof (sign, rules, unorientable, proof) then ()
        else raise Signature.LogicError "ProofExport.eqProofToRocq: invalid equational proof"
      val (ruleHyps, ruleMap) = indexRules rules

      fun indexUnorientable ([], _, revAcc) = List.rev revAcc
        | indexUnorientable ((l, r) :: rest, idx, revAcc) =
            let
              val hName = "unor_" ^ Int.toString idx
              val vs = eqVarsOf (l, r)
            in
              indexUnorientable (rest, idx + 1, (hName, vs, l, r) :: revAcc)
            end
      val unorHyps = indexUnorientable (unorientable, 0, [])
      val unorVec = Vector.fromList unorHyps

      val (lhs, rhs, usesAc, pfAst) =
        case proof of
          Completion.JoinProof {lhs, rhs, joinTerm, leftProof, rightProof} =>
            let
              val acSteps =
                List.exists (fn st => #moduloAc st) (#steps leftProof)
                orelse List.exists (fn st => #moduloAc st) (#steps rightProof)
                orelse not (Term.equal (#finish leftProof, joinTerm))
                orelse not (Term.equal (#finish rightProof, joinTerm))
              val pL = proveRewriteChain (sign, ruleMap, leftProof)
              val pLJ = proveAcEq (sign, #finish leftProof, joinTerm)
              val pR = proveRewriteChain (sign, ruleMap, rightProof)
              val pRJ = proveAcEq (sign, #finish rightProof, joinTerm)
              val combined = mkTransPf (mkTransPf (pL, pLJ), mkSymPf (mkTransPf (pR, pRJ)))
            in
              (lhs, rhs, acSteps, combined)
            end
        | Completion.OrderedChain {lhs, rhs, steps} =>
            let
              fun matchesEntry (from, fwd, pos, sub, to, (_, _, a, b)) : bool =
                let
                  val (pat, rep) = if fwd then (a, b) else (b, a)
                  val subtm = Term.subtermAt (from, pos)
                  val patInst = Term.applySubst (sub, pat)
                  val repInst = Term.applySubst (sub, rep)
                in
                  Term.equal (subtm, patInst)
                  andalso Term.equal (to, Term.replaceAt (from, pos, repInst))
                end

              fun findMatchingEntry (from, fwd, pos, sub, to, entries) =
                let
                  fun go [] = NONE
                    | go (e :: es) =
                        if matchesEntry (from, fwd, pos, sub, to, e) then SOME e
                        else go es
                in
                  go entries
                end

              fun proveOrderedStep (from, lbl, fwd, pos, sub, to) : rocq_pf =
                let
                  val entryOpt =
                    case StringMap.find (ruleMap, lbl) of
                      SOME entries => findMatchingEntry (from, fwd, pos, sub, to, entries)
                    | NONE => NONE
                  val entryOpt =
                    case entryOpt of
                      SOME _ => entryOpt
                    | NONE =>
                        (case parseULabel (lbl, Vector.length unorVec) of
                           SOME idx =>
                             let
                               val cand = Vector.sub (unorVec, idx)
                             in
                               if matchesEntry (from, fwd, pos, sub, to, cand) then SOME cand
                               else findMatchingEntry (from, fwd, pos, sub, to, unorHyps)
                             end
                         | NONE => findMatchingEntry (from, fwd, pos, sub, to, unorHyps))
                  val (hName, vs, _, _) =
                    case entryOpt of
                      SOME e => e
                    | NONE =>
                        raise Signature.LogicError
                          ("ProofExport.eqProofToRocq: matching equation not found for \"" ^ lbl ^ "\"")
                  val instArgs = List.map (fn v => Term.applySubst (sub, Term.Var v)) vs
                  val rawPf = PHyp (hName, instArgs)
                  val directedPf = if fwd then rawPf else mkSymPf rawPf
                in
                  liftProofAtPos (from, pos, directedPf)
                end

              fun foldChain ([], accPf) = accPf
                | foldChain (st :: rest, accPf) =
                    foldChain (rest, mkTransPf (accPf, proveOrderedStep st))
            in
              (lhs, rhs, false, foldChain (steps, PRefl lhs))
            end

      val hyps = (if usesAc then acHypEntries sign else []) @ ruleHyps @ unorHyps
    in
      emitFoSectionScript {
        theoremName = thmName,
        sign = sign,
        hyps = hyps,
        lhs = lhs,
        rhs = rhs,
        proof = pfAst
      }
    end

  (* ---- 4. satRupToRocq ---- *)

  fun satRupToRocq
        {theoremName : string,
         cnf as {numVars, clauses} : Sat.cnf,
         proof as {lemmas} : Sat.rup_proof} : string =
    let
      val thmName = rocqTheoremName ("ProofExport.satRupToRocq", theoremName)
      val () = Sat.validateCnf cnf
      val () =
        if Sat.verifyRupProof (cnf, proof) then ()
        else raise Signature.LogicError "ProofExport.satRupToRocq: invalid RUP proof"

      fun varName (v : int) : string = "x_" ^ Int.toString v

      fun litProp (l : Sat.lit) : string =
        if l > 0 then varName l ^ " = true"
        else varName (~l) ^ " = false"

      fun emitRepeat (emit : string -> unit, s : string, count : int) : unit =
        if count <= 0 then ()
        else (emit s; emitRepeat (emit, s, count - 1))

      fun emitClauseProp (emit : string -> unit, lits : Sat.lit list) : unit =
        let
          fun go (ls : Sat.lit list, closes : int) : unit =
            case ls of
              [] => (emit "False"; emitRepeat (emit, ")", closes))
            | [l] => (emit (litProp l); emitRepeat (emit, ")", closes))
            | l :: rest =>
                (emit "(";
                 emit (litProp l);
                 emit " \\/ ";
                 go (rest, closes + 1))
        in
          go (lits, 0)
        end

      fun emitInjectLit (emit : string -> unit, idx : int, total : int, hExpr : string) : unit =
        if total <= 1 then emit hExpr
        else
          (emitRepeat (emit, "(or_intror ", idx);
           if idx >= total - 1 then emit hExpr
           else (emit "(or_introl "; emit hExpr; emit ")");
           emitRepeat (emit, ")", idx))

      (* Emit `litProp l -> False` from a hypothesis `h` of `litProp (~l)` *)
      fun emitContraFn (emit : string -> unit, l : Sat.lit, hContra : string) : unit =
        if l > 0 then
          (* l is `x = true`, hContra has type `x = false` *)
          (emit "(fun rune_h => rune_false_ne_true (eq_trans (eq_sym ";
           emit hContra;
           emit ") rune_h))")
        else
          (* l is `x = false`, hContra has type `x = true` *)
          (emit "(fun rune_h => rune_true_ne_false (eq_trans (eq_sym ";
           emit hContra;
           emit ") rune_h))")

      (* Emit left-elimination chain `(rune_or_elim_l _ _ ... baseH contra1) ... contram)` in O(m) *)
      fun emitElimChain
            (emit : string -> unit,
             baseH : string,
             revElims : Sat.lit list,
             contraOf : Sat.lit -> string) : unit =
        let
          val elims = List.rev revElims
          val nElims = List.length elims
        in
          emitRepeat (emit, "(rune_or_elim_l _ _ ", nElims);
          emit baseH;
          List.app
            (fn l =>
               (emit " ";
                emitContraFn (emit, l, contraOf l);
                emit ")"))
            elims
        end

      (* Given a clause `cl` and a lookup of falsifying hyp for every lit <> targetOpt:
         - if targetOpt = NONE: emit term deriving `False` from `hClause`
         - if targetOpt = SOME u: emit term deriving `litProp u` from `hClause` *)
      fun emitDeriveFromClause
            (emit : string -> unit,
             lits : Sat.lit list,
             hClause : string,
             targetOpt : Sat.lit option,
             contraOf : Sat.lit -> string) : unit =
        case targetOpt of
          NONE =>
            let
              fun go (ls : Sat.lit list, revElims : Sat.lit list) : unit =
                case ls of
                  [] => emit hClause
                | [l] =>
                    (emit "(";
                     emitContraFn (emit, l, contraOf l);
                     emit " ";
                     emitElimChain (emit, hClause, revElims, contraOf);
                     emit ")")
                | l :: rest => go (rest, l :: revElims)
            in
              go (lits, [])
            end
        | SOME u =>
            let
              fun go
                    (ls : Sat.lit list,
                     baseH : string,
                     revElims : Sat.lit list,
                     depth : int,
                     ends : int) : unit =
                case ls of
                  [] =>
                    (emit "(match ";
                     emitElimChain (emit, baseH, revElims, contraOf);
                     emit " with end)";
                     emitRepeat (emit, " end)", ends))
                | [l] =>
                    (if l = u then
                       emitElimChain (emit, baseH, revElims, contraOf)
                     else
                       (emit "(match (";
                        emitContraFn (emit, l, contraOf l);
                        emit " ";
                        emitElimChain (emit, baseH, revElims, contraOf);
                        emit ") with end)");
                     emitRepeat (emit, " end)", ends))
                | l :: rest =>
                    if l = u then
                      let
                        val hL = "ru_l" ^ Int.toString depth
                        val hR = "ru_r" ^ Int.toString depth
                      in
                        emit "(match ";
                        emitElimChain (emit, baseH, revElims, contraOf);
                        emit " with | or_introl ";
                        emit hL;
                        emit " => ";
                        emit hL;
                        emit " | or_intror ";
                        emit hR;
                        emit " => ";
                        go (rest, hR, [], depth + 1, ends + 1)
                      end
                    else
                      go (rest, baseH, l :: revElims, depth + 1, ends)
            in
              go (lits, hClause, [], 0, 0)
            end

      (* Clause database: each entry is (rocqHypName, lit list) *)
      val nInput = Vector.length clauses
      val initDb : (string * Sat.lit list) list =
        List.tabulate
          (nInput,
           fn i =>
             ("Hc_" ^ Int.toString i,
              Vector.foldr op:: [] (Vector.sub (clauses, i))))

      (* Assignment arrays used during RUP trace replay *)
      val assign : int array = Array.array (numVars, 0)
      val hypOfVar : string array = Array.array (numVars, "")
      val trail : int array = Array.array (numVars + 1, 0)
      val trailLen : int ref = ref 0

      fun clearTrail () : unit =
        let
          fun loop i =
            if i >= !trailLen then trailLen := 0
            else
              (Array.update (assign, Array.sub (trail, i), 0);
               Array.update (hypOfVar, Array.sub (trail, i), "");
               loop (i + 1))
        in
          loop 0
        end

      fun litVal (l : Sat.lit) : int =
        let
          val v = if l > 0 then l - 1 else ~l - 1
          val a = Array.sub (assign, v)
        in
          if l > 0 then a else ~a
        end

      fun varHyp (l : Sat.lit) : string =
        let
          val v = if l > 0 then l - 1 else ~l - 1
        in
          Array.sub (hypOfVar, v)
        end

      fun setLit (l : Sat.lit, hName : string) : bool =
        let
          val v = if l > 0 then l - 1 else ~l - 1
          val want = if l > 0 then 1 else ~1
          val cur = Array.sub (assign, v)
        in
          if cur = want then true
          else if cur = ~want then false
          else
            (Array.update (assign, v, want);
             Array.update (hypOfVar, v, hName);
             Array.update (trail, !trailLen, v);
             trailLen := !trailLen + 1;
             true)
        end

      datatype prop_outcome =
          POConflict of string * Sat.lit list * (Sat.lit * string) list
        | POTautology of Sat.lit * string * string

      fun replayRup
            (db : (string * Sat.lit list) list,
             lemmaLits : Sat.lit list)
            : (int * Sat.lit * string) list
              * (string * Sat.lit * string * Sat.lit list * (Sat.lit * string) list) list
              * prop_outcome =
        let
          (* Check immediate empty clause in DB *)
          fun findEmpty [] = NONE
            | findEmpty ((hName, []) :: _) = SOME hName
            | findEmpty (_ :: rest) = findEmpty rest

          (* Step 1: Assume negations of lemma literals *)
          fun assumeLits ([], _, revAssumed) = (List.rev revAssumed, NONE)
            | assumeLits (l :: rest, idx, revAssumed) =
                let
                  val negL = ~l
                  val curVal = litVal negL
                in
                  if curVal = 1 then
                    (* Duplicate literal in lemma *)
                    assumeLits (rest, idx + 1, revAssumed)
                  else if curVal = ~1 then
                    (* Tautological lemma: l and ~l both appear *)
                    let
                      val prevH = varHyp negL
                      val newH = "Ha_" ^ Int.toString idx
                    in
                      (List.rev ((idx, l, newH) :: revAssumed), SOME (l, prevH, newH))
                    end
                  else
                    let
                      val newH = "Ha_" ^ Int.toString idx
                      val _ = setLit (negL, newH)
                    in
                      assumeLits (rest, idx + 1, (idx, l, newH) :: revAssumed)
                    end
                end

          fun snapshotContras (lits : Sat.lit list, skipOpt : Sat.lit option)
                : (Sat.lit * string) list =
            List.foldr
              (fn (l, acc) =>
                 if skipOpt = SOME l then acc
                 else (l, varHyp l) :: acc)
              []
              lits

          (* Step 2: Unit propagation to fixpoint *)
          fun propLoop
                (stepIdx : int,
                 revSteps : (string * Sat.lit * string * Sat.lit list * (Sat.lit * string) list) list)
                : (string * Sat.lit * string * Sat.lit list * (Sat.lit * string) list) list
                  * prop_outcome =
            let
              fun scanDb ([], changed, sIdx, accSteps) =
                    if changed then propLoop (sIdx, accSteps)
                    else
                      raise Signature.LogicError
                        "ProofExport.satRupToRocq: RUP replay failed to derive conflict"
                | scanDb ((cName, cLits) :: rest, changed, sIdx, accSteps) =
                    let
                      datatype scan_res =
                          SatClause
                        | ConflictClause
                        | UnitClause of Sat.lit
                        | OpenClause

                      fun evalClause ([], unassOpt) =
                            (case unassOpt of
                               NONE => ConflictClause
                             | SOME u => UnitClause u)
                        | evalClause (l :: more, unassOpt) =
                            let
                              val v = litVal l
                            in
                              if v = 1 then SatClause
                              else if v = ~1 then evalClause (more, unassOpt)
                              else
                                case unassOpt of
                                  NONE => evalClause (more, SOME l)
                                | SOME u =>
                                    if u = l then evalClause (more, unassOpt)
                                    else OpenClause
                            end
                    in
                      case evalClause (cLits, NONE) of
                        SatClause => scanDb (rest, changed, sIdx, accSteps)
                      | OpenClause => scanDb (rest, changed, sIdx, accSteps)
                      | ConflictClause =>
                          (List.rev accSteps,
                           POConflict (cName, cLits, snapshotContras (cLits, NONE)))
                      | UnitClause u =>
                          let
                            val uName = "Hp_" ^ Int.toString sIdx
                            val contras = snapshotContras (cLits, SOME u)
                            val _ = setLit (u, uName)
                          in
                            scanDb
                              (rest, true, sIdx + 1,
                               (uName, u, cName, cLits, contras) :: accSteps)
                          end
                    end
            in
              scanDb (db, false, stepIdx, revSteps)
            end

          val result =
            case findEmpty db of
              SOME emptyH => ([], [], POConflict (emptyH, [], []))
            | NONE =>
                let
                  val (assumed, tautOpt) = assumeLits (lemmaLits, 0, [])
                in
                  case tautOpt of
                    SOME (l, prevH, newH) => (assumed, [], POTautology (l, prevH, newH))
                  | NONE =>
                      let
                        val (pSteps, outcome) = propLoop (0, [])
                      in
                        (assumed, pSteps, outcome)
                      end
                end
          val () = clearTrail ()
        in
          result
        end

      fun mkContraMap (pairs : (Sat.lit * string) list) : string IntMap.map =
        List.foldl (fn ((k, h), m) => IntMap.insert (m, k, h)) IntMap.empty pairs

      fun lookupContra (m : string IntMap.map) (l : Sat.lit) : string =
        case IntMap.find (m, l) of
          SOME h => h
        | NONE =>
            raise Signature.LogicError "ProofExport.satRupToRocq: internal missing contra hyp"

      fun emitLemmaProofExpr
            (emit : string -> unit,
             lemmaLits : Sat.lit list,
             assumed : (int * Sat.lit * string) list,
             propSteps : (string * Sat.lit * string * Sat.lit list * (Sat.lit * string) list) list,
             outcome : prop_outcome) : unit =
        let
          val totalLits = List.length lemmaLits

          val initialNeeded : StringSet.set =
            case outcome of
              POConflict (_, _, contras) =>
                List.foldl (fn ((_, h), s) => StringSet.add (s, h)) StringSet.empty contras
            | POTautology (_, prevH, newH) =>
                StringSet.add (StringSet.add (StringSet.empty, prevH), newH)

          fun pruneSteps ([], _, acc) = acc
            | pruneSteps ((st as (uName, _, _, _, contras)) :: rest, needed, acc) =
                if not (StringSet.member (needed, uName)) then
                  pruneSteps (rest, needed, acc)
                else
                  let
                    val needed' =
                      List.foldl (fn ((_, h), s) => StringSet.add (s, h)) needed contras
                  in
                    pruneSteps (rest, needed', st :: acc)
                  end

          val usedSteps = pruneSteps (List.rev propSteps, initialNeeded, [])

          fun emitConflict () : unit =
            case outcome of
              POConflict (cName, cLits, contras) =>
                emitDeriveFromClause
                  (emit, cLits, cName, NONE, lookupContra (mkContraMap contras))
            | POTautology (l, prevH, newH) =>
                (* prevH proves `litProp l`, newH proves `litProp (~l)` *)
                (emit "(";
                 emitContraFn (emit, l, newH);
                 emit " ";
                 emit prevH;
                 emit ")")

          fun emitPropSteps [] =
                if totalLits = 0 then emitConflict ()
                else (emit "(match "; emitConflict (); emit " with end)")
            | emitPropSteps ((uName, uLit, cName, cLits, contras) :: rest) =
                (emit "let ";
                 emit uName;
                 emit " : ";
                 emit (litProp uLit);
                 emit " := ";
                 emitDeriveFromClause
                   (emit, cLits, cName, SOME uLit, lookupContra (mkContraMap contras));
                 emit " in ";
                 emitPropSteps rest)

          fun emitWrapAssumes (xs : (int * Sat.lit * string) list, revClosers : (unit -> unit) list)
                : unit =
            case xs of
              [] =>
                (emitPropSteps usedSteps;
                 List.app (fn close => close ()) revClosers)
            | (idx, l, hNeg) :: rest =>
                let
                  val v = if l > 0 then l else ~l
                  val hPos = "Hp_lit_" ^ Int.toString idx
                in
                  emit "(rune_case_bool ";
                  emit (varName v);
                  emit " _ ";
                  if l > 0 then
                    (emit "(fun ";
                     emit hPos;
                     emit " => ";
                     emitInjectLit (emit, idx, totalLits, hPos);
                     emit ") (fun ";
                     emit hNeg;
                     emit " => ";
                     emitWrapAssumes (rest, (fn () => emit "))") :: revClosers))
                  else
                    (emit "(fun ";
                     emit hNeg;
                     emit " => ";
                     emitWrapAssumes
                       (rest,
                        (fn () =>
                           (emit ") (fun ";
                            emit hPos;
                            emit " => ";
                            emitInjectLit (emit, idx, totalLits, hPos);
                            emit "))"))
                        :: revClosers))
                end
        in
          emitWrapAssumes (assumed, [])
        end

      val outLines : string list ref = ref ([] : string list)
      fun emit s = outLines := s :: !outLines

      val () = emit "(* Exported by Rune ProofExport (RUP SAT Refutation) for Rocq / Coq 9.3.0 *)\n"
      val () = emit ("Section " ^ rocqSectionName thmName ^ ".\n")
      val () = emit "  Definition rune_true_ne_false (H : true = false) : False :=\n"
      val () = emit "    match H in (_ = b) return (if b then True else False) with\n"
      val () = emit "    | eq_refl => I\n"
      val () = emit "    end.\n"
      val () = emit "  Definition rune_false_ne_true (H : false = true) : False :=\n"
      val () = emit "    match H in (_ = b) return (if b then False else True) with\n"
      val () = emit "    | eq_refl => I\n"
      val () = emit "    end.\n"
      val () = emit "  Definition rune_case_bool (b : bool) (P : Prop)\n"
      val () = emit "    (Ht : b = true -> P) (Hf : b = false -> P) : P :=\n"
      val () = emit "    match b as b0 return (b0 = true -> P) -> (b0 = false -> P) -> P with\n"
      val () = emit "    | true => fun ht _ => ht eq_refl\n"
      val () = emit "    | false => fun _ hf => hf eq_refl\n"
      val () = emit "    end Ht Hf.\n"
      val () = emit "  Definition rune_or_elim_l (A B : Prop) (H : A \\/ B) (Hna : A -> False) : B :=\n"
      val () = emit "    match H with\n"
      val () = emit "    | or_introl Ha => match Hna Ha with end\n"
      val () = emit "    | or_intror Hb => Hb\n"
      val () = emit "    end.\n"

      (* Theorem header *)
      val () = emit ("  Theorem " ^ thmName ^ " : ")
      val () =
        if numVars = 0 then ()
        else
          (emit "forall ";
           let
             fun emitVars i =
               if i > numVars then ()
               else
                 (if i > 1 then emit " " else ();
                  emit "(";
                  emit (varName i);
                  emit " : bool)";
                  emitVars (i + 1))
           in
             emitVars 1
           end;
           emit ", ")
      val () =
        let
          fun emitArrows i =
            if i >= nInput then ()
            else
              (emitClauseProp (emit, Vector.foldr op:: [] (Vector.sub (clauses, i)));
               emit " -> ";
               emitArrows (i + 1))
        in
          emitArrows 0
        end
      val () = emit "False.\n"
      val () = emit "  Proof.\n"
      val introNames =
        List.tabulate (numVars, fn i => varName (i + 1))
        @ List.tabulate (nInput, fn i => "Hc_" ^ Int.toString i)
      val () =
        case introNames of
          [] => ()
        | _ => emit ("    intros " ^ String.concatWith " " introNames ^ ".\n")

      (* Replay each RUP lemma linearly *)
      fun processLemmas ([], _, _) =
            raise Signature.LogicError "ProofExport.satRupToRocq: RUP proof had no empty clause"
        | processLemmas (cl :: rest, idx, db) =
            let
              val lits = Vector.foldr op:: [] cl
              val (assumed, propSteps, outcome) = replayRup (db, lits)
            in
              if List.null lits then
                (emit "    exact (";
                 emitLemmaProofExpr (emit, lits, assumed, propSteps, outcome);
                 emit ").\n")
              else
                let
                  val hLem = "Hl_" ^ Int.toString idx
                  val () =
                    (emit "    assert (";
                     emit hLem;
                     emit " : ";
                     emitClauseProp (emit, lits);
                     emit ") by exact (";
                     emitLemmaProofExpr (emit, lits, assumed, propSteps, outcome);
                     emit ").\n")
                in
                  processLemmas (rest, idx + 1, (hLem, lits) :: db)
                end
            end

      val () = processLemmas (lemmas, 0, initDb)
      val () = emit "  Qed.\n"
      val () = emit ("End " ^ rocqSectionName thmName ^ ".\n")
    in
      String.concat (List.rev (!outLines))
    end

  (* ---- 5. hoBetaEtaToRocq ---- *)

  fun hoBetaEtaToRocq
        {theoremName : string,
         hoSig : HoTerm.ho_sig,
         lhs : HoTerm.t,
         rhs : HoTerm.t} : string =
    let
      val thmName = rocqTheoremName ("ProofExport.hoBetaEtaToRocq", theoremName)
      val tyL = HoTerm.typeOf (hoSig, lhs)
      val tyR = HoTerm.typeOf (hoSig, rhs)
      val () =
        if tyL = tyR then ()
        else
          raise Signature.LogicError
            "ProofExport.hoBetaEtaToRocq: lhs and rhs have mismatched types"
      val nfL = HoTerm.betaEtaNormalize {maxSteps = HoTerm.maxBetaSteps} (hoSig, lhs)
      val nfR = HoTerm.betaEtaNormalize {maxSteps = HoTerm.maxBetaSteps} (hoSig, rhs)
      val () =
        if HoTerm.alphaEqual (nfL, nfR) then ()
        else
          raise Signature.LogicError
            "ProofExport.hoBetaEtaToRocq: lhs and rhs are not beta-eta equivalent"

      val fo = HoTerm.foSig hoSig

      fun renderTy (ty0 : HoTerm.ty, needParens : bool) : string =
        case ty0 of
          HoTerm.Base sid => rocqSortName (fo, sid)
        | HoTerm.Arrow (a, b) =>
            let
              val s = renderTy (a, true) ^ " -> " ^ renderTy (b, false)
            in
              if needParens then "(" ^ s ^ ")" else s
            end

      val allFree = ListSort.mergeUnique HoTerm.compareVar (HoTerm.freeVars lhs, HoTerm.freeVars rhs)
      val allMeta = ListSort.mergeUnique HoTerm.compareMeta (HoTerm.metaVars lhs, HoTerm.metaVars rhs)

      val (freeMap, freePairs) =
        let
          fun go ([], _, map0, revList) = (map0, List.rev revList)
            | go (v :: rest, idx, map0, revList) =
                let
                  val nm = "vf_" ^ Int.toString idx ^ "_" ^ encodeIdent (#name v)
                in
                  go (rest, idx + 1, HoVarMap.insert (map0, v, nm), (v, nm) :: revList)
                end
        in
          go (allFree, 0, HoVarMap.empty, [])
        end
      val (metaMap, metaPairs) =
        let
          fun go ([], _, map0, revList) = (map0, List.rev revList)
            | go (m :: rest, idx, map0, revList) =
                let
                  val nm = "vm_" ^ Int.toString idx ^ "_" ^ encodeIdent (#name m)
                in
                  go (rest, idx + 1, MetaMap.insert (map0, m, nm), (m, nm) :: revList)
                end
        in
          go (allMeta, 0, MetaMap.empty, [])
        end

      fun lookupBound (env : string list, k : int) : string =
        case (env, k) of
          (x :: _, 0) => x
        | (_ :: rest, n) =>
            if n > 0 then lookupBound (rest, n - 1)
            else raise Signature.LogicError "ProofExport.hoBetaEtaToRocq: negative de Bruijn index"
        | ([], _) =>
            raise Signature.LogicError "ProofExport.hoBetaEtaToRocq: dangling de Bruijn index"

      fun renderTerm (bEnv : string list, depth : int, tm : HoTerm.t, needParens : bool) : string =
        case tm of
          HoTerm.Bound k => lookupBound (bEnv, k)
        | HoTerm.Free v =>
            (case HoVarMap.find (freeMap, v) of
               SOME nm => nm
             | NONE => raise Signature.LogicError "ProofExport.hoBetaEtaToRocq: internal free var")
        | HoTerm.Meta m =>
            (case MetaMap.find (metaMap, m) of
               SOME nm => nm
             | NONE => raise Signature.LogicError "ProofExport.hoBetaEtaToRocq: internal meta var")
        | HoTerm.Const cid => rocqHoConstName (hoSig, cid)
        | HoTerm.Lam (hint, domTy, body) =>
            let
              val bName = "b_" ^ Int.toString depth ^ "_" ^ encodeIdent hint
              val bodyStr = renderTerm (bName :: bEnv, depth + 1, body, false)
              val s = "fun (" ^ bName ^ " : " ^ renderTy (domTy, false) ^ ") => " ^ bodyStr
            in
              if needParens then "(" ^ s ^ ")" else s
            end
        | HoTerm.App (f, a) =>
            let
              val fStr =
                case f of
                  HoTerm.App _ => renderTerm (bEnv, depth, f, false)
                | _ => renderTerm (bEnv, depth, f, true)
              val aStr = renderTerm (bEnv, depth, a, true)
              val s = fStr ^ " " ^ aStr
            in
              if needParens then "(" ^ s ^ ")" else s
            end

      val secName = rocqSectionName thmName
      val binders =
        List.map (fn (v : HoTerm.ho_var, nm) => "(" ^ nm ^ " : " ^ renderTy (#ty v, false) ^ ")") freePairs
        @ List.map (fn (m : HoTerm.meta_var, nm) => "(" ^ nm ^ " : " ^ renderTy (#ty m, false) ^ ")") metaPairs
      val introNames =
        List.map #2 freePairs @ List.map #2 metaPairs

      val lines : string list ref = ref ([] : string list)
      fun emit s = lines := s :: !lines

      val () = emit "(* Exported by Rune ProofExport (HO Beta-Eta Equality) for Rocq / Coq 9.3.0 *)\n"
      val () = emit ("Section " ^ secName ^ ".\n")
      val () =
        List.app
          (fn sid => emit ("  Variable " ^ rocqSortName (fo, sid) ^ " : Type.\n"))
          (Signature.sorts fo)
      val () =
        List.app
          (fn cid =>
             let
               val info = HoTerm.constInfo (hoSig, cid)
             in
               emit
                 ("  Variable " ^ rocqHoConstName (hoSig, cid)
                  ^ " : " ^ renderTy (#ty info, false) ^ ".\n")
             end)
          (HoTerm.consts hoSig)
      val forallPrefix =
        case binders of
          [] => ""
        | _ => "forall " ^ String.concatWith " " binders ^ ", "
      val () =
        emit
          ("  Theorem " ^ thmName ^ " : " ^ forallPrefix
           ^ "(" ^ renderTerm ([], 0, lhs, false) ^ ") = ("
           ^ renderTerm ([], 0, rhs, false) ^ ").\n")
      val () = emit "  Proof.\n"
      val () =
        case introNames of
          [] => ()
        | _ => emit ("    intros " ^ String.concatWith " " introNames ^ ".\n")
      val () = emit "    exact eq_refl.\n"
      val () = emit "  Qed.\n"
      val () = emit ("End " ^ secName ^ ".\n")
    in
      String.concat (List.rev (!lines))
    end

  (* ---- Graphviz DOT Helpers via lib/dot ---- *)

  fun safePrintTerm (sigPrimary : Signature.t, sigFallback : Signature.t, tm : Term.t) : string =
    Mixfix.printTerm Mixfix.defaultPrintOptions (sigPrimary, tm)
    handle Signature.LogicError _ =>
      (Mixfix.printTerm Mixfix.defaultPrintOptions (sigFallback, tm)
       handle Signature.LogicError _ => "<term>")

  fun formatPos (pos : Term.pos) : string =
    "[" ^ String.concatWith "." (List.map intToStr pos) ^ "]"

  (* ---- 6. folProofToDot ---- *)

  fun folProofToDot (sig0 : Signature.t, pf : Fol.refutation_proof) : string =
    let
      val pfSig = #sign pf
      val steps = #steps pf
      val nSteps = Vector.length steps

      fun fmtTerm tm = safePrintTerm (pfSig, sig0, tm)

      fun fmtAtom (a : Fol.atom) : string =
        case a of
          Fol.Pred (p, args) =>
            let
              val pName =
                (#name (Signature.symbolInfo (pfSig, p)))
                handle Signature.LogicError _ =>
                  ((#name (Signature.symbolInfo (sig0, p)))
                   handle Signature.LogicError _ => "P")
            in
              if List.null args then pName
              else pName ^ "(" ^ String.concatWith ", " (List.map fmtTerm args) ^ ")"
            end
        | Fol.Eq (s, t) => fmtTerm s ^ " = " ^ fmtTerm t

      fun fmtLit ({positive, atom} : Fol.literal) : string =
        if positive then fmtAtom atom
        else
          case atom of
            Fol.Eq (s, t) => fmtTerm s ^ " != " ^ fmtTerm t
          | Fol.Pred _ => "~" ^ fmtAtom atom

      fun fmtClause (lits : Fol.literal list) : string =
        case lits of
          [] => "[]"
        | _ => String.concatWith " \\/ " (List.map fmtLit lits)

      fun nodeId (cid : int) : string =
        if cid < 0 then "cn" ^ negMagStr cid else "c" ^ Int.toString cid

      fun whyLabel (w : Fol.justification) : string =
        case w of
          Fol.JInput lbl => "Input: " ^ lbl
        | Fol.JResolution (_, _, l1, l2, _) =>
            "Res(" ^ intToStr l1 ^ "," ^ intToStr l2 ^ ")"
        | Fol.JFactor (_, l1, l2, _) =>
            "Factor(" ^ intToStr l1 ^ "," ^ intToStr l2 ^ ")"
        | Fol.JSuperposition {pos, ...} => "Sup@" ^ formatPos pos
        | Fol.JEqResolution (_, l, _) => "EqRes(" ^ intToStr l ^ ")"
        | Fol.JEqFactor (_, l1, l2, _) =>
            "EqFactor(" ^ intToStr l1 ^ "," ^ intToStr l2 ^ ")"
        | Fol.JDemodulate (_, _, pos, _) => "Demod@" ^ formatPos pos

      fun mkEdge (src : string, dst : string, lbl : string, dashed : bool) : DotAst.stmt =
        let
          val attrs =
            DotAst.attr ("label", DotPrint.quotedText lbl)
            :: (if dashed then [DotAst.attr ("style", DotAst.Ident "dashed")] else [])
        in
          DotAst.EdgeStmt {
            head = DotAst.NodeEndpoint (DotAst.simpleNode src),
            rest = [(DotAst.DirectedOp, DotAst.NodeEndpoint (DotAst.simpleNode dst))],
            attrs = [attrs]
          }
        end

      fun collectSteps (i : int, revStmts : DotAst.stmt list) : DotAst.stmt list =
        if i >= nSteps then List.rev revStmts
        else
          let
            val {clause = {id, literals}, why} = Vector.sub (steps, i)
            val nid = nodeId id
            val clStr = fmtClause literals
            val wStr = whyLabel why
            val labelText = "C" ^ intToStr id ^ ": " ^ clStr ^ "\n[" ^ wStr ^ "]"
            val (shapeName, fillHex) =
              case (why, literals) of
                (_, []) => ("doubleoctagon", "#fde8e8")
              | (Fol.JInput _, _) => ("box", "#e8f4fd")
              | _ => ("ellipse", "#f4f4f4")
            val nodeSt =
              DotAst.NodeStmt {
                node = DotAst.simpleNode nid,
                attrs = [[
                  DotAst.attr ("label", DotPrint.quotedText labelText),
                  DotAst.attr ("shape", DotAst.Ident shapeName),
                  DotAst.attr ("style", DotAst.Ident "filled"),
                  DotAst.attr ("fillcolor", DotAst.Quoted fillHex)
                ]]
              }
            val edgeSts =
              case why of
                Fol.JInput _ => []
              | Fol.JResolution (p1, p2, _, _, _) =>
                  [mkEdge (nodeId p1, nid, "Res", false),
                   mkEdge (nodeId p2, nid, "Res", false)]
              | Fol.JFactor (p, _, _, _) =>
                  [mkEdge (nodeId p, nid, "Factor", false)]
              | Fol.JSuperposition {fromId, intoId, ...} =>
                  [mkEdge (nodeId fromId, nid, "Sup(from)", false),
                   mkEdge (nodeId intoId, nid, "Sup(into)", false)]
              | Fol.JEqResolution (p, _, _) =>
                  [mkEdge (nodeId p, nid, "EqRes", false)]
              | Fol.JEqFactor (p, _, _, _) =>
                  [mkEdge (nodeId p, nid, "EqFactor", false)]
              | Fol.JDemodulate (p, eqId, _, _) =>
                  [mkEdge (nodeId p, nid, "Demod", false),
                   mkEdge (nodeId eqId, nid, "Demod(eq)", true)]
          in
            collectSteps (i + 1, List.revAppend (nodeSt :: edgeSts, revStmts))
          end

      val headerStmts = [
        DotAst.GraphAttr (DotAst.attr ("rankdir", DotAst.Ident "TB")),
        DotAst.AttrStmt {
          target = DotAst.NodeTarget,
          attrs = [[
            DotAst.attr ("fontname", DotAst.Quoted "monospace"),
            DotAst.attr ("fontsize", DotAst.Numeral "10")
          ]]
        }
      ]
      val g : DotAst.graph = {
        strict = false,
        kind = DotAst.DigraphKind,
        id = SOME (DotAst.Ident "fol_refutation"),
        stmts = headerStmts @ collectSteps (0, [])
      }
    in
      DotPrint.toString g
    end

  (* ---- 7. kripkeModelToDot ---- *)

  fun kripkeModelToDot ({worlds, relations, valuation, rootWorld} : Modal.kripke_model) : string =
    let
      val valMap : StringSet.set IntMap.map =
        List.foldl
          (fn ((w, atoms), acc) =>
             let
               val prev =
                 case IntMap.find (acc, w) of
                   SOME s => s
                 | NONE => StringSet.empty
               val next = List.foldl (fn (a, s) => StringSet.add (s, a)) prev atoms
             in
               IntMap.insert (acc, w, next)
             end)
          IntMap.empty
          valuation

      fun wNodeId (w : int) : string =
        if w < 0 then "wn" ^ negMagStr w else "w" ^ Int.toString w

      val headerStmts = [
        DotAst.GraphAttr (DotAst.attr ("rankdir", DotAst.Ident "LR")),
        DotAst.AttrStmt {
          target = DotAst.NodeTarget,
          attrs = [[
            DotAst.attr ("fontname", DotAst.Quoted "monospace"),
            DotAst.attr ("fontsize", DotAst.Numeral "10")
          ]]
        }
      ]

      val nodeStmts =
        List.map
          (fn w =>
             let
               val atoms =
                 case IntMap.find (valMap, w) of
                   SOME s => StringSet.toList s
                 | NONE => []
               val atomsStr = "{" ^ String.concatWith ", " atoms ^ "}"
               val lbl = "w" ^ intToStr w ^ "\n" ^ atomsStr
               val shapeAttrs =
                 if w = rootWorld then
                   [DotAst.attr ("shape", DotAst.Ident "doublecircle"),
                    DotAst.attr ("style", DotAst.Ident "filled"),
                    DotAst.attr ("fillcolor", DotAst.Quoted "#fff3cd")]
                 else
                   [DotAst.attr ("shape", DotAst.Ident "circle")]
             in
               DotAst.NodeStmt {
                 node = DotAst.simpleNode (wNodeId w),
                 attrs = [DotAst.attr ("label", DotPrint.quotedText lbl) :: shapeAttrs]
               }
             end)
          worlds

      val edgeStmts =
        List.map
          (fn (ag, u, v) =>
             let
               val eLbl = if ag = "" then "R" else ag
             in
               DotAst.EdgeStmt {
                 head = DotAst.NodeEndpoint (DotAst.simpleNode (wNodeId u)),
                 rest = [(DotAst.DirectedOp, DotAst.NodeEndpoint (DotAst.simpleNode (wNodeId v)))],
                 attrs = [[DotAst.attr ("label", DotPrint.quotedText eLbl)]]
               }
             end)
          relations

      val g : DotAst.graph = {
        strict = false,
        kind = DotAst.DigraphKind,
        id = SOME (DotAst.Ident "kripke_model"),
        stmts = headerStmts @ nodeStmts @ edgeStmts
      }
    in
      DotPrint.toString g
    end

  (* ---- 8. bddToDot ---- *)

  fun bddToDot (mgr : Bdd.manager, varNames : (int * string) list, root : Bdd.node) : string =
    let
      val () =
        if not (Bdd.isValid (mgr, root)) then
          raise Signature.LogicError "ProofExport.bddToDot: invalid ROBDD node handle"
        else ()
      val nameMap = IntMap.fromList varNames
      val fTerm = Bdd.zero mgr

      fun varLabel (v : int) : string =
        case IntMap.find (nameMap, v) of
          SOME nm => nm
        | NONE => "x" ^ intToStr v

      val seen : int BddNodeTable.table = BddNodeTable.new 32
      val nextId : int ref = ref 2
      val revStmts : DotAst.stmt list ref = ref ([] : DotAst.stmt list)
      val emittedFalse : bool ref = ref false
      val emittedTrue : bool ref = ref false

      fun emit st = revStmts := st :: !revStmts

      fun visit (n : Bdd.node) : int =
        case Bdd.inspect (mgr, n) of
          NONE =>
            if n = fTerm then
              (if not (!emittedFalse) then
                 (emittedFalse := true;
                  emit (DotAst.NodeStmt {
                    node = DotAst.simpleNode "n0",
                    attrs = [[
                      DotAst.attr ("label", DotAst.Quoted "0"),
                      DotAst.attr ("shape", DotAst.Ident "box"),
                      DotAst.attr ("style", DotAst.Ident "filled"),
                      DotAst.attr ("fillcolor", DotAst.Quoted "#fde8e8")
                    ]]
                  }))
               else ();
               0)
            else
              (if not (!emittedTrue) then
                 (emittedTrue := true;
                  emit (DotAst.NodeStmt {
                    node = DotAst.simpleNode "n1",
                    attrs = [[
                      DotAst.attr ("label", DotAst.Quoted "1"),
                      DotAst.attr ("shape", DotAst.Ident "box"),
                      DotAst.attr ("style", DotAst.Ident "filled"),
                      DotAst.attr ("fillcolor", DotAst.Quoted "#e8fde8")
                    ]]
                  }))
               else ();
               1)
        | SOME (topVar, lo, hi) =>
            (case BddNodeTable.find (seen, n) of
               SOME id => id
             | NONE =>
                 let
                   val myId = !nextId
                   val () = nextId := myId + 1
                   val () = BddNodeTable.insert (seen, n, myId)
                   val loId = visit lo
                   val hiId = visit hi
                   val idStr = "n" ^ Int.toString myId
                 in
                   emit (DotAst.NodeStmt {
                     node = DotAst.simpleNode idStr,
                     attrs = [[
                       DotAst.attr ("label", DotPrint.quotedText (varLabel topVar)),
                       DotAst.attr ("shape", DotAst.Ident "circle")
                     ]]
                   });
                   emit (DotAst.EdgeStmt {
                     head = DotAst.NodeEndpoint (DotAst.simpleNode idStr),
                     rest = [(DotAst.DirectedOp, DotAst.NodeEndpoint (DotAst.simpleNode ("n" ^ Int.toString hiId)))],
                     attrs = [[DotAst.attr ("label", DotAst.Quoted "1"), DotAst.attr ("style", DotAst.Ident "solid")]]
                   });
                   emit (DotAst.EdgeStmt {
                     head = DotAst.NodeEndpoint (DotAst.simpleNode idStr),
                     rest = [(DotAst.DirectedOp, DotAst.NodeEndpoint (DotAst.simpleNode ("n" ^ Int.toString loId)))],
                     attrs = [[DotAst.attr ("label", DotAst.Quoted "0"), DotAst.attr ("style", DotAst.Ident "dashed")]]
                   });
                   myId
                 end)

      val _ = visit root

      val headerStmts = [
        DotAst.GraphAttr (DotAst.attr ("rankdir", DotAst.Ident "TB")),
        DotAst.AttrStmt {
          target = DotAst.NodeTarget,
          attrs = [[
            DotAst.attr ("fontname", DotAst.Quoted "monospace"),
            DotAst.attr ("fontsize", DotAst.Numeral "10")
          ]]
        }
      ]
      val g : DotAst.graph = {
        strict = false,
        kind = DotAst.DigraphKind,
        id = SOME (DotAst.Ident "robdd"),
        stmts = headerStmts @ List.rev (!revStmts)
      }
    in
      DotPrint.toString g
    end

  (* ---- 9. rewriteProofToDot ---- *)

  fun rewriteProofToDot (sig0 : Signature.t, {start, steps, finish} : Rewrite.rewrite_proof) : string =
    let
      val () = Term.validate (sig0, start)
      val () = Term.validate (sig0, finish)
      val totalSteps = List.length steps

      val startColor = if totalSteps = 0 then "#e8fde8" else "#e8f4fd"
      val startLbl = Mixfix.printTerm Mixfix.defaultPrintOptions (sig0, start)
      val startStmt =
        DotAst.NodeStmt {
          node = DotAst.simpleNode "t0",
          attrs = [[
            DotAst.attr ("label", DotPrint.quotedText startLbl),
            DotAst.attr ("style", DotAst.Ident "filled"),
            DotAst.attr ("fillcolor", DotAst.Quoted startColor)
          ]]
        }

      fun loop ([], _, revAcc) = List.rev revAcc
        | loop ({ruleName, pos, moduloAc, result, ...} :: rest, idx, revAcc) =
            let
              val () = Term.validate (sig0, result)
              val resLbl = Mixfix.printTerm Mixfix.defaultPrintOptions (sig0, result)
              val isLast = List.null rest
              val fillColor = if isLast then "#e8fde8" else "#f4f4f4"
              val edgeLbl =
                ruleName ^ " @ " ^ formatPos pos ^ (if moduloAc then " [AC]" else "")
              val prevNode = "t" ^ Int.toString (idx - 1)
              val curNode = "t" ^ Int.toString idx
              val nodeSt =
                DotAst.NodeStmt {
                  node = DotAst.simpleNode curNode,
                  attrs = [[
                    DotAst.attr ("label", DotPrint.quotedText resLbl),
                    DotAst.attr ("style", DotAst.Ident "filled"),
                    DotAst.attr ("fillcolor", DotAst.Quoted fillColor)
                  ]]
                }
              val edgeSt =
                DotAst.EdgeStmt {
                  head = DotAst.NodeEndpoint (DotAst.simpleNode prevNode),
                  rest = [(DotAst.DirectedOp, DotAst.NodeEndpoint (DotAst.simpleNode curNode))],
                  attrs = [[DotAst.attr ("label", DotPrint.quotedText edgeLbl)]]
                }
            in
              loop (rest, idx + 1, edgeSt :: nodeSt :: revAcc)
            end

      val headerStmts = [
        DotAst.GraphAttr (DotAst.attr ("rankdir", DotAst.Ident "TB")),
        DotAst.AttrStmt {
          target = DotAst.NodeTarget,
          attrs = [[
            DotAst.attr ("fontname", DotAst.Quoted "monospace"),
            DotAst.attr ("fontsize", DotAst.Numeral "10"),
            DotAst.attr ("shape", DotAst.Ident "box")
          ]]
        }
      ]
      val g : DotAst.graph = {
        strict = false,
        kind = DotAst.DigraphKind,
        id = SOME (DotAst.Ident "rewrite_proof"),
        stmts = headerStmts @ (startStmt :: loop (steps, 1, []))
      }
    in
      DotPrint.toString g
    end
end
