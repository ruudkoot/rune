# signature MAGMA_FLD_AC

[Magma V2.30 Fields, Local Rings, and Function Fields Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_FLD_AC**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 24 of 24 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/fields/magma\_alg\_ext\_sig.sml](../../../../../lib/compat/magma/fields/magma_alg_ext_sig.sml) |

## Synopsis

```sml
signature MAGMA_FLD_AC
structure MagmaFldAC :> MAGMA_FLD_AC where type 'k closure = 'k AlgClosure.closure and type 'k elt = 'k AlgClosure.elt
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaFldAC`](../str/MagmaFldAC.md) | Magma V2.30 typed compatibility facades for Algebraically Closed Fields (`H44`), Valuation Rings (`H54`), and Galois Rings (`H55`). | [lib/compat/magma/fields/magma\_alg\_ext.sml](../../../../../lib/compat/magma/fields/magma_alg_ext.sml) |

Magma V2.30 Algebraically Closed Fields compatibility facade (`H44`).

**Equivalents** Magma V2.30 H44 [`AlgebraicClosure`](#val-algebraicclosure), [`Roots`](#val-roots), [`Factorization`](#val-factorization),
[`Simplify`](#val-simplify), [`Prune`](#val-prune), [`MinimalPolynomial`](#val-minimalpolynomial), [`AbsoluteDegree`](#val-absolutedegree), [`Conjugates`](#val-conjugates).

## Interface

<pre>
signature MAGMA_FLD_AC =
sig
  type 'k <a href="#type-closure">closure</a>
  type 'k <a href="#type-elt">elt</a>
  type ('k, 'a) <a href="#type-split_result">split_result</a> = ('k, 'a) AlgClosure.split_result
  val <a href="#val-algebraicclosure">AlgebraicClosure</a> : MathBudget.t * 'k RingCtx.field_ctx -&gt; 'k closure
  val <a href="#val-basefield">BaseField</a> : 'k closure -&gt; 'k RingCtx.field_ctx
  val <a href="#val-zero">Zero</a> : 'k closure -&gt; 'k elt
  val <a href="#val-one">One</a> : 'k closure -&gt; 'k elt
  val <a href="#val-frombase">FromBase</a> : 'k closure * 'k -&gt; 'k elt
  val <a href="#val-adjoinroot">AdjoinRoot</a> : 'k closure * 'k elt vector -&gt; 'k closure * 'k elt
  val <a href="#val-roots">Roots</a> : 'k closure * 'k elt vector -&gt; 'k closure * ('k elt * int) list
  val <a href="#val-factorization">Factorization</a> :
      'k closure * 'k elt PolyCtx.poly
      -&gt; 'k closure * ('k elt * ('k elt PolyCtx.poly * int) list)
  val <a href="#val-add">Add</a> : 'k closure * 'k elt * 'k elt -&gt; 'k elt
  val <a href="#val-sub">Sub</a> : 'k closure * 'k elt * 'k elt -&gt; 'k elt
  val <a href="#val-neg">Neg</a> : 'k closure * 'k elt -&gt; 'k elt
  val <a href="#val-mul">Mul</a> : 'k closure * 'k elt * 'k elt -&gt; 'k elt
  val <a href="#val-inv">Inv</a> : 'k closure * 'k elt -&gt; ('k, 'k elt) split_result
  val <a href="#val-iszero">IsZero</a> : 'k closure * 'k elt -&gt; 'k closure * bool
  val <a href="#val-equal">Equal</a> : 'k closure * 'k elt * 'k elt -&gt; 'k closure * bool
  val <a href="#val-simplify">Simplify</a> : 'k closure -&gt; 'k closure
  val <a href="#val-prune">Prune</a> : 'k closure -&gt; 'k closure
  val <a href="#val-minimalpolynomial">MinimalPolynomial</a> : 'k closure * 'k elt -&gt; 'k closure * 'k vector
  val <a href="#val-absolutedegree">AbsoluteDegree</a> : 'k closure * 'k elt -&gt; 'k closure * int
  val <a href="#val-conjugates">Conjugates</a> : 'k closure * 'k elt -&gt; 'k closure * 'k elt list
  val <a href="#val-tostring">ToString</a> : 'k closure * 'k elt -&gt; string
end
</pre>

### <a name="type-closure"></a>`closure`

```sml
type 'k closure
```

Immutable algebraic closure state ([`AlgClosure.closure`](../../../math/algebra/sig/ALG_CLOSURE.md#type-closure)).

### <a name="type-elt"></a>`elt`

```sml
type 'k elt
```

Algebraic closure element ([`AlgClosure.elt`](../../../math/algebra/sig/ALG_CLOSURE.md#type-elt)).

### <a name="type-split_result"></a>`split_result`

```sml
type ('k, 'a) split_result = ('k, 'a) AlgClosure.split_result
```

Split result for inversion ([`AlgClosure.split_result`](../../../math/algebra/sig/ALG_CLOSURE.md#type-split_result)).

### <a name="val-algebraicclosure"></a>`AlgebraicClosure`

```sml
val AlgebraicClosure : MathBudget.t * 'k RingCtx.field_ctx -> 'k closure
```

`AlgebraicClosure (bdg, baseCtx)` constructs `Kbar` over `baseCtx`.

### <a name="val-basefield"></a>`BaseField`

```sml
val BaseField : 'k closure -> 'k RingCtx.field_ctx
```

`BaseField ac` returns the underlying base [`RingCtx.field_ctx`](../../../math/algebra/sig/RING_CTX.md#type-field_ctx).

### <a name="val-zero"></a>`Zero`

```sml
val Zero : 'k closure -> 'k elt
```

`Zero ac` returns `0` in `ac`.

### <a name="val-one"></a>`One`

```sml
val One : 'k closure -> 'k elt
```

`One ac` returns `1` in `ac`.

### <a name="val-frombase"></a>`FromBase`

```sml
val FromBase : 'k closure * 'k -> 'k elt
```

`FromBase (ac, c)` embeds base element `c` into `ac`.

### <a name="val-adjoinroot"></a>`AdjoinRoot`

```sml
val AdjoinRoot : 'k closure * 'k elt vector -> 'k closure * 'k elt
```

`AdjoinRoot (ac, poly)` adjoins a formal root of monic `poly`.

### <a name="val-roots"></a>`Roots`

```sml
val Roots : 'k closure * 'k elt vector -> 'k closure * ('k elt * int) list
```

`Roots (ac, poly)` splits `poly` over `ac` into `(ac', [(root, mult)])`.

### <a name="val-factorization"></a>`Factorization`

```sml
val Factorization :
    'k closure * 'k elt PolyCtx.poly
    -> 'k closure * ('k elt * ('k elt PolyCtx.poly * int) list)
```

`Factorization (ac, poly)` splits `poly` into linear factors over `ac`.

### <a name="val-add"></a>`Add`

```sml
val Add : 'k closure * 'k elt * 'k elt -> 'k elt
```

`Add (ac, a, b)` returns `a + b`.

### <a name="val-sub"></a>`Sub`

```sml
val Sub : 'k closure * 'k elt * 'k elt -> 'k elt
```

`Sub (ac, a, b)` returns `a - b`.

### <a name="val-neg"></a>`Neg`

```sml
val Neg : 'k closure * 'k elt -> 'k elt
```

`Neg (ac, a)` returns `-a`.

### <a name="val-mul"></a>`Mul`

```sml
val Mul : 'k closure * 'k elt * 'k elt -> 'k elt
```

`Mul (ac, a, b)` returns `a * b`.

### <a name="val-inv"></a>`Inv`

```sml
val Inv : 'k closure * 'k elt -> ('k, 'k elt) split_result
```

`Inv (ac, a)` computes `a^-1`, splitting if `a` shares a factor with a modulus.

### <a name="val-iszero"></a>`IsZero`

```sml
val IsZero : 'k closure * 'k elt -> 'k closure * bool
```

`IsZero (ac, a)` tests exact zero-equivalence of `a`.

### <a name="val-equal"></a>`Equal`

```sml
val Equal : 'k closure * 'k elt * 'k elt -> 'k closure * bool
```

`Equal (ac, a, b)` tests exact equality `a = b`.

### <a name="val-simplify"></a>`Simplify`

```sml
val Simplify : 'k closure -> 'k closure
```

`Simplify ac` simplifies the triangular ideal of `ac`.

### <a name="val-prune"></a>`Prune`

```sml
val Prune : 'k closure -> 'k closure
```

`Prune ac` removes unused algebraic generators from `ac`.

### <a name="val-minimalpolynomial"></a>`MinimalPolynomial`

```sml
val MinimalPolynomial : 'k closure * 'k elt -> 'k closure * 'k vector
```

`MinimalPolynomial (ac, a)` computes the monic minimal polynomial of `a` over `BaseField ac`.

### <a name="val-absolutedegree"></a>`AbsoluteDegree`

```sml
val AbsoluteDegree : 'k closure * 'k elt -> 'k closure * int
```

`AbsoluteDegree (ac, a)` returns `[K(a) : K]`.

### <a name="val-conjugates"></a>`Conjugates`

```sml
val Conjugates : 'k closure * 'k elt -> 'k closure * 'k elt list
```

`Conjugates (ac, a)` returns all Galois conjugates of `a` over `BaseField ac`.

### <a name="val-tostring"></a>`ToString`

```sml
val ToString : 'k closure * 'k elt -> string
```

`ToString (ac, a)` formats `a` in ASCII notation.

---

<sub>Generated by runedoc from lib/compat/magma/fields/magma\_alg\_ext\_sig.sml; do not edit.</sub>
