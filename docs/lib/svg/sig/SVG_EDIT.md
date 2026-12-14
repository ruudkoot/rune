# signature SVG_EDIT

[SVG](../README.md) &rsaquo; Graphics &rsaquo; **SVG_EDIT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 32 of 32 entries documented |
| Tests | not listed |
| Source | [lib/svg/svg\_edit\_sig.sml](../../../../lib/svg/svg_edit_sig.sml) |

## Synopsis

```sml
signature SVG_EDIT
structure SvgEdit :> SVG_EDIT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SvgEdit`](../str/SvgEdit.md) |  | [lib/svg/svg\_edit.sml](../../../../lib/svg/svg_edit.sml) |

Pure Huet zipper navigation, CSS selector querying, algebraic SVG
transformations, analytical vector bounding boxes, and XSS/amplification
sanitization over [`Svg.document`](../sig/SVG.md#type-document).

Provides O(1) pure tree navigation ([`cursor`](#type-cursor)), CSS Selectors Level 3/4
querying ([`select`](#val-select)), stylesheet inlining via [`CssCascade`](../../css/str/CssCascade.md), shape-to-path and
path normalization, safe transform flattening, dead-`<defs>` pruning,
collision-free multi-figure [`prefixIds`](#val-prefixids), exact transformed curve bounding
boxes with `<use>` DAG amplification guards and optional [`text_measurer`](#type-text_measurer),
and security sanitization for untrusted SVGs.

## Contents

[Pure Huet zipper over an Svg.document child tree](#pure-huet-zipper-over-an-svgdocument-child-tree) &middot;
[Queries and tree traversals](#queries-and-tree-traversals) &middot;
[Algebraic SVG transformations and composition passes](#algebraic-svg-transformations-and-composition-passes) &middot;
[Analytical vector bounding boxes](#analytical-vector-bounding-boxes) &middot;
[Security sanitization for untrusted SVGs](#security-sanitization-for-untrusted-svgs)

## Interface

<pre>
signature SVG_EDIT =
sig
  type <a href="#type-cursor">cursor</a>
  val <a href="#val-fromdocument">fromDocument</a> : Svg.document -&gt; cursor
  val <a href="#val-current">current</a> : cursor -&gt; Svg.node option
  val <a href="#val-up">up</a> : cursor -&gt; cursor option
  val <a href="#val-firstchild">firstChild</a> : cursor -&gt; cursor option
  val <a href="#val-nextsibling">nextSibling</a> : cursor -&gt; cursor option
  val <a href="#val-prevsibling">prevSibling</a> : cursor -&gt; cursor option
  val <a href="#val-replace">replace</a> : Svg.node -&gt; cursor -&gt; cursor
  val <a href="#val-delete">delete</a> : cursor -&gt; cursor
  val <a href="#val-insertbefore">insertBefore</a> : Svg.node -&gt; cursor -&gt; cursor
  val <a href="#val-insertafter">insertAfter</a> : Svg.node -&gt; cursor -&gt; cursor
  val <a href="#val-todocument">toDocument</a> : cursor -&gt; Svg.document
  val <a href="#val-findbyid">findById</a> : Svg.document * string -&gt; Svg.node option
  val <a href="#val-select">select</a> : CssMedia.env -&gt; string -&gt; Svg.document -&gt; Svg.node list
  val <a href="#val-mapnodes">mapNodes</a> : (Svg.node -&gt; Svg.node) -&gt; Svg.document -&gt; Svg.document
  val <a href="#val-filternodes">filterNodes</a> : (Svg.node -&gt; bool) -&gt; Svg.document -&gt; Svg.document
  val <a href="#val-inlinestylesheets">inlineStylesheets</a> : {<a href="#fld-inlinestylesheets.media">media</a> : CssMedia.env, <a href="#fld-inlinestylesheets.dropstyleelements">dropStyleElements</a> : bool} -&gt; Svg.document -&gt; Svg.document
  val <a href="#val-shapestopaths">shapesToPaths</a> : Svg.document -&gt; Svg.document
  val <a href="#val-normalizepaths">normalizePaths</a> :
    {<a href="#fld-normalizepaths.relative">relative</a> : bool, <a href="#fld-normalizepaths.expandshorthands">expandShorthands</a> : bool, <a href="#fld-normalizepaths.arcstocubics">arcsToCubics</a> : bool} -&gt;
    Svg.document -&gt; Svg.document
  val <a href="#val-flattentransforms">flattenTransforms</a> : Svg.document -&gt; Svg.document
  val <a href="#val-pruneunuseddefs">pruneUnusedDefs</a> : Svg.document -&gt; Svg.document
  val <a href="#val-prefixids">prefixIds</a> : string -&gt; Svg.document -&gt; Svg.document
  type <a href="#type-text_measurer">text_measurer</a> = {
    <a href="#fld-text_measurer.text">text</a> : string,
    <a href="#fld-text_measurer.fontfamily">fontFamily</a> : string option,
    <a href="#fld-text_measurer.fontsizepx">fontSizePx</a> : real,
    <a href="#fld-text_measurer.fontweight">fontWeight</a> : string option,
    <a href="#fld-text_measurer.anchor">anchor</a> : SvgStyle.text_anchor
  } -&gt; Geom2d.box
  type <a href="#type-bounds_config">bounds_config</a> = {
    <a href="#fld-bounds_config.includestroke">includeStroke</a> : bool,
    <a href="#fld-bounds_config.dpi">dpi</a> : real,
    <a href="#fld-bounds_config.maxuseexpansion">maxUseExpansion</a> : int,
    <a href="#fld-bounds_config.maxrefdepth">maxRefDepth</a> : int,
    <a href="#fld-bounds_config.textmeasurer">textMeasurer</a> : text_measurer option
  }
  val <a href="#val-defaultboundsconfig">defaultBoundsConfig</a> : bounds_config
  val <a href="#val-heuristictextmeasurer">heuristicTextMeasurer</a> : text_measurer
  val <a href="#val-bounds">bounds</a> : Svg.document -&gt; Geom2d.bbox
  val <a href="#val-boundswith">boundsWith</a> : bounds_config -&gt; Svg.document -&gt; Geom2d.bbox
  val <a href="#val-fitviewbox">fitViewBox</a> : {<a href="#fld-fitviewbox.padding">padding</a> : real, <a href="#fld-fitviewbox.config">config</a> : bounds_config} -&gt; Svg.document -&gt; Svg.document
  type <a href="#type-sanitize_config">sanitize_config</a> = {
    <a href="#fld-sanitize_config.stripscripts">stripScripts</a> : bool,
    <a href="#fld-sanitize_config.stripeventattrs">stripEventAttrs</a> : bool,
    <a href="#fld-sanitize_config.stripforeignobject">stripForeignObject</a> : bool,
    <a href="#fld-sanitize_config.stripexternalrefs">stripExternalRefs</a> : bool,
    <a href="#fld-sanitize_config.maxuseexpansion">maxUseExpansion</a> : int
  }
  val <a href="#val-defaultsanitizeconfig">defaultSanitizeConfig</a> : sanitize_config
  val <a href="#val-sanitize">sanitize</a> : sanitize_config -&gt; Svg.document -&gt; Svg.document
end
</pre>

## Pure Huet zipper over an Svg.document child tree

### <a name="type-cursor"></a>`cursor`

```sml
type cursor
```

An immutable Huet zipper cursor positioned at either the document root or a descendant [`Svg.node`](../sig/SVG.md#type-node).

### <a name="val-fromdocument"></a>`fromDocument`

```sml
val fromDocument : Svg.document -> cursor
```

`fromDocument doc` constructs a cursor positioned at the root `<svg>` of `doc`.

**Example** `not (Option.isSome (current (fromDocument (SvgBuild.doc {width = 10.0, height = 10.0} []))))`

### <a name="val-current"></a>`current`

```sml
val current : cursor -> Svg.node option
```

`current c` returns `SOME node` when `c` focuses on a child [`Svg.node`](../sig/SVG.md#type-node), or `NONE` at the document root.

**Example** `Option.isSome (Option.mapPartial current (firstChild (fromDocument (SvgBuild.doc {width = 10.0, height = 10.0} [SvgBuild.rect [] {x = 0.0, y = 0.0, width = 5.0, height = 5.0}]))))`

### <a name="val-up"></a>`up`

```sml
val up : cursor -> cursor option
```

`up c` moves `c` to its parent container or document root, returning `NONE` if already at the root.

**Example** `not (Option.isSome (up (fromDocument (SvgBuild.doc {width = 10.0, height = 10.0} []))))`

### <a name="val-firstchild"></a>`firstChild`

```sml
val firstChild : cursor -> cursor option
```

`firstChild c` moves `c` to the first child node of the focused container or root, or `NONE` if childless.

**Example** `Option.isSome (firstChild (fromDocument (SvgBuild.doc {width = 10.0, height = 10.0} [SvgBuild.title "T"])))`

### <a name="val-nextsibling"></a>`nextSibling`

```sml
val nextSibling : cursor -> cursor option
```

`nextSibling c` moves `c` to the immediately following sibling node, or `NONE` if none exists.

**Example** `Option.isSome (Option.mapPartial nextSibling (firstChild (fromDocument (SvgBuild.doc {width = 10.0, height = 10.0} [SvgBuild.title "A", SvgBuild.desc "B"]))))`

### <a name="val-prevsibling"></a>`prevSibling`

```sml
val prevSibling : cursor -> cursor option
```

`prevSibling c` moves `c` to the immediately preceding sibling node, or `NONE` if none exists.

**Example** `not (Option.isSome (Option.mapPartial prevSibling (firstChild (fromDocument (SvgBuild.doc {width = 10.0, height = 10.0} [SvgBuild.title "A"])))))`

### <a name="val-replace"></a>`replace`

```sml
val replace : Svg.node -> cursor -> cursor
```

`replace node c` replaces the currently focused [`Svg.node`](../sig/SVG.md#type-node) with `node`, leaving root cursors unchanged.

**Example** `let val d = SvgBuild.doc {width = 10.0, height = 10.0} [SvgBuild.title "Old"] val c = valOf (firstChild (fromDocument d)) in case #children (#root (toDocument (replace (SvgBuild.title "New") c))) of [Svg.Title {text = "New", ...}] => true | _ => false end`

### <a name="val-delete"></a>`delete`

```sml
val delete : cursor -> cursor
```

`delete c` removes the focused [`Svg.node`](../sig/SVG.md#type-node) and moves focus to its next sibling, previous sibling, or parent.

**Example** `let val d = SvgBuild.doc {width = 10.0, height = 10.0} [SvgBuild.title "A"] in List.null (#children (#root (toDocument (delete (valOf (firstChild (fromDocument d))))))) end`

### <a name="val-insertbefore"></a>`insertBefore`

```sml
val insertBefore : Svg.node -> cursor -> cursor
```

`insertBefore node c` inserts `node` immediately before the focused [`Svg.node`](../sig/SVG.md#type-node), keeping focus on the same node.

**Example** `let val d = SvgBuild.doc {width = 10.0, height = 10.0} [SvgBuild.title "B"] val c = insertBefore (SvgBuild.title "A") (valOf (firstChild (fromDocument d))) in List.length (#children (#root (toDocument c))) = 2 end`

### <a name="val-insertafter"></a>`insertAfter`

```sml
val insertAfter : Svg.node -> cursor -> cursor
```

`insertAfter node c` inserts `node` immediately after the focused [`Svg.node`](../sig/SVG.md#type-node), keeping focus on the same node.

**Example** `let val d = SvgBuild.doc {width = 10.0, height = 10.0} [SvgBuild.title "A"] val c = insertAfter (SvgBuild.title "B") (valOf (firstChild (fromDocument d))) in List.length (#children (#root (toDocument c))) = 2 end`

### <a name="val-todocument"></a>`toDocument`

```sml
val toDocument : cursor -> Svg.document
```

`toDocument c` zips `c` back to the root and returns the reconstructed [`Svg.document`](../sig/SVG.md#type-document).

**Example** `List.length (#children (#root (toDocument (fromDocument (SvgBuild.doc {width = 10.0, height = 10.0} [SvgBuild.title "A"]))))) = 1`

## Queries and tree traversals

### <a name="val-findbyid"></a>`findById`

```sml
val findById : Svg.document * string -> Svg.node option
```

`findById (doc, targetId)` returns the first node in `doc` carrying `id = targetId` in preorder, or `NONE`.

**Example** `Option.isSome (findById (SvgBuild.doc {width = 10.0, height = 10.0} [SvgBuild.rect [SvgBuild.id "r1"] {x = 0.0, y = 0.0, width = 4.0, height = 4.0}], "r1"))`

### <a name="val-select"></a>`select`

```sml
val select : CssMedia.env -> string -> Svg.document -> Svg.node list
```

`select media selector doc` evaluates CSS selector `selector` against `doc` under `media` and returns matching nodes in preorder.

**Raises** [`Svg.SvgError`](../sig/SVG.md#exn-svgerror) with code `"SVG-SELECTOR"` if `selector` is syntactically invalid.

**Example** `List.length (select CssMedia.defaultEnv "g > rect.hi" (SvgBuild.doc {width = 20.0, height = 20.0} [SvgBuild.g [] [SvgBuild.rect [SvgBuild.cls "hi"] {x = 0.0, y = 0.0, width = 5.0, height = 5.0}]])) = 1`

### <a name="val-mapnodes"></a>`mapNodes`

```sml
val mapNodes : (Svg.node -> Svg.node) -> Svg.document -> Svg.document
```

`mapNodes f doc` applies `f` bottom-up to every [`Svg.node`](../sig/SVG.md#type-node) in `doc`.

**Example** `List.length (#children (#root (mapNodes (fn n => n) (SvgBuild.doc {width = 10.0, height = 10.0} [SvgBuild.title "A"])))) = 1`

### <a name="val-filternodes"></a>`filterNodes`

```sml
val filterNodes : (Svg.node -> bool) -> Svg.document -> Svg.document
```

`filterNodes pred doc` recursively keeps only nodes in `doc` satisfying `pred`.

**Example** `List.null (#children (#root (filterNodes (fn Svg.Comment _ => false | _ => true) (SvgBuild.doc {width = 10.0, height = 10.0} [Svg.Comment "drop"]))))`

## Algebraic SVG transformations and composition passes

### <a name="val-inlinestylesheets"></a>`inlineStylesheets`

```sml
val inlineStylesheets : {media : CssMedia.env, dropStyleElements : bool} -> Svg.document -> Svg.document
```

`inlineStylesheets {media, dropStyleElements} doc` cascades `<style>` rules under `media` onto matched elements.

Resolves specificity, `@media`, `!important`, shorthands, and `--*`/`var(...)`
via [`CssCascade`](../../css/str/CssCascade.md), preserving higher-precedence `inlineStyle` declarations
and optionally removing `<style>` nodes when `dropStyleElements = true`.

**Example** `let val d = Svg.parse "<svg xmlns=\"http://www.w3.org/2000/svg\"><style>rect { fill: #ff0000; }</style><rect width=\"10\" height=\"10\"/></svg>" val d' = inlineStylesheets {media = CssMedia.defaultEnv, dropStyleElements = true} d in List.length (#children (#root d')) = 1 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-inlinestylesheets.media"></a>`media` | `CssMedia.env` |  |
| <a name="fld-inlinestylesheets.dropstyleelements"></a>`dropStyleElements` | `bool` |  |

### <a name="val-shapestopaths"></a>`shapesToPaths`

```sml
val shapesToPaths : Svg.document -> Svg.document
```

`shapesToPaths doc` converts every `Rect`, `Circle`, `Ellipse`, `Line`, `Polyline`, and `Polygon` shape in `doc` to `Path`.

**Example** `case #children (#root (shapesToPaths (SvgBuild.doc {width = 20.0, height = 20.0} [SvgBuild.circle [] {cx = 5.0, cy = 5.0, r = 4.0}]))) of [Svg.Shape {shape = Svg.Path _, ...}] => true | _ => false`

### <a name="val-normalizepaths"></a>`normalizePaths`

```sml
val normalizePaths :
  {relative : bool, expandShorthands : bool, arcsToCubics : bool} ->
  Svg.document -> Svg.document
```

`normalizePaths {relative, expandShorthands, arcsToCubics} doc` rewrites every `Path` command list in `doc` according to the requested normalizations.

**Example** `let val d = shapesToPaths (SvgBuild.doc {width = 20.0, height = 20.0} [SvgBuild.circle [] {cx = 5.0, cy = 5.0, r = 4.0}]) val d' = normalizePaths {relative = false, expandShorthands = true, arcsToCubics = true} d in case #children (#root d') of [Svg.Shape {shape = Svg.Path {d = cmds, ...}, ...}] => List.all (fn SvgPath.ArcTo _ => false | _ => true) cmds | _ => false end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-normalizepaths.relative"></a>`relative` | `bool` |  |
| <a name="fld-normalizepaths.expandshorthands"></a>`expandShorthands` | `bool` |  |
| <a name="fld-normalizepaths.arcstocubics"></a>`arcsToCubics` | `bool` |  |

### <a name="val-flattentransforms"></a>`flattenTransforms`

```sml
val flattenTransforms : Svg.document -> Svg.document
```

`flattenTransforms doc` pushes safe affine transforms from `<g>` and shapes into geometry and clears absorbed `transform` attributes.

Leaves transforms intact whenever pushing them would alter `clip-path`,
`mask`, `filter`, `vector-effect="non-scaling-stroke"`, paint servers,
non-isometric strokes, animations, or non-geometric children.

**Example** `let val d = SvgBuild.doc {width = 50.0, height = 50.0} [SvgBuild.g [SvgBuild.translate (10.0, 20.0)] [SvgBuild.rect [] {x = 0.0, y = 0.0, width = 5.0, height = 5.0}]] in case #children (#root (flattenTransforms d)) of [Svg.Group {common, ...}] => List.null (#transform common) | _ => false end`

### <a name="val-pruneunuseddefs"></a>`pruneUnusedDefs`

```sml
val pruneUnusedDefs : Svg.document -> Svg.document
```

`pruneUnusedDefs doc` removes `<defs>` entries not transitively referenced from outside `<defs>`, dropping empty `<defs>` containers.

**Example** `let val d = SvgBuild.doc {width = 20.0, height = 20.0} [SvgBuild.defs [SvgBuild.clipRect {id = "unused", x = 0.0, y = 0.0, width = 5.0, height = 5.0}], SvgBuild.rect [] {x = 0.0, y = 0.0, width = 10.0, height = 10.0}] in List.length (#children (#root (pruneUnusedDefs d))) = 1 end`

### <a name="val-prefixids"></a>`prefixIds`

```sml
val prefixIds : string -> Svg.document -> Svg.document
```

`prefixIds prefix doc` prefixes every `id` in `doc` with `prefix` and rewrites all local `#id`, `url(#id)`, and `<style>` `#id` references.

**Example** `let val d = SvgBuild.doc {width = 20.0, height = 20.0} [SvgBuild.rect [SvgBuild.id "r1"] {x = 0.0, y = 0.0, width = 5.0, height = 5.0}] in Option.isSome (findById (prefixIds "figA-" d, "figA-r1")) end`

## Analytical vector bounding boxes

### <a name="type-text_measurer"></a>`text_measurer`

```sml
type text_measurer = {
  text : string,
  fontFamily : string option,
  fontSizePx : real,
  fontWeight : string option,
  anchor : SvgStyle.text_anchor
} -> Geom2d.box
```

Pluggable callback measuring the local bounding box of a `<text>` element around anchor `(0, 0)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-text_measurer.text"></a>`text` | `string` |  |
| <a name="fld-text_measurer.fontfamily"></a>`fontFamily` | `string option` |  |
| <a name="fld-text_measurer.fontsizepx"></a>`fontSizePx` | `real` |  |
| <a name="fld-text_measurer.fontweight"></a>`fontWeight` | `string option` |  |
| <a name="fld-text_measurer.anchor"></a>`anchor` | `SvgStyle.text_anchor` |  |

### <a name="type-bounds_config"></a>`bounds_config`

```sml
type bounds_config = {
  includeStroke : bool,
  dpi : real,
  maxUseExpansion : int,
  maxRefDepth : int,
  textMeasurer : text_measurer option
}
```

Configuration controlling stroke expansion, DPI, `<use>` DAG safety limits, and optional text measurement.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bounds_config.includestroke"></a>`includeStroke` | `bool` |  |
| <a name="fld-bounds_config.dpi"></a>`dpi` | `real` |  |
| <a name="fld-bounds_config.maxuseexpansion"></a>`maxUseExpansion` | `int` |  |
| <a name="fld-bounds_config.maxrefdepth"></a>`maxRefDepth` | `int` |  |
| <a name="fld-bounds_config.textmeasurer"></a>`textMeasurer` | `text_measurer option` |  |

### <a name="val-defaultboundsconfig"></a>`defaultBoundsConfig`

```sml
val defaultBoundsConfig : bounds_config
```

Default bounding-box configuration: geometry only (`includeStroke = false`), 96 dpi, `maxUseExpansion = 10000`, `maxRefDepth = 64`, `textMeasurer = NONE`.

**Example** `not (#includeStroke defaultBoundsConfig) andalso #maxUseExpansion defaultBoundsConfig = 10000`

### <a name="val-heuristictextmeasurer"></a>`heuristicTextMeasurer`

```sml
val heuristicTextMeasurer : text_measurer
```

`heuristicTextMeasurer info` estimates a monospace-proportioned bounding box for `<text>` relative to its anchor point.

Uses width `0.6 * fontSizePx * chars`, ascent `0.8 * fontSizePx`, and
descent `0.2 * fontSizePx`, shifted horizontally according to `#anchor info`.

**Example** `let val b = heuristicTextMeasurer {text = "ABCD", fontFamily = NONE, fontSizePx = 10.0, fontWeight = NONE, anchor = SvgStyle.AnchorStart} in Real.abs (#maxX b - 24.0) < 1.0e~9 end`

### <a name="val-bounds"></a>`bounds`

```sml
val bounds : Svg.document -> Geom2d.bbox
```

`bounds doc` computes the exact analytical tight bounding box of rendered vector geometry in `doc` using [`defaultBoundsConfig`](#val-defaultboundsconfig).

**Raises** [`Svg.SvgError`](../sig/SVG.md#exn-svgerror) with code `"USE-EXPANSION-LIMIT"` if `<use>` instantiation exceeds [`defaultBoundsConfig`](#val-defaultboundsconfig) limits.

**Example** `case bounds (SvgBuild.doc {width = 100.0, height = 100.0} [SvgBuild.circle [SvgBuild.rotate 45.0] {cx = 0.0, cy = 0.0, r = 10.0}]) of Geom2d.Box b => Real.abs (#maxX b - 10.0) < 1.0e~9 | Geom2d.EmptyBox => false`

### <a name="val-boundswith"></a>`boundsWith`

```sml
val boundsWith : bounds_config -> Svg.document -> Geom2d.bbox
```

`boundsWith cfg doc` computes the exact analytical tight bounding box of rendered elements in `doc` under `cfg`.

Transforms curves analytically before taking tight extrema, resolves nested
`<svg>` `viewBox` matrices and `<use>` instances with cycle breaking,
ignores non-rendered definitions and `display="none"` subtrees, and
enforces `#maxUseExpansion cfg` and `#maxRefDepth cfg`.

**Raises** [`Svg.SvgError`](../sig/SVG.md#exn-svgerror) with code `"USE-EXPANSION-LIMIT"` when `<use>` expansion exceeds `#maxUseExpansion cfg` or `#maxRefDepth cfg`.

**Example** `case boundsWith {includeStroke = true, dpi = 96.0, maxUseExpansion = 10000, maxRefDepth = 64, textMeasurer = NONE} (SvgBuild.doc {width = 50.0, height = 50.0} [SvgBuild.rect [SvgBuild.strokeColor Color.black, SvgBuild.strokeWidth 4.0] {x = 10.0, y = 10.0, width = 10.0, height = 10.0}]) of Geom2d.Box b => Real.abs (#minX b - 8.0) < 1.0e~9 andalso Real.abs (#maxX b - 22.0) < 1.0e~9 | Geom2d.EmptyBox => false`

### <a name="val-fitviewbox"></a>`fitViewBox`

```sml
val fitViewBox : {padding : real, config : bounds_config} -> Svg.document -> Svg.document
```

`fitViewBox {padding, config} doc` computes `boundsWith config doc`, expands it by `padding`, and updates the root `viewBox` (and `width`/`height` if previously set).

**Example** `case #viewBox (#root (fitViewBox {padding = 5.0, config = defaultBoundsConfig} (SvgBuild.doc {width = 200.0, height = 200.0} [SvgBuild.rect [] {x = 10.0, y = 20.0, width = 30.0, height = 40.0}]))) of SOME vb => Real.abs (#minX vb - 5.0) < 1.0e~9 andalso Real.abs (#width vb - 40.0) < 1.0e~9 | NONE => false`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitviewbox.padding"></a>`padding` | `real` |  |
| <a name="fld-fitviewbox.config"></a>`config` | `bounds_config` |  |

## Security sanitization for untrusted SVGs

### <a name="type-sanitize_config"></a>`sanitize_config`

```sml
type sanitize_config = {
  stripScripts : bool,
  stripEventAttrs : bool,
  stripForeignObject : bool,
  stripExternalRefs : bool,
  maxUseExpansion : int
}
```

Configuration controlling removal of scripts, event handlers, `<foreignObject>`, external URIs, and `<use>` amplification bombs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sanitize_config.stripscripts"></a>`stripScripts` | `bool` |  |
| <a name="fld-sanitize_config.stripeventattrs"></a>`stripEventAttrs` | `bool` |  |
| <a name="fld-sanitize_config.stripforeignobject"></a>`stripForeignObject` | `bool` |  |
| <a name="fld-sanitize_config.stripexternalrefs"></a>`stripExternalRefs` | `bool` |  |
| <a name="fld-sanitize_config.maxuseexpansion"></a>`maxUseExpansion` | `int` |  |

### <a name="val-defaultsanitizeconfig"></a>`defaultSanitizeConfig`

```sml
val defaultSanitizeConfig : sanitize_config
```

Default sanitization configuration: strips scripts, `on*` event attributes, `<foreignObject>`, and external refs, with `maxUseExpansion = 10000`.

**Example** `#stripScripts defaultSanitizeConfig andalso #stripEventAttrs defaultSanitizeConfig andalso #maxUseExpansion defaultSanitizeConfig = 10000`

### <a name="val-sanitize"></a>`sanitize`

```sml
val sanitize : sanitize_config -> Svg.document -> Svg.document
```

`sanitize cfg doc` returns a sanitized copy of `doc` stripped of active content and unsafe URIs per `cfg`.

**Raises** [`Svg.SvgError`](../sig/SVG.md#exn-svgerror) with code `"USE-EXPANSION-LIMIT"` if `<use>` expansion in `doc` exceeds `#maxUseExpansion cfg`.

**Example** `let val d = Svg.parse "<svg xmlns=\"http://www.w3.org/2000/svg\" onload=\"evil()\"><script>alert(1)</script><rect width=\"10\" height=\"10\"/></svg>" val clean = sanitize defaultSanitizeConfig d in List.length (#children (#root clean)) = 1 andalso List.null (#extraAttrs (#common (#root clean))) end`

---

<sub>Generated by runedoc from lib/svg/svg\_edit\_sig.sml; do not edit.</sub>
