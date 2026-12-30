# signature MAGMA_CODE_ADD

[Magma V2.30 Discrete Mathematics, Linear Algebra, Lattices, Combinatorics, Coding Theory, and Optimization Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_CODE_ADD**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 32 of 32 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/discrete/magma\_code\_lp\_sig.sml](../../../../../lib/compat/magma/discrete/magma_code_lp_sig.sml) |

## Synopsis

```sml
signature MAGMA_CODE_ADD
structure MagmaCodeAdd :> MAGMA_CODE_ADD where type code = AddCode.t
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaCodeAdd`](../str/MagmaCodeAdd.md) | Magma V2.30 typed Additive Codes compatibility facade (`H170`). | [lib/compat/magma/discrete/magma\_code\_lp.sml](../../../../../lib/compat/magma/discrete/magma_code_lp.sml) |

Magma V2.30 Additive Codes compatibility facade (`H170`).

**Equivalents** Magma V2.30 `H170` ([`AdditiveCode`](#val-additivecode), [`GeneratorMatrix`](#val-generatormatrix), [`Dual`](#val-dual),
[`TraceDual`](#val-tracedual), [`HermitianDual`](#val-hermitiandual), [`SymplecticDual`](#val-symplecticdual), [`IsSelfOrthogonal`](#val-isselforthogonal),
[`IsSelfDual`](#val-isselfdual), [`WeightDistribution`](#val-weightdistribution), [`WeightEnumerator`](#val-weightenumerator), [`MinimumWeight`](#val-minimumweight),
[`PermutationGroup`](#val-permutationgroup)).

## Interface

<pre>
signature MAGMA_CODE_ADD =
sig
  type <a href="#type-code">code</a>
  type <a href="#type-codeword">codeword</a> = AddCode.codeword
  type <a href="#type-inner_product">inner_product</a> = AddCode.inner_product
  type <a href="#type-weight_dist">weight_dist</a> = AddCode.weight_dist
  type <a href="#type-min_weight_result">min_weight_result</a> = AddCode.min_weight_result
  type <a href="#type-min_weight_partial">min_weight_partial</a> = AddCode.min_weight_partial
  type <a href="#type-aut_group">aut_group</a> = AddCode.aut_group
  val <a href="#val-additivecode">AdditiveCode</a> : {
    <a href="#fld-additivecode.extfield">extField</a> : FiniteField.field,
    <a href="#fld-additivecode.basefield">baseField</a> : FiniteField.field,
    <a href="#fld-additivecode.length">length</a> : int,
    <a href="#fld-additivecode.gens">gens</a> : codeword list
  } -&gt; code
  val <a href="#val-fromlinearcode">FromLinearCode</a> : FiniteField.field * LinCode.t -&gt; code
  val <a href="#val-extensionfield">ExtensionField</a> : code -&gt; FiniteField.field
  val <a href="#val-basefield">BaseField</a> : code -&gt; FiniteField.field
  val <a href="#val-extensiondegree">ExtensionDegree</a> : code -&gt; int
  val <a href="#val-length">Length</a> : code -&gt; int
  val <a href="#val-kdimension">KDimension</a> : code -&gt; int
  val <a href="#val-cardinality">Cardinality</a> : code -&gt; IntInf.int
  val <a href="#val-generatormatrix">GeneratorMatrix</a> : code -&gt; FiniteField.elt MatCtx.mat
  val <a href="#val-basematrix">BaseMatrix</a> : code -&gt; FiniteField.elt MatCtx.mat
  val <a href="#val-equal">Equal</a> : code * code -&gt; bool
  val <a href="#val-issubcode">IsSubcode</a> : code * code -&gt; bool
  val <a href="#val-member">Member</a> : code * codeword -&gt; bool
  val <a href="#val-weight">Weight</a> : codeword -&gt; int
  val <a href="#val-innerproduct">InnerProduct</a> : code * inner_product * codeword * codeword -&gt; FiniteField.elt
  val <a href="#val-dual">Dual</a> : inner_product * code -&gt; code
  val <a href="#val-tracedual">TraceDual</a> : code -&gt; code
  val <a href="#val-hermitiandual">HermitianDual</a> : code -&gt; code
  val <a href="#val-symplecticdual">SymplecticDual</a> : code -&gt; code
  val <a href="#val-isselforthogonal">IsSelfOrthogonal</a> : inner_product * code -&gt; bool
  val <a href="#val-isselfdual">IsSelfDual</a> : inner_product * code -&gt; bool
  val <a href="#val-weightdistribution">WeightDistribution</a> : CodeBudget.t -&gt; code -&gt; weight_dist
  val <a href="#val-weightenumerator">WeightEnumerator</a> : CodeBudget.t -&gt; code -&gt; IntPoly.t
  val <a href="#val-minimumweight">MinimumWeight</a> : CodeBudget.t -&gt; code -&gt; (min_weight_result, min_weight_partial) MathError.decision
  val <a href="#val-permutationgroup">PermutationGroup</a> : CodeBudget.t -&gt; code -&gt; aut_group
end
</pre>

### <a name="type-code"></a>`code`

```sml
type code
```

`K`\-additive code handle ([`AddCode.t`](../../../math/code/sig/ADD_CODE.md#type-t), refined via `where type`).

### <a name="type-codeword"></a>`codeword`

```sml
type codeword = AddCode.codeword
```

Codeword vector over `extField` ([`AddCode.codeword`](../../../math/code/sig/ADD_CODE.md#type-codeword)).

### <a name="type-inner_product"></a>`inner_product`

```sml
type inner_product = AddCode.inner_product
```

Bilinear inner product kind ([`AddCode.inner_product`](../../../math/code/sig/ADD_CODE.md#type-inner_product)).

### <a name="type-weight_dist"></a>`weight_dist`

```sml
type weight_dist = AddCode.weight_dist
```

Weight distribution ([`AddCode.weight_dist`](../../../math/code/sig/ADD_CODE.md#type-weight_dist)).

### <a name="type-min_weight_result"></a>`min_weight_result`

```sml
type min_weight_result = AddCode.min_weight_result
```

Exact minimum Hamming weight result ([`AddCode.min_weight_result`](../../../math/code/sig/ADD_CODE.md#type-min_weight_result)).

### <a name="type-min_weight_partial"></a>`min_weight_partial`

```sml
type min_weight_partial = AddCode.min_weight_partial
```

Partial minimum-weight bounds ([`AddCode.min_weight_partial`](../../../math/code/sig/ADD_CODE.md#type-min_weight_partial)).

### <a name="type-aut_group"></a>`aut_group`

```sml
type aut_group = AddCode.aut_group
```

Permutation automorphism group ([`AddCode.aut_group`](../../../math/code/sig/ADD_CODE.md#type-aut_group)).

### <a name="val-additivecode"></a>`AdditiveCode`

```sml
val AdditiveCode : {
  extField : FiniteField.field,
  baseField : FiniteField.field,
  length : int,
  gens : codeword list
} -> code
```

`AdditiveCode spec` constructs the `baseField`\-additive code in `extField^length`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-additivecode.extfield"></a>`extField` | `FiniteField.field` |  |
| <a name="fld-additivecode.basefield"></a>`baseField` | `FiniteField.field` |  |
| <a name="fld-additivecode.length"></a>`length` | `int` |  |
| <a name="fld-additivecode.gens"></a>`gens` | `codeword list` |  |

### <a name="val-fromlinearcode"></a>`FromLinearCode`

```sml
val FromLinearCode : FiniteField.field * LinCode.t -> code
```

`FromLinearCode (baseField, linCode)` views an `extField`\-linear code as `baseField`\-additive.

### <a name="val-extensionfield"></a>`ExtensionField`

```sml
val ExtensionField : code -> FiniteField.field
```

`ExtensionField c` returns `F = F_{q^r}`.

### <a name="val-basefield"></a>`BaseField`

```sml
val BaseField : code -> FiniteField.field
```

`BaseField c` returns `K = F_q`.

### <a name="val-extensiondegree"></a>`ExtensionDegree`

```sml
val ExtensionDegree : code -> int
```

`ExtensionDegree c` returns `[F : K]`.

### <a name="val-length"></a>`Length`

```sml
val Length : code -> int
```

`Length c` returns the block length `n`.

### <a name="val-kdimension"></a>`KDimension`

```sml
val KDimension : code -> int
```

`KDimension c` returns the `K`\-dimension `k_K`.

### <a name="val-cardinality"></a>`Cardinality`

```sml
val Cardinality : code -> IntInf.int
```

`Cardinality c` returns `|K|^(k_K)`.

### <a name="val-generatormatrix"></a>`GeneratorMatrix`

```sml
val GeneratorMatrix : code -> FiniteField.elt MatCtx.mat
```

`GeneratorMatrix c` returns the `k_K`\-by-`n` generator matrix over `F`.

### <a name="val-basematrix"></a>`BaseMatrix`

```sml
val BaseMatrix : code -> FiniteField.elt MatCtx.mat
```

`BaseMatrix c` returns the canonical RREF `k_K`\-by-`(n * r)` matrix over `K`.

### <a name="val-equal"></a>`Equal`

```sml
val Equal : code * code -> bool
```

`Equal (c1, c2)` tests equality of additive codes `c1` and `c2`.

### <a name="val-issubcode"></a>`IsSubcode`

```sml
val IsSubcode : code * code -> bool
```

`IsSubcode (sub, sup)` returns `true` iff `sub <= sup`.

### <a name="val-member"></a>`Member`

```sml
val Member : code * codeword -> bool
```

`Member (c, v)` tests whether `v` lies in `c`.

### <a name="val-weight"></a>`Weight`

```sml
val Weight : codeword -> int
```

`Weight v` returns the Hamming weight of `v` over `F`.

### <a name="val-innerproduct"></a>`InnerProduct`

```sml
val InnerProduct : code * inner_product * codeword * codeword -> FiniteField.elt
```

`InnerProduct (c, ip, u, v)` evaluates inner product `ip` of `u` and `v`.

### <a name="val-dual"></a>`Dual`

```sml
val Dual : inner_product * code -> code
```

`Dual (ip, c)` computes the dual additive code under `ip`.

### <a name="val-tracedual"></a>`TraceDual`

```sml
val TraceDual : code -> code
```

`TraceDual c` computes the trace-Euclidean dual of `c`.

### <a name="val-hermitiandual"></a>`HermitianDual`

```sml
val HermitianDual : code -> code
```

`HermitianDual c` computes the trace-Hermitian dual of `c`.

### <a name="val-symplecticdual"></a>`SymplecticDual`

```sml
val SymplecticDual : code -> code
```

`SymplecticDual c` computes the symplectic dual of `c`.

### <a name="val-isselforthogonal"></a>`IsSelfOrthogonal`

```sml
val IsSelfOrthogonal : inner_product * code -> bool
```

`IsSelfOrthogonal (ip, c)` returns `true` iff `c <= Dual (ip, c)`.

### <a name="val-isselfdual"></a>`IsSelfDual`

```sml
val IsSelfDual : inner_product * code -> bool
```

`IsSelfDual (ip, c)` returns `true` iff `c = Dual (ip, c)`.

### <a name="val-weightdistribution"></a>`WeightDistribution`

```sml
val WeightDistribution : CodeBudget.t -> code -> weight_dist
```

`WeightDistribution bdg c` computes the exact Hamming weight distribution over `F^n`.

### <a name="val-weightenumerator"></a>`WeightEnumerator`

```sml
val WeightEnumerator : CodeBudget.t -> code -> IntPoly.t
```

`WeightEnumerator bdg c` returns the weight enumerator polynomial in `Z[x]`.

### <a name="val-minimumweight"></a>`MinimumWeight`

```sml
val MinimumWeight : CodeBudget.t -> code -> (min_weight_result, min_weight_partial) MathError.decision
```

`MinimumWeight bdg c` computes the exact minimum nonzero Hamming weight of `c`.

### <a name="val-permutationgroup"></a>`PermutationGroup`

```sml
val PermutationGroup : CodeBudget.t -> code -> aut_group
```

`PermutationGroup bdg c` computes `Aut_perm(c) <= S_n` via nauty.

---

<sub>Generated by runedoc from lib/compat/magma/discrete/magma\_code\_lp\_sig.sml; do not edit.</sub>
