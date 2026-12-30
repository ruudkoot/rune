# signature MAGMA_FLD_NUM

[Magma V2.30 Fields, Local Rings, and Function Fields Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_FLD_NUM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 35 of 35 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/fields/magma\_fld\_num\_sig.sml](../../../../../lib/compat/magma/fields/magma_fld_num_sig.sml) |

## Synopsis

```sml
signature MAGMA_FLD_NUM
structure MagmaFldNum :> MAGMA_FLD_NUM where type fld = Nf.t and type elt = Nf.elt
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaFldNum`](../str/MagmaFldNum.md) | Magma V2.30 typed compatibility facades for Number Fields (`H36`), Quadratic Fields (`H37`), and Cyclotomic Fields (`H38`). | [lib/compat/magma/fields/magma\_fld\_num.sml](../../../../../lib/compat/magma/fields/magma_fld_num.sml) |

Magma V2.30 Number Fields compatibility facade (`H36`).

**Equivalents** Magma V2.30 H36 [`NumberField`](#val-numberfield), [`Degree`](#val-degree), [`Signature`](#val-signature),
[`Discriminant`](#val-discriminant), [`DefiningPolynomial`](#val-definingpolynomial), [`IntegralBasis`](#val-integralbasis), [`Embeddings`](#val-embeddings),
[`Automorphisms`](#val-automorphisms), [`IsSubfield`](#val-issubfield), [`IsIsomorphic`](#val-isisomorphic), [`Compositum`](#val-compositum),
[`SplittingField`](#val-splittingfield), [`Subfields`](#val-subfields), [`RelativeField`](#val-relativefield), [`Norm`](#val-norm), [`Trace`](#val-trace),
`MinimalPolynomial`, [`Roots`](#val-roots), [`Factorization`](#val-factorization), [`RootsOfUnity`](#val-rootsofunity),
[`OptimizedRepresentation`](#val-optimizedrepresentation).

## Interface

<pre>
signature MAGMA_FLD_NUM =
sig
  type <a href="#type-fld">fld</a>
  eqtype <a href="#type-elt">elt</a>
  type <a href="#type-compositum_entry">compositum_entry</a> = NfExt.compositum_entry
  type <a href="#type-relative_tower">relative_tower</a> = NfExt.relative_tower
  val <a href="#val-numberfield">NumberField</a> : IntPoly.t -&gt; fld
  val <a href="#val-numberfieldwithprec">NumberFieldWithPrec</a> : IntPoly.t * int -&gt; fld
  val <a href="#val-degree">Degree</a> : fld -&gt; int
  val <a href="#val-signature">Signature</a> : fld -&gt; int * int
  val <a href="#val-discriminant">Discriminant</a> : fld -&gt; IntInf.int
  val <a href="#val-definingpolynomial">DefiningPolynomial</a> : fld -&gt; IntPoly.t
  val <a href="#val-integralbasis">IntegralBasis</a> : fld -&gt; RatPoly.t vector
  val <a href="#val-generator">Generator</a> : fld -&gt; elt
  val <a href="#val-frompoly">FromPoly</a> : fld * RatPoly.t -&gt; elt
  val <a href="#val-topoly">ToPoly</a> : fld * elt -&gt; RatPoly.t
  val <a href="#val-add">Add</a> : fld * elt * elt -&gt; elt
  val <a href="#val-sub">Sub</a> : fld * elt * elt -&gt; elt
  val <a href="#val-mul">Mul</a> : fld * elt * elt -&gt; elt
  val <a href="#val-exactquotient">ExactQuotient</a> : fld * elt * elt -&gt; elt
  val <a href="#val-pow">Pow</a> : fld * elt * IntInf.int -&gt; elt
  val <a href="#val-norm">Norm</a> : fld * elt -&gt; Rational.t
  val <a href="#val-trace">Trace</a> : fld * elt -&gt; Rational.t
  val <a href="#val-conjugates">Conjugates</a> : int -&gt; fld * elt -&gt; ComplexBall.t vector
  val <a href="#val-rootsofunity">RootsOfUnity</a> : fld -&gt; int * elt
  val <a href="#val-roots">Roots</a> : fld * elt PolyCtx.poly -&gt; elt list
  val <a href="#val-factorization">Factorization</a> : fld * elt PolyCtx.poly -&gt; elt * (elt PolyCtx.poly * int) list
  val <a href="#val-embeddings">Embeddings</a> : fld * fld -&gt; (elt, elt) MathMap.hom list
  val <a href="#val-automorphisms">Automorphisms</a> : fld -&gt; (elt, elt) MathMap.iso list
  val <a href="#val-issubfield">IsSubfield</a> : fld * fld -&gt; bool * (elt, elt) MathMap.hom option
  val <a href="#val-isisomorphic">IsIsomorphic</a> : fld * fld -&gt; bool * (elt, elt) MathMap.iso option
  val <a href="#val-compositum">Compositum</a> : fld * fld -&gt; compositum_entry list
  val <a href="#val-splittingfield">SplittingField</a> : IntPoly.t -&gt; IntPoly.t
  val <a href="#val-subfields">Subfields</a> : fld -&gt; (IntPoly.t * RatPoly.t) list
  val <a href="#val-relativefield">RelativeField</a> : fld * elt PolyCtx.poly -&gt; relative_tower
  val <a href="#val-optimizedrepresentation">OptimizedRepresentation</a> : IntPoly.t -&gt; IntPoly.t * RatPoly.t
  val <a href="#val-fieldcontext">FieldContext</a> : fld -&gt; elt RingCtx.field_ctx
end
</pre>

### <a name="type-fld"></a>`fld`

```sml
type fld
```

Number field handle ([`Nf.t`](../../../math/nf/sig/NF.md#type-t), refined via `where type`).

### <a name="type-elt"></a>`elt`

```sml
eqtype elt
```

Number field element ([`Nf.elt`](../../../math/nf/sig/NF.md#type-elt), refined via `where type`).

### <a name="type-compositum_entry"></a>`compositum_entry`

```sml
type compositum_entry = NfExt.compositum_entry
```

Compositum descriptor matching [`NfExt.compositum_entry`](../../../math/nf/sig/NF_EXT.md#type-compositum_entry).

### <a name="type-relative_tower"></a>`relative_tower`

```sml
type relative_tower = NfExt.relative_tower
```

Relative number field tower matching [`NfExt.relative_tower`](../../../math/nf/sig/NF_EXT.md#type-relative_tower).

### <a name="val-numberfield"></a>`NumberField`

```sml
val NumberField : IntPoly.t -> fld
```

`NumberField poly` constructs the number field `Q[x]/(poly)` at default precision `128`.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) with `NotIrreducible` if `poly` is reducible over `Q`.

### <a name="val-numberfieldwithprec"></a>`NumberFieldWithPrec`

```sml
val NumberFieldWithPrec : IntPoly.t * int -> fld
```

`NumberFieldWithPrec (poly, prec)` constructs `Q[x]/(poly)` at `prec` bits of complex precision.

### <a name="val-degree"></a>`Degree`

```sml
val Degree : fld -> int
```

`Degree k` returns `[k : Q]`.

### <a name="val-signature"></a>`Signature`

```sml
val Signature : fld -> int * int
```

`Signature k` returns `(r1, r2)` counting real and complex conjugate pairs of embeddings.

### <a name="val-discriminant"></a>`Discriminant`

```sml
val Discriminant : fld -> IntInf.int
```

`Discriminant k` returns the field discriminant `disc(O_k)`.

### <a name="val-definingpolynomial"></a>`DefiningPolynomial`

```sml
val DefiningPolynomial : fld -> IntPoly.t
```

`DefiningPolynomial k` returns the defining polynomial `T(x) in Z[x]` of `k`.

### <a name="val-integralbasis"></a>`IntegralBasis`

```sml
val IntegralBasis : fld -> RatPoly.t vector
```

`IntegralBasis k` returns the integral basis of `O_k` as polynomials in `Q[x]`.

### <a name="val-generator"></a>`Generator`

```sml
val Generator : fld -> elt
```

`Generator k` returns the primitive element `theta = x mod T(x)` in `k`.

### <a name="val-frompoly"></a>`FromPoly`

```sml
val FromPoly : fld * RatPoly.t -> elt
```

`FromPoly (k, p)` converts rational polynomial `p(theta)` into an element of `k`.

### <a name="val-topoly"></a>`ToPoly`

```sml
val ToPoly : fld * elt -> RatPoly.t
```

`ToPoly (k, x)` expresses `x in k` as a polynomial in `theta`.

### <a name="val-add"></a>`Add`

```sml
val Add : fld * elt * elt -> elt
```

`Add (k, a, b)` returns `a + b` in `k`.

### <a name="val-sub"></a>`Sub`

```sml
val Sub : fld * elt * elt -> elt
```

`Sub (k, a, b)` returns `a - b` in `k`.

### <a name="val-mul"></a>`Mul`

```sml
val Mul : fld * elt * elt -> elt
```

`Mul (k, a, b)` returns `a * b` in `k`.

### <a name="val-exactquotient"></a>`ExactQuotient`

```sml
val ExactQuotient : fld * elt * elt -> elt
```

`ExactQuotient (k, a, b)` returns `a / b` in `k`.

**Equivalents** Magma V2.30 [`ExactQuotient`](#val-exactquotient), `/` (`FldNum`).

### <a name="val-pow"></a>`Pow`

```sml
val Pow : fld * elt * IntInf.int -> elt
```

`Pow (k, a, e)` returns `a^e` in `k`.

### <a name="val-norm"></a>`Norm`

```sml
val Norm : fld * elt -> Rational.t
```

`Norm (k, a)` computes the absolute field norm `N_{k/Q}(a)`.

### <a name="val-trace"></a>`Trace`

```sml
val Trace : fld * elt -> Rational.t
```

`Trace (k, a)` computes the absolute field trace `Tr_{k/Q}(a)`.

### <a name="val-conjugates"></a>`Conjugates`

```sml
val Conjugates : int -> fld * elt -> ComplexBall.t vector
```

`Conjugates prec (k, a)` returns the `r1 + r2` complex embeddings of `a` at `prec` bits.

### <a name="val-rootsofunity"></a>`RootsOfUnity`

```sml
val RootsOfUnity : fld -> int * elt
```

`RootsOfUnity k` returns `(w, zeta)` giving the torsion unit group of `k`.

### <a name="val-roots"></a>`Roots`

```sml
val Roots : fld * elt PolyCtx.poly -> elt list
```

`Roots (k, poly)` computes all roots of `poly in k[y]` lying in `k`.

### <a name="val-factorization"></a>`Factorization`

```sml
val Factorization : fld * elt PolyCtx.poly -> elt * (elt PolyCtx.poly * int) list
```

`Factorization (k, poly)` factors `poly in k[y]` into `(leadCoeff, [(irred, mult)])`.

### <a name="val-embeddings"></a>`Embeddings`

```sml
val Embeddings : fld * fld -> (elt, elt) MathMap.hom list
```

`Embeddings (k1, k2)` returns all field embeddings `k1 -> k2` as [`MathMap.hom`](../../../math/algebra/sig/MATH_MAP.md#type-hom) values.

### <a name="val-automorphisms"></a>`Automorphisms`

```sml
val Automorphisms : fld -> (elt, elt) MathMap.iso list
```

`Automorphisms k` returns all Q-automorphisms of `k` as [`MathMap.iso`](../../../math/algebra/sig/MATH_MAP.md#type-iso) values.

### <a name="val-issubfield"></a>`IsSubfield`

```sml
val IsSubfield : fld * fld -> bool * (elt, elt) MathMap.hom option
```

`IsSubfield (k1, k2)` returns `(true, SOME emb)` if `k1` embeds into `k2`, else `(false, NONE)`.

### <a name="val-isisomorphic"></a>`IsIsomorphic`

```sml
val IsIsomorphic : fld * fld -> bool * (elt, elt) MathMap.iso option
```

`IsIsomorphic (k1, k2)` returns `(true, SOME iso)` if `k1` and `k2` are Q-isomorphic, else `(false, NONE)`.

### <a name="val-compositum"></a>`Compositum`

```sml
val Compositum : fld * fld -> compositum_entry list
```

`Compositum (k1, k2)` returns all irreducible composita of `k1` and `k2` with embeddings.

### <a name="val-splittingfield"></a>`SplittingField`

```sml
val SplittingField : IntPoly.t -> IntPoly.t
```

`SplittingField poly` returns a defining polynomial for the splitting field of `poly` over `Q`.

### <a name="val-subfields"></a>`Subfields`

```sml
val Subfields : fld -> (IntPoly.t * RatPoly.t) list
```

`Subfields k` returns all subfields `(definingPoly, embedding)` of `k`.

### <a name="val-relativefield"></a>`RelativeField`

```sml
val RelativeField : fld * elt PolyCtx.poly -> relative_tower
```

`RelativeField (base, relPoly)` constructs the relative tower `L = base[y]/(relPoly)`.

### <a name="val-optimizedrepresentation"></a>`OptimizedRepresentation`

```sml
val OptimizedRepresentation : IntPoly.t -> IntPoly.t * RatPoly.t
```

`OptimizedRepresentation poly` computes a reduced defining polynomial and reverse map via [`Nf.polRedBest`](../../../math/nf/sig/NF.md#val-polredbest).

### <a name="val-fieldcontext"></a>`FieldContext`

```sml
val FieldContext : fld -> elt RingCtx.field_ctx
```

`FieldContext k` exposes `k` as a [`RingCtx.field_ctx`](../../../math/algebra/sig/RING_CTX.md#type-field_ctx).

---

<sub>Generated by runedoc from lib/compat/magma/fields/magma\_fld\_num\_sig.sml; do not edit.</sub>
