# signature RING_CODE

[Coding Theory](../README.md) &rsaquo; Mathematics &rsaquo; **RING_CODE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 36 of 36 entries documented |
| Tests | not listed |
| Source | [lib/math/code/ring\_code\_sig.sml](../../../../../lib/math/code/ring_code_sig.sml) |

## Synopsis

```sml
signature RING_CODE
structure RingCode :> RING_CODE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`RingCode`](../str/RingCode.md) | Linear codes over finite integer residue rings `Zn` (`Z/mZ`) and finite Galois rings `GaloisRing` (`GR(p^k, r)`), with canonical row-Howell normal forms, exact cardinalities, dual codes, Hamming/Lee/Euclidean weight distributions, complete weight enumerators, and MacWilliams identities (Magma V2.30 Chapter `H168`). | [lib/math/code/ring\_code.sml](../../../../../lib/math/code/ring_code.sml) |

Linear codes over finite integer residue rings [`Zn`](../../algebra/str/Zn.md) (`Z/mZ`) and finite
Galois rings [`GaloisRing`](../../algebra/str/GaloisRing.md) (`GR(p^k, r)`), with canonical row-Howell normal
forms, exact cardinalities, dual codes, Hamming/Lee/Euclidean weight
distributions, complete weight enumerators, and MacWilliams identities
(Magma V2.30 Chapter `H168`).

**Equivalents** Magma V2.30 `H168`, `LinearCode`, `StandardForm`,
`GeneratorMatrix`, `ParityCheckMatrix`, `Dual`, `WeightDistribution`,
`LeeWeightDistribution`, `EuclideanWeightDistribution`,
`CompleteWeightEnumerator`, `MacWilliamsTransform`.

## Contents

[Types](#types) &middot;
[Construction](#construction) &middot;
[Inspection, Howell standard form, and duality](#inspection-howell-standard-form-and-duality) &middot;
[Weights, enumerators, and MacWilliams identities](#weights-enumerators-and-macwilliams-identities)

## Interface

<pre>
signature RING_CODE =
sig
  datatype <a href="#type-ring_kind">ring_kind</a> =
      <a href="#con-overzn">OverZn</a> of Zn.ring
    | <a href="#con-overgr">OverGR</a> of GaloisRing.ring
  datatype <a href="#type-elem">elem</a> =
      <a href="#con-znelem">ZnElem</a> of Zn.elem
    | <a href="#con-grelem">GRElem</a> of GaloisRing.elt
  type <a href="#type-codeword">codeword</a> = elem vector
  type <a href="#type-t">t</a>
  type <a href="#type-weight_dist">weight_dist</a> = (int * IntInf.int) list
  type <a href="#type-complete_weight_enum">complete_weight_enum</a> = {
    <a href="#fld-complete_weight_enum.elements">elements</a> : elem vector,
    <a href="#fld-complete_weight_enum.terms">terms</a> : (int vector * IntInf.int) list
  }
  val <a href="#val-fromznmatrix">fromZnMatrix</a> : Zn.ring * IntMat.t -&gt; t
  val <a href="#val-fromgrmatrix">fromGRMatrix</a> : GaloisRing.ring * GaloisRing.elt MatCtx.mat -&gt; t
  val <a href="#val-fromparitycheckzn">fromParityCheckZn</a> : Zn.ring * IntMat.t -&gt; t
  val <a href="#val-fromparitycheckgr">fromParityCheckGR</a> : GaloisRing.ring * GaloisRing.elt MatCtx.mat -&gt; t
  val <a href="#val-ring">ring</a> : t -&gt; ring_kind
  val <a href="#val-ringorder">ringOrder</a> : t -&gt; IntInf.int
  val <a href="#val-length">length</a> : t -&gt; int
  val <a href="#val-numgenerators">numGenerators</a> : t -&gt; int
  val <a href="#val-cardinality">cardinality</a> : t -&gt; IntInf.int
  val <a href="#val-howellmatrix">howellMatrix</a> : t -&gt; elem MatCtx.mat
  val <a href="#val-paritycheckmatrix">parityCheckMatrix</a> : t -&gt; elem MatCtx.mat
  val <a href="#val-equal">equal</a> : t * t -&gt; bool
  val <a href="#val-issubcode">isSubcode</a> : t * t -&gt; bool
  val <a href="#val-member">member</a> : t * codeword -&gt; bool
  val <a href="#val-dual">dual</a> : t -&gt; t
  val <a href="#val-isselforthogonal">isSelfOrthogonal</a> : t -&gt; bool
  val <a href="#val-isselfdual">isSelfDual</a> : t -&gt; bool
  val <a href="#val-codewords">codewords</a> : CodeBudget.t -&gt; t -&gt; codeword list
  val <a href="#val-hammingweight">hammingWeight</a> : codeword -&gt; int
  val <a href="#val-leeweight">leeWeight</a> : ring_kind * codeword -&gt; int
  val <a href="#val-euclideanweight">euclideanWeight</a> : ring_kind * codeword -&gt; int
  val <a href="#val-hammingweightdistribution">hammingWeightDistribution</a> : CodeBudget.t -&gt; t -&gt; weight_dist
  val <a href="#val-leeweightdistribution">leeWeightDistribution</a> : CodeBudget.t -&gt; t -&gt; weight_dist
  val <a href="#val-euclideanweightdistribution">euclideanWeightDistribution</a> : CodeBudget.t -&gt; t -&gt; weight_dist
  val <a href="#val-minimumhammingweight">minimumHammingWeight</a> : CodeBudget.t -&gt; t -&gt; int
  val <a href="#val-minimumleeweight">minimumLeeWeight</a> : CodeBudget.t -&gt; t -&gt; int
  val <a href="#val-minimumeuclideanweight">minimumEuclideanWeight</a> : CodeBudget.t -&gt; t -&gt; int
  val <a href="#val-completeweightenumerator">completeWeightEnumerator</a> : CodeBudget.t -&gt; t -&gt; complete_weight_enum
  val <a href="#val-macwilliamshamming">macWilliamsHamming</a> : {<a href="#fld-macwilliamshamming.ringorder">ringOrder</a> : IntInf.int, <a href="#fld-macwilliamshamming.length">length</a> : int, <a href="#fld-macwilliamshamming.card">card</a> : IntInf.int, <a href="#fld-macwilliamshamming.weightdist">weightDist</a> : weight_dist} -&gt; weight_dist
  val <a href="#val-verifymacwilliamscomplete">verifyMacWilliamsComplete</a> : CodeBudget.t -&gt; t * t -&gt; bool
end
</pre>

## Types

### <a name="type-ring_kind"></a>`ring_kind`

```sml
datatype ring_kind =
    OverZn of Zn.ring
  | OverGR of GaloisRing.ring
