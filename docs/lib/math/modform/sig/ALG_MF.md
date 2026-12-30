# signature ALG_MF

[Modular Forms and Modular Symbols](../README.md) &rsaquo; Mathematics &rsaquo; **ALG_MF**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 16 of 16 entries documented |
| Tests | not listed |
| Source | [lib/math/modform/alg\_mf\_sig.sml](../../../../../lib/math/modform/alg_mf_sig.sml) |

## Synopsis

```sml
signature ALG_MF
structure AlgMF :> ALG_MF
```

| Implementation |  | Source |
| --- | --- | --- |
| [`AlgMF`](../str/AlgMF.md) |  | [lib/math/modform/alg\_mf.sml](../../../../../lib/math/modform/alg_mf.sml) |

Assaf-Greenberg-Hein-Voight algebraic modular forms on definite orthogonal
and unitary groups via [`LatticeExt`](../../linalg/str/LatticeExt.md) genus certification and Kneser
`p`\-neighbor Hecke operators `T_p` and `T_{p,k}`, Petersson inner products,
cuspidal subspaces, and eigenform decomposition.

**Equivalents** Magma V2.30 H151 `OrthogonalModularForms`,
`UnitaryModularForms`, `Dimension`, `GenusRepresentatives`, `Mass`,
`HeckeOperator`, `CuspidalSubspace`, `Decomposition`.

## Contents

