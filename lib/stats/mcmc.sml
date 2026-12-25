(* Multi-chain Bayesian MCMC samplers: Stan-style windowed multinomial NUTS,
   fixed-step HMC, Haario-Saksman-Tamminen Adaptive MH, block/Metropolis-within-
   Gibbs, Neal Slice, Goodman-Weare Ensemble (`emcee`), and Tempered SMC.

   Implements: MCMC *)
structure Mcmc :> MCMC =
struct
  structure T = Tensor
  structure D = TensorDtype
  structure L = Lapack

  datatype mass_matrix =
      MassIdentity
    | MassDiagonal
    | MassDense

  type nuts_config = {
    nChains : int,
    nWarmup : int,
    nDraws : int,
    thin : int,
    targetAccept : real,
    maxTreeDepth : int,
    initStepSize : real option,
    massMatrix : mass_matrix,
    seed : Word64.word
  }

  type sample_stats = {
    lp : T.f64,
    divergent : T.mask,
    energy : T.f64,
    treeDepth : T.i64,
    acceptStat : T.f64,
    stepSize : T.f64
  }

  type inference_data = {
    nChains : int,
    nDraws : int,
    posterior : (string * T.f64) list,
    logLikelihood : T.f64 option,
    posteriorPredictive : (string * T.f64) list,
    sampleStats : sample_stats option
  }

  val defaultNutsConfig : nuts_config = {
    nChains = 4,
    nWarmup = 1000,
    nDraws = 1000,
    thin = 1,
    targetAccept = 0.8,
    maxTreeDepth = 10,
    initStepSize = NONE,
    massMatrix = MassDiagonal,
    seed = 0w42
  }

  val lim = StatsError.defaultLimits
  val twoPi = 2.0 * Math.pi

  fun translateBoundary (f : unit -> 'a) : 'a =
    f ()
    handle StatsError.Error e => raise StatsError.Error e
         | TensorError.TensorError {code, message} =>
             let
               val sc =
                 case code of
                   TensorError.NonFiniteInput => StatsError.NonFiniteInput
                 | TensorError.ShapeMismatch => StatsError.ShapeMismatch
                 | TensorError.InvalidShape => StatsError.ShapeMismatch
                 | TensorError.BroadcastError => StatsError.ShapeMismatch
                 | TensorError.NotPositiveDefinite => StatsError.SingularMatrix
                 | TensorError.SingularMatrix => StatsError.SingularMatrix
                 | TensorError.LimitExceeded => StatsError.LimitExceeded
                 | _ => StatsError.InvalidInput
             in
               StatsError.fail (sc, message)
             end
         | AutogradError.AutogradError {code, message} =>
             let
               val sc =
                 case code of
                   AutogradError.ShapeMismatch => StatsError.ShapeMismatch
                 | AutogradError.NonFiniteGradient => StatsError.NonFiniteInput
                 | _ => StatsError.InvalidInput
             in
               StatsError.fail (sc, message)
             end
         | MathError.Error {kind, msg, ...} =>
             let
               val sc =
                 case kind of
                   MathError.Singular => StatsError.SingularMatrix
                 | MathError.DimensionMismatch => StatsError.ShapeMismatch
                 | MathError.Budget => StatsError.LimitExceeded
                 | MathError.Precision => StatsError.ConvergenceFailure
                 | _ => StatsError.InvalidInput
             in
               StatsError.fail (sc, msg)
             end
         | Domain => StatsError.fail (StatsError.InvalidInput, "numerical domain error")
         | Subscript => StatsError.fail (StatsError.ShapeMismatch, "index out of bounds")
         | Size => StatsError.fail (StatsError.LimitExceeded, "size limit exceeded")

  (* ---- Numeric & Vector Helpers ---- *)

  fun allFiniteVec (v : RealVector.vector) : bool =
    let
      val n = RealVector.length v
      fun loop i =
        if i >= n then true
        else if Real.isFinite (RealVector.sub (v, i)) then loop (i + 1)
        else false
    in
      loop 0
    end

  fun dotVec (a : RealVector.vector, b : RealVector.vector) : real =
    let
      val n = RealVector.length a
      fun loop (i, acc) =
        if i >= n then acc
        else loop (i + 1, acc + RealVector.sub (a, i) * RealVector.sub (b, i))
    in
      loop (0, 0.0)
    end

  fun vecAdd (a : RealVector.vector, b : RealVector.vector) : RealVector.vector =
    RealVector.tabulate (RealVector.length a, fn i =>
      RealVector.sub (a, i) + RealVector.sub (b, i))

  fun vecAddScaled (a : RealVector.vector, s : real, b : RealVector.vector) : RealVector.vector =
    RealVector.tabulate (RealVector.length a, fn i =>
      RealVector.sub (a, i) + s * RealVector.sub (b, i))

  fun logSumExp2 (a : real, b : real) : real =
    if Real.== (a, Real.negInf) then b
    else if Real.== (b, Real.negInf) then a
    else
      let val m = Real.max (a, b)
      in m + Math.ln (Math.exp (a - m) + Math.exp (b - m)) end

  fun randnPair (rng : Random.gen) : real * real * Random.gen =
    let
      val (u1Raw, rng1) = Random.real rng
      val (u2, rng2) = Random.real rng1
      val u1 = if u1Raw < 1.0e~300 then 1.0e~300 else u1Raw
      val r = Math.sqrt (~2.0 * Math.ln u1)
      val theta = twoPi * u2
    in
      (r * Math.cos theta, r * Math.sin theta, rng2)
    end

  fun randn (rng : Random.gen) : real * Random.gen =
    let val (z1, _, rng') = randnPair rng
    in (z1, rng') end

  fun randnVec (d : int, rng : Random.gen) : RealVector.vector * Random.gen =
    let
      val arr = RealArray.array (d, 0.0)
      fun loop (i, r) =
        if i >= d then r
        else if i + 1 < d then
          let val (z1, z2, r') = randnPair r
          in
            RealArray.update (arr, i, z1);
            RealArray.update (arr, i + 1, z2);
            loop (i + 2, r')
          end
        else
          let val (z1, r') = randn r
          in
            RealArray.update (arr, i, z1);
            r'
          end
      val rng' = loop (0, rng)
    in
      (RealArray.vector arr, rng')
    end

  fun splitChains (n : int, seed : Word64.word) : Random.gen vector =
    let
      val base = Random.fromSeed seed
      fun loop (i, g, acc) =
        if i >= n then Vector.fromList (List.rev acc)
        else
          let val (gLeft, gRight) = Random.split g
          in loop (i + 1, gLeft, gRight :: acc) end
    in
      loop (0, base, [])
    end

  fun clamp (lo : real, hi : real, x : real) : real =
    if x < lo then lo else if x > hi then hi else x

  (* ---- Safe Model Evaluators & Initialization ---- *)

  fun safeEval (model : BayesModel.t, d : int, q : RealVector.vector)
    : (real * RealVector.vector) option =
    if not (allFiniteVec q) then NONE
    else
      let
        val (lp, gT) = BayesModel.evalUnconstrained model (T.fromRealVector ([d], q))
        val gv = T.toRealVector gT
      in
        if Real.isFinite lp andalso allFiniteVec gv then SOME (lp, gv)
        else NONE
      end
      handle StatsError.Error _ => NONE

  fun safeEvalLogp (model : BayesModel.t, d : int, q : RealVector.vector) : real option =
    case safeEval (model, d, q) of
      SOME (lp, _) => SOME lp
    | NONE => NONE

  fun initChainState (model : BayesModel.t, d : int, rng : Random.gen)
    : (RealVector.vector * real * RealVector.vector) * Random.gen =
    let
      fun tryInit (attempt, radius, g) =
        if attempt >= 24 then
          let val qZero = RealVector.tabulate (d, fn _ => 0.0)
          in
            case safeEval (model, d, qZero) of
              SOME (lp, grad) => ((qZero, lp, grad), g)
            | NONE =>
                StatsError.fail (StatsError.InvalidInput,
                  "MCMC failed to find a valid finite initial point")
          end
        else
          let
            val arr = RealArray.array (d, 0.0)
            fun fill (i, r) =
              if i >= d then r
              else
                let val (u, r') = Random.real r
                in
                  RealArray.update (arr, i, (2.0 * u - 1.0) * radius);
                  fill (i + 1, r')
                end
            val g' = fill (0, g)
            val q = RealArray.vector arr
          in
            case safeEval (model, d, q) of
              SOME (lp, grad) => ((q, lp, grad), g')
            | NONE => tryInit (attempt + 1, radius * 0.5, g')
          end
    in
      tryInit (0, 2.0, rng)
    end

  (* ---- Validation Helpers ---- *)

  fun checkChainAndDrawCounts (name : string, nChains : int, nWarmup : int, nDraws : int, thin : int) : unit =
    if nChains < 1 then
      StatsError.fail (StatsError.InvalidConfig, name ^ ": nChains must be >= 1")
    else if nChains > #maxChains lim then
      StatsError.fail (StatsError.LimitExceeded, name ^ ": nChains exceeds maxChains limit")
    else if nWarmup < 0 then
      StatsError.fail (StatsError.InvalidConfig, name ^ ": nWarmup must be >= 0")
    else if nWarmup > #maxDraws lim then
      StatsError.fail (StatsError.LimitExceeded, name ^ ": nWarmup exceeds maxDraws limit")
    else if nDraws < 1 then
      StatsError.fail (StatsError.InvalidConfig, name ^ ": nDraws must be >= 1")
    else if nDraws > #maxDraws lim then
      StatsError.fail (StatsError.LimitExceeded, name ^ ": nDraws exceeds maxDraws limit")
    else if thin < 1 then
      StatsError.fail (StatsError.InvalidConfig, name ^ ": thin must be >= 1")
    else if IntInf.> (IntInf.* (IntInf.fromInt nChains, IntInf.fromInt nDraws),
                      IntInf.fromInt (#maxSamples lim)) then
      StatsError.fail (StatsError.LimitExceeded, name ^ ": total draws exceed maxSamples limit")
    else ()

  fun checkModelDim (model : BayesModel.t) : int =
    let val d = BayesModel.unconstrainedDim model
    in
      if d < 1 then
        StatsError.fail (StatsError.InvalidInput, "BayesModel unconstrained dimension must be >= 1")
      else d
    end

  (* ---- InferenceData Assembly ---- *)

  fun assembleBayesInferenceData (model : BayesModel.t,
                                  nChains : int,
                                  nDraws : int,
                                  samples : RealVector.vector vector vector,
                                  statsOpt : sample_stats option,
                                  rng : Random.gen) : inference_data =
    let
      val d = BayesModel.unconstrainedDim model
      val specs = BayesModel.paramSpecs model
      val totalDraws = nChains * nDraws
      val paramBufs =
        List.map (fn {name, bijector} =>
          let
            val cShp = Bijector.constrainedShape bijector
            val elemCnt = List.foldl op * 1 cShp
            val arr = RealArray.array (totalDraws * elemCnt, 0.0)
          in
            (name, cShp, elemCnt, arr)
          end
        ) specs
      val llBufRef : (int list * int * RealArray.array) option ref = ref NONE
      val ppBufsRef : (string * int list * int * RealArray.array) list option ref = ref NONE
      val rngRef = ref rng
      fun copySlice (src : T.f64, dst : RealArray.array, dstOff : int, len : int) : unit =
        let
          val sv = T.toRealVector src
          fun lp k =
            if k >= len then ()
            else (RealArray.update (dst, dstOff + k, RealVector.sub (sv, k)); lp (k + 1))
        in
          lp 0
        end
      fun processChain c =
        if c >= nChains then ()
        else
          let
            val chainVec = Vector.sub (samples, c)
            fun processDraw i =
              if i >= nDraws then ()
              else
                let
                  val drawIdx = c * nDraws + i
                  val uVec = Vector.sub (chainVec, i)
                  val uT = T.fromRealVector ([d], uVec)
                  val cPairs = BayesModel.constrain model uT
                  val () =
                    ListPair.appEq (fn ((_, cT), (_, _, elemCnt, arr)) =>
                      copySlice (cT, arr, drawIdx * elemCnt, elemCnt)
                    ) (cPairs, paramBufs)
                  val () =
                    case BayesModel.evalPointwiseLogLik model uT of
                      NONE => ()
                    | SOME llT =>
                        let
                          val llShp = T.shape llT
                          val llLen = T.size llT
                          val (_, _, arr) =
                            case !llBufRef of
                              SOME info => info
                            | NONE =>
                                let val info = (llShp, llLen, RealArray.array (totalDraws * llLen, 0.0))
                                in llBufRef := SOME info; info end
                        in
                          if T.size llT <> llLen then
                            StatsError.fail (StatsError.ShapeMismatch,
                              "pointwiseLogLik output shape changed across draws")
                          else copySlice (llT, arr, drawIdx * llLen, llLen)
                        end
                  val () =
                    case BayesModel.evalGenerated model (uT, !rngRef) of
                      NONE => ()
                    | SOME (genList, rng') =>
                        let
                          val () = rngRef := rng'
                          val bufs =
                            case !ppBufsRef of
                              SOME bs => bs
                            | NONE =>
                                let
                                  val bs =
                                    List.map (fn (nm, t) =>
                                      let
                                        val shp = T.shape t
                                        val cnt = T.size t
                                      in
                                        (nm, shp, cnt, RealArray.array (totalDraws * cnt, 0.0))
                                      end
                                    ) genList
                                in
                                  ppBufsRef := SOME bs; bs
                                end
                        in
                          if List.length genList <> List.length bufs then
                            StatsError.fail (StatsError.ShapeMismatch,
                              "generated quantities length changed across draws")
                          else
                            ListPair.appEq (fn ((_, t), (_, _, cnt, arr)) =>
                              if T.size t <> cnt then
                                StatsError.fail (StatsError.ShapeMismatch,
                                  "generated quantity shape changed across draws")
                              else copySlice (t, arr, drawIdx * cnt, cnt)
                            ) (genList, bufs)
                        end
                in
                  processDraw (i + 1)
                end
          in
            processDraw 0;
            processChain (c + 1)
          end
      val () = processChain 0
      val posterior =
        List.map (fn (name, cShp, _, arr) =>
          (name, T.fromRealVector ([nChains, nDraws] @ cShp, RealArray.vector arr))
        ) paramBufs
      val logLikelihood =
        case !llBufRef of
          NONE => NONE
        | SOME (llShp, _, arr) =>
            SOME (T.fromRealVector ([nChains, nDraws] @ llShp, RealArray.vector arr))
      val posteriorPredictive =
        case !ppBufsRef of
          NONE => []
        | SOME bufs =>
            List.map (fn (nm, shp, _, arr) =>
              (nm, T.fromRealVector ([nChains, nDraws] @ shp, RealArray.vector arr))
            ) bufs
    in
      {
        nChains = nChains,
        nDraws = nDraws,
        posterior = posterior,
        logLikelihood = logLikelihood,
        posteriorPredictive = posteriorPredictive,
        sampleStats = statsOpt
      }
    end

  (* ---- Mass Matrix & Welford Online Covariance ---- *)

  datatype inv_mass =
      InvIdentity of int
    | InvDiag of RealVector.vector
    | InvDense of {d : int, cov : RealVector.vector, cholL : RealVector.vector}

  fun sampleMomentum (im : inv_mass, rng : Random.gen) : RealVector.vector * Random.gen =
    let
      val d =
        case im of
          InvIdentity k => k
        | InvDiag v => RealVector.length v
        | InvDense {d, ...} => d
      val (z, rng') = randnVec (d, rng)
    in
      case im of
        InvIdentity _ => (z, rng')
      | InvDiag v =>
          (RealVector.tabulate (d, fn i =>
             RealVector.sub (z, i) / Math.sqrt (RealVector.sub (v, i))), rng')
      | InvDense {d, cholL, ...} =>
          (* Solve L^T p = z so Cov(p) = (L L^T)^{-1} = M. *)
          let
            val pArr = RealArray.array (d, 0.0)
            fun back i =
              if i < 0 then ()
              else
                let
                  fun sumUpper (j, acc) =
                    if j >= d then acc
                    else sumUpper (j + 1, acc + RealVector.sub (cholL, j * d + i) * RealArray.sub (pArr, j))
                  val diag = RealVector.sub (cholL, i * d + i)
                  val rhs = RealVector.sub (z, i) - sumUpper (i + 1, 0.0)
                in
                  RealArray.update (pArr, i, rhs / diag);
                  back (i - 1)
                end
            val () = back (d - 1)
          in
            (RealArray.vector pArr, rng')
          end
    end

  fun applyInvMass (im : inv_mass, p : RealVector.vector) : RealVector.vector =
    case im of
      InvIdentity _ => p
    | InvDiag v =>
        RealVector.tabulate (RealVector.length v, fn i =>
          RealVector.sub (v, i) * RealVector.sub (p, i))
    | InvDense {d, cov, ...} =>
        RealVector.tabulate (d, fn i =>
          let
            val rowOff = i * d
            fun loop (j, acc) =
              if j >= d then acc
              else loop (j + 1, acc + RealVector.sub (cov, rowOff + j) * RealVector.sub (p, j))
          in
            loop (0, 0.0)
          end)

  fun kineticEnergy (im : inv_mass, p : RealVector.vector) : real =
    case im of
      InvIdentity _ => 0.5 * dotVec (p, p)
    | InvDiag v =>
        let
          val d = RealVector.length v
          fun loop (i, acc) =
            if i >= d then 0.5 * acc
            else
              let val pi = RealVector.sub (p, i)
              in loop (i + 1, acc + RealVector.sub (v, i) * pi * pi) end
        in
          loop (0, 0.0)
        end
    | InvDense _ =>
        0.5 * dotVec (p, applyInvMass (im, p))

  type welford_state = {
    d : int,
    dense : bool,
    count : int ref,
    mean : RealArray.array,
    m2 : RealArray.array
  }

  fun newWelford (d : int, dense : bool) : welford_state = {
    d = d,
    dense = dense,
    count = ref 0,
    mean = RealArray.array (d, 0.0),
    m2 = RealArray.array (if dense then d * d else d, 0.0)
  }

  fun resetWelford (w : welford_state) : unit =
    let
      val n = RealArray.length (#m2 w)
      fun zArr (arr, k) =
        let
          fun loop i = if i >= k then () else (RealArray.update (arr, i, 0.0); loop (i + 1))
        in loop 0 end
    in
      #count w := 0;
      zArr (#mean w, #d w);
      zArr (#m2 w, n)
    end

  fun updateWelford (w : welford_state, q : RealVector.vector) : unit =
    let
      val d = #d w
      val nInt = !(#count w) + 1
      val n = Real.fromInt nInt
      val () = #count w := nInt
      val delta = RealArray.array (d, 0.0)
      val delta2 = RealArray.array (d, 0.0)
      fun updMean i =
        if i >= d then ()
        else
          let
            val qi = RealVector.sub (q, i)
            val mi = RealArray.sub (#mean w, i)
            val di = qi - mi
            val mi' = mi + di / n
            val di2 = qi - mi'
          in
            RealArray.update (delta, i, di);
            RealArray.update (#mean w, i, mi');
            RealArray.update (delta2, i, di2);
            updMean (i + 1)
          end
      val () = updMean 0
    in
      if #dense w then
        let
          fun updRow i =
            if i >= d then ()
            else
              let
                val di = RealArray.sub (delta, i)
                val rowOff = i * d
                fun updCol j =
                  if j > i then ()
                  else
                    let
                      val dj2 = RealArray.sub (delta2, j)
                      val idx = rowOff + j
                    in
                      RealArray.update (#m2 w, idx, RealArray.sub (#m2 w, idx) + di * dj2);
                      updCol (j + 1)
                    end
              in
                updCol 0;
                updRow (i + 1)
              end
        in
          updRow 0
        end
      else
        let
          fun updDiag i =
            if i >= d then ()
            else
              let
                val di = RealArray.sub (delta, i)
                val di2 = RealArray.sub (delta2, i)
              in
                RealArray.update (#m2 w, i, RealArray.sub (#m2 w, i) + di * di2);
                updDiag (i + 1)
              end
        in
          updDiag 0
        end
    end

  fun tryCholeskyWithJitter (d : int, symVec : RealVector.vector) : (RealVector.vector * RealVector.vector) option =
    let
      fun attempt (jitter, tries) =
        if tries > 8 then NONE
        else
          let
            val matVec =
              if Real.== (jitter, 0.0) then symVec
              else
                RealVector.tabulate (d * d, fn idx =>
                  if idx div d = idx mod d then RealVector.sub (symVec, idx) + jitter
                  else RealVector.sub (symVec, idx))
            val matT = T.fromRealVector ([d, d], matVec)
            val chol = L.cholesky {uplo = L.Lower} matT
            val cholV = T.toRealVector chol
          in
            if allFiniteVec cholV then SOME (matVec, cholV)
            else attempt (if Real.== (jitter, 0.0) then 1.0e~8 else jitter * 100.0, tries + 1)
          end
          handle _ => attempt (if Real.== (jitter, 0.0) then 1.0e~8 else jitter * 100.0, tries + 1)
    in
      attempt (0.0, 0)
    end

  fun extractInvMass (kind : mass_matrix, w : welford_state) : inv_mass =
    let
      val d = #d w
      val cnt = !(#count w)
    in
      if cnt < 2 then
        case kind of
          MassIdentity => InvIdentity d
        | MassDiagonal => InvDiag (RealVector.tabulate (d, fn _ => 1.0))
        | MassDense =>
            let
              val idVec = RealVector.tabulate (d * d, fn idx =>
                if idx div d = idx mod d then 1.0 else 0.0)
            in
              InvDense {d = d, cov = idVec, cholL = idVec}
            end
      else
        let
          val n = Real.fromInt cnt
          val denom = n - 1.0
          val w1 = n / (n + 5.0)
          val w2 = (5.0 / (n + 5.0)) * 1.0e~3
        in
          case kind of
            MassIdentity => InvIdentity d
          | MassDiagonal =>
              let
                val v = RealVector.tabulate (d, fn i =>
                  let
                    val s2 = RealArray.sub (#m2 w, i) / denom
                    val raw = w1 * s2 + w2
                  in
                    if Real.isFinite raw andalso raw > 1.0e~12 then raw else 1.0e~3
                  end)
              in
                InvDiag v
              end
          | MassDense =>
              let
                val covArr = RealArray.array (d * d, 0.0)
                fun fillSym i =
                  if i >= d then ()
                  else
                    let
                      fun fillJ j =
                        if j > i then ()
                        else
                          let
                            val s = RealArray.sub (#m2 w, i * d + j) / denom
                            val v = if i = j then w1 * s + w2 else w1 * s
                            val vSafe = if Real.isFinite v then v else (if i = j then 1.0e~3 else 0.0)
                          in
                            RealArray.update (covArr, i * d + j, vSafe);
                            RealArray.update (covArr, j * d + i, vSafe);
                            fillJ (j + 1)
                          end
                    in
                      fillJ 0;
                      fillSym (i + 1)
                    end
                val () = fillSym 0
                val covVec = RealArray.vector covArr
              in
                case tryCholeskyWithJitter (d, covVec) of
                  SOME (covFinal, cholL) => InvDense {d = d, cov = covFinal, cholL = cholL}
                | NONE =>
                    let
                      val diagV = RealVector.tabulate (d, fn i =>
                        let val v = RealVector.sub (covVec, i * d + i)
                        in if Real.isFinite v andalso v > 1.0e~12 then v else 1.0e~3 end)
                    in
                      InvDiag diagV
                    end
              end
        end
    end

  (* ---- Leapfrog & Dual-Averaging ---- *)

  type hmc_state = {
    q : RealVector.vector,
    p : RealVector.vector,
    lp : real,
    grad : RealVector.vector
  }

  fun leapfrogStep (model : BayesModel.t, d : int, im : inv_mass,
                    eps : real, dirSign : real, s : hmc_state) : hmc_state option =
    let
      val dt = dirSign * eps
      val pHalf = vecAddScaled (#p s, 0.5 * dt, #grad s)
      val vHalf = applyInvMass (im, pHalf)
      val qNext = vecAddScaled (#q s, dt, vHalf)
    in
      case safeEval (model, d, qNext) of
        NONE => NONE
      | SOME (lpNext, gNext) =>
          let val pNext = vecAddScaled (pHalf, 0.5 * dt, gNext)
          in
            if allFiniteVec pNext then
              SOME {q = qNext, p = pNext, lp = lpNext, grad = gNext}
            else NONE
          end
    end

  fun hamiltonian (im : inv_mass, s : hmc_state) : real =
    ~ (#lp s) + kineticEnergy (im, #p s)

  fun findReasonableEpsilon (model : BayesModel.t, d : int, im : inv_mass,
                             q0 : RealVector.vector, lp0 : real, grad0 : RealVector.vector,
                             rng : Random.gen) : real * Random.gen =
    let
      val (p0, rng') = sampleMomentum (im, rng)
      val s0 : hmc_state = {q = q0, p = p0, lp = lp0, grad = grad0}
      val h0 = hamiltonian (im, s0)
      fun evalAccept eps =
        case leapfrogStep (model, d, im, eps, 1.0, s0) of
          NONE => 0.0
        | SOME s1 =>
            let val dH = h0 - hamiltonian (im, s1)
            in if not (Real.isFinite dH) then 0.0 else Real.min (1.0, Math.exp dH) end
      val eps0 = 1.0
      val a0 = evalAccept eps0
      val dir = if a0 > 0.5 then 1.0 else ~1.0
      fun search (eps, k) =
        if k >= 40 then clamp (1.0e~7, 1.0e3, eps)
        else
          let
            val a = evalAccept eps
            val cond = if dir > 0.0 then a > 0.5 else a < 0.5
          in
            if cond then
              let val epsNext = if dir > 0.0 then eps * 2.0 else eps * 0.5
              in
                if epsNext < 1.0e~8 orelse epsNext > 1.0e4 then eps
                else search (epsNext, k + 1)
              end
            else clamp (1.0e~7, 1.0e3, eps)
          end
    in
      (search (eps0, 0), rng')
    end

  type da_state = {
    mu : real,
    gamma : real,
    t0 : real,
    kappa : real,
    delta : real,
    m : int ref,
    hBar : real ref,
    logEpsBar : real ref,
    logEps : real ref
  }

  fun newDaState (eps0 : real, targetAccept : real) : da_state = {
    mu = Math.ln (10.0 * eps0),
    gamma = 0.05,
    t0 = 10.0,
    kappa = 0.75,
    delta = targetAccept,
    m = ref 0,
    hBar = ref 0.0,
    logEpsBar = ref (Math.ln eps0),
    logEps = ref (Math.ln eps0)
  }

  fun resetDaState (da : da_state, eps0 : real) : da_state =
    newDaState (eps0, #delta da)

  fun updateDa (da : da_state, acceptStat : real) : real =
    let
      val mInt = !(#m da) + 1
      val () = #m da := mInt
      val mReal = Real.fromInt mInt
      val w = 1.0 / (mReal + #t0 da)
      val aClamped = clamp (0.0, 1.0, acceptStat)
      val hNew = (1.0 - w) * !(#hBar da) + w * (#delta da - aClamped)
      val () = #hBar da := hNew
      val logEpsNew = clamp (~20.0, 8.0, #mu da - (Math.sqrt mReal / #gamma da) * hNew)
      val () = #logEps da := logEpsNew
      val eta = Math.pow (mReal, ~ (#kappa da))
      val logEpsBarNew = eta * logEpsNew + (1.0 - eta) * !(#logEpsBar da)
      val () = #logEpsBar da := logEpsBarNew
    in
      Math.exp logEpsNew
    end

  (* ---- Multinomial NUTS Transition ---- *)

  type tree_res = {
    zMinus : hmc_state,
    zPlus : hmc_state,
    prop : hmc_state,
    logSumW : real,
    rho : RealVector.vector,
    sumAlpha : real,
    nAlpha : int,
    turning : bool,
    divergent : bool
  }

  fun isUTurn (im : inv_mass, pBeg : RealVector.vector, pEnd : RealVector.vector,
               rho : RealVector.vector) : bool =
    let
      val vBeg = applyInvMass (im, pBeg)
      val vEnd = applyInvMass (im, pEnd)
    in
      dotVec (vBeg, rho) <= 0.0 orelse dotVec (vEnd, rho) <= 0.0
    end

  fun buildNutsTree (model : BayesModel.t, d : int, im : inv_mass,
                     z : hmc_state, dirSign : real, depth : int,
                     eps : real, h0 : real, rng : Random.gen) : tree_res * Random.gen =
    if depth = 0 then
      case leapfrogStep (model, d, im, eps, dirSign, z) of
        NONE =>
          ({
            zMinus = z, zPlus = z, prop = z,
            logSumW = Real.negInf,
            rho = RealVector.tabulate (d, fn _ => 0.0),
            sumAlpha = 0.0, nAlpha = 1,
            turning = false, divergent = true
          }, rng)
      | SOME z' =>
          let
            val h' = hamiltonian (im, z')
            val deltaH = h' - h0
          in
            if not (Real.isFinite deltaH) orelse Real.abs deltaH > 1000.0 then
              ({
                zMinus = z', zPlus = z', prop = z',
                logSumW = Real.negInf,
                rho = #p z',
                sumAlpha = 0.0, nAlpha = 1,
                turning = false, divergent = true
              }, rng)
            else
              let
                val logW = ~deltaH
                val alpha = if deltaH <= 0.0 then 1.0 else Math.exp (~deltaH)
              in
                ({
                  zMinus = z', zPlus = z', prop = z',
                  logSumW = logW,
                  rho = #p z',
                  sumAlpha = alpha, nAlpha = 1,
                  turning = false, divergent = false
                }, rng)
              end
          end
    else
      let
        val (inner, rng1) = buildNutsTree (model, d, im, z, dirSign, depth - 1, eps, h0, rng)
      in
        if #divergent inner orelse #turning inner then (inner, rng1)
        else
          let
            val zStartOuter = if dirSign > 0.0 then #zPlus inner else #zMinus inner
            val (outer, rng2) =
              buildNutsTree (model, d, im, zStartOuter, dirSign, depth - 1, eps, h0, rng1)
            val combinedDiv = #divergent inner orelse #divergent outer
            val combinedAlpha = #sumAlpha inner + #sumAlpha outer
            val combinedNAlpha = #nAlpha inner + #nAlpha outer
          in
            if combinedDiv then
              ({
                zMinus = #zMinus inner, zPlus = #zPlus inner, prop = #prop inner,
                logSumW = #logSumW inner, rho = #rho inner,
                sumAlpha = combinedAlpha, nAlpha = combinedNAlpha,
                turning = #turning outer, divergent = true
              }, rng2)
            else
              let
                val combinedLogW = logSumExp2 (#logSumW inner, #logSumW outer)
                val acceptOuterProb = Math.exp (#logSumW outer - combinedLogW)
                val (u, rng3) = Random.real rng2
                val propChosen = if u < acceptOuterProb then #prop outer else #prop inner
                val (zMin, zMax) =
                  if dirSign > 0.0 then (#zMinus inner, #zPlus outer)
                  else (#zMinus outer, #zPlus inner)
                val combinedRho = vecAdd (#rho inner, #rho outer)
                val combinedTurn =
                  #turning outer orelse isUTurn (im, #p zMin, #p zMax, combinedRho)
              in
                ({
                  zMinus = zMin, zPlus = zMax, prop = propChosen,
                  logSumW = combinedLogW, rho = combinedRho,
                  sumAlpha = combinedAlpha, nAlpha = combinedNAlpha,
                  turning = combinedTurn, divergent = false
                }, rng3)
              end
          end
      end

  fun nutsStep (model : BayesModel.t, d : int, im : inv_mass,
                eps : real, maxTreeDepth : int,
                qCurr : RealVector.vector, lpCurr : real, gradCurr : RealVector.vector,
                rng : Random.gen)
    : {q : RealVector.vector, lp : real, grad : RealVector.vector,
       energy : real, treeDepth : int, acceptStat : real, divergent : bool} * Random.gen =
    let
      val (p0, rng1) = sampleMomentum (im, rng)
      val z0 : hmc_state = {q = qCurr, p = p0, lp = lpCurr, grad = gradCurr}
      val h0 = hamiltonian (im, z0)
      fun doubleLoop (depth : int, zMin : hmc_state, zMax : hmc_state,
                      prop : hmc_state, logWCurr : real, rhoCurr : RealVector.vector,
                      sumAlpha : real, nAlpha : int, divFlag : bool, r : Random.gen) =
        if depth >= maxTreeDepth then
          let
            val acceptAvg = if nAlpha > 0 then sumAlpha / Real.fromInt nAlpha else 0.0
            val energyOut = hamiltonian (im, prop)
          in
            ({q = #q prop, lp = #lp prop, grad = #grad prop,
              energy = energyOut, treeDepth = depth,
              acceptStat = acceptAvg, divergent = divFlag}, r)
          end
        else
          let
            val (uDir, r1) = Random.real r
            val dirSign = if uDir < 0.5 then ~1.0 else 1.0
            val zStart = if dirSign > 0.0 then zMax else zMin
            val (sub, r2) = buildNutsTree (model, d, im, zStart, dirSign, depth, eps, h0, r1)
            val sumA' = sumAlpha + #sumAlpha sub
            val nA' = nAlpha + #nAlpha sub
          in
            if #divergent sub then
              let
                val acceptAvg = if nA' > 0 then sumA' / Real.fromInt nA' else 0.0
                val energyOut = hamiltonian (im, prop)
              in
                ({q = #q prop, lp = #lp prop, grad = #grad prop,
                  energy = energyOut, treeDepth = depth,
                  acceptStat = acceptAvg, divergent = true}, r2)
              end
            else if #turning sub then
              let
                val acceptAvg = if nA' > 0 then sumA' / Real.fromInt nA' else 0.0
                val energyOut = hamiltonian (im, prop)
              in
                ({q = #q prop, lp = #lp prop, grad = #grad prop,
                  energy = energyOut, treeDepth = depth,
                  acceptStat = acceptAvg, divergent = divFlag}, r2)
              end
            else
              let
                val (zMin', zMax') =
                  if dirSign > 0.0 then (zMin, #zPlus sub) else (#zMinus sub, zMax)
                val rho' = vecAdd (rhoCurr, #rho sub)
                (* Biased progressive sampling (Betancourt 2017) *)
                val acceptSubProb =
                  if #logSumW sub >= logWCurr then 1.0
                  else Math.exp (#logSumW sub - logWCurr)
                val (uAcc, r3) = Random.real r2
                val prop' = if uAcc < acceptSubProb then #prop sub else prop
                val logW' = logSumExp2 (logWCurr, #logSumW sub)
                val depth' = depth + 1
              in
                if isUTurn (im, #p zMin', #p zMax', rho') then
                  let
                    val acceptAvg = if nA' > 0 then sumA' / Real.fromInt nA' else 0.0
                    val energyOut = hamiltonian (im, prop')
                  in
                    ({q = #q prop', lp = #lp prop', grad = #grad prop',
                      energy = energyOut, treeDepth = depth',
                      acceptStat = acceptAvg, divergent = divFlag}, r3)
                  end
                else
                  doubleLoop (depth', zMin', zMax', prop', logW', rho', sumA', nA', divFlag, r3)
              end
          end
    in
      doubleLoop (0, z0, z0, z0, 0.0, p0, 0.0, 0, false, rng1)
    end

  (* Stan 3-stage warmup window end-step predicate *)
  fun buildWarmupWindows (nWarmup : int) : int * int * int list =
    if nWarmup < 20 then (nWarmup, nWarmup, [])
    else
      let
        val initBuf =
          if nWarmup >= 150 then 75 else Int.max (1, (15 * nWarmup) div 100)
        val termBuf =
          if nWarmup >= 150 then 50 else Int.max (1, (10 * nWarmup) div 100)
        val slowStart = initBuf
        val slowEnd = nWarmup - termBuf
        val baseWin =
          if nWarmup >= 150 then 25 else Int.max (1, slowEnd - slowStart)
        fun mkWins (curStart, winSize, acc) =
          if curStart >= slowEnd then List.rev acc
          else
            let
              val nextEnd = curStart + winSize
              val nextNextEnd = nextEnd + 2 * winSize
            in
              if nextEnd >= slowEnd orelse nextNextEnd > slowEnd then
                List.rev (slowEnd :: acc)
              else
                mkWins (nextEnd, 2 * winSize, nextEnd :: acc)
            end
      in
        (slowStart, slowEnd, mkWins (slowStart, baseWin, []))
      end

  fun sampleNuts (cfg : nuts_config) (model : BayesModel.t) : inference_data =
    translateBoundary (fn () =>
      let
        val d = checkModelDim model
        val () = checkChainAndDrawCounts ("Mcmc.sampleNuts", #nChains cfg, #nWarmup cfg, #nDraws cfg, #thin cfg)
        val () =
          if not (Real.isFinite (#targetAccept cfg)) orelse
             #targetAccept cfg <= 0.0 orelse #targetAccept cfg >= 1.0 then
            StatsError.fail (StatsError.InvalidConfig, "Mcmc.sampleNuts: targetAccept must lie in (0, 1)")
          else if #maxTreeDepth cfg < 1 then
            StatsError.fail (StatsError.InvalidConfig, "Mcmc.sampleNuts: maxTreeDepth must be >= 1")
          else if #maxTreeDepth cfg > #maxTreeDepth lim then
            StatsError.fail (StatsError.LimitExceeded, "Mcmc.sampleNuts: maxTreeDepth exceeds limit")
          else
            case #initStepSize cfg of
              NONE => ()
            | SOME eps =>
                if not (Real.isFinite eps) orelse eps <= 0.0 then
                  StatsError.fail (StatsError.InvalidConfig, "Mcmc.sampleNuts: initStepSize must be > 0")
                else ()
        val nChains = #nChains cfg
        val nWarmup = #nWarmup cfg
        val nDraws = #nDraws cfg
        val thin = #thin cfg
        val totalDraws = nChains * nDraws
        val chainRngs = splitChains (nChains, #seed cfg)
        val (slowStart, slowEnd, windowEnds) = buildWarmupWindows nWarmup
        val adaptMass = (#massMatrix cfg <> MassIdentity) andalso nWarmup >= 20
        val denseMass = (#massMatrix cfg = MassDense)

        val lpArr = RealArray.array (totalDraws, 0.0)
        val divArr = Array.array (totalDraws, false)
        val energyArr = RealArray.array (totalDraws, 0.0)
        val depthArr = Array.array (totalDraws, Int64.fromInt 0)
        val acceptArr = RealArray.array (totalDraws, 0.0)
        val stepSizeArr = RealArray.array (nChains, 0.0)

        fun runChain c =
          let
            val rng0 = Vector.sub (chainRngs, c)
            val ((q0, lp0, g0), rng1) = initChainState (model, d, rng0)
            val im0 =
              case #massMatrix cfg of
                MassIdentity => InvIdentity d
              | MassDiagonal => InvDiag (RealVector.tabulate (d, fn _ => 1.0))
              | MassDense =>
                  let val idV = RealVector.tabulate (d * d, fn idx => if idx div d = idx mod d then 1.0 else 0.0)
                  in InvDense {d = d, cov = idV, cholL = idV} end
            val (eps0, rng2) =
              case #initStepSize cfg of
                SOME e => (e, rng1)
              | NONE => findReasonableEpsilon (model, d, im0, q0, lp0, g0, rng1)
            val da0 = newDaState (eps0, #targetAccept cfg)
            val welford = newWelford (d, denseMass)

            fun warmupLoop (step, q, lp, grad, im, eps, da, winsLeft, r) =
              if step >= nWarmup then
                let val finalEps = if nWarmup > 0 then Math.exp (!(#logEpsBar da)) else eps
                in (q, lp, grad, im, finalEps, r) end
              else
                let
                  val (res, r') = nutsStep (model, d, im, eps, #maxTreeDepth cfg, q, lp, grad, r)
                  val epsNext = updateDa (da, #acceptStat res)
                  val inSlowWindow = adaptMass andalso step >= slowStart andalso step < slowEnd
                  val () = if inSlowWindow then updateWelford (welford, #q res) else ()
                  val stepDone = step + 1
                  val (im', eps', da', winsLeft') =
                    case winsLeft of
                      wEnd :: wRest =>
                        if adaptMass andalso stepDone = wEnd then
                          let
                            val newIm = extractInvMass (#massMatrix cfg, welford)
                            val () = resetWelford welford
                            val epsAvg = Math.exp (!(#logEpsBar da))
                            val newDa = resetDaState (da, epsAvg)
                          in
                            (newIm, epsAvg, newDa, wRest)
                          end
                        else (im, epsNext, da, winsLeft)
                    | [] => (im, epsNext, da, [])
                in
                  warmupLoop (stepDone, #q res, #lp res, #grad res, im', eps', da', winsLeft', r')
                end

            val (qW, lpW, gW, imFinal, epsFinal, rng3) =
              warmupLoop (0, q0, lp0, g0, im0, eps0, da0, windowEnds, rng2)
            val () = RealArray.update (stepSizeArr, c, epsFinal)

            fun sampleLoop (drawIdx, q, lp, grad, r, accDraws) =
              if drawIdx >= nDraws then (Vector.fromList (List.rev accDraws), r)
              else
                let
                  fun thinLoop (k, qk, lpk, gk, lastResOpt, rk) =
                    if k >= thin then
                      let val res = Option.valOf lastResOpt
                      in (res, rk) end
                    else
                      let val (res, rk') = nutsStep (model, d, imFinal, epsFinal, #maxTreeDepth cfg, qk, lpk, gk, rk)
                      in thinLoop (k + 1, #q res, #lp res, #grad res, SOME res, rk') end
                  val (res, r') = thinLoop (0, q, lp, grad, NONE, r)
                  val flatIdx = c * nDraws + drawIdx
                in
                  RealArray.update (lpArr, flatIdx, #lp res);
                  Array.update (divArr, flatIdx, #divergent res);
                  RealArray.update (energyArr, flatIdx, #energy res);
                  Array.update (depthArr, flatIdx, Int64.fromInt (#treeDepth res));
                  RealArray.update (acceptArr, flatIdx, #acceptStat res);
                  sampleLoop (drawIdx + 1, #q res, #lp res, #grad res, r', #q res :: accDraws)
                end
            val (drawsVec, rng4) = sampleLoop (0, qW, lpW, gW, rng3, [])
          in
            (drawsVec, rng4)
          end

        val chainPairs = List.tabulate (nChains, runChain)
        val samples = Vector.fromList (List.map #1 chainPairs)
        val finalRng = #2 (List.last chainPairs)
        val stats : sample_stats = {
          lp = T.fromRealVector ([nChains, nDraws], RealArray.vector lpArr),
          divergent = T.fromVector D.bool ([nChains, nDraws], Array.vector divArr),
          energy = T.fromRealVector ([nChains, nDraws], RealArray.vector energyArr),
          treeDepth = T.fromVector D.i64 ([nChains, nDraws], Array.vector depthArr),
          acceptStat = T.fromRealVector ([nChains, nDraws], RealArray.vector acceptArr),
          stepSize = T.fromRealVector ([nChains], RealArray.vector stepSizeArr)
        }
      in
        assembleBayesInferenceData (model, nChains, nDraws, samples, SOME stats, finalRng)
      end)

  (* ---- Fixed-Step Symplectic HMC ---- *)

  fun sampleHmc {nChains : int, nWarmup : int, nDraws : int, stepSize : real,
                 nLeapfrog : int, massMatrix : mass_matrix, seed : Word64.word}
                (model : BayesModel.t) : inference_data =
    translateBoundary (fn () =>
      let
        val d = checkModelDim model
        val () = checkChainAndDrawCounts ("Mcmc.sampleHmc", nChains, nWarmup, nDraws, 1)
        val () =
          if not (Real.isFinite stepSize) orelse stepSize <= 0.0 then
            StatsError.fail (StatsError.InvalidConfig, "Mcmc.sampleHmc: stepSize must be > 0")
          else if nLeapfrog < 1 then
            StatsError.fail (StatsError.InvalidConfig, "Mcmc.sampleHmc: nLeapfrog must be >= 1")
          else if nLeapfrog > #maxIter lim then
            StatsError.fail (StatsError.LimitExceeded, "Mcmc.sampleHmc: nLeapfrog exceeds maxIter limit")
          else ()
        val totalDraws = nChains * nDraws
        val chainRngs = splitChains (nChains, seed)
        val denseMass = (massMatrix = MassDense)
        val adaptMass = (massMatrix <> MassIdentity) andalso nWarmup >= 20

        val lpArr = RealArray.array (totalDraws, 0.0)
        val divArr = Array.array (totalDraws, false)
        val energyArr = RealArray.array (totalDraws, 0.0)
        val depthArr = Array.array (totalDraws, Int64.fromInt nLeapfrog)
        val acceptArr = RealArray.array (totalDraws, 0.0)
        val stepSizeArr = RealArray.array (nChains, stepSize)

        fun hmcTransition (im, eps, qCurr, lpCurr, gradCurr, rng) =
          let
            val (p0, rng1) = sampleMomentum (im, rng)
            val s0 : hmc_state = {q = qCurr, p = p0, lp = lpCurr, grad = gradCurr}
            val h0 = hamiltonian (im, s0)
            fun lfLoop (k, sOpt) =
              if k >= nLeapfrog then sOpt
              else
                case sOpt of
                  NONE => NONE
                | SOME s => lfLoop (k + 1, leapfrogStep (model, d, im, eps, 1.0, s))
          in
            case lfLoop (0, SOME s0) of
              NONE =>
                ({q = qCurr, lp = lpCurr, grad = gradCurr, energy = h0,
                  acceptStat = 0.0, divergent = true}, rng1)
            | SOME sProp =>
                let
                  val hProp = hamiltonian (im, sProp)
                  val dH = hProp - h0
                in
                  if not (Real.isFinite dH) orelse Real.abs dH > 1000.0 then
                    ({q = qCurr, lp = lpCurr, grad = gradCurr, energy = h0,
                      acceptStat = 0.0, divergent = true}, rng1)
                  else
                    let
                      val alpha = if dH <= 0.0 then 1.0 else Math.exp (~dH)
                      val (u, rng2) = Random.real rng1
                    in
                      if u < alpha then
                        ({q = #q sProp, lp = #lp sProp, grad = #grad sProp, energy = hProp,
                          acceptStat = alpha, divergent = false}, rng2)
                      else
                        ({q = qCurr, lp = lpCurr, grad = gradCurr, energy = h0,
                          acceptStat = alpha, divergent = false}, rng2)
                    end
                end
          end

        fun runChain c =
          let
            val rng0 = Vector.sub (chainRngs, c)
            val ((q0, lp0, g0), rng1) = initChainState (model, d, rng0)
            val im0 =
              case massMatrix of
                MassIdentity => InvIdentity d
              | MassDiagonal => InvDiag (RealVector.tabulate (d, fn _ => 1.0))
              | MassDense =>
                  let val idV = RealVector.tabulate (d * d, fn idx => if idx div d = idx mod d then 1.0 else 0.0)
                  in InvDense {d = d, cov = idV, cholL = idV} end
            val da = newDaState (stepSize, 0.70)
            val welford = newWelford (d, denseMass)
            val massStart = nWarmup div 5
            val massEnd = (4 * nWarmup) div 5

            fun warmupLoop (step, q, lp, grad, im, eps, r) =
              if step >= nWarmup then
                let val epsFinal = if nWarmup > 0 then Math.exp (!(#logEpsBar da)) else eps
                in (q, lp, grad, im, epsFinal, r) end
              else
                let
                  val (res, r') = hmcTransition (im, eps, q, lp, grad, r)
                  val epsNext = updateDa (da, #acceptStat res)
                  val () =
                    if adaptMass andalso step >= massStart andalso step < massEnd then
                      updateWelford (welford, #q res)
                    else ()
                  val im' =
                    if adaptMass andalso step + 1 = massEnd then
                      extractInvMass (massMatrix, welford)
                    else im
                in
                  warmupLoop (step + 1, #q res, #lp res, #grad res, im', epsNext, r')
                end

            val (qW, lpW, gW, imFinal, epsFinal, rng2) =
              warmupLoop (0, q0, lp0, g0, im0, stepSize, rng1)
            val () = RealArray.update (stepSizeArr, c, epsFinal)

            fun sampleLoop (drawIdx, q, lp, grad, r, acc) =
              if drawIdx >= nDraws then (Vector.fromList (List.rev acc), r)
              else
                let
                  val (res, r') = hmcTransition (imFinal, epsFinal, q, lp, grad, r)
                  val flatIdx = c * nDraws + drawIdx
                in
                  RealArray.update (lpArr, flatIdx, #lp res);
                  Array.update (divArr, flatIdx, #divergent res);
                  RealArray.update (energyArr, flatIdx, #energy res);
                  RealArray.update (acceptArr, flatIdx, #acceptStat res);
                  sampleLoop (drawIdx + 1, #q res, #lp res, #grad res, r', #q res :: acc)
                end
            val (drawsVec, rng3) = sampleLoop (0, qW, lpW, gW, rng2, [])
          in
            (drawsVec, rng3)
          end

        val chainPairs = List.tabulate (nChains, runChain)
        val samples = Vector.fromList (List.map #1 chainPairs)
        val finalRng = #2 (List.last chainPairs)
        val stats : sample_stats = {
          lp = T.fromRealVector ([nChains, nDraws], RealArray.vector lpArr),
          divergent = T.fromVector D.bool ([nChains, nDraws], Array.vector divArr),
          energy = T.fromRealVector ([nChains, nDraws], RealArray.vector energyArr),
          treeDepth = T.fromVector D.i64 ([nChains, nDraws], Array.vector depthArr),
          acceptStat = T.fromRealVector ([nChains, nDraws], RealArray.vector acceptArr),
          stepSize = T.fromRealVector ([nChains], RealArray.vector stepSizeArr)
        }
      in
        assembleBayesInferenceData (model, nChains, nDraws, samples, SOME stats, finalRng)
      end)

  (* ---- Haario-Saksman-Tamminen Adaptive Random-Walk MH ---- *)

  fun matVecLower (d : int, lVec : RealVector.vector, z : RealVector.vector) : RealVector.vector =
    RealVector.tabulate (d, fn i =>
      let
        val rowOff = i * d
        fun loop (j, acc) =
          if j > i then acc
          else loop (j + 1, acc + RealVector.sub (lVec, rowOff + j) * RealVector.sub (z, j))
      in
        loop (0, 0.0)
      end)

  fun sampleAdaptiveMh {nChains : int, nWarmup : int, nDraws : int, thin : int,
                        initScale : real, seed : Word64.word}
                       (model : BayesModel.t) : inference_data =
    translateBoundary (fn () =>
      let
        val d = checkModelDim model
        val () = checkChainAndDrawCounts ("Mcmc.sampleAdaptiveMh", nChains, nWarmup, nDraws, thin)
        val () =
          if not (Real.isFinite initScale) orelse initScale <= 0.0 then
            StatsError.fail (StatsError.InvalidConfig, "Mcmc.sampleAdaptiveMh: initScale must be > 0")
          else ()
        val totalDraws = nChains * nDraws
        val chainRngs = splitChains (nChains, seed)
        val targetAcc = if d = 1 then 0.44 else 0.234
        val optSd = 2.38 / Math.sqrt (Real.fromInt d)
        val eyeChol = RealVector.tabulate (d * d, fn idx => if idx div d = idx mod d then 1.0 else 0.0)

        val lpArr = RealArray.array (totalDraws, 0.0)
        val divArr = Array.array (totalDraws, false)
        val energyArr = RealArray.array (totalDraws, 0.0)
        val depthArr = Array.array (totalDraws, Int64.fromInt 0)
        val acceptArr = RealArray.array (totalDraws, 0.0)
        val stepSizeArr = RealArray.array (nChains, initScale)

        fun runChain c =
          let
            val rng0 = Vector.sub (chainRngs, c)
            val ((q0, lp0, _), rng1) = initChainState (model, d, rng0)
            val welford = newWelford (d, true)
            val adaptAfter = Int.max (10, Int.min (nWarmup div 3, 5 * d))

            fun extractProposalChol (w : welford_state) : bool * RealVector.vector =
              let
                val cnt = !(#count w)
              in
                if cnt < 2 * d + 2 then (false, eyeChol)
                else
                  let
                    val denom = Real.fromInt (cnt - 1)
                    val covArr = RealArray.array (d * d, 0.0)
                    fun fill i =
                      if i >= d then ()
                      else
                        let
                          fun fillJ j =
                            if j > i then ()
                            else
                              let
                                val s = RealArray.sub (#m2 w, i * d + j) / denom
                                val v = if i = j then s + 1.0e~6 else s
                                val vSafe = if Real.isFinite v then v else (if i = j then 1.0e~3 else 0.0)
                              in
                                RealArray.update (covArr, i * d + j, vSafe);
                                RealArray.update (covArr, j * d + i, vSafe);
                                fillJ (j + 1)
                              end
                        in
                          fillJ 0;
                          fill (i + 1)
                        end
                    val () = fill 0
                    val covVec = RealArray.vector covArr
                  in
                    case tryCholeskyWithJitter (d, covVec) of
                      SOME (_, cholL) => (true, cholL)
                    | NONE => (false, eyeChol)
                  end
              end

            fun mhStep (q, lp, scale, cholL, r) =
              let
                val (z, r1) = randnVec (d, r)
                val step = matVecLower (d, cholL, z)
                val qProp = vecAddScaled (q, scale, step)
              in
                case safeEvalLogp (model, d, qProp) of
                  NONE => (q, lp, 0.0, r1)
                | SOME lpProp =>
                    let
                      val logA = lpProp - lp
                      val alpha = if logA >= 0.0 then 1.0 else Math.exp logA
                      val (u, r2) = Random.real r1
                    in
                      if u < alpha then (qProp, lpProp, alpha, r2)
                      else (q, lp, alpha, r2)
                    end
              end

            fun warmupLoop (step, q, lp, logScale, cholL, didAdapt, r) =
              if step >= nWarmup then (q, lp, Math.exp logScale, cholL, r)
              else
                let
                  val scale = Math.exp logScale
                  val (q', lp', alpha, r') = mhStep (q, lp, scale, cholL, r)
                  val () = updateWelford (welford, q')
                  val rmGain = 1.0 / Math.pow (Real.fromInt (step + 5), 0.6)
                  val logScale' = clamp (~15.0, 8.0, logScale + rmGain * (alpha - targetAcc))
                  val (didAdaptNow, cholL') =
                    if step + 1 >= adaptAfter andalso ((step + 1) mod 25 = 0 orelse step + 1 = nWarmup) then
                      extractProposalChol welford
                    else (didAdapt, cholL)
                  val logScaleNext =
                    if not didAdapt andalso didAdaptNow then Math.ln optSd
                    else logScale'
                in
                  warmupLoop (step + 1, q', lp', logScaleNext, cholL', didAdaptNow, r')
                end

            val (qW, lpW, finalScale, finalChol, rng2) =
              warmupLoop (0, q0, lp0, Math.ln initScale, eyeChol, false, rng1)
            val () = RealArray.update (stepSizeArr, c, finalScale)

            fun sampleLoop (drawIdx, q, lp, r, acc) =
              if drawIdx >= nDraws then (Vector.fromList (List.rev acc), r)
              else
                let
                  fun thinLoop (k, qk, lpk, lastA, rk) =
                    if k >= thin then (qk, lpk, lastA, rk)
                    else
                      let val (qk', lpk', ak, rk') = mhStep (qk, lpk, finalScale, finalChol, rk)
                      in thinLoop (k + 1, qk', lpk', ak, rk') end
                  val (q', lp', alpha, r') = thinLoop (0, q, lp, 0.0, r)
                  val flatIdx = c * nDraws + drawIdx
                in
                  RealArray.update (lpArr, flatIdx, lp');
                  RealArray.update (energyArr, flatIdx, ~lp');
                  RealArray.update (acceptArr, flatIdx, alpha);
                  sampleLoop (drawIdx + 1, q', lp', r', q' :: acc)
                end
            val (drawsVec, rng3) = sampleLoop (0, qW, lpW, rng2, [])
          in
            (drawsVec, rng3)
          end

        val chainPairs = List.tabulate (nChains, runChain)
        val samples = Vector.fromList (List.map #1 chainPairs)
        val finalRng = #2 (List.last chainPairs)
        val stats : sample_stats = {
          lp = T.fromRealVector ([nChains, nDraws], RealArray.vector lpArr),
          divergent = T.fromVector D.bool ([nChains, nDraws], Array.vector divArr),
          energy = T.fromRealVector ([nChains, nDraws], RealArray.vector energyArr),
          treeDepth = T.fromVector D.i64 ([nChains, nDraws], Array.vector depthArr),
          acceptStat = T.fromRealVector ([nChains, nDraws], RealArray.vector acceptArr),
          stepSize = T.fromRealVector ([nChains], RealArray.vector stepSizeArr)
        }
      in
        assembleBayesInferenceData (model, nChains, nDraws, samples, SOME stats, finalRng)
      end)

  (* ---- Block Gibbs / Metropolis-within-Gibbs ---- *)

  fun sampleGibbs {nChains : int, nWarmup : int, nDraws : int, thin : int,
                   blocks : (string * (T.f64 * Random.gen -> T.f64 * Random.gen)) list,
                   init : T.f64, seed : Word64.word} : inference_data =
    translateBoundary (fn () =>
      let
        val () = checkChainAndDrawCounts ("Mcmc.sampleGibbs", nChains, nWarmup, nDraws, thin)
        val () =
          if null blocks then
            StatsError.fail (StatsError.InvalidConfig, "Mcmc.sampleGibbs: blocks must be non-empty")
          else
            List.app (fn (nm, _) =>
              if nm = "" then
                StatsError.fail (StatsError.InvalidConfig, "Mcmc.sampleGibbs: block name cannot be empty")
              else ()
            ) blocks
        val initShp = T.shape init
        val initSize = T.size init
        val () =
          if initSize <= 0 then
            StatsError.fail (StatsError.EmptyData, "Mcmc.sampleGibbs: init must be non-empty")
          else if initSize > #maxFeatures lim then
            StatsError.fail (StatsError.LimitExceeded, "Mcmc.sampleGibbs: init size exceeds maxFeatures")
          else if not (allFiniteVec (T.toRealVector init)) then
            StatsError.fail (StatsError.NonFiniteInput, "Mcmc.sampleGibbs: init contains NaN or Inf")
          else ()
        val initC = T.contiguous init
        val chainRngs = splitChains (nChains, seed)
        val totalDraws = nChains * nDraws

        fun sweepBlocks (state : T.f64, rng : Random.gen) : T.f64 * Random.gen =
          List.foldl (fn ((nm, upd), (st, r)) =>
            let
              val (st', r') = upd (st, r)
              val () =
                if T.shape st' <> initShp then
                  StatsError.fail (StatsError.ShapeMismatch,
                    "Mcmc.sampleGibbs: block \"" ^ nm ^ "\" changed state shape")
                else if not (allFiniteVec (T.toRealVector st')) then
                  StatsError.fail (StatsError.NonFiniteInput,
                    "Mcmc.sampleGibbs: block \"" ^ nm ^ "\" produced non-finite state")
                else ()
            in
              (T.contiguous st', r')
            end
          ) (state, rng) blocks

        val singleBlock = (List.length blocks = 1)
        val perCoordBlocks =
          (not singleBlock) andalso (T.rank initC = 1) andalso (List.length blocks = initSize)
        fun hasUniqueNames [] = true
          | hasUniqueNames ((nm, _) :: rest) =
              not (List.exists (fn (nm2, _) => nm = nm2) rest) andalso hasUniqueNames rest
        val usePerCoord = perCoordBlocks andalso hasUniqueNames blocks

        val posteriorBufs =
          if singleBlock then
            [(#1 (hd blocks), initShp, initSize, RealArray.array (totalDraws * initSize, 0.0))]
          else if usePerCoord then
            List.map (fn (nm, _) => (nm, [1], 1, RealArray.array (totalDraws, 0.0))) blocks
          else
            [("state", initShp, initSize, RealArray.array (totalDraws * initSize, 0.0))]

        fun storeDraw (flatIdx : int, st : T.f64) : unit =
          let val sv = T.toRealVector st
          in
            if usePerCoord then
              let
                fun lp (_, []) = ()
                  | lp (j, (_, _, _, arr) :: rest) =
                      (RealArray.update (arr, flatIdx, RealVector.sub (sv, j));
                       lp (j + 1, rest))
              in
                lp (0, posteriorBufs)
              end
            else
              let
                val (_, _, cnt, arr) = hd posteriorBufs
                val off = flatIdx * cnt
                fun lp j =
                  if j >= cnt then ()
                  else (RealArray.update (arr, off + j, RealVector.sub (sv, j)); lp (j + 1))
              in
                lp 0
              end
          end

        fun runChain c =
          let
            val r0 = Vector.sub (chainRngs, c)
            fun warmup (k, st, r) =
              if k >= nWarmup then (st, r)
              else
                let val (st', r') = sweepBlocks (st, r)
                in warmup (k + 1, st', r') end
            val (stW, r1) = warmup (0, initC, r0)
            fun sampleLoop (drawIdx, st, r) =
              if drawIdx >= nDraws then ()
              else
                let
                  fun thinLoop (k, sk, rk) =
                    if k >= thin then (sk, rk)
                    else
                      let val (sk', rk') = sweepBlocks (sk, rk)
                      in thinLoop (k + 1, sk', rk') end
                  val (st', r') = thinLoop (0, st, r)
                in
                  storeDraw (c * nDraws + drawIdx, st');
                  sampleLoop (drawIdx + 1, st', r')
                end
          in
            sampleLoop (0, stW, r1)
          end

        val () =
          let
            fun lp c = if c >= nChains then () else (runChain c; lp (c + 1))
          in
            lp 0
          end
        val posterior =
          List.map (fn (nm, shp, _, arr) =>
            (nm, T.fromRealVector ([nChains, nDraws] @ shp, RealArray.vector arr))
          ) posteriorBufs
      in
        {
          nChains = nChains,
          nDraws = nDraws,
          posterior = posterior,
          logLikelihood = NONE,
          posteriorPredictive = [],
          sampleStats = NONE
        }
      end)

  (* ---- Neal Stepping-Out + Shrinkage Univariate Slice Sampler ---- *)

  fun sampleSlice {nChains : int, nWarmup : int, nDraws : int,
                   width : real, maxSteps : int, seed : Word64.word}
                  (model : BayesModel.t) : inference_data =
    translateBoundary (fn () =>
      let
        val d = checkModelDim model
        val () = checkChainAndDrawCounts ("Mcmc.sampleSlice", nChains, nWarmup, nDraws, 1)
        val () =
          if not (Real.isFinite width) orelse width <= 0.0 then
            StatsError.fail (StatsError.InvalidConfig, "Mcmc.sampleSlice: width must be > 0")
          else if maxSteps < 1 then
            StatsError.fail (StatsError.InvalidConfig, "Mcmc.sampleSlice: maxSteps must be >= 1")
          else if maxSteps > #maxIter lim then
            StatsError.fail (StatsError.LimitExceeded, "Mcmc.sampleSlice: maxSteps exceeds maxIter limit")
          else ()
        val totalDraws = nChains * nDraws
        val chainRngs = splitChains (nChains, seed)
        val lpArr = RealArray.array (totalDraws, 0.0)
        val divArr = Array.array (totalDraws, false)
        val energyArr = RealArray.array (totalDraws, 0.0)
        val depthArr = Array.array (totalDraws, Int64.fromInt 0)
        val acceptArr = RealArray.array (totalDraws, 1.0)
        val stepSizeArr = RealArray.array (nChains, width)

        fun sliceCoord (qArr : RealArray.array, i : int, lp0 : real, r : Random.gen)
          : real * Random.gen =
          let
            val x0 = RealArray.sub (qArr, i)
            val (uVertRaw, r1) = Random.real r
            val uVert = if uVertRaw < 1.0e~300 then 1.0e~300 else uVertRaw
            val logY = lp0 + Math.ln uVert
            val (uOff, r2) = Random.real r1
            val l0 = x0 - uOff * width
            val r0 = l0 + width
            val (uBudget, r3) = Random.real r2
            val jInit = Real.floor (Real.fromInt maxSteps * uBudget)
            val kInit = (maxSteps - 1) - jInit
            fun evalAt x =
              (RealArray.update (qArr, i, x);
               safeEvalLogp (model, d, RealArray.vector qArr))
            fun stepLeft (l, j) =
              if j <= 0 then l
              else
                case evalAt l of
                  SOME lv => if lv > logY then stepLeft (l - width, j - 1) else l
                | NONE => l
            val lBound = stepLeft (l0, jInit)
            fun stepRight (rb, k) =
              if k <= 0 then rb
              else
                case evalAt rb of
                  SOME rv => if rv > logY then stepRight (rb + width, k - 1) else rb
                | NONE => rb
            val rBound = stepRight (r0, kInit)
            val tolDeg = 1.0e~14 * Real.max (1.0, Real.abs x0)
            fun shrink (l, rb, iter, rg) =
              if iter >= 200 orelse (rb - l) <= tolDeg then
                (RealArray.update (qArr, i, x0); (lp0, rg))
              else
                let
                  val (uDraw, rg') = Random.real rg
                  val x1 = l + uDraw * (rb - l)
                in
                  case evalAt x1 of
                    SOME lp1 =>
                      if lp1 >= logY then (lp1, rg')
                      else if x1 < x0 then shrink (x1, rb, iter + 1, rg')
                      else shrink (l, x1, iter + 1, rg')
                  | NONE =>
                      if x1 < x0 then shrink (x1, rb, iter + 1, rg')
                      else shrink (l, x1, iter + 1, rg')
                end
          in
            shrink (lBound, rBound, 0, r3)
          end

        fun sweepSlice (q : RealVector.vector, lp : real, r : Random.gen)
          : RealVector.vector * real * Random.gen =
          let
            val qArr = RealArray.tabulate (d, fn i => RealVector.sub (q, i))
            fun coordLoop (i, curLp, rg) =
              if i >= d then (RealArray.vector qArr, curLp, rg)
              else
                let val (nextLp, rg') = sliceCoord (qArr, i, curLp, rg)
                in coordLoop (i + 1, nextLp, rg') end
          in
            coordLoop (0, lp, r)
          end

        fun runChain c =
          let
            val rng0 = Vector.sub (chainRngs, c)
            val ((q0, lp0, _), rng1) = initChainState (model, d, rng0)
            fun warmup (k, q, lp, r) =
              if k >= nWarmup then (q, lp, r)
              else
                let val (q', lp', r') = sweepSlice (q, lp, r)
                in warmup (k + 1, q', lp', r') end
            val (qW, lpW, rng2) = warmup (0, q0, lp0, rng1)
            fun sampleLoop (drawIdx, q, lp, r, acc) =
              if drawIdx >= nDraws then (Vector.fromList (List.rev acc), r)
              else
                let
                  val (q', lp', r') = sweepSlice (q, lp, r)
                  val flatIdx = c * nDraws + drawIdx
                in
                  RealArray.update (lpArr, flatIdx, lp');
                  RealArray.update (energyArr, flatIdx, ~lp');
                  sampleLoop (drawIdx + 1, q', lp', r', q' :: acc)
                end
            val (drawsVec, rng3) = sampleLoop (0, qW, lpW, rng2, [])
          in
            (drawsVec, rng3)
          end

        val chainPairs = List.tabulate (nChains, runChain)
        val samples = Vector.fromList (List.map #1 chainPairs)
        val finalRng = #2 (List.last chainPairs)
        val stats : sample_stats = {
          lp = T.fromRealVector ([nChains, nDraws], RealArray.vector lpArr),
          divergent = T.fromVector D.bool ([nChains, nDraws], Array.vector divArr),
          energy = T.fromRealVector ([nChains, nDraws], RealArray.vector energyArr),
          treeDepth = T.fromVector D.i64 ([nChains, nDraws], Array.vector depthArr),
          acceptStat = T.fromRealVector ([nChains, nDraws], RealArray.vector acceptArr),
          stepSize = T.fromRealVector ([nChains], RealArray.vector stepSizeArr)
        }
      in
        assembleBayesInferenceData (model, nChains, nDraws, samples, SOME stats, finalRng)
      end)

  (* ---- Goodman-Weare Affine-Invariant Ensemble Sampler (`emcee`) ---- *)

  fun sampleEnsemble {nWalkers : int, nWarmup : int, nDraws : int,
                      stretchA : real, seed : Word64.word}
                     (model : BayesModel.t) : inference_data =
    translateBoundary (fn () =>
      let
        val d = checkModelDim model
        val () =
          if nWalkers < 2 then
            StatsError.fail (StatsError.InvalidConfig, "Mcmc.sampleEnsemble: nWalkers must be >= 2")
          else if nWalkers > #maxChains lim then
            StatsError.fail (StatsError.LimitExceeded, "Mcmc.sampleEnsemble: nWalkers exceeds maxChains limit")
          else if nWarmup < 0 then
            StatsError.fail (StatsError.InvalidConfig, "Mcmc.sampleEnsemble: nWarmup must be >= 0")
          else if nWarmup > #maxDraws lim then
            StatsError.fail (StatsError.LimitExceeded, "Mcmc.sampleEnsemble: nWarmup exceeds maxDraws limit")
          else if nDraws < 1 then
            StatsError.fail (StatsError.InvalidConfig, "Mcmc.sampleEnsemble: nDraws must be >= 1")
          else if nDraws > #maxDraws lim then
            StatsError.fail (StatsError.LimitExceeded, "Mcmc.sampleEnsemble: nDraws exceeds maxDraws limit")
          else if not (Real.isFinite stretchA) orelse stretchA <= 1.0 then
            StatsError.fail (StatsError.InvalidConfig, "Mcmc.sampleEnsemble: stretchA must be > 1.0")
          else if IntInf.> (IntInf.* (IntInf.fromInt nWalkers, IntInf.fromInt nDraws),
                            IntInf.fromInt (#maxSamples lim)) then
            StatsError.fail (StatsError.LimitExceeded, "Mcmc.sampleEnsemble: total draws exceed maxSamples limit")
          else ()

        val half = nWalkers div 2
        val totalDraws = nWalkers * nDraws
        val rng0 = Random.fromSeed seed

        val walkersQ = Array.array (nWalkers, RealVector.tabulate (d, fn _ => 0.0))
        val walkersLp = RealArray.array (nWalkers, 0.0)
        val rngRef = ref rng0
        val () =
          let
            fun initW w =
              if w >= nWalkers then ()
              else
                let val ((qw, lpw, _), r') = initChainState (model, d, !rngRef)
                in
                  Array.update (walkersQ, w, qw);
                  RealArray.update (walkersLp, w, lpw);
                  rngRef := r';
                  initW (w + 1)
                end
          in
            initW 0
          end

        fun updateHalf (loIdx : int, hiIdx : int, compLo : int, compHi : int,
                        accSumRef : real ref, r : Random.gen) : Random.gen =
          let
            val compLen = compHi - compLo
            fun stepW (w, rg) =
              if w >= hiIdx then rg
              else
                let
                  val (jWord, rg1) = Random.below (Word64.fromInt compLen) rg
                  val j = compLo + Word64.toInt jWord
                  val qW = Array.sub (walkersQ, w)
                  val lpW = RealArray.sub (walkersLp, w)
                  val qJ = Array.sub (walkersQ, j)
                  val (uZ, rg2) = Random.real rg1
                  val t = (stretchA - 1.0) * uZ + 1.0
                  val z = (t * t) / stretchA
                  val qProp = RealVector.tabulate (d, fn i =>
                    let val xj = RealVector.sub (qJ, i)
                    in xj + z * (RealVector.sub (qW, i) - xj) end)
                in
                  case safeEvalLogp (model, d, qProp) of
                    NONE => stepW (w + 1, rg2)
                  | SOME lpProp =>
                      let
                        val logAlpha = Real.fromInt (d - 1) * Math.ln z + lpProp - lpW
                        val alpha = if logAlpha >= 0.0 then 1.0 else Math.exp logAlpha
                        val () = accSumRef := !accSumRef + alpha
                        val (uAcc, rg3) = Random.real rg2
                      in
                        if uAcc < alpha then
                          (Array.update (walkersQ, w, qProp);
                           RealArray.update (walkersLp, w, lpProp);
                           stepW (w + 1, rg3))
                        else stepW (w + 1, rg3)
                      end
                end
          in
            stepW (loIdx, r)
          end

        fun fullSweep (r : Random.gen) : real vector * Random.gen =
          let
            val accPerW = Array.array (nWalkers, 0.0)
            fun updateRange (lo, hi, cLo, cHi, rg) =
              let
                val cLen = cHi - cLo
                fun lp (w, rCur) =
                  if w >= hi then rCur
                  else
                    let
                      val (jWord, r1) = Random.below (Word64.fromInt cLen) rCur
                      val j = cLo + Word64.toInt jWord
                      val qW = Array.sub (walkersQ, w)
                      val lpW = RealArray.sub (walkersLp, w)
                      val qJ = Array.sub (walkersQ, j)
                      val (uZ, r2) = Random.real r1
                      val t = (stretchA - 1.0) * uZ + 1.0
                      val z = (t * t) / stretchA
                      val qProp = RealVector.tabulate (d, fn i =>
                        let val xj = RealVector.sub (qJ, i)
                        in xj + z * (RealVector.sub (qW, i) - xj) end)
                    in
                      case safeEvalLogp (model, d, qProp) of
                        NONE => lp (w + 1, r2)
                      | SOME lpProp =>
                          let
                            val logAlpha = Real.fromInt (d - 1) * Math.ln z + lpProp - lpW
                            val alpha = if logAlpha >= 0.0 then 1.0 else Math.exp logAlpha
                            val () = Array.update (accPerW, w, alpha)
                            val (uAcc, r3) = Random.real r2
                          in
                            if uAcc < alpha then
                              (Array.update (walkersQ, w, qProp);
                               RealArray.update (walkersLp, w, lpProp);
                               lp (w + 1, r3))
                            else lp (w + 1, r3)
                          end
                    end
              in
                lp (lo, rg)
              end
            val r1 = updateRange (0, half, half, nWalkers, r)
            val r2 = updateRange (half, nWalkers, 0, half, r1)
            val _ = updateHalf
          in
            (Array.vector accPerW, r2)
          end

        fun warmupLoop (k, r) =
          if k >= nWarmup then r
          else let val (_, r') = fullSweep r in warmupLoop (k + 1, r') end
        val rngAfterWarmup = warmupLoop (0, !rngRef)

        val lpArr = RealArray.array (totalDraws, 0.0)
        val divArr = Array.array (totalDraws, false)
        val energyArr = RealArray.array (totalDraws, 0.0)
        val depthArr = Array.array (totalDraws, Int64.fromInt 0)
        val acceptArr = RealArray.array (totalDraws, 0.0)
        val stepSizeArr = RealArray.array (nWalkers, stretchA)
        val drawLists = Array.array (nWalkers, ([] : RealVector.vector list))

        fun sampleLoop (drawIdx, r) =
          if drawIdx >= nDraws then r
          else
            let
              val (accVec, r') = fullSweep r
              fun recordW w =
                if w >= nWalkers then ()
                else
                  let
                    val flatIdx = w * nDraws + drawIdx
                    val lpw = RealArray.sub (walkersLp, w)
                    val qw = Array.sub (walkersQ, w)
                  in
                    RealArray.update (lpArr, flatIdx, lpw);
                    RealArray.update (energyArr, flatIdx, ~lpw);
                    RealArray.update (acceptArr, flatIdx, Vector.sub (accVec, w));
                    Array.update (drawLists, w, qw :: Array.sub (drawLists, w));
                    recordW (w + 1)
                  end
              val () = recordW 0
            in
              sampleLoop (drawIdx + 1, r')
            end
        val finalRng = sampleLoop (0, rngAfterWarmup)
        val samples = Vector.tabulate (nWalkers, fn w =>
          Vector.fromList (List.rev (Array.sub (drawLists, w))))
        val stats : sample_stats = {
          lp = T.fromRealVector ([nWalkers, nDraws], RealArray.vector lpArr),
          divergent = T.fromVector D.bool ([nWalkers, nDraws], Array.vector divArr),
          energy = T.fromRealVector ([nWalkers, nDraws], RealArray.vector energyArr),
          treeDepth = T.fromVector D.i64 ([nWalkers, nDraws], Array.vector depthArr),
          acceptStat = T.fromRealVector ([nWalkers, nDraws], RealArray.vector acceptArr),
          stepSize = T.fromRealVector ([nWalkers], RealArray.vector stepSizeArr)
        }
      in
        assembleBayesInferenceData (model, nWalkers, nDraws, samples, SOME stats, finalRng)
      end)

  (* ---- Adaptive Tempered Sequential Monte Carlo (SMC) ---- *)

  fun sampleSmc {nParticles : int, nMhSteps : int, essFraction : real, seed : Word64.word}
                {priorSample : Random.gen -> T.f64 * Random.gen,
                 priorLogProb : T.f64 -> real,
                 logLik : T.f64 -> real,
                 paramSpecs : BayesModel.param_spec list}
    : {idata : inference_data, logMarginalLik : real, temperatures : real vector} =
    translateBoundary (fn () =>
      let
        val () =
          if nParticles < 2 then
            StatsError.fail (StatsError.InvalidConfig, "Mcmc.sampleSmc: nParticles must be >= 2")
          else if nParticles > #maxDraws lim then
            StatsError.fail (StatsError.LimitExceeded, "Mcmc.sampleSmc: nParticles exceeds maxDraws limit")
          else if nMhSteps < 1 then
            StatsError.fail (StatsError.InvalidConfig, "Mcmc.sampleSmc: nMhSteps must be >= 1")
          else if nMhSteps > #maxIter lim then
            StatsError.fail (StatsError.LimitExceeded, "Mcmc.sampleSmc: nMhSteps exceeds maxIter limit")
          else if not (Real.isFinite essFraction) orelse essFraction <= 0.0 orelse essFraction >= 1.0 then
            StatsError.fail (StatsError.InvalidConfig, "Mcmc.sampleSmc: essFraction must lie in (0, 1)")
          else ()
        val pairs = List.map (fn {name, bijector} => (name, bijector)) paramSpecs
        val blockBij = Bijector.block pairs
        val d = Bijector.unconstrainedDim blockBij
        val () =
          if d < 1 then
            StatsError.fail (StatsError.InvalidInput, "Mcmc.sampleSmc: unconstrained dimension must be >= 1")
          else ()

        val rng0 = Random.fromSeed seed
        val partU = Array.array (nParticles, RealVector.tabulate (d, fn _ => 0.0))
        val partPrior = RealArray.array (nParticles, 0.0)
        val partLik = RealArray.array (nParticles, 0.0)

        fun evalState (uVec : RealVector.vector) : (real * real) option =
          if not (allFiniteVec uVec) then NONE
          else
            let
              val uT = T.fromRealVector ([d], uVec)
              val pr = priorLogProb uT
              val ll = logLik uT
            in
              if Real.isFinite pr andalso Real.isFinite ll then SOME (pr, ll)
              else NONE
            end
            handle StatsError.Error _ => NONE

        val rngRef = ref rng0
        val () =
          let
            fun initP i =
              if i >= nParticles then ()
              else
                let
                  val (uT, r') = priorSample (!rngRef)
                  val () = rngRef := r'
                  val () =
                    case T.shape uT of
                      [du] =>
                        if du <> d then
                          StatsError.fail (StatsError.ShapeMismatch,
                            "Mcmc.sampleSmc: priorSample shape mismatch")
                        else ()
                    | _ =>
                        StatsError.fail (StatsError.ShapeMismatch,
                          "Mcmc.sampleSmc: priorSample must return 1-D [D] tensor")
                  val uv = T.toRealVector uT
                  val () =
                    if not (allFiniteVec uv) then
                      StatsError.fail (StatsError.NonFiniteInput,
                        "Mcmc.sampleSmc: priorSample returned non-finite tensor")
                    else ()
                  val (pr, ll) =
                    case evalState uv of
                      SOME vals => vals
                    | NONE =>
                        StatsError.fail (StatsError.NonFiniteInput,
                          "Mcmc.sampleSmc: non-finite priorLogProb or logLik at prior sample")
                in
                  Array.update (partU, i, uv);
                  RealArray.update (partPrior, i, pr);
                  RealArray.update (partLik, i, ll);
                  initP (i + 1)
                end
          in
            initP 0
          end

        val targetEss = essFraction * Real.fromInt nParticles
        val optSd = 2.38 / Math.sqrt (Real.fromInt d)
        val eyeChol = RealVector.tabulate (d * d, fn idx => if idx div d = idx mod d then 1.0 else 0.0)

        fun logWeightsAndEss (deltaBeta : real) : real vector * real * real =
          let
            val nReal = Real.fromInt nParticles
            val maxW =
              let
                fun lp (i, m) =
                  if i >= nParticles then m
                  else lp (i + 1, Real.max (m, deltaBeta * RealArray.sub (partLik, i)))
              in
                lp (1, deltaBeta * RealArray.sub (partLik, 0))
              end
            val unnorm = RealArray.array (nParticles, 0.0)
            fun sumLoop (i, acc) =
              if i >= nParticles then acc
              else
                let val wi = Math.exp (deltaBeta * RealArray.sub (partLik, i) - maxW)
                in
                  RealArray.update (unnorm, i, wi);
                  sumLoop (i + 1, acc + wi)
                end
            val sumW = sumLoop (0, 0.0)
            val logMeanExp = maxW + Math.ln (sumW / nReal)
            val normW = Vector.tabulate (nParticles, fn i => RealArray.sub (unnorm, i) / sumW)
            val sumSq = Vector.foldl (fn (wi, acc) => acc + wi * wi) 0.0 normW
            val ess = if sumSq > 0.0 then 1.0 / sumSq else 1.0
          in
            (normW, logMeanExp, ess)
          end

        fun chooseDeltaBeta (beta : real) : real =
          let
            val maxStep = 1.0 - beta
            val (_, _, essFull) = logWeightsAndEss maxStep
          in
            if essFull >= targetEss then maxStep
            else
              let
                val res = Optimize.brent {
                  f = fn db => #3 (logWeightsAndEss db) - targetEss,
                  a = 0.0,
                  b = maxStep,
                  tol = 1.0e~10,
                  maxIter = 200
                }
              in
                clamp (1.0e~12, maxStep, #root res)
              end
              handle _ =>
                let
                  fun bisect (lo, hi, iter) =
                    if iter >= 60 then 0.5 * (lo + hi)
                    else
                      let
                        val mid = 0.5 * (lo + hi)
                        val (_, _, essMid) = logWeightsAndEss mid
                      in
                        if essMid >= targetEss then bisect (mid, hi, iter + 1)
                        else bisect (lo, mid, iter + 1)
                      end
                in
                  bisect (0.0, maxStep, 0)
                end
          end

        fun systematicResample (normW : real vector, rng : Random.gen) : int vector * Random.gen =
          let
            val nReal = Real.fromInt nParticles
            val (u0, rng') = Random.real rng
            val step = 1.0 / nReal
            val idxs = Array.array (nParticles, 0)
            fun lp (k, j, cdf) =
              if k >= nParticles then ()
              else
                let val target = (u0 + Real.fromInt k) * step
                in
                  let
                    fun adv (jj, c) =
                      if jj + 1 < nParticles andalso c < target then
                        adv (jj + 1, c + Vector.sub (normW, jj + 1))
                      else (jj, c)
                    val (j', cdf') = adv (j, cdf)
                  in
                    Array.update (idxs, k, j');
                    lp (k + 1, j', cdf')
                  end
                end
            val () = lp (0, 0, Vector.sub (normW, 0))
          in
            (Array.vector idxs, rng')
          end

        fun empiricalProposalChol () : RealVector.vector =
          let
            val nReal = Real.fromInt nParticles
            val meanArr = RealArray.array (d, 0.0)
            val () =
              let
                fun accP i =
                  if i >= nParticles then ()
                  else
                    let
                      val u = Array.sub (partU, i)
                      fun accD j =
                        if j >= d then ()
                        else (RealArray.update (meanArr, j, RealArray.sub (meanArr, j) + RealVector.sub (u, j));
                              accD (j + 1))
                    in
                      accD 0; accP (i + 1)
                    end
                val () = accP 0
                fun divD j =
                  if j >= d then ()
                  else (RealArray.update (meanArr, j, RealArray.sub (meanArr, j) / nReal); divD (j + 1))
              in
                divD 0
              end
            val covArr = RealArray.array (d * d, 0.0)
            val () =
              let
                fun accP i =
                  if i >= nParticles then ()
                  else
                    let
                      val u = Array.sub (partU, i)
                      fun rowR r =
                        if r >= d then ()
                        else
                          let
                            val dr = RealVector.sub (u, r) - RealArray.sub (meanArr, r)
                            fun colC c =
                              if c > r then ()
                              else
                                let
                                  val dc = RealVector.sub (u, c) - RealArray.sub (meanArr, c)
                                  val idx = r * d + c
                                in
                                  RealArray.update (covArr, idx, RealArray.sub (covArr, idx) + dr * dc);
                                  colC (c + 1)
                                end
                          in
                            colC 0; rowR (r + 1)
                          end
                    in
                      rowR 0; accP (i + 1)
                    end
                val () = accP 0
                val denom = nReal - 1.0
                fun normR r =
                  if r >= d then ()
                  else
                    let
                      fun normC c =
                        if c > r then ()
                        else
                          let
                            val v = RealArray.sub (covArr, r * d + c) / denom
                            val v' = if r = c then Real.max (1.0e~6, v) else v
                          in
                            RealArray.update (covArr, r * d + c, v');
                            RealArray.update (covArr, c * d + r, v');
                            normC (c + 1)
                          end
                    in
                      normC 0; normR (r + 1)
                    end
              in
                normR 0
              end
            val covVec = RealArray.vector covArr
          in
            case tryCholeskyWithJitter (d, covVec) of
              SOME (_, cholL) => cholL
            | NONE => eyeChol
          end

        fun mutateParticles (beta : real, cholL : RealVector.vector, rng : Random.gen)
          : real * Random.gen =
          let
            val accSumRef = ref 0.0
            fun stepP (i, r) =
              if i >= nParticles then r
              else
                let
                  fun mhLoop (m, u, pr, ll, rg) =
                    if m >= nMhSteps then (u, pr, ll, rg)
                    else
                      let
                        val (z, rg1) = randnVec (d, rg)
                        val propStep = matVecLower (d, cholL, z)
                        val uProp = vecAddScaled (u, optSd, propStep)
                      in
                        case evalState uProp of
                          NONE => mhLoop (m + 1, u, pr, ll, rg1)
                        | SOME (pr', ll') =>
                            let
                              val curPost = pr + beta * ll
                              val propPost = pr' + beta * ll'
                              val logA = propPost - curPost
                              val alpha = if logA >= 0.0 then 1.0 else Math.exp logA
                              val () = accSumRef := !accSumRef + alpha
                              val (uAcc, rg2) = Random.real rg1
                            in
                              if uAcc < alpha then mhLoop (m + 1, uProp, pr', ll', rg2)
                              else mhLoop (m + 1, u, pr, ll, rg2)
                            end
                      end
                  val (u', pr', ll', r') =
                    mhLoop (0, Array.sub (partU, i), RealArray.sub (partPrior, i),
                            RealArray.sub (partLik, i), r)
                in
                  Array.update (partU, i, u');
                  RealArray.update (partPrior, i, pr');
                  RealArray.update (partLik, i, ll');
                  stepP (i + 1, r')
                end
            val rng' = stepP (0, rng)
            val meanAcc = !accSumRef / Real.fromInt (nParticles * nMhSteps)
          in
            (meanAcc, rng')
          end

        fun smcLoop (beta : real, logZ : real, temps : real list, lastAcc : real, r : Random.gen)
          : real * real list * real * Random.gen =
          if beta >= 1.0 - 1.0e~12 then (logZ, List.rev temps, lastAcc, r)
          else
            let
              val db = chooseDeltaBeta beta
              val betaNext = if beta + db >= 1.0 - 1.0e~10 then 1.0 else beta + db
              val dbActual = betaNext - beta
              val (normW, logMeanExp, _) = logWeightsAndEss dbActual
              val logZ' = logZ + logMeanExp
              val (idxs, r1) = systematicResample (normW, r)
              val oldU = Vector.tabulate (nParticles, fn i => Array.sub (partU, i))
              val oldPrior = Vector.tabulate (nParticles, fn i => RealArray.sub (partPrior, i))
              val oldLik = Vector.tabulate (nParticles, fn i => RealArray.sub (partLik, i))
              val () =
                let
                  fun cp i =
                    if i >= nParticles then ()
                    else
                      let val src = Vector.sub (idxs, i)
                      in
                        Array.update (partU, i, Vector.sub (oldU, src));
                        RealArray.update (partPrior, i, Vector.sub (oldPrior, src));
                        RealArray.update (partLik, i, Vector.sub (oldLik, src));
                        cp (i + 1)
                      end
                in
                  cp 0
                end
              val cholL = empiricalProposalChol ()
              val (meanAcc, r2) = mutateParticles (betaNext, cholL, r1)
            in
              smcLoop (betaNext, logZ', betaNext :: temps, meanAcc, r2)
            end

        val (logZFinal, tempList, meanAccFinal, finalRng) = smcLoop (0.0, 0.0, [0.0], 1.0, !rngRef)
        val _ = finalRng

        (* Constrain final particles into inference_data with nChains = 1, nDraws = nParticles. *)
        fun buildSlices ([], _, acc) = List.rev acc
          | buildSlices ({name, bijector} :: rest, off, acc) =
              let
                val ud = Bijector.unconstrainedDim bijector
                val cShp = Bijector.constrainedShape bijector
                val cnt = List.foldl op * 1 cShp
                val arr = RealArray.array (nParticles * cnt, 0.0)
                fun cpP i =
                  if i >= nParticles then ()
                  else
                    let
                      val uv = Array.sub (partU, i)
                      val uSlice = RealVector.tabulate (ud, fn k => RealVector.sub (uv, off + k))
                      val cT = Bijector.forward bijector (T.fromRealVector ([ud], uSlice))
                      val cv = T.toRealVector cT
                      val baseOff = i * cnt
                      fun cpK k =
                        if k >= cnt then ()
                        else (RealArray.update (arr, baseOff + k, RealVector.sub (cv, k)); cpK (k + 1))
                    in
                      cpK 0; cpP (i + 1)
                    end
                val () = cpP 0
              in
                buildSlices (rest, off + ud,
                  (name, T.fromRealVector ([1, nParticles] @ cShp, RealArray.vector arr)) :: acc)
              end
        val posterior = buildSlices (paramSpecs, 0, [])
        val lpVec = RealVector.tabulate (nParticles, fn i =>
          RealArray.sub (partPrior, i) + RealArray.sub (partLik, i))
        val stats : sample_stats = {
          lp = T.fromRealVector ([1, nParticles], lpVec),
          divergent = T.fromVector D.bool ([1, nParticles], Vector.tabulate (nParticles, fn _ => false)),
          energy = T.fromRealVector ([1, nParticles], RealVector.map (fn x => ~x) lpVec),
          treeDepth = T.fromVector D.i64 ([1, nParticles], Vector.tabulate (nParticles, fn _ => Int64.fromInt nMhSteps)),
          acceptStat = T.fromRealVector ([1, nParticles], RealVector.tabulate (nParticles, fn _ => meanAccFinal)),
          stepSize = T.fromRealVector ([1], RealVector.fromList [optSd])
        }
        val idata : inference_data = {
          nChains = 1,
          nDraws = nParticles,
          posterior = posterior,
          logLikelihood = NONE,
          posteriorPredictive = [],
          sampleStats = SOME stats
        }
      in
        {idata = idata, logMarginalLik = logZFinal, temperatures = Vector.fromList tempList}
      end)
end
