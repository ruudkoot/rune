# signature LIE_REPS

[Lie Theory and Reductive Groups](../README.md) &rsaquo; Mathematics &rsaquo; **LIE_REPS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 42 of 42 entries documented |
| Tests | not listed |
| Source | [lib/math/lie/lie\_reps\_sig.sml](../../../../../lib/math/lie/lie_reps_sig.sml) |

## Synopsis

```sml
signature LIE_REPS
structure LieReps :> LIE_REPS where type root_datum = RootDatum.t and type 'k lie_alg = 'k LieAlg.t
```

| Implementation |  | Source |
| --- | --- | --- |
| [`LieReps`](../str/LieReps.md) | Representations of Lie groups and Lie algebras (`H114`): highest-weight modules `V(lambda)`, Weyl dimension formula, quadratic Casimir eigenvalues, Freudenthal weight multiplicities, Brauer-Klimyk tensor decompositions, Adams operations, symmetric/exterior powers, Schur-functor plethysm, Borel-de Siebenthal and special maximal subalgebra branching rules, and Littelmann / Kashiwara crystal graphs `B(lambda)` with tensor products. | [lib/math/lie/lie\_reps.sml](../../../../../lib/math/lie/lie_reps.sml) |

Representations of Lie groups and Lie algebras (`H114`): highest-weight
modules `V(lambda)`, Weyl dimension formula, Freudenthal multiplicities,
Klimyk tensor decompositions, symmetric/exterior powers, plethysm, branching
rules, and Kashiwara / Littelmann crystal graphs.

