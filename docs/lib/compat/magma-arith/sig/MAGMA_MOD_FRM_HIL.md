# signature MAGMA_MOD_FRM_HIL

[Magma V2.30 Arithmetic Geometry, Quaternion Orders, and Modular Forms Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_MOD_FRM_HIL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 19 of 19 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/arith/magma\_higher\_lfun\_sig.sml](../../../../../lib/compat/magma/arith/magma_higher_lfun_sig.sml) |

## Synopsis

```sml
signature MAGMA_MOD_FRM_HIL
structure MagmaModFrmHil :> MAGMA_MOD_FRM_HIL where type space = HilbertMF.t
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaModFrmHil`](../str/MagmaModFrmHil.md) | Magma V2.30 typed compatibility facades for Hilbert Modular Forms (`H149`), Modular Forms over Imaginary Quadratic Fields (`H150`), Algebraic Modular Forms (`H151`, V2.29), Admissible Representations of `GL_2(Q_p)` (`H152`), Hypergeometric Motives (`H138`), and L-Functions (`H139`). | [lib/compat/magma/arith/magma\_higher\_lfun.sml](../../../../../lib/compat/magma/arith/magma_higher_lfun.sml) |

Magma V2.30 Hilbert Modular Forms compatibility facade (`H149`).

**Equivalents** Magma V2.30 `H149` ([`HilbertCuspForms`](#val-hilbertcuspforms), [`QuaternionAlgebra`](#val-quaternionalgebra),
[`Dimension`](#val-dimension), [`HeckeOperator`](#val-heckeoperator), [`AtkinLehnerOperator`](#val-atkinlehneroperator), [`NewformDecomposition`](#val-newformdecomposition),
[`Mass`](#val-mass)).

## Interface

<pre>
signature MAGMA_MOD_FRM_HIL =
sig
  type <a href="#type-space">space</a>
  type <a href="#type-newform">newform</a> = HilbertMF.newform
  val <a href="#val-hilbertcuspforms">HilbertCuspForms</a> : {
    <a href="#fld-hilbertcuspforms.field">field</a> : Nf.t,
    <a href="#fld-hilbertcuspforms.level">level</a> : Ideal.t,
    <a href="#fld-hilbertcuspforms.weight">weight</a> : int list,
    <a href="#fld-hilbertcuspforms.budget">budget</a> : MathBudget.t
  } -&gt; space
  val <a href="#val-basefield">BaseField</a> : space -&gt; Nf.t
  val <a href="#val-level">Level</a> : space -&gt; Ideal.t
  val <a href="#val-weight">Weight</a> : space -&gt; int list
  val <a href="#val-dimension">Dimension</a> : space -&gt; int
  val <a href="#val-cuspidaldimension">CuspidalDimension</a> : space -&gt; int
  val <a href="#val-quaternionalgebra">QuaternionAlgebra</a> : space -&gt; QuatAlg.quat_nf
  val <a href="#val-quaternionorder">QuaternionOrder</a> : space -&gt; QuatAlg.order_nf
  val <a href="#val-leftidealclasscount">LeftIdealClassCount</a> : space -&gt; int
  val <a href="#val-unitindices">UnitIndices</a> : space -&gt; int vector
  val <a href="#val-mass">Mass</a> : space -&gt; Rational.t
  val <a href="#val-heckeoperator">HeckeOperator</a> : space * Ideal.t -&gt; RatMat.t
  val <a href="#val-atkinlehneroperator">AtkinLehnerOperator</a> : space * Ideal.t -&gt; RatMat.t
  val <a href="#val-eisensteinsubspace">EisensteinSubspace</a> : space -&gt; RatMat.t
  val <a href="#val-cuspidalsubspace">CuspidalSubspace</a> : space -&gt; RatMat.t
  val <a href="#val-restrictoperator">RestrictOperator</a> : space * RatMat.t * RatMat.t -&gt; RatMat.t
  val <a href="#val-newformdecomposition">NewformDecomposition</a> : space * Ideal.t list -&gt; newform list
end
</pre>

### <a name="type-space"></a>`space`

```sml
type space
```

Hilbert modular form space ([`HilbertMF.t`](../../../math/modform/sig/HILBERT_MF.md#type-t), refined via `where type`).

### <a name="type-newform"></a>`newform`

```sml
type newform = HilbertMF.newform
```

Hecke-irreducible cuspidal newform eigenspace ([`HilbertMF.newform`](../../../math/modform/sig/HILBERT_MF.md#type-newform)).

### <a name="val-hilbertcuspforms"></a>`HilbertCuspForms`

```sml
val HilbertCuspForms : {
  field : Nf.t,
  level : Ideal.t,
  weight : int list,
  budget : MathBudget.t
} -> space
```

`HilbertCuspForms spec` constructs `M_weight(level)` over totally real `field`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hilbertcuspforms.field"></a>`field` | `Nf.t` |  |
| <a name="fld-hilbertcuspforms.level"></a>`level` | `Ideal.t` |  |
| <a name="fld-hilbertcuspforms.weight"></a>`weight` | `int list` |  |
| <a name="fld-hilbertcuspforms.budget"></a>`budget` | `MathBudget.t` |  |

### <a name="val-basefield"></a>`BaseField`

```sml
val BaseField : space -> Nf.t
```

`BaseField sp` returns the totally real base number field `F` of `sp`.

### <a name="val-level"></a>`Level`

```sml
val Level : space -> Ideal.t
```

`Level sp` returns the level ideal `N` of `sp`.

### <a name="val-weight"></a>`Weight`

```sml
val Weight : space -> int list
```

`Weight sp` returns the weight vector `[k_1, ..., k_d]` of `sp`.

### <a name="val-dimension"></a>`Dimension`

```sml
val Dimension : space -> int
```

`Dimension sp` returns the total `Q`\-dimension of `sp`.

### <a name="val-cuspidaldimension"></a>`CuspidalDimension`

```sml
val CuspidalDimension : space -> int
```

`CuspidalDimension sp` returns the `Q`\-dimension of the cuspidal subspace of `sp`.

### <a name="val-quaternionalgebra"></a>`QuaternionAlgebra`

```sml
val QuaternionAlgebra : space -> QuatAlg.quat_nf
```

`QuaternionAlgebra sp` returns the totally definite quaternion algebra backing `sp`.

### <a name="val-quaternionorder"></a>`QuaternionOrder`

```sml
val QuaternionOrder : space -> QuatAlg.order_nf
```

`QuaternionOrder sp` returns the definite Eichler `O_F`\-order backing `sp`.

### <a name="val-leftidealclasscount"></a>`LeftIdealClassCount`

```sml
val LeftIdealClassCount : space -> int
```

`LeftIdealClassCount sp` returns the number `h(O)` of left `O`\-ideal classes.

### <a name="val-unitindices"></a>`UnitIndices`

```sml
val UnitIndices : space -> int vector
```

`UnitIndices sp` returns `[w_1, ..., w_h]` with `w_i = [O_R(I_i)^* : O_F^*]`.

### <a name="val-mass"></a>`Mass`

```sml
val Mass : space -> Rational.t
```

`Mass sp` returns the certified Eichler mass of `sp`.

### <a name="val-heckeoperator"></a>`HeckeOperator`

```sml
val HeckeOperator : space * Ideal.t -> RatMat.t
```

`HeckeOperator (sp, primeIdeal)` computes the exact Hecke matrix `T_p` on `sp`.

### <a name="val-atkinlehneroperator"></a>`AtkinLehnerOperator`

```sml
val AtkinLehnerOperator : space * Ideal.t -> RatMat.t
```

`AtkinLehnerOperator (sp, primeIdeal)` computes the Atkin-Lehner involution `W_p` on `sp`.

### <a name="val-eisensteinsubspace"></a>`EisensteinSubspace`

```sml
val EisensteinSubspace : space -> RatMat.t
```

`EisensteinSubspace sp` returns a row-basis matrix spanning the Eisenstein subspace.

### <a name="val-cuspidalsubspace"></a>`CuspidalSubspace`

```sml
val CuspidalSubspace : space -> RatMat.t
```

`CuspidalSubspace sp` returns a row-basis matrix spanning the cuspidal subspace.

### <a name="val-restrictoperator"></a>`RestrictOperator`

```sml
val RestrictOperator : space * RatMat.t * RatMat.t -> RatMat.t
```

`RestrictOperator (sp, basisMat, opMat)` restricts `opMat` to the invariant subspace `basisMat`.

### <a name="val-newformdecomposition"></a>`NewformDecomposition`

```sml
val NewformDecomposition : space * Ideal.t list -> newform list
```

`NewformDecomposition (sp, primes)` splits `CuspidalSubspace sp` into Hecke-irreducible newforms.

---

<sub>Generated by runedoc from lib/compat/magma/arith/magma\_higher\_lfun\_sig.sml; do not edit.</sub>
