# signature QUANTUM_CODE

[Coding Theory](../README.md) &rsaquo; Mathematics &rsaquo; **QUANTUM_CODE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 39 of 39 entries documented |
| Tests | not listed |
| Source | [lib/math/code/quantum\_code\_sig.sml](../../../../../lib/math/code/quantum_code_sig.sml) |

## Synopsis

```sml
signature QUANTUM_CODE
structure QuantumCode :> QUANTUM_CODE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`QuantumCode`](../str/QuantumCode.md) | Quantum stabilizer error-correcting codes `[[n, k, d]]_q` via the Calderbank-Rains-Shor-Sloane (CRSS) symplectic framework `(H_x \| H_z)` and additive `F_{q^2}` Hermitian view, CSS constructions, famous built-in stabilizer codes, symplectic weight enumerators `(A(z), B(z))` with the quantum MacWilliams identity, exact quantum minimum distance, and BKQC bounds (Magma V2.30 Chapter `H171`). | [lib/math/code/quantum\_code.sml](../../../../../lib/math/code/quantum_code.sml) |

Quantum stabilizer error-correcting codes `[[n, k, d]]_q` via the
Calderbank-Rains-Shor-Sloane (CRSS) symplectic framework `(H_x | H_z)` and
additive `F_{q^2}` Hermitian view, CSS constructions, famous built-in
stabilizer codes, symplectic weight enumerators `(A(z), B(z))` with the
quantum MacWilliams identity, exact quantum minimum distance, and BKQC
bounds (Magma V2.30 Chapter `H171`).

**Equivalents** Magma V2.30 `H171`, [`QuantumCode`](../str/QuantumCode.md), `CSSCode`,
`StabilizerMatrix`, `NormalizerCode`, `MinimumWeight`,
`WeightDistribution`, `QuantumWeightEnumerator`, `IsPure`,
`QuantumSingletonBound`, `BKQC`.

## Contents

[Types](#types) &middot;
[Construction and Pauli commutation](#construction-and-pauli-commutation) &middot;
[Built-in famous quantum codes](#built-in-famous-quantum-codes) &middot;
[Inspection, stabilizer/normalizer, and symplectic weights](#inspection-stabilizernormalizer-and-symplectic-weights) &middot;
[Quantum MacWilliams, weight enumerators, minimum distance, and BKQC bounds](#quantum-macwilliams-weight-enumerators-minimum-distance-and-bkqc-bounds)

## Interface

<pre>
signature QUANTUM_CODE =
sig
  type <a href="#type-t">t</a>
  type <a href="#type-pauli_vec">pauli_vec</a> = FiniteField.elt vector * FiniteField.elt vector
  type <a href="#type-poly">poly</a> = FiniteField.elt PolyCtx.poly
  type <a href="#type-weight_dist">weight_dist</a> = (int * IntInf.int) list
  type <a href="#type-quantum_weight_dist">quantum_weight_dist</a> = {
    <a href="#fld-quantum_weight_dist.adist">aDist</a> : weight_dist,
    <a href="#fld-quantum_weight_dist.bdist">bDist</a> : weight_dist
  }
  type <a href="#type-min_dist_result">min_dist_result</a> = {
    <a href="#fld-min_dist_result.distance">distance</a> : int,
    <a href="#fld-min_dist_result.ispure">isPure</a> : bool,
    <a href="#fld-min_dist_result.witness">witness</a> : pauli_vec option
  }
  type <a href="#type-min_dist_partial">min_dist_partial</a> = {
    <a href="#fld-min_dist_partial.lowerbound">lowerBound</a> : int,
    <a href="#fld-min_dist_partial.upperbound">upperBound</a> : int,
    <a href="#fld-min_dist_partial.bestwitness">bestWitness</a> : pauli_vec option,
    <a href="#fld-min_dist_partial.nodesvisited">nodesVisited</a> : int
  }
  type <a href="#type-bkqc_entry">bkqc_entry</a> = {
    <a href="#fld-bkqc_entry.q">q</a> : IntInf.int,
    <a href="#fld-bkqc_entry.n">n</a> : int,
    <a href="#fld-bkqc_entry.k">k</a> : int,
    <a href="#fld-bkqc_entry.dmin">dMin</a> : int,
    <a href="#fld-bkqc_entry.dmax">dMax</a> : int
  }
  val <a href="#val-iscommuting">isCommuting</a> : FiniteField.field * FiniteField.elt MatCtx.mat * FiniteField.elt MatCtx.mat -&gt; bool
  val <a href="#val-fromstabilizer">fromStabilizer</a> : FiniteField.field * FiniteField.elt MatCtx.mat * FiniteField.elt MatCtx.mat -&gt; t
  val <a href="#val-fromadditivecode">fromAdditiveCode</a> : AddCode.t -&gt; t
  val <a href="#val-toadditivecode">toAdditiveCode</a> : t -&gt; AddCode.t
  val <a href="#val-csscode">cssCode</a> : LinCode.t * LinCode.t -&gt; t
  val <a href="#val-csscodefromdualorthogonal">cssCodeFromDualOrthogonal</a> : LinCode.t -&gt; t
  val <a href="#val-fivequbitcode">fiveQubitCode</a> : unit -&gt; t
  val <a href="#val-steanecode">steaneCode</a> : unit -&gt; t
  val <a href="#val-shorcode">shorCode</a> : unit -&gt; t
  val <a href="#val-golayquantumcode">golayQuantumCode</a> : unit -&gt; t
  val <a href="#val-toriccode">toricCode</a> : int -&gt; t
  val <a href="#val-surfacecode">surfaceCode</a> : int -&gt; t
  val <a href="#val-quasicyclicquantum">quasiCyclicQuantum</a> : {
    <a href="#fld-quasicyclicquantum.field">field</a> : FiniteField.field,
    <a href="#fld-quasicyclicquantum.circulantsize">circulantSize</a> : int,
    <a href="#fld-quasicyclicquantum.polya">polyA</a> : poly,
    <a href="#fld-quasicyclicquantum.polyb">polyB</a> : poly
  } -&gt; t
  val <a href="#val-field">field</a> : t -&gt; FiniteField.field
  val <a href="#val-length">length</a> : t -&gt; int
  val <a href="#val-dimension">dimension</a> : t -&gt; int
  val <a href="#val-stabilizerrank">stabilizerRank</a> : t -&gt; int
  val <a href="#val-stabilizermatrix">stabilizerMatrix</a> : t -&gt; FiniteField.elt MatCtx.mat * FiniteField.elt MatCtx.mat
  val <a href="#val-normalizermatrix">normalizerMatrix</a> : t -&gt; FiniteField.elt MatCtx.mat * FiniteField.elt MatCtx.mat
  val <a href="#val-iscss">isCss</a> : t -&gt; bool
  val <a href="#val-symplecticweight">symplecticWeight</a> : pauli_vec -&gt; int
  val <a href="#val-symplecticinner">symplecticInner</a> : FiniteField.field * pauli_vec * pauli_vec -&gt; FiniteField.elt
  val <a href="#val-instabilizer">inStabilizer</a> : t * pauli_vec -&gt; bool
  val <a href="#val-innormalizer">inNormalizer</a> : t * pauli_vec -&gt; bool
  val <a href="#val-quantummacwilliams">quantumMacWilliams</a> : {
    <a href="#fld-quantummacwilliams.q">q</a> : IntInf.int,
    <a href="#fld-quantummacwilliams.length">length</a> : int,
    <a href="#fld-quantummacwilliams.stabilizercard">stabilizerCard</a> : IntInf.int,
    <a href="#fld-quantummacwilliams.adist">aDist</a> : weight_dist
  } -&gt; weight_dist
  val <a href="#val-weightdistributions">weightDistributions</a> : CodeBudget.t -&gt; t -&gt; quantum_weight_dist
  val <a href="#val-weightenumerators">weightEnumerators</a> : CodeBudget.t -&gt; t -&gt; IntPoly.t * IntPoly.t
  val <a href="#val-minimumdistance">minimumDistance</a> : CodeBudget.t -&gt; t -&gt; (min_dist_result, min_dist_partial) MathError.decision
  val <a href="#val-quantumsingletonbound">quantumSingletonBound</a> : int * int -&gt; int
  val <a href="#val-quantumhammingbound">quantumHammingBound</a> : IntInf.int * int * int -&gt; int
  val <a href="#val-bkqcbounds">bkqcBounds</a> : IntInf.int * int * int -&gt; bkqc_entry
end
</pre>

## Types

### <a name="type-t"></a>`t`

```sml
type t
```

Immutable CRSS quantum stabilizer code `[[n, k, d]]_q` over `F_q`.

### <a name="type-pauli_vec"></a>`pauli_vec`

```sml
type pauli_vec = FiniteField.elt vector * FiniteField.elt vector
```

Symplectic Pauli vector `(xPart, zPart)` in `F_q^n x F_q^n`.

### <a name="type-poly"></a>`poly`

```sml
type poly = FiniteField.elt PolyCtx.poly
```

Univariate polynomial over [`FiniteField.elt`](../../algebra/sig/FINITE_FIELD_MOD.md#type-elt) (ascending coefficients).

### <a name="type-weight_dist"></a>`weight_dist`

```sml
type weight_dist = (int * IntInf.int) list
```

Sorted ascending symplectic `(weight, count)` distribution with `count > 0`.

### <a name="type-quantum_weight_dist"></a>`quantum_weight_dist`

```sml
type quantum_weight_dist = {
  aDist : weight_dist,
  bDist : weight_dist
}
```

Pair `(aDist, bDist)` of stabilizer (`A`) and normalizer (`B`) symplectic weight distributions.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-quantum_weight_dist.adist"></a>`aDist` | `weight_dist` | Symplectic weight distribution `A(z)` of the stabilizer `C`. |
| <a name="fld-quantum_weight_dist.bdist"></a>`bDist` | `weight_dist` | Symplectic weight distribution `B(z)` of the normalizer `C^perp_s`. |

### <a name="type-min_dist_result"></a>`min_dist_result`

```sml
type min_dist_result = {
  distance : int,
  isPure : bool,
  witness : pauli_vec option
}
```

Exact quantum minimum distance `d` and optional logical operator witness in `C^perp_s \ C`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-min_dist_result.distance"></a>`distance` | `int` | Exact quantum minimum distance `d` (`>= 1` for `n >= 1`). |
| <a name="fld-min_dist_result.ispure"></a>`isPure` | `bool` | `true` iff no nonzero stabilizer element has weight `< d`. |
| <a name="fld-min_dist_result.witness"></a>`witness` | `pauli_vec option` | Logical operator attaining weight `d`, when recovered. |

### <a name="type-min_dist_partial"></a>`min_dist_partial`

```sml
type min_dist_partial = {
  lowerBound : int,
  upperBound : int,
  bestWitness : pauli_vec option,
  nodesVisited : int
}
```

Partial minimum-distance bounds returned when budget is exhausted.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-min_dist_partial.lowerbound"></a>`lowerBound` | `int` | Proved lower bound on quantum minimum distance. |
| <a name="fld-min_dist_partial.upperbound"></a>`upperBound` | `int` | Best upper bound found so far. |
| <a name="fld-min_dist_partial.bestwitness"></a>`bestWitness` | `pauli_vec option` | Lowest-weight logical operator found so far. |
| <a name="fld-min_dist_partial.nodesvisited"></a>`nodesVisited` | `int` | Search combinations visited before budget cutoff. |

### <a name="type-bkqc_entry"></a>`bkqc_entry`

```sml
type bkqc_entry = {
  q : IntInf.int,
  n : int,
  k : int,
  dMin : int,
  dMax : int
}
```

Best-known quantum code (BKQC) minimum-distance interval `[dMin, dMax]` for `[[n, k]]_q`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bkqc_entry.q"></a>`q` | `IntInf.int` | Base field cardinality `q`. |
| <a name="fld-bkqc_entry.n"></a>`n` | `int` | Physical qudit count `n`. |
| <a name="fld-bkqc_entry.k"></a>`k` | `int` | Logical qudit count `k`. |
| <a name="fld-bkqc_entry.dmin"></a>`dMin` | `int` | Best known achievable minimum distance lower bound. |
| <a name="fld-bkqc_entry.dmax"></a>`dMax` | `int` | Best known theoretical minimum distance upper bound. |

## Construction and Pauli commutation

### <a name="val-iscommuting"></a>`isCommuting`

```sml
val isCommuting : FiniteField.field * FiniteField.elt MatCtx.mat * FiniteField.elt MatCtx.mat -> bool
```

`isCommuting (f, hx, hz)` tests the exact symplectic Pauli commutation law `hx * hz^T - hz * hx^T = 0` over `f`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if `hx` and `hz` have incompatible shapes.

### <a name="val-fromstabilizer"></a>`fromStabilizer`

```sml
val fromStabilizer : FiniteField.field * FiniteField.elt MatCtx.mat * FiniteField.elt MatCtx.mat -> t
```

`fromStabilizer (f, hx, hz)` constructs the stabilizer code defined by commuting `(hx | hz)` over `f`.

Computes canonical RREF of `(hx | hz)` verifying `hx * hz^T - hz * hx^T = 0` and `rank <= n`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if rows do not commute, or `DimensionMismatch` on shape mismatch.

**Equivalents** Magma V2.30 [`QuantumCode`](../str/QuantumCode.md).

### <a name="val-fromadditivecode"></a>`fromAdditiveCode`

```sml
val fromAdditiveCode : AddCode.t -> t
```

`fromAdditiveCode addCode` converts a symplectic self-orthogonal `F_q`\-additive code over `F_{q^2}` to a quantum stabilizer code.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `AddCode.extDegree addCode <> 2` or `addCode` is not symplectic self-orthogonal.

**Equivalents** Magma V2.30 [`QuantumCode`](../str/QuantumCode.md) (from additive `GF(q^2)` code).

### <a name="val-toadditivecode"></a>`toAdditiveCode`

```sml
val toAdditiveCode : t -> AddCode.t
```

`toAdditiveCode qc` exposes `qc` as its exact symplectic self-orthogonal `F_q`\-additive code over `F_{q^2}`.

### <a name="val-csscode"></a>`cssCode`

```sml
val cssCode : LinCode.t * LinCode.t -> t
```

`cssCode (c1, c2)` constructs the CSS quantum code `[[n, k1 - k2, d]]_q` from classical codes with `c2 <= c1`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch`, `DimensionMismatch`, or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `c2` is not a subcode of `c1`.

