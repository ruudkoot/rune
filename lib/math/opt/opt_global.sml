(* Global optimization solvers: Huyer-Neumaier Multi-Level Coordinate Search
   (`mcs`, `e05jb`), Particle Swarm Optimization (`pso`, `e05sa`/`e05sb`),
   QMC Multi-Start Constrained Local Optimization (`multiStart`, `e05uc`),
   Differential Evolution (`DE/best/1/bin`, `DE/rand/1/bin`, `JADE`),
   Dual Annealing (Tsallis GSA + local polish), and standalone Matern-5/2 GP
   Bayesian Optimization (`EI`/`UCB` over `Qmc`).

   Implements: OPT_GLOBAL *)
structure OptGlobal :> OPT_GLOBAL =
struct
  structure E = OptError
  structure L = OptLimits
  structure C = OptCommon

  datatype status = datatype OptLp.status
  datatype sense = datatype OptLp.sense

  datatype de_strategy =
      DeBest1Bin
    | DeRand1Bin
    | Jade

  datatype acquisition =
      ExpectedImprovement of real
    | UpperConfidenceBound of real

  datatype design =
      SobolDesign
    | LhsDesign

  type box_problem = {
    sense : sense,
    lower : RealVector.vector,
    upper : RealVector.vector,
    evalObj : RealVector.vector -> real,
    evalCon : (RealVector.vector -> RealVector.vector) option,
    conLower : RealVector.vector option,
    conUpper : RealVector.vector option
  }

  type solution = {
    status : status,
    objVal : real,
    x : RealVector.vector,
    primalRes : real,
    funcEvals : int,
    iterations : int,
    rng : Random.gen option
  }

  type multistart_solution = {
    best : OptNlp.solution,
    localOptima : OptNlp.solution list,
    startsTried : int,
    totalFuncEvals : int
  }

  type mcs_options = {
    maxLevels : int,
    maxFuncEvals : int,
    localPolish : bool,
    tol : real,
    limits : OptLimits.t
  }

  type pso_options = {
    swarmSize : int,
    maxIter : int,
    maxFuncEvals : int,
    useConstriction : bool,
    wMax : real,
    wMin : real,
    c1 : real,
    c2 : real,
    polish : bool,
    tol : real,
    rng : Random.gen,
    limits : OptLimits.t
  }

  type multistart_options = {
    numSample : int,
    numStarts : int,
    design : design,
    clusterRadius : real,
    nlpOptions : OptNlp.options,
    rng : Random.gen,
    limits : OptLimits.t
  }

  type de_options = {
    strategy : de_strategy,
    popSize : int,
    maxIter : int,
    maxFuncEvals : int,
    fWeight : real,
    cr : real,
    polish : bool,
    tol : real,
    rng : Random.gen,
    limits : OptLimits.t
  }

  type da_options = {
    maxIter : int,
    maxFuncEvals : int,
    initialTemp : real,
    visit : real,
    accept : real,
    restartTempRatio : real,
    polish : bool,
    rng : Random.gen,
    limits : OptLimits.t
  }

  type bo_options = {
    nInit : int,
    maxIter : int,
    nCandidates : int,
    design : design,
    acquisition : acquisition,
    noiseVar : real,
    polish : bool,
    rng : Random.gen,
    limits : OptLimits.t
  }

  val defaultMcsOptions : mcs_options = {
    maxLevels = 8,
    maxFuncEvals = 4000,
    localPolish = true,
    tol = 1.0e~7,
    limits = L.default
  }

  fun defaultPsoOptions (rng : Random.gen) : pso_options = {
    swarmSize = 32,
    maxIter = 200,
    maxFuncEvals = 8000,
    useConstriction = true,
    wMax = 0.9,
    wMin = 0.4,
    c1 = 2.05,
    c2 = 2.05,
    polish = true,
    tol = 1.0e~7,
    rng = rng,
    limits = L.default
  }

  fun defaultMultiStartOptions (rng : Random.gen) : multistart_options = {
    numSample = 48,
    numStarts = 8,
    design = SobolDesign,
    clusterRadius = 0.15,
    nlpOptions = {
      method = OptNlp.Sqp,
      hessianMode = OptNlp.Lbfgs,
      tolFeas = 1.0e~7,
      tolOpt = 1.0e~7,
      tolComp = 1.0e~7,
      maxIter = 200,
      maxFuncEvals = 4000,
      initMu = 0.1,
      initTrustRadius = 1.0,
      limits = L.default
    },
    rng = rng,
    limits = L.default
  }

  fun defaultDeOptions (rng : Random.gen) : de_options = {
    strategy = Jade,
    popSize = 30,
    maxIter = 250,
    maxFuncEvals = 10000,
    fWeight = 0.5,
    cr = 0.8,
    polish = true,
    tol = 1.0e~7,
    rng = rng,
    limits = L.default
  }

  fun defaultDaOptions (rng : Random.gen) : da_options = {
    maxIter = 300,
    maxFuncEvals = 10000,
    initialTemp = 5230.0,
    visit = 2.62,
    accept = ~5.0,
    restartTempRatio = 2.0e~5,
    polish = true,
    rng = rng,
    limits = L.default
  }

  fun defaultBoOptions (rng : Random.gen) : bo_options = {
    nInit = 12,
    maxIter = 35,
    nCandidates = 256,
    design = SobolDesign,
    acquisition = ExpectedImprovement 0.01,
    noiseVar = 1.0e~6,
    polish = true,
    rng = rng,
    limits = L.default
  }

  (* ================================================================
     Shared Box Validation, Sampling & Polish Helpers
     ================================================================ *)

  fun validateBoxProb (lim : L.t, prob : box_problem) : int =
    let
      val () = L.validate lim
      val n = RealVector.length (#lower prob)
      val () =
        if n <= 0 then E.fail (E.InvalidModel, "global optimization requires n >= 1 finite box dimensions")
        else if n > #maxVars lim then E.fail (E.LimitExceeded, "n exceeds OptLimits.maxVars")
        else if RealVector.length (#upper prob) <> n then E.fail (E.ShapeMismatch, "lower and upper lengths must match")
        else (C.checkFiniteVec ("lower", #lower prob); C.checkFiniteVec ("upper", #upper prob))
      val () =
        let
          fun chk j =
            if j >= n then ()
            else if RealVector.sub (#lower prob, j) > RealVector.sub (#upper prob, j) then
              E.fail (E.InvalidModel, "box lower bound exceeds upper bound at index " ^ Int.toString j)
            else chk (j + 1)
        in chk 0 end
      val () =
        case (#evalCon prob, #conLower prob, #conUpper prob) of
          (NONE, NONE, NONE) => ()
        | (SOME _, SOME cl, SOME cu) =>
            let val m = RealVector.length cl
            in C.checkBoundVecs ("con", cl, cu, m) end
        | _ => E.fail (E.InvalidModel, "evalCon, conLower, and conUpper must all be SOME or all NONE")
    in n end

  fun scaleUnitToBox (lo : RealVector.vector, hi : RealVector.vector, u : RealVector.vector) : RealVector.vector =
    RealVector.tabulate (RealVector.length lo, fn j =>
      let val lj = RealVector.sub (lo, j)
          val uj = RealVector.sub (hi, j)
      in lj + RealVector.sub (u, j) * (uj - lj) end)

  fun clampToBox (lo : RealVector.vector, hi : RealVector.vector, x : RealVector.vector) : RealVector.vector =
    RealVector.tabulate (RealVector.length lo, fn j =>
      C.clamp (RealVector.sub (lo, j), RealVector.sub (hi, j), RealVector.sub (x, j)))

  fun sampleQmcBox (des : design, lo : RealVector.vector, hi : RealVector.vector,
                    k : int, rng : Random.gen) : RealVector.vector vector * Random.gen =
    let
      val n = RealVector.length lo
    in
      case des of
        SobolDesign =>
          let
            val (g1, g2) = Random.split rng
            val st = Qmc.init {sequence = Qmc.Sobol, dim = n, scrambling = Qmc.DigitalShift g1, skip = 1}
            val (us, _) = Qmc.take (k, st)
          in (Vector.map (fn u => scaleUnitToBox (lo, hi, u)) us, g2) end
      | LhsDesign =>
          let
            val (us, g2) = Qmc.latinHypercube {dim = n, n = k, centered = false, rng = rng}
          in (Vector.map (fn u => scaleUnitToBox (lo, hi, u)) us, g2) end
    end

  fun evalWithCon (prob : box_problem, sign : real, evalCount : int ref, x : RealVector.vector) : real * real =
    let
      val () = evalCount := !evalCount + 1
      val f = sign * (#evalObj prob x)
      val () = C.checkFinite ("evalObj", f)
      val viol =
        case (#evalCon prob, #conLower prob, #conUpper prob) of
          (SOME cf, SOME cl, SOME cu) =>
            let
              val c = cf x
              val m = RealVector.length cl
              val () =
                if RealVector.length c <> m then E.fail (E.ShapeMismatch, "evalCon length mismatch")
                else C.checkFiniteVec ("evalCon", c)
              fun go (i, acc) =
                if i >= m then acc
                else
                  let
                    val ci = RealVector.sub (c, i)
                    val lo = RealVector.sub (cl, i)
                    val hi = RealVector.sub (cu, i)
                    val v1 = if Real.isFinite lo then Real.max (0.0, lo - ci) else 0.0
                    val v2 = if Real.isFinite hi then Real.max (0.0, ci - hi) else 0.0
                  in go (i + 1, Real.max (acc, Real.max (v1, v2))) end
            in go (0, 0.0) end
        | _ => 0.0
    in (f, viol) end

  (* Deb's feasibility comparison: returns true iff (fA, vA) is strictly better than (fB, vB) *)
  fun isBetter (fA : real, vA : real, fB : real, vB : real) : bool =
    let val tol = 1.0e~7
    in
      if vA <= tol andalso vB <= tol then fA < fB
      else if vA <= tol then true
      else if vB <= tol then false
      else if vA < vB - 1.0e~12 then true
      else if vB < vA - 1.0e~12 then false
      else fA < fB
    end

  (* Local BOBYQA polish respecting remaining evaluation budget *)
  fun localPolishBox (prob : box_problem, sign : real, xStart : RealVector.vector,
                      evalCount : int ref, maxEvals : int, tol : real, lim : L.t)
      : RealVector.vector * real =
    let
      val rem = maxEvals - !evalCount
    in
      if rem < 2 * RealVector.length xStart + 10 orelse isSome (#evalCon prob) then
        (xStart, sign * (#evalObj prob xStart))
      else
        let
          val n = RealVector.length xStart
          val avgSpan =
            let fun s (j, a) = if j >= n then a / Real.fromInt n
                               else s (j + 1, a + (RealVector.sub (#upper prob, j) - RealVector.sub (#lower prob, j)))
            in s (0, 0.0) end
          val rBeg = Real.max (tol * 10.0, Real.min (0.2, 0.05 * avgSpan))
          val res = OptDfo.bobyqa {
            rhoBeg = rBeg,
            rhoEnd = Real.min (tol, rBeg * 0.5),
            numInterp = NONE,
            maxFuncEvals = Int.min (rem, 1500),
            limits = lim
          } {
            sense = Minimize,
            x0 = xStart,
            colLower = #lower prob,
            colUpper = #upper prob,
            evalObj = fn x => (evalCount := !evalCount + 1; sign * (#evalObj prob x))
          }
        in (#x res, #objVal res) end
        handle _ => (xStart, sign * (#evalObj prob xStart))
    end

  (* Box-Muller Gaussian draw from Random.gen *)
  fun randNormal (rng : Random.gen) : real * Random.gen =
    let
      val (u1Raw, g1) = Random.real rng
      val (u2, g2) = Random.real g1
      val u1 = Real.max (1.0e~15, u1Raw)
      val z = Math.sqrt (~2.0 * Math.ln u1) * Math.cos (2.0 * Math.pi * u2)
    in (z, g2) end

  (* ================================================================
     1. Multi-Level Coordinate Search (`mcs`, `e05jb`, Huyer-Neumaier)
     ================================================================ *)

  fun mcs (opts : mcs_options) (prob : box_problem) : solution =
    let
      val n = validateBoxProb (#limits opts, prob)
      val () =
        if #maxLevels opts < 3 then E.fail (E.InvalidConfig, "mcs maxLevels must be >= 3")
        else if #maxFuncEvals opts <= 0 then E.fail (E.InvalidConfig, "mcs maxFuncEvals must be positive")
        else if not (Real.isFinite (#tol opts)) orelse #tol opts <= 0.0 then E.fail (E.InvalidConfig, "mcs tol must be positive")
        else ()
      val sign = case #sense prob of Minimize => 1.0 | Maximize => ~1.0
      val evalCount = ref 0
      val maxEvals = Int.min (#maxFuncEvals opts, #maxFuncEvals (#limits opts))
      val sMax = #maxLevels opts
      val phi = 0.5 * (Math.sqrt 5.0 - 1.0) (* golden ratio ~ 0.6180339887 *)

      val bestX = ref (scaleUnitToBox (#lower prob, #upper prob, RealVector.tabulate (n, fn _ => 0.5)))
      val bestF = ref Real.posInf
      val bestV = ref Real.posInf

      fun evalPt (x : RealVector.vector) : real =
        let
          val (f, v) = evalWithCon (prob, sign, evalCount, x)
          val pen = f + 1.0e6 * v
          val () =
            if isBetter (f, v, !bestF, !bestV) then (bestX := x; bestF := f; bestV := v)
            else ()
        in pen end

      (* A box in MCS: base point x, box corner [lo, hi], value f(x), level s, split counts per coord *)
      type mcs_box = {
        lo : RealVector.vector,
        hi : RealVector.vector,
        x : RealVector.vector,
        fx : real,
        level : int,
        splits : int vector
      }

      val buckets : mcs_box list array = Array.array (sMax + 1, [])
      val polishedBasins = ref ([] : RealVector.vector list)

      fun pushBox (b : mcs_box) : unit =
        let val lv = Int.min (sMax, #level b)
        in Array.update (buckets, lv, b :: Array.sub (buckets, lv)) end

      (* Pop best (lowest fx) box from level lv *)
      fun popBestAtLevel (lv : int) : mcs_box option =
        case Array.sub (buckets, lv) of
          [] => NONE
        | b0 :: rest =>
            let
              fun scan ([], best, others) = (best, others)
                | scan (b :: bs, best, others) =
                    if #fx b < #fx best then scan (bs, b, best :: others)
                    else scan (bs, best, b :: others)
              val (best, rem) = scan (rest, b0, [])
            in
              Array.update (buckets, lv, rem);
              SOME best
            end

      (* Initialization sweep: start from root box midpoint and split sequentially along coordinates *)
      val xMid0 = scaleUnitToBox (#lower prob, #upper prob, RealVector.tabulate (n, fn _ => 0.5))
      val fMid0 = evalPt xMid0
      val rootBox : mcs_box = {
        lo = #lower prob, hi = #upper prob, x = xMid0, fx = fMid0,
        level = 1, splits = Vector.tabulate (n, fn _ => 0)
      }
      val () = pushBox rootBox

      (* Split box `b` along coordinate `j` using golden-ratio 3-point quadratic probe *)
      fun splitBox (b : mcs_box) : unit =
        let
          (* Choose coordinate with fewest splits (ties broken by widest interval) *)
          val jSplit =
            let
              fun pick (j, bJ, bSp, bSpan) =
                if j >= n then bJ
                else
                  let
                    val sp = Vector.sub (#splits b, j)
                    val span = RealVector.sub (#hi b, j) - RealVector.sub (#lo b, j)
                  in
                    if span > 1.0e~12 andalso (sp < bSp orelse (sp = bSp andalso span > bSpan)) then
                      pick (j + 1, j, sp, span)
                    else pick (j + 1, bJ, bSp, bSpan)
                  end
            in pick (0, 0, 1000000, ~1.0) end
          val loJ = RealVector.sub (#lo b, jSplit)
          val hiJ = RealVector.sub (#hi b, jSplit)
          val xJ = RealVector.sub (#x b, jSplit)
          val span = hiJ - loJ
        in
          if span <= 1.0e~12 orelse !evalCount + 2 > maxEvals then ()
          else
            let
              (* Two symmetric/golden probe points inside [loJ, hiJ] *)
              val p1 = loJ + (1.0 - phi) * span
              val p2 = loJ + phi * span
              (* Pick probe away from xJ if xJ is close to one of them *)
              val (z1, z2) =
                if Real.abs (xJ - p1) < 0.05 * span then (loJ + 0.15 * span, p2)
                else if Real.abs (xJ - p2) < 0.05 * span then (p1, hiJ - 0.15 * span)
                else (p1, p2)
              fun ptAt v = RealVector.tabulate (n, fn i => if i = jSplit then v else RealVector.sub (#x b, i))
              val x1 = ptAt z1
              val x2 = ptAt z2
              val f1 = evalPt x1
              val f2 = evalPt x2
              (* Order three coordinates (zA < zB < zC) with their points/values *)
              val rawPts = [(xJ, #x b, #fx b), (z1, x1, f1), (z2, x2, f2)]
              val sorted = ListSort.sort (fn ((a, _, _), (c, _, _)) => Real.compare (a, c)) rawPts
              val (za, xa, fa) = List.nth (sorted, 0)
              val (zb, xb, fb) = List.nth (sorted, 1)
              val (zc, xc, fc) = List.nth (sorted, 2)
              (* Golden split boundaries between consecutive points *)
              val split1 = if fa <= fb then za + phi * (zb - za) else zb - phi * (zb - za)
              val split2 = if fb <= fc then zb + phi * (zc - zb) else zc - phi * (zc - zb)
              val splits' = Vector.tabulate (n, fn i => if i = jSplit then Vector.sub (#splits b, i) + 1 else Vector.sub (#splits b, i))
              fun mkChild (cLoJ, cHiJ, cx, cfx, isBest) : mcs_box = {
                lo = RealVector.tabulate (n, fn i => if i = jSplit then cLoJ else RealVector.sub (#lo b, i)),
                hi = RealVector.tabulate (n, fn i => if i = jSplit then cHiJ else RealVector.sub (#hi b, i)),
                x = cx, fx = cfx,
                level = Int.min (sMax, #level b + (if isBest then 1 else 2)),
                splits = splits'
              }
              val fMin3 = Real.min (fa, Real.min (fb, fc))
            in
              pushBox (mkChild (loJ, split1, xa, fa, Real.<= (fa, fMin3 + 1.0e~12)));
              pushBox (mkChild (split1, split2, xb, fb, Real.<= (fb, fMin3 + 1.0e~12)));
              pushBox (mkChild (split2, hiJ, xc, fc, Real.<= (fc, fMin3 + 1.0e~12)))
            end
        end

      fun farFromBasins (x : RealVector.vector) : bool =
        let
          val boxDiag = C.norm2 (RealVector.tabulate (n, fn j => RealVector.sub (#upper prob, j) - RealVector.sub (#lower prob, j)))
          val thresh = 0.03 * Real.max (1.0, boxDiag)
          fun chk [] = true
            | chk (b :: bs) =
                let val d = C.norm2 (RealVector.tabulate (n, fn j => RealVector.sub (x, j) - RealVector.sub (b, j)))
                in if d < thresh then false else chk bs end
        in chk (!polishedBasins) end

      (* Main MCS sweeps *)
      fun sweepLoop (sweeps : int) : int =
        if !evalCount >= maxEvals orelse sweeps >= 400 then sweeps
        else
          let
            val didWork = ref false
            fun levelSweep lv =
              if lv >= sMax orelse !evalCount >= maxEvals then ()
              else
                (case popBestAtLevel lv of
                   NONE => levelSweep (lv + 1)
                 | SOME b =>
                     (didWork := true;
                      splitBox b;
                      levelSweep (lv + 1)))
            val () = levelSweep 1
            (* Check deepest level sMax for local polish *)
            val () =
              if #localPolish opts andalso !evalCount < maxEvals then
                case popBestAtLevel sMax of
                  NONE => ()
                | SOME bDeep =>
                    if farFromBasins (#x bDeep) then
                      let
                        val (xp, fp) = localPolishBox (prob, sign, #x bDeep, evalCount, maxEvals, #tol opts, #limits opts)
                        val () = polishedBasins := xp :: !polishedBasins
                      in
                        if isBetter (fp, 0.0, !bestF, !bestV) then (bestX := xp; bestF := fp; bestV := 0.0) else ()
                      end
                    else ()
              else ()
          in
            if not (!didWork) then sweeps else sweepLoop (sweeps + 1)
          end

      val sweepsDone = sweepLoop 0
      (* Final polish from global best *)
      val () =
        if #localPolish opts andalso !evalCount < maxEvals then
          let val (xp, fp) = localPolishBox (prob, sign, !bestX, evalCount, maxEvals, #tol opts, #limits opts)
          in if isBetter (fp, 0.0, !bestF, !bestV) then (bestX := xp; bestF := fp; bestV := 0.0) else () end
        else ()
    in
      {status = if !evalCount >= maxEvals then MaxEvals else Optimal,
       objVal = sign * (!bestF), x = !bestX, primalRes = !bestV,
       funcEvals = !evalCount, iterations = sweepsDone, rng = NONE}
    end

  (* ================================================================
     2. Particle Swarm Optimization (`pso`, `e05sa`/`e05sb`)
     ================================================================ *)

  fun pso (opts : pso_options) (prob : box_problem) : solution =
    let
      val n = validateBoxProb (#limits opts, prob)
      val () =
        if #swarmSize opts < 4 then E.fail (E.InvalidConfig, "pso swarmSize must be >= 4")
        else if #maxIter opts <= 0 then E.fail (E.InvalidConfig, "pso maxIter must be positive")
        else if #maxFuncEvals opts <= 0 then E.fail (E.InvalidConfig, "pso maxFuncEvals must be positive")
        else if #c1 opts <= 0.0 orelse #c2 opts <= 0.0 then E.fail (E.InvalidConfig, "pso c1, c2 must be positive")
        else ()
      val sign = case #sense prob of Minimize => 1.0 | Maximize => ~1.0
      val evalCount = ref 0
      val maxEvals = Int.min (#maxFuncEvals opts, #maxFuncEvals (#limits opts))
      val maxIters = Int.min (#maxIter opts, #maxIter (#limits opts))
      val pop = #swarmSize opts
      val lo = #lower prob
      val hi = #upper prob
      val span = RealVector.tabulate (n, fn j => RealVector.sub (hi, j) - RealVector.sub (lo, j))

      val (initPosVec, rng0) = sampleQmcBox (LhsDesign, lo, hi, pop, #rng opts)
      val rngRef = ref rng0
      fun nextU () = let val (u, g) = Random.real (!rngRef) in rngRef := g; u end

      val pos = Array.tabulate (pop, fn i => Vector.sub (initPosVec, i))
      val vel = Array.tabulate (pop, fn _ =>
        RealVector.tabulate (n, fn j => (2.0 * nextU () - 1.0) * 0.2 * RealVector.sub (span, j)))
      val pBestX = Array.tabulate (pop, fn i => Array.sub (pos, i))
      val pBestF = RealArray.array (pop, Real.posInf)
      val pBestV = RealArray.array (pop, Real.posInf)

      val gBestX = ref (Array.sub (pos, 0))
      val gBestF = ref Real.posInf
      val gBestV = ref Real.posInf

      val () =
        let
          fun initEval i =
            if i >= pop orelse !evalCount >= maxEvals then ()
            else
              let
                val xi = Array.sub (pos, i)
                val (fi, vi) = evalWithCon (prob, sign, evalCount, xi)
              in
                RealArray.update (pBestF, i, fi);
                RealArray.update (pBestV, i, vi);
                if isBetter (fi, vi, !gBestF, !gBestV) then (gBestX := xi; gBestF := fi; gBestV := vi) else ();
                initEval (i + 1)
              end
        in initEval 0 end

      val phi = #c1 opts + #c2 opts
      val chi =
        if #useConstriction opts andalso phi > 4.0 then
          2.0 / Real.abs (2.0 - phi - Math.sqrt (phi * phi - 4.0 * phi))
        else 1.0

      fun genLoop (gen : int, stall : int) : status * int =
        if gen >= maxIters then (MaxIter, gen)
        else if !evalCount >= maxEvals then (MaxEvals, gen)
        else if stall >= 35 then (Optimal, gen)
        else
          let
            val tFrac = Real.fromInt gen / Real.fromInt (Int.max (1, maxIters - 1))
            val wInert = #wMax opts - tFrac * (#wMax opts - #wMin opts)
            val prevBestF = !gBestF
            val prevBestV = !gBestV
            val gbx = !gBestX

            fun updParticle i =
              if i >= pop orelse !evalCount >= maxEvals then ()
              else
                let
                  val xi = Array.sub (pos, i)
                  val vi = Array.sub (vel, i)
                  val pbi = Array.sub (pBestX, i)
                  val vNew = RealVector.tabulate (n, fn j =>
                    let
                      val r1 = nextU ()
                      val r2 = nextU ()
                      val xj = RealVector.sub (xi, j)
                      val vj = RealVector.sub (vi, j)
                      val cog = #c1 opts * r1 * (RealVector.sub (pbi, j) - xj)
                      val soc = #c2 opts * r2 * (RealVector.sub (gbx, j) - xj)
                      val raw = if #useConstriction opts then chi * (vj + cog + soc) else wInert * vj + cog + soc
                      val vLim = 0.5 * RealVector.sub (span, j)
                    in C.clamp (~vLim, vLim, raw) end)
                  val xNew = clampToBox (lo, hi, RealVector.tabulate (n, fn j =>
                    RealVector.sub (xi, j) + RealVector.sub (vNew, j)))
                  val (fNew, vViol) = evalWithCon (prob, sign, evalCount, xNew)
                in
                  Array.update (vel, i, vNew);
                  Array.update (pos, i, xNew);
                  if isBetter (fNew, vViol, RealArray.sub (pBestF, i), RealArray.sub (pBestV, i)) then
                    (Array.update (pBestX, i, xNew);
                     RealArray.update (pBestF, i, fNew);
                     RealArray.update (pBestV, i, vViol))
                  else ();
                  if isBetter (fNew, vViol, !gBestF, !gBestV) then
                    (gBestX := xNew; gBestF := fNew; gBestV := vViol)
                  else ();
                  updParticle (i + 1)
                end
            val () = updParticle 0
            val improved =
              Real.abs (prevBestF - !gBestF) > #tol opts * Real.max (1.0, Real.abs prevBestF)
              orelse Real.abs (prevBestV - !gBestV) > 1.0e~8
          in
            genLoop (gen + 1, if improved then 0 else stall + 1)
          end

      val (st0, iters) = genLoop (0, 0)
      val () =
        if #polish opts andalso !evalCount < maxEvals then
          let val (xp, fp) = localPolishBox (prob, sign, !gBestX, evalCount, maxEvals, #tol opts, #limits opts)
          in if isBetter (fp, 0.0, !gBestF, !gBestV) then (gBestX := xp; gBestF := fp; gBestV := 0.0) else () end
        else ()
    in
      {status = st0, objVal = sign * (!gBestF), x = !gBestX, primalRes = !gBestV,
       funcEvals = !evalCount, iterations = iters, rng = SOME (!rngRef)}
    end

  (* ================================================================
     3. Multi-Start Constrained Local Optimization (`multiStart`, `e05uc`)
     ================================================================ *)

  fun multiStart (opts : multistart_options) (prob : OptNlp.problem) : multistart_solution =
    let
      val () = L.validate (#limits opts)
      val n = #n prob
      val () =
        if n <= 0 then E.fail (E.InvalidModel, "multiStart requires n >= 1")
        else if #numSample opts < 1 orelse #numStarts opts < 1 then
          E.fail (E.InvalidConfig, "numSample and numStarts must be >= 1")
        else if #clusterRadius opts <= 0.0 orelse #clusterRadius opts >= 1.0 then
          E.fail (E.InvalidConfig, "clusterRadius must lie strictly in (0, 1)")
        else ()
      (* Build finite sampling box from prob bounds, falling back to x0 +/- 5 when unbounded *)
      val lo = RealVector.tabulate (n, fn j =>
        let val v = RealVector.sub (#colLower prob, j)
        in if Real.isFinite v then v else RealVector.sub (#x0 prob, j) - 5.0 end)
      val hi = RealVector.tabulate (n, fn j =>
        let val v = RealVector.sub (#colUpper prob, j)
        in if Real.isFinite v then v else RealVector.sub (#x0 prob, j) + 5.0 end)
      val boxDiag = Real.max (1.0, C.norm2 (RealVector.tabulate (n, fn j => RealVector.sub (hi, j) - RealVector.sub (lo, j))))
      val sign = case #sense prob of Minimize => 1.0 | Maximize => ~1.0
      val sampleEvals = ref 0

      val (ptsVec, _) = sampleQmcBox (#design opts, lo, hi, #numSample opts, #rng opts)
      val allPts = #x0 prob :: Vector.foldr (op ::) [] ptsVec

      (* Score each sampled point by objective + constraint penalty *)
      fun scorePt x =
        let
          val () = sampleEvals := !sampleEvals + 1
          val f = sign * (#evalObj prob x)
          val viol =
            case #evalCon prob of
              NONE => 0.0
            | SOME cf =>
                let
                  val c = cf x
                  val m = #m prob
                  fun go (i, a) =
                    if i >= m then a
                    else
                      let val ci = RealVector.sub (c, i)
                          val l = RealVector.sub (#conLower prob, i)
                          val u = RealVector.sub (#conUpper prob, i)
                          val v1 = if Real.isFinite l then Real.max (0.0, l - ci) else 0.0
                          val v2 = if Real.isFinite u then Real.max (0.0, ci - u) else 0.0
                      in go (i + 1, a + v1 + v2) end
                in go (0, 0.0) end
        in (x, f + 100.0 * viol) end
        handle _ => (x, Real.posInf)

      val scored = ListSort.sort (fn ((_, a), (_, b)) => Real.compare (a, b)) (List.map scorePt allPts)

      (* Select diverse starting points separated by clusterRadius * boxDiag *)
      val sepDist = #clusterRadius opts * boxDiag
      fun selectStarts ([], acc) = List.rev acc
        | selectStarts ((x, _) :: rest, acc) =
            if List.length acc >= #numStarts opts then List.rev acc
            else
              let
                fun tooClose [] = false
                  | tooClose (y :: ys) =
                      let val d = C.norm2 (RealVector.tabulate (n, fn j => RealVector.sub (x, j) - RealVector.sub (y, j)))
                      in if d < sepDist then true else tooClose ys end
              in
                if tooClose acc then selectStarts (rest, acc)
                else selectStarts (rest, x :: acc)
              end
      val chosenStarts =
        case selectStarts (scored, []) of
          [] => [#x0 prob]
        | xs => xs

      fun runStart (xStart : RealVector.vector) : OptNlp.solution =
        OptNlp.solve (#nlpOptions opts) {
          sense = #sense prob, n = #n prob, m = #m prob, x0 = xStart,
          colLower = #colLower prob, colUpper = #colUpper prob,
          conLower = #conLower prob, conUpper = #conUpper prob,
          evalObj = #evalObj prob, evalGrad = #evalGrad prob,
          evalCon = #evalCon prob, evalJac = #evalJac prob,
          evalHessLag = #evalHessLag prob,
          linA = #linA prob, linLower = #linLower prob, linUpper = #linUpper prob
        }

      val sols = List.map runStart chosenStarts
      val totalEvals = List.foldl (fn (s, acc) => acc + #funcEvals s) (!sampleEvals) sols

      (* Deduplicate discovered local optima *)
      val dedupTol = 1.0e~3 * boxDiag
      fun dedup ([], acc) = List.rev acc
        | dedup (s :: ss, acc) =
            let
              fun exists [] = false
                | exists (a :: aa) =
                    let val d = C.norm2 (RealVector.tabulate (n, fn j => RealVector.sub (#x s, j) - RealVector.sub (#x a, j)))
                    in if d < dedupTol then true else exists aa end
            in if exists acc then dedup (ss, acc) else dedup (ss, s :: acc) end

      fun solBetter (a : OptNlp.solution, b : OptNlp.solution) : bool =
        isBetter (sign * #objVal a, #primalRes a, sign * #objVal b, #primalRes b)

      val sortedSols = ListSort.sort (fn (a, b) => if solBetter (a, b) then LESS else GREATER) sols
      val distinct = dedup (sortedSols, [])
      val bestSol = hd distinct
    in
      {best = bestSol, localOptima = distinct,
       startsTried = List.length chosenStarts, totalFuncEvals = totalEvals}
    end

  (* ================================================================
     4. Differential Evolution (`DE/best/1/bin`, `DE/rand/1/bin`, `JADE`)
     ================================================================ *)

  fun diffEvol (opts : de_options) (prob : box_problem) : solution =
    let
      val n = validateBoxProb (#limits opts, prob)
      val () =
        if #popSize opts < 6 then E.fail (E.InvalidConfig, "diffEvol popSize must be >= 6")
        else if #maxIter opts <= 0 then E.fail (E.InvalidConfig, "diffEvol maxIter must be positive")
        else if #maxFuncEvals opts <= 0 then E.fail (E.InvalidConfig, "diffEvol maxFuncEvals must be positive")
        else if #fWeight opts <= 0.0 orelse #fWeight opts > 2.0 then E.fail (E.InvalidConfig, "fWeight must be in (0, 2]")
        else if #cr opts < 0.0 orelse #cr opts > 1.0 then E.fail (E.InvalidConfig, "cr must be in [0, 1]")
        else ()
      val sign = case #sense prob of Minimize => 1.0 | Maximize => ~1.0
      val evalCount = ref 0
      val maxEvals = Int.min (#maxFuncEvals opts, #maxFuncEvals (#limits opts))
      val maxIters = Int.min (#maxIter opts, #maxIter (#limits opts))
      val np = #popSize opts
      val lo = #lower prob
      val hi = #upper prob

      val (initVec, rng0) = sampleQmcBox (LhsDesign, lo, hi, np, #rng opts)
      val rngRef = ref rng0
      fun nextU () = let val (u, g) = Random.real (!rngRef) in rngRef := g; u end
      fun nextInt (a, b) = let val (k, g) = Random.int (a, b) (!rngRef) in rngRef := g; k end
      fun nextGauss () = let val (z, g) = randNormal (!rngRef) in rngRef := g; z end
      fun nextCauchy (loc, scale) =
        let val u = C.clamp (1.0e~6, 1.0 - 1.0e~6, nextU ())
        in loc + scale * (Math.sin (Math.pi * (u - 0.5)) / Math.cos (Math.pi * (u - 0.5))) end

      val pop = Array.tabulate (np, fn i => Vector.sub (initVec, i))
      val popF = RealArray.array (np, Real.posInf)
      val popV = RealArray.array (np, Real.posInf)
      val archive = ref ([] : RealVector.vector list)

      val () =
        let
          fun initE i =
            if i >= np orelse !evalCount >= maxEvals then ()
            else
              let val (fi, vi) = evalWithCon (prob, sign, evalCount, Array.sub (pop, i))
              in RealArray.update (popF, i, fi); RealArray.update (popV, i, vi); initE (i + 1) end
        in initE 0 end

      fun bestIdx () : int =
        let
          fun go (i, b) =
            if i >= np then b
            else if isBetter (RealArray.sub (popF, i), RealArray.sub (popV, i),
                              RealArray.sub (popF, b), RealArray.sub (popV, b)) then go (i + 1, i)
            else go (i + 1, b)
        in go (1, 0) end

      fun pickDistinct (avoid : int list) : int =
        let
          fun go tries =
            let val k = nextInt (0, np - 1)
            in if List.exists (fn a => a = k) avoid andalso tries < 50 then go (tries + 1) else k end
        in go 0 end

      val muF = ref (#fWeight opts)
      val muCr = ref (#cr opts)

      fun genLoop (gen : int) : status * int =
        if gen >= maxIters then (MaxIter, gen)
        else if !evalCount >= maxEvals then (MaxEvals, gen)
        else
          let
            val bIdx = bestIdx ()
            val fMin = RealArray.sub (popF, bIdx)
            val fMax =
              let fun go (i, mx) = if i >= np then mx else go (i + 1, Real.max (mx, RealArray.sub (popF, i)))
              in go (0, fMin) end
          in
            if gen > 10 andalso (fMax - fMin) <= #tol opts * Real.max (1.0, Real.abs fMin)
               andalso RealArray.sub (popV, bIdx) <= 1.0e~7 then
              (Optimal, gen)
            else
              let
                (* Rank indices for JADE p-best selection *)
                val ranked = ListSort.sort (fn (i, j) =>
                  if isBetter (RealArray.sub (popF, i), RealArray.sub (popV, i),
                               RealArray.sub (popF, j), RealArray.sub (popV, j)) then LESS else GREATER)
                  (List.tabulate (np, fn i => i))
                val pCount = Int.max (2, np div 5)
                val topP = Vector.fromList (List.take (ranked, pCount))
                val succF = ref ([] : real list)
                val succCr = ref ([] : real list)
                val archVec = Vector.fromList (!archive)
                val archLen = Vector.length archVec

                fun stepInd i =
                  if i >= np orelse !evalCount >= maxEvals then ()
                  else
                    let
                      val xi = Array.sub (pop, i)
                      val (fiW, cri) =
                        case #strategy opts of
                          Jade =>
                            let
                              fun drawF tries =
                                let val v = nextCauchy (!muF, 0.1)
                                in if v > 0.0 then Real.min (1.0, v) else if tries > 10 then 0.5 else drawF (tries + 1) end
                              val fSample = drawF 0
                              val crSample = C.clamp (0.0, 1.0, !muCr + 0.1 * nextGauss ())
                            in (fSample, crSample) end
                        | _ => (#fWeight opts, #cr opts)

                      val mutant =
                        case #strategy opts of
                          DeBest1Bin =>
                            let
                              val r1 = pickDistinct [i, bIdx]
                              val r2 = pickDistinct [i, bIdx, r1]
                              val xb = Array.sub (pop, bIdx)
                              val x1 = Array.sub (pop, r1)
                              val x2 = Array.sub (pop, r2)
                            in RealVector.tabulate (n, fn j =>
                                 RealVector.sub (xb, j) + fiW * (RealVector.sub (x1, j) - RealVector.sub (x2, j))) end
                        | DeRand1Bin =>
                            let
                              val r1 = pickDistinct [i]
                              val r2 = pickDistinct [i, r1]
                              val r3 = pickDistinct [i, r1, r2]
                              val x1 = Array.sub (pop, r1)
                              val x2 = Array.sub (pop, r2)
                              val x3 = Array.sub (pop, r3)
                            in RealVector.tabulate (n, fn j =>
                                 RealVector.sub (x1, j) + fiW * (RealVector.sub (x2, j) - RealVector.sub (x3, j))) end
                        | Jade =>
                            let
                              val pBestIdx = Vector.sub (topP, nextInt (0, pCount - 1))
                              val r1 = pickDistinct [i]
                              val xBestP = Array.sub (pop, pBestIdx)
                              val x1 = Array.sub (pop, r1)
                              val x2 =
                                let val idx = nextInt (0, np + archLen - 1)
                                in if idx < np then Array.sub (pop, if idx = i orelse idx = r1 then pickDistinct [i, r1] else idx)
                                   else Vector.sub (archVec, idx - np) end
                            in RealVector.tabulate (n, fn j =>
                                 RealVector.sub (xi, j)
                                 + fiW * (RealVector.sub (xBestP, j) - RealVector.sub (xi, j))
                                 + fiW * (RealVector.sub (x1, j) - RealVector.sub (x2, j))) end

                      val jRand = nextInt (0, n - 1)
                      val trial = RealVector.tabulate (n, fn j =>
                        let val v = if j = jRand orelse nextU () < cri then RealVector.sub (mutant, j) else RealVector.sub (xi, j)
                            val lj = RealVector.sub (lo, j)
                            val uj = RealVector.sub (hi, j)
                        in
                          (* Midpoint repair for out-of-bounds mutant *)
                          if v < lj then 0.5 * (lj + RealVector.sub (xi, j))
                          else if v > uj then 0.5 * (uj + RealVector.sub (xi, j))
                          else v
                        end)
                      val (fTr, vTr) = evalWithCon (prob, sign, evalCount, trial)
                    in
                      if isBetter (fTr, vTr, RealArray.sub (popF, i), RealArray.sub (popV, i)) then
                        (if #strategy opts = Jade then
                           (archive := xi :: (if List.length (!archive) >= np then List.take (!archive, np - 1) else !archive);
                            succF := fiW :: !succF;
                            succCr := cri :: !succCr)
                         else ();
                         Array.update (pop, i, trial);
                         RealArray.update (popF, i, fTr);
                         RealArray.update (popV, i, vTr))
                      else ();
                      stepInd (i + 1)
                    end
                val () = stepInd 0
                (* JADE parameter adaptation: Lehmer mean for muF, arithmetic mean for muCr *)
                val () =
                  if #strategy opts = Jade andalso not (List.null (!succF)) then
                    let
                      val sumF2 = List.foldl (fn (f, a) => a + f * f) 0.0 (!succF)
                      val sumF1 = List.foldl (fn (f, a) => a + f) 0.0 (!succF)
                      val lehmer = if sumF1 > 1.0e~12 then sumF2 / sumF1 else !muF
                      val meanCr = List.foldl (fn (c, a) => a + c) 0.0 (!succCr) / Real.fromInt (List.length (!succCr))
                    in
                      muF := 0.9 * (!muF) + 0.1 * lehmer;
                      muCr := 0.9 * (!muCr) + 0.1 * meanCr
                    end
                  else ()
              in genLoop (gen + 1) end
          end

      val (st0, iters) = genLoop 0
      val bFinal = bestIdx ()
      val bestX = ref (Array.sub (pop, bFinal))
      val bestF = ref (RealArray.sub (popF, bFinal))
      val bestV = ref (RealArray.sub (popV, bFinal))
      val () =
        if #polish opts andalso !evalCount < maxEvals then
          let val (xp, fp) = localPolishBox (prob, sign, !bestX, evalCount, maxEvals, #tol opts, #limits opts)
          in if isBetter (fp, 0.0, !bestF, !bestV) then (bestX := xp; bestF := fp; bestV := 0.0) else () end
        else ()
    in
      {status = st0, objVal = sign * (!bestF), x = !bestX, primalRes = !bestV,
       funcEvals = !evalCount, iterations = iters, rng = SOME (!rngRef)}
    end

  (* ================================================================
     5. Dual Annealing (Tsallis GSA + Local Polish)
     ================================================================ *)

  fun dualAnnealing (opts : da_options) (prob : box_problem) : solution =
    let
      val n = validateBoxProb (#limits opts, prob)
      val () =
        if #maxIter opts <= 0 then E.fail (E.InvalidConfig, "dualAnnealing maxIter must be positive")
        else if #maxFuncEvals opts <= 0 then E.fail (E.InvalidConfig, "dualAnnealing maxFuncEvals must be positive")
        else if #initialTemp opts <= 0.0 then E.fail (E.InvalidConfig, "initialTemp must be positive")
        else if #visit opts <= 1.0 orelse #visit opts >= 3.0 then E.fail (E.InvalidConfig, "visit q_v must lie in (1, 3)")
        else if #accept opts >= 1.0 then E.fail (E.InvalidConfig, "accept q_a must be < 1.0")
        else ()
      val sign = case #sense prob of Minimize => 1.0 | Maximize => ~1.0
      val evalCount = ref 0
      val maxEvals = Int.min (#maxFuncEvals opts, #maxFuncEvals (#limits opts))
      val maxIters = Int.min (#maxIter opts, #maxIter (#limits opts))
      val lo = #lower prob
      val hi = #upper prob
      val span = RealVector.tabulate (n, fn j => RealVector.sub (hi, j) - RealVector.sub (lo, j))
      val rngRef = ref (#rng opts)
      fun nextU () = let val (u, g) = Random.real (!rngRef) in rngRef := g; u end
      fun nextGauss () = let val (z, g) = randNormal (!rngRef) in rngRef := g; z end

      val qv = #visit opts
      val qa = #accept opts
      val t0 = #initialTemp opts
      val tqv1 = Math.pow (2.0, qv - 1.0) - 1.0
      val factor2 = Math.exp ((4.0 - qv) * Math.ln (qv - 1.0))
      val factor3 = Math.exp ((2.0 - qv) * Math.ln 2.0 / (qv - 1.0))
      val factor4p = Math.sqrt Math.pi * factor2 / (factor3 * (3.0 - qv))
      val factor5 = 1.0 / (qv - 1.0) - 0.5
      val d1 = 2.0 - factor5
      val factor6 = Math.pi * (1.0 - factor5) / Math.sin (Math.pi * (1.0 - factor5)) / Math.exp (Special.lgamma d1)

      (* Tsallis visiting jump sample *)
      fun sampleVisit (temp : real) : real =
        let
          val factor1 = Math.exp (Math.ln temp / (qv - 1.0))
          val sigmax = Math.exp (~(qv - 1.0) * Math.ln (factor6 / factor4p) / (3.0 - qv))
          val x = sigmax * nextGauss ()
          val y = nextGauss ()
          val denom = Math.exp ((qv - 1.0) * Math.ln (Real.max (1.0e~12, Real.abs y)) / (3.0 - qv))
        in (factor1 * x) / Real.max (1.0e~12, denom) end

      fun wrapCoord (j : int, v : real) : real =
        let
          val lj = RealVector.sub (lo, j)
          val sp = RealVector.sub (span, j)
        in
          if sp <= 0.0 then lj
          else
            let
              val offset = v - lj
              val k = Real.realFloor (offset / sp)
              val w = offset - k * sp
            in C.clamp (lj, RealVector.sub (hi, j), lj + w) end
        end

      val xInit = RealVector.tabulate (n, fn j => RealVector.sub (lo, j) + nextU () * RealVector.sub (span, j))
      val (fInit, vInit) = evalWithCon (prob, sign, evalCount, xInit)
      val curX = ref xInit
      val curF = ref fInit
      val curV = ref vInit
      val bestX = ref xInit
      val bestF = ref fInit
      val bestV = ref vInit

      fun acceptStep (fNew : real, vNew : real, tempA : real) : bool =
        if isBetter (fNew, vNew, !curF, !curV) then true
        else if vNew > !curV + 1.0e~7 then false
        else
          let
            val dE = fNew - !curF
            val arg = 1.0 + (qa - 1.0) * dE / Real.max (1.0e~12, tempA)
          in
            if arg <= 0.0 then false
            else
              let val p = Math.exp (Math.ln arg / (1.0 - qa))
              in nextU () < p end
          end

      fun saLoop (it : int, stepT : int) : int =
        if it >= maxIters orelse !evalCount >= maxEvals then it
        else
          let
            val s = Real.fromInt (stepT + 1)
            val temp = t0 * tqv1 / (Math.pow (1.0 + s, qv - 1.0) - 1.0)
            val tempRestart = temp < t0 * #restartTempRatio opts
            val (stepNext, tempUse) =
              if tempRestart then
                (curX := RealVector.tabulate (n, fn j => RealVector.sub (lo, j) + nextU () * RealVector.sub (span, j));
                 let val (fR, vR) = evalWithCon (prob, sign, evalCount, !curX)
                 in curF := fR; curV := vR end;
                 (0, t0))
              else (stepT + 1, temp)
            val tempA = tempUse / Real.fromInt (it + 1)
            val foundNewBest = ref false

            (* Visiting step across coordinates *)
            fun coordSweep j =
              if j >= n orelse !evalCount >= maxEvals then ()
              else
                let
                  val x0v = !curX
                  val dx = sampleVisit tempUse * RealVector.sub (span, j)
                  val xTry = RealVector.tabulate (n, fn i => if i = j then wrapCoord (j, RealVector.sub (x0v, j) + dx) else RealVector.sub (x0v, i))
                  val (fTry, vTry) = evalWithCon (prob, sign, evalCount, xTry)
                in
                  if acceptStep (fTry, vTry, tempA) then (curX := xTry; curF := fTry; curV := vTry) else ();
                  if isBetter (fTry, vTry, !bestF, !bestV) then
                    (bestX := xTry; bestF := fTry; bestV := vTry; foundNewBest := true)
                  else ();
                  coordSweep (j + 1)
                end
            val () = coordSweep 0

            (* Local polish whenever a new best is discovered (throttled) *)
            val () =
              if #polish opts andalso !foundNewBest andalso !evalCount < maxEvals andalso (it mod 5 = 0) then
                let val (xp, fp) = localPolishBox (prob, sign, !bestX, evalCount, maxEvals, 1.0e~6, #limits opts)
                in if isBetter (fp, 0.0, !bestF, !bestV) then (bestX := xp; bestF := fp; bestV := 0.0) else () end
              else ()
          in
            saLoop (it + 1, stepNext)
          end

      val iters = saLoop (0, 0)
      val () =
        if #polish opts andalso !evalCount < maxEvals then
          let val (xp, fp) = localPolishBox (prob, sign, !bestX, evalCount, maxEvals, 1.0e~8, #limits opts)
          in if isBetter (fp, 0.0, !bestF, !bestV) then (bestX := xp; bestF := fp; bestV := 0.0) else () end
        else ()
    in
      {status = if !evalCount >= maxEvals then MaxEvals else Optimal,
       objVal = sign * (!bestF), x = !bestX, primalRes = !bestV,
       funcEvals = !evalCount, iterations = iters, rng = SOME (!rngRef)}
    end

  (* ================================================================
     6. Standalone Gaussian Process Bayesian Optimization (`bayesOpt`)
        Matern-5/2 Kernel + EI / UCB over `Qmc`
     ================================================================ *)

  fun bayesOpt (opts : bo_options) (prob : box_problem) : solution =
    let
      val n = validateBoxProb (#limits opts, prob)
      val () =
        if #nInit opts < 2 then E.fail (E.InvalidConfig, "bayesOpt nInit must be >= 2")
        else if #maxIter opts < 1 then E.fail (E.InvalidConfig, "bayesOpt maxIter must be >= 1")
        else if #nCandidates opts < 32 then E.fail (E.InvalidConfig, "bayesOpt nCandidates must be >= 32")
        else if not (Real.isFinite (#noiseVar opts)) orelse #noiseVar opts <= 0.0 then
          E.fail (E.InvalidConfig, "bayesOpt noiseVar must be positive")
        else ()
      val sign = case #sense prob of Minimize => 1.0 | Maximize => ~1.0
      val evalCount = ref 0
      val maxEvals = #maxFuncEvals (#limits opts)
      val lo = #lower prob
      val hi = #upper prob
      val span = RealVector.tabulate (n, fn j => Real.max (1.0e~12, RealVector.sub (hi, j) - RealVector.sub (lo, j)))

      fun toUnit (x : RealVector.vector) : RealVector.vector =
        RealVector.tabulate (n, fn j => (RealVector.sub (x, j) - RealVector.sub (lo, j)) / RealVector.sub (span, j))

      val (initBox, rng1) = sampleQmcBox (#design opts, lo, hi, #nInit opts, #rng opts)
      val rngRef = ref rng1

      val maxObs = #nInit opts + #maxIter opts
      val xObs = Array.array (maxObs, Vector.sub (initBox, 0))
      val uObs = Array.array (maxObs, toUnit (Vector.sub (initBox, 0)))
      val yObs = RealArray.array (maxObs, 0.0)
      val vObs = RealArray.array (maxObs, 0.0)
      val nObsRef = ref 0
      val bestX = ref (Vector.sub (initBox, 0))
      val bestF = ref Real.posInf
      val bestV = ref Real.posInf

      fun addObservation (x : RealVector.vector) : unit =
        let
          val idx = !nObsRef
          val (f, v) = evalWithCon (prob, sign, evalCount, x)
          val yVal = f + 1.0e5 * v
        in
          Array.update (xObs, idx, x);
          Array.update (uObs, idx, toUnit x);
          RealArray.update (yObs, idx, yVal);
          RealArray.update (vObs, idx, v);
          nObsRef := idx + 1;
          if isBetter (f, v, !bestF, !bestV) then (bestX := x; bestF := f; bestV := v) else ()
        end

      val () = Vector.app addObservation initBox

      val sqrt5 = Math.sqrt 5.0
      val invSqrt2Pi = 1.0 / Math.sqrt (2.0 * Math.pi)
      val invSqrt2 = 1.0 / Math.sqrt 2.0

      fun stdNormPdf z = invSqrt2Pi * Math.exp (~0.5 * z * z)
      fun stdNormCdf z = 0.5 * Special.erfc (~z * invSqrt2)

      (* Matern-5/2 kernel on unit hypercube [0, 1]^n *)
      fun matern52 (ell : real, sig2 : real, u1 : RealVector.vector, u2 : RealVector.vector) : real =
        let
          fun sqDist (j, a) =
            if j >= n then a
            else let val d = (RealVector.sub (u1, j) - RealVector.sub (u2, j)) / ell in sqDist (j + 1, a + d * d) end
          val r = Math.sqrt (sqDist (0, 0.0))
          val s = sqrt5 * r
        in sig2 * (1.0 + s + (5.0 / 3.0) * r * r) * Math.exp (~s) end

      fun fitGp (k : int) : {ell : real, sig2 : real, yMean : real, yStd : real, lMat : Tensor.f64, alpha : RealVector.vector} option =
        let
          (* Normalize targets y *)
          val yMean =
            let fun s (i, a) = if i >= k then a / Real.fromInt k else s (i + 1, a + RealArray.sub (yObs, i))
            in s (0, 0.0) end
          val yVar =
            let fun s (i, a) = if i >= k then a / Real.fromInt k
                               else let val d = RealArray.sub (yObs, i) - yMean in s (i + 1, a + d * d) end
            in s (0, 0.0) end
          val yStd = Real.max (1.0e~6, Math.sqrt yVar)
          val yNorm = RealVector.tabulate (k, fn i => (RealArray.sub (yObs, i) - yMean) / yStd)
          val ell = 0.25 * Math.sqrt (Real.fromInt n)
          val sig2 = 1.0
          val noise = Real.max (#noiseVar opts, 1.0e~6)
          val kArr = RealArray.array (k * k, 0.0)
          fun fillI i =
            if i >= k then ()
            else
              let
                val ui = Array.sub (uObs, i)
                fun fillJ j =
                  if j >= k then ()
                  else
                    let val kv = matern52 (ell, sig2, ui, Array.sub (uObs, j)) + (if i = j then noise else 0.0)
                    in
                      RealArray.update (kArr, i * k + j, kv);
                      if i <> j then RealArray.update (kArr, j * k + i, kv) else ();
                      fillJ (j + 1)
                    end
              in fillJ i; fillI (i + 1) end
          val () = fillI 0

          fun tryChol jit =
            let
              val kVec = if Real.== (jit, 0.0) then RealArray.vector kArr
                         else C.addDiag (k, RealArray.vector kArr, jit)
              val kT = Tensor.fromRealVector ([k, k], kVec)
              val lT = Lapack.cholesky {uplo = Lapack.Lower} kT
              val aT = Lapack.choleskySolve {uplo = Lapack.Lower} (lT, Tensor.fromRealVector ([k, 1], yNorm))
            in SOME {ell = ell, sig2 = sig2, yMean = yMean, yStd = yStd, lMat = lT, alpha = Tensor.toRealVector aT} end
            handle _ => NONE
        in
          case tryChol 0.0 of
            SOME gp => SOME gp
          | NONE => (case tryChol 1.0e~4 of SOME gp => SOME gp | NONE => tryChol 1.0e~2)
        end

      fun predictGp (gp : {ell : real, sig2 : real, yMean : real, yStd : real, lMat : Tensor.f64, alpha : RealVector.vector},
                     k : int, uCand : RealVector.vector) : real * real =
        let
          val kStar = RealVector.tabulate (k, fn i => matern52 (#ell gp, #sig2 gp, Array.sub (uObs, i), uCand))
          val muNorm = C.dot (kStar, #alpha gp)
          val vT = Lapack.solveTriangular {uplo = Lapack.Lower, trans = Blas.NoTrans, unitDiag = false}
                     (#lMat gp, Tensor.fromRealVector ([k, 1], kStar))
          val vVec = Tensor.toRealVector vT
          val varNorm = Real.max (1.0e~12, #sig2 gp - C.dot (vVec, vVec))
        in
          (#yMean gp + #yStd gp * muNorm, #yStd gp * Math.sqrt varNorm)
        end
        handle _ => (#yMean gp, #yStd gp)

      fun acqScore (mu : real, sd : real, fBestCur : real) : real =
        case #acquisition opts of
          ExpectedImprovement xi =>
            if sd <= 1.0e~12 then 0.0
            else
              let val imp = fBestCur - mu - xi
                  val z = imp / sd
              in imp * stdNormCdf z + sd * stdNormPdf z end
        | UpperConfidenceBound kappa =>
            (* Maximize -(mu - kappa * sd) for minimization *)
            ~(mu - kappa * sd)

      fun boLoop (it : int) : int =
        if it >= #maxIter opts orelse !evalCount >= maxEvals then it
        else
          let
            val k = !nObsRef
            val (candsBox, gNext) = sampleQmcBox (SobolDesign, lo, hi, #nCandidates opts, !rngRef)
            val () = rngRef := gNext
            val nextX =
              case fitGp k of
                NONE => Vector.sub (candsBox, 0)
              | SOME gp =>
                  let
                    val fBestY =
                      let fun mn (i, m) = if i >= k then m else mn (i + 1, Real.min (m, RealArray.sub (yObs, i)))
                      in mn (1, RealArray.sub (yObs, 0)) end
                    fun bestCand (i, bX, bSc) =
                      if i >= Vector.length candsBox then bX
                      else
                        let
                          val xc = Vector.sub (candsBox, i)
                          val (mu, sd) = predictGp (gp, k, toUnit xc)
                          val sc = acqScore (mu, sd, fBestY)
                        in if sc > bSc then bestCand (i + 1, xc, sc) else bestCand (i + 1, bX, bSc) end
                    val xPick = bestCand (0, Vector.sub (candsBox, 0), Real.negInf)
                    (* Local coordinate refinement of acquisition around xPick *)
                    fun refine (xCur, step) =
                      if step < 1.0e~3 then xCur
                      else
                        let
                          val uCur = toUnit xCur
                          val (mu0, sd0) = predictGp (gp, k, uCur)
                          val sc0 = acqScore (mu0, sd0, fBestY)
                          fun sweep (j, xB, scB) =
                            if j >= n then xB
                            else
                              let
                                val spj = RealVector.sub (span, j) * step
                                val xp = clampToBox (lo, hi, RealVector.tabulate (n, fn i => if i = j then RealVector.sub (xB, j) + spj else RealVector.sub (xB, i)))
                                val xm = clampToBox (lo, hi, RealVector.tabulate (n, fn i => if i = j then RealVector.sub (xB, j) - spj else RealVector.sub (xB, i)))
                                val (mup, sdp) = predictGp (gp, k, toUnit xp)
                                val (mum, sdm) = predictGp (gp, k, toUnit xm)
                                val scp = acqScore (mup, sdp, fBestY)
                                val scm = acqScore (mum, sdm, fBestY)
                              in
                                if scp > scB andalso scp >= scm then sweep (j + 1, xp, scp)
                                else if scm > scB then sweep (j + 1, xm, scm)
                                else sweep (j + 1, xB, scB)
                              end
                        in refine (sweep (0, xCur, sc0), 0.3 * step) end
                  in refine (xPick, 0.05) end
            val () = addObservation nextX
          in boLoop (it + 1) end

      val iters = boLoop 0
      val () =
        if #polish opts andalso !evalCount < maxEvals then
          let val (xp, fp) = localPolishBox (prob, sign, !bestX, evalCount, maxEvals, 1.0e~7, #limits opts)
          in if isBetter (fp, 0.0, !bestF, !bestV) then (bestX := xp; bestF := fp; bestV := 0.0) else () end
        else ()
    in
      {status = Optimal, objVal = sign * (!bestF), x = !bestX, primalRes = !bestV,
       funcEvals = !evalCount, iterations = iters, rng = SOME (!rngRef)}
    end
end
