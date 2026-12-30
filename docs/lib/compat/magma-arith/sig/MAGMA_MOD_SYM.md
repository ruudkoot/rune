# signature MAGMA_MOD_SYM

[Magma V2.30 Arithmetic Geometry, Quaternion Orders, and Modular Forms Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_MOD_SYM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 61 of 61 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/arith/magma\_modform\_sig.sml](../../../../../lib/compat/magma/arith/magma_modform_sig.sml) |

## Synopsis

```sml
signature MAGMA_MOD_SYM
structure MagmaModSym :> MAGMA_MOD_SYM where type space = ModSym.space and type subspace = ModSym.subspace and type sym = ModSym.sym and type oms_classic = ModSym.oms and type padic_ctx = ModSym.padic_ctx and type padic_moments = ModSym.padic_moments and type dist = ModFormExt.dist and type oms_space = ModFormExt.oms_space and type oms = ModFormExt.oms
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaModSym`](../str/MagmaModSym.md) | Magma V2.30 typed Modular Symbols compatibility facade (`H145`). | [lib/compat/magma/arith/magma\_modform.sml](../../../../../lib/compat/magma/arith/magma_modform.sml) |

Magma V2.30 Modular Symbols compatibility facade (`H145`).

**Equivalents** Magma V2.30 `H145` ([`ModularSymbols`](#val-modularsymbols), [`CuspidalSubspace`](#val-cuspidalsubspace),
[`EisensteinSubspace`](#val-eisensteinsubspace), [`NewSubspace`](#val-newsubspace), [`HeckeOperator`](#val-heckeoperator), [`AtkinLehnerOperator`](#val-atkinlehneroperator),
[`Decomposition`](#val-decomposition), [`qExpansion`](#val-qexpansion), [`OverconvergentModularSymbols`](#val-overconvergentmodularsymbols),
[`WindingElement`](#val-windingelement), [`IntersectionPairing`](#val-intersectionpairing), [`ModularDegree`](#val-modulardegree)).

## Contents

[Classical modular symbols and p-adic L-functions (\`ModSym\`)](#classical-modular-symbols-and-p-adic-l-functions-modsym) &middot;
[Pollack-Stevens distributions, \`U\_p\`, winding elements, and modular degree (\`ModFormExt\`)](#pollack-stevens-distributions-up-winding-elements-and-modular-degree-modformext)

## Interface

<pre>
signature MAGMA_MOD_SYM =
sig
  type <a href="#type-space">space</a>
  type <a href="#type-subspace">subspace</a>
  type <a href="#type-sym">sym</a>
  type <a href="#type-oms_classic">oms_classic</a>
  type <a href="#type-padic_ctx">padic_ctx</a>
  type <a href="#type-padic_moments">padic_moments</a>
  type <a href="#type-farey_poly">farey_poly</a> = ModSym.farey_poly
  type <a href="#type-dist">dist</a>
  type <a href="#type-oms_space">oms_space</a>
  type <a href="#type-oms">oms</a>
  val <a href="#val-modularsymbols">ModularSymbols</a> : {<a href="#fld-modularsymbols.level">level</a> : int, <a href="#fld-modularsymbols.weight">weight</a> : int, <a href="#fld-modularsymbols.sign">sign</a> : int} -&gt; space
  val <a href="#val-level">Level</a> : space -&gt; int
  val <a href="#val-weight">Weight</a> : space -&gt; int
  val <a href="#val-sign">Sign</a> : space -&gt; int
  val <a href="#val-dimension">Dimension</a> : space -&gt; int
  val <a href="#val-cuspidalsubspace">CuspidalSubspace</a> : space -&gt; subspace
  val <a href="#val-eisensteinsubspace">EisensteinSubspace</a> : space -&gt; subspace
  val <a href="#val-newsubspace">NewSubspace</a> : space -&gt; subspace
  val <a href="#val-cosets">Cosets</a> : space -&gt; Qfb.sl2 vector
  val <a href="#val-fareysymbol">FareySymbol</a> : int -&gt; farey_poly
  val <a href="#val-fundamentalpolygon">FundamentalPolygon</a> : int -&gt; farey_poly
  val <a href="#val-pathgenerators">PathGenerators</a> : space -&gt; Qfb.sl2 vector * IntMat.t
  val <a href="#val-pathlog">PathLog</a> : space * Qfb.sl2 -&gt; int list
  val <a href="#val-heckeoperator">HeckeOperator</a> : space * int * subspace option -&gt; RatMat.t
  val <a href="#val-atkinlehneroperator">AtkinLehnerOperator</a> : space * int * subspace option -&gt; RatMat.t
  val <a href="#val-starinvolution">StarInvolution</a> : space * subspace option -&gt; RatMat.t
  val <a href="#val-decomposition">Decomposition</a> : space * subspace option * int option -&gt; subspace list
  val <a href="#val-integrallattice">IntegralLattice</a> : space * subspace -&gt; IntMat.t
  val <a href="#val-qexpansion">qExpansion</a> : space * subspace * int -&gt; RatPoly.t vector
  val <a href="#val-peterssonpairing">PeterssonPairing</a> : space * sym * sym -&gt; Rational.t
  val <a href="#val-fromellipticcurve">FromEllipticCurve</a> : Ell.curve_q * int -&gt; space * sym
  val <a href="#val-fromhecke">FromHecke</a> : space * (int * IntPoly.t) list -&gt; subspace
  val <a href="#val-fromcusp">FromCusp</a> : space * Rational.t option -&gt; sym
  val <a href="#val-evaluate">Evaluate</a> : space * sym * (Rational.t option * Rational.t option) option -&gt; RatPoly.t
  val <a href="#val-ismodularsymbol">IsModularSymbol</a> : space * sym -&gt; bool
  val <a href="#val-ellipticweilcurve">EllipticWeilCurve</a> : Ell.curve_q -&gt; {<a href="#fld-ellipticweilcurve.strongweil">strongWeil</a> : Ell.curve_q, <a href="#fld-ellipticweilcurve.classcurves">classCurves</a> : Ell.curve_q list, <a href="#fld-ellipticweilcurve.periods">periods</a> : ComplexBall.t list}
  val <a href="#val-padicinit">PadicInit</a> : space * IntInf.int * int * int option -&gt; padic_ctx
  val <a href="#val-tooverconvergentclassic">ToOverconvergentClassic</a> : padic_ctx * sym -&gt; oms_classic
  val <a href="#val-evaloverconvergentclassic">EvalOverconvergentClassic</a> : padic_ctx * oms_classic * (Rational.t option * Rational.t option) -&gt; Padic.t vector
  val <a href="#val-padicmoments">PadicMoments</a> : padic_ctx * sym * IntInf.int option -&gt; padic_moments
  val <a href="#val-padiclseries">PadicLSeries</a> : padic_moments * int -&gt; Padic.t PowerSeries.ser
  val <a href="#val-padiclvalue">PadicLValue</a> : padic_moments * int option * int -&gt; Padic.t
  val <a href="#val-ellipticpadicl">EllipticPadicL</a> : Ell.curve_q * IntInf.int * int * int * IntInf.int option -&gt; Padic.t
  val <a href="#val-ellipticpadiclambdamu">EllipticPadicLambdaMu</a> : Ell.curve_q * IntInf.int * IntInf.int option -&gt; int * int
  val <a href="#val-ellipticpadicbsd">EllipticPadicBSD</a> : Ell.curve_q * IntInf.int * int * IntInf.int option -&gt; {<a href="#fld-ellipticpadicbsd.rank">rank</a> : int, <a href="#fld-ellipticpadicbsd.leadingterm">leadingTerm</a> : Padic.t}
  val <a href="#val-zerodistribution">ZeroDistribution</a> : {<a href="#fld-zerodistribution.prime">prime</a> : IntInf.int, <a href="#fld-zerodistribution.weight">weight</a> : int, <a href="#fld-zerodistribution.prec">prec</a> : int} -&gt; dist
  val <a href="#val-distributionfrommoments">DistributionFromMoments</a> : {<a href="#fld-distributionfrommoments.prime">prime</a> : IntInf.int, <a href="#fld-distributionfrommoments.weight">weight</a> : int, <a href="#fld-distributionfrommoments.prec">prec</a> : int, <a href="#fld-distributionfrommoments.moments">moments</a> : IntInf.int vector} -&gt; dist
  val <a href="#val-distributionmoments">DistributionMoments</a> : dist -&gt; IntInf.int vector
  val <a href="#val-distributionadd">DistributionAdd</a> : dist * dist -&gt; dist
  val <a href="#val-distributionscale">DistributionScale</a> : IntInf.int * dist -&gt; dist
  val <a href="#val-distributionact">DistributionAct</a> : dist * Qfb.sl2 -&gt; dist
  val <a href="#val-distributionspecialize">DistributionSpecialize</a> : dist -&gt; IntInf.int vector
  val <a href="#val-overconvergentmodularsymbols">OverconvergentModularSymbols</a> : {<a href="#fld-overconvergentmodularsymbols.level">level</a> : int, <a href="#fld-overconvergentmodularsymbols.weight">weight</a> : int, <a href="#fld-overconvergentmodularsymbols.prime">prime</a> : IntInf.int, <a href="#fld-overconvergentmodularsymbols.prec">prec</a> : int} -&gt; oms_space
  val <a href="#val-liftclassicaleigensymbol">LiftClassicalEigensymbol</a> : oms_space * sym -&gt; {<a href="#fld-liftclassicaleigensymbol.symbol">symbol</a> : oms, <a href="#fld-liftclassicaleigensymbol.upeigenvalue">upEigenvalue</a> : Padic.t, <a href="#fld-liftclassicaleigensymbol.slope">slope</a> : int}
  val <a href="#val-evaluateoverconvergent">EvaluateOverconvergent</a> : oms_space * oms * (Rational.t option * Rational.t option) -&gt; dist
  val <a href="#val-upoperator">UpOperator</a> : oms_space * oms -&gt; oms
  val <a href="#val-isupeigensymbol">IsUpEigensymbol</a> : oms_space * oms * Padic.t -&gt; bool
  val <a href="#val-windingevaluate">WindingEvaluate</a> : space * sym -&gt; RatPoly.t
  val <a href="#val-windingelement">WindingElement</a> : space * subspace option -&gt; {<a href="#fld-windingelement.coords">coords</a> : Rational.t vector, <a href="#fld-windingelement.cuspidalorder">cuspidalOrder</a> : IntInf.int}
  val <a href="#val-intersectionpairing">IntersectionPairing</a> : space * subspace option -&gt; IntMat.t
  val <a href="#val-modulardegree">ModularDegree</a> : space * subspace -&gt; IntInf.int
end
</pre>

### <a name="type-space"></a>`space`

```sml
type space
```

Modular symbol space ([`ModSym.space`](../../../math/modform/sig/MOD_SYM.md#type-space), refined via `where type`).

### <a name="type-subspace"></a>`subspace`

```sml
type subspace
```

Modular symbol subspace ([`ModSym.subspace`](../../../math/modform/sig/MOD_SYM.md#type-subspace), refined via `where type`).

### <a name="type-sym"></a>`sym`

```sml
type sym
```

Modular symbol element ([`ModSym.sym`](../../../math/modform/sig/MOD_SYM.md#type-sym), refined via `where type`).

### <a name="type-oms_classic"></a>`oms_classic`

```sml
type oms_classic
```

Classical Pollack-Stevens overconvergent symbol ([`ModSym.oms`](../../../math/modform/sig/MOD_SYM.md#type-oms), refined via `where type`).

### <a name="type-padic_ctx"></a>`padic_ctx`

```sml
type padic_ctx
```

Precomputed p-adic L-function context ([`ModSym.padic_ctx`](../../../math/modform/sig/MOD_SYM.md#type-padic_ctx), refined via `where type`).

### <a name="type-padic_moments"></a>`padic_moments`

```sml
type padic_moments
```

Precomputed p-adic moments ([`ModSym.padic_moments`](../../../math/modform/sig/MOD_SYM.md#type-padic_moments), refined via `where type`).

### <a name="type-farey_poly"></a>`farey_poly`

```sml
type farey_poly = ModSym.farey_poly
```

Farey polygon ([`ModSym.farey_poly`](../../../math/modform/sig/MOD_SYM.md#type-farey_poly)).

### <a name="type-dist"></a>`dist`

```sml
type dist
```

Pollack-Stevens truncated p-adic distribution ([`ModFormExt.dist`](../../../math/modform/sig/MODFORM_EXT.md#type-dist), refined via `where type`).

### <a name="type-oms_space"></a>`oms_space`

```sml
type oms_space
```

Ambient overconvergent modular symbols space ([`ModFormExt.oms_space`](../../../math/modform/sig/MODFORM_EXT.md#type-oms_space), refined via `where type`).

### <a name="type-oms"></a>`oms`

```sml
type oms
```

Overconvergent modular symbol valued in `D_k(p^M)` ([`ModFormExt.oms`](../../../math/modform/sig/MODFORM_EXT.md#type-oms), refined via `where type`).

## Classical modular symbols and p-adic L-functions (\`ModSym\`)

### <a name="val-modularsymbols"></a>`ModularSymbols`

```sml
val ModularSymbols : {level : int, weight : int, sign : int} -> space
```

`ModularSymbols spec` constructs modular symbols of `{level, weight, sign}`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-modularsymbols.level"></a>`level` | `int` |  |
| <a name="fld-modularsymbols.weight"></a>`weight` | `int` |  |
| <a name="fld-modularsymbols.sign"></a>`sign` | `int` |  |

### <a name="val-level"></a>`Level`

```sml
val Level : space -> int
```

`Level m` returns the level `N`.

### <a name="val-weight"></a>`Weight`

```sml
val Weight : space -> int
```

`Weight m` returns the weight `k`.

### <a name="val-sign"></a>`Sign`

```sml
val Sign : space -> int
```

`Sign m` returns the star-involution sign in `{~1, 0, 1}`.

### <a name="val-dimension"></a>`Dimension`

```sml
val Dimension : space -> int
```

`Dimension m` returns the total dimension of `m`.

### <a name="val-cuspidalsubspace"></a>`CuspidalSubspace`

```sml
val CuspidalSubspace : space -> subspace
```

`CuspidalSubspace m` returns the cuspidal subspace of `m`.

### <a name="val-eisensteinsubspace"></a>`EisensteinSubspace`

```sml
val EisensteinSubspace : space -> subspace
```

`EisensteinSubspace m` returns the Eisenstein subspace of `m`.

### <a name="val-newsubspace"></a>`NewSubspace`

```sml
val NewSubspace : space -> subspace
```

`NewSubspace m` returns the cuspidal new subspace of `m`.

### <a name="val-cosets"></a>`Cosets`

```sml
val Cosets : space -> Qfb.sl2 vector
```

`Cosets m` returns coset representatives of `Gamma_0(N)` in `SL_2(Z)`.

### <a name="val-fareysymbol"></a>`FareySymbol`

```sml
val FareySymbol : int -> farey_poly
```

`FareySymbol level` computes the Kulkarni Farey symbol of `Gamma_0(level)`.

### <a name="val-fundamentalpolygon"></a>`FundamentalPolygon`

```sml
val FundamentalPolygon : int -> farey_poly
```

`FundamentalPolygon level` computes the fundamental hyperbolic polygon of `Gamma_0(level)`.

### <a name="val-pathgenerators"></a>`PathGenerators`

```sml
val PathGenerators : space -> Qfb.sl2 vector * IntMat.t
```

`PathGenerators m` returns generators and relations of `H_1(X_0(N), cusps; Z)`.

### <a name="val-pathlog"></a>`PathLog`

```sml
val PathLog : space * Qfb.sl2 -> int list
```

`PathLog (m, gamma)` expresses `gamma in Gamma_0(N)` as a word in `PathGenerators m`.

### <a name="val-heckeoperator"></a>`HeckeOperator`

```sml
val HeckeOperator : space * int * subspace option -> RatMat.t
```

`HeckeOperator (m, p, subOpt)` computes the matrix of Hecke operator `T_p`.

### <a name="val-atkinlehneroperator"></a>`AtkinLehnerOperator`

```sml
val AtkinLehnerOperator : space * int * subspace option -> RatMat.t
```

`AtkinLehnerOperator (m, q, subOpt)` computes the matrix of `W_q`.

### <a name="val-starinvolution"></a>`StarInvolution`

```sml
val StarInvolution : space * subspace option -> RatMat.t
```

`StarInvolution (m, subOpt)` computes the complex-conjugation involution matrix `*`.

### <a name="val-decomposition"></a>`Decomposition`

```sml
val Decomposition : space * subspace option * int option -> subspace list
```

`Decomposition (m, subOpt, dimBoundOpt)` splits `m` into Hecke-irreducible eigenspaces.

### <a name="val-integrallattice"></a>`IntegralLattice`

```sml
val IntegralLattice : space * subspace -> IntMat.t
```

`IntegralLattice (m, sub)` computes a canonical integral lattice basis of `sub`.

### <a name="val-qexpansion"></a>`qExpansion`

```sml
val qExpansion : space * subspace * int -> RatPoly.t vector
```

`qExpansion (m, sub, maxTerms)` extracts the normalized eigenform `q`\-expansion of `sub`.

### <a name="val-peterssonpairing"></a>`PeterssonPairing`

```sml
val PeterssonPairing : space * sym * sym -> Rational.t
```

`PeterssonPairing (m, s1, s2)` computes the algebraic pairing of modular symbols `s1, s2`.

### <a name="val-fromellipticcurve"></a>`FromEllipticCurve`

```sml
val FromEllipticCurve : Ell.curve_q * int -> space * sym
```

`FromEllipticCurve (e, sign)` constructs the modular symbol space and symbol of `e / Q`.

### <a name="val-fromhecke"></a>`FromHecke`

```sml
val FromHecke : space * (int * IntPoly.t) list -> subspace
```

`FromHecke (m, constraints)` locates the eigenspace matching Hecke constraints.

### <a name="val-fromcusp"></a>`FromCusp`

```sml
val FromCusp : space * Rational.t option -> sym
```

`FromCusp (m, cusp)` constructs the Eisenstein symbol associated with `cusp`.

### <a name="val-evaluate"></a>`Evaluate`

```sml
val Evaluate : space * sym * (Rational.t option * Rational.t option) option -> RatPoly.t
```

`Evaluate (m, s, pathOpt)` evaluates modular symbol `s` on path `[a, b]`.

### <a name="val-ismodularsymbol"></a>`IsModularSymbol`

```sml
val IsModularSymbol : space * sym -> bool
```

`IsModularSymbol (m, s)` verifies that `s` satisfies all Manin relations.

### <a name="val-ellipticweilcurve"></a>`EllipticWeilCurve`

```sml
val EllipticWeilCurve : Ell.curve_q -> {strongWeil : Ell.curve_q, classCurves : Ell.curve_q list, periods : ComplexBall.t list}
```

`EllipticWeilCurve e` computes the isogeny class and strong Weil curve of `e / Q`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ellipticweilcurve.strongweil"></a>`strongWeil` | `Ell.curve_q` |  |
| <a name="fld-ellipticweilcurve.classcurves"></a>`classCurves` | `Ell.curve_q list` |  |
| <a name="fld-ellipticweilcurve.periods"></a>`periods` | `ComplexBall.t list` |  |

### <a name="val-padicinit"></a>`PadicInit`

```sml
val PadicInit : space * IntInf.int * int * int option -> padic_ctx
```

`PadicInit (m, p, relPrec, slopeOpt)` initializes [`ModSym`](../../../math/modform/str/ModSym.md) p-adic modular symbols.

### <a name="val-tooverconvergentclassic"></a>`ToOverconvergentClassic`

```sml
val ToOverconvergentClassic : padic_ctx * sym -> oms_classic
```

`ToOverconvergentClassic (ctx, eigSym)` lifts classical eigensymbol `eigSym` via [`ModSym.toOms`](../../../math/modform/sig/MOD_SYM.md#val-tooms).

### <a name="val-evaloverconvergentclassic"></a>`EvalOverconvergentClassic`

```sml
val EvalOverconvergentClassic : padic_ctx * oms_classic * (Rational.t option * Rational.t option) -> Padic.t vector
```

`EvalOverconvergentClassic (ctx, phi, path)` evaluates [`oms_classic`](#type-oms_classic) on `path`.

### <a name="val-padicmoments"></a>`PadicMoments`

```sml
val PadicMoments : padic_ctx * sym * IntInf.int option -> padic_moments
```

`PadicMoments (ctx, eigSym, twistDiscOpt)` precomputes p-adic distribution moments.

### <a name="val-padiclseries"></a>`PadicLSeries`

```sml
val PadicLSeries : padic_moments * int -> Padic.t PowerSeries.ser
```

`PadicLSeries (moments, derivOrder)` returns the Amice/Iwasawa power series `L_p(f, T)`.

### <a name="val-padiclvalue"></a>`PadicLValue`

```sml
val PadicLValue : padic_moments * int option * int -> Padic.t
```

`PadicLValue (moments, charOpt, derivOrder)` evaluates `L_p^(derivOrder)(f, chi, s)`.

### <a name="val-ellipticpadicl"></a>`EllipticPadicL`

```sml
val EllipticPadicL : Ell.curve_q * IntInf.int * int * int * IntInf.int option -> Padic.t
```

`EllipticPadicL (e, p, relPrec, derivOrder, twistDiscOpt)` evaluates `L_p^(derivOrder)(E, D, 1)`.

### <a name="val-ellipticpadiclambdamu"></a>`EllipticPadicLambdaMu`

```sml
val EllipticPadicLambdaMu : Ell.curve_q * IntInf.int * IntInf.int option -> int * int
```

`EllipticPadicLambdaMu (e, p, twistDiscOpt)` computes Iwasawa invariants `(lambda, mu)`.

### <a name="val-ellipticpadicbsd"></a>`EllipticPadicBSD`

```sml
val EllipticPadicBSD : Ell.curve_q * IntInf.int * int * IntInf.int option -> {rank : int, leadingTerm : Padic.t}
```

`EllipticPadicBSD (e, p, relPrec, twistDiscOpt)` computes p-adic BSD rank and leading term.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ellipticpadicbsd.rank"></a>`rank` | `int` |  |
| <a name="fld-ellipticpadicbsd.leadingterm"></a>`leadingTerm` | `Padic.t` |  |

## Pollack-Stevens distributions, \`U\_p\`, winding elements, and modular degree (\`ModFormExt\`)

### <a name="val-zerodistribution"></a>`ZeroDistribution`

```sml
val ZeroDistribution : {prime : IntInf.int, weight : int, prec : int} -> dist
```

`ZeroDistribution spec` returns the zero distribution in `D_weight(prime^prec)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-zerodistribution.prime"></a>`prime` | `IntInf.int` |  |
| <a name="fld-zerodistribution.weight"></a>`weight` | `int` |  |
| <a name="fld-zerodistribution.prec"></a>`prec` | `int` |  |

### <a name="val-distributionfrommoments"></a>`DistributionFromMoments`

```sml
val DistributionFromMoments : {prime : IntInf.int, weight : int, prec : int, moments : IntInf.int vector} -> dist
```

`DistributionFromMoments spec` builds a filtration-reduced distribution in `D_weight(prime^prec)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-distributionfrommoments.prime"></a>`prime` | `IntInf.int` |  |
| <a name="fld-distributionfrommoments.weight"></a>`weight` | `int` |  |
| <a name="fld-distributionfrommoments.prec"></a>`prec` | `int` |  |
| <a name="fld-distributionfrommoments.moments"></a>`moments` | `IntInf.int vector` |  |

### <a name="val-distributionmoments"></a>`DistributionMoments`

```sml
val DistributionMoments : dist -> IntInf.int vector
```

`DistributionMoments d` returns the canonical moment vector `[mu_0, ..., mu_{M-1}]`.

### <a name="val-distributionadd"></a>`DistributionAdd`

```sml
val DistributionAdd : dist * dist -> dist
```

`DistributionAdd (d1, d2)` adds two truncated distributions in the same `D_k(p^M)`.

### <a name="val-distributionscale"></a>`DistributionScale`

```sml
val DistributionScale : IntInf.int * dist -> dist
```

`DistributionScale (c, d)` scales truncated distribution `d` by integer `c`.

### <a name="val-distributionact"></a>`DistributionAct`

```sml
val DistributionAct : dist * Qfb.sl2 -> dist
```

`DistributionAct (d, g)` applies right `Sigma_0(p)` action of `g` to `d`.

### <a name="val-distributionspecialize"></a>`DistributionSpecialize`

```sml
val DistributionSpecialize : dist -> IntInf.int vector
```

`DistributionSpecialize d` projects `d` onto its classical polynomial moments.

### <a name="val-overconvergentmodularsymbols"></a>`OverconvergentModularSymbols`

```sml
val OverconvergentModularSymbols : {level : int, weight : int, prime : IntInf.int, prec : int} -> oms_space
```

`OverconvergentModularSymbols spec` initializes Pollack-Stevens overconvergent modular symbols.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-overconvergentmodularsymbols.level"></a>`level` | `int` |  |
| <a name="fld-overconvergentmodularsymbols.weight"></a>`weight` | `int` |  |
| <a name="fld-overconvergentmodularsymbols.prime"></a>`prime` | `IntInf.int` |  |
| <a name="fld-overconvergentmodularsymbols.prec"></a>`prec` | `int` |  |

### <a name="val-liftclassicaleigensymbol"></a>`LiftClassicalEigensymbol`

```sml
val LiftClassicalEigensymbol : oms_space * sym -> {symbol : oms, upEigenvalue : Padic.t, slope : int}
```

`LiftClassicalEigensymbol (sp, eigSym)` lifts classical `T_p`\-eigensymbol `eigSym` to a `U_p`\-eigensymbol.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-liftclassicaleigensymbol.symbol"></a>`symbol` | `oms` |  |
| <a name="fld-liftclassicaleigensymbol.upeigenvalue"></a>`upEigenvalue` | `Padic.t` |  |
| <a name="fld-liftclassicaleigensymbol.slope"></a>`slope` | `int` |  |

### <a name="val-evaluateoverconvergent"></a>`EvaluateOverconvergent`

```sml
val EvaluateOverconvergent : oms_space * oms * (Rational.t option * Rational.t option) -> dist
```

`EvaluateOverconvergent (sp, phi, path)` evaluates overconvergent symbol `phi` on `path`.

### <a name="val-upoperator"></a>`UpOperator`

```sml
val UpOperator : oms_space * oms -> oms
```

`UpOperator (sp, phi)` applies Pollack-Stevens `U_p` operator to `phi`.

### <a name="val-isupeigensymbol"></a>`IsUpEigensymbol`

```sml
val IsUpEigensymbol : oms_space * oms * Padic.t -> bool
```

`IsUpEigensymbol (sp, phi, alpha)` tests whether `U_p(phi) = alpha * phi` to precision `M`.

### <a name="val-windingevaluate"></a>`WindingEvaluate`

```sml
val WindingEvaluate : space * sym -> RatPoly.t
```

`WindingEvaluate (m, s)` evaluates modular symbol `s` at the winding element `{0, oo}`.

### <a name="val-windingelement"></a>`WindingElement`

```sml
val WindingElement : space * subspace option -> {coords : Rational.t vector, cuspidalOrder : IntInf.int}
```

`WindingElement (m, subOpt)` computes `{0, oo}` coordinates and cuspidal order on weight-2 `sign = 1` `m`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-windingelement.coords"></a>`coords` | `Rational.t vector` |  |
| <a name="fld-windingelement.cuspidalorder"></a>`cuspidalOrder` | `IntInf.int` |  |

### <a name="val-intersectionpairing"></a>`IntersectionPairing`

```sml
val IntersectionPairing : space * subspace option -> IntMat.t
```

`IntersectionPairing (m, subOpt)` computes the skew-symmetric integer intersection pairing on `H_1(X_0(N), Z)`.

### <a name="val-modulardegree"></a>`ModularDegree`

```sml
val ModularDegree : space * subspace -> IntInf.int
```

`ModularDegree (m, eigSub)` computes the exact algebraic modular degree of optimal quotient `eigSub`.

---

<sub>Generated by runedoc from lib/compat/magma/arith/magma\_modform\_sig.sml; do not edit.</sub>
