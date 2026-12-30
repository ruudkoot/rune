# signature LIN_CODE

[Coding Theory](../README.md) &rsaquo; Mathematics &rsaquo; **LIN_CODE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 78 of 78 entries documented |
| Tests | not listed |
| Source | [lib/math/code/lin\_code\_sig.sml](../../../../../lib/math/code/lin_code_sig.sml) |

## Synopsis

```sml
signature LIN_CODE
structure LinCode :> LIN_CODE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`LinCode`](../str/LinCode.md) | Linear `[n, k]` error-correcting codes over arbitrary finite fields `FiniteField.field` following Magma V2.30 Chapter `H165`. | [lib/math/code/lin\_code.sml](../../../../../lib/math/code/lin_code.sml) |

Linear `[n, k]` error-correcting codes over arbitrary finite fields
[`FiniteField.field`](../../algebra/sig/FINITE_FIELD_MOD.md#type-field) following Magma V2.30 Chapter `H165` row-vector
conventions (`G * H^T = 0`).

Provides canonical standard forms, duals, puncture/shorten/extend/Plotkin
constructions, classical algebraic families (Hamming, Simplex, Golay,
cyclic, constacyclic, BCH, Reed-Solomon, GRS, Reed-Muller, Quadratic
Residue, classical Goppa), Brouwer-Zimmermann minimum weight, exact weight
enumerators with MacWilliams transform, coset leaders and covering radius,
syndrome and Berlekamp-Massey/Forney decoding, nauty automorphism groups
and monomial equivalence, classical bounds, and pure BKLC table lookup.

**Equivalents** Magma V2.30 `H165`, `LinearCode`, `StandardForm`, `Dual`,
`PunctureCode`, `ShortenCode`, `ExtendCode`, `PlotkinSum`, `DirectSum`,
`Hull`, `HammingCode`, `SimplexCode`, `GolayCode`, `CyclicCode`,
`ConstaCyclicCode`, `BCHCode`, `ReedSolomonCode`, `ReedMullerCode`,
`QRCode`, `GoppaCode`, `MinimumWeight`, `WeightDistribution`,
`WeightEnumerator`, `MacWilliamsTransform`, `CosetLeaders`,
`CoveringRadius`, `Decode`, `AutomorphismGroup`, `PermutationGroup`,
`IsEquivalent`, `BKLC`.

## Contents

[Types](#types) &middot;
[Core construction and inspection](#core-construction-and-inspection) &middot;
[Duals and structural constructions](#duals-and-structural-constructions) &middot;
[Algebraic code families](#algebraic-code-families) &middot;
[Minimum weight, weight distribution, MacWilliams, and coset leaders](#minimum-weight-weight-distribution-macwilliams-and-coset-leaders) &middot;
[Decoding](#decoding) &middot;
[Automorphism groups and monomial equivalence](#automorphism-groups-and-monomial-equivalence) &middot;
[Classical bounds and BKLC table](#classical-bounds-and-bklc-table)

## Interface

<pre>
signature LIN_CODE =
sig
  type <a href="#type-t">t</a>
  type <a href="#type-codeword">codeword</a> = FiniteField.elt vector
  type <a href="#type-poly">poly</a> = FiniteField.elt PolyCtx.poly
  type <a href="#type-weight_dist">weight_dist</a> = (int * IntInf.int) list
  type <a href="#type-min_weight_result">min_weight_result</a> = {
    <a href="#fld-min_weight_result.distance">distance</a> : int,
    <a href="#fld-min_weight_result.witness">witness</a> : codeword option
  }
  type <a href="#type-min_weight_partial">min_weight_partial</a> = {
    <a href="#fld-min_weight_partial.lowerbound">lowerBound</a> : int,
    <a href="#fld-min_weight_partial.upperbound">upperBound</a> : int,
    <a href="#fld-min_weight_partial.bestwitness">bestWitness</a> : codeword option,
    <a href="#fld-min_weight_partial.nodesvisited">nodesVisited</a> : int
  }
  type <a href="#type-aut_group">aut_group</a> = {
    <a href="#fld-aut_group.generators">generators</a> : Perm.t list,
    <a href="#fld-aut_group.order">order</a> : IntInf.int,
    <a href="#fld-aut_group.orbits">orbits</a> : int list list
  }
  type <a href="#type-standard_form">standard_form</a> = {
    <a href="#fld-standard_form.code">code</a> : t,
    <a href="#fld-standard_form.perm">perm</a> : Perm.t,
    <a href="#fld-standard_form.generator">generator</a> : FiniteField.elt MatCtx.mat,
    <a href="#fld-standard_form.paritycheck">parityCheck</a> : FiniteField.elt MatCtx.mat
  }
  type <a href="#type-bklc_entry">bklc_entry</a> = {
    <a href="#fld-bklc_entry.q">q</a> : IntInf.int,
    <a href="#fld-bklc_entry.n">n</a> : int,
    <a href="#fld-bklc_entry.k">k</a> : int,
    <a href="#fld-bklc_entry.dmin">dMin</a> : int,
    <a href="#fld-bklc_entry.dmax">dMax</a> : int
  }
  type <a href="#type-bklc_hook">bklc_hook</a> = IntInf.int * int * int -&gt; bklc_entry option
  val <a href="#val-fromgeneratormatrix">fromGeneratorMatrix</a> : FiniteField.field * FiniteField.elt MatCtx.mat -&gt; t
  val <a href="#val-fromparitycheckmatrix">fromParityCheckMatrix</a> : FiniteField.field * FiniteField.elt MatCtx.mat -&gt; t
  val <a href="#val-zerocode">zeroCode</a> : FiniteField.field * int -&gt; t
  val <a href="#val-universecode">universeCode</a> : FiniteField.field * int -&gt; t
  val <a href="#val-repetitioncode">repetitionCode</a> : FiniteField.field * int -&gt; t
  val <a href="#val-evenweightcode">evenWeightCode</a> : FiniteField.field * int -&gt; t
  val <a href="#val-field">field</a> : t -&gt; FiniteField.field
  val <a href="#val-length">length</a> : t -&gt; int
  val <a href="#val-dimension">dimension</a> : t -&gt; int
  val <a href="#val-redundancy">redundancy</a> : t -&gt; int
  val <a href="#val-cardinality">cardinality</a> : t -&gt; IntInf.int
  val <a href="#val-rate">rate</a> : t -&gt; Rational.t
  val <a href="#val-generatormatrix">generatorMatrix</a> : t -&gt; FiniteField.elt MatCtx.mat
  val <a href="#val-paritycheckmatrix">parityCheckMatrix</a> : t -&gt; FiniteField.elt MatCtx.mat
  val <a href="#val-pivots">pivots</a> : t -&gt; int vector
  val <a href="#val-standardform">standardForm</a> : t -&gt; standard_form
  val <a href="#val-equal">equal</a> : t * t -&gt; bool
  val <a href="#val-issubcode">isSubcode</a> : t * t -&gt; bool
  val <a href="#val-member">member</a> : t * codeword -&gt; bool
  val <a href="#val-encode">encode</a> : t * codeword -&gt; codeword
  val <a href="#val-syndrome">syndrome</a> : t * codeword -&gt; codeword
  val <a href="#val-hammingweight">hammingWeight</a> : codeword -&gt; int
  val <a href="#val-hammingdistance">hammingDistance</a> : codeword * codeword -&gt; int
  val <a href="#val-applyperm">applyPerm</a> : Perm.t * codeword -&gt; codeword
  val <a href="#val-permutecode">permuteCode</a> : Perm.t * t -&gt; t
  val <a href="#val-dual">dual</a> : t -&gt; t
  val <a href="#val-isselforthogonal">isSelfOrthogonal</a> : t -&gt; bool
  val <a href="#val-isselfdual">isSelfDual</a> : t -&gt; bool
  val <a href="#val-puncture">puncture</a> : t * int list -&gt; t
  val <a href="#val-shorten">shorten</a> : t * int list -&gt; t
  val <a href="#val-extend">extend</a> : t -&gt; t
  val <a href="#val-plotkin">plotkin</a> : t * t -&gt; t
  val <a href="#val-directsum">directSum</a> : t * t -&gt; t
  val <a href="#val-sum">sum</a> : t * t -&gt; t
  val <a href="#val-intersect">intersect</a> : t * t -&gt; t
  val <a href="#val-hull">hull</a> : t -&gt; t
  val <a href="#val-subcode">subcode</a> : t * codeword list -&gt; t
  val <a href="#val-hammingcode">hammingCode</a> : FiniteField.field * int -&gt; t
  val <a href="#val-simplexcode">simplexCode</a> : FiniteField.field * int -&gt; t
  val <a href="#val-binarygolay23">binaryGolay23</a> : unit -&gt; t
  val <a href="#val-binarygolay24">binaryGolay24</a> : unit -&gt; t
  val <a href="#val-ternarygolay11">ternaryGolay11</a> : unit -&gt; t
  val <a href="#val-ternarygolay12">ternaryGolay12</a> : unit -&gt; t
  val <a href="#val-cycliccode">cyclicCode</a> : FiniteField.field * int * poly -&gt; t
  val <a href="#val-constacycliccode">constacyclicCode</a> : FiniteField.field * int * FiniteField.elt * poly -&gt; t
  val <a href="#val-bchcode">bchCode</a> : {<a href="#fld-bchcode.field">field</a> : FiniteField.field, <a href="#fld-bchcode.length">length</a> : int, <a href="#fld-bchcode.delta">delta</a> : int, <a href="#fld-bchcode.b">b</a> : int} -&gt; t
  val <a href="#val-reedsolomoncode">reedSolomonCode</a> : FiniteField.field * int -&gt; t
  val <a href="#val-generalizedreedsolomon">generalizedReedSolomon</a> :
      FiniteField.field * {<a href="#fld-generalizedreedsolomon.evalpoints">evalPoints</a> : FiniteField.elt vector, <a href="#fld-generalizedreedsolomon.multipliers">multipliers</a> : FiniteField.elt vector, <a href="#fld-generalizedreedsolomon.dimension">dimension</a> : int} -&gt; t
  val <a href="#val-reedmullercode">reedMullerCode</a> : int * int -&gt; t
  val <a href="#val-quadraticresiduecode">quadraticResidueCode</a> : FiniteField.field * int -&gt; t
  val <a href="#val-classicalgoppacode">classicalGoppaCode</a> : {
    <a href="#fld-classicalgoppacode.basefield">baseField</a> : FiniteField.field,
    <a href="#fld-classicalgoppacode.extfield">extField</a> : FiniteField.field,
    <a href="#fld-classicalgoppacode.goppapoly">goppaPoly</a> : poly,
    <a href="#fld-classicalgoppacode.support">support</a> : FiniteField.elt vector
  } -&gt; t
  val <a href="#val-minimumweight">minimumWeight</a> : CodeBudget.t -&gt; t -&gt; (min_weight_result, min_weight_partial) MathError.decision
  val <a href="#val-weightdistribution">weightDistribution</a> : CodeBudget.t -&gt; t -&gt; weight_dist
  val <a href="#val-weightenumerator">weightEnumerator</a> : CodeBudget.t -&gt; t -&gt; IntPoly.t
  val <a href="#val-macwilliams">macWilliams</a> : {<a href="#fld-macwilliams.q">q</a> : IntInf.int, <a href="#fld-macwilliams.length">length</a> : int, <a href="#fld-macwilliams.card">card</a> : IntInf.int, <a href="#fld-macwilliams.weightdist">weightDist</a> : weight_dist} -&gt; weight_dist
  val <a href="#val-cosetleaders">cosetLeaders</a> : CodeBudget.t -&gt; t -&gt; (codeword * codeword) list
  val <a href="#val-coveringradius">coveringRadius</a> : CodeBudget.t -&gt; t -&gt; int
  val <a href="#val-syndromedecode">syndromeDecode</a> : CodeBudget.t -&gt; t * codeword -&gt; codeword option
  val <a href="#val-decodebchrs">decodeBchRs</a> : {
    <a href="#fld-decodebchrs.code">code</a> : t,
    <a href="#fld-decodebchrs.extfield">extField</a> : FiniteField.field,
    <a href="#fld-decodebchrs.alpha">alpha</a> : FiniteField.elt,
    <a href="#fld-decodebchrs.b">b</a> : int,
    <a href="#fld-decodebchrs.t">t</a> : int
  } -&gt; codeword -&gt; codeword option
  val <a href="#val-automorphismgroup">automorphismGroup</a> : CodeBudget.t -&gt; t -&gt; aut_group
  val <a href="#val-permutationgroup">permutationGroup</a> : CodeBudget.t -&gt; t -&gt; aut_group
  val <a href="#val-ismonomiallyequivalent">isMonomiallyEquivalent</a> : CodeBudget.t -&gt; t * t -&gt; bool
  val <a href="#val-singletonbound">singletonBound</a> : int * int -&gt; int
  val <a href="#val-hammingbound">hammingBound</a> : IntInf.int * int * int -&gt; int
  val <a href="#val-plotkinbound">plotkinBound</a> : IntInf.int * int * int -&gt; int
  val <a href="#val-griesmerbound">griesmerBound</a> : IntInf.int * int * int -&gt; int
  val <a href="#val-gilbertvarshamovbound">gilbertVarshamovBound</a> : IntInf.int * int * int -&gt; int
  val <a href="#val-bklcbounds">bklcBounds</a> : bklc_hook option -&gt; IntInf.int * int * int -&gt; bklc_entry
end
</pre>

## Types

### <a name="type-t"></a>`t`

```sml
type t
```

Immutable linear `[n, k]` code over a [`FiniteField.field`](../../algebra/sig/FINITE_FIELD_MOD.md#type-field), stored in canonical RREF.

### <a name="type-codeword"></a>`codeword`

```sml
type codeword = FiniteField.elt vector
```

Row-vector codeword of length `n` over [`FiniteField.elt`](../../algebra/sig/FINITE_FIELD_MOD.md#type-elt).

### <a name="type-poly"></a>`poly`

```sml
type poly = FiniteField.elt PolyCtx.poly
```

Univariate polynomial over [`FiniteField.elt`](../../algebra/sig/FINITE_FIELD_MOD.md#type-elt) (ascending coefficients).

### <a name="type-weight_dist"></a>`weight_dist`

```sml
type weight_dist = (int * IntInf.int) list
```

Sorted ascending list of `(weight, count)` pairs with `count > 0`.

### <a name="type-min_weight_result"></a>`min_weight_result`

```sml
type min_weight_result = {
  distance : int,
  witness : codeword option
}
```

Exact minimum Hamming distance and a witnessing nonzero codeword (`NONE` for zero code).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-min_weight_result.distance"></a>`distance` | `int` | Exact minimum weight (`0` for a zero-dimensional code). |
| <a name="fld-min_weight_result.witness"></a>`witness` | `codeword option` | Nonzero codeword attaining `distance`, or `NONE` when `k = 0`. |

### <a name="type-min_weight_partial"></a>`min_weight_partial`

```sml
type min_weight_partial = {
  lowerBound : int,
  upperBound : int,
  bestWitness : codeword option,
  nodesVisited : int
}
```

Partial Brouwer-Zimmermann bounds returned when node budget is exhausted.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-min_weight_partial.lowerbound"></a>`lowerBound` | `int` | Proved lower bound on minimum distance. |
| <a name="fld-min_weight_partial.upperbound"></a>`upperBound` | `int` | Best upper bound found so far. |
| <a name="fld-min_weight_partial.bestwitness"></a>`bestWitness` | `codeword option` | Lowest-weight nonzero codeword found so far. |
| <a name="fld-min_weight_partial.nodesvisited"></a>`nodesVisited` | `int` | Number of row combinations evaluated before stopping. |

### <a name="type-aut_group"></a>`aut_group`

```sml
type aut_group = {
  generators : Perm.t list,
  order : IntInf.int,
  orbits : int list list
}
```

Automorphism group summary via [`GraphIso.canonicalNauty`](../../../graph/sig/GRAPH_ISO.md#val-canonicalnauty) using right-action [`Perm.t`](../../algebra/sig/PERM.md#type-t) generators.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-aut_group.generators"></a>`generators` | `Perm.t list` | Right-action generators on `1..n` (or `1..n*(q-1)` for monomial). |
| <a name="fld-aut_group.order"></a>`order` | `IntInf.int` | Exact automorphism group order. |
| <a name="fld-aut_group.orbits"></a>`orbits` | `int list list` | Disjoint orbits of the generator action. |

### <a name="type-standard_form"></a>`standard_form`

```sml
type standard_form = {
  code : t,
  perm : Perm.t,
  generator : FiniteField.elt MatCtx.mat,
  parityCheck : FiniteField.elt MatCtx.mat
}
```

Systematic standard-form presentation `[I_k | A]` under column permutation `perm`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-standard_form.code"></a>`code` | `t` | Equivalent code in systematic standard form. |
| <a name="fld-standard_form.perm"></a>`perm` | `Perm.t` | 1-based right-action column permutation `c -> code`. |
| <a name="fld-standard_form.generator"></a>`generator` | `FiniteField.elt MatCtx.mat` | Systematic `k`\-by-`n` generator matrix `[I_k \| A]`. |
| <a name="fld-standard_form.paritycheck"></a>`parityCheck` | `FiniteField.elt MatCtx.mat` | Systematic `(n-k)`\-by-`n` parity-check `[-A^T \| I]`. |

### <a name="type-bklc_entry"></a>`bklc_entry`

```sml
type bklc_entry = {
  q : IntInf.int,
  n : int,
  k : int,
  dMin : int,
  dMax : int
}
```

Best-known linear code (BKLC) minimum-distance interval `[dMin, dMax]` for `[n, k]_q`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bklc_entry.q"></a>`q` | `IntInf.int` | Field cardinality `q`. |
| <a name="fld-bklc_entry.n"></a>`n` | `int` | Code length `n`. |
| <a name="fld-bklc_entry.k"></a>`k` | `int` | Code dimension `k`. |
| <a name="fld-bklc_entry.dmin"></a>`dMin` | `int` | Best known achievable minimum distance lower bound. |
| <a name="fld-bklc_entry.dmax"></a>`dMax` | `int` | Best known theoretical minimum distance upper bound. |

### <a name="type-bklc_hook"></a>`bklc_hook`

```sml
type bklc_hook = IntInf.int * int * int -> bklc_entry option
```

Pure lookup hook supplying external BKLC entries for `(q, n, k)` without I/O.

## Core construction and inspection

### <a name="val-fromgeneratormatrix"></a>`fromGeneratorMatrix`

```sml
val fromGeneratorMatrix : FiniteField.field * FiniteField.elt MatCtx.mat -> t
```

`fromGeneratorMatrix (f, g)` builds the linear code over `f` spanned by rows of `g`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` on ragged rows or `Budget` if oversized.

