# signature MAGMA_QECC

[Magma V2.30 Discrete Mathematics, Linear Algebra, Lattices, Combinatorics, Coding Theory, and Optimization Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_QECC**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 39 of 39 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/discrete/magma\_code\_lp\_sig.sml](../../../../../lib/compat/magma/discrete/magma_code_lp_sig.sml) |

## Synopsis

```sml
signature MAGMA_QECC
structure MagmaQECC :> MAGMA_QECC where type code = QuantumCode.t
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaQECC`](../str/MagmaQECC.md) | Magma V2.30 typed Quantum Codes compatibility facade (`H171`). | [lib/compat/magma/discrete/magma\_code\_lp.sml](../../../../../lib/compat/magma/discrete/magma_code_lp.sml) |

Magma V2.30 Quantum Codes compatibility facade (`H171`).

**Equivalents** Magma V2.30 `H171` ([`QuantumCode`](#val-quantumcode), [`CSSCode`](#val-csscode),
[`StabilizerMatrix`](#val-stabilizermatrix), [`NormalizerCode`](#val-normalizercode), [`MinimumWeight`](#val-minimumweight),
[`WeightDistribution`](#val-weightdistribution), [`QuantumWeightEnumerator`](#val-quantumweightenumerator), [`QuantumSingletonBound`](#val-quantumsingletonbound),
[`BKQC`](#val-bkqc)).

## Interface

<pre>
signature MAGMA_QECC =
sig
  type <a href="#type-code">code</a>
  type <a href="#type-pauli_vec">pauli_vec</a> = QuantumCode.pauli_vec
  type <a href="#type-poly">poly</a> = QuantumCode.poly
  type <a href="#type-weight_dist">weight_dist</a> = QuantumCode.weight_dist
  type <a href="#type-quantum_weight_dist">quantum_weight_dist</a> = QuantumCode.quantum_weight_dist
  type <a href="#type-min_dist_result">min_dist_result</a> = QuantumCode.min_dist_result
  type <a href="#type-min_dist_partial">min_dist_partial</a> = QuantumCode.min_dist_partial
  type <a href="#type-bkqc_entry">bkqc_entry</a> = QuantumCode.bkqc_entry
  val <a href="#val-iscommuting">IsCommuting</a> : FiniteField.field * FiniteField.elt MatCtx.mat * FiniteField.elt MatCtx.mat -&gt; bool
  val <a href="#val-quantumcode">QuantumCode</a> : FiniteField.field * FiniteField.elt MatCtx.mat * FiniteField.elt MatCtx.mat -&gt; code
  val <a href="#val-fromadditivecode">FromAdditiveCode</a> : AddCode.t -&gt; code
  val <a href="#val-toadditivecode">ToAdditiveCode</a> : code -&gt; AddCode.t
  val <a href="#val-csscode">CSSCode</a> : LinCode.t * LinCode.t -&gt; code
  val <a href="#val-csscodefromdualorthogonal">CSSCodeFromDualOrthogonal</a> : LinCode.t -&gt; code
  val <a href="#val-fivequbitcode">FiveQubitCode</a> : unit -&gt; code
  val <a href="#val-steanecode">SteaneCode</a> : unit -&gt; code
  val <a href="#val-shorcode">ShorCode</a> : unit -&gt; code
  val <a href="#val-golayquantumcode">GolayQuantumCode</a> : unit -&gt; code
  val <a href="#val-toriccode">ToricCode</a> : int -&gt; code
  val <a href="#val-surfacecode">SurfaceCode</a> : int -&gt; code
  val <a href="#val-quantumquasicycliccode">QuantumQuasiCyclicCode</a> : {
    <a href="#fld-quantumquasicycliccode.field">field</a> : FiniteField.field,
    <a href="#fld-quantumquasicycliccode.circulantsize">circulantSize</a> : int,
    <a href="#fld-quantumquasicycliccode.polya">polyA</a> : poly,
    <a href="#fld-quantumquasicycliccode.polyb">polyB</a> : poly
  } -&gt; code
  val <a href="#val-basefield">BaseField</a> : code -&gt; FiniteField.field
  val <a href="#val-length">Length</a> : code -&gt; int
  val <a href="#val-dimension">Dimension</a> : code -&gt; int
  val <a href="#val-stabilizerrank">StabilizerRank</a> : code -&gt; int
  val <a href="#val-stabilizermatrix">StabilizerMatrix</a> : code -&gt; FiniteField.elt MatCtx.mat * FiniteField.elt MatCtx.mat
  val <a href="#val-normalizercode">NormalizerCode</a> : code -&gt; FiniteField.elt MatCtx.mat * FiniteField.elt MatCtx.mat
  val <a href="#val-iscss">IsCSS</a> : code -&gt; bool
  val <a href="#val-symplecticweight">SymplecticWeight</a> : pauli_vec -&gt; int
  val <a href="#val-symplecticinnerproduct">SymplecticInnerProduct</a> : FiniteField.field * pauli_vec * pauli_vec -&gt; FiniteField.elt
  val <a href="#val-instabilizer">InStabilizer</a> : code * pauli_vec -&gt; bool
  val <a href="#val-innormalizer">InNormalizer</a> : code * pauli_vec -&gt; bool
  val <a href="#val-quantummacwilliams">QuantumMacWilliams</a> : {
    <a href="#fld-quantummacwilliams.q">q</a> : IntInf.int,
    <a href="#fld-quantummacwilliams.length">length</a> : int,
    <a href="#fld-quantummacwilliams.stabilizercard">stabilizerCard</a> : IntInf.int,
    <a href="#fld-quantummacwilliams.adist">aDist</a> : weight_dist
  } -&gt; weight_dist
  val <a href="#val-weightdistribution">WeightDistribution</a> : CodeBudget.t -&gt; code -&gt; quantum_weight_dist
  val <a href="#val-quantumweightenumerator">QuantumWeightEnumerator</a> : CodeBudget.t -&gt; code -&gt; IntPoly.t * IntPoly.t
  val <a href="#val-minimumweight">MinimumWeight</a> : CodeBudget.t -&gt; code -&gt; (min_dist_result, min_dist_partial) MathError.decision
  val <a href="#val-quantumsingletonbound">QuantumSingletonBound</a> : int * int -&gt; int
  val <a href="#val-quantumhammingbound">QuantumHammingBound</a> : IntInf.int * int * int -&gt; int
  val <a href="#val-bkqc">BKQC</a> : IntInf.int * int * int -&gt; bkqc_entry
end
</pre>

### <a name="type-code"></a>`code`

```sml
type code
```

Quantum stabilizer code handle ([`QuantumCode.t`](../../../math/code/sig/QUANTUM_CODE.md#type-t), refined via `where type`).

### <a name="type-pauli_vec"></a>`pauli_vec`

```sml
type pauli_vec = QuantumCode.pauli_vec
```

Symplectic Pauli vector `(xPart, zPart)` ([`QuantumCode.pauli_vec`](../../../math/code/sig/QUANTUM_CODE.md#type-pauli_vec)).

### <a name="type-poly"></a>`poly`

```sml
type poly = QuantumCode.poly
```

Univariate polynomial over [`FiniteField.elt`](../../../math/algebra/sig/FINITE_FIELD_MOD.md#type-elt) ([`QuantumCode.poly`](../../../math/code/sig/QUANTUM_CODE.md#type-poly)).

### <a name="type-weight_dist"></a>`weight_dist`

```sml
type weight_dist = QuantumCode.weight_dist
```

Symplectic weight distribution ([`QuantumCode.weight_dist`](../../../math/code/sig/QUANTUM_CODE.md#type-weight_dist)).

### <a name="type-quantum_weight_dist"></a>`quantum_weight_dist`

```sml
type quantum_weight_dist = QuantumCode.quantum_weight_dist
```

Stabilizer/normalizer distribution pair ([`QuantumCode.quantum_weight_dist`](../../../math/code/sig/QUANTUM_CODE.md#type-quantum_weight_dist)).

### <a name="type-min_dist_result"></a>`min_dist_result`

```sml
type min_dist_result = QuantumCode.min_dist_result
```

Exact quantum minimum distance result ([`QuantumCode.min_dist_result`](../../../math/code/sig/QUANTUM_CODE.md#type-min_dist_result)).

### <a name="type-min_dist_partial"></a>`min_dist_partial`

```sml
type min_dist_partial = QuantumCode.min_dist_partial
```

Partial quantum minimum distance bounds ([`QuantumCode.min_dist_partial`](../../../math/code/sig/QUANTUM_CODE.md#type-min_dist_partial)).

### <a name="type-bkqc_entry"></a>`bkqc_entry`

```sml
type bkqc_entry = QuantumCode.bkqc_entry
```

BKQC distance interval ([`QuantumCode.bkqc_entry`](../../../math/code/sig/QUANTUM_CODE.md#type-bkqc_entry)).

### <a name="val-iscommuting"></a>`IsCommuting`

```sml
val IsCommuting : FiniteField.field * FiniteField.elt MatCtx.mat * FiniteField.elt MatCtx.mat -> bool
```

`IsCommuting (f, hx, hz)` tests symplectic commutation `hx * hz^T - hz * hx^T = 0`.

### <a name="val-quantumcode"></a>`QuantumCode`

```sml
val QuantumCode : FiniteField.field * FiniteField.elt MatCtx.mat * FiniteField.elt MatCtx.mat -> code
```

`QuantumCode (f, hx, hz)` constructs a stabilizer code from commuting `(hx | hz)`.

### <a name="val-fromadditivecode"></a>`FromAdditiveCode`

```sml
val FromAdditiveCode : AddCode.t -> code
```

`FromAdditiveCode addCode` builds a stabilizer code from a symplectic self-orthogonal additive code.

### <a name="val-toadditivecode"></a>`ToAdditiveCode`

```sml
val ToAdditiveCode : code -> AddCode.t
```

`ToAdditiveCode qc` exposes `qc` as a symplectic self-orthogonal `F_q`\-additive code over `F_{q^2}`.

### <a name="val-csscode"></a>`CSSCode`

```sml
val CSSCode : LinCode.t * LinCode.t -> code
```

`CSSCode (c1, c2)` builds the CSS quantum code from classical codes with `c2 <= c1`.

### <a name="val-csscodefromdualorthogonal"></a>`CSSCodeFromDualOrthogonal`

```sml
val CSSCodeFromDualOrthogonal : LinCode.t -> code
```

`CSSCodeFromDualOrthogonal c` builds `CSSCode (c, Dual c)` when `C^perp <= C`.

### <a name="val-fivequbitcode"></a>`FiveQubitCode`

```sml
val FiveQubitCode : unit -> code
```

`FiveQubitCode ()` builds the perfect `[[5, 1, 3]]_2` stabilizer code.

### <a name="val-steanecode"></a>`SteaneCode`

```sml
val SteaneCode : unit -> code
```

`SteaneCode ()` builds the `[[7, 1, 3]]_2` CSS Steane code.

### <a name="val-shorcode"></a>`ShorCode`

```sml
val ShorCode : unit -> code
```

`ShorCode ()` builds the `[[9, 1, 3]]_2` degenerate Shor code.

### <a name="val-golayquantumcode"></a>`GolayQuantumCode`

```sml
val GolayQuantumCode : unit -> code
```

`GolayQuantumCode ()` builds the `[[23, 1, 7]]_2` CSS quantum Golay code.

### <a name="val-toriccode"></a>`ToricCode`

```sml
val ToricCode : int -> code
```

`ToricCode l` builds Kitaev's `[[2*l^2, 2, l]]_2` toric code (`l >= 2`).

### <a name="val-surfacecode"></a>`SurfaceCode`

```sml
val SurfaceCode : int -> code
```

`SurfaceCode l` builds the planar `[[l^2 + (l-1)^2, 1, l]]_2` surface code (`l >= 2`).

### <a name="val-quantumquasicycliccode"></a>`QuantumQuasiCyclicCode`

```sml
val QuantumQuasiCyclicCode : {
  field : FiniteField.field,
  circulantSize : int,
  polyA : poly,
  polyB : poly
} -> code
```

`QuantumQuasiCyclicCode spec` builds a generalized-bicycle CSS quantum code.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-quantumquasicycliccode.field"></a>`field` | `FiniteField.field` |  |
| <a name="fld-quantumquasicycliccode.circulantsize"></a>`circulantSize` | `int` |  |
| <a name="fld-quantumquasicycliccode.polya"></a>`polyA` | `poly` |  |
| <a name="fld-quantumquasicycliccode.polyb"></a>`polyB` | `poly` |  |

### <a name="val-basefield"></a>`BaseField`

```sml
val BaseField : code -> FiniteField.field
```

`BaseField qc` returns the base finite field `F_q`.

### <a name="val-length"></a>`Length`

```sml
val Length : code -> int
```

`Length qc` returns the number of physical qudits `n`.

### <a name="val-dimension"></a>`Dimension`

```sml
val Dimension : code -> int
```

`Dimension qc` returns the number of logical qudits `k`.

### <a name="val-stabilizerrank"></a>`StabilizerRank`

```sml
val StabilizerRank : code -> int
```

`StabilizerRank qc` returns `n - k`.

### <a name="val-stabilizermatrix"></a>`StabilizerMatrix`

```sml
val StabilizerMatrix : code -> FiniteField.elt MatCtx.mat * FiniteField.elt MatCtx.mat
```

`StabilizerMatrix qc` returns `(hx, hz)`.

### <a name="val-normalizercode"></a>`NormalizerCode`

```sml
val NormalizerCode : code -> FiniteField.elt MatCtx.mat * FiniteField.elt MatCtx.mat
```

`NormalizerCode qc` returns `(nx, nz)` spanning the symplectic dual `C^perp_s`.

### <a name="val-iscss"></a>`IsCSS`

```sml
val IsCSS : code -> bool
```

`IsCSS qc` tests whether `qc` splits into pure X-type and Z-type stabilizers.

### <a name="val-symplecticweight"></a>`SymplecticWeight`

```sml
val SymplecticWeight : pauli_vec -> int
```

`SymplecticWeight v` returns the symplectic weight of Pauli vector `v`.

### <a name="val-symplecticinnerproduct"></a>`SymplecticInnerProduct`

```sml
val SymplecticInnerProduct : FiniteField.field * pauli_vec * pauli_vec -> FiniteField.elt
```

`SymplecticInnerProduct (f, u, v)` computes `u_x . v_z - u_z . v_x`.

### <a name="val-instabilizer"></a>`InStabilizer`

```sml
val InStabilizer : code * pauli_vec -> bool
```

`InStabilizer (qc, v)` tests whether `v` lies in the stabilizer `C`.

### <a name="val-innormalizer"></a>`InNormalizer`

```sml
val InNormalizer : code * pauli_vec -> bool
```

`InNormalizer (qc, v)` tests whether `v` lies in the normalizer `C^perp_s`.

### <a name="val-quantummacwilliams"></a>`QuantumMacWilliams`

```sml
val QuantumMacWilliams : {
  q : IntInf.int,
  length : int,
  stabilizerCard : IntInf.int,
  aDist : weight_dist
} -> weight_dist
```

`QuantumMacWilliams spec` transforms stabilizer distribution `A` to normalizer `B`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-quantummacwilliams.q"></a>`q` | `IntInf.int` |  |
| <a name="fld-quantummacwilliams.length"></a>`length` | `int` |  |
| <a name="fld-quantummacwilliams.stabilizercard"></a>`stabilizerCard` | `IntInf.int` |  |
| <a name="fld-quantummacwilliams.adist"></a>`aDist` | `weight_dist` |  |

### <a name="val-weightdistribution"></a>`WeightDistribution`

```sml
val WeightDistribution : CodeBudget.t -> code -> quantum_weight_dist
```

`WeightDistribution bdg qc` computes exact `(A, B)` symplectic weight distributions.

### <a name="val-quantumweightenumerator"></a>`QuantumWeightEnumerator`

```sml
val QuantumWeightEnumerator : CodeBudget.t -> code -> IntPoly.t * IntPoly.t
```

`QuantumWeightEnumerator bdg qc` returns `(A(z), B(z))` as [`IntPoly.t`](../../../math/poly/sig/INT_POLY.md#type-t) polynomials.

### <a name="val-minimumweight"></a>`MinimumWeight`

```sml
val MinimumWeight : CodeBudget.t -> code -> (min_dist_result, min_dist_partial) MathError.decision
```

`MinimumWeight bdg qc` computes the exact quantum minimum distance `d` and purity flag.

### <a name="val-quantumsingletonbound"></a>`QuantumSingletonBound`

```sml
val QuantumSingletonBound : int * int -> int
```

`QuantumSingletonBound (n, k)` returns `((n - k) div 2) + 1`.

### <a name="val-quantumhammingbound"></a>`QuantumHammingBound`

```sml
val QuantumHammingBound : IntInf.int * int * int -> int
```

`QuantumHammingBound (q, n, k)` returns the pure quantum Hamming upper bound.

### <a name="val-bkqc"></a>`BKQC`

```sml
val BKQC : IntInf.int * int * int -> bkqc_entry
```

`BKQC (q, n, k)` returns the built-in BKQC distance interval `[dMin, dMax]`.

---

<sub>Generated by runedoc from lib/compat/magma/discrete/magma\_code\_lp\_sig.sml; do not edit.</sub>
