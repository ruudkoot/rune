(* Magma V2.30 typed compatibility facades for Elliptic Curves (`H131`),
   Elliptic Curves over Finite Fields (`H132`), Elliptic Curves over `Q` and
   Number Fields (`H133`), Elliptic Curves over Function Fields (`H134`),
   Models of Genus One Curves (`H135`), and Plane Quartics (`H136`).

   Wraps `Ell`, `EllDb`, `EllDescent`, `EllFun`, `Genus1Model`, and
   `PlaneQuartic` with exact Magma V2.30 intrinsic names.

   Area: Mathematics

   Equivalents: Magma V2.30 `H131` (`Elliptic Curves`), `H132` (`Elliptic
   Curves over Finite Fields`), `H133` (`Elliptic Curves over Q and Number
   Fields`), `H134` (`Elliptic Curves over Function Fields`), `H135` (`Models
   of Genus One Curves`), `H136` (`Plane Quartics`). *)

(* Magma V2.30 Elliptic Curves compatibility facade (`H131`).

   Area: Mathematics

   Equivalents: Magma V2.30 `H131` (`EllipticCurve`,
   `EllipticCurveFromjInvariant`, `DivisionPolynomial`, `IsogenyFromKernel`,
   `WeilPairing`, `Periods`, `WeierstrassSeries`). *)
signature MAGMA_CRV_ELL =
sig
  (* General Weierstrass coefficients `[a1, a2, a3, a4, a6]` (`'a Ell.weierstrass`). *)
  type 'a weierstrass = 'a Ell.weierstrass

  (* Point on an elliptic curve (`'a Ell.point`). *)
  type 'a point = 'a Ell.point

  (* Admissible Weierstrass coordinate change `[u, r, s, t]` (`'a Ell.change`). *)
  type 'a change = 'a Ell.change

  (* Velu isogeny map (`'a Ell.isogeny_map`). *)
  type 'a isogeny_map = 'a Ell.isogeny_map

  (* Precomputed elliptic curve over `C` (`Ell.curve_c`, refined via `where type`). *)
  type curve_c

  (* Precomputed elliptic curve over `Q_p` (`Ell.curve_padic`, refined via `where type`). *)
  type curve_padic

  (* ---- Generic curve arithmetic over any `FieldCtx` ---- *)

  (* `EllipticCurve (a1, a2, a3, a4, a6)` builds the Weierstrass model `[a1, a2, a3, a4, a6]`. *)
  val EllipticCurve : 'a * 'a * 'a * 'a * 'a -> 'a weierstrass

  (* `ShortWeierstrass (zero, a4, a6)` builds the short Weierstrass model `y^2 = x^3 + a4*x + a6`. *)
  val ShortWeierstrass : 'a * 'a * 'a -> 'a weierstrass

  (* `EllipticCurveFromjInvariant ctx j` constructs a Weierstrass model over `ctx` with `j`-invariant `j`. *)
  val EllipticCurveFromjInvariant : 'a RingCtx.field_ctx -> 'a -> 'a weierstrass

  (* `Invariants ctx w` computes `{b2, b4, b6, b8, c4, c6, disc, j}` for Weierstrass model `w`. *)
  val Invariants : 'a RingCtx.field_ctx -> 'a weierstrass -> {
    b2 : 'a, b4 : 'a, b6 : 'a, b8 : 'a, c4 : 'a, c6 : 'a, disc : 'a, j : 'a
  }

  (* `IsOnCurve ctx (w, p)` tests whether point `p` lies on `w`. *)
  val IsOnCurve : 'a RingCtx.field_ctx -> 'a weierstrass * 'a point -> bool

  (* `Add ctx (w, p, q)` computes `p + q` on `w`. *)
  val Add : 'a RingCtx.field_ctx -> 'a weierstrass * 'a point * 'a point -> 'a point

  (* `Neg ctx (w, p)` computes `-p` on `w`. *)
  val Neg : 'a RingCtx.field_ctx -> 'a weierstrass * 'a point -> 'a point

  (* `Sub ctx (w, p, q)` computes `p - q` on `w`. *)
  val Sub : 'a RingCtx.field_ctx -> 'a weierstrass * 'a point * 'a point -> 'a point

  (* `ScalarMul ctx (w, p, n)` computes `[n]p` on `w`. *)
  val ScalarMul : 'a RingCtx.field_ctx -> 'a weierstrass * 'a point * IntInf.int -> 'a point

  (* `WeierstrassChange ctx (w, ch)` applies coordinate change `ch` to model `w`. *)
  val WeierstrassChange : 'a RingCtx.field_ctx -> 'a weierstrass * 'a change -> 'a weierstrass

  (* `TransformPoint ctx (p, ch)` transforms point `p` under `ch`. *)
  val TransformPoint : 'a RingCtx.field_ctx -> 'a point * 'a change -> 'a point

  (* `TransformPointInv ctx (p, ch)` applies inverse transform of `ch` to `p`. *)
  val TransformPointInv : 'a RingCtx.field_ctx -> 'a point * 'a change -> 'a point

  (* `ComposeChange ctx (c1, c2)` composes two Weierstrass coordinate changes. *)
  val ComposeChange : 'a RingCtx.field_ctx -> 'a change * 'a change -> 'a change

  (* `InvertChange ctx ch` inverts Weierstrass coordinate change `ch`. *)
  val InvertChange : 'a RingCtx.field_ctx -> 'a change -> 'a change

  (* `DivisionPolynomial ctx (w, n)` computes the `n`-th division polynomial `psi_n(x)`. *)
  val DivisionPolynomial : 'a RingCtx.field_ctx -> 'a weierstrass * int -> 'a PolyCtx.poly

  (* `MultiplicationByMMap ctx (w, n)` computes `(phi_n(x), psi_n^2(x))` for `[n]P`. *)
  val MultiplicationByMMap : 'a RingCtx.field_ctx -> 'a weierstrass * int -> 'a PolyCtx.poly * 'a PolyCtx.poly

  (* `IsogenyFromKernel ctx (w, kernelPoly)` computes the Velu isogeny with kernel `kernelPoly`. *)
  val IsogenyFromKernel : 'a RingCtx.field_ctx -> 'a weierstrass * 'a PolyCtx.poly -> 'a isogeny_map

  (* `EvaluateIsogeny ctx (iso, p)` evaluates isogeny `iso` at point `p`. *)
  val EvaluateIsogeny : 'a RingCtx.field_ctx -> 'a isogeny_map * 'a point -> 'a point

  (* `WeilPairing ctx (w, p, q, m)` computes the `m`-th Weil pairing `e_m(p, q)`. *)
  val WeilPairing : 'a RingCtx.field_ctx -> 'a weierstrass * 'a point * 'a point * IntInf.int -> 'a

  (* ---- Complex analytic and p-adic elliptic curves ---- *)

  (* `EllipticCurveC prec w` initializes a complex elliptic curve at `prec` bits. *)
  val EllipticCurveC : int -> ComplexBall.t weierstrass -> curve_c

  (* `Periods prec e` computes complex lattice periods `{omega1, omega2, area}`. *)
  val Periods : int -> curve_c -> {omega1 : ComplexBall.t, omega2 : ComplexBall.t, area : RealBall.t}

  (* `QuasiPeriods prec e` computes the quasi-periods `(eta1, eta2)`. *)
  val QuasiPeriods : int -> curve_c -> ComplexBall.t * ComplexBall.t

  (* `EisensteinNumber prec (e, weight, normalized)` computes the lattice Eisenstein number. *)
  val EisensteinNumber : int -> curve_c * int * bool -> ComplexBall.t

  (* `WeierstrassP prec (e, z)` computes `(wp(z), wp'(z))`. *)
  val WeierstrassP : int -> curve_c * ComplexBall.t -> ComplexBall.t * ComplexBall.t

  (* `WeierstrassZeta prec (e, z)` computes the Weierstrass zeta value `zeta(z)`. *)
  val WeierstrassZeta : int -> curve_c * ComplexBall.t -> ComplexBall.t

  (* `WeierstrassSigma prec (e, z)` computes the Weierstrass sigma value `sigma(z)`. *)
  val WeierstrassSigma : int -> curve_c * ComplexBall.t -> ComplexBall.t

  (* `jInvariantC prec tau` evaluates the modular `j`-function `j(tau)`. *)
  val jInvariantC : int -> ComplexBall.t -> ComplexBall.t

  (* `EllipticLogarithmC prec (e, pt)` maps `pt` into the complex torus `C / Lambda`. *)
  val EllipticLogarithmC : int -> curve_c * ComplexBall.t point -> ComplexBall.t

  (* `EllipticExponentialC prec (e, z)` maps `z in C / Lambda` back to a point on `e`. *)
  val EllipticExponentialC : int -> curve_c * ComplexBall.t -> ComplexBall.t point

  (* `EllipticCurvePadic (f, w, relPrec)` initializes a `p`-adic elliptic curve over `Q_p`. *)
  val EllipticCurvePadic : Padic.field * Padic.t weierstrass * int -> curve_padic
