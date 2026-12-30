# signature Z4_CODE

[Coding Theory](../README.md) &rsaquo; Mathematics &rsaquo; **Z4_CODE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 41 of 41 entries documented |
| Tests | not listed |
| Source | [lib/math/code/z4\_code\_sig.sml](../../../../../lib/math/code/z4_code_sig.sml) |

## Synopsis

```sml
signature Z4_CODE
structure Z4Code :> Z4_CODE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Z4Code`](../str/Z4Code.md) | Linear codes over `Z_4 = Z/4Z`: type `(k1, k2)` standard form, dual codes, exact Gray map isometry `Z_4^n -> F_2^(2n)`, Lee/Euclidean/symmetrized weight enumerators, Octacode (Nordstrom-Robinson), Kerdock, Preparata, `Z_4`\-Reed-Muller, and `Z_4`\-Hadamard constructions, and nauty automorphism groups (Magma V2.30 Chapter `H169`). | [lib/math/code/z4\_code.sml](../../../../../lib/math/code/z4_code.sml) |

Linear codes over `Z_4 = Z/4Z`: type `(k1, k2)` standard form, dual codes,
exact Gray map isometry `Z_4^n -> F_2^(2n)`, Lee/Euclidean/symmetrized
weight enumerators, Octacode (Nordstrom-Robinson), Kerdock, Preparata,
`Z_4`\-Reed-Muller, and `Z_4`\-Hadamard constructions, and nauty automorphism
groups (Magma V2.30 Chapter `H169`).

**Equivalents** Magma V2.30 `H169`, `LinearCode`, `Z4Type`, `StandardForm`,
`Dual`, `GrayMap`, `HasLinearGrayMapImage`, `LeeWeight`, `LeeDistance`,
`LeeWeightDistribution`, `LeeWeightEnumerator`, `EuclideanWeight`,
`SymmetrizedWeightEnumerator`, `Octacode`, `KerdockCode`, `PreparataCode`,
`ReedMullerCodeZ4`, `HadamardCodeZ4`, `PermutationGroup`,
`AutomorphismGroup`.

## Contents

