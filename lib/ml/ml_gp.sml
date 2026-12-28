(* Gaussian process regression and Laplace-approximated classification over a
   composable kernel algebra with ARD length scales and analytical marginal
   likelihood gradients.

   Implements: ML_GP *)
structure MlGp :> ML_GP =
struct
  datatype gp_kernel =
      Rbf of {lengthScale : Tensor.f64, bounds : (real * real) option}
    | Matern of {nu : real, lengthScale : Tensor.f64, bounds : (real * real) option}
    | RationalQuadratic of {lengthScale : Tensor.f64, alpha : real, bounds : ((real * real) * (real * real)) option}
    | ExpSineSquared of {lengthScale : real, periodicity : real}
    | DotProduct of {sigma0 : real}
    | White of {noiseLevel : real, bounds : (real * real) option}
    | Constant of {constantValue : real, bounds : (real * real) option}
    | Sum of gp_kernel * gp_kernel
    | Product of gp_kernel * gp_kernel

  type gpr_config = {
    kernel : gp_kernel,
    alpha : real,
    nRestartsOptimizer : int,
    normalizeY : bool,
    seed : Word64.word
  }

  type gpc_config = {
    kernel : gp_kernel,
    maxIterPredict : int,
    nRestartsOptimizer : int,
    seed : Word64.word
  }

  type gpr_model = {
    xTrain : Tensor.f64,
    alpha : Tensor.f64,
    choleskyL : Tensor.f64,
    kernel : gp_kernel,
    yMean : real,
    yStd : real,
    lml : real
  }

  type binary_gpc_state = {
    xTrain : Tensor.f64,
    kernel : gp_kernel,
    piHat : Tensor.f64,
    sqrtW : Tensor.f64,
    choleskyL : Tensor.f64,
    aVec : Tensor.f64,
    lml : real
  }

  datatype gpc_repr =
      BinaryGpc of binary_gpc_state
    | OvrGpc of binary_gpc_state vector

  type gpc_model = {
    classes : Tensor.i64,
    nFeatures : int,
    repr : gpc_repr
  }

  val defaultGprConfig : gpr_config = {
    kernel = Product (
      Constant {constantValue = 1.0, bounds = NONE},
      Rbf {lengthScale = Tensor.scalar TensorDtype.f64 1.0, bounds = NONE}
    ),
    alpha = 1.0e~10,
    nRestartsOptimizer = 0,
    normalizeY = false,
    seed = 0w42
  }

  val defaultGpcConfig : gpc_config = {
    kernel = Product (
      Constant {constantValue = 1.0, bounds = NONE},
      Rbf {lengthScale = Tensor.scalar TensorDtype.f64 1.0, bounds = NONE}
    ),
    maxIterPredict = 100,
    nRestartsOptimizer = 0,
    seed = 0w42
  }

  (* ---- General Helpers ---- *)

  fun sigmoid (z : real) : real =
    if z >= 0.0 then 1.0 / (1.0 + Math.exp (~z))
    else
      let val ez = Math.exp z
      in ez / (1.0 + ez) end

  fun softplus (z : real) : real =
    if z >= 0.0 then z + Math.ln (1.0 + Math.exp (~z))
    else Math.ln (1.0 + Math.exp z)

  fun ln1p (x : real) : real =
    if not (Real.isFinite x) then Math.ln (1.0 + x)
    else
      let val u = 1.0 + x
      in if Real.== (u, 1.0) then x else Math.ln u * (x / (u - 1.0)) end

  fun clampNonNegVar (v : real) : real =
    if Real.isNan v then v
    else if v <= 0.0 then 0.0
    else v

  fun checkMatrixBytes (rows : int, cols : int, whereName : string) : unit =
    let
      val bytes = IntInf.* (IntInf.* (IntInf.fromInt rows, IntInf.fromInt cols), IntInf.fromInt 8)
    in
      if IntInf.> (bytes, #maxBytes MlError.defaultLimits) then
        MlError.fail (MlError.LimitExceeded,
          whereName ^ " matrix [" ^ Int.toString rows ^ ", " ^ Int.toString cols ^
          "] exceeds defaultLimits.maxBytes")
      else
        ()
    end

  fun dotRv (a : RealVector.vector, b : RealVector.vector) : real =
    let
      val n = RealVector.length a
      fun lp (i, acc) =
        if i >= n then acc
        else lp (i + 1, acc + RealVector.sub (a, i) * RealVector.sub (b, i))
    in
      lp (0, 0.0)
    end

  fun checkPositiveFinite (what : string, v : real) : unit =
    if not (Real.isFinite v) then
      MlError.fail (MlError.NonFiniteInput, what ^ " must be finite")
    else if v <= 0.0 then
      MlError.fail (MlError.InvalidConfig, what ^ " must be > 0.0")
    else
      ()

  fun checkBoundsPair (what : string, (lo, hi) : real * real) : unit =
    if not (Real.isFinite lo) orelse not (Real.isFinite hi) then
      MlError.fail (MlError.InvalidConfig, what ^ " bounds must be finite")
    else if lo <= 0.0 orelse lo > hi then
      MlError.fail (MlError.InvalidConfig, what ^ " bounds must satisfy 0 < lo <= hi")
    else
      ()

  fun checkLengthScale (pOpt : int option, ls : Tensor.f64, bOpt : (real * real) option) : unit =
    let
      val () = Option.app (fn b => checkBoundsPair ("lengthScale", b)) bOpt
      val shp = Tensor.shape ls
      val k =
        case shp of
          [] => 1
        | [len] =>
            if len <= 0 then
              MlError.fail (MlError.InvalidConfig, "lengthScale must be non-empty")
            else
              len
        | _ =>
            MlError.fail (MlError.InvalidConfig, "lengthScale must be scalar or 1-D")
      val () =
        case pOpt of
          NONE => ()
        | SOME p =>
            if k <> 1 andalso k <> p then
              MlError.fail (MlError.ShapeMismatch,
                "ARD lengthScale length " ^ Int.toString k ^
                " does not match feature count " ^ Int.toString p)
            else
              ()
      val rv = Tensor.toRealVector (Tensor.contiguous ls)
      fun chk i =
        if i >= k then ()
        else
          (checkPositiveFinite ("lengthScale", RealVector.sub (rv, i));
           chk (i + 1))
    in
      chk 0
    end

  fun validateKernel (pOpt : int option, k : gp_kernel) : unit =
    case k of
      Rbf {lengthScale, bounds} => checkLengthScale (pOpt, lengthScale, bounds)
    | Matern {nu, lengthScale, bounds} =>
        let
          val () =
            if not (Real.isFinite nu) then
              MlError.fail (MlError.NonFiniteInput, "Matern nu must be finite")
            else if Real.abs (nu - 0.5) > 1.0e~12
               andalso Real.abs (nu - 1.5) > 1.0e~12
               andalso Real.abs (nu - 2.5) > 1.0e~12 then
              MlError.fail (MlError.InvalidConfig,
                "Matern nu must be 0.5, 1.5, or 2.5")
            else
              ()
        in
          checkLengthScale (pOpt, lengthScale, bounds)
        end
    | RationalQuadratic {lengthScale, alpha, bounds} =>
        let
          val () = checkPositiveFinite ("RationalQuadratic alpha", alpha)
          val (lsB, alB) =
            case bounds of
              NONE => (NONE, NONE)
            | SOME (b1, b2) => (SOME b1, SOME b2)
          val () = Option.app (fn b => checkBoundsPair ("RationalQuadratic alpha", b)) alB
        in
          checkLengthScale (pOpt, lengthScale, lsB)
        end
    | ExpSineSquared {lengthScale, periodicity} =>
        (checkPositiveFinite ("ExpSineSquared lengthScale", lengthScale);
         checkPositiveFinite ("ExpSineSquared periodicity", periodicity))
    | DotProduct {sigma0} =>
        if not (Real.isFinite sigma0) then
          MlError.fail (MlError.NonFiniteInput, "DotProduct sigma0 must be finite")
        else if sigma0 < 0.0 then
          MlError.fail (MlError.InvalidConfig, "DotProduct sigma0 must be >= 0.0")
        else
          ()
    | White {noiseLevel, bounds} =>
        (checkPositiveFinite ("White noiseLevel", noiseLevel);
         Option.app (fn b => checkBoundsPair ("White noiseLevel", b)) bounds)
    | Constant {constantValue, bounds} =>
        (checkPositiveFinite ("Constant constantValue", constantValue);
         Option.app (fn b => checkBoundsPair ("Constant constantValue", b)) bounds)
    | Sum (k1, k2) => (validateKernel (pOpt, k1); validateKernel (pOpt, k2))
    | Product (k1, k2) => (validateKernel (pOpt, k1); validateKernel (pOpt, k2))

  (* ---- Log-Hyperparameter Extraction & Reconstruction ---- *)

  fun resolveBounds (v : real, bOpt : (real * real) option) : real * real * bool =
    case bOpt of
      NONE =>
        let
          val lo = Real.min (1.0e~5, v)
          val hi = Real.max (1.0e5, v)
        in
          (Math.ln lo, Math.ln hi, false)
        end
    | SOME (lo, hi) =>
        if Real.== (lo, hi) then (Math.ln lo, Math.ln hi, true)
        else (Math.ln lo, Math.ln hi, false)

  fun clamp (x : real, lo : real, hi : real) : real =
    if x < lo then lo else if x > hi then hi else x

  (* Collects free log-parameters and their log-bounds in DFS order. *)
  fun collectParams (k : gp_kernel) : (real * real * real) list =
    let
      fun pushVal (v : real, bOpt : (real * real) option, acc) =
        let
          val (lo, hi, fixed) = resolveBounds (v, bOpt)
        in
          if fixed then acc
          else (clamp (Math.ln v, lo, hi), lo, hi) :: acc
        end
      fun pushLengthScale (ls : Tensor.f64, bOpt : (real * real) option, acc) =
        let
          val rv = Tensor.toRealVector (Tensor.contiguous ls)
          val len = RealVector.length rv
          fun lp (i, a) =
            if i >= len then a
            else lp (i + 1, pushVal (RealVector.sub (rv, i), bOpt, a))
        in
          lp (0, acc)
        end
      fun walk (ker : gp_kernel, acc) =
        case ker of
          Rbf {lengthScale, bounds} => pushLengthScale (lengthScale, bounds, acc)
        | Matern {lengthScale, bounds, ...} => pushLengthScale (lengthScale, bounds, acc)
        | RationalQuadratic {lengthScale, alpha, bounds} =>
            let
              val (lsB, alB) =
                case bounds of
                  NONE => (NONE, NONE)
                | SOME (b1, b2) => (SOME b1, SOME b2)
              val acc1 = pushLengthScale (lengthScale, lsB, acc)
            in
              pushVal (alpha, alB, acc1)
            end
        | ExpSineSquared {lengthScale, periodicity} =>
            pushVal (periodicity, NONE, pushVal (lengthScale, NONE, acc))
        | DotProduct {sigma0} =>
            if sigma0 > 0.0 then pushVal (sigma0, NONE, acc) else acc
        | White {noiseLevel, bounds} => pushVal (noiseLevel, bounds, acc)
        | Constant {constantValue, bounds} => pushVal (constantValue, bounds, acc)
        | Sum (k1, k2) => walk (k2, walk (k1, acc))
        | Product (k1, k2) => walk (k2, walk (k1, acc))
    in
      List.rev (walk (k, []))
    end

  fun setParams (k : gp_kernel, logTheta : RealVector.vector) : gp_kernel =
    let
      val idx = ref 0
      fun nextValExact (v : real, bOpt : (real * real) option) : real =
        let
          val (lo, hi, fixed) = resolveBounds (v, bOpt)
        in
          if fixed then
            (case bOpt of SOME (loOrig, _) => loOrig | NONE => v)
          else
            let
              val i = !idx
              val () = idx := i + 1
            in
              Math.exp (clamp (RealVector.sub (logTheta, i), lo, hi))
            end
        end
      fun nextLsExact (ls : Tensor.f64, bOpt : (real * real) option) : Tensor.f64 =
        let
          val shp = Tensor.shape ls
          val rv = Tensor.toRealVector (Tensor.contiguous ls)
          val len = RealVector.length rv
          val out = RealVector.tabulate (len, fn i => nextValExact (RealVector.sub (rv, i), bOpt))
        in
          Tensor.fromRealVector (shp, out)
        end
      fun rebuildExact (ker : gp_kernel) : gp_kernel =
        case ker of
          Rbf {lengthScale, bounds} =>
            Rbf {lengthScale = nextLsExact (lengthScale, bounds), bounds = bounds}
        | Matern {nu, lengthScale, bounds} =>
            Matern {nu = nu, lengthScale = nextLsExact (lengthScale, bounds), bounds = bounds}
        | RationalQuadratic {lengthScale, alpha, bounds} =>
            let
              val (lsB, alB) =
                case bounds of
                  NONE => (NONE, NONE)
                | SOME (b1, b2) => (SOME b1, SOME b2)
              val ls' = nextLsExact (lengthScale, lsB)
              val al' = nextValExact (alpha, alB)
            in
              RationalQuadratic {lengthScale = ls', alpha = al', bounds = bounds}
            end
        | ExpSineSquared {lengthScale, periodicity} =>
            let
              val ls' = nextValExact (lengthScale, NONE)
              val per' = nextValExact (periodicity, NONE)
            in
              ExpSineSquared {lengthScale = ls', periodicity = per'}
            end
        | DotProduct {sigma0} =>
            if sigma0 > 0.0 then DotProduct {sigma0 = nextValExact (sigma0, NONE)}
            else DotProduct {sigma0 = 0.0}
        | White {noiseLevel, bounds} =>
            White {noiseLevel = nextValExact (noiseLevel, bounds), bounds = bounds}
        | Constant {constantValue, bounds} =>
            Constant {constantValue = nextValExact (constantValue, bounds), bounds = bounds}
        | Sum (k1, k2) => Sum (rebuildExact k1, rebuildExact k2)
        | Product (k1, k2) => Product (rebuildExact k1, rebuildExact k2)
    in
      rebuildExact k
    end

  (* ---- Kernel Evaluation & Analytical Gradients ---- *)

  fun isFixedBounds (bOpt : (real * real) option) : bool =
    case bOpt of
      NONE => false
    | SOME (lo, hi) => Real.== (lo, hi)

  fun scaleColumns (x : Tensor.f64, ls : RealVector.vector) : Tensor.f64 =
    let
      val (n, p) = case Tensor.shape x of [r, c] => (r, c) | _ => (0, 0)
      val xv = Tensor.toRealVector (Tensor.contiguous x)
    in
      if RealVector.length ls = 1 then
        let
          val inv = 1.0 / RealVector.sub (ls, 0)
          val out = RealVector.map (fn v => v * inv) xv
        in
          Tensor.fromRealVector ([n, p], out)
        end
      else
        let
          val inv = RealVector.map (fn v => 1.0 / v) ls
          val out = RealArray.array (n * p, 0.0)
          fun lpR i =
            if i >= n then ()
            else
              let
                val base = i * p
                fun lpC c =
                  if c >= p then ()
                  else
                    (RealArray.update (out, base + c,
                       RealVector.sub (xv, base + c) * RealVector.sub (inv, c));
                     lpC (c + 1))
              in
                lpC 0;
                lpR (i + 1)
              end
          val () = lpR 0
        in
          Tensor.fromRealVector ([n, p], RealArray.vector out)
        end
    end

  fun sqDistMatrix (isSelf : bool, xScaled : Tensor.f64, yScaled : Tensor.f64) : Tensor.f64 =
    if isSelf then Tensor.pdist Tensor.DistSqEuclidean xScaled
    else Tensor.cdist Tensor.DistSqEuclidean (xScaled, yScaled)

  fun ardGradMatrices (xScaled : Tensor.f64, factor : RealVector.vector,
                       n : int, p : int, lsLen : int) : Tensor.f64 list =
    if lsLen = 1 then
      (* Isotropic case handled directly in caller via r^2; this is for ARD lsLen = p. *)
      []
    else
      let
        val xsv = Tensor.toRealVector (Tensor.contiguous xScaled)
      in
        List.tabulate (p, fn c =>
          let
            val out = RealArray.array (n * n, 0.0)
            fun lpI i =
              if i >= n then ()
              else
                let
                  val xi = RealVector.sub (xsv, i * p + c)
                  val base = i * n
                  fun lpJ j =
                    if j >= i then ()
                    else
                      let
                        val d = xi - RealVector.sub (xsv, j * p + c)
                        val g = RealVector.sub (factor, base + j) * d * d
                      in
                        RealArray.update (out, base + j, g);
                        RealArray.update (out, j * n + i, g);
                        lpJ (j + 1)
                      end
                in
                  lpJ 0;
                  lpI (i + 1)
                end
            val () = lpI 0
          in
            Tensor.fromRealVector ([n, n], RealArray.vector out)
          end)
      end

  fun evalKernelCore (isSelf : bool, needGrad : bool, k : gp_kernel, x : Tensor.f64, y : Tensor.f64)
      : Tensor.f64 * Tensor.f64 list =
    let
      val (m, p) = case Tensor.shape x of [r, c] => (r, c) | _ => (0, 0)
      val (n, _) = case Tensor.shape y of [r, c] => (r, c) | _ => (0, 0)
      val mn = m * n
    in
      case k of
        Rbf {lengthScale, bounds} =>
          let
            val lsRv = Tensor.toRealVector (Tensor.contiguous lengthScale)
            val lsLen = RealVector.length lsRv
            val xs = scaleColumns (x, lsRv)
            val ys = if isSelf then xs else scaleColumns (y, lsRv)
            val r2 = Tensor.toRealVector (sqDistMatrix (isSelf, xs, ys))
            val kArr = RealArray.array (mn, 0.0)
            val () =
              let
                fun lp i =
                  if i >= mn then ()
                  else
                    (RealArray.update (kArr, i, Math.exp (~0.5 * RealVector.sub (r2, i)));
                     lp (i + 1))
              in
                lp 0
              end
            val kVec = RealArray.vector kArr
            val kMat = Tensor.fromRealVector ([m, n], kVec)
            val grads =
              if not needGrad orelse isFixedBounds bounds then []
              else if lsLen = 1 then
                [Tensor.fromRealVector ([m, n], RealVector.tabulate (mn, fn i =>
                   RealVector.sub (kVec, i) * RealVector.sub (r2, i)))]
              else
                ardGradMatrices (xs, kVec, m, p, lsLen)
          in
            (kMat, grads)
          end
      | Matern {nu, lengthScale, bounds} =>
          let
            val lsRv = Tensor.toRealVector (Tensor.contiguous lengthScale)
            val lsLen = RealVector.length lsRv
            val xs = scaleColumns (x, lsRv)
            val ys = if isSelf then xs else scaleColumns (y, lsRv)
            val r2 = Tensor.toRealVector (sqDistMatrix (isSelf, xs, ys))
            val kArr = RealArray.array (mn, 0.0)
            val wantFac = needGrad andalso not (isFixedBounds bounds)
            val facArr = RealArray.array (if wantFac then mn else 0, 0.0)
            val () =
              if Real.abs (nu - 0.5) <= 1.0e~12 then
                let
                  fun lp i =
                    if i >= mn then ()
                    else
                      let
                        val r2i = RealVector.sub (r2, i)
                        val r = if r2i > 0.0 then Math.sqrt r2i else 0.0
                        val kv = Math.exp (~r)
                      in
                        RealArray.update (kArr, i, kv);
                        if wantFac then
                          RealArray.update (facArr, i, if r > 0.0 then kv / r else 0.0)
                        else ();
                        lp (i + 1)
                      end
                in
                  lp 0
                end
              else if Real.abs (nu - 1.5) <= 1.0e~12 then
                let
                  val s3 = Math.sqrt 3.0
                  fun lp i =
                    if i >= mn then ()
                    else
                      let
                        val r2i = RealVector.sub (r2, i)
                        val r = if r2i > 0.0 then Math.sqrt r2i else 0.0
                        val z = s3 * r
                        val ez = Math.exp (~z)
                        val kv = (1.0 + z) * ez
                      in
                        RealArray.update (kArr, i, kv);
                        if wantFac then RealArray.update (facArr, i, 3.0 * ez) else ();
                        lp (i + 1)
                      end
                in
                  lp 0
                end
              else
                let
                  val s5 = Math.sqrt 5.0
                  fun lp i =
                    if i >= mn then ()
                    else
                      let
                        val r2i = RealVector.sub (r2, i)
                        val r = if r2i > 0.0 then Math.sqrt r2i else 0.0
                        val z = s5 * r
                        val ez = Math.exp (~z)
                        val kv = (1.0 + z + (1.0 / 3.0) * z * z) * ez
                      in
                        RealArray.update (kArr, i, kv);
                        if wantFac then
                          RealArray.update (facArr, i, (5.0 / 3.0) * (1.0 + z) * ez)
                        else ();
                        lp (i + 1)
                      end
                in
                  lp 0
                end
            val kMat = Tensor.fromRealVector ([m, n], RealArray.vector kArr)
            val grads =
              if not wantFac then []
              else
                let
                  val facVec = RealArray.vector facArr
                in
                  if lsLen = 1 then
                    [Tensor.fromRealVector ([m, n], RealVector.tabulate (mn, fn i =>
                       RealVector.sub (facVec, i) * RealVector.sub (r2, i)))]
                  else
                    ardGradMatrices (xs, facVec, m, p, lsLen)
                end
          in
            (kMat, grads)
          end
      | RationalQuadratic {lengthScale, alpha, bounds} =>
          let
            val (lsFixed, alFixed) =
              case bounds of
                NONE => (false, false)
              | SOME ((lo1, hi1), (lo2, hi2)) => (Real.== (lo1, hi1), Real.== (lo2, hi2))
            val lsRv = Tensor.toRealVector (Tensor.contiguous lengthScale)
            val lsLen = RealVector.length lsRv
            val xs = scaleColumns (x, lsRv)
            val ys = if isSelf then xs else scaleColumns (y, lsRv)
            val r2 = Tensor.toRealVector (sqDistMatrix (isSelf, xs, ys))
            val inv2a = 0.5 / alpha
            val kArr = RealArray.array (mn, 0.0)
            val uArr = RealArray.array (if needGrad then mn else 0, 0.0)
            val lnuArr = RealArray.array (if needGrad then mn else 0, 0.0)
            val () =
              let
                fun lp i =
                  if i >= mn then ()
                  else
                    let
                      val xScaled = RealVector.sub (r2, i) * inv2a
                      val u = 1.0 + xScaled
                      val lnu = ln1p xScaled
                      val kv = Math.exp (~alpha * lnu)
                    in
                      RealArray.update (kArr, i, kv);
                      if needGrad then
                        (RealArray.update (uArr, i, u);
                         RealArray.update (lnuArr, i, lnu))
                      else ();
                      lp (i + 1)
                    end
              in
                lp 0
              end
            val kVec = RealArray.vector kArr
            val kMat = Tensor.fromRealVector ([m, n], kVec)
            val grads =
              if not needGrad then []
              else
                let
                  val uVec = RealArray.vector uArr
                  val lnuVec = RealArray.vector lnuArr
                  val lsGrads =
                    if lsFixed then []
                    else
                      let
                        val facVec = RealVector.tabulate (mn, fn i =>
                          RealVector.sub (kVec, i) / RealVector.sub (uVec, i))
                      in
                        if lsLen = 1 then
                          [Tensor.fromRealVector ([m, n], RealVector.tabulate (mn, fn i =>
                             RealVector.sub (facVec, i) * RealVector.sub (r2, i)))]
                        else
                          ardGradMatrices (xs, facVec, m, p, lsLen)
                      end
                  val alGrads =
                    if alFixed then []
                    else
                      [Tensor.fromRealVector ([m, n], RealVector.tabulate (mn, fn i =>
                         let
                           val kv = RealVector.sub (kVec, i)
                           val uv = RealVector.sub (uVec, i)
                           val r2i = RealVector.sub (r2, i)
                         in
                           kv * (0.5 * r2i / uv - alpha * RealVector.sub (lnuVec, i))
                         end))]
                in
                  lsGrads @ alGrads
                end
          in
            (kMat, grads)
          end
      | ExpSineSquared {lengthScale, periodicity} =>
          let
            val d = Tensor.toRealVector (
              if isSelf then Tensor.pdist Tensor.DistEuclidean x
              else Tensor.cdist Tensor.DistEuclidean (x, y))
            val invL2 = 1.0 / (lengthScale * lengthScale)
            val piOverP = Math.pi / periodicity
            val kArr = RealArray.array (mn, 0.0)
            val gLsArr = RealArray.array (if needGrad then mn else 0, 0.0)
            val gPerArr = RealArray.array (if needGrad then mn else 0, 0.0)
            val () =
              let
                fun lp i =
                  if i >= mn then ()
                  else
                    let
                      val a = piOverP * RealVector.sub (d, i)
                      val s = Math.sin a
                      val s2 = s * s
                      val kv = Math.exp (~2.0 * s2 * invL2)
                    in
                      RealArray.update (kArr, i, kv);
                      if needGrad then
                        let
                          val c = Math.cos a
                        in
                          RealArray.update (gLsArr, i, kv * 4.0 * s2 * invL2);
                          RealArray.update (gPerArr, i, kv * 4.0 * a * s * c * invL2)
                        end
                      else ();
                      lp (i + 1)
                    end
              in
                lp 0
              end
            val kMat = Tensor.fromRealVector ([m, n], RealArray.vector kArr)
            val grads =
              if not needGrad then []
              else [Tensor.fromRealVector ([m, n], RealArray.vector gLsArr),
                    Tensor.fromRealVector ([m, n], RealArray.vector gPerArr)]
          in
            (kMat, grads)
          end
      | DotProduct {sigma0} =>
          let
            val gram = Blas.gemm {
              transA = Blas.NoTrans, transB = Blas.Trans,
              alpha = 1.0, a = x, b = y, beta = 0.0, c = NONE
            }
            val s2 = sigma0 * sigma0
            val kMat =
              if Real.== (s2, 0.0) then gram
              else Tensor.add (gram, Tensor.scalar TensorDtype.f64 s2)
            val grads =
              if not needGrad orelse sigma0 <= 0.0 then []
              else [Tensor.full TensorDtype.f64 ([m, n], 2.0 * s2)]
          in
            (kMat, grads)
          end
      | White {noiseLevel, bounds} =>
          if not isSelf then
            (Tensor.zeros TensorDtype.f64 [m, n], [])
          else
            let
              val kMat = Tensor.mul (Tensor.identity TensorDtype.f64 m,
                           Tensor.scalar TensorDtype.f64 noiseLevel)
              val grads =
                if not needGrad orelse isFixedBounds bounds then []
                else [kMat]
            in
              (kMat, grads)
            end
      | Constant {constantValue, bounds} =>
          let
            val kMat = Tensor.full TensorDtype.f64 ([m, n], constantValue)
            val grads =
              if not needGrad orelse isFixedBounds bounds then []
              else [kMat]
          in
            (kMat, grads)
          end
      | Sum (k1, k2) =>
          let
            val (m1, g1) = evalKernelCore (isSelf, needGrad, k1, x, y)
            val (m2, g2) = evalKernelCore (isSelf, needGrad, k2, x, y)
          in
            (Tensor.add (m1, m2), g1 @ g2)
          end
      | Product (k1, k2) =>
          let
            val (m1, g1) = evalKernelCore (isSelf, needGrad, k1, x, y)
            val (m2, g2) = evalKernelCore (isSelf, needGrad, k2, x, y)
            val grads =
              if not needGrad then []
              else
                (List.map (fn g => Tensor.mul (g, m2)) g1) @
                (List.map (fn g => Tensor.mul (m1, g)) g2)
          in
            (Tensor.mul (m1, m2), grads)
          end
    end

  fun evalKernelSelfDiag (k : gp_kernel, x : Tensor.f64) : Tensor.f64 =
    let
      val (m, _) = case Tensor.shape x of [r, c] => (r, c) | _ => (0, 0)
    in
      case k of
        Rbf _ => Tensor.ones TensorDtype.f64 [m]
      | Matern _ => Tensor.ones TensorDtype.f64 [m]
      | RationalQuadratic _ => Tensor.ones TensorDtype.f64 [m]
      | ExpSineSquared _ => Tensor.ones TensorDtype.f64 [m]
      | DotProduct {sigma0} =>
          let
            val rowNormSq = Tensor.sum {axes = SOME [1], keepdims = false} (Tensor.mul (x, x))
          in
            if Real.== (sigma0, 0.0) then rowNormSq
            else Tensor.add (rowNormSq, Tensor.scalar TensorDtype.f64 (sigma0 * sigma0))
          end
      | White {noiseLevel, ...} => Tensor.full TensorDtype.f64 ([m], noiseLevel)
      | Constant {constantValue, ...} => Tensor.full TensorDtype.f64 ([m], constantValue)
      | Sum (k1, k2) => Tensor.add (evalKernelSelfDiag (k1, x), evalKernelSelfDiag (k2, x))
      | Product (k1, k2) => Tensor.mul (evalKernelSelfDiag (k1, x), evalKernelSelfDiag (k2, x))
    end

  fun evalKernel (k : gp_kernel) (x : Tensor.f64, y : Tensor.f64) : Tensor.f64 =
    let
      val (m1, p1) = MlMatrix.validateDense2d {allowNaN = false} x
      val (m2, p2) = MlMatrix.validateDense2d {allowNaN = false} y
      val () =
        if p1 <> p2 then
          MlError.fail (MlError.ShapeMismatch,
            "evalKernel feature count mismatch: " ^ Int.toString p1 ^
            " vs " ^ Int.toString p2)
        else
          ()
      val () = validateKernel (SOME p1, k)
      val () = checkMatrixBytes (m1, m2, "evalKernel")
    in
      #1 (evalKernelCore (false, false, k, x, y))
    end

  (* ---- Cholesky with Adaptive Jitter Fallback ---- *)

  fun addDiag (mat : Tensor.f64, d : real) : Tensor.f64 =
    if Real.== (d, 0.0) then mat
    else
      let
        val n = case Tensor.shape mat of [r, _] => r | _ => 0
        val mv = Tensor.toRealVector (Tensor.contiguous mat)
        val arr = RealArray.array (n * n, 0.0)
        val () = RealArray.copyVec {src = mv, dst = arr, di = 0}
        fun lp i =
          if i >= n then ()
          else
            let val idx = i * n + i
            in RealArray.update (arr, idx, RealArray.sub (arr, idx) + d); lp (i + 1) end
        val () = lp 0
      in
        Tensor.fromRealVector ([n, n], RealArray.vector arr)
      end

  fun choleskyWithJitter (mat : Tensor.f64, baseAlpha : real) : Tensor.f64 * real =
    let
      val n = case Tensor.shape mat of [r, _] => r | _ => 0
      val mBase = addDiag (mat, baseAlpha)
      fun tryChol (m : Tensor.f64) : Tensor.f64 option =
        SOME (Lapack.cholesky {uplo = Lapack.Lower} m)
        handle TensorError.TensorError {code = TensorError.NotPositiveDefinite, ...} => NONE
             | TensorError.TensorError {code = TensorError.SingularMatrix, ...} => NONE
    in
      case tryChol mBase of
        SOME lMat => (lMat, baseAlpha)
      | NONE =>
          let
            val mv = Tensor.toRealVector (Tensor.contiguous mBase)
            fun diagSum (i, acc) =
              if i >= n then acc
              else diagSum (i + 1, acc + RealVector.sub (mv, i * n + i))
            val meanDiag = if n > 0 then diagSum (0, 0.0) / Real.fromInt n else 1.0
            val scale =
              if Real.isFinite meanDiag andalso meanDiag > 1.0 then meanDiag else 1.0
            val jitters = [1.0e~10, 1.0e~8, 1.0e~6, 1.0e~4, 1.0e~2, 1.0e~1, 1.0]
            fun lp [] =
                  MlError.fail (MlError.SingularCovariance,
                    "Cholesky factorization failed even with adaptive diagonal jitter")
              | lp (j :: js) =
                  let
                    val jit = j * scale
                  in
                    case tryChol (addDiag (mBase, jit)) of
                      SOME lMat => (lMat, baseAlpha + jit)
                    | NONE => lp js
                  end
          in
            lp jitters
          end
    end

  fun logDetLowerHalf (lMat : Tensor.f64, n : int) : real =
    let
      val lv = Tensor.toRealVector (Tensor.contiguous lMat)
      fun lp (i, acc) =
        if i >= n then acc
        else lp (i + 1, acc + Math.ln (RealVector.sub (lv, i * n + i)))
    in
      lp (0, 0.0)
    end

  (* ---- Multi-Restart Box-Constrained L-BFGS-B Driver ---- *)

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

  fun optimizeHyperparams {
      kernel : gp_kernel,
      nRestarts : int,
      seed : Word64.word,
      evalObjGrad : gp_kernel * bool -> real * RealVector.vector
    } : gp_kernel * real =
    let
      val specs = collectParams kernel
      val d = List.length specs
    in
      if d = 0 then
        let
          val kerFixed = setParams (kernel, RealVector.fromList [])
          val (lml, _) = evalObjGrad (kerFixed, false)
        in
          (kerFixed, lml)
        end
      else
        let
          val theta0 = Tensor.fromRealVector ([d], RealVector.fromList (List.map #1 specs))
          val loTen = Tensor.fromRealVector ([d], RealVector.fromList (List.map #2 specs))
          val hiTen = Tensor.fromRealVector ([d], RealVector.fromList (List.map #3 specs))
          val loRv = Tensor.toRealVector loTen
          val hiRv = Tensor.toRealVector hiTen

          val cache : (RealVector.vector * real * RealVector.vector) option ref = ref NONE
          fun getCached (thTen : Tensor.f64, needG : bool) : real * RealVector.vector =
            let
              val thRv = Tensor.toRealVector (Tensor.contiguous thTen)
            in
              case !cache of
                SOME (prevRv, prevObj, prevGrad) =>
                  if sameRv (prevRv, thRv) andalso (not needG orelse RealVector.length prevGrad = d) then
                    (prevObj, prevGrad)
                  else
                    let
                      val ker = setParams (kernel, thRv)
                      val (lml, gRv) = evalObjGrad (ker, needG)
                      val obj = ~lml
                      val negG = RealVector.map ~ gRv
                      val () = cache := SOME (thRv, obj, negG)
                    in
                      (obj, negG)
                    end
              | NONE =>
                  let
                    val ker = setParams (kernel, thRv)
                    val (lml, gRv) = evalObjGrad (ker, needG)
                    val obj = ~lml
                    val negG = RealVector.map ~ gRv
                    val () = cache := SOME (thRv, obj, negG)
                  in
                    (obj, negG)
                  end
            end

          fun objFn th = #1 (getCached (th, true))
          fun gradFn th = Tensor.fromRealVector ([d], #2 (getCached (th, true)))

          val (lml0, _) = evalObjGrad (kernel, false)
          val bestKernel = ref kernel
          val bestLml = ref lml0

          val loVec = Vector.tabulate (d, fn i =>
            let val x = RealVector.sub (loRv, i)
            in if Real.== (x, Real.negInf) then NONE else SOME x end)
          val hiVec = Vector.tabulate (d, fn i =>
            let val x = RealVector.sub (hiRv, i)
            in if Real.== (x, Real.posInf) then NONE else SOME x end)

          fun tryCandidate (thInit : Tensor.f64) : unit =
            let
              val optRes =
                SOME (TensorOptimize.lbfgsB {
                  objective = objFn,
                  grad = gradFn,
                  initial = thInit,
                  lower = loVec,
                  upper = hiVec,
                  historySize = 10,
                  gradTol = 1.0e~6,
                  stepTol = 1.0e~12,
                  maxIter = 200
                })
                handle MathError.Error _ => NONE
                     | TensorError.TensorError _ => NONE
                     | MlError.MlError _ => NONE
            in
              case optRes of
                NONE => ()
              | SOME res =>
                  let
                    val thFinal = Tensor.toRealVector (Tensor.contiguous (#params res))
                    val kerCand = setParams (kernel, thFinal)
                    val lmlCand = #1 (evalObjGrad (kerCand, false))
                      handle MlError.MlError _ => Real.negInf
                  in
                    if Real.isFinite lmlCand andalso lmlCand > !bestLml then
                      (bestKernel := kerCand; bestLml := lmlCand)
                    else
                      ()
                  end
            end

          val () = tryCandidate theta0

          val g0 = Random.fromSeed seed
          fun runRestarts (r : int, g : Random.gen) : unit =
            if r >= nRestarts then ()
            else
              let
                fun drawTheta (i : int, gCur : Random.gen, accRev : real list) =
                  if i >= d then (RealVector.fromList (List.rev accRev), gCur)
                  else
                    let
                      val (u, gNext) = Random.real gCur
                      val li = RealVector.sub (loRv, i)
                      val hi = RealVector.sub (hiRv, i)
                      val v = li + u * (hi - li)
                    in
                      drawTheta (i + 1, gNext, v :: accRev)
                    end
                val (thRv, gNext) = drawTheta (0, g, [])
                val () = tryCandidate (Tensor.fromRealVector ([d], thRv))
              in
                runRestarts (r + 1, gNext)
              end
          val () = runRestarts (0, g0)
        in
          (!bestKernel, !bestLml)
        end
    end

  (* ---- Gaussian Process Regressor (GPR) ---- *)

  fun evalGprLmlAndGrad (xTrain : Tensor.f64, yNorm : Tensor.f64, n : int, baseAlpha : real)
                        (ker : gp_kernel, needGrad : bool) : real * RealVector.vector =
    let
      val (kMat, dKs) = evalKernelCore (true, needGrad, ker, xTrain, xTrain)
      val (lMat, _) = choleskyWithJitter (kMat, baseAlpha)
      val alphaVec = Lapack.choleskySolve {uplo = Lapack.Lower} (lMat, yNorm)
      val yRv = Tensor.toRealVector (Tensor.contiguous yNorm)
      val aRv = Tensor.toRealVector (Tensor.contiguous alphaVec)
      val lml =
        ~0.5 * dotRv (yRv, aRv)
        - logDetLowerHalf (lMat, n)
        - 0.5 * Real.fromInt n * Math.ln (2.0 * Math.pi)
    in
      if not needGrad then
        (lml, RealVector.fromList [])
      else
        let
          val kInv = Lapack.choleskyInv {uplo = Lapack.Lower} lMat
          val kInvRv = Tensor.toRealVector (Tensor.contiguous kInv)
          val wArr = RealArray.array (n * n, 0.0)
          fun fillW i =
            if i >= n then ()
            else
              let
                val ai = RealVector.sub (aRv, i)
                val base = i * n
                fun fillJ j =
                  if j >= n then ()
                  else
                    (RealArray.update (wArr, base + j,
                       ai * RealVector.sub (aRv, j) - RealVector.sub (kInvRv, base + j));
                     fillJ (j + 1))
              in
                fillJ 0;
                fillW (i + 1)
              end
          val () = fillW 0
          val wRv = RealArray.vector wArr
          val gradVec = RealVector.fromList (List.map (fn gMat =>
            0.5 * dotRv (wRv, Tensor.toRealVector (Tensor.contiguous gMat))) dKs)
        in
          (lml, gradVec)
        end
    end

  fun fitGpr ({kernel, alpha, nRestartsOptimizer, normalizeY, seed} : gpr_config)
             (x : Tensor.f64, y : Tensor.f64) : gpr_model =
    let
      val (n, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val () = MlMatrix.validateTarget1d (n, y)
      val () =
        if not (Real.isFinite alpha) orelse alpha < 0.0 then
          MlError.fail (MlError.InvalidConfig, "alpha must be finite and >= 0.0")
        else if nRestartsOptimizer < 0 then
          MlError.fail (MlError.InvalidConfig, "nRestartsOptimizer must be >= 0")
        else if nRestartsOptimizer > #maxIter MlError.defaultLimits then
          MlError.fail (MlError.LimitExceeded, "nRestartsOptimizer exceeds defaultLimits.maxIter")
        else
          ()
      val () = validateKernel (SOME p, kernel)
      val () = checkMatrixBytes (n, n, "fitGpr")
      val xC = Tensor.contiguous x
      val yC = Tensor.contiguous y
      val (yMean, yStd, yNorm) =
        if not normalizeY then
          (0.0, 1.0, yC)
        else
          let
            val mu = Tensor.item (Tensor.mean {axes = NONE, keepdims = false} yC)
            val sdRaw = Tensor.item (Tensor.std {axes = NONE, keepdims = false, ddof = 0} yC)
            val sd = if sdRaw > 0.0 then sdRaw else 1.0
            val yN = Tensor.div (
              Tensor.sub (yC, Tensor.scalar TensorDtype.f64 mu),
              Tensor.scalar TensorDtype.f64 sd)
          in
            (mu, sd, yN)
          end
      val (optKernel, _) = optimizeHyperparams {
        kernel = kernel,
        nRestarts = nRestartsOptimizer,
        seed = seed,
        evalObjGrad = evalGprLmlAndGrad (xC, yNorm, n, alpha)
      }
      val (kFinal, _) = evalKernelCore (true, false, optKernel, xC, xC)
      val (lFinal, _) = choleskyWithJitter (kFinal, alpha)
      val alphaFinal = Lapack.choleskySolve {uplo = Lapack.Lower} (lFinal, yNorm)
      val yRv = Tensor.toRealVector yNorm
      val aRv = Tensor.toRealVector (Tensor.contiguous alphaFinal)
      val lmlFinal =
        ~0.5 * dotRv (yRv, aRv)
        - logDetLowerHalf (lFinal, n)
        - 0.5 * Real.fromInt n * Math.ln (2.0 * Math.pi)
    in
      {
        xTrain = xC,
        alpha = alphaFinal,
        choleskyL = lFinal,
        kernel = optKernel,
        yMean = yMean,
        yStd = yStd,
        lml = lmlFinal
      }
    end

  fun predictGpr {returnStd : bool, returnCov : bool}
                 (model : gpr_model) (x : Tensor.f64)
      : {mean : Tensor.f64, std : Tensor.f64 option, cov : Tensor.f64 option} =
    let
      val xTrain = #xTrain model
      val (n, pTrain) = case Tensor.shape xTrain of [r, c] => (r, c) | _ => (0, 0)
      val (m, pIn) = MlMatrix.validateDense2d {allowNaN = false} x
      val () =
        if pIn <> pTrain then
          MlError.fail (MlError.ShapeMismatch,
            "predictGpr expected " ^ Int.toString pTrain ^
            " features, got " ^ Int.toString pIn)
        else
          ()
      val () = checkMatrixBytes (m, n, "predictGpr")
      val () = if returnCov then checkMatrixBytes (m, m, "predictGpr covariance") else ()
      val kStar = #1 (evalKernelCore (false, false, #kernel model, x, xTrain))
      val meanNorm = Blas.mv (kStar, #alpha model)
      val yMean = #yMean model
      val yStd = #yStd model
      val mean =
        if Real.== (yMean, 0.0) andalso Real.== (yStd, 1.0) then meanNorm
        else Tensor.add (
          Tensor.mul (meanNorm, Tensor.scalar TensorDtype.f64 yStd),
          Tensor.scalar TensorDtype.f64 yMean)
    in
      if not returnStd andalso not returnCov then
        {mean = mean, std = NONE, cov = NONE}
      else
        let
          val vMat = Lapack.solveTriangular {
            uplo = Lapack.Lower, trans = Blas.NoTrans, unitDiag = false
          } (#choleskyL model, Tensor.transpose2d kStar)
          val vRv = Tensor.toRealVector (Tensor.contiguous vMat)
        in
          if returnCov then
            let
              val kSS = #1 (evalKernelCore (true, false, #kernel model, x, x))
              val covRaw = Blas.gemm {
                transA = Blas.Trans, transB = Blas.NoTrans,
                alpha = ~1.0, a = vMat, b = vMat, beta = 1.0, c = SOME kSS
              }
              val covSym = Tensor.mul (
                Tensor.add (covRaw, Tensor.transpose2d covRaw),
                Tensor.scalar TensorDtype.f64 0.5)
              val cov =
                if Real.== (yStd, 1.0) then covSym
                else Tensor.mul (covSym, Tensor.scalar TensorDtype.f64 (yStd * yStd))
              val stdOpt =
                if not returnStd then NONE
                else
                  let
                    val covRv = Tensor.toRealVector (Tensor.contiguous cov)
                    val stdVec = RealVector.tabulate (m, fn j =>
                      let val d = clampNonNegVar (RealVector.sub (covRv, j * m + j))
                      in if Real.isNan d then d else Math.sqrt d end)
                  in
                    SOME (Tensor.fromRealVector ([m], stdVec))
                  end
            in
              {mean = mean, std = stdOpt, cov = SOME cov}
            end
          else
            let
              val diagSS = Tensor.toRealVector (evalKernelSelfDiag (#kernel model, x))
              val stdVec = RealVector.tabulate (m, fn j =>
                let
                  fun sumSq (i, acc) =
                    if i >= n then acc
                    else
                      let val vij = RealVector.sub (vRv, i * m + j)
                      in sumSq (i + 1, acc + vij * vij) end
                  val vRaw = clampNonNegVar (RealVector.sub (diagSS, j) - sumSq (0, 0.0))
                  val sNorm = if Real.isNan vRaw then vRaw else Math.sqrt vRaw
                in
                  yStd * sNorm
                end)
            in
              {mean = mean, std = SOME (Tensor.fromRealVector ([m], stdVec)), cov = NONE}
            end
        end
    end

  fun sampleGpr (model : gpr_model) {x : Tensor.f64, nSamples : int, seed : Word64.word} : Tensor.f64 =
    let
      val () =
        if nSamples < 1 then
          MlError.fail (MlError.InvalidConfig, "nSamples must be >= 1")
        else
          ()
      val (mIn, _) = MlMatrix.validateDense2d {allowNaN = false} x
      val () = checkMatrixBytes (mIn, nSamples, "sampleGpr")
      val {mean, cov = covOpt, ...} =
        predictGpr {returnStd = false, returnCov = true} model x
      val cov = valOf covOpt
      val m = Tensor.size mean
      val (lPost, _) = choleskyWithJitter (cov, 1.0e~12)
      val (zMat, _) = Tensor.randNormal {mean = 0.0, std = 1.0} [m, nSamples] (Random.fromSeed seed)
      val centered = Blas.gemm {
        transA = Blas.NoTrans, transB = Blas.NoTrans,
        alpha = 1.0, a = lPost, b = zMat, beta = 0.0, c = NONE
      }
      val meanCol = Tensor.reshape (mean, [m, 1])
    in
      Tensor.add (meanCol, centered)
    end

  fun gprLogMarginalLikelihood (model : gpr_model) : real = #lml model

  fun gprKernel (model : gpr_model) : gp_kernel = #kernel model

  fun gprInfo (model : gpr_model) = {
    xTrain = #xTrain model,
    alpha = #alpha model,
    choleskyL = #choleskyL model,
    kernel = #kernel model,
    yMean = #yMean model,
    yStd = #yStd model
  }

  fun fromGprSpec {xTrain, alpha, choleskyL, kernel, yMean, yStd} : gpr_model =
    let
      val (n, p) = MlMatrix.validateDense2d {allowNaN = false} xTrain
      val () = MlMatrix.validateTarget1d (n, alpha)
      val () =
        case Tensor.shape choleskyL of
          [r, c] =>
            if r <> n orelse c <> n then
              MlError.fail (MlError.ShapeMismatch,
                "choleskyL shape must be [" ^ Int.toString n ^ ", " ^ Int.toString n ^ "]")
            else
              ()
        | _ => MlError.fail (MlError.ShapeMismatch, "choleskyL must be 2-D")
      val lC = Tensor.contiguous choleskyL
      val lRv = Tensor.toRealVector lC
      val () =
        let
          fun chk i =
            if i >= n * n then ()
            else if not (Real.isFinite (RealVector.sub (lRv, i))) then
              MlError.fail (MlError.NonFiniteInput, "choleskyL contains non-finite value")
            else
              chk (i + 1)
          fun chkDiag i =
            if i >= n then ()
            else if RealVector.sub (lRv, i * n + i) <= 0.0 then
              MlError.fail (MlError.SingularCovariance,
                "choleskyL diagonal must be strictly positive")
            else
              chkDiag (i + 1)
        in
          chk 0;
          chkDiag 0
        end
      val () = validateKernel (SOME p, kernel)
      val () =
        if not (Real.isFinite yMean) orelse not (Real.isFinite yStd) orelse yStd <= 0.0 then
          MlError.fail (MlError.InvalidInput, "yMean must be finite and yStd must be finite > 0")
        else
          ()
      val alphaC = Tensor.contiguous alpha
      val ltAlpha = Blas.trmv {
        uplo = Blas.Lower, trans = Blas.Trans, diag = Blas.NonUnit
      } (lC, alphaC)
      val ltAlphaRv = Tensor.toRealVector ltAlpha
      val lml =
        ~0.5 * dotRv (ltAlphaRv, ltAlphaRv)
        - logDetLowerHalf (lC, n)
        - 0.5 * Real.fromInt n * Math.ln (2.0 * Math.pi)
    in
      {
        xTrain = Tensor.contiguous xTrain,
        alpha = alphaC,
        choleskyL = lC,
        kernel = kernel,
        yMean = yMean,
        yStd = yStd,
        lml = lml
      }
    end

  (* ---- Gaussian Process Classifier (GPC Laplace Approximation) ---- *)

  val invSqrtPi : real = 1.0 / Math.sqrt Math.pi
  val {nodes = gh15Nodes, weights = gh15RawWeights} = Integrate.gaussHermite 15
  val gh15Weights : RealVector.vector =
    RealVector.map (fn w => w * invSqrtPi) gh15RawWeights

  fun ghLogisticProb (mean : real, var : real) : real =
    if Real.isNan mean orelse Real.isNan var then 0.0 / 0.0
    else if var <= 1.0e~14 then sigmoid mean
    else
      let
        val scale = Math.sqrt (2.0 * var)
        val m = RealVector.length gh15Nodes
        fun lp (i, acc) =
          if i >= m then acc
          else
            let
              val z = mean + scale * RealVector.sub (gh15Nodes, i)
            in
              lp (i + 1, acc + RealVector.sub (gh15Weights, i) * sigmoid z)
            end
        val p = lp (0, 0.0)
      in
        clamp (p, 0.0, 1.0)
      end

  fun formStabilizedB (kRv : RealVector.vector, swRv : RealVector.vector, n : int) : Tensor.f64 =
    let
      val bArr = RealArray.array (n * n, 0.0)
      fun lpI i =
        if i >= n then ()
        else
          let
            val swi = RealVector.sub (swRv, i)
            val base = i * n
            fun lpJ j =
              if j >= n then ()
              else
                let
                  val v = swi * RealVector.sub (kRv, base + j) * RealVector.sub (swRv, j)
                  val entry = if i = j then 1.0 + v else v
                in
                  RealArray.update (bArr, base + j, entry);
                  lpJ (j + 1)
                end
          in
            lpJ 0;
            lpI (i + 1)
          end
      val () = lpI 0
    in
      Tensor.fromRealVector ([n, n], RealArray.vector bArr)
    end

  fun laplaceMode (kMat : Tensor.f64, y01Rv : RealVector.vector, n : int, maxIter : int)
      : {fHat : Tensor.f64, piHat : Tensor.f64, sqrtW : Tensor.f64,
         choleskyL : Tensor.f64, aVec : Tensor.f64, lml : real} =
    let
      val kRv = Tensor.toRealVector (Tensor.contiguous kMat)

      fun logLikSum (fRv : RealVector.vector) : real =
        let
          fun lp (i, acc) =
            if i >= n then acc
            else
              let
                val yi = RealVector.sub (y01Rv, i)
                val fi = RealVector.sub (fRv, i)
              in
                lp (i + 1, acc + yi * fi - softplus fi)
              end
        in
          lp (0, 0.0)
        end

      fun computeState (fRv : RealVector.vector) =
        let
          val piArr = RealArray.array (n, 0.0)
          val wArr = RealArray.array (n, 0.0)
          val swArr = RealArray.array (n, 0.0)
          fun lp i =
            if i >= n then ()
            else
              let
                val p = sigmoid (RealVector.sub (fRv, i))
                val wi = p * (1.0 - p)
              in
                RealArray.update (piArr, i, p);
                RealArray.update (wArr, i, wi);
                RealArray.update (swArr, i, Math.sqrt (Real.max (0.0, wi)));
                lp (i + 1)
              end
          val () = lp 0
          val piRv = RealArray.vector piArr
          val wRv = RealArray.vector wArr
          val swRv = RealArray.vector swArr
          val bMat = formStabilizedB (kRv, swRv, n)
          val (lMat, _) = choleskyWithJitter (bMat, 0.0)
        in
          (piRv, wRv, swRv, lMat)
        end

      fun newtonLoop (iter : int, fTen : Tensor.f64, aCurTen : Tensor.f64, psiCur : real) =
        if iter >= maxIter then (fTen, aCurTen)
        else
          let
            val fRv = Tensor.toRealVector (Tensor.contiguous fTen)
            val aCurRv = Tensor.toRealVector (Tensor.contiguous aCurTen)
            val (piRv, wRv, swRv, lMat) = computeState fRv
            val bVec = Tensor.fromRealVector ([n], RealVector.tabulate (n, fn i =>
              RealVector.sub (wRv, i) * RealVector.sub (fRv, i) +
              (RealVector.sub (y01Rv, i) - RealVector.sub (piRv, i))))
            val kb = Blas.mv (kMat, bVec)
            val kbRv = Tensor.toRealVector (Tensor.contiguous kb)
            val swKb = Tensor.fromRealVector ([n], RealVector.tabulate (n, fn i =>
              RealVector.sub (swRv, i) * RealVector.sub (kbRv, i)))
            val zTen = Lapack.choleskySolve {uplo = Lapack.Lower} (lMat, swKb)
            val zRv = Tensor.toRealVector (Tensor.contiguous zTen)
            val bRv = Tensor.toRealVector bVec
            val aNewRv = RealVector.tabulate (n, fn i =>
              RealVector.sub (bRv, i) - RealVector.sub (swRv, i) * RealVector.sub (zRv, i))
            val aNewTen = Tensor.fromRealVector ([n], aNewRv)
            val fNewTen = Blas.mv (kMat, aNewTen)
            val fNewRv = Tensor.toRealVector (Tensor.contiguous fNewTen)

            fun backtrack (step : int, t : real) =
              let
                val fTryRv =
                  if Real.== (t, 1.0) then fNewRv
                  else RealVector.tabulate (n, fn i =>
                    (1.0 - t) * RealVector.sub (fRv, i) + t * RealVector.sub (fNewRv, i))
                val aTryRv =
                  if Real.== (t, 1.0) then aNewRv
                  else RealVector.tabulate (n, fn i =>
                    (1.0 - t) * RealVector.sub (aCurRv, i) + t * RealVector.sub (aNewRv, i))
                val psiTry = logLikSum fTryRv - 0.5 * dotRv (aTryRv, fTryRv)
              in
                if Real.isFinite psiTry andalso (psiTry >= psiCur - 1.0e~12 orelse step >= 10) then
                  (Tensor.fromRealVector ([n], fTryRv),
                   Tensor.fromRealVector ([n], aTryRv),
                   psiTry,
                   fTryRv)
                else
                  backtrack (step + 1, 0.5 * t)
              end

            val (fNextTen, aNextTen, psiNext, fNextRv) = backtrack (0, 1.0)
            fun maxDiff (i, mx) =
              if i >= n then mx
              else maxDiff (i + 1, Real.max (mx,
                Real.abs (RealVector.sub (fNextRv, i) - RealVector.sub (fRv, i))))
            val diff = maxDiff (0, 0.0)
          in
            if diff < 1.0e~9 then (fNextTen, aNextTen)
            else newtonLoop (iter + 1, fNextTen, aNextTen, psiNext)
          end

      val f0 = Tensor.zeros TensorDtype.f64 [n]
      val a0 = Tensor.zeros TensorDtype.f64 [n]
      val psi0 = logLikSum (Tensor.toRealVector f0)
      val (fHat, aHatTen) = newtonLoop (0, f0, a0, psi0)
      val fHatRv = Tensor.toRealVector (Tensor.contiguous fHat)
      val aHatRv = Tensor.toRealVector (Tensor.contiguous aHatTen)
      val (piRv, _, swRv, lMat) = computeState fHatRv
      val lml =
        ~0.5 * dotRv (aHatRv, fHatRv)
        + logLikSum fHatRv
        - logDetLowerHalf (lMat, n)
    in
      {
        fHat = fHat,
        piHat = Tensor.fromRealVector ([n], piRv),
        sqrtW = Tensor.fromRealVector ([n], swRv),
        choleskyL = lMat,
        aVec = aHatTen,
        lml = lml
      }
    end

  fun evalGpcLmlAndGrad (xTrain : Tensor.f64, y01Rv : RealVector.vector,
                         n : int, maxIterPredict : int)
                        (ker : gp_kernel, needGrad : bool) : real * RealVector.vector =
    let
      val (kMat, dKs) = evalKernelCore (true, needGrad, ker, xTrain, xTrain)
      val {piHat, sqrtW, choleskyL, aVec, lml, ...} =
        laplaceMode (kMat, y01Rv, n, maxIterPredict)
    in
      if not needGrad then
        (lml, RealVector.fromList [])
      else
        let
          val kRv = Tensor.toRealVector (Tensor.contiguous kMat)
          val piRv = Tensor.toRealVector (Tensor.contiguous piHat)
          val swRv = Tensor.toRealVector (Tensor.contiguous sqrtW)
          val aRv = Tensor.toRealVector (Tensor.contiguous aVec)
          val bInv = Lapack.choleskyInv {uplo = Lapack.Lower} choleskyL
          val bInvRv = Tensor.toRealVector (Tensor.contiguous bInv)

          (* R = W^{1/2} * B^{-1} * W^{1/2} *)
          val rArr = RealArray.array (n * n, 0.0)
          val swKArr = RealArray.array (n * n, 0.0)
          fun fillR i =
            if i >= n then ()
            else
              let
                val swi = RealVector.sub (swRv, i)
                val base = i * n
                fun fillJ j =
                  if j >= n then ()
                  else
                    (RealArray.update (rArr, base + j,
                       swi * RealVector.sub (bInvRv, base + j) * RealVector.sub (swRv, j));
                     RealArray.update (swKArr, base + j,
                       swi * RealVector.sub (kRv, base + j));
                     fillJ (j + 1))
              in
                fillJ 0;
                fillR (i + 1)
              end
          val () = fillR 0
          val rMat = Tensor.fromRealVector ([n, n], RealArray.vector rArr)
          val rRv = Tensor.toRealVector rMat
          val swKMat = Tensor.fromRealVector ([n, n], RealArray.vector swKArr)
          val cMat = Lapack.solveTriangular {
            uplo = Lapack.Lower, trans = Blas.NoTrans, unitDiag = false
          } (choleskyL, swKMat)
          val cRv = Tensor.toRealVector (Tensor.contiguous cMat)

          val s2Arr = RealArray.array (n, 0.0)
          fun fillS2 i =
            if i >= n then ()
            else
              let
                fun colSq (r, acc) =
                  if r >= n then acc
                  else
                    let val v = RealVector.sub (cRv, r * n + i)
                    in colSq (r + 1, acc + v * v) end
                val diagInv = RealVector.sub (kRv, i * n + i) - colSq (0, 0.0)
                val p = RealVector.sub (piRv, i)
                val d3 = p * (1.0 - p) * (1.0 - 2.0 * p)
              in
                RealArray.update (s2Arr, i, ~0.5 * diagInv * d3);
                fillS2 (i + 1)
              end
          val () = fillS2 0
          val s2Ten = Tensor.fromRealVector ([n], RealArray.vector s2Arr)
          val s2Rv = Tensor.toRealVector s2Ten
          val kS2 = Blas.mv (kMat, s2Ten)
          val rKS2 = Blas.mv (rMat, kS2)
          val rKS2Rv = Tensor.toRealVector (Tensor.contiguous rKS2)
          val s3Rv = RealVector.tabulate (n, fn i =>
            RealVector.sub (s2Rv, i) - RealVector.sub (rKS2Rv, i))

          (* Combine explicit trace term and implicit fHat term into symmetric weight matrix *)
          val wArr = RealArray.array (n * n, 0.0)
          fun fillW i =
            if i >= n then ()
            else
              let
                val ai = RealVector.sub (aRv, i)
                val s3i = RealVector.sub (s3Rv, i)
                val base = i * n
                fun fillJ j =
                  if j >= n then ()
                  else
                    let
                      val aj = RealVector.sub (aRv, j)
                      val s3j = RealVector.sub (s3Rv, j)
                      val v = 0.5 * (ai * aj - RealVector.sub (rRv, base + j))
                              + 0.5 * (s3i * aj + ai * s3j)
                    in
                      RealArray.update (wArr, base + j, v);
                      fillJ (j + 1)
                    end
              in
                fillJ 0;
                fillW (i + 1)
              end
          val () = fillW 0
          val wRv = RealArray.vector wArr
          val gradVec = RealVector.fromList (List.map (fn gMat =>
            dotRv (wRv, Tensor.toRealVector (Tensor.contiguous gMat))) dKs)
        in
          (lml, gradVec)
        end
    end

  fun fitBinaryGpc (kernel : gp_kernel, maxIterPredict : int, nRestartsOptimizer : int,
                    seed : Word64.word, xC : Tensor.f64, y01Rv : RealVector.vector, n : int)
      : binary_gpc_state =
    let
      val (optKernel, _) = optimizeHyperparams {
        kernel = kernel,
        nRestarts = nRestartsOptimizer,
        seed = seed,
        evalObjGrad = evalGpcLmlAndGrad (xC, y01Rv, n, maxIterPredict)
      }
      val (kFinal, _) = evalKernelCore (true, false, optKernel, xC, xC)
      val {piHat, sqrtW, choleskyL, aVec, lml, ...} =
        laplaceMode (kFinal, y01Rv, n, maxIterPredict)
    in
      {
        xTrain = xC,
        kernel = optKernel,
        piHat = piHat,
        sqrtW = sqrtW,
        choleskyL = choleskyL,
        aVec = aVec,
        lml = lml
      }
    end

  fun fitGpc ({kernel, maxIterPredict, nRestartsOptimizer, seed} : gpc_config)
             (x : Tensor.f64, y : Tensor.i64) : gpc_model =
    let
      val (n, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val {classes, ...} = MlMatrix.validateLabels (n, y)
      val nClasses = Tensor.size classes
      val () =
        if nClasses < 2 then
          MlError.fail (MlError.InvalidLabel,
            "GaussianProcessClassifier requires at least 2 distinct classes")
        else if maxIterPredict < 1 then
          MlError.fail (MlError.InvalidConfig, "maxIterPredict must be >= 1")
        else if maxIterPredict > #maxIter MlError.defaultLimits then
          MlError.fail (MlError.LimitExceeded, "maxIterPredict exceeds defaultLimits.maxIter")
        else if nRestartsOptimizer < 0 then
          MlError.fail (MlError.InvalidConfig, "nRestartsOptimizer must be >= 0")
        else if nRestartsOptimizer > #maxIter MlError.defaultLimits then
          MlError.fail (MlError.LimitExceeded, "nRestartsOptimizer exceeds defaultLimits.maxIter")
        else
          ()
      val () = validateKernel (SOME p, kernel)
      val () = checkMatrixBytes (n, n, "fitGpc")
      val xC = Tensor.contiguous x
      val cv = Tensor.toVector classes
      val yv = Tensor.toVector y
    in
      if nClasses = 2 then
        let
          val c1 = Vector.sub (cv, 1)
          val y01Rv = RealVector.tabulate (n, fn i =>
            if Vector.sub (yv, i) = c1 then 1.0 else 0.0)
          val st = fitBinaryGpc (kernel, maxIterPredict, nRestartsOptimizer, seed, xC, y01Rv, n)
        in
          {classes = classes, nFeatures = p, repr = BinaryGpc st}
        end
      else
        let
          val g0 = Random.fromSeed seed
          fun fitAll (c : int, g : Random.gen, accRev : binary_gpc_state list) =
            if c >= nClasses then Vector.fromList (List.rev accRev)
            else
              let
                val (gChild, gNext) = Random.split g
                val (sWord, _) = Random.word64 gChild
                val cc = Vector.sub (cv, c)
                val y01Rv = RealVector.tabulate (n, fn i =>
                  if Vector.sub (yv, i) = cc then 1.0 else 0.0)
                val st = fitBinaryGpc (kernel, maxIterPredict, nRestartsOptimizer, sWord, xC, y01Rv, n)
              in
                fitAll (c + 1, gNext, st :: accRev)
              end
          val states = fitAll (0, g0, [])
        in
          {classes = classes, nFeatures = p, repr = OvrGpc states}
        end
    end

  fun predictBinaryPosProba (st : binary_gpc_state, x : Tensor.f64, m : int) : RealVector.vector =
    let
      val xTrain = #xTrain st
      val n = case Tensor.shape xTrain of [r, _] => r | _ => 0
      val () = checkMatrixBytes (n, m, "predictProbaGpc")
      val kStar = #1 (evalKernelCore (false, false, #kernel st, xTrain, x))
      val kStarRv = Tensor.toRealVector (Tensor.contiguous kStar)
      val fMean = Blas.mv (Tensor.transpose2d kStar, #aVec st)
      val fMeanRv = Tensor.toRealVector (Tensor.contiguous fMean)
      val swRv = Tensor.toRealVector (Tensor.contiguous (#sqrtW st))
      val swKStarArr = RealArray.array (n * m, 0.0)
      fun fillI i =
        if i >= n then ()
        else
          let
            val swi = RealVector.sub (swRv, i)
            val base = i * m
            fun fillJ j =
              if j >= m then ()
              else
                (RealArray.update (swKStarArr, base + j,
                   swi * RealVector.sub (kStarRv, base + j));
                 fillJ (j + 1))
          in
            fillJ 0;
            fillI (i + 1)
          end
      val () = fillI 0
      val swKStar = Tensor.fromRealVector ([n, m], RealArray.vector swKStarArr)
      val vMat = Lapack.solveTriangular {
        uplo = Lapack.Lower, trans = Blas.NoTrans, unitDiag = false
      } (#choleskyL st, swKStar)
      val vRv = Tensor.toRealVector (Tensor.contiguous vMat)
      val diagSS = Tensor.toRealVector (evalKernelSelfDiag (#kernel st, x))
    in
      RealVector.tabulate (m, fn j =>
        let
          fun sumSq (i, acc) =
            if i >= n then acc
            else
              let val vij = RealVector.sub (vRv, i * m + j)
              in sumSq (i + 1, acc + vij * vij) end
          val fVar = clampNonNegVar (RealVector.sub (diagSS, j) - sumSq (0, 0.0))
        in
          ghLogisticProb (RealVector.sub (fMeanRv, j), fVar)
        end)
    end

  fun predictProbaGpc (model : gpc_model) (x : Tensor.f64) : Tensor.f64 =
    let
      val (m, pIn) = MlMatrix.validateDense2d {allowNaN = false} x
      val pTrain = #nFeatures model
      val () =
        if pIn <> pTrain then
          MlError.fail (MlError.ShapeMismatch,
            "predictProbaGpc expected " ^ Int.toString pTrain ^
            " features, got " ^ Int.toString pIn)
        else
          ()
    in
      case #repr model of
        BinaryGpc st =>
          let
            val p1 = predictBinaryPosProba (st, x, m)
            val out = RealArray.array (m * 2, 0.0)
            fun lp j =
              if j >= m then ()
              else
                let val pv = RealVector.sub (p1, j)
                in
                  RealArray.update (out, j * 2, 1.0 - pv);
                  RealArray.update (out, j * 2 + 1, pv);
                  lp (j + 1)
                end
            val () = lp 0
          in
            Tensor.fromRealVector ([m, 2], RealArray.vector out)
          end
      | OvrGpc states =>
          let
            val k = Vector.length states
            val cols = Vector.map (fn st => predictBinaryPosProba (st, x, m)) states
            val out = RealArray.array (m * k, 0.0)
            fun lpR i =
              if i >= m then ()
              else
                let
                  val base = i * k
                  fun sumCols (c, s) =
                    if c >= k then s
                    else
                      let val v = RealVector.sub (Vector.sub (cols, c), i)
                      in
                        RealArray.update (out, base + c, v);
                        sumCols (c + 1, s + v)
                      end
                  val tot = sumCols (0, 0.0)
                  val uniform = 1.0 / Real.fromInt k
                  fun normC c =
                    if c >= k then ()
                    else
                      (RealArray.update (out, base + c,
                         if tot <= 0.0 then uniform
                         else RealArray.sub (out, base + c) / tot);
                       normC (c + 1))
                in
                  normC 0;
                  lpR (i + 1)
                end
            val () = lpR 0
          in
            Tensor.fromRealVector ([m, k], RealArray.vector out)
          end
    end

  fun predictGpc (model : gpc_model) (x : Tensor.f64) : Tensor.i64 =
    let
      val probs = predictProbaGpc model x
      val (m, k) = case Tensor.shape probs of [r, c] => (r, c) | _ => (0, 0)
      val pv = Tensor.toRealVector (Tensor.contiguous probs)
      val cv = Tensor.toVector (#classes model)
      val out = Vector.tabulate (m, fn i =>
        let
          val base = i * k
          fun best (c, bc, bv) =
            if c >= k then Vector.sub (cv, bc)
            else
              let val v = RealVector.sub (pv, base + c)
              in if v > bv then best (c + 1, c, v) else best (c + 1, bc, bv) end
        in
          best (1, 0, RealVector.sub (pv, base))
        end)
    in
      Tensor.fromVector TensorDtype.i64 ([m], out)
    end

  (* ---- MlPipe Adapters ---- *)

  fun asGpr (cfg : gpr_config) : MlPipe.regressor_spec =
    {
      name = "GaussianProcessRegressor",
      fit = fn (x, y, _) =>
        let
          val model = fitGpr cfg (x, y)
        in
          {
            name = "GaussianProcessRegressor",
            predict = fn xIn => #mean (predictGpr {returnStd = false, returnCov = false} model xIn)
          }
        end
    }

  fun asGpc (cfg : gpc_config) : MlPipe.classifier_spec =
    {
      name = "GaussianProcessClassifier",
      fit = fn (x, y, _) =>
        let
          val model = fitGpc cfg (x, y)
        in
          {
            name = "GaussianProcessClassifier",
            classes = #classes model,
            predict = predictGpc model,
            predictProba = SOME (predictProbaGpc model),
            decisionFunction = NONE
          }
        end
    }
end
