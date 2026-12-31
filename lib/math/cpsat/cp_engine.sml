(* Internal Lazy-Clause-Generation (LCG) hybrid CP+CDCL solver engine.

   Maintains an undoable exact IntInf integer trail with lazily allocated
   order-encoding SAT bound literals `[x >= k]` / `[x <= k - 1]`, monotone
   chain implications, 2-watched-literals unit propagation, 1-UIP conflict
   learning with LBD and EVSIDS, Luby restarts, phase saving, solution hints,
   DecisionStrategy branching, half-reified propagators, LP relaxation cuts
   via `CpLpCuts`, assumption-based UNSAT core extraction, and solution
   enumeration.

   Private module of `lib/math/cpsat` (not exported). *)
structure CpEngine =
struct
  structure M = CpModel
  structure E = CpSatError
  structure L = CpSatLimits

  val zero : IntInf.int = IntInf.fromInt 0
  val one : IntInf.int = IntInf.fromInt 1
  val negOne : IntInf.int = IntInf.fromInt ~1
  val two : IntInf.int = IntInf.fromInt 2
  val boolDom : FdDomain.t = FdDomain.interval (FdDomain.Finite zero, FdDomain.Finite one)

  structure InfOrd : ORD_KEY =
  struct
    type ord_key = IntInf.int
    val compare = IntInf.compare
  end
  structure InfMap = OrdMapFn (InfOrd)
  structure InfSet = OrdSetFn (InfOrd)

  structure PairInfOrd : ORD_KEY =
  struct
    type ord_key = IntInf.int * IntInf.int
    fun compare ((a1, b1), (a2, b2)) =
      case IntInf.compare (a1, a2) of
        EQUAL => IntInf.compare (b1, b2)
      | ord => ord
  end
  structure PairInfMap = OrdMapFn (PairInfOrd)

  datatype search_branching =
      AutomaticSearch
    | FixedSearch
    | PortfolioSearch

  datatype callback_action =
      Continue
    | Stop

  datatype solve_status =
      StatusUnknown
    | StatusFeasible
    | StatusInfeasible
    | StatusOptimal

  type engine_options = {
    useLp : bool,
    useCuts : bool,
    maxCutRounds : int,
    searchBranching : search_branching,
    enumerateAllSolutions : bool,
    maxSolutions : int option,
    fillTightenedDomains : bool,
    randomSeed : Word64.word,
    limits : CpSatLimits.t
  }

  type engine_stats = {
    numIntegers : IntInf.int,
    numBooleans : IntInf.int,
    numFixedBooleans : IntInf.int,
    numConflicts : IntInf.int,
    numBranches : IntInf.int,
    numBinaryPropagations : IntInf.int,
    numIntegerPropagations : IntInf.int,
    numRestarts : IntInf.int,
    numLpIterations : IntInf.int,
    numCutsAdded : int
  }

  type engine_result = {
    status : solve_status,
    solution : IntInf.int vector,
    additionalSolutions : IntInf.int vector vector,
    tightenedDomains : FdDomain.t vector,
    sufficientAssumptions : M.lit vector,
    bestInnerObj : IntInf.int option,
    bestInnerBound : IntInf.int option,
    solutionInfo : string,
    stats : engine_stats
  }

  datatype lit_ref =
      ConstTrue
    | ConstFalse
    | Lit of int (* 1-based signed SAT literal *)

  (* Exact bound condition captured at propagation time: (intVar, isLower, threshold). *)
  type bound_cond = int * bool * IntInf.int

  datatype reason =
      NoReason
    | ReasonClause of int
    | ReasonFixed of int list               (* antecedent FALSE SAT literals *)
    | ReasonBounds of int list * bound_cond list
      (* (antecedent FALSE SAT literals, required integer bounds that held at propagation) *)
    | ReasonImpliedBy of int                (* true literal on main trail at same level *)

  type clause_rec = {
    lits : int array,
    learnt : bool,
    lbd : int
  }

  datatype sat_var_kind =
      AuxBool
    | BoundGe of int * IntInf.int (* SAT var represents [intVar >= threshold] *)

  datatype prop_kind =
      PropAmo of int list * int list
    | PropXor of int list * int list
    | PropLinLeq of {enfs : int list, vars : int vector, coeffs : IntInf.int vector, rhs : IntInf.int}
    | PropLinDomain of {enfs : int list, vars : int vector, coeffs : IntInf.int vector, domain : FdDomain.t}
    | PropObjUpper of {vars : int vector, coeffs : IntInf.int vector, cutoff : IntInf.int option ref}
    | PropIntProd of {enfs : int list, t : int, x : int, y : int}
    | PropIntDiv of {enfs : int list, t : int, a : int, b : int}
    | PropIntMod of {enfs : int list, t : int, a : int, b : int}
    | PropLinMax of {enfs : int list, t : int, xs : int vector}
    | PropAllDiff of {enfs : int list, xs : int vector}
    | PropElement of {enfs : int list, idx : int, tgt : int, xs : int vector}
    | PropTable of {enfs : int list, xs : int vector, tuples : IntInf.int vector vector, negated : bool}
    | PropInverse of {enfs : int list, direct : int vector, inverse : int vector}
    | PropAutomaton of {
        enfs : int list,
        startingState : IntInf.int,
        finalSet : InfSet.set,
        transMap : IntInf.int PairInfMap.map,
        xs : int vector
      }
    | PropNoOverlap of {
        enfs : int list,
        ivs : {ivEnf : int list, start : int, size : int, endV : int} vector
      }
    | PropNoOverlap2D of {
        enfs : int list,
        boxes : {
          xEnf : int list, sx : int, ex : int,
          yEnf : int list, sy : int, ey : int
        } vector
      }
    | PropCumulative of {
        enfs : int list,
        cap : int,
        tasks : {ivEnf : int list, start : int, size : int, demand : int} vector
      }
    | PropReservoir of {
        enfs : int list,
        minLevel : IntInf.int,
        maxLevel : IntInf.int,
        times : int vector,
        changes : int vector,
        actives : int option vector
      }
    | PropCircuit of {
        enfs : int list,
        tails : int vector,
        heads : int vector,
        lits : lit_ref vector
      }
    | PropRoutes of {
        enfs : int list,
        tails : int vector,
        heads : int vector,
        lits : lit_ref vector
      }

  fun satVar (l : int) : int = if l >= 0 then l else ~l

  fun boundFinite (b : FdDomain.bound) : IntInf.int =
    case b of
      FdDomain.Finite x => x
    | _ => zero

  fun ceilDiv (a : IntInf.int, b : IntInf.int) : IntInf.int =
    (* Exact ceil(a / b) for b > 0 *)
    IntInf.~ (IntInf.div (IntInf.~ a, b))

  (* Snap k upward to smallest value >= k in dom, or NONE if k > max(dom). *)
  fun snapUp (dom : FdDomain.t, k : IntInf.int) : IntInf.int option =
    let
      fun scan [] = NONE
        | scan ((FdDomain.Finite lo, FdDomain.Finite hi) :: rest) =
            if IntInf.<= (k, lo) then SOME lo
            else if IntInf.<= (k, hi) then SOME k
            else scan rest
        | scan (_ :: rest) = scan rest
    in
      scan (FdDomain.intervals dom)
    end

  (* Snap k downward to largest value <= k in dom, or NONE if k < min(dom). *)
  fun snapDown (dom : FdDomain.t, k : IntInf.int) : IntInf.int option =
    let
      fun scan ([], best) = best
        | scan ((FdDomain.Finite lo, FdDomain.Finite hi) :: rest, best) =
            if IntInf.< (k, lo) then best
            else if IntInf.<= (k, hi) then SOME k
            else scan (rest, SOME hi)
        | scan (_ :: rest, best) = scan (rest, best)
    in
      scan (FdDomain.intervals dom, NONE)
    end

  fun luby (i : int) : int =
    let
      fun findK (k, p) =
        if p - 1 = i then (true, k)
        else if p - 1 > i then (false, k - 1)
        else findK (k + 1, p * 2)
      val (exact, k) = findK (1, 2)
    in
      if exact then
        let fun pow2 0 = 1 | pow2 n = 2 * pow2 (n - 1)
        in pow2 (k - 1) end
      else
        let fun pow2 0 = 1 | pow2 n = 2 * pow2 (n - 1)
        in luby (i - (pow2 k - 1)) end
    end

  fun rectsOverlap (x1, X1, y1, Y1, x2, X2, y2, Y2) : bool =
    let
      val ix =
        if x1 = X1 andalso x2 = X2 then false
        else if x1 = X1 then IntInf.< (x2, x1) andalso IntInf.< (x1, X2)
        else if x2 = X2 then IntInf.< (x1, x2) andalso IntInf.< (x2, X1)
        else IntInf.< (IntInf.max (x1, x2), IntInf.min (X1, X2))
      val iy =
        if y1 = Y1 andalso y2 = Y2 then false
        else if y1 = Y1 then IntInf.< (y2, y1) andalso IntInf.< (y1, Y2)
        else if y2 = Y2 then IntInf.< (y1, y2) andalso IntInf.< (y2, Y1)
        else IntInf.< (IntInf.max (y1, y2), IntInf.min (Y1, Y2))
    in
      ix andalso iy
    end

  (* Compute integer objective scaling for FloatObjective using exact LCM when small. *)
  fun scaleFloatObjective (vars : M.var_id vector, coeffs : real vector, maximize : bool)
      : IntInf.int vector * IntInf.int =
    let
      val k = Vector.length vars
      val rats =
        Vector.tabulate (k, fn i =>
          let
            val c0 = Vector.sub (coeffs, i)
            val c = if maximize then ~c0 else c0
          in
            Option.getOpt (Rational.rationalize (c, 1.0e~9), Rational.zero)
          end)
      val maxDen = IntInf.fromInt 100000000
      val lcmDen =
        Vector.foldl (fn (r, acc) =>
          if IntInf.> (acc, maxDen) then acc
          else Rational.lcm (acc, Rational.den r)) one rats
    in
      if IntInf.<= (lcmDen, maxDen) andalso IntInf.> (lcmDen, zero) then
        (Vector.tabulate (k, fn i =>
           let val r = Vector.sub (rats, i)
           in IntInf.* (Rational.num r, IntInf.quot (lcmDen, Rational.den r)) end),
         lcmDen)
      else
        let
          val scale = IntInf.fromInt 1000000
          val scaleR = 1000000.0
        in
          (Vector.tabulate (k, fn i =>
             let
               val c0 = Vector.sub (coeffs, i)
               val c = if maximize then ~c0 else c0
             in
               IntInf.fromLarge (Real.toLargeInt IEEEReal.TO_NEAREST (c * scaleR))
               handle Overflow => zero | Domain => zero
             end),
           scale)
        end
    end

  (* ---- Main Engine Entry Point ---- *)

  fun solveEngine (opts : engine_options)
                  (onSolution : (IntInf.int vector -> callback_action) option)
                  (model : M.t) : engine_result =
    let
      val lim = #limits opts
      val view = M.inspect model
      val origVars = #variables view
      val origNv = Vector.length origVars
      val origCons = #constraints view

      (* Integer variable dynamic arrays (0 .. origNv-1 are model vars; >= origNv are aux expr vars) *)
      val intInitDom = DynArray.new (Int.max (16, origNv * 2), boolDom)
      val intInitLb = DynArray.new (Int.max (16, origNv * 2), zero)
      val intInitUb = DynArray.new (Int.max (16, origNv * 2), zero)
      val intLb = DynArray.new (Int.max (16, origNv * 2), zero)
      val intUb = DynArray.new (Int.max (16, origNv * 2), zero)
      (* Each history list has head = current active bound: (boundVal, level, trailPos, trailLit) *)
      val intLbHist = DynArray.new (Int.max (16, origNv * 2), [] : (IntInf.int * int * int * int) list)
      val intUbHist = DynArray.new (Int.max (16, origNv * 2), [] : (IntInf.int * int * int * int) list)
      val intGeLits = DynArray.new (Int.max (16, origNv * 2), InfMap.empty : int InfMap.map)
      val intPropWatch = DynArray.new (Int.max (16, origNv * 2), [] : int list)

      fun addIntVarRaw (dom : FdDomain.t) : int =
        let
          val id = DynArray.length intInitDom
          val lo = boundFinite (FdDomain.min dom)
          val hi = boundFinite (FdDomain.max dom)
        in
          DynArray.push (intInitDom, dom);
          DynArray.push (intInitLb, lo);
          DynArray.push (intInitUb, hi);
          DynArray.push (intLb, lo);
          DynArray.push (intUb, hi);
          DynArray.push (intLbHist, [(lo, 0, ~1, 0)]);
          DynArray.push (intUbHist, [(hi, 0, ~1, 0)]);
          DynArray.push (intGeLits, InfMap.empty);
          DynArray.push (intPropWatch, []);
          id
        end

      val () = Vector.app (fn iv => ignore (addIntVarRaw (#domain iv))) origVars

      (* SAT solver state (1-based SAT vars; index 0 unused) *)
      val satVal = DynArray.new (64, 0)       (* 0 = unassigned, 1 = true, ~1 = false *)
      val satLvl = DynArray.new (64, ~1)
      val satPos = DynArray.new (64, ~1)      (* >= 0 on main trail, ~1 for relaxed implied literal *)
      val satReason = DynArray.new (64, NoReason)
      val satKind = DynArray.new (64, AuxBool)
      val satPhase = DynArray.new (64, false)
      val satAct = DynArray.new (64, 0.0)
      val satPosWatch = DynArray.new (64, [] : int list) (* clauses watching +sv *)
      val satNegWatch = DynArray.new (64, [] : int list) (* clauses watching ~sv *)
      val satPropWatch = DynArray.new (64, [] : int list) (* propagators watching sv *)

      (* Reserve slot 0 *)
      val () =
        (DynArray.push (satVal, 0);
         DynArray.push (satLvl, ~1);
         DynArray.push (satPos, ~1);
         DynArray.push (satReason, NoReason);
         DynArray.push (satKind, AuxBool);
         DynArray.push (satPhase, false);
         DynArray.push (satAct, 0.0);
         DynArray.push (satPosWatch, []);
         DynArray.push (satNegWatch, []);
         DynArray.push (satPropWatch, []))

      val clauseDb = DynArray.new (128, {lits = Array.fromList [], learnt = false, lbd = 0} : clause_rec)
      val propDb = DynArray.new (64, PropAmo ([], []))
      val propInQ = DynArray.new (64, false)
      val propQueue = ref (Queue.empty : int Queue.t)

      (* Main trail, decision-level boundaries, integer undo stack, and relaxed-literal undo stack *)
      val trail = DynArray.new (128, 0)
      val trailLim = DynArray.new (32, 0) (* trail length at start of each level >= 1 *)
      val intTrail = DynArray.new (128, (0, true) : int * bool) (* (intVar, isLower) *)
      val intTrailLim = DynArray.new (32, 0)
      val extraUndoByLvl = DynArray.new (32, [] : int list)
      val () = DynArray.push (extraUndoByLvl, []) (* level 0 *)
      val qhead = ref 0
      val rootUnsat = ref false

      (* Stats & limits *)
      val statConflicts = ref 0
      val statBranches = ref 0
      val statBinProps = ref 0
      val statIntProps = ref 0
      val statRestarts = ref 0
      val statLpIters = ref 0
      val statCutsAdded = ref 0
      val varInc = ref 1.0
      val rng = ref (Random.fromSeed (#randomSeed opts))
      val lpPrimalRef = ref (NONE : RealVector.vector option)

      fun curLevel () : int = DynArray.length trailLim

      fun litValue (l : int) : int =
        let val v = DynArray.sub (satVal, satVar l)
        in if l > 0 then v else ~v end

      fun watchListGet (l : int) : int list =
        if l > 0 then DynArray.sub (satPosWatch, l)
        else DynArray.sub (satNegWatch, ~l)

      fun watchListSet (l : int, ws : int list) : unit =
        if l > 0 then DynArray.update (satPosWatch, l, ws)
        else DynArray.update (satNegWatch, ~l, ws)

      fun addWatch (l : int, cid : int) : unit =
        watchListSet (l, cid :: watchListGet l)

      fun enqueueProp (pid : int) : unit =
        if not (DynArray.sub (propInQ, pid)) then
          (DynArray.update (propInQ, pid, true);
           propQueue := Queue.enqueue (!propQueue, pid))
        else ()

      fun wakeIntVar (v : int) : unit =
        List.app enqueueProp (DynArray.sub (intPropWatch, v))

      fun wakeSatVar (sv : int) : unit =
        List.app enqueueProp (DynArray.sub (satPropWatch, sv))

      fun newSatVar (kind : sat_var_kind) : int =
        let
          val sv = DynArray.length satVal
        in
          if sv > #maxBoolLiterals lim then
            E.fail (E.LimitExceeded,
              "SAT literal count exceeds maxBoolLiterals " ^ Int.toString (#maxBoolLiterals lim))
          else
            (DynArray.push (satVal, 0);
             DynArray.push (satLvl, ~1);
             DynArray.push (satPos, ~1);
             DynArray.push (satReason, NoReason);
             DynArray.push (satKind, kind);
             DynArray.push (satPhase, false);
             DynArray.push (satAct, 0.0);
             DynArray.push (satPosWatch, []);
             DynArray.push (satNegWatch, []);
             DynArray.push (satPropWatch, []);
             sv)
        end

      fun ensureExtraUndoLvl (dl : int) : unit =
        while DynArray.length extraUndoByLvl <= dl do
          DynArray.push (extraUndoByLvl, [])

      fun recordExtraUndo (dl : int, sv : int) : unit =
        (ensureExtraUndoLvl dl;
         DynArray.update (extraUndoByLvl, dl, sv :: DynArray.sub (extraUndoByLvl, dl)))

      (* Add a clause to clauseDb (for static clauses / monotone chains / learned clauses).
         Assumes len >= 2 and lits[0], lits[1] are the watched literals. *)
      fun addClauseRaw (lits : int list, learnt : bool, lbd : int) : int =
        let
          val arr = Array.fromList lits
          val cid = DynArray.length clauseDb
        in
          DynArray.push (clauseDb, {lits = arr, learnt = learnt, lbd = lbd});
          addWatch (~(Array.sub (arr, 0)), cid);
          addWatch (~(Array.sub (arr, 1)), cid);
          cid
        end

      (* Find earliest history entry (bVal, dl, bPos, bLit) with bound satisfying threshold
         and bPos < maxPos. *)
      fun findHistLb (v : int, need : IntInf.int, maxPos : int)
          : (IntInf.int * int * int * int) =
        let
          val hist = DynArray.sub (intLbHist, v)
          (* hist is newest-first; walk from newest to oldest keeping the earliest valid entry *)
          fun walk ([], best) = best
            | walk ((e as (bVal, _, bPos, _)) :: rest, best) =
                if bPos < maxPos andalso IntInf.>= (bVal, need) then walk (rest, e)
                else if bPos >= maxPos then walk (rest, best)
                else best
        in
          walk (hist, (DynArray.sub (intInitLb, v), 0, ~1, 0))
        end

      fun findHistUb (v : int, need : IntInf.int, maxPos : int)
          : (IntInf.int * int * int * int) =
        let
          val hist = DynArray.sub (intUbHist, v)
          fun walk ([], best) = best
            | walk ((e as (bVal, _, bPos, _)) :: rest, best) =
                if bPos < maxPos andalso IntInf.<= (bVal, need) then walk (rest, e)
                else if bPos >= maxPos then walk (rest, best)
                else best
        in
          walk (hist, (DynArray.sub (intInitUb, v), 0, ~1, 0))
        end

      (* Lazily obtain SAT literal for [v >= k], linking monotone chain and syncing value! *)
      fun getGeLit (v : int, k : IntInf.int) : lit_ref =
        let
          val initLo = DynArray.sub (intInitLb, v)
          val initHi = DynArray.sub (intInitUb, v)
        in
          if IntInf.<= (k, initLo) then ConstTrue
          else if IntInf.> (k, initHi) then ConstFalse
          else
            let val mp = DynArray.sub (intGeLits, v)
            in
              case InfMap.find (mp, k) of
                SOME sv => Lit sv
              | NONE =>
                  let
                    val sv = newSatVar (BoundGe (v, k))
                    val mp' = InfMap.insert (mp, k, sv)
                    val () = DynArray.update (intGeLits, v, mp')
                    (* Link immediate predecessor kPrev < k: [v >= k] => [v >= kPrev] *)
                    val prevOpt = InfMap.lastWhere (fn key => IntInf.< (key, k)) mp
                    val () =
                      case prevOpt of
                        NONE => ()
                      | SOME kPrev =>
                          let val svPrev = InfMap.lookup (mp, kPrev)
                          in ignore (addClauseRaw ([~sv, svPrev], false, 2)) end
                    (* Link immediate successor kNext > k: [v >= kNext] => [v >= k] *)
                    val nextOpt = InfMap.firstNot (fn key => IntInf.<= (key, k)) mp
                    val () =
                      case nextOpt of
                        NONE => ()
                      | SOME kNext =>
                          let val svNext = InfMap.lookup (mp, kNext)
                          in ignore (addClauseRaw ([~svNext, sv], false, 2)) end
                    (* Sync current truth value from integer trail via relaxed-literal mechanism *)
                    val curLo = DynArray.sub (intLb, v)
                    val curHi = DynArray.sub (intUb, v)
                    val () =
                      if IntInf.<= (k, curLo) then
                        let
                          val (_, dl, _, bLit) = findHistLb (v, k, DynArray.length trail + 1)
                        in
                          DynArray.update (satVal, sv, 1);
                          DynArray.update (satLvl, sv, dl);
                          DynArray.update (satPos, sv, ~1);
                          DynArray.update (satReason, sv, if dl = 0 then NoReason else ReasonImpliedBy bLit);
                          if dl > 0 then recordExtraUndo (dl, sv) else ()
                        end
                      else if IntInf.> (k, curHi) then
                        let
                          val (_, dl, _, bLit) = findHistUb (v, IntInf.- (k, one), DynArray.length trail + 1)
                        in
                          DynArray.update (satVal, sv, ~1);
                          DynArray.update (satLvl, sv, dl);
                          DynArray.update (satPos, sv, ~1);
                          DynArray.update (satReason, sv, if dl = 0 then NoReason else ReasonImpliedBy bLit);
                          if dl > 0 then recordExtraUndo (dl, sv) else ()
                        end
                      else ()
                  in
                    Lit sv
                  end
            end
        end

      fun getLeLit (v : int, k : IntInf.int) : lit_ref =
        case getGeLit (v, IntInf.+ (k, one)) of
          ConstTrue => ConstFalse
        | ConstFalse => ConstTrue
        | Lit sv => Lit (~sv)

      (* Convert CpModel boolean literal to lit_ref *)
      fun modelLitRef (l : M.lit) : lit_ref =
        let
          val v = M.litVar l
          val ge1 = getGeLit (v, one)
        in
          if l >= 0 then ge1
          else
            case ge1 of
              ConstTrue => ConstFalse
            | ConstFalse => ConstTrue
            | Lit sv => Lit (~sv)
        end

      (* Pre-create boolean literals for all 0..1 variables in the model *)
      val () =
        let
          fun initBools v =
            if v >= origNv then ()
            else
              (if FdDomain.subset (DynArray.sub (intInitDom, v), boolDom) then
                 ignore (getGeLit (v, one))
               else ();
               initBools (v + 1))
        in initBools 0 end

      (* ---- Enqueue & Integer Bound Update ---- *)

      (* Enqueue a SAT literal `l` as TRUE on the main trail.
         Returns `true` if ok, `false` if already FALSE (contradiction). *)
      fun enqueueLit (l : int, r : reason) : bool =
        let
          val lv = litValue l
        in
          if lv = 1 then true
          else if lv = ~1 then false
          else
            let
              val sv = satVar l
              val dl = curLevel ()
              val pos = DynArray.length trail
            in
              DynArray.update (satVal, sv, if l > 0 then 1 else ~1);
              DynArray.update (satLvl, sv, dl);
              DynArray.update (satPos, sv, pos);
              DynArray.update (satReason, sv, r);
              DynArray.update (satPhase, sv, l > 0);
              DynArray.push (trail, l);
              true
            end
        end

      (* Apply integer bound side-effects when literal `l` becomes TRUE on main trail.
         Returns NONE if consistent, or SOME conflictLits (all FALSE on trail). *)
      fun syncBoundOnLit (l : int) : int list option =
        let
          val sv = satVar l
          val () = wakeSatVar sv
        in
          case DynArray.sub (satKind, sv) of
            AuxBool => NONE
          | BoundGe (v, k) =>
              let
                val dl = DynArray.sub (satLvl, sv)
                val pos = DynArray.sub (satPos, sv)
                val dom = DynArray.sub (intInitDom, v)
              in
                if l > 0 then
                  (* [v >= k] became TRUE *)
                  let val oldLo = DynArray.sub (intLb, v)
                  in
                    if IntInf.<= (k, oldLo) then NONE
                    else
                      case snapUp (dom, k) of
                        NONE => SOME [~l]
                      | SOME newLo =>
                          let
                            val curHi = DynArray.sub (intUb, v)
                          in
                            if IntInf.> (newLo, curHi) then
                              let val (_, _, _, ubLit) = hd (DynArray.sub (intUbHist, v))
                              in
                                if ubLit = 0 then SOME [~l]
                                else SOME [~l, ~ubLit]
                              end
                            else
                              let
                                val () = DynArray.update (intLb, v, newLo)
                                val () = DynArray.update (intLbHist, v, (newLo, dl, pos, l) :: DynArray.sub (intLbHist, v))
                                val () = DynArray.push (intTrail, (v, true))
                                val () = statIntProps := !statIntProps + 1
                                val () = wakeIntVar v
                                (* Propagate any existing bound literals in (oldLo, newLo] *)
                                val mp = DynArray.sub (intGeLits, v)
                                val conflict = ref (NONE : int list option)
                                val () =
                                  InfMap.foldRange (fn (_, sv2, ()) =>
                                    if isSome (!conflict) then ()
                                    else if sv2 = sv then ()
                                    else
                                      let val v2 = litValue sv2
                                      in
                                        if v2 = ~1 then conflict := SOME [~l, sv2]
                                        else if v2 = 0 then
                                          ignore (enqueueLit (sv2, ReasonFixed [~l]))
                                        else ()
                                      end) () (IntInf.+ (oldLo, one), IntInf.+ (newLo, one)) mp
                              in
                                !conflict
                              end
                          end
                  end
                else
                  (* [v >= k] became FALSE, i.e., [v <= k - 1] *)
                  let
                    val wantHi = IntInf.- (k, one)
                    val oldHi = DynArray.sub (intUb, v)
                  in
                    if IntInf.>= (wantHi, oldHi) then NONE
                    else
                      case snapDown (dom, wantHi) of
                        NONE => SOME [~l]
                      | SOME newHi =>
                          let
                            val curLo = DynArray.sub (intLb, v)
                          in
                            if IntInf.< (newHi, curLo) then
                              let val (_, _, _, lbLit) = hd (DynArray.sub (intLbHist, v))
                              in
                                if lbLit = 0 then SOME [~l]
                                else SOME [~l, ~lbLit]
                              end
                            else
                              let
                                val () = DynArray.update (intUb, v, newHi)
                                val () = DynArray.update (intUbHist, v, (newHi, dl, pos, l) :: DynArray.sub (intUbHist, v))
                                val () = DynArray.push (intTrail, (v, false))
                                val () = statIntProps := !statIntProps + 1
                                val () = wakeIntVar v
                                (* Propagate any existing bound literals in (newHi, oldHi] to FALSE *)
                                val mp = DynArray.sub (intGeLits, v)
                                val conflict = ref (NONE : int list option)
                                val () =
                                  InfMap.foldRange (fn (_, sv2, ()) =>
                                    if isSome (!conflict) then ()
                                    else if sv2 = sv then ()
                                    else
                                      let val v2 = litValue (~sv2)
                                      in
                                        if v2 = ~1 then conflict := SOME [~l, ~sv2]
                                        else if v2 = 0 then
                                          ignore (enqueueLit (~sv2, ReasonFixed [~l]))
                                        else ()
                                      end) () (IntInf.+ (newHi, one), IntInf.+ (oldHi, one)) mp
                              in
                                !conflict
                              end
                          end
                  end
              end
        end

      (* Helper for propagators: materialize a bound_cond (v, isLo, need) at maxPos into
         a FALSE SAT literal (or NONE if satisfied at level 0). *)
      fun materializeBoundCond ((v, isLo, need) : bound_cond, maxPos : int, curLvl : int) : int option =
        if isLo then
          if IntInf.<= (need, DynArray.sub (intInitLb, v)) then NONE
          else
            let val (_, dl, _, bLit) = findHistLb (v, need, maxPos)
            in
              if dl = 0 then NONE
              else if dl = curLvl then SOME (~bLit)
              else
                case getGeLit (v, need) of
                  ConstTrue => NONE
                | ConstFalse => SOME (~bLit)
                | Lit sv =>
                    if DynArray.sub (satVal, sv) = 1 andalso DynArray.sub (satLvl, sv) <= dl then
                      SOME (~sv)
                    else SOME (~bLit)
            end
        else
          if IntInf.>= (need, DynArray.sub (intInitUb, v)) then NONE
          else
            let val (_, dl, _, bLit) = findHistUb (v, need, maxPos)
            in
              if dl = 0 then NONE
              else if dl = curLvl then SOME (~bLit)
              else
                case getLeLit (v, need) of
                  ConstTrue => NONE
                | ConstFalse => SOME (~bLit)
                | Lit lNeg =>
                    if litValue lNeg = 1 andalso DynArray.sub (satLvl, satVar lNeg) <= dl then
                      SOME (~lNeg)
                    else SOME (~bLit)
            end

      fun materializeBoundsList (extraFalses : int list, bconds : bound_cond list,
                                 maxPos : int, curLvl : int) : int list =
        List.foldl (fn (bc, acc) =>
          case materializeBoundCond (bc, maxPos, curLvl) of
            NONE => acc
          | SOME fl => fl :: acc) extraFalses bconds

      (* Helper for propagators: tighten v >= newLo with explanation (extraFalses, bconds).
         Returns NONE if ok, SOME conflictLits if conflict. *)
      fun tightenLb (v : int, rawLo : IntInf.int,
                     extraFalses : int list, bconds : bound_cond list) : int list option =
        let val oldLo = DynArray.sub (intLb, v)
        in
          if IntInf.<= (rawLo, oldLo) then NONE
          else
            let
              val curLvl = curLevel ()
              val maxPos = DynArray.length trail
            in
              case snapUp (DynArray.sub (intInitDom, v), rawLo) of
                NONE => SOME (materializeBoundsList (extraFalses, bconds, maxPos, curLvl))
              | SOME newLo =>
                  let val curHi = DynArray.sub (intUb, v)
                  in
                    if IntInf.> (newLo, curHi) then
                      SOME (materializeBoundsList (extraFalses, (v, false, curHi) :: bconds, maxPos, curLvl))
                    else
                      case getGeLit (v, newLo) of
                        ConstTrue => NONE
                      | ConstFalse => SOME (materializeBoundsList (extraFalses, bconds, maxPos, curLvl))
                      | Lit sv =>
                          if litValue sv = 1 then NONE
                          else if litValue sv = ~1 then
                            SOME (sv :: materializeBoundsList (extraFalses, bconds, maxPos, curLvl))
                          else
                            (ignore (enqueueLit (sv, ReasonBounds (extraFalses, bconds)));
                             NONE)
                  end
            end
        end

      fun tightenUb (v : int, rawHi : IntInf.int,
                     extraFalses : int list, bconds : bound_cond list) : int list option =
        let val oldHi = DynArray.sub (intUb, v)
        in
          if IntInf.>= (rawHi, oldHi) then NONE
          else
            let
              val curLvl = curLevel ()
              val maxPos = DynArray.length trail
            in
              case snapDown (DynArray.sub (intInitDom, v), rawHi) of
                NONE => SOME (materializeBoundsList (extraFalses, bconds, maxPos, curLvl))
              | SOME newHi =>
                  let val curLo = DynArray.sub (intLb, v)
                  in
                    if IntInf.< (newHi, curLo) then
                      SOME (materializeBoundsList (extraFalses, (v, true, curLo) :: bconds, maxPos, curLvl))
                    else
                      case getLeLit (v, newHi) of
                        ConstTrue => NONE
                      | ConstFalse => SOME (materializeBoundsList (extraFalses, bconds, maxPos, curLvl))
                      | Lit lNeg =>
                          if litValue lNeg = 1 then NONE
                          else if litValue lNeg = ~1 then
                            SOME (lNeg :: materializeBoundsList (extraFalses, bconds, maxPos, curLvl))
                          else
                            (ignore (enqueueLit (lNeg, ReasonBounds (extraFalses, bconds)));
                             NONE)
                  end
            end
        end

      (* ---- Enforcement Status Helper ---- *)
      datatype enf_status =
          EnfActive of int list           (* all enforcement lits true; returns [~e...] *)
        | EnfInactive                     (* at least one enforcement lit false *)
        | EnfUnit of int * int list       (* exactly one unassigned lit u; others true [~e...] *)
        | EnfOpen                         (* >= 2 unassigned *)

      fun checkEnfs (enfs : int list) : enf_status =
        let
          fun go ([], falses, unass) =
                (case unass of
                   [] => EnfActive falses
                 | [u] => EnfUnit (u, falses)
                 | _ => EnfOpen)
            | go (e :: rest, falses, unass) =
                let val v = litValue e
                in
                  if v = ~1 then EnfInactive
                  else if v = 1 then go (rest, (~e) :: falses, unass)
                  else go (rest, falses, e :: unass)
                end
        in
          go (enfs, [], [])
        end

      (* ---- Linear Propagator (Exact IntInf Bounds + Relaxed Minimal Explanations) ---- *)

      fun propLinearLeq (enfs : int list, vars : int vector, coeffs : IntInf.int vector,
                         rhs : IntInf.int) : int list option =
        case checkEnfs enfs of
          EnfInactive => NONE
        | EnfOpen => NONE
        | EnfUnit (uEnf, enfFalses) =>
            (* Half-reification back-propagation: if minAct > rhs, falsify uEnf! *)
            let
              val k = Vector.length vars
              fun sumMin (i, acc) =
                if i >= k then acc
                else
                  let
                    val v = Vector.sub (vars, i)
                    val c = Vector.sub (coeffs, i)
                    val b = if IntInf.> (c, zero) then DynArray.sub (intLb, v) else DynArray.sub (intUb, v)
                  in sumMin (i + 1, IntInf.+ (acc, IntInf.* (c, b))) end
              val minA = sumMin (0, zero)
            in
              if IntInf.> (minA, rhs) then
                let
                  val slack = ref (IntInf.- (IntInf.- (minA, rhs), one))
                  fun buildConds (i, acc) =
                    if i >= k then acc
                    else
                      let
                        val v = Vector.sub (vars, i)
                        val c = Vector.sub (coeffs, i)
                        val absC = IntInf.abs c
                        val delta = IntInf.div (!slack, absC)
                      in
                        if IntInf.> (c, zero) then
                          let
                            val lbv = DynArray.sub (intLb, v)
                            val initL = DynArray.sub (intInitLb, v)
                            val relaxed = IntInf.max (initL, IntInf.- (lbv, delta))
                            val usedDelta = IntInf.- (lbv, relaxed)
                          in
                            slack := IntInf.- (!slack, IntInf.* (usedDelta, absC));
                            if IntInf.> (relaxed, initL) then
                              buildConds (i + 1, (v, true, relaxed) :: acc)
                            else buildConds (i + 1, acc)
                          end
                        else
                          let
                            val ubv = DynArray.sub (intUb, v)
                            val initU = DynArray.sub (intInitUb, v)
                            val relaxed = IntInf.min (initU, IntInf.+ (ubv, delta))
                            val usedDelta = IntInf.- (relaxed, ubv)
                          in
                            slack := IntInf.- (!slack, IntInf.* (usedDelta, absC));
                            if IntInf.< (relaxed, initU) then
                              buildConds (i + 1, (v, false, relaxed) :: acc)
                            else buildConds (i + 1, acc)
                          end
                      end
                  val bcs = buildConds (0, [])
                in
                  ignore (enqueueLit (~uEnf, ReasonBounds (enfFalses, bcs)));
                  NONE
                end
              else NONE
            end
        | EnfActive enfFalses =>
            let
              val k = Vector.length vars
              fun sumMin (i, acc) =
                if i >= k then acc
                else
                  let
                    val v = Vector.sub (vars, i)
                    val c = Vector.sub (coeffs, i)
                    val b = if IntInf.> (c, zero) then DynArray.sub (intLb, v) else DynArray.sub (intUb, v)
                  in sumMin (i + 1, IntInf.+ (acc, IntInf.* (c, b))) end
              val minA = sumMin (0, zero)
            in
              if IntInf.> (minA, rhs) then
                (* Conflict with relaxed minimal explanation *)
                let
                  val slack = ref (IntInf.- (IntInf.- (minA, rhs), one))
                  fun buildConds (i, acc) =
                    if i >= k then acc
                    else
                      let
                        val v = Vector.sub (vars, i)
                        val c = Vector.sub (coeffs, i)
                        val absC = IntInf.abs c
                        val delta = IntInf.div (!slack, absC)
                      in
                        if IntInf.> (c, zero) then
                          let
                            val lbv = DynArray.sub (intLb, v)
                            val initL = DynArray.sub (intInitLb, v)
                            val relaxed = IntInf.max (initL, IntInf.- (lbv, delta))
                            val usedDelta = IntInf.- (lbv, relaxed)
                          in
                            slack := IntInf.- (!slack, IntInf.* (usedDelta, absC));
                            if IntInf.> (relaxed, initL) then
                              buildConds (i + 1, (v, true, relaxed) :: acc)
                            else buildConds (i + 1, acc)
                          end
                        else
                          let
                            val ubv = DynArray.sub (intUb, v)
                            val initU = DynArray.sub (intInitUb, v)
                            val relaxed = IntInf.min (initU, IntInf.+ (ubv, delta))
                            val usedDelta = IntInf.- (relaxed, ubv)
                          in
                            slack := IntInf.- (!slack, IntInf.* (usedDelta, absC));
                            if IntInf.< (relaxed, initU) then
                              buildConds (i + 1, (v, false, relaxed) :: acc)
                            else buildConds (i + 1, acc)
                          end
                      end
                  val bcs = buildConds (0, [])
                in
                  SOME (materializeBoundsList (enfFalses, bcs, DynArray.length trail, curLevel ()))
                end
              else
                (* Bounds propagation on each term with relaxed explanations *)
                let
                  val baseSlack = IntInf.- (rhs, minA)
                  fun propTerm i =
                    if i >= k then NONE
                    else
                      let
                        val v = Vector.sub (vars, i)
                        val c = Vector.sub (coeffs, i)
                        val lbv = DynArray.sub (intLb, v)
                        val ubv = DynArray.sub (intUb, v)
                        val span = IntInf.- (ubv, lbv)
                        val absC = IntInf.abs c
                      in
                        if IntInf.<= (IntInf.* (absC, span), baseSlack) then
                          propTerm (i + 1)
                        else
                          let
                            val step = IntInf.div (baseSlack, absC)
                            (* Relaxed explanation for forbidding v > lbv + step (or v < ubv - step):
                               slackForExpl = (step + 1) * absC - baseSlack - 1 >= 0 *)
                            val explSlack = ref (IntInf.- (IntInf.- (IntInf.* (IntInf.+ (step, one), absC), baseSlack), one))
                            fun buildExpl (j, acc) =
                              if j >= k then acc
                              else if j = i then buildExpl (j + 1, acc)
                              else
                                let
                                  val vj = Vector.sub (vars, j)
                                  val cj = Vector.sub (coeffs, j)
                                  val absCj = IntInf.abs cj
                                  val d = IntInf.div (!explSlack, absCj)
                                in
                                  if IntInf.> (cj, zero) then
                                    let
                                      val l = DynArray.sub (intLb, vj)
                                      val iL = DynArray.sub (intInitLb, vj)
                                      val rel = IntInf.max (iL, IntInf.- (l, d))
                                      val used = IntInf.- (l, rel)
                                    in
                                      explSlack := IntInf.- (!explSlack, IntInf.* (used, absCj));
                                      if IntInf.> (rel, iL) then buildExpl (j + 1, (vj, true, rel) :: acc)
                                      else buildExpl (j + 1, acc)
                                    end
                                  else
                                    let
                                      val u = DynArray.sub (intUb, vj)
                                      val iU = DynArray.sub (intInitUb, vj)
                                      val rel = IntInf.min (iU, IntInf.+ (u, d))
                                      val used = IntInf.- (rel, u)
                                    in
                                      explSlack := IntInf.- (!explSlack, IntInf.* (used, absCj));
                                      if IntInf.< (rel, iU) then buildExpl (j + 1, (vj, false, rel) :: acc)
                                      else buildExpl (j + 1, acc)
                                    end
                                end
                            val bcs = buildExpl (0, [])
                            val res =
                              if IntInf.> (c, zero) then
                                tightenUb (v, IntInf.+ (lbv, step), enfFalses, bcs)
                              else
                                tightenLb (v, IntInf.- (ubv, step), enfFalses, bcs)
                          in
                            case res of
                              SOME cf => SOME cf
                            | NONE => propTerm (i + 1)
                          end
                      end
                in
                  propTerm 0
                end
            end

      (* ---- Arithmetic & Global Propagators ---- *)

      fun allFixedExpl (enfsF : int list, vs : int vector) : int list * bound_cond list =
        let
          val bcs =
            Vector.foldl (fn (v, acc) =>
              let val x = DynArray.sub (intLb, v)
              in (v, true, x) :: (v, false, x) :: acc end) [] vs
        in
          (enfsF, bcs)
        end

      fun allFixed (vs : int vector) : bool =
        Vector.all (fn v => DynArray.sub (intLb, v) = DynArray.sub (intUb, v)) vs

      fun propIntProd (enfs : int list, t : int, x : int, y : int) : int list option =
        case checkEnfs enfs of
          EnfInactive => NONE
        | EnfOpen => NONE
        | EnfUnit (uEnf, enfF) =>
            let
              val lx = DynArray.sub (intLb, x) val ux = DynArray.sub (intUb, x)
              val ly = DynArray.sub (intLb, y) val uy = DynArray.sub (intUb, y)
              val lt = DynArray.sub (intLb, t) val ut = DynArray.sub (intUb, t)
              val p1 = IntInf.* (lx, ly) val p2 = IntInf.* (lx, uy)
              val p3 = IntInf.* (ux, ly) val p4 = IntInf.* (ux, uy)
              val pLo = IntInf.min (IntInf.min (p1, p2), IntInf.min (p3, p4))
              val pHi = IntInf.max (IntInf.max (p1, p2), IntInf.max (p3, p4))
            in
              if IntInf.> (pLo, ut) orelse IntInf.< (pHi, lt) then
                let val bcs = [(x, true, lx), (x, false, ux), (y, true, ly), (y, false, uy), (t, true, lt), (t, false, ut)]
                in ignore (enqueueLit (~uEnf, ReasonBounds (enfF, bcs))); NONE end
              else NONE
            end
        | EnfActive enfF =>
            let
              val lx = DynArray.sub (intLb, x) val ux = DynArray.sub (intUb, x)
              val ly = DynArray.sub (intLb, y) val uy = DynArray.sub (intUb, y)
              val lt = DynArray.sub (intLb, t) val ut = DynArray.sub (intUb, t)
              val p1 = IntInf.* (lx, ly) val p2 = IntInf.* (lx, uy)
              val p3 = IntInf.* (ux, ly) val p4 = IntInf.* (ux, uy)
              val pLo = IntInf.min (IntInf.min (p1, p2), IntInf.min (p3, p4))
              val pHi = IntInf.max (IntInf.max (p1, p2), IntInf.max (p3, p4))
              val xyBcs = [(x, true, lx), (x, false, ux), (y, true, ly), (y, false, uy)]
            in
              case tightenLb (t, pLo, enfF, xyBcs) of
                SOME cf => SOME cf
              | NONE =>
                  (case tightenUb (t, pHi, enfF, xyBcs) of
                     SOME cf => SOME cf
                   | NONE =>
                       (* Backward tightening: t = a * b -> tighten a given t and b *)
                       let
                         fun backTighten (a, b) =
                           let
                             val lbB = DynArray.sub (intLb, b)
                             val ubB = DynArray.sub (intUb, b)
                             val lbT = DynArray.sub (intLb, t)
                             val ubT = DynArray.sub (intUb, t)
                             val tbBcs = [(b, true, lbB), (b, false, ubB), (t, true, lbT), (t, false, ubT)]
                             fun posDivRange (dLo, dHi, tLo, tHi) =
                               let
                                 (* dLo > 0, dHi >= dLo *)
                                 val nLo = if IntInf.>= (tLo, zero) then ceilDiv (tLo, dHi) else ceilDiv (tLo, dLo)
                                 val nHi = if IntInf.>= (tHi, zero) then IntInf.div (tHi, dLo) else IntInf.div (tHi, dHi)
                               in (nLo, nHi) end
                           in
                             if IntInf.> (lbB, zero) then
                               let val (nLo, nHi) = posDivRange (lbB, ubB, lbT, ubT)
                               in
                                 case tightenLb (a, nLo, enfF, tbBcs) of
                                   SOME cf => SOME cf
                                 | NONE => tightenUb (a, nHi, enfF, tbBcs)
                               end
                             else if IntInf.< (ubB, zero) then
                               let val (nLo, nHi) = posDivRange (IntInf.~ ubB, IntInf.~ lbB, IntInf.~ ubT, IntInf.~ lbT)
                               in
                                 case tightenLb (a, nLo, enfF, tbBcs) of
                                   SOME cf => SOME cf
                                 | NONE => tightenUb (a, nHi, enfF, tbBcs)
                               end
                             else if IntInf.> (lbT, zero) orelse IntInf.< (ubT, zero) then
                               (* 0 not in t => b <> 0; union of positive and negative quadrants of b *)
                               let
                                 val posOpt =
                                   if IntInf.> (ubB, zero) then SOME (posDivRange (one, ubB, lbT, ubT))
                                   else NONE
                                 val negOpt =
                                   if IntInf.< (lbB, zero) then SOME (posDivRange (one, IntInf.~ lbB, IntInf.~ ubT, IntInf.~ lbT))
                                   else NONE
                               in
                                 case (posOpt, negOpt) of
                                   (SOME (l1, h1), SOME (l2, h2)) =>
                                     (case tightenLb (a, IntInf.min (l1, l2), enfF, tbBcs) of
                                        SOME cf => SOME cf
                                      | NONE => tightenUb (a, IntInf.max (h1, h2), enfF, tbBcs))
                                 | (SOME (l1, h1), NONE) =>
                                     (case tightenLb (a, l1, enfF, tbBcs) of
                                        SOME cf => SOME cf
                                      | NONE => tightenUb (a, h1, enfF, tbBcs))
                                 | (NONE, SOME (l2, h2)) =>
                                     (case tightenLb (a, l2, enfF, tbBcs) of
                                        SOME cf => SOME cf
                                      | NONE => tightenUb (a, h2, enfF, tbBcs))
                                 | (NONE, NONE) =>
                                     SOME (materializeBoundsList (enfF, tbBcs, DynArray.length trail, curLevel ()))
                               end
                             else NONE
                           end
                       in
                         case backTighten (x, y) of
                           SOME cf => SOME cf
                         | NONE => backTighten (y, x)
                       end)
            end

      fun propIntDiv (enfs : int list, t : int, a : int, b : int) : int list option =
        case checkEnfs enfs of
          EnfInactive => NONE
        | EnfOpen => NONE
        | EnfUnit (uEnf, enfF) =>
            if DynArray.sub (intLb, a) = DynArray.sub (intUb, a)
               andalso DynArray.sub (intLb, b) = DynArray.sub (intUb, b)
               andalso DynArray.sub (intLb, t) = DynArray.sub (intUb, t) then
              let
                val va = DynArray.sub (intLb, a)
                val vb = DynArray.sub (intLb, b)
                val vt = DynArray.sub (intLb, t)
              in
                if vb = zero orelse vt <> IntInf.quot (va, vb) then
                  let val bcs = [(a, true, va), (a, false, va), (b, true, vb), (b, false, vb), (t, true, vt), (t, false, vt)]
                  in ignore (enqueueLit (~uEnf, ReasonBounds (enfF, bcs))); NONE end
                else NONE
              end
            else NONE
        | EnfActive enfF =>
            let
              val la = DynArray.sub (intLb, a) val ua = DynArray.sub (intUb, a)
              val lb = DynArray.sub (intLb, b) val ub = DynArray.sub (intUb, b)
              val abBcs = [(a, true, la), (a, false, ua), (b, true, lb), (b, false, ub)]
              val qDom = FdDomain.quotTrunc (FdDomain.interval (FdDomain.Finite la, FdDomain.Finite ua),
                                             FdDomain.interval (FdDomain.Finite lb, FdDomain.Finite ub))
            in
              if FdDomain.isEmpty qDom then
                SOME (materializeBoundsList (enfF, abBcs, DynArray.length trail, curLevel ()))
              else
                let
                  val qLo = boundFinite (FdDomain.min qDom)
                  val qHi = boundFinite (FdDomain.max qDom)
                in
                  case tightenLb (t, qLo, enfF, abBcs) of
                    SOME cf => SOME cf
                  | NONE =>
                      (case tightenUb (t, qHi, enfF, abBcs) of
                         SOME cf => SOME cf
                       | NONE =>
                           (* Backward bound on a when b has constant sign *)
                           let
                             val lt = DynArray.sub (intLb, t)
                             val ut = DynArray.sub (intUb, t)
                             val tbBcs = [(b, true, lb), (b, false, ub), (t, true, lt), (t, false, ut)]
                             fun backA (dLo, dHi, tLo, tHi, flip) =
                               let
                                 (* For d > 0:
                                    if t >= 0 then a in [t*d, (t+1)*d - 1]
                                    if t <= 0 then a in [(t-1)*d + 1, t*d] *)
                                 fun minFor (tv, dv) =
                                   if IntInf.>= (tv, zero) then IntInf.* (tv, dv)
                                   else IntInf.+ (IntInf.* (IntInf.- (tv, one), dv), one)
                                 fun maxFor (tv, dv) =
                                   if IntInf.>= (tv, zero) then IntInf.- (IntInf.* (IntInf.+ (tv, one), dv), one)
                                   else IntInf.* (tv, dv)
                                 val aLo0 = IntInf.min (minFor (tLo, dLo), minFor (tLo, dHi))
                                 val aHi0 = IntInf.max (maxFor (tHi, dLo), maxFor (tHi, dHi))
                                 val (aLo, aHi) = if flip then (IntInf.~ aHi0, IntInf.~ aLo0) else (aLo0, aHi0)
                               in
                                 case tightenLb (a, aLo, enfF, tbBcs) of
                                   SOME cf => SOME cf
                                 | NONE => tightenUb (a, aHi, enfF, tbBcs)
                               end
                           in
                             if IntInf.> (lb, zero) then backA (lb, ub, lt, ut, false)
                             else if IntInf.< (ub, zero) then backA (IntInf.~ ub, IntInf.~ lb, lt, ut, true)
                             else NONE
                           end)
                end
            end

      fun propIntMod (enfs : int list, t : int, a : int, b : int) : int list option =
        case checkEnfs enfs of
          EnfInactive => NONE
        | EnfOpen => NONE
        | EnfUnit (uEnf, enfF) =>
            if DynArray.sub (intLb, a) = DynArray.sub (intUb, a)
               andalso DynArray.sub (intLb, b) = DynArray.sub (intUb, b)
               andalso DynArray.sub (intLb, t) = DynArray.sub (intUb, t) then
              let
                val va = DynArray.sub (intLb, a)
                val vb = DynArray.sub (intLb, b)
                val vt = DynArray.sub (intLb, t)
              in
                if IntInf.<= (vb, zero) orelse vt <> IntInf.rem (va, vb) then
                  let val bcs = [(a, true, va), (a, false, va), (b, true, vb), (b, false, vb), (t, true, vt), (t, false, vt)]
                  in ignore (enqueueLit (~uEnf, ReasonBounds (enfF, bcs))); NONE end
                else NONE
              end
            else NONE
        | EnfActive enfF =>
            let
              val la = DynArray.sub (intLb, a) val ua = DynArray.sub (intUb, a)
              val lb = DynArray.sub (intLb, b) val ub = DynArray.sub (intUb, b)
              val abBcs = [(a, true, la), (a, false, ua), (b, true, lb), (b, false, ub)]
              val rDom = FdDomain.remTrunc (FdDomain.interval (FdDomain.Finite la, FdDomain.Finite ua),
                                            FdDomain.interval (FdDomain.Finite lb, FdDomain.Finite ub))
            in
              if FdDomain.isEmpty rDom then
                SOME (materializeBoundsList (enfF, abBcs, DynArray.length trail, curLevel ()))
              else
                let
                  val rLo = boundFinite (FdDomain.min rDom)
                  val rHi = boundFinite (FdDomain.max rDom)
                in
                  case tightenLb (t, rLo, enfF, abBcs) of
                    SOME cf => SOME cf
                  | NONE =>
                      (case tightenUb (t, rHi, enfF, abBcs) of
                         SOME cf => SOME cf
                       | NONE =>
                           (* If b and t are fixed, snap a's bounds to match rem(a, b) = t *)
                           if lb = ub andalso DynArray.sub (intLb, t) = DynArray.sub (intUb, t) then
                             let
                               val m = lb
                               val r = DynArray.sub (intLb, t)
                               val btBcs = [(b, true, m), (b, false, m), (t, true, r), (t, false, r)]
                               val r1 =
                                 if IntInf.> (r, zero) then tightenLb (a, r, enfF, btBcs)
                                 else if IntInf.< (r, zero) then tightenUb (a, r, enfF, btBcs)
                                 else NONE
                             in
                               case r1 of
                                 SOME cf => SOME cf
                               | NONE =>
                                   let
                                     val la' = DynArray.sub (intLb, a)
                                     val ua' = DynArray.sub (intUb, a)
                                     (* Advance la' up to smallest >= la' with rem(x, m) = r *)
                                     val nextLa =
                                       if IntInf.rem (la', m) = r then la'
                                       else
                                         let
                                           val remCur = IntInf.rem (la', m)
                                           val step =
                                             if IntInf.< (remCur, r) then IntInf.- (r, remCur)
                                             else IntInf.+ (IntInf.- (m, remCur), r)
                                           val cand = IntInf.+ (la', step)
                                         in
                                           if IntInf.rem (cand, m) = r then cand
                                           else IntInf.+ (la', one)
                                         end
                                     val prevUa =
                                       if IntInf.rem (ua', m) = r then ua'
                                       else
                                         let
                                           val remCur = IntInf.rem (ua', m)
                                           val step =
                                             if IntInf.> (remCur, r) then IntInf.- (remCur, r)
                                             else IntInf.+ (IntInf.- (remCur, r), m)
                                           val cand = IntInf.- (ua', step)
                                         in
                                           if IntInf.rem (cand, m) = r then cand
                                           else IntInf.- (ua', one)
                                         end
                                   in
                                     case tightenLb (a, nextLa, enfF, (a, true, la') :: btBcs) of
                                       SOME cf => SOME cf
                                     | NONE => tightenUb (a, prevUa, enfF, (a, false, ua') :: btBcs)
                                   end
                             end
                           else NONE)
                end
            end

      fun propLinMax (enfs : int list, t : int, xs : int vector) : int list option =
        case checkEnfs enfs of
          EnfInactive => NONE
        | EnfOpen => NONE
        | EnfUnit (uEnf, enfF) =>
            let
              val lt = DynArray.sub (intLb, t)
              val ut = DynArray.sub (intUb, t)
              val maxUb = Vector.foldl (fn (x, a) => IntInf.max (a, DynArray.sub (intUb, x))) (DynArray.sub (intUb, Vector.sub (xs, 0))) xs
              val maxLb = Vector.foldl (fn (x, a) => IntInf.max (a, DynArray.sub (intLb, x))) (DynArray.sub (intLb, Vector.sub (xs, 0))) xs
            in
              if IntInf.< (maxUb, lt) then
                let val bcs = (t, true, lt) :: Vector.foldr (fn (x, a) => (x, false, DynArray.sub (intUb, x)) :: a) [] xs
                in ignore (enqueueLit (~uEnf, ReasonBounds (enfF, bcs))); NONE end
              else if IntInf.> (maxLb, ut) then
                let
                  val k = Vector.length xs
                  fun findBad i =
                    if i >= k then NONE
                    else
                      let val x = Vector.sub (xs, i)
                      in if IntInf.> (DynArray.sub (intLb, x), ut) then SOME x else findBad (i + 1) end
                in
                  case findBad 0 of
                    NONE => NONE
                  | SOME x =>
                      (ignore (enqueueLit (~uEnf, ReasonBounds (enfF, [(t, false, ut), (x, true, DynArray.sub (intLb, x))])));
                       NONE)
                end
              else NONE
            end
        | EnfActive enfF =>
            let
              val lt = DynArray.sub (intLb, t)
              val maxUb = Vector.foldl (fn (x, a) => IntInf.max (a, DynArray.sub (intUb, x))) (DynArray.sub (intUb, Vector.sub (xs, 0))) xs
              val ubBcs = Vector.foldr (fn (x, a) => (x, false, DynArray.sub (intUb, x)) :: a) [] xs
            in
              case tightenUb (t, maxUb, enfF, ubBcs) of
                SOME cf => SOME cf
              | NONE =>
                  (* Unique support: if only one x_i can reach lb[t], force x_i >= lb[t]! *)
                  let
                    val k = Vector.length xs
                    fun findSupports (i, sup) =
                      if i >= k then sup
                      else
                        let val x = Vector.sub (xs, i)
                        in
                          if IntInf.>= (DynArray.sub (intUb, x), lt) then
                            findSupports (i + 1, i :: sup)
                          else findSupports (i + 1, sup)
                        end
                  in
                    case findSupports (0, []) of
                      [] => SOME (materializeBoundsList (enfF, (t, true, lt) :: ubBcs, DynArray.length trail, curLevel ()))
                    | [onlyIdx] =>
                        let
                          val xOnly = Vector.sub (xs, onlyIdx)
                          val bcs =
                            (t, true, lt) ::
                            Vector.foldli (fn (j, xj, acc) =>
                              if j = onlyIdx then acc
                              else (xj, false, IntInf.- (lt, one)) :: acc) [] xs
                        in
                          tightenLb (xOnly, lt, enfF, bcs)
                        end
                    | _ => NONE
                  end
            end

      fun propAllDiff (enfs : int list, xs : int vector) : int list option =
        case checkEnfs enfs of
          EnfInactive => NONE
        | EnfOpen => NONE
        | EnfUnit (uEnf, enfF) =>
            let
              val k = Vector.length xs
              fun scan (i, seen) =
                if i >= k then NONE
                else
                  let
                    val x = Vector.sub (xs, i)
                    val lo = DynArray.sub (intLb, x)
                    val hi = DynArray.sub (intUb, x)
                  in
                    if lo = hi then
                      case InfMap.find (seen, lo) of
                        SOME y =>
                          let val bcs = [(x, true, lo), (x, false, lo), (y, true, lo), (y, false, lo)]
                          in ignore (enqueueLit (~uEnf, ReasonBounds (enfF, bcs))); NONE end
                      | NONE => scan (i + 1, InfMap.insert (seen, lo, x))
                    else scan (i + 1, seen)
                  end
            in scan (0, InfMap.empty) end
        | EnfActive enfF =>
            let
              val k = Vector.length xs
              (* Collect fixed variables and remove their values from endpoints of other variables *)
              fun checkFixed (i, seen) =
                if i >= k then NONE
                else
                  let
                    val x = Vector.sub (xs, i)
                    val lo = DynArray.sub (intLb, x)
                    val hi = DynArray.sub (intUb, x)
                  in
                    if lo = hi then
                      case InfMap.find (seen, lo) of
                        SOME y =>
                          SOME (materializeBoundsList (enfF,
                            [(x, true, lo), (x, false, lo), (y, true, lo), (y, false, lo)],
                            DynArray.length trail, curLevel ()))
                      | NONE =>
                          let
                            val xBcs = [(x, true, lo), (x, false, lo)]
                            fun prune j =
                              if j >= k then NONE
                              else if j = i then prune (j + 1)
                              else
                                let
                                  val y = Vector.sub (xs, j)
                                  val ly = DynArray.sub (intLb, y)
                                  val uy = DynArray.sub (intUb, y)
                                in
                                  if ly = lo then
                                    case tightenLb (y, IntInf.+ (lo, one), enfF, (y, true, ly) :: xBcs) of
                                      SOME cf => SOME cf
                                    | NONE => prune (j + 1)
                                  else if uy = lo then
                                    case tightenUb (y, IntInf.- (lo, one), enfF, (y, false, uy) :: xBcs) of
                                      SOME cf => SOME cf
                                    | NONE => prune (j + 1)
                                  else prune (j + 1)
                                end
                          in
                            case prune 0 of
                              SOME cf => SOME cf
                            | NONE => checkFixed (i + 1, InfMap.insert (seen, lo, x))
                          end
                    else checkFixed (i + 1, seen)
                  end
            in checkFixed (0, InfMap.empty) end

      fun propElement (enfs : int list, idx : int, tgt : int, xs : int vector) : int list option =
        case checkEnfs enfs of
          EnfInactive => NONE
        | EnfOpen => NONE
        | EnfUnit (uEnf, enfF) =>
            if DynArray.sub (intLb, idx) = DynArray.sub (intUb, idx) then
              let
                val k = Vector.length xs
                val iv = DynArray.sub (intLb, idx)
                val idxBcs = [(idx, true, iv), (idx, false, iv)]
              in
                if IntInf.< (iv, zero) orelse IntInf.>= (iv, IntInf.fromInt k) then
                  (ignore (enqueueLit (~uEnf, ReasonBounds (enfF, idxBcs))); NONE)
                else
                  let
                    val xv = Vector.sub (xs, IntInf.toInt iv)
                    val lx = DynArray.sub (intLb, xv) val ux = DynArray.sub (intUb, xv)
                    val lt = DynArray.sub (intLb, tgt) val ut = DynArray.sub (intUb, tgt)
                  in
                    if IntInf.< (ux, lt) orelse IntInf.< (ut, lx) then
                      (ignore (enqueueLit (~uEnf, ReasonBounds (enfF,
                        (xv, true, lx) :: (xv, false, ux) :: (tgt, true, lt) :: (tgt, false, ut) :: idxBcs)));
                       NONE)
                    else NONE
                  end
              end
            else NONE
        | EnfActive enfF =>
            let
              val k = Vector.length xs
              val maxIdx = IntInf.fromInt (k - 1)
              val rawLo = DynArray.sub (intLb, idx)
              val rawHi = DynArray.sub (intUb, idx)
            in
              if IntInf.< (rawLo, zero) then tightenLb (idx, zero, enfF, [])
              else if IntInf.> (rawHi, maxIdx) then tightenUb (idx, maxIdx, enfF, [])
              else
                let
                  val iLo = IntInf.toInt rawLo
                  val iHi = IntInf.toInt rawHi
                  val lt = DynArray.sub (intLb, tgt)
                  val ut = DynArray.sub (intUb, tgt)
                  (* Tighten idx endpoints if xs[iLo] or xs[iHi] disjoint from tgt *)
                  fun findSupported (i, firstS, lastS, minV, maxV, bcsAcc) =
                    if i > iHi then (firstS, lastS, minV, maxV, bcsAcc)
                    else
                      let
                        val xv = Vector.sub (xs, i)
                        val lx = DynArray.sub (intLb, xv)
                        val ux = DynArray.sub (intUb, xv)
                        val bcs' = (xv, true, lx) :: (xv, false, ux) :: bcsAcc
                      in
                        if IntInf.< (ux, lt) orelse IntInf.> (lx, ut) then
                          findSupported (i + 1, firstS, lastS, minV, maxV, bcs')
                        else
                          let
                            val f' = case firstS of NONE => SOME i | SOME _ => firstS
                            val mn' = case minV of NONE => SOME lx | SOME m => SOME (IntInf.min (m, lx))
                            val mx' = case maxV of NONE => SOME ux | SOME m => SOME (IntInf.max (m, ux))
                          in
                            findSupported (i + 1, f', SOME i, mn', mx', bcs')
                          end
                      end
                  val (firstS, lastS, minV, maxV, xsBcs) = findSupported (iLo, NONE, NONE, NONE, NONE, [])
                  val allBcs = (idx, true, rawLo) :: (idx, false, rawHi)
                               :: (tgt, true, lt) :: (tgt, false, ut) :: xsBcs
                in
                  case (firstS, lastS, minV, maxV) of
                    (SOME f, SOME l, SOME mn, SOME mx) =>
                      (case tightenLb (idx, IntInf.fromInt f, enfF, allBcs) of
                         SOME cf => SOME cf
                       | NONE =>
                           (case tightenUb (idx, IntInf.fromInt l, enfF, allBcs) of
                              SOME cf => SOME cf
                            | NONE =>
                                (case tightenLb (tgt, mn, enfF, allBcs) of
                                   SOME cf => SOME cf
                                 | NONE =>
                                     (case tightenUb (tgt, mx, enfF, allBcs) of
                                        SOME cf => SOME cf
                                      | NONE =>
                                          if f = l then
                                            let
                                              val xv = Vector.sub (xs, f)
                                              val bcsEq = [(idx, true, IntInf.fromInt f), (idx, false, IntInf.fromInt f)]
                                              val lt2 = DynArray.sub (intLb, tgt)
                                              val ut2 = DynArray.sub (intUb, tgt)
                                            in
                                              case tightenLb (xv, lt2, enfF, (tgt, true, lt2) :: bcsEq) of
                                                SOME cf => SOME cf
                                              | NONE => tightenUb (xv, ut2, enfF, (tgt, false, ut2) :: bcsEq)
                                            end
                                          else NONE))))
                  | _ => SOME (materializeBoundsList (enfF, allBcs, DynArray.length trail, curLevel ()))
                end
            end

      fun propTable (enfs : int list, xs : int vector, tuples : IntInf.int vector vector, negated : bool)
          : int list option =
        case checkEnfs enfs of
          EnfInactive => NONE
        | EnfOpen => NONE
        | EnfUnit (uEnf, enfF) =>
            if allFixed xs then
              let
                val k = Vector.length xs
                fun matchRow row =
                  let fun go j = j >= k orelse (DynArray.sub (intLb, Vector.sub (xs, j)) = Vector.sub (row, j) andalso go (j + 1))
                  in go 0 end
                val found = Vector.exists matchRow tuples
              in
                if found = negated then
                  let val (ef, bcs) = allFixedExpl (enfF, xs)
                  in ignore (enqueueLit (~uEnf, ReasonBounds (ef, bcs))); NONE end
                else NONE
              end
            else NONE
        | EnfActive enfF =>
            let val k = Vector.length xs
            in
              if k = 0 then NONE
              else if negated then
                if allFixed xs then
                  let
                    fun matchRow row =
                      let fun go j = j >= k orelse (DynArray.sub (intLb, Vector.sub (xs, j)) = Vector.sub (row, j) andalso go (j + 1))
                      in go 0 end
                  in
                    if Vector.exists matchRow tuples then
                      let val (ef, bcs) = allFixedExpl (enfF, xs)
                      in SOME (materializeBoundsList (ef, bcs, DynArray.length trail, curLevel ())) end
                    else NONE
                  end
                else NONE
              else
                (* Positive table: filter tuples compatible with current [lb, ub] and tighten bounds *)
                let
                  val nT = Vector.length tuples
                  val curBcs =
                    Vector.foldr (fn (v, acc) =>
                      (v, true, DynArray.sub (intLb, v)) :: (v, false, DynArray.sub (intUb, v)) :: acc) [] xs
                  fun rowOk row =
                    let
                      fun go j =
                        if j >= k then true
                        else
                          let
                            val v = Vector.sub (xs, j)
                            val rv = Vector.sub (row, j)
                          in
                            IntInf.>= (rv, DynArray.sub (intLb, v))
                            andalso IntInf.<= (rv, DynArray.sub (intUb, v))
                            andalso go (j + 1)
                          end
                    in go 0 end
                  val minArr = Array.array (k, zero)
                  val maxArr = Array.array (k, zero)
                  val foundAny = ref false
                  fun scan i =
                    if i >= nT then ()
                    else
                      let val row = Vector.sub (tuples, i)
                      in
                        if rowOk row then
                          if not (!foundAny) then
                            (foundAny := true;
                             let fun initJ j = if j >= k then () else (Array.update (minArr, j, Vector.sub (row, j)); Array.update (maxArr, j, Vector.sub (row, j)); initJ (j + 1))
                             in initJ 0 end)
                          else
                            let fun updJ j = if j >= k then () else (Array.update (minArr, j, IntInf.min (Array.sub (minArr, j), Vector.sub (row, j))); Array.update (maxArr, j, IntInf.max (Array.sub (maxArr, j), Vector.sub (row, j))); updJ (j + 1))
                            in updJ 0 end
                        else ();
                        scan (i + 1)
                      end
                  val () = scan 0
                in
                  if not (!foundAny) then
                    SOME (materializeBoundsList (enfF, curBcs, DynArray.length trail, curLevel ()))
                  else
                    let
                      fun apply j =
                        if j >= k then NONE
                        else
                          let val v = Vector.sub (xs, j)
                          in
                            case tightenLb (v, Array.sub (minArr, j), enfF, curBcs) of
                              SOME cf => SOME cf
                            | NONE =>
                                (case tightenUb (v, Array.sub (maxArr, j), enfF, curBcs) of
                                   SOME cf => SOME cf
                                 | NONE => apply (j + 1))
                          end
                    in apply 0 end
                end
            end

      fun propInverse (enfs : int list, direct : int vector, inverse : int vector) : int list option =
        case checkEnfs enfs of
          EnfInactive => NONE
        | EnfOpen => NONE
        | EnfUnit _ => NONE
        | EnfActive enfF =>
            let
              val k = Vector.length direct
              val maxI = IntInf.fromInt (k - 1)
              fun boundAll i =
                if i >= k then NONE
                else
                  let val d = Vector.sub (direct, i) val inv = Vector.sub (inverse, i)
                  in
                    case tightenLb (d, zero, enfF, []) of
                      SOME cf => SOME cf
                    | NONE =>
                        (case tightenUb (d, maxI, enfF, []) of
                           SOME cf => SOME cf
                         | NONE =>
                             (case tightenLb (inv, zero, enfF, []) of
                                SOME cf => SOME cf
                              | NONE =>
                                  (case tightenUb (inv, maxI, enfF, []) of
                                     SOME cf => SOME cf
                                   | NONE => boundAll (i + 1))))
                  end
              fun channel (src, dst) i =
                if i >= k then NONE
                else
                  let
                    val v = Vector.sub (src, i)
                    val lo = DynArray.sub (intLb, v)
                    val hi = DynArray.sub (intUb, v)
                  in
                    if lo = hi andalso IntInf.>= (lo, zero) andalso IntInf.< (lo, IntInf.fromInt k) then
                      let
                        val j = IntInf.toInt lo
                        val w = Vector.sub (dst, j)
                        val bcs = [(v, true, lo), (v, false, lo)]
                        val ii = IntInf.fromInt i
                      in
                        case tightenLb (w, ii, enfF, bcs) of
                          SOME cf => SOME cf
                        | NONE =>
                            (case tightenUb (w, ii, enfF, bcs) of
                               SOME cf => SOME cf
                             | NONE => channel (src, dst) (i + 1))
                      end
                    else channel (src, dst) (i + 1)
                  end
            in
              if k = 0 then NONE
              else
                case boundAll 0 of
                  SOME cf => SOME cf
                | NONE =>
                    (case channel (direct, inverse) 0 of
                       SOME cf => SOME cf
                     | NONE => channel (inverse, direct) 0)
            end

      fun runPropagator (pid : int) : int list option =
        case DynArray.sub (propDb, pid) of
          PropAmo (enfs, lits) =>
            (case checkEnfs enfs of
               EnfInactive => NONE
             | EnfOpen => NONE
             | EnfUnit (uEnf, enfF) =>
                 let
                   fun findTwo ([], trues) = trues
                     | findTwo (l :: rest, trues) =
                         if litValue l = 1 then findTwo (rest, l :: trues)
                         else findTwo (rest, trues)
                 in
                   case findTwo (lits, []) of
                     a :: b :: _ =>
                       (ignore (enqueueLit (~uEnf, ReasonFixed ((~a) :: (~b) :: enfF))); NONE)
                   | _ => NONE
                 end
             | EnfActive enfF =>
                 let
                   fun scan ([], tOpt) = (NONE, tOpt)
                     | scan (l :: rest, tOpt) =
                         if litValue l = 1 then
                           (case tOpt of
                              SOME prev => (SOME ((~prev) :: (~l) :: enfF), tOpt)
                            | NONE => scan (rest, SOME l))
                         else scan (rest, tOpt)
                 in
                   case scan (lits, NONE) of
                     (SOME cf, _) => SOME cf
                   | (NONE, NONE) => NONE
                   | (NONE, SOME tLit) =>
                       (List.app (fn l =>
                          if l <> tLit andalso litValue l = 0 then
                            ignore (enqueueLit (~l, ReasonFixed ((~tLit) :: enfF)))
                          else ()) lits;
                        NONE)
                 end)
        | PropXor (enfs, lits) =>
            (case checkEnfs enfs of
               EnfInactive => NONE
             | EnfOpen => NONE
             | EnfUnit (uEnf, enfF) =>
                 let
                   fun scan ([], par, falses, unass) = (par, falses, unass)
                     | scan (l :: rest, par, falses, unass) =
                         let val v = litValue l
                         in
                           if v = 1 then scan (rest, not par, (~l) :: falses, unass)
                           else if v = ~1 then scan (rest, par, l :: falses, unass)
                           else scan (rest, par, falses, l :: unass)
                         end
                   val (par, falses, unass) = scan (lits, false, enfF, [])
                 in
                   if List.null unass andalso not par then
                     (ignore (enqueueLit (~uEnf, ReasonFixed falses)); NONE)
                   else NONE
                 end
             | EnfActive enfF =>
                 let
                   fun scan ([], par, falses, unass) = (par, falses, unass)
                     | scan (l :: rest, par, falses, unass) =
                         let val v = litValue l
                         in
                           if v = 1 then scan (rest, not par, (~l) :: falses, unass)
                           else if v = ~1 then scan (rest, par, l :: falses, unass)
                           else scan (rest, par, falses, l :: unass)
                         end
                   val (par, falses, unass) = scan (lits, false, enfF, [])
                 in
                   case unass of
                     [] => if par then NONE else SOME falses
                   | [u] =>
                       let val want = if par then ~u else u
                       in
                         ignore (enqueueLit (want, ReasonFixed falses));
                         NONE
                       end
                   | _ => NONE
                 end)
        | PropLinLeq {enfs, vars, coeffs, rhs} => propLinearLeq (enfs, vars, coeffs, rhs)
        | PropObjUpper {vars, coeffs, cutoff} =>
            (case !cutoff of
               NONE => NONE
             | SOME u => propLinearLeq ([], vars, coeffs, u))
        | PropLinDomain {enfs, vars, coeffs, domain} =>
            (case checkEnfs enfs of
               EnfInactive => NONE
             | EnfOpen => NONE
             | EnfUnit (uEnf, enfF) =>
                 if allFixed vars then
                   let
                     val k = Vector.length vars
                     fun sumV (i, acc) =
                       if i >= k then acc
                       else sumV (i + 1, IntInf.+ (acc, IntInf.* (Vector.sub (coeffs, i), DynArray.sub (intLb, Vector.sub (vars, i)))))
                     val s = sumV (0, zero)
                   in
                     if not (FdDomain.member (domain, s)) then
                       let val (ef, bcs) = allFixedExpl (enfF, vars)
                       in ignore (enqueueLit (~uEnf, ReasonBounds (ef, bcs))); NONE end
                     else NONE
                   end
                 else NONE
             | EnfActive enfF =>
                 if allFixed vars then
                   let
                     val k = Vector.length vars
                     fun sumV (i, acc) =
                       if i >= k then acc
                       else sumV (i + 1, IntInf.+ (acc, IntInf.* (Vector.sub (coeffs, i), DynArray.sub (intLb, Vector.sub (vars, i)))))
                     val s = sumV (0, zero)
                   in
                     if FdDomain.member (domain, s) then NONE
                     else
                       let val (ef, bcs) = allFixedExpl (enfF, vars)
                       in SOME (materializeBoundsList (ef, bcs, DynArray.length trail, curLevel ())) end
                   end
                 else NONE)
        | PropIntProd {enfs, t, x, y} => propIntProd (enfs, t, x, y)
        | PropIntDiv {enfs, t, a, b} => propIntDiv (enfs, t, a, b)
        | PropIntMod {enfs, t, a, b} => propIntMod (enfs, t, a, b)
        | PropLinMax {enfs, t, xs} => propLinMax (enfs, t, xs)
        | PropAllDiff {enfs, xs} => propAllDiff (enfs, xs)
        | PropElement {enfs, idx, tgt, xs} => propElement (enfs, idx, tgt, xs)
        | PropTable {enfs, xs, tuples, negated} => propTable (enfs, xs, tuples, negated)
        | PropInverse {enfs, direct, inverse} => propInverse (enfs, direct, inverse)
        | PropAutomaton {enfs, startingState, finalSet, transMap, xs} =>
            (case checkEnfs enfs of
               EnfActive enfF =>
                 if allFixed xs then
                   let
                     val k = Vector.length xs
                     fun walk (i, st) =
                       if i >= k then InfSet.member (finalSet, st)
                       else
                         let val lbl = DynArray.sub (intLb, Vector.sub (xs, i))
                         in
                           case PairInfMap.find (transMap, (st, lbl)) of
                             NONE => false
                           | SOME nxt => walk (i + 1, nxt)
                         end
                   in
                     if walk (0, startingState) then NONE
                     else
                       let val (ef, bcs) = allFixedExpl (enfF, xs)
                       in SOME (materializeBoundsList (ef, bcs, DynArray.length trail, curLevel ())) end
                   end
                 else NONE
             | _ => NONE)
        | PropNoOverlap {enfs, ivs} =>
            (case checkEnfs enfs of
               EnfActive enfF =>
                 let
                   val k = Vector.length ivs
                   (* Pairwise disjunctive propagation & conflict for present intervals *)
                   fun outer i =
                     if i >= k then NONE
                     else
                       let val a = Vector.sub (ivs, i)
                       in
                         case checkEnfs (#ivEnf a) of
                           EnfActive enfA =>
                             let
                               val saLo = DynArray.sub (intLb, #start a)
                               val saHi = DynArray.sub (intUb, #start a)
                               val eaLo = DynArray.sub (intLb, #endV a)
                               val eaHi = DynArray.sub (intUb, #endV a)
                               fun inner j =
                                 if j >= k then outer (i + 1)
                                 else
                                   let val b = Vector.sub (ivs, j)
                                   in
                                     case checkEnfs (#ivEnf b) of
                                       EnfActive enfB =>
                                         let
                                           val sbLo = DynArray.sub (intLb, #start b)
                                           val sbHi = DynArray.sub (intUb, #start b)
                                           val ebLo = DynArray.sub (intLb, #endV b)
                                           val ebHi = DynArray.sub (intUb, #endV b)
                                           val allE = enfF @ enfA @ enfB
                                         in
                                           if IntInf.> (eaLo, sbHi) andalso IntInf.> (ebLo, saHi) then
                                             (* Neither a <= b nor b <= a possible -> conflict! *)
                                             SOME (materializeBoundsList (allE,
                                               [(#endV a, true, eaLo), (#start b, false, sbHi),
                                                (#endV b, true, ebLo), (#start a, false, saHi)],
                                               DynArray.length trail, curLevel ()))
                                           else if IntInf.> (eaLo, sbHi) then
                                             (* b must precede a: eb <= sa *)
                                             (case tightenLb (#start a, ebLo, allE,
                                                    [(#endV a, true, eaLo), (#start b, false, sbHi), (#endV b, true, ebLo)]) of
                                                SOME cf => SOME cf
                                              | NONE =>
                                                  (case tightenUb (#endV b, saHi, allE,
                                                         [(#endV a, true, eaLo), (#start b, false, sbHi), (#start a, false, saHi)]) of
                                                     SOME cf => SOME cf
                                                   | NONE => inner (j + 1)))
                                           else if IntInf.> (ebLo, saHi) then
                                             (* a must precede b: ea <= sb *)
                                             (case tightenLb (#start b, eaLo, allE,
                                                    [(#endV b, true, ebLo), (#start a, false, saHi), (#endV a, true, eaLo)]) of
                                                SOME cf => SOME cf
                                              | NONE =>
                                                  (case tightenUb (#endV a, sbHi, allE,
                                                         [(#endV b, true, ebLo), (#start a, false, saHi), (#start b, false, sbHi)]) of
                                                     SOME cf => SOME cf
                                                   | NONE => inner (j + 1)))
                                           else inner (j + 1)
                                         end
                                     | _ => inner (j + 1)
                                   end
                             in inner (i + 1) end
                         | _ => outer (i + 1)
                       end
                 in outer 0 end
             | _ => NONE)
        | PropNoOverlap2D {enfs, boxes} =>
            (case checkEnfs enfs of
               EnfActive enfF =>
                 let
                   val k = Vector.length boxes
                   fun boxFixed b =
                     DynArray.sub (intLb, #sx b) = DynArray.sub (intUb, #sx b)
                     andalso DynArray.sub (intLb, #ex b) = DynArray.sub (intUb, #ex b)
                     andalso DynArray.sub (intLb, #sy b) = DynArray.sub (intUb, #sy b)
                     andalso DynArray.sub (intLb, #ey b) = DynArray.sub (intUb, #ey b)
                   fun outer i =
                     if i >= k then NONE
                     else
                       let val a = Vector.sub (boxes, i)
                       in
                         case (checkEnfs (#xEnf a), checkEnfs (#yEnf a)) of
                           (EnfActive exA, EnfActive eyA) =>
                             if not (boxFixed a) then outer (i + 1)
                             else
                               let
                                 val x1 = DynArray.sub (intLb, #sx a) val X1 = DynArray.sub (intLb, #ex a)
                                 val y1 = DynArray.sub (intLb, #sy a) val Y1 = DynArray.sub (intLb, #ey a)
                                 fun inner j =
                                   if j >= k then outer (i + 1)
                                   else
                                     let val b = Vector.sub (boxes, j)
                                     in
                                       case (checkEnfs (#xEnf b), checkEnfs (#yEnf b)) of
                                         (EnfActive exB, EnfActive eyB) =>
                                           if boxFixed b then
                                             let
                                               val x2 = DynArray.sub (intLb, #sx b) val X2 = DynArray.sub (intLb, #ex b)
                                               val y2 = DynArray.sub (intLb, #sy b) val Y2 = DynArray.sub (intLb, #ey b)
                                             in
                                               if rectsOverlap (x1, X1, y1, Y1, x2, X2, y2, Y2) then
                                                 let
                                                   val allE = enfF @ exA @ eyA @ exB @ eyB
                                                   val vs = Vector.fromList [#sx a, #ex a, #sy a, #ey a, #sx b, #ex b, #sy b, #ey b]
                                                   val (ef, bcs) = allFixedExpl (allE, vs)
                                                 in SOME (materializeBoundsList (ef, bcs, DynArray.length trail, curLevel ())) end
                                               else inner (j + 1)
                                             end
                                           else inner (j + 1)
                                       | _ => inner (j + 1)
                                     end
                               in inner (i + 1) end
                         | _ => outer (i + 1)
                       end
                 in outer 0 end
             | _ => NONE)
        | PropCumulative {enfs, cap, tasks} =>
            (case checkEnfs enfs of
               EnfActive enfF =>
                 (case tightenLb (cap, zero, enfF, []) of
                    SOME cf => SOME cf
                  | NONE =>
                      let
                        val k = Vector.length tasks
                        fun allTaskFixed i =
                          if i >= k then true
                          else
                            let val tk = Vector.sub (tasks, i)
                            in
                              case checkEnfs (#ivEnf tk) of
                                EnfInactive => allTaskFixed (i + 1)
                              | EnfActive _ =>
                                  DynArray.sub (intLb, #start tk) = DynArray.sub (intUb, #start tk)
                                  andalso DynArray.sub (intLb, #size tk) = DynArray.sub (intUb, #size tk)
                                  andalso DynArray.sub (intLb, #demand tk) = DynArray.sub (intUb, #demand tk)
                                  andalso allTaskFixed (i + 1)
                              | _ => false
                            end
                      in
                        if DynArray.sub (intLb, cap) = DynArray.sub (intUb, cap) andalso allTaskFixed 0 then
                          let
                            val capV = DynArray.sub (intLb, cap)
                            fun collect (i, evs, effE, effVs) =
                              if i >= k then (evs, effE, effVs)
                              else
                                let val tk = Vector.sub (tasks, i)
                                in
                                  case checkEnfs (#ivEnf tk) of
                                    EnfActive eTk =>
                                      let
                                        val s = DynArray.sub (intLb, #start tk)
                                        val d = DynArray.sub (intLb, #size tk)
                                        val dem = DynArray.sub (intLb, #demand tk)
                                      in
                                        if d = zero orelse dem = zero then
                                          collect (i + 1, evs, eTk @ effE, #start tk :: #size tk :: #demand tk :: effVs)
                                        else
                                          collect (i + 1,
                                            (s, dem) :: (IntInf.+ (s, d), IntInf.~ dem) :: evs,
                                            eTk @ effE,
                                            #start tk :: #size tk :: #demand tk :: effVs)
                                      end
                                  | _ => collect (i + 1, evs, effE, effVs)
                                end
                            val (evs, allE, allVs) = collect (0, [], enfF, [cap])
                            fun cmpEv ((t1, d1), (t2, d2)) =
                              case IntInf.compare (t1, t2) of EQUAL => IntInf.compare (d1, d2) | ord => ord
                            fun sweep ([], _) = NONE
                              | sweep ((_, d) :: rest, load) =
                                  let val l' = IntInf.+ (load, d)
                                  in
                                    if IntInf.> (l', capV) then
                                      let val (ef, bcs) = allFixedExpl (allE, Vector.fromList allVs)
                                      in SOME (materializeBoundsList (ef, bcs, DynArray.length trail, curLevel ())) end
                                    else sweep (rest, l')
                                  end
                          in sweep (ListSort.sort cmpEv evs, zero) end
                        else NONE
                      end)
             | _ => NONE)
        | PropReservoir {enfs, minLevel, maxLevel, times, changes, actives} =>
            (case checkEnfs enfs of
               EnfActive enfF =>
                 let
                   val k = Vector.length times
                   fun allReady i =
                     if i >= k then true
                     else
                       let
                         val actOk =
                           case Vector.sub (actives, i) of
                             NONE => true
                           | SOME l => litValue l <> 0
                       in
                         actOk
                         andalso DynArray.sub (intLb, Vector.sub (times, i)) = DynArray.sub (intUb, Vector.sub (times, i))
                         andalso DynArray.sub (intLb, Vector.sub (changes, i)) = DynArray.sub (intUb, Vector.sub (changes, i))
                         andalso allReady (i + 1)
                       end
                 in
                   if allReady 0 then
                     let
                       fun collect (i, acc, lF, vs) =
                         if i >= k then (acc, lF, vs)
                         else
                           let
                             val active =
                               case Vector.sub (actives, i) of
                                 NONE => (true, lF)
                               | SOME l => if litValue l = 1 then (true, (~l) :: lF) else (false, l :: lF)
                           in
                             if not (#1 active) then collect (i + 1, acc, #2 active, vs)
                             else
                               let
                                 val tv = Vector.sub (times, i)
                                 val cv = Vector.sub (changes, i)
                                 val t = DynArray.sub (intLb, tv)
                                 val d = DynArray.sub (intLb, cv)
                                 val prev = Option.getOpt (InfMap.find (acc, t), zero)
                               in collect (i + 1, InfMap.insert (acc, t, IntInf.+ (prev, d)), #2 active, tv :: cv :: vs) end
                           end
                       val (deltas, allF, allVs) = collect (0, InfMap.empty, enfF, [])
                       fun walk ([], _) = NONE
                         | walk ((_, d) :: rest, lvl) =
                             let val lvl' = IntInf.+ (lvl, d)
                             in
                               if IntInf.< (lvl', minLevel) orelse IntInf.> (lvl', maxLevel) then
                                 let val (ef, bcs) = allFixedExpl (allF, Vector.fromList allVs)
                                 in SOME (materializeBoundsList (ef, bcs, DynArray.length trail, curLevel ())) end
                               else walk (rest, lvl')
                             end
                     in walk (InfMap.toList deltas, zero) end
                   else NONE
                 end
             | _ => NONE)
        | PropCircuit {enfs, tails, heads, lits} =>
            (case checkEnfs enfs of
               EnfActive enfF =>
                 let
                   fun litRefVal lr =
                     case lr of ConstTrue => 1 | ConstFalse => ~1 | Lit l => litValue l
                 in
                   if Vector.all (fn lr => litRefVal lr <> 0) lits then
                     let
                       val k = Vector.length tails
                       val allF =
                         Vector.foldl (fn (lr, acc) =>
                           case lr of
                             Lit l => (if litValue l = 1 then ~l else l) :: acc
                           | _ => acc) enfF lits
                       fun scan (i, nodes, nexts) =
                         if i >= k then (true, nodes, nexts)
                         else
                           let
                             val t = Vector.sub (tails, i)
                             val h = Vector.sub (heads, i)
                             val nodes' = IntSet.add (IntSet.add (nodes, t), h)
                           in
                             if litRefVal (Vector.sub (lits, i)) <> 1 then scan (i + 1, nodes', nexts)
                             else if IntMap.member (nexts, t) then (false, nodes', nexts)
                             else scan (i + 1, nodes', IntMap.insert (nexts, t, h))
                           end
                       val (ok1, nodes, nexts) = scan (0, IntSet.empty, IntMap.empty)
                       val ok =
                         if not ok1 then false
                         else
                           let
                             fun cnt ([], cs, st) = (true, cs, st)
                               | cnt (u :: rest, cs, st) =
                                   (case IntMap.find (nexts, u) of
                                      NONE => (false, cs, st)
                                    | SOME v => if v = u then cnt (rest, cs, st) else cnt (rest, cs + 1, SOME u))
                             val (ok2, cycSz, stOpt) = cnt (IntSet.toList nodes, 0, NONE)
                           in
                             if not ok2 then false
                             else
                               case stOpt of
                                 NONE => true
                               | SOME s0 =>
                                   let
                                     fun follow (cur, vis, c) =
                                       if IntSet.member (vis, cur) then cur = s0 andalso c = cycSz
                                       else
                                         case IntMap.find (nexts, cur) of
                                           NONE => false
                                         | SOME nxt => follow (nxt, IntSet.add (vis, cur), c + 1)
                                   in follow (s0, IntSet.empty, 0) end
                           end
                     in if ok then NONE else SOME allF end
                   else NONE
                 end
             | _ => NONE)
        | PropRoutes {enfs, tails, heads, lits} =>
            (case checkEnfs enfs of
               EnfActive enfF =>
                 let
                   fun litRefVal lr =
                     case lr of ConstTrue => 1 | ConstFalse => ~1 | Lit l => litValue l
                 in
                   if Vector.all (fn lr => litRefVal lr <> 0) lits then
                     let
                       val k = Vector.length tails
                       val allF =
                         Vector.foldl (fn (lr, acc) =>
                           case lr of
                             Lit l => (if litValue l = 1 then ~l else l) :: acc
                           | _ => acc) enfF lits
                       val numNodes =
                         let fun mx (i, a) = if i >= k then a else mx (i + 1, Int.max (a, Int.max (1 + Vector.sub (tails, i), 1 + Vector.sub (heads, i))))
                         in mx (0, 0) end
                       val ok =
                         if numNodes = 0 then true
                         else
                           let
                             val nextA = Array.array (numNodes, ~1)
                             val hasIn = Array.array (numNodes, false)
                             val hasOut = Array.array (numNodes, false)
                             fun scan (i, used, selfs, deps) =
                               if i >= k then (true, used, selfs, deps)
                               else if litRefVal (Vector.sub (lits, i)) <> 1 then scan (i + 1, used, selfs, deps)
                               else
                                 let val t = Vector.sub (tails, i) val h = Vector.sub (heads, i)
                                 in
                                   if (t <> 0 andalso Array.sub (hasOut, t)) orelse (h <> 0 andalso Array.sub (hasIn, h)) then
                                     (false, used, selfs, deps)
                                   else
                                     (if t <> 0 then Array.update (hasOut, t, true) else ();
                                      if h <> 0 then Array.update (hasIn, h, true) else ();
                                      if t = h then
                                        if t = 0 then (false, used, selfs, deps)
                                        else scan (i + 1, used, selfs + 1, deps)
                                      else if t = 0 then scan (i + 1, used + 1, selfs, h :: deps)
                                      else (Array.update (nextA, t, h); scan (i + 1, used + 1, selfs, deps)))
                                 end
                             val (ok1, used, selfs, deps) = scan (0, 0, 0, [])
                             fun traceRoute (cur, steps) =
                               if steps > used + 1 then NONE
                               else if cur = 0 then SOME steps
                               else
                                 let val nxt = Array.sub (nextA, cur)
                                 in if nxt < 0 then NONE else traceRoute (nxt, steps + 1) end
                             fun traceAll ([], acc) = SOME acc
                               | traceAll (s :: rest, acc) =
                                   (case traceRoute (s, 1) of NONE => NONE | SOME c => traceAll (rest, acc + c))
                           in
                             ok1 andalso
                             (case traceAll (deps, 0) of
                                NONE => false
                              | SOME cnt => cnt = used andalso cnt - List.length deps + 1 + selfs = numNodes)
                           end
                     in if ok then NONE else SOME allF end
                   else NONE
                 end
             | _ => NONE)

      (* ---- 2-Watched-Literals SAT + Integer Propagator Loop ---- *)

      fun propagate () : int list option =
        let
          fun drainSat () : int list option =
            if !qhead >= DynArray.length trail then NONE
            else
              let
                val p = DynArray.sub (trail, !qhead)
                val () = qhead := !qhead + 1
                val () = statBinProps := !statBinProps + 1
              in
                case syncBoundOnLit p of
                  SOME cf => SOME cf
                | NONE =>
                    let
                      val ws = watchListGet p
                      val () = watchListSet (p, [])
                      fun walk ([], kept) = (watchListSet (p, List.revAppend (kept, watchListGet p)); NONE)
                        | walk (cid :: rest, kept) =
                            let
                              val {lits, ...} = DynArray.sub (clauseDb, cid)
                              val falseLit = ~p
                              val () =
                                if Array.sub (lits, 0) = falseLit then
                                  (Array.update (lits, 0, Array.sub (lits, 1));
                                   Array.update (lits, 1, falseLit))
                                else ()
                              val first = Array.sub (lits, 0)
                            in
                              if litValue first = 1 then
                                walk (rest, cid :: kept)
                              else
                                let
                                  val clLen = Array.length lits
                                  fun findRepl i =
                                    if i >= clLen then NONE
                                    else if litValue (Array.sub (lits, i)) <> ~1 then SOME i
                                    else findRepl (i + 1)
                                in
                                  case findRepl 2 of
                                    SOME idx =>
                                      let val rep = Array.sub (lits, idx)
                                      in
                                        Array.update (lits, 1, rep);
                                        Array.update (lits, idx, falseLit);
                                        addWatch (~rep, cid);
                                        walk (rest, kept)
                                      end
                                  | NONE =>
                                      if litValue first = ~1 then
                                        (* Conflict on clause cid *)
                                        let
                                          val () = watchListSet (p, List.revAppend (kept, cid :: rest @ watchListGet p))
                                          val cfLits = Array.foldr (op ::) [] lits
                                        in
                                          SOME cfLits
                                        end
                                      else
                                        (ignore (enqueueLit (first, ReasonClause cid));
                                         walk (rest, cid :: kept))
                                end
                            end
                    in
                      case walk (ws, []) of
                        SOME cf => SOME cf
                      | NONE => drainSat ()
                    end
              end

          fun loop () : int list option =
            case drainSat () of
              SOME cf => SOME cf
            | NONE =>
                (case Queue.dequeue (!propQueue) of
                   NONE => NONE
                 | SOME (pid, q') =>
                     (propQueue := q';
                      DynArray.update (propInQ, pid, false);
                      case runPropagator pid of
                        SOME cf => SOME cf
                      | NONE => loop ()))
        in
          loop ()
        end

      (* ---- Backtracking ---- *)

      fun backtrackTo (targetLvl : int) : unit =
        let
          val cur = curLevel ()
        in
          if cur <= targetLvl then ()
          else
            let
              (* 1. Undo SAT main trail *)
              val limTrail = DynArray.sub (trailLim, targetLvl)
              fun undoSat () =
                if DynArray.length trail <= limTrail then ()
                else
                  let
                    val l = valOf (DynArray.pop trail)
                    val sv = satVar l
                  in
                    DynArray.update (satVal, sv, 0);
                    DynArray.update (satLvl, sv, ~1);
                    DynArray.update (satPos, sv, ~1);
                    DynArray.update (satReason, sv, NoReason);
                    undoSat ()
                  end
              val () = undoSat ()
              val () = DynArray.truncate (trailLim, targetLvl)
              val () = qhead := DynArray.length trail

              (* 2. Undo extra relaxed literals created at levels > targetLvl *)
              fun undoExtra dl =
                if dl <= targetLvl then ()
                else
                  (if dl < DynArray.length extraUndoByLvl then
                     (List.app (fn sv =>
                        (DynArray.update (satVal, sv, 0);
                         DynArray.update (satLvl, sv, ~1);
                         DynArray.update (satPos, sv, ~1);
                         DynArray.update (satReason, sv, NoReason))) (DynArray.sub (extraUndoByLvl, dl));
                      DynArray.update (extraUndoByLvl, dl, []))
                   else ();
                   undoExtra (dl - 1))
              val () = undoExtra cur

              (* 3. Undo integer trail *)
              val limInt = DynArray.sub (intTrailLim, targetLvl)
              fun undoInt () =
                if DynArray.length intTrail <= limInt then ()
                else
                  let val (v, isLo) = valOf (DynArray.pop intTrail)
                  in
                    if isLo then
                      let val rest = tl (DynArray.sub (intLbHist, v))
                      in
                        DynArray.update (intLbHist, v, rest);
                        DynArray.update (intLb, v, #1 (hd rest))
                      end
                    else
                      let val rest = tl (DynArray.sub (intUbHist, v))
                      in
                        DynArray.update (intUbHist, v, rest);
                        DynArray.update (intUb, v, #1 (hd rest))
                      end;
                    undoInt ()
                  end
              val () = undoInt ()
              val () = DynArray.truncate (intTrailLim, targetLvl)

              (* 4. Clear propagator queue *)
              fun clearQ () =
                case Queue.dequeue (!propQueue) of
                  NONE => ()
                | SOME (pid, q') =>
                    (propQueue := q';
                     DynArray.update (propInQ, pid, false);
                     clearQ ())
              val () = clearQ ()
            in
              ()
            end
        end

      fun newDecisionLevel () : unit =
        (DynArray.push (trailLim, DynArray.length trail);
         DynArray.push (intTrailLim, DynArray.length intTrail);
         ensureExtraUndoLvl (curLevel ()))

      (* ---- EVSIDS Activity Bump & Decay ---- *)

      fun bumpVar (sv : int) : unit =
        let
          val nv = DynArray.sub (satAct, sv) + !varInc
        in
          DynArray.update (satAct, sv, nv);
          if nv > 1.0e100 then
            let
              val n = DynArray.length satAct
              fun rescale i =
                if i >= n then ()
                else (DynArray.update (satAct, i, DynArray.sub (satAct, i) * 1.0e~100); rescale (i + 1))
            in rescale 1; varInc := !varInc * 1.0e~100 end
          else ()
        end

      fun decayVars () : unit = varInc := !varInc * (1.0 / 0.95)

      (* ---- 1-UIP Conflict Analysis with Relaxed Literal Resolution ---- *)

      (* Resolve a conflict list of FALSE literals at curLevel > 0.
         Handles conflicts whose effective highest level `effDl` is <= curLevel.
         Returns (learntClause with asserting UIP at index 0, backtrackLevel, lbd). *)
      fun analyzeConflict (cfLits : int list) : int list * int * int =
        let
          val effDl =
            List.foldl (fn (l, acc) => Int.max (acc, DynArray.sub (satLvl, satVar l))) 0 cfLits
        in
          if effDl <= 0 then ([], 0, 0)
          else
            let
              val seen = ref IntSet.empty
              val learntRev = ref ([] : int list)
              val countAtCur = ref 0

              (* Add a FALSE literal `l` to the conflict set; follow ReasonImpliedBy if pos = ~1 at effDl! *)
              fun processLit (l : int) : unit =
                let
                  val sv = satVar l
                  val lv = DynArray.sub (satLvl, sv)
                in
                  if lv <= 0 orelse IntSet.member (!seen, sv) then ()
                  else if lv = effDl andalso DynArray.sub (satPos, sv) < 0 then
                    (seen := IntSet.add (!seen, sv);
                     case DynArray.sub (satReason, sv) of
                       ReasonImpliedBy bLit => processLit (~bLit)
                     | _ => ())
                  else
                    (seen := IntSet.add (!seen, sv);
                     bumpVar sv;
                     if lv = effDl then countAtCur := !countAtCur + 1
                     else learntRev := l :: !learntRev)
                end

              val () = List.app processLit cfLits

              (* Scan backwards along main trail (skipping entries above effDl) until countAtCur = 1 *)
              fun resolveBack (idx : int) : int =
                if idx < 0 then 0
                else
                  let
                    val p = DynArray.sub (trail, idx)
                    val sv = satVar p
                  in
                    if DynArray.sub (satLvl, sv) > effDl orelse not (IntSet.member (!seen, sv)) then
                      resolveBack (idx - 1)
                    else if !countAtCur <= 1 then ~p
                    else
                      let
                        val () = countAtCur := !countAtCur - 1
                        val r = DynArray.sub (satReason, sv)
                        val () =
                          case r of
                            NoReason => ()
                          | ReasonClause cid =>
                              let val {lits, ...} = DynArray.sub (clauseDb, cid)
                              in
                                Array.app (fn ql => if satVar ql <> sv then processLit ql else ()) lits
                              end
                          | ReasonFixed fls => List.app processLit fls
                          | ReasonBounds (fls, bcs) =>
                              let val mLits = materializeBoundsList (fls, bcs, idx, effDl)
                              in List.app processLit mLits end
                          | ReasonImpliedBy bLit => processLit (~bLit)
                      in
                        resolveBack (idx - 1)
                      end
                  end

              val uipLit = resolveBack (DynArray.length trail - 1)
              val restLits = !learntRev
              val () = decayVars ()
            in
              if uipLit = 0 then ([], 0, 0)
              else
                case restLits of
                  [] => ([uipLit], 0, 1)
                | _ =>
                    let
                      fun findMax ([], bestL, bestLvl, acc) = (bestL, bestLvl, acc)
                        | findMax (l :: ls, bestL, bestLvl, acc) =
                            let val lv = DynArray.sub (satLvl, satVar l)
                            in
                              if lv > bestLvl then findMax (ls, l, lv, bestL :: acc)
                              else findMax (ls, bestL, bestLvl, l :: acc)
                            end
                      val (secondLit, btLvl, tailLits) =
                        findMax (tl restLits, hd restLits, DynArray.sub (satLvl, satVar (hd restLits)), [])
                      val full = uipLit :: secondLit :: tailLits
                      val lvlSet =
                        List.foldl (fn (l, s) => IntSet.add (s, DynArray.sub (satLvl, satVar l)))
                                   (IntSet.singleton effDl) restLits
                    in
                      (full, btLvl, IntSet.size lvlSet)
                    end
            end
        end

      (* ---- Assumption Core Extraction ---- *)

      fun extractCore (cfLits : int list, isAssumpVar : int -> bool) : int list =
        let
          val seen = ref IntSet.empty
          val coreRev = ref ([] : int list)

          fun addLit (l : int) : unit =
            let
              val sv = satVar l
              val lv = DynArray.sub (satLvl, sv)
            in
              if lv <= 0 orelse IntSet.member (!seen, sv) then ()
              else
                (seen := IntSet.add (!seen, sv);
                 if DynArray.sub (satPos, sv) < 0 then
                   (case DynArray.sub (satReason, sv) of
                      ReasonImpliedBy bLit => addLit (~bLit)
                    | _ => ())
                 else if isAssumpVar sv andalso (case DynArray.sub (satReason, sv) of NoReason => true | _ => false) then
                   coreRev := (~l) :: !coreRev
                 else ())
            end

          val () = List.app addLit cfLits

          fun walkBack idx =
            if idx < 0 then ()
            else
              let
                val p = DynArray.sub (trail, idx)
                val sv = satVar p
              in
                if not (IntSet.member (!seen, sv)) then walkBack (idx - 1)
                else
                  let val r = DynArray.sub (satReason, sv)
                  in
                    (case r of
                       NoReason =>
                         if isAssumpVar sv then
                           if List.exists (fn x => x = p) (!coreRev) then ()
                           else coreRev := p :: !coreRev
                         else ()
                     | ReasonClause cid =>
                         let val {lits, ...} = DynArray.sub (clauseDb, cid)
                         in Array.app (fn ql => if satVar ql <> sv then addLit ql else ()) lits end
                     | ReasonFixed fls => List.app addLit fls
                     | ReasonBounds (fls, bcs) =>
                         List.app addLit (materializeBoundsList (fls, bcs, idx, DynArray.sub (satLvl, sv)))
                     | ReasonImpliedBy bLit => addLit (~bLit));
                    walkBack (idx - 1)
                  end
              end
          val () = walkBack (DynArray.length trail - 1)
        in
          List.rev (!coreRev)
        end

      (* ---- Compile Model Constraints into Engine ---- *)

      fun registerProp (p : prop_kind, intVars : int list, satVars : int list) : unit =
        let
          val pid = DynArray.length propDb
          val () = DynArray.push (propDb, p)
          val () = DynArray.push (propInQ, false)
          val uniqInts = ListSort.sortUnique Int.compare intVars
          val uniqSats = ListSort.sortUnique Int.compare satVars
          val () = List.app (fn v =>
            DynArray.update (intPropWatch, v, pid :: DynArray.sub (intPropWatch, v))) uniqInts
          val () = List.app (fn sv =>
            DynArray.update (satPropWatch, sv, pid :: DynArray.sub (satPropWatch, sv))) uniqSats
        in
          enqueueProp pid
        end

      fun addInputClause (lrefs : lit_ref list) : unit =
        let
          fun simp ([], acc) = SOME (List.rev acc)
            | simp (ConstTrue :: _, _) = NONE
            | simp (ConstFalse :: rest, acc) = simp (rest, acc)
            | simp (Lit l :: rest, acc) =
                let val lv = litValue l
                in
                  if lv = 1 then NONE
                  else if lv = ~1 then simp (rest, acc)
                  else if List.exists (fn x => x = ~l) acc then NONE
                  else if List.exists (fn x => x = l) acc then simp (rest, acc)
                  else simp (rest, l :: acc)
                end
        in
          case simp (lrefs, []) of
            NONE => ()
          | SOME [] => rootUnsat := true
          | SOME [u] =>
              if not (enqueueLit (u, NoReason)) then rootUnsat := true else ()
          | SOME ls => ignore (addClauseRaw (ls, false, List.length ls))
        end

      fun resolveEnfs (enfs : M.lit vector) : int list option =
        let
          val k = Vector.length enfs
          fun go (i, acc) =
            if i >= k then SOME (List.rev acc)
            else
              case modelLitRef (Vector.sub (enfs, i)) of
                ConstFalse => NONE (* constraint permanently disabled *)
              | ConstTrue => go (i + 1, acc)
              | Lit l => go (i + 1, l :: acc)
        in go (0, []) end

      fun normalizeLinear (vs : M.var_id vector, cs : IntInf.int vector)
          : int vector * IntInf.int vector =
        let
          val k = Vector.length vs
          fun go (i, acc) =
            if i >= k then acc
            else
              let
                val r = Vector.sub (vs, i)
                val c0 = Vector.sub (cs, i)
                val v = M.litVar r
                val c = if r >= 0 then c0 else IntInf.~ c0
              in
                if c = zero then go (i + 1, acc)
                else
                  let
                    val prev = Option.getOpt (IntMap.find (acc, v), zero)
                    val nxt = IntInf.+ (prev, c)
                  in go (i + 1, if nxt = zero then IntMap.remove (acc, v) else IntMap.insert (acc, v, nxt)) end
              end
          val pairs = IntMap.toList (go (0, IntMap.empty))
        in
          (Vector.fromList (List.map #1 pairs), Vector.fromList (List.map #2 pairs))
        end

      (* Exact LP rows collected for CpLpCuts *)
      val lpRowsRev = ref ([] : CpLpCuts.exact_row list)

      fun postLinearLeq (enfs : int list, vs : int vector, cs : IntInf.int vector, rhs : IntInf.int) : unit =
        let val k = Vector.length vs
        in
          if k = 0 then
            if IntInf.>= (rhs, zero) then ()
            else
              case enfs of
                [] => rootUnsat := true
              | _ => addInputClause (List.map (fn e => Lit (~e)) enfs)
          else
            let
              (* GCD tighten when unenforced *)
              val (cs', rhs') =
                if List.null enfs then
                  let val g = Vector.foldl (fn (c, acc) => Rational.gcd (acc, IntInf.abs c)) zero cs
                  in
                    if IntInf.> (g, one) then
                      (Vector.map (fn c => IntInf.quot (c, g)) cs, IntInf.div (rhs, g))
                    else (cs, rhs)
                  end
                else (cs, rhs)
              val vList = Vector.foldr (op ::) [] vs
              val sList = List.map satVar enfs
            in
              registerProp (PropLinLeq {enfs = enfs, vars = vs, coeffs = cs', rhs = rhs'}, vList, sList)
            end
        end

      fun postLinearDomain (enfs : int list, vs : int vector, cs : IntInf.int vector, dom : FdDomain.t) : unit =
        let
          val (vs', cs') = normalizeLinear (vs, cs)
        in
          if FdDomain.isEmpty dom then
            (case enfs of
               [] => rootUnsat := true
             | _ => addInputClause (List.map (fn e => Lit (~e)) enfs))
          else
            let
              val dMin = FdDomain.min dom
              val dMax = FdDomain.max dom
              val () =
                case dMax of
                  FdDomain.Finite u => postLinearLeq (enfs, vs', cs', u)
                | _ => ()
              val () =
                case dMin of
                  FdDomain.Finite l => postLinearLeq (enfs, vs', Vector.map IntInf.~ cs', IntInf.~ l)
                | _ => ()
              val () =
                if List.length (FdDomain.intervals dom) >= 2 then
                  registerProp (PropLinDomain {enfs = enfs, vars = vs', coeffs = cs', domain = dom},
                                Vector.foldr (op ::) [] vs', List.map satVar enfs)
                else ()
              val () =
                if List.null enfs andalso Vector.length vs' > 0 then
                  let
                    val lbOpt = case dMin of FdDomain.Finite l => SOME l | _ => NONE
                    val ubOpt = case dMax of FdDomain.Finite u => SOME u | _ => NONE
                  in
                    lpRowsRev := {vars = vs', coeffs = cs', lb = lbOpt, ub = ubOpt} :: !lpRowsRev
                  end
                else ()
            in () end
        end

      (* Materialize a LinearExpr into a single integer variable index *)
      fun materializeExpr (e : M.linear_expr) : int =
        let
          val (vs, cs) = normalizeLinear (#vars e, #coeffs e)
          val off = #offset e
        in
          if Vector.length vs = 1 andalso Vector.sub (cs, 0) = one andalso off = zero then
            Vector.sub (vs, 0)
          else
            let
              (* Compute exact enclosing domain *)
              val k = Vector.length vs
              fun calcDom (i, acc) =
                if i >= k then acc
                else
                  let
                    val v = Vector.sub (vs, i)
                    val c = Vector.sub (cs, i)
                  in calcDom (i + 1, FdDomain.add (acc, FdDomain.scale (c, DynArray.sub (intInitDom, v)))) end
              val d = calcDom (0, FdDomain.singleton off)
              val auxV = addIntVarRaw d
              val () =
                if k > 0 then
                  let
                    val vsEq = Vector.concat [vs, Vector.fromList [auxV]]
                    val csEq = Vector.concat [cs, Vector.fromList [negOne]]
                  in
                    postLinearDomain ([], vsEq, csEq, FdDomain.singleton (IntInf.~ off))
                  end
                else ()
            in
              auxV
            end
        end

      (* Pre-materialize intervals so NoOverlap/NoOverlap2D/Cumulative can look them up *)
      type compiled_interval = {ivEnf : int list, start : int, size : int, endV : int}
      val compiledIntervals = Array.array (Vector.length origCons, NONE : compiled_interval option)

      val () = Vector.appi (fn (cid, spec) =>
        case #kind spec of
          M.Interval {start, endExpr, size} =>
            (case resolveEnfs (#enforcementLiterals spec) of
               NONE => ()
             | SOME enfs =>
                 let
                   val sV = materializeExpr start
                   val szV = materializeExpr size
                   val eV = materializeExpr endExpr
                 in
                   Array.update (compiledIntervals, cid, SOME {ivEnf = enfs, start = sV, size = szV, endV = eV});
                   (* Enforce enfs => size >= 0 and start + size - end = 0 *)
                   postLinearDomain (enfs, Vector.fromList [szV], Vector.fromList [one],
                                     FdDomain.interval (FdDomain.Finite zero, FdDomain.PosInf));
                   postLinearDomain (enfs, Vector.fromList [sV, szV, eV], Vector.fromList [one, one, negOne],
                                     FdDomain.singleton zero)
                 end)
        | _ => ()) origCons

      (* Compile all constraints *)
      val () = Vector.app (fn spec =>
        case resolveEnfs (#enforcementLiterals spec) of
          NONE => ()
        | SOME enfs =>
            let
              val enfNegs = List.map (fn e => Lit (~e)) enfs
              val enfSats = List.map satVar enfs
              fun addLpBoolClause (lits : lit_ref list) =
                if List.null enfs then
                  let
                    fun go ([], vsAcc, csAcc, rhsAcc) =
                          if List.null vsAcc then ()
                          else
                            lpRowsRev := {
                              vars = Vector.fromList vsAcc,
                              coeffs = Vector.fromList csAcc,
                              lb = SOME rhsAcc,
                              ub = NONE
                            } :: !lpRowsRev
                      | go (ConstTrue :: _, _, _, _) = ()
                      | go (ConstFalse :: rest, vsA, csA, rA) = go (rest, vsA, csA, rA)
                      | go (Lit l :: rest, vsA, csA, rA) =
                          (case DynArray.sub (satKind, satVar l) of
                             BoundGe (v, thresh) =>
                               if thresh = one andalso DynArray.sub (intInitLb, v) = zero
                                  andalso DynArray.sub (intInitUb, v) = one then
                                 if l > 0 then go (rest, v :: vsA, one :: csA, rA)
                                 else go (rest, v :: vsA, negOne :: csA, IntInf.- (rA, one))
                               else ()
                           | AuxBool => ())
                  in go (lits, [], [], one) end
                else ()
            in
              case #kind spec of
                M.BoolOr ls =>
                  let val lrs = Vector.foldr (fn (l, a) => modelLitRef l :: a) [] ls
                  in
                    addInputClause (enfNegs @ lrs);
                    addLpBoolClause lrs
                  end
              | M.BoolAnd ls =>
                  Vector.app (fn l => addInputClause (enfNegs @ [modelLitRef l])) ls
              | M.AtMostOne ls =>
                  let
                    val trues = ref 0
                    val activeLits = ref ([] : int list)
                    val () = Vector.app (fn l =>
                      case modelLitRef l of
                        ConstTrue => trues := !trues + 1
                      | ConstFalse => ()
                      | Lit sl => activeLits := sl :: !activeLits) ls
                    val act = List.rev (!activeLits)
                  in
                    if !trues >= 2 then addInputClause enfNegs
                    else if !trues = 1 then
                      List.app (fn sl => addInputClause (enfNegs @ [Lit (~sl)])) act
                    else if List.length act <= 6 then
                      let
                        fun pairs [] = ()
                          | pairs (a :: rest) =
                              (List.app (fn b => addInputClause (enfNegs @ [Lit (~a), Lit (~b)])) rest;
                               pairs rest)
                      in pairs act end
                    else
                      registerProp (PropAmo (enfs, act), [], enfSats @ List.map satVar act);
                    (* Add LP relaxation sum x_i <= 1 when unenforced *)
                    if List.null enfs andalso !trues = 0 andalso List.length act >= 2 then
                      let
                        fun collect ([], vsA, csA, rhsA) =
                              lpRowsRev := {vars = Vector.fromList vsA, coeffs = Vector.fromList csA,
                                            lb = NONE, ub = SOME rhsA} :: !lpRowsRev
                          | collect (sl :: rest, vsA, csA, rhsA) =
                              (case DynArray.sub (satKind, satVar sl) of
                                 BoundGe (v, thresh) =>
                                   if thresh = one andalso DynArray.sub (intInitLb, v) = zero
                                      andalso DynArray.sub (intInitUb, v) = one then
                                     if sl > 0 then collect (rest, v :: vsA, one :: csA, rhsA)
                                     else collect (rest, v :: vsA, negOne :: csA, IntInf.- (rhsA, one))
                                   else ()
                               | AuxBool => ())
                      in collect (act, [], [], one) end
                    else ()
                  end
              | M.ExactlyOne ls =>
                  let
                    val lrs = Vector.foldr (fn (l, a) => modelLitRef l :: a) [] ls
                    val () = addInputClause (enfNegs @ lrs)
                    val trues = ref 0
                    val activeLits = ref ([] : int list)
                    val () = Vector.app (fn l =>
                      case modelLitRef l of
                        ConstTrue => trues := !trues + 1
                      | ConstFalse => ()
                      | Lit sl => activeLits := sl :: !activeLits) ls
                    val act = List.rev (!activeLits)
                  in
                    if !trues >= 2 then addInputClause enfNegs
                    else if !trues = 1 then
                      List.app (fn sl => addInputClause (enfNegs @ [Lit (~sl)])) act
                    else if List.length act <= 6 then
                      let
                        fun pairs [] = ()
                          | pairs (a :: rest) =
                              (List.app (fn b => addInputClause (enfNegs @ [Lit (~a), Lit (~b)])) rest;
                               pairs rest)
                      in pairs act end
                    else
                      registerProp (PropAmo (enfs, act), [], enfSats @ List.map satVar act);
                    if List.null enfs andalso !trues = 0 andalso List.length act >= 2 then
                      let
                        fun collect ([], vsA, csA, rhsA) =
                              lpRowsRev := {vars = Vector.fromList vsA, coeffs = Vector.fromList csA,
                                            lb = SOME rhsA, ub = SOME rhsA} :: !lpRowsRev
                          | collect (sl :: rest, vsA, csA, rhsA) =
                              (case DynArray.sub (satKind, satVar sl) of
                                 BoundGe (v, thresh) =>
                                   if thresh = one andalso DynArray.sub (intInitLb, v) = zero
                                      andalso DynArray.sub (intInitUb, v) = one then
                                     if sl > 0 then collect (rest, v :: vsA, one :: csA, rhsA)
                                     else collect (rest, v :: vsA, negOne :: csA, IntInf.- (rhsA, one))
                                   else ()
                               | AuxBool => ())
                      in collect (act, [], [], one) end
                    else ()
                  end
              | M.BoolXor ls =>
                  let
                    val flip = ref false
                    val act = ref ([] : int list)
                    val () = Vector.app (fn l =>
                      case modelLitRef l of
                        ConstTrue => flip := not (!flip)
                      | ConstFalse => ()
                      | Lit sl => act := sl :: !act) ls
                    val actList =
                      case (List.rev (!act), !flip) of
                        ([], true) => [] (* satisfied! *)
                      | ([], false) => [0] (* empty contradiction marker *)
                      | (a :: rest, true) => (~a) :: rest
                      | (xs, false) => xs
                  in
                    case actList of
                      [] => ()
                    | [0] => addInputClause enfNegs
                    | [u] => addInputClause (enfNegs @ [Lit u])
                    | xs => registerProp (PropXor (enfs, xs), [], enfSats @ List.map satVar xs)
                  end
              | M.Linear {vars = vs, coeffs = cs, domain} =>
                  postLinearDomain (enfs, vs, cs, domain)
              | M.IntProd {target, exprs} =>
                  let
                    val tV = materializeExpr target
                    val k = Vector.length exprs
                  in
                    if k = 0 then
                      postLinearDomain (enfs, Vector.fromList [tV], Vector.fromList [one], FdDomain.singleton one)
                    else if k = 1 then
                      let val x0 = materializeExpr (Vector.sub (exprs, 0))
                      in postLinearDomain (enfs, Vector.fromList [tV, x0], Vector.fromList [one, negOne], FdDomain.singleton zero) end
                    else
                      let
                        val xs = Vector.map materializeExpr exprs
                        fun chain (i, accV) =
                          let val nextX = Vector.sub (xs, i)
                          in
                            if i = k - 1 then
                              registerProp (PropIntProd {enfs = enfs, t = tV, x = accV, y = nextX},
                                            [tV, accV, nextX], enfSats)
                            else
                              let
                                val dAcc = FdDomain.mul (DynArray.sub (intInitDom, accV),
                                                         DynArray.sub (intInitDom, nextX))
                                val midV = addIntVarRaw dAcc
                              in
                                registerProp (PropIntProd {enfs = enfs, t = midV, x = accV, y = nextX},
                                              [midV, accV, nextX], enfSats);
                                chain (i + 1, midV)
                              end
                          end
                      in chain (1, Vector.sub (xs, 0)) end
                  end
              | M.IntDiv {target, exprs} =>
                  let
                    val tV = materializeExpr target
                    val aV = materializeExpr (Vector.sub (exprs, 0))
                    val bV = materializeExpr (Vector.sub (exprs, 1))
                  in
                    registerProp (PropIntDiv {enfs = enfs, t = tV, a = aV, b = bV}, [tV, aV, bV], enfSats)
                  end
              | M.IntMod {target, exprs} =>
                  let
                    val tV = materializeExpr target
                    val aV = materializeExpr (Vector.sub (exprs, 0))
                    val bV = materializeExpr (Vector.sub (exprs, 1))
                  in
                    registerProp (PropIntMod {enfs = enfs, t = tV, a = aV, b = bV}, [tV, aV, bV], enfSats)
                  end
              | M.LinMax {target, exprs} =>
                  let
                    val tV = materializeExpr target
                    val xs = Vector.map materializeExpr exprs
                    val () = Vector.app (fn x =>
                      postLinearDomain (enfs, Vector.fromList [x, tV], Vector.fromList [one, negOne],
                                        FdDomain.interval (FdDomain.NegInf, FdDomain.Finite zero))) xs
                  in
                    registerProp (PropLinMax {enfs = enfs, t = tV, xs = xs},
                                  tV :: Vector.foldr (op ::) [] xs, enfSats)
                  end
              | M.AllDiff exprs =>
                  let val xs = Vector.map materializeExpr exprs
                  in registerProp (PropAllDiff {enfs = enfs, xs = xs}, Vector.foldr (op ::) [] xs, enfSats) end
              | M.Element {index, target, exprs} =>
                  let
                    val iV = materializeExpr index
                    val tV = materializeExpr target
                    val xs = Vector.map materializeExpr exprs
                  in
                    registerProp (PropElement {enfs = enfs, idx = iV, tgt = tV, xs = xs},
                                  iV :: tV :: Vector.foldr (op ::) [] xs, enfSats)
                  end
              | M.Table {exprs, values, negated} =>
                  let
                    val xs = Vector.map materializeExpr exprs
                    val arity = Vector.length xs
                  in
                    if arity = 0 then ()
                    else
                      let
                        val nRows = Vector.length values div arity
                        val tuples = Vector.tabulate (nRows, fn r =>
                          Vector.tabulate (arity, fn c => Vector.sub (values, r * arity + c)))
                      in
                        registerProp (PropTable {enfs = enfs, xs = xs, tuples = tuples, negated = negated},
                                      Vector.foldr (op ::) [] xs, enfSats)
                      end
                  end
              | M.Inverse {direct, inverse} =>
                  let
                    val ds = Vector.map materializeExpr direct
                    val is = Vector.map materializeExpr inverse
                  in
                    registerProp (PropInverse {enfs = enfs, direct = ds, inverse = is},
                                  Vector.foldr (op ::) (Vector.foldr (op ::) [] is) ds, enfSats)
                  end
              | M.Automaton {startingState, finalStates, transitionTail, transitionHead, transitionLabel, exprs} =>
                  let
                    val xs = Vector.map materializeExpr exprs
                    val fSet = Vector.foldl (fn (s, a) => InfSet.add (a, s)) InfSet.empty finalStates
                    val nt = Vector.length transitionTail
                    fun mkMap (i, acc) =
                      if i >= nt then acc
                      else mkMap (i + 1, PairInfMap.insert (acc,
                        (Vector.sub (transitionTail, i), Vector.sub (transitionLabel, i)),
                        Vector.sub (transitionHead, i)))
                  in
                    registerProp (PropAutomaton {
                      enfs = enfs, startingState = startingState,
                      finalSet = fSet, transMap = mkMap (0, PairInfMap.empty), xs = xs
                    }, Vector.foldr (op ::) [] xs, enfSats)
                  end
              | M.Interval _ => () (* compiled in pre-pass *)
              | M.NoOverlap ivIds =>
                  let
                    val ivList =
                      Vector.foldr (fn (id, acc) =>
                        case Array.sub (compiledIntervals, id) of SOME iv => iv :: acc | NONE => acc) [] ivIds
                    val ivVec = Vector.fromList ivList
                    val ivVars = List.concat (List.map (fn iv => [#start iv, #size iv, #endV iv]) ivList)
                    val ivSats = List.concat (List.map (fn iv => List.map satVar (#ivEnf iv)) ivList)
                  in
                    registerProp (PropNoOverlap {enfs = enfs, ivs = ivVec}, ivVars, enfSats @ ivSats)
                  end
              | M.NoOverlap2D {xIntervals, yIntervals} =>
                  let
                    val k = Vector.length xIntervals
                    fun build (i, acc, ivVs, ivSs) =
                      if i >= k then (Vector.fromList (List.rev acc), ivVs, ivSs)
                      else
                        case (Array.sub (compiledIntervals, Vector.sub (xIntervals, i)),
                              Array.sub (compiledIntervals, Vector.sub (yIntervals, i))) of
                          (SOME ix, SOME iy) =>
                            build (i + 1,
                              {xEnf = #ivEnf ix, sx = #start ix, ex = #endV ix,
                               yEnf = #ivEnf iy, sy = #start iy, ey = #endV iy} :: acc,
                              #start ix :: #endV ix :: #start iy :: #endV iy :: ivVs,
                              List.map satVar (#ivEnf ix) @ List.map satVar (#ivEnf iy) @ ivSs)
                        | _ => build (i + 1, acc, ivVs, ivSs)
                    val (boxes, ivVs, ivSs) = build (0, [], [], [])
                  in
                    registerProp (PropNoOverlap2D {enfs = enfs, boxes = boxes}, ivVs, enfSats @ ivSs)
                  end
              | M.Cumulative {capacity, intervals, demands} =>
                  let
                    val capV = materializeExpr capacity
                    val k = Vector.length intervals
                    fun build (i, acc, vs, ss) =
                      if i >= k then (Vector.fromList (List.rev acc), vs, ss)
                      else
                        case Array.sub (compiledIntervals, Vector.sub (intervals, i)) of
                          NONE => build (i + 1, acc, vs, ss)
                        | SOME iv =>
                            let val dV = materializeExpr (Vector.sub (demands, i))
                            in
                              build (i + 1,
                                {ivEnf = #ivEnf iv, start = #start iv, size = #size iv, demand = dV} :: acc,
                                #start iv :: #size iv :: dV :: vs,
                                List.map satVar (#ivEnf iv) @ ss)
                            end
                    val (tasks, vs, ss) = build (0, [], [capV], enfSats)
                  in
                    registerProp (PropCumulative {enfs = enfs, cap = capV, tasks = tasks}, vs, ss)
                  end
              | M.Reservoir {minLevel, maxLevel, timeExprs, levelChanges, activeLiterals} =>
                  let
                    val ts = Vector.map materializeExpr timeExprs
                    val cs = Vector.map materializeExpr levelChanges
                    val hasAct = Vector.length activeLiterals > 0
                    val k = Vector.length ts
                    val acts =
                      Vector.tabulate (k, fn i =>
                        if not hasAct then NONE
                        else
                          case modelLitRef (Vector.sub (activeLiterals, i)) of
                            ConstTrue => NONE
                          | ConstFalse => SOME 0 (* marker: handle via dummy? Better: keep false *)
                          | Lit sl => SOME sl)
                    val keepIdxs =
                      List.filter (fn i =>
                        case Vector.sub (acts, i) of SOME 0 => false | _ => true) (List.tabulate (k, fn i => i))
                    val ts' = Vector.fromList (List.map (fn i => Vector.sub (ts, i)) keepIdxs)
                    val cs' = Vector.fromList (List.map (fn i => Vector.sub (cs, i)) keepIdxs)
                    val acts' = Vector.fromList (List.map (fn i => Vector.sub (acts, i)) keepIdxs)
                    val sWatch =
                      Vector.foldr (fn (ao, a) => case ao of SOME sl => satVar sl :: a | NONE => a) enfSats acts'
                  in
                    registerProp (PropReservoir {
                      enfs = enfs, minLevel = minLevel, maxLevel = maxLevel,
                      times = ts', changes = cs', actives = acts'
                    }, Vector.foldr (op ::) (Vector.foldr (op ::) [] cs') ts', sWatch)
                  end
              | M.Circuit {tails, heads, literals} =>
                  let
                    val lrefs = Vector.map modelLitRef literals
                    val sWatch =
                      Vector.foldr (fn (lr, a) => case lr of Lit sl => satVar sl :: a | _ => a) enfSats lrefs
                  in
                    registerProp (PropCircuit {enfs = enfs, tails = tails, heads = heads, lits = lrefs},
                                  [], sWatch)
                  end
              | M.Routes {tails, heads, literals, ...} =>
                  let
                    val lrefs = Vector.map modelLitRef literals
                    val sWatch =
                      Vector.foldr (fn (lr, a) => case lr of Lit sl => satVar sl :: a | _ => a) enfSats lrefs
                  in
                    registerProp (PropRoutes {enfs = enfs, tails = tails, heads = heads, lits = lrefs},
                                  [], sWatch)
                  end
              | M.Dummy _ => ()
            end) origCons

      (* ---- Compile Objective ---- *)
      val nTotalVars = DynArray.length intInitDom
      val objCutoffRef = ref (NONE : IntInf.int option)
      val (hasObj, objVarsVec, objCoeffsVec, objDenseCoeffs) =
        case #objective view of
          M.NoObjective =>
            (false, Vector.fromList [], Vector.fromList [], Vector.tabulate (nTotalVars, fn _ => zero))
        | M.IntObjective {vars = ovs, coeffs = ocs, domain, ...} =>
            let
              val (vs', cs') = normalizeLinear (ovs, ocs)
              val () =
                case domain of
                  NONE => ()
                | SOME d => postLinearDomain ([], vs', cs', d)
              val dense = Array.array (nTotalVars, zero)
              val () = Vector.appi (fn (i, v) => Array.update (dense, v, Vector.sub (cs', i))) vs'
            in
              (true, vs', cs', Array.vector dense)
            end
        | M.FloatObjective {vars = ovs, coeffs = ocs, maximize, ...} =>
            let
              val (scaledCs, _) = scaleFloatObjective (ovs, ocs, maximize)
              val (vs', cs') = normalizeLinear (ovs, scaledCs)
              val dense = Array.array (nTotalVars, zero)
              val () = Vector.appi (fn (i, v) => Array.update (dense, v, Vector.sub (cs', i))) vs'
            in
              (true, vs', cs', Array.vector dense)
            end

      val objPropIdOpt =
        if hasObj andalso Vector.length objVarsVec > 0 then
          let
            val pid = DynArray.length propDb
            val () = registerProp (PropObjUpper {vars = objVarsVec, coeffs = objCoeffsVec, cutoff = objCutoffRef},
                                   Vector.foldr (op ::) [] objVarsVec, [])
          in SOME pid end
        else NONE

      (* ---- Compile Solution Hint ---- *)
      val hintMap : IntInf.int IntMap.map =
        case #solutionHint view of
          NONE => IntMap.empty
        | SOME {vars = hs, values = vs} =>
            let
              val k = Vector.length hs
              fun go (i, acc) =
                if i >= k then acc
                else
                  let
                    val v = Vector.sub (hs, i)
                    val hv = Vector.sub (vs, i)
                    val () =
                      if v >= 0 andalso v < nTotalVars andalso FdDomain.subset (DynArray.sub (intInitDom, v), boolDom) then
                        (case getGeLit (v, one) of
                           Lit sv => DynArray.update (satPhase, sv, hv = one)
                         | _ => ())
                      else ()
                  in go (i + 1, IntMap.insert (acc, v, hv)) end
            in go (0, IntMap.empty) end

      (* ---- Compile Search Strategies ---- *)
      val compiledStrategies =
        Vector.map (fn ds =>
          let
            val varsList =
              if Vector.length (#variables ds) > 0 then
                Vector.map (fn r => (M.litVar r, r >= 0)) (#variables ds)
              else
                Vector.map (fn e => (materializeExpr e, true)) (#exprs ds)
          in
            {targets = varsList,
             varSelection = #varSelection ds,
             domainReduction = #domainReduction ds}
          end) (#searchStrategy view)

      (* ---- Compile Assumptions ---- *)
      val origAssumps = #assumptions view
      val assumpPairs =
        Vector.tabulate (Vector.length origAssumps, fn i =>
          let val origL = Vector.sub (origAssumps, i)
          in (origL, modelLitRef origL) end)
      val assumpSatMap = ref (IntMap.empty : M.lit IntMap.map)
      val assumpVarSet = ref IntSet.empty
      val assumpList = ref ([] : (M.lit * int) list)
      val trivialAssumpCore = ref (NONE : M.lit option)
      val () = Vector.app (fn (origL, lr) =>
        case lr of
          ConstTrue => ()
        | ConstFalse => if isSome (!trivialAssumpCore) then () else trivialAssumpCore := SOME origL
        | Lit sl =>
            let val sv = satVar sl
            in
              assumpVarSet := IntSet.add (!assumpVarSet, sv);
              assumpSatMap := IntMap.insert (!assumpSatMap, sl, origL);
              assumpList := (origL, sl) :: !assumpList
            end) assumpPairs
      val activeAssumps = Vector.fromList (List.rev (!assumpList))
      fun isAssumpSatVar sv = IntSet.member (!assumpVarSet, sv)

      (* ---- Root Propagation + Root LP Relaxation & Cuts ---- *)
      val bestObjBound = ref (NONE : IntInf.int option)
      val bestSolRef = ref (NONE : IntInf.int vector option)
      val bestInnerObjRef = ref (NONE : IntInf.int option)
      val extraSolsRev = ref ([] : IntInf.int vector list)
      val stopRequested = ref false
      val limitHitReason = ref (NONE : string option)
      val nLpSolvesUsed = ref 0

      fun evalInnerObj (sol : IntInf.int vector) : IntInf.int =
        let
          val k = Vector.length objVarsVec
          fun go (i, acc) =
            if i >= k then acc
            else
              let
                val v = Vector.sub (objVarsVec, i)
                val c = Vector.sub (objCoeffsVec, i)
              in go (i + 1, IntInf.+ (acc, IntInf.* (c, Vector.sub (sol, v)))) end
        in go (0, zero) end

      fun evalObjLowerTrivial () : IntInf.int =
        let
          val k = Vector.length objVarsVec
          fun go (i, acc) =
            if i >= k then acc
            else
              let
                val v = Vector.sub (objVarsVec, i)
                val c = Vector.sub (objCoeffsVec, i)
                val b = if IntInf.> (c, zero) then DynArray.sub (intLb, v) else DynArray.sub (intUb, v)
              in go (i + 1, IntInf.+ (acc, IntInf.* (c, b))) end
        in go (0, zero) end

      fun runRootLp () : unit =
        if not (#useLp opts) orelse !rootUnsat orelse !nLpSolvesUsed >= #maxLpSolves lim
           orelse Vector.length origAssumps > 0 then ()
        else
          let
            val nCur = DynArray.length intInitDom
            val curLb = Vector.tabulate (nCur, fn i => DynArray.sub (intLb, i))
            val curUb = Vector.tabulate (nCur, fn i => DynArray.sub (intUb, i))
            val objDenseCur =
              Vector.tabulate (nCur, fn i =>
                if i < Vector.length objDenseCoeffs then Vector.sub (objDenseCoeffs, i) else zero)
            val lpRes =
              CpLpCuts.solveAndSeparate {
                numVars = nCur,
                varLb = curLb,
                varUb = curUb,
                rootLb = curLb,
                rootUb = curUb,
                objCoeffs = objDenseCur,
                hasObj = hasObj,
                objCutoffOpt = !objCutoffRef,
                rows = Vector.fromList (!lpRowsRev),
                generateCuts = #useCuts opts,
                maxCutRounds = #maxCutRounds opts,
                limits = lim
              }
            val () = nLpSolvesUsed := !nLpSolvesUsed + #lpSolves lpRes
            val () = statLpIters := !statLpIters + #lpIterations lpRes
            val () =
              case #primal lpRes of
                SOME xStar => lpPrimalRef := SOME xStar
              | NONE => ()
            val () =
              case #provedObjLowerBound lpRes of
                SOME lb =>
                  (case !bestObjBound of
                     NONE => bestObjBound := SOME lb
                   | SOME prev => if IntInf.> (lb, prev) then bestObjBound := SOME lb else ())
              | NONE => ()
            val () =
              if #cutoffConflict lpRes then rootUnsat := true else ()
            (* Add generated globally valid exact cuts permanently! *)
            val () = List.app (fn {vars = cvs, coeffs = ccs, rhs} =>
              (statCutsAdded := !statCutsAdded + 1;
               postLinearLeq ([], cvs, ccs, rhs);
               lpRowsRev := {vars = cvs, coeffs = ccs, lb = NONE, ub = SOME rhs} :: !lpRowsRev)) (#cuts lpRes)
            (* Apply exact reduced-cost fixings at level 0! *)
            val () = List.app (fn (v, isLo, bVal) =>
              if !rootUnsat then ()
              else
                let val res = if isLo then tightenLb (v, bVal, [], []) else tightenUb (v, bVal, [], [])
                in if isSome res then rootUnsat := true else () end) (#boundFixings lpRes)
          in
            if not (!rootUnsat) then
              (case propagate () of SOME _ => rootUnsat := true | NONE => ())
            else ()
          end

      (* ---- Branching Decision Selector ---- *)

      fun pickBranchFromStrategy (st : {targets : (int * bool) vector,
                                        varSelection : M.var_selection,
                                        domainReduction : M.domain_reduction}) : int option =
        let
          val targets = #targets st
          val k = Vector.length targets
          fun findBest (i, bestOpt) =
            if i >= k then bestOpt
            else
              let
                val (v, pos) = Vector.sub (targets, i)
                val lo = DynArray.sub (intLb, v)
                val hi = DynArray.sub (intUb, v)
              in
                if lo = hi then findBest (i + 1, bestOpt)
                else
                  let
                    val effLo = if pos then lo else IntInf.~ hi
                    val effHi = if pos then hi else IntInf.~ lo
                    val span = IntInf.- (hi, lo)
                  in
                    case bestOpt of
                      NONE =>
                        (case #varSelection st of
                           M.ChooseFirst => SOME (v, pos, effLo, effHi, span)
                         | _ => findBest (i + 1, SOME (v, pos, effLo, effHi, span)))
                    | SOME (bv, bpos, bLo, bHi, bSpan) =>
                        let
                          val better =
                            case #varSelection st of
                              M.ChooseFirst => false
                            | M.ChooseLowestMin => IntInf.< (effLo, bLo)
                            | M.ChooseHighestMax => IntInf.> (effHi, bHi)
                            | M.ChooseMinDomainSize => IntInf.< (span, bSpan)
                            | M.ChooseMaxDomainSize => IntInf.> (span, bSpan)
                        in
                          if better then findBest (i + 1, SOME (v, pos, effLo, effHi, span))
                          else findBest (i + 1, SOME (bv, bpos, bLo, bHi, bSpan))
                        end
                  end
              end
        in
          case findBest (0, NONE) of
            NONE => NONE
          | SOME (v, pos, _, _, _) =>
              let
                val lo = DynArray.sub (intLb, v)
                val hi = DynArray.sub (intUb, v)
                val mid = IntInf.div (IntInf.+ (lo, hi), two)
                val red =
                  if pos then #domainReduction st
                  else
                    case #domainReduction st of
                      M.SelectMinValue => M.SelectMaxValue
                    | M.SelectMaxValue => M.SelectMinValue
                    | M.SelectLowerHalf => M.SelectUpperHalf
                    | M.SelectUpperHalf => M.SelectLowerHalf
                    | M.SelectMedianValue => M.SelectMedianValue
                    | M.SelectRandomHalf => M.SelectRandomHalf
                val chosenLr =
                  case red of
                    M.SelectMinValue => getLeLit (v, lo)
                  | M.SelectMaxValue => getGeLit (v, hi)
                  | M.SelectLowerHalf => getLeLit (v, mid)
                  | M.SelectUpperHalf => getGeLit (v, IntInf.+ (mid, one))
                  | M.SelectMedianValue =>
                      let val mSnap = Option.getOpt (snapDown (DynArray.sub (intInitDom, v), mid), lo)
                      in if IntInf.< (mSnap, hi) then getLeLit (v, mSnap) else getGeLit (v, hi) end
                  | M.SelectRandomHalf =>
                      let val (goLo, g') = Random.bool (!rng)
                      in rng := g'; if goLo then getLeLit (v, mid) else getGeLit (v, IntInf.+ (mid, one)) end
              in
                case chosenLr of
                  Lit l => SOME l
                | _ => NONE
              end
        end

      fun pickDecision () : int option =
        let
          (* 1. Try configured DecisionStrategies first when FixedSearch or strategy variables unfixed *)
          val nStrat = Vector.length compiledStrategies
          fun tryStrats i =
            if i >= nStrat then NONE
            else
              case pickBranchFromStrategy (Vector.sub (compiledStrategies, i)) of
                SOME l => SOME l
              | NONE => tryStrats (i + 1)
        in
          case tryStrats 0 of
            SOME l => SOME l
          | NONE =>
              let
                (* 2. Hybrid EVSIDS on active unassigned SAT vars + smallest-domain integer branching *)
                val nSats = DynArray.length satVal
                fun bestSat (sv, bestV, bestA) =
                  if sv >= nSats then (bestV, bestA)
                  else if DynArray.sub (satVal, sv) = 0 then
                    let val a = DynArray.sub (satAct, sv)
                    in if a > bestA then bestSat (sv + 1, sv, a) else bestSat (sv + 1, bestV, bestA) end
                  else bestSat (sv + 1, bestV, bestA)
                val (topSv, topAct) = bestSat (1, 0, 0.0)
              in
                if topSv > 0 andalso topAct > 0.0 then
                  SOME (if DynArray.sub (satPhase, topSv) then topSv else ~topSv)
                else
                  (* Pick unfixed integer variable with minimum domain span *)
                  let
                    val nInts = DynArray.length intInitDom
                    fun bestInt (v, bestOpt) =
                      if v >= nInts then bestOpt
                      else
                        let
                          val lo = DynArray.sub (intLb, v)
                          val hi = DynArray.sub (intUb, v)
                        in
                          if lo = hi then bestInt (v + 1, bestOpt)
                          else
                            let val span = IntInf.- (hi, lo)
                            in
                              case bestOpt of
                                NONE => bestInt (v + 1, SOME (v, span))
                              | SOME (bv, bSpan) =>
                                  if IntInf.< (span, bSpan) then bestInt (v + 1, SOME (v, span))
                                  else bestInt (v + 1, SOME (bv, bSpan))
                            end
                        end
                  in
                    case bestInt (0, NONE) of
                      NONE => NONE
                    | SOME (v, _) =>
                        let
                          val lo = DynArray.sub (intLb, v)
                          val hi = DynArray.sub (intUb, v)
                          val mid = IntInf.div (IntInf.+ (lo, hi), two)
                          val lr =
                            (* Honor solution hint if within current [lo, hi] *)
                            case IntMap.find (hintMap, v) of
                              SOME hv =>
                                if IntInf.>= (hv, lo) andalso IntInf.<= (hv, hi) then
                                  if IntInf.< (hv, hi) then getLeLit (v, hv) else getGeLit (v, hv)
                                else if lo = zero andalso hi = one then
                                  (case getGeLit (v, one) of
                                     Lit sv => Lit (if DynArray.sub (satPhase, sv) then sv else ~sv)
                                   | other => other)
                                else getLeLit (v, mid)
                            | NONE =>
                                if lo = zero andalso hi = one then
                                  (case getGeLit (v, one) of
                                     Lit sv => Lit (if DynArray.sub (satPhase, sv) then sv else ~sv)
                                   | other => other)
                                else
                                  (* Check LP primal fractional guidance *)
                                  (case !lpPrimalRef of
                                     SOME xStar =>
                                       if v < RealVector.length xStar then
                                         let
                                           val xv = RealVector.sub (xStar, v)
                                           val flOpt =
                                             if Real.isFinite xv andalso Real.abs xv < 1.0e15 then
                                               SOME (IntInf.fromLarge (Real.toLargeInt IEEEReal.TO_NEGINF xv))
                                               handle Overflow => NONE | Domain => NONE
                                             else NONE
                                         in
                                           case flOpt of
                                             SOME fl =>
                                               if IntInf.>= (fl, lo) andalso IntInf.< (fl, hi) then
                                                 getLeLit (v, fl)
                                               else getLeLit (v, mid)
                                           | NONE => getLeLit (v, mid)
                                         end
                                       else getLeLit (v, mid)
                                   | NONE => getLeLit (v, mid))
                        in
                          case lr of
                            Lit l => SOME l
                          | _ => NONE
                        end
                  end
              end
        end

      (* ---- Verify all propagators at leaf ---- *)
      fun verifyAllProps () : int list option =
        let
          val np = DynArray.length propDb
          fun go i =
            if i >= np then NONE
            else
              case runPropagator i of
                SOME cf => SOME cf
              | NONE => go (i + 1)
        in go 0 end

      (* ---- Extract blocking clause over original variables for solution enumeration ---- *)
      fun addBlockingClause (sol : IntInf.int vector) : bool =
        let
          fun addIfUnass (lr : lit_ref, (sat, acc)) =
            if sat then (true, acc)
            else
              case lr of
                ConstTrue => (true, acc)
              | ConstFalse => (false, acc)
              | Lit l =>
                  let val lv = litValue l
                  in
                    if lv = 1 then (true, acc)
                    else if lv = ~1 then (false, acc)
                    else if List.exists (fn y => y = l) acc then (false, acc)
                    else (false, l :: acc)
                  end
          fun build (v, st) =
            if v >= origNv then st
            else
              let
                val x = Vector.sub (sol, v)
                val st1 = addIfUnass (getLeLit (v, IntInf.- (x, one)), st)
                val st2 = addIfUnass (getGeLit (v, IntInf.+ (x, one)), st1)
              in build (v + 1, st2) end
          val (alreadySat, lits) = build (0, (false, []))
        in
          if alreadySat then true
          else
            case lits of
              [] => false (* unique solution exhausted *)
            | [u] => enqueueLit (u, NoReason)
            | _ => (ignore (addClauseRaw (lits, false, List.length lits)); true)
        end

      (* ---- Main CDCL+LCG Search Loop ---- *)
      val coreOut = ref (Vector.fromList [] : M.lit vector)

      fun solveLoop () : solve_status =
        let
          val restartIdx = ref 1
          val nextRestart = ref (32 * luby 1)
          val nAssumps = Vector.length activeAssumps

          fun search () : solve_status =
            if !stopRequested then
              if isSome (!bestSolRef) then StatusFeasible else StatusUnknown
            else if !statConflicts >= #maxConflicts lim then
              (limitHitReason := SOME "maxConflicts limit reached";
               if isSome (!bestSolRef) then StatusFeasible else StatusUnknown)
            else if !statBranches >= #maxBranches lim then
              (limitHitReason := SOME "maxBranches limit reached";
               if isSome (!bestSolRef) then StatusFeasible else StatusUnknown)
            else
              case propagate () of
                SOME cfLits =>
                  let val dl = curLevel ()
                  in
                    statConflicts := !statConflicts + 1;
                    if dl = 0 then
                      (if isSome (!bestSolRef) then StatusOptimal else StatusInfeasible)
                    else if nAssumps > 0 andalso dl <= nAssumps then
                      (* Conflict under assumptions only -> extract exact UNSAT core! *)
                      let
                        val satCore = extractCore (cfLits, isAssumpSatVar)
                        val origCore =
                          List.mapPartial (fn sl => IntMap.find (!assumpSatMap, sl)) satCore
                      in
                        coreOut := Vector.fromList origCore;
                        backtrackTo 0;
                        if isSome (!bestSolRef) then StatusOptimal else StatusInfeasible
                      end
                    else
                      let
                        val (learnt, btLvl, lbd) = analyzeConflict cfLits
                        val () = backtrackTo btLvl
                        val () =
                          case learnt of
                            [] => rootUnsat := true
                          | [u] => if not (enqueueLit (u, NoReason)) then rootUnsat := true else ()
                          | u :: _ =>
                              let val cid = addClauseRaw (learnt, true, lbd)
                              in ignore (enqueueLit (u, ReasonClause cid)) end
                      in
                        if !rootUnsat then
                          (if isSome (!bestSolRef) then StatusOptimal else StatusInfeasible)
                        else if !statConflicts >= !nextRestart andalso nAssumps = 0 then
                          (statRestarts := !statRestarts + 1;
                           restartIdx := !restartIdx + 1;
                           nextRestart := !statConflicts + 32 * luby (!restartIdx);
                           backtrackTo 0;
                           search ())
                        else search ()
                      end
                  end
              | NONE =>
                  (* Propagate assumptions first! *)
                  let
                    fun tryAssumps i =
                      if i >= nAssumps then NONE
                      else
                        let val (origL, sl) = Vector.sub (activeAssumps, i)
                        in
                          case litValue sl of
                            1 => tryAssumps (i + 1)
                          | ~1 =>
                              (* Assumption sl is FALSE on trail! *)
                              let
                                val satCore = extractCore ([sl], isAssumpSatVar)
                                val fullCore =
                                  origL :: List.mapPartial (fn c => IntMap.find (!assumpSatMap, c)) satCore
                                val uniqCore = ListSort.sortUnique Int.compare fullCore
                              in
                                coreOut := Vector.fromList uniqCore;
                                backtrackTo 0;
                                SOME (if isSome (!bestSolRef) then StatusOptimal else StatusInfeasible)
                              end
                          | _ =>
                              (newDecisionLevel ();
                               ignore (enqueueLit (sl, NoReason));
                               SOME (search ()))
                        end
                  in
                    case tryAssumps 0 of
                      SOME st => st
                    | NONE =>
                        (case pickDecision () of
                           SOME decLit =>
                             (statBranches := !statBranches + 1;
                              newDecisionLevel ();
                              ignore (enqueueLit (decLit, NoReason));
                              search ())
                         | NONE =>
                             (* All variables are fixed! Run final full propagator check. *)
                             (case verifyAllProps () of
                                SOME cfLits =>
                                  let val dl = curLevel ()
                                  in
                                    statConflicts := !statConflicts + 1;
                                    if dl = 0 then
                                      (if isSome (!bestSolRef) then StatusOptimal else StatusInfeasible)
                                    else if nAssumps > 0 andalso dl <= nAssumps then
                                      let
                                        val satCore = extractCore (cfLits, isAssumpSatVar)
                                        val origCore =
                                          List.mapPartial (fn sl => IntMap.find (!assumpSatMap, sl)) satCore
                                      in
                                        coreOut := Vector.fromList origCore;
                                        backtrackTo 0;
                                        if isSome (!bestSolRef) then StatusOptimal else StatusInfeasible
                                      end
                                    else
                                      let
                                        val (learnt, btLvl, lbd) = analyzeConflict cfLits
                                        val () = backtrackTo btLvl
                                        val () =
                                          case learnt of
                                            [] => rootUnsat := true
                                          | [u] => if not (enqueueLit (u, NoReason)) then rootUnsat := true else ()
                                          | u :: _ =>
                                              let val cid = addClauseRaw (learnt, true, lbd)
                                              in ignore (enqueueLit (u, ReasonClause cid)) end
                                      in
                                        if !rootUnsat then
                                          (if isSome (!bestSolRef) then StatusOptimal else StatusInfeasible)
                                        else search ()
                                      end
                                  end
                              | NONE =>
                                  (* Genuine feasible integer solution found! *)
                                  let
                                    val sol = Vector.tabulate (origNv, fn v => DynArray.sub (intLb, v))
                                    val fullSol = Vector.tabulate (DynArray.length intInitDom, fn v => DynArray.sub (intLb, v))
                                    val () = bestSolRef := SOME sol
                                    val () =
                                      case onSolution of
                                        NONE => ()
                                      | SOME cb =>
                                          (case cb sol of
                                             Continue => ()
                                           | Stop => stopRequested := true)
                                  in
                                    if #enumerateAllSolutions opts then
                                      let
                                        val () = extraSolsRev := sol :: !extraSolsRev
                                        val reachedCap =
                                          case #maxSolutions opts of
                                            NONE => false
                                          | SOME cap => List.length (!extraSolsRev) >= cap
                                      in
                                        if !stopRequested orelse reachedCap then StatusFeasible
                                        else
                                          (backtrackTo 0;
                                           if addBlockingClause sol then search ()
                                           else StatusOptimal)
                                      end
                                    else if not hasObj then
                                      (* Pure feasibility problem: first solution is Optimal! *)
                                      StatusOptimal
                                    else
                                      let
                                        val objVal = evalInnerObj fullSol
                                        val () = bestInnerObjRef := SOME objVal
                                        val lbCur = Option.getOpt (!bestObjBound, evalObjLowerTrivial ())
                                      in
                                        if !stopRequested then StatusFeasible
                                        else if IntInf.<= (objVal, lbCur) then
                                          (bestObjBound := SOME objVal; StatusOptimal)
                                        else
                                          let
                                            val newCut = IntInf.- (objVal, one)
                                            val () = backtrackTo 0
                                            val () = objCutoffRef := SOME newCut
                                            val () =
                                              case objPropIdOpt of
                                                SOME pid => enqueueProp pid
                                              | NONE =>
                                                  if IntInf.> (zero, newCut) then rootUnsat := true else ()
                                            (* Re-run root LP reduced-cost fixing on new tighter cutoff! *)
                                            val () =
                                              if not (!rootUnsat) andalso #useLp opts
                                                 andalso !nLpSolvesUsed < #maxLpSolves lim then
                                                (case propagate () of
                                                   SOME _ => rootUnsat := true
                                                 | NONE => runRootLp ())
                                              else ()
                                          in
                                            if !rootUnsat then
                                              (bestObjBound := SOME objVal; StatusOptimal)
                                            else search ()
                                          end
                                      end
                                  end))
                  end
        in
          search ()
        end

      (* ---- Execute Initial Propagation, Root LP, and Search ---- *)
      val finalStatus =
        case !trivialAssumpCore of
          SOME badA =>
            (coreOut := Vector.fromList [badA]; StatusInfeasible)
        | NONE =>
            let
              val () =
                if not (!rootUnsat) then
                  case propagate () of
                    SOME _ => rootUnsat := true
                  | NONE => ()
                else ()
              val () =
                if not (!rootUnsat) andalso hasObj then
                  let val trivLb = evalObjLowerTrivial ()
                  in bestObjBound := SOME trivLb end
                else ()
              val () = runRootLp ()
            in
              if !rootUnsat then StatusInfeasible
              else solveLoop ()
            end

      val () =
        case (finalStatus, !bestInnerObjRef) of
          (StatusOptimal, SOME bv) => bestObjBound := SOME bv
        | _ => ()

      (* Compute tightened domains at level 0 if requested *)
      val tightenedDoms =
        if #fillTightenedDomains opts then
          (backtrackTo 0;
           Vector.tabulate (origNv, fn v =>
             FdDomain.inter (DynArray.sub (intInitDom, v),
                             FdDomain.interval (FdDomain.Finite (DynArray.sub (intLb, v)),
                                                FdDomain.Finite (DynArray.sub (intUb, v))))))
        else Vector.fromList []

      val nBools = DynArray.length satVal - 1
      val nFixedBools =
        let
          fun go (sv, acc) =
            if sv > nBools then acc
            else go (sv + 1, if DynArray.sub (satLvl, sv) = 0 andalso DynArray.sub (satVal, sv) <> 0 then acc + 1 else acc)
        in go (1, 0) end

      val solVec = Option.getOpt (!bestSolRef, Vector.fromList [])
      val addSolsVec = Vector.fromList (List.rev (!extraSolsRev))
      val infoStr =
        case !limitHitReason of
          SOME r => r
        | NONE => ""
    in
      {status = finalStatus,
       solution = solVec,
       additionalSolutions = addSolsVec,
       tightenedDomains = tightenedDoms,
       sufficientAssumptions = !coreOut,
       bestInnerObj = !bestInnerObjRef,
       bestInnerBound = !bestObjBound,
       solutionInfo = infoStr,
       stats = {
         numIntegers = IntInf.fromInt origNv,
         numBooleans = IntInf.fromInt nBools,
         numFixedBooleans = IntInf.fromInt nFixedBools,
         numConflicts = IntInf.fromInt (!statConflicts),
         numBranches = IntInf.fromInt (!statBranches),
         numBinaryPropagations = IntInf.fromInt (!statBinProps),
         numIntegerPropagations = IntInf.fromInt (!statIntProps),
         numRestarts = IntInf.fromInt (!statRestarts),
         numLpIterations = IntInf.fromInt (!statLpIters),
         numCutsAdded = !statCutsAdded
       }}
    end
end
