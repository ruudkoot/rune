# signature BASIC_ALG

[Non-Commutative &amp; Finite-Dimensional Algebras](../README.md) &rsaquo; Mathematics &rsaquo; **BASIC_ALG**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 43 of 43 entries documented |
| Tests | not listed |
| Source | [lib/math/ncalg/basic\_alg\_sig.sml](../../../../../lib/math/ncalg/basic_alg_sig.sml) |

## Synopsis

```sml
signature BASIC_ALG
structure BasicAlg :> BASIC_ALG
```

| Implementation |  | Source |
| --- | --- | --- |
| [`BasicAlg`](../str/BasicAlg.md) | Basic algebras (`H94`): Carlson path-tree basic algebras from quivers with admissible relations, projective action matrices, or finite `p`\-group algebras `F_q[P]`; simple/projective/injective/radical/socle/top/syzygy modules and `SparseExactCore` `Hom_A`; minimal projective resolutions, `ChainComplex` export, `Ext`, `Tor`, graded Yoneda cohomology rings, and Kadeishvili/Merkulov homological perturbation `A_infinity` maps `m_k` satisfying Keller's exact Stasheff identities. | [lib/math/ncalg/basic\_alg.sml](../../../../../lib/math/ncalg/basic_alg.sml) |

Basic algebras (`H94`): Carlson path-tree basic algebras and quivers with
admissible relations, projective resolutions, `Ext`, `Tor`, graded cohomology
rings `Ext^*_A(S, S)`, and `A_infinity`\-multiplication maps `m_k`.

Follows Rune's global row-vector right-module convention (`v |-> v * M_a`)
with 0-based vertex and arrow indexing, supporting finite `p`\-group algebras
`F_p[P]`, Morita-equivalent basic algebras, and homological perturbation.

**Equivalents** Magma V2.30 `H94` (`Basic Algebras`), `BasicAlgebra`,
`ProjectiveModule`, `SimpleModule`, `InjectiveModule`, `ProjectiveCover`,
`ProjectiveResolution`, `CompactProjectiveResolution`, `CohomologyRing`,
`Ext`, `Tor`, `AInfinityRecord`, `MasseyProduct`; GAP `QPA`.

## Contents

