# structure NlpVizText

[NLP and Speech Visualization](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; [Structures](../structures.md) &rsaquo; **NlpVizText**

|  |  |
| --- | --- |
| Signature | [`NLP_VIZ_TEXT`](../sig/NLP_VIZ_TEXT.md) |
| Status | required |
| Members | 15 |
| Tests | not listed |
| Source | [lib/nlp/viz/nlp\_viz\_text.sml](../../../../lib/nlp/viz/nlp_viz_text.sml) |

## Synopsis

```sml
structure NlpVizText :> NLP_VIZ_TEXT
```

Text-level linguistic visualizations: multi-line NER/POS entity highlight
strips, subword token boundary and ID strips, BPE merge dendrograms, and
classification confusion matrix heatmaps.

## Members

What each means is on [`NLP_VIZ_TEXT`](../sig/NLP_VIZ_TEXT.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`bpe_merge_step`](../sig/NLP_VIZ_TEXT.md#type-bpe_merge_step) | `{left : string, merged : string, rank : int, right : string}` |
| type | [`bpe_tree_config`](../sig/NLP_VIZ_TEXT.md#type-bpe_tree_config) | `{book : FontBook.t, theme : {arcLabelFill : Color.t, arcLabelText : Color.t, arcStroke : Color.t, base : {background : Color.t, borderColor : Color.t, colormap : (real * Color.t) list, divergingColormap : (real * Color.t) list, foreground : Color.t, labelSizePt : real, mutedForeground : Color.t, name : string, palette : Color.t vector, smallSizePt : real, subtitleSizePt : real, surface : Color.t, titleSizePt : real, typeface : {mathFamily : string, prose : {families : string list, monospace : bool, slant : FontBook.slant, stretch : FontBook.stretch, weight : int}, scaleMathToExHeight : bool}}, defaultTagColor : Color.t, f0Color : Color.t, f0HaloColor : Color.t, name : string, nerPalette : (string * Color.t) list, rootStroke : Color.t, spectrogramCmap : (real * Color.t) list, subwordPalette : Color.t vector, tierBg : Color.t, tierBorder : Color.t, tokenBorder : Color.t, tokenFill : Color.t, uposPalette : (string * Color.t) list, vadBorder : Color.t, vadFill : Color.t, waveformColor : Color.t}, title : string option, widthPt : real option}` |
| type | [`confusion_config`](../sig/NLP_VIZ_TEXT.md#type-confusion_config) | `{annotate : bool, book : FontBook.t, normalize : bool, sizePt : real, theme : {arcLabelFill : Color.t, arcLabelText : Color.t, arcStroke : Color.t, base : {background : Color.t, borderColor : Color.t, colormap : (real * Color.t) list, divergingColormap : (real * Color.t) list, foreground : Color.t, labelSizePt : real, mutedForeground : Color.t, name : string, palette : Color.t vector, smallSizePt : real, subtitleSizePt : real, surface : Color.t, titleSizePt : real, typeface : {mathFamily : string, prose : {families : string list, monospace : bool, slant : FontBook.slant, stretch : FontBook.stretch, weight : int}, scaleMathToExHeight : bool}}, defaultTagColor : Color.t, f0Color : Color.t, f0HaloColor : Color.t, name : string, nerPalette : (string * Color.t) list, rootStroke : Color.t, spectrogramCmap : (real * Color.t) list, subwordPalette : Color.t vector, tierBg : Color.t, tierBorder : Color.t, tokenBorder : Color.t, tokenFill : Color.t, uposPalette : (string * Color.t) list, vadBorder : Color.t, vadFill : Color.t, waveformColor : Color.t}, title : string option}` |
| type | [`highlight_config`](../sig/NLP_VIZ_TEXT.md#type-highlight_config) | `{book : FontBook.t, fontSizePt : real, maxWidthPt : real, showEntityLabels : bool, showPos : bool, theme : {arcLabelFill : Color.t, arcLabelText : Color.t, arcStroke : Color.t, base : {background : Color.t, borderColor : Color.t, colormap : (real * Color.t) list, divergingColormap : (real * Color.t) list, foreground : Color.t, labelSizePt : real, mutedForeground : Color.t, name : string, palette : Color.t vector, smallSizePt : real, subtitleSizePt : real, surface : Color.t, titleSizePt : real, typeface : {mathFamily : string, prose : {families : string list, monospace : bool, slant : FontBook.slant, stretch : FontBook.stretch, weight : int}, scaleMathToExHeight : bool}}, defaultTagColor : Color.t, f0Color : Color.t, f0HaloColor : Color.t, name : string, nerPalette : (string * Color.t) list, rootStroke : Color.t, spectrogramCmap : (real * Color.t) list, subwordPalette : Color.t vector, tierBg : Color.t, tierBorder : Color.t, tokenBorder : Color.t, tokenFill : Color.t, uposPalette : (string * Color.t) list, vadBorder : Color.t, vadFill : Color.t, waveformColor : Color.t}, title : string option}` |
| type | [`subword_config`](../sig/NLP_VIZ_TEXT.md#type-subword_config) | `{book : FontBook.t, fontSizePt : real, maxWidthPt : real, showIds : bool, showOffsets : bool, theme : {arcLabelFill : Color.t, arcLabelText : Color.t, arcStroke : Color.t, base : {background : Color.t, borderColor : Color.t, colormap : (real * Color.t) list, divergingColormap : (real * Color.t) list, foreground : Color.t, labelSizePt : real, mutedForeground : Color.t, name : string, palette : Color.t vector, smallSizePt : real, subtitleSizePt : real, surface : Color.t, titleSizePt : real, typeface : {mathFamily : string, prose : {families : string list, monospace : bool, slant : FontBook.slant, stretch : FontBook.stretch, weight : int}, scaleMathToExHeight : bool}}, defaultTagColor : Color.t, f0Color : Color.t, f0HaloColor : Color.t, name : string, nerPalette : (string * Color.t) list, rootStroke : Color.t, spectrogramCmap : (real * Color.t) list, subwordPalette : Color.t vector, tierBg : Color.t, tierBorder : Color.t, tokenBorder : Color.t, tokenFill : Color.t, uposPalette : (string * Color.t) list, vadBorder : Color.t, vadFill : Color.t, waveformColor : Color.t}, title : string option}` |
| val | [`bpeMergeTreeToDraw`](../sig/NLP_VIZ_TEXT.md#val-bpemergetreetodraw) | `bpe_tree_config -> {merges : bpe_merge_step list, tokens : string list} -> {background : Color.t option, heightPt : real, root : Draw.node, widthPt : real}` |
| val | [`bpeSpansToDraw`](../sig/NLP_VIZ_TEXT.md#val-bpespanstodraw) | `subword_config -> {endByte : int, id : int, startByte : int, token : string} list -> {background : Color.t option, heightPt : real, root : Draw.node, widthPt : real}` |
| val | [`bpeWordMergeTreeToDraw`](../sig/NLP_VIZ_TEXT.md#val-bpewordmergetreetodraw) | `bpe_tree_config -> BpeTokenizer.bpe_model -> string -> {background : Color.t option, heightPt : real, root : Draw.node, widthPt : real}` |
| val | [`confusionMatrixToDraw`](../sig/NLP_VIZ_TEXT.md#val-confusionmatrixtodraw) | `confusion_config -> {accuracy : real, confusion : int vector vector, kappa : real, labels : string vector, macroF1 : real, microF1 : real, perClass : {f1 : real, label : string, precision : real, recall : real, support : int} list, weightedF1 : real} -> {background : Color.t option, heightPt : real, root : Draw.node, widthPt : real}` |
| val | [`defaultBpeTreeConfig`](../sig/NLP_VIZ_TEXT.md#val-defaultbpetreeconfig) | `FontBook.t -> bpe_tree_config` |
| val | [`defaultConfusionConfig`](../sig/NLP_VIZ_TEXT.md#val-defaultconfusionconfig) | `FontBook.t -> confusion_config` |
| val | [`defaultHighlightConfig`](../sig/NLP_VIZ_TEXT.md#val-defaulthighlightconfig) | `FontBook.t -> highlight_config` |
| val | [`defaultSubwordConfig`](../sig/NLP_VIZ_TEXT.md#val-defaultsubwordconfig) | `FontBook.t -> subword_config` |
| val | [`entitiesToDraw`](../sig/NLP_VIZ_TEXT.md#val-entitiestodraw) | `highlight_config -> NlpDoc.t -> {background : Color.t option, heightPt : real, root : Draw.node, widthPt : real}` |
| val | [`subwordsToDraw`](../sig/NLP_VIZ_TEXT.md#val-subwordstodraw) | `subword_config -> Tokenizer.encoding -> {background : Color.t option, heightPt : real, root : Draw.node, widthPt : real}` |

---

<sub>Generated by runedoc from lib/nlp/viz/nlp\_viz\_text.sml; do not edit.</sub>
