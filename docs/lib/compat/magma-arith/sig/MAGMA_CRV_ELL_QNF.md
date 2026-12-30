# signature MAGMA_CRV_ELL_QNF

[Magma V2.30 Arithmetic Geometry, Quaternion Orders, and Modular Forms Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_CRV_ELL_QNF**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 98 of 98 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/arith/magma\_crv\_ell\_sig.sml](../../../../../lib/compat/magma/arith/magma_crv_ell_sig.sml) |

## Synopsis

```sml
signature MAGMA_CRV_ELL_QNF
structure MagmaCrvEllQNF :> MAGMA_CRV_ELL_QNF where type curve_q = Ell.curve_q and type curve_nf = Ell.curve_nf and type rank_ctx = Ell.rank_ctx
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaCrvEllQNF`](../str/MagmaCrvEllQNF.md) | Magma V2.30 typed Elliptic Curves over `Q` and Number Fields compatibility facade (`H133`). | [lib/compat/magma/arith/magma\_crv\_ell.sml](../../../../../lib/compat/magma/arith/magma_crv_ell.sml) |

Magma V2.30 Elliptic Curves over `Q` and Number Fields compatibility facade (`H133`).

**Equivalents** Magma V2.30 `H133` (`EllipticCurve`, [`MinimalModel`](#val-minimalmodel),
`Conductor`, [`LocalInformation`](#val-localinformation), [`TamagawaNumber`](#val-tamagawanumber), [`RootNumber`](#val-rootnumber),
[`TorsionSubgroup`](#val-torsionsubgroup), `TwoIsogenySelmerGroups`, [`TwoDescent`](#val-twodescent), [`ThreeDescent`](#val-threedescent),
[`FourDescent`](#val-fourdescent), [`CasselsTatePairing`](#val-casselstatepairing), [`EightDescent`](#val-eightdescent), [`Saturation`](#val-saturation),
[`IntegralPoints`](#val-integralpoints), [`SIntegralPoints`](#val-sintegralpoints), [`HeegnerPoint`](#val-heegnerpoint), [`Height`](#val-height),
[`HeightPairing`](#val-heightpairing), [`AnalyticRank`](#val-analyticrank), [`ModularDegree`](#val-modulardegree), [`CremonaReference`](#val-cremonareference)).

## Contents

[Curves over \`Q\`: models, reduction, torsion, isogenies, and Frobenius](#curves-over-q-models-reduction-torsion-isogenies-and-frobenius) &middot;
[Formal group, heights, BSD, Heegner points, and p-adic invariants](#formal-group-heights-bsd-heegner-points-and-p-adic-invariants) &middot;
[Higher descents (2/3/4/8), Cassels-Tate, saturation, S-integral points, and Cremona DB](#higher-descents-2348-cassels-tate-saturation-s-integral-points-and-cremona-db) &middot;
[Elliptic curves over number fields \`K\`](#elliptic-curves-over-number-fields-k)

## Interface

<pre>
signature MAGMA_CRV_ELL_QNF =
sig
  type <a href="#type-curve_q">curve_q</a>
  type <a href="#type-curve_nf">curve_nf</a>
  type <a href="#type-rank_ctx">rank_ctx</a>
  type <a href="#type-rank_result">rank_result</a> = Ell.rank_result
  type <a href="#type-local_red">local_red</a> = Ell.local_red
  type <a href="#type-global_red">global_red</a> = Ell.global_red
  type <a href="#type-ell_hook">ell_hook</a> = Ell.ell_hook
  type <a href="#type-db_entry">db_entry</a> = EllDb.entry
  type <a href="#type-lmfdb_entry">lmfdb_entry</a> = EllDescent.lmfdb_entry
  type <a href="#type-lmfdb_hook">lmfdb_hook</a> = EllDescent.lmfdb_hook
  type <a href="#type-binary_quartic">binary_quartic</a> = EllDescent.binary_quartic
  type <a href="#type-ternary_cubic">ternary_cubic</a> = EllDescent.ternary_cubic
  type <a href="#type-quadric_intersection">quadric_intersection</a> = EllDescent.quadric_intersection
  type <a href="#type-two_isogeny_result">two_isogeny_result</a> = EllDescent.two_isogeny_result
  type <a href="#type-two_descent_result">two_descent_result</a> = EllDescent.two_descent_result
  type <a href="#type-three_descent_result">three_descent_result</a> = EllDescent.three_descent_result
  type <a href="#type-four_descent_result">four_descent_result</a> = EllDescent.four_descent_result
  type <a href="#type-cassels_tate_result">cassels_tate_result</a> = EllDescent.cassels_tate_result
  type <a href="#type-eight_descent_result">eight_descent_result</a> = EllDescent.eight_descent_result
  type <a href="#type-saturation_result">saturation_result</a> = EllDescent.saturation_result
  type <a href="#type-integral_points_result">integral_points_result</a> = EllDescent.integral_points_result
  val <a href="#val-ellipticcurveq">EllipticCurveQ</a> : {<a href="#fld-ellipticcurveq.model">model</a> : Rational.t Ell.weierstrass, <a href="#fld-ellipticcurveq.prec">prec</a> : int} -&gt; curve_q
  val <a href="#val-ellipticcurvefromequation">EllipticCurveFromEquation</a> : Rational.t vector * (Rational.t * Rational.t) option -&gt; Rational.t Ell.weierstrass
  val <a href="#val-weierstrassmodel">WeierstrassModel</a> : curve_q -&gt; Rational.t Ell.weierstrass
  val <a href="#val-ordinate">Ordinate</a> : curve_q * Rational.t -&gt; Rational.t list
  val <a href="#val-localinformation">LocalInformation</a> : curve_q * IntInf.int -&gt; local_red
  val <a href="#val-conductorinformation">ConductorInformation</a> : curve_q -&gt; global_red
  val <a href="#val-minimalmodel">MinimalModel</a> : curve_q -&gt; curve_q * Rational.t Ell.change
  val <a href="#val-minimaldiscriminant">MinimalDiscriminant</a> : curve_q -&gt; IntInf.int
  val <a href="#val-integralmodel">IntegralModel</a> : curve_q -&gt; curve_q * Rational.t Ell.change
  val <a href="#val-minimaltwist">MinimalTwist</a> : curve_q -&gt; IntInf.int
  val <a href="#val-tamagawanumber">TamagawaNumber</a> : curve_q * IntInf.int option -&gt; IntInf.int
  val <a href="#val-rootnumber">RootNumber</a> : curve_q * IntInf.int option -&gt; int
  val <a href="#val-quadratictwist">QuadraticTwist</a> : curve_q * IntInf.int -&gt; curve_q
  val <a href="#val-torsionsubgroup">TorsionSubgroup</a> : curve_q -&gt; {<a href="#fld-torsionsubgroup.group">group</a> : AbelianGroup.t, <a href="#fld-torsionsubgroup.gens">gens</a> : Rational.t Ell.point list}
  val <a href="#val-pointorder">PointOrder</a> : curve_q * Rational.t Ell.point -&gt; int option
  val <a href="#val-isdivisible">IsDivisible</a> : curve_q * Rational.t Ell.point * int -&gt; Rational.t Ell.point option
  val <a href="#val-nonsingularmultiple">NonSingularMultiple</a> : curve_q * Rational.t Ell.point * IntInf.int -&gt; int
  val <a href="#val-isisomorphic">IsIsomorphic</a> : curve_q * curve_q -&gt; bool * Rational.t Ell.change option
  val <a href="#val-hascomplexmultiplication">HasComplexMultiplication</a> : curve_q -&gt; bool * IntInf.int option
  val <a href="#val-isogenyclass">IsogenyClass</a> : curve_q -&gt; {<a href="#fld-isogenyclass.curves">curves</a> : curve_q list, <a href="#fld-isogenyclass.degrees">degrees</a> : IntMat.t}
  val <a href="#val-isogenytree">IsogenyTree</a> : curve_q -&gt; {<a href="#fld-isogenytree.curves">curves</a> : curve_q list, <a href="#fld-isogenytree.edges">edges</a> : (int * int * int) list}
  val <a href="#val-traceoffrobenius">TraceOfFrobenius</a> : curve_q * IntInf.int -&gt; IntInf.int
  val <a href="#val-lseriescoefficient">LSeriesCoefficient</a> : curve_q * IntInf.int -&gt; IntInf.int
  val <a href="#val-lseriescoefficients">LSeriesCoefficients</a> : curve_q * int -&gt; IntInf.int vector
  val <a href="#val-modularparametrization">ModularParametrization</a> : curve_q * int -&gt; Rational.t PowerSeries.ser * Rational.t PowerSeries.ser
  val <a href="#val-formaldifferential">FormalDifferential</a> : curve_q * int -&gt; Rational.t PowerSeries.ser
  val <a href="#val-formallog">FormalLog</a> : curve_q * int -&gt; Rational.t PowerSeries.ser
  val <a href="#val-formalexp">FormalExp</a> : curve_q * int -&gt; Rational.t PowerSeries.ser
  val <a href="#val-formalw">FormalW</a> : curve_q * int -&gt; Rational.t PowerSeries.ser
  val <a href="#val-formalpoint">FormalPoint</a> : curve_q * int -&gt; Rational.t PowerSeries.ser * Rational.t PowerSeries.ser
  val <a href="#val-height">Height</a> : int -&gt; curve_q * Rational.t Ell.point -&gt; RealBall.t
  val <a href="#val-heightpairing">HeightPairing</a> : int -&gt; curve_q * Rational.t Ell.point * Rational.t Ell.point -&gt; RealBall.t
  val <a href="#val-heightpairingmatrix">HeightPairingMatrix</a> : int -&gt; curve_q * Rational.t Ell.point list -&gt; BallLinAlg.real_mat
  val <a href="#val-lseriesspec">LSeriesSpec</a> : curve_q -&gt; LSeries.spec
  val <a href="#val-lvalueatone">LValueAtOne</a> : int -&gt; curve_q * int -&gt; RealBall.t BallAnalysis.approx
  val <a href="#val-analyticrank">AnalyticRank</a> : int -&gt; curve_q * RealBall.t option -&gt; {<a href="#fld-analyticrank.rank">rank</a> : int, <a href="#fld-analyticrank.leadingderiv">leadingDeriv</a> : RealBall.t} BallAnalysis.approx
  val <a href="#val-bsdconstant">BSDConstant</a> : int -&gt; curve_q -&gt; RealBall.t
  val <a href="#val-modulardegree">ModularDegree</a> : int -&gt; curve_q -&gt; IntInf.int * RealBall.t
  val <a href="#val-maninconstant">ManinConstant</a> : curve_q -&gt; IntInf.int
  val <a href="#val-heegnerpoint">HeegnerPoint</a> : int * curve_q -&gt; Rational.t Ell.point option
  val <a href="#val-heegnerpointdirect">HeegnerPointDirect</a> : int -&gt; curve_q -&gt; Rational.t Ell.point
  val <a href="#val-heegnerdiscriminant">HeegnerDiscriminant</a> : curve_q * IntInf.int option -&gt; IntInf.int
  val <a href="#val-rankinit">RankInit</a> : curve_q -&gt; rank_ctx
  val <a href="#val-mordellweilrank">MordellWeilRank</a> : rank_ctx * int * Rational.t Ell.point list -&gt; rank_result
  val <a href="#val-twocoverpoint">TwoCoverPoint</a> : curve_q * IntPoly.t -&gt; Rational.t Ell.point option
  val <a href="#val-generators">Generators</a> : ell_hook option * curve_q -&gt; Rational.t Ell.point list * RealBall.t
  val <a href="#val-rationalpoints">RationalPoints</a> : curve_q * IntInf.int -&gt; Rational.t Ell.point list
  val <a href="#val-padicfrobenius">PadicFrobenius</a> : curve_q * IntInf.int * int -&gt; Padic.t vector vector
  val <a href="#val-padics2">PadicS2</a> : curve_q * IntInf.int * int -&gt; Padic.t
  val <a href="#val-padiclog">PadicLog</a> : curve_q * IntInf.int * int * Rational.t Ell.point -&gt; Padic.t
  val <a href="#val-padicheight">PadicHeight</a> : curve_q * IntInf.int * int * Rational.t Ell.point -&gt; Padic.t
  val <a href="#val-padicheightmatrix">PadicHeightMatrix</a> : curve_q * IntInf.int * int * Rational.t Ell.point list -&gt; Padic.t vector vector
  val <a href="#val-padicregulator">PadicRegulator</a> : curve_q * IntInf.int * int * Rational.t Ell.point list -&gt; Padic.t
  val <a href="#val-evalbinaryquartic">EvalBinaryQuartic</a> : binary_quartic * Rational.t * Rational.t -&gt; Rational.t
  val <a href="#val-evalternarycubic">EvalTernaryCubic</a> : ternary_cubic * Rational.t * Rational.t * Rational.t -&gt; Rational.t
  val <a href="#val-islocallysolvablequartic">IsLocallySolvableQuartic</a> : binary_quartic -&gt; bool
  val <a href="#val-twoisogenydescent">TwoIsogenyDescent</a> : curve_q -&gt; two_isogeny_result option
  val <a href="#val-twodescent">TwoDescent</a> : curve_q -&gt; two_descent_result
  val <a href="#val-threedescent">ThreeDescent</a> : curve_q -&gt; three_descent_result
  val <a href="#val-fourdescent">FourDescent</a> : curve_q -&gt; four_descent_result
  val <a href="#val-casselstatepairing">CasselsTatePairing</a> : curve_q * IntInf.int * IntInf.int -&gt; int
  val <a href="#val-casselstatematrix">CasselsTateMatrix</a> : curve_q -&gt; cassels_tate_result
  val <a href="#val-eightdescent">EightDescent</a> : MathBudget.t * curve_q -&gt; (eight_descent_result, int) MathError.decision
  val <a href="#val-saturation">Saturation</a> : curve_q * Rational.t Ell.point list * int -&gt; saturation_result
  val <a href="#val-integralpoints">IntegralPoints</a> :
      MathBudget.t * curve_q * Rational.t Ell.point list option
      -&gt; (integral_points_result, Rational.t Ell.point list) MathError.decision
  val <a href="#val-sintegralpoints">SIntegralPoints</a> :
      MathBudget.t * curve_q * IntInf.int list * Rational.t Ell.point list option
      -&gt; (integral_points_result, Rational.t Ell.point list) MathError.decision
  val <a href="#val-lookupcurve">LookupCurve</a> : lmfdb_hook option * string -&gt; lmfdb_entry option
  val <a href="#val-parsecremonalabel">ParseCremonaLabel</a> : string -&gt; {<a href="#fld-parsecremonalabel.conductor">conductor</a> : int, <a href="#fld-parsecremonalabel.isoclass">isoClass</a> : int, <a href="#fld-parsecremonalabel.curvenum">curveNum</a> : int}
  val <a href="#val-formatcremonalabel">FormatCremonaLabel</a> : {<a href="#fld-formatcremonalabel.conductor">conductor</a> : int, <a href="#fld-formatcremonalabel.isoclass">isoClass</a> : int, <a href="#fld-formatcremonalabel.curvenum">curveNum</a> : int} -&gt; string
  val <a href="#val-cremonareference">CremonaReference</a> : ell_hook option * curve_q -&gt; (db_entry * Rational.t Ell.change) option
  val <a href="#val-searchbyname">SearchByName</a> : ell_hook option * string -&gt; db_entry list
  val <a href="#val-searchbyconductor">SearchByConductor</a> : ell_hook option * int -&gt; db_entry list
  val <a href="#val-forellipticcurves">ForEllipticCurves</a> : ell_hook option * int * int * bool -&gt; db_entry MathIter.stream
  val <a href="#val-ellipticcurvenf">EllipticCurveNf</a> : Nf.t * Nf.elt Ell.weierstrass -&gt; curve_nf
  val <a href="#val-torsionsubgroupnf">TorsionSubgroupNf</a> : curve_nf -&gt; {<a href="#fld-torsionsubgroupnf.group">group</a> : AbelianGroup.t, <a href="#fld-torsionsubgroupnf.gens">gens</a> : Nf.elt Ell.point list}
  val <a href="#val-localinformationnf">LocalInformationNf</a> : curve_nf * Nf.prime_ideal -&gt; {<a href="#fld-localinformationnf.condexp">condExp</a> : int, <a href="#fld-localinformationnf.kodairacode">kodairaCode</a> : string, <a href="#fld-localinformationnf.tamagawa">tamagawa</a> : int}
  val <a href="#val-globalreductionnf">GlobalReductionNf</a> : Bnf.t * curve_nf -&gt; {<a href="#fld-globalreductionnf.conductor">conductor</a> : Ideal.t, <a href="#fld-globalreductionnf.tamagawaprod">tamagawaProd</a> : IntInf.int}
end
</pre>

### <a name="type-curve_q"></a>`curve_q`

```sml
type curve_q
```

Precomputed elliptic curve over `Q` ([`Ell.curve_q`](../../../math/curve/sig/ELL.md#type-curve_q), refined via `where type`).

### <a name="type-curve_nf"></a>`curve_nf`

```sml
type curve_nf
```

Precomputed elliptic curve over a number field `K` ([`Ell.curve_nf`](../../../math/curve/sig/ELL.md#type-curve_nf), refined via `where type`).

### <a name="type-rank_ctx"></a>`rank_ctx`

```sml
type rank_ctx
```

Precomputed 2-descent context ([`Ell.rank_ctx`](../../../math/curve/sig/ELL.md#type-rank_ctx), refined via `where type`).

### <a name="type-rank_result"></a>`rank_result`

```sml
type rank_result = Ell.rank_result
```

Result of 2-descent Mordell-Weil rank computation ([`Ell.rank_result`](../../../math/curve/sig/ELL.md#type-rank_result)).

### <a name="type-local_red"></a>`local_red`

```sml
type local_red = Ell.local_red
```

Tate local reduction data ([`Ell.local_red`](../../../math/curve/sig/ELL.md#type-local_red)).

### <a name="type-global_red"></a>`global_red`

```sml
type global_red = Ell.global_red
```

Global minimal reduction data ([`Ell.global_red`](../../../math/curve/sig/ELL.md#type-global_red)).

### <a name="type-ell_hook"></a>`ell_hook`

```sml
type ell_hook = Ell.ell_hook
```

Pure `elldata` hook ([`Ell.ell_hook`](../../../math/curve/sig/ELL.md#type-ell_hook)).

### <a name="type-db_entry"></a>`db_entry`

```sml
type db_entry = EllDb.entry
```

Cremona database entry ([`EllDb.entry`](../../../math/curve/sig/ELL_DB.md#type-entry)).

### <a name="type-lmfdb_entry"></a>`lmfdb_entry`

```sml
type lmfdb_entry = EllDescent.lmfdb_entry
```

Built-in or external LMFDB curve record ([`EllDescent.lmfdb_entry`](../../../math/curve/sig/ELL_DESCENT.md#type-lmfdb_entry)).

### <a name="type-lmfdb_hook"></a>`lmfdb_hook`

```sml
type lmfdb_hook = EllDescent.lmfdb_hook
```

Pure external LMFDB lookup hook ([`EllDescent.lmfdb_hook`](../../../math/curve/sig/ELL_DESCENT.md#type-lmfdb_hook)).

### <a name="type-binary_quartic"></a>`binary_quartic`

```sml
type binary_quartic = EllDescent.binary_quartic
```

Binary quartic 2-covering ([`EllDescent.binary_quartic`](../../../math/curve/sig/ELL_DESCENT.md#type-binary_quartic)).

### <a name="type-ternary_cubic"></a>`ternary_cubic`

```sml
type ternary_cubic = EllDescent.ternary_cubic
```

Ternary cubic 3-covering ([`EllDescent.ternary_cubic`](../../../math/curve/sig/ELL_DESCENT.md#type-ternary_cubic)).

### <a name="type-quadric_intersection"></a>`quadric_intersection`

```sml
type quadric_intersection = EllDescent.quadric_intersection
```

Quadric intersection 4-covering ([`EllDescent.quadric_intersection`](../../../math/curve/sig/ELL_DESCENT.md#type-quadric_intersection)).

### <a name="type-two_isogeny_result"></a>`two_isogeny_result`

```sml
type two_isogeny_result = EllDescent.two_isogeny_result
```

Result of 2-isogeny descent ([`EllDescent.two_isogeny_result`](../../../math/curve/sig/ELL_DESCENT.md#type-two_isogeny_result)).

### <a name="type-two_descent_result"></a>`two_descent_result`

```sml
type two_descent_result = EllDescent.two_descent_result
```

Result of general 2-descent ([`EllDescent.two_descent_result`](../../../math/curve/sig/ELL_DESCENT.md#type-two_descent_result)).

### <a name="type-three_descent_result"></a>`three_descent_result`

```sml
type three_descent_result = EllDescent.three_descent_result
```

Result of 3-descent ([`EllDescent.three_descent_result`](../../../math/curve/sig/ELL_DESCENT.md#type-three_descent_result)).

### <a name="type-four_descent_result"></a>`four_descent_result`

```sml
type four_descent_result = EllDescent.four_descent_result
```

Result of 4-descent ([`EllDescent.four_descent_result`](../../../math/curve/sig/ELL_DESCENT.md#type-four_descent_result)).

### <a name="type-cassels_tate_result"></a>`cassels_tate_result`

```sml
type cassels_tate_result = EllDescent.cassels_tate_result
```

Cassels-Tate skew-symmetric pairing matrix ([`EllDescent.cassels_tate_result`](../../../math/curve/sig/ELL_DESCENT.md#type-cassels_tate_result)).

### <a name="type-eight_descent_result"></a>`eight_descent_result`

```sml
type eight_descent_result = EllDescent.eight_descent_result
```

Result of 8-descent ([`EllDescent.eight_descent_result`](../../../math/curve/sig/ELL_DESCENT.md#type-eight_descent_result)).

### <a name="type-saturation_result"></a>`saturation_result`

```sml
type saturation_result = EllDescent.saturation_result
```

Result of Mordell-Weil saturation ([`EllDescent.saturation_result`](../../../math/curve/sig/ELL_DESCENT.md#type-saturation_result)).

### <a name="type-integral_points_result"></a>`integral_points_result`

```sml
type integral_points_result = EllDescent.integral_points_result
```

Result of integral or `S`\-integral point enumeration ([`EllDescent.integral_points_result`](../../../math/curve/sig/ELL_DESCENT.md#type-integral_points_result)).

## Curves over \`Q\`: models, reduction, torsion, isogenies, and Frobenius

### <a name="val-ellipticcurveq"></a>`EllipticCurveQ`

```sml
val EllipticCurveQ : {model : Rational.t Ell.weierstrass, prec : int} -> curve_q
```

`EllipticCurveQ spec` initializes an elliptic curve over `Q` from `{model, prec}`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ellipticcurveq.model"></a>`model` | `Rational.t Ell.weierstrass` |  |
| <a name="fld-ellipticcurveq.prec"></a>`prec` | `int` |  |

### <a name="val-ellipticcurvefromequation"></a>`EllipticCurveFromEquation`

```sml
val EllipticCurveFromEquation : Rational.t vector * (Rational.t * Rational.t) option -> Rational.t Ell.weierstrass
```

`EllipticCurveFromEquation (cubicCoeffs, basePointOpt)` converts a genus-1 equation to Weierstrass form.

### <a name="val-weierstrassmodel"></a>`WeierstrassModel`

```sml
val WeierstrassModel : curve_q -> Rational.t Ell.weierstrass
```

`WeierstrassModel e` returns the Weierstrass coefficients of `e / Q`.

### <a name="val-ordinate"></a>`Ordinate`

```sml
val Ordinate : curve_q * Rational.t -> Rational.t list
```

`Ordinate (e, x)` returns all rational `y` with `(x, y)` on `e`.

### <a name="val-localinformation"></a>`LocalInformation`

```sml
val LocalInformation : curve_q * IntInf.int -> local_red
```

`LocalInformation (e, p)` runs Tate's algorithm at prime `p`.

### <a name="val-conductorinformation"></a>`ConductorInformation`

```sml
val ConductorInformation : curve_q -> global_red
```

`ConductorInformation e` computes conductor, minimal transform, and Tamagawa numbers.

### <a name="val-minimalmodel"></a>`MinimalModel`

```sml
val MinimalModel : curve_q -> curve_q * Rational.t Ell.change
```

`MinimalModel e` returns `(minCurve, change)` for the global minimal model of `e / Q`.

### <a name="val-minimaldiscriminant"></a>`MinimalDiscriminant`

```sml
val MinimalDiscriminant : curve_q -> IntInf.int
```

`MinimalDiscriminant e` returns the minimal discriminant `Delta_min` of `e / Q`.

### <a name="val-integralmodel"></a>`IntegralModel`

```sml
val IntegralModel : curve_q -> curve_q * Rational.t Ell.change
```

`IntegralModel e` returns `(intCurve, change)` with integer coefficients.

### <a name="val-minimaltwist"></a>`MinimalTwist`

```sml
val MinimalTwist : curve_q -> IntInf.int
```

`MinimalTwist e` returns the discriminant of the quadratic twist of minimal conductor.

### <a name="val-tamagawanumber"></a>`TamagawaNumber`

```sml
val TamagawaNumber : curve_q * IntInf.int option -> IntInf.int
```

`TamagawaNumber (e, pOpt)` returns local `c_p` (`SOME p`) or global product (`NONE`).

### <a name="val-rootnumber"></a>`RootNumber`

```sml
val RootNumber : curve_q * IntInf.int option -> int
```

`RootNumber (e, pOpt)` returns local (`SOME p`) or global (`NONE`) root number in `{~1, 1}`.

### <a name="val-quadratictwist"></a>`QuadraticTwist`

```sml
val QuadraticTwist : curve_q * IntInf.int -> curve_q
```

`QuadraticTwist (e, disc)` returns the quadratic twist of `e` by discriminant `disc`.

### <a name="val-torsionsubgroup"></a>`TorsionSubgroup`

```sml
val TorsionSubgroup : curve_q -> {group : AbelianGroup.t, gens : Rational.t Ell.point list}
```

`TorsionSubgroup e` computes the rational torsion subgroup `E(Q)_tors`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-torsionsubgroup.group"></a>`group` | `AbelianGroup.t` |  |
| <a name="fld-torsionsubgroup.gens"></a>`gens` | `Rational.t Ell.point list` |  |

### <a name="val-pointorder"></a>`PointOrder`

```sml
val PointOrder : curve_q * Rational.t Ell.point -> int option
```

`PointOrder (e, p)` returns `SOME m` if `p` has finite order `m`, else `NONE`.

### <a name="val-isdivisible"></a>`IsDivisible`

```sml
val IsDivisible : curve_q * Rational.t Ell.point * int -> Rational.t Ell.point option
```

`IsDivisible (e, p, n)` returns `SOME q` with `[n]q = p` over `Q`, else `NONE`.

### <a name="val-nonsingularmultiple"></a>`NonSingularMultiple`

```sml
val NonSingularMultiple : curve_q * Rational.t Ell.point * IntInf.int -> int
```

`NonSingularMultiple (e, p, prime)` returns minimal `m >= 1` so `[m]p` is nonsingular mod `prime`.

### <a name="val-isisomorphic"></a>`IsIsomorphic`

```sml
val IsIsomorphic : curve_q * curve_q -> bool * Rational.t Ell.change option
```

`IsIsomorphic (e1, e2)` returns `(true, SOME ch)` if `e1 ~= e2` over `Q`, else `(false, NONE)`.

### <a name="val-hascomplexmultiplication"></a>`HasComplexMultiplication`

```sml
val HasComplexMultiplication : curve_q -> bool * IntInf.int option
```

`HasComplexMultiplication e` returns `(true, SOME D)` if `e` has CM by `D < 0`, else `(false, NONE)`.

### <a name="val-isogenyclass"></a>`IsogenyClass`

```sml
val IsogenyClass : curve_q -> {curves : curve_q list, degrees : IntMat.t}
```

`IsogenyClass e` computes the `Q`\-isogeny class and degree matrix of `e`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-isogenyclass.curves"></a>`curves` | `curve_q list` |  |
| <a name="fld-isogenyclass.degrees"></a>`degrees` | `IntMat.t` |  |

### <a name="val-isogenytree"></a>`IsogenyTree`

```sml
val IsogenyTree : curve_q -> {curves : curve_q list, edges : (int * int * int) list}
```

`IsogenyTree e` computes the `Q`\-isogeny graph/tree of `e`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-isogenytree.curves"></a>`curves` | `curve_q list` |  |
| <a name="fld-isogenytree.edges"></a>`edges` | `(int * int * int) list` |  |

### <a name="val-traceoffrobenius"></a>`TraceOfFrobenius`

```sml
val TraceOfFrobenius : curve_q * IntInf.int -> IntInf.int
```

`TraceOfFrobenius (e, p)` computes `a_p` of `e / Q` at prime `p`.

### <a name="val-lseriescoefficient"></a>`LSeriesCoefficient`

```sml
val LSeriesCoefficient : curve_q * IntInf.int -> IntInf.int
```

`LSeriesCoefficient (e, n)` computes the `n`\-th L-series coefficient `a_n`.

### <a name="val-lseriescoefficients"></a>`LSeriesCoefficients`

```sml
val LSeriesCoefficients : curve_q * int -> IntInf.int vector
```

`LSeriesCoefficients (e, maxN)` computes `[a_1, ..., a_maxN]`.

## Formal group, heights, BSD, Heegner points, and p-adic invariants

### <a name="val-modularparametrization"></a>`ModularParametrization`

```sml
val ModularParametrization : curve_q * int -> Rational.t PowerSeries.ser * Rational.t PowerSeries.ser
```

`ModularParametrization (e, n)` computes `(X(q), Y(q))` to precision `n`.

### <a name="val-formaldifferential"></a>`FormalDifferential`

```sml
val FormalDifferential : curve_q * int -> Rational.t PowerSeries.ser
```

`FormalDifferential (e, n)` computes `omega / dt` to precision `n`.

### <a name="val-formallog"></a>`FormalLog`

```sml
val FormalLog : curve_q * int -> Rational.t PowerSeries.ser
```

`FormalLog (e, n)` computes the formal group logarithm to precision `n`.

### <a name="val-formalexp"></a>`FormalExp`

```sml
val FormalExp : curve_q * int -> Rational.t PowerSeries.ser
```

`FormalExp (e, n)` computes the formal group exponential to precision `n`.

### <a name="val-formalw"></a>`FormalW`

```sml
val FormalW : curve_q * int -> Rational.t PowerSeries.ser
```

`FormalW (e, n)` computes `w(t) = -1/y` to order `n`.

### <a name="val-formalpoint"></a>`FormalPoint`

```sml
val FormalPoint : curve_q * int -> Rational.t PowerSeries.ser * Rational.t PowerSeries.ser
```

`FormalPoint (e, n)` computes `(x(t), y(t))` in formal parameter `t` to order `n`.

### <a name="val-height"></a>`Height`

```sml
val Height : int -> curve_q * Rational.t Ell.point -> RealBall.t
```

`Height prec (e, pt)` computes the canonical Neron-Tate height of `pt`.

### <a name="val-heightpairing"></a>`HeightPairing`

```sml
val HeightPairing : int -> curve_q * Rational.t Ell.point * Rational.t Ell.point -> RealBall.t
```

`HeightPairing prec (e, p, q)` computes the Neron-Tate bilinear pairing `<p, q>`.

### <a name="val-heightpairingmatrix"></a>`HeightPairingMatrix`

```sml
val HeightPairingMatrix : int -> curve_q * Rational.t Ell.point list -> BallLinAlg.real_mat
```

`HeightPairingMatrix prec (e, pts)` computes the Neron-Tate height regulator matrix.

### <a name="val-lseriesspec"></a>`LSeriesSpec`

```sml
val LSeriesSpec : curve_q -> LSeries.spec
```

`LSeriesSpec e` constructs the [`LSeries.spec`](../../../math/realinf/sig/L_SERIES.md#type-spec) of `L(E, s)`.

### <a name="val-lvalueatone"></a>`LValueAtOne`

```sml
val LValueAtOne : int -> curve_q * int -> RealBall.t BallAnalysis.approx
```

`LValueAtOne prec (e, derivOrder)` evaluates `L^(derivOrder)(E, 1)`.

### <a name="val-analyticrank"></a>`AnalyticRank`

```sml
val AnalyticRank : int -> curve_q * RealBall.t option -> {rank : int, leadingDeriv : RealBall.t} BallAnalysis.approx
```

`AnalyticRank prec (e, epsOpt)` computes analytic rank and leading derivative at `s = 1`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-analyticrank.rank"></a>`rank` | `int` |  |
| <a name="fld-analyticrank.leadingderiv"></a>`leadingDeriv` | `RealBall.t` |  |

### <a name="val-bsdconstant"></a>`BSDConstant`

```sml
val BSDConstant : int -> curve_q -> RealBall.t
```

`BSDConstant prec e` computes the BSD constant `Omega * prod c_p / |E(Q)_tors|^2`.

### <a name="val-modulardegree"></a>`ModularDegree`

```sml
val ModularDegree : int -> curve_q -> IntInf.int * RealBall.t
```

`ModularDegree prec e` computes the modular degree and real error indicator.

### <a name="val-maninconstant"></a>`ManinConstant`

```sml
val ManinConstant : curve_q -> IntInf.int
```

`ManinConstant e` computes the Manin constant `c_E`.

### <a name="val-heegnerpoint"></a>`HeegnerPoint`

```sml
val HeegnerPoint : int * curve_q -> Rational.t Ell.point option
```

`HeegnerPoint (prec, e)` computes a non-torsion Heegner point on analytic-rank-1 `e`, or `NONE`.

### <a name="val-heegnerpointdirect"></a>`HeegnerPointDirect`

```sml
val HeegnerPointDirect : int -> curve_q -> Rational.t Ell.point
```

`HeegnerPointDirect prec e` computes a Heegner point directly via [`Ell.heegner`](../../../math/curve/sig/ELL.md#val-heegner).

### <a name="val-heegnerdiscriminant"></a>`HeegnerDiscriminant`

```sml
val HeegnerDiscriminant : curve_q * IntInf.int option -> IntInf.int
```

`HeegnerDiscriminant (e, discBound)` finds a suitable Heegner discriminant `D < 0`.

### <a name="val-rankinit"></a>`RankInit`

```sml
val RankInit : curve_q -> rank_ctx
```

`RankInit e` initializes 2-descent context for `e / Q`.

### <a name="val-mordellweilrank"></a>`MordellWeilRank`

```sml
val MordellWeilRank : rank_ctx * int * Rational.t Ell.point list -> rank_result
```

`MordellWeilRank (ctx, effort, knownPts)` bounds/proves Mordell-Weil rank via 2-descent.

### <a name="val-twocoverpoint"></a>`TwoCoverPoint`

```sml
val TwoCoverPoint : curve_q * IntPoly.t -> Rational.t Ell.point option
```

`TwoCoverPoint (e, quartic)` searches for a rational point on a 2-cover quartic.

### <a name="val-generators"></a>`Generators`

```sml
val Generators : ell_hook option * curve_q -> Rational.t Ell.point list * RealBall.t
```

`Generators (hookOpt, e)` computes Mordell-Weil generators of `e / Q`.

### <a name="val-rationalpoints"></a>`RationalPoints`

```sml
val RationalPoints : curve_q * IntInf.int -> Rational.t Ell.point list
```

`RationalPoints (e, heightBound)` searches rational points of naive `x`\-height `<= heightBound`.

### <a name="val-padicfrobenius"></a>`PadicFrobenius`

```sml
val PadicFrobenius : curve_q * IntInf.int * int -> Padic.t vector vector
```

`PadicFrobenius (e, p, prec)` computes Monsky-Washnitzer Frobenius matrix on `H^1_dR(E / Q_p)`.

### <a name="val-padics2"></a>`PadicS2`

```sml
val PadicS2 : curve_q * IntInf.int * int -> Padic.t
```

`PadicS2 (e, p, prec)` computes the `p`\-adic slope parameter `s_2`.

### <a name="val-padiclog"></a>`PadicLog`

```sml
val PadicLog : curve_q * IntInf.int * int * Rational.t Ell.point -> Padic.t
```

`PadicLog (e, p, prec, pt)` computes the `p`\-adic formal group logarithm of `pt`.

### <a name="val-padicheight"></a>`PadicHeight`

```sml
val PadicHeight : curve_q * IntInf.int * int * Rational.t Ell.point -> Padic.t
```

`PadicHeight (e, p, prec, pt)` computes the Mazur-Tate `p`\-adic height of `pt`.

### <a name="val-padicheightmatrix"></a>`PadicHeightMatrix`

```sml
val PadicHeightMatrix : curve_q * IntInf.int * int * Rational.t Ell.point list -> Padic.t vector vector
```

`PadicHeightMatrix (e, p, prec, pts)` computes the `p`\-adic height pairing matrix.

### <a name="val-padicregulator"></a>`PadicRegulator`

```sml
val PadicRegulator : curve_q * IntInf.int * int * Rational.t Ell.point list -> Padic.t
```

`PadicRegulator (e, p, prec, pts)` computes the `p`\-adic regulator determinant.

## Higher descents (2/3/4/8), Cassels-Tate, saturation, S-integral points, and Cremona DB

### <a name="val-evalbinaryquartic"></a>`EvalBinaryQuartic`

```sml
val EvalBinaryQuartic : binary_quartic * Rational.t * Rational.t -> Rational.t
```

`EvalBinaryQuartic (q, x, z)` evaluates homogeneous binary quartic `q` at `(x, z)`.

### <a name="val-evalternarycubic"></a>`EvalTernaryCubic`

```sml
val EvalTernaryCubic : ternary_cubic * Rational.t * Rational.t * Rational.t -> Rational.t
```

`EvalTernaryCubic (c, x, y, z)` evaluates homogeneous ternary cubic `c` at `(x, y, z)`.

### <a name="val-islocallysolvablequartic"></a>`IsLocallySolvableQuartic`

```sml
val IsLocallySolvableQuartic : binary_quartic -> bool
```

`IsLocallySolvableQuartic q` decides local solubility of `y^2 = q(x, z)` everywhere.

### <a name="val-twoisogenydescent"></a>`TwoIsogenyDescent`

```sml
val TwoIsogenyDescent : curve_q -> two_isogeny_result option
```

`TwoIsogenyDescent e` runs 2-isogeny descent on `e / Q` when `E(Q)[2] <> 0`.

### <a name="val-twodescent"></a>`TwoDescent`

```sml
val TwoDescent : curve_q -> two_descent_result
```

`TwoDescent e` performs general 2-descent on `e / Q`.

### <a name="val-threedescent"></a>`ThreeDescent`

```sml
val ThreeDescent : curve_q -> three_descent_result
```

`ThreeDescent e` performs 3-isogeny / 3-descent on `e / Q`.

### <a name="val-fourdescent"></a>`FourDescent`

```sml
val FourDescent : curve_q -> four_descent_result
```

`FourDescent e` lifts locally soluble 2-coverings to quadric intersections in `P^3`.

### <a name="val-casselstatepairing"></a>`CasselsTatePairing`

```sml
val CasselsTatePairing : curve_q * IntInf.int * IntInf.int -> int
```

`CasselsTatePairing (e, d1, d2)` evaluates `<d1, d2>_CT` in `{~1, 1}` on two 2-Selmer classes.

### <a name="val-casselstatematrix"></a>`CasselsTateMatrix`

```sml
val CasselsTateMatrix : curve_q -> cassels_tate_result
```

`CasselsTateMatrix e` computes the full Cassels-Tate pairing matrix on 2-Selmer generators.

### <a name="val-eightdescent"></a>`EightDescent`

```sml
val EightDescent : MathBudget.t * curve_q -> (eight_descent_result, int) MathError.decision
```

`EightDescent (bdg, e)` refines the rank and `Sha[4]` bound via 8-descent within `bdg`.

### <a name="val-saturation"></a>`Saturation`

```sml
val Saturation : curve_q * Rational.t Ell.point list * int -> saturation_result
```

`Saturation (e, pts, maxPrime)` saturates independent points `pts` in `E(Q)` up to `maxPrime`.

### <a name="val-integralpoints"></a>`IntegralPoints`

```sml
val IntegralPoints :
    MathBudget.t * curve_q * Rational.t Ell.point list option
    -> (integral_points_result, Rational.t Ell.point list) MathError.decision
```

`IntegralPoints (bdg, e, gensOpt)` enumerates all integral points on `e / Q` within `bdg`.

### <a name="val-sintegralpoints"></a>`SIntegralPoints`

```sml
val SIntegralPoints :
    MathBudget.t * curve_q * IntInf.int list * Rational.t Ell.point list option
    -> (integral_points_result, Rational.t Ell.point list) MathError.decision
```

`SIntegralPoints (bdg, e, primesS, gensOpt)` enumerates `S`\-integral points supported on `primesS`.

### <a name="val-lookupcurve"></a>`LookupCurve`

```sml
val LookupCurve : lmfdb_hook option * string -> lmfdb_entry option
```

`LookupCurve (hookOpt, label)` looks up a curve by Cremona/LMFDB label.

### <a name="val-parsecremonalabel"></a>`ParseCremonaLabel`

```sml
val ParseCremonaLabel : string -> {conductor : int, isoClass : int, curveNum : int}
```

`ParseCremonaLabel label` parses a Cremona label into `{conductor, isoClass, curveNum}`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-parsecremonalabel.conductor"></a>`conductor` | `int` |  |
| <a name="fld-parsecremonalabel.isoclass"></a>`isoClass` | `int` |  |
| <a name="fld-parsecremonalabel.curvenum"></a>`curveNum` | `int` |  |

### <a name="val-formatcremonalabel"></a>`FormatCremonaLabel`

```sml
val FormatCremonaLabel : {conductor : int, isoClass : int, curveNum : int} -> string
```

`FormatCremonaLabel parts` formats `{conductor, isoClass, curveNum}` as a Cremona label.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-formatcremonalabel.conductor"></a>`conductor` | `int` |  |
| <a name="fld-formatcremonalabel.isoclass"></a>`isoClass` | `int` |  |
| <a name="fld-formatcremonalabel.curvenum"></a>`curveNum` | `int` |  |

### <a name="val-cremonareference"></a>`CremonaReference`

```sml
val CremonaReference : ell_hook option * curve_q -> (db_entry * Rational.t Ell.change) option
```

`CremonaReference (hookOpt, e)` identifies `e / Q` in the Cremona database.

### <a name="val-searchbyname"></a>`SearchByName`

```sml
val SearchByName : ell_hook option * string -> db_entry list
```

`SearchByName (hookOpt, pattern)` searches Cremona entries matching `pattern`.

### <a name="val-searchbyconductor"></a>`SearchByConductor`

```sml
val SearchByConductor : ell_hook option * int -> db_entry list
```

`SearchByConductor (hookOpt, conductor)` lists Cremona entries of given conductor.

### <a name="val-forellipticcurves"></a>`ForEllipticCurves`

```sml
val ForEllipticCurves : ell_hook option * int * int * bool -> db_entry MathIter.stream
```

`ForEllipticCurves (hookOpt, lo, hi, optimalOnly)` streams Cremona curves with conductor in `[lo, hi]`.

## Elliptic curves over number fields \`K\`

### <a name="val-ellipticcurvenf"></a>`EllipticCurveNf`

```sml
val EllipticCurveNf : Nf.t * Nf.elt Ell.weierstrass -> curve_nf
```

`EllipticCurveNf (k, w)` initializes an elliptic curve over number field `k`.

### <a name="val-torsionsubgroupnf"></a>`TorsionSubgroupNf`

```sml
val TorsionSubgroupNf : curve_nf -> {group : AbelianGroup.t, gens : Nf.elt Ell.point list}
```

`TorsionSubgroupNf e` computes the torsion subgroup `E(K)_tors` over number field `K`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-torsionsubgroupnf.group"></a>`group` | `AbelianGroup.t` |  |
| <a name="fld-torsionsubgroupnf.gens"></a>`gens` | `Nf.elt Ell.point list` |  |

### <a name="val-localinformationnf"></a>`LocalInformationNf`

```sml
val LocalInformationNf : curve_nf * Nf.prime_ideal -> {condExp : int, kodairaCode : string, tamagawa : int}
```

`LocalInformationNf (e, pr)` runs Tate's algorithm at prime ideal `pr` of `O_K`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-localinformationnf.condexp"></a>`condExp` | `int` |  |
| <a name="fld-localinformationnf.kodairacode"></a>`kodairaCode` | `string` |  |
| <a name="fld-localinformationnf.tamagawa"></a>`tamagawa` | `int` |  |

### <a name="val-globalreductionnf"></a>`GlobalReductionNf`

```sml
val GlobalReductionNf : Bnf.t * curve_nf -> {conductor : Ideal.t, tamagawaProd : IntInf.int}
```

`GlobalReductionNf (b, e)` computes conductor ideal and Tamagawa product over [`Bnf.t`](../../../math/nf/sig/BNF.md#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-globalreductionnf.conductor"></a>`conductor` | `Ideal.t` |  |
| <a name="fld-globalreductionnf.tamagawaprod"></a>`tamagawaProd` | `IntInf.int` |  |

---

<sub>Generated by runedoc from lib/compat/magma/arith/magma\_crv\_ell\_sig.sml; do not edit.</sub>
