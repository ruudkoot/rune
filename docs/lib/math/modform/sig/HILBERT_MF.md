# signature HILBERT_MF

[Modular Forms and Modular Symbols](../README.md) &rsaquo; Mathematics &rsaquo; **HILBERT_MF**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 19 of 19 entries documented |
| Tests | not listed |
| Source | [lib/math/modform/hilbert\_mf\_sig.sml](../../../../../lib/math/modform/hilbert_mf_sig.sml) |

## Synopsis

```sml
signature HILBERT_MF
structure HilbertMF :> HILBERT_MF
```

| Implementation |  | Source |
| --- | --- | --- |
| [`HilbertMF`](../str/HilbertMF.md) |  | [lib/math/modform/hilbert\_mf.sml](../../../../../lib/math/modform/hilbert_mf.sml) |

Dembele-Donnelly-Voight Hilbert modular forms over totally real number fields
via definite quaternion Eichler orders: left ideal classes, Eichler mass,
parallel and higher even-weight spaces, Hecke operators `T_p`, Atkin-Lehner
involutions `W_p`, cuspidal subspaces, and Hecke newform decomposition.

**Equivalents** Magma V2.30 H149 `HilbertCuspForms`, `QuaternionAlgebra`,
`Dimension`, `HeckeOperator`, `AtkinLehnerOperator`, `NewformDecomposition`,
`HeckeEigenvalue`, `Mass`.

## Contents