[Types](#types) &middot;
[Construction and standard form](#construction-and-standard-form) &middot;
[Gray map and weight enumerators](#gray-map-and-weight-enumerators) &middot;
[Classical Z\_4 code families](#classical-z4-code-families) &middot;
[Automorphism groups via nauty](#automorphism-groups-via-nauty)

## Interface

<pre>
signature Z4_CODE =
sig
  type <a href="#type-t">t</a>
  type <a href="#type-codeword">codeword</a> = int vector
  type <a href="#type-weight_dist">weight_dist</a> = (int * IntInf.int) list
  type <a href="#type-swe_term">swe_term</a> = {
    <a href="#fld-swe_term.n0">n0</a> : int,
    <a href="#fld-swe_term.n13">n13</a> : int,
    <a href="#fld-swe_term.n2">n2</a> : int,
    <a href="#fld-swe_term.count">count</a> : IntInf.int
  }
  type <a href="#type-standard_form">standard_form</a> = {
    <a href="#fld-standard_form.code">code</a> : t,
    <a href="#fld-standard_form.perm">perm</a> : Perm.t,
    <a href="#fld-standard_form.k1">k1</a> : int,
    <a href="#fld-standard_form.k2">k2</a> : int,
    <a href="#fld-standard_form.generator">generator</a> : IntMat.t
  }
  type <a href="#type-aut_group">aut_group</a> = {
    <a href="#fld-aut_group.generators">generators</a> : Perm.t list,
    <a href="#fld-aut_group.order">order</a> : IntInf.int,
    <a href="#fld-aut_group.orbits">orbits</a> : int list list
  }
  val <a href="#val-fromgeneratormatrix">fromGeneratorMatrix</a> : IntMat.t -&gt; t
  val <a href="#val-fromparitycheckmatrix">fromParityCheckMatrix</a> : IntMat.t -&gt; t
  val <a href="#val-length">length</a> : t -&gt; int
  val <a href="#val-z4type">z4Type</a> : t -&gt; int * int
  val <a href="#val-cardinality">cardinality</a> : t -&gt; IntInf.int
  val <a href="#val-generatormatrix">generatorMatrix</a> : t -&gt; IntMat.t
  val <a href="#val-paritycheckmatrix">parityCheckMatrix</a> : t -&gt; IntMat.t
  val <a href="#val-standardform">standardForm</a> : t -&gt; standard_form
  val <a href="#val-dual">dual</a> : t -&gt; t
  val <a href="#val-equal">equal</a> : t * t -&gt; bool
  val <a href="#val-isselforthogonal">isSelfOrthogonal</a> : t -&gt; bool
  val <a href="#val-isselfdual">isSelfDual</a> : t -&gt; bool
  val <a href="#val-member">member</a> : t * codeword -&gt; bool
  val <a href="#val-codewords">codewords</a> : CodeBudget.t -&gt; t -&gt; codeword list
  val <a href="#val-graymap">grayMap</a> : codeword -&gt; bool vector
  val <a href="#val-grayinverse">grayInverse</a> : bool vector -&gt; codeword
  val <a href="#val-grayimage">grayImage</a> : CodeBudget.t -&gt; t -&gt; bool vector list
  val <a href="#val-haslineargrayimage">hasLinearGrayImage</a> : t -&gt; bool
  val <a href="#val-leeweight">leeWeight</a> : codeword -&gt; int
  val <a href="#val-leedistance">leeDistance</a> : codeword * codeword -&gt; int
  val <a href="#val-euclideanweight">euclideanWeight</a> : codeword -&gt; int
  val <a href="#val-leeweightdistribution">leeWeightDistribution</a> : CodeBudget.t -&gt; t -&gt; weight_dist
  val <a href="#val-leeweightenumerator">leeWeightEnumerator</a> : CodeBudget.t -&gt; t -&gt; IntPoly.t
  val <a href="#val-euclideanweightdistribution">euclideanWeightDistribution</a> : CodeBudget.t -&gt; t -&gt; weight_dist
  val <a href="#val-symmetrizedweightenumerator">symmetrizedWeightEnumerator</a> : CodeBudget.t -&gt; t -&gt; swe_term list
  val <a href="#val-macwilliamslee">macWilliamsLee</a> : {<a href="#fld-macwilliamslee.length">length</a> : int, <a href="#fld-macwilliamslee.card">card</a> : IntInf.int, <a href="#fld-macwilliamslee.leedist">leeDist</a> : weight_dist} -&gt; weight_dist
  val <a href="#val-minimumleeweight">minimumLeeWeight</a> : CodeBudget.t -&gt; t -&gt; int
  val <a href="#val-minimumeuclideanweight">minimumEuclideanWeight</a> : CodeBudget.t -&gt; t -&gt; int
  val <a href="#val-octacode">octacode</a> : unit -&gt; t
  val <a href="#val-kerdockcode">kerdockCode</a> : int -&gt; t
  val <a href="#val-preparatacode">preparataCode</a> : int -&gt; t
  val <a href="#val-reedmullerz4">reedMullerZ4</a> : int * int -&gt; t
  val <a href="#val-hadamardz4">hadamardZ4</a> : int * int -&gt; t
  val <a href="#val-permutationautomorphismgroup">permutationAutomorphismGroup</a> : CodeBudget.t -&gt; t -&gt; aut_group
  val <a href="#val-monomialautomorphismgroup">monomialAutomorphismGroup</a> : CodeBudget.t -&gt; t -&gt; aut_group
end
</pre>

## Types

### <a name="type-t"></a>`t`

```sml
type t
```

Immutable linear code of length `n` over `Z_4`, stored in canonical row-Howell form.

### <a name="type-codeword"></a>`codeword`

```sml
type codeword = int vector
```

Codeword vector over `Z_4` with canonical entries in `{0, 1, 2, 3}`.

### <a name="type-weight_dist"></a>`weight_dist`

```sml
type weight_dist = (int * IntInf.int) list
```

Sorted ascending `(weight, count)` distribution with `count > 0`.

### <a name="type-swe_term"></a>`swe_term`

```sml
type swe_term = {
  n0 : int,
  n13 : int,
  n2 : int,
  count : IntInf.int
}
```

Symmetrized weight enumerator term `(n0, n13, n2, count)` counting `0`, `{1, 3}`, and `2` entries.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-swe_term.n0"></a>`n0` | `int` | Number of `0` coordinates. |
| <a name="fld-swe_term.n13"></a>`n13` | `int` | Number of `1` or `3` coordinates. |
| <a name="fld-swe_term.n2"></a>`n2` | `int` | Number of `2` coordinates. |
| <a name="fld-swe_term.count"></a>`count` | `IntInf.int` | Multiplicity of codewords with this `(n0, n13, n2)` profile. |

### <a name="type-standard_form"></a>`standard_form`

```sml
type standard_form = {
  code : t,
  perm : Perm.t,
  k1 : int,
  k2 : int,
  generator : IntMat.t
}
```

Systematic `(k1, k2)` standard-form presentation under column permutation `perm`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-standard_form.code"></a>`code` | `t` | Equivalent `Z_4` code in systematic `(k1, k2)` block form. |
| <a name="fld-standard_form.perm"></a>`perm` | `Perm.t` | 1-based right-action column permutation `c -> code`. |
| <a name="fld-standard_form.k1"></a>`k1` | `int` | Number of order-4 generator rows (`I_{k1}` block). |
| <a name="fld-standard_form.k2"></a>`k2` | `int` | Number of order-2 generator rows (`2 * I_{k2}` block). |
| <a name="fld-standard_form.generator"></a>`generator` | `IntMat.t` | Systematic `(k1 + k2)`\-by-`n` generator matrix over `{0, 1, 2, 3}`. |

### <a name="type-aut_group"></a>`aut_group`

```sml
type aut_group = {
  generators : Perm.t list,
  order : IntInf.int,
  orbits : int list list
}
```

Automorphism group summary computed via [`GraphIso.canonicalNauty`](../../../graph/sig/GRAPH_ISO.md#val-canonicalnauty) using right-action [`Perm.t`](../../algebra/sig/PERM.md#type-t) generators.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-aut_group.generators"></a>`generators` | `Perm.t list` | Right-action generators on `1..n` (permutation) or `1..2n` (signed monomial). |
| <a name="fld-aut_group.order"></a>`order` | `IntInf.int` | Exact automorphism group order. |
| <a name="fld-aut_group.orbits"></a>`orbits` | `int list list` | Disjoint orbits of the generator action. |

## Construction and standard form

### <a name="val-fromgeneratormatrix"></a>`fromGeneratorMatrix`

```sml
val fromGeneratorMatrix : IntMat.t -> t
```

`fromGeneratorMatrix g` builds the `Z_4`\-linear code generated by rows of `g` reduced modulo `4`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if dimensions exceed [`MathBudget.default`](../../algebra/sig/MATH_BUDGET.md#val-default).

**Equivalents** Magma V2.30 `LinearCode` over `Z_4`.

### <a name="val-fromparitycheckmatrix"></a>`fromParityCheckMatrix`

```sml
val fromParityCheckMatrix : IntMat.t -> t
```

`fromParityCheckMatrix h` builds `{c in Z_4^n : c * h^T = 0 (mod 4)}`.

**Equivalents** Magma V2.30 `LinearCode` (from parity check over `Z_4`).

### <a name="val-length"></a>`length`

```sml
val length : t -> int
```

`length c` returns the block length `n` of `c`.

### <a name="val-z4type"></a>`z4Type`

```sml
val z4Type : t -> int * int
```

`z4Type c` returns `(k1, k2)` where `|C| = 4^k1 * 2^k2`.

**Equivalents** Magma V2.30 `Z4Type`.

### <a name="val-cardinality"></a>`cardinality`

```sml
val cardinality : t -> IntInf.int
```

`cardinality c` returns `4^k1 * 2^k2`.

### <a name="val-generatormatrix"></a>`generatorMatrix`

```sml
val generatorMatrix : t -> IntMat.t
```

`generatorMatrix c` returns the canonical row-Howell generator matrix over `{0, 1, 2, 3}`.

### <a name="val-paritycheckmatrix"></a>`parityCheckMatrix`

```sml
val parityCheckMatrix : t -> IntMat.t
```

`parityCheckMatrix c` returns the canonical row-Howell parity-check matrix `H` (`G * H^T = 0 mod 4`).

### <a name="val-standardform"></a>`standardForm`

```sml
val standardForm : t -> standard_form
```

`standardForm c` permutes columns into Hammons-Kumar systematic `(k1, k2)` standard form.

**Equivalents** Magma V2.30 `StandardForm`.

### <a name="val-dual"></a>`dual`

```sml
val dual : t -> t
```

`dual c` returns the `Z_4`\-orthogonal dual code `C^perp = {v : v * G^T = 0 (mod 4)}`.

**Equivalents** Magma V2.30 `Dual`.

### <a name="val-equal"></a>`equal`

```sml
val equal : t * t -> bool
```

`equal (c1, c2)` tests whether `c1` and `c2` are the exact same `Z_4` code.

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

### <a name="val-member"></a>`member`

```sml
val member : t * codeword -> bool
```

`member (c, v)` tests whether `v` (reduced modulo `4`) belongs to `c`.

### <a name="val-codewords"></a>`codewords`

```sml
val codewords : CodeBudget.t -> t -> codeword list
```

`codewords bdg c` enumerates all `4^k1 * 2^k2` codewords of `c`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if `cardinality c` exceeds `#maxCodewords bdg`.

## Gray map and weight enumerators

### <a name="val-graymap"></a>`grayMap`

```sml
val grayMap : codeword -> bool vector
```

`grayMap v` applies the exact Gray isometry `0->00, 1->01, 2->11, 3->10` from `Z_4^n` to `F_2^(2n)`.

**Equivalents** Magma V2.30 `GrayMap`.

### <a name="val-grayinverse"></a>`grayInverse`

```sml
val grayInverse : bool vector -> codeword
```

`grayInverse b` applies the inverse Gray map from `F_2^(2n)` back to `Z_4^n`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if `Vector.length b` is odd.

### <a name="val-grayimage"></a>`grayImage`

```sml
val grayImage : CodeBudget.t -> t -> bool vector list
```

`grayImage bdg c` returns the binary Gray image `{grayMap v : v in c}` of length `2n` and size `|C|`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if `cardinality c` exceeds `#maxCodewords bdg`.

**Equivalents** Magma V2.30 `GrayMapImage`.

### <a name="val-haslineargrayimage"></a>`hasLinearGrayImage`

```sml
val hasLinearGrayImage : t -> bool
```

`hasLinearGrayImage c` tests in polynomial time whether `grayImage c` is a binary linear code.

Holds iff `2 * (g_i * g_j) in c` for all generator pairs `(g_i, g_j)` (Hammons et al. Theorem 5).

**Equivalents** Magma V2.30 `HasLinearGrayMapImage`.

### <a name="val-leeweight"></a>`leeWeight`

```sml
val leeWeight : codeword -> int
```

`leeWeight v` returns the Lee weight of `v` (`0->0, 1->1, 2->2, 3->1`).

**Equivalents** Magma V2.30 `LeeWeight`.

### <a name="val-leedistance"></a>`leeDistance`

```sml
val leeDistance : codeword * codeword -> int
```

`leeDistance (u, v)` returns `leeWeight (u - v mod 4)`, matching `hammingDistance (grayMap u, grayMap v)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if lengths differ.

**Equivalents** Magma V2.30 `LeeDistance`.

### <a name="val-euclideanweight"></a>`euclideanWeight`

```sml
val euclideanWeight : codeword -> int
```

`euclideanWeight v` returns the Euclidean weight of `v` (`0->0, 1->1, 2->4, 3->1`).

**Equivalents** Magma V2.30 `EuclideanWeight`.

### <a name="val-leeweightdistribution"></a>`leeWeightDistribution`

```sml
val leeWeightDistribution : CodeBudget.t -> t -> weight_dist
```

`leeWeightDistribution bdg c` computes the exact Lee weight distribution (using Lee MacWilliams via dual when smaller).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if `min(|C|, |C^perp|)` exceeds `#maxCodewords bdg`.

**Equivalents** Magma V2.30 `LeeWeightDistribution`.

### <a name="val-leeweightenumerator"></a>`leeWeightEnumerator`

```sml
val leeWeightEnumerator : CodeBudget.t -> t -> IntPoly.t
```

`leeWeightEnumerator bdg c` returns the univariate Lee weight enumerator `sum A_w y^w` in `Z[y]`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if `min(|C|, |C^perp|)` exceeds `#maxCodewords bdg`.

**Equivalents** Magma V2.30 `LeeWeightEnumerator`.

### <a name="val-euclideanweightdistribution"></a>`euclideanWeightDistribution`

```sml
val euclideanWeightDistribution : CodeBudget.t -> t -> weight_dist
```

`euclideanWeightDistribution bdg c` computes the exact Euclidean weight distribution of `c`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if `cardinality c` exceeds `#maxCodewords bdg`.

### <a name="val-symmetrizedweightenumerator"></a>`symmetrizedWeightEnumerator`

```sml
val symmetrizedWeightEnumerator : CodeBudget.t -> t -> swe_term list
```

`symmetrizedWeightEnumerator bdg c` computes the exact symmetrized weight enumerator `SWE(x, y, z)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if `cardinality c` exceeds `#maxCodewords bdg`.

**Equivalents** Magma V2.30 `SymmetrizedWeightEnumerator`.

### <a name="val-macwilliamslee"></a>`macWilliamsLee`

```sml
val macWilliamsLee : {length : int, card : IntInf.int, leeDist : weight_dist} -> weight_dist
```

`macWilliamsLee spec` transforms a `Z_4` Lee weight distribution of length `n` (`deg <= 2n`) to its dual via `(1/|C|) W(x+y, x-y)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if parameters are invalid or transformed counts are non-integral.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-macwilliamslee.length"></a>`length` | `int` |  |
| <a name="fld-macwilliamslee.card"></a>`card` | `IntInf.int` |  |
| <a name="fld-macwilliamslee.leedist"></a>`leeDist` | `weight_dist` |  |

### <a name="val-minimumleeweight"></a>`minimumLeeWeight`

```sml
val minimumLeeWeight : CodeBudget.t -> t -> int
```

`minimumLeeWeight bdg c` returns the exact minimum nonzero Lee weight of `c` (`0` if `|C| = 1`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if `min(|C|, |C^perp|)` exceeds `#maxCodewords bdg`.

### <a name="val-minimumeuclideanweight"></a>`minimumEuclideanWeight`

```sml
val minimumEuclideanWeight : CodeBudget.t -> t -> int
```

`minimumEuclideanWeight bdg c` returns the exact minimum nonzero Euclidean weight of `c` (`0` if `|C| = 1`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if `cardinality c` exceeds `#maxCodewords bdg`.

## Classical Z\_4 code families

### <a name="val-octacode"></a>`octacode`

```sml
val octacode : unit -> t
```

`octacode ()` constructs the self-dual length-8 type-`(4, 0)` Octacode whose Gray image is Nordstrom-Robinson `(16, 256, 6)`.

**Equivalents** Magma V2.30 `Octacode`.

### <a name="val-kerdockcode"></a>`kerdockCode`

```sml
val kerdockCode : int -> t
```

`kerdockCode m` constructs the `Z_4`\-linear Kerdock code `K(m)` of length `2^m` and type `(m + 1, 0)` via [`GaloisRing`](../../algebra/str/GaloisRing.md) `GR(4, m)`.

Requires odd `m >= 3`; its Gray image is the `(2^(m+1), 2^(2m+2), 2^m - 2^((m-1)/2))` binary Kerdock code.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `m < 3` or `m` is even, or `Budget` if `2^m` exceeds budget.

**Equivalents** Magma V2.30 `KerdockCode`.

### <a name="val-preparatacode"></a>`preparataCode`

```sml
val preparataCode : int -> t
```

`preparataCode m` constructs the `Z_4`\-linear Preparata code `P(m) = dual (kerdockCode m)` of length `2^m` for odd `m >= 3`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `m < 3` or `m` is even, or `Budget` if `2^m` exceeds budget.

**Equivalents** Magma V2.30 `PreparataCode`.

### <a name="val-reedmullerz4"></a>`reedMullerZ4`

```sml
val reedMullerZ4 : int * int -> t
```

`reedMullerZ4 (r, m)` constructs the quaternary Reed-Muller code `ZRM(r, m)` of length `2^m` (`0 <= r <= m`, `m >= 1`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `m < 1` or `r < 0` or `r > m`, or `Budget` if `2^m` exceeds budget.

**Equivalents** Magma V2.30 `ReedMullerCodeZ4`.

### <a name="val-hadamardz4"></a>`hadamardZ4`

```sml
val hadamardZ4 : int * int -> t
```

`hadamardZ4 (delta, m)` constructs the `Z_4`\-linear Hadamard code of length `2^(m - 1)` and type `(delta, m + 1 - 2*delta)`.

Requires `m >= 1` and `1 <= delta <= (m + 1) div 2`; Gray image has parameters `(2^m, 2^(m+1), 2^(m-1))`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) on invalid parameters or `Budget` if oversized.

**Equivalents** Magma V2.30 `HadamardCodeZ4`.

## Automorphism groups via nauty

### <a name="val-permutationautomorphismgroup"></a>`permutationAutomorphismGroup`

```sml
val permutationAutomorphismGroup : CodeBudget.t -> t -> aut_group
```

`permutationAutomorphismGroup bdg c` computes the pure coordinate permutation group `Aut_perm(C) <= S_n` via [`GraphIso.canonicalNauty`](../../../graph/sig/GRAPH_ISO.md#val-canonicalnauty).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if spanning codeword graph exceeds `bdg`.

**Equivalents** Magma V2.30 `PermutationGroup`.

### <a name="val-monomialautomorphismgroup"></a>`monomialAutomorphismGroup`

```sml
val monomialAutomorphismGroup : CodeBudget.t -> t -> aut_group
```

`monomialAutomorphismGroup bdg c` computes the signed monomial automorphism group (`+-1` coordinate flips + permutations) via nauty.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if spanning codeword graph exceeds `bdg`.

**Equivalents** Magma V2.30 `AutomorphismGroup`.

---

<sub>Generated by runedoc from lib/math/code/z4\_code\_sig.sml; do not edit.</sub>
