(* Negative compile-time test: disallowed affine point + point addition. *)
structure Neg3 =
struct
  val bad = StaticQty.pointAdd (StaticQty.celsiusPoint 20.0, StaticQty.celsiusPoint 10.0)
end
