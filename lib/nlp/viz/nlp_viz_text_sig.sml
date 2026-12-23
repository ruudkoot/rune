(* Text-level linguistic visualizations: multi-line NER/POS entity highlight
   strips, subword token boundary and ID strips, BPE merge dendrograms, and
   classification confusion matrix heatmaps.

   Area: Machine learning, NLP, and vision

   See also: `NLP_VIZ_THEME`, `NLP_VIZ_PARSE`, `NLP_DOC`, `TOKENIZER`, `BPE_TOKENIZER`, `NLP_EVAL` *)
signature NLP_VIZ_TEXT =
sig
  (* ---- Types ---- *)

  (* Configuration for multi-line color-coded NER and POS highlight strips. *)
  type highlight_config = {
    book : FontBook.t,          (* Font book for token, POS, and entity badge typography. *)
    theme : NlpVizTheme.theme,  (* Visual theme supplying NER, UPOS, and surface colors. *)
    maxWidthPt : real,          (* Maximum line width before wrapping to the next strip row. *)
    fontSizePt : real,          (* Base token text size in typographic points. *)
    showPos : bool,             (* Whether to show compact UPOS tags beneath tokens. *)
    showEntityLabels : bool,    (* Whether to render entity type badges inside highlight pills. *)
    title : string option       (* Optional heading rendered above the highlight strip. *)
  }

  (* Configuration for subword token boundary, ID, and offset strips. *)
  type subword_config = {
    book : FontBook.t,          (* Font book for subword piece, ID, and span typography. *)
    theme : NlpVizTheme.theme,  (* Visual theme supplying subword band and surface colors. *)
    maxWidthPt : real,          (* Maximum line width before wrapping to the next strip row. *)
    fontSizePt : real,          (* Base subword piece text size in typographic points. *)
    showIds : bool,             (* Whether to display integer vocabulary IDs below each piece. *)
    showOffsets : bool,         (* Whether to display `[start..end)` UTF-8 byte spans. *)
    title : string option       (* Optional heading rendered above the subword strip. *)
  }

  (* Single BPE merge event merging adjacent symbols `(left, right)` into `merged` at `rank`. *)
  type bpe_merge_step = {
    left : string,              (* Left adjacent symbol prior to merge. *)
    right : string,             (* Right adjacent symbol prior to merge. *)
    merged : string,            (* Resulting concatenated symbol `left ^ right`. *)
    rank : int                  (* 0-based merge priority rank. *)
  }

  (* Configuration for BPE merge dendrograms. *)
  type bpe_tree_config = {
    book : FontBook.t,          (* Font book for symbol and merge-rank labels. *)
    theme : NlpVizTheme.theme,  (* Visual theme supplying node, edge, and band colors. *)
    widthPt : real option,      (* Optional target canvas width in points (`NONE` = auto-fit). *)
    title : string option       (* Optional heading rendered above the dendrogram. *)
  }

  (* Configuration for classification confusion matrix heatmaps. *)
  type confusion_config = {
    book : FontBook.t,          (* Font book for class labels, cell values, and summary footer. *)
    theme : NlpVizTheme.theme,  (* Visual theme supplying surface, border, and colormap styling. *)
    sizePt : real,              (* Nominal square canvas side in points before margins and colorbar. *)
    normalize : bool,           (* Row-normalize counts into `[0.0, 1.0]` proportions when `true`. *)
    annotate : bool,            (* Whether to draw numeric counts or percentages inside each cell. *)
    title : string option       (* Optional heading rendered above the heatmap. *)
  }

  (* ---- Defaults ---- *)

  (* `defaultHighlightConfig book` returns a `480 pt` wide light NER/POS highlight configuration.

     Example: `#showEntityLabels (NlpVizText.defaultHighlightConfig (FontBook.default ()))` *)
  val defaultHighlightConfig : FontBook.t -> highlight_config

  (* `defaultSubwordConfig book` returns a `480 pt` wide subword boundary and ID strip configuration.

     Example: `#showIds (NlpVizText.defaultSubwordConfig (FontBook.default ()))` *)
  val defaultSubwordConfig : FontBook.t -> subword_config

  (* `defaultBpeTreeConfig book` returns a clean BPE merge dendrogram configuration.

     Example: `not (Option.isSome (#title (NlpVizText.defaultBpeTreeConfig (FontBook.default ()))))` *)
  val defaultBpeTreeConfig : FontBook.t -> bpe_tree_config

  (* `defaultConfusionConfig book` returns a `280 pt` annotated confusion matrix configuration.

     Example: `#annotate (NlpVizText.defaultConfusionConfig (FontBook.default ()))` *)
  val defaultConfusionConfig : FontBook.t -> confusion_config

  (* ---- NER/POS highlight and subword boundary strips ---- *)

  (* `entitiesToDraw cfg doc` renders a multi-line color-coded NER and POS highlight strip for `doc`.

     Figure (ner-pos-strip): Multi-line NER and UPOS highlight strip with colored entity pills and badges.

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

     Example: `let val book = FontBook.default () val doc = NlpDoc.empty "Hello" val sc = NlpVizText.entitiesToDraw (NlpVizText.defaultHighlightConfig book) doc in #widthPt sc > 0.0 andalso Option.isSome (#background sc) end` *)
  val entitiesToDraw : highlight_config -> NlpDoc.t -> Draw.scene

  (* `subwordsToDraw cfg enc` renders a multi-line color-coded subword token boundary and ID strip from `enc`.

     Figure (subword-strip): Subword token boundary chips with vocabulary IDs and UTF-8 byte-span annotations.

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

     Example: `let val book = FontBook.default () val wp = BpeTokenizer.fromBertVocabString NlpLimits.defaults "[UNK]\nhi\n" val tok = Tokenizer.fromParts NlpLimits.defaults {normalizer = NONE, preTokenizer = NONE, model = Tokenizer.ModelWordPiece wp, postProcessor = NONE, decoder = NONE, addedTokens = [], truncation = NONE, padding = NONE} val enc = Tokenizer.encode (tok, Tokenizer.defaultEncodeOptions) "hi" val sc = NlpVizText.subwordsToDraw (NlpVizText.defaultSubwordConfig book) enc in #widthPt sc > 0.0 end` *)
  val subwordsToDraw : subword_config -> Tokenizer.encoding -> Draw.scene

  (* `bpeSpansToDraw cfg spans` renders a subword boundary and ID strip from `BpeTokenizer.token_span` entries.

     Example: `let val book = FontBook.default () val sc = NlpVizText.bpeSpansToDraw (NlpVizText.defaultSubwordConfig book) [{id = 1, token = "play", startByte = 0, endByte = 4}, {id = 2, token = "##ing", startByte = 4, endByte = 7}] in #widthPt sc > 0.0 end` *)
  val bpeSpansToDraw : subword_config -> BpeTokenizer.token_span list -> Draw.scene

  (* ---- BPE merge dendrograms and confusion matrix heatmaps ---- *)

  (* `bpeMergeTreeToDraw cfg spec` renders a hierarchical BPE merge dendrogram from initial symbols and merge steps.

     Figure (bpe-merge-tree): Hierarchical BPE merge dendrogram showing bottom-up symbol merges and priority ranks.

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

     Example: `let val book = FontBook.default () val sc = NlpVizText.bpeMergeTreeToDraw (NlpVizText.defaultBpeTreeConfig book) {tokens = ["a", "b", "c"], merges = [{left = "a", right = "b", merged = "ab", rank = 0}]} in #widthPt sc > 0.0 end` *)
  val bpeMergeTreeToDraw : bpe_tree_config -> {tokens : string list, merges : bpe_merge_step list} -> Draw.scene

  (* `bpeWordMergeTreeToDraw cfg model word` replays `model`'s BPE merge rules on `word` and renders its dendrogram.

     Example: `let val book = FontBook.default () val m = BpeTokenizer.newBpe NlpLimits.defaults {vocab = [("a", 0), ("b", 1), ("ab", 2), ("<unk>", 3)], merges = [("a", "b")], unkToken = SOME "<unk>", continuingSubwordPrefix = NONE, endOfWordSuffix = NONE, fuseUnk = false, byteFallback = false, dropout = NONE, ignoreMerges = false} val sc = NlpVizText.bpeWordMergeTreeToDraw (NlpVizText.defaultBpeTreeConfig book) m "ab" in #widthPt sc > 0.0 end` *)
  val bpeWordMergeTreeToDraw : bpe_tree_config -> BpeTokenizer.bpe_model -> string -> Draw.scene

  (* `confusionMatrixToDraw cfg report` renders a labeled confusion matrix heatmap and metric summary from `report`.

     Figure (confusion-matrix): Normalized multi-class NER confusion matrix heatmap with perceptual colorbar and metrics.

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

     Example: `let val book = FontBook.default () val rep = NlpEval.classificationMetrics {gold = ["A", "B", "A"], pred = ["A", "A", "A"]} val sc = NlpVizText.confusionMatrixToDraw (NlpVizText.defaultConfusionConfig book) rep in #widthPt sc > 0.0 andalso Option.isSome (#background sc) end` *)
  val confusionMatrixToDraw : confusion_config -> NlpEval.classification_report -> Draw.scene
end