**Equivalents** Magma V2.30 `LinearCode`.

### <a name="val-fromparitycheckmatrix"></a>`fromParityCheckMatrix`

```sml
val fromParityCheckMatrix : FiniteField.field * FiniteField.elt MatCtx.mat -> t
```

`fromParityCheckMatrix (f, h)` builds `{c : c * h^T = 0}` over finite field `f`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` on ragged rows or `Budget` if oversized.

**Equivalents** Magma V2.30 `LinearCode` (from parity check).

### <a name="val-zerocode"></a>`zeroCode`

```sml
val zeroCode : FiniteField.field * int -> t
```

`zeroCode (f, n)` constructs the `[n, 0]` zero code over `f`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 0`.

### <a name="val-universecode"></a>`universeCode`

```sml
val universeCode : FiniteField.field * int -> t
```

`universeCode (f, n)` constructs the `[n, n, 1]` ambient code `F_q^n`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 0`.

### <a name="val-repetitioncode"></a>`repetitionCode`

```sml
val repetitionCode : FiniteField.field * int -> t
```

`repetitionCode (f, n)` constructs the `[n, 1, n]` repetition code over `f` (`n >= 1`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 1`.

**Equivalents** Magma V2.30 `RepetitionCode`.

### <a name="val-evenweightcode"></a>`evenWeightCode`

