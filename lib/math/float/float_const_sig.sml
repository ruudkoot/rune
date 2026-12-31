(* Mathematical constants and IEEE-754 binary64 machine-precision inquiries.

   Zero-tensor pure SML '97 constants for numerical algorithms in
   `lib/math/float` and higher numerical libraries.

   Area: Mathematics

   Equivalents: NAG Mark 31.1 `X01` (`x01aa`, `x01ab`), `X02` (`x02aj`,
   `x02ak`, `x02al`, `x02am`, `x02be`, `x02bh`, `x02bj`, `x02bk`, `x02bl`,
   `x02da`, `x02dj`); C `<float.h>` / `<math.h>`; NumPy `np.finfo(np.float64)`. *)
signature FLOAT_CONST =
sig
  (* ---- Mathematical constants (`X01`) ---- *)

  (* Ratio of a circle's circumference to its diameter (`3.1415926535897932...`).

     Equivalents: NAG `x01aa` (`nag_pi`). *)
  val pi : real

  (* Constant `2 * pi`. *)
  val twoPi : real

  (* Constant `pi / 2`. *)
  val halfPi : real

  (* Constant `1 / pi`. *)
  val invPi : real

  (* Constant `2 / sqrt(pi)`. *)
  val twoOverSqrtPi : real

  (* Euler's number `e = exp(1)`. *)
  val e : real

  (* Natural logarithm `ln 2`. *)
  val ln2 : real

  (* Natural logarithm `ln 10`. *)
  val ln10 : real

  (* Euler-Mascheroni constant `gamma` (`0.5772156649015328...`).

     Equivalents: NAG `x01ab` (`nag_euler`). *)
  val eulerGamma : real

  (* Catalan's constant `G` (`0.9159655941772190...`). *)
  val catalan : real

  (* Square root `sqrt 2`. *)
  val sqrt2 : real

  (* Square root `sqrt pi`. *)
  val sqrtPi : real

  (* Square root `sqrt(2 * pi)`. *)
  val sqrt2Pi : real

  (* Natural logarithm `ln(sqrt(2 * pi))`. *)
  val lnSqrt2Pi : real

  (* Golden ratio `(1 + sqrt 5) / 2`. *)
  val goldenRatio : real

  (* ---- IEEE-754 binary64 machine constants (`X02`) ---- *)

  (* Floating-point radix (`2`).

     Equivalents: NAG `x02bh` (`nag_machine_radix`). *)
  val radix : int

  (* Number of significand bits (`53`).

     Equivalents: NAG `x02bj` (`nag_machine_digits`). *)
  val digits : int

  (* Base-10 precision digits (`15`).

     Equivalents: NAG `x02be` (`nag_machine_decimal_digits`). *)
  val decimalDigits : int

  (* Machine epsilon `2^~52` (distance from `1.0` to the next representable `real`).

     Equivalents: NAG `x02aj` (`nag_machine_precision`, scaled by 2); NumPy `finfo.eps`. *)
  val machineEps : real

  (* Unit roundoff `2^~53` (`0.5 * machineEps`, matching NAG `x02aj`).

     Equivalents: NAG `x02aj` (`nag_machine_precision`). *)
  val unitRoundoff : real

  (* Smallest positive normal number (`2^~1022`).

     Equivalents: NAG `x02ak` (`nag_real_smallest_positive`). *)
  val minNormalPos : real

  (* Smallest positive subnormal number (`2^~1074`). *)
  val minSubnormalPos : real

  (* Safe positive threshold `safeMin` such that `1.0 / safeMin` does not overflow.

     Equivalents: NAG `x02am` (`nag_real_safe_small_number`); LAPACK `dlamch("S")`. *)
  val safeMin : real

  (* Largest finite representable `real`.

     Equivalents: NAG `x02al` (`nag_real_largest_number`). *)
  val maxFinite : real

  (* Minimum unbiased normal exponent (`~1021` in LAPACK/NAG 1-based convention).

     Equivalents: NAG `x02bk` (`nag_real_min_exp`). *)
  val minExp : int

  (* Maximum unbiased normal exponent (`1024` in LAPACK/NAG 1-based convention).

     Equivalents: NAG `x02bl` (`nag_real_max_exp`). *)
  val maxExp : int

  (* `true` when IEEE-754 gradual underflow (subnormals) is supported.

     Equivalents: NAG `x02da` (`nag_underflow_gradual`). *)
  val hasSubnormals : bool

  (* `true` when arithmetic rounds to nearest even by default.

     Equivalents: NAG `x02dj` (`nag_machine_rounds`). *)
  val roundsToNearest : bool

  (* `ulp x` returns the unit in the last place at finite `x`.

     Raises: `MathError.Error` with `MathError.Domain` if `x` is non-finite. *)
  val ulp : real -> real
end
