# signature MOD_FORM

[Modular Forms](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **MOD_FORM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 53 of 53 entries documented |
| Tests | not listed |
| Source | [lib/math/modform/mod\_form\_sig.sml](../../../../../lib/math/modform/mod_form_sig.sml) |

## Synopsis

```sml
signature MOD_FORM
structure ModForm :> MOD_FORM
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ModForm`](../str/ModForm.md) |  | [lib/math/modform/mod\_form.sml](../../../../../lib/math/modform/mod_form.sml) |

Classical modular forms of integer and half-integral weight on `Gamma_0(N)`
and `Gamma_1(N)` with Nebentypus: trace formula, basis and newform
eigenbasis decomposition, Hecke operators, Atkin-Lehner involutions, cusps,
Fourier expansions, and built-in constructors.

**Equivalents** PARI/GP `mfinit`, `mfspace`, `mfdim`, `mfbasis`,
`mfeigenbasis`, `mfsplit`, `mfhecke`, `mfheckemat`, `mfcoef`, `mfcoefs`,
`mfDelta`, `mfEk`, `mfEH`, `mfTheta`, `mfeisenstein`, `mffromell`,
`mffrometaquo`, `mffromqf`, `mfatkininit`, `mfatkin`,
`mfatkineigenvalues`, `mfcusps`, `mfnumcusps`, `mfcuspval`, `mfcuspwidth`,
`mfcuspisregular`, `mfcosets`, `mftocoset`, `mfconductor`, `mfderiv`,
`mfmul`, `mfdiv`, `mfpow`, `mflinear`, `mfshift`, `mfbd`, `mftonew`,
`mftwist`, `mftraceform`, `mfsturm`, `mftobasis`, `mfembed`, `mffields`,
`mfparams`, `mfdescribe`, `mfisCM`, `mfisequal`, `mfisetaquo`;
SageMath `ModularForms`.

## Contents

