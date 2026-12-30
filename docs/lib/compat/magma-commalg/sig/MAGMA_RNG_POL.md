# signature MAGMA_RNG_POL

[Magma Commutative Algebra Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_RNG_POL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 17 of 17 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/commalg/magma\_rng\_pol\_sig.sml](../../../../../lib/compat/magma/commalg/magma_rng_pol_sig.sml) |

## Synopsis

```sml
signature MAGMA_RNG_POL
structure MagmaRngPol :> MAGMA_RNG_POL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaRngPol`](../str/MagmaRngPol.md) | Typed Magma V2.30 univariate polynomial ring facade (`H24`: `RngPol`), dispatching directly to `PolyCtx` and `PolyFactor`. | [lib/compat/magma/commalg/magma\_rng\_pol.sml](../../../../../lib/compat/magma/commalg/magma_rng_pol.sml) |

Typed Magma V2.30 univariate polynomial ring facade (`H24`: `RngPol`),
wrapping [`IntPoly`](../../../math/poly/str/IntPoly.md), [`RatPoly`](../../../math/poly/str/RatPoly.md), [`PolyCtx`](../../../math/poly/str/PolyCtx.md), and [`PolyFactor`](../../../math/poly/str/PolyFactor.md) over `Z`, `Q`,
finite fields, rational function fields `K(t)`, local rings `Z/p^k Z`,
algebraic extensions, and [`AlgClosure`](../../../math/algebra/str/AlgClosure.md).

**Equivalents** Magma V2.30 Handbook Chapter H24 (`RngUPol`).

## Interface

<pre>
signature MAGMA_RNG_POL =
sig
  type 'a <a href="#type-rng_upol">rng_upol</a>
  type 'a <a href="#type-rng_upol_elt">rng_upol_elt</a> = 'a PolyCtx.poly
  val <a href="#val-polynomialring">PolynomialRing</a> : 'a RingCtx.field_ctx -&gt; 'a rng_upol
  val <a href="#val-degree">Degree</a> : 'a rng_upol_elt -&gt; int
  val <a href="#val-leadingcoefficient">LeadingCoefficient</a> : 'a rng_upol * 'a rng_upol_elt -&gt; 'a
  val <a href="#val-derivative">Derivative</a> : 'a rng_upol * 'a rng_upol_elt -&gt; 'a rng_upol_elt
  val <a href="#val-gcd">Gcd</a> : 'a rng_upol * 'a rng_upol_elt * 'a rng_upol_elt -&gt; 'a rng_upol_elt
  val <a href="#val-xgcd">Xgcd</a> : 'a rng_upol * 'a rng_upol_elt * 'a rng_upol_elt -&gt; 'a rng_upol_elt * 'a rng_upol_elt * 'a rng_upol_elt
  val <a href="#val-resultant">Resultant</a> : 'a rng_upol * 'a rng_upol_elt * 'a rng_upol_elt -&gt; 'a
  val <a href="#val-discriminant">Discriminant</a> : 'a rng_upol * 'a rng_upol_elt -&gt; 'a
  val <a href="#val-factorizationq">FactorizationQ</a> : RatPoly.t -&gt; (RatPoly.t * int) list * Rational.t
  val <a href="#val-factorizationff">FactorizationFF</a> : 'a RingCtx.finite_field_ctx * 'a rng_upol_elt -&gt; ('a rng_upol_elt * int) list * 'a
  val <a href="#val-factorizationratfuncq">FactorizationRatFuncQ</a> :
      Rational.t RatFunc.rfrac rng_upol_elt
      -&gt; (Rational.t RatFunc.rfrac rng_upol_elt * int) list * Rational.t RatFunc.rfrac
  val <a href="#val-factorizationprimepower">FactorizationPrimePower</a> :
      {<a href="#fld-factorizationprimepower.prime">prime</a> : IntInf.int, <a href="#fld-factorizationprimepower.exp">exp</a> : int, <a href="#fld-factorizationprimepower.poly">poly</a> : IntPoly.t} -&gt; PolyFactor.prime_power_factorization
  val <a href="#val-factorizationalgclosure">FactorizationAlgClosure</a> :
      'k AlgClosure.closure * 'k AlgClosure.elt rng_upol_elt
      -&gt; 'k AlgClosure.closure * (('k AlgClosure.elt rng_upol_elt * int) list * 'k AlgClosure.elt)
  val <a href="#val-rootsff">RootsFF</a> : 'a RingCtx.finite_field_ctx * 'a rng_upol_elt -&gt; ('a * int) list
  val <a href="#val-rootsalgclosure">RootsAlgClosure</a> :
      'k AlgClosure.closure * 'k rng_upol_elt
      -&gt; 'k AlgClosure.closure * ('k AlgClosure.elt * int) list
end
</pre>

### <a name="type-rng_upol"></a>`rng_upol`

```sml
type 'a rng_upol
```

Univariate polynomial ring parent handle over coefficient type `'a`.

### <a name="type-rng_upol_elt"></a>`rng_upol_elt`

```sml
type 'a rng_upol_elt = 'a PolyCtx.poly
```

Univariate polynomial element belonging to an `'a rng_upol`.

### <a name="val-polynomialring"></a>`PolynomialRing`

```sml
val PolynomialRing : 'a RingCtx.field_ctx -> 'a rng_upol
```

`PolynomialRing ctx` constructs the univariate polynomial ring `R[x]` over `ctx`.

**Equivalents** Magma V2.30 `PolynomialRing(R)`.

### <a name="val-degree"></a>`Degree`

```sml
val Degree : 'a rng_upol_elt -> int
```

`Degree f` returns the degree of `f` (`~1` for zero).

