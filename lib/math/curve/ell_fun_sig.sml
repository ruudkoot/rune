(* Elliptic curves over rational function fields `K(t)` and algebraic function
   fields `F / K(t)` across all characteristics (including `2` and `3`).

   Implements Weierstrass arithmetic, Tate's local reduction algorithm at all
   finite and infinite places, conductor divisors, minimal models, exact
   torsion subgroups, exact rational Shioda Neron-Tate height pairings,
   2-Selmer rank bounds, and exact `L`-function polynomials over `F_q(t)`.

   Area: Mathematics

   Equivalents: Magma V2.30 H134 `EllipticCurve`, `LocalInformation`,
   `BadPlaces`, `Conductor`, `KodairaSymbol`, `TamagawaNumber`, `MinimalModel`,
   `GeometricEulerCharacteristic`, `TorsionSubgroup`, `Height`,
   `HeightPairing`, `TwoSelmerGroup`, `LFunction`, `AnalyticRank`. *)
signature ELL_FUN =
sig
  (* ---- Types ---- *)

  (* Kodaira fiber type classification at a place of a function field. *)
  datatype kodaira =
      I0             (* Good reduction (`I_0`). *)
    | In of int      (* Multiplicative reduction (`I_n`, `n >= 1`). *)
    | II             (* Additive cuspidal fiber (`II`). *)
    | III            (* Additive two-component fiber (`III`). *)
    | IV             (* Additive three-component fiber (`IV`). *)
    | Istar of int   (* Additive `D_{n+4}` fiber (`I_n^*`, `n >= 0`). *)
    | IVstar         (* Additive `E_6` fiber (`IV^*`). *)
    | IIIstar        (* Additive `E_7` fiber (`III^*`). *)
    | IIstar         (* Additive `E_8` fiber (`II^*`). *)

  (* Reduction type summary at a place. *)
  datatype reduction_type =
      Good                  (* Good reduction. *)
    | SplitMultiplicative   (* Split multiplicative reduction (`a_v = +1`). *)
    | NonSplitMultiplicative (* Non-split multiplicative reduction (`a_v = -1`). *)
    | Additive              (* Additive reduction (`a_v = 0`). *)

  (* Finite or infinite place of univariate rational function field `K(t)`. *)
  datatype 'a place =
      FinitePlace of 'a PolyCtx.poly  (* Monic irreducible polynomial `p(t)` in `K[t]`. *)
    | InfPlace                        (* Infinite place `1/t = 0`. *)

  (* Elliptic curve over univariate rational function field `K(t)`. *)
  type 'a curve

  (* Tate local reduction data at a place `v` of `K(t)`. *)
  type 'a local_info = {
    place : 'a place,                         (* Place `v` of `K(t)`. *)
    kodairaSymbol : kodaira,                  (* Kodaira symbol of the special fiber. *)
    reduction : reduction_type,               (* Good, split/non-split multiplicative, or additive. *)
    condExp : int,                            (* Conductor exponent `f_v`. *)
    discVal : int,                            (* Minimal discriminant valuation `v(Delta_min)`. *)
    c4Val : int option,                       (* Valuation `v(c4_min)` (`NONE` if `c4 = 0`). *)
    c6Val : int option,                       (* Valuation `v(c6_min)` (`NONE` if `c6 = 0`). *)
    tamagawa : int,                           (* Local Tamagawa number `c_v`. *)
    minimalModel : 'a RatFunField.uni_elt Ell.weierstrass, (* Local `v`-minimal model. *)
    change : 'a RatFunField.uni_elt Ell.change (* Transform from input model to `v`-minimal model. *)
  }

  (* Conductor divisor `sum f_v * v` over `K(t)`. *)
  type 'a conductor_divisor = {
    terms : ('a place * int) list,  (* Places with positive conductor exponent `f_v`. *)
    degree : int                    (* Total conductor degree `sum f_v * deg(v)`. *)
  }

  (* Torsion subgroup structure and points of `E(K(t))`. *)
  type 'a torsion_info = {
    group : AbelianGroup.t,                                  (* Abstract finite abelian group structure. *)
    gens : 'a RatFunField.uni_elt Ell.point list,            (* Independent torsion generators. *)
    points : 'a RatFunField.uni_elt Ell.point list           (* Complete list of torsion points in `E(K(t))`. *)
  }

  (* Result of 2-Selmer / 2-isogeny rank bounding over `K(t)`. *)
  type selmer_bound = {
    twoSelmerRank : int,       (* Upper bound on `dim_{F_2} Sel^2(E/K(t))` or 2-isogeny Selmer sum. *)
    rankUpperBound : int,      (* Proven upper bound on Mordell-Weil rank `rank E(K(t))`. *)
    shiodaTateBound : int,     (* Geometric Shioda-Tate upper bound on `rank E(Kbar(t))`. *)
    usedTwoIsogeny : bool      (* True when an explicit rational 2-isogeny descent was performed. *)
  }

  (* Exact `L`-function polynomial `L(E / F_q(t), T)` in `Z[T]`. *)
  type l_function = {
    poly : IntPoly.t,          (* Exact polynomial `L(E, T) = 1 + c_1*T + ... + c_D*T^D` in `Z[T]`. *)
    degree : int,              (* Expected degree `deg(conductor) - 4`. *)
    rootNumber : int,          (* Global root number `eps` in `{~1, 1}`. *)
    analyticRank : int,        (* Multiplicity of `T = 1/q` as a root of `L(E, T)`. *)
    functionalEqOk : bool      (* True iff `L(T) = eps * (q*T)^D * L(1/(q^2*T))` holds identically. *)
  }

  (* Elliptic curve over an algebraic function field `F = K(x)[y]/(f)`. *)
  type 'a alg_curve

  (* Tate local reduction data at a place `P` of algebraic function field `F`. *)
  type 'a alg_local_info = {
    place : 'a Places.place,
    kodairaSymbol : kodaira,
    reduction : reduction_type,
    condExp : int,
    discVal : int,
    tamagawa : int
  }

  (* ---- Construction, invariants, and group law over `K(t)` ---- *)

  (* `initQ (qt, w)` creates an elliptic curve over `Q(t)` with Weierstrass model `w`.

     Raises: `MathError.Error` with `Singular` if discriminant is zero.

     Equivalents: Magma V2.30 H134 `EllipticCurve`. *)
  val initQ : Rational.t RatFunField.uni_field * Rational.t RatFunField.uni_elt Ell.weierstrass -> Rational.t curve

  (* `initFf (ff, kt, w)` creates an elliptic curve over `F_q(t)` (any characteristic including `2` and `3`).

     Raises: `MathError.Error` with `Singular` if discriminant is zero.

     Equivalents: Magma V2.30 H134 `EllipticCurve`. *)
  val initFf :
      FiniteField.field * FiniteField.elt RatFunField.uni_field
      * FiniteField.elt RatFunField.uni_elt Ell.weierstrass
      -> FiniteField.elt curve

  (* `field e` returns the underlying rational function field `K(t)`. *)
  val field : 'a curve -> 'a RatFunField.uni_field

  (* `model e` returns the Weierstrass coefficients `[a1, a2, a3, a4, a6]` of `e`. *)
  val model : 'a curve -> 'a RatFunField.uni_elt Ell.weierstrass

  (* `discriminant e` returns the Weierstrass discriminant `Delta` in `K(t)`.

     Equivalents: Magma V2.30 H134 `Discriminant`. *)
  val discriminant : 'a curve -> 'a RatFunField.uni_elt

  (* `jInvariant e` returns the `j`-invariant of `e` in `K(t)`.

     Equivalents: Magma V2.30 H134 `jInvariant`. *)
  val jInvariant : 'a curve -> 'a RatFunField.uni_elt

  (* `isIsotrivial e` returns `true` iff `jInvariant e` lies in the constant field `K`.

     Equivalents: Magma V2.30 H134 `IsIsotrivial`. *)
  val isIsotrivial : 'a curve -> bool

  (* `isConstant e` returns `true` iff `e` is isomorphic over `K(t)` to a curve defined over `K`.

     Equivalents: Magma V2.30 H134 `IsConstantCurve`. *)
  val isConstant : 'a curve -> bool

  (* `isOnCurve (e, pt)` returns `true` iff `pt` lies on `e`. *)
  val isOnCurve : 'a curve * 'a RatFunField.uni_elt Ell.point -> bool

  (* `pointEqual (e, p, q)` tests exact equality of points `p` and `q` on `e`. *)
  val pointEqual : 'a curve * 'a RatFunField.uni_elt Ell.point * 'a RatFunField.uni_elt Ell.point -> bool

  (* `add (e, p, q)` computes `p + q` in `E(K(t))`. *)
  val add : 'a curve * 'a RatFunField.uni_elt Ell.point * 'a RatFunField.uni_elt Ell.point -> 'a RatFunField.uni_elt Ell.point

  (* `neg (e, p)` computes `-p` in `E(K(t))`. *)
  val neg : 'a curve * 'a RatFunField.uni_elt Ell.point -> 'a RatFunField.uni_elt Ell.point

  (* `sub (e, p, q)` computes `p - q` in `E(K(t))`. *)
  val sub : 'a curve * 'a RatFunField.uni_elt Ell.point * 'a RatFunField.uni_elt Ell.point -> 'a RatFunField.uni_elt Ell.point

  (* `mul (e, p, n)` computes `[n]p` in `E(K(t))` for signed integer `n`. *)
  val mul : 'a curve * 'a RatFunField.uni_elt Ell.point * IntInf.int -> 'a RatFunField.uni_elt Ell.point

  (* `changeCurve (e, ch)` applies admissible Weierstrass change `ch = [u, r, s, t]` to `e`. *)
  val changeCurve : 'a curve * 'a RatFunField.uni_elt Ell.change -> 'a curve

  (* `changePoint (e, pt, ch)` transforms point `pt` under coordinate change `ch`. *)
  val changePoint : 'a curve * 'a RatFunField.uni_elt Ell.point * 'a RatFunField.uni_elt Ell.change -> 'a RatFunField.uni_elt Ell.point

  (* ---- Tate's algorithm, places, conductor, and surface invariants ---- *)

  (* `kodairaToString k` formats Kodaira symbol `k` in canonical ASCII (`"I0"`, `"I2"`, `"I2*"`, `"IV*"`, etc.). *)
  val kodairaToString : kodaira -> string

  (* `placeDegree v` returns the degree of place `v` over `K` (`1` for infinity, `deg p` for `FinitePlace p`). *)
  val placeDegree : 'a place -> int

  (* `localInformation (e, v)` runs Tate's algorithm at finite or infinite place `v` of `K(t)`.

     Equivalents: Magma V2.30 H134 `LocalInformation`. *)
  val localInformation : 'a curve * 'a place -> 'a local_info

  (* `badPlaces e` returns all places of `K(t)` where `e` has bad minimal reduction.

     Equivalents: Magma V2.30 H134 `BadPlaces`. *)
  val badPlaces : 'a curve -> 'a place list

  (* `conductor e` computes the exact conductor divisor and total conductor degree of `e / K(t)`.

     Equivalents: Magma V2.30 H134 `Conductor`. *)
  val conductor : 'a curve -> 'a conductor_divisor

  (* `kodairaSymbol (e, v)` returns the Kodaira fiber symbol at place `v`.

     Equivalents: Magma V2.30 H134 `KodairaSymbol`. *)
  val kodairaSymbol : 'a curve * 'a place -> kodaira

  (* `tamagawaNumber (e, v)` returns the local Tamagawa number `c_v` at place `v`.

     Equivalents: Magma V2.30 H134 `TamagawaNumber`. *)
  val tamagawaNumber : 'a curve * 'a place -> int

  (* `minimalModel e` returns `(minCurve, change)` minimal at all finite places of `K[t]` with minimal degree at infinity.

     Equivalents: Magma V2.30 H134 `MinimalModel`. *)
  val minimalModel : 'a curve -> 'a curve * 'a RatFunField.uni_elt Ell.change

  (* `geometricEulerChar e` computes the exact geometric Euler characteristic `chi(S) = (1/12) * sum deg(v) * v(Delta_min)`.

     Equivalents: Magma V2.30 H134 `GeometricEulerCharacteristic`. *)
  val geometricEulerChar : 'a curve -> int

  (* ---- Torsion, exact Shioda heights, 2-Selmer bound, and `L`-function ---- *)

  (* `torsionSubgroup e` computes the exact rational torsion subgroup `E(K(t))_tors` as an `AbelianGroup.t` with generators and points.

     Equivalents: Magma V2.30 H134 `TorsionSubgroup`. *)
  val torsionSubgroup : 'a curve -> 'a torsion_info

  (* `height (e, pt)` computes the exact rational canonical Neron-Tate height `<pt, pt>` via Shioda's Mordell-Weil intersection formula.

     Raises: `MathError.Error` with `Domain` if `pt` does not lie on `e`.

     Equivalents: Magma V2.30 H134 `Height`. *)
  val height : 'a curve * 'a RatFunField.uni_elt Ell.point -> Rational.t

  (* `heightPairing (e, p, q)` computes the exact rational Neron-Tate bilinear pairing `<p, q>` via polarization of Shioda's height.

     Raises: `MathError.Error` with `Domain` if `p` or `q` does not lie on `e`.

     Equivalents: Magma V2.30 H134 `HeightPairing`. *)
  val heightPairing : 'a curve * 'a RatFunField.uni_elt Ell.point * 'a RatFunField.uni_elt Ell.point -> Rational.t

  (* `twoSelmerRank e` computes 2-isogeny/2-Selmer and Shioda-Tate rank bounds for `e / K(t)`.

     Equivalents: Magma V2.30 H134 `TwoSelmerGroup`, `RankBound`. *)
  val twoSelmerRank : 'a curve -> selmer_bound

  (* `lFunction e` computes the exact polynomial `L(E / F_q(t), T)` in `Z[T]`, root number, analytic rank, and functional equation check.

     Raises: `MathError.Error` with `Unsupported` if `e` is constant or not defined over a finite constant field.

     Equivalents: Magma V2.30 H134 `LFunction`, `AnalyticRank`. *)
  val lFunction : FiniteField.elt curve -> l_function

  (* ---- Elliptic curves over algebraic function fields `F / K(x)` ---- *)

  (* `initAlgFun (f, w)` creates an elliptic curve over algebraic function field `f`.

     Raises: `MathError.Error` with `Singular` if discriminant is zero. *)
  val initAlgFun : 'a AlgFunField.field * 'a AlgFunField.elt Ell.weierstrass -> 'a alg_curve

  (* `algModel e` returns the Weierstrass model of `e` over `F`. *)
  val algModel : 'a alg_curve -> 'a AlgFunField.elt Ell.weierstrass

  (* `algAdd (e, p, q)` computes `p + q` on `e / F`. *)
  val algAdd : 'a alg_curve * 'a AlgFunField.elt Ell.point * 'a AlgFunField.elt Ell.point -> 'a AlgFunField.elt Ell.point

  (* `algLocalInformation (e, pl)` runs Tate's algorithm at place `pl` of algebraic function field `F`. *)
  val algLocalInformation : 'a alg_curve * 'a Places.place -> 'a alg_local_info

  (* `algConductor e` computes the conductor `Divisor.divisor` supported on all bad places of `e / F`. *)
  val algConductor : 'a alg_curve -> 'a Divisor.divisor
end
