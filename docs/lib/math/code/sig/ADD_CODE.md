# signature ADD_CODE

[Coding Theory](../README.md) &rsaquo; Mathematics &rsaquo; **ADD_CODE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 29 of 29 entries documented |
| Tests | not listed |
| Source | [lib/math/code/add\_code\_sig.sml](../../../../../lib/math/code/add_code_sig.sml) |

## Synopsis

```sml
signature ADD_CODE
structure AddCode :> ADD_CODE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`AddCode`](../str/AddCode.md) | `K`\-additive codes over finite extension fields `F_{q^r}` (`K = F_q`), with trace-Euclidean, trace-Hermitian, and symplectic inner products, duals, self-orthogonality, exact weight enumerators, minimum Hamming weights, and nauty permutation automorphism groups (Magma V2.30 Chapter `H170`). | [lib/math/code/add\_code.sml](../../../../../lib/math/code/add_code.sml) |

`K`\-additive codes over finite extension fields `F_{q^r}` (`K = F_q`), with
trace-Euclidean, trace-Hermitian, and symplectic inner products, duals,
self-orthogonality, exact weight enumerators, minimum Hamming weights, and
nauty permutation automorphism groups (Magma V2.30 Chapter `H170`).

**Equivalents** Magma V2.30 `H170`, `AdditiveCode`, `GeneratorMatrix`,
`Dual`, `TraceDual`, `HermitianDual`, `SymplecticDual`,
`IsSelfOrthogonal`, `IsSelfDual`, `WeightDistribution`,
`WeightEnumerator`, `MinimumWeight`, `PermutationGroup`.

## Contents

[Types](#types) &middot;
[Construction and inspection](#construction-and-inspection) &middot;
[Inner products, duals, weights, and automorphisms](#inner-products-duals-weights-and-automorphisms)

## Interface

<pre>
signature ADD_CODE =
sig
  type <a href="#type-t">t</a>
  type <a href="#type-codeword">codeword</a> = FiniteField.elt vector
  datatype <a href="#type-inner_product">inner_product</a> =
      <a href="#con-traceeuclidean">TraceEuclidean</a>
    | <a href="#con-tracehermitian">TraceHermitian</a>
    | <a href="#con-symplectic">Symplectic</a>
  type <a href="#type-weight_dist">weight_dist</a> = (int * IntInf.int) list
  type <a href="#type-min_weight_result">min_weight_result</a> = {
    <a href="#fld-min_weight_result.distance">distance</a> : int,
    <a href="#fld-min_weight_result.witness">witness</a> : codeword option
  }
  type <a href="#type-min_weight_partial">min_weight_partial</a> = {
    <a href="#fld-min_weight_partial.upperbound">upperBound</a> : int,
    <a href="#fld-min_weight_partial.bestwitness">bestWitness</a> : codeword option,
    <a href="#fld-min_weight_partial.nodesvisited">nodesVisited</a> : int
  }
  type <a href="#type-aut_group">aut_group</a> = {
    <a href="#fld-aut_group.generators">generators</a> : Perm.t list,
    <a href="#fld-aut_group.order">order</a> : IntInf.int,
    <a href="#fld-aut_group.orbits">orbits</a> : int list list
  }
  val <a href="#val-fromgenerators">fromGenerators</a> : {
    <a href="#fld-fromgenerators.extfield">extField</a> : FiniteField.field,
    <a href="#fld-fromgenerators.basefield">baseField</a> : FiniteField.field,
    <a href="#fld-fromgenerators.length">length</a> : int,
    <a href="#fld-fromgenerators.gens">gens</a> : codeword list
  } -&gt; t
  val <a href="#val-fromlinearcode">fromLinearCode</a> : FiniteField.field * LinCode.t -&gt; t
  val <a href="#val-extfield">extField</a> : t -&gt; FiniteField.field
  val <a href="#val-basefield">baseField</a> : t -&gt; FiniteField.field
  val <a href="#val-extdegree">extDegree</a> : t -&gt; int
  val <a href="#val-length">length</a> : t -&gt; int
  val <a href="#val-kdimension">kDimension</a> : t -&gt; int
  val <a href="#val-cardinality">cardinality</a> : t -&gt; IntInf.int
  val <a href="#val-generatormatrix">generatorMatrix</a> : t -&gt; FiniteField.elt MatCtx.mat
  val <a href="#val-basematrix">baseMatrix</a> : t -&gt; FiniteField.elt MatCtx.mat
  val <a href="#val-equal">equal</a> : t * t -&gt; bool
  val <a href="#val-issubcode">isSubcode</a> : t * t -&gt; bool
  val <a href="#val-member">member</a> : t * codeword -&gt; bool
  val <a href="#val-hammingweight">hammingWeight</a> : codeword -&gt; int
  val <a href="#val-innerproduct">innerProduct</a> : t * inner_product * codeword * codeword -&gt; FiniteField.elt
  val <a href="#val-dual">dual</a> : inner_product * t -&gt; t
  val <a href="#val-isselforthogonal">isSelfOrthogonal</a> : inner_product * t -&gt; bool
  val <a href="#val-isselfdual">isSelfDual</a> : inner_product * t -&gt; bool
  val <a href="#val-weightdistribution">weightDistribution</a> : CodeBudget.t -&gt; t -&gt; weight_dist
  val <a href="#val-weightenumerator">weightEnumerator</a> : CodeBudget.t -&gt; t -&gt; IntPoly.t
  val <a href="#val-minimumweight">minimumWeight</a> : CodeBudget.t -&gt; t -&gt; (min_weight_result, min_weight_partial) MathError.decision
  val <a href="#val-automorphismgroup">automorphismGroup</a> : CodeBudget.t -&gt; t -&gt; aut_group
end
</pre>

## Types

### <a name="type-t"></a>`t`

```sml
type t
```

Immutable `K`\-additive code `C <= F^n` over extension `F / K` of `K`\-dimension `k_K`.

### <a name="type-codeword"></a>`codeword`

```sml
type codeword = FiniteField.elt vector
```

Codeword row vector of length `n` with entries in the extension field `F`.

### <a name="type-inner_product"></a>`inner_product`

```sml
datatype inner_product =
    TraceEuclidean
  | TraceHermitian
  | Symplectic
