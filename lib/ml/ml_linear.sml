(* Linear models for regression and classification, coordinate-descent sparse
   regularization paths, discriminant analysis, online SGD learners, and Naive
   Bayes classifiers with dense and sparse CSR support.

   Implements: ML_LINEAR *)
structure MlLinear :> ML_LINEAR =
struct
  (* ---- Configuration & Model Types ---- *)

  datatype penalty =
      PenaltyNone
    | PenaltyL2
    | PenaltyL1
    | PenaltyElasticNet of real

  datatype sgd_loss =
      SgdHinge
    | SgdLogLoss
    | SgdModifiedHuber
    | SgdSquaredError
    | SgdHuber of real

  datatype lda_solver =
      LdaSvd
    | LdaLsqr of real option

  type linear_reg_model = {
    coef : Tensor.f64,
    intercept : Tensor.f64,
    nFeatures : int,
    isMulti : bool
  }

  type ridge_model = {
    coef : Tensor.f64,
    intercept : Tensor.f64,
    alpha : real,
    nFeatures : int,
    isMulti : bool
  }

  type lasso_model = {
    coef : Tensor.f64,
    intercept : Tensor.f64,
    dualGap : real,
    nIter : int,
    nFeatures : int
  }

  type logistic_config = {
    penalty : penalty,
    c : real,
    fitIntercept : bool,
    tol : real,
    maxIter : int
  }

  type logistic_model = {
    classes : Tensor.i64,
    coef : Tensor.f64,
    intercept : Tensor.f64,
    nIter : int,
    nFeatures : int,
    isBinary : bool
  }

  type ridge_classifier_model = {
    classes : Tensor.i64,
    coef : Tensor.f64,
    intercept : Tensor.f64,
    alpha : real,
    nFeatures : int,
    isBinary : bool
  }

  type huber_model = {
    coef : Tensor.f64,
    intercept : real,
    scale : real,
    nFeatures : int
  }

  type quantile_model = {
    coef : Tensor.f64,
    intercept : real,
    nFeatures : int
  }

  type ransac_model = {
    coef : Tensor.f64,
    intercept : real,
    inliers : Tensor.mask,
    nFeatures : int
  }

  type kernel_ridge_model = {
    xTrain : Tensor.f64,
    dualCoef : Tensor.f64,
    kernel : string,
    gamma : real,
    degree : int,
    coef0 : real,
    nFeatures : int,
    isMulti : bool
  }

  type sgd_config = {
    loss : sgd_loss,
    penalty : penalty,
    alpha : real,
    eta0 : real,
    learningRate : string,
    fitIntercept : bool,
    maxIter : int,
    tol : real,
    seed : Word64.word
  }

  type sgd_classifier_model = {
    classes : Tensor.i64,
    coef : Tensor.f64,
    intercept : Tensor.f64,
    nFeatures : int,
    isBinary : bool,
    stepsDone : int,
    seedState : Word64.word
  }

  type sgd_regressor_model = {
    coef : Tensor.f64,
    intercept : real,
    nFeatures : int,
    stepsDone : int,
    seedState : Word64.word
  }

  type passive_aggressive_model = {
    classes : Tensor.i64,
    coef : Tensor.f64,
    intercept : Tensor.f64,
    nFeatures : int,
    isBinary : bool
  }

  type lda_model = {
    classes : Tensor.i64,
    coef : Tensor.f64,
    intercept : Tensor.f64,
    xMean : Tensor.f64,
    scalings : Tensor.f64,
    nComponents : int,
    nFeatures : int
  }

  type qda_class_stats = {
    mean : RealVector.vector,
    invSqrt : Tensor.f64,
    logDet : real,
    logPrior : real
  }

  type qda_model = {
    classes : Tensor.i64,
    stats : qda_class_stats vector,
    nFeatures : int
  }

  datatype nb_kind = NbGaussian | NbMultinomial | NbBernoulli | NbComplement

  type nb_model = {
    kind : nb_kind,
    classes : Tensor.i64,
    logPriors : Tensor.f64,
    featureStats : Tensor.f64,
    extra : Tensor.f64 option,
    binarize : real option,
    nFeatures : int,
    classCounts : RealVector.vector,
    rawVar : RealVector.vector,
    normComplement : bool
  }

  (* ---- Shared Validation & Linear Algebra Helpers ---- *)

  fun checkFiniteRv (name : string, rv : RealVector.vector) : unit =
    let
      val len = RealVector.length rv
      fun lp i =
        if i >= len then ()
        else
          let val v = RealVector.sub (rv, i)
          in
            if Real.isFinite v then lp (i + 1)
            else MlError.fail (MlError.NonFiniteInput, name ^ " contains non-finite value")
          end
    in
      lp 0
    end

  fun checkFiniteReal (name : string, v : real) : unit =
    if Real.isFinite v then ()
    else MlError.fail (MlError.NonFiniteInput, name ^ " must be finite")

  fun checkPositiveReal (name : string, v : real) : unit =
    if Real.isFinite v andalso v > 0.0 then ()
    else MlError.fail (MlError.InvalidConfig, name ^ " must be finite and positive")

  fun checkNonNegReal (name : string, v : real) : unit =
    if Real.isFinite v andalso v >= 0.0 then ()
    else MlError.fail (MlError.InvalidConfig, name ^ " must be finite and non-negative")

  fun checkMaxIter (name : string, m : int) : unit =
    if m < 1 then
      MlError.fail (MlError.InvalidConfig, name ^ " must be >= 1")
    else if m > #maxIter MlError.defaultLimits then
      MlError.fail (MlError.LimitExceeded, name ^ " exceeds defaultLimits.maxIter")
    else ()

  fun checkMatrixBytes (rows : int, cols : int, whereName : string) : unit =
    let
      val bytes = IntInf.* (IntInf.* (IntInf.fromInt rows, IntInf.fromInt cols), IntInf.fromInt 8)
    in
      if IntInf.> (bytes, #maxBytes MlError.defaultLimits) then
        MlError.fail (MlError.LimitExceeded,
          whereName ^ " matrix [" ^ Int.toString rows ^ ", " ^ Int.toString cols ^
          "] exceeds defaultLimits.maxBytes")
      else ()
    end

  fun sameRv (a : RealVector.vector, b : RealVector.vector) : bool =
    let
      val n = RealVector.length a
      fun lp i =
        if i >= n then true
        else if Real.== (RealVector.sub (a, i), RealVector.sub (b, i)) then lp (i + 1)
        else false
    in
      RealVector.length b = n andalso lp 0
    end

  fun validateDesign (d : MlMatrix.design) : int * int =
    case d of
      MlMatrix.Dense x => MlMatrix.validateDense2d {allowNaN = false} x
    | MlMatrix.Sparse a => MlMatrix.validateSparse a

  fun checkPredictFeatures (expectedP : int, actualP : int) : unit =
    if actualP <> expectedP then
      MlError.fail (MlError.ShapeMismatch,
        "expected " ^ Int.toString expectedP ^ " features, got " ^ Int.toString actualP)
    else ()

  fun checkTarget1dOr2d (n : int, y : Tensor.f64) : bool * int * Tensor.f64 =
    case Tensor.shape y of
      [m] =>
        let
          val () = MlMatrix.validateTarget1d (n, y)
          val _ = m
        in
          (false, 1, Tensor.reshape (Tensor.contiguous y, [n, 1]))
        end
    | [_, t] =>
        let
          val cols = MlMatrix.validateTarget2d (n, y)
          val _ = t
        in
          (true, cols, Tensor.contiguous y)
        end
    | s =>
        MlError.fail (MlError.ShapeMismatch,
          "expected 1-D or 2-D target tensor, got rank " ^ Int.toString (List.length s))

  fun checkUniqueClasses (classes : Tensor.i64) : Int64.int vector =
    case Tensor.shape classes of
      [k] =>
        if k <= 0 then
          MlError.fail (MlError.EmptyData, "classes must be non-empty")
        else if k > #maxClasses MlError.defaultLimits then
          MlError.fail (MlError.LimitExceeded, "class count exceeds maxClasses")
        else
          let
            val cv = Tensor.toVector classes
            val {values = uniq, ...} = Tensor.unique classes
          in
            if Tensor.size uniq <> k then
              MlError.fail (MlError.InvalidLabel, "classes must not contain duplicates")
            else cv
          end
    | s =>
        MlError.fail (MlError.ShapeMismatch,
          "classes must be 1-D, got rank " ^ Int.toString (List.length s))

  fun findClassIndex (cv : Int64.int vector, lbl : Int64.int) : int option =
    let
      val k = Vector.length cv
      fun lp i =
        if i >= k then NONE
        else if Vector.sub (cv, i) = lbl then SOME i
        else lp (i + 1)
    in
      lp 0
    end

  fun mapLabelsToIndices (cv : Int64.int vector, y : Tensor.i64) : int vector =
    let
      val yv = Tensor.toVector y
      val n = Vector.length yv
    in
      Vector.tabulate (n, fn i =>
        case findClassIndex (cv, Vector.sub (yv, i)) of
          SOME idx => idx
        | NONE => MlError.fail (MlError.InvalidLabel, "y contains unseen class label"))
    end

  fun linearScoresDesign (d : MlMatrix.design, w : Tensor.f64, b : Tensor.f64) : Tensor.f64 =
    (* w is [kOut, p], b is [kOut] *)
    let
      val base =
        case d of
          MlMatrix.Dense x =>
            Blas.gemm {
              transA = Blas.NoTrans,
              transB = Blas.Trans,
              alpha = 1.0,
              a = Tensor.contiguous x,
              b = w,
              beta = 0.0,
              c = NONE
            }
        | MlMatrix.Sparse a =>
            SparseMat.matMulDense (a, Tensor.transpose2d w)
      val kOut = Tensor.dim (b, 0)
    in
      Tensor.add (base, Tensor.reshape (b, [1, kOut]))
    end

  fun sigmoid (z : real) : real =
    if z >= 0.0 then 1.0 / (1.0 + Math.exp (~z))
    else
      let val ez = Math.exp z in ez / (1.0 + ez) end

  fun log1pScalar (x : real) : real =
    if not (Real.isFinite x) then Math.ln (1.0 + x)
    else
      let val u = 1.0 + x
      in if Real.== (u, 1.0) then x else Math.ln u * (x / (u - 1.0)) end

  fun softplusScalar (z : real) : real =
    if z >= 0.0 then z + log1pScalar (Math.exp (~z))
    else log1pScalar (Math.exp z)

  fun rvDot (a : RealVector.vector, b : RealVector.vector) : real =
    let
      val n = RealVector.length a
      fun lp (i, acc) =
        if i >= n then acc
        else lp (i + 1, acc + RealVector.sub (a, i) * RealVector.sub (b, i))
    in
      lp (0, 0.0)
    end

  fun sortRealArray (arr : RealArray.array, n : int) : unit =
    let
      fun swap (i, j) =
        let val t = RealArray.sub (arr, i)
        in RealArray.update (arr, i, RealArray.sub (arr, j)); RealArray.update (arr, j, t) end
      fun siftDown (root, endIdx) =
        let
          val left = 2 * root + 1
        in
          if left > endIdx then ()
          else
            let
              val right = left + 1
              val child =
                if right <= endIdx andalso RealArray.sub (arr, right) > RealArray.sub (arr, left) then right
                else left
            in
              if RealArray.sub (arr, root) < RealArray.sub (arr, child) then
                (swap (root, child); siftDown (child, endIdx))
              else ()
            end
        end
      fun heapify i =
        if i < 0 then () else (siftDown (i, n - 1); heapify (i - 1))
      fun drain endIdx =
        if endIdx <= 0 then ()
        else (swap (0, endIdx); siftDown (0, endIdx - 1); drain (endIdx - 1))
    in
      if n <= 1 then () else (heapify ((n - 2) div 2); drain (n - 1))
    end

  fun medianFromSlice (arr : RealArray.array, n : int) : real =
    let
      val copy = RealArray.tabulate (n, fn i => RealArray.sub (arr, i))
      val () = sortRealArray (copy, n)
    in
      if n mod 2 = 1 then RealArray.sub (copy, n div 2)
      else 0.5 * (RealArray.sub (copy, n div 2 - 1) + RealArray.sub (copy, n div 2))
    end

  fun madOfRv (rv : RealVector.vector) : real =
    let
      val n = RealVector.length rv
      val tmp = RealArray.tabulate (n, fn i => RealVector.sub (rv, i))
      val med = medianFromSlice (tmp, n)
      val devs = RealArray.tabulate (n, fn i => Real.abs (RealVector.sub (rv, i) - med))
    in
      medianFromSlice (devs, n)
    end

  fun permuteIndices (n : int, gen : Random.gen) : int vector * Random.gen =
    let
      val arr = Array.tabulate (n, fn i => i)
      fun lp (i, g) =
        if i <= 0 then (Array.vector arr, g)
        else
          let
            val (w, g') = Random.below (Word64.fromInt (i + 1)) g
            val j = Word64.toInt w
            val tmp = Array.sub (arr, i)
          in
            Array.update (arr, i, Array.sub (arr, j));
            Array.update (arr, j, tmp);
            lp (i - 1, g')
          end
    in
      lp (n - 1, gen)
    end

  fun validatePenalty (pen : penalty) : unit =
    case pen of
      PenaltyNone => ()
    | PenaltyL2 => ()
    | PenaltyL1 => ()
    | PenaltyElasticNet r =>
        if Real.isFinite r andalso r >= 0.0 andalso r <= 1.0 then ()
        else MlError.fail (MlError.InvalidConfig, "ElasticNet l1Ratio must be in [0, 1]")

  (* ---- LinearRegression ---- *)

  fun fitLinearRegressionWeighted ({fitIntercept} : {fitIntercept : bool})
                                  (x : Tensor.f64, y : Tensor.f64, wOpt : Tensor.f64 option)
                                  : linear_reg_model =
    let
      val (n, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val (isMulti, t, yMat) = checkTarget1dOr2d (n, y)
      val xc0 = Tensor.contiguous x
      val (xWork, yWork, xMeanOpt, yMeanOpt) =
        case wOpt of
          NONE =>
            if fitIntercept then
              let
                val xm = Tensor.mean {axes = SOME [0], keepdims = true} xc0
                val ym = Tensor.mean {axes = SOME [0], keepdims = true} yMat
              in
                (Tensor.sub (xc0, xm), Tensor.sub (yMat, ym), SOME xm, SOME ym)
              end
            else
              (xc0, yMat, NONE, NONE)
        | SOME _ =>
            let
              val w = MlMatrix.validateWeights (n, wOpt)
              val wCol = Tensor.reshape (w, [n, 1])
              val wSum = Tensor.item (Tensor.sum {axes = NONE, keepdims = false} w)
              val sw = Tensor.sqrt wCol
            in
              if fitIntercept then
                let
                  val xm = Tensor.div (Tensor.sum {axes = SOME [0], keepdims = true} (Tensor.mul (xc0, wCol)),
                                       Tensor.scalar TensorDtype.f64 wSum)
                  val ym = Tensor.div (Tensor.sum {axes = SOME [0], keepdims = true} (Tensor.mul (yMat, wCol)),
                                       Tensor.scalar TensorDtype.f64 wSum)
                  val xc = Tensor.mul (Tensor.sub (xc0, xm), sw)
                  val yc = Tensor.mul (Tensor.sub (yMat, ym), sw)
                in
                  (xc, yc, SOME xm, SOME ym)
                end
              else
                (Tensor.mul (xc0, sw), Tensor.mul (yMat, sw), NONE, NONE)
            end
      val {solution, ...} = Lapack.lstsq {rcond = NONE} (xWork, yWork)
      (* solution is [p, t] *)
      val coef2d = Tensor.contiguous (Tensor.transpose2d solution) (* [t, p] *)
      val interceptVec =
        case (xMeanOpt, yMeanOpt) of
          (SOME xm, SOME ym) =>
            let
              val xmS = Blas.matmul (xm, solution) (* [1, t] *)
            in
              Tensor.reshape (Tensor.sub (ym, xmS), [t])
            end
        | _ => Tensor.zeros TensorDtype.f64 [t]
      val coefOut =
        if isMulti then coef2d
        else Tensor.reshape (coef2d, [p])
    in
      {
        coef = coefOut,
        intercept = interceptVec,
        nFeatures = p,
        isMulti = isMulti
      }
    end

  fun fitLinearRegression cfg (x, y) = fitLinearRegressionWeighted cfg (x, y, NONE)

  fun predictLinearRegression (m : linear_reg_model) (x : Tensor.f64) : Tensor.f64 =
    let
      val (n, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val () = checkPredictFeatures (#nFeatures m, p)
      val xc = Tensor.contiguous x
    in
      if #isMulti m then
        let
          val t = Tensor.dim (#intercept m, 0)
          val prod = Blas.gemm {
            transA = Blas.NoTrans,
            transB = Blas.Trans,
            alpha = 1.0,
            a = xc,
            b = #coef m,
            beta = 0.0,
            c = NONE
          }
        in
          Tensor.add (prod, Tensor.reshape (#intercept m, [1, t]))
        end
      else
        let
          val pred = Blas.mv (xc, #coef m)
          val b = Tensor.get (#intercept m, [0])
        in
          Tensor.add (pred, Tensor.scalar TensorDtype.f64 b)
        end
    end

  fun linearRegParams (m : linear_reg_model) =
    {coef = #coef m, intercept = #intercept m}

  fun fromLinearRegSpec {coef, intercept} : linear_reg_model =
    let
      val cCont = Tensor.contiguous coef
      val iCont = Tensor.contiguous intercept
      val () = checkFiniteRv ("coef", Tensor.toRealVector cCont)
      val () = checkFiniteRv ("intercept", Tensor.toRealVector iCont)
    in
      case Tensor.shape cCont of
        [p] =>
          if p <= 0 orelse p > #maxFeatures MlError.defaultLimits then
            MlError.fail (MlError.InvalidInput, "invalid feature count in coef")
          else
            let
              val iSz = Tensor.size iCont
            in
              if iSz <> 1 then
                MlError.fail (MlError.ShapeMismatch, "intercept must have size 1 for 1-D coef")
              else
                {
                  coef = cCont,
                  intercept = Tensor.reshape (iCont, [1]),
                  nFeatures = p,
                  isMulti = false
                }
            end
      | [t, p] =>
          if p <= 0 orelse t <= 0 orelse p > #maxFeatures MlError.defaultLimits then
            MlError.fail (MlError.InvalidInput, "invalid shape in coef")
          else if Tensor.shape iCont <> [t] then
            MlError.fail (MlError.ShapeMismatch, "intercept length must match coef row count")
          else
            {
              coef = cCont,
              intercept = iCont,
              nFeatures = p,
              isMulti = true
            }
      | s =>
          MlError.fail (MlError.ShapeMismatch,
            "coef must be 1-D or 2-D, got rank " ^ Int.toString (List.length s))
    end

  (* ---- Ridge & RidgeCV ---- *)

  fun solveDenseRidgeMatrix (xc : Tensor.f64, yc : Tensor.f64, alpha : real) : Tensor.f64 =
    let
      val (n, p) = case Tensor.shape xc of [r, c] => (r, c) | _ => (0, 0)
    in
      if Real.== (alpha, 0.0) then
        #solution (Lapack.lstsq {rcond = NONE} (xc, yc))
      else if n >= p then
        let
          val () = checkMatrixBytes (p, p, "fitRidge")
          val xtx = Blas.gemm {
            transA = Blas.Trans,
            transB = Blas.NoTrans,
            alpha = 1.0,
            a = xc,
            b = xc,
            beta = 0.0,
            c = NONE
          }
          val regMat = Tensor.add (xtx, Tensor.mul (Tensor.identity TensorDtype.f64 p,
                                                   Tensor.scalar TensorDtype.f64 alpha))
          val rhs = Blas.gemm {
            transA = Blas.Trans,
            transB = Blas.NoTrans,
            alpha = 1.0,
            a = xc,
            b = yc,
            beta = 0.0,
            c = NONE
          }
        in
          (let val chol = Lapack.cholesky {uplo = Lapack.Lower} regMat
           in Lapack.choleskySolve {uplo = Lapack.Lower} (chol, rhs) end)
          handle TensorError.TensorError _ =>
            #solution (Lapack.lstsq {rcond = NONE} (regMat, rhs))
        end
      else
        let
          (* Dual ridge solve for p > n: (X X^T + alpha I) beta = y, W = X^T beta *)
          val () = checkMatrixBytes (n, n, "fitRidge dual")
          val xxt = Blas.gemm {
            transA = Blas.NoTrans,
            transB = Blas.Trans,
            alpha = 1.0,
            a = xc,
            b = xc,
            beta = 0.0,
            c = NONE
          }
          val regK = Tensor.add (xxt, Tensor.mul (Tensor.identity TensorDtype.f64 n,
                                                   Tensor.scalar TensorDtype.f64 alpha))
          val dual =
            (let val chol = Lapack.cholesky {uplo = Lapack.Lower} regK
             in Lapack.choleskySolve {uplo = Lapack.Lower} (chol, yc) end)
            handle TensorError.TensorError _ =>
              #solution (Lapack.lstsq {rcond = NONE} (regK, yc))
        in
          Blas.gemm {
            transA = Blas.Trans,
            transB = Blas.NoTrans,
            alpha = 1.0,
            a = xc,
            b = dual,
            beta = 0.0,
            c = NONE
          }
        end
    end

  fun solveSparseRidgeCg (a0 : SparseMat.f64, yMat : Tensor.f64,
                          alpha : real, fitIntercept : bool,
                          tol : real, maxIter : int, wOpt : Tensor.f64 option)
                         : Tensor.f64 * Tensor.f64 =
    let
      val a = SparseMat.toCsr a0
      val n = SparseMat.rows a
      val p = SparseMat.cols a
      val t = Tensor.dim (yMat, 1)
      val yRv = Tensor.toRealVector (Tensor.contiguous yMat)
      val wRv =
        case wOpt of
          NONE => RealVector.tabulate (n, fn _ => 1.0)
        | SOME wt => Tensor.toRealVector wt
      val wSum =
        let
          fun lp (i, acc) = if i >= n then acc else lp (i + 1, acc + RealVector.sub (wRv, i))
        in lp (0, 0.0) end
      val rp = SparseMat.rowPtr a
      val ci = SparseMat.colIdx a
      val vs = SparseMat.valuesReal a
      val xMeanRv =
        if fitIntercept then
          let
            val sums = RealArray.array (p, 0.0)
            fun rLp r =
              if r >= n then ()
              else
                let
                  val wr = RealVector.sub (wRv, r)
                  val s = Vector.sub (rp, r)
                  val e = Vector.sub (rp, r + 1)
                  fun kLp k =
                    if k >= e then ()
                    else
                      let val c = Vector.sub (ci, k)
                      in
                        RealArray.update (sums, c, RealArray.sub (sums, c) + wr * RealVector.sub (vs, k));
                        kLp (k + 1)
                      end
                in kLp s; rLp (r + 1) end
            val () = rLp 0
          in
            RealVector.tabulate (p, fn c => RealArray.sub (sums, c) / wSum)
          end
        else RealVector.tabulate (p, fn _ => 0.0)
      val yMeans = RealArray.array (t, 0.0)
      val () =
        if fitIntercept then
          let
            fun colLp col =
              if col >= t then ()
              else
                let
                  fun sumLp (i, acc) =
                    if i >= n then acc
                    else sumLp (i + 1, acc + RealVector.sub (wRv, i) * RealVector.sub (yRv, i * t + col))
                in
                  RealArray.update (yMeans, col, sumLp (0, 0.0) / wSum);
                  colLp (col + 1)
                end
          in
            colLp 0
          end
        else ()
      val alphaEff = if alpha <= 0.0 then 1.0e~12 else alpha
      (* Matrix-free CG for (Xc^T W Xc + alpha I) v = Xc^T W yc *)
      fun matVecNormal (v : RealArray.array, out : RealArray.array, tmpN : RealArray.array) : unit =
        let
          val meanDot =
            if fitIntercept then
              let
                fun lp (j, acc) =
                  if j >= p then acc
                  else lp (j + 1, acc + RealVector.sub (xMeanRv, j) * RealArray.sub (v, j))
              in lp (0, 0.0) end
            else 0.0
          val () =
            let
              fun rLp (r, sumWu) =
                if r >= n then
                  let
                    val uMean = if fitIntercept then sumWu else 0.0
                    fun zLp j =
                      if j >= p then ()
                      else
                        (RealArray.update (out, j, alphaEff * RealArray.sub (v, j)
                           - uMean * RealVector.sub (xMeanRv, j));
                         zLp (j + 1))
                  in
                    zLp 0
                  end
                else
                  let
                    val s = Vector.sub (rp, r)
                    val e = Vector.sub (rp, r + 1)
                    fun kLp (k, acc) =
                      if k >= e then acc
                      else kLp (k + 1, acc + RealVector.sub (vs, k) * RealArray.sub (v, Vector.sub (ci, k)))
                    val wu = RealVector.sub (wRv, r) * (kLp (s, 0.0) - meanDot)
                  in
                    RealArray.update (tmpN, r, wu);
                    rLp (r + 1, sumWu + wu)
                  end
            in
              rLp (0, 0.0)
            end
          fun xtLp r =
            if r >= n then ()
            else
              let
                val ur = RealArray.sub (tmpN, r)
                val s = Vector.sub (rp, r)
                val e = Vector.sub (rp, r + 1)
                fun kLp k =
                  if k >= e then ()
                  else
                    let val c = Vector.sub (ci, k)
                    in
                      RealArray.update (out, c, RealArray.sub (out, c) + RealVector.sub (vs, k) * ur);
                      kLp (k + 1)
                    end
              in
                kLp s;
                xtLp (r + 1)
              end
        in
          xtLp 0
        end
      val wOut = RealArray.array (t * p, 0.0)
      val bOut = RealArray.array (t, 0.0)
      val tmpN = RealArray.array (n, 0.0)
      val maxCg = Int.max (maxIter, Int.min (p + 50, 2000))
      fun solveCol col =
        let
          val ym = RealArray.sub (yMeans, col)
          val rhs = RealArray.array (p, 0.0)
          val () =
            let
              fun rLp (r, sumWy) =
                if r >= n then
                  if fitIntercept then
                    let
                      fun mLp j =
                        if j >= p then ()
                        else
                          (RealArray.update (rhs, j, RealArray.sub (rhs, j) - sumWy * RealVector.sub (xMeanRv, j));
                           mLp (j + 1))
                    in mLp 0 end
                  else ()
                else
                  let
                    val wyc = RealVector.sub (wRv, r) * (RealVector.sub (yRv, r * t + col) - ym)
                    val s = Vector.sub (rp, r)
                    val e = Vector.sub (rp, r + 1)
                    fun kLp k =
                      if k >= e then ()
                      else
                        let val c = Vector.sub (ci, k)
                        in
                          RealArray.update (rhs, c, RealArray.sub (rhs, c) + RealVector.sub (vs, k) * wyc);
                          kLp (k + 1)
                        end
                  in
                    kLp s;
                    rLp (r + 1, sumWy + wyc)
                  end
            in
              rLp (0, 0.0)
            end
          val xArr = RealArray.array (p, 0.0)
          val rArr = RealArray.tabulate (p, fn j => RealArray.sub (rhs, j))
          val pArr = RealArray.tabulate (p, fn j => RealArray.sub (rhs, j))
          val apArr = RealArray.array (p, 0.0)
          fun dotA (a1 : RealArray.array, a2 : RealArray.array) : real =
            let
              fun lp (j, acc) =
                if j >= p then acc
                else lp (j + 1, acc + RealArray.sub (a1, j) * RealArray.sub (a2, j))
            in lp (0, 0.0) end
          val rz0 = dotA (rArr, rArr)
          val tolSq = tol * tol * Real.max (1.0, rz0)
          fun cgLoop (iter, rz) =
            if rz <= tolSq orelse iter >= maxCg then ()
            else
              let
                val () = matVecNormal (pArr, apArr, tmpN)
                val pAp = dotA (pArr, apArr)
              in
                if not (Real.isFinite pAp) orelse pAp <= 1.0e~30 then ()
                else
                  let
                    val alphaCg = rz / pAp
                    fun upd (j, rzNew) =
                      if j >= p then rzNew
                      else
                        let
                          val rNew = RealArray.sub (rArr, j) - alphaCg * RealArray.sub (apArr, j)
                        in
                          RealArray.update (xArr, j, RealArray.sub (xArr, j) + alphaCg * RealArray.sub (pArr, j));
                          RealArray.update (rArr, j, rNew);
                          upd (j + 1, rzNew + rNew * rNew)
                        end
                    val rzNew = upd (0, 0.0)
                    val beta = rzNew / rz
                    fun updP j =
                      if j >= p then ()
                      else
                        (RealArray.update (pArr, j, RealArray.sub (rArr, j) + beta * RealArray.sub (pArr, j));
                         updP (j + 1))
                  in
                    updP 0;
                    cgLoop (iter + 1, rzNew)
                  end
              end
          val () = cgLoop (0, rz0)
          val wBase = col * p
          fun copyW (j, xMeanDotW) =
            if j >= p then xMeanDotW
            else
              let val wj = RealArray.sub (xArr, j)
              in
                RealArray.update (wOut, wBase + j, wj);
                copyW (j + 1, xMeanDotW + RealVector.sub (xMeanRv, j) * wj)
              end
          val dotMean = copyW (0, 0.0)
        in
          RealArray.update (bOut, col, if fitIntercept then ym - dotMean else 0.0)
        end
      val () =
        let
          fun lp col = if col >= t then () else (solveCol col; lp (col + 1))
        in lp 0 end
    in
      (Tensor.fromRealVector ([t, p], RealArray.vector wOut),
       Tensor.fromRealVector ([t], RealArray.vector bOut))
    end

  fun fitRidgeWeighted ({alpha, fitIntercept, tol, maxIter} : {alpha : real, fitIntercept : bool, tol : real, maxIter : int})
                       (d : MlMatrix.design, y : Tensor.f64, wOpt : Tensor.f64 option) : ridge_model =
    let
      val () = checkNonNegReal ("alpha", alpha)
      val () = checkPositiveReal ("tol", tol)
      val () = checkMaxIter ("maxIter", maxIter)
      val (n, p) = validateDesign d
      val (isMulti, t, yMat) = checkTarget1dOr2d (n, y)
    in
      case d of
        MlMatrix.Dense x =>
          let
            val xc0 = Tensor.contiguous x
            val (xWork, yWork, xMeanOpt, yMeanOpt) =
              case wOpt of
                NONE =>
                  if fitIntercept then
                    let
                      val xm = Tensor.mean {axes = SOME [0], keepdims = true} xc0
                      val ym = Tensor.mean {axes = SOME [0], keepdims = true} yMat
                    in
                      (Tensor.sub (xc0, xm), Tensor.sub (yMat, ym), SOME xm, SOME ym)
                    end
                  else (xc0, yMat, NONE, NONE)
              | SOME _ =>
                  let
                    val w = MlMatrix.validateWeights (n, wOpt)
                    val wCol = Tensor.reshape (w, [n, 1])
                    val wSum = Tensor.item (Tensor.sum {axes = NONE, keepdims = false} w)
                    val sw = Tensor.sqrt wCol
                  in
                    if fitIntercept then
                      let
                        val xm = Tensor.div (Tensor.sum {axes = SOME [0], keepdims = true} (Tensor.mul (xc0, wCol)),
                                             Tensor.scalar TensorDtype.f64 wSum)
                        val ym = Tensor.div (Tensor.sum {axes = SOME [0], keepdims = true} (Tensor.mul (yMat, wCol)),
                                             Tensor.scalar TensorDtype.f64 wSum)
                      in
                        (Tensor.mul (Tensor.sub (xc0, xm), sw),
                         Tensor.mul (Tensor.sub (yMat, ym), sw),
                         SOME xm, SOME ym)
                      end
                    else
                      (Tensor.mul (xc0, sw), Tensor.mul (yMat, sw), NONE, NONE)
                  end
            val sol = solveDenseRidgeMatrix (xWork, yWork, alpha)
            val coef2d = Tensor.contiguous (Tensor.transpose2d sol)
            val interceptVec =
              case (xMeanOpt, yMeanOpt) of
                (SOME xm, SOME ym) =>
                  Tensor.reshape (Tensor.sub (ym, Blas.matmul (xm, sol)), [t])
              | _ => Tensor.zeros TensorDtype.f64 [t]
            val coefOut = if isMulti then coef2d else Tensor.reshape (coef2d, [p])
          in
            {
              coef = coefOut,
              intercept = interceptVec,
              alpha = alpha,
              nFeatures = p,
              isMulti = isMulti
            }
          end
      | MlMatrix.Sparse a =>
          let
            val wUseOpt = Option.map (fn _ => MlMatrix.validateWeights (n, wOpt)) wOpt
            val (coef2d, interceptVec) =
              solveSparseRidgeCg (a, yMat, alpha, fitIntercept, tol, maxIter, wUseOpt)
            val coefOut = if isMulti then coef2d else Tensor.reshape (coef2d, [p])
          in
            {
              coef = coefOut,
              intercept = interceptVec,
              alpha = alpha,
              nFeatures = p,
              isMulti = isMulti
            }
          end
    end

  fun fitRidge cfg (d, y) = fitRidgeWeighted cfg (d, y, NONE)

  fun fitRidgeCv {alphas, fitIntercept} (x : Tensor.f64, y : Tensor.f64)
      : {model : ridge_model, bestAlpha : real, cvScores : real list} =
    let
      val () =
        if List.null alphas then
          MlError.fail (MlError.InvalidConfig, "alphas must be non-empty")
        else
          List.app (fn a => checkNonNegReal ("alpha", a)) alphas
      val (n, _) = MlMatrix.validateDense2d {allowNaN = false} x
      val (_, t, yMat) = checkTarget1dOr2d (n, y)
      val xc0 = Tensor.contiguous x
      val (xc, yc) =
        if fitIntercept then
          let
            val xm = Tensor.mean {axes = SOME [0], keepdims = true} xc0
            val ym = Tensor.mean {axes = SOME [0], keepdims = true} yMat
          in
            (Tensor.sub (xc0, xm), Tensor.sub (yMat, ym))
          end
        else (xc0, yMat)
      val {u, s, ...} = Lapack.svd {mode = Lapack.SvdReduced, algo = Lapack.SvdBidiagQr} xc
      val k = Tensor.size s
      val sRv = Tensor.toRealVector (Tensor.contiguous s)
      val uRv = Tensor.toRealVector (Tensor.contiguous u) (* [n, k] *)
      val utY = Blas.gemm {
        transA = Blas.Trans,
        transB = Blas.NoTrans,
        alpha = 1.0,
        a = u,
        b = yc,
        beta = 0.0,
        c = NONE
      } (* [k, t] *)
      val utYRv = Tensor.toRealVector (Tensor.contiguous utY)
      val ycRv = Tensor.toRealVector (Tensor.contiguous yc)
      val hOffset = if fitIntercept then 1.0 / Real.fromInt n else 0.0
      fun evalAlpha (a : real) : real =
        let
          val gDiag = RealVector.tabulate (k, fn j =>
            let
              val sj = RealVector.sub (sRv, j)
              val sj2 = sj * sj
              val den = sj2 + a
            in
              if den <= 0.0 then 0.0 else sj2 / den
            end)
          val totalSqErr = ref 0.0
          fun rowLp i =
            if i >= n then ()
            else
              let
                val uBase = i * k
                fun hDiag (j, acc) =
                  if j >= k then acc
                  else
                    let val uij = RealVector.sub (uRv, uBase + j)
                    in hDiag (j + 1, acc + RealVector.sub (gDiag, j) * uij * uij) end
                val hii = hOffset + hDiag (0, 0.0)
                val oneMinusH = 1.0 - hii
                val denom = if Real.abs oneMinusH < 1.0e~12 then 1.0e~12 else oneMinusH
                fun colLp col =
                  if col >= t then ()
                  else
                    let
                      fun predSum (j, acc) =
                        if j >= k then acc
                        else
                          predSum (j + 1, acc + RealVector.sub (uRv, uBase + j) *
                            RealVector.sub (gDiag, j) * RealVector.sub (utYRv, j * t + col))
                      val yHat = predSum (0, 0.0)
                      val resid = RealVector.sub (ycRv, i * t + col) - yHat
                      val looErr = resid / denom
                    in
                      totalSqErr := !totalSqErr + looErr * looErr;
                      colLp (col + 1)
                    end
              in
                colLp 0;
                rowLp (i + 1)
              end
          val () = rowLp 0
        in
          ~ (!totalSqErr / Real.fromInt (n * t))
        end
      val scores = List.map evalAlpha alphas
      val (bestA, _) =
        let
          fun pick ([a], [sc]) = (a, sc)
            | pick (a :: asRest, sc :: scRest) =
                let val (ba, bsc) = pick (asRest, scRest)
                in if sc >= bsc then (a, sc) else (ba, bsc) end
            | pick _ = (hd alphas, hd scores)
        in
          pick (alphas, scores)
        end
      val bestModel = fitRidge {alpha = bestA, fitIntercept = fitIntercept, tol = 1.0e~8, maxIter = 1000}
                        (MlMatrix.Dense x, y)
    in
      {model = bestModel, bestAlpha = bestA, cvScores = scores}
    end

  fun predictRidge (m : ridge_model) (d : MlMatrix.design) : Tensor.f64 =
    let
      val (n, p) = validateDesign d
      val () = checkPredictFeatures (#nFeatures m, p)
      val t = Tensor.dim (#intercept m, 0)
      val w2d = if #isMulti m then #coef m else Tensor.reshape (#coef m, [1, p])
      val out2d = linearScoresDesign (d, w2d, #intercept m)
    in
      if #isMulti m then out2d
      else Tensor.reshape (out2d, [n])
    end

  fun ridgeParams (m : ridge_model) =
    {coef = #coef m, intercept = #intercept m, alpha = #alpha m}

  fun fromRidgeSpec {coef, intercept, alpha} : ridge_model =
    let
      val () = checkNonNegReal ("alpha", alpha)
      val {coef = c, intercept = i, nFeatures = p, isMulti} =
        fromLinearRegSpec {coef = coef, intercept = intercept}
    in
      {
        coef = c,
        intercept = i,
        alpha = alpha,
        nFeatures = p,
        isMulti = isMulti
      }
    end

  (* ---- Lasso, ElasticNet, Paths & LARS ---- *)

  fun softThreshold (z : real, gamma : real) : real =
    if z > gamma then z - gamma
    else if z < ~gamma then z + gamma
    else 0.0

  fun solveElasticNetCore {
      xcRv : RealVector.vector,
      ycRv : RealVector.vector,
      colNormSq : RealVector.vector,
      yNormSq : real,
      n : int,
      p : int,
      alpha : real,
      l1Ratio : real,
      tol : real,
      maxIter : int,
      positive : bool,
      wInit : RealArray.array
    } : {dualGap : real, nIter : int} =
    let
      val fnN = Real.fromInt n
      val l1Reg = alpha * l1Ratio
      val l2Reg = alpha * (1.0 - l1Ratio)
      (* Maintain residual r = yc - Xc w *)
      val r = RealArray.tabulate (n, fn i => RealVector.sub (ycRv, i))
      val () =
        let
          fun initRow i =
            if i >= n then ()
            else
              let
                val base = i * p
                fun dotJ (j, acc) =
                  if j >= p then acc
                  else
                    let val wj = RealArray.sub (wInit, j)
                    in
                      if Real.== (wj, 0.0) then dotJ (j + 1, acc)
                      else dotJ (j + 1, acc + RealVector.sub (xcRv, base + j) * wj)
                    end
              in
                RealArray.update (r, i, RealArray.sub (r, i) - dotJ (0, 0.0));
                initRow (i + 1)
              end
        in
          initRow 0
        end

      fun updateCoord (j : int) : real =
        let
          val cSq = RealVector.sub (colNormSq, j)
          val denom = cSq / fnN + l2Reg
          val wOld = RealArray.sub (wInit, j)
        in
          if denom <= 0.0 then
            (if Real.== (wOld, 0.0) then 0.0
             else
               let
                 fun addBack i =
                   if i >= n then ()
                   else
                     (RealArray.update (r, i, RealArray.sub (r, i) + wOld * RealVector.sub (xcRv, i * p + j));
                      addBack (i + 1))
               in
                 addBack 0;
                 RealArray.update (wInit, j, 0.0);
                 Real.abs wOld
               end)
          else
            let
              fun dotXr (i, acc) =
                if i >= n then acc
                else dotXr (i + 1, acc + RealVector.sub (xcRv, i * p + j) * RealArray.sub (r, i))
              val xtr = dotXr (0, 0.0)
              val rhoJ = (xtr + cSq * wOld) / fnN
              val wNew =
                if positive then
                  let val z = rhoJ - l1Reg
                  in if z > 0.0 then z / denom else 0.0 end
                else
                  softThreshold (rhoJ, l1Reg) / denom
              val dw = wNew - wOld
            in
              if Real.abs dw > 0.0 then
                let
                  fun updR i =
                    if i >= n then ()
                    else
                      (RealArray.update (r, i, RealArray.sub (r, i) - dw * RealVector.sub (xcRv, i * p + j));
                       updR (i + 1))
                in
                  updR 0;
                  RealArray.update (wInit, j, wNew);
                  Real.abs dw
                end
              else 0.0
            end
        end

      fun computeDualGap () : real =
        let
          val rSq =
            let
              fun lp (i, acc) =
                if i >= n then acc
                else
                  let val ri = RealArray.sub (r, i)
                  in lp (i + 1, acc + ri * ri) end
            in lp (0, 0.0) end
          val (wL1, wL2) =
            let
              fun lp (j, l1, l2) =
                if j >= p then (l1, l2)
                else
                  let val wj = RealArray.sub (wInit, j)
                  in lp (j + 1, l1 + Real.abs wj, l2 + wj * wj) end
            in lp (0, 0.0, 0.0) end
          val primal = 0.5 * rSq / fnN + l1Reg * wL1 + 0.5 * l2Reg * wL2
          (* Compute Xc^T r *)
          val xtR = RealArray.array (p, 0.0)
          val () =
            let
              fun rowLp i =
                if i >= n then ()
                else
                  let
                    val ri = RealArray.sub (r, i)
                    val base = i * p
                    fun colLp j =
                      if j >= p then ()
                      else
                        (RealArray.update (xtR, j, RealArray.sub (xtR, j) + RealVector.sub (xcRv, base + j) * ri);
                         colLp (j + 1))
                  in
                    colLp 0;
                    rowLp (i + 1)
                  end
            in
              rowLp 0
            end
        in
          if l2Reg <= 0.0 andalso l1Reg <= 0.0 then
            0.0
          else if l2Reg <= 0.0 then
            let
              val maxCorr =
                let
                  fun lp (j, mx) =
                    if j >= p then mx
                    else
                      let
                        val v = RealArray.sub (xtR, j)
                        val av = if positive then Real.max (0.0, v) else Real.abs v
                      in
                        lp (j + 1, Real.max (mx, av))
                      end
                in lp (0, 0.0) end
              val nl1 = fnN * l1Reg
              val dualScale = if maxCorr > nl1 andalso maxCorr > 0.0 then nl1 / maxCorr else 1.0
              (* ||y - dualScale * r||^2 = ||y||^2 - 2 s y.r + s^2 ||r||^2 *)
              val yDotR =
                let
                  fun lp (i, acc) =
                    if i >= n then acc
                    else lp (i + 1, acc + RealVector.sub (ycRv, i) * RealArray.sub (r, i))
                in lp (0, 0.0) end
              (* 0.5 * (||y||^2 - ||y - s*r||^2) / n = (s * y.r - 0.5 * s^2 * ||r||^2) / n *)
              val dual = (dualScale * yDotR - 0.5 * dualScale * dualScale * rSq) / fnN
            in
              Real.max (0.0, primal - dual)
            end
          else
            let
              val nl1 = fnN * l1Reg
              val dualPen =
                let
                  fun lp (j, acc) =
                    if j >= p then acc
                    else
                      let
                        val v = RealArray.sub (xtR, j)
                        val excess =
                          if positive then Real.max (0.0, v - nl1)
                          else Real.max (0.0, Real.abs v - nl1)
                      in
                        lp (j + 1, acc + excess * excess)
                      end
                in lp (0, 0.0) end
              val yDotR =
                let
                  fun lp (i, acc) =
                    if i >= n then acc
                    else lp (i + 1, acc + RealVector.sub (ycRv, i) * RealArray.sub (r, i))
                in lp (0, 0.0) end
              (* 0.5 * (||y||^2 - ||y - r||^2) / n = (y.r - 0.5 * ||r||^2) / n *)
              val dual = (yDotR - 0.5 * rSq) / fnN - 0.5 * dualPen / (fnN * fnN * l2Reg)
            in
              Real.max (0.0, primal - dual)
            end
        end

      val tolScaled = tol * Real.max (1.0, yNormSq / fnN)
      val active = Array.array (p, true)
      fun activeSweep () : real =
        let
          fun lp (j, maxDw) =
            if j >= p then maxDw
            else if Array.sub (active, j) then
              let val dw = updateCoord j
              in lp (j + 1, Real.max (maxDw, dw)) end
            else lp (j + 1, maxDw)
        in
          lp (0, 0.0)
        end
      fun fullSweep () : real * bool =
        let
          fun lp (j, maxDw, changedActive) =
            if j >= p then (maxDw, changedActive)
            else
              let
                val wasZero = Real.== (RealArray.sub (wInit, j), 0.0)
                val dw = updateCoord j
                val nowNonZero = not (Real.== (RealArray.sub (wInit, j), 0.0))
              in
                Array.update (active, j, nowNonZero);
                lp (j + 1, Real.max (maxDw, dw), changedActive orelse (wasZero andalso nowNonZero))
              end
        in
          lp (0, 0.0, false)
        end

      fun outerLoop (iter : int, needFull : bool) : {dualGap : real, nIter : int} =
        if iter >= maxIter then
          {dualGap = computeDualGap (), nIter = iter}
        else if needFull then
          let
            val (maxDw, _) = fullSweep ()
            val iter' = iter + 1
          in
            if maxDw <= tol then
              let val gap = computeDualGap ()
              in
                if gap <= tolScaled orelse iter' >= maxIter then {dualGap = gap, nIter = iter'}
                else outerLoop (iter', false)
              end
            else outerLoop (iter', false)
          end
        else
          let
            val maxDw = activeSweep ()
            val iter' = iter + 1
          in
            if maxDw <= tol then
              let
                val (fullDw, entered) = fullSweep ()
                val iter'' = iter' + 1
              in
                if not entered andalso fullDw <= tol then
                  let val gap = computeDualGap ()
                  in
                    if gap <= tolScaled orelse iter'' >= maxIter then
                      {dualGap = gap, nIter = iter''}
                    else
                      outerLoop (iter'', false)
                  end
                else
                  outerLoop (iter'', false)
              end
            else
              outerLoop (iter', false)
          end
    in
      outerLoop (0, true)
    end

  fun prepareCentered1d (x : Tensor.f64, y : Tensor.f64, fitIntercept : bool,
                         wOpt : Tensor.f64 option) =
    let
      val (n, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val () = MlMatrix.validateTarget1d (n, y)
      val xc0 = Tensor.contiguous x
      val yc0 = Tensor.contiguous y
      val (xWork, yWork, xmRv, ymVal) =
        case wOpt of
          NONE =>
            if fitIntercept then
              let
                val xm = Tensor.mean {axes = SOME [0], keepdims = true} xc0
                val ym = Tensor.item (Tensor.mean {axes = NONE, keepdims = false} yc0)
              in
                (Tensor.sub (xc0, xm),
                 Tensor.sub (yc0, Tensor.scalar TensorDtype.f64 ym),
                 Tensor.toRealVector xm,
                 ym)
              end
            else
              (xc0, yc0, RealVector.tabulate (p, fn _ => 0.0), 0.0)
        | SOME _ =>
            let
              val w = MlMatrix.validateWeights (n, wOpt)
              val wSum = Tensor.item (Tensor.sum {axes = NONE, keepdims = false} w)
              val wNorm = Tensor.mul (w, Tensor.scalar TensorDtype.f64 (Real.fromInt n / wSum))
              val wCol = Tensor.reshape (wNorm, [n, 1])
              val sw = Tensor.sqrt wNorm
              val swCol = Tensor.reshape (sw, [n, 1])
            in
              if fitIntercept then
                let
                  val xm = Tensor.div (Tensor.sum {axes = SOME [0], keepdims = true} (Tensor.mul (xc0, wCol)),
                                       Tensor.scalar TensorDtype.f64 (Real.fromInt n))
                  val ym = Tensor.item (Tensor.sum {axes = NONE, keepdims = false} (Tensor.mul (yc0, wNorm))) / Real.fromInt n
                in
                  (Tensor.mul (Tensor.sub (xc0, xm), swCol),
                   Tensor.mul (Tensor.sub (yc0, Tensor.scalar TensorDtype.f64 ym), sw),
                   Tensor.toRealVector xm,
                   ym)
                end
              else
                (Tensor.mul (xc0, swCol), Tensor.mul (yc0, sw),
                 RealVector.tabulate (p, fn _ => 0.0), 0.0)
            end
      val xcRv = Tensor.toRealVector (Tensor.contiguous xWork)
      val ycRv = Tensor.toRealVector (Tensor.contiguous yWork)
      val colNormSqArr = RealArray.array (p, 0.0)
      val () =
        let
          fun rowLp i =
            if i >= n then ()
            else
              let
                val base = i * p
                fun colLp j =
                  if j >= p then ()
                  else
                    let val v = RealVector.sub (xcRv, base + j)
                    in
                      RealArray.update (colNormSqArr, j, RealArray.sub (colNormSqArr, j) + v * v);
                      colLp (j + 1)
                    end
              in
                colLp 0;
                rowLp (i + 1)
              end
        in rowLp 0 end
      val yNormSq = rvDot (ycRv, ycRv)
    in
      {
        n = n,
        p = p,
        xcRv = xcRv,
        ycRv = ycRv,
        colNormSq = RealArray.vector colNormSqArr,
        yNormSq = yNormSq,
        xmRv = xmRv,
        ymVal = ymVal
      }
    end

  fun fitElasticNetWeighted {alpha, l1Ratio, fitIntercept, tol, maxIter, positive}
                            (x : Tensor.f64, y : Tensor.f64, wOpt : Tensor.f64 option) : lasso_model =
    let
      val () = checkNonNegReal ("alpha", alpha)
      val () =
        if Real.isFinite l1Ratio andalso l1Ratio >= 0.0 andalso l1Ratio <= 1.0 then ()
        else MlError.fail (MlError.InvalidConfig, "l1Ratio must be in [0, 1]")
      val () = checkPositiveReal ("tol", tol)
      val () = checkMaxIter ("maxIter", maxIter)
      val prep = prepareCentered1d (x, y, fitIntercept, wOpt)
      val p = #p prep
      val wArr = RealArray.array (p, 0.0)
      val {dualGap, nIter} =
        solveElasticNetCore {
          xcRv = #xcRv prep,
          ycRv = #ycRv prep,
          colNormSq = #colNormSq prep,
          yNormSq = #yNormSq prep,
          n = #n prep,
          p = p,
          alpha = alpha,
          l1Ratio = l1Ratio,
          tol = tol,
          maxIter = maxIter,
          positive = positive,
          wInit = wArr
        }
      val wRv = RealArray.vector wArr
      val b = if fitIntercept then #ymVal prep - rvDot (#xmRv prep, wRv) else 0.0
    in
      {
        coef = Tensor.fromRealVector ([p], wRv),
        intercept = Tensor.fromRealVector ([1], RealVector.fromList [b]),
        dualGap = dualGap,
        nIter = nIter,
        nFeatures = p
      }
    end

  fun fitElasticNet cfg (x, y) = fitElasticNetWeighted cfg (x, y, NONE)

  fun fitLasso {alpha, fitIntercept, tol, maxIter, positive} (x, y) =
    fitElasticNet {
      alpha = alpha,
      l1Ratio = 1.0,
      fitIntercept = fitIntercept,
      tol = tol,
      maxIter = maxIter,
      positive = positive
    } (x, y)

  fun predictLasso (m : lasso_model) (x : Tensor.f64) : Tensor.f64 =
    let
      val (_, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val () = checkPredictFeatures (#nFeatures m, p)
      val pred = Blas.mv (Tensor.contiguous x, #coef m)
      val b = Tensor.get (#intercept m, [0])
    in
      Tensor.add (pred, Tensor.scalar TensorDtype.f64 b)
    end

  fun lassoParams (m : lasso_model) =
    {coef = #coef m, intercept = #intercept m, dualGap = #dualGap m, nIter = #nIter m}

  fun fromLassoSpec {coef, intercept, dualGap, nIter} : lasso_model =
    let
      val cCont = Tensor.contiguous coef
      val iCont = Tensor.contiguous intercept
      val () = checkFiniteRv ("coef", Tensor.toRealVector cCont)
      val () = checkFiniteRv ("intercept", Tensor.toRealVector iCont)
      val () = checkNonNegReal ("dualGap", dualGap)
      val () = if nIter < 0 then MlError.fail (MlError.InvalidInput, "nIter must be >= 0") else ()
    in
      case Tensor.shape cCont of
        [p] =>
          if p <= 0 orelse p > #maxFeatures MlError.defaultLimits then
            MlError.fail (MlError.InvalidInput, "invalid feature count in coef")
          else if Tensor.size iCont <> 1 then
            MlError.fail (MlError.ShapeMismatch, "intercept must have size 1")
          else
            {
              coef = cCont,
              intercept = Tensor.reshape (iCont, [1]),
              dualGap = dualGap,
              nIter = nIter,
              nFeatures = p
            }
      | s =>
          MlError.fail (MlError.ShapeMismatch,
            "coef must be 1-D, got rank " ^ Int.toString (List.length s))
    end

  fun enetPath {alphas, nAlphas, eps, l1Ratio, tol, maxIter} (x : Tensor.f64, y : Tensor.f64)
      : {alphas : Tensor.f64, coefs : Tensor.f64} =
    let
      val () =
        if Real.isFinite l1Ratio andalso l1Ratio > 0.0 andalso l1Ratio <= 1.0 then ()
        else MlError.fail (MlError.InvalidConfig, "l1Ratio must be in (0, 1]")
      val () = checkPositiveReal ("tol", tol)
      val () = checkMaxIter ("maxIter", maxIter)
      val prep = prepareCentered1d (x, y, true, NONE)
      val n = #n prep
      val p = #p prep
      val xcRv = #xcRv prep
      val ycRv = #ycRv prep
      val alphaVec =
        case alphas of
          SOME xs =>
            let
              val () =
                if List.null xs then MlError.fail (MlError.InvalidConfig, "alphas must be non-empty")
                else List.app (fn a => checkNonNegReal ("alpha", a)) xs
              val m = List.length xs
              val arr = RealArray.fromList xs
              val () = sortRealArray (arr, m)
            in
              Vector.tabulate (m, fn i => RealArray.sub (arr, m - 1 - i))
            end
        | NONE =>
            let
              val () =
                if nAlphas < 1 then MlError.fail (MlError.InvalidConfig, "nAlphas must be >= 1")
                else if nAlphas > #maxIter MlError.defaultLimits then
                  MlError.fail (MlError.LimitExceeded, "nAlphas exceeds defaultLimits.maxIter")
                else if not (Real.isFinite eps) orelse eps <= 0.0 orelse eps > 1.0 then
                  MlError.fail (MlError.InvalidConfig, "eps must be in (0, 1]")
                else ()
              val xty = RealArray.array (p, 0.0)
              val () =
                let
                  fun rLp i =
                    if i >= n then ()
                    else
                      let
                        val yi = RealVector.sub (ycRv, i)
                        val base = i * p
                        fun cLp j =
                          if j >= p then ()
                          else
                            (RealArray.update (xty, j, RealArray.sub (xty, j) + RealVector.sub (xcRv, base + j) * yi);
                             cLp (j + 1))
                      in
                        cLp 0;
                        rLp (i + 1)
                      end
                in rLp 0 end
              val maxCorr =
                let
                  fun lp (j, mx) =
                    if j >= p then mx
                    else lp (j + 1, Real.max (mx, Real.abs (RealArray.sub (xty, j))))
                in lp (0, 0.0) end
              val aMax = maxCorr / (Real.fromInt n * l1Ratio)
            in
              if aMax <= 0.0 then
                Vector.tabulate (nAlphas, fn _ => 0.0)
              else if nAlphas = 1 then
                Vector.fromList [aMax]
              else
                let
                  val logMax = Math.ln aMax
                  val logMin = Math.ln (aMax * eps)
                  val step = (logMin - logMax) / Real.fromInt (nAlphas - 1)
                in
                  Vector.tabulate (nAlphas, fn k => Math.exp (logMax + Real.fromInt k * step))
                end
            end
      val kCount = Vector.length alphaVec
      val () = checkMatrixBytes (p, kCount, "enetPath")
      val wArr = RealArray.array (p, 0.0)
      val coefsMat = RealArray.array (p * kCount, 0.0)
      val () =
        let
          fun kLp k =
            if k >= kCount then ()
            else
              let
                val a = Vector.sub (alphaVec, k)
                val _ = solveElasticNetCore {
                  xcRv = xcRv,
                  ycRv = ycRv,
                  colNormSq = #colNormSq prep,
                  yNormSq = #yNormSq prep,
                  n = n,
                  p = p,
                  alpha = a,
                  l1Ratio = l1Ratio,
                  tol = tol,
                  maxIter = maxIter,
                  positive = false,
                  wInit = wArr
                }
                fun copyCol j =
                  if j >= p then ()
                  else
                    (RealArray.update (coefsMat, j * kCount + k, RealArray.sub (wArr, j));
                     copyCol (j + 1))
              in
                copyCol 0;
                kLp (k + 1)
              end
        in
          kLp 0
        end
    in
      {
        alphas = Tensor.fromRealVector ([kCount], RealVector.tabulate (kCount, fn k => Vector.sub (alphaVec, k))),
        coefs = Tensor.fromRealVector ([p, kCount], RealArray.vector coefsMat)
      }
    end

  fun lassoPath {alphas, nAlphas, eps, tol, maxIter} (x, y) =
    enetPath {
      alphas = alphas,
      nAlphas = nAlphas,
      eps = eps,
      l1Ratio = 1.0,
      tol = tol,
      maxIter = maxIter
    } (x, y)

  fun fitLars {nNonZeroCoefs, fitIntercept} (x : Tensor.f64, y : Tensor.f64) : lasso_model =
    let
      val () =
        case nNonZeroCoefs of
          NONE => ()
        | SOME k =>
            if k < 0 then MlError.fail (MlError.InvalidConfig, "nNonZeroCoefs must be >= 0")
            else ()
      val prep = prepareCentered1d (x, y, fitIntercept, NONE)
      val n = #n prep
      val p = #p prep
      val xcRv = #xcRv prep
      val ycRv = #ycRv prep
      val nEff = if fitIntercept then Int.max (1, n - 1) else n
      val maxSteps =
        case nNonZeroCoefs of
          NONE => Int.min (nEff, p)
        | SOME k => Int.min (k, Int.min (nEff, p))
      val wArr = RealArray.array (p, 0.0)
      val rArr = RealArray.tabulate (n, fn i => RealVector.sub (ycRv, i))
      val activeFlag = Array.array (p, false)
      val stepsDone = ref 0
      fun computeCorr () : RealArray.array =
        let
          val c = RealArray.array (p, 0.0)
          fun rowLp i =
            if i >= n then c
            else
              let
                val ri = RealArray.sub (rArr, i)
                val base = i * p
                fun colLp j =
                  if j >= p then ()
                  else
                    (RealArray.update (c, j, RealArray.sub (c, j) + RealVector.sub (xcRv, base + j) * ri);
                     colLp (j + 1))
              in
                colLp 0;
                rowLp (i + 1)
              end
        in
          rowLp 0
        end

      fun loop (activeRev : (int * real) list, k : int) : unit =
        if k >= maxSteps then ()
        else
          let
            val corr = computeCorr ()
            fun findBest (j, bestJ, bestAbs) =
              if j >= p then (bestJ, bestAbs)
              else if Array.sub (activeFlag, j) then findBest (j + 1, bestJ, bestAbs)
              else
                let val av = Real.abs (RealArray.sub (corr, j))
                in if av > bestAbs then findBest (j + 1, j, av) else findBest (j + 1, bestJ, bestAbs) end
            val (jBest, maxC) = findBest (0, ~1, ~1.0)
          in
            if jBest < 0 orelse maxC <= 1.0e~12 then ()
            else
              let
                val () = Array.update (activeFlag, jBest, true)
                val sBest = if RealArray.sub (corr, jBest) >= 0.0 then 1.0 else ~1.0
                val activeRev' = (jBest, sBest) :: activeRev
                val k' = k + 1
                val activeVec = Vector.fromList (List.rev activeRev')
                val xA = Tensor.tabulate TensorDtype.f64 ([n, k'], fn [i, m] =>
                  let val (colIdx, sgn) = Vector.sub (activeVec, m)
                  in sgn * RealVector.sub (xcRv, i * p + colIdx) end
                  | _ => 0.0)
                val gA = Blas.gemm {
                  transA = Blas.Trans,
                  transB = Blas.NoTrans,
                  alpha = 1.0,
                  a = xA,
                  b = xA,
                  beta = 0.0,
                  c = NONE
                }
                val onesK = Tensor.ones TensorDtype.f64 [k', 1]
                val zOpt =
                  (SOME (let val ch = Lapack.cholesky {uplo = Lapack.Lower} gA
                         in Lapack.choleskySolve {uplo = Lapack.Lower} (ch, onesK) end))
                  handle TensorError.TensorError _ => NONE
              in
                case zOpt of
                  NONE =>
                    (* Collinear candidate feature: keep marked visited and continue. *)
                    loop (activeRev, k)
                | SOME zTen =>
                    let
                      val sumZ = Tensor.item (Tensor.sum {axes = NONE, keepdims = false} zTen)
                    in
                      if not (Real.isFinite sumZ) orelse sumZ <= 1.0e~24 then
                        loop (activeRev, k)
                      else
                        let
                          val aa = 1.0 / Math.sqrt sumZ
                          val wA = Tensor.mul (zTen, Tensor.scalar TensorDtype.f64 aa) (* [k', 1] *)
                          val uA = Tensor.reshape (Blas.matmul (xA, wA), [n])
                          val uARv = Tensor.toRealVector (Tensor.contiguous uA)
                          val wARv = Tensor.toRealVector (Tensor.contiguous wA)
                          val aCorr = RealArray.array (p, 0.0)
                          val () =
                            let
                              fun rLp i =
                                if i >= n then ()
                                else
                                  let
                                    val ui = RealVector.sub (uARv, i)
                                    val base = i * p
                                    fun cLp j =
                                      if j >= p then ()
                                      else
                                        (RealArray.update (aCorr, j,
                                           RealArray.sub (aCorr, j) + RealVector.sub (xcRv, base + j) * ui);
                                         cLp (j + 1))
                                  in
                                    cLp 0;
                                    rLp (i + 1)
                                  end
                            in rLp 0 end
                          val cMax = Real.abs (RealArray.sub (corr, jBest))
                          val gammaMax = cMax / aa
                          val gamma =
                            if k' >= maxSteps orelse k' >= p then gammaMax
                            else
                              let
                                fun minGamma (j, gCur) =
                                  if j >= p then gCur
                                  else if Array.sub (activeFlag, j) then minGamma (j + 1, gCur)
                                  else
                                    let
                                      val cj = RealArray.sub (corr, j)
                                      val aj = RealArray.sub (aCorr, j)
                                      val d1 = aa - aj
                                      val d2 = aa + aj
                                      val g1 =
                                        if d1 > 1.0e~12 then
                                          let val cand = (cMax - cj) / d1
                                          in if cand > 0.0 andalso cand < gCur then cand else gCur end
                                        else gCur
                                      val g2 =
                                        if d2 > 1.0e~12 then
                                          let val cand = (cMax + cj) / d2
                                          in if cand > 0.0 andalso cand < g1 then cand else g1 end
                                        else g1
                                    in
                                      minGamma (j + 1, g2)
                                    end
                              in
                                minGamma (0, gammaMax)
                              end
                          fun updW m =
                            if m >= k' then ()
                            else
                              let
                                val (colIdx, sgn) = Vector.sub (activeVec, m)
                                val delta = gamma * sgn * RealVector.sub (wARv, m)
                              in
                                RealArray.update (wArr, colIdx, RealArray.sub (wArr, colIdx) + delta);
                                updW (m + 1)
                              end
                          fun updR i =
                            if i >= n then ()
                            else
                              (RealArray.update (rArr, i, RealArray.sub (rArr, i) - gamma * RealVector.sub (uARv, i));
                               updR (i + 1))
                        in
                          updW 0;
                          updR 0;
                          stepsDone := !stepsDone + 1;
                          loop (activeRev', k')
                        end
                    end
              end
          end

      val () = loop ([], 0)
      val wRv = RealArray.vector wArr
      val b = if fitIntercept then #ymVal prep - rvDot (#xmRv prep, wRv) else 0.0
    in
      {
        coef = Tensor.fromRealVector ([p], wRv),
        intercept = Tensor.fromRealVector ([1], RealVector.fromList [b]),
        dualGap = 0.0,
        nIter = !stepsDone,
        nFeatures = p
      }
    end

  (* ---- Logistic Regression ---- *)

  val defaultLogisticConfig : logistic_config = {
    penalty = PenaltyL2,
    c = 1.0,
    fitIntercept = true,
    tol = 1.0e~4,
    maxIter = 200
  }

  fun penaltyStrengths (pen : penalty, invC : real) : real * real =
    case pen of
      PenaltyNone => (0.0, 0.0)
    | PenaltyL2 => (0.0, invC)
    | PenaltyL1 => (invC, 0.0)
    | PenaltyElasticNet r => (invC * r, invC * (1.0 - r))

  fun fitLogisticWeighted (cfg : logistic_config)
                          (d : MlMatrix.design, y : Tensor.i64, wOpt : Tensor.f64 option)
                          : logistic_model =
    let
      val () = validatePenalty (#penalty cfg)
      val () = checkPositiveReal ("c", #c cfg)
      val () = checkPositiveReal ("tol", #tol cfg)
      val () = checkMaxIter ("maxIter", #maxIter cfg)
      val (n, p) = validateDesign d
      val {classes, ...} = MlMatrix.validateLabels (n, y)
      val k = Tensor.size classes
      val () =
        if k < 2 then
          MlError.fail (MlError.InvalidLabel, "LogisticRegression requires at least 2 classes")
        else ()
      val cv = Tensor.toVector classes
      val yIdx = mapLabelsToIndices (cv, y)
      val (wSum, wRv) =
        case wOpt of
          NONE => (Real.fromInt n, RealVector.tabulate (n, fn _ => 1.0))
        | SOME _ =>
            let
              val wt = MlMatrix.validateWeights (n, wOpt)
              val wr = Tensor.toRealVector wt
              val tot = Tensor.item (Tensor.sum {axes = NONE, keepdims = false} wt)
            in (tot, wr) end
      val (l1Base, l2Base) = penaltyStrengths (#penalty cfg, 1.0 / #c cfg)
      val l1Norm = l1Base / wSum
      val l2Norm = l2Base / wSum
      val fitB = #fitIntercept cfg

      fun forwardLinear (thetaRv : RealVector.vector, nOut : int) : Tensor.f64 =
        let
          val wMat = Tensor.fromRealVector ([nOut, p], RealVector.tabulate (nOut * p, fn i => RealVector.sub (thetaRv, i)))
          val zBase =
            case d of
              MlMatrix.Dense x =>
                Blas.gemm {
                  transA = Blas.NoTrans,
                  transB = Blas.Trans,
                  alpha = 1.0,
                  a = Tensor.contiguous x,
                  b = wMat,
                  beta = 0.0,
                  c = NONE
                }
            | MlMatrix.Sparse a =>
                SparseMat.matMulDense (a, Tensor.transpose2d wMat)
        in
          if fitB then
            let
              val bVec = Tensor.fromRealVector ([1, nOut],
                RealVector.tabulate (nOut, fn c => RealVector.sub (thetaRv, nOut * p + c)))
            in
              Tensor.add (zBase, bVec)
            end
          else zBase
        end

      fun backwardLinear (gradZ : Tensor.f64, wRvTheta : RealVector.vector, nOut : int) : RealVector.vector =
        let
          val gW =
            case d of
              MlMatrix.Dense x =>
                Blas.gemm {
                  transA = Blas.Trans,
                  transB = Blas.NoTrans,
                  alpha = 1.0,
                  a = gradZ,
                  b = Tensor.contiguous x,
                  beta = 0.0,
                  c = NONE
                }
            | MlMatrix.Sparse a =>
                Tensor.contiguous (Tensor.transpose2d (SparseMat.matMulDenseT (a, gradZ)))
          val gWRv = Tensor.toRealVector (Tensor.contiguous gW)
          val gB =
            if fitB then
              SOME (Tensor.toRealVector (Tensor.contiguous (Tensor.sum {axes = SOME [0], keepdims = false} gradZ)))
            else NONE
          val totalDim = nOut * p + (if fitB then nOut else 0)
        in
          RealVector.tabulate (totalDim, fn i =>
            if i < nOut * p then
              RealVector.sub (gWRv, i) + l2Norm * RealVector.sub (wRvTheta, i)
            else
              case gB of
                SOME gb => RealVector.sub (gb, i - nOut * p)
              | NONE => 0.0)
        end
    in
      if k = 2 then
        let
          val yBin = RealVector.tabulate (n, fn i => if Vector.sub (yIdx, i) = 1 then 1.0 else 0.0)
          val dim = p + (if fitB then 1 else 0)
          val init = Tensor.zeros TensorDtype.f64 [dim]
          val zCache : (RealVector.vector * RealVector.vector) option ref = ref NONE
          fun getZRv (thRv : RealVector.vector) : RealVector.vector =
            case !zCache of
              SOME (prevTh, prevZ) =>
                if sameRv (prevTh, thRv) then prevZ
                else
                  let val zRv = Tensor.toRealVector (Tensor.contiguous (forwardLinear (thRv, 1)))
                  in zCache := SOME (thRv, zRv); zRv end
            | NONE =>
                let val zRv = Tensor.toRealVector (Tensor.contiguous (forwardLinear (thRv, 1)))
                in zCache := SOME (thRv, zRv); zRv end
          fun objFn (th : Tensor.f64) : real =
            let
              val thRv = Tensor.toRealVector th
              val zRv = getZRv thRv
              fun sumLoss (i, acc) =
                if i >= n then acc
                else
                  let
                    val zi = RealVector.sub (zRv, i)
                    val isPos = RealVector.sub (yBin, i) > 0.5
                    val wi = RealVector.sub (wRv, i)
                    val lossI =
                      if zi >= 0.0 then
                        let val t = log1pScalar (Math.exp (~zi))
                        in if isPos then t else zi + t end
                      else
                        let val t = log1pScalar (Math.exp zi)
                        in if isPos then ~zi + t else t end
                  in
                    sumLoss (i + 1, acc + wi * lossI)
                  end
              fun sumW2 (j, acc) =
                if j >= p then acc
                else
                  let val wj = RealVector.sub (thRv, j)
                  in sumW2 (j + 1, acc + wj * wj) end
            in
              sumLoss (0, 0.0) / wSum + 0.5 * l2Norm * sumW2 (0, 0.0)
            end
          fun gradFn (th : Tensor.f64) : Tensor.f64 =
            let
              val thRv = Tensor.toRealVector th
              val zRv = getZRv thRv
              val diff = RealVector.tabulate (n, fn i =>
                let
                  val pi = sigmoid (RealVector.sub (zRv, i))
                  val yi = RealVector.sub (yBin, i)
                  val wi = RealVector.sub (wRv, i)
                in
                  wi * (pi - yi) / wSum
                end)
              val gradZ = Tensor.fromRealVector ([n, 1], diff)
              val gAll = backwardLinear (gradZ, thRv, 1)
            in
              Tensor.fromRealVector ([dim], gAll)
            end
          val res =
            if l1Norm > 0.0 then
              let
                val l1W = Tensor.fromRealVector ([dim], RealVector.tabulate (dim, fn i =>
                  if i < p then l1Norm else 0.0))
              in
                TensorOptimize.owlqn {
                  objective = objFn,
                  grad = gradFn,
                  initial = init,
                  l1Weights = l1W,
                  historySize = 10,
                  gradTol = #tol cfg,
                  stepTol = 1.0e~12,
                  maxIter = #maxIter cfg
                }
              end
            else
              TensorOptimize.lbfgs {
                objective = objFn,
                grad = gradFn,
                initial = init,
                historySize = 10,
                gradTol = #tol cfg,
                stepTol = 1.0e~12,
                maxIter = #maxIter cfg
              }
          val solRv = Tensor.toRealVector (#params res)
          val coefT = Tensor.fromRealVector ([1, p], RealVector.tabulate (p, fn j => RealVector.sub (solRv, j)))
          val bVal = if fitB then RealVector.sub (solRv, p) else 0.0
          val intT = Tensor.fromRealVector ([1], RealVector.fromList [bVal])
        in
          {
            classes = classes,
            coef = coefT,
            intercept = intT,
            nIter = #iterations res,
            nFeatures = p,
            isBinary = true
          }
        end
      else
        let
          val dim = k * p + (if fitB then k else 0)
          val init = Tensor.zeros TensorDtype.f64 [dim]
          val zCache : (RealVector.vector * Tensor.f64) option ref = ref NONE
          fun getZTen (thRv : RealVector.vector) : Tensor.f64 =
            case !zCache of
              SOME (prevTh, prevZ) =>
                if sameRv (prevTh, thRv) then prevZ
                else
                  let val zTen = forwardLinear (thRv, k)
                  in zCache := SOME (thRv, zTen); zTen end
            | NONE =>
                let val zTen = forwardLinear (thRv, k)
                in zCache := SOME (thRv, zTen); zTen end
          fun objFn (th : Tensor.f64) : real =
            let
              val thRv = Tensor.toRealVector th
              val zTen = getZTen thRv
              val lsm = Tensor.logSoftmax {axis = 1} zTen
              val lsmRv = Tensor.toRealVector (Tensor.contiguous lsm)
              fun sumLoss (i, acc) =
                if i >= n then acc
                else
                  let
                    val c = Vector.sub (yIdx, i)
                    val wi = RealVector.sub (wRv, i)
                    val lp = RealVector.sub (lsmRv, i * k + c)
                  in
                    sumLoss (i + 1, acc - wi * lp)
                  end
              fun sumW2 (j, acc) =
                if j >= k * p then acc
                else
                  let val wj = RealVector.sub (thRv, j)
                  in sumW2 (j + 1, acc + wj * wj) end
            in
              sumLoss (0, 0.0) / wSum + 0.5 * l2Norm * sumW2 (0, 0.0)
            end
          fun gradFn (th : Tensor.f64) : Tensor.f64 =
            let
              val thRv = Tensor.toRealVector th
              val zTen = getZTen thRv
              val prob = Tensor.softmax {axis = 1} zTen
              val pRv = Tensor.toRealVector (Tensor.contiguous prob)
              val gradZArr = RealArray.array (n * k, 0.0)
              val () =
                let
                  fun rLp i =
                    if i >= n then ()
                    else
                      let
                        val base = i * k
                        val wi = RealVector.sub (wRv, i) / wSum
                        val yi = Vector.sub (yIdx, i)
                        fun cLp c =
                          if c >= k then ()
                          else
                            let
                              val target = if c = yi then 1.0 else 0.0
                            in
                              RealArray.update (gradZArr, base + c,
                                wi * (RealVector.sub (pRv, base + c) - target));
                              cLp (c + 1)
                            end
                      in
                        cLp 0;
                        rLp (i + 1)
                      end
                in rLp 0 end
              val gradZ = Tensor.fromRealVector ([n, k], RealArray.vector gradZArr)
              val gAll = backwardLinear (gradZ, thRv, k)
            in
              Tensor.fromRealVector ([dim], gAll)
            end
          val res =
            if l1Norm > 0.0 then
              let
                val l1W = Tensor.fromRealVector ([dim], RealVector.tabulate (dim, fn i =>
                  if i < k * p then l1Norm else 0.0))
              in
                TensorOptimize.owlqn {
                  objective = objFn,
                  grad = gradFn,
                  initial = init,
                  l1Weights = l1W,
                  historySize = 10,
                  gradTol = #tol cfg,
                  stepTol = 1.0e~12,
                  maxIter = #maxIter cfg
                }
              end
            else
              TensorOptimize.lbfgs {
                objective = objFn,
                grad = gradFn,
                initial = init,
                historySize = 10,
                gradTol = #tol cfg,
                stepTol = 1.0e~12,
                maxIter = #maxIter cfg
              }
          val solRv = Tensor.toRealVector (#params res)
          val coefT = Tensor.fromRealVector ([k, p], RealVector.tabulate (k * p, fn i => RealVector.sub (solRv, i)))
          val intT =
            if fitB then
              Tensor.fromRealVector ([k], RealVector.tabulate (k, fn c => RealVector.sub (solRv, k * p + c)))
            else
              Tensor.zeros TensorDtype.f64 [k]
        in
          {
            classes = classes,
            coef = coefT,
            intercept = intT,
            nIter = #iterations res,
            nFeatures = p,
            isBinary = false
          }
        end
    end

  fun fitLogistic cfg (d, y) = fitLogisticWeighted cfg (d, y, NONE)

  fun decisionFunctionLogistic (m : logistic_model) (d : MlMatrix.design) : Tensor.f64 =
    let
      val (n, p) = validateDesign d
      val () = checkPredictFeatures (#nFeatures m, p)
      val scores = linearScoresDesign (d, #coef m, #intercept m)
    in
      if #isBinary m then Tensor.reshape (scores, [n])
      else scores
    end

  fun predictProbaLogistic (m : logistic_model) (d : MlMatrix.design) : Tensor.f64 =
    let
      val (n, p) = validateDesign d
      val () = checkPredictFeatures (#nFeatures m, p)
      val scores = linearScoresDesign (d, #coef m, #intercept m)
    in
      if #isBinary m then
        let
          val zRv = Tensor.toRealVector (Tensor.contiguous scores)
          val out = RealArray.array (n * 2, 0.0)
          fun lp i =
            if i >= n then ()
            else
              let
                val z = RealVector.sub (zRv, i)
                val (p0, p1) =
                  if z >= 0.0 then
                    let val em = Math.exp (~z) val den = 1.0 + em
                    in (em / den, 1.0 / den) end
                  else
                    let val ep = Math.exp z val den = 1.0 + ep
                    in (1.0 / den, ep / den) end
              in
                RealArray.update (out, 2 * i, p0);
                RealArray.update (out, 2 * i + 1, p1);
                lp (i + 1)
              end
          val () = lp 0
        in
          Tensor.fromRealVector ([n, 2], RealArray.vector out)
        end
      else
        Tensor.softmax {axis = 1} scores
    end

  fun predictLogistic (m : logistic_model) (d : MlMatrix.design) : Tensor.i64 =
    let
      val (n, p) = validateDesign d
      val () = checkPredictFeatures (#nFeatures m, p)
      val cv = Tensor.toVector (#classes m)
      val scores = linearScoresDesign (d, #coef m, #intercept m)
    in
      if #isBinary m then
        let
          val zRv = Tensor.toRealVector (Tensor.contiguous scores)
          val c0 = Vector.sub (cv, 0)
          val c1 = Vector.sub (cv, 1)
        in
          Tensor.fromVector TensorDtype.i64 ([n], Vector.tabulate (n, fn i =>
            if RealVector.sub (zRv, i) >= 0.0 then c1 else c0))
        end
      else
        let
          val idx = Tensor.argmax {axis = SOME 1, keepdims = false} scores
          val iv = Tensor.toVector idx
        in
          Tensor.fromVector TensorDtype.i64 ([n], Vector.tabulate (n, fn i =>
            Vector.sub (cv, Int64.toInt (Vector.sub (iv, i)))))
        end
    end

  fun logisticParams (m : logistic_model) =
    {classes = #classes m, coef = #coef m, intercept = #intercept m, nIter = #nIter m}

  fun fromLogisticSpec {classes, coef, intercept} : logistic_model =
    let
      val cv = checkUniqueClasses classes
      val k = Vector.length cv
      val () =
        if k < 2 then MlError.fail (MlError.InvalidLabel, "logistic_model requires at least 2 classes")
        else ()
      val cCont = Tensor.contiguous coef
      val iCont = Tensor.contiguous intercept
      val () = checkFiniteRv ("coef", Tensor.toRealVector cCont)
      val () = checkFiniteRv ("intercept", Tensor.toRealVector iCont)
    in
      case Tensor.shape cCont of
        [r, p] =>
          if p <= 0 orelse p > #maxFeatures MlError.defaultLimits then
            MlError.fail (MlError.InvalidInput, "invalid feature count in coef")
          else if k = 2 andalso r = 1 andalso Tensor.shape iCont = [1] then
            {classes = Tensor.copy classes, coef = cCont, intercept = iCont,
             nIter = 0, nFeatures = p, isBinary = true}
          else if r = k andalso Tensor.shape iCont = [k] then
            {classes = Tensor.copy classes, coef = cCont, intercept = iCont,
             nIter = 0, nFeatures = p, isBinary = false}
          else
            MlError.fail (MlError.ShapeMismatch, "coef/intercept shape does not match classes")
      | s =>
          MlError.fail (MlError.ShapeMismatch,
            "coef must be rank-2, got rank " ^ Int.toString (List.length s))
    end

  (* ---- RidgeClassifier ---- *)

  fun fitRidgeClassifierWeighted {alpha, fitIntercept}
                                 (d : MlMatrix.design, y : Tensor.i64, wOpt : Tensor.f64 option)
                                 : ridge_classifier_model =
    let
      val () = checkNonNegReal ("alpha", alpha)
      val (n, p) = validateDesign d
      val {classes, ...} = MlMatrix.validateLabels (n, y)
      val k = Tensor.size classes
      val () =
        if k < 2 then
          MlError.fail (MlError.InvalidLabel, "RidgeClassifier requires at least 2 classes")
        else ()
      val cv = Tensor.toVector classes
      val yIdx = mapLabelsToIndices (cv, y)
    in
      if k = 2 then
        let
          val yEnc = Tensor.fromRealVector ([n], RealVector.tabulate (n, fn i =>
            if Vector.sub (yIdx, i) = 1 then 1.0 else ~1.0))
          val rm = fitRidgeWeighted {alpha = alpha, fitIntercept = fitIntercept, tol = 1.0e~6, maxIter = 1000}
                     (d, yEnc, wOpt)
          val {coef, intercept, ...} = ridgeParams rm
        in
          {
            classes = classes,
            coef = Tensor.reshape (coef, [1, p]),
            intercept = Tensor.reshape (intercept, [1]),
            alpha = alpha,
            nFeatures = p,
            isBinary = true
          }
        end
      else
        let
          val yArr = RealArray.array (n * k, ~1.0)
          val () =
            let
              fun lp i =
                if i >= n then ()
                else
                  (RealArray.update (yArr, i * k + Vector.sub (yIdx, i), 1.0);
                   lp (i + 1))
            in lp 0 end
          val yEnc = Tensor.fromRealVector ([n, k], RealArray.vector yArr)
          val rm = fitRidgeWeighted {alpha = alpha, fitIntercept = fitIntercept, tol = 1.0e~6, maxIter = 1000}
                     (d, yEnc, wOpt)
          val {coef, intercept, ...} = ridgeParams rm
        in
          {
            classes = classes,
            coef = coef,
            intercept = intercept,
            alpha = alpha,
            nFeatures = p,
            isBinary = false
          }
        end
    end

  fun fitRidgeClassifier cfg (d, y) = fitRidgeClassifierWeighted cfg (d, y, NONE)

  fun decisionFunctionRidgeClassifier (m : ridge_classifier_model) (d : MlMatrix.design) : Tensor.f64 =
    let
      val (n, p) = validateDesign d
      val () = checkPredictFeatures (#nFeatures m, p)
      val scores = linearScoresDesign (d, #coef m, #intercept m)
    in
      if #isBinary m then Tensor.reshape (scores, [n])
      else scores
    end

  fun predictRidgeClassifier (m : ridge_classifier_model) (d : MlMatrix.design) : Tensor.i64 =
    let
      val (n, p) = validateDesign d
      val () = checkPredictFeatures (#nFeatures m, p)
      val cv = Tensor.toVector (#classes m)
      val scores = linearScoresDesign (d, #coef m, #intercept m)
    in
      if #isBinary m then
        let
          val zRv = Tensor.toRealVector (Tensor.contiguous scores)
          val c0 = Vector.sub (cv, 0)
          val c1 = Vector.sub (cv, 1)
        in
          Tensor.fromVector TensorDtype.i64 ([n], Vector.tabulate (n, fn i =>
            if RealVector.sub (zRv, i) >= 0.0 then c1 else c0))
        end
      else
        let
          val idx = Tensor.argmax {axis = SOME 1, keepdims = false} scores
          val iv = Tensor.toVector idx
        in
          Tensor.fromVector TensorDtype.i64 ([n], Vector.tabulate (n, fn i =>
            Vector.sub (cv, Int64.toInt (Vector.sub (iv, i)))))
        end
    end

  fun ridgeClassifierParams (m : ridge_classifier_model) =
    {classes = #classes m, coef = #coef m, intercept = #intercept m, alpha = #alpha m}

  fun fromRidgeClassifierSpec {classes, coef, intercept, alpha} : ridge_classifier_model =
    let
      val () = checkNonNegReal ("alpha", alpha)
      val lm = fromLogisticSpec {classes = classes, coef = coef, intercept = intercept}
    in
      {
        classes = #classes lm,
        coef = #coef lm,
        intercept = #intercept lm,
        alpha = alpha,
        nFeatures = #nFeatures lm,
        isBinary = #isBinary lm
      }
    end

  (* ---- HuberRegressor ---- *)

  fun fitHuberWeighted {epsilon, alpha, fitIntercept, maxIter, tol}
                       (x : Tensor.f64, y : Tensor.f64, wOpt : Tensor.f64 option) : huber_model =
    let
      val () =
        if Real.isFinite epsilon andalso epsilon > 1.0 then ()
        else MlError.fail (MlError.InvalidConfig, "epsilon must be > 1.0")
      val () = checkNonNegReal ("alpha", alpha)
      val () = checkPositiveReal ("tol", tol)
      val () = checkMaxIter ("maxIter", maxIter)
      val (n, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val () = MlMatrix.validateTarget1d (n, y)
      val xc = Tensor.contiguous x
      val yc = Tensor.contiguous y
      val yRv = Tensor.toRealVector yc
      val (wSum, wRv) =
        case wOpt of
          NONE => (Real.fromInt n, RealVector.tabulate (n, fn _ => 1.0))
        | SOME _ =>
            let
              val wt = MlMatrix.validateWeights (n, wOpt)
              val tot = Tensor.item (Tensor.sum {axes = NONE, keepdims = false} wt)
            in (tot, Tensor.toRealVector wt) end
      val initScale = Real.max (1.0e~3, madOfRv yRv)
      val initEta = Real.max (~20.0, Real.min (20.0, Math.ln initScale))
      val initB =
        if fitIntercept then
          let val tmp = RealArray.tabulate (n, fn i => RealVector.sub (yRv, i))
          in medianFromSlice (tmp, n) end
        else 0.0
      val dim = p + (if fitIntercept then 1 else 0) + 1
      val etaIdx = p + (if fitIntercept then 1 else 0)
      val init = Tensor.fromRealVector ([dim], RealVector.tabulate (dim, fn i =>
        if i < p then 0.0
        else if fitIntercept andalso i = p then initB
        else initEta))
      val epsSq = epsilon * epsilon
      fun computeObjGrad (thRv : RealVector.vector) : real * RealVector.vector =
        let
          val wT = Tensor.fromRealVector ([p], RealVector.tabulate (p, fn j => RealVector.sub (thRv, j)))
          val b = if fitIntercept then RealVector.sub (thRv, p) else 0.0
          val eta = Real.max (~20.0, Real.min (20.0, RealVector.sub (thRv, etaIdx)))
          val sigma = Math.exp eta
          val pred = Blas.mv (xc, wT)
          val predRv = Tensor.toRealVector (Tensor.contiguous pred)
          val drArr = RealArray.array (n, 0.0)
          fun sumLoss (i, acc, gEtaAcc) =
            if i >= n then (acc, gEtaAcc)
            else
              let
                val wi = RealVector.sub (wRv, i)
                val r = RealVector.sub (yRv, i) - (RealVector.sub (predRv, i) + b)
                val absR = Real.abs r
              in
                if absR <= epsilon * sigma then
                  let
                    val lossI = sigma + (r * r) / sigma
                    val dr = (2.0 * r) / sigma
                    val dSig = 1.0 - (r * r) / (sigma * sigma)
                  in
                    RealArray.update (drArr, i, wi * dr);
                    sumLoss (i + 1, acc + wi * lossI, gEtaAcc + wi * sigma * dSig)
                  end
                else
                  let
                    val lossI = sigma + 2.0 * epsilon * absR - epsSq * sigma
                    val sgn = if r >= 0.0 then 1.0 else ~1.0
                    val dr = 2.0 * epsilon * sgn
                    val dSig = 1.0 - epsSq
                  in
                    RealArray.update (drArr, i, wi * dr);
                    sumLoss (i + 1, acc + wi * lossI, gEtaAcc + wi * sigma * dSig)
                  end
              end
          val (lossSum, gEtaSum) = sumLoss (0, 0.0, 0.0)
          val wSq =
            let
              fun lp (j, acc) =
                if j >= p then acc
                else let val wj = RealVector.sub (thRv, j) in lp (j + 1, acc + wj * wj) end
            in lp (0, 0.0) end
          val obj = (lossSum + alpha * wSq) / wSum
          val drTen = Tensor.fromRealVector ([n, 1], RealArray.vector drArr)
          val xtdr = Blas.gemm {
            transA = Blas.Trans,
            transB = Blas.NoTrans,
            alpha = 1.0,
            a = xc,
            b = drTen,
            beta = 0.0,
            c = NONE
          }
          val xtdrRv = Tensor.toRealVector (Tensor.contiguous xtdr)
          val sumDr =
            let
              fun lp (i, acc) =
                if i >= n then acc else lp (i + 1, acc + RealArray.sub (drArr, i))
            in lp (0, 0.0) end
          val gRv = RealVector.tabulate (dim, fn i =>
            if i < p then
              (~ (RealVector.sub (xtdrRv, i)) + 2.0 * alpha * RealVector.sub (thRv, i)) / wSum
            else if fitIntercept andalso i = p then
              (~sumDr) / wSum
            else
              gEtaSum / wSum)
        in
          (obj, gRv)
        end
      val ogCache : (RealVector.vector * real * RealVector.vector) option ref = ref NONE
      fun objAndGrad (th : Tensor.f64) : real * RealVector.vector =
        let
          val thRv = Tensor.toRealVector th
        in
          case !ogCache of
            SOME (prevTh, prevObj, prevG) =>
              if sameRv (prevTh, thRv) then (prevObj, prevG)
              else
                let val (oVal, gVal) = computeObjGrad thRv
                in ogCache := SOME (thRv, oVal, gVal); (oVal, gVal) end
          | NONE =>
              let val (oVal, gVal) = computeObjGrad thRv
              in ogCache := SOME (thRv, oVal, gVal); (oVal, gVal) end
        end
      val lowerB = Vector.tabulate (dim, fn i => if i = etaIdx then SOME ~20.0 else NONE)
      val upperB = Vector.tabulate (dim, fn i => if i = etaIdx then SOME 20.0 else NONE)
      val res = TensorOptimize.lbfgsB {
        objective = fn th => #1 (objAndGrad th),
        grad = fn th => Tensor.fromRealVector ([dim], #2 (objAndGrad th)),
        initial = init,
        lower = lowerB,
        upper = upperB,
        historySize = 10,
        gradTol = tol,
        stepTol = 1.0e~12,
        maxIter = maxIter
      }
      val solRv = Tensor.toRealVector (#params res)
      val coefT = Tensor.fromRealVector ([p], RealVector.tabulate (p, fn j => RealVector.sub (solRv, j)))
      val bOut = if fitIntercept then RealVector.sub (solRv, p) else 0.0
      val etaOut = Real.max (~20.0, Real.min (20.0, RealVector.sub (solRv, etaIdx)))
    in
      {
        coef = coefT,
        intercept = bOut,
        scale = Math.exp etaOut,
        nFeatures = p
      }
    end

  fun fitHuber cfg (x, y) = fitHuberWeighted cfg (x, y, NONE)

  fun predictHuber (m : huber_model) (x : Tensor.f64) : Tensor.f64 =
    let
      val (_, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val () = checkPredictFeatures (#nFeatures m, p)
      val pred = Blas.mv (Tensor.contiguous x, #coef m)
    in
      Tensor.add (pred, Tensor.scalar TensorDtype.f64 (#intercept m))
    end

  fun huberParams (m : huber_model) =
    {coef = #coef m, intercept = #intercept m, scale = #scale m}

  fun fromHuberSpec {coef, intercept, scale} : huber_model =
    let
      val cCont = Tensor.contiguous coef
      val () = checkFiniteRv ("coef", Tensor.toRealVector cCont)
      val () = checkFiniteReal ("intercept", intercept)
      val () = checkPositiveReal ("scale", scale)
    in
      case Tensor.shape cCont of
        [p] =>
          if p <= 0 orelse p > #maxFeatures MlError.defaultLimits then
            MlError.fail (MlError.InvalidInput, "invalid feature count in coef")
          else
            {coef = cCont, intercept = intercept, scale = scale, nFeatures = p}
      | s =>
          MlError.fail (MlError.ShapeMismatch,
            "coef must be 1-D, got rank " ^ Int.toString (List.length s))
    end

  (* ---- QuantileRegressor ---- *)

  fun fitQuantile {quantile, alpha, fitIntercept, maxIter, tol} (x : Tensor.f64, y : Tensor.f64)
      : quantile_model =
    let
      val () =
        if Real.isFinite quantile andalso quantile > 0.0 andalso quantile < 1.0 then ()
        else MlError.fail (MlError.InvalidConfig, "quantile must be in (0, 1)")
      val () = checkNonNegReal ("alpha", alpha)
      val () = checkPositiveReal ("tol", tol)
      val () = checkMaxIter ("maxIter", maxIter)
      val (n, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val () = MlMatrix.validateTarget1d (n, y)
      val xc = Tensor.contiguous x
      val yc = Tensor.contiguous y
      val yRv = Tensor.toRealVector yc
      val yScale = Real.max (1.0, madOfRv yRv)
      val fnN = Real.fromInt n
      val q = quantile
      val qm1 = q - 1.0
      val dim = p + (if fitIntercept then 1 else 0)
      val initB =
        if fitIntercept then
          let val tmp = RealArray.tabulate (n, fn i => RealVector.sub (yRv, i))
          in medianFromSlice (tmp, n) end
        else 0.0
      val init0 = Tensor.fromRealVector ([dim], RealVector.tabulate (dim, fn i =>
        if i < p then 0.0 else initB))
      val deltas = [0.05 * yScale, 0.005 * yScale, 0.0005 * yScale, 1.0e~5 * yScale, 1.0e~7 * yScale]
      val stageIters = Int.min (maxIter, Int.max (30, maxIter div 3))

      fun solveStage (delta : real, curInit : Tensor.f64) : Tensor.f64 =
        let
          fun computeObjGrad (thRv : RealVector.vector) : real * RealVector.vector =
            let
              val wT = Tensor.fromRealVector ([p], RealVector.tabulate (p, fn j => RealVector.sub (thRv, j)))
              val b = if fitIntercept then RealVector.sub (thRv, p) else 0.0
              val predRv = Tensor.toRealVector (Tensor.contiguous (Blas.mv (xc, wT)))
              val duArr = RealArray.array (n, 0.0)
              fun lp (i, acc) =
                if i >= n then acc
                else
                  let
                    val u = RealVector.sub (yRv, i) - (RealVector.sub (predRv, i) + b)
                  in
                    if u > q * delta then
                      (RealArray.update (duArr, i, q);
                       lp (i + 1, acc + q * u - 0.5 * q * q * delta))
                    else if u < qm1 * delta then
                      (RealArray.update (duArr, i, qm1);
                       lp (i + 1, acc + qm1 * u - 0.5 * qm1 * qm1 * delta))
                    else
                      (RealArray.update (duArr, i, u / delta);
                       lp (i + 1, acc + 0.5 * u * u / delta))
                  end
              val sumL = lp (0, 0.0)
              val duTen = Tensor.fromRealVector ([n, 1], RealArray.vector duArr)
              val xtdu = Blas.gemm {
                transA = Blas.Trans,
                transB = Blas.NoTrans,
                alpha = 1.0,
                a = xc,
                b = duTen,
                beta = 0.0,
                c = NONE
              }
              val xtduRv = Tensor.toRealVector (Tensor.contiguous xtdu)
              val sumDu =
                let fun sLp (i, acc) = if i >= n then acc else sLp (i + 1, acc + RealArray.sub (duArr, i))
                in sLp (0, 0.0) end
              val gRv = RealVector.tabulate (dim, fn i =>
                if i < p then (~ (RealVector.sub (xtduRv, i))) / fnN
                else (~sumDu) / fnN)
            in
              (sumL / fnN, gRv)
            end
          val ogCache : (RealVector.vector * real * RealVector.vector) option ref = ref NONE
          fun objAndGrad (th : Tensor.f64) : real * RealVector.vector =
            let val thRv = Tensor.toRealVector th
            in
              case !ogCache of
                SOME (prevTh, prevObj, prevG) =>
                  if sameRv (prevTh, thRv) then (prevObj, prevG)
                  else
                    let val (oVal, gVal) = computeObjGrad thRv
                    in ogCache := SOME (thRv, oVal, gVal); (oVal, gVal) end
              | NONE =>
                  let val (oVal, gVal) = computeObjGrad thRv
                  in ogCache := SOME (thRv, oVal, gVal); (oVal, gVal) end
            end
        in
          if alpha > 0.0 then
            let
              val l1W = Tensor.fromRealVector ([dim], RealVector.tabulate (dim, fn i =>
                if i < p then alpha else 0.0))
              val res = TensorOptimize.owlqn {
                objective = fn th => #1 (objAndGrad th),
                grad = fn th => Tensor.fromRealVector ([dim], #2 (objAndGrad th)),
                initial = curInit,
                l1Weights = l1W,
                historySize = 10,
                gradTol = tol,
                stepTol = 1.0e~12,
                maxIter = stageIters
              }
            in
              #params res
            end
          else
            let
              val res = TensorOptimize.lbfgs {
                objective = fn th => #1 (objAndGrad th),
                grad = fn th => Tensor.fromRealVector ([dim], #2 (objAndGrad th)),
                initial = curInit,
                historySize = 10,
                gradTol = tol,
                stepTol = 1.0e~12,
                maxIter = stageIters
              }
            in
              #params res
            end
        end

      val finalTh = List.foldl (fn (d, st) => solveStage (d, st)) init0 deltas
      val solRv = Tensor.toRealVector finalTh
      val coefT = Tensor.fromRealVector ([p], RealVector.tabulate (p, fn j => RealVector.sub (solRv, j)))
      val bOut = if fitIntercept then RealVector.sub (solRv, p) else 0.0
    in
      {coef = coefT, intercept = bOut, nFeatures = p}
    end

  fun predictQuantile (m : quantile_model) (x : Tensor.f64) : Tensor.f64 =
    let
      val (_, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val () = checkPredictFeatures (#nFeatures m, p)
      val pred = Blas.mv (Tensor.contiguous x, #coef m)
    in
      Tensor.add (pred, Tensor.scalar TensorDtype.f64 (#intercept m))
    end

  fun quantileRegParams (m : quantile_model) =
    {coef = #coef m, intercept = #intercept m}

  fun fromQuantileRegSpec {coef, intercept} : quantile_model =
    let
      val cCont = Tensor.contiguous coef
      val () = checkFiniteRv ("coef", Tensor.toRealVector cCont)
      val () = checkFiniteReal ("intercept", intercept)
    in
      case Tensor.shape cCont of
        [p] =>
          if p <= 0 orelse p > #maxFeatures MlError.defaultLimits then
            MlError.fail (MlError.InvalidInput, "invalid feature count in coef")
          else
            {coef = cCont, intercept = intercept, nFeatures = p}
      | s =>
          MlError.fail (MlError.ShapeMismatch,
            "coef must be 1-D, got rank " ^ Int.toString (List.length s))
    end

  (* ---- RansacRegressor ---- *)

  fun fitRansac {minSamples, residualThreshold, maxTrials, seed}
                (x : Tensor.f64, y : Tensor.f64) : ransac_model =
    let
      val () = checkMaxIter ("maxTrials", maxTrials)
      val (n, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val () = MlMatrix.validateTarget1d (n, y)
      val ms =
        case minSamples of
          NONE => Int.min (n, p + 1)
        | SOME k =>
            if k < 1 orelse k > n then
              MlError.fail (MlError.InvalidConfig, "minSamples must be in [1, nSamples]")
            else k
      val yc = Tensor.contiguous y
      val yRv = Tensor.toRealVector yc
      val thr =
        case residualThreshold of
          SOME t =>
            (checkNonNegReal ("residualThreshold", t); t)
        | NONE =>
            let val m = madOfRv yRv
            in if m > 0.0 then m else 1.0e~6 end
      val xc = Tensor.contiguous x
      val g0 = Random.fromSeed seed

      fun evalModel (m : linear_reg_model) : int * real * bool vector =
        let
          val preds = Tensor.toRealVector (Tensor.contiguous (predictLinearRegression m xc))
          val inlCount = ref 0
          val rss = ref 0.0
          val maskVec = Vector.tabulate (n, fn i =>
            let
              val err = Real.abs (RealVector.sub (yRv, i) - RealVector.sub (preds, i))
              val ok = err <= thr
            in
              if ok then (inlCount := !inlCount + 1; rss := !rss + err * err) else ();
              ok
            end)
        in
          (!inlCount, !rss, maskVec)
        end

      val fallbackModel = fitLinearRegression {fitIntercept = true} (xc, yc)
      val (fbCnt, fbRss, fbMask) = evalModel fallbackModel

      fun trialLoop (t : int, g : Random.gen, bestCnt : int, bestRss : real,
                     bestMask : bool vector) =
        if t >= maxTrials orelse bestCnt = n then (bestCnt, bestMask)
        else
          let
            val (idxT, g') = Tensor.randChoice {n = n, k = ms, replace = false, weights = NONE} g
            val xSub = MlMatrix.takeRows (xc, idxT)
            val ySub = MlMatrix.takeTargets (yc, idxT)
            val candOpt =
              (SOME (fitLinearRegression {fitIntercept = true} (xSub, ySub)))
              handle MlError.MlError _ => NONE
                   | TensorError.TensorError _ => NONE
          in
            case candOpt of
              NONE => trialLoop (t + 1, g', bestCnt, bestRss, bestMask)
            | SOME cm =>
                let
                  val (cnt, rss, maskV) = evalModel cm
                in
                  if cnt > bestCnt orelse (cnt = bestCnt andalso rss < bestRss) then
                    trialLoop (t + 1, g', cnt, rss, maskV)
                  else
                    trialLoop (t + 1, g', bestCnt, bestRss, bestMask)
                end
          end

      val (bestCnt, bestMask) = trialLoop (0, g0, fbCnt, fbRss, fbMask)
      val finalModel =
        if bestCnt > 0 then
          let
            val idxsRev = ref ([] : Int64.int list)
            val () =
              let
                fun lp i =
                  if i >= n then ()
                  else
                    (if Vector.sub (bestMask, i) then idxsRev := Int64.fromInt i :: !idxsRev else ();
                     lp (i + 1))
              in lp 0 end
            val idxT = Tensor.fromList TensorDtype.i64 ([bestCnt], List.rev (!idxsRev))
            val xInl = MlMatrix.takeRows (xc, idxT)
            val yInl = MlMatrix.takeTargets (yc, idxT)
          in
            fitLinearRegression {fitIntercept = true} (xInl, yInl)
          end
        else
          fallbackModel
      val (_, _, finalMaskVec) = evalModel finalModel
      val {coef, intercept} = linearRegParams finalModel
    in
      {
        coef = coef,
        intercept = Tensor.get (intercept, [0]),
        inliers = Tensor.fromVector TensorDtype.bool ([n], finalMaskVec),
        nFeatures = p
      }
    end

  fun predictRansac (m : ransac_model) (x : Tensor.f64) : Tensor.f64 =
    let
      val (_, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val () = checkPredictFeatures (#nFeatures m, p)
      val pred = Blas.mv (Tensor.contiguous x, #coef m)
    in
      Tensor.add (pred, Tensor.scalar TensorDtype.f64 (#intercept m))
    end

  fun ransacInliers (m : ransac_model) : Tensor.mask = #inliers m

  (* ---- KernelRidge ---- *)

  fun evalKernelMatrix (kernel : string, gamma : real, degree : int, coef0 : real)
                       (x1 : Tensor.f64, x2 : Tensor.f64) : Tensor.f64 =
    let
      fun dotMat () =
        Blas.gemm {
          transA = Blas.NoTrans,
          transB = Blas.Trans,
          alpha = 1.0,
          a = x1,
          b = x2,
          beta = 0.0,
          c = NONE
        }
    in
      case kernel of
        "linear" => dotMat ()
      | "rbf" =>
          let val d2 = Tensor.cdist Tensor.DistSqEuclidean (x1, x2)
          in Tensor.exp (Tensor.mul (d2, Tensor.scalar TensorDtype.f64 (~gamma))) end
      | "laplacian" =>
          let val d1 = Tensor.cdist Tensor.DistManhattan (x1, x2)
          in Tensor.exp (Tensor.mul (d1, Tensor.scalar TensorDtype.f64 (~gamma))) end
      | "poly" =>
          let
            val base = Tensor.add (Tensor.mul (dotMat (), Tensor.scalar TensorDtype.f64 gamma),
                                   Tensor.scalar TensorDtype.f64 coef0)
          in
            Tensor.pow (base, Tensor.scalar TensorDtype.f64 (Real.fromInt degree))
          end
      | "polynomial" =>
          let
            val base = Tensor.add (Tensor.mul (dotMat (), Tensor.scalar TensorDtype.f64 gamma),
                                   Tensor.scalar TensorDtype.f64 coef0)
          in
            Tensor.pow (base, Tensor.scalar TensorDtype.f64 (Real.fromInt degree))
          end
      | "sigmoid" =>
          let
            val base = Tensor.add (Tensor.mul (dotMat (), Tensor.scalar TensorDtype.f64 gamma),
                                   Tensor.scalar TensorDtype.f64 coef0)
          in
            Tensor.tanh base
          end
      | "cosine" =>
          let val dc = Tensor.cdist Tensor.DistCosine (x1, x2)
          in Tensor.sub (Tensor.scalar TensorDtype.f64 1.0, dc) end
      | _ =>
          MlError.fail (MlError.InvalidConfig, "unknown kernel: " ^ kernel)
    end

  fun fitKernelRidge {alpha, kernel, gamma, degree, coef0}
                     (x : Tensor.f64, y : Tensor.f64) : kernel_ridge_model =
    let
      val () =
        case kernel of
          "linear" => ()
        | "rbf" => ()
        | "laplacian" => ()
        | "poly" => ()
        | "polynomial" => ()
        | "sigmoid" => ()
        | "cosine" => ()
        | _ => MlError.fail (MlError.InvalidConfig, "unknown kernel: " ^ kernel)
      val () = checkNonNegReal ("alpha", alpha)
      val () = checkFiniteReal ("coef0", coef0)
      val () =
        if degree < 1 then MlError.fail (MlError.InvalidConfig, "degree must be >= 1")
        else ()
      val (n, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val (isMulti, _, yMat) = checkTarget1dOr2d (n, y)
      val () = checkMatrixBytes (n, n, "fitKernelRidge")
      val gEff =
        case gamma of
          NONE => 1.0 / Real.fromInt p
        | SOME g => (checkPositiveReal ("gamma", g); g)
      val xc = Tensor.contiguous x
      val kMat = evalKernelMatrix (kernel, gEff, degree, coef0) (xc, xc)
      val () = checkFiniteRv ("kernel matrix", Tensor.toRealVector (Tensor.contiguous kMat))
      val regK = Tensor.add (kMat, Tensor.mul (Tensor.identity TensorDtype.f64 n,
                                               Tensor.scalar TensorDtype.f64 alpha))
      val dual =
        (if alpha > 0.0 then
           (let val chol = Lapack.cholesky {uplo = Lapack.Lower} regK
            in Lapack.choleskySolve {uplo = Lapack.Lower} (chol, yMat) end)
           handle TensorError.TensorError _ =>
             #solution (Lapack.lstsq {rcond = NONE} (regK, yMat))
         else
           #solution (Lapack.lstsq {rcond = NONE} (regK, yMat)))
        handle TensorError.TensorError {message, ...} =>
          MlError.fail (MlError.SingularCovariance, "fitKernelRidge solve failed: " ^ message)
    in
      {
        xTrain = xc,
        dualCoef = dual,
        kernel = kernel,
        gamma = gEff,
        degree = degree,
        coef0 = coef0,
        nFeatures = p,
        isMulti = isMulti
      }
    end

  fun predictKernelRidge (m : kernel_ridge_model) (x : Tensor.f64) : Tensor.f64 =
    let
      val (n, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val () = checkPredictFeatures (#nFeatures m, p)
      val nTrain = Tensor.dim (#xTrain m, 0)
      val () = checkMatrixBytes (n, nTrain, "predictKernelRidge")
      val kTest = evalKernelMatrix (#kernel m, #gamma m, #degree m, #coef0 m)
                    (Tensor.contiguous x, #xTrain m)
      val out = Blas.matmul (kTest, #dualCoef m)
    in
      if #isMulti m then out
      else Tensor.reshape (out, [n])
    end

  (* ---- Online SGD, Perceptron & Passive-Aggressive ---- *)

  val defaultSgdConfig : sgd_config = {
    loss = SgdHinge,
    penalty = PenaltyL2,
    alpha = 1.0e~4,
    eta0 = 0.01,
    learningRate = "optimal",
    fitIntercept = true,
    maxIter = 1000,
    tol = 1.0e~3,
    seed = 0w42
  }

  fun validateSgdConfig (cfg : sgd_config) : unit =
    let
      val () =
        case #loss cfg of
          SgdHuber eps => checkPositiveReal ("huber epsilon", eps)
        | _ => ()
      val () = validatePenalty (#penalty cfg)
      val () = checkNonNegReal ("alpha", #alpha cfg)
      val () = checkPositiveReal ("eta0", #eta0 cfg)
      val () =
        case #learningRate cfg of
          "constant" => ()
        | "optimal" => ()
        | "invscaling" => ()
        | "adaptive" => ()
        | s => MlError.fail (MlError.InvalidConfig, "unknown learningRate: " ^ s)
      val () = checkMaxIter ("maxIter", #maxIter cfg)
      val () = checkNonNegReal ("tol", #tol cfg)
    in
      ()
    end

  fun computeStepSize (cfg : sgd_config, step : int, curEta0 : real) : real =
    let
      val t = Real.fromInt (step + 1)
    in
      case #learningRate cfg of
        "constant" => curEta0
      | "adaptive" => curEta0
      | "invscaling" => curEta0 / Math.pow (t, 0.25)
      | _ =>
          let
            val aEff = Real.max (#alpha cfg, 1.0e~6)
            val t0 = 1.0 / (aEff * Real.max (#eta0 cfg, 0.01))
          in
            1.0 / (aEff * (t + t0))
          end
    end

  fun sgdLossGradClass (loss : sgd_loss, z : real, ypm : real) : real * real =
    (* returns (lossVal, dLoss / dz) where ypm in {+1.0, -1.0} *)
    case loss of
      SgdHinge =>
        let val m = ypm * z
        in if m < 1.0 then (1.0 - m, ~ypm) else (0.0, 0.0) end
    | SgdLogLoss =>
        let
          val m = ypm * z
          val lv = softplusScalar (~m)
          val pNeg = sigmoid (~m)
        in
          (lv, ~ypm * pNeg)
        end
    | SgdModifiedHuber =>
        let val m = ypm * z
        in
          if m >= 1.0 then (0.0, 0.0)
          else if m >= ~1.0 then
            let val d = 1.0 - m
            in (d * d, ~2.0 * ypm * d) end
          else
            (~4.0 * m, ~4.0 * ypm)
        end
    | SgdSquaredError =>
        let val diff = z - ypm
        in (0.5 * diff * diff, diff) end
    | SgdHuber eps =>
        let
          val diff = z - ypm
          val ad = Real.abs diff
        in
          if ad <= eps then (0.5 * diff * diff, diff)
          else (eps * ad - 0.5 * eps * eps, if diff >= 0.0 then eps else ~eps)
        end

  fun applySgdPenaltyDense (pen : penalty, alpha : real, eta : real, wArr : RealArray.array,
                            wBase : int, p : int) : unit =
    let
      val (l1, l2) = penaltyStrengths (pen, alpha)
      val decay = if l2 > 0.0 then Real.max (0.0, 1.0 - eta * l2) else 1.0
      val thr = eta * l1
      fun lp j =
        if j >= p then ()
        else
          let
            val idx = wBase + j
            val wj = RealArray.sub (wArr, idx) * decay
            val wj' = if thr > 0.0 then softThreshold (wj, thr) else wj
          in
            RealArray.update (wArr, idx, wj');
            lp (j + 1)
          end
    in
      if l1 > 0.0 orelse l2 > 0.0 then lp 0 else ()
    end

  fun sgdEpochDenseClass (cfg : sgd_config, d : MlMatrix.design, n : int, p : int,
                          yIdx : int vector, k : int, isBinary : bool,
                          wArr : RealArray.array, bArr : RealArray.array,
                          order : int vector, stepRef : int ref, curEta0 : real) : real =
    let
      val nModels = if isBinary then 1 else k
      val fitB = #fitIntercept cfg
      val loss = #loss cfg
      val pen = #penalty cfg
      val alpha = #alpha cfg
      val lossAcc = ref 0.0
      val (l1Str, l2Str) = penaltyStrengths (pen, alpha)
      fun dotRowDense (xv : RealVector.vector, rBase : int, wBase : int) : real =
        let
          fun lp (j, acc) =
            if j >= p then acc
            else lp (j + 1, acc + RealVector.sub (xv, rBase + j) * RealArray.sub (wArr, wBase + j))
        in lp (0, 0.0) end
      fun updRowDense (xv : RealVector.vector, rBase : int, wBase : int, scale : real) : unit =
        let
          fun lp j =
            if j >= p then ()
            else
              (RealArray.update (wArr, wBase + j,
                 RealArray.sub (wArr, wBase + j) - scale * RealVector.sub (xv, rBase + j));
               lp (j + 1))
        in lp 0 end
    in
      case d of
        MlMatrix.Dense x =>
          let
            val xv = Tensor.toRealVector (Tensor.contiguous x)
            fun rowStep idx =
              if idx >= n then ()
              else
                let
                  val r = Vector.sub (order, idx)
                  val rBase = r * p
                  val yi = Vector.sub (yIdx, r)
                  val eta = computeStepSize (cfg, !stepRef, curEta0)
                  fun modLp m =
                    if m >= nModels then ()
                    else
                      let
                        val targetC = if isBinary then 1 else m
                        val ypm = if yi = targetC then 1.0 else ~1.0
                        val wBase = m * p
                        val z = dotRowDense (xv, rBase, wBase) + RealArray.sub (bArr, m)
                        val (lv, dz0) = sgdLossGradClass (loss, z, ypm)
                        val dz = Real.max (~1.0e6, Real.min (1.0e6, dz0))
                      in
                        lossAcc := !lossAcc + lv;
                        applySgdPenaltyDense (pen, alpha, eta, wArr, wBase, p);
                        if Real.abs dz > 0.0 then
                          (updRowDense (xv, rBase, wBase, eta * dz);
                           if fitB then RealArray.update (bArr, m, RealArray.sub (bArr, m) - eta * dz) else ())
                        else ();
                        modLp (m + 1)
                      end
                in
                  modLp 0;
                  stepRef := !stepRef + 1;
                  rowStep (idx + 1)
                end
          in
            rowStep 0;
            !lossAcc / Real.fromInt (n * nModels)
          end
      | MlMatrix.Sparse a0 =>
          let
            val a = SparseMat.toCsr a0
            val rp = SparseMat.rowPtr a
            val ci = SparseMat.colIdx a
            val vs = SparseMat.valuesReal a
            val useL1 = l1Str > 0.0
            (* Lazy L2 scaling + exact cumulative L1 shrinkage matching dense SGD *)
            val wScale = Array.array (nModels, 1.0)
            val cumL1 = Array.array (nModels, 0.0)
            val lastL1 = RealArray.array (if useL1 then nModels * p else 0, 0.0)
            fun catchUpL1 (m : int, c : int) : unit =
              if not useL1 then ()
              else
                let
                  val idx = m * p + c
                  val curU = Array.sub (cumL1, m)
                  val delta = curU - RealArray.sub (lastL1, idx)
                in
                  if delta > 0.0 then
                    (RealArray.update (wArr, idx, softThreshold (RealArray.sub (wArr, idx), delta));
                     RealArray.update (lastL1, idx, curU))
                  else ()
                end
            fun flushModel (m : int) : unit =
              let
                val s = Array.sub (wScale, m)
                val u = Array.sub (cumL1, m)
              in
                if Real.== (s, 1.0) andalso (not useL1 orelse Real.== (u, 0.0)) then ()
                else
                  let
                    val wBase = m * p
                    fun lp j =
                      if j >= p then ()
                      else
                        let
                          val idx = wBase + j
                          val w0 =
                            if useL1 then
                              let val d = u - RealArray.sub (lastL1, idx)
                              in
                                RealArray.update (lastL1, idx, 0.0);
                                if d > 0.0 then softThreshold (RealArray.sub (wArr, idx), d)
                                else RealArray.sub (wArr, idx)
                              end
                            else RealArray.sub (wArr, idx)
                        in
                          RealArray.update (wArr, idx, w0 * s);
                          lp (j + 1)
                        end
                  in
                    lp 0;
                    Array.update (wScale, m, 1.0);
                    Array.update (cumL1, m, 0.0)
                  end
              end
            fun rowStep idx =
              if idx >= n then ()
              else
                let
                  val r = Vector.sub (order, idx)
                  val rs = Vector.sub (rp, r)
                  val re = Vector.sub (rp, r + 1)
                  val yi = Vector.sub (yIdx, r)
                  val eta = computeStepSize (cfg, !stepRef, curEta0)
                  fun modLp m =
                    if m >= nModels then ()
                    else
                      let
                        val targetC = if isBinary then 1 else m
                        val ypm = if yi = targetC then 1.0 else ~1.0
                        val wBase = m * p
                        val curS = Array.sub (wScale, m)
                        fun dotSp (kIdx, acc) =
                          if kIdx >= re then acc
                          else
                            let
                              val c = Vector.sub (ci, kIdx)
                              val () = catchUpL1 (m, c)
                            in
                              dotSp (kIdx + 1, acc + RealVector.sub (vs, kIdx) * RealArray.sub (wArr, wBase + c))
                            end
                        val z = curS * dotSp (rs, 0.0) + RealArray.sub (bArr, m)
                        val (lv, dz0) = sgdLossGradClass (loss, z, ypm)
                        val dz = Real.max (~1.0e6, Real.min (1.0e6, dz0))
                        val decay = if l2Str > 0.0 then Real.max (0.0, 1.0 - eta * l2Str) else 1.0
                        val nextS = curS * decay
                        val () =
                          if nextS < 1.0e~6 then
                            (flushModel m;
                             if decay <= 0.0 then
                               let
                                 fun zLp j =
                                   if j >= p then ()
                                   else (RealArray.update (wArr, wBase + j, 0.0); zLp (j + 1))
                               in zLp 0 end
                             else
                               let
                                 fun sLp j =
                                   if j >= p then ()
                                   else (RealArray.update (wArr, wBase + j, RealArray.sub (wArr, wBase + j) * decay); sLp (j + 1))
                               in
                                 sLp 0;
                                 if useL1 then Array.update (cumL1, m, eta * l1Str) else ()
                               end)
                          else
                            (Array.update (wScale, m, nextS);
                             if useL1 then Array.update (cumL1, m, Array.sub (cumL1, m) + eta * l1Str / nextS) else ())
                        val sNow = Array.sub (wScale, m)
                        val invS = 1.0 / sNow
                      in
                        lossAcc := !lossAcc + lv;
                        if Real.abs dz > 0.0 then
                          let
                            val stepScale = eta * dz * invS
                            fun updSp kIdx =
                              if kIdx >= re then ()
                              else
                                let
                                  val c = Vector.sub (ci, kIdx)
                                  val () = catchUpL1 (m, c)
                                  val wNew = RealArray.sub (wArr, wBase + c) - stepScale * RealVector.sub (vs, kIdx)
                                in
                                  RealArray.update (wArr, wBase + c, wNew);
                                  updSp (kIdx + 1)
                                end
                          in
                            updSp rs;
                            if fitB then RealArray.update (bArr, m, RealArray.sub (bArr, m) - eta * dz) else ()
                          end
                        else ();
                        modLp (m + 1)
                      end
                in
                  modLp 0;
                  stepRef := !stepRef + 1;
                  rowStep (idx + 1)
                end
            val () = rowStep 0
            fun flushAll m = if m >= nModels then () else (flushModel m; flushAll (m + 1))
            val () = flushAll 0
          in
            !lossAcc / Real.fromInt (n * nModels)
          end
    end

  fun partialFitSgdClassifier (cfg : sgd_config)
                              (modelOpt : sgd_classifier_model option)
                              {x, y, classes = classesOpt}
                              : sgd_classifier_model =
    let
      val () = validateSgdConfig cfg
      val (n, p) = validateDesign x
      val {classes = yClasses, ...} = MlMatrix.validateLabels (n, y)
      val (classes, isBinary, wArr, bArr, stepRef, seedSt) =
        case modelOpt of
          NONE =>
            let
              val cls =
                case classesOpt of
                  SOME c =>
                    let val _ = checkUniqueClasses c
                    in Tensor.copy c end
                | NONE => yClasses
              val k = Tensor.size cls
              val () =
                if k < 2 then MlError.fail (MlError.InvalidLabel, "SgdClassifier requires at least 2 classes")
                else ()
              val isBin = (k = 2)
              val nMod = if isBin then 1 else k
            in
              (cls, isBin, RealArray.array (nMod * p, 0.0), RealArray.array (nMod, 0.0),
               ref 0, #seed cfg)
            end
        | SOME prev =>
            let
              val () = checkPredictFeatures (#nFeatures prev, p)
              val wRv = Tensor.toRealVector (Tensor.contiguous (#coef prev))
              val bRv = Tensor.toRealVector (Tensor.contiguous (#intercept prev))
            in
              (#classes prev, #isBinary prev,
               RealArray.tabulate (RealVector.length wRv, fn i => RealVector.sub (wRv, i)),
               RealArray.tabulate (RealVector.length bRv, fn i => RealVector.sub (bRv, i)),
               ref (#stepsDone prev), #seedState prev)
            end
      val cv = Tensor.toVector classes
      val k = Vector.length cv
      val yIdx = mapLabelsToIndices (cv, y)
      val g0 = Random.fromSeed seedSt
      val (order, g1) = permuteIndices (n, g0)
      val nextSeed = #1 (Random.word64 g1)
      val _ = sgdEpochDenseClass (cfg, x, n, p, yIdx, k, isBinary, wArr, bArr, order, stepRef, #eta0 cfg)
      val nMod = if isBinary then 1 else k
    in
      {
        classes = classes,
        coef = Tensor.fromRealVector ([nMod, p], RealArray.vector wArr),
        intercept = Tensor.fromRealVector ([nMod], RealArray.vector bArr),
        nFeatures = p,
        isBinary = isBinary,
        stepsDone = !stepRef,
        seedState = nextSeed
      }
    end

  fun fitSgdClassifier (cfg : sgd_config) (x : MlMatrix.design, y : Tensor.i64)
      : sgd_classifier_model =
    let
      val () = validateSgdConfig cfg
      val (n, p) = validateDesign x
      val {classes, ...} = MlMatrix.validateLabels (n, y)
      val k = Tensor.size classes
      val () =
        if k < 2 then MlError.fail (MlError.InvalidLabel, "SgdClassifier requires at least 2 classes")
        else ()
      val isBinary = (k = 2)
      val nMod = if isBinary then 1 else k
      val cv = Tensor.toVector classes
      val yIdx = mapLabelsToIndices (cv, y)
      val wArr = RealArray.array (nMod * p, 0.0)
      val bArr = RealArray.array (nMod, 0.0)
      val stepRef = ref 0
      val maxEp = #maxIter cfg
      val tol = #tol cfg
      fun epochLoop (ep : int, g : Random.gen, bestLoss : real, noImp : int, eta0Cur : real) =
        if ep >= maxEp then g
        else
          let
            val (order, g') = permuteIndices (n, g)
            val epLoss = sgdEpochDenseClass (cfg, x, n, p, yIdx, k, isBinary, wArr, bArr, order, stepRef, eta0Cur)
            val improved = epLoss < bestLoss - tol
            val nextBest = if improved then epLoss else bestLoss
            val nextNoImp = if improved then 0 else noImp + 1
          in
            if nextNoImp >= 5 then
              if #learningRate cfg = "adaptive" andalso eta0Cur > 1.0e~6 then
                epochLoop (ep + 1, g', nextBest, 0, 0.5 * eta0Cur)
              else g'
            else
              epochLoop (ep + 1, g', nextBest, nextNoImp, eta0Cur)
          end
      val gEnd = epochLoop (0, Random.fromSeed (#seed cfg), Real.posInf, 0, #eta0 cfg)
    in
      {
        classes = classes,
        coef = Tensor.fromRealVector ([nMod, p], RealArray.vector wArr),
        intercept = Tensor.fromRealVector ([nMod], RealArray.vector bArr),
        nFeatures = p,
        isBinary = isBinary,
        stepsDone = !stepRef,
        seedState = #1 (Random.word64 gEnd)
      }
    end

  fun decisionFunctionSgdClassifier (m : sgd_classifier_model) (d : MlMatrix.design) : Tensor.f64 =
    let
      val (n, p) = validateDesign d
      val () = checkPredictFeatures (#nFeatures m, p)
      val scores = linearScoresDesign (d, #coef m, #intercept m)
    in
      if #isBinary m then Tensor.reshape (scores, [n])
      else scores
    end

  fun predictSgdClassifier (m : sgd_classifier_model) (d : MlMatrix.design) : Tensor.i64 =
    let
      val (n, p) = validateDesign d
      val () = checkPredictFeatures (#nFeatures m, p)
      val cv = Tensor.toVector (#classes m)
      val scores = linearScoresDesign (d, #coef m, #intercept m)
    in
      if #isBinary m then
        let
          val zRv = Tensor.toRealVector (Tensor.contiguous scores)
          val c0 = Vector.sub (cv, 0)
          val c1 = Vector.sub (cv, 1)
        in
          Tensor.fromVector TensorDtype.i64 ([n], Vector.tabulate (n, fn i =>
            if RealVector.sub (zRv, i) >= 0.0 then c1 else c0))
        end
      else
        let
          val idx = Tensor.argmax {axis = SOME 1, keepdims = false} scores
          val iv = Tensor.toVector idx
        in
          Tensor.fromVector TensorDtype.i64 ([n], Vector.tabulate (n, fn i =>
            Vector.sub (cv, Int64.toInt (Vector.sub (iv, i)))))
        end
    end

  fun sgdClassifierParams (m : sgd_classifier_model) =
    {classes = #classes m, coef = #coef m, intercept = #intercept m}

  fun fromSgdClassifierSpec {classes, coef, intercept} : sgd_classifier_model =
    let
      val lm = fromLogisticSpec {classes = classes, coef = coef, intercept = intercept}
    in
      {
        classes = #classes lm,
        coef = #coef lm,
        intercept = #intercept lm,
        nFeatures = #nFeatures lm,
        isBinary = #isBinary lm,
        stepsDone = 0,
        seedState = 0w42
      }
    end

  fun sgdEpochReg (cfg : sgd_config, d : MlMatrix.design, n : int, p : int,
                   yRv : RealVector.vector, wArr : RealArray.array, bRef : real ref,
                   order : int vector, stepRef : int ref, curEta0 : real) : real =
    let
      val fitB = #fitIntercept cfg
      val loss = #loss cfg
      val pen = #penalty cfg
      val alpha = #alpha cfg
      val (l1Str, l2Str) = penaltyStrengths (pen, alpha)
      val lossAcc = ref 0.0
      fun regLossGrad (z : real, yt : real) : real * real =
        case loss of
          SgdSquaredError =>
            let val diff = z - yt
            in (0.5 * diff * diff, diff) end
        | SgdHuber eps =>
            let
              val diff = z - yt
              val ad = Real.abs diff
            in
              if ad <= eps then (0.5 * diff * diff, diff)
              else (eps * ad - 0.5 * eps * eps, if diff >= 0.0 then eps else ~eps)
            end
        | _ =>
            let val diff = z - yt
            in (0.5 * diff * diff, diff) end
    in
      case d of
        MlMatrix.Dense x =>
          let
            val xv = Tensor.toRealVector (Tensor.contiguous x)
            fun rowStep idx =
              if idx >= n then ()
              else
                let
                  val r = Vector.sub (order, idx)
                  val rBase = r * p
                  val eta = computeStepSize (cfg, !stepRef, curEta0)
                  fun dotR (j, acc) =
                    if j >= p then acc
                    else dotR (j + 1, acc + RealVector.sub (xv, rBase + j) * RealArray.sub (wArr, j))
                  val z = dotR (0, 0.0) + !bRef
                  val (lv, dz) = regLossGrad (z, RealVector.sub (yRv, r))
                  val dzClip = Real.max (~1.0e6, Real.min (1.0e6, dz))
                in
                  lossAcc := !lossAcc + lv;
                  applySgdPenaltyDense (pen, alpha, eta, wArr, 0, p);
                  if Real.abs dzClip > 0.0 then
                    let
                      val sc = eta * dzClip
                      fun upd j =
                        if j >= p then ()
                        else
                          (RealArray.update (wArr, j,
                             RealArray.sub (wArr, j) - sc * RealVector.sub (xv, rBase + j));
                           upd (j + 1))
                    in
                      upd 0;
                      if fitB then bRef := !bRef - sc else ()
                    end
                  else ();
                  stepRef := !stepRef + 1;
                  rowStep (idx + 1)
                end
          in
            rowStep 0;
            !lossAcc / Real.fromInt n
          end
      | MlMatrix.Sparse a0 =>
          let
            val a = SparseMat.toCsr a0
            val rp = SparseMat.rowPtr a
            val ci = SparseMat.colIdx a
            val vs = SparseMat.valuesReal a
            val useL1 = l1Str > 0.0
            val wScale = ref 1.0
            val cumL1 = ref 0.0
            val lastL1 = RealArray.array (if useL1 then p else 0, 0.0)
            fun catchUpL1 (c : int) : unit =
              if not useL1 then ()
              else
                let
                  val curU = !cumL1
                  val delta = curU - RealArray.sub (lastL1, c)
                in
                  if delta > 0.0 then
                    (RealArray.update (wArr, c, softThreshold (RealArray.sub (wArr, c), delta));
                     RealArray.update (lastL1, c, curU))
                  else ()
                end
            fun flush () =
              let
                val s = !wScale
                val u = !cumL1
              in
                if Real.== (s, 1.0) andalso (not useL1 orelse Real.== (u, 0.0)) then ()
                else
                  let
                    fun lp j =
                      if j >= p then ()
                      else
                        let
                          val w0 =
                            if useL1 then
                              let val d = u - RealArray.sub (lastL1, j)
                              in
                                RealArray.update (lastL1, j, 0.0);
                                if d > 0.0 then softThreshold (RealArray.sub (wArr, j), d)
                                else RealArray.sub (wArr, j)
                              end
                            else RealArray.sub (wArr, j)
                        in
                          RealArray.update (wArr, j, w0 * s);
                          lp (j + 1)
                        end
                  in
                    lp 0;
                    wScale := 1.0;
                    cumL1 := 0.0
                  end
              end
            fun rowStep idx =
              if idx >= n then ()
              else
                let
                  val r = Vector.sub (order, idx)
                  val rs = Vector.sub (rp, r)
                  val re = Vector.sub (rp, r + 1)
                  val eta = computeStepSize (cfg, !stepRef, curEta0)
                  fun dotSp (kIdx, acc) =
                    if kIdx >= re then acc
                    else
                      let
                        val c = Vector.sub (ci, kIdx)
                        val () = catchUpL1 c
                      in
                        dotSp (kIdx + 1, acc + RealVector.sub (vs, kIdx) * RealArray.sub (wArr, c))
                      end
                  val z = !wScale * dotSp (rs, 0.0) + !bRef
                  val (lv, dz) = regLossGrad (z, RealVector.sub (yRv, r))
                  val dzClip = Real.max (~1.0e6, Real.min (1.0e6, dz))
                  val decay = if l2Str > 0.0 then Real.max (0.0, 1.0 - eta * l2Str) else 1.0
                  val nextS = !wScale * decay
                  val () =
                    if nextS < 1.0e~6 then
                      (flush ();
                       if decay <= 0.0 then
                         let fun zLp j = if j >= p then () else (RealArray.update (wArr, j, 0.0); zLp (j + 1))
                         in zLp 0 end
                       else
                         let fun sLp j = if j >= p then () else (RealArray.update (wArr, j, RealArray.sub (wArr, j) * decay); sLp (j + 1))
                         in
                           sLp 0;
                           if useL1 then cumL1 := eta * l1Str else ()
                         end)
                    else
                      (wScale := nextS;
                       if useL1 then cumL1 := !cumL1 + eta * l1Str / nextS else ())
                  val invS = 1.0 / !wScale
                in
                  lossAcc := !lossAcc + lv;
                  if Real.abs dzClip > 0.0 then
                    let
                      val sc = eta * dzClip * invS
                      fun updSp kIdx =
                        if kIdx >= re then ()
                        else
                          let
                            val c = Vector.sub (ci, kIdx)
                            val () = catchUpL1 c
                            val wNew = RealArray.sub (wArr, c) - sc * RealVector.sub (vs, kIdx)
                          in
                            RealArray.update (wArr, c, wNew);
                            updSp (kIdx + 1)
                          end
                    in
                      updSp rs;
                      if fitB then bRef := !bRef - eta * dzClip else ()
                    end
                  else ();
                  stepRef := !stepRef + 1;
                  rowStep (idx + 1)
                end
            val () = rowStep 0
            val () = flush ()
          in
            !lossAcc / Real.fromInt n
          end
    end

  fun partialFitSgdRegressor (cfg : sgd_config)
                             (modelOpt : sgd_regressor_model option)
                             (x : MlMatrix.design, y : Tensor.f64) : sgd_regressor_model =
    let
      val () = validateSgdConfig cfg
      val (n, p) = validateDesign x
      val () = MlMatrix.validateTarget1d (n, y)
      val yRv = Tensor.toRealVector (Tensor.contiguous y)
      val (wArr, bRef, stepRef, seedSt) =
        case modelOpt of
          NONE => (RealArray.array (p, 0.0), ref 0.0, ref 0, #seed cfg)
        | SOME prev =>
            let
              val () = checkPredictFeatures (#nFeatures prev, p)
              val wRv = Tensor.toRealVector (Tensor.contiguous (#coef prev))
            in
              (RealArray.tabulate (p, fn j => RealVector.sub (wRv, j)),
               ref (#intercept prev), ref (#stepsDone prev), #seedState prev)
            end
      val g0 = Random.fromSeed seedSt
      val (order, g1) = permuteIndices (n, g0)
      val nextSeed = #1 (Random.word64 g1)
      val _ = sgdEpochReg (cfg, x, n, p, yRv, wArr, bRef, order, stepRef, #eta0 cfg)
    in
      {
        coef = Tensor.fromRealVector ([p], RealArray.vector wArr),
        intercept = !bRef,
        nFeatures = p,
        stepsDone = !stepRef,
        seedState = nextSeed
      }
    end

  fun fitSgdRegressor (cfg : sgd_config) (x : MlMatrix.design, y : Tensor.f64)
      : sgd_regressor_model =
    let
      val () = validateSgdConfig cfg
      val (n, p) = validateDesign x
      val () = MlMatrix.validateTarget1d (n, y)
      val yRv = Tensor.toRealVector (Tensor.contiguous y)
      val wArr = RealArray.array (p, 0.0)
      val bRef = ref 0.0
      val stepRef = ref 0
      val maxEp = #maxIter cfg
      val tol = #tol cfg
      fun epochLoop (ep : int, g : Random.gen, bestLoss : real, noImp : int, eta0Cur : real) =
        if ep >= maxEp then g
        else
          let
            val (order, g') = permuteIndices (n, g)
            val epLoss = sgdEpochReg (cfg, x, n, p, yRv, wArr, bRef, order, stepRef, eta0Cur)
            val improved = epLoss < bestLoss - tol
            val nextBest = if improved then epLoss else bestLoss
            val nextNoImp = if improved then 0 else noImp + 1
          in
            if nextNoImp >= 5 then
              if #learningRate cfg = "adaptive" andalso eta0Cur > 1.0e~6 then
                epochLoop (ep + 1, g', nextBest, 0, 0.5 * eta0Cur)
              else g'
            else
              epochLoop (ep + 1, g', nextBest, nextNoImp, eta0Cur)
          end
      val gEnd = epochLoop (0, Random.fromSeed (#seed cfg), Real.posInf, 0, #eta0 cfg)
    in
      {
        coef = Tensor.fromRealVector ([p], RealArray.vector wArr),
        intercept = !bRef,
        nFeatures = p,
        stepsDone = !stepRef,
        seedState = #1 (Random.word64 gEnd)
      }
    end

  fun predictSgdRegressor (m : sgd_regressor_model) (d : MlMatrix.design) : Tensor.f64 =
    let
      val (n, p) = validateDesign d
      val () = checkPredictFeatures (#nFeatures m, p)
      val w2d = Tensor.reshape (#coef m, [1, p])
      val b1d = Tensor.fromRealVector ([1], RealVector.fromList [#intercept m])
    in
      Tensor.reshape (linearScoresDesign (d, w2d, b1d), [n])
    end

  fun sgdRegressorParams (m : sgd_regressor_model) =
    {coef = #coef m, intercept = #intercept m}

  fun fromSgdRegressorSpec {coef, intercept} : sgd_regressor_model =
    let
      val cCont = Tensor.contiguous coef
      val () = checkFiniteRv ("coef", Tensor.toRealVector cCont)
      val () = checkFiniteReal ("intercept", intercept)
    in
      case Tensor.shape cCont of
        [p] =>
          if p <= 0 orelse p > #maxFeatures MlError.defaultLimits then
            MlError.fail (MlError.InvalidInput, "invalid feature count in coef")
          else
            {coef = cCont, intercept = intercept, nFeatures = p, stepsDone = 0, seedState = 0w42}
      | s =>
          MlError.fail (MlError.ShapeMismatch,
            "coef must be 1-D, got rank " ^ Int.toString (List.length s))
    end

  fun fitPerceptron {alpha, fitIntercept, maxIter, tol, seed}
                    (d : MlMatrix.design, y : Tensor.i64) : sgd_classifier_model =
    let
      val () = checkNonNegReal ("alpha", alpha)
      val () = checkMaxIter ("maxIter", maxIter)
      val () = checkNonNegReal ("tol", tol)
      val (n, p) = validateDesign d
      val {classes, ...} = MlMatrix.validateLabels (n, y)
      val k = Tensor.size classes
      val () =
        if k < 2 then MlError.fail (MlError.InvalidLabel, "Perceptron requires at least 2 classes")
        else ()
      val isBinary = (k = 2)
      val nMod = if isBinary then 1 else k
      val cv = Tensor.toVector classes
      val yIdx = mapLabelsToIndices (cv, y)
      val wArr = RealArray.array (nMod * p, 0.0)
      val bArr = RealArray.array (nMod, 0.0)
      val decay = if alpha > 0.0 then Real.max (0.0, 1.0 - alpha) else 1.0

      fun runEpoch (order : int vector) : int =
        let
          val mistakes = ref 0
        in
          case d of
            MlMatrix.Dense x =>
              let
                val xv = Tensor.toRealVector (Tensor.contiguous x)
                fun rLp idx =
                  if idx >= n then ()
                  else
                    let
                      val r = Vector.sub (order, idx)
                      val rBase = r * p
                      val yi = Vector.sub (yIdx, r)
                      fun mLp m =
                        if m >= nMod then ()
                        else
                          let
                            val tc = if isBinary then 1 else m
                            val ypm = if yi = tc then 1.0 else ~1.0
                            val wBase = m * p
                            fun dot (j, acc) =
                              if j >= p then acc
                              else dot (j + 1, acc + RealVector.sub (xv, rBase + j) * RealArray.sub (wArr, wBase + j))
                            val z = dot (0, 0.0) + RealArray.sub (bArr, m)
                            val () =
                              if alpha > 0.0 then
                                let
                                  fun decLp j =
                                    if j >= p then ()
                                    else (RealArray.update (wArr, wBase + j, RealArray.sub (wArr, wBase + j) * decay);
                                          decLp (j + 1))
                                in decLp 0 end
                              else ()
                          in
                            if ypm * z <= 0.0 then
                              let
                                fun upd j =
                                  if j >= p then ()
                                  else
                                    (RealArray.update (wArr, wBase + j,
                                       RealArray.sub (wArr, wBase + j) + ypm * RealVector.sub (xv, rBase + j));
                                     upd (j + 1))
                              in
                                mistakes := !mistakes + 1;
                                upd 0;
                                if fitIntercept then RealArray.update (bArr, m, RealArray.sub (bArr, m) + ypm) else ()
                              end
                            else ();
                            mLp (m + 1)
                          end
                    in
                      mLp 0;
                      rLp (idx + 1)
                    end
              in
                rLp 0;
                !mistakes
              end
          | MlMatrix.Sparse a0 =>
              let
                val a = SparseMat.toCsr a0
                val rp = SparseMat.rowPtr a
                val ci = SparseMat.colIdx a
                val vs = SparseMat.valuesReal a
                val wScale = Array.array (nMod, 1.0)
                fun flushModel m =
                  let
                    val s = Array.sub (wScale, m)
                  in
                    if Real.== (s, 1.0) then ()
                    else
                      let
                        val wBase = m * p
                        fun lp j =
                          if j >= p then ()
                          else (RealArray.update (wArr, wBase + j, RealArray.sub (wArr, wBase + j) * s);
                                lp (j + 1))
                      in
                        lp 0;
                        Array.update (wScale, m, 1.0)
                      end
                  end
                fun rLp idx =
                  if idx >= n then ()
                  else
                    let
                      val r = Vector.sub (order, idx)
                      val rs = Vector.sub (rp, r)
                      val re = Vector.sub (rp, r + 1)
                      val yi = Vector.sub (yIdx, r)
                      fun mLp m =
                        if m >= nMod then ()
                        else
                          let
                            val tc = if isBinary then 1 else m
                            val ypm = if yi = tc then 1.0 else ~1.0
                            val wBase = m * p
                            val curS = Array.sub (wScale, m)
                            fun dotSp (kIdx, acc) =
                              if kIdx >= re then acc
                              else dotSp (kIdx + 1, acc + RealVector.sub (vs, kIdx) * RealArray.sub (wArr, wBase + Vector.sub (ci, kIdx)))
                            val z = curS * dotSp (rs, 0.0) + RealArray.sub (bArr, m)
                            val () =
                              if alpha > 0.0 then
                                let val nextS = curS * decay
                                in
                                  if nextS < 1.0e~6 then
                                    (flushModel m;
                                     if decay <= 0.0 then
                                       let fun zLp j = if j >= p then () else (RealArray.update (wArr, wBase + j, 0.0); zLp (j + 1))
                                       in zLp 0 end
                                     else
                                       let fun sLp j = if j >= p then () else (RealArray.update (wArr, wBase + j, RealArray.sub (wArr, wBase + j) * decay); sLp (j + 1))
                                       in sLp 0 end)
                                  else Array.update (wScale, m, nextS)
                                end
                              else ()
                            val invS = 1.0 / Array.sub (wScale, m)
                          in
                            if ypm * z <= 0.0 then
                              let
                                val stepScale = ypm * invS
                                fun updSp kIdx =
                                  if kIdx >= re then ()
                                  else
                                    let val c = Vector.sub (ci, kIdx)
                                    in
                                      RealArray.update (wArr, wBase + c,
                                        RealArray.sub (wArr, wBase + c) + stepScale * RealVector.sub (vs, kIdx));
                                      updSp (kIdx + 1)
                                    end
                              in
                                mistakes := !mistakes + 1;
                                updSp rs;
                                if fitIntercept then RealArray.update (bArr, m, RealArray.sub (bArr, m) + ypm) else ()
                              end
                            else ();
                            mLp (m + 1)
                          end
                    in
                      mLp 0;
                      rLp (idx + 1)
                    end
                fun flushAll m = if m >= nMod then () else (flushModel m; flushAll (m + 1))
              in
                rLp 0;
                flushAll 0;
                !mistakes
              end
        end

      fun epLoop (ep : int, g : Random.gen) : int * Random.gen =
        if ep >= maxIter then (ep, g)
        else
          let
            val (order, g') = permuteIndices (n, g)
            val errCnt = runEpoch order
            val errRate = Real.fromInt errCnt / Real.fromInt (n * nMod)
          in
            if errCnt = 0 orelse errRate <= tol then (ep + 1, g')
            else epLoop (ep + 1, g')
          end
      val (epochsRun, gEnd) = epLoop (0, Random.fromSeed seed)
    in
      {
        classes = classes,
        coef = Tensor.fromRealVector ([nMod, p], RealArray.vector wArr),
        intercept = Tensor.fromRealVector ([nMod], RealArray.vector bArr),
        nFeatures = p,
        isBinary = isBinary,
        stepsDone = epochsRun * n,
        seedState = #1 (Random.word64 gEnd)
      }
    end

  fun fitPassiveAggressiveClassifier {c, fitIntercept, maxIter, tol, loss, seed}
                                     (d : MlMatrix.design, y : Tensor.i64)
                                     : passive_aggressive_model =
    let
      val () = checkPositiveReal ("c", c)
      val () = checkMaxIter ("maxIter", maxIter)
      val () = checkNonNegReal ("tol", tol)
      val isSquared =
        case loss of
          "hinge" => false
        | "squared_hinge" => true
        | s => MlError.fail (MlError.InvalidConfig, "loss must be \"hinge\" or \"squared_hinge\", got " ^ s)
      val (n, p) = validateDesign d
      val {classes, ...} = MlMatrix.validateLabels (n, y)
      val k = Tensor.size classes
      val () =
        if k < 2 then MlError.fail (MlError.InvalidLabel, "PassiveAggressive requires at least 2 classes")
        else ()
      val isBinary = (k = 2)
      val nMod = if isBinary then 1 else k
      val cv = Tensor.toVector classes
      val yIdx = mapLabelsToIndices (cv, y)
      val wArr = RealArray.array (nMod * p, 0.0)
      val bArr = RealArray.array (nMod, 0.0)

      fun runEpoch (order : int vector) : real =
        let
          val lossAcc = ref 0.0
          fun computeTau (hingeL : real, xNormSq : real) : real =
            let
              val effNorm = xNormSq + (if fitIntercept then 1.0 else 0.0)
            in
              if isSquared then hingeL / (effNorm + 0.5 / c)
              else if effNorm <= 0.0 then 0.0
              else Real.min (c, hingeL / effNorm)
            end
        in
          case d of
            MlMatrix.Dense x =>
              let
                val xv = Tensor.toRealVector (Tensor.contiguous x)
                fun rLp idx =
                  if idx >= n then ()
                  else
                    let
                      val r = Vector.sub (order, idx)
                      val rBase = r * p
                      val yi = Vector.sub (yIdx, r)
                      fun xSq (j, acc) =
                        if j >= p then acc
                        else
                          let val v = RealVector.sub (xv, rBase + j)
                          in xSq (j + 1, acc + v * v) end
                      val xNormSq = xSq (0, 0.0)
                      fun mLp m =
                        if m >= nMod then ()
                        else
                          let
                            val tc = if isBinary then 1 else m
                            val ypm = if yi = tc then 1.0 else ~1.0
                            val wBase = m * p
                            fun dot (j, acc) =
                              if j >= p then acc
                              else dot (j + 1, acc + RealVector.sub (xv, rBase + j) * RealArray.sub (wArr, wBase + j))
                            val z = dot (0, 0.0) + RealArray.sub (bArr, m)
                            val hinge = Real.max (0.0, 1.0 - ypm * z)
                          in
                            lossAcc := !lossAcc + hinge;
                            if hinge > 0.0 then
                              let
                                val tau = computeTau (hinge, xNormSq)
                                val sc = tau * ypm
                                fun upd j =
                                  if j >= p then ()
                                  else
                                    (RealArray.update (wArr, wBase + j,
                                       RealArray.sub (wArr, wBase + j) + sc * RealVector.sub (xv, rBase + j));
                                     upd (j + 1))
                              in
                                upd 0;
                                if fitIntercept then RealArray.update (bArr, m, RealArray.sub (bArr, m) + sc) else ()
                              end
                            else ();
                            mLp (m + 1)
                          end
                    in
                      mLp 0;
                      rLp (idx + 1)
                    end
              in
                rLp 0;
                !lossAcc / Real.fromInt (n * nMod)
              end
          | MlMatrix.Sparse a0 =>
              let
                val a = SparseMat.toCsr a0
                val rp = SparseMat.rowPtr a
                val ci = SparseMat.colIdx a
                val vs = SparseMat.valuesReal a
                fun rLp idx =
                  if idx >= n then ()
                  else
                    let
                      val r = Vector.sub (order, idx)
                      val rs = Vector.sub (rp, r)
                      val re = Vector.sub (rp, r + 1)
                      val yi = Vector.sub (yIdx, r)
                      fun xSq (kIdx, acc) =
                        if kIdx >= re then acc
                        else
                          let val v = RealVector.sub (vs, kIdx)
                          in xSq (kIdx + 1, acc + v * v) end
                      val xNormSq = xSq (rs, 0.0)
                      fun mLp m =
                        if m >= nMod then ()
                        else
                          let
                            val tc = if isBinary then 1 else m
                            val ypm = if yi = tc then 1.0 else ~1.0
                            val wBase = m * p
                            fun dotSp (kIdx, acc) =
                              if kIdx >= re then acc
                              else dotSp (kIdx + 1, acc + RealVector.sub (vs, kIdx) * RealArray.sub (wArr, wBase + Vector.sub (ci, kIdx)))
                            val z = dotSp (rs, 0.0) + RealArray.sub (bArr, m)
                            val hinge = Real.max (0.0, 1.0 - ypm * z)
                          in
                            lossAcc := !lossAcc + hinge;
                            if hinge > 0.0 then
                              let
                                val tau = computeTau (hinge, xNormSq)
                                val sc = tau * ypm
                                fun updSp kIdx =
                                  if kIdx >= re then ()
                                  else
                                    let val cIdx = Vector.sub (ci, kIdx)
                                    in
                                      RealArray.update (wArr, wBase + cIdx,
                                        RealArray.sub (wArr, wBase + cIdx) + sc * RealVector.sub (vs, kIdx));
                                      updSp (kIdx + 1)
                                    end
                              in
                                updSp rs;
                                if fitIntercept then RealArray.update (bArr, m, RealArray.sub (bArr, m) + sc) else ()
                              end
                            else ();
                            mLp (m + 1)
                          end
                    in
                      mLp 0;
                      rLp (idx + 1)
                    end
              in
                rLp 0;
                !lossAcc / Real.fromInt (n * nMod)
              end
        end

      fun epLoop (ep : int, g : Random.gen, bestL : real, noImp : int) =
        if ep >= maxIter then ()
        else
          let
            val (order, g') = permuteIndices (n, g)
            val l = runEpoch order
            val imp = l < bestL - tol
            val nextBest = if imp then l else bestL
            val nextNo = if imp then 0 else noImp + 1
          in
            if nextNo >= 5 then ()
            else epLoop (ep + 1, g', nextBest, nextNo)
          end
      val () = epLoop (0, Random.fromSeed seed, Real.posInf, 0)
    in
      {
        classes = classes,
        coef = Tensor.fromRealVector ([nMod, p], RealArray.vector wArr),
        intercept = Tensor.fromRealVector ([nMod], RealArray.vector bArr),
        nFeatures = p,
        isBinary = isBinary
      }
    end

  fun predictPassiveAggressive (m : passive_aggressive_model) (d : MlMatrix.design) : Tensor.i64 =
    let
      val (n, p) = validateDesign d
      val () = checkPredictFeatures (#nFeatures m, p)
      val cv = Tensor.toVector (#classes m)
      val scores = linearScoresDesign (d, #coef m, #intercept m)
    in
      if #isBinary m then
        let
          val zRv = Tensor.toRealVector (Tensor.contiguous scores)
          val c0 = Vector.sub (cv, 0)
          val c1 = Vector.sub (cv, 1)
        in
          Tensor.fromVector TensorDtype.i64 ([n], Vector.tabulate (n, fn i =>
            if RealVector.sub (zRv, i) >= 0.0 then c1 else c0))
        end
      else
        let
          val idx = Tensor.argmax {axis = SOME 1, keepdims = false} scores
          val iv = Tensor.toVector idx
        in
          Tensor.fromVector TensorDtype.i64 ([n], Vector.tabulate (n, fn i =>
            Vector.sub (cv, Int64.toInt (Vector.sub (iv, i)))))
        end
    end

  (* ---- Linear & Quadratic Discriminant Analysis (LDA / QDA) ---- *)

  fun fitLda {solver, nComponents, tol} (x : Tensor.f64, y : Tensor.i64) : lda_model =
    let
      val () = checkNonNegReal ("tol", tol)
      val () =
        case solver of
          LdaSvd => ()
        | LdaLsqr NONE => ()
        | LdaLsqr (SOME s) =>
            if Real.isFinite s andalso s >= 0.0 andalso s <= 1.0 then ()
            else MlError.fail (MlError.InvalidConfig, "LDA shrinkage must be in [0, 1]")
      val (n, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val () = checkMatrixBytes (p, p, "fitLda")
      val {classes, counts} = MlMatrix.validateLabels (n, y)
      val k = Tensor.size classes
      val () =
        if k < 2 then MlError.fail (MlError.InvalidLabel, "LDA requires at least 2 classes")
        else ()
      val maxComp = Int.min (k - 1, p)
      val nComp =
        case nComponents of
          NONE => maxComp
        | SOME nc =>
            if nc < 1 orelse nc > maxComp then
              MlError.fail (MlError.InvalidConfig,
                "nComponents must be in [1, min(nClasses - 1, nFeatures)]")
            else nc
      val cv = Tensor.toVector classes
      val cntVec = Tensor.toVector counts
      val yIdx = mapLabelsToIndices (cv, y)
      val xv = Tensor.toRealVector (Tensor.contiguous x)
      val priors = RealVector.tabulate (k, fn c =>
        Real.fromInt (Int64.toInt (Vector.sub (cntVec, c))) / Real.fromInt n)
      val meansArr = RealArray.array (k * p, 0.0)
      val () =
        let
          fun rowLp i =
            if i >= n then ()
            else
              let
                val c = Vector.sub (yIdx, i)
                val xBase = i * p
                val mBase = c * p
                fun colLp j =
                  if j >= p then ()
                  else
                    (RealArray.update (meansArr, mBase + j,
                       RealArray.sub (meansArr, mBase + j) + RealVector.sub (xv, xBase + j));
                     colLp (j + 1))
              in
                colLp 0;
                rowLp (i + 1)
              end
          fun divLp c =
            if c >= k then ()
            else
              let
                val cnt = Real.fromInt (Int64.toInt (Vector.sub (cntVec, c)))
                val mBase = c * p
                fun colLp j =
                  if j >= p then ()
                  else (RealArray.update (meansArr, mBase + j, RealArray.sub (meansArr, mBase + j) / cnt); colLp (j + 1))
              in
                colLp 0;
                divLp (c + 1)
              end
        in
          rowLp 0;
          divLp 0
        end
      val meansT = Tensor.fromRealVector ([k, p], RealArray.vector meansArr) (* [K, p] *)
      val xMeanArr = RealArray.array (p, 0.0)
      val () =
        let
          fun colLp j =
            if j >= p then ()
            else
              let
                fun cLp (c, acc) =
                  if c >= k then acc
                  else cLp (c + 1, acc + RealVector.sub (priors, c) * RealArray.sub (meansArr, c * p + j))
              in
                RealArray.update (xMeanArr, j, cLp (0, 0.0));
                colLp (j + 1)
              end
        in colLp 0 end
      val xMeanT = Tensor.fromRealVector ([1, p], RealArray.vector xMeanArr)
      (* Centered residuals Xw = X - mu_{y_i} *)
      val xwArr = RealArray.array (n * p, 0.0)
      val () =
        let
          fun rowLp i =
            if i >= n then ()
            else
              let
                val c = Vector.sub (yIdx, i)
                val base = i * p
                val mBase = c * p
                fun colLp j =
                  if j >= p then ()
                  else
                    (RealArray.update (xwArr, base + j,
                       RealVector.sub (xv, base + j) - RealArray.sub (meansArr, mBase + j));
                     colLp (j + 1))
              in
                colLp 0;
                rowLp (i + 1)
              end
        in rowLp 0 end
      val xwT = Tensor.fromRealVector ([n, p], RealArray.vector xwArr)
      val meansCentered = Tensor.sub (meansT, xMeanT) (* [K, p] *)
      val sqrtPriors = Tensor.fromRealVector ([k, 1], RealVector.tabulate (k, fn c => Math.sqrt (RealVector.sub (priors, c))))
      val weightedMeans = Tensor.mul (meansCentered, sqrtPriors) (* [K, p] *)
    in
      case solver of
        LdaSvd =>
          let
            val df = Real.fromInt (Int.max (1, n - k))
            val stdScale = Math.sqrt (1.0 / df)
            val {s = sw, vh = vhw, ...} = Lapack.svd {mode = Lapack.SvdReduced, algo = Lapack.SvdBidiagQr} xwT
            val mSw = Tensor.size sw
            val swRv = Tensor.toRealVector (Tensor.contiguous sw)
            val r =
              let
                fun cnt (j, acc) =
                  if j >= mSw then acc
                  else
                    let val sv = RealVector.sub (swRv, j) * stdScale
                    in if sv > tol then cnt (j + 1, acc + 1) else cnt (j + 1, acc) end
              in cnt (0, 0) end
            val () =
              if r = 0 then
                MlError.fail (MlError.SingularCovariance, "within-class scatter has zero rank")
              else ()
            val activeIdxRev = ref ([] : int list)
            val () =
              let
                fun lp j =
                  if j >= mSw then ()
                  else
                    (if RealVector.sub (swRv, j) * stdScale > tol then activeIdxRev := j :: !activeIdxRev else ();
                     lp (j + 1))
              in lp 0 end
            val activeIdx = Vector.fromList (List.rev (!activeIdxRev))
            val vhwRv = Tensor.toRealVector (Tensor.contiguous vhw) (* [mSw, p] *)
            (* scalings_w: [p, r] where col m is vhw[idx[m], :] / (sv * stdScale) *)
            val swArr = RealArray.array (p * r, 0.0)
            val () =
              let
                fun mLp m =
                  if m >= r then ()
                  else
                    let
                      val j = Vector.sub (activeIdx, m)
                      val invStd = 1.0 / (RealVector.sub (swRv, j) * stdScale)
                      fun colLp col =
                        if col >= p then ()
                        else
                          (RealArray.update (swArr, col * r + m, RealVector.sub (vhwRv, j * p + col) * invStd);
                           colLp (col + 1))
                    in
                      colLp 0;
                      mLp (m + 1)
                    end
              in mLp 0 end
            val scalingsW = Tensor.fromRealVector ([p, r], RealArray.vector swArr)
            val mStar = Blas.matmul (weightedMeans, scalingsW) (* [K, r] *)
            val {s = sb, vh = vhb, ...} = Lapack.svd {mode = Lapack.SvdReduced, algo = Lapack.SvdBidiagQr} mStar
            val _ = sb
            (* scalingsFull = scalingsW @ vhb^T : [p, min(K, r)] *)
            val scalingsFull = Blas.gemm {
              transA = Blas.NoTrans,
              transB = Blas.Trans,
              alpha = 1.0,
              a = scalingsW,
              b = vhb,
              beta = 0.0,
              c = NONE
            }
            val nOutCols = Tensor.dim (scalingsFull, 1)
            val nCompEff = Int.min (nComp, nOutCols)
            val scalingsProj = Tensor.slice (scalingsFull, [Tensor.All, Tensor.Range {start = SOME 0, stop = SOME nCompEff, step = NONE}])
            (* Linear classifier in whitened space using scalingsW:
               score_k(x) = -0.5 ||(x - mu_k) scalingsW||^2 + ln pi_k
                          = x (scalingsW scalingsW^T mu_k) - 0.5 mu_k^T (scalingsW scalingsW^T) mu_k + ln pi_k *)
            val precision = Blas.gemm {
              transA = Blas.NoTrans,
              transB = Blas.Trans,
              alpha = 1.0,
              a = scalingsW,
              b = scalingsW,
              beta = 0.0,
              c = NONE
            } (* [p, p] *)
            val coefT = Blas.gemm {
              transA = Blas.NoTrans,
              transB = Blas.NoTrans,
              alpha = 1.0,
              a = meansT,
              b = precision,
              beta = 0.0,
              c = NONE
            } (* [K, p] *)
            val coefRv = Tensor.toRealVector (Tensor.contiguous coefT)
            val interceptT = Tensor.fromRealVector ([k], RealVector.tabulate (k, fn c =>
              let
                val base = c * p
                fun dotMC (j, acc) =
                  if j >= p then acc
                  else dotMC (j + 1, acc + RealArray.sub (meansArr, base + j) * RealVector.sub (coefRv, base + j))
              in
                ~0.5 * dotMC (0, 0.0) + Math.ln (RealVector.sub (priors, c))
              end))
          in
            {
              classes = classes,
              coef = coefT,
              intercept = interceptT,
              xMean = Tensor.reshape (xMeanT, [p]),
              scalings = Tensor.contiguous scalingsProj,
              nComponents = nCompEff,
              nFeatures = p
            }
          end
      | LdaLsqr shrinkOpt =>
          let
            val invN = 1.0 / Real.fromInt n
            val covEmp = Blas.gemm {
              transA = Blas.Trans,
              transB = Blas.NoTrans,
              alpha = invN,
              a = xwT,
              b = xwT,
              beta = 0.0,
              c = NONE
            } (* [p, p] *)
            val covRv = Tensor.toRealVector (Tensor.contiguous covEmp)
            val traceS =
              let
                fun lp (j, acc) =
                  if j >= p then acc else lp (j + 1, acc + RealVector.sub (covRv, j * p + j))
              in lp (0, 0.0) end
            val () =
              if traceS <= 0.0 then
                MlError.fail (MlError.SingularCovariance, "within-class scatter has zero variance")
              else ()
            val muTr = traceS / Real.fromInt p
            val shrink =
              case shrinkOpt of
                SOME s => s
              | NONE =>
                  (* Ledoit-Wolf (2004) analytical optimal shrinkage *)
                  let
                    val xwRv = Tensor.toRealVector (Tensor.contiguous xwT)
                    val sNormSq = rvDot (covRv, covRv)
                    val sumX4 =
                      let
                        fun rLp (i, acc) =
                          if i >= n then acc
                          else
                            let
                              val base = i * p
                              fun n2 (j, s2) =
                                if j >= p then s2
                                else
                                  let val v = RealVector.sub (xwRv, base + j)
                                  in n2 (j + 1, s2 + v * v) end
                              val rowSq = n2 (0, 0.0)
                            in
                              rLp (i + 1, acc + rowSq * rowSq)
                            end
                      in rLp (0, 0.0) end
                    val phi = (sumX4 * invN * invN) - (sNormSq * invN)
                    val gamma =
                      let
                        fun lp (idx, acc) =
                          if idx >= p * p then acc
                          else
                            let
                              val r = idx div p
                              val c = idx mod p
                              val target = if r = c then muTr else 0.0
                              val d = RealVector.sub (covRv, idx) - target
                            in
                              lp (idx + 1, acc + d * d)
                            end
                      in lp (0, 0.0) end
                  in
                    if gamma <= 1.0e~30 then 0.0
                    else Real.max (0.0, Real.min (1.0, phi / gamma))
                  end
            val covShrunk = Tensor.add (
              Tensor.mul (covEmp, Tensor.scalar TensorDtype.f64 (1.0 - shrink)),
              Tensor.mul (Tensor.identity TensorDtype.f64 p, Tensor.scalar TensorDtype.f64 (shrink * muTr)))
            (* Solve covShrunk * W^T = meansT^T via Cholesky or lstsq *)
            val meansTT = Tensor.transpose2d meansT
            val wTT =
              (let val ch = Lapack.cholesky {uplo = Lapack.Lower} covShrunk
               in Lapack.choleskySolve {uplo = Lapack.Lower} (ch, meansTT) end)
              handle TensorError.TensorError _ =>
                #solution (Lapack.lstsq {rcond = NONE} (covShrunk, meansTT))
            val coefT = Tensor.contiguous (Tensor.transpose2d wTT)
            val coefRv = Tensor.toRealVector coefT
            val interceptT = Tensor.fromRealVector ([k], RealVector.tabulate (k, fn c =>
              let
                val base = c * p
                fun dotMC (j, acc) =
                  if j >= p then acc
                  else dotMC (j + 1, acc + RealArray.sub (meansArr, base + j) * RealVector.sub (coefRv, base + j))
              in
                ~0.5 * dotMC (0, 0.0) + Math.ln (RealVector.sub (priors, c))
              end))
            (* Projection scalings via whitened between-class SVD *)
            val {values = evVals, vectors = evVecs} = Lapack.eigh {uplo = Lapack.Lower} covShrunk
            val evRv = Tensor.toRealVector (Tensor.contiguous evVals)
            val evVecsRv = Tensor.toRealVector (Tensor.contiguous evVecs)
            val swInvHalf = Tensor.fromRealVector ([p, p], RealVector.tabulate (p * p, fn idx =>
              let
                val c = idx mod p
                val ev = RealVector.sub (evRv, c)
                val invS = if ev > 1.0e~12 then 1.0 / Math.sqrt ev else 0.0
              in
                RealVector.sub (evVecsRv, idx) * invS
              end))
            val mStar = Blas.matmul (weightedMeans, swInvHalf)
            val {vh = vhb, ...} = Lapack.svd {mode = Lapack.SvdReduced, algo = Lapack.SvdBidiagQr} mStar
            val scalingsFull = Blas.gemm {
              transA = Blas.NoTrans,
              transB = Blas.Trans,
              alpha = 1.0,
              a = swInvHalf,
              b = vhb,
              beta = 0.0,
              c = NONE
            }
            val nCompEff = Int.min (nComp, Tensor.dim (scalingsFull, 1))
            val scalingsProj = Tensor.slice (scalingsFull, [Tensor.All, Tensor.Range {start = SOME 0, stop = SOME nCompEff, step = NONE}])
          in
            {
              classes = classes,
              coef = coefT,
              intercept = interceptT,
              xMean = Tensor.reshape (xMeanT, [p]),
              scalings = Tensor.contiguous scalingsProj,
              nComponents = nCompEff,
              nFeatures = p
            }
          end
    end

  fun predictProbaLda (m : lda_model) (x : Tensor.f64) : Tensor.f64 =
    let
      val (_, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val () = checkPredictFeatures (#nFeatures m, p)
      val scores = linearScoresDesign (MlMatrix.Dense x, #coef m, #intercept m)
    in
      Tensor.softmax {axis = 1} scores
    end

  fun predictLda (m : lda_model) (x : Tensor.f64) : Tensor.i64 =
    let
      val (n, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val () = checkPredictFeatures (#nFeatures m, p)
      val scores = linearScoresDesign (MlMatrix.Dense x, #coef m, #intercept m)
      val idx = Tensor.argmax {axis = SOME 1, keepdims = false} scores
      val iv = Tensor.toVector idx
      val cv = Tensor.toVector (#classes m)
    in
      Tensor.fromVector TensorDtype.i64 ([n], Vector.tabulate (n, fn i =>
        Vector.sub (cv, Int64.toInt (Vector.sub (iv, i)))))
    end

  fun transformLda (m : lda_model) (x : Tensor.f64) : Tensor.f64 =
    let
      val (_, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val () = checkPredictFeatures (#nFeatures m, p)
      val xc = Tensor.sub (Tensor.contiguous x, Tensor.reshape (#xMean m, [1, p]))
    in
      Blas.matmul (xc, #scalings m)
    end

  fun fitQda {regParam, tol} (x : Tensor.f64, y : Tensor.i64) : qda_model =
    let
      val () =
        if Real.isFinite regParam andalso regParam >= 0.0 andalso regParam <= 1.0 then ()
        else MlError.fail (MlError.InvalidConfig, "regParam must be in [0, 1]")
      val () = checkNonNegReal ("tol", tol)
      val (n, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val () = checkMatrixBytes (p, p, "fitQda")
      val {classes, counts} = MlMatrix.validateLabels (n, y)
      val k = Tensor.size classes
      val () = checkMatrixBytes (k, p * p, "fitQda")
      val () =
        if k < 2 then MlError.fail (MlError.InvalidLabel, "QDA requires at least 2 classes")
        else ()
      val cv = Tensor.toVector classes
      val cntVec = Tensor.toVector counts
      val yIdx = mapLabelsToIndices (cv, y)
      val xv = Tensor.toRealVector (Tensor.contiguous x)
      val statsVec = Vector.tabulate (k, fn c =>
        let
          val nk = Int64.toInt (Vector.sub (cntVec, c))
          val () =
            if nk < 2 andalso Real.== (regParam, 0.0) then
              MlError.fail (MlError.SingularCovariance, "QDA class has fewer than 2 samples with regParam = 0")
            else ()
          val rowsRev = ref ([] : int list)
          val () =
            let
              fun lp i =
                if i >= n then ()
                else (if Vector.sub (yIdx, i) = c then rowsRev := i :: !rowsRev else (); lp (i + 1))
            in lp 0 end
          val rows = Vector.fromList (List.rev (!rowsRev))
          val meanArr = RealArray.array (p, 0.0)
          val () =
            let
              fun rLp r =
                if r >= nk then ()
                else
                  let
                    val base = Vector.sub (rows, r) * p
                    fun cLp j =
                      if j >= p then ()
                      else (RealArray.update (meanArr, j, RealArray.sub (meanArr, j) + RealVector.sub (xv, base + j)); cLp (j + 1))
                  in cLp 0; rLp (r + 1) end
              fun dLp j =
                if j >= p then ()
                else (RealArray.update (meanArr, j, RealArray.sub (meanArr, j) / Real.fromInt nk); dLp (j + 1))
            in rLp 0; dLp 0 end
          val meanRv = RealArray.vector meanArr
          val xcMat = Tensor.tabulate TensorDtype.f64 ([nk, p], fn [r, j] =>
            RealVector.sub (xv, Vector.sub (rows, r) * p + j) - RealVector.sub (meanRv, j)
            | _ => 0.0)
          val denom = if nk > 1 then Real.fromInt (nk - 1) else 1.0
          val covEmp = Blas.gemm {
            transA = Blas.Trans,
            transB = Blas.NoTrans,
            alpha = 1.0 / denom,
            a = xcMat,
            b = xcMat,
            beta = 0.0,
            c = NONE
          }
          val covReg = Tensor.add (
            Tensor.mul (covEmp, Tensor.scalar TensorDtype.f64 (1.0 - regParam)),
            Tensor.mul (Tensor.identity TensorDtype.f64 p, Tensor.scalar TensorDtype.f64 regParam))
          val {values = evals, vectors = evecs} = Lapack.eigh {uplo = Lapack.Lower} covReg
          val evRv = Tensor.toRealVector (Tensor.contiguous evals)
          val vecRv = Tensor.toRealVector (Tensor.contiguous evecs)
          val logDetRef = ref 0.0
          val invSqrtArr = RealArray.array (p * p, 0.0)
          val () =
            let
              fun colLp j =
                if j >= p then ()
                else
                  let val lam = RealVector.sub (evRv, j)
                  in
                    if lam <= tol * tol then
                      if Real.== (regParam, 0.0) then
                        MlError.fail (MlError.SingularCovariance, "QDA class covariance is rank-deficient")
                      else
                        let val sLam = Real.max (lam, 1.0e~12)
                            val invS = 1.0 / Math.sqrt sLam
                            fun rLp r =
                              if r >= p then ()
                              else
                                (RealArray.update (invSqrtArr, r * p + j, RealVector.sub (vecRv, r * p + j) * invS);
                                 rLp (r + 1))
                        in
                          logDetRef := !logDetRef + Math.ln sLam;
                          rLp 0;
                          colLp (j + 1)
                        end
                    else
                      let
                        val invS = 1.0 / Math.sqrt lam
                        fun rLp r =
                          if r >= p then ()
                          else
                            (RealArray.update (invSqrtArr, r * p + j, RealVector.sub (vecRv, r * p + j) * invS);
                             rLp (r + 1))
                      in
                        logDetRef := !logDetRef + Math.ln lam;
                        rLp 0;
                        colLp (j + 1)
                      end
                  end
            in colLp 0 end
        in
          {
            mean = meanRv,
            invSqrt = Tensor.fromRealVector ([p, p], RealArray.vector invSqrtArr),
            logDet = !logDetRef,
            logPrior = Math.ln (Real.fromInt nk / Real.fromInt n)
          }
        end)
    in
      {classes = classes, stats = statsVec, nFeatures = p}
    end

  fun qdaScores (m : qda_model) (x : Tensor.f64) : Tensor.f64 =
    let
      val (n, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val () = checkPredictFeatures (#nFeatures m, p)
      val k = Vector.length (#stats m)
      val xc = Tensor.contiguous x
      val out = RealArray.array (n * k, 0.0)
      fun classLp c =
        if c >= k then ()
        else
          let
            val st = Vector.sub (#stats m, c)
            val meanT = Tensor.fromRealVector ([1, p], #mean st)
            val diff = Tensor.sub (xc, meanT)
            val whitened = Blas.matmul (diff, #invSqrt st) (* [n, p] *)
            val wRv = Tensor.toRealVector (Tensor.contiguous whitened)
            val cnst = ~0.5 * (#logDet st) + #logPrior st
            fun rLp i =
              if i >= n then ()
              else
                let
                  val base = i * p
                  fun sqLp (j, acc) =
                    if j >= p then acc
                    else let val v = RealVector.sub (wRv, base + j) in sqLp (j + 1, acc + v * v) end
                in
                  RealArray.update (out, i * k + c, cnst - 0.5 * sqLp (0, 0.0));
                  rLp (i + 1)
                end
          in
            rLp 0;
            classLp (c + 1)
          end
      val () = classLp 0
    in
      Tensor.fromRealVector ([n, k], RealArray.vector out)
    end

  fun predictProbaQda (m : qda_model) (x : Tensor.f64) : Tensor.f64 =
    Tensor.softmax {axis = 1} (qdaScores m x)

  fun predictQda (m : qda_model) (x : Tensor.f64) : Tensor.i64 =
    let
      val scores = qdaScores m x
      val n = Tensor.dim (scores, 0)
      val idx = Tensor.argmax {axis = SOME 1, keepdims = false} scores
      val iv = Tensor.toVector idx
      val cv = Tensor.toVector (#classes m)
    in
      Tensor.fromVector TensorDtype.i64 ([n], Vector.tabulate (n, fn i =>
        Vector.sub (cv, Int64.toInt (Vector.sub (iv, i)))))
    end

  (* ---- Naive Bayes Classifiers ---- *)

  fun partialFitGaussianNb {varSmoothing}
                           (modelOpt : nb_model option)
                           {x, y, classes = classesOpt} : nb_model =
    let
      val () = checkNonNegReal ("varSmoothing", varSmoothing)
      val (n, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val {classes = yClasses, ...} = MlMatrix.validateLabels (n, y)
      val (classes, prevCounts, prevMeans, prevRawVar) =
        case modelOpt of
          NONE =>
            let
              val cls =
                case classesOpt of
                  SOME c => (ignore (checkUniqueClasses c); Tensor.copy c)
                | NONE => yClasses
              val k = Tensor.size cls
            in
              (cls,
               RealVector.tabulate (k, fn _ => 0.0),
               RealArray.array (k * p, 0.0),
               RealArray.array (k * p, 0.0))
            end
        | SOME prev =>
            let
              val () =
                case #kind prev of
                  NbGaussian => ()
                | _ => MlError.fail (MlError.InvalidInput, "expected GaussianNb model for partialFitGaussianNb")
              val () = checkPredictFeatures (#nFeatures prev, p)
              val k = Tensor.size (#classes prev)
              val mRv = Tensor.toRealVector (Tensor.contiguous (#featureStats prev))
              val vRv = #rawVar prev
            in
              (#classes prev,
               #classCounts prev,
               RealArray.tabulate (k * p, fn i => RealVector.sub (mRv, i)),
               RealArray.tabulate (k * p, fn i => RealVector.sub (vRv, i)))
            end
      val cv = Tensor.toVector classes
      val k = Vector.length cv
      val yIdx = mapLabelsToIndices (cv, y)
      val xv = Tensor.toRealVector (Tensor.contiguous x)
      val newCounts = RealArray.tabulate (k, fn c => RealVector.sub (prevCounts, c))
      (* Per-batch class counts, means, and variances via Chan's parallel update *)
      val bCounts = RealArray.array (k, 0.0)
      val bMeans = RealArray.array (k * p, 0.0)
      val bM2 = RealArray.array (k * p, 0.0)
      val () =
        let
          fun rLp i =
            if i >= n then ()
            else
              let
                val c = Vector.sub (yIdx, i)
                val cntOld = RealArray.sub (bCounts, c)
                val cntNew = cntOld + 1.0
                val xBase = i * p
                val cBase = c * p
                fun colLp j =
                  if j >= p then ()
                  else
                    let
                      val xj = RealVector.sub (xv, xBase + j)
                      val mOld = RealArray.sub (bMeans, cBase + j)
                      val delta = xj - mOld
                      val mNew = mOld + delta / cntNew
                      val delta2 = xj - mNew
                    in
                      RealArray.update (bMeans, cBase + j, mNew);
                      RealArray.update (bM2, cBase + j, RealArray.sub (bM2, cBase + j) + delta * delta2);
                      colLp (j + 1)
                    end
              in
                RealArray.update (bCounts, c, cntNew);
                colLp 0;
                rLp (i + 1)
              end
        in rLp 0 end
      val () =
        let
          fun cLp c =
            if c >= k then ()
            else
              let
                val nB = RealArray.sub (bCounts, c)
                val nA = RealArray.sub (newCounts, c)
              in
                if nB <= 0.0 then cLp (c + 1)
                else
                  let
                    val nTot = nA + nB
                    val cBase = c * p
                    fun colLp j =
                      if j >= p then ()
                      else
                        let
                          val idx = cBase + j
                          val muA = RealArray.sub (prevMeans, idx)
                          val muB = RealArray.sub (bMeans, idx)
                          val varA = RealArray.sub (prevRawVar, idx)
                          val ssdA = varA * nA
                          val ssdB = RealArray.sub (bM2, idx)
                          val d = muB - muA
                          val ssdNew = ssdA + ssdB + d * d * (nA * nB / nTot)
                          val muNew = (nA * muA + nB * muB) / nTot
                        in
                          RealArray.update (prevMeans, idx, muNew);
                          RealArray.update (prevRawVar, idx, ssdNew / nTot);
                          colLp (j + 1)
                        end
                  in
                    RealArray.update (newCounts, c, nTot);
                    colLp 0;
                    cLp (c + 1)
                  end
              end
        in cLp 0 end
      val maxVar =
        let
          fun lp (i, mx) =
            if i >= k * p then mx
            else lp (i + 1, Real.max (mx, RealArray.sub (prevRawVar, i)))
        in lp (0, 0.0) end
      val eps = varSmoothing * (if maxVar > 0.0 then maxVar else 1.0)
      val effVar = RealVector.tabulate (k * p, fn i => Real.max (1.0e~30, RealArray.sub (prevRawVar, i) + eps))
      val totN =
        let
          fun lp (c, acc) = if c >= k then acc else lp (c + 1, acc + RealArray.sub (newCounts, c))
        in lp (0, 0.0) end
      val logPriors = RealVector.tabulate (k, fn c =>
        let val cnt = RealArray.sub (newCounts, c)
        in if cnt <= 0.0 then ~1.0e9 else Math.ln (cnt / totN) end)
    in
      {
        kind = NbGaussian,
        classes = classes,
        logPriors = Tensor.fromRealVector ([k], logPriors),
        featureStats = Tensor.fromRealVector ([k, p], RealArray.vector prevMeans),
        extra = SOME (Tensor.fromRealVector ([k, p], effVar)),
        binarize = NONE,
        nFeatures = p,
        classCounts = RealArray.vector newCounts,
        rawVar = RealArray.vector prevRawVar,
        normComplement = false
      }
    end

  fun fitGaussianNb cfg (x, y) =
    partialFitGaussianNb cfg NONE {x = x, y = y, classes = NONE}

  fun accumulateClassFeatureSums (d : MlMatrix.design, n : int, p : int, yIdx : int vector, k : int,
                                  requireNonNeg : bool, binarizeOpt : real option)
                                 : RealArray.array * RealArray.array =
    (* Returns (classFeatureSums [k*p], classRowCounts [k]) *)
    let
      val counts = RealArray.array (k, 0.0)
      val sums = RealArray.array (k * p, 0.0)
      fun countRows () =
        let
          fun lp i =
            if i >= n then ()
            else
              let val c = Vector.sub (yIdx, i)
              in RealArray.update (counts, c, RealArray.sub (counts, c) + 1.0); lp (i + 1) end
        in lp 0 end
      val () = countRows ()
    in
      case d of
        MlMatrix.Dense x =>
          let
            val xv = Tensor.toRealVector (Tensor.contiguous x)
            fun rLp i =
              if i >= n then ()
              else
                let
                  val c = Vector.sub (yIdx, i)
                  val xBase = i * p
                  val cBase = c * p
                  fun cLp j =
                    if j >= p then ()
                    else
                      let
                        val raw = RealVector.sub (xv, xBase + j)
                        val v =
                          case binarizeOpt of
                            SOME thr => if raw > thr then 1.0 else 0.0
                          | NONE =>
                              (if requireNonNeg andalso raw < 0.0 then
                                 MlError.fail (MlError.InvalidInput, "negative feature value in Multinomial/Complement NB")
                               else raw)
                      in
                        RealArray.update (sums, cBase + j, RealArray.sub (sums, cBase + j) + v);
                        cLp (j + 1)
                      end
                in
                  cLp 0;
                  rLp (i + 1)
                end
          in
            rLp 0;
            (sums, counts)
          end
      | MlMatrix.Sparse a0 =>
          let
            val a = SparseMat.toCsr a0
            val rp = SparseMat.rowPtr a
            val ci = SparseMat.colIdx a
            val vs = SparseMat.valuesReal a
            val implicitOnes =
              case binarizeOpt of
                SOME thr => 0.0 > thr
              | NONE => false
            val () =
              if implicitOnes then
                let
                  fun cLp c =
                    if c >= k then ()
                    else
                      let
                        val cnt = RealArray.sub (counts, c)
                        val base = c * p
                        fun jLp j =
                          if j >= p then ()
                          else (RealArray.update (sums, base + j, cnt); jLp (j + 1))
                      in
                        jLp 0;
                        cLp (c + 1)
                      end
                in cLp 0 end
              else ()
            fun rLp i =
              if i >= n then ()
              else
                let
                  val c = Vector.sub (yIdx, i)
                  val cBase = c * p
                  val rs = Vector.sub (rp, i)
                  val re = Vector.sub (rp, i + 1)
                  fun kLp kIdx =
                    if kIdx >= re then ()
                    else
                      let
                        val col = Vector.sub (ci, kIdx)
                        val raw = RealVector.sub (vs, kIdx)
                      in
                        case binarizeOpt of
                          SOME thr =>
                            let
                              val v = if raw > thr then 1.0 else 0.0
                              val delta = if implicitOnes then v - 1.0 else v
                            in
                              RealArray.update (sums, cBase + col, RealArray.sub (sums, cBase + col) + delta);
                              kLp (kIdx + 1)
                            end
                        | NONE =>
                            (if requireNonNeg andalso raw < 0.0 then
                               MlError.fail (MlError.InvalidInput, "negative feature value in Multinomial/Complement NB")
                             else
                               RealArray.update (sums, cBase + col, RealArray.sub (sums, cBase + col) + raw);
                             kLp (kIdx + 1))
                      end
                in
                  kLp rs;
                  rLp (i + 1)
                end
          in
            rLp 0;
            (sums, counts)
          end
    end

  fun makeLogPriors (counts : RealArray.array, k : int, n : int, fitPrior : bool) : Tensor.f64 =
    if fitPrior then
      let val fnN = Real.fromInt n
      in
        Tensor.fromRealVector ([k], RealVector.tabulate (k, fn c =>
          Math.ln (RealArray.sub (counts, c) / fnN)))
      end
    else
      let val lp = ~ (Math.ln (Real.fromInt k))
      in Tensor.full TensorDtype.f64 ([k], lp) end

  fun fitMultinomialNb {alpha, fitPrior} (d : MlMatrix.design, y : Tensor.i64) : nb_model =
    let
      val () = checkNonNegReal ("alpha", alpha)
      val (n, p) = validateDesign d
      val {classes, ...} = MlMatrix.validateLabels (n, y)
      val k = Tensor.size classes
      val cv = Tensor.toVector classes
      val yIdx = mapLabelsToIndices (cv, y)
      val (sums, counts) = accumulateClassFeatureSums (d, n, p, yIdx, k, true, NONE)
      val logProbArr = RealArray.array (k * p, 0.0)
      val () =
        let
          fun cLp c =
            if c >= k then ()
            else
              let
                val base = c * p
                fun sumRow (j, acc) =
                  if j >= p then acc else sumRow (j + 1, acc + RealArray.sub (sums, base + j))
                val denom = sumRow (0, 0.0) + Real.fromInt p * alpha
                val logDenom = if denom > 0.0 then Math.ln denom else 0.0
                fun colLp j =
                  if j >= p then ()
                  else
                    let
                      val num = RealArray.sub (sums, base + j) + alpha
                      val lp = if num > 0.0 then Math.ln num - logDenom else ~1.0e9
                    in
                      RealArray.update (logProbArr, base + j, lp);
                      colLp (j + 1)
                    end
              in
                colLp 0;
                cLp (c + 1)
              end
        in cLp 0 end
    in
      {
        kind = NbMultinomial,
        classes = classes,
        logPriors = makeLogPriors (counts, k, n, fitPrior),
        featureStats = Tensor.fromRealVector ([k, p], RealArray.vector logProbArr),
        extra = NONE,
        binarize = NONE,
        nFeatures = p,
        classCounts = RealVector.tabulate (k, fn c => RealArray.sub (counts, c)),
        rawVar = RealVector.tabulate (0, fn _ => 0.0),
        normComplement = false
      }
    end

  fun fitBernoulliNb {alpha, binarize, fitPrior} (d : MlMatrix.design, y : Tensor.i64) : nb_model =
    let
      val () = checkNonNegReal ("alpha", alpha)
      val () = case binarize of NONE => () | SOME thr => checkFiniteReal ("binarize", thr)
      val (n, p) = validateDesign d
      val {classes, ...} = MlMatrix.validateLabels (n, y)
      val k = Tensor.size classes
      val cv = Tensor.toVector classes
      val yIdx = mapLabelsToIndices (cv, y)
      val (sums, counts) = accumulateClassFeatureSums (d, n, p, yIdx, k, false, binarize)
      val logPosArr = RealArray.array (k * p, 0.0)
      val logNegArr = RealArray.array (k * p, 0.0)
      val () =
        let
          fun cLp c =
            if c >= k then ()
            else
              let
                val base = c * p
                val denom = RealArray.sub (counts, c) + 2.0 * alpha
                fun colLp j =
                  if j >= p then ()
                  else
                    let
                      val posCnt = RealArray.sub (sums, base + j) + alpha
                      val prob = Real.max (1.0e~12, Real.min (1.0 - 1.0e~12, posCnt / denom))
                    in
                      RealArray.update (logPosArr, base + j, Math.ln prob);
                      RealArray.update (logNegArr, base + j, Math.ln (1.0 - prob));
                      colLp (j + 1)
                    end
              in
                colLp 0;
                cLp (c + 1)
              end
        in cLp 0 end
    in
      {
        kind = NbBernoulli,
        classes = classes,
        logPriors = makeLogPriors (counts, k, n, fitPrior),
        featureStats = Tensor.fromRealVector ([k, p], RealArray.vector logPosArr),
        extra = SOME (Tensor.fromRealVector ([k, p], RealArray.vector logNegArr)),
        binarize = binarize,
        nFeatures = p,
        classCounts = RealVector.tabulate (k, fn c => RealArray.sub (counts, c)),
        rawVar = RealVector.tabulate (0, fn _ => 0.0),
        normComplement = false
      }
    end

  fun fitComplementNb {alpha, fitPrior, norm} (d : MlMatrix.design, y : Tensor.i64) : nb_model =
    let
      val () = checkNonNegReal ("alpha", alpha)
      val (n, p) = validateDesign d
      val {classes, ...} = MlMatrix.validateLabels (n, y)
      val k = Tensor.size classes
      val cv = Tensor.toVector classes
      val yIdx = mapLabelsToIndices (cv, y)
      val (sums, counts) = accumulateClassFeatureSums (d, n, p, yIdx, k, true, NONE)
      val totalPerCol = RealArray.array (p, 0.0)
      val () =
        let
          fun jLp j =
            if j >= p then ()
            else
              let
                fun cLp (c, acc) =
                  if c >= k then acc else cLp (c + 1, acc + RealArray.sub (sums, c * p + j))
              in
                RealArray.update (totalPerCol, j, cLp (0, 0.0));
                jLp (j + 1)
              end
        in jLp 0 end
      val featLogProbArr = RealArray.array (k * p, 0.0)
      val () =
        let
          fun cLp c =
            if c >= k then ()
            else
              let
                val base = c * p
                fun sumComp (j, acc) =
                  if j >= p then acc
                  else
                    let val cj = Real.max (0.0, RealArray.sub (totalPerCol, j) - RealArray.sub (sums, base + j))
                    in sumComp (j + 1, acc + cj) end
                val compTot = sumComp (0, 0.0) + Real.fromInt p * alpha
                val logDenom = if compTot > 0.0 then Math.ln compTot else 0.0
                val wSumAbs = ref 0.0
                fun wLp j =
                  if j >= p then ()
                  else
                    let
                      val cj = Real.max (0.0, RealArray.sub (totalPerCol, j) - RealArray.sub (sums, base + j)) + alpha
                      val wj = if cj > 0.0 then Math.ln cj - logDenom else ~1.0e9
                    in
                      wSumAbs := !wSumAbs + Real.abs wj;
                      RealArray.update (featLogProbArr, base + j, ~wj);
                      wLp (j + 1)
                    end
                val () = wLp 0
                val () =
                  if norm andalso !wSumAbs > 0.0 then
                    let
                      val s = !wSumAbs
                      fun nLp j =
                        if j >= p then ()
                        else (RealArray.update (featLogProbArr, base + j, RealArray.sub (featLogProbArr, base + j) / s); nLp (j + 1))
                    in nLp 0 end
                  else ()
              in
                cLp (c + 1)
              end
        in cLp 0 end
    in
      {
        kind = NbComplement,
        classes = classes,
        logPriors = makeLogPriors (counts, k, n, fitPrior),
        featureStats = Tensor.fromRealVector ([k, p], RealArray.vector featLogProbArr),
        extra = NONE,
        binarize = NONE,
        nFeatures = p,
        classCounts = RealVector.tabulate (k, fn c => RealArray.sub (counts, c)),
        rawVar = RealVector.tabulate (0, fn _ => 0.0),
        normComplement = norm
      }
    end

  fun nbJointLogLikelihood (m : nb_model) (d : MlMatrix.design) : Tensor.f64 =
    let
      val (n, p) = validateDesign d
      val () = checkPredictFeatures (#nFeatures m, p)
      val k = Tensor.size (#classes m)
      val lpRv = Tensor.toRealVector (Tensor.contiguous (#logPriors m))
    in
      case #kind m of
        NbGaussian =>
          let
            val xc = MlMatrix.toDense d
            val xRv = Tensor.toRealVector (Tensor.contiguous xc)
            val muRv = Tensor.toRealVector (Tensor.contiguous (#featureStats m))
            val varRv = Tensor.toRealVector (Tensor.contiguous (valOf (#extra m)))
            val pi2 = 2.0 * Math.pi
            val jll = RealArray.array (n * k, 0.0)
            fun classLp c =
              if c >= k then ()
              else
                let
                  val cBase = c * p
                  val prior = RealVector.sub (lpRv, c)
                  fun logDetTerm (j, acc) =
                    if j >= p then acc
                    else logDetTerm (j + 1, acc + Math.ln (pi2 * RealVector.sub (varRv, cBase + j)))
                  val cnst = prior - 0.5 * logDetTerm (0, 0.0)
                  fun rowLp i =
                    if i >= n then ()
                    else
                      let
                        val xBase = i * p
                        fun quad (j, acc) =
                          if j >= p then acc
                          else
                            let
                              val diff = RealVector.sub (xRv, xBase + j) - RealVector.sub (muRv, cBase + j)
                              val v = RealVector.sub (varRv, cBase + j)
                            in
                              quad (j + 1, acc + (diff * diff) / v)
                            end
                      in
                        RealArray.update (jll, i * k + c, cnst - 0.5 * quad (0, 0.0));
                        rowLp (i + 1)
                      end
                in
                  rowLp 0;
                  classLp (c + 1)
                end
            val () = classLp 0
          in
            Tensor.fromRealVector ([n, k], RealArray.vector jll)
          end
      | NbMultinomial =>
          linearScoresDesign (d, #featureStats m, #logPriors m)
      | NbComplement =>
          if k = 1 then
            linearScoresDesign (d, #featureStats m, #logPriors m)
          else
            linearScoresDesign (d, #featureStats m, Tensor.zeros TensorDtype.f64 [k])
      | NbBernoulli =>
          let
            val logPos = #featureStats m
            val logNeg = valOf (#extra m)
            val delta = Tensor.sub (logPos, logNeg) (* [k, p] *)
            val sumLogNeg = Tensor.sum {axes = SOME [1], keepdims = false} logNeg (* [k] *)
            val bias = Tensor.add (sumLogNeg, #logPriors m)
            val dUse =
              case #binarize m of
                NONE => d
              | SOME thr =>
                  (case d of
                     MlMatrix.Dense x =>
                       let
                         val xRv = Tensor.toRealVector (Tensor.contiguous x)
                         val binRv = RealVector.tabulate (n * p, fn i =>
                           if RealVector.sub (xRv, i) > thr then 1.0 else 0.0)
                       in
                         MlMatrix.Dense (Tensor.fromRealVector ([n, p], binRv))
                       end
                   | MlMatrix.Sparse a0 =>
                       if thr >= 0.0 then
                         let
                           val a = SparseMat.toCsr a0
                           val vs = SparseMat.valuesReal a
                           val binVs = RealVector.tabulate (RealVector.length vs, fn i =>
                             if RealVector.sub (vs, i) > thr then 1.0 else 0.0)
                         in
                           MlMatrix.Sparse (SparseMat.fromCsrReal {
                             rows = SparseMat.rows a,
                             cols = SparseMat.cols a,
                             rowPtr = SparseMat.rowPtr a,
                             colIdx = SparseMat.colIdx a,
                             values = binVs
                           })
                         end
                       else
                         let
                           val xDense = MlMatrix.toDense (MlMatrix.Sparse a0)
                           val xRv = Tensor.toRealVector xDense
                           val binRv = RealVector.tabulate (n * p, fn i =>
                             if RealVector.sub (xRv, i) > thr then 1.0 else 0.0)
                         in
                           MlMatrix.Dense (Tensor.fromRealVector ([n, p], binRv))
                         end)
          in
            linearScoresDesign (dUse, delta, bias)
          end
    end

  fun predictLogProbaNb (m : nb_model) (d : MlMatrix.design) : Tensor.f64 =
    Tensor.logSoftmax {axis = 1} (nbJointLogLikelihood m d)

  fun predictProbaNb (m : nb_model) (d : MlMatrix.design) : Tensor.f64 =
    Tensor.softmax {axis = 1} (nbJointLogLikelihood m d)

  fun predictNb (m : nb_model) (d : MlMatrix.design) : Tensor.i64 =
    let
      val jll = nbJointLogLikelihood m d
      val n = Tensor.dim (jll, 0)
      val idx = Tensor.argmax {axis = SOME 1, keepdims = false} jll
      val iv = Tensor.toVector idx
      val cv = Tensor.toVector (#classes m)
    in
      Tensor.fromVector TensorDtype.i64 ([n], Vector.tabulate (n, fn i =>
        Vector.sub (cv, Int64.toInt (Vector.sub (iv, i)))))
    end

  fun nbKindToString (k : nb_kind) : string =
    case k of
      NbGaussian => "gaussian"
    | NbMultinomial => "multinomial"
    | NbBernoulli => "bernoulli"
    | NbComplement => "complement"

  fun nbInfo (m : nb_model) =
    {
      kind = nbKindToString (#kind m),
      classes = #classes m,
      logPriors = #logPriors m,
      featureStats = #featureStats m,
      extra = #extra m
    }

  fun fromNbSpec {kind, classes, logPriors, featureStats, extra} : nb_model =
    let
      val kEnum =
        case kind of
          "gaussian" => NbGaussian
        | "multinomial" => NbMultinomial
        | "bernoulli" => NbBernoulli
        | "complement" => NbComplement
        | s => MlError.fail (MlError.InvalidFormat, "unknown Naive Bayes kind: " ^ s)
      val cv = checkUniqueClasses classes
      val k = Vector.length cv
      val lpCont = Tensor.contiguous logPriors
      val fsCont = Tensor.contiguous featureStats
      val () = checkFiniteRv ("logPriors", Tensor.toRealVector lpCont)
      val () = checkFiniteRv ("featureStats", Tensor.toRealVector fsCont)
      val () =
        if Tensor.shape lpCont <> [k] then
          MlError.fail (MlError.ShapeMismatch, "logPriors length must match classes")
        else ()
      val p =
        case Tensor.shape fsCont of
          [r, c] =>
            if r <> k orelse c <= 0 orelse c > #maxFeatures MlError.defaultLimits then
              MlError.fail (MlError.ShapeMismatch, "featureStats shape must be [nClasses, nFeatures]")
            else c
        | s =>
            MlError.fail (MlError.ShapeMismatch,
              "featureStats must be 2-D, got rank " ^ Int.toString (List.length s))
      val extraOut =
        case (kEnum, extra) of
          (NbGaussian, NONE) =>
            MlError.fail (MlError.InvalidFormat, "GaussianNb requires variance tensor in extra")
        | (NbGaussian, SOME ex) =>
            let
              val exCont = Tensor.contiguous ex
              val exRv = Tensor.toRealVector exCont
              val () =
                if Tensor.shape exCont <> [k, p] then
                  MlError.fail (MlError.ShapeMismatch, "GaussianNb extra shape mismatch")
                else ()
              val () =
                let
                  fun lp i =
                    if i >= k * p then ()
                    else
                      let val v = RealVector.sub (exRv, i)
                      in
                        if not (Real.isFinite v) then
                          MlError.fail (MlError.NonFiniteInput, "GaussianNb variance contains non-finite value")
                        else if v <= 0.0 then
                          MlError.fail (MlError.InvalidInput, "GaussianNb variance must be positive")
                        else lp (i + 1)
                      end
                in lp 0 end
            in
              SOME exCont
            end
        | (NbBernoulli, SOME ex) =>
            let
              val exCont = Tensor.contiguous ex
              val () = checkFiniteRv ("extra", Tensor.toRealVector exCont)
              val () =
                if Tensor.shape exCont <> [k, p] then
                  MlError.fail (MlError.ShapeMismatch, "BernoulliNb extra shape mismatch")
                else ()
            in
              SOME exCont
            end
        | (NbBernoulli, NONE) =>
            let
              val fsRv = Tensor.toRealVector fsCont
              val ln1m = RealVector.tabulate (k * p, fn i =>
                let val pr = Real.max (1.0e~12, Real.min (1.0 - 1.0e~12, Math.exp (RealVector.sub (fsRv, i))))
                in Math.ln (1.0 - pr) end)
            in
              SOME (Tensor.fromRealVector ([k, p], ln1m))
            end
        | (_, NONE) => NONE
        | (_, SOME _) =>
            MlError.fail (MlError.InvalidFormat, "unexpected extra tensor for " ^ kind ^ " NB")
      val countsVec =
        let val lpRv = Tensor.toRealVector lpCont
        in RealVector.tabulate (k, fn c => Math.exp (RealVector.sub (lpRv, c))) end
      val rawVarVec =
        case (kEnum, extraOut) of
          (NbGaussian, SOME exCont) => Tensor.toRealVector exCont
        | _ => RealVector.tabulate (0, fn _ => 0.0)
    in
      {
        kind = kEnum,
        classes = Tensor.copy classes,
        logPriors = lpCont,
        featureStats = fsCont,
        extra = extraOut,
        binarize = NONE,
        nFeatures = p,
        classCounts = countsVec,
        rawVar = rawVarVec,
        normComplement = false
      }
    end

  (* ---- MlPipe Adapters ---- *)

  fun asLinearRegression cfg : MlPipe.regressor_spec = {
    name = "LinearRegression",
    fit = fn (x, y, wOpt) =>
      let val m = fitLinearRegressionWeighted cfg (x, y, wOpt)
      in {name = "LinearRegression", predict = predictLinearRegression m} end
  }

  fun asRidge cfg : MlPipe.regressor_spec = {
    name = "Ridge",
    fit = fn (x, y, wOpt) =>
      let val m = fitRidgeWeighted cfg (MlMatrix.Dense x, y, wOpt)
      in {name = "Ridge", predict = fn xIn => predictRidge m (MlMatrix.Dense xIn)} end
  }

  fun asLasso {alpha, fitIntercept, tol, maxIter, positive} : MlPipe.regressor_spec = {
    name = "Lasso",
    fit = fn (x, y, wOpt) =>
      let
        val m = fitElasticNetWeighted {
          alpha = alpha, l1Ratio = 1.0, fitIntercept = fitIntercept,
          tol = tol, maxIter = maxIter, positive = positive
        } (x, y, wOpt)
      in {name = "Lasso", predict = predictLasso m} end
  }

  fun asElasticNet cfg : MlPipe.regressor_spec = {
    name = "ElasticNet",
    fit = fn (x, y, wOpt) =>
      let val m = fitElasticNetWeighted cfg (x, y, wOpt)
      in {name = "ElasticNet", predict = predictLasso m} end
  }

  fun asLogistic cfg : MlPipe.classifier_spec = {
    name = "LogisticRegression",
    fit = fn (x, y, wOpt) =>
      let val m = fitLogisticWeighted cfg (MlMatrix.Dense x, y, wOpt)
      in
        {
          name = "LogisticRegression",
          classes = #classes m,
          predict = fn xIn => predictLogistic m (MlMatrix.Dense xIn),
          predictProba = SOME (fn xIn => predictProbaLogistic m (MlMatrix.Dense xIn)),
          decisionFunction = SOME (fn xIn => decisionFunctionLogistic m (MlMatrix.Dense xIn))
        }
      end
  }

  fun asRidgeClassifier cfg : MlPipe.classifier_spec = {
    name = "RidgeClassifier",
    fit = fn (x, y, wOpt) =>
      let val m = fitRidgeClassifierWeighted cfg (MlMatrix.Dense x, y, wOpt)
      in
        {
          name = "RidgeClassifier",
          classes = #classes m,
          predict = fn xIn => predictRidgeClassifier m (MlMatrix.Dense xIn),
          predictProba = NONE,
          decisionFunction = SOME (fn xIn => decisionFunctionRidgeClassifier m (MlMatrix.Dense xIn))
        }
      end
  }

  fun asHuber cfg : MlPipe.regressor_spec = {
    name = "HuberRegressor",
    fit = fn (x, y, wOpt) =>
      let val m = fitHuberWeighted cfg (x, y, wOpt)
      in {name = "HuberRegressor", predict = predictHuber m} end
  }

  fun asSgdClassifier cfg : MlPipe.classifier_spec = {
    name = "SgdClassifier",
    fit = fn (x, y, wOpt) =>
      let
        val (n, _) = MlMatrix.validateDense2d {allowNaN = false} x
        val _ = MlMatrix.validateWeights (n, wOpt)
        val m = fitSgdClassifier cfg (MlMatrix.Dense x, y)
      in
        {
          name = "SgdClassifier",
          classes = #classes m,
          predict = fn xIn => predictSgdClassifier m (MlMatrix.Dense xIn),
          predictProba = NONE,
          decisionFunction = SOME (fn xIn => decisionFunctionSgdClassifier m (MlMatrix.Dense xIn))
        }
      end
  }

  fun asSgdRegressor cfg : MlPipe.regressor_spec = {
    name = "SgdRegressor",
    fit = fn (x, y, wOpt) =>
      let
        val (n, _) = MlMatrix.validateDense2d {allowNaN = false} x
        val _ = MlMatrix.validateWeights (n, wOpt)
        val m = fitSgdRegressor cfg (MlMatrix.Dense x, y)
      in {name = "SgdRegressor", predict = fn xIn => predictSgdRegressor m (MlMatrix.Dense xIn)} end
  }

  fun asLda cfg : MlPipe.classifier_spec = {
    name = "Lda",
    fit = fn (x, y, wOpt) =>
      let
        val (n, _) = MlMatrix.validateDense2d {allowNaN = false} x
        val _ = MlMatrix.validateWeights (n, wOpt)
        val m = fitLda cfg (x, y)
      in
        {
          name = "Lda",
          classes = #classes m,
          predict = predictLda m,
          predictProba = SOME (predictProbaLda m),
          decisionFunction = NONE
        }
      end
  }

  fun asQda cfg : MlPipe.classifier_spec = {
    name = "Qda",
    fit = fn (x, y, wOpt) =>
      let
        val (n, _) = MlMatrix.validateDense2d {allowNaN = false} x
        val _ = MlMatrix.validateWeights (n, wOpt)
        val m = fitQda cfg (x, y)
      in
        {
          name = "Qda",
          classes = #classes m,
          predict = predictQda m,
          predictProba = SOME (predictProbaQda m),
          decisionFunction = NONE
        }
      end
  }

  fun asNbWrapper (nm : string, fitFn : MlMatrix.design * Tensor.i64 -> nb_model)
      : MlPipe.classifier_spec = {
    name = nm,
    fit = fn (x, y, wOpt) =>
      let
        val (n, _) = MlMatrix.validateDense2d {allowNaN = false} x
        val _ = MlMatrix.validateWeights (n, wOpt)
        val m = fitFn (MlMatrix.Dense x, y)
      in
        {
          name = nm,
          classes = #classes m,
          predict = fn xIn => predictNb m (MlMatrix.Dense xIn),
          predictProba = SOME (fn xIn => predictProbaNb m (MlMatrix.Dense xIn)),
          decisionFunction = SOME (fn xIn => predictLogProbaNb m (MlMatrix.Dense xIn))
        }
      end
  }

  fun asGaussianNb cfg =
    asNbWrapper ("GaussianNb", fn (d, y) => fitGaussianNb cfg (MlMatrix.toDense d, y))

  fun asMultinomialNb cfg =
    asNbWrapper ("MultinomialNb", fitMultinomialNb cfg)

  fun asBernoulliNb cfg =
    asNbWrapper ("BernoulliNb", fitBernoulliNb cfg)

  fun asComplementNb cfg =
    asNbWrapper ("ComplementNb", fitComplementNb cfg)
end
