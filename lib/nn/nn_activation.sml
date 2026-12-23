(* Differentiable neural-network activation functions and gated linear units
   (`SwiGLU`, `GeGLU`) over `'a Autograd.var`.

   Implements: NN_ACTIVATION *)
structure NnActivation :> NN_ACTIVATION =
struct
  structure A = Autograd
  structure D = TensorDtype

  val seluAlpha = 1.6732632423543772848170429916717
  val seluScale = 1.0507009873554804934193349852946
  val sqrt2OverPi = 0.79788456080286535588
  val geluCoeff = 0.044715

  fun checkFinite (opName : string, label : string, x : real) : unit =
    if Real.isFinite x then ()
    else NnError.argError (opName, label ^ " must be finite")

  fun scalarOf (dt : 'a D.dtype, r : real) : 'a =
    Tensor.item (Tensor.cast dt (Tensor.scalar D.f64 r))

  fun scalarTensorLike (x : 'a Tensor.t, r : real) : 'a Tensor.t =
    Tensor.fullLike (x, scalarOf (Tensor.dtype x, r))

  fun mapRealUnary (f : real -> real) (x : 'a Tensor.t) : 'a Tensor.t =
    let
      val dt = Tensor.dtype x
      val shp = Tensor.shape x
    in
      if Tensor.dtypeId x = D.F64 then
        let
          val v = Tensor.toRealVector (Tensor.cast D.f64 x)
          val n = RealVector.length v
          val out = RealVector.tabulate (n, fn i => f (RealVector.sub (v, i)))
        in
          Tensor.cast dt (Tensor.fromRealVector (shp, out))
        end
      else
        let
          val x64 = Tensor.cast D.f64 x
          val y64 = Tensor.map D.f64 f x64
        in
          Tensor.cast dt y64
        end
    end

  fun mapRealBinary (f : real * real -> real) (a : 'a Tensor.t, b : 'a Tensor.t) : 'a Tensor.t =
    let
      val dt = Tensor.dtype a
      val shp = Tensor.shape a
    in
      if Tensor.dtypeId a = D.F64 then
        let
          val va = Tensor.toRealVector (Tensor.cast D.f64 a)
          val vb = Tensor.toRealVector (Tensor.cast D.f64 b)
          val n = RealVector.length va
          val out = RealVector.tabulate (n, fn i => f (RealVector.sub (va, i), RealVector.sub (vb, i)))
        in
          Tensor.cast dt (Tensor.fromRealVector (shp, out))
        end
      else
        let
          val a64 = Tensor.cast D.f64 a
          val b64 = Tensor.cast D.f64 b
          val y64 = Tensor.map2 D.f64 f (a64, b64)
        in
          Tensor.cast dt y64
        end
    end

  val relu = A.relu

  fun relu6 (x : 'a A.var) : 'a A.var =
    let
      val dt = A.dtype x
    in
      A.clip {min = SOME (scalarOf (dt, 0.0)), max = SOME (scalarOf (dt, 6.0))} x
    end

  fun leakyRelu {negativeSlope : real} (x : 'a A.var) : 'a A.var =
    let
      val () = checkFinite ("NnActivation.leakyRelu", "negativeSlope", negativeSlope)
    in
      A.customVjpHigherOrder {
        forward = (fn [px] =>
          let
            val y = mapRealUnary (fn v => if v > 0.0 then v else negativeSlope * v) px
            fun pb g =
              [mapRealBinary (fn (xv, gv) => if xv > 0.0 then gv else negativeSlope * gv) (px, g)]
          in
            (y, pb)
          end
          | _ => NnError.argError ("NnActivation.leakyRelu", "internal arity")),
        forwardVar = SOME (fn [vx] =>
          let
            val px = A.primal vx
            val z = Tensor.zerosLike px
            val posMask = Tensor.gt (px, z)
            val s = scalarOf (A.dtype vx, negativeSlope)
            val y = A.whereOp (posMask, vx, A.scale (s, vx))
            fun pb g = [A.whereOp (posMask, g, A.scale (s, g))]
          in
            (y, pb)
          end
          | _ => NnError.argError ("NnActivation.leakyRelu", "internal arity"))
      } [x]
    end

  fun prelu {weight : 'a A.var, input : 'a A.var} : 'a A.var =
    let
      val opName = "NnActivation.prelu"
      val inShp = A.shape input
      val wShp = A.shape weight
      val inRk = List.length inShp
      val wAligned =
        case wShp of
          [1] => weight
        | [c] =>
            if inRk >= 2 then
              if List.nth (inShp, 1) = c then
                let
                  val tailOnes = List.tabulate (inRk - 2, fn _ => 1)
                in
                  A.reshape (weight, 1 :: c :: tailOnes)
                end
              else
                NnError.shapeError (opName,
                  "weight length " ^ Int.toString c ^ " does not match input channels "
                  ^ Int.toString (List.nth (inShp, 1)))
            else if inRk = 1 andalso List.nth (inShp, 0) = c then
              weight
            else
              NnError.shapeError (opName, "cannot broadcast 1-D weight to scalar input")
        | _ => weight
      val _ =
        Tensor.broadcastShapes (inShp, A.shape wAligned)
        handle TensorError.TensorError {message, ...} => NnError.shapeError (opName, message)
      val pos = A.relu input
      val neg = A.neg (A.relu (A.neg input))
    in
      A.add (pos, A.mul (wAligned, neg))
    end

  fun elu {alpha : real} (x : 'a A.var) : 'a A.var =
    let
      val () = checkFinite ("NnActivation.elu", "alpha", alpha)
    in
      A.customVjpHigherOrder {
        forward = (fn [px] =>
          let
            val y = mapRealUnary (fn v => if v > 0.0 then v else alpha * Special.expm1 v) px
            fun pb g =
              [mapRealBinary (fn (xv, gv) =>
                 if xv > 0.0 then gv else gv * alpha * Math.exp xv) (px, g)]
          in
            (y, pb)
          end
          | _ => NnError.argError ("NnActivation.elu", "internal arity")),
        forwardVar = SOME (fn [vx] =>
          let
            val px = A.primal vx
            val z = Tensor.zerosLike px
            val posMask = Tensor.gt (px, z)
            val aScal = scalarOf (A.dtype vx, alpha)
            val negVal = A.scale (aScal, A.expm1 vx)
            val y = A.whereOp (posMask, vx, negVal)
            val negDeriv = A.scale (aScal, A.exp vx)
            fun pb g = [A.whereOp (posMask, g, A.mul (g, negDeriv))]
          in
            (y, pb)
          end
          | _ => NnError.argError ("NnActivation.elu", "internal arity"))
      } [x]
    end

  fun selu (x : 'a A.var) : 'a A.var =
    let
      val sc = scalarOf (A.dtype x, seluScale)
    in
      A.scale (sc, elu {alpha = seluAlpha} x)
    end

  val geluExact = A.gelu

  fun geluTanh (x : 'a A.var) : 'a A.var =
    A.customVjpHigherOrder {
      forward = (fn [px] =>
        let
          fun fwd v =
            let
              val u = sqrt2OverPi * (v + geluCoeff * v * v * v)
            in
              0.5 * v * (1.0 + Math.tanh u)
            end
          fun bwd (v, g) =
            let
              val v2 = v * v
              val u = sqrt2OverPi * (v + geluCoeff * v * v2)
              val t = Math.tanh u
              val du = sqrt2OverPi * (1.0 + 3.0 * geluCoeff * v2)
              val d = 0.5 * (1.0 + t) + 0.5 * v * (1.0 - t * t) * du
            in
              g * d
            end
        in
          (mapRealUnary fwd px, fn g => [mapRealBinary bwd (px, g)])
        end
        | _ => NnError.argError ("NnActivation.geluTanh", "internal arity")),
      forwardVar = SOME (fn [vx] =>
        let
          val dt = A.dtype vx
          val half = scalarOf (dt, 0.5)
          val one = A.const (scalarTensorLike (A.primal vx, 1.0))
          val kCoeff = scalarOf (dt, geluCoeff)
          val kSqrt = scalarOf (dt, sqrt2OverPi)
          val k3Coeff = scalarOf (dt, 3.0 * geluCoeff)
          val x2 = A.mul (vx, vx)
          val x3 = A.mul (x2, vx)
          val u = A.scale (kSqrt, A.add (vx, A.scale (kCoeff, x3)))
          val t = A.tanh u
          val y = A.scale (half, A.mul (vx, A.add (one, t)))
          val du = A.scale (kSqrt, A.add (one, A.scale (k3Coeff, x2)))
          val sech2 = A.sub (one, A.mul (t, t))
          val deriv = A.add (A.scale (half, A.add (one, t)),
                             A.scale (half, A.mul (vx, A.mul (sech2, du))))
        in
          (y, fn g => [A.mul (g, deriv)])
        end
        | _ => NnError.argError ("NnActivation.geluTanh", "internal arity"))
    } [x]

  val gelu = geluExact
  val silu = A.silu

  fun splitLastHalf (opName : string, x : 'a A.var) : 'a A.var * 'a A.var =
    let
      val shp = A.shape x
      val rk = List.length shp
      val () =
        if rk < 1 then
          NnError.shapeError (opName, "gated activation requires rank >= 1, got scalar")
        else ()
      val lastDim = List.nth (shp, rk - 1)
      val () =
        if lastDim <= 0 orelse lastDim mod 2 <> 0 then
          NnError.shapeError (opName,
            "last dimension must be positive and even, got " ^ Int.toString lastDim)
        else ()
      val half = lastDim div 2
    in
      case A.split {axis = ~1, sizes = [half, half]} x of
        [a, b] => (a, b)
      | _ => NnError.shapeError (opName, "unexpected split result")
    end

  fun swiglu (x : 'a A.var) : 'a A.var =
    let
      val (x1, x2) = splitLastHalf ("NnActivation.swiglu", x)
    in
      A.mul (A.silu x1, x2)
    end

  fun geglu (x : 'a A.var) : 'a A.var =
    let
      val (x1, x2) = splitLastHalf ("NnActivation.geglu", x)
    in
      A.mul (geluExact x1, x2)
    end

  val sigmoid = A.sigmoid

  fun hardsigmoid (x : 'a A.var) : 'a A.var =
    A.customVjpHigherOrder {
      forward = (fn [px] =>
        let
          fun fwd v =
            if v <= ~3.0 then 0.0
            else if v >= 3.0 then 1.0
            else v / 6.0 + 0.5
          fun bwd (v, g) =
            if v > ~3.0 andalso v < 3.0 then g / 6.0 else 0.0
        in
          (mapRealUnary fwd px, fn g => [mapRealBinary bwd (px, g)])
        end
        | _ => NnError.argError ("NnActivation.hardsigmoid", "internal arity")),
      forwardVar = SOME (fn [vx] =>
        let
          val px = A.primal vx
          val dt = A.dtype vx
          val z = Tensor.zerosLike px
          val active = Tensor.logicalAnd (
            Tensor.gt (px, scalarTensorLike (px, ~3.0)),
            Tensor.lt (px, scalarTensorLike (px, 3.0)))
          val half = A.const (scalarTensorLike (px, 0.5))
          val sixth = scalarOf (dt, 1.0 / 6.0)
          val y = A.clip {min = SOME (scalarOf (dt, 0.0)), max = SOME (scalarOf (dt, 1.0))}
                    (A.add (A.scale (sixth, vx), half))
          fun pb g = [A.whereOp (active, A.scale (sixth, g), A.const z)]
        in
          (y, pb)
        end
        | _ => NnError.argError ("NnActivation.hardsigmoid", "internal arity"))
    } [x]

  fun hardswish (x : 'a A.var) : 'a A.var =
    A.customVjpHigherOrder {
      forward = (fn [px] =>
        let
          fun fwd v =
            if v <= ~3.0 then 0.0
            else if v >= 3.0 then v
            else v * (v + 3.0) / 6.0
          fun bwd (v, g) =
            if v <= ~3.0 then 0.0
            else if v >= 3.0 then g
            else g * (2.0 * v + 3.0) / 6.0
        in
          (mapRealUnary fwd px, fn g => [mapRealBinary bwd (px, g)])
        end
        | _ => NnError.argError ("NnActivation.hardswish", "internal arity")),
      forwardVar = SOME (fn [vx] =>
        let
          val y = A.mul (vx, hardsigmoid vx)
          val px = A.primal vx
          val dt = A.dtype vx
          val leNeg3 = Tensor.le (px, scalarTensorLike (px, ~3.0))
          val gePos3 = Tensor.ge (px, scalarTensorLike (px, 3.0))
          val z = A.const (Tensor.zerosLike px)
          val midDeriv = A.add (A.scale (scalarOf (dt, 1.0 / 3.0), vx),
                                A.const (scalarTensorLike (px, 0.5)))
          val deriv = A.whereOp (leNeg3, z, A.whereOp (gePos3, A.const (Tensor.onesLike px), midDeriv))
        in
          (y, fn g => [A.mul (g, deriv)])
        end
        | _ => NnError.argError ("NnActivation.hardswish", "internal arity"))
    } [x]

  val tanh = A.tanh
  val softplus = A.softplus

  fun softplusWith {beta : real, threshold : real} (x : 'a A.var) : 'a A.var =
    let
      val opName = "NnActivation.softplusWith"
      val () = checkFinite (opName, "beta", beta)
      val () = checkFinite (opName, "threshold", threshold)
      val () =
        if beta <= 0.0 then NnError.argError (opName, "beta must be positive")
        else ()
    in
      A.customVjpHigherOrder {
        forward = (fn [px] =>
          let
            fun fwd v =
              let val bx = beta * v
              in
                if bx > threshold then v
                else (Real.max (bx, 0.0) + Special.log1p (Math.exp (~(Real.abs bx)))) / beta
              end
            fun bwd (v, g) =
              let val bx = beta * v
              in
                if bx > threshold then g
                else
                  let
                    val sigVal =
                      if bx >= 0.0 then 1.0 / (1.0 + Math.exp (~bx))
                      else let val ex = Math.exp bx in ex / (1.0 + ex) end
                  in
                    g * sigVal
                  end
              end
          in
            (mapRealUnary fwd px, fn g => [mapRealBinary bwd (px, g)])
          end
          | _ => NnError.argError (opName, "internal arity")),
        forwardVar = SOME (fn [vx] =>
          let
            val px = A.primal vx
            val dt = A.dtype vx
            val bx = A.scale (scalarOf (dt, beta), vx)
            val linMask = Tensor.gt (Tensor.mul (px, scalarTensorLike (px, beta)),
                                     scalarTensorLike (px, threshold))
            val sp = A.scale (scalarOf (dt, 1.0 / beta), A.softplus bx)
            val y = A.whereOp (linMask, vx, sp)
            val sigVal = A.sigmoid bx
            val ones = A.const (Tensor.onesLike px)
            val d = A.whereOp (linMask, ones, sigVal)
          in
            (y, fn g => [A.mul (g, d)])
          end
          | _ => NnError.argError (opName, "internal arity"))
      } [x]
    end

  fun mish (x : 'a A.var) : 'a A.var =
    A.customVjpHigherOrder {
      forward = (fn [px] =>
        let
          fun sigReal v =
            if v >= 0.0 then 1.0 / (1.0 + Math.exp (~v))
            else let val ex = Math.exp v in ex / (1.0 + ex) end
          fun spReal v = Real.max (v, 0.0) + Special.log1p (Math.exp (~(Real.abs v)))
          fun fwd v = v * Math.tanh (spReal v)
          fun bwd (v, g) =
            let
              val t = Math.tanh (spReal v)
              val s = sigReal v
              val d = t + v * (1.0 - t * t) * s
            in
              g * d
            end
        in
          (mapRealUnary fwd px, fn g => [mapRealBinary bwd (px, g)])
        end
        | _ => NnError.argError ("NnActivation.mish", "internal arity")),
      forwardVar = SOME (fn [vx] =>
        let
          val sp = A.softplus vx
          val t = A.tanh sp
          val s = A.sigmoid vx
          val y = A.mul (vx, t)
          val ones = A.const (Tensor.onesLike (A.primal vx))
          val d = A.add (t, A.mul (vx, A.mul (A.sub (ones, A.mul (t, t)), s)))
        in
          (y, fn g => [A.mul (g, d)])
        end
        | _ => NnError.argError ("NnActivation.mish", "internal arity"))
    } [x]

  fun softmax {axis : int} (x : 'a A.var) : 'a A.var =
    A.softmax {axis = axis} x

  fun logSoftmax {axis : int} (x : 'a A.var) : 'a A.var =
    A.logSoftmax {axis = axis} x

  fun stateless (f : 'a A.var -> 'a A.var) = {
    init = (fn _ => fn g => (ParamTree.empty, (), g)),
    apply = (fn (_, (), ctx, x) => (f x, (), ctx))
  }

  fun preluModule {numParameters : int, init : real} =
    let
      val opName = "NnActivation.preluModule"
      val () =
        if numParameters <= 0 then
          NnError.argError (opName, "numParameters must be positive")
        else checkFinite (opName, "init", init)
    in
      {
        init = (fn dt => fn g =>
          (ParamTree.singleton ("weight", NnInit.constant dt [numParameters] init), (), g)),
        apply = (fn (vt, (), ctx, x) =>
          let val w = ParamTree.lookupVar (vt, "weight")
          in (prelu {weight = w, input = x}, (), ctx) end)
      }
    end
end
