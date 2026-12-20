# structure GraphForce

[Graph Visualization](../README.md) &rsaquo; Graphics &rsaquo; [Structures](../structures.md) &rsaquo; **GraphForce**

|  |  |
| --- | --- |
| Signature | [`GRAPH_FORCE`](../sig/GRAPH_FORCE.md) |
| Status | required |
| Members | 40 |
| Tests | not listed |
| Source | [lib/graphviz/graph\_force.sml](../../../../lib/graphviz/graph_force.sml) |

## Synopsis

```sml
structure GraphForce :> GRAPH_FORCE
```

Force-directed, stress majorization, spectral, constrained, and multilevel
2D graph layout engines with steppable incremental state, warm-starting,
and pinned nodes.

## Members

What each means is on [`GRAPH_FORCE`](../sig/GRAPH_FORCE.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`algorithm`](../sig/GRAPH_FORCE.md#type-algorithm) | `KamadaKawai` &#124; `StressMajorization` &#124; `PivotMds` &#124; `IpsepCola` &#124; `SpectralHall` &#124; `FruchtermanReingold` &#124; `YifanHuSfdp` &#124; `Fmmm` &#124; `ForceAtlas2` &#124; `OpenOrd` &#124; `ClusterOrganic` |
| type | [`cluster_organic_options`](../sig/GRAPH_FORCE.md#type-cluster_organic_options) | `{barnesHut : bool, barnesHutTheta : real, clusterGravity : real, clusterPaddingPt : real, clusterRepulsion : real, idealLengthPt : real, interClusterScale : real, intraClusterScale : real}` |
| type | [`cola_options`](../sig/GRAPH_FORCE.md#type-cola_options) | `{clusterPaddingPt : real, constraints : constraint list, edgeLengthPt : real, linearSolver : linear_solver, nodePaddingPt : real, preventOverlap : bool}` |
| datatype | [`constraint`](../sig/GRAPH_FORCE.md#type-constraint) | `SepX` &#124; `SepY` &#124; `AlignX` &#124; `AlignY` |
| type | [`fmmm_options`](../sig/GRAPH_FORCE.md#type-fmmm_options) | `{barnesHutTheta : real, coarsenMaxLevels : int, coarsenTargetNodes : int, idealLengthPt : real, repulsionStrength : real, springStrength : real, useQuadrupole : bool}` |
| type | [`force_atlas2_options`](../sig/GRAPH_FORCE.md#type-force_atlas2_options) | `{barnesHut : bool, barnesHutTheta : real, dissuadeHubs : bool, edgeWeightInfluence : real, gravity : real, jitterTolerance : real, linLog : bool, nodePaddingPt : real, preventOverlap : bool, scalingRatio : real, speedRatio : real, strongGravity : bool}` |
| type | [`fr_options`](../sig/GRAPH_FORCE.md#type-fr_options) | `{barnesHut : bool, coolingRate : real, gravity : real, idealLengthPt : real, initialTempPt : real, theta : real}` |
| datatype | [`linear_solver`](../sig/GRAPH_FORCE.md#type-linear_solver) | `SolveCg` &#124; `SolveSparseSym` |
| type | [`openord_options`](../sig/GRAPH_FORCE.md#type-openord_options) | `{cooldownFrac : real, crunchFrac : real, edgeCut : real, expansionFrac : real, idealLengthPt : real, liquidFrac : real, simmerFrac : real}` |
| datatype | [`openord_stage`](../sig/GRAPH_FORCE.md#type-openord_stage) | `StageLiquid` &#124; `StageExpansion` &#124; `StageCooldown` &#124; `StageCrunch` &#124; `StageSimmer` &#124; `StageDone` |
| type | [`options`](../sig/GRAPH_FORCE.md#type-options) | `{algorithm : algorithm, clusterOrganic : cluster_organic_options, cola : cola_options, defaultNodeShape : GraphShape.t, defaultNodeSize : {height : real, width : real}, edgeWeight : int -> real option, fmmm : fmmm_options, forceAtlas2 : force_atlas2_options, fr : fr_options, hierarchy : GraphHierarchy.t option, initialPositions : (int * {x : real, y : real}) list option, limits : {maxCrossings : int, maxDummyNodes : int, maxEdges : int, maxIterations : int, maxNodes : int, maxQuadtreeDepth : int, minSoftening : real}, maxIterations : int, nodeShape : int -> GraphShape.t, nodeSize : int -> {height : real, width : real}, openOrd : openord_options, pinned : int -> bool, pinnedPositions : (int * {x : real, y : real}) list, pivotMds : pivot_mds_options, seed : Word64.word, sfdp : sfdp_options, spectral : spectral_options, stress : stress_options, tol : real, warmStart : {bounds : Geom2d.bbox, clusters : {box : {maxX : real, maxY : real, minX : real, minY : real}, cluster : int, labelPos : {x : real, y : real} option} vector, edges : {bendPoints : {x : real, y : real} list, dstPort : string option, edge : int, junctionPoints : {x : real, y : real} list, segments : Geom2d.segment list, srcPort : string option} vector, heightPt : real, labels : {anchor : {x : real, y : real}, angleRad : real, box : {maxX : real, maxY : real, minX : real, minY : real}, followPath : Geom2d.segment list option, owner : GraphGeom.label_owner, text : string} vector, nodes : {box : {maxX : real, maxY : real, minX : real, minY : real}, center : {x : real, y : real}, node : int, shape : GraphShape.t} vector, ports : {node : int, port : string, pos : {x : real, y : real}, side : GraphPort.port_side} vector, widthPt : real} option}` |
| type | [`pivot_mds_options`](../sig/GRAPH_FORCE.md#type-pivot_mds_options) | `{edgeLengthPt : real, pivots : int, refineIterations : int}` |
| type | [`result`](../sig/GRAPH_FORCE.md#type-result) | `{converged : bool, energy : real, iterations : int, layout : {bounds : Geom2d.bbox, clusters : {box : {maxX : real, maxY : real, minX : real, minY : real}, cluster : int, labelPos : {x : real, y : real} option} vector, edges : {bendPoints : {x : real, y : real} list, dstPort : string option, edge : int, junctionPoints : {x : real, y : real} list, segments : Geom2d.segment list, srcPort : string option} vector, heightPt : real, labels : {anchor : {x : real, y : real}, angleRad : real, box : {maxX : real, maxY : real, minX : real, minY : real}, followPath : Geom2d.segment list option, owner : GraphGeom.label_owner, text : string} vector, nodes : {box : {maxX : real, maxY : real, minX : real, minY : real}, center : {x : real, y : real}, node : int, shape : GraphShape.t} vector, ports : {node : int, port : string, pos : {x : real, y : real}, side : GraphPort.port_side} vector, widthPt : real}, openOrdStage : openord_stage option}` |
| type | [`sfdp_options`](../sig/GRAPH_FORCE.md#type-sfdp_options) | `{adaptiveStep : real, barnesHutTheta : real, coarsenMaxLevels : int, coarsenTargetNodes : int, idealLengthPt : real, repulsionExponent : real, stepFactor : real}` |
| type | [`spectral_options`](../sig/GRAPH_FORCE.md#type-spectral_options) | `{eigenMaxIter : int, eigenTol : real, normalized : bool, scalePt : real}` |
| type | [`state`](../sig/GRAPH_FORCE.md#type-state) | *a type of its own* |
| type | [`stress_options`](../sig/GRAPH_FORCE.md#type-stress_options) | `{disconnectedGapPt : real, edgeLengthPt : real, linearSolver : linear_solver, solverTol : real, weightAlpha : real}` |
| val | [`converged`](../sig/GRAPH_FORCE.md#val-converged) | `state -> bool` |
| val | [`defaultClusterOrganic`](../sig/GRAPH_FORCE.md#val-defaultclusterorganic) | `cluster_organic_options` |
| val | [`defaultCola`](../sig/GRAPH_FORCE.md#val-defaultcola) | `cola_options` |
| val | [`defaultFmmm`](../sig/GRAPH_FORCE.md#val-defaultfmmm) | `fmmm_options` |
| val | [`defaultForceAtlas2`](../sig/GRAPH_FORCE.md#val-defaultforceatlas2) | `force_atlas2_options` |
| val | [`defaultFr`](../sig/GRAPH_FORCE.md#val-defaultfr) | `fr_options` |
| val | [`defaultOpenOrd`](../sig/GRAPH_FORCE.md#val-defaultopenord) | `openord_options` |
| val | [`defaultOptions`](../sig/GRAPH_FORCE.md#val-defaultoptions) | `options` |
| val | [`defaultPivotMds`](../sig/GRAPH_FORCE.md#val-defaultpivotmds) | `pivot_mds_options` |
| val | [`defaultSfdp`](../sig/GRAPH_FORCE.md#val-defaultsfdp) | `sfdp_options` |
| val | [`defaultSpectral`](../sig/GRAPH_FORCE.md#val-defaultspectral) | `spectral_options` |
| val | [`defaultStress`](../sig/GRAPH_FORCE.md#val-defaultstress) | `stress_options` |
| val | [`energy`](../sig/GRAPH_FORCE.md#val-energy) | `state -> real` |
| val | [`init`](../sig/GRAPH_FORCE.md#val-init) | `options -> ('a, 'b) Graph.t -> state` |
| val | [`iteration`](../sig/GRAPH_FORCE.md#val-iteration) | `state -> int` |
| val | [`layout`](../sig/GRAPH_FORCE.md#val-layout) | `options -> ('a, 'b) Graph.t -> {bounds : Geom2d.bbox, clusters : {box : {maxX : real, maxY : real, minX : real, minY : real}, cluster : int, labelPos : {x : real, y : real} option} vector, edges : {bendPoints : {x : real, y : real} list, dstPort : string option, edge : int, junctionPoints : {x : real, y : real} list, segments : Geom2d.segment list, srcPort : string option} vector, heightPt : real, labels : {anchor : {x : real, y : real}, angleRad : real, box : {maxX : real, maxY : real, minX : real, minY : real}, followPath : Geom2d.segment list option, owner : GraphGeom.label_owner, text : string} vector, nodes : {box : {maxX : real, maxY : real, minX : real, minY : real}, center : {x : real, y : real}, node : int, shape : GraphShape.t} vector, ports : {node : int, port : string, pos : {x : real, y : real}, side : GraphPort.port_side} vector, widthPt : real}` |
| val | [`layoutWithResult`](../sig/GRAPH_FORCE.md#val-layoutwithresult) | `options -> ('a, 'b) Graph.t -> result` |
| val | [`positions`](../sig/GRAPH_FORCE.md#val-positions) | `state -> (int * {x : real, y : real}) vector` |
| val | [`resultOfState`](../sig/GRAPH_FORCE.md#val-resultofstate) | `state -> result` |
| val | [`snapshot`](../sig/GRAPH_FORCE.md#val-snapshot) | `state -> {bounds : Geom2d.bbox, clusters : {box : {maxX : real, maxY : real, minX : real, minY : real}, cluster : int, labelPos : {x : real, y : real} option} vector, edges : {bendPoints : {x : real, y : real} list, dstPort : string option, edge : int, junctionPoints : {x : real, y : real} list, segments : Geom2d.segment list, srcPort : string option} vector, heightPt : real, labels : {anchor : {x : real, y : real}, angleRad : real, box : {maxX : real, maxY : real, minX : real, minY : real}, followPath : Geom2d.segment list option, owner : GraphGeom.label_owner, text : string} vector, nodes : {box : {maxX : real, maxY : real, minX : real, minY : real}, center : {x : real, y : real}, node : int, shape : GraphShape.t} vector, ports : {node : int, port : string, pos : {x : real, y : real}, side : GraphPort.port_side} vector, widthPt : real}` |
| val | [`step`](../sig/GRAPH_FORCE.md#val-step) | `state -> state` |
| val | [`stepN`](../sig/GRAPH_FORCE.md#val-stepn) | `state * int -> state` |
| val | [`withAlgorithm`](../sig/GRAPH_FORCE.md#val-withalgorithm) | `algorithm -> options -> options` |

---

<sub>Generated by runedoc from lib/graphviz/graph\_force.sml; do not edit.</sub>
