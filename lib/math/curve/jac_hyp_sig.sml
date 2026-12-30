(* Hyperelliptic Jacobians, Cantor arithmetic, Igusa-Clebsch and Shioda
   invariants, Stoll's 2-Selmer group, Chabauty0 and Chabauty-Coleman p-adic
   rational-point certification, Kummer surfaces, and Richelot (2,2)-isogenies
   (Magma V2.30 H137).

   Area: Mathematics

   Equivalents: Magma V2.30 H137 `Jacobian`, `elt<J | u, v>`, `Order`,
   `AbelianGroup`, `IgusaClebschInvariants`, `IgusaInvariants`,
   `ShiodaInvariants`, `TwoSelmerGroup`, `TorsionSubgroup`, `Chabauty0`,
   `Chabauty`, `KummerSurface`, `HeightConstant`, `CanonicalHeight`,
   `RichelotIsogenousSurfaces`. *)
signature JAC_HYP =
sig
  (* ---- Types ---- *)

  (* Mumford divisor class `(u(x), v(x))` in `Jac(C)(K)` over coefficient type `'a`. *)
  type 'a divisor

  (* Igusa-Clebsch invariants `[I2, I4, I6, I10]` of a genus-2 hyperelliptic curve. *)
  type igusa_clebsch = {
    i2 : Rational.t,
    i4 : Rational.t,
    i6 : Rational.t,
    i10 : Rational.t
  }

  (* Shioda invariants `[J2, J3, J4, J5, J6, J7, J8, J9, J10]` of a genus-3 hyperelliptic curve. *)
  type shioda_invs = {
    j2 : Rational.t,
    j3 : Rational.t,
    j4 : Rational.t,
    j5 : Rational.t,
    j6 : Rational.t,
    j7 : Rational.t,
    j8 : Rational.t,
    j9 : Rational.t,
    j10 : Rational.t
  }

  (* Exact finite-field Jacobian order, Weil L-polynomial, abelian group, and generators. *)
  type group_ff_result = {
    order : IntInf.int,                   (* Exact cardinality `#Jac(C)(F_q)`. *)
    lPoly : IntPoly.t,                    (* Weil numerator polynomial `L(T) = sum c_i T^i`. *)
    group : AbelianGroup.t,               (* Canonical finite abelian group structure. *)
    gens : FiniteField.elt divisor list   (* Generating Mumford divisors matching `group`. *)
  }

  (* Output of Stoll's 2-Selmer group computation on `Jac(C) / Q`. *)
  type two_selmer_result = {
    selmer2Dim : int,                           (* `F_2`-dimension of `Sel^(2)(Jac(C) / Q)`. *)
    twoTorsionDim : int,                        (* `F_2`-dimension of `Jac(C)(Q)[2]`. *)
    rankUpper : int,                            (* Proven Mordell-Weil rank upper bound `selmer2Dim - twoTorsionDim`. *)
    componentDegrees : int list,                (* Degrees of irreducible factors of `f(x)` over `Q`. *)
    badPrimes : IntInf.int list,                (* Finite bad primes `S` dividing `2 * disc(f) * lead(f)`. *)
    localDims : (IntInf.int option * int) list, (* Exact local image dimensions `dim delta_v(J(Q_v)/2)` at `oo` (`NONE`) and each bad prime. *)
    selmerBasis : Rational.t PolyCtx.poly list  (* Representative elements of `L = Q[x]/(f)` spanning `Sel^(2)`. *)
  }

  (* Rational torsion subgroup `Jac(C)(Q)_tors` of a genus-2 Jacobian. *)
  type torsion_result = {
    order : int,                          (* Exact cardinality `|Jac(C)(Q)_tors|`. *)
    group : AbelianGroup.t,               (* Canonical finite abelian group structure. *)
    divisors : Rational.t divisor list    (* All distinct torsion Mumford divisors in `Jac(C)(Q)`. *)
  }

  (* Output of Chabauty0 or rank-1 Chabauty-Coleman rational-point certification. *)
  type chabauty_result = {
    points : Rational.t Hyperell.point list, (* Rational points found on `C(Q)` (complete when `proven = true`). *)
    bound : int,                             (* Upper bound on `#C(Q)` certified by Strassmann / torsion pullbacks. *)
    primeUsed : IntInf.int option,           (* Good prime `p` used for Coleman integration (`NONE` for `chabauty0`). *)
    annihilatingDiff : (Padic.t * Padic.t) option, (* Annihilating differential `(alpha + beta*x) dx / (2*y)` mod `p^N`. *)
    discZeroCounts : (int * int) list,       (* Per-disc `(discIdx, maxZeros)` counts from `SlopeRing.weierstrassDegree`. *)
    proven : bool                            (* `true` when `#points = bound` unconditionally certifies completeness of `C(Q)`. *)
  }

  (* Projective point `(k1 : k2 : k3 : k4)` on the Kummer surface in `P^3`. *)
  type kummer_point = {
    k1 : Rational.t,
    k2 : Rational.t,
    k3 : Rational.t,
    k4 : Rational.t
  }

  (* Cassels-Flynn Kummer quartic surface model in `P^3` with height-difference bound. *)
  type kummer_surface = {
    curve : Rational.t Hyperell.curve,        (* Underlying genus-2 curve `y^2 = f(x)`. *)
    quartic : Rational.t MPoly.mpoly,      (* Exact homogeneous quartic `K(k1, k2, k3, k4) = 0`. *)
    heightDiffBound : RealBall.t              (* Upper bound on `|h_K(P) - h_hat(P)|`. *)
  }

  (* Explicit Richelot `(2, 2)`-isogeny between genus-2 Jacobians with dual map. *)
  type richelot_result = {
    domain : Rational.t Hyperell.curve,                  (* Domain genus-2 curve `y^2 = c * G1 * G2 * G3`. *)
    codomain : Rational.t Hyperell.curve,                (* Isogenous codomain curve `y^2 = c' * H1 * H2 * H3`. *)
    dualQuads : RatPoly.t * RatPoly.t * RatPoly.t,       (* Dual quadratic splitting `(H1, H2, H3)`. *)
    delta : Rational.t,                                  (* Splitting determinant `det(G1, G2, G3)`. *)
    mapDivisor : Rational.t divisor -> Rational.t divisor,     (* Forward `(2, 2)`-isogeny `phi : Jac(C) -> Jac(C')`. *)
    dualMapDivisor : Rational.t divisor -> Rational.t divisor  (* Dual `(2, 2)`-isogeny `phi_hat : Jac(C') -> Jac(C)` with `phi_hat o phi = [2]`. *)
  }

  (* ---- Cantor arithmetic over any `FieldCtx` ---- *)

  (* `zero ctx` returns the identity divisor `(1, 0)` in `Jac(C)`. *)
  val zero : 'a RingCtx.field_ctx -> 'a divisor

  (* `isZero ctx d` returns `true` iff `d` is the identity divisor. *)
  val isZero : 'a RingCtx.field_ctx -> 'a divisor -> bool

  (* `mumfordU d` returns the monic Mumford polynomial `u(x)` of `d`. *)
  val mumfordU : 'a divisor -> 'a PolyCtx.poly

  (* `mumfordV d` returns the Mumford polynomial `v(x)` of `d` (`deg v < deg u`). *)
  val mumfordV : 'a divisor -> 'a PolyCtx.poly

  (* `fromMumford ctx (c, u, v)` validates `u | (v^2 + h*v - f)` and reduces `(u, v)` to a canonical divisor on `c`.

     Raises: `MathError.Error` with `Domain` if `u` is zero or fails the Mumford divisibility condition.

     Equivalents: Magma V2.30 H137 `elt<J | u, v>`. *)
  val fromMumford : 'a RingCtx.field_ctx -> 'a Hyperell.curve * 'a PolyCtx.poly * 'a PolyCtx.poly -> 'a divisor

  (* `fromPoint ctx (c, pt)` embeds point `pt` as `[pt - oo]` (or `zero` for `InfPlus`) in `Jac(C)`. *)
  val fromPoint : 'a RingCtx.field_ctx -> 'a Hyperell.curve * 'a Hyperell.point -> 'a divisor

  (* `fromPointPair ctx (c, p1, p2)` constructs the divisor class `[p1 - p2]` in `Jac(C)`. *)
  val fromPointPair : 'a RingCtx.field_ctx -> 'a Hyperell.curve * 'a Hyperell.point * 'a Hyperell.point -> 'a divisor

  (* `equal ctx (d1, d2)` tests exact equality of two canonical Mumford divisors. *)
  val equal : 'a RingCtx.field_ctx -> 'a divisor * 'a divisor -> bool

  (* `neg ctx (c, d)` computes the additive inverse `-d = (u, (-h - v) mod u)` in `Jac(C)`. *)
  val neg : 'a RingCtx.field_ctx -> 'a Hyperell.curve * 'a divisor -> 'a divisor

  (* `add ctx (c, d1, d2)` computes `d1 + d2` via Cantor's composition and reduction algorithm (all characteristics).

     Equivalents: Magma V2.30 H137 `+` on `JacHypElt`. *)
  val add : 'a RingCtx.field_ctx -> 'a Hyperell.curve * 'a divisor * 'a divisor -> 'a divisor

  (* `sub ctx (c, d1, d2)` computes `d1 - d2` in `Jac(C)`. *)
  val sub : 'a RingCtx.field_ctx -> 'a Hyperell.curve * 'a divisor * 'a divisor -> 'a divisor

  (* `mul ctx (c, d, n)` computes `[n]d` for signed integer `n` by binary double-and-add. *)
  val mul : 'a RingCtx.field_ctx -> 'a Hyperell.curve * 'a divisor * IntInf.int -> 'a divisor

  (* ---- Finite-field Jacobian order and group structure ---- *)

  (* `orderFF (f, c)` computes the exact cardinality `#Jac(C)(F_q)` via Weil point-count / Frobenius L-polynomial.

     Equivalents: Magma V2.30 H137 `Order` on `JacHyp`. *)
  val orderFF : FiniteField.field * FiniteField.elt Hyperell.curve -> IntInf.int

  (* `lPolyFF (f, c)` computes the numerator `L(T)` of the zeta function `Z(C / F_q, T)`.

     Equivalents: Magma V2.30 H137 `LPolynomial`. *)
  val lPolyFF : FiniteField.field * FiniteField.elt Hyperell.curve -> IntPoly.t

  (* `groupStructureFF (f, c)` computes the exact finite abelian group structure and generators of `Jac(C)(F_q)`.

     Equivalents: Magma V2.30 H137 `AbelianGroup` on `JacHyp`. *)
  val groupStructureFF : FiniteField.field * FiniteField.elt Hyperell.curve -> group_ff_result

  (* ---- Invariants: Igusa-Clebsch, Igusa, and Shioda ---- *)

  (* `igusaClebschInvariants c` computes the exact Igusa-Clebsch invariants `[I2, I4, I6, I10]` of genus-2 curve `c`.

     Raises: `MathError.Error` with `Domain` if `c` does not have genus 2.

     Equivalents: Magma V2.30 H137 `IgusaClebschInvariants`. *)
  val igusaClebschInvariants : Rational.t Hyperell.curve -> igusa_clebsch

  (* `igusaInvariants c` computes the exact Igusa invariants `[J2, J4, J6, J8, J10]` of genus-2 curve `c`.

     Raises: `MathError.Error` with `Domain` if `c` does not have genus 2.

     Equivalents: Magma V2.30 H137 `IgusaInvariants`. *)
  val igusaInvariants : Rational.t Hyperell.curve -> Hyperell.igusa_invs

  (* `absoluteIgusaInvariants c` returns `GL_2`-invariant absolute ratios `(I2^5/I10, I2^3*I4/I10, I2^2*I6/I10)` for genus-2 `c`.

     Raises: `MathError.Error` with `Domain` or `Singular` if `c` is not smooth genus 2.

     Equivalents: Magma V2.30 H137 `AbsoluteInvariants`. *)
  val absoluteIgusaInvariants : Rational.t Hyperell.curve -> Rational.t * Rational.t * Rational.t

  (* `shiodaInvariants c` computes the nine exact Shioda transvectant invariants `J2..J10` of a genus-3 hyperelliptic curve `c`.

     Raises: `MathError.Error` with `Domain` if `c` does not have genus 3.

     Equivalents: Magma V2.30 H137 `ShiodaInvariants`. *)
  val shiodaInvariants : Rational.t Hyperell.curve -> shioda_invs

  (* ---- Stoll's 2-Selmer group, torsion, Chabauty0, and Chabauty-Coleman ---- *)

  (* `twoSelmerGroup c` computes Stoll's exact 2-Selmer group `Sel^(2)(Jac(C) / Q)` and rank upper bound for genus-2 curve `c`.

     Raises: `MathError.Error` with `Domain` or `Singular` if `c` is not a smooth genus-2 curve over `Q`.

     Equivalents: Magma V2.30 H137 `TwoSelmerGroup`. *)
  val twoSelmerGroup : Rational.t Hyperell.curve -> two_selmer_result

  (* `torsionSubgroup c` computes the exact rational torsion subgroup `Jac(C)(Q)_tors` via good-prime injectivity bounds.

     Raises: `MathError.Error` with `Domain` or `Singular` if `c` is not smooth genus 2.

     Equivalents: Magma V2.30 H137 `TorsionSubgroup`. *)
  val torsionSubgroup : Rational.t Hyperell.curve -> torsion_result

  (* `chabauty0 c` certifies all rational points `C(Q)` when `rank Jac(C)(Q) = 0` via torsion Mumford pullbacks.

     Raises: `MathError.Error` with `Domain` if `c` is not smooth genus 2.

     Equivalents: Magma V2.30 H137 `Chabauty0`. *)
  val chabauty0 : Rational.t Hyperell.curve -> chabauty_result

  (* `chabautyColeman (c, genDiv, primeOpt, precOpt)` runs rank-1 Chabauty-Coleman p-adic integration to certify `C(Q)`.

     Computes the annihilating holomorphic differential on `Jac(C)_1(Q_p)` and counts zeros in every residue disc via `SlopeRing`.

     Raises: `MathError.Error` with `Domain`, `NotPrime`, or `Precision` on invalid curve, bad prime, or torsion generator.

     Equivalents: Magma V2.30 H137 `Chabauty`. *)
  val chabautyColeman : Rational.t Hyperell.curve * Rational.t divisor * IntInf.int option * int option -> chabauty_result

  (* ---- Kummer surface, canonical heights, and Richelot (2,2)-isogenies ---- *)

  (* `kummerSurface (prec, c)` builds the Cassels-Flynn Kummer quartic in `P^3` and height-difference bound at `prec` bits.

     Raises: `MathError.Error` with `Domain` if `c` is not genus 2.

     Equivalents: Magma V2.30 H137 `KummerSurface`, `HeightConstant`. *)
  val kummerSurface : int * Rational.t Hyperell.curve -> kummer_surface

  (* `toKummer (c, d)` maps Mumford divisor `d in Jac(C)(Q)` to its projective Kummer point `(k1 : k2 : k3 : k4)`. *)
  val toKummer : Rational.t Hyperell.curve * Rational.t divisor -> kummer_point

  (* `isOnKummer (ks, pt)` verifies exact vanishing of the Kummer quartic at `pt`. *)
  val isOnKummer : kummer_surface * kummer_point -> bool

  (* `kummerDouble (ks, pt)` computes the duplication `[2]pt` on the Kummer surface `ks`. *)
  val kummerDouble : kummer_surface * kummer_point -> kummer_point

  (* `naiveHeight pt` returns the naive logarithmic Kummer height `log max(|k1|, |k2|, |k3|, |k4|)` for primitive integer coordinates. *)
  val naiveHeight : kummer_point -> RealBall.t

  (* `canonicalHeight (prec, c, d)` computes the canonical height `h_hat(d) = lim 4^(-n) h_K([2^n]d)` at `prec` bits.

     Equivalents: Magma V2.30 H137 `CanonicalHeight`. *)
  val canonicalHeight : int * Rational.t Hyperell.curve * Rational.t divisor -> RealBall.t

  (* `richelotIsogeny (c, quads)` constructs the explicit Richelot `(2, 2)`-isogeny and dual isogeny from splitting `f = c0 * G1 * G2 * G3`.

     Raises: `MathError.Error` with `Domain` if `quads` do not divide `f` or the splitting determinant `delta` vanishes.

     Equivalents: Magma V2.30 H137 `RichelotIsogenousSurfaces`. *)
  val richelotIsogeny : Rational.t Hyperell.curve * (RatPoly.t * RatPoly.t * RatPoly.t) -> richelot_result
end
