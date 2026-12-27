# signature VIZ_LABEL

[Visualization Primitives](../README.md) &rsaquo; Graphics &rsaquo; **VIZ_LABEL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 6 of 6 entries documented |
| Tests | not listed |
| Source | [lib/viz/viz\_label\_sig.sml](../../../../lib/viz/viz_label_sig.sml) |

## Synopsis

```sml
signature VIZ_LABEL
structure VizLabel :> VIZ_LABEL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`VizLabel`](../str/VizLabel.md) | Shared 2D collision-free label placement solver using `Geom2dSpatial` R-tree queries and deterministic greedy + simulated-annealing refinement (docs/plans/lib/lib-refactor4.md, D11, M7). | [lib/viz/viz\_label.sml](../../../../lib/viz/viz_label.sml) |

Shared 2D collision-free label placement solver using [`Geom2dSpatial`](../../geom2d/str/Geom2dSpatial.md) R-tree
queries and deterministic greedy + simulated-annealing refinement.

**Equivalents** D3 `d3-force` label placement; Mapbox/MapLibre collision index; Matplotlib `adjustText`; ggplot2 `ggrepel`.

## Contents

[Types](#types) &middot;
[Defaults and solver](#defaults-and-solver)

## Interface

<pre>
signature VIZ_LABEL =
sig
  type <a href="#type-candidate">candidate</a> = {
    <a href="#fld-candidate.origin">origin</a> : Geom2d.point,
    <a href="#fld-candidate.bbox">bbox</a> : Geom2d.box,
    <a href="#fld-candidate.penalty">penalty</a> : real
  }
  type <a href="#type-item">item</a> = {
    <a href="#fld-item.id">id</a> : int,
    <a href="#fld-item.priority">priority</a> : real,
    <a href="#fld-item.candidates">candidates</a> : candidate vector
  }
  type <a href="#type-placement">placement</a> = {
    <a href="#fld-placement.id">id</a> : int,
    <a href="#fld-placement.candidateindex">candidateIndex</a> : int,
    <a href="#fld-placement.origin">origin</a> : Geom2d.point,
    <a href="#fld-placement.bbox">bbox</a> : Geom2d.box
  }
  type <a href="#type-options">options</a> = {
    <a href="#fld-options.obstacles">obstacles</a> : Geom2d.box vector,
    <a href="#fld-options.bounds">bounds</a> : Geom2d.box option,
    <a href="#fld-options.paddingpt">paddingPt</a> : real,
    <a href="#fld-options.annealiterations">annealIterations</a> : int,
    <a href="#fld-options.seed">seed</a> : Word64.word,
    <a href="#fld-options.allowdrop">allowDrop</a> : bool
  }
  val <a href="#val-defaultoptions">defaultOptions</a> : options
  val <a href="#val-place">place</a> : options -&gt; item vector -&gt; placement list
end
</pre>

## Types

### <a name="type-candidate"></a>`candidate`

```sml
type candidate = {
  origin : Geom2d.point,
  bbox : Geom2d.box,
  penalty : real
}
```

Candidate placement slot relative to an anchor point.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-candidate.origin"></a>`origin` | `Geom2d.point` | Top-left or anchor origin for rendering the candidate label. |
| <a name="fld-candidate.bbox"></a>`bbox` | `Geom2d.box` | Unpadded axis-aligned bounding box of the candidate label. |
| <a name="fld-candidate.penalty"></a>`penalty` | `real` | Preference penalty (`0.0` \= most preferred slot). |

### <a name="type-item"></a>`item`

```sml
type item = {
  id : int,
  priority : real,
  candidates : candidate vector
}
```

Input label placement request with pre-measured dimensions and ordered candidate slots.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-item.id"></a>`id` | `int` | Caller-supplied unique identifier preserved in output. |
| <a name="fld-item.priority"></a>`priority` | `real` | Descending placement priority (higher values placed first). |
| <a name="fld-item.candidates"></a>`candidates` | `candidate vector` | Ordered candidate placement slots for this label. |

### <a name="type-placement"></a>`placement`

```sml
type placement = {
  id : int,
  candidateIndex : int,
  origin : Geom2d.point,
  bbox : Geom2d.box
}
```

Resolved placement selecting a winning candidate slot.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-placement.id"></a>`id` | `int` | Identifier copied from the input [`item`](#type-item). |
| <a name="fld-placement.candidateindex"></a>`candidateIndex` | `int` | Zero-based index into `#candidates` of the winning slot. |
| <a name="fld-placement.origin"></a>`origin` | `Geom2d.point` | Winning candidate `#origin`. |
| <a name="fld-placement.bbox"></a>`bbox` | `Geom2d.box` | Winning candidate `#bbox`. |

### <a name="type-options"></a>`options`

```sml
type options = {
  obstacles : Geom2d.box vector,
  bounds : Geom2d.box option,
  paddingPt : real,
  annealIterations : int,
  seed : Word64.word,
  allowDrop : bool
}
```

Placement algorithm configuration.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-options.obstacles"></a>`obstacles` | `Geom2d.box vector` | Fixed obstacle boxes labels should avoid overlapping. |
| <a name="fld-options.bounds"></a>`bounds` | `Geom2d.box option` | Optional viewport clipping box. |
| <a name="fld-options.paddingpt"></a>`paddingPt` | `real` | Extra spacing inflated around each label box. |
| <a name="fld-options.annealiterations"></a>`annealIterations` | `int` | Simulated annealing refinement iterations (`0` \= greedy only). |
| <a name="fld-options.seed"></a>`seed` | `Word64.word` | Deterministic SplitMix64 seed for annealing. |
| <a name="fld-options.allowdrop"></a>`allowDrop` | `bool` | When `true`, suppress lower-priority labels that cannot fit cleanly. |

## Defaults and solver

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : options
```

Default deterministic placement options (`paddingPt = 2.0`, `annealIterations = 200`, `allowDrop = true`).

**Example** `Real.== (#paddingPt defaultOptions, 2.0) andalso #annealIterations defaultOptions = 200 andalso #allowDrop defaultOptions`

### <a name="val-place"></a>`place`

```sml
val place : options -> item vector -> placement list
```

`place opts items` solves 2D collision-free label placement over `items` respecting `opts`.

Returns placed labels sorted by `#id`.

**Example** `let val b0 = {minX = 0.0, minY = 0.0, maxX = 20.0, maxY = 10.0} val b1 = {minX = 25.0, minY = 0.0, maxX = 45.0, maxY = 10.0} val items = Vector.fromList [{id = 2, priority = 1.0, candidates = Vector.fromList [{origin = Geom2d.pt (0.0, 0.0), bbox = b0, penalty = 0.0}, {origin = Geom2d.pt (25.0, 0.0), bbox = b1, penalty = 1.0}]}, {id = 1, priority = 2.0, candidates = Vector.fromList [{origin = Geom2d.pt (0.0, 0.0), bbox = b0, penalty = 0.0}]}] val res = place defaultOptions items in List.length res = 2 andalso #id (List.nth (res, 0)) = 1 andalso #candidateIndex (List.nth (res, 1)) = 1 end`

---

<sub>Generated by runedoc from lib/viz/viz\_label\_sig.sml; do not edit.</sub>
