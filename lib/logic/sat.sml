(* Efficient propositional logic representations and solvers: Tseitin and
   standard CNF, DIMACS codec, classic DPLL, production CDCL (2-watched
   literals, 1-UIP, VSIDS, Luby restarts, RUP proofs), and canonical
   hash-consed ROBDDs (docs/plans/lib/logic.md, M9). *)

(* Implements: SAT *)
structure Sat :> SAT =
struct
  type lit = int
  type clause = lit vector
  type cnf = {numVars : int, clauses : clause vector}
  type model = (int * bool) list
  type rup_proof = {lemmas : clause list}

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

  fun validateCnf ({numVars, clauses} : cnf) : unit =
    if numVars < 0 then
      raise Signature.LogicError "Sat.validateCnf: numVars must be non-negative"
    else if numVars > maxDimacsVars then
      raise Signature.LogicError "Sat.validateCnf: numVars exceeds maximum limit"
    else if Vector.length clauses > maxDimacsClauses then
      raise Signature.LogicError "Sat.validateCnf: clause count exceeds maxDimacsClauses"
    else
      let
        val nCl = Vector.length clauses
        fun checkClause (cl : clause, j : int, len : int) : unit =
          if j >= len then ()
          else
            let
              val l = Vector.sub (cl, j)
            in
              if l = 0 then
                raise Signature.LogicError "Sat.validateCnf: literal 0 is invalid"
              else if l < ~numVars orelse l > numVars then
                raise Signature.LogicError "Sat.validateCnf: literal variable out of range"
              else
                checkClause (cl, j + 1, len)
            end
        fun checkAll (i : int) : unit =
          if i >= nCl then ()
          else
            let
              val cl = Vector.sub (clauses, i)
            in
              checkClause (cl, 0, Vector.length cl);
              checkAll (i + 1)
            end
      in
        checkAll 0
      end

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

  (* ---- DIMACS Codec ---- *)

  fun parseDimacsWithLimit (maxBytes : int) (text : string) : cnf =
    let
      val len = String.size text
      val () =
        if maxBytes <= 0 then
          raise Signature.LogicError "Sat.parseDimacs: maxBytes must be positive"
        else if len > maxBytes then
          raise Signature.LogicError "Sat.parseDimacs: input exceeds maximum byte limit"
        else ()

      fun isHorizWs c = (c = #" " orelse c = #"\t" orelse c = #"\r")
      fun isWs c = (isHorizWs c orelse c = #"\n")
      val isDigit = Ascii.isDigit

      fun skipLine (i : int) : int =
        if i >= len then len
        else if String.sub (text, i) = #"\n" then i + 1
        else skipLine (i + 1)

      fun skipHorizWs (i : int) : int =
        if i < len andalso isHorizWs (String.sub (text, i)) then skipHorizWs (i + 1)
        else i

      fun skipBlanksAndComments (i : int) : int =
        if i >= len then len
        else
          let
            val j = skipHorizWs i
          in
            if j >= len then len
            else
              let
                val c = String.sub (text, j)
              in
                if c = #"\n" then skipBlanksAndComments (j + 1)
                else if c = #"c" then
                  skipBlanksAndComments (skipLine (j + 1))
                else
                  j
              end
          end

      fun parseBoundedNat (i : int, limit : int, label : string) : int * int =
        if i >= len orelse not (isDigit (String.sub (text, i))) then
          raise Signature.LogicError ("Sat.parseDimacs: expected non-negative integer for " ^ label)
        else
          let
            fun loop (k : int, acc : int) : int * int =
              if k < len andalso isDigit (String.sub (text, k)) then
                let
                  val d = Char.ord (String.sub (text, k)) - Char.ord #"0"
                in
                  if d > limit orelse acc > (limit - d) div 10 then
                    raise Signature.LogicError ("Sat.parseDimacs: " ^ label ^ " exceeds limit")
                  else
                    loop (k + 1, acc * 10 + d)
                end
              else
                (acc, k)
          in
            loop (i, 0)
          end

      (* Parse `p cnf <numVars> <numClauses>` header. *)
      val h0 = skipBlanksAndComments 0
      val _ =
        if h0 >= len orelse String.sub (text, h0) <> #"p" then
          raise Signature.LogicError "Sat.parseDimacs: missing 'p cnf' header"
        else ()
      val h1 = h0 + 1
      val _ =
        if h1 >= len orelse not (isHorizWs (String.sub (text, h1))) then
          raise Signature.LogicError "Sat.parseDimacs: malformed header after 'p'"
        else ()
      val h2 = skipHorizWs h1
      val _ =
        if h2 + 3 > len orelse String.substring (text, h2, 3) <> "cnf" then
          raise Signature.LogicError "Sat.parseDimacs: header format must be 'cnf'"
        else ()
      val h3 = h2 + 3
      val _ =
        if h3 >= len orelse not (isHorizWs (String.sub (text, h3))) then
          raise Signature.LogicError "Sat.parseDimacs: expected whitespace after 'cnf'"
        else ()
      val h4 = skipHorizWs h3
      val (numVars, h5) = parseBoundedNat (h4, maxDimacsVars, "numVars")
      val _ =
        if h5 >= len orelse not (isHorizWs (String.sub (text, h5))) then
          raise Signature.LogicError "Sat.parseDimacs: expected whitespace after numVars"
        else ()
      val h6 = skipHorizWs h5
      val (numClauses, h7) = parseBoundedNat (h6, maxDimacsClauses, "numClauses")
      val h8 = skipHorizWs h7
      val bodyStart =
        if h8 >= len then len
        else if String.sub (text, h8) = #"\n" then h8 + 1
        else raise Signature.LogicError "Sat.parseDimacs: unexpected trailing tokens on header line"

      (* Parse clause body. *)
      fun parseLitToken (i : int) : int * int =
        let
          val c = String.sub (text, i)
          val (neg, startIdx) =
            if c = #"-" then (true, i + 1)
            else if isDigit c then (false, i)
            else raise Signature.LogicError "Sat.parseDimacs: unexpected character in clause section"
          val _ =
            if startIdx >= len orelse not (isDigit (String.sub (text, startIdx))) then
              raise Signature.LogicError "Sat.parseDimacs: expected digits in literal"
            else ()
          fun digits (k : int, acc : int) : int * int =
            if k < len andalso isDigit (String.sub (text, k)) then
              let
                val d = Char.ord (String.sub (text, k)) - Char.ord #"0"
              in
                if d > numVars orelse acc > (numVars - d) div 10 then
                  raise Signature.LogicError "Sat.parseDimacs: literal variable exceeds numVars"
                else
                  digits (k + 1, acc * 10 + d)
              end
            else
              (acc, k)
          val (mag, afterIdx) = digits (startIdx, 0)
        in
          if afterIdx < len andalso not (isWs (String.sub (text, afterIdx))) then
            raise Signature.LogicError "Sat.parseDimacs: malformed literal token"
          else if neg andalso mag = 0 then
            raise Signature.LogicError "Sat.parseDimacs: '-0' is not a valid literal"
          else
            (if neg then ~mag else mag, afterIdx)
        end

      fun parseBody (i : int, atLineStart : bool, curClause : lit list,
                     clausesRev : clause list, clCount : int, totalLits : int) : clause list * int =
        if i >= len then
          (case curClause of
             [] => (clausesRev, clCount)
           | _ => raise Signature.LogicError "Sat.parseDimacs: unterminated clause at EOF")
        else
          let
            val c = String.sub (text, i)
          in
            if isHorizWs c then
              parseBody (i + 1, atLineStart, curClause, clausesRev, clCount, totalLits)
            else if c = #"\n" then
              parseBody (i + 1, true, curClause, clausesRev, clCount, totalLits)
            else if atLineStart andalso c = #"c" then
              parseBody (skipLine (i + 1), true, curClause, clausesRev, clCount, totalLits)
            else if c = #"%" andalso
                    (i + 1 >= len orelse isWs (String.sub (text, i + 1))) then
              (case curClause of
                 [] => (clausesRev, clCount)
               | _ => raise Signature.LogicError "Sat.parseDimacs: unterminated clause before '%'")
            else
              let
                val (litVal, nextI) = parseLitToken i
              in
                if litVal = 0 then
                  let
                    val nextCount = clCount + 1
                  in
                    if nextCount > numClauses then
                      raise Signature.LogicError "Sat.parseDimacs: more clauses than declared in header"
                    else
                      parseBody (nextI, false, [],
                                 Vector.fromList (List.rev curClause) :: clausesRev,
                                 nextCount, totalLits)
                  end
                else
                  let
                    val nextLits = totalLits + 1
                  in
                    if nextLits > maxDimacsTotalLits then
                      raise Signature.LogicError "Sat.parseDimacs: total literal count exceeds limit"
                    else
                      parseBody (nextI, false, litVal :: curClause, clausesRev, clCount, nextLits)
                  end
              end
          end

      val (clausesRev, clCount) = parseBody (bodyStart, true, [], [], 0, 0)
    in
      if clCount <> numClauses then
        raise Signature.LogicError "Sat.parseDimacs: clause count does not match header"
      else
        {numVars = numVars, clauses = Vector.fromList (List.rev clausesRev)}
    end

  fun parseDimacs (text : string) : cnf =
    parseDimacsWithLimit maxDimacsBytes text

  fun toDimacs (cnf0 as {numVars, clauses} : cnf) : string =
    let
      val () = validateCnf cnf0
      val nCl = Vector.length clauses
      fun fmtLit (l : lit) : string =
        if l < 0 then "-" ^ Int.toString (~l) else Int.toString l
      fun addClause (i : int, acc : string list) : string list =
        if i >= nCl then acc
        else
          let
            val cl = Vector.sub (clauses, i)
            val m = Vector.length cl
            fun addLits (j : int, a : string list) : string list =
              if j >= m then "0\n" :: a
              else addLits (j + 1, " " :: fmtLit (Vector.sub (cl, j)) :: a)
          in
            addClause (i + 1, addLits (0, acc))
          end
      val header =
        "p cnf " ^ Int.toString numVars ^ " " ^ Int.toString nCl ^ "\n"
      val parts = addClause (0, [header])
    in
      String.concat (List.rev parts)
    end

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
    if not (isValidCnf cnf0) then
      false
    else
      let
        (* 0 = unassigned, 1 = true, ~1 = false *)
        val assign = Array.array (numVars, 0)
        fun loadModel [] = true
          | loadModel ((v, b) :: rest) =
              if v < 1 orelse v > numVars then
                false
              else
                let
                  val want = if b then 1 else ~1
                  val cur = Array.sub (assign, v - 1)
                in
                  if cur <> 0 andalso cur <> want then
                    false
                  else
                    (Array.update (assign, v - 1, want); loadModel rest)
                end
        fun litTrue (l : lit) : bool =
          if l > 0 then Array.sub (assign, l - 1) = 1
          else Array.sub (assign, ~l - 1) = ~1
        fun clauseSat (cl : clause, j : int, len : int) : bool =
          if j >= len then false
          else if litTrue (Vector.sub (cl, j)) then true
          else clauseSat (cl, j + 1, len)
        val nCl = Vector.length clauses
        fun allSat (i : int) : bool =
          if i >= nCl then true
          else
            let
              val cl = Vector.sub (clauses, i)
            in
              clauseSat (cl, 0, Vector.length cl) andalso allSat (i + 1)
            end
      in
        loadModel m andalso allSat 0
      end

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

  (* ---- Independent RUP Proof Verifier ---- *)

  fun verifyRupProof (cnf0 as {numVars, clauses} : cnf, {lemmas} : rup_proof) : bool =
    if not (isValidCnf cnf0) then
      false
    else if List.null lemmas then
      false
    else
      let
        val nCl = Vector.length clauses
        val initCap = if nCl < 64 then 64 else nCl * 2
        val dbClauses : int array DynArray.t =
          DynArray.new (initCap, Array.fromList ([] : int list))
        val dbEmpty : bool ref = ref false
        val dbUnits : int list ref = ref ([] : int list)
        val watches : int list array = Array.array (2 * numVars, ([] : int list))

        val assign : int array = Array.array (numVars, 0)
        val trail : int array = Array.array (numVars, 0)
        val trailLen : int ref = ref 0

        fun litVal (c : int) : int =
          let
            val a = Array.sub (assign, codeVar c)
          in
            if codeIsPos c then a else ~a
          end

        fun pushDbClause (codes : int list) : unit =
          case codes of
            [] => dbEmpty := true
          | [u] => dbUnits := u :: !dbUnits
          | _ =>
              let
                val arr = Array.fromList codes
                val cid = DynArray.length dbClauses
                val c0 = Array.sub (arr, 0)
                val c1 = Array.sub (arr, 1)
              in
                DynArray.push (dbClauses, arr);
                Array.update (watches, c0, cid :: Array.sub (watches, c0));
                Array.update (watches, c1, cid :: Array.sub (watches, c1))
              end

        fun loadInput (i : int) : unit =
          if i >= nCl then ()
          else
            (case dedupClauseCodes (Vector.sub (clauses, i)) of
               NONE => loadInput (i + 1)
             | SOME (codes, _) => (pushDbClause codes; loadInput (i + 1)))

        val () = loadInput 0

        fun assignLit (c : int) : bool =
          let
            val v = codeVar c
            val want = if codeIsPos c then 1 else ~1
            val cur = Array.sub (assign, v)
          in
            if cur = want then true
            else if cur = ~want then false
            else
              (Array.update (assign, v, want);
               Array.update (trail, !trailLen, c);
               trailLen := !trailLen + 1;
               true)
          end

        fun clearTrail () : unit =
          let
            fun loop i =
              if i >= !trailLen then trailLen := 0
              else
                (Array.update (assign, codeVar (Array.sub (trail, i)), 0);
                 loop (i + 1))
          in
            loop 0
          end

        fun propagateConflict (qhead : int) : bool =
          if qhead >= !trailLen then false
          else
            let
              val p = Array.sub (trail, qhead)
              val negP = negCode p
              val ws = Array.sub (watches, negP)

              fun scan ([], kept) =
                    (Array.update (watches, negP, kept);
                     propagateConflict (qhead + 1))
                | scan (cid :: rest, kept) =
                    let
                      val arr = DynArray.sub (dbClauses, cid)
                      val m = Array.length arr
                      val () =
                        if Array.sub (arr, 0) = negP then
                          let
                            val other = Array.sub (arr, 1)
                          in
                            Array.update (arr, 0, other);
                            Array.update (arr, 1, negP)
                          end
                        else ()
                      val first = Array.sub (arr, 0)
                    in
                      if litVal first = 1 then
                        scan (rest, cid :: kept)
                      else
                        let
                          fun findRepl k =
                            if k >= m then ~1
                            else if litVal (Array.sub (arr, k)) <> ~1 then k
                            else findRepl (k + 1)
                          val rk = findRepl 2
                        in
                          if rk <> ~1 then
                            let
                              val repl = Array.sub (arr, rk)
                            in
                              Array.update (arr, rk, negP);
                              Array.update (arr, 1, repl);
                              Array.update (watches, repl, cid :: Array.sub (watches, repl));
                              scan (rest, kept)
                            end
                          else
                            let
                              val fv = litVal first
                            in
                              if fv = ~1 then
                                (Array.update (watches, negP, List.revAppend (kept, cid :: rest));
                                 true)
                              else if assignLit first then
                                scan (rest, cid :: kept)
                              else
                                (Array.update (watches, negP, List.revAppend (kept, cid :: rest));
                                 true)
                            end
                        end
                    end
            in
              scan (ws, [])
            end

        fun checkLemmaValid (cl : clause) : bool =
          let
            val m = Vector.length cl
            fun loop i =
              if i >= m then true
              else if isValidLit (numVars, Vector.sub (cl, i)) then loop (i + 1)
              else false
          in
            loop 0
          end

        fun checkRup (codesOpt : (int list * bool) option) : bool =
          if !dbEmpty then
            true
          else
            (case codesOpt of
               NONE =>
                 (* Tautological lemma: assuming negation forces contradiction immediately. *)
                 true
             | SOME (codes, _) =>
                 let
                   fun assumeNeg [] = true
                     | assumeNeg (c :: cs) = assignLit (negCode c) andalso assumeNeg cs
                   fun assumeUnits [] = true
                     | assumeUnits (u :: us) = assignLit u andalso assumeUnits us
                   val ok =
                     if not (assumeNeg codes) then true
                     else if not (assumeUnits (!dbUnits)) then true
                     else propagateConflict 0
                   val () = clearTrail ()
                 in
                   ok
                 end)

        fun verifyAll (ls : clause list, count : int, lastWasEmpty : bool) : bool =
          case ls of
            [] => lastWasEmpty
          | cl :: rest =>
              if count >= maxDimacsClauses then
                false
              else if not (checkLemmaValid cl) then
                false
              else
                let
                  val codesOpt = dedupClauseCodes cl
                in
                  if not (checkRup codesOpt) then
                    false
                  else
                    let
                      val () =
                        case codesOpt of
                          NONE => ()
                        | SOME (codes, _) => pushDbClause codes
                    in
                      verifyAll (rest, count + 1, Vector.length cl = 0)
                    end
                end
      in
        verifyAll (lemmas, 0, false)
      end

  (* ---- Production CDCL Solver (2WL, 1-UIP, Minimization, VSIDS, Luby, RUP) ---- *)

  fun luby (i : int) : int =
    let
      fun go k =
        let
          fun findSize (sz, p) =
            if sz >= k then (sz, p)
            else findSize (2 * sz + 1, 2 * p)
          val (sz, p) = findSize (1, 1)
        in
          if sz = k then p
          else go (k - ((sz - 1) div 2))
        end
    in
      if i <= 1 then 1 else go i
    end

  fun solveCdcl (bdg : solver_budget) (cnf0 as {numVars, clauses} : cnf) : cdcl_result =
    let
      val () = validateBudget bdg
      val () = validateCnf cnf0
      val nCl = Vector.length clauses

      val initCap = if nCl < 64 then 64 else nCl * 2
      val clauseDb : int array DynArray.t =
        DynArray.new (initCap, Array.fromList ([] : int list))
      val watches : int list array = Array.array (2 * numVars, ([] : int list))

      (* Assignment state *)
      val assign : int array = Array.array (numVars, 0)
      val savedPhase : int array = Array.array (numVars, ~1)
      val level : int array = Array.array (numVars, 0)
      val reason : int array = Array.array (numVars, ~1)
      val trail : int array = Array.array (numVars, 0)
      val trailLen : int ref = ref 0
      val trailLim : int array = Array.array (numVars + 1, 0)
      val decisionLevel : int ref = ref 0
      val qhead : int ref = ref 0

      (* RUP proof log *)
      val rupRev : clause list ref = ref ([] : clause list)
      fun logRupCodes (codes : int list) : unit =
        rupRev := Vector.fromList (List.map codeToLit codes) :: !rupRev

      fun litVal (c : int) : int =
        let
          val a = Array.sub (assign, codeVar c)
        in
          if codeIsPos c then a else ~a
        end

      fun enqueue (c : int, rsn : int) : bool =
        let
          val v = codeVar c
          val want = if codeIsPos c then 1 else ~1
          val cur = Array.sub (assign, v)
        in
          if cur = want then true
          else if cur = ~want then false
          else
            (Array.update (assign, v, want);
             Array.update (level, v, !decisionLevel);
             Array.update (reason, v, rsn);
             Array.update (trail, !trailLen, c);
             trailLen := !trailLen + 1;
             true)
        end

      fun addClauseArr (arr : int array) : int =
        let
          val cid = DynArray.length clauseDb
          val c0 = Array.sub (arr, 0)
          val c1 = Array.sub (arr, 1)
        in
          DynArray.push (clauseDb, arr);
          Array.update (watches, c0, cid :: Array.sub (watches, c0));
          Array.update (watches, c1, cid :: Array.sub (watches, c1));
          cid
        end

      (* Load initial clauses; returns false on immediate level-0 contradiction. *)
      fun loadClauses (i : int) : bool =
        if i >= nCl then true
        else
          (case dedupClauseCodes (Vector.sub (clauses, i)) of
             NONE => loadClauses (i + 1)
           | SOME (codes, hadDup) =>
               let
                 val () = if hadDup then logRupCodes codes else ()
               in
                 case codes of
                   [] => false
                 | [u] =>
                     if enqueue (u, ~1) then loadClauses (i + 1)
                     else false
                 | _ =>
                     (ignore (addClauseArr (Array.fromList codes));
                      loadClauses (i + 1))
               end)

      (* 2WL propagation: returns SOME conflictCid or NONE. *)
      fun propagate () : int option =
        if !qhead >= !trailLen then NONE
        else
          let
            val p = Array.sub (trail, !qhead)
            val () = qhead := !qhead + 1
            val negP = negCode p
            val ws = Array.sub (watches, negP)

            fun scan ([], kept) =
                  (Array.update (watches, negP, kept);
                   propagate ())
              | scan (cid :: rest, kept) =
                  let
                    val arr = DynArray.sub (clauseDb, cid)
                    val m = Array.length arr
                    val () =
                      if Array.sub (arr, 0) = negP then
                        let
                          val other = Array.sub (arr, 1)
                        in
                          Array.update (arr, 0, other);
                          Array.update (arr, 1, negP)
                        end
                      else ()
                    val first = Array.sub (arr, 0)
                  in
                    if litVal first = 1 then
                      scan (rest, cid :: kept)
                    else
                      let
                        fun findRepl k =
                          if k >= m then ~1
                          else if litVal (Array.sub (arr, k)) <> ~1 then k
                          else findRepl (k + 1)
                        val rk = findRepl 2
                      in
                        if rk <> ~1 then
                          let
                            val repl = Array.sub (arr, rk)
                          in
                            Array.update (arr, rk, negP);
                            Array.update (arr, 1, repl);
                            Array.update (watches, repl, cid :: Array.sub (watches, repl));
                            scan (rest, kept)
                          end
                        else
                          let
                            val fv = litVal first
                          in
                            if fv = ~1 then
                              (Array.update (watches, negP, List.revAppend (kept, cid :: rest));
                               SOME cid)
                            else if enqueue (first, cid) then
                              scan (rest, cid :: kept)
                            else
                              (Array.update (watches, negP, List.revAppend (kept, cid :: rest));
                               SOME cid)
                          end
                      end
                  end
          in
            scan (ws, [])
          end

      (* VSIDS activity and deterministic binary max-heap. *)
      val activity : real array = Array.array (numVars, 0.0)
      val varInc : real ref = ref 1.0
      val varDecay : real = 0.95
      val heap : int array = Array.array (numVars, 0)
      val heapPos : int array = Array.array (numVars, ~1)
      val heapSize : int ref = ref 0

      fun higherPrio (u : int, v : int) : bool =
        let
          val au = Array.sub (activity, u)
          val av = Array.sub (activity, v)
        in
          au > av orelse (not (av > au) andalso u < v)
        end

      fun siftUp (pos0 : int) : unit =
        let
          val v = Array.sub (heap, pos0)
          fun loop pos =
            if pos <= 0 then
              (Array.update (heap, pos, v);
               Array.update (heapPos, v, pos))
            else
              let
                val parent = (pos - 1) div 2
                val pv = Array.sub (heap, parent)
              in
                if higherPrio (v, pv) then
                  (Array.update (heap, pos, pv);
                   Array.update (heapPos, pv, pos);
                   loop parent)
                else
                  (Array.update (heap, pos, v);
                   Array.update (heapPos, v, pos))
              end
        in
          loop pos0
        end

      fun siftDown (pos0 : int) : unit =
        let
          val sz = !heapSize
          val v = Array.sub (heap, pos0)
          fun loop pos =
            let
              val left = 2 * pos + 1
            in
              if left >= sz then
                (Array.update (heap, pos, v);
                 Array.update (heapPos, v, pos))
              else
                let
                  val right = left + 1
                  val lv = Array.sub (heap, left)
                  val (bestPos, bestV) =
                    if right < sz then
                      let
                        val rv = Array.sub (heap, right)
                      in
                        if higherPrio (rv, lv) then (right, rv) else (left, lv)
                      end
                    else
                      (left, lv)
                in
                  if higherPrio (bestV, v) then
                    (Array.update (heap, pos, bestV);
                     Array.update (heapPos, bestV, pos);
                     loop bestPos)
                  else
                    (Array.update (heap, pos, v);
                     Array.update (heapPos, v, pos))
                end
            end
        in
          if sz > 0 then loop pos0 else ()
        end

      fun heapInsert (v : int) : unit =
        if Array.sub (heapPos, v) <> ~1 then ()
        else
          let
            val pos = !heapSize
          in
            Array.update (heap, pos, v);
            Array.update (heapPos, v, pos);
            heapSize := pos + 1;
            siftUp pos
          end

      fun heapPopMax () : int option =
        let
          val sz = !heapSize
        in
          if sz <= 0 then NONE
          else
            let
              val top = Array.sub (heap, 0)
              val last = Array.sub (heap, sz - 1)
            in
              Array.update (heapPos, top, ~1);
              heapSize := sz - 1;
              if sz > 1 then
                (Array.update (heap, 0, last);
                 Array.update (heapPos, last, 0);
                 siftDown 0)
              else ();
              SOME top
            end
        end

      fun initHeap (v : int) : unit =
        if v >= numVars then ()
        else (heapInsert v; initHeap (v + 1))

      val () = initHeap 0

      fun rescaleActivities () : unit =
        let
          val scale = 1.0e~100
          fun loop i =
            if i >= numVars then ()
            else
              (Array.update (activity, i, Array.sub (activity, i) * scale);
               loop (i + 1))
          fun heapify i =
            if i < 0 then ()
            else (siftDown i; heapify (i - 1))
        in
          loop 0;
          varInc := !varInc * scale;
          heapify ((!heapSize div 2) - 1)
        end

      fun bumpVar (v : int) : unit =
        let
          val a = Array.sub (activity, v) + !varInc
        in
          Array.update (activity, v, a);
          if a > 1.0e100 then rescaleActivities () else ();
          let
            val pos = Array.sub (heapPos, v)
          in
            if pos <> ~1 then siftUp pos else ()
          end
        end

      fun decayActivities () : unit =
        (varInc := !varInc / varDecay;
         if !varInc > 1.0e100 then rescaleActivities () else ())

      fun cancelUntil (targetLvl : int) : unit =
        if !decisionLevel <= targetLvl then ()
        else
          let
            val lim = Array.sub (trailLim, targetLvl)
            fun loop i =
              if i < lim then ()
              else
                let
                  val c = Array.sub (trail, i)
                  val v = codeVar c
                in
                  Array.update (savedPhase, v, Array.sub (assign, v));
                  Array.update (assign, v, 0);
                  Array.update (reason, v, ~1);
                  heapInsert v;
                  loop (i - 1)
                end
          in
            loop (!trailLen - 1);
            trailLen := lim;
            qhead := lim;
            decisionLevel := targetLvl
          end

      (* 1-UIP conflict analysis + recursive learned-clause minimization.
         seen states: 0 = unseen, 1 = in learnt / proven redundant, 2 = proven non-redundant (poison). *)
      val seen : int array = Array.array (numVars, 0)

      fun analyze (conflictCid : int) : int list * int =
        let
          val curLvl = !decisionLevel
          val seenVars : int list ref = ref ([] : int list)
          val learntRev : int list ref = ref ([] : int list)
          val pathC : int ref = ref 0
          val curP : int ref = ref (~1)
          val curConfl : int ref = ref conflictCid
          val trailIdx : int ref = ref (!trailLen - 1)

          fun processClause (cid : int, skipLit : int) : unit =
            let
              val arr = DynArray.sub (clauseDb, cid)
              val m = Array.length arr
              fun loop j =
                if j >= m then ()
                else
                  let
                    val q = Array.sub (arr, j)
                  in
                    if q = skipLit then
                      loop (j + 1)
                    else
                      let
                        val v = codeVar q
                        val lv = Array.sub (level, v)
                      in
                        if Array.sub (seen, v) = 0 andalso lv > 0 then
                          (bumpVar v;
                           Array.update (seen, v, 1);
                           seenVars := v :: !seenVars;
                           if lv >= curLvl then
                             pathC := !pathC + 1
                           else
                             learntRev := q :: !learntRev)
                        else ();
                        loop (j + 1)
                      end
                  end
            in
              loop 0
            end

          fun uipLoop () : unit =
            let
              val () = processClause (!curConfl, !curP)
              fun findNextSeen () =
                let
                  val tLit = Array.sub (trail, !trailIdx)
                in
                  if Array.sub (seen, codeVar tLit) <> 0 then tLit
                  else (trailIdx := !trailIdx - 1; findNextSeen ())
                end
              val p = findNextSeen ()
              val v = codeVar p
            in
              curP := p;
              curConfl := Array.sub (reason, v);
              Array.update (seen, v, 0);
              pathC := !pathC - 1;
              trailIdx := !trailIdx - 1;
              if !pathC > 0 then uipLoop () else ()
            end

          val () = uipLoop ()
          val uipLit = negCode (!curP)

          (* Recursive clause minimization preserving RUP with 3-state (seen/poison) memoization. *)
          val toClear : int list ref = ref ([] : int list)

          fun litRedundant (q : int) : bool =
            let
              val v0 = codeVar q
              val r0 = Array.sub (reason, v0)
            in
              if r0 = ~1 then false
              else
                let
                  fun markPoison [] = ()
                    | markPoison ((u, _) :: rest) =
                        (if u <> v0 andalso Array.sub (seen, u) = 0 then
                           (Array.update (seen, u, 2);
                            toClear := u :: !toClear)
                         else ();
                         markPoison rest)

                  fun dfs [] = true
                    | dfs ((v, j) :: stack) =
                        let
                          val r = Array.sub (reason, v)
                          val arr = DynArray.sub (clauseDb, r)
                          val m = Array.length arr
                        in
                          if j >= m then
                            (if v <> v0 andalso Array.sub (seen, v) = 0 then
                               (Array.update (seen, v, 1);
                                toClear := v :: !toClear)
                             else ();
                             dfs stack)
                          else
                            let
                              val l = Array.sub (arr, j)
                              val lv = codeVar l
                              val stLv = Array.sub (seen, lv)
                            in
                              if lv = v orelse Array.sub (level, lv) = 0 orelse stLv = 1 then
                                dfs ((v, j + 1) :: stack)
                              else if stLv = 2 orelse Array.sub (reason, lv) = ~1 then
                                (markPoison ((v, j) :: stack); false)
                              else
                                dfs ((lv, 0) :: (v, j + 1) :: stack)
                            end
                        end
                in
                  dfs [(v0, 0)]
                end
            end

          fun minimize ([], acc) = acc
            | minimize (q :: qs, acc) =
                if litRedundant q then minimize (qs, acc)
                else minimize (qs, q :: acc)

          val keptTail = minimize (!learntRev, [])

          fun clearList [] = ()
            | clearList (v :: vs) = (Array.update (seen, v, 0); clearList vs)
          val () = clearList (!seenVars)
          val () = clearList (!toClear)
        in
          case keptTail of
            [] => ([uipLit], 0)
          | first :: rest =>
              let
                fun pullMax (bestLit : int, bestLvl : int, [], othersRev : int list) =
                      (bestLit, bestLvl, List.rev othersRev)
                  | pullMax (bestLit, bestLvl, q :: qs, othersRev) =
                      let
                        val lv = Array.sub (level, codeVar q)
                      in
                        if lv > bestLvl then
                          pullMax (q, lv, qs, bestLit :: othersRev)
                        else
                          pullMax (bestLit, bestLvl, qs, q :: othersRev)
                      end
                val (secondLit, btLvl, others) =
                  pullMax (first, Array.sub (level, codeVar first), rest, [])
              in
                (uipLit :: secondLit :: others, btLvl)
              end
        end

      fun extractModel () : model =
        let
          fun build (v : int, acc : model) : model =
            if v < 0 then acc
            else build (v - 1, (v + 1, Array.sub (assign, v) = 1) :: acc)
        in
          build (numVars - 1, [])
        end

      fun pickBranchVar () : int option =
        case heapPopMax () of
          NONE => NONE
        | SOME v =>
            if Array.sub (assign, v) = 0 then SOME v
            else pickBranchVar ()

      val totalConflicts : int ref = ref 0
      val totalDecisions : int ref = ref 0
      val restartBase : int = 64
      val restartIdx : int ref = ref 1
      val conflictsSinceRestart : int ref = ref 0
      val nextRestartLimit : int ref = ref (restartBase * luby 1)

      fun finishUnsat () : cdcl_result =
        (logRupCodes [];
         CdclUnsat {lemmas = List.rev (!rupRev)})

      fun searchLoop () : cdcl_result =
        case propagate () of
          SOME conflCid =>
            if !decisionLevel = 0 then
              finishUnsat ()
            else
              let
                val () = totalConflicts := !totalConflicts + 1
              in
                if !totalConflicts > #maxConflicts bdg then
                  CdclUnknown "Sat.solveCdcl: conflict budget exceeded"
                else
                  let
                    val (learntCodes, btLvl) = analyze conflCid
                    val () = logRupCodes learntCodes
                    val () = cancelUntil btLvl
                    val () =
                      case learntCodes of
                        [u] => ignore (enqueue (u, ~1))
                      | u :: _ =>
                          let
                            val newCid = addClauseArr (Array.fromList learntCodes)
                          in
                            ignore (enqueue (u, newCid))
                          end
                      | [] => ()
                    val () = decayActivities ()
                    val () = conflictsSinceRestart := !conflictsSinceRestart + 1
                    val () =
                      if !conflictsSinceRestart >= !nextRestartLimit then
                        (cancelUntil 0;
                         conflictsSinceRestart := 0;
                         restartIdx := !restartIdx + 1;
                         nextRestartLimit := restartBase * luby (!restartIdx))
                      else
                        ()
                  in
                    searchLoop ()
                  end
              end
        | NONE =>
            (case pickBranchVar () of
               NONE => CdclSat (extractModel ())
             | SOME v =>
                 let
                   val () = totalDecisions := !totalDecisions + 1
                 in
                   if !totalDecisions > #maxDecisions bdg then
                     CdclUnknown "Sat.solveCdcl: decision budget exceeded"
                   else
                     let
                       val curLvl = !decisionLevel
                       val () = Array.update (trailLim, curLvl, !trailLen)
                       val () = decisionLevel := curLvl + 1
                       val litCode =
                         if Array.sub (savedPhase, v) > 0 then 2 * v else 2 * v + 1
                       val _ = enqueue (litCode, ~1)
                     in
                       searchLoop ()
                     end
                 end)
    in
      if not (loadClauses 0) then
        finishUnsat ()
      else
        searchLoop ()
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
