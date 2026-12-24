# signature GRAPH_FORCE

[Graph Visualization](../README.md) &rsaquo; Graphics &rsaquo; **GRAPH_FORCE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 40 of 40 entries documented |
| Tests | not listed |
| Source | [lib/graphviz/graph\_force\_sig.sml](../../../../lib/graphviz/graph_force_sig.sml) |

## Synopsis

```sml
signature GRAPH_FORCE
structure GraphForce :> GRAPH_FORCE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`GraphForce`](../str/GraphForce.md) | Force-directed, stress majorization, spectral, constrained, and multilevel 2D graph layout engines with steppable incremental state, warm-starting, and pinned nodes. | [lib/graphviz/graph\_force.sml](../../../../lib/graphviz/graph_force.sml) |

Force-directed, stress majorization, spectral, constrained, and multilevel
2D graph layout engines with steppable incremental state, warm-starting,
and pinned nodes.

## Contents

[Types and algorithms](#types-and-algorithms) &middot;
[Defaults](#defaults) &middot;
[Steppable incremental solver API](#steppable-incremental-solver-api) &middot;
[High-level monolithic layout entry points](#high-level-monolithic-layout-entry-points)

## Interface

<pre>
signature GRAPH_FORCE =
sig
  datatype <a href="#type-algorithm">algorithm</a> =
      <a href="#con-kamadakawai">KamadaKawai</a>
    | <a href="#con-stressmajorization">StressMajorization</a>
    | <a href="#con-pivotmds">PivotMds</a>
    | <a href="#con-ipsepcola">IpsepCola</a>
    | <a href="#con-spectralhall">SpectralHall</a>
    | <a href="#con-fruchtermanreingold">FruchtermanReingold</a>
    | <a href="#con-yifanhusfdp">YifanHuSfdp</a>
    | <a href="#con-fmmm">Fmmm</a>
    | <a href="#con-forceatlas2">ForceAtlas2</a>
    | <a href="#con-openord">OpenOrd</a>
    | <a href="#con-clusterorganic">ClusterOrganic</a>
  datatype <a href="#type-linear_solver">linear_solver</a> =
      <a href="#con-solvecg">SolveCg</a>
    | <a href="#con-solvesparsesym">SolveSparseSym</a>
  datatype <a href="#type-constraint">constraint</a> =
      <a href="#con-sepx">SepX</a> of {<a href="#fld-sepx.left">left</a> : Graph.node_id, <a href="#fld-sepx.right">right</a> : Graph.node_id, <a href="#fld-sepx.gap">gap</a> : real}
    | <a href="#con-sepy">SepY</a> of {<a href="#fld-sepy.top">top</a> : Graph.node_id, <a href="#fld-sepy.bottom">bottom</a> : Graph.node_id, <a href="#fld-sepy.gap">gap</a> : real}
    | <a href="#con-alignx">AlignX</a> of Graph.node_id list
    | <a href="#con-aligny">AlignY</a> of Graph.node_id list
  datatype <a href="#type-openord_stage">openord_stage</a> =
      <a href="#con-stageliquid">StageLiquid</a>
    | <a href="#con-stageexpansion">StageExpansion</a>
    | <a href="#con-stagecooldown">StageCooldown</a>
    | <a href="#con-stagecrunch">StageCrunch</a>
    | <a href="#con-stagesimmer">StageSimmer</a>
    | <a href="#con-stagedone">StageDone</a>
  type <a href="#type-stress_options">stress_options</a> = {
    <a href="#fld-stress_options.edgelengthpt">edgeLengthPt</a> : real,
    <a href="#fld-stress_options.weightalpha">weightAlpha</a> : real,
    <a href="#fld-stress_options.linearsolver">linearSolver</a> : linear_solver,
    <a href="#fld-stress_options.solvertol">solverTol</a> : real,
    <a href="#fld-stress_options.disconnectedgappt">disconnectedGapPt</a> : real
  }
  type <a href="#type-pivot_mds_options">pivot_mds_options</a> = {
    <a href="#fld-pivot_mds_options.pivots">pivots</a> : int,
    <a href="#fld-pivot_mds_options.edgelengthpt">edgeLengthPt</a> : real,
    <a href="#fld-pivot_mds_options.refineiterations">refineIterations</a> : int
  }
  type <a href="#type-cola_options">cola_options</a> = {
    <a href="#fld-cola_options.edgelengthpt">edgeLengthPt</a> : real,
    <a href="#fld-cola_options.constraints">constraints</a> : constraint list,
    <a href="#fld-cola_options.preventoverlap">preventOverlap</a> : bool,
    <a href="#fld-cola_options.nodepaddingpt">nodePaddingPt</a> : real,
    <a href="#fld-cola_options.clusterpaddingpt">clusterPaddingPt</a> : real,
    <a href="#fld-cola_options.linearsolver">linearSolver</a> : linear_solver
  }
  type <a href="#type-spectral_options">spectral_options</a> = {
    <a href="#fld-spectral_options.normalized">normalized</a> : bool,
    <a href="#fld-spectral_options.scalept">scalePt</a> : real,
    <a href="#fld-spectral_options.eigentol">eigenTol</a> : real,
    <a href="#fld-spectral_options.eigenmaxiter">eigenMaxIter</a> : int
  }
  type <a href="#type-fr_options">fr_options</a> = {
    <a href="#fld-fr_options.ideallengthpt">idealLengthPt</a> : real,
    <a href="#fld-fr_options.initialtemppt">initialTempPt</a> : real,
    <a href="#fld-fr_options.coolingrate">coolingRate</a> : real,
    <a href="#fld-fr_options.barneshut">barnesHut</a> : bool,
    <a href="#fld-fr_options.theta">theta</a> : real,
    <a href="#fld-fr_options.gravity">gravity</a> : real
  }
  type <a href="#type-sfdp_options">sfdp_options</a> = {
    <a href="#fld-sfdp_options.ideallengthpt">idealLengthPt</a> : real,
    <a href="#fld-sfdp_options.coarsentargetnodes">coarsenTargetNodes</a> : int,
    <a href="#fld-sfdp_options.coarsenmaxlevels">coarsenMaxLevels</a> : int,
    <a href="#fld-sfdp_options.barneshuttheta">barnesHutTheta</a> : real,
    <a href="#fld-sfdp_options.repulsionexponent">repulsionExponent</a> : real,
    <a href="#fld-sfdp_options.adaptivestep">adaptiveStep</a> : real,
    <a href="#fld-sfdp_options.stepfactor">stepFactor</a> : real
  }
  type <a href="#type-fmmm_options">fmmm_options</a> = {
    <a href="#fld-fmmm_options.ideallengthpt">idealLengthPt</a> : real,
    <a href="#fld-fmmm_options.coarsentargetnodes">coarsenTargetNodes</a> : int,
    <a href="#fld-fmmm_options.coarsenmaxlevels">coarsenMaxLevels</a> : int,
    <a href="#fld-fmmm_options.barneshuttheta">barnesHutTheta</a> : real,
    <a href="#fld-fmmm_options.usequadrupole">useQuadrupole</a> : bool,
    <a href="#fld-fmmm_options.springstrength">springStrength</a> : real,
    <a href="#fld-fmmm_options.repulsionstrength">repulsionStrength</a> : real
  }
  type <a href="#type-force_atlas2_options">force_atlas2_options</a> = {
    <a href="#fld-force_atlas2_options.scalingratio">scalingRatio</a> : real,
    <a href="#fld-force_atlas2_options.gravity">gravity</a> : real,
    <a href="#fld-force_atlas2_options.stronggravity">strongGravity</a> : bool,
    <a href="#fld-force_atlas2_options.linlog">linLog</a> : bool,
    <a href="#fld-force_atlas2_options.dissuadehubs">dissuadeHubs</a> : bool,
    <a href="#fld-force_atlas2_options.edgeweightinfluence">edgeWeightInfluence</a> : real,
    <a href="#fld-force_atlas2_options.preventoverlap">preventOverlap</a> : bool,
    <a href="#fld-force_atlas2_options.nodepaddingpt">nodePaddingPt</a> : real,
    <a href="#fld-force_atlas2_options.barneshut">barnesHut</a> : bool,
    <a href="#fld-force_atlas2_options.barneshuttheta">barnesHutTheta</a> : real,
    <a href="#fld-force_atlas2_options.jittertolerance">jitterTolerance</a> : real,
    <a href="#fld-force_atlas2_options.speedratio">speedRatio</a> : real
  }
  type <a href="#type-openord_options">openord_options</a> = {
    <a href="#fld-openord_options.ideallengthpt">idealLengthPt</a> : real,
    <a href="#fld-openord_options.edgecut">edgeCut</a> : real,
    <a href="#fld-openord_options.liquidfrac">liquidFrac</a> : real,
    <a href="#fld-openord_options.expansionfrac">expansionFrac</a> : real,
    <a href="#fld-openord_options.cooldownfrac">cooldownFrac</a> : real,
    <a href="#fld-openord_options.crunchfrac">crunchFrac</a> : real,
    <a href="#fld-openord_options.simmerfrac">simmerFrac</a> : real
  }
  type <a href="#type-cluster_organic_options">cluster_organic_options</a> = {
    <a href="#fld-cluster_organic_options.ideallengthpt">idealLengthPt</a> : real,
    <a href="#fld-cluster_organic_options.intraclusterscale">intraClusterScale</a> : real,
    <a href="#fld-cluster_organic_options.interclusterscale">interClusterScale</a> : real,
    <a href="#fld-cluster_organic_options.clustergravity">clusterGravity</a> : real,
    <a href="#fld-cluster_organic_options.clusterrepulsion">clusterRepulsion</a> : real,
    <a href="#fld-cluster_organic_options.clusterpaddingpt">clusterPaddingPt</a> : real,
    <a href="#fld-cluster_organic_options.barneshut">barnesHut</a> : bool,
    <a href="#fld-cluster_organic_options.barneshuttheta">barnesHutTheta</a> : real
  }
  type <a href="#type-options">options</a> = {
    <a href="#fld-options.algorithm">algorithm</a> : algorithm,
    <a href="#fld-options.maxiterations">maxIterations</a> : int,
    <a href="#fld-options.tol">tol</a> : real,
    <a href="#fld-options.seed">seed</a> : Word64.word,
    <a href="#fld-options.edgeweight">edgeWeight</a> : Graph.edge_id -&gt; real option,
    <a href="#fld-options.defaultnodesize">defaultNodeSize</a> : Geom2d.size,
    <a href="#fld-options.defaultnodeshape">defaultNodeShape</a> : GraphShape.t,
    <a href="#fld-options.nodesize">nodeSize</a> : Graph.node_id -&gt; Geom2d.size,
    <a href="#fld-options.nodeshape">nodeShape</a> : Graph.node_id -&gt; GraphShape.t,
    <a href="#fld-options.initialpositions">initialPositions</a> : (Graph.node_id * Geom2d.point) list option,
    <a href="#fld-options.warmstart">warmStart</a> : GraphGeom.layout option,
    <a href="#fld-options.pinned">pinned</a> : Graph.node_id -&gt; bool,
    <a href="#fld-options.pinnedpositions">pinnedPositions</a> : (Graph.node_id * Geom2d.point) list,
    <a href="#fld-options.hierarchy">hierarchy</a> : GraphHierarchy.t option,
    <a href="#fld-options.limits">limits</a> : GraphVizLimits.limits,
    <a href="#fld-options.stress">stress</a> : stress_options,
    <a href="#fld-options.pivotmds">pivotMds</a> : pivot_mds_options,
    <a href="#fld-options.cola">cola</a> : cola_options,
    <a href="#fld-options.spectral">spectral</a> : spectral_options,
    <a href="#fld-options.fr">fr</a> : fr_options,
    <a href="#fld-options.sfdp">sfdp</a> : sfdp_options,
    <a href="#fld-options.fmmm">fmmm</a> : fmmm_options,
    <a href="#fld-options.forceatlas2">forceAtlas2</a> : force_atlas2_options,
    <a href="#fld-options.openord">openOrd</a> : openord_options,
    <a href="#fld-options.clusterorganic">clusterOrganic</a> : cluster_organic_options
  }
  type <a href="#type-state">state</a>
  type <a href="#type-result">result</a> = {
    <a href="#fld-result.layout">layout</a> : GraphGeom.layout,
    <a href="#fld-result.iterations">iterations</a> : int,
    <a href="#fld-result.energy">energy</a> : real,
    <a href="#fld-result.converged">converged</a> : bool,
    <a href="#fld-result.openordstage">openOrdStage</a> : openord_stage option
  }
  val <a href="#val-defaultstress">defaultStress</a> : stress_options
  val <a href="#val-defaultpivotmds">defaultPivotMds</a> : pivot_mds_options
  val <a href="#val-defaultcola">defaultCola</a> : cola_options
  val <a href="#val-defaultspectral">defaultSpectral</a> : spectral_options
  val <a href="#val-defaultfr">defaultFr</a> : fr_options
  val <a href="#val-defaultsfdp">defaultSfdp</a> : sfdp_options
  val <a href="#val-defaultfmmm">defaultFmmm</a> : fmmm_options
  val <a href="#val-defaultforceatlas2">defaultForceAtlas2</a> : force_atlas2_options
  val <a href="#val-defaultopenord">defaultOpenOrd</a> : openord_options
  val <a href="#val-defaultclusterorganic">defaultClusterOrganic</a> : cluster_organic_options
  val <a href="#val-defaultoptions">defaultOptions</a> : options
  val <a href="#val-withalgorithm">withAlgorithm</a> : algorithm -&gt; options -&gt; options
  val <a href="#val-init">init</a> : options -&gt; ('n, 'e) Graph.t -&gt; state
  val <a href="#val-step">step</a> : state -&gt; state
  val <a href="#val-stepn">stepN</a> : state * int -&gt; state
  val <a href="#val-energy">energy</a> : state -&gt; real
  val <a href="#val-converged">converged</a> : state -&gt; bool
  val <a href="#val-iteration">iteration</a> : state -&gt; int
  val <a href="#val-positions">positions</a> : state -&gt; (Graph.node_id * Geom2d.point) vector
  val <a href="#val-snapshot">snapshot</a> : state -&gt; GraphGeom.layout
  val <a href="#val-resultofstate">resultOfState</a> : state -&gt; result
  val <a href="#val-layout">layout</a> : options -&gt; ('n, 'e) Graph.t -&gt; GraphGeom.layout
  val <a href="#val-layoutwithresult">layoutWithResult</a> : options -&gt; ('n, 'e) Graph.t -&gt; result
end
</pre>

## Types and algorithms

### <a name="type-algorithm"></a>`algorithm`

```sml
datatype algorithm =
    KamadaKawai
  | StressMajorization
  | PivotMds
  | IpsepCola
  | SpectralHall
  | FruchtermanReingold
  | YifanHuSfdp
  | Fmmm
  | ForceAtlas2
  | OpenOrd
  | ClusterOrganic
