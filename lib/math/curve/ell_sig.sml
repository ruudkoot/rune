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

  (* `cardFf (dataCfg, e)` computes `#E(F_q)` via Baby-Step Giant-Step / Schoof-Elkies-Atkin (`seadata`).

     Equivalents: PARI/GP `ellcard`, `ellsea`. *)
  val cardFf : MathData.config * curve_ff -> IntInf.int

  (* `traceFf (dataCfg, e)` returns the Frobenius trace `a_q = q + 1 - #E(F_q)`.

     Equivalents: PARI/GP `elltrace`. *)
  val traceFf : MathData.config * curve_ff -> IntInf.int

  (* `charPolyFf (dataCfg, e)` returns the Frobenius characteristic polynomial `x^2 - a_q * x + q`.

     Equivalents: PARI/GP `ellcharpoly`. *)
  val charPolyFf : MathData.config * curve_ff -> IntPoly.t

  (* `groupFf (dataCfg, e)` computes the finite abelian group structure and generators of `E(F_q)`.

     Equivalents: PARI/GP `ellgroup`. *)
  val groupFf : MathData.config * curve_ff -> {group : AbelianGroup.t, gens : FiniteField.elt point list}

  (* `logFf (dataCfg, e, p, base, orderOpt)` computes the discrete logarithm `k` with `[k]base = p` in `E(F_q)`.

     Equivalents: PARI/GP `elllog`. *)
  val logFf : MathData.config * curve_ff * FiniteField.elt point * FiniteField.elt point * IntInf.int option -> IntInf.int option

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

  (* `modularEqn (dataCfg, level)` returns the classical modular polynomial `Phi_level(x, y)` for SEA.

     Equivalents: PARI/GP `ellmodulareqn`. *)
  val modularEqn : MathData.config * int -> IntPoly.t vector

  (* ---- Number-field curves `E / K` ---- *)

  (* `initNf (k, w)` initializes an elliptic curve over number field `k`. *)
  val initNf : Nf.t * Nf.elt weierstrass -> curve_nf

  (* `torsNf e` computes the torsion subgroup `E(K)_tors` over number field `K`. *)
  val torsNf : curve_nf -> {group : AbelianGroup.t, gens : Nf.elt point list}

  (* `localRedNf (e, pr)` runs Tate's algorithm at prime ideal `pr` of `O_K`. *)
  val localRedNf : curve_nf * Nf.prime_ideal -> {condExp : int, kodairaCode : string, tamagawa : int}

  (* `globalRedNf (b, e)` computes conductor ideal and global reduction over `Bnf.t`. *)
  val globalRedNf : Bnf.t * curve_nf -> {conductor : Ideal.t, tamagawaProd : IntInf.int}
end
