# signature MAGMA_CRV_G1

[Magma V2.30 Arithmetic Geometry, Quaternion Orders, and Modular Forms Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_CRV_G1**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 29 of 29 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/arith/magma\_crv\_ell\_sig.sml](../../../../../lib/compat/magma/arith/magma_crv_ell_sig.sml) |

## Synopsis

```sml
signature MAGMA_CRV_G1
structure MagmaCrvG1 :> MAGMA_CRV_G1
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaCrvG1`](../str/MagmaCrvG1.md) | Magma V2.30 typed Models of Genus One Curves compatibility facade (`H135`). | [lib/compat/magma/arith/magma\_crv\_ell.sml](../../../../../lib/compat/magma/arith/magma_crv_ell.sml) |

Magma V2.30 Models of Genus One Curves compatibility facade (`H135`).

**Equivalents** Magma V2.30 `H135` (`GenusOneModel`, [`cInvariants`](#val-cinvariants),
`Discriminant`, [`Hessian`](#val-hessian), [`Jacobian`](#val-jacobian), [`IsEquivalent`](#val-isequivalent), [`Minimise`](#val-minimise),
[`Reduce`](#val-reduce), [`nCovering`](#val-ncovering), [`Equations`](#val-equations)).

## Interface

<pre>
signature MAGMA_CRV_G1 =
sig
  type 'a <a href="#type-deg2">deg2</a> = 'a Genus1Model.deg2
  type 'a <a href="#type-deg3">deg3</a> = 'a Genus1Model.deg3
  type 'a <a href="#type-deg4">deg4</a> = 'a Genus1Model.deg4
  type 'a <a href="#type-deg5">deg5</a> = 'a Genus1Model.deg5
  type 'a <a href="#type-model">model</a> = 'a Genus1Model.model
  type 'a <a href="#type-invariants">invariants</a> = 'a Genus1Model.invariants
  type 'a <a href="#type-transform">transform</a> = 'a Genus1Model.transform
  type <a href="#type-red_result">red_result</a> = Genus1Model.red_result
  val <a href="#val-degree">Degree</a> : 'a model -&gt; int
  val <a href="#val-genusonemodeldeg2">GenusOneModelDeg2</a> : 'a * 'a * 'a * 'a * 'a -&gt; 'a model
  val <a href="#val-genusonemodeldeg3">GenusOneModelDeg3</a> : 'a deg3 -&gt; 'a model
  val <a href="#val-genusonemodeldeg4">GenusOneModelDeg4</a> : 'a RingCtx.field_ctx -&gt; 'a MatCtx.mat * 'a MatCtx.mat -&gt; 'a model
  val <a href="#val-genusonemodeldeg5">GenusOneModelDeg5</a> : 'a RingCtx.field_ctx -&gt; 'a MatCtx.mat vector -&gt; 'a model
  val <a href="#val-genusonemodelfromellipticcurve">GenusOneModelFromEllipticCurve</a> : 'a RingCtx.field_ctx -&gt; int * 'a Ell.weierstrass -&gt; 'a model
  val <a href="#val-pencilquartic">PencilQuartic</a> : 'a RingCtx.field_ctx -&gt; 'a deg4 -&gt; 'a deg2
  val <a href="#val-equations">Equations</a> : 'a RingCtx.field_ctx -&gt; 'a deg5 -&gt; 'a MatCtx.mat vector
  val <a href="#val-deg2invariantsij">Deg2InvariantsIJ</a> : 'a RingCtx.field_ctx -&gt; 'a deg2 -&gt; {<a href="#fld-deg2invariantsij.i">i</a> : 'a, <a href="#fld-deg2invariantsij.j">j</a> : 'a, <a href="#fld-deg2invariantsij.disc">disc</a> : 'a}
  val <a href="#val-cinvariants">cInvariants</a> : 'a RingCtx.field_ctx -&gt; 'a model -&gt; 'a invariants
  val <a href="#val-cinvariantsq">cInvariantsQ</a> : Rational.t model -&gt; Rational.t invariants
  val <a href="#val-cinvariantsff">cInvariantsFF</a> : FiniteField.field * FiniteField.elt model -&gt; FiniteField.elt invariants
  val <a href="#val-hessian">Hessian</a> : 'a RingCtx.field_ctx -&gt; 'a model -&gt; 'a model
  val <a href="#val-jacobian">Jacobian</a> : 'a RingCtx.field_ctx -&gt; 'a model -&gt; 'a Ell.weierstrass
  val <a href="#val-jacobianq">JacobianQ</a> : Rational.t model -&gt; Ell.curve_q
  val <a href="#val-applytransform">ApplyTransform</a> : 'a RingCtx.field_ctx -&gt; 'a transform * 'a model -&gt; 'a model
  val <a href="#val-isequivalent">IsEquivalent</a> : 'a RingCtx.field_ctx -&gt; 'a model * 'a model -&gt; bool
  val <a href="#val-ncovering">nCovering</a> : 'a RingCtx.field_ctx -&gt; 'a model * 'a vector -&gt; 'a Ell.point
  val <a href="#val-minimise">Minimise</a> : Rational.t model -&gt; red_result
  val <a href="#val-reduce">Reduce</a> : Rational.t model -&gt; red_result
  val <a href="#val-minimiseandreduce">MinimiseAndReduce</a> : Rational.t model -&gt; red_result
end
</pre>

### <a name="type-deg2"></a>`deg2`

```sml
type 'a deg2 = 'a Genus1Model.deg2
```

Degree-2 binary quartic model (`'a Genus1Model.deg2`).

### <a name="type-deg3"></a>`deg3`

```sml
type 'a deg3 = 'a Genus1Model.deg3
```

Degree-3 ternary cubic model (`'a Genus1Model.deg3`).

### <a name="type-deg4"></a>`deg4`

```sml
type 'a deg4 = 'a Genus1Model.deg4
```

Degree-4 quadric intersection model (`'a Genus1Model.deg4`).

### <a name="type-deg5"></a>`deg5`

```sml
type 'a deg5 = 'a Genus1Model.deg5
```

Degree-5 `5x5` skew-symmetric Pfaffian model (`'a Genus1Model.deg5`).

### <a name="type-model"></a>`model`

```sml
type 'a model = 'a Genus1Model.model
```

Unified genus-one model of degree `2, 3, 4,` or `5` (`'a Genus1Model.model`).

### <a name="type-invariants"></a>`invariants`

```sml
type 'a invariants = 'a Genus1Model.invariants
```

Classical invariants `{c4, c6, disc, j}` (`'a Genus1Model.invariants`).

### <a name="type-transform"></a>`transform`

```sml
type 'a transform = 'a Genus1Model.transform
```

Transformation acting on a genus-one model (`'a Genus1Model.transform`).

### <a name="type-red_result"></a>`red_result`

```sml
type red_result = Genus1Model.red_result
```

Minimization or reduction outcome over `Q` ([`Genus1Model.red_result`](../../../math/curve/sig/GENUS1_MODEL.md#type-red_result)).

### <a name="val-degree"></a>`Degree`

```sml
val Degree : 'a model -> int
```

`Degree m` returns the model degree `n` in `{2, 3, 4, 5}`.

### <a name="val-genusonemodeldeg2"></a>`GenusOneModelDeg2`

```sml
val GenusOneModelDeg2 : 'a * 'a * 'a * 'a * 'a -> 'a model
```

`GenusOneModelDeg2 (a, b, c, d, e)` constructs a degree-2 binary quartic model.

### <a name="val-genusonemodeldeg3"></a>`GenusOneModelDeg3`

```sml
val GenusOneModelDeg3 : 'a deg3 -> 'a model
```

`GenusOneModelDeg3 coeffs` constructs a degree-3 ternary cubic model.

### <a name="val-genusonemodeldeg4"></a>`GenusOneModelDeg4`

```sml
val GenusOneModelDeg4 : 'a RingCtx.field_ctx -> 'a MatCtx.mat * 'a MatCtx.mat -> 'a model
```

`GenusOneModelDeg4 ctx (m1, m2)` constructs a validated degree-4 quadric-intersection model.

### <a name="val-genusonemodeldeg5"></a>`GenusOneModelDeg5`

```sml
val GenusOneModelDeg5 : 'a RingCtx.field_ctx -> 'a MatCtx.mat vector -> 'a model
```

`GenusOneModelDeg5 ctx mats` constructs a validated degree-5 Pfaffian model.

### <a name="val-genusonemodelfromellipticcurve"></a>`GenusOneModelFromEllipticCurve`

```sml
val GenusOneModelFromEllipticCurve : 'a RingCtx.field_ctx -> int * 'a Ell.weierstrass -> 'a model
```

`GenusOneModelFromEllipticCurve ctx (n, w)` constructs the trivial degree-`n` model of `w`.

### <a name="val-pencilquartic"></a>`PencilQuartic`

```sml
val PencilQuartic : 'a RingCtx.field_ctx -> 'a deg4 -> 'a deg2
```

`PencilQuartic ctx d4` returns the degree-2 pencil quartic of a degree-4 model.

### <a name="val-equations"></a>`Equations`

```sml
val Equations : 'a RingCtx.field_ctx -> 'a deg5 -> 'a MatCtx.mat vector
```

`Equations ctx d5` returns the five `5x5` symmetric Pfaffian quadric matrices of `d5`.

### <a name="val-deg2invariantsij"></a>`Deg2InvariantsIJ`

```sml
val Deg2InvariantsIJ : 'a RingCtx.field_ctx -> 'a deg2 -> {i : 'a, j : 'a, disc : 'a}
```

`Deg2InvariantsIJ ctx d2` returns classical binary quartic invariants `{i, j, disc}`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-deg2invariantsij.i"></a>`i` | `'a` |  |
| <a name="fld-deg2invariantsij.j"></a>`j` | `'a` |  |
| <a name="fld-deg2invariantsij.disc"></a>`disc` | `'a` |  |

### <a name="val-cinvariants"></a>`cInvariants`

```sml
val cInvariants : 'a RingCtx.field_ctx -> 'a model -> 'a invariants
```

`cInvariants ctx m` returns Fisher's exact invariants `{c4, c6, disc, j}`.

### <a name="val-cinvariantsq"></a>`cInvariantsQ`

```sml
val cInvariantsQ : Rational.t model -> Rational.t invariants
```

`cInvariantsQ m` computes Fisher's exact invariants over `Q` (including degree 5).

### <a name="val-cinvariantsff"></a>`cInvariantsFF`

```sml
val cInvariantsFF : FiniteField.field * FiniteField.elt model -> FiniteField.elt invariants
```

`cInvariantsFF (ff, m)` computes Fisher's exact invariants over finite field `ff`.

### <a name="val-hessian"></a>`Hessian`

```sml
val Hessian : 'a RingCtx.field_ctx -> 'a model -> 'a model
```

`Hessian ctx m` computes the covariant Hessian model of `m`.

### <a name="val-jacobian"></a>`Jacobian`

```sml
val Jacobian : 'a RingCtx.field_ctx -> 'a model -> 'a Ell.weierstrass
```

`Jacobian ctx m` returns the Jacobian elliptic curve of smooth model `m`.

### <a name="val-jacobianq"></a>`JacobianQ`

```sml
val JacobianQ : Rational.t model -> Ell.curve_q
```

`JacobianQ m` returns the initialized [`Ell.curve_q`](../../../math/curve/sig/ELL.md#type-curve_q) Jacobian of rational model `m`.

### <a name="val-applytransform"></a>`ApplyTransform`

```sml
val ApplyTransform : 'a RingCtx.field_ctx -> 'a transform * 'a model -> 'a model
```

`ApplyTransform ctx (tr, m)` applies transformation `tr` to model `m`.

### <a name="val-isequivalent"></a>`IsEquivalent`

```sml
val IsEquivalent : 'a RingCtx.field_ctx -> 'a model * 'a model -> bool
```

`IsEquivalent ctx (m1, m2)` tests invariant equivalence of two genus-one models.

### <a name="val-ncovering"></a>`nCovering`

```sml
val nCovering : 'a RingCtx.field_ctx -> 'a model * 'a vector -> 'a Ell.point
```

`nCovering ctx (m, pt)` evaluates the degree-`n^2` covering map `C -> E` at `pt`.

### <a name="val-minimise"></a>`Minimise`

```sml
val Minimise : Rational.t model -> red_result
```

`Minimise m` performs Cremona-Fisher-Stoll prime-by-prime minimization over `Q`.

### <a name="val-reduce"></a>`Reduce`

```sml
val Reduce : Rational.t model -> red_result
```

`Reduce m` performs Cremona-Stoll `SL_n(Z)` covariant LLL reduction over `Q`.

### <a name="val-minimiseandreduce"></a>`MinimiseAndReduce`

```sml
val MinimiseAndReduce : Rational.t model -> red_result
```

`MinimiseAndReduce m` runs [`Minimise`](#val-minimise) followed by [`Reduce`](#val-reduce) over `Q`.

---

<sub>Generated by runedoc from lib/compat/magma/arith/magma\_crv\_ell\_sig.sml; do not edit.</sub>