```sml
val evenWeightCode : FiniteField.field * int -> t
```

`evenWeightCode (f, n)` constructs the `[n, n - 1, 2]` zero-sum code over `f` (`n >= 1`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 1`.

**Equivalents** Magma V2.30 `ZeroSumCode`.

### <a name="val-field"></a>`field`

```sml
val field : t -> FiniteField.field
```

`field c` returns the underlying [`FiniteField.field`](../../algebra/sig/FINITE_FIELD_MOD.md#type-field) of `c`.

### <a name="val-length"></a>`length`

```sml
val length : t -> int
```

`length c` returns the block length `n` of `c`.

**Equivalents** Magma V2.30 `Length`.

### <a name="val-dimension"></a>`dimension`

```sml
val dimension : t -> int
```

`dimension c` returns the `F_q`\-dimension `k` of `c`.

**Equivalents** Magma V2.30 `Dimension`.

### <a name="val-redundancy"></a>`redundancy`

```sml
val redundancy : t -> int
```

`redundancy c` returns `n - k`.

### <a name="val-cardinality"></a>`cardinality`

```sml
val cardinality : t -> IntInf.int
```

`cardinality c` returns the exact codeword count `q^k`.

**Equivalents** Magma V2.30 `#`.

### <a name="val-rate"></a>`rate`

```sml
val rate : t -> Rational.t
```

`rate c` returns the exact information rate `k / n` (`0` if `n = 0`).

**Equivalents** Magma V2.30 `InformationRate`.

### <a name="val-generatormatrix"></a>`generatorMatrix`

```sml
val generatorMatrix : t -> FiniteField.elt MatCtx.mat
```

`generatorMatrix c` returns the canonical RREF `k`\-by-`n` generator matrix `G`.

**Equivalents** Magma V2.30 `GeneratorMatrix`.

### <a name="val-paritycheckmatrix"></a>`parityCheckMatrix`

```sml
val parityCheckMatrix : t -> FiniteField.elt MatCtx.mat
```

`parityCheckMatrix c` returns the canonical RREF `(n-k)`\-by-`n` parity-check matrix `H` with `G * H^T = 0`.

**Equivalents** Magma V2.30 `ParityCheckMatrix`.

### <a name="val-pivots"></a>`pivots`

```sml
val pivots : t -> int vector
```

`pivots c` returns the strictly increasing pivot column indices of `generatorMatrix c`.

### <a name="val-standardform"></a>`standardForm`

```sml
val standardForm : t -> standard_form
```

`standardForm c` permutes columns of `c` into systematic `[I_k | A]` form.

**Equivalents** Magma V2.30 `StandardForm`.

### <a name="val-equal"></a>`equal`

```sml
val equal : t * t -> bool
```

`equal (c1, c2)` tests whether `c1` and `c2` are identical codes over the same field.

### <a name="val-issubcode"></a>`isSubcode`

```sml
val isSubcode : t * t -> bool
```

`isSubcode (sub, sup)` returns `true` iff every codeword of `sub` belongs to `sup`.

**Equivalents** Magma V2.30 `subset`.

### <a name="val-member"></a>`member`

```sml
val member : t * codeword -> bool
```

`member (c, v)` tests whether row vector `v` is a codeword of `c` (`v * H^T = 0`).

**Equivalents** Magma V2.30 `in`.

### <a name="val-encode"></a>`encode`

```sml
val encode : t * codeword -> codeword
```

`encode (c, msg)` maps an information vector `msg` of length `k` to `msg * G`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if `Vector.length msg <> dimension c`.

### <a name="val-syndrome"></a>`syndrome`

```sml
val syndrome : t * codeword -> codeword
```

`syndrome (c, v)` computes the syndrome vector `v * H^T` of length `n - k`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if `Vector.length v <> length c`.

**Equivalents** Magma V2.30 `Syndrome`.

### <a name="val-hammingweight"></a>`hammingWeight`

```sml
val hammingWeight : codeword -> int
```

`hammingWeight v` returns the number of nonzero coordinates of `v`.

**Equivalents** Magma V2.30 `Weight`.

### <a name="val-hammingdistance"></a>`hammingDistance`

```sml
val hammingDistance : codeword * codeword -> int
```

`hammingDistance (u, v)` returns the Hamming distance between `u` and `v`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if lengths differ.

**Equivalents** Magma V2.30 `Distance`.

### <a name="val-applyperm"></a>`applyPerm`

```sml
val applyPerm : Perm.t * codeword -> codeword
```

`applyPerm (p, v)` applies 1-based right-action permutation `p` to coordinates of `v`.

Satisfies `(applyPerm (p, v))[i^p - 1] = v[i - 1]` so `applyPerm (q, applyPerm (p, v)) = applyPerm (Perm.compose (p, q), v)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if `Perm.degree p <> Vector.length v`.

### <a name="val-permutecode"></a>`permuteCode`

```sml
val permuteCode : Perm.t * t -> t
```

`permuteCode (p, c)` returns the coordinate-permuted code `{applyPerm (p, v) : v in c}`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if `Perm.degree p <> length c`.

## Duals and structural constructions

### <a name="val-dual"></a>`dual`

```sml
val dual : t -> t
```

`dual c` returns the orthogonal dual code `C^perp = {v : v * G^T = 0}`.

**Equivalents** Magma V2.30 `Dual`.

### <a name="val-isselforthogonal"></a>`isSelfOrthogonal`

```sml
val isSelfOrthogonal : t -> bool
```

`isSelfOrthogonal c` returns `true` iff `C <= C^perp` (`G * G^T = 0`).

**Equivalents** Magma V2.30 `IsSelfOrthogonal`.

### <a name="val-isselfdual"></a>`isSelfDual`

```sml
val isSelfDual : t -> bool
```

`isSelfDual c` returns `true` iff `C = C^perp`.

**Equivalents** Magma V2.30 `IsSelfDual`.

### <a name="val-puncture"></a>`puncture`

```sml
val puncture : t * int list -> t
```

`puncture (c, coords)` deletes 0-based coordinate positions `coords` from every codeword of `c`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if any coordinate index is out of `0 .. n - 1`.

**Equivalents** Magma V2.30 `PunctureCode`.

### <a name="val-shorten"></a>`shorten`

```sml
val shorten : t * int list -> t
```

`shorten (c, coords)` restricts `c` to codewords zero on 0-based `coords` and deletes those positions.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if any coordinate index is out of `0 .. n - 1`.

**Equivalents** Magma V2.30 `ShortenCode`.

### <a name="val-extend"></a>`extend`

```sml
val extend : t -> t
```

`extend c` appends an overall parity-check coordinate `-sum c_i` to every codeword of `c`.

**Equivalents** Magma V2.30 `ExtendCode`.

### <a name="val-plotkin"></a>`plotkin`

```sml
val plotkin : t * t -> t
```

`plotkin (c1, c2)` forms the Plotkin `(u | u + v)` construction of length `2n` from same-length codes over the same field.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` or `DimensionMismatch` if fields or lengths differ.

**Equivalents** Magma V2.30 `PlotkinSum`.

### <a name="val-directsum"></a>`directSum`

```sml
val directSum : t * t -> t
```

`directSum (c1, c2)` forms the direct sum `[n1 + n2, k1 + k2]` over a common field.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` if fields differ.

**Equivalents** Magma V2.30 `DirectSum`.

### <a name="val-sum"></a>`sum`

```sml
val sum : t * t -> t
```

`sum (c1, c2)` computes the linear sum `c1 + c2` of two same-length codes over a common field.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` or `DimensionMismatch` if incompatible.

### <a name="val-intersect"></a>`intersect`

```sml
val intersect : t * t -> t
```

`intersect (c1, c2)` computes the intersection `c1 cap c2` of two same-length codes over a common field.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` or `DimensionMismatch` if incompatible.

**Equivalents** Magma V2.30 `meet`.

### <a name="val-hull"></a>`hull`

```sml
val hull : t -> t
```

`hull c` returns the hull `C cap C^perp` of `c`.

**Equivalents** Magma V2.30 `Hull`.

### <a name="val-subcode"></a>`subcode`

```sml
val subcode : t * codeword list -> t
```

`subcode (c, gens)` builds the subcode of `c` spanned by codewords `gens`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if any vector in `gens` does not belong to `c`.

**Equivalents** Magma V2.30 [`sub`](../../../rational/sig/RATIONAL.md#val-op-minus).

## Algebraic code families

### <a name="val-hammingcode"></a>`hammingCode`

```sml
val hammingCode : FiniteField.field * int -> t
```

`hammingCode (f, r)` constructs the `[(q^r - 1)/(q - 1), n - r, 3]` Hamming code over `f` (`r >= 2`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `r < 2` or `Budget` if length exceeds budget.

**Equivalents** Magma V2.30 `HammingCode`.

### <a name="val-simplexcode"></a>`simplexCode`

```sml
val simplexCode : FiniteField.field * int -> t
```

`simplexCode (f, r)` constructs the `[(q^r - 1)/(q - 1), r, q^(r-1)]` simplex code (dual of Hamming).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `r < 2` or `Budget` if length exceeds budget.

**Equivalents** Magma V2.30 `SimplexCode`.

### <a name="val-binarygolay23"></a>`binaryGolay23`

```sml
val binaryGolay23 : unit -> t
```

`binaryGolay23 ()` constructs the perfect `[23, 12, 7]` binary cyclic Golay code `G_23`.

**Equivalents** Magma V2.30 `GolayCode(GF(2), false)`.

### <a name="val-binarygolay24"></a>`binaryGolay24`

```sml
val binaryGolay24 : unit -> t
```

`binaryGolay24 ()` constructs the self-dual doubly-even `[24, 12, 8]` extended binary Golay code `G_24`.

**Equivalents** Magma V2.30 `GolayCode(GF(2), true)`.

### <a name="val-ternarygolay11"></a>`ternaryGolay11`

```sml
val ternaryGolay11 : unit -> t
```

`ternaryGolay11 ()` constructs the perfect `[11, 6, 5]` ternary cyclic Golay code `G_11`.

**Equivalents** Magma V2.30 `GolayCode(GF(3), false)`.

### <a name="val-ternarygolay12"></a>`ternaryGolay12`

```sml
val ternaryGolay12 : unit -> t
```

`ternaryGolay12 ()` constructs the self-dual `[12, 6, 6]` extended ternary Golay code `G_12`.

**Equivalents** Magma V2.30 `GolayCode(GF(3), true)`.

### <a name="val-cycliccode"></a>`cyclicCode`

```sml
val cyclicCode : FiniteField.field * int * poly -> t
```

`cyclicCode (f, n, genPoly)` constructs the cyclic code of length `n` over `f` generated by `gcd(genPoly, x^n - 1)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 1`.

**Equivalents** Magma V2.30 `CyclicCode`.

### <a name="val-constacycliccode"></a>`constacyclicCode`

```sml
val constacyclicCode : FiniteField.field * int * FiniteField.elt * poly -> t
```

`constacyclicCode (f, n, lambda, genPoly)` constructs the `lambda`\-constacyclic code of length `n` over `f`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 1` or `lambda = 0`.

**Equivalents** Magma V2.30 `ConstaCyclicCode`.

### <a name="val-bchcode"></a>`bchCode`

```sml
val bchCode : {field : FiniteField.field, length : int, delta : int, b : int} -> t
```

`bchCode {field, length, delta, b}` builds the BCH code of length `n`, designed distance `delta`, and offset `b`.

Requires `gcd(length, order field) = 1`, `1 <= delta <= length`, and `b >= 0`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) on invalid parameters or `Budget` if oversized.

