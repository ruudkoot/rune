(* NAG Mark 31.1 Chapter X02 IEEE-754 machine constants compatibility facade.

   Implements: NAG_X02 *)
structure NagX02 :> NAG_X02 =
struct
  val x02aj = FloatConst.unitRoundoff
  val x02ak = FloatConst.minNormalPos
  val x02al = FloatConst.maxFinite
  val x02am = FloatConst.safeMin
  val x02be = FloatConst.decimalDigits
  val x02bh = FloatConst.radix
  val x02bj = FloatConst.digits
  val x02bk = FloatConst.minExp
  val x02bl = FloatConst.maxExp
  val x02da = FloatConst.hasSubnormals
  val x02dj = FloatConst.roundsToNearest

  val nag_machine_precision = FloatConst.unitRoundoff
  val nag_real_smallest_positive = FloatConst.minNormalPos
  val nag_real_largest_number = FloatConst.maxFinite
  val nag_real_safe_small_number = FloatConst.safeMin
  val nag_machine_decimal_digits = FloatConst.decimalDigits
  val nag_machine_radix = FloatConst.radix
  val nag_machine_digits = FloatConst.digits
  val nag_real_min_exp = FloatConst.minExp
  val nag_real_max_exp = FloatConst.maxExp
  val nag_underflow_gradual = FloatConst.hasSubnormals
  val nag_machine_rounds = FloatConst.roundsToNearest
  val nag_machine_eps = FloatConst.machineEps
  val nag_real_smallest_subnormal = FloatConst.minSubnormalPos
  val nag_real_ulp = FloatConst.ulp
end
