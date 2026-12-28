(* Continuous nonlinear optimization over `Tensor.f64` parameter tensors
   wrapping `Optimize.{lbfgs,lbfgsB,owlqn,conjugateGradient}` over
   `Tensor.toRealVector` and `Tensor.fromRealVector`.

   Implements: TENSOR_OPTIMIZE *)
structure TensorOptimize :> TENSOR_OPTIMIZE =
struct
  type opt_result = {
    params : Tensor.f64,
    objective : real,
    iterations : int,
    converged : bool
  }

  fun rvToBoxed (rv : RealVector.vector) : real vector =
    Vector.tabulate (RealVector.length rv, fn i => RealVector.sub (rv, i))

  fun boxedToRv (v : real vector) : RealVector.vector =
    RealVector.tabulate (Vector.length v, fn i => Vector.sub (v, i))

  fun tensorToVecChecked (whereName : string, t : Tensor.f64) : real vector =
    let
      val rv = Tensor.toRealVector t
    in
      if RealVector.all Real.isFinite rv then rvToBoxed rv
      else TensorError.fail (TensorError.NonFiniteInput,
             whereName ^ ": tensor contains non-finite value")
    end

  fun vecToTensor (shp : int list, v : real vector) : Tensor.f64 =
    Tensor.fromRealVector (shp, boxedToRv v)

  fun checkInitial (whereName : string, initial : Tensor.f64) : int list * real vector =
    let
      val shp = Tensor.shape initial
      val () =
        if Tensor.size initial <= 0 then
          TensorError.fail (TensorError.InvalidShape,
            whereName ^ ": initial tensor must be non-empty")
        else ()
    in
      (shp, tensorToVecChecked (whereName ^ " initial", initial))
    end

  fun wrapObjective (whereName : string, shp : int list, objective : Tensor.f64 -> real)
                    : real vector -> real =
    let
      val firstCall = ref true
    in
      fn (v : real vector) =>
        let
          val y = objective (vecToTensor (shp, v))
        in
          if !firstCall then
            (firstCall := false;
             if Real.isFinite y then y
             else TensorError.fail (TensorError.NonFiniteInput,
                    whereName ^ ": initial objective returned non-finite value"))
          else
            y
        end
    end

  fun wrapGrad (whereName : string, shp : int list, grad : Tensor.f64 -> Tensor.f64)
               : real vector -> real vector =
    let
      val firstCall = ref true
    in
      fn (v : real vector) =>
        let
          val gTen = grad (vecToTensor (shp, v))
        in
          if Tensor.shape gTen <> shp then
            TensorError.fail (TensorError.ShapeMismatch,
              whereName ^ ": gradient tensor shape mismatch")
          else if !firstCall then
            (firstCall := false;
             tensorToVecChecked (whereName ^ " initial gradient", gTen))
          else
            rvToBoxed (Tensor.toRealVector gTen)
        end
    end

  fun lbfgs {
      objective : Tensor.f64 -> real,
      grad : Tensor.f64 -> Tensor.f64,
      initial : Tensor.f64,
      historySize : int,
      gradTol : real,
      stepTol : real,
      maxIter : int
    } : opt_result =
    let
      val (shp, initVec) = checkInitial ("lbfgs", initial)
      val res =
        Optimize.lbfgs {
          objective = wrapObjective ("lbfgs", shp, objective),
          grad = wrapGrad ("lbfgs", shp, grad),
          initial = initVec,
          historySize = historySize,
          gradTol = gradTol,
          stepTol = stepTol,
          maxIter = maxIter
        }
    in
      {params = vecToTensor (shp, #params res),
       objective = #objective res,
       iterations = #iterations res,
       converged = #converged res}
    end

  fun lbfgsB {
      objective : Tensor.f64 -> real,
      grad : Tensor.f64 -> Tensor.f64,
      initial : Tensor.f64,
      lower : real option vector,
      upper : real option vector,
      historySize : int,
      gradTol : real,
      stepTol : real,
      maxIter : int
    } : opt_result =
    let
      val (shp, initVec) = checkInitial ("lbfgsB", initial)
      val dim = Vector.length initVec
      val () =
        if Vector.length lower <> dim then
          TensorError.fail (TensorError.ShapeMismatch,
            "lbfgsB: lower bounds length mismatch")
        else if Vector.length upper <> dim then
          TensorError.fail (TensorError.ShapeMismatch,
            "lbfgsB: upper bounds length mismatch")
        else ()
      fun checkBounds i =
        if i >= dim then ()
        else
          let
            val loOpt = Vector.sub (lower, i)
            val hiOpt = Vector.sub (upper, i)
            val () =
              case loOpt of
                NONE => ()
              | SOME lo =>
                  if Real.isNan lo then
                    TensorError.fail (TensorError.NonFiniteInput,
                      "lbfgsB: lower bound is NaN")
                  else if Real.== (lo, Real.posInf) then
                    TensorError.fail (TensorError.InvalidShape,
                      "lbfgsB: lower bound cannot be +Inf")
                  else ()
            val () =
              case hiOpt of
                NONE => ()
              | SOME hi =>
                  if Real.isNan hi then
                    TensorError.fail (TensorError.NonFiniteInput,
                      "lbfgsB: upper bound is NaN")
                  else if Real.== (hi, Real.negInf) then
                    TensorError.fail (TensorError.InvalidShape,
                      "lbfgsB: upper bound cannot be -Inf")
                  else ()
            val () =
              case (loOpt, hiOpt) of
                (SOME lo, SOME hi) =>
                  if lo > hi then
                    TensorError.fail (TensorError.InvalidShape,
                      "lbfgsB: lower bound exceeds upper bound")
                  else ()
              | _ => ()
          in
            checkBounds (i + 1)
          end
      val () = checkBounds 0
      val res =
        Optimize.lbfgsB {
          objective = wrapObjective ("lbfgsB", shp, objective),
          grad = wrapGrad ("lbfgsB", shp, grad),
          initial = initVec,
          lower = lower,
          upper = upper,
          historySize = historySize,
          gradTol = gradTol,
          stepTol = stepTol,
          maxIter = maxIter
        }
    in
      {params = vecToTensor (shp, #params res),
       objective = #objective res,
       iterations = #iterations res,
       converged = #converged res}
    end

  fun owlqn {
      objective : Tensor.f64 -> real,
      grad : Tensor.f64 -> Tensor.f64,
      initial : Tensor.f64,
      l1Weights : Tensor.f64,
      historySize : int,
      gradTol : real,
      stepTol : real,
      maxIter : int
    } : opt_result =
    let
      val (shp, initVec) = checkInitial ("owlqn", initial)
      val () =
        if Tensor.shape l1Weights <> shp then
          TensorError.fail (TensorError.ShapeMismatch,
            "owlqn: l1Weights tensor shape mismatch")
        else ()
      val wVec = tensorToVecChecked ("owlqn l1Weights", l1Weights)
      val () =
        if Vector.all (fn w => w >= 0.0) wVec then ()
        else
          TensorError.fail (TensorError.InvalidShape,
            "owlqn: l1Weights must be non-negative")
      val res =
        Optimize.owlqn {
          objective = wrapObjective ("owlqn", shp, objective),
          grad = wrapGrad ("owlqn", shp, grad),
          initial = initVec,
          l1Weights = wVec,
          historySize = historySize,
          gradTol = gradTol,
          stepTol = stepTol,
          maxIter = maxIter
        }
    in
      {params = vecToTensor (shp, #params res),
       objective = #objective res,
       iterations = #iterations res,
       converged = #converged res}
    end

  fun conjugateGradient {
      objective : Tensor.f64 -> real,
      grad : Tensor.f64 -> Tensor.f64,
      initial : Tensor.f64,
      gradTol : real,
      maxIter : int
    } : opt_result =
    let
      val (shp, initVec) = checkInitial ("conjugateGradient", initial)
      val res =
        Optimize.conjugateGradient {
          objective = wrapObjective ("conjugateGradient", shp, objective),
          grad = wrapGrad ("conjugateGradient", shp, grad),
          initial = initVec,
          gradTol = gradTol,
          maxIter = maxIter
        }
    in
      {params = vecToTensor (shp, #params res),
       objective = #objective res,
       iterations = #iterations res,
       converged = #converged res}
    end
end
