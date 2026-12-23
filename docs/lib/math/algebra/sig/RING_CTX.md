# signature RING_CTX

[Core Algebra and Algebraic Domains](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **RING_CTX**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 15 of 15 entries documented |
| Tests | not listed |
| Source | [lib/math/algebra/ring\_ctx\_sig.sml](../../../../../lib/math/algebra/ring_ctx_sig.sml) |

## Synopsis

```sml
signature RING_CTX
structure RingCtx :> RING_CTX
```

| Implementation |  | Source |
| --- | --- | --- |
| [`RingCtx`](../str/RingCtx.md) |  | [lib/math/algebra/ring\_ctx.sml](../../../../../lib/math/algebra/ring_ctx.sml) |

First-class immutable runtime algebraic domain dictionaries ([`RingCtx`](../str/RingCtx.md),
`EuclideanCtx`, `FieldCtx`, `FiniteFieldCtx`, `ValuedFieldCtx`) enabling
generic polynomial, matrix, series, algebra, and curve algorithms over both
static SML rings and runtime-parameterized domains (`Z/nZ`, `F_q`, `Q_p`,
number fields `K`, relative extensions `L/K`).

**Equivalents** FLINT `gr_ctx_t`; SageMath `Parent`; Nemo `Ring`.

## Contents

[Runtime algebraic domain dictionaries](#runtime-algebraic-domain-dictionaries) &middot;
[Built-in canonical contexts](#built-in-canonical-contexts) &middot;
[Generic operations over any context](#generic-operations-over-any-context)

## Interface

<pre>
signature RING_CTX =
sig
  type 'a <a href="#type-ring_ctx">ring_ctx</a> = {
    <a href="#fld-ring_ctx.name">name</a> : string,
    <a href="#fld-ring_ctx.iscommutative">isCommutative</a> : bool,
    <a href="#fld-ring_ctx.characteristic">characteristic</a> : IntInf.int,
    <a href="#fld-ring_ctx.zero">zero</a> : 'a,
    <a href="#fld-ring_ctx.one">one</a> : 'a,
    <a href="#fld-ring_ctx.iszero">isZero</a> : 'a -&gt; bool,
    <a href="#fld-ring_ctx.equal">equal</a> : 'a * 'a -&gt; bool,
    <a href="#fld-ring_ctx.compare">compare</a> : 'a * 'a -&gt; order,
    <a href="#fld-ring_ctx.tostring">toString</a> : 'a -&gt; string,
    <a href="#fld-ring_ctx.add">add</a> : 'a * 'a -&gt; 'a,
    <a href="#fld-ring_ctx.sub">sub</a> : 'a * 'a -&gt; 'a,
    <a href="#fld-ring_ctx.neg">neg</a> : 'a -&gt; 'a,
    <a href="#fld-ring_ctx.mul">mul</a> : 'a * 'a -&gt; 'a,
    <a href="#fld-ring_ctx.fromint">fromInt</a> : IntInf.int -&gt; 'a,
    <a href="#fld-ring_ctx.invopt">invOpt</a> : 'a -&gt; 'a option
  }
  type 'a <a href="#type-euclidean_ctx">euclidean_ctx</a> = {
    <a href="#fld-euclidean_ctx.ring">ring</a> : 'a ring_ctx,
    <a href="#fld-euclidean_ctx.exactdiv">exactDiv</a> : 'a * 'a -&gt; 'a option,
    <a href="#fld-euclidean_ctx.unitnormal">unitNormal</a> : 'a -&gt; {unitPart : 'a, canonical : 'a},
    <a href="#fld-euclidean_ctx.divrem">divRem</a> : 'a * 'a -&gt; 'a * 'a,
    <a href="#fld-euclidean_ctx.gcd">gcd</a> : 'a * 'a -&gt; 'a,
    <a href="#fld-euclidean_ctx.gcdext">gcdExt</a> : 'a * 'a -&gt; {g : 'a, u : 'a, v : 'a}
  }
  type 'a <a href="#type-field_ctx">field_ctx</a> = {
    <a href="#fld-field_ctx.ring">ring</a> : 'a ring_ctx,
    <a href="#fld-field_ctx.inv">inv</a> : 'a -&gt; 'a,
    <a href="#fld-field_ctx.divf">divF</a> : 'a * 'a -&gt; 'a,
    <a href="#fld-field_ctx.fromrational">fromRational</a> : Rational.t -&gt; 'a
  }
  type 'a <a href="#type-finite_field_ctx">finite_field_ctx</a> = {
    <a href="#fld-finite_field_ctx.field">field</a> : 'a field_ctx,
    <a href="#fld-finite_field_ctx.prime">prime</a> : IntInf.int,
    <a href="#fld-finite_field_ctx.degree">degree</a> : int,
    <a href="#fld-finite_field_ctx.order">order</a> : IntInf.int,
    <a href="#fld-finite_field_ctx.primroot">primRoot</a> : 'a,
    <a href="#fld-finite_field_ctx.frobenius">frobenius</a> : 'a * int -&gt; 'a
  }
  type 'a <a href="#type-valued_field_ctx">valued_field_ctx</a> = {
    <a href="#fld-valued_field_ctx.field">field</a> : 'a field_ctx,
    <a href="#fld-valued_field_ctx.valuation">valuation</a> : 'a -&gt; int option,
    <a href="#fld-valued_field_ctx.precision">precision</a> : 'a -&gt; int option
  }
  val <a href="#val-inteuclideanctx">intEuclideanCtx</a> : IntInf.int euclidean_ctx
  val <a href="#val-intringctx">intRingCtx</a> : IntInf.int ring_ctx
  val <a href="#val-ratfieldctx">ratFieldCtx</a> : Rational.t field_ctx
  val <a href="#val-gf2finitefieldctx">gf2FiniteFieldCtx</a> : bool finite_field_ctx
  val <a href="#val-pow">pow</a> : 'a ring_ctx -&gt; 'a * IntInf.int -&gt; 'a
  val <a href="#val-sum">sum</a> : 'a ring_ctx -&gt; 'a list -&gt; 'a
  val <a href="#val-prod">prod</a> : 'a ring_ctx -&gt; 'a list -&gt; 'a
  val <a href="#val-lcm">lcm</a> : 'a euclidean_ctx -&gt; 'a * 'a -&gt; 'a
  val <a href="#val-fieldtoeuclidean">fieldToEuclidean</a> : 'a field_ctx -&gt; 'a euclidean_ctx
  val <a href="#val-polyquotientring">polyQuotientRing</a> : 'a field_ctx -&gt; 'a vector * string -&gt; 'a vector ring_ctx