end

(* Magma V2.30 Elliptic Curves over Finite Fields compatibility facade (`H132`).

   Area: Mathematics

   Equivalents: Magma V2.30 `H132` (`SEA`, `Satoh`, `TraceOfFrobenius`,
   `AbelianGroup`, `Log`, `TatePairing`, `IsSupersingular`,
   `SupersingularjInvariant`, `IsogenyGraph`). *)
signature MAGMA_CRV_ELL_FF =
sig
  (* Precomputed elliptic curve over `F_q` (`Ell.curve_ff`, refined via `where type`). *)
  type curve

  (* Optional `seadata` modular-polynomial lookup hook (`Ell.sea_hook`). *)
  type sea_hook = Ell.sea_hook

  (* Result of Satoh/AGM canonical-lift point counting (`EllDescent.small_char_result`). *)
  type small_char_result = EllDescent.small_char_result

  (* Abelian group decomposition of `E(F_q)` (`EllDescent.group_ff_result`). *)
  type group_ff_result = EllDescent.group_ff_result

  (* Finite `ell`-isogeny volcano / graph component (`EllDescent.isogeny_graph_result`). *)
  type isogeny_graph_result = EllDescent.isogeny_graph_result

  (* `EllipticCurve (f, w)` initializes an elliptic curve over finite field `f`. *)
  val EllipticCurve : FiniteField.field * FiniteField.elt Ell.weierstrass -> curve

  (* `Cardinality (hookOpt, e)` computes `#E(F_q)` via BSGS/SEA. *)
  val Cardinality : sea_hook option * curve -> IntInf.int

  (* `SEA (hookOpt, e)` computes `#E(F_q)` using the Schoof-Elkies-Atkin algorithm. *)
  val SEA : sea_hook option * curve -> IntInf.int

  (* `TraceOfFrobenius (hookOpt, e)` returns the Frobenius trace `a_q = q + 1 - #E(F_q)`. *)
  val TraceOfFrobenius : sea_hook option * curve -> IntInf.int

  (* `FrobeniusCharacteristicPolynomial (hookOpt, e)` returns `x^2 - a_q*x + q`. *)
  val FrobeniusCharacteristicPolynomial : sea_hook option * curve -> IntPoly.t

  (* `AbelianGroup (hookOpt, e)` computes the finite abelian group and generators of `E(F_q)`. *)
  val AbelianGroup : sea_hook option * curve -> {group : AbelianGroup.t, gens : FiniteField.elt Ell.point list}

  (* `Log (hookOpt, e, p, base, orderOpt)` computes the discrete logarithm `k` with `[k]base = p`. *)
  val Log :
      sea_hook option * curve * FiniteField.elt Ell.point * FiniteField.elt Ell.point * IntInf.int option
      -> IntInf.int option

  (* `TatePairing (e, p, q, m)` computes the reduced Tate pairing `t_m(p, q)` in `F_q^*`. *)
  val TatePairing : curve * FiniteField.elt Ell.point * FiniteField.elt Ell.point * IntInf.int -> FiniteField.elt

  (* `IsSupersingular e` tests whether `e / F_q` is supersingular. *)
  val IsSupersingular : curve -> bool

  (* `SupersingularjInvariant p` returns a supersingular `j`-invariant in `F_{p^2}`. *)
  val SupersingularjInvariant : IntInf.int -> FiniteField.field * FiniteField.elt

  (* `ModularEquation (hookOpt, level)` returns the classical modular polynomial `Phi_level(x, y)`. *)
  val ModularEquation : sea_hook option * int -> IntPoly.t vector

  (* `SatohOrder (f, w)` counts `#E(F_q)` via Satoh/AGM canonical lift in small char (or SEA). *)
  val SatohOrder : FiniteField.field * FiniteField.elt Ell.weierstrass -> small_char_result

  (* `AbelianGroupStructure (f, w)` computes `E(F_q) ~= Z/n_1 x Z/n_2` with Weil-pairing generators. *)
  val AbelianGroupStructure : FiniteField.field * FiniteField.elt Ell.weierstrass -> group_ff_result

  (* `IsogenyGraph (f, w, ell, maxNodes)` builds the `ell`-isogeny volcano/graph component around `w / f`. *)
  val IsogenyGraph : FiniteField.field * FiniteField.elt Ell.weierstrass * int * int -> isogeny_graph_result
end

