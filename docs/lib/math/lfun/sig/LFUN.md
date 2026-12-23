# signature LFUN

[Motivic L-Functions and Hypergeometric Motives](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **LFUN**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 26 of 26 entries documented |
| Tests | not listed |
| Source | [lib/math/lfun/lfun\_sig.sml](../../../../../lib/math/lfun/lfun_sig.sml) |

## Synopsis

```sml
signature LFUN
structure LFun :> LFUN
```

| Implementation |  | Source |
| --- | --- | --- |
| [`LFun`](../str/LFun.md) |  | [lib/math/lfun/lfun.sml](../../../../../lib/math/lfun/lfun.sml) |

General motivic L-functions built on [`LSeries`](../../realinf/str/LSeries.md): constructors for Riemann
zeta, Dirichlet L-functions, Dedekind zeta, Hecke L-functions, Artin
L-functions, elliptic curves, genus-2 curves, modular forms, eta quotients,
quadratic forms, twists, symmetric powers, large-height evaluation, and
reconstruction of modular forms from L-functions (`mffromlfun`).

**Equivalents** PARI/GP `lfuncreate`, `lfuninit`, `lfun`, `lfunan`,
`lfunlambda`, `lfunhardy`, `lfunzeros`, `lfunorderzero`, `lfuncheckfeq`,
`lfunconductor`, `lfunrootres`, `lfuncost`, `lfunparams`, `lfuntheta`,
`lfunthetainit`, `lfunthetacost`, `lfunmul`, `lfundiv`, `lfundual`,
`lfunshift`, `lfuntwist`, `lfunsympow`, `lfunartin`, `lfunetaquo`,
`lfungenus2`, `lfunmf`, `lfunmfspec`, `lfunqf`, `lfunlarge`, `mffromlfun`.

## Contents

[Motivic constructors](#motivic-constructors) &middot;
[Algebraic L-function operations](#algebraic-l-function-operations) &middot;
[Evaluation, inspection, large-t, and modular-form reconstruction](#evaluation-inspection-large-t-and-modular-form-reconstruction)

## Interface

<pre>
signature LFUN =
sig
  type <a href="#type-t">t</a>
  val <a href="#val-create">create</a> : LSeries.spec -&gt; t
  val <a href="#val-riemannzeta">riemannZeta</a> : unit -&gt; t
  val <a href="#val-fromdirichlet">fromDirichlet</a> : ZnStar.group * ZnStar.dchar -&gt; t
  val <a href="#val-fromnf">fromNf</a> : Nf.t -&gt; t
  val <a href="#val-fromhecke">fromHecke</a> : Bnr.t * Bnr.ray_char -&gt; t
  val <a href="#val-fromgchar">fromGChar</a> : GChar.t * GChar.chi -&gt; t
  val <a href="#val-fromell">fromEll</a> : Ell.curve_q -&gt; t
  val <a href="#val-fromgenus2">fromGenus2</a> : Rational.t Hyperell.curve -&gt; t
  val <a href="#val-frommf">fromMf</a> : ModForm.space * ModForm.form -&gt; t
  val <a href="#val-frometaquo">fromEtaQuo</a> : (int * int) list -&gt; t
  val <a href="#val-fromqf">fromQf</a> : IntMat.t -&gt; t
  val <a href="#val-fromartin">fromArtin</a> : Nf.t * Galois.t * BallLinAlg.complex_mat list * int -&gt; t
  val <a href="#val-mul">mul</a> : t * t -&gt; t
  val <a href="#val-divl">divL</a> : t * t -&gt; t
  val <a href="#val-dual">dual</a> : t -&gt; t
  val <a href="#val-shift">shift</a> : t * Rational.t -&gt; t
  val <a href="#val-twist">twist</a> : t * ZnStar.group * ZnStar.dchar -&gt; t
  val <a href="#val-sympow">symPow</a> : t * int -&gt; t
  val <a href="#val-tospec">toSpec</a> : t -&gt; LSeries.spec
  val <a href="#val-an">an</a> : int -&gt; t * int -&gt; ComplexBall.t vector
  val <a href="#val-params">params</a> : t -&gt; {<a href="#fld-params.conductor">conductor</a> : RealBall.t, <a href="#fld-params.weight">weight</a> : int, <a href="#fld-params.gammashifts">gammaShifts</a> : ComplexBall.t list, <a href="#fld-params.rootnumber">rootNumber</a> : ComplexBall.t option}
  val <a href="#val-conductor">conductor</a> : int -&gt; t * (IntInf.int * IntInf.int) option -&gt; IntInf.int option
  val <a href="#val-large">large</a> : int -&gt; t * ComplexBall.t -&gt; ComplexBall.t BallAnalysis.approx
  val <a href="#val-mfspec">mfSpec</a> : int -&gt; t * ModForm.space -&gt; ComplexBall.t vector * ComplexBall.t vector
  val <a href="#val-mffromlfun">mfFromLfun</a> : t * ModForm.space -&gt; ModForm.form option
end
</pre>

### <a name="type-t"></a>`t`

```sml
type t
```

High-level motivic L-function object wrapping [`LSeries.spec`](../../realinf/sig/L_SERIES.md#type-spec) with arithmetic metadata.

## Motivic constructors

### <a name="val-create"></a>`create`

```sml
val create : LSeries.spec -> t
```

`create spec` wraps a user-supplied functional-equation [`LSeries.spec`](../../realinf/sig/L_SERIES.md#type-spec) as an [`LFun.t`](#type-t).

**Equivalents** PARI/GP `lfuncreate`.

### <a name="val-riemannzeta"></a>`riemannZeta`

```sml
val riemannZeta : unit -> t
```

`riemannZeta ()` returns the Riemann zeta L-function `zeta(s)`.

### <a name="val-fromdirichlet"></a>`fromDirichlet`

```sml
val fromDirichlet : ZnStar.group * ZnStar.dchar -> t
```

`fromDirichlet (g, chi)` constructs the Dirichlet L-function `L(s, chi)`.

### <a name="val-fromnf"></a>`fromNf`

```sml
val fromNf : Nf.t -> t
```

`fromNf k` constructs the Dedekind zeta function `zeta_K(s)` of number field `k`.

### <a name="val-fromhecke"></a>`fromHecke`

```sml
val fromHecke : Bnr.t * Bnr.ray_char -> t
```

`fromHecke (bnr, chi)` constructs the Hecke L-function `L(s, chi)` of ray class character `chi`.

### <a name="val-fromgchar"></a>`fromGChar`

```sml
val fromGChar : GChar.t * GChar.chi -> t
```

`fromGChar (gc, chi)` constructs the Hecke Grossencharacter L-function `L(s, chi)`.

### <a name="val-fromell"></a>`fromEll`

```sml
val fromEll : Ell.curve_q -> t
```

`fromEll e` constructs the Hasse-Weil L-function `L(E, s)` of elliptic curve `e / Q`.

### <a name="val-fromgenus2"></a>`fromGenus2`

```sml
val fromGenus2 : Rational.t Hyperell.curve -> t
```

`fromGenus2 c` constructs the Hasse-Weil L-function `L(C, s)` of genus-2 curve `c / Q`.

**Equivalents** PARI/GP `lfungenus2`.

### <a name="val-frommf"></a>`fromMf`

```sml
val fromMf : ModForm.space * ModForm.form -> t
```

`fromMf (s, f)` constructs the L-function `L(f, s)` of modular eigenform `f`.

**Equivalents** PARI/GP `lfunmf`.

### <a name="val-frometaquo"></a>`fromEtaQuo`

```sml
val fromEtaQuo : (int * int) list -> t
```

`fromEtaQuo pairs` constructs the L-function attached to an eigenform eta quotient.

**Equivalents** PARI/GP `lfunetaquo`.

### <a name="val-fromqf"></a>`fromQf`

```sml
val fromQf : IntMat.t -> t
```

`fromQf gram` constructs the Epstein zeta function `Z_Q(s)` of positive-definite quadratic form `gram`.

**Equivalents** PARI/GP `lfunqf`.

### <a name="val-fromartin"></a>`fromArtin`

```sml
val fromArtin : Nf.t * Galois.t * BallLinAlg.complex_mat list * int -> t
```

`fromArtin (k, gal, repMatrices, order)` constructs the Artin L-function `L(rho, s)` of representation `rho` of `Gal(K/Q)`.

**Equivalents** PARI/GP `lfunartin`.

## Algebraic L-function operations

### <a name="val-mul"></a>`mul`

```sml
val mul : t * t -> t
```

`mul (l1, l2)` returns `L_1(s) * L_2(s)`.

**Equivalents** PARI/GP `lfunmul`.

### <a name="val-divl"></a>`divL`

```sml
val divL : t * t -> t
```

`divL (l1, l2)` returns `L_1(s) / L_2(s)`.

**Equivalents** PARI/GP `lfundiv`.

### <a name="val-dual"></a>`dual`

```sml
val dual : t -> t
```

`dual l` returns the dual L-function `L*(s)`.

**Equivalents** PARI/GP `lfundual`.

### <a name="val-shift"></a>`shift`

```sml
val shift : t * Rational.t -> t
```

`shift (l, d)` returns `L(s - d)`.

**Equivalents** PARI/GP `lfunshift`.

### <a name="val-twist"></a>`twist`

```sml
val twist : t * ZnStar.group * ZnStar.dchar -> t
```

`twist (l, g, chi)` twists `l` by primitive Dirichlet character `chi`.

**Equivalents** PARI/GP `lfuntwist`.

### <a name="val-sympow"></a>`symPow`

```sml
val symPow : t * int -> t
```

`symPow (l, m)` constructs the `m`\-th symmetric power L-function `L(Sym^m, s)` (for elliptic curves / GL\_2 forms).

**Equivalents** PARI/GP `lfunsympow`.

## Evaluation, inspection, large-t, and modular-form reconstruction

### <a name="val-tospec"></a>`toSpec`

```sml
val toSpec : t -> LSeries.spec
```

`toSpec l` returns the underlying [`LSeries.spec`](../../realinf/sig/L_SERIES.md#type-spec).

### <a name="val-an"></a>`an`

```sml
val an : int -> t * int -> ComplexBall.t vector
```

`an prec (l, n)` returns `[a_1, ..., a_n]` of `l`.

**Equivalents** PARI/GP `lfunan`.

### <a name="val-params"></a>`params`

```sml
val params : t -> {conductor : RealBall.t, weight : int, gammaShifts : ComplexBall.t list, rootNumber : ComplexBall.t option}
```

`params l` returns `(conductor, weight, gammaShifts, rootNumber)` of `l`.

**Equivalents** PARI/GP `lfunparams`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-params.conductor"></a>`conductor` | `RealBall.t` |  |
| <a name="fld-params.weight"></a>`weight` | `int` |  |
| <a name="fld-params.gammashifts"></a>`gammaShifts` | `ComplexBall.t list` |  |
| <a name="fld-params.rootnumber"></a>`rootNumber` | `ComplexBall.t option` |  |

### <a name="val-conductor"></a>`conductor`

```sml
val conductor : int -> t * (IntInf.int * IntInf.int) option -> IntInf.int option
```

`conductor prec (l, setOpt)` numerically identifies an unknown integer conductor `N` of `l` from its functional equation.

**Equivalents** PARI/GP `lfunconductor`.

### <a name="val-large"></a>`large`

```sml
val large : int -> t * ComplexBall.t -> ComplexBall.t BallAnalysis.approx
```

`large prec (l, s)` evaluates `L(s)` at large imaginary height `|Im(s)|` via approximate functional equation / Riemann-Siegel.

**Equivalents** PARI/GP `lfunlarge`.

### <a name="val-mfspec"></a>`mfSpec`

```sml
val mfSpec : int -> t * ModForm.space -> ComplexBall.t vector * ComplexBall.t vector
```

`mfSpec prec (l, s)` computes even and odd critical-value period polynomials of a modular-form L-function.

**Equivalents** PARI/GP `lfunmfspec`.

### <a name="val-mffromlfun"></a>`mfFromLfun`

```sml
val mfFromLfun : t * ModForm.space -> ModForm.form option
```

`mfFromLfun (l, space)` reconstructs a modular form `f` in `space` matching the Dirichlet coefficients of `l`.

**Equivalents** PARI/GP `mffromlfun`.

---

<sub>Generated by runedoc from lib/math/lfun/lfun\_sig.sml; do not edit.</sub>
