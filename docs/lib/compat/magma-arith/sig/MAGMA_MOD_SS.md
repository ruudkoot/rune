# signature MAGMA_MOD_SS

[Magma V2.30 Arithmetic Geometry, Quaternion Orders, and Modular Forms Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_MOD_SS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 25 of 25 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/arith/magma\_modform\_sig.sml](../../../../../lib/compat/magma/arith/magma_modform_sig.sml) |

## Synopsis

```sml
signature MAGMA_MOD_SS
structure MagmaModSS :> MAGMA_MOD_SS where type mod_ss = ModSS.t and type subspace = ModSS.subspace
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaModSS`](../str/MagmaModSS.md) | Magma V2.30 typed Supersingular Divisors on Modular Curves compatibility facade (`H147`). | [lib/compat/magma/arith/magma\_modform.sml](../../../../../lib/compat/magma/arith/magma_modform.sml) |

Magma V2.30 Supersingular Divisors on Modular Curves compatibility facade (`H147`).

**Equivalents** Magma V2.30 `H147` ([`SupersingularModule`](#val-supersingularmodule), [`Prime`](#val-prime), [`Level`](#val-level),
[`Dimension`](#val-dimension), [`Basis`](#val-basis), [`MonodromyWeights`](#val-monodromyweights), [`MonodromyPairing`](#val-monodromypairing),
[`HeckeOperator`](#val-heckeoperator), [`CuspidalSubspace`](#val-cuspidalsubspace), [`EisensteinSubspace`](#val-eisensteinsubspace),
[`Decomposition`](#val-decomposition), [`ComponentGroup`](#val-componentgroup)).

## Interface

<pre>
signature MAGMA_MOD_SS =
sig
  type <a href="#type-mod_ss">mod_ss</a>
  type <a href="#type-subspace">subspace</a>
  type <a href="#type-ss_point">ss_point</a> = ModSS.ss_point
  type <a href="#type-component_group_data">component_group_data</a> = ModSS.component_group_data
  val <a href="#val-hassepolynomial">HassePolynomial</a> : IntInf.int -&gt; IntPoly.t
  val <a href="#val-supersingularmodule">SupersingularModule</a> : IntInf.int -&gt; mod_ss
  val <a href="#val-supersingularmodulewithlevel">SupersingularModuleWithLevel</a> : {<a href="#fld-supersingularmodulewithlevel.prime">prime</a> : IntInf.int, <a href="#fld-supersingularmodulewithlevel.auxlevel">auxLevel</a> : int} -&gt; mod_ss
  val <a href="#val-prime">Prime</a> : mod_ss -&gt; IntInf.int
  val <a href="#val-level">Level</a> : mod_ss -&gt; int
  val <a href="#val-basefield">BaseField</a> : mod_ss -&gt; FiniteField.field
  val <a href="#val-dimension">Dimension</a> : mod_ss -&gt; int
  val <a href="#val-basis">Basis</a> : mod_ss -&gt; ss_point vector
  val <a href="#val-supersingularjinvariants">SupersingularjInvariants</a> : mod_ss -&gt; FiniteField.elt list
  val <a href="#val-monodromyweights">MonodromyWeights</a> : mod_ss -&gt; int vector
  val <a href="#val-eichlerdeuringmass">EichlerDeuringMass</a> : mod_ss -&gt; Rational.t
  val <a href="#val-monodromypairing">MonodromyPairing</a> : mod_ss -&gt; IntMat.t
  val <a href="#val-heckeoperator">HeckeOperator</a> : mod_ss * int -&gt; IntMat.t
  val <a href="#val-frobeniusoperator">FrobeniusOperator</a> : mod_ss -&gt; IntMat.t
  val <a href="#val-eisensteinsubspace">EisensteinSubspace</a> : mod_ss -&gt; subspace
  val <a href="#val-cuspidalsubspace">CuspidalSubspace</a> : mod_ss -&gt; subspace
  val <a href="#val-subspacedimension">SubspaceDimension</a> : subspace -&gt; int
  val <a href="#val-subspacebasis">SubspaceBasis</a> : subspace -&gt; RatMat.t
  val <a href="#val-restrictheckeoperator">RestrictHeckeOperator</a> : mod_ss * subspace * int -&gt; RatMat.t
  val <a href="#val-decomposition">Decomposition</a> : mod_ss * subspace option -&gt; subspace list
  val <a href="#val-componentgroup">ComponentGroup</a> : mod_ss * subspace option -&gt; component_group_data
end
</pre>

### <a name="type-mod_ss"></a>`mod_ss`

```sml
type mod_ss
```

Mestre-Oesterle supersingular divisor module ([`ModSS.t`](../../../math/modform/sig/MOD_SS.md#type-t), refined via `where type`).

### <a name="type-subspace"></a>`subspace`

```sml
type subspace
```

Hecke-invariant subspace ([`ModSS.subspace`](../../../math/modform/sig/MOD_SS.md#type-subspace), refined via `where type`).

### <a name="type-ss_point"></a>`ss_point`

```sml
type ss_point = ModSS.ss_point
```

Supersingular basis point ([`ModSS.ss_point`](../../../math/modform/sig/MOD_SS.md#type-ss_point)).

### <a name="type-component_group_data"></a>`component_group_data`

```sml
type component_group_data = ModSS.component_group_data
```

Geometric and `F_p`\-rational Neron component group data ([`ModSS.component_group_data`](../../../math/modform/sig/MOD_SS.md#type-component_group_data)).

### <a name="val-hassepolynomial"></a>`HassePolynomial`

```sml
val HassePolynomial : IntInf.int -> IntPoly.t
```

`HassePolynomial p` returns the Hasse invariant polynomial `H_p(x)` in `F_p[x]`.

### <a name="val-supersingularmodule"></a>`SupersingularModule`

```sml
val SupersingularModule : IntInf.int -> mod_ss
```

`SupersingularModule p` builds the level-1 supersingular module over `F_{p^2}`.

### <a name="val-supersingularmodulewithlevel"></a>`SupersingularModuleWithLevel`

```sml
val SupersingularModuleWithLevel : {prime : IntInf.int, auxLevel : int} -> mod_ss
```

`SupersingularModuleWithLevel spec` builds `M_ss(prime, auxLevel)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-supersingularmodulewithlevel.prime"></a>`prime` | `IntInf.int` |  |
| <a name="fld-supersingularmodulewithlevel.auxlevel"></a>`auxLevel` | `int` |  |

### <a name="val-prime"></a>`Prime`

```sml
val Prime : mod_ss -> IntInf.int
```

`Prime ms` returns the characteristic prime `p`.

### <a name="val-level"></a>`Level`

```sml
val Level : mod_ss -> int
```

`Level ms` returns the auxiliary level `N` coprime to `p`.

### <a name="val-basefield"></a>`BaseField`

```sml
val BaseField : mod_ss -> FiniteField.field
```

`BaseField ms` returns the finite field `F_{p^2}` of `ms`.

### <a name="val-dimension"></a>`Dimension`

```sml
val Dimension : mod_ss -> int
```

`Dimension ms` returns the rank of `ms`.

### <a name="val-basis"></a>`Basis`

```sml
val Basis : mod_ss -> ss_point vector
```

`Basis ms` returns the ordered vector of supersingular basis points.

### <a name="val-supersingularjinvariants"></a>`SupersingularjInvariants`

```sml
val SupersingularjInvariants : mod_ss -> FiniteField.elt list
```

`SupersingularjInvariants ms` returns all supersingular `j`\-invariants in `F_{p^2}`.

### <a name="val-monodromyweights"></a>`MonodromyWeights`

```sml
val MonodromyWeights : mod_ss -> int vector
```

`MonodromyWeights ms` returns `[w_1, ..., w_h]` with `w_i = |Aut(E_i)| / 2`.

### <a name="val-eichlerdeuringmass"></a>`EichlerDeuringMass`

```sml
val EichlerDeuringMass : mod_ss -> Rational.t
```

`EichlerDeuringMass ms` returns `sum_i 1 / |Aut(E_i)|`.

### <a name="val-monodromypairing"></a>`MonodromyPairing`

```sml
val MonodromyPairing : mod_ss -> IntMat.t
```

`MonodromyPairing ms` returns `diag(w_1, ..., w_h)`.

### <a name="val-heckeoperator"></a>`HeckeOperator`

```sml
val HeckeOperator : mod_ss * int -> IntMat.t
```

`HeckeOperator (ms, m)` computes the exact integer Hecke matrix `T_m` on `ms`.

### <a name="val-frobeniusoperator"></a>`FrobeniusOperator`

```sml
val FrobeniusOperator : mod_ss -> IntMat.t
```

`FrobeniusOperator ms` returns the Frobenius operator `F_p = T_p`.

### <a name="val-eisensteinsubspace"></a>`EisensteinSubspace`

```sml
val EisensteinSubspace : mod_ss -> subspace
```

`EisensteinSubspace ms` returns the 1-dimensional Eisenstein subspace.

### <a name="val-cuspidalsubspace"></a>`CuspidalSubspace`

```sml
val CuspidalSubspace : mod_ss -> subspace
```

`CuspidalSubspace ms` returns the degree-0 cuspidal subspace `Div^0`.

### <a name="val-subspacedimension"></a>`SubspaceDimension`

```sml
val SubspaceDimension : subspace -> int
```

`SubspaceDimension sub` returns the `Q`\-dimension of `sub`.

### <a name="val-subspacebasis"></a>`SubspaceBasis`

```sml
val SubspaceBasis : subspace -> RatMat.t
```

`SubspaceBasis sub` returns the row-basis matrix of `sub`.

### <a name="val-restrictheckeoperator"></a>`RestrictHeckeOperator`

```sml
val RestrictHeckeOperator : mod_ss * subspace * int -> RatMat.t
```

`RestrictHeckeOperator (ms, sub, m)` restricts `T_m` to invariant subspace `sub`.

### <a name="val-decomposition"></a>`Decomposition`

```sml
val Decomposition : mod_ss * subspace option -> subspace list
```

`Decomposition (ms, subOpt)` splits `ms` (or `subOpt`) into Hecke-irreducible eigenspaces.

### <a name="val-componentgroup"></a>`ComponentGroup`

```sml
val ComponentGroup : mod_ss * subspace option -> component_group_data
```

`ComponentGroup (ms, subOpt)` computes the Neron component group and Tamagawa number at `p`.

---

<sub>Generated by runedoc from lib/compat/magma/arith/magma\_modform\_sig.sml; do not edit.</sub>
