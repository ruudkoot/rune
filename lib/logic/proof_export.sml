(* Pure-text proof and graph exporters: self-contained Rocq / Coq 9.3.0 `.v`
   proof scripts for equational, rewrite, completion, propositional RUP, and
   simply-typed lambda beta-eta proofs, plus Graphviz DOT diagrams for FOL
   refutations, Kripke models, ROBDDs, and rewrite chains
   (docs/plans/lib/logic.md, M13). *)

(* Implements: PROOF_EXPORT *)
structure ProofExport :> PROOF_EXPORT =
struct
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

  fun avlInsert (cmp : 'k * 'k -> order) (tree : ('k, 'v) avl, key : 'k, value : 'v) : ('k, 'v) avl =
    case tree of
      Empty => Node (1, Empty, key, value, Empty)
    | Node (h, l, k, v, r) =>
        (case cmp (key, k) of
           LESS => avlBalance (avlInsert cmp (l, key, value), k, v, r)
         | GREATER => avlBalance (l, k, v, avlInsert cmp (r, key, value))
         | EQUAL => Node (h, l, key, value, r))

  fun avlKeys (tree : ('k, 'v) avl) : 'k list =
    let
      fun go (Empty, acc) = acc
        | go (Node (_, l, k, _, r), acc) = go (l, k :: go (r, acc))
    in
      go (tree, [])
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

  fun mergeSortedVars (xs : Term.var list, ys : Term.var list) : Term.var list =
    case (xs, ys) of
      ([], _) => ys
    | (_, []) => xs
    | (x :: xt, y :: yt) =>
        (case Term.compareVar (x, y) of
           LESS => x :: mergeSortedVars (xt, ys)
         | GREATER => y :: mergeSortedVars (xs, yt)
         | EQUAL => x :: mergeSortedVars (xt, yt))

  fun eqVarsOf (lhs : Term.t, rhs : Term.t) : Term.var list =
    mergeSortedVars (Term.vars lhs, Term.vars rhs)

  fun intToStr (n : int) : string =
    if n < 0 then "-" ^ Int.toString (~n) else Int.toString n

  (* ---- Injective Rocq Identifier Sanitization ---- *)

  val hexDigits : string = "0123456789abcdef"

  fun hexByte (n : int) : string =
    let
      val hi = (n div 16) mod 16
      val lo = n mod 16
    in
      String.str (String.sub (hexDigits, hi)) ^ String.str (String.sub (hexDigits, lo))
    end

  fun isAsciiLetter (c : char) : bool =
    (c >= #"a" andalso c <= #"z") orelse (c >= #"A" andalso c <= #"Z")

  fun isAsciiDigit (c : char) : bool =
    c >= #"0" andalso c <= #"9"

  fun isAsciiAlnum (c : char) : bool =
    isAsciiLetter c orelse isAsciiDigit c

  (* Strictly injective encoding into [A-Za-z0-9_]+:
     alnum -> itself; '_' -> "__"; any other byte -> "_xHH". *)
  fun encodeIdent (s : string) : string =
    let
      val n = String.size s
      fun loop (i : int, revAcc : string list) : string =
        if i >= n then String.concat (List.rev revAcc)
        else
          let
            val c = String.sub (s, i)
            val piece =
              if isAsciiAlnum c then String.str c
              else if c = #"_" then "__"
              else "_x" ^ hexByte (Char.ord c)
          in
            loop (i + 1, piece :: revAcc)
          end
    in
      if n = 0 then "empty" else loop (0, [])
    end

  val rocqReserved : string list = [
    "as", "at", "by", "cofix", "else", "end", "exists", "exists2", "fix",
    "for", "forall", "fun", "if", "IF", "in", "let", "match", "mod",
    "Prop", "return", "Set", "SProp", "then", "Type", "using", "where", "with",
    "Theorem", "Lemma", "Proof", "Qed", "Defined", "Admitted", "Section", "End",
    "Variable", "Variables", "Hypothesis", "Hypotheses", "Definition", "Axiom",
    "Parameter", "Inductive", "Fixpoint", "Record", "Require", "Import", "Export",
    "bool", "true", "false", "eq", "eq_refl", "eq_sym", "eq_trans", "f_equal",
    "False", "True", "I", "or", "or_introl", "or_intror", "and", "not", "S", "O"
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
            (isAsciiAlnum c orelse c = #"_") andalso allRest (i + 1)
          end
    in
      n > 0
      andalso (isAsciiLetter (String.sub (s, 0)) orelse String.sub (s, 0) = #"_")
      andalso allRest 1
      andalso not (List.exists (fn kw => kw = s) rocqReserved)
      andalso not (String.isPrefix "rune_" s)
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
        else "_in" ^ Int.toString (~(#index v))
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

  fun collectPfVars (pf : rocq_pf, acc : (Term.var, unit) avl) : (Term.var, unit) avl =
    let
      fun addTerm (tm : Term.t, s : (Term.var, unit) avl) : (Term.var, unit) avl =
        List.foldl (fn (v, a) => avlInsert Term.compareVar (a, v, ())) s (Term.vars tm)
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
         thmVarSet : (Term.var, unit) avl,
         tm : Term.t,
         needParens : bool) : string =
    case tm of
      Term.Var v =>
        (case avlLookup Term.compareVar (thmVarSet, v) of
           SOME () => rocqFoVarName (sig0, v)
         | NONE => rocqInhName (sig0, #sort v))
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

  fun renderEqProp (sig0 : Signature.t, thmVarSet : (Term.var, unit) avl, lhs : Term.t, rhs : Term.t)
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
         thmVarSet : (Term.var, unit) avl,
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
      val thmVarSet =
        List.foldl (fn (v, s) => avlInsert Term.compareVar (s, v, ())) Empty thmVars
      val allPfVars = avlKeys (collectPfVars (proof, Empty))
      val extraSorts =
        avlKeys
          (List.foldl
             (fn (v, acc) =>
                case avlLookup Term.compareVar (thmVarSet, v) of
                  SOME () => acc
                | NONE => avlInsert Signature.compareSort (acc, #sort v, ()))
             Empty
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
               val hVarSet =
                 List.foldl (fn (v, s) => avlInsert Term.compareVar (s, v, ())) Empty hVars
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

  fun flattenAcRight (f : Signature.symbol_id, tm : Term.t, acc : Term.t list) : Term.t list =
    case tm of
      Term.App (g, [a, b]) =>
        if g = f then flattenAcRight (f, a, flattenAcRight (f, b, acc))
        else tm :: acc
    | _ => tm :: acc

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
         ruleMap : (string, string * Term.var list * Term.t * Term.t) avl,
         curr : Term.t,
         {ruleName, pos, subst, moduloAc, result} : Rewrite.rewrite_step) : rocq_pf =
    case avlLookup String.compare (ruleMap, ruleName) of
      NONE =>
        raise Signature.LogicError ("ProofExport: unknown rewrite rule \"" ^ ruleName ^ "\"")
    | SOME (hName, rVars, rLhs, rRhs) =>
        let
          val instArgs = List.map (fn v => Term.applySubst (subst, Term.Var v)) rVars
          val rulePf = PHyp (hName, instArgs)
          val lhsInst = Term.applySubst (subst, rLhs)
          val rhsInst = Term.applySubst (subst, rRhs)
        in
          if not moduloAc then
            liftProofAtPos (curr, pos, rulePf)
          else
            let
              val subtm = Term.subtermAt (curr, pos)
              val resSub = Term.subtermAt (result, pos)
              val subPf =
                if acEqualTerms (sig0, subtm, lhsInst) andalso acEqualTerms (sig0, resSub, rhsInst) then
                  mkTransPf
                    (mkTransPf (proveAcEq (sig0, subtm, lhsInst), rulePf),
                     proveAcEq (sig0, rhsInst, resSub))
                else
                  (* Peterson-Stickel extended AC step: subtm =_AC f(lhsInst, rem) -> f(rhsInst, rem) =_AC resSub *)
                  (case (rLhs, subtm) of
                     (Term.App (f, [_, _]), Term.App (g, [_, _])) =>
                       if f = g andalso Signature.isAc (sig0, f) then
                         let
                           fun flatCanon t =
                             mergeSort Term.compare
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
                                 val p1 = proveAcEq (sig0, subtm, midL)
                                 val p2 = mkCongPf (f, [rulePf, PRefl remTerm])
                                 val p3 = proveAcEq (sig0, midR, resSub)
                               in
                                 mkTransPf (mkTransPf (p1, p2), p3)
                               end
                           | _ =>
                               raise Signature.LogicError
                                 "ProofExport: unable to reconstruct extended AC rewrite step"
                         end
                       else
                         raise Signature.LogicError
                           "ProofExport: unable to reconstruct AC rewrite step"
                   | _ =>
                       raise Signature.LogicError
                         "ProofExport: unable to reconstruct AC rewrite step")
            in
              liftProofAtPos (curr, pos, subPf)
            end
        end

  fun proveRewriteChain
        (sig0 : Signature.t,
         ruleMap : (string, string * Term.var list * Term.t * Term.t) avl,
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
          * (string, string * Term.var list * Term.t * Term.t) avl =
    let
      fun go ([], _, revHyps, map0) = (List.rev revHyps, map0)
        | go ({name, lhs, rhs} :: rest, idx, revHyps, map0) =
            let
              val hName = "rule_" ^ Int.toString idx ^ "_" ^ encodeIdent name
              val vs = eqVarsOf (lhs, rhs)
              val entry = (hName, vs, lhs, rhs)
            in
              go (rest, idx + 1, entry :: revHyps, avlInsert String.compare (map0, name, entry))
            end
    in
      go (rules, 0, [], Empty)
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
                if isAsciiDigit c then
                  go (i + 1, acc * 10 + (Char.ord c - Char.ord #"0"))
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

              fun proveOrderedStep (from, lbl, fwd, pos, sub, to) : rocq_pf =
                let
                  val (hName, vs, _, _) =
                    case avlLookup String.compare (ruleMap, lbl) of
                      SOME entry => entry
                    | NONE =>
                        (case parseULabel lbl of
                           SOME idx =>
                             if idx >= 0 andalso idx < Vector.length unorVec then
                               Vector.sub (unorVec, idx)
                             else
                               raise Signature.LogicError
                                 "ProofExport.eqProofToRocq: invalid unorientable index"
                         | NONE =>
                             let
                               fun findMatch [] =
                                     raise Signature.LogicError
                                       ("ProofExport.eqProofToRocq: matching equation not found for \"" ^ lbl ^ "\"")
                                 | findMatch (e :: es) =
                                     if matchesEntry (from, fwd, pos, sub, to, e) then e
                                     else findMatch es
                             in
                               findMatch unorHyps
                             end)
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

      fun clausePropList (lits : Sat.lit list) : string =
        case lits of
          [] => "False"
        | [l] => litProp l
        | l :: rest => "(" ^ litProp l ^ " \\/ " ^ clausePropList rest ^ ")"

      fun clauseProp (cl : Sat.clause) : string =
        clausePropList (Vector.foldr op:: [] cl)

      fun injectLit (idx : int, total : int, hExpr : string) : string =
        if total <= 1 then hExpr
        else if idx = 0 then "(or_introl " ^ hExpr ^ ")"
        else "(or_intror " ^ injectLit (idx - 1, total - 1, hExpr) ^ ")"

      (* Build `litProp l -> False` from a hypothesis `h` of `litProp (~l)` *)
      fun contraFn (l : Sat.lit, hContra : string) : string =
        if l > 0 then
          (* l is `x = true`, hContra has type `x = false` *)
          "(fun rune_h => rune_false_ne_true (eq_trans (eq_sym " ^ hContra ^ ") rune_h))"
        else
          (* l is `x = false`, hContra has type `x = true` *)
          "(fun rune_h => rune_true_ne_false (eq_trans (eq_sym " ^ hContra ^ ") rune_h))"

      (* Given a clause `cl` and a lookup of falsifying hyp for every lit <> targetOpt:
         - if targetOpt = NONE: derive `False` from `hClause`
         - if targetOpt = SOME u: derive `litProp u` from `hClause` *)
      fun deriveFromClause
            (lits : Sat.lit list,
             hClause : string,
             targetOpt : Sat.lit option,
             contraOf : Sat.lit -> string) : string =
        case targetOpt of
          NONE =>
            (case lits of
               [] => hClause
             | [l] => "(" ^ contraFn (l, contraOf l) ^ " " ^ hClause ^ ")"
             | l :: rest =>
                 deriveFromClause
                   (rest,
                    "(rune_or_elim_l _ _ " ^ hClause ^ " " ^ contraFn (l, contraOf l) ^ ")",
                    NONE,
                    contraOf))
        | SOME u =>
            let
              fun go (ls : Sat.lit list, curH : string, depth : int) : string =
                case ls of
                  [] => "(match " ^ curH ^ " with end)"
                | [l] =>
                    if l = u then curH
                    else "(match (" ^ contraFn (l, contraOf l) ^ " " ^ curH ^ ") with end)"
                | l :: rest =>
                    if l = u then
                      let
                        val hL = "ru_l" ^ Int.toString depth
                        val hR = "ru_r" ^ Int.toString depth
                      in
                        "(match " ^ curH ^ " with | or_introl " ^ hL ^ " => " ^ hL
                        ^ " | or_intror " ^ hR ^ " => " ^ go (rest, hR, depth + 1) ^ " end)"
                      end
                    else
                      go
                        (rest,
                         "(rune_or_elim_l _ _ " ^ curH ^ " " ^ contraFn (l, contraOf l) ^ ")",
                         depth + 1)
            in
              go (lits, hClause, 0)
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

      fun lookupContra (pairs : (Sat.lit * string) list) (l : Sat.lit) : string =
        let
          fun go [] =
                raise Signature.LogicError "ProofExport.satRupToRocq: internal missing contra hyp"
            | go ((k, h) :: rest) = if k = l then h else go rest
        in
          go pairs
        end

      fun buildLemmaProofExpr
            (lemmaLits : Sat.lit list,
             assumed : (int * Sat.lit * string) list,
             propSteps : (string * Sat.lit * string * Sat.lit list * (Sat.lit * string) list) list,
             outcome : prop_outcome) : string =
        let
          val totalLits = List.length lemmaLits
          val conflictExpr =
            case outcome of
              POConflict (cName, cLits, contras) =>
                deriveFromClause (cLits, cName, NONE, lookupContra contras)
            | POTautology (l, prevH, newH) =>
                (* prevH proves `litProp l`, newH proves `litProp (~l)` *)
                "(" ^ contraFn (l, newH) ^ " " ^ prevH ^ ")"

          val initialNeeded : (string, unit) avl =
            case outcome of
              POConflict (_, _, contras) =>
                List.foldl (fn ((_, h), s) => avlInsert String.compare (s, h, ())) Empty contras
            | POTautology (_, prevH, newH) =>
                avlInsert String.compare (avlInsert String.compare (Empty, prevH, ()), newH, ())

          fun pruneSteps ([], _, acc) = acc
            | pruneSteps ((st as (uName, _, _, _, contras)) :: rest, needed, acc) =
                (case avlLookup String.compare (needed, uName) of
                   NONE => pruneSteps (rest, needed, acc)
                 | SOME () =>
                     let
                       val needed' =
                         List.foldl
                           (fn ((_, h), s) => avlInsert String.compare (s, h, ()))
                           needed
                           contras
                     in
                       pruneSteps (rest, needed', st :: acc)
                     end)

          val usedSteps = pruneSteps (List.rev propSteps, initialNeeded, [])

          val propBody =
            List.foldr
              (fn ((uName, uLit, cName, cLits, contras), inner) =>
                 "let " ^ uName ^ " : " ^ litProp uLit ^ " := "
                 ^ deriveFromClause (cLits, cName, SOME uLit, lookupContra contras)
                 ^ " in " ^ inner)
              (if totalLits = 0 then conflictExpr
               else "(match " ^ conflictExpr ^ " with end)")
              usedSteps

          fun wrapAssumes [] = propBody
            | wrapAssumes ((idx, l, hNeg) :: rest) =
                let
                  val v = if l > 0 then l else ~l
                  val hPos = "Hp_lit_" ^ Int.toString idx
                  val winExpr = injectLit (idx, totalLits, hPos)
                  val inner = wrapAssumes rest
                in
                  if l > 0 then
                    "(rune_case_bool " ^ varName v ^ " _ (fun " ^ hPos ^ " => " ^ winExpr
                    ^ ") (fun " ^ hNeg ^ " => " ^ inner ^ "))"
                  else
                    "(rune_case_bool " ^ varName v ^ " _ (fun " ^ hNeg ^ " => " ^ inner
                    ^ ") (fun " ^ hPos ^ " => " ^ winExpr ^ "))"
                end
        in
          wrapAssumes assumed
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
      val varBinders =
        if numVars = 0 then ""
        else
          "forall "
          ^ String.concatWith " "
              (List.tabulate (numVars, fn i => "(" ^ varName (i + 1) ^ " : bool)"))
          ^ ", "
      val clauseArrows =
        String.concat
          (List.tabulate (nInput, fn i => clauseProp (Vector.sub (clauses, i)) ^ " -> "))
      val () = emit ("  Theorem " ^ thmName ^ " : " ^ varBinders ^ clauseArrows ^ "False.\n")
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
              val expr = buildLemmaProofExpr (lits, assumed, propSteps, outcome)
            in
              if List.null lits then
                emit ("    exact (" ^ expr ^ ").\n")
              else
                let
                  val hLem = "Hl_" ^ Int.toString idx
                  val () =
                    emit
                      ("    assert (" ^ hLem ^ " : " ^ clausePropList lits
                       ^ ") by exact (" ^ expr ^ ").\n")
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

      fun mergeSorted (cmp : 'a * 'a -> order) (xs : 'a list, ys : 'a list) : 'a list =
        case (xs, ys) of
          ([], _) => ys
        | (_, []) => xs
        | (x :: xt, y :: yt) =>
            (case cmp (x, y) of
               LESS => x :: mergeSorted cmp (xt, ys)
             | GREATER => y :: mergeSorted cmp (xs, yt)
             | EQUAL => x :: mergeSorted cmp (xt, yt))

      val allFree = mergeSorted HoTerm.compareVar (HoTerm.freeVars lhs, HoTerm.freeVars rhs)
      val allMeta = mergeSorted HoTerm.compareMeta (HoTerm.metaVars lhs, HoTerm.metaVars rhs)

      fun indexVars (cmp, prefix, getName, xs) =
        let
          fun go ([], _, map0, revList) = (map0, List.rev revList)
            | go (v :: rest, idx, map0, revList) =
                let
                  val nm = prefix ^ Int.toString idx ^ "_" ^ encodeIdent (getName v)
                in
                  go (rest, idx + 1, avlInsert cmp (map0, v, nm), (v, nm) :: revList)
                end
        in
          go (xs, 0, Empty, [])
        end

      val (freeMap, freePairs) =
        indexVars (HoTerm.compareVar, "vf_", fn v : HoTerm.ho_var => #name v, allFree)
      val (metaMap, metaPairs) =
        indexVars (HoTerm.compareMeta, "vm_", fn m : HoTerm.meta_var => #name m, allMeta)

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
            (case avlLookup HoTerm.compareVar (freeMap, v) of
               SOME nm => nm
             | NONE => raise Signature.LogicError "ProofExport.hoBetaEtaToRocq: internal free var")
        | HoTerm.Meta m =>
            (case avlLookup HoTerm.compareMeta (metaMap, m) of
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

  (* ---- Graphviz DOT Escaping & Helpers ---- *)

  fun escapeDot (s : string) : string =
    let
      val n = String.size s
      fun loop (i : int, revAcc : string list) : string =
        if i >= n then String.concat (List.rev revAcc)
        else
          let
            val c = String.sub (s, i)
            val piece =
              case c of
                #"\"" => "\\\""
              | #"\\" => "\\\\"
              | #"\n" => "\\n"
              | #"\r" => "\\r"
              | #"\t" => "\\t"
              | _ => String.str c
          in
            loop (i + 1, piece :: revAcc)
          end
    in
      loop (0, [])
    end

  fun safePrintTerm (sigPrimary : Signature.t, sigFallback : Signature.t, tm : Term.t) : string =
    Mixfix.printTerm Mixfix.defaultPrintOptions (sigPrimary, tm)
    handle Signature.LogicError _ =>
      (Mixfix.printTerm Mixfix.defaultPrintOptions (sigFallback, tm)
       handle Signature.LogicError _ => "<term>")

  fun formatPos (pos : Term.pos) : string =
    "[" ^ String.concatWith "." (List.map Int.toString pos) ^ "]"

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
        if cid < 0 then "cn" ^ Int.toString (~cid) else "c" ^ Int.toString cid

      fun whyLabel (w : Fol.justification) : string =
        case w of
          Fol.JInput lbl => "Input: " ^ lbl
        | Fol.JResolution (_, _, l1, l2, _) =>
            "Res(" ^ Int.toString l1 ^ "," ^ Int.toString l2 ^ ")"
        | Fol.JFactor (_, l1, l2, _) =>
            "Factor(" ^ Int.toString l1 ^ "," ^ Int.toString l2 ^ ")"
        | Fol.JSuperposition {pos, ...} => "Sup@" ^ formatPos pos
        | Fol.JEqResolution (_, l, _) => "EqRes(" ^ Int.toString l ^ ")"
        | Fol.JEqFactor (_, l1, l2, _) =>
            "EqFactor(" ^ Int.toString l1 ^ "," ^ Int.toString l2 ^ ")"
        | Fol.JDemodulate (_, _, pos, _) => "Demod@" ^ formatPos pos

      val out : string list ref = ref ([] : string list)
      fun emit s = out := s :: !out

      val () = emit "digraph fol_refutation {\n"
      val () = emit "  rankdir=TB;\n"
      val () = emit "  node [fontname=\"monospace\", fontsize=10];\n"

      fun emitStep (i : int) : unit =
        if i >= nSteps then ()
        else
          let
            val {clause = {id, literals}, why} = Vector.sub (steps, i)
            val nid = nodeId id
            val clStr = fmtClause literals
            val wStr = whyLabel why
            val labelText = escapeDot ("C" ^ Int.toString id ^ ": " ^ clStr ^ "\n[" ^ wStr ^ "]")
            val styleAttr =
              case (why, literals) of
                (_, []) => "shape=doubleoctagon, style=filled, fillcolor=\"#fde8e8\""
              | (Fol.JInput _, _) => "shape=box, style=filled, fillcolor=\"#e8f4fd\""
              | _ => "shape=ellipse, style=filled, fillcolor=\"#f4f4f4\""
            val () = emit ("  " ^ nid ^ " [label=\"" ^ labelText ^ "\", " ^ styleAttr ^ "];\n")
            val () =
              case why of
                Fol.JInput _ => ()
              | Fol.JResolution (p1, p2, _, _, _) =>
                  (emit ("  " ^ nodeId p1 ^ " -> " ^ nid ^ " [label=\"Res\"];\n");
                   emit ("  " ^ nodeId p2 ^ " -> " ^ nid ^ " [label=\"Res\"];\n"))
              | Fol.JFactor (p, _, _, _) =>
                  emit ("  " ^ nodeId p ^ " -> " ^ nid ^ " [label=\"Factor\"];\n")
              | Fol.JSuperposition {fromId, intoId, ...} =>
                  (emit ("  " ^ nodeId fromId ^ " -> " ^ nid ^ " [label=\"Sup(from)\"];\n");
                   emit ("  " ^ nodeId intoId ^ " -> " ^ nid ^ " [label=\"Sup(into)\"];\n"))
              | Fol.JEqResolution (p, _, _) =>
                  emit ("  " ^ nodeId p ^ " -> " ^ nid ^ " [label=\"EqRes\"];\n")
              | Fol.JEqFactor (p, _, _, _) =>
                  emit ("  " ^ nodeId p ^ " -> " ^ nid ^ " [label=\"EqFactor\"];\n")
              | Fol.JDemodulate (p, eqId, _, _) =>
                  (emit ("  " ^ nodeId p ^ " -> " ^ nid ^ " [label=\"Demod\"];\n");
                   emit ("  " ^ nodeId eqId ^ " -> " ^ nid ^ " [label=\"Demod(eq)\", style=dashed];\n"))
          in
            emitStep (i + 1)
          end

      val () = emitStep 0
      val () = emit "}\n"
    in
      String.concat (List.rev (!out))
    end

  (* ---- 7. kripkeModelToDot ---- *)

  fun kripkeModelToDot ({worlds, relations, valuation, rootWorld} : Modal.kripke_model) : string =
    let
      val valMap =
        List.foldl (fn ((w, atoms), acc) => avlInsert Int.compare (acc, w, atoms)) Empty valuation

      fun wNodeId (w : int) : string =
        if w < 0 then "wn" ^ Int.toString (~w) else "w" ^ Int.toString w

      val out : string list ref = ref ([] : string list)
      fun emit s = out := s :: !out

      val () = emit "digraph kripke_model {\n"
      val () = emit "  rankdir=LR;\n"
      val () = emit "  node [fontname=\"monospace\", fontsize=10];\n"

      val () =
        List.app
          (fn w =>
             let
               val atoms =
                 case avlLookup Int.compare (valMap, w) of
                   SOME xs => xs
                 | NONE => []
               val atomsStr = "{" ^ String.concatWith ", " atoms ^ "}"
               val lbl = escapeDot ("w" ^ intToStr w ^ "\n" ^ atomsStr)
               val attrs =
                 if w = rootWorld then
                   "shape=doublecircle, style=filled, fillcolor=\"#fff3cd\""
                 else
                   "shape=circle"
             in
               emit ("  " ^ wNodeId w ^ " [label=\"" ^ lbl ^ "\", " ^ attrs ^ "];\n")
             end)
          worlds

      val () =
        List.app
          (fn (ag, u, v) =>
             let
               val eLbl = escapeDot (if ag = "" then "R" else ag)
             in
               emit ("  " ^ wNodeId u ^ " -> " ^ wNodeId v ^ " [label=\"" ^ eLbl ^ "\"];\n")
             end)
          relations

      val () = emit "}\n"
    in
      String.concat (List.rev (!out))
    end

  (* ---- 8. bddToDot ---- *)

  fun bddToDot (mgr : Sat.bdd_mgr, varNames : (int * string) list, root : Sat.bdd_node) : string =
    let
      val nameMap =
        List.foldl (fn ((v, nm), acc) => avlInsert Int.compare (acc, v, nm)) Empty varNames
      val fTerm = Sat.bddFalse mgr
      val tTerm = Sat.bddTrue mgr

      fun varLabel (v : int) : string =
        case avlLookup Int.compare (nameMap, v) of
          SOME nm => nm
        | NONE => "x" ^ Int.toString v

      val seen : (Sat.bdd_node * int) list ref = ref ([] : (Sat.bdd_node * int) list)
      val nextId : int ref = ref 2
      val out : string list ref = ref ([] : string list)
      val emittedFalse : bool ref = ref false
      val emittedTrue : bool ref = ref false

      fun emit s = out := s :: !out

      fun lookupSeen (n : Sat.bdd_node) : int option =
        let
          fun go [] = NONE
            | go ((k, id) :: rest) =
                if Sat.bddEquiv (k, n) then SOME id else go rest
        in
          go (!seen)
        end

      fun visit (n : Sat.bdd_node) : int =
        if Sat.bddEquiv (n, fTerm) then
          (if not (!emittedFalse) then
             (emittedFalse := true;
              emit "  n0 [label=\"0\", shape=box, style=filled, fillcolor=\"#fde8e8\"];\n")
           else ();
           0)
        else if Sat.bddEquiv (n, tTerm) then
          (if not (!emittedTrue) then
             (emittedTrue := true;
              emit "  n1 [label=\"1\", shape=box, style=filled, fillcolor=\"#e8fde8\"];\n")
           else ();
           1)
        else
          case lookupSeen n of
            SOME id => id
          | NONE =>
              let
                val myId = !nextId
                val () = nextId := myId + 1
                val () = seen := (n, myId) :: !seen
                val topVar =
                  case Sat.bddAnySat (mgr, n) of
                    SOME ((v, _) :: _) => v
                  | _ =>
                      raise Signature.LogicError
                        "ProofExport.bddToDot: internal non-terminal ROBDD has no top variable"
                val lo = Sat.bddRestrict (mgr, n, topVar, false)
                val hi = Sat.bddRestrict (mgr, n, topVar, true)
                val loId = visit lo
                val hiId = visit hi
                val idStr = "n" ^ Int.toString myId
              in
                emit ("  " ^ idStr ^ " [label=\"" ^ escapeDot (varLabel topVar) ^ "\", shape=circle];\n");
                emit ("  " ^ idStr ^ " -> n" ^ Int.toString hiId ^ " [label=\"1\", style=solid];\n");
                emit ("  " ^ idStr ^ " -> n" ^ Int.toString loId ^ " [label=\"0\", style=dashed];\n");
                myId
              end

      val () = emit "digraph robdd {\n"
      val () = emit "  rankdir=TB;\n"
      val () = emit "  node [fontname=\"monospace\", fontsize=10];\n"
      val _ = visit root
      val () = emit "}\n"
    in
      String.concat (List.rev (!out))
    end

  (* ---- 9. rewriteProofToDot ---- *)

  fun rewriteProofToDot (sig0 : Signature.t, {start, steps, finish} : Rewrite.rewrite_proof) : string =
    let
      val () = Term.validate (sig0, start)
      val () = Term.validate (sig0, finish)
      val totalSteps = List.length steps

      val out : string list ref = ref ([] : string list)
      fun emit s = out := s :: !out

      val () = emit "digraph rewrite_proof {\n"
      val () = emit "  rankdir=TB;\n"
      val () = emit "  node [fontname=\"monospace\", fontsize=10, shape=box];\n"

      val startColor = if totalSteps = 0 then "#e8fde8" else "#e8f4fd"
      val startLbl = escapeDot (Mixfix.printTerm Mixfix.defaultPrintOptions (sig0, start))
      val () = emit ("  t0 [label=\"" ^ startLbl ^ "\", style=filled, fillcolor=\"" ^ startColor ^ "\"];\n")

      fun loop ([], _) = ()
        | loop ({ruleName, pos, moduloAc, result, ...} :: rest, idx) =
            let
              val () = Term.validate (sig0, result)
              val resLbl = escapeDot (Mixfix.printTerm Mixfix.defaultPrintOptions (sig0, result))
              val isLast = List.null rest
              val nodeAttrs =
                if isLast then "style=filled, fillcolor=\"#e8fde8\""
                else "style=filled, fillcolor=\"#f4f4f4\""
              val edgeLbl =
                escapeDot
                  (ruleName ^ " @ " ^ formatPos pos ^ (if moduloAc then " [AC]" else ""))
              val prevNode = "t" ^ Int.toString (idx - 1)
              val curNode = "t" ^ Int.toString idx
            in
              emit ("  " ^ curNode ^ " [label=\"" ^ resLbl ^ "\", " ^ nodeAttrs ^ "];\n");
              emit ("  " ^ prevNode ^ " -> " ^ curNode ^ " [label=\"" ^ edgeLbl ^ "\"];\n");
              loop (rest, idx + 1)
            end

      val () = loop (steps, 1)
      val () = emit "}\n"
    in
      String.concat (List.rev (!out))
    end
end
