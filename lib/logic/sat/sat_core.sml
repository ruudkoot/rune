(* Pure zero-BDD CDCL propositional SAT solver core extracted from `lib/logic`.

   Implements 2-watched literals, 1-UIP conflict analysis with LBD computation
   and recursive clause minimization, EVSIDS with binary heap, Luby / Glucose
   LBD / fixed restarts, phase saving, incremental assumptions with final-conflict
   UNSAT core extraction, bounded inprocessing (unit propagation, subsumption,
   self-subsumption, failed-literal probing, vivification, bounded variable
   elimination with model reconstruction), RUP/DRAT/LRAT proof logging, and
   bounded DIMACS CNF codecs.

   Implements: SAT_CORE *)
structure SatCore :> SAT_CORE =
struct
  type lit = int
  type clause = lit vector
  type cnf = {numVars : int, clauses : clause vector}
  type model = (int * bool) list
  type rup_proof = {lemmas : clause list}

  datatype drat_step =
      DratAdd of clause
    | DratDelete of clause

  datatype lrat_step =
      LratAdd of {id : int, clause : clause, hints : int list}
    | LratDelete of {id : int, deleteIds : int list}

  datatype proof =
      NoProof
    | ProofRup of rup_proof
    | ProofDrat of drat_step list
    | ProofLrat of lrat_step list

  datatype proof_mode =
      LogNone
    | LogRup
    | LogDrat
    | LogLrat

  datatype restart_policy =
      Luby of int
    | GlucoseLbd of {window : int, ratio : real}
    | FixedInterval of int

  type limits = {
    maxVars : int,
    maxClauses : int,
    maxTotalLits : int,
    maxConflicts : int,
    maxDecisions : int,
    maxBytes : IntInf.int
  }

  type options = {
    restarts : restart_policy,
    inprocessing : bool,
    phaseSaving : bool,
    proofMode : proof_mode,
    limits : limits
  }

  datatype result =
      Sat of {model : model, conflicts : int, decisions : int, propagations : int}
    | Unsat of {proof : proof, core : lit list, conflicts : int, decisions : int}
    | Unknown of {reason : string, conflicts : int, decisions : int}

  type t = {
    options : options,
    numVars : int,
    clausesRev : clause list,
    numClauses : int,
    totalLits : int
  }

  val defaultLimits : limits = {
    maxVars = 1000000,
    maxClauses = 1000000,
    maxTotalLits = 10000000,
    maxConflicts = 100000,
    maxDecisions = 500000,
    maxBytes = IntInf.fromInt 1048576
  }

  val strictLimits : limits = {
    maxVars = 10000,
    maxClauses = 50000,
    maxTotalLits = 250000,
    maxConflicts = 10000,
    maxDecisions = 50000,
    maxBytes = IntInf.fromInt 262144
  }

  val defaultOptions : options = {
    restarts = GlucoseLbd {window = 50, ratio = 0.8},
    inprocessing = true,
    phaseSaving = true,
    proofMode = LogNone,
    limits = defaultLimits
  }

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

  fun validateLimits (lim : limits) : unit =
    if #maxVars lim <= 0 then
      SatError.fail (SatError.LimitExceeded, "SatCore.validateLimits: maxVars must be positive")
    else if #maxClauses lim <= 0 then
      SatError.fail (SatError.LimitExceeded, "SatCore.validateLimits: maxClauses must be positive")
    else if #maxTotalLits lim <= 0 then
      SatError.fail (SatError.LimitExceeded, "SatCore.validateLimits: maxTotalLits must be positive")
    else if #maxConflicts lim <= 0 then
      SatError.fail (SatError.LimitExceeded, "SatCore.validateLimits: maxConflicts must be positive")
    else if #maxDecisions lim <= 0 then
      SatError.fail (SatError.LimitExceeded, "SatCore.validateLimits: maxDecisions must be positive")
    else if IntInf.<= (#maxBytes lim, IntInf.fromInt 0) then
      SatError.fail (SatError.LimitExceeded, "SatCore.validateLimits: maxBytes must be positive")
    else
      ()

  fun validateOptions (opts : options) : unit =
    let
      val () = validateLimits (#limits opts)
    in
      case #restarts opts of
        Luby base =>
          if base <= 0 then
            SatError.fail (SatError.InvalidConfig, "SatCore: Luby base must be positive")
          else ()
      | GlucoseLbd {window, ratio} =>
          if window <= 0 then
            SatError.fail (SatError.InvalidConfig, "SatCore: GlucoseLbd window must be positive")
          else if not (Real.isFinite ratio) orelse ratio <= 0.0 then
            SatError.fail (SatError.InvalidConfig, "SatCore: GlucoseLbd ratio must be finite and positive")
          else ()
      | FixedInterval n =>
          if n <= 0 then
            SatError.fail (SatError.InvalidConfig, "SatCore: FixedInterval must be positive")
          else ()
    end

  fun validateCnf (lim : limits) ({numVars, clauses} : cnf) : unit =
    let
      val () = validateLimits lim
    in
      if numVars < 0 then
        SatError.fail (SatError.InvalidFormula, "SatCore.validateCnf: numVars must be non-negative")
      else if numVars > #maxVars lim then
        SatError.fail (SatError.LimitExceeded, "SatCore.validateCnf: numVars exceeds maxVars")
      else if Vector.length clauses > #maxClauses lim then
        SatError.fail (SatError.LimitExceeded, "SatCore.validateCnf: clause count exceeds maxClauses")
      else
        let
          val nCl = Vector.length clauses
          val maxLits = #maxTotalLits lim
          fun checkClause (cl : clause, j : int, len : int) : unit =
            if j >= len then ()
            else
              let
                val l = Vector.sub (cl, j)
              in
                if l = 0 then
                  SatError.fail (SatError.InvalidLiteral, "SatCore.validateCnf: literal 0 is invalid")
                else if l < ~numVars orelse l > numVars then
                  SatError.fail (SatError.InvalidLiteral, "SatCore.validateCnf: literal variable out of range")
                else
                  checkClause (cl, j + 1, len)
              end
          fun checkAll (i : int, total : int) : unit =
            if i >= nCl then ()
            else
              let
                val cl = Vector.sub (clauses, i)
                val len = Vector.length cl
                val nextTotal = total + len
              in
                if nextTotal > maxLits then
                  SatError.fail (SatError.LimitExceeded, "SatCore.validateCnf: total literal count exceeds maxTotalLits")
                else
                  (checkClause (cl, 0, len);
                   checkAll (i + 1, nextTotal))
              end
        in
          checkAll (0, 0)
        end
    end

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

  fun dedupCodesList (cs : int list) : int list option =
    let
      val sorted = ListSort.sort Int.compare cs
      fun scan ([], revAcc) = SOME (List.rev revAcc)
        | scan (c :: rest, []) = scan (rest, [c])
        | scan (c :: rest, prev :: prevRest) =
            if c = prev then scan (rest, prev :: prevRest)
            else if c = negCode prev then NONE
            else scan (rest, c :: prev :: prevRest)
    in
      scan (sorted, [])
    end

  fun clauseSig (codes : int list) : Word64.word =
    let
      fun go ([], acc) = acc
        | go (c :: cs, acc) =
            let
              val bit = Word64.<< (0w1, Word.fromInt (c mod 64))
            in
              go (cs, Word64.orb (acc, bit))
            end
    in
      go (codes, 0w0)
    end

  fun sigSubset (a : Word64.word, b : Word64.word) : bool =
    Word64.andb (a, Word64.notb b) = 0w0

  (* ---- Immutable Solver State Constructors ---- *)

  fun fromCnf (opts : options) (cnf0 as {numVars, clauses} : cnf) : t =
    let
      val () = validateOptions opts
      val () = validateCnf (#limits opts) cnf0
      val (revList, total) =
        Vector.foldl (fn (cl, (acc, tot)) => (cl :: acc, tot + Vector.length cl))
          ([], 0) clauses
    in
      {
        options = opts,
        numVars = numVars,
        clausesRev = revList,
        numClauses = Vector.length clauses,
        totalLits = total
      }
    end

  fun addClause (cl : clause, st : t) : t =
    let
      val lim = #limits (#options st)
      val nv = #numVars st
      val m = Vector.length cl
      val nextClauses = #numClauses st + 1
      val nextLits = #totalLits st + m
      val () =
        if nextClauses > #maxClauses lim then
          SatError.fail (SatError.LimitExceeded, "SatCore.addClause: clause count exceeds maxClauses")
        else if nextLits > #maxTotalLits lim then
          SatError.fail (SatError.LimitExceeded, "SatCore.addClause: total literal count exceeds maxTotalLits")
        else ()
      fun checkLits j =
        if j >= m then ()
        else
          let
            val l = Vector.sub (cl, j)
          in
            if not (isValidLit (nv, l)) then
              SatError.fail (SatError.InvalidLiteral, "SatCore.addClause: literal out of range")
            else
              checkLits (j + 1)
          end
      val () = checkLits 0
    in
      {
        options = #options st,
        numVars = nv,
        clausesRev = cl :: #clausesRev st,
        numClauses = nextClauses,
        totalLits = nextLits
      }
    end

  (* ---- Luby Restart Sequence ---- *)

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

  (* ---- Internal CDCL + Inprocessing + Proof Engine ---- *)

  type clause_rec = {
    lits : int array,
    lratId : int,
    learnt : bool,
    lbd : int ref,
    deleted : bool ref,
    activity : real ref
  }

  datatype engine_outcome =
      EngineSat of model * int * int * int
    | EngineUnsat of proof * lit list * int * int
    | EngineUnknown of string * int * int
    | EngineSimplified of cnf

  fun runEngine (opts : options, numVars : int, clauses : clause vector,
                 rawAssumptions : lit list, simplifyOnly : bool) : engine_outcome =
    let
      val lim = #limits opts
      val nCl = Vector.length clauses
      val proofMode = if simplifyOnly then LogNone else #proofMode opts
      val phaseSaving = #phaseSaving opts

      (* Validate and deduplicate assumptions preserving order. *)
      fun prepAssumps ([], seenSet, accRev) = List.rev accRev
        | prepAssumps (l :: rest, seenSet, accRev) =
            if not (isValidLit (numVars, l)) then
              SatError.fail (SatError.InvalidLiteral, "SatCore.solveWithAssumptions: assumption literal out of range")
            else
              let
                val c = litToCode l
              in
                if IntSet.member (seenSet, c) then
                  prepAssumps (rest, seenSet, accRev)
                else
                  prepAssumps (rest, IntSet.add (seenSet, c), c :: accRev)
              end
      val assumpCodes = prepAssumps (rawAssumptions, IntSet.empty, [])
      val assumpVec = Vector.fromList assumpCodes
      val numAssumps = Vector.length assumpVec
      val hasAssumps = numAssumps > 0

      val frozen : bool array = Array.array (numVars, false)
      val () =
        Vector.app (fn c => Array.update (frozen, codeVar c, true)) assumpVec

      val maxLevelCap = numVars + numAssumps + 2
      val initCap = if nCl < 64 then 64 else nCl * 2
      val dummyClause : clause_rec = {
        lits = Array.fromList ([] : int list),
        lratId = 0,
        learnt = false,
        lbd = ref 0,
        deleted = ref true,
        activity = ref 0.0
      }
      val clauseDb : clause_rec DynArray.t = DynArray.new (initCap, dummyClause)
      val watches : int list array = Array.array (2 * numVars, ([] : int list))

      (* Assignment, trail, decision levels, reasons *)
      val assign : int array = Array.array (numVars, 0)
      val savedPhase : int array = Array.array (numVars, ~1)
      val level : int array = Array.array (numVars, 0)
      val reason : int array = Array.array (numVars, ~1)
      val reasonLratId : int array = Array.array (numVars, ~1)
      val trail : int array = Array.array (numVars + 1, 0)
      val trailPos : int array = Array.array (numVars, ~1)
      val trailLen : int ref = ref 0
      val trailLim : int array = Array.array (maxLevelCap, 0)
      val decisionLevel : int ref = ref 0
      val qhead : int ref = ref 0
      val ignoredCid : int ref = ref (~1)

      (* BVE elimination and model reconstruction stack *)
      val eliminated : bool array = Array.array (numVars, false)
      val reconStack : (int * int list list) list ref = ref ([] : (int * int list list) list)

      (* Statistics & clause counts *)
      val totalConflicts : int ref = ref 0
      val totalDecisions : int ref = ref 0
      val totalPropagations : int ref = ref 0
      val activeLearnts : int ref = ref 0
      val activeTotalClauses : int ref = ref 0
      val maxLearnts : int ref = ref (Int.max (2000, nCl))
      val claInc : real ref = ref 1.0
      val claDecay : real = 0.999

      (* Proof buffers *)
      val nextLratId : int ref = ref (nCl + 1)
      val rupRev : clause list ref = ref ([] : clause list)
      val dratRev : drat_step list ref = ref ([] : drat_step list)
      val lratRev : lrat_step list ref = ref ([] : lrat_step list)

      fun logAdd (codes : int list, hints : int list) : int =
        let
          val nid = !nextLratId
          val () = nextLratId := nid + 1
        in
          case proofMode of
            LogNone => nid
          | LogRup =>
              (rupRev := Vector.fromList (List.map codeToLit codes) :: !rupRev;
               nid)
          | LogDrat =>
              (dratRev := DratAdd (Vector.fromList (List.map codeToLit codes)) :: !dratRev;
               nid)
          | LogLrat =>
              (lratRev := LratAdd {
                 id = nid,
                 clause = Vector.fromList (List.map codeToLit codes),
                 hints = hints
               } :: !lratRev;
               nid)
        end

      fun logDelete (codes : int list, lratId : int) : unit =
        case proofMode of
          LogNone => ()
        | LogRup => ()
        | LogDrat =>
            dratRev := DratDelete (Vector.fromList (List.map codeToLit codes)) :: !dratRev
        | LogLrat =>
            lratRev := LratDelete {id = !nextLratId - 1, deleteIds = [lratId]} :: !lratRev

      fun buildProof (emitProof : bool) : proof =
        if not emitProof then NoProof
        else
          case proofMode of
            LogNone => NoProof
          | LogRup => ProofRup {lemmas = List.rev (!rupRev)}
          | LogDrat => ProofDrat (List.rev (!dratRev))
          | LogLrat => ProofLrat (List.rev (!lratRev))

      fun litVal (c : int) : int =
        let
          val a = Array.sub (assign, codeVar c)
        in
          if codeIsPos c then a else ~a
        end

      fun enqueue (c : int, rsn : int, rsnLrat : int) : bool =
        let
          val v = codeVar c
          val want = if codeIsPos c then 1 else ~1
          val cur = Array.sub (assign, v)
        in
          if cur = want then true
          else if cur = ~want then false
          else
            let
              val pos = !trailLen
            in
              Array.update (assign, v, want);
              Array.update (level, v, !decisionLevel);
              Array.update (reason, v, rsn);
              Array.update (reasonLratId, v, rsnLrat);
              Array.update (trail, pos, c);
              Array.update (trailPos, v, pos);
              trailLen := pos + 1;
              true
            end
        end

      fun isLocked (cid : int) : bool =
        let
          val cr = DynArray.sub (clauseDb, cid)
          val arr = #lits cr
          val m = Array.length arr
          fun check j =
            if j >= m then false
            else
              let
                val v = codeVar (Array.sub (arr, j))
              in
                if Array.sub (assign, v) <> 0 andalso Array.sub (reason, v) = cid then
                  true
                else
                  check (j + 1)
              end
        in
          check 0
        end

      fun addClauseRec (arr : int array, lratId : int, isLearnt : bool, lbdVal : int) : int =
        let
          val cid = DynArray.length clauseDb
          val c0 = Array.sub (arr, 0)
          val c1 = Array.sub (arr, 1)
          val cr : clause_rec = {
            lits = arr,
            lratId = lratId,
            learnt = isLearnt,
            lbd = ref lbdVal,
            deleted = ref false,
            activity = ref (!claInc)
          }
        in
          DynArray.push (clauseDb, cr);
          Array.update (watches, c0, cid :: Array.sub (watches, c0));
          Array.update (watches, c1, cid :: Array.sub (watches, c1));
          activeTotalClauses := !activeTotalClauses + 1;
          if isLearnt then activeLearnts := !activeLearnts + 1 else ();
          cid
        end

      fun arrToList (arr : int array) : int list =
        Array.foldr op:: [] arr

      fun deleteClause (cid : int) : unit =
        let
          val cr = DynArray.sub (clauseDb, cid)
        in
          if !(#deleted cr) then ()
          else
            (#deleted cr := true;
             activeTotalClauses := !activeTotalClauses - 1;
             if #learnt cr then activeLearnts := !activeLearnts - 1 else ();
             if not (isLocked cid) then
               logDelete (arrToList (#lits cr), #lratId cr)
             else ())
        end

      (* ---- Unified Backward Trail-Order LRAT Hint Collector ---- *)

      val hintVis : int array = Array.array (numVars, 0)
      val hintMark : int ref = ref 0
      val keptVis : int array = Array.array (numVars, 0)
      val keptMark : int ref = ref 0

      (* Collects LRAT hints in ascending trailPos order from seed variables,
         stopping at variables marked with keptMark, and appends finalLratId. *)
      fun collectLratHints (keptCodes : int list, seedVars : int list, finalLratId : int) : int list =
        if proofMode <> LogLrat then []
        else
          let
            val km = !keptMark + 1
            val () = keptMark := km
            val () = List.app (fn c => Array.update (keptVis, codeVar c, km)) keptCodes
            val hm = !hintMark + 1
            val () = hintMark := hm
            val collected : (int * int) list ref = ref ([] : (int * int) list)

            fun visitVar (v : int) : unit =
              if Array.sub (keptVis, v) = km orelse Array.sub (hintVis, v) = hm then ()
              else
                let
                  val () = Array.update (hintVis, v, hm)
                  val rsnLrat = Array.sub (reasonLratId, v)
                  val rsnCid = Array.sub (reason, v)
                  val tp = Array.sub (trailPos, v)
                in
                  if rsnLrat > 0 then
                    collected := (tp, rsnLrat) :: !collected
                  else ();
                  if rsnCid <> ~1 then
                    let
                      val arr = #lits (DynArray.sub (clauseDb, rsnCid))
                      val m = Array.length arr
                      fun scan j =
                        if j >= m then ()
                        else
                          let
                            val w = codeVar (Array.sub (arr, j))
                          in
                            if w <> v then visitVar w else ();
                            scan (j + 1)
                          end
                    in
                      scan 0
                    end
                  else ()
                end

            val () = List.app visitVar seedVars
            val sorted =
              ListSort.sort (fn ((p1, _), (p2, _)) => Int.compare (p1, p2)) (!collected)
            val baseHints = List.map #2 sorted
          in
            if finalLratId > 0 then baseHints @ [finalLratId] else baseHints
          end

      fun collectConflictLratHints (keptCodes : int list, conflCid : int) : int list =
        if proofMode <> LogLrat then []
        else
          let
            val cr = DynArray.sub (clauseDb, conflCid)
            val arr = #lits cr
            val seeds = Array.foldr (fn (c, acc) => codeVar c :: acc) [] arr
          in
            collectLratHints (keptCodes, seeds, #lratId cr)
          end

      (* ---- 2-Watched Literal Unit Propagation ---- *)

      fun propagate () : int option =
        if !qhead >= !trailLen then NONE
        else
          let
            val p = Array.sub (trail, !qhead)
            val () = qhead := !qhead + 1
            val () = totalPropagations := !totalPropagations + 1
            val negP = negCode p
            val ws = Array.sub (watches, negP)
            val ign = !ignoredCid

            fun scan ([], kept) =
                  (Array.update (watches, negP, kept);
                   propagate ())
              | scan (cid :: rest, kept) =
                  let
                    val cr = DynArray.sub (clauseDb, cid)
                  in
                    if !(#deleted cr) then
                      (* Lazily drop deleted clause from watch list. *)
                      scan (rest, kept)
                    else if cid = ign then
                      scan (rest, cid :: kept)
                    else
                      let
                        val arr = #lits cr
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
                                else if enqueue (first, cid, #lratId cr) then
                                  scan (rest, cid :: kept)
                                else
                                  (Array.update (watches, negP, List.revAppend (kept, cid :: rest));
                                   SOME cid)
                              end
                          end
                      end
                  end
          in
            scan (ws, [])
          end

      (* ---- VSIDS Activity & Binary Max-Heap ---- *)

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
        if Array.sub (heapPos, v) <> ~1 orelse Array.sub (eliminated, v) then ()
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

      fun bumpClause (cr : clause_rec) : unit =
        if not (#learnt cr) then ()
        else
          let
            val a = !(#activity cr) + !claInc
          in
            #activity cr := a;
            if a > 1.0e20 then
              let
                val scale = 1.0e~20
                val n = DynArray.length clauseDb
                fun loop i =
                  if i >= n then ()
                  else
                    let
                      val c = DynArray.sub (clauseDb, i)
                    in
                      if #learnt c andalso not (!(#deleted c)) then
                        #activity c := !(#activity c) * scale
                      else ();
                      loop (i + 1)
                    end
              in
                loop 0;
                claInc := !claInc * scale
              end
            else ()
          end

      fun decayClauseActivities () : unit =
        claInc := !claInc / claDecay

      fun cancelUntil (targetLvl : int) : unit =
        if !decisionLevel <= targetLvl then ()
        else
          let
            val limIdx = Array.sub (trailLim, targetLvl)
            fun loop i =
              if i < limIdx then ()
              else
                let
                  val c = Array.sub (trail, i)
                  val v = codeVar c
                in
                  if phaseSaving then
                    Array.update (savedPhase, v, Array.sub (assign, v))
                  else ();
                  Array.update (assign, v, 0);
                  Array.update (reason, v, ~1);
                  Array.update (reasonLratId, v, ~1);
                  Array.update (trailPos, v, ~1);
                  heapInsert v;
                  loop (i - 1)
                end
          in
            loop (!trailLen - 1);
            trailLen := limIdx;
            qhead := limIdx;
            decisionLevel := targetLvl
          end

      (* ---- LBD Computation ---- *)

      val lbdStamp : int array = Array.array (maxLevelCap, 0)
      val lbdMark : int ref = ref 0

      fun computeLbd (codes : int list) : int =
        let
          val m = !lbdMark + 1
          val () = lbdMark := m
          fun go ([], cnt) = cnt
            | go (c :: cs, cnt) =
                let
                  val lv = Array.sub (level, codeVar c)
                in
                  if lv > 0 andalso Array.sub (lbdStamp, lv) <> m then
                    (Array.update (lbdStamp, lv, m);
                     go (cs, cnt + 1))
                  else
                    go (cs, cnt)
                end
        in
          go (codes, 0)
        end

      (* ---- 1-UIP Conflict Analysis + Minimization + LBD + LRAT Hints ---- *)

      val seen : int array = Array.array (numVars, 0)

      fun analyze (conflictCid : int) : int list * int * int * int list =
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
              val cr = DynArray.sub (clauseDb, cid)
              val () = bumpClause cr
              val arr = #lits cr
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

          (* Recursive clause minimization with 3-state (unseen/redundant/poison) memoization. *)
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
                          val arr = #lits (DynArray.sub (clauseDb, r))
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

          val (finalCodes, btLvl) =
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
                  val (secondLit, bLvl, others) =
                    pullMax (first, Array.sub (level, codeVar first), rest, [])
                in
                  (uipLit :: secondLit :: others, bLvl)
                end

          val lbdVal = computeLbd finalCodes
          val hints = collectConflictLratHints (finalCodes, conflictCid)
        in
          (finalCodes, btLvl, lbdVal, hints)
        end

      (* ---- Final Conflict Analysis for UNSAT Core Extraction under Assumptions ---- *)

      fun analyzeFinal (conflictAssumpCode : int) : lit list =
        let
          val v0 = codeVar conflictAssumpCode
          val coreSet : int list ref = ref [codeToLit conflictAssumpCode]
          val touched : int list ref = ref ([] : int list)
          fun markSeen v =
            if Array.sub (seen, v) = 0 then
              (Array.update (seen, v, 1);
               touched := v :: !touched)
            else ()
        in
          if Array.sub (level, v0) = 0 then
            [codeToLit conflictAssumpCode]
          else
            let
              val () = markSeen v0
              val startIdx = Array.sub (trailLim, 0)
              fun walk i =
                if i < startIdx then ()
                else
                  let
                    val p = Array.sub (trail, i)
                    val v = codeVar p
                  in
                    if Array.sub (seen, v) <> 0 then
                      let
                        val r = Array.sub (reason, v)
                      in
                        if r = ~1 then
                          coreSet := codeToLit p :: !coreSet
                        else
                          let
                            val arr = #lits (DynArray.sub (clauseDb, r))
                            val m = Array.length arr
                            fun addAnt j =
                              if j >= m then ()
                              else
                                let
                                  val q = Array.sub (arr, j)
                                  val w = codeVar q
                                in
                                  if w <> v andalso Array.sub (level, w) > 0 then
                                    markSeen w
                                  else ();
                                  addAnt (j + 1)
                                end
                          in
                            addAnt 0
                          end;
                        Array.update (seen, v, 0)
                      end
                    else ();
                    walk (i - 1)
                  end
              val () = walk (!trailLen - 1)
              val () = List.app (fn v => Array.update (seen, v, 0)) (!touched)
              (* Deduplicate core literals preserving deterministic order. *)
              fun dedup ([], _, acc) = List.rev acc
                | dedup (l :: ls, s, acc) =
                    if IntSet.member (s, l) then dedup (ls, s, acc)
                    else dedup (ls, IntSet.add (s, l), l :: acc)
            in
              dedup (!coreSet, IntSet.empty, [])
            end
        end

      (* ---- Learned Clause Database Reduction ---- *)

      fun reduceClauseDb () : unit =
        let
          val n = DynArray.length clauseDb
          fun gather (i, acc) =
            if i >= n then acc
            else
              let
                val cr = DynArray.sub (clauseDb, i)
              in
                if #learnt cr andalso not (!(#deleted cr))
                   andalso Array.length (#lits cr) > 2
                   andalso !(#lbd cr) > 2
                   andalso not (isLocked i) then
                  gather (i + 1, (i, !(#lbd cr), !(#activity cr)) :: acc)
                else
                  gather (i + 1, acc)
              end
          val cands = gather (0, [])
          val sorted =
            ListSort.sort
              (fn ((i1, lbd1, a1), (i2, lbd2, a2)) =>
                 case Int.compare (lbd2, lbd1) of
                   EQUAL =>
                     if a1 < a2 then LESS
                     else if a2 < a1 then GREATER
                     else Int.compare (i1, i2)
                 | ord => ord)
              cands
          val toDrop = List.length sorted div 2
          fun dropN (0, _) = ()
            | dropN (_, []) = ()
            | dropN (k, (cid, _, _) :: rest) =
                (deleteClause cid; dropN (k - 1, rest))
        in
          dropN (toDrop, sorted);
          maxLearnts := !maxLearnts + Int.max (500, !maxLearnts div 10)
        end

      (* ---- Bounded Inprocessing (UP, Subsumption, Probing, Vivification, BVE) ---- *)

      fun simplifyLevel0Clauses () : bool =
        let
          fun pass () : bool =
            case propagate () of
              SOME conflCid =>
                (ignore (logAdd ([], collectConflictLratHints ([], conflCid)));
                 false)
            | NONE =>
                let
                  val n = DynArray.length clauseDb
                  val changed = ref false
                  fun loop i =
                    if i >= n then true
                    else
                      let
                        val cr = DynArray.sub (clauseDb, i)
                      in
                        if !(#deleted cr) then
                          loop (i + 1)
                        else
                          let
                            val arr = #lits cr
                            val m = Array.length arr
                            fun scan (j, sat, keptRev, falseVarsRev) =
                              if j >= m then (sat, List.rev keptRev, falseVarsRev)
                              else
                                let
                                  val c = Array.sub (arr, j)
                                  val v = litVal c
                                in
                                  if v = 1 then (true, [], [])
                                  else if v = ~1 then scan (j + 1, sat, keptRev, codeVar c :: falseVarsRev)
                                  else scan (j + 1, sat, c :: keptRev, falseVarsRev)
                                end
                            val (sat, kept, falseVars) = scan (0, false, [], [])
                          in
                            if sat then
                              (deleteClause i;
                               loop (i + 1))
                            else if List.null falseVars then
                              loop (i + 1)
                            else
                              let
                                val hints = collectLratHints (kept, falseVars, #lratId cr)
                                val newId = logAdd (kept, hints)
                                val () = deleteClause i
                              in
                                case kept of
                                  [] => false
                                | [u] =>
                                    if enqueue (u, ~1, newId) then
                                      (changed := true;
                                       case propagate () of
                                         SOME conflCid =>
                                           (ignore (logAdd ([], collectConflictLratHints ([], conflCid)));
                                            false)
                                       | NONE => loop (i + 1))
                                    else
                                      let
                                        val cHints = collectLratHints ([], [codeVar u], newId)
                                      in
                                        ignore (logAdd ([], cHints));
                                        false
                                      end
                                | _ =>
                                    (ignore (addClauseRec (Array.fromList kept, newId, #learnt cr, !(#lbd cr)));
                                     changed := true;
                                     loop (i + 1))
                              end
                          end
                      end
                in
                  if not (loop 0) then false
                  else if !changed then pass ()
                  else true
                end
        in
          pass ()
        end

      (* Subsumption and Self-Subsuming Resolution at level 0. *)
      fun runSubsumption () : bool =
        let
          val n = DynArray.length clauseDb
          val occ : int list array = Array.array (2 * numVars, ([] : int list))
          val sigs : Word64.word array = Array.array (n, 0w0)
          val sortedLits : int list array = Array.array (n, ([] : int list))
          val maxClauseLen = 32
          val maxOccLen = 64
          val workLeft : int ref = ref 20000

          fun buildIdx (i, candsRev) =
            if i >= n then candsRev
            else
              let
                val cr = DynArray.sub (clauseDb, i)
                val arr = #lits cr
                val m = Array.length arr
              in
                if !(#deleted cr) orelse m < 2 orelse m > maxClauseLen then
                  buildIdx (i + 1, candsRev)
                else
                  let
                    val cs = ListSort.sort Int.compare (arrToList arr)
                    val () = Array.update (sortedLits, i, cs)
                    val () = Array.update (sigs, i, clauseSig cs)
                    fun addO [] = ()
                      | addO (c :: rest) =
                          let
                            val cur = Array.sub (occ, c)
                          in
                            if List.length cur < maxOccLen then
                              Array.update (occ, c, i :: cur)
                            else ();
                            addO rest
                          end
                    val () = addO cs
                  in
                    buildIdx (i + 1, (m, i) :: candsRev)
                  end
              end

          val cands =
            ListSort.sort (fn ((m1, i1), (m2, i2)) =>
              case Int.compare (m1, m2) of EQUAL => Int.compare (i1, i2) | ord => ord)
              (buildIdx (0, []))

          (* Check sorted subset (a subset b) in O(|a| + |b|). *)
          fun isSubsetSorted ([], _) = true
            | isSubsetSorted (_ :: _, []) = false
            | isSubsetSorted (x :: xs, y :: ys) =
                if x = y then isSubsetSorted (xs, ys)
                else if x < y then false
                else isSubsetSorted (x :: xs, ys)

          (* Check if (a \ {piv}) subset (b \ {negCode piv}) when both sorted. *)
          fun isSelfSubsuming (a : int list, b : int list, piv : int) : bool =
            let
              val npiv = negCode piv
              fun go ([], _) = true
                | go (x :: xs, ys) =
                    if x = piv then go (xs, ys)
                    else
                      case ys of
                        [] => false
                      | y :: ys' =>
                          if y = npiv then go (x :: xs, ys')
                          else if x = y then go (xs, ys')
                          else if x < y then false
                          else go (x :: xs, ys')
            in
              go (a, b)
            end

          fun removeLit (c : int, xs : int list) : int list =
            List.filter (fn x => x <> c) xs

          fun checkCand [] = true
            | checkCand ((_, cid) :: rest) =
                if !workLeft <= 0 then true
                else
                  let
                    val cr = DynArray.sub (clauseDb, cid)
                  in
                    if !(#deleted cr) then checkCand rest
                    else
                      let
                        val cs = Array.sub (sortedLits, cid)
                        val cSig = Array.sub (sigs, cid)
                        val cLen = List.length cs
                        (* Find literal in cs with smallest occurrence list. *)
                        fun pickMinLit ([], bestL, _) = bestL
                          | pickMinLit (l :: ls, bestL, bestLen) =
                              let
                                val ol = List.length (Array.sub (occ, l))
                              in
                                if ol < bestLen then pickMinLit (ls, l, ol)
                                else pickMinLit (ls, bestL, bestLen)
                              end
                        val minL =
                          case cs of
                            l0 :: ls => pickMinLit (ls, l0, List.length (Array.sub (occ, l0)))
                          | [] => 0

                        (* Forward subsumption against occ[minL]. *)
                        fun doSub [] = ()
                          | doSub (did :: drest) =
                              if !workLeft <= 0 then ()
                              else
                                (workLeft := !workLeft - 1;
                                 if did <> cid then
                                   let
                                     val dr = DynArray.sub (clauseDb, did)
                                   in
                                     if not (!(#deleted dr))
                                        andalso Array.length (#lits dr) >= cLen
                                        andalso sigSubset (cSig, Array.sub (sigs, did))
                                        andalso isSubsetSorted (cs, Array.sub (sortedLits, did)) then
                                       deleteClause did
                                     else ()
                                   end
                                 else ();
                                 doSub drest)

                        val () = doSub (Array.sub (occ, minL))

                        (* Self-subsuming resolution for each literal l in cs against occ[~l]. *)
                        fun doSelfSub [] = true
                          | doSelfSub (l :: ls) =
                              if !workLeft <= 0 orelse !(#deleted cr) then true
                              else
                                let
                                  val nl = negCode l
                                  fun checkD [] = true
                                    | checkD (did :: drest) =
                                        if !workLeft <= 0 orelse !(#deleted cr) then true
                                        else
                                          (workLeft := !workLeft - 1;
                                           if did = cid then checkD drest
                                           else
                                             let
                                               val dr = DynArray.sub (clauseDb, did)
                                             in
                                               if !(#deleted dr) orelse Array.length (#lits dr) < cLen then
                                                 checkD drest
                                               else if isSelfSubsuming (cs, Array.sub (sortedLits, did), l) then
                                                 let
                                                   val newLits = removeLit (nl, Array.sub (sortedLits, did))
                                                   val newId = logAdd (newLits, [#lratId cr, #lratId dr])
                                                   val () = deleteClause did
                                                 in
                                                   case newLits of
                                                     [] => false
                                                   | [u] =>
                                                       if enqueue (u, ~1, newId) then
                                                         (case propagate () of
                                                            SOME conflCid =>
                                                              (ignore (logAdd ([], collectConflictLratHints ([], conflCid)));
                                                               false)
                                                          | NONE => checkD drest)
                                                       else
                                                         (ignore (logAdd ([], collectLratHints ([], [codeVar u], newId)));
                                                          false)
                                                   | _ =>
                                                       (if !activeTotalClauses < #maxClauses lim then
                                                          ignore (addClauseRec (Array.fromList newLits, newId, #learnt dr, !(#lbd dr)))
                                                        else ();
                                                        checkD drest)
                                                 end
                                               else
                                                 checkD drest
                                             end)
                                in
                                  if checkD (Array.sub (occ, nl)) then doSelfSub ls
                                  else false
                                end
                      in
                        if doSelfSub cs then checkCand rest
                        else false
                      end
                  end
        in
          if checkCand cands then simplifyLevel0Clauses ()
          else false
        end

      (* Failed-Literal Probing at level 0. *)
      fun runProbing () : bool =
        let
          val maxProbes = Int.min (numVars, 200)
          fun probeLit (c : int) : bool =
            if litVal c <> 0 orelse Array.sub (eliminated, codeVar c) then true
            else
              let
                val () = Array.update (trailLim, 0, !trailLen)
                val () = decisionLevel := 1
                val _ = enqueue (c, ~1, ~1)
              in
                case propagate () of
                  NONE => (cancelUntil 0; true)
                | SOME conflCid =>
                    let
                      val nc = negCode c
                      val hints = collectConflictLratHints ([nc], conflCid)
                      val () = cancelUntil 0
                      val newId = logAdd ([nc], hints)
                    in
                      if enqueue (nc, ~1, newId) then
                        (case propagate () of
                           SOME c2 =>
                             (ignore (logAdd ([], collectConflictLratHints ([], c2)));
                              false)
                         | NONE => true)
                      else
                        (ignore (logAdd ([], collectLratHints ([], [codeVar nc], newId)));
                         false)
                    end
              end

          fun loop (v : int, probes : int) : bool =
            if v >= numVars orelse probes >= maxProbes then true
            else if Array.sub (assign, v) <> 0 orelse Array.sub (eliminated, v) then
              loop (v + 1, probes)
            else if List.null (Array.sub (watches, 2 * v)) andalso List.null (Array.sub (watches, 2 * v + 1)) then
              loop (v + 1, probes)
            else if not (probeLit (2 * v)) then false
            else if Array.sub (assign, v) = 0 andalso not (probeLit (2 * v + 1)) then false
            else loop (v + 1, probes + 1)
        in
          loop (0, 0)
        end

      (* Vivification (Asymmetric Branching / Clause Strengthening) at level 0. *)
      fun runVivification () : bool =
        let
          val n = DynArray.length clauseDb
          val maxClausesToTry = Int.min (n, 200)

          (* Extract minimal subset of assumed literals and LRAT hints from a conflict or forced literal. *)
          fun extractVivified (seedVars : int list, extraKept : int list, finalLratId : int)
              : int list * int list =
            let
              val hm = !hintMark + 1
              val () = hintMark := hm
              val km = !keptMark + 1
              val () = keptMark := km
              val () = List.app (fn c => Array.update (keptVis, codeVar c, km)) extraKept
              val keptRev : int list ref = ref extraKept
              val collected : (int * int) list ref = ref ([] : (int * int) list)

              fun visitVar (v : int) : unit =
                if Array.sub (keptVis, v) = km orelse Array.sub (hintVis, v) = hm then ()
                else
                  let
                    val () = Array.update (hintVis, v, hm)
                    val lv = Array.sub (level, v)
                    val rsnCid = Array.sub (reason, v)
                    val rsnLrat = Array.sub (reasonLratId, v)
                  in
                    if lv > 0 andalso rsnCid = ~1 then
                      (* Decision literal (~l_j): add l_j to vivified clause. *)
                      let
                        val tLit = Array.sub (trail, Array.sub (trailPos, v))
                      in
                        keptRev := negCode tLit :: !keptRev
                      end
                    else
                      (if rsnLrat > 0 then
                         collected := (Array.sub (trailPos, v), rsnLrat) :: !collected
                       else ();
                       if rsnCid <> ~1 then
                         let
                           val arr = #lits (DynArray.sub (clauseDb, rsnCid))
                           val m = Array.length arr
                           fun scan j =
                             if j >= m then ()
                             else
                               let
                                 val w = codeVar (Array.sub (arr, j))
                               in
                                 if w <> v then visitVar w else ();
                                 scan (j + 1)
                               end
                         in
                           scan 0
                         end
                       else ())
                  end

              val () = List.app visitVar seedVars
              val sortedHints =
                if proofMode = LogLrat then
                  let
                    val s = ListSort.sort (fn ((p1, _), (p2, _)) => Int.compare (p1, p2)) (!collected)
                    val hs = List.map #2 s
                  in
                    if finalLratId > 0 then hs @ [finalLratId] else hs
                  end
                else []
              val dedupKept =
                case dedupCodesList (!keptRev) of
                  SOME xs => xs
                | NONE => !keptRev
            in
              (dedupKept, sortedHints)
            end

          fun vivifyClause (cid : int) : bool =
            let
              val cr = DynArray.sub (clauseDb, cid)
            in
              if !(#deleted cr) orelse isLocked cid then true
              else
                let
                  val origArr = #lits cr
                  val origLen = Array.length origArr
                in
                  if origLen <= 2 then true
                  else
                    let
                      val origCodes = arrToList origArr
                      val () = ignoredCid := cid

                      datatype viv_outcome =
                          VivNoChange
                        | VivSatisfied
                        | VivShortened of int list * int list

                      fun tryLits [] = VivNoChange
                        | tryLits (l :: rest) =
                            let
                              val v = litVal l
                            in
                              if v = 1 then
                                let
                                  val lv = codeVar l
                                in
                                  if Array.sub (level, lv) = 0 then
                                    VivSatisfied
                                  else
                                    (* l is forced true by ~prefix! *)
                                    let
                                      val rCid = Array.sub (reason, lv)
                                      val rLrat = Array.sub (reasonLratId, lv)
                                      val seeds =
                                        if rCid <> ~1 then
                                          Array.foldr
                                            (fn (c, acc) => if codeVar c = lv then acc else codeVar c :: acc)
                                            [] (#lits (DynArray.sub (clauseDb, rCid)))
                                        else []
                                    in
                                      VivShortened (extractVivified (seeds, [l], rLrat))
                                    end
                                end
                              else if v = ~1 then
                                (* l is already false under ~prefix; skip it. *)
                                tryLits rest
                              else
                                let
                                  val curLvl = !decisionLevel
                                  val () = Array.update (trailLim, curLvl, !trailLen)
                                  val () = decisionLevel := curLvl + 1
                                  val _ = enqueue (negCode l, ~1, ~1)
                                in
                                  case propagate () of
                                    NONE => tryLits rest
                                  | SOME conflCid =>
                                      let
                                        val cRec = DynArray.sub (clauseDb, conflCid)
                                        val seeds =
                                          Array.foldr (fn (c, acc) => codeVar c :: acc) [] (#lits cRec)
                                      in
                                        VivShortened (extractVivified (seeds, [], #lratId cRec))
                                      end
                                end
                            end

                      val outcome = tryLits origCodes
                      val () = cancelUntil 0
                      val () = ignoredCid := ~1
                    in
                      case outcome of
                        VivNoChange => true
                      | VivSatisfied => (deleteClause cid; true)
                      | VivShortened (newCodes, hints) =>
                          if List.length newCodes >= origLen then true
                          else
                            let
                              val newId = logAdd (newCodes, hints)
                              val () = deleteClause cid
                            in
                              case newCodes of
                                [] => false
                              | [u] =>
                                  if enqueue (u, ~1, newId) then
                                    (case propagate () of
                                       SOME c2 =>
                                         (ignore (logAdd ([], collectConflictLratHints ([], c2)));
                                          false)
                                     | NONE => true)
                                  else
                                    (ignore (logAdd ([], collectLratHints ([], [codeVar u], newId)));
                                     false)
                              | _ =>
                                  (ignore (addClauseRec (Array.fromList newCodes, newId, #learnt cr, Int.min (!(#lbd cr), List.length newCodes)));
                                   true)
                            end
                    end
                end
            end

          fun loop (i : int, tried : int) : bool =
            if i >= n orelse tried >= maxClausesToTry then true
            else
              let
                val cr = DynArray.sub (clauseDb, i)
              in
                if !(#deleted cr) orelse Array.length (#lits cr) <= 2 then
                  loop (i + 1, tried)
                else if vivifyClause i then
                  loop (i + 1, tried + 1)
                else
                  false
              end
        in
          if loop (0, 0) then simplifyLevel0Clauses ()
          else false
        end

      (* Bounded Variable Elimination (BVE) with Model Reconstruction Witness Stack. *)
      fun runBve () : bool =
        let
          val n0 = DynArray.length clauseDb
          val posOcc : int list array = Array.array (numVars, ([] : int list))
          val negOcc : int list array = Array.array (numVars, ([] : int list))
          val posCnt : int array = Array.array (numVars, 0)
          val negCnt : int array = Array.array (numVars, 0)
          val maxOccPerPol = 8
          val maxResolventLen = 20
          val maxElimVars = Int.min (numVars, 400)

          fun buildOcc i =
            if i >= n0 then ()
            else
              let
                val cr = DynArray.sub (clauseDb, i)
              in
                if !(#deleted cr) orelse #learnt cr then
                  buildOcc (i + 1)
                else
                  let
                    val arr = #lits cr
                    val m = Array.length arr
                    fun scan j =
                      if j >= m then ()
                      else
                        let
                          val c = Array.sub (arr, j)
                          val v = codeVar c
                        in
                          if codeIsPos c then
                            (Array.update (posCnt, v, Array.sub (posCnt, v) + 1);
                             if Array.sub (posCnt, v) <= maxOccPerPol then
                               Array.update (posOcc, v, i :: Array.sub (posOcc, v))
                             else ())
                          else
                            (Array.update (negCnt, v, Array.sub (negCnt, v) + 1);
                             if Array.sub (negCnt, v) <= maxOccPerPol then
                               Array.update (negOcc, v, i :: Array.sub (negOcc, v))
                             else ());
                          scan (j + 1)
                        end
                  in
                    scan 0;
                    buildOcc (i + 1)
                  end
              end

          val () = buildOcc 0

          fun filterActive (cids : int list) : int list =
            List.filter (fn cid => not (!(#deleted (DynArray.sub (clauseDb, cid))))) cids

          fun hasAssignedLit (arr : int array) : bool =
            let
              val m = Array.length arr
              fun go j =
                if j >= m then false
                else if litVal (Array.sub (arr, j)) <> 0 then true
                else go (j + 1)
            in
              go 0
            end

          fun resolvePair (v : int, pCid : int, nCid : int) : int list option =
            let
              val pArr = #lits (DynArray.sub (clauseDb, pCid))
              val nArr = #lits (DynArray.sub (clauseDb, nCid))
              val pCode = 2 * v
              val nCode = 2 * v + 1
              val litsP = List.filter (fn c => c <> pCode) (arrToList pArr)
              val litsN = List.filter (fn c => c <> nCode) (arrToList nArr)
            in
              dedupCodesList (litsP @ litsN)
            end

          fun tryElimVar (v : int) : bool * bool =
            if Array.sub (assign, v) <> 0
               orelse Array.sub (frozen, v)
               orelse Array.sub (eliminated, v) then
              (true, false)
            else
              let
                val pc = Array.sub (posCnt, v)
                val nc = Array.sub (negCnt, v)
              in
                if pc > maxOccPerPol orelse nc > maxOccPerPol orelse (pc = 0 andalso nc = 0) then
                  (true, false)
                else
                  let
                    val pList = filterActive (Array.sub (posOcc, v))
                    val nList = filterActive (Array.sub (negOcc, v))
                    val allClean =
                      List.all (fn cid => not (hasAssignedLit (#lits (DynArray.sub (clauseDb, cid))))) pList
                      andalso List.all (fn cid => not (hasAssignedLit (#lits (DynArray.sub (clauseDb, cid))))) nList
                  in
                    if not allClean orelse (List.null pList andalso List.null nList) then
                      (true, false)
                    else
                      let
                        val bound = List.length pList + List.length nList
                        fun genPairs ([], _, acc, cnt) = SOME (List.rev acc, cnt)
                          | genPairs (pCid :: ps, nListAll, acc, cnt) =
                              let
                                fun inner ([], acc2, cnt2) = SOME (acc2, cnt2)
                                  | inner (nCid :: ns, acc2, cnt2) =
                                      case resolvePair (v, pCid, nCid) of
                                        NONE => inner (ns, acc2, cnt2)
                                      | SOME rCodes =>
                                          if List.length rCodes > maxResolventLen orelse cnt2 + 1 > bound then
                                            NONE
                                          else
                                            inner (ns, (rCodes, pCid, nCid) :: acc2, cnt2 + 1)
                              in
                                case inner (nListAll, acc, cnt) of
                                  NONE => NONE
                                | SOME (acc2, cnt2) => genPairs (ps, nListAll, acc2, cnt2)
                              end
                      in
                        case genPairs (pList, nList, [], 0) of
                          NONE => (true, false)
                        | SOME (resolvents, cnt) =>
                            if !activeTotalClauses + cnt > #maxClauses lim then
                              (true, false)
                            else
                              let
                                (* Save positive clauses without v for model reconstruction. *)
                                val pCode = 2 * v
                                val posWithoutV =
                                  List.map
                                    (fn pCid =>
                                       List.filter (fn c => c <> pCode)
                                         (arrToList (#lits (DynArray.sub (clauseDb, pCid)))))
                                    pList

                                val unitResolvents : (int * int) list ref = ref ([] : (int * int) list)

                                fun addResolvents [] = true
                                  | addResolvents ((rCodes, pCid, nCid) :: rest) =
                                      let
                                        val pLrat = #lratId (DynArray.sub (clauseDb, pCid))
                                        val nLrat = #lratId (DynArray.sub (clauseDb, nCid))
                                        val newId = logAdd (rCodes, [pLrat, nLrat])
                                      in
                                        case rCodes of
                                          [] => false
                                        | [u] =>
                                            (unitResolvents := (u, newId) :: !unitResolvents;
                                             addResolvents rest)
                                        | _ =>
                                            let
                                              val newCid = addClauseRec (Array.fromList rCodes, newId, false, 0)
                                              (* Register new resolvent in occurrence tables for untouched vars. *)
                                              fun reg [] = ()
                                                | reg (c :: cs) =
                                                    let
                                                      val w = codeVar c
                                                    in
                                                      if codeIsPos c then
                                                        (Array.update (posCnt, w, Array.sub (posCnt, w) + 1);
                                                         if Array.sub (posCnt, w) <= maxOccPerPol then
                                                           Array.update (posOcc, w, newCid :: Array.sub (posOcc, w))
                                                         else ())
                                                      else
                                                        (Array.update (negCnt, w, Array.sub (negCnt, w) + 1);
                                                         if Array.sub (negCnt, w) <= maxOccPerPol then
                                                           Array.update (negOcc, w, newCid :: Array.sub (negOcc, w))
                                                         else ());
                                                      reg cs
                                                    end
                                              val () = reg rCodes
                                            in
                                              addResolvents rest
                                            end
                                      end

                                val okRes = addResolvents resolvents
                              in
                                if not okRes then
                                  (false, true)
                                else
                                  let
                                    val () = Array.update (eliminated, v, true)
                                    val () = reconStack := (v, posWithoutV) :: !reconStack
                                    val () = List.app deleteClause pList
                                    val () = List.app deleteClause nList
                                    fun applyUnits [] = true
                                      | applyUnits ((u, uid) :: us) =
                                          if enqueue (u, ~1, uid) then
                                            (case propagate () of
                                               SOME c2 =>
                                                 (ignore (logAdd ([], collectConflictLratHints ([], c2)));
                                                  false)
                                             | NONE => applyUnits us)
                                          else
                                            (ignore (logAdd ([], collectLratHints ([], [codeVar u], uid)));
                                             false)
                                  in
                                    (applyUnits (List.rev (!unitResolvents)), true)
                                  end
                              end
                      end
                  end
              end

          fun loop (v : int, elimCount : int) : bool =
            if v >= numVars orelse elimCount >= maxElimVars then true
            else
              let
                val (ok, didElim) = tryElimVar v
              in
                if not ok then false
                else loop (v + 1, if didElim then elimCount + 1 else elimCount)
              end
        in
          if loop (0, 0) then simplifyLevel0Clauses ()
          else false
        end

      fun runInprocessing () : bool =
        if not (simplifyLevel0Clauses ()) then false
        else if not (#inprocessing opts) then true
        else if not (runSubsumption ()) then false
        else if not (runProbing ()) then false
        else if not (runVivification ()) then false
        else if not (runBve ()) then false
        else true

      (* ---- Load Input Clauses ---- *)

      fun loadClauses (i : int) : bool =
        if i >= nCl then true
        else
          let
            val origId = i + 1
          in
            case dedupClauseCodes (Vector.sub (clauses, i)) of
              NONE => loadClauses (i + 1)
            | SOME (codes, hadDup) =>
                let
                  val lratId =
                    if hadDup then logAdd (codes, [origId])
                    else origId
                in
                  case codes of
                    [] =>
                      (ignore (logAdd ([], [lratId]));
                       false)
                  | [u] =>
                      if enqueue (u, ~1, lratId) then
                        loadClauses (i + 1)
                      else
                        (ignore (logAdd ([], collectLratHints ([], [codeVar u], lratId)));
                         false)
                  | _ =>
                      (ignore (addClauseRec (Array.fromList codes, lratId, false, 0));
                       loadClauses (i + 1))
                end
          end

      (* ---- Model Extraction with BVE Reconstruction ---- *)

      fun extractModel () : model =
        let
          val modelArr = Array.tabulate (numVars, fn v => Array.sub (assign, v) = 1)

          fun litTrueArr (c : int) : bool =
            let
              val b = Array.sub (modelArr, codeVar c)
            in
              if codeIsPos c then b else not b
            end

          fun clauseSatArr [] = false
            | clauseSatArr (c :: cs) = litTrueArr c orelse clauseSatArr cs

          fun replay [] = ()
            | replay ((v, posClausesWithoutV) :: rest) =
                let
                  val needTrue =
                    List.exists (fn cl => not (clauseSatArr cl)) posClausesWithoutV
                in
                  Array.update (modelArr, v, needTrue);
                  replay rest
                end

          val () = replay (!reconStack)

          fun build (v : int, acc : model) : model =
            if v < 0 then acc
            else build (v - 1, (v + 1, Array.sub (modelArr, v)) :: acc)
        in
          build (numVars - 1, [])
        end

      (* ---- Export Simplified CNF (for simplify) ---- *)

      fun exportSimplifiedCnf (isUnsat : bool) : cnf =
        if isUnsat then
          {numVars = numVars, clauses = Vector.fromList [Vector.fromList []]}
        else
          let
            val acc : clause list ref = ref ([] : clause list)
            (* Preserve non-eliminated level-0 forced unit literals. *)
            fun emitUnits i =
              if i >= !trailLen then ()
              else
                let
                  val c = Array.sub (trail, i)
                in
                  if not (Array.sub (eliminated, codeVar c)) then
                    acc := Vector.fromList [codeToLit c] :: !acc
                  else ();
                  emitUnits (i + 1)
                end
            val () = emitUnits 0
            val n = DynArray.length clauseDb
            fun emitClauses i =
              if i >= n then ()
              else
                let
                  val cr = DynArray.sub (clauseDb, i)
                in
                  if not (!(#deleted cr)) andalso not (#learnt cr) then
                    let
                      val lits = List.map codeToLit (arrToList (#lits cr))
                    in
                      acc := Vector.fromList lits :: !acc
                    end
                  else ();
                  emitClauses (i + 1)
                end
            val () = emitClauses 0
          in
            {numVars = numVars, clauses = Vector.fromList (List.rev (!acc))}
          end

      (* ---- Restart State ---- *)

      val restartIdx : int ref = ref 1
      val conflictsSinceRestart : int ref = ref 0
      val totalLbdSum : real ref = ref 0.0
      val lbdWinSize =
        case #restarts opts of
          GlucoseLbd {window, ...} => window
        | _ => 1
      val lbdQueue : int array = Array.array (lbdWinSize, 0)
      val lbdQueueSum : int ref = ref 0
      val lbdQueueCount : int ref = ref 0
      val lbdQueueIdx : int ref = ref 0

      fun recordLbdForRestart (lbdVal : int) : unit =
        (totalLbdSum := !totalLbdSum + Real.fromInt lbdVal;
         case #restarts opts of
           GlucoseLbd {window, ...} =>
             let
               val idx = !lbdQueueIdx
               val old = if !lbdQueueCount >= window then Array.sub (lbdQueue, idx) else 0
             in
               Array.update (lbdQueue, idx, lbdVal);
               lbdQueueSum := !lbdQueueSum - old + lbdVal;
               if !lbdQueueCount < window then lbdQueueCount := !lbdQueueCount + 1 else ();
               lbdQueueIdx := (idx + 1) mod window
             end
         | _ => ())

      fun resetLbdQueue () : unit =
        (lbdQueueSum := 0;
         lbdQueueCount := 0;
         lbdQueueIdx := 0)

      fun shouldRestart () : bool =
        case #restarts opts of
          Luby base => !conflictsSinceRestart >= base * luby (!restartIdx)
        | FixedInterval k => !conflictsSinceRestart >= k
        | GlucoseLbd {window, ratio} =>
            if !conflictsSinceRestart < window orelse !lbdQueueCount < window orelse !totalConflicts <= 0 then
              false
            else
              let
                val fastAvg = Real.fromInt (!lbdQueueSum) / Real.fromInt window
                val slowAvg = !totalLbdSum / Real.fromInt (!totalConflicts)
              in
                if ratio < 1.0 then ratio * fastAvg > slowAvg
                else fastAvg > ratio * slowAvg
              end

      fun pickBranchVar () : int option =
        case heapPopMax () of
          NONE => NONE
        | SOME v =>
            if Array.sub (assign, v) = 0 andalso not (Array.sub (eliminated, v)) then
              SOME v
            else
              pickBranchVar ()

      val nextInprocConflict : int ref = ref 2000

      (* ---- Main CDCL Search Loop ---- *)

      fun searchLoop () : engine_outcome =
        case propagate () of
          SOME conflCid =>
            if !decisionLevel = 0 then
              (ignore (logAdd ([], collectConflictLratHints ([], conflCid)));
               EngineUnsat (buildProof true, [], !totalConflicts, !totalDecisions))
            else
              let
                val () = totalConflicts := !totalConflicts + 1
              in
                if !totalConflicts > #maxConflicts lim then
                  EngineUnknown ("SatCore: maxConflicts limit reached", !totalConflicts, !totalDecisions)
                else
                  let
                    val (learntCodes, btLvl, lbdVal, hints) = analyze conflCid
                    val newId = logAdd (learntCodes, hints)
                    val () = cancelUntil btLvl
                    val clauseCapHit = ref false
                    val () =
                      case learntCodes of
                        [u] => ignore (enqueue (u, ~1, newId))
                      | u :: _ =>
                          let
                            val () =
                              if !activeLearnts >= !maxLearnts orelse !activeTotalClauses >= #maxClauses lim then
                                reduceClauseDb ()
                              else ()
                          in
                            if !activeTotalClauses >= #maxClauses lim then
                              clauseCapHit := true
                            else
                              let
                                val newCid = addClauseRec (Array.fromList learntCodes, newId, true, lbdVal)
                              in
                                ignore (enqueue (u, newCid, newId))
                              end
                          end
                      | [] => ()
                  in
                    if !clauseCapHit then
                      EngineUnknown ("SatCore: maxClauses limit reached", !totalConflicts, !totalDecisions)
                    else
                      let
                        val () = decayActivities ()
                        val () = decayClauseActivities ()
                        val () = conflictsSinceRestart := !conflictsSinceRestart + 1
                        val () = recordLbdForRestart lbdVal
                        val inprocOk = ref true
                        val () =
                          if shouldRestart () then
                            (cancelUntil 0;
                             conflictsSinceRestart := 0;
                             restartIdx := !restartIdx + 1;
                             resetLbdQueue ();
                             if #inprocessing opts andalso not hasAssumps
                                andalso !totalConflicts >= !nextInprocConflict then
                               (nextInprocConflict := !totalConflicts + 2000;
                                inprocOk := runInprocessing ())
                             else ())
                          else ()
                      in
                        if not (!inprocOk) then
                          EngineUnsat (buildProof true, [], !totalConflicts, !totalDecisions)
                        else
                          searchLoop ()
                      end
                  end
              end
        | NONE =>
            let
              (* Decide remaining assumptions first before VSIDS branching. *)
              fun decideAssumptions () =
                if !decisionLevel >= numAssumps then NONE
                else
                  let
                    val curLvl = !decisionLevel
                    val ac = Vector.sub (assumpVec, curLvl)
                    val v = litVal ac
                  in
                    if v = 1 then
                      (* Already satisfied; push empty decision level. *)
                      (Array.update (trailLim, curLvl, !trailLen);
                       decisionLevel := curLvl + 1;
                       decideAssumptions ())
                    else if v = ~1 then
                      (* Conflict with assumption! Extract UNSAT core. *)
                      let
                        val core = analyzeFinal ac
                      in
                        SOME (EngineUnsat (NoProof, core, !totalConflicts, !totalDecisions))
                      end
                    else
                      (Array.update (trailLim, curLvl, !trailLen);
                       decisionLevel := curLvl + 1;
                       ignore (enqueue (ac, ~1, ~1));
                       NONE)
                  end
            in
              if !decisionLevel < numAssumps then
                (case decideAssumptions () of
                   SOME res => res
                 | NONE =>
                     if !qhead < !trailLen then searchLoop ()
                     else
                       (* All remaining assumptions were already true; pick branch var. *)
                       searchLoop ())
              else
                (case pickBranchVar () of
                   NONE =>
                     EngineSat (extractModel (), !totalConflicts, !totalDecisions, !totalPropagations)
                 | SOME v =>
                     let
                       val () = totalDecisions := !totalDecisions + 1
                     in
                       if !totalDecisions > #maxDecisions lim then
                         EngineUnknown ("SatCore: maxDecisions limit reached", !totalConflicts, !totalDecisions)
                       else
                         let
                           val curLvl = !decisionLevel
                           val () = Array.update (trailLim, curLvl, !trailLen)
                           val () = decisionLevel := curLvl + 1
                           val litCode =
                             if phaseSaving andalso Array.sub (savedPhase, v) > 0 then 2 * v
                             else 2 * v + 1
                           val _ = enqueue (litCode, ~1, ~1)
                         in
                           searchLoop ()
                         end
                     end)
            end
    in
      if not (loadClauses 0) then
        if simplifyOnly then EngineSimplified (exportSimplifiedCnf true)
        else EngineUnsat (buildProof true, [], 0, 0)
      else
        (case propagate () of
           SOME conflCid =>
             (ignore (logAdd ([], collectConflictLratHints ([], conflCid)));
              if simplifyOnly then EngineSimplified (exportSimplifiedCnf true)
              else EngineUnsat (buildProof true, [], 0, 0))
         | NONE =>
             if not (runInprocessing ()) then
               if simplifyOnly then EngineSimplified (exportSimplifiedCnf true)
               else EngineUnsat (buildProof true, [], 0, 0)
             else if simplifyOnly then
               EngineSimplified (exportSimplifiedCnf false)
             else
               (initHeap 0;
                searchLoop ()))
    end

  (* ---- Public Solve & Simplify Entry Points ---- *)

  fun solveWithAssumptions (assumptions : lit list, st : t) : result =
    let
      val clauses = Vector.fromList (List.rev (#clausesRev st))
    in
      case runEngine (#options st, #numVars st, clauses, assumptions, false) of
        EngineSat (m, c, d, p) =>
          Sat {model = m, conflicts = c, decisions = d, propagations = p}
      | EngineUnsat (pf, core, c, d) =>
          Unsat {proof = pf, core = core, conflicts = c, decisions = d}
      | EngineUnknown (r, c, d) =>
          Unknown {reason = r, conflicts = c, decisions = d}
      | EngineSimplified _ =>
          Unknown {reason = "SatCore: internal state mismatch", conflicts = 0, decisions = 0}
    end

  fun solve (opts : options) (cnf0 : cnf) : result =
    let
      val st = fromCnf opts cnf0
    in
      solveWithAssumptions ([], st)
    end

  fun simplify (opts : options) (cnf0 : cnf) : cnf =
    let
      val () = validateOptions opts
      val () = validateCnf (#limits opts) cnf0
    in
      case runEngine (opts, #numVars cnf0, #clauses cnf0, [], true) of
        EngineSimplified out => out
      | _ => cnf0
    end

  (* ---- Independent Model Verifier ---- *)

  fun verifyModel ({numVars, clauses} : cnf, m : model) : bool =
    if numVars < 0 then
      false
    else
      let
        val nCl = Vector.length clauses
        fun checkValidCnf i =
          if i >= nCl then true
          else
            let
              val cl = Vector.sub (clauses, i)
              val len = Vector.length cl
              fun checkCl j =
                if j >= len then true
                else isValidLit (numVars, Vector.sub (cl, j)) andalso checkCl (j + 1)
            in
              checkCl 0 andalso checkValidCnf (i + 1)
            end
      in
        if not (checkValidCnf 0) then
          false
        else
          let
            val assign = Array.array (numVars, 0)
            fun loadModel [] = true
              | loadModel ((v, b) :: rest) =
                  if v < 1 orelse v > numVars then false
                  else
                    let
                      val want = if b then 1 else ~1
                      val cur = Array.sub (assign, v - 1)
                    in
                      if cur <> 0 andalso cur <> want then false
                      else (Array.update (assign, v - 1, want); loadModel rest)
                    end
            fun litTrue (l : lit) : bool =
              if l > 0 then Array.sub (assign, l - 1) = 1
              else Array.sub (assign, ~l - 1) = ~1
            fun clauseSat (cl : clause, j : int, len : int) : bool =
              if j >= len then false
              else if litTrue (Vector.sub (cl, j)) then true
              else clauseSat (cl, j + 1, len)
            fun allSat i =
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
      end

  (* ---- Bounded DIMACS CNF Parser & Canonical Formatter ---- *)

  fun parseDimacs (lim : limits) (text : string) : cnf =
    let
      val () = validateLimits lim
      val len = String.size text
      val () =
        if IntInf.> (IntInf.fromInt len, #maxBytes lim) then
          SatError.fail (SatError.LimitExceeded, "SatCore.parseDimacs: input exceeds maxBytes")
        else ()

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
                else if c = #"c" then skipBlanksAndComments (skipLine (j + 1))
                else j
              end
          end

      fun parseBoundedNat (i : int, cap : int, label : string) : int * int =
        if i >= len orelse not (isDigit (String.sub (text, i))) then
          SatError.fail (SatError.CodecError, "SatCore.parseDimacs: expected non-negative integer for " ^ label)
        else
          let
            fun loop (k : int, acc : int) : int * int =
              if k < len andalso isDigit (String.sub (text, k)) then
                let
                  val d = Char.ord (String.sub (text, k)) - Char.ord #"0"
                in
                  if d > cap orelse acc > (cap - d) div 10 then
                    SatError.fail (SatError.LimitExceeded, "SatCore.parseDimacs: " ^ label ^ " exceeds limit")
                  else
                    loop (k + 1, acc * 10 + d)
                end
              else
                (acc, k)
          in
            loop (i, 0)
          end

      val h0 = skipBlanksAndComments 0
      val () =
        if h0 >= len orelse String.sub (text, h0) <> #"p" then
          SatError.fail (SatError.CodecError, "SatCore.parseDimacs: missing 'p cnf' header")
        else ()
      val h1 = h0 + 1
      val () =
        if h1 >= len orelse not (isHorizWs (String.sub (text, h1))) then
          SatError.fail (SatError.CodecError, "SatCore.parseDimacs: malformed header after 'p'")
        else ()
      val h2 = skipHorizWs h1
      val () =
        if h2 + 3 > len orelse String.substring (text, h2, 3) <> "cnf" then
          SatError.fail (SatError.CodecError, "SatCore.parseDimacs: header format must be 'cnf'")
        else ()
      val h3 = h2 + 3
      val () =
        if h3 >= len orelse not (isHorizWs (String.sub (text, h3))) then
          SatError.fail (SatError.CodecError, "SatCore.parseDimacs: expected whitespace after 'cnf'")
        else ()
      val h4 = skipHorizWs h3
      val (numVars, h5) = parseBoundedNat (h4, #maxVars lim, "numVars")
      val () =
        if h5 >= len orelse not (isHorizWs (String.sub (text, h5))) then
          SatError.fail (SatError.CodecError, "SatCore.parseDimacs: expected whitespace after numVars")
        else ()
      val h6 = skipHorizWs h5
      val (numClauses, h7) = parseBoundedNat (h6, #maxClauses lim, "numClauses")
      val h8 = skipHorizWs h7
      val bodyStart =
        if h8 >= len then len
        else if String.sub (text, h8) = #"\n" then h8 + 1
        else SatError.fail (SatError.CodecError, "SatCore.parseDimacs: unexpected trailing tokens on header line")

      fun parseLitToken (i : int) : int * int =
        let
          val c = String.sub (text, i)
          val (neg, startIdx) =
            if c = #"-" then (true, i + 1)
            else if isDigit c then (false, i)
            else SatError.fail (SatError.CodecError, "SatCore.parseDimacs: unexpected character in clause section")
          val () =
            if startIdx >= len orelse not (isDigit (String.sub (text, startIdx))) then
              SatError.fail (SatError.CodecError, "SatCore.parseDimacs: expected digits in literal")
            else ()
          fun digits (k : int, acc : int) : int * int =
            if k < len andalso isDigit (String.sub (text, k)) then
              let
                val d = Char.ord (String.sub (text, k)) - Char.ord #"0"
              in
                if d > numVars orelse acc > (numVars - d) div 10 then
                  SatError.fail (SatError.InvalidLiteral, "SatCore.parseDimacs: literal variable exceeds numVars")
                else
                  digits (k + 1, acc * 10 + d)
              end
            else
              (acc, k)
          val (mag, afterIdx) = digits (startIdx, 0)
        in
          if afterIdx < len andalso not (isWs (String.sub (text, afterIdx))) then
            SatError.fail (SatError.CodecError, "SatCore.parseDimacs: malformed literal token")
          else if neg andalso mag = 0 then
            SatError.fail (SatError.InvalidLiteral, "SatCore.parseDimacs: '-0' is not a valid literal")
          else
            (if neg then ~mag else mag, afterIdx)
        end

      val maxLits = #maxTotalLits lim

      fun parseBody (i : int, atLineStart : bool, curClause : lit list,
                     clausesRev : clause list, clCount : int, totalLits : int) : clause list * int =
        if i >= len then
          (case curClause of
             [] => (clausesRev, clCount)
           | _ => SatError.fail (SatError.CodecError, "SatCore.parseDimacs: unterminated clause at EOF"))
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
               | _ => SatError.fail (SatError.CodecError, "SatCore.parseDimacs: unterminated clause before '%'"))
            else
              let
                val (litVal, nextI) = parseLitToken i
              in
                if litVal = 0 then
                  let
                    val nextCount = clCount + 1
                  in
                    if nextCount > numClauses then
                      SatError.fail (SatError.CodecError, "SatCore.parseDimacs: more clauses than declared in header")
                    else
                      parseBody (nextI, false, [],
                                 Vector.fromList (List.rev curClause) :: clausesRev,
                                 nextCount, totalLits)
                  end
                else
                  let
                    val nextLits = totalLits + 1
                  in
                    if nextLits > maxLits then
                      SatError.fail (SatError.LimitExceeded, "SatCore.parseDimacs: total literal count exceeds maxTotalLits")
                    else
                      parseBody (nextI, false, litVal :: curClause, clausesRev, clCount, nextLits)
                  end
              end
          end

      val (clausesRev, clCount) = parseBody (bodyStart, true, [], [], 0, 0)
    in
      if clCount <> numClauses then
        SatError.fail (SatError.CodecError, "SatCore.parseDimacs: clause count does not match header")
      else
        {numVars = numVars, clauses = Vector.fromList (List.rev clausesRev)}
    end

  fun formatDimacs ({numVars, clauses} : cnf) : string =
    let
      val () =
        if numVars < 0 then
          SatError.fail (SatError.InvalidFormula, "SatCore.formatDimacs: numVars must be non-negative")
        else ()
      val nCl = Vector.length clauses
      val buf = CharBuf.new (Int.max (64, nCl * 12))
      fun fmtLit (l : lit) : string =
        if not (isValidLit (numVars, l)) then
          SatError.fail (SatError.InvalidLiteral, "SatCore.formatDimacs: literal out of range")
        else if l < 0 then
          "-" ^ Int.toString (~l)
        else
          Int.toString l
      val () =
        (CharBuf.pushString (buf, "p cnf ");
         CharBuf.pushString (buf, Int.toString numVars);
         CharBuf.pushChar (buf, #" ");
         CharBuf.pushString (buf, Int.toString nCl);
         CharBuf.pushChar (buf, #"\n"))
      fun addClause i =
        if i >= nCl then ()
        else
          let
            val cl = Vector.sub (clauses, i)
            val m = Vector.length cl
            fun addLits j =
              if j >= m then CharBuf.pushString (buf, "0\n")
              else
                (CharBuf.pushString (buf, fmtLit (Vector.sub (cl, j)));
                 CharBuf.pushChar (buf, #" ");
                 addLits (j + 1))
          in
            addLits 0;
            addClause (i + 1)
          end
      val () = addClause 0
    in
      CharBuf.toString buf
    end
end