All weight enumerations, tensor/plethysm expansions, explicit module
constructions, and crystal graphs enforce `#maxWeightDim` from
[`LIE_BUDGET.t`](../sig/LIE_BUDGET.md#type-t) with [`MathError.decision`](../../algebra/sig/MATH_ERROR.md#type-decision) bounds.

**Equivalents** Magma V2.30 `H114` (`Representations of Lie Groups and Algebras`), `HighestWeightModule`, `HighestWeightRepresentation`,
`RepresentationDimension`, `DominantWeights`, `WeightMultiplicity`,
`Weights`, `LieRepresentationDecomposition`, `TensorProduct`,
`SymmetricPower`, `ExteriorPower`, `AdamsOperator`, `Plethysm`, `Branch`,
`CrystalGraph`; GAP 4.12.1 `HighestWeightModule`.

## Contents

[Types](#types) &middot;
[Weyl dimension, Freudenthal multiplicities, and formal characters](#weyl-dimension-freudenthal-multiplicities-and-formal-characters) &middot;
[Tensor products (Klimyk), powers, plethysm, and branching](#tensor-products-klimyk-powers-plethysm-and-branching) &middot;
[Explicit highest-weight modules and Kashiwara / Littelmann crystal graphs](#explicit-highest-weight-modules-and-kashiwara--littelmann-crystal-graphs)

## Interface

<pre>
signature LIE_REPS =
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
  type <a href="#type-root_datum">root_datum</a>
  type 'k <a href="#type-lie_alg">lie_alg</a>
  type <a href="#type-weight">weight</a> = IntInf.int vector
  type <a href="#type-weight_mult">weight_mult</a> = {
    <a href="#fld-weight_mult.weight">weight</a> : weight,
    <a href="#fld-weight_mult.mult">mult</a> : IntInf.int
  }
  type <a href="#type-rep_decomp">rep_decomp</a> = {
    <a href="#fld-rep_decomp.rootdatum">rootDatum</a> : root_datum,
    <a href="#fld-rep_decomp.summands">summands</a> : (weight * IntInf.int) list
  }
  type 'k <a href="#type-hw_module">hw_module</a> = {
    <a href="#fld-hw_module.rootdatum">rootDatum</a> : root_datum,
    <a href="#fld-hw_module.field">field</a> : 'k RingCtx.field_ctx,
    <a href="#fld-hw_module.highestweight">highestWeight</a> : weight,
    <a href="#fld-hw_module.dim">dim</a> : int,
    <a href="#fld-hw_module.weights">weights</a> : weight vector,
    <a href="#fld-hw_module.actionmatrices">actionMatrices</a> : 'k MatCtx.mat vector
  }
  type <a href="#type-subalgebra_embedding">subalgebra_embedding</a> = {
    <a href="#fld-subalgebra_embedding.parent">parent</a> : root_datum,
    <a href="#fld-subalgebra_embedding.sub">sub</a> : root_datum,
    <a href="#fld-subalgebra_embedding.projmatrix">projMatrix</a> : IntMat.t,
    <a href="#fld-subalgebra_embedding.isregular">isRegular</a> : bool,
    <a href="#fld-subalgebra_embedding.label">label</a> : string
  }
  type <a href="#type-crystal_vertex">crystal_vertex</a> = {
    <a href="#fld-crystal_vertex.id">id</a> : int,
    <a href="#fld-crystal_vertex.weight">weight</a> : weight,
    <a href="#fld-crystal_vertex.label">label</a> : string,
    <a href="#fld-crystal_vertex.earrows">eArrows</a> : (int * int) list,
    <a href="#fld-crystal_vertex.farrows">fArrows</a> : (int * int) list,
    <a href="#fld-crystal_vertex.epsilon">epsilon</a> : int vector,
    <a href="#fld-crystal_vertex.phi">phi</a> : int vector
  }
  type <a href="#type-crystal_graph">crystal_graph</a> = {
    <a href="#fld-crystal_graph.rootdatum">rootDatum</a> : root_datum,
    <a href="#fld-crystal_graph.highestweight">highestWeight</a> : weight,
    <a href="#fld-crystal_graph.vertices">vertices</a> : crystal_vertex vector
  }
  val <a href="#val-isdominant">isDominant</a> : root_datum * weight -&gt; bool
  val <a href="#val-weyldimension">weylDimension</a> : root_datum * weight -&gt; IntInf.int
  val <a href="#val-casimireigenvalue">casimirEigenvalue</a> : root_datum * weight -&gt; Rational.t
  val <a href="#val-dominantweights">dominantWeights</a> : budget -&gt; root_datum * weight -&gt; (weight_mult list, weight_mult list) MathError.decision
  val <a href="#val-weightmultiplicity">weightMultiplicity</a> : budget -&gt; root_datum * weight * weight -&gt; (IntInf.int, int) MathError.decision
  val <a href="#val-allweights">allWeights</a> : budget -&gt; root_datum * weight -&gt; (weight_mult list, weight_mult list) MathError.decision
  val <a href="#val-highestweightdecomp">highestWeightDecomp</a> : root_datum * weight -&gt; rep_decomp
  val <a href="#val-decompdim">decompDim</a> : rep_decomp -&gt; IntInf.int
  val <a href="#val-decompadd">decompAdd</a> : rep_decomp * rep_decomp -&gt; rep_decomp
  val <a href="#val-decompscale">decompScale</a> : IntInf.int * rep_decomp -&gt; rep_decomp
  val <a href="#val-decompequal">decompEqual</a> : rep_decomp * rep_decomp -&gt; bool
  val <a href="#val-dualdecomp">dualDecomp</a> : rep_decomp -&gt; rep_decomp
  val <a href="#val-isselfdual">isSelfDual</a> : root_datum * weight -&gt; bool
  val <a href="#val-frobeniusschurindicator">frobeniusSchurIndicator</a> : root_datum * weight -&gt; int
  val <a href="#val-tensorproduct">tensorProduct</a> : budget -&gt; rep_decomp * rep_decomp -&gt; (rep_decomp, rep_decomp) MathError.decision
  val <a href="#val-tensorproductweights">tensorProductWeights</a> :
      budget -&gt; root_datum * weight * weight -&gt; (rep_decomp, rep_decomp) MathError.decision
  val <a href="#val-adamsoperation">adamsOperation</a> : budget -&gt; rep_decomp * int -&gt; (rep_decomp, rep_decomp) MathError.decision
  val <a href="#val-symmetricpower">symmetricPower</a> : budget -&gt; rep_decomp * int -&gt; (rep_decomp, rep_decomp) MathError.decision
  val <a href="#val-exteriorpower">exteriorPower</a> : budget -&gt; rep_decomp * int -&gt; (rep_decomp, rep_decomp) MathError.decision
  val <a href="#val-plethysm">plethysm</a> : budget -&gt; rep_decomp * int list -&gt; (rep_decomp, rep_decomp) MathError.decision
  val <a href="#val-regularsubalgebraembeddings">regularSubalgebraEmbeddings</a> : root_datum -&gt; subalgebra_embedding list
  val <a href="#val-maximalsubalgebraembeddings">maximalSubalgebraEmbeddings</a> : root_datum -&gt; subalgebra_embedding list
  val <a href="#val-branch">branch</a> : budget -&gt; subalgebra_embedding * rep_decomp -&gt; (rep_decomp, rep_decomp) MathError.decision
  val <a href="#val-branchweight">branchWeight</a> : budget -&gt; subalgebra_embedding * weight -&gt; (rep_decomp, rep_decomp) MathError.decision
  val <a href="#val-highestweightmodule">highestWeightModule</a> :
      budget -&gt; 'k lie_alg * root_datum * weight -&gt; ('k hw_module, int) MathError.decision
  val <a href="#val-standardmodule">standardModule</a> : budget -&gt; 'k lie_alg * root_datum -&gt; ('k hw_module, int) MathError.decision
  val <a href="#val-adjointmodule">adjointModule</a> : 'k lie_alg * root_datum -&gt; 'k hw_module
  val <a href="#val-crystalgraph">crystalGraph</a> : budget -&gt; root_datum * weight -&gt; (crystal_graph, int) MathError.decision
  val <a href="#val-crystale">crystalE</a> : crystal_graph * int * int -&gt; int option
  val <a href="#val-crystalf">crystalF</a> : crystal_graph * int * int -&gt; int option
  val <a href="#val-crystaltensorproduct">crystalTensorProduct</a> : budget -&gt; crystal_graph * crystal_graph -&gt; (crystal_graph, int) MathError.decision
  val <a href="#val-crystalhighestweights">crystalHighestWeights</a> : crystal_graph -&gt; weight list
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

Explicit Lie-theory resource budget matching [`LIE_BUDGET.t`](../sig/LIE_BUDGET.md#type-t).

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

### <a name="type-root_datum"></a>`root_datum`

```sml
type root_datum
```

Root datum handle ([`ROOT_DATUM.t`](../sig/ROOT_DATUM.md#type-t), refined via `where type`).

### <a name="type-lie_alg"></a>`lie_alg`

```sml
type 'k lie_alg
```

Lie algebra handle ([`LIE_ALG.t`](../sig/LIE_ALG.md#type-t), refined via `where type`).

### <a name="type-weight"></a>`weight`

```sml
type weight = IntInf.int vector
```

Integral weight in fundamental-weight coordinates `[w_1, ..., w_r]`.

### <a name="type-weight_mult"></a>`weight_mult`

```sml
type weight_mult = {
  weight : weight,
  mult : IntInf.int
}
```

Weight paired with its exact multiplicity inside a finite-dimensional representation.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-weight_mult.weight"></a>`weight` | `weight` |  |
| <a name="fld-weight_mult.mult"></a>`mult` | `IntInf.int` |  |

### <a name="type-rep_decomp"></a>`rep_decomp`

```sml
type rep_decomp = {
  rootDatum : root_datum,
  summands : (weight * IntInf.int) list
}
```

Formal Lie representation decomposition `sum m_i * V(lambda_i)` over `rootDatum`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rep_decomp.rootdatum"></a>`rootDatum` | `root_datum` |  |
| <a name="fld-rep_decomp.summands"></a>`summands` | `(weight * IntInf.int) list` |  |

### <a name="type-hw_module"></a>`hw_module`

```sml
type 'k hw_module = {
  rootDatum : root_datum,
  field : 'k RingCtx.field_ctx,
  highestWeight : weight,
  dim : int,
  weights : weight vector,
  actionMatrices : 'k MatCtx.mat vector
}
```

Explicit finite-dimensional highest-weight Lie algebra module `V(highestWeight)` with generator action matrices.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hw_module.rootdatum"></a>`rootDatum` | `root_datum` |  |
| <a name="fld-hw_module.field"></a>`field` | `'k RingCtx.field_ctx` |  |
| <a name="fld-hw_module.highestweight"></a>`highestWeight` | `weight` |  |
| <a name="fld-hw_module.dim"></a>`dim` | `int` |  |
| <a name="fld-hw_module.weights"></a>`weights` | `weight vector` |  |
| <a name="fld-hw_module.actionmatrices"></a>`actionMatrices` | `'k MatCtx.mat vector` |  |

### <a name="type-subalgebra_embedding"></a>`subalgebra_embedding`

```sml
type subalgebra_embedding = {
  parent : root_datum,
  sub : root_datum,
  projMatrix : IntMat.t,
  isRegular : bool,
  label : string
}
```

Embedding of a regular or maximal Lie subalgebra defined by weight projection matrix `projMatrix`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-subalgebra_embedding.parent"></a>`parent` | `root_datum` |  |
| <a name="fld-subalgebra_embedding.sub"></a>`sub` | `root_datum` |  |
| <a name="fld-subalgebra_embedding.projmatrix"></a>`projMatrix` | `IntMat.t` |  |
| <a name="fld-subalgebra_embedding.isregular"></a>`isRegular` | `bool` |  |
| <a name="fld-subalgebra_embedding.label"></a>`label` | `string` |  |

### <a name="type-crystal_vertex"></a>`crystal_vertex`

```sml
type crystal_vertex = {
  id : int,
  weight : weight,
  label : string,
  eArrows : (int * int) list,
  fArrows : (int * int) list,
  epsilon : int vector,
  phi : int vector
}
```

Vertex of a Littelmann / Kashiwara crystal graph `B(lambda)` with Kashiwara operators `e_i`, `f_i`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-crystal_vertex.id"></a>`id` | `int` |  |
| <a name="fld-crystal_vertex.weight"></a>`weight` | `weight` |  |
| <a name="fld-crystal_vertex.label"></a>`label` | `string` |  |
| <a name="fld-crystal_vertex.earrows"></a>`eArrows` | `(int * int) list` |  |
| <a name="fld-crystal_vertex.farrows"></a>`fArrows` | `(int * int) list` |  |
| <a name="fld-crystal_vertex.epsilon"></a>`epsilon` | `int vector` |  |
| <a name="fld-crystal_vertex.phi"></a>`phi` | `int vector` |  |

### <a name="type-crystal_graph"></a>`crystal_graph`

```sml
type crystal_graph = {
  rootDatum : root_datum,
  highestWeight : weight,
  vertices : crystal_vertex vector
}
```

Complete Kashiwara / Littelmann crystal graph `B(highestWeight)` over `rootDatum`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-crystal_graph.rootdatum"></a>`rootDatum` | `root_datum` |  |
| <a name="fld-crystal_graph.highestweight"></a>`highestWeight` | `weight` |  |
| <a name="fld-crystal_graph.vertices"></a>`vertices` | `crystal_vertex vector` |  |

## Weyl dimension, Freudenthal multiplicities, and formal characters

### <a name="val-isdominant"></a>`isDominant`

```sml
val isDominant : root_datum * weight -> bool
```

`isDominant (rd, w)` returns `true` iff every fundamental-weight coordinate of `w` is non-negative.

### <a name="val-weyldimension"></a>`weylDimension`

```sml
val weylDimension : root_datum * weight -> IntInf.int
```

`weylDimension (rd, lambda)` evaluates the exact Weyl dimension formula for irreducible `V(lambda)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `lambda` is not dominant integral for `rd`.

**Equivalents** Magma V2.30 `RepresentationDimension`.

### <a name="val-casimireigenvalue"></a>`casimirEigenvalue`

```sml
val casimirEigenvalue : root_datum * weight -> Rational.t
```

`casimirEigenvalue (rd, lambda)` evaluates the quadratic Casimir scalar `(lambda + 2*rho | lambda)` on `V(lambda)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `lambda` is not dominant integral for `rd`.

### <a name="val-dominantweights"></a>`dominantWeights`

```sml
val dominantWeights : budget -> root_datum * weight -> (weight_mult list, weight_mult list) MathError.decision
```

`dominantWeights bdg (rd, lambda)` computes all dominant weights of `V(lambda)` and exact Freudenthal multiplicities.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `lambda` is not dominant integral.

**Equivalents** Magma V2.30 `DominantWeights`.

### <a name="val-weightmultiplicity"></a>`weightMultiplicity`

```sml
val weightMultiplicity : budget -> root_datum * weight * weight -> (IntInf.int, int) MathError.decision
```

`weightMultiplicity bdg (rd, lambda, mu)` computes the exact Freudenthal multiplicity of weight `mu` in `V(lambda)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `lambda` is not dominant integral.

**Equivalents** Magma V2.30 `WeightMultiplicity`.

### <a name="val-allweights"></a>`allWeights`

```sml
val allWeights : budget -> root_datum * weight -> (weight_mult list, weight_mult list) MathError.decision
```

`allWeights bdg (rd, lambda)` enumerates every weight in `V(lambda)` (expanding Weyl orbits) with exact multiplicities.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `lambda` is not dominant integral.

**Equivalents** Magma V2.30 `Weights`.

### <a name="val-highestweightdecomp"></a>`highestWeightDecomp`

```sml
val highestWeightDecomp : root_datum * weight -> rep_decomp
```

`highestWeightDecomp (rd, lambda)` constructs the singleton formal decomposition `1 * V(lambda)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `lambda` is not dominant integral.

**Equivalents** Magma V2.30 `LieRepresentationDecomposition`.

### <a name="val-decompdim"></a>`decompDim`

```sml
val decompDim : rep_decomp -> IntInf.int
```

`decompDim d` computes the total exact dimension `sum m_i * dim V(lambda_i)`.

### <a name="val-decompadd"></a>`decompAdd`

```sml
val decompAdd : rep_decomp * rep_decomp -> rep_decomp
```

`decompAdd (d1, d2)` forms the direct sum `d1 (+) d2` of formal decompositions over the same root datum.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if root data differ.

### <a name="val-decompscale"></a>`decompScale`

```sml
val decompScale : IntInf.int * rep_decomp -> rep_decomp
```

`decompScale (k, d)` scales all multiplicities in `d` by `k`.

### <a name="val-decompequal"></a>`decompEqual`

```sml
val decompEqual : rep_decomp * rep_decomp -> bool
```

`decompEqual (d1, d2)` tests exact equality of canonicalized formal decompositions `d1` and `d2`.

### <a name="val-dualdecomp"></a>`dualDecomp`

```sml
val dualDecomp : rep_decomp -> rep_decomp
```

`dualDecomp d` computes the contragredient dual decomposition `V(-w_0 lambda)` of `d`.

### <a name="val-isselfdual"></a>`isSelfDual`

```sml
val isSelfDual : root_datum * weight -> bool
```

`isSelfDual (rd, lambda)` returns `true` iff `V(lambda)` is isomorphic to its dual `V(-w_0 lambda)`.

### <a name="val-frobeniusschurindicator"></a>`frobeniusSchurIndicator`

```sml
val frobeniusSchurIndicator : root_datum * weight -> int
```

`frobeniusSchurIndicator (rd, lambda)` returns `+1` (orthogonal), `~1` (symplectic), or `0` (complex/non-self-dual).

## Tensor products (Klimyk), powers, plethysm, and branching

### <a name="val-tensorproduct"></a>`tensorProduct`

```sml
val tensorProduct : budget -> rep_decomp * rep_decomp -> (rep_decomp, rep_decomp) MathError.decision
```

`tensorProduct bdg (d1, d2)` decomposes `d1 (x) d2` via the Klimyk / Brauer-Klimyk formula.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if root data differ.

**Equivalents** Magma V2.30 `TensorProduct`.

### <a name="val-tensorproductweights"></a>`tensorProductWeights`

```sml
val tensorProductWeights :
    budget -> root_datum * weight * weight -> (rep_decomp, rep_decomp) MathError.decision
```

`tensorProductWeights bdg (rd, lambda, mu)` decomposes `V(lambda) (x) V(mu)` directly.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `lambda` or `mu` is not dominant integral.

### <a name="val-adamsoperation"></a>`adamsOperation`

```sml
val adamsOperation : budget -> rep_decomp * int -> (rep_decomp, rep_decomp) MathError.decision
```

`adamsOperation bdg (d, k)` applies the `k`\-th Adams operation `psi^k(d)` (`k >= 1`) to formal character `d`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `k < 1`.

**Equivalents** Magma V2.30 `AdamsOperator`.

### <a name="val-symmetricpower"></a>`symmetricPower`

```sml
val symmetricPower : budget -> rep_decomp * int -> (rep_decomp, rep_decomp) MathError.decision
```

`symmetricPower bdg (d, k)` decomposes the `k`\-th symmetric power `Sym^k(d)` (`k >= 0`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `k < 0`.

**Equivalents** Magma V2.30 `SymmetricPower`.

### <a name="val-exteriorpower"></a>`exteriorPower`

```sml
val exteriorPower : budget -> rep_decomp * int -> (rep_decomp, rep_decomp) MathError.decision
```

`exteriorPower bdg (d, k)` decomposes the `k`\-th exterior power `Lambda^k(d)` (`k >= 0`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `k < 0`.

**Equivalents** Magma V2.30 `ExteriorPower`.

### <a name="val-plethysm"></a>`plethysm`

```sml
val plethysm : budget -> rep_decomp * int list -> (rep_decomp, rep_decomp) MathError.decision
```

`plethysm bdg (d, partition)` decomposes Schur-functor plethysm `S_partition(d)` via Adams operations.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `partition` is not a valid integer partition.

**Equivalents** Magma V2.30 `Plethysm`.

### <a name="val-regularsubalgebraembeddings"></a>`regularSubalgebraEmbeddings`

```sml
val regularSubalgebraEmbeddings : root_datum -> subalgebra_embedding list
```

`regularSubalgebraEmbeddings rd` returns Borel-de Siebenthal maximal regular subalgebra embeddings into `rd`.

### <a name="val-maximalsubalgebraembeddings"></a>`maximalSubalgebraEmbeddings`

```sml
val maximalSubalgebraEmbeddings : root_datum -> subalgebra_embedding list
```

`maximalSubalgebraEmbeddings rd` returns maximal regular and special subalgebra embeddings into `rd`.

### <a name="val-branch"></a>`branch`

```sml
val branch : budget -> subalgebra_embedding * rep_decomp -> (rep_decomp, rep_decomp) MathError.decision
```

`branch bdg (emb, d)` restricts `d` along subalgebra embedding `emb` and decomposes into subalgebra irreducibles.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `#rootDatum d` differs from `#parent emb`.

**Equivalents** Magma V2.30 `Branch`.

### <a name="val-branchweight"></a>`branchWeight`

```sml
val branchWeight : budget -> subalgebra_embedding * weight -> (rep_decomp, rep_decomp) MathError.decision
```

`branchWeight bdg (emb, lambda)` restricts irreducible `V(lambda)` along `emb`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `lambda` is not dominant integral for `#parent emb`.

## Explicit highest-weight modules and Kashiwara / Littelmann crystal graphs

### <a name="val-highestweightmodule"></a>`highestWeightModule`

```sml
val highestWeightModule :
    budget -> 'k lie_alg * root_datum * weight -> ('k hw_module, int) MathError.decision
```

`highestWeightModule bdg (l, rd, lambda)` constructs explicit matrix module `V(lambda)` over Lie algebra `l` via UEA / Verma quotient.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `lambda` is not dominant integral.

**Equivalents** Magma V2.30 `HighestWeightModule`, `HighestWeightRepresentation`.

### <a name="val-standardmodule"></a>`standardModule`

```sml
val standardModule : budget -> 'k lie_alg * root_datum -> ('k hw_module, int) MathError.decision
```

`standardModule bdg (l, rd)` constructs the natural/minimal faithful highest-weight module of split Lie algebra `l`.

### <a name="val-adjointmodule"></a>`adjointModule`

```sml
val adjointModule : 'k lie_alg * root_datum -> 'k hw_module
```

`adjointModule (l, rd)` constructs the adjoint highest-weight module of split Lie algebra `l`.

### <a name="val-crystalgraph"></a>`crystalGraph`

```sml
val crystalGraph : budget -> root_datum * weight -> (crystal_graph, int) MathError.decision
```

`crystalGraph bdg (rd, lambda)` constructs the Littelmann / Kashiwara crystal graph `B(lambda)` with operators `e_i`, `f_i`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `lambda` is not dominant integral.

**Equivalents** Magma V2.30 `CrystalGraph`.

### <a name="val-crystale"></a>`crystalE`

```sml
val crystalE : crystal_graph * int * int -> int option
```

`crystalE (cg, i, vId)` evaluates Kashiwara raising operator `e_i` (`1 <= i <= rank`) on vertex `vId`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `i` or `vId` is out of range.

### <a name="val-crystalf"></a>`crystalF`

```sml
val crystalF : crystal_graph * int * int -> int option
```

`crystalF (cg, i, vId)` evaluates Kashiwara lowering operator `f_i` (`1 <= i <= rank`) on vertex `vId`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `i` or `vId` is out of range.

### <a name="val-crystaltensorproduct"></a>`crystalTensorProduct`

```sml
val crystalTensorProduct : budget -> crystal_graph * crystal_graph -> (crystal_graph, int) MathError.decision
```

`crystalTensorProduct bdg (cg1, cg2)` forms the Kashiwara tensor product crystal `cg1 (x) cg2`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if root data differ.

### <a name="val-crystalhighestweights"></a>`crystalHighestWeights`

```sml
val crystalHighestWeights : crystal_graph -> weight list
```

`crystalHighestWeights cg` returns the weights of all highest-weight vertices (`e_i(v) = NONE` for all `i`) in `cg`.

---

<sub>Generated by runedoc from lib/math/lie/lie\_reps\_sig.sml; do not edit.</sub>