[Types](#types) &middot;
[Construction](#construction) &middot;
[Invariants and underlying quaternion data](#invariants-and-underlying-quaternion-data) &middot;
[Operators, subspaces, and newform decomposition](#operators-subspaces-and-newform-decomposition)

## Interface

<pre>
signature HILBERT_MF =
sig
  type <a href="#type-t">t</a>
  type <a href="#type-newform">newform</a> = {
    <a href="#fld-newform.dimension">dimension</a> : int,
    <a href="#fld-newform.basis">basis</a> : RatMat.t,
    <a href="#fld-newform.eigenvalue">eigenvalue</a> : Ideal.t -&gt; Rational.t option,
    <a href="#fld-newform.minpoly">minPoly</a> : Ideal.t -&gt; RatPoly.t
  }
  val <a href="#val-hilbertspace">hilbertSpace</a> : {
    <a href="#fld-hilbertspace.field">field</a> : Nf.t,
    <a href="#fld-hilbertspace.level">level</a> : Ideal.t,
    <a href="#fld-hilbertspace.weight">weight</a> : int list,
    <a href="#fld-hilbertspace.budget">budget</a> : MathBudget.t
  } -&gt; t
  val <a href="#val-field">field</a> : t -&gt; Nf.t
  val <a href="#val-level">level</a> : t -&gt; Ideal.t
  val <a href="#val-weight">weight</a> : t -&gt; int list
  val <a href="#val-dimension">dimension</a> : t -&gt; int
  val <a href="#val-cuspidaldimension">cuspidalDimension</a> : t -&gt; int
  val <a href="#val-quaternionalgebra">quaternionAlgebra</a> : t -&gt; QuatAlg.quat_nf
  val <a href="#val-order">order</a> : t -&gt; QuatAlg.order_nf
  val <a href="#val-leftidealclasscount">leftIdealClassCount</a> : t -&gt; int
  val <a href="#val-unitindices">unitIndices</a> : t -&gt; int vector
  val <a href="#val-mass">mass</a> : t -&gt; Rational.t
  val <a href="#val-heckeoperator">heckeOperator</a> : t * Ideal.t -&gt; RatMat.t
  val <a href="#val-atkinlehner">atkinLehner</a> : t * Ideal.t -&gt; RatMat.t
  val <a href="#val-eisensteinsubspace">eisensteinSubspace</a> : t -&gt; RatMat.t
  val <a href="#val-cuspidalsubspace">cuspidalSubspace</a> : t -&gt; RatMat.t
  val <a href="#val-restrictoperator">restrictOperator</a> : t * RatMat.t * RatMat.t -&gt; RatMat.t
  val <a href="#val-newformdecomposition">newformDecomposition</a> : t * Ideal.t list -&gt; newform list
end
</pre>

## Types

### <a name="type-t"></a>`t`

```sml
type t
```

Space of Hilbert modular forms `M_k(level)` over a totally real number field via a definite quaternion algebra.

### <a name="type-newform"></a>`newform`

```sml
type newform = {
  dimension : int,
  basis : RatMat.t,
  eigenvalue : Ideal.t -> Rational.t option,
  minPoly : Ideal.t -> RatPoly.t
}
```

Hecke-irreducible cuspidal newform eigenspace with exact eigenvalues and minimal polynomials.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-newform.dimension"></a>`dimension` | `int` | Dimension `[Q(f) : Q]` of the Galois-conjugate newform orbit. |
| <a name="fld-newform.basis"></a>`basis` | `RatMat.t` | Row-basis matrix spanning the eigenspace in ambient coordinates. |
| <a name="fld-newform.eigenvalue"></a>`eigenvalue` | `Ideal.t -> Rational.t option` | Returns `SOME a_p` when rational (`dimension = 1` or scalar), else `NONE`. |
| <a name="fld-newform.minpoly"></a>`minPoly` | `Ideal.t -> RatPoly.t` | Exact monic minimal polynomial of `T_p` over `Q` on the eigenspace. |

## Construction

### <a name="val-hilbertspace"></a>`hilbertSpace`

```sml
val hilbertSpace : {
  field : Nf.t,
  level : Ideal.t,
  weight : int list,
  budget : MathBudget.t
} -> t
```

`hilbertSpace {field, level, weight, budget}` constructs `M_weight(level)` over totally real `field`.

Selects a totally definite quaternion algebra over `field` (unramified at all finite primes when `[field : Q]` is even,
or ramified at a finite prime dividing `level` when `[field : Q]` is odd), builds the Eichler order, and enumerates
all left ideal classes certified by the Eichler mass formula.

Requires `field` totally real, `level` nonzero integral, and `weight` of length `[field : Q]` with even entries `>= 2`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `Budget`, or `Unsupported` on invalid inputs or resource ceilings.

**Equivalents** Magma V2.30 H149 `HilbertCuspForms`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hilbertspace.field"></a>`field` | `Nf.t` |  |
| <a name="fld-hilbertspace.level"></a>`level` | `Ideal.t` |  |
| <a name="fld-hilbertspace.weight"></a>`weight` | `int list` |  |
| <a name="fld-hilbertspace.budget"></a>`budget` | `MathBudget.t` |  |

## Invariants and underlying quaternion data

### <a name="val-field"></a>`field`

```sml
val field : t -> Nf.t
```

`field sp` returns the totally real base number field `F` of `sp`.

### <a name="val-level"></a>`level`

```sml
val level : t -> Ideal.t
```

`level sp` returns the level ideal `N` of `sp`.

### <a name="val-weight"></a>`weight`

```sml
val weight : t -> int list
```

`weight sp` returns the weight vector `[k_1, ..., k_d]` of `sp`.

### <a name="val-dimension"></a>`dimension`

```sml
val dimension : t -> int
```

`dimension sp` returns the total `Q`\-dimension of the quaternionic modular form space `sp`.

**Equivalents** Magma V2.30 H149 `Dimension`.

### <a name="val-cuspidaldimension"></a>`cuspidalDimension`

```sml
val cuspidalDimension : t -> int
```

`cuspidalDimension sp` returns the `Q`\-dimension of the cuspidal subspace `S_k(N)` of `sp`.

**Equivalents** Magma V2.30 H149 `Dimension`.

### <a name="val-quaternionalgebra"></a>`quaternionAlgebra`

```sml
val quaternionAlgebra : t -> QuatAlg.quat_nf
```

`quaternionAlgebra sp` returns the totally definite quaternion algebra `B / F` backing `sp`.

**Equivalents** Magma V2.30 H149 `QuaternionAlgebra`.

### <a name="val-order"></a>`order`

```sml
val order : t -> QuatAlg.order_nf
```

`order sp` returns the definite Eichler `O_F`\-order inside `quaternionAlgebra sp`.

### <a name="val-leftidealclasscount"></a>`leftIdealClassCount`

```sml
val leftIdealClassCount : t -> int
```

`leftIdealClassCount sp` returns the exact number `h(O)` of left `O`\-ideal classes.

### <a name="val-unitindices"></a>`unitIndices`

```sml
val unitIndices : t -> int vector
```

`unitIndices sp` returns `[w_1, ..., w_h]` where `w_i = [O_R(I_i)^* : O_F^*]`.

### <a name="val-mass"></a>`mass`

```sml
val mass : t -> Rational.t
```

`mass sp` returns the certified Eichler mass `sum_i 1 / w_i = 2^(1-d) * |zeta_F(-1)| * h_F * Phi(D) * Psi(N')`.

**Equivalents** Magma V2.30 H149 `Mass`.

## Operators, subspaces, and newform decomposition

### <a name="val-heckeoperator"></a>`heckeOperator`

```sml
val heckeOperator : t * Ideal.t -> RatMat.t
```

`heckeOperator (sp, primeIdeal)` computes the exact Hecke matrix `T_p` on `sp` for prime `primeIdeal` coprime to [`level`](#val-level).

Uses column-action convention `v |-> T_p * v` satisfying `W * T_p = T_p^T * W` under unit-weighted inner product `W = diag(1 / w_i)`
in parallel weight `[2, ..., 2]` (up to central character when `h_F > 1`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime` if `primeIdeal` is not prime, or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if it divides [`level`](#val-level).

**Equivalents** Magma V2.30 H149 `HeckeOperator`.

### <a name="val-atkinlehner"></a>`atkinLehner`

```sml
val atkinLehner : t * Ideal.t -> RatMat.t
```

`atkinLehner (sp, primeIdeal)` computes the exact Atkin-Lehner involution `W_p` on `sp` for prime `primeIdeal | level`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime` if `primeIdeal` is not prime, or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if it does not divide [`level`](#val-level).

**Equivalents** Magma V2.30 H149 `AtkinLehnerOperator`.

### <a name="val-eisensteinsubspace"></a>`eisensteinSubspace`

```sml
val eisensteinSubspace : t -> RatMat.t
```

`eisensteinSubspace sp` returns a row-basis matrix spanning the Eisenstein subspace of `sp`.

### <a name="val-cuspidalsubspace"></a>`cuspidalSubspace`

```sml
val cuspidalSubspace : t -> RatMat.t
```

`cuspidalSubspace sp` returns a row-basis matrix spanning the cuspidal subspace orthogonal to Eisenstein forms.

### <a name="val-restrictoperator"></a>`restrictOperator`

```sml
val restrictOperator : t * RatMat.t * RatMat.t -> RatMat.t
```

`restrictOperator (sp, basisMat, opMat)` restricts column-acting operator `opMat` to the invariant subspace spanned by rows of `basisMat`.

Solves `opMat * basisMat^T = basisMat^T * res` so `res` acts on subspace coordinates in column-action convention.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if dimensions disagree or the subspace is not invariant.

### <a name="val-newformdecomposition"></a>`newformDecomposition`

```sml
val newformDecomposition : t * Ideal.t list -> newform list
```

`newformDecomposition (sp, primes)` splits `cuspidalSubspace sp` into Hecke-irreducible newform eigenspaces using `primes`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime` or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if any ideal in `primes` is not a good prime ideal.

**Equivalents** Magma V2.30 H149 `NewformDecomposition`.

---

<sub>Generated by runedoc from lib/math/modform/hilbert\_mf\_sig.sml; do not edit.</sub>
