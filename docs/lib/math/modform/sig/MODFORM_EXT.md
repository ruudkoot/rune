# signature MODFORM_EXT

[Modular Forms and Modular Symbols](../README.md) &rsaquo; Mathematics &rsaquo; **MODFORM_EXT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 29 of 29 entries documented |
| Tests | not listed |
| Source | [lib/math/modform/modform\_ext\_sig.sml](../../../../../lib/math/modform/modform_ext_sig.sml) |

## Synopsis

```sml
signature MODFORM_EXT
structure ModFormExt :> MODFORM_EXT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ModFormExt`](../str/ModFormExt.md) |  | [lib/math/modform/modform\_ext.sml](../../../../../lib/math/modform/modform_ext.sml) |

Magma H144-H145 extensions over [`ModForm`](../str/ModForm.md) and [`ModSym`](../str/ModSym.md): half-integral weight
forms, Kohnen plus-space, Shimura lift, Pollack-Stevens truncated
distributions `D_k(p^M)` with explicit `U_p`, winding elements, and modular
degree.

**Equivalents** Magma V2.30 H144 `HalfIntegralWeightForms`, `KohnenPlusSpace`,
`ShimuraLift`, `CohenEisenstein`; Magma V2.30 H145 `OverconvergentModularSymbols`,
`WindingElement`, `ModularDegree`, `IntersectionPairing`.

## Contents

