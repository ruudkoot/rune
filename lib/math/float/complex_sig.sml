(* Overflow-safe complex arithmetic, principal elementary functions, Lanczos
   complex Gamma, and Borwein complex Riemann Zeta.

   Area: Mathematics

   Equivalents: NAG Mark 31.1 `A02` (`a02aa`, `a02ab`, `a02ac`), `S01`
   (`s01ba`, `s01ea`); C99 `<complex.h>` Annex G; Python `cmath`. *)
signature COMPLEX =
sig
  (* A complex number `re + i * im` in rectangular Cartesian form. *)
  type t = {re : real, im : real}

  (* Additive identity `0 + 0i`. *)
  val zero : t

  (* Multiplicative identity `1 + 0i`. *)
  val one : t

  (* Principal imaginary unit `0 + 1i`. *)
  val i : t

  (* `rect (re, im)` constructs the complex number `re + i * im`.

     Example: `Real.== (#re (rect (3.0, 4.0)), 3.0) andalso Real.== (#im (rect (3.0, 4.0)), 4.0)` *)
  val rect : real * real -> t

  (* `polar (r, theta)` constructs the complex number `r * (cos theta + i * sin theta)`. *)
  val polar : real * real -> t

  (* `fromReal x` embeds the real number `x` as `x + 0i`. *)
  val fromReal : real -> t

  (* `isFinite z` returns `true` when both the real and imaginary parts of `z` are finite. *)
  val isFinite : t -> bool

  (* `isNan z` returns `true` when either the real or imaginary part of `z` is NaN. *)
  val isNan : t -> bool

  (* `add (z, w)` computes the complex sum `z + w`. *)
  val add : t * t -> t

  (* `sub (z, w)` computes the complex difference `z - w`. *)
  val sub : t * t -> t

  (* `mul (z, w)` computes the complex product `z * w`. *)
  val mul : t * t -> t

  (* `divide (z, w)` computes the complex quotient `z / w` via power-of-two scaled Smith division.

     Operands near `1e200` or `1e~200` do not spuriously overflow or underflow.

     Equivalents: NAG `a02ac` (`nag_complex_divide`). *)
  val divide : t * t -> t

  (* `neg z` returns the additive inverse `-z`. *)
  val neg : t -> t

  (* `scale (s, z)` multiplies both components of `z` by the real scalar `s`. *)
  val scale : real * t -> t

  (* `conj z` returns the complex conjugate `re - i * im`. *)
  val conj : t -> t

  (* `abs z` computes the overflow-safe modulus `sqrt(re^2 + im^2)`.

     Equivalents: NAG `a02ab` (`nag_complex_abs`). *)
  val abs : t -> real

  (* `absSq z` computes the squared modulus `re^2 + im^2`. *)
  val absSq : t -> real

  (* `hypot (z, w)` computes overflow-safe `sqrt(|z|^2 + |w|^2)`. *)
  val hypot : t * t -> real

  (* `arg z` returns the principal argument of `z` in `(-pi, pi]`. *)
  val arg : t -> real

  (* `exp z` computes the complex exponential `e^z`.

     Equivalents: NAG `s01ea` (`nag_complex_exp`). *)
  val exp : t -> t

  (* `expm1 z` computes `e^z - 1` accurately for small `|z|` without catastrophic cancellation. *)
  val expm1 : t -> t

  (* `ln z` computes the principal complex natural logarithm with branch cut along `(-inf, 0)`. *)
  val ln : t -> t

  (* `log1p z` computes the principal branch of `ln(1 + z)` accurately for small `|z|`.

     Equivalents: NAG `s01ba` (`nag_real_log1p`, extended to complex arguments). *)
  val log1p : t -> t

  (* `sqrt z` computes the principal complex square root with non-negative real part and branch cut along `(-inf, 0)`.

     Equivalents: NAG `a02aa` (`nag_complex_sqrt`). *)
  val sqrt : t -> t

  (* `pow (z, w)` computes the principal complex power `z^w = exp(w * ln z)`. *)
  val pow : t * t -> t

  (* `powReal (z, p)` computes the principal real power `z^p`. *)
  val powReal : t * real -> t

  (* `sin z` computes the complex sine of `z`. *)
  val sin : t -> t

  (* `cos z` computes the complex cosine of `z`. *)
  val cos : t -> t

  (* `tan z` computes the complex tangent of `z` without overflow at large imaginary parts. *)
  val tan : t -> t

  (* `asin z` computes the principal complex inverse sine following C99 branch cuts. *)
  val asin : t -> t

  (* `acos z` computes the principal complex inverse cosine following C99 branch cuts. *)
  val acos : t -> t

  (* `atan z` computes the principal complex inverse tangent following C99 branch cuts. *)
  val atan : t -> t

  (* `sinh z` computes the complex hyperbolic sine of `z`. *)
  val sinh : t -> t

  (* `cosh z` computes the complex hyperbolic cosine of `z`. *)
  val cosh : t -> t

  (* `tanh z` computes the complex hyperbolic tangent of `z` without overflow at large real parts. *)
  val tanh : t -> t

  (* `asinh z` computes the principal complex inverse hyperbolic sine following C99 Annex G branch cuts. *)
  val asinh : t -> t

  (* `acosh z` computes the principal complex inverse hyperbolic cosine following C99 Annex G branch cuts. *)
  val acosh : t -> t

  (* `atanh z` computes the principal complex inverse hyperbolic tangent following C99 Annex G branch cuts. *)
  val atanh : t -> t

  (* `gamma z` evaluates the complex Gamma function via the Lanczos approximation (`g = 7`, `N = 9`) and Euler reflection. *)
  val gamma : t -> t

  (* `zeta s` evaluates the complex Riemann Zeta function via Borwein's accelerated alternating Dirichlet eta series and the functional equation. *)
  val zeta : t -> t
end
