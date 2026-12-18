(* Rigorous real and complex special mathematical functions on `RealBall.t` and
   `ComplexBall.t` with mathematically proven truncation and asymptotic bounds.

   Area: Mathematics, time, and finance *)
signature SPECIAL_BALL =
sig
  (* ---- Bernoulli, Gamma, Beta and combinatorial functions ---- *)

  (* `bernoulliRat n` computes the exact `n`-th Bernoulli number `B_n` (`B_1 = -1/2`).

     Raises: `Domain` if `n < 0`.

     Example: `Rational.toString (bernoulliRat 2) = "1/6"` *)
  val bernoulliRat : int -> Rational.t

  (* `bernoulli prec n` encloses `B_n` as a `RealBall.t` at `prec` bits. *)
  val bernoulli : int -> int -> RealBall.t

  (* `gammaReal prec x` computes real Euler `Gamma(x)` via Stirling + Spira/Johansson bound. *)
  val gammaReal : int -> RealBall.t -> RealBall.t

  (* `gammaComplex prec z` computes complex `Gamma(z)` via recurrence, reflection, and Stirling. *)
  val gammaComplex : int -> ComplexBall.t -> ComplexBall.t

  (* `rgammaReal prec x` computes the entire reciprocal gamma function `1 / Gamma(x)`. *)
  val rgammaReal : int -> RealBall.t -> RealBall.t

  (* `rgammaComplex prec z` computes the entire complex reciprocal gamma function `1 / Gamma(z)`. *)
  val rgammaComplex : int -> ComplexBall.t -> ComplexBall.t

  (* `lgammaReal prec x` computes `ln (Gamma(x))` for positive real `x`. *)
  val lgammaReal : int -> RealBall.t -> RealBall.t

  (* `lgammaComplex prec z` computes the principal branch of `ln Gamma(z)` (DLMF cut `(-inf, 0]`). *)
  val lgammaComplex : int -> ComplexBall.t -> ComplexBall.t

  (* `digammaReal prec x` computes the logarithmic derivative `psi(x) = Gamma'(x) / Gamma(x)`. *)
  val digammaReal : int -> RealBall.t -> RealBall.t

  (* `digammaComplex prec z` computes complex `psi(z) = Gamma'(z) / Gamma(z)`. *)
  val digammaComplex : int -> ComplexBall.t -> ComplexBall.t

  (* `polygammaReal prec (n, x)` computes `psi^(n)(x)` for integer order `n >= 0`. *)
  val polygammaReal : int -> int * RealBall.t -> RealBall.t

  (* `polygammaComplex prec (n, z)` computes complex `psi^(n)(z)` for integer order `n >= 0`. *)
  val polygammaComplex : int -> int * ComplexBall.t -> ComplexBall.t

  (* `betaReal prec (a, b)` computes Euler's beta function `Gamma(a) * Gamma(b) / Gamma(a + b)`. *)
  val betaReal : int -> RealBall.t * RealBall.t -> RealBall.t

  (* `betaComplex prec (a, b)` computes complex `B(a, b) = Gamma(a) * Gamma(b) / Gamma(a + b)`. *)
  val betaComplex : int -> ComplexBall.t * ComplexBall.t -> ComplexBall.t

  (* `lbetaReal prec (a, b)` computes `ln B(a, b)` for positive `a` and `b`. *)
  val lbetaReal : int -> RealBall.t * RealBall.t -> RealBall.t

  (* `factorial prec n` computes `n!` as a `RealBall.t` (`n >= 0`). *)
  val factorial : int -> int -> RealBall.t

  (* `risingFactorialReal prec (x, n)` computes Pochhammer `(x)_n = Gamma(x + n) / Gamma(x)`. *)
  val risingFactorialReal : int -> RealBall.t * int -> RealBall.t

  (* `risingFactorialComplex prec (z, n)` computes complex Pochhammer `(z)_n`. *)
  val risingFactorialComplex : int -> ComplexBall.t * int -> ComplexBall.t

  (* `binomialReal prec (x, k)` computes generalized binomial coefficient `C(x, k)` (`k >= 0`). *)
  val binomialReal : int -> RealBall.t * int -> RealBall.t

  (* `lowerGammaReal prec (s, x)` computes the lower incomplete gamma `gamma(s, x)`. *)
  val lowerGammaReal : int -> RealBall.t * RealBall.t -> RealBall.t

  (* `lowerGammaComplex prec (s, z)` computes complex lower incomplete gamma `gamma(s, z)`. *)
  val lowerGammaComplex : int -> ComplexBall.t * ComplexBall.t -> ComplexBall.t

  (* `upperGammaReal prec (s, x)` computes the upper incomplete gamma `Gamma(s, x)`. *)
  val upperGammaReal : int -> RealBall.t * RealBall.t -> RealBall.t

  (* `upperGammaComplex prec (s, z)` computes complex upper incomplete gamma `Gamma(s, z)`. *)
  val upperGammaComplex : int -> ComplexBall.t * ComplexBall.t -> ComplexBall.t

  (* `regGammaP prec (a, x)` computes regularized lower incomplete gamma `P(a, x) = gamma(a, x) / Gamma(a)`. *)
  val regGammaP : int -> RealBall.t * RealBall.t -> RealBall.t

  (* `regGammaQ prec (a, x)` computes regularized upper incomplete gamma `Q(a, x) = Gamma(a, x) / Gamma(a)`. *)
  val regGammaQ : int -> RealBall.t * RealBall.t -> RealBall.t

  (* `regBetaI prec (a, b, x)` computes regularized incomplete beta `I_x(a, b)` for `a, b > 0`, `x in [0, 1]`. *)
  val regBetaI : int -> RealBall.t * RealBall.t * RealBall.t -> RealBall.t

  (* ---- Error, Fresnel, exponential and trigonometric integrals ---- *)

  (* `erfReal prec x` computes the real Gauss error function `erf x`. *)
  val erfReal : int -> RealBall.t -> RealBall.t

  (* `erfComplex prec z` computes the entire complex error function `erf z`. *)
  val erfComplex : int -> ComplexBall.t -> ComplexBall.t

  (* `erfcReal prec x` computes `1 - erf x` accurately in the tails. *)
  val erfcReal : int -> RealBall.t -> RealBall.t

  (* `erfcComplex prec z` computes complex `erfc z = 1 - erf z`. *)
  val erfcComplex : int -> ComplexBall.t -> ComplexBall.t

  (* `erfiReal prec x` computes the real imaginary error function `-i * erf (i * x)`. *)
  val erfiReal : int -> RealBall.t -> RealBall.t

  (* `erfiComplex prec z` computes complex `erfi z = -i * erf (i * z)`. *)
  val erfiComplex : int -> ComplexBall.t -> ComplexBall.t

  (* `erfinv prec y` computes the inverse error function on `(-1, 1)` with certified bracketing. *)
  val erfinv : int -> RealBall.t -> RealBall.t

  (* `erfcinv prec y` computes the inverse complementary error function on `(0, 2)`. *)
  val erfcinv : int -> RealBall.t -> RealBall.t

  (* `fresnelS prec x` computes the normalized Fresnel sine integral `S(x)`. *)
  val fresnelS : int -> RealBall.t -> RealBall.t

  (* `fresnelC prec x` computes the normalized Fresnel cosine integral `C(x)`. *)
  val fresnelC : int -> RealBall.t -> RealBall.t

  (* `expIntEi prec x` computes the Cauchy principal value exponential integral `Ei(x)`. *)
  val expIntEi : int -> RealBall.t -> RealBall.t

  (* `expIntE1 prec z` computes the principal complex exponential integral `E_1(z)`. *)
  val expIntE1 : int -> ComplexBall.t -> ComplexBall.t

  (* `expIntEn prec (n, z)` computes the generalized exponential integral `E_n(z)` (`n >= 0`). *)
  val expIntEn : int -> int * ComplexBall.t -> ComplexBall.t

  (* `logIntLi prec x` computes the logarithmic integral `li(x) = Ei(ln x)` for `x > 0`, `x <> 1`. *)
  val logIntLi : int -> RealBall.t -> RealBall.t

  (* `sinIntSi prec x` computes the sine integral `Si(x) = integral_0^x (sin t / t) dt`. *)
  val sinIntSi : int -> RealBall.t -> RealBall.t

  (* `cosIntCi prec x` computes the cosine integral `Ci(x)` for `x > 0`. *)
  val cosIntCi : int -> RealBall.t -> RealBall.t

  (* `sinhIntShi prec x` computes the hyperbolic sine integral `Shi(x)`. *)
  val sinhIntShi : int -> RealBall.t -> RealBall.t

  (* `coshIntChi prec x` computes the hyperbolic cosine integral `Chi(x)` for `x > 0`. *)
  val coshIntChi : int -> RealBall.t -> RealBall.t

  (* ---- Zeta, Hurwitz zeta, Dirichlet eta and polylogarithms ---- *)

  (* `zetaReal prec s` computes the real Riemann zeta function `zeta(s)` via Euler-Maclaurin. *)
  val zetaReal : int -> RealBall.t -> RealBall.t

  (* `zetaComplex prec s` computes the complex Riemann zeta function `zeta(s)` across all of C. *)
  val zetaComplex : int -> ComplexBall.t -> ComplexBall.t

  (* `hurwitzZetaReal prec (s, a)` computes the real Hurwitz zeta function `zeta(s, a)`. *)
  val hurwitzZetaReal : int -> RealBall.t * RealBall.t -> RealBall.t

  (* `hurwitzZetaComplex prec (s, a)` computes the complex Hurwitz zeta function `zeta(s, a)`. *)
  val hurwitzZetaComplex : int -> ComplexBall.t * ComplexBall.t -> ComplexBall.t

  (* `dirichletEtaReal prec s` computes the entire Dirichlet eta function `(1 - 2^(1 - s)) * zeta(s)`. *)
  val dirichletEtaReal : int -> RealBall.t -> RealBall.t

  (* `dirichletEtaComplex prec s` computes the complex Dirichlet eta function `eta(s)`. *)
  val dirichletEtaComplex : int -> ComplexBall.t -> ComplexBall.t

  (* `polylogReal prec (s, x)` computes the real polylogarithm `Li_s(x)` for `x < 1`. *)
  val polylogReal : int -> RealBall.t * RealBall.t -> RealBall.t

  (* `polylogComplex prec (s, z)` computes the principal complex polylogarithm `Li_s(z)` (cut `[1, +inf)`). *)
  val polylogComplex : int -> ComplexBall.t * ComplexBall.t -> ComplexBall.t

  (* `clausen prec x` computes the Clausen function `Cl_2(x) = Im(Li_2(e^(i * x)))`. *)
  val clausen : int -> RealBall.t -> RealBall.t

  (* ---- Bessel and Airy functions ---- *)

  (* `besselJReal prec (nu, x)` computes the real Bessel function of the first kind `J_nu(x)`. *)
  val besselJReal : int -> RealBall.t * RealBall.t -> RealBall.t

  (* `besselJComplex prec (nu, z)` computes complex `J_nu(z)`. *)
  val besselJComplex : int -> ComplexBall.t * ComplexBall.t -> ComplexBall.t

  (* `besselYReal prec (nu, x)` computes the real Bessel function of the second kind `Y_nu(x)`. *)
  val besselYReal : int -> RealBall.t * RealBall.t -> RealBall.t

  (* `besselYComplex prec (nu, z)` computes complex `Y_nu(z)`. *)
  val besselYComplex : int -> ComplexBall.t * ComplexBall.t -> ComplexBall.t

  (* `besselIReal prec (nu, x)` computes the modified Bessel function of the first kind `I_nu(x)`. *)
  val besselIReal : int -> RealBall.t * RealBall.t -> RealBall.t

  (* `besselIComplex prec (nu, z)` computes complex `I_nu(z)`. *)
  val besselIComplex : int -> ComplexBall.t * ComplexBall.t -> ComplexBall.t

  (* `besselKReal prec (nu, x)` computes the modified Bessel function of the second kind `K_nu(x)`. *)
  val besselKReal : int -> RealBall.t * RealBall.t -> RealBall.t

  (* `besselKComplex prec (nu, z)` computes complex `K_nu(z)`. *)
  val besselKComplex : int -> ComplexBall.t * ComplexBall.t -> ComplexBall.t

  (* `airyAiReal prec x` computes the real Airy function `Ai(x)`. *)
  val airyAiReal : int -> RealBall.t -> RealBall.t

  (* `airyAiComplex prec z` computes the entire complex Airy function `Ai(z)`. *)
  val airyAiComplex : int -> ComplexBall.t -> ComplexBall.t

  (* `airyBiReal prec x` computes the real Airy function `Bi(x)`. *)
  val airyBiReal : int -> RealBall.t -> RealBall.t

  (* `airyBiComplex prec z` computes the entire complex Airy function `Bi(z)`. *)
  val airyBiComplex : int -> ComplexBall.t -> ComplexBall.t

  (* `airyAiPrimeReal prec x` computes the real derivative `Ai'(x)`. *)
  val airyAiPrimeReal : int -> RealBall.t -> RealBall.t

  (* `airyAiPrimeComplex prec z` computes complex `Ai'(z)`. *)
  val airyAiPrimeComplex : int -> ComplexBall.t -> ComplexBall.t

  (* `airyBiPrimeReal prec x` computes the real derivative `Bi'(x)`. *)
  val airyBiPrimeReal : int -> RealBall.t -> RealBall.t

  (* `airyBiPrimeComplex prec z` computes complex `Bi'(z)`. *)
  val airyBiPrimeComplex : int -> ComplexBall.t -> ComplexBall.t

  (* ---- Orthogonal polynomials and hypergeometric functions ---- *)

  (* `chebyshevT prec (n, x)` computes the Chebyshev polynomial of the first kind `T_n(x)`. *)
  val chebyshevT : int -> int * RealBall.t -> RealBall.t

  (* `chebyshevU prec (n, x)` computes the Chebyshev polynomial of the second kind `U_n(x)`. *)
  val chebyshevU : int -> int * RealBall.t -> RealBall.t

  (* `legendreP prec (n, x)` computes the Legendre polynomial `P_n(x)` (`n >= 0`). *)
  val legendreP : int -> int * RealBall.t -> RealBall.t

  (* `legendreQ prec (n, x)` computes the Legendre function of the second kind `Q_n(x)` on `(-1, 1)`. *)
  val legendreQ : int -> int * RealBall.t -> RealBall.t

  (* `hermiteH prec (n, x)` computes the physicist's Hermite polynomial `H_n(x)` (`n >= 0`). *)
  val hermiteH : int -> int * RealBall.t -> RealBall.t

  (* `laguerreL prec (n, alpha, x)` computes the generalized Laguerre polynomial `L_n^(alpha)(x)`. *)
  val laguerreL : int -> int * RealBall.t * RealBall.t -> RealBall.t

  (* `jacobiP prec (n, alpha, beta, x)` computes the Jacobi polynomial `P_n^(alpha, beta)(x)`. *)
  val jacobiP : int -> int * RealBall.t * RealBall.t * RealBall.t -> RealBall.t

  (* `gegenbauerC prec (n, lambda, x)` computes the Gegenbauer ultraspherical polynomial `C_n^(lambda)(x)`. *)
  val gegenbauerC : int -> int * RealBall.t * RealBall.t -> RealBall.t

  (* `hypergeom0F1 prec (b, z)` computes the confluent hypergeometric limit function `0F1(; b; z)`. *)
  val hypergeom0F1 : int -> ComplexBall.t * ComplexBall.t -> ComplexBall.t

  (* `hypergeom1F1 prec (a, b, z)` computes Kummer's confluent hypergeometric function `1F1(a; b; z)`. *)
  val hypergeom1F1 : int -> ComplexBall.t * ComplexBall.t * ComplexBall.t -> ComplexBall.t

  (* `hypergeom2F1 prec (a, b, c, z)` computes Gauss's hypergeometric function `2F1(a, b; c; z)` with analytic continuation. *)
  val hypergeom2F1 : int -> ComplexBall.t * ComplexBall.t * ComplexBall.t * ComplexBall.t -> ComplexBall.t

  (* `hypergeomPFQ prec (aList, bList, z)` computes generalized `pFq(a_1..a_p; b_1..b_q; z)` on its convergence disk. *)
  val hypergeomPFQ : int -> ComplexBall.t list * ComplexBall.t list * ComplexBall.t -> ComplexBall.t

  (* ---- Elliptic integrals, Jacobi theta and Weierstrass elliptic functions ---- *)

  (* `ellipticK prec m` computes the complete elliptic integral of the first kind `K(m)` via AGM. *)
  val ellipticK : int -> ComplexBall.t -> ComplexBall.t

  (* `ellipticE prec m` computes the complete elliptic integral of the second kind `E(m)` via AGM. *)
  val ellipticE : int -> ComplexBall.t -> ComplexBall.t

  (* `ellipticPi prec (n, m)` computes the complete elliptic integral of the third kind `Pi(n, m)`. *)
  val ellipticPi : int -> ComplexBall.t * ComplexBall.t -> ComplexBall.t

  (* `carlsonRF prec (x, y, z)` computes Carlson's symmetric elliptic integral `R_F(x, y, z)`. *)
  val carlsonRF : int -> ComplexBall.t * ComplexBall.t * ComplexBall.t -> ComplexBall.t

  (* `carlsonRD prec (x, y, z)` computes Carlson's symmetric elliptic integral `R_D(x, y, z)`. *)
  val carlsonRD : int -> ComplexBall.t * ComplexBall.t * ComplexBall.t -> ComplexBall.t

  (* `carlsonRJ prec (x, y, z, p)` computes Carlson's symmetric elliptic integral `R_J(x, y, z, p)`. *)
  val carlsonRJ : int -> ComplexBall.t * ComplexBall.t * ComplexBall.t * ComplexBall.t -> ComplexBall.t

  (* `jacobiTheta prec (z, tau)` computes `(theta_1, theta_2, theta_3, theta_4)` at `(z, tau)` with `Im tau > 0`. *)
  val jacobiTheta : int -> ComplexBall.t * ComplexBall.t ->
                    {t1 : ComplexBall.t, t2 : ComplexBall.t, t3 : ComplexBall.t, t4 : ComplexBall.t}

  (* `weierstrassInvariants prec tau` computes lattice invariants `(g_2, g_3, Delta)` for `Z + tau * Z` (`Im tau > 0`). *)
  val weierstrassInvariants : int -> ComplexBall.t ->
                              {g2 : ComplexBall.t, g3 : ComplexBall.t, delta : ComplexBall.t}

  (* `weierstrassP prec (z, tau)` computes Weierstrass elliptic function `wp(z; 1, tau)` (`Im tau > 0`). *)
  val weierstrassP : int -> ComplexBall.t * ComplexBall.t -> ComplexBall.t

  (* `weierstrassPPrime prec (z, tau)` computes the derivative `wp'(z; 1, tau)` (`Im tau > 0`). *)
  val weierstrassPPrime : int -> ComplexBall.t * ComplexBall.t -> ComplexBall.t

  (* `weierstrassZeta prec (z, tau)` computes the Weierstrass zeta function `zeta_W(z; 1, tau)` (`Im tau > 0`). *)
  val weierstrassZeta : int -> ComplexBall.t * ComplexBall.t -> ComplexBall.t

  (* `weierstrassSigma prec (z, tau)` computes the entire Weierstrass sigma function `sigma(z; 1, tau)` (`Im tau > 0`). *)
  val weierstrassSigma : int -> ComplexBall.t * ComplexBall.t -> ComplexBall.t

  (* ---- Lambert W function ---- *)

  (* `lambertWReal prec (branch, x)` computes real Lambert `W_0(x)` (`branch = 0`) or `W_{-1}(x)` (`branch = ~1`). *)
  val lambertWReal : int -> int * RealBall.t -> RealBall.t

  (* `lambertWComplex prec (branch, z)` computes complex Lambert `W_k(z)` certified by Krawczyk iteration. *)
  val lambertWComplex : int -> int * ComplexBall.t -> ComplexBall.t
end
