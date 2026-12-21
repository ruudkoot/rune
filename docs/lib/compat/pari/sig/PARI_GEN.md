# signature PARI_GEN

[PARI/GP Compatibility Facade](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **PARI_GEN**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 19 of 19 entries documented |
| Tests | not listed |
| Source | [lib/compat/pari/pari\_gen\_sig.sml](../../../../../lib/compat/pari/pari_gen_sig.sml) |

## Synopsis

```sml
signature PARI_GEN
structure PariGen :> PARI_GEN
```

| Implementation |  | Source |
| --- | --- | --- |
| [`PariGen`](../str/PariGen.md) |  | [lib/compat/pari/pari\_gen.sml](../../../../../lib/compat/pari/pari_gen.sml) |

Shallow dynamic GP value model ([`PariGen.gen`](#type-gen)) and immutable GP context.

Every [`PariGen`](../str/PariGen.md) value is a thin wrapper around Rune's strongly typed Layer 1
`lib/math/*` values. No Rune library under `lib/` may ever depend on
`lib/compat/*`. Wave-C domain constructors ([`Nf`](../../../math/nf/str/Nf.md), [`Ell`](../../../math/curve/str/Ell.md), [`ModForm`](../../../math/modform/str/ModForm.md), ...)
are wired when those upper-domain libraries are integrated.

**Equivalents** PARI/GP `GEN`, `t_INT`..`t_MAP`, `type`, `default`.

## Contents

[Dynamic GP value sum type](#dynamic-gp-value-sum-type) &middot;
[Context management](#context-management) &middot;
[Inspection, type tags, and GP text interchange](#inspection-type-tags-and-gp-text-interchange)

## Interface

<pre>
signature PARI_GEN =
sig
  type <a href="#type-var_name">var_name</a> = string
  type <a href="#type-ctx">ctx</a> = {
    <a href="#fld-ctx.bitprec">bitPrec</a> : int,
    <a href="#fld-ctx.seriesprec">seriesPrec</a> : int,
    <a href="#fld-ctx.factorproven">factorProven</a> : bool,
    <a href="#fld-ctx.extraprimes">extraPrimes</a> : IntInf.int list,
    <a href="#fld-ctx.varorder">varOrder</a> : var_name list,
    <a href="#fld-ctx.datacfg">dataCfg</a> : MathData.config,
    <a href="#fld-ctx.budget">budget</a> : MathBudget.t,
    <a href="#fld-ctx.rng">rng</a> : Random.gen
  }
  datatype <a href="#type-gen">gen</a> =
      <a href="#con-gint">GInt</a> of IntInf.int
    | <a href="#con-greal">GReal</a> of RealBall.t
    | <a href="#con-gintmod">GIntMod</a> of Zn.ring * Zn.elem
    | <a href="#con-gfrac">GFrac</a> of Rational.t
    | <a href="#con-gffelt">GFfElt</a> of FiniteField.field * FiniteField.elt
    | <a href="#con-gcomplex">GComplex</a> of ComplexBall.t
    | <a href="#con-gpadic">GPadic</a> of Padic.field * Padic.t
    | <a href="#con-gquad">GQuad</a> of gen * gen * gen
    | <a href="#con-gpolmod">GPolMod</a> of var_name * gen * gen
    | <a href="#con-gpol">GPol</a> of var_name * gen vector
    | <a href="#con-gser">GSer</a> of var_name * int * gen vector
    | <a href="#con-grfrac">GRFrac</a> of var_name * gen * gen
    | <a href="#con-gqfb">GQfb</a> of Qfb.t
    | <a href="#con-gvec">GVec</a> of gen vector
    | <a href="#con-gcol">GCol</a> of gen vector
    | <a href="#con-gmat">GMat</a> of gen vector vector
    | <a href="#con-glist">GList</a> of gen list
    | <a href="#con-gstr">GStr</a> of string
    | <a href="#con-gvecsmall">GVecSmall</a> of int vector
    | <a href="#con-ginf">GInf</a> of int
    | <a href="#con-gmap">GMap</a> of (gen * gen) list
    | <a href="#con-gclosure">GClosure</a> of ctx * gen list -&gt; gen
    | <a href="#con-gznstar">GZnStar</a> of ZnStar.group
    | <a href="#con-gldata">GLData</a> of LSeries.ldata
    | <a href="#con-gltheta">GLTheta</a> of LSeries.theta_data
    | <a href="#con-gprimecert">GPrimeCert</a> of Prime.cert
    | <a href="#con-gintnumtab">GIntNumTab</a> of BallAnalysis.intnum_tab
    | <a href="#con-ggausstab">GGaussTab</a> of BallAnalysis.gauss_tab
    | <a href="#con-gintfunctab">GIntFuncTab</a> of BallAnalysis.intfunc_tab
    | <a href="#con-gsumnumtab">GSumNumTab</a> of BallAnalysis.sumnum_tab
    | <a href="#con-gcftab">GCfTab</a> of BallAnalysis.cf_tab
    | <a href="#con-ggammamellin">GGammaMellin</a> of SpecialBall.gamma_mellin_data
    | <a href="#con-gisomdata">GIsomData</a> of Lattice.isom_data
  type <a href="#type-t">t</a> = gen
  val <a href="#val-defaultctx">defaultCtx</a> : ctx
  val <a href="#val-withbitprec">withBitPrec</a> : ctx * int -&gt; ctx
  val <a href="#val-withseriesprec">withSeriesPrec</a> : ctx * int -&gt; ctx
  val <a href="#val-withfactorproven">withFactorProven</a> : ctx * bool -&gt; ctx
  val <a href="#val-withdatadir">withDataDir</a> : ctx * string option -&gt; ctx
  val <a href="#val-withextraprimes">withExtraPrimes</a> : ctx * IntInf.int list -&gt; ctx
  val <a href="#val-withseed">withSeed</a> : ctx * Word64.word -&gt; ctx
  val <a href="#val-typename">typeName</a> : gen -&gt; string
  val <a href="#val-equal">equal</a> : gen * gen -&gt; bool
  val <a href="#val-formatgen">formatGen</a> : ctx * gen -&gt; string
  val <a href="#val-parsegen">parseGen</a> : ctx * string -&gt; gen
  val <a href="#val-tointopt">toIntOpt</a> : gen -&gt; IntInf.int option
  val <a href="#val-toratopt">toRatOpt</a> : gen -&gt; Rational.t option
  val <a href="#val-torealball">toRealBall</a> : ctx * gen -&gt; RealBall.t
  val <a href="#val-tocomplexball">toComplexBall</a> : ctx * gen -&gt; ComplexBall.t
end
</pre>

## Dynamic GP value sum type

### <a name="type-var_name"></a>`var_name`

```sml
type var_name = string
```

Variable identifier for GP polynomials and power series (`"x"`, `"y"`, ...).

### <a name="type-ctx"></a>`ctx`

```sml
type ctx = {
  bitPrec : int,
  seriesPrec : int,
  factorProven : bool,
  extraPrimes : IntInf.int list,
  varOrder : var_name list,
  dataCfg : MathData.config,
  budget : MathBudget.t,
  rng : Random.gen
}
```

Immutable execution context replacing GP's mutable global defaults (`realbitprecision`, `seriesprecision`, `factor_proven`, `datadir`, `addprimes`, `setrand`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ctx.bitprec"></a>`bitPrec` | `int` |  |
| <a name="fld-ctx.seriesprec"></a>`seriesPrec` | `int` |  |
| <a name="fld-ctx.factorproven"></a>`factorProven` | `bool` |  |
| <a name="fld-ctx.extraprimes"></a>`extraPrimes` | `IntInf.int list` |  |
| <a name="fld-ctx.varorder"></a>`varOrder` | `var_name list` |  |
| <a name="fld-ctx.datacfg"></a>`dataCfg` | `MathData.config` |  |
| <a name="fld-ctx.budget"></a>`budget` | `MathBudget.t` |  |
| <a name="fld-ctx.rng"></a>`rng` | `Random.gen` |  |

### <a name="type-gen"></a>`gen`

```sml
datatype gen =
    GInt of IntInf.int
  | GReal of RealBall.t
  | GIntMod of Zn.ring * Zn.elem
  | GFrac of Rational.t
  | GFfElt of FiniteField.field * FiniteField.elt
  | GComplex of ComplexBall.t
  | GPadic of Padic.field * Padic.t
  | GQuad of gen * gen * gen
  | GPolMod of var_name * gen * gen
  | GPol of var_name * gen vector
  | GSer of var_name * int * gen vector
  | GRFrac of var_name * gen * gen
  | GQfb of Qfb.t
  | GVec of gen vector
  | GCol of gen vector
  | GMat of gen vector vector
  | GList of gen list
  | GStr of string
  | GVecSmall of int vector
  | GInf of int
  | GMap of (gen * gen) list
  | GClosure of ctx * gen list -> gen
  | GZnStar of ZnStar.group
  | GLData of LSeries.ldata
  | GLTheta of LSeries.theta_data
  | GPrimeCert of Prime.cert
  | GIntNumTab of BallAnalysis.intnum_tab
  | GGaussTab of BallAnalysis.gauss_tab
  | GIntFuncTab of BallAnalysis.intfunc_tab
  | GSumNumTab of BallAnalysis.sumnum_tab
  | GCfTab of BallAnalysis.cf_tab
  | GGammaMellin of SpecialBall.gamma_mellin_data
  | GIsomData of Lattice.isom_data
```

Shallow dynamic GP value wrapping Rune's strongly typed `lib/math/*` objects.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-gint"></a>`GInt` | `IntInf.int` | Exact integer (`t_INT`). |
| <a name="con-greal"></a>`GReal` | `RealBall.t` | Certified real ball (`t_REAL`). |
| <a name="con-gintmod"></a>`GIntMod` | `Zn.ring * Zn.elem` | Modular integer (`t_INTMOD`). |
| <a name="con-gfrac"></a>`GFrac` | `Rational.t` | Exact rational (`t_FRAC`). |
| <a name="con-gffelt"></a>`GFfElt` | `FiniteField.field * FiniteField.elt` | Finite field element (`t_FFELT`). |
| <a name="con-gcomplex"></a>`GComplex` | `ComplexBall.t` | Certified complex ball (`t_COMPLEX`). |
| <a name="con-gpadic"></a>`GPadic` | `Padic.field * Padic.t` | p-adic number (`t_PADIC`). |
| <a name="con-gquad"></a>`GQuad` | `gen * gen * gen` | Quadratic number `(pol, c0, c1)` (`t_QUAD`). |
| <a name="con-gpolmod"></a>`GPolMod` | `var_name * gen * gen` | Polynomial modulo polynomial (`t_POLMOD`). |
| <a name="con-gpol"></a>`GPol` | `var_name * gen vector` | Univariate polynomial (`t_POL`). |
| <a name="con-gser"></a>`GSer` | `var_name * int * gen vector` | Power/Laurent series `(var, valn, coeffs)` (`t_SER`). |
| <a name="con-grfrac"></a>`GRFrac` | `var_name * gen * gen` | Rational function `(var, num, den)` (`t_RFRAC`). |
| <a name="con-gqfb"></a>`GQfb` | `Qfb.t` | Binary quadratic form (`t_QFB`). |
| <a name="con-gvec"></a>`GVec` | `gen vector` | Row vector (`t_VEC`). |
| <a name="con-gcol"></a>`GCol` | `gen vector` | Column vector (`t_COL`). |
| <a name="con-gmat"></a>`GMat` | `gen vector vector` | Matrix (`t_MAT`). |
| <a name="con-glist"></a>`GList` | `gen list` | Mutable-style list value (`t_LIST`). |
| <a name="con-gstr"></a>`GStr` | `string` | String literal (`t_STR`). |
| <a name="con-gvecsmall"></a>`GVecSmall` | `int vector` | Machine-integer vector (`t_VECSMALL`). |
| <a name="con-ginf"></a>`GInf` | `int` | Signed infinity (`+1` for `+oo`, `~1` for `-oo`, `t_INFINITY`). |
| <a name="con-gmap"></a>`GMap` | `(gen * gen) list` | Association map (`t_MAP`). |
| <a name="con-gclosure"></a>`GClosure` | `ctx * gen list -> gen` | GP function closure (`t_CLOSURE`). |
| <a name="con-gznstar"></a>`GZnStar` | `ZnStar.group` | Multiplicative group `(Z/NZ)^*` handle. |
| <a name="con-gldata"></a>`GLData` | `LSeries.ldata` | Analytic L-series evaluation handle. |
| <a name="con-gltheta"></a>`GLTheta` | `LSeries.theta_data` | Analytic L-series theta-series handle. |
| <a name="con-gprimecert"></a>`GPrimeCert` | `Prime.cert` | Primality certificate handle. |
| <a name="con-gintnumtab"></a>`GIntNumTab` | `BallAnalysis.intnum_tab` | Double-exponential quadrature table. |
| <a name="con-ggausstab"></a>`GGaussTab` | `BallAnalysis.gauss_tab` | Gauss-Legendre quadrature table. |
| <a name="con-gintfunctab"></a>`GIntFuncTab` | `BallAnalysis.intfunc_tab` | Function-sampling quadrature table. |
| <a name="con-gsumnumtab"></a>`GSumNumTab` | `BallAnalysis.sumnum_tab` | Infinite-summation weight table. |
| <a name="con-gcftab"></a>`GCfTab` | `BallAnalysis.cf_tab` | Continued-fraction evaluation table. |
| <a name="con-ggammamellin"></a>`GGammaMellin` | `SpecialBall.gamma_mellin_data` | Inverse Mellin Gamma-product table. |
| <a name="con-gisomdata"></a>`GIsomData` | `Lattice.isom_data` | Lattice isomorphism invariant handle. |

### <a name="type-t"></a>`t`

```sml
type t = gen
```

Alias for [`gen`](#type-gen) ([`PariGen.t`](#type-t)).

## Context management

### <a name="val-defaultctx"></a>`defaultCtx`

```sml
val defaultCtx : ctx
```

Default immutable GP compatibility context (`bitPrec = 128`, `seriesPrec = 16`, `factorProven = false`).

### <a name="val-withbitprec"></a>`withBitPrec`

```sml
val withBitPrec : ctx * int -> ctx
```

`withBitPrec (c, bits)` returns `c` with `bitPrec = bits`.

### <a name="val-withseriesprec"></a>`withSeriesPrec`

```sml
val withSeriesPrec : ctx * int -> ctx
```

`withSeriesPrec (c, n)` returns `c` with `seriesPrec = n`.

### <a name="val-withfactorproven"></a>`withFactorProven`

```sml
val withFactorProven : ctx * bool -> ctx
```

`withFactorProven (c, flag)` returns `c` with `factorProven = flag`.

### <a name="val-withdatadir"></a>`withDataDir`

```sml
val withDataDir : ctx * string option -> ctx
```

`withDataDir (c, dirOpt)` returns `c` with explicit PARI external data directory `dirOpt`.

### <a name="val-withextraprimes"></a>`withExtraPrimes`

```sml
val withExtraPrimes : ctx * IntInf.int list -> ctx
```

`withExtraPrimes (c, ps)` returns `c` with extra primes `ps` appended.

### <a name="val-withseed"></a>`withSeed`

```sml
val withSeed : ctx * Word64.word -> ctx
```

`withSeed (c, seed)` returns `c` with PRNG reseeded to `seed`.

## Inspection, type tags, and GP text interchange

### <a name="val-typename"></a>`typeName`

```sml
val typeName : gen -> string
```

`typeName g` returns the exact PARI/GP type string (`"t_INT"`, `"t_FRAC"`, `"t_POL"`, ...).

**Equivalents** PARI/GP `type`.

### <a name="val-equal"></a>`equal`

```sml
val equal : gen * gen -> bool
```

`equal (a, b)` tests mathematical equality of two [`gen`](#type-gen) values.

### <a name="val-formatgen"></a>`formatGen`

```sml
val formatGen : ctx * gen -> string
```

`formatGen (c, g)` formats `g` in canonical PARI/GP syntax suitable for differential testing against `gp 2.19.1`.

### <a name="val-parsegen"></a>`parseGen`

```sml
val parseGen : ctx * string -> gen
```

`parseGen (c, text)` parses a PARI/GP output literal expression into [`gen`](#type-gen).

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) on malformed input.

### <a name="val-tointopt"></a>`toIntOpt`

```sml
val toIntOpt : gen -> IntInf.int option
```

`toIntOpt g` extracts `SOME n` if `g = GInt n`, else `NONE`.

### <a name="val-toratopt"></a>`toRatOpt`

```sml
val toRatOpt : gen -> Rational.t option
```

`toRatOpt g` extracts `SOME r` if `g` is [`GInt`](#con-gint) or [`GFrac`](#con-gfrac), else `NONE`.

### <a name="val-torealball"></a>`toRealBall`

```sml
val toRealBall : ctx * gen -> RealBall.t
```

`toRealBall (c, g)` converts numeric `g` into a [`RealBall.t`](../../../math/realinf/sig/REAL_BALL.md#type-t) at `#bitPrec c` bits.

### <a name="val-tocomplexball"></a>`toComplexBall`

```sml
val toComplexBall : ctx * gen -> ComplexBall.t
```

`toComplexBall (c, g)` converts numeric `g` into a [`ComplexBall.t`](../../../math/realinf/sig/COMPLEX_BALL.md#type-t) at `#bitPrec c` bits.

---

<sub>Generated by runedoc from lib/compat/pari/pari\_gen\_sig.sml; do not edit.</sub>
