(* Zero-copy cross-library tensor bridge between `lib/tensor` and `lib/relation`
   (`RelCol.col_data`).

   Implements: TENSOR_RELATION *)
structure TensorRelation :> TENSOR_RELATION =
struct
  fun fromRelColF64 (d : RelCol.col_data) : Tensor.f64 =
    case RelCol.dataKind d of
      RelCol.KReal =>
        if RelCol.hasNulls d then
          TensorError.fail (TensorError.InvalidFormat,
            "fromRelColF64: column '" ^ RelCol.dataName d ^ "' contains nulls")
        else
          let
            val col = RelCol.real (RelCol.dataName d)
            val rv = RelCol.toRealVector col d
          in
            Tensor.fromRealVector ([RealVector.length rv], rv)
          end
    | k =>
        TensorError.fail (TensorError.UnsupportedDtype,
          "fromRelColF64: expected KReal column, got " ^ RelCol.kindToString k)

  fun toRelColF64 (col : real RelCol.col, t : Tensor.f64) : RelCol.col_data =
    case Tensor.shape t of
      [_] => RelCol.fromRealVector col (Tensor.toRealVector t)
    | _ => TensorError.fail (TensorError.ShapeMismatch, "toRelColF64: expected 1-D f64 tensor")
end
