# signature L_SERIES

[Arbitrary-precision real and complex numbers](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **L_SERIES**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 22 of 22 entries documented |
| Tests | not listed |
| Source | [lib/math/realinf/l\_series\_sig.sml](../../../../../lib/math/realinf/l_series_sig.sml) |

## Synopsis

```sml
signature L_SERIES
structure LSeries :> L_SERIES
```

| Implementation |  | Source |
| --- | --- | --- |
| [`LSeries`](../str/LSeries.md) |  | [lib/math/realinf/l\_series.sml](../../../../../lib/math/realinf/l_series.sml) |

Pure analytic Dokchitser / Cohen-Molin functional-equation L-series engine
sitting in `lib/math/realinf` so `lib/math/nf` (`bnrL1`), `lib/math/curve`
(`ellL1`, `ellAnalyticRank`, `ellBsd`, `ellHeegner`), `lib/math/modform`,
and `lib/math/lfun` share one cycle-free analytic L-series core.

**Equivalents** PARI/GP `lfuncreate`, `lfuninit`, `lfun`, `lfunlambda`,
`lfunhardy`, `lfunzeros`, `lfunorderzero`, `lfuncheckfeq`, `lfunrootres`,
`lfuntheta`, `lfunthetainit`, `lfunthetacost`, `lfuncost`; FLINT
`acb_dirichlet`; SageMath `Dokchitser`.

## Contents

[Types](#types) &middot;
[Initialization and cost estimation](#initialization-and-cost-estimation) &middot;
[Evaluation, derivatives, zeros, and functional equation](#evaluation-derivatives-zeros-and-functional-equation) &middot;
[Theta series](#theta-series) &middot;
[Algebraic combinators on L-series](#algebraic-combinators-on-l-series)

## Interface

<pre>
signature L_SERIES =
sig
  type <a href="#type-polar_part">polar_part</a> = {
    <a href="#fld-polar_part.pole">pole</a> : ComplexBall.t,
    <a href="#fld-polar_part.principalpart">principalPart</a> : ComplexBall.t list
  }
  type <a href="#type-spec">spec</a> = {
    <a href="#fld-spec.an">an</a> : int -&gt; int -&gt; ComplexBall.t vector,
    <a href="#fld-spec.dualan">dualAn</a> : (int -&gt; int -&gt; ComplexBall.t vector) option,
    <a href="#fld-spec.gammashifts">gammaShifts</a> : ComplexBall.t list,
    <a href="#fld-spec.weight">weight</a> : int,
    <a href="#fld-spec.conductor">conductor</a> : RealBall.t,
    <a href="#fld-spec.rootnumber">rootNumber</a> : ComplexBall.t option,
    <a href="#fld-spec.poles">poles</a> : polar_part list
  }
  type <a href="#type-ldata">ldata</a>
  type <a href="#type-theta_data">theta_data</a>
  type <a href="#type-domain_box">domain_box</a> = {
    <a href="#fld-domain_box.center">center</a> : RealBall.t,
    <a href="#fld-domain_box.halfwidth">halfWidth</a> : RealBall.t,
    <a href="#fld-domain_box.tmax">tMax</a> : RealBall.t,
    <a href="#fld-domain_box.derivorder">derivOrder</a> : int
  }
  val <a href="#val-cost">cost</a> : int -&gt; spec * domain_box -&gt; {<a href="#fld-cost.terms">terms</a> : int, <a href="#fld-cost.workbits">workBits</a> : int}
  val <a href="#val-init">init</a> : int -&gt; spec * domain_box -&gt; ldata
  val <a href="#val-specof">specOf</a> : ldata -&gt; spec
  val <a href="#val-eval">eval</a> : int -&gt; ldata * ComplexBall.t * int -&gt; ComplexBall.t BallAnalysis.approx
  val <a href="#val-lambda">lambda</a> : int -&gt; ldata * ComplexBall.t * int -&gt; ComplexBall.t BallAnalysis.approx
  val <a href="#val-hardy">hardy</a> : int -&gt; ldata * RealBall.t -&gt; RealBall.t BallAnalysis.approx
  val <a href="#val-orderzero">orderZero</a> : int -&gt; ldata * int option -&gt; {<a href="#fld-orderzero.order">order</a> : int, <a href="#fld-orderzero.leadingcoeff">leadingCoeff</a> : ComplexBall.t} BallAnalysis.approx
  val <a href="#val-zeros">zeros</a> : int -&gt; ldata * (RealBall.t * RealBall.t) -&gt; RealBall.t list BallAnalysis.approx
  val <a href="#val-checkfeq">checkFeq</a> : int -&gt; ldata * RealBall.t option -&gt; int
  val <a href="#val-rootres">rootRes</a> : int -&gt; ldata -&gt; {<a href="#fld-rootres.rootnumber">rootNumber</a> : ComplexBall.t, <a href="#fld-rootres.poles">poles</a> : polar_part list} BallAnalysis.approx
  val <a href="#val-thetacost">thetaCost</a> : int -&gt; spec * RealBall.t * int -&gt; int
  val <a href="#val-thetainit">thetaInit</a> : int -&gt; spec * RealBall.t * int -&gt; theta_data
  val <a href="#val-theta">theta</a> : int -&gt; theta_data * ComplexBall.t * int -&gt; ComplexBall.t BallAnalysis.approx
  val <a href="#val-mul">mul</a> : spec * spec -&gt; spec
  val <a href="#val-divl">divL</a> : spec * spec -&gt; spec
  val <a href="#val-dual">dual</a> : spec -&gt; spec
  val <a href="#val-shift">shift</a> : spec * Rational.t -&gt; spec
end
</pre>

## Types

### <a name="type-polar_part"></a>`polar_part`

```sml
type polar_part = {
  pole : ComplexBall.t,
  principalPart : ComplexBall.t list
}
```

Polar singularity `{pole, residue}` of a completed L-function `Lambda(s)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-polar_part.pole"></a>`pole` | `ComplexBall.t` |  |
| <a name="fld-polar_part.principalpart"></a>`principalPart` | `ComplexBall.t list` | Laurent coefficients `(s - pole)^(-1), (s - pole)^(-2), ...`. |

### <a name="type-spec"></a>`spec`

```sml
type spec = {
  an : int -> int -> ComplexBall.t vector,
  dualAn : (int -> int -> ComplexBall.t vector) option,
  gammaShifts : ComplexBall.t list,
  weight : int,
  conductor : RealBall.t,
  rootNumber : ComplexBall.t option,
  poles : polar_part list
}
```

Functional-equation specification of a motivic/analytic L-series `L(s) = sum a_n n^(-s)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-spec.an"></a>`an` | `int -> int -> ComplexBall.t vector` | `an prec n` returns `[a_1, ..., a_n]`. |
| <a name="fld-spec.dualan"></a>`dualAn` | `(int -> int -> ComplexBall.t vector) option` | Dual coefficients `a*_n` (`NONE` if self-dual or conjugate). |
| <a name="fld-spec.gammashifts"></a>`gammaShifts` | `ComplexBall.t list` | `V_j` in `gamma(s) = prod Gamma_R(s + V_j)`. |
| <a name="fld-spec.weight"></a>`weight` | `int` | Motivic weight `k` (`s <-> k - s`). |
| <a name="fld-spec.conductor"></a>`conductor` | `RealBall.t` | Analytic conductor `N > 0`. |
| <a name="fld-spec.rootnumber"></a>`rootNumber` | `ComplexBall.t option` | Root number `eps` (`\|eps\| = 1`); `NONE` to compute from feq. |
| <a name="fld-spec.poles"></a>`poles` | `polar_part list` | Poles of `Lambda(s)` (`[]` if entire). |

### <a name="type-ldata"></a>`ldata`

```sml
type ldata
```

Precomputed evaluation context for a domain box `[sigma_min, sigma_max] x [-tMax, tMax]`.

### <a name="type-theta_data"></a>`theta_data`

```sml
type theta_data
```

Precomputed theta-function evaluator `theta(t)` for `L(s)`.

### <a name="type-domain_box"></a>`domain_box`

```sml
type domain_box = {
  center : RealBall.t,
  halfWidth : RealBall.t,
  tMax : RealBall.t,
  derivOrder : int
}
```

Domain box for precomputation.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-domain_box.center"></a>`center` | `RealBall.t` |  |
| <a name="fld-domain_box.halfwidth"></a>`halfWidth` | `RealBall.t` |  |
| <a name="fld-domain_box.tmax"></a>`tMax` | `RealBall.t` |  |
| <a name="fld-domain_box.derivorder"></a>`derivOrder` | `int` |  |

## Initialization and cost estimation

### <a name="val-cost"></a>`cost`

```sml
val cost : int -> spec * domain_box -> {terms : int, workBits : int}
```

`cost prec (s, box)` estimates `(numTerms, workingBitPrec)` required to evaluate `s` on `box`.

**Equivalents** PARI/GP `lfuncost`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cost.terms"></a>`terms` | `int` |  |
| <a name="fld-cost.workbits"></a>`workBits` | `int` |  |

### <a name="val-init"></a>`init`

```sml
val init : int -> spec * domain_box -> ldata
```

`init prec (s, box)` precomputes inverse-Mellin tables and Dirichlet coefficients for `s` on `box`.

**Equivalents** PARI/GP `lfuninit`.

### <a name="val-specof"></a>`specOf`

```sml
val specOf : ldata -> spec
```

`specOf h` returns the underlying functional-equation specification of `h`.

## Evaluation, derivatives, zeros, and functional equation

### <a name="val-eval"></a>`eval`

```sml
val eval : int -> ldata * ComplexBall.t * int -> ComplexBall.t BallAnalysis.approx
```

`eval prec (h, s, derivOrder)` evaluates the `derivOrder`\-th derivative `L^(derivOrder)(s)`.

**Equivalents** PARI/GP `lfun`.

### <a name="val-lambda"></a>`lambda`

```sml
val lambda : int -> ldata * ComplexBall.t * int -> ComplexBall.t BallAnalysis.approx
```

`lambda prec (h, s, derivOrder)` evaluates the completed L-function `Lambda^(derivOrder)(s)`.

**Equivalents** PARI/GP `lfunlambda`.

### <a name="val-hardy"></a>`hardy`

```sml
val hardy : int -> ldata * RealBall.t -> RealBall.t BallAnalysis.approx
```

`hardy prec (h, t)` evaluates the real-valued Hardy Z-function on the critical line `Re(s) = k/2`.

**Equivalents** PARI/GP `lfunhardy`.

### <a name="val-orderzero"></a>`orderZero`

```sml
val orderZero : int -> ldata * int option -> {order : int, leadingCoeff : ComplexBall.t} BallAnalysis.approx
```

`orderZero prec (h, tolBitsOpt)` computes the analytic order of vanishing at the central point `k/2` and leading derivative.

**Equivalents** PARI/GP `lfunorderzero`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-orderzero.order"></a>`order` | `int` |  |
| <a name="fld-orderzero.leadingcoeff"></a>`leadingCoeff` | `ComplexBall.t` |  |

### <a name="val-zeros"></a>`zeros`

```sml
val zeros : int -> ldata * (RealBall.t * RealBall.t) -> RealBall.t list BallAnalysis.approx
```

`zeros prec (h, tRange)` locates zeros of `L(k/2 + i*t)` for `t` in `[tMin, tMax]`.

**Equivalents** PARI/GP `lfunzeros`.

### <a name="val-checkfeq"></a>`checkFeq`

```sml
val checkFeq : int -> ldata * RealBall.t option -> int
```

`checkFeq prec (h, tOpt)` checks the functional equation at test points, returning the bit accuracy of agreement (`< 0` means good).

**Equivalents** PARI/GP `lfuncheckfeq`.

### <a name="val-rootres"></a>`rootRes`

```sml
val rootRes : int -> ldata -> {rootNumber : ComplexBall.t, poles : polar_part list} BallAnalysis.approx
```

`rootRes prec h` computes the missing root number `eps` and polar residues from the functional equation.

**Equivalents** PARI/GP `lfunrootres`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rootres.rootnumber"></a>`rootNumber` | `ComplexBall.t` |  |
| <a name="fld-rootres.poles"></a>`poles` | `polar_part list` |  |

## Theta series

### <a name="val-thetacost"></a>`thetaCost`

```sml
val thetaCost : int -> spec * RealBall.t * int -> int
```

`thetaCost prec (s, tMin, derivOrder)` estimates the number of terms needed for `theta(t)`.

**Equivalents** PARI/GP `lfunthetacost`.

### <a name="val-thetainit"></a>`thetaInit`

```sml
val thetaInit : int -> spec * RealBall.t * int -> theta_data
```

`thetaInit prec (s, tMin, derivOrder)` precomputes a theta-series evaluator for `s`.

**Equivalents** PARI/GP `lfunthetainit`.

### <a name="val-theta"></a>`theta`

```sml
val theta : int -> theta_data * ComplexBall.t * int -> ComplexBall.t BallAnalysis.approx
```

`theta prec (th, t, derivOrder)` evaluates the `derivOrder`\-th derivative of the theta function at `t`.

**Equivalents** PARI/GP `lfuntheta`.

## Algebraic combinators on L-series

### <a name="val-mul"></a>`mul`

```sml
val mul : spec * spec -> spec
```

`mul (s1, s2)` forms the product L-series `L_1(s) * L_2(s)`.

**Equivalents** PARI/GP `lfunmul`.

### <a name="val-divl"></a>`divL`

```sml
val divL : spec * spec -> spec
```

`divL (s1, s2)` forms the quotient L-series `L_1(s) / L_2(s)`.

**Equivalents** PARI/GP `lfundiv`.

### <a name="val-dual"></a>`dual`

```sml
val dual : spec -> spec
```

`dual s` forms the dual L-series `L*(s)`.

**Equivalents** PARI/GP `lfundual`.

### <a name="val-shift"></a>`shift`

```sml
val shift : spec * Rational.t -> spec
```

`shift (s, d)` forms the shifted L-series `L(s - d)`.

**Equivalents** PARI/GP `lfunshift`.

---

<sub>Generated by runedoc from lib/math/realinf/l\_series\_sig.sml; do not edit.</sub>
