# signature MAGMA_MOD_FRM_ALG

[Magma V2.30 Arithmetic Geometry, Quaternion Orders, and Modular Forms Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_MOD_FRM_ALG**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 16 of 16 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/arith/magma\_higher\_lfun\_sig.sml](../../../../../lib/compat/magma/arith/magma_higher_lfun_sig.sml) |

## Synopsis

```sml
signature MAGMA_MOD_FRM_ALG
structure MagmaModFrmAlg :> MAGMA_MOD_FRM_ALG where type space = AlgMF.t
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaModFrmAlg`](../str/MagmaModFrmAlg.md) | Magma V2.30 typed Algebraic Modular Forms compatibility facade (`H151`, V2.29). | [lib/compat/magma/arith/magma\_higher\_lfun.sml](../../../../../lib/compat/magma/arith/magma_higher_lfun.sml) |

Magma V2.30 Algebraic Modular Forms compatibility facade (`H151`, V2.29).

**Equivalents** Magma V2.30 `H151` ([`OrthogonalModularForms`](#val-orthogonalmodularforms),
[`UnitaryModularForms`](#val-unitarymodularforms), [`Dimension`](#val-dimension), [`GenusRepresentatives`](#val-genusrepresentatives), [`Mass`](#val-mass),
[`HeckeOperator`](#val-heckeoperator), [`CuspidalSubspace`](#val-cuspidalsubspace), [`Decomposition`](#val-decomposition)).

## Interface

<pre>
signature MAGMA_MOD_FRM_ALG =
sig
  type <a href="#type-space">space</a>
  type <a href="#type-eigenform">eigenform</a> = AlgMF.eigenform
  val <a href="#val-orthogonalmodularforms">OrthogonalModularForms</a> : {
    <a href="#fld-orthogonalmodularforms.gram">gram</a> : IntMat.t,
    <a href="#fld-orthogonalmodularforms.weight">weight</a> : int,
    <a href="#fld-orthogonalmodularforms.character">character</a> : (IntMat.t -&gt; Rational.t) option,
    <a href="#fld-orthogonalmodularforms.budget">budget</a> : MathBudget.t
  } -&gt; (space, space) MathError.decision
  val <a href="#val-unitarymodularforms">UnitaryModularForms</a> : {
    <a href="#fld-unitarymodularforms.hermitiangram">hermitianGram</a> : (Rational.t * Rational.t) vector vector,
    <a href="#fld-unitarymodularforms.disc">disc</a> : IntInf.int,
    <a href="#fld-unitarymodularforms.budget">budget</a> : MathBudget.t
  } -&gt; (space, space) MathError.decision
  val <a href="#val-dimension">Dimension</a> : space -&gt; int
  val <a href="#val-genussize">GenusSize</a> : space -&gt; int
  val <a href="#val-genusrepresentatives">GenusRepresentatives</a> : space -&gt; IntMat.t list
  val <a href="#val-automorphismorders">AutomorphismOrders</a> : space -&gt; IntInf.int vector
  val <a href="#val-mass">Mass</a> : space -&gt; Rational.t
  val <a href="#val-peterssonweights">PeterssonWeights</a> : space -&gt; Rational.t vector
  val <a href="#val-heckeoperator">HeckeOperator</a> : space * IntInf.int -&gt; RatMat.t
  val <a href="#val-heckeoperatork">HeckeOperatorK</a> : space * IntInf.int * int -&gt; RatMat.t
  val <a href="#val-eisensteinsubspace">EisensteinSubspace</a> : space -&gt; RatMat.t
  val <a href="#val-cuspidalsubspace">CuspidalSubspace</a> : space -&gt; RatMat.t
  val <a href="#val-isselfadjoint">IsSelfAdjoint</a> : space * RatMat.t -&gt; bool
  val <a href="#val-decomposition">Decomposition</a> : space * IntInf.int list -&gt; eigenform list
end
</pre>

### <a name="type-space"></a>`space`

```sml
type space
```

Algebraic modular form space ([`AlgMF.t`](../../../math/modform/sig/ALG_MF.md#type-t), refined via `where type`).

### <a name="type-eigenform"></a>`eigenform`

```sml
type eigenform = AlgMF.eigenform
```

Hecke-irreducible eigenform subspace ([`AlgMF.eigenform`](../../../math/modform/sig/ALG_MF.md#type-eigenform)).

### <a name="val-orthogonalmodularforms"></a>`OrthogonalModularForms`

```sml
val OrthogonalModularForms : {
  gram : IntMat.t,
  weight : int,
  character : (IntMat.t -> Rational.t) option,
  budget : MathBudget.t
} -> (space, space) MathError.decision
```

`OrthogonalModularForms spec` builds algebraic modular forms on the orthogonal genus of `gram`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-orthogonalmodularforms.gram"></a>`gram` | `IntMat.t` |  |
| <a name="fld-orthogonalmodularforms.weight"></a>`weight` | `int` |  |
| <a name="fld-orthogonalmodularforms.character"></a>`character` | `(IntMat.t -> Rational.t) option` |  |
| <a name="fld-orthogonalmodularforms.budget"></a>`budget` | `MathBudget.t` |  |

### <a name="val-unitarymodularforms"></a>`UnitaryModularForms`

```sml
val UnitaryModularForms : {
  hermitianGram : (Rational.t * Rational.t) vector vector,
  disc : IntInf.int,
  budget : MathBudget.t
} -> (space, space) MathError.decision
```

`UnitaryModularForms spec` builds algebraic modular forms on a definite Hermitian lattice genus.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-unitarymodularforms.hermitiangram"></a>`hermitianGram` | `(Rational.t * Rational.t) vector vector` |  |
| <a name="fld-unitarymodularforms.disc"></a>`disc` | `IntInf.int` |  |
| <a name="fld-unitarymodularforms.budget"></a>`budget` | `MathBudget.t` |  |

### <a name="val-dimension"></a>`Dimension`

```sml
val Dimension : space -> int
```

`Dimension sp` returns the `Q`\-dimension of `sp`.

### <a name="val-genussize"></a>`GenusSize`

```sml
val GenusSize : space -> int
```

`GenusSize sp` returns the number of isometry classes in the lattice genus.

### <a name="val-genusrepresentatives"></a>`GenusRepresentatives`

```sml
val GenusRepresentatives : space -> IntMat.t list
```

`GenusRepresentatives sp` returns reduced integer Gram matrices of all genus classes.

### <a name="val-automorphismorders"></a>`AutomorphismOrders`

```sml
val AutomorphismOrders : space -> IntInf.int vector
```

`AutomorphismOrders sp` returns `[|Aut(L_1)|, ..., |Aut(L_h)|]`.

### <a name="val-mass"></a>`Mass`

```sml
val Mass : space -> Rational.t
```

`Mass sp` returns the certified genus mass `sum_i 1 / |Aut(L_i)|`.

### <a name="val-peterssonweights"></a>`PeterssonWeights`

```sml
val PeterssonWeights : space -> Rational.t vector
```

`PeterssonWeights sp` returns the positive diagonal weights of the Petersson inner product.

### <a name="val-heckeoperator"></a>`HeckeOperator`

```sml
val HeckeOperator : space * IntInf.int -> RatMat.t
```

`HeckeOperator (sp, p)` computes the Kneser `p`\-neighbor Hecke matrix `T_p` on `sp`.

### <a name="val-heckeoperatork"></a>`HeckeOperatorK`

```sml
val HeckeOperatorK : space * IntInf.int * int -> RatMat.t
```

`HeckeOperatorK (sp, p, k)` computes the higher Kneser `p`\-neighbor Hecke matrix `T_{p,k}`.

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

### <a name="val-isselfadjoint"></a>`IsSelfAdjoint`

```sml
val IsSelfAdjoint : space * RatMat.t -> bool
```

`IsSelfAdjoint (sp, opMat)` checks `W * opMat = opMat^T * W` under Petersson weights.

### <a name="val-decomposition"></a>`Decomposition`

```sml
val Decomposition : space * IntInf.int list -> eigenform list
```

`Decomposition (sp, primes)` splits `CuspidalSubspace sp` into Hecke-irreducible eigenforms.

---

<sub>Generated by runedoc from lib/compat/magma/arith/magma\_higher\_lfun\_sig.sml; do not edit.</sub>
