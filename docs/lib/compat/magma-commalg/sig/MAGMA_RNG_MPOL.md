# signature MAGMA_RNG_MPOL

[Magma Commutative Algebra Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_RNG_MPOL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 17 of 17 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/commalg/magma\_rng\_mpol\_sig.sml](../../../../../lib/compat/magma/commalg/magma_rng_mpol_sig.sml) |

## Synopsis

```sml
signature MAGMA_RNG_MPOL
structure MagmaRngMPol :> MAGMA_RNG_MPOL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaRngMPol`](../str/MagmaRngMPol.md) | Typed Magma V2.30 multivariate polynomial ring facade (`H25`: `RngMPol`), dispatching directly to `MPoly`. | [lib/compat/magma/commalg/magma\_rng\_mpol.sml](../../../../../lib/compat/magma/commalg/magma_rng_mpol.sml) |

Typed Magma V2.30 multivariate polynomial ring facade (`H25`: `RngMPol`),
wrapping [`MPoly`](../../../math/poly/str/MPoly.md) GCD, exact division, resultants, discriminants, evaluation,
substitution, and multivariate factorization over `Z`, `Q`, `F_q`, and
arbitrary `FieldCtx` domains.

**Equivalents** Magma V2.30 Handbook Chapter H25 (`RngMPol`).

## Interface

