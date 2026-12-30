# signature NEAR_FIELD_MOD

[Core Algebra and Algebraic Domains](../README.md) &rsaquo; Mathematics &rsaquo; **NEAR_FIELD_MOD**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 19 of 19 entries documented |
| Tests | not listed |
| Source | [lib/math/algebra/near\_field\_sig.sml](../../../../../lib/math/algebra/near_field_sig.sml) |

## Synopsis

```sml
signature NEAR_FIELD_MOD
structure NearField :> NEAR_FIELD_MOD
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NearField`](../str/NearField.md) |  | [lib/math/algebra/near\_field.sml](../../../../../lib/math/algebra/near_field.sml) |

Finite right nearfields: Dickson nearfields `DN(q, v)` for all valid
Dickson pairs `(q, v)` and all seven exceptional Zassenhaus nearfields of
orders `5^2, 7^2, 11^2, 11^2, 23^2, 29^2, 59^2`.

**Equivalents** Magma `DicksonNearfield`, `ZassenhausNearfield`,
`IsDicksonPair`, `DicksonPairs`, `Kernel`, `PrimeField`.

## Contents

[Types](#types) &middot;
[Construction and inspection](#construction-and-inspection) &middot;
[Element arithmetic](#element-arithmetic)

## Interface

<pre>
signature NEAR_FIELD_MOD =
sig
  type <a href="#type-t">t</a>
  eqtype <a href="#type-elt">elt</a>
  val <a href="#val-isdicksonpair">isDicksonPair</a> : IntInf.int * int -&gt; bool
  val <a href="#val-dickson">dickson</a> : IntInf.int * int -&gt; t
  val <a href="#val-zassenhaus">zassenhaus</a> : int -&gt; t
  val <a href="#val-order">order</a> : t -&gt; IntInf.int
  val <a href="#val-characteristic">characteristic</a> : t -&gt; IntInf.int
  val <a href="#val-kernelfield">kernelField</a> : t -&gt; FiniteField.field
  val <a href="#val-isfield">isField</a> : t -&gt; bool
  val <a href="#val-zero">zero</a> : t -&gt; elt
  val <a href="#val-one">one</a> : t -&gt; elt
  val <a href="#val-elements">elements</a> : t -&gt; elt list
  val <a href="#val-add">add</a> : t * elt * elt -&gt; elt
  val <a href="#val-sub">sub</a> : t * elt * elt -&gt; elt
  val <a href="#val-neg">neg</a> : t * elt -&gt; elt
  val <a href="#val-mul">mul</a> : t * elt * elt -&gt; elt
  val <a href="#val-inv">inv</a> : t * elt -&gt; elt
  val <a href="#val-multgroupctx">multGroupCtx</a> : t -&gt; elt RingCtx.group_ctx
  val <a href="#val-tostring">toString</a> : t * elt -&gt; string
end
</pre>

## Types

### <a name="type-t"></a>`t`

```sml
type t
```

Finite right nearfield (Dickson or exceptional Zassenhaus).

### <a name="type-elt"></a>`elt`

```sml
eqtype elt
```

Element of a finite nearfield.

## Construction and inspection

### <a name="val-isdicksonpair"></a>`isDicksonPair`

```sml
val isDicksonPair : IntInf.int * int -> bool
```

`isDicksonPair (q, v)` tests whether `(q, v)` satisfies Dickson's nearfield pair condition.

**Equivalents** Magma `IsDicksonPair`.

### <a name="val-dickson"></a>`dickson`

```sml
val dickson : IntInf.int * int -> t
```

`dickson (q, v)` constructs the Dickson nearfield of order `q^v` from valid Dickson pair `(q, v)`.

**Raises** [`MathError.Error`](../sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `(q, v)` is not a valid Dickson pair.

**Equivalents** Magma `DicksonNearfield`.

### <a name="val-zassenhaus"></a>`zassenhaus`

```sml
val zassenhaus : int -> t
```

`zassenhaus idx` constructs the `idx`\-th exceptional Zassenhaus nearfield (`1 <= idx <= 7`).

**Raises** [`MathError.Error`](../sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `idx` is outside `1..7`.

**Equivalents** Magma `ZassenhausNearfield`.

### <a name="val-order"></a>`order`

```sml
val order : t -> IntInf.int
```

`order nf` returns the cardinality `|nf|`.

### <a name="val-characteristic"></a>`characteristic`

```sml
val characteristic : t -> IntInf.int
```

`characteristic nf` returns the prime characteristic `p` of the additive group.

### <a name="val-kernelfield"></a>`kernelField`

```sml
val kernelField : t -> FiniteField.field
```

`kernelField nf` returns the distributive kernel finite field `K(nf) = {k : k*(a+b) = k*a + k*b}`.

**Equivalents** Magma `Kernel`.

### <a name="val-isfield"></a>`isField`

```sml
val isField : t -> bool
```

`isField nf` returns `true` iff multiplication is also left-distributive.

## Element arithmetic

### <a name="val-zero"></a>`zero`

```sml
val zero : t -> elt
```

`zero nf` returns additive identity `0`.

### <a name="val-one"></a>`one`

```sml
val one : t -> elt
```

`one nf` returns multiplicative identity `1`.

### <a name="val-elements"></a>`elements`

```sml
val elements : t -> elt list
```

`elements nf` enumerates all elements of small nearfield `nf` under [`MathBudget.default`](../sig/MATH_BUDGET.md#val-default).

### <a name="val-add"></a>`add`

```sml
val add : t * elt * elt -> elt
```

`add (nf, a, b)` computes `a + b`.

### <a name="val-sub"></a>`sub`

```sml
val sub : t * elt * elt -> elt
```

`sub (nf, a, b)` computes `a - b`.

### <a name="val-neg"></a>`neg`

```sml
val neg : t * elt -> elt
```

`neg (nf, a)` computes `-a`.

### <a name="val-mul"></a>`mul`

```sml
val mul : t * elt * elt -> elt
```

`mul (nf, a, b)` computes the nearfield right-distributive product `a * b`.

### <a name="val-inv"></a>`inv`

```sml
val inv : t * elt -> elt
```

`inv (nf, a)` returns `a^-1` for nonzero `a`.

**Raises** [`MathError.Error`](../sig/MATH_ERROR.md#exn-error) with `DivByZero` if `a = 0`.

### <a name="val-multgroupctx"></a>`multGroupCtx`

```sml
val multGroupCtx : t -> elt RingCtx.group_ctx
```

`multGroupCtx nf` exposes the nonzero multiplicative group of `nf` under multiplication as a [`RingCtx.group_ctx`](../sig/RING_CTX.md#type-group_ctx).

### <a name="val-tostring"></a>`toString`

```sml
val toString : t * elt -> string
```

`toString (nf, x)` renders `x` in canonical ASCII notation.

---

<sub>Generated by runedoc from lib/math/algebra/near\_field\_sig.sml; do not edit.</sub>
