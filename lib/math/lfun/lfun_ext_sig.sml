(* Extended motivic L-functions (`H139`) built over `LSeries` and `LFun`:
   bridges from Dokchitser `ArtinRep`, function-field elliptic curves `EllFun`,
   Hilbert newforms `HilbertMF`, Bianchi newforms `BianchiMF`, algebraic
   modular eigenforms `AlgMF`, and modular abelian varieties `ModAbVar`, plus
   general motivic tensor products, symmetric and exterior powers, quadratic
   and Dirichlet twists, products/quotients, certified Taylor expansions,
   functional-equation verification, and critical-line zero finding.

   Area: Mathematics

   Equivalents: Magma V2.30 H139 `LSeries`, `TensorProduct`, `SymmetricPower`,
   `HodgeStructure`, `Twist`, `CheckFunctionalEquation`, `LTaylor`,
   `AnalyticRank`, `LeadingCoefficient`, `LSetPrecision`, `Zeros`. *)
signature LFUN_EXT =
sig
  (* ---- Types ---- *)

  (* Exact rational L-function data for an elliptic curve over `F_q(t)`. *)
  type ell_fun_lfun = {
    lPoly : RatPoly.t,           (* Exact L-polynomial `L(E / F_q(t), T) in Q[T]`. *)
    degree : int,                (* Degree `deg L(E, T) = deg(conductor) - 4`. *)
    rootNumber : int,            (* Global sign `eps in {~1, 1}` in `L(1/(q^2 T)) = eps * (q T)^(-deg) * L(T)`. *)
    analyticRank : int,          (* Order of vanishing at `T = 1/q`. *)
    functionalEqOk : bool,       (* `true` iff the geometric functional equation holds identically. *)
    riemannHypothesisOk : bool,  (* `true` iff all inverse roots satisfy `|alpha_i| = q` (Sturm certified). *)
    rankBound : int              (* Proven upper bound on Mordell-Weil rank `rank E(F_q(t))`. *)
  }

  (* Result of checking the functional equation of an `LFun.t`. *)
  type feq_check = {
    residualBits : int,          (* Bit accuracy `ceil(log2(|err|))` from `LSeries.checkFeq` (`< 0` means good). *)
    ok : bool                    (* `true` iff `residualBits` meets the target precision threshold. *)
  }

  (* ---- Motivic constructors ---- *)

  (* `fromArtinRep r` bridges Dokchitser Artin representation `r` into `LFun.t`.

     Preserves the exact Artin conductor, gamma factors, local Euler factors at
     all unramified and ramified primes, poles from trivial constituents, and
     global Artin root number (including symplectic `W = ~1`).

     Equivalents: Magma V2.30 H139 `LSeries(ArtinRepresentation)`. *)
  val fromArtinRep : ArtinRep.t -> LFun.t

  (* `fromEllFun e` computes the exact rational L-polynomial and invariants of `e / F_q(t)`.

     Verifies the geometric functional equation `L(1/(q^2 T)) = eps * (q T)^(-deg) * L(T)`,
     the analytic rank at `T = 1/q`, and the weight-2 Riemann Hypothesis `|alpha_i| = q`
     via exact Sturm sign-variation counting on the palindromic reduced polynomial.

     Raises: `MathError.Error` with `Unsupported` if `e` is constant.

     Equivalents: Magma V2.30 H134 `LFunction`, `AnalyticRank`. *)
  val fromEllFun : FiniteField.elt EllFun.curve -> ell_fun_lfun

  (* `fromHilbertNewform (sp, nf)` constructs the degree-`2*[F:Q]` L-function of rational Hilbert newform `nf` in `sp`.

     Uses conductor `d_F^2 * N(level)`, parallel weight-`k` gamma shifts `[0, ..., 0, 1, ..., 1]`,
     local Euler factors from prime-ideal eigenvalues `a_p`, and Atkin-Lehner signs at bad primes.

     Raises: `MathError.Error` with `Unsupported` if `nf` is not rational (`dimension <> 1`) or weight is not parallel.

     Equivalents: Magma V2.30 H139 `LSeries(ModFrmHilElt)`. *)
  val fromHilbertNewform : HilbertMF.t * HilbertMF.newform -> LFun.t

  (* `fromBianchiNewform (sp, nf)` constructs the degree-4 L-function of rational weight-2 Bianchi newform `nf` in `sp`.

     Uses conductor `D_K^2 * N(level)`, gamma shifts `[0, 0, 1, 1]`, exact local Euler factors
     at split, inert, and ramified primes, and Atkin-Lehner signs at bad primes.

     Raises: `MathError.Error` with `Unsupported` if `nf` is not rational (`dimension <> 1`) or `weight sp <> 2`.

     Equivalents: Magma V2.30 H139 `LSeries`. *)
  val fromBianchiNewform : BianchiMF.t * BianchiMF.newform -> LFun.t

  (* `fromAlgNewform (sp, eig, conductor)` bridges rational orthogonal `AlgMF` eigenform `eig` with given `conductor` into `LFun.t`.

     Supports definite orthogonal genera of ranks `2` (weight 1), `3` (weight 2, Jacquet-Langlands),
     and `4` (weight 3 Rankin-Selberg/spin), recovering any missing bad-prime or `p = 2` Euler factors
     by functional-equation matching when needed.

     Raises: `MathError.Error` with `Domain` or `Unsupported` if `conductor < 1`, `eig` is not rational, or rank is unsupported. *)
  val fromAlgNewform : AlgMF.t * AlgMF.eigenform * IntInf.int -> LFun.t

  (* `fromModAbVar a` bridges modular abelian variety `a` into its degree-`2*dim(a)` motivic `LFun.t`.

     Uses `ModAbVar.lSeriesData` directly for dimension-1 factors and exact matrix characteristic
     Euler factors `det(I - T * T_p + p * T^2 * I)` for higher-dimensional simple factors.

     Raises: `MathError.Error` with `Domain` if `ModAbVar.dimension a = 0`.

     Equivalents: Magma V2.30 H148 `LSeries`. *)
  val fromModAbVar : ModAbVar.t -> LFun.t

  (* ---- Motivic operations ---- *)

  (* `tensorProduct (l1, l2)` forms the motivic / Rankin-Selberg tensor product `L(M_1 (x) M_2, s)`.

     Computes exact local Euler factors via Newton power-sum products `s_k(M_1 (x) M_2) = s_k(M_1) * s_k(M_2)`,
     exact Hodge-Deligne gamma-shift tensor products, and exact coprime conductor `N_1^d_2 * N_2^d_1`.

     Raises: `MathError.Error` with `Domain` if conductors are invalid.

     Equivalents: Magma V2.30 H139 `TensorProduct`. *)
  val tensorProduct : LFun.t * LFun.t -> LFun.t

  (* `symmetricPower (l, m)` forms the `m`-th symmetric power L-function `L(Sym^m M, s)` for `m >= 0`.

     Delegates elliptic-curve L-functions to Martin-Watkins exact bad-prime arithmetic (`LFun.symPow`)
     and handles general motives via Hodge-Deligne gamma shifts and exact symmetric-power local Euler factors.

     Raises: `MathError.Error` with `Domain` if `m < 0` or `Budget` if `m` exceeds the supported bound.

     Equivalents: Magma V2.30 H139 `SymmetricPower`; PARI/GP `lfunsympow`. *)
  val symmetricPower : LFun.t * int -> LFun.t

  (* `exteriorPower (l, m)` forms the `m`-th exterior power L-function `L(Lambda^m M, s)` for `0 <= m <= deg(l)`.

     For `m = deg(l)`, computes the determinant L-function `L(det M, s)` and identifies its exact primitive
     character and shift.

     Raises: `MathError.Error` with `Domain` if `m < 0` or `m > deg(l)`. *)
  val exteriorPower : LFun.t * int -> LFun.t

  (* `twistByQuadratic (l, disc)` twists `l` by the quadratic Kronecker character of discriminant `disc`.

     Reduces `disc` to its fundamental quadratic discriminant (returning `l` when trivial).

     Raises: `MathError.Error` with `Domain` if `disc = 0`.

     Equivalents: Magma V2.30 H139 `Translate`, `Twist`. *)
  val twistByQuadratic : LFun.t * IntInf.int -> LFun.t

  (* `twistByDirichlet (l, g, chi)` twists `l` by the primitive Dirichlet character underlying `(g, chi)`.

     Equivalents: Magma V2.30 H139 `Twist`; PARI/GP `lfuntwist`. *)
  val twistByDirichlet : LFun.t * ZnStar.group * ZnStar.dchar -> LFun.t

  (* `product (l1, l2)` forms the product L-function `L_1(s) * L_2(s)` (exact Euler polynomial product).

     Equivalents: Magma V2.30 H139 `*`; PARI/GP `lfunmul`. *)
  val product : LFun.t * LFun.t -> LFun.t

  (* `quotient (l1, l2)` forms the quotient L-function `L_1(s) / L_2(s)` (exact Euler polynomial division).

     Equivalents: Magma V2.30 H139 `/`; PARI/GP `lfundiv`. *)
  val quotient : LFun.t * LFun.t -> LFun.t

  (* ---- Taylor expansions, functional equation verification, and zeros ---- *)

  (* `taylorExpansion (l, s0, order, prec)` returns certified Taylor coefficients `[c_0, c_1, ..., c_order]` of `L(s)` at `s0` to `prec` bits.

     Satisfies `L(s) = sum_{j=0}^order c_j * (s - s0)^j + O((s - s0)^(order + 1))` with `c_j = L^(j)(s0) / j!`.

     Raises: `MathError.Error` with `Domain` if `order < 0` or `s0` is non-finite, or `Precision` if `prec < 1`.

     Equivalents: Magma V2.30 H139 `LTaylor`. *)
  val taylorExpansion : LFun.t * ComplexBall.t * int * int -> ComplexBall.t list

  (* `analyticOrderOfVanishing (l, prec)` computes the analytic order of vanishing `ord_{s = k/2} L(s)` at the central point `k/2` to `prec` bits.

     Raises: `MathError.Error` with `Precision` if `prec < 1`.

     Equivalents: Magma V2.30 H139 `AnalyticRank`; PARI/GP `lfunorderzero`. *)
  val analyticOrderOfVanishing : LFun.t * int -> int

  (* `leadingCoefficient (l, prec)` computes the leading central Taylor coefficient `L^(r)(k/2) / r!` at `s = k/2` to `prec` bits.

     Raises: `MathError.Error` with `Precision` if `prec < 1`.

     Equivalents: Magma V2.30 H139 `LeadingCoefficient`. *)
  val leadingCoefficient : LFun.t * int -> ComplexBall.t

  (* `verifyFunctionalEquation (l, prec)` checks the functional equation of `l` at `prec` bits via `LSeries.checkFeq`.

     Raises: `MathError.Error` with `Precision` if `prec < 1`.

     Equivalents: Magma V2.30 H139 `CheckFunctionalEquation`; PARI/GP `lfuncheckfeq`. *)
  val verifyFunctionalEquation : LFun.t * int -> feq_check

  (* `zerosUpTo (l, tMax, prec)` locates critical-line zeros `L(k/2 + i*t) = 0` for `t in [0, tMax]` as certified `RealBall.t` enclosures at `prec` bits.

     Scans sign changes of the real-valued Hardy Z-function `Z(t)` and refines each zero by bisection.

     Raises: `MathError.Error` with `Domain` if `tMax < 0` or `Precision` if `prec < 1`.

     Equivalents: Magma V2.30 H139 `Zeros`; PARI/GP `lfunzeros`. *)
  val zerosUpTo : LFun.t * Rational.t * int -> RealBall.t list
end
