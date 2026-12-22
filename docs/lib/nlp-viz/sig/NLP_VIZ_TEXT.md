# signature NLP_VIZ_TEXT

[NLP and Speech Visualization](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **NLP_VIZ_TEXT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 15 of 15 entries documented |
| Tests | not listed |
| Source | [lib/nlp/viz/nlp\_viz\_text\_sig.sml](../../../../lib/nlp/viz/nlp_viz_text_sig.sml) |

## Synopsis

```sml
signature NLP_VIZ_TEXT
structure NlpVizText :> NLP_VIZ_TEXT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NlpVizText`](../str/NlpVizText.md) | Text-level linguistic visualizations: multi-line NER/POS entity highlight strips, subword token boundary and ID strips, BPE merge dendrograms, and classification confusion matrix heatmaps. | [lib/nlp/viz/nlp\_viz\_text.sml](../../../../lib/nlp/viz/nlp_viz_text.sml) |

Text-level linguistic visualizations: multi-line NER/POS entity highlight
strips, subword token boundary and ID strips, BPE merge dendrograms, and
classification confusion matrix heatmaps.

## Contents

[Types](#types) &middot;
[Defaults](#defaults) &middot;
[NER/POS highlight and subword boundary strips](#nerpos-highlight-and-subword-boundary-strips) &middot;
[BPE merge dendrograms and confusion matrix heatmaps](#bpe-merge-dendrograms-and-confusion-matrix-heatmaps)

## Interface

<pre>
signature NLP_VIZ_TEXT =
sig
  type <a href="#type-highlight_config">highlight_config</a> = {
    <a href="#fld-highlight_config.book">book</a> : FontBook.t,
    <a href="#fld-highlight_config.theme">theme</a> : NlpVizTheme.theme,
    <a href="#fld-highlight_config.maxwidthpt">maxWidthPt</a> : real,
    <a href="#fld-highlight_config.fontsizept">fontSizePt</a> : real,
    <a href="#fld-highlight_config.showpos">showPos</a> : bool,
    <a href="#fld-highlight_config.showentitylabels">showEntityLabels</a> : bool,
    <a href="#fld-highlight_config.title">title</a> : string option
  }
  type <a href="#type-subword_config">subword_config</a> = {
    <a href="#fld-subword_config.book">book</a> : FontBook.t,
    <a href="#fld-subword_config.theme">theme</a> : NlpVizTheme.theme,
    <a href="#fld-subword_config.maxwidthpt">maxWidthPt</a> : real,
    <a href="#fld-subword_config.fontsizept">fontSizePt</a> : real,
    <a href="#fld-subword_config.showids">showIds</a> : bool,
    <a href="#fld-subword_config.showoffsets">showOffsets</a> : bool,
    <a href="#fld-subword_config.title">title</a> : string option
  }
  type <a href="#type-bpe_merge_step">bpe_merge_step</a> = {
    <a href="#fld-bpe_merge_step.left">left</a> : string,
    <a href="#fld-bpe_merge_step.right">right</a> : string,
    <a href="#fld-bpe_merge_step.merged">merged</a> : string,
    <a href="#fld-bpe_merge_step.rank">rank</a> : int
  }
  type <a href="#type-bpe_tree_config">bpe_tree_config</a> = {
    <a href="#fld-bpe_tree_config.book">book</a> : FontBook.t,
    <a href="#fld-bpe_tree_config.theme">theme</a> : NlpVizTheme.theme,
    <a href="#fld-bpe_tree_config.widthpt">widthPt</a> : real option,
    <a href="#fld-bpe_tree_config.title">title</a> : string option
  }
  type <a href="#type-confusion_config">confusion_config</a> = {
    <a href="#fld-confusion_config.book">book</a> : FontBook.t,
    <a href="#fld-confusion_config.theme">theme</a> : NlpVizTheme.theme,
    <a href="#fld-confusion_config.sizept">sizePt</a> : real,
    <a href="#fld-confusion_config.normalize">normalize</a> : bool,
    <a href="#fld-confusion_config.annotate">annotate</a> : bool,
    <a href="#fld-confusion_config.title">title</a> : string option
  }
  val <a href="#val-defaulthighlightconfig">defaultHighlightConfig</a> : FontBook.t -&gt; highlight_config
  val <a href="#val-defaultsubwordconfig">defaultSubwordConfig</a> : FontBook.t -&gt; subword_config
  val <a href="#val-defaultbpetreeconfig">defaultBpeTreeConfig</a> : FontBook.t -&gt; bpe_tree_config
  val <a href="#val-defaultconfusionconfig">defaultConfusionConfig</a> : FontBook.t -&gt; confusion_config
  val <a href="#val-entitiestodraw">entitiesToDraw</a> : highlight_config -&gt; NlpDoc.t -&gt; Draw.scene
  val <a href="#val-subwordstodraw">subwordsToDraw</a> : subword_config -&gt; Tokenizer.encoding -&gt; Draw.scene
  val <a href="#val-bpespanstodraw">bpeSpansToDraw</a> : subword_config -&gt; BpeTokenizer.token_span list -&gt; Draw.scene
  val <a href="#val-bpemergetreetodraw">bpeMergeTreeToDraw</a> : bpe_tree_config -&gt; {<a href="#fld-bpemergetreetodraw.tokens">tokens</a> : string list, <a href="#fld-bpemergetreetodraw.merges">merges</a> : bpe_merge_step list} -&gt; Draw.scene
  val <a href="#val-bpewordmergetreetodraw">bpeWordMergeTreeToDraw</a> : bpe_tree_config -&gt; BpeTokenizer.bpe_model -&gt; string -&gt; Draw.scene
  val <a href="#val-confusionmatrixtodraw">confusionMatrixToDraw</a> : confusion_config -&gt; NlpEval.classification_report -&gt; Draw.scene
end
</pre>

## Types

### <a name="type-highlight_config"></a>`highlight_config`

```sml
type highlight_config = {
  book : FontBook.t,
  theme : NlpVizTheme.theme,
  maxWidthPt : real,
  fontSizePt : real,
  showPos : bool,
  showEntityLabels : bool,
  title : string option
}
```

Configuration for multi-line color-coded NER and POS highlight strips.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-highlight_config.book"></a>`book` | `FontBook.t` | Font book for token, POS, and entity badge typography. |
| <a name="fld-highlight_config.theme"></a>`theme` | `NlpVizTheme.theme` | Visual theme supplying NER, UPOS, and surface colors. |
| <a name="fld-highlight_config.maxwidthpt"></a>`maxWidthPt` | `real` | Maximum line width before wrapping to the next strip row. |
| <a name="fld-highlight_config.fontsizept"></a>`fontSizePt` | `real` | Base token text size in typographic points. |
| <a name="fld-highlight_config.showpos"></a>`showPos` | `bool` | Whether to show compact UPOS tags beneath tokens. |
| <a name="fld-highlight_config.showentitylabels"></a>`showEntityLabels` | `bool` | Whether to render entity type badges inside highlight pills. |
| <a name="fld-highlight_config.title"></a>`title` | `string option` | Optional heading rendered above the highlight strip. |

### <a name="type-subword_config"></a>`subword_config`

```sml
type subword_config = {
  book : FontBook.t,
  theme : NlpVizTheme.theme,
  maxWidthPt : real,
  fontSizePt : real,
  showIds : bool,
  showOffsets : bool,
  title : string option
}
```

Configuration for subword token boundary, ID, and offset strips.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-subword_config.book"></a>`book` | `FontBook.t` | Font book for subword piece, ID, and span typography. |
| <a name="fld-subword_config.theme"></a>`theme` | `NlpVizTheme.theme` | Visual theme supplying subword band and surface colors. |
| <a name="fld-subword_config.maxwidthpt"></a>`maxWidthPt` | `real` | Maximum line width before wrapping to the next strip row. |
| <a name="fld-subword_config.fontsizept"></a>`fontSizePt` | `real` | Base subword piece text size in typographic points. |
| <a name="fld-subword_config.showids"></a>`showIds` | `bool` | Whether to display integer vocabulary IDs below each piece. |
| <a name="fld-subword_config.showoffsets"></a>`showOffsets` | `bool` | Whether to display `[start..end)` UTF-8 byte spans. |
| <a name="fld-subword_config.title"></a>`title` | `string option` | Optional heading rendered above the subword strip. |

### <a name="type-bpe_merge_step"></a>`bpe_merge_step`

```sml
type bpe_merge_step = {
  left : string,
  right : string,
  merged : string,
  rank : int
}
```

Single BPE merge event merging adjacent symbols `(left, right)` into `merged` at `rank`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bpe_merge_step.left"></a>`left` | `string` | Left adjacent symbol prior to merge. |
| <a name="fld-bpe_merge_step.right"></a>`right` | `string` | Right adjacent symbol prior to merge. |
| <a name="fld-bpe_merge_step.merged"></a>`merged` | `string` | Resulting concatenated symbol `left ^ right`. |
| <a name="fld-bpe_merge_step.rank"></a>`rank` | `int` | 0-based merge priority rank. |

### <a name="type-bpe_tree_config"></a>`bpe_tree_config`

```sml
type bpe_tree_config = {
  book : FontBook.t,
  theme : NlpVizTheme.theme,
  widthPt : real option,
  title : string option
}
```

Configuration for BPE merge dendrograms.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bpe_tree_config.book"></a>`book` | `FontBook.t` | Font book for symbol and merge-rank labels. |
| <a name="fld-bpe_tree_config.theme"></a>`theme` | `NlpVizTheme.theme` | Visual theme supplying node, edge, and band colors. |
| <a name="fld-bpe_tree_config.widthpt"></a>`widthPt` | `real option` | Optional target canvas width in points (`NONE` \= auto-fit). |
| <a name="fld-bpe_tree_config.title"></a>`title` | `string option` | Optional heading rendered above the dendrogram. |

### <a name="type-confusion_config"></a>`confusion_config`

```sml
type confusion_config = {
  book : FontBook.t,
  theme : NlpVizTheme.theme,
  sizePt : real,
  normalize : bool,
  annotate : bool,
  title : string option
}
```

Configuration for classification confusion matrix heatmaps.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-confusion_config.book"></a>`book` | `FontBook.t` | Font book for class labels, cell values, and summary footer. |
| <a name="fld-confusion_config.theme"></a>`theme` | `NlpVizTheme.theme` | Visual theme supplying surface, border, and colormap styling. |
| <a name="fld-confusion_config.sizept"></a>`sizePt` | `real` | Nominal square canvas side in points before margins and colorbar. |
| <a name="fld-confusion_config.normalize"></a>`normalize` | `bool` | Row-normalize counts into `[0.0, 1.0]` proportions when `true`. |
| <a name="fld-confusion_config.annotate"></a>`annotate` | `bool` | Whether to draw numeric counts or percentages inside each cell. |
| <a name="fld-confusion_config.title"></a>`title` | `string option` | Optional heading rendered above the heatmap. |

## Defaults

### <a name="val-defaulthighlightconfig"></a>`defaultHighlightConfig`

```sml
val defaultHighlightConfig : FontBook.t -> highlight_config
```

`defaultHighlightConfig book` returns a `480 pt` wide light NER/POS highlight configuration.

**Example** `#showEntityLabels (NlpVizText.defaultHighlightConfig (FontBook.default ()))`

### <a name="val-defaultsubwordconfig"></a>`defaultSubwordConfig`

```sml
val defaultSubwordConfig : FontBook.t -> subword_config
```

`defaultSubwordConfig book` returns a `480 pt` wide subword boundary and ID strip configuration.

**Example** `#showIds (NlpVizText.defaultSubwordConfig (FontBook.default ()))`

### <a name="val-defaultbpetreeconfig"></a>`defaultBpeTreeConfig`

```sml
val defaultBpeTreeConfig : FontBook.t -> bpe_tree_config
```

`defaultBpeTreeConfig book` returns a clean BPE merge dendrogram configuration.

**Example** `not (Option.isSome (#title (NlpVizText.defaultBpeTreeConfig (FontBook.default ()))))`

### <a name="val-defaultconfusionconfig"></a>`defaultConfusionConfig`

```sml
val defaultConfusionConfig : FontBook.t -> confusion_config
```

`defaultConfusionConfig book` returns a `280 pt` annotated confusion matrix configuration.

**Example** `#annotate (NlpVizText.defaultConfusionConfig (FontBook.default ()))`

## NER/POS highlight and subword boundary strips

### <a name="val-entitiestodraw"></a>`entitiesToDraw`

```sml
val entitiesToDraw : highlight_config -> NlpDoc.t -> Draw.scene
```

`entitiesToDraw cfg doc` renders a multi-line color-coded NER and POS highlight strip for `doc`.

![Multi-line NER and UPOS highlight strip with colored entity pills and badges.](../fig/NLP_VIZ_TEXT-val-entitiestodraw-ner-pos-strip.svg)

<details><summary>Code</summary>

```sml
let
  val book = FontBook.default ()
  val text = "Ada Lovelace wrote algorithms in London for the Analytical Engine in 1843."
  val forms = [
    ("Ada", "PROPN", 0, 3), ("Lovelace", "PROPN", 4, 12), ("wrote", "VERB", 13, 18),
    ("algorithms", "NOUN", 19, 29), ("in", "ADP", 30, 32), ("London", "PROPN", 33, 39),
    ("for", "ADP", 40, 43), ("the", "DET", 44, 47), ("Analytical", "PROPN", 48, 58),
    ("Engine", "PROPN", 59, 65), ("in", "ADP", 66, 68), ("1843", "NUM", 69, 73),
    (".", "PUNCT", 73, 74)
  ]
  val toks = Vector.fromList (List.tabulate (List.length forms, fn i =>
    let val (f, pos, s, e) = List.nth (forms, i)
    in {
      id = i + 1, form = f, span = {startByte = s, endByte = e},
      lemma = NONE, upos = SOME pos, xpos = NONE, feats = [],
      head = NONE, deprel = NONE, spaceAfter = true
    } end))
  val ents = Vector.fromList [
    {label = "PER", startToken = 0, endToken = 2, span = {startByte = 0, endByte = 12}, score = 0.99},
    {label = "LOC", startToken = 5, endToken = 6, span = {startByte = 33, endByte = 39}, score = 0.98},
    {label = "ORG", startToken = 8, endToken = 10, span = {startByte = 48, endByte = 65}, score = 0.94},
    {label = "DATE", startToken = 11, endToken = 12, span = {startByte = 69, endByte = 73}, score = 0.97}
  ]
  val doc = NlpDoc.withEntities ents (NlpDoc.fromTokens {
    text = text, tokens = toks,
    sentences = Vector.fromList [{startToken = 0, endToken = 13, span = {startByte = 0, endByte = 74}}]
  })
  val cfg0 = defaultHighlightConfig book
  val cfg : highlight_config = {
    book = book, theme = #theme cfg0, maxWidthPt = 420.0,
    fontSizePt = 10.0, showPos = true, showEntityLabels = true,
    title = SOME "NER & UPOS Token Highlight Strip"
  }
in
  entitiesToDraw cfg doc
end
```

</details>

**Example** `let val book = FontBook.default () val doc = NlpDoc.empty "Hello" val sc = NlpVizText.entitiesToDraw (NlpVizText.defaultHighlightConfig book) doc in #widthPt sc > 0.0 andalso Option.isSome (#background sc) end`

### <a name="val-subwordstodraw"></a>`subwordsToDraw`

```sml
val subwordsToDraw : subword_config -> Tokenizer.encoding -> Draw.scene
```

`subwordsToDraw cfg enc` renders a multi-line color-coded subword token boundary and ID strip from `enc`.

![Subword token boundary chips with vocabulary IDs and UTF-8 byte-span annotations.](../fig/NLP_VIZ_TEXT-val-subwordstodraw-subword-strip.svg)

<details><summary>Code</summary>

```sml
let
  val book = FontBook.default ()
  val wp = BpeTokenizer.fromBertVocabString NlpLimits.defaults
    "[UNK]\n[CLS]\n[SEP]\nun\n##happi\n##ness\nplay\n##ing\nsoft\n##ly\n"
  val tok = Tokenizer.fromParts NlpLimits.defaults {
    normalizer = SOME Tokenizer.NormLowercase,
    preTokenizer = SOME Tokenizer.PreBert,
    model = Tokenizer.ModelWordPiece wp,
    postProcessor = SOME (Tokenizer.PostBert {sep = ("[SEP]", 2), cls = ("[CLS]", 1)}),
    decoder = SOME (Tokenizer.DecWordPiece {prefix = "##", cleanup = true}),
    addedTokens = [],
    truncation = NONE,
    padding = NONE
  }
  val enc = Tokenizer.encode (tok, Tokenizer.defaultEncodeOptions) "Unhappiness playing softly"
  val cfg0 = defaultSubwordConfig book
  val cfg : subword_config = {
    book = book, theme = #theme cfg0, maxWidthPt = 420.0,
    fontSizePt = 9.5, showIds = true, showOffsets = true,
    title = SOME "WordPiece Subword Boundaries, IDs & Offsets"
  }
in
  subwordsToDraw cfg enc
end
```

</details>

**Example** `let val book = FontBook.default () val wp = BpeTokenizer.fromBertVocabString NlpLimits.defaults "[UNK]\nhi\n" val tok = Tokenizer.fromParts NlpLimits.defaults {normalizer = NONE, preTokenizer = NONE, model = Tokenizer.ModelWordPiece wp, postProcessor = NONE, decoder = NONE, addedTokens = [], truncation = NONE, padding = NONE} val enc = Tokenizer.encode (tok, Tokenizer.defaultEncodeOptions) "hi" val sc = NlpVizText.subwordsToDraw (NlpVizText.defaultSubwordConfig book) enc in #widthPt sc > 0.0 end`

### <a name="val-bpespanstodraw"></a>`bpeSpansToDraw`

```sml
val bpeSpansToDraw : subword_config -> BpeTokenizer.token_span list -> Draw.scene
```

`bpeSpansToDraw cfg spans` renders a subword boundary and ID strip from [`BpeTokenizer.token_span`](../../nlp/sig/BPE_TOKENIZER.md#type-token_span) entries.

**Example** `let val book = FontBook.default () val sc = NlpVizText.bpeSpansToDraw (NlpVizText.defaultSubwordConfig book) [{id = 1, token = "play", startByte = 0, endByte = 4}, {id = 2, token = "##ing", startByte = 4, endByte = 7}] in #widthPt sc > 0.0 end`

## BPE merge dendrograms and confusion matrix heatmaps

### <a name="val-bpemergetreetodraw"></a>`bpeMergeTreeToDraw`

```sml
val bpeMergeTreeToDraw : bpe_tree_config -> {tokens : string list, merges : bpe_merge_step list} -> Draw.scene
```

`bpeMergeTreeToDraw cfg spec` renders a hierarchical BPE merge dendrogram from initial symbols and merge steps.

![Hierarchical BPE merge dendrogram showing bottom-up symbol merges and priority ranks.](../fig/NLP_VIZ_TEXT-val-bpemergetreetodraw-bpe-merge-tree.svg)

<details><summary>Code</summary>

```sml
let
  val book = FontBook.default ()
  val cfg0 = defaultBpeTreeConfig book
  val cfg : bpe_tree_config = {
    book = book, theme = #theme cfg0, widthPt = NONE,
    title = SOME "BPE Merge Dendrogram (\"unhappiness\")"
  }
  val spec = {
    tokens = ["u", "n", "h", "a", "p", "p", "i", "n", "e", "s", "s"],
    merges = [
      {left = "u", right = "n", merged = "un", rank = 1},
      {left = "p", right = "p", merged = "pp", rank = 4},
      {left = "e", right = "s", merged = "es", rank = 7},
      {left = "es", right = "s", merged = "ess", rank = 12},
      {left = "h", right = "a", merged = "ha", rank = 15},
      {left = "ha", right = "pp", merged = "happ", rank = 21},
      {left = "n", right = "ess", merged = "ness", rank = 26},
      {left = "happ", right = "i", merged = "happi", rank = 33},
      {left = "happi", right = "ness", merged = "happiness", rank = 44},
      {left = "un", right = "happiness", merged = "unhappiness", rank = 58}
    ]
  }
in
  bpeMergeTreeToDraw cfg spec
end
```

</details>

**Example** `let val book = FontBook.default () val sc = NlpVizText.bpeMergeTreeToDraw (NlpVizText.defaultBpeTreeConfig book) {tokens = ["a", "b", "c"], merges = [{left = "a", right = "b", merged = "ab", rank = 0}]} in #widthPt sc > 0.0 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bpemergetreetodraw.tokens"></a>`tokens` | `string list` |  |
| <a name="fld-bpemergetreetodraw.merges"></a>`merges` | `bpe_merge_step list` |  |

### <a name="val-bpewordmergetreetodraw"></a>`bpeWordMergeTreeToDraw`

```sml
val bpeWordMergeTreeToDraw : bpe_tree_config -> BpeTokenizer.bpe_model -> string -> Draw.scene
```

`bpeWordMergeTreeToDraw cfg model word` replays `model`'s BPE merge rules on `word` and renders its dendrogram.

**Example** `let val book = FontBook.default () val m = BpeTokenizer.newBpe NlpLimits.defaults {vocab = [("a", 0), ("b", 1), ("ab", 2), ("<unk>", 3)], merges = [("a", "b")], unkToken = SOME "<unk>", continuingSubwordPrefix = NONE, endOfWordSuffix = NONE, fuseUnk = false, byteFallback = false, dropout = NONE, ignoreMerges = false} val sc = NlpVizText.bpeWordMergeTreeToDraw (NlpVizText.defaultBpeTreeConfig book) m "ab" in #widthPt sc > 0.0 end`

### <a name="val-confusionmatrixtodraw"></a>`confusionMatrixToDraw`

```sml
val confusionMatrixToDraw : confusion_config -> NlpEval.classification_report -> Draw.scene
```

`confusionMatrixToDraw cfg report` renders a labeled confusion matrix heatmap and metric summary from `report`.

![Normalized multi-class NER confusion matrix heatmap with perceptual colorbar and metrics.](../fig/NLP_VIZ_TEXT-val-confusionmatrixtodraw-confusion-matrix.svg)

<details><summary>Code</summary>

```sml
let
  val book = FontBook.default ()
  val gold = [
    "PER", "PER", "PER", "PER", "PER",
    "ORG", "ORG", "ORG", "ORG", "ORG",
    "LOC", "LOC", "LOC", "LOC", "LOC",
    "MISC", "MISC", "MISC", "MISC"
  ]
  val pred = [
    "PER", "PER", "PER", "PER", "ORG",
    "ORG", "ORG", "ORG", "LOC", "ORG",
    "LOC", "LOC", "LOC", "LOC", "MISC",
    "MISC", "MISC", "ORG", "MISC"
  ]
  val rep = NlpEval.classificationMetrics {gold = gold, pred = pred}
  val cfg0 = defaultConfusionConfig book
  val cfg : confusion_config = {
    book = book, theme = #theme cfg0, sizePt = 210.0,
    normalize = true, annotate = true,
    title = SOME "NER Tag Confusion Matrix (Row-Normalized)"
  }
in
  confusionMatrixToDraw cfg rep
end
```

</details>

**Example** `let val book = FontBook.default () val rep = NlpEval.classificationMetrics {gold = ["A", "B", "A"], pred = ["A", "A", "A"]} val sc = NlpVizText.confusionMatrixToDraw (NlpVizText.defaultConfusionConfig book) rep in #widthPt sc > 0.0 andalso Option.isSome (#background sc) end`

## See also

[`NLP_VIZ_THEME`](../sig/NLP_VIZ_THEME.md), [`NLP_VIZ_PARSE`](../sig/NLP_VIZ_PARSE.md), `NLP_DOC`, `TOKENIZER`, `BPE_TOKENIZER`, `NLP_EVAL`

---

<sub>Generated by runedoc from lib/nlp/viz/nlp\_viz\_text\_sig.sml; do not edit.</sub>