(* Magma V2.30 Elliptic Curves over `Q` and Number Fields compatibility facade (`H133`).

   Area: Mathematics

   Equivalents: Magma V2.30 `H133` (`EllipticCurve`, `MinimalModel`,
   `Conductor`, `LocalInformation`, `TamagawaNumber`, `RootNumber`,
   `TorsionSubgroup`, `TwoIsogenySelmerGroups`, `TwoDescent`, `ThreeDescent`,
   `FourDescent`, `CasselsTatePairing`, `EightDescent`, `Saturation`,
   `IntegralPoints`, `SIntegralPoints`, `HeegnerPoint`, `Height`,
   `HeightPairing`, `AnalyticRank`, `ModularDegree`, `CremonaReference`). *)
signature MAGMA_CRV_ELL_QNF =
sig
  (* Precomputed elliptic curve over `Q` (`Ell.curve_q`, refined via `where type`). *)
  type curve_q

  (* Precomputed elliptic curve over a number field `K` (`Ell.curve_nf`, refined via `where type`). *)
  type curve_nf

  (* Precomputed 2-descent context (`Ell.rank_ctx`, refined via `where type`). *)
  type rank_ctx

  (* Result of 2-descent Mordell-Weil rank computation (`Ell.rank_result`). *)
  type rank_result = Ell.rank_result

  (* Tate local reduction data (`Ell.local_red`). *)
  type local_red = Ell.local_red

  (* Global minimal reduction data (`Ell.global_red`). *)
  type global_red = Ell.global_red

  (* Pure `elldata` hook (`Ell.ell_hook`). *)
  type ell_hook = Ell.ell_hook

  (* Cremona database entry (`EllDb.entry`). *)
  type db_entry = EllDb.entry

  (* Built-in or external LMFDB curve record (`EllDescent.lmfdb_entry`). *)
  type lmfdb_entry = EllDescent.lmfdb_entry

  (* Pure external LMFDB lookup hook (`EllDescent.lmfdb_hook`). *)
  type lmfdb_hook = EllDescent.lmfdb_hook

  (* Binary quartic 2-covering (`EllDescent.binary_quartic`). *)
  type binary_quartic = EllDescent.binary_quartic

  (* Ternary cubic 3-covering (`EllDescent.ternary_cubic`). *)
  type ternary_cubic = EllDescent.ternary_cubic

  (* Quadric intersection 4-covering (`EllDescent.quadric_intersection`). *)
  type quadric_intersection = EllDescent.quadric_intersection

  (* Result of 2-isogeny descent (`EllDescent.two_isogeny_result`). *)
  type two_isogeny_result = EllDescent.two_isogeny_result

  (* Result of general 2-descent (`EllDescent.two_descent_result`). *)
  type two_descent_result = EllDescent.two_descent_result

  (* Result of 3-descent (`EllDescent.three_descent_result`). *)
  type three_descent_result = EllDescent.three_descent_result

  (* Result of 4-descent (`EllDescent.four_descent_result`). *)
  type four_descent_result = EllDescent.four_descent_result

  (* Cassels-Tate skew-symmetric pairing matrix (`EllDescent.cassels_tate_result`). *)
  type cassels_tate_result = EllDescent.cassels_tate_result

  (* Result of 8-descent (`EllDescent.eight_descent_result`). *)
  type eight_descent_result = EllDescent.eight_descent_result

  (* Result of Mordell-Weil saturation (`EllDescent.saturation_result`). *)
  type saturation_result = EllDescent.saturation_result

  (* Result of integral or `S`-integral point enumeration (`EllDescent.integral_points_result`). *)
  type integral_points_result = EllDescent.integral_points_result

  (* ---- Curves over `Q`: models, reduction, torsion, isogenies, and Frobenius ---- *)

  (* `EllipticCurveQ spec` initializes an elliptic curve over `Q` from `{model, prec}`. *)
  val EllipticCurveQ : {model : Rational.t Ell.weierstrass, prec : int} -> curve_q

  (* `EllipticCurveFromEquation (cubicCoeffs, basePointOpt)` converts a genus-1 equation to Weierstrass form. *)
  val EllipticCurveFromEquation : Rational.t vector * (Rational.t * Rational.t) option -> Rational.t Ell.weierstrass

  (* `WeierstrassModel e` returns the Weierstrass coefficients of `e / Q`. *)
  val WeierstrassModel : curve_q -> Rational.t Ell.weierstrass

  (* `Ordinate (e, x)` returns all rational `y` with `(x, y)` on `e`. *)
  val Ordinate : curve_q * Rational.t -> Rational.t list

  (* `LocalInformation (e, p)` runs Tate's algorithm at prime `p`. *)
  val LocalInformation : curve_q * IntInf.int -> local_red

  (* `ConductorInformation e` computes conductor, minimal transform, and Tamagawa numbers. *)
  val ConductorInformation : curve_q -> global_red

  (* `MinimalModel e` returns `(minCurve, change)` for the global minimal model of `e / Q`. *)
  val MinimalModel : curve_q -> curve_q * Rational.t Ell.change

  (* `MinimalDiscriminant e` returns the minimal discriminant `Delta_min` of `e / Q`. *)
  val MinimalDiscriminant : curve_q -> IntInf.int

  (* `IntegralModel e` returns `(intCurve, change)` with integer coefficients. *)
  val IntegralModel : curve_q -> curve_q * Rational.t Ell.change

  (* `MinimalTwist e` returns the discriminant of the quadratic twist of minimal conductor. *)
  val MinimalTwist : curve_q -> IntInf.int

  (* `TamagawaNumber (e, pOpt)` returns local `c_p` (`SOME p`) or global product (`NONE`). *)
  val TamagawaNumber : curve_q * IntInf.int option -> IntInf.int

  (* `RootNumber (e, pOpt)` returns local (`SOME p`) or global (`NONE`) root number in `{~1, 1}`. *)
  val RootNumber : curve_q * IntInf.int option -> int

  (* `QuadraticTwist (e, disc)` returns the quadratic twist of `e` by discriminant `disc`. *)
  val QuadraticTwist : curve_q * IntInf.int -> curve_q

  (* `TorsionSubgroup e` computes the rational torsion subgroup `E(Q)_tors`. *)
  val TorsionSubgroup : curve_q -> {group : AbelianGroup.t, gens : Rational.t Ell.point list}

  (* `PointOrder (e, p)` returns `SOME m` if `p` has finite order `m`, else `NONE`. *)
  val PointOrder : curve_q * Rational.t Ell.point -> int option

  (* `IsDivisible (e, p, n)` returns `SOME q` with `[n]q = p` over `Q`, else `NONE`. *)
  val IsDivisible : curve_q * Rational.t Ell.point * int -> Rational.t Ell.point option

  (* `NonSingularMultiple (e, p, prime)` returns minimal `m >= 1` so `[m]p` is nonsingular mod `prime`. *)
  val NonSingularMultiple : curve_q * Rational.t Ell.point * IntInf.int -> int

  (* `IsIsomorphic (e1, e2)` returns `(true, SOME ch)` if `e1 ~= e2` over `Q`, else `(false, NONE)`. *)
  val IsIsomorphic : curve_q * curve_q -> bool * Rational.t Ell.change option

  (* `HasComplexMultiplication e` returns `(true, SOME D)` if `e` has CM by `D < 0`, else `(false, NONE)`. *)
  val HasComplexMultiplication : curve_q -> bool * IntInf.int option

  (* `IsogenyClass e` computes the `Q`-isogeny class and degree matrix of `e`. *)
  val IsogenyClass : curve_q -> {curves : curve_q list, degrees : IntMat.t}

  (* `IsogenyTree e` computes the `Q`-isogeny graph/tree of `e`. *)
  val IsogenyTree : curve_q -> {curves : curve_q list, edges : (int * int * int) list}

  (* `TraceOfFrobenius (e, p)` computes `a_p` of `e / Q` at prime `p`. *)
  val TraceOfFrobenius : curve_q * IntInf.int -> IntInf.int

  (* `LSeriesCoefficient (e, n)` computes the `n`-th L-series coefficient `a_n`. *)
  val LSeriesCoefficient : curve_q * IntInf.int -> IntInf.int

  (* `LSeriesCoefficients (e, maxN)` computes `[a_1, ..., a_maxN]`. *)
  val LSeriesCoefficients : curve_q * int -> IntInf.int vector

  (* ---- Formal group, heights, BSD, Heegner points, and p-adic invariants ---- *)

  (* `ModularParametrization (e, n)` computes `(X(q), Y(q))` to precision `n`. *)
  val ModularParametrization : curve_q * int -> Rational.t PowerSeries.ser * Rational.t PowerSeries.ser

  (* `FormalDifferential (e, n)` computes `omega / dt` to precision `n`. *)
  val FormalDifferential : curve_q * int -> Rational.t PowerSeries.ser

  (* `FormalLog (e, n)` computes the formal group logarithm to precision `n`. *)
  val FormalLog : curve_q * int -> Rational.t PowerSeries.ser

  (* `FormalExp (e, n)` computes the formal group exponential to precision `n`. *)
  val FormalExp : curve_q * int -> Rational.t PowerSeries.ser

  (* `FormalW (e, n)` computes `w(t) = -1/y` to order `n`. *)
  val FormalW : curve_q * int -> Rational.t PowerSeries.ser

  (* `FormalPoint (e, n)` computes `(x(t), y(t))` in formal parameter `t` to order `n`. *)
  val FormalPoint : curve_q * int -> Rational.t PowerSeries.ser * Rational.t PowerSeries.ser

  (* `Height prec (e, pt)` computes the canonical Neron-Tate height of `pt`. *)
  val Height : int -> curve_q * Rational.t Ell.point -> RealBall.t

  (* `HeightPairing prec (e, p, q)` computes the Neron-Tate bilinear pairing `<p, q>`. *)
  val HeightPairing : int -> curve_q * Rational.t Ell.point * Rational.t Ell.point -> RealBall.t

  (* `HeightPairingMatrix prec (e, pts)` computes the Neron-Tate height regulator matrix. *)
  val HeightPairingMatrix : int -> curve_q * Rational.t Ell.point list -> BallLinAlg.real_mat

  (* `LSeriesSpec e` constructs the `LSeries.spec` of `L(E, s)`. *)
  val LSeriesSpec : curve_q -> LSeries.spec

  (* `LValueAtOne prec (e, derivOrder)` evaluates `L^(derivOrder)(E, 1)`. *)
  val LValueAtOne : int -> curve_q * int -> RealBall.t BallAnalysis.approx

  (* `AnalyticRank prec (e, epsOpt)` computes analytic rank and leading derivative at `s = 1`. *)
  val AnalyticRank : int -> curve_q * RealBall.t option -> {rank : int, leadingDeriv : RealBall.t} BallAnalysis.approx

  (* `BSDConstant prec e` computes the BSD constant `Omega * prod c_p / |E(Q)_tors|^2`. *)
  val BSDConstant : int -> curve_q -> RealBall.t

  (* `ModularDegree prec e` computes the modular degree and real error indicator. *)
  val ModularDegree : int -> curve_q -> IntInf.int * RealBall.t

  (* `ManinConstant e` computes the Manin constant `c_E`. *)
  val ManinConstant : curve_q -> IntInf.int

  (* `HeegnerPoint (prec, e)` computes a non-torsion Heegner point on analytic-rank-1 `e`, or `NONE`. *)
  val HeegnerPoint : int * curve_q -> Rational.t Ell.point option

  (* `HeegnerPointDirect prec e` computes a Heegner point directly via `Ell.heegner`. *)
  val HeegnerPointDirect : int -> curve_q -> Rational.t Ell.point

  (* `HeegnerDiscriminant (e, discBound)` finds a suitable Heegner discriminant `D < 0`. *)
  val HeegnerDiscriminant : curve_q * IntInf.int option -> IntInf.int

  (* `RankInit e` initializes 2-descent context for `e / Q`. *)
  val RankInit : curve_q -> rank_ctx

  (* `MordellWeilRank (ctx, effort, knownPts)` bounds/proves Mordell-Weil rank via 2-descent. *)
  val MordellWeilRank : rank_ctx * int * Rational.t Ell.point list -> rank_result

  (* `TwoCoverPoint (e, quartic)` searches for a rational point on a 2-cover quartic. *)
  val TwoCoverPoint : curve_q * IntPoly.t -> Rational.t Ell.point option

  (* `Generators (hookOpt, e)` computes Mordell-Weil generators of `e / Q`. *)
  val Generators : ell_hook option * curve_q -> Rational.t Ell.point list * RealBall.t

  (* `RationalPoints (e, heightBound)` searches rational points of naive `x`-height `<= heightBound`. *)
  val RationalPoints : curve_q * IntInf.int -> Rational.t Ell.point list

  (* `PadicFrobenius (e, p, prec)` computes Monsky-Washnitzer Frobenius matrix on `H^1_dR(E / Q_p)`. *)
  val PadicFrobenius : curve_q * IntInf.int * int -> Padic.t vector vector

  (* `PadicS2 (e, p, prec)` computes the `p`-adic slope parameter `s_2`. *)
  val PadicS2 : curve_q * IntInf.int * int -> Padic.t

  (* `PadicLog (e, p, prec, pt)` computes the `p`-adic formal group logarithm of `pt`. *)
  val PadicLog : curve_q * IntInf.int * int * Rational.t Ell.point -> Padic.t

  (* `PadicHeight (e, p, prec, pt)` computes the Mazur-Tate `p`-adic height of `pt`. *)
  val PadicHeight : curve_q * IntInf.int * int * Rational.t Ell.point -> Padic.t

  (* `PadicHeightMatrix (e, p, prec, pts)` computes the `p`-adic height pairing matrix. *)
  val PadicHeightMatrix : curve_q * IntInf.int * int * Rational.t Ell.point list -> Padic.t vector vector

  (* `PadicRegulator (e, p, prec, pts)` computes the `p`-adic regulator determinant. *)
  val PadicRegulator : curve_q * IntInf.int * int * Rational.t Ell.point list -> Padic.t

  (* ---- Higher descents (2/3/4/8), Cassels-Tate, saturation, S-integral points, and Cremona DB ---- *)

  (* `EvalBinaryQuartic (q, x, z)` evaluates homogeneous binary quartic `q` at `(x, z)`. *)
  val EvalBinaryQuartic : binary_quartic * Rational.t * Rational.t -> Rational.t

  (* `EvalTernaryCubic (c, x, y, z)` evaluates homogeneous ternary cubic `c` at `(x, y, z)`. *)
  val EvalTernaryCubic : ternary_cubic * Rational.t * Rational.t * Rational.t -> Rational.t

  (* `IsLocallySolvableQuartic q` decides local solubility of `y^2 = q(x, z)` everywhere. *)
  val IsLocallySolvableQuartic : binary_quartic -> bool

  (* `TwoIsogenyDescent e` runs 2-isogeny descent on `e / Q` when `E(Q)[2] <> 0`. *)
  val TwoIsogenyDescent : curve_q -> two_isogeny_result option

  (* `TwoDescent e` performs general 2-descent on `e / Q`. *)
  val TwoDescent : curve_q -> two_descent_result

  (* `ThreeDescent e` performs 3-isogeny / 3-descent on `e / Q`. *)
  val ThreeDescent : curve_q -> three_descent_result

  (* `FourDescent e` lifts locally soluble 2-coverings to quadric intersections in `P^3`. *)
  val FourDescent : curve_q -> four_descent_result

  (* `CasselsTatePairing (e, d1, d2)` evaluates `<d1, d2>_CT` in `{~1, 1}` on two 2-Selmer classes. *)
  val CasselsTatePairing : curve_q * IntInf.int * IntInf.int -> int

  (* `CasselsTateMatrix e` computes the full Cassels-Tate pairing matrix on 2-Selmer generators. *)
  val CasselsTateMatrix : curve_q -> cassels_tate_result

  (* `EightDescent (bdg, e)` refines the rank and `Sha[4]` bound via 8-descent within `bdg`. *)
  val EightDescent : MathBudget.t * curve_q -> (eight_descent_result, int) MathError.decision

  (* `Saturation (e, pts, maxPrime)` saturates independent points `pts` in `E(Q)` up to `maxPrime`. *)
  val Saturation : curve_q * Rational.t Ell.point list * int -> saturation_result

  (* `IntegralPoints (bdg, e, gensOpt)` enumerates all integral points on `e / Q` within `bdg`. *)
  val IntegralPoints :
      MathBudget.t * curve_q * Rational.t Ell.point list option
      -> (integral_points_result, Rational.t Ell.point list) MathError.decision

  (* `SIntegralPoints (bdg, e, primesS, gensOpt)` enumerates `S`-integral points supported on `primesS`. *)
  val SIntegralPoints :
      MathBudget.t * curve_q * IntInf.int list * Rational.t Ell.point list option
      -> (integral_points_result, Rational.t Ell.point list) MathError.decision

  (* `LookupCurve (hookOpt, label)` looks up a curve by Cremona/LMFDB label. *)
  val LookupCurve : lmfdb_hook option * string -> lmfdb_entry option

  (* `ParseCremonaLabel label` parses a Cremona label into `{conductor, isoClass, curveNum}`. *)
  val ParseCremonaLabel : string -> {conductor : int, isoClass : int, curveNum : int}

  (* `FormatCremonaLabel parts` formats `{conductor, isoClass, curveNum}` as a Cremona label. *)
  val FormatCremonaLabel : {conductor : int, isoClass : int, curveNum : int} -> string

  (* `CremonaReference (hookOpt, e)` identifies `e / Q` in the Cremona database. *)
  val CremonaReference : ell_hook option * curve_q -> (db_entry * Rational.t Ell.change) option

  (* `SearchByName (hookOpt, pattern)` searches Cremona entries matching `pattern`. *)
  val SearchByName : ell_hook option * string -> db_entry list

  (* `SearchByConductor (hookOpt, conductor)` lists Cremona entries of given conductor. *)
  val SearchByConductor : ell_hook option * int -> db_entry list

  (* `ForEllipticCurves (hookOpt, lo, hi, optimalOnly)` streams Cremona curves with conductor in `[lo, hi]`. *)
  val ForEllipticCurves : ell_hook option * int * int * bool -> db_entry MathIter.stream

  (* ---- Elliptic curves over number fields `K` ---- *)

  (* `EllipticCurveNf (k, w)` initializes an elliptic curve over number field `k`. *)
  val EllipticCurveNf : Nf.t * Nf.elt Ell.weierstrass -> curve_nf

  (* `TorsionSubgroupNf e` computes the torsion subgroup `E(K)_tors` over number field `K`. *)
  val TorsionSubgroupNf : curve_nf -> {group : AbelianGroup.t, gens : Nf.elt Ell.point list}

  (* `LocalInformationNf (e, pr)` runs Tate's algorithm at prime ideal `pr` of `O_K`. *)
  val LocalInformationNf : curve_nf * Nf.prime_ideal -> {condExp : int, kodairaCode : string, tamagawa : int}

  (* `GlobalReductionNf (b, e)` computes conductor ideal and Tamagawa product over `Bnf.t`. *)
  val GlobalReductionNf : Bnf.t * curve_nf -> {conductor : Ideal.t, tamagawaProd : IntInf.int}
end

(* Magma V2.30 Elliptic Curves over Function Fields compatibility facade (`H134`).

   Area: Mathematics

   Equivalents: Magma V2.30 `H134` (`EllipticCurve`, `LocalInformation`,
   `BadPlaces`, `Conductor`, `KodairaSymbol`, `TamagawaNumber`, `MinimalModel`,
   `GeometricEulerCharacteristic`, `TorsionSubgroup`, `Height`,
   `HeightPairing`, `TwoSelmerGroup`, `LFunction`, `AnalyticRank`). *)
signature MAGMA_CRV_ELL_FUN =
sig
  (* Elliptic curve over univariate rational function field `K(t)` (`'a EllFun.curve`, refined via `where type`). *)
  type 'a curve

  (* Elliptic curve over algebraic function field `F / K(x)` (`'a EllFun.alg_curve`, refined via `where type`). *)
  type 'a alg_curve

  (* Kodaira fiber type classification (`EllFun.kodaira`). *)
  type kodaira = EllFun.kodaira

  (* Reduction type summary (`EllFun.reduction_type`). *)
  type reduction_type = EllFun.reduction_type

  (* Place of rational function field `K(t)` (`'a EllFun.place`). *)
  type 'a place = 'a EllFun.place

  (* Local Tate reduction data over `K(t)` (`'a EllFun.local_info`). *)
  type 'a local_info = 'a EllFun.local_info

  (* Conductor divisor over `K(t)` (`'a EllFun.conductor_divisor`). *)
  type 'a conductor_divisor = 'a EllFun.conductor_divisor

  (* Torsion subgroup data over `K(t)` (`'a EllFun.torsion_info`). *)
  type 'a torsion_info = 'a EllFun.torsion_info

  (* Result of 2-Selmer / Shioda-Tate rank bounding (`EllFun.selmer_bound`). *)
  type selmer_bound = EllFun.selmer_bound

  (* Exact `L`-function polynomial over `F_q(t)` (`EllFun.l_function`). *)
  type l_function = EllFun.l_function

  (* Local Tate reduction data over algebraic function field `F` (`'a EllFun.alg_local_info`). *)
  type 'a alg_local_info = 'a EllFun.alg_local_info

  (* `EllipticCurveQ (qt, w)` creates an elliptic curve over `Q(t)`. *)
  val EllipticCurveQ : Rational.t RatFunField.uni_field * Rational.t RatFunField.uni_elt Ell.weierstrass -> Rational.t curve

  (* `EllipticCurveFF (ff, kt, w)` creates an elliptic curve over `F_q(t)`. *)
  val EllipticCurveFF :
      FiniteField.field * FiniteField.elt RatFunField.uni_field
      * FiniteField.elt RatFunField.uni_elt Ell.weierstrass
      -> FiniteField.elt curve

  (* `BaseField e` returns the underlying rational function field `K(t)`. *)
  val BaseField : 'a curve -> 'a RatFunField.uni_field

  (* `WeierstrassModel e` returns the Weierstrass coefficients of `e`. *)
  val WeierstrassModel : 'a curve -> 'a RatFunField.uni_elt Ell.weierstrass

  (* `Discriminant e` returns the Weierstrass discriminant in `K(t)`. *)
  val Discriminant : 'a curve -> 'a RatFunField.uni_elt

  (* `jInvariant e` returns the `j`-invariant in `K(t)`. *)
  val jInvariant : 'a curve -> 'a RatFunField.uni_elt

  (* `IsIsotrivial e` tests whether `jInvariant e` lies in the constant field `K`. *)
  val IsIsotrivial : 'a curve -> bool

  (* `IsConstantCurve e` tests whether `e` is isomorphic to a constant curve over `K`. *)
  val IsConstantCurve : 'a curve -> bool

  (* `IsOnCurve (e, pt)` tests whether `pt` lies on `e`. *)
  val IsOnCurve : 'a curve * 'a RatFunField.uni_elt Ell.point -> bool

  (* `PointEqual (e, p, q)` tests exact point equality on `e`. *)
  val PointEqual : 'a curve * 'a RatFunField.uni_elt Ell.point * 'a RatFunField.uni_elt Ell.point -> bool

  (* `Add (e, p, q)` computes `p + q` in `E(K(t))`. *)
  val Add : 'a curve * 'a RatFunField.uni_elt Ell.point * 'a RatFunField.uni_elt Ell.point -> 'a RatFunField.uni_elt Ell.point

  (* `Neg (e, p)` computes `-p` in `E(K(t))`. *)
  val Neg : 'a curve * 'a RatFunField.uni_elt Ell.point -> 'a RatFunField.uni_elt Ell.point

  (* `Sub (e, p, q)` computes `p - q` in `E(K(t))`. *)
  val Sub : 'a curve * 'a RatFunField.uni_elt Ell.point * 'a RatFunField.uni_elt Ell.point -> 'a RatFunField.uni_elt Ell.point

  (* `ScalarMul (e, p, n)` computes `[n]p` in `E(K(t))`. *)
  val ScalarMul : 'a curve * 'a RatFunField.uni_elt Ell.point * IntInf.int -> 'a RatFunField.uni_elt Ell.point

  (* `ChangeCurve (e, ch)` applies coordinate change `ch` to `e`. *)
  val ChangeCurve : 'a curve * 'a RatFunField.uni_elt Ell.change -> 'a curve

  (* `ChangePoint (e, pt, ch)` transforms point `pt` under `ch`. *)
  val ChangePoint : 'a curve * 'a RatFunField.uni_elt Ell.point * 'a RatFunField.uni_elt Ell.change -> 'a RatFunField.uni_elt Ell.point

  (* `KodairaToString k` formats Kodaira symbol `k` as ASCII text. *)
  val KodairaToString : kodaira -> string

  (* `PlaceDegree v` returns the degree of place `v` over `K`. *)
  val PlaceDegree : 'a place -> int

  (* `LocalInformation (e, v)` runs Tate's algorithm at place `v`. *)
  val LocalInformation : 'a curve * 'a place -> 'a local_info

  (* `BadPlaces e` returns all places of bad minimal reduction of `e`. *)
  val BadPlaces : 'a curve -> 'a place list

  (* `Conductor e` computes the conductor divisor and degree of `e`. *)
  val Conductor : 'a curve -> 'a conductor_divisor

  (* `KodairaSymbol (e, v)` returns the Kodaira symbol at place `v`. *)
  val KodairaSymbol : 'a curve * 'a place -> kodaira

  (* `TamagawaNumber (e, v)` returns the local Tamagawa number `c_v`. *)
  val TamagawaNumber : 'a curve * 'a place -> int

  (* `MinimalModel e` computes a minimal model over `K(t)` and coordinate change. *)
  val MinimalModel : 'a curve -> 'a curve * 'a RatFunField.uni_elt Ell.change

  (* `GeometricEulerCharacteristic e` computes the geometric Euler characteristic `chi(S)`. *)
  val GeometricEulerCharacteristic : 'a curve -> int

  (* `TorsionSubgroup e` computes the exact torsion subgroup `E(K(t))_tors`. *)
  val TorsionSubgroup : 'a curve -> 'a torsion_info

  (* `Height (e, pt)` computes the exact rational Shioda Neron-Tate height `<pt, pt>`. *)
  val Height : 'a curve * 'a RatFunField.uni_elt Ell.point -> Rational.t

  (* `HeightPairing (e, p, q)` computes the exact rational height pairing `<p, q>`. *)
  val HeightPairing : 'a curve * 'a RatFunField.uni_elt Ell.point * 'a RatFunField.uni_elt Ell.point -> Rational.t

  (* `TwoSelmerGroup e` computes 2-Selmer and Shioda-Tate rank bounds for `e`. *)
  val TwoSelmerGroup : 'a curve -> selmer_bound

  (* `LFunction e` computes the exact polynomial `L(E / F_q(t), T)` and invariants. *)
  val LFunction : FiniteField.elt curve -> l_function

  (* `EllipticCurveAlgFun (f, w)` creates an elliptic curve over algebraic function field `f`. *)
  val EllipticCurveAlgFun : 'a AlgFunField.field * 'a AlgFunField.elt Ell.weierstrass -> 'a alg_curve

  (* `AlgModel e` returns the Weierstrass model of `e / F`. *)
  val AlgModel : 'a alg_curve -> 'a AlgFunField.elt Ell.weierstrass

  (* `AlgAdd (e, p, q)` computes `p + q` on `e / F`. *)
  val AlgAdd : 'a alg_curve * 'a AlgFunField.elt Ell.point * 'a AlgFunField.elt Ell.point -> 'a AlgFunField.elt Ell.point

  (* `AlgLocalInformation (e, pl)` runs Tate's algorithm at place `pl` of `F`. *)
  val AlgLocalInformation : 'a alg_curve * 'a Places.place -> 'a alg_local_info

  (* `AlgConductor e` computes the conductor divisor of `e / F`. *)
  val AlgConductor : 'a alg_curve -> 'a Divisor.divisor
end

(* Magma V2.30 Models of Genus One Curves compatibility facade (`H135`).

   Area: Mathematics

   Equivalents: Magma V2.30 `H135` (`GenusOneModel`, `cInvariants`,
   `Discriminant`, `Hessian`, `Jacobian`, `IsEquivalent`, `Minimise`,
   `Reduce`, `nCovering`, `Equations`). *)
signature MAGMA_CRV_G1 =
sig
  (* Degree-2 binary quartic model (`'a Genus1Model.deg2`). *)
  type 'a deg2 = 'a Genus1Model.deg2

  (* Degree-3 ternary cubic model (`'a Genus1Model.deg3`). *)
  type 'a deg3 = 'a Genus1Model.deg3

  (* Degree-4 quadric intersection model (`'a Genus1Model.deg4`). *)
  type 'a deg4 = 'a Genus1Model.deg4

  (* Degree-5 `5x5` skew-symmetric Pfaffian model (`'a Genus1Model.deg5`). *)
  type 'a deg5 = 'a Genus1Model.deg5

  (* Unified genus-one model of degree `2, 3, 4,` or `5` (`'a Genus1Model.model`). *)
  type 'a model = 'a Genus1Model.model

  (* Classical invariants `{c4, c6, disc, j}` (`'a Genus1Model.invariants`). *)
  type 'a invariants = 'a Genus1Model.invariants

  (* Transformation acting on a genus-one model (`'a Genus1Model.transform`). *)
  type 'a transform = 'a Genus1Model.transform

  (* Minimization or reduction outcome over `Q` (`Genus1Model.red_result`). *)
  type red_result = Genus1Model.red_result

  (* `Degree m` returns the model degree `n` in `{2, 3, 4, 5}`. *)
  val Degree : 'a model -> int

  (* `GenusOneModelDeg2 (a, b, c, d, e)` constructs a degree-2 binary quartic model. *)
  val GenusOneModelDeg2 : 'a * 'a * 'a * 'a * 'a -> 'a model

  (* `GenusOneModelDeg3 coeffs` constructs a degree-3 ternary cubic model. *)
  val GenusOneModelDeg3 : 'a deg3 -> 'a model

  (* `GenusOneModelDeg4 ctx (m1, m2)` constructs a validated degree-4 quadric-intersection model. *)
  val GenusOneModelDeg4 : 'a RingCtx.field_ctx -> 'a MatCtx.mat * 'a MatCtx.mat -> 'a model

  (* `GenusOneModelDeg5 ctx mats` constructs a validated degree-5 Pfaffian model. *)
  val GenusOneModelDeg5 : 'a RingCtx.field_ctx -> 'a MatCtx.mat vector -> 'a model

  (* `GenusOneModelFromEllipticCurve ctx (n, w)` constructs the trivial degree-`n` model of `w`. *)
  val GenusOneModelFromEllipticCurve : 'a RingCtx.field_ctx -> int * 'a Ell.weierstrass -> 'a model

  (* `PencilQuartic ctx d4` returns the degree-2 pencil quartic of a degree-4 model. *)
  val PencilQuartic : 'a RingCtx.field_ctx -> 'a deg4 -> 'a deg2

  (* `Equations ctx d5` returns the five `5x5` symmetric Pfaffian quadric matrices of `d5`. *)
  val Equations : 'a RingCtx.field_ctx -> 'a deg5 -> 'a MatCtx.mat vector

  (* `Deg2InvariantsIJ ctx d2` returns classical binary quartic invariants `{i, j, disc}`. *)
  val Deg2InvariantsIJ : 'a RingCtx.field_ctx -> 'a deg2 -> {i : 'a, j : 'a, disc : 'a}

  (* `cInvariants ctx m` returns Fisher's exact invariants `{c4, c6, disc, j}`. *)
  val cInvariants : 'a RingCtx.field_ctx -> 'a model -> 'a invariants

  (* `cInvariantsQ m` computes Fisher's exact invariants over `Q` (including degree 5). *)
  val cInvariantsQ : Rational.t model -> Rational.t invariants

  (* `cInvariantsFF (ff, m)` computes Fisher's exact invariants over finite field `ff`. *)
  val cInvariantsFF : FiniteField.field * FiniteField.elt model -> FiniteField.elt invariants

  (* `Hessian ctx m` computes the covariant Hessian model of `m`. *)
  val Hessian : 'a RingCtx.field_ctx -> 'a model -> 'a model

  (* `Jacobian ctx m` returns the Jacobian elliptic curve of smooth model `m`. *)
  val Jacobian : 'a RingCtx.field_ctx -> 'a model -> 'a Ell.weierstrass

  (* `JacobianQ m` returns the initialized `Ell.curve_q` Jacobian of rational model `m`. *)
  val JacobianQ : Rational.t model -> Ell.curve_q

  (* `ApplyTransform ctx (tr, m)` applies transformation `tr` to model `m`. *)
  val ApplyTransform : 'a RingCtx.field_ctx -> 'a transform * 'a model -> 'a model

  (* `IsEquivalent ctx (m1, m2)` tests invariant equivalence of two genus-one models. *)
  val IsEquivalent : 'a RingCtx.field_ctx -> 'a model * 'a model -> bool

  (* `nCovering ctx (m, pt)` evaluates the degree-`n^2` covering map `C -> E` at `pt`. *)
  val nCovering : 'a RingCtx.field_ctx -> 'a model * 'a vector -> 'a Ell.point

  (* `Minimise m` performs Cremona-Fisher-Stoll prime-by-prime minimization over `Q`. *)
  val Minimise : Rational.t model -> red_result

  (* `Reduce m` performs Cremona-Stoll `SL_n(Z)` covariant LLL reduction over `Q`. *)
  val Reduce : Rational.t model -> red_result

  (* `MinimiseAndReduce m` runs `Minimise` followed by `Reduce` over `Q`. *)
  val MinimiseAndReduce : Rational.t model -> red_result
end

(* Magma V2.30 Plane Quartics (Genus 3 Curves) compatibility facade (`H136`).

   Area: Mathematics

   Equivalents: Magma V2.30 `H136` (`DixmierOhnoInvariants`,
   `DixmierOhnoInvariantsEqual`, `PlaneQuarticFromDixmierOhnoInvariants`,
   `Bitangents`, `AutomorphismGroup`, `Twists`, `Discriminant`, `IsNonsingular`). *)
signature MAGMA_CRV_G3 =
sig
  (* Ternary quartic in canonical 15-monomial order (`'a PlaneQuartic.quartic`). *)
  type 'a quartic = 'a PlaneQuartic.quartic

  (* Projective line `u*x + v*y + w*z = 0` (`'a PlaneQuartic.line`). *)
  type 'a line = 'a PlaneQuartic.line

  (* Full 13-tuple of Dixmier-Ohno invariants (`'a PlaneQuartic.dixmier_ohno`). *)
  type 'a dixmier_ohno = 'a PlaneQuartic.dixmier_ohno

  (* Projective automorphism group `Aut_K(C)` (`'a PlaneQuartic.auto_group`). *)
  type 'a auto_group = 'a PlaneQuartic.auto_group

  (* `PlaneQuartic cs` validates a length-15 coefficient vector in canonical monomial order. *)
  val PlaneQuartic : 'a vector -> 'a quartic

  (* `PlaneQuarticFromTerms ctx terms` builds a ternary quartic from `((a, b, c), coeff)` terms. *)
  val PlaneQuarticFromTerms : 'a RingCtx.field_ctx -> ((int * int * int) * 'a) list -> 'a quartic

  (* `ToMPoly ctx q` converts ternary quartic `q` to a sparse `MPoly.mpoly`. *)
  val ToMPoly : 'a RingCtx.field_ctx -> 'a quartic -> 'a MPoly.mpoly

  (* `FromMPoly ctx p` extracts a ternary quartic from homogeneous degree-4 `MPoly.mpoly`. *)
  val FromMPoly : 'a RingCtx.field_ctx -> 'a MPoly.mpoly -> 'a quartic

  (* `KleinQuartic ctx` returns the Klein quartic `x^3*y + y^3*z + z^3*x`. *)
  val KleinQuartic : 'a RingCtx.field_ctx -> 'a quartic

  (* `FermatQuartic ctx` returns the Fermat quartic `x^4 + y^4 + z^4`. *)
  val FermatQuartic : 'a RingCtx.field_ctx -> 'a quartic

  (* `Eval ctx (q, pt)` evaluates `q(x, y, z)` over `ctx`. *)
  val Eval : 'a RingCtx.field_ctx -> 'a quartic * ('a * 'a * 'a) -> 'a

  (* `Transform ctx (q, g)` pulls back quartic `q` by `3x3` matrix `g`. *)
  val Transform : 'a RingCtx.field_ctx -> 'a quartic * 'a MatCtx.mat -> 'a quartic

  (* `Discriminant ctx q` computes the exact degree-27 Macaulay discriminant of `q`. *)
  val Discriminant : 'a RingCtx.field_ctx -> 'a quartic -> 'a

  (* `DiscriminantQ q` computes the exact rational discriminant of `q`. *)
  val DiscriminantQ : Rational.t quartic -> Rational.t

  (* `IsNonsingular ctx q` tests whether `q = 0` is a smooth plane quartic. *)
  val IsNonsingular : 'a RingCtx.field_ctx -> 'a quartic -> bool

  (* `DixmierOhnoInvariants ctx q` computes all 13 Dixmier-Ohno invariants over `ctx`. *)
  val DixmierOhnoInvariants : 'a RingCtx.field_ctx -> 'a quartic -> 'a dixmier_ohno

  (* `DixmierOhnoInvariantsQ q` computes all 13 Dixmier-Ohno invariants over `Q`. *)
  val DixmierOhnoInvariantsQ : Rational.t quartic -> Rational.t dixmier_ohno

  (* `DixmierOhnoToList inv` converts `inv` into its canonical 13-element list. *)
  val DixmierOhnoToList : 'a dixmier_ohno -> 'a list

  (* `DixmierOhnoInvariantsEqual ctx (inv1, inv2)` tests weighted projective equality of Dixmier-Ohno invariants. *)
  val DixmierOhnoInvariantsEqual : 'a RingCtx.field_ctx -> 'a dixmier_ohno * 'a dixmier_ohno -> bool

  (* `PlaneQuarticFromDixmierOhnoInvariantsQ inv` reconstructs a smooth plane quartic over `Q` from `inv`. *)
  val PlaneQuarticFromDixmierOhnoInvariantsQ : Rational.t dixmier_ohno -> Rational.t quartic option

  (* `PlaneQuarticFromDixmierOhnoInvariantsFF (ff, inv)` reconstructs a smooth plane quartic over `F_q` from `inv`. *)
  val PlaneQuarticFromDixmierOhnoInvariantsFF : FiniteField.field * FiniteField.elt dixmier_ohno -> FiniteField.elt quartic option

  (* `IsBitangent ctx (q, ln)` tests whether projective line `ln` is a bitangent of `q`. *)
  val IsBitangent : 'a RingCtx.field_ctx -> 'a quartic * 'a line -> bool

  (* `BitangentsFF (ff, q)` computes all `F_q`-rational bitangent lines of `q`. *)
  val BitangentsFF : FiniteField.field * FiniteField.elt quartic -> FiniteField.elt line list

  (* `BitangentsQ q` computes all `Q`-rational bitangent lines of `q`. *)
  val BitangentsQ : Rational.t quartic -> Rational.t line list

  (* `AutomorphismGroupFF (ff, q)` computes `Aut_{F_q}(C) <= PGL_3(F_q)`. *)
  val AutomorphismGroupFF : FiniteField.field * FiniteField.elt quartic -> FiniteField.elt auto_group

  (* `AutomorphismGroupQ q` computes `Aut_Q(C) <= PGL_3(Q)`. *)
  val AutomorphismGroupQ : Rational.t quartic -> Rational.t auto_group

  (* `QuadraticTwist ctx (q, invol, d)` twists `q` by `d` along involution `invol`. *)
  val QuadraticTwist : 'a RingCtx.field_ctx -> 'a quartic * 'a MatCtx.mat * 'a -> 'a quartic

  (* `TwistsFF (ff, q)` enumerates `F_q`-twists of smooth plane quartic `q`. *)
  val TwistsFF : FiniteField.field * FiniteField.elt quartic -> FiniteField.elt quartic list
end