**Equivalents** Magma V2.30 `BCHCode`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bchcode.field"></a>`field` | `FiniteField.field` |  |
| <a name="fld-bchcode.length"></a>`length` | `int` |  |
| <a name="fld-bchcode.delta"></a>`delta` | `int` |  |
| <a name="fld-bchcode.b"></a>`b` | `int` |  |

### <a name="val-reedsolomoncode"></a>`reedSolomonCode`

```sml
val reedSolomonCode : FiniteField.field * int -> t
```

`reedSolomonCode (f, d)` constructs the narrow-sense `[q - 1, q - d, d]` Reed-Solomon code over `f`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `q < 3` or `d < 1` or `d > q - 1`.

**Equivalents** Magma V2.30 `ReedSolomonCode`, `RSCode`.

### <a name="val-generalizedreedsolomon"></a>`generalizedReedSolomon`

```sml
val generalizedReedSolomon :
    FiniteField.field * {evalPoints : FiniteField.elt vector, multipliers : FiniteField.elt vector, dimension : int} -> t
```

`generalizedReedSolomon (f, spec)` builds the `[n, k, n - k + 1]` GRS code `GRS_k(evalPoints, multipliers)` over `f`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `DimensionMismatch` if evaluation points are not distinct or multipliers vanish.

**Equivalents** Magma V2.30 `GRSCode`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-generalizedreedsolomon.evalpoints"></a>`evalPoints` | `FiniteField.elt vector` |  |
| <a name="fld-generalizedreedsolomon.multipliers"></a>`multipliers` | `FiniteField.elt vector` |  |
| <a name="fld-generalizedreedsolomon.dimension"></a>`dimension` | `int` |  |

