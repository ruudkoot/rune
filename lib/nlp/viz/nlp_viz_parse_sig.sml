(* Dependency parse arc diagrams (displaCy-style), hierarchical constituency
   tree layouts, and Draw/Svg/Image/VizFigure export bridges.

   Area: Machine learning, NLP, and vision

   See also: `NLP_VIZ_THEME`, `NLP_DOC`, `NLP_PARSE`, `NLP_CORPUS` *)
signature NLP_VIZ_PARSE =
sig
  (* ---- Types ---- *)

  (* Configuration for `displaCy`-style curved dependency parse arc diagrams. *)
  type dep_config = {
    book : FontBook.t,          (* Font book for token, POS, and relation typography. *)
    theme : NlpVizTheme.theme,  (* Visual theme supplying arc, badge, and surface colors. *)
    widthPt : real option,      (* Optional target canvas width in points (`NONE` = auto-fit). *)
    showPos : bool,             (* Whether to render colored UPOS badges beneath tokens. *)
    showMorph : bool,           (* Whether to render morphological features beneath UPOS badges. *)
    showLemma : bool,           (* Whether to show token lemmas when available. *)
    compact : bool,             (* Uses compact arc heights and tighter token spacing when `true`. *)
    title : string option,      (* Optional diagram heading rendered at the top. *)
    sentenceIndex : int         (* 0-based sentence index to render when `NlpDoc.t` has sentences. *)
  }

  (* Configuration for hierarchical constituency parse tree layouts. *)
  type tree_config = {
    book : FontBook.t,          (* Font book for constituent and lexical leaf typography. *)
    theme : NlpVizTheme.theme,  (* Visual theme supplying node, edge, and UPOS colors. *)
    widthPt : real option,      (* Optional target canvas width in points (`NONE` = auto-fit). *)
    levelGapPt : real,          (* Vertical spacing between tree depth levels in points. *)
    siblingGapPt : real,        (* Minimum horizontal spacing between adjacent leaves in points. *)
    title : string option,      (* Optional diagram heading rendered at the top. *)
    showPosBadge : bool         (* Whether preterminal POS nodes render colored pill badges. *)
  }

  (* ---- Defaults ---- *)

  (* `defaultDepConfig book` returns a clean dependency-arc configuration using `book` and `NlpVizTheme.light`.

     Example: `#showPos (NlpVizParse.defaultDepConfig (FontBook.default ()))` *)
  val defaultDepConfig : FontBook.t -> dep_config

  (* `defaultTreeConfig book` returns a clean constituency-tree configuration using `book` and `NlpVizTheme.light`.

     Example: `#showPosBadge (NlpVizParse.defaultTreeConfig (FontBook.default ()))` *)
  val defaultTreeConfig : FontBook.t -> tree_config

  (* ---- Dependency and constituency diagram renderers ---- *)

  (* `depArcsToDraw cfg doc` renders a `displaCy`-style curved dependency arc diagram for `doc`.

     Raises: `NlpError.Error` with `Format` if `sentenceIndex` is out of range for `doc`.

     Figure (dep-arcs): Curved `displaCy`-style dependency parse diagram with UPOS badges and `ROOT` highlight.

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

     Example: `let val book = FontBook.default () val tok = {id = 1, form = "run", span = {startByte = 0, endByte = 3}, lemma = SOME "run", upos = SOME "VERB", xpos = NONE, feats = [], head = SOME 0, deprel = SOME "root", spaceAfter = false} val doc = NlpDoc.fromTokens {text = "run", tokens = Vector.fromList [tok], sentences = Vector.fromList []} val sc = NlpVizParse.depArcsToDraw (NlpVizParse.defaultDepConfig book) doc in #widthPt sc > 0.0 andalso Option.isSome (#background sc) end` *)
  val depArcsToDraw : dep_config -> NlpDoc.t -> Draw.scene

  (* `conlluDepToDraw cfg sent` renders a `displaCy`-style dependency arc diagram directly from a CoNLL-U sentence.

     Example: `let val book = FontBook.default () val sent = List.hd (NlpCorpus.parseConlluString NlpLimits.defaults "1\tcat\tcat\tNOUN\t_\t_\t0\troot\t_\t_\n") val sc = NlpVizParse.conlluDepToDraw (NlpVizParse.defaultDepConfig book) sent in #widthPt sc > 0.0 end` *)
  val conlluDepToDraw : dep_config -> NlpCorpus.conllu_sentence -> Draw.scene

  (* `constituencyToDraw cfg tree` renders a hierarchical constituency parse tree diagram for `tree`.

     Figure (constituency-tree): Hierarchical Penn Treebank constituency parse layout with UPOS leaf pills.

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

     Example: `let val book = FontBook.default () val t = NlpParse.treeFromSexpr NlpLimits.defaults "(NP (DT a) (NN dog))" val sc = NlpVizParse.constituencyToDraw (NlpVizParse.defaultTreeConfig book) t in #widthPt sc > 0.0 andalso Option.isSome (#background sc) end` *)
  val constituencyToDraw : tree_config -> NlpParse.tree -> Draw.scene

  (* ---- Export bridges ---- *)

  (* `toSvg sc` converts native `Draw.scene` `sc` into a typed `Svg.document`.

     Example: `let val book = FontBook.default () val t = NlpParse.Leaf ("NN", "dog") val doc = NlpVizParse.toSvg (NlpVizParse.constituencyToDraw (NlpVizParse.defaultTreeConfig book) t) in Option.isSome (#viewBox (#root doc)) end` *)
  val toSvg : Draw.scene -> Svg.document

  (* `toImage opts sc` rasterizes `sc` at `#dpi opts` into a pure native `Image.t`.

     Raises: `DrawRaster.RasterLimitError` if `#dpi opts` or scene bounds are invalid or exceed limits.

     Example: `let val book = FontBook.default () val t = NlpParse.Leaf ("NN", "dog") val img = NlpVizParse.toImage {dpi = 72.0} (NlpVizParse.constituencyToDraw (NlpVizParse.defaultTreeConfig book) t) in Image.width img > 0 andalso Image.height img > 0 end` *)
  val toImage : {dpi : real} -> Draw.scene -> Image.t

  (* `toPanel sc` lifts static `Draw.scene` `sc` into a composable `VizFigure.panel`.

     Example: `let val book = FontBook.default () val t = NlpParse.Leaf ("NN", "dog") val p = NlpVizParse.toPanel (NlpVizParse.constituencyToDraw (NlpVizParse.defaultTreeConfig book) t) val comp = VizFigure.compile book (VizFigure.single p) in Vector.length (#panels comp) = 1 end` *)
  val toPanel : Draw.scene -> VizFigure.panel
end
