(* Exact integer bit, radix-digit, shift, valuation, and integer-root
   operations over Rune's GMP-backed `IntInf.int`.

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `binary`, `digits`, `fromdigits`, `bitand`, `bitor`,
   `bitxor`, `bitneg`, `bitnegimply`, `bittest`, `bitset`, `bitclear`,
   `bitflip`, `hammingweight`, `sumdigits`, `shift`, `shiftmul`, `valuation`,
   `logint`, `sqrtint`, `sqrtnint`, `issquare`, `ispower`, `ispolygonal`,
   `exponent`. *)
signature MATH_BITS =
sig
  (* ---- Radix digits and bit operations ---- *)

  (* `digits (x, base)` returns the big-endian digits of `|x|` in `base >= 2` (`[]` for `0`).

     Raises: `MathError.Error` with `Domain` if `base < 2`.

     Equivalents: PARI/GP `digits`; Mathematica `IntegerDigits`; SageMath `Integer.digits`. *)
  val digits : IntInf.int * IntInf.int -> IntInf.int list

  (* `fromDigits (ds, base)` evaluates big-endian digits `ds` in `base >= 2`.

     Raises: `MathError.Error` with `Domain` if `base < 2`.

     Equivalents: PARI/GP `fromdigits`; Mathematica `FromDigits`. *)
  val fromDigits : IntInf.int list * IntInf.int -> IntInf.int

  (* `binary x` returns the big-endian binary digits (`0`/`1`) of `|x|`.

     Equivalents: PARI/GP `binary`. *)
  val binary : IntInf.int -> int list

  (* `sumDigits (x, base)` returns the sum of base-`base` digits of `|x|`.

     Equivalents: PARI/GP `sumdigits`. *)
  val sumDigits : IntInf.int * IntInf.int -> IntInf.int

  (* `hammingWeight x` returns the number of 1-bits in `|x|` (`popcount`).

     Equivalents: PARI/GP `hammingweight`; FLINT `fmpz_popcnt`; SageMath `Integer.popcount`. *)
  val hammingWeight : IntInf.int -> int

  (* `bitLength x` returns the bit length of `|x|` (`0` for `0`).

     Equivalents: FLINT `fmpz_bits`; SageMath `Integer.nbits`. *)
  val bitLength : IntInf.int -> int

  (* `bitTest (x, n)` tests bit `n >= 0` of two's-complement `x`.

     Equivalents: PARI/GP `bittest`. *)
  val bitTest : IntInf.int * int -> bool

  (* `bitSet (x, n)` returns `x` with bit `n >= 0` set to `1`.

     Equivalents: PARI/GP `bitset`. *)
  val bitSet : IntInf.int * int -> IntInf.int

  (* `bitClear (x, n)` returns `x` with bit `n >= 0` cleared to `0`.

     Equivalents: PARI/GP `bitclear`. *)
  val bitClear : IntInf.int * int -> IntInf.int

  (* `bitFlip (x, n)` returns `x` with bit `n >= 0` toggled.

     Equivalents: PARI/GP `bitflip`. *)
  val bitFlip : IntInf.int * int -> IntInf.int

  (* `bitNeg (x, nOpt)` computes bitwise negation (`~x - 1`), truncated to `n` bits when `SOME n` (`n >= 0`).

     Equivalents: PARI/GP `bitneg`. *)
  val bitNeg : IntInf.int * int option -> IntInf.int

  (* `bitNegImply (x, y)` computes `x andb (notb y)`.

     Equivalents: PARI/GP `bitnegimply`. *)
  val bitNegImply : IntInf.int * IntInf.int -> IntInf.int

  (* `shift (x, n)` shifts `x` left by `n` bits (`n >= 0`) or right by `-n` bits toward zero (`n < 0`).

     Equivalents: PARI/GP `shift`. *)
  val shift : IntInf.int * int -> IntInf.int

  (* ---- Valuations, logarithms, and exact integer roots ---- *)

  (* `valuation (x, p)` returns `(v, u)` with `x = p^v * u` and `p` not dividing `u`, or `NONE` if `x = 0`.

     Raises: `MathError.Error` with `Domain` if `|p| <= 1`.

     Equivalents: PARI/GP `valuation`; FLINT `fmpz_remove`; SageMath `Integer.valuation`. *)
  val valuation : IntInf.int * IntInf.int -> (int * IntInf.int) option

  (* `valuationRat (r, p)` returns the signed `p`-adic valuation of nonzero rational `r`, or `NONE` if `r = 0`. *)
  val valuationRat : Rational.t * IntInf.int -> int option

  (* `logInt (x, b)` returns `(e, b^e)` where `e = floor(log_b x)` for `x >= 1`, `b >= 2`.

     Raises: `MathError.Error` with `Domain` if `x < 1` or `b < 2`.

     Equivalents: PARI/GP `logint`; FLINT `fmpz_flog`. *)
  val logInt : IntInf.int * IntInf.int -> int * IntInf.int

  (* `sqrtInt x` returns `(s, rem)` with `s = floor(sqrt x)` and `rem = x - s^2` for `x >= 0`.

     Raises: `MathError.Error` with `Domain` if `x < 0`.

     Equivalents: PARI/GP `sqrtint`; FLINT `fmpz_sqrtrem`; SymPy `integer_nthroot`. *)
  val sqrtInt : IntInf.int -> IntInf.int * IntInf.int

  (* `sqrtnInt (x, n)` returns `floor(x^(1/n))` for `x >= 0`, `n >= 1`.

     Raises: `MathError.Error` with `Domain` if `x < 0` or `n < 1`.

     Equivalents: PARI/GP `sqrtnint`; FLINT `fmpz_root`; SymPy `integer_nthroot`. *)
  val sqrtnInt : IntInf.int * int -> IntInf.int

  (* `isSquare x` returns `SOME s` (`s >= 0`) if `x = s^2`, or `NONE` otherwise.

     Equivalents: PARI/GP `issquare`; FLINT `fmpz_is_square`; SageMath `Integer.is_square`. *)
  val isSquare : IntInf.int -> IntInf.int option

  (* `isPower (x, kOpt)` checks whether `x = r^k` (for specific `k >= 2`, or largest `k >= 2` when `NONE`).

     Equivalents: PARI/GP `ispower`; FLINT `fmpz_is_perfect_power`; SymPy `perfect_power`. *)
  val isPower : IntInf.int * int option -> (int * IntInf.int) option

  (* `isPolygonal (x, s)` returns `SOME n` if `x` is the `n`-th `s`-gonal number (`s >= 3`), or `NONE`.

     Raises: `MathError.Error` with `Domain` if `s < 3`.

     Equivalents: PARI/GP `ispolygonal`. *)
  val isPolygonal : IntInf.int * IntInf.int -> IntInf.int option
end
