# signature HGM

[Motivic L-Functions and Hypergeometric Motives](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **HGM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 13 of 13 entries documented |
| Tests | not listed |
| Source | [lib/math/lfun/hgm\_sig.sml](../../../../../lib/math/lfun/hgm_sig.sml) |

## Synopsis

```sml
signature HGM
structure Hgm :> HGM
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Hgm`](../str/Hgm.md) |  | [lib/math/lfun/hgm.sml](../../../../../lib/math/lfun/hgm.sml) |

Hypergeometric motives (`hgm*`): cyclotomic/gamma/alpha parameter
representations, trace formulas, Euler factors, enumeration by degree,
twists, and L-function construction (`lfunhgm`).

**Equivalents** PARI/GP `hgminit`, `hgmalpha`, `hgmgamma`, `hgmparams`,
`hgmcyclo`, `hgmcoef`, `hgmcoefs`, `hgmeulerfactor`, `hgmbydegree`,
`hgmtwist`, `hgmissymmetrical`, `lfunhgm`.

## Contents

[Construction and parameter conversions](#construction-and-parameter-conversions) &middot;
[Trace coefficients, Euler factors, and motivic L-functions](#trace-coefficients-euler-factors-and-motivic-l-functions)

## Interface

<pre>
signature HGM =
sig
  type <a href="#type-t">t</a>
  val <a href="#val-init">init</a> : int list * int list -&gt; t
  val <a href="#val-alpha">alpha</a> : t -&gt; Rational.t vector * Rational.t vector
  val <a href="#val-gamma">gamma</a> : t -&gt; (int * int) list
  val <a href="#val-cyclo">cyclo</a> : t -&gt; int list * int list
  val <a href="#val-params">params</a> : t -&gt; {<a href="#fld-params.degree">degree</a> : int, <a href="#fld-params.weight">weight</a> : int, <a href="#fld-params.hodge">hodge</a> : int vector, <a href="#fld-params.mconst">mConst</a> : Rational.t}
  val <a href="#val-issymmetrical">isSymmetrical</a> : t -&gt; bool
  val <a href="#val-twist">twist</a> : t * IntInf.int -&gt; t
  val <a href="#val-bydegree">byDegree</a> : int * int option -&gt; t list
  val <a href="#val-coef">coef</a> : t * Rational.t * IntInf.int -&gt; IntInf.int
  val <a href="#val-coefs">coefs</a> : t * Rational.t * int -&gt; IntInf.int vector
  val <a href="#val-eulerfactor">eulerFactor</a> : t * Rational.t * IntInf.int -&gt; IntPoly.t
  val <a href="#val-tolfun">toLFun</a> : t * Rational.t -&gt; LFun.t
end
</pre>

### <a name="type-t"></a>`t`

```sml
type t
```

Precomputed hypergeometric motive family `H(alpha, beta; t)`.

## Construction and parameter conversions

### <a name="val-init"></a>`init`

```sml
val init : int list * int list -> t
```

`init (cycloA, cycloB)` initializes a hypergeometric motive from cyclotomic parameter lists `(A, B)`.

**Equivalents** PARI/GP `hgminit`.

### <a name="val-alpha"></a>`alpha`

```sml
val alpha : t -> Rational.t vector * Rational.t vector
```

`alpha h` returns the sorted rational parameter vectors `(alpha, beta)` in `(0, 1]^d`.

**Equivalents** PARI/GP `hgmalpha`.

### <a name="val-gamma"></a>`gamma`

```sml
val gamma : t -> (int * int) list
```

`gamma h` returns the signed integer Gamma-factor exponents `gamma_v` (`sum v * gamma_v = 0`).

**Equivalents** PARI/GP `hgmgamma`.

### <a name="val-cyclo"></a>`cyclo`

```sml
val cyclo : t -> int list * int list
```

`cyclo h` returns the cyclotomic index lists `(A, B)`.

**Equivalents** PARI/GP `hgmcyclo`.

### <a name="val-params"></a>`params`

```sml
val params : t -> {degree : int, weight : int, hodge : int vector, mConst : Rational.t}
```

`params h` returns `(degree, weight, HodgeVector, M_constant)` of `h`.

**Equivalents** PARI/GP `hgmparams`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-params.degree"></a>`degree` | `int` |  |
| <a name="fld-params.weight"></a>`weight` | `int` |  |
| <a name="fld-params.hodge"></a>`hodge` | `int vector` |  |
| <a name="fld-params.mconst"></a>`mConst` | `Rational.t` |  |

### <a name="val-issymmetrical"></a>`isSymmetrical`

```sml
val isSymmetrical : t -> bool
```

`isSymmetrical h` returns `true` iff `h` is self-twist symmetrical (`alpha + beta = 1` up to shift).

**Equivalents** PARI/GP `hgmissymmetrical`.

### <a name="val-twist"></a>`twist`

```sml
val twist : t * IntInf.int -> t
```

`twist (h, d)` twists hypergeometric motive `h` by quadratic discriminant `d`.

**Equivalents** PARI/GP `hgmtwist`.

### <a name="val-bydegree"></a>`byDegree`

```sml
val byDegree : int * int option -> t list
```

`byDegree (deg, weightOpt)` enumerates all irreducible hypergeometric motive families of degree `deg` (and optional weight).

**Equivalents** PARI/GP `hgmbydegree`.

## Trace coefficients, Euler factors, and motivic L-functions

### <a name="val-coef"></a>`coef`

```sml
val coef : t * Rational.t * IntInf.int -> IntInf.int
```

`coef (h, tVal, p)` computes the Frobenius trace `a_p(H(tVal))` at prime `p`.

**Equivalents** PARI/GP `hgmcoef`.

### <a name="val-coefs"></a>`coefs`

```sml
val coefs : t * Rational.t * int -> IntInf.int vector
```

`coefs (h, tVal, maxN)` computes `[a_1, ..., a_maxN]` of `H(tVal)`.

**Equivalents** PARI/GP `hgmcoefs`.

### <a name="val-eulerfactor"></a>`eulerFactor`

```sml
val eulerFactor : t * Rational.t * IntInf.int -> IntPoly.t
```

`eulerFactor (h, tVal, p)` computes the local Euler factor `L_p(H(tVal), T) in Z[T]` at prime `p`.

**Equivalents** PARI/GP `hgmeulerfactor`.

### <a name="val-tolfun"></a>`toLFun`

```sml
val toLFun : t * Rational.t -> LFun.t
```

`toLFun (h, tVal)` constructs the global motivic [`LFun.t`](../sig/LFUN.md#type-t) of `H(tVal)` (with wild-prime conductor determination).

**Equivalents** PARI/GP `lfunhgm`.

---

<sub>Generated by runedoc from lib/math/lfun/hgm\_sig.sml; do not edit.</sub>
