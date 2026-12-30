(* NAG Mark 31.1 Chapter `X02` IEEE-754 machine constants compatibility facade.

   Shallow delegation over `FloatConst` exposing canonical NAG `X02` short
   names and descriptive long-name aliases.

   Area: Mathematics

   Equivalents: NAG Mark 31.1 `X02` (`x02aj`, `x02ak`, `x02al`, `x02am`,
   `x02be`, `x02bh`, `x02bj`, `x02bk`, `x02bl`, `x02da`, `x02dj`);
   `FloatConst`; NumPy `np.finfo(np.float64)`. *)
signature NAG_X02 =
sig
  (* ---- Canonical short names ---- *)

  (* Machine precision unit roundoff `2^~53` (`FloatConst.unitRoundoff`).

     Equivalents: NAG `x02aj` (`nag_machine_precision`); `FloatConst.unitRoundoff`. *)
  val x02aj : real

  (* Smallest positive normal IEEE-754 binary64 number (`FloatConst.minNormalPos`).

     Equivalents: NAG `x02ak` (`nag_real_smallest_positive`); `FloatConst.minNormalPos`. *)
  val x02ak : real

  (* Largest finite IEEE-754 binary64 number (`FloatConst.maxFinite`).

     Equivalents: NAG `x02al` (`nag_real_largest_number`); `FloatConst.maxFinite`. *)
  val x02al : real

  (* Safe positive small threshold whose reciprocal does not overflow (`FloatConst.safeMin`).

     Equivalents: NAG `x02am` (`nag_real_safe_small_number`); `FloatConst.safeMin`. *)
  val x02am : real

  (* Maximum number of significant decimal digits (`FloatConst.decimalDigits`).

     Equivalents: NAG `x02be` (`nag_machine_decimal_digits`); `FloatConst.decimalDigits`. *)
  val x02be : int

  (* Floating-point radix base `2` (`FloatConst.radix`).

     Equivalents: NAG `x02bh` (`nag_machine_radix`); `FloatConst.radix`. *)
  val x02bh : int

  (* Number of binary significand precision bits `53` (`FloatConst.digits`).

     Equivalents: NAG `x02bj` (`nag_machine_digits`); `FloatConst.digits`. *)
  val x02bj : int

  (* Minimum unbiased normal exponent `~1021` (`FloatConst.minExp`).

     Equivalents: NAG `x02bk` (`nag_real_min_exp`); `FloatConst.minExp`. *)
  val x02bk : int

  (* Maximum unbiased normal exponent `1024` (`FloatConst.maxExp`).

     Equivalents: NAG `x02bl` (`nag_real_max_exp`); `FloatConst.maxExp`. *)
  val x02bl : int

  (* `true` when IEEE-754 gradual underflow (subnormals) is supported (`FloatConst.hasSubnormals`).

     Equivalents: NAG `x02da` (`nag_underflow_gradual`); `FloatConst.hasSubnormals`. *)
  val x02da : bool

  (* `true` when arithmetic rounds to nearest even (`FloatConst.roundsToNearest`).

     Equivalents: NAG `x02dj` (`nag_machine_rounds`); `FloatConst.roundsToNearest`. *)
  val x02dj : bool

  (* ---- Descriptive long-name aliases ---- *)

  (* Machine precision unit roundoff `2^~53` (`x02aj`).

     Equivalents: NAG `x02aj` (`nag_machine_precision`). *)
  val nag_machine_precision : real

  (* Smallest positive normal number (`x02ak`).

     Equivalents: NAG `x02ak` (`nag_real_smallest_positive`). *)
  val nag_real_smallest_positive : real

  (* Largest finite representable number (`x02al`).

     Equivalents: NAG `x02al` (`nag_real_largest_number`). *)
  val nag_real_largest_number : real

  (* Safe positive small number whose reciprocal does not overflow (`x02am`).

     Equivalents: NAG `x02am` (`nag_real_safe_small_number`). *)
  val nag_real_safe_small_number : real

  (* Number of base-10 precision digits (`x02be`).

     Equivalents: NAG `x02be` (`nag_machine_decimal_digits`). *)
  val nag_machine_decimal_digits : int

  (* Floating-point radix (`x02bh`).

     Equivalents: NAG `x02bh` (`nag_machine_radix`). *)
  val nag_machine_radix : int

  (* Number of binary significand bits (`x02bj`).

     Equivalents: NAG `x02bj` (`nag_machine_digits`). *)
  val nag_machine_digits : int

  (* Minimum unbiased normal exponent (`x02bk`).

     Equivalents: NAG `x02bk` (`nag_real_min_exp`). *)
  val nag_real_min_exp : int

  (* Maximum unbiased normal exponent (`x02bl`).

     Equivalents: NAG `x02bl` (`nag_real_max_exp`). *)
  val nag_real_max_exp : int

  (* `true` when gradual underflow is supported (`x02da`).

     Equivalents: NAG `x02da` (`nag_underflow_gradual`). *)
  val nag_underflow_gradual : bool

  (* `true` when arithmetic rounds to nearest (`x02dj`).

     Equivalents: NAG `x02dj` (`nag_machine_rounds`). *)
  val nag_machine_rounds : bool

  (* Machine epsilon `2^~52` (`FloatConst.machineEps`, twice `x02aj`).

     Equivalents: NumPy `finfo.eps`; `FloatConst.machineEps`. *)
  val nag_machine_eps : real

  (* Smallest positive subnormal number (`FloatConst.minSubnormalPos`).

     Equivalents: `FloatConst.minSubnormalPos`. *)
  val nag_real_smallest_subnormal : real

  (* `nag_real_ulp x` returns the unit in the last place at finite `x`.

     Raises: `MathError.Error` if `x` is non-finite.

     Equivalents: `FloatConst.ulp`. *)
  val nag_real_ulp : real -> real
end
