# signature MAGMA_ALG_AFF

[Magma Commutative Algebra Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_ALG_AFF**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 12 of 12 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/commalg/magma\_alg\_aff\_sig.sml](../../../../../lib/compat/magma/commalg/magma_alg_aff_sig.sml) |

## Synopsis

```sml
signature MAGMA_ALG_AFF
structure MagmaAlgAff :> MAGMA_ALG_AFF
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaAlgAff`](../str/MagmaAlgAff.md) | Typed Magma V2.30 affine algebra facade (`H118`: `AlgAff`), dispatching directly to `AffineAlg`. | [lib/compat/magma/commalg/magma\_alg\_aff.sml](../../../../../lib/compat/magma/commalg/magma_alg_aff.sml) |

Typed Magma V2.30 affine algebra facade (`H118`: `AlgAff`), wrapping
[`AFFINE_ALG`](../../../math/commalg/sig/AFFINE_ALG.md) quotients `K[x]/I`, Noether normalization, finite-dimensional
vector-space bases, representation matrices, and homomorphisms.

**Equivalents** Magma V2.30 Handbook Chapter H118 (`RngMPolRes` / `AlgAff`).

## Interface

<pre>
signature MAGMA_ALG_AFF =
sig
  type 'a <a href="#type-alg_aff">alg_aff</a>
  type 'a <a href="#type-alg_aff_elt">alg_aff_elt</a>
  val <a href="#val-affinealgebra">AffineAlgebra</a> :
      MathBudget.t * 'a RingCtx.field_ctx * GroebnerCtx.ring * 'a MPoly.mpoly list
      -&gt; ('a alg_aff, 'a MPoly.mpoly list) MathError.decision
  val <a href="#val-elt">Elt</a> : 'a alg_aff * 'a MPoly.mpoly -&gt; 'a alg_aff_elt
  val <a href="#val-normalform">NormalForm</a> : 'a alg_aff_elt -&gt; 'a MPoly.mpoly
  val <a href="#val-dimension">Dimension</a> : 'a alg_aff -&gt; int
  val <a href="#val-isfinitedimensional">IsFiniteDimensional</a> : 'a alg_aff -&gt; bool
  val <a href="#val-vectorspacebasis">VectorSpaceBasis</a> : 'a alg_aff -&gt; 'a alg_aff_elt vector option
  val <a href="#val-representationmatrix">RepresentationMatrix</a> : 'a alg_aff * 'a alg_aff_elt -&gt; 'a MatCtx.mat option
  val <a href="#val-minimalpolynomial">MinimalPolynomial</a> : 'a alg_aff * 'a alg_aff_elt -&gt; 'a PolyCtx.poly option
  val <a href="#val-noethernormalisation">NoetherNormalisation</a> :
      MathBudget.t * Random.gen * 'a alg_aff
      -&gt; ({<a href="#fld-noethernormalisation.freevars">freeVars</a> : int list, <a href="#fld-noethernormalisation.transform">transform</a> : 'a MPoly.mpoly vector} * Random.gen,
          'a MPoly.mpoly list) MathError.decision
  val <a href="#val-hom">Hom</a> : 'a alg_aff * 'a alg_aff * 'a alg_aff_elt vector -&gt; ('a alg_aff_elt, 'a alg_aff_elt) MathMap.hom
end
</pre>

### <a name="type-alg_aff"></a>`alg_aff`

```sml
type 'a alg_aff
```

Affine commutative algebra handle `K[x_1, ..., x_n] / I`.

### <a name="type-alg_aff_elt"></a>`alg_aff_elt`

```sml
type 'a alg_aff_elt
```

Element of an affine algebra in canonical normal form.

### <a name="val-affinealgebra"></a>`AffineAlgebra`

```sml
val AffineAlgebra :
    MathBudget.t * 'a RingCtx.field_ctx * GroebnerCtx.ring * 'a MPoly.mpoly list
    -> ('a alg_aff, 'a MPoly.mpoly list) MathError.decision
```

`AffineAlgebra (bdg, fctx, r, rels)` constructs `K[x] / <rels>`.

**Equivalents** Magma V2.30 `quo<P | I>`.

### <a name="val-elt"></a>`Elt`

```sml
val Elt : 'a alg_aff * 'a MPoly.mpoly -> 'a alg_aff_elt
```

`Elt (A, p)` projects polynomial `p` into affine algebra `A`.

### <a name="val-normalform"></a>`NormalForm`

```sml
val NormalForm : 'a alg_aff_elt -> 'a MPoly.mpoly
```

`NormalForm x` extracts the canonical normal-form polynomial representative of `x`.

**Equivalents** Magma V2.30 [`NormalForm`](#val-normalform).

### <a name="val-dimension"></a>`Dimension`

```sml
val Dimension : 'a alg_aff -> int
```

`Dimension A` returns the Krull dimension of `A`.

**Equivalents** Magma V2.30 [`Dimension`](#val-dimension).

### <a name="val-isfinitedimensional"></a>`IsFiniteDimensional`

```sml
val IsFiniteDimensional : 'a alg_aff -> bool
```

`IsFiniteDimensional A` tests whether `dim_K A < oo`.

**Equivalents** Magma V2.30 [`IsFiniteDimensional`](#val-isfinitedimensional).

### <a name="val-vectorspacebasis"></a>`VectorSpaceBasis`

```sml
val VectorSpaceBasis : 'a alg_aff -> 'a alg_aff_elt vector option
```

`VectorSpaceBasis A` returns a `K`\-basis of finite-dimensional `A`, or `NONE`.

**Equivalents** Magma V2.30 `VectorSpace`.

### <a name="val-representationmatrix"></a>`RepresentationMatrix`

```sml
val RepresentationMatrix : 'a alg_aff * 'a alg_aff_elt -> 'a MatCtx.mat option
```

`RepresentationMatrix (A, x)` returns the multiplication matrix of `x` on finite-dimensional `A`, or `NONE`.

**Equivalents** Magma V2.30 [`RepresentationMatrix`](#val-representationmatrix).

### <a name="val-minimalpolynomial"></a>`MinimalPolynomial`

```sml
val MinimalPolynomial : 'a alg_aff * 'a alg_aff_elt -> 'a PolyCtx.poly option
```

`MinimalPolynomial (A, x)` computes the minimal polynomial of `x` in finite-dimensional `A`, or `NONE`.

**Equivalents** Magma V2.30 [`MinimalPolynomial`](#val-minimalpolynomial).

### <a name="val-noethernormalisation"></a>`NoetherNormalisation`

```sml
val NoetherNormalisation :
    MathBudget.t * Random.gen * 'a alg_aff
    -> ({freeVars : int list, transform : 'a MPoly.mpoly vector} * Random.gen,
        'a MPoly.mpoly list) MathError.decision
```

`NoetherNormalisation (bdg, rng, A)` computes a Noether normalization change of variables for `A`.

**Equivalents** Magma V2.30 [`NoetherNormalisation`](#val-noethernormalisation).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-noethernormalisation.freevars"></a>`freeVars` | `int list` |  |
| <a name="fld-noethernormalisation.transform"></a>`transform` | `'a MPoly.mpoly vector` |  |

### <a name="val-hom"></a>`Hom`

```sml
val Hom : 'a alg_aff * 'a alg_aff * 'a alg_aff_elt vector -> ('a alg_aff_elt, 'a alg_aff_elt) MathMap.hom
```

`Hom (src, dst, images)` constructs an affine algebra homomorphism `src -> dst`.

**Equivalents** Magma V2.30 `hom<src -> dst | images>`.

---

<sub>Generated by runedoc from lib/compat/magma/commalg/magma\_alg\_aff\_sig.sml; do not edit.</sub>
