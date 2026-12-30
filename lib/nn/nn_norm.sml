(* Differentiable normalization layers (`BatchNorm1d`/`2d`, `LayerNorm`,
   `RMSNorm`, `GroupNorm`, `InstanceNorm`) with fused analytic VJPs.

   Implements: NN_NORM *)
structure NnNorm :> NN_NORM =
struct
  structure A = Autograd
  structure D = TensorDtype

  fun scalarOf (dt : 'a D.dtype, r : real) : 'a =
    Tensor.item (Tensor.cast dt (Tensor.scalar D.f64 r))

  fun checkFloat (opName : string, x : 'a A.var) : unit =
    if D.isFloat (D.id (A.dtype x)) then ()
    else NnError.dtypeError (opName, "expected float tensor, got " ^ D.name (A.dtype x))

  fun checkSameDtypeVar (opName : string, dt : 'a D.dtype, v : 'a A.var) : unit =
    if D.id dt = D.id (A.dtype v) then ()
    else NnError.dtypeError (opName, "dtype mismatch")

  fun checkSameDtypeTensor (opName : string, dt : 'a D.dtype, t : 'a Tensor.t) : unit =
    if D.id dt = D.id (Tensor.dtype t) then ()
    else NnError.dtypeError (opName, "dtype mismatch")

  fun checkEps (opName : string, eps : real) : unit =
    if not (Real.isFinite eps) orelse eps <= 0.0 then
      NnError.argError (opName, "eps must be finite and positive")
    else ()

  fun toF64Vec (x : 'a Tensor.t) : RealVector.vector =
    Tensor.toRealVector (Tensor.contiguous (Tensor.cast D.f64 x))

  fun fromF64Vec (dt : 'a D.dtype, shp : int list, v : RealVector.vector) : 'a Tensor.t =
    Tensor.cast dt (Tensor.fromRealVector (shp, v))

  fun applyChannelAffine (opName : string, y : 'a A.var, c : int, spatialRk : int,
                          weight : 'a A.var option, bias : 'a A.var option) : 'a A.var =
    let
      val dt = A.dtype y
      val affShp = 1 :: c :: List.tabulate (spatialRk, fn _ => 1)
      val y1 =
        case weight of
          NONE => y
        | SOME w =>
            let
              val () = checkSameDtypeVar (opName, dt, w)
              val () =
                if A.shape w = [c] then ()
                else NnError.shapeError (opName, "weight must have shape [" ^ Int.toString c ^ "]")
            in
              A.mul (y, A.reshape (w, affShp))
            end
    in
      case bias of
        NONE => y1
      | SOME b =>
          let
            val () = checkSameDtypeVar (opName, dt, b)
            val () =
              if A.shape b = [c] then ()
              else NnError.shapeError (opName, "bias must have shape [" ^ Int.toString c ^ "]")
          in
            A.add (y1, A.reshape (b, affShp))
          end
    end

  (* ---- Shared Fused Row-Wise Norm Kernel ([B, D] Layer/Group/Instance Norm) ---- *)

  fun layerNormRowsVjp (opName : string, origShp : int list, bRows : int, dCols : int,
                        eps : real, x : 'a A.var) : 'a A.var =
    A.customVjp {
      forward = (fn [px] =>
        let
          val dt = Tensor.dtype px
        in
          if bRows = 0 orelse dCols = 0 then
            (Tensor.zeros dt origShp, fn _ => [Tensor.zeros dt origShp])
          else
            let
              val xVec = toF64Vec px
              val xHatArr = RealArray.array (bRows * dCols, 0.0)
              val invStdArr = RealArray.array (bRows, 0.0)
              val dReal = Real.fromInt dCols
              val sqrtEps = Math.sqrt eps
              fun doRow b =
                if b >= bRows then ()
                else
                  let
                    val base = b * dCols
                    fun findMaxAbs (j, mx, hasNan) =
                      if j >= dCols then (mx, hasNan)
                      else
                        let val xv = RealVector.sub (xVec, base + j)
                        in
                          if Real.isNan xv then (mx, true)
                          else
                            let val a = Real.abs xv
                            in findMaxAbs (j + 1, if a > mx then a else mx, hasNan) end
                        end
                    val (maxX, hasNan) = findMaxAbs (0, 0.0, false)
                  in
                    if hasNan orelse not (Real.isFinite maxX) then
                      let
                        val nanV = 0.0 / 0.0
                        fun writeNan j =
                          if j >= dCols then ()
                          else (RealArray.update (xHatArr, base + j, nanV); writeNan (j + 1))
                      in
                        RealArray.update (invStdArr, b, nanV);
                        writeNan 0;
                        doRow (b + 1)
                      end
                    else
                      let
                        val mu =
                          if Real.== (maxX, 0.0) then 0.0
                          else
                            let
                              fun sumScaled (j, acc) =
                                if j >= dCols then acc
                                else sumScaled (j + 1, acc + RealVector.sub (xVec, base + j) / maxX)
                            in
                              maxX * (sumScaled (0, 0.0) / dReal)
                            end
                        fun findMaxDiff (j, mx) =
                          if j >= dCols then mx
                          else
                            let val a = Real.abs (RealVector.sub (xVec, base + j) - mu)
                            in findMaxDiff (j + 1, if a > mx then a else mx) end
                        val maxDiff = findMaxDiff (0, 0.0)
                        val s = Real.max (maxDiff, sqrtEps)
                        fun sumSqScaled (j, acc) =
                          if j >= dCols then acc
                          else
                            let val u = (RealVector.sub (xVec, base + j) - mu) / s
                            in sumSqScaled (j + 1, acc + u * u) end
                        val epsScaled = let val q = sqrtEps / s in q * q end
                        val stdVal = s * Math.sqrt (sumSqScaled (0, 0.0) / dReal + epsScaled)
                        val r = 1.0 / stdVal
                        val () = RealArray.update (invStdArr, b, r)
                        fun writeHat j =
                          if j >= dCols then ()
                          else
                            (RealArray.update (xHatArr, base + j,
                               (RealVector.sub (xVec, base + j) - mu) / stdVal);
                             writeHat (j + 1))
                      in
                        writeHat 0;
                        doRow (b + 1)
                      end
                  end
              val () = doRow 0
              val xHatVec = RealArray.vector xHatArr
              val y = fromF64Vec (dt, origShp, xHatVec)
              fun pullback gY =
                let
                  val gVec = toF64Vec gY
                  val gxArr = RealArray.array (bRows * dCols, 0.0)
                  fun bwdRow b =
                    if b >= bRows then ()
                    else
                      let
                        val base = b * dCols
                        val r = RealArray.sub (invStdArr, b)
                        fun sumStats (j, s1, s2) =
                          if j >= dCols then (s1, s2)
                          else
                            let
                              val g = RealVector.sub (gVec, base + j)
                              val xh = RealVector.sub (xHatVec, base + j)
                            in
                              sumStats (j + 1, s1 + g, s2 + g * xh)
                            end
                        val (s1, s2) = sumStats (0, 0.0, 0.0)
                        val s1Mean = s1 / dReal
                        val s2Mean = s2 / dReal
                        fun writeGx j =
                          if j >= dCols then ()
                          else
                            let
                              val g = RealVector.sub (gVec, base + j)
                              val xh = RealVector.sub (xHatVec, base + j)
                              val gx = r * (g - s1Mean - xh * s2Mean)
                            in
                              RealArray.update (gxArr, base + j, gx);
                              writeGx (j + 1)
                            end
                      in
                        writeGx 0;
                        bwdRow (b + 1)
                      end
                  val () = bwdRow 0
                in
                  [fromF64Vec (dt, origShp, RealArray.vector gxArr)]
                end
            in
              (y, pullback)
            end
        end
        | _ => NnError.argError (opName, "internal arity"))
    } [x]

  (* ---- BatchNorm ---- *)

  fun batchNormFn {training : bool, momentum : real, eps : real}
      {input : 'a A.var,
       runningMean : 'a Tensor.t,
       runningVar : 'a Tensor.t,
       weight : 'a A.var option,
       bias : 'a A.var option}
    : 'a A.var * 'a Tensor.t * 'a Tensor.t =
    let
      val opName = "NnNorm.batchNorm"
      val () = checkFloat (opName, input)
      val () = checkEps (opName, eps)
      val () =
        if not (Real.isFinite momentum) orelse momentum < 0.0 orelse momentum > 1.0 then
          NnError.argError (opName, "momentum must be in [0.0, 1.0]")
        else ()
      val dt = A.dtype input
      val () = checkSameDtypeTensor (opName, dt, runningMean)
      val () = checkSameDtypeTensor (opName, dt, runningVar)
      val inShp = A.shape input
      val rk = List.length inShp
      val () =
        if rk < 2 then
          NnError.shapeError (opName, "batchNorm requires rank >= 2 ([N, C, ...]), got rank "
            ^ Int.toString rk)
        else ()
      val nBatch = List.nth (inShp, 0)
      val c = List.nth (inShp, 1)
      val spatial = List.drop (inShp, 2)
      val sProd = List.foldl (op * ) 1 spatial
      val () =
        if Tensor.shape runningMean <> [c] orelse Tensor.shape runningVar <> [c] then
          NnError.shapeError (opName, "runningMean and runningVar must have shape [" ^ Int.toString c ^ "]")
        else ()
      val mElems = nBatch * sProd
    in
      if mElems = 0 orelse c = 0 then
        let
          val xNorm = A.const (Tensor.zeros dt inShp)
          val y = applyChannelAffine (opName, xNorm, c, rk - 2, weight, bias)
        in
          (y, runningMean, runningVar)
        end
      else if training then
        let
          val px = A.primal input
          val xVec = toF64Vec px
          val rmVec = toF64Vec runningMean
          val rvVec = toF64Vec runningVar
          val mReal = Real.fromInt mElems
          val sqrtEps = Math.sqrt eps
          val cs = c * sProd
          val maxXArr = RealArray.array (c, 0.0)
          val nanArr = Array.array (c, false)
          val sumScaledArr = RealArray.array (c, 0.0)
          val muArr = RealArray.array (c, 0.0)
          val maxDiffArr = RealArray.array (c, 0.0)
          val scaleArr = RealArray.array (c, sqrtEps)
          val sumSqArr = RealArray.array (c, 0.0)
          val stdArr = RealArray.array (c, 0.0)
          val invStdArr = RealArray.array (c, 0.0)
          val nextRmArr = RealArray.array (c, 0.0)
          val nextRvArr = RealArray.array (c, 0.0)

          (* Pass 1: per-channel max|x| and NaN/Inf detection in sequential order *)
          fun passMax (n, ci, s) =
            if n >= nBatch then ()
            else if ci >= c then passMax (n + 1, 0, 0)
            else if s >= sProd then passMax (n, ci + 1, 0)
            else
              let
                val idx = n * cs + ci * sProd + s
                val xv = RealVector.sub (xVec, idx)
              in
                if Real.isNan xv orelse not (Real.isFinite xv) then
                  Array.update (nanArr, ci, true)
                else
                  let val a = Real.abs xv
                  in
                    if a > RealArray.sub (maxXArr, ci) then RealArray.update (maxXArr, ci, a)
                    else ()
                  end;
                passMax (n, ci, s + 1)
              end
          val () = passMax (0, 0, 0)

          (* Pass 2: scaled sum for overflow-safe mean *)
          fun passMean (n, ci, s) =
            if n >= nBatch then ()
            else if ci >= c then passMean (n + 1, 0, 0)
            else if s >= sProd then passMean (n, ci + 1, 0)
            else
              let
                val mx = RealArray.sub (maxXArr, ci)
              in
                if not (Array.sub (nanArr, ci)) andalso mx > 0.0 then
                  let val idx = n * cs + ci * sProd + s
                  in
                    RealArray.update (sumScaledArr, ci,
                      RealArray.sub (sumScaledArr, ci) + RealVector.sub (xVec, idx) / mx)
                  end
                else ();
                passMean (n, ci, s + 1)
              end
          val () = passMean (0, 0, 0)

          fun finalizeMu ci =
            if ci >= c then ()
            else
              (if Array.sub (nanArr, ci) then RealArray.update (muArr, ci, 0.0 / 0.0)
               else
                 let val mx = RealArray.sub (maxXArr, ci)
                 in
                   RealArray.update (muArr, ci,
                     if Real.== (mx, 0.0) then 0.0
                     else mx * (RealArray.sub (sumScaledArr, ci) / mReal))
                 end;
               finalizeMu (ci + 1))
          val () = finalizeMu 0

          (* Pass 3: per-channel max|x - mu| *)
          fun passMaxDiff (n, ci, s) =
            if n >= nBatch then ()
            else if ci >= c then passMaxDiff (n + 1, 0, 0)
            else if s >= sProd then passMaxDiff (n, ci + 1, 0)
            else
              (if not (Array.sub (nanArr, ci)) then
                 let
                   val idx = n * cs + ci * sProd + s
                   val a = Real.abs (RealVector.sub (xVec, idx) - RealArray.sub (muArr, ci))
                 in
                   if a > RealArray.sub (maxDiffArr, ci) then RealArray.update (maxDiffArr, ci, a)
                   else ()
                 end
               else ();
               passMaxDiff (n, ci, s + 1))
          val () = passMaxDiff (0, 0, 0)

          fun initScale ci =
            if ci >= c then ()
            else
              (RealArray.update (scaleArr, ci, Real.max (RealArray.sub (maxDiffArr, ci), sqrtEps));
               initScale (ci + 1))
          val () = initScale 0

          (* Pass 4: scaled sum of squares *)
          fun passSq (n, ci, s) =
            if n >= nBatch then ()
            else if ci >= c then passSq (n + 1, 0, 0)
            else if s >= sProd then passSq (n, ci + 1, 0)
            else
              (if not (Array.sub (nanArr, ci)) then
                 let
                   val idx = n * cs + ci * sProd + s
                   val u = (RealVector.sub (xVec, idx) - RealArray.sub (muArr, ci))
                           / RealArray.sub (scaleArr, ci)
                 in
                   RealArray.update (sumSqArr, ci, RealArray.sub (sumSqArr, ci) + u * u)
                 end
               else ();
               passSq (n, ci, s + 1))
          val () = passSq (0, 0, 0)

          fun finalizeStats ci =
            if ci >= c then ()
            else if Array.sub (nanArr, ci) then
              let val nanV = 0.0 / 0.0
              in
                RealArray.update (stdArr, ci, nanV);
                RealArray.update (invStdArr, ci, nanV);
                RealArray.update (nextRmArr, ci, nanV);
                RealArray.update (nextRvArr, ci, nanV);
                finalizeStats (ci + 1)
              end
            else
              let
                val mu = RealArray.sub (muArr, ci)
                val sc = RealArray.sub (scaleArr, ci)
                val sumSq = RealArray.sub (sumSqArr, ci)
                val epsScaled = let val q = sqrtEps / sc in q * q end
                val stdVal = sc * Math.sqrt (sumSq / mReal + epsScaled)
                val r = 1.0 / stdVal
                val vUnbiased =
                  if mElems > 1 then (sc * (sumSq / Real.fromInt (mElems - 1))) * sc
                  else (sc * (sumSq / mReal)) * sc
              in
                RealArray.update (stdArr, ci, stdVal);
                RealArray.update (invStdArr, ci, r);
                RealArray.update (nextRmArr, ci,
                  (1.0 - momentum) * RealVector.sub (rmVec, ci) + momentum * mu);
                RealArray.update (nextRvArr, ci,
                  (1.0 - momentum) * RealVector.sub (rvVec, ci) + momentum * vUnbiased);
                finalizeStats (ci + 1)
              end
          val () = finalizeStats 0

          val nextRm = fromF64Vec (dt, [c], RealArray.vector nextRmArr)
          val nextRv = fromF64Vec (dt, [c], RealArray.vector nextRvArr)

          val xNorm =
            A.customVjp {
              forward = (fn [_] =>
                let
                  val total = nBatch * cs
                  val xHatArr = RealArray.array (total, 0.0)
                  fun fillNorm (n, ci, s) =
                    if n >= nBatch then ()
                    else if ci >= c then fillNorm (n + 1, 0, 0)
                    else if s >= sProd then fillNorm (n, ci + 1, 0)
                    else
                      let
                        val idx = n * cs + ci * sProd + s
                        val xh = (RealVector.sub (xVec, idx) - RealArray.sub (muArr, ci))
                                 / RealArray.sub (stdArr, ci)
                      in
                        RealArray.update (xHatArr, idx, xh);
                        fillNorm (n, ci, s + 1)
                      end
                  val () = fillNorm (0, 0, 0)
                  val xHatVec = RealArray.vector xHatArr
                  val y = fromF64Vec (dt, inShp, xHatVec)
                  fun pullback gY =
                    let
                      val gVec = toF64Vec gY
                      val gxArr = RealArray.array (total, 0.0)
                      val s1Arr = RealArray.array (c, 0.0)
                      val s2Arr = RealArray.array (c, 0.0)
                      fun accumStats (n, ci, s) =
                        if n >= nBatch then ()
                        else if ci >= c then accumStats (n + 1, 0, 0)
                        else if s >= sProd then accumStats (n, ci + 1, 0)
                        else
                          let
                            val idx = n * cs + ci * sProd + s
                            val g = RealVector.sub (gVec, idx)
                            val xh = RealVector.sub (xHatVec, idx)
                          in
                            RealArray.update (s1Arr, ci, RealArray.sub (s1Arr, ci) + g);
                            RealArray.update (s2Arr, ci, RealArray.sub (s2Arr, ci) + g * xh);
                            accumStats (n, ci, s + 1)
                          end
                      val () = accumStats (0, 0, 0)
                      fun writeGx (n, ci, s) =
                        if n >= nBatch then ()
                        else if ci >= c then writeGx (n + 1, 0, 0)
                        else if s >= sProd then writeGx (n, ci + 1, 0)
                        else
                          let
                            val idx = n * cs + ci * sProd + s
                            val r = RealArray.sub (invStdArr, ci)
                            val g = RealVector.sub (gVec, idx)
                            val xh = RealVector.sub (xHatVec, idx)
                            val s1Mean = RealArray.sub (s1Arr, ci) / mReal
                            val s2Mean = RealArray.sub (s2Arr, ci) / mReal
                          in
                            RealArray.update (gxArr, idx, r * (g - s1Mean - xh * s2Mean));
                            writeGx (n, ci, s + 1)
                          end
                      val () = writeGx (0, 0, 0)
                    in
                      [fromF64Vec (dt, inShp, RealArray.vector gxArr)]
                    end
                in
                  (y, pullback)
                end
                | _ => NnError.argError (opName, "internal arity"))
            } [input]
          val y = applyChannelAffine (opName, xNorm, c, rk - 2, weight, bias)
        in
          (y, nextRm, nextRv)
        end
      else
        let
          val rmVec = toF64Vec runningMean
          val rvVec = toF64Vec runningVar
          val invStdArr = RealArray.tabulate (c, fn ci =>
            let
              val rv = RealVector.sub (rvVec, ci)
              val denom = rv + eps
            in
              if Real.isNan denom then denom
              else if denom <= 0.0 then
                NnError.numericalError (opName, "runningVar + eps must be positive")
              else 1.0 / Math.sqrt denom
            end)
          val cs = c * sProd
          val total = nBatch * cs
          val xNorm =
            A.customVjp {
              forward = (fn [px] =>
                let
                  val xVec = toF64Vec px
                  val xHatArr = RealArray.array (total, 0.0)
                  fun fillNorm (n, ci, s) =
                    if n >= nBatch then ()
                    else if ci >= c then fillNorm (n + 1, 0, 0)
                    else if s >= sProd then fillNorm (n, ci + 1, 0)
                    else
                      let
                        val idx = n * cs + ci * sProd + s
                        val xh = (RealVector.sub (xVec, idx) - RealVector.sub (rmVec, ci))
                                 * RealArray.sub (invStdArr, ci)
                      in
                        RealArray.update (xHatArr, idx, xh);
                        fillNorm (n, ci, s + 1)
                      end
                  val () = fillNorm (0, 0, 0)
                  val y = fromF64Vec (dt, inShp, RealArray.vector xHatArr)
                  fun pullback gY =
                    let
                      val gVec = toF64Vec gY
                      val gxArr = RealArray.array (total, 0.0)
                      fun fillBwd (n, ci, s) =
                        if n >= nBatch then ()
                        else if ci >= c then fillBwd (n + 1, 0, 0)
                        else if s >= sProd then fillBwd (n, ci + 1, 0)
                        else
                          let
                            val idx = n * cs + ci * sProd + s
                          in
                            RealArray.update (gxArr, idx,
                              RealVector.sub (gVec, idx) * RealArray.sub (invStdArr, ci));
                            fillBwd (n, ci, s + 1)
                          end
                      val () = fillBwd (0, 0, 0)
                    in
                      [fromF64Vec (dt, inShp, RealArray.vector gxArr)]
                    end
                in
                  (y, pullback)
                end
                | _ => NnError.argError (opName, "internal arity"))
            } [input]
          val y = applyChannelAffine (opName, xNorm, c, rk - 2, weight, bias)
        in
          (y, runningMean, runningVar)
        end
    end

  fun batchNormModule (opName : string, expectedRanks : int list)
      {numFeatures : int, eps : real, momentum : real, affine : bool}
    : ('a, 'a ParamTree.t) NnLayer.module =
    let
      val () =
        if numFeatures <= 0 then NnError.argError (opName, "numFeatures must be positive")
        else if not (Real.isFinite momentum) orelse momentum < 0.0 orelse momentum > 1.0 then
          NnError.argError (opName, "momentum must be in [0.0, 1.0]")
        else checkEps (opName, eps)
    in
      {
        init = (fn dt => fn g =>
          let
            val params =
              if affine then
                ParamTree.fromList [
                  ("weight", NnInit.ones dt [numFeatures]),
                  ("bias", NnInit.zeros dt [numFeatures])
                ]
              else ParamTree.empty
            val state =
              ParamTree.fromList [
                ("running_mean", NnInit.zeros dt [numFeatures]),
                ("running_var", NnInit.ones dt [numFeatures]),
                ("num_batches_tracked", NnInit.zeros dt [1])
              ]
          in
            (params, state, g)
          end),
        apply = (fn (vt, state, ctx, x) =>
          let
            val xShp = A.shape x
            val rk = List.length xShp
            val () =
              if List.exists (fn r => r = rk) expectedRanks then ()
              else NnError.shapeError (opName, "unexpected input rank " ^ Int.toString rk)
            val () =
              if List.nth (xShp, 1) = numFeatures then ()
              else NnError.shapeError (opName,
                     "expected " ^ Int.toString numFeatures ^ " channels, got "
                     ^ Int.toString (List.nth (xShp, 1)))
            val rm = ParamTree.lookup (state, "running_mean")
            val rv = ParamTree.lookup (state, "running_var")
            val nbt = ParamTree.lookup (state, "num_batches_tracked")
            val wOpt = if affine then SOME (ParamTree.lookupVar (vt, "weight")) else NONE
            val bOpt = if affine then SOME (ParamTree.lookupVar (vt, "bias")) else NONE
            val training = NnContext.isTrain ctx
            val (y, rm', rv') =
              batchNormFn {training = training, momentum = momentum, eps = eps}
                          {input = x, runningMean = rm, runningVar = rv,
                           weight = wOpt, bias = bOpt}
            val state' =
              if training then
                let
                  val dt = A.dtype x
                  val oneT = NnInit.ones dt [1]
                  val nbt' = Tensor.add (nbt, oneT)
                in
                  ParamTree.fromList [
                    ("running_mean", rm'),
                    ("running_var", rv'),
                    ("num_batches_tracked", nbt')
                  ]
                end
              else state
          in
            (y, state', ctx)
          end)
      }
    end

  fun batchNorm1d cfg = batchNormModule ("NnNorm.batchNorm1d", [2, 3]) cfg
  fun batchNorm2d cfg = batchNormModule ("NnNorm.batchNorm2d", [4]) cfg

  (* ---- LayerNorm ---- *)

  fun checkNormalizedShape (opName : string, normalizedShape : int list, inShp : int list)
    : int * int =
    let
      val normRk = List.length normalizedShape
      val inRk = List.length inShp
      val () =
        if normRk = 0 orelse List.exists (fn d => d <= 0) normalizedShape then
          NnError.argError (opName, "normalizedShape must be non-empty with positive dims")
        else if inRk < normRk then
          NnError.shapeError (opName, "input rank is smaller than normalizedShape rank")
        else ()
      val suffix = List.drop (inShp, inRk - normRk)
      val () =
        if suffix = normalizedShape then ()
        else NnError.shapeError (opName, "trailing input dimensions do not match normalizedShape")
      val dCols = List.foldl (op * ) 1 normalizedShape
      val bRows = List.foldl (op * ) 1 (List.take (inShp, inRk - normRk))
    in
      (bRows, dCols)
    end

  fun layerNormFn {normalizedShape : int list, eps : real}
      {input : 'a A.var, weight : 'a A.var option, bias : 'a A.var option} : 'a A.var =
    let
      val opName = "NnNorm.layerNorm"
      val () = checkFloat (opName, input)
      val () = checkEps (opName, eps)
      val dt = A.dtype input
      val inShp = A.shape input
      val (bRows, dCols) = checkNormalizedShape (opName, normalizedShape, inShp)
      val tracked =
        A.isGradEnabled ()
        andalso (A.isTracked input
                 orelse (case weight of SOME w => A.isTracked w | NONE => false)
                 orelse (case bias of SOME b => A.isTracked b | NONE => false))
    in
      if not tracked
         andalso (List.length normalizedShape = 1
                  orelse Option.isSome weight orelse Option.isSome bias) then
        let
          val () =
            case weight of
              NONE => ()
            | SOME w =>
                let val () = checkSameDtypeVar (opName, dt, w)
                in if A.shape w = normalizedShape then ()
                   else NnError.shapeError (opName, "weight shape does not match normalizedShape")
                end
          val () =
            case bias of
              NONE => ()
            | SOME b =>
                let val () = checkSameDtypeVar (opName, dt, b)
                in if A.shape b = normalizedShape then ()
                   else NnError.shapeError (opName, "bias shape does not match normalizedShape")
                end
        in
          A.const (NnOps.layerNorm {eps = eps,
                                    weight = Option.map A.primal weight,
                                    bias = Option.map A.primal bias} (A.primal input))
        end
      else
      let
      val xNorm = layerNormRowsVjp (opName, inShp, bRows, dCols, eps, input)
      val y1 =
        case weight of
          NONE => xNorm
        | SOME w =>
            let
              val () = checkSameDtypeVar (opName, dt, w)
              val () =
                if A.shape w = normalizedShape then ()
                else NnError.shapeError (opName, "weight shape does not match normalizedShape")
            in
              A.mul (xNorm, w)
            end
    in
      case bias of
        NONE => y1
      | SOME b =>
          let
            val () = checkSameDtypeVar (opName, dt, b)
            val () =
              if A.shape b = normalizedShape then ()
              else NnError.shapeError (opName, "bias shape does not match normalizedShape")
          in
            A.add (y1, b)
          end
    end
    end

  fun layerNorm {normalizedShape : int list, eps : real, elementwiseAffine : bool}
    : ('a, unit) NnLayer.module =
    let
      val opName = "NnNorm.layerNorm"
      val () = checkEps (opName, eps)
      val () =
        if List.null normalizedShape orelse List.exists (fn d => d <= 0) normalizedShape then
          NnError.argError (opName, "normalizedShape must be non-empty with positive dims")
        else ()
    in
      {
        init = (fn dt => fn g =>
          if elementwiseAffine then
            (ParamTree.fromList [
               ("weight", NnInit.ones dt normalizedShape),
               ("bias", NnInit.zeros dt normalizedShape)
             ], (), g)
          else (ParamTree.empty, (), g)),
        apply = (fn (vt, (), ctx, x) =>
          let
            val wOpt = if elementwiseAffine then SOME (ParamTree.lookupVar (vt, "weight")) else NONE
            val bOpt = if elementwiseAffine then SOME (ParamTree.lookupVar (vt, "bias")) else NONE
            val y = layerNormFn {normalizedShape = normalizedShape, eps = eps}
                                {input = x, weight = wOpt, bias = bOpt}
          in
            (y, (), ctx)
          end)
      }
    end

  (* ---- RMSNorm ---- *)

  fun rmsNormFn {normalizedShape : int list, eps : real, offset : real}
      {input : 'a A.var, weight : 'a A.var option} : 'a A.var =
    let
      val opName = "NnNorm.rmsNorm"
      val () = checkFloat (opName, input)
      val () = checkEps (opName, eps)
      val () =
        if Real.isFinite offset then ()
        else NnError.argError (opName, "offset must be finite")
      val dt = A.dtype input
      val inShp = A.shape input
      val (bRows, dCols) = checkNormalizedShape (opName, normalizedShape, inShp)
      val tracked =
        A.isGradEnabled ()
        andalso (A.isTracked input
                 orelse (case weight of SOME w => A.isTracked w | NONE => false))
    in
      if not tracked andalso Real.== (offset, 0.0)
         andalso (List.length normalizedShape = 1 orelse Option.isSome weight) then
        let
          val () =
            case weight of
              NONE => ()
            | SOME w =>
                let val () = checkSameDtypeVar (opName, dt, w)
                in if A.shape w = normalizedShape then ()
                   else NnError.shapeError (opName, "weight shape does not match normalizedShape")
                end
        in
          A.const (NnOps.rmsNorm {eps = eps, weight = Option.map A.primal weight} (A.primal input))
        end
      else
      let
      val xNorm =
        A.customVjp {
          forward = (fn [px] =>
            if bRows = 0 orelse dCols = 0 then
              (Tensor.zeros dt inShp, fn _ => [Tensor.zeros dt inShp])
            else
              let
                val xVec = toF64Vec px
                val xHatArr = RealArray.array (bRows * dCols, 0.0)
                val invRmsArr = RealArray.array (bRows, 0.0)
                val dReal = Real.fromInt dCols
                val sqrtEps = Math.sqrt eps
                fun doRow b =
                  if b >= bRows then ()
                  else
                    let
                      val base = b * dCols
                      fun findMaxAbs (j, mx, hasNan) =
                        if j >= dCols then (mx, hasNan)
                        else
                          let val xv = RealVector.sub (xVec, base + j)
                          in
                            if Real.isNan xv then (mx, true)
                            else
                              let val a = Real.abs xv
                              in findMaxAbs (j + 1, if a > mx then a else mx, hasNan) end
                          end
                      val (maxX, hasNan) = findMaxAbs (0, 0.0, false)
                    in
                      if hasNan orelse not (Real.isFinite maxX) then
                        let
                          val nanV = 0.0 / 0.0
                          fun writeNan j =
                            if j >= dCols then ()
                            else (RealArray.update (xHatArr, base + j, nanV); writeNan (j + 1))
                        in
                          RealArray.update (invRmsArr, b, nanV);
                          writeNan 0;
                          doRow (b + 1)
                        end
                      else
                        let
                          val s = Real.max (maxX, sqrtEps)
                          fun sumSqScaled (j, acc) =
                            if j >= dCols then acc
                            else
                              let val u = RealVector.sub (xVec, base + j) / s
                              in sumSqScaled (j + 1, acc + u * u) end
                          val epsScaled = let val q = sqrtEps / s in q * q end
                          val rmsVal = s * Math.sqrt (sumSqScaled (0, 0.0) / dReal + epsScaled)
                          val r = 1.0 / rmsVal
                          val () = RealArray.update (invRmsArr, b, r)
                          fun writeHat j =
                            if j >= dCols then ()
                            else
                              (RealArray.update (xHatArr, base + j,
                                 RealVector.sub (xVec, base + j) / rmsVal);
                               writeHat (j + 1))
                        in
                          writeHat 0;
                          doRow (b + 1)
                        end
                    end
                val () = doRow 0
                val xHatVec = RealArray.vector xHatArr
                val y = fromF64Vec (dt, inShp, xHatVec)
                fun pullback gY =
                  let
                    val gVec = toF64Vec gY
                    val gxArr = RealArray.array (bRows * dCols, 0.0)
                    fun bwdRow b =
                      if b >= bRows then ()
                      else
                        let
                          val base = b * dCols
                          val r = RealArray.sub (invRmsArr, b)
                          fun dotProd (j, acc) =
                            if j >= dCols then acc
                            else
                              dotProd (j + 1,
                                acc + RealVector.sub (gVec, base + j)
                                      * RealVector.sub (xHatVec, base + j))
                          val s = dotProd (0, 0.0) / dReal
                          fun writeGx j =
                            if j >= dCols then ()
                            else
                              let
                                val g = RealVector.sub (gVec, base + j)
                                val xh = RealVector.sub (xHatVec, base + j)
                              in
                                RealArray.update (gxArr, base + j, r * (g - xh * s));
                                writeGx (j + 1)
                              end
                        in
                          writeGx 0;
                          bwdRow (b + 1)
                        end
                    val () = bwdRow 0
                  in
                    [fromF64Vec (dt, inShp, RealArray.vector gxArr)]
                  end
              in
                (y, pullback)
              end
            | _ => NnError.argError (opName, "internal arity"))
        } [input]
    in
      case weight of
        NONE => xNorm
      | SOME w =>
          let
            val () = checkSameDtypeVar (opName, dt, w)
            val () =
              if A.shape w = normalizedShape then ()
              else NnError.shapeError (opName, "weight shape does not match normalizedShape")
            val effW =
              if Real.== (offset, 0.0) then w
              else A.add (w, A.const (NnInit.constant dt normalizedShape offset))
          in
            A.mul (xNorm, effW)
          end
    end
    end

  fun rmsNorm {normalizedShape : int list, eps : real, elementwiseAffine : bool, offset : real}
    : ('a, unit) NnLayer.module =
    let
      val opName = "NnNorm.rmsNorm"
      val () = checkEps (opName, eps)
      val () =
        if Real.isFinite offset then ()
        else NnError.argError (opName, "offset must be finite")
      val () =
        if List.null normalizedShape orelse List.exists (fn d => d <= 0) normalizedShape then
          NnError.argError (opName, "normalizedShape must be non-empty with positive dims")
        else ()
    in
      {
        init = (fn dt => fn g =>
          if elementwiseAffine then
            (ParamTree.singleton ("weight", NnInit.constant dt normalizedShape (1.0 - offset)), (), g)
          else (ParamTree.empty, (), g)),
        apply = (fn (vt, (), ctx, x) =>
          let
            val wOpt = if elementwiseAffine then SOME (ParamTree.lookupVar (vt, "weight")) else NONE
            val y = rmsNormFn {normalizedShape = normalizedShape, eps = eps, offset = offset}
                              {input = x, weight = wOpt}
          in
            (y, (), ctx)
          end)
      }
    end

  (* ---- GroupNorm & InstanceNorm ---- *)

  fun groupNormFn {numGroups : int, eps : real}
      {input : 'a A.var, weight : 'a A.var option, bias : 'a A.var option} : 'a A.var =
    let
      val opName = "NnNorm.groupNorm"
      val tracked =
        A.isGradEnabled ()
        andalso (A.isTracked input
                 orelse (case weight of SOME w => A.isTracked w | NONE => false)
                 orelse (case bias of SOME b => A.isTracked b | NONE => false))
    in
      if not tracked then
        A.const (NnOps.groupNorm {numGroups = numGroups, eps = eps,
                                  weight = Option.map A.primal weight,
                                  bias = Option.map A.primal bias} (A.primal input))
      else
      let
      val () = checkFloat (opName, input)
      val () = checkEps (opName, eps)
      val () =
        if numGroups <= 0 then NnError.argError (opName, "numGroups must be positive")
        else ()
      val inShp = A.shape input
      val rk = List.length inShp
      val () =
        if rk < 2 then
          NnError.shapeError (opName, "groupNorm requires rank >= 2 ([N, C, ...]), got rank "
            ^ Int.toString rk)
        else ()
      val nBatch = List.nth (inShp, 0)
      val c = List.nth (inShp, 1)
      val () =
        if c <= 0 orelse c mod numGroups <> 0 then
          NnError.shapeError (opName,
            "numChannels " ^ Int.toString c ^ " must be positive and divisible by numGroups "
            ^ Int.toString numGroups)
        else ()
      val spatial = List.drop (inShp, 2)
      val dCols = (c div numGroups) * List.foldl (op * ) 1 spatial
      val bRows = nBatch * numGroups
      val xNorm = layerNormRowsVjp (opName, inShp, bRows, dCols, eps, input)
    in
      applyChannelAffine (opName, xNorm, c, rk - 2, weight, bias)
    end
    end

  fun groupNorm {numGroups : int, numChannels : int, eps : real, affine : bool}
    : ('a, unit) NnLayer.module =
    let
      val opName = "NnNorm.groupNorm"
      val () = checkEps (opName, eps)
      val () =
        if numGroups <= 0 orelse numChannels <= 0 then
          NnError.argError (opName, "numGroups and numChannels must be positive")
        else if numChannels mod numGroups <> 0 then
          NnError.argError (opName, "numChannels must be divisible by numGroups")
        else ()
    in
      {
        init = (fn dt => fn g =>
          if affine then
            (ParamTree.fromList [
               ("weight", NnInit.ones dt [numChannels]),
               ("bias", NnInit.zeros dt [numChannels])
             ], (), g)
          else (ParamTree.empty, (), g)),
        apply = (fn (vt, (), ctx, x) =>
          let
            val xShp = A.shape x
            val () =
              if List.length xShp < 2 orelse List.nth (xShp, 1) <> numChannels then
                NnError.shapeError (opName, "expected input channels = " ^ Int.toString numChannels)
              else ()
            val wOpt = if affine then SOME (ParamTree.lookupVar (vt, "weight")) else NONE
            val bOpt = if affine then SOME (ParamTree.lookupVar (vt, "bias")) else NONE
            val y = groupNormFn {numGroups = numGroups, eps = eps}
                                {input = x, weight = wOpt, bias = bOpt}
          in
            (y, (), ctx)
          end)
      }
    end

  fun instanceNormFn {eps : real}
      {input : 'a A.var, weight : 'a A.var option, bias : 'a A.var option} : 'a A.var =
    let
      val opName = "NnNorm.instanceNorm"
      val () = checkFloat (opName, input)
      val () = checkEps (opName, eps)
      val inShp = A.shape input
      val rk = List.length inShp
      val () =
        if rk < 3 then
          NnError.shapeError (opName, "instanceNorm requires rank >= 3 ([N, C, ...]), got rank "
            ^ Int.toString rk)
        else ()
      val nBatch = List.nth (inShp, 0)
      val c = List.nth (inShp, 1)
      val spatial = List.drop (inShp, 2)
      val dCols = List.foldl (op * ) 1 spatial
      val () =
        if dCols <= 0 then NnError.shapeError (opName, "spatial size must be positive")
        else ()
      val bRows = nBatch * c
      val xNorm = layerNormRowsVjp (opName, inShp, bRows, dCols, eps, input)
    in
      applyChannelAffine (opName, xNorm, c, rk - 2, weight, bias)
    end

  fun instanceNorm {numFeatures : int, eps : real, affine : bool}
    : ('a, unit) NnLayer.module =
    let
      val opName = "NnNorm.instanceNorm"
      val () = checkEps (opName, eps)
      val () =
        if numFeatures <= 0 then NnError.argError (opName, "numFeatures must be positive")
        else ()
    in
      {
        init = (fn dt => fn g =>
          if affine then
            (ParamTree.fromList [
               ("weight", NnInit.ones dt [numFeatures]),
               ("bias", NnInit.zeros dt [numFeatures])
             ], (), g)
          else (ParamTree.empty, (), g)),
        apply = (fn (vt, (), ctx, x) =>
          let
            val xShp = A.shape x
            val () =
              if List.length xShp < 3 orelse List.nth (xShp, 1) <> numFeatures then
                NnError.shapeError (opName, "expected input channels = " ^ Int.toString numFeatures)
              else ()
            val wOpt = if affine then SOME (ParamTree.lookupVar (vt, "weight")) else NONE
            val bOpt = if affine then SOME (ParamTree.lookupVar (vt, "bias")) else NONE
            val y = instanceNormFn {eps = eps} {input = x, weight = wOpt, bias = bOpt}
          in
            (y, (), ctx)
          end)
      }
    end
end
