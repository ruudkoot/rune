(* NAG Mark 31.1 Chapter X01 mathematical constants compatibility facade.

   Implements: NAG_X01 *)
structure NagX01 :> NAG_X01 =
struct
  val x01aa = FloatConst.pi
  val x01ab = FloatConst.eulerGamma

  val nag_pi = FloatConst.pi
  val nag_euler = FloatConst.eulerGamma
end
