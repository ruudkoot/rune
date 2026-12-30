# signature SYM_FN

[Algebraic Combinatorics](../README.md) &rsaquo; Mathematics &rsaquo; **SYM_FN**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 38 of 38 entries documented |
| Tests | not listed |
| Source | [lib/math/comb/sym\_fn\_sig.sml](../../../../../lib/math/comb/sym_fn_sig.sml) |

## Synopsis

```sml
signature SYM_FN
structure SymFn :> SYM_FN
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SymFn`](../str/SymFn.md) |  | [lib/math/comb/sym\_fn.sml](../../../../../lib/math/comb/sym_fn.sml) |

Ring of symmetric functions over any commutative [`RingCtx.ring_ctx`](../../algebra/sig/RING_CTX.md#type-ring_ctx) in all
five classical bases ([`Schur`](#con-schur), [`Elem`](#con-elem), [`Homog`](#con-homog), [`Power`](#con-power), [`Mono`](#con-mono)), with exact
basis transitions (Kostka, Jacobi-Trudi, Murnaghan-Nakayama), Hall inner
product, Littlewood-Richardson rule, skew Schur functions, plethysm,
Frobenius characteristic map, and polynomial evaluation.

**Equivalents** Magma V2.30 `SymmetricFunctionAlgebra`, [`Schur`](#con-schur), `Elementary`,
`Homogeneous`, `PowerSum`, `Monomial`, `InnerProduct`, `Plethysm`, `Omega`,
`SkewSchur`, `FrobeniusImage`, `LittlewoodRichardsonTensor`.

## Contents

[Types](#types) &middot;
[Construction and inspection](#construction-and-inspection) &middot;
[Arithmetic and fundamental involution](#arithmetic-and-fundamental-involution) &middot;
[Exact basis transitions](#exact-basis-transitions) &middot;
[Combinatorial coefficients, Hall inner product, skew Schur, plethysm, and maps](#combinatorial-coefficients-hall-inner-product-skew-schur-plethysm-and-maps)

## Interface

<pre>
signature SYM_FN =
sig
  type <a href="#type-partition">partition</a> = int list
  datatype <a href="#type-basis">basis</a> =
      <a href="#con-schur">Schur</a>
    | <a href="#con-elem">Elem</a>
    | <a href="#con-homog">Homog</a>
    | <a href="#con-power">Power</a>
    | <a href="#con-mono">Mono</a>
  type 'a <a href="#type-t">t</a>
  val <a href="#val-zero">zero</a> : basis -&gt; 'a t
  val <a href="#val-one">one</a> : 'a RingCtx.ring_ctx -&gt; basis -&gt; 'a t
  val <a href="#val-const">const</a> : 'a RingCtx.ring_ctx -&gt; basis * 'a -&gt; 'a t
  val <a href="#val-basiselem">basisElem</a> : 'a RingCtx.ring_ctx -&gt; basis * partition -&gt; 'a t
  val <a href="#val-fromterms">fromTerms</a> : 'a RingCtx.ring_ctx -&gt; basis * (partition * 'a) list -&gt; 'a t
  val <a href="#val-toterms">toTerms</a> : 'a t -&gt; (partition * 'a) list
  val <a href="#val-basisof">basisOf</a> : 'a t -&gt; basis
  val <a href="#val-iszero">isZero</a> : 'a t -&gt; bool
  val <a href="#val-degree">degree</a> : 'a t -&gt; int
  val <a href="#val-ishomogeneous">isHomogeneous</a> : 'a t -&gt; bool
  val <a href="#val-coeff">coeff</a> : 'a RingCtx.ring_ctx -&gt; 'a t * partition -&gt; 'a
  val <a href="#val-equal">equal</a> : 'a RingCtx.ring_ctx -&gt; 'a t * 'a t -&gt; bool
  val <a href="#val-tostring">toString</a> : 'a RingCtx.ring_ctx -&gt; 'a t -&gt; string
  val <a href="#val-add">add</a> : 'a RingCtx.ring_ctx -&gt; 'a t * 'a t -&gt; 'a t
  val <a href="#val-sub">sub</a> : 'a RingCtx.ring_ctx -&gt; 'a t * 'a t -&gt; 'a t
  val <a href="#val-neg">neg</a> : 'a RingCtx.ring_ctx -&gt; 'a t -&gt; 'a t
  val <a href="#val-scale">scale</a> : 'a RingCtx.ring_ctx -&gt; 'a * 'a t -&gt; 'a t
  val <a href="#val-mul">mul</a> : 'a RingCtx.ring_ctx -&gt; 'a t * 'a t -&gt; 'a t
  val <a href="#val-pow">pow</a> : 'a RingCtx.ring_ctx -&gt; 'a t * int -&gt; 'a t
  val <a href="#val-omega">omega</a> : 'a RingCtx.ring_ctx -&gt; 'a t -&gt; 'a t
  val <a href="#val-tobasis">toBasis</a> : 'a RingCtx.ring_ctx -&gt; basis -&gt; 'a t -&gt; 'a t
  val <a href="#val-toschur">toSchur</a> : 'a RingCtx.ring_ctx -&gt; 'a t -&gt; 'a t
  val <a href="#val-toelem">toElem</a> : 'a RingCtx.ring_ctx -&gt; 'a t -&gt; 'a t
  val <a href="#val-tohomog">toHomog</a> : 'a RingCtx.ring_ctx -&gt; 'a t -&gt; 'a t
  val <a href="#val-topower">toPower</a> : 'a RingCtx.ring_ctx -&gt; 'a t -&gt; 'a t
  val <a href="#val-tomono">toMono</a> : 'a RingCtx.ring_ctx -&gt; 'a t -&gt; 'a t
  val <a href="#val-kostka">kostka</a> : partition * partition -&gt; IntInf.int
  val <a href="#val-charactervalue">characterValue</a> : partition * partition -&gt; IntInf.int
  val <a href="#val-zcentralizer">zCentralizer</a> : partition -&gt; IntInf.int
  val <a href="#val-lrcoeff">lrCoeff</a> : partition * partition * partition -&gt; IntInf.int
  val <a href="#val-skewschur">skewSchur</a> : 'a RingCtx.ring_ctx -&gt; partition * partition -&gt; 'a t
  val <a href="#val-innerproduct">innerProduct</a> : 'a RingCtx.ring_ctx -&gt; 'a t * 'a t -&gt; 'a
  val <a href="#val-plethysm">plethysm</a> : 'a RingCtx.ring_ctx -&gt; 'a t * 'a t -&gt; 'a t
  val <a href="#val-frobeniuschar">frobeniusChar</a> : 'a RingCtx.ring_ctx -&gt; int * (partition -&gt; 'a) -&gt; 'a t
  val <a href="#val-evalpolynomial">evalPolynomial</a> : 'a RingCtx.ring_ctx -&gt; 'a t * MPoly.ring_spec -&gt; 'a MPoly.mpoly
end
</pre>

## Types

### <a name="type-partition"></a>`partition`

```sml
type partition = int list
```

Integer partition represented as a weakly decreasing list of positive parts (`[]` for degree 0).

### <a name="type-basis"></a>`basis`

```sml
datatype basis =
    Schur
  | Elem
  | Homog
  | Power
  | Mono
```

Classical basis of the ring of symmetric functions.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-schur"></a>`Schur` |  | Schur basis `s_lambda`. |
| <a name="con-elem"></a>`Elem` |  | Elementary symmetric basis `e_lambda`. |
| <a name="con-homog"></a>`Homog` |  | Complete homogeneous basis `h_lambda`. |
| <a name="con-power"></a>`Power` |  | Power-sum basis `p_lambda`. |
| <a name="con-mono"></a>`Mono` |  | Monomial symmetric basis `m_lambda`. |

### <a name="type-t"></a>`t`

```sml
type 'a t
```

Immutable sparse symmetric function over coefficient type `'a`, tagged with its current basis.

## Construction and inspection

### <a name="val-zero"></a>`zero`

```sml
val zero : basis -> 'a t
```

`zero b` returns the zero symmetric function in basis `b`.

### <a name="val-one"></a>`one`

```sml
val one : 'a RingCtx.ring_ctx -> basis -> 'a t
```

`one ctx b` returns the multiplicative identity `1` (partition `[]` with coefficient `#one ctx`) in basis `b`.

### <a name="val-const"></a>`const`

```sml
val const : 'a RingCtx.ring_ctx -> basis * 'a -> 'a t
```

`const ctx (b, c)` returns the degree-0 symmetric function `c * 1` in basis `b`.

### <a name="val-basiselem"></a>`basisElem`

```sml
val basisElem : 'a RingCtx.ring_ctx -> basis * partition -> 'a t
```

`basisElem ctx (b, lambda)` returns the single basis element indexed by valid partition `lambda` in basis `b`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `lambda` is not a valid weakly decreasing positive partition.

### <a name="val-fromterms"></a>`fromTerms`

```sml
val fromTerms : 'a RingCtx.ring_ctx -> basis * (partition * 'a) list -> 'a t
```

`fromTerms ctx (b, terms)` builds a canonical symmetric function in basis `b` by combining duplicate partitions and dropping zeros.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if any partition key is invalid.

### <a name="val-toterms"></a>`toTerms`

```sml
val toTerms : 'a t -> (partition * 'a) list
```

`toTerms f` returns all non-zero `(partition, coeff)` terms of `f` in canonical degree-then-reverse-lexicographic order.

### <a name="val-basisof"></a>`basisOf`

```sml
val basisOf : 'a t -> basis
```

`basisOf f` returns the basis in which `f` is currently represented.

### <a name="val-iszero"></a>`isZero`

```sml
val isZero : 'a t -> bool
```

`isZero f` returns `true` iff `f` has no non-zero terms.

### <a name="val-degree"></a>`degree`

```sml
val degree : 'a t -> int
```

`degree f` returns the maximum partition weight among non-zero terms of `f`, or `~1` if `f` is zero.

### <a name="val-ishomogeneous"></a>`isHomogeneous`

```sml
val isHomogeneous : 'a t -> bool
```

`isHomogeneous f` returns `true` iff all non-zero terms of `f` have the same degree (always `true` for zero).

### <a name="val-coeff"></a>`coeff`

```sml
val coeff : 'a RingCtx.ring_ctx -> 'a t * partition -> 'a
```

`coeff ctx (f, lambda)` returns the coefficient of `lambda` in `f`'s current basis (`#zero ctx` if absent).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `lambda` is not a valid partition.

### <a name="val-equal"></a>`equal`

```sml
val equal : 'a RingCtx.ring_ctx -> 'a t * 'a t -> bool
```

`equal ctx (f, g)` tests mathematical equality of `f` and `g` (converting bases if needed).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `ctx` is non-commutative.

### <a name="val-tostring"></a>`toString`

```sml
val toString : 'a RingCtx.ring_ctx -> 'a t -> string
```

`toString ctx f` formats `f` in readable ASCII notation using basis prefix `s`, `e`, `h`, `p`, or `m`.

## Arithmetic and fundamental involution

### <a name="val-add"></a>`add`

```sml
val add : 'a RingCtx.ring_ctx -> 'a t * 'a t -> 'a t
```

`add ctx (f, g)` computes `f + g` in `basisOf f` (coercing `g` to `basisOf f` when bases differ).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `ctx` is non-commutative, or `DivByZero` if coercion to [`Power`](#con-power) requires non-invertible denominators.

### <a name="val-sub"></a>`sub`

```sml
val sub : 'a RingCtx.ring_ctx -> 'a t * 'a t -> 'a t
```

`sub ctx (f, g)` computes `f - g` in `basisOf f` (coercing `g` to `basisOf f` when bases differ).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `ctx` is non-commutative, or `DivByZero` if coercion to [`Power`](#con-power) requires non-invertible denominators.

### <a name="val-neg"></a>`neg`

```sml
val neg : 'a RingCtx.ring_ctx -> 'a t -> 'a t
```

`neg ctx f` computes `-f` in `basisOf f`.

### <a name="val-scale"></a>`scale`

```sml
val scale : 'a RingCtx.ring_ctx -> 'a * 'a t -> 'a t
```

`scale ctx (c, f)` computes `c * f` in `basisOf f`.

### <a name="val-mul"></a>`mul`

```sml
val mul : 'a RingCtx.ring_ctx -> 'a t * 'a t -> 'a t
```

`mul ctx (f, g)` computes the product `f * g` in `basisOf f` (using multiplicative concatenation in [`Elem`](#con-elem)/[`Homog`](#con-homog)/[`Power`](#con-power) and Littlewood-Richardson in [`Schur`](#con-schur)).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `ctx` is non-commutative, or `DivByZero`/`Budget` on impossible conversions or oversized degree.

### <a name="val-pow"></a>`pow`

```sml
val pow : 'a RingCtx.ring_ctx -> 'a t * int -> 'a t
```

`pow ctx (f, n)` computes `f^n` (`n >= 0`) in `basisOf f` by binary exponentiation.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 0` or `ctx` is non-commutative.

### <a name="val-omega"></a>`omega`

```sml
val omega : 'a RingCtx.ring_ctx -> 'a t -> 'a t
```

`omega ctx f` applies the involution [`omega`](#val-omega) (`e_k <-> h_k`, `s_lambda <-> s_{lambda'}`) preserving `basisOf f`.

Maps `p_lambda` to `(-1)^{|lambda| - length lambda} p_lambda` and is a ring automorphism with `omega (omega f) = f`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `ctx` is non-commutative.

**Equivalents** Magma V2.30 `Omega`.

## Exact basis transitions

### <a name="val-tobasis"></a>`toBasis`

```sml
val toBasis : 'a RingCtx.ring_ctx -> basis -> 'a t -> 'a t
```

`toBasis ctx b f` converts `f` exactly into basis `b`.

Conversions among [`Schur`](#con-schur), [`Elem`](#con-elem), [`Homog`](#con-homog), [`Mono`](#con-mono), and from [`Power`](#con-power) work over any commutative ring; conversion into [`Power`](#con-power) requires invertible centralizer orders `z_mu`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `ctx` is non-commutative, `DivByZero` if converting to [`Power`](#con-power) needs non-invertible `z_mu`, or `Budget` if degree exceeds budget.

### <a name="val-toschur"></a>`toSchur`

```sml
val toSchur : 'a RingCtx.ring_ctx -> 'a t -> 'a t
```

`toSchur ctx f` converts `f` exactly into the Schur basis `s_lambda`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `ctx` is non-commutative, or `Budget` if degree exceeds budget.

**Equivalents** Magma V2.30 [`Schur`](#con-schur) coercion.

### <a name="val-toelem"></a>`toElem`

```sml
val toElem : 'a RingCtx.ring_ctx -> 'a t -> 'a t
```

`toElem ctx f` converts `f` exactly into the elementary symmetric basis `e_lambda`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `ctx` is non-commutative, or `Budget` if degree exceeds budget.

**Equivalents** Magma V2.30 `Elementary` coercion.

### <a name="val-tohomog"></a>`toHomog`

```sml
val toHomog : 'a RingCtx.ring_ctx -> 'a t -> 'a t
```

`toHomog ctx f` converts `f` exactly into the complete homogeneous basis `h_lambda`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `ctx` is non-commutative, or `Budget` if degree exceeds budget.

**Equivalents** Magma V2.30 `Homogeneous` coercion.

### <a name="val-topower"></a>`toPower`

```sml
val toPower : 'a RingCtx.ring_ctx -> 'a t -> 'a t
```

`toPower ctx f` converts `f` exactly into the power-sum basis `p_lambda` via Murnaghan-Nakayama characters.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `ctx` is non-commutative, `DivByZero` if a required `z_mu` is not invertible in `ctx`, or `Budget` if degree exceeds budget.

**Equivalents** Magma V2.30 `PowerSum` coercion.

### <a name="val-tomono"></a>`toMono`

```sml
val toMono : 'a RingCtx.ring_ctx -> 'a t -> 'a t
```

`toMono ctx f` converts `f` exactly into the monomial symmetric basis `m_lambda`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `ctx` is non-commutative, or `Budget` if degree exceeds budget.

**Equivalents** Magma V2.30 `Monomial` coercion.

## Combinatorial coefficients, Hall inner product, skew Schur, plethysm, and maps

### <a name="val-kostka"></a>`kostka`

```sml
val kostka : partition * partition -> IntInf.int
```

`kostka (lambda, mu)` computes the exact Kostka number `K_{lambda, mu}`, the number of SSYTs of shape `lambda` and content `mu`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `lambda` or `mu` is not a valid partition.

**Equivalents** Magma V2.30 `KostkaNumber`.

### <a name="val-charactervalue"></a>`characterValue`

```sml
val characterValue : partition * partition -> IntInf.int
```

`characterValue (lambda, mu)` computes the irreducible `S_n`\-character value `chi^lambda(mu)` via the Murnaghan-Nakayama rule.

Returns `0` when `sum lambda <> sum mu`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `lambda` or `mu` is not a valid partition.

**Equivalents** Magma V2.30 `SymmetricCharacterValue`.

### <a name="val-zcentralizer"></a>`zCentralizer`

```sml
val zCentralizer : partition -> IntInf.int
```

`zCentralizer mu` computes the centralizer order `z_mu = prod_k k^{m_k} * m_k!` of a permutation of cycle type `mu`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `mu` is not a valid partition.

### <a name="val-lrcoeff"></a>`lrCoeff`

```sml
val lrCoeff : partition * partition * partition -> IntInf.int
```

`lrCoeff (lambda, mu, nu)` computes the Littlewood-Richardson coefficient `c^lambda_{mu, nu}` (`s_mu * s_nu = sum c^lambda_{mu, nu} s_lambda`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if any argument is not a valid partition.

**Equivalents** Magma V2.30 `LittlewoodRichardsonTensor`.

### <a name="val-skewschur"></a>`skewSchur`

```sml
val skewSchur : 'a RingCtx.ring_ctx -> partition * partition -> 'a t
```

`skewSchur ctx (lambda, mu)` computes the skew Schur function `s_{lambda / mu} = sum_nu c^lambda_{mu, nu} s_nu` in the Schur basis.

Returns zero if `mu` is not contained in `lambda`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `lambda` or `mu` is not a valid partition, or `ctx` is non-commutative.

**Equivalents** Magma V2.30 `SkewSchur`.

### <a name="val-innerproduct"></a>`innerProduct`

```sml
val innerProduct : 'a RingCtx.ring_ctx -> 'a t * 'a t -> 'a
```

`innerProduct ctx (f, g)` computes the Hall inner product `<f, g>` where `<s_lambda, s_mu> = delta_{lambda, mu}` and `<h_lambda, m_mu> = delta_{lambda, mu}`.

Works over any commutative ring without divisions.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `ctx` is non-commutative, or `Budget` if degree exceeds budget.

**Equivalents** Magma V2.30 `InnerProduct`.

### <a name="val-plethysm"></a>`plethysm`

```sml
val plethysm : 'a RingCtx.ring_ctx -> 'a t * 'a t -> 'a t
```

`plethysm ctx (f, g)` computes the plethysm `f[g]` in `basisOf f` via power-sum Adams operations `p_k[p_m] = p_{km}`.

Works directly over fields of characteristic 0 (or large prime) and over characteristic-0 integral rings via exact lifting through `Q`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `ctx` is non-commutative, `DivByZero` if required denominators are not invertible, or `Budget` if output degree exceeds budget.

**Equivalents** Magma V2.30 `Plethysm`.

### <a name="val-frobeniuschar"></a>`frobeniusChar`

```sml
val frobeniusChar : 'a RingCtx.ring_ctx -> int * (partition -> 'a) -> 'a t
```

`frobeniusChar ctx (n, classFn)` computes the Frobenius characteristic `ch(classFn) = sum_{mu |- n} (classFn mu / z_mu) p_mu` in the Schur basis.

Works over characteristic-0 fields and over characteristic-0 integral rings when `classFn` is a virtual character.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 0` or `ctx` is non-commutative, `DivByZero` if non-invertible denominators remain, or `Budget` if `n` exceeds budget.

**Equivalents** Magma V2.30 `FrobeniusImage`.

### <a name="val-evalpolynomial"></a>`evalPolynomial`

```sml
val evalPolynomial : 'a RingCtx.ring_ctx -> 'a t * MPoly.ring_spec -> 'a MPoly.mpoly
```

`evalPolynomial ctx (f, spec)` evaluates `f` as a concrete multivariate polynomial in the variables named by `spec`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `ctx` is non-commutative, or `Budget` if expansion exceeds budget.

**Equivalents** Magma V2.30 `Polynomial`.

---

<sub>Generated by runedoc from lib/math/comb/sym\_fn\_sig.sml; do not edit.</sub>
