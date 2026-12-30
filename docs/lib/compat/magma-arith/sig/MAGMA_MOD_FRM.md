# signature MAGMA_MOD_FRM

[Magma V2.30 Arithmetic Geometry, Quaternion Orders, and Modular Forms Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_MOD_FRM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 84 of 84 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/arith/magma\_modform\_sig.sml](../../../../../lib/compat/magma/arith/magma_modform_sig.sml) |

## Synopsis

```sml
signature MAGMA_MOD_FRM
structure MagmaModFrm :> MAGMA_MOD_FRM where type space = ModForm.space and type form = ModForm.form and type atkin_data = ModForm.atkin_data and type mf_symbol = ModForm.mf_symbol and type half_space = ModFormExt.half_space
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaModFrm`](../str/MagmaModFrm.md) | Magma V2.30 typed compatibility facades for Modular Forms (`H144`), Modular Symbols (`H145`), Brandt Modules (`H146`), Supersingular Divisors on Modular Curves (`H147`), and Modular Abelian Varieties (`H148`). | [lib/compat/magma/arith/magma\_modform.sml](../../../../../lib/compat/magma/arith/magma_modform.sml) |

Magma V2.30 Modular Forms compatibility facade (`H144`).

**Equivalents** Magma V2.30 `H144` ([`ModularForms`](#val-modularforms), [`Dimension`](#val-dimension), [`SturmBound`](#val-sturmbound),
[`Basis`](#val-basis), [`Newforms`](#val-newforms), [`Delta`](#val-delta), [`EisensteinSeries`](#val-eisensteinseries), [`HeckeOperator`](#val-heckeoperator),
[`AtkinLehnerOperator`](#val-atkinlehneroperator), [`HalfIntegralWeightForms`](#val-halfintegralweightforms), [`KohnenPlusSpace`](#val-kohnenplusspace),
[`ShimuraLift`](#val-shimuralift), [`CohenEisenstein`](#val-coheneisenstein)).

## Contents

[Spaces, dimensions, bases, and eigenforms](#spaces-dimensions-bases-and-eigenforms) &middot;
[Built-in modular forms and constructors](#built-in-modular-forms-and-constructors) &middot;
[Fourier expansions, Hecke, Atkin-Lehner, cusps, and algebraic operations](#fourier-expansions-hecke-atkin-lehner-cusps-and-algebraic-operations) &middot;
[Analytic evaluation, Petersson, periods, Galois reps, and search](#analytic-evaluation-petersson-periods-galois-reps-and-search) &middot;
[Half-integral weight spaces, Kohnen plus-space, and Shimura lift (\`ModFormExt\`)](#half-integral-weight-spaces-kohnen-plus-space-and-shimura-lift-modformext)

## Interface

<pre>
signature MAGMA_MOD_FRM =
sig
  type <a href="#type-subspace_kind">subspace_kind</a> = ModForm.subspace_kind
  type <a href="#type-space">space</a>
  type <a href="#type-form">form</a>
  type <a href="#type-atkin_data">atkin_data</a>
  type <a href="#type-mf_symbol">mf_symbol</a>
  type <a href="#type-params">params</a> = ModForm.params
  type <a href="#type-half_space">half_space</a>
  val <a href="#val-dimension">Dimension</a> : params * subspace_kind -&gt; int
  val <a href="#val-sturmbound">SturmBound</a> : params * subspace_kind -&gt; int
  val <a href="#val-modularforms">ModularForms</a> : params * subspace_kind -&gt; space
  val <a href="#val-spaceof">SpaceOf</a> : params * subspace_kind -&gt; space
  val <a href="#val-basis">Basis</a> : space -&gt; form list
  val <a href="#val-newforms">Newforms</a> : space -&gt; form list
  val <a href="#val-splitspace">SplitSpace</a> : space * int option -&gt; {<a href="#fld-splitspace.forms">forms</a> : form list, <a href="#fld-splitspace.fields">fields</a> : IntPoly.t list}
  val <a href="#val-coordinates">Coordinates</a> : space * form -&gt; Rational.t vector option
  val <a href="#val-parameters">Parameters</a> : form -&gt; params * IntPoly.t
  val <a href="#val-describe">Describe</a> : form -&gt; string
  val <a href="#val-heckefields">HeckeFields</a> : space -&gt; IntPoly.t list
  val <a href="#val-embed">Embed</a> : int -&gt; form * int option -&gt; ComplexBall.t vector
  val <a href="#val-delta">Delta</a> : unit -&gt; form
  val <a href="#val-eisensteinseries">EisensteinSeries</a> : int -&gt; form
  val <a href="#val-coheneisensteinseries">CohenEisensteinSeries</a> : Rational.t -&gt; form
  val <a href="#val-thetaseries">ThetaSeries</a> : (ZnStar.group * ZnStar.dchar) option -&gt; form
  val <a href="#val-eisensteinchi">EisensteinChi</a> : int * (ZnStar.group * ZnStar.dchar) * (ZnStar.group * ZnStar.dchar) -&gt; form
  val <a href="#val-traceform">TraceForm</a> : params -&gt; form
  val <a href="#val-newformfromellipticcurve">NewformFromEllipticCurve</a> : Ell.curve_q -&gt; form
  val <a href="#val-etaquotient">EtaQuotient</a> : (int * int) list -&gt; form
  val <a href="#val-thetaseriesfromgram">ThetaSeriesFromGram</a> : IntMat.t * IntPoly.t option -&gt; form
  val <a href="#val-coefficient">Coefficient</a> : form * int -&gt; RatPoly.t
  val <a href="#val-qexpansioncoefficients">qExpansionCoefficients</a> : form * int * int option -&gt; RatPoly.t vector
  val <a href="#val-heckeoperator">HeckeOperator</a> : space * form * int -&gt; form
  val <a href="#val-heckematrix">HeckeMatrix</a> : space * int -&gt; RatMat.t
  val <a href="#val-atkinlehnerinit">AtkinLehnerInit</a> : space * int -&gt; atkin_data
  val <a href="#val-atkinlehneroperator">AtkinLehnerOperator</a> : atkin_data * form -&gt; form
  val <a href="#val-atkinlehnereigenvalues">AtkinLehnerEigenvalues</a> : space * int -&gt; ComplexBall.t vector list
  val <a href="#val-cusps">Cusps</a> : int -&gt; Rational.t option list
  val <a href="#val-numberofcusps">NumberOfCusps</a> : int -&gt; int
  val <a href="#val-cuspwidth">CuspWidth</a> : int * Rational.t option -&gt; int
  val <a href="#val-isregularcusp">IsRegularCusp</a> : params * Rational.t option -&gt; bool
  val <a href="#val-cuspvaluation">CuspValuation</a> : space * form * Rational.t option -&gt; Rational.t
  val <a href="#val-cosets">Cosets</a> : int -&gt; Qfb.sl2 vector
  val <a href="#val-tocoset">ToCoset</a> : int * Qfb.sl2 -&gt; Qfb.sl2 * int
  val <a href="#val-conductor">Conductor</a> : space * form -&gt; int
  val <a href="#val-linearcombination">LinearCombination</a> : form list * Rational.t list -&gt; form
  val <a href="#val-mul">Mul</a> : form * form -&gt; form
  val <a href="#val-quotient">Quotient</a> : form * form -&gt; form
  val <a href="#val-pow">Pow</a> : form * int -&gt; form
  val <a href="#val-shift">Shift</a> : form * int -&gt; form
  val <a href="#val-degeneracyoperator">DegeneracyOperator</a> : form * int -&gt; form
  val <a href="#val-thetaderivative">ThetaDerivative</a> : form * int -&gt; form
  val <a href="#val-serrederivative">SerreDerivative</a> : form * int -&gt; form
  val <a href="#val-rankincohenbracket">RankinCohenBracket</a> : form * form * int -&gt; form
  val <a href="#val-tonewforms">ToNewforms</a> : space * form -&gt; (int * form) list
  val <a href="#val-twist">Twist</a> : form * IntInf.int -&gt; form
  val <a href="#val-evaluate">Evaluate</a> : int -&gt; space * form * ComplexBall.t -&gt; ComplexBall.t
  val <a href="#val-slashexpansion">SlashExpansion</a> : space * form * Qfb.sl2 * int -&gt; ComplexBall.t vector
  val <a href="#val-modularsymbolofform">ModularSymbolOfForm</a> : space * form -&gt; mf_symbol
  val <a href="#val-evaluatesymbol">EvaluateSymbol</a> : int -&gt; mf_symbol * Rational.t option * Rational.t option -&gt; ComplexBall.t
  val <a href="#val-periodpolynomial">PeriodPolynomial</a> : int -&gt; mf_symbol * int option -&gt; ComplexBall.t PolyCtx.poly
  val <a href="#val-periodpolynomialbasis">PeriodPolynomialBasis</a> : int * int option -&gt; RatPoly.t list
  val <a href="#val-peterssoninnerproduct">PeterssonInnerProduct</a> : int -&gt; mf_symbol * mf_symbol -&gt; ComplexBall.t
  val <a href="#val-maninperiods">ManinPeriods</a> : int -&gt; mf_symbol -&gt; ComplexBall.t * ComplexBall.t
  val <a href="#val-taylorexpansion">TaylorExpansion</a> : int -&gt; form * ComplexBall.t * int -&gt; ComplexBall.t vector
  val <a href="#val-shimuraliftclassical">ShimuraLiftClassical</a> : space * form * IntInf.int -&gt; space * form
  val <a href="#val-kohnenbasisclassical">KohnenBasisClassical</a> : space -&gt; form list
  val <a href="#val-kohneneigenbasisclassical">KohnenEigenBasisClassical</a> : space * form list -&gt; form list
  val <a href="#val-kohnenbijection">KohnenBijection</a> : space -&gt; RatMat.t
  val <a href="#val-galoistype">GaloisType</a> : space * form -&gt; string
  val <a href="#val-galoisprojrep">GaloisProjRep</a> : space * form -&gt; IntPoly.t
  val <a href="#val-hascm">HasCM</a> : form -&gt; bool * IntInf.int option
  val <a href="#val-isequal">IsEqual</a> : form * form -&gt; bool
  val <a href="#val-isetaquotient">IsEtaQuotient</a> : form -&gt; bool * (int * int) list option
  val <a href="#val-search">Search</a> : params * int -&gt; form list
  val <a href="#val-eigensearch">EigenSearch</a> : params * (int * IntInf.int) list -&gt; form list
  val <a href="#val-lseriesspec">LSeriesSpec</a> : space * form -&gt; LSeries.spec
  val <a href="#val-halfintegralweightforms">HalfIntegralWeightForms</a> : {
    <a href="#fld-halfintegralweightforms.level4n">level4N</a> : int,
    <a href="#fld-halfintegralweightforms.twoweight">twoWeight</a> : int,
    <a href="#fld-halfintegralweightforms.nebentypusopt">nebentypusOpt</a> : (ZnStar.group * ZnStar.dchar) option,
    <a href="#fld-halfintegralweightforms.cuspidal">cuspidal</a> : bool
  } -&gt; half_space
  val <a href="#val-halfweightdimension">HalfWeightDimension</a> : half_space -&gt; int
  val <a href="#val-halfweightbasis">HalfWeightBasis</a> : half_space -&gt; form list
  val <a href="#val-jacobitheta">JacobiTheta</a> : unit -&gt; form
  val <a href="#val-coheneisenstein">CohenEisenstein</a> : int -&gt; form
  val <a href="#val-kohnenplusdimension">KohnenPlusDimension</a> : {<a href="#fld-kohnenplusdimension.level4n">level4N</a> : int, <a href="#fld-kohnenplusdimension.twoweight">twoWeight</a> : int, <a href="#fld-kohnenplusdimension.cuspidal">cuspidal</a> : bool} -&gt; int
  val <a href="#val-kohnenplusspace">KohnenPlusSpace</a> : half_space -&gt; form list
  val <a href="#val-shimuralift">ShimuraLift</a> : half_space * form * IntInf.int -&gt; space * form
  val <a href="#val-shimuracoefficients">ShimuraCoefficients</a> : form * int * IntInf.int * int -&gt; RatPoly.t vector
end
</pre>

### <a name="type-subspace_kind"></a>`subspace_kind`

```sml
type subspace_kind = ModForm.subspace_kind
```

Subspace selector ([`ModForm.subspace_kind`](../../../math/modform/sig/MOD_FORM.md#type-subspace_kind)).

### <a name="type-space"></a>`space`

```sml
type space
```

Modular form space `M_k(N, chi)` ([`ModForm.space`](../../../math/modform/sig/MOD_FORM.md#type-space), refined via `where type`).

### <a name="type-form"></a>`form`

```sml
type form
```

Modular form element ([`ModForm.form`](../../../math/modform/sig/MOD_FORM.md#type-form), refined via `where type`).

### <a name="type-atkin_data"></a>`atkin_data`

```sml
type atkin_data
```

Precomputed Atkin-Lehner operator data ([`ModForm.atkin_data`](../../../math/modform/sig/MOD_FORM.md#type-atkin_data), refined via `where type`).

### <a name="type-mf_symbol"></a>`mf_symbol`

```sml
type mf_symbol
```

Modular symbol attached to a modular form ([`ModForm.mf_symbol`](../../../math/modform/sig/MOD_FORM.md#type-mf_symbol), refined via `where type`).

### <a name="type-params"></a>`params`

```sml
type params = ModForm.params
```

Space parameters `{level, weight, nebentypus}` ([`ModForm.params`](../../../math/modform/sig/MOD_FORM.md#val-params)).

### <a name="type-half_space"></a>`half_space`

```sml
type half_space
```

Half-integral weight modular form space ([`ModFormExt.half_space`](../../../math/modform/sig/MODFORM_EXT.md#type-half_space), refined via `where type`).

## Spaces, dimensions, bases, and eigenforms

### <a name="val-dimension"></a>`Dimension`

```sml
val Dimension : params * subspace_kind -> int
```

`Dimension (p, kind)` computes `dim M_k(N, chi)` (or subspace `kind`).

### <a name="val-sturmbound"></a>`SturmBound`

```sml
val SturmBound : params * subspace_kind -> int
```

`SturmBound (p, kind)` returns the Sturm bound for `(p, kind)`.

### <a name="val-modularforms"></a>`ModularForms`

```sml
val ModularForms : params * subspace_kind -> space
```

`ModularForms (p, kind)` initializes the modular form space `M_k(N, chi)`.

### <a name="val-spaceof"></a>`SpaceOf`

```sml
val SpaceOf : params * subspace_kind -> space
```

`SpaceOf (p, kind)` returns the subspace descriptor.

### <a name="val-basis"></a>`Basis`

```sml
val Basis : space -> form list
```

`Basis s` returns a basis of modular forms spanning `s`.

### <a name="val-newforms"></a>`Newforms`

```sml
val Newforms : space -> form list
```

`Newforms s` decomposes new cuspidal space `s` into normalized Hecke eigenforms.

### <a name="val-splitspace"></a>`SplitSpace`

```sml
val SplitSpace : space * int option -> {forms : form list, fields : IntPoly.t list}
```

`SplitSpace (s, dimBoundOpt)` splits `s` into Hecke-irreducible eigenspaces.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-splitspace.forms"></a>`forms` | `form list` |  |
| <a name="fld-splitspace.fields"></a>`fields` | `IntPoly.t list` |  |

### <a name="val-coordinates"></a>`Coordinates`

```sml
val Coordinates : space * form -> Rational.t vector option
```

`Coordinates (s, f)` expresses `f` as a coordinate vector in `Basis s`.

### <a name="val-parameters"></a>`Parameters`

```sml
val Parameters : form -> params * IntPoly.t
```

`Parameters f` returns `(params, fieldPoly)` of `f`.

### <a name="val-describe"></a>`Describe`

```sml
val Describe : form -> string
```

`Describe f` returns a human-readable description of `f`.

### <a name="val-heckefields"></a>`HeckeFields`

```sml
val HeckeFields : space -> IntPoly.t list
```

`HeckeFields s` returns the Hecke coefficient field polynomials of newforms in `s`.

### <a name="val-embed"></a>`Embed`

```sml
val Embed : int -> form * int option -> ComplexBall.t vector
```

`Embed prec (f, embeddingIdxOpt)` computes complex embeddings of the coefficient field of `f`.

## Built-in modular forms and constructors

### <a name="val-delta"></a>`Delta`

```sml
val Delta : unit -> form
```

`Delta ()` constructs Ramanujan's cusp form `Delta(z)`.

### <a name="val-eisensteinseries"></a>`EisensteinSeries`

```sml
val EisensteinSeries : int -> form
```

`EisensteinSeries k` constructs the normalized Eisenstein series `E_k(z)`.

### <a name="val-coheneisensteinseries"></a>`CohenEisensteinSeries`

```sml
val CohenEisensteinSeries : Rational.t -> form
```

`CohenEisensteinSeries k` constructs Cohen's half-integral weight Eisenstein series `H_k`.

### <a name="val-thetaseries"></a>`ThetaSeries`

```sml
val ThetaSeries : (ZnStar.group * ZnStar.dchar) option -> form
```

`ThetaSeries psiOpt` constructs the classical weight-`1/2` or `3/2` theta series.

### <a name="val-eisensteinchi"></a>`EisensteinChi`

```sml
val EisensteinChi : int * (ZnStar.group * ZnStar.dchar) * (ZnStar.group * ZnStar.dchar) -> form
```

`EisensteinChi (k, chi1, chi2)` constructs `E_k(chi1, chi2)`.

### <a name="val-traceform"></a>`TraceForm`

```sml
val TraceForm : params -> form
```

`TraceForm p` constructs the trace form `Tr M_k(N, chi)`.

### <a name="val-newformfromellipticcurve"></a>`NewformFromEllipticCurve`

```sml
val NewformFromEllipticCurve : Ell.curve_q -> form
```

`NewformFromEllipticCurve e` constructs the weight-2 newform attached to `e / Q`.

### <a name="val-etaquotient"></a>`EtaQuotient`

```sml
val EtaQuotient : (int * int) list -> form
```

`EtaQuotient pairs` constructs the eta quotient `prod eta(d_i * tau)^{r_i}`.

### <a name="val-thetaseriesfromgram"></a>`ThetaSeriesFromGram`

```sml
val ThetaSeriesFromGram : IntMat.t * IntPoly.t option -> form
```

`ThetaSeriesFromGram (gram, harmonicPolyOpt)` constructs the theta series of even lattice `gram`.

## Fourier expansions, Hecke, Atkin-Lehner, cusps, and algebraic operations

### <a name="val-coefficient"></a>`Coefficient`

```sml
val Coefficient : form * int -> RatPoly.t
```

`Coefficient (f, n)` returns the `n`\-th Fourier coefficient `a_n(f)`.

### <a name="val-qexpansioncoefficients"></a>`qExpansionCoefficients`

```sml
val qExpansionCoefficients : form * int * int option -> RatPoly.t vector
```

`qExpansionCoefficients (f, n, stepOpt)` returns `[a_0(f), ..., a_n(f)]`.

### <a name="val-heckeoperator"></a>`HeckeOperator`

```sml
val HeckeOperator : space * form * int -> form
```

`HeckeOperator (s, f, n)` applies Hecke operator `T_n` to `f in s`.

### <a name="val-heckematrix"></a>`HeckeMatrix`

```sml
val HeckeMatrix : space * int -> RatMat.t
```

`HeckeMatrix (s, n)` computes the matrix of `T_n` on `Basis s`.

### <a name="val-atkinlehnerinit"></a>`AtkinLehnerInit`

```sml
val AtkinLehnerInit : space * int -> atkin_data
```

`AtkinLehnerInit (s, q)` precomputes Atkin-Lehner involution `W_q` on `s`.

### <a name="val-atkinlehneroperator"></a>`AtkinLehnerOperator`

```sml
val AtkinLehnerOperator : atkin_data * form -> form
```

`AtkinLehnerOperator (atkinData, f)` applies `W_q` to `f`.

### <a name="val-atkinlehnereigenvalues"></a>`AtkinLehnerEigenvalues`

```sml
val AtkinLehnerEigenvalues : space * int -> ComplexBall.t vector list
```

`AtkinLehnerEigenvalues (s, q)` computes Atkin-Lehner eigenvalues on newforms of `s`.

### <a name="val-cusps"></a>`Cusps`

```sml
val Cusps : int -> Rational.t option list
```

`Cusps level` lists all inequivalent cusps of `Gamma_0(level)`.

### <a name="val-numberofcusps"></a>`NumberOfCusps`

```sml
val NumberOfCusps : int -> int
```

`NumberOfCusps level` returns the number of cusps of `Gamma_0(level)`.

### <a name="val-cuspwidth"></a>`CuspWidth`

```sml
val CuspWidth : int * Rational.t option -> int
```

`CuspWidth (level, cusp)` returns the width of `cusp` on `Gamma_0(level)`.

### <a name="val-isregularcusp"></a>`IsRegularCusp`

```sml
val IsRegularCusp : params * Rational.t option -> bool
```

`IsRegularCusp (p, cusp)` tests whether `cusp` is regular for `p`.

### <a name="val-cuspvaluation"></a>`CuspValuation`

```sml
val CuspValuation : space * form * Rational.t option -> Rational.t
```

`CuspValuation (s, f, cusp)` computes the order of vanishing of `f` at `cusp`.

### <a name="val-cosets"></a>`Cosets`

```sml
val Cosets : int -> Qfb.sl2 vector
```

`Cosets level` returns right coset representatives of `Gamma_0(level)` in `SL_2(Z)`.

### <a name="val-tocoset"></a>`ToCoset`

```sml
val ToCoset : int * Qfb.sl2 -> Qfb.sl2 * int
```

`ToCoset (level, m)` decomposes `m in SL_2(Z)` as `gamma * r`.

### <a name="val-conductor"></a>`Conductor`

```sml
val Conductor : space * form -> int
```

`Conductor (s, f)` computes the minimal level of modular form `f`.

### <a name="val-linearcombination"></a>`LinearCombination`

```sml
val LinearCombination : form list * Rational.t list -> form
```

`LinearCombination (forms, coeffs)` forms `sum coeffs_i * forms_i`.

### <a name="val-mul"></a>`Mul`

```sml
val Mul : form * form -> form
```

`Mul (f1, f2)` multiplies modular forms `f1` and `f2`.

### <a name="val-quotient"></a>`Quotient`

```sml
val Quotient : form * form -> form
```

`Quotient (f1, f2)` divides modular form `f1` by `f2`.

### <a name="val-pow"></a>`Pow`

```sml
val Pow : form * int -> form
```

`Pow (f, n)` computes `f^n`.

### <a name="val-shift"></a>`Shift`

```sml
val Shift : form * int -> form
```

`Shift (f, m)` shifts the `q`\-expansion by `q^m`.

### <a name="val-degeneracyoperator"></a>`DegeneracyOperator`

```sml
val DegeneracyOperator : form * int -> form
```

`DegeneracyOperator (f, d)` applies `B_d(f)(tau) = f(d * tau)`.

### <a name="val-thetaderivative"></a>`ThetaDerivative`

```sml
val ThetaDerivative : form * int -> form
```

`ThetaDerivative (f, k)` applies Ramanujan's `q d/dq` operator `k` times.

### <a name="val-serrederivative"></a>`SerreDerivative`

```sml
val SerreDerivative : form * int -> form
```

`SerreDerivative (f, k)` applies the Serre derivative `k` times.

### <a name="val-rankincohenbracket"></a>`RankinCohenBracket`

```sml
val RankinCohenBracket : form * form * int -> form
```

`RankinCohenBracket (f1, f2, m)` computes the `m`\-th Rankin-Cohen bracket `[f1, f2]_m`.

### <a name="val-tonewforms"></a>`ToNewforms`

```sml
val ToNewforms : space * form -> (int * form) list
```

`ToNewforms (s, f)` decomposes `f` into `B_d(g)` over newforms `g`.

### <a name="val-twist"></a>`Twist`

```sml
val Twist : form * IntInf.int -> form
```

`Twist (f, disc)` twists `f` by Kronecker character `(disc / .)`.

## Analytic evaluation, Petersson, periods, Galois reps, and search

### <a name="val-evaluate"></a>`Evaluate`

```sml
val Evaluate : int -> space * form * ComplexBall.t -> ComplexBall.t
```

`Evaluate prec (s, f, tau)` numerically evaluates `f(tau)` at `prec` bits.

### <a name="val-slashexpansion"></a>`SlashExpansion`

```sml
val SlashExpansion : space * form * Qfb.sl2 * int -> ComplexBall.t vector
```

`SlashExpansion (s, f, m, nTerms)` computes the Fourier expansion of `(f |_k m)`.

### <a name="val-modularsymbolofform"></a>`ModularSymbolOfForm`

```sml
val ModularSymbolOfForm : space * form -> mf_symbol
```

`ModularSymbolOfForm (s, f)` attaches a modular symbol evaluator to cusp form `f`.

### <a name="val-evaluatesymbol"></a>`EvaluateSymbol`

```sml
val EvaluateSymbol : int -> mf_symbol * Rational.t option * Rational.t option -> ComplexBall.t
```

`EvaluateSymbol prec (sym, c1, c2)` integrates `f` between cusps `c1` and `c2`.

### <a name="val-periodpolynomial"></a>`PeriodPolynomial`

```sml
val PeriodPolynomial : int -> mf_symbol * int option -> ComplexBall.t PolyCtx.poly
```

`PeriodPolynomial prec (sym, parityOpt)` computes the period polynomial of `sym`.

### <a name="val-periodpolynomialbasis"></a>`PeriodPolynomialBasis`

```sml
val PeriodPolynomialBasis : int * int option -> RatPoly.t list
```

`PeriodPolynomialBasis (weight, parityOpt)` returns a basis of period polynomials for `SL_2(Z)`.

### <a name="val-peterssoninnerproduct"></a>`PeterssonInnerProduct`

```sml
val PeterssonInnerProduct : int -> mf_symbol * mf_symbol -> ComplexBall.t
```

`PeterssonInnerProduct prec (sym1, sym2)` computes `<f1, f2>`.

### <a name="val-maninperiods"></a>`ManinPeriods`

```sml
val ManinPeriods : int -> mf_symbol -> ComplexBall.t * ComplexBall.t
```

`ManinPeriods prec sym` computes Manin period constants `(omega^+, omega^-)`.

### <a name="val-taylorexpansion"></a>`TaylorExpansion`

```sml
val TaylorExpansion : int -> form * ComplexBall.t * int -> ComplexBall.t vector
```

`TaylorExpansion prec (f, tau0, k)` computes the Taylor expansion of `f` around `tau0`.

### <a name="val-shimuraliftclassical"></a>`ShimuraLiftClassical`

```sml
val ShimuraLiftClassical : space * form * IntInf.int -> space * form
```

`ShimuraLiftClassical (s, f, disc)` computes the Shimura lift via [`ModForm.shimura`](../../../math/modform/sig/MOD_FORM.md#val-shimura).

### <a name="val-kohnenbasisclassical"></a>`KohnenBasisClassical`

```sml
val KohnenBasisClassical : space -> form list
```

`KohnenBasisClassical s` computes a basis of the Kohnen plus-space via [`ModForm.kohnenBasis`](../../../math/modform/sig/MOD_FORM.md#val-kohnenbasis).

### <a name="val-kohneneigenbasisclassical"></a>`KohnenEigenBasisClassical`

```sml
val KohnenEigenBasisClassical : space * form list -> form list
```

`KohnenEigenBasisClassical (s, plusBasis)` computes the Kohnen plus-space eigenbasis.

### <a name="val-kohnenbijection"></a>`KohnenBijection`

```sml
val KohnenBijection : space -> RatMat.t
```

`KohnenBijection s` computes the Shimura-Shintani bijection matrix.

### <a name="val-galoistype"></a>`GaloisType`

```sml
val GaloisType : space * form -> string
```

`GaloisType (s, f)` determines the projective Galois image type of weight-1 `f`.

### <a name="val-galoisprojrep"></a>`GaloisProjRep`

```sml
val GaloisProjRep : space * form -> IntPoly.t
```

`GaloisProjRep (s, f)` computes the projective Galois field polynomial of weight-1 `f`.

### <a name="val-hascm"></a>`HasCM`

```sml
val HasCM : form -> bool * IntInf.int option
```

`HasCM f` returns `(true, SOME D)` if newform `f` has CM by `D < 0`, else `(false, NONE)`.

### <a name="val-isequal"></a>`IsEqual`

```sml
val IsEqual : form * form -> bool
```

`IsEqual (f1, f2)` checks exact equality of two modular forms via the Sturm bound.

### <a name="val-isetaquotient"></a>`IsEtaQuotient`

```sml
val IsEtaQuotient : form -> bool * (int * int) list option
```

`IsEtaQuotient f` returns `(true, SOME pairs)` if `f` is an eta quotient, else `(false, NONE)`.

### <a name="val-search"></a>`Search`

```sml
val Search : params * int -> form list
```

`Search (p, maxDim)` searches for newforms matching space parameters `p`.

### <a name="val-eigensearch"></a>`EigenSearch`

```sml
val EigenSearch : params * (int * IntInf.int) list -> form list
```

`EigenSearch (p, apConstraints)` searches for newforms matching Fourier constraints.

### <a name="val-lseriesspec"></a>`LSeriesSpec`

```sml
val LSeriesSpec : space * form -> LSeries.spec
```

`LSeriesSpec (s, f)` builds the [`LSeries.spec`](../../../math/realinf/sig/L_SERIES.md#type-spec) of `L(f, s)`.

## Half-integral weight spaces, Kohnen plus-space, and Shimura lift (\`ModFormExt\`)

### <a name="val-halfintegralweightforms"></a>`HalfIntegralWeightForms`

```sml
val HalfIntegralWeightForms : {
  level4N : int,
  twoWeight : int,
  nebentypusOpt : (ZnStar.group * ZnStar.dchar) option,
  cuspidal : bool
} -> half_space
```

`HalfIntegralWeightForms spec` initializes `M_{twoWeight/2}(Gamma_0(level4N), chi)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-halfintegralweightforms.level4n"></a>`level4N` | `int` |  |
| <a name="fld-halfintegralweightforms.twoweight"></a>`twoWeight` | `int` |  |
| <a name="fld-halfintegralweightforms.nebentypusopt"></a>`nebentypusOpt` | `(ZnStar.group * ZnStar.dchar) option` |  |
| <a name="fld-halfintegralweightforms.cuspidal"></a>`cuspidal` | `bool` |  |

### <a name="val-halfweightdimension"></a>`HalfWeightDimension`

```sml
val HalfWeightDimension : half_space -> int
```

`HalfWeightDimension hs` returns the exact dimension of half-integral weight space `hs`.

### <a name="val-halfweightbasis"></a>`HalfWeightBasis`

```sml
val HalfWeightBasis : half_space -> form list
```

`HalfWeightBasis hs` returns a basis of [`form`](#type-form) spanning `hs`.

### <a name="val-jacobitheta"></a>`JacobiTheta`

```sml
val JacobiTheta : unit -> form
```

`JacobiTheta ()` returns the classical weight-`1/2` Jacobi theta series.

### <a name="val-coheneisenstein"></a>`CohenEisenstein`

```sml
val CohenEisenstein : int -> form
```

`CohenEisenstein twoWeight` constructs Cohen's half-integral Eisenstein series `H_{twoWeight/2}`.

### <a name="val-kohnenplusdimension"></a>`KohnenPlusDimension`

```sml
val KohnenPlusDimension : {level4N : int, twoWeight : int, cuspidal : bool} -> int
```

`KohnenPlusDimension spec` computes the exact dimension of the Kohnen plus-space.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-kohnenplusdimension.level4n"></a>`level4N` | `int` |  |
| <a name="fld-kohnenplusdimension.twoweight"></a>`twoWeight` | `int` |  |
| <a name="fld-kohnenplusdimension.cuspidal"></a>`cuspidal` | `bool` |  |

### <a name="val-kohnenplusspace"></a>`KohnenPlusSpace`

```sml
val KohnenPlusSpace : half_space -> form list
```

`KohnenPlusSpace hs` computes a basis of the Kohnen plus-space inside `hs`.

### <a name="val-shimuralift"></a>`ShimuraLift`

```sml
val ShimuraLift : half_space * form * IntInf.int -> space * form
```

`ShimuraLift (hs, f, disc)` computes the Shimura lift of `f in hs` at squarefree `disc`.

### <a name="val-shimuracoefficients"></a>`ShimuraCoefficients`

```sml
val ShimuraCoefficients : form * int * IntInf.int * int -> RatPoly.t vector
```

`ShimuraCoefficients (f, twoWeight, disc, maxN)` directly computes `[b_1, ..., b_maxN]` of the Shimura lift.

---

<sub>Generated by runedoc from lib/compat/magma/arith/magma\_modform\_sig.sml; do not edit.</sub>