[Types](#types) &middot;
[Spaces, dimensions, bases, and eigenforms](#spaces-dimensions-bases-and-eigenforms) &middot;
[Built-in modular forms and constructors](#built-in-modular-forms-and-constructors) &middot;
[Fourier expansions, Hecke, Atkin-Lehner, cusps, and operations](#fourier-expansions-hecke-atkin-lehner-cusps-and-operations) &middot;
[Predicates](#predicates)

## Interface

<pre>
signature MOD_FORM =
sig
  datatype <a href="#type-subspace_kind">subspace_kind</a> =
      <a href="#con-newcuspidal">NewCuspidal</a>
    | <a href="#con-cuspidal">Cuspidal</a>
    | <a href="#con-oldcuspidal">OldCuspidal</a>
    | <a href="#con-eisenstein">Eisenstein</a>
    | <a href="#con-fullspace">FullSpace</a>
    | <a href="#con-dihedralweight1">DihedralWeight1</a>
  type <a href="#type-space">space</a>
  type <a href="#type-form">form</a>
  type <a href="#type-atkin_data">atkin_data</a>
  type <a href="#type-params">params</a> = {
    <a href="#fld-params.level">level</a> : int,
    <a href="#fld-params.weight">weight</a> : Rational.t,
    <a href="#fld-params.nebentypus">nebentypus</a> : ZnStar.group * ZnStar.dchar
  }
  val <a href="#val-dim">dim</a> : params * subspace_kind -&gt; int
  val <a href="#val-sturm">sturm</a> : params * subspace_kind -&gt; int
  val <a href="#val-init">init</a> : params * subspace_kind -&gt; space
  val <a href="#val-spaceof">spaceOf</a> : params * subspace_kind -&gt; space
  val <a href="#val-basis">basis</a> : space -&gt; form list
  val <a href="#val-eigenbasis">eigenBasis</a> : space -&gt; form list
  val <a href="#val-split">split</a> : space * int option -&gt; {<a href="#fld-split.forms">forms</a> : form list, <a href="#fld-split.fields">fields</a> : IntPoly.t list}
  val <a href="#val-tobasis">toBasis</a> : space * form -&gt; Rational.t vector option
  val <a href="#val-params">params</a> : form -&gt; params * IntPoly.t
  val <a href="#val-describe">describe</a> : form -&gt; string
  val <a href="#val-fields">fields</a> : space -&gt; IntPoly.t list
  val <a href="#val-embed">embed</a> : int -&gt; form * int option -&gt; ComplexBall.t vector
  val <a href="#val-delta">delta</a> : unit -&gt; form
  val <a href="#val-ek">ek</a> : int -&gt; form
  val <a href="#val-eh">eh</a> : Rational.t -&gt; form
  val <a href="#val-theta">theta</a> : (ZnStar.group * ZnStar.dchar) option -&gt; form
  val <a href="#val-eisenstein">eisenstein</a> : int * (ZnStar.group * ZnStar.dchar) * (ZnStar.group * ZnStar.dchar) -&gt; form
  val <a href="#val-traceform">traceForm</a> : params -&gt; form
  val <a href="#val-fromell">fromEll</a> : Ell.curve_q -&gt; form
  val <a href="#val-frometaquo">fromEtaQuo</a> : (int * int) list -&gt; form
  val <a href="#val-fromqf">fromQf</a> : IntMat.t * IntPoly.t option -&gt; form
  val <a href="#val-coef">coef</a> : form * int -&gt; RatPoly.t
  val <a href="#val-coefs">coefs</a> : form * int * int option -&gt; RatPoly.t vector
  val <a href="#val-hecke">hecke</a> : space * form * int -&gt; form
  val <a href="#val-heckemat">heckeMat</a> : space * int -&gt; RatMat.t
  val <a href="#val-atkininit">atkinInit</a> : space * int -&gt; atkin_data
  val <a href="#val-atkin">atkin</a> : atkin_data * form -&gt; form
  val <a href="#val-atkineigenvalues">atkinEigenvalues</a> : space * int -&gt; ComplexBall.t vector list
  val <a href="#val-cusps">cusps</a> : int -&gt; Rational.t option list
  val <a href="#val-numcusps">numCusps</a> : int -&gt; int
  val <a href="#val-cuspwidth">cuspWidth</a> : int * Rational.t option -&gt; int
  val <a href="#val-cuspisregular">cuspIsRegular</a> : params * Rational.t option -&gt; bool
  val <a href="#val-cuspval">cuspVal</a> : space * form * Rational.t option -&gt; Rational.t
  val <a href="#val-cosets">cosets</a> : int -&gt; Qfb.sl2 vector
  val <a href="#val-tocoset">toCoset</a> : int * Qfb.sl2 -&gt; Qfb.sl2 * int
  val <a href="#val-conductor">conductor</a> : space * form -&gt; int
  val <a href="#val-linear">linear</a> : form list * Rational.t list -&gt; form
  val <a href="#val-mul">mul</a> : form * form -&gt; form
  val <a href="#val-divf">divF</a> : form * form -&gt; form
  val <a href="#val-pow">pow</a> : form * int -&gt; form
  val <a href="#val-shift">shift</a> : form * int -&gt; form
  val <a href="#val-bd">bd</a> : form * int -&gt; form
  val <a href="#val-deriv">deriv</a> : form * int -&gt; form
  val <a href="#val-tonew">toNew</a> : space * form -&gt; (int * form) list
  val <a href="#val-twist">twist</a> : form * IntInf.int -&gt; form
  val <a href="#val-iscm">isCm</a> : form -&gt; IntInf.int option
  val <a href="#val-isequal">isEqual</a> : form * form -&gt; bool
  val <a href="#val-isetaquo">isEtaQuo</a> : form -&gt; (int * int) list option
end
</pre>

## Types

### <a name="type-subspace_kind"></a>`subspace_kind`

```sml
datatype subspace_kind =
    NewCuspidal
  | Cuspidal
  | OldCuspidal
  | Eisenstein
  | FullSpace
  | DihedralWeight1
```

Subspace selector matching PARI `mfinit` space codes (`0` \= cuspidal new, `1` \= cuspidal, `2` \= old, `3` \= Eisenstein, `4` \= full).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-newcuspidal"></a>`NewCuspidal` |  |  |
| <a name="con-cuspidal"></a>`Cuspidal` |  |  |
| <a name="con-oldcuspidal"></a>`OldCuspidal` |  |  |
| <a name="con-eisenstein"></a>`Eisenstein` |  |  |
| <a name="con-fullspace"></a>`FullSpace` |  |  |
| <a name="con-dihedralweight1"></a>`DihedralWeight1` |  |  |

### <a name="type-space"></a>`space`

```sml
type space
```

Modular form space `M_k(N, chi)` (integer or half-integral weight `k in (1/2)Z`).

### <a name="type-form"></a>`form`

```sml
type form
```

Modular form element belonging to a space or constructed directly (`Delta`, `E_k`, eta quotient, theta, etc.).

### <a name="type-atkin_data"></a>`atkin_data`

```sml
type atkin_data
```

Precomputed Atkin-Lehner `W_Q` operator data (`mfatkininit`).

### <a name="type-params"></a>`params`

```sml
type params = {
  level : int,
  weight : Rational.t,
  nebentypus : ZnStar.group * ZnStar.dchar
}
```

Space parameters `(N, k, chi)` where `k` is a half-integer rational and `chi` is a Dirichlet character.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-params.level"></a>`level` | `int` |  |
| <a name="fld-params.weight"></a>`weight` | `Rational.t` |  |
| <a name="fld-params.nebentypus"></a>`nebentypus` | `ZnStar.group * ZnStar.dchar` |  |

## Spaces, dimensions, bases, and eigenforms

### <a name="val-dim"></a>`dim`

```sml
val dim : params * subspace_kind -> int
```

`dim (p, kind)` computes `dim M_k(N, chi)` (or subspace `kind`) in closed form via Riemann-Roch / trace formula.

**Equivalents** PARI/GP `mfdim`.

### <a name="val-sturm"></a>`sturm`

```sml
val sturm : params * subspace_kind -> int
```

`sturm (p, kind)` returns the Sturm bound `B` such that `f = 0` iff `a_n(f) = 0` for all `n <= B`.

**Equivalents** PARI/GP `mfsturm`.

### <a name="val-init"></a>`init`

```sml
val init : params * subspace_kind -> space
```

`init (p, kind)` initializes the modular form space `M_k(N, chi)` with its basis and trace-form tables.

**Equivalents** PARI/GP `mfinit`.

### <a name="val-spaceof"></a>`spaceOf`

```sml
val spaceOf : params * subspace_kind -> space
```

`spaceOf (p, kind)` returns the subspace descriptor.

**Equivalents** PARI/GP `mfspace`.

### <a name="val-basis"></a>`basis`

```sml
val basis : space -> form list
```

`basis s` returns a basis of modular forms spanning `s`.

**Equivalents** PARI/GP `mfbasis`.

### <a name="val-eigenbasis"></a>`eigenBasis`

```sml
val eigenBasis : space -> form list
```

`eigenBasis s` decomposes the new cuspidal space `s` into Galois-conjugacy orbits of normalized Hecke eigenforms.

**Equivalents** PARI/GP `mfeigenbasis`.

### <a name="val-split"></a>`split`

```sml
val split : space * int option -> {forms : form list, fields : IntPoly.t list}
```

`split (s, dimBoundOpt)` splits `s` into Hecke-irreducible eigenspaces with minimal polynomials.

**Equivalents** PARI/GP `mfsplit`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-split.forms"></a>`forms` | `form list` |  |
| <a name="fld-split.fields"></a>`fields` | `IntPoly.t list` |  |

### <a name="val-tobasis"></a>`toBasis`

```sml
val toBasis : space * form -> Rational.t vector option
```

`toBasis (s, f)` expresses `f` as a coordinate vector in `basis s`.

**Equivalents** PARI/GP `mftobasis`.

### <a name="val-params"></a>`params`

```sml
val params : form -> params * IntPoly.t
```

`params f` returns `(level, weight, nebentypus, fieldPoly)` of `f`.

**Equivalents** PARI/GP `mfparams`.

### <a name="val-describe"></a>`describe`

```sml
val describe : form -> string
```

`describe f` returns a human-readable description of how `f` was constructed.

**Equivalents** PARI/GP `mfdescribe`.

### <a name="val-fields"></a>`fields`

```sml
val fields : space -> IntPoly.t list
```

`fields s` returns the Hecke coefficient field defining polynomials of newforms in `s`.

**Equivalents** PARI/GP `mffields`.

### <a name="val-embed"></a>`embed`

```sml
val embed : int -> form * int option -> ComplexBall.t vector
```

`embed prec (f, embeddingIdxOpt)` computes complex embeddings of the coefficient field of `f`.

**Equivalents** PARI/GP `mfembed`.

## Built-in modular forms and constructors

### <a name="val-delta"></a>`delta`

```sml
val delta : unit -> form
```

`delta ()` constructs Ramanujan's cusp form `Delta(z) in S_{12}(SL_2(Z))`.

**Equivalents** PARI/GP `mfDelta`.

### <a name="val-ek"></a>`ek`

```sml
val ek : int -> form
```

`ek k` constructs the normalized Eisenstein series `E_k(z)` for even `k >= 2`.

**Equivalents** PARI/GP `mfEk`.

### <a name="val-eh"></a>`eh`

```sml
val eh : Rational.t -> form
```

`eh k` constructs Cohen's half-integral weight Eisenstein series `H_k` (`k in (1/2) + Z`).

**Equivalents** PARI/GP `mfEH`.

### <a name="val-theta"></a>`theta`

```sml
val theta : (ZnStar.group * ZnStar.dchar) option -> form
```

`theta psiOpt` constructs the classical weight-`1/2` (or `3/2`) Jacobi theta series.

**Equivalents** PARI/GP `mfTheta`.

### <a name="val-eisenstein"></a>`eisenstein`

```sml
val eisenstein : int * (ZnStar.group * ZnStar.dchar) * (ZnStar.group * ZnStar.dchar) -> form
```

`eisenstein (k, chi1, chi2)` constructs the Eisenstein series `E_k(chi1, chi2)`.

**Equivalents** PARI/GP `mfeisenstein`.

### <a name="val-traceform"></a>`traceForm`

```sml
val traceForm : params -> form
```

`traceForm p` constructs the trace form `Tr M_k(N, chi)`.

**Equivalents** PARI/GP `mftraceform`.

### <a name="val-fromell"></a>`fromEll`

```sml
val fromEll : Ell.curve_q -> form
```

`fromEll e` constructs the weight-2 newform attached to elliptic curve `e / Q` by modularity.

**Equivalents** PARI/GP `mffromell`.

### <a name="val-frometaquo"></a>`fromEtaQuo`

```sml
val fromEtaQuo : (int * int) list -> form
```

`fromEtaQuo pairs` constructs the eta quotient `prod eta(d_i * tau)^{r_i}` from `(d_i, r_i)` pairs.

**Equivalents** PARI/GP `mffrometaquo`.

### <a name="val-fromqf"></a>`fromQf`

```sml
val fromQf : IntMat.t * IntPoly.t option -> form
```

`fromQf (gram, harmonicPolyOpt)` constructs the theta series attached to positive-definite even lattice `gram`.

**Equivalents** PARI/GP `mffromqf`.

## Fourier expansions, Hecke, Atkin-Lehner, cusps, and operations

### <a name="val-coef"></a>`coef`

```sml
val coef : form * int -> RatPoly.t
```

`coef (f, n)` computes the `n`\-th Fourier coefficient `a_n(f)` (`n >= 0`).

**Equivalents** PARI/GP `mfcoef`.

### <a name="val-coefs"></a>`coefs`

```sml
val coefs : form * int * int option -> RatPoly.t vector
```

`coefs (f, n, stepOpt)` returns `[a_0(f), a_1(f), ..., a_n(f)]` (optionally stepping by `step`).

**Equivalents** PARI/GP `mfcoefs`.

### <a name="val-hecke"></a>`hecke`

```sml
val hecke : space * form * int -> form
```

`hecke (s, f, n)` applies the `n`\-th Hecke operator `T_n` to `f in s`.

**Equivalents** PARI/GP `mfhecke`.

### <a name="val-heckemat"></a>`heckeMat`

```sml
val heckeMat : space * int -> RatMat.t
```

`heckeMat (s, n)` computes the matrix of Hecke operator `T_n` on `basis s`.

**Equivalents** PARI/GP `mfheckemat`.

### <a name="val-atkininit"></a>`atkinInit`

```sml
val atkinInit : space * int -> atkin_data
```

`atkinInit (s, q)` precomputes the Atkin-Lehner involution `W_q` on `s` (`q || N`).

**Equivalents** PARI/GP `mfatkininit`.

### <a name="val-atkin"></a>`atkin`

```sml
val atkin : atkin_data * form -> form
```

`atkin (atkinData, f)` applies `W_q` to `f`.

**Equivalents** PARI/GP `mfatkin`.

### <a name="val-atkineigenvalues"></a>`atkinEigenvalues`

```sml
val atkinEigenvalues : space * int -> ComplexBall.t vector list
```

`atkinEigenvalues (s, q)` computes the Atkin-Lehner eigenvalues on newforms of `s` at `q || N`.

**Equivalents** PARI/GP `mfatkineigenvalues`.

### <a name="val-cusps"></a>`cusps`

```sml
val cusps : int -> Rational.t option list
```

`cusps level` lists all inequivalent cusps of `Gamma_0(level)` as rationals (with `NONE` \= `oo`).

**Equivalents** PARI/GP `mfcusps`.

### <a name="val-numcusps"></a>`numCusps`

```sml
val numCusps : int -> int
```

`numCusps level` returns the exact number of cusps of `Gamma_0(level)`.

**Equivalents** PARI/GP `mfnumcusps`.

### <a name="val-cuspwidth"></a>`cuspWidth`

```sml
val cuspWidth : int * Rational.t option -> int
```

`cuspWidth (level, cusp)` computes the width of `cusp` on `Gamma_0(level)`.

**Equivalents** PARI/GP `mfcuspwidth`.

### <a name="val-cuspisregular"></a>`cuspIsRegular`

```sml
val cuspIsRegular : params * Rational.t option -> bool
```

`cuspIsRegular (p, cusp)` tests whether `cusp` is regular for `(N, k, chi)`.

**Equivalents** PARI/GP `mfcuspisregular`.

### <a name="val-cuspval"></a>`cuspVal`

```sml
val cuspVal : space * form * Rational.t option -> Rational.t
```

`cuspVal (s, f, cusp)` computes the order of vanishing of `f` at `cusp`.

**Equivalents** PARI/GP `mfcuspval`.

### <a name="val-cosets"></a>`cosets`

```sml
val cosets : int -> Qfb.sl2 vector
```

`cosets level` returns right coset representatives of `Gamma_0(level)` in `SL_2(Z)`.

**Equivalents** PARI/GP `mfcosets`.

### <a name="val-tocoset"></a>`toCoset`

```sml
val toCoset : int * Qfb.sl2 -> Qfb.sl2 * int
```

`toCoset (level, m)` decomposes `m in SL_2(Z)` as `gamma * r` where `gamma in Gamma_0(level)` and `r` is a coset rep.

**Equivalents** PARI/GP `mftocoset`.

### <a name="val-conductor"></a>`conductor`

```sml
val conductor : space * form -> int
```

`conductor (s, f)` computes the minimal level of modular form `f`.

**Equivalents** PARI/GP `mfconductor`.

### <a name="val-linear"></a>`linear`

```sml
val linear : form list * Rational.t list -> form
```

`linear (forms, coeffs)` forms the linear combination `sum coeffs_i * forms_i`.

**Equivalents** PARI/GP `mflinear`.

### <a name="val-mul"></a>`mul`

```sml
val mul : form * form -> form
```

`mul (f1, f2)` multiplies modular forms `f1` and `f2`.

**Equivalents** PARI/GP `mfmul`.

### <a name="val-divf"></a>`divF`

```sml
val divF : form * form -> form
```

`divF (f1, f2)` divides modular form `f1` by `f2` when holomorphic/meromorphic.

**Equivalents** PARI/GP `mfdiv`.

### <a name="val-pow"></a>`pow`

```sml
val pow : form * int -> form
```

`pow (f, n)` computes `f^n` (`n >= 0`).

**Equivalents** PARI/GP `mfpow`.

### <a name="val-shift"></a>`shift`

```sml
val shift : form * int -> form
```

`shift (f, m)` shifts the `q`\-expansion by `q^m` (dividing by `q^m` when `m < 0`).

**Equivalents** PARI/GP `mfshift`.

### <a name="val-bd"></a>`bd`

```sml
val bd : form * int -> form
```

`bd (f, d)` applies the degeneracy operator `B_d(f)(tau) = f(d * tau)`.

**Equivalents** PARI/GP `mfbd`.

### <a name="val-deriv"></a>`deriv`

```sml
val deriv : form * int -> form
```

`deriv (f, order)` applies the Ramanujan `theta = q d/dq` operator `order` times.

**Equivalents** PARI/GP `mfderiv`.

### <a name="val-tonew"></a>`toNew`

```sml
val toNew : space * form -> (int * form) list
```

`toNew (s, f)` expresses `f` as a sum of `B_d(g)` for newforms `g` of levels dividing `N`.

**Equivalents** PARI/GP `mftonew`.

### <a name="val-twist"></a>`twist`

```sml
val twist : form * IntInf.int -> form
```

`twist (f, disc)` twists `f` by the Kronecker character `(disc / .)`.

**Equivalents** PARI/GP `mftwist`.

## Predicates

### <a name="val-iscm"></a>`isCm`

```sml
val isCm : form -> IntInf.int option
```

`isCm f` returns `SOME D` if newform `f` has complex multiplication by discriminant `D < 0`, else `NONE`.

**Equivalents** PARI/GP `mfisCM`.

### <a name="val-isequal"></a>`isEqual`

```sml
val isEqual : form * form -> bool
```

`isEqual (f1, f2)` checks exact equality of two modular forms using the Sturm bound.

**Equivalents** PARI/GP `mfisequal`.

### <a name="val-isetaquo"></a>`isEtaQuo`

```sml
val isEtaQuo : form -> (int * int) list option
```

`isEtaQuo f` returns `SOME pairs` if `f` is an eta quotient, else `NONE`.

**Equivalents** PARI/GP `mfisetaquo`.

---

<sub>Generated by runedoc from lib/math/modform/mod\_form\_sig.sml; do not edit.</sub>
