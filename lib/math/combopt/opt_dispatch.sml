(* Multi-backend optimization dispatcher (`OptDispatch`) uniting all pure-SML
   solvers over `OptModel.t` with automatic backend routing, network-flow LP
   detection, IIS extraction, and immutable incremental warm-start sessions.

   Implements: OPT_DISPATCH *)
structure OptDispatch :> OPT_DISPATCH =
struct
  structure E = OptError
  structure L = OptLimits
  structure M = OptModel
  structure C = CpModel
  structure CS = CpSolver
  structure CL = CpSatLimits
  structure CE = CpSatError

  datatype backend =
      BackendAuto
    | BackendGlop
    | BackendPdlp
    | BackendIpm
    | BackendMilp
    | BackendCpSat
    | BackendBop
    | BackendMinCostFlow
    | BackendQp
    | BackendSocp
    | BackendSdp
    | BackendNlp
    | BackendMinlp

  type options = {
    backend : backend,
    limits : OptLimits.t,
    cpLimits : CpSatLimits.t,
    maxTimeSteps : int,
    maxConflicts : int,
    scaleFactor : int,
    enableNetworkDetection : bool,
    callback : (OptModel.callback_event -> OptModel.callback_action) option
  }

  type warm_cache = {
    primal : RealVector.vector option,
    dual : RealVector.vector option,
    basis : OptLp.warm_basis option
  }

  type session = {
    options : options,
    model : OptModel.t,
    selectedBackend : backend,
    warm : warm_cache
  }

  val defaultOptions : options = {
    backend = BackendAuto,
    limits = L.default,
    cpLimits = CL.default,
    maxTimeSteps = 10000,
    maxConflicts = 50000,
    scaleFactor = 1000,
    enableNetworkDetection = true,
    callback = NONE
  }

  val z0 : IntInf.int = IntInf.fromInt 0
  val z1 : IntInf.int = IntInf.fromInt 1
  fun ii (k : int) : IntInf.int = IntInf.fromInt k

  val emptyWarm : warm_cache = {
    primal = NONE,
    dual = NONE,
    basis = NONE
  }

  val maxSafeInt : int =
    case Int.maxInt of
      SOME k => k
    | NONE => 1073741823

  val maxSafeIntInf : IntInf.int = ii maxSafeInt

  fun intInfToReal (x : IntInf.int) : real =
    Rational.toReal (Rational.fromIntInf x)

  fun intInfToClampedInt (x : IntInf.int) : int =
    if IntInf.< (x, z0) then 0
    else if IntInf.> (x, maxSafeIntInf) then maxSafeInt
    else IntInf.toInt x

  fun roundToIntInf (x : real) : IntInf.int =
    if Real.isFinite x then IntInf.fromLarge (Real.toLargeInt IEEEReal.TO_NEAREST x)
    else E.fail (E.NonFiniteInput, "OptDispatch: non-finite value in integer conversion")

  fun floorToIntInf (x : real) : IntInf.int =
    if Real.isFinite x then IntInf.fromLarge (Real.toLargeInt IEEEReal.TO_NEGINF x)
    else E.fail (E.NonFiniteInput, "OptDispatch: non-finite value in floor conversion")

  fun ceilToIntInf (x : real) : IntInf.int =
    if Real.isFinite x then IntInf.fromLarge (Real.toLargeInt IEEEReal.TO_POSINF x)
    else E.fail (E.NonFiniteInput, "OptDispatch: non-finite value in ceiling conversion")

  fun isNearInt (tol : real, x : real) : bool =
    Real.isFinite x andalso Real.abs (x - Real.realRound x) <= tol

  fun zerosVec (n : int) : RealVector.vector =
    RealVector.tabulate (n, fn _ => 0.0)

  fun clampReal (lo : real, hi : real, x : real) : real =
    let
      val x1 = if Real.isFinite lo andalso x < lo then lo else x
    in
      if Real.isFinite hi andalso x1 > hi then hi else x1
    end

  fun dotVec (a : RealVector.vector, b : RealVector.vector) : real =
    let
      val n = RealVector.length a
      fun go (i, acc) =
        if i >= n then acc
        else go (i + 1, acc + RealVector.sub (a, i) * RealVector.sub (b, i))
    in
      go (0, 0.0)
    end

  fun backendName (b : backend) : string =
    case b of
      BackendAuto => "auto"
    | BackendGlop => "glop"
    | BackendPdlp => "pdlp"
    | BackendIpm => "ipm"
    | BackendMilp => "milp"
    | BackendCpSat => "cpsat"
    | BackendBop => "bop"
    | BackendMinCostFlow => "min_cost_flow"
    | BackendQp => "qp"
    | BackendSocp => "socp"
    | BackendSdp => "sdp"
    | BackendNlp => "nlp"
    | BackendMinlp => "minlp"

  fun mapCpSatExn (CE.Error {code, message}) : 'a =
      (case code of
         CE.LimitExceeded => E.fail (E.LimitExceeded, "CpSat: " ^ message)
       | CE.InvalidConfig => E.fail (E.InvalidConfig, "CpSat: " ^ message)
       | CE.InvalidVar => E.fail (E.ShapeMismatch, "CpSat: " ^ message)
       | _ => E.fail (E.InvalidModel, "CpSat: " ^ message))
    | mapCpSatExn ex = raise ex

  fun mapGraphExn (GraphError.GraphError {code, message}) : 'a =
      (case code of
         GraphError.LimitExceeded => E.fail (E.LimitExceeded, "MinCostFlow: " ^ message)
       | GraphError.BudgetExceeded => E.fail (E.LimitExceeded, "MinCostFlow: " ^ message)
       | _ => E.fail (E.InvalidModel, "MinCostFlow: " ^ message))
    | mapGraphExn ex = raise ex

  fun validateOptions (opts : options) : unit =
    let
      val () = L.validate (#limits opts)
      val () = CL.validate (#cpLimits opts) handle e as CE.Error _ => mapCpSatExn e
    in
      if #maxTimeSteps opts <= 0 then
        E.fail (E.InvalidConfig, "OptDispatch maxTimeSteps must be positive")
      else if #maxConflicts opts <= 0 then
        E.fail (E.InvalidConfig, "OptDispatch maxConflicts must be positive")
      else if #scaleFactor opts <= 0 then
        E.fail (E.InvalidConfig, "OptDispatch scaleFactor must be positive")
      else ()
    end

  fun getRealOpt (m : M.t, key : string, def : real) : real =
    case M.getOption (key, m) of SOME (M.OptReal r) => r | _ => def

  fun getIntOpt (m : M.t, key : string, def : int) : int =
    case M.getOption (key, m) of SOME (M.OptInt k) => k | _ => def

  fun getBoolOpt (m : M.t, key : string, def : bool) : bool =
    case M.getOption (key, m) of SOME (M.OptBool b) => b | _ => def

  fun dedupCoeffs (terms : (int * real) list) : (int * real) list =
    let
      val mp =
        List.foldl (fn ((j, cv), acc) =>
          let
            val prev = Option.getOpt (IntMap.find (acc, j), 0.0)
            val next = prev + cv
          in
            if Real.abs next <= 1.0e~12 then IntMap.remove (acc, j)
            else IntMap.insert (acc, j, next)
          end) IntMap.empty terms
    in
      IntMap.toList mp
    end

  fun isFixedZeroContinuous (v : M.model_view, j : int) : bool =
    Vector.sub (#varKinds v, j) = M.Continuous andalso
    Real.abs (RealVector.sub (#varLower v, j)) <= 1.0e~12 andalso
    Real.abs (RealVector.sub (#varUpper v, j)) <= 1.0e~12

  fun splitPromotedIndicators (m : M.t, v : M.model_view) : M.lin_con list * M.indicator_con list =
    let
      val inds = M.indicatorCons m
      val k = Vector.length inds
      fun go (i, linAcc, indAcc) =
        if i >= k then (List.rev linAcc, List.rev indAcc)
        else
          let val ic = Vector.sub (inds, i)
          in
            if isFixedZeroContinuous (v, #indicatorVar ic) then
              if #activateOnZero ic then
                go (i + 1,
                    {name = #name ic, coeffs = #coeffs ic,
                     lower = #lower ic, upper = #upper ic} :: linAcc,
                    indAcc)
              else go (i + 1, linAcc, indAcc)
            else go (i + 1, linAcc, ic :: indAcc)
          end
    in
      go (0, [], [])
    end

  fun buildLinMatrix (n : int, linCons : M.lin_con vector)
      : SparseMat.f64 * RealVector.vector * RealVector.vector =
    let
      val m = Vector.length linCons
      val trips = ref ([] : (int * int * real) list)
      val rLo = RealVector.tabulate (m, fn i => #lower (Vector.sub (linCons, i)))
      val rHi = RealVector.tabulate (m, fn i => #upper (Vector.sub (linCons, i)))
      val () = Vector.appi (fn (i, con) =>
        List.app (fn (j, cv) =>
          if Real.abs cv > 0.0 then trips := (i, j, cv) :: !trips else ()) (#coeffs con)) linCons
      val aMat =
        if List.null (!trips) then SparseMat.empty TensorDtype.f64 (m, n)
        else SparseMat.fromTriplets TensorDtype.f64 {rows = m, cols = n, entries = !trips}
    in
      (aMat, rLo, rHi)
    end

  fun evalLinPrimalRes (v : M.model_view, x : RealVector.vector) : real =
    let
      val n = RealVector.length (#varLower v)
      fun varViol (j, mx) =
        if j >= n then mx
        else
          let
            val xj = RealVector.sub (x, j)
            val lo = RealVector.sub (#varLower v, j)
            val hi = RealVector.sub (#varUpper v, j)
            val d1 = if Real.isFinite lo then Real.max (0.0, lo - xj) else 0.0
            val d2 = if Real.isFinite hi then Real.max (0.0, xj - hi) else 0.0
            val d3 =
              case Vector.sub (#varKinds v, j) of
                M.Continuous => 0.0
              | _ => Real.abs (xj - Real.realRound xj)
          in
            varViol (j + 1, Real.max (mx, Real.max (d1, Real.max (d2, d3))))
          end
      val vMx = varViol (0, 0.0)
      val cMx = Vector.foldl (fn (con, mx) =>
        let
          val lhs = List.foldl (fn ((j, cv), a) => a + cv * RealVector.sub (x, j)) 0.0 (#coeffs con)
          val d1 = if Real.isFinite (#lower con) then Real.max (0.0, #lower con - lhs) else 0.0
          val d2 = if Real.isFinite (#upper con) then Real.max (0.0, lhs - #upper con) else 0.0
        in
          Real.max (mx, Real.max (d1, d2))
        end) vMx (#linCons v)
    in
      cMx
    end

  fun evalLinObj (v : M.model_view, x : RealVector.vector) : real =
    dotVec (#linObj v, x) + #objOffset v

  fun emptySolution (st : OptLp.status, cls : M.problem_class, n : int, mLin : int, iters : int) : M.solution =
    {status = st,
     problemClass = cls,
     objVal = 0.0,
     x = zerosVec n,
     yLin = zerosVec mLin,
     zVars = zerosVec n,
     sdpPrimals = [],
     sdpDuals = [],
     primalRes = 0.0,
     dualRes = 0.0,
     dualityGap = 0.0,
     iterations = iters}

  (* ================================================================
     1. Pure Network-Flow LP Detection & Exact Min-Cost Flow Solver
     ================================================================ *)

  type net_flow_rep = {
    view : M.model_view,
    n : int,
    mLin : int,
    activeRow : bool vector,
    sigma : int vector,
    varLoInt : IntInf.int vector,
    varCapInt : IntInf.int vector,
    colOrigRows : (int * int) list vector,
    arcSrc : int vector,
    arcDst : int vector,
    isIsolated : bool vector,
    rowLoInt : IntInf.int option vector,
    rowHiInt : IntInf.int option vector,
    directInfeas : bool
  }

  fun analyzeNetworkFlow (m : M.t) : net_flow_rep option =
    if M.classify m <> M.ClassLp then NONE
    else if Vector.length (M.auxObjectives m) > 0 then NONE
    else if Vector.length (M.indicatorCons m) > 0 then NONE
    else
      let
        val v = M.inspect m
        val n = RealVector.length (#varLower v)
        val mLin = Vector.length (#linCons v)
        val intTol = 1.0e~9
      in
        if n <= 0 orelse mLin <= 0 then NONE
        else if not (Real.isFinite (#objOffset v)) then NONE
        else
          let
            val loArr = Array.array (n, z0)
            val capArr = Array.array (n, z0)
            fun checkVars j =
              if j >= n then true
              else
                let
                  val lo = RealVector.sub (#varLower v, j)
                  val hi = RealVector.sub (#varUpper v, j)
                  val cj = RealVector.sub (#linObj v, j)
                in
                  if not (Real.isFinite cj) then false
                  else if not (isNearInt (intTol, lo) andalso isNearInt (intTol, hi)) then false
                  else
                    let
                      val lZ = roundToIntInf lo
                      val hZ = roundToIntInf hi
                    in
                      if IntInf.> (lZ, hZ) then false
                      else
                        (Array.update (loArr, j, lZ);
                         Array.update (capArr, j, IntInf.- (hZ, lZ));
                         checkVars (j + 1))
                    end
                end
          in
            if not (checkVars 0) then NONE
            else
              let
                val activeArr = Array.array (mLin, false)
                val rowLoArr = Array.array (mLin, NONE : IntInf.int option)
                val rowHiArr = Array.array (mLin, NONE : IntInf.int option)
                val colRows = Array.array (n, [] : (int * int) list)
                val activeCount = ref 0
                val directInf = ref false

                fun checkRows i =
                  if i >= mLin then true
                  else
                    let
                      val con = Vector.sub (#linCons v, i)
                      val lo = #lower con
                      val hi = #upper con
                      val loFin = Real.isFinite lo
                      val hiFin = Real.isFinite hi
                    in
                      if not loFin andalso not hiFin then
                        checkRows (i + 1)
                      else if (loFin andalso not (isNearInt (intTol, lo)))
                              orelse (hiFin andalso not (isNearInt (intTol, hi))) then
                        false
                      else
                        let
                          val terms = dedupCoeffs (#coeffs con)
                        in
                          case terms of
                            [] =>
                              let
                                val lOpt = if loFin then SOME (roundToIntInf lo) else NONE
                                val hOpt = if hiFin then SOME (roundToIntInf hi) else NONE
                                val bad =
                                  (case lOpt of SOME lZ => IntInf.> (lZ, z0) | NONE => false) orelse
                                  (case hOpt of SOME hZ => IntInf.< (hZ, z0) | NONE => false)
                              in
                                if bad then directInf := true else ();
                                checkRows (i + 1)
                              end
                          | _ =>
                              let
                                fun scanTerms [] = true
                                  | scanTerms ((j, cv) :: rest) =
                                      if Real.abs (cv - 1.0) <= intTol then
                                        (Array.update (colRows, j, (i, 1) :: Array.sub (colRows, j));
                                         scanTerms rest)
                                      else if Real.abs (cv + 1.0) <= intTol then
                                        (Array.update (colRows, j, (i, ~1) :: Array.sub (colRows, j));
                                         scanTerms rest)
                                      else false
                              in
                                if not (scanTerms terms) then false
                                else
                                  (Array.update (activeArr, i, true);
                                   Array.update (rowLoArr, i, if loFin then SOME (roundToIntInf lo) else NONE);
                                   Array.update (rowHiArr, i, if hiFin then SOME (roundToIntInf hi) else NONE);
                                   activeCount := !activeCount + 1;
                                   checkRows (i + 1))
                              end
                        end
                    end
              in
                if not (checkRows 0) orelse !activeCount = 0 then NONE
                else
                  let
                    (* Every column must have at most 2 row entries; build sign-coloring graph *)
                    val adj = Array.array (mLin, [] : (int * bool) list)
                    fun buildGraph j =
                      if j >= n then true
                      else
                        case Array.sub (colRows, j) of
                          [] => buildGraph (j + 1)
                        | [_] => buildGraph (j + 1)
                        | [(i1, s1), (i2, s2)] =>
                            let
                              val sameSign = (s1 <> s2)
                            in
                              Array.update (adj, i1, (i2, sameSign) :: Array.sub (adj, i1));
                              Array.update (adj, i2, (i1, sameSign) :: Array.sub (adj, i2));
                              buildGraph (j + 1)
                            end
                        | _ => false
                  in
                    if not (buildGraph 0) then NONE
                    else
                      let
                        val sigmaArr = Array.array (mLin, 0)
                        val q = Array.array (mLin, 0)
                        fun bfsFrom start =
                          let
                            val () = Array.update (sigmaArr, start, 1)
                            val () = Array.update (q, 0, start)
                            val tail = ref 1
                            fun popLoop head =
                              if head >= !tail then true
                              else
                                let
                                  val u = Array.sub (q, head)
                                  val su = Array.sub (sigmaArr, u)
                                  fun walk [] = popLoop (head + 1)
                                    | walk ((w, same) :: rest) =
                                        let
                                          val want = if same then su else ~su
                                          val sw = Array.sub (sigmaArr, w)
                                        in
                                          if sw = 0 then
                                            (Array.update (sigmaArr, w, want);
                                             Array.update (q, !tail, w);
                                             tail := !tail + 1;
                                             walk rest)
                                          else if sw = want then walk rest
                                          else false
                                        end
                                in
                                  walk (Array.sub (adj, u))
                                end
                          in
                            popLoop 0
                          end

                        fun colorAll i =
                          if i >= mLin then true
                          else if not (Array.sub (activeArr, i)) orelse Array.sub (sigmaArr, i) <> 0 then
                            colorAll (i + 1)
                          else if bfsFrom i then colorAll (i + 1)
                          else false
                      in
                        if not (colorAll 0) then NONE
                        else
                          let
                            val ground = mLin
                            val srcArr = Array.array (n, ground)
                            val dstArr = Array.array (n, ground)
                            val isoArr = Array.array (n, false)
                            fun assignArcs j =
                              if j >= n then ()
                              else
                                (case Array.sub (colRows, j) of
                                   [] => Array.update (isoArr, j, true)
                                 | [(i1, s1)] =>
                                     let val eff = Array.sub (sigmaArr, i1) * s1
                                     in
                                       if eff > 0 then (Array.update (srcArr, j, i1); Array.update (dstArr, j, ground))
                                       else (Array.update (srcArr, j, ground); Array.update (dstArr, j, i1))
                                     end
                                 | [(i1, s1), (i2, s2)] =>
                                     let val eff1 = Array.sub (sigmaArr, i1) * s1
                                     in
                                       if eff1 > 0 then (Array.update (srcArr, j, i1); Array.update (dstArr, j, i2))
                                       else (Array.update (srcArr, j, i2); Array.update (dstArr, j, i1))
                                     end
                                 | _ => ();
                                 assignArcs (j + 1))
                            val () = assignArcs 0
                          in
                            SOME {
                              view = v,
                              n = n,
                              mLin = mLin,
                              activeRow = Array.vector activeArr,
                              sigma = Array.vector sigmaArr,
                              varLoInt = Array.vector loArr,
                              varCapInt = Array.vector capArr,
                              colOrigRows = Array.vector colRows,
                              arcSrc = Array.vector srcArr,
                              arcDst = Array.vector dstArr,
                              isIsolated = Array.vector isoArr,
                              rowLoInt = Array.vector rowLoArr,
                              rowHiInt = Array.vector rowHiArr,
                              directInfeas = !directInf
                            }
                          end
                      end
                  end
              end
          end
      end

  fun isNetworkFlowLp (m : M.t) : bool =
    isSome (analyzeNetworkFlow m)

  fun chooseScaleMultiplier (baseScale : int, vals : real list) : IntInf.int =
    let
      fun allNear (mult : IntInf.int) : bool =
        let val mR = intInfToReal mult
        in List.all (fn x => Real.isFinite (x * mR) andalso isNearInt (1.0e~7, x * mR)) vals end
      val cands = [1, 10, 100, 1000, baseScale, 10000, 100000, 1000000]
      fun tryList [] = ii (Int.max (baseScale, 1000000))
        | tryList (k :: ks) =
            if k <= 0 then tryList ks
            else if allNear (ii k) then ii k
            else tryList ks
    in
      tryList cands
    end

  fun solveMinCostFlow (opts : options, m : M.t) : M.solution =
    case analyzeNetworkFlow m of
      NONE =>
        E.fail (E.UnsupportedProblemClass,
          "BackendMinCostFlow requires a pure network-flow LP with finite integral capacities")
    | SOME rep =>
        let
          val v = #view rep
          val n = #n rep
          val mLin = #mLin rep
          val lim = #limits opts
        in
          if #directInfeas rep then
            emptySolution (OptLp.Infeasible, M.ClassLp, n, mLin, 0)
          else
            let
              val ground = mLin
              val isMax = (#sense v = OptLp.Maximize)
              val cMinVec =
                RealVector.tabulate (n, fn j =>
                  let val cj = RealVector.sub (#linObj v, j)
                  in if isMax then ~cj else cj end)
              val cVals = List.tabulate (n, fn j => RealVector.sub (cMinVec, j))
              val costScale = chooseScaleMultiplier (#scaleFactor opts, cVals)
              val costScaleR = intInfToReal costScale

              (* Compute lower-bound shift per active row *)
              val rowShift = Array.array (mLin, z0)
              val sumCap = ref z0
              val arcIdxOfVar = Array.array (n, ~1)
              val arcsDyn = DynArray.new (Int.max (8, n + mLin),
                {src = 0, dst = 0, capacity = z0, unitCost = z0})

              fun addVarArcs j =
                if j >= n then ()
                else
                  (if not (Vector.sub (#isIsolated rep, j)) then
                     let
                       val u = Vector.sub (#arcSrc rep, j)
                       val w = Vector.sub (#arcDst rep, j)
                       val lZ = Vector.sub (#varLoInt rep, j)
                       val capZ = Vector.sub (#varCapInt rep, j)
                       val ucZ = roundToIntInf (RealVector.sub (cMinVec, j) * costScaleR)
                     in
                       if u < mLin then Array.update (rowShift, u, IntInf.+ (Array.sub (rowShift, u), lZ)) else ();
                       if w < mLin then Array.update (rowShift, w, IntInf.- (Array.sub (rowShift, w), lZ)) else ();
                       sumCap := IntInf.+ (!sumCap, capZ);
                       Array.update (arcIdxOfVar, j, DynArray.length arcsDyn);
                       DynArray.push (arcsDyn, {src = u, dst = w, capacity = capZ, unitCost = ucZ})
                     end
                   else ();
                   addVarArcs (j + 1))
              val () = addVarArcs 0

              val supArr = Array.array (mLin + 1, z0)
              val totalRowSup = ref z0
              val rowInfeas = ref false
              val sCap = !sumCap

              fun buildRowSupplies i =
                if i >= mLin orelse !rowInfeas then ()
                else
                  (if Vector.sub (#activeRow rep, i) then
                     let
                       val sigI = Vector.sub (#sigma rep, i)
                       val sh = Array.sub (rowShift, i)
                       val origLo = Vector.sub (#rowLoInt rep, i)
                       val origHi = Vector.sub (#rowHiInt rep, i)
                       val (normLo, normHi) =
                         if sigI > 0 then (origLo, origHi)
                         else (Option.map IntInf.~ origHi, Option.map IntInf.~ origLo)
                       val rLo = Option.map (fn x => IntInf.- (x, sh)) normLo
                       val rHi = Option.map (fn x => IntInf.- (x, sh)) normHi
                     in
                       case (rLo, rHi) of
                         (SOME loZ, SOME hiZ) =>
                           if IntInf.> (loZ, hiZ) then rowInfeas := true
                           else if loZ = hiZ then
                             (Array.update (supArr, i, loZ);
                              totalRowSup := IntInf.+ (!totalRowSup, loZ))
                           else
                             let val slackCap = IntInf.- (hiZ, loZ)
                             in
                               Array.update (supArr, i, hiZ);
                               totalRowSup := IntInf.+ (!totalRowSup, hiZ);
                               DynArray.push (arcsDyn, {src = i, dst = ground, capacity = slackCap, unitCost = z0})
                             end
                       | (NONE, SOME hiZ) =>
                           let val slackCap = IntInf.+ (hiZ, sCap)
                           in
                             if IntInf.< (slackCap, z0) then rowInfeas := true
                             else
                               (Array.update (supArr, i, hiZ);
                                totalRowSup := IntInf.+ (!totalRowSup, hiZ);
                                DynArray.push (arcsDyn, {src = i, dst = ground, capacity = slackCap, unitCost = z0}))
                           end
                       | (SOME loZ, NONE) =>
                           let val slackCap = IntInf.- (sCap, loZ)
                           in
                             if IntInf.< (slackCap, z0) then rowInfeas := true
                             else
                               (Array.update (supArr, i, loZ);
                                totalRowSup := IntInf.+ (!totalRowSup, loZ);
                                DynArray.push (arcsDyn, {src = ground, dst = i, capacity = slackCap, unitCost = z0}))
                           end
                       | (NONE, NONE) => ()
                     end
                   else ();
                   buildRowSupplies (i + 1))
              val () = buildRowSupplies 0
            in
              if !rowInfeas then
                emptySolution (OptLp.Infeasible, M.ClassLp, n, mLin, 0)
              else
                let
                  val () = Array.update (supArr, ground, IntInf.~ (!totalRowSup))
                  val arcsVec = DynArray.toVector arcsDyn
                  val supVec = Array.vector supArr
                  val nNodes = mLin + 1
                  val nArcs = Vector.length arcsVec
                  val gLim : GraphLimits.limits = {
                    maxNodes = Int.max (nNodes + 4, #maxCons lim + 4),
                    maxEdges = Int.max (nArcs + 4, #maxVars lim + #maxCons lim + 4),
                    maxCrossings = #maxCrossings GraphLimits.default,
                    maxIsoStates = #maxIsoStates GraphLimits.default,
                    exactBudget = #exactBudget GraphLimits.default
                  }
                  val mcfRes =
                    GraphFlowInt.minCostFlow gLim {
                      nodeCount = nNodes,
                      arcs = arcsVec,
                      supply = supVec,
                      allowMaxFlow = false
                    }
                    handle e as GraphError.GraphError _ => mapGraphExn e
                in
                  case #status mcfRes of
                    GraphFlowInt.Optimal =>
                      let
                        val xVec = RealVector.tabulate (n, fn j =>
                          if Vector.sub (#isIsolated rep, j) then
                            let
                              val lZ = Vector.sub (#varLoInt rep, j)
                              val capZ = Vector.sub (#varCapInt rep, j)
                            in
                              if RealVector.sub (cMinVec, j) < 0.0 then intInfToReal (IntInf.+ (lZ, capZ))
                              else intInfToReal lZ
                            end
                          else
                            let
                              val aIdx = Array.sub (arcIdxOfVar, j)
                              val fZ = Vector.sub (#arcFlows mcfRes, aIdx)
                              val lZ = Vector.sub (#varLoInt rep, j)
                            in
                              intInfToReal (IntInf.+ (lZ, fZ))
                            end)
                        val piG = Vector.sub (#potentials mcfRes, ground)
                        val yMinVec = RealVector.tabulate (mLin, fn i =>
                          if not (Vector.sub (#activeRow rep, i)) then 0.0
                          else
                            let
                              val piI = Vector.sub (#potentials mcfRes, i)
                              val yPrime = intInfToReal (IntInf.- (piG, piI)) / costScaleR
                              val sigR = real (Vector.sub (#sigma rep, i))
                            in
                              sigR * yPrime
                            end)
                        val zMinVec = RealVector.tabulate (n, fn j =>
                          let
                            val aty = List.foldl (fn ((i, s), acc) =>
                              acc + real s * RealVector.sub (yMinVec, i))
                              0.0 (Vector.sub (#colOrigRows rep, j))
                          in
                            RealVector.sub (cMinVec, j) - aty
                          end)
                        val yOut = if isMax then RealVector.map (fn a => ~a) yMinVec else yMinVec
                        val zOut = if isMax then RealVector.map (fn a => ~a) zMinVec else zMinVec
                        val objVal = evalLinObj (v, xVec)
                        val pRes = evalLinPrimalRes (v, xVec)
                        (* Check dual feasibility violations on reduced costs and row duals *)
                        fun checkDualRes j mx =
                          if j >= n then mx
                          else
                            let
                              val xj = RealVector.sub (xVec, j)
                              val lo = RealVector.sub (#varLower v, j)
                              val hi = RealVector.sub (#varUpper v, j)
                              val zj = RealVector.sub (zMinVec, j)
                              val viol =
                                if xj > lo + 1.0e~7 andalso xj < hi - 1.0e~7 then Real.abs zj
                                else if xj <= lo + 1.0e~7 andalso hi > lo + 1.0e~7 then Real.max (0.0, ~zj)
                                else if xj >= hi - 1.0e~7 andalso hi > lo + 1.0e~7 then Real.max (0.0, zj)
                                else 0.0
                            in
                              checkDualRes (j + 1) (Real.max (mx, viol))
                            end
                        val dRes = checkDualRes 0 0.0
                      in
                        {status = OptLp.Optimal,
                         problemClass = M.ClassLp,
                         objVal = objVal,
                         x = xVec,
                         yLin = yOut,
                         zVars = zOut,
                         sdpPrimals = [],
                         sdpDuals = [],
                         primalRes = pRes,
                         dualRes = dRes,
                         dualityGap = 0.0,
                         iterations = 1}
                      end
                  | _ =>
                      emptySolution (OptLp.Infeasible, M.ClassLp, n, mLin, 1)
                end
            end
        end

  (* ================================================================
     2. Glop, PDLP, IPM, MILP & Conic/Nonlinear Backend Adapters
     ================================================================ *)

  fun attachHintToModel (x0Opt : RealVector.vector option,
                         basisOpt : OptLp.warm_basis option,
                         m : M.t) : M.t =
    let
      val existing = M.warmHint m
      val effPrimal =
        case x0Opt of
          SOME _ => x0Opt
        | NONE => (case existing of SOME {primal, ...} => primal | NONE => NONE)
      val effBasis =
        case basisOpt of
          SOME _ => basisOpt
        | NONE => (case existing of SOME {basis, ...} => basis | NONE => NONE)
    in
      case (effPrimal, effBasis) of
        (NONE, NONE) => m
      | _ => M.setWarmHint {primal = effPrimal, basis = effBasis} m
    end

  fun solveGlopWithBasis (opts : options,
                          x0Opt : RealVector.vector option,
                          basisOpt : OptLp.warm_basis option,
                          cbOpt : (M.callback_event -> M.callback_action) option,
                          m : M.t) : M.solution * OptLp.warm_basis option =
    let
      val cls = M.classify m
      val () =
        if cls <> M.ClassLp then
          E.fail (E.UnsupportedProblemClass,
            "BackendGlop requires an LP model, got " ^ M.classToString cls)
        else ()
      val lim = #limits opts
      val maxIt = Int.min (#maxTimeSteps opts, #maxIter lim)
    in
      if Vector.length (M.auxObjectives m) > 0 orelse isSome cbOpt then
        let
          val m1 = M.withLimits (lim, m)
          val m2 = M.setOption ("method", M.OptString "simplex") m1
          val m3 = M.setOption ("maxIter", M.OptInt maxIt) m2
          val m4 = attachHintToModel (x0Opt, basisOpt, m3)
          val sol =
            case cbOpt of
              SOME cb => M.solveWithCallback cb m4
            | NONE => M.solve m4
        in
          (sol, NONE)
        end
      else
        let
          val v = M.inspect m
          val n = RealVector.length (#varLower v)
          val mOrigLin = Vector.length (#linCons v)
          val (promotedLin, _) = splitPromotedIndicators (m, v)
          val nExtra = List.length promotedLin
          val effLin =
            if nExtra = 0 then #linCons v
            else Vector.concat [#linCons v, Vector.fromList promotedLin]
          val (aLin, rLo, rHi) = buildLinMatrix (n, effLin)
          val rawBasis =
            case basisOpt of
              SOME b => SOME b
            | NONE => (case M.warmHint m of SOME {basis, ...} => basis | NONE => NONE)
          val compatBasis =
            case rawBasis of
              NONE => NONE
            | SOME {colStatus, rowStatus} =>
                if Vector.length colStatus = n andalso Vector.length rowStatus = mOrigLin then
                  if nExtra = 0 then SOME {colStatus = colStatus, rowStatus = rowStatus}
                  else
                    SOME {
                      colStatus = colStatus,
                      rowStatus = Vector.tabulate (mOrigLin + nExtra, fn i =>
                        if i < mOrigLin then Vector.sub (rowStatus, i) else OptLp.Basic)
                    }
                else NONE
          val tolFeas = getRealOpt (m, "tolFeas", getRealOpt (m, "tol", 1.0e~8))
          val tolOpt = getRealOpt (m, "tolOpt", tolFeas)
          val tolGap = getRealOpt (m, "tolGap", tolFeas)
          val lpOpts : OptLp.options = {
            method = OptLp.DualSimplex,
            presolve = getBoolOpt (m, "presolve", true),
            scale = getBoolOpt (m, "scale", true),
            crossover = getBoolOpt (m, "crossover", true),
            tolFeas = tolFeas,
            tolOpt = tolOpt,
            tolGap = tolGap,
            maxIter = maxIt,
            refactorFreq = 40,
            limits = lim
          }
          val lpProb : OptLp.problem = {
            sense = #sense v,
            c = #linObj v,
            objOffset = #objOffset v,
            a = aLin,
            rowLower = rLo,
            rowUpper = rHi,
            colLower = #varLower v,
            colUpper = #varUpper v
          }
          val lpSol =
            case compatBasis of
              SOME _ => OptLp.solveWarmStart lpOpts compatBasis lpProb
            | NONE => OptLp.solve lpOpts lpProb
          val yOut =
            if nExtra = 0 then #y lpSol
            else RealVector.tabulate (mOrigLin, fn i => RealVector.sub (#y lpSol, i))
          val outBasis =
            if #status lpSol = OptLp.Optimal
               andalso Vector.length (#colStatus lpSol) = n
               andalso Vector.length (#rowStatus lpSol) >= mOrigLin then
              SOME {
                colStatus = #colStatus lpSol,
                rowStatus =
                  if Vector.length (#rowStatus lpSol) = mOrigLin then #rowStatus lpSol
                  else Vector.tabulate (mOrigLin, fn i => Vector.sub (#rowStatus lpSol, i))
              }
            else NONE
          val sol : M.solution = {
            status = #status lpSol,
            problemClass = M.ClassLp,
            objVal = #objVal lpSol,
            x = #x lpSol,
            yLin = yOut,
            zVars = #z lpSol,
            sdpPrimals = [],
            sdpDuals = [],
            primalRes = #primalRes lpSol,
            dualRes = #dualRes lpSol,
            dualityGap = #dualityGap lpSol,
            iterations = #iterations lpSol
          }
        in
          (sol, outBasis)
        end
    end

  fun extractDiagonalQuad (q : SparseMat.f64, n : int) : RealVector.vector option =
    let
      val csr = SparseMat.toCsr q
      val rp = SparseMat.rowPtr csr
      val ci = SparseMat.colIdx csr
      val vv = SparseMat.valuesReal csr
      val diag = RealArray.array (n, 0.0)
      fun scanRow r =
        if r >= n then SOME (RealArray.vector diag)
        else
          let
            val s = Vector.sub (rp, r)
            val e = Vector.sub (rp, r + 1)
            fun scanCols p =
              if p >= e then scanRow (r + 1)
              else
                let
                  val c = Vector.sub (ci, p)
                  val vl = RealVector.sub (vv, p)
                in
                  if c = r then
                    (RealArray.update (diag, r, RealArray.sub (diag, r) + vl);
                     scanCols (p + 1))
                  else if Real.abs vl <= 1.0e~12 then scanCols (p + 1)
                  else NONE
                end
          in
            scanCols s
          end
    in
      scanRow 0
    end

  fun solvePdlpSingle (opts : options,
                       x0Opt : RealVector.vector option,
                       y0Opt : RealVector.vector option,
                       m : M.t) : M.solution =
    let
      val cls = M.classify m
      val () =
        if cls <> M.ClassLp andalso cls <> M.ClassQp then
          E.fail (E.UnsupportedProblemClass,
            "BackendPdlp supports LP and diagonal convex QP only, got " ^ M.classToString cls)
        else ()
      val v = M.inspect m
      val n = RealVector.length (#varLower v)
      val mOrigLin = Vector.length (#linCons v)
      val qDiagOpt =
        case #quadObj v of
          NONE => NONE
        | SOME qMat =>
            (case extractDiagonalQuad (qMat, n) of
               SOME dv => SOME dv
             | NONE =>
                 E.fail (E.UnsupportedProblemClass,
                   "BackendPdlp requires a diagonal quadratic objective Hessian"))
      val (promotedLin, _) = splitPromotedIndicators (m, v)
      val nExtra = List.length promotedLin
      val effLin =
        if nExtra = 0 then #linCons v
        else Vector.concat [#linCons v, Vector.fromList promotedLin]
      val mEff = Vector.length effLin
      val (aLin, rLo, rHi) = buildLinMatrix (n, effLin)
      val lim = #limits opts
      val tol = getRealOpt (m, "tol", getRealOpt (m, "tolFeas", 1.0e~6))
      val maxIt = Int.min (#maxTimeSteps opts, #maxIter lim)
      val pdlpOpts : OptPdlp.options = {
        norm = OptPdlp.L2,
        epsPrimalAbs = tol,
        epsPrimalRel = tol,
        epsDualAbs = tol,
        epsDualRel = tol,
        epsGapAbs = tol,
        epsGapRel = tol,
        epsPrimalInfeas = #epsPrimalInfeas OptPdlp.defaultOptions,
        epsDualInfeas = #epsDualInfeas OptPdlp.defaultOptions,
        stepRule = OptPdlp.AdaptiveLinesearch,
        restartScheme = OptPdlp.AdaptiveRestart,
        ruizIters = 10,
        usePockChambolle = true,
        pockChambolleAlpha = 1.0,
        halpernWeight = 0.0,
        maxIter = maxIt,
        maxKktPasses = Int.max (maxIt * 3, #maxKktPasses OptPdlp.defaultOptions),
        checkInterval = 64,
        limits = lim
      }
      val prob : OptPdlp.problem = {
        sense = #sense v,
        q = qDiagOpt,
        c = #linObj v,
        objOffset = #objOffset v,
        a = aLin,
        rowLower = rLo,
        rowUpper = rHi,
        colLower = #varLower v,
        colUpper = #varUpper v
      }
      val effX0 =
        case x0Opt of
          SOME xv => if RealVector.length xv = n then SOME xv else NONE
        | NONE =>
            (case M.warmHint m of
               SOME {primal = SOME xv, ...} => if RealVector.length xv = n then SOME xv else NONE
             | _ => NONE)
      val effY0 =
        case y0Opt of
          SOME yv =>
            if RealVector.length yv = mEff then SOME yv
            else if RealVector.length yv = mOrigLin then
              SOME (RealVector.tabulate (mEff, fn i =>
                if i < mOrigLin then RealVector.sub (yv, i) else 0.0))
            else NONE
        | NONE => NONE
      val pSol =
        case (effX0, effY0) of
          (SOME xv, SOME yv) => OptPdlp.solveFromStart pdlpOpts {x0 = xv, y0 = yv} prob
        | (SOME xv, NONE) => OptPdlp.solveFromStart pdlpOpts {x0 = xv, y0 = zerosVec mEff} prob
        | (NONE, SOME yv) => OptPdlp.solveFromStart pdlpOpts {x0 = zerosVec n, y0 = yv} prob
        | (NONE, NONE) => OptPdlp.solve pdlpOpts prob
      val yOut =
        if nExtra = 0 then #y pSol
        else RealVector.tabulate (mOrigLin, fn i => RealVector.sub (#y pSol, i))
    in
      {status = #status pSol,
       problemClass = cls,
       objVal = #objVal pSol,
       x = #x pSol,
       yLin = yOut,
       zVars = #reducedCosts pSol,
       sdpPrimals = [],
       sdpDuals = [],
       primalRes = #primalRes pSol,
       dualRes = #dualRes pSol,
       dualityGap = #dualityGap pSol,
       iterations = #iterations pSol}
    end

  fun solveIpm (opts : options,
                cbOpt : (M.callback_event -> M.callback_action) option,
                m : M.t) : M.solution =
    let
      val cls = M.classify m
      val () =
        if cls <> M.ClassLp then
          E.fail (E.UnsupportedProblemClass,
            "BackendIpm requires an LP model, got " ^ M.classToString cls)
        else ()
      val lim = #limits opts
      val maxIt = Int.min (#maxTimeSteps opts, #maxIter lim)
      val m1 = M.withLimits (lim, m)
      val m2 = M.setOption ("method", M.OptString "ipm") m1
      val m3 = M.setOption ("maxIter", M.OptInt maxIt) m2
    in
      case cbOpt of
        SOME cb => M.solveWithCallback cb m3
      | NONE => M.solve m3
    end

  fun solveMilp (opts : options,
                 x0Opt : RealVector.vector option,
                 cbOpt : (M.callback_event -> M.callback_action) option,
                 m : M.t) : M.solution =
    let
      val cls = M.classify m
      val () =
        if cls <> M.ClassLp andalso cls <> M.ClassMilp then
          E.fail (E.UnsupportedProblemClass,
            "BackendMilp requires an LP or MILP model, got " ^ M.classToString cls)
        else ()
      val lim = #limits opts
      val m1 = M.withLimits (lim, m)
      val m2 = attachHintToModel (x0Opt, NONE, m1)
    in
      case cbOpt of
        SOME cb => M.solveWithCallback cb m2
      | NONE =>
          (case x0Opt of
             SOME x0 => M.solveWithStart x0 m2
           | NONE => M.solve m2)
    end

  (* ================================================================
     3. CP-SAT Backend Adapter (Indicators, SOS1/2, Multi-Objectives)
     ================================================================ *)

  fun mkCpSolverOpts (opts : options) : CS.options =
    let
      val cpLim = #cpLimits opts
      val effConflicts = Int.max (1, Int.min (#maxConflicts opts, #maxConflicts cpLim))
      val effBranches = Int.max (1, Int.min (Int.max (#maxTimeSteps opts * 10, effConflicts), #maxBranches cpLim))
      val effLim : CL.t = {
        maxVars = #maxVars cpLim,
        maxConstraints = #maxConstraints cpLim,
        maxBoolLiterals = #maxBoolLiterals cpLim,
        maxDomainIntervals = #maxDomainIntervals cpLim,
        maxConflicts = effConflicts,
        maxBranches = effBranches,
        maxLpSolves = #maxLpSolves cpLim,
        maxPresolvePasses = #maxPresolvePasses cpLim,
        maxBytes = #maxBytes cpLim
      }
    in
      {presolve = true,
       symmetry = true,
       probing = true,
       useLp = true,
       useCuts = true,
       maxCutRounds = 4,
       searchBranching = CS.AutomaticSearch,
       enumerateAllSolutions = false,
       maxSolutions = NONE,
       fillTightenedDomains = false,
       randomSeed = 0w1,
       limits = effLim}
    end

  (* Infer tighter finite variable bounds from linear constraints (2 passes). *)
  fun tightenVarBounds (v : M.model_view) : real array * real array =
    let
      val n = RealVector.length (#varLower v)
      val loArr = Array.tabulate (n, fn j => RealVector.sub (#varLower v, j))
      val hiArr = Array.tabulate (n, fn j => RealVector.sub (#varUpper v, j))

      fun pass () =
        Vector.app (fn con =>
          let
            val terms = dedupCoeffs (#coeffs con)
            val rLo = #lower con
            val rHi = #upper con

            fun minOthers (skipJ : int) : real option =
              let
                fun go ([], acc) = SOME acc
                  | go ((k, a) :: rest, acc) =
                      if k = skipJ then go (rest, acc)
                      else if a > 0.0 then
                        let val lk = Array.sub (loArr, k)
                        in if Real.isFinite lk then go (rest, acc + a * lk) else NONE end
                      else
                        let val hk = Array.sub (hiArr, k)
                        in if Real.isFinite hk then go (rest, acc + a * hk) else NONE end
              in go (terms, 0.0) end

            fun maxOthers (skipJ : int) : real option =
              let
                fun go ([], acc) = SOME acc
                  | go ((k, a) :: rest, acc) =
                      if k = skipJ then go (rest, acc)
                      else if a > 0.0 then
                        let val hk = Array.sub (hiArr, k)
                        in if Real.isFinite hk then go (rest, acc + a * hk) else NONE end
                      else
                        let val lk = Array.sub (loArr, k)
                        in if Real.isFinite lk then go (rest, acc + a * lk) else NONE end
              in go (terms, 0.0) end
          in
            List.app (fn (j, a) =>
              if Real.abs a > 1.0e~12 then
                let
                  val () =
                    if Real.isFinite rHi then
                      case minOthers j of
                        SOME mn =>
                          let val bnd = (rHi - mn) / a
                          in
                            if a > 0.0 then Array.update (hiArr, j, Real.min (Array.sub (hiArr, j), bnd))
                            else Array.update (loArr, j, Real.max (Array.sub (loArr, j), bnd))
                          end
                      | NONE => ()
                    else ()
                  val () =
                    if Real.isFinite rLo then
                      case maxOthers j of
                        SOME mx =>
                          let val bnd = (rLo - mx) / a
                          in
                            if a > 0.0 then Array.update (loArr, j, Real.max (Array.sub (loArr, j), bnd))
                            else Array.update (hiArr, j, Real.min (Array.sub (hiArr, j), bnd))
                          end
                      | NONE => ()
                    else ()
                in () end
              else ()) terms
          end) (#linCons v)
    in
      pass ();
      pass ();
      (loArr, hiArr)
    end

  fun scaleLinearTermsToCp (scaleFactor : int,
                            varScales : IntInf.int vector,
                            terms : (int * real) list,
                            lo : real,
                            hi : real)
      : {vars : int vector, coeffs : IntInf.int vector, dom : FdDomain.t} =
    let
      val clean = dedupCoeffs terms
      val sMax =
        List.foldl (fn ((j, _), acc) => IntInf.max (acc, Vector.sub (varScales, j))) z1 clean
      val sMaxR = intInfToReal sMax
      val adjTerms =
        List.map (fn (j, a) =>
          let val sj = Vector.sub (varScales, j)
          in (j, a * (sMaxR / intInfToReal sj)) end) clean
      val loAdj = if Real.isFinite lo then lo * sMaxR else lo
      val hiAdj = if Real.isFinite hi then hi * sMaxR else hi
      val probeVals =
        (List.map #2 adjTerms) @
        (if Real.isFinite loAdj then [loAdj] else []) @
        (if Real.isFinite hiAdj then [hiAdj] else [])
      val mult = chooseScaleMultiplier (scaleFactor, probeVals)
      val multR = intInfToReal mult
      val intTerms =
        List.mapPartial (fn (j, a) =>
          let val cZ = roundToIntInf (a * multR)
          in if cZ = z0 then NONE else SOME (j, cZ) end) adjTerms
      val loBnd =
        if Real.isFinite loAdj then FdDomain.Finite (ceilToIntInf (loAdj * multR - 1.0e~7))
        else FdDomain.NegInf
      val hiBnd =
        if Real.isFinite hiAdj then FdDomain.Finite (floorToIntInf (hiAdj * multR + 1.0e~7))
        else FdDomain.PosInf
      val dom = FdDomain.interval (loBnd, hiBnd)
    in
      {vars = Vector.fromList (List.map #1 intTerms),
       coeffs = Vector.fromList (List.map #2 intTerms),
       dom = dom}
    end

  fun addScaledLinearToCp (scaleFactor : int,
                           varScales : IntInf.int vector,
                           name : string,
                           enfLits : C.lit list,
                           terms : (int * real) list,
                           lo : real,
                           hi : real,
                           cpM : C.t,
                           infeasRef : bool ref) : C.t =
    let
      val {vars, coeffs, dom} = scaleLinearTermsToCp (scaleFactor, varScales, terms, lo, hi)
    in
      if FdDomain.isEmpty dom then
        (case enfLits of
           [] => (infeasRef := true; cpM)
         | _ =>
             let val (_, cpM') = C.addBoolOr (List.map C.notLit enfLits) cpM
             in cpM' end)
      else if Vector.length vars = 0 then
        if FdDomain.member (dom, z0) then cpM
        else
          (case enfLits of
             [] => (infeasRef := true; cpM)
           | _ =>
               let val (_, cpM') = C.addBoolOr (List.map C.notLit enfLits) cpM
               in cpM' end)
      else
        let
          val (_, cpM') = C.addConstraintWith {
            name = name,
            enforcementLiterals = enfLits,
            kind = C.Linear {vars = vars, coeffs = coeffs, domain = dom}
          } cpM
        in
          cpM'
        end
    end

  fun sortSosVars (con : M.sos_con) : int list =
    let
      val vs = #vars con
      val ws = #weights con
      val k = Vector.length vs
    in
      if Vector.length ws = k andalso k > 1 then
        let
          val pairs = List.tabulate (k, fn i => (Vector.sub (ws, i), Vector.sub (vs, i)))
          val sorted = ListSort.sort (fn ((w1, _), (w2, _)) => Real.compare (w1, w2)) pairs
        in
          List.map #2 sorted
        end
      else
        List.tabulate (k, fn i => Vector.sub (vs, i))
    end

  fun addSosToCp (isSos2 : bool, con : M.sos_con, cpM : C.t) : C.t =
    let
      val orderedVars = sortSosVars con
      val k = List.length orderedVars
    in
      if k <= 1 then cpM
      else
        let
          fun mkIndicators (_, [], bRev, accM) = (List.rev bRev, accM)
            | mkIndicators (r, vIdx :: rest, bRev, accM) =
                let
                  val (bVar, m1) = C.addBoolVar (#name con ^ "_b" ^ Int.toString r) accM
                  val (_, m2) = C.addConstraintWith {
                    name = #name con ^ "_link_" ^ Int.toString r,
                    enforcementLiterals = [C.notLit bVar],
                    kind = C.Linear {
                      vars = Vector.fromList [vIdx],
                      coeffs = Vector.fromList [z1],
                      domain = FdDomain.singleton z0
                    }
                  } m1
                in
                  mkIndicators (r + 1, rest, bVar :: bRev, m2)
                end
          val (bVars, m1) = mkIndicators (0, orderedVars, [], cpM)
        in
          if not isSos2 then
            let val (_, m2) = C.addAtMostOne bVars m1
            in m2 end
          else
            let
              val bVec = Vector.fromList bVars
              fun addPairs (r, s, accM) =
                if r >= k then accM
                else if s >= k then addPairs (r + 1, r + 3, accM)
                else
                  let
                    val br = Vector.sub (bVec, r)
                    val bs = Vector.sub (bVec, s)
                    val (_, mNext) = C.addBoolOr [C.notLit br, C.notLit bs] accM
                  in
                    addPairs (r, s + 1, mNext)
                  end
            in
              addPairs (0, 2, m1)
            end
        end
    end

  fun buildCpBaseModel (opts : options, m : M.t)
      : {cpModel : C.t,
         varScales : IntInf.int vector,
         varDoms : FdDomain.t vector,
         triviallyInfeasible : bool,
         view : M.model_view} =
    let
      val v = M.inspect m
      val () =
        if isSome (#quadObj v) orelse Vector.length (#quadCons v) > 0
           orelse Vector.length (#socCons v) > 0 orelse Vector.length (#sdpCons v) > 0
           orelse isSome (#nonlinObj v) orelse Vector.length (#nonlinCons v) > 0 then
          E.fail (E.UnsupportedProblemClass,
            "BackendCpSat supports linear, integer, binary, indicator, and SOS models only")
        else ()
      val n = RealVector.length (#varLower v)
      val sf = #scaleFactor opts
      val sfInf = ii sf
      val sfR = real sf
      val (tightLo, tightHi) = tightenVarBounds v
      val bigFallback = ii 1000000
      val infeas = ref false

      val scalesArr = Array.array (n, z1)
      val domsArr = Array.array (n, FdDomain.singleton z0)

      fun addAllVars (j, accM) =
        if j >= n then accM
        else
          let
            val vname = Vector.sub (#varNames v, j)
            val kind = Vector.sub (#varKinds v, j)
            val lo = Array.sub (tightLo, j)
            val hi = Array.sub (tightHi, j)
            val (sc, dLo, dHi) =
              case kind of
                M.Binary =>
                  let
                    val lZ = if Real.isFinite lo then IntInf.max (z0, ceilToIntInf (lo - 1.0e~7)) else z0
                    val hZ = if Real.isFinite hi then IntInf.min (z1, floorToIntInf (hi + 1.0e~7)) else z1
                  in (z1, lZ, hZ) end
              | M.Integer =>
                  let
                    val lZ = if Real.isFinite lo then ceilToIntInf (lo - 1.0e~7) else IntInf.~ bigFallback
                    val hZ = if Real.isFinite hi then floorToIntInf (hi + 1.0e~7) else bigFallback
                  in (z1, lZ, hZ) end
              | M.Continuous =>
                  if Real.isFinite lo andalso Real.isFinite hi
                     andalso Real.abs (hi - lo) <= 1.0e~12 andalso isNearInt (1.0e~9, lo) then
                    let val kZ = roundToIntInf lo
                    in (z1, kZ, kZ) end
                  else
                    let
                      val lZ = if Real.isFinite lo then ceilToIntInf (lo * sfR - 1.0e~7)
                               else IntInf.~ (IntInf.* (bigFallback, sfInf))
                      val hZ = if Real.isFinite hi then floorToIntInf (hi * sfR + 1.0e~7)
                               else IntInf.* (bigFallback, sfInf)
                    in (sfInf, lZ, hZ) end
          in
            Array.update (scalesArr, j, sc);
            if IntInf.> (dLo, dHi) then
              (infeas := true;
               Array.update (domsArr, j, FdDomain.singleton z0);
               let val (_, m1) = C.addIntVar {name = vname, min = z0, max = z0} accM
               in addAllVars (j + 1, m1) end)
            else
              let
                val dom = FdDomain.interval (FdDomain.Finite dLo, FdDomain.Finite dHi)
                val () = Array.update (domsArr, j, dom)
                val (_, m1) = C.addVar {name = vname, domain = dom} accM
              in
                addAllVars (j + 1, m1)
              end
          end

      val cp0 = C.withLimits (#cpLimits opts, C.withName (#name v, C.empty ()))
                handle e as CE.Error _ => mapCpSatExn e
      val cp1 = addAllVars (0, cp0) handle e as CE.Error _ => mapCpSatExn e
      val varScales = Array.vector scalesArr
      val varDoms = Array.vector domsArr
      val boolDom = FdDomain.interval (FdDomain.Finite z0, FdDomain.Finite z1)

      (* Add linear constraints *)
      val cp2 = Vector.foldl (fn (con, accM) =>
        addScaledLinearToCp (sf, varScales, #name con, [], #coeffs con, #lower con, #upper con, accM, infeas))
        cp1 (#linCons v)
        handle e as CE.Error _ => mapCpSatExn e

      (* Add native half-reified indicator constraints (zero big-M!) *)
      val cp3 = Vector.foldl (fn (ic, accM) =>
        let
          val z = #indicatorVar ic
          val zDom = Vector.sub (varDoms, z)
          val () =
            if not (FdDomain.subset (zDom, boolDom)) then
              E.fail (E.InvalidModel, "BackendCpSat indicator variable must have [0, 1] domain")
            else ()
        in
          case FdDomain.isSingleton zDom of
            SOME k =>
              if (k = z0 andalso #activateOnZero ic) orelse (k = z1 andalso not (#activateOnZero ic)) then
                addScaledLinearToCp (sf, varScales, #name ic, [], #coeffs ic, #lower ic, #upper ic, accM, infeas)
              else accM
          | NONE =>
              let val enfLit = if #activateOnZero ic then C.notLit z else z
              in
                addScaledLinearToCp (sf, varScales, #name ic, [enfLit], #coeffs ic, #lower ic, #upper ic, accM, infeas)
              end
        end) cp2 (M.indicatorCons m)
        handle e as CE.Error _ => mapCpSatExn e

      (* Add SOS1 and SOS2 binary encodings *)
      val cp4 = Vector.foldl (fn (sc, accM) => addSosToCp (false, sc, accM)) cp3 (M.sos1Cons m)
                handle e as CE.Error _ => mapCpSatExn e
      val cp5 = Vector.foldl (fn (sc, accM) => addSosToCp (true, sc, accM)) cp4 (M.sos2Cons m)
                handle e as CE.Error _ => mapCpSatExn e
    in
      {cpModel = cp5,
       varScales = varScales,
       varDoms = varDoms,
       triviallyInfeasible = !infeas,
       view = v}
    end

  fun attachScaledObjectiveToCp (scaleFactor : int,
                                 varScales : IntInf.int vector,
                                 sense : OptLp.sense,
                                 terms : (int * real) list,
                                 offset : real,
                                 cpM : C.t)
      : {model : C.t,
         vars : int vector,
         coeffs : IntInf.int vector,
         denomReal : real,
         isZero : bool} =
    let
      val clean = dedupCoeffs terms
      val sMax =
        List.foldl (fn ((j, _), acc) => IntInf.max (acc, Vector.sub (varScales, j))) z1 clean
      val sMaxR = intInfToReal sMax
      val adjTerms =
        List.map (fn (j, a) =>
          let val sj = Vector.sub (varScales, j)
          in (j, a * (sMaxR / intInfToReal sj)) end) clean
      val mult = chooseScaleMultiplier (scaleFactor, List.map #2 adjTerms)
      val multR = intInfToReal mult
      val denomReal = sMaxR * multR
      val isMax = (sense = OptLp.Maximize)
      val intTerms =
        List.mapPartial (fn (j, a) =>
          let
            val w = roundToIntInf (a * multR)
            val cw = if isMax then IntInf.~ w else w
          in
            if cw = z0 then NONE else SOME (j, cw)
          end) adjTerms
    in
      case intTerms of
        [] =>
          {model = C.clearObjective cpM,
           vars = Vector.fromList [],
           coeffs = Vector.fromList [],
           denomReal = 1.0,
           isZero = true}
      | _ =>
          let
            val vs = Vector.fromList (List.map #1 intTerms)
            val cs = Vector.fromList (List.map #2 intTerms)
            val sfDisplay = if isMax then ~(1.0 / denomReal) else (1.0 / denomReal)
            val cpOff = if isMax then ~(offset * denomReal) else (offset * denomReal)
            val cpObj : C.cp_objective = {
              vars = vs,
              coeffs = cs,
              offset = cpOff,
              scalingFactor = sfDisplay,
              domain = NONE,
              integerBeforeOffset = z0,
              integerAfterOffset = z0,
              integerScalingFactor = z1
            }
          in
            {model = C.setIntObjective cpObj cpM,
             vars = vs,
             coeffs = cs,
             denomReal = denomReal,
             isZero = false}
          end
    end

  fun mapCpStatus (st : CS.status) (info : string) : OptLp.status =
    case st of
      CS.Optimal => OptLp.Optimal
    | CS.Feasible => OptLp.Suboptimal
    | CS.Infeasible => OptLp.Infeasible
    | CS.Unknown => OptLp.MaxNodes
    | CS.ModelInvalid => E.fail (E.InvalidModel, "CpSat: " ^ info)

  fun extractCpPrimal (n : int, varScales : IntInf.int vector, sol : IntInf.int vector) : RealVector.vector =
    if Vector.length sol < n then zerosVec n
    else
      RealVector.tabulate (n, fn j =>
        intInfToReal (Vector.sub (sol, j)) / intInfToReal (Vector.sub (varScales, j)))

  fun attachCpHint (n : int,
                    varScales : IntInf.int vector,
                    varDoms : FdDomain.t vector,
                    x0Opt : RealVector.vector option,
                    cpM : C.t) : C.t =
    case x0Opt of
      NONE => cpM
    | SOME x0 =>
        if RealVector.length x0 <> n then cpM
        else
          let
            fun mk (j, acc) =
              if j >= n then List.rev acc
              else
                let
                  val xj = RealVector.sub (x0, j)
                  val sj = intInfToReal (Vector.sub (varScales, j))
                  val dom = Vector.sub (varDoms, j)
                in
                  if Real.isFinite xj then
                    let
                      val vZ = roundToIntInf (xj * sj)
                      val vClamped =
                        case (FdDomain.min dom, FdDomain.max dom) of
                          (FdDomain.Finite lo, FdDomain.Finite hi) => IntInf.min (hi, IntInf.max (lo, vZ))
                        | _ => vZ
                    in
                      mk (j + 1, (j, vClamped) :: acc)
                    end
                  else mk (j + 1, acc)
                end
          in
            C.setSolutionHint (mk (0, [])) cpM
          end

  fun solveCpSingleWithCb (opts : options,
                           cpOpts : CS.options,
                           v : M.model_view,
                           varScales : IntInf.int vector,
                           cbOpt : (M.callback_event -> M.callback_action) option,
                           cpM0 : C.t) : CS.response * int =
    let
      val n = RealVector.length (#varLower v)
      val sf = #scaleFactor opts
      fun runOne (curM : C.t) : CS.response =
        (case cbOpt of
           NONE => CS.solve cpOpts curM
         | SOME cb =>
             CS.solveWithCallback cpOpts (fn (solV, objV) =>
               let val xV = extractCpPrimal (n, varScales, solV)
               in
                 case cb (OptMilp.MipSolution {x = xV, objVal = objV}) of
                   OptMilp.Terminate => CS.Stop
                 | _ => CS.Continue
               end) curM)
        handle e as CE.Error _ => mapCpSatExn e

      fun linViol (con : M.lin_con, x : RealVector.vector) : bool =
        let
          val lhs = List.foldl (fn ((j, cv), a) => a + cv * RealVector.sub (x, j)) 0.0 (#coeffs con)
          val d1 = if Real.isFinite (#lower con) then Real.max (0.0, #lower con - lhs) else 0.0
          val d2 = if Real.isFinite (#upper con) then Real.max (0.0, lhs - #upper con) else 0.0
        in
          Real.max (d1, d2) > 1.0e~6
        end

      fun lazyLoop (curM : C.t, round : int, accIters : int) : CS.response * int =
        let
          val resp = runOne curM
          val st = #stats resp
          val stepIters = intInfToClampedInt (IntInf.+ (#numBranches st, #numConflicts st))
          val totIters = accIters + Int.max (1, stepIters)
        in
          case (cbOpt, #status resp) of
            (SOME cb, CS.Optimal) =>
              if round >= 64 then (resp, totIters)
              else
                let
                  val xV = extractCpPrimal (n, varScales, #solution resp)
                  val objV = evalLinObj (v, xV)
                in
                  case cb (OptMilp.MipSolution {x = xV, objVal = objV}) of
                    OptMilp.AddLazyConstraints cons =>
                      if List.exists (fn c => linViol (c, xV)) cons then
                        let
                          val infRef = ref false
                          val nextM = List.foldl (fn (c, accM) =>
                            addScaledLinearToCp (sf, varScales, #name c, [], #coeffs c, #lower c, #upper c, accM, infRef))
                            curM cons
                            handle e as CE.Error _ => mapCpSatExn e
                        in
                          if !infRef then
                            ({status = CS.Infeasible, solution = Vector.fromList [],
                              objectiveValue = 0.0, bestObjectiveBound = 0.0,
                              innerObjectiveValue = NONE, innerObjectiveLowerBound = NONE,
                              additionalSolutions = Vector.fromList [],
                              tightenedVariables = Vector.fromList [],
                              sufficientAssumptions = Vector.fromList [],
                              solutionInfo = "lazy constraint infeasible",
                              stats = #stats resp},
                             totIters)
                          else lazyLoop (nextM, round + 1, totIters)
                        end
                      else (resp, totIters)
                  | OptMilp.AddUserCuts cons =>
                      if List.exists (fn c => linViol (c, xV)) cons then
                        let
                          val infRef = ref false
                          val nextM = List.foldl (fn (c, accM) =>
                            addScaledLinearToCp (sf, varScales, #name c, [], #coeffs c, #lower c, #upper c, accM, infRef))
                            curM cons
                            handle e as CE.Error _ => mapCpSatExn e
                        in
                          if !infRef then (resp, totIters)
                          else lazyLoop (nextM, round + 1, totIters)
                        end
                      else (resp, totIters)
                  | _ => (resp, totIters)
                end
          | _ => (resp, totIters)
        end
    in
      lazyLoop (cpM0, 0, 0)
    end

  fun solveCpSat (opts : options,
                  x0Opt : RealVector.vector option,
                  cbOpt : (M.callback_event -> M.callback_action) option,
                  m : M.t) : M.solution =
    let
      val cls = M.classify m
      val base = buildCpBaseModel (opts, m)
      val v = #view base
      val n = RealVector.length (#varLower v)
      val mLin = Vector.length (#linCons v)
    in
      if #triviallyInfeasible base then
        emptySolution (OptLp.Infeasible, cls, n, mLin, 0)
      else if n = 0 then
        {status = OptLp.Optimal, problemClass = cls, objVal = #objOffset v,
         x = zerosVec 0, yLin = zerosVec mLin, zVars = zerosVec 0,
         sdpPrimals = [], sdpDuals = [], primalRes = 0.0, dualRes = 0.0,
         dualityGap = 0.0, iterations = 0}
      else
        let
          val varScales = #varScales base
          val varDoms = #varDoms base
          val cpOpts = mkCpSolverOpts opts
          val effX0 =
            case x0Opt of
              SOME _ => x0Opt
            | NONE => (case M.warmHint m of SOME {primal, ...} => primal | NONE => NONE)
          val cpWithHint = attachCpHint (n, varScales, varDoms, effX0, #cpModel base)

          val primTerms =
            let
              fun go (j, acc) =
                if j >= n then List.rev acc
                else
                  let val cv = RealVector.sub (#linObj v, j)
                  in if Real.abs cv > 0.0 then go (j + 1, (j, cv) :: acc) else go (j + 1, acc) end
            in go (0, []) end

          val auxVec = M.auxObjectives m
        in
          if Vector.length auxVec = 0 then
            let
              val objRes = attachScaledObjectiveToCp (#scaleFactor opts, varScales, #sense v, primTerms, #objOffset v, cpWithHint)
              val (resp, iters) = solveCpSingleWithCb (opts, cpOpts, v, varScales, cbOpt, #model objRes)
              val st = mapCpStatus (#status resp) (#solutionInfo resp)
            in
              case st of
                OptLp.Optimal =>
                  let
                    val xV = extractCpPrimal (n, varScales, #solution resp)
                    val objV = evalLinObj (v, xV)
                  in
                    {status = OptLp.Optimal, problemClass = cls, objVal = objV,
                     x = xV, yLin = zerosVec mLin, zVars = zerosVec n,
                     sdpPrimals = [], sdpDuals = [],
                     primalRes = evalLinPrimalRes (v, xV), dualRes = 0.0,
                     dualityGap = 0.0, iterations = iters}
                  end
              | OptLp.Suboptimal =>
                  let
                    val xV = extractCpPrimal (n, varScales, #solution resp)
                    val objV = evalLinObj (v, xV)
                    val bnd = #bestObjectiveBound resp
                    val gap =
                      if Real.isFinite objV andalso Real.isFinite bnd then
                        Real.abs (objV - bnd) / Real.max (1.0, Real.abs objV)
                      else Real.posInf
                  in
                    {status = OptLp.Suboptimal, problemClass = cls, objVal = objV,
                     x = xV, yLin = zerosVec mLin, zVars = zerosVec n,
                     sdpPrimals = [], sdpDuals = [],
                     primalRes = evalLinPrimalRes (v, xV), dualRes = 0.0,
                     dualityGap = gap, iterations = iters}
                  end
              | other => emptySolution (other, cls, n, mLin, iters)
            end
          else
            (* Lexicographic multi-objective solve natively over CpModel.t *)
            let
              type stage = {
                priority : int,
                ordIdx : int,
                sense : OptLp.sense,
                terms : (int * real) list,
                offset : real,
                absTol : real,
                relTol : real
              }
              val primStage : stage = {
                priority = getIntOpt (m, "primaryPriority", 0),
                ordIdx = 0,
                sense = #sense v,
                terms = primTerms,
                offset = #objOffset v,
                absTol = Real.max (0.0, getRealOpt (m, "primaryAbsTol", 0.0)),
                relTol = Real.max (0.0, getRealOpt (m, "primaryRelTol", 0.0))
              }
              val auxStages =
                List.tabulate (Vector.length auxVec, fn i =>
                  let val a = Vector.sub (auxVec, i)
                  in
                    {priority = #priority a,
                     ordIdx = i + 1,
                     sense = #sense a,
                     terms = #coeffs a,
                     offset = #offset a,
                     absTol = #absTol a,
                     relTol = #relTol a}
                  end)
              val stages = ListSort.sort (fn (s1, s2) =>
                case Int.compare (#priority s1, #priority s2) of
                  EQUAL => Int.compare (#ordIdx s1, #ordIdx s2)
                | ord => ord) (primStage :: auxStages)

              fun runStages (rem : stage list, curM : C.t, stageIdx : int, accIters : int) : M.solution =
                case rem of
                  [] => emptySolution (OptLp.Optimal, cls, n, mLin, accIters)
                | st :: rest =>
                    let
                      val objInfo = attachScaledObjectiveToCp (
                        #scaleFactor opts, varScales, #sense st, #terms st, #offset st, curM)
                      val (resp, iters) = solveCpSingleWithCb (opts, cpOpts, v, varScales, cbOpt, #model objInfo)
                      val totIters = accIters + iters
                      val mappedSt = mapCpStatus (#status resp) (#solutionInfo resp)
                    in
                      if mappedSt <> OptLp.Optimal then
                        if mappedSt = OptLp.Suboptimal then
                          let
                            val xV = extractCpPrimal (n, varScales, #solution resp)
                          in
                            {status = OptLp.Suboptimal, problemClass = cls,
                             objVal = evalLinObj (v, xV), x = xV,
                             yLin = zerosVec mLin, zVars = zerosVec n,
                             sdpPrimals = [], sdpDuals = [],
                             primalRes = evalLinPrimalRes (v, xV), dualRes = 0.0,
                             dualityGap = Real.posInf, iterations = totIters}
                          end
                        else emptySolution (mappedSt, cls, n, mLin, totIters)
                      else if List.null rest then
                        let
                          val xV = extractCpPrimal (n, varScales, #solution resp)
                        in
                          {status = OptLp.Optimal, problemClass = cls,
                           objVal = evalLinObj (v, xV), x = xV,
                           yLin = zerosVec mLin, zVars = zerosVec n,
                           sdpPrimals = [], sdpDuals = [],
                           primalRes = evalLinPrimalRes (v, xV), dualRes = 0.0,
                           dualityGap = 0.0, iterations = totIters}
                        end
                      else
                        let
                          val solInt = #solution resp
                          val nextHintM =
                            C.setSolutionHint (List.tabulate (n, fn j => (j, Vector.sub (solInt, j)))) curM
                          val nextM =
                            if #isZero objInfo then nextHintM
                            else
                              let
                                val innerStar =
                                  case #innerObjectiveValue resp of
                                    SOME iv => iv
                                  | NONE =>
                                      let
                                        val vs = #vars objInfo
                                        val cs = #coeffs objInfo
                                        val k = Vector.length vs
                                        fun sumE (i, acc) =
                                          if i >= k then acc
                                          else sumE (i + 1, IntInf.+ (acc, IntInf.* (Vector.sub (cs, i),
                                            Vector.sub (solInt, Vector.sub (vs, i)))))
                                      in sumE (0, z0) end
                                val stageVal = #objectiveValue resp
                                val deg = Real.max (#absTol st, #relTol st * Real.abs stageVal)
                                val degInt = floorToIntInf (deg * #denomReal objInfo + 1.0e~7)
                                val hiLim = IntInf.+ (innerStar, IntInf.max (z0, degInt))
                                val (_, mBound) = C.addConstraintWith {
                                  name = "_mo_cp_stage_" ^ Int.toString stageIdx,
                                  enforcementLiterals = [],
                                  kind = C.Linear {
                                    vars = #vars objInfo,
                                    coeffs = #coeffs objInfo,
                                    domain = FdDomain.interval (FdDomain.NegInf, FdDomain.Finite hiLim)
                                  }
                                } nextHintM
                              in
                                mBound
                              end
                        in
                          runStages (rest, nextM, stageIdx + 1, totIters)
                        end
                    end
            in
              runStages (stages, cpWithHint, 0, 0)
            end
        end
    end

  (* ================================================================
     4. BOP Pure 0-1 Integer Portfolio Backend Adapter
     ================================================================ *)

  fun isPureBinaryModel (m : M.t) : bool =
    let
      val cls = M.classify m
    in
      if cls <> M.ClassLp andalso cls <> M.ClassMilp then false
      else if Vector.length (M.indicatorCons m) > 0
              orelse Vector.length (M.sos1Cons m) > 0
              orelse Vector.length (M.sos2Cons m) > 0 then false
      else
        let
          val v = M.inspect m
          val n = RealVector.length (#varLower v)
          fun okVar j =
            if j >= n then true
            else
              let
                val k = Vector.sub (#varKinds v, j)
                val lo = RealVector.sub (#varLower v, j)
                val hi = RealVector.sub (#varUpper v, j)
              in
                case k of
                  M.Binary => okVar (j + 1)
                | M.Integer =>
                    if Real.isFinite lo andalso Real.isFinite hi
                       andalso lo >= ~1.0e~9 andalso hi <= 1.0 + 1.0e~9 then
                      okVar (j + 1)
                    else false
                | M.Continuous =>
                    if Real.isFinite lo andalso Real.isFinite hi
                       andalso Real.abs (hi - lo) <= 1.0e~12
                       andalso (Real.abs lo <= 1.0e~12 orelse Real.abs (lo - 1.0) <= 1.0e~12) then
                      okVar (j + 1)
                    else false
              end
        in
          n > 0 andalso okVar 0
        end
    end

  fun solveBopSingle (opts : options,
                      x0Opt : RealVector.vector option,
                      m : M.t) : M.solution =
    let
      val cls = M.classify m
      val () =
        if not (isPureBinaryModel m) then
          E.fail (E.UnsupportedProblemClass,
            "BackendBop requires a pure 0-1 linear binary model")
        else ()
      val v = M.inspect m
      val n = RealVector.length (#varLower v)
      val mLin = Vector.length (#linCons v)
      val sf = #scaleFactor opts
      val directInf = ref false
      val consRev = ref ([] : Bop.constraint list)

      (* Enforce tightened variable bounds [0,0] or [1,1] or detect empty 0-1 domain *)
      fun checkBinBounds j =
        if j >= n then ()
        else
          let
            val lo = RealVector.sub (#varLower v, j)
            val hi = RealVector.sub (#varUpper v, j)
            val lZ = if Real.isFinite lo then IntInf.max (z0, ceilToIntInf (lo - 1.0e~7)) else z0
            val hZ = if Real.isFinite hi then IntInf.min (z1, floorToIntInf (hi + 1.0e~7)) else z1
          in
            if IntInf.> (lZ, hZ) then directInf := true
            else if lZ = z1 then
              consRev := {
                name = "_fix1_" ^ Int.toString j,
                literals = Vector.fromList [Bop.posLit j],
                coefficients = Vector.fromList [z1],
                lowerBound = SOME z1,
                upperBound = NONE
              } :: !consRev
            else if hZ = z0 then
              consRev := {
                name = "_fix0_" ^ Int.toString j,
                literals = Vector.fromList [Bop.posLit j],
                coefficients = Vector.fromList [z1],
                lowerBound = NONE,
                upperBound = SOME z0
              } :: !consRev
            else ();
            checkBinBounds (j + 1)
          end
      val () = checkBinBounds 0

      val () = Vector.app (fn con =>
        let
          val clean = dedupCoeffs (#coeffs con)
          val lo = #lower con
          val hi = #upper con
          val probeVals =
            (List.map #2 clean) @
            (if Real.isFinite lo then [lo] else []) @
            (if Real.isFinite hi then [hi] else [])
          val mult = chooseScaleMultiplier (sf, probeVals)
          val multR = intInfToReal mult
          val intTerms =
            List.mapPartial (fn (j, a) =>
              let val w = roundToIntInf (a * multR)
              in if w = z0 then NONE else SOME (j, w) end) clean
          val loOpt = if Real.isFinite lo then SOME (ceilToIntInf (lo * multR - 1.0e~7)) else NONE
          val hiOpt = if Real.isFinite hi then SOME (floorToIntInf (hi * multR + 1.0e~7)) else NONE
          val emptyRange =
            case (loOpt, hiOpt) of
              (SOME lZ, SOME hZ) => IntInf.> (lZ, hZ)
            | _ => false
        in
          if emptyRange then directInf := true
          else if List.null intTerms then
            let
              val badLo = case loOpt of SOME lZ => IntInf.> (lZ, z0) | NONE => false
              val badHi = case hiOpt of SOME hZ => IntInf.< (hZ, z0) | NONE => false
            in
              if badLo orelse badHi then directInf := true else ()
            end
          else
            consRev := {
              name = #name con,
              literals = Vector.fromList (List.map (fn (j, _) => Bop.posLit j) intTerms),
              coefficients = Vector.fromList (List.map #2 intTerms),
              lowerBound = loOpt,
              upperBound = hiOpt
            } :: !consRev
        end) (#linCons v)
    in
      if !directInf then
        emptySolution (OptLp.Infeasible, cls, n, mLin, 0)
      else
        let
          val isMax = (#sense v = OptLp.Maximize)
          val objPairs =
            let
              fun go (j, acc) =
                if j >= n then List.rev acc
                else
                  let val cv = RealVector.sub (#linObj v, j)
                  in if Real.abs cv > 0.0 then go (j + 1, (j, cv) :: acc) else go (j + 1, acc) end
            in go (0, []) end
          val objMult = chooseScaleMultiplier (sf, List.map #2 objPairs)
          val objMultR = intInfToReal objMult
          val objTerms =
            List.mapPartial (fn (j, a) =>
              let
                val w = roundToIntInf (a * objMultR)
                val cw = if isMax then IntInf.~ w else w
              in if cw = z0 then NONE else SOME (j, cw) end) objPairs
          val objOpt : Bop.objective option =
            case objTerms of
              [] => NONE
            | _ =>
                SOME {
                  literals = Vector.fromList (List.map (fn (j, _) => Bop.posLit j) objTerms),
                  coefficients = Vector.fromList (List.map #2 objTerms),
                  offset = if isMax then ~(#objOffset v * objMultR) else (#objOffset v * objMultR),
                  scalingFactor = if isMax then ~(1.0 / objMultR) else (1.0 / objMultR)
                }
          val effX0 =
            case x0Opt of
              SOME _ => x0Opt
            | NONE => (case M.warmHint m of SOME {primal, ...} => primal | NONE => NONE)
          val assignHint =
            case effX0 of
              SOME x0 =>
                if RealVector.length x0 = n then
                  SOME (Vector.tabulate (n, fn j =>
                    if RealVector.sub (x0, j) >= 0.5 then Bop.posLit j else Bop.negLit j))
                else NONE
            | NONE => NONE
          val prob : Bop.problem = {
            name = #name v,
            numVars = n,
            varNames = #varNames v,
            constraints = List.rev (!consRev),
            objective = objOpt,
            assignment = assignHint,
            originalNumVars = SOME n
          }
          val cpLim = #cpLimits opts
          val bopOpts : Bop.options = {
            maxConflicts = Int.max (1, Int.min (#maxConflicts opts, #maxConflicts cpLim)),
            maxIterations = Int.max (1, Int.min (#maxTimeSteps opts, 2000)),
            useSat = true,
            useLp = true,
            useLocalSearch = true,
            useLns = true,
            useComplete = true,
            randomSeed = 0w1,
            limits = cpLim
          }
          val sol = Bop.solve bopOpts prob
                    handle e as CE.Error _ => mapCpSatExn e
          val iters = #conflicts (#stats sol) + #lsSteps (#stats sol) + #lpSolves (#stats sol)
        in
          case #status sol of
            Bop.Optimal =>
              let
                val xV = RealVector.tabulate (n, fn j =>
                  if Vector.sub (#assignment sol, j) then 1.0 else 0.0)
              in
                {status = OptLp.Optimal, problemClass = cls,
                 objVal = evalLinObj (v, xV), x = xV,
                 yLin = zerosVec mLin, zVars = zerosVec n,
                 sdpPrimals = [], sdpDuals = [],
                 primalRes = evalLinPrimalRes (v, xV), dualRes = 0.0,
                 dualityGap = 0.0, iterations = iters}
              end
          | Bop.Feasible =>
              let
                val xV = RealVector.tabulate (n, fn j =>
                  if Vector.sub (#assignment sol, j) then 1.0 else 0.0)
                val objV = evalLinObj (v, xV)
                val bnd = #bestBound sol
                val gap =
                  if Real.isFinite objV andalso Real.isFinite bnd then
                    Real.abs (objV - bnd) / Real.max (1.0, Real.abs objV)
                  else Real.posInf
              in
                {status = OptLp.Suboptimal, problemClass = cls,
                 objVal = objV, x = xV,
                 yLin = zerosVec mLin, zVars = zerosVec n,
                 sdpPrimals = [], sdpDuals = [],
                 primalRes = evalLinPrimalRes (v, xV), dualRes = 0.0,
                 dualityGap = gap, iterations = iters}
              end
          | Bop.Infeasible => emptySolution (OptLp.Infeasible, cls, n, mLin, iters)
          | Bop.Unknown => emptySolution (OptLp.MaxNodes, cls, n, mLin, iters)
          | Bop.InvalidProblem => E.fail (E.InvalidModel, "Bop: " ^ #info sol)
        end
    end

  (* ================================================================
     5. Conic / Nonlinear Dispatch & Automatic Backend Selection
     ================================================================ *)

  fun solveConicOrNlp (target : backend,
                       opts : options,
                       x0Opt : RealVector.vector option,
                       m : M.t) : M.solution =
    let
      val cls = M.classify m
      val ok =
        case (target, cls) of
          (BackendQp, M.ClassQp) => true
        | (BackendQp, M.ClassLp) => true
        | (BackendSocp, M.ClassSocp) => true
        | (BackendSocp, M.ClassQcqp) => true
        | (BackendSdp, M.ClassSdp) => true
        | (BackendSdp, M.ClassBmiSdp) => true
        | (BackendNlp, M.ClassNlp) => true
        | (BackendNlp, M.ClassQcqp) => true
        | (BackendNlp, M.ClassQp) => true
        | (BackendNlp, M.ClassLp) => true
        | (BackendMinlp, M.ClassMinlp) => true
        | (BackendMinlp, M.ClassMiqp) => true
        | (BackendMinlp, M.ClassMilp) => true
        | _ => false
      val () =
        if not ok then
          E.fail (E.UnsupportedProblemClass,
            "backend " ^ backendName target ^ " does not support problem class " ^ M.classToString cls)
        else ()
      val lim = #limits opts
      val m1 = M.withLimits (lim, m)
      val m2 = M.setOption ("maxIter", M.OptInt (Int.min (#maxTimeSteps opts, #maxIter lim))) m1
    in
      case x0Opt of
        SOME x0 => M.solveWithStart x0 m2
      | NONE => M.solve m2
    end

  fun isPureDiscreteModel (m : M.t) : bool =
    let
      val v = M.inspect m
      val n = RealVector.length (#varLower v)
      fun ok j =
        if j >= n then true
        else
          case Vector.sub (#varKinds v, j) of
            M.Binary => ok (j + 1)
          | M.Integer => ok (j + 1)
          | M.Continuous =>
              let
                val lo = RealVector.sub (#varLower v, j)
                val hi = RealVector.sub (#varUpper v, j)
              in
                if Real.isFinite lo andalso Real.isFinite hi
                   andalso Real.abs (hi - lo) <= 1.0e~12
                   andalso isNearInt (1.0e~9, lo) then ok (j + 1)
                else false
              end
    in
      n > 0 andalso ok 0
    end

  fun isHugeSparseLp (v : M.model_view) : bool =
    let
      val n = RealVector.length (#varLower v)
      val mLin = Vector.length (#linCons v)
    in
      if n < 5000 andalso mLin < 5000 then false
      else
        let
          val nnz = Vector.foldl (fn (con, acc) => acc + List.length (#coeffs con)) 0 (#linCons v)
          val total = Real.fromInt n * Real.fromInt mLin
        in
          total > 0.0 andalso (Real.fromInt nnz / total) < 0.02
        end
    end

  fun selectBackendWith (enableNet : bool, hasCb : bool, m : M.t) : backend =
    case M.classify m of
      M.ClassLp =>
        if enableNet andalso not hasCb andalso isNetworkFlowLp m then BackendMinCostFlow
        else if not hasCb andalso isHugeSparseLp (M.inspect m) then BackendPdlp
        else BackendGlop
    | M.ClassMilp =>
        if hasCb then BackendMilp
        else if Vector.length (M.auxObjectives m) = 0 andalso isPureBinaryModel m then BackendBop
        else if isPureDiscreteModel m then BackendCpSat
        else BackendMilp
    | M.ClassQp => BackendQp
    | M.ClassQcqp => BackendSocp
    | M.ClassSocp => BackendSocp
    | M.ClassSdp => BackendSdp
    | M.ClassBmiSdp => BackendSdp
    | M.ClassNlp => BackendNlp
    | M.ClassMiqp => BackendMinlp
    | M.ClassMinlp => BackendMinlp

  fun selectBackend (m : M.t) : backend =
    selectBackendWith (true, false, m)

  fun resolveBackend (opts : options, cbOpt : (M.callback_event -> M.callback_action) option, m : M.t) : backend =
    case #backend opts of
      BackendAuto => selectBackendWith (#enableNetworkDetection opts, isSome cbOpt, m)
    | explicit => explicit

  fun dispatchSolve (opts : options,
                     warm : warm_cache,
                     x0Opt : RealVector.vector option,
                     cbOpt : (M.callback_event -> M.callback_action) option,
                     m : M.t) : M.solution * warm_cache * backend =
    let
      val effCb =
        case cbOpt of
          SOME _ => cbOpt
        | NONE => #callback opts
      val effX0 =
        case x0Opt of
          SOME _ => x0Opt
        | NONE => #primal warm
      val chosen = resolveBackend (opts, effCb, m)
      val (sol, basisOut) =
        case chosen of
          BackendGlop => solveGlopWithBasis (opts, effX0, #basis warm, effCb, m)
        | BackendPdlp =>
            if Vector.length (M.auxObjectives m) > 0 then
              let
                val cls = M.classify m
                val v = M.inspect m
                val n = RealVector.length (#varLower v)
                val () =
                  if cls <> M.ClassLp andalso cls <> M.ClassQp then
                    E.fail (E.UnsupportedProblemClass,
                      "BackendPdlp supports LP and diagonal convex QP only, got " ^ M.classToString cls)
                  else
                    (case #quadObj v of
                       NONE => ()
                     | SOME qMat =>
                         if isSome (extractDiagonalQuad (qMat, n)) then ()
                         else E.fail (E.UnsupportedProblemClass,
                           "BackendPdlp requires a diagonal quadratic objective Hessian"))
              in
                (M.solve (M.withLimits (#limits opts, m)), NONE)
              end
            else
              (solvePdlpSingle (opts, effX0, #dual warm, m), NONE)
        | BackendIpm => (solveIpm (opts, effCb, m), NONE)
        | BackendMinCostFlow => (solveMinCostFlow (opts, m), NONE)
        | BackendMilp => (solveMilp (opts, effX0, effCb, m), NONE)
        | BackendCpSat => (solveCpSat (opts, effX0, effCb, m), NONE)
        | BackendBop =>
            if Vector.length (M.auxObjectives m) > 0 then
              if not (isPureBinaryModel m) then
                E.fail (E.UnsupportedProblemClass,
                  "BackendBop requires a pure 0-1 linear binary model")
              else (solveCpSat (opts, effX0, effCb, m), NONE)
            else
              (solveBopSingle (opts, effX0, m), NONE)
        | BackendQp => (solveConicOrNlp (BackendQp, opts, effX0, m), NONE)
        | BackendSocp => (solveConicOrNlp (BackendSocp, opts, effX0, m), NONE)
        | BackendSdp => (solveConicOrNlp (BackendSdp, opts, effX0, m), NONE)
        | BackendNlp => (solveConicOrNlp (BackendNlp, opts, effX0, m), NONE)
        | BackendMinlp => (solveConicOrNlp (BackendMinlp, opts, effX0, m), NONE)
        | BackendAuto => (solveGlopWithBasis (opts, effX0, #basis warm, effCb, m))
      val hasPrimal = (#status sol = OptLp.Optimal orelse #status sol = OptLp.Suboptimal)
                      andalso RealVector.length (#x sol) > 0
      val nextWarm : warm_cache = {
        primal = if hasPrimal then SOME (#x sol) else #primal warm,
        dual = if hasPrimal andalso RealVector.length (#yLin sol) > 0 then SOME (#yLin sol) else #dual warm,
        basis =
          case basisOut of
            SOME _ => basisOut
          | NONE => #basis warm
      }
    in
      (sol, nextWarm, chosen)
    end

  fun solve (opts : options) (m : M.t) : M.solution =
    let
      val () = validateOptions opts
      val (sol, _, _) = dispatchSolve (opts, emptyWarm, NONE, #callback opts, m)
    in
      sol
    end

  fun asBackend (opts : options) : M.backend =
    let
      val () = validateOptions opts
    in
      {name = backendName (#backend opts),
       solve = fn (m, args) =>
         let
           val (sol, _, _) = dispatchSolve (opts, emptyWarm, #x0 args, #callback args, m)
         in
           sol
         end}
    end

  (* ================================================================
     6. IIS Extraction (OptIis + CP-SAT Assumption UNSAT Core)
     ================================================================ *)

  datatype iis_elem =
      ElemLin of int
    | ElemInd of int
    | ElemVarLo of int
    | ElemVarHi of int

  fun buildMaskedOptModel (v : M.model_view,
                           inds : M.indicator_con vector,
                           sos1 : M.sos_con vector,
                           sos2 : M.sos_con vector,
                           varLo : bool array,
                           varHi : bool array,
                           linMask : bool array,
                           indMask : bool array,
                           lim : L.t) : M.t =
    let
      val n = RealVector.length (#varLower v)
      val mLin = Vector.length (#linCons v)
      val mInd = Vector.length inds
      val names = List.tabulate (n, fn j => Vector.sub (#varNames v, j))
      val m0 = M.withLimits (lim, M.withName (#name v, M.empty ()))
      val m1 = M.addVars {
        count = n, names = SOME names,
        lower = Real.negInf, upper = Real.posInf, kind = M.Continuous
      } m0
      fun setKinds (j, acc) =
        if j >= n then acc
        else setKinds (j + 1, M.setVarKind {idx = j, kind = Vector.sub (#varKinds v, j)} acc)
      val m2 = setKinds (0, m1)
      val loVec = RealVector.tabulate (n, fn j =>
        if Array.sub (varLo, j) then RealVector.sub (#varLower v, j)
        else
          case Vector.sub (#varKinds v, j) of
            M.Binary => 0.0
          | _ => Real.negInf)
      val hiVec = RealVector.tabulate (n, fn j =>
        if Array.sub (varHi, j) then RealVector.sub (#varUpper v, j)
        else
          case Vector.sub (#varKinds v, j) of
            M.Binary => 1.0
          | _ => Real.posInf)
      val m3 = M.setAllBounds {lower = loVec, upper = hiVec} m2
      fun addLins (i, acc) =
        if i >= mLin then acc
        else if Array.sub (linMask, i) then
          addLins (i + 1, M.addLinCon (Vector.sub (#linCons v, i)) acc)
        else addLins (i + 1, acc)
      val m4 = addLins (0, m3)
      fun addInds (k, acc) =
        if k >= mInd then acc
        else if Array.sub (indMask, k) then
          addInds (k + 1, M.addIndicatorCon (Vector.sub (inds, k)) acc)
        else addInds (k + 1, acc)
      val m5 = addInds (0, m4)
      val m6 = Vector.foldl (fn (s, acc) => M.addSos1Con s acc) m5 sos1
      val m7 = Vector.foldl (fn (s, acc) => M.addSos2Con s acc) m6 sos2
    in
      m7
    end

  fun allTightBoundsFinite (v : M.model_view, varLo : bool array, varHi : bool array) : bool =
    let
      val n = RealVector.length (#varLower v)
      fun ok j =
        if j >= n then true
        else
          let
            val k = Vector.sub (#varKinds v, j)
            val loFin = (k = M.Binary) orelse (Array.sub (varLo, j) andalso Real.isFinite (RealVector.sub (#varLower v, j)))
            val hiFin = (k = M.Binary) orelse (Array.sub (varHi, j) andalso Real.isFinite (RealVector.sub (#varUpper v, j)))
          in
            loFin andalso hiFin andalso ok (j + 1)
          end
    in
      ok 0
    end

  datatype feas_outcome =
      FesFeasible
    | FesInfeasible
    | FesUnknown

  fun checkMaskedFeas (opts : options,
                       v : M.model_view,
                       inds : M.indicator_con vector,
                       sos1 : M.sos_con vector,
                       sos2 : M.sos_con vector,
                       varLo : bool array,
                       varHi : bool array,
                       linMask : bool array,
                       indMask : bool array) : feas_outcome =
    let
      val subM = buildMaskedOptModel (v, inds, sos1, sos2, varLo, varHi, linMask, indMask, #limits opts)
      val sol =
        if allTightBoundsFinite (v, varLo, varHi) then
          solveCpSat (opts, NONE, NONE, subM)
        else
          M.solve subM
    in
      case #status sol of
        OptLp.Optimal => FesFeasible
      | OptLp.Unbounded => FesFeasible
      | OptLp.Suboptimal => FesFeasible
      | OptLp.Infeasible => FesInfeasible
      | _ => FesUnknown
    end

  fun computeCpSatIis (opts : options, m : M.t) : OptIis.iis =
    let
      val lim = #limits opts
      val maxBudget = Int.min (#maxTimeSteps opts, #maxIter lim)
      val v = M.inspect m
      val inds = M.indicatorCons m
      val sos1 = M.sos1Cons m
      val sos2 = M.sos2Cons m
      val n = RealVector.length (#varLower v)
      val mLin = Vector.length (#linCons v)
      val mInd = Vector.length inds
      val sf = #scaleFactor opts

      (* Fast check for directly contradictory integer/binary variable bounds *)
      fun findBadVar j =
        if j >= n then NONE
        else
          let
            val k = Vector.sub (#varKinds v, j)
            val lo = RealVector.sub (#varLower v, j)
            val hi = RealVector.sub (#varUpper v, j)
            val loEff = if Real.isFinite lo then ceilToIntInf (lo - 1.0e~7) else IntInf.~ (ii 1000000000)
            val hiEff = if Real.isFinite hi then floorToIntInf (hi + 1.0e~7) else ii 1000000000
          in
            case k of
              M.Binary =>
                if Real.isFinite lo andalso lo > 1.0 + 1.0e~7 then SOME (j, OptIis.LowerBound)
                else if Real.isFinite hi andalso hi < ~1.0e~7 then SOME (j, OptIis.UpperBound)
                else if Real.isFinite lo andalso Real.isFinite hi andalso IntInf.> (loEff, hiEff) then
                  SOME (j, OptIis.BothBounds)
                else findBadVar (j + 1)
            | _ =>
                if Real.isFinite lo andalso Real.isFinite hi andalso IntInf.> (loEff, hiEff) then
                  SOME (j, OptIis.BothBounds)
                else findBadVar (j + 1)
          end
    in
      case findBadVar 0 of
        SOME vb =>
          {isInfeasible = true, isMinimal = true,
           varBounds = [vb], linCons = [], indicatorCons = [], iterations = 1}
      | NONE =>
          let
            val varLo = Array.tabulate (n, fn j =>
              let
                val lo = RealVector.sub (#varLower v, j)
                val k = Vector.sub (#varKinds v, j)
              in Real.isFinite lo andalso (k <> M.Binary orelse lo > 0.0) end)
            val varHi = Array.tabulate (n, fn j =>
              let
                val hi = RealVector.sub (#varUpper v, j)
                val k = Vector.sub (#varKinds v, j)
              in Real.isFinite hi andalso (k <> M.Binary orelse hi < 1.0) end)
            val linMask = Array.tabulate (mLin, fn i =>
              let val con = Vector.sub (#linCons v, i)
              in Real.isFinite (#lower con) orelse Real.isFinite (#upper con) end)
            val indMask = Array.tabulate (mInd, fn k =>
              let val ic = Vector.sub (inds, k)
              in (Real.isFinite (#lower ic) orelse Real.isFinite (#upper ic))
                 andalso (not (isFixedZeroContinuous (v, #indicatorVar ic)) orelse #activateOnZero ic) end)

            val iters = ref 1
            val initOut = checkMaskedFeas (opts, v, inds, sos1, sos2, varLo, varHi, linMask, indMask)
          in
            case initOut of
              FesFeasible =>
                {isInfeasible = false, isMinimal = false,
                 varBounds = [], linCons = [], indicatorCons = [], iterations = !iters}
            | FesUnknown =>
                OptIis.compute {maxIter = maxBudget, limits = lim} m
            | FesInfeasible =>
                let
                  (* Step 1: CP-SAT assumption-based UNSAT core extraction to prune candidates *)
                  val () =
                    if !iters < maxBudget then
                      let
                        val maxMag = ref (ii 1000)
                        fun bumpMag r =
                          if Real.isFinite r then
                            let val a = ceilToIntInf (Real.abs r)
                            in if IntInf.> (a, !maxMag) then maxMag := a else () end
                          else ()
                        val () =
                          let fun scanV j =
                            if j >= n then ()
                            else (bumpMag (RealVector.sub (#varLower v, j));
                                  bumpMag (RealVector.sub (#varUpper v, j));
                                  scanV (j + 1))
                          in scanV 0 end
                        val () = Vector.app (fn con => (bumpMag (#lower con); bumpMag (#upper con))) (#linCons v)
                        val pad = IntInf.* (ii 100, !maxMag)
                        val varScales = Vector.tabulate (n, fn _ => z1)

                        val indVarSet =
                          Vector.foldl (fn (ic, s) =>
                            if isFixedZeroContinuous (v, #indicatorVar ic) then s
                            else IntSet.add (s, #indicatorVar ic)) IntSet.empty inds
                        val cp0 = C.withLimits (#cpLimits opts, C.withName (#name v ^ "_iis", C.empty ()))
                        fun mkVars (j, accM) =
                          if j >= n then accM
                          else
                            let
                              val k = Vector.sub (#varKinds v, j)
                              val lo = RealVector.sub (#varLower v, j)
                              val hi = RealVector.sub (#varUpper v, j)
                              val (dLo, dHi) =
                                if k = M.Binary orelse IntSet.member (indVarSet, j) then (z0, z1)
                                else
                                  let
                                    val l0 = if Real.isFinite lo then ceilToIntInf (lo - 1.0e~7) else z0
                                    val h0 = if Real.isFinite hi then floorToIntInf (hi + 1.0e~7) else z0
                                  in (IntInf.- (l0, pad), IntInf.+ (h0, pad)) end
                              val (_, mNext) = C.addIntVar {name = Vector.sub (#varNames v, j), min = dLo, max = dHi} accM
                            in mkVars (j + 1, mNext) end
                        val cp1 = mkVars (0, cp0)

                        val assumpLitsRev = ref ([] : C.lit list)
                        val assumpElemMap = ref (IntMap.empty : iis_elem IntMap.map)
                        val dummyInf = ref false

                        fun addAssumpVar (nm : string, elem : iis_elem, accM : C.t) : C.lit * C.t =
                          let
                            val (av, m1) = C.addBoolVar nm accM
                            val () = assumpLitsRev := av :: !assumpLitsRev
                            val () = assumpElemMap := IntMap.insert (!assumpElemMap, av, elem)
                          in (av, m1) end

                        (* Enforced variable lower/upper bounds *)
                        fun addVarBoundsAssumps (j, accM) =
                          if j >= n then accM
                          else
                            let
                              val mA =
                                if Array.sub (varLo, j) then
                                  let
                                    val (av, m1) = addAssumpVar ("_alo_" ^ Int.toString j, ElemVarLo j, accM)
                                    val lZ = ceilToIntInf (RealVector.sub (#varLower v, j) - 1.0e~7)
                                    val (_, m2) = C.addConstraintWith {
                                      name = "_vlo_" ^ Int.toString j,
                                      enforcementLiterals = [av],
                                      kind = C.Linear {
                                        vars = Vector.fromList [j],
                                        coeffs = Vector.fromList [z1],
                                        domain = FdDomain.interval (FdDomain.Finite lZ, FdDomain.PosInf)
                                      }
                                    } m1
                                  in m2 end
                                else accM
                              val mB =
                                if Array.sub (varHi, j) then
                                  let
                                    val (av, m1) = addAssumpVar ("_ahi_" ^ Int.toString j, ElemVarHi j, mA)
                                    val hZ = floorToIntInf (RealVector.sub (#varUpper v, j) + 1.0e~7)
                                    val (_, m2) = C.addConstraintWith {
                                      name = "_vhi_" ^ Int.toString j,
                                      enforcementLiterals = [av],
                                      kind = C.Linear {
                                        vars = Vector.fromList [j],
                                        coeffs = Vector.fromList [z1],
                                        domain = FdDomain.interval (FdDomain.NegInf, FdDomain.Finite hZ)
                                      }
                                    } m1
                                  in m2 end
                                else mA
                            in
                              addVarBoundsAssumps (j + 1, mB)
                            end
                        val cp2 = addVarBoundsAssumps (0, cp1)

                        (* Enforced linear constraints *)
                        fun addLinAssumps (i, accM) =
                          if i >= mLin then accM
                          else if not (Array.sub (linMask, i)) then addLinAssumps (i + 1, accM)
                          else
                            let
                              val con = Vector.sub (#linCons v, i)
                              val (av, m1) = addAssumpVar ("_alin_" ^ Int.toString i, ElemLin i, accM)
                              val m2 = addScaledLinearToCp (sf, varScales, #name con, [av],
                                         #coeffs con, #lower con, #upper con, m1, dummyInf)
                            in addLinAssumps (i + 1, m2) end
                        val cp3 = addLinAssumps (0, cp2)

                        (* Enforced indicator constraints *)
                        fun addIndAssumps (k, accM) =
                          if k >= mInd then accM
                          else if not (Array.sub (indMask, k)) then addIndAssumps (k + 1, accM)
                          else
                            let
                              val ic = Vector.sub (inds, k)
                              val (av, m1) = addAssumpVar ("_aind_" ^ Int.toString k, ElemInd k, accM)
                              val z = #indicatorVar ic
                              val enfLits =
                                if isFixedZeroContinuous (v, z) then [av]
                                else [av, if #activateOnZero ic then C.notLit z else z]
                              val m2 = addScaledLinearToCp (sf, varScales, #name ic, enfLits,
                                         #coeffs ic, #lower ic, #upper ic, m1, dummyInf)
                            in addIndAssumps (k + 1, m2) end
                        val cp4 = addIndAssumps (0, cp3)
                        val cp5 = Vector.foldl (fn (s, accM) => addSosToCp (false, s, accM)) cp4 sos1
                        val cp6 = Vector.foldl (fn (s, accM) => addSosToCp (true, s, accM)) cp5 sos2
                        val cpFinal = C.setAssumptions (List.rev (!assumpLitsRev)) cp6
                        val cpOpts = mkCpSolverOpts opts
                        val () = iters := !iters + 1
                        val resp = CS.solve cpOpts cpFinal
                      in
                        if #status resp = CS.Infeasible andalso Vector.length (#sufficientAssumptions resp) > 0 then
                          let
                            val cVarLo = Array.array (n, false)
                            val cVarHi = Array.array (n, false)
                            val cLin = Array.array (mLin, false)
                            val cInd = Array.array (mInd, false)
                            val () = Vector.app (fn lit =>
                              case IntMap.find (!assumpElemMap, lit) of
                                SOME (ElemVarLo j) => Array.update (cVarLo, j, true)
                              | SOME (ElemVarHi j) => Array.update (cVarHi, j, true)
                              | SOME (ElemLin i) => Array.update (cLin, i, true)
                              | SOME (ElemInd k) => Array.update (cInd, k, true)
                              | NONE => ()) (#sufficientAssumptions resp)
                            fun cntTrue a = Array.foldl (fn (b, s) => if b then s + 1 else s) 0 a
                            val oldSz = cntTrue varLo + cntTrue varHi + cntTrue linMask + cntTrue indMask
                            val newSz = cntTrue cVarLo + cntTrue cVarHi + cntTrue cLin + cntTrue cInd
                          in
                            if newSz > 0 andalso newSz < oldSz andalso !iters < maxBudget then
                              let
                                val () = iters := !iters + 1
                              in
                                case checkMaskedFeas (opts, v, inds, sos1, sos2, cVarLo, cVarHi, cLin, cInd) of
                                  FesInfeasible =>
                                    let
                                      fun copyInto (src, dst) =
                                        let
                                          val len = Array.length src
                                          fun go i = if i >= len then () else (Array.update (dst, i, Array.sub (src, i)); go (i + 1))
                                        in go 0 end
                                    in
                                      copyInto (cVarLo, varLo);
                                      copyInto (cVarHi, varHi);
                                      copyInto (cLin, linMask);
                                      copyInto (cInd, indMask)
                                    end
                                | _ => ()
                              end
                            else ()
                          end
                        else ()
                      end
                      handle CE.Error _ => ()
                    else ()

                  (* Step 2: Deletion filtering to certify exact minimality *)
                  val allTested = ref true
                  fun filterMask (arr : bool array) : unit =
                    let
                      val len = Array.length arr
                      fun loop i =
                        if i >= len then ()
                        else if not (Array.sub (arr, i)) then loop (i + 1)
                        else if !iters >= maxBudget then allTested := false
                        else
                          let
                            val () = Array.update (arr, i, false)
                            val () = iters := !iters + 1
                            val r = checkMaskedFeas (opts, v, inds, sos1, sos2, varLo, varHi, linMask, indMask)
                          in
                            case r of
                              FesInfeasible => loop (i + 1)
                            | FesFeasible => (Array.update (arr, i, true); loop (i + 1))
                            | FesUnknown => (Array.update (arr, i, true); allTested := false; loop (i + 1))
                          end
                    in loop 0 end

                  val () = (
                    filterMask linMask;
                    filterMask indMask;
                    filterMask varLo;
                    filterMask varHi
                  )

                  val varBoundsList =
                    let
                      fun go (j, acc) =
                        if j >= n then List.rev acc
                        else
                          case (Array.sub (varLo, j), Array.sub (varHi, j)) of
                            (true, true) => go (j + 1, (j, OptIis.BothBounds) :: acc)
                          | (true, false) => go (j + 1, (j, OptIis.LowerBound) :: acc)
                          | (false, true) => go (j + 1, (j, OptIis.UpperBound) :: acc)
                          | (false, false) => go (j + 1, acc)
                    in go (0, []) end
                  val linConsList =
                    let
                      fun go (i, acc) =
                        if i >= mLin then List.rev acc
                        else if Array.sub (linMask, i) then go (i + 1, i :: acc)
                        else go (i + 1, acc)
                    in go (0, []) end
                  val indConsList =
                    let
                      fun go (k, acc) =
                        if k >= mInd then List.rev acc
                        else if Array.sub (indMask, k) then go (k + 1, k :: acc)
                        else go (k + 1, acc)
                    in go (0, []) end
                in
                  {isInfeasible = true,
                   isMinimal = !allTested,
                   varBounds = varBoundsList,
                   linCons = linConsList,
                   indicatorCons = indConsList,
                   iterations = !iters}
                end
          end
    end

  fun computeIis (opts : options) (m : M.t) : OptIis.iis =
    let
      val () = validateOptions opts
      val cls = M.classify m
      val () =
        if cls <> M.ClassLp andalso cls <> M.ClassMilp then
          E.fail (E.UnsupportedProblemClass,
            "OptDispatch.computeIis supports LP and MILP models only, got " ^ M.classToString cls)
        else ()
      val chosen = resolveBackend (opts, NONE, m)
    in
      if (chosen = BackendCpSat orelse chosen = BackendBop) andalso isPureDiscreteModel m then
        computeCpSatIis (opts, m)
      else
        OptIis.compute {
          maxIter = Int.min (#maxTimeSteps opts, #maxIter (#limits opts)),
          limits = #limits opts
        } m
    end

  (* ================================================================
     7. Immutable Incremental Warm-Start Sessions
     ================================================================ *)

  fun initWarmFromModel (m : M.t) : warm_cache =
    case M.warmHint m of
      NONE => emptyWarm
    | SOME {primal, basis} => {primal = primal, dual = NONE, basis = basis}

  fun newSession (opts : options) (m : M.t) : session =
    let
      val () = validateOptions opts
      val chosen = resolveBackend (opts, #callback opts, m)
    in
      {options = opts,
       model = m,
       selectedBackend = chosen,
       warm = initWarmFromModel m}
    end

  fun sessionModel (sess : session) : M.t = #model sess

  fun sessionBackend (sess : session) : backend = #selectedBackend sess

  fun solveSession (sess : session) : M.solution * session =
    let
      val opts = #options sess
      val m = #model sess
      val (sol, nextWarm, chosen) = dispatchSolve (opts, #warm sess, NONE, #callback opts, m)
      val sess' : session = {
        options = opts,
        model = m,
        selectedBackend = chosen,
        warm = nextWarm
      }
    in
      (sol, sess')
    end

  fun adaptWarmOneEdit (edit : M.model_edit, w : warm_cache) : warm_cache =
    case edit of
      M.AddVarsEdit {count, lower, upper, kind, ...} =>
        let
          val (loEff, hiEff) =
            case kind of
              M.Binary => (Real.max (0.0, lower), Real.min (1.0, upper))
            | _ => (lower, upper)
          val defX = clampReal (loEff, hiEff, 0.0)
          val defStatus =
            if Real.isFinite loEff andalso Real.isFinite hiEff
               andalso Real.abs (hiEff - loEff) <= 1.0e~12 then OptLp.Fixed
            else if Real.isFinite loEff then OptLp.AtLower
            else if Real.isFinite hiEff then OptLp.AtUpper
            else OptLp.FreeSuperbasic
          val p' = Option.map (fn v =>
            let val oldN = RealVector.length v
            in
              RealVector.tabulate (oldN + count, fn j =>
                if j < oldN then RealVector.sub (v, j) else defX)
            end) (#primal w)
          val b' = Option.map (fn {colStatus, rowStatus} =>
            let val oldN = Vector.length colStatus
            in
              {colStatus = Vector.tabulate (oldN + count, fn j =>
                 if j < oldN then Vector.sub (colStatus, j) else defStatus),
               rowStatus = rowStatus}
            end) (#basis w)
        in
          {primal = p', dual = #dual w, basis = b'}
        end
    | M.AddLinConEdit _ =>
        let
          val d' = Option.map (fn y =>
            let val oldM = RealVector.length y
            in
              RealVector.tabulate (oldM + 1, fn i =>
                if i < oldM then RealVector.sub (y, i) else 0.0)
            end) (#dual w)
          val b' = Option.map (fn {colStatus, rowStatus} =>
            let val oldM = Vector.length rowStatus
            in
              {colStatus = colStatus,
               rowStatus = Vector.tabulate (oldM + 1, fn i =>
                 if i < oldM then Vector.sub (rowStatus, i) else OptLp.Basic)}
            end) (#basis w)
        in
          {primal = #primal w, dual = d', basis = b'}
        end
    | M.DeleteVar idx =>
        let
          val p' = Option.map (fn v =>
            if idx >= 0 andalso idx < RealVector.length v then
              RealVector.tabulate (RealVector.length v, fn j =>
                if j = idx then 0.0 else RealVector.sub (v, j))
            else v) (#primal w)
        in
          {primal = p', dual = #dual w, basis = #basis w}
        end
    | M.DeleteLinCon conIdx =>
        let
          val d' = Option.map (fn y =>
            if conIdx >= 0 andalso conIdx < RealVector.length y then
              RealVector.tabulate (RealVector.length y, fn i =>
                if i = conIdx then 0.0 else RealVector.sub (y, i))
            else y) (#dual w)
          val b' =
            case #basis w of
              NONE => NONE
            | SOME b =>
                if conIdx >= 0 andalso conIdx < Vector.length (#rowStatus b)
                   andalso Vector.sub (#rowStatus b, conIdx) = OptLp.Basic then SOME b
                else NONE
        in
          {primal = #primal w, dual = d', basis = b'}
        end
    | _ => w

  fun updateAndSolve (edits : M.model_edit list, sess : session) : M.solution * session =
    let
      val opts = #options sess
      val m' = M.applyEdits edits (#model sess)
      val warm' = List.foldl adaptWarmOneEdit (#warm sess) edits
      val chosen = resolveBackend (opts, #callback opts, m')
      val sessUpd : session = {
        options = opts,
        model = m',
        selectedBackend = chosen,
        warm = warm'
      }
    in
      solveSession sessUpd
    end
end
