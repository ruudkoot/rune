# signature MAGMA_CODE_RNG

[Magma V2.30 Discrete Mathematics, Linear Algebra, Lattices, Combinatorics, Coding Theory, and Optimization Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_CODE_RNG**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 36 of 36 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/discrete/magma\_code\_lp\_sig.sml](../../../../../lib/compat/magma/discrete/magma_code_lp_sig.sml) |

## Synopsis

```sml
signature MAGMA_CODE_RNG
structure MagmaCodeRng :> MAGMA_CODE_RNG where type code = RingCode.t
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaCodeRng`](../str/MagmaCodeRng.md) | Magma V2.30 typed Linear Codes over Finite Rings compatibility facade (`H168`). | [lib/compat/magma/discrete/magma\_code\_lp.sml](../../../../../lib/compat/magma/discrete/magma_code_lp.sml) |

Magma V2.30 Linear Codes over Finite Rings compatibility facade (`H168`).

**Equivalents** Magma V2.30 `H168` (`LinearCode`, [`GeneratorMatrix`](#val-generatormatrix),
[`ParityCheckMatrix`](#val-paritycheckmatrix), [`Dual`](#val-dual), [`WeightDistribution`](#val-weightdistribution), [`LeeWeightDistribution`](#val-leeweightdistribution),
[`EuclideanWeightDistribution`](#val-euclideanweightdistribution), [`CompleteWeightEnumerator`](#val-completeweightenumerator),
[`MacWilliamsTransform`](#val-macwilliamstransform)).

## Interface

<pre>
signature MAGMA_CODE_RNG =
sig
  type <a href="#type-code">code</a>
  type <a href="#type-ring_kind">ring_kind</a> = RingCode.ring_kind
  type <a href="#type-elem">elem</a> = RingCode.elem
  type <a href="#type-codeword">codeword</a> = RingCode.codeword
  type <a href="#type-weight_dist">weight_dist</a> = RingCode.weight_dist
  type <a href="#type-complete_weight_enum">complete_weight_enum</a> = RingCode.complete_weight_enum
  val <a href="#val-linearcodezn">LinearCodeZn</a> : Zn.ring * IntMat.t -&gt; code
  val <a href="#val-linearcodegr">LinearCodeGR</a> : GaloisRing.ring * GaloisRing.elt MatCtx.mat -&gt; code
  val <a href="#val-fromparitycheckzn">FromParityCheckZn</a> : Zn.ring * IntMat.t -&gt; code
  val <a href="#val-fromparitycheckgr">FromParityCheckGR</a> : GaloisRing.ring * GaloisRing.elt MatCtx.mat -&gt; code
  val <a href="#val-alphabetring">AlphabetRing</a> : code -&gt; ring_kind
  val <a href="#val-ringorder">RingOrder</a> : code -&gt; IntInf.int
  val <a href="#val-length">Length</a> : code -&gt; int
  val <a href="#val-numberofgenerators">NumberOfGenerators</a> : code -&gt; int
  val <a href="#val-cardinality">Cardinality</a> : code -&gt; IntInf.int
  val <a href="#val-generatormatrix">GeneratorMatrix</a> : code -&gt; elem MatCtx.mat
  val <a href="#val-paritycheckmatrix">ParityCheckMatrix</a> : code -&gt; elem MatCtx.mat
  val <a href="#val-equal">Equal</a> : code * code -&gt; bool
  val <a href="#val-issubcode">IsSubcode</a> : code * code -&gt; bool
  val <a href="#val-member">Member</a> : code * codeword -&gt; bool
  val <a href="#val-dual">Dual</a> : code -&gt; code
  val <a href="#val-isselforthogonal">IsSelfOrthogonal</a> : code -&gt; bool
  val <a href="#val-isselfdual">IsSelfDual</a> : code -&gt; bool
  val <a href="#val-codewords">Codewords</a> : CodeBudget.t -&gt; code -&gt; codeword list
  val <a href="#val-hammingweight">HammingWeight</a> : codeword -&gt; int
  val <a href="#val-leeweight">LeeWeight</a> : ring_kind * codeword -&gt; int
  val <a href="#val-euclideanweight">EuclideanWeight</a> : ring_kind * codeword -&gt; int
  val <a href="#val-weightdistribution">WeightDistribution</a> : CodeBudget.t -&gt; code -&gt; weight_dist
  val <a href="#val-leeweightdistribution">LeeWeightDistribution</a> : CodeBudget.t -&gt; code -&gt; weight_dist
  val <a href="#val-euclideanweightdistribution">EuclideanWeightDistribution</a> : CodeBudget.t -&gt; code -&gt; weight_dist
  val <a href="#val-minimumweight">MinimumWeight</a> : CodeBudget.t -&gt; code -&gt; int
  val <a href="#val-minimumleeweight">MinimumLeeWeight</a> : CodeBudget.t -&gt; code -&gt; int
  val <a href="#val-minimumeuclideanweight">MinimumEuclideanWeight</a> : CodeBudget.t -&gt; code -&gt; int
  val <a href="#val-completeweightenumerator">CompleteWeightEnumerator</a> : CodeBudget.t -&gt; code -&gt; complete_weight_enum
  val <a href="#val-macwilliamstransform">MacWilliamsTransform</a> : {<a href="#fld-macwilliamstransform.ringorder">ringOrder</a> : IntInf.int, <a href="#fld-macwilliamstransform.length">length</a> : int, <a href="#fld-macwilliamstransform.card">card</a> : IntInf.int, <a href="#fld-macwilliamstransform.weightdist">weightDist</a> : weight_dist} -&gt; weight_dist
  val <a href="#val-verifymacwilliamscomplete">VerifyMacWilliamsComplete</a> : CodeBudget.t -&gt; code * code -&gt; bool
end
</pre>

### <a name="type-code"></a>`code`

```sml
type code
```

Ring code handle ([`RingCode.t`](../../../math/code/sig/RING_CODE.md#type-t), refined via `where type`).

### <a name="type-ring_kind"></a>`ring_kind`

```sml
type ring_kind = RingCode.ring_kind
```

Alphabet ring descriptor ([`RingCode.ring_kind`](../../../math/code/sig/RING_CODE.md#type-ring_kind)).

### <a name="type-elem"></a>`elem`

```sml
type elem = RingCode.elem
```

Ring element ([`RingCode.elem`](../../../math/code/sig/RING_CODE.md#type-elem)).

### <a name="type-codeword"></a>`codeword`

```sml
type codeword = RingCode.codeword
```

Codeword vector ([`RingCode.codeword`](../../../math/code/sig/RING_CODE.md#type-codeword)).

### <a name="type-weight_dist"></a>`weight_dist`

```sml
type weight_dist = RingCode.weight_dist
```

Weight distribution ([`RingCode.weight_dist`](../../../math/code/sig/RING_CODE.md#type-weight_dist)).

### <a name="type-complete_weight_enum"></a>`complete_weight_enum`

```sml
type complete_weight_enum = RingCode.complete_weight_enum
```

Complete weight enumerator ([`RingCode.complete_weight_enum`](../../../math/code/sig/RING_CODE.md#type-complete_weight_enum)).

### <a name="val-linearcodezn"></a>`LinearCodeZn`

```sml
val LinearCodeZn : Zn.ring * IntMat.t -> code
```

`LinearCodeZn (r, m)` builds the linear code over `Z/mZ` generated by rows of `m`.

### <a name="val-linearcodegr"></a>`LinearCodeGR`

```sml
val LinearCodeGR : GaloisRing.ring * GaloisRing.elt MatCtx.mat -> code
```

`LinearCodeGR (r, rows)` builds the linear code over [`GaloisRing`](../../../math/algebra/str/GaloisRing.md) `r` generated by `rows`.

### <a name="val-fromparitycheckzn"></a>`FromParityCheckZn`

```sml
val FromParityCheckZn : Zn.ring * IntMat.t -> code
```

`FromParityCheckZn (r, h)` builds `{c : c * h^T = 0}` over [`Zn`](../../../math/algebra/str/Zn.md) ring `r`.

### <a name="val-fromparitycheckgr"></a>`FromParityCheckGR`

```sml
val FromParityCheckGR : GaloisRing.ring * GaloisRing.elt MatCtx.mat -> code
```

`FromParityCheckGR (r, h)` builds `{c : c * h^T = 0}` over [`GaloisRing`](../../../math/algebra/str/GaloisRing.md) `r`.

### <a name="val-alphabetring"></a>`AlphabetRing`

```sml
val AlphabetRing : code -> ring_kind
```

`AlphabetRing c` returns the underlying [`ring_kind`](#type-ring_kind) of `c`.

### <a name="val-ringorder"></a>`RingOrder`

```sml
val RingOrder : code -> IntInf.int
```

`RingOrder c` returns `|R|`.

### <a name="val-length"></a>`Length`

```sml
val Length : code -> int
```

`Length c` returns the block length `n`.

### <a name="val-numberofgenerators"></a>`NumberOfGenerators`

```sml
val NumberOfGenerators : code -> int
```

`NumberOfGenerators c` returns the row count of the canonical row-Howell generator matrix.

### <a name="val-cardinality"></a>`Cardinality`

```sml
val Cardinality : code -> IntInf.int
```

`Cardinality c` returns the exact codeword count `|C|`.

### <a name="val-generatormatrix"></a>`GeneratorMatrix`

```sml
val GeneratorMatrix : code -> elem MatCtx.mat
```

`GeneratorMatrix c` returns the canonical row-Howell generator matrix.

### <a name="val-paritycheckmatrix"></a>`ParityCheckMatrix`

```sml
val ParityCheckMatrix : code -> elem MatCtx.mat
```

`ParityCheckMatrix c` returns the canonical row-Howell parity-check matrix.

### <a name="val-equal"></a>`Equal`

```sml
val Equal : code * code -> bool
```

`Equal (c1, c2)` tests equality of ring codes `c1` and `c2`.

### <a name="val-issubcode"></a>`IsSubcode`

```sml
val IsSubcode : code * code -> bool
```

`IsSubcode (sub, sup)` returns `true` iff `sub <= sup`.

### <a name="val-member"></a>`Member`

```sml
val Member : code * codeword -> bool
```

`Member (c, v)` tests whether `v` belongs to `c`.

### <a name="val-dual"></a>`Dual`

```sml
val Dual : code -> code
```

`Dual c` returns the orthogonal dual code `C^perp`.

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

### <a name="val-codewords"></a>`Codewords`

```sml
val Codewords : CodeBudget.t -> code -> codeword list
```

`Codewords bdg c` enumerates all codewords of `c` within `bdg`.

### <a name="val-hammingweight"></a>`HammingWeight`

```sml
val HammingWeight : codeword -> int
```

`HammingWeight v` returns the Hamming weight of `v`.

### <a name="val-leeweight"></a>`LeeWeight`

```sml
val LeeWeight : ring_kind * codeword -> int
```

`LeeWeight (rk, v)` returns the Lee weight of `v` over `rk`.

### <a name="val-euclideanweight"></a>`EuclideanWeight`

```sml
val EuclideanWeight : ring_kind * codeword -> int
```

`EuclideanWeight (rk, v)` returns the Euclidean weight of `v` over `rk`.

### <a name="val-weightdistribution"></a>`WeightDistribution`

```sml
val WeightDistribution : CodeBudget.t -> code -> weight_dist
```

`WeightDistribution bdg c` computes the exact Hamming weight distribution of `c`.

### <a name="val-leeweightdistribution"></a>`LeeWeightDistribution`

```sml
val LeeWeightDistribution : CodeBudget.t -> code -> weight_dist
```

`LeeWeightDistribution bdg c` computes the exact Lee weight distribution of `c`.

### <a name="val-euclideanweightdistribution"></a>`EuclideanWeightDistribution`

```sml
val EuclideanWeightDistribution : CodeBudget.t -> code -> weight_dist
```

`EuclideanWeightDistribution bdg c` computes the exact Euclidean weight distribution of `c`.

### <a name="val-minimumweight"></a>`MinimumWeight`

```sml
val MinimumWeight : CodeBudget.t -> code -> int
```

`MinimumWeight bdg c` returns the exact minimum nonzero Hamming weight of `c`.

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

### <a name="val-completeweightenumerator"></a>`CompleteWeightEnumerator`

```sml
val CompleteWeightEnumerator : CodeBudget.t -> code -> complete_weight_enum
```

`CompleteWeightEnumerator bdg c` computes the exact complete weight enumerator of `c`.

### <a name="val-macwilliamstransform"></a>`MacWilliamsTransform`

```sml
val MacWilliamsTransform : {ringOrder : IntInf.int, length : int, card : IntInf.int, weightDist : weight_dist} -> weight_dist
```

`MacWilliamsTransform spec` transforms a Hamming weight distribution over a Frobenius ring.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-macwilliamstransform.ringorder"></a>`ringOrder` | `IntInf.int` |  |
| <a name="fld-macwilliamstransform.length"></a>`length` | `int` |  |
| <a name="fld-macwilliamstransform.card"></a>`card` | `IntInf.int` |  |
| <a name="fld-macwilliamstransform.weightdist"></a>`weightDist` | `weight_dist` |  |

### <a name="val-verifymacwilliamscomplete"></a>`VerifyMacWilliamsComplete`

```sml
val VerifyMacWilliamsComplete : CodeBudget.t -> code * code -> bool
```

`VerifyMacWilliamsComplete bdg (c, cDual)` certifies the exact complete MacWilliams identity over `Z/mZ`.

---

<sub>Generated by runedoc from lib/compat/magma/discrete/magma\_code\_lp\_sig.sml; do not edit.</sub>
