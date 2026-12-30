(* Magma V2.30 typed compatibility facades for Modular Forms (`H144`), Modular
   Symbols (`H145`), Brandt Modules (`H146`), Supersingular Divisors on Modular
   Curves (`H147`), and Modular Abelian Varieties (`H148`).

   Wraps `ModForm`, `ModSym`, `ModFormExt`, `BrandtMod`, `ModSS`, and
   `ModAbVar` with exact Magma V2.30 intrinsic names.

   Area: Mathematics

   Equivalents: Magma V2.30 `H144` (`Modular Forms`), `H145` (`Modular
   Symbols`), `H146` (`Brandt Modules`), `H147` (`Supersingular Divisors on
   Modular Curves`), `H148` (`Modular Abelian Varieties`). *)

(* Magma V2.30 Modular Forms compatibility facade (`H144`).

   Area: Mathematics

   Equivalents: Magma V2.30 `H144` (`ModularForms`, `Dimension`, `SturmBound`,
   `Basis`, `Newforms`, `Delta`, `EisensteinSeries`, `HeckeOperator`,
   `AtkinLehnerOperator`, `HalfIntegralWeightForms`, `KohnenPlusSpace`,
   `ShimuraLift`, `CohenEisenstein`). *)
signature MAGMA_MOD_FRM =
sig
  (* Subspace selector (`ModForm.subspace_kind`). *)
  type subspace_kind = ModForm.subspace_kind

  (* Modular form space `M_k(N, chi)` (`ModForm.space`, refined via `where type`). *)
  type space

  (* Modular form element (`ModForm.form`, refined via `where type`). *)
  type form

  (* Precomputed Atkin-Lehner operator data (`ModForm.atkin_data`, refined via `where type`). *)
  type atkin_data

  (* Modular symbol attached to a modular form (`ModForm.mf_symbol`, refined via `where type`). *)
  type mf_symbol

  (* Space parameters `{level, weight, nebentypus}` (`ModForm.params`). *)
  type params = ModForm.params

  (* Half-integral weight modular form space (`ModFormExt.half_space`, refined via `where type`). *)
  type half_space

  (* ---- Spaces, dimensions, bases, and eigenforms ---- *)

  (* `Dimension (p, kind)` computes `dim M_k(N, chi)` (or subspace `kind`). *)
  val Dimension : params * subspace_kind -> int

  (* `SturmBound (p, kind)` returns the Sturm bound for `(p, kind)`. *)
  val SturmBound : params * subspace_kind -> int

  (* `ModularForms (p, kind)` initializes the modular form space `M_k(N, chi)`. *)
  val ModularForms : params * subspace_kind -> space

  (* `SpaceOf (p, kind)` returns the subspace descriptor. *)
  val SpaceOf : params * subspace_kind -> space

  (* `Basis s` returns a basis of modular forms spanning `s`. *)
  val Basis : space -> form list

  (* `Newforms s` decomposes new cuspidal space `s` into normalized Hecke eigenforms. *)
  val Newforms : space -> form list

  (* `SplitSpace (s, dimBoundOpt)` splits `s` into Hecke-irreducible eigenspaces. *)
  val SplitSpace : space * int option -> {forms : form list, fields : IntPoly.t list}

  (* `Coordinates (s, f)` expresses `f` as a coordinate vector in `Basis s`. *)
  val Coordinates : space * form -> Rational.t vector option

  (* `Parameters f` returns `(params, fieldPoly)` of `f`. *)
  val Parameters : form -> params * IntPoly.t

  (* `Describe f` returns a human-readable description of `f`. *)
  val Describe : form -> string

  (* `HeckeFields s` returns the Hecke coefficient field polynomials of newforms in `s`. *)
  val HeckeFields : space -> IntPoly.t list

  (* `Embed prec (f, embeddingIdxOpt)` computes complex embeddings of the coefficient field of `f`. *)
  val Embed : int -> form * int option -> ComplexBall.t vector

  (* ---- Built-in modular forms and constructors ---- *)

  (* `Delta ()` constructs Ramanujan's cusp form `Delta(z)`. *)
  val Delta : unit -> form

  (* `EisensteinSeries k` constructs the normalized Eisenstein series `E_k(z)`. *)
  val EisensteinSeries : int -> form

  (* `CohenEisensteinSeries k` constructs Cohen's half-integral weight Eisenstein series `H_k`. *)
  val CohenEisensteinSeries : Rational.t -> form

  (* `ThetaSeries psiOpt` constructs the classical weight-`1/2` or `3/2` theta series. *)
  val ThetaSeries : (ZnStar.group * ZnStar.dchar) option -> form

  (* `EisensteinChi (k, chi1, chi2)` constructs `E_k(chi1, chi2)`. *)
  val EisensteinChi : int * (ZnStar.group * ZnStar.dchar) * (ZnStar.group * ZnStar.dchar) -> form

  (* `TraceForm p` constructs the trace form `Tr M_k(N, chi)`. *)
  val TraceForm : params -> form

  (* `NewformFromEllipticCurve e` constructs the weight-2 newform attached to `e / Q`. *)
  val NewformFromEllipticCurve : Ell.curve_q -> form

  (* `EtaQuotient pairs` constructs the eta quotient `prod eta(d_i * tau)^{r_i}`. *)
  val EtaQuotient : (int * int) list -> form

  (* `ThetaSeriesFromGram (gram, harmonicPolyOpt)` constructs the theta series of even lattice `gram`. *)
  val ThetaSeriesFromGram : IntMat.t * IntPoly.t option -> form

  (* ---- Fourier expansions, Hecke, Atkin-Lehner, cusps, and algebraic operations ---- *)

  (* `Coefficient (f, n)` returns the `n`-th Fourier coefficient `a_n(f)`. *)
  val Coefficient : form * int -> RatPoly.t

  (* `qExpansionCoefficients (f, n, stepOpt)` returns `[a_0(f), ..., a_n(f)]`. *)
  val qExpansionCoefficients : form * int * int option -> RatPoly.t vector

  (* `HeckeOperator (s, f, n)` applies Hecke operator `T_n` to `f in s`. *)
  val HeckeOperator : space * form * int -> form

  (* `HeckeMatrix (s, n)` computes the matrix of `T_n` on `Basis s`. *)
  val HeckeMatrix : space * int -> RatMat.t

  (* `AtkinLehnerInit (s, q)` precomputes Atkin-Lehner involution `W_q` on `s`. *)
  val AtkinLehnerInit : space * int -> atkin_data

  (* `AtkinLehnerOperator (atkinData, f)` applies `W_q` to `f`. *)
  val AtkinLehnerOperator : atkin_data * form -> form

  (* `AtkinLehnerEigenvalues (s, q)` computes Atkin-Lehner eigenvalues on newforms of `s`. *)
  val AtkinLehnerEigenvalues : space * int -> ComplexBall.t vector list

  (* `Cusps level` lists all inequivalent cusps of `Gamma_0(level)`. *)
  val Cusps : int -> Rational.t option list

  (* `NumberOfCusps level` returns the number of cusps of `Gamma_0(level)`. *)
  val NumberOfCusps : int -> int

  (* `CuspWidth (level, cusp)` returns the width of `cusp` on `Gamma_0(level)`. *)
  val CuspWidth : int * Rational.t option -> int

  (* `IsRegularCusp (p, cusp)` tests whether `cusp` is regular for `p`. *)
  val IsRegularCusp : params * Rational.t option -> bool

  (* `CuspValuation (s, f, cusp)` computes the order of vanishing of `f` at `cusp`. *)
  val CuspValuation : space * form * Rational.t option -> Rational.t

  (* `Cosets level` returns right coset representatives of `Gamma_0(level)` in `SL_2(Z)`. *)
  val Cosets : int -> Qfb.sl2 vector

  (* `ToCoset (level, m)` decomposes `m in SL_2(Z)` as `gamma * r`. *)
  val ToCoset : int * Qfb.sl2 -> Qfb.sl2 * int

  (* `Conductor (s, f)` computes the minimal level of modular form `f`. *)
  val Conductor : space * form -> int

  (* `LinearCombination (forms, coeffs)` forms `sum coeffs_i * forms_i`. *)
  val LinearCombination : form list * Rational.t list -> form

  (* `Mul (f1, f2)` multiplies modular forms `f1` and `f2`. *)
  val Mul : form * form -> form

  (* `Quotient (f1, f2)` divides modular form `f1` by `f2`. *)
  val Quotient : form * form -> form

  (* `Pow (f, n)` computes `f^n`. *)
  val Pow : form * int -> form

  (* `Shift (f, m)` shifts the `q`-expansion by `q^m`. *)
  val Shift : form * int -> form

  (* `DegeneracyOperator (f, d)` applies `B_d(f)(tau) = f(d * tau)`. *)
  val DegeneracyOperator : form * int -> form

  (* `ThetaDerivative (f, k)` applies Ramanujan's `q d/dq` operator `k` times. *)
  val ThetaDerivative : form * int -> form

  (* `SerreDerivative (f, k)` applies the Serre derivative `k` times. *)
  val SerreDerivative : form * int -> form

  (* `RankinCohenBracket (f1, f2, m)` computes the `m`-th Rankin-Cohen bracket `[f1, f2]_m`. *)
  val RankinCohenBracket : form * form * int -> form

  (* `ToNewforms (s, f)` decomposes `f` into `B_d(g)` over newforms `g`. *)
  val ToNewforms : space * form -> (int * form) list

  (* `Twist (f, disc)` twists `f` by Kronecker character `(disc / .)`. *)
  val Twist : form * IntInf.int -> form

  (* ---- Analytic evaluation, Petersson, periods, Galois reps, and search ---- *)

  (* `Evaluate prec (s, f, tau)` numerically evaluates `f(tau)` at `prec` bits. *)
  val Evaluate : int -> space * form * ComplexBall.t -> ComplexBall.t

  (* `SlashExpansion (s, f, m, nTerms)` computes the Fourier expansion of `(f |_k m)`. *)
  val SlashExpansion : space * form * Qfb.sl2 * int -> ComplexBall.t vector

  (* `ModularSymbolOfForm (s, f)` attaches a modular symbol evaluator to cusp form `f`. *)
  val ModularSymbolOfForm : space * form -> mf_symbol

  (* `EvaluateSymbol prec (sym, c1, c2)` integrates `f` between cusps `c1` and `c2`. *)
  val EvaluateSymbol : int -> mf_symbol * Rational.t option * Rational.t option -> ComplexBall.t

  (* `PeriodPolynomial prec (sym, parityOpt)` computes the period polynomial of `sym`. *)
  val PeriodPolynomial : int -> mf_symbol * int option -> ComplexBall.t PolyCtx.poly

  (* `PeriodPolynomialBasis (weight, parityOpt)` returns a basis of period polynomials for `SL_2(Z)`. *)
  val PeriodPolynomialBasis : int * int option -> RatPoly.t list

  (* `PeterssonInnerProduct prec (sym1, sym2)` computes `<f1, f2>`. *)
  val PeterssonInnerProduct : int -> mf_symbol * mf_symbol -> ComplexBall.t

  (* `ManinPeriods prec sym` computes Manin period constants `(omega^+, omega^-)`. *)
  val ManinPeriods : int -> mf_symbol -> ComplexBall.t * ComplexBall.t

  (* `TaylorExpansion prec (f, tau0, k)` computes the Taylor expansion of `f` around `tau0`. *)
  val TaylorExpansion : int -> form * ComplexBall.t * int -> ComplexBall.t vector

  (* `ShimuraLiftClassical (s, f, disc)` computes the Shimura lift via `ModForm.shimura`. *)
  val ShimuraLiftClassical : space * form * IntInf.int -> space * form

  (* `KohnenBasisClassical s` computes a basis of the Kohnen plus-space via `ModForm.kohnenBasis`. *)
  val KohnenBasisClassical : space -> form list

  (* `KohnenEigenBasisClassical (s, plusBasis)` computes the Kohnen plus-space eigenbasis. *)
  val KohnenEigenBasisClassical : space * form list -> form list

  (* `KohnenBijection s` computes the Shimura-Shintani bijection matrix. *)
  val KohnenBijection : space -> RatMat.t

  (* `GaloisType (s, f)` determines the projective Galois image type of weight-1 `f`. *)
  val GaloisType : space * form -> string

  (* `GaloisProjRep (s, f)` computes the projective Galois field polynomial of weight-1 `f`. *)
  val GaloisProjRep : space * form -> IntPoly.t

  (* `HasCM f` returns `(true, SOME D)` if newform `f` has CM by `D < 0`, else `(false, NONE)`. *)
  val HasCM : form -> bool * IntInf.int option

  (* `IsEqual (f1, f2)` checks exact equality of two modular forms via the Sturm bound. *)
  val IsEqual : form * form -> bool

  (* `IsEtaQuotient f` returns `(true, SOME pairs)` if `f` is an eta quotient, else `(false, NONE)`. *)
  val IsEtaQuotient : form -> bool * (int * int) list option

  (* `Search (p, maxDim)` searches for newforms matching space parameters `p`. *)
  val Search : params * int -> form list

  (* `EigenSearch (p, apConstraints)` searches for newforms matching Fourier constraints. *)
  val EigenSearch : params * (int * IntInf.int) list -> form list

  (* `LSeriesSpec (s, f)` builds the `LSeries.spec` of `L(f, s)`. *)
  val LSeriesSpec : space * form -> LSeries.spec

  (* ---- Half-integral weight spaces, Kohnen plus-space, and Shimura lift (`ModFormExt`) ---- *)

  (* `HalfIntegralWeightForms spec` initializes `M_{twoWeight/2}(Gamma_0(level4N), chi)`. *)
  val HalfIntegralWeightForms : {
    level4N : int,
    twoWeight : int,
    nebentypusOpt : (ZnStar.group * ZnStar.dchar) option,
    cuspidal : bool
  } -> half_space

  (* `HalfWeightDimension hs` returns the exact dimension of half-integral weight space `hs`. *)
  val HalfWeightDimension : half_space -> int

  (* `HalfWeightBasis hs` returns a basis of `form` spanning `hs`. *)
  val HalfWeightBasis : half_space -> form list

  (* `JacobiTheta ()` returns the classical weight-`1/2` Jacobi theta series. *)
  val JacobiTheta : unit -> form

  (* `CohenEisenstein twoWeight` constructs Cohen's half-integral Eisenstein series `H_{twoWeight/2}`. *)
  val CohenEisenstein : int -> form

  (* `KohnenPlusDimension spec` computes the exact dimension of the Kohnen plus-space. *)
  val KohnenPlusDimension : {level4N : int, twoWeight : int, cuspidal : bool} -> int

  (* `KohnenPlusSpace hs` computes a basis of the Kohnen plus-space inside `hs`. *)
  val KohnenPlusSpace : half_space -> form list

  (* `ShimuraLift (hs, f, disc)` computes the Shimura lift of `f in hs` at squarefree `disc`. *)
  val ShimuraLift : half_space * form * IntInf.int -> space * form

  (* `ShimuraCoefficients (f, twoWeight, disc, maxN)` directly computes `[b_1, ..., b_maxN]` of the Shimura lift. *)
  val ShimuraCoefficients : form * int * IntInf.int * int -> RatPoly.t vector
end

(* Magma V2.30 Modular Symbols compatibility facade (`H145`).

   Area: Mathematics

   Equivalents: Magma V2.30 `H145` (`ModularSymbols`, `CuspidalSubspace`,
   `EisensteinSubspace`, `NewSubspace`, `HeckeOperator`, `AtkinLehnerOperator`,
   `Decomposition`, `qExpansion`, `OverconvergentModularSymbols`,
   `WindingElement`, `IntersectionPairing`, `ModularDegree`). *)
signature MAGMA_MOD_SYM =
sig
  (* Modular symbol space (`ModSym.space`, refined via `where type`). *)
  type space

  (* Modular symbol subspace (`ModSym.subspace`, refined via `where type`). *)
  type subspace

  (* Modular symbol element (`ModSym.sym`, refined via `where type`). *)
  type sym

  (* Classical Pollack-Stevens overconvergent symbol (`ModSym.oms`, refined via `where type`). *)
  type oms_classic

  (* Precomputed p-adic L-function context (`ModSym.padic_ctx`, refined via `where type`). *)
  type padic_ctx

  (* Precomputed p-adic moments (`ModSym.padic_moments`, refined via `where type`). *)
  type padic_moments

  (* Farey polygon (`ModSym.farey_poly`). *)
  type farey_poly = ModSym.farey_poly

  (* Pollack-Stevens truncated p-adic distribution (`ModFormExt.dist`, refined via `where type`). *)
  type dist

  (* Ambient overconvergent modular symbols space (`ModFormExt.oms_space`, refined via `where type`). *)
  type oms_space

  (* Overconvergent modular symbol valued in `D_k(p^M)` (`ModFormExt.oms`, refined via `where type`). *)
  type oms

  (* ---- Classical modular symbols and p-adic L-functions (`ModSym`) ---- *)

  (* `ModularSymbols spec` constructs modular symbols of `{level, weight, sign}`. *)
  val ModularSymbols : {level : int, weight : int, sign : int} -> space

  (* `Level m` returns the level `N`. *)
  val Level : space -> int

  (* `Weight m` returns the weight `k`. *)
  val Weight : space -> int

  (* `Sign m` returns the star-involution sign in `{~1, 0, 1}`. *)
  val Sign : space -> int

  (* `Dimension m` returns the total dimension of `m`. *)
  val Dimension : space -> int

  (* `CuspidalSubspace m` returns the cuspidal subspace of `m`. *)
  val CuspidalSubspace : space -> subspace

  (* `EisensteinSubspace m` returns the Eisenstein subspace of `m`. *)
  val EisensteinSubspace : space -> subspace

  (* `NewSubspace m` returns the cuspidal new subspace of `m`. *)
  val NewSubspace : space -> subspace

  (* `Cosets m` returns coset representatives of `Gamma_0(N)` in `SL_2(Z)`. *)
  val Cosets : space -> Qfb.sl2 vector

  (* `FareySymbol level` computes the Kulkarni Farey symbol of `Gamma_0(level)`. *)
  val FareySymbol : int -> farey_poly

  (* `FundamentalPolygon level` computes the fundamental hyperbolic polygon of `Gamma_0(level)`. *)
  val FundamentalPolygon : int -> farey_poly

  (* `PathGenerators m` returns generators and relations of `H_1(X_0(N), cusps; Z)`. *)
  val PathGenerators : space -> Qfb.sl2 vector * IntMat.t

  (* `PathLog (m, gamma)` expresses `gamma in Gamma_0(N)` as a word in `PathGenerators m`. *)
  val PathLog : space * Qfb.sl2 -> int list

  (* `HeckeOperator (m, p, subOpt)` computes the matrix of Hecke operator `T_p`. *)
  val HeckeOperator : space * int * subspace option -> RatMat.t

  (* `AtkinLehnerOperator (m, q, subOpt)` computes the matrix of `W_q`. *)
  val AtkinLehnerOperator : space * int * subspace option -> RatMat.t

  (* `StarInvolution (m, subOpt)` computes the complex-conjugation involution matrix `*`. *)
  val StarInvolution : space * subspace option -> RatMat.t

  (* `Decomposition (m, subOpt, dimBoundOpt)` splits `m` into Hecke-irreducible eigenspaces. *)
  val Decomposition : space * subspace option * int option -> subspace list

  (* `IntegralLattice (m, sub)` computes a canonical integral lattice basis of `sub`. *)
  val IntegralLattice : space * subspace -> IntMat.t

  (* `qExpansion (m, sub, maxTerms)` extracts the normalized eigenform `q`-expansion of `sub`. *)
  val qExpansion : space * subspace * int -> RatPoly.t vector

  (* `PeterssonPairing (m, s1, s2)` computes the algebraic pairing of modular symbols `s1, s2`. *)
  val PeterssonPairing : space * sym * sym -> Rational.t

  (* `FromEllipticCurve (e, sign)` constructs the modular symbol space and symbol of `e / Q`. *)
  val FromEllipticCurve : Ell.curve_q * int -> space * sym

  (* `FromHecke (m, constraints)` locates the eigenspace matching Hecke constraints. *)
  val FromHecke : space * (int * IntPoly.t) list -> subspace

  (* `FromCusp (m, cusp)` constructs the Eisenstein symbol associated with `cusp`. *)
  val FromCusp : space * Rational.t option -> sym

  (* `Evaluate (m, s, pathOpt)` evaluates modular symbol `s` on path `[a, b]`. *)
  val Evaluate : space * sym * (Rational.t option * Rational.t option) option -> RatPoly.t

  (* `IsModularSymbol (m, s)` verifies that `s` satisfies all Manin relations. *)
  val IsModularSymbol : space * sym -> bool

  (* `EllipticWeilCurve e` computes the isogeny class and strong Weil curve of `e / Q`. *)
  val EllipticWeilCurve : Ell.curve_q -> {strongWeil : Ell.curve_q, classCurves : Ell.curve_q list, periods : ComplexBall.t list}

  (* `PadicInit (m, p, relPrec, slopeOpt)` initializes `ModSym` p-adic modular symbols. *)
  val PadicInit : space * IntInf.int * int * int option -> padic_ctx

  (* `ToOverconvergentClassic (ctx, eigSym)` lifts classical eigensymbol `eigSym` via `ModSym.toOms`. *)
  val ToOverconvergentClassic : padic_ctx * sym -> oms_classic

  (* `EvalOverconvergentClassic (ctx, phi, path)` evaluates `oms_classic` on `path`. *)
  val EvalOverconvergentClassic : padic_ctx * oms_classic * (Rational.t option * Rational.t option) -> Padic.t vector

  (* `PadicMoments (ctx, eigSym, twistDiscOpt)` precomputes p-adic distribution moments. *)
  val PadicMoments : padic_ctx * sym * IntInf.int option -> padic_moments

  (* `PadicLSeries (moments, derivOrder)` returns the Amice/Iwasawa power series `L_p(f, T)`. *)
  val PadicLSeries : padic_moments * int -> Padic.t PowerSeries.ser

  (* `PadicLValue (moments, charOpt, derivOrder)` evaluates `L_p^(derivOrder)(f, chi, s)`. *)
  val PadicLValue : padic_moments * int option * int -> Padic.t

  (* `EllipticPadicL (e, p, relPrec, derivOrder, twistDiscOpt)` evaluates `L_p^(derivOrder)(E, D, 1)`. *)
  val EllipticPadicL : Ell.curve_q * IntInf.int * int * int * IntInf.int option -> Padic.t

  (* `EllipticPadicLambdaMu (e, p, twistDiscOpt)` computes Iwasawa invariants `(lambda, mu)`. *)
  val EllipticPadicLambdaMu : Ell.curve_q * IntInf.int * IntInf.int option -> int * int

  (* `EllipticPadicBSD (e, p, relPrec, twistDiscOpt)` computes p-adic BSD rank and leading term. *)
  val EllipticPadicBSD : Ell.curve_q * IntInf.int * int * IntInf.int option -> {rank : int, leadingTerm : Padic.t}

  (* ---- Pollack-Stevens distributions, `U_p`, winding elements, and modular degree (`ModFormExt`) ---- *)

  (* `ZeroDistribution spec` returns the zero distribution in `D_weight(prime^prec)`. *)
  val ZeroDistribution : {prime : IntInf.int, weight : int, prec : int} -> dist

  (* `DistributionFromMoments spec` builds a filtration-reduced distribution in `D_weight(prime^prec)`. *)
  val DistributionFromMoments : {prime : IntInf.int, weight : int, prec : int, moments : IntInf.int vector} -> dist

  (* `DistributionMoments d` returns the canonical moment vector `[mu_0, ..., mu_{M-1}]`. *)
  val DistributionMoments : dist -> IntInf.int vector

  (* `DistributionAdd (d1, d2)` adds two truncated distributions in the same `D_k(p^M)`. *)
  val DistributionAdd : dist * dist -> dist

  (* `DistributionScale (c, d)` scales truncated distribution `d` by integer `c`. *)
  val DistributionScale : IntInf.int * dist -> dist

  (* `DistributionAct (d, g)` applies right `Sigma_0(p)` action of `g` to `d`. *)
  val DistributionAct : dist * Qfb.sl2 -> dist

  (* `DistributionSpecialize d` projects `d` onto its classical polynomial moments. *)
  val DistributionSpecialize : dist -> IntInf.int vector

  (* `OverconvergentModularSymbols spec` initializes Pollack-Stevens overconvergent modular symbols. *)
  val OverconvergentModularSymbols : {level : int, weight : int, prime : IntInf.int, prec : int} -> oms_space

  (* `LiftClassicalEigensymbol (sp, eigSym)` lifts classical `T_p`-eigensymbol `eigSym` to a `U_p`-eigensymbol. *)
  val LiftClassicalEigensymbol : oms_space * sym -> {symbol : oms, upEigenvalue : Padic.t, slope : int}

  (* `EvaluateOverconvergent (sp, phi, path)` evaluates overconvergent symbol `phi` on `path`. *)
  val EvaluateOverconvergent : oms_space * oms * (Rational.t option * Rational.t option) -> dist

  (* `UpOperator (sp, phi)` applies Pollack-Stevens `U_p` operator to `phi`. *)
  val UpOperator : oms_space * oms -> oms

  (* `IsUpEigensymbol (sp, phi, alpha)` tests whether `U_p(phi) = alpha * phi` to precision `M`. *)
  val IsUpEigensymbol : oms_space * oms * Padic.t -> bool

  (* `WindingEvaluate (m, s)` evaluates modular symbol `s` at the winding element `{0, oo}`. *)
  val WindingEvaluate : space * sym -> RatPoly.t

  (* `WindingElement (m, subOpt)` computes `{0, oo}` coordinates and cuspidal order on weight-2 `sign = 1` `m`. *)
  val WindingElement : space * subspace option -> {coords : Rational.t vector, cuspidalOrder : IntInf.int}

  (* `IntersectionPairing (m, subOpt)` computes the skew-symmetric integer intersection pairing on `H_1(X_0(N), Z)`. *)
  val IntersectionPairing : space * subspace option -> IntMat.t

  (* `ModularDegree (m, eigSub)` computes the exact algebraic modular degree of optimal quotient `eigSub`. *)
  val ModularDegree : space * subspace -> IntInf.int
end

(* Magma V2.30 Brandt Modules compatibility facade (`H146`).

   Area: Mathematics

   Equivalents: Magma V2.30 `H146` (`BrandtModule`, `HeckeOperator`,
   `BrandtMatrix`, `Dimension`, `Discriminant`, `Conductor`, `Level`,
   `Weight`, `GramMatrix`, `MonodromyWeights`, `EisensteinSubspace`,
   `CuspidalSubspace`, `Decomposition`, `ThetaSeries`, `qExpansion`). *)
signature MAGMA_MOD_BRDT =
sig
  (* Brandt module handle (`BrandtMod.t`, refined via `where type`). *)
  type brandt

  (* Hecke-invariant subspace of a Brandt module (`BrandtMod.subspace`, refined via `where type`). *)
  type subspace

  (* Normalized Hecke eigenform q-expansion (`BrandtMod.eigen_qexp`). *)
  type eigen_qexp = BrandtMod.eigen_qexp

  (* `BrandtModule spec` constructs the Brandt module `M_weight(disc, level)`. *)
  val BrandtModule : {disc : IntInf.int, level : IntInf.int, weight : int} -> brandt

  (* `BrandtModuleFromOrder (ord, weight)` builds a Brandt module from definite Eichler order `ord`. *)
  val BrandtModuleFromOrder : QuatAlg.order_q * int -> brandt

  (* `Discriminant bm` returns the ramified quaternion discriminant `D`. *)
  val Discriminant : brandt -> IntInf.int

  (* `Conductor bm` returns the auxiliary Eichler level `N`. *)
  val Conductor : brandt -> IntInf.int

  (* `Level bm` returns the full modular level `D * N`. *)
  val Level : brandt -> IntInf.int

  (* `Weight bm` returns the even modular weight `k >= 2`. *)
  val Weight : brandt -> int

  (* `Dimension bm` returns the `Q`-dimension of `bm`. *)
  val Dimension : brandt -> int

  (* `ClassNumber bm` returns the left ideal class number `h(O_{D,N})`. *)
  val ClassNumber : brandt -> int

  (* `QuaternionOrder bm` returns the definite Eichler order backing `bm`. *)
  val QuaternionOrder : brandt -> QuatAlg.order_q

  (* `IdealClasses bm` returns left ideal class representatives `[I_1, ..., I_h]`. *)
  val IdealClasses : brandt -> QuatAlg.ideal_q list

  (* `MonodromyWeights bm` returns `[w_1, ..., w_h]` with `w_j = |O_R(I_j)^* / {+/- 1}|`. *)
  val MonodromyWeights : brandt -> int vector

  (* `Mass bm` returns the Eichler mass `sum_j 1 / |O_R(I_j)^*|`. *)
  val Mass : brandt -> Rational.t

  (* `GramMatrix bm` returns the diagonal monodromy pairing matrix `diag(w_1, ..., w_h)`. *)
  val GramMatrix : brandt -> IntMat.t

  (* `BrandtMatrix (bm, m)` returns the exact integer weight-2 Brandt matrix `B(m)`. *)
  val BrandtMatrix : brandt * int -> IntMat.t

  (* `BrandtMatrixZero bm` returns the constant-term matrix `B(0)`. *)
  val BrandtMatrixZero : brandt -> RatMat.t

  (* `HeckeOperator (bm, m)` returns the rational Hecke/Brandt matrix `B_k(m)`. *)
  val HeckeOperator : brandt * int -> RatMat.t

  (* `EichlerTrace (bm, m)` evaluates Eichler's trace formula for `tr(B_2(m))`. *)
  val EichlerTrace : brandt * int -> Rational.t

  (* `ThetaSeries (bm, i, j, prec)` returns `[B(0)_{i,j}, ..., B(prec)_{i,j}]`. *)
  val ThetaSeries : brandt * int * int * int -> Rational.t vector

  (* `ThetaSeriesMatrix (bm, prec)` computes all `h x h` theta series up to `q^prec`. *)
  val ThetaSeriesMatrix : brandt * int -> Rational.t vector vector vector

  (* `EisensteinSubspace bm` returns the Eisenstein subspace of `bm`. *)
  val EisensteinSubspace : brandt -> subspace

  (* `CuspidalSubspace bm` returns the cuspidal subspace of `bm`. *)
  val CuspidalSubspace : brandt -> subspace

  (* `SubspaceDimension sub` returns the `Q`-dimension of `sub`. *)
  val SubspaceDimension : subspace -> int

  (* `SubspaceBasis sub` returns the row-basis matrix of `sub`. *)
  val SubspaceBasis : subspace -> RatMat.t

  (* `RestrictHeckeOperator (bm, sub, m)` restricts `B_k(m)` to invariant subspace `sub`. *)
  val RestrictHeckeOperator : brandt * subspace * int -> RatMat.t

  (* `Decomposition (bm, subOpt)` decomposes `bm` (or `subOpt`) into Hecke-irreducible eigenspaces. *)
  val Decomposition : brandt * subspace option -> subspace list

  (* `qExpansion (bm, sub, maxN)` extracts `[a_1, ..., a_maxN]` from eigenspace `sub`. *)
  val qExpansion : brandt * subspace * int -> eigen_qexp
end

(* Magma V2.30 Supersingular Divisors on Modular Curves compatibility facade (`H147`).

   Area: Mathematics

   Equivalents: Magma V2.30 `H147` (`SupersingularModule`, `Prime`, `Level`,
   `Dimension`, `Basis`, `MonodromyWeights`, `MonodromyPairing`,
   `HeckeOperator`, `CuspidalSubspace`, `EisensteinSubspace`,
   `Decomposition`, `ComponentGroup`). *)
signature MAGMA_MOD_SS =
sig
  (* Mestre-Oesterle supersingular divisor module (`ModSS.t`, refined via `where type`). *)
  type mod_ss

  (* Hecke-invariant subspace (`ModSS.subspace`, refined via `where type`). *)
  type subspace

  (* Supersingular basis point (`ModSS.ss_point`). *)
  type ss_point = ModSS.ss_point

  (* Geometric and `F_p`-rational Neron component group data (`ModSS.component_group_data`). *)
  type component_group_data = ModSS.component_group_data

  (* `HassePolynomial p` returns the Hasse invariant polynomial `H_p(x)` in `F_p[x]`. *)
  val HassePolynomial : IntInf.int -> IntPoly.t

  (* `SupersingularModule p` builds the level-1 supersingular module over `F_{p^2}`. *)
  val SupersingularModule : IntInf.int -> mod_ss

  (* `SupersingularModuleWithLevel spec` builds `M_ss(prime, auxLevel)`. *)
  val SupersingularModuleWithLevel : {prime : IntInf.int, auxLevel : int} -> mod_ss

  (* `Prime ms` returns the characteristic prime `p`. *)
  val Prime : mod_ss -> IntInf.int

  (* `Level ms` returns the auxiliary level `N` coprime to `p`. *)
  val Level : mod_ss -> int

  (* `BaseField ms` returns the finite field `F_{p^2}` of `ms`. *)
  val BaseField : mod_ss -> FiniteField.field

  (* `Dimension ms` returns the rank of `ms`. *)
  val Dimension : mod_ss -> int

  (* `Basis ms` returns the ordered vector of supersingular basis points. *)
  val Basis : mod_ss -> ss_point vector

  (* `SupersingularjInvariants ms` returns all supersingular `j`-invariants in `F_{p^2}`. *)
  val SupersingularjInvariants : mod_ss -> FiniteField.elt list

  (* `MonodromyWeights ms` returns `[w_1, ..., w_h]` with `w_i = |Aut(E_i)| / 2`. *)
  val MonodromyWeights : mod_ss -> int vector

  (* `EichlerDeuringMass ms` returns `sum_i 1 / |Aut(E_i)|`. *)
  val EichlerDeuringMass : mod_ss -> Rational.t

  (* `MonodromyPairing ms` returns `diag(w_1, ..., w_h)`. *)
  val MonodromyPairing : mod_ss -> IntMat.t

  (* `HeckeOperator (ms, m)` computes the exact integer Hecke matrix `T_m` on `ms`. *)
  val HeckeOperator : mod_ss * int -> IntMat.t

  (* `FrobeniusOperator ms` returns the Frobenius operator `F_p = T_p`. *)
  val FrobeniusOperator : mod_ss -> IntMat.t

  (* `EisensteinSubspace ms` returns the 1-dimensional Eisenstein subspace. *)
  val EisensteinSubspace : mod_ss -> subspace

  (* `CuspidalSubspace ms` returns the degree-0 cuspidal subspace `Div^0`. *)
  val CuspidalSubspace : mod_ss -> subspace

  (* `SubspaceDimension sub` returns the `Q`-dimension of `sub`. *)
  val SubspaceDimension : subspace -> int

  (* `SubspaceBasis sub` returns the row-basis matrix of `sub`. *)
  val SubspaceBasis : subspace -> RatMat.t

  (* `RestrictHeckeOperator (ms, sub, m)` restricts `T_m` to invariant subspace `sub`. *)
  val RestrictHeckeOperator : mod_ss * subspace * int -> RatMat.t

  (* `Decomposition (ms, subOpt)` splits `ms` (or `subOpt`) into Hecke-irreducible eigenspaces. *)
  val Decomposition : mod_ss * subspace option -> subspace list

  (* `ComponentGroup (ms, subOpt)` computes the Neron component group and Tamagawa number at `p`. *)
  val ComponentGroup : mod_ss * subspace option -> component_group_data
end

(* Magma V2.30 Modular Abelian Varieties compatibility facade (`H148`).

   Area: Mathematics

   Equivalents: Magma V2.30 `H148` (`JZero`, `JOne`, `ModularAbelianVariety`,
   `Dimension`, `Level`, `IsSimple`, `Decomposition`, `HeckeOperator`,
   `AtkinLehnerOperator`, `EndomorphismAlgebra`, `TorsionMultiple`,
   `TorsionLowerBound`, `ComponentGroupOrder`, `TamagawaNumber`,
   `ModularDegree`, `LSeries`). *)
signature MAGMA_MOD_AB_VAR =
sig
  (* Modular abelian variety over `Q` (`ModAbVar.t`, refined via `where type`). *)
  type abvar

  (* Simple isogeny factor and multiplicity (`ModAbVar.isogeny_factor`). *)
  type isogeny_factor = ModAbVar.isogeny_factor

  (* Analytic L-series invariants and `LSeries.spec` (`ModAbVar.l_series_data`). *)
  type l_series_data = ModAbVar.l_series_data

  (* `JZero level` constructs the modular Jacobian `J_0(level)`. *)
  val JZero : int -> abvar

  (* `JOne level` constructs the modular Jacobian `J_1(level)`. *)
  val JOne : int -> abvar

  (* `ModularAbelianVariety (ms, eigSub)` constructs the optimal quotient `A_f`. *)
  val ModularAbelianVariety : ModSym.space * ModSym.subspace -> abvar

  (* `Dimension a` returns `dim(a)`. *)
  val Dimension : abvar -> int

  (* `Level a` returns the ambient modular level `N` of `a`. *)
  val Level : abvar -> int

  (* `IsSimple a` tests whether `a` is simple over `Q`. *)
  val IsSimple : abvar -> bool

  (* `IntegralHomology a` returns a saturated integral basis of `H_1(a, Z)^+`. *)
  val IntegralHomology : abvar -> IntMat.t

  (* `Decomposition a` splits `a` into simple isogeny factors `A_f` with multiplicities. *)
  val Decomposition : abvar -> isogeny_factor list

  (* `HeckeOperator (a, m)` computes the matrix of `T_m` on `a`. *)
  val HeckeOperator : abvar * int -> RatMat.t

  (* `AtkinLehnerOperator (a, q)` computes the Atkin-Lehner involution `W_q` on `a`. *)
  val AtkinLehnerOperator : abvar * int -> RatMat.t

  (* `EndomorphismAlgebraDimension a` returns `dim_Q End_Q^0(a)`. *)
  val EndomorphismAlgebraDimension : abvar -> int

  (* `FrobeniusCardinality (a, ell)` computes `#a(F_ell)` at good prime `ell`. *)
  val FrobeniusCardinality : abvar * int -> IntInf.int

  (* `TorsionMultiple (a, primeBound)` computes a proven upper multiple of `|a(Q)_tors|`. *)
  val TorsionMultiple : abvar * int -> IntInf.int

  (* `TorsionLowerBound a` returns the rational cuspidal torsion lower bound on `|a(Q)_tors|`. *)
  val TorsionLowerBound : abvar -> IntInf.int

  (* `ComponentGroup (a, p)` computes geometric/`F_p` component groups and Tamagawa number `c_p`. *)
  val ComponentGroup : abvar * IntInf.int -> ModSS.component_group_data

  (* `ModularDegree a` computes the exact algebraic modular degree of optimal quotient `a`. *)
  val ModularDegree : abvar -> IntInf.int

  (* `LSeriesData a` returns the analytic conductor, degree, root number, and `LSeries.spec` of `a`. *)
  val LSeriesData : abvar -> l_series_data
end
