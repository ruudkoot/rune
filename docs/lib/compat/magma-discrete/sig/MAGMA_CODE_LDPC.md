# signature MAGMA_CODE_LDPC

[Magma V2.30 Discrete Mathematics, Linear Algebra, Lattices, Combinatorics, Coding Theory, and Optimization Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_CODE_LDPC**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 24 of 24 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/discrete/magma\_code\_lp\_sig.sml](../../../../../lib/compat/magma/discrete/magma_code_lp_sig.sml) |

## Synopsis

```sml
signature MAGMA_CODE_LDPC
structure MagmaCodeLDPC :> MAGMA_CODE_LDPC where type code = LdpcCode.t
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaCodeLDPC`](../str/MagmaCodeLDPC.md) | Magma V2.30 typed LDPC Codes compatibility facade (`H167`). | [lib/compat/magma/discrete/magma\_code\_lp.sml](../../../../../lib/compat/magma/discrete/magma_code_lp.sml) |

Magma V2.30 Low Density Parity Check Codes compatibility facade (`H167`).

**Equivalents** Magma V2.30 `H167` ([`LDPCCode`](#val-ldpccode), [`GallagerCode`](#val-gallagercode), [`MargulisCode`](#val-marguliscode),
[`LDPCDensity`](#val-ldpcdensity), [`TannerGraph`](#val-tannergraph), [`LDPCGirth`](#val-ldpcgirth), [`LDPCDecode`](#val-ldpcdecode)).

## Interface

<pre>
signature MAGMA_CODE_LDPC =
sig
  type <a href="#type-code">code</a>
  type <a href="#type-bp_result">bp_result</a> = LdpcCode.bp_result
  type <a href="#type-degree_dist">degree_dist</a> = LdpcCode.degree_dist
  val <a href="#val-ldpccode">LDPCCode</a> : bool SparseExactCore.csr -&gt; code
  val <a href="#val-fromtriplets">FromTriplets</a> : {<a href="#fld-fromtriplets.rows">rows</a> : int, <a href="#fld-fromtriplets.cols">cols</a> : int, <a href="#fld-fromtriplets.ones">ones</a> : (int * int) list} -&gt; code
  val <a href="#val-gallagercode">GallagerCode</a> : CodeBudget.t -&gt; {<a href="#fld-gallagercode.n">n</a> : int, <a href="#fld-gallagercode.colweight">colWeight</a> : int, <a href="#fld-gallagercode.rowweight">rowWeight</a> : int, <a href="#fld-gallagercode.seed">seed</a> : Word64.word} -&gt; code
  val <a href="#val-marguliscode">MargulisCode</a> : CodeBudget.t -&gt; int -&gt; code
  val <a href="#val-quasicycliccode">QuasiCyclicCode</a> : CodeBudget.t -&gt; {<a href="#fld-quasicycliccode.circulantsize">circulantSize</a> : int, <a href="#fld-quasicycliccode.shifts">shifts</a> : int option vector vector} -&gt; code
  val <a href="#val-paritycheckmatrix">ParityCheckMatrix</a> : code -&gt; bool SparseExactCore.csr
  val <a href="#val-length">Length</a> : code -&gt; int
  val <a href="#val-numberofchecks">NumberOfChecks</a> : code -&gt; int
  val <a href="#val-numberofnonzeroentries">NumberOfNonZeroEntries</a> : code -&gt; int
  val <a href="#val-ldpcdensity">LDPCDensity</a> : code -&gt; Rational.t
  val <a href="#val-designrate">DesignRate</a> : code -&gt; Rational.t
  val <a href="#val-exactrank">ExactRank</a> : CodeBudget.t -&gt; code -&gt; int
  val <a href="#val-tannergraph">TannerGraph</a> : code -&gt; GraphCsr.t
  val <a href="#val-ldpcgirth">LDPCGirth</a> : code -&gt; int option
  val <a href="#val-degreedistribution">DegreeDistribution</a> : code -&gt; degree_dist
  val <a href="#val-syndrome">Syndrome</a> : code * bool vector -&gt; bool vector
  val <a href="#val-iscodeword">IsCodeword</a> : code * bool vector -&gt; bool
  val <a href="#val-tolinearcode">ToLinearCode</a> : CodeBudget.t -&gt; code -&gt; LinCode.t
  val <a href="#val-bscllrs">BSCLlrs</a> : {<a href="#fld-bscllrs.crossover">crossover</a> : real, <a href="#fld-bscllrs.received">received</a> : bool vector} -&gt; real vector
  val <a href="#val-ldpcdecode">LDPCDecode</a> : CodeBudget.t -&gt; code * real vector -&gt; bp_result
  val <a href="#val-ldpcdecodeminsum">LDPCDecodeMinSum</a> : CodeBudget.t -&gt; {<a href="#fld-ldpcdecodeminsum.scale">scale</a> : real} -&gt; code * real vector -&gt; bp_result
end
</pre>

### <a name="type-code"></a>`code`

```sml
type code
```

Sparse binary LDPC code handle ([`LdpcCode.t`](../../../math/code/sig/LDPC_CODE.md#type-t), refined via `where type`).

### <a name="type-bp_result"></a>`bp_result`

```sml
type bp_result = LdpcCode.bp_result
```

Belief-propagation decoding result ([`LdpcCode.bp_result`](../../../math/code/sig/LDPC_CODE.md#type-bp_result)).

### <a name="type-degree_dist"></a>`degree_dist`

```sml
type degree_dist = LdpcCode.degree_dist
```

Tanner-graph degree distribution ([`LdpcCode.degree_dist`](../../../math/code/sig/LDPC_CODE.md#type-degree_dist)).

### <a name="val-ldpccode"></a>`LDPCCode`

```sml
val LDPCCode : bool SparseExactCore.csr -> code
```

`LDPCCode h` wraps sparse binary CSR parity-check matrix `h`.

### <a name="val-fromtriplets"></a>`FromTriplets`

```sml
val FromTriplets : {rows : int, cols : int, ones : (int * int) list} -> code
```

`FromTriplets spec` builds an LDPC code from 0-based `(check, var)` nonzero positions.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromtriplets.rows"></a>`rows` | `int` |  |
| <a name="fld-fromtriplets.cols"></a>`cols` | `int` |  |
| <a name="fld-fromtriplets.ones"></a>`ones` | `(int * int) list` |  |

### <a name="val-gallagercode"></a>`GallagerCode`

```sml
val GallagerCode : CodeBudget.t -> {n : int, colWeight : int, rowWeight : int, seed : Word64.word} -> code
```

`GallagerCode bdg spec` builds a deterministic regular Gallager LDPC code.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gallagercode.n"></a>`n` | `int` |  |
| <a name="fld-gallagercode.colweight"></a>`colWeight` | `int` |  |
| <a name="fld-gallagercode.rowweight"></a>`rowWeight` | `int` |  |
| <a name="fld-gallagercode.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-marguliscode"></a>`MargulisCode`

```sml
val MargulisCode : CodeBudget.t -> int -> code
```

`MargulisCode bdg p` constructs the `(3, 6)`\-regular Margulis LDPC code for prime `p >= 5`.

### <a name="val-quasicycliccode"></a>`QuasiCyclicCode`

```sml
val QuasiCyclicCode : CodeBudget.t -> {circulantSize : int, shifts : int option vector vector} -> code
```

`QuasiCyclicCode bdg spec` builds a lifted quasi-cyclic LDPC code.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-quasicycliccode.circulantsize"></a>`circulantSize` | `int` |  |
| <a name="fld-quasicycliccode.shifts"></a>`shifts` | `int option vector vector` |  |

### <a name="val-paritycheckmatrix"></a>`ParityCheckMatrix`

```sml
val ParityCheckMatrix : code -> bool SparseExactCore.csr
```

`ParityCheckMatrix c` returns the sparse CSR parity-check matrix `H`.

### <a name="val-length"></a>`Length`

```sml
val Length : code -> int
```

`Length c` returns the block length `n`.

### <a name="val-numberofchecks"></a>`NumberOfChecks`

```sml
val NumberOfChecks : code -> int
```

`NumberOfChecks c` returns the number of parity checks `m`.

### <a name="val-numberofnonzeroentries"></a>`NumberOfNonZeroEntries`

```sml
val NumberOfNonZeroEntries : code -> int
```

`NumberOfNonZeroEntries c` returns the number of 1-entries in `H`.

### <a name="val-ldpcdensity"></a>`LDPCDensity`

```sml
val LDPCDensity : code -> Rational.t
```

`LDPCDensity c` returns the exact rational matrix density `nnz / (m * n)`.

### <a name="val-designrate"></a>`DesignRate`

```sml
val DesignRate : code -> Rational.t
```

`DesignRate c` returns the exact design rate `max(0, n - m) / n`.

### <a name="val-exactrank"></a>`ExactRank`

```sml
val ExactRank : CodeBudget.t -> code -> int
```

`ExactRank bdg c` computes the exact GF(2) rank of `H`.

### <a name="val-tannergraph"></a>`TannerGraph`

```sml
val TannerGraph : code -> GraphCsr.t
```

`TannerGraph c` returns the bipartite Tanner graph of `c`.

### <a name="val-ldpcgirth"></a>`LDPCGirth`

```sml
val LDPCGirth : code -> int option
```

`LDPCGirth c` returns the shortest cycle length in `TannerGraph c`, or `NONE`.

### <a name="val-degreedistribution"></a>`DegreeDistribution`

```sml
val DegreeDistribution : code -> degree_dist
```

`DegreeDistribution c` returns variable-node and check-node degree histograms.

### <a name="val-syndrome"></a>`Syndrome`

```sml
val Syndrome : code * bool vector -> bool vector
```

`Syndrome (c, v)` computes the binary syndrome `H * v^T`.

### <a name="val-iscodeword"></a>`IsCodeword`

```sml
val IsCodeword : code * bool vector -> bool
```

`IsCodeword (c, v)` returns `true` iff `H * v^T = 0`.

### <a name="val-tolinearcode"></a>`ToLinearCode`

```sml
val ToLinearCode : CodeBudget.t -> code -> LinCode.t
```

`ToLinearCode bdg c` converts a small LDPC code to a dense binary [`LinCode.t`](../../../math/code/sig/LIN_CODE.md#type-t).

### <a name="val-bscllrs"></a>`BSCLlrs`

```sml
val BSCLlrs : {crossover : real, received : bool vector} -> real vector
```

`BSCLlrs spec` converts BSC received bits and crossover probability to channel LLRs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bscllrs.crossover"></a>`crossover` | `real` |  |
| <a name="fld-bscllrs.received"></a>`received` | `bool vector` |  |

### <a name="val-ldpcdecode"></a>`LDPCDecode`

```sml
val LDPCDecode : CodeBudget.t -> code * real vector -> bp_result
```

`LDPCDecode bdg (c, llrs)` runs LLR sum-product belief-propagation decoding.

### <a name="val-ldpcdecodeminsum"></a>`LDPCDecodeMinSum`

```sml
val LDPCDecodeMinSum : CodeBudget.t -> {scale : real} -> code * real vector -> bp_result
```

`LDPCDecodeMinSum bdg opts (c, llrs)` runs normalized min-sum belief-propagation decoding.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ldpcdecodeminsum.scale"></a>`scale` | `real` |  |

---

<sub>Generated by runedoc from lib/compat/magma/discrete/magma\_code\_lp\_sig.sml; do not edit.</sub>
