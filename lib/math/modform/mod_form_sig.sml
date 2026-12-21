(* Classical modular forms of integer and half-integral weight on `Gamma_0(N)`
   and `Gamma_1(N)` with Nebentypus: trace formula, basis and newform
   eigenbasis decomposition, Hecke operators, Atkin-Lehner involutions, cusps,
   Petersson inner products, period polynomials, Rankin-Cohen brackets,
   Shimura/Kohnen lifts, and modular Galois representations.

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `mfinit`, `mfspace`, `mfdim`, `mfbasis`,
   `mfeigenbasis`, `mfeigensearch`, `mfsplit`, `mfhecke`, `mfheckemat`,
   `mfcoef`, `mfcoefs`, `mfDelta`, `mfEk`, `mfEH`, `mfTheta`, `mfeisenstein`,
   `mffromell`, `mffrometaquo`, `mffromqf`, `mfatkininit`, `mfatkin`,
   `mfatkineigenvalues`, `mfcusps`, `mfnumcusps`, `mfcuspval`, `mfcuspwidth`,
   `mfcuspisregular`, `mfcosets`, `mftocoset`, `mfconductor`, `mfeval`,
   `mfperiodpol`, `mfperiodpolbasis`, `mfpetersson`, `mfderiv`, `mfderivE2`,
   `mfbracket`, `mfmul`, `mfdiv`, `mfpow`, `mflinear`, `mfshift`, `mfbd`,
   `mftonew`, `mftwist`, `mfshimura`, `mfkohnenbasis`, `mfkohnenbijection`,
   `mfkohneneigenbasis`, `mfgaloisprojrep`, `mfgaloistype`, `mftraceform`,
   `mfsturm`, `mfsymbol`, `mfsymboleval`, `mftaylor`, `mftobasis`, `mfembed`,
   `mffields`, `mfparams`, `mfdescribe`, `mfisCM`, `mfisequal`, `mfisetaquo`,
   `mfmanin`, `mfslashexpansion`, `mfsearch`, `lfunmf`; SageMath `ModularForms`. *)