```

Underlying finite commutative ring descriptor: either `Z/mZ` or `GR(p^k, r)`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-overzn"></a>`OverZn` | `Zn.ring` | Integer residue ring `Z/mZ` (`m >= 2`). |
| <a name="con-overgr"></a>`OverGR` | `GaloisRing.ring` | Finite Galois ring `GR(p^k, r)`. |

### <a name="type-elem"></a>`elem`

```sml
datatype elem =
    ZnElem of Zn.elem
  | GRElem of GaloisRing.elt
```

Unified ring element tagged by its carrier ring.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-znelem"></a>`ZnElem` | `Zn.elem` | Element of `Z/mZ`. |
| <a name="con-grelem"></a>`GRElem` | `GaloisRing.elt` | Element of `GR(p^k, r)`. |

### <a name="type-codeword"></a>`codeword`

```sml
type codeword = elem vector
```

Row-vector codeword of length `n` over [`elem`](#type-elem).

### <a name="type-t"></a>`t`

```sml
type t
```

Immutable linear code over `Z/mZ` or `GR(p^k, r)`, stored in canonical row-Howell form.

### <a name="type-weight_dist"></a>`weight_dist`

```sml
type weight_dist = (int * IntInf.int) list
```

Sorted ascending list of `(weight, count)` pairs with `count > 0`.

### <a name="type-complete_weight_enum"></a>`complete_weight_enum`

```sml
type complete_weight_enum = {
  elements : elem vector,
  terms : (int vector * IntInf.int) list
}
```

Complete weight enumerator mapping composition vectors (counts of each ordered ring element) to multiplicities.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-complete_weight_enum.elements"></a>`elements` | `elem vector` | Canonical enumeration `[a_0, ..., a_{M-1}]` of ring elements (`a_0 = 0`). |
| <a name="fld-complete_weight_enum.terms"></a>`terms` | `(int vector * IntInf.int) list` | Sorted `(composition, count)` entries with `sum comp = length`. |

## Construction

### <a name="val-fromznmatrix"></a>`fromZnMatrix`

```sml
val fromZnMatrix : Zn.ring * IntMat.t -> t
```

`fromZnMatrix (r, m)` builds the linear code over [`Zn`](../../algebra/str/Zn.md) ring `r` generated by rows of integer matrix `m`.

Computes the unique canonical row-Howell normal form modulo `Zn.modulus r`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `Zn.modulus r < 2` or `Budget` if oversized.

**Equivalents** Magma V2.30 `LinearCode` over `Z/mZ`.

### <a name="val-fromgrmatrix"></a>`fromGRMatrix`

```sml
val fromGRMatrix : GaloisRing.ring * GaloisRing.elt MatCtx.mat -> t
```

`fromGRMatrix (r, rows)` builds the linear code over [`GaloisRing`](../../algebra/str/GaloisRing.md) `r` generated by `rows` in canonical row-Howell form.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` on ragged rows or `Budget` if oversized.