```

Non-degenerate `K`\-bilinear inner product on `F^n` defining additive duality.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-traceeuclidean"></a>`TraceEuclidean` |  | `<u, v> = Tr_{F/K}(sum_j u_j * v_j)`. |
| <a name="con-tracehermitian"></a>`TraceHermitian` |  | `<u, v> = Tr_{F/K}(sum_j u_j * v_j^(q^(r/2)))` for even `[F : K] = r`. |
| <a name="con-symplectic"></a>`Symplectic` |  | Alternating form: CRSS `Tr(eta * sum u_j v_j^q)` when `r = 2`, else `Tr(sum (u_i v_{m+i} - u_{m+i} v_i))`. |

### <a name="type-weight_dist"></a>`weight_dist`

```sml
type weight_dist = (int * IntInf.int) list
```

Sorted ascending `(weight, count)` distribution over `F^n` with `count > 0`.

### <a name="type-min_weight_result"></a>`min_weight_result`

```sml
type min_weight_result = {
  distance : int,
  witness : codeword option
}
```

Exact minimum Hamming weight in `F^n` and a witnessing nonzero codeword.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-min_weight_result.distance"></a>`distance` | `int` | Exact minimum Hamming weight (`0` for the zero additive code). |
| <a name="fld-min_weight_result.witness"></a>`witness` | `codeword option` | Nonzero codeword attaining `distance`, or `NONE` when `k_K = 0`. |

### <a name="type-min_weight_partial"></a>`min_weight_partial`

```sml
type min_weight_partial = {
  upperBound : int,
  bestWitness : codeword option,
  nodesVisited : int
}
```

Partial minimum-weight search summary returned when budget is exhausted.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-min_weight_partial.upperbound"></a>`upperBound` | `int` | Best nonzero Hamming weight found before stopping. |
| <a name="fld-min_weight_partial.bestwitness"></a>`bestWitness` | `codeword option` | Lowest-weight nonzero codeword seen so far. |
| <a name="fld-min_weight_partial.nodesvisited"></a>`nodesVisited` | `int` | Number of combinations checked before budget cutoff. |

### <a name="type-aut_group"></a>`aut_group`

```sml
type aut_group = {
  generators : Perm.t list,
  order : IntInf.int,
  orbits : int list list
}
```

Coordinate permutation automorphism group summary via [`GraphIso.canonicalNauty`](../../../graph/sig/GRAPH_ISO.md#val-canonicalnauty).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-aut_group.generators"></a>`generators` | `Perm.t list` | Right-action generators on `1..n`. |
| <a name="fld-aut_group.order"></a>`order` | `IntInf.int` | Exact automorphism group order. |
| <a name="fld-aut_group.orbits"></a>`orbits` | `int list list` | Disjoint coordinate orbits in `1..n`. |

## Construction and inspection

### <a name="val-fromgenerators"></a>`fromGenerators`

```sml
val fromGenerators : {
  extField : FiniteField.field,
  baseField : FiniteField.field,
  length : int,
  gens : codeword list
} -> t
```

`fromGenerators {extField, baseField, length, gens}` builds the `baseField`\-additive code in `extField^length` spanned by `gens`.

Requires `baseField` to embed into `extField` (`prime baseField = prime extField` and `degree baseField | degree extField`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `DimensionMismatch`, or `Budget` on invalid inputs.

**Equivalents** Magma V2.30 `AdditiveCode`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromgenerators.extfield"></a>`extField` | `FiniteField.field` |  |
| <a name="fld-fromgenerators.basefield"></a>`baseField` | `FiniteField.field` |  |
| <a name="fld-fromgenerators.length"></a>`length` | `int` |  |
| <a name="fld-fromgenerators.gens"></a>`gens` | `codeword list` |  |

### <a name="val-fromlinearcode"></a>`fromLinearCode`

```sml
val fromLinearCode : FiniteField.field * LinCode.t -> t
```

`fromLinearCode (baseField, linCode)` views an [`extField`](#val-extfield)\-linear code as a `baseField`\-additive code.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `baseField` does not embed into `LinCode.field linCode`.

### <a name="val-extfield"></a>`extField`

```sml
val extField : t -> FiniteField.field
```

`extField c` returns the extension field `F = F_{q^r}`.

### <a name="val-basefield"></a>`baseField`

```sml
val baseField : t -> FiniteField.field
```

`baseField c` returns the subfield `K = F_q`.

### <a name="val-extdegree"></a>`extDegree`

```sml
val extDegree : t -> int
```

`extDegree c` returns the relative degree `r = [F : K]`.

### <a name="val-length"></a>`length`

```sml
val length : t -> int
```

`length c` returns the block length `n` of `c` over `F`.

### <a name="val-kdimension"></a>`kDimension`

```sml
val kDimension : t -> int
```

`kDimension c` returns the `K`\-linear dimension `k_K` of `c` (`|C| = |K|^(k_K)`).

### <a name="val-cardinality"></a>`cardinality`

```sml
val cardinality : t -> IntInf.int
```

`cardinality c` returns `|K|^(k_K)`.

### <a name="val-generatormatrix"></a>`generatorMatrix`

```sml
val generatorMatrix : t -> FiniteField.elt MatCtx.mat
```

`generatorMatrix c` returns the canonical `k_K`\-by-`n` generator matrix over `F`.

### <a name="val-basematrix"></a>`baseMatrix`

```sml
val baseMatrix : t -> FiniteField.elt MatCtx.mat
```

`baseMatrix c` returns the canonical RREF `k_K`\-by-`(n * r)` matrix of `c` over `K`.

### <a name="val-equal"></a>`equal`

```sml
val equal : t * t -> bool
```

`equal (c1, c2)` tests whether `c1` and `c2` are identical additive codes over the same `F / K`.

### <a name="val-issubcode"></a>`isSubcode`

```sml
val isSubcode : t * t -> bool
```

`isSubcode (sub, sup)` returns `true` iff `sub` is contained in `sup`.

### <a name="val-member"></a>`member`

```sml
val member : t * codeword -> bool
```

`member (c, v)` tests whether `v in F^n` belongs to `c`.

### <a name="val-hammingweight"></a>`hammingWeight`

```sml
val hammingWeight : codeword -> int
```

`hammingWeight v` returns the number of nonzero `F`\-coordinates of `v`.

## Inner products, duals, weights, and automorphisms

### <a name="val-innerproduct"></a>`innerProduct`

```sml
val innerProduct : t * inner_product * codeword * codeword -> FiniteField.elt
```

`innerProduct (c, ip, u, v)` evaluates the `K`\-bilinear inner product `ip` of `u, v in F^n` returning an element of `K`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `DimensionMismatch` if `ip` is undefined for `(r, n)` or lengths mismatch.

### <a name="val-dual"></a>`dual`

```sml
val dual : inner_product * t -> t
```

`dual (ip, c)` computes the exact orthogonal dual `C^perp` with respect to `ip`.

Satisfies `|C| * |C^perp| = |F|^n` and `dual (ip, dual (ip, c)) = c`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `ip` is not defined for `(extDegree c, length c)`.

**Equivalents** Magma V2.30 `Dual`, `TraceDual`, `HermitianDual`, `SymplecticDual`.

### <a name="val-isselforthogonal"></a>`isSelfOrthogonal`

```sml
val isSelfOrthogonal : inner_product * t -> bool
```

`isSelfOrthogonal (ip, c)` returns `true` iff `C <= dual (ip, c)`.

**Equivalents** Magma V2.30 `IsSelfOrthogonal`.

### <a name="val-isselfdual"></a>`isSelfDual`

```sml
val isSelfDual : inner_product * t -> bool
```

`isSelfDual (ip, c)` returns `true` iff `C = dual (ip, c)`.

**Equivalents** Magma V2.30 `IsSelfDual`.

### <a name="val-weightdistribution"></a>`weightDistribution`

```sml
val weightDistribution : CodeBudget.t -> t -> weight_dist
```

`weightDistribution bdg c` computes the exact Hamming weight distribution over `F^n` (using MacWilliams via trace dual when smaller).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if `min(|C|, |C^perp|)` exceeds `#maxCodewords bdg`.