signature MOD_FORM =
sig
  (* ---- Types ---- *)

  (* Subspace selector matching PARI `mfinit` space codes (`0` = cuspidal new, `1` = cuspidal, `2` = old, `3` = Eisenstein, `4` = full). *)
  datatype subspace_kind =
      NewCuspidal
    | Cuspidal
    | OldCuspidal
    | Eisenstein
    | FullSpace
    | DihedralWeight1

  (* Modular form space `M_k(N, chi)` (integer or half-integral weight `k in (1/2)Z`). *)
  type space

  (* Modular form element belonging to a space or constructed directly (`Delta`, `E_k`, eta quotient, theta, etc.). *)
  type form

  (* Precomputed Atkin-Lehner `W_Q` operator data (`mfatkininit`). *)
  type atkin_data

  (* Precomputed modular symbol attached to a modular form (`mfsymbol`). *)
  type mf_symbol

  (* Space parameters `(N, k, chi)` where `k` is a half-integer rational and `chi` is a Dirichlet character. *)
  type params = {
    level : int,
    weight : Rational.t,
    nebentypus : ZnStar.group * ZnStar.dchar
  }

  (* ---- Spaces, dimensions, bases, and eigenforms ---- *)

  (* `dim (p, kind)` computes `dim M_k(N, chi)` (or subspace `kind`) in closed form via Riemann-Roch / trace formula.

     Equivalents: PARI/GP `mfdim`. *)
  val dim : params * subspace_kind -> int

  (* `sturm (p, kind)` returns the Sturm bound `B` such that `f = 0` iff `a_n(f) = 0` for all `n <= B`.

     Equivalents: PARI/GP `mfsturm`. *)
  val sturm : params * subspace_kind -> int

  (* `init (p, kind)` initializes the modular form space `M_k(N, chi)` with its basis and trace-form tables.

     Equivalents: PARI/GP `mfinit`. *)
  val init : params * subspace_kind -> space

  (* `spaceOf (p, kind)` returns the subspace descriptor.

     Equivalents: PARI/GP `mfspace`. *)
  val spaceOf : params * subspace_kind -> space

  (* `basis s` returns a basis of modular forms spanning `s`.

     Equivalents: PARI/GP `mfbasis`. *)
  val basis : space -> form list

  (* `eigenBasis s` decomposes the new cuspidal space `s` into Galois-conjugacy orbits of normalized Hecke eigenforms.

     Equivalents: PARI/GP `mfeigenbasis`. *)
  val eigenBasis : space -> form list

  (* `split (s, dimBoundOpt)` splits `s` into Hecke-irreducible eigenspaces with minimal polynomials.

     Equivalents: PARI/GP `mfsplit`. *)
  val split : space * int option -> {forms : form list, fields : IntPoly.t list}

  (* `toBasis (s, f)` expresses `f` as a coordinate vector in `basis s`.

     Equivalents: PARI/GP `mftobasis`. *)
  val toBasis : space * form -> Rational.t vector option

  (* `params f` returns `(level, weight, nebentypus, fieldPoly)` of `f`.

     Equivalents: PARI/GP `mfparams`. *)
  val params : form -> params * IntPoly.t

  (* `describe f` returns a human-readable description of how `f` was constructed.

     Equivalents: PARI/GP `mfdescribe`. *)
  val describe : form -> string

  (* `fields s` returns the Hecke coefficient field defining polynomials of newforms in `s`.

     Equivalents: PARI/GP `mffields`. *)
  val fields : space -> IntPoly.t list

  (* `embed prec (f, embeddingIdxOpt)` computes complex embeddings of the coefficient field of `f`.

     Equivalents: PARI/GP `mfembed`. *)
  val embed : int -> form * int option -> ComplexBall.t vector

  (* ---- Built-in modular forms and constructors ---- *)

  (* `delta ()` constructs Ramanujan's cusp form `Delta(z) in S_{12}(SL_2(Z))`.

     Equivalents: PARI/GP `mfDelta`. *)
  val delta : unit -> form

  (* `ek k` constructs the normalized Eisenstein series `E_k(z)` for even `k >= 2`.

     Equivalents: PARI/GP `mfEk`. *)
  val ek : int -> form

  (* `eh k` constructs Cohen's half-integral weight Eisenstein series `H_k` (`k in (1/2) + Z`).

     Equivalents: PARI/GP `mfEH`. *)
  val eh : Rational.t -> form

  (* `theta psiOpt` constructs the classical weight-`1/2` (or `3/2`) Jacobi theta series.

     Equivalents: PARI/GP `mfTheta`. *)
  val theta : (ZnStar.group * ZnStar.dchar) option -> form

  (* `eisenstein (k, chi1, chi2)` constructs the Eisenstein series `E_k(chi1, chi2)`.

     Equivalents: PARI/GP `mfeisenstein`. *)
  val eisenstein : int * (ZnStar.group * ZnStar.dchar) * (ZnStar.group * ZnStar.dchar) -> form

  (* `traceForm p` constructs the trace form `Tr M_k(N, chi)`.

     Equivalents: PARI/GP `mftraceform`. *)
  val traceForm : params -> form

  (* `fromEll e` constructs the weight-2 newform attached to elliptic curve `e / Q` by modularity.

     Equivalents: PARI/GP `mffromell`. *)
  val fromEll : Ell.curve_q -> form

  (* `fromEtaQuo pairs` constructs the eta quotient `prod eta(d_i * tau)^{r_i}` from `(d_i, r_i)` pairs.

     Equivalents: PARI/GP `mffrometaquo`. *)
  val fromEtaQuo : (int * int) list -> form

  (* `fromQf (gram, harmonicPolyOpt)` constructs the theta series attached to positive-definite even lattice `gram`.

     Equivalents: PARI/GP `mffromqf`. *)
  val fromQf : IntMat.t * IntPoly.t option -> form

  (* ---- Fourier expansions, Hecke, Atkin-Lehner, cusps, and operations ---- *)

  (* `coef (f, n)` computes the `n`-th Fourier coefficient `a_n(f)` (`n >= 0`).

     Equivalents: PARI/GP `mfcoef`. *)
  val coef : form * int -> RatPoly.t

  (* `coefs (f, n, stepOpt)` returns `[a_0(f), a_1(f), ..., a_n(f)]` (optionally stepping by `step`).

     Equivalents: PARI/GP `mfcoefs`. *)
  val coefs : form * int * int option -> RatPoly.t vector

  (* `hecke (s, f, n)` applies the `n`-th Hecke operator `T_n` to `f in s`.

     Equivalents: PARI/GP `mfhecke`. *)
  val hecke : space * form * int -> form

  (* `heckeMat (s, n)` computes the matrix of Hecke operator `T_n` on `basis s`.

     Equivalents: PARI/GP `mfheckemat`. *)
  val heckeMat : space * int -> RatMat.t

  (* `atkinInit (s, q)` precomputes the Atkin-Lehner involution `W_q` on `s` (`q || N`).

     Equivalents: PARI/GP `mfatkininit`. *)
  val atkinInit : space * int -> atkin_data

  (* `atkin (atkinData, f)` applies `W_q` to `f`.

     Equivalents: PARI/GP `mfatkin`. *)
  val atkin : atkin_data * form -> form

  (* `atkinEigenvalues (s, q)` computes the Atkin-Lehner eigenvalues on newforms of `s` at `q || N`.

     Equivalents: PARI/GP `mfatkineigenvalues`. *)
  val atkinEigenvalues : space * int -> ComplexBall.t vector list

  (* `cusps level` lists all inequivalent cusps of `Gamma_0(level)` as rationals (with `NONE` = `oo`).

     Equivalents: PARI/GP `mfcusps`. *)
  val cusps : int -> Rational.t option list

  (* `numCusps level` returns the exact number of cusps of `Gamma_0(level)`.

     Equivalents: PARI/GP `mfnumcusps`. *)
  val numCusps : int -> int

  (* `cuspWidth (level, cusp)` computes the width of `cusp` on `Gamma_0(level)`.

     Equivalents: PARI/GP `mfcuspwidth`. *)
  val cuspWidth : int * Rational.t option -> int

  (* `cuspIsRegular (p, cusp)` tests whether `cusp` is regular for `(N, k, chi)`.

     Equivalents: PARI/GP `mfcuspisregular`. *)
  val cuspIsRegular : params * Rational.t option -> bool

  (* `cuspVal (s, f, cusp)` computes the order of vanishing of `f` at `cusp`.

     Equivalents: PARI/GP `mfcuspval`. *)
  val cuspVal : space * form * Rational.t option -> Rational.t

  (* `cosets level` returns right coset representatives of `Gamma_0(level)` in `SL_2(Z)`.

     Equivalents: PARI/GP `mfcosets`. *)
  val cosets : int -> Qfb.sl2 vector

  (* `toCoset (level, m)` decomposes `m in SL_2(Z)` as `gamma * r` where `gamma in Gamma_0(level)` and `r` is a coset rep.

     Equivalents: PARI/GP `mftocoset`. *)
  val toCoset : int * Qfb.sl2 -> Qfb.sl2 * int

  (* `conductor (s, f)` computes the minimal level of modular form `f`.

     Equivalents: PARI/GP `mfconductor`. *)
  val conductor : space * form -> int

  (* `linear (forms, coeffs)` forms the linear combination `sum coeffs_i * forms_i`.

     Equivalents: PARI/GP `mflinear`. *)
  val linear : form list * Rational.t list -> form

  (* `mul (f1, f2)` multiplies modular forms `f1` and `f2`.

     Equivalents: PARI/GP `mfmul`. *)
  val mul : form * form -> form

  (* `divF (f1, f2)` divides modular form `f1` by `f2` when holomorphic/meromorphic.

     Equivalents: PARI/GP `mfdiv`. *)
  val divF : form * form -> form

  (* `pow (f, n)` computes `f^n` (`n >= 0`).

     Equivalents: PARI/GP `mfpow`. *)
  val pow : form * int -> form

  (* `shift (f, m)` shifts the `q`-expansion by `q^m` (dividing by `q^m` when `m < 0`).

     Equivalents: PARI/GP `mfshift`. *)
  val shift : form * int -> form

  (* `bd (f, d)` applies the degeneracy operator `B_d(f)(tau) = f(d * tau)`.

     Equivalents: PARI/GP `mfbd`. *)
  val bd : form * int -> form

  (* `deriv (f, order)` applies the Ramanujan `theta = q d/dq` operator `order` times.

     Equivalents: PARI/GP `mfderiv`. *)
  val deriv : form * int -> form

  (* `derivE2 (f, order)` applies the Serre derivative `partial_k = q d/dq - (k/12)*E_2` `order` times.

     Equivalents: PARI/GP `mfderivE2`. *)
  val derivE2 : form * int -> form

  (* `bracket (f1, f2, m)` computes the `m`-th Rankin-Cohen bracket `[f1, f2]_m`.

     Equivalents: PARI/GP `mfbracket`. *)
  val bracket : form * form * int -> form

  (* `toNew (s, f)` expresses `f` as a sum of `B_d(g)` for newforms `g` of levels dividing `N`.

     Equivalents: PARI/GP `mftonew`. *)
  val toNew : space * form -> (int * form) list

  (* `twist (f, disc)` twists `f` by the Kronecker character `(disc / .)`.

     Equivalents: PARI/GP `mftwist`. *)
  val twist : form * IntInf.int -> form

  (* ---- Analytic evaluation, Petersson, Shimura/Kohnen, Galois reps, and search ---- *)

  (* `eval prec (s, f, tau)` numerically evaluates `f(tau)` at `tau` in the upper half-plane.

     Equivalents: PARI/GP `mfeval`. *)
  val eval : int -> space * form * ComplexBall.t -> ComplexBall.t

  (* `slashExpansion (s, f, m, nTerms)` computes the Fourier expansion of `(f |_k m)(tau)` at cusp `m(oo)`.

     Equivalents: PARI/GP `mfslashexpansion`. *)
  val slashExpansion : space * form * Qfb.sl2 * int -> ComplexBall.t vector

  (* `symbol (s, f)` attaches a modular symbol evaluator to cusp form `f`.

     Equivalents: PARI/GP `mfsymbol`. *)
  val symbol : space * form -> mf_symbol

  (* `symbolEval prec (sym, cusp1, cusp2)` integrates `f` between cusps `cusp1` and `cusp2`.

     Equivalents: PARI/GP `mfsymboleval`. *)
  val symbolEval : int -> mf_symbol * Rational.t option * Rational.t option -> ComplexBall.t

  (* `periodPol prec (sym, parityOpt)` computes the period polynomial of cusp form `f`.

     Equivalents: PARI/GP `mfperiodpol`. *)
  val periodPol : int -> mf_symbol * int option -> ComplexBall.t PolyCtx.poly

  (* `periodPolBasis (weight, parityOpt)` computes a basis of period polynomials for weight `weight` on `SL_2(Z)`.

     Equivalents: PARI/GP `mfperiodpolbasis`. *)
  val periodPolBasis : int * int option -> RatPoly.t list

  (* `petersson prec (sym1, sym2)` computes the Petersson inner product `<f1, f2>`.

     Equivalents: PARI/GP `mfpetersson`. *)
  val petersson : int -> mf_symbol * mf_symbol -> ComplexBall.t

  (* `manin sym` computes the Manin period constants `(omega^+, omega^-)`.

     Equivalents: PARI/GP `mfmanin`. *)
  val manin : int -> mf_symbol -> ComplexBall.t * ComplexBall.t

  (* `taylor prec (f, tau0, order)` computes the Taylor expansion of `f` around `tau0` in the upper half-plane.

     Equivalents: PARI/GP `mftaylor`. *)
  val taylor : int -> form * ComplexBall.t * int -> ComplexBall.t vector

  (* `shimura (s, f, disc)` computes the Shimura lift of half-integral weight form `f` at squarefree `disc`.

     Equivalents: PARI/GP `mfshimura`. *)
  val shimura : space * form * IntInf.int -> space * form

  (* `kohnenBasis s` computes a basis of the Kohnen plus-space `S_{k+1/2}^+(4N, chi)`.

     Equivalents: PARI/GP `mfkohnenbasis`. *)
  val kohnenBasis : space -> form list

  (* `kohnenEigenBasis (s, plusBasis)` computes the Hecke eigenbasis of the Kohnen plus-space.

     Equivalents: PARI/GP `mfkohneneigenbasis`. *)
  val kohnenEigenBasis : space * form list -> form list

  (* `kohnenBijection s` computes the explicit Shimura-Shintani matrix isomorphism between Kohnen plus-space and `S_{2k}^{new}(N)`.

     Equivalents: PARI/GP `mfkohnenbijection`. *)
  val kohnenBijection : space -> RatMat.t

  (* `galoisType (s, f)` determines the projective image type (`D_n`, `A_4`, `S_4`, `A_5`) of a weight-1 eigenform `f`.

     Equivalents: PARI/GP `mfgaloistype`. *)
  val galoisType : space * form -> string

  (* `galoisProjRep (s, f)` computes a defining polynomial of the projective Galois field of weight-1 form `f`.

     Equivalents: PARI/GP `mfgaloisprojrep`. *)
  val galoisProjRep : space * form -> IntPoly.t

  (* `isCm f` returns `SOME D` if newform `f` has complex multiplication by discriminant `D < 0`, else `NONE`.

     Equivalents: PARI/GP `mfisCM`. *)
  val isCm : form -> IntInf.int option

  (* `isEqual (f1, f2)` checks exact equality of two modular forms using the Sturm bound.

     Equivalents: PARI/GP `mfisequal`. *)
  val isEqual : form * form -> bool

  (* `isEtaQuo f` returns `SOME pairs` if `f` is an eta quotient, else `NONE`.

     Equivalents: PARI/GP `mfisetaquo`. *)
  val isEtaQuo : form -> (int * int) list option

  (* `search (p, maxDim)` searches for newforms matching space parameters `p`.

     Equivalents: PARI/GP `mfsearch`. *)
  val search : params * int -> form list

  (* `eigenSearch (p, apConstraints)` searches for newforms matching prescribed Fourier coefficients `[(p_i, a_{p_i})]`.

     Equivalents: PARI/GP `mfeigensearch`. *)
  val eigenSearch : params * (int * IntInf.int) list -> form list

  (* `lSeriesSpec (s, f)` builds the `LSeries.spec` of `L(f, s)` for newform `f`.

     Equivalents: PARI/GP `lfunmf`. *)
  val lSeriesSpec : space * form -> LSeries.spec
end
