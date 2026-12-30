(* Magma V2.30 typed compatibility facades for Hyperelliptic Curves (`H137`),
   Modular Curves (`H140`), Small Modular Curves (`H141`), Congruence Subgroups
   of `PSL_2(R)` (`H142`), and Arithmetic Fuchsian Groups and Shimura Curves
   (`H143`).

   Wraps `Hyperell`, `JacHyp`, `ModCurve`, `SmallModCurve`, `CongSubgrp`, and
   `ShimuraCurve` with exact Magma V2.30 intrinsic names.

   Area: Mathematics

   Equivalents: Magma V2.30 `H137` (`Hyperelliptic Curves`), `H140` (`Modular
   Curves`), `H141` (`Small Modular Curves`), `H142` (`Congruence Subgroups of
   PSL_2(R)`), `H143` (`Arithmetic Fuchsian Groups and Shimura Curves`). *)

(* Magma V2.30 Hyperelliptic Curves and Jacobians compatibility facade (`H137`).

   Area: Mathematics

   Equivalents: Magma V2.30 `H137` (`HyperellipticCurve`, `Jacobian`,
   `IgusaClebschInvariants`, `IgusaInvariants`, `ShiodaInvariants`,
   `TwoSelmerGroup`, `TorsionSubgroup`, `Chabauty0`, `Chabauty`,
   `KummerSurface`, `CanonicalHeight`, `RichelotIsogenousSurfaces`). *)
