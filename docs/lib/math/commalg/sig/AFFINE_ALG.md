# signature AFFINE_ALG

[Commutative Algebra](../README.md) &rsaquo; Mathematics &rsaquo; **AFFINE_ALG**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 32 of 32 entries documented |
| Tests | not listed |
| Source | [lib/math/commalg/affine\_alg\_sig.sml](../../../../../lib/math/commalg/affine_alg_sig.sml) |

## Synopsis

```sml
signature AFFINE_ALG
structure AffineAlg :> AFFINE_ALG
```

| Implementation |  | Source |
| --- | --- | --- |
| [`AffineAlg`](../str/AffineAlg.md) |  | [lib/math/commalg/affine\_alg.sml](../../../../../lib/math/commalg/affine_alg.sml) |

Affine commutative algebras `A = K[x_1, ..., x_n] / I` over any
[`RingCtx.field_ctx`](../../algebra/sig/RING_CTX.md#type-field_ctx), providing canonical normal-form arithmetic, [`RingCtx`](../../algebra/str/RingCtx.md)
and `AlgebraCtx` adapters, Logar / Greuel-Pfister Noether normalization,
finite-dimensional vector-space bases and multiplication representations,
and [`MathMap.hom`](../../algebra/sig/MATH_MAP.md#type-hom) algebra homomorphisms.

**Equivalents** Magma `AffineAlgebra`, `NoetherNormalisation`,
`IsFiniteDimensional`, `VectorSpace`, `RepresentationMatrix`,
`MinimalPolynomial`, [`hom`](#val-hom); Singular `noetherNormal`, `kbase`.

## Contents

[Construction and inspection](#construction-and-inspection) &middot;
[Element arithmetic](#element-arithmetic) &middot;
[Structural invariants, finite-dimensional representations, and Noether normalization](#structural-invariants-finite-dimensional-representations-and-noether-normalization) &middot;
[Algebraic contexts and homomorphisms](#algebraic-contexts-and-homomorphisms)

## Interface

<pre>
signature AFFINE_ALG =
sig
  type <a href="#type-budget">budget</a> = {
    <a href="#fld-budget.math">math</a> : MathBudget.t,
    <a href="#fld-budget.maxspolys">maxSPolys</a> : int,
    <a href="#fld-budget.maxmatrixrows">maxMatrixRows</a> : int,
    <a href="#fld-budget.maxmatrixcols">maxMatrixCols</a> : int,
    <a href="#fld-budget.maxnnz">maxNnz</a> : int,
    <a href="#fld-budget.maxbasissize">maxBasisSize</a> : int,
    <a href="#fld-budget.maxdegree">maxDegree</a> : int,
    <a href="#fld-budget.maxterms">maxTerms</a> : int
  }
  type 'a <a href="#type-alg">alg</a>
  type 'a <a href="#type-elt">elt</a>
  type 'a <a href="#type-noether_norm">noether_norm</a> = {
    <a href="#fld-noether_norm.freevars">freeVars</a> : int list,
    <a href="#fld-noether_norm.transform">transform</a> : 'a MPoly.mpoly vector,
    <a href="#fld-noether_norm.inversetransform">inverseTransform</a> : 'a MPoly.mpoly vector,
    <a href="#fld-noether_norm.integralgenerators">integralGenerators</a> : 'a MPoly.mpoly list
  }
  val <a href="#val-init">init</a> :
      budget -&gt; 'a RingCtx.field_ctx -&gt; GroebnerCtx.ring * 'a MPoly.mpoly list
      -&gt; ('a alg, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-fromgroebnerbasis">fromGroebnerBasis</a> : 'a RingCtx.field_ctx -&gt; GroebnerCtx.ring * 'a GroebnerCtx.poly list -&gt; 'a alg
  val <a href="#val-spec">spec</a> : 'a alg -&gt; MPoly.ring_spec
  val <a href="#val-definingbasis">definingBasis</a> : 'a alg -&gt; 'a GroebnerCtx.poly list
  val <a href="#val-zero">zero</a> : 'a alg -&gt; 'a elt
  val <a href="#val-one">one</a> : 'a alg -&gt; 'a elt
  val <a href="#val-frommpoly">fromMPoly</a> : 'a alg * 'a MPoly.mpoly -&gt; 'a elt
  val <a href="#val-lift">lift</a> : 'a elt -&gt; 'a MPoly.mpoly
  val <a href="#val-add">add</a> : 'a alg * 'a elt * 'a elt -&gt; 'a elt
  val <a href="#val-sub">sub</a> : 'a alg * 'a elt * 'a elt -&gt; 'a elt
  val <a href="#val-neg">neg</a> : 'a alg * 'a elt -&gt; 'a elt
  val <a href="#val-scale">scale</a> : 'a alg * 'a * 'a elt -&gt; 'a elt
  val <a href="#val-mul">mul</a> : 'a alg * 'a elt * 'a elt -&gt; 'a elt
  val <a href="#val-invopt">invOpt</a> : budget -&gt; 'a alg * 'a elt -&gt; 'a elt option
  val <a href="#val-equal">equal</a> : 'a alg * 'a elt * 'a elt -&gt; bool
  val <a href="#val-iszero">isZero</a> : 'a alg * 'a elt -&gt; bool
  val <a href="#val-tostring">toString</a> : 'a alg * 'a elt -&gt; string
  val <a href="#val-dimension">dimension</a> : 'a alg -&gt; int
  val <a href="#val-isfinitedimensional">isFiniteDimensional</a> : 'a alg -&gt; bool
  val <a href="#val-vectorspacebasis">vectorSpaceBasis</a> : 'a alg -&gt; 'a elt vector option
  val <a href="#val-coordinates">coordinates</a> : 'a alg * 'a elt -&gt; 'a vector option
  val <a href="#val-representationmatrix">representationMatrix</a> : 'a alg * 'a elt -&gt; 'a MatCtx.mat option
  val <a href="#val-minimalpolynomial">minimalPolynomial</a> : 'a alg * 'a elt -&gt; 'a PolyCtx.poly option
  val <a href="#val-noethernormalization">noetherNormalization</a> :
      budget -&gt; Random.gen * 'a alg
      -&gt; ('a noether_norm * Random.gen, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-ringctx">ringCtx</a> : 'a alg -&gt; 'a elt RingCtx.ring_ctx
  val <a href="#val-algebractx">algebraCtx</a> : 'a alg -&gt; ('a, 'a elt) RingCtx.algebra_ctx
  val <a href="#val-hom">hom</a> : 'a alg * 'a alg * 'a elt vector -&gt; ('a elt, 'a elt) MathMap.hom
  val <a href="#val-kernel">kernel</a> :
      budget -&gt; 'a alg * 'a alg * 'a elt vector
      -&gt; ('a MPoly.mpoly list, 'a GroebnerCtx.poly list) MathError.decision
end
</pre>

### <a name="type-budget"></a>`budget`

```sml
type budget = {
  math : MathBudget.t,
  maxSPolys : int,
  maxMatrixRows : int,
  maxMatrixCols : int,
  maxNnz : int,
  maxBasisSize : int,
  maxDegree : int,
  maxTerms : int
}
```

Commutative algebra resource budget matching [`COMM_ALG_BUDGET.t`](../sig/COMM_ALG_BUDGET.md#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-budget.math"></a>`math` | `MathBudget.t` |  |
| <a name="fld-budget.maxspolys"></a>`maxSPolys` | `int` |  |
| <a name="fld-budget.maxmatrixrows"></a>`maxMatrixRows` | `int` |  |
| <a name="fld-budget.maxmatrixcols"></a>`maxMatrixCols` | `int` |  |
| <a name="fld-budget.maxnnz"></a>`maxNnz` | `int` |  |
| <a name="fld-budget.maxbasissize"></a>`maxBasisSize` | `int` |  |
| <a name="fld-budget.maxdegree"></a>`maxDegree` | `int` |  |
| <a name="fld-budget.maxterms"></a>`maxTerms` | `int` |  |

### <a name="type-alg"></a>`alg`

```sml
type 'a alg
```

Affine commutative algebra handle `K[x_1, ..., x_n] / I` with reduced Groebner basis of `I`.

### <a name="type-elt"></a>`elt`

```sml
type 'a elt
```

Element of an affine algebra stored in canonical normal form modulo `I`.

### <a name="type-noether_norm"></a>`noether_norm`

```sml
type 'a noether_norm = {
  freeVars : int list,
  transform : 'a MPoly.mpoly vector,
  inverseTransform : 'a MPoly.mpoly vector,
  integralGenerators : 'a MPoly.mpoly list
}
```

Linear change of coordinates witnessing Noether normalization `K[y_1, ..., y_d] -> A`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-noether_norm.freevars"></a>`freeVars` | `int list` |  |
| <a name="fld-noether_norm.transform"></a>`transform` | `'a MPoly.mpoly vector` |  |
| <a name="fld-noether_norm.inversetransform"></a>`inverseTransform` | `'a MPoly.mpoly vector` |  |
| <a name="fld-noether_norm.integralgenerators"></a>`integralGenerators` | `'a MPoly.mpoly list` |  |

## Construction and inspection

### <a name="val-init"></a>`init`

```sml
val init :
    budget -> 'a RingCtx.field_ctx -> GroebnerCtx.ring * 'a MPoly.mpoly list
    -> ('a alg, 'a GroebnerCtx.poly list) MathError.decision
```

`init bdg fctx (r, gens)` constructs the affine algebra `K[x]/<gens>` by computing the reduced Groebner basis of `<gens>`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) on invalid inputs.

**Equivalents** Magma `quo<P | I>`.

### <a name="val-fromgroebnerbasis"></a>`fromGroebnerBasis`

```sml
val fromGroebnerBasis : 'a RingCtx.field_ctx -> GroebnerCtx.ring * 'a GroebnerCtx.poly list -> 'a alg
```

`fromGroebnerBasis fctx (r, gb)` builds an affine algebra directly from a reduced Groebner basis `gb` in `r`.

### <a name="val-spec"></a>`spec`

```sml
val spec : 'a alg -> MPoly.ring_spec
```

`spec a` returns the variable descriptor of `a`.

### <a name="val-definingbasis"></a>`definingBasis`

```sml
val definingBasis : 'a alg -> 'a GroebnerCtx.poly list
```

`definingBasis a` returns the reduced Groebner basis of the defining ideal of `a`.

## Element arithmetic

### <a name="val-zero"></a>`zero`

```sml
val zero : 'a alg -> 'a elt
```

`zero a` returns `0` in `a`.

### <a name="val-one"></a>`one`

```sml
val one : 'a alg -> 'a elt
```

`one a` returns `1` in `a`.

### <a name="val-frommpoly"></a>`fromMPoly`

```sml
val fromMPoly : 'a alg * 'a MPoly.mpoly -> 'a elt
```

`fromMPoly (a, p)` reduces `p` modulo the defining ideal of `a`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` if spec differs from `a`.

### <a name="val-lift"></a>`lift`

```sml
val lift : 'a elt -> 'a MPoly.mpoly
```

`lift x` returns the canonical normal-form representative polynomial of `x`.

### <a name="val-add"></a>`add`

```sml
val add : 'a alg * 'a elt * 'a elt -> 'a elt
```

`add (a, x, y)` computes `x + y` in `a`.

### <a name="val-sub"></a>`sub`

```sml
val sub : 'a alg * 'a elt * 'a elt -> 'a elt
```

`sub (a, x, y)` computes `x - y` in `a`.

### <a name="val-neg"></a>`neg`

```sml
val neg : 'a alg * 'a elt -> 'a elt
```

`neg (a, x)` computes `-x` in `a`.

### <a name="val-scale"></a>`scale`

```sml
val scale : 'a alg * 'a * 'a elt -> 'a elt
```

`scale (a, c, x)` computes `c * x` in `a`.

### <a name="val-mul"></a>`mul`

```sml
val mul : 'a alg * 'a elt * 'a elt -> 'a elt
```

`mul (a, x, y)` computes `x * y` reduced modulo `I`.

### <a name="val-invopt"></a>`invOpt`

```sml
val invOpt : budget -> 'a alg * 'a elt -> 'a elt option
```

`invOpt bdg (a, x)` computes `x^(-1)` in `a` via Groebner cofactor search, returning `NONE` if `x` is not a unit.

### <a name="val-equal"></a>`equal`

```sml
val equal : 'a alg * 'a elt * 'a elt -> bool
```

`equal (a, x, y)` tests exact equality `x = y` in `a`.

### <a name="val-iszero"></a>`isZero`

```sml
val isZero : 'a alg * 'a elt -> bool
```

`isZero (a, x)` tests whether `x = 0` in `a`.

### <a name="val-tostring"></a>`toString`

```sml
val toString : 'a alg * 'a elt -> string
```

`toString (a, x)` formats `x` in canonical ASCII notation.

## Structural invariants, finite-dimensional representations, and Noether normalization

### <a name="val-dimension"></a>`dimension`

```sml
val dimension : 'a alg -> int
```

`dimension a` returns the Krull dimension of `a` (`~1` for the zero ring).

### <a name="val-isfinitedimensional"></a>`isFiniteDimensional`

```sml
val isFiniteDimensional : 'a alg -> bool
```

`isFiniteDimensional a` tests whether `dim_K a < oo` (equivalently `dimension a <= 0`).

**Equivalents** Magma `IsFiniteDimensional`.

### <a name="val-vectorspacebasis"></a>`vectorSpaceBasis`

```sml
val vectorSpaceBasis : 'a alg -> 'a elt vector option
```

`vectorSpaceBasis a` returns the standard monomial `K`\-basis of finite-dimensional `a`, or `NONE` if infinite-dimensional.

**Equivalents** Singular `kbase`.

### <a name="val-coordinates"></a>`coordinates`

```sml
val coordinates : 'a alg * 'a elt -> 'a vector option
```

`coordinates (a, x)` returns the coordinate row vector of `x` in `vectorSpaceBasis a`, or `NONE` if infinite-dimensional.

### <a name="val-representationmatrix"></a>`representationMatrix`

```sml
val representationMatrix : 'a alg * 'a elt -> 'a MatCtx.mat option
```

`representationMatrix (a, x)` returns the row-convention multiplication matrix of `x` on finite-dimensional `a`, or `NONE`.

**Equivalents** Magma `RepresentationMatrix`.

### <a name="val-minimalpolynomial"></a>`minimalPolynomial`

```sml
val minimalPolynomial : 'a alg * 'a elt -> 'a PolyCtx.poly option
```

`minimalPolynomial (a, x)` computes the monic minimal polynomial of `x` over `K` in finite-dimensional `a`, or `NONE`.

**Equivalents** Magma `MinimalPolynomial`.

### <a name="val-noethernormalization"></a>`noetherNormalization`

```sml
val noetherNormalization :
    budget -> Random.gen * 'a alg
    -> ('a noether_norm * Random.gen, 'a GroebnerCtx.poly list) MathError.decision
```

`noetherNormalization bdg (rng, a)` computes a Noether normalization of `a` (Logar / Greuel-Pfister).

**Equivalents** Magma `NoetherNormalisation`; Singular `noetherNormal`.

## Algebraic contexts and homomorphisms

### <a name="val-ringctx"></a>`ringCtx`

```sml
val ringCtx : 'a alg -> 'a elt RingCtx.ring_ctx
```

`ringCtx a` exposes `a` as a first-class commutative [`RingCtx.ring_ctx`](../../algebra/sig/RING_CTX.md#type-ring_ctx).

### <a name="val-algebractx"></a>`algebraCtx`

```sml
val algebraCtx : 'a alg -> ('a, 'a elt) RingCtx.algebra_ctx
```

`algebraCtx a` exposes `a` as a first-class [`RingCtx.algebra_ctx`](../../algebra/sig/RING_CTX.md#type-algebra_ctx) over its base field.

### <a name="val-hom"></a>`hom`

```sml
val hom : 'a alg * 'a alg * 'a elt vector -> ('a elt, 'a elt) MathMap.hom
```

`hom (src, dst, images)` constructs an algebra homomorphism `src -> dst` mapping variable `x_i` to `images[i]`, validating that defining relations vanish.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `images` do not satisfy the defining ideal of `src`.

**Equivalents** Magma `hom<src -> dst | images>`.

### <a name="val-kernel"></a>`kernel`

```sml
val kernel :
    budget -> 'a alg * 'a alg * 'a elt vector
    -> ('a MPoly.mpoly list, 'a GroebnerCtx.poly list) MathError.decision
```

`kernel bdg (src, dst, images)` computes the kernel ideal of the homomorphism `x_i |-> images[i]` in `src`.

**Equivalents** Magma `Kernel`.

---

<sub>Generated by runedoc from lib/math/commalg/affine\_alg\_sig.sml; do not edit.</sub>
