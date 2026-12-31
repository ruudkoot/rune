(* Irreducible Infeasible Subsystem (IIS) extraction and independent verifier
   for LP and MILP `OptModel.t` models.

   Implements: OPT_IIS *)
structure OptIis :> OPT_IIS =
struct
  structure E = OptError
  structure L = OptLimits
  structure C = OptCommon
  structure M = OptModel

  datatype bound_side =
      LowerBound
    | UpperBound
    | BothBounds

  type iis = {
    isInfeasible : bool,
    isMinimal : bool,
    varBounds : (int * bound_side) list,
    linCons : int list,
    indicatorCons : int list,
    iterations : int
  }

  type options = {
    maxIter : int,
    limits : OptLimits.t
  }

  val defaultOptions : options = {
    maxIter = 500,
    limits = L.default
  }

  fun validateOptions (opts : options) : unit =
    let
      val () = L.validate (#limits opts)
    in
      if #maxIter opts <= 0 then
        E.fail (E.InvalidConfig, "OptIis maxIter must be positive")
      else ()
    end

  datatype sub_status =
      SubFeasible
    | SubInfeasible of RealVector.vector option
    | SubUnknown

  type model_data = {
    view : M.model_view,
    inds : M.indicator_con vector,
    sos1 : M.sos_con list,
    sos2 : M.sos_con list,
    isMilp : bool,
    n : int,
    mLin : int,
    mInd : int,
    aFull : SparseMat.f64
  }

  fun extractModelData (m : M.t, lim : L.t) : model_data =
    let
      val cls = M.classify m
      val isMilp =
        case cls of
          M.ClassLp => false
        | M.ClassMilp => true
        | other =>
            E.fail (E.UnsupportedProblemClass,
              "OptIis supports LP and MILP models only, got " ^ M.classToString other)
      val v = M.inspect m
      val inds = M.indicatorCons m
      val s1 = Vector.foldr (op ::) [] (M.sos1Cons m)
      val s2 = Vector.foldr (op ::) [] (M.sos2Cons m)
      val n = RealVector.length (#varLower v)
      val mLin = Vector.length (#linCons v)
      val mInd = Vector.length inds
      val () =
        if n > #maxVars lim then E.fail (E.LimitExceeded, "OptIis variables exceed maxVars")
        else if mLin + mInd > #maxCons lim then E.fail (E.LimitExceeded, "OptIis constraints exceed maxCons")
        else ()
      val trips = ref ([] : (int * int * real) list)
      val () = Vector.appi (fn (i, con) =>
        List.app (fn (j, cv) =>
          if Real.abs cv > 0.0 then trips := (i, j, cv) :: !trips else ()) (#coeffs con)) (#linCons v)
      val aFull = SparseMat.toCsr (SparseMat.fromTriplets TensorDtype.f64 {
        rows = mLin, cols = n, entries = !trips
      })
    in
      {view = v, inds = inds, sos1 = s1, sos2 = s2, isMilp = isMilp,
       n = n, mLin = mLin, mInd = mInd, aFull = aFull}
    end

  fun isDeletedIndVar (v : M.model_view, z : int) : bool =
    Vector.sub (#varKinds v, z) = M.Continuous andalso
    Real.abs (RealVector.sub (#varLower v, z)) <= 1.0e~12 andalso
    Real.abs (RealVector.sub (#varUpper v, z)) <= 1.0e~12

  val tolFeas : real = 1.0e~7

  (* Evaluate feasibility of a masked subproblem of `md`.
     When `forceLpRelax` is true, solves the LP relaxation (ignoring integrality/indicators/SOS). *)
  fun checkSubproblem (md : model_data, lim : L.t, forceLpRelax : bool,
                       varLo : bool array, varHi : bool array,
                       linMask : bool array, indMask : bool array) : sub_status =
    let
      val v = #view md
      val n = #n md
      val mLin = #mLin md
      val mInd = #mInd md
      val useMilp = (#isMilp md) andalso (not forceLpRelax)

      val colLo = RealVector.tabulate (n, fn j =>
        if Array.sub (varLo, j) then RealVector.sub (#varLower v, j)
        else
          case Vector.sub (#varKinds v, j) of
            M.Binary => 0.0
          | _ => Real.negInf)
      val colHi = RealVector.tabulate (n, fn j =>
        if Array.sub (varHi, j) then RealVector.sub (#varUpper v, j)
        else
          case Vector.sub (#varKinds v, j) of
            M.Binary => 1.0
          | _ => Real.posInf)

      (* Fast check for directly contradictory variable bounds *)
      fun boundsOk j =
        if j >= n then true
        else
          let
            val lo = RealVector.sub (colLo, j)
            val hi = RealVector.sub (colHi, j)
          in
            if lo > hi + tolFeas then false
            else if useMilp andalso Vector.sub (#varKinds v, j) <> M.Continuous then
              let
                val lInt = if Real.isFinite lo then Real.realCeil (lo - tolFeas) else lo
                val uInt = if Real.isFinite hi then Real.realFloor (hi + tolFeas) else hi
              in
                if lInt > uInt + tolFeas then false else boundsOk (j + 1)
              end
            else boundsOk (j + 1)
          end
    in
      if not (boundsOk 0) then SubInfeasible NONE
      else
        let
          (* Collect active linear constraints + any active promoted deleted-var indicators *)
          val rowTrips = ref ([] : (int * int * real) list)
          val rowLoRev = ref ([] : real list)
          val rowHiRev = ref ([] : real list)
          val rowOrigIdxRev = ref ([] : int list) (* >= 0 for linCon, ~1 for promoted indicator *)
          val rowCnt = ref 0
          val directInfeas = ref false

          fun addRow (coeffs : (int * real) list, lo : real, hi : real, origIdx : int) : unit =
            if !directInfeas then ()
            else if Real.isFinite lo andalso Real.isFinite hi andalso lo > hi + tolFeas then
              directInfeas := true
            else if List.null coeffs then
              if (Real.isFinite lo andalso lo > tolFeas) orelse (Real.isFinite hi andalso hi < ~tolFeas) then
                directInfeas := true
              else ()
            else
              let val r = !rowCnt
              in
                List.app (fn (j, cv) =>
                  if Real.abs cv > 0.0 then rowTrips := (r, j, cv) :: !rowTrips else ()) coeffs;
                rowLoRev := lo :: !rowLoRev;
                rowHiRev := hi :: !rowHiRev;
                rowOrigIdxRev := origIdx :: !rowOrigIdxRev;
                rowCnt := r + 1
              end

          val () =
            let
              fun loop i =
                if i >= mLin then ()
                else
                  (if Array.sub (linMask, i) then
                     let val con = Vector.sub (#linCons v, i)
                     in addRow (#coeffs con, #lower con, #upper con, i) end
                   else ();
                   loop (i + 1))
            in loop 0 end

          val activeIndsRev = ref ([] : M.indicator_con list)
          val () =
            if forceLpRelax then ()
            else
              let
                fun loop k =
                  if k >= mInd then ()
                  else
                    (if Array.sub (indMask, k) then
                       let val ic = Vector.sub (#inds md, k)
                       in
                         if isDeletedIndVar (v, #indicatorVar ic) then
                           if #activateOnZero ic then addRow (#coeffs ic, #lower ic, #upper ic, ~1)
                           else ()
                         else activeIndsRev := ic :: !activeIndsRev
                       end
                     else ();
                     loop (k + 1))
              in loop 0 end
        in
          if !directInfeas then SubInfeasible NONE
          else if n = 0 then SubFeasible
          else
            let
              val mSub = !rowCnt
              val aSub = SparseMat.toCsr (SparseMat.fromTriplets TensorDtype.f64 {
                rows = mSub, cols = n, entries = !rowTrips
              })
              val rLoSub = RealVector.fromList (List.rev (!rowLoRev))
              val rHiSub = RealVector.fromList (List.rev (!rowHiRev))
              val origIdxVec = Vector.fromList (List.rev (!rowOrigIdxRev))
              val cZero = C.zerosVec n
            in
              if not useMilp then
                let
                  val lpProb : OptLp.problem = {
                    sense = OptLp.Minimize,
                    c = cZero,
                    objOffset = 0.0,
                    a = aSub,
                    rowLower = rLoSub,
                    rowUpper = rHiSub,
                    colLower = colLo,
                    colUpper = colHi
                  }
                  val optsDual : OptLp.options = {
                    method = OptLp.DualSimplex,
                    presolve = true,
                    scale = true,
                    crossover = false,
                    tolFeas = 1.0e~8,
                    tolOpt = 1.0e~8,
                    tolGap = 1.0e~8,
                    maxIter = Int.min (2000, #maxIter lim),
                    refactorFreq = 40,
                    limits = lim
                  }
                  fun mapRay (rayOpt : RealVector.vector option) : RealVector.vector option =
                    Option.map (fn rSub =>
                      let
                        val full = RealArray.array (mLin, 0.0)
                        val () = Vector.appi (fn (r, origI) =>
                          if origI >= 0 then
                            RealArray.update (full, origI, RealVector.sub (rSub, r))
                          else ()) origIdxVec
                      in RealArray.vector full end) rayOpt
                  val sol1 = OptLp.solve optsDual lpProb
                in
                  case #status sol1 of
                    OptLp.Optimal => SubFeasible
                  | OptLp.Unbounded => SubFeasible
                  | OptLp.Infeasible => SubInfeasible (mapRay (#infeasibleRay sol1))
                  | _ =>
                      let
                        val optsPrimal : OptLp.options = {
                          method = OptLp.PrimalSimplex,
                          presolve = false,
                          scale = true,
                          crossover = false,
                          tolFeas = 1.0e~8,
                          tolOpt = 1.0e~8,
                          tolGap = 1.0e~8,
                          maxIter = Int.min (2000, #maxIter lim),
                          refactorFreq = 40,
                          limits = lim
                        }
                        val sol2 = OptLp.solve optsPrimal lpProb
                      in
                        case #status sol2 of
                          OptLp.Optimal => SubFeasible
                        | OptLp.Unbounded => SubFeasible
                        | OptLp.Infeasible => SubInfeasible (mapRay (#infeasibleRay sol2))
                        | _ => SubUnknown
                      end
                end
              else
                let
                  val milpOpts : OptMilp.options = {
                    branchRule = OptMilp.PseudocostStrong,
                    enableCuts = true,
                    maxCutRounds = 3,
                    enableHeuristics = true,
                    tolInt = 1.0e~6,
                    tolFeas = tolFeas,
                    tolGap = 1.0e~6,
                    tolAbsGap = 1.0e~7,
                    maxNodes = Int.min (5000, #maxBbNodes lim),
                    limits = lim
                  }
                  val sol = OptMilp.solveExtended milpOpts {
                    base = {
                      sense = OptLp.Minimize,
                      c = cZero,
                      objOffset = 0.0,
                      a = aSub,
                      rowLower = rLoSub,
                      rowUpper = rHiSub,
                      colLower = colLo,
                      colUpper = colHi,
                      varKinds = #varKinds v
                    },
                    indicators = List.rev (!activeIndsRev),
                    sos1 = #sos1 md,
                    sos2 = #sos2 md,
                    hint = NONE,
                    callback = NONE
                  }
                in
                  case #status sol of
                    OptLp.Optimal => SubFeasible
                  | OptLp.Unbounded => SubFeasible
                  | OptLp.Suboptimal => SubFeasible
                  | OptLp.Infeasible => SubInfeasible NONE
                  | OptLp.MaxNodes =>
                      if Real.isFinite (#bestObj sol) andalso #primalRes sol <= 1.0e~5 then SubFeasible
                      else SubUnknown
                  | _ => SubUnknown
                end
            end
        end
    end

  fun copyBoolArr (a : bool array) : bool array =
    Array.tabulate (Array.length a, fn i => Array.sub (a, i))

  fun copyBoolInto (src : bool array, dst : bool array) : unit =
    let
      val len = Array.length src
      fun go i = if i >= len then () else (Array.update (dst, i, Array.sub (src, i)); go (i + 1))
    in go 0 end

  (* Prune active masks using Farkas ray support when confirmed infeasible *)
  fun tryFarkasPrune (md : model_data, lim : L.t, ray : RealVector.vector,
                      varLo : bool array, varHi : bool array,
                      linMask : bool array, indMask : bool array) : bool =
    let
      val n = #n md
      val mLin = #mLin md
      val mInd = #mInd md
      val ny = C.normInf ray
    in
      if RealVector.length ray <> mLin orelse not (Real.isFinite ny) orelse ny <= 1.0e~12 then false
      else
        let
          val tol = 1.0e~9 * ny
          val aty = C.spmvTSafe (#aFull md, ray)
          val candLin = Array.tabulate (mLin, fn i =>
            Array.sub (linMask, i) andalso Real.abs (RealVector.sub (ray, i)) > tol)
          val candVarLo = Array.tabulate (n, fn j =>
            Array.sub (varLo, j) andalso RealVector.sub (aty, j) < ~tol)
          val candVarHi = Array.tabulate (n, fn j =>
            Array.sub (varHi, j) andalso RealVector.sub (aty, j) > tol)
          val candInd = Array.array (mInd, false)
          fun countTrue a = Array.foldl (fn (b, acc) => if b then acc + 1 else acc) 0 a
          val oldSz = countTrue linMask + countTrue varLo + countTrue varHi + countTrue indMask
          val newSz = countTrue candLin + countTrue candVarLo + countTrue candVarHi
        in
          if newSz >= oldSz then false
          else
            case checkSubproblem (md, lim, false, candVarLo, candVarHi, candLin, candInd) of
              SubInfeasible _ =>
                (copyBoolInto (candLin, linMask);
                 copyBoolInto (candVarLo, varLo);
                 copyBoolInto (candVarHi, varHi);
                 copyBoolInto (candInd, indMask);
                 true)
            | _ => false
        end
    end

  fun compute (opts : options) (m : M.t) : iis =
    let
      val () = validateOptions opts
      val lim = #limits opts
      val maxBudget = Int.min (#maxIter opts, #maxIter lim)
      val md = extractModelData (m, lim)
      val v = #view md
      val n = #n md
      val mLin = #mLin md
      val mInd = #mInd md

      (* Initialize masks to all finite, non-vacuous bounds and constraints *)
      val varLo = Array.tabulate (n, fn j =>
        let
          val lo = RealVector.sub (#varLower v, j)
          val k = Vector.sub (#varKinds v, j)
        in
          Real.isFinite lo andalso (k <> M.Binary orelse lo > 0.0)
        end)
      val varHi = Array.tabulate (n, fn j =>
        let
          val hi = RealVector.sub (#varUpper v, j)
          val k = Vector.sub (#varKinds v, j)
        in
          Real.isFinite hi andalso (k <> M.Binary orelse hi < 1.0)
        end)
      val linMask = Array.tabulate (mLin, fn i =>
        let val con = Vector.sub (#linCons v, i)
        in Real.isFinite (#lower con) orelse Real.isFinite (#upper con) end)
      val indMask = Array.tabulate (mInd, fn k =>
        let val ic = Vector.sub (#inds md, k)
        in
          (Real.isFinite (#lower ic) orelse Real.isFinite (#upper ic)) andalso
          (not (isDeletedIndVar (v, #indicatorVar ic)) orelse #activateOnZero ic)
        end)

      val iters = ref 1
      val initStatus = checkSubproblem (md, lim, false, varLo, varHi, linMask, indMask)
    in
      case initStatus of
        SubFeasible =>
          {isInfeasible = false, isMinimal = false,
           varBounds = [], linCons = [], indicatorCons = [], iterations = !iters}
      | SubUnknown =>
          {isInfeasible = false, isMinimal = false,
           varBounds = [], linCons = [], indicatorCons = [], iterations = !iters}
      | SubInfeasible initRayOpt =>
          let
            (* Step 1: Prune via Farkas ray support if available (LP direct or MILP LP-relaxation) *)
            val () =
              case initRayOpt of
                SOME ray =>
                  (if !iters < maxBudget then
                     (iters := !iters + 1;
                      ignore (tryFarkasPrune (md, lim, ray, varLo, varHi, linMask, indMask)))
                   else ())
              | NONE =>
                  if #isMilp md andalso n > 0 andalso !iters + 1 < maxBudget then
                    let
                      val () = iters := !iters + 1
                    in
                      case checkSubproblem (md, lim, true, varLo, varHi, linMask, indMask) of
                        SubInfeasible (SOME ray) =>
                          (iters := !iters + 1;
                           ignore (tryFarkasPrune (md, lim, ray, varLo, varHi, linMask, indMask)))
                      | _ => ()
                    end
                  else ()

            (* Step 2: Deletion filter over all active constraints and bounds *)
            val allTested = ref true

            fun filterArray (arr : bool array) : unit =
              let
                val len = Array.length arr
                fun loop idx =
                  if idx >= len then ()
                  else if not (Array.sub (arr, idx)) then loop (idx + 1)
                  else if !iters >= maxBudget then
                    allTested := false
                  else
                    let
                      val () = Array.update (arr, idx, false)
                      val () = iters := !iters + 1
                      val res = checkSubproblem (md, lim, false, varLo, varHi, linMask, indMask)
                    in
                      case res of
                        SubInfeasible rayOpt =>
                          (case (not (#isMilp md), rayOpt) of
                             (true, SOME ray) =>
                               if !iters < maxBudget then
                                 (iters := !iters + 1;
                                  ignore (tryFarkasPrune (md, lim, ray, varLo, varHi, linMask, indMask)))
                               else ()
                           | _ => ();
                           loop (idx + 1))
                      | SubFeasible =>
                          (Array.update (arr, idx, true);
                           loop (idx + 1))
                      | SubUnknown =>
                          (Array.update (arr, idx, true);
                           allTested := false;
                           loop (idx + 1))
                    end
              in loop 0 end

            val () = (
              filterArray linMask;
              filterArray indMask;
              filterArray varLo;
              filterArray varHi
            )

            (* Collect sorted result lists *)
            val varBoundsList =
              let
                fun go (j, acc) =
                  if j >= n then List.rev acc
                  else
                    case (Array.sub (varLo, j), Array.sub (varHi, j)) of
                      (true, true) => go (j + 1, (j, BothBounds) :: acc)
                    | (true, false) => go (j + 1, (j, LowerBound) :: acc)
                    | (false, true) => go (j + 1, (j, UpperBound) :: acc)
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

  fun verifyIis (m : M.t, res : iis) : bool =
    let
      val lim = #limits (M.inspect m)
      val md = extractModelData (m, lim)
      val v = #view md
      val n = #n md
      val mLin = #mLin md
      val mInd = #mInd md
    in
      if not (#isInfeasible res) then
        if not (List.null (#varBounds res)) orelse not (List.null (#linCons res))
           orelse not (List.null (#indicatorCons res)) then false
        else
          let
            val allLo = Array.tabulate (n, fn j => Real.isFinite (RealVector.sub (#varLower v, j)))
            val allHi = Array.tabulate (n, fn j => Real.isFinite (RealVector.sub (#varUpper v, j)))
            val allLin = Array.array (mLin, true)
            val allInd = Array.array (mInd, true)
          in
            case checkSubproblem (md, lim, false, allLo, allHi, allLin, allInd) of
              SubFeasible => true
            | _ => false
          end
      else
        let
          val varLo = Array.array (n, false)
          val varHi = Array.array (n, false)
          val varSeen = Array.array (n, false)
          val linMask = Array.array (mLin, false)
          val indMask = Array.array (mInd, false)

          fun loadVars [] = true
            | loadVars ((j, side) :: rest) =
                if j < 0 orelse j >= n orelse Array.sub (varSeen, j) then false
                else
                  let
                    val () = Array.update (varSeen, j, true)
                    val ok =
                      case side of
                        LowerBound =>
                          (Array.update (varLo, j, true); Real.isFinite (RealVector.sub (#varLower v, j)))
                      | UpperBound =>
                          (Array.update (varHi, j, true); Real.isFinite (RealVector.sub (#varUpper v, j)))
                      | BothBounds =>
                          (Array.update (varLo, j, true); Array.update (varHi, j, true);
                           Real.isFinite (RealVector.sub (#varLower v, j)) andalso
                           Real.isFinite (RealVector.sub (#varUpper v, j)))
                  in if ok then loadVars rest else false end

          fun loadIdxs (arr, limit, []) = true
            | loadIdxs (arr, limit, idx :: rest) =
                if idx < 0 orelse idx >= limit orelse Array.sub (arr, idx) then false
                else (Array.update (arr, idx, true); loadIdxs (arr, limit, rest))
        in
          if not (loadVars (#varBounds res))
             orelse not (loadIdxs (linMask, mLin, #linCons res))
             orelse not (loadIdxs (indMask, mInd, #indicatorCons res)) then false
          else
            case checkSubproblem (md, lim, false, varLo, varHi, linMask, indMask) of
              SubInfeasible _ =>
                if not (#isMinimal res) then true
                else
                  let
                    fun testDrop (arr : bool array, idx : int) : bool =
                      let
                        val () = Array.update (arr, idx, false)
                        val r = checkSubproblem (md, lim, false, varLo, varHi, linMask, indMask)
                        val () = Array.update (arr, idx, true)
                      in
                        case r of SubFeasible => true | _ => false
                      end

                    val linOk = List.all (fn i => testDrop (linMask, i)) (#linCons res)
                    val indOk = List.all (fn k => testDrop (indMask, k)) (#indicatorCons res)
                    val varOk = List.all (fn (j, side) =>
                      case side of
                        LowerBound => testDrop (varLo, j)
                      | UpperBound => testDrop (varHi, j)
                      | BothBounds => testDrop (varLo, j) andalso testDrop (varHi, j)) (#varBounds res)
                  in
                    linOk andalso indOk andalso varOk
                  end
            | _ => false
        end
    end
end
