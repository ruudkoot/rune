# signature MOD_SS

[Modular Forms and Modular Symbols](../README.md) &rsaquo; Mathematics &rsaquo; **MOD_SS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 25 of 25 entries documented |
| Tests | not listed |
| Source | [lib/math/modform/mod\_ss\_sig.sml](../../../../../lib/math/modform/mod_ss_sig.sml) |

## Synopsis

```sml
signature MOD_SS
structure ModSS :> MOD_SS
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ModSS`](../str/ModSS.md) |  | [lib/math/modform/mod\_ss.sml](../../../../../lib/math/modform/mod_ss.sml) |

Mestre-Oesterle supersingular modules over `F_{p^2}`: Hasse invariant
polynomial, all supersingular `j`\-invariants, Eichler-Deuring mass,
monodromy pairing, Hecke operators via modular polynomials, and component
groups.

**Equivalents** Magma V2.30 H147 `SupersingularModule`, [`Prime`](../../nt/str/Prime.md), `Level`,
`Dimension`, `Basis`, `MonodromyWeights`, `MonodromyPairing`,
`HeckeOperator`, `CuspidalSubspace`, `EisensteinSubspace`,
`Decomposition`, `ComponentGroup`.

## Contents

[Types](#types) &middot;
[Constructors and Hasse invariant](#constructors-and-hasse-invariant) &middot;
[Supersingular invariants and monodromy pairing](#supersingular-invariants-and-monodromy-pairing) &middot;
[Hecke operators, Frobenius, subspaces, and component groups](#hecke-operators-frobenius-subspaces-and-component-groups)

## Interface

<pre>
signature MOD_SS =
sig
  type <a href="#type-t">t</a>
  type <a href="#type-subspace">subspace</a>
  type <a href="#type-ss_point">ss_point</a> = {
    <a href="#fld-ss_point.jinv">jInv</a> : FiniteField.elt option,
    <a href="#fld-ss_point.autorder">autOrder</a> : int,
    <a href="#fld-ss_point.weight">weight</a> : int
  }
  type <a href="#type-component_group_data">component_group_data</a> = {
    <a href="#fld-component_group_data.geomgroup">geomGroup</a> : AbelianGroup.t,
    <a href="#fld-component_group_data.ratgroup">ratGroup</a> : AbelianGroup.t,
    <a href="#fld-component_group_data.tamagawa">tamagawa</a> : IntInf.int
  }
  val <a href="#val-hassepoly">hassePoly</a> : IntInf.int -&gt; IntPoly.t
  val <a href="#val-init">init</a> : IntInf.int -&gt; t
  val <a href="#val-initwithlevel">initWithLevel</a> : {<a href="#fld-initwithlevel.prime">prime</a> : IntInf.int, <a href="#fld-initwithlevel.auxlevel">auxLevel</a> : int} -&gt; t
  val <a href="#val-prime">prime</a> : t -&gt; IntInf.int
  val <a href="#val-auxlevel">auxLevel</a> : t -&gt; int
  val <a href="#val-field">field</a> : t -&gt; FiniteField.field
  val <a href="#val-rank">rank</a> : t -&gt; int
  val <a href="#val-points">points</a> : t -&gt; ss_point vector
  val <a href="#val-jinvariants">jInvariants</a> : t -&gt; FiniteField.elt list
  val <a href="#val-monodromyweights">monodromyWeights</a> : t -&gt; int vector
  val <a href="#val-eichlerdeuringmass">eichlerDeuringMass</a> : t -&gt; Rational.t
  val <a href="#val-monodromypairing">monodromyPairing</a> : t -&gt; IntMat.t
  val <a href="#val-heckeoperator">heckeOperator</a> : t * int -&gt; IntMat.t
  val <a href="#val-frobeniusoperator">frobeniusOperator</a> : t -&gt; IntMat.t
  val <a href="#val-eisensteinsubspace">eisensteinSubspace</a> : t -&gt; subspace
  val <a href="#val-cuspidalsubspace">cuspidalSubspace</a> : t -&gt; subspace
  val <a href="#val-subspacedim">subspaceDim</a> : subspace -&gt; int
  val <a href="#val-subspacebasis">subspaceBasis</a> : subspace -&gt; RatMat.t
  val <a href="#val-restricthecke">restrictHecke</a> : t * subspace * int -&gt; RatMat.t
  val <a href="#val-decompose">decompose</a> : t * subspace option -&gt; subspace list
  val <a href="#val-componentgroup">componentGroup</a> : t * subspace option -&gt; component_group_data
end
</pre>

## Types

### <a name="type-t"></a>`t`

```sml
type t
```

Mestre-Oesterle supersingular divisor module `M_ss(p, N)` at prime `p` and auxiliary level `N` coprime to `p`.

### <a name="type-subspace"></a>`subspace`

```sml
type subspace
```

Hecke-invariant subspace of a supersingular module represented by a row-basis matrix over `Q`.

### <a name="type-ss_point"></a>`ss_point`

```sml
type ss_point = {
  jInv : FiniteField.elt option,
  autOrder : int,
  weight : int
}
```

Supersingular curve (or enhanced `(E, C)` pair) basis element with its automorphism order and monodromy weight.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ss_point.jinv"></a>`jInv` | `FiniteField.elt option` | Supersingular `j`\-invariant in `F_{p^2}` (always `SOME j` when `auxLevel = 1`). |
| <a name="fld-ss_point.autorder"></a>`autOrder` | `int` | Exact cardinality `\|Aut(E)\|` (or `\|Aut(E, C)\|`). |
| <a name="fld-ss_point.weight"></a>`weight` | `int` | Monodromy weight `w = autOrder div 2`. |

### <a name="type-component_group_data"></a>`component_group_data`

```sml
type component_group_data = {
  geomGroup : AbelianGroup.t,
  ratGroup : AbelianGroup.t,
  tamagawa : IntInf.int
}
```

Exact geometric and `F_p`\-rational Neron component group data from the monodromy pairing.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-component_group_data.geomgroup"></a>`geomGroup` | `AbelianGroup.t` | Geometric component group `Phi_p(F_p_bar)`. |
| <a name="fld-component_group_data.ratgroup"></a>`ratGroup` | `AbelianGroup.t` | `F_p`\-rational component group `Phi_p(F_p) = Phi_p(F_p_bar)^{Frob_p = 1}`. |
| <a name="fld-component_group_data.tamagawa"></a>`tamagawa` | `IntInf.int` | Local Tamagawa number `c_p = \|Phi_p(F_p)\|`. |

## Constructors and Hasse invariant

### <a name="val-hassepoly"></a>`hassePoly`

```sml
val hassePoly : IntInf.int -> IntPoly.t
```

`hassePoly p` returns the Hasse invariant polynomial `H_p(x) = sum binom((p-1)/2, k)^2 x^k` in `F_p[x]`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime` if `p` is not prime or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `p = 2`.

### <a name="val-init"></a>`init`

```sml
val init : IntInf.int -> t
```

`init p` builds the level-1 Mestre-Oesterle supersingular module at prime `p` directly over `F_{p^2}`.

Computes all supersingular `j`\-invariants from `hassePoly p` (and `j = 0` for `p = 2, 3`) and verifies the Eichler-Deuring mass `(p-1)/24`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime` if `p` is not prime.

**Equivalents** Magma V2.30 H147 `SupersingularModule`.

### <a name="val-initwithlevel"></a>`initWithLevel`

```sml
val initWithLevel : {prime : IntInf.int, auxLevel : int} -> t
```

`initWithLevel {prime, auxLevel}` builds the supersingular module `M_ss(prime, auxLevel)` with `gcd(prime, auxLevel) = 1`.

Uses pure `F_{p^2}` Hasse/modular-polynomial arithmetic when `auxLevel = 1` and Deuring Eichler orders when `auxLevel > 1`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime` if `prime` is not prime or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `auxLevel < 1` or `prime | auxLevel`.

**Equivalents** Magma V2.30 H147 `SupersingularModule`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-initwithlevel.prime"></a>`prime` | `IntInf.int` |  |
| <a name="fld-initwithlevel.auxlevel"></a>`auxLevel` | `int` |  |

## Supersingular invariants and monodromy pairing

### <a name="val-prime"></a>`prime`

```sml
val prime : t -> IntInf.int
```

`prime ms` returns the characteristic prime `p`.

**Equivalents** Magma V2.30 H147 [`Prime`](../../nt/str/Prime.md).

### <a name="val-auxlevel"></a>`auxLevel`

```sml
val auxLevel : t -> int
```

`auxLevel ms` returns the auxiliary level `N` coprime to `p`.

**Equivalents** Magma V2.30 H147 `Level`.

### <a name="val-field"></a>`field`

```sml
val field : t -> FiniteField.field
```

`field ms` returns the finite field `F_{p^2}` containing all supersingular `j`\-invariants.

### <a name="val-rank"></a>`rank`

```sml
val rank : t -> int
```

`rank ms` returns the rank (number of supersingular basis points) of `ms`.

**Equivalents** Magma V2.30 H147 `Dimension`.

### <a name="val-points"></a>`points`

```sml
val points : t -> ss_point vector
```

`points ms` returns the ordered vector of supersingular basis points with automorphism orders and weights.

**Equivalents** Magma V2.30 H147 `Basis`.

### <a name="val-jinvariants"></a>`jInvariants`

```sml
val jInvariants : t -> FiniteField.elt list
```

`jInvariants ms` returns all supersingular `j`\-invariants in `F_{p^2}` (requires `auxLevel ms = 1`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `auxLevel ms <> 1`.

### <a name="val-monodromyweights"></a>`monodromyWeights`

```sml
val monodromyWeights : t -> int vector
```

`monodromyWeights ms` returns `[w_1, ..., w_h]` with `w_i = |Aut(E_i)| / 2`.

**Equivalents** Magma V2.30 H147 `MonodromyWeights`.

### <a name="val-eichlerdeuringmass"></a>`eichlerDeuringMass`

```sml
val eichlerDeuringMass : t -> Rational.t
```

`eichlerDeuringMass ms` returns `sum_i 1 / |Aut(E_i)| = ((p - 1) / 24) * Psi(N)`.

### <a name="val-monodromypairing"></a>`monodromyPairing`

```sml
val monodromyPairing : t -> IntMat.t
```

`monodromyPairing ms` returns the diagonal monodromy pairing matrix `diag(w_1, ..., w_h)`.

**Equivalents** Magma V2.30 H147 `MonodromyPairing`.

## Hecke operators, Frobenius, subspaces, and component groups

### <a name="val-heckeoperator"></a>`heckeOperator`

```sml
val heckeOperator : t * int -> IntMat.t
```

`heckeOperator (ms, m)` computes the exact integer Hecke operator matrix `T_m` (`m >= 1`) on `ms`.

For prime `ell <> p` at `auxLevel = 1`, computes exact root multiplicities of `Phi_ell(j_i, Y) = 0` in `F_{p^2}`.
For `ell = p`, returns the Frobenius operator `j |-> j^p`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `m < 1`.

**Equivalents** Magma V2.30 H147 `HeckeOperator`.

### <a name="val-frobeniusoperator"></a>`frobeniusOperator`

```sml
val frobeniusOperator : t -> IntMat.t
```

`frobeniusOperator ms` returns the Frobenius operator `F_p = T_p` (`j |-> j^p` at `auxLevel = 1`).

### <a name="val-eisensteinsubspace"></a>`eisensteinSubspace`

```sml
val eisensteinSubspace : t -> subspace
```

`eisensteinSubspace ms` returns the 1-dimensional Eisenstein line spanned by `(1/w_1, ..., 1/w_h)`.

**Equivalents** Magma V2.30 H147 `EisensteinSubspace`.

### <a name="val-cuspidalsubspace"></a>`cuspidalSubspace`

```sml
val cuspidalSubspace : t -> subspace
```

`cuspidalSubspace ms` returns the degree-0 cuspidal subspace `Div^0` of rank `rank ms - 1`.

**Equivalents** Magma V2.30 H147 `CuspidalSubspace`.

### <a name="val-subspacedim"></a>`subspaceDim`

```sml
val subspaceDim : subspace -> int
```

`subspaceDim sub` returns the `Q`\-dimension of `sub`.

### <a name="val-subspacebasis"></a>`subspaceBasis`

```sml
val subspaceBasis : subspace -> RatMat.t
```

`subspaceBasis sub` returns the row-basis matrix of `sub` inside `ms`.

### <a name="val-restricthecke"></a>`restrictHecke`

```sml
val restrictHecke : t * subspace * int -> RatMat.t
```

`restrictHecke (ms, sub, m)` restricts Hecke operator `T_m` to Hecke-invariant subspace `sub`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `DimensionMismatch` if `m < 1` or `sub` is not invariant.

### <a name="val-decompose"></a>`decompose`

```sml
val decompose : t * subspace option -> subspace list
```

`decompose (ms, subOpt)` splits `ms` (or `subOpt`) into Hecke-irreducible eigenspaces.

**Equivalents** Magma V2.30 H147 `Decomposition`.

### <a name="val-componentgroup"></a>`componentGroup`

```sml
val componentGroup : t * subspace option -> component_group_data
```

`componentGroup (ms, subOpt)` computes the Conrad-Stein Neron component group at `p` of `J_0(pN)` or optimal quotient `subOpt`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `subOpt` is not contained in `cuspidalSubspace ms`.

**Equivalents** Magma V2.30 H147 `ComponentGroup`.

---

<sub>Generated by runedoc from lib/math/modform/mod\_ss\_sig.sml; do not edit.</sub>
