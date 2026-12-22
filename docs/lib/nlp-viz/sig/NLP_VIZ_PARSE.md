# signature NLP_VIZ_PARSE

[NLP and Speech Visualization](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **NLP_VIZ_PARSE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 10 of 10 entries documented |
| Tests | not listed |
| Source | [lib/nlp/viz/nlp\_viz\_parse\_sig.sml](../../../../lib/nlp/viz/nlp_viz_parse_sig.sml) |

## Synopsis

```sml
signature NLP_VIZ_PARSE
structure NlpVizParse :> NLP_VIZ_PARSE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NlpVizParse`](../str/NlpVizParse.md) | Dependency parse arc diagrams (displaCy-style), hierarchical constituency tree layouts, and Draw/Svg/Image/VizFigure export bridges. | [lib/nlp/viz/nlp\_viz\_parse.sml](../../../../lib/nlp/viz/nlp_viz_parse.sml) |

Dependency parse arc diagrams (displaCy-style), hierarchical constituency
tree layouts, and Draw/Svg/Image/VizFigure export bridges.

## Contents

[Types](#types) &middot;
[Defaults](#defaults) &middot;
[Dependency and constituency diagram renderers](#dependency-and-constituency-diagram-renderers) &middot;
[Export bridges](#export-bridges)

## Interface

<pre>
signature NLP_VIZ_PARSE =
sig
  type <a href="#type-dep_config">dep_config</a> = {
    <a href="#fld-dep_config.book">book</a> : FontBook.t,
    <a href="#fld-dep_config.theme">theme</a> : NlpVizTheme.theme,
    <a href="#fld-dep_config.widthpt">widthPt</a> : real option,
    <a href="#fld-dep_config.showpos">showPos</a> : bool,
    <a href="#fld-dep_config.showmorph">showMorph</a> : bool,
    <a href="#fld-dep_config.showlemma">showLemma</a> : bool,
    <a href="#fld-dep_config.compact">compact</a> : bool,
    <a href="#fld-dep_config.title">title</a> : string option,
    <a href="#fld-dep_config.sentenceindex">sentenceIndex</a> : int
  }
  type <a href="#type-tree_config">tree_config</a> = {
    <a href="#fld-tree_config.book">book</a> : FontBook.t,
    <a href="#fld-tree_config.theme">theme</a> : NlpVizTheme.theme,
    <a href="#fld-tree_config.widthpt">widthPt</a> : real option,
    <a href="#fld-tree_config.levelgappt">levelGapPt</a> : real,
    <a href="#fld-tree_config.siblinggappt">siblingGapPt</a> : real,
    <a href="#fld-tree_config.title">title</a> : string option,
    <a href="#fld-tree_config.showposbadge">showPosBadge</a> : bool
  }
  val <a href="#val-defaultdepconfig">defaultDepConfig</a> : FontBook.t -&gt; dep_config
  val <a href="#val-defaulttreeconfig">defaultTreeConfig</a> : FontBook.t -&gt; tree_config
  val <a href="#val-deparcstodraw">depArcsToDraw</a> : dep_config -&gt; NlpDoc.t -&gt; Draw.scene
  val <a href="#val-conlludeptodraw">conlluDepToDraw</a> : dep_config -&gt; NlpCorpus.conllu_sentence -&gt; Draw.scene
  val <a href="#val-constituencytodraw">constituencyToDraw</a> : tree_config -&gt; NlpParse.tree -&gt; Draw.scene
  val <a href="#val-tosvg">toSvg</a> : Draw.scene -&gt; Svg.document
  val <a href="#val-toimage">toImage</a> : {<a href="#fld-toimage.dpi">dpi</a> : real} -&gt; Draw.scene -&gt; Image.t
  val <a href="#val-topanel">toPanel</a> : Draw.scene -&gt; VizFigure.panel
end
</pre>

## Types

### <a name="type-dep_config"></a>`dep_config`

```sml
type dep_config = {
  book : FontBook.t,
  theme : NlpVizTheme.theme,
  widthPt : real option,
  showPos : bool,
  showMorph : bool,
  showLemma : bool,
  compact : bool,
  title : string option,
  sentenceIndex : int
}
```

Configuration for `displaCy`\-style curved dependency parse arc diagrams.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-dep_config.book"></a>`book` | `FontBook.t` | Font book for token, POS, and relation typography. |
| <a name="fld-dep_config.theme"></a>`theme` | `NlpVizTheme.theme` | Visual theme supplying arc, badge, and surface colors. |
| <a name="fld-dep_config.widthpt"></a>`widthPt` | `real option` | Optional target canvas width in points (`NONE` \= auto-fit). |
| <a name="fld-dep_config.showpos"></a>`showPos` | `bool` | Whether to render colored UPOS badges beneath tokens. |
| <a name="fld-dep_config.showmorph"></a>`showMorph` | `bool` | Whether to render morphological features beneath UPOS badges. |
| <a name="fld-dep_config.showlemma"></a>`showLemma` | `bool` | Whether to show token lemmas when available. |
| <a name="fld-dep_config.compact"></a>`compact` | `bool` | Uses compact arc heights and tighter token spacing when `true`. |
| <a name="fld-dep_config.title"></a>`title` | `string option` | Optional diagram heading rendered at the top. |
| <a name="fld-dep_config.sentenceindex"></a>`sentenceIndex` | `int` | 0-based sentence index to render when `NlpDoc.t` has sentences. |

### <a name="type-tree_config"></a>`tree_config`

```sml
type tree_config = {
  book : FontBook.t,
  theme : NlpVizTheme.theme,
  widthPt : real option,
  levelGapPt : real,
  siblingGapPt : real,
  title : string option,
  showPosBadge : bool
}
```

Configuration for hierarchical constituency parse tree layouts.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tree_config.book"></a>`book` | `FontBook.t` | Font book for constituent and lexical leaf typography. |
| <a name="fld-tree_config.theme"></a>`theme` | `NlpVizTheme.theme` | Visual theme supplying node, edge, and UPOS colors. |
| <a name="fld-tree_config.widthpt"></a>`widthPt` | `real option` | Optional target canvas width in points (`NONE` \= auto-fit). |
| <a name="fld-tree_config.levelgappt"></a>`levelGapPt` | `real` | Vertical spacing between tree depth levels in points. |
| <a name="fld-tree_config.siblinggappt"></a>`siblingGapPt` | `real` | Minimum horizontal spacing between adjacent leaves in points. |
| <a name="fld-tree_config.title"></a>`title` | `string option` | Optional diagram heading rendered at the top. |
| <a name="fld-tree_config.showposbadge"></a>`showPosBadge` | `bool` | Whether preterminal POS nodes render colored pill badges. |

## Defaults

### <a name="val-defaultdepconfig"></a>`defaultDepConfig`

```sml
val defaultDepConfig : FontBook.t -> dep_config
```

`defaultDepConfig book` returns a clean dependency-arc configuration using `book` and [`NlpVizTheme.light`](../sig/NLP_VIZ_THEME.md#val-light).

**Example** `#showPos (NlpVizParse.defaultDepConfig (FontBook.default ()))`

### <a name="val-defaulttreeconfig"></a>`defaultTreeConfig`

```sml
val defaultTreeConfig : FontBook.t -> tree_config
```

`defaultTreeConfig book` returns a clean constituency-tree configuration using `book` and [`NlpVizTheme.light`](../sig/NLP_VIZ_THEME.md#val-light).

**Example** `#showPosBadge (NlpVizParse.defaultTreeConfig (FontBook.default ()))`

## Dependency and constituency diagram renderers

### <a name="val-deparcstodraw"></a>`depArcsToDraw`

```sml
val depArcsToDraw : dep_config -> NlpDoc.t -> Draw.scene
```

`depArcsToDraw cfg doc` renders a `displaCy`\-style curved dependency arc diagram for `doc`.

**Raises** [`NlpError.Error`](../../nlp/sig/NLP_ERROR.md#exn-error) with `Format` if `sentenceIndex` is out of range for `doc`.

![Curved displaCy-style dependency parse diagram with UPOS badges and ROOT highlight.](../fig/NLP_VIZ_PARSE-val-deparcstodraw-dep-arcs.svg)

<details><summary>Code</summary>

```sml
let
  val book = FontBook.default ()
  val conllu =
    "1\tThe\tthe\tDET\tDT\tDefinite=Def\t3\tdet\t_\t_\n" ^
    "2\tquick\tquick\tADJ\tJJ\tDegree=Pos\t3\tamod\t_\t_\n" ^
    "3\tfox\tfox\tNOUN\tNN\tNumber=Sing\t4\tnsubj\t_\t_\n" ^
    "4\tjumped\tjump\tVERB\tVBD\tTense=Past\t0\troot\t_\t_\n" ^
    "5\tover\tover\tADP\tIN\t_\t7\tcase\t_\t_\n" ^
    "6\tthe\tthe\tDET\tDT\tDefinite=Def\t7\tdet\t_\t_\n" ^
    "7\tdog\tdog\tNOUN\tNN\tNumber=Sing\t4\tobl\t_\t_\n" ^
    "8\t.\t.\tPUNCT\t.\t_\t4\tpunct\t_\t_\n"
  val sents = NlpCorpus.parseConlluString NlpLimits.defaults conllu
  val doc = NlpCorpus.conlluToDoc (List.hd sents)
  val cfg0 = defaultDepConfig book
  val cfg : dep_config = {
    book = book,
    theme = #theme cfg0,
    widthPt = NONE,
    showPos = true,
    showMorph = true,
    showLemma = false,
    compact = false,
    title = SOME "Dependency Parse (UD CoNLL-U)",
    sentenceIndex = 0
  }
in
  depArcsToDraw cfg doc
end
```

</details>

**Example** `let val book = FontBook.default () val tok = {id = 1, form = "run", span = {startByte = 0, endByte = 3}, lemma = SOME "run", upos = SOME "VERB", xpos = NONE, feats = [], head = SOME 0, deprel = SOME "root", spaceAfter = false} val doc = NlpDoc.fromTokens {text = "run", tokens = Vector.fromList [tok], sentences = Vector.fromList []} val sc = NlpVizParse.depArcsToDraw (NlpVizParse.defaultDepConfig book) doc in #widthPt sc > 0.0 andalso Option.isSome (#background sc) end`

### <a name="val-conlludeptodraw"></a>`conlluDepToDraw`

```sml
val conlluDepToDraw : dep_config -> NlpCorpus.conllu_sentence -> Draw.scene
```

`conlluDepToDraw cfg sent` renders a `displaCy`\-style dependency arc diagram directly from a CoNLL-U sentence.

**Example** `let val book = FontBook.default () val sent = List.hd (NlpCorpus.parseConlluString NlpLimits.defaults "1\tcat\tcat\tNOUN\t_\t_\t0\troot\t_\t_\n") val sc = NlpVizParse.conlluDepToDraw (NlpVizParse.defaultDepConfig book) sent in #widthPt sc > 0.0 end`

### <a name="val-constituencytodraw"></a>`constituencyToDraw`

```sml
val constituencyToDraw : tree_config -> NlpParse.tree -> Draw.scene
```

`constituencyToDraw cfg tree` renders a hierarchical constituency parse tree diagram for `tree`.

![Hierarchical Penn Treebank constituency parse layout with UPOS leaf pills.](../fig/NLP_VIZ_PARSE-val-constituencytodraw-constituency-tree.svg)

<details><summary>Code</summary>

```sml
let
  val book = FontBook.default ()
  val sexpr = "(S (NP (DT The) (JJ quick) (NN fox)) (VP (VBD jumped) (PP (IN over) (NP (DT the) (NN dog)))))"
  val tree = NlpParse.treeFromSexpr NlpLimits.defaults sexpr
  val cfg0 = defaultTreeConfig book
  val cfg : tree_config = {
    book = book,
    theme = #theme cfg0,
    widthPt = NONE,
    levelGapPt = #levelGapPt cfg0,
    siblingGapPt = #siblingGapPt cfg0,
    title = SOME "Constituency Parse Tree (PTB)",
    showPosBadge = true
  }
in
  constituencyToDraw cfg tree
end
```

</details>

**Example** `let val book = FontBook.default () val t = NlpParse.treeFromSexpr NlpLimits.defaults "(NP (DT a) (NN dog))" val sc = NlpVizParse.constituencyToDraw (NlpVizParse.defaultTreeConfig book) t in #widthPt sc > 0.0 andalso Option.isSome (#background sc) end`

## Export bridges

### <a name="val-tosvg"></a>`toSvg`

```sml
val toSvg : Draw.scene -> Svg.document
```

`toSvg sc` converts native [`Draw.scene`](../../draw/sig/DRAW.md#type-scene) `sc` into a typed [`Svg.document`](../../svg/sig/SVG.md#type-document).

**Example** `let val book = FontBook.default () val t = NlpParse.Leaf ("NN", "dog") val doc = NlpVizParse.toSvg (NlpVizParse.constituencyToDraw (NlpVizParse.defaultTreeConfig book) t) in Option.isSome (#viewBox (#root doc)) end`

### <a name="val-toimage"></a>`toImage`

```sml
val toImage : {dpi : real} -> Draw.scene -> Image.t
```

`toImage opts sc` rasterizes `sc` at `#dpi opts` into a pure native [`Image.t`](../../image/sig/IMAGE.md#type-t).

**Raises** [`DrawRaster.RasterLimitError`](../../draw/sig/DRAW_RASTER.md#exn-rasterlimiterror) if `#dpi opts` or scene bounds are invalid or exceed limits.

**Example** `let val book = FontBook.default () val t = NlpParse.Leaf ("NN", "dog") val img = NlpVizParse.toImage {dpi = 72.0} (NlpVizParse.constituencyToDraw (NlpVizParse.defaultTreeConfig book) t) in Image.width img > 0 andalso Image.height img > 0 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-toimage.dpi"></a>`dpi` | `real` |  |

### <a name="val-topanel"></a>`toPanel`

```sml
val toPanel : Draw.scene -> VizFigure.panel
```

`toPanel sc` lifts static [`Draw.scene`](../../draw/sig/DRAW.md#type-scene) `sc` into a composable [`VizFigure.panel`](../../viz/sig/VIZ_FIGURE.md#type-panel).

**Example** `let val book = FontBook.default () val t = NlpParse.Leaf ("NN", "dog") val p = NlpVizParse.toPanel (NlpVizParse.constituencyToDraw (NlpVizParse.defaultTreeConfig book) t) val comp = VizFigure.compile book (VizFigure.single p) in Vector.length (#panels comp) = 1 end`

## See also

[`NLP_VIZ_THEME`](../sig/NLP_VIZ_THEME.md), `NLP_DOC`, `NLP_PARSE`, `NLP_CORPUS`

---

<sub>Generated by runedoc from lib/nlp/viz/nlp\_viz\_parse\_sig.sml; do not edit.</sub>
