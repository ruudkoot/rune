(* Sparse matrix exponential action (`expmv` via Al-Mohy and Higham 2011)
   and Krylov matrix-function action `f(t A) v` (`Exp`, `Phi`, `Sqrt`,
   `CosSqrt`, `SincSqrt`, and `Custom`).

   Implements: SPARSE_FUNC *)
structure SparseFunc :> SPARSE_FUNC =
struct
  structure D = TensorDtype
  structure T = Tensor
  structure DT = DynTensor
  structure E = SparseError
  structure L = SparseLimits
  structure M = SparseMat
  structure DS = DynSparse
  structure LO = LinearOp
  structure S = SparseStorage

  datatype mat_fn =
      Exp
    | Phi of int
    | Sqrt
    | CosSqrt
    | SincSqrt
    | Custom of T.c128 -> T.c128

  type expmv_options = {
    tol : real,
    traceShift : bool,
    seed : Word64.word
  }

  type action_options = {
    tol : real,
    krylovDim : int,
    maxRestarts : int,
    seed : Word64.word
  }

  val defaultExpmvOptions : expmv_options = {
    tol = 1.0e~12,
    traceShift = true,
    seed = (0wx9E3779B97F4A7C15 : Word64.word)
  }

  val defaultActionOptions : action_options = {
    tol = 1.0e~10,
    krylovDim = 30,
    maxRestarts = 20,
    seed = (0wx9E3779B97F4A7C15 : Word64.word)
  }

  (* ---- Validation & Numeric Helpers ---- *)

  fun checkSupportedDtype (dt : 'a D.dtype, who : string) : bool =
    case D.id dt of
      D.F64 => false
    | D.F32 => false
    | D.C128 => true
    | D.C64 => true
    | _ => E.fail (E.InvalidDtype,
             (who ^ " supports F64, F32, C128, C64; got " ^ D.name dt))

  fun isSingleDtype (dt : 'a D.dtype) : bool =
    case D.id dt of
      D.F32 => true
    | D.C64 => true
    | _ => false

  fun checkFiniteRealVec (rv : RealVector.vector, who : string) : unit =
    let
      val len = RealVector.length rv
      fun lp i =
        if i >= len then ()
        else if Real.isFinite (RealVector.sub (rv, i)) then lp (i + 1)
        else E.fail (E.NonFiniteInput, (who ^ ": non-finite entry in matrix"))
    in lp 0 end

  fun checkFiniteSparse (a : 'a M.t, who : string) : unit =
    let
      val dt = M.dtype a
      val nnz = M.nnz a
    in
      if nnz = 0 then ()
      else
        case DS.pack a of
          DS.F64 mf => checkFiniteRealVec (M.valuesReal mf, who)
        | _ =>
            let val t = T.fromVector dt ([nnz], M.values a)
            in
              if T.item (T.all {axes = NONE, keepdims = false} (T.isFinite t)) then ()
              else E.fail (E.NonFiniteInput, (who ^ ": non-finite entry in matrix"))
            end
    end

  fun checkFiniteTensor (t : 'a T.t, who : string) : unit =
    if T.item (T.all {axes = NONE, keepdims = false} (T.isFinite t)) then ()
    else E.fail (E.NonFiniteInput, (who ^ ": non-finite value (NaN or Inf)"))

  fun cMul (ar : real, ai : real, br : real, bi : real) : real * real =
    (ar * br - ai * bi, ar * bi + ai * br)

  fun cAbs (re : real, im : real) : real = S.hypot (re, im)

  (* ---- Al-Mohy & Higham (2011) Table 3.1 Theta Constants ---- *)

  (* Table 3.1 theta_m for IEEE binary64 (u = 2^-53) for m = 1 .. 55 *)
  val thetaF64 : RealVector.vector = RealVector.fromList [
    2.220446049250313e~16, 2.580956802971767e~8, 1.386347866109128e~5,
    3.397168839976962e~4, 2.400879282680254e~3, 9.065656407595102e~3,
    2.384455532058829e~2, 4.991228871115323e~2, 8.957760203223343e~2,
    1.441829761611750e~1, 2.142358478556984e~1, 2.996158913811580e~1,
    3.997775336316795e~1, 5.139149250082532e~1, 6.410835233041199e~1,
    7.802874256626574e~1, 9.305327770266797e~1, 1.090863719290036e0,
    1.260389238923386e0, 1.438299473495526e0, 1.623866184426085e0,
    1.816434565093221e0, 2.015411457593378e0, 2.220262308214756e0,
    2.430502579939772e0, 2.645697875705471e0, 2.865453402298916e0,
    3.089412770072947e0, 3.317254090521208e0, 3.548688290273620e0,
    3.783454911191294e0, 4.021319901500399e0, 4.262072680015044e0,
    4.505523484862597e0, 4.751501014276469e0, 4.999850284925245e0,
    5.250430720024999e0, 5.503114412369964e0, 5.757784592023850e0,
    6.014334304318873e0, 6.272665301334432e0, 6.532687020066840e0,
    6.794315685075376e0, 7.057473517488504e0, 7.322088041240560e0,
    7.588091588097028e0, 7.855420892427622e0, 8.124016686588472e0,
    8.393823390051449e0, 8.664788868854784e0, 8.936864201463506e0,
    9.210003466353277e0, 9.484163547451635e0, 9.759303954399738e0,
    1.003538665599220e1
  ]

  (* Table 3.1 theta_m for IEEE binary32 (u = 2^-24) for m = 1 .. 55 *)
  val thetaF32 : RealVector.vector = RealVector.fromList [
    1.1920928955078125e~7, 5.978858893805233e~4, 1.386347866109128e~2,
    5.116535907909270e~2, 1.150809044807867e~1, 2.043933721647613e~1,
    3.172578283113514e~1, 4.513143807368098e~1, 6.040563150245427e~1,
    7.730262171212690e~1, 9.559489477201718e~1, 1.150788799071705e0,
    1.355767879144854e0, 1.569362247350016e0, 1.790282124228208e0,
    2.017440615472067e0, 2.249920238798977e0, 2.486943568077879e0,
    2.727848050192634e0, 2.972065341483086e0, 3.219105380259617e0,
    3.468543554229098e0, 3.720010531510523e0, 3.973184031059958e0,
    4.227782012475100e0, 4.483556827481020e0, 4.740290184143949e0,
    4.997788685161029e0, 5.255880088925190e0, 5.514410085686214e0,
    5.773240014831540e0, 6.032245232515002e0, 6.291313054107861e0,
    6.550341796875000e0, 6.809239387512207e0, 7.067922115325928e0,
    7.326313495635986e0, 7.584343910217285e0, 7.841949462890625e0,
    8.099071502685547e0, 8.355656623840332e0, 8.611655235290527e0,
    8.867021560668945e0, 9.121712684631348e0, 9.375689506530762e0,
    9.628914833068848e0, 9.881354331970215e0, 1.013297653198242e1,
    1.038375091552734e1, 1.063364982604980e1, 1.088264751434326e1,
    1.113072013854980e1, 1.137784481048584e1, 1.162400054931641e1,
    1.186916828155518e1
  ]

  fun normInfTen (t : 'a T.t) : real =
    T.item (T.norm {kind = T.NormInf, axes = NONE, keepdims = false} t)

  fun selectTaylorDegree (isSingle : bool, t : real, opShift : 'a LO.t,
                          seed : Word64.word, mMax : int) : int * int =
    let
      val thetaVec = if isSingle then thetaF32 else thetaF64
      val dt = LO.dtype opShift
      val n = LO.rows opShift
      val scT = T.item (T.cast dt (T.scalar D.f64 t))
      val tOp = LO.scale (scT, opShift)
      (* Estimate d_p = ||(t A)^p||^(1/p) via LinearOp.onenormest when adjoint exists,
         or deterministic forward-only Rademacher probes when rmatvec is unavailable. *)
      val hasAdj =
        (ignore (LO.rmatvec (tOp, T.zeros dt [n])); true)
        handle E.Error {code = E.UnsupportedOperation, ...} => false
      val pMax = Int.min (5, mMax)
      val dArr = RealArray.array (pMax + 2, 0.0)
      val () =
        if hasAdj then
          let
            fun estDp p =
              let
                val opP = LO.pow (tOp, p)
                val nrm = LO.onenormest {t = 2, maxIter = 5, seed = seed} opP
              in
                if not (Real.isFinite nrm) then Real.posInf
                else if nrm <= 0.0 then 0.0
                else Math.pow (nrm, 1.0 / Real.fromInt p)
              end
            fun fill p =
              if p > pMax + 1 then ()
              else (RealArray.update (dArr, p, estDp p); fill (p + 1))
          in
            fill 1
          end
        else
          let
            val nProbes = 4
            val rng = ref (Random.fromSeed (if seed = 0w0 then (0wx9E3779B97F4A7C15 : Word64.word) else seed))
            fun drawSign () =
              let val (u, g') = Random.real (!rng)
                  val () = rng := g'
              in if u < 0.5 then ~1.0 else 1.0 end
            val probes = Array.tabulate (nProbes, fn idx =>
              if idx = 0 then T.cast dt (T.ones D.f64 [n])
              else T.cast dt (T.fromRealVector ([n], RealVector.tabulate (n, fn _ => drawSign ()))))
            fun stepPow p =
              if p > pMax + 1 then ()
              else
                let
                  fun upd (r, mx) =
                    if r >= nProbes then mx
                    else
                      let
                        val wNext = LO.matvec (tOp, Array.sub (probes, r))
                        val () = Array.update (probes, r, wNext)
                        val nrm = normInfTen wNext
                      in
                        if not (Real.isFinite nrm) then Real.posInf
                        else upd (r + 1, Real.max (mx, nrm))
                      end
                  val rawMax = upd (0, 0.0)
                  val nrmP = if Real.isFinite rawMax then 2.0 * rawMax else Real.posInf
                  val dp =
                    if not (Real.isFinite nrmP) then Real.posInf
                    else if nrmP <= 0.0 then 0.0
                    else Math.pow (nrmP, 1.0 / Real.fromInt p)
                in
                  RealArray.update (dArr, p, dp);
                  if Real.isFinite dp then stepPow (p + 1)
                  else
                    let fun fillInf q = if q > pMax + 1 then () else (RealArray.update (dArr, q, Real.posInf); fillInf (q + 1))
                    in fillInf (p + 1) end
                end
          in
            stepPow 1
          end
      val d1 = RealArray.sub (dArr, 1)
    in
      if Real.isFinite d1 andalso d1 <= 1.0e~300 then (1, 1)
      else
        let
          val maxSteps = 1000000
          fun etaFor p = Real.max (RealArray.sub (dArr, p), RealArray.sub (dArr, p + 1))
          val bestM = ref 0
          val bestS = ref 0
          val bestCost = ref Real.posInf

          fun evalPair (m, eta) =
            if not (Real.isFinite eta) then ()
            else
              let
                val th = RealVector.sub (thetaVec, m - 1)
                val sReal = Real.realCeil (eta / th)
              in
                if not (Real.isFinite sReal) orelse sReal > Real.fromInt maxSteps then ()
                else
                  let
                    val s = Int.max (1, Real.floor sReal)
                    val cost = Real.fromInt s * Real.fromInt m
                  in
                    if cost < !bestCost then (bestCost := cost; bestM := m; bestS := s) else ()
                  end
              end

          (* Al-Mohy & Higham (2011) Section 3.1: test all valid (p, m) pairs with m >= p*(p-1)-1 *)
          fun tryP p =
            if p > pMax then ()
            else
              let
                val eta = etaFor p
                val mStart = Int.max (1, p * (p - 1) - 1)
                fun tryM m =
                  if m > mMax then ()
                  else (evalPair (m, eta); tryM (m + 1))
              in
                tryM mStart;
                tryP (p + 1)
              end
          val () = tryP 1
        in
          if !bestM <= 0 then
            E.fail (E.LimitExceeded, "SparseFunc.expmv: ||t A|| too large for Taylor scaling-and-squaring")
          else
            (!bestM, !bestS)
        end
    end

  type 'a expmv_plan = {
    dt : 'a D.dtype,
    opShift : 'a LO.t,
    mStar : int,
    sSteps : int,
    h : real,
    tol : real,
    stepScale : 'a T.t
  }

  fun prepareExpmvPlan (opts : expmv_options, opOrig : 'a LO.t, traceOpt : 'a option, t : real) : 'a expmv_plan =
    let
      val dt = LO.dtype opOrig
      val isCpx = checkSupportedDtype (dt, "SparseFunc.expmv")
      val isSingle = isSingleDtype dt
      val n = LO.rows opOrig
      val (opShift, muScalarOpt) =
        case traceOpt of
          NONE => (opOrig, NONE)
        | SOME tr =>
            if not isCpx then
              let
                val trR = T.item (T.cast D.f64 (T.scalar dt tr))
                val () = if Real.isFinite trR then () else E.fail (E.NonFiniteInput, "SparseFunc.expmv: non-finite trace")
                val mu = trR / Real.fromInt n
                val muTyped = T.item (T.cast dt (T.scalar D.f64 mu))
              in
                (LO.shift (opOrig, muTyped), SOME (mu, 0.0))
              end
            else
              let
                val trC = T.item (DT.unpackExn D.c128 (DT.pack (T.cast D.c128 (T.scalar dt tr))))
                val () =
                  if Real.isFinite (#re trC) andalso Real.isFinite (#im trC) then ()
                  else E.fail (E.NonFiniteInput, "SparseFunc.expmv: non-finite trace")
                val muR = #re trC / Real.fromInt n
                val muI = #im trC / Real.fromInt n
                val muTyped = T.item (DT.unpackExn dt (DT.pack (T.cast dt (T.scalar D.c128 {re = muR, im = muI}))))
              in
                (LO.shift (opOrig, muTyped), SOME (muR, muI))
              end

      val (mStar, sBase) = selectTaylorDegree (isSingle, t, opShift, #seed opts, 55)
      (* Keep exp(Re(mu) * h) strictly inside finite range so stepScale never overflows/underflows to Inf/0 *)
      val sShiftMin =
        case muScalarOpt of
          NONE => 1
        | SOME (mr, _) =>
            let
              val safeExpArg = if isSingle then 60.0 else 500.0
              val req = Real.realCeil (Real.abs (mr * t) / safeExpArg)
            in
              if not (Real.isFinite req) orelse req > 1000000.0 then
                E.fail (E.LimitExceeded, "SparseFunc.expmv: trace shift |Re(mu) * t| too large")
              else Int.max (1, Real.floor req)
            end
      val sSteps = Int.max (sBase, sShiftMin)
      val h = t / Real.fromInt sSteps
      val tol = Real.max (#tol opts, if isSingle then 5.96e~8 else 1.11e~16)

      val stepScale =
        case muScalarOpt of
          NONE => T.cast dt (T.scalar D.f64 1.0)
        | SOME (mr, mi) =>
            let val eR = Math.exp (mr * h)
            in
              if not isCpx then T.cast dt (T.scalar D.f64 eR)
              else
                let
                  val ang = mi * h
                  val z = {re = eR * Math.cos ang, im = eR * Math.sin ang}
                in
                  T.cast dt (T.scalar D.c128 z)
                end
            end
    in
      {
        dt = dt, opShift = opShift, mStar = mStar, sSteps = sSteps,
        h = h, tol = tol, stepScale = stepScale
      }
    end

  fun applyExpmvPlan (plan : 'a expmv_plan, bIn : 'a T.t, isMatrix : bool) : 'a T.t =
    if Real.== (normInfTen bIn, 0.0) then T.zeros (#dt plan) (T.shape bIn)
    else
      let
        val dt = #dt plan
        val opShift = #opShift plan
        val mStar = #mStar plan
        val sSteps = #sSteps plan
        val h = #h plan
        val tol = #tol plan
        val stepScale = #stepScale plan

        fun applyOp (x : 'a T.t) : 'a T.t =
          if isMatrix then LO.matmat (opShift, x) else LO.matvec (opShift, x)

        fun oneStep (bCur : 'a T.t) : 'a T.t =
          let
            fun taylor (j, bj, fAcc, cPrev) =
              if j > mStar then fAcc
              else
                let
                  val coef = h / Real.fromInt j
                  val sc = T.cast dt (T.scalar D.f64 coef)
                  val bjNext = T.mul (sc, applyOp bj)
                  val fNext = T.add (fAcc, bjNext)
                  val cCur = normInfTen bjNext
                  val fNorm = normInfTen fNext
                in
                  if cPrev + cCur <= tol * fNorm then fNext
                  else taylor (j + 1, bjNext, fNext, cCur)
                end
            val fFinal = taylor (1, bCur, bCur, normInfTen bCur)
          in
            T.mul (stepScale, fFinal)
          end

        fun outerSteps (step, cur) =
          if step >= sSteps then cur
          else outerSteps (step + 1, oneStep cur)
      in
        outerSteps (0, bIn)
      end

  fun expmvPlanApply (opts : expmv_options, opOrig : 'a LO.t, traceOpt : 'a option,
                      t : real, bIn : 'a T.t, isMatrix : bool) : 'a T.t =
    let
      val dt = LO.dtype opOrig
      val _ = checkSupportedDtype (dt, "SparseFunc.expmv")
      val n = LO.rows opOrig
      val () =
        if not (Real.isFinite t) then
          E.fail (E.NonFiniteInput, "SparseFunc.expmv: non-finite t")
        else if not (Real.isFinite (#tol opts)) orelse #tol opts < 0.0 then
          E.fail (E.InvalidOption, "SparseFunc.expmv: tol must be finite and >= 0")
        else ()
      val () = checkFiniteTensor (bIn, "SparseFunc.expmv")
    in
      if n = 0 orelse Real.== (t, 0.0) then T.copy bIn
      else if Real.== (normInfTen bIn, 0.0) then T.zeros dt (T.shape bIn)
      else
        let val plan = prepareExpmvPlan (opts, opOrig, traceOpt, t)
        in applyExpmvPlan (plan, bIn, isMatrix) end
    end

  fun expmv (opts : expmv_options) {a : 'a M.t, t : real, v : 'a T.t} : 'a T.t =
    let
      val dt = M.dtype a
      val _ = checkSupportedDtype (dt, "SparseFunc.expmv")
      val (nr, nc) = M.shape a
      val () =
        if nr <> nc then E.fail (E.NotSquare, "SparseFunc.expmv: matrix A must be square")
        else ()
      val () = checkFiniteSparse (a, "SparseFunc.expmv")
      val () = S.checkSameDtype (dt, T.dtype v)
      val () =
        if T.rank v <> 1 orelse T.size v <> nr then
          E.fail (E.DimensionMismatch, "SparseFunc.expmv: v must be 1-D vector of length n")
        else ()
      val trOpt = if #traceShift opts andalso nr > 0 then SOME (M.trace a) else NONE
    in
      expmvPlanApply (opts, LO.fromSparse a, trOpt, t, v, false)
    end

  fun expmvOp (opts : expmv_options) {a = op1 : 'a LO.t, trace : 'a option, t : real, v : 'a T.t} : 'a T.t =
    let
      val dt = LO.dtype op1
      val _ = checkSupportedDtype (dt, "SparseFunc.expmvOp")
      val (nr, nc) = LO.shape op1
      val () =
        if nr <> nc then E.fail (E.NotSquare, "SparseFunc.expmvOp: operator must be square")
        else ()
      val () = S.checkSameDtype (dt, T.dtype v)
      val () =
        if T.rank v <> 1 orelse T.size v <> nr then
          E.fail (E.DimensionMismatch, "SparseFunc.expmvOp: v must be 1-D vector of length n")
        else ()
      val trOpt = if #traceShift opts then trace else NONE
    in
      expmvPlanApply (opts, op1, trOpt, t, v, false)
    end

  fun expmvMulti (opts : expmv_options) {a : 'a M.t, t : real, b : 'a T.t} : 'a T.t =
    let
      val dt = M.dtype a
      val _ = checkSupportedDtype (dt, "SparseFunc.expmvMulti")
      val (nr, nc) = M.shape a
      val () =
        if nr <> nc then E.fail (E.NotSquare, "SparseFunc.expmvMulti: matrix A must be square")
        else ()
      val () = checkFiniteSparse (a, "SparseFunc.expmvMulti")
      val () = S.checkSameDtype (dt, T.dtype b)
      val () =
        if T.rank b <> 2 orelse T.dim (b, 0) <> nr then
          E.fail (E.DimensionMismatch, "SparseFunc.expmvMulti: b must be rank-2 [n, k]")
        else ()
      val trOpt = if #traceShift opts andalso nr > 0 then SOME (M.trace a) else NONE
    in
      if T.dim (b, 1) = 0 then T.copy b
      else expmvPlanApply (opts, LO.fromSparse a, trOpt, t, b, true)
    end

  fun expmvGrid (opts : expmv_options) {a : 'a M.t, t0 : real, t1 : real, numSteps : int, v : 'a T.t} : 'a T.t list =
    let
      val dt = M.dtype a
      val _ = checkSupportedDtype (dt, "SparseFunc.expmvGrid")
      val (nr, nc) = M.shape a
      val () =
        if nr <> nc then E.fail (E.NotSquare, "SparseFunc.expmvGrid: matrix A must be square")
        else if not (Real.isFinite t0) orelse not (Real.isFinite t1) then
          E.fail (E.NonFiniteInput, "SparseFunc.expmvGrid: non-finite t0 or t1")
        else if numSteps < 1 then
          E.fail (E.InvalidOption, ("SparseFunc.expmvGrid: numSteps must be >= 1, got " ^ Int.toString numSteps))
        else ()
      val () = checkFiniteSparse (a, "SparseFunc.expmvGrid")
      val () = S.checkSameDtype (dt, T.dtype v)
      val () =
        if T.rank v <> 1 orelse T.size v <> nr then
          E.fail (E.DimensionMismatch, "SparseFunc.expmvGrid: v must be 1-D vector of length n")
        else ()
      val () = checkFiniteTensor (v, "SparseFunc.expmvGrid")
      val trOpt = if #traceShift opts andalso nr > 0 then SOME (M.trace a) else NONE
      val op1 = LO.fromSparse a
      val v0 =
        if Real.== (t0, 0.0) then T.copy v
        else expmvPlanApply (opts, op1, trOpt, t0, v, false)
    in
      if numSteps = 1 then [v0]
      else
        let
          val dtStep = (t1 - t0) / Real.fromInt (numSteps - 1)
          val () =
            if not (Real.isFinite dtStep) then
              E.fail (E.NonFiniteInput, "SparseFunc.expmvGrid: non-finite time step")
            else if not (Real.isFinite (#tol opts)) orelse #tol opts < 0.0 then
              E.fail (E.InvalidOption, "SparseFunc.expmvGrid: tol must be finite and >= 0")
            else ()
        in
          if nr = 0 orelse Real.== (dtStep, 0.0) orelse Real.== (normInfTen v0, 0.0) then
            List.tabulate (numSteps, fn _ => T.copy v0)
          else
            let
              val stepPlan = prepareExpmvPlan (opts, op1, trOpt, dtStep)
              fun stepList (idx, cur, acc) =
                if idx >= numSteps then List.rev acc
                else
                  let val nxt = applyExpmvPlan (stepPlan, cur, false)
                  in stepList (idx + 1, nxt, nxt :: acc) end
            in
              stepList (1, v0, [v0])
            end
        end
    end

  (* ---- Small Dense Matrix Function Evaluation on Projected H_m ---- *)

  fun evalPhiMat (p : int, t : real, hC128 : T.c128, m : int) : T.c128 =
    if p = 0 then
      Lapack.expm (T.mul (T.scalar D.c128 {re = t, im = 0.0}, hC128))
    else
      (* Sidje (1998) augmented (m + p) x (m + p) matrix exponential for phi_p(t H_m) e_0 *)
      let
        val dim = m + p
        val _ = S.validateDenseBytes L.default D.c128 (dim, dim)
        val hV = T.toVector (T.contiguous hC128)
        val aug = Array.array (dim * dim, {re = 0.0, im = 0.0})
        fun fillH (i, j) =
          if i >= m then ()
          else if j >= m then fillH (i + 1, 0)
          else
            let val {re, im} = Vector.sub (hV, i * m + j)
            in Array.update (aug, i * dim + j, {re = t * re, im = t * im}); fillH (i, j + 1) end
        val () = fillH (0, 0)
        val () = Array.update (aug, 0 * dim + m, {re = 1.0, im = 0.0})
        fun fillSup k =
          if k >= p - 1 then ()
          else (Array.update (aug, (m + k) * dim + (m + k + 1), {re = 1.0, im = 0.0}); fillSup (k + 1))
        val () = fillSup 0
        val expAug = Lapack.expm (T.fromVector D.c128 ([dim, dim], Array.vector aug))
        val eV = T.toVector (T.contiguous expAug)
        val resArr = Array.array (m * m, {re = 0.0, im = 0.0})
        fun cp i =
          if i >= m then ()
          else (Array.update (resArr, i * m + 0, Vector.sub (eV, i * dim + (m + p - 1))); cp (i + 1))
        val () = cp 0
      in
        T.fromVector D.c128 ([m, m], Array.vector resArr)
      end

  fun evalTrigSqrtMat (wantCos : bool, t : real, hC128 : T.c128, m : int) : T.c128 =
    (* Exact matrix trig scaling-and-squaring for cos(t sqrt(H)) and sinc(t sqrt(H)):
       Zero sqrtm, zero branch cuts, exact at singular H = 0! *)
    let
      val t2H = T.mul (T.scalar D.c128 {re = t * t, im = 0.0}, hC128)
      val nrm = T.item (T.norm {kind = T.NormFrobenius, axes = NONE, keepdims = false} t2H)
      val () =
        if not (Real.isFinite nrm) then
          E.fail (E.LimitExceeded, "SparseFunc.action: t^2 * H_m overflowed")
        else ()
      val s =
        if nrm <= 0.25 then 0
        else
          let
            fun findS (cur, k) = if cur <= 0.25 orelse k >= 60 then k else findS (cur * 0.25, k + 1)
          in findS (nrm, 0) end
      val scaleH = Math.pow (0.25, Real.fromInt s)
      val zMat = T.mul (T.scalar D.c128 {re = ~(scaleH), im = 0.0}, t2H) (* z = -h^2 H_m *)
      val eyeM = T.eye D.c128 {rows = m, cols = m, k = 0}
      (* Evaluate Taylor series sum_{j=0}^{18} z^j / (2j)! and z^j / (2j+1)! *)
      fun taylorIter (j, cTerm, sTerm, cAcc, sAcc) =
        if j > 18 then (cAcc, sAcc)
        else
          let
            val fC = 1.0 / Real.fromInt ((2 * j - 1) * (2 * j))
            val fS = 1.0 / Real.fromInt ((2 * j) * (2 * j + 1))
            val cNext = T.mul (T.scalar D.c128 {re = fC, im = 0.0}, Blas.matmul (cTerm, zMat))
            val sNext = T.mul (T.scalar D.c128 {re = fS, im = 0.0}, Blas.matmul (sTerm, zMat))
          in
            taylorIter (j + 1, cNext, sNext, T.add (cAcc, cNext), T.add (sAcc, sNext))
          end
      val (c0, s0) = taylorIter (1, eyeM, eyeM, eyeM, eyeM)
      fun doubleAngle (step, ck, sk) =
        if step >= s then (ck, sk)
        else
          let
            val c2 = T.sub (T.mul (T.scalar D.c128 {re = 2.0, im = 0.0}, Blas.matmul (ck, ck)), eyeM)
            val s2 = Blas.matmul (ck, sk)
          in
            doubleAngle (step + 1, c2, s2)
          end
      val (cFinal, sFinal) = doubleAngle (0, c0, s0)
    in
      if wantCos then cFinal else sFinal
    end

  fun evalSmallMatFn (fnSpec : mat_fn, t : real, hC128 : T.c128, m : int) : T.c128 =
    case fnSpec of
      Exp => Lapack.expm (T.mul (T.scalar D.c128 {re = t, im = 0.0}, hC128))
    | Phi p => evalPhiMat (p, t, hC128, m)
    | Sqrt => Lapack.sqrtm (T.mul (T.scalar D.c128 {re = t, im = 0.0}, hC128))
    | CosSqrt => evalTrigSqrtMat (true, t, hC128, m)
    | SincSqrt => evalTrigSqrtMat (false, t, hC128, m)
    | Custom f =>
        let
          val scaled = T.mul (T.scalar D.c128 {re = t, im = 0.0}, hC128)
          val out = f scaled
          val () =
            if T.shape out <> [m, m] then
              E.fail (E.DimensionMismatch, "SparseFunc.action: Custom function must return [m, m] Tensor.c128")
            else checkFiniteTensor (out, "SparseFunc.action Custom")
        in
          out
        end

  (* ---- Krylov Matrix-Function Action ---- *)

  fun action (opts : action_options) {a = op1 : 'a LO.t, func = fnSpec : mat_fn, t : real, v : 'a T.t}
      : {result : 'a T.t, errorEst : real, matvecs : int, converged : bool} =
    let
      val dt = LO.dtype op1
      val isCpx = checkSupportedDtype (dt, "SparseFunc.action")
      val (nr, nc) = LO.shape op1
      val () =
        if nr <> nc then E.fail (E.NotSquare, "SparseFunc.action: operator must be square")
        else if not (Real.isFinite (#tol opts)) orelse #tol opts < 0.0 then
          E.fail (E.InvalidOption, "SparseFunc.action: tol must be finite and >= 0")
        else if #krylovDim opts < 1 orelse #maxRestarts opts < 1 then
          E.fail (E.InvalidOption, "SparseFunc.action: krylovDim and maxRestarts must be >= 1")
        else if not (Real.isFinite t) then
          E.fail (E.NonFiniteInput, "SparseFunc.action: non-finite t")
        else ()
      val () =
        case fnSpec of
          Phi k => if k < 0 then E.fail (E.InvalidOption, "SparseFunc.action: Phi order must be >= 0") else ()
        | _ => ()
      val () = S.checkSameDtype (dt, T.dtype v)
      val () =
        if T.rank v <> 1 orelse T.size v <> nr then
          E.fail (E.DimensionMismatch, "SparseFunc.action: v must be 1-D vector of length n")
        else ()
      val () = checkFiniteTensor (v, "SparseFunc.action")
      val vNorm = T.item (T.norm {kind = T.NormL2, axes = NONE, keepdims = false} v)
    in
      if nr = 0 orelse vNorm <= 1.0e~300 then
        {result = T.zeros dt [nr], errorEst = 0.0, matvecs = 0, converged = true}
      else if Real.== (t, 0.0) andalso (case fnSpec of Custom _ => false | _ => true) then
        let
          fun invFact k =
            let
              fun lp (i, acc) =
                if i > k then acc
                else if acc <= 1.0e~300 then 0.0
                else lp (i + 1, acc / Real.fromInt i)
            in lp (2, 1.0) end
          val res0 =
            case fnSpec of
              Exp => T.copy v
            | Phi k =>
                let val c = invFact k
                in
                  if Real.== (c, 0.0) then T.zeros dt [nr]
                  else T.mul (T.cast dt (T.scalar D.f64 c), v)
                end
            | Sqrt => T.zeros dt [nr]
            | CosSqrt => T.copy v
            | SincSqrt => T.copy v
            | Custom _ => T.copy v
        in
          {result = res0, errorEst = 0.0, matvecs = 0, converged = true}
        end
      else
        let
          val tol = #tol opts
          val matvecs = ref 0

          fun toC128Vec (ten : 'a T.t) : D.complex128 vector =
            let val tc = DT.unpackExn D.c128 (DT.pack (T.cast D.c128 (T.contiguous ten)))
            in T.toVector tc end

          fun fromC128Vec (cv : D.complex128 vector) : 'a T.t =
            let val tc = T.fromVector D.c128 ([nr], cv)
            in T.cast dt tc end

          fun arnoldiContinue (vBasis : 'a T.t array, hMat : D.complex128 array,
                               startJ : int, mMax : int) : int * real =
            let
              fun step j =
                let
                  val vj = Array.sub (vBasis, j)
                  val w = ref (LO.matvec (op1, vj))
                  val () = matvecs := !matvecs + 1
                  val () = checkFiniteTensor (!w, "SparseFunc.action")
                  val wNorm0 = T.item (T.norm {kind = T.NormL2, axes = NONE, keepdims = false} (!w))
                  fun orthPass () =
                    let
                      fun lp i =
                        if i > j then ()
                        else
                          let
                            val vi = Array.sub (vBasis, i)
                            val d =
                              if not isCpx then
                                let val s = T.item (T.sum {axes = NONE, keepdims = false} (T.mul (vi, !w)))
                                in {re = T.item (T.cast D.f64 (T.scalar dt s)), im = 0.0} end
                              else
                                let val s = T.item (T.sum {axes = NONE, keepdims = false} (T.mul (T.conj vi, !w)))
                                in T.item (DT.unpackExn D.c128 (DT.pack (T.cast D.c128 (T.scalar dt s)))) end
                            val oldH = Array.sub (hMat, i * mMax + j)
                            val () = Array.update (hMat, i * mMax + j,
                              {re = #re oldH + #re d, im = #im oldH + #im d})
                            val dTyped = T.cast dt (T.scalar D.c128 d)
                          in
                            w := T.sub (!w, T.mul (dTyped, vi));
                            lp (i + 1)
                          end
                    in lp 0 end
                  val () = orthPass ()
                  val () = orthPass ()
                  val hNext = T.item (T.norm {kind = T.NormL2, axes = NONE, keepdims = false} (!w))
                  val isBreak = hNext <= 1.0e~13 * wNorm0 orelse hNext <= 1.0e~300
                in
                  if isBreak then
                    (Array.update (hMat, (j + 1) * mMax + j, {re = 0.0, im = 0.0});
                     (j + 1, 0.0))
                  else
                    let
                      val invH = T.cast dt (T.scalar D.f64 (1.0 / hNext))
                    in
                      Array.update (hMat, (j + 1) * mMax + j, {re = hNext, im = 0.0});
                      Array.update (vBasis, j + 1, T.mul (invH, !w));
                      if j + 1 >= mMax then (mMax, hNext)
                      else step (j + 1)
                    end
                end
            in
              if startJ >= mMax then (mMax, 0.0)
              else step startJ
            end

          fun runArnoldi (vStart : 'a T.t, mMax : int) =
            let
              val beta0 = T.item (T.norm {kind = T.NormL2, axes = NONE, keepdims = false} vStart)
            in
              if beta0 <= 1.0e~300 then (0, Array.array (0, T.zeros dt [nr]), Array.array (0, {re = 0.0, im = 0.0}), 0.0, 0.0)
              else
                let
                  val _ = S.validateDenseBytes L.default D.c128 (mMax + 1, mMax)
                  val invB = T.cast dt (T.scalar D.f64 (1.0 / beta0))
                  val vBasis = Array.array (mMax + 1, T.zeros dt [nr])
                  val () = Array.update (vBasis, 0, T.mul (invB, vStart))
                  val hMat = Array.array ((mMax + 1) * mMax, {re = 0.0, im = 0.0})
                  val (mActual, hSub) = arnoldiContinue (vBasis, hMat, 0, mMax)
                in
                  (mActual, vBasis, hMat, beta0, hSub)
                end
            end

          fun extendArnoldi (vPrev : 'a T.t array, hPrev : D.complex128 array,
                             mPrev : int, mStridePrev : int, mTarget : int) =
            let
              val _ = S.validateDenseBytes L.default D.c128 (mTarget + 1, mTarget)
              val vBasis = Array.array (mTarget + 1, T.zeros dt [nr])
              val hMat = Array.array ((mTarget + 1) * mTarget, {re = 0.0, im = 0.0})
              fun cpV i =
                if i > mPrev then ()
                else (Array.update (vBasis, i, Array.sub (vPrev, i)); cpV (i + 1))
              fun cpH (i, j) =
                if i > mPrev then ()
                else if j >= mPrev then cpH (i + 1, 0)
                else
                  (Array.update (hMat, i * mTarget + j, Array.sub (hPrev, i * mStridePrev + j));
                   cpH (i, j + 1))
              val () = cpV 0
              val () = cpH (0, 0)
              val (mActual, hSub) = arnoldiContinue (vBasis, hMat, mPrev, mTarget)
            in
              (mActual, vBasis, hMat, hSub)
            end

          fun evalOnBasis (mActual : int, mStride : int, vBasis : 'a T.t array,
                           hMat : D.complex128 array, beta0 : real, hSub : real, tStep : real) =
            let
              val hTen = T.fromVector D.c128 ([mActual, mActual], Vector.tabulate (mActual * mActual, fn p =>
                let val i = p div mActual; val j = p mod mActual
                in Array.sub (hMat, i * mStride + j) end))
              val fH = evalSmallMatFn (fnSpec, tStep, hTen, mActual)
              val fV = T.toVector (T.contiguous fH)
              val acc = Array.array (nr, {re = 0.0, im = 0.0})
              fun combine i =
                if i >= mActual then ()
                else
                  let
                    val {re = cr, im = ci} = Vector.sub (fV, i * mActual + 0)
                    val vi = toC128Vec (Array.sub (vBasis, i))
                    fun addR r =
                      if r >= nr then ()
                      else
                        let
                          val {re = vr, im = vi0} = Vector.sub (vi, r)
                          val {re = ar, im = ai} = Array.sub (acc, r)
                          val (pr, pi) = cMul (cr * beta0, ci * beta0, vr, vi0)
                        in
                          Array.update (acc, r, {re = ar + pr, im = ai + pi});
                          addR (r + 1)
                        end
                  in addR 0; combine (i + 1) end
              val () = combine 0
              val lastCoeff = Vector.sub (fV, (mActual - 1) * mActual + 0)
              val errEst =
                if mActual = nr orelse hSub <= 1.0e~300 then 0.0
                else
                  let
                    val baseErr = hSub * beta0 * cAbs (#re lastCoeff, #im lastCoeff)
                  in
                    case fnSpec of
                      Exp => Real.abs tStep * baseErr
                    | Phi _ => Real.abs tStep * baseErr
                    | _ => Real.max (1.0, Real.abs tStep) * baseErr
                  end
            in
              (fromC128Vec (Array.vector acc), errEst)
            end
        in
          case fnSpec of
            Exp =>
              (* Adaptive Expokit time-stepping when krylovDim < n and err > tol *)
              let
                val mMax = Int.min (#krylovDim opts, nr)
                fun stepTime (tCur, tEnd, vCur, stepsUsed, worstErr, prevTauOpt) =
                  let
                    val rem = tEnd - tCur
                    val remTol = 1.0e~15 * Real.max (1.0, Real.abs tEnd)
                  in
                    if Real.abs rem <= remTol then
                      (vCur, worstErr, true)
                    else
                      let
                        val (mActual, vBasis, hMat, beta0, hSub) = runArnoldi (vCur, mMax)
                      in
                        if mActual = 0 then (vCur, 0.0, true)
                        else if mActual = nr orelse hSub <= 1.0e~300 then
                          let val (resFull, errFull) = evalOnBasis (mActual, mMax, vBasis, hMat, beta0, hSub, rem)
                          in (resFull, Real.max (worstErr, errFull), true) end
                        else
                          let
                            val tauTry =
                              case prevTauOpt of
                                NONE => rem
                              | SOME pt =>
                                  let val cand = 1.25 * pt
                                  in if Real.abs rem <= Real.abs cand then rem else cand end
                            val (res0, err0) = evalOnBasis (mActual, mMax, vBasis, hMat, beta0, hSub, tauTry)
                          in
                            if err0 <= tol * Real.max (1.0, beta0) then
                              if Real.abs (rem - tauTry) <= remTol then
                                (res0, Real.max (worstErr, err0), true)
                              else if stepsUsed + 1 >= #maxRestarts opts then
                                (res0, Real.max (worstErr, err0), false)
                              else
                                stepTime (tCur + tauTry, tEnd, res0, stepsUsed + 1,
                                          Real.max (worstErr, err0), SOME tauTry)
                            else if stepsUsed + 1 >= #maxRestarts opts then
                              let val (resRem, errRem) = evalOnBasis (mActual, mMax, vBasis, hMat, beta0, hSub, rem)
                              in (resRem, Real.max (worstErr, errRem), false) end
                            else
                              (* Halve step tau until single step error <= tol or budget reached *)
                              let
                                fun findTau (tau, tries) =
                                  let
                                    val (resT, errT) = evalOnBasis (mActual, mMax, vBasis, hMat, beta0, hSub, tau)
                                  in
                                    if errT <= tol * Real.max (1.0, beta0) orelse tries >= 16 then (tau, resT, errT)
                                    else findTau (0.5 * tau, tries + 1)
                                  end
                                val (tauChosen, vNext, errT) = findTau (0.5 * tauTry, 0)
                              in
                                stepTime (tCur + tauChosen, tEnd, vNext, stepsUsed + 1,
                                          Real.max (worstErr, errT), SOME tauChosen)
                              end
                          end
                      end
                  end
                val (res, err, conv) = stepTime (0.0, t, v, 0, 0.0, NONE)
              in
                {result = res, errorEst = err, matvecs = !matvecs, converged = conv}
              end
          | _ =>
              (* Incrementally grow Krylov basis across restarts up to min(n, krylovDim * maxRestarts) *)
              let
                fun targetFor restartIdx =
                  let val mult = restartIdx + 1
                  in
                    if #krylovDim opts > nr div mult then nr
                    else Int.min (nr, #krylovDim opts * mult)
                  end
                fun tryDim (restartIdx, prevOpt) =
                  let
                    val mTarget = targetFor restartIdx
                    val (mActual, vBasis, hMat, beta0, hSub) =
                      case prevOpt of
                        NONE => runArnoldi (v, mTarget)
                      | SOME (vPrev, hPrev, mPrev, mStridePrev, b0) =>
                          let val (mA, vB, hM, hS) = extendArnoldi (vPrev, hPrev, mPrev, mStridePrev, mTarget)
                          in (mA, vB, hM, b0, hS) end
                    val (res, err) = evalOnBasis (mActual, mTarget, vBasis, hMat, beta0, hSub, t)
                    val conv = err <= tol * Real.max (1.0, vNorm)
                  in
                    if conv orelse mActual = nr orelse hSub <= 1.0e~300 orelse restartIdx + 1 >= #maxRestarts opts then
                      {result = res, errorEst = err, matvecs = !matvecs, converged = conv orelse mActual = nr orelse hSub <= 1.0e~300}
                    else
                      tryDim (restartIdx + 1, SOME (vBasis, hMat, mActual, mTarget, beta0))
                  end
              in
                tryDim (0, NONE)
              end
        end
    end
end
