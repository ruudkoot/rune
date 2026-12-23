(* Negative compile-time test: incompatible ISO 80000 quantity kinds (energy vs torque). *)
structure Neg2 =
struct
  val bad = StaticQty.add (StaticQty.joules 10.0, StaticQty.newtonMeters 10.0)
end
