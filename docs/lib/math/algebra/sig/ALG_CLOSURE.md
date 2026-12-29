# signature ALG_CLOSURE

[Core Algebra and Algebraic Domains](../README.md) &rsaquo; Mathematics &rsaquo; **ALG_CLOSURE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 24 of 24 entries documented |
| Tests | not listed |
| Source | [lib/math/algebra/alg\_closure\_sig.sml](../../../../../lib/math/algebra/alg_closure_sig.sml) |

## Synopsis

```sml
signature ALG_CLOSURE
structure AlgClosure :> ALG_CLOSURE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`AlgClosure`](../str/AlgClosure.md) |  | [lib/math/algebra/alg\_closure.sml](../../../../../lib/math/algebra/alg_closure.sml) |

Constructive algebraic closure `Kbar` of an exact field `K` using immutable
D5 / Steel lazy triangular splitting systems with zero hidden mutable state.

All operations that may discover zero-divisors or adjoin new algebraic roots
thread the updated immutable closure state `'k closure` explicitly.

**Equivalents** Magma `AlgebraicClosure`, `Roots`, `Simplify`, `Prune`,
`MinimalPolynomial`, `Conjugates`; SageMath `QQbar`.

## Contents

[Types](#types) &middot;
[Construction and root adjunction](#construction-and-root-adjunction) &middot;
[Arithmetic, simplification, and exact predicates](#arithmetic-simplification-and-exact-predicates)

## Interface

<pre>
signature ALG_CLOSURE =
sig
  type 'k <a href="#type-closure">closure</a>
  type 'k <a href="#type-elt">elt</a>
  datatype ('k, 'a) <a href="#type-split_result">split_result</a> =
      <a href="#con-resolved">Resolved</a> of 'k closure * 'a
    | <a href="#con-split">Split</a> of ('k closure * 'a) list
  val <a href="#val-init">init</a> : MathBudget.t * 'k RingCtx.field_ctx -&gt; 'k closure
  val <a href="#val-basefield">baseField</a> : 'k closure -&gt; 'k RingCtx.field_ctx
  val <a href="#val-numvars">numVars</a> : 'k closure -&gt; int
  val <a href="#val-frombase">fromBase</a> : 'k closure * 'k -&gt; 'k elt
  val <a href="#val-zero">zero</a> : 'k closure -&gt; 'k elt
  val <a href="#val-one">one</a> : 'k closure -&gt; 'k elt
  val <a href="#val-adjoinroot">adjoinRoot</a> : 'k closure * 'k elt vector -&gt; 'k closure * 'k elt
  val <a href="#val-roots">roots</a> : 'k closure * 'k elt vector -&gt; 'k closure * ('k elt * int) list
  val <a href="#val-add">add</a> : 'k closure * 'k elt * 'k elt -&gt; 'k elt
  val <a href="#val-sub">sub</a> : 'k closure * 'k elt * 'k elt -&gt; 'k elt
  val <a href="#val-neg">neg</a> : 'k closure * 'k elt -&gt; 'k elt
  val <a href="#val-mul">mul</a> : 'k closure * 'k elt * 'k elt -&gt; 'k elt
  val <a href="#val-iszero">isZero</a> : 'k closure * 'k elt -&gt; 'k closure * bool
  val <a href="#val-equal">equal</a> : 'k closure * 'k elt * 'k elt -&gt; 'k closure * bool
  val <a href="#val-inv">inv</a> : 'k closure * 'k elt -&gt; ('k, 'k elt) split_result
  val <a href="#val-simplify">simplify</a> : 'k closure -&gt; 'k closure
  val <a href="#val-prune">prune</a> : 'k closure -&gt; 'k closure
  val <a href="#val-minpoly">minPoly</a> : 'k closure * 'k elt -&gt; 'k closure * 'k vector
  val <a href="#val-absdegree">absDegree</a> : 'k closure * 'k elt -&gt; 'k closure * int
  val <a href="#val-conjugates">conjugates</a> : 'k closure * 'k elt -&gt; 'k closure * 'k elt list
  val <a href="#val-tostring">toString</a> : 'k closure * 'k elt -&gt; string
end
</pre>

## Types

### <a name="type-closure"></a>`closure`

```sml
type 'k closure
```

Immutable algebraic closure state over base field elements `'k`.

### <a name="type-elt"></a>`elt`

```sml
type 'k elt
```

Element of an algebraic closure represented modulo the active triangular ideal.

### <a name="type-split_result"></a>`split_result`

```sml
datatype ('k, 'a) split_result =
    Resolved of 'k closure * 'a
  | Split of ('k closure * 'a) list
```

Outcome of an operation that may split a reducible modulus into factor branches.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-resolved"></a>`Resolved` | `'k closure * 'a` | Unique canonical result in updated closure. |
| <a name="con-split"></a>`Split` | `('k closure * 'a) list` | Reducible modulus split into disjoint branches. |

## Construction and root adjunction

### <a name="val-init"></a>`init`

```sml
val init : MathBudget.t * 'k RingCtx.field_ctx -> 'k closure
```

`init (bdg, baseCtx)` initializes an empty algebraic closure over exact field `baseCtx` guarded by `bdg`.

**Equivalents** Magma `AlgebraicClosure(K)`.

### <a name="val-basefield"></a>`baseField`

```sml
val baseField : 'k closure -> 'k RingCtx.field_ctx
```

`baseField ac` returns the underlying base [`RingCtx.field_ctx`](../sig/RING_CTX.md#type-field_ctx).

### <a name="val-numvars"></a>`numVars`

```sml
val numVars : 'k closure -> int
```

`numVars ac` returns the number of adjoined algebraic generators in `ac`.

### <a name="val-frombase"></a>`fromBase`

```sml
val fromBase : 'k closure * 'k -> 'k elt
```

`fromBase (ac, c)` embeds base field element `c` into `ac`.

### <a name="val-zero"></a>`zero`

```sml
val zero : 'k closure -> 'k elt
```

`zero ac` returns `0` in `ac`.

### <a name="val-one"></a>`one`

```sml
val one : 'k closure -> 'k elt
```

`one ac` returns `1` in `ac`.

### <a name="val-adjoinroot"></a>`adjoinRoot`

```sml
val adjoinRoot : 'k closure * 'k elt vector -> 'k closure * 'k elt
```

`adjoinRoot (ac, poly)` adjoins a formal root `alpha` of non-constant monic `poly` (ascending coefficients over `ac`).

**Raises** [`MathError.Error`](../sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget` if `poly` is constant or exceeds budget.

### <a name="val-roots"></a>`roots`

```sml
val roots : 'k closure * 'k elt vector -> 'k closure * ('k elt * int) list
```

`roots (ac, poly)` splits `poly` completely over `ac`, returning `(ac', [(root, multiplicity)])`.

**Equivalents** Magma `Roots` over `FldAC`.

## Arithmetic, simplification, and exact predicates

### <a name="val-add"></a>`add`

```sml
val add : 'k closure * 'k elt * 'k elt -> 'k elt
```

`add (ac, a, b)` computes `a + b` modulo the triangular basis of `ac`.

### <a name="val-sub"></a>`sub`

```sml
val sub : 'k closure * 'k elt * 'k elt -> 'k elt
```

`sub (ac, a, b)` computes `a - b` modulo the triangular basis of `ac`.

### <a name="val-neg"></a>`neg`

```sml
val neg : 'k closure * 'k elt -> 'k elt
```

`neg (ac, a)` computes `-a` in `ac`.

### <a name="val-mul"></a>`mul`

```sml
val mul : 'k closure * 'k elt * 'k elt -> 'k elt
```

`mul (ac, a, b)` computes `a * b` modulo the triangular basis of `ac`.

### <a name="val-iszero"></a>`isZero`

```sml
val isZero : 'k closure * 'k elt -> 'k closure * bool
```

`isZero (ac, a)` decides exact zero-equivalence of `a` (triggering lazy D5 simplification when needed).

### <a name="val-equal"></a>`equal`

```sml
val equal : 'k closure * 'k elt * 'k elt -> 'k closure * bool
```

`equal (ac, a, b)` decides exact equality `a = b` in `ac`.

### <a name="val-inv"></a>`inv`

```sml
val inv : 'k closure * 'k elt -> ('k, 'k elt) split_result
```

`inv (ac, a)` computes `a^-1` in `ac` (simplifying/splitting if `a` shares a factor with a defining modulus).

**Raises** [`MathError.Error`](../sig/MATH_ERROR.md#exn-error) with `DivByZero` if `a = 0`.

### <a name="val-simplify"></a>`simplify`

```sml
val simplify : 'k closure -> 'k closure
```

`simplify ac` reduces the active triangular ideal to an irreducible absolute-field basis.

**Equivalents** Magma `Simplify`.

### <a name="val-prune"></a>`prune`

```sml
val prune : 'k closure -> 'k closure
```

`prune ac` eliminates unused algebraic generators from `ac`.

**Equivalents** Magma `Prune`.

### <a name="val-minpoly"></a>`minPoly`

```sml
val minPoly : 'k closure * 'k elt -> 'k closure * 'k vector
```

`minPoly (ac, a)` computes the monic minimal polynomial of `a` over `baseField ac` (ascending coefficients).

**Equivalents** Magma `MinimalPolynomial`.

### <a name="val-absdegree"></a>`absDegree`

```sml
val absDegree : 'k closure * 'k elt -> 'k closure * int
```

`absDegree (ac, a)` returns the degree `[K(a) : K]`.

**Equivalents** Magma `AbsoluteDegree`.

### <a name="val-conjugates"></a>`conjugates`

```sml
val conjugates : 'k closure * 'k elt -> 'k closure * 'k elt list
```

`conjugates (ac, a)` returns all Galois conjugates of `a` over `baseField ac` inside an updated closure.

**Equivalents** Magma `Conjugates`.

### <a name="val-tostring"></a>`toString`

```sml
val toString : 'k closure * 'k elt -> string
```

`toString (ac, a)` formats `a` in canonical ASCII notation.

---

<sub>Generated by runedoc from lib/math/algebra/alg\_closure\_sig.sml; do not edit.</sub>