end
</pre>

## Runtime algebraic domain dictionaries

### <a name="type-ring_ctx"></a>`ring_ctx`

```sml
type 'a ring_ctx = {
  name : string,
  isCommutative : bool,
  characteristic : IntInf.int,
  zero : 'a,
  one : 'a,
  isZero : 'a -> bool,
  equal : 'a * 'a -> bool,
  compare : 'a * 'a -> order,
  toString : 'a -> string,
  add : 'a * 'a -> 'a,
  sub : 'a * 'a -> 'a,
  neg : 'a -> 'a,
  mul : 'a * 'a -> 'a,
  fromInt : IntInf.int -> 'a,
  invOpt : 'a -> 'a option
}
```

Runtime dictionary for a unital ring (possibly non-commutative).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ring_ctx.name"></a>`name` | `string` |  |
| <a name="fld-ring_ctx.iscommutative"></a>`isCommutative` | `bool` |  |
| <a name="fld-ring_ctx.characteristic"></a>`characteristic` | `IntInf.int` |  |
| <a name="fld-ring_ctx.zero"></a>`zero` | `'a` |  |
| <a name="fld-ring_ctx.one"></a>`one` | `'a` |  |
| <a name="fld-ring_ctx.iszero"></a>`isZero` | `'a -> bool` |  |
| <a name="fld-ring_ctx.equal"></a>`equal` | `'a * 'a -> bool` |  |
| <a name="fld-ring_ctx.compare"></a>`compare` | `'a * 'a -> order` |  |
| <a name="fld-ring_ctx.tostring"></a>`toString` | `'a -> string` |  |
| <a name="fld-ring_ctx.add"></a>`add` | `'a * 'a -> 'a` |  |
| <a name="fld-ring_ctx.sub"></a>`sub` | `'a * 'a -> 'a` |  |
| <a name="fld-ring_ctx.neg"></a>`neg` | `'a -> 'a` |  |
| <a name="fld-ring_ctx.mul"></a>`mul` | `'a * 'a -> 'a` |  |
| <a name="fld-ring_ctx.fromint"></a>`fromInt` | `IntInf.int -> 'a` |  |
| <a name="fld-ring_ctx.invopt"></a>`invOpt` | `'a -> 'a option` |  |

### <a name="type-euclidean_ctx"></a>`euclidean_ctx`

```sml
type 'a euclidean_ctx = {
  ring : 'a ring_ctx,
  exactDiv : 'a * 'a -> 'a option,
  unitNormal : 'a -> {unitPart : 'a, canonical : 'a},
  divRem : 'a * 'a -> 'a * 'a,
  gcd : 'a * 'a -> 'a,
  gcdExt : 'a * 'a -> {g : 'a, u : 'a, v : 'a}
}
```

Runtime dictionary for a Euclidean domain.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-euclidean_ctx.ring"></a>`ring` | `'a ring_ctx` |  |
| <a name="fld-euclidean_ctx.exactdiv"></a>`exactDiv` | `'a * 'a -> 'a option` |  |
| <a name="fld-euclidean_ctx.unitnormal"></a>`unitNormal` | `'a -> {unitPart : 'a, canonical : 'a}` |  |
| <a name="fld-euclidean_ctx.divrem"></a>`divRem` | `'a * 'a -> 'a * 'a` |  |
| <a name="fld-euclidean_ctx.gcd"></a>`gcd` | `'a * 'a -> 'a` |  |
| <a name="fld-euclidean_ctx.gcdext"></a>`gcdExt` | `'a * 'a -> {g : 'a, u : 'a, v : 'a}` |  |