```

Force-directed, stress, spectral, and multilevel layout algorithms.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-kamadakawai"></a>`KamadaKawai` |  | Neato-style Kamada-Kawai spring model via damped 2x2 Newton sweeps. |
| <a name="con-stressmajorization"></a>`StressMajorization` |  | Gansner-Koren-North stress majorization via `SparseKrylov`/`SparseChol`. |
| <a name="con-pivotmds"></a>`PivotMds` |  | Brandes-Pich landmark PivotMDS spectral distance projection. |
| <a name="con-ipsepcola"></a>`IpsepCola` |  | IPSep-CoLa stress majorization with VPSC separation constraints. |
| <a name="con-spectralhall"></a>`SpectralHall` |  | Hall spectral layout via smallest Laplacian eigenvectors. |
| <a name="con-fruchtermanreingold"></a>`FruchtermanReingold` |  | Classic Fruchterman-Reingold force layout (exact or Barnes-Hut). |
| <a name="con-yifanhusfdp"></a>`YifanHuSfdp` |  | Yifan Hu / sfdp multilevel layout with Barnes-Hut and adaptive cooling. |
| <a name="con-fmmm"></a>`Fmmm` |  | OGDF Fast Multipole Multilevel Method with quadrupole expansion. |
| <a name="con-forceatlas2"></a>`ForceAtlas2` |  | Gephi ForceAtlas2 with LinLog, hub dissuasion, and adaptive swing speed. |
| <a name="con-openord"></a>`OpenOrd` |  | Five-stage simulated annealing layout with edge cutting. |
| <a name="con-clusterorganic"></a>`ClusterOrganic` |  | Cluster-aware organic layout respecting GraphHierarchy nesting. |

### <a name="type-linear_solver"></a>`linear_solver`

```sml
datatype linear_solver =
    SolveCg
  | SolveSparseSym
