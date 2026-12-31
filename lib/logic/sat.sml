(* Efficient propositional logic representations and solvers: Tseitin and
   standard CNF, DIMACS codec, classic DPLL, production CDCL (2-watched
   literals, 1-UIP, VSIDS, Luby restarts, RUP proofs), and canonical
   hash-consed ROBDDs (docs/plans/lib/logic.md, M9). *)

(* Implements: SAT *)
structure Sat :> SAT =
struct
  type lit = SatCore.lit
  type clause = SatCore.clause
  type cnf = SatCore.cnf
  type model = SatCore.model
  type rup_proof = SatCore.rup_proof

  datatype dpll_proof =
      DpllConflict of int
    | DpllUnit of lit * int * dpll_proof
    | DpllSplit of int * dpll_proof * dpll_proof

  type solver_budget = {maxConflicts : int, maxDecisions : int}

  datatype cdcl_result =
      CdclSat of model
    | CdclUnsat of rup_proof
    | CdclUnknown of string

  datatype dpll_result =
      DpllSat of model
    | DpllUnsat of dpll_proof
    | DpllUnknown of string

  type prop_encoding = {
    sign : Signature.t,
    propSort : Signature.sort_id,
    topSym : Signature.symbol_id option,
    botSym : Signature.symbol_id option,
    notSym : Signature.symbol_id,
    andSym : Signature.symbol_id,
    orSym : Signature.symbol_id,
    xorSym : Signature.symbol_id option,
    implSym : Signature.symbol_id option,
    iffSym : Signature.symbol_id option
  }

  val defaultBudget : solver_budget = {
    maxConflicts = 100000,
    maxDecisions = 500000
  }

  val maxDimacsClauses : int = 1000000
  val maxDimacsVars : int = 1000000
  val maxDimacsTotalLits : int = 10000000
  val maxDimacsBytes : int = 1048576

  structure VarMap = LogicUtil.VarMap

  (* ---- Literal Coding & Validation ---- *)

  fun litToCode (l : lit) : int =
    if l > 0 then 2 * (l - 1) else 2 * (~l - 1) + 1

  fun codeToLit (c : int) : lit =
    let
      val v = (c div 2) + 1
    in
      if (c mod 2) = 0 then v else ~v
    end

  fun codeVar (c : int) : int = c div 2

  fun codeIsPos (c : int) : bool = (c mod 2) = 0

  fun negCode (c : int) : int =
    if (c mod 2) = 0 then c + 1 else c - 1

  fun isValidLit (numVars : int, l : lit) : bool =
    l <> 0 andalso l >= ~numVars andalso l <= numVars

  fun isValidCnf ({numVars, clauses} : cnf) : bool =
    if numVars < 0 orelse numVars > maxDimacsVars then
      false
    else if Vector.length clauses > maxDimacsClauses then
      false
    else
      let
        val nCl = Vector.length clauses
        fun checkClause (cl : clause, j : int, len : int) : bool =
          if j >= len then true
          else if isValidLit (numVars, Vector.sub (cl, j)) then
            checkClause (cl, j + 1, len)
          else
            false
        fun checkAll (i : int) : bool =
          if i >= nCl then true
          else
            let
              val cl = Vector.sub (clauses, i)
            in
              checkClause (cl, 0, Vector.length cl) andalso checkAll (i + 1)
            end
      in
        checkAll 0
      end

  fun mapSatError (f : unit -> 'a) : 'a =
    f () handle SatError.Error info => raise Signature.LogicError (SatError.format info)

  fun baseLimits (maxBytes : int, maxConfl : int, maxDec : int) : SatCore.limits =
    {
      maxVars = maxDimacsVars,
      maxClauses = maxDimacsClauses,
      maxTotalLits = maxDimacsTotalLits,
      maxConflicts = maxConfl,
      maxDecisions = maxDec,
      maxBytes = IntInf.fromInt maxBytes
    }

  fun validateCnf (cnf0 : cnf) : unit =
    mapSatError (fn () =>
      SatCore.validateCnf
        (baseLimits (maxDimacsBytes, #maxConflicts defaultBudget, #maxDecisions defaultBudget))
        cnf0)

  fun validateBudget ({maxConflicts, maxDecisions} : solver_budget) : unit =
    if maxConflicts < 0 orelse maxDecisions < 0 then
      raise Signature.LogicError "Sat: solver budget limits must be non-negative"
    else
      ()

  (* Deduplicate a clause into sorted literal codes; returns NONE if tautological. *)
  fun dedupClauseCodes (cl : clause) : (int list * bool) option =
    let
      val len = Vector.length cl
    in
      if len = 0 then
        SOME ([], false)
      else if len = 1 then
        SOME ([litToCode (Vector.sub (cl, 0))], false)
      else if len = 2 then
        let
          val c0 = litToCode (Vector.sub (cl, 0))
          val c1 = litToCode (Vector.sub (cl, 1))
        in
          if c0 = c1 then SOME ([c0], true)
          else if c0 = negCode c1 then NONE
          else if c0 < c1 then SOME ([c0, c1], false)
          else SOME ([c1, c0], false)
        end
      else
        let
          val sorted =
            ListSort.sort Int.compare
              (Vector.foldr (fn (l, acc) => litToCode l :: acc) [] cl)
          fun scan ([], revAcc, hadDup) = SOME (List.rev revAcc, hadDup)
            | scan (c :: rest, [], hadDup) = scan (rest, [c], hadDup)
            | scan (c :: rest, prev :: prevRest, hadDup) =
                if c = prev then
                  scan (rest, prev :: prevRest, true)
                else if c = negCode prev then
                  NONE
                else
                  scan (rest, c :: prev :: prevRest, hadDup)
        in
          scan (sorted, [], false)
        end
    end

  (* ---- DIMACS Codec (delegated to SatCore) ---- *)

  fun parseDimacsWithLimit (maxBytes : int) (text : string) : cnf =
    if maxBytes <= 0 then
      raise Signature.LogicError "Sat.parseDimacs: maxBytes must be positive"
    else
      mapSatError (fn () =>
        SatCore.parseDimacs
          (baseLimits (maxBytes, #maxConflicts defaultBudget, #maxDecisions defaultBudget))
          text)

  fun parseDimacs (text : string) : cnf =
    parseDimacsWithLimit maxDimacsBytes text

  fun toDimacs (cnf0 : cnf) : string =
    (validateCnf cnf0;
     mapSatError (fn () => SatCore.formatDimacs cnf0))

  (* ---- Propositional Encoding Validation & Term <-> Cnf Bridge ---- *)

  fun validatePropEncoding (enc : prop_encoding) : unit =
    let
      val s = #sign enc
      val ps = #propSort enc
      val _ = Signature.sortName (s, ps)
      fun checkSym (sym : Signature.symbol_id, ar : int, label : string) : unit =
        let
          val info = Signature.symbolInfo (s, sym)
          fun allProp [] = true
            | allProp (x :: xs) = (x = ps) andalso allProp xs
        in
          if List.length (#argSorts info) <> ar orelse
             not (allProp (#argSorts info)) orelse
             #resultSort info <> ps then
            raise Signature.LogicError ("Sat: prop_encoding symbol '" ^ label ^ "' has invalid rank")
          else
            ()
        end
      fun checkOpt (opt : Signature.symbol_id option, ar : int, label : string) : unit =
        case opt of
          NONE => ()
        | SOME sym => checkSym (sym, ar, label)
    in
      checkSym (#notSym enc, 1, "notSym");
      checkSym (#andSym enc, 2, "andSym");
      checkSym (#orSym enc, 2, "orSym");
      checkOpt (#topSym enc, 0, "topSym");
      checkOpt (#botSym enc, 0, "botSym");
      checkOpt (#xorSym enc, 2, "xorSym");
      checkOpt (#implSym enc, 2, "implSym");
      checkOpt (#iffSym enc, 2, "iffSym")
    end

  fun symMatchesOpt (sym : Signature.symbol_id, opt : Signature.symbol_id option) : bool =
    case opt of
      NONE => false
    | SOME s => s = sym

  fun tseitinFromTerm (enc : prop_encoding, tm : Term.t) : cnf * (Term.var * int) list =
    let
      val () = validatePropEncoding enc
      val () = Term.validate (#sign enc, tm)
      val _ =
        if Term.sortOf (#sign enc, tm) <> #propSort enc then
          raise Signature.LogicError "Sat.tseitinFromTerm: term does not have propSort"
        else ()

      val vs = Term.vars tm
      fun buildVarMap ([], idx, pairsRev, tbl) = (List.rev pairsRev, tbl, idx)
        | buildVarMap (v :: rest, idx, pairsRev, tbl) =
            if #sort v <> #propSort enc then
              raise Signature.LogicError "Sat.tseitinFromTerm: variable does not have propSort"
            else
              buildVarMap (rest, idx + 1, (v, idx) :: pairsRev,
                           VarMap.insert (tbl, v, idx))

      val (varMap, varTbl, firstFresh) =
        buildVarMap (vs, 1, ([] : (Term.var * int) list), (VarMap.empty : int VarMap.map))

      val nextVar : int ref = ref firstFresh
      val clausesRev : clause list ref = ref ([] : clause list)
      val topGate : int option ref = ref (NONE : int option)
      val botGate : int option ref = ref (NONE : int option)

      fun freshGate () : int =
        let
          val g = !nextVar
        in
          if g > maxDimacsVars then
            raise Signature.LogicError "Sat.tseitinFromTerm: variable count exceeds limit"
          else
            (nextVar := g + 1; g)
        end

      fun emit (lits : lit list) : unit =
        clausesRev := Vector.fromList lits :: !clausesRev

      fun encode (t : Term.t) : lit =
        case t of
          Term.Var v =>
            (case VarMap.find (varTbl, v) of
               SOME idx => idx
             | NONE => raise Signature.LogicError "Sat.tseitinFromTerm: missing variable mapping")
        | Term.App (sym, args) =>
            if symMatchesOpt (sym, #topSym enc) then
              (case args of
                 [] =>
                   (case !topGate of
                      SOME g => g
                    | NONE =>
                        let
                          val g = freshGate ()
                        in
                          topGate := SOME g;
                          emit [g];
                          g
                        end)
               | _ => raise Signature.LogicError "Sat.tseitinFromTerm: invalid arity for topSym")
            else if symMatchesOpt (sym, #botSym enc) then
              (case args of
                 [] =>
                   (case !botGate of
                      SOME g => g
                    | NONE =>
                        let
                          val g = freshGate ()
                        in
                          botGate := SOME g;
                          emit [~g];
                          g
                        end)
               | _ => raise Signature.LogicError "Sat.tseitinFromTerm: invalid arity for botSym")
            else if sym = #notSym enc then
              (case args of
                 [a] => ~(encode a)
               | _ => raise Signature.LogicError "Sat.tseitinFromTerm: invalid arity for notSym")
            else if sym = #andSym enc then
              (case args of
                 [a, b] =>
                   let
                     val la = encode a
                     val lb = encode b
                     val g = freshGate ()
                   in
                     emit [~g, la];
                     emit [~g, lb];
                     emit [~la, ~lb, g];
                     g
                   end
               | _ => raise Signature.LogicError "Sat.tseitinFromTerm: invalid arity for andSym")
            else if sym = #orSym enc then
              (case args of
                 [a, b] =>
                   let
                     val la = encode a
                     val lb = encode b
                     val g = freshGate ()
                   in
                     emit [~la, g];
                     emit [~lb, g];
                     emit [~g, la, lb];
                     g
                   end
               | _ => raise Signature.LogicError "Sat.tseitinFromTerm: invalid arity for orSym")
            else if symMatchesOpt (sym, #xorSym enc) then
              (case args of
                 [a, b] =>
                   let
                     val la = encode a
                     val lb = encode b
                     val g = freshGate ()
                   in
                     emit [~g, la, lb];
                     emit [~g, ~la, ~lb];
                     emit [g, ~la, lb];
                     emit [g, la, ~lb];
                     g
                   end
               | _ => raise Signature.LogicError "Sat.tseitinFromTerm: invalid arity for xorSym")
            else if symMatchesOpt (sym, #implSym enc) then
              (case args of
                 [a, b] =>
                   let
                     val la = encode a
                     val lb = encode b
                     val g = freshGate ()
                   in
                     emit [la, g];
                     emit [~lb, g];
                     emit [~g, ~la, lb];
                     g
                   end
               | _ => raise Signature.LogicError "Sat.tseitinFromTerm: invalid arity for implSym")
            else if symMatchesOpt (sym, #iffSym enc) then
              (case args of
                 [a, b] =>
                   let
                     val la = encode a
                     val lb = encode b
                     val g = freshGate ()
                   in
                     emit [~g, ~la, lb];
                     emit [~g, la, ~lb];
                     emit [g, ~la, ~lb];
                     emit [g, la, lb];
                     g
                   end
               | _ => raise Signature.LogicError "Sat.tseitinFromTerm: invalid arity for iffSym")
            else
              raise Signature.LogicError "Sat.tseitinFromTerm: unsupported symbol in propositional term"

      val rootLit = encode tm
      val () = emit [rootLit]
      val clausesVec = Vector.fromList (List.rev (!clausesRev))
      val resCnf = {numVars = !nextVar - 1, clauses = clausesVec}
      val () = validateCnf resCnf
    in
      (resCnf, varMap)
    end

  fun buildReverseVarTable (minIdx : int, enc : prop_encoding, varNames : (int * Term.var) list) : Term.var IntMap.map =
    let
      val ps = #propSort enc
      fun ins ([], tbl) = tbl
        | ins ((idx, v) :: rest, tbl) =
            if idx < minIdx then
              raise Signature.LogicError
                ("Sat: variable index in varNames must be >= " ^ Int.toString minIdx)
            else if #sort v <> ps then
              raise Signature.LogicError "Sat: variable sort in varNames does not match propSort"
            else
              (case IntMap.find (tbl, idx) of
                 NONE => ins (rest, IntMap.insert (tbl, idx, v))
               | SOME prev =>
                   if Term.compareVar (prev, v) = EQUAL then ins (rest, tbl)
                   else raise Signature.LogicError "Sat: conflicting duplicate variable index in varNames")
    in
      ins (varNames, (IntMap.empty : Term.var IntMap.map))
    end

  fun mkTopTerm (enc : prop_encoding, fallbackVar : Term.var) : Term.t =
    case #topSym enc of
      SOME sym => Term.mkConst sym
    | NONE =>
        Term.App (#orSym enc,
                  [Term.Var fallbackVar,
                   Term.App (#notSym enc, [Term.Var fallbackVar])])

  fun mkBotTerm (enc : prop_encoding, fallbackVar : Term.var) : Term.t =
    case #botSym enc of
      SOME sym => Term.mkConst sym
    | NONE =>
        Term.App (#andSym enc,
                  [Term.Var fallbackVar,
                   Term.App (#notSym enc, [Term.Var fallbackVar])])

  fun cnfToTerm (enc : prop_encoding, varNames : (int * Term.var) list, cnf0 as {numVars, clauses} : cnf) : Term.t =
    let
      val () = validatePropEncoding enc
      val () = validateCnf cnf0
      val ps = #propSort enc
      val varTbl = buildReverseVarTable (1, enc, varNames)
      val fallbackVar =
        case varNames of
          (_, v) :: _ => v
        | [] => Term.mkVar ("_prop", ps)

      val nodeBudget : int ref = ref Term.maxTermNodes
      fun charge (n : int) : unit =
        let
          val rem = !nodeBudget - n
        in
          if rem < 0 then
            raise Signature.LogicError "Sat.cnfToTerm: resulting term exceeds Term.maxTermNodes"
          else
            nodeBudget := rem
        end

      fun varOf (idx : int) : Term.var =
        case IntMap.find (varTbl, idx) of
          SOME v => v
        | NONE => Term.mkVar ("_v" ^ Int.toString idx, ps)

      fun litTerm (l : lit) : Term.t =
        if l > 0 then
          (charge 1; Term.Var (varOf l))
        else
          (charge 2; Term.App (#notSym enc, [Term.Var (varOf (~l))]))

      fun balancedFold (sym : Signature.symbol_id, mkItem : int -> Term.t, lo : int, hi : int) : Term.t =
        if lo = hi then
          mkItem lo
        else
          let
            val mid = lo + (hi - lo) div 2
            val left = balancedFold (sym, mkItem, lo, mid)
            val right = balancedFold (sym, mkItem, mid + 1, hi)
          in
            charge 1;
            Term.App (sym, [left, right])
          end

      fun clauseTerm (cl : clause) : Term.t =
        let
          val m = Vector.length cl
        in
          if m = 0 then
            (charge 4; mkBotTerm (enc, fallbackVar))
          else
            balancedFold (#orSym enc, fn j => litTerm (Vector.sub (cl, j)), 0, m - 1)
        end

      val nCl = Vector.length clauses
      val _ = numVars
      val res =
        if nCl = 0 then
          mkTopTerm (enc, fallbackVar)
        else
          balancedFold (#andSym enc, fn i => clauseTerm (Vector.sub (clauses, i)), 0, nCl - 1)
      val () = Term.validate (#sign enc, res)
    in
      res
    end

  (* ---- Model & DPLL Proof Verifiers ---- *)

  fun verifyModel (cnf0 as {numVars, clauses} : cnf, m : model) : bool =
    if numVars > maxDimacsVars orelse Vector.length clauses > maxDimacsClauses then
      false
    else
      SatCore.verifyModel (cnf0, m)

  fun verifyDpllProof (cnf0 as {numVars, clauses} : cnf, pf : dpll_proof) : bool =
    if not (isValidCnf cnf0) then
      false
    else
      let
        val nCl = Vector.length clauses
        (* 0 = unassigned, 1 = true, ~1 = false *)
        val assign = Array.array (numVars, 0)

        fun litVal (l : lit) : int =
          if l > 0 then Array.sub (assign, l - 1)
          else ~(Array.sub (assign, ~l - 1))

        fun checkClauseFalse (cl : clause, j : int, len : int) : bool =
          if j >= len then true
          else if litVal (Vector.sub (cl, j)) = ~1 then
            checkClauseFalse (cl, j + 1, len)
          else
            false

        fun checkUnitClause (cl : clause, unitLit : lit, j : int, len : int, seenUnit : bool) : bool =
          if j >= len then seenUnit
          else
            let
              val l = Vector.sub (cl, j)
            in
              if l = unitLit then
                checkUnitClause (cl, unitLit, j + 1, len, true)
              else if litVal l = ~1 then
                checkUnitClause (cl, unitLit, j + 1, len, seenUnit)
              else
                false
            end

        fun check (node : dpll_proof) : bool =
          case node of
            DpllConflict idx =>
              if idx < 0 orelse idx >= nCl then false
              else
                let
                  val cl = Vector.sub (clauses, idx)
                in
                  checkClauseFalse (cl, 0, Vector.length cl)
                end
          | DpllUnit (uLit, idx, sub) =>
              if not (isValidLit (numVars, uLit)) orelse idx < 0 orelse idx >= nCl then
                false
              else if litVal uLit <> 0 then
                false
              else
                let
                  val cl = Vector.sub (clauses, idx)
                in
                  if not (checkUnitClause (cl, uLit, 0, Vector.length cl, false)) then
                    false
                  else
                    let
                      val vIdx = if uLit > 0 then uLit - 1 else ~uLit - 1
                      val vVal = if uLit > 0 then 1 else ~1
                      val () = Array.update (assign, vIdx, vVal)
                      val ok = check sub
                      val () = Array.update (assign, vIdx, 0)
                    in
                      ok
                    end
                end
          | DpllSplit (v, tBranch, fBranch) =>
              if v < 1 orelse v > numVars then
                false
              else if Array.sub (assign, v - 1) <> 0 then
                false
              else
                let
                  val () = Array.update (assign, v - 1, 1)
                  val okT = check tBranch
                in
                  if not okT then
                    (Array.update (assign, v - 1, 0); false)
                  else
                    let
                      val () = Array.update (assign, v - 1, ~1)
                      val okF = check fBranch
                      val () = Array.update (assign, v - 1, 0)
                    in
                      okF
                    end
                end
      in
        check pf
      end

  (* ---- Classic DPLL Solver (Unit Propagation + Pure Literal + Proof Tree) ---- *)

  datatype ('a, 'b) either = Inl of 'a | Inr of 'b

  fun solveDpll (bdg : solver_budget) (cnf0 as {numVars, clauses} : cnf) : dpll_result =
    let
      val () = validateBudget bdg
      val () = validateCnf cnf0
      val nCl = Vector.length clauses

      val clLits : int vector array = Array.array (nCl, Vector.fromList ([] : int list))
      val clLen : int array = Array.array (nCl, 0)
      val satCount : int array = Array.array (nCl, 0)
      val falseCount : int array = Array.array (nCl, 0)
      val occ : int list array = Array.array (2 * numVars, ([] : int list))
      val unsatCount : int ref = ref 0
      val initConflict : int ref = ref (~1)
      val initUnitsRev : int list ref = ref ([] : int list)

      fun initClause (i : int) : unit =
        if i >= nCl then ()
        else
          (case dedupClauseCodes (Vector.sub (clauses, i)) of
             NONE =>
               (* Tautological clause is permanently satisfied. *)
               (Array.update (satCount, i, 1); initClause (i + 1))
           | SOME (codes, _) =>
               let
                 val vec = Vector.fromList codes
                 val m = Vector.length vec
                 fun addOcc [] = ()
                   | addOcc (c :: cs) =
                       (Array.update (occ, c, i :: Array.sub (occ, c));
                        addOcc cs)
               in
                 Array.update (clLits, i, vec);
                 Array.update (clLen, i, m);
                 unsatCount := !unsatCount + 1;
                 addOcc codes;
                 if m = 0 andalso !initConflict = ~1 then
                   initConflict := i
                 else if m = 1 then
                   initUnitsRev := i :: !initUnitsRev
                 else
                   ();
                 initClause (i + 1)
               end)

      val () = initClause 0
    in
      if !initConflict <> ~1 then
        DpllUnsat (DpllConflict (!initConflict))
      else
        let
          val assign : int array = Array.array (numVars, 0)
          val trail : int array = Array.array (numVars, 0)
          val trailLen : int ref = ref 0
          val conflicts : int ref = ref 0
          val decisions : int ref = ref 0

          fun extractModel () : model =
            let
              fun build (v : int, acc : model) : model =
                if v < 0 then acc
                else
                  let
                    val b = (Array.sub (assign, v) = 1)
                  in
                    build (v - 1, (v + 1, b) :: acc)
                  end
            in
              build (numVars - 1, [])
            end

          fun pushLit (c : int) : int option * int list =
            let
              val v = codeVar c
              val vVal = if codeIsPos c then 1 else ~1
              val () = Array.update (assign, v, vVal)
              val () = Array.update (trail, !trailLen, c)
              val () = trailLen := !trailLen + 1

              fun markSat [] = ()
                | markSat (cid :: rest) =
                    let
                      val prev = Array.sub (satCount, cid)
                    in
                      Array.update (satCount, cid, prev + 1);
                      if prev = 0 then unsatCount := !unsatCount - 1 else ();
                      markSat rest
                    end

              fun markFalse ([], confl, units) = (confl, units)
                | markFalse (cid :: rest, confl, units) =
                    let
                      val nf = Array.sub (falseCount, cid) + 1
                      val () = Array.update (falseCount, cid, nf)
                    in
                      if Array.sub (satCount, cid) = 0 then
                        let
                          val m = Array.sub (clLen, cid)
                        in
                          if nf = m then
                            markFalse (rest, if confl = ~1 then cid else confl, units)
                          else if nf = m - 1 then
                            markFalse (rest, confl, cid :: units)
                          else
                            markFalse (rest, confl, units)
                        end
                      else
                        markFalse (rest, confl, units)
                    end

              val () = markSat (Array.sub (occ, c))
              val (confl, units) = markFalse (Array.sub (occ, negCode c), ~1, [])
            in
              (if confl = ~1 then NONE else SOME confl, units)
            end

          fun undoTo (savedLen : int) : unit =
            let
              fun unmarkSat [] = ()
                | unmarkSat (cid :: rest) =
                    let
                      val nxt = Array.sub (satCount, cid) - 1
                    in
                      Array.update (satCount, cid, nxt);
                      if nxt = 0 then unsatCount := !unsatCount + 1 else ();
                      unmarkSat rest
                    end
              fun unmarkFalse [] = ()
                | unmarkFalse (cid :: rest) =
                    (Array.update (falseCount, cid, Array.sub (falseCount, cid) - 1);
                     unmarkFalse rest)
              fun loop () =
                if !trailLen <= savedLen then ()
                else
                  let
                    val pos = !trailLen - 1
                    val () = trailLen := pos
                    val c = Array.sub (trail, pos)
                  in
                    Array.update (assign, codeVar c, 0);
                    unmarkSat (Array.sub (occ, c));
                    unmarkFalse (Array.sub (occ, negCode c));
                    loop ()
                  end
            in
              loop ()
            end

          fun findUnassignedInClause (cid : int) : int option =
            let
              val vec = Array.sub (clLits, cid)
              val m = Vector.length vec
              fun scan j =
                if j >= m then NONE
                else
                  let
                    val c = Vector.sub (vec, j)
                  in
                    if Array.sub (assign, codeVar c) = 0 then SOME c
                    else scan (j + 1)
                  end
            in
              scan 0
            end

          fun propagateDpll (queue : int list, stepsRev : (lit * int) list)
              : (int * (lit * int) list, (lit * int) list) either =
            case queue of
              [] => Inr stepsRev
            | cid :: rest =>
                if Array.sub (satCount, cid) > 0 then
                  propagateDpll (rest, stepsRev)
                else
                  let
                    val nf = Array.sub (falseCount, cid)
                    val m = Array.sub (clLen, cid)
                  in
                    if nf = m then
                      Inl (cid, stepsRev)
                    else if nf = m - 1 then
                      (case findUnassignedInClause cid of
                         NONE => Inl (cid, stepsRev)
                       | SOME u =>
                           let
                             val (conflOpt, moreUnits) = pushLit u
                             val steps' = (codeToLit u, cid) :: stepsRev
                           in
                             case conflOpt of
                               SOME c2 => Inl (c2, steps')
                             | NONE => propagateDpll (moreUnits @ rest, steps')
                           end)
                    else
                      propagateDpll (rest, stepsRev)
                  end

          fun wrapUnits ([], pf : dpll_proof) : dpll_proof = pf
            | wrapUnits ((l, cid) :: rest, pf) =
                wrapUnits (rest, DpllUnit (l, cid, pf))

          fun elimPure () : unit =
            if !unsatCount = 0 then ()
            else
              let
                fun hasUnsat [] = false
                  | hasUnsat (cid :: cs) =
                      (Array.sub (satCount, cid) = 0) orelse hasUnsat cs
                fun scan (v : int, changed : bool) : bool =
                  if v >= numVars orelse !unsatCount = 0 then changed
                  else if Array.sub (assign, v) <> 0 then scan (v + 1, changed)
                  else
                    let
                      val pc = 2 * v
                      val nc = 2 * v + 1
                      val hp = hasUnsat (Array.sub (occ, pc))
                      val hn = hasUnsat (Array.sub (occ, nc))
                    in
                      if hp andalso not hn then
                        (ignore (pushLit pc); scan (v + 1, true))
                      else if hn andalso not hp then
                        (ignore (pushLit nc); scan (v + 1, true))
                      else
                        scan (v + 1, changed)
                    end
              in
                if scan (0, false) then elimPure () else ()
              end

          (* Deterministic shortest-unsatisfied-clause variable choice. *)
          fun pickBranchVar () : int =
            let
              fun scan (i : int, bestLen : int, bestCid : int) : int =
                if i >= nCl then bestCid
                else if Array.sub (satCount, i) = 0 then
                  let
                    val rem = Array.sub (clLen, i) - Array.sub (falseCount, i)
                  in
                    if rem < bestLen then
                      if rem <= 2 then i
                      else scan (i + 1, rem, i)
                    else
                      scan (i + 1, bestLen, bestCid)
                  end
                else
                  scan (i + 1, bestLen, bestCid)
              val bestCid = scan (0, numVars + 2, ~1)
            in
              if bestCid <> ~1 then
                (case findUnassignedInClause bestCid of
                   SOME c => codeVar c
                 | NONE => 0)
              else
                let
                  fun firstFree v =
                    if v >= numVars then 0
                    else if Array.sub (assign, v) = 0 then v
                    else firstFree (v + 1)
                in
                  firstFree 0
                end
            end

          fun search (initUnits : int list) : dpll_result =
            let
              val savedTrail = !trailLen
            in
              case propagateDpll (initUnits, []) of
                Inl (conflCid, stepsRev) =>
                  (conflicts := !conflicts + 1;
                   undoTo savedTrail;
                   if !conflicts > #maxConflicts bdg then
                     DpllUnknown "Sat.solveDpll: conflict budget exceeded"
                   else
                     DpllUnsat (wrapUnits (stepsRev, DpllConflict conflCid)))
              | Inr stepsRev =>
                  let
                    val () = elimPure ()
                  in
                    if !unsatCount = 0 then
                      let
                        val m = extractModel ()
                      in
                        undoTo savedTrail;
                        DpllSat m
                      end
                    else
                      let
                        val () = decisions := !decisions + 1
                      in
                        if !decisions > #maxDecisions bdg then
                          (undoTo savedTrail;
                           DpllUnknown "Sat.solveDpll: decision budget exceeded")
                        else
                          let
                            val v = pickBranchVar ()
                            fun tryBranch (litCode : int) : dpll_result =
                              let
                                val branchSaved = !trailLen
                                val (conflOpt, units) = pushLit litCode
                              in
                                case conflOpt of
                                  SOME conflCid =>
                                    (conflicts := !conflicts + 1;
                                     undoTo branchSaved;
                                     if !conflicts > #maxConflicts bdg then
                                       DpllUnknown "Sat.solveDpll: conflict budget exceeded"
                                     else
                                       DpllUnsat (DpllConflict conflCid))
                                | NONE =>
                                    let
                                      val r = search units
                                    in
                                      undoTo branchSaved;
                                      r
                                    end
                              end
                          in
                            case tryBranch (2 * v) of
                              DpllSat m => (undoTo savedTrail; DpllSat m)
                            | DpllUnknown s => (undoTo savedTrail; DpllUnknown s)
                            | DpllUnsat pfT =>
                                (case tryBranch (2 * v + 1) of
                                   DpllSat m => (undoTo savedTrail; DpllSat m)
                                 | DpllUnknown s => (undoTo savedTrail; DpllUnknown s)
                                 | DpllUnsat pfF =>
                                     (undoTo savedTrail;
                                      DpllUnsat (wrapUnits (stepsRev, DpllSplit (v + 1, pfT, pfF)))))
                          end
                      end
                  end
            end
        in
          search (List.rev (!initUnitsRev))
        end
    end

  (* ---- Independent RUP Proof Verifier & CDCL Solver (delegated to SatProof / SatCore) ---- *)

  fun verifyRupProof (cnf0 as {numVars, clauses} : cnf, pf : rup_proof) : bool =
    if numVars > maxDimacsVars orelse Vector.length clauses > maxDimacsClauses then
      false
    else
      case SatProof.checkRup (cnf0, pf) of
        SatProof.Valid _ => true
      | SatProof.Invalid _ => false

  fun solveCdcl (bdg as {maxConflicts, maxDecisions} : solver_budget) (cnf0 : cnf) : cdcl_result =
    let
      val () = validateBudget bdg
      val () = validateCnf cnf0
      val opts : SatCore.options = {
        restarts = SatCore.Luby 64,
        inprocessing = false,
        phaseSaving = true,
        proofMode = SatCore.LogRup,
        limits = baseLimits (maxDimacsBytes, Int.max (1, maxConflicts), Int.max (1, maxDecisions))
      }
    in
      case mapSatError (fn () => SatCore.solve opts cnf0) of
        SatCore.Sat {model, conflicts, decisions, ...} =>
          if conflicts > maxConflicts then
            CdclUnknown "Sat.solveCdcl: conflict budget exceeded"
          else if decisions > maxDecisions then
            CdclUnknown "Sat.solveCdcl: decision budget exceeded"
          else
            CdclSat model
      | SatCore.Unsat {proof = SatCore.ProofRup pf, conflicts, decisions, ...} =>
          if conflicts > maxConflicts then
            CdclUnknown "Sat.solveCdcl: conflict budget exceeded"
          else if decisions > maxDecisions then
            CdclUnknown "Sat.solveCdcl: decision budget exceeded"
          else
            CdclUnsat pf
      | SatCore.Unsat _ =>
          CdclUnknown "Sat.solveCdcl: missing RUP proof"
      | SatCore.Unknown {reason, ...} =>
          CdclUnknown reason
    end

  (* ---- Term <-> Bdd Bridge over lib/bdd ---- *)

  fun bddFromTerm (mgr : Bdd.manager, enc : prop_encoding, tm : Term.t) : Bdd.node * (Term.var * int) list =
    let
      val () = validatePropEncoding enc
      val () = Term.validate (#sign enc, tm)
      val () =
        if Term.sortOf (#sign enc, tm) <> #propSort enc then
          raise Signature.LogicError "Sat.bddFromTerm: term does not have propSort"
        else ()

      val vs = Term.vars tm
      fun buildMap ([], idx, pairsRev, tbl) = (List.rev pairsRev, tbl)
        | buildMap (v :: rest, idx, pairsRev, tbl) =
            if #sort v <> #propSort enc then
              raise Signature.LogicError "Sat.bddFromTerm: variable does not have propSort"
            else
              buildMap (rest, idx + 1, (v, idx) :: pairsRev,
                        VarMap.insert (tbl, v, idx))
      val (varMap, varTbl) =
        buildMap (vs, 1, ([] : (Term.var * int) list), (VarMap.empty : int VarMap.map))

      fun compile (t : Term.t) : Bdd.node =
        case t of
          Term.Var v =>
            (case VarMap.find (varTbl, v) of
               SOME idx => Bdd.var (mgr, idx)
             | NONE => raise Signature.LogicError "Sat.bddFromTerm: missing variable mapping")
        | Term.App (sym, args) =>
            if symMatchesOpt (sym, #topSym enc) then
              (case args of
                 [] => Bdd.one mgr
               | _ => raise Signature.LogicError "Sat.bddFromTerm: invalid arity for topSym")
            else if symMatchesOpt (sym, #botSym enc) then
              (case args of
                 [] => Bdd.zero mgr
               | _ => raise Signature.LogicError "Sat.bddFromTerm: invalid arity for botSym")
            else if sym = #notSym enc then
              (case args of
                 [a] => Bdd.neg (mgr, compile a)
               | _ => raise Signature.LogicError "Sat.bddFromTerm: invalid arity for notSym")
            else if sym = #andSym enc then
              (case args of
                 [a, b] => Bdd.conj (mgr, compile a, compile b)
               | _ => raise Signature.LogicError "Sat.bddFromTerm: invalid arity for andSym")
            else if sym = #orSym enc then
              (case args of
                 [a, b] => Bdd.disj (mgr, compile a, compile b)
               | _ => raise Signature.LogicError "Sat.bddFromTerm: invalid arity for orSym")
            else if symMatchesOpt (sym, #xorSym enc) then
              (case args of
                 [a, b] => Bdd.xor (mgr, compile a, compile b)
               | _ => raise Signature.LogicError "Sat.bddFromTerm: invalid arity for xorSym")
            else if symMatchesOpt (sym, #implSym enc) then
              (case args of
                 [a, b] => Bdd.imp (mgr, compile a, compile b)
               | _ => raise Signature.LogicError "Sat.bddFromTerm: invalid arity for implSym")
            else if symMatchesOpt (sym, #iffSym enc) then
              (case args of
                 [a, b] => Bdd.iff (mgr, compile a, compile b)
               | _ => raise Signature.LogicError "Sat.bddFromTerm: invalid arity for iffSym")
            else
              raise Signature.LogicError "Sat.bddFromTerm: unsupported symbol in propositional term"
    in
      (compile tm, varMap)
    end

  fun bddToTerm (mgr : Bdd.manager, enc : prop_encoding, varMap : (int * Term.var) list, n : Bdd.node) : Term.t =
    let
      val () = validatePropEncoding enc
      val () =
        if not (Bdd.isValid (mgr, n)) then
          raise Signature.LogicError "Sat.bddToTerm: invalid ROBDD node handle"
        else ()
      val ps = #propSort enc
      val varTbl = buildReverseVarTable (0, enc, varMap)
      val fallbackVar =
        case varMap of
          (_, v) :: _ => v
        | [] => Term.mkVar ("_bdd", ps)

      val bF = Bdd.zero mgr
      val bT = Bdd.one mgr
      val nodeBudget : int ref = ref Term.maxTermNodes

      fun charge (k : int) : unit =
        let
          val rem = !nodeBudget - k
        in
          if rem < 0 then
            raise Signature.LogicError "Sat.bddToTerm: expanded term exceeds Term.maxTermNodes"
          else
            nodeBudget := rem
        end

      fun varOf (idx : int) : Term.var =
        case IntMap.find (varTbl, idx) of
          SOME v => v
        | NONE => Term.mkVar ("_b" ^ Int.toString idx, ps)

      fun expand (u : Bdd.node, depth : int) : Term.t =
        if depth > Term.maxTermDepth - 4 then
          raise Signature.LogicError "Sat.bddToTerm: expanded term exceeds Term.maxTermDepth"
        else
          case Bdd.inspect (mgr, u) of
            NONE =>
              if u = bF then (charge 4; mkBotTerm (enc, fallbackVar))
              else (charge 4; mkTopTerm (enc, fallbackVar))
          | SOME (v, lo, hi) =>
              let
                val xv = Term.Var (varOf v)
              in
                if lo = bF andalso hi = bT then
                  (charge 1; xv)
                else if lo = bT andalso hi = bF then
                  (charge 2; Term.App (#notSym enc, [xv]))
                else if lo = bF then
                  let
                    val tHi = expand (hi, depth + 1)
                  in
                    charge 2;
                    Term.App (#andSym enc, [xv, tHi])
                  end
                else if hi = bF then
                  let
                    val tLo = expand (lo, depth + 1)
                  in
                    charge 3;
                    Term.App (#andSym enc, [Term.App (#notSym enc, [xv]), tLo])
                  end
                else if lo = bT then
                  let
                    val tHi = expand (hi, depth + 1)
                  in
                    charge 3;
                    Term.App (#orSym enc, [Term.App (#notSym enc, [xv]), tHi])
                  end
                else if hi = bT then
                  let
                    val tLo = expand (lo, depth + 1)
                  in
                    charge 2;
                    Term.App (#orSym enc, [xv, tLo])
                  end
                else
                  let
                    val tHi = expand (hi, depth + 2)
                    val tLo = expand (lo, depth + 3)
                  in
                    charge 6;
                    Term.App (#orSym enc,
                              [Term.App (#andSym enc, [xv, tHi]),
                               Term.App (#andSym enc, [Term.App (#notSym enc, [xv]), tLo])])
                  end
              end

      val res = expand (n, 0)
      val () = Term.validate (#sign enc, res)
    in
      res
    end
end
