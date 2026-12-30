# signature LDPC_CODE

[Coding Theory](../README.md) &rsaquo; Mathematics &rsaquo; **LDPC_CODE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 24 of 24 entries documented |
| Tests | not listed |
| Source | [lib/math/code/ldpc\_code\_sig.sml](../../../../../lib/math/code/ldpc_code_sig.sml) |

## Synopsis

```sml
signature LDPC_CODE
structure LdpcCode :> LDPC_CODE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`LdpcCode`](../str/LdpcCode.md) | Low-Density Parity-Check (LDPC) binary codes stored directly in `SparseExactCore.csr`, with Gallager, Margulis, and quasi-cyclic constructions, Tanner graphs, exact girth, and bounded LLR sum-product and min-sum belief-propagation decoding (Magma V2.30 Chapter `H167`). | [lib/math/code/ldpc\_code.sml](../../../../../lib/math/code/ldpc_code.sml) |

Low-Density Parity-Check (LDPC) binary codes stored directly in
[`SparseExactCore.csr`](../../../sparse-exact/sig/SPARSE_EXACT_CORE.md#type-csr), with Gallager, Margulis, and quasi-cyclic
constructions, Tanner graphs via `lib/graph`, exact girth and degree
distributions, and iterative LLR sum-product and normalized min-sum
belief-propagation decoding (Magma V2.30 Chapter `H167`).

**Equivalents** Magma V2.30 `H167`, `LDPCCode`, `GallagerCode`, `MargulisCode`,
`RegularLDPCEnsemble`, `LDPCGirth`, `LDPCDensity`, `TannerGraph`,
`LDPCDecode`.

## Contents

[Types](#types) &middot;
[Construction](#construction) &middot;
[Inspection, Tanner graph, girth, and syndromes](#inspection-tanner-graph-girth-and-syndromes) &middot;
[Belief-propagation decoding](#belief-propagation-decoding)

## Interface

<pre>
signature LDPC_CODE =
sig
  type <a href="#type-t">t</a>
  type <a href="#type-bp_result">bp_result</a> = {
    <a href="#fld-bp_result.codeword">codeword</a> : bool vector,
    <a href="#fld-bp_result.converged">converged</a> : bool,
    <a href="#fld-bp_result.iterations">iterations</a> : int,
    <a href="#fld-bp_result.syndromeweight">syndromeWeight</a> : int
  }
  type <a href="#type-degree_dist">degree_dist</a> = {
    <a href="#fld-degree_dist.vardegrees">varDegrees</a> : (int * int) list,
    <a href="#fld-degree_dist.checkdegrees">checkDegrees</a> : (int * int) list
  }
  val <a href="#val-fromparitycheck">fromParityCheck</a> : bool SparseExactCore.csr -&gt; t
  val <a href="#val-fromtriplets">fromTriplets</a> : {<a href="#fld-fromtriplets.rows">rows</a> : int, <a href="#fld-fromtriplets.cols">cols</a> : int, <a href="#fld-fromtriplets.ones">ones</a> : (int * int) list} -&gt; t
  val <a href="#val-gallager">gallager</a> : CodeBudget.t -&gt; {<a href="#fld-gallager.n">n</a> : int, <a href="#fld-gallager.colweight">colWeight</a> : int, <a href="#fld-gallager.rowweight">rowWeight</a> : int, <a href="#fld-gallager.seed">seed</a> : Word64.word} -&gt; t
  val <a href="#val-margulis">margulis</a> : CodeBudget.t -&gt; int -&gt; t
  val <a href="#val-quasicyclic">quasiCyclic</a> : CodeBudget.t -&gt; {<a href="#fld-quasicyclic.circulantsize">circulantSize</a> : int, <a href="#fld-quasicyclic.shifts">shifts</a> : int option vector vector} -&gt; t
  val <a href="#val-paritycheckmatrix">parityCheckMatrix</a> : t -&gt; bool SparseExactCore.csr
  val <a href="#val-length">length</a> : t -&gt; int
  val <a href="#val-numchecks">numChecks</a> : t -&gt; int
  val <a href="#val-nnz">nnz</a> : t -&gt; int
  val <a href="#val-density">density</a> : t -&gt; Rational.t
  val <a href="#val-designrate">designRate</a> : t -&gt; Rational.t
  val <a href="#val-exactrank">exactRank</a> : CodeBudget.t -&gt; t -&gt; int
  val <a href="#val-tannergraph">tannerGraph</a> : t -&gt; GraphCsr.t
  val <a href="#val-girth">girth</a> : t -&gt; int option
  val <a href="#val-degreedistribution">degreeDistribution</a> : t -&gt; degree_dist
  val <a href="#val-syndrome">syndrome</a> : t * bool vector -&gt; bool vector
  val <a href="#val-iscodeword">isCodeword</a> : t * bool vector -&gt; bool
  val <a href="#val-tolincode">toLinCode</a> : CodeBudget.t -&gt; t -&gt; LinCode.t
  val <a href="#val-bscllrs">bscLlrs</a> : {<a href="#fld-bscllrs.crossover">crossover</a> : real, <a href="#fld-bscllrs.received">received</a> : bool vector} -&gt; real vector
  val <a href="#val-decodebp">decodeBP</a> : CodeBudget.t -&gt; t * real vector -&gt; bp_result
  val <a href="#val-decodeminsum">decodeMinSum</a> : CodeBudget.t -&gt; {<a href="#fld-decodeminsum.scale">scale</a> : real} -&gt; t * real vector -&gt; bp_result
end
</pre>

## Types

### <a name="type-t"></a>`t`

```sml
type t
```

Immutable sparse binary LDPC code defined by an `m`\-by-`n` parity-check matrix in [`SparseExactCore.csr`](../../../sparse-exact/sig/SPARSE_EXACT_CORE.md#type-csr).

### <a name="type-bp_result"></a>`bp_result`

```sml
type bp_result = {
  codeword : bool vector,
  converged : bool,
  iterations : int,
  syndromeWeight : int
}
```

Outcome of iterative belief-propagation decoding on a Tanner graph.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bp_result.codeword"></a>`codeword` | `bool vector` | Hard-decision decoded bit vector of length `n`. |
| <a name="fld-bp_result.converged"></a>`converged` | `bool` | `true` iff `syndromeWeight = 0` (valid codeword reached). |
| <a name="fld-bp_result.iterations"></a>`iterations` | `int` | Number of BP iterations executed (`0` if input already valid). |
| <a name="fld-bp_result.syndromeweight"></a>`syndromeWeight` | `int` | Number of unsatisfied parity checks in `codeword`. |

### <a name="type-degree_dist"></a>`degree_dist`

```sml
type degree_dist = {
  varDegrees : (int * int) list,
  checkDegrees : (int * int) list
}
```

Variable-node and check-node degree histograms `(degree, count)` sorted ascending.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-degree_dist.vardegrees"></a>`varDegrees` | `(int * int) list` | Sorted `(deg, count)` across all `n` variable nodes. |
| <a name="fld-degree_dist.checkdegrees"></a>`checkDegrees` | `(int * int) list` | Sorted `(deg, count)` across all `m` check nodes. |

## Construction

### <a name="val-fromparitycheck"></a>`fromParityCheck`

```sml
val fromParityCheck : bool SparseExactCore.csr -> t
```

`fromParityCheck h` wraps sparse binary CSR parity-check matrix `h` as an LDPC code.

**Equivalents** Magma V2.30 `LDPCCode`.

### <a name="val-fromtriplets"></a>`fromTriplets`

```sml
val fromTriplets : {rows : int, cols : int, ones : (int * int) list} -> t
```

`fromTriplets {rows, cols, ones}` builds a binary LDPC code from 0-based `(check, var)` nonzero positions.

Duplicate `(i, j)` entries are summed modulo `2`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if dimensions or indices are out of range.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromtriplets.rows"></a>`rows` | `int` |  |
| <a name="fld-fromtriplets.cols"></a>`cols` | `int` |  |
| <a name="fld-fromtriplets.ones"></a>`ones` | `(int * int) list` |  |

### <a name="val-gallager"></a>`gallager`

```sml
val gallager : CodeBudget.t -> {n : int, colWeight : int, rowWeight : int, seed : Word64.word} -> t
```

`gallager bdg spec` builds a deterministic regular `(colWeight, rowWeight)` Gallager LDPC code of length `n`.

Requires `colWeight >= 2`, `rowWeight >= 2`, `rowWeight | n`, and `n > 0`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) on invalid parameters or `Budget` if oversized.

**Equivalents** Magma V2.30 `GallagerCode`, `RegularLDPCEnsemble`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gallager.n"></a>`n` | `int` |  |
| <a name="fld-gallager.colweight"></a>`colWeight` | `int` |  |
| <a name="fld-gallager.rowweight"></a>`rowWeight` | `int` |  |
| <a name="fld-gallager.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-margulis"></a>`margulis`

```sml
val margulis : CodeBudget.t -> int -> t
```

`margulis bdg p` constructs the algebraic `(3, 6)`\-regular Margulis LDPC code over `PSL_2(F_p)` for prime `p >= 5`.

Produces length `n = p * (p^2 - 1)` and `m = p * (p^2 - 1) / 2` parity checks.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime`, [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `p < 5`, or `Budget` if `n` exceeds budget.

**Equivalents** Magma V2.30 `MargulisCode`.

### <a name="val-quasicyclic"></a>`quasiCyclic`

```sml
val quasiCyclic : CodeBudget.t -> {circulantSize : int, shifts : int option vector vector} -> t
```

`quasiCyclic bdg {circulantSize, shifts}` builds a quasi-cyclic LDPC code lifted by circulant size `z`.

Each base entry is `NONE` (zero `z`\-by-`z` block) or `SOME s` (circulant shift right by `s mod z`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `DimensionMismatch`, or `Budget` if invalid or oversized.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-quasicyclic.circulantsize"></a>`circulantSize` | `int` |  |
| <a name="fld-quasicyclic.shifts"></a>`shifts` | `int option vector vector` |  |

## Inspection, Tanner graph, girth, and syndromes

### <a name="val-paritycheckmatrix"></a>`parityCheckMatrix`

```sml
val parityCheckMatrix : t -> bool SparseExactCore.csr
```

`parityCheckMatrix c` returns the underlying sparse CSR parity-check matrix `H`.

### <a name="val-length"></a>`length`

```sml
val length : t -> int
```

`length c` returns the block length `n` (number of variable nodes).

### <a name="val-numchecks"></a>`numChecks`

```sml
val numChecks : t -> int
```

`numChecks c` returns the number of parity checks `m` (rows of `H`).

### <a name="val-nnz"></a>`nnz`

```sml
val nnz : t -> int
```

`nnz c` returns the number of 1-entries in `H`.

### <a name="val-density"></a>`density`

```sml
val density : t -> Rational.t
```

`density c` returns the exact rational matrix density `nnz / (m * n)` (`0` if `m * n = 0`).

**Equivalents** Magma V2.30 `LDPCDensity`.

### <a name="val-designrate"></a>`designRate`

```sml
val designRate : t -> Rational.t
```

`designRate c` returns the exact design rate `max(0, n - m) / n` (`0` if `n = 0`).

### <a name="val-exactrank"></a>`exactRank`

```sml
val exactRank : CodeBudget.t -> t -> int
```

`exactRank bdg c` computes the exact GF(2) rank of `H` via [`SparseExactCore.rank`](../../../sparse-exact/sig/SPARSE_EXACT_CORE.md#val-rank).

### <a name="val-tannergraph"></a>`tannerGraph`

```sml
val tannerGraph : t -> GraphCsr.t
```

`tannerGraph c` builds the undirected bipartite Tanner graph on `n + m` vertices (`0..n-1` variables, `n..n+m-1` checks).

**Equivalents** Magma V2.30 `TannerGraph`.

### <a name="val-girth"></a>`girth`

```sml
val girth : t -> int option
```

`girth c` computes the exact length of a shortest cycle in the Tanner graph of `c`, or `NONE` if acyclic.

**Equivalents** Magma V2.30 `LDPCGirth`.

### <a name="val-degreedistribution"></a>`degreeDistribution`

```sml
val degreeDistribution : t -> degree_dist
```

`degreeDistribution c` computes the variable-node and check-node degree histograms of `c`.

### <a name="val-syndrome"></a>`syndrome`

```sml
val syndrome : t * bool vector -> bool vector
```

`syndrome (c, v)` computes the binary syndrome `H * v^T` over `F_2`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if `Vector.length v <> length c`.

### <a name="val-iscodeword"></a>`isCodeword`

```sml
val isCodeword : t * bool vector -> bool
```

`isCodeword (c, v)` returns `true` iff `H * v^T = 0` over `F_2`.

### <a name="val-tolincode"></a>`toLinCode`

```sml
val toLinCode : CodeBudget.t -> t -> LinCode.t
```

`toLinCode bdg c` converts a small LDPC code into a dense [`LinCode.t`](../sig/LIN_CODE.md#type-t) over `F_2`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if dimensions exceed `#math bdg`.

## Belief-propagation decoding

### <a name="val-bscllrs"></a>`bscLlrs`

```sml
val bscLlrs : {crossover : real, received : bool vector} -> real vector
```

`bscLlrs {crossover, received}` maps BSC received bits and crossover probability `p in (0, 0.5)` to channel LLRs.

Positive LLR favors bit `0` (`false`); negative LLR favors bit `1` (`true`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `crossover <= 0.0` or `crossover >= 0.5`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bscllrs.crossover"></a>`crossover` | `real` |  |
| <a name="fld-bscllrs.received"></a>`received` | `bool vector` |  |

### <a name="val-decodebp"></a>`decodeBP`

```sml
val decodeBP : CodeBudget.t -> t * real vector -> bp_result
```

`decodeBP bdg (c, channelLlrs)` runs iterative LLR sum-product belief propagation bounded by `#maxBpIters bdg`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if `Vector.length channelLlrs <> length c` or `Budget` if `#maxBpIters bdg < 1`.

**Equivalents** Magma V2.30 `LDPCDecode`.

### <a name="val-decodeminsum"></a>`decodeMinSum`

```sml
val decodeMinSum : CodeBudget.t -> {scale : real} -> t * real vector -> bp_result
```

`decodeMinSum bdg {scale} (c, channelLlrs)` runs normalized min-sum belief propagation bounded by `#maxBpIters bdg`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `scale <= 0.0`, `DimensionMismatch` on wrong length, or `Budget` if `#maxBpIters bdg < 1`.

**Equivalents** Magma V2.30 `LDPCDecode` (min-sum).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decodeminsum.scale"></a>`scale` | `real` |  |

---

<sub>Generated by runedoc from lib/math/code/ldpc\_code\_sig.sml; do not edit.</sub>
