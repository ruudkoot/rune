(* Exact CP-SAT vehicle routing translator, global solver, and LNS subsolver.

   Implements: ROUTING_SAT *)
structure RoutingSat :> ROUTING_SAT =
struct
  structure E = RoutingError
  structure L = RoutingLimits
  structure I = RoutingIndex
  structure M = RoutingModel
  structure C = RoutingChecker
  structure RS = RoutingSolver
  structure Cp = CpModel
  structure CpS = CpSolver
  structure CpL = CpSatLimits
  structure CpE = CpSatError
  structure D = FdDomain
  structure Pwl = PiecewiseLinear

  val z0 : IntInf.int = IntInf.fromInt 0
  val z1 : IntInf.int = IntInf.fromInt 1
  val zNeg1 : IntInf.int = IntInf.fromInt ~1
  val lpBigMLimit : IntInf.int = IntInf.pow (IntInf.fromInt 10, 9)

  type options = {
    limits : L.t,
    maxConflicts : int,
    maxTimeSteps : int
  }

  val defaultOptions : options = {
    limits = L.default,
    maxConflicts = 20000,
    maxTimeSteps = 40000
  }

  val strictOptions : options = {
    limits = L.strict,
    maxConflicts = 2000,
    maxTimeSteps = 5000
  }

  type translation = {
    model : Cp.t,
    arcVars : (int * int * int * int) vector,
    visitVars : int vector,
    vehicleUsedVars : int vector,
    cumulVars : (string * int vector) list,
    breakVars : (string * int list vector) list
  }

  fun ii (n : int) : IntInf.int = IntInf.fromInt n
  fun minI (a : IntInf.int, b : IntInf.int) : IntInf.int = if IntInf.< (a, b) then a else b
  fun maxI (a : IntInf.int, b : IntInf.int) : IntInf.int = if IntInf.> (a, b) then a else b

  fun infToIntClamped (x : IntInf.int) : int =
    if IntInf.<= (x, z0) then 0
    else
      case Int.maxInt of
        NONE => IntInf.toInt x
      | SOME mx =>
          let val mxInf = IntInf.fromInt mx
          in if IntInf.>= (x, mxInf) then mx else IntInf.toInt x end

  val zeroBreakdown : C.cost_breakdown = {
    arcCost = z0,
    fixedCost = z0,
    disjunctionPenalty = z0,
    spanCost = z0,
    globalSpanCost = z0,
    softBoundCost = z0,
    piecewiseCost = z0,
    totalCost = z0
  }

  fun emptySolution (nv : int, st : RS.status, steps : int, sols : int) : RS.solution = {
    status = st,
    routes = Vector.tabulate (nv, fn _ => []),
    unperformed = [],
    totalCost = z0,
    costs = zeroBreakdown,
    schedules = [],
    lsSteps = steps,
    solutionsFound = sols
  }

  fun validateOptions (opts : options) : unit =
    let
      val () = L.validate (#limits opts)
    in
      if #maxConflicts opts <= 0 then
        E.fail (E.InvalidConfig, "RoutingSat maxConflicts must be positive")
      else if #maxTimeSteps opts <= 0 then
        E.fail (E.InvalidConfig, "RoutingSat maxTimeSteps must be positive")
      else ()
    end

  fun makeCpLimits (lim : L.t, maxConflicts : int, maxTimeSteps : int) : CpL.t =
    let
      val base =
        if IntInf.<= (#maxBytes lim, #maxBytes CpL.strict) then CpL.strict
        else CpL.default
    in
      {
        maxVars = #maxVars base,
        maxConstraints = #maxConstraints base,
        maxBoolLiterals = #maxBoolLiterals base,
        maxDomainIntervals = #maxDomainIntervals base,
        maxConflicts = maxConflicts,
        maxBranches = maxTimeSteps,
        maxLpSolves = #maxLpSolves base,
        maxPresolvePasses = #maxPresolvePasses base,
        maxBytes = minI (#maxBytes lim, #maxBytes base)
      }
    end

  fun makeCpSolverOptions (cpLim : CpL.t) : CpS.options = {
    presolve = true,
    symmetry = true,
    probing = true,
    useLp = true,
    useCuts = true,
    maxCutRounds = 4,
    searchBranching = CpS.AutomaticSearch,
    enumerateAllSolutions = false,
    maxSolutions = NONE,
    fillTightenedDomains = false,
    randomSeed = 0w1,
    limits = cpLim
  }

  fun sortedMandBreaks (brks : M.break_interval list) : M.break_interval list =
    ListSort.sort (fn (a : M.break_interval, b : M.break_interval) =>
      case IntInf.compare (#startMin a, #startMin b) of
        EQUAL => IntInf.compare (#startMax a, #startMax b)
      | ord => ord)
      (List.filter (fn b => not (#isOptional b)) brks)

  fun pwlDomainBounds (pwl : Pwl.t) : (IntInf.int * IntInf.int) option =
    case Pwl.segments pwl of
      [] => NONE
    | segs as (s0 :: _) => SOME (#startX s0, #endX (List.last segs))

  fun checkModelLimits (lim : L.t, mv : M.model_view) : unit =
    let
      val () = L.validate lim
      val idx = #index mv
    in
      if I.numNodes idx > #maxNodes lim then
        E.fail (E.LimitExceeded, "model numNodes exceeds RoutingLimits.maxNodes")
      else if I.numVehicles idx > #maxVehicles lim then
        E.fail (E.LimitExceeded, "model numVehicles exceeds RoutingLimits.maxVehicles")
      else if Vector.length (#dimensions mv) > #maxDimensions lim then
        E.fail (E.LimitExceeded, "model numDimensions exceeds RoutingLimits.maxDimensions")
      else if Vector.length (#disjunctions mv) > #maxDisjunctions lim then
        E.fail (E.LimitExceeded, "model numDisjunctions exceeds RoutingLimits.maxDisjunctions")
      else ()
    end

  (* Internal edge descriptor retained for dimension transit & break constraints. *)
  datatype edge_binding =
      EdgeHomo of {lit : Cp.lit, k1 : int, k2 : int, repVeh : int}
    | EdgeVeh of {lit : Cp.lit, v : int, fromIdx : int, toIdx : int}

  (* Optional warm-start and vehicle-freezing specification for LNS subproblems. *)
  type freeze_spec = {
    routes : int list vector,
    schedules : C.dim_schedule list,
    isFreeVeh : bool vector
  }

  (* Core translation of a RoutingModel.t (optionally frozen on a vehicle subset
     and warm-started from a feasible solution) into an exact CpModel.t. *)
  fun buildTranslation (lim : L.t, cpLim : CpL.t, model : M.t,
                        freezeOpt : freeze_spec option) : translation =
    let
      val mv = M.inspect model
      val () = checkModelLimits (lim, mv)
      val idx = #index mv
      val nv = I.numVehicles idx
      val ni = I.numIndices idx
      val visits = I.visitIndices idx
      val nVisits = Vector.length visits
      val dims = #dimensions mv
      val nd = Vector.length dims
      val pds = #pickupDeliveries mv
      val npd = Vector.length pds
      val disjs = #disjunctions mv

      val startIdx = Vector.tabulate (nv, fn v => I.startOfVehicle (idx, v))
      val endIdx = Vector.tabulate (nv, fn v => I.endOfVehicle (idx, v))
      val idxToVisit = Array.array (ni, ~1)
      val () = Vector.appi (fn (k, u) => Array.update (idxToVisit, u, k)) visits

      val cpRef = ref (Cp.withLimits (cpLim, Cp.withName (#name mv, Cp.empty ())))
      val objMap = ref (IntMap.empty : IntInf.int IntMap.map)

      fun addObjTerm (c : IntInf.int, v : int) : unit =
        if c = z0 then ()
        else
          let
            val prev = Option.getOpt (IntMap.find (!objMap, v), z0)
            val nxt = IntInf.+ (prev, c)
          in
            objMap := (if nxt = z0 then IntMap.remove (!objMap, v) else IntMap.insert (!objMap, v, nxt))
          end

      fun newVar (name : string, dom : D.t) : int =
        let val (v, m') = Cp.addVar {name = name, domain = dom} (!cpRef)
        in cpRef := m'; v end

      fun newBool (name : string) : int =
        let val (v, m') = Cp.addBoolVar name (!cpRef)
        in cpRef := m'; v end

      fun newFixedBool (name : string, b : bool) : int =
        newVar (name, D.singleton (if b then z1 else z0))

      fun newInt (name : string, lo : IntInf.int, hi : IntInf.int) : int =
        let val (v, m') = Cp.addIntVar {name = name, min = lo, max = hi} (!cpRef)
        in cpRef := m'; v end

      fun addCon (enfs : Cp.lit list, kind : Cp.constraint_kind) : unit =
        let
          val (_, m') = Cp.addConstraint {
            name = "",
            enforcementLiterals = Vector.fromList enfs,
            kind = kind
          } (!cpRef)
        in
          cpRef := m'
        end

      fun addIntervalCon (enfs : Cp.lit list, s : Cp.linear_expr, sz : Cp.linear_expr, e : Cp.linear_expr) : Cp.interval_id =
        let
          val (ivId, m') = Cp.addInterval {
            name = "",
            enforcementLiterals = enfs,
            start = s,
            size = sz,
            endExpr = e
          } (!cpRef)
        in
          cpRef := m';
          ivId
        end

      fun addBoolOr (enfs : Cp.lit list, lits : Cp.lit list) : unit =
        addCon (enfs, Cp.BoolOr (Vector.fromList lits))

      fun addAtMostOne (enfs : Cp.lit list, lits : Cp.lit list) : unit =
        if List.length lits <= 1 then ()
        else addCon (enfs, Cp.AtMostOne (Vector.fromList lits))

      fun addExactlyOne (enfs : Cp.lit list, lits : Cp.lit list) : unit =
        case lits of
          [] => addBoolOr (enfs, [])
        | [l] => addBoolOr (enfs, [l])
        | _ => addCon (enfs, Cp.ExactlyOne (Vector.fromList lits))

      fun addLinDom (enfs : Cp.lit list, terms : (IntInf.int * int) list, dom : D.t) : unit =
        let
          val nonZero = List.filter (fn (c, _) => c <> z0) terms
        in
          case nonZero of
            [] =>
              if D.member (dom, z0) then ()
              else addBoolOr (enfs, [])
          | _ =>
              addCon (enfs, Cp.Linear {
                vars = Vector.fromList (List.map #2 nonZero),
                coeffs = Vector.fromList (List.map #1 nonZero),
                domain = dom
              })
        end

      fun addLinBounds (enfs : Cp.lit list, terms : (IntInf.int * int) list,
                        loOpt : IntInf.int option, hiOpt : IntInf.int option) : unit =
        let
          val loB = case loOpt of NONE => D.NegInf | SOME x => D.Finite x
          val hiB = case hiOpt of NONE => D.PosInf | SOME x => D.Finite x
        in
          addLinDom (enfs, terms, D.interval (loB, hiB))
        end

      fun addLinEq (enfs : Cp.lit list, terms : (IntInf.int * int) list, rhs : IntInf.int) : unit =
        addLinDom (enfs, terms, D.singleton rhs)

      fun startNode (v : int) : int = 1 + v
      fun endNode (v : int) : int = 1 + nv + v
      fun visitNode (k : int) : int = 1 + 2 * nv + k
      val numRouteNodes = 1 + 2 * nv + nVisits

      (* Special case: zero visit indices *)
      fun buildZeroVisits () : translation =
        let
          val usedVars = Vector.tabulate (nv, fn v => newFixedBool ("used_" ^ Int.toString v, false))
          val tailsRev = ref ([] : int list)
          val headsRev = ref ([] : int list)
          val litsRev = ref ([] : Cp.lit list)
          val () =
            Vector.appi (fn (v, uv) =>
              (tailsRev := 0 :: startNode v :: endNode v :: endNode v :: !tailsRev;
               headsRev := startNode v :: startNode v :: 0 :: endNode v :: !headsRev;
               litsRev := uv :: Cp.notLit uv :: uv :: Cp.notLit uv :: !litsRev)) usedVars
          val cumulList =
            List.tabulate (nd, fn d =>
              let
                val dim = Vector.sub (dims, d)
                val cVars =
                  Vector.tabulate (ni, fn i =>
                    let val (wLo, wHi) = Vector.sub (#cumulWindows dim, i)
                    in if IntInf.<= (wLo, wHi) then newInt ("c_" ^ Int.toString d ^ "_" ^ Int.toString i, wLo, wHi)
                       else newInt ("c_" ^ Int.toString d ^ "_" ^ Int.toString i, z0, z0)
                    end)
              in (#name dim, cVars) end)
          val brkList =
            List.tabulate (nd, fn d =>
              (#name (Vector.sub (dims, d)), Vector.tabulate (nv, fn _ => [])))
          val routeDims =
            Vector.fromList (List.map (fn (_, cVars) =>
              Vector.tabulate (numRouteNodes, fn rn =>
                if rn = 0 then Cp.constExpr z0
                else if rn <= nv then Cp.varExpr (Vector.sub (cVars, Vector.sub (startIdx, rn - 1)))
                else Cp.varExpr (Vector.sub (cVars, Vector.sub (endIdx, rn - 1 - nv))))) cumulList)
          val () = addCon ([], Cp.Routes {
            tails = Vector.fromList (List.rev (!tailsRev)),
            heads = Vector.fromList (List.rev (!headsRev)),
            literals = Vector.fromList (List.rev (!litsRev)),
            dimensions = routeDims
          })
          val () = cpRef := Cp.minimize ([], 0.0) (!cpRef)
        in
          {
            model = !cpRef,
            arcVars = Vector.fromList [],
            visitVars = Vector.fromList [],
            vehicleUsedVars = usedVars,
            cumulVars = cumulList,
            breakVars = brkList
          }
        end
    in
      if nVisits = 0 then buildZeroVisits ()
      else
        let
          (* ---- 1. Freeze / Warm-Start Tables ---- *)
          val isVehFrozen = Array.array (nv, false)
          val frozenUsed = Array.array (nv, false)
          val frozenNext = Array.array (ni, ~1)
          val frozenVehOfVisit = Array.array (nVisits, ~1)
          val frozenPosOfVisit = Array.array (nVisits, ~1)

          val hintVehOfVisit = Array.array (nVisits, ~1)
          val hintPosOfVisit = Array.array (nVisits, 1)
          val hintNext = Array.array (ni, ~1)
          val hintUsed = Array.array (nv, false)

          val () =
            case freezeOpt of
              NONE => ()
            | SOME {routes, isFreeVeh, ...} =>
                let
                  fun initVeh v =
                    if v >= nv then ()
                    else
                      let
                        val free = Vector.sub (isFreeVeh, v)
                        val vis = Vector.sub (routes, v)
                        val s = Vector.sub (startIdx, v)
                        val e = Vector.sub (endIdx, v)
                      in
                        Array.update (isVehFrozen, v, not free);
                        if List.null vis then
                          (Array.update (hintUsed, v, false);
                           if not free then Array.update (frozenUsed, v, false) else ())
                        else
                          (Array.update (hintUsed, v, true);
                           if not free then Array.update (frozenUsed, v, true) else ();
                           let
                             fun walk (_, prev, []) =
                                   (Array.update (hintNext, prev, e);
                                    if not free then Array.update (frozenNext, prev, e) else ())
                               | walk (pos, prev, u :: us) =
                                   let val k = Array.sub (idxToVisit, u)
                                   in
                                     Array.update (hintNext, prev, u);
                                     Array.update (hintVehOfVisit, k, v);
                                     Array.update (hintPosOfVisit, k, pos);
                                     if not free then
                                       (Array.update (frozenNext, prev, u);
                                        Array.update (frozenVehOfVisit, k, v);
                                        Array.update (frozenPosOfVisit, k, pos))
                                     else ();
                                     walk (pos + 1, u, us)
                                   end
                           in
                             walk (1, s, vis)
                           end);
                        initVeh (v + 1)
                      end
                in
                  initVeh 0
                end

          (* ---- 2. Disjunction Membership, P&D Metadata, Allowed Vehicles & Domain Tightening ---- *)
          val inDisj = Array.array (nVisits, false)
          val () =
            Vector.app (fn (dj : M.disjunction) =>
              List.app (fn u =>
                let val k = Array.sub (idxToVisit, u)
                in if k >= 0 then Array.update (inDisj, k, true) else () end) (#indices dj)) disjs

          val isPickup = Array.array (nVisits, false)
          val isDelivery = Array.array (nVisits, false)
          val pdRevForbidden = Array.array (nVisits * nVisits, false)
          val () =
            Vector.app (fn (pd : M.pickup_delivery) =>
              let
                val kp = Array.sub (idxToVisit, #pickup pd)
                val kd = Array.sub (idxToVisit, #delivery pd)
              in
                Array.update (isPickup, kp, true);
                Array.update (isDelivery, kd, true);
                Array.update (pdRevForbidden, kd * nVisits + kp, true)
              end) pds

          val allowed = Array.array (nVisits * nv, true)
          val () =
            Vector.appi (fn (k, u) =>
              case Vector.sub (#allowedVehicles mv, u) of
                NONE => ()
              | SOME vs =>
                  let
                    fun setV v =
                      if v >= nv then ()
                      else (Array.update (allowed, k * nv + v, List.exists (fn x => x = v) vs);
                            setV (v + 1))
                  in setV 0 end) visits

          val vehValid = Array.array (nv, true)
          val () =
            let
              fun applyFreezeVeh v =
                if v >= nv then ()
                else
                  (if Array.sub (isVehFrozen, v) andalso not (Array.sub (frozenUsed, v)) then
                     Array.update (vehValid, v, false)
                   else ();
                   applyFreezeVeh (v + 1))
            in applyFreezeVeh 0 end

          (* Respect frozen visit-to-vehicle assignments *)
          val () =
            let
              fun applyFreezeVisit k =
                if k >= nVisits then ()
                else
                  let val fv = Array.sub (frozenVehOfVisit, k)
                  in
                    if fv >= 0 then
                      let
                        fun setV v =
                          if v >= nv then ()
                          else (Array.update (allowed, k * nv + v, v = fv); setV (v + 1))
                      in setV 0 end
                    else
                      let
                        fun clearFrozenV v =
                          if v >= nv then ()
                          else
                            (if Array.sub (isVehFrozen, v) then
                               Array.update (allowed, k * nv + v, false)
                             else ();
                             clearFrozenV (v + 1))
                      in clearFrozenV 0 end;
                    applyFreezeVisit (k + 1)
                  end
            in applyFreezeVisit 0 end

          fun intersectPdAllowed () : unit =
            let
              fun pass () =
                let
                  val ch = ref false
                  val () =
                    Vector.app (fn (pd : M.pickup_delivery) =>
                      let
                        val kp = Array.sub (idxToVisit, #pickup pd)
                        val kd = Array.sub (idxToVisit, #delivery pd)
                        fun loopV v =
                          if v >= nv then ()
                          else
                            let
                              val ap = Array.sub (allowed, kp * nv + v)
                              val ad = Array.sub (allowed, kd * nv + v)
                              val both = ap andalso ad
                            in
                              if ap <> both then (Array.update (allowed, kp * nv + v, both); ch := true) else ();
                              if ad <> both then (Array.update (allowed, kd * nv + v, both); ch := true) else ();
                              loopV (v + 1)
                            end
                      in loopV 0 end) pds
                in
                  if !ch then pass () else ()
                end
            in pass () end
          val () = intersectPdAllowed ()

          (* Compute effective per-dimension cumul bounds [effLo, effHi] and detect invalid vehicles/visits *)
          val mandBreaksByDimVeh =
            Vector.tabulate (nd, fn d =>
              let val dim = Vector.sub (dims, d)
              in Vector.tabulate (nv, fn v => sortedMandBreaks (Vector.sub (#breaks dim, v))) end)

          val effLo = Array.array (nd * ni, z0)
          val effHi = Array.array (nd * ni, z0)
          val visitValid = Array.array (nVisits, true)

          fun computeDimBounds d =
            if d >= nd then ()
            else
              let
                val dim = Vector.sub (dims, d)
                (* Start and end indices per vehicle *)
                fun doVeh v =
                  if v >= nv then ()
                  else
                    let
                      val s = Vector.sub (startIdx, v)
                      val e = Vector.sub (endIdx, v)
                      val cap = Vector.sub (#vehicleCapacities dim, v)
                      val (swLo, swHi) = Vector.sub (#cumulWindows dim, s)
                      val sLo0 = if #fixStartCumulToZero dim then maxI (swLo, z0) else swLo
                      val sHi0 = if #fixStartCumulToZero dim then minI (minI (swHi, cap), z0) else minI (swHi, cap)
                      val (sLo, sHi) =
                        case Vector.sub (#piecewiseCosts dim, s) of
                          NONE => (sLo0, sHi0)
                        | SOME pwl =>
                            (case pwlDomainBounds pwl of
                               NONE => (z1, z0)
                             | SOME (pLo, pHi) => (maxI (sLo0, pLo), minI (sHi0, pHi)))
                      val (ewLo, ewHi) = Vector.sub (#cumulWindows dim, e)
                      val eLo0 = ewLo
                      val eHi0 = minI (ewHi, cap)
                      val (eLo, eHi) =
                        case Vector.sub (#piecewiseCosts dim, e) of
                          NONE => (eLo0, eHi0)
                        | SOME pwl =>
                            (case pwlDomainBounds pwl of
                               NONE => (z1, z0)
                             | SOME (pLo, pHi) => (maxI (eLo0, pLo), minI (eHi0, pHi)))
                      val brksOk =
                        List.all (fn (b : M.break_interval) =>
                          IntInf.>= (#startMax b, sLo)
                          andalso IntInf.<= (IntInf.+ (#startMin b, #duration b), eHi))
                          (Vector.sub (Vector.sub (mandBreaksByDimVeh, d), v))
                    in
                      if IntInf.> (sLo, sHi) orelse IntInf.> (eLo, eHi) orelse not brksOk then
                        (Array.update (vehValid, v, false);
                         Array.update (effLo, d * ni + s, z0);
                         Array.update (effHi, d * ni + s, z0);
                         Array.update (effLo, d * ni + e, z0);
                         Array.update (effHi, d * ni + e, z0))
                      else
                        (Array.update (effLo, d * ni + s, sLo);
                         Array.update (effHi, d * ni + s, sHi);
                         Array.update (effLo, d * ni + e, eLo);
                         Array.update (effHi, d * ni + e, eHi));
                      doVeh (v + 1)
                    end
                val () = doVeh 0

                (* Visits *)
                fun doVisit k =
                  if k >= nVisits then ()
                  else
                    let
                      val u = Vector.sub (visits, k)
                      val (wLo, wHi) = Vector.sub (#cumulWindows dim, u)
                      val (uLo, uHi) =
                        case Vector.sub (#piecewiseCosts dim, u) of
                          NONE => (wLo, wHi)
                        | SOME pwl =>
                            (case pwlDomainBounds pwl of
                               NONE => (z1, z0)
                             | SOME (pLo, pHi) => (maxI (wLo, pLo), minI (wHi, pHi)))
                      fun pruneV (v, maxCapOpt) =
                        if v >= nv then maxCapOpt
                        else if not (Array.sub (allowed, k * nv + v)) then pruneV (v + 1, maxCapOpt)
                        else if not (Array.sub (vehValid, v)) then
                          (Array.update (allowed, k * nv + v, false); pruneV (v + 1, maxCapOpt))
                        else
                          let val cap = Vector.sub (#vehicleCapacities dim, v)
                          in
                            if IntInf.> (uLo, minI (uHi, cap)) then
                              (Array.update (allowed, k * nv + v, false); pruneV (v + 1, maxCapOpt))
                            else
                              let val effCap = minI (uHi, cap)
                              in
                                case maxCapOpt of
                                  NONE => pruneV (v + 1, SOME effCap)
                                | SOME cur => pruneV (v + 1, SOME (maxI (cur, effCap)))
                              end
                          end
                    in
                      case pruneV (0, NONE) of
                        NONE =>
                          (Array.update (visitValid, k, false);
                           Array.update (effLo, d * ni + u, z0);
                           Array.update (effHi, d * ni + u, z0))
                      | SOME hiU =>
                          (Array.update (effLo, d * ni + u, uLo);
                           Array.update (effHi, d * ni + u, hiU));
                      doVisit (k + 1)
                    end
                val () = doVisit 0
              in
                computeDimBounds (d + 1)
              end
          val () = computeDimBounds 0
          val () = intersectPdAllowed ()

          (* Final check: mark visits with zero remaining allowed vehicles as invalid *)
          val () =
            let
              fun chkK k =
                if k >= nVisits then ()
                else
                  let
                    fun anyV v =
                      if v >= nv then false
                      else (Array.sub (vehValid, v) andalso Array.sub (allowed, k * nv + v)) orelse anyV (v + 1)
                  in
                    if not (anyV 0) then Array.update (visitValid, k, false) else ();
                    chkK (k + 1)
                  end
            in chkK 0 end

          (* ---- 3. Allocate Core Vehicle, Visit, and Vehicle-Assignment Variables ---- *)
          val usedVars =
            Vector.tabulate (nv, fn v =>
              let val nm = "used_" ^ Int.toString v
              in
                if not (Array.sub (vehValid, v)) then newFixedBool (nm, false)
                else if Array.sub (isVehFrozen, v) andalso Array.sub (frozenUsed, v) then newFixedBool (nm, true)
                else newBool nm
              end)
          val () =
            Vector.appi (fn (v, uv) => addObjTerm (Vector.sub (#vehicleFixedCosts mv, v), uv)) usedVars

          val visitVars =
            Vector.tabulate (nVisits, fn k =>
              let
                val nm = "visit_" ^ Int.toString k
                val mand = not (Array.sub (inDisj, k))
              in
                if Array.sub (frozenVehOfVisit, k) >= 0 then newFixedBool (nm, true)
                else if mand then newFixedBool (nm, true)
                else if not (Array.sub (visitValid, k)) then newFixedBool (nm, false)
                else newBool nm
              end)

          (* onVeh[k * nv + v] = SOME varId iff visit k can be served by vehicle v *)
          val onVehArr = Array.array (nVisits * nv, NONE : int option)
          val () =
            let
              fun buildK k =
                if k >= nVisits then ()
                else
                  let
                    val vk = Vector.sub (visitVars, k)
                    val allowedVs =
                      let
                        fun collect (v, acc) =
                          if v >= nv then List.rev acc
                          else if Array.sub (vehValid, v) andalso Array.sub (allowed, k * nv + v)
                                  andalso Array.sub (visitValid, k) then
                            collect (v + 1, v :: acc)
                          else collect (v + 1, acc)
                      in collect (0, []) end
                  in
                    case allowedVs of
                      [] => ()
                    | [v0] =>
                        (Array.update (onVehArr, k * nv + v0, SOME vk);
                         addBoolOr ([], [Cp.notLit vk, Vector.sub (usedVars, v0)]))
                    | _ =>
                        let
                          val ovLits =
                            List.map (fn v =>
                              let
                                val ov = newBool ("on_" ^ Int.toString k ^ "_" ^ Int.toString v)
                              in
                                Array.update (onVehArr, k * nv + v, SOME ov);
                                addBoolOr ([], [Cp.notLit ov, Vector.sub (usedVars, v)]);
                                ov
                              end) allowedVs
                        in
                          addExactlyOne ([], Cp.notLit vk :: ovLits)
                        end;
                    buildK (k + 1)
                  end
            in buildK 0 end

          (* ---- 4. Static Edge Feasibility & Arc Variables ---- *)
          fun edgeDimFeasible (v : int, fromI : int, toI : int, checkToCap : bool) : bool =
            let
              fun loopD d =
                if d >= nd then true
                else
                  let
                    val dim = Vector.sub (dims, d)
                    val t = (Vector.sub (#transits dim, v)) (fromI, toI)
                    val (sLo, sHi) = Vector.sub (#slackWindows dim, fromI)
                    val minD = IntInf.+ (t, sLo)
                    val maxD = IntInf.+ (t, sHi)
                    val fLo = Array.sub (effLo, d * ni + fromI)
                    val fHi = Array.sub (effHi, d * ni + fromI)
                    val tLo = Array.sub (effLo, d * ni + toI)
                    val tHi = Array.sub (effHi, d * ni + toI)
                    val cap = Vector.sub (#vehicleCapacities dim, v)
                    val capOk = (not checkToCap) orelse IntInf.<= (IntInf.+ (fLo, minD), cap)
                  in
                    IntInf.>= (IntInf.- (tHi, fLo), minD)
                    andalso IntInf.<= (IntInf.- (tLo, fHi), maxD)
                    andalso capOk
                    andalso loopD (d + 1)
                  end
            in loopD 0 end

          val vehHasBreaks =
            Vector.tabulate (nv, fn v =>
              let
                fun chkD d =
                  if d >= nd then false
                  else not (List.null (Vector.sub (Vector.sub (mandBreaksByDimVeh, d), v))) orelse chkD (d + 1)
              in chkD 0 end)

          val rTailsRev = ref ([] : int list)
          val rHeadsRev = ref ([] : int list)
          val rLitsRev = ref ([] : Cp.lit list)
          val arcVarsRev = ref ([] : (int * int * int * int) list)
          val edgeBindingsRev = ref ([] : edge_binding list)
          val startArcsRev = ref ([] : (int * int * int) list) (* (v, k, arcVar) *)
          val aggVisitArc = Array.array (nVisits * nVisits, ~1)

          fun pushRouteArc (t : int, h : int, lit : Cp.lit) : unit =
            (rTailsRev := t :: !rTailsRev;
             rHeadsRev := h :: !rHeadsRev;
             rLitsRev := lit :: !rLitsRev)

          (* Super-depot <-> start/end arcs and self-loops *)
          val () =
            Vector.appi (fn (v, uv) =>
              (pushRouteArc (0, startNode v, uv);
               pushRouteArc (startNode v, startNode v, Cp.notLit uv);
               pushRouteArc (endNode v, 0, uv);
               pushRouteArc (endNode v, endNode v, Cp.notLit uv))) usedVars

          (* Visit self-loops *)
          val () =
            Vector.appi (fn (k, vk) =>
              pushRouteArc (visitNode k, visitNode k, Cp.notLit vk)) visitVars

          val startOut = Array.array (nv, [] : Cp.lit list)
          val endIn = Array.array (nv, [] : Cp.lit list)
          val visitOut = Array.array (nVisits, [] : Cp.lit list)
          val visitIn = Array.array (nVisits, [] : Cp.lit list)

          (* Start arcs (startNode v -> visitNode k) and End arcs (visitNode k -> endNode v) *)
          val () =
            let
              fun loopV v =
                if v >= nv then ()
                else if not (Array.sub (vehValid, v)) then loopV (v + 1)
                else
                  let
                    val s = Vector.sub (startIdx, v)
                    val e = Vector.sub (endIdx, v)
                    val evalArc = Vector.sub (#arcEvaluators mv, v)
                    val vFrozen = Array.sub (isVehFrozen, v)
                    fun loopK k =
                      if k >= nVisits then ()
                      else if not (Array.sub (visitValid, k)) then loopK (k + 1)
                      else
                        let
                          val u = Vector.sub (visits, k)
                          val ovOpt = Array.sub (onVehArr, k * nv + v)
                        in
                          case ovOpt of
                            NONE => loopK (k + 1)
                          | SOME ov =>
                              let
                                val startOk =
                                  if vFrozen then
                                    Array.sub (frozenUsed, v) andalso Array.sub (frozenNext, s) = u
                                  else
                                    Array.sub (frozenVehOfVisit, k) < 0
                                    andalso not (Array.sub (isDelivery, k))
                                    andalso edgeDimFeasible (v, s, u, true)
                                val () =
                                  if startOk then
                                    let
                                      val nm = "as_" ^ Int.toString v ^ "_" ^ Int.toString k
                                      val av = if vFrozen then newFixedBool (nm, true) else newBool nm
                                    in
                                      pushRouteArc (startNode v, visitNode k, av);
                                      arcVarsRev := (v, s, u, av) :: !arcVarsRev;
                                      Array.update (startOut, v, av :: Array.sub (startOut, v));
                                      Array.update (visitIn, k, av :: Array.sub (visitIn, k));
                                      addObjTerm (evalArc (s, u), av);
                                      addBoolOr ([], [Cp.notLit av, ov]);
                                      startArcsRev := (v, k, av) :: !startArcsRev;
                                      edgeBindingsRev := EdgeVeh {lit = av, v = v, fromIdx = s, toIdx = u} :: !edgeBindingsRev
                                    end
                                  else ()
                                val endOk =
                                  if vFrozen then
                                    Array.sub (frozenUsed, v) andalso Array.sub (frozenNext, u) = e
                                  else
                                    Array.sub (frozenVehOfVisit, k) < 0
                                    andalso not (Array.sub (isPickup, k))
                                    andalso edgeDimFeasible (v, u, e, false)
                                val () =
                                  if endOk then
                                    let
                                      val nm = "ae_" ^ Int.toString v ^ "_" ^ Int.toString k
                                      val av = if vFrozen then newFixedBool (nm, true) else newBool nm
                                    in
                                      pushRouteArc (visitNode k, endNode v, av);
                                      arcVarsRev := (v, u, e, av) :: !arcVarsRev;
                                      Array.update (visitOut, k, av :: Array.sub (visitOut, k));
                                      Array.update (endIn, v, av :: Array.sub (endIn, v));
                                      addObjTerm (evalArc (u, e), av);
                                      addBoolOr ([], [Cp.notLit av, ov]);
                                      edgeBindingsRev := EdgeVeh {lit = av, v = v, fromIdx = u, toIdx = e} :: !edgeBindingsRev
                                    end
                                  else ()
                              in
                                loopK (k + 1)
                              end
                        end
                  in
                    loopK 0;
                    loopV (v + 1)
                  end
            in loopV 0 end

          (* Visit-to-visit arcs (visitNode k1 -> visitNode k2) *)
          val () =
            let
              fun isPairHeterogeneous (u1 : int, u2 : int, validVs : int list) : bool =
                case validVs of
                  [] => false
                | [_] => false
                | v0 :: rest =>
                    let
                      val c0 = (Vector.sub (#arcEvaluators mv, v0)) (u1, u2)
                      val costDiff =
                        List.exists (fn v => (Vector.sub (#arcEvaluators mv, v)) (u1, u2) <> c0) rest
                      val brkOnAny =
                        List.exists (fn v => Vector.sub (vehHasBreaks, v)) validVs
                      fun dimDiff d =
                        if d >= nd then false
                        else
                          let
                            val dim = Vector.sub (dims, d)
                            val t0 = (Vector.sub (#transits dim, v0)) (u1, u2)
                            val diff = List.exists (fn v => (Vector.sub (#transits dim, v)) (u1, u2) <> t0) rest
                          in diff orelse dimDiff (d + 1) end
                    in
                      costDiff orelse brkOnAny orelse dimDiff 0
                    end

              fun loopK1 k1 =
                if k1 >= nVisits then ()
                else if not (Array.sub (visitValid, k1)) then loopK1 (k1 + 1)
                else
                  let
                    val u1 = Vector.sub (visits, k1)
                    val f1 = Array.sub (frozenVehOfVisit, k1)
                    fun loopK2 k2 =
                      if k2 >= nVisits then ()
                      else if k1 = k2 orelse not (Array.sub (visitValid, k2))
                              orelse Array.sub (pdRevForbidden, k1 * nVisits + k2) then
                        loopK2 (k2 + 1)
                      else
                        let
                          val u2 = Vector.sub (visits, k2)
                          val f2 = Array.sub (frozenVehOfVisit, k2)
                          val validVs =
                            let
                              fun gather (v, acc) =
                                if v >= nv then List.rev acc
                                else if not (Array.sub (vehValid, v)) then gather (v + 1, acc)
                                else
                                  case (Array.sub (onVehArr, k1 * nv + v), Array.sub (onVehArr, k2 * nv + v)) of
                                    (SOME _, SOME _) =>
                                      let
                                        val ok =
                                          if Array.sub (isVehFrozen, v) then
                                            f1 = v andalso f2 = v andalso Array.sub (frozenNext, u1) = u2
                                          else
                                            f1 < 0 andalso f2 < 0 andalso edgeDimFeasible (v, u1, u2, true)
                                      in
                                        if ok then gather (v + 1, v :: acc)
                                        else gather (v + 1, acc)
                                      end
                                  | _ => gather (v + 1, acc)
                            in gather (0, []) end
                        in
                          case validVs of
                            [] => loopK2 (k2 + 1)
                          | [v0] =>
                              let
                                val nm = "av_" ^ Int.toString v0 ^ "_" ^ Int.toString k1 ^ "_" ^ Int.toString k2
                                val frozenEdge = Array.sub (isVehFrozen, v0)
                                val av = if frozenEdge then newFixedBool (nm, true) else newBool nm
                                val ov1 = valOf (Array.sub (onVehArr, k1 * nv + v0))
                                val ov2 = valOf (Array.sub (onVehArr, k2 * nv + v0))
                              in
                                pushRouteArc (visitNode k1, visitNode k2, av);
                                Array.update (aggVisitArc, k1 * nVisits + k2, av);
                                arcVarsRev := (v0, u1, u2, av) :: !arcVarsRev;
                                Array.update (visitOut, k1, av :: Array.sub (visitOut, k1));
                                Array.update (visitIn, k2, av :: Array.sub (visitIn, k2));
                                addObjTerm ((Vector.sub (#arcEvaluators mv, v0)) (u1, u2), av);
                                if nv > 1 then
                                  (addBoolOr ([], [Cp.notLit av, ov1]);
                                   addBoolOr ([], [Cp.notLit av, ov2]))
                                else ();
                                edgeBindingsRev := EdgeVeh {lit = av, v = v0, fromIdx = u1, toIdx = u2} :: !edgeBindingsRev;
                                loopK2 (k2 + 1)
                              end
                          | v0 :: _ =>
                              if isPairHeterogeneous (u1, u2, validVs) then
                                let
                                  val av = newBool ("aa_" ^ Int.toString k1 ^ "_" ^ Int.toString k2)
                                  val xLits =
                                    List.map (fn v =>
                                      let
                                        val xv = newBool ("ax_" ^ Int.toString v ^ "_" ^ Int.toString k1 ^ "_" ^ Int.toString k2)
                                        val ov1 = valOf (Array.sub (onVehArr, k1 * nv + v))
                                        val ov2 = valOf (Array.sub (onVehArr, k2 * nv + v))
                                      in
                                        arcVarsRev := (v, u1, u2, xv) :: !arcVarsRev;
                                        addObjTerm ((Vector.sub (#arcEvaluators mv, v)) (u1, u2), xv);
                                        addBoolOr ([], [Cp.notLit xv, ov1]);
                                        addBoolOr ([], [Cp.notLit xv, ov2]);
                                        edgeBindingsRev := EdgeVeh {lit = xv, v = v, fromIdx = u1, toIdx = u2} :: !edgeBindingsRev;
                                        xv
                                      end) validVs
                                in
                                  addExactlyOne ([], Cp.notLit av :: xLits);
                                  pushRouteArc (visitNode k1, visitNode k2, av);
                                  Array.update (aggVisitArc, k1 * nVisits + k2, av);
                                  Array.update (visitOut, k1, av :: Array.sub (visitOut, k1));
                                  Array.update (visitIn, k2, av :: Array.sub (visitIn, k2));
                                  loopK2 (k2 + 1)
                                end
                              else
                                (* Homogeneous multi-vehicle arc *)
                                let
                                  val av = newBool ("ah_" ^ Int.toString k1 ^ "_" ^ Int.toString k2)
                                  fun linkVeh v =
                                    if v >= nv then ()
                                    else
                                      let
                                        val inValid = List.exists (fn x => x = v) validVs
                                        val o1 = Array.sub (onVehArr, k1 * nv + v)
                                        val o2 = Array.sub (onVehArr, k2 * nv + v)
                                      in
                                        if inValid then
                                          let val ov1 = valOf o1 val ov2 = valOf o2
                                          in
                                            addBoolOr ([], [Cp.notLit av, Cp.notLit ov1, ov2]);
                                            addBoolOr ([], [Cp.notLit av, ov1, Cp.notLit ov2])
                                          end
                                        else
                                          (case o1 of SOME ov1 => addBoolOr ([], [Cp.notLit av, Cp.notLit ov1]) | NONE => ();
                                           case o2 of SOME ov2 => addBoolOr ([], [Cp.notLit av, Cp.notLit ov2]) | NONE => ());
                                        linkVeh (v + 1)
                                      end
                                in
                                  linkVeh 0;
                                  pushRouteArc (visitNode k1, visitNode k2, av);
                                  Array.update (aggVisitArc, k1 * nVisits + k2, av);
                                  arcVarsRev := (~1, u1, u2, av) :: !arcVarsRev;
                                  Array.update (visitOut, k1, av :: Array.sub (visitOut, k1));
                                  Array.update (visitIn, k2, av :: Array.sub (visitIn, k2));
                                  addObjTerm ((Vector.sub (#arcEvaluators mv, v0)) (u1, u2), av);
                                  edgeBindingsRev := EdgeHomo {lit = av, k1 = k1, k2 = k2, repVeh = v0} :: !edgeBindingsRev;
                                  loopK2 (k2 + 1)
                                end
                        end
                  in
                    loopK2 0;
                    loopK1 (k1 + 1)
                  end
            in loopK1 0 end

          (* Degree ExactlyOne constraints for starts, ends, and visits *)
          val () =
            Vector.appi (fn (v, uv) =>
              (addExactlyOne ([], Cp.notLit uv :: Array.sub (startOut, v));
               addExactlyOne ([], Cp.notLit uv :: Array.sub (endIn, v)))) usedVars

          val () =
            Vector.appi (fn (k, vk) =>
              (addExactlyOne ([], Cp.notLit vk :: Array.sub (visitOut, k));
               addExactlyOne ([], Cp.notLit vk :: Array.sub (visitIn, k)))) visitVars

          (* 2-cycle elimination for visit pairs *)
          val () =
            let
              fun loop1 k1 =
                if k1 >= nVisits then ()
                else
                  let
                    fun loop2 k2 =
                      if k2 >= nVisits then ()
                      else
                        let
                          val a12 = Array.sub (aggVisitArc, k1 * nVisits + k2)
                          val a21 = Array.sub (aggVisitArc, k2 * nVisits + k1)
                        in
                          if a12 >= 0 andalso a21 >= 0 then addAtMostOne ([], [a12, a21]) else ();
                          loop2 (k2 + 1)
                        end
                  in loop2 (k1 + 1); loop1 (k1 + 1) end
            in loop1 0 end

          (* ---- 5. MTZ Visit Position Variables (Strong Subtour Elimination + P&D Ordering) ---- *)
          val nVisInf = ii nVisits
          val nVisMinus1 = ii (nVisits - 1)
          val posVars =
            Vector.tabulate (nVisits, fn k =>
              let
                val nm = "pos_" ^ Int.toString k
                val fp = Array.sub (frozenPosOfVisit, k)
              in
                if fp >= 1 then newInt (nm, ii fp, ii fp)
                else newInt (nm, z1, nVisInf)
              end)
          val () =
            Vector.appi (fn (k, vk) =>
              let val pk = Vector.sub (posVars, k)
              in
                if Array.sub (frozenPosOfVisit, k) < 1 andalso nVisits > 1 then
                  addLinEq ([Cp.notLit vk], [(z1, pk)], z1)
                else ()
              end) visitVars
          val () =
            List.app (fn (_, k, av) =>
              if Array.sub (frozenPosOfVisit, k) < 1 andalso nVisits > 1 then
                addLinEq ([av], [(z1, Vector.sub (posVars, k))], z1)
              else ()) (!startArcsRev)
          val () =
            let
              fun loop1 k1 =
                if k1 >= nVisits then ()
                else
                  let
                    fun loop2 k2 =
                      if k2 >= nVisits then ()
                      else
                        let val av = Array.sub (aggVisitArc, k1 * nVisits + k2)
                        in
                          if av >= 0 then
                            let
                              val p1 = Vector.sub (posVars, k1)
                              val p2 = Vector.sub (posVars, k2)
                            in
                              addLinEq ([av], [(z1, p2), (zNeg1, p1)], z1);
                              (* LP-strengthening MTZ row: p1 - p2 + nVisits * av <= nVisits - 1 *)
                              addLinBounds ([], [(z1, p1), (zNeg1, p2), (nVisInf, av)], NONE, SOME nVisMinus1)
                            end
                          else ();
                          loop2 (k2 + 1)
                        end
                  in loop2 0; loop1 (k1 + 1) end
            in loop1 0 end

          (* ---- 6. Disjunctions (Max Cardinality & Exact Unperformed Drop Penalties) ---- *)
          val () =
            Vector.appi (fn (dIdx, dj : M.disjunction) =>
              let
                val vLits =
                  List.map (fn u => Vector.sub (visitVars, Array.sub (idxToVisit, u))) (#indices dj)
                val kLen = List.length vLits
                val maxCard = #maxCardinality dj
                val () =
                  if maxCard < kLen then
                    if maxCard = 1 then addAtMostOne ([], vLits)
                    else addLinBounds ([], List.map (fn vl => (z1, vl)) vLits, NONE, SOME (ii maxCard))
                  else ()
              in
                case #penalty dj of
                  NONE => addBoolOr ([], vLits)
                | SOME pen =>
                    let
                      val dropV = newBool ("disj_drop_" ^ Int.toString dIdx)
                    in
                      addBoolOr ([], dropV :: vLits);
                      List.app (fn vl => addBoolOr ([], [Cp.notLit vl, Cp.notLit dropV])) vLits;
                      addObjTerm (pen, dropV)
                    end
              end) disjs

          (* ---- 7. Pickup-and-Delivery Pairing, Precedence, LIFO, and FIFO ---- *)
          val () =
            Vector.app (fn (pd : M.pickup_delivery) =>
              let
                val kp = Array.sub (idxToVisit, #pickup pd)
                val kd = Array.sub (idxToVisit, #delivery pd)
                val vp = Vector.sub (visitVars, kp)
                val vd = Vector.sub (visitVars, kd)
                val pp = Vector.sub (posVars, kp)
                val pdv = Vector.sub (posVars, kd)
                fun linkVeh v =
                  if v >= nv then ()
                  else
                    (case (Array.sub (onVehArr, kp * nv + v), Array.sub (onVehArr, kd * nv + v)) of
                       (SOME ovp, SOME ovd) =>
                         if ovp <> ovd then
                           (addBoolOr ([], [Cp.notLit ovp, ovd]);
                            addBoolOr ([], [ovp, Cp.notLit ovd]))
                         else ()
                     | (SOME ovp, NONE) => addBoolOr ([], [Cp.notLit ovp])
                     | (NONE, SOME ovd) => addBoolOr ([], [Cp.notLit ovd])
                     | (NONE, NONE) => ();
                     linkVeh (v + 1))
              in
                addBoolOr ([], [Cp.notLit vp, vd]);
                addBoolOr ([], [vp, Cp.notLit vd]);
                addLinEq ([], [(z1, vp), (zNeg1, vd)], z0);
                if nv > 1 then linkVeh 0 else ();
                (* Strict visit-position precedence: vp => pos[p] + 1 <= pos[d] *)
                addLinBounds ([vp], [(z1, pp), (zNeg1, pdv)], NONE, SOME zNeg1);
                addLinBounds ([], [(z1, pp), (zNeg1, pdv), (nVisInf, vp)], NONE, SOME nVisMinus1)
              end) pds

          (* LIFO & FIFO ordering constraints across pairs on the same vehicle *)
          val () =
            let
              fun effPolicy (pd : M.pickup_delivery, v : int) : M.pd_policy =
                if #policy pd <> M.PdNoOrder then #policy pd
                else Vector.sub (#vehiclePdPolicies mv, v)
              fun loopI i =
                if i >= npd then ()
                else
                  let
                    val pdi = Vector.sub (pds, i)
                    val kpi = Array.sub (idxToVisit, #pickup pdi)
                    val kdi = Array.sub (idxToVisit, #delivery pdi)
                    fun loopJ j =
                      if j >= npd then ()
                      else
                        let
                          val pdj = Vector.sub (pds, j)
                          val kpj = Array.sub (idxToVisit, #pickup pdj)
                          val kdj = Array.sub (idxToVisit, #delivery pdj)
                        in
                          if kpi = kpj orelse kpi = kdj orelse kdi = kpj orelse kdi = kdj then ()
                          else
                            let
                              val pPi = Vector.sub (posVars, kpi)
                              val pDi = Vector.sub (posVars, kdi)
                              val pPj = Vector.sub (posVars, kpj)
                              val pDj = Vector.sub (posVars, kdj)
                              fun loopV v =
                                if v >= nv then ()
                                else
                                  let
                                    val polI = effPolicy (pdi, v)
                                    val polJ = effPolicy (pdj, v)
                                  in
                                    case (Array.sub (onVehArr, kpi * nv + v),
                                          Array.sub (onVehArr, kpj * nv + v)) of
                                      (SOME ovi, SOME ovj) =>
                                        if polI = M.PdFifo andalso polJ = M.PdFifo then
                                          let
                                            val tag = Int.toString i ^ "_" ^ Int.toString j ^ "_" ^ Int.toString v
                                            val ord = newBool ("fifo_" ^ tag)
                                          in
                                            addLinBounds ([ovi, ovj, ord], [(z1, pPi), (zNeg1, pPj)], NONE, SOME zNeg1);
                                            addLinBounds ([ovi, ovj, ord], [(z1, pDi), (zNeg1, pDj)], NONE, SOME zNeg1);
                                            addLinBounds ([ovi, ovj, Cp.notLit ord], [(z1, pPj), (zNeg1, pPi)], NONE, SOME zNeg1);
                                            addLinBounds ([ovi, ovj, Cp.notLit ord], [(z1, pDj), (zNeg1, pDi)], NONE, SOME zNeg1)
                                          end
                                        else if polI = M.PdLifo andalso polJ = M.PdLifo then
                                          let
                                            val tag = Int.toString i ^ "_" ^ Int.toString j ^ "_" ^ Int.toString v
                                            val b1 = newBool ("lifo1_" ^ tag) (* i ends before j starts *)
                                            val b2 = newBool ("lifo2_" ^ tag) (* j ends before i starts *)
                                            val b3 = newBool ("lifo3_" ^ tag) (* j nested inside i *)
                                            val b4 = newBool ("lifo4_" ^ tag) (* i nested inside j *)
                                          in
                                            addBoolOr ([ovi, ovj], [b1, b2, b3, b4]);
                                            addLinBounds ([b1], [(z1, pDi), (zNeg1, pPj)], NONE, SOME zNeg1);
                                            addLinBounds ([b2], [(z1, pDj), (zNeg1, pPi)], NONE, SOME zNeg1);
                                            addLinBounds ([b3], [(z1, pPi), (zNeg1, pPj)], NONE, SOME zNeg1);
                                            addLinBounds ([b3], [(z1, pDj), (zNeg1, pDi)], NONE, SOME zNeg1);
                                            addLinBounds ([b4], [(z1, pPj), (zNeg1, pPi)], NONE, SOME zNeg1);
                                            addLinBounds ([b4], [(z1, pDi), (zNeg1, pDj)], NONE, SOME zNeg1)
                                          end
                                        else ()
                                    | _ => ();
                                    loopV (v + 1)
                                  end
                            in loopV 0 end;
                          loopJ (j + 1)
                        end
                  in loopJ (i + 1); loopI (i + 1) end
            in loopI 0 end

          (* ---- 8. Cumulative Dimensions (Hard Bounds, Slack, Span, Global Span, Soft, PWL, Breaks) ---- *)
          val anyUsedRef = ref (NONE : int option)
          fun getAnyUsed () : int =
            case !anyUsedRef of
              SOME v => v
            | NONE =>
                let
                  val au = newBool "any_veh_used"
                  val uList = Vector.foldr (op ::) [] usedVars
                in
                  Vector.app (fn uv => addBoolOr ([], [Cp.notLit uv, au])) usedVars;
                  addBoolOr ([], Cp.notLit au :: uList);
                  anyUsedRef := SOME au;
                  au
                end

          val actLitOfIdx =
            Vector.tabulate (ni, fn i =>
              case I.startVehicle (idx, i) of
                SOME v => Vector.sub (usedVars, v)
              | NONE =>
                  (case I.endVehicle (idx, i) of
                     SOME v => Vector.sub (usedVars, v)
                   | NONE => Vector.sub (visitVars, Array.sub (idxToVisit, i))))

          val allEdges = List.rev (!edgeBindingsRev)
          val cumulListRev = ref ([] : (string * int vector) list)
          val breakListRev = ref ([] : (string * int list vector) list)

          fun buildDim d =
            if d >= nd then ()
            else
              let
                val dim = Vector.sub (dims, d)
                val dStr = Int.toString d
                val cVars =
                  Vector.tabulate (ni, fn i =>
                    newInt ("c_" ^ dStr ^ "_" ^ Int.toString i,
                            Array.sub (effLo, d * ni + i),
                            Array.sub (effHi, d * ni + i)))
                val () = cumulListRev := (#name dim, cVars) :: !cumulListRev

                (* Per-vehicle tighter capacity cap when fleet capacities are heterogeneous *)
                val () =
                  if nv > 1 then
                    let
                      fun capK k =
                        if k >= nVisits then ()
                        else
                          let
                            val u = Vector.sub (visits, k)
                            val cu = Vector.sub (cVars, u)
                            val hiU = Array.sub (effHi, d * ni + u)
                            fun capV v =
                              if v >= nv then ()
                              else
                                (case Array.sub (onVehArr, k * nv + v) of
                                   NONE => ()
                                 | SOME ov =>
                                     let val cap = Vector.sub (#vehicleCapacities dim, v)
                                     in
                                       if IntInf.< (cap, hiU) then
                                         addLinBounds ([ov], [(z1, cu)], NONE, SOME cap)
                                       else ()
                                     end;
                                 capV (v + 1))
                          in capV 0; capK (k + 1) end
                    in capK 0 end
                  else ()

                (* Edge transit and slack constraints + safe LP big-M strengthenings *)
                val allNonNegTransit = ref true
                val vehTransitIntervals = Array.array (nv, [] : Cp.interval_id list)

                fun postEdgeTransit (arcLit : Cp.lit, v : int, u1 : int, u2 : int, trackBreakIv : bool) : unit =
                  let
                    val t = (Vector.sub (#transits dim, v)) (u1, u2)
                    val () = if IntInf.< (t, z0) then allNonNegTransit := false else ()
                    val (sLo, sHi) = Vector.sub (#slackWindows dim, u1)
                    val minD = IntInf.+ (t, sLo)
                    val maxD = IntInf.+ (t, sHi)
                    val c1 = Vector.sub (cVars, u1)
                    val c2 = Vector.sub (cVars, u2)
                    val lo1 = Array.sub (effLo, d * ni + u1)
                    val hi1 = Array.sub (effHi, d * ni + u1)
                    val lo2 = Array.sub (effLo, d * ni + u2)
                    val hi2 = Array.sub (effHi, d * ni + u2)
                    val mLo = maxI (z0, IntInf.- (IntInf.+ (hi1, minD), lo2))
                    val mHi = maxI (z0, IntInf.- (IntInf.- (hi2, lo1), maxD))
                  in
                    addLinBounds ([arcLit], [(z1, c2), (zNeg1, c1)], SOME minD, SOME maxD);
                    if IntInf.> (mLo, z0) andalso IntInf.<= (mLo, lpBigMLimit)
                       andalso IntInf.<= (IntInf.abs minD, lpBigMLimit) then
                      addLinBounds ([], [(z1, c1), (zNeg1, c2), (mLo, arcLit)], NONE, SOME (IntInf.- (mLo, minD)))
                    else ();
                    if IntInf.> (mHi, z0) andalso IntInf.<= (mHi, lpBigMLimit)
                       andalso IntInf.<= (IntInf.abs maxD, lpBigMLimit) then
                      addLinBounds ([], [(z1, c2), (zNeg1, c1), (mHi, arcLit)], NONE, SOME (IntInf.+ (mHi, maxD)))
                    else ();
                    if trackBreakIv andalso IntInf.> (t, z0)
                       andalso not (List.null (Vector.sub (Vector.sub (mandBreaksByDimVeh, d), v))) then
                      let
                        val ivId = addIntervalCon (
                          [arcLit],
                          Cp.varExpr c1,
                          Cp.constExpr t,
                          Cp.affineExpr (z1, c1, t)
                        )
                      in
                        Array.update (vehTransitIntervals, v, ivId :: Array.sub (vehTransitIntervals, v))
                      end
                    else ()
                  end

                val () =
                  List.app (fn eb =>
                    case eb of
                      EdgeHomo {lit, k1, k2, repVeh} =>
                        postEdgeTransit (lit, repVeh, Vector.sub (visits, k1), Vector.sub (visits, k2), false)
                    | EdgeVeh {lit, v, fromIdx, toIdx} =>
                        postEdgeTransit (lit, v, fromIdx, toIdx, true)) allEdges

                (* Valid redundant P&D cumul precedence when all transits in dimension d are >= 0 *)
                val () =
                  if !allNonNegTransit then
                    Vector.app (fn (pd : M.pickup_delivery) =>
                      let
                        val pIdx = #pickup pd
                        val dIdx = #delivery pd
                        val vp = Vector.sub (visitVars, Array.sub (idxToVisit, pIdx))
                      in
                        addLinBounds ([vp], [(z1, Vector.sub (cVars, pIdx)), (zNeg1, Vector.sub (cVars, dIdx))],
                                      NONE, SOME z0)
                      end) pds
                  else ()

                (* Vehicle span upper bounds and span linear costs *)
                val () =
                  let
                    fun loopSpan v =
                      if v >= nv then ()
                      else
                        let
                          val uv = Vector.sub (usedVars, v)
                          val cs = Vector.sub (cVars, Vector.sub (startIdx, v))
                          val ce = Vector.sub (cVars, Vector.sub (endIdx, v))
                          val sLo = Array.sub (effLo, d * ni + Vector.sub (startIdx, v))
                          val sHi = Array.sub (effHi, d * ni + Vector.sub (startIdx, v))
                          val eLo = Array.sub (effLo, d * ni + Vector.sub (endIdx, v))
                          val eHi = Array.sub (effHi, d * ni + Vector.sub (endIdx, v))
                          val ubOpt = Vector.sub (#spanUpperBounds dim, v)
                          val sCoeff = Vector.sub (#spanCostCoeffs dim, v)
                        in
                          (case ubOpt of
                             NONE => ()
                           | SOME ub => addLinBounds ([uv], [(z1, ce), (zNeg1, cs)], NONE, SOME ub));
                          if IntInf.> (sCoeff, z0) then
                            let
                              val spLo = minI (z0, IntInf.- (eLo, sHi))
                              val spHi0 = maxI (z0, IntInf.- (eHi, sLo))
                              val spHi = case ubOpt of NONE => spHi0 | SOME ub => maxI (spLo, minI (spHi0, ub))
                              val spVar = newInt ("span_" ^ dStr ^ "_" ^ Int.toString v, spLo, spHi)
                            in
                              addLinEq ([uv], [(z1, spVar), (zNeg1, ce), (z1, cs)], z0);
                              addLinEq ([Cp.notLit uv], [(z1, spVar)], z0);
                              addObjTerm (sCoeff, spVar)
                            end
                          else ();
                          loopSpan (v + 1)
                        end
                  in loopSpan 0 end

                (* Global span cost across active vehicles *)
                val () =
                  let val gCoeff = #globalSpanCostCoeff dim
                  in
                    if IntInf.> (gCoeff, z0) then
                      let
                        val au = getAnyUsed ()
                        fun minMaxOver (idxVec : int vector) : IntInf.int * IntInf.int =
                          let
                            val i0 = Vector.sub (idxVec, 0)
                            val lo0 = Array.sub (effLo, d * ni + i0)
                            val hi0 = Array.sub (effHi, d * ni + i0)
                            fun go (v, mn, mx) =
                              if v >= nv then (mn, mx)
                              else
                                let val iv = Vector.sub (idxVec, v)
                                in go (v + 1, minI (mn, Array.sub (effLo, d * ni + iv)),
                                              maxI (mx, Array.sub (effHi, d * ni + iv))) end
                          in go (1, lo0, hi0) end
                        val (minS, maxS) = minMaxOver startIdx
                        val (minE, maxE) = minMaxOver endIdx
                        val gMinV = newInt ("gmin_" ^ dStr, minS, maxS)
                        val gMaxV = newInt ("gmax_" ^ dStr, minE, maxE)
                        val gSpanHi = maxI (z0, IntInf.- (maxE, minS))
                        val gSpanV = newInt ("gspan_" ^ dStr, z0, gSpanHi)
                        fun linkV v =
                          if v >= nv then ()
                          else
                            let
                              val uv = Vector.sub (usedVars, v)
                              val cs = Vector.sub (cVars, Vector.sub (startIdx, v))
                              val ce = Vector.sub (cVars, Vector.sub (endIdx, v))
                            in
                              addLinBounds ([uv], [(z1, gMinV), (zNeg1, cs)], NONE, SOME z0);
                              addLinBounds ([uv], [(z1, ce), (zNeg1, gMaxV)], NONE, SOME z0);
                              linkV (v + 1)
                            end
                      in
                        linkV 0;
                        addLinBounds ([au], [(z1, gMaxV), (zNeg1, gMinV), (zNeg1, gSpanV)], NONE, SOME z0);
                        addLinEq ([Cp.notLit au], [(z1, gSpanV)], z0);
                        addLinEq ([Cp.notLit au], [(z1, gMinV)], minS);
                        addLinEq ([Cp.notLit au], [(z1, gMaxV)], minE);
                        addObjTerm (gCoeff, gSpanV)
                      end
                    else ()
                  end

                (* Soft lower/upper linear penalties & convex piecewise-linear cumul costs *)
                val () =
                  let
                    fun loopIdx i =
                      if i >= ni then ()
                      else
                        let
                          val ci = Vector.sub (cVars, i)
                          val act = Vector.sub (actLitOfIdx, i)
                          val loI = Array.sub (effLo, d * ni + i)
                          val hiI = Array.sub (effHi, d * ni + i)
                          val () =
                            case Vector.sub (#softLowerBounds dim, i) of
                              NONE => ()
                            | SOME (b, coeff) =>
                                if IntInf.> (coeff, z0) then
                                  let val maxV = maxI (z0, IntInf.- (b, loI))
                                  in
                                    if IntInf.> (maxV, z0) then
                                      let val sv = newInt ("slo_" ^ dStr ^ "_" ^ Int.toString i, z0, maxV)
                                      in
                                        addLinBounds ([act], [(z1, sv), (z1, ci)], SOME b, NONE);
                                        addLinEq ([Cp.notLit act], [(z1, sv)], z0);
                                        addObjTerm (coeff, sv)
                                      end
                                    else ()
                                  end
                                else ()
                          val () =
                            case Vector.sub (#softUpperBounds dim, i) of
                              NONE => ()
                            | SOME (b, coeff) =>
                                if IntInf.> (coeff, z0) then
                                  let val maxV = maxI (z0, IntInf.- (hiI, b))
                                  in
                                    if IntInf.> (maxV, z0) then
                                      let val sv = newInt ("shi_" ^ dStr ^ "_" ^ Int.toString i, z0, maxV)
                                      in
                                        addLinBounds ([act], [(z1, sv), (zNeg1, ci)], SOME (IntInf.~ b), NONE);
                                        addLinEq ([Cp.notLit act], [(z1, sv)], z0);
                                        addObjTerm (coeff, sv)
                                      end
                                    else ()
                                  end
                                else ()
                          val () =
                            case Vector.sub (#piecewiseCosts dim, i) of
                              NONE => ()
                            | SOME pwl =>
                                (case Pwl.rangeBounds (pwl, loI, hiI) of
                                   NONE => ()
                                 | SOME {minY, maxY} =>
                                     let
                                       val pv = newInt ("pwl_" ^ dStr ^ "_" ^ Int.toString i,
                                                        minI (z0, minY), maxI (z0, maxY))
                                       val segs = Pwl.segments pwl
                                     in
                                       List.app (fn (s : Pwl.segment) =>
                                         let
                                           val rhs = IntInf.- (#startY s, IntInf.* (#slope s, #startX s))
                                         in
                                           addLinBounds ([act], [(z1, pv), (IntInf.~ (#slope s), ci)], SOME rhs, NONE)
                                         end) segs;
                                       addLinEq ([Cp.notLit act], [(z1, pv)], z0);
                                       addObjTerm (z1, pv)
                                     end)
                        in
                          loopIdx (i + 1)
                        end
                  in loopIdx 0 end

                (* Mandatory driver breaks via Interval + NoOverlap *)
                val brkVarsPerVeh =
                  Vector.tabulate (nv, fn v =>
                    let
                      val mandBrks = Vector.sub (Vector.sub (mandBreaksByDimVeh, d), v)
                    in
                      if List.null mandBrks orelse not (Array.sub (vehValid, v)) then []
                      else
                        let
                          val uv = Vector.sub (usedVars, v)
                          val cs = Vector.sub (cVars, Vector.sub (startIdx, v))
                          val ce = Vector.sub (cVars, Vector.sub (endIdx, v))
                          val brkIvsRev = ref ([] : Cp.interval_id list)
                          fun mkBreaks ([], _, acc) = List.rev acc
                            | mkBreaks ((brk : M.break_interval) :: rest, j, acc) =
                                let
                                  val bv = newInt ("brk_" ^ dStr ^ "_" ^ Int.toString v ^ "_" ^ Int.toString j,
                                                   #startMin brk, #startMax brk)
                                  val dur = #duration brk
                                  val () = addLinBounds ([uv], [(z1, bv), (zNeg1, cs)], SOME z0, NONE)
                                  val () = addLinBounds ([uv], [(z1, ce), (zNeg1, bv)], SOME dur, NONE)
                                  val ivId = addIntervalCon (
                                    [uv],
                                    Cp.varExpr bv,
                                    Cp.constExpr dur,
                                    Cp.affineExpr (z1, bv, dur)
                                  )
                                in
                                  brkIvsRev := ivId :: !brkIvsRev;
                                  mkBreaks (rest, j + 1, bv :: acc)
                                end
                          val bVars = mkBreaks (mandBrks, 0, [])
                          val allIvs = List.rev (!brkIvsRev) @ Array.sub (vehTransitIntervals, v)
                        in
                          if List.length allIvs >= 2 then
                            addCon ([], Cp.NoOverlap (Vector.fromList allIvs))
                          else ();
                          bVars
                        end
                    end)
                val () = breakListRev := (#name dim, brkVarsPerVeh) :: !breakListRev
              in
                buildDim (d + 1)
              end
          val () = buildDim 0

          val cumulList = List.rev (!cumulListRev)
          val breakList = List.rev (!breakListRev)

          (* ---- 9. Post CpModel.Routes with per-dimension NodeExpressions ---- *)
          val routeDims =
            Vector.fromList (List.map (fn (_, cVars) =>
              Vector.tabulate (numRouteNodes, fn rn =>
                if rn = 0 then Cp.constExpr z0
                else if rn <= nv then Cp.varExpr (Vector.sub (cVars, Vector.sub (startIdx, rn - 1)))
                else if rn <= 2 * nv then Cp.varExpr (Vector.sub (cVars, Vector.sub (endIdx, rn - 1 - nv)))
                else Cp.varExpr (Vector.sub (cVars, Vector.sub (visits, rn - 1 - 2 * nv))))) cumulList)
          val () = addCon ([], Cp.Routes {
            tails = Vector.fromList (List.rev (!rTailsRev)),
            heads = Vector.fromList (List.rev (!rHeadsRev)),
            literals = Vector.fromList (List.rev (!rLitsRev)),
            dimensions = routeDims
          })

          (* ---- 10. Attach Exact Integer Objective & Optional Solution Hint ---- *)
          val objTerms = List.map (fn (v, c) => (c, v)) (IntMap.toList (!objMap))
          val () = cpRef := Cp.minimize (objTerms, 0.0) (!cpRef)

          val arcVarsVec = Vector.fromList (List.rev (!arcVarsRev))

          val () =
            case freezeOpt of
              NONE => ()
            | SOME {routes, schedules, ...} =>
                let
                  val mCur = !cpRef
                  val hMap = ref (IntMap.empty : IntInf.int IntMap.map)
                  fun setH (varId : int, x : IntInf.int) : unit =
                    if D.member (Cp.varDomain (mCur, varId), x) then
                      hMap := IntMap.insert (!hMap, varId, x)
                    else ()
                  val () =
                    Vector.appi (fn (v, uv) =>
                      setH (uv, if Array.sub (hintUsed, v) then z1 else z0)) usedVars
                  val () =
                    Vector.appi (fn (k, vk) =>
                      let val hv = Array.sub (hintVehOfVisit, k)
                      in
                        setH (vk, if hv >= 0 then z1 else z0);
                        setH (Vector.sub (posVars, k), ii (Array.sub (hintPosOfVisit, k)));
                        let
                          fun setOnV v =
                            if v >= nv then ()
                            else
                              (case Array.sub (onVehArr, k * nv + v) of
                                 NONE => ()
                               | SOME ov => setH (ov, if hv = v then z1 else z0);
                               setOnV (v + 1))
                        in setOnV 0 end
                      end) visitVars
                  val () =
                    Vector.app (fn (veh, fromI, toI, varId) =>
                      let
                        val isUsedEdge =
                          if Array.sub (hintNext, fromI) <> toI then false
                          else if veh < 0 then true
                          else if I.isStart (idx, fromI) then true
                          else
                            let val kf = Array.sub (idxToVisit, fromI)
                            in kf >= 0 andalso Array.sub (hintVehOfVisit, kf) = veh end
                      in
                        setH (varId, if isUsedEdge then z1 else z0)
                      end) arcVarsVec
                  val () =
                    let
                      fun setAgg1 k1 =
                        if k1 >= nVisits then ()
                        else
                          let
                            val u1 = Vector.sub (visits, k1)
                            fun setAgg2 k2 =
                              if k2 >= nVisits then ()
                              else
                                let val av = Array.sub (aggVisitArc, k1 * nVisits + k2)
                                in
                                  if av >= 0 then
                                    setH (av, if Array.sub (hintNext, u1) = Vector.sub (visits, k2) then z1 else z0)
                                  else ();
                                  setAgg2 (k2 + 1)
                                end
                          in setAgg2 0; setAgg1 (k1 + 1) end
                    in setAgg1 0 end
                  val () =
                    List.app (fn (dName, cVars) =>
                      case List.find (fn (sc : C.dim_schedule) => #dimension sc = dName) schedules of
                        NONE => ()
                      | SOME sc =>
                          let
                            fun hintVeh v =
                              if v >= nv then ()
                              else
                                let
                                  val vis = Vector.sub (routes, v)
                                  val cv = Vector.sub (#cumuls sc, v)
                                in
                                  if not (List.null vis) then
                                    let
                                      val seq = Vector.fromList (Vector.sub (startIdx, v) :: vis @ [Vector.sub (endIdx, v)])
                                    in
                                      if Vector.length cv = Vector.length seq then
                                        Vector.appi (fn (r, u) =>
                                          setH (Vector.sub (cVars, u), Vector.sub (cv, r))) seq
                                      else ()
                                    end
                                  else ();
                                  hintVeh (v + 1)
                                end
                          in hintVeh 0 end) cumulList
                  val () =
                    List.app (fn (dName, bVarVec) =>
                      case List.find (fn (sc : C.dim_schedule) => #dimension sc = dName) schedules of
                        NONE => ()
                      | SOME sc =>
                          Vector.appi (fn (v, bVars) =>
                            let val bs = Vector.sub (#breakStarts sc, v)
                            in
                              if List.length bVars = List.length bs then
                                List.app setH (ListPair.zip (bVars, bs))
                              else ()
                            end) bVarVec) breakList
                in
                  cpRef := Cp.setSolutionHint (IntMap.toList (!hMap)) mCur
                end
        in
          {
            model = !cpRef,
            arcVars = arcVarsVec,
            visitVars = visitVars,
            vehicleUsedVars = usedVars,
            cumulVars = cumulList,
            breakVars = breakList
          }
        end
    end handle CpE.Error {code = CpE.LimitExceeded, message} => E.fail (E.LimitExceeded, message)
             | CpE.Error {message, ...} => E.fail (E.InvalidModel, message)

  fun toCpModelWithLimits (lim : L.t) (model : M.t) : translation =
    let
      val cpLim = makeCpLimits (lim, #maxConflicts defaultOptions, #maxTimeSteps defaultOptions)
    in
      buildTranslation (lim, cpLim, model, NONE)
    end

  fun toCpModel (model : M.t) : translation =
    toCpModelWithLimits (#limits (M.inspect model)) model

  fun decodeSolutionWithStatus (model : M.t, trans : translation, cpSol : IntInf.int vector,
                                st : RS.status, steps : int) : RS.solution option =
    let
      val mv = M.inspect model
      val idx = #index mv
      val nv = I.numVehicles idx
      val ni = I.numIndices idx
      val visits = I.visitIndices idx
      val nVisits = Vector.length visits
      val nCpVars = Cp.numVars (#model trans)
    in
      if Vector.length cpSol <> nCpVars then NONE
      else
        let
          val nextOf = Array.array (ni, ~1)
          val dupErr = ref false
          val () =
            Vector.app (fn (_, fromI, toI, varId) =>
              if varId >= 0 andalso varId < nCpVars andalso Vector.sub (cpSol, varId) = z1 then
                if Array.sub (nextOf, fromI) >= 0 then dupErr := true
                else Array.update (nextOf, fromI, toI)
              else ()) (#arcVars trans)
        in
          if !dupErr then NONE
          else
            let
              val routesArr = Array.array (nv, [] : int list)
              val decodeOk = ref true
              fun buildRoute v =
                if v >= nv then ()
                else
                  let
                    val uv = Vector.sub (#vehicleUsedVars trans, v)
                  in
                    if Vector.sub (cpSol, uv) = z0 then
                      (Array.update (routesArr, v, []); buildRoute (v + 1))
                    else
                      let
                        val sIdx = I.startOfVehicle (idx, v)
                        val eIdx = I.endOfVehicle (idx, v)
                        fun walk (cur, count, acc) =
                          if cur = eIdx then SOME (List.rev acc)
                          else if count > nVisits orelse cur < 0 orelse cur >= ni orelse not (I.isVisit (idx, cur)) then
                            NONE
                          else walk (Array.sub (nextOf, cur), count + 1, cur :: acc)
                      in
                        case walk (Array.sub (nextOf, sIdx), 0, []) of
                          NONE => decodeOk := false
                        | SOME r => (Array.update (routesArr, v, r); buildRoute (v + 1))
                      end
                  end
              val () = buildRoute 0
            in
              if not (!decodeOk) then NONE
              else
                let
                  val routes = Array.vector routesArr
                  val visited = Array.array (ni, false)
                  val () =
                    Vector.app (fn vis => List.app (fn u => Array.update (visited, u, true)) vis) routes
                  val unperfRev = ref ([] : int list)
                  val () =
                    Vector.app (fn u =>
                      if not (Array.sub (visited, u)) then unperfRev := u :: !unperfRev else ()) visits
                  val unperformed = List.rev (!unperfRev)

                  (* Decode explicit per-dimension cumul & break schedules from cpSol *)
                  val scheds =
                    List.map (fn (dName, cVars) =>
                      let
                        val bVarVecOpt =
                          Option.map #2 (List.find (fn (nm, _) => nm = dName) (#breakVars trans))
                        val cumuls =
                          Vector.tabulate (nv, fn v =>
                            let val vis = Vector.sub (routes, v)
                            in
                              if List.null vis then Vector.fromList []
                              else
                                let
                                  val sIdx = I.startOfVehicle (idx, v)
                                  val eIdx = I.endOfVehicle (idx, v)
                                  val seq = Vector.fromList (sIdx :: vis @ [eIdx])
                                in
                                  Vector.map (fn u => Vector.sub (cpSol, Vector.sub (cVars, u))) seq
                                end
                            end)
                        val brkStarts =
                          Vector.tabulate (nv, fn v =>
                            if List.null (Vector.sub (routes, v)) then []
                            else
                              case bVarVecOpt of
                                NONE => []
                              | SOME bvv => List.map (fn bv => Vector.sub (cpSol, bv)) (Vector.sub (bvv, v)))
                      in
                        {dimension = dName, cumuls = cumuls, breakStarts = brkStarts}
                      end) (#cumulVars trans)

                  val rep1 = C.verifyWithSchedules (model, routes, scheds)
                  val rep2 = C.verify (model, routes)
                  val bestRepOpt =
                    case (#feasible rep1, #costs rep1, #feasible rep2, #costs rep2) of
                      (true, SOME c1, true, SOME c2) =>
                        if IntInf.< (#totalCost c2, #totalCost c1) then SOME (c2, #schedules rep2)
                        else SOME (c1, #schedules rep1)
                    | (true, SOME c1, _, _) => SOME (c1, #schedules rep1)
                    | (_, _, true, SOME c2) => SOME (c2, #schedules rep2)
                    | _ => NONE
                in
                  case bestRepOpt of
                    NONE => NONE
                  | SOME (cb, finalScheds) =>
                      SOME {
                        status = st,
                        routes = routes,
                        unperformed = unperformed,
                        totalCost = #totalCost cb,
                        costs = cb,
                        schedules = finalScheds,
                        lsSteps = steps,
                        solutionsFound = 1
                      }
                end
            end
        end
    end

  fun decodeSolution (model : M.t, trans : translation, cpSol : IntInf.int vector) : RS.solution option =
    decodeSolutionWithStatus (model, trans, cpSol, RS.Success, 0)

  fun solveExact (opts : options) (model : M.t) : RS.solution =
    let
      val () = validateOptions opts
      val mv = M.inspect model
      val nv = I.numVehicles (#index mv)
      val cpLim = makeCpLimits (#limits opts, #maxConflicts opts, #maxTimeSteps opts)
      val trans = buildTranslation (#limits opts, cpLim, model, NONE)
      val cpOpts = makeCpSolverOptions cpLim
      val resp =
        CpS.solve cpOpts (#model trans)
        handle CpE.Error {code = CpE.LimitExceeded, message} => E.fail (E.LimitExceeded, message)
             | CpE.Error {message, ...} => E.fail (E.InvalidModel, message)
      val steps = infToIntClamped (#numBranches (#stats resp))
    in
      case #status resp of
        CpS.Optimal =>
          (case decodeSolutionWithStatus (model, trans, #solution resp, RS.Optimal, steps) of
             SOME sol => sol
           | NONE => emptySolution (nv, RS.Invalid, steps, 0))
      | CpS.Feasible =>
          (case decodeSolutionWithStatus (model, trans, #solution resp, RS.PartialLocalOptNotReached, steps) of
             SOME sol => sol
           | NONE => emptySolution (nv, RS.Invalid, steps, 0))
      | CpS.Infeasible => emptySolution (nv, RS.Infeasible, steps, 0)
      | CpS.Unknown => emptySolution (nv, RS.FailLimit, steps, 0)
      | CpS.ModelInvalid => emptySolution (nv, RS.Invalid, steps, 0)
    end

  fun verifyBaseline (model : M.t, sol : RS.solution) : (IntInf.int * C.dim_schedule list) option =
    let
      val rep1 = C.verifyWithSchedules (model, #routes sol, #schedules sol)
    in
      case (#feasible rep1, #costs rep1) of
        (true, SOME c1) => SOME (#totalCost c1, #schedules rep1)
      | _ =>
          let val rep2 = C.verify (model, #routes sol)
          in
            case (#feasible rep2, #costs rep2) of
              (true, SOME c2) => SOME (#totalCost c2, #schedules rep2)
            | _ => NONE
          end
    end

  fun optimizeSubproblem (opts : options)
                         (model : M.t, currentSol : RS.solution, freeVehicles : int list) : RS.solution =
    let
      val () = validateOptions opts
      val mv = M.inspect model
      val idx = #index mv
      val nv = I.numVehicles idx
      val () = checkModelLimits (#limits opts, mv)
      val () =
        List.app (fn v =>
          if v < 0 orelse v >= nv then
            E.fail (E.InvalidVehicle, "free vehicle " ^ Int.toString v ^ " out of range")
          else ()) freeVehicles
    in
      if List.null freeVehicles orelse #status currentSol = RS.Optimal then currentSol
      else
        case verifyBaseline (model, currentSol) of
          NONE => currentSol
        | SOME (baseCost, baseScheds) =>
            let
              val freeArr = Array.array (nv, false)
              val () = List.app (fn v => Array.update (freeArr, v, true)) freeVehicles
              val isFreeVec = Array.vector freeArr
              val allFree = Vector.all (fn b => b) isFreeVec
              val cpLim = makeCpLimits (#limits opts, #maxConflicts opts, #maxTimeSteps opts)
              val freeze : freeze_spec = {
                routes = #routes currentSol,
                schedules = baseScheds,
                isFreeVeh = isFreeVec
              }
              val trans = buildTranslation (#limits opts, cpLim, model, SOME freeze)
              val cpOpts = makeCpSolverOptions cpLim
              val resp =
                CpS.solve cpOpts (#model trans)
                handle CpE.Error {code = CpE.LimitExceeded, message} => E.fail (E.LimitExceeded, message)
                     | CpE.Error {message, ...} => E.fail (E.InvalidModel, message)
              val steps = infToIntClamped (#numBranches (#stats resp))
            in
              case #status resp of
                CpS.Optimal =>
                  let
                    val newSt = if allFree then RS.Optimal else RS.Success
                  in
                    case decodeSolutionWithStatus (model, trans, #solution resp, newSt,
                                                   #lsSteps currentSol + steps) of
                      NONE => currentSol
                    | SOME newSol =>
                        if IntInf.< (#totalCost newSol, baseCost) then
                          {
                            status = #status newSol,
                            routes = #routes newSol,
                            unperformed = #unperformed newSol,
                            totalCost = #totalCost newSol,
                            costs = #costs newSol,
                            schedules = #schedules newSol,
                            lsSteps = #lsSteps newSol,
                            solutionsFound = #solutionsFound currentSol + 1
                          }
                        else if allFree andalso #totalCost newSol = baseCost then
                          {
                            status = RS.Optimal,
                            routes = #routes currentSol,
                            unperformed = #unperformed currentSol,
                            totalCost = #totalCost currentSol,
                            costs = #costs currentSol,
                            schedules = #schedules currentSol,
                            lsSteps = #lsSteps currentSol + steps,
                            solutionsFound = #solutionsFound currentSol
                          }
                        else currentSol
                  end
              | CpS.Feasible =>
                  (case decodeSolutionWithStatus (model, trans, #solution resp,
                                                  RS.PartialLocalOptNotReached,
                                                  #lsSteps currentSol + steps) of
                     NONE => currentSol
                   | SOME newSol =>
                       if IntInf.< (#totalCost newSol, baseCost) then
                         {
                           status = #status newSol,
                           routes = #routes newSol,
                           unperformed = #unperformed newSol,
                           totalCost = #totalCost newSol,
                           costs = #costs newSol,
                           schedules = #schedules newSol,
                           lsSteps = #lsSteps newSol,
                           solutionsFound = #solutionsFound currentSol + 1
                         }
                       else currentSol)
              | _ => currentSol
            end
    end

  fun improveWithSat (opts : options) (model : M.t, currentSol : RS.solution) : RS.solution =
    let
      val () = validateOptions opts
      val mv = M.inspect model
      val idx = #index mv
      val nv = I.numVehicles idx
      val nVisits = Vector.length (I.visitIndices idx)
      val () = checkModelLimits (#limits opts, mv)
    in
      if #status currentSol = RS.Optimal then currentSol
      else
        case verifyBaseline (model, currentSol) of
          NONE => currentSol
        | SOME _ =>
            if nv = 1 orelse (nVisits <= 12 andalso nv <= 4) then
              optimizeSubproblem opts (model, currentSol, List.tabulate (nv, fn v => v))
            else
              let
                val numSub = nv + Int.min (10, nv * (nv - 1) div 2)
                val subOpts : options = {
                  limits = #limits opts,
                  maxConflicts = Int.max (100, #maxConflicts opts div Int.max (1, numSub)),
                  maxTimeSteps = Int.max (200, #maxTimeSteps opts div Int.max (1, numSub))
                }
                (* 1. Single-vehicle exact optimization sweep *)
                fun sweepSingle (v, sol) =
                  if v >= nv then sol
                  else sweepSingle (v + 1, optimizeSubproblem subOpts (model, sol, [v]))
                val sol1 = sweepSingle (0, currentSol)

                (* 2. Pairwise inter-route exact optimization sweep (up to 10 pairs) *)
                val pairs =
                  let
                    fun gen1 (v1, acc) =
                      if v1 >= nv then List.rev acc
                      else
                        let
                          fun gen2 (v2, a) =
                            if v2 >= nv then a
                            else gen2 (v2 + 1, (v1, v2) :: a)
                        in gen1 (v1 + 1, gen2 (v1 + 1, acc)) end
                  in gen1 (0, []) end
                fun sweepPairs ([], _, sol) = sol
                  | sweepPairs (_, 0, sol) = sol
                  | sweepPairs ((v1, v2) :: rest, rem, sol) =
                      sweepPairs (rest, rem - 1, optimizeSubproblem subOpts (model, sol, [v1, v2]))
              in
                sweepPairs (pairs, 10, sol1)
              end
    end

  fun satCallback (opts : options) (model : M.t) : RS.solution option =
    let
      val sol = solveExact opts model
    in
      case #status sol of
        RS.Optimal => SOME sol
      | RS.Infeasible => SOME sol
      | RS.Success => SOME sol
      | RS.PartialLocalOptNotReached => SOME sol
      | _ => NONE
    end
end
