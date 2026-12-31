(* Independent propositional refutation proof checkers and codecs.

   Verifies RUP, DRAT (Deletion Resolution Asymmetric Tautology), and linear-time
   LRAT refutation proofs emitted by `SatCore` and CP-SAT, plus bounded ASCII
   DRAT and LRAT parsers and formatters.

   Implements: SAT_PROOF *)
structure SatProof :> SAT_PROOF =
struct
  type lit = SatCore.lit
  type clause = SatCore.clause
  type cnf = SatCore.cnf

  datatype check_result =
      Valid of {stepsChecked : int}
    | Invalid of {stepIndex : int, reason : string}

  val maxProofVars : int = 2000000
  val maxProofSteps : int = 2000000

  (* ---- Literal Coding & Helpers ---- *)

  fun litToCode (l : lit) : int =
    if l > 0 then 2 * (l - 1) else 2 * (~l - 1) + 1

  fun codeVar (c : int) : int = c div 2

  fun codeIsPos (c : int) : bool = (c mod 2) = 0

  fun negCode (c : int) : int =
    if (c mod 2) = 0 then c + 1 else c - 1

  fun isValidLit (numVars : int, l : lit) : bool =
    l <> 0 andalso l >= ~numVars andalso l <= numVars

  fun isValidCnf ({numVars, clauses} : cnf) : bool =
    if numVars < 0 orelse numVars > maxProofVars then
      false
    else
      let
        val nCl = Vector.length clauses
        fun checkCl (cl : clause, j : int, m : int) : bool =
          if j >= m then true
          else isValidLit (numVars, Vector.sub (cl, j)) andalso checkCl (cl, j + 1, m)
        fun checkAll i =
          if i >= nCl then true
          else
            let
              val cl = Vector.sub (clauses, i)
            in
              checkCl (cl, 0, Vector.length cl) andalso checkAll (i + 1)
            end
      in
        checkAll 0
      end

  fun dedupClauseCodes (cl : clause) : int list option =
    let
      val len = Vector.length cl
    in
      if len = 0 then
        SOME []
      else if len = 1 then
        SOME [litToCode (Vector.sub (cl, 0))]
      else if len = 2 then
        let
          val c0 = litToCode (Vector.sub (cl, 0))
          val c1 = litToCode (Vector.sub (cl, 1))
        in
          if c0 = c1 then SOME [c0]
          else if c0 = negCode c1 then NONE
          else if c0 < c1 then SOME [c0, c1]
          else SOME [c1, c0]
        end
      else
        let
          val sorted =
            ListSort.sort Int.compare
              (Vector.foldr (fn (l, acc) => litToCode l :: acc) [] cl)
          fun scan ([], revAcc) = SOME (List.rev revAcc)
            | scan (c :: rest, []) = scan (rest, [c])
            | scan (c :: rest, prev :: prevRest) =
                if c = prev then scan (rest, prev :: prevRest)
                else if c = negCode prev then NONE
                else scan (rest, c :: prev :: prevRest)
        in
          scan (sorted, [])
        end
    end

  fun clauseKey (codes : int list) : string =
    String.concatWith "," (List.map Int.toString codes)

  fun fmtSignedInt (x : int) : string =
    let
      val xi = IntInf.fromInt x
    in
      if IntInf.< (xi, IntInf.fromInt 0) then
        "-" ^ IntInf.toString (IntInf.~ xi)
      else
        IntInf.toString xi
    end

  (* ---- Independent RUP Verifier ---- *)

  fun checkRup (cnf0 as {numVars, clauses} : cnf, {lemmas} : SatCore.rup_proof) : check_result =
    if not (isValidCnf cnf0) then
      Invalid {stepIndex = 0, reason = "invalid input CNF"}
    else if List.null lemmas then
      Invalid {stepIndex = 0, reason = "RUP proof contains no lemmas"}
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

        fun loadInput i =
          if i >= nCl then ()
          else
            (case dedupClauseCodes (Vector.sub (clauses, i)) of
               NONE => loadInput (i + 1)
             | SOME codes => (pushDbClause codes; loadInput (i + 1)))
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
              else isValidLit (numVars, Vector.sub (cl, i)) andalso loop (i + 1)
          in
            loop 0
          end

        fun isRup (codesOpt : int list option) : bool =
          if !dbEmpty then true
          else
            (case codesOpt of
               NONE => true
             | SOME codes =>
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

        fun verifyAll (ls : clause list, stepIdx : int, derivedEmpty : bool) : check_result =
          case ls of
            [] =>
              if derivedEmpty then Valid {stepsChecked = stepIdx}
              else Invalid {stepIndex = stepIdx, reason = "RUP proof did not derive the empty clause"}
          | cl :: rest =>
              if stepIdx >= maxProofSteps then
                Invalid {stepIndex = stepIdx, reason = "RUP proof exceeds maximum step limit"}
              else if not (checkLemmaValid cl) then
                Invalid {stepIndex = stepIdx, reason = "RUP lemma contains invalid literal"}
              else
                let
                  val codesOpt = dedupClauseCodes cl
                in
                  if not (isRup codesOpt) then
                    Invalid {stepIndex = stepIdx, reason = "lemma fails RUP unit propagation check"}
                  else
                    let
                      val () =
                        case codesOpt of
                          NONE => ()
                        | SOME codes => pushDbClause codes
                      val nextEmpty = derivedEmpty orelse (Vector.length cl = 0)
                    in
                      verifyAll (rest, stepIdx + 1, nextEmpty)
                    end
                end
      in
        verifyAll (lemmas, 0, false)
      end

  (* ---- Independent DRAT (RUP + RAT + Deletion) Verifier ---- *)

  type drat_rec = {
    lits : int array,
    deleted : bool ref
  }

  fun checkDrat (cnf0 as {numVars, clauses} : cnf, steps : SatCore.drat_step list) : check_result =
    if not (isValidCnf cnf0) then
      Invalid {stepIndex = 0, reason = "invalid input CNF"}
    else if List.null steps then
      Invalid {stepIndex = 0, reason = "DRAT proof contains no steps"}
    else
      let
        (* Pre-scan steps to validate non-zero literals and allow fresh RAT variables. *)
        fun scanSteps ([], maxV, idx) = SOME (maxV, idx)
          | scanSteps (st :: rest, maxV, idx) =
              if idx >= maxProofSteps then NONE
              else
                let
                  val cl =
                    case st of
                      SatCore.DratAdd c => c
                    | SatCore.DratDelete c => c
                  val m = Vector.length cl
                  fun scanCl (j, mv) =
                    if j >= m then SOME mv
                    else
                      let
                        val l = Vector.sub (cl, j)
                      in
                        if l = 0 orelse l < ~maxProofVars orelse l > maxProofVars then
                          NONE
                        else
                          let
                            val v = if l < 0 then ~l else l
                          in
                            scanCl (j + 1, if v > mv then v else mv)
                          end
                      end
                in
                  case scanCl (0, maxV) of
                    NONE => NONE
                  | SOME mv' => scanSteps (rest, mv', idx + 1)
                end
      in
        case scanSteps (steps, numVars, 0) of
          NONE => Invalid {stepIndex = 0, reason = "DRAT proof contains invalid literal or exceeds limits"}
        | SOME (totalVars, _) =>
            let
              val nCl = Vector.length clauses
              val initCap = if nCl < 64 then 64 else nCl * 2
              val dummyRec : drat_rec = {lits = Array.fromList ([] : int list), deleted = ref true}
              val dbClauses : drat_rec DynArray.t = DynArray.new (initCap, dummyRec)
              val watches : int list array = Array.array (2 * totalVars, ([] : int list))
              val occ : int list array = Array.array (2 * totalVars, ([] : int list))
              val keyTbl : int list StringTable.table = StringTable.new initCap
              val unitCount : int array = Array.array (2 * totalVars, 0)
              val activeUnits : int list ref = ref ([] : int list)
              val emptyCount : int ref = ref 0

              val assign : int array = Array.array (totalVars, 0)
              val trail : int array = Array.array (totalVars + 1, 0)
              val trailLen : int ref = ref 0

              fun litVal (c : int) : int =
                let
                  val a = Array.sub (assign, codeVar c)
                in
                  if codeIsPos c then a else ~a
                end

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

              fun undoTo (target : int) : unit =
                let
                  fun loop i =
                    if i < target then trailLen := target
                    else
                      (Array.update (assign, codeVar (Array.sub (trail, i)), 0);
                       loop (i - 1))
                in
                  loop (!trailLen - 1)
                end

              fun addActiveClause (codes : int list) : unit =
                case codes of
                  [] => emptyCount := !emptyCount + 1
                | [u] =>
                    let
                      val prev = Array.sub (unitCount, u)
                    in
                      Array.update (unitCount, u, prev + 1);
                      if prev = 0 then activeUnits := u :: !activeUnits else ()
                    end
                | _ =>
                    let
                      val arr = Array.fromList codes
                      val cid = DynArray.length dbClauses
                      val c0 = Array.sub (arr, 0)
                      val c1 = Array.sub (arr, 1)
                      val k = clauseKey codes
                      val prevCids =
                        case StringTable.find (keyTbl, k) of
                          SOME cs => cs
                        | NONE => []
                    in
                      DynArray.push (dbClauses, {lits = arr, deleted = ref false});
                      Array.update (watches, c0, cid :: Array.sub (watches, c0));
                      Array.update (watches, c1, cid :: Array.sub (watches, c1));
                      List.app (fn c => Array.update (occ, c, cid :: Array.sub (occ, c))) codes;
                      StringTable.insert (keyTbl, k, cid :: prevCids)
                    end

              fun deleteActiveClause (codes : int list) : unit =
                case codes of
                  [] =>
                    if !emptyCount > 0 then emptyCount := !emptyCount - 1 else ()
                | [u] =>
                    let
                      val prev = Array.sub (unitCount, u)
                    in
                      if prev > 0 then Array.update (unitCount, u, prev - 1) else ()
                    end
                | _ =>
                    let
                      val k = clauseKey codes
                    in
                      case StringTable.find (keyTbl, k) of
                        NONE => ()
                      | SOME cids =>
                          let
                            fun dropOne [] = []
                              | dropOne (cid :: rest) =
                                  let
                                    val dr = DynArray.sub (dbClauses, cid)
                                  in
                                    if !(#deleted dr) then dropOne rest
                                    else (#deleted dr := true; rest)
                                  end
                            val rem = dropOne cids
                          in
                            if List.null rem then ignore (StringTable.remove (keyTbl, k))
                            else StringTable.insert (keyTbl, k, rem)
                          end
                    end

              fun loadInput i =
                if i >= nCl then ()
                else
                  (case dedupClauseCodes (Vector.sub (clauses, i)) of
                     NONE => loadInput (i + 1)
                   | SOME codes => (addActiveClause codes; loadInput (i + 1)))
              val () = loadInput 0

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
                            val dr = DynArray.sub (dbClauses, cid)
                          in
                            if !(#deleted dr) then
                              scan (rest, kept)
                            else
                              let
                                val arr = #lits dr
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
                          end
                  in
                    scan (ws, [])
                  end

              fun assumeUnits () : bool =
                let
                  fun go ([], kept) = (activeUnits := kept; true)
                    | go (u :: us, kept) =
                        if Array.sub (unitCount, u) <= 0 then
                          go (us, kept)
                        else if assignLit u then
                          go (us, u :: kept)
                        else
                          (activeUnits := List.revAppend (kept, u :: us);
                           false)
                in
                  go (!activeUnits, [])
                end

              fun checkRupOrRat (cl : clause, codesOpt : int list option) : bool =
                if !emptyCount > 0 then true
                else
                  case codesOpt of
                    NONE => true
                  | SOME codes =>
                      let
                        fun assumeNeg [] = true
                          | assumeNeg (c :: cs) = assignLit (negCode c) andalso assumeNeg cs
                        val rupConfl =
                          if not (assumeNeg codes) then true
                          else if not (assumeUnits ()) then true
                          else propagateConflict 0
                      in
                        if rupConfl then
                          (undoTo 0; true)
                        else if Vector.length cl = 0 then
                          (undoTo 0; false)
                        else
                          (* RAT check on pivot = first literal of cl! *)
                          let
                            val pivot = litToCode (Vector.sub (cl, 0))
                            val negPiv = negCode pivot
                            val baseTrail = !trailLen
                          in
                            if Array.sub (unitCount, negPiv) > 0 then
                              (* Resolvent with active unit [~pivot] is C \ {pivot}, which cannot conflict. *)
                              (undoTo 0; false)
                            else
                              let
                                val cands = Array.sub (occ, negPiv)
                                fun checkAll ([], kept) =
                                      (Array.update (occ, negPiv, kept);
                                       undoTo 0;
                                       true)
                                  | checkAll (cid :: rest, kept) =
                                      let
                                        val dr = DynArray.sub (dbClauses, cid)
                                      in
                                        if !(#deleted dr) then
                                          checkAll (rest, kept)
                                        else
                                          let
                                            val arr = #lits dr
                                            val m = Array.length arr
                                            fun assumeD j =
                                              if j >= m then true
                                              else
                                                let
                                                  val d = Array.sub (arr, j)
                                                in
                                                  if d = negPiv then assumeD (j + 1)
                                                  else assignLit (negCode d) andalso assumeD (j + 1)
                                                end
                                            val resConfl =
                                              if not (assumeD 0) then true
                                              else propagateConflict baseTrail
                                            val () = undoTo baseTrail
                                          in
                                            if resConfl then checkAll (rest, cid :: kept)
                                            else
                                              (Array.update (occ, negPiv, List.revAppend (kept, cid :: rest));
                                               undoTo 0;
                                               false)
                                          end
                                      end
                              in
                                checkAll (cands, [])
                              end
                          end
                      end

              fun runSteps ([], stepIdx, derivedEmpty) =
                    if derivedEmpty then Valid {stepsChecked = stepIdx}
                    else Invalid {stepIndex = stepIdx, reason = "DRAT proof did not derive the empty clause"}
                | runSteps (st :: rest, stepIdx, derivedEmpty) =
                    case st of
                      SatCore.DratDelete cl =>
                        (case dedupClauseCodes cl of
                           NONE => ()
                         | SOME codes => deleteActiveClause codes;
                         runSteps (rest, stepIdx + 1, derivedEmpty))
                    | SatCore.DratAdd cl =>
                        let
                          val codesOpt = dedupClauseCodes cl
                        in
                          if not (checkRupOrRat (cl, codesOpt)) then
                            Invalid {stepIndex = stepIdx, reason = "DRAT clause is neither RUP nor RAT"}
                          else
                            (case codesOpt of
                               NONE => ()
                             | SOME codes => addActiveClause codes;
                             runSteps (rest, stepIdx + 1, derivedEmpty orelse Vector.length cl = 0))
                        end
            in
              runSteps (steps, 0, false)
            end
      end

  (* ---- Linear-Time Indexed LRAT Verifier (RUP + RAT Hints + Deletion) ---- *)

  fun checkLrat (cnf0 as {numVars, clauses} : cnf, steps : SatCore.lrat_step list) : check_result =
    if not (isValidCnf cnf0) then
      Invalid {stepIndex = 0, reason = "invalid input CNF"}
    else if List.null steps then
      Invalid {stepIndex = 0, reason = "LRAT proof contains no steps"}
    else
      let
        fun scanSteps ([], maxV, idx) = SOME maxV
          | scanSteps (st :: rest, maxV, idx) =
              if idx >= maxProofSteps then NONE
              else
                case st of
                  SatCore.LratDelete _ => scanSteps (rest, maxV, idx + 1)
                | SatCore.LratAdd {clause, ...} =>
                    let
                      val m = Vector.length clause
                      fun scanCl (j, mv) =
                        if j >= m then SOME mv
                        else
                          let
                            val l = Vector.sub (clause, j)
                          in
                            if l = 0 orelse l < ~maxProofVars orelse l > maxProofVars then
                              NONE
                            else
                              let
                                val v = if l < 0 then ~l else l
                              in
                                scanCl (j + 1, if v > mv then v else mv)
                              end
                          end
                    in
                      case scanCl (0, maxV) of
                        NONE => NONE
                      | SOME mv' => scanSteps (rest, mv', idx + 1)
                    end
      in
        case scanSteps (steps, numVars, 0) of
          NONE => Invalid {stepIndex = 0, reason = "LRAT proof contains invalid literal or exceeds limits"}
        | SOME totalVars =>
            let
              val nCl = Vector.length clauses
              (* Map active LRAT ID -> SOME (dedup literal codes vector) or NONE (tautology). *)
              fun loadInit (i, m : int vector option IntMap.map) =
                if i >= nCl then m
                else
                  let
                    val entry = Option.map Vector.fromList (dedupClauseCodes (Vector.sub (clauses, i)))
                  in
                    loadInit (i + 1, IntMap.insert (m, i + 1, entry))
                  end
              val activeMap : int vector option IntMap.map ref =
                ref (loadInit (0, (IntMap.empty : int vector option IntMap.map)))
              val maxId : int ref = ref nCl

              val assign : int array = Array.array (totalVars, 0)
              val trail : int array = Array.array (totalVars + 1, 0)
              val trailLen : int ref = ref 0

              fun litVal (c : int) : int =
                let
                  val a = Array.sub (assign, codeVar c)
                in
                  if codeIsPos c then a else ~a
                end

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

              fun undoTo (target : int) : unit =
                let
                  fun loop i =
                    if i < target then trailLen := target
                    else
                      (Array.update (assign, codeVar (Array.sub (trail, i)), 0);
                       loop (i - 1))
                in
                  loop (!trailLen - 1)
                end

              (* Split hints into leading positive RUP hints and negative-headed RAT groups. *)
              fun splitHints (hs : int list) : (int list * (int * int list) list) option =
                let
                  fun takeRup ([], rupRev) = SOME (List.rev rupRev, [])
                    | takeRup (h :: rest, rupRev) =
                        if h = 0 then NONE
                        else if h > 0 then takeRup (rest, h :: rupRev)
                        else takeRat (~h, [], rest, List.rev rupRev, [])
                  and takeRat (rid, curRev, [], rup, groupsRev) =
                        SOME (rup, List.rev ((rid, List.rev curRev) :: groupsRev))
                    | takeRat (rid, curRev, h :: rest, rup, groupsRev) =
                        if h = 0 then NONE
                        else if h > 0 then
                          takeRat (rid, h :: curRev, rest, rup, groupsRev)
                        else
                          takeRat (~h, [], rest, rup, (rid, List.rev curRev) :: groupsRev)
                in
                  takeRup (hs, [])
                end

              (* Follow positive hint IDs in order; returns SOME true if conflict reached,
                 SOME false if all hints were valid units without conflict, NONE on error. *)
              datatype hint_outcome =
                  HintConflict
                | HintNoConflict
                | HintError of string

              fun runHintChain (hs : int list) : hint_outcome =
                let
                  fun go [] = HintNoConflict
                    | go (hid :: rest) =
                        (case IntMap.find (!activeMap, hid) of
                           NONE => HintError ("referenced LRAT hint id " ^ Int.toString hid ^ " is not active")
                         | SOME NONE => HintError ("referenced LRAT hint id " ^ Int.toString hid ^ " is tautological")
                         | SOME (SOME vec) =>
                             let
                               val m = Vector.length vec
                               fun scan (j, unassCount, unassLit) =
                                 if j >= m then (false, unassCount, unassLit)
                                 else
                                   let
                                     val c = Vector.sub (vec, j)
                                     val v = litVal c
                                   in
                                     if v = 1 then (true, unassCount, unassLit)
                                     else if v = 0 then
                                       if unassCount >= 1 then (false, unassCount + 1, unassLit)
                                       else scan (j + 1, 1, c)
                                     else
                                       scan (j + 1, unassCount, unassLit)
                                   end
                               val (isSat, unassCount, unassLit) = scan (0, 0, ~1)
                             in
                               if isSat then
                                 HintError ("LRAT hint id " ^ Int.toString hid ^ " is already satisfied")
                               else if unassCount = 0 then
                                 HintConflict
                               else if unassCount = 1 then
                                 if assignLit unassLit then go rest
                                 else HintConflict
                               else
                                 HintError ("LRAT hint id " ^ Int.toString hid ^ " is not unit")
                             end)
                in
                  go hs
                end

              fun vecContains (vec : int vector, target : int) : bool =
                let
                  val m = Vector.length vec
                  fun go j =
                    if j >= m then false
                    else if Vector.sub (vec, j) = target then true
                    else go (j + 1)
                in
                  go 0
                end

              fun verifySteps ([], stepIdx, derivedEmpty) =
                    if derivedEmpty then Valid {stepsChecked = stepIdx}
                    else Invalid {stepIndex = stepIdx, reason = "LRAT proof did not derive the empty clause"}
                | verifySteps (st :: rest, stepIdx, derivedEmpty) =
                    case st of
                      SatCore.LratDelete {id, deleteIds} =>
                        if id < 0 then
                          Invalid {stepIndex = stepIdx, reason = "LRAT deletion step has negative id"}
                        else
                          let
                            fun delAll [] = NONE
                              | delAll (did :: ds) =
                                  if did <= 0 then
                                    SOME "LRAT deletion references non-positive clause id"
                                  else
                                    (activeMap := IntMap.remove (!activeMap, did);
                                     delAll ds)
                          in
                            case delAll deleteIds of
                              SOME err => Invalid {stepIndex = stepIdx, reason = err}
                            | NONE => verifySteps (rest, stepIdx + 1, derivedEmpty)
                          end
                    | SatCore.LratAdd {id, clause, hints} =>
                        if id <= !maxId then
                          Invalid {stepIndex = stepIdx, reason = "LRAT clause id is not strictly increasing"}
                        else
                          (case splitHints hints of
                             NONE => Invalid {stepIndex = stepIdx, reason = "LRAT hints contain zero"}
                           | SOME (rupHints, ratGroups) =>
                               (case dedupClauseCodes clause of
                                  NONE =>
                                    (* Tautological clause addition is always valid. *)
                                    (activeMap := IntMap.insert (!activeMap, id, NONE);
                                     maxId := id;
                                     verifySteps (rest, stepIdx + 1, derivedEmpty))
                                | SOME codes =>
                                    let
                                      fun assumeNeg [] = true
                                        | assumeNeg (c :: cs) = assignLit (negCode c) andalso assumeNeg cs
                                      val assumedOk = assumeNeg codes
                                    in
                                      if not assumedOk then
                                        (undoTo 0;
                                         activeMap := IntMap.insert (!activeMap, id, SOME (Vector.fromList codes));
                                         maxId := id;
                                         verifySteps (rest, stepIdx + 1, derivedEmpty orelse List.null codes))
                                      else
                                        case runHintChain rupHints of
                                          HintError msg =>
                                            (undoTo 0;
                                             Invalid {stepIndex = stepIdx, reason = msg})
                                        | HintConflict =>
                                            if not (List.null ratGroups) then
                                              (undoTo 0;
                                               Invalid {stepIndex = stepIdx, reason = "unexpected RAT hints after RUP conflict"})
                                            else
                                              (undoTo 0;
                                               activeMap := IntMap.insert (!activeMap, id, SOME (Vector.fromList codes));
                                               maxId := id;
                                               verifySteps (rest, stepIdx + 1, derivedEmpty orelse List.null codes))
                                        | HintNoConflict =>
                                            if List.null ratGroups then
                                              (undoTo 0;
                                               Invalid {stepIndex = stepIdx, reason = "LRAT RUP hints did not derive conflict"})
                                            else if Vector.length clause = 0 then
                                              (undoTo 0;
                                               Invalid {stepIndex = stepIdx, reason = "empty clause cannot be justified by RAT"})
                                            else
                                              let
                                                val pivot = litToCode (Vector.sub (clause, 0))
                                                val negPiv = negCode pivot
                                                val baseTrail = !trailLen
                                                val ratMap =
                                                  List.foldl
                                                    (fn ((rid, rhs), acc) => IntMap.insert (acc, rid, rhs))
                                                    (IntMap.empty : int list IntMap.map)
                                                    ratGroups
                                                val ratErr : string option ref = ref (NONE : string option)

                                                fun checkRatClause (rid : int, clOpt : int vector option) : unit =
                                                  case (!ratErr, clOpt) of
                                                    (SOME _, _) => ()
                                                  | (NONE, NONE) => ()
                                                  | (NONE, SOME dVec) =>
                                                      if not (vecContains (dVec, negPiv)) then ()
                                                      else
                                                        (case IntMap.find (ratMap, rid) of
                                                           NONE =>
                                                             ratErr := SOME ("missing RAT hint for clause " ^ Int.toString rid)
                                                         | SOME rhints =>
                                                             let
                                                               val m = Vector.length dVec
                                                               fun assumeD j =
                                                                 if j >= m then true
                                                                 else
                                                                   let
                                                                     val d = Vector.sub (dVec, j)
                                                                   in
                                                                     if d = negPiv then assumeD (j + 1)
                                                                     else assignLit (negCode d) andalso assumeD (j + 1)
                                                                   end
                                                               val ok =
                                                                 if not (assumeD 0) then NONE
                                                                 else
                                                                   case runHintChain rhints of
                                                                     HintConflict => NONE
                                                                   | HintNoConflict =>
                                                                       SOME ("RAT hints for clause " ^ Int.toString rid ^ " did not conflict")
                                                                   | HintError msg => SOME msg
                                                               val () = undoTo baseTrail
                                                             in
                                                               case ok of
                                                                 NONE => ()
                                                               | SOME msg => ratErr := SOME msg
                                                             end)

                                                val () = IntMap.appi checkRatClause (!activeMap)
                                                val () = undoTo 0
                                              in
                                                case !ratErr of
                                                  SOME msg => Invalid {stepIndex = stepIdx, reason = msg}
                                                | NONE =>
                                                    (activeMap := IntMap.insert (!activeMap, id, SOME (Vector.fromList codes));
                                                     maxId := id;
                                                     verifySteps (rest, stepIdx + 1, derivedEmpty))
                                              end
                                    end))
            in
              verifySteps (steps, 0, false)
            end
      end

  (* ---- Bounded ASCII DRAT & LRAT Codecs ---- *)

  fun isHorizWs c = (c = #" " orelse c = #"\t" orelse c = #"\r")
  fun isWs c = (isHorizWs c orelse c = #"\n")
  fun isDigit c = (c >= #"0" andalso c <= #"9")

  fun parseSignedIntBounded (text : string, len : int, i : int, cap : int, label : string) : int * int =
    let
      val c = String.sub (text, i)
      val (neg, startIdx) =
        if c = #"-" then (true, i + 1)
        else if isDigit c then (false, i)
        else SatError.fail (SatError.CodecError, label ^ ": expected integer token")
      val () =
        if startIdx >= len orelse not (isDigit (String.sub (text, startIdx))) then
          SatError.fail (SatError.CodecError, label ^ ": expected digits in integer")
        else ()
      fun digits (k, acc) =
        if k < len andalso isDigit (String.sub (text, k)) then
          let
            val d = Char.ord (String.sub (text, k)) - Char.ord #"0"
          in
            if d > cap orelse acc > (cap - d) div 10 then
              SatError.fail (SatError.LimitExceeded, label ^ ": integer exceeds configured limit")
            else
              digits (k + 1, acc * 10 + d)
          end
        else
          (acc, k)
      val (mag, afterIdx) = digits (startIdx, 0)
    in
      if afterIdx < len andalso not (isWs (String.sub (text, afterIdx))) then
        SatError.fail (SatError.CodecError, label ^ ": malformed integer token")
      else if neg andalso mag = 0 then
        SatError.fail (SatError.CodecError, label ^ ": '-0' is not valid")
      else
        (if neg then ~mag else mag, afterIdx)
    end

  fun parseDrat (lim : SatCore.limits) (text : string) : SatCore.drat_step list =
    let
      val () = SatCore.validateLimits lim
      val len = String.size text
      val () =
        if IntInf.> (IntInf.fromInt len, #maxBytes lim) then
          SatError.fail (SatError.LimitExceeded, "SatProof.parseDrat: input exceeds maxBytes")
        else ()

      val maxSteps = #maxClauses lim
      val maxLits = #maxTotalLits lim
      val maxVars = #maxVars lim

      fun skipLine i =
        if i >= len then len
        else if String.sub (text, i) = #"\n" then i + 1
        else skipLine (i + 1)

      fun skipWs i =
        if i < len andalso isWs (String.sub (text, i)) then skipWs (i + 1)
        else i

      fun readClause (i : int, accRev : lit list, totLits : int) : clause * int * int =
        let
          val j = skipWs i
        in
          if j >= len then
            SatError.fail (SatError.CodecError, "SatProof.parseDrat: unterminated clause before EOF")
          else
            let
              val (v, nextI) = parseSignedIntBounded (text, len, j, maxVars, "SatProof.parseDrat")
            in
              if v = 0 then
                (Vector.fromList (List.rev accRev), nextI, totLits)
              else if totLits + 1 > maxLits then
                SatError.fail (SatError.LimitExceeded, "SatProof.parseDrat: total literals exceed maxTotalLits")
              else
                readClause (nextI, v :: accRev, totLits + 1)
            end
        end

      fun parseLoop (i : int, stepsRev : SatCore.drat_step list, stepCnt : int, totLits : int)
          : SatCore.drat_step list =
        let
          val j = skipWs i
        in
          if j >= len then
            List.rev stepsRev
          else
            let
              val c = String.sub (text, j)
            in
              if c = #"c" then
                parseLoop (skipLine (j + 1), stepsRev, stepCnt, totLits)
              else if stepCnt >= maxSteps then
                SatError.fail (SatError.LimitExceeded, "SatProof.parseDrat: step count exceeds maxClauses")
              else if c = #"d" andalso (j + 1 < len andalso isWs (String.sub (text, j + 1))) then
                let
                  val (cl, nextI, tot2) = readClause (j + 1, [], totLits)
                in
                  parseLoop (nextI, SatCore.DratDelete cl :: stepsRev, stepCnt + 1, tot2)
                end
              else
                let
                  val (cl, nextI, tot2) = readClause (j, [], totLits)
                in
                  parseLoop (nextI, SatCore.DratAdd cl :: stepsRev, stepCnt + 1, tot2)
                end
            end
        end
    in
      parseLoop (0, [], 0, 0)
    end

  fun formatDrat (steps : SatCore.drat_step list) : string =
    let
      val buf = CharBuf.new 128
      fun emitClause (cl : clause) : unit =
        let
          val m = Vector.length cl
          fun go j =
            if j >= m then CharBuf.pushString (buf, "0\n")
            else
              (CharBuf.pushString (buf, fmtSignedInt (Vector.sub (cl, j)));
               CharBuf.pushChar (buf, #" ");
               go (j + 1))
        in
          go 0
        end
      fun emitStep st =
        case st of
          SatCore.DratAdd cl => emitClause cl
        | SatCore.DratDelete cl =>
            (CharBuf.pushString (buf, "d ");
             emitClause cl)
      val () = List.app emitStep steps
    in
      CharBuf.toString buf
    end

  fun parseLrat (lim : SatCore.limits) (text : string) : SatCore.lrat_step list =
    let
      val () = SatCore.validateLimits lim
      val len = String.size text
      val () =
        if IntInf.> (IntInf.fromInt len, #maxBytes lim) then
          SatError.fail (SatError.LimitExceeded, "SatProof.parseLrat: input exceeds maxBytes")
        else ()

      val maxSteps = #maxClauses lim
      val maxLits = #maxTotalLits lim
      val maxVars = #maxVars lim
      val maxIdCap =
        if maxSteps > 500000000 then maxSteps
        else Int.max (maxSteps * 2, 2000000)

      fun skipLine i =
        if i >= len then len
        else if String.sub (text, i) = #"\n" then i + 1
        else skipLine (i + 1)

      fun skipWs i =
        if i < len andalso isWs (String.sub (text, i)) then skipWs (i + 1)
        else i

      fun readIntSeq (i : int, cap : int, allowNeg : bool, accRev : int list, tot : int)
          : int list * int * int =
        let
          val j = skipWs i
        in
          if j >= len then
            SatError.fail (SatError.CodecError, "SatProof.parseLrat: expected '0' terminator before EOF")
          else
            let
              val (v, nextI) = parseSignedIntBounded (text, len, j, cap, "SatProof.parseLrat")
            in
              if v = 0 then
                (List.rev accRev, nextI, tot)
              else if not allowNeg andalso v < 0 then
                SatError.fail (SatError.CodecError, "SatProof.parseLrat: unexpected negative id in deletion list")
              else if tot + 1 > maxLits then
                SatError.fail (SatError.LimitExceeded, "SatProof.parseLrat: total items exceed maxTotalLits")
              else
                readIntSeq (nextI, cap, allowNeg, v :: accRev, tot + 1)
            end
        end

      fun parseLoop (i : int, stepsRev : SatCore.lrat_step list, stepCnt : int, totItems : int)
          : SatCore.lrat_step list =
        let
          val j = skipWs i
        in
          if j >= len then
            List.rev stepsRev
          else if String.sub (text, j) = #"c" then
            parseLoop (skipLine (j + 1), stepsRev, stepCnt, totItems)
          else if stepCnt >= maxSteps then
            SatError.fail (SatError.LimitExceeded, "SatProof.parseLrat: step count exceeds maxClauses")
          else
            let
              val (stepId, i1) = parseSignedIntBounded (text, len, j, maxIdCap, "SatProof.parseLrat")
              val () =
                if stepId < 0 then
                  SatError.fail (SatError.CodecError, "SatProof.parseLrat: negative step id")
                else ()
              val i2 = skipWs i1
            in
              if i2 >= len then
                SatError.fail (SatError.CodecError, "SatProof.parseLrat: incomplete step at EOF")
              else if String.sub (text, i2) = #"d"
                      andalso (i2 + 1 < len andalso isWs (String.sub (text, i2 + 1))) then
                let
                  val (delIds, i3, tot2) = readIntSeq (i2 + 1, maxIdCap, false, [], totItems)
                in
                  parseLoop (i3, SatCore.LratDelete {id = stepId, deleteIds = delIds} :: stepsRev,
                             stepCnt + 1, tot2)
                end
              else
                let
                  val () =
                    if stepId <= 0 then
                      SatError.fail (SatError.CodecError, "SatProof.parseLrat: clause id must be positive")
                    else ()
                  val (lits, i3, tot2) = readIntSeq (i2, maxVars, true, [], totItems)
                  val (hints, i4, tot3) = readIntSeq (i3, maxIdCap, true, [], tot2)
                  val step = SatCore.LratAdd {
                    id = stepId,
                    clause = Vector.fromList lits,
                    hints = hints
                  }
                in
                  parseLoop (i4, step :: stepsRev, stepCnt + 1, tot3)
                end
            end
        end
    in
      parseLoop (0, [], 0, 0)
    end

  fun formatLrat (steps : SatCore.lrat_step list) : string =
    let
      val buf = CharBuf.new 128
      fun emitInts [] = CharBuf.pushChar (buf, #"0")
        | emitInts (x :: xs) =
            (CharBuf.pushString (buf, fmtSignedInt x);
             CharBuf.pushChar (buf, #" ");
             emitInts xs)
      fun emitStep st =
        case st of
          SatCore.LratAdd {id, clause, hints} =>
            (CharBuf.pushString (buf, Int.toString id);
             CharBuf.pushChar (buf, #" ");
             emitInts (Vector.foldr op:: [] clause);
             CharBuf.pushChar (buf, #" ");
             emitInts hints;
             CharBuf.pushChar (buf, #"\n"))
        | SatCore.LratDelete {id, deleteIds} =>
            (CharBuf.pushString (buf, Int.toString id);
             CharBuf.pushString (buf, " d ");
             emitInts deleteIds;
             CharBuf.pushChar (buf, #"\n"))
      val () = List.app emitStep steps
    in
      CharBuf.toString buf
    end
end