```

Sparse linear solver backend for stress majorization.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-solvecg"></a>`SolveCg` |  | Jacobi-preconditioned Conjugate Gradient (`SparseKrylov.cg`). |
| <a name="con-solvesparsesym"></a>`SolveSparseSym` |  | Direct AMD + sparse Cholesky factorization (`SparseChol.solve`). |

### <a name="type-constraint"></a>`constraint`

```sml
datatype constraint =
    SepX of {left : Graph.node_id, right : Graph.node_id, gap : real}
  | SepY of {top : Graph.node_id, bottom : Graph.node_id, gap : real}
  | AlignX of Graph.node_id list
  | AlignY of Graph.node_id list
```

Declarative placement constraint for IPSep-CoLa ([`IpsepCola`](#con-ipsepcola)).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-sepx"></a>`SepX` | `{left : Graph.node_id, right : Graph.node_id, gap : real}` | Enforce `x_left + gap <= x_right`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-sepx.left"></a>`left` | `Graph.node_id` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-sepx.right"></a>`right` | `Graph.node_id` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-sepx.gap"></a>`gap` | `real` |  |
| <a name="con-sepy"></a>`SepY` | `{top : Graph.node_id, bottom : Graph.node_id, gap : real}` | Enforce `y_top + gap <= y_bottom`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-sepy.top"></a>`top` | `Graph.node_id` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-sepy.bottom"></a>`bottom` | `Graph.node_id` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-sepy.gap"></a>`gap` | `real` |  |
| <a name="con-alignx"></a>`AlignX` | `Graph.node_id list` | Align listed nodes on one vertical line. |
| <a name="con-aligny"></a>`AlignY` | `Graph.node_id list` | Align listed nodes on one horizontal line. |

### <a name="type-openord_stage"></a>`openord_stage`

```sml
datatype openord_stage =
    StageLiquid
  | StageExpansion
  | StageCooldown
  | StageCrunch
  | StageSimmer
  | StageDone