signature MAGMA_CRV_HYP =
sig
  (* Hyperelliptic curve `y^2 + q(x)*y = p(x)` (`'a Hyperell.curve`). *)
  type 'a curve = 'a Hyperell.curve

  (* Point on a hyperelliptic curve (`'a Hyperell.point`). *)
  type 'a point = 'a Hyperell.point

  (* Projective coordinate change (`'a Hyperell.change`). *)
  type 'a change = 'a Hyperell.change

  (* Igusa invariants `[J2, J4, J6, J8, J10]` (`Hyperell.igusa_invs`). *)
  type igusa_invs = Hyperell.igusa_invs

  (* Liu genus-2 reduction report (`Hyperell.genus2_red`). *)
  type genus2_red = Hyperell.genus2_red

  (* Mumford divisor class in `Jac(C)` (`'a JacHyp.divisor`, refined via `where type`). *)
  type 'a divisor

  (* Igusa-Clebsch invariants `[I2, I4, I6, I10]` (`JacHyp.igusa_clebsch`). *)
  type igusa_clebsch = JacHyp.igusa_clebsch

  (* Shioda genus-3 invariants `[J2..J10]` (`JacHyp.shioda_invs`). *)
  type shioda_invs = JacHyp.shioda_invs

  (* Finite-field Jacobian order, L-polynomial, and group structure (`JacHyp.group_ff_result`). *)
  type group_ff_result = JacHyp.group_ff_result

  (* Stoll 2-Selmer group output (`JacHyp.two_selmer_result`). *)
  type two_selmer_result = JacHyp.two_selmer_result

  (* Rational torsion subgroup output (`JacHyp.torsion_result`). *)
  type torsion_result = JacHyp.torsion_result

  (* Chabauty0 / Chabauty-Coleman output (`JacHyp.chabauty_result`). *)
  type chabauty_result = JacHyp.chabauty_result

  (* Projective point on the Kummer surface (`JacHyp.kummer_point`). *)
  type kummer_point = JacHyp.kummer_point

  (* Cassels-Flynn Kummer quartic surface (`JacHyp.kummer_surface`). *)
  type kummer_surface = JacHyp.kummer_surface

  (* Explicit Richelot `(2, 2)`-isogeny result (`JacHyp.richelot_result`). *)
  type richelot_result = JacHyp.richelot_result

  (* ---- Curves, models, reduction, periods, and points (`Hyperell`) ---- *)

  (* `HyperellipticCurve (p, q)` builds `y^2 + q(x)*y = p(x)`. *)
  val HyperellipticCurve : 'a PolyCtx.poly * 'a PolyCtx.poly -> 'a curve

  (* `Discriminant c` computes the exact discriminant of `c / Q`. *)
  val Discriminant : Rational.t curve -> Rational.t

  (* `Genus c` returns the arithmetic genus of `c`. *)
  val Genus : 'a curve -> int

  (* `IsOnCurve ctx (c, pt)` tests whether `pt` lies on `c`. *)
  val IsOnCurve : 'a RingCtx.field_ctx -> 'a curve * 'a point -> bool

  (* `Ordinate (c, x)` computes all rational `y` with `(x, y)` on `c / Q`. *)
  val Ordinate : Rational.t curve * Rational.t -> Rational.t list

  (* `ChangeCurve ctx (c, ch)` transforms `c` under coordinate change `ch`. *)
  val ChangeCurve : 'a RingCtx.field_ctx -> 'a curve * 'a change -> 'a curve

  (* `ChangePoint ctx (pt, ch)` transforms point `pt` under `ch`. *)
  val ChangePoint : 'a RingCtx.field_ctx -> 'a point * 'a change -> 'a point

  (* `ChangePointInv ctx (pt, ch)` applies inverse of `ch` to `pt`. *)
  val ChangePointInv : 'a RingCtx.field_ctx -> 'a point * 'a change -> 'a point

  (* `ComposeChange ctx (c1, c2)` composes two hyperelliptic coordinate changes. *)
  val ComposeChange : 'a RingCtx.field_ctx -> 'a change * 'a change -> 'a change

  (* `InvertChange ctx ch` inverts coordinate change `ch`. *)
  val InvertChange : 'a RingCtx.field_ctx -> 'a change -> 'a change

  (* `Genus2Reduction (c, primeOpt)` runs Liu's genus-2 reduction globally or at `primeOpt`. *)
  val Genus2Reduction : Rational.t curve * IntInf.int option -> genus2_red

  (* `ReducedModel c` computes Stoll-Cremona reduction of `c / Q`. *)
  val ReducedModel : Rational.t curve -> Rational.t curve * Rational.t change

  (* `MinimalWeierstrassModel c` computes a global minimal integral model of `c / Q`. *)
  val MinimalWeierstrassModel : Rational.t curve -> Rational.t curve * Rational.t change

  (* `MinimalDiscriminant c` returns the minimal integral discriminant of `c / Q`. *)
  val MinimalDiscriminant : Rational.t curve -> IntInf.int

  (* `ExtremalModels (c, prime)` computes all extremal integral models of `c` at `prime`. *)
  val ExtremalModels : Rational.t curve * IntInf.int -> (Rational.t curve * Rational.t change) list

  (* `PadicFrobenius (c, p, relPrec)` computes the Kedlaya-Harvey `p`-adic Frobenius matrix. *)
  val PadicFrobenius : Rational.t curve * IntInf.int * int -> Padic.t vector vector

  (* `FrobeniusCharacteristicPolynomial (c, p)` computes `L_p(T)` at good odd prime `p`. *)
  val FrobeniusCharacteristicPolynomial : Rational.t curve * IntInf.int -> IntPoly.t

  (* `Genus2CharacteristicPolynomial (c, p)` computes the Frobenius polynomial of genus-2 `c` mod `p`. *)
  val Genus2CharacteristicPolynomial : Rational.t curve * IntInf.int -> IntPoly.t

  (* `BigPeriodMatrix prec c` computes the `g x 2g` big period matrix of `c / C`. *)
  val BigPeriodMatrix : int -> ComplexBall.t curve -> BallLinAlg.complex_mat

  (* `RationalPoints (c, heightBound)` searches rational points of naive `x`-height `<= heightBound`. *)
  val RationalPoints : Rational.t curve * IntInf.int -> Rational.t point list

  (* `Automorphisms c` computes the rational automorphism group of `c`. *)
  val Automorphisms : Rational.t curve -> Rational.t change list

  (* `IsIsomorphic (c1, c2)` returns `(true, isos)` if `c1 ~= c2` over `Q`, else `(false, [])`. *)
  val IsIsomorphic : Rational.t curve * Rational.t curve -> bool * Rational.t change list

  (* ---- Jacobians, Cantor arithmetic, invariants, 2-Selmer, Chabauty, Kummer, and Richelot (`JacHyp`) ---- *)

  (* `ZeroDivisor ctx` returns the identity Mumford divisor `(1, 0)` in `Jac(C)`. *)
  val ZeroDivisor : 'a RingCtx.field_ctx -> 'a divisor

  (* `IsZeroDivisor ctx d` tests whether `d` is the identity divisor. *)
  val IsZeroDivisor : 'a RingCtx.field_ctx -> 'a divisor -> bool

  (* `MumfordU d` returns the monic Mumford polynomial `u(x)` of `d`. *)
  val MumfordU : 'a divisor -> 'a PolyCtx.poly

  (* `MumfordV d` returns the Mumford polynomial `v(x)` of `d`. *)
  val MumfordV : 'a divisor -> 'a PolyCtx.poly

  (* `JacobianElt ctx (c, u, v)` validates and reduces Mumford representation `(u, v)` on `c`. *)
  val JacobianElt : 'a RingCtx.field_ctx -> 'a curve * 'a PolyCtx.poly * 'a PolyCtx.poly -> 'a divisor

  (* `DivisorFromPoint ctx (c, pt)` embeds `pt` as `[pt - oo]` in `Jac(C)`. *)
  val DivisorFromPoint : 'a RingCtx.field_ctx -> 'a curve * 'a point -> 'a divisor

  (* `DivisorFromPointPair ctx (c, p1, p2)` constructs `[p1 - p2]` in `Jac(C)`. *)
  val DivisorFromPointPair : 'a RingCtx.field_ctx -> 'a curve * 'a point * 'a point -> 'a divisor

  (* `DivisorEqual ctx (d1, d2)` tests exact equality of two canonical Mumford divisors. *)
  val DivisorEqual : 'a RingCtx.field_ctx -> 'a divisor * 'a divisor -> bool

  (* `DivisorNeg ctx (c, d)` computes `-d` in `Jac(C)`. *)
  val DivisorNeg : 'a RingCtx.field_ctx -> 'a curve * 'a divisor -> 'a divisor

  (* `DivisorAdd ctx (c, d1, d2)` computes `d1 + d2` via Cantor's algorithm. *)
  val DivisorAdd : 'a RingCtx.field_ctx -> 'a curve * 'a divisor * 'a divisor -> 'a divisor

  (* `DivisorSub ctx (c, d1, d2)` computes `d1 - d2` in `Jac(C)`. *)
  val DivisorSub : 'a RingCtx.field_ctx -> 'a curve * 'a divisor * 'a divisor -> 'a divisor

  (* `DivisorMul ctx (c, d, n)` computes `[n]d` in `Jac(C)`. *)
  val DivisorMul : 'a RingCtx.field_ctx -> 'a curve * 'a divisor * IntInf.int -> 'a divisor

  (* `JacobianOrderFF (f, c)` computes `#Jac(C)(F_q)`. *)
  val JacobianOrderFF : FiniteField.field * FiniteField.elt curve -> IntInf.int

  (* `LPolynomialFF (f, c)` computes the zeta numerator polynomial `L(T)` of `c / F_q`. *)
  val LPolynomialFF : FiniteField.field * FiniteField.elt curve -> IntPoly.t

  (* `AbelianGroupFF (f, c)` computes the finite abelian group structure of `Jac(C)(F_q)`. *)
  val AbelianGroupFF : FiniteField.field * FiniteField.elt curve -> group_ff_result

  (* `IgusaClebschInvariants c` computes `[I2, I4, I6, I10]` of genus-2 curve `c`. *)
  val IgusaClebschInvariants : Rational.t curve -> igusa_clebsch

  (* `IgusaInvariants c` computes `[J2, J4, J6, J8, J10]` of genus-2 curve `c`. *)
  val IgusaInvariants : Rational.t curve -> igusa_invs

  (* `AbsoluteInvariants c` returns `GL_2`-invariant absolute ratios for genus-2 `c`. *)
  val AbsoluteInvariants : Rational.t curve -> Rational.t * Rational.t * Rational.t

  (* `ShiodaInvariants c` computes the nine Shioda invariants `J2..J10` of genus-3 `c`. *)
  val ShiodaInvariants : Rational.t curve -> shioda_invs

  (* `TwoSelmerGroup c` computes Stoll's 2-Selmer group of `Jac(C) / Q`. *)
  val TwoSelmerGroup : Rational.t curve -> two_selmer_result

  (* `TorsionSubgroup c` computes `Jac(C)(Q)_tors` for genus-2 `c`. *)
  val TorsionSubgroup : Rational.t curve -> torsion_result

  (* `Chabauty0 c` certifies all rational points `C(Q)` when `rank Jac(C)(Q) = 0`. *)
  val Chabauty0 : Rational.t curve -> chabauty_result

  (* `Chabauty (c, genDiv, primeOpt, precOpt)` runs rank-1 Chabauty-Coleman integration to certify `C(Q)`. *)
  val Chabauty : Rational.t curve * Rational.t divisor * IntInf.int option * int option -> chabauty_result

  (* `KummerSurface (prec, c)` builds the Cassels-Flynn Kummer surface and height constant. *)
  val KummerSurface : int * Rational.t curve -> kummer_surface

  (* `ToKummer (c, d)` maps Mumford divisor `d` to its projective Kummer point. *)
  val ToKummer : Rational.t curve * Rational.t divisor -> kummer_point

  (* `IsOnKummer (ks, pt)` tests whether `pt` lies on Kummer surface `ks`. *)
  val IsOnKummer : kummer_surface * kummer_point -> bool

  (* `KummerDouble (ks, pt)` computes `[2]pt` on Kummer surface `ks`. *)
  val KummerDouble : kummer_surface * kummer_point -> kummer_point

  (* `NaiveHeight pt` computes the naive logarithmic Kummer height of `pt`. *)
  val NaiveHeight : kummer_point -> RealBall.t

  (* `CanonicalHeight (prec, c, d)` computes the canonical height of divisor `d`. *)
  val CanonicalHeight : int * Rational.t curve * Rational.t divisor -> RealBall.t

  (* `RichelotIsogenousSurfaces (c, quads)` constructs the Richelot `(2, 2)`-isogeny and dual map. *)
  val RichelotIsogenousSurfaces : Rational.t curve * (RatPoly.t * RatPoly.t * RatPoly.t) -> richelot_result
end

(* Magma V2.30 Modular Curves compatibility facade (`H140`).

   Area: Mathematics

   Equivalents: Magma V2.30 `H140` (`ClassicalModularPolynomial`,
   `AtkinModularPolynomial`, `CanonicalModularPolynomial`, `ModularCurve`,
   `AtkinLehnerInvolution`, `jInvariant`, `ModuliPoints`). *)
signature MAGMA_CRV_MOD =
sig
  (* Modular polynomial family tag (`ModCurve.poly_kind`). *)
  type poly_kind = ModCurve.poly_kind

  (* Exact bivariate modular polynomial (`ModCurve.modular_poly`). *)
  type modular_poly = ModCurve.modular_poly

  (* Explicit geometric model of `X_0(N)` (`ModCurve.curve_model`). *)
  type curve_model = ModCurve.curve_model

  (* Modular curve `X_0(N)` with topological invariants (`ModCurve.x0_curve`). *)
  type x0_curve = ModCurve.x0_curve

  (* Pure external LMFDB lookup hook (`ModCurve.lmfdb_hook`). *)
  type lmfdb_hook = ModCurve.lmfdb_hook

  (* `jInvariantSeries numTerms` computes the exact `q`-expansion of `j(q)` to `numTerms` terms. *)
  val jInvariantSeries : int -> IntInf.int PowerSeries.ser

  (* `EtaQuotientSeries (exponents, numTerms)` computes the eta-quotient `q`-expansion to `numTerms` terms. *)
  val EtaQuotientSeries : (int * int) list * int -> IntInf.int PowerSeries.ser

  (* `ModularPolynomial (kind, level)` computes `Phi_level(X, Y)` of family `kind`. *)
  val ModularPolynomial : poly_kind * int -> modular_poly

  (* `ClassicalModularPolynomial level` computes the classical `j`-invariant modular polynomial `Phi_level(X, Y)`. *)
  val ClassicalModularPolynomial : int -> modular_poly

  (* `AtkinModularPolynomial level` computes the Fricke-invariant Atkin modular polynomial of level `level`. *)
  val AtkinModularPolynomial : int -> modular_poly

  (* `CanonicalModularPolynomial level` computes the canonical Dedekind eta-quotient modular polynomial. *)
  val CanonicalModularPolynomial : int -> modular_poly

  (* `EvaluateModularPolynomial ctx (mp, xVal, yVal)` evaluates `mp` over any `RingCtx.ring_ctx`. *)
  val EvaluateModularPolynomial : 'a RingCtx.ring_ctx -> modular_poly * 'a * 'a -> 'a

  (* `EvaluateModularPolynomialQ (mp, xVal, yVal)` evaluates `mp` at rational `(xVal, yVal)`. *)
  val EvaluateModularPolynomialQ : modular_poly * Rational.t * Rational.t -> Rational.t

  (* `SpecializeX (mp, xVal)` specializes `Phi_N(xVal, Y)` in `Q[Y]`. *)
  val SpecializeX : modular_poly * Rational.t -> RatPoly.t

  (* `X0Genus level` computes the exact genus `g(X_0(level))`. *)
  val X0Genus : int -> int

  (* `X0Invariants level` computes `{index, cusps, nu2, nu3, genus}` for `X_0(level)`. *)
  val X0Invariants : int -> {index : IntInf.int, cusps : int, nu2 : int, nu3 : int, genus : int}

  (* `jInvariant (crv, t)` evaluates the genus-0 `j`-map at parameter `t`. *)
  val jInvariant : x0_curve * Rational.t -> Rational.t option

  (* `AtkinLehnerInvolution (crv, d, t)` evaluates `w_d` on genus-0 `crv` at `t`. *)
  val AtkinLehnerInvolution : x0_curve * int * Rational.t -> Rational.t option

  (* `AtkinLehnerInvolutionEll (crv, d, pt)` evaluates `w_d` on genus-1 elliptic `crv` at `pt`. *)
  val AtkinLehnerInvolutionEll : x0_curve * int * Rational.t Ell.point -> Rational.t Ell.point

  (* `ModuliCurves (crv, t)` constructs the `N`-isogenous elliptic pair `(E, E')` for parameter `t`. *)
  val ModuliCurves : x0_curve * Rational.t -> (Rational.t Ell.weierstrass * Rational.t Ell.weierstrass) option
end

(* Magma V2.30 Small Modular Curves compatibility facade (`H141`).

   Area: Mathematics

   Equivalents: Magma V2.30 `H141` (`SmallModularCurve`, `jInvariant`,
   `AtkinLehnerInvolution`, `IsogenousCurves`). *)
signature MAGMA_SMALL_MOD_CRV =
sig
  (* Modular curve handle (`SmallModCurve.curve`, refined via `where type`). *)
  type curve

  (* Pure external LMFDB lookup hook (`SmallModCurve.lmfdb_hook`, refined via `where type`). *)
  type lmfdb_hook

  (* Sorted list of built-in levels `N` with explicit models (`1 <= N <= 40`). *)
  val SupportedLevels : int list

  (* `SmallModularCurve (hookOpt, level)` returns the explicit model of `X_0(level)`. *)
  val SmallModularCurve : lmfdb_hook option * int -> curve

  (* `jInvariant (crv, t)` evaluates the modular `j`-invariant at parameter `t` on genus-0 `crv`. *)
  val jInvariant : curve * Rational.t -> Rational.t option

  (* `AtkinLehnerInvolution (crv, d, t)` evaluates `w_d` at parameter `t` on genus-0 `crv`. *)
  val AtkinLehnerInvolution : curve * int * Rational.t -> Rational.t option

  (* `IsogenousCurves (crv, t)` returns the `N`-isogenous elliptic curve pair `(E, E')`. *)
  val IsogenousCurves : curve * Rational.t -> (Rational.t Ell.weierstrass * Rational.t Ell.weierstrass) option
end

(* Magma V2.30 Congruence Subgroups of `PSL_2(R)` compatibility facade (`H142`).

   Area: Mathematics

   Equivalents: Magma V2.30 `H142` (`PSL2`, `CongruenceSubgroup`, `Gamma0`,
   `Gamma1`, `Gamma`, `Index`, `Level`, `Genus`, `Cusps`, `CuspWidth`,
   `EllipticPoints`, `FareySymbol`, `Generators`, `FundamentalDomain`,
   `FindWord`). *)
signature MAGMA_GRP_PSL2 =
sig
  (* Finite-index subgroup of `PSL_2(Z)` (`CongSubgrp.t`, refined via `where type`). *)
  type grp

  (* Unimodular `2x2` integer matrix in `SL_2(Z)` (`CongSubgrp.mat`). *)
  type mat = CongSubgrp.mat

  (* Side-pairing label in a Kulkarni Farey symbol (`CongSubgrp.edge_label`). *)
  type edge_label = CongSubgrp.edge_label

  (* Generalized Kulkarni Farey symbol (`CongSubgrp.farey_symbol`). *)
  type farey_symbol = CongSubgrp.farey_symbol

  (* Exact algebraic fundamental-domain vertex (`CongSubgrp.domain_vertex`). *)
  type domain_vertex = CongSubgrp.domain_vertex

  (* Inequivalent cusp representative and width (`CongSubgrp.cusp_info`). *)
  type cusp_info = CongSubgrp.cusp_info

  (* Compressed generator word (`CongSubgrp.word`). *)
  type word = CongSubgrp.word

  (* `PSL2Z ()` constructs the full modular group `PSL_2(Z)`. *)
  val PSL2Z : unit -> grp

  (* `Gamma0 level` constructs the congruence subgroup `Gamma_0(level)`. *)
  val Gamma0 : int -> grp

  (* `Gamma1 level` constructs the congruence subgroup `Gamma_1(level)`. *)
  val Gamma1 : int -> grp

  (* `Gamma level` constructs the principal congruence subgroup `Gamma(level)`. *)
  val Gamma : int -> grp

  (* `CongruenceSubgroup spec` builds a finite-index subgroup of `PSL_2(Z)` from a membership predicate. *)
  val CongruenceSubgroup : {name : string, level : int, member : mat -> bool} -> grp

  (* `FromFareySymbol spec` reconstructs the subgroup defined by a valid Farey symbol. *)
  val FromFareySymbol : {cusps : Rational.t option vector, labels : edge_label vector} -> grp

  (* `Meet (g1, g2)` computes the subgroup intersection `g1 cap g2`. *)
  val Meet : grp * grp -> grp

  (* `Name g` returns the descriptive name of `g`. *)
  val Name : grp -> string

  (* `Level g` returns the Wohlfahrt level of `g`. *)
  val Level : grp -> int

  (* `Index g` returns the index `[PSL_2(Z) : g]`. *)
  val Index : grp -> int

  (* `Cusps g` returns all inequivalent cusps and their widths. *)
  val Cusps : grp -> cusp_info list

  (* `NumberOfCusps g` returns the number of inequivalent cusps of `g`. *)
  val NumberOfCusps : grp -> int

  (* `CuspWidth (g, c)` returns the width of cusp `c` for `g`. *)
  val CuspWidth : grp * Rational.t option -> int

  (* `EquivalentCusps (g, c1, c2)` returns `SOME m` in `g` sending `c1` to `c2`, else `NONE`. *)
  val EquivalentCusps : grp * Rational.t option * Rational.t option -> mat option

  (* `EllipticPoints g` returns `{nu2, nu3}` counting elliptic points of orders 2 and 3. *)
  val EllipticPoints : grp -> {nu2 : int, nu3 : int}

  (* `EllipticPointReps g` returns exact algebraic representatives of elliptic points in `H`. *)
  val EllipticPointReps : grp -> {order2 : domain_vertex list, order3 : domain_vertex list}

  (* `Genus g` returns the genus of the modular curve `X(g)`. *)
  val Genus : grp -> int

  (* `FareySymbol g` returns the Kulkarni Farey symbol of `g`. *)
  val FareySymbol : grp -> farey_symbol

  (* `Generators g` returns independent side-pairing generators of `g`. *)
  val Generators : grp -> mat list

  (* `FundamentalDomain g` returns the boundary vertices of the Farey fundamental domain. *)
  val FundamentalDomain : grp -> domain_vertex list

  (* `CosetRepresentatives g` returns right coset representatives of `g` in `PSL_2(Z)`. *)
  val CosetRepresentatives : grp -> mat vector

  (* `Contains (g, m)` tests whether `m` belongs to `g` modulo `+/- I`. *)
  val Contains : grp * mat -> bool

  (* `FindWord (g, m)` expresses `m in g` as a compressed word in `Generators g`. *)
  val FindWord : grp * mat -> word

  (* `EvaluateWord (g, w)` evaluates compressed word `w` in `Generators g`. *)
  val EvaluateWord : grp * word -> mat

  (* `IsSubgroup (g1, g2)` tests whether `g1 <= g2` in `PSL_2(Z)`. *)
  val IsSubgroup : grp * grp -> bool

  (* `IsEqual (g1, g2)` tests whether `g1` and `g2` define the same subgroup. *)
  val IsEqual : grp * grp -> bool
end

(* Magma V2.30 Arithmetic Fuchsian Groups and Shimura Curves compatibility facade (`H143`).

   Area: Mathematics

   Equivalents: Magma V2.30 `H143` (`FuchsianGroup`, `ShimuraCurve`,
   `ArithmeticVolume`, `Genus`, `Signature`, `FundamentalDomain`,
   `SidePairing`, `Group`, `ReduceToFundamentalDomain`, `QuaternionOrder`). *)
signature MAGMA_GRP_PSL2_SHIM =
sig
  (* Shimura curve / arithmetic Fuchsian group handle (`ShimuraCurve.t`, refined via `where type`). *)
  type shimura

  (* Certified `SL_2(R)` matrix over `RealBall.t` (`ShimuraCurve.sl2_ball`). *)
  type sl2_ball = ShimuraCurve.sl2_ball

  (* Certified `SU(1, 1)` matrix over `ComplexBall.t` (`ShimuraCurve.su11_ball`). *)
  type su11_ball = ShimuraCurve.su11_ball

  (* Fundamental-domain side pairing (`ShimuraCurve.side_pairing`). *)
  type side_pairing = ShimuraCurve.side_pairing

  (* Poincare polygon vertex cycle (`ShimuraCurve.vertex_cycle`). *)
  type vertex_cycle = ShimuraCurve.vertex_cycle

  (* Fuchsian signature `(g; e_1, ..., e_r)` and volume (`ShimuraCurve.signature_data`). *)
  type signature_data = ShimuraCurve.signature_data

  (* Normalized Voight Dirichlet fundamental domain (`ShimuraCurve.fundamental_domain`). *)
  type fundamental_domain = ShimuraCurve.fundamental_domain

  (* `FuchsianGroup (alg, ord)` constructs the Shimura curve handle from indefinite `(alg, ord)`. *)
  val FuchsianGroup : QuatAlg.quat_q * QuatAlg.order_q -> shimura

  (* `ShimuraCurve (disc, level)` builds `X_0^D(N)` from indefinite discriminant `disc` and level `level`. *)
  val ShimuraCurve : IntInf.int * IntInf.int -> shimura

  (* `QuaternionAlgebra sc` returns the ambient indefinite quaternion algebra `B_D`. *)
  val QuaternionAlgebra : shimura -> QuatAlg.quat_q

  (* `QuaternionOrder sc` returns the Eichler order `O_{D,N}`. *)
  val QuaternionOrder : shimura -> QuatAlg.order_q

  (* `Discriminant sc` returns the quaternion discriminant `D`. *)
  val Discriminant : shimura -> IntInf.int

  (* `Level sc` returns the Eichler level `N`. *)
  val Level : shimura -> IntInf.int

  (* `ArithmeticVolumeOverPi sc` returns exact `Area(Gamma \ H) / pi`. *)
  val ArithmeticVolumeOverPi : shimura -> Rational.t

  (* `ArithmeticVolume (prec, sc)` returns a certified `RealBall.t` enclosure of `Area(Gamma \ H)`. *)
  val ArithmeticVolume : int * shimura -> RealBall.t

  (* `EllipticCounts sc` returns `{e2, e3}` counting elliptic cycles of orders 2 and 3. *)
  val EllipticCounts : shimura -> {e2 : int, e3 : int}

  (* `Genus sc` computes the exact genus `g(X_0^D(N))`. *)
  val Genus : shimura -> int

  (* `Signature (prec, sc)` computes the Fuchsian signature and hyperbolic volume at `prec` bits. *)
  val Signature : int * shimura -> signature_data

  (* `EmbedSL2 (prec, sc, q)` embeds quaternion `q` into `M_2(R)` at `prec` bits. *)
  val EmbedSL2 : int * shimura * QuatAlg.elt_q -> sl2_ball

  (* `ActUpperHalfPlane (prec, m, z)` applies Mobius action `(a*z + b)/(c*z + d)` in `H`. *)
  val ActUpperHalfPlane : int * sl2_ball * ComplexBall.t -> ComplexBall.t

  (* `ToUnitDisc (prec, p0, z)` applies the Cayley transform sending `p0 in H` to `0 in D`. *)
  val ToUnitDisc : int * ComplexBall.t * ComplexBall.t -> ComplexBall.t

  (* `FromUnitDisc (prec, p0, w)` applies the inverse Cayley transform from `D` to `H`. *)
  val FromUnitDisc : int * ComplexBall.t * ComplexBall.t -> ComplexBall.t

  (* `FundamentalDomain (prec, sc)` computes Voight's Dirichlet fundamental domain and presentation. *)
  val FundamentalDomain : int * shimura -> fundamental_domain

  (* `ReduceToFundamentalDomain (fd, z)` reduces `z in H` into `fd` via Ford reduction. *)
  val ReduceToFundamentalDomain : fundamental_domain * ComplexBall.t -> {
    reduced : ComplexBall.t,
    element : QuatAlg.elt_q,
    word : int vector
  }

  (* `Group fd` extracts the certified finite presentation `FpGroup.t` from `fd`. *)
  val Group : fundamental_domain -> FpGroup.t
end
