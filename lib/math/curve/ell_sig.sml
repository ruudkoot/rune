(* Elliptic curves over `Q`, number fields `K`, finite fields `F_q`, and generic
   `FieldCtx` domains: Weierstrass models, group law, torsion, pairings, Velu
   isogenies, Tate local/global reduction, and SEA point counting.

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `ellinit`, `ellfromj`, `ellfromeqn`, `ellchangecurve`,
   `ellchangepoint`, `ellchangepointinv`, `ellchangecompose`,
   `ellchangeinvert`, `ellisoncurve`, `ellordinate`, `elladd`, `ellsub`,
   `ellneg`, `ellmul`, `ellpow`, `elldivpol`, `ellxn`, `ellisdivisible`,
   `ellnonsingularmultiple`, `elltors`, `ellorder`, `elllog`, `ellweilpairing`,
   `elltatepairing`, `ellisogeny`, `ellisogenyapply`, `ellisomat`, `ellisotree`,
   `ellisisom`, `elliscm`, `ellissupersingular`, `ellsupersingularj`,
   `elllocalred`, `ellglobalred`, `ellminimalmodel`, `ellminimaldisc`,
   `ellintegralmodel`, `ellminimaltwist`, `elltamagawa`, `ellrootno`,
   `elltwist`, `ellap`, `ellak`, `ellan`, `ellcard`, `ellsea`, `ellgroup`,
   `ellcharpoly`, `elltrace`, `ellmodulareqn`; SageMath `EllipticCurve`. *)
