(* Negative compile-time test: incompatible physical dimensions (length vs time). *)
structure Neg1 =
struct
  val bad = StaticQty.add (StaticQty.meters 1.0, StaticQty.seconds 1.0)
end