<pre>
signature MAGMA_RNG_MPOL =
sig
  type 'a <a href="#type-rng_mpol">rng_mpol</a>
  type 'a <a href="#type-rng_mpol_elt">rng_mpol_elt</a> = 'a MPoly.mpoly
  val <a href="#val-polynomialring">PolynomialRing</a> : 'a RingCtx.field_ctx * string vector -&gt; 'a rng_mpol
  val <a href="#val-rank">Rank</a> : 'a rng_mpol -&gt; int
  val <a href="#val-name">Name</a> : 'a rng_mpol * int -&gt; 'a rng_mpol_elt
  val <a href="#val-totaldegree">TotalDegree</a> : 'a rng_mpol_elt -&gt; int
  val <a href="#val-degree">Degree</a> : 'a rng_mpol_elt * int -&gt; int
  val <a href="#val-derivative">Derivative</a> : 'a rng_mpol * 'a rng_mpol_elt * int -&gt; 'a rng_mpol_elt
  val <a href="#val-evaluate">Evaluate</a> : 'a rng_mpol * 'a rng_mpol_elt * 'a vector -&gt; 'a
  val <a href="#val-isdivisibleby">IsDivisibleBy</a> : 'a rng_mpol * 'a rng_mpol_elt * 'a rng_mpol_elt -&gt; bool * 'a rng_mpol_elt
  val <a href="#val-gcd">Gcd</a> : 'a rng_mpol * 'a rng_mpol_elt * 'a rng_mpol_elt -&gt; 'a rng_mpol_elt
  val <a href="#val-gcdint">GcdInt</a> : IntInf.int rng_mpol_elt * IntInf.int rng_mpol_elt -&gt; IntInf.int rng_mpol_elt
  val <a href="#val-resultant">Resultant</a> : 'a rng_mpol * 'a rng_mpol_elt * 'a rng_mpol_elt * int -&gt; 'a rng_mpol_elt
  val <a href="#val-discriminant">Discriminant</a> : 'a rng_mpol * 'a rng_mpol_elt * int -&gt; 'a rng_mpol_elt
  val <a href="#val-factorizationq">FactorizationQ</a> : Rational.t rng_mpol_elt -&gt; (Rational.t rng_mpol_elt * int) list * Rational.t
  val <a href="#val-factorizationff">FactorizationFF</a> : 'a RingCtx.finite_field_ctx * 'a rng_mpol_elt -&gt; ('a rng_mpol_elt * int) list * 'a
  val <a href="#val-factorizationalgextq">FactorizationAlgExtQ</a> :
      RatPoly.t * Rational.t PolyCtx.poly rng_mpol_elt
      -&gt; (Rational.t PolyCtx.poly rng_mpol_elt * int) list * Rational.t PolyCtx.poly
end
</pre>

### <a name="type-rng_mpol"></a>`rng_mpol`

```sml
type 'a rng_mpol
```

Multivariate polynomial ring parent handle over coefficient type `'a`.

### <a name="type-rng_mpol_elt"></a>`rng_mpol_elt`

```sml
type 'a rng_mpol_elt = 'a MPoly.mpoly
```

Multivariate polynomial element belonging to an `'a rng_mpol`.

### <a name="val-polynomialring"></a>`PolynomialRing`

```sml
val PolynomialRing : 'a RingCtx.field_ctx * string vector -> 'a rng_mpol
```

`PolynomialRing (fctx, vars)` constructs `K[vars_0, ..., vars_{n-1}]`.

**Equivalents** Magma V2.30 `PolynomialRing(K, n)`.

### <a name="val-rank"></a>`Rank`

```sml
val Rank : 'a rng_mpol -> int
```

`Rank P` returns the number of indeterminates of `P`.

**Equivalents** Magma V2.30 [`Rank`](#val-rank).

### <a name="val-name"></a>`Name`

```sml
val Name : 'a rng_mpol * int -> 'a rng_mpol_elt
```

`Name (P, i)` returns the `i`\-th indeterminate `x_i` (0-based) of `P`.

**Equivalents** Magma V2.30 `P.i`.

### <a name="val-totaldegree"></a>`TotalDegree`

```sml
val TotalDegree : 'a rng_mpol_elt -> int
```

`TotalDegree f` returns the total degree of `f` (`~1` for zero).

**Equivalents** Magma V2.30 [`TotalDegree`](#val-totaldegree).

### <a name="val-degree"></a>`Degree`

```sml
val Degree : 'a rng_mpol_elt * int -> int
```

`Degree (f, i)` returns the degree of `f` in variable `i`.

**Equivalents** Magma V2.30 [`Degree`](#val-degree).

### <a name="val-derivative"></a>`Derivative`

```sml
val Derivative : 'a rng_mpol * 'a rng_mpol_elt * int -> 'a rng_mpol_elt
```

`Derivative (P, f, i)` returns the partial derivative `df / dx_i`.

**Equivalents** Magma V2.30 [`Derivative`](#val-derivative).

### <a name="val-evaluate"></a>`Evaluate`

```sml
val Evaluate : 'a rng_mpol * 'a rng_mpol_elt * 'a vector -> 'a
```

`Evaluate (P, f, pt)` evaluates `f` at coordinate vector `pt`.

**Equivalents** Magma V2.30 [`Evaluate`](#val-evaluate).

### <a name="val-isdivisibleby"></a>`IsDivisibleBy`

```sml
val IsDivisibleBy : 'a rng_mpol * 'a rng_mpol_elt * 'a rng_mpol_elt -> bool * 'a rng_mpol_elt
```

`IsDivisibleBy (P, a, b)` returns `(true, q)` if `b | a` in `P`, else `(false, zero)`.

**Equivalents** Magma V2.30 [`IsDivisibleBy`](#val-isdivisibleby).

### <a name="val-gcd"></a>`Gcd`

```sml
val Gcd : 'a rng_mpol * 'a rng_mpol_elt * 'a rng_mpol_elt -> 'a rng_mpol_elt
```

`Gcd (P, a, b)` computes the canonical multivariate GCD in `P`.

**Equivalents** Magma V2.30 `GCD`.

### <a name="val-gcdint"></a>`GcdInt`

```sml
val GcdInt : IntInf.int rng_mpol_elt * IntInf.int rng_mpol_elt -> IntInf.int rng_mpol_elt
```

`GcdInt (a, b)` computes the exact multivariate GCD in `Z[x_1, ..., x_n]`.

**Equivalents** Magma V2.30 `GCD`.

### <a name="val-resultant"></a>`Resultant`

```sml
val Resultant : 'a rng_mpol * 'a rng_mpol_elt * 'a rng_mpol_elt * int -> 'a rng_mpol_elt
```

`Resultant (P, a, b, varIdx)` computes `Res_{x_{varIdx}}(a, b)` in `P`.

**Equivalents** Magma V2.30 [`Resultant`](#val-resultant).

### <a name="val-discriminant"></a>`Discriminant`

```sml
val Discriminant : 'a rng_mpol * 'a rng_mpol_elt * int -> 'a rng_mpol_elt
```

`Discriminant (P, f, varIdx)` computes `Disc_{x_{varIdx}}(f)` in `P`.

**Equivalents** Magma V2.30 [`Discriminant`](#val-discriminant).

### <a name="val-factorizationq"></a>`FactorizationQ`

```sml
val FactorizationQ : Rational.t rng_mpol_elt -> (Rational.t rng_mpol_elt * int) list * Rational.t
```

`FactorizationQ f` factors `f in Q[x_1, ..., x_n]` returning `(factors, leadCoeff)`.

**Equivalents** Magma V2.30 `Factorization`.

### <a name="val-factorizationff"></a>`FactorizationFF`

```sml
val FactorizationFF : 'a RingCtx.finite_field_ctx * 'a rng_mpol_elt -> ('a rng_mpol_elt * int) list * 'a
```

`FactorizationFF (ffctx, f)` factors `f in F_q[x_1, ..., x_n]` returning `(factors, leadCoeff)`.

**Equivalents** Magma V2.30 `Factorization`.

### <a name="val-factorizationalgextq"></a>`FactorizationAlgExtQ`

```sml
val FactorizationAlgExtQ :
    RatPoly.t * Rational.t PolyCtx.poly rng_mpol_elt
    -> (Rational.t PolyCtx.poly rng_mpol_elt * int) list * Rational.t PolyCtx.poly
```

`FactorizationAlgExtQ (minPoly, f)` factors `f in Q(alpha)[x_1, ..., x_n]` returning `(factors, leadCoeff)`.

**Equivalents** Magma V2.30 `Factorization`.

---

<sub>Generated by runedoc from lib/compat/magma/commalg/magma\_rng\_mpol\_sig.sml; do not edit.</sub>
