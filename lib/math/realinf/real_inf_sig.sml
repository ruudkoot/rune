(* Demand-driven arbitrary-precision exact real numbers combining an exact
   `Rational.t` fast-path, precision-cached Arb ball evaluation, CAS lifting
   constructors, always-terminating formatters, and REPL display settings.

   `RealInf.t` is intentionally NOT an `eqtype`: comparisons and decimal
   formatting are explicitly budgeted so unseparated zeros such as `sin pi`
   never hang.

   Area: Mathematics, time, and finance *)
signature REAL_INF =
sig
  (* ---- Types and exceptions ---- *)

  (* Demand-driven exact real number (abstract, non-`eqtype`). *)
  type t

  (* Formatting style for REPL display (`RealInf.replStyle`). *)
  datatype repl_style =
      StyleAuto  (* Print exact rationals cleanly, certified decimals when separated, else spaced plus-minus ball. *)
    | StyleFixed (* Fixed decimal places (`replDigits` after point), falling back to ball if unseparated. *)
    | StyleSci   (* Scientific notation (`replDigits` significant digits), falling back to ball if unseparated. *)
    | StyleBall  (* Always print midpoint-radius ball enclosure (`m +/- r` or UTF-8 plus-minus). *)

  (* Raised when a computation exceeds an explicit precision, depth, or resource budget. *)
  exception PrecisionLimit of string

  (* ---- Global REPL display controls (display only, never arithmetic) ---- *)

  (* Default decimal digits printed in the REPL (`20`). *)
  val replDigits : int ref

  (* Maximum refinement bit budget used during REPL display (`1024`). *)
  val replMaxBits : int ref

  (* Formatting style used by REPL pretty-printers (`StyleAuto`). *)
  val replStyle : repl_style ref

  (* When `true`, REPL pretty-printers emit ASCII `+/-` instead of UTF-8 plus-minus (`false` by default). *)
  val replAscii : bool ref

  (* ---- Exact and mathematical constants ---- *)

  (* Exact real zero (`0`). *)
  val zero : t

  (* Exact real one (`1`). *)
  val one : t

  (* Exact real minus one (`-1`). *)
  val negOne : t

  (* Archimedes' constant `pi = 3.1415926535...`. *)
  val pi : t

  (* Circle constant `tau = 2 * pi`. *)
  val tau : t

  (* Half circle constant `pi / 2`. *)
  val halfPi : t

  (* Euler's number `e = 2.7182818284...`. *)
  val e : t

  (* Natural logarithm of 2 (`ln 2`). *)
  val ln2 : t

  (* Natural logarithm of 10 (`ln 10`). *)
  val ln10 : t

  (* Euler-Mascheroni constant `gamma = 0.5772156649...`. *)
  val eulerGamma : t

  (* Catalan's constant `G = 0.9159655941...`. *)
  val catalan : t

  (* Apery's constant `zeta(3) = 1.2020569031...`. *)
  val apery : t

  (* Golden ratio `phi = (1 + sqrt 5) / 2`. *)
  val goldenRatio : t

  (* Square root of 2 (`sqrt 2`). *)
  val sqrt2 : t

  (* Glaisher-Kinkelin constant `A`. *)
  val glaisher : t

  (* Khinchin's constant `K_0`. *)
  val khinchin : t

  (* ---- Constructors and CAS lifting ---- *)

  (* `fromInt n` embeds integer `n` on the exact rational fast-path.

     Example: `toStringAt (5, fromInt 42) = "42"` *)
  val fromInt : int -> t

  (* `fromIntInf n` embeds arbitrary-precision integer `n` exactly. *)
  val fromIntInf : IntInf.int -> t

  (* `fromRational q` embeds exact rational `q` on the fast-path. *)
  val fromRational : Rational.t -> t

  (* `fromBigFloat x` embeds finite dyadic `BigFloat.t` losslessly as an exact rational.

     Raises: `Domain` if `x` is infinite or `NaN`. *)
  val fromBigFloat : BigFloat.t -> t

  (* `fromRealExact x` embeds finite IEEE-754 binary64 `x` losslessly as an exact rational.

     Raises: `Domain` if `x` is infinite or `NaN`. *)
  val fromRealExact : real -> t

  (* `fromString s` parses an exact integer, rational `"p/q"`, or exact decimal `"3.14e-5"` as an exact rational. *)
  val fromString : string -> t option

  (* `fromBallOracle f` lifts a certified monotone ball generator `f : int -> RealBall.t` into `RealInf.t`. *)
  val fromBallOracle : (int -> RealBall.t) -> t

  (* `fromAdaptive f` lifts an adaptive precision computation `f : int -> RealBall.t` with caching into `RealInf.t`. *)
  val fromAdaptive : (int -> RealBall.t) -> t

  (* `fromPolyRoot (coeffs, isolate)` lifts an isolated real root of exact polynomial `sum c_k x^k` into `RealInf.t`. *)
  val fromPolyRoot : Rational.t list * RealBall.t -> t

  (* `fromIntegral (f, a, b)` lifts a certified holomorphic real definite integral `integral_a^b f(t) dt` into `RealInf.t`. *)
  val fromIntegral : (int -> ComplexBall.t -> ComplexBall.t) * t * t -> t

  (* ---- Inspection, approximation and budgeted comparisons ---- *)

  (* `isExactRational x` returns `true` iff `x` is currently represented on the exact rational fast-path. *)
  val isExactRational : t -> bool

  (* `toRationalExact x` returns `SOME q` iff `x` is on the exact rational fast-path, else `NONE`. *)
  val toRationalExact : t -> Rational.t option

  (* `approxBall prec x` computes a certified `RealBall.t` enclosing `x` to at least `prec` working bits. *)
  val approxBall : int -> t -> RealBall.t

  (* `approxBigFloat prec x` approximates `x` as a `BigFloat.t` at `prec` bits. *)
  val approxBigFloat : int -> t -> BigFloat.t

  (* `toReal x` rounds `x` to IEEE-754 binary64 (nearest-even when separated within `1024` bits). *)
  val toReal : t -> real

  (* `compareAt prec (x, y)` returns `SOME ord` if certified at `prec` bits, else `NONE`. *)
  val compareAt : int -> t * t -> order option

  (* `decideCompare {maxBits} (x, y)` doubles precision up to `maxBits` to certify order, or `NONE` if unseparated. *)
  val decideCompare : {maxBits : int} -> t * t -> order option

  (* `signAt prec x` returns `SOME (~1 | 0 | 1)` if certified at `prec` bits, else `NONE`. *)
  val signAt : int -> t -> int option

  (* `decideSign {maxBits} x` doubles precision up to `maxBits` to certify the sign of `x`, or `NONE`. *)
  val decideSign : {maxBits : int} -> t -> int option

  (* `apartAt {maxBits} (x, y)` returns `true` iff `x <> y` is certified within `maxBits`. *)
  val apartAt : {maxBits : int} -> t * t -> bool

  (* `floorAt {maxBits} x` returns `SOME (floor x)` if certified within `maxBits`, else `NONE`. *)
  val floorAt : {maxBits : int} -> t -> IntInf.int option

  (* `ceilAt {maxBits} x` returns `SOME (ceil x)` if certified within `maxBits`, else `NONE`. *)
  val ceilAt : {maxBits : int} -> t -> IntInf.int option

  (* `truncAt {maxBits} x` returns `SOME (trunc x)` if certified within `maxBits`, else `NONE`. *)
  val truncAt : {maxBits : int} -> t -> IntInf.int option

  (* `roundAt {maxBits} x` returns `SOME (round x)` (ties to even) if certified within `maxBits`, else `NONE`. *)
  val roundAt : {maxBits : int} -> t -> IntInf.int option

  (* ---- Always-terminating string formatting ---- *)

  (* `toDecimalFixed {digits, maxBits} x` formats `x` to `digits` places after `.`, or `[m +/- r]` if unseparated. *)
  val toDecimalFixed : {digits : int, maxBits : int} -> t -> string

  (* `toDecimalSci {sigDigits, maxBits} x` formats `x` with `sigDigits` significant digits, or `[m +/- r]`. *)
  val toDecimalSci : {sigDigits : int, maxBits : int} -> t -> string

  (* `toBallString {prec, digits} x` evaluates `x` at `prec` bits and formats `[m +/- r]`. *)
  val toBallString : {prec : int, digits : int} -> t -> string

  (* `toStringAt (digits, x)` formats `x` to `digits` significant decimal digits using default budget, never hanging. *)
  val toStringAt : int * t -> string

  (* `toReplString x` formats `x` according to `!replDigits`, `!replMaxBits`, and `!replStyle`. *)
  val toReplString : t -> string

  (* `pretty x` builds a `Compiler.pretty` document using current REPL display globals. *)
  val pretty : t -> Compiler.pretty

  (* ---- Arithmetic ---- *)

  (* `x + y` returns the exact lazy sum of `x` and `y`.

     Example: `toStringAt (5, fromInt 2 + fromInt 3) = "5"` *)
  val + : t * t -> t

  (* `x - y` returns the exact lazy difference of `x` and `y`. *)
  val - : t * t -> t

  (* `x * y` returns the exact lazy product of `x` and `y`. *)
  val * : t * t -> t

  (* `x / y` returns the exact lazy quotient of `x` divided by `y`.

     Raises: `Div` immediately if `y` is exact rational zero. *)
  val / : t * t -> t

  (* `~x` returns the exact additive inverse `-x`. *)
  val ~ : t -> t

  (* `abs x` returns the exact magnitude `|x|`. *)
  val abs : t -> t

  (* `inv x` returns `1 / x` (raising `Div` immediately if `x` is exact zero). *)
  val inv : t -> t

  (* `sqr x` returns `x^2`. *)
  val sqr : t -> t

  (* `sqrt x` returns the real square root of `x >= 0`. *)
  val sqrt : t -> t

  (* `cbrt x` returns the real cube root `x^(1/3)`. *)
  val cbrt : t -> t

  (* `rootN (n, x)` returns the real `n`-th root of `x` (`n >= 1`). *)
  val rootN : int * t -> t

  (* `powInt (x, n)` returns `x^n` for any arbitrary-precision integer `n`. *)
  val powInt : t * IntInf.int -> t

  (* `pow (x, y)` returns `x^y`. *)
  val pow : t * t -> t

  (* `hypot (x, y)` returns `sqrt (x^2 + y^2)`. *)
  val hypot : t * t -> t

  (* `min (x, y)` returns `min (x, y)`. *)
  val min : t * t -> t

  (* `max (x, y)` returns `max (x, y)`. *)
  val max : t * t -> t

  (* `agm (a, b)` returns the real arithmetic-geometric mean `AGM(a, b)`. *)
  val agm : t * t -> t

  (* ---- Elementary functions ---- *)

  (* `exp x` returns `e^x`. *)
  val exp : t -> t

  (* `expm1 x` returns `e^x - 1`. *)
  val expm1 : t -> t

  (* `exp2 x` returns `2^x`. *)
  val exp2 : t -> t

  (* `exp10 x` returns `10^x`. *)
  val exp10 : t -> t

  (* `ln x` returns the natural logarithm `ln x`. *)
  val ln : t -> t

  (* `log1p x` returns `ln (1 + x)`. *)
  val log1p : t -> t

  (* `log2 x` returns the base-2 logarithm of `x`. *)
  val log2 : t -> t

  (* `log10 x` returns the base-10 logarithm of `x`. *)
  val log10 : t -> t

  (* `logBase (base, x)` returns `ln x / ln base`. *)
  val logBase : t * t -> t

  (* `sin x` returns `sin x` (radians). *)
  val sin : t -> t

  (* `cos x` returns `cos x` (radians). *)
  val cos : t -> t

  (* `tan x` returns `tan x`. *)
  val tan : t -> t

  (* `cot x` returns `cot x`. *)
  val cot : t -> t

  (* `sec x` returns `sec x`. *)
  val sec : t -> t

  (* `csc x` returns `csc x`. *)
  val csc : t -> t

  (* `sinPi x` returns `sin (pi * x)` exactly at integers and half-integers. *)
  val sinPi : t -> t

  (* `cosPi x` returns `cos (pi * x)` exactly at integers and half-integers. *)
  val cosPi : t -> t

  (* `tanPi x` returns `tan (pi * x)`. *)
  val tanPi : t -> t

  (* `sinc x` returns `sin x / x`. *)
  val sinc : t -> t

  (* `sincPi x` returns `sin (pi * x) / (pi * x)`. *)
  val sincPi : t -> t

  (* `asin x` returns `arcsin x`. *)
  val asin : t -> t

  (* `acos x` returns `arccos x`. *)
  val acos : t -> t

  (* `atan x` returns `arctan x`. *)
  val atan : t -> t

  (* `atan2 (y, x)` returns the quadrant-aware angle in `(-pi, pi]`. *)
  val atan2 : t * t -> t

  (* `acot x` returns `arccot x`. *)
  val acot : t -> t

  (* `asec x` returns `arcsec x`. *)
  val asec : t -> t

  (* `acsc x` returns `arccsc x`. *)
  val acsc : t -> t

  (* `sinh x` returns `sinh x`. *)
  val sinh : t -> t

  (* `cosh x` returns `cosh x`. *)
  val cosh : t -> t

  (* `tanh x` returns `tanh x`. *)
  val tanh : t -> t

  (* `coth x` returns `coth x`. *)
  val coth : t -> t

  (* `sech x` returns `sech x`. *)
  val sech : t -> t

  (* `csch x` returns `csch x`. *)
  val csch : t -> t

  (* `asinh x` returns `arsinh x`. *)
  val asinh : t -> t

  (* `acosh x` returns `arcosh x`. *)
  val acosh : t -> t

  (* `atanh x` returns `artanh x`. *)
  val atanh : t -> t

  (* `acoth x` returns `arcoth x`. *)
  val acoth : t -> t

  (* `asech x` returns `arsech x`. *)
  val asech : t -> t

  (* `acsch x` returns `arcsch x`. *)
  val acsch : t -> t

  (* ---- Special functions ---- *)

  (* `gamma x` returns Euler `Gamma(x)`. *)
  val gamma : t -> t

  (* `rgamma x` returns `1 / Gamma(x)`. *)
  val rgamma : t -> t

  (* `lgamma x` returns `ln (Gamma(x))` for `x > 0`. *)
  val lgamma : t -> t

  (* `digamma x` returns `psi(x)`. *)
  val digamma : t -> t

  (* `polygamma (n, x)` returns `psi^(n)(x)` (`n >= 0`). *)
  val polygamma : int * t -> t

  (* `beta (a, b)` returns Euler `B(a, b)`. *)
  val beta : t * t -> t

  (* `lbeta (a, b)` returns `ln B(a, b)`. *)
  val lbeta : t * t -> t

  (* `factorial n` returns `n!` as an exact rational `RealInf.t` (`n >= 0`). *)
  val factorial : int -> t

  (* `risingFactorial (x, n)` returns Pochhammer `(x)_n`. *)
  val risingFactorial : t * int -> t

  (* `binomial (x, k)` returns generalized binomial `C(x, k)`. *)
  val binomial : t * int -> t

  (* `lowerGamma (s, x)` returns lower incomplete gamma `gamma(s, x)`. *)
  val lowerGamma : t * t -> t

  (* `upperGamma (s, x)` returns upper incomplete gamma `Gamma(s, x)`. *)
  val upperGamma : t * t -> t

  (* `regGammaP (a, x)` returns regularized lower incomplete gamma `P(a, x)`. *)
  val regGammaP : t * t -> t

  (* `regGammaQ (a, x)` returns regularized upper incomplete gamma `Q(a, x)`. *)
  val regGammaQ : t * t -> t

  (* `regBetaI (a, b, x)` returns regularized incomplete beta `I_x(a, b)`. *)
  val regBetaI : t * t * t -> t

  (* `erf x` returns Gauss error function `erf x`. *)
  val erf : t -> t

  (* `erfc x` returns complementary error function `erfc x`. *)
  val erfc : t -> t

  (* `erfi x` returns imaginary error function `erfi x`. *)
  val erfi : t -> t

  (* `erfinv y` returns inverse error function on `(-1, 1)`. *)
  val erfinv : t -> t

  (* `erfcinv y` returns inverse complementary error function on `(0, 2)`. *)
  val erfcinv : t -> t

  (* `fresnelS x` returns Fresnel sine integral `S(x)`. *)
  val fresnelS : t -> t

  (* `fresnelC x` returns Fresnel cosine integral `C(x)`. *)
  val fresnelC : t -> t

  (* `expIntEi x` returns exponential integral `Ei(x)`. *)
  val expIntEi : t -> t

  (* `logIntLi x` returns logarithmic integral `li(x)`. *)
  val logIntLi : t -> t

  (* `sinIntSi x` returns sine integral `Si(x)`. *)
  val sinIntSi : t -> t

  (* `cosIntCi x` returns cosine integral `Ci(x)`. *)
  val cosIntCi : t -> t

  (* `sinhIntShi x` returns hyperbolic sine integral `Shi(x)`. *)
  val sinhIntShi : t -> t

  (* `coshIntChi x` returns hyperbolic cosine integral `Chi(x)`. *)
  val coshIntChi : t -> t

  (* `zeta s` returns the real Riemann zeta function `zeta(s)`. *)
  val zeta : t -> t

  (* `hurwitzZeta (s, a)` returns real Hurwitz zeta `zeta(s, a)`. *)
  val hurwitzZeta : t * t -> t

  (* `dirichletEta s` returns Dirichlet eta `eta(s)`. *)
  val dirichletEta : t -> t

  (* `polylog (s, x)` returns real polylogarithm `Li_s(x)` for `x < 1`. *)
  val polylog : t * t -> t

  (* `clausen x` returns Clausen function `Cl_2(x)`. *)
  val clausen : t -> t

  (* `besselJ (nu, x)` returns real Bessel `J_nu(x)`. *)
  val besselJ : t * t -> t

  (* `besselY (nu, x)` returns real Bessel `Y_nu(x)`. *)
  val besselY : t * t -> t

  (* `besselI (nu, x)` returns real modified Bessel `I_nu(x)`. *)
  val besselI : t * t -> t

  (* `besselK (nu, x)` returns real modified Bessel `K_nu(x)`. *)
  val besselK : t * t -> t

  (* `airyAi x` returns Airy `Ai(x)`. *)
  val airyAi : t -> t

  (* `airyBi x` returns Airy `Bi(x)`. *)
  val airyBi : t -> t

  (* `airyAiPrime x` returns Airy `Ai'(x)`. *)
  val airyAiPrime : t -> t

  (* `airyBiPrime x` returns Airy `Bi'(x)`. *)
  val airyBiPrime : t -> t

  (* `chebyshevT (n, x)` returns Chebyshev `T_n(x)`. *)
  val chebyshevT : int * t -> t

  (* `chebyshevU (n, x)` returns Chebyshev `U_n(x)`. *)
  val chebyshevU : int * t -> t

  (* `legendreP (n, x)` returns Legendre `P_n(x)`. *)
  val legendreP : int * t -> t

  (* `legendreQ (n, x)` returns Legendre `Q_n(x)`. *)
  val legendreQ : int * t -> t

  (* `hermiteH (n, x)` returns Hermite `H_n(x)`. *)
  val hermiteH : int * t -> t

  (* `laguerreL (n, alpha, x)` returns generalized Laguerre `L_n^(alpha)(x)`. *)
  val laguerreL : int * t * t -> t

  (* `jacobiP (n, alpha, beta, x)` returns Jacobi `P_n^(alpha, beta)(x)`. *)
  val jacobiP : int * t * t * t -> t

  (* `gegenbauerC (n, lambda, x)` returns Gegenbauer `C_n^(lambda)(x)`. *)
  val gegenbauerC : int * t * t -> t

  (* `ellipticK m` returns complete elliptic integral `K(m)` for `m < 1`. *)
  val ellipticK : t -> t

  (* `ellipticE m` returns complete elliptic integral `E(m)` for `m <= 1`. *)
  val ellipticE : t -> t

  (* `lambertW (branch, x)` returns real Lambert `W_0(x)` (`branch = 0`) or `W_{-1}(x)` (`branch = ~1`). *)
  val lambertW : int * t -> t
end
