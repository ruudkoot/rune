(* Pure analytic Dokchitser / Cohen-Molin functional-equation L-series engine
   sitting in `lib/math/realinf` so `lib/math/nf` (`bnrL1`), `lib/math/curve`
   (`ellL1`, `ellAnalyticRank`, `ellBsd`, `ellHeegner`), `lib/math/modform`,
   and `lib/math/lfun` share one cycle-free analytic L-series core.

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `lfuncreate`, `lfuninit`, `lfun`, `lfunlambda`,
   `lfunhardy`, `lfunzeros`, `lfunorderzero`, `lfuncheckfeq`, `lfunrootres`,
   `lfuntheta`, `lfunthetainit`, `lfunthetacost`, `lfuncost`; FLINT
   `acb_dirichlet`; SageMath `Dokchitser`. *)
signature L_SERIES =
sig
  (* ---- Types ---- *)

  (* Polar singularity `{pole, residue}` of a completed L-function `Lambda(s)`. *)
  type polar_part = {
    pole : ComplexBall.t,
    principalPart : ComplexBall.t list   (* Laurent coefficients `(s - pole)^(-1), (s - pole)^(-2), ...`. *)
  }

  (* Functional-equation specification of a motivic/analytic L-series `L(s) = sum a_n n^(-s)`. *)
  type spec = {
    an : int -> int -> ComplexBall.t vector,          (* `an prec n` returns `[a_1, ..., a_n]`. *)
    dualAn : (int -> int -> ComplexBall.t vector) option, (* Dual coefficients `a*_n` (`NONE` if self-dual or conjugate). *)
    gammaShifts : ComplexBall.t list,                 (* `V_j` in `gamma(s) = prod Gamma_R(s + V_j)`. *)
    weight : int,                                     (* Motivic weight `k` (`s <-> k - s`). *)
    conductor : RealBall.t,                           (* Analytic conductor `N > 0`. *)
    rootNumber : ComplexBall.t option,                (* Root number `eps` (`|eps| = 1`); `NONE` to compute from feq. *)
    poles : polar_part list                           (* Poles of `Lambda(s)` (`[]` if entire). *)
  }

  (* Precomputed evaluation context for a domain box `[sigma_min, sigma_max] x [-tMax, tMax]`. *)
  type ldata

  (* Precomputed theta-function evaluator `theta(t)` for `L(s)`. *)
  type theta_data

  (* Domain box for precomputation. *)
  type domain_box = {
    center : RealBall.t,
    halfWidth : RealBall.t,
    tMax : RealBall.t,
    derivOrder : int
  }

  (* ---- Initialization and cost estimation ---- *)

  (* `cost prec (s, box)` estimates `(numTerms, workingBitPrec)` required to evaluate `s` on `box`.

     Equivalents: PARI/GP `lfuncost`. *)
  val cost : int -> spec * domain_box -> {terms : int, workBits : int}

  (* `init prec (s, box)` precomputes inverse-Mellin tables and Dirichlet coefficients for `s` on `box`.

     Equivalents: PARI/GP `lfuninit`. *)
  val init : int -> spec * domain_box -> ldata

  (* `specOf h` returns the underlying functional-equation specification of `h`. *)
  val specOf : ldata -> spec

  (* ---- Evaluation, derivatives, zeros, and functional equation ---- *)

  (* `eval prec (h, s, derivOrder)` evaluates the `derivOrder`-th derivative `L^(derivOrder)(s)`.

     Equivalents: PARI/GP `lfun`. *)
  val eval : int -> ldata * ComplexBall.t * int -> ComplexBall.t BallAnalysis.approx

  (* `lambda prec (h, s, derivOrder)` evaluates the completed L-function `Lambda^(derivOrder)(s)`.

     Equivalents: PARI/GP `lfunlambda`. *)
  val lambda : int -> ldata * ComplexBall.t * int -> ComplexBall.t BallAnalysis.approx

  (* `hardy prec (h, t)` evaluates the real-valued Hardy Z-function on the critical line `Re(s) = k/2`.

     Equivalents: PARI/GP `lfunhardy`. *)
  val hardy : int -> ldata * RealBall.t -> RealBall.t BallAnalysis.approx

  (* `orderZero prec (h, tolBitsOpt)` computes the analytic order of vanishing at the central point `k/2` and leading derivative.

     Equivalents: PARI/GP `lfunorderzero`. *)
  val orderZero : int -> ldata * int option -> {order : int, leadingCoeff : ComplexBall.t} BallAnalysis.approx

  (* `zeros prec (h, tRange)` locates zeros of `L(k/2 + i*t)` for `t` in `[tMin, tMax]`.

     Equivalents: PARI/GP `lfunzeros`. *)
  val zeros : int -> ldata * (RealBall.t * RealBall.t) -> RealBall.t list BallAnalysis.approx

  (* `checkFeq prec (h, tOpt)` checks the functional equation at test points, returning the bit accuracy of agreement (`< 0` means good).

     Equivalents: PARI/GP `lfuncheckfeq`. *)
  val checkFeq : int -> ldata * RealBall.t option -> int

  (* `rootRes prec h` computes the missing root number `eps` and polar residues from the functional equation.

     Equivalents: PARI/GP `lfunrootres`. *)
  val rootRes : int -> ldata -> {rootNumber : ComplexBall.t, poles : polar_part list} BallAnalysis.approx

  (* ---- Theta series ---- *)

  (* `thetaCost prec (s, tMin, derivOrder)` estimates the number of terms needed for `theta(t)`.

     Equivalents: PARI/GP `lfunthetacost`. *)
  val thetaCost : int -> spec * RealBall.t * int -> int

  (* `thetaInit prec (s, tMin, derivOrder)` precomputes a theta-series evaluator for `s`.

     Equivalents: PARI/GP `lfunthetainit`. *)
  val thetaInit : int -> spec * RealBall.t * int -> theta_data

  (* `theta prec (th, t, derivOrder)` evaluates the `derivOrder`-th derivative of the theta function at `t`.

     Equivalents: PARI/GP `lfuntheta`. *)
  val theta : int -> theta_data * ComplexBall.t * int -> ComplexBall.t BallAnalysis.approx

  (* ---- Algebraic combinators on L-series ---- *)

  (* `mul (s1, s2)` forms the product L-series `L_1(s) * L_2(s)`.

     Equivalents: PARI/GP `lfunmul`. *)
  val mul : spec * spec -> spec

  (* `divL (s1, s2)` forms the quotient L-series `L_1(s) / L_2(s)`.

     Equivalents: PARI/GP `lfundiv`. *)
  val divL : spec * spec -> spec

  (* `dual s` forms the dual L-series `L*(s)`.

     Equivalents: PARI/GP `lfundual`. *)
  val dual : spec -> spec

  (* `shift (s, d)` forms the shifted L-series `L(s - d)`.

     Equivalents: PARI/GP `lfunshift`. *)
  val shift : spec * Rational.t -> spec
end