[Types](#types) &middot;
[Construction and inspection](#construction-and-inspection) &middot;
[Modules: simple, projective, injective, radical, socle, and homomorphisms](#modules-simple-projective-injective-radical-socle-and-homomorphisms) &middot;
[Projective resolutions, Ext, Tor, cohomology ring, and A-infinity structure](#projective-resolutions-ext-tor-cohomology-ring-and-a-infinity-structure)

## Interface

<pre>
signature BASIC_ALG =
sig
  type <a href="#type-budget">budget</a> = {
    <a href="#fld-budget.math">math</a> : MathBudget.t,
    <a href="#fld-budget.maxalgdim">maxAlgDim</a> : int,
    <a href="#fld-budget.maxgbdegree">maxGbDegree</a> : int,
    <a href="#fld-budget.maxgbpolys">maxGbPolys</a> : int,
    <a href="#fld-budget.maxgboverlaps">maxGbOverlaps</a> : int,
    <a href="#fld-budget.maxresolutiondeg">maxResolutionDeg</a> : int,
    <a href="#fld-budget.maxclifforddim">maxCliffordDim</a> : int,
    <a href="#fld-budget.maxgrouporder">maxGroupOrder</a> : int
  }
  type <a href="#type-arrow">arrow</a> = {
    <a href="#fld-arrow.id">id</a> : int,
    <a href="#fld-arrow.source">source</a> : int,
    <a href="#fld-arrow.target">target</a> : int,
    <a href="#fld-arrow.name">name</a> : string
  }
  type <a href="#type-quiver">quiver</a> = {
    <a href="#fld-quiver.numvertices">numVertices</a> : int,
    <a href="#fld-quiver.arrows">arrows</a> : arrow vector
  }
  type <a href="#type-path">path</a> = {
    <a href="#fld-path.startvertex">startVertex</a> : int,
    <a href="#fld-path.endvertex">endVertex</a> : int,
    <a href="#fld-path.arrows">arrows</a> : int list
  }
  type 'k <a href="#type-path_comb">path_comb</a> = (path * 'k) list
  type 'k <a href="#type-t">t</a>
  type 'k <a href="#type-mod_rep">mod_rep</a> = {
    <a href="#fld-mod_rep.dim">dim</a> : int,
    <a href="#fld-mod_rep.vertexdims">vertexDims</a> : int vector,
    <a href="#fld-mod_rep.idempotentmats">idempotentMats</a> : 'k MatCtx.mat vector,
    <a href="#fld-mod_rep.arrowmats">arrowMats</a> : 'k MatCtx.mat vector
  }
  type 'k <a href="#type-proj_resolution">proj_resolution</a> = {
    <a href="#fld-proj_resolution.maxdegree">maxDegree</a> : int,
    <a href="#fld-proj_resolution.projmultiplicities">projMultiplicities</a> : int vector vector,
    <a href="#fld-proj_resolution.differentials">differentials</a> : 'k MatCtx.mat vector,
    <a href="#fld-proj_resolution.ranks">ranks</a> : int vector,
    <a href="#fld-proj_resolution.isminimal">isMinimal</a> : bool
  }
  type 'k <a href="#type-ext_space">ext_space</a> = {
    <a href="#fld-ext_space.degree">degree</a> : int,
    <a href="#fld-ext_space.dim">dim</a> : int,
    <a href="#fld-ext_space.cocyclebasis">cocycleBasis</a> : 'k MatCtx.mat list,
    <a href="#fld-ext_space.coboundarydim">coboundaryDim</a> : int
  }
  type 'k <a href="#type-tor_space">tor_space</a> = {
    <a href="#fld-tor_space.degree">degree</a> : int,
    <a href="#fld-tor_space.dim">dim</a> : int,
    <a href="#fld-tor_space.basis">basis</a> : 'k vector list
  }
  type 'k <a href="#type-cohom_gen">cohom_gen</a> = {
    <a href="#fld-cohom_gen.degree">degree</a> : int,
    <a href="#fld-cohom_gen.name">name</a> : string,
    <a href="#fld-cohom_gen.cocycle">cocycle</a> : 'k MatCtx.mat
  }
  type 'k <a href="#type-cohom_ring">cohom_ring</a> = {
    <a href="#fld-cohom_ring.maxdegree">maxDegree</a> : int,
    <a href="#fld-cohom_ring.poincareseries">poincareSeries</a> : int vector,
    <a href="#fld-cohom_ring.generators">generators</a> : 'k cohom_gen list,
    <a href="#fld-cohom_ring.cupproduct">cupProduct</a> : (int * 'k vector) * (int * 'k vector) -&gt; 'k vector,
    <a href="#fld-cohom_ring.relations">relations</a> : (int * string) list
  }
  type 'k <a href="#type-a_infinity_map">a_infinity_map</a> = {
    <a href="#fld-a_infinity_map.arity">arity</a> : int,
    <a href="#fld-a_infinity_map.maxtotaldeg">maxTotalDeg</a> : int,
    <a href="#fld-a_infinity_map.eval">eval</a> : (int * 'k vector) list -&gt; 'k vector
  }
  val <a href="#val-fromquiverrelations">fromQuiverRelations</a> : budget -&gt; 'k RingCtx.field_ctx * quiver * 'k path_comb list -&gt; 'k t
  val <a href="#val-fromprojectiveactions">fromProjectiveActions</a> : 'k RingCtx.field_ctx * int * 'k MatCtx.mat vector vector -&gt; 'k t
  val <a href="#val-frompgroupalgebra">fromPGroupAlgebra</a> : budget -&gt; 'k RingCtx.finite_field_ctx * 'g RingCtx.group_ctx * 'g list -&gt; 'k t
  val <a href="#val-field">field</a> : 'k t -&gt; 'k RingCtx.field_ctx
  val <a href="#val-quiverof">quiverOf</a> : 'k t -&gt; quiver
  val <a href="#val-numprojectives">numProjectives</a> : 'k t -&gt; int
  val <a href="#val-dim">dim</a> : 'k t -&gt; int
  val <a href="#val-projectivedims">projectiveDims</a> : 'k t -&gt; int vector
  val <a href="#val-cartanmatrix">cartanMatrix</a> : 'k t -&gt; IntMat.t
  val <a href="#val-loewylength">loewyLength</a> : 'k t -&gt; int
  val <a href="#val-tomultables">toMulTables</a> : 'k t -&gt; 'k MatCtx.mat vector
  val <a href="#val-opposite">opposite</a> : 'k t -&gt; 'k t
  val <a href="#val-simplemodule">simpleModule</a> : 'k t * int -&gt; 'k mod_rep
  val <a href="#val-projectivemodule">projectiveModule</a> : 'k t * int -&gt; 'k mod_rep
  val <a href="#val-injectivemodule">injectiveModule</a> : 'k t * int -&gt; 'k mod_rep
  val <a href="#val-regularmodule">regularModule</a> : 'k t -&gt; 'k mod_rep
  val <a href="#val-moduledirectsum">moduleDirectSum</a> : 'k t * 'k mod_rep list -&gt; 'k mod_rep
  val <a href="#val-radicalofmodule">radicalOfModule</a> : 'k t * 'k mod_rep -&gt; {<a href="#fld-radicalofmodule.sub">sub</a> : 'k mod_rep, <a href="#fld-radicalofmodule.basis">basis</a> : 'k MatCtx.mat}
  val <a href="#val-socleofmodule">socleOfModule</a> : 'k t * 'k mod_rep -&gt; {<a href="#fld-socleofmodule.sub">sub</a> : 'k mod_rep, <a href="#fld-socleofmodule.basis">basis</a> : 'k MatCtx.mat}
  val <a href="#val-topofmodule">topOfModule</a> : 'k t * 'k mod_rep -&gt; {<a href="#fld-topofmodule.quot">quot</a> : 'k mod_rep, <a href="#fld-topofmodule.projection">projection</a> : 'k MatCtx.mat}
  val <a href="#val-projectivecover">projectiveCover</a> : 'k t * 'k mod_rep -&gt; {<a href="#fld-projectivecover.multiplicities">multiplicities</a> : int vector, <a href="#fld-projectivecover.cover">cover</a> : 'k mod_rep, <a href="#fld-projectivecover.epimorphism">epimorphism</a> : 'k MatCtx.mat}
  val <a href="#val-syzygy">syzygy</a> : 'k t * 'k mod_rep -&gt; {<a href="#fld-syzygy.syzygymod">syzygyMod</a> : 'k mod_rep, <a href="#fld-syzygy.embedding">embedding</a> : 'k MatCtx.mat}
  val <a href="#val-homspace">homSpace</a> : 'k t * 'k mod_rep * 'k mod_rep -&gt; 'k MatCtx.mat list
  val <a href="#val-projectiveresolution">projectiveResolution</a> : budget -&gt; 'k t * 'k mod_rep * int -&gt; 'k proj_resolution
  val <a href="#val-resolutiontochaincomplex">resolutionToChainComplex</a> : 'k t * 'k proj_resolution -&gt; 'k ChainComplex.field_complex
  val <a href="#val-ext">ext</a> : budget -&gt; 'k t * 'k mod_rep * 'k mod_rep * int -&gt; 'k ext_space
  val <a href="#val-tor">tor</a> : budget -&gt; 'k t * 'k mod_rep * 'k mod_rep * int -&gt; 'k tor_space
  val <a href="#val-cohomologyring">cohomologyRing</a> : budget -&gt; 'k t * 'k mod_rep * int -&gt; 'k cohom_ring
  val <a href="#val-ainfinitymaps">aInfinityMaps</a> : budget -&gt; 'k t * 'k mod_rep * int * int -&gt; 'k a_infinity_map list
  val <a href="#val-verifystasheff">verifyStasheff</a> : 'k RingCtx.field_ctx * 'k a_infinity_map list * (int * 'k vector) list -&gt; bool
end
</pre>

## Types

### <a name="type-budget"></a>`budget`

```sml
type budget = {
  math : MathBudget.t,
  maxAlgDim : int,
  maxGbDegree : int,
  maxGbPolys : int,
  maxGbOverlaps : int,
  maxResolutionDeg : int,
  maxCliffordDim : int,
  maxGroupOrder : int
}
```

Explicit algebra resource budget matching [`NCALG_BUDGET.t`](../sig/NCALG_BUDGET.md#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-budget.math"></a>`math` | `MathBudget.t` |  |
| <a name="fld-budget.maxalgdim"></a>`maxAlgDim` | `int` |  |
| <a name="fld-budget.maxgbdegree"></a>`maxGbDegree` | `int` |  |
| <a name="fld-budget.maxgbpolys"></a>`maxGbPolys` | `int` |  |
| <a name="fld-budget.maxgboverlaps"></a>`maxGbOverlaps` | `int` |  |
| <a name="fld-budget.maxresolutiondeg"></a>`maxResolutionDeg` | `int` |  |
| <a name="fld-budget.maxclifforddim"></a>`maxCliffordDim` | `int` |  |
| <a name="fld-budget.maxgrouporder"></a>`maxGroupOrder` | `int` |  |

### <a name="type-arrow"></a>`arrow`

```sml
type arrow = {
  id : int,
  source : int,
  target : int,
  name : string
}
```

Directed quiver arrow with 0-based identifier, source vertex, target vertex, and display name.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-arrow.id"></a>`id` | `int` |  |
| <a name="fld-arrow.source"></a>`source` | `int` |  |
| <a name="fld-arrow.target"></a>`target` | `int` |  |
| <a name="fld-arrow.name"></a>`name` | `string` |  |

### <a name="type-quiver"></a>`quiver`

```sml
type quiver = {
  numVertices : int,
  arrows : arrow vector
}
```

Finite quiver `Q = (Q_0, Q_1)` with vertices `0 .. numVertices - 1`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-quiver.numvertices"></a>`numVertices` | `int` |  |
| <a name="fld-quiver.arrows"></a>`arrows` | `arrow vector` |  |

### <a name="type-path"></a>`path`

```sml
type path = {
  startVertex : int,
  endVertex : int,
  arrows : int list
}
```

Oriented path in a quiver composed left-to-right (`arrows = []` is the stationary path at `startVertex`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-path.startvertex"></a>`startVertex` | `int` |  |
| <a name="fld-path.endvertex"></a>`endVertex` | `int` |  |
| <a name="fld-path.arrows"></a>`arrows` | `int list` |  |

### <a name="type-path_comb"></a>`path_comb`

```sml
type 'k path_comb = (path * 'k) list
```

Linear combination of paths sharing start and end vertices (an admissible quiver relation).

### <a name="type-t"></a>`t`

```sml
type 'k t
```

Finite-dimensional basic algebra `A = KQ / I` stored in Carlson path-tree form.

### <a name="type-mod_rep"></a>`mod_rep`

```sml
type 'k mod_rep = {
  dim : int,
  vertexDims : int vector,
  idempotentMats : 'k MatCtx.mat vector,
  arrowMats : 'k MatCtx.mat vector
}
```

Right `A`\-module specified by vertex idempotent projections and arrow right-action matrices.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mod_rep.dim"></a>`dim` | `int` |  |
| <a name="fld-mod_rep.vertexdims"></a>`vertexDims` | `int vector` |  |
| <a name="fld-mod_rep.idempotentmats"></a>`idempotentMats` | `'k MatCtx.mat vector` |  |
| <a name="fld-mod_rep.arrowmats"></a>`arrowMats` | `'k MatCtx.mat vector` |  |

### <a name="type-proj_resolution"></a>`proj_resolution`

```sml
type 'k proj_resolution = {
  maxDegree : int,
  projMultiplicities : int vector vector,
  differentials : 'k MatCtx.mat vector,
  ranks : int vector,
  isMinimal : bool
}
```

Compact minimal projective resolution `P_d -> ... -> P_1 -> P_0 -> M -> 0`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-proj_resolution.maxdegree"></a>`maxDegree` | `int` |  |
| <a name="fld-proj_resolution.projmultiplicities"></a>`projMultiplicities` | `int vector vector` | `projMultiplicities[n][i]` \= multiplicity of `P_i` in `P_n`. |
| <a name="fld-proj_resolution.differentials"></a>`differentials` | `'k MatCtx.mat vector` | Row-action differentials `d_n : P_n -> P_{n-1}` for `n = 1..maxDegree`. |
| <a name="fld-proj_resolution.ranks"></a>`ranks` | `int vector` | Total `K`\-dimension `dim_K(P_n)` for `n = 0..maxDegree`. |
| <a name="fld-proj_resolution.isminimal"></a>`isMinimal` | `bool` | `true` iff `im(d_n) <= rad(P_{n-1})` for every `n >= 1`. |

### <a name="type-ext_space"></a>`ext_space`

```sml
type 'k ext_space = {
  degree : int,
  dim : int,
  cocycleBasis : 'k MatCtx.mat list,
  coboundaryDim : int
}
```

Computed `Ext^n_A(M, N)` space represented by cocycle matrices modulo coboundaries.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ext_space.degree"></a>`degree` | `int` |  |
| <a name="fld-ext_space.dim"></a>`dim` | `int` |  |
| <a name="fld-ext_space.cocyclebasis"></a>`cocycleBasis` | `'k MatCtx.mat list` |  |
| <a name="fld-ext_space.coboundarydim"></a>`coboundaryDim` | `int` |  |

### <a name="type-tor_space"></a>`tor_space`

```sml
type 'k tor_space = {
  degree : int,
  dim : int,
  basis : 'k vector list
}
```

Computed `Tor_n^A(M, N)` vector space.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tor_space.degree"></a>`degree` | `int` |  |
| <a name="fld-tor_space.dim"></a>`dim` | `int` |  |
| <a name="fld-tor_space.basis"></a>`basis` | `'k vector list` |  |

### <a name="type-cohom_gen"></a>`cohom_gen`

```sml
type 'k cohom_gen = {
  degree : int,
  name : string,
  cocycle : 'k MatCtx.mat
}
```

Homogeneous generator of the graded cohomology ring `Ext^*_A(S, S)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cohom_gen.degree"></a>`degree` | `int` |  |
| <a name="fld-cohom_gen.name"></a>`name` | `string` |  |
| <a name="fld-cohom_gen.cocycle"></a>`cocycle` | `'k MatCtx.mat` |  |

### <a name="type-cohom_ring"></a>`cohom_ring`

```sml
type 'k cohom_ring = {
  maxDegree : int,
  poincareSeries : int vector,
  generators : 'k cohom_gen list,
  cupProduct : (int * 'k vector) * (int * 'k vector) -> 'k vector,
  relations : (int * string) list
}
```

Truncated graded cohomology ring `Ext^*_A(M, M)` up to `maxDegree`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cohom_ring.maxdegree"></a>`maxDegree` | `int` |  |
| <a name="fld-cohom_ring.poincareseries"></a>`poincareSeries` | `int vector` |  |
| <a name="fld-cohom_ring.generators"></a>`generators` | `'k cohom_gen list` |  |
| <a name="fld-cohom_ring.cupproduct"></a>`cupProduct` | `(int * 'k vector) * (int * 'k vector) -> 'k vector` |  |
| <a name="fld-cohom_ring.relations"></a>`relations` | `(int * string) list` |  |

### <a name="type-a_infinity_map"></a>`a_infinity_map`

```sml
type 'k a_infinity_map = {
  arity : int,
  maxTotalDeg : int,
  eval : (int * 'k vector) list -> 'k vector
}
```

Higher `A_infinity`\-multiplication map `m_k` of arity `k` and degree `2 - k` on `Ext^*`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-a_infinity_map.arity"></a>`arity` | `int` |  |
| <a name="fld-a_infinity_map.maxtotaldeg"></a>`maxTotalDeg` | `int` |  |
| <a name="fld-a_infinity_map.eval"></a>`eval` | `(int * 'k vector) list -> 'k vector` |  |

## Construction and inspection

### <a name="val-fromquiverrelations"></a>`fromQuiverRelations`

```sml
val fromQuiverRelations : budget -> 'k RingCtx.field_ctx * quiver * 'k path_comb list -> 'k t
```

`fromQuiverRelations bdg (ctx, q, rels)` builds finite-dimensional `KQ / <rels>` as a Carlson basic algebra.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget` if relations are non-admissible or quotient is infinite/oversized.

**Equivalents** Magma V2.30 `BasicAlgebra`.

### <a name="val-fromprojectiveactions"></a>`fromProjectiveActions`

```sml
val fromProjectiveActions : 'k RingCtx.field_ctx * int * 'k MatCtx.mat vector vector -> 'k t
```

`fromProjectiveActions (ctx, numProj, actionMats)` builds a basic algebra directly from Carlson projective action matrices.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `DimensionMismatch` on invalid projective block structure.

**Equivalents** Magma V2.30 `BasicAlgebra` (matrix action form).

### <a name="val-frompgroupalgebra"></a>`fromPGroupAlgebra`

```sml
val fromPGroupAlgebra : budget -> 'k RingCtx.finite_field_ctx * 'g RingCtx.group_ctx * 'g list -> 'k t
```

`fromPGroupAlgebra bdg (ffCtx, gCtx, gens)` constructs the local basic algebra `F_q[P]` for finite `p`\-group `<gens>`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget` if `<gens>` is not a `p`\-group or exceeds `#maxGroupOrder bdg`.

**Equivalents** Magma V2.30 `BasicAlgebra(P, K)`.

### <a name="val-field"></a>`field`

```sml
val field : 'k t -> 'k RingCtx.field_ctx
```

`field alg` returns the base [`RingCtx.field_ctx`](../../algebra/sig/RING_CTX.md#type-field_ctx).

### <a name="val-quiverof"></a>`quiverOf`

```sml
val quiverOf : 'k t -> quiver
```

`quiverOf alg` returns the underlying Gabriel quiver `Q` of `alg`.

### <a name="val-numprojectives"></a>`numProjectives`

```sml
val numProjectives : 'k t -> int
```

`numProjectives alg` returns the number of vertices / isomorphism classes of simple modules.

**Equivalents** Magma V2.30 `NumberOfProjectives`.

### <a name="val-dim"></a>`dim`

```sml
val dim : 'k t -> int
```

`dim alg` returns the total `K`\-dimension `sum_i dim(P_i)` of `alg`.

**Equivalents** Magma V2.30 `Dimension`.

### <a name="val-projectivedims"></a>`projectiveDims`

```sml
val projectiveDims : 'k t -> int vector
```

`projectiveDims alg` returns `#[dim(P_0), ..., dim(P_{r-1})]`.

### <a name="val-cartanmatrix"></a>`cartanMatrix`

```sml
val cartanMatrix : 'k t -> IntMat.t
```

`cartanMatrix alg` returns the `r x r` Cartan matrix `C_{ij} = [P_i : S_j] = dim(e_i A e_j)`.

**Equivalents** Magma V2.30 `CartanMatrix`.

### <a name="val-loewylength"></a>`loewyLength`

```sml
val loewyLength : 'k t -> int
```

`loewyLength alg` returns the nilpotency index `L` of `rad(alg)` (`rad(alg)^L = 0`).

### <a name="val-tomultables"></a>`toMulTables`

```sml
val toMulTables : 'k t -> 'k MatCtx.mat vector
```

`toMulTables alg` exports the right-multiplication structure matrices of `alg`.

### <a name="val-opposite"></a>`opposite`

```sml
val opposite : 'k t -> 'k t
```

`opposite alg` constructs the opposite basic algebra `alg^op` (reversing all quiver arrows).

**Equivalents** Magma V2.30 `OppositeAlgebra`.

## Modules: simple, projective, injective, radical, socle, and homomorphisms

### <a name="val-simplemodule"></a>`simpleModule`

```sml
val simpleModule : 'k t * int -> 'k mod_rep
```

`simpleModule (alg, i)` returns the 1-dimensional simple right `alg`\-module `S_i` at vertex `i`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `i` is out of range.

**Equivalents** Magma V2.30 `SimpleModule`.

### <a name="val-projectivemodule"></a>`projectiveModule`

```sml
val projectiveModule : 'k t * int -> 'k mod_rep
```

`projectiveModule (alg, i)` returns the indecomposable projective right module `P_i = e_i * alg`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `i` is out of range.

**Equivalents** Magma V2.30 `ProjectiveModule`.

### <a name="val-injectivemodule"></a>`injectiveModule`

```sml
val injectiveModule : 'k t * int -> 'k mod_rep
```

`injectiveModule (alg, i)` returns the indecomposable injective right module `I_i = Hom_K(alg * e_i, K)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `i` is out of range.

**Equivalents** Magma V2.30 `InjectiveModule`.

### <a name="val-regularmodule"></a>`regularModule`

```sml
val regularModule : 'k t -> 'k mod_rep
```

`regularModule alg` returns the right regular module `alg_alg = (+) P_i`.

### <a name="val-moduledirectsum"></a>`moduleDirectSum`

```sml
val moduleDirectSum : 'k t * 'k mod_rep list -> 'k mod_rep
```

`moduleDirectSum (alg, mods)` forms the direct sum of right `alg`\-modules `mods`.

### <a name="val-radicalofmodule"></a>`radicalOfModule`

```sml
val radicalOfModule : 'k t * 'k mod_rep -> {sub : 'k mod_rep, basis : 'k MatCtx.mat}
```

`radicalOfModule (alg, m)` computes `rad(m) = m * rad(alg)` with its embedding basis matrix.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-radicalofmodule.sub"></a>`sub` | `'k mod_rep` |  |
| <a name="fld-radicalofmodule.basis"></a>`basis` | `'k MatCtx.mat` |  |

### <a name="val-socleofmodule"></a>`socleOfModule`

```sml
val socleOfModule : 'k t * 'k mod_rep -> {sub : 'k mod_rep, basis : 'k MatCtx.mat}
```

`socleOfModule (alg, m)` computes `soc(m) = {v in m : v * rad(alg) = 0}` with its embedding basis matrix.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-socleofmodule.sub"></a>`sub` | `'k mod_rep` |  |
| <a name="fld-socleofmodule.basis"></a>`basis` | `'k MatCtx.mat` |  |

### <a name="val-topofmodule"></a>`topOfModule`

```sml
val topOfModule : 'k t * 'k mod_rep -> {quot : 'k mod_rep, projection : 'k MatCtx.mat}
```

`topOfModule (alg, m)` computes the semisimple head `m / rad(m)` with canonical projection matrix.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-topofmodule.quot"></a>`quot` | `'k mod_rep` |  |
| <a name="fld-topofmodule.projection"></a>`projection` | `'k MatCtx.mat` |  |

### <a name="val-projectivecover"></a>`projectiveCover`

```sml
val projectiveCover : 'k t * 'k mod_rep -> {multiplicities : int vector, cover : 'k mod_rep, epimorphism : 'k MatCtx.mat}
```

`projectiveCover (alg, m)` computes the minimal projective cover `P -> m -> 0`.

**Equivalents** Magma V2.30 `ProjectiveCover`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-projectivecover.multiplicities"></a>`multiplicities` | `int vector` |  |
| <a name="fld-projectivecover.cover"></a>`cover` | `'k mod_rep` |  |
| <a name="fld-projectivecover.epimorphism"></a>`epimorphism` | `'k MatCtx.mat` |  |

### <a name="val-syzygy"></a>`syzygy`

```sml
val syzygy : 'k t * 'k mod_rep -> {syzygyMod : 'k mod_rep, embedding : 'k MatCtx.mat}
```

`syzygy (alg, m)` computes the first Heller syzygy `Omega^1(m) = ker(P -> m)`.

**Equivalents** Magma V2.30 `SyzygyModule`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-syzygy.syzygymod"></a>`syzygyMod` | `'k mod_rep` |  |
| <a name="fld-syzygy.embedding"></a>`embedding` | `'k MatCtx.mat` |  |

### <a name="val-homspace"></a>`homSpace`

```sml
val homSpace : 'k t * 'k mod_rep * 'k mod_rep -> 'k MatCtx.mat list
```

`homSpace (alg, m, n)` computes a basis of `Hom_A(m, n)` via [`SparseExactCore`](../../../sparse-exact/str/SparseExactCore.md).

**Equivalents** Magma V2.30 `AHom`.

## Projective resolutions, Ext, Tor, cohomology ring, and A-infinity structure

### <a name="val-projectiveresolution"></a>`projectiveResolution`

```sml
val projectiveResolution : budget -> 'k t * 'k mod_rep * int -> 'k proj_resolution
```

`projectiveResolution bdg (alg, m, maxDeg)` builds the compact minimal projective resolution of `m` up to `maxDeg`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget` if `maxDeg < 0` or `maxDeg > #maxResolutionDeg bdg`.

**Equivalents** Magma V2.30 `ProjectiveResolution`, `CompactProjectiveResolution`.

### <a name="val-resolutiontochaincomplex"></a>`resolutionToChainComplex`

```sml
val resolutionToChainComplex : 'k t * 'k proj_resolution -> 'k ChainComplex.field_complex
```

`resolutionToChainComplex (alg, res)` converts `res` into a validated [`ChainComplex.field_complex`](../../linalg/sig/CHAIN_COMPLEX.md#type-field_complex).

### <a name="val-ext"></a>`ext`

```sml
val ext : budget -> 'k t * 'k mod_rep * 'k mod_rep * int -> 'k ext_space
```

`ext bdg (alg, m, n, deg)` computes `Ext^deg_A(m, n)` from a minimal projective resolution of `m`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget` if `deg < 0` or `deg > #maxResolutionDeg bdg`.

**Equivalents** Magma V2.30 `Ext`.

### <a name="val-tor"></a>`tor`

```sml
val tor : budget -> 'k t * 'k mod_rep * 'k mod_rep * int -> 'k tor_space
```

`tor bdg (alg, m, n, deg)` computes `Tor_deg^A(m, n)` (`m` right module, `n` left module given via `alg^op`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget` if `deg < 0` or `deg > #maxResolutionDeg bdg`.

**Equivalents** Magma V2.30 `Tor`.

### <a name="val-cohomologyring"></a>`cohomologyRing`

```sml
val cohomologyRing : budget -> 'k t * 'k mod_rep * int -> 'k cohom_ring
```

`cohomologyRing bdg (alg, m, maxDeg)` computes the graded Yoneda ring `Ext^*_A(m, m)` up to `maxDeg`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget` if `maxDeg < 0` or `maxDeg > #maxResolutionDeg bdg`.

**Equivalents** Magma V2.30 `CohomologyRing`.

### <a name="val-ainfinitymaps"></a>`aInfinityMaps`

```sml
val aInfinityMaps : budget -> 'k t * 'k mod_rep * int * int -> 'k a_infinity_map list
```

`aInfinityMaps bdg (alg, m, maxArity, maxTotalDeg)` computes higher `A_infinity`\-products `m_2, ..., m_{maxArity}` on `Ext^*_A(m, m)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget` if `maxArity < 2` or degrees exceed `bdg`.

**Equivalents** Magma V2.30 `AInfinityRecord`, `MasseyProduct`.

### <a name="val-verifystasheff"></a>`verifyStasheff`

```sml
val verifyStasheff : 'k RingCtx.field_ctx * 'k a_infinity_map list * (int * 'k vector) list -> bool
```

`verifyStasheff (ctx, maps, inputs)` verifies the `A_infinity` Stasheff identity on homogeneous `inputs`.

---

<sub>Generated by runedoc from lib/math/ncalg/basic\_alg\_sig.sml; do not edit.</sub>