### <a name="val-reedmullercode"></a>`reedMullerCode`

```sml
val reedMullerCode : int * int -> t
```

`reedMullerCode (r, m)` constructs the binary Reed-Muller code `RM(r, m)` of length `2^m` (`0 <= r <= m`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `m < 0` or `r < 0` or `r > m`, or `Budget` if oversized.

**Equivalents** Magma V2.30 `ReedMullerCode`.

### <a name="val-quadraticresiduecode"></a>`quadraticResidueCode`

```sml
val quadraticResidueCode : FiniteField.field * int -> t
```

`quadraticResidueCode (f, p)` builds the `[p, (p + 1)/2]` cyclic quadratic residue code of odd prime length `p`.

Requires `p` to be an odd prime such that `order f` is a quadratic residue modulo `p`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime` or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) on invalid parameters.

**Equivalents** Magma V2.30 `QRCode`.

### <a name="val-classicalgoppacode"></a>`classicalGoppaCode`

```sml
val classicalGoppaCode : {
  baseField : FiniteField.field,
  extField : FiniteField.field,
  goppaPoly : poly,
  support : FiniteField.elt vector
} -> t
```

`classicalGoppaCode spec` constructs the subfield-subcode Goppa code `Gamma(support, goppaPoly)` over `baseField`.

Requires `support` points in `extField` to be distinct and non-roots of `goppaPoly`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `baseField` does not embed into `extField` or support/polynomial is invalid.

**Equivalents** Magma V2.30 `GoppaCode`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-classicalgoppacode.basefield"></a>`baseField` | `FiniteField.field` |  |
| <a name="fld-classicalgoppacode.extfield"></a>`extField` | `FiniteField.field` |  |
| <a name="fld-classicalgoppacode.goppapoly"></a>`goppaPoly` | `poly` |  |
| <a name="fld-classicalgoppacode.support"></a>`support` | `FiniteField.elt vector` |  |

## Minimum weight, weight distribution, MacWilliams, and coset leaders

### <a name="val-minimumweight"></a>`minimumWeight`

```sml
val minimumWeight : CodeBudget.t -> t -> (min_weight_result, min_weight_partial) MathError.decision
```

`minimumWeight bdg c` computes the exact minimum Hamming weight via Brouwer-Zimmermann with lower-bound pruning.

Returns [`MathError.Undetermined`](../../algebra/sig/MATH_ERROR.md#con-undetermined) cleanly with proved `(lowerBound, upperBound)` if `#maxMinWeightNodes bdg` is reached.

**Equivalents** Magma V2.30 `MinimumWeight`, `MinimumDistance`.

### <a name="val-weightdistribution"></a>`weightDistribution`

```sml
val weightDistribution : CodeBudget.t -> t -> weight_dist
```

`weightDistribution bdg c` computes the exact weight distribution `[(w, A_w)]` (using MacWilliams via dual when `k > n - k`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if `min(q^k, q^(n-k))` exceeds `#maxCodewords bdg`.

**Equivalents** Magma V2.30 `WeightDistribution`.

### <a name="val-weightenumerator"></a>`weightEnumerator`

```sml
val weightEnumerator : CodeBudget.t -> t -> IntPoly.t
```

`weightEnumerator bdg c` returns the univariate weight enumerator polynomial `sum A_w x^w` in `Z[x]`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if `min(q^k, q^(n-k))` exceeds `#maxCodewords bdg`.

**Equivalents** Magma V2.30 `WeightEnumerator`.

### <a name="val-macwilliams"></a>`macWilliams`

```sml
val macWilliams : {q : IntInf.int, length : int, card : IntInf.int, weightDist : weight_dist} -> weight_dist
```

`macWilliams spec` computes the exact dual weight distribution via the Krawtchouk MacWilliams identity.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if parameters are invalid or transformed counts are not exact integers.

**Equivalents** Magma V2.30 `MacWilliamsTransform`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-macwilliams.q"></a>`q` | `IntInf.int` |  |
| <a name="fld-macwilliams.length"></a>`length` | `int` |  |
| <a name="fld-macwilliams.card"></a>`card` | `IntInf.int` |  |
| <a name="fld-macwilliams.weightdist"></a>`weightDist` | `weight_dist` |  |

### <a name="val-cosetleaders"></a>`cosetLeaders`

```sml
val cosetLeaders : CodeBudget.t -> t -> (codeword * codeword) list
```

`cosetLeaders bdg c` enumerates one minimum-weight coset leader `(syndrome, leader)` per coset of `c`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if `q^(n - k)` exceeds `#maxCodewords bdg`.

**Equivalents** Magma V2.30 `CosetLeaders`.

### <a name="val-coveringradius"></a>`coveringRadius`

```sml
val coveringRadius : CodeBudget.t -> t -> int
```

`coveringRadius bdg c` computes the exact covering radius (maximum weight among all coset leaders of `c`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if `q^(n - k)` exceeds `#maxCodewords bdg`.

**Equivalents** Magma V2.30 `CoveringRadius`.

## Decoding

### <a name="val-syndromedecode"></a>`syndromeDecode`

```sml
val syndromeDecode : CodeBudget.t -> t * codeword -> codeword option
```

`syndromeDecode bdg (c, r)` decodes received word `r` to a nearest codeword via minimum-weight coset leader lookup.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if `Vector.length r <> length c` or `Budget` if syndrome space exceeds `bdg`.

**Equivalents** Magma V2.30 `Decode`, `SyndromeDecoding`.

### <a name="val-decodebchrs"></a>`decodeBchRs`

```sml
val decodeBchRs : {
  code : t,
  extField : FiniteField.field,
  alpha : FiniteField.elt,
  b : int,
  t : int
} -> codeword -> codeword option
```

`decodeBchRs spec r` decodes up to [`t`](#type-t) errors in a BCH or Reed-Solomon code via Berlekamp-Massey, Chien search, and Forney's formula.

Requires `alpha` to be a primitive `n`\-th root of unity in `extField` and `alpha^b, ..., alpha^(b + 2t - 1)` to be code zeros.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) on mismatched field or vector length.

**Equivalents** Magma V2.30 `Decode` (BCH/RS algebraic decoder).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decodebchrs.code"></a>`code` | `t` |  |
| <a name="fld-decodebchrs.extfield"></a>`extField` | `FiniteField.field` |  |
| <a name="fld-decodebchrs.alpha"></a>`alpha` | `FiniteField.elt` |  |
| <a name="fld-decodebchrs.b"></a>`b` | `int` |  |
| <a name="fld-decodebchrs.t"></a>`t` | `int` |  |

## Automorphism groups and monomial equivalence

### <a name="val-automorphismgroup"></a>`automorphismGroup`

```sml
val automorphismGroup : CodeBudget.t -> t -> aut_group
```

`automorphismGroup bdg c` computes the monomial automorphism group of `c` via [`GraphIso.canonicalNauty`](../../../graph/sig/GRAPH_ISO.md#val-canonicalnauty).

For binary codes (`q = 2`), generators act on `1..n`; for `q > 2`, generators act faithfully on `1..n*(q-1)` coordinate-scalar pairs.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if spanning codeword graph exceeds `bdg`.

**Equivalents** Magma V2.30 `AutomorphismGroup`, `MonomialGroup`.

### <a name="val-permutationgroup"></a>`permutationGroup`

```sml
val permutationGroup : CodeBudget.t -> t -> aut_group
```

`permutationGroup bdg c` computes the pure coordinate permutation automorphism subgroup of `c` acting on `1..n`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if spanning codeword graph exceeds `bdg`.

**Equivalents** Magma V2.30 `PermutationGroup`.

### <a name="val-ismonomiallyequivalent"></a>`isMonomiallyEquivalent`

```sml
val isMonomiallyEquivalent : CodeBudget.t -> t * t -> bool
```

`isMonomiallyEquivalent bdg (c1, c2)` tests whether `c1` and `c2` are monomially equivalent over their common field.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if spanning codeword graphs exceed `bdg`.

**Equivalents** Magma V2.30 `IsEquivalent`.

## Classical bounds and BKLC table

### <a name="val-singletonbound"></a>`singletonBound`

```sml
val singletonBound : int * int -> int
```

`singletonBound (n, k)` returns the Singleton upper bound `n - k + 1` (`0` for `k = 0`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 0` or `k < 0` or `k > n`.

**Equivalents** Magma V2.30 `SingletonBound`.

### <a name="val-hammingbound"></a>`hammingBound`

```sml
val hammingBound : IntInf.int * int * int -> int
```

`hammingBound (q, n, k)` returns the sphere-packing (Hamming) upper bound on minimum distance for `[n, k]_q`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) on invalid parameters.

### <a name="val-plotkinbound"></a>`plotkinBound`

```sml
val plotkinBound : IntInf.int * int * int -> int
```

`plotkinBound (q, n, k)` returns the linear Plotkin upper bound on minimum distance for `[n, k]_q`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) on invalid parameters.

### <a name="val-griesmerbound"></a>`griesmerBound`

```sml
val griesmerBound : IntInf.int * int * int -> int
```

`griesmerBound (q, k, d)` returns the Griesmer lower bound `sum_{i=0}^{k-1} ceil(d / q^i)` on length `n`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `q < 2` or `k < 0` or `d < 0`.

**Equivalents** Magma V2.30 `GriesmerBound`.

### <a name="val-gilbertvarshamovbound"></a>`gilbertVarshamovBound`

```sml
val gilbertVarshamovBound : IntInf.int * int * int -> int
```

`gilbertVarshamovBound (q, n, k)` returns the Varshamov existence lower bound on optimal distance for linear `[n, k]_q`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) on invalid parameters.

**Equivalents** Magma V2.30 `GilbertVarshamovLinearBound`.

### <a name="val-bklcbounds"></a>`bklcBounds`

```sml
val bklcBounds : bklc_hook option -> IntInf.int * int * int -> bklc_entry
```

`bklcBounds hookOpt (q, n, k)` queries optional pure `hookOpt`, then the compact built-in BKLC table, falling back to exact classical bounds.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `q < 2` or `n < 0` or `k < 0` or `k > n`.

**Equivalents** Magma V2.30 `BKLCLowerBound`, `BKLCUpperBound`, `BKLC`.

---

<sub>Generated by runedoc from lib/math/code/lin\_code\_sig.sml; do not edit.</sub>