**Equivalents** Magma V2.30 `CSSCode`.

### <a name="val-csscodefromdualorthogonal"></a>`cssCodeFromDualOrthogonal`

```sml
val cssCodeFromDualOrthogonal : LinCode.t -> t
```

`cssCodeFromDualOrthogonal c` constructs `cssCode (c, LinCode.dual c)` when `C^perp <= C`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `LinCode.dual c` is not a subcode of `c`.

## Built-in famous quantum codes

### <a name="val-fivequbitcode"></a>`fiveQubitCode`

```sml
val fiveQubitCode : unit -> t
```

`fiveQubitCode ()` builds the perfect `[[5, 1, 3]]_2` Laflamme-Bennett stabilizer code.

### <a name="val-steanecode"></a>`steaneCode`

```sml
val steaneCode : unit -> t
```

`steaneCode ()` builds the `[[7, 1, 3]]_2` CSS Steane code from binary `[7, 4, 3]` Hamming.

### <a name="val-shorcode"></a>`shorCode`

```sml
val shorCode : unit -> t
```

`shorCode ()` builds the degenerate `[[9, 1, 3]]_2` Shor CSS code.

### <a name="val-golayquantumcode"></a>`golayQuantumCode`

```sml
val golayQuantumCode : unit -> t
```

`golayQuantumCode ()` builds the `[[23, 1, 7]]_2` CSS quantum Golay code from `G_23`.