**Equivalents** Magma V2.30 [`Degree`](#val-degree).

### <a name="val-leadingcoefficient"></a>`LeadingCoefficient`

```sml
val LeadingCoefficient : 'a rng_upol * 'a rng_upol_elt -> 'a
```

`LeadingCoefficient (P, f)` returns the leading coefficient of `f` in `P`.

**Equivalents** Magma V2.30 [`LeadingCoefficient`](#val-leadingcoefficient).

### <a name="val-derivative"></a>`Derivative`

```sml
val Derivative : 'a rng_upol * 'a rng_upol_elt -> 'a rng_upol_elt
```

`Derivative (P, f)` computes the formal derivative `f'` in `P`.

**Equivalents** Magma V2.30 [`Derivative`](#val-derivative).

### <a name="val-gcd"></a>`Gcd`

```sml
val Gcd : 'a rng_upol * 'a rng_upol_elt * 'a rng_upol_elt -> 'a rng_upol_elt
```

`Gcd (P, f, g)` returns the monic GCD of `f` and `g` in `P`.

**Equivalents** Magma V2.30 `GCD`.

### <a name="val-xgcd"></a>`Xgcd`

```sml
val Xgcd : 'a rng_upol * 'a rng_upol_elt * 'a rng_upol_elt -> 'a rng_upol_elt * 'a rng_upol_elt * 'a rng_upol_elt
```

`Xgcd (P, f, g)` returns `(g, u, v)` satisfying `u*f + v*g = gcd(f, g)` in `P`.

**Equivalents** Magma V2.30 `XGCD`.

### <a name="val-resultant"></a>`Resultant`

```sml
val Resultant : 'a rng_upol * 'a rng_upol_elt * 'a rng_upol_elt -> 'a
```

`Resultant (P, f, g)` computes `Res(f, g)` in the base field of `P`.

**Equivalents** Magma V2.30 [`Resultant`](#val-resultant).

### <a name="val-discriminant"></a>`Discriminant`

```sml
val Discriminant : 'a rng_upol * 'a rng_upol_elt -> 'a
```

`Discriminant (P, f)` computes `Disc(f)` in the base field of `P`.

**Equivalents** Magma V2.30 [`Discriminant`](#val-discriminant).

### <a name="val-factorizationq"></a>`FactorizationQ`

```sml
val FactorizationQ : RatPoly.t -> (RatPoly.t * int) list * Rational.t
```

`FactorizationQ f` factors `f in Q[x]` returning `(factors, leadCoeff)` in Magma multi-return order.

**Equivalents** Magma V2.30 `Factorization`.

### <a name="val-factorizationff"></a>`FactorizationFF`

```sml
val FactorizationFF : 'a RingCtx.finite_field_ctx * 'a rng_upol_elt -> ('a rng_upol_elt * int) list * 'a
```

`FactorizationFF (ffctx, f)` factors `f in F_q[x]` returning `(factors, leadCoeff)`.

**Equivalents** Magma V2.30 `Factorization`.

### <a name="val-factorizationratfuncq"></a>`FactorizationRatFuncQ`

```sml
val FactorizationRatFuncQ :
    Rational.t RatFunc.rfrac rng_upol_elt
    -> (Rational.t RatFunc.rfrac rng_upol_elt * int) list * Rational.t RatFunc.rfrac
```

`FactorizationRatFuncQ f` factors `f in Q(t)[x]` returning `(factors, leadCoeff)`.

**Equivalents** Magma V2.30 `Factorization` over `FldFunRat`.

### <a name="val-factorizationprimepower"></a>`FactorizationPrimePower`

```sml
val FactorizationPrimePower :
    {prime : IntInf.int, exp : int, poly : IntPoly.t} -> PolyFactor.prime_power_factorization
```

`FactorizationPrimePower {prime, exp, poly}` factors `poly` over local ring `(Z/prime^exp Z)[x]`.

**Equivalents** Magma V2.30 `Factorization` over `RngIntRes`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-factorizationprimepower.prime"></a>`prime` | `IntInf.int` |  |
| <a name="fld-factorizationprimepower.exp"></a>`exp` | `int` |  |
| <a name="fld-factorizationprimepower.poly"></a>`poly` | `IntPoly.t` |  |

### <a name="val-factorizationalgclosure"></a>`FactorizationAlgClosure`

```sml
val FactorizationAlgClosure :
    'k AlgClosure.closure * 'k AlgClosure.elt rng_upol_elt
    -> 'k AlgClosure.closure * (('k AlgClosure.elt rng_upol_elt * int) list * 'k AlgClosure.elt)
```

`FactorizationAlgClosure (ac, f)` splits `f` completely into linear factors over [`AlgClosure`](../../../math/algebra/str/AlgClosure.md).

**Equivalents** Magma V2.30 `Factorization` over `FldAC`.

### <a name="val-rootsff"></a>`RootsFF`

```sml
val RootsFF : 'a RingCtx.finite_field_ctx * 'a rng_upol_elt -> ('a * int) list
```

`RootsFF (ffctx, f)` returns all roots of `f` in finite field `ffctx` with multiplicities.

**Equivalents** Magma V2.30 `Roots`.

### <a name="val-rootsalgclosure"></a>`RootsAlgClosure`

```sml
val RootsAlgClosure :
    'k AlgClosure.closure * 'k rng_upol_elt
    -> 'k AlgClosure.closure * ('k AlgClosure.elt * int) list
```

`RootsAlgClosure (ac, f)` returns all roots of `f` in [`AlgClosure`](../../../math/algebra/str/AlgClosure.md) with multiplicities.

**Equivalents** Magma V2.30 `Roots` over `FldAC`.

---

<sub>Generated by runedoc from lib/compat/magma/commalg/magma\_rng\_pol\_sig.sml; do not edit.</sub>