**Equivalents** Magma V2.30 `WeightDistribution`.

### <a name="val-weightenumerator"></a>`weightEnumerator`

```sml
val weightEnumerator : CodeBudget.t -> t -> IntPoly.t
```

`weightEnumerator bdg c` returns the univariate weight enumerator `sum A_w x^w` in `Z[x]`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if `min(|C|, |C^perp|)` exceeds `#maxCodewords bdg`.

**Equivalents** Magma V2.30 `WeightEnumerator`.

### <a name="val-minimumweight"></a>`minimumWeight`

```sml
val minimumWeight : CodeBudget.t -> t -> (min_weight_result, min_weight_partial) MathError.decision
```

`minimumWeight bdg c` computes the exact minimum nonzero Hamming weight of `c` in `F^n`.

Returns [`MathError.Undetermined`](../../algebra/sig/MATH_ERROR.md#con-undetermined) cleanly if budget is exhausted before completion.

**Equivalents** Magma V2.30 `MinimumWeight`.

### <a name="val-automorphismgroup"></a>`automorphismGroup`

```sml
val automorphismGroup : CodeBudget.t -> t -> aut_group
```

`automorphismGroup bdg c` computes the coordinate permutation automorphism group `Aut_perm(C) <= S_n` via [`GraphIso.canonicalNauty`](../../../graph/sig/GRAPH_ISO.md#val-canonicalnauty).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if spanning codeword graph exceeds `bdg`.

**Equivalents** Magma V2.30 `PermutationGroup`.

---

<sub>Generated by runedoc from lib/math/code/add\_code\_sig.sml; do not edit.</sub>
