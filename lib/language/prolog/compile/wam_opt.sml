(* WAM-lite clause indexing, mode inference, and CFG/peephole optimization
   (wam_opt_sig.sml; docs/plans/performance/dynamic-frontends.md, M8).

   Provides:
   1. `emitMultiIndex`: multi-argument and nested compound/list clause indexing
      preserving ISO clause order, choice points, and cut semantics.
   2. `inferModes`: whole-program per-parameter mode inference (`ModeIn`,
      `ModeOut`, `ModeAny`) for `Det`/`Semidet` procedures.
   3. `optimizeProc`: jump threading, single-predecessor block merging, trivial
      switch collapse, local copy propagation, dead pure-write elimination,
      and unreachable block elimination.
   4. `optimizeProgram`: whole-program CFG optimization and reachability-based
      dead-predicate pruning.

   Implements: WAM_OPT *)
structure WamOpt :> WAM_OPT =
struct
  structure A = PlAst
  structure S = PlSource
  structure W = Wam

  type index_clause = {
    headArgs : A.term list,
    label : int
  }

  type index_ctx = {
    arity : int,
    internAtom : string -> int,
    internFunctor : int * int -> int,
    freshLbl : unit -> int,
    freshReg : unit -> int,
    emitSingleBlock : int * W.instr list -> unit,
    emitChoiceChain : int list -> int
  }

  datatype arg_mode =
      ModeIn
    | ModeOut
    | ModeAny

  type proc_modes = {
    pi : W.pi,
    det : W.det,
    args : arg_mode list
  }

  (* ---- Multi-argument and deep clause indexing ---- *)

  datatype index_key =
      KVar
    | KAtom of int
    | KInt of IntInf.int
    | KFloat of real
    | KList
    | KStruct of int
    | KOther

  fun keyEq (KVar, KVar) = true
    | keyEq (KAtom a, KAtom b) = a = b
    | keyEq (KInt a, KInt b) = a = b
    | keyEq (KFloat a, KFloat b) = Real.== (a, b)
    | keyEq (KList, KList) = true
    | keyEq (KStruct a, KStruct b) = a = b
    | keyEq (KOther, KOther) = true
    | keyEq _ = false

  fun classifyAst (icx : index_ctx, t : A.term) : index_key =
    case t of
      A.Var _ => KVar
    | A.Anon _ => KVar
    | A.Atom (s, _) => KAtom (#internAtom icx s)
    | A.Compound (s, [], _) => KAtom (#internAtom icx s)
    | A.Int (z, _) => KInt z
    | A.Float (f, _) => KFloat f
    | A.Compound (".", [_, _], _) => KList
    | A.Compound (s, args, _) => KStruct (#internFunctor icx (#internAtom icx s, List.length args))
    | A.String _ => KOther
    | A.Rat _ => KOther
    | A.Dict _ => KOther

  type cand_entry = {
    clause : index_clause,
    termMap : (int * A.term) list
  }

  fun lookupAst (m : (int * A.term) list, reg : int) : A.term =
    case List.find (fn (r, _) => r = reg) m of
      SOME (_, t) => t
    | NONE => A.Anon S.noSpan

  fun groupIntKeys (pairs : (int * cand_entry) list) : (int * cand_entry list) list =
    let
      fun add ((k, e), []) = [(k, [e])]
        | add ((k, e), (k0, es) :: rest) =
            if k = k0 then (k0, es @ [e]) :: rest
            else (k0, es) :: add ((k, e), rest)
    in
      List.foldl add [] pairs
    end

  fun groupIntInfKeys (pairs : (IntInf.int * cand_entry) list) : (IntInf.int * cand_entry list) list =
    let
      fun add ((k, e), []) = [(k, [e])]
        | add ((k, e), (k0, es) :: rest) =
            if k = k0 then (k0, es @ [e]) :: rest
            else (k0, es) :: add ((k, e), rest)
    in
      List.foldl add [] pairs
    end

  datatype 'a clause_group =
      VarGroup of cand_entry
    | IndexGroup of (index_key * cand_entry) list

  fun partitionGroups (items : (index_key * cand_entry) list) : cand_entry clause_group list =
    let
      fun finishRun ([], acc) = acc
        | finishRun (runRev, acc) = IndexGroup (List.rev runRev) :: acc
      fun go ([], runRev, acc) = List.rev (finishRun (runRev, acc))
        | go ((KVar, e) :: rest, runRev, acc) =
            go (rest, [], VarGroup e :: finishRun (runRev, acc))
        | go (item :: rest, runRev, acc) =
            go (rest, item :: runRev, acc)
    in
      go (items, [], [])
    end

  (* Score a candidate register across `entries`. Returns NONE if all `KVar`.
     Otherwise returns `(worstBucketSize, numVars, ~distinctBuckets, reg)` -- lower is better. *)
  fun scoreRegister (icx : index_ctx, entries : cand_entry list, reg : int)
                    : (int * int * int * int * index_key list) option =
    let
      val keys = List.map (fn e => classifyAst (icx, lookupAst (#termMap e, reg))) entries
      val nonVars = List.filter (fn k => case k of KVar => false | _ => true) keys
    in
      if List.null nonVars then NONE
      else
        let
          val numVars = List.length keys - List.length nonVars
          fun addDistinct (k, acc) =
            if List.exists (fn (k0, _) => keyEq (k, k0)) acc then
              List.map (fn (k0, c) => if keyEq (k, k0) then (k0, c + 1) else (k0, c)) acc
            else (k, 1) :: acc
          val counts = List.foldl addDistinct [] nonVars
          val maxConcrete = List.foldl (fn ((_, c), m) => Int.max (c, m)) 0 counts
          val distinctBuckets = List.length counts
          val worstBucket = maxConcrete + numVars
        in
          SOME (worstBucket, numVars, ~distinctBuckets, reg, keys)
        end
    end

  fun betterScore ((w1, v1, d1, r1, _), (w2, v2, d2, r2, _)) =
    w1 < w2
    orelse (w1 = w2 andalso (v1 < v2
      orelse (v1 = v2 andalso (d1 < d2
        orelse (d1 = d2 andalso r1 < r2)))))

  fun pickBestReg (icx : index_ctx, availRegs : int list, entries : cand_entry list)
                  : (int * index_key list) option =
    let
      fun go ([], best) = best
        | go (r :: rs, best) =
            case scoreRegister (icx, entries, r) of
              NONE => go (rs, best)
            | SOME sc =>
                case best of
                  NONE => go (rs, SOME sc)
                | SOME b => go (rs, if betterScore (sc, b) then SOME sc else SOME b)
    in
      case go (availRegs, NONE) of
        NONE => NONE
      | SOME (_, _, _, r, keys) => SOME (r, keys)
    end

  fun removeReg (reg : int, regs : int list) : int list =
    List.filter (fn r => r <> reg) regs

  fun emitMultiIndex (icx : index_ctx, clauses : index_clause list) : int =
    let
      val arity = #arity icx
      fun makeInitialEntry (c : index_clause) : cand_entry =
        let
          fun go ([], _, acc) = List.rev acc
            | go (t :: ts, i, acc) =
                if i >= arity then List.rev acc
                else go (ts, i + 1, (i, t) :: acc)
        in
          {clause = c, termMap = go (#headArgs c, 0, [])}
        end

      val initEntries = List.map makeInitialEntry clauses
      val initRegs = List.tabulate (arity, fn i => i)

      fun anyDiscriminates (es : cand_entry list, reg : int) : bool =
        List.exists (fn e =>
          case classifyAst (icx, lookupAst (#termMap e, reg)) of
            KVar => false
          | _ => true) es

      fun emitNode (depth : int, availRegs : int list, entries : cand_entry list) : int =
        case entries of
          [] =>
            let val l = #freshLbl icx () in
              #emitSingleBlock icx (l, [W.Fail]);
              l
            end
        | [e] => #label (#clause e)
        | _ =>
            if List.null availRegs then
              #emitChoiceChain icx (List.map (fn e => #label (#clause e)) entries)
            else
              case pickBestReg (icx, availRegs, entries) of
                NONE =>
                  #emitChoiceChain icx (List.map (fn e => #label (#clause e)) entries)
              | SOME (bestReg, bestKeys) =>
                  let
                    val restRegs = removeReg (bestReg, availRegs)
                    val paired = ListPair.zip (bestKeys, entries)
                    val groups = partitionGroups paired
                    val groupLbls =
                      List.map
                        (fn VarGroup e => #label (#clause e)
                          | IndexGroup es => emitIndexGroup (depth, bestReg, restRegs, es))
                        groups
                  in
                    #emitChoiceChain icx groupLbls
                  end

      and emitListSub (depth : int, listReg : int, restRegs : int list, es : cand_entry list) : int =
        if List.length es <= 1 then emitNode (depth, restRegs, es)
        else if depth >= 1 then emitNode (depth, restRegs, es)
        else
          let
            val rH = #freshReg icx ()
            val rT = #freshReg icx ()
            val es' =
              List.map (fn e =>
                case lookupAst (#termMap e, listReg) of
                  A.Compound (".", [hAst, tAst], _) =>
                    {clause = #clause e, termMap = (rH, hAst) :: (rT, tAst) :: #termMap e}
                | _ => e) es
            val hasChildKey = anyDiscriminates (es', rH) orelse anyDiscriminates (es', rT)
          in
            if not hasChildKey then
              emitNode (depth, restRegs, es)
            else
              let
                val childRegs =
                  (if anyDiscriminates (es', rH) then [rH] else [])
                  @ (if anyDiscriminates (es', rT) then [rT] else [])
                val subLbl = emitNode (depth + 1, restRegs @ childRegs, es')
                val lList = #freshLbl icx ()
              in
                #emitSingleBlock icx (lList, [W.GetList (listReg, rH, rT), W.Jump subLbl]);
                lList
              end
          end

      and emitStrSub (depth : int, strReg : int, fid : int, restRegs : int list, es : cand_entry list) : int =
        if List.length es <= 1 then emitNode (depth, restRegs, es)
        else if depth >= 1 then emitNode (depth, restRegs, es)
        else
          let
            val ar =
              case es of
                [] => 0
              | e :: _ =>
                  (case lookupAst (#termMap e, strReg) of
                     A.Compound (_, args, _) => List.length args
                   | _ => 0)
          in
            if ar <= 0 then emitNode (depth, restRegs, es)
            else
              let
                val rArgs = List.tabulate (ar, fn _ => #freshReg icx ())
                val es' =
                  List.map (fn e =>
                    case lookupAst (#termMap e, strReg) of
                      A.Compound (_, childAsts, _) =>
                        if List.length childAsts = ar then
                          let val extra = ListPair.zip (rArgs, childAsts) in
                            {clause = #clause e, termMap = extra @ #termMap e}
                          end
                        else e
                    | _ => e) es
                val childRegs = List.filter (fn r => anyDiscriminates (es', r)) rArgs
              in
                if List.null childRegs then
                  emitNode (depth, restRegs, es)
                else
                  let
                    val subLbl = emitNode (depth + 1, restRegs @ childRegs, es')
                    val lStr = #freshLbl icx ()
                  in
                    #emitSingleBlock icx (lStr, [W.GetStr (fid, ar, strReg, rArgs), W.Jump subLbl]);
                    lStr
                  end
              end
          end

      and emitIndexGroup (depth : int, reg : int, restRegs : int list, es : (index_key * cand_entry) list) : int =
        case es of
          [(_, e)] => #label (#clause e)
        | _ =>
            let
              val allEntries = List.map #2 es
              val lVar = SOME (emitNode (depth, restRegs, allEntries))

              val atomPairs =
                List.mapPartial (fn (KAtom a, e) => SOME (a, e) | _ => NONE) es
              val intPairs =
                List.mapPartial (fn (KInt z, e) => SOME (z, e) | _ => NONE) es
              val floatEntries =
                List.mapPartial (fn (KFloat _, e) => SOME e | _ => NONE) es
              val listEntries =
                List.mapPartial (fn (KList, e) => SOME e | _ => NONE) es
              val structPairs =
                List.mapPartial (fn (KStruct f, e) => SOME (f, e) | _ => NONE) es
              val otherEntries =
                List.mapPartial (fn (KOther, e) => SOME e | _ => NONE) es

              val atomGroups = groupIntKeys atomPairs
              val intGroups = groupIntInfKeys intPairs
              val structGroups = groupIntKeys structPairs

              val lAtom =
                case atomGroups of
                  [] => NONE
                | [(_, sub)] => SOME (emitNode (depth, restRegs, sub))
                | _ =>
                    let
                      val table = List.map (fn (a, sub) => (a, emitNode (depth, restRegs, sub))) atomGroups
                      val lSw = #freshLbl icx ()
                    in
                      #emitSingleBlock icx (lSw, [W.SwitchOnConst {arg = reg, atoms = table, ints = [], default = NONE}]);
                      SOME lSw
                    end

              val lInt =
                case intGroups of
                  [] => NONE
                | [(_, sub)] => SOME (emitNode (depth, restRegs, sub))
                | _ =>
                    let
                      val table = List.map (fn (z, sub) => (z, emitNode (depth, restRegs, sub))) intGroups
                      val lSw = #freshLbl icx ()
                    in
                      #emitSingleBlock icx (lSw, [W.SwitchOnConst {arg = reg, atoms = [], ints = table, default = NONE}]);
                      SOME lSw
                    end

              val lFloat =
                if List.null floatEntries then NONE else SOME (emitNode (depth, restRegs, floatEntries))

              val lList =
                if List.null listEntries then NONE else SOME (emitListSub (depth, reg, restRegs, listEntries))

              val lStr =
                case structGroups of
                  [] => NONE
                | [(fid, sub)] => SOME (emitStrSub (depth, reg, fid, restRegs, sub))
                | _ =>
                    let
                      val table =
                        List.map (fn (fid, sub) => (fid, emitStrSub (depth, reg, fid, restRegs, sub))) structGroups
                      val lSw = #freshLbl icx ()
                    in
                      #emitSingleBlock icx (lSw, [W.SwitchOnStruct {arg = reg, table = table, default = NONE}]);
                      SOME lSw
                    end

              val lOther =
                if List.null otherEntries then NONE else SOME (emitNode (depth, restRegs, otherEntries))

              val lSwitch = #freshLbl icx ()
            in
              #emitSingleBlock icx (lSwitch, [
                W.SwitchOnTerm {
                  arg = reg,
                  l_var = lVar,
                  l_atom = lAtom,
                  l_int = lInt,
                  l_float = lFloat,
                  l_list = lList,
                  l_str = lStr,
                  l_other = lOther
                }
              ]);
              lSwitch
            end
    in
      emitNode (0, initRegs, initEntries)
    end

  (* ---- Mode analysis ---- *)

  fun instrReadWriteRegs (ins : W.instr) : int list * int list =
    case ins of
      W.PutVar r => ([], [r])
    | W.PutAtom (r, _) => ([], [r])
    | W.PutInt (r, _) => ([], [r])
    | W.PutFloat (r, _) => ([], [r])
    | W.PutString (r, _) => ([], [r])
    | W.PutRat (r, _, _) => ([], [r])
    | W.PutList (r, h, t) => ([h, t], [r])
    | W.PutStr (r, _, args) => (args, [r])
    | W.PutDict (r, tg, kvs) => (tg :: List.map #2 kvs, [r])
    | W.GetVar (d, s) => ([s], [d])
    | W.GetVal (v, r) => ([v, r], [])
    | W.GetAtom (_, r) => ([r], [])
    | W.GetInt (_, r) => ([r], [])
    | W.GetFloat (_, r) => ([r], [])
    | W.GetString (_, r) => ([r], [])
    | W.GetRat (_, _, r) => ([r], [])
    | W.GetList (s, h, t) => ([s], [h, t])
    | W.GetStr (_, _, s, args) => ([s], args)
    | W.GetLevel r => ([], [r])
    | W.Cut r => ([r], [])
    | W.NeckCut => ([], [])
    | W.Builtin (_, args, dstOpt) => (args, case dstOpt of NONE => [] | SOME d => [d])
    | W.Call (_, args, _) => (args, [])
    | W.Execute (_, args) => (args, [])
    | W.DirectCall (_, args, dstOpt) => (args, case dstOpt of NONE => [] | SOME d => [d])
    | W.Catch (_, r, _) => ([], [r])
    | W.Shift r => ([r], [])
    | W.Reset (_, r1, r2, _) => ([], [r1, r2])
    | W.Proceed => ([], [])
    | W.Fail => ([], [])
    | W.Throw r => ([r], [])
    | W.Jump _ => ([], [])
    | W.Try _ => ([], [])
    | W.Retry _ => ([], [])
    | W.Trust _ => ([], [])
    | W.BranchBool (r, _, _) => ([r], [])
    | W.SwitchOnTerm {arg, ...} => ([arg], [])
    | W.SwitchOnConst {arg, ...} => ([arg], [])
    | W.SwitchOnStruct {arg, ...} => ([arg], [])
    | W.Span _ => ([], [])

  fun isPureWriteInstr (ins : W.instr) : int option =
    case ins of
      W.PutVar r => SOME r
    | W.PutAtom (r, _) => SOME r
    | W.PutInt (r, _) => SOME r
    | W.PutFloat (r, _) => SOME r
    | W.PutString (r, _) => SOME r
    | W.PutRat (r, _, _) => SOME r
    | W.PutList (r, _, _) => SOME r
    | W.PutStr (r, _, _) => SOME r
    | W.PutDict (r, _, _) => SOME r
    | W.GetVar (d, _) => SOME d
    | _ => NONE

  fun isBuiltinReadOnly name =
    case name of
      "var" => true | "nonvar" => true | "atom" => true
    | "integer" => true | "float" => true | "number" => true
    | "atomic" => true | "compound" => true | "callable" => true
    | "ground" => true | "acyclic_term" => true
    | "term_eq" => true | "term_neq" => true | "term_lt" => true
    | "term_le" => true | "term_gt" => true | "term_ge" => true
    | "arith_eq" => true | "arith_neq" => true | "arith_lt" => true
    | "arith_le" => true | "arith_gt" => true | "arith_ge" => true
    | "int_eq" => true | "int_neq" => true | "int_lt" => true
    | "int_le" => true | "int_gt" => true | "int_ge" => true
    | "write" => true | "print_term" => true | "print_string" => true
    | _ => false

  fun isBuiltinPureOutputAssign name =
    case name of
      "is" => true
    | "copy_term" => true
    | "term_variables" => true
    | "atom_length" => true
    | "string_length" => true
    | "arg" => true
    | "$atom_concat_all" => true
    | "$sub_atom_all" => true
    | "$clpfd_new_var" => true
    | "$clpq_var" => true
    | "$clpr_var" => true
    | _ => false

  fun builtinOutputPos (name : string, ar : int) : int option =
    case (name, ar) of
      ("is", 2) => SOME 0
    | ("copy_term", 2) => SOME 1
    | ("term_variables", 2) => SOME 1
    | ("atom_length", 2) => SOME 1
    | ("string_length", 2) => SOME 1
    | ("arg", 3) => SOME 2
    | _ => NONE

  fun piKey (pi : W.pi) : string = W.piToString pi

  (* Infer per-argument modes via fixpoint over all procs in `prog`. *)
  fun inferModes (prog : W.program) : proc_modes list =
    let
      val procs = #procs prog

      fun findMode (tbl : (string * arg_mode array) list, pi : W.pi) =
        let val k = piKey pi in
          case List.find (fn (pk, _) => pk = k) tbl of
            SOME (_, arr) => SOME arr
          | NONE => NONE
        end

      (* Local structural classification:
         Can arg `i` safely be `ModeOut` (only written/unified at exit / output calls,
         never branched/tested as an input)? *)
      fun analyzeLocalProc (p : W.proc, modeTbl : (string * arg_mode array) list, changed : bool ref) =
        let
          val ar = #arity p
          val eligible =
            #shift_free p
            andalso (case #det p of W.Nondet => false | _ => true)
            andalso ar > 0
          val modeArr =
            case findMode (modeTbl, #pi p) of
              SOME a => a
            | NONE => Array.array (ar, ModeAny)
        in
          if not eligible then ()
          else
            let
              val nregs = #nregs p
              (* Reg provenance from param i: bitmask list or int list `origin[r] = SOME paramIdx`
                 or `~1` if mixed/non-param *)
              val paramOrigin = Array.array (nregs, ~1)
              val constructedReg = Array.array (nregs, false)
              val inspectedReg = Array.array (nregs, false)
              val passedInCall = Array.array (nregs, false)

              fun setOrigin (r, v) =
                if r >= 0 andalso r < nregs then Array.update (paramOrigin, r, v) else ()

              fun init () =
                let
                  fun loop i =
                    if i >= ar then ()
                    else (setOrigin (i, i); loop (i + 1))
                in loop 0 end
              val () = init ()

              fun downgradeParam (i, m) =
                if i >= 0 andalso i < ar then
                  let val cur = Array.sub (modeArr, i) in
                    case (cur, m) of
                      (ModeAny, _) => ()
                    | (ModeIn, ModeIn) => ()
                    | (ModeIn, _) => (Array.update (modeArr, i, ModeAny); changed := true)
                    | (ModeOut, ModeIn) => (Array.update (modeArr, i, ModeIn); changed := true)
                    | (ModeOut, ModeAny) => (Array.update (modeArr, i, ModeAny); changed := true)
                    | (ModeOut, ModeOut) => ()
                  end
                else ()

              fun markInspected r =
                if r >= 0 andalso r < nregs then
                  (Array.update (inspectedReg, r, true);
                   let val orig = Array.sub (paramOrigin, r) in
                     if orig >= 0 andalso orig < ar then
                       downgradeParam (orig, ModeIn)
                     else ()
                   end)
                else ()

              fun markConstructed r =
                if r >= 0 andalso r < nregs then Array.update (constructedReg, r, true) else ()

              fun isSafeWriteSource r =
                r >= 0 andalso r < nregs andalso Array.sub (constructedReg, r)

              fun listAppi f xs =
                let
                  fun go (_, []) = ()
                    | go (i, y :: ys) = (f (i, y); go (i + 1, ys))
                in
                  go (0, xs)
                end

              (* First pass: track local aliases (`GetVar`) and fresh constructions *)
            in
              List.app (fn b =>
                List.app (fn ins =>
                    case ins of
                      W.GetVar (d, s) =>
                        if d >= ar andalso s >= 0 andalso s < nregs then
                          (Array.update (paramOrigin, d, Array.sub (paramOrigin, s));
                           if Array.sub (constructedReg, s) then markConstructed d else ())
                        else ()
                    | W.PutVar r => markConstructed r
                    | W.PutAtom (r, _) => markConstructed r
                    | W.PutInt (r, _) => markConstructed r
                    | W.PutFloat (r, _) => markConstructed r
                    | W.PutString (r, _) => markConstructed r
                    | W.PutRat (r, _, _) => markConstructed r
                    | W.PutList (r, h, t) =>
                        (markInspected h; markInspected t; markConstructed r)
                    | W.PutStr (r, _, args) =>
                        (List.app markInspected args; markConstructed r)
                    | W.PutDict (r, tg, kvs) =>
                        (markInspected tg; List.app (fn (_, v) => markInspected v) kvs; markConstructed r)
                    | W.SwitchOnTerm {arg, ...} => markInspected arg
                    | W.SwitchOnConst {arg, ...} => markInspected arg
                    | W.SwitchOnStruct {arg, ...} => markInspected arg
                    | W.BranchBool (r, _, _) => markInspected r
                    | W.GetList (s, h, t) =>
                        let val orig = if s >= 0 andalso s < nregs then Array.sub (paramOrigin, s) else ~1 in
                          if orig >= 0 andalso orig < ar then
                            if Array.sub (inspectedReg, s) then
                              (markConstructed h; markConstructed t)
                            else
                              (setOrigin (h, orig); setOrigin (t, orig))
                          else (markConstructed h; markConstructed t)
                        end
                    | W.GetStr (_, _, s, args) =>
                        let val orig = if s >= 0 andalso s < nregs then Array.sub (paramOrigin, s) else ~1 in
                          if orig >= 0 andalso orig < ar then
                            if Array.sub (inspectedReg, s) then
                              List.app markConstructed args
                            else
                              List.app (fn a => setOrigin (a, orig)) args
                          else List.app markConstructed args
                        end
                    | W.GetAtom (_, r) =>
                        let val orig = if r >= 0 andalso r < nregs then Array.sub (paramOrigin, r) else ~1 in
                          (* Only safe as ModeOut if never inspected as ModeIn *)
                          if orig >= 0 andalso orig < ar andalso Array.sub (inspectedReg, r) then
                            downgradeParam (orig, ModeAny)
                          else ()
                        end
                    | W.GetInt (_, r) =>
                        let val orig = if r >= 0 andalso r < nregs then Array.sub (paramOrigin, r) else ~1 in
                          if orig >= 0 andalso orig < ar andalso Array.sub (inspectedReg, r) then
                            downgradeParam (orig, ModeAny)
                          else ()
                        end
                    | W.GetFloat (_, r) =>
                        let val orig = if r >= 0 andalso r < nregs then Array.sub (paramOrigin, r) else ~1 in
                          if orig >= 0 andalso orig < ar andalso Array.sub (inspectedReg, r) then
                            downgradeParam (orig, ModeAny)
                          else ()
                        end
                    | W.GetString (_, r) =>
                        let val orig = if r >= 0 andalso r < nregs then Array.sub (paramOrigin, r) else ~1 in
                          if orig >= 0 andalso orig < ar andalso Array.sub (inspectedReg, r) then
                            downgradeParam (orig, ModeAny)
                          else ()
                        end
                    | W.GetRat (_, _, r) =>
                        let val orig = if r >= 0 andalso r < nregs then Array.sub (paramOrigin, r) else ~1 in
                          if orig >= 0 andalso orig < ar andalso Array.sub (inspectedReg, r) then
                            downgradeParam (orig, ModeAny)
                          else ()
                        end
                    | W.GetVal (v, r) =>
                        let
                          val ov = if v >= 0 andalso v < nregs then Array.sub (paramOrigin, v) else ~1
                          val orr = if r >= 0 andalso r < nregs then Array.sub (paramOrigin, r) else ~1
                        in
                          if ov >= 0 andalso orr >= 0 then
                            if ov = orr then downgradeParam (ov, ModeAny)
                            else if Array.sub (modeArr, ov) = ModeIn then downgradeParam (ov, ModeIn)
                            else if Array.sub (modeArr, orr) = ModeIn then downgradeParam (orr, ModeIn)
                            else if ov < orr then downgradeParam (ov, ModeIn)
                            else downgradeParam (orr, ModeIn)
                          else if ov >= 0 andalso not (isSafeWriteSource r) then
                            downgradeParam (ov, ModeAny)
                          else if orr >= 0 andalso not (isSafeWriteSource v) then
                            downgradeParam (orr, ModeAny)
                          else ()
                        end
                    | W.Builtin (nm, args, dstOpt) =>
                        let
                          val outIdxOpt = builtinOutputPos (nm, List.length args)
                          fun checkArg (idx, a) =
                            let val orig = if a >= 0 andalso a < nregs then Array.sub (paramOrigin, a) else ~1 in
                              if orig >= 0 then
                                case outIdxOpt of
                                  SOME oi =>
                                    if idx = oi andalso isBuiltinPureOutputAssign nm then
                                      if Array.sub (inspectedReg, a) then downgradeParam (orig, ModeAny)
                                      else ()
                                    else downgradeParam (orig, ModeIn)
                                | NONE =>
                                    if isBuiltinReadOnly nm then downgradeParam (orig, ModeIn)
                                    else downgradeParam (orig, ModeAny)
                              else ()
                            end
                        in
                          listAppi checkArg args;
                          case dstOpt of SOME d => markConstructed d | NONE => ()
                        end
                    | W.DirectCall (qPi, args, dstOpt) =>
                        let
                          val qModesOpt = findMode (modeTbl, qPi)
                          fun checkArg (idx, a) =
                            let val orig = if a >= 0 andalso a < nregs then Array.sub (paramOrigin, a) else ~1 in
                              if orig >= 0 then
                                case qModesOpt of
                                  SOME qArr =>
                                    if idx < Array.length qArr then
                                      case Array.sub (qArr, idx) of
                                        ModeOut =>
                                          if Array.sub (passedInCall, a) then downgradeParam (orig, ModeAny)
                                          else Array.update (passedInCall, a, true)
                                      | ModeIn => downgradeParam (orig, ModeIn)
                                      | ModeAny => downgradeParam (orig, ModeAny)
                                    else downgradeParam (orig, ModeAny)
                                | NONE => downgradeParam (orig, ModeAny)
                              else ()
                            end
                        in
                          listAppi checkArg args;
                          case dstOpt of SOME d => markConstructed d | NONE => ()
                        end
                    | W.Call (qPi, args, _) =>
                        let
                          val qModesOpt = findMode (modeTbl, qPi)
                          fun checkArg (idx, a) =
                            let val orig = if a >= 0 andalso a < nregs then Array.sub (paramOrigin, a) else ~1 in
                              if orig >= 0 then
                                case qModesOpt of
                                  SOME qArr =>
                                    if idx < Array.length qArr then
                                      case Array.sub (qArr, idx) of
                                        ModeOut =>
                                          if Array.sub (passedInCall, a) then downgradeParam (orig, ModeAny)
                                          else Array.update (passedInCall, a, true)
                                      | ModeIn => downgradeParam (orig, ModeIn)
                                      | ModeAny => downgradeParam (orig, ModeAny)
                                    else downgradeParam (orig, ModeAny)
                                | NONE => downgradeParam (orig, ModeAny)
                              else ()
                            end
                        in
                          listAppi checkArg args
                        end
                    | W.Execute (qPi, args) =>
                        let
                          val qModesOpt = findMode (modeTbl, qPi)
                          fun checkArg (idx, a) =
                            let val orig = if a >= 0 andalso a < nregs then Array.sub (paramOrigin, a) else ~1 in
                              if orig >= 0 then
                                case qModesOpt of
                                  SOME qArr =>
                                    if idx < Array.length qArr then
                                      case Array.sub (qArr, idx) of
                                        ModeOut =>
                                          if Array.sub (passedInCall, a) then downgradeParam (orig, ModeAny)
                                          else Array.update (passedInCall, a, true)
                                      | ModeIn => downgradeParam (orig, ModeIn)
                                      | ModeAny => downgradeParam (orig, ModeAny)
                                    else downgradeParam (orig, ModeAny)
                                | NONE => downgradeParam (orig, ModeAny)
                              else ()
                            end
                        in
                          listAppi checkArg args
                        end
                    | _ => ()) (#instrs b)) (#blocks p)
            end
        end

      val initialTbl =
        List.map (fn p =>
          let
            val ar = #arity p
            val initM =
              if #shift_free p andalso (case #det p of W.Nondet => false | _ => true) andalso ar > 0 then
                ModeOut
              else ModeAny
          in
            (piKey (#pi p), Array.array (ar, initM))
          end) procs

      fun fixpoint () =
        let
          val changed = ref false
          val () = List.app (fn p => analyzeLocalProc (p, initialTbl, changed)) procs
        in
          if !changed then fixpoint () else ()
        end
      val () = fixpoint ()
    in
      List.map (fn p =>
        let
          val args =
            case findMode (initialTbl, #pi p) of
              SOME arr => List.tabulate (Array.length arr, fn i => Array.sub (arr, i))
            | NONE => List.tabulate (#arity p, fn _ => ModeAny)
        in
          {pi = #pi p, det = #det p, args = args}
        end) procs
    end

  (* ---- CFG and peephole optimization ---- *)

  fun rewriteInstrReadRegs (resolve : int -> int, ins : W.instr) : W.instr =
    case ins of
      W.PutVar r => ins
    | W.PutAtom _ => ins
    | W.PutInt _ => ins
    | W.PutFloat _ => ins
    | W.PutString _ => ins
    | W.PutRat _ => ins
    | W.PutList (r, h, t) => W.PutList (r, resolve h, resolve t)
    | W.PutStr (r, f, args) => W.PutStr (r, f, List.map resolve args)
    | W.PutDict (r, tg, kvs) => W.PutDict (r, resolve tg, List.map (fn (k, v) => (k, resolve v)) kvs)
    | W.GetVar (d, s) => W.GetVar (d, resolve s)
    | W.GetVal (v, r) => W.GetVal (resolve v, resolve r)
    | W.GetAtom (a, r) => W.GetAtom (a, resolve r)
    | W.GetInt (z, r) => W.GetInt (z, resolve r)
    | W.GetFloat (f, r) => W.GetFloat (f, resolve r)
    | W.GetString (s, r) => W.GetString (s, resolve r)
    | W.GetRat (p, q, r) => W.GetRat (p, q, resolve r)
    | W.GetList (s, h, t) => W.GetList (resolve s, h, t)
    | W.GetStr (f, ar, s, args) => W.GetStr (f, ar, resolve s, args)
    | W.GetLevel _ => ins
    | W.Cut _ => ins
    | W.NeckCut => ins
    | W.Builtin (nm, args, dst) => W.Builtin (nm, List.map resolve args, dst)
    | W.Call (pi, args, cont) => W.Call (pi, List.map resolve args, cont)
    | W.Execute (pi, args) => W.Execute (pi, List.map resolve args)
    | W.DirectCall (pi, args, dst) => W.DirectCall (pi, List.map resolve args, dst)
    | W.Catch _ => ins
    | W.Shift r => W.Shift (resolve r)
    | W.Reset _ => ins
    | W.Proceed => ins
    | W.Fail => ins
    | W.Throw r => W.Throw (resolve r)
    | W.Jump _ => ins
    | W.Try _ => ins
    | W.Retry _ => ins
    | W.Trust _ => ins
    | W.BranchBool (r, lt, lf) => W.BranchBool (resolve r, lt, lf)
    | W.SwitchOnTerm {arg, l_var, l_atom, l_int, l_float, l_list, l_str, l_other} =>
        W.SwitchOnTerm {arg = resolve arg, l_var = l_var, l_atom = l_atom, l_int = l_int,
                        l_float = l_float, l_list = l_list, l_str = l_str, l_other = l_other}
    | W.SwitchOnConst {arg, atoms, ints, default} =>
        W.SwitchOnConst {arg = resolve arg, atoms = atoms, ints = ints, default = default}
    | W.SwitchOnStruct {arg, table, default} =>
        W.SwitchOnStruct {arg = resolve arg, table = table, default = default}
    | W.Span _ => ins

  fun blockLocalCopyProp (instrs : W.instr list) : W.instr list =
    let
      fun lookupCopy ([], r) = r
        | lookupCopy ((d, s) :: rest, r) = if d = r then s else lookupCopy (rest, r)
      fun dropReg (copies, r) =
        List.filter (fn (d, s) => d <> r andalso s <> r) copies
      fun dropRegs (copies, rs) =
        List.foldl (fn (r, acc) => dropReg (acc, r)) copies rs

      fun go ([], _, acc) = List.rev acc
        | go (ins :: rest, copies, acc) =
            let
              fun resolve r = lookupCopy (copies, r)
            in
              case ins of
                W.GetVar (d, s) =>
                  let
                    val s' = resolve s
                    val copies1 = dropReg (copies, d)
                  in
                    if s' = d then go (rest, copies1, acc)
                    else go (rest, (d, s') :: copies1, W.GetVar (d, s') :: acc)
                  end
              | W.GetLevel d => go (rest, dropReg (copies, d), ins :: acc)
              | W.Cut _ => go (rest, copies, ins :: acc)
              | _ =>
                  let
                    val ins' = rewriteInstrReadRegs (resolve, ins)
                    val (_, writes) = instrReadWriteRegs ins'
                  in
                    go (rest, dropRegs (copies, writes), ins' :: acc)
                  end
            end
    in
      go (instrs, [], [])
    end

  fun blockTargets (instrs : W.instr list) : int list =
    let
      fun instrTargs ins =
        case ins of
          W.Call (_, _, cont) => [cont]
        | W.Catch (b, _, h) => [b, h]
        | W.Reset (b, _, _, a) => [b, a]
        | W.Jump l => [l]
        | W.Try (b, a) => [b, a]
        | W.Retry (b, a) => [b, a]
        | W.Trust l => [l]
        | W.BranchBool (_, lt, lf) => [lt, lf]
        | W.SwitchOnTerm {l_var, l_atom, l_int, l_float, l_list, l_str, l_other, ...} =>
            List.mapPartial (fn x => x) [l_var, l_atom, l_int, l_float, l_list, l_str, l_other]
        | W.SwitchOnConst {atoms, ints, default, ...} =>
            List.map #2 atoms @ List.map #2 ints @ (case default of SOME d => [d] | NONE => [])
        | W.SwitchOnStruct {table, default, ...} =>
            List.map #2 table @ (case default of SOME d => [d] | NONE => [])
        | _ => []
    in
      List.concat (List.map instrTargs instrs)
    end

  fun collapseSwitchInstr (ins : W.instr) : W.instr =
    case ins of
      W.SwitchOnTerm {l_var, l_atom, l_int, l_float, l_list, l_str, l_other, ...} =>
        (case (l_var, l_atom, l_int, l_float, l_list, l_str, l_other) of
           (NONE, NONE, NONE, NONE, NONE, NONE, NONE) => W.Fail
         | (SOME l1, SOME l2, SOME l3, SOME l4, SOME l5, SOME l6, SOME l7) =>
             if l1 = l2 andalso l1 = l3 andalso l1 = l4 andalso l1 = l5 andalso l1 = l6 andalso l1 = l7 then
               W.Jump l1
             else ins
         | _ => ins)
    | W.SwitchOnConst {atoms = [], ints = [], default = NONE, ...} => W.Fail
    | W.SwitchOnConst {atoms = [], ints = [], default = SOME l, ...} => W.Jump l
    | W.SwitchOnStruct {table = [], default = NONE, ...} => W.Fail
    | W.SwitchOnStruct {table = [], default = SOME l, ...} => W.Jump l
    | _ => ins

  fun rewriteJumpTargets (follow : int -> int, ins : W.instr) : W.instr =
    let
      val ins' =
        case ins of
          W.Call (pi, args, cont) => W.Call (pi, args, follow cont)
        | W.Catch (b, r, h) => W.Catch (follow b, r, follow h)
        | W.Reset (b, r1, r2, a) => W.Reset (follow b, r1, r2, follow a)
        | W.Jump l => W.Jump (follow l)
        | W.Try (b, a) => W.Try (follow b, follow a)
        | W.Retry (b, a) => W.Retry (follow b, follow a)
        | W.Trust l => W.Trust (follow l)
        | W.BranchBool (r, lt, lf) => W.BranchBool (r, follow lt, follow lf)
        | W.SwitchOnTerm {arg, l_var, l_atom, l_int, l_float, l_list, l_str, l_other} =>
            W.SwitchOnTerm {
              arg = arg,
              l_var = Option.map follow l_var,
              l_atom = Option.map follow l_atom,
              l_int = Option.map follow l_int,
              l_float = Option.map follow l_float,
              l_list = Option.map follow l_list,
              l_str = Option.map follow l_str,
              l_other = Option.map follow l_other
            }
        | W.SwitchOnConst {arg, atoms, ints, default} =>
            W.SwitchOnConst {
              arg = arg,
              atoms = List.map (fn (k, l) => (k, follow l)) atoms,
              ints = List.map (fn (k, l) => (k, follow l)) ints,
              default = Option.map follow default
            }
        | W.SwitchOnStruct {arg, table, default} =>
            W.SwitchOnStruct {
              arg = arg,
              table = List.map (fn (k, l) => (k, follow l)) table,
              default = Option.map follow default
            }
        | _ => ins
    in
      collapseSwitchInstr ins'
    end

  fun optimizeProc (p : W.proc) : W.proc =
    let
      val entry = #entry p

      fun findBlock (blocks : W.block list, lbl : int) : W.block option =
        List.find (fn b => #label b = lbl) blocks

      fun threadJumps (blocks : W.block list) : W.block list =
        let
          fun follow (lbl : int, seen : int list) : int =
            if List.exists (fn x => x = lbl) seen then lbl
            else
              case findBlock (blocks, lbl) of
                SOME {instrs = [W.Jump next], ...} => follow (next, lbl :: seen)
              | _ => lbl
          fun followTop l = follow (l, [])
        in
          List.map (fn {label, instrs} =>
            {label = label, instrs = List.map (fn ins => rewriteJumpTargets (followTop, ins)) instrs}) blocks
        end

      fun mergeSinglePredJumps (blocks : W.block list) : W.block list =
        let
          fun countRefs (lbl : int) : int =
            List.foldl (fn ({instrs, ...}, acc) =>
              acc + List.length (List.filter (fn t => t = lbl) (blockTargets instrs))) 0 blocks
          fun isDirectChainTarget (lbl : int) : bool =
            lbl <> entry andalso countRefs lbl = 1
          fun step ({label, instrs} : W.block, acc) =
            case List.rev instrs of
              W.Jump target :: revPrefix =>
                if target <> label andalso isDirectChainTarget target then
                  case findBlock (blocks, target) of
                    SOME {instrs = targetInstrs, ...} =>
                      {label = label, instrs = List.rev revPrefix @ targetInstrs} :: acc
                  | NONE => {label = label, instrs = instrs} :: acc
                else {label = label, instrs = instrs} :: acc
            | _ => {label = label, instrs = instrs} :: acc
        in
          List.rev (List.foldl step [] blocks)
        end

      fun pruneUnreachable (blocks : W.block list) : W.block list =
        let
          fun bfs ([], vis) = vis
            | bfs (l :: q, vis) =
                if List.exists (fn x => x = l) vis then bfs (q, vis)
                else
                  case findBlock (blocks, l) of
                    NONE => bfs (q, vis)
                  | SOME {instrs, ...} =>
                      bfs (q @ blockTargets instrs, l :: vis)
          val vis = bfs ([entry], [])
        in
          List.filter (fn {label, ...} => List.exists (fn v => v = label) vis) blocks
        end

      fun elimDeadPureWrites (blocks : W.block list) : W.block list =
        let
          val readMask = Array.array (#nregs p, false)
          val () =
            List.app (fn {instrs, ...} =>
              List.app (fn ins =>
                let val (rs, _) = instrReadWriteRegs ins in
                  List.app (fn r =>
                    if r >= 0 andalso r < #nregs p then Array.update (readMask, r, true) else ()) rs
                end) instrs) blocks
          fun keepInstr ins =
            case isPureWriteInstr ins of
              NONE => true
            | SOME d => d >= 0 andalso d < #nregs p andalso Array.sub (readMask, d)
        in
          List.map (fn {label, instrs} => {label = label, instrs = List.filter keepInstr instrs}) blocks
        end

      fun runPass (blocks : W.block list) : W.block list =
        let
          val b1 = List.map (fn {label, instrs} => {label = label, instrs = blockLocalCopyProp instrs}) blocks
          val b2 = threadJumps b1
          val b3 = pruneUnreachable b2
          val b4 = mergeSinglePredJumps b3
          val b5 = pruneUnreachable b4
          val b6 = elimDeadPureWrites b5
          val b7 = elimDeadPureWrites b6
        in
          b7
        end

      val optBlocks = runPass (runPass (#blocks p))
    in
      {pi = #pi p,
       det = #det p,
       shift_free = #shift_free p,
       dynamic = #dynamic p,
       arity = #arity p,
       nregs = #nregs p,
       entry = entry,
       blocks = optBlocks}
    end

  fun optimizeProgram (extraRoots : W.pi list, prog : W.program) : W.program =
    let
      val optProcs = List.map optimizeProc (#procs prog)
      val procMap : W.proc StringMap.map =
        List.foldl (fn (p : W.proc, m) => StringMap.insert (m, piKey (#pi p), p))
                   StringMap.empty optProcs
      val visited : unit StringMap.map ref = ref StringMap.empty
      val workRef : W.pi list ref = ref []
      val attvarHook : W.pi = {module = "attvar", name = "$run_attr_wakeup", arity = 3}
      val chrUserAct : W.pi = {module = "user", name = "$chr_activate", arity = 3}
      val chrModAct : W.pi = {module = "chr", name = "$chr_activate", arity = 3}

      fun enqueue (pi : W.pi) : unit =
        let val k = piKey pi in
          if StringMap.member (!visited, k) then ()
          else (visited := StringMap.insert (!visited, k, ());
                workRef := pi :: (!workRef))
        end

      val () = List.app enqueue (#init prog)
      val () = List.app enqueue extraRoots

      fun visitInstr (ins : W.instr) : unit =
        case ins of
          W.Call (q, _, _) => enqueue q
        | W.Execute (q, _) => enqueue q
        | W.DirectCall (q, _, _) => enqueue q
        | W.Builtin (nm, _, _) =>
            (if nm = "put_attrs" orelse nm = "copy_term_3"
                orelse nm = "del_attrs" orelse nm = "get_attrs" then
               enqueue attvarHook
             else ();
             if String.isPrefix "$chr_" nm then
               (enqueue chrUserAct; enqueue chrModAct)
             else ())
        | _ => ()

      fun isInitHelperName (nm : string) : bool =
        String.isPrefix "$init_" nm
        orelse String.isSubstring "$init_meta_" nm
        orelse String.isSubstring "$init_dyn_" nm
        orelse String.isSubstring "$init_tbl_" nm

      fun bfs () =
        case !workRef of
          [] => ()
        | pi :: rest =>
            (workRef := rest;
             case StringMap.find (procMap, piKey pi) of
               NONE => bfs ()
             | SOME p =>
                 (if (not (isInitHelperName (#name (#pi p))))
                     andalso (#module (#pi p) = "chr" orelse String.isPrefix "$chr_" (#name (#pi p))) then
                    (enqueue chrUserAct; enqueue chrModAct)
                  else ();
                  List.app (fn (b : W.block) => List.app visitInstr (#instrs b)) (#blocks p);
                  bfs ()))

      val () = bfs ()
      val prunedProcs =
        List.filter (fn (p : W.proc) => StringMap.member (!visited, piKey (#pi p))) optProcs
    in
      {atoms = #atoms prog,
       functors = #functors prog,
       procs = prunedProcs,
       init = #init prog}
    end
end
