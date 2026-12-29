# signature FINITE_FIELD_MOD

[Core Algebra and Algebraic Domains](../README.md) &rsaquo; Mathematics &rsaquo; **FINITE_FIELD_MOD**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 47 of 47 entries documented |
| Tests | not listed |
| Source | [lib/math/algebra/finite\_field\_sig.sml](../../../../../lib/math/algebra/finite_field_sig.sml) |

## Synopsis

```sml
signature FINITE_FIELD_MOD
structure FiniteField :> FINITE_FIELD_MOD
```

| Implementation |  | Source |
| --- | --- | --- |
| [`FiniteField`](../str/FiniteField.md) |  | [lib/math/algebra/finite\_field.sml](../../../../../lib/math/algebra/finite_field.sml) |

Arbitrary finite fields `F_{p^n}` with canonical Conway-polynomial default
construction (Magma/GAP compatible subfield embedding lattice), pure lookup
hook for external Conway tables, sparse irreducible option, Frobenius,
discrete logarithms, subfield embeddings, extensions, and `FiniteFieldCtx`
adapters.

**Equivalents** Magma `GF`, [`FiniteField`](../str/FiniteField.md), `ConwayPolynomial`, `Embed`,
`PrimitiveElement`, `Frobenius`, `Log`; PARI/GP `ffinit`, `ffgen`,
`ffprimroot`, `fforder`, `fflog`, `fffrobenius`, `ffnbirred`, `ffmap`,
`ffcompomap`, `ffinvmap`, `ffembed`, `ffextend`, `ffmaprel`; FLINT
`fq_default`; SageMath `GF`.

## Contents

