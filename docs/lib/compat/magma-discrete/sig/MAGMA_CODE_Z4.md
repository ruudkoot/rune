# signature MAGMA_CODE_Z4

[Magma V2.30 Discrete Mathematics, Linear Algebra, Lattices, Combinatorics, Coding Theory, and Optimization Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_CODE_Z4**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 41 of 41 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/discrete/magma\_code\_lp\_sig.sml](../../../../../lib/compat/magma/discrete/magma_code_lp_sig.sml) |

## Synopsis

```sml
signature MAGMA_CODE_Z4
structure MagmaCodeZ4 :> MAGMA_CODE_Z4 where type code = Z4Code.t
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaCodeZ4`](../str/MagmaCodeZ4.md) | Magma V2.30 typed Linear Codes over Z\_4 compatibility facade (`H169`). | [lib/compat/magma/discrete/magma\_code\_lp.sml](../../../../../lib/compat/magma/discrete/magma_code_lp.sml) |

Magma V2.30 Linear Codes over Z\_4 compatibility facade (`H169`).

**Equivalents** Magma V2.30 `H169` ([`LinearCode`](#val-linearcode), [`Z4Type`](#val-z4type), [`StandardForm`](#val-standardform),
[`Dual`](#val-dual), [`GrayMap`](#val-graymap), [`GrayMapImage`](#val-graymapimage), [`HasLinearGrayMapImage`](#val-haslineargraymapimage), [`LeeWeight`](#val-leeweight),
[`LeeDistance`](#val-leedistance), [`LeeWeightDistribution`](#val-leeweightdistribution), [`LeeWeightEnumerator`](#val-leeweightenumerator),
[`EuclideanWeight`](#val-euclideanweight), [`SymmetrizedWeightEnumerator`](#val-symmetrizedweightenumerator), [`Octacode`](#val-octacode), [`KerdockCode`](#val-kerdockcode),
[`PreparataCode`](#val-preparatacode), [`ReedMullerCodeZ4`](#val-reedmullercodez4), [`HadamardCodeZ4`](#val-hadamardcodez4), [`PermutationGroup`](#val-permutationgroup),
[`AutomorphismGroup`](#val-automorphismgroup)).

## Interface

<pre>
signature MAGMA_CODE_Z4 =
sig
  type <a href="#type-code">code</a>
  type <a href="#type-codeword">codeword</a> = Z4Code.codeword
  type <a href="#type-weight_dist">weight_dist</a> = Z4Code.weight_dist
  type <a href="#type-swe_term">swe_term</a> = Z4Code.swe_term
  type <a href="#type-standard_form">standard_form</a> = Z4Code.standard_form
  type <a href="#type-aut_group">aut_group</a> = Z4Code.aut_group
  val <a href="#val-linearcode">LinearCode</a> : IntMat.t -&gt; code
  val <a href="#val-fromparitycheck">FromParityCheck</a> : IntMat.t -&gt; code
  val <a href="#val-length">Length</a> : code -&gt; int
  val <a href="#val-z4type">Z4Type</a> : code -&gt; int * int
  val <a href="#val-cardinality">Cardinality</a> : code -&gt; IntInf.int
  val <a href="#val-generatormatrix">GeneratorMatrix</a> : code -&gt; IntMat.t
  val <a href="#val-paritycheckmatrix">ParityCheckMatrix</a> : code -&gt; IntMat.t
  val <a href="#val-standardform">StandardForm</a> : code -&gt; standard_form
  val <a href="#val-dual">Dual</a> : code -&gt; code
  val <a href="#val-equal">Equal</a> : code * code -&gt; bool
  val <a href="#val-isselforthogonal">IsSelfOrthogonal</a> : code -&gt; bool
  val <a href="#val-isselfdual">IsSelfDual</a> : code -&gt; bool
  val <a href="#val-member">Member</a> : code * codeword -&gt; bool
  val <a href="#val-codewords">Codewords</a> : CodeBudget.t -&gt; code -&gt; codeword list
  val <a href="#val-graymap">GrayMap</a> : codeword -&gt; bool vector
  val <a href="#val-grayinverse">GrayInverse</a> : bool vector -&gt; codeword
  val <a href="#val-graymapimage">GrayMapImage</a> : CodeBudget.t -&gt; code -&gt; bool vector list
  val <a href="#val-haslineargraymapimage">HasLinearGrayMapImage</a> : code -&gt; bool
  val <a href="#val-leeweight">LeeWeight</a> : codeword -&gt; int
  val <a href="#val-leedistance">LeeDistance</a> : codeword * codeword -&gt; int
  val <a href="#val-euclideanweight">EuclideanWeight</a> : codeword -&gt; int
  val <a href="#val-leeweightdistribution">LeeWeightDistribution</a> : CodeBudget.t -&gt; code -&gt; weight_dist
  val <a href="#val-leeweightenumerator">LeeWeightEnumerator</a> : CodeBudget.t -&gt; code -&gt; IntPoly.t
  val <a href="#val-euclideanweightdistribution">EuclideanWeightDistribution</a> : CodeBudget.t -&gt; code -&gt; weight_dist
  val <a href="#val-symmetrizedweightenumerator">SymmetrizedWeightEnumerator</a> : CodeBudget.t -&gt; code -&gt; swe_term list
  val <a href="#val-macwilliamslee">MacWilliamsLee</a> : {<a href="#fld-macwilliamslee.length">length</a> : int, <a href="#fld-macwilliamslee.card">card</a> : IntInf.int, <a href="#fld-macwilliamslee.leedist">leeDist</a> : weight_dist} -&gt; weight_dist
  val <a href="#val-minimumleeweight">MinimumLeeWeight</a> : CodeBudget.t -&gt; code -&gt; int
  val <a href="#val-minimumeuclideanweight">MinimumEuclideanWeight</a> : CodeBudget.t -&gt; code -&gt; int
  val <a href="#val-octacode">Octacode</a> : unit -&gt; code
  val <a href="#val-kerdockcode">KerdockCode</a> : int -&gt; code
  val <a href="#val-preparatacode">PreparataCode</a> : int -&gt; code
  val <a href="#val-reedmullercodez4">ReedMullerCodeZ4</a> : int * int -&gt; code
  val <a href="#val-hadamardcodez4">HadamardCodeZ4</a> : int * int -&gt; code
  val <a href="#val-permutationgroup">PermutationGroup</a> : CodeBudget.t -&gt; code -&gt; aut_group
  val <a href="#val-automorphismgroup">AutomorphismGroup</a> : CodeBudget.t -&gt; code -&gt; aut_group
end
</pre>

### <a name="type-code"></a>`code`

```sml
type code
```

`Z_4`\-linear code handle ([`Z4Code.t`](../../../math/code/sig/Z4_CODE.md#type-t), refined via `where type`).

### <a name="type-codeword"></a>`codeword`

```sml
type codeword = Z4Code.codeword
```

Codeword vector over `{0, 1, 2, 3}` ([`Z4Code.codeword`](../../../math/code/sig/Z4_CODE.md#type-codeword)).

### <a name="type-weight_dist"></a>`weight_dist`

```sml
type weight_dist = Z4Code.weight_dist
```

Weight distribution ([`Z4Code.weight_dist`](../../../math/code/sig/Z4_CODE.md#type-weight_dist)).

### <a name="type-swe_term"></a>`swe_term`

```sml
type swe_term = Z4Code.swe_term
```

Symmetrized weight enumerator term ([`Z4Code.swe_term`](../../../math/code/sig/Z4_CODE.md#type-swe_term)).

### <a name="type-standard_form"></a>`standard_form`

```sml
type standard_form = Z4Code.standard_form
```

Hammons-Kumar `(k1, k2)` standard form ([`Z4Code.standard_form`](../../../math/code/sig/Z4_CODE.md#type-standard_form)).

### <a name="type-aut_group"></a>`aut_group`

```sml
type aut_group = Z4Code.aut_group
```

Automorphism group summary ([`Z4Code.aut_group`](../../../math/code/sig/Z4_CODE.md#type-aut_group)).

### <a name="val-linearcode"></a>`LinearCode`

```sml
val LinearCode : IntMat.t -> code
```

`LinearCode g` builds the `Z_4`\-linear code generated by rows of `g` modulo `4`.

### <a name="val-fromparitycheck"></a>`FromParityCheck`

```sml
val FromParityCheck : IntMat.t -> code
```

`FromParityCheck h` builds `{c in Z_4^n : c * h^T = 0 (mod 4)}`.

### <a name="val-length"></a>`Length`

```sml
val Length : code -> int
```

`Length c` returns the block length `n`.

### <a name="val-z4type"></a>`Z4Type`

```sml
val Z4Type : code -> int * int
```

`Z4Type c` returns `(k1, k2)` where `|C| = 4^k1 * 2^k2`.

### <a name="val-cardinality"></a>`Cardinality`

```sml
val Cardinality : code -> IntInf.int
```

`Cardinality c` returns `4^k1 * 2^k2`.

### <a name="val-generatormatrix"></a>`GeneratorMatrix`

```sml
val GeneratorMatrix : code -> IntMat.t
```

`GeneratorMatrix c` returns the canonical row-Howell generator matrix over `Z_4`.

### <a name="val-paritycheckmatrix"></a>`ParityCheckMatrix`

```sml
val ParityCheckMatrix : code -> IntMat.t
```

`ParityCheckMatrix c` returns the canonical row-Howell parity-check matrix over `Z_4`.

### <a name="val-standardform"></a>`StandardForm`

```sml
val StandardForm : code -> standard_form
```

`StandardForm c` returns the systematic `(k1, k2)` standard form of `c`.

### <a name="val-dual"></a>`Dual`

```sml
val Dual : code -> code
```

`Dual c` returns the `Z_4`\-orthogonal dual code `C^perp`.

### <a name="val-equal"></a>`Equal`

```sml
val Equal : code * code -> bool
```

`Equal (c1, c2)` tests equality of `Z_4` codes `c1` and `c2`.

### <a name="val-isselforthogonal"></a>`IsSelfOrthogonal`

```sml
val IsSelfOrthogonal : code -> bool
```

`IsSelfOrthogonal c` tests whether `C <= C^perp`.

### <a name="val-isselfdual"></a>`IsSelfDual`

```sml
val IsSelfDual : code -> bool
```

`IsSelfDual c` tests whether `C = C^perp`.

### <a name="val-member"></a>`Member`

```sml
val Member : code * codeword -> bool
```

`Member (c, v)` tests whether `v` belongs to `c`.

### <a name="val-codewords"></a>`Codewords`

```sml
val Codewords : CodeBudget.t -> code -> codeword list
```

`Codewords bdg c` enumerates all codewords of `c` within `bdg`.

### <a name="val-graymap"></a>`GrayMap`

```sml
val GrayMap : codeword -> bool vector
```

`GrayMap v` maps `Z_4^n` isometrically to `F_2^(2n)`.

### <a name="val-grayinverse"></a>`GrayInverse`

```sml
val GrayInverse : bool vector -> codeword
```

`GrayInverse b` maps `F_2^(2n)` back to `Z_4^n`.

### <a name="val-graymapimage"></a>`GrayMapImage`

```sml
val GrayMapImage : CodeBudget.t -> code -> bool vector list
```

`GrayMapImage bdg c` computes the binary Gray image of `c`.

### <a name="val-haslineargraymapimage"></a>`HasLinearGrayMapImage`

```sml
val HasLinearGrayMapImage : code -> bool
```

`HasLinearGrayMapImage c` tests in polynomial time whether the Gray image of `c` is binary linear.

### <a name="val-leeweight"></a>`LeeWeight`

```sml
val LeeWeight : codeword -> int
```

`LeeWeight v` returns the Lee weight of `v`.

### <a name="val-leedistance"></a>`LeeDistance`

```sml
val LeeDistance : codeword * codeword -> int
```

`LeeDistance (u, v)` returns the Lee distance between `u` and `v`.

### <a name="val-euclideanweight"></a>`EuclideanWeight`

```sml
val EuclideanWeight : codeword -> int
```

`EuclideanWeight v` returns the Euclidean weight of `v`.

### <a name="val-leeweightdistribution"></a>`LeeWeightDistribution`

```sml
val LeeWeightDistribution : CodeBudget.t -> code -> weight_dist
```

`LeeWeightDistribution bdg c` computes the exact Lee weight distribution of `c`.

### <a name="val-leeweightenumerator"></a>`LeeWeightEnumerator`

```sml
val LeeWeightEnumerator : CodeBudget.t -> code -> IntPoly.t
```

`LeeWeightEnumerator bdg c` returns the Lee weight enumerator polynomial in `Z[y]`.

### <a name="val-euclideanweightdistribution"></a>`EuclideanWeightDistribution`

```sml
val EuclideanWeightDistribution : CodeBudget.t -> code -> weight_dist
```

`EuclideanWeightDistribution bdg c` computes the Euclidean weight distribution of `c`.

### <a name="val-symmetrizedweightenumerator"></a>`SymmetrizedWeightEnumerator`

```sml
val SymmetrizedWeightEnumerator : CodeBudget.t -> code -> swe_term list
```

`SymmetrizedWeightEnumerator bdg c` computes `SWE(x, y, z)` of `c`.

### <a name="val-macwilliamslee"></a>`MacWilliamsLee`

```sml
val MacWilliamsLee : {length : int, card : IntInf.int, leeDist : weight_dist} -> weight_dist
```

`MacWilliamsLee spec` applies the Lee MacWilliams transform to a `Z_4` Lee distribution.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-macwilliamslee.length"></a>`length` | `int` |  |
| <a name="fld-macwilliamslee.card"></a>`card` | `IntInf.int` |  |
| <a name="fld-macwilliamslee.leedist"></a>`leeDist` | `weight_dist` |  |

### <a name="val-minimumleeweight"></a>`MinimumLeeWeight`

```sml
val MinimumLeeWeight : CodeBudget.t -> code -> int
```

`MinimumLeeWeight bdg c` returns the exact minimum nonzero Lee weight of `c`.

### <a name="val-minimumeuclideanweight"></a>`MinimumEuclideanWeight`

```sml
val MinimumEuclideanWeight : CodeBudget.t -> code -> int
```

`MinimumEuclideanWeight bdg c` returns the exact minimum nonzero Euclidean weight of `c`.

### <a name="val-octacode"></a>`Octacode`

```sml
val Octacode : unit -> code
```

`Octacode ()` constructs the length-8 self-dual Octacode.

### <a name="val-kerdockcode"></a>`KerdockCode`

```sml
val KerdockCode : int -> code
```

`KerdockCode m` constructs the `Z_4`\-linear Kerdock code `K(m)` (odd `m >= 3`).

### <a name="val-preparatacode"></a>`PreparataCode`

```sml
val PreparataCode : int -> code
```

`PreparataCode m` constructs the `Z_4`\-linear Preparata code `P(m)` (odd `m >= 3`).

### <a name="val-reedmullercodez4"></a>`ReedMullerCodeZ4`

```sml
val ReedMullerCodeZ4 : int * int -> code
```

`ReedMullerCodeZ4 (r, m)` constructs the quaternary Reed-Muller code `ZRM(r, m)`.

### <a name="val-hadamardcodez4"></a>`HadamardCodeZ4`

```sml
val HadamardCodeZ4 : int * int -> code
```

`HadamardCodeZ4 (delta, m)` constructs the `Z_4`\-linear Hadamard code.

### <a name="val-permutationgroup"></a>`PermutationGroup`

```sml
val PermutationGroup : CodeBudget.t -> code -> aut_group
```

`PermutationGroup bdg c` computes `Aut_perm(c) <= S_n` via nauty.

### <a name="val-automorphismgroup"></a>`AutomorphismGroup`

```sml
val AutomorphismGroup : CodeBudget.t -> code -> aut_group
```

`AutomorphismGroup bdg c` computes the signed monomial automorphism group of `c` via nauty.

---

<sub>Generated by runedoc from lib/compat/magma/discrete/magma\_code\_lp\_sig.sml; do not edit.</sub>
