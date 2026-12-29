(* Pure-functional learning-rate schedules (`int -> real`) and stateful
   `ReduceLROnPlateau` adaptive scheduler.

   Implements: NN_SCHED *)
structure NnSched :> NN_SCHED =
struct
  datatype plateau_mode = PlateauMin | PlateauMax

  type plateau_state = {
    mode : plateau_mode,
    factor : real,
    patience : int,
    threshold : real,
    minLr : real,
    lr : real,
    best : real option,
    badEpochs : int
  }

  fun checkFinite (opName : string, label : string, x : real) : unit =
    if Real.isFinite x then ()
    else NnError.argError (opName, label ^ " must be finite")

  fun constant (lr : real) : int -> real =
    (checkFinite ("NnSched.constant", "lr", lr);
     fn _ => lr)

  fun linearWarmup {warmupSteps : int, baseLr : real, endLr : real} : int -> real =
    let
      val opName = "NnSched.linearWarmup"
      val () = checkFinite (opName, "baseLr", baseLr)
      val () = checkFinite (opName, "endLr", endLr)
      val () =
        if warmupSteps < 0 then NnError.argError (opName, "warmupSteps must be >= 0")
        else ()
    in
      fn step =>
        if warmupSteps = 0 orelse step >= warmupSteps then endLr
        else if step <= 0 then baseLr
        else
          let val t = Real.fromInt step / Real.fromInt warmupSteps
          in baseLr + t * (endLr - baseLr) end
    end

  fun stepLr {stepSize : int, gamma : real, baseLr : real} : int -> real =
    let
      val opName = "NnSched.stepLr"
      val () = checkFinite (opName, "gamma", gamma)
      val () = checkFinite (opName, "baseLr", baseLr)
      val () =
        if stepSize <= 0 then NnError.argError (opName, "stepSize must be positive")
        else if gamma < 0.0 then NnError.argError (opName, "gamma must be >= 0")
        else ()
    in
      fn step =>
        let val k = if step <= 0 then 0 else step div stepSize
        in baseLr * Math.pow (gamma, Real.fromInt k) end
    end

  fun multiStepLr {milestones : int list, gamma : real, baseLr : real} : int -> real =
    let
      val opName = "NnSched.multiStepLr"
      val () = checkFinite (opName, "gamma", gamma)
      val () = checkFinite (opName, "baseLr", baseLr)
      val () = if gamma < 0.0 then NnError.argError (opName, "gamma must be >= 0") else ()
    in
      fn step =>
        let
          val passed = List.length (List.filter (fn m => step >= m) milestones)
        in
          baseLr * Math.pow (gamma, Real.fromInt passed)
        end
    end

  fun exponentialLr {gamma : real, baseLr : real} : int -> real =
    let
      val opName = "NnSched.exponentialLr"
      val () = checkFinite (opName, "gamma", gamma)
      val () = checkFinite (opName, "baseLr", baseLr)
      val () = if gamma < 0.0 then NnError.argError (opName, "gamma must be >= 0") else ()
    in
      fn step =>
        let val s = Int.max (0, step)
        in baseLr * Math.pow (gamma, Real.fromInt s) end
    end

  fun cosineAnnealing {tMax : int, baseLr : real, etaMin : real} : int -> real =
    let
      val opName = "NnSched.cosineAnnealing"
      val () = checkFinite (opName, "baseLr", baseLr)
      val () = checkFinite (opName, "etaMin", etaMin)
      val () = if tMax <= 0 then NnError.argError (opName, "tMax must be positive") else ()
    in
      fn step =>
        let
          val s = Int.min (tMax, Int.max (0, step))
          val cosVal = Math.cos (Math.pi * Real.fromInt s / Real.fromInt tMax)
        in
          etaMin + 0.5 * (baseLr - etaMin) * (1.0 + cosVal)
        end
    end

  fun cosineWarmup {warmupSteps : int, totalSteps : int, baseLr : real, minLr : real} : int -> real =
    let
      val opName = "NnSched.cosineWarmup"
      val () = checkFinite (opName, "baseLr", baseLr)
      val () = checkFinite (opName, "minLr", minLr)
      val () =
        if warmupSteps < 0 orelse totalSteps <= 0 orelse warmupSteps > totalSteps then
          NnError.argError (opName, "invalid warmupSteps / totalSteps")
        else ()
    in
      fn step =>
        let val s = Int.max (0, step)
        in
          if warmupSteps > 0 andalso s < warmupSteps then
            baseLr * (Real.fromInt (s + 1) / Real.fromInt warmupSteps)
          else if s >= totalSteps then minLr
          else
            let
              val decaySteps = Int.max (1, totalSteps - warmupSteps)
              val progress = Real.fromInt (s - warmupSteps) / Real.fromInt decaySteps
              val cosVal = Math.cos (Math.pi * progress)
            in
              minLr + 0.5 * (baseLr - minLr) * (1.0 + cosVal)
            end
        end
    end

  fun oneCycle {maxLr : real, totalSteps : int, pctStart : real,
                divFactor : real, finalDivFactor : real} : int -> real =
    let
      val opName = "NnSched.oneCycle"
      val () = checkFinite (opName, "maxLr", maxLr)
      val () = checkFinite (opName, "pctStart", pctStart)
      val () = checkFinite (opName, "divFactor", divFactor)
      val () = checkFinite (opName, "finalDivFactor", finalDivFactor)
      val () =
        if totalSteps <= 0 then NnError.argError (opName, "totalSteps must be positive")
        else if pctStart <= 0.0 orelse pctStart >= 1.0 then
          NnError.argError (opName, "pctStart must be in (0.0, 1.0)")
        else if divFactor <= 0.0 orelse finalDivFactor <= 0.0 then
          NnError.argError (opName, "divFactor and finalDivFactor must be positive")
        else ()
      val initLr = maxLr / divFactor
      val minLr = initLr / finalDivFactor
      val upSteps = Int.max (1, Real.floor (pctStart * Real.fromInt totalSteps))
      val downSteps = Int.max (1, totalSteps - upSteps)
      fun cosInterp (lo, hi, t) =
        lo + 0.5 * (hi - lo) * (1.0 + Math.cos (Math.pi * (1.0 - t)))
    in
      fn step =>
        let val s = Int.min (totalSteps, Int.max (0, step))
        in
          if s <= upSteps then
            let val t = Real.fromInt s / Real.fromInt upSteps
            in cosInterp (initLr, maxLr, t) end
          else
            let val t = Real.fromInt (s - upSteps) / Real.fromInt downSteps
            in cosInterp (maxLr, minLr, t) end
        end
    end

  fun plateauInit {mode : plateau_mode, factor : real, patience : int,
                   threshold : real, minLr : real, initLr : real} : plateau_state =
    let
      val opName = "NnSched.plateauInit"
      val () = checkFinite (opName, "factor", factor)
      val () = checkFinite (opName, "threshold", threshold)
      val () = checkFinite (opName, "minLr", minLr)
      val () = checkFinite (opName, "initLr", initLr)
      val () =
        if factor <= 0.0 orelse factor >= 1.0 then
          NnError.argError (opName, "factor must be in (0.0, 1.0)")
        else if patience < 0 then
          NnError.argError (opName, "patience must be >= 0")
        else if threshold < 0.0 orelse minLr < 0.0 orelse initLr < 0.0 then
          NnError.argError (opName, "threshold, minLr, and initLr must be >= 0")
        else ()
    in
      {
        mode = mode,
        factor = factor,
        patience = patience,
        threshold = threshold,
        minLr = minLr,
        lr = initLr,
        best = NONE,
        badEpochs = 0
      }
    end

  fun isBetter (mode : plateau_mode, threshold : real, metric : real, best : real) : bool =
    case mode of
      PlateauMin => metric < best - threshold
    | PlateauMax => metric > best + threshold

  fun plateauStep (metric : real)
      (st as {mode, factor, patience, threshold, minLr, lr, best, badEpochs} : plateau_state)
    : plateau_state =
    if not (Real.isFinite metric) then st
    else
      case best of
        NONE =>
          {mode = mode, factor = factor, patience = patience, threshold = threshold,
           minLr = minLr, lr = lr, best = SOME metric, badEpochs = 0}
      | SOME b =>
          if isBetter (mode, threshold, metric, b) then
            {mode = mode, factor = factor, patience = patience, threshold = threshold,
             minLr = minLr, lr = lr, best = SOME metric, badEpochs = 0}
          else
            let val nextBad = badEpochs + 1
            in
              if nextBad > patience then
                let val nextLr = Real.max (minLr, lr * factor)
                in
                  {mode = mode, factor = factor, patience = patience, threshold = threshold,
                   minLr = minLr, lr = nextLr, best = SOME b, badEpochs = 0}
                end
              else
                {mode = mode, factor = factor, patience = patience, threshold = threshold,
                 minLr = minLr, lr = lr, best = SOME b, badEpochs = nextBad}
            end

  fun plateauLr ({lr, ...} : plateau_state) : real = lr
end
