(* Continuous nonlinear optimization over `Tensor.f64` parameter tensors
   wrapping `Optimize.{lbfgs,lbfgsB,owlqn,conjugateGradient}` zero-copy over
   `Tensor.toRealVector` and `Tensor.fromRealVector`, translating any internal
   `MathError.Error` cleanly into `TensorError.Error`.

   Implements: TENSOR_OPTIMIZE *)
structure TensorOptimize :> TENSOR_OPTIMIZE =
struct
  type opt_result = {
    params : Tensor.f64,
    objective : real,
    iterations : int,
    converged : bool
  }

  fun hasSubstring (needle : string, hay : string) : bool =
    let
      val nLen = String.size needle
      val hLen = String.size hay
      fun matchAt (i, j) =
        if j >= nLen then true
        else if String.sub (hay, i + j) = String.sub (needle, j) then matchAt (i, j + 1)
        else false
      fun scan i =
        if i + nLen > hLen then false
        else if matchAt (i, 0) then true
        else scan (i + 1)
    in
      nLen = 0 orelse scan 0
    end

  fun translateMathError (whereName : string, {kind, msg, ...} : {kind : MathError.kind, oper : string, msg : string}) : 'a =
    let
      val code =
        case kind of
          MathError.DimensionMismatch => TensorError.ShapeMismatch
        | MathError.Singular => TensorError.SingularMatrix
        | MathError.Budget => TensorError.LimitExceeded
        | MathError.Domain =>
            if hasSubstring ("non-finite", msg) orelse hasSubstring ("NaN", msg) then
              TensorError.NonFiniteInput
            else
              TensorError.InvalidShape
        | _ => TensorError.InvalidShape
    in
      TensorError.fail (code, whereName ^ ": " ^ msg)
    end

  fun tensorToRvChecked (whereName : string, t : Tensor.f64) : RealVector.vector =
    let
      val rv = Tensor.toRealVector t
    in
      if RealVector.all Real.isFinite rv then rv
      else TensorError.fail (TensorError.NonFiniteInput,
             whereName ^ ": tensor contains non-finite value")
    end

  fun checkInitial (whereName : string, initial : Tensor.f64) : int list * RealVector.vector =
    let
      val shp = Tensor.shape initial
      val () =
        if Tensor.size initial <= 0 then
          TensorError.fail (TensorError.InvalidShape,
            whereName ^ ": initial tensor must be non-empty")
        else ()
    in
      (shp, tensorToRvChecked (whereName ^ " initial", initial))
    end

  fun wrapObjective (whereName : string, shp : int list, objective : Tensor.f64 -> real)
                    : RealVector.vector -> real =
    let
      val firstCall = ref true
    in
      fn (rv : RealVector.vector) =>
        let
          val y = objective (Tensor.fromRealVector (shp, rv))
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
               : RealVector.vector -> RealVector.vector =
    let
      val firstCall = ref true
    in
      fn (rv : RealVector.vector) =>
        let
          val gTen = grad (Tensor.fromRealVector (shp, rv))
        in
          if Tensor.shape gTen <> shp then
            TensorError.fail (TensorError.ShapeMismatch,
              whereName ^ ": gradient tensor shape mismatch")
          else if !firstCall then
            (firstCall := false;
             tensorToRvChecked (whereName ^ " initial gradient", gTen))
          else
            Tensor.toRealVector gTen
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
      val (shp, initRv) = checkInitial ("lbfgs", initial)
      val res =
        Optimize.lbfgs {
          objective = wrapObjective ("lbfgs", shp, objective),
          grad = wrapGrad ("lbfgs", shp, grad),
          initial = initRv,
          historySize = historySize,
          gradTol = gradTol,
          stepTol = stepTol,
          maxIter = maxIter
        }
        handle MathError.Error err => translateMathError ("lbfgs", err)
    in
      {params = Tensor.fromRealVector (shp, #params res),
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
      val (shp, initRv) = checkInitial ("lbfgsB", initial)
      val dim = RealVector.length initRv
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
          initial = initRv,
          lower = lower,
          upper = upper,
          historySize = historySize,
          gradTol = gradTol,
          stepTol = stepTol,
          maxIter = maxIter
        }
        handle MathError.Error err => translateMathError ("lbfgsB", err)
    in
      {params = Tensor.fromRealVector (shp, #params res),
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
      val (shp, initRv) = checkInitial ("owlqn", initial)
      val () =
        if Tensor.shape l1Weights <> shp then
          TensorError.fail (TensorError.ShapeMismatch,
            "owlqn: l1Weights tensor shape mismatch")
        else ()
      val wRv = tensorToRvChecked ("owlqn l1Weights", l1Weights)
      val () =
        if RealVector.all (fn w => w >= 0.0) wRv then ()
        else
          TensorError.fail (TensorError.InvalidShape,
            "owlqn: l1Weights must be non-negative")
      val res =
        Optimize.owlqn {
          objective = wrapObjective ("owlqn", shp, objective),
          grad = wrapGrad ("owlqn", shp, grad),
          initial = initRv,
          l1Weights = wRv,
          historySize = historySize,
          gradTol = gradTol,
          stepTol = stepTol,
          maxIter = maxIter
        }
        handle MathError.Error err => translateMathError ("owlqn", err)
    in
      {params = Tensor.fromRealVector (shp, #params res),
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
      val (shp, initRv) = checkInitial ("conjugateGradient", initial)
      val res =
        Optimize.conjugateGradient {
          objective = wrapObjective ("conjugateGradient", shp, objective),
          grad = wrapGrad ("conjugateGradient", shp, grad),
          initial = initRv,
          gradTol = gradTol,
          maxIter = maxIter
        }
        handle MathError.Error err => translateMathError ("conjugateGradient", err)
    in
      {params = Tensor.fromRealVector (shp, #params res),
       objective = #objective res,
       iterations = #iterations res,
       converged = #converged res}
    end
end
