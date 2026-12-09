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

  type bdd_node = int

  datatype bdd_op =
      BddAnd
    | BddOr
    | BddXor
    | BddImpl
    | BddIff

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
  val maxSatCountVars : int = 100000

  (* ---- Internal Persistent AVL Map ---- *)

  datatype ('k, 'v) avl =
      AvlEmpty
    | AvlNode of int * ('k, 'v) avl * 'k * 'v * ('k, 'v) avl

  fun avlHeight AvlEmpty = 0
    | avlHeight (AvlNode (h, _, _, _, _)) = h

  fun avlMk (l, k, v, r) =
    let
      val hl = avlHeight l
      val hr = avlHeight r
    in
      AvlNode (1 + (if hl >= hr then hl else hr), l, k, v, r)
    end

  fun avlBalance (l, k, v, r) =
    let
      val hl = avlHeight l
      val hr = avlHeight r
    in
      if hl > hr + 1 then
        (case l of
           AvlNode (_, ll, lk, lv, lr) =>
             if avlHeight ll >= avlHeight lr then
               avlMk (ll, lk, lv, avlMk (lr, k, v, r))
             else
               (case lr of
                  AvlNode (_, lrl, lrk, lrv, lrr) =>
                    avlMk (avlMk (ll, lk, lv, lrl), lrk, lrv, avlMk (lrr, k, v, r))
                | AvlEmpty => avlMk (l, k, v, r))
         | AvlEmpty => avlMk (l, k, v, r))
      else if hr > hl + 1 then
        (case r of
           AvlNode (_, rl, rk, rv, rr) =>
             if avlHeight rr >= avlHeight rl then
               avlMk (avlMk (l, k, v, rl), rk, rv, rr)
             else
               (case rl of
                  AvlNode (_, rll, rlk, rlv, rlr) =>
                    avlMk (avlMk (l, k, v, rll), rlk, rlv, avlMk (rlr, rk, rv, rr))
                | AvlEmpty => avlMk (l, k, v, r))
         | AvlEmpty => avlMk (l, k, v, r))
      else
        avlMk (l, k, v, r)
    end

  fun avlLookup (cmp : 'k * 'k -> order) (tree : ('k, 'v) avl, key : 'k) : 'v option =
    case tree of
      AvlEmpty => NONE
    | AvlNode (_, l, k, v, r) =>
        (case cmp (key, k) of
           LESS => avlLookup cmp (l, key)
         | GREATER => avlLookup cmp (r, key)
         | EQUAL => SOME v)

  fun avlInsert (cmp : 'k * 'k -> order) (tree : ('k, 'v) avl, key : 'k, value : 'v) : ('k, 'v) avl =
    case tree of
      AvlEmpty => AvlNode (1, AvlEmpty, key, value, AvlEmpty)
    | AvlNode (h, l, k, v, r) =>
        (case cmp (key, k) of
           LESS => avlBalance (avlInsert cmp (l, key, value), k, v, r)
         | GREATER => avlBalance (l, k, v, avlInsert cmp (r, key, value))
         | EQUAL => AvlNode (h, l, key, value, r))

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
      fun insertSorted (x : int, xs : int list) : (int list * bool) option =
        case xs of
          [] => SOME ([x], false)
        | y :: ys =>
            if x = y then SOME (xs, true)
            else if x = negCode y then NONE
            else if x < y then SOME (x :: xs, false)
            else
              (case insertSorted (x, ys) of
                 NONE => NONE
               | SOME (rest, dup) => SOME (y :: rest, dup))
      fun loop (i : int, acc : int list, hadDup : bool) : (int list * bool) option =
        if i >= len then SOME (acc, hadDup)
        else
          let
            val code = litToCode (Vector.sub (cl, i))
          in
            case insertSorted (code, acc) of
              NONE => NONE
            | SOME (acc', dup) => loop (i + 1, acc', hadDup orelse dup)
          end
    in
      loop (0, [], false)
    end

  (* ---- DIMACS Codec ---- *)

  fun parseDimacs (text : string) : cnf =
    let
      val len = String.size text

      fun isHorizWs c = (c = #" " orelse c = #"\t" orelse c = #"\r")
      fun isWs c = (isHorizWs c orelse c = #"\n")
      fun isDigit c = (c >= #"0" andalso c <= #"9")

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
                  if acc > limit orelse (acc * 10 + d) > limit then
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
                if acc > numVars orelse (acc * 10 + d) > numVars then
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
                           avlInsert Term.compareVar (tbl, v, idx))

      val (varMap, varTbl, firstFresh) =
        buildVarMap (vs, 1, ([] : (Term.var * int) list), (AvlEmpty : (Term.var, int) avl))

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
            (case avlLookup Term.compareVar (varTbl, v) of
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

  fun buildReverseVarTable (enc : prop_encoding, varNames : (int * Term.var) list) : (int, Term.var) avl =
    let
      val ps = #propSort enc
      fun ins ([], tbl) = tbl
        | ins ((idx, v) :: rest, tbl) =
            if idx < 1 then
              raise Signature.LogicError "Sat: variable index in varNames must be >= 1"
            else if #sort v <> ps then
              raise Signature.LogicError "Sat: variable sort in varNames does not match propSort"
            else
              (case avlLookup Int.compare (tbl, idx) of
                 NONE => ins (rest, avlInsert Int.compare (tbl, idx, v))
               | SOME prev =>
                   if Term.compareVar (prev, v) = EQUAL then ins (rest, tbl)
                   else raise Signature.LogicError "Sat: conflicting duplicate variable index in varNames")
    in
      ins (varNames, (AvlEmpty : (int, Term.var) avl))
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
      val varTbl = buildReverseVarTable (enc, varNames)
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
        case avlLookup Int.compare (varTbl, idx) of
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
        val dbClauses : int array array ref =
          ref (Array.array (initCap, Array.fromList ([] : int list)))
        val dbLen : int ref = ref 0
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
                val cid = !dbLen
                val curArr = !dbClauses
                val cap = Array.length curArr
                val () =
                  if cid >= cap then
                    let
                      val newArr = Array.array (cap * 2, Array.fromList ([] : int list))
                      fun cp i =
                        if i >= cap then ()
                        else (Array.update (newArr, i, Array.sub (curArr, i)); cp (i + 1))
                    in
                      cp 0;
                      dbClauses := newArr
                    end
                  else
                    ()
                val c0 = Array.sub (arr, 0)
                val c1 = Array.sub (arr, 1)
              in
                Array.update (!dbClauses, cid, arr);
                dbLen := cid + 1;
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
              val cls = !dbClauses

              fun scan ([], kept) =
                    (Array.update (watches, negP, kept);
                     propagateConflict (qhead + 1))
                | scan (cid :: rest, kept) =
                    let
                      val arr = Array.sub (cls, cid)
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
      val clauseDb : int array array ref =
        ref (Array.array (initCap, Array.fromList ([] : int list)))
      val clauseCount : int ref = ref 0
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
          val cid = !clauseCount
          val cur = !clauseDb
          val cap = Array.length cur
          val () =
            if cid >= cap then
              let
                val next = Array.array (cap * 2, Array.fromList ([] : int list))
                fun cp i =
                  if i >= cap then ()
                  else (Array.update (next, i, Array.sub (cur, i)); cp (i + 1))
              in
                cp 0;
                clauseDb := next
              end
            else
              ()
          val c0 = Array.sub (arr, 0)
          val c1 = Array.sub (arr, 1)
        in
          Array.update (!clauseDb, cid, arr);
          clauseCount := cid + 1;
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
            val cls = !clauseDb

            fun scan ([], kept) =
                  (Array.update (watches, negP, kept);
                   propagate ())
              | scan (cid :: rest, kept) =
                  let
                    val arr = Array.sub (cls, cid)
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
        in
          loop 0;
          varInc := !varInc * scale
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

      (* 1-UIP conflict analysis + recursive learned-clause minimization. *)
      val seen : bool array = Array.array (numVars, false)

      fun analyze (conflictCid : int) : int list * int =
        let
          val cls = !clauseDb
          val curLvl = !decisionLevel
          val seenVars : int list ref = ref ([] : int list)
          val learntRev : int list ref = ref ([] : int list)
          val pathC : int ref = ref 0
          val curP : int ref = ref (~1)
          val curConfl : int ref = ref conflictCid
          val trailIdx : int ref = ref (!trailLen - 1)

          fun processClause (cid : int, skipLit : int) : unit =
            let
              val arr = Array.sub (cls, cid)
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
                        if not (Array.sub (seen, v)) andalso lv > 0 then
                          (bumpVar v;
                           Array.update (seen, v, true);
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
                  if Array.sub (seen, codeVar tLit) then tLit
                  else (trailIdx := !trailIdx - 1; findNextSeen ())
                end
              val p = findNextSeen ()
              val v = codeVar p
            in
              curP := p;
              curConfl := Array.sub (reason, v);
              Array.update (seen, v, false);
              pathC := !pathC - 1;
              trailIdx := !trailIdx - 1;
              if !pathC > 0 then uipLoop () else ()
            end

          val () = uipLoop ()
          val uipLit = negCode (!curP)

          (* Recursive clause minimization preserving RUP. *)
          val extraSeen : int list ref = ref ([] : int list)

          fun litRedundant (q : int) : bool =
            let
              val v0 = codeVar q
              val r0 = Array.sub (reason, v0)
            in
              if r0 = ~1 then false
              else
                let
                  val localMarked : int list ref = ref ([] : int list)
                  fun clearLocal [] = ()
                    | clearLocal (v :: vs) =
                        (Array.update (seen, v, false); clearLocal vs)
                  fun dfs [] = true
                    | dfs (v :: stack) =
                        let
                          val r = Array.sub (reason, v)
                          val arr = Array.sub (cls, r)
                          val m = Array.length arr
                          fun scan (j : int, st : int list) : (bool * int list) =
                            if j >= m then (true, st)
                            else
                              let
                                val l = Array.sub (arr, j)
                                val lv = codeVar l
                              in
                                if lv = v orelse Array.sub (level, lv) = 0 orelse Array.sub (seen, lv) then
                                  scan (j + 1, st)
                                else if Array.sub (reason, lv) = ~1 then
                                  (false, st)
                                else
                                  (Array.update (seen, lv, true);
                                   localMarked := lv :: !localMarked;
                                   scan (j + 1, lv :: st))
                              end
                          val (ok, st') = scan (0, stack)
                        in
                          if ok then dfs st' else false
                        end
                in
                  if dfs [v0] then
                    (extraSeen := (!localMarked) @ !extraSeen; true)
                  else
                    (clearLocal (!localMarked); false)
                end
            end

          fun minimize ([], acc) = acc
            | minimize (q :: qs, acc) =
                if litRedundant q then minimize (qs, acc)
                else minimize (qs, q :: acc)

          val keptTail = minimize (!learntRev, [])

          fun clearList [] = ()
            | clearList (v :: vs) = (Array.update (seen, v, false); clearList vs)
          val () = clearList (!seenVars)
          val () = clearList (!extraSeen)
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

  (* ---- Canonical Hash-Consed ROBDDs ---- *)

  type bdd_mgr = {
    maxNodes : int,
    count : int ref,
    nodeVar : int array ref,
    nodeLo : int array ref,
    nodeHi : int array ref,
    uniqBuckets : (int * int * int * int) list array ref,
    notCacheKey : int array,
    notCacheVal : int array,
    applyCacheK1 : int array,
    applyCacheK2 : int array,
    applyCacheK3 : int array,
    applyCacheVal : int array,
    restCacheK1 : int array,
    restCacheK2 : int array,
    restCacheK3 : int array,
    restCacheVal : int array
  }

  fun nextPow2 (n : int, cap : int) : int =
    let
      fun loop p =
        if p >= n orelse p >= cap then p
        else loop (p * 2)
    in
      loop 64
    end

  fun newBddMgr ({maxNodes} : {maxNodes : int}) : bdd_mgr =
    if maxNodes < 2 then
      raise Signature.LogicError "Sat.newBddMgr: maxNodes must be at least 2"
    else
      let
        val initCap = if maxNodes < 64 then maxNodes else 64
        val varArr = Array.array (initCap, 0)
        val loArr = Array.array (initCap, 0)
        val hiArr = Array.array (initCap, 0)
        val () = Array.update (loArr, 1, 1)
        val () = Array.update (hiArr, 1, 1)
        val cacheCap = nextPow2 (if maxNodes > 4096 then 16384 else maxNodes * 4, 16384)
        val uniqInit = nextPow2 (if maxNodes < 128 then maxNodes * 2 else 256, 256)
      in
        {
          maxNodes = maxNodes,
          count = ref 2,
          nodeVar = ref varArr,
          nodeLo = ref loArr,
          nodeHi = ref hiArr,
          uniqBuckets = ref (Array.array (uniqInit, ([] : (int * int * int * int) list))),
          notCacheKey = Array.array (cacheCap, ~1),
          notCacheVal = Array.array (cacheCap, 0),
          applyCacheK1 = Array.array (cacheCap, ~1),
          applyCacheK2 = Array.array (cacheCap, 0),
          applyCacheK3 = Array.array (cacheCap, 0),
          applyCacheVal = Array.array (cacheCap, 0),
          restCacheK1 = Array.array (cacheCap, ~1),
          restCacheK2 = Array.array (cacheCap, 0),
          restCacheK3 = Array.array (cacheCap, 0),
          restCacheVal = Array.array (cacheCap, 0)
        }
      end

  fun bddFalse (_ : bdd_mgr) : bdd_node = 0
  fun bddTrue (_ : bdd_mgr) : bdd_node = 1

  fun bddNodeCount (mgr : bdd_mgr) : int = !(#count mgr)

  fun bddCheckNode (mgr : bdd_mgr, n : bdd_node) : unit =
    if n < 0 orelse n >= !(#count mgr) then
      raise Signature.LogicError "Sat.bdd: invalid node handle"
    else
      ()

  fun bddHash3 (a : int, b : int, c : int, mask : int) : int =
    let
      val wa = Word.fromInt a
      val wb = Word.fromInt b
      val wc = Word.fromInt c
      val h1 = Word.* (wa, 0w2654435761)
      val h2 = Word.xorb (h1, Word.* (wb, 0w2246822519))
      val h3 = Word.xorb (h2, Word.* (wc, 0w3266489917))
      val mixed = Word.xorb (h3, Word.>> (h3, 0w16))
    in
      Word.toInt (Word.andb (mixed, Word.fromInt mask))
    end

  fun bddGrowNodes (mgr : bdd_mgr) : unit =
    let
      val curVar = !(#nodeVar mgr)
      val curLo = !(#nodeLo mgr)
      val curHi = !(#nodeHi mgr)
      val cap = Array.length curVar
      val maxN = #maxNodes mgr
      val target =
        let
          val doubled = if cap > maxN div 2 then maxN else cap * 2
        in
          if doubled > maxN then maxN else doubled
        end
      val nextVar = Array.array (target, 0)
      val nextLo = Array.array (target, 0)
      val nextHi = Array.array (target, 0)
      fun cp i =
        if i >= cap then ()
        else
          (Array.update (nextVar, i, Array.sub (curVar, i));
           Array.update (nextLo, i, Array.sub (curLo, i));
           Array.update (nextHi, i, Array.sub (curHi, i));
           cp (i + 1))
    in
      cp 0;
      #nodeVar mgr := nextVar;
      #nodeLo mgr := nextLo;
      #nodeHi mgr := nextHi
    end

  fun bddRehashUnique (mgr : bdd_mgr) : unit =
    let
      val oldB = !(#uniqBuckets mgr)
      val oldLen = Array.length oldB
      val newLen = oldLen * 2
      val mask = newLen - 1
      val newB : (int * int * int * int) list array =
        Array.array (newLen, ([] : (int * int * int * int) list))
      fun reinsertBucket [] = ()
        | reinsertBucket ((entry as (v, lo, hi, _)) :: rest) =
            let
              val idx = bddHash3 (v, lo, hi, mask)
            in
              Array.update (newB, idx, entry :: Array.sub (newB, idx));
              reinsertBucket rest
            end
      fun loop i =
        if i >= oldLen then ()
        else (reinsertBucket (Array.sub (oldB, i)); loop (i + 1))
    in
      loop 0;
      #uniqBuckets mgr := newB
    end

  fun bddMk (mgr : bdd_mgr, v : int, lo : bdd_node, hi : bdd_node) : bdd_node =
    if lo = hi then
      lo
    else
      let
        val buckets = !(#uniqBuckets mgr)
        val bLen = Array.length buckets
        val idx = bddHash3 (v, lo, hi, bLen - 1)
        fun find [] = ~1
          | find ((ev, elo, ehi, eid) :: rest) =
              if ev = v andalso elo = lo andalso ehi = hi then eid
              else find rest
        val existing = find (Array.sub (buckets, idx))
      in
        if existing <> ~1 then
          existing
        else
          let
            val id = !(#count mgr)
          in
            if id >= #maxNodes mgr then
              raise Signature.LogicError "Sat.bdd: maxNodes limit exceeded"
            else
              let
                val () =
                  if id >= Array.length (!(#nodeVar mgr)) then bddGrowNodes mgr else ()
                val () = Array.update (!(#nodeVar mgr), id, v)
                val () = Array.update (!(#nodeLo mgr), id, lo)
                val () = Array.update (!(#nodeHi mgr), id, hi)
                val () = #count mgr := id + 1
                val () =
                  Array.update (buckets, idx, (v, lo, hi, id) :: Array.sub (buckets, idx))
                val () =
                  if (id + 1) * 4 > bLen * 3 then bddRehashUnique mgr else ()
              in
                id
              end
          end
      end

  fun bddVar (mgr : bdd_mgr, varIdx : int) : bdd_node =
    if varIdx < 1 then
      raise Signature.LogicError "Sat.bddVar: variable index must be >= 1"
    else
      bddMk (mgr, varIdx, 0, 1)

  fun bddNot (mgr : bdd_mgr, n : bdd_node) : bdd_node =
    let
      val () = bddCheckNode (mgr, n)
      val ck = #notCacheKey mgr
      val cv = #notCacheVal mgr
      val mask = Array.length ck - 1
      fun go u =
        if u = 0 then 1
        else if u = 1 then 0
        else
          let
            val h = Word.toInt (Word.andb (Word.* (Word.fromInt u, 0w2654435761), Word.fromInt mask))
          in
            if Array.sub (ck, h) = u then
              Array.sub (cv, h)
            else
              let
                val v = Array.sub (!(#nodeVar mgr), u)
                val lo = go (Array.sub (!(#nodeLo mgr), u))
                val hi = go (Array.sub (!(#nodeHi mgr), u))
                val res = bddMk (mgr, v, lo, hi)
              in
                Array.update (ck, h, u);
                Array.update (cv, h, res);
                res
              end
          end
    in
      go n
    end

  fun opCode (oper : bdd_op) : int =
    case oper of
      BddAnd => 0
    | BddOr => 1
    | BddXor => 2
    | BddImpl => 3
    | BddIff => 4

  fun isCommutativeOp (oper : bdd_op) : bool =
    case oper of
      BddImpl => false
    | _ => true

  fun bddApply (mgr : bdd_mgr, oper : bdd_op, a0 : bdd_node, b0 : bdd_node) : bdd_node =
    let
      val () = bddCheckNode (mgr, a0)
      val () = bddCheckNode (mgr, b0)
      val oc = opCode oper
      val comm = isCommutativeOp oper
      val k1 = #applyCacheK1 mgr
      val k2 = #applyCacheK2 mgr
      val k3 = #applyCacheK3 mgr
      val kv = #applyCacheVal mgr
      val mask = Array.length k1 - 1

      fun go (a : bdd_node, b : bdd_node) : bdd_node =
        case oper of
          BddAnd =>
            if a = 0 orelse b = 0 then 0
            else if a = 1 then b
            else if b = 1 then a
            else if a = b then a
            else step (a, b)
        | BddOr =>
            if a = 1 orelse b = 1 then 1
            else if a = 0 then b
            else if b = 0 then a
            else if a = b then a
            else step (a, b)
        | BddXor =>
            if a = 0 then b
            else if b = 0 then a
            else if a = 1 then bddNot (mgr, b)
            else if b = 1 then bddNot (mgr, a)
            else if a = b then 0
            else step (a, b)
        | BddImpl =>
            if a = 0 orelse b = 1 then 1
            else if a = 1 then b
            else if b = 0 then bddNot (mgr, a)
            else if a = b then 1
            else step (a, b)
        | BddIff =>
            if a = 1 then b
            else if b = 1 then a
            else if a = 0 then bddNot (mgr, b)
            else if b = 0 then bddNot (mgr, a)
            else if a = b then 1
            else step (a, b)

      and step (a : bdd_node, b : bdd_node) : bdd_node =
        let
          val (na, nb) = if comm andalso a > b then (b, a) else (a, b)
          val h = bddHash3 (oc, na, nb, mask)
        in
          if Array.sub (k1, h) = oc andalso
             Array.sub (k2, h) = na andalso
             Array.sub (k3, h) = nb then
            Array.sub (kv, h)
          else
            let
              val va = Array.sub (!(#nodeVar mgr), na)
              val vb = Array.sub (!(#nodeVar mgr), nb)
              val v = if va <= vb then va else vb
              val (aLo, aHi) =
                if va = v then
                  (Array.sub (!(#nodeLo mgr), na), Array.sub (!(#nodeHi mgr), na))
                else
                  (na, na)
              val (bLo, bHi) =
                if vb = v then
                  (Array.sub (!(#nodeLo mgr), nb), Array.sub (!(#nodeHi mgr), nb))
                else
                  (nb, nb)
              val lo = go (aLo, bLo)
              val hi = go (aHi, bHi)
              val res = bddMk (mgr, v, lo, hi)
            in
              Array.update (k1, h, oc);
              Array.update (k2, h, na);
              Array.update (k3, h, nb);
              Array.update (kv, h, res);
              res
            end
        end
    in
      go (a0, b0)
    end

  fun bddRestrict (mgr : bdd_mgr, n : bdd_node, varIdx : int, value : bool) : bdd_node =
    let
      val () = bddCheckNode (mgr, n)
      val () =
        if varIdx < 1 then
          raise Signature.LogicError "Sat.bddRestrict: variable index must be >= 1"
        else ()
      val vCode = if value then 1 else 0
      val k1 = #restCacheK1 mgr
      val k2 = #restCacheK2 mgr
      val k3 = #restCacheK3 mgr
      val kv = #restCacheVal mgr
      val mask = Array.length k1 - 1

      fun go u =
        if u <= 1 then u
        else
          let
            val v = Array.sub (!(#nodeVar mgr), u)
          in
            if v > varIdx then u
            else if v = varIdx then
              if value then Array.sub (!(#nodeHi mgr), u)
              else Array.sub (!(#nodeLo mgr), u)
            else
              let
                val h = bddHash3 (u, varIdx, vCode, mask)
              in
                if Array.sub (k1, h) = u andalso
                   Array.sub (k2, h) = varIdx andalso
                   Array.sub (k3, h) = vCode then
                  Array.sub (kv, h)
                else
                  let
                    val lo = go (Array.sub (!(#nodeLo mgr), u))
                    val hi = go (Array.sub (!(#nodeHi mgr), u))
                    val res = bddMk (mgr, v, lo, hi)
                  in
                    Array.update (k1, h, u);
                    Array.update (k2, h, varIdx);
                    Array.update (k3, h, vCode);
                    Array.update (kv, h, res);
                    res
                  end
              end
          end
    in
      go n
    end

  fun bddExists (mgr : bdd_mgr, n : bdd_node, varIdx : int) : bdd_node =
    let
      val lo = bddRestrict (mgr, n, varIdx, false)
      val hi = bddRestrict (mgr, n, varIdx, true)
    in
      bddApply (mgr, BddOr, lo, hi)
    end

  fun bddForall (mgr : bdd_mgr, n : bdd_node, varIdx : int) : bdd_node =
    let
      val lo = bddRestrict (mgr, n, varIdx, false)
      val hi = bddRestrict (mgr, n, varIdx, true)
    in
      bddApply (mgr, BddAnd, lo, hi)
    end

  fun bddEquiv (a : bdd_node, b : bdd_node) : bool = (a = b)

  fun pow2Inf (e : int) : IntInf.int =
    let
      fun loop (k : int, base : IntInf.int, acc : IntInf.int) : IntInf.int =
        if k <= 0 then acc
        else if (k mod 2) = 1 then
          loop (k div 2, IntInf.* (base, base), IntInf.* (acc, base))
        else
          loop (k div 2, IntInf.* (base, base), acc)
    in
      loop (e, IntInf.fromInt 2, IntInf.fromInt 1)
    end

  fun bddSatCount (mgr : bdd_mgr, n : bdd_node, numVars : int) : IntInf.int =
    let
      val () = bddCheckNode (mgr, n)
      val () =
        if numVars < 0 then
          raise Signature.LogicError "Sat.bddSatCount: numVars must be non-negative"
        else if numVars > maxSatCountVars then
          raise Signature.LogicError "Sat.bddSatCount: numVars exceeds limit"
        else ()
    in
      if n = 0 then
        IntInf.fromInt 0
      else if n = 1 then
        pow2Inf numVars
      else
        let
          val nVar = !(#nodeVar mgr)
          val nLo = !(#nodeLo mgr)
          val nHi = !(#nodeHi mgr)
          val memo : (int, IntInf.int) avl ref = ref (AvlEmpty : (int, IntInf.int) avl)

          fun countNode (u : bdd_node) : IntInf.int =
            if u = 0 then IntInf.fromInt 0
            else if u = 1 then IntInf.fromInt 1
            else
              (case avlLookup Int.compare (!memo, u) of
                 SOME ans => ans
               | NONE =>
                   let
                     val v = Array.sub (nVar, u)
                     val () =
                       if v > numVars then
                         raise Signature.LogicError "Sat.bddSatCount: node contains variable > numVars"
                       else ()
                     val lo = Array.sub (nLo, u)
                     val hi = Array.sub (nHi, u)
                     fun childContrib (ch : bdd_node) : IntInf.int =
                       if ch = 0 then IntInf.fromInt 0
                       else if ch = 1 then pow2Inf (numVars - v)
                       else
                         let
                           val vc = Array.sub (nVar, ch)
                           val () =
                             if vc > numVars then
                               raise Signature.LogicError "Sat.bddSatCount: node contains variable > numVars"
                             else ()
                         in
                           IntInf.* (pow2Inf (vc - v - 1), countNode ch)
                         end
                     val total = IntInf.+ (childContrib lo, childContrib hi)
                   in
                     memo := avlInsert Int.compare (!memo, u, total);
                     total
                   end)

          val rootVar = Array.sub (nVar, n)
          val () =
            if rootVar > numVars then
              raise Signature.LogicError "Sat.bddSatCount: root variable > numVars"
            else ()
        in
          IntInf.* (pow2Inf (rootVar - 1), countNode n)
        end
    end

  fun bddAnySat (mgr : bdd_mgr, n : bdd_node) : model option =
    let
      val () = bddCheckNode (mgr, n)
    in
      if n = 0 then NONE
      else
        let
          val nVar = !(#nodeVar mgr)
          val nLo = !(#nodeLo mgr)
          val nHi = !(#nodeHi mgr)
          fun walk (u : bdd_node, acc : model) : model =
            if u = 1 then List.rev acc
            else
              let
                val v = Array.sub (nVar, u)
                val lo = Array.sub (nLo, u)
                val hi = Array.sub (nHi, u)
              in
                if lo <> 0 then walk (lo, (v, false) :: acc)
                else walk (hi, (v, true) :: acc)
              end
        in
          SOME (walk (n, []))
        end
    end

  fun bddFromTerm (mgr : bdd_mgr, enc : prop_encoding, tm : Term.t) : bdd_node * (Term.var * int) list =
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
                        avlInsert Term.compareVar (tbl, v, idx))
      val (varMap, varTbl) =
        buildMap (vs, 1, ([] : (Term.var * int) list), (AvlEmpty : (Term.var, int) avl))

      fun compile (t : Term.t) : bdd_node =
        case t of
          Term.Var v =>
            (case avlLookup Term.compareVar (varTbl, v) of
               SOME idx => bddVar (mgr, idx)
             | NONE => raise Signature.LogicError "Sat.bddFromTerm: missing variable mapping")
        | Term.App (sym, args) =>
            if symMatchesOpt (sym, #topSym enc) then
              (case args of
                 [] => bddTrue mgr
               | _ => raise Signature.LogicError "Sat.bddFromTerm: invalid arity for topSym")
            else if symMatchesOpt (sym, #botSym enc) then
              (case args of
                 [] => bddFalse mgr
               | _ => raise Signature.LogicError "Sat.bddFromTerm: invalid arity for botSym")
            else if sym = #notSym enc then
              (case args of
                 [a] => bddNot (mgr, compile a)
               | _ => raise Signature.LogicError "Sat.bddFromTerm: invalid arity for notSym")
            else if sym = #andSym enc then
              (case args of
                 [a, b] => bddApply (mgr, BddAnd, compile a, compile b)
               | _ => raise Signature.LogicError "Sat.bddFromTerm: invalid arity for andSym")
            else if sym = #orSym enc then
              (case args of
                 [a, b] => bddApply (mgr, BddOr, compile a, compile b)
               | _ => raise Signature.LogicError "Sat.bddFromTerm: invalid arity for orSym")
            else if symMatchesOpt (sym, #xorSym enc) then
              (case args of
                 [a, b] => bddApply (mgr, BddXor, compile a, compile b)
               | _ => raise Signature.LogicError "Sat.bddFromTerm: invalid arity for xorSym")
            else if symMatchesOpt (sym, #implSym enc) then
              (case args of
                 [a, b] => bddApply (mgr, BddImpl, compile a, compile b)
               | _ => raise Signature.LogicError "Sat.bddFromTerm: invalid arity for implSym")
            else if symMatchesOpt (sym, #iffSym enc) then
              (case args of
                 [a, b] => bddApply (mgr, BddIff, compile a, compile b)
               | _ => raise Signature.LogicError "Sat.bddFromTerm: invalid arity for iffSym")
            else
              raise Signature.LogicError "Sat.bddFromTerm: unsupported symbol in propositional term"
    in
      (compile tm, varMap)
    end

  fun bddToTerm (mgr : bdd_mgr, enc : prop_encoding, varMap : (int * Term.var) list, n : bdd_node) : Term.t =
    let
      val () = validatePropEncoding enc
      val () = bddCheckNode (mgr, n)
      val ps = #propSort enc
      val varTbl = buildReverseVarTable (enc, varMap)
      val fallbackVar =
        case varMap of
          (_, v) :: _ => v
        | [] => Term.mkVar ("_bdd", ps)

      val nVar = !(#nodeVar mgr)
      val nLo = !(#nodeLo mgr)
      val nHi = !(#nodeHi mgr)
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
        case avlLookup Int.compare (varTbl, idx) of
          SOME v => v
        | NONE => Term.mkVar ("_b" ^ Int.toString idx, ps)

      fun expand (u : bdd_node, depth : int) : Term.t =
        if depth > Term.maxTermDepth - 4 then
          raise Signature.LogicError "Sat.bddToTerm: expanded term exceeds Term.maxTermDepth"
        else if u = 0 then
          (charge 4; mkBotTerm (enc, fallbackVar))
        else if u = 1 then
          (charge 4; mkTopTerm (enc, fallbackVar))
        else
          let
            val v = Array.sub (nVar, u)
            val lo = Array.sub (nLo, u)
            val hi = Array.sub (nHi, u)
            val xv = Term.Var (varOf v)
          in
            if lo = 0 andalso hi = 1 then
              (charge 1; xv)
            else if lo = 1 andalso hi = 0 then
              (charge 2; Term.App (#notSym enc, [xv]))
            else if lo = 0 then
              let
                val tHi = expand (hi, depth + 1)
              in
                charge 2;
                Term.App (#andSym enc, [xv, tHi])
              end
            else if hi = 0 then
              let
                val tLo = expand (lo, depth + 1)
              in
                charge 3;
                Term.App (#andSym enc, [Term.App (#notSym enc, [xv]), tLo])
              end
            else if lo = 1 then
              let
                val tHi = expand (hi, depth + 1)
              in
                charge 3;
                Term.App (#orSym enc, [Term.App (#notSym enc, [xv]), tHi])
              end
            else if hi = 1 then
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