[Types](#types) &middot;
[Constructors](#constructors) &middot;
[Genus invariants and Petersson inner product](#genus-invariants-and-petersson-inner-product) &middot;
[Hecke operators, self-adjointness, subspaces, and eigenforms](#hecke-operators-self-adjointness-subspaces-and-eigenforms)

## Interface

<pre>
signature ALG_MF =
sig
  type <a href="#type-t">t</a>
  type <a href="#type-eigenform">eigenform</a> = {
    <a href="#fld-eigenform.dimension">dimension</a> : int,
    <a href="#fld-eigenform.basis">basis</a> : RatMat.t,
    <a href="#fld-eigenform.eigenvalue">eigenvalue</a> : IntInf.int -&gt; Rational.t option,
    <a href="#fld-eigenform.minpoly">minPoly</a> : IntInf.int -&gt; RatPoly.t
  }
  val <a href="#val-orthogonalspace">orthogonalSpace</a> : {
    <a href="#fld-orthogonalspace.gram">gram</a> : IntMat.t,
    <a href="#fld-orthogonalspace.weight">weight</a> : int,
    <a href="#fld-orthogonalspace.character">character</a> : (IntMat.t -&gt; Rational.t) option,
    <a href="#fld-orthogonalspace.budget">budget</a> : MathBudget.t
  } -&gt; (t, t) MathError.decision
  val <a href="#val-unitaryspace">unitarySpace</a> : {
    <a href="#fld-unitaryspace.hermitiangram">hermitianGram</a> : (Rational.t * Rational.t) vector vector,
    <a href="#fld-unitaryspace.disc">disc</a> : IntInf.int,
    <a href="#fld-unitaryspace.budget">budget</a> : MathBudget.t
  } -&gt; (t, t) MathError.decision
  val <a href="#val-dimension">dimension</a> : t -&gt; int
  val <a href="#val-genussize">genusSize</a> : t -&gt; int
  val <a href="#val-genusrepresentatives">genusRepresentatives</a> : t -&gt; IntMat.t list
  val <a href="#val-automorphismorders">automorphismOrders</a> : t -&gt; IntInf.int vector
  val <a href="#val-mass">mass</a> : t -&gt; Rational.t
  val <a href="#val-peterssonweights">peterssonWeights</a> : t -&gt; Rational.t vector
  val <a href="#val-heckeoperator">heckeOperator</a> : t * IntInf.int -&gt; RatMat.t
  val <a href="#val-heckeoperatork">heckeOperatorK</a> : t * IntInf.int * int -&gt; RatMat.t
  val <a href="#val-eisensteinsubspace">eisensteinSubspace</a> : t -&gt; RatMat.t
  val <a href="#val-cuspidalsubspace">cuspidalSubspace</a> : t -&gt; RatMat.t
  val <a href="#val-isselfadjoint">isSelfAdjoint</a> : t * RatMat.t -&gt; bool
  val <a href="#val-eigenformdecomposition">eigenformDecomposition</a> : t * IntInf.int list -&gt; eigenform list
end
</pre>

## Types

### <a name="type-t"></a>`t`

```sml
type t
```

Space of algebraic modular forms on a definite orthogonal or unitary lattice genus.

### <a name="type-eigenform"></a>`eigenform`

```sml
type eigenform = {
  dimension : int,
  basis : RatMat.t,
  eigenvalue : IntInf.int -> Rational.t option,
  minPoly : IntInf.int -> RatPoly.t
}
```

Hecke-irreducible eigenform subspace with exact rational eigenvalues and minimal polynomials.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-eigenform.dimension"></a>`dimension` | `int` | Dimension `[Q(f) : Q]` of the eigenform orbit. |
| <a name="fld-eigenform.basis"></a>`basis` | `RatMat.t` | Row-basis matrix spanning the eigenform subspace. |
| <a name="fld-eigenform.eigenvalue"></a>`eigenvalue` | `IntInf.int -> Rational.t option` | Returns `SOME lambda_p` when rational (`dimension = 1` or scalar), else `NONE`. |
| <a name="fld-eigenform.minpoly"></a>`minPoly` | `IntInf.int -> RatPoly.t` | Exact monic minimal polynomial of `T_p` over `Q` on this subspace. |

## Constructors

### <a name="val-orthogonalspace"></a>`orthogonalSpace`

```sml
val orthogonalSpace : {
  gram : IntMat.t,
  weight : int,
  character : (IntMat.t -> Rational.t) option,
  budget : MathBudget.t
} -> (t, t) MathError.decision
```

`orthogonalSpace {gram, weight, character, budget}` builds algebraic modular forms on the orthogonal genus of `gram`.

Certifies the genus via [`LatticeExt.genusRepresentatives`](../../linalg/sig/LATTICE_EXT.md#val-genusrepresentatives) and Smith-Minkowski-Siegel mass. Supports trivial weight `0`
and harmonic polynomial weights `weight > 0`, with optional group character twist `character` on lattice automorphisms.
Returns `MathError.Decided sp` once mass-certified, or [`MathError.Undetermined`](../../algebra/sig/MATH_ERROR.md#con-undetermined) with partial witness if `budget` stops first.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `gram` is not positive definite or `weight < 0`.

**Equivalents** Magma V2.30 H151 `OrthogonalModularForms`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-orthogonalspace.gram"></a>`gram` | `IntMat.t` |  |
| <a name="fld-orthogonalspace.weight"></a>`weight` | `int` |  |
| <a name="fld-orthogonalspace.character"></a>`character` | `(IntMat.t -> Rational.t) option` |  |
| <a name="fld-orthogonalspace.budget"></a>`budget` | `MathBudget.t` |  |

### <a name="val-unitaryspace"></a>`unitarySpace`

```sml
val unitarySpace : {
  hermitianGram : (Rational.t * Rational.t) vector vector,
  disc : IntInf.int,
  budget : MathBudget.t
} -> (t, t) MathError.decision
```

`unitarySpace {hermitianGram, disc, budget}` builds algebraic modular forms on a definite Hermitian lattice over `Q(sqrt(disc))`.

Entries `(a, b)` of `hermitianGram` represent `a + b * w` in the canonical integral basis `O_K = Z[w]` of `QuadField.poly disc`
(`disc < 0` fundamental). Certifies unitary genus via unitary `p`\-neighbors and returns [`MathError.Undetermined`](../../algebra/sig/MATH_ERROR.md#con-undetermined) if `budget` stops first.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `disc` is invalid or `hermitianGram` is not positive-definite Hermitian.

**Equivalents** Magma V2.30 H151 `UnitaryModularForms`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-unitaryspace.hermitiangram"></a>`hermitianGram` | `(Rational.t * Rational.t) vector vector` |  |
| <a name="fld-unitaryspace.disc"></a>`disc` | `IntInf.int` |  |
| <a name="fld-unitaryspace.budget"></a>`budget` | `MathBudget.t` |  |

## Genus invariants and Petersson inner product

### <a name="val-dimension"></a>`dimension`

```sml
val dimension : t -> int
```

`dimension sp` returns the exact `Q`\-dimension of algebraic modular form space `sp`.

**Equivalents** Magma V2.30 H151 `Dimension`.

### <a name="val-genussize"></a>`genusSize`

```sml
val genusSize : t -> int
```

`genusSize sp` returns the number of isometry classes in the underlying lattice genus.

### <a name="val-genusrepresentatives"></a>`genusRepresentatives`

```sml
val genusRepresentatives : t -> IntMat.t list
```

`genusRepresentatives sp` returns the reduced integer Gram matrices of all genus class representatives.

**Equivalents** Magma V2.30 H151 `GenusRepresentatives`.

### <a name="val-automorphismorders"></a>`automorphismOrders`

```sml
val automorphismOrders : t -> IntInf.int vector
```

`automorphismOrders sp` returns `[|Aut(L_1)|, ..., |Aut(L_h)|]` across the genus representatives.

### <a name="val-mass"></a>`mass`

```sml
val mass : t -> Rational.t
```

`mass sp` returns the certified genus mass `sum_i 1 / |Aut(L_i)|`.

**Equivalents** Magma V2.30 H151 `Mass`.

### <a name="val-peterssonweights"></a>`peterssonWeights`

```sml
val peterssonWeights : t -> Rational.t vector
```

`peterssonWeights sp` returns the positive diagonal weights `W = diag(w_1, ..., w_d)` of the Petersson inner product.

For trivial weight `0`, `w_i = 1 / |Aut(L_i)|`.

## Hecke operators, self-adjointness, subspaces, and eigenforms

### <a name="val-heckeoperator"></a>`heckeOperator`

```sml
val heckeOperator : t * IntInf.int -> RatMat.t
```

`heckeOperator (sp, p)` computes the exact Kneser `p`\-neighbor Hecke adjacency matrix `T_p` on `sp`.

Uses column-action convention `v |-> T_p * v` satisfying `W * T_p = T_p^T * W` for `W = diag(peterssonWeights sp)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime`, [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), or `Budget` on invalid or bad prime `p` or oversized projective space.

**Equivalents** Magma V2.30 H151 `HeckeOperator`.

### <a name="val-heckeoperatork"></a>`heckeOperatorK`

```sml
val heckeOperatorK : t * IntInf.int * int -> RatMat.t
```

`heckeOperatorK (sp, p, k)` computes the higher Kneser `p`\-neighbor Hecke matrix `T_{p,k}` over `k`\-dimensional isotropic subspaces.

Supported on orthogonal spaces for `1 <= k <= rank div 2` at good primes `p`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime`, [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `Budget`, or `Unsupported` on invalid inputs.

**Equivalents** Magma V2.30 H151 `HeckeOperator`.

### <a name="val-eisensteinsubspace"></a>`eisensteinSubspace`

```sml
val eisensteinSubspace : t -> RatMat.t
```

`eisensteinSubspace sp` returns a row-basis matrix spanning the Eisenstein subspace (constant forms for trivial weight/character).

### <a name="val-cuspidalsubspace"></a>`cuspidalSubspace`

```sml
val cuspidalSubspace : t -> RatMat.t
```

`cuspidalSubspace sp` returns a row-basis matrix spanning the Petersson orthogonal complement of `eisensteinSubspace sp`.

**Equivalents** Magma V2.30 H151 `CuspidalSubspace`.

### <a name="val-isselfadjoint"></a>`isSelfAdjoint`

```sml
val isSelfAdjoint : t * RatMat.t -> bool
```

`isSelfAdjoint (sp, opMat)` verifies `W * opMat = opMat^T * W` for `W = diag(peterssonWeights sp)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if `opMat` is not `dimension sp`\-by-`dimension sp`.

### <a name="val-eigenformdecomposition"></a>`eigenformDecomposition`

```sml
val eigenformDecomposition : t * IntInf.int list -> eigenform list
```

`eigenformDecomposition (sp, primes)` decomposes `cuspidalSubspace sp` into Hecke-irreducible eigenforms using `primes`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime`, [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), or `Budget` if any prime in `primes` is invalid.

**Equivalents** Magma V2.30 H151 `Decomposition`.

---

<sub>Generated by runedoc from lib/math/modform/alg\_mf\_sig.sml; do not edit.</sub>
