(* Certified arbitrary-precision ball linear algebra bridge between
   `lib/tensor` and `lib/math/realinf` (`RealBall.t`, `ComplexBall.t`,
   and `BallLinAlg`).

   Implements: TENSOR_REALINF *)
structure TensorRealInf :> TENSOR_REALINF =
struct
  fun checkPrec (opName : string, prec : int) : unit =
    if prec <= 0 then
      TensorError.fail (TensorError.InvalidShape, opName ^ ": precision must be positive")
    else ()

  fun realBallDtype (prec : int) : RealBall.t TensorDtype.dtype =
    let
      val () = checkPrec ("realBallDtype", prec)
      val ringOps : RealBall.t TensorDtype.ring_ops = {
        zero = RealBall.zero,
        one = RealBall.one,
        add = RealBall.add prec,
        sub = RealBall.sub prec,
        mul = RealBall.mul prec,
        neg = RealBall.neg,
        eq = fn (a, b) => RealBall.eq (a, b) = RealBall.SurelyTrue,
        toString = fn a => RealBall.toBallString (16, a)
      }
      val fieldOps : RealBall.t TensorDtype.field_ops = {
        ring = ringOps,
        div = RealBall.divide prec,
        inv = RealBall.inv prec,
        isZero = RealBall.isZero,
        abs = SOME (fn a => Real.abs (RealBall.toReal a))
      }
    in
      TensorDtype.field ("RealBall(" ^ Int.toString prec ^ ")", fieldOps)
    end

  fun complexBallDtype (prec : int) : ComplexBall.t TensorDtype.dtype =
    let
      val () = checkPrec ("complexBallDtype", prec)
      val ringOps : ComplexBall.t TensorDtype.ring_ops = {
        zero = ComplexBall.zero,
        one = ComplexBall.one,
        add = ComplexBall.add prec,
        sub = ComplexBall.sub prec,
        mul = ComplexBall.mul prec,
        neg = ComplexBall.neg,
        eq = fn (a, b) => ComplexBall.eq (a, b) = RealBall.SurelyTrue,
        toString = fn z => ComplexBall.toBallString (16, z)
      }
      val fieldOps : ComplexBall.t TensorDtype.field_ops = {
        ring = ringOps,
        div = ComplexBall.divide prec,
        inv = ComplexBall.inv prec,
        isZero = ComplexBall.isZero,
        abs = SOME (fn z => Real.abs (RealBall.toReal (ComplexBall.abs prec z)))
      }
    in
      TensorDtype.field ("ComplexBall(" ^ Int.toString prec ^ ")", fieldOps)
    end

  fun toBallMat (t : RealBall.t Tensor.t) : BallLinAlg.real_mat =
    case Tensor.shape t of
      [r, c] =>
        if r = 0 orelse c = 0 then
          TensorError.fail (TensorError.InvalidShape, "toBallMat: BallLinAlg requires non-empty matrices")
        else
          let
            val rows = List.tabulate (r, fn i => List.tabulate (c, fn j => Tensor.get (t, [i, j])))
          in
            BallLinAlg.realFromLists rows
            handle MathError.Error {msg, ...} =>
              TensorError.fail (TensorError.LimitExceeded, "toBallMat: " ^ msg)
          end
    | _ => TensorError.fail (TensorError.ShapeMismatch, "toBallMat: expected rank-2 RealBall tensor")

  fun fromBallMat (prec : int) (m : BallLinAlg.real_mat) : RealBall.t Tensor.t =
    let
      val dt = realBallDtype prec
      val r = BallLinAlg.realRows m
      val c = BallLinAlg.realCols m
      val rows = BallLinAlg.realToLists m
    in
      Tensor.fromList dt ([r, c], List.concat rows)
    end

  fun toComplexBallMat (t : ComplexBall.t Tensor.t) : BallLinAlg.complex_mat =
    case Tensor.shape t of
      [r, c] =>
        if r = 0 orelse c = 0 then
          TensorError.fail (TensorError.InvalidShape, "toComplexBallMat: BallLinAlg requires non-empty matrices")
        else
          let
            val rows = List.tabulate (r, fn i => List.tabulate (c, fn j => Tensor.get (t, [i, j])))
          in
            BallLinAlg.complexFromLists rows
            handle MathError.Error {msg, ...} =>
              TensorError.fail (TensorError.LimitExceeded, "toComplexBallMat: " ^ msg)
          end
    | _ => TensorError.fail (TensorError.ShapeMismatch, "toComplexBallMat: expected rank-2 ComplexBall tensor")

  fun fromComplexBallMat (prec : int) (m : BallLinAlg.complex_mat) : ComplexBall.t Tensor.t =
    let
      val dt = complexBallDtype prec
      val r = BallLinAlg.complexRows m
      val c = BallLinAlg.complexCols m
      val rows = BallLinAlg.complexToLists m
    in
      Tensor.fromList dt ([r, c], List.concat rows)
    end
end