**Equivalents** Magma V2.30 `LinearCode` over [`GaloisRing`](../../algebra/str/GaloisRing.md).

### <a name="val-fromparitycheckzn"></a>`fromParityCheckZn`

```sml
val fromParityCheckZn : Zn.ring * IntMat.t -> t
```

`fromParityCheckZn (r, h)` builds `{c in (Z/mZ)^n : c * h^T = 0 (mod m)}` over [`Zn`](../../algebra/str/Zn.md) ring `r`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `Zn.modulus r < 2`.

### <a name="val-fromparitycheckgr"></a>`fromParityCheckGR`

```sml
val fromParityCheckGR : GaloisRing.ring * GaloisRing.elt MatCtx.mat -> t
```

`fromParityCheckGR (r, h)` builds `{c in GR^n : c * h^T = 0}` over [`GaloisRing`](../../algebra/str/GaloisRing.md) `r`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` on ragged rows.

## Inspection, Howell standard form, and duality

### <a name="val-ring"></a>`ring`

```sml
val ring : t -> ring_kind
```

`ring c` returns the underlying [`ring_kind`](#type-ring_kind) of `c`.

### <a name="val-ringorder"></a>`ringOrder`

```sml
val ringOrder : t -> IntInf.int
```

`ringOrder c` returns the cardinality `|R|` of the alphabet ring.

### <a name="val-length"></a>`length`

```sml
val length : t -> int
```

`length c` returns the block length `n` of `c`.

### <a name="val-numgenerators"></a>`numGenerators`

```sml
val numGenerators : t -> int
```

`numGenerators c` returns the number of rows in the canonical row-Howell generator matrix of `c`.

### <a name="val-cardinality"></a>`cardinality`

```sml
val cardinality : t -> IntInf.int
```

`cardinality c` returns the exact codeword count `|C|` computed directly from row-Howell pivots.

**Equivalents** Magma V2.30 `#`.

### <a name="val-howellmatrix"></a>`howellMatrix`

```sml
val howellMatrix : t -> elem MatCtx.mat
```

`howellMatrix c` returns the canonical row-Howell generator matrix of `c`.

**Equivalents** Magma V2.30 `GeneratorMatrix`, `StandardForm`.

### <a name="val-paritycheckmatrix"></a>`parityCheckMatrix`

```sml
val parityCheckMatrix : t -> elem MatCtx.mat
```

`parityCheckMatrix c` returns the canonical row-Howell parity-check matrix `H` (`G * H^T = 0`).

**Equivalents** Magma V2.30 `ParityCheckMatrix`.

### <a name="val-equal"></a>`equal`

```sml
val equal : t * t -> bool
```

`equal (c1, c2)` tests whether `c1` and `c2` are identical codes over the same ring.

### <a name="val-issubcode"></a>`isSubcode`

```sml
val isSubcode : t * t -> bool
```

`isSubcode (sub, sup)` returns `true` iff every codeword of `sub` lies in `sup`.

### <a name="val-member"></a>`member`

```sml
val member : t * codeword -> bool
```

`member (c, v)` tests whether row vector `v` belongs to `c`.

### <a name="val-dual"></a>`dual`

```sml
val dual : t -> t
```

`dual c` computes the exact orthogonal dual code `C^perp = {v : v * G^T = 0}` over the same ring.

Satisfies `|C| * |C^perp| = |R|^n` and `dual (dual c) = c`.

**Equivalents** Magma V2.30 `Dual`.

### <a name="val-isselforthogonal"></a>`isSelfOrthogonal`

```sml
val isSelfOrthogonal : t -> bool
```

`isSelfOrthogonal c` returns `true` iff `C <= C^perp`.

### <a name="val-isselfdual"></a>`isSelfDual`

```sml
val isSelfDual : t -> bool
```

`isSelfDual c` returns `true` iff `C = C^perp`.

### <a name="val-codewords"></a>`codewords`

```sml
val codewords : CodeBudget.t -> t -> codeword list
```

`codewords bdg c` enumerates all `|C|` codewords of `c` without duplicates.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if `cardinality c` exceeds `#maxCodewords bdg`.

## Weights, enumerators, and MacWilliams identities

### <a name="val-hammingweight"></a>`hammingWeight`

```sml
val hammingWeight : codeword -> int
```

`hammingWeight v` returns the Hamming weight (number of nonzero entries) of `v`.

### <a name="val-leeweight"></a>`leeWeight`

```sml
val leeWeight : ring_kind * codeword -> int
```

