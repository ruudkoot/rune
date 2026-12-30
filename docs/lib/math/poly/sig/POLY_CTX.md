# signature POLY_CTX

[Polynomials](../README.md) &rsaquo; Mathematics &rsaquo; **POLY_CTX**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 34 of 34 entries documented |
| Tests | not listed |
| Source | [lib/math/poly/poly\_sig.sml](../../../../../lib/math/poly/poly_sig.sml) |

## Synopsis

```sml
signature POLY_CTX
structure PolyCtx :> POLY_CTX
```

| Implementation |  | Source |
| --- | --- | --- |
| [`PolyCtx`](../str/PolyCtx.md) |  | [lib/math/poly/poly.sml](../../../../../lib/math/poly/poly.sml) |

Runtime-context univariate polynomials over any [`RingCtx`](../../algebra/str/RingCtx.md) / `FieldCtx` /
`FiniteFieldCtx`, plus finite-field factorization.

## Contents

[Core arithmetic over any ring/field context](#core-arithmetic-over-any-ringfield-context) &middot;
[Factorization and roots over finite fields \`F\_p\` and \`F\_{p^n}\`](#factorization-and-roots-over-finite-fields-fp-and-fpn)

## Interface

<pre>
signature POLY_CTX =
sig
  type 'a <a href="#type-poly">poly</a> = 'a vector
  val <a href="#val-normalize">normalize</a> : 'a RingCtx.ring_ctx -&gt; 'a vector -&gt; 'a poly
  val <a href="#val-degree">degree</a> : 'a poly -&gt; int
  val <a href="#val-add">add</a> : 'a RingCtx.ring_ctx -&gt; 'a poly * 'a poly -&gt; 'a poly
  val <a href="#val-sub">sub</a> : 'a RingCtx.ring_ctx -&gt; 'a poly * 'a poly -&gt; 'a poly
  val <a href="#val-neg">neg</a> : 'a RingCtx.ring_ctx -&gt; 'a poly -&gt; 'a poly
  val <a href="#val-mul">mul</a> : 'a RingCtx.ring_ctx -&gt; 'a poly * 'a poly -&gt; 'a poly
  val <a href="#val-divrem">divRem</a> : 'a RingCtx.field_ctx -&gt; 'a poly * 'a poly -&gt; 'a poly * 'a poly
  val <a href="#val-makemonic">makeMonic</a> : 'a RingCtx.field_ctx -&gt; 'a poly -&gt; 'a poly
  val <a href="#val-exactdiv">exactDiv</a> : 'a RingCtx.field_ctx -&gt; 'a poly * 'a poly -&gt; 'a poly option
  val <a href="#val-gcd">gcd</a> : 'a RingCtx.field_ctx -&gt; 'a poly * 'a poly -&gt; 'a poly
  val <a href="#val-lcm">lcm</a> : 'a RingCtx.field_ctx -&gt; 'a poly * 'a poly -&gt; 'a poly
  val <a href="#val-gcdext">gcdExt</a> : 'a RingCtx.field_ctx -&gt; 'a poly * 'a poly -&gt; {<a href="#fld-gcdext.g">g</a> : 'a poly, <a href="#fld-gcdext.u">u</a> : 'a poly, <a href="#fld-gcdext.v">v</a> : 'a poly}
  val <a href="#val-powmod">powMod</a> : 'a RingCtx.field_ctx -&gt; 'a poly * IntInf.int * 'a poly -&gt; 'a poly
  val <a href="#val-resultant">resultant</a> : 'a RingCtx.field_ctx -&gt; 'a poly * 'a poly -&gt; 'a
  val <a href="#val-disc">disc</a> : 'a RingCtx.field_ctx -&gt; 'a poly -&gt; 'a
  val <a href="#val-deriv">deriv</a> : 'a RingCtx.ring_ctx -&gt; 'a poly -&gt; 'a poly
  val <a href="#val-eval">eval</a> : 'a RingCtx.ring_ctx -&gt; 'a poly * 'a -&gt; 'a
  val <a href="#val-compose">compose</a> : 'a RingCtx.ring_ctx -&gt; 'a poly * 'a poly -&gt; 'a poly
  val <a href="#val-interpolate">interpolate</a> : 'a RingCtx.field_ctx -&gt; 'a vector * 'a vector -&gt; 'a poly
  val <a href="#val-fromroots">fromRoots</a> : 'a RingCtx.ring_ctx -&gt; 'a list -&gt; 'a poly
  val <a href="#val-factorsqffield">factorSqfField</a> : 'a RingCtx.field_ctx -&gt; 'a poly -&gt; ('a poly * int) list
  val <a href="#val-polyringctx">polyRingCtx</a> : 'a RingCtx.ring_ctx -&gt; 'a poly RingCtx.ring_ctx
  val <a href="#val-polyeuclideanctx">polyEuclideanCtx</a> : 'a RingCtx.field_ctx -&gt; 'a poly RingCtx.euclidean_ctx
  val <a href="#val-algextfieldctx">algExtFieldCtx</a> : 'a RingCtx.field_ctx -&gt; 'a poly * string -&gt; 'a poly RingCtx.field_ctx
  val <a href="#val-factorsqf">factorSqf</a> : 'a RingCtx.finite_field_ctx -&gt; 'a poly -&gt; ('a poly * int) list
  val <a href="#val-factorddf">factorDdf</a> : 'a RingCtx.finite_field_ctx -&gt; 'a poly -&gt; ('a poly * int) list
  val <a href="#val-factorcantor">factorCantor</a> : 'a RingCtx.finite_field_ctx -&gt; 'a poly * int -&gt; 'a poly list
  val <a href="#val-factorfinitefield">factorFiniteField</a> : 'a RingCtx.finite_field_ctx -&gt; 'a poly -&gt; 'a * ('a poly * int) list
  val <a href="#val-isirreduciblefinitefield">isIrreducibleFiniteField</a> : 'a RingCtx.finite_field_ctx -&gt; 'a poly -&gt; bool
  val <a href="#val-rootsfinitefield">rootsFiniteField</a> : 'a RingCtx.finite_field_ctx -&gt; 'a poly -&gt; ('a * int) list
  val <a href="#val-factormodprime">factorModPrime</a> : IntInf.int * IntPoly.t -&gt; IntInf.int * (IntPoly.t * int) list
  val <a href="#val-factormodcyclo">factorModCyclo</a> : int * IntInf.int -&gt; IntPoly.t list
  val <a href="#val-rootsmodprime">rootsModPrime</a> : IntInf.int * IntPoly.t -&gt; IntInf.int list
end
</pre>

### <a name="type-poly"></a>`poly`

```sml
type 'a poly = 'a vector
```

Ascending dense polynomial over coefficient type `'a` (no trailing zeros).

## Core arithmetic over any ring/field context

### <a name="val-normalize"></a>`normalize`

```sml
val normalize : 'a RingCtx.ring_ctx -> 'a vector -> 'a poly
```

`normalize ctx cs` strips trailing zeros using `#isZero ctx`.

### <a name="val-degree"></a>`degree`

```sml
val degree : 'a poly -> int
```

`degree p` returns `Vector.length p - 1` (`~1` for zero).

### <a name="val-add"></a>`add`

```sml
val add : 'a RingCtx.ring_ctx -> 'a poly * 'a poly -> 'a poly
```

`add ctx (a, b)` returns `a + b` in `R[x]`.

### <a name="val-sub"></a>`sub`

```sml
val sub : 'a RingCtx.ring_ctx -> 'a poly * 'a poly -> 'a poly
```

`sub ctx (a, b)` returns `a - b` in `R[x]`.

### <a name="val-neg"></a>`neg`

```sml
val neg : 'a RingCtx.ring_ctx -> 'a poly -> 'a poly
```

`neg ctx a` returns `-a` in `R[x]`.

### <a name="val-mul"></a>`mul`

```sml
val mul : 'a RingCtx.ring_ctx -> 'a poly * 'a poly -> 'a poly
```

`mul ctx (a, b)` returns `a * b` in `R[x]`.

### <a name="val-divrem"></a>`divRem`

```sml
val divRem : 'a RingCtx.field_ctx -> 'a poly * 'a poly -> 'a poly * 'a poly
```

`divRem ctx (a, b)` returns `(q, r)` in `K[x]` over field `ctx`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DivByZero` if `b` is zero.

### <a name="val-makemonic"></a>`makeMonic`

```sml
val makeMonic : 'a RingCtx.field_ctx -> 'a poly -> 'a poly
```

`makeMonic ctx p` scales nonzero `p` to be monic over field `ctx`.

### <a name="val-exactdiv"></a>`exactDiv`

```sml
val exactDiv : 'a RingCtx.field_ctx -> 'a poly * 'a poly -> 'a poly option
```

`exactDiv ctx (a, b)` returns `SOME q` with `a = q * b` in `K[x]`, or `NONE`.

### <a name="val-gcd"></a>`gcd`

```sml
val gcd : 'a RingCtx.field_ctx -> 'a poly * 'a poly -> 'a poly
```

`gcd ctx (a, b)` computes the monic GCD in `K[x]`.

### <a name="val-lcm"></a>`lcm`

```sml
val lcm : 'a RingCtx.field_ctx -> 'a poly * 'a poly -> 'a poly
```

`lcm ctx (a, b)` computes the monic LCM in `K[x]`.

### <a name="val-gcdext"></a>`gcdExt`

```sml
val gcdExt : 'a RingCtx.field_ctx -> 'a poly * 'a poly -> {g : 'a poly, u : 'a poly, v : 'a poly}
```

`gcdExt ctx (a, b)` returns `{g, u, v}` with `u * a + v * b = g` in `K[x]`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gcdext.g"></a>`g` | `'a poly` |  |
| <a name="fld-gcdext.u"></a>`u` | `'a poly` |  |
| <a name="fld-gcdext.v"></a>`v` | `'a poly` |  |

### <a name="val-powmod"></a>`powMod`

```sml
val powMod : 'a RingCtx.field_ctx -> 'a poly * IntInf.int * 'a poly -> 'a poly
```

`powMod ctx (a, e, modulus)` computes `a^e mod modulus` in `K[x]`.

### <a name="val-resultant"></a>`resultant`

```sml
val resultant : 'a RingCtx.field_ctx -> 'a poly * 'a poly -> 'a
```

`resultant ctx (a, b)` computes `Res(a, b)` in `K`.

### <a name="val-disc"></a>`disc`

```sml
val disc : 'a RingCtx.field_ctx -> 'a poly -> 'a
```

`disc ctx p` computes `Disc(p)` in `K`.

### <a name="val-deriv"></a>`deriv`

```sml
val deriv : 'a RingCtx.ring_ctx -> 'a poly -> 'a poly
```

`deriv ctx p` computes `p'` in `R[x]`.

### <a name="val-eval"></a>`eval`

```sml
val eval : 'a RingCtx.ring_ctx -> 'a poly * 'a -> 'a
```

`eval ctx (p, v)` evaluates `p(v)` in `R`.

### <a name="val-compose"></a>`compose`

```sml
val compose : 'a RingCtx.ring_ctx -> 'a poly * 'a poly -> 'a poly
```

`compose ctx (p, q)` computes polynomial composition `p(q(x))` in `R[x]`.

### <a name="val-interpolate"></a>`interpolate`

```sml
val interpolate : 'a RingCtx.field_ctx -> 'a vector * 'a vector -> 'a poly
```

`interpolate ctx (xs, ys)` computes Lagrange interpolation over field `ctx`.

### <a name="val-fromroots"></a>`fromRoots`

```sml
val fromRoots : 'a RingCtx.ring_ctx -> 'a list -> 'a poly
```

`fromRoots ctx rs` returns `prod (x - r_i)` in `R[x]`.

### <a name="val-factorsqffield"></a>`factorSqfField`

```sml
val factorSqfField : 'a RingCtx.field_ctx -> 'a poly -> ('a poly * int) list
```

`factorSqfField ctx p` computes monic square-free decomposition `[(g_i, e_i)]` in `K[x]` over exact field `ctx`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `p` is zero.

### <a name="val-polyringctx"></a>`polyRingCtx`

```sml
val polyRingCtx : 'a RingCtx.ring_ctx -> 'a poly RingCtx.ring_ctx
```

`polyRingCtx ctx` lifts `R` to a [`RingCtx.ring_ctx`](../../algebra/sig/RING_CTX.md#type-ring_ctx) for `R[x]`.

### <a name="val-polyeuclideanctx"></a>`polyEuclideanCtx`

```sml
val polyEuclideanCtx : 'a RingCtx.field_ctx -> 'a poly RingCtx.euclidean_ctx
```

`polyEuclideanCtx ctx` lifts field `K` to a [`RingCtx.euclidean_ctx`](../../algebra/sig/RING_CTX.md#type-euclidean_ctx) for `K[x]`.

### <a name="val-algextfieldctx"></a>`algExtFieldCtx`

```sml
val algExtFieldCtx : 'a RingCtx.field_ctx -> 'a poly * string -> 'a poly RingCtx.field_ctx
```

`algExtFieldCtx ctx (modulus, varName)` constructs the algebraic extension field `K[t]/(modulus)` as a [`RingCtx.field_ctx`](../../algebra/sig/RING_CTX.md#type-field_ctx).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `degree modulus < 1`.

## Factorization and roots over finite fields \`F\_p\` and \`F\_{p^n}\`

### <a name="val-factorsqf"></a>`factorSqf`

```sml
val factorSqf : 'a RingCtx.finite_field_ctx -> 'a poly -> ('a poly * int) list
```

`factorSqf ctx p` computes Yun/Musser square-free decomposition `[(g_i, e_i)]` over finite field `ctx`.

**Equivalents** PARI/GP `factormodSQF`.

### <a name="val-factorddf"></a>`factorDdf`

```sml
val factorDdf : 'a RingCtx.finite_field_ctx -> 'a poly -> ('a poly * int) list
```

`factorDdf ctx p` computes distinct-degree factorization `[(h_d, d)]` of square-free monic `p` over `ctx`.

**Equivalents** PARI/GP `factormodDDF`.

### <a name="val-factorcantor"></a>`factorCantor`

```sml
val factorCantor : 'a RingCtx.finite_field_ctx -> 'a poly * int -> 'a poly list
```

`factorCantor ctx (p, d)` splits a product `p` of distinct irreducible degree-`d` factors over `ctx` via Cantor-Zassenhaus.

**Equivalents** PARI/GP `factorcantor`.

### <a name="val-factorfinitefield"></a>`factorFiniteField`

```sml
val factorFiniteField : 'a RingCtx.finite_field_ctx -> 'a poly -> 'a * ('a poly * int) list
```

`factorFiniteField ctx p` completely factors `p` over finite field `ctx` into `(leadCoeff, [(irredMonic, mult)])`.

**Equivalents** PARI/GP `factormod`, `factorff`; FLINT `fq_poly_factor`.

### <a name="val-isirreduciblefinitefield"></a>`isIrreducibleFiniteField`

```sml
val isIrreducibleFiniteField : 'a RingCtx.finite_field_ctx -> 'a poly -> bool
```

`isIrreducibleFiniteField ctx p` tests irreducibility of `p` over `ctx` via Rabin's test.

**Equivalents** PARI/GP `polisirreducible`.

### <a name="val-rootsfinitefield"></a>`rootsFiniteField`

```sml
val rootsFiniteField : 'a RingCtx.finite_field_ctx -> 'a poly -> ('a * int) list
```

`rootsFiniteField ctx p` returns all distinct roots of `p` in `ctx` with multiplicities.

**Equivalents** PARI/GP `polrootsmod`, `polrootsff`.

### <a name="val-factormodprime"></a>`factorModPrime`

```sml
val factorModPrime : IntInf.int * IntPoly.t -> IntInf.int * (IntPoly.t * int) list
```

`factorModPrime (p, poly)` factors an integer polynomial `poly` modulo prime `p`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime` if `p` is not prime.

**Equivalents** PARI/GP `factormod(T, p)`.

### <a name="val-factormodcyclo"></a>`factorModCyclo`

```sml
val factorModCyclo : int * IntInf.int -> IntPoly.t list
```

`factorModCyclo (n, p)` factors the `n`\-th cyclotomic polynomial `Phi_n(x)` modulo prime `p`.

**Equivalents** PARI/GP `factormodcyclo`.

### <a name="val-rootsmodprime"></a>`rootsModPrime`

```sml
val rootsModPrime : IntInf.int * IntPoly.t -> IntInf.int list
```

`rootsModPrime (p, poly)` returns all distinct roots of `poly` in `F_p` as canonical residues in `[0, p)`.

**Equivalents** PARI/GP `polrootsmod(T, p)`.

---

<sub>Generated by runedoc from lib/math/poly/poly\_sig.sml; do not edit.</sub>