```

Simulated-annealing phase in OpenOrd ([`OpenOrd`](#con-openord)).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-stageliquid"></a>`StageLiquid` |  | High-temperature initial expansion phase. |
| <a name="con-stageexpansion"></a>`StageExpansion` |  | Cluster separation phase with edge cutting. |
| <a name="con-stagecooldown"></a>`StageCooldown` |  | Rapid cooling phase with edge cutting. |
| <a name="con-stagecrunch"></a>`StageCrunch` |  | Cluster compaction phase with relaxed edge cutting. |
| <a name="con-stagesimmer"></a>`StageSimmer` |  | Final low-temperature local refinement phase. |
| <a name="con-stagedone"></a>`StageDone` |  | Annealing schedule completed. |

### <a name="type-stress_options"></a>`stress_options`

```sml
type stress_options = {
  edgeLengthPt : real,
  weightAlpha : real,
  linearSolver : linear_solver,
  solverTol : real,
  disconnectedGapPt : real
}
```

Configuration for Kamada-Kawai and Stress Majorization ([`KamadaKawai`](#con-kamadakawai), [`StressMajorization`](#con-stressmajorization)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-stress_options.edgelengthpt"></a>`edgeLengthPt` | `real` |  |
| <a name="fld-stress_options.weightalpha"></a>`weightAlpha` | `real` |  |
| <a name="fld-stress_options.linearsolver"></a>`linearSolver` | `linear_solver` |  |
| <a name="fld-stress_options.solvertol"></a>`solverTol` | `real` |  |
| <a name="fld-stress_options.disconnectedgappt"></a>`disconnectedGapPt` | `real` |  |

### <a name="type-pivot_mds_options"></a>`pivot_mds_options`

```sml
type pivot_mds_options = {
  pivots : int,
  edgeLengthPt : real,
  refineIterations : int
}
```

Configuration for Brandes-Pich PivotMDS ([`PivotMds`](#con-pivotmds)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pivot_mds_options.pivots"></a>`pivots` | `int` |  |
| <a name="fld-pivot_mds_options.edgelengthpt"></a>`edgeLengthPt` | `real` |  |
| <a name="fld-pivot_mds_options.refineiterations"></a>`refineIterations` | `int` |  |

### <a name="type-cola_options"></a>`cola_options`

```sml
type cola_options = {
  edgeLengthPt : real,
  constraints : constraint list,
  preventOverlap : bool,
  nodePaddingPt : real,
  clusterPaddingPt : real,
  linearSolver : linear_solver
}
```

Configuration for IPSep-CoLa constrained stress majorization ([`IpsepCola`](#con-ipsepcola)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cola_options.edgelengthpt"></a>`edgeLengthPt` | `real` |  |
| <a name="fld-cola_options.constraints"></a>`constraints` | `constraint list` |  |
| <a name="fld-cola_options.preventoverlap"></a>`preventOverlap` | `bool` |  |
| <a name="fld-cola_options.nodepaddingpt"></a>`nodePaddingPt` | `real` |  |
| <a name="fld-cola_options.clusterpaddingpt"></a>`clusterPaddingPt` | `real` |  |
| <a name="fld-cola_options.linearsolver"></a>`linearSolver` | `linear_solver` |  |

### <a name="type-spectral_options"></a>`spectral_options`

```sml
type spectral_options = {
  normalized : bool,
  scalePt : real,
  eigenTol : real,
  eigenMaxIter : int
}
```

Configuration for Hall spectral layout ([`SpectralHall`](#con-spectralhall)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-spectral_options.normalized"></a>`normalized` | `bool` |  |
| <a name="fld-spectral_options.scalept"></a>`scalePt` | `real` |  |
| <a name="fld-spectral_options.eigentol"></a>`eigenTol` | `real` |  |
| <a name="fld-spectral_options.eigenmaxiter"></a>`eigenMaxIter` | `int` |  |

### <a name="type-fr_options"></a>`fr_options`

```sml
type fr_options = {
  idealLengthPt : real,
  initialTempPt : real,
  coolingRate : real,
  barnesHut : bool,
  theta : real,
  gravity : real
}
```

Configuration for Fruchterman-Reingold ([`FruchtermanReingold`](#con-fruchtermanreingold)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fr_options.ideallengthpt"></a>`idealLengthPt` | `real` |  |
| <a name="fld-fr_options.initialtemppt"></a>`initialTempPt` | `real` |  |
| <a name="fld-fr_options.coolingrate"></a>`coolingRate` | `real` |  |
| <a name="fld-fr_options.barneshut"></a>`barnesHut` | `bool` |  |
| <a name="fld-fr_options.theta"></a>`theta` | `real` |  |
| <a name="fld-fr_options.gravity"></a>`gravity` | `real` |  |

### <a name="type-sfdp_options"></a>`sfdp_options`

```sml
type sfdp_options = {
  idealLengthPt : real,
  coarsenTargetNodes : int,
  coarsenMaxLevels : int,
  barnesHutTheta : real,
  repulsionExponent : real,
  adaptiveStep : real,
  stepFactor : real
}
```

Configuration for Yifan Hu / sfdp multilevel layout ([`YifanHuSfdp`](#con-yifanhusfdp)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sfdp_options.ideallengthpt"></a>`idealLengthPt` | `real` |  |
| <a name="fld-sfdp_options.coarsentargetnodes"></a>`coarsenTargetNodes` | `int` |  |
| <a name="fld-sfdp_options.coarsenmaxlevels"></a>`coarsenMaxLevels` | `int` |  |
| <a name="fld-sfdp_options.barneshuttheta"></a>`barnesHutTheta` | `real` |  |
| <a name="fld-sfdp_options.repulsionexponent"></a>`repulsionExponent` | `real` |  |
| <a name="fld-sfdp_options.adaptivestep"></a>`adaptiveStep` | `real` |  |
| <a name="fld-sfdp_options.stepfactor"></a>`stepFactor` | `real` |  |

### <a name="type-fmmm_options"></a>`fmmm_options`

```sml
type fmmm_options = {
  idealLengthPt : real,
  coarsenTargetNodes : int,
  coarsenMaxLevels : int,
  barnesHutTheta : real,
  useQuadrupole : bool,
  springStrength : real,
  repulsionStrength : real
}
```

Configuration for OGDF Fast Multipole Multilevel Method ([`Fmmm`](#con-fmmm)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fmmm_options.ideallengthpt"></a>`idealLengthPt` | `real` |  |
| <a name="fld-fmmm_options.coarsentargetnodes"></a>`coarsenTargetNodes` | `int` |  |
| <a name="fld-fmmm_options.coarsenmaxlevels"></a>`coarsenMaxLevels` | `int` |  |
| <a name="fld-fmmm_options.barneshuttheta"></a>`barnesHutTheta` | `real` |  |
| <a name="fld-fmmm_options.usequadrupole"></a>`useQuadrupole` | `bool` |  |
| <a name="fld-fmmm_options.springstrength"></a>`springStrength` | `real` |  |
| <a name="fld-fmmm_options.repulsionstrength"></a>`repulsionStrength` | `real` |  |

### <a name="type-force_atlas2_options"></a>`force_atlas2_options`

```sml
type force_atlas2_options = {
  scalingRatio : real,
  gravity : real,
  strongGravity : bool,
  linLog : bool,
  dissuadeHubs : bool,
  edgeWeightInfluence : real,
  preventOverlap : bool,
  nodePaddingPt : real,
  barnesHut : bool,
  barnesHutTheta : real,
  jitterTolerance : real,
  speedRatio : real
}
```

Configuration for Gephi ForceAtlas2 ([`ForceAtlas2`](#con-forceatlas2)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-force_atlas2_options.scalingratio"></a>`scalingRatio` | `real` |  |
| <a name="fld-force_atlas2_options.gravity"></a>`gravity` | `real` |  |
| <a name="fld-force_atlas2_options.stronggravity"></a>`strongGravity` | `bool` |  |
| <a name="fld-force_atlas2_options.linlog"></a>`linLog` | `bool` |  |
| <a name="fld-force_atlas2_options.dissuadehubs"></a>`dissuadeHubs` | `bool` |  |
| <a name="fld-force_atlas2_options.edgeweightinfluence"></a>`edgeWeightInfluence` | `real` |  |
| <a name="fld-force_atlas2_options.preventoverlap"></a>`preventOverlap` | `bool` |  |
| <a name="fld-force_atlas2_options.nodepaddingpt"></a>`nodePaddingPt` | `real` |  |
| <a name="fld-force_atlas2_options.barneshut"></a>`barnesHut` | `bool` |  |
| <a name="fld-force_atlas2_options.barneshuttheta"></a>`barnesHutTheta` | `real` |  |
| <a name="fld-force_atlas2_options.jittertolerance"></a>`jitterTolerance` | `real` |  |
| <a name="fld-force_atlas2_options.speedratio"></a>`speedRatio` | `real` |  |

### <a name="type-openord_options"></a>`openord_options`

```sml
type openord_options = {
  idealLengthPt : real,
  edgeCut : real,
  liquidFrac : real,
  expansionFrac : real,
  cooldownFrac : real,
  crunchFrac : real,
  simmerFrac : real
}
```

Configuration for OpenOrd simulated annealing ([`OpenOrd`](#con-openord)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-openord_options.ideallengthpt"></a>`idealLengthPt` | `real` |  |
| <a name="fld-openord_options.edgecut"></a>`edgeCut` | `real` |  |
| <a name="fld-openord_options.liquidfrac"></a>`liquidFrac` | `real` |  |
| <a name="fld-openord_options.expansionfrac"></a>`expansionFrac` | `real` |  |
| <a name="fld-openord_options.cooldownfrac"></a>`cooldownFrac` | `real` |  |
| <a name="fld-openord_options.crunchfrac"></a>`crunchFrac` | `real` |  |
| <a name="fld-openord_options.simmerfrac"></a>`simmerFrac` | `real` |  |

### <a name="type-cluster_organic_options"></a>`cluster_organic_options`

```sml
type cluster_organic_options = {
  idealLengthPt : real,
  intraClusterScale : real,
  interClusterScale : real,
  clusterGravity : real,
  clusterRepulsion : real,
  clusterPaddingPt : real,
  barnesHut : bool,
  barnesHutTheta : real
}
```

Configuration for cluster-aware organic layout ([`ClusterOrganic`](#con-clusterorganic)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cluster_organic_options.ideallengthpt"></a>`idealLengthPt` | `real` |  |
| <a name="fld-cluster_organic_options.intraclusterscale"></a>`intraClusterScale` | `real` |  |
| <a name="fld-cluster_organic_options.interclusterscale"></a>`interClusterScale` | `real` |  |
| <a name="fld-cluster_organic_options.clustergravity"></a>`clusterGravity` | `real` |  |
| <a name="fld-cluster_organic_options.clusterrepulsion"></a>`clusterRepulsion` | `real` |  |
| <a name="fld-cluster_organic_options.clusterpaddingpt"></a>`clusterPaddingPt` | `real` |  |
| <a name="fld-cluster_organic_options.barneshut"></a>`barnesHut` | `bool` |  |
| <a name="fld-cluster_organic_options.barneshuttheta"></a>`barnesHutTheta` | `real` |  |

### <a name="type-options"></a>`options`

```sml
type options = {
  algorithm : algorithm,
  maxIterations : int,
  tol : real,
  seed : Word64.word,
  edgeWeight : Graph.edge_id -> real option,
  defaultNodeSize : Geom2d.size,
  defaultNodeShape : GraphShape.t,
  nodeSize : Graph.node_id -> Geom2d.size,
  nodeShape : Graph.node_id -> GraphShape.t,
  initialPositions : (Graph.node_id * Geom2d.point) list option,
  warmStart : GraphGeom.layout option,
  pinned : Graph.node_id -> bool,
  pinnedPositions : (Graph.node_id * Geom2d.point) list,
  hierarchy : GraphHierarchy.t option,
  limits : GraphVizLimits.limits,
  stress : stress_options,
  pivotMds : pivot_mds_options,
  cola : cola_options,
  spectral : spectral_options,
  fr : fr_options,
  sfdp : sfdp_options,
  fmmm : fmmm_options,
  forceAtlas2 : force_atlas2_options,
  openOrd : openord_options,
  clusterOrganic : cluster_organic_options
}
```

Complete configuration record for force-directed, stress, and multilevel layout.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-options.algorithm"></a>`algorithm` | `algorithm` |  |
| <a name="fld-options.maxiterations"></a>`maxIterations` | `int` |  |
| <a name="fld-options.tol"></a>`tol` | `real` |  |
| <a name="fld-options.seed"></a>`seed` | `Word64.word` |  |
| <a name="fld-options.edgeweight"></a>`edgeWeight` | `Graph.edge_id -> real option` |  |
| <a name="fld-options.defaultnodesize"></a>`defaultNodeSize` | `Geom2d.size` |  |
| <a name="fld-options.defaultnodeshape"></a>`defaultNodeShape` | `GraphShape.t` |  |
| <a name="fld-options.nodesize"></a>`nodeSize` | `Graph.node_id -> Geom2d.size` |  |
| <a name="fld-options.nodeshape"></a>`nodeShape` | `Graph.node_id -> GraphShape.t` |  |
| <a name="fld-options.initialpositions"></a>`initialPositions` | `(Graph.node_id * Geom2d.point) list option` |  |
| <a name="fld-options.warmstart"></a>`warmStart` | `GraphGeom.layout option` |  |
| <a name="fld-options.pinned"></a>`pinned` | `Graph.node_id -> bool` |  |
| <a name="fld-options.pinnedpositions"></a>`pinnedPositions` | `(Graph.node_id * Geom2d.point) list` |  |
| <a name="fld-options.hierarchy"></a>`hierarchy` | `GraphHierarchy.t option` |  |
| <a name="fld-options.limits"></a>`limits` | `GraphVizLimits.limits` |  |
| <a name="fld-options.stress"></a>`stress` | `stress_options` |  |
| <a name="fld-options.pivotmds"></a>`pivotMds` | `pivot_mds_options` |  |
| <a name="fld-options.cola"></a>`cola` | `cola_options` |  |
| <a name="fld-options.spectral"></a>`spectral` | `spectral_options` |  |
| <a name="fld-options.fr"></a>`fr` | `fr_options` |  |
| <a name="fld-options.sfdp"></a>`sfdp` | `sfdp_options` |  |
| <a name="fld-options.fmmm"></a>`fmmm` | `fmmm_options` |  |
| <a name="fld-options.forceatlas2"></a>`forceAtlas2` | `force_atlas2_options` |  |
| <a name="fld-options.openord"></a>`openOrd` | `openord_options` |  |
| <a name="fld-options.clusterorganic"></a>`clusterOrganic` | `cluster_organic_options` |  |

### <a name="type-state"></a>`state`

```sml
type state
```

Opaque immutable steppable state for any [`GraphForce`](../str/GraphForce.md) solver.

### <a name="type-result"></a>`result`

```sml
type result = {
  layout : GraphGeom.layout,
  iterations : int,
  energy : real,
  converged : bool,
  openOrdStage : openord_stage option
}
```

Detailed layout result including final geometry, iteration count, and energy.

![Stress Majorization and ForceAtlas2 layouts on a 12-node barbell-ring graph.](../fig/GRAPH_FORCE-type-result.svg)

<details><summary>Code</summary>

```sml
let
  val _ = FontBook.default ()
  val g = Graph.fromEdges Graph.Undirected {
    nodes = List.tabulate (12, fn i => i),
    edges = [
      (0, 1, ()), (1, 2, ()), (2, 3, ()), (3, 4, ()), (4, 5, ()), (5, 0, ()),
      (0, 3, ()), (1, 4, ()), (2, 5, ()),
      (6, 7, ()), (7, 8, ()), (8, 9, ()), (9, 10, ()), (10, 11, ()), (11, 6, ()),
      (6, 9, ()), (7, 10, ()), (8, 11, ()),
      (2, 6, ()), (5, 9, ())
    ]
  }
  val oStress = withAlgorithm StressMajorization defaultOptions
  val oFa2 = withAlgorithm ForceAtlas2 defaultOptions
  val l1 = GraphGeom.fitToBox ({minX = 16.0, minY = 16.0, maxX = 186.0, maxY = 186.0},
    {marginPt = 8.0, preserveAspect = true}) (layout oStress g)
  val l2 = GraphGeom.fitToBox ({minX = 214.0, minY = 16.0, maxX = 384.0, maxY = 186.0},
    {marginPt = 8.0, preserveAspect = true}) (layout oFa2 g)
  fun renderLay (lay : GraphGeom.layout, fillCol, strokeCol) =
    let
      val edgesN = Vector.foldr (fn (eg : GraphGeom.edge_geom, acc) =>
        Draw.Stroke {
          contours = [#segments eg],
          style = {widthPt = 1.2, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0},
          paint = Draw.Solid (Color.fromRgb8 (110, 125, 145))
        } :: acc) [] (#edges lay)
      val nodesN = Vector.foldr (fn (ng : GraphGeom.node_geom, acc) =>
        GraphShape.render {
          shape = GraphShape.Circle,
          box = #box ng,
          fill = SOME (Draw.Solid fillCol),
          stroke = SOME (Draw.Solid strokeCol),
          strokeStyle = {widthPt = 1.2, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0}
        } :: acc) [] (#nodes lay)
    in
      Draw.Group (edgesN @ nodesN)
    end
in
  {
    widthPt = 400.0,
    heightPt = 202.0,
    background = SOME Color.white,
    root = Draw.Group [
      renderLay (l1, Color.fromRgb8 (230, 240, 255), Color.fromRgb8 (40, 80, 145)),
      renderLay (l2, Color.fromRgb8 (255, 238, 224), Color.fromRgb8 (175, 85, 35))
    ]
  }
end
```

</details>

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-result.layout"></a>`layout` | `GraphGeom.layout` |  |
| <a name="fld-result.iterations"></a>`iterations` | `int` |  |
| <a name="fld-result.energy"></a>`energy` | `real` |  |
| <a name="fld-result.converged"></a>`converged` | `bool` |  |
| <a name="fld-result.openordstage"></a>`openOrdStage` | `openord_stage option` |  |

## Defaults

### <a name="val-defaultstress"></a>`defaultStress`

```sml
val defaultStress : stress_options
```

Default stress and Kamada-Kawai options using [`SolveCg`](#con-solvecg) and `edgeLengthPt = 50.0`.

**Example** `Real.== (#edgeLengthPt defaultStress, 50.0) andalso #linearSolver defaultStress = SolveCg`

### <a name="val-defaultpivotmds"></a>`defaultPivotMds`

```sml
val defaultPivotMds : pivot_mds_options
```

Default PivotMDS options using 50 landmarks and `edgeLengthPt = 50.0`.

![Comparison of PivotMds spectral projection and YifanHuSfdp multilevel layout on a 4 x 4 lattice.](../fig/GRAPH_FORCE-val-defaultpivotmds.svg)

<details><summary>Code</summary>

```sml
let
  val book = FontBook.default ()
  val rows = 4
  val cols = 4
  val nodes = List.tabulate (rows * cols, fn i => i)
  val hEdges = List.concat (List.tabulate (rows, fn r =>
    List.tabulate (cols - 1, fn c => (r * cols + c, r * cols + c + 1, ()))))
  val vEdges = List.concat (List.tabulate (rows - 1, fn r =>
    List.tabulate (cols, fn c => (r * cols + c, (r + 1) * cols + c, ()))))
  val g = Graph.fromEdges Graph.Undirected {nodes = nodes, edges = hEdges @ vEdges}
  val lMds = layout (withAlgorithm PivotMds defaultOptions) g
  val lSfdp = layout (withAlgorithm YifanHuSfdp defaultOptions) g
  fun drawOne (px, title, lay0 : GraphGeom.layout, fillCol, strokeCol) =
    let
      val lay = GraphGeom.fitToBox ({minX = px, minY = 26.0, maxX = px + 184.0, maxY = 178.0}, {marginPt = 8.0, preserveAspect = true}) lay0
      val sty = {widthPt = 1.1, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0}
      val es = Vector.foldr (fn (eg : GraphGeom.edge_geom, acc) =>
        Draw.Stroke {contours = [#segments eg], style = sty, paint = Draw.Solid (Color.fromRgb8 (115, 130, 150))} :: acc) [] (#edges lay)
      val ns = Vector.foldr (fn (ng : GraphGeom.node_geom, acc) =>
        GraphShape.render {
          shape = GraphShape.Circle, box = #box ng,
          fill = SOME (Draw.Solid fillCol), stroke = SOME (Draw.Solid strokeCol), strokeStyle = sty
        } :: acc) [] (#nodes lay)
      val p = FontLayout.layoutParagraph {
        book = book, typeface = FontBook.latinModernPair, sizePt = 8.8, maxWidthPt = NONE,
        lineHeightFactor = 1.1, baseDir = FontBidi.DirLtr,
        wrap = FontLayout.NoWrap, align = FontLayout.AlignCenter, tabularNums = true
      } title
      val lbl = Draw.Paragraph {origin = Geom2d.pt (px + 92.0 - 0.5 * #widthPt p, 6.0), paragraph = p, paint = Draw.Solid Color.black}
    in
      Draw.Group (lbl :: (es @ ns))
    end
in
  {
    widthPt = 398.0,
    heightPt = 188.0,
    background = SOME Color.white,
    root = Draw.Group [
      drawOne (10.0, "PivotMDS (4x4 Mesh)", lMds, Color.fromRgb8 (230, 240, 255), Color.fromRgb8 (40, 80, 145)),
      drawOne (204.0, "Yifan Hu / sfdp Multilevel", lSfdp, Color.fromRgb8 (232, 248, 238), Color.fromRgb8 (40, 125, 75))
    ]
  }
end
```

</details>

**Example** `#pivots defaultPivotMds = 50 andalso #refineIterations defaultPivotMds = 0`

### <a name="val-defaultcola"></a>`defaultCola`

```sml
val defaultCola : cola_options
```

Default IPSep-CoLa options with overlap prevention enabled and `edgeLengthPt = 50.0`.

![IpsepCola constrained stress layout enforcing AlignY tiers and SepY/SepX separation constraints.](../fig/GRAPH_FORCE-val-defaultcola.svg)

<details><summary>Code</summary>

```sml
let
  val book = FontBook.default ()
  val g = Graph.fromEdges Graph.Directed {
    nodes = [0, 1, 2, 3, 4, 5],
    edges = [(0, 1, ()), (0, 2, ()), (1, 3, ()), (2, 3, ()), (1, 4, ()), (2, 5, ()), (4, 5, ())]
  }
  val cOpts : cola_options = {
    edgeLengthPt = 42.0,
    constraints = [
      AlignY [1, 2],
      AlignY [4, 5],
      SepY {top = 0, bottom = 1, gap = 36.0},
      SepY {top = 1, bottom = 4, gap = 36.0},
      SepX {left = 1, right = 2, gap = 42.0}
    ],
    preventOverlap = true,
    nodePaddingPt = 8.0,
    clusterPaddingPt = 10.0,
    linearSolver = SolveCg
  }
  val opts : options = {
    algorithm = IpsepCola,
    maxIterations = #maxIterations defaultOptions,
    tol = #tol defaultOptions,
    seed = #seed defaultOptions,
    edgeWeight = #edgeWeight defaultOptions,
    defaultNodeSize = #defaultNodeSize defaultOptions,
    defaultNodeShape = GraphShape.RoundedBox,
    nodeSize = #nodeSize defaultOptions,
    nodeShape = fn _ => GraphShape.RoundedBox,
    initialPositions = NONE,
    warmStart = NONE,
    pinned = fn _ => false,
    pinnedPositions = [],
    hierarchy = NONE,
    limits = GraphVizLimits.defaultLimits,
    stress = defaultStress,
    pivotMds = defaultPivotMds,
    cola = cOpts,
    spectral = defaultSpectral,
    fr = defaultFr,
    sfdp = defaultSfdp,
    fmmm = defaultFmmm,
    forceAtlas2 = defaultForceAtlas2,
    openOrd = defaultOpenOrd,
    clusterOrganic = defaultClusterOrganic
  }
  val lay0 = layout opts g
  val lay = GraphGeom.fitToBox ({minX = 24.0, minY = 26.0, maxX = 336.0, maxY = 176.0}, {marginPt = 8.0, preserveAspect = true}) lay0
  val sty = {widthPt = 1.2, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0}
  val es = Vector.foldr (fn (eg : GraphGeom.edge_geom, acc) =>
    Draw.Stroke {contours = [#segments eg], style = sty, paint = Draw.Solid (Color.fromRgb8 (85, 105, 135))} :: acc) [] (#edges lay)
  val ns = Vector.foldr (fn (ng : GraphGeom.node_geom, acc) =>
    GraphShape.render {
      shape = #shape ng, box = #box ng,
      fill = SOME (Draw.Solid (Color.fromRgb8 (242, 236, 254))),
      stroke = SOME (Draw.Solid (Color.fromRgb8 (95, 55, 155))),
      strokeStyle = sty
    } :: acc) [] (#nodes lay)
  val p = FontLayout.layoutParagraph {
    book = book, typeface = FontBook.latinModernPair, sizePt = 9.0, maxWidthPt = NONE,
    lineHeightFactor = 1.1, baseDir = FontBidi.DirLtr,
    wrap = FontLayout.NoWrap, align = FontLayout.AlignCenter, tabularNums = true
  } "IPSep-CoLa Constrained Layout (AlignY + SepY + SepX)"
  val lbl = Draw.Paragraph {origin = Geom2d.pt (180.0 - 0.5 * #widthPt p, 6.0), paragraph = p, paint = Draw.Solid Color.black}
in
  {
    widthPt = 360.0,
    heightPt = 186.0,
    background = SOME Color.white,
    root = Draw.Group (lbl :: (es @ ns))
  }
end
```

</details>

**Example** `#preventOverlap defaultCola andalso List.null (#constraints defaultCola)`

### <a name="val-defaultspectral"></a>`defaultSpectral`

```sml
val defaultSpectral : spectral_options
```

Default Hall spectral layout options using normalized Laplacian eigenvectors.

**Example** `#normalized defaultSpectral andalso Real.== (#scalePt defaultSpectral, 200.0)`

### <a name="val-defaultfr"></a>`defaultFr`

```sml
val defaultFr : fr_options
```

Default Fruchterman-Reingold options with `idealLengthPt = 45.0` and Barnes-Hut enabled.

**Example** `#barnesHut defaultFr andalso Real.== (#idealLengthPt defaultFr, 45.0)`

### <a name="val-defaultsfdp"></a>`defaultSfdp`

```sml
val defaultSfdp : sfdp_options
```

Default Yifan Hu / sfdp multilevel options with adaptive step cooling.

**Example** `#coarsenTargetNodes defaultSfdp = 20 andalso Real.== (#idealLengthPt defaultSfdp, 45.0)`

### <a name="val-defaultfmmm"></a>`defaultFmmm`

```sml
val defaultFmmm : fmmm_options
```

Default OGDF FMMM options with quadrupole multipole expansion enabled.

**Example** `#useQuadrupole defaultFmmm andalso #coarsenTargetNodes defaultFmmm = 20`

### <a name="val-defaultforceatlas2"></a>`defaultForceAtlas2`

```sml
val defaultForceAtlas2 : force_atlas2_options
```

Default Gephi ForceAtlas2 options with Barnes-Hut and adaptive swing speed.

**Example** `#barnesHut defaultForceAtlas2 andalso not (#linLog defaultForceAtlas2)`

### <a name="val-defaultopenord"></a>`defaultOpenOrd`

```sml
val defaultOpenOrd : openord_options
```

Default 5-stage OpenOrd simulated-annealing options with `edgeCut = 0.8`.

**Example** `Real.== (#edgeCut defaultOpenOrd, 0.8) andalso Real.== (#idealLengthPt defaultOpenOrd, 45.0)`

### <a name="val-defaultclusterorganic"></a>`defaultClusterOrganic`

```sml
val defaultClusterOrganic : cluster_organic_options
```

Default cluster-aware organic options respecting [`GraphHierarchy.t`](../../graph/sig/GRAPH_HIERARCHY.md#type-t).

![ClusterOrganic layout tightening intra-cluster cohesion across three hierarchical communities.](../fig/GRAPH_FORCE-val-defaultclusterorganic.svg)

<details><summary>Code</summary>

```sml
let
  val book = FontBook.default ()
  val g = Graph.fromEdges Graph.Undirected {
    nodes = [0, 1, 2, 3, 4, 5, 6, 7, 8],
    edges = [
      (0, 1, ()), (1, 2, ()), (2, 0, ()),
      (3, 4, ()), (4, 5, ()), (5, 3, ()),
      (6, 7, ()), (7, 8, ()), (8, 6, ()),
      (2, 3, ()), (5, 6, ()), (8, 0, ())
    ]
  }
  val h = GraphHierarchy.fromTree {
    root = 0,
    children = fn 0 => [1, 2, 3] | _ => [],
    nodeCluster = fn u => 1 + (u div 3),
    clusterCount = 4,
    nodeCount = 9
  }
  val opts : options = {
    algorithm = ClusterOrganic,
    maxIterations = #maxIterations defaultOptions,
    tol = #tol defaultOptions,
    seed = 0w7,
    edgeWeight = #edgeWeight defaultOptions,
    defaultNodeSize = {width = 18.0, height = 18.0},
    defaultNodeShape = GraphShape.Circle,
    nodeSize = fn _ => {width = 18.0, height = 18.0},
    nodeShape = fn _ => GraphShape.Circle,
    initialPositions = NONE,
    warmStart = NONE,
    pinned = fn _ => false,
    pinnedPositions = [],
    hierarchy = SOME h,
    limits = GraphVizLimits.defaultLimits,
    stress = defaultStress,
    pivotMds = defaultPivotMds,
    cola = defaultCola,
    spectral = defaultSpectral,
    fr = defaultFr,
    sfdp = defaultSfdp,
    fmmm = defaultFmmm,
    forceAtlas2 = defaultForceAtlas2,
    openOrd = defaultOpenOrd,
    clusterOrganic = defaultClusterOrganic
  }
  val lay0 = layout opts g
  val lay = GraphGeom.fitToBox ({minX = 20.0, minY = 26.0, maxX = 340.0, maxY = 184.0}, {marginPt = 8.0, preserveAspect = true}) lay0
  val pal = #palette VizTheme.publication
  val clusNodes = Vector.foldr (fn (cg : GraphGeom.cluster_geom, acc) =>
    if #cluster cg = 0 then acc
    else
      let val col = Vector.sub (pal, (#cluster cg) mod Vector.length pal)
      in
        Draw.FillAndStroke {
          contours = DrawPath.roundedRect (#box cg, 6.0, 6.0),
          rule = Draw.NonZero,
          fill = Draw.Solid (Color.withAlpha 0.14 col),
          style = {widthPt = 0.9, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [3.0, 2.0], dashOffset = 0.0},
          stroke = Draw.Solid col
        } :: acc
      end) [] (#clusters lay)
  val sty = {widthPt = 1.1, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0}
  val es = Vector.foldr (fn (eg : GraphGeom.edge_geom, acc) =>
    Draw.Stroke {contours = [#segments eg], style = sty, paint = Draw.Solid (Color.fromRgb8 (95, 110, 130))} :: acc) [] (#edges lay)
  val ns = Vector.foldr (fn (ng : GraphGeom.node_geom, acc) =>
    let val col = Vector.sub (pal, (1 + (#node ng div 3)) mod Vector.length pal)
    in
      GraphShape.render {
        shape = GraphShape.Circle, box = #box ng,
        fill = SOME (Draw.Solid col), stroke = SOME (Draw.Solid Color.white), strokeStyle = sty
      } :: acc
    end) [] (#nodes lay)
  val p = FontLayout.layoutParagraph {
    book = book, typeface = FontBook.latinModernPair, sizePt = 9.0, maxWidthPt = NONE,
    lineHeightFactor = 1.1, baseDir = FontBidi.DirLtr,
    wrap = FontLayout.NoWrap, align = FontLayout.AlignCenter, tabularNums = true
  } "Cluster-Aware Organic Layout"
  val lbl = Draw.Paragraph {origin = Geom2d.pt (180.0 - 0.5 * #widthPt p, 6.0), paragraph = p, paint = Draw.Solid Color.black}
in
  {
    widthPt = 360.0,
    heightPt = 194.0,
    background = SOME Color.white,
    root = Draw.Group (lbl :: (clusNodes @ es @ ns))
  }
end
```

</details>

**Example** `#barnesHut defaultClusterOrganic andalso #intraClusterScale defaultClusterOrganic < #interClusterScale defaultClusterOrganic`

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : options
```

Default [`GraphForce`](../str/GraphForce.md) options selecting [`StressMajorization`](#con-stressmajorization) and `maxIterations = 200`.

**Example** `#algorithm defaultOptions = StressMajorization andalso #maxIterations defaultOptions = 200`

### <a name="val-withalgorithm"></a>`withAlgorithm`

```sml
val withAlgorithm : algorithm -> options -> options
```

`withAlgorithm alg opts` returns `opts` with `#algorithm` set to `alg`.

**Example** `#algorithm (withAlgorithm YifanHuSfdp defaultOptions) = YifanHuSfdp`

## Steppable incremental solver API

### <a name="val-init"></a>`init`

```sml
val init : options -> ('n, 'e) Graph.t -> state
```

`init opts g` validates `opts` and `g` and creates the initial solver [`state`](#type-state).

**Raises** [`GraphError.GraphError`](../../graph/sig/GRAPH_ERROR.md#exn-grapherror) on invalid options, negative sizes, infeasible constraints, or exceeded limits.

**Example** `let val g = Graph.fromEdges Graph.Undirected {nodes = [0, 1], edges = [(0, 1, ())]} val st = init defaultOptions g in iteration st = 0 end`

### <a name="val-step"></a>`step`

```sml
val step : state -> state
```

`step st` advances solver state `st` by one deterministic iteration (no-op if converged).

**Example** `let val g = Graph.fromEdges Graph.Undirected {nodes = [0, 1], edges = [(0, 1, ())]} val st = step (init defaultOptions g) in iteration st <= 1 end`

### <a name="val-stepn"></a>`stepN`

```sml
val stepN : state * int -> state
```

`stepN (st, k)` advances solver state `st` by up to `k` iterations, stopping when converged.

**Raises** [`GraphError.GraphError`](../../graph/sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` if `k < 0`.

**Example** `let val g = Graph.fromEdges Graph.Undirected {nodes = [0, 1, 2], edges = [(0, 1, ()), (1, 2, ())]} val st = stepN (init defaultOptions g, 5) in Vector.length (positions st) = 3 end`

### <a name="val-energy"></a>`energy`

```sml
val energy : state -> real
```

`energy st` returns the current non-negative layout energy or stress objective of `st`.

**Example** `let val g = Graph.fromEdges Graph.Undirected {nodes = [0, 1], edges = [(0, 1, ())]} in energy (init defaultOptions g) >= 0.0 end`

### <a name="val-converged"></a>`converged`

```sml
val converged : state -> bool
```

`converged st` returns `true` iff `st` has reached convergence or its iteration budget.

**Example** `converged (init defaultOptions (Graph.empty Graph.Undirected))`

### <a name="val-iteration"></a>`iteration`

```sml
val iteration : state -> int
```

`iteration st` returns the number of steps completed so far by `st`.

**Example** `iteration (init defaultOptions (Graph.empty Graph.Undirected)) = 0`

### <a name="val-positions"></a>`positions`

```sml
val positions : state -> (Graph.node_id * Geom2d.point) vector
```

`positions st` returns the current `(node_id, center)` positions for all vertices in `st`.

**Example** `Vector.length (positions (init defaultOptions (Graph.empty Graph.Undirected))) = 0`

### <a name="val-snapshot"></a>`snapshot`

```sml
val snapshot : state -> GraphGeom.layout
```

`snapshot st` materializes the current solver state `st` as a resolved [`GraphGeom.layout`](../sig/GRAPH_GEOM.md#type-layout).

**Example** `let val g = Graph.fromEdges Graph.Undirected {nodes = [0, 1], edges = [(0, 1, ())]} val lay = snapshot (init defaultOptions g) in Vector.length (#nodes lay) = 2 end`

### <a name="val-resultofstate"></a>`resultOfState`

```sml
val resultOfState : state -> result
```

`resultOfState st` extracts the full [`result`](#type-result) summary for solver state `st`.

**Example** `let val g = Graph.fromEdges Graph.Undirected {nodes = [0, 1], edges = [(0, 1, ())]} val r = resultOfState (init defaultOptions g) in #iterations r = 0 end`

## High-level monolithic layout entry points

### <a name="val-layout"></a>`layout`

```sml
val layout : options -> ('n, 'e) Graph.t -> GraphGeom.layout
```

`layout opts g` runs the configured solver to convergence and returns a resolved [`GraphGeom.layout`](../sig/GRAPH_GEOM.md#type-layout).

**Raises** [`GraphError.GraphError`](../../graph/sig/GRAPH_ERROR.md#exn-grapherror) on invalid options, negative sizes, infeasible constraints, or exceeded limits.

**Example** `let val g = Graph.fromEdges Graph.Undirected {nodes = [0, 1, 2], edges = [(0, 1, ()), (1, 2, ())]} val lay = layout defaultOptions g in Vector.length (#nodes lay) = 3 andalso Vector.length (#edges lay) = 2 end`

### <a name="val-layoutwithresult"></a>`layoutWithResult`

```sml
val layoutWithResult : options -> ('n, 'e) Graph.t -> result
```

`layoutWithResult opts g` runs the configured solver to convergence and returns [`result`](#type-result).

**Raises** [`GraphError.GraphError`](../../graph/sig/GRAPH_ERROR.md#exn-grapherror) on invalid options, negative sizes, infeasible constraints, or exceeded limits.

**Example** `let val g = Graph.fromEdges Graph.Undirected {nodes = [0, 1, 2], edges = [(0, 1, ()), (1, 2, ())]} val r = layoutWithResult defaultOptions g in #iterations r >= 0 andalso Vector.length (#nodes (#layout r)) = 3 end`

---

<sub>Generated by runedoc from lib/graphviz/graph\_force\_sig.sml; do not edit.</sub>
