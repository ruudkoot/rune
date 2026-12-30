(* Adaptive initial-value ODE solvers over unboxed `RealVector.vector`:
   FSAL Dormand-Prince RK45 with PI step control and Shampine 4th-order dense
   output, plus Shampine-Reichelt Rosenbrock23 (ode23s) linearly implicit stiff
   solver. *)

(* Implements: ODE *)
structure Ode :> ODE =
struct
  datatype method = DormandPrince45 | Rosenbrock23Stiff

  datatype status =
      Completed
    | StepLimitReached
    | StepUnderflow
    | StiffOrNonFinite

  type options = {
    method : method,
    rtol : real,
    atol : real,
    minStep : real,
    maxStep : real option,
    initialStep : real option,
    maxSteps : int
  }

  type solution = {
    status : status,
    stepsTaken : int,
    ts : RealVector.vector,
    ys : RealVector.vector vector,
    eval : real -> RealVector.vector
  }

  val defaultOptions : options = {
    method = DormandPrince45,
    rtol = 1.0e~6,
    atol = 1.0e~9,
    minStep = 1.0e~12,
    maxStep = NONE,
    initialStep = NONE,
    maxSteps = 100000
  }

  val hardMaxSteps = 100000
  val epsMach = 2.2204460492503131e~16
  val sqEps = 1.4901161193847656e~8

  fun vecAllFinite (v : RealVector.vector) : bool =
    RealVector.all Real.isFinite v

  fun rmsScaledGen (n : int, ratioFn : int -> real) : real =
    if n = 0 then 0.0
    else
      let
        fun findMax (i, mx) =
          if i >= n then mx
          else
            let val r = Real.abs (ratioFn i)
            in
              if not (Real.isFinite r) then r
              else findMax (i + 1, Real.max (mx, r))
            end
        val scale = findMax (0, 0.0)
      in
        if not (Real.isFinite scale) orelse Real.== (scale, 0.0) then scale
        else
          let
            val inv = 1.0 / scale
            fun sumSq (i, acc) =
              if i >= n then acc
              else
                let val u = ratioFn i * inv
                in sumSq (i + 1, acc + u * u) end
          in
            scale * Math.sqrt (sumSq (0, 0.0) / Real.fromInt n)
          end
      end

  fun safeRatio (num : real, den : real) : real =
    if Real.== (num, 0.0) then 0.0
    else if den <= 0.0 then Real.posInf
    else num / den

  fun vecRmsScaled (v : RealVector.vector, sc : RealVector.vector) : real =
    rmsScaledGen (RealVector.length v, fn i => safeRatio (RealVector.sub (v, i), RealVector.sub (sc, i)))

  fun clamp (x : real, lo : real, hi : real) : real =
    if x < lo then lo else if x > hi then hi else x

  fun safeRhs (rhs : real * RealVector.vector -> RealVector.vector, t : real, y : RealVector.vector, dim : int)
      : RealVector.vector option =
    let
      val v = rhs (t, y)
    in
      if RealVector.length v = dim andalso vecAllFinite v then SOME v else NONE
    end
    handle Overflow => NONE
         | Div => NONE
         | Domain => NONE
         | MathError.Error _ => NONE

  (* Binary search over monotonic ts (either ascending or descending). *)
  fun findInterval (ts : RealVector.vector, dir : real, t : real) : int =
    let
      val nSegs = RealVector.length ts - 1
    in
      if nSegs <= 0 then 0
      else if dir >= 0.0 then
        if t <= RealVector.sub (ts, 0) then 0
        else if t >= RealVector.sub (ts, nSegs) then nSegs - 1
        else BinarySearch.partitionPoint (fn j => RealVector.sub (ts, j) <= t) (1, nSegs) - 1
      else
        if t >= RealVector.sub (ts, 0) then 0
        else if t <= RealVector.sub (ts, nSegs) then nSegs - 1
        else BinarySearch.partitionPoint (fn j => RealVector.sub (ts, j) >= t) (1, nSegs) - 1
    end

  (* Hairer-Norsett-Wanner initial step estimator. *)
  fun estimateInitialStep (rhs, t0, t1, y0, f0, rtol, atol, order : int, minStep, maxH) =
    let
      val dim = RealVector.length y0
      val span = Real.abs (t1 - t0)
      val dir = if t1 >= t0 then 1.0 else ~1.0
      val sc = RealVector.tabulate (dim, fn i => atol + rtol * Real.abs (RealVector.sub (y0, i)))
      val d0 = vecRmsScaled (y0, sc)
      val d1 = vecRmsScaled (f0, sc)
      val h0 =
        if d0 < 1.0e~5 orelse d1 < 1.0e~5 then 1.0e~6
        else 0.01 * (d0 / d1)
      val h0Clamped = Real.min (h0, span)
      val y1 = RealVector.tabulate (dim, fn i => RealVector.sub (y0, i) + dir * h0Clamped * RealVector.sub (f0, i))
      val h1 =
        case safeRhs (rhs, t0 + dir * h0Clamped, y1, dim) of
          NONE => 0.1 * h0Clamped
        | SOME f1 =>
            let
              val df = RealVector.tabulate (dim, fn i => RealVector.sub (f1, i) - RealVector.sub (f0, i))
              val d2 = vecRmsScaled (df, sc) / h0Clamped
              val mx = Real.max (d1, d2)
            in
              if mx <= 1.0e~15 then Real.max (1.0e~6, h0Clamped * 1.0e~3)
              else Math.pow (0.01 / mx, 1.0 / Real.fromInt (order + 1))
            end
      val hEst = Real.min (100.0 * h0Clamped, h1)
    in
      clamp (hEst, minStep, Real.min (span, maxH))
    end

  (* ---- Dormand-Prince RK45 with Shampine 4th-order dense output ---- *)

  val dpC2 = 1.0 / 5.0
  val dpC3 = 3.0 / 10.0
  val dpC4 = 4.0 / 5.0
  val dpC5 = 8.0 / 9.0

  val dpA21 = 1.0 / 5.0
  val dpA31 = 3.0 / 40.0
  val dpA32 = 9.0 / 40.0
  val dpA41 = 44.0 / 45.0
  val dpA42 = ~56.0 / 15.0
  val dpA43 = 32.0 / 9.0
  val dpA51 = 19372.0 / 6561.0
  val dpA52 = ~25360.0 / 2187.0
  val dpA53 = 64448.0 / 6561.0
  val dpA54 = ~212.0 / 729.0
  val dpA61 = 9017.0 / 3168.0
  val dpA62 = ~355.0 / 33.0
  val dpA63 = 46732.0 / 5247.0
  val dpA64 = 49.0 / 176.0
  val dpA65 = ~5103.0 / 18656.0

  val dpB1 = 35.0 / 384.0
  val dpB3 = 500.0 / 1113.0
  val dpB4 = 125.0 / 192.0
  val dpB5 = ~2187.0 / 6784.0
  val dpB6 = 11.0 / 84.0

  val dpE1 = 71.0 / 57600.0
  val dpE3 = ~71.0 / 16695.0
  val dpE4 = 71.0 / 1920.0
  val dpE5 = ~17253.0 / 339200.0
  val dpE6 = 22.0 / 525.0
  val dpE7 = ~1.0 / 40.0

  (* Shampine 7-stage 4th-order dense output coefficients (matches SciPy RK45.P). *)
  val p12 = ~2.8535800653862835
  val p13 = 3.0717434641059005
  val p14 = ~1.1270175653862835

  val p32 = 4.023133379230305
  val p33 = ~6.249321565289
  val p34 = 2.675424484351598

  val p42 = ~3.7324019615885042
  val p43 = 10.068970589843675
  val p44 = ~5.685526961588504

  val p52 = 2.5548038301849423
  val p53 = ~6.399112377351017
  val p54 = 3.5219323679207912

  val p62 = ~1.3744241142186024
  val p63 = 3.272657752246729
  val p64 = ~1.7672812570757455

  val p72 = 1.3824689317781436
  val p73 = ~3.764937863556287
  val p74 = 2.382468931778144

  fun makeDpDense (h, k1, k3, k4, k5, k6, k7, dim) =
    let
      val q1 = RealVector.tabulate (dim, fn i => h * RealVector.sub (k1, i))
      val q2 = RealVector.tabulate (dim, fn i =>
        h * (p12 * RealVector.sub (k1, i) + p32 * RealVector.sub (k3, i)
             + p42 * RealVector.sub (k4, i) + p52 * RealVector.sub (k5, i)
             + p62 * RealVector.sub (k6, i) + p72 * RealVector.sub (k7, i)))
      val q3 = RealVector.tabulate (dim, fn i =>
        h * (p13 * RealVector.sub (k1, i) + p33 * RealVector.sub (k3, i)
             + p43 * RealVector.sub (k4, i) + p53 * RealVector.sub (k5, i)
             + p63 * RealVector.sub (k6, i) + p73 * RealVector.sub (k7, i)))
      val q4 = RealVector.tabulate (dim, fn i =>
        h * (p14 * RealVector.sub (k1, i) + p34 * RealVector.sub (k3, i)
             + p44 * RealVector.sub (k4, i) + p54 * RealVector.sub (k5, i)
             + p64 * RealVector.sub (k6, i) + p74 * RealVector.sub (k7, i)))
    in
      (q1, q2, q3, q4)
    end

  fun buildDpSolution (st, steps, tsRev, ysRev, segsRev, dir, y0) : solution =
    let
      val ts = RealVector.fromList (List.rev tsRev)
      val ys = Vector.fromList (List.rev ysRev)
      val segs = Vector.fromList (List.rev segsRev)
      val dim = RealVector.length y0
      fun eval t =
        if Vector.length segs = 0 then y0
        else
          let
            val idx = findInterval (ts, dir, t)
            val tA = RealVector.sub (ts, idx)
            val tB = RealVector.sub (ts, idx + 1)
            val h = tB - tA
            val s = if Real.== (h, 0.0) then 0.0 else (t - tA) / h
            val yA = Vector.sub (ys, idx)
            val (q1, q2, q3, q4) = Vector.sub (segs, idx)
          in
            RealVector.tabulate (dim, fn i =>
              RealVector.sub (yA, i)
              + s * (RealVector.sub (q1, i)
                     + s * (RealVector.sub (q2, i)
                            + s * (RealVector.sub (q3, i) + s * RealVector.sub (q4, i)))))
          end
    in
      {status = st, stepsTaken = steps, ts = ts, ys = ys, eval = eval}
    end

  fun solveDp45 (opts : options, rhs, t0, t1, y0, maxSteps, minStep, maxH) : solution =
    let
      val dim = RealVector.length y0
      val rtol = #rtol opts
      val atol = #atol opts
      val dir = if t1 >= t0 then 1.0 else ~1.0
    in
      case safeRhs (rhs, t0, y0, dim) of
        NONE =>
          buildDpSolution (StiffOrNonFinite, 0, [t0], [y0], [], dir, y0)
      | SOME f0 =>
          let
            val hInitMag =
              case #initialStep opts of
                SOME hs => clamp (Real.abs hs, minStep, Real.min (Real.abs (t1 - t0), maxH))
              | NONE => estimateInitialStep (rhs, t0, t1, y0, f0, rtol, atol, 5, minStep, maxH)

            fun tryStages (t, y, k1, h) =
              let
                val y2 = RealVector.tabulate (dim, fn i => RealVector.sub (y, i) + h * dpA21 * RealVector.sub (k1, i))
              in
                case safeRhs (rhs, t + dpC2 * h, y2, dim) of
                  NONE => NONE
                | SOME k2 =>
                    let
                      val y3 = RealVector.tabulate (dim, fn i =>
                        RealVector.sub (y, i) + h * (dpA31 * RealVector.sub (k1, i) + dpA32 * RealVector.sub (k2, i)))
                    in
                      case safeRhs (rhs, t + dpC3 * h, y3, dim) of
                        NONE => NONE
                      | SOME k3 =>
                          let
                            val y4 = RealVector.tabulate (dim, fn i =>
                              RealVector.sub (y, i) + h * (dpA41 * RealVector.sub (k1, i)
                                + dpA42 * RealVector.sub (k2, i) + dpA43 * RealVector.sub (k3, i)))
                          in
                            case safeRhs (rhs, t + dpC4 * h, y4, dim) of
                              NONE => NONE
                            | SOME k4 =>
                                let
                                  val y5 = RealVector.tabulate (dim, fn i =>
                                    RealVector.sub (y, i) + h * (dpA51 * RealVector.sub (k1, i)
                                      + dpA52 * RealVector.sub (k2, i) + dpA53 * RealVector.sub (k3, i)
                                      + dpA54 * RealVector.sub (k4, i)))
                                in
                                  case safeRhs (rhs, t + dpC5 * h, y5, dim) of
                                    NONE => NONE
                                  | SOME k5 =>
                                      let
                                        val y6 = RealVector.tabulate (dim, fn i =>
                                          RealVector.sub (y, i) + h * (dpA61 * RealVector.sub (k1, i)
                                            + dpA62 * RealVector.sub (k2, i) + dpA63 * RealVector.sub (k3, i)
                                            + dpA64 * RealVector.sub (k4, i) + dpA65 * RealVector.sub (k5, i)))
                                      in
                                        case safeRhs (rhs, t + h, y6, dim) of
                                          NONE => NONE
                                        | SOME k6 =>
                                            let
                                              val yNew = RealVector.tabulate (dim, fn i =>
                                                RealVector.sub (y, i) + h * (dpB1 * RealVector.sub (k1, i)
                                                  + dpB3 * RealVector.sub (k3, i) + dpB4 * RealVector.sub (k4, i)
                                                  + dpB5 * RealVector.sub (k5, i) + dpB6 * RealVector.sub (k6, i)))
                                            in
                                              if not (vecAllFinite yNew) then NONE
                                              else
                                                case safeRhs (rhs, t + h, yNew, dim) of
                                                  NONE => NONE
                                                | SOME k7 => SOME (yNew, k3, k4, k5, k6, k7)
                                            end
                                      end
                                end
                          end
                    end
              end

            fun loop (t, y, k1, hMag, prevErr, wasRejected, steps, badCount, tsRev, ysRev, segsRev) =
              let
                val rem = Real.abs (t1 - t)
              in
                if Real.== (t, t1) orelse rem <= 4.0 * epsMach * Real.max (Real.abs t, Real.abs t1) then
                  buildDpSolution (Completed, steps, tsRev, ysRev, segsRev, dir, y0)
                else if steps >= maxSteps then
                  buildDpSolution (StepLimitReached, steps, tsRev, ysRev, segsRev, dir, y0)
                else
                  let
                    val cappedMag = Real.min (hMag, maxH)
                    val isFinal = cappedMag >= rem
                    val curMag = if isFinal then rem else cappedMag
                    val h = if isFinal then (t1 - t) else dir * curMag
                  in
                    if not isFinal andalso Real.== (t + h, t) then
                      buildDpSolution (StepUnderflow, steps, tsRev, ysRev, segsRev, dir, y0)
                    else
                    case tryStages (t, y, k1, h) of
                      NONE =>
                        let val nextMag = 0.25 * curMag
                        in
                          if nextMag < minStep orelse badCount >= 40 then
                            buildDpSolution (StiffOrNonFinite, steps, tsRev, ysRev, segsRev, dir, y0)
                          else
                            loop (t, y, k1, nextMag, prevErr, true, steps, badCount + 1, tsRev, ysRev, segsRev)
                        end
                    | SOME (yNew, k3, k4, k5, k6, k7) =>
                        let
                          val errSum =
                            rmsScaledGen (dim, fn i =>
                              let
                                val ei = h * (dpE1 * RealVector.sub (k1, i) + dpE3 * RealVector.sub (k3, i)
                                  + dpE4 * RealVector.sub (k4, i) + dpE5 * RealVector.sub (k5, i)
                                  + dpE6 * RealVector.sub (k6, i) + dpE7 * RealVector.sub (k7, i))
                                val sc = atol + rtol * Real.max (Real.abs (RealVector.sub (y, i)),
                                                                 Real.abs (RealVector.sub (yNew, i)))
                              in
                                safeRatio (ei, sc)
                              end)
                        in
                          if not (Real.isFinite errSum) then
                            let val nextMag = 0.25 * curMag
                            in
                              if nextMag < minStep orelse badCount >= 40 then
                                buildDpSolution (StiffOrNonFinite, steps, tsRev, ysRev, segsRev, dir, y0)
                              else
                                loop (t, y, k1, nextMag, prevErr, true, steps, badCount + 1, tsRev, ysRev, segsRev)
                            end
                          else if errSum <= 1.0 then
                            let
                              val tNext = if isFinal then t1 else t + h
                              val seg = makeDpDense (h, k1, k3, k4, k5, k6, k7, dim)
                              val errSafe = Real.max (errSum, 1.0e~10)
                              val facRaw =
                                0.9 * Math.pow (errSafe, ~0.14) * Math.pow (prevErr, 0.08)
                              val facCap = if wasRejected then Real.min (1.0, facRaw) else facRaw
                              val fac = clamp (facCap, 0.2, 5.0)
                              val nextMag = Real.min (maxH, curMag * fac)
                              val tsRev' = tNext :: tsRev
                              val ysRev' = yNew :: ysRev
                              val segsRev' = seg :: segsRev
                            in
                              if isFinal then
                                buildDpSolution (Completed, steps + 1, tsRev', ysRev', segsRev', dir, y0)
                              else
                                loop (tNext, yNew, k7, nextMag, errSafe, false, steps + 1, 0,
                                      tsRev', ysRev', segsRev')
                            end
                          else
                            let
                              val fac = clamp (0.9 * Math.pow (errSum, ~0.2), 0.1, 0.5)
                              val nextMag = curMag * fac
                            in
                              if nextMag < minStep orelse badCount >= 64 then
                                buildDpSolution (StepUnderflow, steps, tsRev, ysRev, segsRev, dir, y0)
                              else
                                loop (t, y, k1, nextMag, prevErr, true, steps, badCount + 1, tsRev, ysRev, segsRev)
                            end
                        end
                  end
              end
          in
            loop (t0, y0, f0, hInitMag, 1.0, false, 0, 0, [t0], [y0], [])
          end
    end

  (* ---- Shampine & Reichelt (1997) Rosenbrock23Stiff (ode23s) ---- *)

  val rosD = 1.0 / (2.0 + Math.sqrt 2.0)
  val rosE32 = 6.0 + Math.sqrt 2.0
  val rosInvOneMinus2D = 1.0 / (1.0 - 2.0 * rosD)

  fun buildRosSolution (st, steps, tsRev, ysRev, segsRev, dir, y0) : solution =
    let
      val ts = RealVector.fromList (List.rev tsRev)
      val ys = Vector.fromList (List.rev ysRev)
      val segs = Vector.fromList (List.rev segsRev)
      val dim = RealVector.length y0
      fun eval t =
        if Vector.length segs = 0 then y0
        else
          let
            val idx = findInterval (ts, dir, t)
            val tA = RealVector.sub (ts, idx)
            val tB = RealVector.sub (ts, idx + 1)
            val h = tB - tA
            val s = if Real.== (h, 0.0) then 0.0 else (t - tA) / h
            val yA = Vector.sub (ys, idx)
            val (p1, p2) = Vector.sub (segs, idx)
          in
            RealVector.tabulate (dim, fn i =>
              RealVector.sub (yA, i) + s * (RealVector.sub (p1, i) + s * RealVector.sub (p2, i)))
          end
    in
      {status = st, stepsTaken = steps, ts = ts, ys = ys, eval = eval}
    end

  fun computeJacobianAndT (rhs, t, t1, y, f0, h, dim) =
    let
      val jArr = RealArray.array (dim * dim, 0.0)
      fun fillCol j =
        if j >= dim then true
        else
          let
            val yj = RealVector.sub (y, j)
            val delta = sqEps * Real.max (Real.abs yj, 1.0e~3)
            val yPert = RealVector.tabulate (dim, fn i => if i = j then yj + delta else RealVector.sub (y, i))
          in
            case safeRhs (rhs, t, yPert, dim) of
              NONE => false
            | SOME fp =>
                let
                  fun writeRows i =
                    if i >= dim then true
                    else
                      let val g = (RealVector.sub (fp, i) - RealVector.sub (f0, i)) / delta
                      in
                        if not (Real.isFinite g) then false
                        else (RealArray.update (jArr, i * dim + j, g); writeRows (i + 1))
                      end
                in
                  if writeRows 0 then fillCol (j + 1) else false
                end
          end
    in
      if not (fillCol 0) then NONE
      else
        let
          val dtMag0 = sqEps * Real.max (Real.abs t, Real.abs h)
          val dtMag = if dtMag0 > 0.0 then dtMag0 else sqEps * 1.0e~12
          val dt0 = if h >= 0.0 then dtMag else ~dtMag
          val dt =
            if (h >= 0.0 andalso t + dt0 > t1) orelse (h < 0.0 andalso t + dt0 < t1) then ~dt0
            else dt0
        in
          case safeRhs (rhs, t + dt, y, dim) of
            NONE => NONE
          | SOME ft =>
              let
                val tVec = RealVector.tabulate (dim, fn i => (RealVector.sub (ft, i) - RealVector.sub (f0, i)) / dt)
              in
                if vecAllFinite tVec then SOME (jArr, tVec) else NONE
              end
        end
    end

  fun luFactorSmall (mat : RealArray.array, n : int) : (RealArray.array * int array) option =
    if n = 0 then SOME (mat, Array.fromList [])
    else
      let
        val piv = Array.tabulate (n, fn i => i)
        val maxScale =
          let
            fun lp (k, mx) =
              if k >= n * n then mx
              else lp (k + 1, Real.max (mx, Real.abs (RealArray.sub (mat, k))))
          in lp (0, 0.0) end
      in
        if not (Real.isFinite maxScale) orelse Real.== (maxScale, 0.0) then NONE
        else
          let
            val epsPiv = 1.0e~15 * maxScale
            fun elim col =
              if col >= n then true
              else
                let
                  fun findPiv (r, bestR, bestV) =
                    if r >= n then (bestR, bestV)
                    else
                      let val v = Real.abs (RealArray.sub (mat, r * n + col))
                      in if v > bestV then findPiv (r + 1, r, v) else findPiv (r + 1, bestR, bestV) end
                  val (pivRow, pivVal) = findPiv (col, col, ~1.0)
                in
                  if not (Real.isFinite pivVal) orelse pivVal <= epsPiv then false
                  else
                    let
                      val () =
                        if pivRow <> col then
                          let
                            fun sw j =
                              if j >= n then ()
                              else
                                let
                                  val ia = col * n + j
                                  val ib = pivRow * n + j
                                  val t = RealArray.sub (mat, ia)
                                in
                                  RealArray.update (mat, ia, RealArray.sub (mat, ib));
                                  RealArray.update (mat, ib, t);
                                  sw (j + 1)
                                end
                            val tp = Array.sub (piv, col)
                          in
                            sw 0;
                            Array.update (piv, col, Array.sub (piv, pivRow));
                            Array.update (piv, pivRow, tp)
                          end
                        else ()
                      val diag = RealArray.sub (mat, col * n + col)
                      fun subRows r =
                        if r >= n then ()
                        else
                          let
                            val fac = RealArray.sub (mat, r * n + col) / diag
                            val () = RealArray.update (mat, r * n + col, fac)
                            fun subCols j =
                              if j >= n then ()
                              else
                                (RealArray.update (mat, r * n + j,
                                   RealArray.sub (mat, r * n + j) - fac * RealArray.sub (mat, col * n + j));
                                 subCols (j + 1))
                          in
                            if not (Real.== (fac, 0.0)) then subCols (col + 1) else ();
                            subRows (r + 1)
                          end
                    in
                      subRows (col + 1);
                      elim (col + 1)
                    end
                end
          in
            if elim 0 then SOME (mat, piv) else NONE
          end
      end

  fun luSolveSmall (lu : RealArray.array, piv : int array, n : int, rhs : RealVector.vector) : RealVector.vector option =
    if n = 0 then SOME (RealVector.fromList [])
    else
      let
        val x = RealArray.tabulate (n, fn i => RealVector.sub (rhs, Array.sub (piv, i)))
        fun fwd r =
          if r >= n then ()
          else
            let
              val rowOff = r * n
              fun sumL (j, acc) =
                if j >= r then acc
                else sumL (j + 1, acc + RealArray.sub (lu, rowOff + j) * RealArray.sub (x, j))
            in
              RealArray.update (x, r, RealArray.sub (x, r) - sumL (0, 0.0));
              fwd (r + 1)
            end
        val () = fwd 0
        fun bwd r =
          if r < 0 then ()
          else
            let
              val rowOff = r * n
              fun sumU (j, acc) =
                if j >= n then acc
                else sumU (j + 1, acc + RealArray.sub (lu, rowOff + j) * RealArray.sub (x, j))
              val v = (RealArray.sub (x, r) - sumU (r + 1, 0.0)) / RealArray.sub (lu, rowOff + r)
            in
              RealArray.update (x, r, v);
              bwd (r - 1)
            end
        val () = bwd (n - 1)
      in
        if RealArray.all Real.isFinite x then
          SOME (RealArray.vector x)
        else
          NONE
      end

  fun solveRosenbrock23 (opts : options, rhs, t0, t1, y0, maxSteps, minStep, maxH) : solution =
    let
      val dim = RealVector.length y0
      val rtol = #rtol opts
      val atol = #atol opts
      val dir = if t1 >= t0 then 1.0 else ~1.0
    in
      case safeRhs (rhs, t0, y0, dim) of
        NONE => buildRosSolution (StiffOrNonFinite, 0, [t0], [y0], [], dir, y0)
      | SOME f0 =>
          let
            val span = Real.abs (t1 - t0)
            val hInitMag =
              case #initialStep opts of
                SOME hs => clamp (Real.abs hs, minStep, Real.min (span, maxH))
              | NONE =>
                  let
                    val est = estimateInitialStep (rhs, t0, t1, y0, f0, rtol, atol, 2, minStep, maxH)
                  in
                    Real.min (est, Real.max (minStep, 0.01 * span))
                  end

            fun tryRosStep (t, y, f0Cur, jArr, tVec, h) =
              let
                val hd = h * rosD
                val wArr = RealArray.tabulate (dim * dim, fn k =>
                  let
                    val i = k div dim
                    val j = k mod dim
                  in
                    (if i = j then 1.0 else 0.0) - hd * RealArray.sub (jArr, k)
                  end)
                val rhs1 = RealVector.tabulate (dim, fn i => RealVector.sub (f0Cur, i) + hd * RealVector.sub (tVec, i))
              in
                (case luFactorSmall (wArr, dim) of
                   NONE => NONE
                 | SOME (lu, piv) =>
                     (case luSolveSmall (lu, piv, dim, rhs1) of
                        NONE => NONE
                      | SOME k1 =>
                          let
                            val yMid = RealVector.tabulate (dim, fn i => RealVector.sub (y, i) + 0.5 * h * RealVector.sub (k1, i))
                          in
                            case safeRhs (rhs, t + 0.5 * h, yMid, dim) of
                              NONE => NONE
                            | SOME f1 =>
                                let
                                  val rhs2 = RealVector.tabulate (dim, fn i => RealVector.sub (f1, i) - RealVector.sub (k1, i))
                                in
                                  case luSolveSmall (lu, piv, dim, rhs2) of
                                    NONE => NONE
                                  | SOME u2 =>
                                      let
                                        val k2 = RealVector.tabulate (dim, fn i => RealVector.sub (u2, i) + RealVector.sub (k1, i))
                                        val yNew = RealVector.tabulate (dim, fn i => RealVector.sub (y, i) + h * RealVector.sub (k2, i))
                                      in
                                        if not (vecAllFinite yNew) then NONE
                                        else
                                          case safeRhs (rhs, t + h, yNew, dim) of
                                            NONE => NONE
                                          | SOME f2 =>
                                              let
                                                val rhs3 = RealVector.tabulate (dim, fn i =>
                                                  RealVector.sub (f2, i)
                                                  - rosE32 * (RealVector.sub (k2, i) - RealVector.sub (f1, i))
                                                  - 2.0 * (RealVector.sub (k1, i) - RealVector.sub (f0Cur, i))
                                                  + hd * RealVector.sub (tVec, i))
                                              in
                                                case luSolveSmall (lu, piv, dim, rhs3) of
                                                  NONE => NONE
                                                | SOME k3 =>
                                                    let
                                                      val errSum =
                                                        rmsScaledGen (dim, fn i =>
                                                          let
                                                            val ei = (h / 6.0) * (RealVector.sub (k1, i)
                                                              - 2.0 * RealVector.sub (k2, i) + RealVector.sub (k3, i))
                                                            val sc = atol + rtol * Real.max (Real.abs (RealVector.sub (y, i)),
                                                                                             Real.abs (RealVector.sub (yNew, i)))
                                                          in
                                                            safeRatio (ei, sc)
                                                          end)
                                                    in
                                                      if Real.isFinite errSum then
                                                        SOME (yNew, f2, k1, k2, errSum)
                                                      else NONE
                                                    end
                                              end
                                      end
                                end
                          end))
                handle Overflow => NONE
              end

            fun loop (t, y, f0Cur, hMag, wasRejected, steps, tsRev, ysRev, segsRev) =
              let
                val rem = Real.abs (t1 - t)
              in
                if Real.== (t, t1) orelse rem <= 4.0 * epsMach * Real.max (Real.abs t, Real.abs t1) then
                  buildRosSolution (Completed, steps, tsRev, ysRev, segsRev, dir, y0)
                else if steps >= maxSteps then
                  buildRosSolution (StepLimitReached, steps, tsRev, ysRev, segsRev, dir, y0)
                else
                  let
                    val curMag0 = Real.min (Real.min (hMag, rem), maxH)
                    val h0 = if curMag0 >= rem then (t1 - t) else dir * curMag0
                  in
                    case computeJacobianAndT (rhs, t, t1, y, f0Cur, h0, dim) of
                      NONE => buildRosSolution (StiffOrNonFinite, steps, tsRev, ysRev, segsRev, dir, y0)
                    | SOME (jArr, tVec) =>
                        let
                          fun attempt (cMag, rejFlag, badCount) =
                            let
                              val cappedMag = Real.min (cMag, maxH)
                              val isFinal = cappedMag >= rem
                              val actualMag = if isFinal then rem else cappedMag
                              val h = if isFinal then (t1 - t) else dir * actualMag
                            in
                              if not isFinal andalso Real.== (t + h, t) then
                                buildRosSolution (StepUnderflow, steps, tsRev, ysRev, segsRev, dir, y0)
                              else
                              case tryRosStep (t, y, f0Cur, jArr, tVec, h) of
                                NONE =>
                                  let val nextMag = 0.25 * actualMag
                                  in
                                    if nextMag < minStep orelse badCount >= 40 then
                                      buildRosSolution (StiffOrNonFinite, steps, tsRev, ysRev, segsRev, dir, y0)
                                    else
                                      attempt (nextMag, true, badCount + 1)
                                  end
                              | SOME (yNew, f2, k1, k2, errSum) =>
                                  if errSum <= 1.0 then
                                    let
                                      val tNext = if isFinal then t1 else t + h
                                      val scale = h * rosInvOneMinus2D
                                      val p1 = RealVector.tabulate (dim, fn i =>
                                        scale * (RealVector.sub (k1, i) - 2.0 * rosD * RealVector.sub (k2, i)))
                                      val p2 = RealVector.tabulate (dim, fn i =>
                                        scale * (RealVector.sub (k2, i) - RealVector.sub (k1, i)))
                                      val facRaw = 0.8 * Math.pow (Real.max (errSum, 1.0e~12), ~1.0 / 3.0)
                                      val facCap = if rejFlag then Real.min (1.0, facRaw) else facRaw
                                      val fac = clamp (facCap, 0.2, 5.0)
                                      val nextMag = Real.min (maxH, actualMag * fac)
                                      val tsRev' = tNext :: tsRev
                                      val ysRev' = yNew :: ysRev
                                      val segsRev' = (p1, p2) :: segsRev
                                    in
                                      if isFinal then
                                        buildRosSolution (Completed, steps + 1, tsRev', ysRev', segsRev', dir, y0)
                                      else
                                        loop (tNext, yNew, f2, nextMag, false, steps + 1,
                                              tsRev', ysRev', segsRev')
                                    end
                                  else
                                    let
                                      val fac = clamp (0.8 * Math.pow (errSum, ~1.0 / 3.0), 0.1, 0.5)
                                      val nextMag = actualMag * fac
                                    in
                                      if nextMag < minStep orelse badCount >= 64 then
                                        buildRosSolution (StepUnderflow, steps, tsRev, ysRev, segsRev, dir, y0)
                                      else
                                        attempt (nextMag, true, badCount + 1)
                                    end
                            end
                        in
                          attempt (curMag0, wasRejected, 0)
                        end
                  end
              end
          in
            loop (t0, y0, f0, hInitMag, false, 0, [t0], [y0], [])
          end
    end

  fun solveIvp (opts : options) {rhs, t0, t1, y0} : solution =
    let
      val maxSteps = Int.min (hardMaxSteps, #maxSteps opts)
      val rtol = #rtol opts
      val atol = #atol opts
      val minStepRaw = #minStep opts
      val badInitStep =
        case #initialStep opts of
          NONE => false
        | SOME hs => not (Real.isFinite hs)
      val optsValid =
        Real.isFinite rtol andalso rtol >= 0.0
        andalso Real.isFinite atol andalso atol >= 0.0
        andalso (rtol > 0.0 orelse atol > 0.0)
        andalso Real.isFinite minStepRaw
        andalso not badInitStep
      val minStep = if optsValid then Real.max (0.0, minStepRaw) else 0.0
      val span = Real.abs (t1 - t0)
      val maxH =
        case #maxStep opts of
          SOME m => if Real.isFinite m andalso m > 0.0 then m else span
        | NONE => Real.max (span, 1.0)
    in
      if not optsValid orelse not (Real.isFinite t0) orelse not (Real.isFinite t1) orelse not (vecAllFinite y0) then
        {status = StiffOrNonFinite,
         stepsTaken = 0,
         ts = RealVector.fromList [t0],
         ys = Vector.fromList [y0],
         eval = fn _ => y0}
      else if Real.== (t0, t1) then
        {status = Completed,
         stepsTaken = 0,
         ts = RealVector.fromList [t0],
         ys = Vector.fromList [y0],
         eval = fn _ => y0}
      else if maxSteps <= 0 then
        {status = StepLimitReached,
         stepsTaken = 0,
         ts = RealVector.fromList [t0],
         ys = Vector.fromList [y0],
         eval = fn _ => y0}
      else
        case #method opts of
          DormandPrince45 => solveDp45 (opts, rhs, t0, t1, y0, maxSteps, minStep, maxH)
        | Rosenbrock23Stiff => solveRosenbrock23 (opts, rhs, t0, t1, y0, maxSteps, minStep, maxH)
    end
end