### <a name="type-field_ctx"></a>`field_ctx`

```sml
type 'a field_ctx = {
  ring : 'a ring_ctx,
  inv : 'a -> 'a,
  divF : 'a * 'a -> 'a,
  fromRational : Rational.t -> 'a
}
```

Runtime dictionary for an exact field.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-field_ctx.ring"></a>`ring` | `'a ring_ctx` |  |
| <a name="fld-field_ctx.inv"></a>`inv` | `'a -> 'a` |  |
| <a name="fld-field_ctx.divf"></a>`divF` | `'a * 'a -> 'a` |  |
| <a name="fld-field_ctx.fromrational"></a>`fromRational` | `Rational.t -> 'a` |  |

### <a name="type-finite_field_ctx"></a>`finite_field_ctx`

```sml
type 'a finite_field_ctx = {
  field : 'a field_ctx,
  prime : IntInf.int,
  degree : int,
  order : IntInf.int,
  primRoot : 'a,
  frobenius : 'a * int -> 'a
}
```

Runtime dictionary for a finite field `F_{p^n}`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-finite_field_ctx.field"></a>`field` | `'a field_ctx` |  |
| <a name="fld-finite_field_ctx.prime"></a>`prime` | `IntInf.int` |  |
| <a name="fld-finite_field_ctx.degree"></a>`degree` | `int` |  |
| <a name="fld-finite_field_ctx.order"></a>`order` | `IntInf.int` |  |
| <a name="fld-finite_field_ctx.primroot"></a>`primRoot` | `'a` |  |
| <a name="fld-finite_field_ctx.frobenius"></a>`frobenius` | `'a * int -> 'a` |  |

### <a name="type-valued_field_ctx"></a>`valued_field_ctx`

```sml
type 'a valued_field_ctx = {
  field : 'a field_ctx,
  valuation : 'a -> int option,
  precision : 'a -> int option
}
```

Runtime dictionary for a discrete valuation field (`Q_p`, `K((t))`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-valued_field_ctx.field"></a>`field` | `'a field_ctx` |  |
| <a name="fld-valued_field_ctx.valuation"></a>`valuation` | `'a -> int option` |  |
| <a name="fld-valued_field_ctx.precision"></a>`precision` | `'a -> int option` |  |

## Built-in canonical contexts

### <a name="val-inteuclideanctx"></a>`intEuclideanCtx`

```sml
val intEuclideanCtx : IntInf.int euclidean_ctx
```

Runtime Euclidean context for `Z = IntInf.int`.

### <a name="val-intringctx"></a>`intRingCtx`

```sml
val intRingCtx : IntInf.int ring_ctx
```

Runtime ring context for `Z = IntInf.int`.

### <a name="val-ratfieldctx"></a>`ratFieldCtx`

```sml
val ratFieldCtx : Rational.t field_ctx
```

Runtime field context for `Q = Rational.t`.

### <a name="val-gf2finitefieldctx"></a>`gf2FiniteFieldCtx`

```sml
val gf2FiniteFieldCtx : bool finite_field_ctx
```

Runtime finite-field context for `F_2 = bool`.

## Generic operations over any context

### <a name="val-pow"></a>`pow`

```sml
val pow : 'a ring_ctx -> 'a * IntInf.int -> 'a
```

`pow ctx (a, n)` computes `a^n` in `ctx` by binary exponentiation (`n < 0` uses `invOpt`).

**Raises** [`MathError.Error`](../sig/MATH_ERROR.md#exn-error) with `DivByZero` if `n < 0` and `a` is not a unit.

### <a name="val-sum"></a>`sum`

```sml
val sum : 'a ring_ctx -> 'a list -> 'a
```

`sum ctx xs` sums the elements of `xs` in `ctx`, returning `#zero ctx` for `[]`.

### <a name="val-prod"></a>`prod`

```sml
val prod : 'a ring_ctx -> 'a list -> 'a
```

`prod ctx xs` multiplies the elements of `xs` in `ctx`, returning `#one ctx` for `[]`.

### <a name="val-lcm"></a>`lcm`

```sml
val lcm : 'a euclidean_ctx -> 'a * 'a -> 'a
```

`lcm ctx (a, b)` computes the canonical least common multiple in `ctx`.

### <a name="val-fieldtoeuclidean"></a>`fieldToEuclidean`

```sml
val fieldToEuclidean : 'a field_ctx -> 'a euclidean_ctx
```

`fieldToEuclidean ctx` views any [`field_ctx`](#type-field_ctx) as a [`euclidean_ctx`](#type-euclidean_ctx).

### <a name="val-polyquotientring"></a>`polyQuotientRing`

```sml
val polyQuotientRing : 'a field_ctx -> 'a vector * string -> 'a vector ring_ctx
```

`polyQuotientRing ctx (modulus, varName)` builds a ring context for `K[x]/(modulus)` when `K` is a field.

**Raises** [`MathError.Error`](../sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `modulus` is constant or empty.

---

<sub>Generated by runedoc from lib/math/algebra/ring\_ctx\_sig.sml; do not edit.</sub>