### <a name="val-toriccode"></a>`toricCode`

```sml
val toricCode : int -> t
```

`toricCode l` builds Kitaev's `[[2 * l^2, 2, l]]_2` periodic toric surface code (`l >= 2`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `l < 2` or `Budget` if `2 * l^2` exceeds budget.

### <a name="val-surfacecode"></a>`surfaceCode`

```sml
val surfaceCode : int -> t
```

`surfaceCode l` builds the planar `[[l^2 + (l - 1)^2, 1, l]]_2` surface code (`l >= 2`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `l < 2` or `Budget` if oversized.

### <a name="val-quasicyclicquantum"></a>`quasiCyclicQuantum`

```sml
val quasiCyclicQuantum : {
  field : FiniteField.field,
  circulantSize : int,
  polyA : poly,
  polyB : poly
} -> t
```

`quasiCyclicQuantum spec` builds a generalized-bicycle CSS quantum code of length `2 * circulantSize` from `(polyA, polyB)`.

Sets `H_x = [A | B]` and `H_z = [B^T | -A^T]` for circulants `A, B`, which always commute.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `circulantSize < 1` or `Budget` if oversized.

**Equivalents** Magma V2.30 `QuantumQuasiCyclicCode`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-quasicyclicquantum.field"></a>`field` | `FiniteField.field` |  |
| <a name="fld-quasicyclicquantum.circulantsize"></a>`circulantSize` | `int` |  |
| <a name="fld-quasicyclicquantum.polya"></a>`polyA` | `poly` |  |
| <a name="fld-quasicyclicquantum.polyb"></a>`polyB` | `poly` |  |

## Inspection, stabilizer/normalizer, and symplectic weights

### <a name="val-field"></a>`field`

```sml
val field : t -> FiniteField.field
```

`field qc` returns the base finite field `F_q`.

### <a name="val-length"></a>`length`

```sml
val length : t -> int
```

`length qc` returns the number of physical qudits `n`.

### <a name="val-dimension"></a>`dimension`

```sml
val dimension : t -> int
```

`dimension qc` returns the number of logical encoded qudits `k = n - s`.

### <a name="val-stabilizerrank"></a>`stabilizerRank`

```sml
val stabilizerRank : t -> int
```

`stabilizerRank qc` returns the number of independent stabilizer generators `s = n - k`.

### <a name="val-stabilizermatrix"></a>`stabilizerMatrix`

```sml
val stabilizerMatrix : t -> FiniteField.elt MatCtx.mat * FiniteField.elt MatCtx.mat
```

`stabilizerMatrix qc` returns `(hx, hz)` of shape `s`\-by-`n` each.

**Equivalents** Magma V2.30 `StabilizerMatrix`.

### <a name="val-normalizermatrix"></a>`normalizerMatrix`

```sml
val normalizerMatrix : t -> FiniteField.elt MatCtx.mat * FiniteField.elt MatCtx.mat
```

`normalizerMatrix qc` returns `(nx, nz)` of shape `(n + k)`\-by-`n` spanning the symplectic dual `C^perp_s`.

**Equivalents** Magma V2.30 `NormalizerCode`.

### <a name="val-iscss"></a>`isCss`

```sml
val isCss : t -> bool
```

`isCss qc` returns `true` iff every canonical stabilizer generator is purely X-type or purely Z-type.

### <a name="val-symplecticweight"></a>`symplecticWeight`

```sml
val symplecticWeight : pauli_vec -> int
```

`symplecticWeight v` returns `|{j : x_j <> 0 orelse z_j <> 0}|`.

### <a name="val-symplecticinner"></a>`symplecticInner`

```sml
val symplecticInner : FiniteField.field * pauli_vec * pauli_vec -> FiniteField.elt
```

`symplecticInner (f, u, v)` computes `u_x . v_z - u_z . v_x` in `f`.

### <a name="val-instabilizer"></a>`inStabilizer`

```sml
val inStabilizer : t * pauli_vec -> bool
```

`inStabilizer (qc, v)` tests whether Pauli vector `v` lies in the stabilizer `C`.

### <a name="val-innormalizer"></a>`inNormalizer`

```sml
val inNormalizer : t * pauli_vec -> bool
```

`inNormalizer (qc, v)` tests whether Pauli vector `v` commutes with every stabilizer (`v in C^perp_s`).

## Quantum MacWilliams, weight enumerators, minimum distance, and BKQC bounds

### <a name="val-quantummacwilliams"></a>`quantumMacWilliams`

```sml
val quantumMacWilliams : {
  q : IntInf.int,
  length : int,
  stabilizerCard : IntInf.int,
  aDist : weight_dist
} -> weight_dist
```

`quantumMacWilliams spec` transforms stabilizer symplectic weight distribution `A(z)` to normalizer `B(z)` with `Q = q^2`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if parameters are invalid or results are non-integral.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-quantummacwilliams.q"></a>`q` | `IntInf.int` |  |
| <a name="fld-quantummacwilliams.length"></a>`length` | `int` |  |
| <a name="fld-quantummacwilliams.stabilizercard"></a>`stabilizerCard` | `IntInf.int` |  |
| <a name="fld-quantummacwilliams.adist"></a>`aDist` | `weight_dist` |  |

### <a name="val-weightdistributions"></a>`weightDistributions`

```sml
val weightDistributions : CodeBudget.t -> t -> quantum_weight_dist
```

`weightDistributions bdg qc` computes exact `(A, B)` symplectic weight distributions of `qc`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if `q^(n - k)` exceeds `#maxCodewords bdg`.

**Equivalents** Magma V2.30 `WeightDistribution`.

### <a name="val-weightenumerators"></a>`weightEnumerators`

```sml
val weightEnumerators : CodeBudget.t -> t -> IntPoly.t * IntPoly.t
```

`weightEnumerators bdg qc` returns `(A(z), B(z))` as exact [`IntPoly.t`](../../poly/sig/INT_POLY.md#type-t) polynomials.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if `q^(n - k)` exceeds `#maxCodewords bdg`.

**Equivalents** Magma V2.30 `QuantumWeightEnumerator`.

### <a name="val-minimumdistance"></a>`minimumDistance`

```sml
val minimumDistance : CodeBudget.t -> t -> (min_dist_result, min_dist_partial) MathError.decision
```

`minimumDistance bdg qc` computes the exact quantum minimum distance `d = min {wt_s(v) : v in C^perp_s \ C}` (or stabilizer min weight if `k = 0`).

Uses exact MacWilliams / CSS Zimmermann decomposition and returns [`MathError.Undetermined`](../../algebra/sig/MATH_ERROR.md#con-undetermined) cleanly if budget is exhausted.

**Equivalents** Magma V2.30 `MinimumWeight`.

### <a name="val-quantumsingletonbound"></a>`quantumSingletonBound`

```sml
val quantumSingletonBound : int * int -> int
```

`quantumSingletonBound (n, k)` returns the Knill-Laflamme quantum Singleton upper bound `((n - k) div 2) + 1`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 0` or `k < 0` or `k > n`.

**Equivalents** Magma V2.30 `QuantumSingletonBound`.

### <a name="val-quantumhammingbound"></a>`quantumHammingBound`

```sml
val quantumHammingBound : IntInf.int * int * int -> int
```

`quantumHammingBound (q, n, k)` returns the pure quantum Hamming (sphere-packing) upper bound on `d`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) on invalid parameters.

### <a name="val-bkqcbounds"></a>`bkqcBounds`

```sml
val bkqcBounds : IntInf.int * int * int -> bkqc_entry
```

`bkqcBounds (q, n, k)` returns the built-in BKQC interval `[dMin, dMax]` for `[[n, k]]_q`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `q < 2` or `n < 0` or `k < 0` or `k > n`.

**Equivalents** Magma V2.30 `BKQC`.

---

<sub>Generated by runedoc from lib/math/code/quantum\_code\_sig.sml; do not edit.</sub>