[Types](#types) &middot;
[Half-integral weight modular forms, Kohnen plus-space, and Shimura lift (H144)](#half-integral-weight-modular-forms-kohnen-plus-space-and-shimura-lift-h144) &middot;
[Pollack-Stevens truncated distributions \`D\_k(p^M)\` and \`U\_p\` (H145)](#pollack-stevens-truncated-distributions-dkpm-and-up-h145) &middot;
[Winding elements and algebraic modular degree (H145)](#winding-elements-and-algebraic-modular-degree-h145)

## Interface

<pre>
signature MODFORM_EXT =
sig
  type <a href="#type-half_space">half_space</a>
  type <a href="#type-dist">dist</a>
  type <a href="#type-oms_space">oms_space</a>
  type <a href="#type-oms">oms</a>
  val <a href="#val-halfweightspace">halfWeightSpace</a> : {
    <a href="#fld-halfweightspace.level4n">level4N</a> : int,
    <a href="#fld-halfweightspace.twoweight">twoWeight</a> : int,
    <a href="#fld-halfweightspace.nebentypusopt">nebentypusOpt</a> : (ZnStar.group * ZnStar.dchar) option,
    <a href="#fld-halfweightspace.cuspidal">cuspidal</a> : bool
  } -&gt; half_space
  val <a href="#val-halfweightdim">halfWeightDim</a> : half_space -&gt; int
  val <a href="#val-halfweightbasis">halfWeightBasis</a> : half_space -&gt; ModForm.form list
  val <a href="#val-jacobitheta">jacobiTheta</a> : unit -&gt; ModForm.form
  val <a href="#val-coheneisenstein">cohenEisenstein</a> : int -&gt; ModForm.form
  val <a href="#val-kohnenplusdim">kohnenPlusDim</a> : {<a href="#fld-kohnenplusdim.level4n">level4N</a> : int, <a href="#fld-kohnenplusdim.twoweight">twoWeight</a> : int, <a href="#fld-kohnenplusdim.cuspidal">cuspidal</a> : bool} -&gt; int
  val <a href="#val-kohnenplusbasis">kohnenPlusBasis</a> : half_space -&gt; ModForm.form list
  val <a href="#val-shimuralift">shimuraLift</a> : half_space * ModForm.form * IntInf.int -&gt; ModForm.space * ModForm.form
  val <a href="#val-shimuracoefs">shimuraCoefs</a> : ModForm.form * int * IntInf.int * int -&gt; RatPoly.t vector
  val <a href="#val-distzero">distZero</a> : {<a href="#fld-distzero.prime">prime</a> : IntInf.int, <a href="#fld-distzero.weight">weight</a> : int, <a href="#fld-distzero.prec">prec</a> : int} -&gt; dist
  val <a href="#val-distfrommoments">distFromMoments</a> : {<a href="#fld-distfrommoments.prime">prime</a> : IntInf.int, <a href="#fld-distfrommoments.weight">weight</a> : int, <a href="#fld-distfrommoments.prec">prec</a> : int, <a href="#fld-distfrommoments.moments">moments</a> : IntInf.int vector} -&gt; dist
  val <a href="#val-distmoments">distMoments</a> : dist -&gt; IntInf.int vector
  val <a href="#val-distadd">distAdd</a> : dist * dist -&gt; dist
  val <a href="#val-distscale">distScale</a> : IntInf.int * dist -&gt; dist
  val <a href="#val-distact">distAct</a> : dist * Qfb.sl2 -&gt; dist
  val <a href="#val-distspecialize">distSpecialize</a> : dist -&gt; IntInf.int vector
  val <a href="#val-omsinit">omsInit</a> : {<a href="#fld-omsinit.level">level</a> : int, <a href="#fld-omsinit.weight">weight</a> : int, <a href="#fld-omsinit.prime">prime</a> : IntInf.int, <a href="#fld-omsinit.prec">prec</a> : int} -&gt; oms_space
  val <a href="#val-omsliftclassical">omsLiftClassical</a> : oms_space * ModSym.sym -&gt; {
    <a href="#fld-omsliftclassical.symbol">symbol</a> : oms,
    <a href="#fld-omsliftclassical.upeigenvalue">upEigenvalue</a> : Padic.t,
    <a href="#fld-omsliftclassical.slope">slope</a> : int
  }
  val <a href="#val-omseval">omsEval</a> : oms_space * oms * (Rational.t option * Rational.t option) -&gt; dist
  val <a href="#val-omsapplyup">omsApplyUp</a> : oms_space * oms -&gt; oms
  val <a href="#val-omsisupeigen">omsIsUpEigen</a> : oms_space * oms * Padic.t -&gt; bool
  val <a href="#val-windingeval">windingEval</a> : ModSym.space * ModSym.sym -&gt; RatPoly.t
  val <a href="#val-windingelement">windingElement</a> : ModSym.space * ModSym.subspace option -&gt; {
    <a href="#fld-windingelement.coords">coords</a> : Rational.t vector,
    <a href="#fld-windingelement.cuspidalorder">cuspidalOrder</a> : IntInf.int
  }
  val <a href="#val-intersectionpairing">intersectionPairing</a> : ModSym.space * ModSym.subspace option -&gt; IntMat.t
  val <a href="#val-modulardegree">modularDegree</a> : ModSym.space * ModSym.subspace -&gt; IntInf.int
end
</pre>

## Types

### <a name="type-half_space"></a>`half_space`

```sml
type half_space
```

Half-integral weight modular form space `M_{k+1/2}(Gamma_0(4N), chi)` (or cuspidal / Kohnen plus-space).

### <a name="type-dist"></a>`dist`

```sml
type dist
```

Pollack-Stevens truncated p-adic distribution in `D_k(p^M)` stored by its first `M` moments.

### <a name="type-oms_space"></a>`oms_space`

```sml
type oms_space
```

Ambient Pollack-Stevens overconvergent modular symbols context at level `N`, weight `k`, prime `p`, precision `M`.

### <a name="type-oms"></a>`oms`

```sml
type oms
```

Overconvergent modular symbol `Phi` valued in truncated distributions `D_k(p^M)` on `Gamma_0(lcm(N, p))`.

## Half-integral weight modular forms, Kohnen plus-space, and Shimura lift (H144)

### <a name="val-halfweightspace"></a>`halfWeightSpace`

```sml
val halfWeightSpace : {
  level4N : int,
  twoWeight : int,
  nebentypusOpt : (ZnStar.group * ZnStar.dchar) option,
  cuspidal : bool
} -> half_space
```

`halfWeightSpace {level4N, twoWeight, nebentypusOpt, cuspidal}` initializes `M_{twoWeight/2}(Gamma_0(level4N), chi)`.

Requires `level4N >= 4` divisible by `4` and odd `twoWeight >= 1`. Uses trivial character when `nebentypusOpt = NONE`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) on invalid level, weight, or character.

**Equivalents** Magma V2.30 H144 `HalfIntegralWeightForms`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-halfweightspace.level4n"></a>`level4N` | `int` |  |
| <a name="fld-halfweightspace.twoweight"></a>`twoWeight` | `int` |  |
| <a name="fld-halfweightspace.nebentypusopt"></a>`nebentypusOpt` | `(ZnStar.group * ZnStar.dchar) option` |  |
| <a name="fld-halfweightspace.cuspidal"></a>`cuspidal` | `bool` |  |

### <a name="val-halfweightdim"></a>`halfWeightDim`

```sml
val halfWeightDim : half_space -> int
```

`halfWeightDim hs` returns the exact dimension of half-integral weight space `hs`.

### <a name="val-halfweightbasis"></a>`halfWeightBasis`

```sml
val halfWeightBasis : half_space -> ModForm.form list
```

`halfWeightBasis hs` returns a basis of [`ModForm.form`](../sig/MOD_FORM.md#type-form) spanning `hs`.

### <a name="val-jacobitheta"></a>`jacobiTheta`

```sml
val jacobiTheta : unit -> ModForm.form
```

`jacobiTheta ()` returns the classical weight-`1/2` Jacobi theta series `theta(z) = 1 + 2*sum_{n>=1} q^{n^2}`.

### <a name="val-coheneisenstein"></a>`cohenEisenstein`

```sml
val cohenEisenstein : int -> ModForm.form
```

`cohenEisenstein twoWeight` constructs Cohen's half-integral weight Eisenstein series `H_{twoWeight/2}` for odd `twoWeight >= 3`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `twoWeight < 3` or even.

**Equivalents** Magma V2.30 H144 `CohenEisenstein`; PARI/GP `mfEH`.

### <a name="val-kohnenplusdim"></a>`kohnenPlusDim`

```sml
val kohnenPlusDim : {level4N : int, twoWeight : int, cuspidal : bool} -> int
```

`kohnenPlusDim {level4N, twoWeight, cuspidal}` returns the exact dimension of the Kohnen plus-space `M^+` or `S^+` on `Gamma_0(level4N)`.

Requires `4 | level4N` with `level4N / 4` squarefree and odd `twoWeight >= 3`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) on invalid parameters.

**Equivalents** Magma V2.30 H144 `KohnenPlusSpace`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-kohnenplusdim.level4n"></a>`level4N` | `int` |  |
| <a name="fld-kohnenplusdim.twoweight"></a>`twoWeight` | `int` |  |
| <a name="fld-kohnenplusdim.cuspidal"></a>`cuspidal` | `bool` |  |

### <a name="val-kohnenplusbasis"></a>`kohnenPlusBasis`

```sml
val kohnenPlusBasis : half_space -> ModForm.form list
```

`kohnenPlusBasis hs` computes a basis of the Kohnen plus-space inside `hs`.

For `cuspidal = true`, computes `S^+_{k+1/2}(4N, chi)`; for `cuspidal = false`, includes Cohen-Eisenstein plus-space forms.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `twoWeight < 3` or character does not admit a Kohnen plus-space.

**Equivalents** Magma V2.30 H144 `KohnenPlusSpace`; PARI/GP `mfkohnenbasis`.

### <a name="val-shimuralift"></a>`shimuraLift`

```sml
val shimuraLift : half_space * ModForm.form * IntInf.int -> ModForm.space * ModForm.form
```

`shimuraLift (hs, f, disc)` computes the Shimura lift of `f in hs` at positive squarefree `disc` to integer weight `2k`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `disc < 1` is not squarefree or `twoWeight < 3`.

**Equivalents** Magma V2.30 H144 `ShimuraLift`; PARI/GP `mfshimura`.

### <a name="val-shimuracoefs"></a>`shimuraCoefs`

```sml
val shimuraCoefs : ModForm.form * int * IntInf.int * int -> RatPoly.t vector
```

`shimuraCoefs (f, twoWeight, disc, maxN)` directly computes `[b_1, ..., b_maxN]` of the Shimura lift at squarefree `disc`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `twoWeight < 3` is even, `disc < 1` is not squarefree, or `maxN < 0`.

## Pollack-Stevens truncated distributions \`D\_k(p^M)\` and \`U\_p\` (H145)

### <a name="val-distzero"></a>`distZero`

```sml
val distZero : {prime : IntInf.int, weight : int, prec : int} -> dist
```

`distZero {prime, weight, prec}` returns the zero distribution in `D_weight(prime^prec)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime` if `prime` is not prime or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `weight < 2` or `prec < 1`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-distzero.prime"></a>`prime` | `IntInf.int` |  |
| <a name="fld-distzero.weight"></a>`weight` | `int` |  |
| <a name="fld-distzero.prec"></a>`prec` | `int` |  |

### <a name="val-distfrommoments"></a>`distFromMoments`

```sml
val distFromMoments : {prime : IntInf.int, weight : int, prec : int, moments : IntInf.int vector} -> dist
```

`distFromMoments {prime, weight, prec, moments}` constructs a truncated distribution in `D_weight(prime^prec)` from integer moments.

Moment `j` (`0 <= j < prec`) is reduced modulo `prime^(prec - j)` (Pollack-Stevens filtration `Fil^prec`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime`, [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), or `DimensionMismatch` on invalid arguments.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-distfrommoments.prime"></a>`prime` | `IntInf.int` |  |
| <a name="fld-distfrommoments.weight"></a>`weight` | `int` |  |
| <a name="fld-distfrommoments.prec"></a>`prec` | `int` |  |
| <a name="fld-distfrommoments.moments"></a>`moments` | `IntInf.int vector` |  |

### <a name="val-distmoments"></a>`distMoments`

```sml
val distMoments : dist -> IntInf.int vector
```

`distMoments d` returns the canonical filtration-reduced moment vector `[mu_0, ..., mu_{M-1}]` of `d`.

### <a name="val-distadd"></a>`distAdd`

```sml
val distAdd : dist * dist -> dist
```

`distAdd (d1, d2)` adds two truncated distributions in the same `D_k(p^M)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` if `(prime, weight, prec)` differ.

### <a name="val-distscale"></a>`distScale`

```sml
val distScale : IntInf.int * dist -> dist
```

`distScale (c, d)` scales truncated distribution `d` by integer `c`.

### <a name="val-distact"></a>`distAct`

```sml
val distAct : dist * Qfb.sl2 -> dist
```

`distAct (d, g)` applies the right Pollack-Stevens action of `g in Sigma_0(p)` (`p nmid a`, `p | c`) to `d`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `g` is not in `Sigma_0(p)`.

### <a name="val-distspecialize"></a>`distSpecialize`

```sml
val distSpecialize : dist -> IntInf.int vector
```

`distSpecialize d` projects `d in D_k(p^M)` onto its classical degree-`(k-2)` polynomial moments `[mu_0, ..., mu_{k-2}]`.

### <a name="val-omsinit"></a>`omsInit`

```sml
val omsInit : {level : int, weight : int, prime : IntInf.int, prec : int} -> oms_space
```

`omsInit {level, weight, prime, prec}` initializes Pollack-Stevens overconvergent modular symbols on `Gamma_0(lcm(level, prime))`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime` or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) on invalid parameters.

**Equivalents** Magma V2.30 H145 `OverconvergentModularSymbols`; PARI/GP `mspadicinit`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-omsinit.level"></a>`level` | `int` |  |
| <a name="fld-omsinit.weight"></a>`weight` | `int` |  |
| <a name="fld-omsinit.prime"></a>`prime` | `IntInf.int` |  |
| <a name="fld-omsinit.prec"></a>`prec` | `int` |  |

### <a name="val-omsliftclassical"></a>`omsLiftClassical`

```sml
val omsLiftClassical : oms_space * ModSym.sym -> {
  symbol : oms,
  upEigenvalue : Padic.t,
  slope : int
}
```

`omsLiftClassical (sp, eigSym)` lifts classical `T_p`\-eigensymbol `eigSym` to the unique overconvergent `U_p`\-eigensymbol in `sp`.

Returns `{symbol, upEigenvalue, slope}` where `symbol` satisfies `U_p(symbol) = upEigenvalue * symbol` to precision `M`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `RingMismatch` if `eigSym` is not a valid non-critical eigensymbol for `sp`.

**Equivalents** PARI/GP `mstooms`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-omsliftclassical.symbol"></a>`symbol` | `oms` |  |
| <a name="fld-omsliftclassical.upeigenvalue"></a>`upEigenvalue` | `Padic.t` |  |
| <a name="fld-omsliftclassical.slope"></a>`slope` | `int` |  |

### <a name="val-omseval"></a>`omsEval`

```sml
val omsEval : oms_space * oms * (Rational.t option * Rational.t option) -> dist
```

`omsEval (sp, phi, path)` evaluates overconvergent modular symbol `phi` on unimodular path `(a, b)` as a distribution in `D_k(p^M)`.

**Equivalents** PARI/GP `msomseval`.

### <a name="val-omsapplyup"></a>`omsApplyUp`

```sml
val omsApplyUp : oms_space * oms -> oms
```

`omsApplyUp (sp, phi)` directly applies the Pollack-Stevens `U_p` operator `sum_{a=0}^{p-1} phi | [1, a; 0, p]` to `phi`.

### <a name="val-omsisupeigen"></a>`omsIsUpEigen`

```sml
val omsIsUpEigen : oms_space * oms * Padic.t -> bool
```

`omsIsUpEigen (sp, phi, alpha)` checks whether `omsApplyUp (sp, phi)` agrees with `alpha * phi` on all paths to precision `M`.

## Winding elements and algebraic modular degree (H145)

### <a name="val-windingeval"></a>`windingEval`

```sml
val windingEval : ModSym.space * ModSym.sym -> RatPoly.t
```

`windingEval (m, s)` evaluates modular symbol `s` at the winding element `{0, oo}` of `m`.

**Equivalents** Magma V2.30 H145 `WindingElement`.

### <a name="val-windingelement"></a>`windingElement`

```sml
val windingElement : ModSym.space * ModSym.subspace option -> {
  coords : Rational.t vector,
  cuspidalOrder : IntInf.int
}
```

`windingElement (m, subOpt)` returns the winding element `{0, oo}` as a rational coordinate vector on the cuspidal `+1` lattice.

For weight `2` and `sign = 1`, computes the Manin-Drinfeld projection whose denominator gives the cuspidal order of `[0] - [oo]`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `ModSym.getWeight m <> 2` or `ModSym.getSign m <> 1`.

**Equivalents** Magma V2.30 H145 `WindingElement`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-windingelement.coords"></a>`coords` | `Rational.t vector` |  |
| <a name="fld-windingelement.cuspidalorder"></a>`cuspidalOrder` | `IntInf.int` |  |

### <a name="val-intersectionpairing"></a>`intersectionPairing`

```sml
val intersectionPairing : ModSym.space * ModSym.subspace option -> IntMat.t
```

`intersectionPairing (m, subOpt)` returns the skew-symmetric integer intersection pairing matrix on `H_1(X_0(N), Z)` (or `subOpt`).

Requires `ModSym.getWeight m = 2` and `ModSym.getSign m = 0`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `ModSym.getWeight m <> 2` or `ModSym.getSign m <> 0`.

**Equivalents** Magma V2.30 H145 `IntersectionPairing`.

### <a name="val-modulardegree"></a>`modularDegree`

```sml
val modularDegree : ModSym.space * ModSym.subspace -> IntInf.int
```

`modularDegree (m, eigSub)` computes the exact algebraic modular degree of optimal quotient `eigSub` in weight-2 `sign = 0` space `m`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `ModSym.getWeight m <> 2`, `ModSym.getSign m <> 0`, or `eigSub` is zero.

**Equivalents** Magma V2.30 H145 `ModularDegree`.

---

<sub>Generated by runedoc from lib/math/modform/modform\_ext\_sig.sml; do not edit.</sub>