[Types](#types) &middot;
[Construction and inspection](#construction-and-inspection) &middot;
[Element conversions and arithmetic](#element-conversions-and-arithmetic) &middot;
[Frobenius, multiplicative group, and discrete logarithm](#frobenius-multiplicative-group-and-discrete-logarithm) &middot;
[Field morphisms, embeddings, and extensions](#field-morphisms-embeddings-and-extensions) &middot;
[Runtime algebraic contexts](#runtime-algebraic-contexts)

## Interface

<pre>
signature FINITE_FIELD_MOD =
sig
  type <a href="#type-field">field</a>
  eqtype <a href="#type-elt">elt</a>
  type <a href="#type-morphism">morphism</a>
  type <a href="#type-conway_hook">conway_hook</a> = IntInf.int * int -&gt; IntInf.int vector option
  val <a href="#val-init">init</a> : IntInf.int * int -&gt; field
  val <a href="#val-initwithhook">initWithHook</a> : conway_hook -&gt; IntInf.int * int -&gt; field
  val <a href="#val-initsparse">initSparse</a> : IntInf.int * int -&gt; field
  val <a href="#val-frompoly">fromPoly</a> : IntInf.int * IntInf.int vector -&gt; field
  val <a href="#val-isconway">isConway</a> : field -&gt; bool
  val <a href="#val-prime">prime</a> : field -&gt; IntInf.int
  val <a href="#val-degree">degree</a> : field -&gt; int
  val <a href="#val-order">order</a> : field -&gt; IntInf.int
  val <a href="#val-moduluspoly">modulusPoly</a> : field -&gt; IntInf.int vector
  val <a href="#val-gen">gen</a> : field -&gt; elt
  val <a href="#val-nbirred">nbIrred</a> : IntInf.int * int -&gt; IntInf.int
  val <a href="#val-zero">zero</a> : field -&gt; elt
  val <a href="#val-one">one</a> : field -&gt; elt
  val <a href="#val-ofint">ofInt</a> : field * IntInf.int -&gt; elt
  val <a href="#val-fromcoeffs">fromCoeffs</a> : field * IntInf.int vector -&gt; elt
  val <a href="#val-tocoeffs">toCoeffs</a> : field * elt -&gt; IntInf.int vector
  val <a href="#val-iszero">isZero</a> : elt -&gt; bool
  val <a href="#val-add">add</a> : field * elt * elt -&gt; elt
  val <a href="#val-sub">sub</a> : field * elt * elt -&gt; elt
  val <a href="#val-neg">neg</a> : field * elt -&gt; elt
  val <a href="#val-mul">mul</a> : field * elt * elt -&gt; elt
  val <a href="#val-inv">inv</a> : field * elt -&gt; elt
  val <a href="#val-divf">divF</a> : field * elt * elt -&gt; elt
  val <a href="#val-pow">pow</a> : field * elt * IntInf.int -&gt; elt
  val <a href="#val-frobenius">frobenius</a> : field * elt * int -&gt; elt
  val <a href="#val-trace">trace</a> : field * elt -&gt; IntInf.int
  val <a href="#val-norm">norm</a> : field * elt -&gt; IntInf.int
  val <a href="#val-minpoly">minPoly</a> : field * elt -&gt; IntInf.int vector
  val <a href="#val-charpoly">charPoly</a> : field * elt -&gt; IntInf.int vector
  val <a href="#val-primroot">primRoot</a> : field -&gt; {<a href="#fld-primroot.gen">gen</a> : elt, <a href="#fld-primroot.grouporderfactors">groupOrderFactors</a> : (IntInf.int * int) list}
  val <a href="#val-elemorder">elemOrder</a> : field * elt * (IntInf.int * int) list option -&gt; IntInf.int
  val <a href="#val-dlog">dlog</a> : field * elt * elt * (IntInf.int * int) list option -&gt; IntInf.int option
  val <a href="#val-sqrtopt">sqrtOpt</a> : field * elt -&gt; elt option
  val <a href="#val-tostring">toString</a> : field * string * elt -&gt; string
  val <a href="#val-embed">embed</a> : field * field -&gt; morphism
  val <a href="#val-extend">extend</a> : field * elt vector -&gt; field * morphism
  val <a href="#val-applymap">applyMap</a> : morphism * elt -&gt; elt
  val <a href="#val-compomap">compoMap</a> : morphism * morphism -&gt; morphism
  val <a href="#val-invmap">invMap</a> : morphism -&gt; morphism
  val <a href="#val-maprel">mapRel</a> : morphism * elt vector -&gt; elt vector
  val <a href="#val-tomathhom">toMathHom</a> : morphism -&gt; (elt, elt) MathMap.hom
  val <a href="#val-fieldctx">fieldCtx</a> : field -&gt; elt RingCtx.field_ctx
  val <a href="#val-finitefieldctx">finiteFieldCtx</a> : field -&gt; elt RingCtx.finite_field_ctx
end
</pre>

## Types

### <a name="type-field"></a>`field`

```sml
type field
```

Handle for a finite field `F_{p^n} = F_p[t]/(P(t))`.

### <a name="type-elt"></a>`elt`

```sml
eqtype elt
```

Element of a finite field `F_{p^n}`.

### <a name="type-morphism"></a>`morphism`

```sml
type morphism
```

Field homomorphism `sigma : F_{p^m} -> F_{p^n}` (`m | n`).

### <a name="type-conway_hook"></a>`conway_hook`

```sml
type conway_hook = IntInf.int * int -> IntInf.int vector option
```

Pure lookup hook supplying ascending coefficients of the Conway polynomial `C_{p,n}(t)`.

## Construction and inspection

### <a name="val-init"></a>`init`

```sml
val init : IntInf.int * int -> field
```

`init (p, n)` constructs `F_{p^n}` using the built-in Conway polynomial when tabulated, falling back to a deterministic monic irreducible over `F_p`.

**Raises** [`MathError.Error`](../sig/MATH_ERROR.md#exn-error) with `NotPrime` if `p` is not prime or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 1`.

**Equivalents** Magma `GF(p, n)`, `FiniteField(p, n)`; FLINT `fq_ctx_init`; SageMath `GF(p^n)`.

### <a name="val-initwithhook"></a>`initWithHook`

```sml
val initWithHook : conway_hook -> IntInf.int * int -> field
```

`initWithHook hook (p, n)` consults `hook (p, n)` for a Conway polynomial before falling back to built-in tables or deterministic construction.

**Raises** [`MathError.Error`](../sig/MATH_ERROR.md#exn-error) with `NotPrime`, [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), or `NotIrreducible`.

### <a name="val-initsparse"></a>`initSparse`

```sml
val initSparse : IntInf.int * int -> field
```

`initSparse (p, n)` constructs `F_{p^n}` using a deterministic sparse monic irreducible polynomial over `F_p` (PARI `ffinit` convention).

**Raises** [`MathError.Error`](../sig/MATH_ERROR.md#exn-error) with `NotPrime` if `p` is not prime or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 1`.

**Equivalents** PARI/GP `ffinit`.

### <a name="val-frompoly"></a>`fromPoly`

```sml
val fromPoly : IntInf.int * IntInf.int vector -> field
```

`fromPoly (p, coeffs)` constructs `F_p[t]/(P)` from ascending `F_p` coefficients `coeffs` of monic irreducible `P`.

**Raises** [`MathError.Error`](../sig/MATH_ERROR.md#exn-error) with `NotPrime` or `NotIrreducible` if invalid.

**Equivalents** Magma `ext<GF(p) | P>`; PARI/GP `ffgen(T)`.

### <a name="val-isconway"></a>`isConway`

```sml
val isConway : field -> bool
```

`isConway f` returns `true` iff the defining polynomial of `f` is certified to be the Conway polynomial `C_{p,n}`.

**Equivalents** Magma `ExistsConwayPolynomial`.

### <a name="val-prime"></a>`prime`

```sml
val prime : field -> IntInf.int
```

`prime f` returns the prime characteristic `p` of `f`.

### <a name="val-degree"></a>`degree`

```sml
val degree : field -> int
```

`degree f` returns the extension degree `n = [f : F_p]`.

### <a name="val-order"></a>`order`

```sml
val order : field -> IntInf.int
```

`order f` returns the cardinality `q = p^n`.

### <a name="val-moduluspoly"></a>`modulusPoly`

```sml
val modulusPoly : field -> IntInf.int vector
```

`modulusPoly f` returns the defining monic irreducible polynomial coefficients over `F_p` (ascending).

### <a name="val-gen"></a>`gen`

```sml
val gen : field -> elt
```

`gen f` returns the canonical generator `t mod P(t)` of `f`.

**Equivalents** Magma `Generator`; PARI/GP `ffgen`.

### <a name="val-nbirred"></a>`nbIrred`

```sml
val nbIrred : IntInf.int * int -> IntInf.int
```

`nbIrred (p, n)` returns the exact number of monic irreducible polynomials of degree `n` over `F_p`.

**Equivalents** PARI/GP `ffnbirred`.

## Element conversions and arithmetic

### <a name="val-zero"></a>`zero`

```sml
val zero : field -> elt
```

`zero f` returns `0` in `f`.

### <a name="val-one"></a>`one`

```sml
val one : field -> elt
```

`one f` returns `1` in `f`.

### <a name="val-ofint"></a>`ofInt`

```sml
val ofInt : field * IntInf.int -> elt
```

`ofInt (f, k)` embeds integer `k` into `f`.

### <a name="val-fromcoeffs"></a>`fromCoeffs`

```sml
val fromCoeffs : field * IntInf.int vector -> elt
```

`fromCoeffs (f, cs)` creates an element from ascending `F_p` coefficients reduced modulo `modulusPoly f`.

### <a name="val-tocoeffs"></a>`toCoeffs`

```sml
val toCoeffs : field * elt -> IntInf.int vector
```

`toCoeffs (f, x)` returns the canonical ascending `F_p` coefficient vector of length `<= degree f`.

### <a name="val-iszero"></a>`isZero`

```sml
val isZero : elt -> bool
```

`isZero x` tests whether `x = 0`.

### <a name="val-add"></a>`add`

```sml
val add : field * elt * elt -> elt
```

`add (f, a, b)` computes `a + b` in `f`.

### <a name="val-sub"></a>`sub`

```sml
val sub : field * elt * elt -> elt
```

`sub (f, a, b)` computes `a - b` in `f`.

### <a name="val-neg"></a>`neg`

```sml
val neg : field * elt -> elt
```

`neg (f, a)` computes `-a` in `f`.

### <a name="val-mul"></a>`mul`

```sml
val mul : field * elt * elt -> elt
```

`mul (f, a, b)` computes `a * b` in `f`.

### <a name="val-inv"></a>`inv`

```sml
val inv : field * elt -> elt
```

`inv (f, a)` computes `a^-1` in `f`.

**Raises** [`MathError.Error`](../sig/MATH_ERROR.md#exn-error) with `DivByZero` if `isZero a`.

### <a name="val-divf"></a>`divF`

```sml
val divF : field * elt * elt -> elt
```

`divF (f, a, b)` computes `a / b` in `f`.

**Raises** [`MathError.Error`](../sig/MATH_ERROR.md#exn-error) with `DivByZero` if `isZero b`.

### <a name="val-pow"></a>`pow`

```sml
val pow : field * elt * IntInf.int -> elt
```

`pow (f, a, e)` computes `a^e` in `f` for any integer `e`.

## Frobenius, multiplicative group, and discrete logarithm

### <a name="val-frobenius"></a>`frobenius`

```sml
val frobenius : field * elt * int -> elt
```

`frobenius (f, x, k)` computes `x^(p^k)` for integer `k` (supporting negative `k` mod `degree f`).

**Equivalents** Magma `Frobenius`; PARI/GP `fffrobenius`; FLINT `fq_frobenius`.

### <a name="val-trace"></a>`trace`

```sml
val trace : field * elt -> IntInf.int
```

`trace (f, x)` returns the absolute trace `Tr_{F_q/F_p}(x)` in `[0, p)`.

### <a name="val-norm"></a>`norm`

```sml
val norm : field * elt -> IntInf.int
```

`norm (f, x)` returns the absolute norm `N_{F_q/F_p}(x)` in `[0, p)`.

### <a name="val-minpoly"></a>`minPoly`

```sml
val minPoly : field * elt -> IntInf.int vector
```

`minPoly (f, x)` returns the monic minimal polynomial of `x` over `F_p` (ascending coefficients).

### <a name="val-charpoly"></a>`charPoly`

```sml
val charPoly : field * elt -> IntInf.int vector
```

`charPoly (f, x)` returns the monic characteristic polynomial of `x` over `F_p` (ascending coefficients).

### <a name="val-primroot"></a>`primRoot`

```sml
val primRoot : field -> {gen : elt, groupOrderFactors : (IntInf.int * int) list}
```

`primRoot f` returns a multiplicative generator of `F_q^*` along with the factorization of `q - 1`.

**Equivalents** Magma `PrimitiveElement`; PARI/GP `ffprimroot`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-primroot.gen"></a>`gen` | `elt` |  |
| <a name="fld-primroot.grouporderfactors"></a>`groupOrderFactors` | `(IntInf.int * int) list` |  |

### <a name="val-elemorder"></a>`elemOrder`

```sml
val elemOrder : field * elt * (IntInf.int * int) list option -> IntInf.int
```

`elemOrder (f, x, orderOpt)` computes the exact multiplicative order of nonzero `x` in `F_q^*`.

**Raises** [`MathError.Error`](../sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `isZero x`.

**Equivalents** Magma `Order`; PARI/GP `fforder`.

### <a name="val-dlog"></a>`dlog`

```sml
val dlog : field * elt * elt * (IntInf.int * int) list option -> IntInf.int option
```

`dlog (f, x, base, baseOrderOpt)` computes the discrete logarithm `e >= 0` such that `base^e = x`, or `NONE` if no solution exists.

**Equivalents** Magma `Log`; PARI/GP `fflog`.

### <a name="val-sqrtopt"></a>`sqrtOpt`

```sml
val sqrtOpt : field * elt -> elt option
```

`sqrtOpt (f, x)` returns `SOME r` with `r^2 = x` in `f`, or `NONE` if `x` is a non-square.

### <a name="val-tostring"></a>`toString`

```sml
val toString : field * string * elt -> string
```

`toString (f, varName, x)` formats `x` as a polynomial in `varName`.

## Field morphisms, embeddings, and extensions

### <a name="val-embed"></a>`embed`

```sml
val embed : field * field -> morphism
```

`embed (src, dst)` constructs a canonical embedding `src -> dst` whenever `prime src = prime dst` and `degree src | degree dst`.

When both fields are Conway, the embedding respects the Conway compatibility lattice `gen_src |-> gen_dst^((q_dst-1)/(q_src-1))`.

**Raises** [`MathError.Error`](../sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if no embedding exists.

**Equivalents** Magma `Embed`; PARI/GP `ffembed`.

### <a name="val-extend"></a>`extend`

```sml
val extend : field * elt vector -> field * morphism
```

`extend (base, relPoly)` constructs an extension `L/base` defined by irreducible `relPoly` over `base`, returning `(L, embedding)`.

**Raises** [`MathError.Error`](../sig/MATH_ERROR.md#exn-error) with `NotIrreducible` if `relPoly` is reducible over `base`.

**Equivalents** Magma `ext<base | relPoly>`; PARI/GP `ffextend`.

### <a name="val-applymap"></a>`applyMap`

```sml
val applyMap : morphism * elt -> elt
```

`applyMap (m, x)` evaluates morphism `m` at `x`.

**Equivalents** PARI/GP `ffmap`.

### <a name="val-compomap"></a>`compoMap`

```sml
val compoMap : morphism * morphism -> morphism
```

`compoMap (m1, m2)` returns the composite morphism `m1 o m2`.

**Raises** [`MathError.Error`](../sig/MATH_ERROR.md#exn-error) with `RingMismatch` if codomain of `m2` differs from domain of `m1`.

**Equivalents** PARI/GP `ffcompomap`.

### <a name="val-invmap"></a>`invMap`

```sml
val invMap : morphism -> morphism
```

`invMap m` returns the partial inverse (or full inverse for isomorphisms) of `m`.

**Equivalents** PARI/GP `ffinvmap`.

### <a name="val-maprel"></a>`mapRel`

```sml
val mapRel : morphism * elt vector -> elt vector
```

`mapRel (m, relPoly)` computes the relative polynomial of `codomain m` over `image m` or expresses elements via `m`.

**Equivalents** PARI/GP `ffmaprel`.

### <a name="val-tomathhom"></a>`toMathHom`

```sml
val toMathHom : morphism -> (elt, elt) MathMap.hom
```

`toMathHom m` lifts finite-field morphism `m` into a first-class [`MathMap.hom`](../sig/MATH_MAP.md#type-hom).

## Runtime algebraic contexts

### <a name="val-fieldctx"></a>`fieldCtx`

```sml
val fieldCtx : field -> elt RingCtx.field_ctx
```

`fieldCtx f` exposes `f` as a first-class [`RingCtx.field_ctx`](../sig/RING_CTX.md#type-field_ctx).

### <a name="val-finitefieldctx"></a>`finiteFieldCtx`

```sml
val finiteFieldCtx : field -> elt RingCtx.finite_field_ctx
```

`finiteFieldCtx f` exposes `f` as a first-class [`RingCtx.finite_field_ctx`](../sig/RING_CTX.md#type-finite_field_ctx).

---

<sub>Generated by runedoc from lib/math/algebra/finite\_field\_sig.sml; do not edit.</sub>
