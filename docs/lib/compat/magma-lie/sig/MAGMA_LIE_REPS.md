# signature MAGMA_LIE_REPS

[Magma V2.30 Lie Theory and Reductive Groups Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_LIE_REPS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 33 of 33 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/lie/magma\_lie\_reps\_sig.sml](../../../../../lib/compat/magma/lie/magma_lie_reps_sig.sml) |

## Synopsis

```sml
signature MAGMA_LIE_REPS
structure MagmaLieReps :> MAGMA_LIE_REPS where type root_dtm = RootDatum.t and type 'k lie_alg = 'k LieAlg.t and type rep_decomp = LieReps.rep_decomp and type 'k hw_module = 'k LieReps.hw_module and type subalgebra_embedding = LieReps.subalgebra_embedding and type crystal_graph = LieReps.crystal_graph
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaLieReps`](../str/MagmaLieReps.md) | Typed Magma V2.30 Lie representation compatibility facade (`H114`: [`MagmaLieReps`](../str/MagmaLieReps.md)), dispatching directly to `LieReps`. | [lib/compat/magma/lie/magma\_lie\_reps.sml](../../../../../lib/compat/magma/lie/magma_lie_reps.sml) |

Typed Magma V2.30 Lie representation compatibility facade (`H114`:
[`MagmaLieReps`](../str/MagmaLieReps.md)), wrapping [`LIE_REPS`](../../../math/lie/sig/LIE_REPS.md) for highest-weight modules, Weyl
dimension, Freudenthal multiplicities, tensor/plethysm/branching rules, and
crystals.

