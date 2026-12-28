(* libraries: test/unit collections color font image draw svg svg/draw viz plot audio nlp nlp/tokenizers nlp/speech nlp/draw *)
(* Unit tests for lib/nlp/draw: NlpVizTheme, NlpVizParse, NlpVizText, and NlpVizSpeech. *)
structure NlpDrawTests =
struct
  val check = Expect.that

  fun testTheme () =
    let
      val presets : NlpVizTheme.t list = NlpVizTheme.allPresets
      val rebased = NlpVizTheme.withBase VizTheme.dark NlpVizTheme.light
      val uposOk = List.all (fn th =>
        List.all (fn tag =>
          Color.alpha (NlpVizTheme.uposColor th tag) > 0.9)
          NlpTag.uposTags
        andalso Color.alpha (NlpVizTheme.uposColor th "CUSTOM_POS") > 0.9) presets
      val nerOk = List.all (fn th =>
        Color.approxEqual 1.0e~6 (NlpVizTheme.nerColor th "B-PER", NlpVizTheme.nerColor th "PER")
        andalso Color.approxEqual 1.0e~6 (NlpVizTheme.nerColor th "I-ORG", NlpVizTheme.nerColor th "ORG")
        andalso Color.alpha (NlpVizTheme.nerColor th "CUSTOM_ENT") > 0.5) presets
      val bandOk = List.all (fn th =>
        Color.alpha (NlpVizTheme.subwordBandColor th 0) > 0.5
        andalso Color.alpha (NlpVizTheme.subwordBandColor th 17) > 0.5) presets
      val specOk = List.all (fn th =>
        Color.alpha (NlpVizTheme.sampleSpectrogram th 0.0) > 0.9
        andalso Color.alpha (NlpVizTheme.sampleSpectrogram th 0.5) > 0.9
        andalso Color.alpha (NlpVizTheme.sampleSpectrogram th 1.0) > 0.9) presets
      val cmapTh = NlpVizTheme.withSpectrogramCmap ColorPalette.viridis NlpVizTheme.light
      val contrastOk =
        Color.contrastRatio (Color.black, NlpVizTheme.contrastTextColor Color.black) >= 7.0
        andalso Color.contrastRatio (Color.white, NlpVizTheme.contrastTextColor Color.white) >= 7.0
    in
      check ("NlpVizTheme presets, withBase, UPOS/NER/subword palettes, spectrograms, and contrast",
             List.length presets = 4
             andalso #name (#base rebased) = "dark"
             andalso Color.contrastRatio (#surface (#base rebased), #arcLabelText rebased) >= 7.0
             andalso uposOk andalso nerOk andalso bandOk andalso specOk
             andalso List.length (#spectrogramCmap cmapTh) = 11
             andalso contrastOk)
    end

  fun testParse () =
    let
      val book = FontBook.default ()
      val conllu =
        "# text = The quick fox jumped over the dog.\n" ^
        "1-2\tThe quick\t_\t_\t_\t_\t_\t_\t_\t_\n" ^
        "1\tThe\tthe\tDET\tDT\tDefinite=Def\t3\tdet\t_\t_\n" ^
        "2\tquick\tquick\tADJ\tJJ\tDegree=Pos\t3\tamod\t_\t_\n" ^
        "3\tfox\tfox\tNOUN\tNN\tNumber=Sing\t4\tnsubj\t_\t_\n" ^
        "4\tjumped\tjump\tVERB\tVBD\tTense=Past\t0\troot\t_\t_\n" ^
        "5\tover\tover\tADP\tIN\t_\t7\tcase\t_\t_\n" ^
        "6\tthe\tthe\tDET\tDT\tDefinite=Def\t7\tdet\t_\t_\n" ^
        "7\tdog\tdog\tNOUN\tNN\tNumber=Sing\t4\tobl\t_\t_\n" ^
        "8\t.\t.\tPUNCT\t.\t_\t4\tpunct\t_\t_\n\n"
      val sent = List.hd (NlpCorpus.parseConlluString NlpLimits.defaults conllu)
      val doc = NlpCorpus.conlluToDoc sent
      val dcfg0 = NlpVizParse.defaultDepConfig book
      val dcfg : NlpVizParse.dep_config = {
        book = book, theme = NlpVizTheme.colorblindSafe, widthPt = NONE,
        showPos = true, showMorph = true, showLemma = true, compact = false,
        title = SOME "Test Dep", sentenceIndex = 0
      }
      val depSc = NlpVizParse.depArcsToDraw dcfg doc
      val conlluSc = NlpVizParse.conlluDepToDraw dcfg0 sent
      val emptySc = NlpVizParse.depArcsToDraw dcfg0 (NlpDoc.empty "")
      val badSentIdxRaised =
        (ignore (NlpVizParse.depArcsToDraw {
          book = book, theme = NlpVizTheme.light, widthPt = NONE,
          showPos = true, showMorph = false, showLemma = false, compact = true,
          title = NONE, sentenceIndex = 5
        } doc); false)
        handle NlpError.Error {category = NlpError.Format, ...} => true

      val tree = NlpParse.treeFromSexpr NlpLimits.defaults
        "(S (NP (DT The) (JJ quick) (NN fox)) (VP (VBD jumped) (PP (IN over) (NP (DT the) (NN dog)))))"
      val tcfg : NlpVizParse.tree_config = {
        book = book, theme = NlpVizTheme.dark, widthPt = NONE,
        levelGapPt = 42.0, siblingGapPt = 12.0,
        title = SOME "Constituency", showPosBadge = true
      }
      val treeSc = NlpVizParse.constituencyToDraw tcfg tree
      val leafSc = NlpVizParse.constituencyToDraw (NlpVizParse.defaultTreeConfig book) (NlpParse.Leaf ("NN", "fox"))

      val depSvg = SvgDraw.fromDraw depSc
      val treeSvg = SvgDraw.fromDraw treeSc
      val depSvgStr = Svg.toString depSvg
      val treeSvgStr = Svg.toString treeSvg
      val depSvgPretty = Svg.pretty 80 depSvg
      val img1 = NlpVizParse.toImage {dpi = 72.0, supersample = 1} leafSc
      val img2 = NlpVizParse.toImage {dpi = 72.0, supersample = 2} leafSc
      val badSsRaised =
        (ignore (NlpVizParse.toImage {dpi = 72.0, supersample = 0} leafSc); false)
        handle DrawRaster.RasterLimitError _ => true
      val panComp = VizFigure.compile book (VizFigure.row 8.0 [
        VizFigure.single (NlpVizParse.toPanel depSc),
        VizFigure.single (NlpVizParse.toPanel treeSc)
      ])
    in
      check ("NlpVizParse depArcs, conlluDep, constituency, SvgDraw, Image (supersample), and VizFigure panel",
             #widthPt depSc > 100.0 andalso #heightPt depSc > 60.0 andalso Option.isSome (#background depSc)
             andalso #widthPt conlluSc > 100.0
             andalso #widthPt emptySc > 0.0 andalso badSentIdxRaised
             andalso #widthPt treeSc > 100.0 andalso #heightPt treeSc > 60.0
             andalso #widthPt leafSc > 0.0
             andalso Image.width img1 > 0 andalso Image.height img1 > 0
             andalso Image.width img1 = Image.width img2 andalso Image.height img1 = Image.height img2
             andalso badSsRaised
             andalso SvgValidate.isValid Svg.Svg2 depSvg
             andalso SvgValidate.isValid Svg.Svg2 treeSvg
             andalso String.isSubstring "<svg" depSvgStr
             andalso String.isSubstring "<path" depSvgStr
             andalso String.isSubstring "<path" treeSvgStr
             andalso String.isSubstring "<svg" depSvgPretty
             andalso Vector.length (#panels panComp) = 2)
    end

  fun testText () =
    let
      val book = FontBook.default ()
      val text = "Ada Lovelace worked in London for Babbage Engine in 1843."
      val forms = [
        ("Ada", "PROPN", 0, 3), ("Lovelace", "PROPN", 4, 12), ("worked", "VERB", 13, 19),
        ("in", "ADP", 20, 22), ("London", "PROPN", 23, 29), ("for", "ADP", 30, 33),
        ("Babbage", "PROPN", 34, 41), ("Engine", "PROPN", 42, 48), ("in", "ADP", 49, 51),
        ("1843", "NUM", 52, 56), (".", "PUNCT", 56, 57)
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
        {label = "LOC", startToken = 4, endToken = 5, span = {startByte = 23, endByte = 29}, score = 0.98},
        {label = "ORG", startToken = 6, endToken = 8, span = {startByte = 34, endByte = 48}, score = 0.95}
      ]
      val doc = NlpDoc.withEntities ents (NlpDoc.fromTokens {
        text = text, tokens = toks,
        sentences = Vector.fromList [{startToken = 0, endToken = 11, span = {startByte = 0, endByte = 57}}]
      })
      val hcfg : NlpVizText.highlight_config = {
        book = book, theme = NlpVizTheme.light, maxWidthPt = 260.0,
        fontSizePt = 10.0, showPos = true, showEntityLabels = true,
        title = SOME "NER Strip"
      }
      val nerSc = NlpVizText.entitiesToDraw hcfg doc
      val emptyNerSc = NlpVizText.entitiesToDraw (NlpVizText.defaultHighlightConfig book) (NlpDoc.empty "")
      val nerSvgStr = Svg.toString (SvgDraw.fromDraw nerSc)

      val wp = BpeTokenizer.fromBertVocabString NlpLimits.defaults
        "[UNK]\n[CLS]\n[SEP]\nplay\n##ing\nun\n##happi\n##ness\n"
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
      val enc = Tokenizer.encode (tok, Tokenizer.defaultEncodeOptions) "Unhappiness playing"
      val swSc = NlpVizText.subwordsToDraw {
        book = book, theme = NlpVizTheme.monochrome, maxWidthPt = 260.0,
        fontSizePt = 9.5, showIds = true, showOffsets = true, title = SOME "Subwords"
      } enc
      val bpeSpSc = NlpVizText.bpeSpansToDraw (NlpVizText.defaultSubwordConfig book)
        [{id = 3, token = "play", startByte = 0, endByte = 4}, {id = 4, token = "##ing", startByte = 4, endByte = 7}]

      val bpeModel = BpeTokenizer.newBpe NlpLimits.defaults {
        vocab = [("p", 0), ("l", 1), ("a", 2), ("y", 3), ("pl", 4), ("ay", 5), ("play", 6), ("<unk>", 7)],
        merges = [("p", "l"), ("a", "y"), ("pl", "ay")],
        unkToken = SOME "<unk>", continuingSubwordPrefix = NONE, endOfWordSuffix = NONE,
        fuseUnk = false, byteFallback = false, dropout = NONE, ignoreMerges = false
      }
      val bpeTreeSc = NlpVizText.bpeWordMergeTreeToDraw {
        book = book, theme = NlpVizTheme.light, widthPt = NONE, title = SOME "BPE Tree"
      } bpeModel "play"
      val emptyBpeSc = NlpVizText.bpeMergeTreeToDraw (NlpVizText.defaultBpeTreeConfig book) {tokens = [], merges = []}

      val rep = NlpEval.classificationMetrics {
        gold = ["PER", "PER", "ORG", "ORG", "LOC", "LOC"],
        pred = ["PER", "ORG", "ORG", "ORG", "LOC", "PER"]
      }
      val cmNormSc = NlpVizText.confusionMatrixToDraw (NlpVizText.defaultConfusionConfig book) rep
      val cmRawSc = NlpVizText.confusionMatrixToDraw {
        book = book, theme = NlpVizTheme.dark, sizePt = 180.0,
        normalize = false, annotate = true, title = SOME "Counts"
      } rep
      val cmSvgStr = Svg.toString (SvgDraw.fromDraw cmNormSc)
    in
      check ("NlpVizText NER strip, subwords, BPE merge tree, and confusion matrix",
             #widthPt nerSc > 0.0 andalso #heightPt nerSc > 50.0
             andalso #widthPt emptyNerSc > 0.0
             andalso String.isSubstring "<svg" nerSvgStr
             andalso String.isSubstring "<path" nerSvgStr
             andalso #widthPt swSc > 0.0 andalso #widthPt bpeSpSc > 0.0
             andalso #widthPt bpeTreeSc > 0.0 andalso #widthPt emptyBpeSc > 0.0
             andalso #widthPt cmNormSc > 0.0 andalso #widthPt cmRawSc > 0.0
             andalso String.isSubstring "<svg" cmSvgStr
             andalso String.isSubstring "<path" cmSvgStr)
    end

  fun testSpeech () =
    let
      val book = FontBook.default ()
      val sr = 16000
      val nFrames = 12800
      val twoPi = 2.0 * Math.pi
      val audio = Audio.tabulate {
        frames = nFrames, sampleRate = sr, format = Audio.F32,
        layout = Audio.Mono, packing = Audio.Interleaved
      } (fn (i, _) =>
        let
          val t = Real.fromInt i / Real.fromInt sr
          val env =
            if t >= 0.05 andalso t <= 0.35 then Math.sin (Math.pi * (t - 0.05) / 0.30)
            else if t >= 0.42 andalso t <= 0.75 then Math.sin (Math.pi * (t - 0.42) / 0.33)
            else 0.0
          val f0 = 150.0 + 30.0 * Math.sin (twoPi * t / 0.5)
        in
          env * (0.5 * Math.sin (twoPi * f0 * t)
                 + 0.3 * Math.sin (twoPi * 3.0 * f0 * t)
                 + 0.15 * Math.sin (twoPi * 6.0 * f0 * t))
        end)
      val tr = SpeechTranscript.fromSegments {
        language = SOME "en",
        segments = [
          {id = 0, startSec = 0.05, endSec = 0.35, text = "hello", speaker = NONE, confidence = SOME 0.95, words = []},
          {id = 1, startSec = 0.42, endSec = 0.75, text = "rune", speaker = NONE, confidence = SOME 0.92, words = []}
        ]
      }
      val phs : NlpVizSpeech.phoneme_span list = [
        {label = "h", startSec = 0.05, endSec = 0.12},
        {label = "E", startSec = 0.12, endSec = 0.22},
        {label = "l", startSec = 0.22, endSec = 0.28},
        {label = "oU", startSec = 0.28, endSec = 0.35},
        {label = "r", startSec = 0.42, endSec = 0.52},
        {label = "u", startSec = 0.52, endSec = 0.65},
        {label = "n", startSec = 0.65, endSec = 0.75}
      ]
      val cfg0 = NlpVizSpeech.defaultSpeechConfig book
      val cfg : NlpVizSpeech.speech_config = {
        book = book, theme = NlpVizTheme.light, widthPt = 480.0,
        title = SOME "Speech Multi-Tier",
        showWaveform = true, showSpectrogram = true, showF0 = true, showVad = true,
        nFft = 512, hopLength = 160, nMels = 40, fminHz = 50.0, fmaxHz = 8000.0,
        melScale = SpeechFeature.Slaney, pitchRangeHz = (60.0, 320.0),
        vadOptions = #vadOptions cfg0
      }
      val spec = NlpVizSpeech.logMelSpectrogram {
        nFft = 512, hopLength = 160, nMels = 40, fminHz = 50.0, fmaxHz = 8000.0,
        scale = SpeechFeature.Slaney
      } audio
      val sc = NlpVizSpeech.speechToDraw cfg {audio = audio, transcript = SOME tr, phonemes = phs}
      val _ = NlpVizParse.toImage VizText.defaultImageOptions sc
      val svgDoc = SvgDraw.fromDraw sc
      val svgStr = Svg.toString svgDoc
      val panComp = VizFigure.compile book (VizFigure.single (NlpVizSpeech.speechToPanel cfg {audio = audio, transcript = SOME tr, phonemes = phs}))

      val badFftRaised =
        (ignore (NlpVizSpeech.logMelSpectrogram {
          nFft = 4, hopLength = 160, nMels = 40, fminHz = 0.0, fmaxHz = 8000.0,
          scale = SpeechFeature.Slaney
        } audio); false)
        handle SpeechError.Error {code = SpeechError.AudioFormat, ...} => true

      val emptyAudio = Audio.silence {
        frames = 0, sampleRate = 16000, format = Audio.F32,
        layout = Audio.Mono, packing = Audio.Interleaved
      }
      val emptySc = NlpVizSpeech.speechToDraw cfg0 {audio = emptyAudio, transcript = NONE, phonemes = []}
    in
      check ("NlpVizSpeech spectrogram, multi-tier Draw/Image/SvgDraw/Panel, empty & error bounds",
             Vector.length (#frames spec) > 10
             andalso #maxDb spec >= #minDb spec
             andalso #widthPt sc > 400.0 andalso #heightPt sc > 180.0
             andalso Option.isSome (#background sc)
             andalso SvgValidate.isValid Svg.Svg2 svgDoc
             andalso String.isSubstring "<svg" svgStr
             andalso String.isSubstring "<path" svgStr
             andalso Vector.length (#panels panComp) = 1
             andalso badFftRaised
             andalso #widthPt emptySc > 0.0)
    end

  fun testHardeningRegressions () =
    let
      val book = FontBook.default ()
      val nan = 0.0 / 0.0
      val posInf = 1.0 / 0.0

      (* 1. Theme empty spectrogram cmap & NaN *)
      val emptyCmapTh = NlpVizTheme.withSpectrogramCmap [] NlpVizTheme.light
      val cEmpty = NlpVizTheme.sampleSpectrogram emptyCmapTh nan

      (* 2. Cyclic, self-loop, negative, OOB, multi-root dependency graph + non-finite widthPt *)
      fun mkTok (id, form, head) : NlpDoc.token = {
        id = id, form = form, span = {startByte = 0, endByte = String.size form},
        lemma = NONE, upos = SOME "NOUN", xpos = NONE, feats = [],
        head = head, deprel = SOME "dep", spaceAfter = true
      }
      val nastyDepDoc = NlpDoc.fromTokens {
        text = "a b c d e f",
        tokens = Vector.fromList [
          mkTok (1, "a", SOME 2),
          mkTok (2, "b", SOME 1),
          mkTok (3, "c", SOME 3),
          mkTok (4, "d", SOME ~1),
          mkTok (5, "e", SOME 999),
          mkTok (6, "f", SOME 0),
          mkTok (7, "g", SOME 0)
        ],
        sentences = Vector.fromList []
      }
      val depInfCfg : NlpVizParse.dep_config = {
        book = book, theme = NlpVizTheme.light, widthPt = SOME posInf,
        showPos = true, showMorph = false, showLemma = false, compact = false,
        title = NONE, sentenceIndex = 0
      }
      val nastyDepSc = NlpVizParse.depArcsToDraw depInfCfg nastyDepDoc
      val emptyNegWSc = NlpVizParse.depArcsToDraw {
        book = book, theme = NlpVizTheme.light, widthPt = SOME ~20.0,
        showPos = true, showMorph = false, showLemma = false, compact = false,
        title = NONE, sentenceIndex = 0
      } (NlpDoc.empty "")

      (* 3. Deep constituency tree (>256 depth), empty Node, wide internal label, non-finite gaps *)
      fun mkDeepTree (0, acc) = acc
        | mkDeepTree (k, acc) = mkDeepTree (k - 1, NlpParse.Node ("S", [acc]))
      val deepTree = mkDeepTree (320, NlpParse.Leaf ("NN", "leaf"))
      val deepTreeSc = NlpVizParse.constituencyToDraw {
        book = book, theme = NlpVizTheme.light, widthPt = SOME nan,
        levelGapPt = posInf, siblingGapPt = nan, title = NONE, showPosBadge = true
      } deepTree
      val wideEmptyTree = NlpParse.Node ("VERY_WIDE_INTERNAL_CONSTITUENT_LABEL", [NlpParse.Node ("X", [])])
      val wideTreeSc = NlpVizParse.constituencyToDraw (NlpVizParse.defaultTreeConfig book) wideEmptyTree

      (* 4. Empty, nested, and overlapping NER entity spans (plus NlpDoc bounds check) *)
      val nerToks = Vector.fromList [
        mkTok (1, "New", NONE), mkTok (2, "York", NONE), mkTok (3, "City", NONE), mkTok (4, "Hall", NONE)
      ]
      val baseNerDoc = NlpDoc.fromTokens {
        text = "New York City Hall", tokens = nerToks, sentences = Vector.fromList []
      }
      val oobEntRejected =
        (ignore (NlpDoc.withEntities (Vector.fromList [
          {label = "BAD_OOB", startToken = 0, endToken = 99, span = {startByte = 0, endByte = 0}, score = 0.5}
        ]) baseNerDoc); false)
        handle NlpError.Error {category = NlpError.Format, ...} => true
      val nastyEnts = Vector.fromList [
        {label = "EMPTY", startToken = 2, endToken = 2, span = {startByte = 9, endByte = 9}, score = 0.5},
        {label = "INNER", startToken = 0, endToken = 1, span = {startByte = 0, endByte = 3}, score = 0.8},
        {label = "OUTER", startToken = 0, endToken = 3, span = {startByte = 0, endByte = 13}, score = 0.9},
        {label = "OVERLAP", startToken = 1, endToken = 4, span = {startByte = 4, endByte = 18}, score = 0.7}
      ]
      val nastyNerDoc = NlpDoc.withEntities nastyEnts baseNerDoc
      val nastyNerSc = NlpVizText.entitiesToDraw {
        book = book, theme = NlpVizTheme.light, maxWidthPt = posInf,
        fontSizePt = nan, showPos = true, showEntityLabels = true, title = NONE
      } nastyNerDoc

      (* 5. Empty, ragged, negative-count, NaN-metric confusion matrix *)
      val emptyRep : NlpEval.classification_report = {
        accuracy = nan, macroF1 = posInf, microF1 = nan, weightedF1 = nan, kappa = nan,
        labels = Vector.fromList [], confusion = Vector.fromList [], perClass = []
      }
      val raggedRep : NlpEval.classification_report = {
        accuracy = nan, macroF1 = 0.0, microF1 = 0.0, weightedF1 = 0.0, kappa = nan,
        labels = Vector.fromList ["A", "B", "C"],
        confusion = Vector.fromList [Vector.fromList [~5, 2], Vector.fromList [0]],
        perClass = []
      }
      val cmEmptySc = NlpVizText.confusionMatrixToDraw {
        book = book, theme = NlpVizTheme.light, sizePt = posInf,
        normalize = true, annotate = true, title = NONE
      } emptyRep
      val cmRaggedSc = NlpVizText.confusionMatrixToDraw (NlpVizText.defaultConfusionConfig book) raggedRep

      (* 6. Speech bounds: oversized nFft, fmin >= nyquist, NaN/Inf/unnormalized audio, bad pitchRange/phonemes *)
      val sr = 16000
      val nanAudio = Audio.tabulate {
        frames = 1600, sampleRate = sr, format = Audio.F32,
        layout = Audio.Mono, packing = Audio.Interleaved
      } (fn (i, _) =>
        if i mod 17 = 0 then nan
        else if i mod 29 = 0 then posInf
        else ~3.5 + 1.5 * Math.sin (Real.fromInt i * 0.05))
      val bigFftRaised =
        (ignore (NlpVizSpeech.logMelSpectrogram {
          nFft = 200000, hopLength = 160, nMels = 32, fminHz = 0.0, fmaxHz = 8000.0,
          scale = SpeechFeature.Slaney
        } nanAudio); false)
        handle SpeechError.Error {code = SpeechError.AudioFormat, ...} => true
      val badFminRaised =
        (ignore (NlpVizSpeech.logMelSpectrogram {
          nFft = 256, hopLength = 160, nMels = 32, fminHz = 9000.0, fmaxHz = 12000.0,
          scale = SpeechFeature.Slaney
        } nanAudio); false)
        handle SpeechError.Error {code = SpeechError.AudioFormat, ...} => true
      val speechCfg0 = NlpVizSpeech.defaultSpeechConfig book
      val nastySpeechSc = NlpVizSpeech.speechToDraw {
        book = book, theme = emptyCmapTh, widthPt = 360.0, title = NONE,
        showWaveform = true, showSpectrogram = true, showF0 = true, showVad = true,
        nFft = 256, hopLength = 128, nMels = 16, fminHz = 50.0, fmaxHz = 8000.0,
        melScale = SpeechFeature.Slaney, pitchRangeHz = (nan, posInf),
        vadOptions = #vadOptions speechCfg0
      } {
        audio = nanAudio, transcript = NONE,
        phonemes = [
          {label = "bad", startSec = nan, endSec = posInf},
          {label = "ok", startSec = 0.01, endSec = 0.08}
        ]
      }
      val speechSvg = SvgDraw.fromDraw nastySpeechSc
    in
      check ("empty spectrogram cmap returns finite color",
             Color.alpha cEmpty > 0.0);
      check ("cyclic/self-loop/negative/OOB/multi-root deps & non-finite widthPt produce finite scenes",
             Real.isFinite (#widthPt nastyDepSc) andalso #widthPt nastyDepSc > 0.0
             andalso Real.isFinite (#heightPt nastyDepSc) andalso #heightPt nastyDepSc > 0.0
             andalso Real.isFinite (#widthPt emptyNegWSc) andalso #widthPt emptyNegWSc > 0.0);
      check ("deep (>256) and wide-label constituency trees terminate with finite dimensions",
             Real.isFinite (#widthPt deepTreeSc) andalso #widthPt deepTreeSc > 0.0
             andalso Real.isFinite (#heightPt deepTreeSc) andalso #heightPt deepTreeSc > 0.0
             andalso Real.isFinite (#widthPt wideTreeSc) andalso #widthPt wideTreeSc > 0.0);
      check ("overlapping/nested/empty NER spans and non-finite config produce finite scene",
             oobEntRejected
             andalso Real.isFinite (#widthPt nastyNerSc) andalso #widthPt nastyNerSc > 0.0
             andalso Real.isFinite (#heightPt nastyNerSc) andalso #heightPt nastyNerSc > 0.0);
      check ("empty/ragged/negative/NaN confusion matrices produce valid finite scenes",
             Real.isFinite (#widthPt cmEmptySc) andalso #widthPt cmEmptySc > 0.0
             andalso Real.isFinite (#widthPt cmRaggedSc) andalso #widthPt cmRaggedSc > 0.0);
      check ("speech rejects oversized nFft & fmin>=nyquist and handles NaN/Inf audio & phonemes",
             bigFftRaised andalso badFminRaised
             andalso Real.isFinite (#widthPt nastySpeechSc) andalso #widthPt nastySpeechSc > 0.0
             andalso Real.isFinite (#heightPt nastySpeechSc) andalso #heightPt nastySpeechSc > 0.0
             andalso SvgValidate.isValid Svg.Svg2 speechSvg)
    end

  val tests =
    Test.describe "nlp/draw"
      [Test.it "NlpVizTheme" testTheme,
       Test.it "NlpVizParse" testParse,
       Test.it "NlpVizText" testText,
       Test.it "NlpVizSpeech" testSpeech,
       Test.it "hardening-regressions" testHardeningRegressions]
end

structure NlpDrawMain = Main (struct val name = "nlp/draw" val tests = NlpDrawTests.tests end)
val () = NlpDrawMain.main ()
