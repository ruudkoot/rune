(* Demand-driven arbitrary-precision exact complex numbers combining an exact
   Gaussian-rational fast-path, precision-cached Arb `ComplexBall.t` evaluation,
   NIST DLMF principal branch cuts, CAS lifting, and REPL formatting.

   Area: Mathematics, time, and finance *)
signature COMPLEX_INF =
sig
  (* ---- Types ---- *)

  (* Demand-driven exact complex number (abstract, non-`eqtype`). *)
  type t

  (* ---- Constants, constructors and CAS lifting ---- *)

  (* Exact complex zero `0 + 0i`. *)
  val zero : t

  (* Exact complex one `1 + 0i`. *)
  val one : t

  (* Exact imaginary unit `0 + 1i`. *)
  val i : t

  (* `rect (re, im)` constructs `re + i * im`.

     Example: `isExactGaussianRat (rect (RealInf.fromInt 3, RealInf.fromInt 4))` *)
  val rect : RealInf.t * RealInf.t -> t

  (* `polar (r, theta)` constructs `r * (cos theta + i * sin theta)`. *)
  val polar : RealInf.t * RealInf.t -> t

  (* `fromRealInf x` embeds `x` as `x + 0i`. *)
  val fromRealInf : RealInf.t -> t

  (* `fromInt n` embeds integer `n` as `n + 0i`. *)
  val fromInt : int -> t

  (* `fromIntInf n` embeds arbitrary-precision integer `n` as `n + 0i`. *)
  val fromIntInf : IntInf.int -> t

  (* `fromRational q` embeds exact rational `q` as `q + 0i`. *)
  val fromRational : Rational.t -> t

  (* `fromRationalPair (re, im)` constructs an exact Gaussian rational `re + i * im`. *)
  val fromRationalPair : Rational.t * Rational.t -> t

  (* `fromString s` parses `"a"`, `"bi"`, `"b*i"`, `"a + bi"`, or `"a + b*i"` into an exact Gaussian rational `ComplexInf.t`. *)
  val fromString : string -> t option

  (* `fromBallOracle f` lifts a certified monotone complex ball generator `f : int -> ComplexBall.t`. *)
  val fromBallOracle : (int -> ComplexBall.t) -> t

  (* `fromAdaptive f` lifts an adaptive precision computation `f : int -> ComplexBall.t` with caching. *)
  val fromAdaptive : (int -> ComplexBall.t) -> t

  (* `fromPolyRoot (coeffs, box)` lifts an isolated complex root of exact polynomial `sum c_k z^k`. *)
  val fromPolyRoot : Rational.t list * ComplexBall.t -> t

  (* `fromIntegral (f, a, b)` lifts a certified complex line integral along `[a, b]` into `ComplexInf.t`. *)
  val fromIntegral : (int -> ComplexBall.t -> ComplexBall.t) * t * t -> t

  (* ---- Projections, exact fast-path and certified separation ---- *)

  (* `re z` returns the real part of `z` as a `RealInf.t`. *)
  val re : t -> RealInf.t

  (* `im z` returns the imaginary part of `z` as a `RealInf.t`. *)
  val im : t -> RealInf.t

  (* `conj z` returns the complex conjugate `re z - i * im z`. *)
  val conj : t -> t

  (* `abs z` returns the exact modulus `|z|` as a `RealInf.t`. *)
  val abs : t -> RealInf.t

  (* `absSq z` returns `|z|^2 = re^2 + im^2` as a `RealInf.t`. *)
  val absSq : t -> RealInf.t

  (* `arg z` returns the principal argument of `z` in `(-pi, pi]` as a `RealInf.t`. *)
  val arg : t -> RealInf.t

  (* `isExactGaussianRat z` returns `true` iff `z` is on the exact Gaussian-rational fast-path. *)
  val isExactGaussianRat : t -> bool

  (* `toGaussianRatExact z` returns `SOME (re, im)` iff `z` is an exact Gaussian rational, else `NONE`. *)
  val toGaussianRatExact : t -> (Rational.t * Rational.t) option

  (* `approxBall prec z` computes a certified `ComplexBall.t` enclosing `z` to at least `prec` bits. *)
  val approxBall : int -> t -> ComplexBall.t

  (* `decideZero {maxBits} z` returns `SOME true` if exact zero, `SOME false` if proven nonzero, else `NONE`. *)
  val decideZero : {maxBits : int} -> t -> bool option

  (* `apartAt {maxBits} (z, w)` returns `true` iff `z <> w` is certified within `maxBits`. *)
  val apartAt : {maxBits : int} -> t * t -> bool

  (* ---- Always-terminating formatting ---- *)

  (* `toDecimalFixed {digits, maxBits} z` formats `z` to `digits` places per component, never hanging. *)
  val toDecimalFixed : {digits : int, maxBits : int} -> t -> string

  (* `toDecimalSci {sigDigits, maxBits} z` formats `z` with `sigDigits` significant digits per component. *)
  val toDecimalSci : {sigDigits : int, maxBits : int} -> t -> string

  (* `toBallString {prec, digits} z` evaluates `z` at `prec` bits and formats rectangular balls. *)
  val toBallString : {prec : int, digits : int} -> t -> string

  (* `toStringAt (digits, z)` formats `z` to `digits` significant decimal digits using default budget. *)
  val toStringAt : int * t -> string

  (* `toReplString z` formats `z` according to `RealInf.replDigits`, `replMaxBits`, and `replStyle`. *)
  val toReplString : t -> string

  (* `pretty z` builds a `Compiler.pretty` document using current REPL display globals. *)
  val pretty : t -> Compiler.pretty

  (* ---- Arithmetic ---- *)

  (* `z + w` returns the exact lazy complex sum of `z` and `w`. *)
  val + : t * t -> t

  (* `z - w` returns the exact lazy complex difference of `z` and `w`. *)
  val - : t * t -> t

  (* `z * w` returns the exact lazy complex product of `z` and `w`. *)
  val * : t * t -> t

  (* `z / w` returns the exact lazy complex quotient (raising `Div` immediately if `w` is exact zero). *)
  val / : t * t -> t

  (* `~z` returns the exact additive inverse `-z`. *)
  val ~ : t -> t

  (* `inv z` returns `1 / z`. *)
  val inv : t -> t

  (* `sqr z` returns `z^2`. *)
  val sqr : t -> t

  (* `scale (s, z)` scales `z` by real scalar `s`. *)
  val scale : RealInf.t * t -> t

  (* `powInt (z, n)` returns `z^n` for any arbitrary-precision integer `n`. *)
  val powInt : t * IntInf.int -> t

  (* `pow (z, w)` returns the principal complex power `z^w`. *)
  val pow : t * t -> t

  (* `sqrt z` returns the principal complex square root (`Re >= 0`, cut on `(-inf, 0)`). *)
  val sqrt : t -> t

  (* `agm (a, b)` returns the complex arithmetic-geometric mean `AGM(a, b)`. *)
  val agm : t * t -> t

  (* ---- Complex elementary functions ---- *)

  (* `exp z` returns `e^z`. *)
  val exp : t -> t

  (* `expm1 z` returns `e^z - 1`. *)
  val expm1 : t -> t

  (* `expPiI z` returns `e^(i * pi * z)`. *)
  val expPiI : t -> t

  (* `ln z` returns the principal complex logarithm (cut `(-inf, 0]`). *)
  val ln : t -> t

  (* `log1p z` returns `ln (1 + z)`. *)
  val log1p : t -> t

  (* `sin z` returns complex `sin z`. *)
  val sin : t -> t

  (* `cos z` returns complex `cos z`. *)
  val cos : t -> t

  (* `tan z` returns complex `tan z`. *)
  val tan : t -> t

  (* `cot z` returns complex `cot z`. *)
  val cot : t -> t

  (* `sec z` returns complex `sec z`. *)
  val sec : t -> t

  (* `csc z` returns complex `csc z`. *)
  val csc : t -> t

  (* `sinPi z` returns `sin (pi * z)`. *)
  val sinPi : t -> t

  (* `cosPi z` returns `cos (pi * z)`. *)
  val cosPi : t -> t

  (* `tanPi z` returns `tan (pi * z)`. *)
  val tanPi : t -> t

  (* `sinc z` returns `sin z / z`. *)
  val sinc : t -> t

  (* `sincPi z` returns `sin (pi * z) / (pi * z)`. *)
  val sincPi : t -> t

  (* `asin z` returns principal complex `arcsin z`. *)
  val asin : t -> t

  (* `acos z` returns principal complex `arccos z`. *)
  val acos : t -> t

  (* `atan z` returns principal complex `arctan z`. *)
  val atan : t -> t

  (* `acot z` returns principal complex `arccot z`. *)
  val acot : t -> t

  (* `sinh z` returns complex `sinh z`. *)
  val sinh : t -> t

  (* `cosh z` returns complex `cosh z`. *)
  val cosh : t -> t

  (* `tanh z` returns complex `tanh z`. *)
  val tanh : t -> t

  (* `coth z` returns complex `coth z`. *)
  val coth : t -> t

  (* `asinh z` returns principal complex `arsinh z`. *)
  val asinh : t -> t

  (* `acosh z` returns principal complex `arcosh z`. *)
  val acosh : t -> t

  (* `atanh z` returns principal complex `artanh z`. *)
  val atanh : t -> t

  (* ---- Complex special, hypergeometric, theta and Weierstrass elliptic functions ---- *)

  (* `gamma z` returns complex `Gamma(z)`. *)
  val gamma : t -> t

  (* `rgamma z` returns entire complex `1 / Gamma(z)`. *)
  val rgamma : t -> t

  (* `lgamma z` returns principal complex `ln Gamma(z)`. *)
  val lgamma : t -> t

  (* `digamma z` returns complex `psi(z)`. *)
  val digamma : t -> t

  (* `polygamma (n, z)` returns complex `psi^(n)(z)`. *)
  val polygamma : int * t -> t

  (* `beta (a, b)` returns complex `B(a, b)`. *)
  val beta : t * t -> t

  (* `risingFactorial (z, n)` returns complex Pochhammer `(z)_n`. *)
  val risingFactorial : t * int -> t

  (* `lowerGamma (s, z)` returns complex `gamma(s, z)`. *)
  val lowerGamma : t * t -> t

  (* `upperGamma (s, z)` returns complex `Gamma(s, z)`. *)
  val upperGamma : t * t -> t

  (* `erf z` returns entire complex `erf z`. *)
  val erf : t -> t

  (* `erfc z` returns complex `erfc z`. *)
  val erfc : t -> t

  (* `erfi z` returns complex `erfi z`. *)
  val erfi : t -> t

  (* `expIntE1 z` returns complex exponential integral `E_1(z)`. *)
  val expIntE1 : t -> t

  (* `expIntEn (n, z)` returns complex exponential integral `E_n(z)`. *)
  val expIntEn : int * t -> t

  (* `zeta s` returns complex Riemann `zeta(s)`. *)
  val zeta : t -> t

  (* `hurwitzZeta (s, a)` returns complex Hurwitz `zeta(s, a)`. *)
  val hurwitzZeta : t * t -> t

  (* `dirichletEta s` returns complex Dirichlet `eta(s)`. *)
  val dirichletEta : t -> t

  (* `polylog (s, z)` returns principal complex `Li_s(z)`. *)
  val polylog : t * t -> t

  (* `besselJ (nu, z)` returns complex Bessel `J_nu(z)`. *)
  val besselJ : t * t -> t

  (* `besselY (nu, z)` returns complex Bessel `Y_nu(z)`. *)
  val besselY : t * t -> t

  (* `besselI (nu, z)` returns complex modified Bessel `I_nu(z)`. *)
  val besselI : t * t -> t

  (* `besselK (nu, z)` returns complex modified Bessel `K_nu(z)`. *)
  val besselK : t * t -> t

  (* `airyAi z` returns complex Airy `Ai(z)`. *)
  val airyAi : t -> t

  (* `airyBi z` returns complex Airy `Bi(z)`. *)
  val airyBi : t -> t

  (* `airyAiPrime z` returns complex Airy `Ai'(z)`. *)
  val airyAiPrime : t -> t

  (* `airyBiPrime z` returns complex Airy `Bi'(z)`. *)
  val airyBiPrime : t -> t

  (* `hypergeom0F1 (b, z)` returns `0F1(; b; z)`. *)
  val hypergeom0F1 : t * t -> t

  (* `hypergeom1F1 (a, b, z)` returns Kummer `1F1(a; b; z)`. *)
  val hypergeom1F1 : t * t * t -> t

  (* `hypergeom2F1 (a, b, c, z)` returns Gauss `2F1(a, b; c; z)`. *)
  val hypergeom2F1 : t * t * t * t -> t

  (* `hypergeomPFQ (aList, bList, z)` returns generalized `pFq`. *)
  val hypergeomPFQ : t list * t list * t -> t

  (* `ellipticK m` returns complete elliptic integral `K(m)`. *)
  val ellipticK : t -> t

  (* `ellipticE m` returns complete elliptic integral `E(m)`. *)
  val ellipticE : t -> t

  (* `ellipticPi (n, m)` returns complete elliptic integral `Pi(n, m)`. *)
  val ellipticPi : t * t -> t

  (* `carlsonRF (x, y, z)` returns Carlson `R_F(x, y, z)`. *)
  val carlsonRF : t * t * t -> t

  (* `carlsonRD (x, y, z)` returns Carlson `R_D(x, y, z)`. *)
  val carlsonRD : t * t * t -> t

  (* `carlsonRJ (x, y, z, p)` returns Carlson `R_J(x, y, z, p)`. *)
  val carlsonRJ : t * t * t * t -> t

  (* `jacobiTheta (z, tau)` returns `(theta_1, theta_2, theta_3, theta_4)` at `(z, tau)` (`Im tau > 0`). *)
  val jacobiTheta : t * t -> {t1 : t, t2 : t, t3 : t, t4 : t}

  (* `weierstrassInvariants tau` returns lattice invariants `(g_2, g_3, Delta)` for `Z + tau * Z`. *)
  val weierstrassInvariants : t -> {g2 : t, g3 : t, delta : t}

  (* `weierstrassP (z, tau)` returns Weierstrass elliptic function `wp(z; 1, tau)`. *)
  val weierstrassP : t * t -> t

  (* `weierstrassPPrime (z, tau)` returns Weierstrass derivative `wp'(z; 1, tau)`. *)
  val weierstrassPPrime : t * t -> t

  (* `weierstrassZeta (z, tau)` returns Weierstrass zeta `zeta_W(z; 1, tau)`. *)
  val weierstrassZeta : t * t -> t

  (* `weierstrassSigma (z, tau)` returns Weierstrass sigma `sigma(z; 1, tau)`. *)
  val weierstrassSigma : t * t -> t

  (* `lambertW (branch, z)` returns complex Lambert `W_k(z)`. *)
  val lambertW : int * t -> t
end