**Equivalents** Magma V2.30 `H114` (`Representations of Lie Groups and Algebras`), [`HighestWeightModule`](#val-highestweightmodule), `HighestWeightRepresentation`,
[`RepresentationDimension`](#val-representationdimension), [`DominantWeights`](#val-dominantweights), [`WeightMultiplicity`](#val-weightmultiplicity),
[`Weights`](#val-weights), [`LieRepresentationDecomposition`](#val-lierepresentationdecomposition), [`TensorProduct`](#val-tensorproduct), [`DirectSum`](#val-directsum),
[`Dual`](#val-dual), [`AdamsOperator`](#val-adamsoperator), [`SymmetricPower`](#val-symmetricpower), [`ExteriorPower`](#val-exteriorpower), [`Plethysm`](#val-plethysm),
[`Branch`](#val-branch), [`CrystalGraph`](#val-crystalgraph).

## Contents

[Types](#types) &middot;
[Dimensions, weights, decompositions, plethysm, branching, and crystals](#dimensions-weights-decompositions-plethysm-branching-and-crystals)

## Interface

<pre>
signature MAGMA_LIE_REPS =
sig
  type <a href="#type-budget">budget</a> = {
    <a href="#fld-budget.math">math</a> : MathBudget.t,
    <a href="#fld-budget.maxliedim">maxLieDim</a> : int,
    <a href="#fld-budget.maxroots">maxRoots</a> : int,
    <a href="#fld-budget.maxweylorder">maxWeylOrder</a> : int,
    <a href="#fld-budget.maxpbwdegree">maxPbwDegree</a> : int,
    <a href="#fld-budget.maxweightdim">maxWeightDim</a> : int,
    <a href="#fld-budget.maxkllength">maxKlLength</a> : int,
    <a href="#fld-budget.maxkmheight">maxKmHeight</a> : int
  }
  type <a href="#type-root_dtm">root_dtm</a>
  type 'k <a href="#type-lie_alg">lie_alg</a>
  type <a href="#type-weight">weight</a> = IntInf.int vector
  type <a href="#type-weight_mult">weight_mult</a> = {
    <a href="#fld-weight_mult.weight">weight</a> : weight,
    <a href="#fld-weight_mult.mult">mult</a> : IntInf.int
  }
  type <a href="#type-rep_decomp">rep_decomp</a>
  type 'k <a href="#type-hw_module">hw_module</a>
  type <a href="#type-subalgebra_embedding">subalgebra_embedding</a>
  type <a href="#type-crystal_graph">crystal_graph</a>
  val <a href="#val-defaultbudget">DefaultBudget</a> : budget
  val <a href="#val-representationdimension">RepresentationDimension</a> : root_dtm * weight -&gt; IntInf.int
  val <a href="#val-dominantweights">DominantWeights</a> : budget -&gt; root_dtm * weight -&gt; (weight_mult list, weight_mult list) MathError.decision
  val <a href="#val-weightmultiplicity">WeightMultiplicity</a> : budget -&gt; root_dtm * weight * weight -&gt; (IntInf.int, int) MathError.decision
  val <a href="#val-weights">Weights</a> : budget -&gt; root_dtm * weight -&gt; (weight_mult list, weight_mult list) MathError.decision
  val <a href="#val-lierepresentationdecomposition">LieRepresentationDecomposition</a> : root_dtm * weight -&gt; rep_decomp
  val <a href="#val-decompositiondimension">DecompositionDimension</a> : rep_decomp -&gt; IntInf.int
  val <a href="#val-directsum">DirectSum</a> : rep_decomp * rep_decomp -&gt; rep_decomp
  val <a href="#val-dual">Dual</a> : rep_decomp -&gt; rep_decomp
  val <a href="#val-tensorproduct">TensorProduct</a> : budget -&gt; rep_decomp * rep_decomp -&gt; (rep_decomp, rep_decomp) MathError.decision
  val <a href="#val-adamsoperator">AdamsOperator</a> : budget -&gt; rep_decomp * int -&gt; (rep_decomp, rep_decomp) MathError.decision
  val <a href="#val-symmetricpower">SymmetricPower</a> : budget -&gt; rep_decomp * int -&gt; (rep_decomp, rep_decomp) MathError.decision
  val <a href="#val-exteriorpower">ExteriorPower</a> : budget -&gt; rep_decomp * int -&gt; (rep_decomp, rep_decomp) MathError.decision
  val <a href="#val-plethysm">Plethysm</a> : budget -&gt; rep_decomp * int list -&gt; (rep_decomp, rep_decomp) MathError.decision
  val <a href="#val-regularsubalgebras">RegularSubalgebras</a> : root_dtm -&gt; subalgebra_embedding list
  val <a href="#val-maximalsubalgebras">MaximalSubalgebras</a> : root_dtm -&gt; subalgebra_embedding list
  val <a href="#val-branch">Branch</a> : budget -&gt; subalgebra_embedding * rep_decomp -&gt; (rep_decomp, rep_decomp) MathError.decision
  val <a href="#val-highestweightmodule">HighestWeightModule</a> : budget -&gt; 'k lie_alg * root_dtm * weight -&gt; ('k hw_module, int) MathError.decision
  val <a href="#val-standardrepresentation">StandardRepresentation</a> : budget -&gt; 'k lie_alg * root_dtm -&gt; ('k hw_module, int) MathError.decision
  val <a href="#val-adjointrepresentation">AdjointRepresentation</a> : 'k lie_alg * root_dtm -&gt; 'k hw_module
  val <a href="#val-crystalgraph">CrystalGraph</a> : budget -&gt; root_dtm * weight -&gt; (crystal_graph, int) MathError.decision
  val <a href="#val-crystale">CrystalE</a> : crystal_graph * int * int -&gt; int option
  val <a href="#val-crystalf">CrystalF</a> : crystal_graph * int * int -&gt; int option
  val <a href="#val-crystaltensorproduct">CrystalTensorProduct</a> : budget -&gt; crystal_graph * crystal_graph -&gt; (crystal_graph, int) MathError.decision
end
</pre>

## Types

### <a name="type-budget"></a>`budget`

```sml
type budget = {
  math : MathBudget.t,
  maxLieDim : int,
  maxRoots : int,
  maxWeylOrder : int,
  maxPbwDegree : int,
  maxWeightDim : int,
  maxKlLength : int,
  maxKmHeight : int
}
```

Explicit Lie-theory resource budget matching [`LIE_BUDGET.t`](../../../math/lie/sig/LIE_BUDGET.md#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-budget.math"></a>`math` | `MathBudget.t` |  |
| <a name="fld-budget.maxliedim"></a>`maxLieDim` | `int` |  |
| <a name="fld-budget.maxroots"></a>`maxRoots` | `int` |  |
| <a name="fld-budget.maxweylorder"></a>`maxWeylOrder` | `int` |  |
| <a name="fld-budget.maxpbwdegree"></a>`maxPbwDegree` | `int` |  |
| <a name="fld-budget.maxweightdim"></a>`maxWeightDim` | `int` |  |
| <a name="fld-budget.maxkllength"></a>`maxKlLength` | `int` |  |
| <a name="fld-budget.maxkmheight"></a>`maxKmHeight` | `int` |  |

### <a name="type-root_dtm"></a>`root_dtm`

```sml
type root_dtm
```

Root datum handle ([`ROOT_DATUM.t`](../../../math/lie/sig/ROOT_DATUM.md#type-t), refined via `where type`).

### <a name="type-lie_alg"></a>`lie_alg`

```sml
type 'k lie_alg
```

Lie algebra handle ([`LIE_ALG.t`](../../../math/lie/sig/LIE_ALG.md#type-t), refined via `where type`).

### <a name="type-weight"></a>`weight`

```sml
type weight = IntInf.int vector
```

Integral weight in fundamental-weight coordinates matching [`LIE_REPS.weight`](../../../math/lie/sig/LIE_REPS.md#type-weight).

### <a name="type-weight_mult"></a>`weight_mult`

```sml
type weight_mult = {
  weight : weight,
  mult : IntInf.int
}
```

Weight multiplicity record matching [`LIE_REPS.weight_mult`](../../../math/lie/sig/LIE_REPS.md#type-weight_mult).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-weight_mult.weight"></a>`weight` | `weight` |  |
| <a name="fld-weight_mult.mult"></a>`mult` | `IntInf.int` |  |

### <a name="type-rep_decomp"></a>`rep_decomp`

```sml
type rep_decomp
```

Formal representation decomposition handle ([`LIE_REPS.rep_decomp`](../../../math/lie/sig/LIE_REPS.md#type-rep_decomp), refined via `where type`).

### <a name="type-hw_module"></a>`hw_module`

```sml
type 'k hw_module
```

Explicit highest-weight module handle ([`LIE_REPS.hw_module`](../../../math/lie/sig/LIE_REPS.md#type-hw_module), refined via `where type`).

### <a name="type-subalgebra_embedding"></a>`subalgebra_embedding`

```sml
type subalgebra_embedding
```

Subalgebra embedding handle ([`LIE_REPS.subalgebra_embedding`](../../../math/lie/sig/LIE_REPS.md#type-subalgebra_embedding), refined via `where type`).

### <a name="type-crystal_graph"></a>`crystal_graph`

```sml
type crystal_graph
```

Crystal graph handle ([`LIE_REPS.crystal_graph`](../../../math/lie/sig/LIE_REPS.md#type-crystal_graph), refined via `where type`).

### <a name="val-defaultbudget"></a>`DefaultBudget`

```sml
val DefaultBudget : budget
```

Default Lie-theory resource budget.

## Dimensions, weights, decompositions, plethysm, branching, and crystals

### <a name="val-representationdimension"></a>`RepresentationDimension`

```sml
val RepresentationDimension : root_dtm * weight -> IntInf.int
```

`RepresentationDimension (rd, lambda)` returns exact `dim V(lambda)` via the Weyl dimension formula.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `lambda` is not dominant integral.

**Equivalents** Magma V2.30 [`RepresentationDimension`](#val-representationdimension).

### <a name="val-dominantweights"></a>`DominantWeights`

```sml
val DominantWeights : budget -> root_dtm * weight -> (weight_mult list, weight_mult list) MathError.decision
```

`DominantWeights bdg (rd, lambda)` computes dominant weights and exact Freudenthal multiplicities of `V(lambda)`.

### <a name="val-weightmultiplicity"></a>`WeightMultiplicity`

```sml
val WeightMultiplicity : budget -> root_dtm * weight * weight -> (IntInf.int, int) MathError.decision
```

`WeightMultiplicity bdg (rd, lambda, mu)` computes exact Freudenthal multiplicity of `mu` in `V(lambda)`.

### <a name="val-weights"></a>`Weights`

```sml
val Weights : budget -> root_dtm * weight -> (weight_mult list, weight_mult list) MathError.decision
```

`Weights bdg (rd, lambda)` enumerates all weights of `V(lambda)` with exact multiplicities.

### <a name="val-lierepresentationdecomposition"></a>`LieRepresentationDecomposition`

```sml
val LieRepresentationDecomposition : root_dtm * weight -> rep_decomp
```

`LieRepresentationDecomposition (rd, lambda)` constructs singleton formal decomposition `1 * V(lambda)`.

### <a name="val-decompositiondimension"></a>`DecompositionDimension`

```sml
val DecompositionDimension : rep_decomp -> IntInf.int
```

`DecompositionDimension d` returns total dimension of formal decomposition `d`.

### <a name="val-directsum"></a>`DirectSum`

```sml
val DirectSum : rep_decomp * rep_decomp -> rep_decomp
```

`DirectSum (d1, d2)` computes `d1 (+) d2`.

### <a name="val-dual"></a>`Dual`

```sml
val Dual : rep_decomp -> rep_decomp
```

`Dual d` computes the contragredient dual decomposition of `d`.

### <a name="val-tensorproduct"></a>`TensorProduct`

```sml
val TensorProduct : budget -> rep_decomp * rep_decomp -> (rep_decomp, rep_decomp) MathError.decision
```

`TensorProduct bdg (d1, d2)` decomposes `d1 (x) d2` via the Klimyk / Brauer-Klimyk formula.

### <a name="val-adamsoperator"></a>`AdamsOperator`

```sml
val AdamsOperator : budget -> rep_decomp * int -> (rep_decomp, rep_decomp) MathError.decision
```

`AdamsOperator bdg (d, k)` computes the `k`\-th Adams operation `psi^k(d)`.

### <a name="val-symmetricpower"></a>`SymmetricPower`

```sml
val SymmetricPower : budget -> rep_decomp * int -> (rep_decomp, rep_decomp) MathError.decision
```

`SymmetricPower bdg (d, k)` decomposes `Sym^k(d)`.

### <a name="val-exteriorpower"></a>`ExteriorPower`

```sml
val ExteriorPower : budget -> rep_decomp * int -> (rep_decomp, rep_decomp) MathError.decision
```

`ExteriorPower bdg (d, k)` decomposes `Lambda^k(d)`.

### <a name="val-plethysm"></a>`Plethysm`

```sml
val Plethysm : budget -> rep_decomp * int list -> (rep_decomp, rep_decomp) MathError.decision
```

`Plethysm bdg (d, partition)` decomposes Schur-functor plethysm `S_partition(d)`.

### <a name="val-regularsubalgebras"></a>`RegularSubalgebras`

```sml
val RegularSubalgebras : root_dtm -> subalgebra_embedding list
```

`RegularSubalgebras rd` returns Borel-de Siebenthal maximal regular subalgebra embeddings into `rd`.

### <a name="val-maximalsubalgebras"></a>`MaximalSubalgebras`

```sml
val MaximalSubalgebras : root_dtm -> subalgebra_embedding list
```

`MaximalSubalgebras rd` returns maximal regular and special subalgebra embeddings into `rd`.

### <a name="val-branch"></a>`Branch`

```sml
val Branch : budget -> subalgebra_embedding * rep_decomp -> (rep_decomp, rep_decomp) MathError.decision
```

`Branch bdg (emb, d)` branches representation decomposition `d` along subalgebra embedding `emb`.

### <a name="val-highestweightmodule"></a>`HighestWeightModule`

```sml
val HighestWeightModule : budget -> 'k lie_alg * root_dtm * weight -> ('k hw_module, int) MathError.decision
```

`HighestWeightModule bdg (l, rd, lambda)` builds explicit matrix module `V(lambda)` over Lie algebra `l`.

### <a name="val-standardrepresentation"></a>`StandardRepresentation`

```sml
val StandardRepresentation : budget -> 'k lie_alg * root_dtm -> ('k hw_module, int) MathError.decision
```

`StandardRepresentation bdg (l, rd)` builds the natural/minimal faithful highest-weight module of `l`.

### <a name="val-adjointrepresentation"></a>`AdjointRepresentation`

```sml
val AdjointRepresentation : 'k lie_alg * root_dtm -> 'k hw_module
```

`AdjointRepresentation (l, rd)` builds the adjoint highest-weight module of `l`.

### <a name="val-crystalgraph"></a>`CrystalGraph`

```sml
val CrystalGraph : budget -> root_dtm * weight -> (crystal_graph, int) MathError.decision
```

`CrystalGraph bdg (rd, lambda)` builds the Littelmann / Kashiwara crystal graph `B(lambda)`.

### <a name="val-crystale"></a>`CrystalE`

```sml
val CrystalE : crystal_graph * int * int -> int option
```

`CrystalE (cg, i, vId)` applies Kashiwara raising operator `e_i` to vertex `vId`.

### <a name="val-crystalf"></a>`CrystalF`

```sml
val CrystalF : crystal_graph * int * int -> int option
```

`CrystalF (cg, i, vId)` applies Kashiwara lowering operator `f_i` to vertex `vId`.

### <a name="val-crystaltensorproduct"></a>`CrystalTensorProduct`

```sml
val CrystalTensorProduct : budget -> crystal_graph * crystal_graph -> (crystal_graph, int) MathError.decision
```

`CrystalTensorProduct bdg (cg1, cg2)` forms the tensor product crystal `cg1 (x) cg2`.

---

<sub>Generated by runedoc from lib/compat/magma/lie/magma\_lie\_reps\_sig.sml; do not edit.</sub>