`leeWeight (rk, v)` returns the Lee weight of `v` over `rk` (`sum min(a, m - a)` on `Z/mZ` or coefficient sum on `GR`).

### <a name="val-euclideanweight"></a>`euclideanWeight`

```sml
val euclideanWeight : ring_kind * codeword -> int
```

`euclideanWeight (rk, v)` returns the Euclidean weight of `v` over `rk` (`sum min(a, m - a)^2`).

### <a name="val-hammingweightdistribution"></a>`hammingWeightDistribution`

```sml
val hammingWeightDistribution : CodeBudget.t -> t -> weight_dist
```

`hammingWeightDistribution bdg c` computes the exact Hamming weight distribution of `c` (using MacWilliams via dual when smaller).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if `min(|C|, |C^perp|)` exceeds `#maxCodewords bdg`.

**Equivalents** Magma V2.30 `WeightDistribution`.

### <a name="val-leeweightdistribution"></a>`leeWeightDistribution`

```sml
val leeWeightDistribution : CodeBudget.t -> t -> weight_dist
```

`leeWeightDistribution bdg c` computes the exact Lee weight distribution of `c`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if `cardinality c` exceeds `#maxCodewords bdg`.

**Equivalents** Magma V2.30 `LeeWeightDistribution`.

### <a name="val-euclideanweightdistribution"></a>`euclideanWeightDistribution`

```sml
val euclideanWeightDistribution : CodeBudget.t -> t -> weight_dist
```

`euclideanWeightDistribution bdg c` computes the exact Euclidean weight distribution of `c`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if `cardinality c` exceeds `#maxCodewords bdg`.

**Equivalents** Magma V2.30 `EuclideanWeightDistribution`.

### <a name="val-minimumhammingweight"></a>`minimumHammingWeight`

```sml
val minimumHammingWeight : CodeBudget.t -> t -> int
```

`minimumHammingWeight bdg c` computes the exact minimum nonzero Hamming weight of `c` (`0` if `|C| = 1`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if `min(|C|, |C^perp|)` exceeds `#maxCodewords bdg`.

### <a name="val-minimumleeweight"></a>`minimumLeeWeight`

```sml
val minimumLeeWeight : CodeBudget.t -> t -> int
```

`minimumLeeWeight bdg c` computes the exact minimum nonzero Lee weight of `c` (`0` if `|C| = 1`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if `cardinality c` exceeds `#maxCodewords bdg`.

### <a name="val-minimumeuclideanweight"></a>`minimumEuclideanWeight`

```sml
val minimumEuclideanWeight : CodeBudget.t -> t -> int
```

`minimumEuclideanWeight bdg c` computes the exact minimum nonzero Euclidean weight of `c` (`0` if `|C| = 1`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if `cardinality c` exceeds `#maxCodewords bdg`.

### <a name="val-completeweightenumerator"></a>`completeWeightEnumerator`

```sml
val completeWeightEnumerator : CodeBudget.t -> t -> complete_weight_enum
```

`completeWeightEnumerator bdg c` computes the exact complete weight enumerator of `c`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if `cardinality c` or `ringOrder c` exceeds budget.

**Equivalents** Magma V2.30 `CompleteWeightEnumerator`.

### <a name="val-macwilliamshamming"></a>`macWilliamsHamming`

```sml
val macWilliamsHamming : {ringOrder : IntInf.int, length : int, card : IntInf.int, weightDist : weight_dist} -> weight_dist
```

`macWilliamsHamming spec` transforms a Hamming weight distribution over a finite Frobenius ring of order [`ringOrder`](#val-ringorder) to its dual.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if parameters are invalid or results are non-integral.

**Equivalents** Magma V2.30 `MacWilliamsTransform`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-macwilliamshamming.ringorder"></a>`ringOrder` | `IntInf.int` |  |
| <a name="fld-macwilliamshamming.length"></a>`length` | `int` |  |
| <a name="fld-macwilliamshamming.card"></a>`card` | `IntInf.int` |  |
| <a name="fld-macwilliamshamming.weightdist"></a>`weightDist` | `weight_dist` |  |

### <a name="val-verifymacwilliamscomplete"></a>`verifyMacWilliamsComplete`

```sml
val verifyMacWilliamsComplete : CodeBudget.t -> t * t -> bool
```

`verifyMacWilliamsComplete bdg (c, cDual)` verifies the exact character-sum MacWilliams identity between `c` and `cDual` over `Z/mZ`.

Uses exact arithmetic in `Z[t]/(Phi_m(t))` with zero floating-point rounding.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `c` is not over `Z/mZ`, or `Budget` if sizes exceed `bdg`.

---

<sub>Generated by runedoc from lib/math/code/ring\_code\_sig.sml; do not edit.</sub>