signature ELL =
sig
  (* ---- Types ---- *)

  (* General Weierstrass coefficients `[a1, a2, a3, a4, a6]` over coefficient type `'a`. *)
  type 'a weierstrass = {a1 : 'a, a2 : 'a, a3 : 'a, a4 : 'a, a6 : 'a}

  (* Affine or projective point on an elliptic curve over `'a`. *)
  datatype 'a point =
      Inf               (* Point at infinity `O`. *)
    | Affine of 'a * 'a (* Affine point `(x, y)` on the curve. *)

  (* Admissible Weierstrass coordinate change `[u, r, s, t]`. *)
  type 'a change = {u : 'a, r : 'a, s : 'a, t : 'a}

  (* Precomputed elliptic curve over `Q` (with invariants `b2..b8`, `c4`, `c6`, `disc`, `j`). *)
  type curve_q

  (* Precomputed elliptic curve over a number field `K`. *)
  type curve_nf

  (* Precomputed elliptic curve over a finite field `F_q`. *)
  type curve_ff

  (* Precomputed elliptic curve over `C`. *)
  type curve_c

  (* Precomputed elliptic curve over `Q_p`. *)
  type curve_padic

  (* Precomputed 2-descent context for `rank`. *)
  type rank_ctx

  (* Result of 2-descent Mordell-Weil rank computation. *)
  type rank_result = {
    lower : int,                        (* Proven lower bound on rank `r`. *)
    upper : int,                        (* Upper bound from 2-Selmer minus 2-torsion. *)
    sha2Rank : int,                     (* 2-rank of Sha, i.e. `upper - lower` when proved. *)
    generators : Rational.t point list, (* Independent non-torsion rational points found. *)
    proven : bool                       (* True when `lower = upper`. *)
  }

  (* Tate local reduction data at a prime `p` (`elllocalred`). *)
  type local_red = {
    condExp : int,             (* Exponent `f_p` of `p` in conductor `N`. *)
    kodairaCode : string,      (* Kodaira fiber type (`I0`, `In`, `II`, `III`, `IV`, `I*n`, `IV*`, `III*`, `II*`). *)
    change : Rational.t change,
    tamagawa : int             (* Local Tamagawa number `c_p`. *)
  }

  (* Global minimal reduction data over `Q` (`ellglobalred`). *)
  type global_red = {
    conductor : IntInf.int,
    change : Rational.t change,
    tamagawaProd : IntInf.int,
    localReds : (IntInf.int * local_red) list
  }

  (* Isogeny map `(numX, denX, numY, denY)` of degree `d`. *)
  type 'a isogeny_map = {
    degree : int,
    target : 'a weierstrass,
    mapX : 'a RatFunc.rfrac,
    mapY : 'a PolyCtx.poly * 'a PolyCtx.poly * 'a PolyCtx.poly * 'a PolyCtx.poly
  }

  (* Pure `seadata` lookup hook mapping prime level `ell` to coefficient rows of `Phi_ell(X, Y)`. *)
  type sea_hook = int -> IntInf.int vector vector option

  (* Decoded `elldata` curve record `(name, [a1, a2, a3, a4, a6], [(x, y), ...])`. *)
  type ell_entry_raw = {
    name : string,
    model : Rational.t list,
    generators : (Rational.t * Rational.t) list
  }

  (* Pure `elldata` lookup hook mapping conductor `N` to Cremona curve records. *)
  type ell_hook = int -> ell_entry_raw list option

  (* ---- Generic curve arithmetic over any `FieldCtx` ---- *)

  (* `invariantsCtx ctx w` computes `(b2, b4, b6, b8, c4, c6, disc, j)` for Weierstrass model `w`.

     Equivalents: PARI/GP `.b2`, `.b4`, `.b6`, `.b8`, `.c4`, `.c6`, `.disc`, `.j`. *)
  val invariantsCtx : 'a RingCtx.field_ctx -> 'a weierstrass -> {
    b2 : 'a, b4 : 'a, b6 : 'a, b8 : 'a, c4 : 'a, c6 : 'a, disc : 'a, j : 'a
  }

  (* `fromJCtx ctx j` constructs a Weierstrass model over `ctx` with j-invariant `j`.

     Equivalents: PARI/GP `ellfromj`. *)
  val fromJCtx : 'a RingCtx.field_ctx -> 'a -> 'a weierstrass

  (* `isOnCurveCtx ctx (w, p)` tests whether point `p` lies on `w`.

     Equivalents: PARI/GP `ellisoncurve`. *)
  val isOnCurveCtx : 'a RingCtx.field_ctx -> 'a weierstrass * 'a point -> bool

  (* `addCtx ctx (w, p, q)` computes `p + q` in the chord-and-tangent group law.

     Equivalents: PARI/GP `elladd`. *)
  val addCtx : 'a RingCtx.field_ctx -> 'a weierstrass * 'a point * 'a point -> 'a point

  (* `negCtx ctx (w, p)` computes `-p`.

     Equivalents: PARI/GP `ellneg`. *)
  val negCtx : 'a RingCtx.field_ctx -> 'a weierstrass * 'a point -> 'a point

  (* `subCtx ctx (w, p, q)` computes `p - q`.

     Equivalents: PARI/GP `ellsub`. *)
  val subCtx : 'a RingCtx.field_ctx -> 'a weierstrass * 'a point * 'a point -> 'a point

  (* `mulCtx ctx (w, p, n)` computes `[n]p` by double-and-add (`n in Z`).

     Equivalents: PARI/GP `ellmul`, `ellpow`. *)
  val mulCtx : 'a RingCtx.field_ctx -> 'a weierstrass * 'a point * IntInf.int -> 'a point

  (* `changeCurveCtx ctx (w, ch)` transforms Weierstrass model `w` by `ch = [u, r, s, t]`.

     Equivalents: PARI/GP `ellchangecurve`. *)
  val changeCurveCtx : 'a RingCtx.field_ctx -> 'a weierstrass * 'a change -> 'a weierstrass

  (* `changePointCtx ctx (p, ch)` transforms point `p` under `ch`.

     Equivalents: PARI/GP `ellchangepoint`. *)
  val changePointCtx : 'a RingCtx.field_ctx -> 'a point * 'a change -> 'a point

  (* `changePointInvCtx ctx (p, ch)` applies the inverse coordinate change to `p`.

     Equivalents: PARI/GP `ellchangepointinv`. *)
  val changePointInvCtx : 'a RingCtx.field_ctx -> 'a point * 'a change -> 'a point

  (* `changeComposeCtx ctx (c1, c2)` composes two coordinate changes.

     Equivalents: PARI/GP `ellchangecompose`. *)
  val changeComposeCtx : 'a RingCtx.field_ctx -> 'a change * 'a change -> 'a change

  (* `changeInvertCtx ctx c` inverts coordinate change `c`.

     Equivalents: PARI/GP `ellchangeinvert`. *)
  val changeInvertCtx : 'a RingCtx.field_ctx -> 'a change -> 'a change

  (* `divPolCtx ctx (w, n)` computes the `n`-th division polynomial `psi_n(x)` over `ctx`.

     Equivalents: PARI/GP `elldivpol`. *)
  val divPolCtx : 'a RingCtx.field_ctx -> 'a weierstrass * int -> 'a PolyCtx.poly

  (* `xnCtx ctx (w, n)` returns `(phi_n(x), psi_n^2(x))` giving the x-coordinate of `[n]P`.

     Equivalents: PARI/GP `ellxn`. *)
  val xnCtx : 'a RingCtx.field_ctx -> 'a weierstrass * int -> 'a PolyCtx.poly * 'a PolyCtx.poly

  (* `isogenyCtx ctx (w, kernelPoly)` computes the Velu isogeny with kernel polynomial `kernelPoly`.

     Equivalents: PARI/GP `ellisogeny`. *)
  val isogenyCtx : 'a RingCtx.field_ctx -> 'a weierstrass * 'a PolyCtx.poly -> 'a isogeny_map

  (* `isogenyApplyCtx ctx (iso, p)` evaluates isogeny `iso` at point `p`.

     Equivalents: PARI/GP `ellisogenyapply`. *)
  val isogenyApplyCtx : 'a RingCtx.field_ctx -> 'a isogeny_map * 'a point -> 'a point

  (* `weilPairingCtx ctx (w, p, q, m)` computes the Weil pairing `e_m(p, q)` for `m`-torsion points `p, q`.

     Equivalents: PARI/GP `ellweilpairing`. *)
  val weilPairingCtx : 'a RingCtx.field_ctx -> 'a weierstrass * 'a point * 'a point * IntInf.int -> 'a

  (* ---- Elliptic curves over `Q` ---- *)

  (* `initQ {model, prec}` initializes an elliptic curve over `Q` (with real/complex periods to `prec` bits).

     Raises: `MathError.Error` with `Singular` if discriminant is zero.

     Equivalents: PARI/GP `ellinit`. *)
  val initQ : {model : Rational.t weierstrass, prec : int} -> curve_q

  (* `fromEqn (cubicCoeffs, basePointOpt)` converts a genus-1 cubic or quartic plane equation to a Weierstrass model.

     Equivalents: PARI/GP `ellfromeqn`. *)
  val fromEqn : Rational.t vector * (Rational.t * Rational.t) option -> Rational.t weierstrass

  (* `modelQ e` returns the Weierstrass coefficients `[a1, a2, a3, a4, a6]`.

     Equivalents: PARI/GP `.a1`, `.a2`, `.a3`, `.a4`, `.a6`. *)
  val modelQ : curve_q -> Rational.t weierstrass

  (* `ordinateQ (e, x)` returns all rational `y` with `(x, y)` on `e`.

     Equivalents: PARI/GP `ellordinate`. *)
  val ordinateQ : curve_q * Rational.t -> Rational.t list

  (* `localRed (e, p)` runs Tate's algorithm at rational prime `p`.

     Equivalents: PARI/GP `elllocalred`. *)
  val localRed : curve_q * IntInf.int -> local_red

  (* `globalRed e` computes the conductor, minimal-model transform, and Tamagawa numbers of `e / Q`.

     Equivalents: PARI/GP `ellglobalred`. *)
  val globalRed : curve_q -> global_red

  (* `minimalModel e` returns `(minCurve, change)` for the global minimal Weierstrass model of `e`.

     Equivalents: PARI/GP `ellminimalmodel`. *)
  val minimalModel : curve_q -> curve_q * Rational.t change

  (* `minimalDisc e` returns the minimal discriminant `Delta_min` of `e / Q`.

     Equivalents: PARI/GP `ellminimaldisc`. *)
  val minimalDisc : curve_q -> IntInf.int

  (* `integralModel e` returns `(intCurve, change)` with integer Weierstrass coefficients.

     Equivalents: PARI/GP `ellintegralmodel`. *)
  val integralModel : curve_q -> curve_q * Rational.t change

  (* `minimalTwist e` returns the fundamental discriminant `D` of the quadratic twist of minimal conductor.

     Equivalents: PARI/GP `ellminimaltwist`. *)
  val minimalTwist : curve_q -> IntInf.int

  (* `tamagawa (e, pOpt)` returns local Tamagawa number `c_p` (`SOME p`) or global product (`NONE`).

     Equivalents: PARI/GP `elltamagawa`. *)
  val tamagawa : curve_q * IntInf.int option -> IntInf.int

  (* `rootNo (e, pOpt)` returns the local (`SOME p`) or global (`NONE`) root number in `{~1, 1}`.

     Equivalents: PARI/GP `ellrootno`. *)
  val rootNo : curve_q * IntInf.int option -> int

  (* `twist (e, disc)` returns the quadratic twist of `e` by discriminant `disc`.

     Equivalents: PARI/GP `elltwist`. *)
  val twist : curve_q * IntInf.int -> curve_q

  (* `torsQ e` computes the rational torsion subgroup `E(Q)_tors` (Mazur's theorem).

     Equivalents: PARI/GP `elltors`. *)
  val torsQ : curve_q -> {group : AbelianGroup.t, gens : Rational.t point list}

  (* `orderQ (e, p)` returns `SOME m` if `p` is a torsion point of order `m`, or `NONE` if infinite order.

     Equivalents: PARI/GP `ellorder`. *)
  val orderQ : curve_q * Rational.t point -> int option

  (* `isDivisible (e, p, n)` returns `SOME q` with `[n]q = p` over `Q`, or `NONE`.

     Equivalents: PARI/GP `ellisdivisible`. *)
  val isDivisible : curve_q * Rational.t point * int -> Rational.t point option

  (* `nonSingularMultiple (e, p, pPrime)` returns the smallest `m >= 1` such that `[m]p` reduces to a nonsingular point mod `pPrime`.

     Equivalents: PARI/GP `ellnonsingularmultiple`. *)
  val nonSingularMultiple : curve_q * Rational.t point * IntInf.int -> int

  (* `isIsomQ (e1, e2)` returns `SOME ch` if `e1 ~= e2` over `Q`, else `NONE`.

     Equivalents: PARI/GP `ellisisom`. *)
  val isIsomQ : curve_q * curve_q -> Rational.t change option

  (* `isCmQ e` returns `SOME D` (CM order discriminant `< 0`) if `e` has complex multiplication, else `NONE`.

     Equivalents: PARI/GP `elliscm`. *)
  val isCmQ : curve_q -> IntInf.int option

  (* `isomatQ e` computes the complete `Q`-isogeny class of `e`, isogeny degree matrix, and maps.

     Equivalents: PARI/GP `ellisomat`. *)
  val isomatQ : curve_q -> {curves : curve_q list, degrees : IntMat.t}

  (* `isotreeQ e` returns the isogeny graph/tree of `e`.

     Equivalents: PARI/GP `ellisotree`. *)
  val isotreeQ : curve_q -> {curves : curve_q list, edges : (int * int * int) list}

  (* ---- Finite fields `F_q`, `ellap`, `ellsea`, Tate pairing ---- *)

  (* `initFf (f, w)` initializes an elliptic curve over finite field `f`.

     Equivalents: PARI/GP `ellinit(E, ffgen)`. *)
  val initFf : FiniteField.field * FiniteField.elt weierstrass -> curve_ff

  (* `cardFf (hookOpt, e)` computes `#E(F_q)` via Baby-Step Giant-Step / Schoof-Elkies-Atkin (consulting `hookOpt` for `seadata` when provided).

     Equivalents: PARI/GP `ellcard`, `ellsea`. *)
  val cardFf : sea_hook option * curve_ff -> IntInf.int

  (* `traceFf (hookOpt, e)` returns the Frobenius trace `a_q = q + 1 - #E(F_q)`.

     Equivalents: PARI/GP `elltrace`. *)
  val traceFf : sea_hook option * curve_ff -> IntInf.int

  (* `charPolyFf (hookOpt, e)` returns the Frobenius characteristic polynomial `x^2 - a_q * x + q`.

     Equivalents: PARI/GP `ellcharpoly`. *)
  val charPolyFf : sea_hook option * curve_ff -> IntPoly.t

  (* `groupFf (hookOpt, e)` computes the finite abelian group structure and generators of `E(F_q)`.

     Equivalents: PARI/GP `ellgroup`. *)
  val groupFf : sea_hook option * curve_ff -> {group : AbelianGroup.t, gens : FiniteField.elt point list}

  (* `logFf (hookOpt, e, p, base, orderOpt)` computes the discrete logarithm `k` with `[k]base = p` in `E(F_q)`.

     Equivalents: PARI/GP `elllog`. *)
  val logFf : sea_hook option * curve_ff * FiniteField.elt point * FiniteField.elt point * IntInf.int option -> IntInf.int option

  (* `tatePairingFf (e, p, q, m)` computes the reduced Tate pairing `t_m(p, q)` in `F_q^*`.

     Equivalents: PARI/GP `elltatepairing`. *)
  val tatePairingFf : curve_ff * FiniteField.elt point * FiniteField.elt point * IntInf.int -> FiniteField.elt

  (* `isSupersingularFf e` tests whether `e / F_q` is supersingular.

     Equivalents: PARI/GP `ellissupersingular`. *)
  val isSupersingularFf : curve_ff -> bool

  (* `supersingularJ p` returns a supersingular j-invariant in `F_{p^2}` for prime `p`.

     Equivalents: PARI/GP `ellsupersingularj`. *)
  val supersingularJ : IntInf.int -> FiniteField.field * FiniteField.elt

  (* `ap (e, p)` computes the Frobenius trace `a_p` of `e / Q` at prime `p`.

     Equivalents: PARI/GP `ellap`. *)
  val ap : curve_q * IntInf.int -> IntInf.int

  (* `ak (e, n)` computes the `n`-th L-series coefficient `a_n` of `e / Q`.

     Equivalents: PARI/GP `ellak`. *)
  val ak : curve_q * IntInf.int -> IntInf.int

  (* `an (e, maxN)` returns `[a_1, ..., a_maxN]` for `e / Q`.

     Equivalents: PARI/GP `ellan`. *)
  val an : curve_q * int -> IntInf.int vector

  (* `modularEqn (hookOpt, level)` returns the classical modular polynomial `Phi_level(x, y)` for SEA.

     Equivalents: PARI/GP `ellmodulareqn`. *)
  val modularEqn : sea_hook option * int -> IntPoly.t vector

  (* ---- Number-field curves `E / K` ---- *)

  (* `initNf (k, w)` initializes an elliptic curve over number field `k`. *)
  val initNf : Nf.t * Nf.elt weierstrass -> curve_nf

  (* `torsNf e` computes the torsion subgroup `E(K)_tors` over number field `K`. *)
  val torsNf : curve_nf -> {group : AbelianGroup.t, gens : Nf.elt point list}

  (* `localRedNf (e, pr)` runs Tate's algorithm at prime ideal `pr` of `O_K`. *)
  val localRedNf : curve_nf * Nf.prime_ideal -> {condExp : int, kodairaCode : string, tamagawa : int}

  (* `globalRedNf (b, e)` computes conductor ideal and global reduction over `Bnf.t`. *)
  val globalRedNf : Bnf.t * curve_nf -> {conductor : Ideal.t, tamagawaProd : IntInf.int}

  (* ---- Complex analytic & formal group ---- *)

  (* `initC prec w` initializes a complex elliptic curve at `prec` bits of precision.

     Equivalents: PARI/GP `ellinit`. *)
  val initC : int -> ComplexBall.t weierstrass -> curve_c

  (* `periods prec e` computes complex lattice periods `{omega1, omega2, area}` with `Im(omega1/omega2) > 0`.

     Equivalents: PARI/GP `ellperiods`. *)
  val periods : int -> curve_c -> {omega1 : ComplexBall.t, omega2 : ComplexBall.t, area : RealBall.t}

  (* `eta prec e` computes the quasi-periods `(eta1, eta2)` satisfying Legendre's relation `omega1 * eta2 - omega2 * eta1 = 2 * pi * i`.

     Equivalents: PARI/GP `elleta`. *)
  val eta : int -> curve_c -> ComplexBall.t * ComplexBall.t

  (* `eisNum prec (e, weight, normalized)` computes the lattice Eisenstein number of even `weight >= 2`; when `normalized` is true, returns `(g2, g3)` for weights `4` and `6`.

     Equivalents: PARI/GP `elleisnum`. *)
  val eisNum : int -> curve_c * int * bool -> ComplexBall.t

  (* `wp prec (e, z)` computes the Weierstrass elliptic functions `(wp(z), wp'(z))`.

     Equivalents: PARI/GP `ellwp`. *)
  val wp : int -> curve_c * ComplexBall.t -> ComplexBall.t * ComplexBall.t

  (* `zeta prec (e, z)` computes the Weierstrass zeta function `zeta(z)`.

     Equivalents: PARI/GP `ellzeta`. *)
  val zeta : int -> curve_c * ComplexBall.t -> ComplexBall.t

  (* `sigma prec (e, z)` computes the Weierstrass sigma function `sigma(z)`.

     Equivalents: PARI/GP `ellsigma`. *)
  val sigma : int -> curve_c * ComplexBall.t -> ComplexBall.t

  (* `ellJ prec tau` computes the modular `j`-invariant `j(tau)` for `Im(tau) > 0`.

     Equivalents: PARI/GP `ellj`. *)
  val ellJ : int -> ComplexBall.t -> ComplexBall.t

  (* `pointToZ prec (e, pt)` maps a point on `e` into the complex torus `C / (Z * omega1 + Z * omega2)`.

     Equivalents: PARI/GP `ellpointtoz`. *)
  val pointToZ : int -> curve_c * ComplexBall.t point -> ComplexBall.t

  (* `zToPoint prec (e, z)` maps a complex torus parameter `z` back to an affine or infinity point on `e`.

     Equivalents: PARI/GP `ellztopoint`. *)
  val zToPoint : int -> curve_c * ComplexBall.t -> ComplexBall.t point

  (* `taniyama (e, n)` computes the modular parametrization power series `(X(q), Y(q))` of `e / Q` to precision `n`.

     Equivalents: PARI/GP `elltaniyama`. *)
  val taniyama : curve_q * int -> Rational.t PowerSeries.ser * Rational.t PowerSeries.ser

  (* `formalDiff (e, n)` computes the invariant differential expansion `omega / dt` at `t = -x/y` to precision `n`.

     Equivalents: PARI/GP `ellformaldifferential`. *)
  val formalDiff : curve_q * int -> Rational.t PowerSeries.ser

  (* `formalLog (e, n)` computes the formal group logarithm series `log_E(t)` to precision `n`.

     Equivalents: PARI/GP `ellformallog`. *)
  val formalLog : curve_q * int -> Rational.t PowerSeries.ser

  (* `formalExp (e, n)` computes the formal group exponential series `exp_E(z)` to precision `n`.

     Equivalents: PARI/GP `ellformalexp`. *)
  val formalExp : curve_q * int -> Rational.t PowerSeries.ser

  (* `formalW (e, n)` computes the formal group series `w(t) = -1/y` to order `n`.

     Equivalents: PARI/GP `ellformalw`. *)
  val formalW : curve_q * int -> Rational.t PowerSeries.ser

  (* `formalPoint (e, n)` computes `(x(t), y(t))` in the formal group parameter `t = -x/y` to order `n`.

     Equivalents: PARI/GP `ellformalpoint`. *)
  val formalPoint : curve_q * int -> Rational.t PowerSeries.ser * Rational.t PowerSeries.ser

  (* ---- Heights, BSD, Heegner points, Mordell-Weil 2-descent, and p-adic invariants ---- *)

  (* `height prec (e, pt)` computes the canonical Neron-Tate height `h^(pt)` of `pt` in `E(Q)`.

     Equivalents: PARI/GP `ellheight`. *)
  val height : int -> curve_q * Rational.t point -> RealBall.t

  (* `bil prec (e, p, q)` computes the Neron-Tate bilinear height pairing `<p, q>`.

     Equivalents: PARI/GP `ellbil`. *)
  val bil : int -> curve_q * Rational.t point * Rational.t point -> RealBall.t

  (* `heightMatrix prec (e, pts)` computes the Neron-Tate regulator height matrix of `pts`.

     Equivalents: PARI/GP `ellheightmatrix`. *)
  val heightMatrix : int -> curve_q * Rational.t point list -> BallLinAlg.real_mat

  (* `lSeriesSpec e` constructs the `LSeries.spec` of `L(E, s)` for `e / Q`.

     Equivalents: PARI/GP `elllseries`. *)
  val lSeriesSpec : curve_q -> LSeries.spec

  (* `l1 prec (e, derivOrder)` evaluates `L^(derivOrder)(E, 1)`.

     Equivalents: PARI/GP `ellL1`. *)
  val l1 : int -> curve_q * int -> RealBall.t BallAnalysis.approx

  (* `analyticRank prec (e, epsOpt)` computes the analytic rank `r` and leading derivative `L^(r)(E, 1)`.

     Equivalents: PARI/GP `ellanalyticrank`. *)
  val analyticRank : int -> curve_q * RealBall.t option -> {rank : int, leadingDeriv : RealBall.t} BallAnalysis.approx

  (* `bsd prec e` computes the BSD constant `Omega * prod c_p / |E(Q)_tors|^2` (predicting `|Sha| * R` when paired with `L^(r)(E, 1) / r!`).

     Equivalents: PARI/GP `ellbsd`. *)
  val bsd : int -> curve_q -> RealBall.t

  (* `modDegree prec e` computes the modular degree `deg(phi_E)` of `e / Q` and its real error indicator.

     Equivalents: PARI/GP `ellmoddegree`. *)
  val modDegree : int -> curve_q -> IntInf.int * RealBall.t

  (* `maninConstant e` computes the Manin constant `c_E` of `e / Q`.

     Equivalents: PARI/GP `ellmaninconstant`. *)
  val maninConstant : curve_q -> IntInf.int

  (* `heegner prec e` computes a non-torsion rational point of analytic-rank-1 curve `e / Q` via Heegner points.

     Equivalents: PARI/GP `ellheegner`. *)
  val heegner : int -> curve_q -> Rational.t point

  (* `heegnerTwist (e, discBound)` finds a suitable Heegner fundamental discriminant `D < 0` for `e`.

     Equivalents: PARI/GP `ellheegnertwist`. *)
  val heegnerTwist : curve_q * IntInf.int option -> IntInf.int

  (* `rankInit e` initializes 2-descent data for `e / Q`.

     Equivalents: PARI/GP `ellrankinit`. *)
  val rankInit : curve_q -> rank_ctx

  (* `rank (ctx, effort, knownPts)` performs 2-descent to bound/prove the Mordell-Weil rank and find independent points.

     Equivalents: PARI/GP `ellrank`. *)
  val rank : rank_ctx * int * Rational.t point list -> rank_result

  (* `twoCover (e, quartic)` computes a rational point on a 2-cover quartic `y^2 = g(x)` if found within effort bound.

     Equivalents: PARI/GP `ell2cover`. *)
  val twoCover : curve_q * IntPoly.t -> Rational.t point option

  (* `generators (hookOpt, e)` computes Mordell-Weil generators of `e / Q` using `hookOpt` (`elldata`) or 2-descent + Heegner + saturation.

     Equivalents: PARI/GP `ellgenerators`. *)
  val generators : ell_hook option * curve_q -> Rational.t point list * RealBall.t

  (* `saturation (e, pts, maxPrime)` saturates independent points `pts` in `E(Q)` at all primes `<= maxPrime`, returning `(gens, index)`.

     Equivalents: PARI/GP `ellsaturation`. *)
  val saturation : curve_q * Rational.t point list * int -> Rational.t point list * IntInf.int

  (* `ratPoints (e, heightBound)` searches for all rational points on `e` of naive `x`-height `<= heightBound`.

     Equivalents: PARI/GP `ellratpoints`. *)
  val ratPoints : curve_q * IntInf.int -> Rational.t point list

  (* `initPadic (f, w, relPrec)` initializes a `p`-adic elliptic curve over `Q_p` with precision `relPrec`.

     Equivalents: PARI/GP `ellinit`. *)
  val initPadic : Padic.field * Padic.t weierstrass * int -> curve_padic

  (* `padicFrobenius (e, p, prec)` computes the Monsky-Washnitzer Frobenius matrix on `H^1_dR(E / Q_p)`.

     Equivalents: PARI/GP `ellpadicfrobenius`. *)
  val padicFrobenius : curve_q * IntInf.int * int -> Padic.t vector vector

  (* `padicS2 (e, p, prec)` computes the `p`-adic slope parameter `s_2` for the canonical `p`-adic height.

     Equivalents: PARI/GP `ellpadics2`. *)
  val padicS2 : curve_q * IntInf.int * int -> Padic.t

  (* `padicLog (e, p, prec, pt)` computes the `p`-adic formal group logarithm of `pt` in `E(Q)`.

     Equivalents: PARI/GP `ellpadiclog`. *)
  val padicLog : curve_q * IntInf.int * int * Rational.t point -> Padic.t

  (* `padicHeight (e, p, prec, pt)` computes the cyclotomic Mazur-Tate `p`-adic canonical height `h_p(pt)`.

     Equivalents: PARI/GP `ellpadicheight`. *)
  val padicHeight : curve_q * IntInf.int * int * Rational.t point -> Padic.t

  (* `padicHeightMatrix (e, p, prec, pts)` computes the `p`-adic height pairing matrix of `pts`.

     Equivalents: PARI/GP `ellpadicheightmatrix`. *)
  val padicHeightMatrix : curve_q * IntInf.int * int * Rational.t point list -> Padic.t vector vector

  (* `padicRegulator (e, p, prec, pts)` computes the `p`-adic regulator determinant of `pts`.

     Equivalents: PARI/GP `ellpadicregulator`. *)
  val padicRegulator : curve_q * IntInf.int * int * Rational.t point list -> Padic.t
end
